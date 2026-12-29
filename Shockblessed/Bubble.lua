-------------------------------------------------------------------------------
-- Shockblessed -- Bubble.lua
--
-- "Do not attack": an enemy with an immunity up (Divine Shield, Blessing of
-- Protection, Ice Block ...) gets a bright red nameplate, and a warning in
-- the middle of the screen when it is your target.
--
-- Two ways of knowing, per unit:
--   read     while the client lets addons read enemy buffs, they are compared
--            with IMMUNE below: exact, and the warning names the spell
--   engine   while they are withheld (fights, battlegrounds), an engine aura
--            container shows the red look by itself. On an enemy the engine
--            IGNORES a list of spell ids for buffs (it would light up for any
--            buff), so the container asks for the game's own two classes, big
--            defensives and external defensives. Which spells are in them is
--            Blizzard's choice: some that are no immunity (Shield Wall) can
--            light up too, and the warning therefore shows the spell's icon.
--
-- Nothing inside an engine aura button gets a script or a hook (taint).
-- Plates.lua owns the overlays and calls Build / Attach / Detach.
-------------------------------------------------------------------------------
local _, ns = ...

local B = {}
ns.Bubble = B

local RED = { 1.00, 0.05, 0.05 }
local LABEL = "DON'T ATTACK"
local ICON = 44

-- Any rank matches by name as well, so ids special to this client are found.
local IMMUNE = {
    { 642, 1020 },              -- Divine Shield
    { 498, 5573 },              -- Divine Protection
    { 1022, 5599, 10278 },      -- Blessing of Protection
    { 11958, 27619, 45438 },    -- Ice Block
    { 19753 },                  -- Divine Intervention
    { 3169 },                   -- Limited Invulnerability Potion
    { 17624 },                  -- Flask of Petrification
}
local SLOTS = {
    { "bubble", "HELPFUL|BIG_DEFENSIVE" },
    { "external", "HELPFUL|EXTERNAL_DEFENSIVE|!BIG_DEFENSIVE" },
}

local ids, names = {}, {}
for _, ranks in ipairs(IMMUNE) do
    for _, id in ipairs(ranks) do ids[id] = true end
end

local byUnit = {}           -- nameplate unit -> overlay
local warn                  -- the warning in the middle of the screen
local demoUntil = 0

local function DB() return ns.db.plates end

local function LearnNames()
    for _, ranks in ipairs(IMMUNE) do
        for _, id in ipairs(ranks) do
            local ok, name = pcall(C_Spell.GetSpellName, id)
            name = ok and ns.Plain(name) or nil
            if name then names[name] = true end
        end
    end
end

-------------------------------------------------------------------------------
-- Reading
-------------------------------------------------------------------------------
local function Withheld()
    local f = C_Secrets and C_Secrets.ShouldAurasBeSecret
    if not f then return InCombatLockdown() and true or false end
    local ok, v = pcall(f)
    return not ok or ns.IsSecret(v) or v == true
end

-- What classes the game puts a real immunity in, noted when it can be read.
local function NoteClass(unit, aura, name)
    local f, id = C_UnitAuras.IsAuraFilteredOutByInstanceID, ns.Plain(aura.auraInstanceID)
    if not f or not id then return end
    local function has(filter)
        local ok, out = pcall(f, unit, id, filter)
        if not ok or ns.IsSecret(out) or out == nil then return "?" end
        return out and "no" or "yes"
    end
    ns:Diag("bubble.class." .. name, ("big defensive %s, external %s"):format(
        has("HELPFUL|BIG_DEFENSIVE"), has("HELPFUL|EXTERNAL_DEFENSIVE")))
end

