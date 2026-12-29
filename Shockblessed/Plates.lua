-------------------------------------------------------------------------------
-- Shockblessed -- Plates.lua
--
-- Overlays on the nameplates (Plater's health bar when Plater is running):
--   * demon: purple border, wash, glow and a "Demon" tag; undead: teal border,
--     wash and an "Undead" tag (colours chosen to stand out on a red bar)
--   * gold box around the bar while the unit is stunned or incapacitated, so
--     Judgement of Command hits for double
--   * small blue corner for a few seconds after you judge the unit
--   * Hammer of Wrath: a gold tick at 20% of the bar on every enemy plate,
--     and a gold frame plus hammer icon once the unit is at 20% or less
--
-- The stun box cannot be lit by reading auras: enemy auras are secret on this
-- client. Instead each overlay owns one of the engine's aura containers,
-- bound to the plate's unit and filtered to the stun ids in SpellData. The
-- gold box textures live inside the container's aura button, so the engine
-- shows them while a listed stun is on the unit and hides them when it ends.
-- No addon code reads anything.
-------------------------------------------------------------------------------
local _, ns = ...

local M = {}
ns.Plates = M

local GOLD = { 1.00, 0.84, 0.25 }
-- Enemy bars are red, so neither colour is red: a red wash on red is invisible.
local TYPES = {
    demon  = { label = "Demon",  tint = 0.38, glow = 0.55 },
    undead = { label = "Undead", tint = 0.34 },
    -- known only as "Exorcism works on it": the game told us nothing else
    holy   = { label = "Undead or Demon", tint = 0.34 },
}
-- Hammer of Justice by rank: the stun box is also lit from your own cast, so
-- it does not depend on the engine showing the enemy's aura.
local OWN_STUNS = {
    [853] = 3, [5588] = 4, [5589] = 5, [10308] = 6,
    [1324513] = 3, [1324515] = 4, [1324516] = 5, [1324517] = 6,
}
-------------------------------------------------------------------------------
-- Hammer of Wrath (execute below 20%)
--
-- Enemy health is a secret value: the addon may not compare it with 0.2.
-- UnitHealthPercent(unit, predicted, curve) lets the game evaluate a curve
-- on the hidden percentage; a step curve that is 1 at or below 20% and 0
-- above gives an alpha the engine applies to our "execute" frame. Nothing
-- is compared in Lua. Fallbacks, tried in order, are recorded in
-- diag plates.how:
--   curve   the step curve above (UnitHealthPercent + C_CurveUtil)
--   plain   health readable (out of combat, open world): compared directly
--   usable  target only: Hammer of Wrath usable means the target is <= 20%
-------------------------------------------------------------------------------
local EXECUTE = 0.20
local howPath = nil                     -- "curve" | "plain" | "usable"
local howSpell                          -- Hammer of Wrath spell id or false

local function HowSpell()
    if howSpell == nil then
        local info = C_Spell.GetSpellInfo("Hammer of Wrath")
        local id = info and info.spellID
        howSpell = (id and (not IsPlayerSpell or IsPlayerSpell(id)) and id) or false
    end
    return howSpell
end

-- Step curves on a health percentage. The ready square uses the same ones
-- for your own health (ns.StepCurve), so they are built and checked here.
local curves = {}           -- threshold -> { curve =, checked = true | false | nil }
local curveScale = 1        -- the percentage runs 0..1 unless your own health showed 0..100
local scaleSeen = false     -- the scale was compared with your own readable health

local function NewCurve(points)
    local ok, curve = pcall(C_CurveUtil.CreateCurve)
    if not ok or not curve then return nil, "CreateCurve failed: " .. tostring(curve) end
    pcall(function()
        if curve.SetType and Enum and Enum.LuaCurveType and Enum.LuaCurveType.Step then
            curve:SetType(Enum.LuaCurveType.Step)
        end
    end)
    local okAdd = pcall(function()
        for _, p in ipairs(points) do curve:AddPoint(p[1], p[2]) end
    end)
    if not okAdd then return nil, "AddPoint failed" end
    return curve
end

-- Asks the curve itself with plain numbers: true (right), false (wrong) or
-- nil when this client's curve cannot be asked.
local function CheckCurve(curve, threshold, scale, deadIsDark)
    local ok, verdict = pcall(function()
        if type(curve.Evaluate) ~= "function" then return nil end
        local below = ns.Plain(curve:Evaluate((threshold - 0.01) * scale))
        local above = ns.Plain(curve:Evaluate((threshold + 0.01) * scale))
        local dead = ns.Plain(curve:Evaluate(0))
        if type(below) ~= "number" or type(above) ~= "number" or type(dead) ~= "number" then return nil end
        return below >= 0.5 and above < 0.5 and (not deadIsDark or dead < 0.5)
    end)
    if not ok then return nil end
    return verdict
end

-- The curve that is 1 from just above 0% up to `threshold` (0.20 = 20%) and
-- 0 elsewhere, plus what its self-check said. nil when it cannot be built.
function ns.StepCurve(threshold)
    local e = curves[threshold]
    if e then return e.curve, e.checked end
    e = {}
    curves[threshold] = e
    if not (UnitHealthPercent and C_CurveUtil and C_CurveUtil.CreateCurve) then
        ns:Diag("plates.how.curve", "UnitHealthPercent or C_CurveUtil missing")
        return nil
    end
    local s, edge = curveScale, threshold + 0.0005       -- a hair above the line, for rounding
    -- Dark at 0% (a corpse is not a target), lit up to the line, dark above.
    -- The doubled points keep it right whether the client reads the curve as
    -- steps or as straight lines between the points.
    local curve, err = NewCurve({ { 0, 0 }, { 0.0001 * s, 1 }, { edge * s, 1 }, { (edge + 0.0001) * s, 0 }, { 1 * s, 0 } })
    local checked = curve and CheckCurve(curve, threshold, s, true)
    if not curve or checked == false then
        -- the simpler shape this addon used first (it is also lit at 0%)
        ns:Diag("plates.how.curve", curve and "the curve failed its own check; using the simpler shape" or tostring(err))
        local old, err2 = NewCurve({ { 0, 1 }, { edge * s, 0 }, { 1 * s, 0 } })
        if not old then
            ns:Diag("plates.how.curve", tostring(err2))
            return nil
        end
        curve, checked = old, CheckCurve(old, threshold, s, false)
    end
    e.curve, e.checked = curve, checked
    ns:Diag("plates.how.check", ("%d%% line: %s"):format(threshold * 100,
        checked == true and "checked" or (checked == false and "FAILED its check" or "not checked")))
    return curve, checked
end

-- Out of combat your own health is readable: compare it with what
-- UnitHealthPercent says, to know the scale the curves are fed.
local function CheckScale()
    if scaleSeen or not UnitHealthPercent then return end
    local h, m = ns.Plain(UnitHealth("player")), ns.Plain(UnitHealthMax("player"))
    if not (h and m and m > 0 and h > 0) then return end
    local ok, v = pcall(UnitHealthPercent, "player", false)
    v = ok and ns.Plain(v) or nil
    if type(v) ~= "number" then return end
    local part = h / m
    if math.abs(v - part) < 0.03 then
        scaleSeen = true
    elseif math.abs(v - part * 100) < 3 then
        scaleSeen = true
        if curveScale ~= 100 then
            curveScale = 100
            wipe(curves)                                 -- rebuilt for 0..100 when next asked for
            ns:Diag("plates.how.scale", "health percentage runs 0 to 100 here; curves rebuilt")
        end
    else
        ns:Diag("plates.how.scale", ("own health %.2f but UnitHealthPercent says %s"):format(part, tostring(v)))
    end
end
function ns.HealthScaleSeen() return scaleSeen end

local function HowCurve()
    return ns.StepCurve(EXECUTE) or false
end

-- Sets the execute frame's alpha for its unit. Returns the path used.
-- The execute frame and its glow (which lives under Plater's text, on the
-- bar itself) take the same alpha, plain or secret.
local function HowAlpha(ov, v)
    ov.how:SetAlpha(v)
    if ov.howGlow then ov.howGlow:SetAlpha(v) end
end

local function HowAlphaFromBoolean(ov, b)
    ov.how:SetAlphaFromBoolean(b, 1, 0)
    if ov.howGlow and ov.howGlow.SetAlphaFromBoolean then pcall(ov.howGlow.SetAlphaFromBoolean, ov.howGlow, b, 1, 0) end
end

local function ApplyExecute(ov)
    local f = ov.how
    local unit = ov.unit
    if not unit then HowAlpha(ov, 0) return nil end
    -- plain values first: exact and cheap when the client allows them
    local h, m = ns.Plain(UnitHealth(unit)), ns.Plain(UnitHealthMax(unit))
    if h and m and m > 0 then
        local lit = (h / m) <= EXECUTE and h > 0
        HowAlpha(ov, lit and 1 or 0)
        -- while both answers are readable, check the curve agrees, so the
        -- in-combat path is known to be right before a fight needs it
        local curve = HowCurve()
        if curve and not ov.verified then
            ov.verified = true
            local ok, v = pcall(UnitHealthPercent, unit, true, curve)
            v = ok and ns.Plain(v) or nil
            if type(v) == "number" then
                ns:Diag("plates.how.verify", ("%s at %.0f%%: curve says %s, plain says %s"):format(
                    ((v >= 0.5) == lit) and "agree" or "DISAGREE", h / m * 100, tostring(v), tostring(lit)))
            end
        end
        return "plain"
    end
    local curve = HowCurve()
    if curve then
        local ok, v = pcall(UnitHealthPercent, unit, true, curve)
        if ok and v ~= nil and pcall(HowAlpha, ov, v) then return "curve" end
        if not ok then ns:Diag("plates.how.curve", "UnitHealthPercent refused: " .. tostring(v)) end
    end
    if UnitIsUnit and ns.Plain(UnitIsUnit(unit, "target")) and HowSpell() then
        local ok, usable = pcall(C_Spell.IsSpellUsable, howSpell)
        if ok then
            if ns.IsSecret(usable) then
                if f.SetAlphaFromBoolean and pcall(HowAlphaFromBoolean, ov, usable) then return "usable" end
            else
                HowAlpha(ov, usable and 1 or 0)
                return "usable"
            end
        end
    end
    HowAlpha(ov, 0)
    return nil
end

local ICON_SIZE = 20
local EDGE = 2
local POOL_SIZE = 30

local free = {}        -- built overlays waiting for a plate
local byPlate = {}     -- plate -> overlay
local built = 0
local containersOK = nil

local function DB() return ns.db.plates end

-- the colours are yours to choose (settings page); "holy" shares undead's
local function Color(kind)
    if kind == "holy" then kind = "undead" end
    return DB().colors[kind]
end

-------------------------------------------------------------------------------
-- Creature type
-------------------------------------------------------------------------------
local typeNames

local function TypeNames()
    if not typeNames then
        local demon = C_CreatureInfo.GetCreatureTypeInfo(3)
        local undead = C_CreatureInfo.GetCreatureTypeInfo(6)
        typeNames = {
            [demon and demon.name or "Demon"] = "demon",
            [undead and undead.name or "Undead"] = "undead",
        }
    end
    return typeNames
end

-- "demon", "undead", false (some other type) or nil (could not tell).
local function CreatureKind(unit)
    local name = ns.Plain(UnitCreatureType(unit))
    if name then return TypeNames()[name] or false end
    -- UnitCreatureType is withheld for some units; the tooltip's level line
    -- ("Level 58 Demon") usually is not.
    local okTip, data = pcall(function() return ns.Plain(C_TooltipInfo.GetUnit(unit)) end)
    local lines = okTip and data and ns.Plain(data.lines)
    for _, line in ipairs(type(lines) == "table" and lines or {}) do
        local text = ns.Plain(line.leftText)
        if text then
            for typeName, kind in pairs(TypeNames()) do
                if text:find("%f[%a]" .. typeName .. "%f[%A]") then return kind end
            end
        end
    end
    return nil
end

-------------------------------------------------------------------------------
-- Overlay
-------------------------------------------------------------------------------
-- Four edge textures just outside the bar, owned by `owner`, around `ov`.
local function BuildEdges(owner, ov, width, layer)
    local edges = {
        { "TOPLEFT", -width, width, "TOPRIGHT", width, 0 },           -- top
        { "BOTTOMLEFT", -width, 0, "BOTTOMRIGHT", width, -width },    -- bottom
        { "TOPLEFT", -width, width, "BOTTOMLEFT", 0, -width },        -- left
        { "TOPRIGHT", 0, width, "BOTTOMRIGHT", width, -width },       -- right
    }
    local list = {}
    for i, e in ipairs(edges) do
        local t = owner:CreateTexture(nil, layer or "OVERLAY")
        t:SetPoint("TOPLEFT", ov, e[1], e[2], e[3])
        t:SetPoint("BOTTOMRIGHT", ov, e[4], e[5], e[6])
        list[i] = t
    end
    return list
end

local function BuildBox(button, ov)
    local inner = button:CreateTexture(nil, "OVERLAY")
    inner:SetAllPoints(ov)
    inner:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.22)
    for _, t in ipairs(BuildEdges(button, ov, EDGE)) do
        t:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    end
    local pulse = inner:CreateAnimationGroup()
    local a = pulse:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.3)
    a:SetDuration(0.45)
    pulse:SetLooping("BOUNCE")
    pulse:Play()
