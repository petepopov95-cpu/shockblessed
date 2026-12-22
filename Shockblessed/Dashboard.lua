-------------------------------------------------------------------------------
-- Shockblessed -- Dashboard.lua
--
-- The ready square: a block of icons in the middle of the screen, there only
-- during a fight. A spell shows up in its place when it can be pressed and is
-- gone while it cannot, so whatever you see is worth pressing. Places follow
-- the order of your action bars, and each icon carries your key for it.
--
-- What this client lets an addon know in a fight:
--   * whether a cooldown runs (isActive, isOnGCD, isEnabled) and whether a
--     spell is usable are never secret; how long is left is, so the end of a
--     cooldown comes from the engine's own Cooldown widget
--   * your buffs are secret, so the seal and Divine Favor are engine aura
--     containers that show and hide their own buttons
-------------------------------------------------------------------------------
local _, ns = ...

local M = {}
ns.Dashboard = M

local TILE, SMALL, GAP, PER_ROW = 48, 38, 8, 4
local SEALS = {
    "Seal of Righteousness", "Seal of Command", "Seal of the Crusader",
    "Seal of Wisdom", "Seal of Light", "Seal of Justice", "Seal of Fury",
}
-- Combat spells only (Kaladin, 22 Dec). This order is used for spells that are
-- on no action bar; a spell you do not know is left out.
local SPELLS = {
    "Judgement", "Holy Shock", "Holy Strike", "Hammer of Justice", "Hammer of Wrath",
    "Exorcism", "Consecration", "Divine Favor", "Repentance", "Holy Wrath",
}
-- the smaller bottom row
local EMERGENCY = { "Lay on Hands", "Divine Shield", "Blessing of Protection" }
M.SPELLS, M.EMERGENCY = SPELLS, EMERGENCY      -- the settings page lists them
-- these do nothing to any other kind of enemy
local HOLY_ONLY = { ["Exorcism"] = true, ["Holy Wrath"] = true }
-- first action slot and key binding name of each bar, in reading order
local BARS = {
    { 1, "ACTIONBUTTON" }, { 61, "MULTIACTIONBAR1BUTTON" }, { 49, "MULTIACTIONBAR2BUTTON" },
    { 25, "MULTIACTIONBAR3BUTTON" }, { 37, "MULTIACTIONBAR4BUTTON" }, { 145, "MULTIACTIONBAR5BUTTON" },
    { 157, "MULTIACTIONBAR6BUTTON" }, { 169, "MULTIACTIONBAR7BUTTON" },
}
local MEDIA = (ns.Theme and ns.Theme.MEDIA or "Interface\\AddOns\\Shockblessed\\Media\\")

local bar, sealTile, tiles = nil, nil, {}
local made = {}                     -- spell name -> tile, reused when the spellbook changes

local fighting = false

local function DB() return ns.db.dashboard end

local function KnownSpell(name)
    local info = C_Spell.GetSpellInfo(name)
    if not info or not info.spellID then return nil end
    if IsPlayerSpell and not IsPlayerSpell(info.spellID) then return nil end
    return info
end
M.KnownSpell = KnownSpell

-- the painted picture of a spell, or the game's own
local function Picture(name, info)
    local I = ns.SpellIcons
    local key = I and I.IsOn() and I.MAP[name]
    return key and (MEDIA .. "sb_spell_" .. key) or info and info.iconID
end

