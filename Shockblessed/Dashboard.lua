-------------------------------------------------------------------------------
-- Shockblessed -- Dashboard.lua
--
-- The ready square: a block of icons in the middle of the screen, there only
-- during a fight. A spell shows up in its place when it can be pressed and is
-- gone while it cannot, so whatever you see is worth pressing. Places follow
-- the order of your action bars, and each icon carries your key for it.
--   * a spell that is ready but cannot reach its target is dimmed, not hidden
--   * the small bottom row (Lay on Hands, Divine Shield, Blessing of
--     Protection) lights only when your own health is low
--   * the two stuns are left out during a boss fight
--   * while Revelation is up Holy Shock glows and Divine Favor says "hold"
--   * in "Move buttons" it can be reshaped: a corner to pull and a small panel
--     with the shape, size, icons in a row, spacing and a gap in the middle
--   * the shape it comes with is the crescent: the author's painted band
--     under the character, the seal in its middle plate and five spells on
--     the plates of each side; a spell coming back pops into its plate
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

local TILE, SMALL, GAP, PER_ROW = 48, 30, 8, 4
local MIN_SCALE, MAX_SCALE = 0.5, 2
-- The crescent: the painted band (Media\sb_ui_crescent, 1024 x 512) and where
-- its plates are, in pixels of that picture. Sizes are shares of its width.
local CRESCENT = {
    width = 440,                    -- on a screen 1080 high: fits between the unit frames and above the bars
    y = -330,                       -- its middle, from the middle of the screen: the tips stay just under the unit frames
    seal = { 512, 326, 0.105 },     -- x, y, size: the seal in the big middle plate (square, like the plate)
    last = { 512, 432, 0.060, 0.068 }, -- the small row under it: x, y, size, step
    tile = 0.080,                   -- a spell: a round socket, as large as two rows of them allow
    -- The sockets of one side, nearest the middle first: distance from the
    -- middle, and y. They alternate between the inner and the outer edge of
    -- the band, which is what lets them be this large on its narrow plates
    -- (the author, 29 Dec: larger spells on a smaller band).
    side = { { 187, 317 }, { 284, 322 }, { 321, 234 }, { 408, 223 }, { 424, 141 } },
}
local QUIET = 0.65                  -- how solid the small utility row is, in a fight too
local FADE_IN = 0.35                -- a spell coming back fades into its place
-- The slow appearing (the author, 29 Dec): over the last seconds of its
-- cooldown a spell shows as a grey ghost that grows stronger, then lights up
-- when it can be pressed. How long is left is secret in a fight, so the end
-- is reckoned from the moment the cooldown was seen to start and its length.
local GHOST, GHOST_TIME = 0.4, 4
local SEALS = {
    "Seal of Righteousness", "Seal of Command", "Seal of the Crusader",
    "Seal of Wisdom", "Seal of Light", "Seal of Justice", "Seal of Fury",
}
-- Combat spells only (the author, 22 Dec). This order is used for spells that are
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
-- cast at one unit: their range to it can be asked
local RANGED = {
    ["Judgement"] = true, ["Holy Shock"] = true, ["Holy Strike"] = true, ["Hammer of Justice"] = true,
    ["Hammer of Wrath"] = true, ["Exorcism"] = true, ["Repentance"] = true,
}
local FRIEND_TOO = { ["Holy Shock"] = true }          -- also a heal: no enemy is no reason to dim it
local RANGE_OF = { ["Consecration"] = "Holy Strike" } -- no range of its own; worth it at melee range
local DIM = 0.35                                      -- ready, but it cannot reach
-- bosses ignore stuns
local STUNS = { ["Hammer of Justice"] = true, ["Repentance"] = true }
-- the bottom row shows at or below this share of your own health
local HEALTH_AT = { ["Lay on Hands"] = 0.20, ["Divine Shield"] = 0.35, ["Blessing of Protection"] = 0.35 }
-- first action slot and key binding name of each bar, in reading order
local BARS = {
    { 1, "ACTIONBUTTON" }, { 61, "MULTIACTIONBAR1BUTTON" }, { 49, "MULTIACTIONBAR2BUTTON" },
    { 25, "MULTIACTIONBAR3BUTTON" }, { 37, "MULTIACTIONBAR4BUTTON" }, { 145, "MULTIACTIONBAR5BUTTON" },
    { 157, "MULTIACTIONBAR6BUTTON" }, { 169, "MULTIACTIONBAR7BUTTON" },
}
local MEDIA = (ns.Theme and ns.Theme.MEDIA or "Interface\\AddOns\\Shockblessed\\Media\\")

local bar, sealTile, tiles = nil, nil, {}
local mainTiles, lastTiles = {}, {}   -- the big rows and the small bottom row, in order
local Reshape                       -- below: the panel and corner of move mode
local made = {}                     -- spell name -> tile, reused when the spellbook changes

local fighting = false
local encounter = false             -- between ENCOUNTER_START and ENCOUNTER_END
local rangeIDs = {}                 -- spell name -> id, for RANGE_OF
local healthFrames = {}             -- health line -> the frame that holds its tiles
local healthFails, healthVia = 0, "not used yet"
local HEALTH_GIVE_UP = 10           -- refusals before the bottom row goes back to "always shown"