end

-- The engine aura container that carries the stun icon and the gold box.
-- Built out of combat only.
local CC_BLUE = { 0.35, 0.65, 1.00 }

-- Breakable crowd control (sap, sleep, polymorph, banish) on its own slot at
-- the right of the bar: a blue border and "CC", so it never reads as a stun
-- to hit. nil when it cannot be built; the stun slot then carries those ids.
local function BuildCCContainer(ov)
    local ok, container = pcall(function()
        local c = CreateFrame("AuraContainer", nil, ov, "CustomAuraContainerTemplate")
        if not c or not c.AddAuraSlot then return nil end
        c:SetSize(ICON_SIZE, ICON_SIZE)
        -- clear of the Hammer of Wrath icon, which sits just right of the bar
        c:SetPoint("CENTER", ov, "RIGHT", ICON_SIZE / 2 + 24, 0)
        c:AddAuraSlot("cc", "HARMFUL", {
            candidateFilters = { includeSpellIDs = ns.SpellData.WideSet() },
            initializeFrame = function(button)
                button:EnableMouse(false)
                button:SetSize(ICON_SIZE, ICON_SIZE)
                button:SetPoint("CENTER", c, "CENTER")
                local border = button:CreateTexture(nil, "BACKGROUND")
                border:SetPoint("TOPLEFT", -1, 1)
                border:SetPoint("BOTTOMRIGHT", 1, -1)
                border:SetColorTexture(CC_BLUE[1], CC_BLUE[2], CC_BLUE[3], 1)
                local icon = button:CreateTexture(nil, "ARTWORK")
                icon:SetPoint("TOPLEFT", 1, -1)
                icon:SetPoint("BOTTOMRIGHT", -1, 1)
                icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                button:SetIcon(icon)
                local label = button:CreateFontString(nil, "OVERLAY")
                label:SetFont(STANDARD_TEXT_FONT, 9, "OUTLINE")
                label:SetPoint("TOP", button, "BOTTOM", 0, -1)
                label:SetText("CC")
                label:SetTextColor(CC_BLUE[1], CC_BLUE[2], CC_BLUE[3])
            end,
        })
        c:SetEnabled(false)
        return c
    end)
    if not ok then ns:Diag("plates.cc", "the CC slot could not be built: " .. tostring(container)) end
    return ok and container or nil