local function NewTile(parent, size)
    size = size or TILE
    local t = CreateFrame("Frame", nil, parent)
    t:SetSize(size, size)
    t.size = size
    local bg = t:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", -1, 1)
    bg:SetPoint("BOTTOMRIGHT", 1, -1)
    bg:SetColorTexture(0, 0, 0, 0.8)
    t.border = bg
    t.icon = t:CreateTexture(nil, "ARTWORK")
    t.icon:SetAllPoints()
    t.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    -- the frame sits above the engine's seal picture
    local top = CreateFrame("Frame", nil, t)
    top:SetAllPoints()
    top:SetFrameLevel(t:GetFrameLevel() + 6)
    top:EnableMouse(false)
    local frame = top:CreateTexture(nil, "OVERLAY")
    frame:SetTexture(MEDIA .. "sb_ui_button_frame")
    frame:SetPoint("TOPLEFT", -size * 0.09, size * 0.09)
    frame:SetPoint("BOTTOMRIGHT", size * 0.09, -size * 0.09)
    t.key = top:CreateFontString(nil, "OVERLAY")
    t.key:SetFont(STANDARD_TEXT_FONT, math.floor(size * 0.36), "THICKOUTLINE")
    t.key:SetPoint("TOPRIGHT", 1, 1)
    t.key:SetTextColor(1, 0.93, 0.72)
    -- one flash of light when the spell comes back
    local flash = top:CreateTexture(nil, "OVERLAY", nil, 2)
    flash:SetTexture(MEDIA .. "sb_ui_button_proc")
    flash:SetBlendMode("ADD")
    flash:SetPoint("TOPLEFT", -size * 0.3, size * 0.3)
    flash:SetPoint("BOTTOMRIGHT", size * 0.3, -size * 0.3)
    flash:SetAlpha(0)
    t.flash = flash:CreateAnimationGroup()
    local fade = t.flash:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0)
    fade:SetDuration(0.6)
    return t
end

-- An engine aura slot drawn over `tile`: visible only while one of `ids` is
-- on the player. Returns the container, or nil on a client without them.
local function AuraOverlay(tile, key, ids, decorate)
    local ok, c = pcall(CreateFrame, "AuraContainer", nil, tile, "CustomAuraContainerTemplate")
    if not ok or not c or not c.AddAuraSlot then return nil end
    c:SetAllPoints(tile)
    c:SetFrameLevel(tile:GetFrameLevel() + 3)
    c:AddAuraSlot(key, "HELPFUL", {
        candidateFilters = { includeSpellIDs = ids },
        initializeFrame = function(b)
            b:EnableMouse(false)
            b:SetAllPoints(c)
            decorate(b)
        end,
    })
    c:SetUnit("player")
    return c
end

local function BuildSealTile()
    local t = NewTile(bar)
    -- red and grey: no seal. The engine button of a seal covers it while up.
    t.icon:SetTexture(Picture("Seal of Righteousness", { iconID = C_Spell.GetSpellTexture and C_Spell.GetSpellTexture("Seal of Righteousness") }))
    t.icon:SetDesaturated(true)
    t.icon:SetVertexColor(1, 0.35, 0.35)
    t.border:SetColorTexture(0.8, 0.1, 0.1, 0.9)
    t.seals, t.sealCount = {}, 0
    return t
end

-- One engine slot per seal, each holding that seal's painted picture: which
-- seal is up is never read, the engine shows the right one.
local function BuildSeals()
    local t = sealTile
    for _, name in ipairs(SEALS) do
        local info = KnownSpell(name)
        local have = t.seals[name]
        if info and (not have or have.id ~= info.spellID) then
            if have and have.container then have.container:Hide() end      -- a new rank was learned
            local s = { id = info.spellID }
            s.container = AuraOverlay(t, "seal" .. info.spellID, { [info.spellID] = true }, function(b)
                local icon = b:CreateTexture(nil, "ARTWORK")
                icon:SetAllPoints()
                icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
                icon:SetTexture(Picture(name, info))
                local cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
                cd:SetAllPoints()
                cd:SetReverse(true)
                -- the engine runs the time left, in combat too, where it can
                s.engine = type(b.SetDurationCooldown) == "function" and pcall(b.SetDurationCooldown, b, cd)
                s.cd = cd
            end)
            if not have then t.sealCount = t.sealCount + 1 end
            t.seals[name] = s
            t.container = s.container or t.container
        end
    end
end

