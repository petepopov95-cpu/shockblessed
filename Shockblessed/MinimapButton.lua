-------------------------------------------------------------------------------
-- Shockblessed -- MinimapButton.lua
--
-- The minimap button, made by LibDBIcon (Libs\) from a LibDataBroker launcher,
-- the same way Details, Plater and BigWigs make theirs. The library handles
-- dragging around the rim, minimap shapes, button collectors and the addon
-- compartment.
--
--   Left click          the Shockblessed window, on Overview (or on the page
--                       you were on last, with that setting on)
--   Shift + left click  the window on the page you used last
--   Right click         settings
--
-- Saved in ShockblessedDB.ui.minimap: shown, and icon (the library's own
-- table: minimapPos, lock).
-------------------------------------------------------------------------------
local ADDON_NAME, ns = ...

local UI = ns.UI
local LDB = LibStub("LibDataBroker-1.1")
local DBIcon = LibStub("LibDBIcon-1.0")

local M = {}
ns.MinimapButton = M

local NAME = "Shockblessed"
local ICON = "Interface\\AddOns\\Shockblessed\\Media\\sb_icon"

local function IconDB()
    local db = UI.Get("minimap.icon")
    if type(db) ~= "table" then
        db = {}
        UI.Set("minimap.icon", db)
    end
    return db
end

-------------------------------------------------------------------------------
-- Opening the window
-------------------------------------------------------------------------------
function M:OpenCharacter(toggle)
    local G = ns.Guide
    if toggle and G:IsShown() then
        G:Hide()
        return false
    end
    return G:Open()
end

function M:OpenLastTab()
    local G = ns.Guide
    if G:IsShown() then G:Hide() return false end
    return G:OpenLast()
end

function M:OpenSettings()
    ns.Settings.Open()
    return true
end

local function OnClick(_, button)
    if button == "RightButton" then return M:OpenSettings() end
    if button == "MiddleButton" or IsShiftKeyDown() then return M:OpenLastTab() end
    return M:OpenCharacter(true)
end

local function OnTooltipShow(tt)
    tt:AddDoubleLine(NAME, ns.VERSION, 1, 0.82, 0.2, 0.6, 0.6, 0.6)
    local C = ns.Consumables
    if C and C.Summary then
        local have, want = C:Summary()
        local r, g = 1, 0.82
        if have == want then r, g = 0.3, 1 end
        tt:AddLine(("Buffs %d/%d active%s"):format(have, want, C.stale and " (before combat)" or ""), r, g, 0.3)
    end
    tt:AddLine(" ")
    -- say what a click really does: "Open on the page I was on last" changes it
    local last = UI.Get("openLast") == true
    tt:AddDoubleLine("Left-click", last and "The page you were on last" or "Overview", 0.2, 1, 0.2, 1, 1, 1)
    if not last then tt:AddDoubleLine("Shift-click", "The page you were on last", 0.2, 1, 0.2, 1, 1, 1) end
    tt:AddDoubleLine("Right-click", "Settings", 0.2, 1, 0.2, 1, 1, 1)
end

-------------------------------------------------------------------------------
-- Module
-------------------------------------------------------------------------------
local function Apply()
    if not M.registered then return end
    local db = IconDB()
    db.hide = UI.Get("minimap.shown") == false
    DBIcon:Refresh(NAME, db)
end

M.onInit = function()
    local launcher = LDB:NewDataObject(NAME, {
        type = "launcher",
        text = NAME,
        icon = ICON,
        OnClick = OnClick,
        OnTooltipShow = OnTooltipShow,
    })
    local db = IconDB()
    db.hide = UI.Get("minimap.shown") == false
    DBIcon:Register(NAME, launcher, db)
    if DBIcon.AddButtonToCompartment then pcall(DBIcon.AddButtonToCompartment, DBIcon, NAME) end
    M.registered = true
end

M.onOptionChanged = function(path)
    if path == "ui.minimap.shown" then Apply() end
end

M.slash = {
    minimap = {
        desc = "minimap button: on, off, lock, unlock or reset",
        run = function(args)
            local a = (args or ""):match("^%s*(%S*)"):lower()
            if a == "lock" then
                DBIcon:Lock(NAME)
                ns:Print("minimap button locked")
            elseif a == "unlock" then
                DBIcon:Unlock(NAME)
                ns:Print("minimap button unlocked")
            elseif a == "reset" then
                local db = IconDB()
                db.minimapPos, db.lock = nil, nil
                UI.Set("minimap.shown", true)
                ns:Print("minimap button put back in its default place")
            else
                local v = ns:ParseToggle(args)
                if v == nil then v = UI.Get("minimap.shown") == false end
                UI.Set("minimap.shown", v)
                ns:Print("minimap button " .. (v and "on" or "off"))
            end
        end,
    },
    menu = {
        desc = "open or close the Shockblessed window",
        run = function() M:OpenCharacter(true) end,
    },
}

M.dump = function()
    local db = IconDB()
    local button = DBIcon:GetMinimapButton(NAME)
    return {
        ("LibDBIcon button %s, shown=%s, pos=%s, visible=%s"):format(button and "made" or "missing",
            tostring(not db.hide), tostring(db.minimapPos or "default"),
            tostring(button and button:IsVisible() or false)),
    }
end

ns:RegisterModule("MinimapButton", M)