-- The immunity on the unit: its name and icon; false when there is none; nil
-- when the client does not let us look.
local function Scan(unit)
    if Withheld() then return nil end
    for i = 1, 60 do
        local ok, aura = pcall(C_UnitAuras.GetAuraDataByIndex, unit, i, "HELPFUL")
        if not ok or ns.IsSecret(aura) then return nil end
        if type(aura) ~= "table" then return false end
        local id, name = aura.spellId, aura.name
        if ns.IsSecret(id) or ns.IsSecret(name) then return nil end
        if (id and ids[id]) or (name and names[name]) then
            name = name or "Immune"
            NoteClass(unit, aura, name)
            return name, ns.Plain(aura.icon)
        end
    end
    return false
end

-------------------------------------------------------------------------------
-- Drawing. `owner` is our own frame or, while it is being set up, the
-- engine's aura button; `area` is the bar or the warning's box.
-------------------------------------------------------------------------------
local function Edges(owner, area, from, to, make)
    for _, e in ipairs({
        { "TOPLEFT", -to, to, "TOPRIGHT", to, from },
        { "BOTTOMLEFT", -to, -from, "BOTTOMRIGHT", to, -to },
        { "TOPLEFT", -to, to, "BOTTOMLEFT", -from, -to },
        { "TOPRIGHT", from, to, "BOTTOMRIGHT", to, -to },
    }) do
        local t = make(owner)
        t:SetPoint("TOPLEFT", area, e[1], e[2], e[3])
        t:SetPoint("BOTTOMRIGHT", area, e[4], e[5], e[6])
    end
end

local function Paint(r, g, b, a)
    return function(owner)
        local t = owner:CreateTexture(nil, "OVERLAY")
        t:SetColorTexture(r, g, b, a)
        return t
    end
end

local function Pulse(texture)
    local group = texture:CreateAnimationGroup()
    local a = group:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.35)
    a:SetDuration(0.4)
    group:SetLooping("BOUNCE")
    group:Play()
end

-- Enemy bars are red already, so the look is more than a tint: a black line,
-- a thick bright border around it, a pulsing glow and the words.
local function DecoratePlate(owner, ov)
    local glow = owner:CreateTexture(nil, "BACKGROUND")
    glow:SetPoint("TOPLEFT", ov, "TOPLEFT", -10, 10)
    glow:SetPoint("BOTTOMRIGHT", ov, "BOTTOMRIGHT", 10, -10)
    glow:SetColorTexture(RED[1], RED[2], RED[3], 0.45)
    Pulse(glow)
    local wash = owner:CreateTexture(nil, "ARTWORK")
    wash:SetAllPoints(ov)
    wash:SetColorTexture(RED[1], RED[2], RED[3], 0.40)
    Edges(owner, ov, 0, 1, Paint(0, 0, 0, 1))
    Edges(owner, ov, 1, 5, Paint(RED[1], RED[2], RED[3], 1))
    local text = owner:CreateFontString(nil, "OVERLAY")
    text:SetFont(STANDARD_TEXT_FONT, 13, "THICKOUTLINE")
    text:SetPoint("BOTTOM", ov, "TOP", 0, 14)
    text:SetTextColor(1, 0.25, 0.2)
    text:SetText(LABEL)
end