end

-- The stun filter, the gold box and the icon are handed to a container when
-- it is built and cannot be changed afterwards. So an overlay keeps one set
-- of containers per combination of those options ("variant") and switches
-- between them; nothing is built twice.
local function VariantKey()
    local db = DB()
    return (db.stunWide and "w" or "-") .. (db.stunBox and "b" or "-")
        .. (db.stunIcon and "i" or "-") .. (db.ccDistinct and "c" or "-")
end

local function BuildStunContainer(ov)
    local ok, container = pcall(CreateFrame, "AuraContainer", nil, ov, "CustomAuraContainerTemplate")
    if not ok or not container or not container.AddAuraSlot then
        containersOK = false
        return nil
    end
    containersOK = true
    local v = { stun = container }
    local wide = DB().stunWide
    if wide and DB().ccDistinct then
        v.cc = BuildCCContainer(ov)
        if v.cc then wide = false end                    -- the CC slot shows them instead
    end
    container:SetSize(ICON_SIZE, ICON_SIZE)
    container:SetPoint("CENTER", ov, "LEFT", -(ICON_SIZE / 2 + 2), 0)
    container:AddAuraSlot("stun", "HARMFUL", {
        candidateFilters = { includeSpellIDs = ns.SpellData.StunSet(wide) },
        initializeFrame = function(button)
            button:EnableMouse(false)
            button:SetSize(ICON_SIZE, ICON_SIZE)
            button:SetPoint("CENTER", container, "CENTER")
            local border = button:CreateTexture(nil, "BACKGROUND")
            border:SetAllPoints()
            border:SetColorTexture(0, 0, 0, 1)
            local icon = button:CreateTexture(nil, "ARTWORK")
            icon:SetPoint("TOPLEFT", 1, -1)
            icon:SetPoint("BOTTOMRIGHT", -1, 1)
            icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            button:SetIcon(icon)
            v.icon, v.border = icon, border
            if ov.variant == v then ov.stunIcon, ov.stunBorder = icon, border end
            if DB().stunBox then BuildBox(button, ov) end
            local a = DB().stunIcon and 1 or 0
            pcall(function() icon:SetAlpha(a); border:SetAlpha(a) end)
        end,
    })
    container:SetEnabled(false)
    return container, v
