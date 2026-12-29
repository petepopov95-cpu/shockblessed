-------------------------------------------------------------------------------
-- Shockblessed -- Modes.lua
--
-- Scenes. The screen changes with what you are doing: in a fight, mounted,
-- between pulls in a dungeon, in a city, at an inn, out in the world. Each
-- scene is a "mode" and says for every part of the interface whether it is
-- shown, dimmed or hidden. In a fight only the parts worth looking at stay:
-- your own and your target's health, the nameplates, and what Shockblessed
-- draws (the cooldown container, the seal effects, the proc icons).
--
--   * a hidden part comes back while the pointer rests on it, so the action
--     bars can still be clicked
--   * holding the peek key (Alt) shows everything
--   * the chat is hidden in a fight; a line from the raid or party leader, or
--     a whisper, is shown alone for ten seconds where the chat was
--   * /sb modes opens the table of what each mode shows
--
-- What this client lets an addon do in a fight (read in the game's own
-- interface source, branch "forever", not yet seen in play):
--   * SetAlpha is not a protected call, so fading another addon's frame is
--     allowed; Show, Hide, SetPoint and EnableMouse are protected and never
--     used here
--   * chat text and its sender are secret while chat is locked down: the
--     leader's line never reads, compares or joins them, it only hands them
--     to SetText
-- EllesmereUI is never edited. Its frames are faded from here by name. Its
-- chat fades itself every frame, so for the chat its own visibility switch
-- is used (set while a mode hides the chat, put back after and on logout).
-------------------------------------------------------------------------------
local _, ns = ...

local M = {}
ns.Modes = M

local MODES = {
    { key = "combat",   text = "In a fight" },
    { key = "mounted",  text = "Mounted" },
    { key = "instance", text = "Between pulls" },
    { key = "city",     text = "City" },
    { key = "inn",      text = "Inn" },
    { key = "world",    text = "World" },
}
M.MODES = MODES
local MODE_TEXT = {}
for _, m in ipairs(MODES) do MODE_TEXT[m.key] = m.text end

-- The parts of the interface. `frames`: global names; a name ending in * is
-- a prefix (every global frame whose name starts with it). A frame that does
-- not exist is skipped. `view`: what a mode does with it when you have not
-- chosen; a mode left out means "show".
local ELEMENTS = {
    { key = "bars", text = "Action bars",
        frames = { "EABBar_*", "MainMenuBar", "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight",
            "MultiBarRight", "MultiBarLeft", "MultiBar5", "MultiBar6", "MultiBar7", "StanceBar", "PetActionBar" },
        view = { combat = "hide", mounted = "hide" } },
    { key = "cast", text = "Cast bar",
        frames = { "ERB_CastBarFrame", "PlayerCastingBarFrame", "CastingBarFrame" },
        view = { mounted = "hide" } },                 -- kept in a fight (the author, 29 Dec)
    { key = "swing", text = "Swing and global cooldown bars",
        frames = { "ERB_SwingTimerFrame", "ERB_GCDBarFrame" },
        view = { combat = "hide", mounted = "hide" } },
    { key = "player", text = "Your health",
        frames = { "EllesmereUIUnitFrames_Player", "PlayerFrame", "EllesmereUIResourceBarsFrame" },
        view = { mounted = "dim" } },
    { key = "target", text = "Target",
        frames = { "EllesmereUIUnitFrames_Target", "EllesmereUIUnitFrames_TargetTarget", "TargetFrame" },
        view = {} },
    { key = "focus", text = "Focus, pet and boss frames",
        frames = { "EllesmereUIUnitFrames_Focus", "EllesmereUIUnitFrames_FocusTarget", "EllesmereUIUnitFrames_Pet",
            "EllesmereUIUnitFrames_Boss*", "FocusFrame", "PetFrame" },
        view = { mounted = "hide" } },
    { key = "group", text = "Party and raid frames",
        frames = { "EllesmereUIRaidFrameContainer", "ERFPartyHeader", "ERFFlatHeader", "ERFGroupHeader*", "ERFPetHeader",
            "ERF_PlayerGroup", "CompactRaidFrameContainer", "CompactPartyFrame", "PartyFrame" },
        view = { combat = "dim", mounted = "dim" } },
    { key = "buffs", text = "Buffs and debuffs",
        frames = { "EllesmereUIPlayerAuraBars_*", "BuffFrame", "DebuffFrame" },
        view = { combat = "hide", mounted = "hide" } },
    { key = "chat", text = "Chat", chat = true,
        frames = { "ChatFrame*", "GeneralDockManager", "ChatFrameMenuButton", "ChatFrameChannelButton",
            "QuickJoinToastButton", "ChatFrameToggleVoiceDeafenButton", "ChatFrameToggleVoiceMuteButton" },
        view = { combat = "hide" } },
    { key = "minimap", text = "Minimap",
        frames = { "MinimapCluster", "Minimap" },
        view = { combat = "hide" } },
    { key = "tracker", text = "Quest list",
        frames = { "ObjectiveTrackerFrame", "EUI_CustomQuestTracker", "EllesmereUIQTBackground", "QuestWatchFrame", "WatchFrame" },
        view = { combat = "hide", instance = "hide", mounted = "dim" } },
    { key = "meters", text = "Damage meters",
        frames = { "EllesmereUIDMFrame*", "DetailsBaseFrame*", "DetailsRowFrame*" },
        view = { mounted = "hide", city = "hide", inn = "hide" } },      -- kept in a fight (the author, 29 Dec)
    { key = "menu", text = "Menu and bags",
        frames = { "EllesmereUIMicroMenu", "MicroMenuContainer", "MicroMenu", "BagsBar", "MainMenuBarBackpackButton" },
        view = { combat = "hide", mounted = "hide", instance = "dim" } },
    { key = "databars", text = "Experience and info bars",
        frames = { "EllesmereUIDataBarsBar*", "MainStatusTrackingBarContainer", "StatusTrackingBarManager", "MainMenuExpBar" },
        view = { combat = "hide", mounted = "hide", instance = "hide" } },
    { key = "own", text = "Shockblessed stats and tracker",
        frames = { "ShockblessedStats", "ShockblessedTracker" },
        view = { combat = "hide", mounted = "hide" } },
    { key = "other", text = "Guide and other addons", extra = true,
        frames = { "RXPFrame", "LayerSwapMini" },
        view = { combat = "hide", instance = "hide" } },
}
M.ELEMENTS = ELEMENTS
local BY_KEY = {}
for _, el in ipairs(ELEMENTS) do BY_KEY[el.key] = el end

