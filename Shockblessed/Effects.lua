-------------------------------------------------------------------------------
-- Shockblessed -- Effects.lua
--
-- Moving pictures around your character: one look per seal, one for the
-- Hexcalibur proc and one for the Soulforge proc.
--
-- An addon cannot put anything on the character or the sword in the world, so
-- these are drawn on the screen, where the character stands. They cannot
-- follow a swing or a tilted camera, and they are always in front of you: the
-- pictures therefore leave the body itself free.
--
-- Your buffs are secret in a fight. As in Dashboard.lua each effect lives in
-- an engine aura slot that shows and hides itself; which one is up is never
-- read. The engine also starts our animations when the buff arrives
-- (AddAuraShownAnimation). Nothing inside an aura button gets a script, a
-- hook or a child frame (taint).
--
-- Each picture (Media\sb_fx_<key>.tga) is a sheet of 256 px frames, 8 in a
-- row, made from Petar's videos by research/art/make_fx_video.py: 8 rows, a
-- 4 second loop (`rows = 8`).
-------------------------------------------------------------------------------
local _, ns = ...

local M = {}
ns.Effects = M

local MEDIA = "Interface\\AddOns\\Shockblessed\\Media\\"
local COLS, FPS = 8, 16
-- A frame is 256 units; the character's 2 yards are 155 of them, and the
-- frame's centre is the middle of the body.
local CANVAS, UNITS_PER_YARD = 256, 78
local BODY_BELOW = 0.8          -- yards from the middle of the screen (the camera looks at the head) to the middle of the body
local VIEW = 1.12               -- how many yards of height the camera sees per yard of distance [estimate]
local QUIET = 1                 -- outside a fight: as solid as in one (Petar, 29 Dec: too transparent)

M.LIST = {
    { key = "righteousness", rows = 8, label = "Seal of Righteousness", seal = true },
    { key = "command", rows = 8, label = "Seal of Command", seal = true },
    -- the lattice fills a small part of the canvas, so only that part is in the sheet, magnified
    -- 1.64 times: drawn smaller and off to the left, it is that much sharper up close
    { key = "wisdom", rows = 8, size = 0.61, x = -63, y = 11, label = "Seal of Wisdom", seal = true },
    { key = "light", rows = 8, label = "Seal of Light", seal = true },
    { key = "crusader", rows = 8, label = "Seal of the Crusader", seal = true },
    { key = "justice", rows = 8, label = "Seal of Justice", seal = true },
    { key = "fury", rows = 8, label = "Seal of Fury", seal = true },
    { key = "hexcalibur", rows = 8, forming = true, label = "Hexcalibur", proc = "hexcalibur" },
    { key = "soulforge", rows = 8, forming = true, label = "Soulforge, 4 pieces", proc = "soulforge" },
    -- Auras: a thin sigil on the floor, wider than anything a seal draws
    -- (1.6: at 1.3 the thorn ring sat right against the Righteousness ring),
    -- centred on the feet (80 units below the middle), slow,
    -- because it is up for hours together with a seal.
    { key = "retribution", rows = 4, fps = 8, size = 1.6, y = -80, alpha = 0.75, label = "Retribution Aura", aura = true },
    { key = "concentration", rows = 4, fps = 8, size = 1.6, y = -80, alpha = 0.75, label = "Concentration Aura", aura = true },
    -- stand-in until it has art of its own: Concentration's glyph ring in pale gold
    { key = "devotion", rows = 4, fps = 8, size = 1.6, y = -80, alpha = 0.75, label = "Devotion Aura", aura = true },
}

local root                      -- holds everything; only its alpha changes in a fight
local wrath                     -- Holy Wrath's own frame (a cast, not a buff)
local slots = {}                -- effect key -> { container, ids = "1,2" }
local show                      -- the preview's own frame
local previewing = false
local fighting = false
local zoomSeen
local drawn = {}                -- the pictures inside engine slots: { t = texture, owner = button, def = }
local fight = { ratio = 1, refused = false }   -- following the camera during a fight (see FitFight)

local function DB() return ns.db.effects end

-------------------------------------------------------------------------------
-- Drawing. `owner` is an engine aura button while it is being set up, or the
-- preview's frame. Returns the animation groups with the engine method that
-- starts each: the loop while the buff shows.
-------------------------------------------------------------------------------
-- A floor ring is painted as seen from a low camera (2.6 times as wide as tall). The game does not tell
-- addons how steeply the camera looks down, so how round the rings are drawn is yours to set
-- (`/sb fx round`): 1 as painted, 2.6 a full circle as seen from straight above.
local function Tall(def)
    if not def.aura then return 1 end
    local auto = DB().autoround and M.pitch and M.pitch.tall
    return auto or math.min(2.6, math.max(1, DB().round or 1))
end

-- Looking down also brings everything closer to the middle of the screen, where the camera's own
-- turning point is: your feet lie right under it from straight above. The same number says by how
-- much: 1 for the low camera the places were made for, 0 from straight above.
local TOP = 40           -- Petar set this himself on 29 Dec
local AURA = { aura = true }
local function Look()
    local tall = Tall(AURA)
    if tall <= 1 then return 1 end
    local sin = tall / 2.6
    return math.sqrt(math.max(0, 1 - sin * sin)) / 0.923
end