-------------------------------------------------------------------------------
-- Your action bars: where each spell sits and which key presses it
-------------------------------------------------------------------------------
local function ShortKey(key, mods)
    if not key then return nil end
    for _, m in ipairs({ { "SHIFT", "S" }, { "CTRL", "C" }, { "ALT", "A" } }) do
        if mods and mods[m[1]] and not key:find(m[1] .. "-", 1, true) then key = m[2] .. key end
        key = key:gsub(m[1] .. "%-", m[2])
    end
    key = key:gsub("MOUSEWHEELUP", "WU"):gsub("MOUSEWHEELDOWN", "WD"):gsub("NUMPAD", "N"):gsub("BUTTON", "M")
    return key
end

-- the modifiers every condition of a macro line asks for ("[mod:shift] X")
local function NeededMods(conditions)
    local need
    for group in conditions:gmatch("%b[]") do
        local has = {}
        for list in group:lower():gmatch("%f[%w]mod[ifer]*:([%a/]+)") do
            for m in list:gmatch("%a+") do has[m:upper()] = true end
        end
        if not need then need = has else
            for m in pairs(need) do if not has[m] then need[m] = nil end end
        end
    end
    return need or {}
end

-- every spell a macro casts: name -> modifiers it needs
local function MacroSpells(body)
    local found = {}
    for line in (body or ""):gmatch("[^\r\n]+") do
        local cmd, rest = line:match("^%s*/(%a+)%s+(.+)$")
        cmd = cmd and cmd:lower()
        if cmd == "cast" or cmd == "use" or cmd == "castsequence" then
            for part in rest:gmatch("[^;]+") do
                local mods = NeededMods(part)
                for name in part:gsub("%b[]", ""):gsub("reset=%S+", ""):gmatch("[^,]+") do
                    name = name:gsub("%b()", ""):gsub("^[%s!]+", ""):gsub("%s+$", "")
                    if name ~= "" and not found[name] then found[name] = mods end
                end
            end
        end
    end
    return found
end

-- spell name -> { rank = place on your bars, key = short key text }
local function ReadBars()
    local best = {}
    local function Offer(name, rank, key, mods, exact)
        if not name then return end
        -- a bound button beats an unbound one, the spell's own button beats a
        -- macro that also casts it
        local score = rank + (key and 0 or 10000) + (exact and 0 or 5000)
        if not best[name] or score < best[name].score then
            best[name] = { score = score, rank = rank, key = ShortKey(key, mods) }
        end
    end
    for b, bar_ in ipairs(BARS) do
        for i = 1, 12 do
            local slot = bar_[1] + i - 1
            local kind, id, sub = GetActionInfo(slot)
            if kind == "spell" or kind == "macro" then
                local rank = b * 100 + i
                local key = GetBindingKey(bar_[2] .. i)
                local shown = (kind == "spell" or sub == "spell") and id and C_Spell.GetSpellName(id) or nil
                if kind == "macro" then
                    local name = GetActionText(slot)
                    local index = name and GetMacroIndexByName(name)
                    local spells = MacroSpells(index and index > 0 and GetMacroBody(index) or nil)
                    for spell, mods in pairs(spells) do Offer(spell, rank, key, mods, spell == shown) end
                    if shown and not spells[shown] then Offer(shown, rank, key, nil, true) end
                else
                    Offer(shown, rank, key, nil, true)
                end
            end
        end
    end
    return best
end

-------------------------------------------------------------------------------
-- What can be pressed now
-------------------------------------------------------------------------------
-- Is the target Undead or a Demon? true, false, or nil when the game will not say.
local function HolyTarget()
    if ns.Plain(UnitExists("target")) == false then return false end
    local kind = ns.Plain(UnitCreatureType("target"))
    if kind then
        for _, id in ipairs({ 3, 6 }) do
            local info = C_CreatureInfo.GetCreatureTypeInfo(id)
            if info and info.name == kind then return true end
        end
        return false
    end
    -- In dungeons the type is withheld. Exorcism gives no range answer for any
    -- other creature; believed only while the nameplates have never seen it wrong.
    local S = ns.cdb.exoRange
    local info = S and (S.otheryes or 0) == 0 and (S.holyno or 0) == 0
        and ((S.otherno or 0) >= 3 or (S.withheldyes or 0) >= 1) and KnownSpell("Exorcism")
    if not info then return nil end
    local ok, inRange = pcall(C_Spell.IsSpellInRange, info.spellID, "target")
    if not ok or ns.IsSecret(inRange) then return nil end
    return inRange ~= nil
