-------------------------------------------------------------------------------
-- Shockblessed -- Core.lua
--
-- Namespace, saved variables, the module registry, events, the /sb command
-- and a few widget helpers shared by the windows.
--
-- A module is a table handed to ns:RegisterModule(name, def):
--   def.events          { EVENT = function(event, ...) end }
--   def.onInit          called once after the saved variables are loaded
--   def.onOptionChanged function(path, value), after ns:SetOption / ns.UI.Set
--   def.slash           { cmd = { desc = "...", run = function(args) end } }
--   def.dump            function() return { "line", ... } end, for /sb debug
-------------------------------------------------------------------------------
local ADDON_NAME, ns = ...

ns.VERSION = C_AddOns and C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version") or "?"
ns.modules = {}
ns.commands = {}

-- Secret values: on this client some reads (auras in combat, enemy health,
-- unit identity in instances) return values addons may hand to widgets but
-- not inspect. Plain() turns such a value into nil.
local issecret = _G.issecretvalue
function ns.IsSecret(v)
    return issecret ~= nil and issecret(v) == true
end
function ns.Plain(v)
    if issecret and issecret(v) then return nil end
    return v
end

-------------------------------------------------------------------------------
-- Saved variables
-------------------------------------------------------------------------------
local DB_VERSION = 3

local DEFAULTS = {
    plates = {
        enabled = true,
        tintDemon = true,
        tintUndead = true,
        typeTag = true,       -- the small Demon / Undead tag above the bar
        stunBox = false,     -- Seal of Command players turn it on
        stunIcon = true,      -- the small engine stun icon beside the bar
        stunWide = false,     -- also sleep / sap / polymorph / banish
        ccDistinct = true,    -- those show as a blue "CC" icon, apart from real stuns
        bubble = true,        -- red "don't attack" look on an enemy with an immunity up
        bubbleWarn = true,    -- and a warning on screen when it is your target
        bubbleAbsorb = false, -- red border for absorb shields (Power Word: Shield) too
        judgeMarker = true,
        judgeSeconds = 12,
        execute = true,       -- Hammer of Wrath: light plates at 20% or less
        executeTick = true,   -- the gold tick at 20% on every enemy bar
        executeStyle = "both", -- "frame", "icon" or "both"
        wash = 1,             -- strength of the colour on the bar, 1 = as designed
        colors = {
            demon   = { 0.78, 0.35, 1.00 },
            undead  = { 0.30, 0.95, 0.85 },
            execute = { 1.00, 0.82, 0.20 },
            judge   = { 0.35, 0.75, 1.00 },
        },
    },
    procs = {
        enabled = true,
        size = 56,
        locked = true,
        hide = {},            -- [icon key] = true: that proc icon stays off
    },
    dashboard = {
        enabled = true,
        locked = true,
        scale = 1,
        perRow = 4,
        gap = 8,              -- space between two icons
        align = "center",     -- where a short row sits: "left", "center" or "right"
        middle = 0,           -- a gap in the middle of every row, so it stands on both sides of you
        hide = {},            -- [spell name] = true: left out of the square
        rangeDim = true,      -- a spell that cannot reach its target is dimmed
        emergencyByHealth = true, -- the bottom row lights only when your health is low
    },
    effects = {
        enabled = true,       -- moving pictures around your character for seals and procs
        when = "always",      -- "always" (fainter outside a fight) or "fight"
        strength = 0.8,
        size = 1,             -- on top of the size worked out from the camera distance
        zoom = true,          -- follow the camera distance (outside fights only)
        height = 0,           -- up or down, in hundredths of the character's height
        hide = {},            -- [effect key] = true: that one stays off
    },
    trinkets = {
        enabled = true,       -- the two-button trinket bar
        locked = true,
        size = 36,
        scale = 1,
        flyout = "hover",     -- "hover" or "click" (right-click)
        ghosts = true,        -- show top trinkets you do not own, greyed
    },
    consumables = {
        ring = true,          -- the ring button on screen
        readyCheck = true,    -- check consumables when a ready check starts
    },
    character = {
        ilvl = true,          -- item levels on the character and inspect windows
    },
    fights = {
        chat = "notable",     -- after-fight line in chat: "all", "notable" or "off"
    },
    ui = {},                  -- owned by ns.UI (guide, minimap, windows)
}