end

-- Puts the containers for the options as they are now on `ov` (out of combat
-- only). Returns true when the overlay switched to another set.
local function UseVariant(ov)
    local key = VariantKey()
    if ov.stun and ov.stunKey == key then return false end
    for _, c in ipairs({ ov.stun or false, ov.cc or false }) do
        if c then
            c:SetEnabled(false)
            c:Hide()
        end
    end
    ov.variants = ov.variants or {}
    local v = ov.variants[key]
    if not v then
        local _, built_ = BuildStunContainer(ov)
        v = built_
        if v then ov.variants[key] = v end
    end
    ov.variant = v
    ov.stun, ov.cc = v and v.stun or nil, v and v.cc or nil
    ov.stunIcon, ov.stunBorder = v and v.icon or nil, v and v.border or nil
    ov.stunKey = v and key or nil
    return true
end

-- the parts whose colour does not depend on the unit
function M.ApplyColors(ov)
    local how, judge, holy = Color("execute"), Color("judge"), Color("holy")
    ov.tick:SetColorTexture(how[1], how[2], how[3], 0.9)
    for _, t in ipairs(ov.how.edges) do t:SetColorTexture(how[1], how[2], how[3], 1) end
    ov.howGlow:SetColorTexture(how[1], how[2], how[3], 0.45)
    ov.judge:SetColorTexture(judge[1], judge[2], judge[3], 1)
    for _, t in ipairs(ov.holy.textures) do t:SetColorTexture(holy[1], holy[2], holy[3], 1) end
end

local function BuildOverlay()
    local ov = CreateFrame("Frame", nil, UIParent)
    ov:Hide()

    ov.tint = ov:CreateTexture(nil, "OVERLAY")
    ov.tint:SetAllPoints()

    ov.glow = ov:CreateTexture(nil, "BACKGROUND")
    ov.glow:SetPoint("TOPLEFT", -6, 6)
    ov.glow:SetPoint("BOTTOMRIGHT", 6, -6)
    ov.glow:SetBlendMode("ADD")
    local pulse = ov.glow:CreateAnimationGroup()
    local a = pulse:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.45)
    a:SetDuration(0.8)
    pulse:SetLooping("BOUNCE")
    ov.glowPulse = pulse

    -- creature type: a border in the type's colour and a small tag
    ov.typeEdges = BuildEdges(ov, ov, EDGE, "ARTWORK")
    ov.tag = ov:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    ov.tag:SetPoint("BOTTOMLEFT", ov, "TOPLEFT", 0, 3)

    -- "Exorcism works on it", for when even that answer is withheld: these
    -- textures are handed the answer and show or hide themselves
    ov.holy = CreateFrame("Frame", nil, ov)
    ov.holy:SetAllPoints()
    ov.holy:Hide()
    do
        local c = Color("holy")
        local list = BuildEdges(ov.holy, ov, EDGE, "ARTWORK")
        for _, t in ipairs(list) do
            t:SetColorTexture(c[1], c[2], c[3], 1)
            t.fullAlpha = 1
        end
        local wash = ov.holy:CreateTexture(nil, "ARTWORK")
        wash:SetAllPoints()
        wash:SetColorTexture(c[1], c[2], c[3], 1)
        wash.fullAlpha = TYPES.holy.tint
        wash:SetAlpha(0)
        list[#list + 1] = wash
        ov.holy.textures = list
    end

    -- the stun box lit by your own Hammer of Justice
    ov.own = CreateFrame("Frame", nil, ov)
    ov.own:SetAllPoints()
    ov.own:Hide()
    BuildBox(ov.own, ov)

    -- Hammer of Wrath: the 20% tick (always) and the execute frame (alpha
    -- set by ApplyExecute, possibly from a secret value)
    ov.tick = ov:CreateTexture(nil, "OVERLAY", nil, 2)
    ov.tick:SetWidth(2)
    ov.tick:SetPoint("TOP", ov, "TOPLEFT", 20, 0)
    ov.tick:SetPoint("BOTTOM", ov, "BOTTOMLEFT", 20, 0)
    ov:SetScript("OnSizeChanged", function(self, w)
        w = ns.Plain(w) or 0
        self.tick:ClearAllPoints()
        self.tick:SetPoint("TOP", self, "TOPLEFT", w * EXECUTE, 0)
        self.tick:SetPoint("BOTTOM", self, "BOTTOMLEFT", w * EXECUTE, 0)
    end)
    ov.how = CreateFrame("Frame", nil, ov)
    ov.how:SetAllPoints()
    ov.how:SetAlpha(0)
    ov.how.edges = BuildEdges(ov.how, ov, EDGE, "OVERLAY")
    ov.how.glow = ov.how:CreateTexture(nil, "BACKGROUND")
    ov.how.glow:SetPoint("TOPLEFT", -5, 5)
    ov.how.glow:SetPoint("BOTTOMRIGHT", 5, -5)
    ov.how.glow:SetBlendMode("ADD")
    ov.howGlow = ov.how.glow
    -- colour washes are drawn on the health bar itself, above its fill and
    -- below the bar's own text (Plater's HP numbers stay on top)
    -- the part of the bar the enemy has lost, darkened while a wash is on,
    -- so the remaining health stands out against it
    ov.missing = ov:CreateTexture(nil, "ARTWORK")
    ov.missing:SetColorTexture(0, 0, 0, 0.6)
    ov.missing:Hide()
    ov.under = { ov.tint, ov.glow, ov.howGlow, ov.missing }
    ov.how.icon = ov.how:CreateTexture(nil, "OVERLAY", nil, 3)
    ov.how.icon:SetSize(16, 16)
    ov.how.icon:SetPoint("LEFT", ov, "RIGHT", 4, 0)
    ov.how.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    ov.judge = ov:CreateTexture(nil, "OVERLAY")
    ov.judge:SetSize(8, 8)
    ov.judge:SetPoint("TOPRIGHT")
    ov.judge:Hide()
    M.ApplyColors(ov)

    -- a plate that shows up mid-fight with the pool empty gets its stun
    -- container once the fight is over
    if not InCombatLockdown() then UseVariant(ov) end
    if ns.Bubble then ns.Bubble.Build(ov) end
    built = built + 1
    return ov