end

-- `live`: called for SPELL_UPDATE_COOLDOWN, the only moment the game vouches
-- for isOnGCD. What it said then is kept until the cooldown ends.
local function OnCooldown(t, live)
    local ok, info = pcall(C_Spell.GetSpellCooldown, t.spellID)
    if not ok or type(info) ~= "table" then return false end
    if ns.Plain(info.isEnabled) == false then return true end      -- already active, waiting to be used
    local active = ns.Plain(info.isActive)
    if active == nil then                                          -- a client without the flag
        local d = ns.Plain(info.duration)
        return d ~= nil and d > 1.6
    end
    if not active then
        t.cooling = false
    elseif live or t.cooling == nil then
        t.cooling = ns.Plain(info.isOnGCD) ~= true
        if t.cooling then
            pcall(function() t.cd:SetCooldownFromDurationObject(C_Spell.GetSpellCooldownDuration(t.spellID, true)) end)
        end
    end
    return t.cooling
end

local function Ready(t, live, holy)
    if OnCooldown(t, live) then return false end
    if HOLY_ONLY[t.name] and holy == false then return false end
    local ok, usable = pcall(C_Spell.IsSpellUsable, t.spellID)
    return not ok or ns.IsSecret(usable) or usable and true or false
end

local function PaintAll(live)
    if not bar then return end
    local arranging = not DB().locked          -- move mode shows every place
    if not fighting and not arranging then return end
    local holy = HolyTarget()
    for _, t in ipairs(tiles) do
        local ready = Ready(t, live, holy) or arranging
        if ready ~= t.ready then
            t:SetAlpha(ready and 1 or 0)
            if ready and t.ready == false and not arranging then t.flash:Stop(); t.flash:Play() end
            t.ready = ready
        end
    end
end

-- The square is faded, never hidden: the engine's aura slots inside it may not
-- be shown or hidden during a fight. It takes no clicks, so faded means gone.
local function ShowSquare()
    local on = fighting or not DB().locked
    bar:SetAlpha(on and 1 or 0)
    bar.on = on
end

local function MakeTile(name, info, size)
    local t = made[name]
    if not t then
        t = NewTile(bar, size)
        t.name = name
        -- never drawn; it only tells us when the cooldown is over
        t.cd = CreateFrame("Cooldown", nil, bar, "CooldownFrameTemplate")
        t.cd:SetAllPoints(t)
        t.cd:SetAlpha(0)
        t.cd:EnableMouse(false)
        t.cd:SetDrawBling(false)
        t.cd:SetHideCountdownNumbers(true)
        t.cd.noCooldownCount = true
        t.cd:SetScript("OnCooldownDone", function() t.cooling = false; PaintAll() end)
        made[name] = t
    end
    t.spellID, t.info = info.spellID, info
    t.icon:SetTexture(Picture(name, info))
    return t
end