local function DB() return ns.db.dashboard end

-- "crescent" unless rows were chosen
local function Shape() return DB().shape == "rows" and "rows" or "crescent" end
-- The crescent is sized for a screen 1080 units high; on another it keeps
-- the same share of the screen.
local function Screen()
    local h = tonumber(UIParent:GetHeight()) or 1080
    local k = h / 1080
    return (k > 0.3 and k < 3) and k or 1
end
-- each shape keeps its own place on the screen
local function PlaceKey() return Shape() == "crescent" and "dashCrescent" or "dashSquare" end

-- The unit a bar press goes to: with hover casting on, the enemy under the
-- cursor; else your target.
local hoverAt, hoverOn = -10, false
function ns.CastUnit()
    local now = GetTime()
    if now - hoverAt > 1 then                   -- the setting is read once a second at most
        hoverAt = now
        local ok, on = pcall(function()
            if ns.Hover and ns.Hover.IsOn then return ns.Hover.IsOn() end
            return C_CVar.GetCVar("enableMouseoverCast") == "1"
        end)
        hoverOn = ok and on == true
    end
    if hoverOn then
        local ok, can = pcall(UnitCanAttack, "player", "mouseover")
        if ok and ns.Plain(can) == true then return "mouseover" end
    end
    return "target"
end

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
    t.frame = frame
    t.key = top:CreateFontString(nil, "OVERLAY")
    t.key:SetFont(STANDARD_TEXT_FONT, math.max(13, math.floor(size * 0.36)), "THICKOUTLINE")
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
    -- the crescent's pop: a ring of light that opens out of the plate and is gone
    local ring = top:CreateTexture(nil, "OVERLAY", nil, 3)
    ring:SetTexture(MEDIA .. "sb_ui_pop")
    ring:SetBlendMode("ADD")
    ring:SetPoint("CENTER")
    ring:SetSize(size * 2.6, size * 2.6)
    ring:SetAlpha(0)
    local ok, pop = pcall(function()
        local g = ring:CreateAnimationGroup()
        local grow = g:CreateAnimation("Scale")
        grow:SetScaleFrom(0.45, 0.45)
        grow:SetScaleTo(1.15, 1.15)
        grow:SetDuration(0.45)
        grow:SetSmoothing("OUT")
        local show = g:CreateAnimation("Alpha")
        show:SetFromAlpha(0)
        show:SetToAlpha(0.95)
        show:SetDuration(0.1)
        local leave = g:CreateAnimation("Alpha")
        leave:SetFromAlpha(0.95)
        leave:SetToAlpha(0)
        leave:SetStartDelay(0.15)
        leave:SetDuration(0.4)
        return g
    end)
    t.pop = ok and pop or nil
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
local function HolyTarget(unit)
    unit = unit or "target"
    if ns.Plain(UnitExists(unit)) == false then return false end
    local kind = ns.Plain(UnitCreatureType(unit))
    if kind then
        for _, id in ipairs({ 3, 6 }) do
            local info = C_CreatureInfo.GetCreatureTypeInfo(id)
            if info and info.name == kind then return true end
        end
        return false
    end
    -- In dungeons the type is withheld. Exorcism gives no range answer for any
    -- other creature; believed on the nameplates' evidence, by the same rule.
    local info = ns.RangeTrusted and ns.RangeTrusted(ns.cdb.exoRange) and KnownSpell("Exorcism")
    if not info then return nil end
    local ok, inRange = pcall(C_Spell.IsSpellInRange, info.spellID, unit)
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
        t.coolAt = nil
    elseif live or t.cooling == nil then
        local was = t.cooling
        t.cooling = ns.Plain(info.isOnGCD) ~= true
        -- seen to start just now (not found already running): the ghost can be timed
        if t.cooling and was == false and live then t.coolAt = GetTime() end
        if not t.cooling then t.coolAt = nil end
        if t.cooling then
            pcall(function() t.cd:SetCooldownFromDurationObject(C_Spell.GetSpellCooldownDuration(t.spellID, true)) end)
        end
    end
    return t.cooling
end

-- How long this spell's cooldown is: what was measured last time, else the
-- game's base figure. nil when neither is known.
local function CooldownLength(t)
    local learned = ns.cdb.dashCooldowns and ns.cdb.dashCooldowns[t.name]
    if type(learned) == "number" and learned > 1.6 then return learned end
    if type(GetSpellBaseCooldown) == "function" then
        local ok, ms = pcall(GetSpellBaseCooldown, t.spellID)
        ms = ok and ns.Plain(ms) or nil
        if type(ms) == "number" and ms > 1600 then return ms / 1000 end
    end
    return nil
end

-- The ghost's strength now: 0 until the last seconds, then rising to GHOST.
local function GhostAlpha(t, now)
    local length = t.coolAt and t.coolLength
    if not length then return 0 end
    local span = math.min(GHOST_TIME, length * 0.5)
    local left = t.coolAt + length - now
    if left >= span then return 0 end
    return GHOST * math.min(1, math.max(0, 1 - left / span)) * (t.size == SMALL and QUIET or 1)
