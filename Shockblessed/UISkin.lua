-- UISkin.lua: Kaladin's painted look on top of EllesmereUI.
-- EllesmereUI's own files are never touched. Five things happen here:
--   1. the painted bar fills and borders are offered through LibSharedMedia,
--      so they show up in EllesmereUI's own menus;
--   2. "/sb skin on" picks them in EllesmereUI's settings (through the same
--      code its Appearance page uses) and remembers the old values, which
--      "/sb skin off" writes back;
--   3. ornaments EllesmereUI has no setting for are plain textures of ours:
--      button frames, the plate and wings of the main bar, the minimap ring
--      and the micro menu pictures. The buttons round the map sit on that
--      ring as round studs. They never take clicks or keys;
--   4. the character, bag, talent and spellbook windows get the painted
--      surface, edge, crest and slot frames, and the spellbook the painted icons;
--   5. rings and level badges on the player, target and focus portraits, a
--      padlock on casts that cannot be interrupted, painted scenes and frames
--      in the talent trees, and pictures for empty slots, tabs, bag categories
--      and coins.
local _, ns = ...
local K = {}
ns.UISkin = K

local MEDIA = (ns.Theme and ns.Theme.MEDIA or "Interface\\AddOns\\Shockblessed\\Media\\") .. "sb_ui_"
K.BARS = { ["Shockblessed Steel"] = "bar_fill", ["Shockblessed Storm"] = "bar_fill_energy",
    ["Shockblessed Panel"] = "panel_steel", ["Shockblessed Sky"] = "chat_bright" }
K.BORDERS = { ["Shockblessed Thin"] = "edge_thin", ["Shockblessed Ornate"] = "edge_heavy" }

-------------------------------------------------------------------------------
-- 1. Shared media
-------------------------------------------------------------------------------
local function RegisterMedia()
    local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
    if not LSM then return false end
    for name, file in pairs(K.BARS) do LSM:Register("statusbar", name, MEDIA .. file) end
    for name, file in pairs(K.BORDERS) do LSM:Register("border", name, MEDIA .. file) end
    K.media = true
    return true
end
RegisterMedia()      -- as early as possible: EllesmereUI draws its frames at login

local function DB()
    ns.cdb.uiSkin = ns.cdb.uiSkin or {}
    return ns.cdb.uiSkin
end
function K.IsOn() return ns.cdb ~= nil and DB().on == true end