local function BuildSpellTiles()
    BuildSeals()
    for _, t in pairs(made) do t:Hide() end
    wipe(tiles)
    local ok, bars = pcall(ReadBars)
    if not ok then ns:Diag("dash.bars", tostring(bars)); bars = {} end

    local hide, perRow = DB().hide or {}, DB().perRow or PER_ROW
    local main, last = { sealTile }, {}
    sealTile.rank, sealTile.order = nil, 0
    for i = #SEALS, 1, -1 do                    -- Righteousness, the first, wins
        local at = KnownSpell(SEALS[i]) and bars[SEALS[i]]
        if at then sealTile.rank = at.rank; sealTile.key:SetText(at.key or "") end
    end
    local function Add(list, names, size)
        for i, name in ipairs(names) do
            local info = not hide[name] and KnownSpell(name)
            if info then
                local t, at = MakeTile(name, info, size), bars[name]
                t.rank, t.order, t.keyText = at and at.rank, i, at and at.key or nil
                t.key:SetText(t.keyText or "")
                list[#list + 1], tiles[#tiles + 1] = t, t
            end
        end
        table.sort(list, function(a, b)
            local ra, rb = a.rank or 9000 + a.order, b.rank or 9000 + b.order
            if ra ~= rb then return ra < rb end
            return a.order < b.order
        end)
    end
    Add(main, SPELLS, TILE)
    Add(last, EMERGENCY, SMALL)

    local shock = made["Holy Shock"]
    local favor = KnownSpell("Divine Favor")
    if shock and favor and not shock.favor then
        shock.favor = true
        -- a glow on Holy Shock while Divine Favor is up: it will crit
        AuraOverlay(shock, "favor", { [favor.spellID] = true }, function(b)
            local glow = b:CreateTexture(nil, "OVERLAY")
            glow:SetPoint("TOPLEFT", -12, 12)
            glow:SetPoint("BOTTOMRIGHT", 12, -12)
            glow:SetTexture(MEDIA .. "sb_ui_button_proc")
            glow:SetBlendMode("ADD")
        end)
    end

    -- rows of `perRow`, each centred
    local y = 0
    local function Row(list, from, to, size)
        local n = to - from + 1
        local x = -(n * size + (n - 1) * GAP) / 2
        for i = from, to do
            local t = list[i]
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", bar, "TOP", x, -y)
            t:Show()
            x = x + size + GAP
        end
        y = y + size + GAP
    end
    for from = 1, #main, perRow do Row(main, from, math.min(from + perRow - 1, #main), TILE) end
    if #last > 0 then Row(last, 1, #last, SMALL) end
    bar:SetSize(math.max(perRow * TILE + (perRow - 1) * GAP, #last * SMALL + (#last - 1) * GAP), y - GAP)
    M.order = main
end

-- the bars, keys and macros report many small changes at once; read them once
local waiting = false
local function Rebuild()
    if not bar or waiting then return end
    waiting = true
    C_Timer.After(0.3, function()
        waiting = false
        ns:AfterCombat("dash-spells", function() BuildSpellTiles(); PaintAll() end)
    end)
end

M.Rebuild = Rebuild

-- only for a client whose engine buttons cannot run a cooldown themselves
local function PaintSeal()
    if not sealTile then return end
    for _, s in pairs(sealTile.seals) do
        if s.cd and not s.engine then
            local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, s.id)
            if ok and aura then
                local expires, duration = ns.Plain(aura.expirationTime), ns.Plain(aura.duration)
                if expires and duration and duration > 0 then
                    pcall(s.cd.SetCooldown, s.cd, expires - duration, duration)
                end
            end
        end
    end
end

local function ApplyPosition()
    local p = ns.cdb.dashSquare or { point = "CENTER", x = 0, y = -130 }
    bar:ClearAllPoints()
    bar:SetPoint(p.point, UIParent, p.point, p.x, p.y)
    bar:SetScale(DB().scale or 1)
end

function M.Refresh()
    if not bar then return end
    local db = DB()
    bar:SetShown(db.enabled)
    bar.grab:SetShown(not db.locked)
    ApplyPosition()
    ShowSquare()
    PaintAll()
end

local function Build()
    bar = CreateFrame("Frame", "ShockblessedDashboard", UIParent)
    bar:SetMovable(true)
    bar:SetClampedToScreen(true)
    -- the handle for move mode; the icons themselves never take the mouse
    local grab = CreateFrame("Frame", nil, bar)
    bar.grab = grab
    grab:SetPoint("TOPLEFT", -6, 6)
    grab:SetPoint("BOTTOMRIGHT", 6, -6)
    grab:SetFrameLevel(bar:GetFrameLevel() + 30)
    grab:EnableMouse(true)
    grab:RegisterForDrag("LeftButton")
    local dragging = false
    local function Stop()
        if not dragging then return end
        dragging = false
        bar:StopMovingOrSizing()
        local point, _, _, x, y = bar:GetPoint()
        ns.cdb.dashSquare = { point = point, x = math.floor(x + 0.5), y = math.floor(y + 0.5) }
    end
    grab:SetScript("OnDragStart", function() dragging = true; bar:StartMoving() end)
    grab:SetScript("OnDragStop", Stop)
    grab:SetScript("OnHide", Stop)              -- a fight starting mid-drag locks everything
    if ns.Mover then
        ns.Mover.Mark(grab, "Ready spells")
        for _, r in ipairs(grab.sbMoveMark or {}) do r:Show() end    -- also after /sb dash unlock
    end

    sealTile = BuildSealTile()
    BuildSpellTiles()
    -- cooldowns and the 20% health line do not always announce themselves
    local t = 0
    bar:SetScript("OnUpdate", function(_, dt)
        t = t + dt
        if t < 0.2 then return end
        t = 0
        if fighting then PaintAll() end
    end)
    fighting = InCombatLockdown() and true or false
    M.Refresh()
end

local function Fight(on)
    fighting = on
    if not bar then return end
    for _, t in ipairs(tiles) do t.ready = nil end      -- no flashes for what was ready all along
    ShowSquare()
    PaintAll()
end

M.onInit = function() end

M.events = {
    PLAYER_LOGIN = function() Build() end,
    PLAYER_ENTERING_WORLD = Rebuild,
    SPELLS_CHANGED = Rebuild,
    ACTIONBAR_SLOT_CHANGED = Rebuild,
    UPDATE_BINDINGS = Rebuild,
    UPDATE_MACROS = Rebuild,
    PLAYER_REGEN_DISABLED = function() Fight(true) end,
    PLAYER_REGEN_ENABLED = function() Fight(false) end,
    SPELL_UPDATE_COOLDOWN = function() PaintAll(true) end,
    SPELL_UPDATE_USABLE = function() PaintAll() end,
    PLAYER_TARGET_CHANGED = function() PaintAll() end,
    UNIT_AURA = function(_, unit) if unit == "player" then PaintSeal() end end,
}

M.onOptionChanged = function(path)
    if path == "dashboard.perRow" or path:find("^dashboard%.hide") then Rebuild() end
    if path:find("^dashboard%.") then M.Refresh() end
end

M.slash = {
    dash = {
        desc = "ready square: on, off, lock, unlock or reset",
        run = function(args)
            local a = (args or ""):match("^%s*(%S*)"):lower()
            if a == "lock" or a == "unlock" then
                ns:SetOption("dashboard.locked", a == "lock")
                ns:Print("ready square " .. a .. "ed")
            elseif a == "reset" then
                ns.cdb.dashSquare = nil
                M.Refresh()
            else
                local v = ns:ParseToggle(args)
                if v == nil then v = not DB().enabled end
                ns:SetOption("dashboard.enabled", v)
                ns:Print("ready square " .. (v and "on" or "off"))
            end
        end,
    },
}

M.dump = function()
    local names, ready = {}, {}
    for _, t in ipairs(M.order or {}) do names[#names + 1] = (t.name or "Seal") .. "=" .. (t.key and t.key:GetText() or "") end
    for _, t in ipairs(tiles) do if t.ready then ready[#ready + 1] = t.name end end
    return {
        ("enabled=%s locked=%s fighting=%s tiles=%d seal=%s"):format(tostring(DB().enabled), tostring(DB().locked),
            tostring(fighting), #tiles, sealTile and sealTile.container and "engine" or "none"),
        "order: " .. table.concat(names, ", "),
        "ready: " .. table.concat(ready, ", "),
    }
end

ns:RegisterModule("Dashboard", M)
