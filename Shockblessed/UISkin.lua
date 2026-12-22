-- UISkin.lua: the author's painted look on top of EllesmereUI.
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

-- "on" stays per character. The backup of EllesmereUI's settings is kept for
-- the whole account, under the name of the EllesmereUI profile it was taken
-- from: that profile can be shared, and a second character must not record
-- already painted values as "the originals".
local TESTED = "10.2.3"  -- the EllesmereUI version this file was written against
local NIL = "\1nil"      -- saved in place of "this setting was not set"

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

-- Account-wide store. One record per setting: o = what was there before us,
-- w = what we wrote. A backup made by an older version (per character, old
-- values only) is moved over once; it has no w, so it is put back as before.
local function Account()
    local acc = ns.db.uiSkin
    if type(acc) ~= "table" then acc = {}; ns.db.uiSkin = acc end
    acc.saved = acc.saved or {}
    local old = ns.cdb and ns.cdb.uiSkin and ns.cdb.uiSkin.saved
    if type(old) == "table" then
        for name, groups in pairs(old) do
            if acc.saved[name] == nil and type(groups) == "table" then
                local to = {}
                for key, entry in pairs(groups) do
                    if type(entry) == "table" then
                        to[key] = {}
                        for k, v in pairs(entry) do to[key][k] = { o = v } end
                    end
                end
                acc.saved[name] = to
            end
        end
        ns.cdb.uiSkin.saved = nil
    end
    return acc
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

local function Copy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = Copy(x) end
    return t
end

