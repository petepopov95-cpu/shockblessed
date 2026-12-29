-------------------------------------------------------------------------------
-- Shockblessed -- Strikes.lua
--
-- Cast strikes: when one of your spells goes off, a small picture of it plays
-- for about half a second at the spot you cast on. With a unit under the
-- mouse pointer (hover casting) that spot is the pointer; otherwise it is your
-- target's nameplate.
--
-- Two ways of knowing that a spell went off, because this client may hide
-- the first one in a fight:
--   event      UNIT_SPELLCAST_SUCCEEDED, while its spell id is readable
--   cooldown   the spell's own cooldown starting (the ready square's signal);
--              only for spells that have a cooldown
-- Whichever comes first plays; the other is ignored for one second. The
-- notebook (strike.event, strike.cooldown, strike.secret) says which one
-- this client allows.
--
-- The pictures: without a frame sheet a spell shows its painted icon, round
-- and soft, with a ring of light (no new art). A spell listed in SHEETS
-- plays its own sheet of frames instead (Media\sb_strike_<key>.tga, light
-- on black, made from Petar's clips).
--
-- Everything here is our own plain frames: nothing protected is touched, so
-- it may all happen in a fight. The mouse position is never secret.
-------------------------------------------------------------------------------
local _, ns = ...

local M = {}
ns.Strikes = M

local MEDIA = "Interface\\AddOns\\Shockblessed\\Media\\"
local AGAIN = 1.0               -- seconds in which the same spell is not shown twice
local SENT_FOR = 6              -- how long the place of a key press is remembered (cast time)
local POOL = 6

local DEFAULTS = {
    enabled = true,
    size = 56,                  -- the icon, in pixels; the ring and a sheet are larger
    strength = 0.9,
    where = "auto",             -- "auto" (pointer when a unit is under it, else the target), "pointer", "target"
    hide = {},                  -- [key] = true: no strike for that spell
    drop = "auto",              -- how far under the nameplate the enemy's body is: "auto" or pixels
    big = 1,                    -- on top of the size worked out for a strike that lands on the enemy
}
local DROP_FIXED = 80           -- when the nameplate's place cannot be read
local DROP_SHARE = 0.45         -- "auto": this share of the way from the nameplate down to your own character
-- A strike on the enemy is sized to the enemy: the further its nameplate is
-- above your character, the bigger or nearer it is on screen.
local BODY_WIDE, BODY_MIN, BODY_MAX = 1.7, 170, 440

-- key: the painted icon (sb_spell_<key>) and the sheet (sb_strike_<key>).
-- at = "target": a blow that lands on the enemy. It goes on the enemy's body
-- whenever it has a nameplate, wherever the pointer is.
M.LIST = {
    { name = "Holy Shock", key = "holyshock", color = { 1.00, 0.85, 0.45 } },
    { name = "Judgement", key = "judgement", color = { 1.00, 0.82, 0.35 }, at = "target" },
    { name = "Exorcism", key = "exorcism", color = { 1.00, 0.55, 0.20 } },
    { name = "Hammer of Wrath", key = "hammerofwrath", color = { 0.50, 0.80, 1.00 } },
    { name = "Hammer of Justice", key = "hammerofjustice", color = { 0.50, 0.70, 1.00 }, at = "target" },
    { name = "Holy Strike", key = "holystrike", color = { 1.00, 0.85, 0.40 }, at = "target" },
    { name = "Flash of Light", key = "flashoflight", color = { 1.00, 0.90, 0.60 } },
    { name = "Holy Light", key = "holylight", color = { 1.00, 0.88, 0.50 } },
    { name = "Cleanse", key = "cleanse", color = { 0.60, 1.00, 0.80 } },
    { name = "Lay on Hands", key = "layonhands", color = { 1.00, 0.90, 0.60 } },
}

-- Sheets made from Petar's clips (tools/make_strike.py): 32 frames of 256 px,
-- 8 in a row. `seconds` is how long the whole strike takes; `size` is its
-- width as a multiple of the icon size.
M.SHEETS = {
    holyshock = { rows = 4, cols = 8, seconds = 0.7, size = 2.6 },
    judgement = { rows = 4, cols = 8, seconds = 0.5, size = 2.4 },          -- short, and on the enemy (`at`)
    exorcism = { rows = 4, cols = 8, seconds = 0.9, size = 2.6 },           -- one of the clip's two columns
    hammerofjustice = { rows = 4, cols = 8, seconds = 0.8, size = 2.4 },
    holystrike = { rows = 4, cols = 8, seconds = 0.7, size = 2.6 },
}

local byName = {}
for _, def in ipairs(M.LIST) do byName[def.name] = def end

local pool, nextFrame = {}, 0
local sent                      -- { x, y, hover, at }: where the pointer was at the key press
local counts = { event = 0, cooldown = 0, secret = 0, shown = 0, nowhere = 0 }

local function DB() return ns.db.strikes end
local function Plain(v) return ns.Plain(v) end

-------------------------------------------------------------------------------
-- Where
-------------------------------------------------------------------------------
local function Pointer()
    local ok, x, y = pcall(GetCursorPosition)
    x, y = ok and Plain(x) or nil, ok and Plain(y) or nil
    if type(x) ~= "number" or type(y) ~= "number" then return nil end
    local s = UIParent:GetEffectiveScale()
    if type(s) ~= "number" or s <= 0 then s = 1 end
    return x / s, y / s
end

-- Is a unit under the pointer? true, false, or nil when the game will not say.
local function Hovering()
    -- With a mouse button held to steer, the pointer is hidden and parked:
    -- nothing is under it that you could mean.
    local look = rawget(_G, "IsMouselooking")
    if look then
        local okL, on = pcall(look)
        if okL and Plain(on) == true then return false end
    end
    local ok, e = pcall(UnitExists, "mouseover")
    if not ok then return nil end
    e = Plain(e)
    if e == nil then return nil end
    return e and true or false
end

local function Remember()
    local x, y = Pointer()
    if not x then sent = nil return end
    sent = { x = x, y = y, hover = Hovering(), at = GetTime() }
end

-- A nameplate floats over the enemy's head, so a strike drawn on it covers
-- the health bar and hits nothing. The body is under it: how far depends on
-- the enemy's size and the camera, which an addon cannot know. In a melee
-- fight the enemy stands between its nameplate and your own character, so
-- "auto" goes a share of that way down. Where the plate's place is hidden,
-- a fixed distance is used.
local plateRead                 -- true / false: could the nameplate's place be read (for /sb debug)
local function Drop(plate)
    local drop = DB().drop
    if type(drop) == "number" then return drop end
    local ok, d = pcall(function()
        local _, py = plate:GetCenter()
        py = Plain(py)
        local ps, us = Plain(plate:GetEffectiveScale()), UIParent:GetEffectiveScale()
        local _, cy = UIParent:GetCenter()
        if type(py) ~= "number" or type(ps) ~= "number" or type(cy) ~= "number" or us <= 0 then return nil end
        local gap = py * ps / us - (cy - 40)            -- from the plate down to your character's middle
        return math.min(260, math.max(40, gap * DROP_SHARE))
    end)
    local read = ok and type(d) == "number"
    if read ~= plateRead then
        plateRead = read
        ns:Diag("strike.plate", read and "the nameplate's place can be read" or "the nameplate's place is hidden; fixed drop")
    end
    return read and d or DROP_FIXED
end

local function OnTarget(f)
    local okP, plate = pcall(C_NamePlate.GetNamePlateForUnit, "target")
    if not okP or not plate then return false end
    local drop = Drop(plate)
    if not pcall(f.SetPoint, f, "CENTER", plate, "CENTER", 0, -drop) then return false end
    return true, drop
end

-- Puts `f` where the spell went. Returns false when there is no such place.
local function Place(f, def)
    local where = DB().where
    if def and def.at == "target" and where ~= "pointer" then
        f:ClearAllPoints()
        local ok, drop = OnTarget(f)
        if ok then return true, drop end
    end
    local s = sent
    if not s or GetTime() - s.at > SENT_FOR then
        local x, y = Pointer()
        s = x and { x = x, y = y, hover = Hovering() } or nil
    end
    f:ClearAllPoints()
    local atPointer = where == "pointer" or (where ~= "target" and s and s.hover ~= false)
    if atPointer and s then
        f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", s.x, s.y)
        return true
    end
    return OnTarget(f)
end

-------------------------------------------------------------------------------
-- Drawing
-------------------------------------------------------------------------------
local function Step(group, target, kind, order, seconds)
    local a = group:CreateAnimation(kind)
    a:SetTarget(target)
    a:SetOrder(order)
    a:SetDuration(seconds)
    return a
end

local function Fade(group, target, order, seconds, from, to)
    local a = Step(group, target, "Alpha", order, seconds)
    a:SetFromAlpha(from)
    a:SetToAlpha(to)
    return a
end

local function Grow(group, target, order, seconds, from, to)
    local a = Step(group, target, "Scale", order, seconds)
    a:SetScaleFrom(from, from)
    a:SetScaleTo(to, to)
    if a.SetSmoothing then a:SetSmoothing("OUT") end
    return a
end

local function NewFrame()
    local f = CreateFrame("Frame", nil, UIParent)
    f:SetFrameStrata("HIGH")
    f:EnableMouse(false)
    f:SetSize(64, 64)

    f.glow = f:CreateTexture(nil, "BACKGROUND")
    f.glow:SetTexture(MEDIA .. "sb_glow")
    f.glow:SetBlendMode("ADD")
    f.glow:SetPoint("CENTER")
    f.ring = f:CreateTexture(nil, "ARTWORK")
    f.ring:SetTexture(MEDIA .. "sb_cursor_ring")
    f.ring:SetBlendMode("ADD")
    f.ring:SetPoint("CENTER")
    f.icon = f:CreateTexture(nil, "ARTWORK", nil, 2)
    f.icon:SetPoint("CENTER")
    f.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    -- round, with a soft edge; a client without masks shows the square icon
    pcall(function()
        local mask = f:CreateMaskTexture()
        mask:SetTexture(MEDIA .. "sb_glow", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(f.icon)
        f.icon:AddMaskTexture(mask)
    end)
    f.sheet = f:CreateTexture(nil, "OVERLAY")
    f.sheet:SetBlendMode("ADD")
    f.sheet:SetPoint("CENTER")
    for _, t in ipairs({ f.glow, f.ring, f.icon, f.sheet }) do t:SetAlpha(0) end

    -- the icon pop: in fast, a short rest, then up and out
    local pop = f:CreateAnimationGroup()
    Fade(pop, f.icon, 1, 0.08, 0, 1)
    Grow(pop, f.icon, 1, 0.12, 0.55, 1)
    Fade(pop, f.glow, 1, 0.08, 0, 0.7)
    Fade(pop, f.ring, 1, 0.08, 0, 0.9)
    Grow(pop, f.ring, 1, 0.12, 0.5, 1)
    Fade(pop, f.icon, 2, 0.14, 1, 1)
    Fade(pop, f.icon, 3, 0.30, 1, 0)
    local rise = Step(pop, f.icon, "Translation", 3, 0.30)
    rise:SetOffset(0, 10)
    Fade(pop, f.glow, 2, 0.44, 0.7, 0)
    Fade(pop, f.ring, 2, 0.44, 0.9, 0)
    Grow(pop, f.ring, 2, 0.44, 1, 1.7)
    f.pop = pop

    -- a sheet of frames from a clip; its numbers are set when it is played
    local play = f:CreateAnimationGroup()
    Fade(play, f.sheet, 1, 0.001, 1, 1)
    f.flip = Step(play, f.sheet, "FlipBook", 2, 1)
    f.play = play
    return f
end

local function Frame()
    nextFrame = nextFrame % POOL + 1
    local f = pool[nextFrame]
    if not f then
        f = NewFrame()
        pool[nextFrame] = f
    end
    f.pop:Stop()
    f.play:Stop()
    return f
end

local function Picture(def)
    local I = ns.SpellIcons
    if I and I.MAP and I.MAP[def.name] and (not I.IsOn or I.IsOn()) then
        return MEDIA .. "sb_spell_" .. I.MAP[def.name]
    end
    local ok, tex = pcall(C_Spell.GetSpellTexture, def.name)
    return ok and tex or MEDIA .. "sb_spell_" .. def.key
end

local function Show(def)
    local db = DB()
    local f = Frame()
    local placed, drop = Place(f, def)
    if not placed then
        counts.nowhere = counts.nowhere + 1
        return false
    end
    local size = db.size or DEFAULTS.size
    -- on the enemy: as wide as the enemy looks, whatever the icon size is
    local body = drop and math.min(BODY_MAX, math.max(BODY_MIN, drop * BODY_WIDE)) * (db.big or 1) or nil
    f:SetAlpha(db.strength or DEFAULTS.strength)
    local sheet = M.SHEETS[def.key]
    if sheet then
        f.sheet:SetTexture(MEDIA .. "sb_strike_" .. def.key)
        local wide = body or size * (sheet.size or 2.4)
        f.sheet:SetSize(wide, wide)
        f.flip:SetDuration(sheet.seconds or 1)
        f.flip:SetFlipBookRows(sheet.rows)
        f.flip:SetFlipBookColumns(sheet.cols)
        f.flip:SetFlipBookFrames(sheet.frames or sheet.rows * sheet.cols)
        f.flip:SetFlipBookFrameWidth(0)
        f.flip:SetFlipBookFrameHeight(0)
        f.play:Play()
    else
        local c = def.color
        if body then size = body / 2.4 end
        f.icon:SetTexture(Picture(def))
        f.icon:SetSize(size, size)
        f.glow:SetSize(size * 2.2, size * 2.2)
        f.glow:SetVertexColor(c[1], c[2], c[3])
        f.ring:SetSize(size * 1.5, size * 1.5)
        f.pop:Play()
    end
    counts.shown = counts.shown + 1
    return true
end

-- `how`: "event" or "cooldown"
local function Fire(def, how)
    local db = DB()
    if not db.enabled or db.hide[def.key] then return end
    local now = GetTime()
    if def.last and now - def.last < AGAIN then return end
    def.last = now
    counts[how] = counts[how] + 1
    ns:Diag("strike." .. how, def.name)
    local ok, err = pcall(Show, def)
    if not ok then ns:Diag("strike.error", tostring(err)) end
end

-------------------------------------------------------------------------------
-- Knowing that a spell went off
-------------------------------------------------------------------------------
-- Both cast events come from our own frame, asked for the player only, so the
-- unit never has to be read.
local function OnSent()
    Remember()
end

local function OnSucceeded(_, _, spellID)
    spellID = Plain(spellID)
    if spellID == nil then
        counts.secret = counts.secret + 1
        ns:Diag("strike.secret", "the cast event came hidden; the cooldown is used")
        return
    end
    local ok, name = pcall(C_Spell.GetSpellName, spellID)
    local def = ok and byName[Plain(name) or ""]
    if def then Fire(def, "event") end
end

-- The ready square's rule: a cooldown runs, and it is not the shared one.
-- The first look at each spell only notes its state.
local function OnCooldown()
    if not ns.db or not DB().enabled then return end
    for _, def in ipairs(M.LIST) do
        if def.id then
            local ok, info = pcall(C_Spell.GetSpellCooldown, def.id)
            if ok and type(info) == "table" then
                local active, gcd = Plain(info.isActive), Plain(info.isOnGCD)
                local cooling = def.cooling
                if active == false then
                    cooling = false
                elseif active == true then
                    if gcd == false then cooling = true end
                else                                        -- a client without the flag
                    local d = Plain(info.duration)
                    if type(d) == "number" then cooling = d > 1.6 end
                end
                if cooling and def.cooling == false then Fire(def, "cooldown") end
                def.cooling = cooling
            end
        end
    end
end

local function Learn()
    local Known = ns.Dashboard and ns.Dashboard.KnownSpell
    for _, def in ipairs(M.LIST) do
        local info = Known and Known(def.name)
        local id = info and info.spellID or nil
        if id ~= def.id then def.id, def.cooling = id, nil end
    end
    OnCooldown()
end

-------------------------------------------------------------------------------
-- Preview: every spell you know, one after another, at the pointer
-------------------------------------------------------------------------------
local turn = 0
function M.Preview(key)
    local list = {}
    for _, def in ipairs(M.LIST) do
        if (key and def.key == key) or (not key and def.id) then list[#list + 1] = def end
    end
    if #list == 0 then
        for _, def in ipairs(M.LIST) do if not key or def.key == key then list[#list + 1] = def end end
    end
    turn = turn + 1
    local mine = turn
    local function Next(i)
        if mine ~= turn or not list[i] then return end
        local x, y = Pointer()
        sent = x and { x = x, y = y, hover = true, at = GetTime() } or nil
        list[i].last = nil
        pcall(Show, list[i])
        C_Timer.After(0.8, function() Next(i + 1) end)
    end
    Next(1)
    return #list
end

-------------------------------------------------------------------------------
-- Module
-------------------------------------------------------------------------------
M.onInit = function()
    local db = ns.db
    if type(db.strikes) ~= "table" then db.strikes = {} end
    for k, v in pairs(DEFAULTS) do
        if db.strikes[k] == nil then db.strikes[k] = type(v) == "table" and {} or v end
    end
end

local casts = CreateFrame("Frame")
M.casts = casts
casts:SetScript("OnEvent", function(_, event, ...)
    local ok, err = pcall(event == "UNIT_SPELLCAST_SENT" and OnSent or OnSucceeded, ...)
    if not ok and ns.db then ns:Diag("strike.error", tostring(err)) end
end)
local function Listen()
    for _, event in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED" }) do
        if not pcall(casts.RegisterUnitEvent, casts, event, "player") then
            ns:Diag("strike.noevent", event)
        end
    end
end

M.events = {
    PLAYER_LOGIN = function() Listen(); Learn() end,
    SPELLS_CHANGED = Learn,
    SPELL_UPDATE_COOLDOWN = OnCooldown,
}

local WHERE = { auto = true, pointer = true, target = true }

M.slash = {
    strike = {
        desc = "cast strikes: on, off, test, test <spell>, size <30-120>, where auto|pointer|target, drop auto|<0-300>, big <0.4-3>",
        run = function(args)
            local a, b = (args or ""):lower():match("^%s*(%S*)%s*(%S*)")
            if a == "test" then
                local n = M.Preview(b ~= "" and b or nil)
                if n == 0 then ns:Print("no such strike: " .. b) end
                return
            end
            if a == "size" then
                local n = tonumber(b)
                if not n or n < 30 or n > 120 then return ns:Print("size is a number from 30 to 120") end
                ns:SetOption("strikes.size", n)
                return ns:Print("cast strikes size " .. n)
            end
            if a == "big" then
                local n = tonumber(b)
                if not n or n < 0.4 or n > 3 then return ns:Print("big is a number from 0.4 to 3 (1 is the worked-out size)") end
                ns:SetOption("strikes.big", n)
                return ns:Print("strikes on the enemy: " .. n .. " times the worked-out size")
            end
            if a == "drop" then
                local n = tonumber(b)
                if b ~= "auto" and (not n or n < 0 or n > 300) then return ns:Print("drop is auto, or a number from 0 to 300") end
                ns:SetOption("strikes.drop", n or "auto")
                return ns:Print("cast strikes land " .. (n and (n .. " under the nameplate") or "on the enemy's body (auto)"))
            end
            if a == "where" then
                if not WHERE[b] then return ns:Print("where is auto, pointer or target") end
                ns:SetOption("strikes.where", b)
                return ns:Print("cast strikes at: " .. b)
            end
            local v = ns:ParseToggle(args)
            if v == nil then v = not DB().enabled end
            ns:SetOption("strikes.enabled", v)
            ns:Print("cast strikes " .. (v and "on" or "off"))
        end,
    },
}

M.dump = function()
    local db = DB()
    local known = 0
    for _, def in ipairs(M.LIST) do if def.id then known = known + 1 end end
    return {
        ("enabled=%s where=%s size=%s drop=%s spells=%d/%d"):format(tostring(db.enabled), tostring(db.where),
            tostring(db.size), tostring(db.drop) .. " big=" .. tostring(db.big) .. " plate=" .. tostring(plateRead), known, #M.LIST),
        ("by event=%d by cooldown=%d hidden events=%d shown=%d no place=%d"):format(
            counts.event, counts.cooldown, counts.secret, counts.shown, counts.nowhere),
    }
end

ns:RegisterModule("Strikes", M)