end

local function SetGhost(t, on)
    on = on and true or false
    if t.ghost == on then return end
    t.ghost = on
    t.icon:SetDesaturated(on)
    t.ghostNow = nil
    if on then t.coolLength = CooldownLength(t) end
end

local function Ready(t, live, holy, boss)
    if OnCooldown(t, live) then return false end
    if HOLY_ONLY[t.name] and holy == false then return false end
    if boss and STUNS[t.name] then return false end
    local ok, usable = pcall(C_Spell.IsSpellUsable, t.spellID)
    return not ok or ns.IsSecret(usable) or usable and true or false
end

-- Is `unit` an enemy that can be hit? true, false, or nil when the game will not say.
local function Enemy(unit)
    local okE, exists = pcall(UnitExists, unit)
    if okE and ns.Plain(exists) == false then return false end
    local okD, dead = pcall(UnitIsDeadOrGhost, unit)
    if okD and ns.Plain(dead) == true then return false end
    local ok, can = pcall(UnitCanAttack, "player", unit)
    if not ok then return nil end
    can = ns.Plain(can)
    if can == nil then return nil end
    return can and true or false
end

-- Is the unit's level plainly "boss" (-1)? Withheld means no.
local function BossUnit(unit)
    local ok, level = pcall(UnitLevel, unit)
    return ok and ns.Plain(level) == -1
end

-- false when the spell plainly cannot reach `unit` (out of range, or nothing
-- to hit); true otherwise, also when the game will not say.
local function Reach(t, unit, enemy)
    local own = RANGED[t.name]
    local id = own and t.spellID or rangeIDs[RANGE_OF[t.name] or ""]
    if not id then return true end
    if enemy == false then
        if not own then return true end                 -- Consecration: enemies may be near with none targeted
        if not FRIEND_TOO[t.name] then return false end
        if ns.Plain(UnitExists(unit)) ~= true then return true end      -- Holy Shock on yourself
    end
    local inRange = C_Spell.IsSpellInRange(id, unit)
    if ns.IsSecret(inRange) then return true end
    return inRange ~= false
end

-- The bottom row sits on frames whose alpha follows your own health: plain
-- arithmetic when health is readable, else the engine evaluates a step curve
-- on the hidden percentage and the answer goes straight into SetAlpha (the
-- Hammer of Wrath technique of the nameplates). A tile's own alpha still
-- says "off cooldown"; the two multiply on screen. If the engine will not
-- do it, the frames stay solid: the row then works as it always did.
local function PaintHealth()
    if not next(healthFrames) then return end
    local on = DB().emergencyByHealth ~= false and DB().locked and healthFails < HEALTH_GIVE_UP
    local h, m
    if on then
        h, m = ns.Plain(UnitHealth("player")), ns.Plain(UnitHealthMax("player"))
        if not (h and m and m > 0) then h = nil end
    end
    for line, f in pairs(healthFrames) do
        local done = false
        if not on then
            healthVia = healthFails >= HEALTH_GIVE_UP and "always shown (the game would not evaluate your health)" or "off"
        elseif h then
            f:SetAlpha((h > 0 and h / m <= line) and 1 or 0)
            done, healthVia = true, "your health, read directly"
        else
            local curve, checked
            if ns.StepCurve then curve, checked = ns.StepCurve(line) end
            if curve and checked ~= false then
                local ok, v = pcall(UnitHealthPercent, "player", false, curve)
                if ok and v ~= nil and pcall(f.SetAlpha, f, v) then
                    done, healthVia = true, "your health, by the engine's curve"
                end
            end
            if not done then
                healthFails = healthFails + 1
                if healthFails == HEALTH_GIVE_UP then
                    ns:Diag("dash.health", "the engine would not evaluate your health; the bottom row is always shown")
                end
            end
        end
        if not done then f:SetAlpha(1) end
    end
end

