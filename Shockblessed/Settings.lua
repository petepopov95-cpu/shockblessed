-------------------------------------------------------------------------------
-- Shockblessed -- Settings.lua
--
-- Behind the settings page (drawn by Pages.lua):
--   * opening it, also from the game's Options > AddOns list
--   * defaults for one option or a whole tab
--   * places: separate settings for the open world, dungeons, raids and
--     battlegrounds. While that is on, the live settings belong to the place
--     you are in; walking into another place files them away and brings that
--     place's own back.
-------------------------------------------------------------------------------
local _, ns = ...

local M = {}
ns.Settings = M

local function Copy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = Copy(x) end
    return out
end
M.Copy = Copy

local function Same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, v in pairs(a) do if not Same(v, b[k]) then return false end end
    for k in pairs(b) do if a[k] == nil then return false end end
    return true
end
M.Same = Same

--- The stock value of an option, as a copy.
function M.Default(path)
    local t = ns.DEFAULTS
    for part in path:gmatch("[^%.]+") do
        if type(t) ~= "table" then return nil end
        t = t[part]
    end
    return Copy(t)
end

-------------------------------------------------------------------------------
-- Places
-------------------------------------------------------------------------------
local GROUPS = { "plates", "procs", "dashboard", "effects", "trinkets", "consumables" }
M.PLACES = {
    world = "Open world", party = "Dungeons", raid = "Raids", pvp = "Battlegrounds",
}

local function DB()
    ns.db.places = ns.db.places or { on = false, saved = {} }
    return ns.db.places
end

function M.Place()
    local inside, kind = IsInInstance()
    if not inside then return "world" end
    if kind == "arena" then kind = "pvp" end
    return M.PLACES[kind] and kind or "party"
end

-- "locked" only says whether move mode is on, so it is never filed away
local function Snapshot()
    local out = {}
    for _, g in ipairs(GROUPS) do
        out[g] = Copy(ns.db[g])
        out[g].locked = nil
    end
    return out
end

local function Restore(saved)
    local changed = false
    for _, g in ipairs(GROUPS) do
        local want, live, keys = saved[g] or {}, ns.db[g], {}
        for k in pairs(want) do keys[k] = true end
        for k in pairs(live) do keys[k] = true end
        keys.locked = nil
        for k in pairs(keys) do
            local v = want[k]
            if v == nil then v = M.Default(g .. "." .. k) end      -- an option newer than the saved copy
            if not Same(v, live[k]) then
                ns:SetOption(g .. "." .. k, Copy(v))
                changed = true
            end
        end
    end
    return changed
end

local function Arrive()
    ns:AfterCombat("settings-place", function()
        local db = DB()
        local now = M.Place()
        if not db.on or db.current == now then return end
        if db.current then db.saved[db.current] = Snapshot() end
        db.current = now
        if db.saved[now] and Restore(db.saved[now]) then
            ns:Print("settings for " .. M.PLACES[now]:lower() .. " are on.")
        end
        if ns.Guide and ns.Guide:IsShown() then ns.Guide:Rebuild() end
    end)
end

function M.PlacesOn() return DB().on == true end

-- Switched on, the settings you have now become this place's own.
function M.SetPlaces(on)
    local db = DB()
    db.on = on and true or false
    db.current = on and M.Place() or nil
end

--- Every place starts again from the settings you have now.
function M.SameEverywhere()
    wipe(DB().saved)
end

-------------------------------------------------------------------------------
-- Opening
-------------------------------------------------------------------------------
function M.Open()
    ns.Guide:SelectTab("settings")
end

-- The game's own Options > AddOns list only points to the real page.
local function Build()
    local panel = CreateFrame("Frame")
    panel.name = "Shockblessed"
    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Shockblessed " .. ns.VERSION)
    local open = ns.UI.NewButton(panel, "Open the settings", 180, 24)
    open:SetPoint("TOPLEFT", 16, -48)
    open:SetScript("OnClick", function()
        if SettingsPanel and not InCombatLockdown() then HideUIPanel(SettingsPanel) end
        M.Open()
    end)
    Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(panel, "Shockblessed"))
end

M.events = {
    PLAYER_LOGIN = Build,
    PLAYER_ENTERING_WORLD = Arrive,
}

M.slash = {
    settings = { desc = "open the settings page", run = M.Open },
}

M.dump = function()
    local kept = {}
    for k in pairs(DB().saved) do kept[#kept + 1] = k end
    table.sort(kept)
    return { ("separate settings per place: %s, here %s, kept: %s"):format(DB().on and "on" or "off", M.Place(), table.concat(kept, ", ")) }
end

ns:RegisterModule("Settings", M)