local VALUES = { "show", "dim", "hide" }
local VALUE_TEXT = { show = "Shown", dim = "Dimmed", hide = "Hidden" }
local PEEKS = { ALT = "IsAltKeyDown", CTRL = "IsControlKeyDown", SHIFT = "IsShiftKeyDown" }

local DEFAULTS = {
    enabled = true,
    reveal = true,        -- a hidden part comes back while the pointer rests on it
    leader = true,        -- the leader's line while the chat is hidden
    whispers = true,      -- whispers count as important too
    seconds = 10,         -- how long a line stays
    linger = 4,           -- seconds the fight mode stays after the fight
    peek = "ALT",         -- "ALT", "CTRL", "SHIFT" or "OFF"
    dim = 0.5,
    view = {},            -- [mode][part] = "show" | "dim" | "hide": your own choices
    extra = {},           -- frame names you added to "Guide and other addons"
    keep = {},            -- frame names that never fade (one button of a hidden bar, say)
    move = true,          -- frames with a fight place go there when a fight starts
    places = {},          -- [frame name] = { x, y }: the middle of the frame in a fight, or false: stays put
}

local FADE_OUT, FADE_IN = 0.35, 0.2
local POLL = 0.1
local PEEK_HOLD = 0.2               -- the key must be held this long
local REVEAL_AFTER, REVEAL_KEEP = 0.15, 0.5

local driver                        -- the frame whose OnUpdate does everything
local fighting, lingerUntil = false, 0
local scene, preview, previewUntil = "world", nil, 0
local peeking, peekSince = false, nil
local typing = false
local chatRoute = "not used yet"    -- "EllesmereUI" or "alpha"
local chatHidden = false            -- a mode is hiding the chat right now
local errors, stopped = 0, false
local lastResolve = -100
local panel

local function DB() return ns.db.modes end

-------------------------------------------------------------------------------
-- Which frames
-------------------------------------------------------------------------------
local function Fadable(f)
    if type(f) ~= "table" or type(f.SetAlpha) ~= "function" or type(f.GetAlpha) ~= "function" then return false end
    if type(f.IsForbidden) == "function" then
        local ok, no = pcall(f.IsForbidden, f)
        if not ok or no then return false end
    end
    return true
end