local function PaintAll(live)
    if not bar or not DB().enabled then return end
    local arranging = not DB().locked          -- move mode shows every place
    if not fighting and not arranging then return end
    local unit = ns.CastUnit()
    local holy = HolyTarget(unit)
    local dim = DB().rangeDim ~= false and not arranging
    local enemy
    if dim then enemy = Enemy(unit) end
    local boss = encounter or BossUnit(unit)
    PaintHealth()
    for _, t in ipairs(tiles) do
        local ready = Ready(t, live, holy, boss) or arranging
        local near = true
        if ready and dim then
            local ok, reach = pcall(Reach, t, unit, enemy)
            near = not ok or reach ~= false
        end
        local alpha = ready and (t.size == SMALL and QUIET or 1) * (near and 1 or DIM) or 0
        -- waiting only for its cooldown: the ghost (the square's OnUpdate draws it)
        local ghost = not ready and t.cooling == true and t.coolAt ~= nil
            and not (HOLY_ONLY[t.name] and holy == false) and not (boss and STUNS[t.name])
        local from = not ghost and t.ghost and t.ghostNow or 0      -- where the ghost had got to
        if t.ghost and not ghost and alpha == 0 then t:SetAlpha(0) end   -- the ghost ends without the spell coming back
        SetGhost(t, ghost)
        if alpha ~= t.alpha then
            if alpha > 0 and t.ready == false and not arranging then
                -- back from its cooldown: it fades into view (the square's OnUpdate does it)
                t.fadeAt, t.fadeTo, t.fadeFrom = GetTime(), alpha, from
                t:SetAlpha(from)
            elseif t.fadeAt and alpha > 0 then
                t.fadeTo = alpha                -- still fading in, towards a new strength
            else
                t.fadeAt = nil
                t:SetAlpha(alpha)
            end
            t.alpha = alpha
        end
        if near ~= t.near then
            if near then t.key:SetTextColor(1, 0.93, 0.72) else t.key:SetTextColor(1, 0.3, 0.25) end
            t.near = near
        end
        if ready ~= t.ready then
            if ready and near and t.ready == false and not arranging then
                t.flash:Stop(); t.flash:Play()
                if t.pop and Shape() == "crescent" then t.pop:Stop(); t.pop:Play() end
            end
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
        local parent = bar
        local line = HEALTH_AT[name]
        if line then
            parent = healthFrames[line]
            if not parent then
                parent = CreateFrame("Frame", nil, bar)
                parent:SetAllPoints(bar)
                parent:EnableMouse(false)
                healthFrames[line] = parent
            end
        end
        t = NewTile(parent, size)
        t.name = name
        -- never drawn; it only tells us when the cooldown is over
        t.cd = CreateFrame("Cooldown", nil, bar, "CooldownFrameTemplate")
        t.cd:SetAllPoints(t)
        t.cd:SetAlpha(0)
        t.cd:EnableMouse(false)
        t.cd:SetDrawBling(false)
        t.cd:SetHideCountdownNumbers(true)
        t.cd.noCooldownCount = true
        t.cd:SetScript("OnCooldownDone", function()
            -- how long it really was, for the ghost of next time
            local took = t.coolAt and GetTime() - t.coolAt
            if took and took > 1.6 and took < 3700 then
                ns.cdb.dashCooldowns = ns.cdb.dashCooldowns or {}
                ns.cdb.dashCooldowns[name] = math.floor(took * 10 + 0.5) / 10
            end
            t.cooling = false
            t.coolAt = nil
            PaintAll()
        end)
        made[name] = t
    end
    t.spellID, t.info = info.spellID, info
    t.icon:SetTexture(Picture(name, info))
    return t
end

-- Puts the icons in their places: rows of `perRow`, lined up left, centre or
-- right. With a middle gap every row is split in two wings around it, so
-- your character (and the seal effects) stay in view between them.
-- Out of combat only: the engine's aura slots hang on these frames.
local LayoutCrescent

-- A tile as a round socket (the crescent) or as the square it was made as.
-- Only our own textures change: the picture gets a round mask and the gold
-- ring of the sockets replaces the square frame.
local CIRCLE = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local function SetRound(t, on)
    on = on and true or false
    if t.round == on then return end
    local size = t.size
    if on and not t.mask then
        local ok, mask = pcall(function()
            local m = t:CreateMaskTexture()
            m:SetTexture(CIRCLE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            m:SetAllPoints(t.icon)
            return m
        end)
        if not ok or not mask then return end       -- no masks on this client: it stays square
        t.mask = mask
    end
    if on then
        if not pcall(t.icon.AddMaskTexture, t.icon, t.mask) then return end
    elseif t.mask then
        pcall(t.icon.RemoveMaskTexture, t.icon, t.mask)
    end
    t.round = on
    t.border:SetShown(not on)
    t.icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    local out = on and 0.12 or 0.09
    t.frame:SetTexture(MEDIA .. (on and "sb_socket" or "sb_ui_button_frame"))
    t.frame:ClearAllPoints()
    t.frame:SetPoint("TOPLEFT", -size * out, size * out)
    t.frame:SetPoint("BOTTOMRIGHT", size * out, -size * out)
end

local function Layout()
    if bar.band then bar.band:SetShown(Shape() == "crescent") end
    if Shape() == "crescent" then return LayoutCrescent() end
    local db = DB()
    local gap, align = db.gap or GAP, db.align or "center"
    local perRow = math.max(1, math.min(db.perRow or PER_ROW, #mainTiles))
    local middle = perRow > 1 and db.middle or 0
    local split = middle > 0
    local wing = split and math.ceil(perRow / 2) or perRow          -- icons side by side without a gap
    local half = wing * TILE + (wing - 1) * gap                     -- and how wide that is
    local width = split and 2 * half + middle or half
    -- as many small icons as fit under the big ones (a few pixels over is fine)
    local fit = math.max(1, math.floor((half + gap + 4) / (SMALL + gap)))
    local y = 0
    local function Put(list, from, to, size, x)
        for i = from, to do
            local t = list[i]
            pcall(t.SetScale, t, 1)                     -- the crescent makes them smaller
            SetRound(t, false)
            t.key:SetFont(STANDARD_TEXT_FONT, math.max(13, math.floor(t.size * 0.36)), "THICKOUTLINE")
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", bar, "TOP", x, -y)
            t:Show()
            x = x + size + gap
        end
    end
    local function Rows(list, size, n)
        for from = 1, #list, n do
            local to = math.min(from + n - 1, #list)
            local count = to - from + 1
            if split then
                local left = math.ceil(count / 2)
                Put(list, from, from + left - 1, size, -middle / 2 - left * size - (left - 1) * gap)
                Put(list, from + left, to, size, middle / 2)
            else
                local w = count * size + (count - 1) * gap
                Put(list, from, to, size, align == "left" and -width / 2 or align == "right" and width / 2 - w or -w / 2)
            end
            y = y + size + gap
        end
    end
    Rows(mainTiles, TILE, perRow)
    Rows(lastTiles, SMALL, split and fit * 2 or fit)
    bar:SetSize(width, math.max(TILE, y - gap))
end

-- The crescent. The band is drawn at `width`: the seal in the big middle
-- plate with the emergency row under it, the other spells in round sockets
-- outwards from it in the order of your bars, the first half on the left.
-- Icons are the same tiles as in the rows, scaled and made round.
LayoutCrescent = function()
    local C = CRESCENT
    local W = C.width * Screen()
    local k = W / 1024                              -- picture pixels to our units
    bar:SetSize(W, W / 2)
    local function At(t, px, py, side)
        SetRound(t, t ~= sealTile)                  -- the seal's pictures are the engine's own: it stays square
        local want = side / t.size
        pcall(t.SetScale, t, want)                  -- refused in a fight: then it keeps its size
        local s = t:GetScale() or 1
        if not (s > 0) then s = 1 end
        t.key:SetFont(STANDARD_TEXT_FONT, math.max(13, math.floor(11 / s + 0.5)), "THICKOUTLINE")
        t:ClearAllPoints()
        t:SetPoint("CENTER", bar, "TOPLEFT", px * k / s, -py * k / s)
        t:Show()
    end
    local spells = {}
    for _, t in ipairs(mainTiles) do
        if t == sealTile then At(t, C.seal[1], C.seal[2], C.seal[3] * W) else spells[#spells + 1] = t end
    end
    local left = math.ceil(#spells / 2)
    for i, t in ipairs(spells) do
        -- on the left the first spell is the outermost, so the row still reads left to right
        local plate = C.side[i <= left and (left - i + 1) or (i - left)]
        if plate then
            At(t, 512 + (i <= left and -plate[1] or plate[1]), plate[2], C.tile * W)
        else
            t:Hide()                                -- more spells than plates (cannot happen with ten)
        end
    end
    local n = #lastTiles
    for i, t in ipairs(lastTiles) do
        At(t, C.last[1] + (i - (n + 1) / 2) * C.last[4] * 1024, C.last[2], C.last[3] * W)
    end
end

local function BuildSpellTiles()
    BuildSeals()
    for _, t in pairs(made) do t:Hide() end
    wipe(tiles)
    local ok, bars = pcall(ReadBars)
    if not ok then ns:Diag("dash.bars", tostring(bars)); bars = {} end

    local hide = DB().hide or {}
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

    for _, name in pairs(RANGE_OF) do
        local info = KnownSpell(name)
        rangeIDs[name] = info and info.spellID or nil
    end

    local shock = made["Holy Shock"]
    local favor = KnownSpell("Divine Favor")
    local function Glow(b)
        local glow = b:CreateTexture(nil, "OVERLAY")
        glow:SetPoint("TOPLEFT", -12, 12)
        glow:SetPoint("BOTTOMRIGHT", 12, -12)
        glow:SetTexture(MEDIA .. "sb_ui_button_proc")
        glow:SetBlendMode("ADD")
    end
    if shock and favor and not shock.favor then
        shock.favor = true
        -- a glow on Holy Shock while Divine Favor is up: it will crit
        AuraOverlay(shock, "favor", { [favor.spellID] = true }, Glow)
    end
    -- Revelation makes the next spell crit by itself. Holy Shock glows for it
    -- too, and Divine Favor gets a dark "hold" cover: spending both on one
    -- cast wastes one of them.
    local rev = ns.SpellData and ns.SpellData.revelationBuff
    if rev and shock and not shock.rev then
        shock.rev = true
        local ok, err = pcall(AuraOverlay, shock, "revelation", { [rev] = true }, Glow)
        if not ok then ns:Diag("dash.revelation", "glow: " .. tostring(err)) end
    end
    local favorTile = made["Divine Favor"]
    if rev and favorTile and not favorTile.hold then
        favorTile.hold = true
        local ok, err = pcall(AuraOverlay, favorTile, "hold", { [rev] = true }, function(b)
            local cover = b:CreateTexture(nil, "ARTWORK")
            cover:SetAllPoints()
            cover:SetColorTexture(0, 0, 0, 0.72)
            local text = b:CreateFontString(nil, "OVERLAY")
            text:SetFont(STANDARD_TEXT_FONT, 12, "OUTLINE")
            text:SetPoint("CENTER", 0, -2)
            text:SetText("hold")
            text:SetTextColor(0.55, 0.9, 1)
        end)
        if not ok then ns:Diag("dash.revelation", "hold: " .. tostring(err)) end
    end

    mainTiles, lastTiles = main, last
    Layout()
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

-- The saved place is an offset in the square's own, scaled units. `s` is the
-- scale it was saved at: a new size then grows from the same spot on the
-- screen instead of drifting away from it.
local function ApplyPosition()
    if InCombatLockdown() then return ns:AfterCombat("dash-place", ApplyPosition) end
    local scale = DB().scale or 1
    local p = ns.cdb[PlaceKey()]
    if p and not p.s then p.s = scale end          -- saved before `s` existed
    if not p and Shape() == "crescent" then
        p = { point = "CENTER", x = 0, y = CRESCENT.y * Screen(), s = 1 }
    end
    p = p or { point = "CENTER", x = 0, y = -130, s = 1 }
    local k = p.s / scale
    bar:SetScale(scale)
    bar:ClearAllPoints()
    bar:SetPoint(p.point, UIParent, p.point, p.x * k, p.y * k)
end

-- Where the square is now, saved as an offset from `point` of the screen.
local function SavePlace(point)
    local left, bottom = bar:GetLeft(), bar:GetBottom()
    if not left or not bottom then return end
    local s = bar:GetScale()
    local fx = point:find("LEFT") and 0 or point:find("RIGHT") and 1 or 0.5
    local fy = point:find("BOTTOM") and 0 or point:find("TOP") and 1 or 0.5
    ns.cdb[PlaceKey()] = { point = point, s = s,
        x = left + bar:GetWidth() * fx - UIParent:GetWidth() * fx / s,
        y = bottom + bar:GetHeight() * fy - UIParent:GetHeight() * fy / s }
end

function M.Refresh()
    if not bar then return end
    local db = DB()
    bar:SetShown(db.enabled)
    bar.grab:SetShown(not db.locked)
    ApplyPosition()
    ShowSquare()
    PaintAll()
    Reshape.Show(db.enabled and not db.locked)
end

-- What move mode puts back on Cancel (Macros.lua asks for it).
local SHAPE = { "shape", "scale", "perRow", "gap", "align", "middle" }
function M.Snapshot()
    local key = PlaceKey()
    local s = { key = key, place = ns.cdb[key] and ns.Settings.Copy(ns.cdb[key]) }
    for _, k in ipairs(SHAPE) do s[k] = DB()[k] end
    return s
end

--- Returns true when something was different.
function M.Restore(s)
    local key = s.key or "dashSquare"
    local a, b = s.place or {}, ns.cdb[key] or {}
    local changed = a.point ~= b.point or a.x ~= b.x or a.y ~= b.y
    for _, k in ipairs(SHAPE) do
        if DB()[k] ~= s[k] then
            changed = true
            DB()[k] = s[k]
        end
    end
    if not changed then return false end
    ns.cdb[key] = s.place
    if bar then
        Layout()
        M.Refresh()
    end
    return true
end

-------------------------------------------------------------------------------
-- Reshaping it in move mode: a corner to pull, and a panel beside the square
-------------------------------------------------------------------------------
Reshape = {}
local panel, grip
local PANEL_W = 372

-- Beside the square, where there is room: below, above, then to a side. It is
-- fixed to the screen, so it stays under your mouse while the square changes.
local function PlacePanel()
    if not panel then return end
    panel.stale = nil
    local s = bar:GetScale()
    local left, right = (bar:GetLeft() or 0) * s, (bar:GetRight() or 0) * s
    local top, bottom = (bar:GetTop() or 0) * s, (bar:GetBottom() or 0) * s
    local h, w = panel:GetHeight(), panel:GetWidth()
    local screenW, screenH = UIParent:GetWidth(), UIParent:GetHeight()
    local x, y = (left + right - w) / 2, nil               -- its top left corner
    if bottom - h - 16 >= 0 then y = bottom - 16
    elseif top + 30 + h <= screenH then y = top + 30 + h
    else
        y = math.min(screenH, math.max(h, (top + bottom + h) / 2))
        x = right + 16 + w <= screenW and right + 16 or left - 16 - w
    end
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", math.max(0, math.min(screenW - w, x)), y)
end

local function BuildPanel()
    local T = ns.Theme
    panel = CreateFrame("Frame", "ShockblessedReshape", UIParent)
    panel:SetWidth(PANEL_W)
    T.Strata(panel, "flyout")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    T.FloatFrame(panel, 0.92)
    local title = T.Text(panel, "card")
    title:SetPoint("TOPLEFT", 16, -12)
    title:SetText("Ready square")
    local controls = {}
    local room = PANEL_W - 32
    local function Get(key, def) return function() return DB()[key] or def end end
    local function Set(key) return function(v) ns:SetOption("dashboard." .. key, v) end end
    -- the four shapes only set the options below them
    local SHAPES = {
        crescent = { shape = "crescent" },
        block = { shape = "rows", perRow = 4, middle = 0 }, line = { shape = "rows", perRow = #SPELLS + 1, middle = 0 },
        column = { shape = "rows", perRow = 1, middle = 0 }, sides = { shape = "rows", perRow = 4, middle = 240 },
    }
    controls[1] = T.Choice(panel, "Shape", {
        { value = "crescent", text = "Crescent" },
        { value = "block", text = "Block" }, { value = "line", text = "One line" },
        { value = "column", text = "Column" }, { value = "sides", text = "Both sides" },
    }, function()
        if Shape() == "crescent" then return "crescent" end
        local n = DB().perRow or PER_ROW
        if n <= 1 then return "column" end
        if (DB().middle or 0) > 0 then return "sides" end
        return n >= #mainTiles and "line" or "block"
    end, function(v)
        for key, value in pairs(SHAPES[v]) do ns:SetOption("dashboard." .. key, value) end
    end, nil, room)
    controls[2] = T.Stepper(panel, "Size", Get("scale", 1), Set("scale"), MIN_SCALE, MAX_SCALE, 0.05,
        function(v) return ("%d%%"):format(math.floor(v * 100 + 0.5)) end)
    controls[3] = T.Stepper(panel, "Icons in a row", function() return math.max(1, math.min(DB().perRow or PER_ROW, #mainTiles)) end,
        Set("perRow"), 1, #SPELLS + 1, 1)
    controls[4] = T.Stepper(panel, "Space between", Get("gap", GAP), Set("gap"), 0, 40, 2)
    controls[5] = T.Stepper(panel, "Gap in the middle", Get("middle", 0), Set("middle"), 0, 600, 20)
    controls[6] = T.Choice(panel, "Line up", {
        { value = "left", text = "Left" }, { value = "center", text = "Centre" }, { value = "right", text = "Right" },
    }, Get("align", "center"), Set("align"), nil, room)
    local y = T.Stack(panel, controls, 16, -38, 6)
    local reset = T.Button(panel, "Default shape", "secondary", nil, function()
        for _, key in ipairs(SHAPE) do ns:SetOption("dashboard." .. key, ns.Settings.Default("dashboard." .. key)) end
    end, 22)
    reset:SetPoint("TOPLEFT", 16, y - 4)
    T.Tip(reset, "Default shape", "Size, rows and spacing as they came. The square stays where it is.")
    if ns.Effects and ns.Effects.Preview then
        local fx = T.Button(panel, "Play the seal effects", "secondary", nil, function() ns.Effects.Preview() end, 22)
        fx:SetPoint("LEFT", reset, "RIGHT", 6, 0)
        T.Tip(fx, "Play the seal effects", "Shows each seal and proc effect around your character for a few seconds, to see how the square sits with them. Click again to stop.")
    end
    panel:SetHeight(-y + 40)
    panel.controls = controls
    local t = 0
    panel:SetScript("OnUpdate", function(self, dt)
        t = t + dt
        if t < 0.3 then return end
        t = 0
        if self.stale and not self:IsMouseOver() then PlacePanel() end
    end)
end

function Reshape.Repaint()
    if not panel or not panel:IsShown() then return end
    for _, c in ipairs(panel.controls) do c:Refresh() end
    panel.stale = true
end

function Reshape.Show(on)
    if not on then
        if panel then panel:Hide() end
        return
    end
    if panel and panel:IsShown() then return Reshape.Repaint() end
    if not panel then BuildPanel() end
    panel:Show()
    PlacePanel()
    Reshape.Repaint()
end

-- The corner: pulling it scales the square, the opposite corner stays put.
local function BuildGrip(grab)
    grip = CreateFrame("Button", nil, grab)
    grip:SetSize(26, 26)
    grip:SetPoint("BOTTOMRIGHT", 8, -8)
    grip:SetFrameLevel(grab:GetFrameLevel() + 20)          -- above the drag handle of move mode
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    local from
    local function Reach()          -- how far the mouse is from the top left corner, right plus down
        local ui, s = UIParent:GetEffectiveScale(), bar:GetScale()
        local x, y = GetCursorPosition()
        return (x / ui - bar:GetLeft() * s) + (bar:GetTop() * s - y / ui)
    end
    local function Stop()
        if not from then return end
        local point = from.point
        from = nil
        grip:SetScript("OnUpdate", nil)
        SavePlace(point)
        ns:SetOption("dashboard.scale", DB().scale)
        PlacePanel()
    end
    grip:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" or from or InCombatLockdown() then return end
        local point = (ns.cdb[PlaceKey()] or {}).point or "CENTER"
        SavePlace("TOPLEFT")
        ApplyPosition()
        from = { point = point, scale = bar:GetScale(), reach = math.max(1, Reach()) }
        grip:SetScript("OnUpdate", function()
            if InCombatLockdown() then return end
            local s = from.scale * Reach() / from.reach
            s = math.floor(math.max(MIN_SCALE, math.min(MAX_SCALE, s)) * 100 + 0.5) / 100
            if s == DB().scale then return end
            DB().scale = s
            ApplyPosition()
            Reshape.Repaint()
        end)
    end)
    grip:SetScript("OnMouseUp", Stop)
    grip:SetScript("OnHide", Stop)              -- a fight starting mid-pull locks everything
    if ns.Theme and ns.Theme.Tip then ns.Theme.Tip(grip, "Size", "Pull to make the square larger or smaller.") end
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
        ns.cdb[PlaceKey()] = { point = point, x = math.floor(x + 0.5), y = math.floor(y + 0.5), s = bar:GetScale() }
        PlacePanel()
    end
    grab:SetScript("OnDragStart", function() dragging = true; bar:StartMoving() end)
    grab:SetScript("OnDragStop", Stop)
    grab:SetScript("OnHide", Stop)              -- a fight starting mid-drag locks everything
    BuildGrip(grab)
    if ns.Mover then
        ns.Mover.Mark(grab, "Ready spells")
        for _, r in ipairs(grab.sbMoveMark or {}) do r:Show() end    -- also after /sb dash unlock
    end

    -- the painted band of the crescent, behind the icons
    bar.band = bar:CreateTexture(nil, "BACKGROUND")
    bar.band:SetTexture(MEDIA .. "sb_ui_crescent")
    bar.band:SetAllPoints()
    bar.band:Hide()

    sealTile = BuildSealTile()
    BuildSpellTiles()
    -- cooldowns and the 20% health line do not always announce themselves
    local t = 0
    bar:SetScript("OnUpdate", function(_, dt)
        local now
        for _, tile in ipairs(tiles) do
            if tile.fadeAt then
                now = now or GetTime()
                local k = (now - tile.fadeAt) / FADE_IN
                if k >= 1 then
                    tile.fadeAt = nil
                    tile:SetAlpha(tile.fadeTo)
                else
                    local from = tile.fadeFrom or 0
                    tile:SetAlpha(from + (tile.fadeTo - from) * math.max(0, k))
                end
            elseif tile.ghost then
                now = now or GetTime()
                tile.ghostNow = GhostAlpha(tile, now)
                tile:SetAlpha(tile.ghostNow)
            end
        end
        t = t + dt
        if t < 0.2 then return end
        t = 0
        if fighting and DB().enabled then PaintAll() end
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
    PLAYER_ENTERING_WORLD = function()
        encounter = false                       -- a boss fight does not outlast a loading screen
        Rebuild()
    end,
    SPELLS_CHANGED = Rebuild,
    ACTIONBAR_SLOT_CHANGED = Rebuild,
    UPDATE_BINDINGS = Rebuild,
    UPDATE_MACROS = Rebuild,
    PLAYER_REGEN_DISABLED = function() Fight(true) end,
    PLAYER_REGEN_ENABLED = function() Fight(false) end,
    SPELL_UPDATE_COOLDOWN = function() PaintAll(true) end,
    SPELL_UPDATE_USABLE = function() PaintAll() end,
    PLAYER_TARGET_CHANGED = function() PaintAll() end,
    UPDATE_MOUSEOVER_UNIT = function() if fighting then PaintAll() end end,
    UNIT_HEALTH = function(_, unit)
        if unit == "player" and fighting and bar and DB().enabled then PaintHealth() end
    end,
    ENCOUNTER_START = function() encounter = true; PaintAll() end,
    ENCOUNTER_END = function() encounter = false; PaintAll() end,
    UNIT_AURA = function(_, unit) if unit == "player" then PaintSeal() end end,
}

M.onOptionChanged = function(path)
    if path:find("^dashboard%.hide") then Rebuild() end
    if bar and (path == "dashboard.perRow" or path == "dashboard.gap" or path == "dashboard.align"
        or path == "dashboard.middle" or path == "dashboard.shape") then
        ns:AfterCombat("dash-layout", Layout)
    end
    if path:find("^dashboard%.") then M.Refresh() end
end

M.slash = {
    dash = {
        desc = "ready square: on, off, lock, unlock, reset, crescent or rows",
        run = function(args)
            local a = (args or ""):match("^%s*(%S*)"):lower()
            if a == "lock" or a == "unlock" then
                ns:SetOption("dashboard.locked", a == "lock")
                ns:Print("ready square " .. a .. "ed")
            elseif a == "crescent" or a == "rows" then
                ns:SetOption("dashboard.shape", a)
                ns:Print("ready square shape: " .. a)
            elseif a == "reset" then
                ns.cdb[PlaceKey()] = nil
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
        ("enabled=%s locked=%s fighting=%s tiles=%d seal=%s shape=%s"):format(tostring(DB().enabled), tostring(DB().locked),
            tostring(fighting), #tiles, sealTile and sealTile.container and "engine" or "none", Shape()),
        "order: " .. table.concat(names, ", "),
        "ready: " .. table.concat(ready, ", "),
        ("presses go to: %s; range dim %s; boss fight %s"):format(ns.CastUnit(),
            DB().rangeDim ~= false and "on" or "off", tostring(encounter)),
        ("bottom row by health: %s (%s)"):format(DB().emergencyByHealth ~= false and "on" or "off", healthVia),
    }
end

ns:RegisterModule("Dashboard", M)