ns.DEFAULTS = DEFAULTS

local CHAR_DEFAULTS = {
    iconPoint = { point = "CENTER", x = 0, y = 180 },
}

local function ApplyDefaults(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            ApplyDefaults(dst[k], v)
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
end

-- Version 3 is the rewrite: carry over the choices that still mean the same
-- thing, then drop every key the schema no longer has (ui is kept whole).
local function Migrate(db)
    if (tonumber(db.version) or 0) < 3 then
        local p, pr = db.plates or {}, db.procs or {}
        if p.stunGlow ~= nil and p.stunBox == nil then p.stunBox = p.stunGlow end
        if p.stunWideCC ~= nil and p.stunWide == nil then p.stunWide = p.stunWideCC end
        if p.judgeHighlight ~= nil and p.judgeMarker == nil then p.judgeMarker = p.judgeHighlight end
        if pr.iconSize ~= nil and pr.size == nil then pr.size = pr.iconSize end

        local function prune(dst, defaults)
            for k, v in pairs(dst) do
                if defaults[k] == nil then
                    dst[k] = nil
                elseif type(defaults[k]) == "table" and next(defaults[k]) and type(v) == "table" then
                    prune(v, defaults[k])
                end
            end
        end
        local ui = db.ui
        prune(db, DEFAULTS)
        db.ui = ui
    end
    db.version = DB_VERSION
end

function ns:GetOption(path)
    local t = self.db
    for part in path:gmatch("[^%.]+") do
        if type(t) ~= "table" then return nil end
        t = t[part]
    end
    return t
end

function ns:SetOption(path, value)
    local t, last = self.db, nil
    for part in path:gmatch("[^%.]+") do
        if last then
            if type(t[last]) ~= "table" then t[last] = {} end
            t = t[last]
        end
        last = part
    end
    t[last] = value
    self:NotifyOption(path, value)
end

function ns:NotifyOption(path, value)
    for _, m in pairs(self.modules) do
        if m.onOptionChanged then
            xpcall(m.onOptionChanged, geterrorhandler(), path, value)
        end
    end
end

-------------------------------------------------------------------------------
-- Output
-------------------------------------------------------------------------------
function ns:Print(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
    DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99Shockblessed|r " .. table.concat(parts, " "))
end

-- A small notebook in the saved variables: what the addon could and could not
-- read on this client. One line per key, overwritten, with a count, so it
-- stays tiny. It is how a problem seen in a dungeon can be diagnosed later
-- without anyone typing a command in the middle of a fight.
function ns:Diag(key, text)
    local db = self.db
    if not db then return end
    db.diag = db.diag or {}
    local e = db.diag[key]
    if type(e) ~= "table" then
        e = { n = 0 }
        db.diag[key] = e
    end
    e.n = e.n + 1
    e.text = tostring(text)
    e.at = date and date("%m-%d %H:%M:%S") or ""
    e.combat = InCombatLockdown() and true or false
end

-- "on" / "off" / "toggle" style arguments; nil when the argument is neither.
function ns:ParseToggle(args)
    local a = (args or ""):match("^%s*(%S*)"):lower()
    if a == "on" or a == "1" or a == "true" or a == "enable" then return true end
    if a == "off" or a == "0" or a == "false" or a == "disable" then return false end
    return nil
end

-------------------------------------------------------------------------------
-- Combat
-------------------------------------------------------------------------------
function ns:InLockdown()
    return InCombatLockdown()
end

-- Run fn once combat ends (now, when out of combat). One pending call per key.
local afterCombat = {}
function ns:AfterCombat(key, fn)
    if not InCombatLockdown() then
        fn()
        return
    end
    afterCombat[key] = fn
end

-------------------------------------------------------------------------------
-- Events and modules
-------------------------------------------------------------------------------
local eventFrame = CreateFrame("Frame")
local handlers = {}

eventFrame:SetScript("OnEvent", function(_, event, ...)
    local list = handlers[event]
    if not list then return end
    for i = 1, #list do
        xpcall(list[i], geterrorhandler(), event, ...)
    end
end)

-- Events this client does not have (several Classic-era stat events were
-- removed) are skipped and listed by /sb debug instead of raising.
ns.missingEvents = {}
function ns:On(event, fn)
    if not handlers[event] then
        if not pcall(eventFrame.RegisterEvent, eventFrame, event) then
            ns.missingEvents[event] = true
            return false
        end
        handlers[event] = {}
    end
    table.insert(handlers[event], fn)
    return true
end

function ns:RegisterModule(name, def)
    def.name = name
    self.modules[name] = def
    for event, fn in pairs(def.events or {}) do self:On(event, fn) end
    for cmd, entry in pairs(def.slash or {}) do self.commands[cmd] = entry end
    if self.db and def.onInit then def.onInit() end
end

ns:On("ADDON_LOADED", function(_, name)
    if name ~= ADDON_NAME then return end
    ShockblessedDB = ShockblessedDB or {}
    ShockblessedCharDB = ShockblessedCharDB or {}
    ns.db, ns.cdb = ShockblessedDB, ShockblessedCharDB
    Migrate(ns.db)
    ApplyDefaults(ns.db, DEFAULTS)
    ApplyDefaults(ns.cdb, CHAR_DEFAULTS)
    if ns.Theme then ns.Theme.ApplyAccent() end      -- before any window is drawn
    for _, m in pairs(ns.modules) do
        if m.onInit then xpcall(m.onInit, geterrorhandler()) end
    end
end)

ns:On("PLAYER_REGEN_ENABLED", function()
    local pending = afterCombat
    afterCombat = {}
    for _, fn in pairs(pending) do xpcall(fn, geterrorhandler()) end
end)

-------------------------------------------------------------------------------
-- /sb
-------------------------------------------------------------------------------
local function Help()
    ns:Print("commands:")
    local names = {}
    for cmd in pairs(ns.commands) do names[#names + 1] = cmd end
    table.sort(names)
    for _, cmd in ipairs(names) do
        print(("  /sb %s - %s"):format(cmd, ns.commands[cmd].desc or ""))
    end
end

local function Debug()
    local _, build = GetBuildInfo()
    ns:Print(("version %s, client build %s, interface %s"):format(
        ns.VERSION, tostring(build), tostring((select(4, GetBuildInfo())))))
    local missing = {}
    for event in pairs(ns.missingEvents) do missing[#missing + 1] = event end
    if #missing > 0 then
        table.sort(missing)
        print("  events this client lacks (skipped): " .. table.concat(missing, ", "))
    end
    local names = {}
    for name, m in pairs(ns.modules) do
        if m.dump then names[#names + 1] = name end
    end
    table.sort(names)
    for _, name in ipairs(names) do
        local ok, lines = pcall(ns.modules[name].dump)
        if ok then
            for _, line in ipairs(lines or {}) do print("  " .. name .. ": " .. line) end
        else
            print("  " .. name .. ": dump failed: " .. tostring(lines))
        end
    end
end

ns.commands.help = { desc = "list the commands", run = Help }
ns.commands.debug = { desc = "print the status of every part", run = Debug }

SLASH_SHOCKBLESSED1 = "/sb"
SLASH_SHOCKBLESSED2 = "/shockblessed"
SlashCmdList.SHOCKBLESSED = function(msg)
    local cmd, rest = (msg or ""):match("^%s*(%S*)%s*(.-)%s*$")
    cmd = cmd:lower()
    if cmd == "" then
        if ns.Guide then ns.Guide:Toggle() else Help() end
        return
    end
    local entry = ns.commands[cmd]
    if not entry then
        ns:Print("unknown command '" .. cmd .. "' - /sb help")
        return
    end
    entry.run(rest)
end

-------------------------------------------------------------------------------
-- ns.UI: the ShockblessedDB.ui table (window positions, guide ticks, minimap
-- button) and the small widget helpers the windows share.
-------------------------------------------------------------------------------
local UI = {}
ns.UI = UI

local UI_DEFAULTS = {
    minimap = { shown = true },
}

local uiReady
function UI.Ensure()
    if not ns.db then return nil end
    if uiReady ~= ns.db.ui then
        ns.db.ui = ns.db.ui or {}
        ApplyDefaults(ns.db.ui, UI_DEFAULTS)
        uiReady = ns.db.ui
    end
    return uiReady
end

-- These belong to one character (ticks, profession timers, pop-out places):
-- they live in ShockblessedCharDB.ui. Each character starts from a copy of
-- what the account had, so nothing is lost.
local CHAR_KEYS = { guideTicks = true, guideTimers = true, guideTimersTold = true,
    guideLoadoutBackup = true, statFloat = true, trackFloat = true }
local function DeepCopy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = DeepCopy(x) end
    return out
end
local charReady
local function CharUI()
    if not ns.cdb then return nil end
    if charReady ~= ns.cdb then
        if type(ns.cdb.ui) ~= "table" then
            ns.cdb.ui = {}
            local acc = ns.db and ns.db.ui or {}
            for k in pairs(CHAR_KEYS) do ns.cdb.ui[k] = DeepCopy(acc[k]) end
        end
        charReady = ns.cdb
    end
    return ns.cdb.ui
end
local function Root(path)
    local first = path:match("^[^%.]+")
    if CHAR_KEYS[first] then return CharUI() or UI.Ensure() end
    return UI.Ensure()
end

-- path is relative to ShockblessedDB.ui, e.g. "minimap.angle"
function UI.Get(path)
    local t = Root(path)
    for part in path:gmatch("[^%.]+") do
        if type(t) ~= "table" then return nil end
        t = t[part]
    end
    return t
end

function UI.Set(path, value)
    local t = Root(path)
    if not t then return false end
    local keys = {}
    for part in path:gmatch("[^%.]+") do keys[#keys + 1] = part end
    for i = 1, #keys - 1 do
        if type(t[keys[i]]) ~= "table" then t[keys[i]] = {} end
        t = t[keys[i]]
    end
    t[keys[#keys]] = value
    ns:NotifyOption("ui." .. path, value)
    return true
end

-- Calls obj:method(...) when obj has that method. Kept for the guide windows,
-- which build optional widgets.
function UI.Call(obj, method, ...)
    local fn = type(obj) == "table" and obj[method]
    if type(fn) ~= "function" then return false end
    fn(obj, ...)
    return true
end

function UI.Field(obj, key)
    return type(obj) == "table" and obj[key] or nil
end

-- CreateFrame raises on a template this client does not ship; the guide asks
-- for a few optional ones (ModelScene), so fall back to a plain frame.
function UI.NewFrame(frameType, name, parent, template)
    if template then
        local ok, f = pcall(CreateFrame, frameType, name, parent, template)
        if ok then return f, true end
    end
    return CreateFrame(frameType, name, parent), false
end

function UI.NewFont(parent, template, size)
    local fs = parent:CreateFontString(nil, "ARTWORK", template or "GameFontNormal")
    if size then
        local font, _, flags = fs:GetFont()
        fs:SetFont(font or STANDARD_TEXT_FONT, size, flags or "")
    end
    return fs
end

function UI.SetText(fs, text)
    if fs then fs:SetText(text) end
    return fs ~= nil
end

function UI.SetShown(frame, shown)
    if frame then frame:SetShown(shown and true or false) end
    return frame ~= nil
end

function UI.NewBackdrop(frame, r, g, b, a)
    local tex = frame:CreateTexture(nil, "BACKGROUND")
    tex:SetAllPoints(frame)
    tex:SetColorTexture(r, g, b, a)
    return tex
end

function UI.NewButton(parent, text, width, height)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 110, height or 22)
    b:SetText(text)
    return b
end

-- A labelled check or radio button at (x, y) from parent's top left.
function UI.NewToggle(parent, kind, text, x, y)
    local template = (kind == "radio") and "UIRadioButtonTemplate" or "UICheckButtonTemplate"
    local cb = CreateFrame("CheckButton", nil, parent, template)
    cb:SetSize(20, 20)
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    cb:SetHitRectInsets(0, -220, 0, 0)
    local label = cb.text or cb.Text
    if not label then
        label = parent:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
        label:SetPoint("LEFT", cb, "RIGHT", 6, 0)
        label:SetJustifyH("LEFT")
    end
    label:SetText(text)
    cb.__label = label
    return cb
end
