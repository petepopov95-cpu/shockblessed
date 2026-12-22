-------------------------------------------------------------------------------
-- Shockblessed -- Procs.lua
--
-- A movable icon for the Revelation proc (the weapon enchant's "next
-- non-periodic spell crits" buff). It is on screen only while the buff is up.
--
-- Your own auras are secret in combat, so the icon is drawn the same way as
-- the nameplate stun box: an engine aura container bound to "player" and
-- filtered to the buff id shows and hides the icon by itself.
--
-- The countdown (seconds and a wheel) is handed to the same engine button
-- (SetDurationText / SetDurationCooldown), so it starts the moment the buff
-- lands, in combat too. Our own overlay frame is only the fallback for a
-- client whose button lacks those two methods.
-------------------------------------------------------------------------------
local _, ns = ...

local M = {}
ns.Procs = M

local BUFF = ns.SpellData.revelationBuff
local FALLBACK_ICON = "Interface\\Icons\\Spell_Holy_MindVision"

local DEFAULT_DURATION = 10

local holder, container, button, placeholder
local mine                         -- our own icon with the wheel and the seconds
local active = false               -- the buff is up, as far as we can tell
local mode                         -- "plain" | "object" | "guess": where the timing comes from
local startedAt, runsFor           -- plain and guess timing
local durationObject               -- object timing (the engine's own duration handle)
local buffName
local probeUp = false              -- the engine's icon is on screen (told by a frame inside it)
local OnIconShown, OnIconHidden
local engineText, engineWheel      -- the engine itself draws the seconds / the wheel inside its icon

local function DB() return ns.db.procs end
local function Texture() return C_Spell.GetSpellTexture(BUFF) or FALLBACK_ICON end

local function ApplyPosition()
    local p = ns.cdb.iconPoint
    holder:ClearAllPoints()
    holder:SetPoint(p.point or "CENTER", UIParent, p.point or "CENTER", p.x or 0, p.y or 180)
end

local function ApplySize()
    local size = DB().size
    holder:SetSize(size, size)
    if mine then mine.seconds:SetFont(STANDARD_TEXT_FONT, math.max(14, math.floor(size * 0.42)), "THICKOUTLINE") end
    if button then pcall(function() button:SetSize(size, size) end) end    -- refused once the button is forbidden
end

-- The buff's length: learned from a readable aura, else read from the spell's
-- description ("... for 10 sec"), else a guess.
local function KnownDuration()
    local learned = ns.cdb.revelationDuration
    if type(learned) == "number" and learned > 0 then return learned end
    local text = ns.Plain(C_Spell.GetSpellDescription and C_Spell.GetSpellDescription(BUFF))
    local n = type(text) == "string" and tonumber(text:match("(%d+) sec"))
    return n or DEFAULT_DURATION
end

-- The icon's look: icon, pulsing glow and the name under it.
local function Decorate(parent, withIcon, labelText, texture, calm)
    local icon = parent:CreateTexture(nil, "ARTWORK")
    icon:SetAllPoints()
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if withIcon then icon:SetTexture(texture or Texture()) end

    if calm then return icon end      -- a buff that is up most of the fight: no glow, no name
    local glow = parent:CreateTexture(nil, "OVERLAY")
    glow:SetPoint("TOPLEFT", -8, 8)
    glow:SetPoint("BOTTOMRIGHT", 8, -8)
    glow:SetTexture("Interface\\SpellActivationOverlay\\IconAlert")
    glow:SetTexCoord(0.00781250, 0.50781250, 0.27734375, 0.52734375)
    glow:SetBlendMode("ADD")
    local pulse = glow:CreateAnimationGroup()
    local a = pulse:CreateAnimation("Alpha")
    a:SetFromAlpha(1)
    a:SetToAlpha(0.35)
    a:SetDuration(0.5)
    pulse:SetLooping("BOUNCE")
    pulse:Play()

    local label = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("TOP", parent, "BOTTOM", 0, -2)
    label:SetText(labelText or "REVELATION")
    label:SetTextColor(0.55, 0.9, 1)
    return icon
end

-------------------------------------------------------------------------------
-- Signals that the engine's icon came or went.
--
-- In combat the buff cannot be read, and a frame placed inside the engine's
-- button gets no OnShow (seen on 2026-12-19: proc.probe.* never recorded).
-- So three other signals are watched; whichever fires first drives our
-- countdown, and each one is noted in the diagnostics:
--   hook   our hooks on the button and on the icon texture we hand it, in
--          case the engine shows, hides or re-textures them through Lua
--   count  a counting method of the container ("...Count", "Num..."), polled
--   size   the container's own size, if it follows its shown buttons
-------------------------------------------------------------------------------
function M.MethodNames(obj, keep, limit)
    local names = {}
    local mt = getmetatable(obj)
    local index = mt and mt.__index
    if type(index) ~= "table" then return "no method table (" .. type(index) .. ")" end
    for name in pairs(index) do
        if type(name) == "string" and (not keep or keep(name)) then names[#names + 1] = name end
    end
    table.sort(names)
    if limit and #names > limit then for i = #names, limit + 1, -1 do names[i] = nil end end
    return table.concat(names, " ")
end

local function Signal(kind, value)
    ns:Diag("proc.signal." .. kind, ns.IsSecret(value) and "withheld" or tostring(value))
end

-- Hooks on the engine's button and our icon texture (only possible while
-- initializeFrame runs; the button is forbidden afterwards).
function M.WatchEngine(b, icon)
    local function hook(obj, name, label, onCall)
        if type(obj[name]) ~= "function" then return end
        pcall(hooksecurefunc, obj, name, function(_, a1)
            Signal(label .. "." .. name, a1)
            onCall(a1)
        end)
    end
    local function shown() if not probeUp then OnIconShown("hook") end end
    local function hidden() if probeUp then OnIconHidden("hook") end end
    for _, pair in ipairs({ { b, "button" }, { icon, "icon" } }) do
        local obj, label = pair[1], pair[2]
        hook(obj, "Show", label, shown)
        hook(obj, "Hide", label, hidden)
        hook(obj, "SetShown", label, function(v)
            if ns.IsSecret(v) then return end
            if v then shown() else hidden() end
        end)
    end
    hook(icon, "SetTexture", "icon", function(v)
        if v == nil then hidden() else shown() end
    end)
end

local counters, lastCount, lastSize
-- polled with the OnUpdate: returns true / false when a signal says the
-- icon is up / gone, nil when nothing tells
local function PollContainer()
    if not container then return nil end
    if counters == nil then
        counters = {}
        local mt = getmetatable(container)
        local index = mt and mt.__index
        if type(index) == "table" then
            for name, fn in pairs(index) do
                if type(name) == "string" and type(fn) == "function" and name:find("^Get")
                    and (name:find("Count") or name:find("Num")) then
                    counters[#counters + 1] = name
                end
            end
        end
        ns:Diag("proc.containerMethods", M.MethodNames(container, nil, 80))
    end
    local verdict
    for _, name in ipairs(counters) do
        local ok, v = pcall(container[name], container)
        v = ok and ns.Plain(v) or nil
        if type(v) == "number" then
            if v ~= (lastCount and lastCount[name]) then
                lastCount = lastCount or {}
                lastCount[name] = v
                Signal("count." .. name, v)
            end
            verdict = v > 0
        end
    end
    local ok, w = pcall(container.GetWidth, container)
    w = ok and ns.Plain(w) or nil
    if w and w ~= lastSize then
        lastSize = w
        Signal("size", math.floor(w))
    end
    return verdict
end

-- The engine's aura container: it shows the icon by itself, also when the
-- addon can read nothing. Its button is forbidden to us after setup, and
-- frames placed inside it are not drawn, so it carries the plain icon only.
local function BuildContainer()
    local ok, c = pcall(CreateFrame, "AuraContainer", nil, holder, "CustomAuraContainerTemplate")
    if not ok or not c or not c.AddAuraSlot then return nil end
    c:SetAllPoints(holder)
    c:AddAuraSlot("revelation", "HELPFUL", {
        candidateFilters = { includeSpellIDs = { [BUFF] = true } },
        initializeFrame = function(b)
            button = b
            b:EnableMouse(false)
            b:SetSize(DB().size, DB().size)
            b:SetPoint("CENTER", c, "CENTER")
            local icon = Decorate(b, false)
            b:SetIcon(icon)
            -- The engine can drive a countdown itself, from the aura's real
            -- duration, the instant the buff lands and also in combat: hand
            -- it a text and a wheel that live inside its button (Blizzard's
            -- CustomAuraButton: SetDurationText / SetDurationCooldown).
            -- Nothing here gets a script of ours: children of the button
            -- share its secret aspects (taint, live 19 Dec).
            local report = {}
            local want = ns.cdb.procEngine ~= false         -- /sb icon own switches back to our own overlay
            if not want then
                report[#report + 1] = "switched off by /sb icon own"
            end
            if want and type(b.SetDurationText) == "function" then
                local fs = b:CreateFontString(nil, "OVERLAY", nil, 7)
                fs:SetFont(STANDARD_TEXT_FONT, math.max(14, math.floor(DB().size * 0.42)), "THICKOUTLINE")
                fs:SetPoint("CENTER", b, "CENTER", 0, 0)
                fs:SetTextColor(1, 1, 1)
                local ok, err = pcall(b.SetDurationText, b, fs)
                if not ok then ok, err = pcall(b.SetDurationText, b, fs, {}) end
                engineText = ok
                report[#report + 1] = "text " .. (ok and "ok" or ("refused: " .. tostring(err)))
                if not ok then fs:Hide() end
            else
                report[#report + 1] = "text: no SetDurationText on this client"
            end
            if not want then
                -- nothing
            elseif type(b.SetDurationCooldown) == "function" then
                local okc, cd = pcall(CreateFrame, "Cooldown", nil, b)
                if okc and cd then
                    cd:SetAllPoints(b)
                    pcall(function()
                        cd:SetReverse(true)
                        cd:SetDrawSwipe(true)
                        cd:SetSwipeColor(0, 0, 0, 0.7)
                        cd:SetDrawEdge(true)
                        -- its own numbers only when the text above was refused
                        cd:SetHideCountdownNumbers(engineText and true or false)
                    end)
                    local ok, err = pcall(b.SetDurationCooldown, b, cd)
                    engineWheel = ok
                    report[#report + 1] = "wheel " .. (ok and "ok" or ("refused: " .. tostring(err)))
                    if not ok then cd:Hide() end
                else
                    report[#report + 1] = "wheel: no Cooldown frame (" .. tostring(cd) .. ")"
                end
            else
                report[#report + 1] = "wheel: no SetDurationCooldown on this client"
            end
            ns:Diag("proc.engineTimer", table.concat(report, "; "))
            -- note what this client's aura button can do, for later
            ns:Diag("proc.buttonMethods", M.MethodNames(b, function(n) return not n:find("^Get") end, 80))
        end,
    })
    c:SetUnit("player")
    return c
end

-- Our own icon, drawn on our own frame above the engine's: this is the one
-- with the wheel and the number.
local function BuildMine()
    mine = CreateFrame("Frame", nil, holder)
    mine:SetAllPoints()
    mine:SetFrameLevel(holder:GetFrameLevel() + 10)
    Decorate(mine, true)

    -- the wheel: the icon darkens clockwise as the buff runs out
    local cd = CreateFrame("Cooldown", nil, mine, "CooldownFrameTemplate")
    cd:SetAllPoints()
    cd:SetReverse(true)
    cd:SetDrawSwipe(true)
    cd:SetSwipeColor(0, 0, 0, 0.75)
    cd:SetDrawEdge(true)
    cd:SetHideCountdownNumbers(true)      -- our own number is drawn instead
    mine.cooldown = cd

    local top = CreateFrame("Frame", nil, mine)
    top:SetAllPoints()
    top:SetFrameLevel(cd:GetFrameLevel() + 2)
    mine.seconds = top:CreateFontString(nil, "OVERLAY")
    mine.seconds:SetFont(STANDARD_TEXT_FONT, math.max(14, math.floor(DB().size * 0.42)), "THICKOUTLINE")
    mine.seconds:SetPoint("CENTER", 0, 0)
    mine:Hide()
end

-------------------------------------------------------------------------------
-- Is the buff up, and for how long?
--
-- Three sources, best first:
--   plain   the aura's own times, when the client lets us read them
--   object  the engine's duration handle for the aura: it cannot be read, but
--           the wheel and the text widget accept it directly
--   guess   the buff's known length, counted from when we first saw it
-------------------------------------------------------------------------------
local function FindAura()
    local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, BUFF)
    if not ok then
        ns:Diag("proc.byId", "error: " .. tostring(aura))
        aura = nil
    end
    if aura == nil and C_UnitAuras.GetAuraDataBySpellName then
        buffName = buffName or ns.Plain(C_Spell.GetSpellName(BUFF))
        if buffName then
            local ok2, byName = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", buffName, "HELPFUL")
            if ok2 then aura = byName end
        end
    end
    if ns.IsSecret(aura) then
        ns:Diag("proc.find", "the aura itself is withheld")
        return nil
    end
    return aura
end

local function SetTiming(aura)
    local expires, duration = ns.Plain(aura.expirationTime), ns.Plain(aura.duration)
    if expires and duration and duration > 0 then
        mode, startedAt, runsFor = "plain", expires - duration, duration
        ns.cdb.revelationDuration = duration
        mine.cooldown:SetCooldown(startedAt, runsFor)
        return
    end
    local id = ns.Plain(aura.auraInstanceID)
    if id and C_UnitAuras.GetAuraDuration and mine.cooldown.SetCooldownFromDurationObject then
        local ok, object = pcall(C_UnitAuras.GetAuraDuration, "player", id)
        if ok and object and pcall(mine.cooldown.SetCooldownFromDurationObject, mine.cooldown, object) then
            mode, durationObject = "object", object
            return
        end
    end
    if mode ~= "guess" then
        mode, startedAt, runsFor = "guess", GetTime(), KnownDuration()
        mine.cooldown:SetCooldown(startedAt, runsFor)
    end
end

local function Update(fromEvent)
    if not mine or not DB().enabled then return end
    if engineText or engineWheel then
        -- the engine's icon carries the real countdown: no second one on top
        if mine:IsShown() then mine:Hide() end
        active = false
        -- still learn the buff's length when it can be read
        local aura = FindAura()
        local d = aura and ns.Plain(aura.duration)
        if d and d > 0 then ns.cdb.revelationDuration = d end
        return
    end
    local aura = FindAura()
    ns:Diag((InCombatLockdown() and "proc.inCombat." or "proc.outOfCombat.") .. (aura and "found" or "notFound"), "")
    if not aura then
        if active and not probeUp then
            active, mode, durationObject = false, nil, nil
            mine:Hide()
        end
        return
    end
    if not active or fromEvent then
        active = true
        if fromEvent and mode == "guess" then mode = nil end      -- a fresh proc restarts the guess
        SetTiming(aura)
        mine:Show()
        ns:Diag("proc.shown", "timing from " .. tostring(mode))
    end
end

-- The engine's icon appeared: the buff is up, whatever else can be read.
-- Start counting from the buff's known length right away.
OnIconShown = function(via)
    probeUp = true
    if engineText or engineWheel then return end
    ns:Diag("proc.probe.show", "engine icon shown, told by " .. tostring(via or "probe"))
    if not mine or not DB().enabled then return end
    local aura = FindAura()
    active = true
    if aura then
        mode = nil
        SetTiming(aura)
    else
        mode, startedAt, runsFor = "guess", GetTime(), KnownDuration()
        mine.cooldown:SetCooldown(startedAt, runsFor)
    end
    mine:Show()
    ns:Diag("proc.shown", "icon appeared; timing from " .. tostring(mode))
end

OnIconHidden = function(via)
    probeUp = false
    ns:Diag("proc.probe.hide", "engine icon hidden, told by " .. tostring(via or "probe"))
    if mine and active then
        active, mode, durationObject = false, nil, nil
        mine:Hide()
    end
end

-- The seconds left, drawn every frame while the buff is up.
local function PaintSeconds()
    local text = mine.seconds
    if mode == "object" then
        -- the remaining time is withheld from addons, but the text widget takes it
        local ok = pcall(function() text:SetFormattedText("%.0f", durationObject:GetRemainingDuration()) end)
        if not ok then
            ns:Diag("proc.objectText", "the text widget refused the duration; falling back to the known length")
            mode, startedAt, runsFor = "guess", GetTime(), KnownDuration()
        end
        text:SetTextColor(1, 1, 1)
        return
    end
    local left = (startedAt or 0) + (runsFor or 0) - GetTime()
    if left <= 0 then
        text:SetText("")
    elseif left < 3 then
        text:SetFormattedText("%.1f", left)
        text:SetTextColor(1, 0.3, 0.25)
    else
        text:SetFormattedText("%d", math.ceil(left))
        text:SetTextColor(1, 1, 1)
    end
end

-------------------------------------------------------------------------------
-- More proc icons in the same style. Until dragged somewhere else, one with
-- `beside` sits that many places to the right of the Revelation icon. Each is its own small
-- holder with an engine aura container filtered to the buff; the engine
-- shows the icon and drives seconds and wheel. No overlay of our own.
-------------------------------------------------------------------------------
M.EXTRA = {
    { key = "emblem", label = "EMBLEM", buff = 1318930, item = 22268,
      icon = "Interface\\Icons\\INV_Jewelry_Talisman_09", x = 70, y = 180 },
    -- wowhead.com/forever: 20050 is the buff (30 s, up to 5 stacks); the others are its old ranks
    { key = "vengeance", label = "VENGEANCE", buff = 20050, more = { 20052, 20053, 20054, 20055 },
      icon = "Interface\\Icons\\Ability_Racial_Avatar", beside = 1, stacks = true, calm = true },
    -- Soulforge Armor, 4 pieces: the buff is called Crusader's Wrath (10 s)
    { key = "soulforge", label = "SOULFORGE", buff = 27499,
      icon = "Interface\\Icons\\Spell_Nature_GroundingTotem", beside = 2 },
}
local extras = {}

local function ExtraPoint(def)
    ns.cdb.procPoints = ns.cdb.procPoints or {}
    local p = ns.cdb.procPoints[def.key]
    if not p and def.beside then
        local at = ns.cdb.iconPoint
        p = { point = at.point, x = (at.x or 0) + def.beside * (DB().size + 5), y = at.y or 180 }
    end
    if not p then p = { point = "CENTER", x = def.x, y = def.y } end
    return p
end

-- Should this client use another id for a buff, it is learned by name out of
-- combat and used from the next /reload on.
local function BuffIDs(def)
    local ids = { [def.buff] = true }
    for _, id in ipairs(def.more or {}) do ids[id] = true end
    local learned = ns.cdb.procIds and ns.cdb.procIds[def.key]
    if learned then ids[learned] = true end
    return ids
end

local function LearnIDs()
    if InCombatLockdown() or not C_UnitAuras.GetAuraDataBySpellName then return end
    for _, h in ipairs(extras) do
        local def = h.def
        local name = def.beside and ns.Plain(C_Spell.GetSpellName(def.buff))
        if name then
            local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
            local id = ok and type(aura) == "table" and not ns.IsSecret(aura) and ns.Plain(aura.spellId)
            if type(id) == "number" and not h.ids[id] then
                h.ids[id] = true
                ns.cdb.procIds = ns.cdb.procIds or {}
                ns.cdb.procIds[def.key] = id
                ns:Diag("proc." .. def.key .. ".id", "this client uses " .. id)
            end
        end
    end
end

local function BuildExtra(def)
    local h = CreateFrame("Frame", "ShockblessedProc_" .. def.key, UIParent)
    h.def = def
    h:SetMovable(true)
    h:SetClampedToScreen(true)
    h:RegisterForDrag("LeftButton")
    h:SetScript("OnDragStart", function(self) self:StartMoving() end)
    h:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        ns.cdb.procPoints = ns.cdb.procPoints or {}
        ns.cdb.procPoints[def.key] = { point = point, x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
    end)
    h.placeholder = h:CreateTexture(nil, "BACKGROUND")
    h.placeholder:SetAllPoints()
    h.placeholder:SetTexture(def.beside and C_Spell.GetSpellTexture(def.buff) or def.icon)
    h.placeholder:SetAlpha(0.5)
    h.hint = h:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if def.beside then      -- neighbours: a short name underneath, so the hints do not run together
        h.hint:SetPoint("TOP", h, "BOTTOM", 0, -2)
        h.hint:SetText(def.label:lower())
    else
        h.hint:SetPoint("BOTTOM", h, "TOP", 0, 2)
        h.hint:SetText(def.label:lower() .. ": drag me")
    end
    h.ids = BuffIDs(def)
    local ok, c = pcall(CreateFrame, "AuraContainer", nil, h, "CustomAuraContainerTemplate")
    if ok and c and c.AddAuraSlot then
        c:SetAllPoints(h)
        local okSlot, err = pcall(c.AddAuraSlot, c, def.key, "HELPFUL", {
            candidateFilters = { includeSpellIDs = BuffIDs(def) },
            initializeFrame = function(b)
                b:EnableMouse(false)
                b:SetSize(DB().size, DB().size)
                b:SetPoint("CENTER", c, "CENTER")
                b:SetIcon(Decorate(b, false, def.label, nil, def.calm))
                local report = {}
                if type(b.SetDurationText) == "function" then
                    local fs = b:CreateFontString(nil, "OVERLAY", nil, 7)
                    fs:SetFont(STANDARD_TEXT_FONT, math.max(14, math.floor(DB().size * 0.42)), "THICKOUTLINE")
                    fs:SetPoint("CENTER", b, "CENTER", def.stacks and -6 or 0, def.stacks and 6 or 0)
                    local okT = pcall(b.SetDurationText, b, fs)
                    if not okT then okT = pcall(b.SetDurationText, b, fs, {}) end
                    if not okT then fs:Hide() end
                    report[#report + 1] = "text " .. (okT and "ok" or "refused")
                end
                if type(b.SetDurationCooldown) == "function" then
                    local okc, cd = pcall(CreateFrame, "Cooldown", nil, b)
                    if okc and cd then
                        cd:SetAllPoints(b)
                        pcall(function()
                            cd:SetReverse(true); cd:SetDrawSwipe(true); cd:SetSwipeColor(0, 0, 0, 0.7)
                            cd:SetDrawEdge(true); cd:SetHideCountdownNumbers(true)
                        end)
                        local okW = pcall(b.SetDurationCooldown, b, cd)
                        if not okW then cd:Hide() end
                        report[#report + 1] = "wheel " .. (okW and "ok" or "refused")
                    end
                end
                if def.stacks and type(b.SetApplicationCount) == "function" then
                    -- above the wheel; the engine writes the number, in combat too
                    local top = CreateFrame("Frame", nil, b)
                    top:SetAllPoints(b)
                    pcall(function() top:SetFrameLevel(b:GetFrameLevel() + 5) end)
                    local n = top:CreateFontString(nil, "OVERLAY", nil, 7)
                    n:SetFont(STANDARD_TEXT_FONT, math.max(14, math.floor(DB().size * 0.4)), "THICKOUTLINE")
                    n:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", 4, -4)
                    n:SetTextColor(1, 0.82, 0.2)
                    local okN = pcall(b.SetApplicationCount, b, n)
                    if not okN then okN = pcall(b.SetApplicationCount, b, n, {}) end
                    if not okN then n:Hide() end
                    report[#report + 1] = "stacks " .. (okN and "ok" or "refused")
                end
                ns:Diag("proc." .. def.key, #report > 0 and table.concat(report, "; ") or "icon only (no countdown methods)")
            end,
        })
        if okSlot then pcall(c.SetUnit, c, "player"); h.container = c
        else ns:Diag("proc." .. def.key, "slot refused: " .. tostring(err)) end
    else
        ns:Diag("proc." .. def.key, "no aura container on this client")
    end
    extras[#extras + 1] = h
    return h
end

-- An icon can be switched off by itself (procs.hide). The engine's container
-- is only shown, hidden or switched out of combat.
local function ShowIcon(key, frame, box)
    local db = DB()
    local on = db.enabled and not (db.hide and db.hide[key]) and true or false
    if frame.sbOn == on then return end
    ns:AfterCombat("proc-show-" .. key, function()
        frame.sbOn = on
        frame:SetShown(on)
        if box then pcall(box.SetEnabled, box, on) end
    end)
end

local function RefreshExtras()
    local db = DB()
    for _, h in ipairs(extras) do
        local p = ExtraPoint(h.def)
        h:SetSize(db.size, db.size)
        h:ClearAllPoints()
        h:SetPoint(p.point or "CENTER", UIParent, p.point or "CENTER", p.x or 0, p.y or 180)
        ShowIcon(h.def.key, h, h.container)
        local unlocked = not db.locked
        h:EnableMouse(unlocked)
        h.placeholder:SetShown(unlocked)
        h.hint:SetShown(unlocked)
    end
end

local function Build()
    holder = CreateFrame("Frame", "ShockblessedProcIcon", UIParent)
    holder:SetMovable(true)
    holder:SetClampedToScreen(true)
    holder:RegisterForDrag("LeftButton")
    holder:SetScript("OnDragStart", function(self) self:StartMoving() end)
    holder:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        ns.cdb.iconPoint = { point = point, x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
    end)

    -- shown while unlocked, so there is something to drag
    placeholder = holder:CreateTexture(nil, "BACKGROUND")
    placeholder:SetAllPoints()
    placeholder:SetTexture(Texture())
    placeholder:SetAlpha(0.5)
    local hint = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("BOTTOM", holder, "TOP", 0, 2)
    hint:SetText("revelation: drag me")
    holder.hint = hint

    container = BuildContainer()
    BuildMine()
    for _, def in ipairs(M.EXTRA) do pcall(BuildExtra, def) end

    -- checks ten times a second whether the buff is up, and paints the number
    local since = 0
    holder:SetScript("OnUpdate", function(_, elapsed)
        since = since + elapsed
        if since >= 0.1 then
            since = 0
            Update(false)
            local up = PollContainer()
            if up == true and not probeUp then OnIconShown("count")
            elseif up == false and probeUp then OnIconHidden("count") end
        end
        -- a guessed countdown that ran out with no signal to end it
        if active and mode == "guess" and probeUp and (startedAt or 0) + (runsFor or 0) + 1 < GetTime() then
            OnIconHidden("timeout")
        end
        if active then PaintSeconds() end
    end)
end

function M.Refresh()
    if not holder then return end
    local db = DB()
    ApplySize()
    ApplyPosition()
    ShowIcon("revelation", holder, container)
    local unlocked = not db.locked
    holder:EnableMouse(unlocked)
    placeholder:SetShown(unlocked)
    holder.hint:SetShown(unlocked)
    RefreshExtras()
end

M.onInit = function()
    Build()
    M.Refresh()
end

M.events = {
    UNIT_AURA = function(_, unit, info)
        if unit ~= "player" or not holder then return end
        -- what the event tells in combat, for the next fix
        -- in combat the payload itself is secret: never index it directly
        if InCombatLockdown() and type(info) == "table" then
            local ok, msg = pcall(function()
                local added = info.addedAuras
                if ns.IsSecret(added) then return "addedAuras withheld" end
                if type(added) ~= "table" or added[1] == nil then return nil end
                local a = added[1]
                if ns.IsSecret(a) then return "aura withheld" end
                return "instance id " .. (ns.IsSecret(a.auraInstanceID) and "withheld" or tostring(a.auraInstanceID))
            end)
            if ok and msg then ns:Diag("proc.event.added", msg) end
        end
        Update(true)
        LearnIDs()
    end,
}

M.onOptionChanged = function(path)
    if path:find("^procs%.") then M.Refresh() end
end

M.slash = {
    icon = {
        desc = "Revelation icon: on, off, lock, unlock, reset, engine or own",
        run = function(args)
            local a = (args or ""):match("^%s*(%S*)"):lower()
            if a == "lock" or a == "unlock" then
                ns:SetOption("procs.locked", a == "lock")
                ns:Print("Revelation icon " .. a .. "ed")
            elseif a == "own" or a == "engine" then
                ns.cdb.procEngine = a == "engine"
                ns:Print(a == "engine" and "Revelation countdown: drawn by the game inside its icon. /reload to apply."
                    or "Revelation countdown: my own overlay (starts late in combat). /reload to apply.")
            elseif a == "reset" then
                ns.cdb.iconPoint = { point = "CENTER", x = 0, y = 180 }
                ns.cdb.procPoints = nil
                M.Refresh()
                ns:Print("Revelation icon moved back to the centre")
            else
                local v = ns:ParseToggle(args)
                if v == nil then v = not DB().enabled end
                ns:SetOption("procs.enabled", v)
                ns:Print("Revelation icon " .. (v and "on" or "off"))
            end
        end,
    },
}

M.dump = function()
    local p = ns.cdb.iconPoint
    return {
        ("enabled=%s locked=%s size=%d at %s %d,%d"):format(tostring(DB().enabled),
            tostring(DB().locked), DB().size, tostring(p.point), p.x or 0, p.y or 0),
        ("countdown: buff lasts %ds (%s)"):format(KnownDuration(),
            ns.cdb.revelationDuration and "learned from the aura" or "not seen yet, from the tooltip or a guess"),
        ("countdown drawn by the engine: seconds %s, wheel %s"):format(engineText and "yes" or "no", engineWheel and "yes" or "no"),
        container and "drawn by the engine's aura container (works in combat)"
            or "no aura container on this client: out-of-combat aura reads only",
    }
end

ns:RegisterModule("Procs", M)