end

local BindStun

local function FillPool()
    if InCombatLockdown() then return end
    while built < POOL_SIZE do free[#free + 1] = BuildOverlay() end
    for _, ov in pairs(byPlate) do
        if not ov.stun then
            UseVariant(ov)
            BindStun(ov)
        end
        if ns.Bubble and not (ov.bubble and ov.bubble.engine) then ns.Bubble.Attach(ov) end
    end
end

function M.ApplyIconAlpha(ov)
    local a = DB().stunIcon and 1 or 0
    -- inside pcall: the engine may lock what sits in its aura button
    pcall(function()
        if ov.stunIcon then ov.stunIcon:SetAlpha(a) end
        if ov.stunBorder then ov.stunBorder:SetAlpha(a) end
    end)
end

-- Plater's health bar, else Blizzard's, else the plate itself.
local textLayerNoted = false

local function AnchorFor(plate)
    local uf = plate.unitFrame
    if uf and uf.healthBar then return uf.healthBar end
    uf = plate.UnitFrame
    if uf then
        local bar = uf.healthBar or (uf.HealthBarsContainer and uf.HealthBarsContainer.healthBar)
        if bar then return bar end
    end
    return plate
end

-- Plater raises the target's plate, so the overlay is re-levelled above its bar.
local function KeepAbove(ov)
    local parent = ov:GetParent()
    if parent then ov:SetFrameLevel(parent:GetFrameLevel() + 5) end
end

local function Paint(ov)
    local db = DB()
    local kind = ov.kind
    if (kind == "demon" and not db.tintDemon) or (kind == "undead" and not db.tintUndead) then
        kind = nil
    end
    -- a friendly warlock's pet is a demon too: the enemy look is for enemies
    local friendly = not ov.hostile and not ov.demo
    if friendly then kind = nil end
    local look = kind and TYPES[kind]
    local c = look and Color(kind)
    local wash = db.wash or 1
    if look then
        ov.tint:SetColorTexture(c[1], c[2], c[3], math.min(1, look.tint * wash))
        ov.tag:SetText(look.label)
        ov.tag:SetTextColor(c[1], c[2], c[3])
    end
    ov.tint:SetShown(look ~= nil)
    ov.missing:SetShown(look ~= nil and ov.hasFill == true)
    local label = look ~= nil
    if not look and ov.secretType ~= nil and db.typeTag and not friendly then
        -- The type is withheld from the addon here, but the text widget may
        -- still print it: every plate then names its own type.
        label = pcall(ov.tag.SetText, ov.tag, ov.secretType)
        ov.tag:SetTextColor(0.94, 0.93, 0.90)
    end
    ov.tag:SetShown(label and db.typeTag)
    for _, t in ipairs(ov.typeEdges) do
        if look then t:SetColorTexture(c[1], c[2], c[3], 1) end
        t:SetShown(look ~= nil)
    end
    if look and look.glow then
        ov.glow:SetColorTexture(c[1], c[2], c[3], math.min(1, look.glow * wash))
        ov.glow:Show()
        ov.glowPulse:Play()
    else
        ov.glowPulse:Stop()
        ov.glow:Hide()
    end
    local how = db.execute and ov.unit ~= nil and ov.hostile and HowSpell() and true or false
    ov.tick:SetShown(how and db.executeTick)
    ov.how:SetShown(how)
    if not how then ov.howGlow:Hide() end
    if how then
        local style = db.executeStyle
        for _, t in ipairs(ov.how.edges) do t:SetShown(style ~= "icon") end
        ov.howGlow:SetShown(style ~= "icon")
        ov.how.icon:SetShown(style ~= "frame")
        if not ov.how.iconSet then
            local tex = C_Spell.GetSpellTexture(howSpell)
            if tex then ov.how.icon:SetTexture(tex); ov.how.iconSet = true end
        end
    end
    ov.own:SetShown(db.stunBox and (ov.ownStunUntil or 0) > GetTime())
    ov.judge:SetShown(db.judgeMarker and (ov.judgeUntil or 0) > GetTime())
end

function BindStun(ov)
    if not ov.stun then return end
    local on = ((DB().stunBox or DB().stunIcon) and ov.unit ~= nil) and true or false
    if on then ov.stun:SetUnit(ov.unit) end
    ov.stun:SetEnabled(on)
    ov.stun:SetShown(on)
    if ov.cc then
        -- asked for by its own option, so it does not follow the stun icon's
        local cc = ov.unit ~= nil
        if cc then ov.cc:SetUnit(ov.unit) end
        ov.cc:SetEnabled(cc)
        ov.cc:SetShown(cc)
    end
end

local function ReadKind(ov, tries)
    if not ov.unit then return end
    local kind = CreatureKind(ov.unit)
    if not ov.demo then ov.kind = kind or nil end
    do
        local rawType = UnitCreatureType(ov.unit)
        ov.secretType = ns.IsSecret(rawType) and rawType or nil
    end
    Paint(ov)
    if kind == nil and tries > 0 then
        -- Not readable yet. The Exorcism test answers at once, so the plate is
        -- coloured now; the type is asked again in a second, for as long as
        -- this overlay still shows the same unit.
        if M.ProbeKind then M.ProbeKind(ov, kind, true) end
        local token, unit = ov.token, ov.unit
        C_Timer.After(1, function()
            if ov.token == token and ov.unit == unit then ReadKind(ov, tries - 1) end
        end)
        return
    end
    if M.ProbeKind then M.ProbeKind(ov, kind) end
    -- what this client let us read, kept apart for dungeons and the open world
    local where = (IsInInstance and IsInInstance()) and "instance" or "world"
    local raw = UnitCreatureType(ov.unit)
    local parent = ov:GetParent()
    ns:Diag("plates." .. where .. "." .. (kind == nil and "unreadable" or (kind or "other")),
        ("type %s; bar %dx%d; plater=%s unitFrame=%s; parent shown=%s"):format(
            ns.IsSecret(raw) and "withheld" or tostring(raw),
            ns.Plain(ov:GetWidth()) or -1, ns.Plain(ov:GetHeight()) or -1,
            tostring(_G.Plater ~= nil), tostring(parent ~= nil and parent ~= UIParent),
            tostring(parent and ns.Plain(parent:IsVisible()))))
end

local function Attach(plate, unit)
    local ov = byPlate[plate]
    if not ov then
        ov = table.remove(free) or BuildOverlay()
        byPlate[plate] = ov
    end
    local anchor = AnchorFor(plate)
    ov:SetParent(anchor)
    ov:ClearAllPoints()
    ov:SetAllPoints(anchor)
    KeepAbove(ov)
    for _, t in ipairs(ov.under) do
        t:SetParent(anchor)
        t:SetDrawLayer("ARTWORK", 7)
    end
    -- the wash covers only the health that is left (the bar's fill), and
    -- the lost part is shaded: current out of total reads at a glance
    local fill = anchor.GetStatusBarTexture and anchor:GetStatusBarTexture()
    ov.tint:ClearAllPoints()
    ov.missing:ClearAllPoints()
    if fill then
        ov.tint:SetAllPoints(fill)
        ov.missing:SetPoint("TOPLEFT", fill, "TOPRIGHT")
        ov.missing:SetPoint("BOTTOMRIGHT", anchor, "BOTTOMRIGHT")
        ov.hasFill = true
    else
        ov.tint:SetAllPoints(ov)
        ov.hasFill = false
    end
    if not textLayerNoted and anchor.lifePercent and anchor.lifePercent.GetDrawLayer then
        textLayerNoted = true
        local ok, layer, sub = pcall(anchor.lifePercent.GetDrawLayer, anchor.lifePercent)
        ns:Diag("plates.textLayer", ("Plater HP text on %s %s; washes on ARTWORK 7"):format(tostring(layer), tostring(sub)))
    end
    ov.unit, ov.kind, ov.judgeUntil, ov.ownStunUntil, ov.demo = unit, nil, nil, nil, nil
    ov.secretType = nil
    ov.verified = nil
    ov.token = (ov.token or 0) + 1          -- late answers about the last unit are dropped
    ov.hostile = ns.Plain(UnitCanAttack("player", unit)) ~= false
    ov.holy:Hide()
    BindStun(ov)
    if ns.Bubble then ns.Bubble.Attach(ov) end
    Paint(ov)
    M.UpdateExecute(ov)
    ov:Show()
    ReadKind(ov, 3)
end

local function Detach(plate)
    local ov = byPlate[plate]
    if not ov then return end
    byPlate[plate] = nil
    if ns.Bubble then ns.Bubble.Detach(ov, ov.unit) end
    ov.unit = nil
    ov.token = (ov.token or 0) + 1
    if ov.stun then
        -- The engine asserts on a nil unit, so only disable; Attach sets the next unit.
        ov.stun:SetEnabled(false)
    end
    if ov.cc then ov.cc:SetEnabled(false) end
    ov:Hide()
    for _, t in ipairs(ov.under) do
        t:Hide()
        t:SetParent(ov)
    end
    ov:ClearAllPoints()
    ov:SetParent(UIParent)
    free[#free + 1] = ov
end

function M.UpdateExecute(ov)
    if not (DB().execute and HowSpell()) then return end
    local path = ApplyExecute(ov)
    if path and path ~= howPath then
        howPath = path
        ns:Diag("plates.how", ("execute shown via %s (%s)"):format(path,
            (IsInInstance and IsInInstance()) and "instance" or "world"))
    end
end

local function OnHealth(_, unit)
    if not (unit and unit:find("^nameplate")) then return end
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    local ov = plate and byPlate[plate]
    if ov then M.UpdateExecute(ov) end
end

local function RefreshAll()
    for _, ov in pairs(byPlate) do
        BindStun(ov)
        if ns.Bubble then ns.Bubble.Attach(ov) end
        M.ApplyIconAlpha(ov)
        M.ApplyColors(ov)
        Paint(ov)
        M.UpdateExecute(ov)
    end
    for _, ov in ipairs(free) do
        M.ApplyColors(ov)
        if ns.Bubble then ns.Bubble.Build(ov) end
    end
end

-- A stun option changed: every overlay switches to the containers for the
-- new combination (out of combat). Several changes in a row, as a zone change
-- with per-place settings makes, are done as one switch.
local rebuildWaiting = false
local function RebuildContainers()
    if rebuildWaiting then return end
    rebuildWaiting = true
    C_Timer.After(0.2, function()
        rebuildWaiting = false
        ns:AfterCombat("plates-rebuild", function()
            for _, ov in pairs(byPlate) do UseVariant(ov) end
            for _, ov in ipairs(free) do
                if UseVariant(ov) and ov.stun then
                    ov.stun:Hide()
                    if ov.cc then ov.cc:Hide() end
                end
            end
            RefreshAll()
        end)
    end)
end

-------------------------------------------------------------------------------
-- The Exorcism test
--
-- In dungeons the client withholds what kind of creature a unit is. But
-- Exorcism can only be cast on Undead and Demons, and the client does say
-- whether a spell is usable on your target. So for the plate of your target:
-- Exorcism usable means Undead or Demon.
--
-- It is only believed once it has been seen to say "no" on a creature whose
-- type was readable and was neither (so it really discriminates on this
-- client), and not while it is wrong about such creatures more than once in
-- fifty (see RangeTrusted).
-------------------------------------------------------------------------------
local exorcism

local function ExorcismID()
    if exorcism == nil then
        local info = C_Spell.GetSpellInfo("Exorcism")
        local id = info and info.spellID
        exorcism = (id and (not IsPlayerSpell or IsPlayerSpell(id)) and id) or false
    end
    return exorcism
end

-- "yes" (the game gives a range answer: a valid Exorcism target), "no" (it
-- gives none: not a valid target) or nil (cannot tell).
local function RangeProbe(unit)
    local id = ExorcismID()
    if not id or not (C_Spell and C_Spell.IsSpellInRange) then return nil end
    local okA, attackable = pcall(UnitCanAttack, "player", unit)
    if not okA or ns.Plain(attackable) ~= true then return nil end
    local ok, inRange = pcall(C_Spell.IsSpellInRange, id, unit)
    if not ok then return nil end
    if ns.IsSecret(inRange) then
        ns:Diag("plates.rangeSecret", "the range answer is withheld")
        return nil
    end
    return inRange == nil and "no" or "yes"
end

-- The test is believed only on evidence: it must have said "no" about
-- creatures known to be something else and "yes" about an Undead or Demon;
-- or, where no type can be read, it must clearly split the enemies it has
-- seen. A wrong answer about a creature whose type could be read ends the
-- trust, unless there are at least 50 such answers and under 2% of them were
-- wrong: one odd creature does not switch the test off for good.
-- The ready square asks through the same function (ns.RangeTrusted).
local function RangeTrusted(S)
    if type(S) ~= "table" then return false end
    local wrong = (S.otheryes or 0) + (S.holyno or 0)
    if wrong > 0 then
        local answers = wrong + (S.otherno or 0) + (S.holyyes or 0)
        if answers < 50 or wrong / answers >= 0.02 then return false end
    end
    if (S.otherno or 0) >= 3 and (S.holyyes or 0) + (S.withheldyes or 0) >= 1 then return true end
    return (S.withheldyes or 0) >= 1 and (S.withheldno or 0) >= 5
end
ns.RangeTrusted = RangeTrusted

-- `early`: a first look while the type is still being asked for. It colours
-- the plate but is not counted as evidence; the last look is.
local function ProbeKind(ov, kind, early)
    local answer = RangeProbe(ov.unit)
    if not answer then return end
    local S = ns.cdb.exoRange or {}
    ns.cdb.exoRange = S
    if not early then
        local group = (kind == nil and "withheld") or (kind and "holy") or "other"
        S[group .. answer] = (S[group .. answer] or 0) + 1
    end
    local trusted = RangeTrusted(S)
    if not early then
        ns:Diag("plates.range", ("other yes/no %d/%d, undead-demon yes/no %d/%d, withheld yes/no %d/%d, trusted=%s"):format(
            S.otheryes or 0, S.otherno or 0, S.holyyes or 0, S.holyno or 0, S.withheldyes or 0, S.withheldno or 0,
            tostring(trusted)))
    end
    if trusted and kind == nil and answer == "yes" and not ov.demo then
        ov.kind = "holy"
        Paint(ov)
    end
end
M.ProbeKind = ProbeKind

-------------------------------------------------------------------------------
-- Events
-------------------------------------------------------------------------------
local function OnAdded(_, unit)
    if not DB().enabled then return end
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if plate then Attach(plate, unit) end
end

local function OnRemoved(_, unit)
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if plate then Detach(plate) end
end

local function AttachAll()
    for plate in pairs(byPlate) do Detach(plate) end
    if not DB().enabled then return end
    for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
        local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
        if unit then Attach(plate, unit) end
    end
end

local JUDGEMENTS = {
    [ns.SpellData.judgement] = true,
    [ns.SpellData.judgementOfCommand] = true,
}

local function OnSpellCast(_, unit, _, spellID)
    if unit ~= "player" then return end
    spellID = ns.Plain(spellID)
    local stun = spellID and OWN_STUNS[spellID]
    if not stun and not JUDGEMENTS[spellID or 0] then return end
    local plate = C_NamePlate.GetNamePlateForUnit("target")
    local ov = plate and byPlate[plate]
    if not ov then return end
    local seconds
    if stun then
        seconds = stun
        ov.ownStunUntil = GetTime() + seconds
    else
        seconds = DB().judgeSeconds
        ov.judgeUntil = GetTime() + seconds
    end
    Paint(ov)
    C_Timer.After(seconds + 0.05, function() Paint(ov) end)
end

-- The target's type is sometimes readable when the nameplate unit's was not.
local function OnTargetChanged()
    for _, ov in pairs(byPlate) do KeepAbove(ov) end
    local plate = C_NamePlate.GetNamePlateForUnit("target")
    local ov = plate and byPlate[plate]
    if ov and not ov.kind and not ov.demo then
        ov.kind = CreatureKind("target") or nil
        Paint(ov)
    end
    for _, other in pairs(byPlate) do
        if other.holy then other.holy:Hide() end
        M.UpdateExecute(other)
    end
end

-- /sb plates test: paints every visible plate for a few seconds and says what
-- the addon can read, to tell "cannot draw" from "cannot detect".
local function Describe(unit)
    local raw = UnitCreatureType(unit)
    local kind = CreatureKind(unit)
    return ("type=%s kind=%s"):format(ns.IsSecret(raw) and "withheld" or tostring(raw), tostring(kind))
end

local function Demo()
    local n = 0
    for plate, ov in pairs(byPlate) do
        n = n + 1
        ov.demo = true
        ov.kind = (n % 2 == 1) and "demon" or "undead"
        ov.ownStunUntil = GetTime() + 8
        Paint(ov)
        if n == 1 then HowAlpha(ov, 1) end
        if n <= 3 then
            local parent = ov:GetParent()
            ns:Print(("plate %d: %s, overlay %dx%d on %s, %s"):format(n, ov.unit or "?",
                ov:GetWidth() or 0, ov:GetHeight() or 0,
                (parent and parent.GetName and parent:GetName()) or (plate.unitFrame and "Plater bar" or "plate"),
                ov.unit and Describe(ov.unit) or ""))
        end
    end
    ns:Print(("test: %d plates painted for 8 seconds (purple Demon, teal Undead, gold stun box; the first also shows the Hammer of Wrath frame). Plater %s.")
        :format(n, _G.Plater and "found" or "not found"))
    if UnitExists("target") then ns:Print("target: " .. Describe("target")) end
    C_Timer.After(8.1, function()
        for _, ov in pairs(byPlate) do
            if ov.demo then
                ov.demo, ov.kind = nil, nil
                ReadKind(ov, 1)
                M.UpdateExecute(ov)
            end
        end
    end)
end

-- A unit changed sides (a duel ends, mind control, a faction flag): its plate
-- gets or loses the enemy look.
local function OnFaction(_, unit)
    if type(unit) ~= "string" or not unit:find("^nameplate") then return end
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    local ov = plate and byPlate[plate]
    if not ov or not ov.unit then return end
    local ok, can = pcall(UnitCanAttack, "player", ov.unit)
    local hostile = not ok or ns.Plain(can) ~= false
    if hostile == ov.hostile then return end
    ov.hostile = hostile
    if ns.Bubble then ns.Bubble.Attach(ov) end
    Paint(ov)
    M.UpdateExecute(ov)
end

M.events = {
    PLAYER_ENTERING_WORLD = function()
        pcall(CheckScale)
        FillPool()
        AttachAll()
    end,
    PLAYER_REGEN_ENABLED = function()
        pcall(CheckScale)
        FillPool()
    end,
    UNIT_FACTION = OnFaction,
    NAME_PLATE_UNIT_ADDED = OnAdded,
    NAME_PLATE_UNIT_REMOVED = OnRemoved,
    PLAYER_TARGET_CHANGED = OnTargetChanged,
    UNIT_SPELLCAST_SUCCEEDED = OnSpellCast,
    SPELLS_CHANGED = function() exorcism, howSpell = nil, nil; RefreshAll() end,
    UNIT_HEALTH = OnHealth,
    UNIT_MAXHEALTH = OnHealth,
}

M.onOptionChanged = function(path)
    if path == "plates.enabled" then
        AttachAll()
    elseif path == "plates.stunWide" or path == "plates.stunBox" or path == "plates.stunIcon"
        or path == "plates.ccDistinct" then
        RebuildContainers()
    elseif path:find("^plates%.") then
        RefreshAll()
    end
end

M.slash = {
    plates = {
        desc = "nameplate overlays on|off, or test to paint every visible plate",
        run = function(args)
            if (args or ""):match("^%s*test") then
                if not DB().enabled then ns:SetOption("plates.enabled", true) end
                return Demo()
            end
            local v = ns:ParseToggle(args)
            if v == nil then v = not DB().enabled end
            ns:SetOption("plates.enabled", v)
            ns:Print("nameplate overlays " .. (v and "on" or "off"))
        end,
    },
}

M.dump = function()
    local shown, typed = 0, 0
    for _, ov in pairs(byPlate) do
        shown = shown + 1
        if ov.kind then typed = typed + 1 end
    end
    local lo, hi, slo, shi = ns.SpellData.JudgementRange()
    local _, checked = ns.StepCurve(EXECUTE)
    return {
        ("enabled=%s plater=%s overlays=%d on plates=%d demon/undead=%d"):format(
            tostring(DB().enabled), tostring(_G.Plater ~= nil), built, shown, typed),
        ("hammer of wrath: %s, shown via %s"):format(HowSpell() and "known" or "not known",
            tostring(howPath or "nothing yet")),
        ("20%% line: %s; health scale %s"):format(
            checked == true and "checked" or (checked == false and "FAILED its check" or "not checked"),
            scaleSeen and (curveScale == 1 and "checked (0 to 1)" or "checked (0 to 100)") or "not checked"),
        ("stun containers=%s"):format(containersOK == nil and "not built yet"
            or (containersOK and "ok" or "MISSING (no CustomAuraContainerTemplate)")),
        lo and ("Judgement of Command now: %d-%d, %d-%d on a stunned target"):format(lo, hi, slo, shi)
            or "Judgement of Command range: tooltip not loaded",
    }
end

-- 2026-12-20: the author plays Seal of Righteousness now, so the Judgement of
-- Command stun box goes off once per character (the setting can turn it back on)
local baseInit = M.onInit
M.onInit = function(...)
    if ns.cdb and not ns.cdb.sorSwitch then
        ns.cdb.sorSwitch = true
        if ns.db and ns.db.plates then ns.db.plates.stunBox = false end
    end
    if baseInit then return baseInit(...) end
end

ns:RegisterModule("Plates", M)