local function Guard(key, fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok then ns:Diag("skin." .. key, "error: " .. tostring(err)) end
    return ok, err
end

-------------------------------------------------------------------------------
-- 2. EllesmereUI's settings
-------------------------------------------------------------------------------
-- { tab, control, value, { module = true } }. Nameplates (Plater does those),
-- small aura icons and thin power bars are left alone on purpose.
local PLAN = {
    { "bars", "texture", "sm:Shockblessed Steel", { unitframes = true, raidframes = true, resourcebars = true,
        damagemeters = true, lootrolls = true, timerbars = true, threatmeter = true } },
    { "bars", "borderStyle", "sm:Shockblessed Thin", { unitframes = true, raidframes = true } },
    { "windows", "borderStyle", "sm:Shockblessed Thin", { tooltips = true, popups = true, chat = true, questtracker = true } },
}
local NIL = "\1nil"      -- saved in place of "this setting was not set"

local function Copy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = Copy(x) end
    return t
end

local function InstKey(def, inst)
    local parts = { def.tab, def.id, inst.kind or "", inst.unit or "", inst.party and "party" or "" }
    for _, p in ipairs(inst.path or {}) do parts[#parts + 1] = tostring(p) end
    return table.concat(parts, "/")
end

local function Looks()
    local E = _G.EllesmereUI
    if type(E) ~= "table" or not E.EnsureOptionsLoaded or not E.EnsureOptionsLoaded() then return nil end
    return E._Looks
end

local function Profile()
    local E = _G.EllesmereUI
    local ok, name = pcall(E.GetActiveProfileName)
    return ok and type(name) == "string" and name or "?"
end

local function Saved()
    local db, name = DB(), Profile()
    db.saved = db.saved or {}
    db.saved[name] = db.saved[name] or {}
    return db.saved[name]
end

-- calls fn(def, control, inst, value, ctl) for everything in the plan
local function Each(L, fn)
    for _, row in ipairs(PLAN) do
        local tab, ctl, value, want = row[1], row[2], row[3], row[4]
        for _, def in ipairs(L.Adapters(tab)) do
            local c = want[def.id] and def.controls and def.controls[ctl]
            if c and c.keys and L.Available(def) then
                for _, inst in ipairs(L.Instances(def, c)) do
                    if inst.kind ~= "power" then fn(def, c, inst, value, ctl) end
                end
            end
        end
    end
end

-- keep the first value ever seen, so pressing "on" twice loses nothing
local function Remember(store, key, t, k)
    store[key] = store[key] or {}
    if store[key][k] ~= nil then return end
    local v = rawget(t, k)
    if v == nil then v = NIL end
    store[key][k] = Copy(v)
end
local function PutBack(entry, t)
    for k, v in pairs(entry) do
        if v == NIL then t[k] = nil else t[k] = Copy(v) end
    end
end

local CHAT = { bgTexture = "sm:Shockblessed Sky", bgR = 0.36, bgG = 0.38, bgB = 0.44, bgAlpha = 0.85 }
local function ChatTable()
    local d = _G._ECHAT_DB
    return d and d.profile and d.profile.chat
end
local function ApplyChat()
    local E = _G.EllesmereUI
    local m = E and E._ModuleNS and E._ModuleNS.EllesmereUIChat
    if m and m.ECHAT and m.ECHAT.ApplyBackground then m.ECHAT.ApplyBackground() end
end
local function MapTable()
    local d = _G._EMM_DB
    return d and d.profile and d.profile.minimap
end

function K.ApplySettings()
    local L = Looks()
    if not L then return nil, "EllesmereUI's options did not load" end
    local store, cap = Saved(), L.BuildCaptured()
    local wrote, skipped = 0, 0
    Each(L, function(def, c, inst, value, ctl)
        Guard("set." .. def.id .. "." .. ctl, function()
            if L.Gate(def, c, ctl, inst, value, cap) then skipped = skipped + 1; return end
            if c.get and c.get(inst) == value then return end
            local key = InstKey(def, inst)
            c.keys(inst, value, function(k, t) if k ~= nil then Remember(store, key, t or inst.tbl, k) end end)
            c.set(inst, value)
            L.MarkDirty(def)
            wrote = wrote + 1
        end)
    end)
    Guard("chat", function()
        local t = ChatTable()
        if not t then return end
        for k, v in pairs(CHAT) do Remember(store, "chat", t, k); t[k] = v end
        ApplyChat()
        wrote = wrote + 1
    end)
    Guard("map", function()
        local t = MapTable()
        if not t then return end
        Remember(store, "map", t, "shape")
        if t.shape ~= "circle" and t.shape ~= "textured_circle" then t.shape = "circle" end
        if _G._EMM_ApplyMinimap then _G._EMM_ApplyMinimap() end
        wrote = wrote + 1
    end)
    Guard("portraits", function() wrote = wrote + K.PortraitSettings(store, true) end)
    Guard("flush", L.Flush)
    ns:Diag("skin.settings", ("on: %d written, %d left alone"):format(wrote, skipped))
    return wrote
end

function K.RestoreSettings()
    local db, name = DB(), Profile()
    local store = db.saved and db.saved[name]
    if not store then return 0 end
    local L = Looks()
    if not L then return nil, "EllesmereUI's options did not load" end
    local back = 0
    Each(L, function(def, c, inst, value, ctl)
        Guard("back." .. def.id, function()
            local entry = store[InstKey(def, inst)]
            if not entry then return end
            c.keys(inst, value, function(k, t)
                t = t or inst.tbl
                local v = entry[k]
                if v == nil then return end
                if v == NIL then t[k] = nil else t[k] = Copy(v) end
            end)
            L.MarkDirty(def)
            back = back + 1
        end)
    end)
    Guard("chat", function()
        local t = ChatTable()
        if t and store.chat then PutBack(store.chat, t); ApplyChat(); back = back + 1 end
    end)
    Guard("map", function()
        local t = MapTable()
        if t and store.map then PutBack(store.map, t); if _G._EMM_ApplyMinimap then _G._EMM_ApplyMinimap() end; back = back + 1 end
    end)
    Guard("portraits", function() back = back + K.PortraitSettings(store, false) end)
    Guard("flush", L.Flush)
    db.saved[name] = nil
    ns:Diag("skin.settings", ("off: %d put back"):format(back))
    return back
end

-------------------------------------------------------------------------------
-- 3. Ornaments
-------------------------------------------------------------------------------
local stats = { buttons = 0, micro = 0 }
local art = {}           -- every texture we made, to hide them all at once
local function Tex(parent, file, layer, sub)
    local t = parent:CreateTexture(nil, layer, nil, sub)
    t:SetTexture(MEDIA .. file)
    art[#art + 1] = t
    return t
end

-- button frames: the window of the picture sits on the icon's edge, the rest
-- hangs a few pixels over the gap between two buttons
local framed = setmetatable({}, { __mode = "k" })
local function FrameButton(b, slot)
    if not b or framed[b] then return end
    if b.IsForbidden and b:IsForbidden() then return end
    local w, h = ns.Plain(b:GetWidth()), ns.Plain(b:GetHeight())
    if not w or not h or w < 8 then return end
    local t = Tex(b, "button_frame", "OVERLAY", 6)
    t:SetPoint("TOPLEFT", b, "TOPLEFT", -w * 0.075, h * 0.075)
    t:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", w * 0.075, -h * 0.075)
    if slot then Tex(b, "button_empty", "BACKGROUND", -8):SetAllPoints(b) end
    framed[b] = true
    stats.buttons = stats.buttons + 1
end
local function Buttons()
    for i = 1, 180 do FrameButton(rawget(_G, "EABButton" .. i), true) end
    for i = 1, 10 do
        FrameButton(rawget(_G, "StanceButton" .. i))
        FrameButton(rawget(_G, "PetActionButton" .. i))
    end
end

-- the plate behind the main bar (ends keep their shape, the middle stretches)
-- and a wing at each end
local CAP = 0.23         -- share of the picture that is one end
local plate
local function LayoutPlate()
    local bar = plate and plate.bar
    if not bar then return end
    local w, h = ns.Plain(bar:GetWidth()), ns.Plain(bar:GetHeight())
    if not w or not h then return end
    local on = K.IsOn() and w > h * 4      -- one flat row only
    for _, t in ipairs(plate.all) do t:SetShown(on) end
    if not on then return end
    local pad = h * 0.22
    local full = h + pad * 2
    local cap = full * 2.1
    local out = cap * 0.42                 -- how far the ends reach past the buttons
    plate.l:SetSize(cap, full); plate.r:SetSize(cap, full)
    plate.l:ClearAllPoints(); plate.l:SetPoint("LEFT", bar, "LEFT", -out, 0)
    plate.r:ClearAllPoints(); plate.r:SetPoint("RIGHT", bar, "RIGHT", out, 0)
    local wing = full * 2
    plate.wl:SetSize(wing, wing); plate.wr:SetSize(wing, wing)
    plate.wl:ClearAllPoints(); plate.wl:SetPoint("BOTTOMRIGHT", bar, "BOTTOMLEFT", -pad + wing * 0.18, -pad)
    plate.wr:ClearAllPoints(); plate.wr:SetPoint("BOTTOMLEFT", bar, "BOTTOMRIGHT", pad - wing * 0.18, -pad)
end
local function Plate()
    local bar = rawget(_G, "EABBar_MainBar")
    if not bar then return end
    if not plate then
        plate = { bar = bar }
        plate.wl = Tex(bar, "bar_wing", "BACKGROUND", -8)
        plate.wr = Tex(bar, "bar_wing", "BACKGROUND", -8)
        plate.wr:SetTexCoord(1, 0, 0, 1)
        plate.l = Tex(bar, "bar_plate", "BACKGROUND", -7); plate.l:SetTexCoord(0, CAP, 0, 1)
        plate.r = Tex(bar, "bar_plate", "BACKGROUND", -7); plate.r:SetTexCoord(1 - CAP, 1, 0, 1)
        plate.m = Tex(bar, "bar_plate", "BACKGROUND", -7); plate.m:SetTexCoord(CAP, 1 - CAP, 0, 1)
        plate.m:SetPoint("TOPLEFT", plate.l, "TOPRIGHT")
        plate.m:SetPoint("BOTTOMRIGHT", plate.r, "BOTTOMLEFT")
        plate.all = { plate.wl, plate.wr, plate.l, plate.r, plate.m }
    end
    LayoutPlate()
end

-- the ring round the map: its opening is 0.72 of the picture
local ring
local function Round()
    return type(GetMinimapShape) == "function" and GetMinimapShape() == "ROUND"
end
local function Ring()
    local map = _G.Minimap
    if not map then return end
    if not ring then
        ring = CreateFrame("Frame", "ShockblessedMapRing", map)
        ring:EnableMouse(false)
        ring:SetPoint("CENTER", map, "CENTER")
        ring.tex = Tex(ring, "minimap_ring", "ARTWORK", 0)
        ring.tex:SetAllPoints(ring)
    end
    local w = ns.Plain(map:GetWidth())
    if not w then return end
    ring:SetFrameLevel(map:GetFrameLevel() + 1)
    ring:SetSize(w * 0.985 / 0.72, w * 0.985 / 0.72)
    ring:SetShown(K.IsOn() and Round())
end

-- The buttons round the map. EllesmereUI lays them out as black squares that
-- lie half over the map and half over our ring. Here each one becomes a round
-- stud on the metal of the ring: painted rim, dark disc, icon cut round.
-- Its squares are only made see-through, so its own layout keeps working, and
-- ours follows every time it runs.
local STUD = (ns.Theme and ns.Theme.MEDIA or "Interface\\AddOns\\Shockblessed\\Media\\") .. "sb_socket"
local DISC = "Interface\\CharacterFrame\\TempPortraitAlphaMask"
local METAL = 0.985 / 0.72 * 206 / 512       -- middle of the ring's metal, as a share of the map's width
local LEFT_FROM, LEFT_TO = 207, 99           -- degrees: from above the queue eye round to the clock
local RIGHT_FROM = 57                        -- calendar, tracking, mail: right of the clock, going down
local STEP, STEP_MIN = 30, 22
local INDICATOR = { _gameTime = true, _tracking = true, _mail = true, _crafting = true }
local studs, studCount = setmetatable({}, { __mode = "k" }), 0
local placing, dirty = false, false
local MapButtons

local function Dirty()
    if placing or dirty then return end
    dirty = true
    C_Timer.After(0, function() dirty = false; Guard("mapbuttons", MapButtons) end)
end

-- EllesmereUI's black square behind a button, or nil
local function Square(b)
    local bg = rawget(b, "_bg")
    if type(bg) == "table" then return bg end
    for _, c in ipairs({ b:GetChildren() }) do
        local info = rawget(c, "backdropInfo")
        if type(info) == "table" and not c:GetName() and tostring(info.bgFile):find("ChatFrameBackground", 1, true) then return c end
    end
end

local function AddonIcon(b)
    local icon = rawget(b, "icon") or rawget(b, "Icon")
    if type(icon) == "table" and icon.AddMaskTexture then return icon end
    for _, t in ipairs({ b:GetRegions() }) do
        if t:GetObjectType() == "Texture" and ns.Plain(t:IsShown()) and (ns.Plain(t:GetAlpha()) or 0) > 0 then return t end
    end
end

local function Stud(b, square, addon)
    local s = studs[b]
    if not s then
        studCount = studCount + 1
        s = {}
        for i, key in ipairs({ "under", "over" }) do
            local f = CreateFrame("Frame", "ShockblessedUI_Stud" .. studCount .. key, b)
            f:EnableMouse(false)
            f:SetPoint("CENTER", b, "CENTER")
            s[key] = f
            local t = f:CreateTexture(nil, i == 1 and "BACKGROUND" or "OVERLAY")
            t:SetAllPoints(f)
            t:SetTexture(i == 1 and DISC or STUD)
            if i == 1 then t:SetVertexColor(0.03, 0.05, 0.09, 1) end
        end
        hooksecurefunc(b, "SetPoint", Dirty)
        studs[b] = s
    end
    if s.square and s.square ~= square then s.square:SetAlpha(1) end
    s.square = square
    square:SetAlpha(0)
    if addon and not s.icon then
        s.icon = AddonIcon(b)
        if s.icon then
            s.mask = b:CreateMaskTexture()
            s.mask:SetTexture(DISC, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            s.mask:SetAllPoints(s.icon)
        end
    end
    if s.icon and not s.on then s.icon:AddMaskTexture(s.mask) end
    s.on = true
    return s
end

local function Unstud(s)
    if not s.on then return end
    s.on = false
    s.under:Hide(); s.over:Hide()
    if s.square then s.square:SetAlpha(1) end
    if s.icon then s.icon:RemoveMaskTexture(s.mask) end
end

local function PlaceStud(b, s, x, y, size, map)
    local level = b:GetFrameLevel()
    s.under:SetFrameLevel(math.max(0, level - 1)); s.over:SetFrameLevel(level + 1)
    s.under:SetSize(size * 0.76, size * 0.76); s.over:SetSize(size, size)
    s.under:Show(); s.over:Show()
    if s.icon then
        s.icon:ClearAllPoints()
        s.icon:SetPoint("CENTER", b, "CENTER")
        s.icon:SetSize(size * 0.72, size * 0.72)
    end
    if x then
        b:ClearAllPoints()
        b:SetPoint("CENTER", map, "CENTER", x, y)
    end
end

MapButtons = function()
    local map = _G.Minimap
    if not map then return end
    local seen, left, right = {}, {}, {}
    local t = MapTable()
    if K.IsOn() and Round() and t then
        local addons = {}
        for _, b in ipairs(rawget(_G, "_EBS_CachedAddonButtons") or {}) do addons[b] = true end
        local mx, my = map:GetCenter()
        for _, b in ipairs({ map:GetChildren() }) do
            local own = not (b.IsForbidden and b:IsForbidden()) and type(rawget(b, "_bg")) == "table"
            if (own or addons[b]) and ns.Plain(b:IsShown()) and not (InCombatLockdown() and b:IsProtected()) then
                local square = Square(b)
                local x, y = b:GetCenter()
                if square and square:IsShown() and x and mx then
                    seen[b] = true
                    local angle = math.deg(math.atan2(y - my, x - mx))
                    local list = INDICATOR[rawget(b, "_indicatorKey") or ""] and right or left
                    -- in the order EllesmereUI walked them: clockwise from its corner
                    list[#list + 1] = { b = b, s = Stud(b, square, addons[b]), angle = angle,
                        turn = ((list == right and 90 or 225.5) - angle) % 360 }
                end
            end
        end
        local w = ns.Plain(map:GetWidth())
        if w and w > 0 then
            local R = w * METAL
            -- moved by hand, or started at another corner: keep the place, change the look
            local ours = not t.freeMoveBtns and (t.btnRowPosition == nil or t.btnRowPosition == "blUp")
            local room = math.rad(LEFT_FROM - LEFT_TO) * R
            local step = math.max(STEP_MIN, math.min(STEP, room / math.max(1, #left - 1)))
            placing = true
            local ok, err = pcall(function()
                for _, list in ipairs({ left, right }) do
                    table.sort(list, function(a, c) return a.turn < c.turn end)
                    local at = list == left and LEFT_FROM or RIGHT_FROM
                    for i, e in ipairs(list) do
                        local a = math.rad(at - math.deg((i - 1) * step / R))
                        if ours then PlaceStud(e.b, e.s, R * math.cos(a), R * math.sin(a), step, map)
                        else PlaceStud(e.b, e.s, nil, nil, step, map) end
                    end
                end
            end)
            placing = false
            if not ok then error(err, 0) end
        end
    end
    for b, s in pairs(studs) do if not seen[b] then Unstud(s) end end
    K.mapButtons = #left + #right
    ns:Diag("skin.mapbuttons", ("%d on the left, %d on the right"):format(#left, #right))
end
K.MapButtons = MapButtons

-- micro menu: our picture over the game's, which is only made see-through
local MENU = {
    CharacterMicroButton = 1, SpellbookMicroButton = 2, PlayerSpellsMicroButton = 2, TalentMicroButton = 3,
    ProfessionMicroButton = 4, QuestLogMicroButton = 5, LFDMicroButton = 6, GuildMicroButton = 7,
    SocialsMicroButton = 8, PVPMicroButton = 9, AchievementMicroButton = 10, LegacyMicroButton = 10,
    EJMicroButton = 11, CollectionsMicroButton = 12, WorldMapMicroButton = 13, StoreMicroButton = 14,
    HelpMicroButton = 15, MainMenuMicroButton = 16,
}
local micro = {}
local function MicroGlyphs(b, alpha)
    for _, get in ipairs({ "GetNormalTexture", "GetPushedTexture", "GetDisabledTexture" }) do
        local t = b[get] and b[get](b)
        if t and t.SetAlpha then t:SetAlpha(alpha) end
    end
    if type(b.Portrait) == "table" and b.Portrait.SetAlpha then b.Portrait:SetAlpha(alpha) end
end
local function Micro()
    stats.micro = 0
    for name, cell in pairs(MENU) do
        local b = rawget(_G, name)
        if b and not (b.IsForbidden and b:IsForbidden()) then
            local t = micro[b]
            if K.IsOn() then
                if not t then
                    t = Tex(b, "sheet_menu", "OVERLAY", 5)
                    local x, y = (cell - 1) % 4, math.floor((cell - 1) / 4)
                    t:SetTexCoord(x / 4, (x + 1) / 4, y / 4, (y + 1) / 4)
                    t:SetPoint("CENTER", b, "CENTER")
                    micro[b] = t
                end
                local w, h = ns.Plain(b:GetWidth()), ns.Plain(b:GetHeight())
                local s = math.min(w or 28, h or 28) * 0.92
                t:SetSize(s, s)
                t:SetDesaturated(ns.Plain(b:IsEnabled()) == false)
                t:Show()
                MicroGlyphs(b, 0)
                stats.micro = stats.micro + 1
            elseif t then
                t:Hide()
                MicroGlyphs(b, 1)
            end
        end
    end
end

-------------------------------------------------------------------------------
-- 4. The big windows: character, bags, talents and spellbook
-------------------------------------------------------------------------------
-- Everything sits on frames of our own that ignore the mouse. They carry
-- global names on purpose: EllesmereUI's window skins leave another addon's
-- named frames alone.
local WINDOWS = {
    { key = "Character", frame = "CharacterFrame", crest = true },
    { key = "Bags", frame = "EUI_MainBagFrame" },
    { key = "Spells", frame = "PlayerSpellsFrame", crest = true },
}
local holders = {}
local function Holder(name, parent, level)
    local h = CreateFrame("Frame", "ShockblessedUI_" .. name, parent)
    h:EnableMouse(false)
    h:SetAllPoints(parent)
    h:SetFrameLevel(math.max(0, parent:GetFrameLevel() + (level or 0)))
    holders[#holders + 1] = h
    return h
end

local function Window(w)
    local f = rawget(_G, w.frame)
    if not f or w.made or (f.IsForbidden and f:IsForbidden()) then return end
    w.made = true
    -- the steel surface: over the window's own backdrop, under its contents
    local back = Holder(w.key .. "Back", f, 0)
    local steel = back:CreateTexture(nil, "BACKGROUND", nil, -4)
    steel:SetTexture(MEDIA .. "panel_steel", "REPEAT", "REPEAT")
    steel:SetHorizTile(true); steel:SetVertTile(true)
    steel:SetPoint("TOPLEFT", 2, -2); steel:SetPoint("BOTTOMRIGHT", -2, 2)
    -- the edge, and the crest standing on top of it
    local edge = CreateFrame("Frame", "ShockblessedUI_" .. w.key .. "Edge", f, "BackdropTemplate")
    edge:EnableMouse(false)
    edge:SetPoint("TOPLEFT", -4, 4); edge:SetPoint("BOTTOMRIGHT", 4, -4)
    edge:SetFrameLevel(f:GetFrameLevel() + 8)
    edge:SetBackdrop({ edgeFile = MEDIA .. "edge_thin", edgeSize = 20 })
    holders[#holders + 1] = edge
    if w.crest then
        local c = edge:CreateTexture(nil, "ARTWORK")
        c:SetTexture(MEDIA .. "window_crest")
        c:SetSize(120, 120)
        c:SetPoint("BOTTOM", edge, "TOP", 0, -38)      -- the picture has empty space under the wings
    end
end

local GEAR = { "Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Tabard", "Wrist", "Hands", "Waist", "Legs", "Feet",
    "Finger0", "Finger1", "Trinket0", "Trinket1", "MainHand", "SecondaryHand", "Ranged" }
local gearDone = false
local function Gear()
    if gearDone or not rawget(_G, "CharacterHeadSlot") then return end
    gearDone = true
    for _, n in ipairs(GEAR) do
        local b = rawget(_G, "Character" .. n .. "Slot")
        if b then
            local h = Holder("Gear" .. n, b, 1)
            local t = h:CreateTexture(nil, "ARTWORK")
            t:SetTexture(MEDIA .. "button_frame")
            -- further out than on the bars, so the item's quality colour stays visible
            t:SetPoint("TOPLEFT", -5, 5); t:SetPoint("BOTTOMRIGHT", 5, -5)
        end
    end
end

-- the spellbook: dark parchment pages, and the painted icon of each spell
local book
local iconed = setmetatable({}, { __mode = "k" })
local held, heldCount = setmetatable({}, { __mode = "k" }), 0
local function SpellHolder(item, info, icon, on)
    local h = held[item]
    if not h then
        if not on or not item.Button.CreateTexture then return end
        heldCount = heldCount + 1
        h = Holder("Spell" .. heldCount, item.Button, 1)
        h:ClearAllPoints(); h:SetPoint("CENTER", icon, "CENTER")
        local t = h:CreateTexture(nil, "ARTWORK")
        t:SetTexture(MEDIA .. "spell_holder")
        t:SetAllPoints(h)
        held[item] = h
    end
    local s = (ns.Plain(icon:GetWidth()) or 36) / 0.708       -- the window's share of the picture
    h:SetSize(s, s)
    h:SetShown(on and not ns.Plain(info.isPassive))           -- passives are round
end
local function BookIcons(sb, on)
    local paged = sb.PagedSpellsFrame
    local map = ns.SpellIcons and ns.SpellIcons.MAP
    if not paged or not paged.EnumerateFrames or not map then return end
    local skin = on
    on = on and ns.SpellIcons.IsOn()
    for _, item in paged:EnumerateFrames() do
        local info = item.spellBookItemInfo
        local icon = item.Button and item.Button.Icon
        if info and icon then
            SpellHolder(item, info, icon, skin)
            local name = ns.Plain(info.name)
            local key = on and type(name) == "string" and (map[name] or map[(name:gsub("^Greater ", ""))])
            if key then
                icon:SetTexture((ns.Theme.MEDIA) .. "sb_spell_" .. key)
                iconed[item] = true
            elseif iconed[item] then
                iconed[item] = nil
                if info.iconID then icon:SetTexture(info.iconID) end
            end
        end
    end
end
local function Book()
    local f = rawget(_G, "PlayerSpellsFrame")
    local sb = f and f.SpellBookFrame
    if not sb or book then return end
    book = Holder("Book", sb, 0)
    book.pages = {}
    for _, side in ipairs({ "BookBGLeft", "BookBGRight", "BookBGHalved" }) do
        local r = sb[side]
        if type(r) == "table" and r.IsShown then
            local t = book:CreateTexture(nil, "BACKGROUND", nil, -2)
            t:SetTexture(MEDIA .. "book_spread")
            -- one half of the open book per page; the single page has the spine on its left too
            if side == "BookBGLeft" then t:SetTexCoord(0, 0.5, 0, 1) else t:SetTexCoord(0.5, 1, 0, 1) end
            t:SetPoint("TOPLEFT", r, "TOPLEFT"); t:SetPoint("BOTTOMRIGHT", r, "BOTTOMRIGHT")
            book.pages[t] = r
        end
    end
    local wait = 0
    book:SetScript("OnUpdate", function(_, dt)          -- runs only while the spellbook is open
        wait = wait - dt
        if wait > 0 then return end
        wait = 0.2
        for t, r in pairs(book.pages) do t:SetShown(ns.Plain(r:IsShown()) == true) end
        Guard("book", BookIcons, sb, true)
    end)
    book:SetScript("OnShow", function() wait = 0 end)
    book.sb = sb
end

-------------------------------------------------------------------------------
-- 5. Second art list: portrait rings, talents, slot and category pictures
-------------------------------------------------------------------------------
-- runs fn a few times a second, only while the frame is on screen
local function Poll(h, key, fn)
    local wait = 0
    h:SetScript("OnUpdate", function(_, dt)
        wait = wait - dt
        if wait > 0 then return end
        wait = 0.2
        Guard(key, fn)
    end)
    h:SetScript("OnShow", function() wait = 0 end)
end

-- a 64 px cell of a four-column sheet
local function Cell(t, n)
    local x, y = (n - 1) % 4, math.floor((n - 1) / 4)
    t:SetTexCoord(x / 4, (x + 1) / 4, y / 4, (y + 1) / 4)
end
-- scale a picture of the given shape to fill w x h, cutting off what is over
local function Fill(t, w, h, aspect)
    local have, x, y = w / h, 0, 0
    if have < aspect then x = (1 - have / aspect) / 2 else y = (1 - aspect / have) / 2 end
    t:SetTexCoord(x, 1 - x, y, 1 - y)
end

-- Fading a region of the game or of EllesmereUI. The alpha it had is kept, and
-- taken again whenever its owner sets a new one.
local function Part(owner, key)
    local r = owner[key]
    return type(r) == "table" and r.GetAlpha and r or nil
end
local faded = setmetatable({}, { __mode = "k" })
local function Fade(r)
    local a = ns.Plain(r:GetAlpha())
    if not a then return faded[r] or 1 end
    if a > 0 or faded[r] == nil then faded[r] = a; r:SetAlpha(0) end
    return faded[r]
end
local function Unfade(r)
    if faded[r] ~= nil then r:SetAlpha(faded[r]); faded[r] = nil end
end

-- Portrait rings. EllesmereUI's portraits are made round and free-standing in
-- its own settings; the ring is ours. share = the hole's part of the picture.
local PORTRAIT = { showPortrait = true, portraitStyle = "detached", detachedPortraitShape = "circle", detachedPortraitBorder = false }
local UNITS = { player = "Player", target = "Target", focus = "Focus" }
local SHARE = { ring_player = 0.631, ring_target = 0.825, ring_elite = 0.575, ring_rare = 0.655, ring_boss = 0.591 }
local BY_CLASS = { elite = "ring_elite", rare = "ring_rare", rareelite = "ring_rare", worldboss = "ring_boss" }
local function UnitTable(unit)
    local E = _G.EllesmereUI
    local m = E and E._ModuleNS and E._ModuleNS.EllesmereUIUnitFrames
    local p = m and m.db and m.db.profile
    return p and type(p[unit]) == "table" and p[unit] or nil
end
function K.PortraitSettings(store, on)
    local n = 0
    for unit in pairs(UNITS) do
        local t, key = UnitTable(unit), "portrait." .. unit
        if t and on then
            for k, v in pairs(PORTRAIT) do Remember(store, key, t, k); t[k] = v end
            n = n + 1
        elseif t and store[key] then
            PutBack(store[key], t)
            n = n + 1
        end
    end
    if n > 0 and type(_G._EUF_ReloadFrames) == "function" then _G._EUF_ReloadFrames() end
    return n
end

local rings = {}
local function PaintRing(unit)
    local r = rings[unit]
    if not r then return end
    local t = UnitTable(unit)
    local round = t and t.portraitStyle == "detached" and t.detachedPortraitShape == "circle"
    r.tex:SetShown(round == true); r.badge:SetShown(round == true); r.level:SetShown(round == true)
    if not round then return end
    local file = "ring_" .. (unit == "player" and "player" or "target")
    if unit ~= "player" then
        local c = ns.Plain(UnitClassification(unit))
        file = c and BY_CLASS[c] or file
    end
    local w = ns.Plain(r.host:GetWidth())
    if w then
        -- the round window of the portrait is 94/128 of its square
        local s = w * 94 / 128 * 1.02 / SHARE[file]
        r.tex:SetSize(s, s)
        r.badge:SetSize(w * 0.42, w * 0.42)
    end
    r.tex:SetTexture(MEDIA .. file)
    local level = UnitLevel(unit)
    if not ns.IsSecret(level) and (not level or level < 1) then level = "??" end
    r.level:SetText(level)
end
local function Rings()
    for unit, name in pairs(UNITS) do
        local f = rawget(_G, "EllesmereUIUnitFrames_" .. name)
        local host = f and f.Portrait and f.Portrait.backdrop
        if host and not rings[unit] then
            local h = Holder("Ring" .. name, host, 6)
            local r = { host = host, tex = h:CreateTexture(nil, "ARTWORK"), badge = h:CreateTexture(nil, "OVERLAY", nil, 1) }
            r.tex:SetPoint("CENTER")
            r.badge:SetTexture(MEDIA .. "level_badge")
            r.badge:SetPoint("CENTER", h, "BOTTOM", 0, 5)
            r.level = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
            r.level:SetPoint("CENTER", r.badge, "CENTER", 0, 0)
            rings[unit] = r
        end
        PaintRing(unit)
    end
end
local function RingEvent(unit)
    if K.IsOn() then Guard("ring." .. unit, PaintRing, unit) end
end

-- "cannot be interrupted": EllesmereUI already shows and hides one frame of the
-- cast bar for this, so the padlock only has to live on it
local locked = setmetatable({}, { __mode = "k" })
local function CastLocks()
    local names = { "Target", "Focus" }
    for i = 1, 5 do names[#names + 1] = "Boss" .. i end
    for _, n in ipairs(names) do
        local f = rawget(_G, "EllesmereUIUnitFrames_" .. n)
        local host = f and f.Castbar and f.Castbar._shieldHost
        if host and not locked[host] then
            locked[host] = true
            local h = ns.Plain(f.Castbar:GetHeight()) or 16
            local t = Tex(host, "cast_lock", "OVERLAY", 6)
            t:SetSize(h * 1.5, h * 1.5)
            t:SetPoint("CENTER", host, "RIGHT", 2, 0)
        end
    end
end

-- Pictures laid over an icon, which is faded while ours shows. pick() names the
-- cell, or nil to leave the icon alone.
local covers = {}
local function Cover(owner, icon, file, pick, scale)
    if not owner or type(icon) ~= "table" or not icon.GetAlpha or covers[icon] then return end
    local t = owner:CreateTexture(nil, "ARTWORK", nil, 3)
    t:SetTexture(MEDIA .. file)
    t:SetPoint("CENTER", icon, "CENTER")
    covers[icon] = { tex = t, pick = pick, scale = scale or 1 }
end
local function PaintCovers()
    local on = K.IsOn()
    for icon, c in pairs(covers) do
        local n = on and c.pick() or nil
        c.tex:SetShown(n ~= nil)
        if n then
            local s = math.min(ns.Plain(icon:GetWidth()) or 16, ns.Plain(icon:GetHeight()) or 16) * c.scale
            Cell(c.tex, n)
            c.tex:SetSize(s, s)
            c.tex:SetAlpha(Fade(icon))
        else
            Unfade(icon)
        end
    end
end
local function Always(n) return function() return n end end

-- character window: the hall behind the model, empty slots, the tabs
local EMPTY = { Head = 1, Neck = 2, Shoulder = 3, Back = 4, Chest = 5, Shirt = 6, Tabard = 7, Wrist = 8, Hands = 9, Waist = 10,
    Legs = 11, Feet = 12, Finger0 = 13, Finger1 = 13, Trinket0 = 14, Trinket1 = 14, MainHand = 15, SecondaryHand = 16 }
local MODEL_BG = { "BackgroundTopLeft", "BackgroundTopRight", "BackgroundBotLeft", "BackgroundBotRight", "BackgroundOverlay" }
local hall
local empties = {}
local function Character()
    local scene = rawget(_G, "CharacterModelScene")
    if hall or not scene or not rawget(_G, "CharacterHeadSlot") then return end
    hall = Holder("Hall", scene:GetParent(), 0)
    hall:SetFrameLevel(math.max(0, scene:GetFrameLevel() - 1))
    hall:ClearAllPoints(); hall:SetAllPoints(scene)
    local pic = hall:CreateTexture(nil, "BACKGROUND")
    pic:SetTexture(MEDIA .. "char_backdrop")
    pic:SetAllPoints(hall)
    for n, cell in pairs(EMPTY) do
        local b, h = rawget(_G, "Character" .. n .. "Slot"), rawget(_G, "ShockblessedUI_Gear" .. n)
        if b and h then
            local dark = h:CreateTexture(nil, "BACKGROUND", nil, 1)
            dark:SetColorTexture(0.05, 0.06, 0.09, 1)
            dark:SetAllPoints(h)
            local t = h:CreateTexture(nil, "BACKGROUND", nil, 2)
            t:SetTexture(MEDIA .. "sheet_slots")
            Cell(t, cell)
            t:SetPoint("TOPLEFT", 3, -3); t:SetPoint("BOTTOMRIGHT", -3, 3)
            empties[b] = { dark, t }
        end
    end
    for i = 1, 6 do
        local tab = rawget(_G, "CharacterFrameModeTab" .. i)
        if tab then Cover(tab, tab.Icon or tab.icon, "sheet_chartabs", Always(i), 1) end
    end
    for i = 1, 3 do
        local tab = rawget(_G, "PaperDollSidebarTab" .. i)
        if tab then Cover(tab, tab.Icon, "sheet_chartabs", Always(6 + i), 0.85) end
    end
    Poll(hall, "character", function()
        for _, k in ipairs(MODEL_BG) do if Part(scene, k) then Fade(scene[k]) end end
        local w, h = ns.Plain(scene:GetWidth()), ns.Plain(scene:GetHeight())
        if w and h and w > 0 and h > 0 then Fill(pic, w, h, 0.8) end
        for b, t in pairs(empties) do
            local none = GetInventoryItemID("player", b:GetID()) == nil
            t[1]:SetShown(none); t[2]:SetShown(none)
        end
    end)
end

-- bags: the category column and the coins
local CATS = { ["All Items"] = 1, OneBag = 2, MultiBag = 3, ["Pinned Items"] = 4, ["Recent Items"] = 5, ["The Armory"] = 6,
    ["Item Set Gear"] = 6, Weapons = 7, ["Weapons / Trinkets"] = 7, Armor = 8, ["Adventure Prep"] = 9, Consumables = 10,
    ["Camp Items"] = 11, ["Trade Goods"] = 12, Professions = 13, ["Reagent Bag"] = 14, Miscellaneous = 15, Junk = 16 }
local bags
local function Bags()
    local f = rawget(_G, "EUI_MainBagFrame")
    if bags or not f then return end
    bags = Holder("BagIcons", f, 0)
    Poll(bags, "bags", function()
        local list = f._sidebarChild or f._sidebar
        if list then
            for _, b in ipairs({ list:GetChildren() }) do
                if b._icon and b._catIdx and not covers[b._icon] then
                    Cover(b, b._icon, "sheet_bagcats", function() return CATS[b._catName] end, 1.15)
                end
            end
        end
        for i, coin in ipairs({ "Gold", "Silver", "Copper" }) do
            local b = rawget(_G, "EUI_BagMoneyFrame" .. coin .. "Button")
            if b then Cover(b, b:GetNormalTexture(), "sheet_coins", Always(i), 1) end
        end
        PaintCovers()
    end)
end

-- talents: a scene behind each tree, a frame per state, spears as arrows
local STATE = { [1] = 4, [2] = 3, [3] = 3, [4] = 3, [5] = 2, [6] = 1 }      -- TalentButtonUtil.BaseVisualState -> frame
local TREES = { "talent_holy", "talent_protection", "talent_retribution" }
local HEAD = 28 / 14                                                         -- the spearhead's height over its width
local talents
local nodes, edges = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
local function PaintTrees(tf)
    local ref, l, r = tf.ClassBackground, Part(tf, "DividerVerticalLeft"), Part(tf, "DividerVerticalRight")
    local x, w, h = ns.Plain(ref:GetLeft()), ns.Plain(ref:GetWidth()), ns.Plain(ref:GetHeight())
    if not x or not w or not h or w < 30 or h < 30 then return end
    local a, b = l and ns.Plain((l:GetCenter())), r and ns.Plain((r:GetCenter()))
    a, b = a and a - x or w / 3, b and b - x or w * 2 / 3
    if not (a > 10 and b > a + 10 and w > b + 10) then a, b = w / 3, w * 2 / 3 end
    local from = { 0, a, b, w }
    -- another player's talents may be another class
    local own = select(2, UnitClass("player")) == "PALADIN" and not (tf.IsInspecting and tf:IsInspecting())
    for i, t in ipairs(talents.trees) do
        t:SetShown(own)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", ref, "TOPLEFT", from[i], 0)
        t:SetSize(from[i + 1] - from[i], h)
        Fill(t, from[i + 1] - from[i], h, 0.75)
    end
end
local function PaintNode(b, on)
    local t, border, icon = nodes[b], b.StateBorder, b.Icon
    if not border or not icon then return end
    local mask = b.artSet and b.artSet.iconMask
    local square = not (type(mask) == "string" and (mask:find("circle") or mask:find("hexagon") or mask:find("choice")))
    local n = on and square and b.GetVisualState and STATE[b:GetVisualState()] or nil
    if not n then
        if t then t:Hide(); Unfade(border) end
        return
    end
    if not t then
        t = b:CreateTexture(nil, "ARTWORK", nil, 0)
        t:SetTexture(MEDIA .. "sheet_talentframes")
        t:SetPoint("CENTER", icon, "CENTER")
        nodes[b] = t
    end
    local s = (ns.Plain(icon:GetWidth()) or 36) * 1.2
    local x, y = (n - 1) % 2, math.floor((n - 1) / 2)
    t:SetSize(s, s)
    t:SetTexCoord(x / 2, (x + 1) / 2, y / 2, (y + 1) / 2)
    t:Show()
    Fade(border)
end
local EDGE = { "Line", "ArrowHead", "GhostLine", "GhostArrowHead", "Background", "Fill", "FillScroll1", "FillScroll2" }
local function PaintEdge(e, on)
    local a, b = e.startButton, e.endButton
    local s, gap = edges[e], nil
    if on and a and b then
        local ax, bx, top, bottom = ns.Plain((a:GetCenter())), ns.Plain((b:GetCenter())), ns.Plain(a:GetBottom()), ns.Plain(b:GetTop())
        if ax and bx and top and bottom and math.abs(ax - bx) < 3 and top - bottom > 4 then gap = top - bottom end
    end
    if not gap then                       -- slanted or sideways: the game's own arrow stays
        if s then
            s.shaft:Hide(); s.head:Hide()
            for _, k in ipairs(EDGE) do if Part(e, k) then Unfade(e[k]) end end
        end
        return
    end
    if not s then
        s = { shaft = e:CreateTexture(nil, "OVERLAY", nil, 3), head = e:CreateTexture(nil, "OVERLAY", nil, 4) }
        for _, t in pairs(s) do t:SetTexture(MEDIA .. "talent_arrow") end
        s.shaft:SetTexCoord(0, 1, 0, 0.5); s.head:SetTexCoord(0, 1, 0.5, 1)
        edges[e] = s
    end
    local w = math.min(14, gap / HEAD)
    s.head:ClearAllPoints(); s.head:SetPoint("BOTTOM", b, "TOP"); s.head:SetSize(w, w * HEAD)
    s.shaft:ClearAllPoints(); s.shaft:SetPoint("TOP", a, "BOTTOM")
    s.shaft:SetSize(w, math.max(0.1, gap - w * HEAD))
    local live = e.edgeInfo and e.edgeInfo.isActive
    for _, t in pairs(s) do
        t:SetDesaturated(not live)
        t:SetVertexColor(live and 1 or 0.6, live and 1 or 0.6, live and 1 or 0.6)
        t:Show()
    end
    for _, k in ipairs(EDGE) do if Part(e, k) then Fade(e[k]) end end
end
local function PaintTalents(tf, on)
    if on then PaintTrees(tf) end
    if tf.EnumerateAllTalentButtons and tf.talentButtonCollection then
        for b in tf:EnumerateAllTalentButtons() do PaintNode(b, on) end
    end
    if tf.edgePool and tf.edgePool.EnumerateActive then
        for e in tf.edgePool:EnumerateActive() do PaintEdge(e, on) end
    end
end
local function Talents()
    local f = rawget(_G, "PlayerSpellsFrame")
    local tf = f and f.TalentsFrame
    if talents or not tf or not tf.ClassBackground then return end
    talents = Holder("Trees", tf, 0)
    talents.tf, talents.trees = tf, {}
    for i, file in ipairs(TREES) do
        local t = talents:CreateTexture(nil, "BACKGROUND", nil, 4)
        t:SetTexture(MEDIA .. file)
        talents.trees[i] = t
    end
    Poll(talents, "talents", function() PaintTalents(tf, true) end)
end

local function Extras()
    local on = K.IsOn()
    if on then
        Guard("rings", Rings)
        Guard("castlocks", CastLocks)
        Guard("character", Character)
        Guard("bags", Bags)
        Guard("talents", Talents)
    elseif talents then
        Guard("talents", PaintTalents, talents.tf, false)
    end
    Guard("covers", PaintCovers)
    if not on and hall then
        local scene = rawget(_G, "CharacterModelScene")
        for _, k in ipairs(MODEL_BG) do if Part(scene, k) then Unfade(scene[k]) end end
    end
    ns:Diag("skin.extras", ("rings %s%s%s, character %s, bags %s, talents %s"):format(rings.player and "P" or "-", rings.target and "T" or "-",
        rings.focus and "F" or "-", hall and "yes" or "no", bags and "yes" or "no", talents and "yes" or "no"))
end

local function Windows()
    local on = K.IsOn()
    if on then
        for _, w in ipairs(WINDOWS) do Guard("window." .. w.key, Window, w) end
        Guard("gear", Gear)
        Guard("book", Book)
    end
    for _, h in ipairs(holders) do h:SetShown(on) end
    if not on and book then Guard("book", BookIcons, book.sb, false) end
end

function K.Refresh()
    if not ns.cdb then return end
    local on = K.IsOn()
    if not on and #art == 0 and #holders == 0 then return end
    for _, t in ipairs(art) do t:SetShown(on) end
    if on then Guard("buttons", Buttons) end
    Guard("plate", Plate)
    Guard("ring", Ring)
    Guard("mapbuttons", MapButtons)
    Guard("micro", Micro)
    Guard("windows", Windows)
    Guard("extras", Extras)
    ns:Diag("skin.art", ("%s: %d buttons framed, main bar %s, map ring %s, %d menu pictures"):format(on and "on" or "off",
        stats.buttons, plate and "found" or "not found", ring and ring:IsShown() and "shown" or "hidden", stats.micro))
end

-- one refresh shortly after a burst of events, never inside a fight
local waiting = false
local function Later(delay)
    if waiting or not K.IsOn() then return end
    waiting = true
    C_Timer.After(delay or 1, function()
        waiting = false
        ns:AfterCombat("uiskin", K.Refresh)
    end)
end

local hooked = false
local function Hook()
    if hooked then return end
    hooked = true
    if type(_G.UpdateMicroButtons) == "function" then
        hooksecurefunc("UpdateMicroButtons", function() Later(0.2) end)
    end
end

-------------------------------------------------------------------------------
-- Command
-------------------------------------------------------------------------------
function K.Set(on)
    if not _G.EllesmereUI then ns:Print("the painted UI needs EllesmereUI, which is not loaded."); return end
    if ns:InLockdown() then ns:Print("the painted UI can only be switched outside a fight."); return end
    if not K.media and not RegisterMedia() then
        ns:Print("the painted UI could not find EllesmereUI's shared media library."); return
    end
    local n, why
    if on then n, why = K.ApplySettings() else n, why = K.RestoreSettings() end
    if not n then ns:Print("nothing was changed: " .. tostring(why) .. "."); return end
    DB().on = on and true or nil
    Hook()
    K.Refresh()
    if on then
        ns:Print(("painted UI ON: %d EllesmereUI settings changed, %d buttons framed. /reload once to finish. Undo with /sb skin off."):format(n, stats.buttons))
    else
        ns:Print(("painted UI OFF: %d EllesmereUI settings put back. /reload once to finish."):format(n))
    end
end

ns:RegisterModule("uiskin", {
    events = {
        PLAYER_ENTERING_WORLD = function()
            if not K.media then RegisterMedia() end
            if K.IsOn() then
                Hook()
                Later(2)
                C_Timer.After(8, function() Later(0) end)      -- bars can be laid out late at login
            end
        end,
        ADDON_LOADED = function(_, name) if name == "Blizzard_PlayerSpells" then Later(0) end end,
        UI_SCALE_CHANGED = function() Later() end,
        DISPLAY_SIZE_CHANGED = function() Later() end,
        PLAYER_REGEN_ENABLED = function() Later() end,
        PLAYER_TARGET_CHANGED = function() RingEvent("target") end,
        PLAYER_FOCUS_CHANGED = function() RingEvent("focus") end,
        PLAYER_LEVEL_UP = function() C_Timer.After(1, function() RingEvent("player") end) end,
    },
    slash = {
        skin = { desc = "Kaladin's painted look on EllesmereUI", usage = "/sb skin [on|off]",
            run = function(arg)
                local want = ns:ParseToggle(arg)
                if want == nil then
                    ns:Print("painted UI is " .. (K.IsOn() and "ON" or "OFF") .. ". Use /sb skin on or /sb skin off.")
                else
                    K.Set(want)
                end
            end },
    },
    dump = function() return { ("painted UI: %s, %d buttons framed"):format(K.IsOn() and "on" or "off", stats.buttons) } end,
})