local function Sheet(owner, def, layer)
    local t = owner:CreateTexture(nil, "ARTWORK", nil, layer)
    local side = CANVAS * (def.size or 1)
    t:SetSize(side, side * Tall(def))
    t:SetPoint("CENTER", owner, "CENTER", def.x or 0, (def.y or 0) * (def.aura and Look() or 1))
    -- Sharp: the same sheet with frames of 512 px (4096 px wide), stored compressed (sb_fxh_<key>.blp,
    -- research/art/blp_dxt5.py), which costs the memory the plain 2048 px sheet did. The plain
    -- sheets stay as the way back (`/sb fx sharp off`): the game does not say when a picture fails to load.
    t:SetTexture(MEDIA .. (DB().sharp ~= false and "sb_fxh_" or "sb_fx_") .. def.key)
    -- Solid by default: the sheet's alpha says what covers the world behind it. `add = true` is
    -- light laid over the picture instead, for what is drawn across the character's body.
    t:SetBlendMode(def.add and "ADD" or "BLEND")
    return t
end

local function Draw(owner, def)
    local rows, strength = def.rows or 4, def.alpha or 1
    -- Without its animation the texture would show all 32 frames at once, so
    -- it stays invisible until the first step of the loop (as in Blizzard's
    -- ActionButtonSpellAlerts.xml).
    local loop = Sheet(owner, def, 1)
    loop:SetAlpha(0)
    local run = loop:CreateAnimationGroup()
    run:SetLooping("REPEAT")
    if not def.forming then                   -- (with a forming clip the texture's own alpha shows it, see below)
        local on = run:CreateAnimation("Alpha")
        on:SetFromAlpha(strength)
        on:SetToAlpha(strength)
        on:SetDuration(0.001)
        on:SetOrder(1)
    end
    local flip = run:CreateAnimation("FlipBook")
    flip:SetOrder(2)
    flip:SetDuration(rows * COLS / (def.fps or FPS))
    flip:SetFlipBookRows(rows)
    flip:SetFlipBookColumns(COLS)
    flip:SetFlipBookFrames(rows * COLS)
    flip:SetFlipBookFrameWidth(0)
    flip:SetFlipBookFrameHeight(0)

    -- Nothing else is drawn: a still or a growing copy of the picture over the
    -- moving one read as a second effect on top (Petar, 29 Dec).
    local groups = { { run, "AddAuraShownAnimation" } }
    if not def.forming then return groups, loop end

    -- A proc forms, stands, and fades (Petar's forming clip, then his loop, then the forming clip
    -- backwards). Forming: its own sheet plays once when the buff shows, and the loop is held
    -- invisible meanwhile by a second group of its own, so the loop's group above now only flips
    -- frames and the texture's own alpha is what shows it.
    loop:SetAlpha(strength)
    local function Once(suffix, seconds, fadeOutAt)
        local t = Sheet(owner, { key = def.key .. suffix, size = def.size, x = def.x, y = def.y, add = def.add }, 2)
        t:SetAlpha(0)
        local g = t:CreateAnimationGroup()
        local a = g:CreateAnimation("Alpha")
        a:SetFromAlpha(strength); a:SetToAlpha(strength); a:SetDuration(0.001); a:SetOrder(1)
        local fl = g:CreateAnimation("FlipBook")
        fl:SetOrder(2); fl:SetDuration(seconds)
        fl:SetFlipBookRows(4); fl:SetFlipBookColumns(COLS); fl:SetFlipBookFrames(4 * COLS)
        fl:SetFlipBookFrameWidth(0); fl:SetFlipBookFrameHeight(0)
        if fadeOutAt then                       -- hands over to the loop softly
            local out = g:CreateAnimation("Alpha")
            out:SetOrder(2); out:SetStartDelay(fadeOutAt); out:SetDuration(seconds - fadeOutAt)
            out:SetFromAlpha(strength); out:SetToAlpha(0)
        end
        return g, t
    end
    local IN, OUT, BLEND = 2.0, 2.5, 0.3
    local forming = Once("_in", IN, IN - BLEND)
    local hold = loop:CreateAnimationGroup()    -- the loop stays unseen while the proc forms
    hold:SetToFinalAlpha(true)
    local h1 = hold:CreateAnimation("Alpha")
    h1:SetFromAlpha(0); h1:SetToAlpha(0); h1:SetDuration(IN - BLEND); h1:SetOrder(1)
    local h2 = hold:CreateAnimation("Alpha")
    h2:SetFromAlpha(0); h2:SetToAlpha(strength); h2:SetDuration(BLEND); h2:SetOrder(2)
    groups[#groups + 1] = { forming, "AddAuraShownAnimation", once = true }
    groups[#groups + 1] = { hold, "AddAuraShownAnimation", once = true }
    -- Fading: the engine has no moment "the buff is about to end" except the window in which a
    -- refresh would carry time over (its "pandemic" window). Where a buff has one, the way out
    -- plays there and the loop leaves; where it has none, the effect simply ends with the buff.
    local fading = Once("_out", OUT)
    local leave = loop:CreateAnimationGroup()
    leave:SetToFinalAlpha(true)
    local l1 = leave:CreateAnimation("Alpha")
    l1:SetFromAlpha(strength); l1:SetToAlpha(0); l1:SetDuration(BLEND); l1:SetOrder(1)
    groups[#groups + 1] = { fading, "AddPandemicEnterAnimation", once = true, out = true }
    groups[#groups + 1] = { leave, "AddPandemicEnterAnimation", once = true, out = true }
    -- refreshed while it was fading: the loop stands again
    local back = loop:CreateAnimationGroup()
    back:SetToFinalAlpha(true)
    local b1 = back:CreateAnimation("Alpha")
    b1:SetFromAlpha(0); b1:SetToAlpha(strength); b1:SetDuration(BLEND); b1:SetOrder(1)
    groups[#groups + 1] = { back, "AddPandemicLeaveAnimation", once = true, back = true }
    return groups, loop
end

-------------------------------------------------------------------------------
-- Engine slots
-------------------------------------------------------------------------------
-- The buff ids of an effect, or nil when you do not have it.
local function IDs(def)
    if def.seal or def.aura then
        local info = ns.Dashboard.KnownSpell(def.label)
        if not info then return nil end
        local ids = { [info.spellID] = true }
        -- the buff may carry another id than the spell that casts it (learned below)
        local learned = ns.cdb and ns.cdb.fxIds and ns.cdb.fxIds[def.key]
        if learned then ids[learned] = true end
        return ids
    end
    for _, d in ipairs(ns.Procs.EXTRA) do
        if d.key == def.proc then return ns.Procs.BuffIDs(d) end
    end
end

local function Fingerprint(ids)
    local list = {}
    for id in pairs(ids) do list[#list + 1] = id end
    table.sort(list)
    return table.concat(list, ",")
end

local function BuildSlot(def, ids)
    local ok, c = pcall(CreateFrame, "AuraContainer", nil, root, "CustomAuraContainerTemplate")
    if not ok or not c or not c.AddAuraSlot then
        ns:Diag("fx.engine", "no aura container on this client")
        return nil
    end
    c:SetAllPoints(root)
    -- What lies in front: aura rings at the back, the seal over them, a proc over both (Petar, 29 Dec).
    pcall(c.SetFrameLevel, c, root:GetFrameLevel() + (def.aura and 1 or def.seal and 10 or 20))
    local okSlot, err = pcall(c.AddAuraSlot, c, "fx" .. def.key, "HELPFUL", {
        candidateFilters = { includeSpellIDs = ids },
        initializeFrame = function(b)
            b:EnableMouse(false)
            b:SetAllPoints(c)
            local how = {}
            local groups, loop = Draw(b, def)
            drawn[#drawn + 1] = { t = loop, owner = b, def = def }
            for _, g in ipairs(groups) do
                local group, method = g[1], g[2]
                local add = b[method] or (not g.once and b.AddAuraShownAnimation)
                local okA, errA = false, "no such method on this client"
                if type(add) == "function" then okA, errA = pcall(add, b, group) end
                if not okA and not g.once then group:Play() end       -- the loop then runs for good; it only shows with the button
                how[#how + 1] = method .. (okA and " ok" or (" refused: " .. tostring(errA)))
            end
            how = table.concat(how, "; ")
            ns:Diag("fx.animation", how)
        end,
    })
    if not okSlot then
        ns:Diag("fx." .. def.key, "slot refused: " .. tostring(err))
        c:Hide()
        return nil
    end
    c:SetUnit("player")
    return c
end

-- Containers are made, shown and hidden out of combat only. A slot's buff ids
-- are fixed, so a new seal rank gets a new slot.
local function RefreshSlots()
    if not root then return end
    ns:AfterCombat("effects-slots", function()
        local db = DB()
        for _, def in ipairs(M.LIST) do
            local on = db.enabled and not db.hide[def.key]
            local s = slots[def.key]
            local ids = on and IDs(def) or nil
            local mark = ids and Fingerprint(ids)
            if mark and def.aura then mark = mark .. "@" .. def.size .. "x" .. Tall(def) end      -- its ring moved (see Lanes)
            if mark and (not s or s.mark ~= mark) then
                if s and s.container then s.container:SetEnabled(false); s.container:Hide() end
                for i = #drawn, 1, -1 do
                    if drawn[i].def == def then table.remove(drawn, i) end
                end
                s = { mark = mark, container = BuildSlot(def, ids), on = true }
                slots[def.key] = s
            end
            if s and s.container then
                on = ids ~= nil
                if s.on ~= on then
                    s.on = on
                    s.container:SetEnabled(on)
                    s.container:SetShown(on)
                end
            end
        end
    end)
end

-- A seal or aura whose buff has another id than its spell never shows, since
-- a slot only knows ids. Outside a fight your buffs can be read: the one with
-- the effect's name is looked up, and a differing id is kept for this
-- character and gets its slot at once.
local function LearnIDs()
    if not root or InCombatLockdown() or not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return end
    local found
    for _, def in ipairs(M.LIST) do
        if def.seal or def.aura then
            local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", def.label, "HELPFUL")
            local id = ok and type(aura) == "table" and not (ns.IsSecret and ns.IsSecret(aura)) and ns.Plain(aura.spellId)
            local info = type(id) == "number" and ns.Dashboard.KnownSpell(def.label)
            ns.cdb.fxIds = ns.cdb.fxIds or {}
            if info and id ~= info.spellID and ns.cdb.fxIds[def.key] ~= id then
                ns.cdb.fxIds[def.key] = id
                ns:Diag("fx." .. def.key .. ".id", "the buff is " .. id .. ", the spell " .. info.spellID)
                found = true
            end
        end
    end
    if found then RefreshSlots() end
end

-- Several auras at once (yours and other paladins') lie in rings that widen
-- outward and never share a ring. Which auras are up can only be read outside
-- a fight, so the rings are dealt there: the auras that are up take the
-- inner rings in list order, the others the rings left over, so that one
-- arriving in the middle of a fight still has a ring to itself.
local LANES = { 1.6, 2.05, 2.6 }
local function Lanes()
    if not root or InCombatLockdown() or not (C_UnitAuras and C_UnitAuras.GetAuraDataBySpellName) then return end
    local up, rest = {}, {}
    for _, def in ipairs(M.LIST) do
        if def.aura then
            local ok, aura = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", def.label, "HELPFUL")
            local there = ok and type(aura) == "table"
            local t = there and up or rest
            t[#t + 1] = def
        end
    end
    local changed
    local i = 0
    for _, list in ipairs({ up, rest }) do
        for _, def in ipairs(list) do
            i = i + 1
            local size = LANES[i] or (LANES[#LANES] + 0.5 * (i - #LANES))
            if def.size ~= size then def.size = size; changed = true end
        end
    end
    M.lanes = #up
    if changed then RefreshSlots() end
end

-------------------------------------------------------------------------------
-- Place and size. Moving or scaling the frame around an engine slot is
-- refused in a fight, so the camera is followed between fights only.
-------------------------------------------------------------------------------
local function Zoom()
    if not GetCameraZoom then return nil end
    local ok, z = pcall(GetCameraZoom)
    z = ok and ns.Plain(z) or nil
    return type(z) == "number" and z or nil
end

-- the scale that fits camera distance `z`, and the frame's place in its own units
local function Wanted(z)
    local db = DB()
    local height = UIParent:GetHeight() or 768
    local scale = height / (VIEW * math.max(z, 3)) / UNITS_PER_YARD
    scale = math.min(2, math.max(0.25, scale)) * (db.size or 1)
    -- offsets are in the frame's own scale, so the body stays covered at any distance
    return scale, (-BODY_BELOW + (db.height or 0) / 100 * 2) * UNITS_PER_YARD
end

-- Each slot's picture at `ratio` times its normal size, as if the frame around it had been scaled.
local function Resize(ratio, rootY)
    for _, d in ipairs(drawn) do
        local side = CANVAS * (d.def.size or 1) * ratio
        d.t:SetSize(side, side * Tall(d.def))
        d.t:SetPoint("CENTER", d.owner, "CENTER", (d.def.x or 0) * ratio, rootY * (ratio - 1) + (d.def.y or 0) * ratio * (d.def.aura and Look() or 1))
    end
end

-- EXPERIMENT, off unless `/sb fx autoround on`: guessing how steeply the camera looks down, which the
-- game does not tell. Your own nameplate hangs a fixed height above the point the camera turns
-- around; seen level it stands that far above the middle of the screen, seen from straight above
-- it lies on the middle. Its distance from the middle, times the camera distance, is therefore
-- largest with a level camera, and the share of that largest value seen now is the cosine of the
-- angle. Outside fights only, once a second; the largest value is learned as you play, so look
-- level once. Everything it sees is kept for `/sb dump` (and in fx.pitch), to judge the idea.
local function Pitch()
    if not root or not DB().autoround or InCombatLockdown() then return end
    local p = M.pitch or { seen = 0, most = 0 }
    M.pitch = p
    local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit and select(2, pcall(C_NamePlate.GetNamePlateForUnit, "player"))
    local z = Zoom()
    if type(plate) ~= "table" or not z then
        p.note = "no nameplate of your own on screen (the personal resource display is off)"
        p.tall = nil
        return
    end
    local ok, _, y = pcall(plate.GetCenter, plate)
    local okS, scale = pcall(plate.GetEffectiveScale, plate)
    y, scale = ok and ns.Plain(y), okS and ns.Plain(scale)
    if type(y) ~= "number" or type(scale) ~= "number" then
        p.note = "the nameplate's place cannot be read"
        p.tall = nil
        return
    end
    local ui = UIParent:GetEffectiveScale()
    local n = (y * scale / ui - UIParent:GetHeight() / 2) / UIParent:GetHeight() * z
    p.seen, p.n, p.zoom = p.seen + 1, n, z
    p.low = math.min(p.low or n, n)
    if n > p.most then p.most = n end
    local tall
    if p.most > 0.05 then
        local cos = math.min(1, math.max(0, n / p.most))
        tall = math.min(2.6, math.max(1, 2.6 * math.sqrt(1 - cos * cos)))
    end
    p.note = ("height above the middle x distance = %.3f now, %.3f to %.3f seen, camera distance %.1f, rings %s"):format(
        n, p.low, p.most, z, tall and ("%.2f"):format(tall) or "not yet")
    ns:Diag("fx.pitch", p.note)
    if tall and not p.refused and math.abs(tall - (p.tall or 0)) > 0.08 then
        p.tall = tall
        local okR, err = pcall(Resize, 1, 0)
        if okR and M.Fit then M.Fit() end
        if not okR then
            p.refused = true
            p.tall = nil
            ns:Diag("fx.pitch.resize", "refused: " .. tostring(err))
        end
    end
end

-- During a fight the frame around the engine's slots may not be scaled, so
-- the camera is followed by resizing the pictures themselves, which are our
-- own textures. Should the client refuse that too, it is not tried again
-- until the next reload and the size stays as it was when the fight began.
local function FitFight()
    if fight.refused or not root or not DB().zoom then return end
    local z = Zoom()
    if not z or math.abs(z - (zoomSeen or 0)) <= 0.15 then return end
    zoomSeen = z
    local scale, y = Wanted(z)
    local ratio = scale / root:GetScale()
    local ok, err = pcall(Resize, ratio, y)
    if ok then
        fight.ratio = ratio
        if wrath then pcall(wrath.SetScale, wrath, scale) end       -- a plain frame of ours
    else
        fight.refused = true
        ns:Diag("fx.fightzoom", "refused: " .. tostring(err))
    end
end

local function Fit()
    if not root or InCombatLockdown() then return end
    local db = DB()
    local z = db.zoom and Zoom() or 12
    zoomSeen = z
    local scale, y = Wanted(z)
    if fight.ratio ~= 1 then
        fight.ratio = 1
        pcall(Resize, 1, y)
    end
    for _, f in ipairs({ root, show, wrath }) do
        f:SetScale(scale)
        f:ClearAllPoints()
        -- From straight above you stand on the middle of the screen. `top` (screen units) is there
        -- should that ever be off; 78 was tried on a misread screenshot and overshot (29 Dec).
        if not db.topReset then db.topReset = true; db.top = nil end
        local look = math.min(1, Look())
        f:SetPoint("CENTER", UIParent, "CENTER", 0, y * look + (db.top or TOP) / scale * (1 - look))
    end
end

M.Fit = Fit

local function Is(f, ...)
    if not f then return false end
    local ok, v = pcall(f, ...)
    return ok and ns.Plain(v) == true
end

-- Not on a mount, dead, on a flight path, in a vehicle or in first person.
local function Away()
    local z = Zoom()
    return Is(IsMounted) or Is(UnitIsDeadOrGhost, "player") or Is(UnitOnTaxi, "player")
        or Is(UnitInVehicle, "player") or (z ~= nil and z < 1.5)
end

local function Paint()
    if not root then return end
    local db = DB()
    local a = 0
    if db.enabled and not previewing and not Away() then
        a = fighting and 1 or db.when == "fight" and 0 or QUIET
    end
    a = a * (db.strength or 1)
    if a ~= root.alpha then
        root.alpha = a
        root:SetAlpha(a)
    end
end

-------------------------------------------------------------------------------
-- Preview: our own frame, no buff needed, works in a fight too
-------------------------------------------------------------------------------
local turn = 0
local turnOut
local function Play(def)
    if not show.looks[def.key] then
        local f = CreateFrame("Frame", nil, show)
        f:SetAllPoints(show)
        f.groups = Draw(f, def)
        show.looks[def.key] = f
    end
    for key, f in pairs(show.looks) do f:SetShown(key == def.key) end
    local groups = show.looks[def.key].groups
    for _, g in ipairs(groups) do
        g[1]:Stop()
        if not g.out and not g.back then g[1]:Play() end
    end
    -- the way out is shown too, five seconds in (a real proc fades when its buff runs out)
    turnOut = (turnOut or 0) + 1
    local mine = turnOut
    if def.forming and C_Timer and C_Timer.After then
        C_Timer.After(5, function()
            if mine ~= turnOut or not show.looks[def.key]:IsShown() then return end
            for _, g in ipairs(groups) do if g.out then g[1]:Play() end end
        end)
    end
    show.label:SetText(def.label)
end

local function StopPreview()
    turn = turn + 1
    previewing = false
    show:Hide()
    for _, f in pairs(show.looks) do
        for _, g in ipairs(f.groups) do g[1]:Stop() end
        f:Hide()
    end
    Paint()
end

-- `key`: only that one. Asking again while it plays ends it.
function M.Preview(key)
    if not root then return end
    if previewing then return StopPreview() end
    local list = {}
    for _, def in ipairs(M.LIST) do if not key or def.key == key then list[#list + 1] = def end end
    if #list == 0 then return end
    turn = turn + 1
    local mine = turn
    previewing = true
    Fit()
    Paint()
    show:SetAlpha(DB().strength or 1)
    show:Show()
    local function Step(i)
        if mine ~= turn then return end
        if not list[i] then return StopPreview() end
        Play(list[i])
        C_Timer.After(key and 12 or 5, function() Step(i + 1) end)
    end
    Step(1)
end

-------------------------------------------------------------------------------
-- Spirit double (a trial, `/sb fx test double`): the player's own model,
-- larger, pale and see-through, rising behind the character for a moment.
-- Our own frame, not tied to any buff yet. Every model call is tried on its
-- own, and `/sb dump` says which of them this client took.
-------------------------------------------------------------------------------
local DOUBLE_SIZE, DOUBLE_TIME = 1.8, 3.2
local double

local function Try(m, method, ...)
    local fn = m[method]
    local ok = type(fn) == "function" and pcall(fn, m, ...) or false
    double.took[#double.took + 1] = method .. (ok and "" or " REFUSED")
    return ok
end

local function Dress()
    local m = double
    m.took = {}
    Try(m, "SetUnit", "player")
    Try(m, "SetFacing", math.pi)                 -- seen from behind, like the character
    Try(m, "SetDesaturation", 0.7)
    Try(m, "SetModelAlpha", 0)
    if CreateVector3D and CreateColor then
        Try(m, "SetLight", true, { omnidirectional = false, point = CreateVector3D(0, 0, -1),
            ambientIntensity = 1.0, ambientColor = CreateColor(0.75, 0.9, 1.0),
            diffuseIntensity = 1.0, diffuseColor = CreateColor(1.0, 0.86, 0.5) })
    end
    ns:Diag("fx.double", table.concat(m.took, ", "))
end

function M.Double()
    if not root then return end
    if not double then
        local ok, m = pcall(CreateFrame, "PlayerModel", "ShockblessedSpiritDouble", UIParent)
        if not ok or not m then
            ns:Diag("fx.double", "this client has no model frame for addons")
            ns:Print("spirit double: this client will not give an addon a model frame")
            return
        end
        double = m
        m:SetFrameStrata("BACKGROUND")
        m:EnableMouse(false)
        m:Hide()
        m:SetScript("OnUpdate", function(self, dt)
            self.t = (self.t or 0) + dt
            local t = self.t / DOUBLE_TIME
            if t >= 1 then return self:Hide() end
            -- quick in, slow out
            local a = (t < 0.15 and t / 0.15 or 1 - (t - 0.15) / 0.85) * 0.55 * (DB().strength or 1)
            pcall(self.SetModelAlpha, self, a)
            pcall(self.SetAlpha, self, a)
        end)
    end
    Fit()
    -- the body is 155 units of the effects frame; feet 80 below its centre
    local k = root:GetScale()
    local _, cy = root:GetCenter()
    local body = 155 * k
    local side = body * DOUBLE_SIZE * 1.15
    double:SetSize(side, side)
    double:ClearAllPoints()
    double:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", UIParent:GetWidth() / 2, ((cy or 0) - 80) * k - side * 0.06)
    double.t = 0
    double:SetAlpha(0)
    double:Show()
    Dress()
end

-------------------------------------------------------------------------------
-- Holy Wrath. A cast, not a buff, so no engine slot: two sheets played once on
-- our own plain frame (nothing protected, so a fight is no obstacle). The
-- charge plays while the spell is being cast, the release when it goes off.
-- Known from the player's cast events while their spell id is readable, and
-- for the release also from the spell's cooldown starting (the ready
-- square's signal), whichever comes first.
-------------------------------------------------------------------------------
M.WRATH = { key = "holywrath", label = "Holy Wrath" }
local WRATH = {
    charge = { key = "wrath_charge", add = true, rows = 4, seconds = 2.0, size = 2.8, y = -47, screen = 1.15, halves = true },
    release = { key = "wrath_release", add = true, rows = 4, seconds = 2.0, size = 3.3, y = -43, screen = 1.6, halves = true },
}
local wrathID, wrathCooling, wrathLast
local wrathSeen = { start = 0, event = 0, cooldown = 0, secret = 0 }

-- one flipbook played once on texture `t`; `wait`: seconds it stays unseen first
local function Book(t, rows, cols, seconds, wait)
    t:SetAlpha(0)
    local g = t:CreateAnimationGroup()
    local order = 1
    if wait then
        local hold = g:CreateAnimation("Alpha")
        hold:SetFromAlpha(0)
        hold:SetToAlpha(0)
        hold:SetDuration(wait)
        hold:SetOrder(1)
        order = 2
    end
    local on = g:CreateAnimation("Alpha")
    on:SetFromAlpha(1)
    on:SetToAlpha(1)
    on:SetDuration(0.001)
    on:SetOrder(order)
    local flip = g:CreateAnimation("FlipBook")
    flip:SetOrder(order + 1)
    flip:SetDuration(seconds)
    flip:SetFlipBookRows(rows)
    flip:SetFlipBookColumns(cols)
    flip:SetFlipBookFrames(rows * cols)
    flip:SetFlipBookFrameWidth(0)
    flip:SetFlipBookFrameHeight(0)
    return g
end

-- `halves`: drawn as large as the screen, so its 32 frames are 1024 px each, in two sheets of
-- 4 x 4 (sb_fxw_<key>_a / _b.blp, 4096 px) played one after the other. `/sb fx sharp off` goes
-- back to the one small sheet.
local function Shot(part)
    if part.halves and DB().sharp ~= false then
        local a, b = Sheet(wrath, part, 1), Sheet(wrath, part, 1)
        a:SetTexture(MEDIA .. "sb_fxw_" .. part.key .. "_a")
        b:SetTexture(MEDIA .. "sb_fxw_" .. part.key .. "_b")
        local ga = Book(a, 4, 4, part.seconds / 2)
        local gb = Book(b, 4, 4, part.seconds / 2, part.seconds / 2)
        part.texes = { a, b }
        part.group = {
            Stop = function() ga:Stop(); gb:Stop() end,
            Play = function() ga:Play(); gb:Play() end,
        }
        return
    end
    local t = Sheet(wrath, part, 1)
    part.group = Book(t, part.rows, COLS, part.seconds)
    part.texes = { t }
end

-- Holy Wrath fills the screen whatever the camera does (Petar, 29 Dec): `screen` is the
-- picture's side as a share of the screen's height. Not an aura button, so allowed in a fight.
local function Fill(part)
    if not (part.screen and part.texes) then return end
    local s = wrath:GetEffectiveScale()
    if not (s and s > 0) then return end
    local side = UIParent:GetHeight() * UIParent:GetEffectiveScale() / s * part.screen * (DB().wrathSize or 1)
    for _, t in ipairs(part.texes) do pcall(t.SetSize, t, side, side) end
end

-- `which`: "charge", "release" or nil to stop both. `test`: also when switched off.
local function Wrath(which, test)
    if not wrath then return end
    for name, part in pairs(WRATH) do
        if part.group and (name ~= which) then part.group:Stop() end
    end
    if not which then return end
    local db = DB()
    if not test and (not db.enabled or db.hide.holywrath or Away()) then return end
    wrath:SetAlpha(db.strength or 1)
    Fill(WRATH[which])
    WRATH[which].group:Stop()
    WRATH[which].group:Play()
end

local function WrathReleased(how)
    local now = GetTime()
    if wrathLast and now - wrathLast < 1.5 then return end      -- the event and the cooldown both tell
    wrathLast = now
    wrathSeen[how] = wrathSeen[how] + 1
    Wrath("release")
end

-- Consecration: a burst of holy fire around your feet when the spell goes off (Petar's clip,
-- 29 Dec). Only the burst: the picture follows you, the real Consecration stays on the ground.
-- Matched by name, so every rank counts.
local CONSECRATION = { key = "consecration", label = "Consecration", add = true, rows = 4, seconds = 2.0, size = 2.0, y = -80 }
local consSeen = 0
local function Consecrate(test)
    local g = CONSECRATION.group
    if not g or not wrath then return end
    local db = DB()
    if not test and (not db.enabled or db.hide.consecration or Away()) then return end
    wrath:SetAlpha(db.strength or 1)
    g:Stop()
    g:Play()
end
function M.PreviewConsecration() if wrath then M.Fit(); Consecrate(true) end end

local function WrathEvent(event, _, _, spellID)
    spellID = ns.Plain(spellID)
    if spellID == nil then
        wrathSeen.secret = wrathSeen.secret + 1
        return
    end
    if event == "UNIT_SPELLCAST_SUCCEEDED" and C_Spell and C_Spell.GetSpellName then
        local ok, name = pcall(C_Spell.GetSpellName, spellID)
        if ok and ns.Plain(name) == CONSECRATION.label then
            consSeen = consSeen + 1
            Consecrate()
        end
    end
    if not wrathID or spellID ~= wrathID then return end
    if event == "UNIT_SPELLCAST_START" then
        wrathSeen.start = wrathSeen.start + 1
        Wrath("charge")
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        WrathReleased("event")
    else
        local g = WRATH.charge.group                           -- interrupted, moved, failed; also sent after a cast that went off
        if g then g:Stop() end
    end
end

local function WrathCooldown()
    if not wrathID or not wrath then return end
    local ok, info = pcall(C_Spell.GetSpellCooldown, wrathID)
    if not ok or type(info) ~= "table" then return end
    local active, gcd = ns.Plain(info.isActive), ns.Plain(info.isOnGCD)
    local cooling = wrathCooling
    if active == false then
        cooling = false
    elseif active == true then
        if gcd == false then cooling = true end
    else                                                        -- a client without the flag
        local d = ns.Plain(info.duration)
        if type(d) == "number" then cooling = d > 1.6 end
    end
    if cooling and wrathCooling == false then WrathReleased("cooldown") end
    wrathCooling = cooling
end

local function WrathLearn()
    local info = ns.Dashboard.KnownSpell(M.WRATH.label)
    local id = info and info.spellID or nil
    if id ~= wrathID then wrathID, wrathCooling = id, nil end
    WrathCooldown()
end

local function BuildWrath()
    wrath = CreateFrame("Frame", "ShockblessedEffectsCast", UIParent)
    wrath:SetSize(CANVAS, CANVAS)
    wrath:SetFrameStrata("BACKGROUND")
    wrath:EnableMouse(false)
    Shot(WRATH.charge)
    Shot(WRATH.release)
    Shot(CONSECRATION)
    local ears = CreateFrame("Frame")
    M.casts = ears
    ears:SetScript("OnEvent", function(_, event, ...)
        local ok, err = pcall(WrathEvent, event, ...)
        if not ok then ns:Diag("fx.wrath", tostring(err)) end
    end)
    for _, event in ipairs({ "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_STOP",
        "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED" }) do
        if not pcall(ears.RegisterUnitEvent, ears, event, "player") then ns:Diag("fx.wrath", "no event " .. event) end
    end
end

-- the charge, then the release, without casting
function M.PreviewWrath()
    if not wrath then return end
    Fit()
    Wrath("charge", true)
    C_Timer.After(WRATH.charge.seconds, function() Wrath("release", true) end)
end

-------------------------------------------------------------------------------
-- Module
-------------------------------------------------------------------------------
local function Build()
    BuildWrath()
    root = CreateFrame("Frame", "ShockblessedEffects", UIParent)
    show = CreateFrame("Frame", "ShockblessedEffectsPreview", UIParent)
    for _, f in ipairs({ root, show }) do
        f:SetSize(CANVAS, CANVAS)
        f:SetFrameStrata("BACKGROUND")
        f:EnableMouse(false)
    end
    show.looks = {}
    show.label = show:CreateFontString(nil, "OVERLAY")
    show.label:SetFont(STANDARD_TEXT_FONT, 14, "OUTLINE")
    show.label:SetPoint("TOP", show, "BOTTOM", 0, 14)
    show.label:SetTextColor(1, 0.93, 0.72)
    show:Hide()
    fighting = InCombatLockdown() and true or false
    -- once: the effects became solid pictures, and the old 80% default made them see-through
    if not DB().solid then
        DB().solid = true
        if (DB().strength or 0.8) <= 0.8 then DB().strength = 1 end
    end
    -- mounts, death and the camera, looked at five times a second
    local since, learnIn = 0, 0
    root:SetScript("OnUpdate", function(_, dt)
        since = since + dt
        if since < 0.2 then return end
        since = 0
        if not DB().enabled and not previewing then return end
        learnIn = learnIn - 1
        if learnIn <= 0 then
            learnIn = 5                                             -- once a second
            pcall(LearnIDs)
            pcall(Lanes)
            pcall(Pitch)
        end
        if DB().zoom and not InCombatLockdown() then
            local z = Zoom()
            if z and math.abs(z - (zoomSeen or 0)) > 0.15 then Fit() end
        elseif DB().zoom then
            FitFight()
        end
        Paint()
    end)
    Fit()
    Paint()
end

local function Again()
    if root then
        Fit()
        WrathLearn()
        RefreshSlots()
        Paint()
    end
end

M.events = {
    PLAYER_LOGIN = Build,
    PLAYER_ENTERING_WORLD = Again,
    SPELLS_CHANGED = function() WrathLearn(); RefreshSlots() end,
    SPELL_UPDATE_COOLDOWN = WrathCooldown,
    UI_SCALE_CHANGED = Fit,
    DISPLAY_SIZE_CHANGED = Fit,
    PLAYER_REGEN_DISABLED = function() fighting = true; Paint() end,
    PLAYER_REGEN_ENABLED = function() fighting = false; Fit(); Paint() end,
}

M.onOptionChanged = function(path)
    if path:find("^effects%.") and root then
        if previewing then show:SetAlpha(DB().strength or 1) end
        Again()
    end
end

M.slash = {
    fx = {
        desc = "seal and proc effects: on, off, sharp on|off, round 1-2.6, top <number>, autoround on|off (experiment), test, test <name> (command, wisdom, retribution, hexcalibur ...), test holywrath, test consecration, or test double",
        run = function(args)
            local a, b = (args or ""):lower():match("^%s*(%S*)%s*(%S*)")
            if a == "sharp" then
                local v = ns:ParseToggle(b)
                if v == nil then v = DB().sharp == false end
                DB().sharp = v
                return ns:Print("sharp effect pictures " .. (v and "on" or "off") .. ": type /reload outside a fight to see it")
            end
            if a == "round" then
                local v = tonumber(b)
                if not v then return ns:Print("aura rings are drawn " .. (DB().round or 1) .. " (1 = as painted for a low camera, up to 2.6 = a full circle from above): /sb fx round 1.6") end
                DB().round = math.min(2.6, math.max(1, v))
                RefreshSlots()
                if M.Fit then M.Fit() end
                return ns:Print("aura rings now " .. DB().round .. (InCombatLockdown() and ", from the end of this fight" or ""))
            end
            if a == "autoround" then
                local v = ns:ParseToggle(b)
                if v == nil then v = not DB().autoround end
                DB().autoround = v
                M.pitch = nil
                if not InCombatLockdown() then pcall(Resize, 1, 0) end
                return ns:Print("experiment: aura rings follow the camera angle " .. (v and "on (look level once, then down; /sb dump shows what it reads)" or "off"))
            end
            if a == "top" then
                local v = tonumber(b)
                if not v then return ns:Print("looking straight down, you stand " .. (DB().top or TOP) .. " above the middle of the screen: /sb fx top 90 (larger = effects higher)") end
                DB().top = math.min(400, math.max(-400, v))
                if M.Fit then M.Fit() end
                return ns:Print("effects seen from above now " .. DB().top .. " above the middle" .. (InCombatLockdown() and ", from the end of this fight" or ""))
            end
            if a == "wrath" and tonumber(b) then
                DB().wrathSize = math.min(3, math.max(0.2, tonumber(b)))
                ns:Print("Holy Wrath size x" .. DB().wrathSize .. " (1 = about the height of the screen)")
                return M.PreviewWrath()
            end
            if a == "test" and b == "double" then return M.Double() end
            if a == "test" and (b == "holywrath" or b == "wrath") then return M.PreviewWrath() end
            if a == "test" and (b == "consecration" or b == "consecrate") then return M.PreviewConsecration() end
            if a == "test" then return M.Preview(b ~= "" and b or nil) end
            local v = ns:ParseToggle(args)
            if v == nil then v = not DB().enabled end
            ns:SetOption("effects.enabled", v)
            ns:Print("seal and proc effects " .. (v and "on" or "off"))
        end,
    },
}

M.dump = function()
    local names = {}
    for key, s in pairs(slots) do names[#names + 1] = key .. "=" .. (s.container and s.mark or "FAILED") end
    table.sort(names)
    return {
        ("enabled=%s when=%s strength=%s zoom=%s scale=%.2f alpha=%s"):format(tostring(DB().enabled), tostring(DB().when),
            tostring(DB().strength), tostring(Zoom()), root and root:GetScale() or 0, tostring(root and root.alpha)),
        #names > 0 and table.concat(names, " ") or "no slots yet",
        ("holy wrath: id=%s casts seen=%d released by event=%d by cooldown=%d hidden events=%d"):format(tostring(wrathID),
            wrathSeen.start, wrathSeen.event, wrathSeen.cooldown, wrathSeen.secret),
        ("consecration: bursts shown=%d"):format(consSeen),
        ("zoom in a fight: pictures at %.2f of their size%s"):format(fight.ratio, fight.refused and ", REFUSED by the game" or ""),
        ("aura rings: %d up"):format(M.lanes or 0),
        "camera angle experiment: " .. (DB().autoround and (M.pitch and ((M.pitch.note or "nothing read yet") .. (M.pitch.refused and ", RESIZE REFUSED" or "")) or "on, nothing read yet") or "off"),
        "pictures: " .. (DB().sharp ~= false and "sharp (512 px frames, compressed)" or "plain (256 px frames)"),
        "spirit double: " .. (double and table.concat(double.took or {}, ", ") or "not tried yet"),
    }
end

ns:RegisterModule("Effects", M)