local function Equal(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) == "number" then return math.abs(a - b) < 1e-6 end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do if not Equal(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end

local function InstKey(def, inst)
    local parts = { def.tab, def.id, inst.kind or "", inst.unit or "", inst.party and "party" or "" }
    for _, p in ipairs(inst.path or {}) do parts[#parts + 1] = tostring(p) end
    return table.concat(parts, "/")
end

-- Everything of EllesmereUI's look engine this file calls. It is checked
-- before the first write, so a renamed function stops the pass before it
-- starts instead of halfway through.
local NEED = { "Adapters", "Available", "Instances", "Gate", "BuildCaptured", "MarkDirty", "Flush" }
local function Preflight()
    local E = _G.EllesmereUI
    if type(E) ~= "table" then return nil, "EllesmereUI is not loaded" end
    if type(E.EnsureOptionsLoaded) ~= "function" then return nil, "this EllesmereUI has no options to load" end
    local ok, loaded = pcall(E.EnsureOptionsLoaded)
    if not ok or not loaded then return nil, "EllesmereUI's options did not load" end
    local L = E._Looks
    if type(L) ~= "table" then return nil, "this EllesmereUI has no look engine the painted UI knows" end
    for _, name in ipairs(NEED) do
        if type(L[name]) ~= "function" then return nil, "this EllesmereUI's look engine has changed (" .. name .. ")" end
    end
    for _, row in ipairs(PLAN) do
        local got, list = pcall(L.Adapters, row[1])
        if not got or type(list) ~= "table" then return nil, "this EllesmereUI's look engine has changed (" .. row[1] .. ")" end
    end
    return L
end

local function Version()
    local E = _G.EllesmereUI
    local v = type(E) == "table" and E.VERSION
    if type(v) ~= "string" and C_AddOns and C_AddOns.GetAddOnMetadata then
        local ok, meta = pcall(C_AddOns.GetAddOnMetadata, "EllesmereUI", "Version")
        v = ok and meta or nil
    end
    return type(v) == "string" and v or nil
end
-- one calm line, once per EllesmereUI version that is not the tested one
local function VersionNote()
    local v = Version()
    if not v or v == TESTED or not ns.db then return end
    local acc = Account()
    if acc.versionSeen == v then return end
    acc.versionSeen = v
    ns:Print(("the painted UI was made for EllesmereUI %s and you have %s. If something looks wrong, /sb skin off puts EllesmereUI's settings back."):format(TESTED, v))
end

local function Profile()
    local E = _G.EllesmereUI
    if type(E) ~= "table" or type(E.GetActiveProfileName) ~= "function" then return "?" end
    local ok, name = pcall(E.GetActiveProfileName)
    return ok and type(name) == "string" and name or "?"
end

local function Saved()
    local acc, name = Account(), Profile()
    acc.saved[name] = acc.saved[name] or {}
    return acc.saved[name]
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

local function Cur(t, k)
    local v = rawget(t, k)
    if v == nil then return NIL end
    return v
end
local function Put(t, k, v)
    if v == NIL then t[k] = nil else t[k] = Copy(v) end
end

-- While "on" runs, every remembered setting is also noted here, so one step
-- (or the whole pass) can be taken back if EllesmereUI raises an error.
local journal
-- keep the first value ever seen, so pressing "on" twice loses nothing
local function Remember(store, key, t, k)
    store[key] = store[key] or {}
    local rec = store[key][k]
    local fresh = type(rec) ~= "table"
    if fresh then rec = { o = Copy(Cur(t, k)) }; store[key][k] = rec end
    if journal then
        journal[#journal + 1] = { store = store, key = key, t = t, k = k, rec = rec, fresh = fresh,
            prev = Copy(Cur(t, k)), w = rec.w }
    end
end
-- the step went well: note what now stands in EllesmereUI's tables as "ours"
local function Wrote(from)
    for i = from, #journal do
        local j = journal[i]
        j.rec.w = Copy(Cur(j.t, j.k))
    end
end
-- the step failed: put the values back and forget what it remembered
local function Undo(from)
    for i = #journal, from, -1 do
        local j = journal[i]
        Put(j.t, j.k, j.prev)
        local entry = j.store[j.key]
        if j.fresh then
            if entry then
                entry[j.k] = nil
                if not next(entry) then j.store[j.key] = nil end
            end
        else
            j.rec.w = j.w
        end
        journal[i] = nil
    end
end
local function Step(key, fn)
    local from = #journal + 1
    local ok = Guard(key, fn)
    if ok then Wrote(from) else Undo(from) end
    return ok
end

-- Put one setting back. "back": it still held what we wrote, so the old value
-- returned. "kept": the player has changed it since, and that change stays.
-- Either way the record is done with and is dropped.
local function GiveBack(store, key, t, k)
    local entry = store[key]
    local rec = entry and entry[k]
    if type(rec) ~= "table" then return nil end
    local res = "kept"
    if rec.w == nil or Equal(Cur(t, k), rec.w) then
        Put(t, k, rec.o)
        res = "back"
    end
    entry[k] = nil
    if not next(entry) then store[key] = nil end
    return res
end
local function GiveBackAll(store, key, t)
    local back, kept = false, false
    local ks = {}
    for k in pairs(store[key] or {}) do ks[#ks + 1] = k end
    for _, k in ipairs(ks) do
        local r = GiveBack(store, key, t, k)
        if r == "back" then back = true elseif r == "kept" then kept = true end
    end
    return back, kept
end

local CHAT = { bgTexture = "sm:Shockblessed Sky", bgR = 0.36, bgG = 0.38, bgB = 0.44, bgAlpha = 0.85 }
local function ChatTable()
    local d = _G._ECHAT_DB
    local t = type(d) == "table" and type(d.profile) == "table" and d.profile.chat
    return type(t) == "table" and t or nil
end
local function ApplyChat()
    local E = _G.EllesmereUI
    local m = type(E) == "table" and type(E._ModuleNS) == "table" and E._ModuleNS.EllesmereUIChat
    if type(m) == "table" and type(m.ECHAT) == "table" and type(m.ECHAT.ApplyBackground) == "function" then m.ECHAT.ApplyBackground() end
end
local function MapTable()
    local d = _G._EMM_DB
    local t = type(d) == "table" and type(d.profile) == "table" and d.profile.minimap
    return type(t) == "table" and t or nil
end
local function ApplyMap()
    if type(_G._EMM_ApplyMinimap) == "function" then _G._EMM_ApplyMinimap() end
end

function K.ApplySettings()
    local L, why = Preflight()
    if not L then return nil, why end
    local store = Saved()
    local wrote, skipped, failed = 0, 0, 0
    journal = {}
    local ok, err = pcall(function()
        local cap = L.BuildCaptured()
        Each(L, function(def, c, inst, value, ctl)
            local done = Step("set." .. def.id .. "." .. ctl, function()
                if L.Gate(def, c, ctl, inst, value, cap) then skipped = skipped + 1; return end
                if c.get and c.get(inst) == value then return end
                local key = InstKey(def, inst)
                c.keys(inst, value, function(k, t) if k ~= nil then Remember(store, key, t or inst.tbl, k) end end)
                c.set(inst, value)
                L.MarkDirty(def)
                wrote = wrote + 1
            end)
            if not done then failed = failed + 1; pcall(L.MarkDirty, def) end
        end)
    end)
    if not ok then
        -- the walk itself broke: nothing of this pass stays
        Undo(1)
        journal = nil
        pcall(L.Flush)
        if not next(store) then Account().saved[Profile()] = nil end
        ns:Diag("skin.settings", "on: rolled back, " .. tostring(err))
        return nil, "EllesmereUI answered in a way the painted UI does not know"
    end
    if Step("chat", function()
        local t = ChatTable()
        if not t then return end
        for k, v in pairs(CHAT) do Remember(store, "chat", t, k); t[k] = v end
        ApplyChat()
        wrote = wrote + 1
    end) == false then failed = failed + 1 end
    if Step("map", function()
        local t = MapTable()
        if not t then return end
        Remember(store, "map", t, "shape")
        if t.shape ~= "circle" and t.shape ~= "textured_circle" then t.shape = "circle" end
        ApplyMap()
        wrote = wrote + 1
    end) == false then failed = failed + 1 end
    if Step("portraits", function() wrote = wrote + K.PortraitSettings(store, true) end) == false then failed = failed + 1 end
    journal = nil
    Guard("flush", L.Flush)
    if not next(store) then Account().saved[Profile()] = nil end
    ns:Diag("skin.settings", ("on: %d written, %d left alone, %d failed and undone"):format(wrote, skipped, failed))
    return wrote, failed
end

-- Returns: settings put back, settings left as the player changed them, and
-- backups still held because their EllesmereUI part is not loaded right now.
function K.RestoreSettings()
    if not ns.db then return 0, 0, 0 end
    local acc, name = Account(), Profile()
    local store = acc.saved[name]
    if not store then return 0, 0, 0 end
    local back, kept = 0, 0
    local function Tally(b, k)
        if b then back = back + 1 elseif k then kept = kept + 1 end
    end
    local L = Preflight()
    if L then
        Guard("back", function()
            Each(L, function(def, c, inst, value)
                Guard("back." .. def.id, function()
                    local key = InstKey(def, inst)
                    if not store[key] then return end
                    local b, k = false, false
                    c.keys(inst, value, function(key2, t)
                        if key2 == nil then return end
                        local r = GiveBack(store, key, t or inst.tbl, key2)
                        if r == "back" then b = true elseif r == "kept" then k = true end
                    end)
                    L.MarkDirty(def)
                    Tally(b, k)
                end)
            end)
        end)
    end
    Guard("chat", function()
        local t = ChatTable()
        if t and store.chat then Tally(GiveBackAll(store, "chat", t)); ApplyChat() end
    end)
    Guard("map", function()
        local t = MapTable()
        if t and store.map then Tally(GiveBackAll(store, "map", t)); ApplyMap() end
    end)
    Guard("portraits", function() K.PortraitSettings(store, false, Tally) end)
    if L then Guard("flush", L.Flush) end
    -- what could not be reached now stays in the backup for a later "off"
    local left = 0
    for _ in pairs(store) do left = left + 1 end
    if left == 0 then acc.saved[name] = nil end
    ns:Diag("skin.settings", ("off: %d put back, %d left as changed, %d kept for later"):format(back, kept, left))
    return back, kept, left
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
-- EllesmereUI resizes its buttons, so the frame is fitted again on every
-- refresh and whenever the button itself changes size.
local framed = setmetatable({}, { __mode = "k" })       -- button -> { tex, w, h }
local function FitButton(b)
    local f = framed[b]
    if not f then return end
    local w, h = ns.Plain(b:GetWidth()), ns.Plain(b:GetHeight())
    if not w or not h or w < 8 then return end
    if f.w == w and f.h == h then return end
    f.w, f.h = w, h
    f.tex:ClearAllPoints()
    f.tex:SetPoint("TOPLEFT", b, "TOPLEFT", -w * 0.075, h * 0.075)
    f.tex:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", w * 0.075, -h * 0.075)
end
local function FrameButton(b, slot)
    if not b then return end
    if b.IsForbidden and b:IsForbidden() then return end
    if not framed[b] then
        local w = ns.Plain(b:GetWidth())
        if not w or w < 8 then return end
        framed[b] = { tex = Tex(b, "button_frame", "OVERLAY", 6) }
        if slot then Tex(b, "button_empty", "BACKGROUND", -8):SetAllPoints(b) end
        stats.buttons = stats.buttons + 1
        -- only our own texture is moved here, which is allowed in a fight
        if b.HookScript then pcall(b.HookScript, b, "OnSizeChanged", function(self) pcall(FitButton, self) end) end
    end
    FitButton(b)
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
local CLOCK_TO = 115                         -- where the left arc ends when the clock's place cannot be measured
local OUTER_MAX = 7                          -- studs on the ring itself; more go on a second row inside it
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

-- the addon icon's own size and anchors, noted before the first change
local function KeepIcon(s)
    if s.kept or not s.icon then return end
    local icon, kept = s.icon, { points = {} }
    kept.w, kept.h = ns.Plain(icon:GetWidth()), ns.Plain(icon:GetHeight())
    for i = 1, icon:GetNumPoints() or 0 do
        local point, to, toPoint, x, y = icon:GetPoint(i)
        if point then kept.points[#kept.points + 1] = { point, to, toPoint, x, y } end
    end
    s.kept = kept
end
local function GiveIcon(s)
    local icon, kept = s.icon, s.kept
    if not icon or not kept then return end
    s.kept = nil
    if #kept.points > 0 then
        icon:ClearAllPoints()
        for _, p in ipairs(kept.points) do
            if p[2] ~= nil then icon:SetPoint(p[1], p[2], p[3], p[4] or 0, p[5] or 0)
            else icon:SetPoint(p[1], p[4] or 0, p[5] or 0) end
        end
    end
    if kept.w and kept.h and kept.w > 0 and kept.h > 0 then icon:SetSize(kept.w, kept.h) end
end

local function Unstud(s)
    if not s.on then return end
    s.on = false
    s.under:Hide(); s.over:Hide()
    if s.square then s.square:SetAlpha(1) end
    if s.icon then
        s.icon:RemoveMaskTexture(s.mask)
        Guard("mapicon", GiveIcon, s)
    end
end

local function PlaceStud(b, s, x, y, size, map)
    local level = b:GetFrameLevel()
    s.under:SetFrameLevel(math.max(0, level - 1)); s.over:SetFrameLevel(level + 1)
    s.under:SetSize(size * 0.76, size * 0.76); s.over:SetSize(size, size)
    s.under:Show(); s.over:Show()
    if s.icon then
        pcall(KeepIcon, s)
        s.icon:ClearAllPoints()
        s.icon:SetPoint("CENTER", b, "CENTER")
        s.icon:SetSize(size * 0.72, size * 0.72)
    end
    if x then
        b:ClearAllPoints()
        b:SetPoint("CENTER", map, "CENTER", x, y)
    end
end

-- The clock's box, measured from the middle of the map in the map's own
-- units: left, right, bottom, top. nil when there is no clock on screen.
local function ClockBox(map, mx, my)
    local c = rawget(_G, "_EBS_ClockBg")
    if type(c) ~= "table" or not c.IsShown or not ns.Plain(c:IsShown()) then return nil end
    local l, r, b, t = ns.Plain(c:GetLeft()), ns.Plain(c:GetRight()), ns.Plain(c:GetBottom()), ns.Plain(c:GetTop())
    local cs, ms = ns.Plain(c:GetEffectiveScale()), ns.Plain(map:GetEffectiveScale())
    if not (l and r and b and t and cs and ms and ms > 0) then return false end      -- shown, but not measurable
    local k = cs / ms
    return { l * k - mx, r * k - mx, b * k - my, t * k - my }
end
-- does a stud of this size, at this angle on a circle of radius R, touch the box?
local function Touches(box, R, deg, size)
    local x, y, half = R * math.cos(math.rad(deg)), R * math.sin(math.rad(deg)), size / 2 + 2
    local nx, ny = math.max(box[1], math.min(x, box[2])), math.max(box[3], math.min(y, box[4]))
    return (x - nx) ^ 2 + (y - ny) ^ 2 < half * half
end
-- Where the two arcs may end and start so that no stud covers the clock.
local function ArcEnds(map, mx, my, R, size)
    local to, from = LEFT_TO, RIGHT_FROM
    local box = ClockBox(map, mx, my)
    if box == nil then return to, from end
    if box == false then return math.max(to, CLOCK_TO), math.min(from, 180 - CLOCK_TO) end
    -- only a clock that lies on the top of the ring is in the way of these arcs
    while to < 150 and Touches(box, R, to, size) do to = to + 1 end
    while from > 30 and Touches(box, R, from, size) do from = from - 1 end
    return to, from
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
            -- The left arc stops short of the clock. It holds at most OUTER_MAX
            -- studs; the rest stand on a second row just inside the ring.
            local leftTo, rightFrom = LEFT_TO, RIGHT_FROM
            if ours and mx then
                local sx, sy = ns.Plain(mx), ns.Plain(my)
                if sx and sy then
                    local got, a, b = pcall(ArcEnds, map, sx, sy, R, STEP)
                    if got and a and b then leftTo, rightFrom = a, b end
                end
            end
            local room = math.rad(LEFT_FROM - leftTo) * R
            local outer = math.min(#left, OUTER_MAX)
            local step = math.max(STEP_MIN, math.min(STEP, room / math.max(1, outer - 1)))
            outer = math.max(1, math.min(outer, math.floor(room / step + 0.01) + 1))
            local R2 = R - step * 0.94
            placing = true
            local ok, err = pcall(function()
                for _, list in ipairs({ left, right }) do
                    table.sort(list, function(a, c) return a.turn < c.turn end)
                    local at = list == left and LEFT_FROM or rightFrom
                    for i, e in ipairs(list) do
                        local n, r, shift = i - 1, R, 0
                        if list == left and i > outer then
                            -- half a step along, so the second row sits in the gaps of the first
                            n, r, shift = i - outer - 1, R2, 0.5
                        end
                        local a = math.rad(at) - (n + shift) * step / r
                        if ours then PlaceStud(e.b, e.s, r * math.cos(a), r * math.sin(a), step, map)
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
local GOLD = { 0.86, 0.68, 0.30 }
-- Feedback the game's own pictures gave before they were made see-through:
-- the picture sinks one pixel while the button is held, and a soft copy
-- lights it under the mouse.
local function MicroState(b)
    local m = micro[b]
    if not m then return end
    local down = m.down and K.IsOn()
    m.tex:ClearAllPoints()
    m.tex:SetPoint("CENTER", b, "CENTER", down and 1 or 0, down and -1 or 0)
    m.glow:SetShown(m.over == true and K.IsOn() and m.tex:IsShown())
end
local function MicroMake(b, cell)
    -- the glow is not in the art list: it shows under the mouse only
    local m = { tex = Tex(b, "sheet_menu", "OVERLAY", 5), glow = b:CreateTexture(nil, "OVERLAY", nil, 6), rim = {} }
    m.glow:SetTexture(MEDIA .. "sheet_menu")
    local x, y = (cell - 1) % 4, math.floor((cell - 1) / 4)
    for _, t in ipairs({ m.tex, m.glow }) do t:SetTexCoord(x / 4, (x + 1) / 4, y / 4, (y + 1) / 4) end
    m.glow:SetAllPoints(m.tex)
    m.glow:SetBlendMode("ADD")
    m.glow:SetAlpha(0.35)
    m.glow:Hide()
    -- a dark plate with a thin gold rim, so the grey metal reads on any background
    m.plate = b:CreateTexture(nil, "ARTWORK", nil, 6)
    m.plate:SetColorTexture(0.03, 0.04, 0.07, 0.55)
    art[#art + 1] = m.plate
    for i = 1, 4 do
        local line = b:CreateTexture(nil, "ARTWORK", nil, 7)
        line:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.75)
        m.rim[i] = line
        art[#art + 1] = line
    end
    m.rim[1]:SetPoint("TOPLEFT", m.plate, "TOPLEFT"); m.rim[1]:SetPoint("TOPRIGHT", m.plate, "TOPRIGHT"); m.rim[1]:SetHeight(1)
    m.rim[2]:SetPoint("BOTTOMLEFT", m.plate, "BOTTOMLEFT"); m.rim[2]:SetPoint("BOTTOMRIGHT", m.plate, "BOTTOMRIGHT"); m.rim[2]:SetHeight(1)
    m.rim[3]:SetPoint("TOPLEFT", m.plate, "TOPLEFT"); m.rim[3]:SetPoint("BOTTOMLEFT", m.plate, "BOTTOMLEFT"); m.rim[3]:SetWidth(1)
    m.rim[4]:SetPoint("TOPRIGHT", m.plate, "TOPRIGHT"); m.rim[4]:SetPoint("BOTTOMRIGHT", m.plate, "BOTTOMRIGHT"); m.rim[4]:SetWidth(1)
    micro[b] = m
    if b.HookScript then
        local function On(script, key, value)
            pcall(b.HookScript, b, script, function() m[key] = value; pcall(MicroState, b) end)
        end
        On("OnMouseDown", "down", true); On("OnMouseUp", "down", false)
        On("OnEnter", "over", true); On("OnLeave", "over", false)
        On("OnHide", "down", false)
    end
    return m
end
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
            local m = micro[b]
            if K.IsOn() then
                m = m or MicroMake(b, cell)
                local w, h = ns.Plain(b:GetWidth()), ns.Plain(b:GetHeight())
                local s = math.min(w or 28, h or 28) * 0.92
                local off = ns.Plain(b:IsEnabled()) == false
                m.tex:SetSize(s, s)
                m.tex:SetDesaturated(off)
                m.tex:Show()
                m.plate:ClearAllPoints()
                m.plate:SetPoint("CENTER", b, "CENTER")
                m.plate:SetSize(s + 2, s + 2)
                m.plate:Show()
                for _, line in ipairs(m.rim) do
                    line:SetAlpha(off and 0.35 or 1)
                    line:Show()
                end
                MicroState(b)
                MicroGlyphs(b, 0)
                stats.micro = stats.micro + 1
            elseif m then
                m.tex:Hide(); m.glow:Hide(); m.plate:Hide()
                for _, line in ipairs(m.rim) do line:Hide() end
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
local function Poll(h, key, fn, every)
    local wait = 0
    h:SetScript("OnUpdate", function(_, dt)
        wait = wait - dt
        if wait > 0 then return end
        wait = every or 0.2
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
-- The owner may set a new alpha at any time (EllesmereUI does on hover). A
-- hook on the region's own SetAlpha takes that value over at once: it is
-- remembered, handed to our picture on top (mirror) and the region goes back
-- to 0 in the same call, so the two are never seen together.
local faded = setmetatable({}, { __mode = "k" })
local mirror = setmetatable({}, { __mode = "k" })       -- region -> our picture over it
local alphaHooked = setmetatable({}, { __mode = "k" })
local fading = false
local function AlphaSet(r, value)
    if fading or faded[r] == nil then return end
    local a = ns.Plain(value)
    if type(a) ~= "number" or a <= 0 then return end
    faded[r] = a
    fading = true
    pcall(r.SetAlpha, r, 0)
    fading = false
    local m = mirror[r]
    if m then m:SetAlpha(a) end
end
local function Fade(r)
    if not alphaHooked[r] then
        alphaHooked[r] = true
        pcall(hooksecurefunc, r, "SetAlpha", AlphaSet)
    end
    local a = ns.Plain(r:GetAlpha())
    if not a then return faded[r] or 1 end
    if a > 0 or faded[r] == nil then
        faded[r] = a
        fading = true
        r:SetAlpha(0)
        fading = false
    end
    return faded[r]
end
local function Unfade(r)
    if faded[r] ~= nil then
        local a = faded[r]
        faded[r] = nil
        r:SetAlpha(a)
    end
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
function K.PortraitSettings(store, on, tally)
    local n = 0
    for unit in pairs(UNITS) do
        local t, key = UnitTable(unit), "portrait." .. unit
        if t and on then
            for k, v in pairs(PORTRAIT) do Remember(store, key, t, k); t[k] = v end
            n = n + 1
        elseif t and store[key] then
            local back, kept = GiveBackAll(store, key, t)
            if tally then tally(back, kept) end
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
local locked = setmetatable({}, { __mode = "k" })       -- shield frame -> { tex, bar }
local function FitLock(host)
    local l = locked[host]
    if not l then return end
    local h = ns.Plain(l.bar:GetHeight())
    if not h or h <= 0 then h = 16 end
    if l.h == h then return end
    l.h = h
    l.tex:SetSize(h * 1.5, h * 1.5)
    l.tex:ClearAllPoints()
    l.tex:SetPoint("CENTER", host, "RIGHT", 2, 0)
end
local function CastLocks()
    local names = { "Target", "Focus" }
    for i = 1, 5 do names[#names + 1] = "Boss" .. i end
    for _, n in ipairs(names) do
        local f = rawget(_G, "EllesmereUIUnitFrames_" .. n)
        local bar = f and f.Castbar
        local host = bar and bar._shieldHost
        if host then
            if not locked[host] then
                locked[host] = { tex = Tex(host, "cast_lock", "OVERLAY", 6), bar = bar }
                -- the cast bar can be resized in EllesmereUI's menu: follow it
                if bar.HookScript then pcall(bar.HookScript, bar, "OnSizeChanged", function() pcall(FitLock, host) end) end
            end
            FitLock(host)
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
    mirror[icon] = t           -- an alpha its owner sets goes straight to our picture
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
    end, 0.5)      -- only to find new rows; hover brightness comes through the SetAlpha hook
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
    if ns:InLockdown() then ns:Print("the painted UI can only be switched outside a fight."); return end
    if on then
        if not _G.EllesmereUI then ns:Print("the painted UI needs EllesmereUI, which is not loaded."); return end
        if not K.media and not RegisterMedia() then
            ns:Print("the painted UI could not find EllesmereUI's shared media library."); return
        end
    end
    -- The ornaments are our own textures and do not need EllesmereUI's
    -- settings, so they switch even when the settings pass could not run.
    if on then
        VersionNote()
        local n, failed = K.ApplySettings()
        DB().on = true
        Hook()
        K.Refresh()
        if not n then
            ns:Print(("painted UI ON, ornaments only: %s. EllesmereUI's own settings were not changed. %d buttons framed."):format(tostring(failed), stats.buttons))
        else
            ns:Print(("painted UI ON: %d EllesmereUI settings changed, %d buttons framed. /reload once to finish. Undo with /sb skin off."):format(n, stats.buttons))
            if failed and failed > 0 then
                ns:Print(("Settings that could not be changed and were left as they were: %d."):format(failed))
            end
        end
    else
        local back, kept, left = K.RestoreSettings()
        DB().on = nil
        Hook()
        K.Refresh()
        ns:Print(("painted UI OFF: %d EllesmereUI settings put back. /reload once to finish."):format(back))
        if kept > 0 then ns:Print(("Settings you changed yourself since, left as you set them: %d."):format(kept)) end
        if left > 0 then
            ns:Print(("Saved settings of EllesmereUI parts that are not loaded now: %d. They are kept safe. Type /sb skin off again when those parts are on."):format(left))
        end
    end
end

ns:RegisterModule("uiskin", {
    events = {
        PLAYER_ENTERING_WORLD = function()
            if not K.media then RegisterMedia() end
            if ns.db and ns.cdb then Guard("migrate", Account) end      -- moves an old per-character backup over
            if K.IsOn() then
                VersionNote()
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
        skin = { desc = "the author's painted look on EllesmereUI", usage = "/sb skin [on|off]",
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