-- Returns the spell icon and the small line under the words.
local function DecorateWarning(owner, area)
    local back = owner:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints(area)
    back:SetColorTexture(0.55, 0, 0, 0.55)
    Pulse(back)
    Edges(owner, area, 0, 3, Paint(RED[1], RED[2], RED[3], 1))
    local icon = owner:CreateTexture(nil, "ARTWORK")
    icon:SetSize(ICON, ICON)
    icon:SetPoint("LEFT", area, "LEFT", 8, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    local text = owner:CreateFontString(nil, "OVERLAY")
    text:SetFont(STANDARD_TEXT_FONT, 28, "THICKOUTLINE")
    text:SetPoint("TOPLEFT", area, "TOPLEFT", ICON + 20, -8)
    text:SetTextColor(1, 0.2, 0.15)
    text:SetText(LABEL)
    local small = owner:CreateFontString(nil, "OVERLAY")
    small:SetFont(STANDARD_TEXT_FONT, 13, "OUTLINE")
    small:SetPoint("BOTTOMLEFT", area, "BOTTOMLEFT", ICON + 20, 8)
    small:SetTextColor(1, 0.9, 0.85)
    small:SetText("Your target has a bubble or big defensive")
    return icon, small
end

-- The engine's container on `host`: the two classes, the same look for both.
local function BuildEngine(host, decorate)
    local ok, c = pcall(CreateFrame, "AuraContainer", nil, host, "CustomAuraContainerTemplate")
    if not ok or not c or not c.AddAuraSlot then
        ns:Diag("bubble.engine", "no aura container on this client")
        return nil
    end
    c:SetSize(20, 20)
    c:SetPoint("CENTER", host, "CENTER")
    local built = 0
    for _, slot in ipairs(SLOTS) do
        local okSlot, err = pcall(c.AddAuraSlot, c, slot[1], slot[2], {
            initializeFrame = function(button)
                button:EnableMouse(false)
                button:SetSize(20, 20)
                button:SetPoint("CENTER", c, "CENTER")
                local icon = decorate(button, host)
                if icon then button:SetIcon(icon) end
            end,
        })
        if okSlot then built = built + 1
        else ns:Diag("bubble.engine." .. slot[1], "refused: " .. tostring(err)) end
    end
    c:SetEnabled(false)
    c:Hide()
    return built > 0 and c or nil
end

-- Lights the engine's look for `unit`, or puts it out. `fresh`: the unit
-- behind the token may be another one than last time.
local function Engine(set, unit, on, fresh)
    local c = set.engine
    if not c or (set.on == on and not (on and fresh)) then return end
    set.on = on
    if on then
        c:SetUnit(unit)
        c:SetEnabled(true)
        c:Show()
        if c.UpdateAllAuras then pcall(c.UpdateAllAuras, c) end
    else
        -- a disabled container keeps its last picture, so it is hidden too
        c:SetEnabled(false)
        c:Hide()
    end
end

-------------------------------------------------------------------------------
-- Absorb shields (Power Word: Shield, Ice Barrier, Mana Shield). You can
-- attack through those, so this is off by default and never warns. The
-- amount may be hidden: bars that run from 0 to 1 are full for any amount.
-------------------------------------------------------------------------------
local function BuildAbsorb(ov)
    local f = CreateFrame("Frame", nil, ov)
    f:SetAllPoints(ov)
    f.bars = {}
    Edges(f, ov, 0, 3, function(owner)
        local b = CreateFrame("StatusBar", nil, owner)
        b:SetStatusBarTexture("Interface\\Buttons\\WHITE8X8")
        b:SetStatusBarColor(RED[1], RED[2], RED[3], 1)
        b:SetMinMaxValues(0, 1)
        b:SetValue(0)
        f.bars[#f.bars + 1] = b
        return b
    end)
    return f
end

local function PaintAbsorb(ov)
    local set = ov.bubble
    local on = DB().bubble and DB().bubbleAbsorb and ov.unit and ov.hostile and UnitGetTotalAbsorbs
    if not on then
        if set.absorb then set.absorb:Hide() end
        return
    end
    set.absorb = set.absorb or BuildAbsorb(ov)
    local ok, amount = pcall(UnitGetTotalAbsorbs, ov.unit)
    if not ok or amount == nil then amount = 0 end
    for _, b in ipairs(set.absorb.bars) do b:SetValue(amount) end
    set.absorb:Show()
end

-------------------------------------------------------------------------------
-- Nameplates (called by Plates.lua)
-------------------------------------------------------------------------------
local function Refresh(ov, fresh)
    local set = ov.bubble
    if not set then return end
    local on = DB().bubble and ov.unit ~= nil and ov.hostile and true or false
    local hit = false
    if on then hit = Scan(ov.unit) end
    set.own:SetShown((on and hit and true) or (ov.unit ~= nil and GetTime() < demoUntil))
    Engine(set, ov.unit, on and hit == nil, fresh)
    PaintAbsorb(ov)
end

-- The engine part is made out of combat only; an overlay without it still
-- shows what can be read.
function B.Build(ov)
    if not ov.bubble then
        local own = CreateFrame("Frame", nil, ov)
        own:SetAllPoints(ov)
        own:Hide()
        DecoratePlate(own, ov)
        ov.bubble = { own = own, on = false }
    end
    if not ov.bubble.engine and not ov.bubble.failed and DB().bubble and not InCombatLockdown() then
        ov.bubble.engine = BuildEngine(ov, DecoratePlate)
        ov.bubble.failed = not ov.bubble.engine
    end
end

function B.Attach(ov)
    B.Build(ov)
    byUnit[ov.unit] = ov
    Refresh(ov, true)
end

function B.Detach(ov, unit)
    if unit and byUnit[unit] == ov then byUnit[unit] = nil end
    local set = ov.bubble
    if not set then return end
    set.own:Hide()
    if set.absorb then set.absorb:Hide() end
    Engine(set, nil, false)
end

-------------------------------------------------------------------------------
-- The warning for your target
-------------------------------------------------------------------------------
local function PlaceWarning()
    local p = ns.cdb.bubblePoint or { point = "CENTER", x = 0, y = 260 }
    warn:ClearAllPoints()
    warn:SetPoint(p.point, UIParent, p.point, p.x, p.y)
end

-- Built and placed out of combat only. The box itself is always "shown" and
-- draws nothing; what is inside it comes and goes.
local function BuildWarning()
    if warn or InCombatLockdown() then return end
    warn = CreateFrame("Frame", "ShockblessedBubbleWarning", UIParent)
    warn:SetSize(330, 60)
    warn:SetFrameStrata("HIGH")
    warn:SetMovable(true)
    warn:SetClampedToScreen(true)
    warn:SetScript("OnDragStart", function(self)
        if ns.moving and not InCombatLockdown() then self:StartMoving() end
    end)
    warn:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint(1)
        ns.cdb.bubblePoint = { point = point, x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
        PlaceWarning()
    end)
    PlaceWarning()
    local own = CreateFrame("Frame", nil, warn)
    own:SetAllPoints(warn)
    own:Hide()
    own.icon, own.small = DecorateWarning(own, warn)
    warn.bubble = { own = own, on = false, engine = BuildEngine(warn, DecorateWarning) }
    if ns.Mover then ns.Mover.Mark(warn, "Bubble warning") end
end

local function RefreshWarning(fresh)
    if not warn then return end
    local set, db = warn.bubble, DB()
    local on = db.enabled and db.bubble and db.bubbleWarn and ns.Plain(UnitExists("target")) ~= false
        and ns.Plain(UnitCanAttack("player", "target")) ~= false and true or false
    local hit, icon = false, nil
    if on then hit, icon = Scan("target") end
    local demo = GetTime() < demoUntil
    if hit or demo then
        set.own.icon:SetTexture(icon or C_Spell.GetSpellTexture(642) or 135896)
        set.own.small:SetText(hit and ("Your target has " .. hit) or "This is a test")
    end
    set.own:SetShown((hit and true) or demo)
    Engine(set, "target", on and hit == nil and not demo, fresh)
end

-------------------------------------------------------------------------------
-- Events, options, /sb bubble
-------------------------------------------------------------------------------
local function RefreshAll()
    for _, ov in pairs(byUnit) do Refresh(ov) end
    RefreshWarning()
end

-- what can be read changes with a fight; one frame later the client has settled
local function Soon() C_Timer.After(0, RefreshAll) end

local function OnAura(_, unit)
    unit = ns.Plain(unit)
    if not unit then return end
    if unit == "target" then RefreshWarning() end
    if byUnit[unit] then Refresh(byUnit[unit]) end
end

B.events = {
    PLAYER_ENTERING_WORLD = function()
        LearnNames()
        BuildWarning()
        Soon()
    end,
    PLAYER_REGEN_DISABLED = Soon,
    PLAYER_REGEN_ENABLED = function() BuildWarning(); Soon() end,
    ADDON_RESTRICTION_STATE_CHANGED = Soon,
    PLAYER_TARGET_CHANGED = function() RefreshWarning(true) end,
    UNIT_FACTION = function(_, unit)
        unit = ns.Plain(unit)
        if unit == "target" or unit == "player" then RefreshWarning(true) end
    end,
    UNIT_AURA = OnAura,
    UNIT_ABSORB_AMOUNT_CHANGED = function(_, unit)
        unit = ns.Plain(unit)
        local ov = unit and byUnit[unit]
        if ov and ov.bubble then PaintAbsorb(ov) end
    end,
}

B.onOptionChanged = function(path)
    if path == "plates.enabled" or path:find("^plates%.bubble") then RefreshAll() end
end

function B.Test()
    demoUntil = GetTime() + 8
    RefreshAll()
    C_Timer.After(8.1, RefreshAll)
    ns:Print("bubble test: 8 seconds of the warning, and red on every nameplate you can see.")
end

-- What the game itself says about each immunity: only the ones it calls a
-- defensive can be shown while enemy buffs are withheld.
local function ClassLines()
    local lines = {}
    for _, ranks in ipairs(IMMUNE) do
        local id = ranks[1]
        local name = ns.Plain(C_Spell.GetSpellName(id)) or ("spell " .. id)
        local answer = "the game does not say"
        for _, rank in ipairs(ranks) do
            for _, f in ipairs({ C_UnitAuras.AuraIsBigDefensive or false, C_UnitAuras.AuraIsExternalDefensive or false }) do
                local ok, v = false, nil
                if f then ok, v = pcall(f, rank) end
                if ok and not ns.IsSecret(v) and v ~= nil then
                    if v then answer = "yes" elseif answer ~= "yes" then answer = "not a big defensive (could still count as an external one)" end
                end
            end
        end
        local seen = ns.db.diag and ns.db.diag["bubble.class." .. name]
        lines[#lines + 1] = name .. ": " .. answer .. (seen and ("; seen live: " .. seen.text) or "")
    end
    return lines
end

B.slash = {
    bubble = {
        desc = "red plates for immune enemies on|off, test, or check what the game can show in a fight",
        run = function(args)
            args = (args or ""):lower()
            if args:match("^%s*test") then return B.Test() end
            if args:match("^%s*check") then
                Scan("player")          -- your own bubble, when one is up, is an example too
                ns:Print("can be shown in a fight, when enemy buffs are hidden from addons:")
                for _, line in ipairs(ClassLines()) do print("  " .. line) end
                return
            end
            if args:match("^%s*reset") then
                ns.cdb.bubblePoint = nil
                if warn and not InCombatLockdown() then PlaceWarning() end
                return
            end
            local v = ns:ParseToggle(args)
            if v == nil then v = not DB().bubble end
            ns:SetOption("plates.bubble", v)
            ns:Print("red plates for immune enemies " .. (v and "on" or "off"))
        end,
    },
}

B.dump = function()
    local lines = { ("on=%s warning=%s absorbs=%s engine=%s enemy buffs %s"):format(tostring(DB().bubble),
        tostring(DB().bubbleWarn), tostring(DB().bubbleAbsorb),
        warn and (warn.bubble.engine and "ok" or "MISSING") or "not built yet",
        Withheld() and "withheld now" or "readable now") }
    for _, line in ipairs(ClassLines()) do lines[#lines + 1] = line end
    return lines
end

ns:RegisterModule("Bubble", B)
