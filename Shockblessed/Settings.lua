-------------------------------------------------------------------------------
-- Shockblessed -- Settings.lua
--
-- The one settings page, in the game's Options > AddOns list. Every switch is
-- also reachable through /sb.
-------------------------------------------------------------------------------
local _, ns = ...

local M = {}
ns.Settings = M

local panel, category
local controls = {}

local LAYOUT = {
    { header = "Nameplates" },
    { path = "plates.enabled",     text = "Show overlays on nameplates" },
    { path = "plates.tintDemon",   text = "Purple border, wash and glow on demons" },
    { path = "plates.tintUndead",  text = "Teal border and wash on undead" },
    { path = "plates.typeTag",     text = "Small Demon / Undead tag above the bar" },
    { path = "plates.stunBox",     text = "Gold box while the unit is stunned (Judgement of Command doubles)" },
    { path = "plates.stunIcon",    text = "Small stun icon beside the bar" },
    { path = "plates.stunWide",    text = "Also for sleep, sap, polymorph and banish (bonus not confirmed)" },
    { path = "plates.judgeMarker", text = "Blue corner for a few seconds after you judge a unit" },
    { header = "Revelation proc" },
    { path = "procs.enabled",      text = "Show the Revelation icon" },
    { path = "procs.locked",       text = "Lock its position (untick to drag it)" },
    { size = "procs.size",         text = "Icon size", min = 32, max = 96, step = 4,
      reset = function() ns.commands.icon.run("reset") end },
    { header = "Rotation bar" },
    { path = "dashboard.enabled",  text = "Show the rotation bar (seal and cooldowns)" },
    { path = "dashboard.locked",   text = "Lock its position (untick to drag it)" },
    { header = "Consumables and minimap" },
    { path = "ui.minimap.shown",   text = "Minimap button" },
    { path = "consumables.ring",       text = "Show the consumables ring button" },
    { path = "consumables.readyCheck", text = "Check consumables on a ready check" },
    { button = "Open the readiness panel", run = function()
        if ns.Consumables.Panel then ns.Consumables.Panel:Show() end
    end },
}

local function Get(path)
    if path:find("^ui%.") then return ns.UI.Get(path:sub(4)) end
    return ns:GetOption(path)
end

local function Set(path, value)
    if path:find("^ui%.") then return ns.UI.Set(path:sub(4), value) end
    ns:SetOption(path, value)
end

local function Sync()
    for _, c in ipairs(controls) do c.sync() end
end

local function Build()
    panel = CreateFrame("Frame")
    panel.name = "Shockblessed"
    panel:SetScript("OnShow", Sync)

    local title = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 16, -16)
    title:SetText("Shockblessed " .. ns.VERSION)

    local y = -48
    for _, row in ipairs(LAYOUT) do
        if row.header then
            y = y - 6
            local h = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
            h:SetPoint("TOPLEFT", 16, y)
            h:SetText(row.header)
            y = y - 20
        elseif row.path then
            local cb = ns.UI.NewToggle(panel, "check", row.text, 24, y)
            cb:SetScript("OnClick", function(self) Set(row.path, self:GetChecked() and true or false) end)
            controls[#controls + 1] = { sync = function() cb:SetChecked(Get(row.path) == true) end }
            y = y - 24
        elseif row.size then
            local label = panel:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
            label:SetPoint("TOPLEFT", 28, y - 4)
            local minus = ns.UI.NewButton(panel, "-", 24, 20)
            minus:SetPoint("TOPLEFT", 200, y)
            local plus = ns.UI.NewButton(panel, "+", 24, 20)
            plus:SetPoint("LEFT", minus, "RIGHT", 4, 0)
            local function step(d)
                local v = math.max(row.min, math.min(row.max, (Get(row.size) or row.min) + d))
                Set(row.size, v)
                label:SetText(row.text .. ": " .. v)
            end
            minus:SetScript("OnClick", function() step(-row.step) end)
            plus:SetScript("OnClick", function() step(row.step) end)
            if row.reset then
                local r = ns.UI.NewButton(panel, "Move to centre", 130, 20)
                r:SetPoint("LEFT", plus, "RIGHT", 12, 0)
                r:SetScript("OnClick", row.reset)
            end
            controls[#controls + 1] = { sync = function() label:SetText(row.text .. ": " .. tostring(Get(row.size))) end }
            y = y - 28
        elseif row.button then
            local b = ns.UI.NewButton(panel, row.button, 200, 22)
            b:SetPoint("TOPLEFT", 24, y)
            b:SetScript("OnClick", row.run)
            y = y - 28
        end
    end

    category = Settings.RegisterCanvasLayoutCategory(panel, "Shockblessed")
    Settings.RegisterAddOnCategory(category)
end

-- The window's own Settings page; the game's Options > AddOns page stays as
-- a second way in.
function M.Open()
    if ns.Guide and ns.Guide.SelectTab then
        ns.Guide:SelectTab("settings")
        return
    end
    if not category then return end
    Settings.OpenToCategory(category:GetID())
end

M.events = {
    PLAYER_LOGIN = function() if not panel then Build() end end,
}

M.onOptionChanged = function()
    if panel and panel:IsVisible() then Sync() end
end

M.slash = {
    settings = { desc = "open the settings page", run = M.Open },
}

ns:RegisterModule("Settings", M)
