-------------------------------------------------------------------------------
-- Mana.lua: your mana as a pouch of Stormlight spheres (the author, 29 Dec)
--
-- Four looks of one painted pouch lie on top of each other: spent at the
-- bottom, then three spheres lit, four lit, and all five blazing. Each upper
-- look is as solid as your mana says: the "three lit" one comes in between
-- empty and half, "four lit" between half and three quarters, the blazing
-- one above that. So the pouch dims smoothly as mana falls.
--
-- In a fight your mana is a secret number. It is never read here: the game
-- works out each look's strength itself (UnitPowerPercent with a curve) and
-- the result goes straight into SetAlpha, which takes secret values. Outside
-- a fight the plain numbers are used, by the same arithmetic.
--
-- Place: in the hollow of the cooldown crescent (the frame of Dashboard.lua,
-- which is only read here), or the bottom middle of the screen without it.
-- Pictures: Media\sb_ui_pouch_<100|75|50|0>.blp, sheets of 8 x 4 frames of
-- 256 px, a slow 4 second loop (research/art/make_fx_video.py).
-------------------------------------------------------------------------------
local _, ns = ...

local M = {}
ns.Mana = M

local MEDIA = "Interface\\AddOns\\Shockblessed\\Media\\"
local MANA = (Enum and Enum.PowerType and Enum.PowerType.Mana) or 0
local COLS, ROWS, SECONDS = 8, 4, 4
-- each look above the spent one: the share of mana where it starts to show and where it is whole
local LOOKS = { { key = "50", from = 0.02, to = 0.50 }, { key = "75", from = 0.50, to = 0.75 }, { key = "100", from = 0.75, to = 0.97 } }
M.looks = LOOKS
local SIZE = 120                -- on a screen 1080 units high
local HOLLOW = 0.30             -- the hollow's middle, as a share of the crescent's height below its top edge
local BODY = 0.17               -- the pouch itself sits this share of the picture below its middle (light rises above)
-- On the belt (the author, 29 Dec): a small pouch at the hip, in the effects' own frame of
-- reference (Effects.lua: 256 units, the body 155 of them, its middle at the frame's middle),
-- so it keeps its place and share of the body as the camera moves in and out.
local BELT = { side = 40, x = -24, y = -14 }
local DEFAULTS = { enabled = true, size = 1, x = 0, y = 0, where = "belt" }

local frame, base
local scale = 1                 -- what UnitPowerPercent counts in: 0..1, or 0..100
local scaleSeen = false
local how = "nothing yet"
local refused = 0

local function DB() return ns.db.mana end

local function Flip(t)
    local g = t:CreateAnimationGroup()
    g:SetLooping("REPEAT")
    local f = g:CreateAnimation("FlipBook")
    f:SetDuration(SECONDS)
    f:SetFlipBookRows(ROWS)
    f:SetFlipBookColumns(COLS)
    f:SetFlipBookFrames(ROWS * COLS)
    f:SetFlipBookFrameWidth(0)
    f:SetFlipBookFrameHeight(0)
    g:Play()
    return g
end

local function Curve(look)
    if not (C_CurveUtil and C_CurveUtil.CreateCurve) then return nil end
    local ok, curve = pcall(C_CurveUtil.CreateCurve)
    if not ok or not curve then return nil end
    local okAdd = pcall(function()
        curve:AddPoint(0, 0)
        curve:AddPoint(look.from * scale, 0)
        curve:AddPoint(look.to * scale, 1)
        curve:AddPoint(1 * scale, 1)
    end)
    return okAdd and curve or nil
end

local function Share(look, part)
    return math.min(1, math.max(0, (part - look.from) / (look.to - look.from)))
end

-- Out of a fight: is the game's percentage 0..1 or 0..100? Compared once with the plain numbers.
local function LearnScale(part)
    if scaleSeen or not UnitPowerPercent then return end
    local ok, v = pcall(UnitPowerPercent, "player", MANA)
    v = ok and ns.Plain(v) or nil
    if type(v) ~= "number" or part < 0.05 then return end
    if math.abs(v - part) < 0.03 then
        scaleSeen = true
    elseif math.abs(v - part * 100) < 3 then
        scaleSeen, scale = true, 100
        for _, look in ipairs(LOOKS) do look.curve = nil end
    end
end

local function Update()
    if not frame or not frame:IsShown() then return end
    local cur, max = ns.Plain(UnitPower("player", MANA)), ns.Plain(UnitPowerMax("player", MANA))
    if type(cur) == "number" and type(max) == "number" and max > 0 then
        local part = cur / max
        LearnScale(part)
        for _, look in ipairs(LOOKS) do look.t:SetAlpha(Share(look, part)) end
        how = "read directly"
        return
    end
    if not UnitPowerPercent then how = "hidden, and this client has no UnitPowerPercent"; return end
    local done = true
    for _, look in ipairs(LOOKS) do
        look.curve = look.curve or Curve(look)
        local ok, v = false, nil
        if look.curve then ok, v = pcall(UnitPowerPercent, "player", MANA, false, look.curve) end
        if not (ok and v ~= nil and pcall(look.t.SetAlpha, look.t, v)) then done = false end
    end
    if done then
        how = "by the engine's curve (hidden in a fight)"
    else
        refused = refused + 1
        how = "REFUSED in a fight: the pouch keeps its last look"
        if refused == 1 then ns:Diag("mana.how", how) end
    end
end

local function Place()
    if not frame then return end
    local db = DB()
    local k = (tonumber(UIParent:GetHeight()) or 1080) / 1080
    if not (k > 0.3 and k < 3) then k = 1 end
    local side = SIZE * k * (db.size or 1)
    frame:ClearAllPoints()
    frame:SetScale(1)
    local body = _G.ShockblessedEffects
    if db.where ~= "crescent" and body then
        local s = tonumber(body:GetScale()) or 1
        if not (s > 0) then s = 1 end
        M.bodyScale = s
        side = BELT.side * (db.size or 1)
        frame:SetScale(s)
        frame:SetSize(side, side)
        frame:SetPoint("CENTER", body, "CENTER", BELT.x + (db.x or 0), BELT.y + BODY * side + (db.y or 0))
        frame:SetFrameStrata("MEDIUM")
        M.where = "on the belt"
        frame:SetShown(db.enabled ~= false and (ns.Plain(UnitPowerMax("player", MANA)) or 1) ~= 0)
        return
    end
    frame:SetFrameStrata("LOW")
    frame:SetSize(side, side)
    local bar = _G.ShockblessedDashboard
    local crescent = bar and ns.db.dashboard and ns.db.dashboard.shape ~= "rows"
    local h = crescent and tonumber(bar:GetHeight()) or 0
    if crescent and h > 10 then
        -- sizes are in the crescent's own scale, so the pouch keeps its share of it
        local s = bar:GetEffectiveScale() / UIParent:GetEffectiveScale()
        frame:SetPoint("CENTER", bar, "TOP", (db.x or 0) / s, (-HOLLOW * h) + (BODY * side + (db.y or 0)) / s)
        M.where = "in the crescent"
    else
        frame:SetPoint("CENTER", UIParent, "BOTTOM", db.x or 0, 230 * k + (db.y or 0))
        M.where = "bottom middle of the screen"
    end
    frame:SetShown(db.enabled ~= false and (ns.Plain(UnitPowerMax("player", MANA)) or 1) ~= 0)
end

M.Place = Place

local function Layer(file, level)
    local t = frame:CreateTexture(nil, "ARTWORK", nil, level)
    t:SetAllPoints()
    t:SetTexture(MEDIA .. "sb_ui_pouch_" .. file)
    Flip(t)
    return t
end

local function Build()
    if frame then return end
    frame = CreateFrame("Frame", "ShockblessedMana", UIParent)
    frame:SetFrameStrata("LOW")
    frame:EnableMouse(false)
    base = Layer("0", 1)
    for i, look in ipairs(LOOKS) do
        look.t = Layer(look.key, 1 + i)
        look.t:SetAlpha(0)
    end
    local ears = CreateFrame("Frame")
    ears:SetScript("OnEvent", function() pcall(Update) end)
    for _, event in ipairs({ "UNIT_POWER_UPDATE", "UNIT_POWER_FREQUENT", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" }) do
        pcall(ears.RegisterUnitEvent, ears, event, "player")
    end
    local since = 0
    frame:SetScript("OnUpdate", function(_, dt)
        since = since + dt
        if since < 0.25 then return end
        since = 0
        -- the body's frame is resized with the camera (outside fights): follow it
        local body = _G.ShockblessedEffects
        if M.where == "on the belt" and body and body:GetScale() ~= M.bodyScale then pcall(M.Place) end
        pcall(Update)
    end)
    Place()
    Update()
end

M.onInit = function()
    local db = ns.db
    if type(db.mana) ~= "table" then db.mana = {} end
    for k, v in pairs(DEFAULTS) do
        if db.mana[k] == nil then db.mana[k] = v end
    end
    if not db.mana.belt then                    -- once: the pouch moves from the crescent to the belt, at its own size
        db.mana.belt, db.mana.where, db.mana.size, db.mana.x, db.mana.y = true, "belt", 1, 0, 0
    end
end

M.events = {
    PLAYER_LOGIN = function()
        Build()
        if C_Timer and C_Timer.After then C_Timer.After(2, Place) end     -- once the crescent has its place
    end,
    PLAYER_ENTERING_WORLD = function() Place(); pcall(Update) end,
    UI_SCALE_CHANGED = Place,
    DISPLAY_SIZE_CHANGED = Place,
    PLAYER_REGEN_ENABLED = Place,
}

-- `/sb mana test 40` shows the pouch at 40% for a few seconds (outside a fight)
local function Test(percent)
    if not frame then return end
    local part = math.min(100, math.max(0, percent)) / 100
    frame:SetScript("OnUpdate", nil)
    for _, look in ipairs(LOOKS) do look.t:SetAlpha(Share(look, part)) end
    C_Timer.After(4, function()
        local since = 0
        frame:SetScript("OnUpdate", function(_, dt)
            since = since + dt
            if since < 0.25 then return end
            since = 0
            pcall(Update)
        end)
    end)
end

M.slash = {
    mana = {
        desc = "the mana pouch: on, off, where belt|crescent, size 0.5-2, move <right> <up>, test <percent>",
        run = function(args)
            local a, b, c = (args or ""):lower():match("^%s*(%S*)%s*(%S*)%s*(%S*)")
            local db = DB()
            if a == "size" and tonumber(b) then
                db.size = math.min(2, math.max(0.5, tonumber(b)))
            elseif a == "move" and tonumber(b) then
                db.x, db.y = tonumber(b), tonumber(c) or 0
            elseif a == "where" and (b == "belt" or b == "crescent") then
                db.where, db.x, db.y = b, 0, 0
            elseif a == "test" and tonumber(b) then
                ns:Print("mana pouch shown at " .. b .. "% for four seconds")
                return Test(tonumber(b))
            else
                local v = ns:ParseToggle(args)
                if v == nil then v = db.enabled == false end
                db.enabled = v
            end
            Place()
            ns:Print(("mana pouch %s, size %s, moved %s right and %s up, %s"):format(db.enabled ~= false and "on" or "off",
                tostring(db.size), tostring(db.x), tostring(db.y), M.where or ""))
        end,
    },
}

M.dump = function()
    return {
        ("mana pouch: %s, %s, mana %s, counted in 0..%d%s"):format(DB().enabled ~= false and "on" or "off", M.where or "not placed",
            how, scale, scaleSeen and "" or " (not yet checked)"),
    }
end

ns:RegisterModule("Mana", M)