-- One pass over the global table for every prefix asked for. It is long (a
-- client with many addons has a great many globals), so it runs only when
-- asked: after a loading screen and when the table of modes is opened.
local function ByPrefix(prefixes)
    local found, heads = {}, {}
    for prefix in pairs(prefixes) do heads[prefix:sub(1, 2)] = true end
    if not next(heads) then return found end
    for name, f in pairs(_G) do
        if type(name) == "string" and type(f) == "table" and heads[name:sub(1, 2)] then
            for prefix in pairs(prefixes) do
                if name:sub(1, #prefix) == prefix then
                    local ok, yes = pcall(Fadable, f)
                    if ok and yes then
                        found[prefix] = found[prefix] or {}
                        table.insert(found[prefix], f)
                    end
                end
            end
        end
    end
    return found
end

local function HasAncestorIn(f, set)
    local p = f
    for _ = 1, 12 do
        local ok, parent = pcall(p.GetParent, p)
        if not ok or type(parent) ~= "table" then return false end
        if set[parent] then return true end
        p = parent
    end
    return false
end

local Release

-- Finds the frames of every part. Out of a fight only (new frames do not
-- appear in one, and the pass over the global table is not free).
local byPrefix, wantScan = {}, true
local apart = {}                    -- kept frames told to ignore the alpha of what they sit in
local function Resolve()
    lastResolve = GetTime()
    -- frames the author pinned: never in a list, and free of their parent's fading
    local keep = {}
    for name in pairs(DB().keep or {}) do
        local f = rawget(_G, name)
        if Fadable(f) then keep[f] = true end
    end
    local all = {}
    if wantScan then
        wantScan = false
        local prefixes = {}
        for _, el in ipairs(ELEMENTS) do
            for _, name in ipairs(el.frames) do
                if name:sub(-1) == "*" then prefixes[name:sub(1, -2)] = true end
            end
        end
        local ok, found = pcall(ByPrefix, prefixes)
        if ok then byPrefix = found else ns:Diag("modes.scan", tostring(found)) end
    end
    for _, el in ipairs(ELEMENTS) do
        local set, list = {}, {}
        local function Add(f)
            if Fadable(f) and not set[f] and not keep[f] then set[f] = true; all[f] = true; list[#list + 1] = f end
        end
        local names = el.frames
        if el.extra then
            names = {}
            for _, n in ipairs(el.frames) do names[#names + 1] = n end
            for n in pairs(DB().extra or {}) do names[#names + 1] = n end
        end
        for _, name in ipairs(names) do
            if name:sub(-1) == "*" then
                for _, f in ipairs(byPrefix[name:sub(1, -2)] or {}) do Add(f) end
            else
                Add(rawget(_G, name))
            end
        end
        -- a frame inside another one of the same part fades with it already
        local top = {}
        for _, f in ipairs(list) do
            if not HasAncestorIn(f, set) then top[#top + 1] = f end
        end
        -- let go of frames that are no longer listed
        if el.saved then
            local keep = {}
            for _, f in ipairs(top) do keep[f] = true end
            for f, a in pairs(el.saved) do
                if not keep[f] then pcall(f.SetAlpha, f, a); el.saved[f] = nil end
            end
        end
        el.list = top
        el.saved = el.saved or {}
        el.cur = el.cur or 1
        el.goal = el.goal or 1
    end
    -- A pinned frame inside a faded one (a button of a bar) would fade with it:
    -- it is told to ignore its parent's alpha. Out of a fight only, like all of this.
    for f in pairs(keep) do
        if not apart[f] and type(f.SetIgnoreParentAlpha) == "function" and HasAncestorIn(f, all) then
            if pcall(f.SetIgnoreParentAlpha, f, true) then apart[f] = true end
        end
    end
    for f in pairs(apart) do
        if not keep[f] then
            pcall(f.SetIgnoreParentAlpha, f, false)
            apart[f] = nil
        end
    end
end

-------------------------------------------------------------------------------
-- Fading
-------------------------------------------------------------------------------
local function ReadAlpha(f)
    local ok, a = pcall(f.GetAlpha, f)
    a = ok and ns.Plain(a) or nil
    if type(a) ~= "number" then return 1 end
    return a
end

local euiAsked = false
-- EllesmereUI is asked to put its own visibility back (once, a moment later)
local function AskEllesmere()
    if euiAsked then return end
    euiAsked = true
    C_Timer.After(0.05, function()
        euiAsked = false
        local EUI = rawget(_G, "EllesmereUI")
        if type(EUI) == "table" and type(EUI.RequestVisibilityUpdate) == "function" then
            pcall(EUI.RequestVisibilityUpdate)
        end
    end)
end

-- Gives a part back: every frame gets the alpha it had when we took it.
Release = function(el)
    if not el.holding then return end
    el.holding = false
    for f, a in pairs(el.saved) do
        pcall(f.SetAlpha, f, a)
        el.saved[f] = nil
    end
    AskEllesmere()
end

local function Paint(el)
    local cur, saved = el.cur, el.saved
    for i = 1, #el.list do
        local f = el.list[i]
        local a = saved[f]
        if a == nil then
            a = ReadAlpha(f)
            saved[f] = a
        end
        f:SetAlpha(a * cur)
    end
end

-- Every frame of the game: move each part towards its goal and write it.
-- A part that is fully shown is not touched at all.
local function Fade(dt)
    for _, el in ipairs(ELEMENTS) do
        local goal = el.revealed and 1 or el.goal
        if el.list and (el.holding or goal < 1) then
            local cur = el.cur
            if cur < goal then cur = math.min(goal, cur + dt / FADE_IN)
            elseif cur > goal then cur = math.max(goal, cur - dt / FADE_OUT) end
            el.cur = cur
            if cur >= 1 and goal >= 1 then
                Release(el)
            else
                el.holding = true
                if not pcall(Paint, el) then el.broken = (el.broken or 0) + 1 end
            end
        end
    end
end

local function ReleaseAll()
    for _, el in ipairs(ELEMENTS) do
        el.goal, el.cur, el.revealed = 1, 1, nil
        if el.list then Release(el) end
    end
end

-------------------------------------------------------------------------------
-- The chat, through EllesmereUI's own switch when it runs the chat
-------------------------------------------------------------------------------
local function EllesmereChat()
    local d = rawget(_G, "_ECHAT_DB")
    local cfg = type(d) == "table" and type(d.profile) == "table" and d.profile.chat
    if type(cfg) ~= "table" or cfg.enabled == false then return nil end
    local EUI = rawget(_G, "EllesmereUI")
    if type(EUI) ~= "table" or type(EUI.RequestVisibilityUpdate) ~= "function"
        or type(EUI.VisOverrideValue) ~= "function" then return nil end
    return cfg
end

local chatHeld = {}                 -- EllesmereUI chat settings table -> the override it had (false: none)

-- Every table we changed gets its own value back (a profile may have been
-- switched while the chat was hidden). Returns true when something changed.
local function PutChatBack(cfg)
    local db = DB()
    local changed = false
    for t, was in pairs(chatHeld) do
        if t.visibilityOverride == "never" then
            t.visibilityOverride = was or nil
            changed = true
        end
        chatHeld[t] = nil
    end
    if db.chatWas ~= nil then
        -- a note left by a session that ended before it could tidy up
        if not changed and cfg and cfg.visibilityOverride == "never" then
            cfg.visibilityOverride = db.chatWas or nil
            changed = true
        end
        db.chatWas = nil
    end
    return changed
end

-- hide = true: EllesmereUI hides the chat (and lets clicks through it).
-- Returns true when EllesmereUI runs the chat, false when it must be faded here.
local function ChatSwitch(hide)
    local cfg = EllesmereChat()
    local changed = false
    if hide and cfg then
        if cfg.visibilityOverride ~= "never" then
            chatHeld[cfg] = cfg.visibilityOverride or false
            DB().chatWas = chatHeld[cfg]
            cfg.visibilityOverride = "never"
            changed = true
        end
    else
        if next(chatHeld) or DB().chatWas ~= nil then changed = PutChatBack(cfg) end
        -- Seen live (29 Dec): the chat stayed hidden for good, with nothing of
        -- ours remembered. However a "never" got left behind (EllesmereUI keeps
        -- copies of its settings in profiles), no mode is hiding the chat now,
        -- so it is taken off. While Modes is on, "never" on the chat is ours.
        if cfg and cfg.visibilityOverride == "never" and DB().enabled then
            cfg.visibilityOverride = nil
            changed = true
            ns:Diag("modes.chatStray", "a left-over hidden chat was put back")
        end
    end
    if changed then
        local EUI = rawget(_G, "EllesmereUI")
        if type(EUI) == "table" and type(EUI.RequestVisibilityUpdate) == "function" then
            pcall(EUI.RequestVisibilityUpdate)
        end
    end
    return cfg ~= nil
end

local function Typing()
    local get = rawget(_G, "ChatEdit_GetActiveWindow")
    if type(get) ~= "function" then
        local util = rawget(_G, "ChatFrameUtil")
        get = type(util) == "table" and util.GetActiveWindow or nil
    end
    if type(get) ~= "function" then return false end
    local ok, box = pcall(get)
    return ok and box ~= nil and box ~= false
end

-------------------------------------------------------------------------------
-- Which mode
-------------------------------------------------------------------------------
local CITY = {
    ["Stormwind City"] = true, ["Stormwind"] = true, ["Ironforge"] = true, ["Darnassus"] = true,
    ["Orgrimmar"] = true, ["Thunder Bluff"] = true, ["Undercity"] = true,
    ["Shattrath City"] = true, ["The Exodar"] = true, ["Silvermoon City"] = true, ["Dalaran"] = true,
}
local CITY_MAP = {
    [1453] = true, [1455] = true, [1457] = true, [1454] = true, [1456] = true, [1458] = true,
    [84] = true, [87] = true, [89] = true, [85] = true, [88] = true, [90] = true,
}

local function InCity()
    local ok, zone = pcall(GetRealZoneText)
    zone = ok and ns.Plain(zone) or nil
    if zone and CITY[zone] then return true end
    local okM, map = pcall(function() return C_Map.GetBestMapForUnit("player") end)
    map = okM and ns.Plain(map) or nil
    return map ~= nil and CITY_MAP[map] == true
end

local function Yes(fn, ...)
    if type(fn) ~= "function" then return false end
    local ok, v = pcall(fn, ...)
    return ok and ns.Plain(v) == true
end

local function Scene()
    if fighting or GetTime() < lingerUntil then return "combat" end
    if Yes(IsMounted) or Yes(UnitOnTaxi, "player") then return "mounted" end
    local ok, inside, kind = pcall(IsInInstance)
    if ok and ns.Plain(inside) == true then
        kind = ns.Plain(kind)
        if kind == "party" or kind == "raid" or kind == "scenario" then return "instance" end
    end
    if InCity() then return "city" end
    if Yes(IsResting) then return "inn" end
    return "world"
end

function M.View(mode, key)
    local own = DB().view[mode]
    local v = own and own[key]
    if v == "show" or v == "dim" or v == "hide" then return v end
    local el = BY_KEY[key]
    return el and el.view[mode] or "show"
end

local function Peeking(now)
    local held = PEEKS[DB().peek]
    if not held or not Yes(rawget(_G, held)) then
        peekSince = nil
        return false
    end
    peekSince = peekSince or now
    return now - peekSince >= PEEK_HOLD
end

-------------------------------------------------------------------------------
-- Fight places (the author, 29 Dec: "when we go to combat can we dynamically
-- move as we change mode? put the char HP on much more left where the chat is
-- now and same for target etc"). Moving a unit frame is refused once a fight
-- is on, so it is done in the instant the fight is announced
-- (PLAYER_REGEN_DISABLED, when the client still allows it) and undone after.
-- Nothing is written into the other addon's settings: only the frame's anchor
-- changes, and a reload puts it where its own addon keeps it.
-------------------------------------------------------------------------------
local PLACED = {
    { name = "EllesmereUIUnitFrames_Player", text = "You" },
    { name = "EllesmereUIUnitFrames_Target", text = "Target" },
    { name = "EllesmereUIUnitFrames_TargetTarget", text = "Target's target" },
}
local moved, arranging = false, false
local home = {}                     -- frame -> its own anchors, while it is at its fight place
local handles = {}
local moveNote = "not tried yet"

local function Ratio(f)
    local a, b = UIParent:GetEffectiveScale(), f:GetEffectiveScale()
    if type(a) ~= "number" or type(b) ~= "number" or b <= 0 then return 1 end
    return a / b
end

-- the names that have a fight place: the three above and any the author added
local function PlacedNames()
    local out, seen = {}, {}
    for _, p in ipairs(PLACED) do out[#out + 1] = p.name; seen[p.name] = true end
    for name in pairs(DB().places) do
        if not seen[name] then out[#out + 1] = name end
    end
    return out
end

-- Where a frame goes when the author has not chosen: the chat's own rectangle.
local function DefaultPlace(name)
    local w, h = UIParent:GetWidth() or 1920, UIParent:GetHeight() or 1080
    local left, bottom, cw, ch = w * 0.06, h * 0.03, w * 0.21, h * 0.52
    local chat = rawget(_G, "ChatFrame1")
    if chat and chat.GetLeft and chat:GetLeft() and chat:GetBottom() and (chat:GetWidth() or 0) > 50 then
        local k = 1 / Ratio(chat)
        left, bottom, cw, ch = chat:GetLeft() * k, chat:GetBottom() * k, chat:GetWidth() * k, chat:GetHeight() * k
    end
    local x, y = left + cw * 0.55, bottom + ch * 0.62
    if name == PLACED[1].name then return x, y end
    if name == PLACED[2].name then return x, y - 78 end
    if name == PLACED[3].name then return x, y - 140 end
    return nil
end

local function PlaceOf(name)
    local own = DB().places[name]
    if own == false then return nil end
    if type(own) == "table" and tonumber(own[1]) and tonumber(own[2]) then return own[1], own[2] end
    return DefaultPlace(name)
end

local function SendTo(f, x, y)
    local k = Ratio(f)
    f:ClearAllPoints()
    f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x * k, y * k)
end

-- to = true: every placed frame to its fight place; false: back where its addon had it
local function Move(to)
    if InCombatLockdown() then moveNote = "refused: the fight was already on"; return false end
    local n = 0
    for _, name in ipairs(PlacedNames()) do
        local f = rawget(_G, name)
        if Fadable(f) and f.SetPoint and f.GetPoint then
            local ok, err = pcall(function()
                if to then
                    local x, y = PlaceOf(name)
                    if not x then return end
                    if not home[f] then
                        local pts = {}
                        for i = 1, f:GetNumPoints() or 0 do pts[i] = { f:GetPoint(i) } end
                        if #pts == 0 then return end
                        home[f] = pts
                    end
                    SendTo(f, x, y)
                    n = n + 1
                elseif home[f] then
                    f:ClearAllPoints()
                    for _, pt in ipairs(home[f]) do f:SetPoint(pt[1], pt[2], pt[3], pt[4], pt[5]) end
                    home[f] = nil
                    n = n + 1
                end
            end)
            if not ok then ns:Diag("modes.move.error", name .. ": " .. tostring(err)) end
        end
    end
    moved = to
    moveNote = (to and "moved " or "put back ") .. n
    ns:Diag("modes.move", moveNote)
    return true
end

-- Arranging: a handle over each placed frame, dragged to where it should be in a fight.
local function Handle(name)
    local h = handles[name]
    if h then return h end
    h = CreateFrame("Frame", nil, UIParent)
    h:SetFrameStrata("DIALOG")
    h:SetMovable(true); h:EnableMouse(true); h:SetClampedToScreen(true)
    h:RegisterForDrag("LeftButton")
    h.bg = h:CreateTexture(nil, "BACKGROUND"); h.bg:SetAllPoints(); h.bg:SetColorTexture(0.2, 0.6, 1, 0.35)
    h.text = h:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall"); h.text:SetPoint("CENTER")
    h.Dropped = function(self)
        self:StopMovingOrSizing()
        local x, y = self:GetCenter()
        if not x then return end
        DB().places[name] = { math.floor(x + 0.5), math.floor(y + 0.5) }
        local f = rawget(_G, name)
        if f and home[f] and not InCombatLockdown() then pcall(SendTo, f, x, y) end
    end
    h:SetScript("OnDragStart", function(self) self:StartMoving() end)
    h:SetScript("OnDragStop", h.Dropped)
    handles[name] = h
    return h
end

local function Arrange(on)
    if on and InCombatLockdown() then return false end
    arranging = on and true or false
    if arranging and not moved then Move(true) end
    for _, name in ipairs(PlacedNames()) do
        local f = rawget(_G, name)
        local x, y = PlaceOf(name)
        if arranging and x and Fadable(f) then
            local h, k = Handle(name), 1 / Ratio(f)
            h:SetSize(math.max(60, (f:GetWidth() or 100) * k), math.max(24, (f:GetHeight() or 40) * k))
            h:ClearAllPoints(); h:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
            local text = name
            for _, p in ipairs(PLACED) do if p.name == name then text = p.text end end
            h.text:SetText(text .. ": drag")
            h:Show()
        elseif handles[name] then
            handles[name]:Hide()
        end
    end
    return true
end

-- Decides the mode and what every part should be. Cheap; runs ten times a
-- second and at once on the events that matter.
local function Evaluate()
    local db = DB()
    local now = GetTime()
    if preview and now > previewUntil then preview = nil end
    local was = scene
    scene = preview or Scene()
    peeking = Peeking(now)
    typing = Typing()
    local on = db.enabled and not stopped
    local dim = math.max(0.15, math.min(0.9, tonumber(db.dim) or 0.5))
    for _, el in ipairs(ELEMENTS) do
        local v = (on and not peeking) and M.View(scene, el.key) or "show"
        if el.chat then
            if v == "dim" then v = "show" end              -- the chat is shown or hidden, nothing between
            if typing then v = "show" end
            local hide = v == "hide"
            local eui = ChatSwitch(hide)
            chatRoute = eui and "EllesmereUI" or "alpha"
            chatHidden = hide
            if eui then v = "show" end                     -- EllesmereUI does the fading
        end
        el.goal = v == "hide" and 0 or v == "dim" and dim or 1
    end
    if arranging and InCombatLockdown() then
        arranging = false
        for _, h in pairs(handles) do h:Hide() end           -- our own frames: allowed in a fight
    end
    local want = (on and db.move ~= false and scene == "combat") or arranging
    if want ~= moved and not InCombatLockdown() then Move(want) end
    if was ~= scene and panel and panel:IsShown() then panel.Refresh() end
end

-------------------------------------------------------------------------------
-- A hidden part under the pointer comes back
-------------------------------------------------------------------------------
local function UnderPointer()
    local hit = {}
    local get = rawget(_G, "GetMouseFoci")
    if type(get) ~= "function" then return hit end
    local ok, foci = pcall(get)
    if not ok or type(foci) ~= "table" then return hit end
    for _, f in ipairs(foci) do
        local p = f
        for _ = 1, 12 do
            if type(p) ~= "table" then break end
            hit[p] = true
            local okP, parent = pcall(p.GetParent, p)
            if not okP then break end
            p = parent
        end
    end
    return hit
end

local function Over(el, hit)
    for i = 1, #el.list do
        local f = el.list[i]
        if hit[f] then return true end
        local ok, over = pcall(f.IsMouseOver, f)
        if ok and ns.Plain(over) == true then
            local okV, vis = pcall(f.IsVisible, f)
            if okV and ns.Plain(vis) == true then return true end
        end
    end
    return false
end

local function Reveal(now)
    local want = DB().reveal and DB().enabled and not stopped
    local hit
    for _, el in ipairs(ELEMENTS) do
        if want and el.list and el.goal < 1 then
            hit = hit or select(2, pcall(UnderPointer))
            if type(hit) ~= "table" then hit = {} end
            if Over(el, hit) then
                el.overSince = el.overSince or now
                el.overLast = now
                if now - el.overSince >= REVEAL_AFTER then el.revealed = true end
            else
                el.overSince = nil
                if el.revealed and now - (el.overLast or 0) > REVEAL_KEEP then el.revealed = nil end
            end
        else
            el.revealed, el.overSince = nil, nil
        end
    end
end

-------------------------------------------------------------------------------
-- The leader's line
-------------------------------------------------------------------------------
local KINDS = {
    CHAT_MSG_RAID_LEADER = { "Raid leader", 1.00, 0.28, 0.04 },
    CHAT_MSG_PARTY_LEADER = { "Party leader", 0.46, 0.78, 1.00 },
    CHAT_MSG_INSTANCE_CHAT_LEADER = { "Group leader", 1.00, 0.50, 0.00 },
    CHAT_MSG_WHISPER = { "Whisper", 1.00, 0.50, 1.00, whisper = true },
    CHAT_MSG_BN_WHISPER = { "Whisper", 0.00, 1.00, 0.96, whisper = true },
}
local LINE_W, LINE_H, LINES = 460, 46, 3
local lineBox, lines, lineOrder = nil, {}, {}

local function BuildLines()
    local T = ns.Theme
    lineBox = CreateFrame("Frame", "ShockblessedLeaderLine", UIParent)
    lineBox:SetSize(LINE_W, LINE_H * LINES)
    lineBox:SetFrameStrata("MEDIUM")
    lineBox:EnableMouse(false)
    local chat = rawget(_G, "ChatFrame1")
    local placed = false
    if type(chat) == "table" and chat.GetLeft then
        local ok, left = pcall(chat.GetLeft, chat)
        if ok and ns.Plain(left) then
            placed = pcall(lineBox.SetPoint, lineBox, "BOTTOMLEFT", chat, "BOTTOMLEFT", 0, 6)
        end
    end
    if not placed then lineBox:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 36, 150) end
    for i = 1, LINES do
        local row = CreateFrame("Frame", nil, lineBox)
        row:SetSize(LINE_W, LINE_H - 4)
        row:EnableMouse(false)
        local bg = row:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0, 0, 0, 1)
        if bg.SetGradient and CreateColor then
            pcall(bg.SetGradient, bg, "HORIZONTAL", CreateColor(0, 0, 0, 0.55), CreateColor(0, 0, 0, 0))
        else
            bg:SetAlpha(0.35)
        end
        local bar = row:CreateTexture(nil, "ARTWORK")
        bar:SetPoint("TOPLEFT", 0, 0)
        bar:SetPoint("BOTTOMLEFT", 0, 0)
        bar:SetWidth(3)
        row.bar = bar
        row.label = T.Text(row, "small")
        row.label:SetPoint("TOPLEFT", 10, -4)
        row.name = T.Text(row, "small")
        row.name:SetPoint("LEFT", row.label, "RIGHT", 6, 0)      -- by anchor: nothing is measured
        row.name:SetWidth(240)
        row.msg = T.Text(row, "name", nil, true)
        row.msg:SetPoint("TOPLEFT", 10, -18)
        row.msg:SetWidth(LINE_W - 20)
        row.msg:SetHeight(26)
        row.msg:SetJustifyV("TOP")
        if row.msg.SetMaxLines then row.msg:SetMaxLines(2) end
        row.msg:SetTextColor(1, 1, 1)
        row:SetAlpha(0)
        row.till = 0
        lines[i], lineOrder[i] = row, row
    end
end

-- newest at the bottom; the frames change places, their texts are never read
local function PlaceLines()
    for i, row in ipairs(lineOrder) do
        row:ClearAllPoints()
        row:SetPoint("BOTTOMLEFT", lineBox, "BOTTOMLEFT", 0, (i - 1) * LINE_H)
    end
end

function M.ShowLine(kind, text, sender)
    if not lineBox then BuildLines() end
    local row = table.remove(lineOrder)             -- the oldest
    table.insert(lineOrder, 1, row)
    PlaceLines()
    row.label:SetText(kind[1])
    row.label:SetTextColor(1, 0.82, 0.2)
    row.bar:SetColorTexture(kind[2], kind[3], kind[4], 0.9)
    row.name:SetTextColor(kind[2], kind[3], kind[4])
    if sender ~= nil and not ns.IsSecret(sender) and type(sender) == "string" then
        sender = sender:gsub("%-.*$", "")           -- without the realm
    end
    if not pcall(row.name.SetText, row.name, sender) then row.name:SetText("") end
    if not pcall(row.msg.SetText, row.msg, text) then row.msg:SetText("(a message the game will not show here)") end
    row.till = GetTime() + math.max(3, tonumber(DB().seconds) or 10)
    row:SetAlpha(1)
end

local function FadeLines(now)
    if not lineBox then return end
    for _, row in ipairs(lines) do
        if row.till > 0 then
            local left = row.till - now
            if left <= 0 then
                row:SetAlpha(0)
                row.till = 0
            elseif left < 0.8 then
                row:SetAlpha(left / 0.8)
            end
        end
    end
end

local function OnChat(event, text, sender)
    local kind = KINDS[event]
    local db = ns.db and DB()
    if not kind or not db or not db.enabled or not db.leader or stopped then return end
    if kind.whisper and not db.whispers then return end
    if not chatHidden then return end               -- the chat itself is there to read
    local ok, err = pcall(M.ShowLine, kind, text, sender)
    if not ok then ns:Diag("modes.line", tostring(err)) end
end

-------------------------------------------------------------------------------
-- The driver
-------------------------------------------------------------------------------
local function Stop(err)
    stopped = true
    ns:Diag("modes.stopped", tostring(err))
    pcall(ReleaseAll)
    pcall(ChatSwitch, false)
    pcall(Move, false)
end

local sincePoll = 0
local function Tick(_, dt)
    if stopped then return end
    local ok, err = true, nil
    sincePoll = sincePoll + dt
    if sincePoll >= POLL then
        sincePoll = 0
        local now = GetTime()
        if not InCombatLockdown() and now - lastResolve > 5 then
            ok, err = pcall(Resolve)
        end
        if ok then ok, err = pcall(Evaluate) end
        if ok then ok, err = pcall(Reveal, now) end
        if ok then ok, err = pcall(FadeLines, now) end
    end
    if ok then ok, err = pcall(Fade, dt) end
    if not ok then
        errors = errors + 1
        ns:Diag("modes.error", tostring(err))
        if errors >= 20 then Stop(err) end       -- never fight a client that says no
    end
end

local function Now()
    if not driver or stopped then return end
    local ok, err = pcall(Evaluate)
    if not ok then ns:Diag("modes.error", tostring(err)) end
end

local function Start()
    if driver then return end
    fighting = InCombatLockdown() and true or false
    pcall(Resolve)
    driver = CreateFrame("Frame", "ShockblessedModes", UIParent)
    driver:SetScript("OnUpdate", Tick)
    Now()
end

-------------------------------------------------------------------------------
-- The table of what each mode shows
-------------------------------------------------------------------------------
local LABEL_W, CELL_W, ROW_H = 210, 92, 24
local VALUE_COLOR = { show = { 0.62, 0.66, 0.66 }, dim = { 1, 0.78, 0.3 }, hide = { 1, 0.42, 0.36 } }

local function BuildPanel()
    local T = ns.Theme
    local width = 16 + LABEL_W + #MODES * (CELL_W + 4) + 12
    panel = CreateFrame("Frame", "ShockblessedModesPanel", UIParent)
    panel:SetWidth(width)
    T.Strata(panel, "flyout")
    panel:SetPoint("CENTER", 0, 40)
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:SetMovable(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", panel.StartMoving)
    panel:SetScript("OnDragStop", panel.StopMovingOrSizing)
    T.FloatFrame(panel, 0.94)
    table.insert(UISpecialFrames, "ShockblessedModesPanel")      -- Escape closes it

    local title = T.Text(panel, "title")
    title:SetPoint("TOPLEFT", 16, -12)
    title:SetText("Modes")
    local nowText = T.Text(panel, "meta")
    nowText:SetPoint("LEFT", title, "RIGHT", 12, -2)
    nowText:SetWidth(width - 200)
    local close = T.Button(panel, "Close", "secondary", 70, function() panel:Hide() end, 22)
    close:SetPoint("TOPRIGHT", -12, -10)

    local refresh = {}
    local function Opt(key) return function() return DB()[key] end end
    local function Put(key) return function(v) ns:SetOption("modes." .. key, v) end end
    local checks = {
        T.Check(panel, "Change the screen with the scene", Opt("enabled"), Put("enabled"),
            "Off: nothing is hidden or dimmed, everything is as it was before."),
        T.Check(panel, "Bring a hidden part back while the pointer is on it", Opt("reveal"), Put("reveal"),
            "So the action bars can still be clicked in a fight. Off: a hidden part stays hidden, but still takes the mouse."),
        T.Check(panel, "In a fight, show a line from the leader or a whisper for ten seconds", Opt("leader"), Put("leader"),
            "Only while the chat is hidden. Raid warnings and boss shouts are shown by the game itself."),
    }
    local y = T.Stack(panel, checks, 16, -44, 2)
    local peek = T.Choice(panel, "Hold to see everything", {
        { value = "ALT", text = "Alt" }, { value = "CTRL", text = "Ctrl" }, { value = "SHIFT", text = "Shift" }, { value = "OFF", text = "Off" },
    }, Opt("peek"), Put("peek"), nil, width - 32)
    peek:SetPoint("TOPLEFT", 16, y - 2)
    y = y - 2 - peek:GetHeight() - 10
    for _, c in ipairs(checks) do refresh[#refresh + 1] = c end
    refresh[#refresh + 1] = peek

    -- the heads: click one to look at that mode for a while
    local heads = {}
    for i, mode in ipairs(MODES) do
        local b = T.Button(panel, mode.text, "secondary", CELL_W, function()
            if preview == mode.key then preview = nil else preview, previewUntil = mode.key, GetTime() + 20 end
            Now()
            panel.Refresh()
        end, 22)
        b:SetPoint("TOPLEFT", 16 + LABEL_W + (i - 1) * (CELL_W + 4), y)
        T.Tip(b, mode.text, "Click to see this mode for 20 seconds. Click again to stop.")
        heads[i] = b
    end
    y = y - 28

    local cells = {}
    for _, el in ipairs(ELEMENTS) do
        local label = T.Text(panel, "body")
        label:SetPoint("TOPLEFT", 16, y - 4)
        label:SetWidth(LABEL_W - 8)
        label:SetText(el.text)
        for i, mode in ipairs(MODES) do
            local b
            b = T.Button(panel, "", "secondary", CELL_W, function()
                local v = M.View(mode.key, el.key)
                local nextV = v == "show" and (el.chat and "hide" or "dim") or v == "dim" and "hide" or "show"
                local view = DB().view
                view[mode.key] = view[mode.key] or {}
                view[mode.key][el.key] = nextV
                ns:NotifyOption("modes.view", view)
            end, ROW_H - 4)
            b:SetPoint("TOPLEFT", 16 + LABEL_W + (i - 1) * (CELL_W + 4), y)
            b.mode, b.el = mode.key, el.key
            cells[#cells + 1] = b
        end
        y = y - ROW_H
    end

    local note = T.Text(panel, "small", nil, true)
    note:SetPoint("TOPLEFT", 16, y - 6)
    note:SetWidth(width - 32)
    note:SetText("Click a cell to change it. Nameplates and what Shockblessed draws for a fight are never hidden. "
        .. "The chat can only be shown or hidden. To keep one button visible always: point at it and type /sb modes keep. "
        .. "To add a frame of another addon: point at it and type /sb modes frame.")
    y = y - 6 - 30
    local reset = T.Button(panel, "As it came", "secondary", nil, function()
        ns:SetOption("modes.view", {})
    end, 22)
    reset:SetPoint("TOPLEFT", 16, y - 4)
    T.Tip(reset, "As it came", "Every cell back to the choice Shockblessed came with.")
    local test = T.Button(panel, "Show a sample line", "secondary", nil, function()
        M.ShowLine(KINDS.CHAT_MSG_RAID_LEADER, "Stack on the star, then out at the breath.", "Leader")
    end, 22)
    test:SetPoint("LEFT", reset, "RIGHT", 6, 0)
    panel:SetHeight(-y + 40)

    function panel.Refresh()
        for _, c in ipairs(refresh) do c:Refresh() end
        for i, mode in ipairs(MODES) do heads[i]:SetSelected(scene == mode.key) end
        for _, b in ipairs(cells) do
            local v = M.View(b.mode, b.el)
            b:SetText(VALUE_TEXT[v])
            local c = VALUE_COLOR[v]
            b.label:SetTextColor(c[1], c[2], c[3])
        end
        local state = not DB().enabled and "switched off" or stopped and "stopped after errors, see /sb dump"
            or (preview and "looking at: " or "now: ") .. (MODE_TEXT[scene] or scene)
        nowText:SetText(state)
    end
    panel:SetScript("OnHide", function() if preview then preview = nil; Now() end end)
end

function M.Open()
    if not InCombatLockdown() then
        wantScan = true
        pcall(Resolve)
    end
    if not panel then BuildPanel() end
    panel:Show()
    panel.Refresh()
end

-------------------------------------------------------------------------------
-- Module
-------------------------------------------------------------------------------
M.onInit = function()
    local db = ns.db
    if type(db.modes) ~= "table" then db.modes = {} end
    for k, v in pairs(DEFAULTS) do
        if db.modes[k] == nil then db.modes[k] = type(v) == "table" and {} or v end
    end
    if type(db.modes.view) ~= "table" then db.modes.view = {} end
    if type(db.modes.extra) ~= "table" then db.modes.extra = {} end
    if type(db.modes.keep) ~= "table" then db.modes.keep = {} end
end

M.onOptionChanged = function(path)
    if not path:find("^modes") then return end
    if path == "modes.extra" or path == "modes.keep" then
        lastResolve = -100                          -- in a fight: done as soon as it ends
        if not InCombatLockdown() then pcall(Resolve) end
    end
    if false then end      -- else within five seconds of the fight ending
    if path == "modes.enabled" and DB().enabled then errors, stopped = 0, false end
    Now()
    if panel and panel:IsShown() then panel.Refresh() end
end

M.events = {
    PLAYER_LOGIN = function() C_Timer.After(1, Start) end,
    PLAYER_ENTERING_WORLD = function()
        -- other addons build their frames around now: look again in a moment
        C_Timer.After(3, function() wantScan = true; lastResolve = -100 end)
        Now()
    end,
    PLAYER_REGEN_DISABLED = function() fighting = true; Now() end,
    PLAYER_REGEN_ENABLED = function()
        fighting = false
        lingerUntil = GetTime() + math.max(0, tonumber(ns.db and DB().linger) or 0)
        Now()
    end,
    PLAYER_MOUNT_DISPLAY_CHANGED = Now,
    PLAYER_UPDATE_RESTING = Now,
    ZONE_CHANGED_NEW_AREA = Now,
    -- whatever was changed in EllesmereUI's chat settings is put back before they are saved
    PLAYER_LOGOUT = function() if ns.db then pcall(ChatSwitch, false) end end,
    CHAT_MSG_RAID_LEADER = OnChat,
    CHAT_MSG_PARTY_LEADER = OnChat,
    CHAT_MSG_INSTANCE_CHAT_LEADER = OnChat,
    CHAT_MSG_WHISPER = OnChat,
    CHAT_MSG_BN_WHISPER = OnChat,
}

local function FramesUnderPointer()
    local names, seen = {}, {}
    local get = rawget(_G, "GetMouseFoci")
    local ok, foci = pcall(function() return get and get() end)
    for _, f in ipairs(ok and type(foci) == "table" and foci or {}) do
        local p = f
        for _ = 1, 8 do
            if type(p) ~= "table" then break end
            local okN, name = pcall(p.GetName, p)
            name = okN and ns.Plain(name) or nil
            if type(name) == "string" and name ~= "UIParent" and name ~= "WorldFrame" and not seen[name] then
                seen[name] = true
                names[#names + 1] = name
            end
            local okP, parent = pcall(p.GetParent, p)
            if not okP then break end
            p = parent
        end
    end
    return names
end

M.slash = {
    modes = {
        desc = "scene modes: (nothing) opens the table; on, off, peek alt|ctrl|shift|off, keep (the button under the pointer stays visible), unkeep, frame, add <name>, remove <name>, look <mode>, place (drag where frames go in a fight; place on|off|reset|add|remove), test, reset",
        run = function(args)
            local a, b = (args or ""):match("^%s*(%S*)%s*(%S*)")
            a = a:lower()
            if a == "" then return M.Open() end
            if a == "peek" then
                b = b:upper()
                if b ~= "OFF" and not PEEKS[b] then return ns:Print("peek is alt, ctrl, shift or off") end
                ns:SetOption("modes.peek", b)
                return ns:Print("hold to see everything: " .. b:lower())
            end
            if a == "frame" then
                local names = FramesUnderPointer()
                if #names == 0 then return ns:Print("no named frame under the pointer") end
                return ns:Print("under the pointer, innermost first: " .. table.concat(names, ", ")
                    .. ". Add one with /sb modes add <name>")
            end
            if a == "add" or a == "remove" then
                if b == "" then return ns:Print("which frame? /sb modes " .. a .. " <name>") end
                if a == "add" and not Fadable(rawget(_G, b)) then return ns:Print("there is no frame called " .. b) end
                local extra = DB().extra
                extra[b] = a == "add" and true or nil
                ns:NotifyOption("modes.extra", extra)
                return ns:Print(b .. (a == "add" and " now follows \"Guide and other addons\"" or " is left alone again"))
            end
            if a == "keep" or a == "unkeep" then
                if b == "" then
                    -- no name: the innermost named frame under the pointer
                    b = FramesUnderPointer()[1] or ""
                    if b == "" then return ns:Print("point at the button first, or give its name: /sb modes " .. a .. " <name>") end
                end
                if a == "keep" and not Fadable(rawget(_G, b)) then return ns:Print("there is no frame called " .. b) end
                local keep = DB().keep
                if a == "unkeep" and not keep[b] then
                    local names = {}
                    for n in pairs(keep) do names[#names + 1] = n end
                    return ns:Print(b .. " is not kept. Kept now: " .. (#names > 0 and table.concat(names, ", ") or "nothing"))
                end
                keep[b] = a == "keep" and true or nil
                ns:NotifyOption("modes.keep", keep)
                return ns:Print(b .. (a == "keep" and " now stays visible in every mode" or " fades with its bar again")
                    .. (InCombatLockdown() and " (from the end of this fight)" or ""))
            end
            if a == "place" then
                b = b:lower()
                if b == "on" or b == "off" then
                    ns:SetOption("modes.move", b == "on")
                    Now()
                    return ns:Print(b == "on" and "frames go to their fight places when a fight starts"
                        or "frames stay where they are in a fight")
                end
                if b == "reset" then
                    ns:SetOption("modes.places", {})
                    if moved and not InCombatLockdown() then Move(false); Now() end
                    if arranging then Arrange(true) end
                    return ns:Print("fight places as they came: you and your target where the chat is")
                end
                if b == "add" or b == "remove" then
                    local name = (args or ""):match("^%s*%S+%s+%S+%s+(%S+)") or FramesUnderPointer()[1]
                    if not name then return ns:Print("point at the frame, or give its name: /sb modes place " .. b .. " <name>") end
                    local f = rawget(_G, name)
                    if b == "add" then
                        if not Fadable(f) or not f.GetCenter then return ns:Print("there is no frame called " .. name) end
                        if InCombatLockdown() then return ns:Print("after the fight") end
                        local x, y = f:GetCenter()
                        if not x then return ns:Print(name .. " has no place of its own to start from") end
                        local k = 1 / Ratio(f)
                        DB().places[name] = { math.floor(x * k + 0.5), math.floor(y * k + 0.5) }
                        Arrange(true); Now()
                        return ns:Print(name .. " has a fight place now: drag its blue handle, then /sb modes place")
                    end
                    if f and home[f] and not InCombatLockdown() then Move(false) end
                    DB().places[name] = nil
                    for _, p in ipairs(PLACED) do if p.name == name then DB().places[name] = false end end
                    if arranging then Arrange(true) end
                    Now()
                    return ns:Print(name .. " stays where it is in a fight")
                end
                if InCombatLockdown() then return ns:Print("fight places can be arranged after the fight") end
                Arrange(not arranging); Now()
                return ns:Print(arranging and "fight places: drag the blue handles to where each frame should be in a fight, then /sb modes place again"
                    or "fight places saved; the frames are back where they live")
            end
            if a == "look" then
                b = b:lower()
                if not MODE_TEXT[b] then
                    local keys = {}
                    for _, m in ipairs(MODES) do keys[#keys + 1] = m.key end
                    return ns:Print("look at which mode: " .. table.concat(keys, ", "))
                end
                preview, previewUntil = b, GetTime() + 20
                Now()
                return ns:Print("showing \"" .. MODE_TEXT[b] .. "\" for 20 seconds")
            end
            if a == "test" then
                return M.ShowLine(KINDS.CHAT_MSG_RAID_LEADER, "Stack on the star, then out at the breath.", "Leader")
            end
            if a == "reset" then
                ns:SetOption("modes.view", {})
                return ns:Print("modes: every part as it came")
            end
            local v = ns:ParseToggle(args)
            if v == nil then return ns:Print("/sb modes, then: on, off, peek, keep, unkeep, frame, add, remove, look, test or reset") end
            ns:SetOption("modes.enabled", v)
            ns:Print("modes " .. (v and "on" or "off: nothing is hidden or dimmed"))
        end,
    },
}

M.dump = function()
    local db = DB()
    local out = {
        ("enabled=%s mode=%s fighting=%s peek=%s(%s) typing=%s errors=%d%s"):format(tostring(db.enabled), tostring(scene),
            tostring(fighting), tostring(db.peek), tostring(peeking), tostring(typing), errors, stopped and " STOPPED" or ""),
        ("chat by: %s, hidden=%s, kept value=%s"):format(chatRoute, tostring(chatHidden), tostring(db.chatWas)),
    }
    local parts = {}
    for _, el in ipairs(ELEMENTS) do
        parts[#parts + 1] = ("%s=%d%s"):format(el.key, el.list and #el.list or 0,
            el.holding and (":%.2f"):format(el.cur) or "")
    end
    out[#out + 1] = "frames found: " .. table.concat(parts, " ")
    local places = {}
    for _, name in ipairs(PlacedNames()) do
        local x, y = PlaceOf(name)
        places[#places + 1] = ("%s=%s"):format(name, x and ("%d,%d"):format(x, y) or "stays")
    end
    out[#out + 1] = ("fight places: move=%s moved=%s last=%s; %s"):format(tostring(db.move), tostring(moved), moveNote, table.concat(places, " "))
    local kept = {}
    for n in pairs(db.keep or {}) do kept[#kept + 1] = n .. (apart[rawget(_G, n) or 0] and "" or "(top level or not found)") end
    out[#out + 1] = "kept visible: " .. (#kept > 0 and table.concat(kept, ", ") or "nothing")
    return out
end

-- for the tests
M._ = { Moved = function() return moved end, Handles = handles, Tick = Tick, Evaluate = Evaluate, Resolve = Resolve, Elements = ELEMENTS, Kinds = KINDS }

ns:RegisterModule("Modes", M)
