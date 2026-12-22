-------------------------------------------------------------------------------
-- Shockblessed -- CharacterIlvl.lua
--
-- Item level on the game's own character window and on the inspect window:
--   * each equipped slot shows its item level
--   * the average shows under the level line ("Item level 62.4")
-- Colours go by item level bracket (see BRACKETS), not by the item's own
-- quality: orange = top raid level, purple the bracket below, then blue,
-- green, white. Plain reads only.
-------------------------------------------------------------------------------
local _, ns = ...

local M = {}
ns.CharacterIlvl = M

local SLOTS = {
    "Head", "Neck", "Shoulder", "Back", "Chest", "Wrist", "Hands", "Waist", "Legs", "Feet",
    "Finger0", "Finger1", "Trinket0", "Trinket1", "MainHand", "SecondaryHand", "Ranged",
}

-- { minimum item level, colour }, highest first
local BRACKETS = {
    { 80, { 1.00, 0.50, 0.00 } },   -- legendary orange: top raid gear
    { 70, { 0.64, 0.21, 0.93 } },   -- epic purple: raid / best pre-raid
    { 60, { 0.00, 0.44, 0.87 } },   -- rare blue: level-60 dungeon gear
    { 50, { 0.12, 1.00, 0.00 } },   -- uncommon green
    { 0,  { 0.85, 0.85, 0.85 } },   -- white: below that
}
M.BRACKETS = BRACKETS

function M.Color(lvl)
    for _, b in ipairs(BRACKETS) do if lvl >= b[1] then return b[2] end end
    return BRACKETS[#BRACKETS][2]
end

local labels = {}
local avgText = {}

local function ItemLevel(link)
    local fn = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
    if not (fn and link) then return nil end
    local ok, lvl = pcall(fn, link)
    lvl = ok and ns.Plain(lvl) or nil
    return type(lvl) == "number" and lvl > 0 and lvl or nil
end

local function Label(button)
    local fs = labels[button]
    if fs then return fs end
    fs = type(button.CreateFontString) == "function" and button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    if not fs then return nil end
    fs:SetPoint("BOTTOM", button, "BOTTOM", 0, 2)
    fs:SetJustifyH("CENTER")
    labels[button] = fs
    return fs
end

local function Average()
    if not GetAverageItemLevel then return nil end
    local ok, overall, equipped = pcall(GetAverageItemLevel)
    local v = ok and ns.Plain(equipped or overall) or nil
    return type(v) == "number" and v > 0 and v or nil
end

-- Paints one window: prefix "Character" or "Inspect", the unit, and the
-- frame the average line goes on.
local function Paint(prefix, unit, frame, levelText)
    if not (frame and frame:IsVisible()) then return end
    local on = ns:GetOption("character.ilvl") ~= false
    local sum, n = 0, 0
    for _, name in ipairs(SLOTS) do
        local button = _G[prefix .. name .. "Slot"]
        if button then
            local id = button.GetID and button:GetID()
            local link = id and GetInventoryItemLink(unit, id)
            local lvl = on and ItemLevel(link)
            local fs = Label(button)
            if not fs then
            elseif lvl then
                local c = M.Color(lvl)
                fs:SetText(("%d"):format(lvl))
                fs:SetTextColor(c[1], c[2], c[3])
                fs:Show()
                sum, n = sum + lvl, n + 1
            else
                fs:Hide()
            end
        end
    end
    local avg = (prefix == "Character" and Average()) or (n > 0 and sum / n) or nil
    local t = avgText[prefix]
    if not t then
        -- its own frame above the 3D model, which covers the window's own
        -- text layers; centred under the "Level 60 Paladin" line
        local holder = CreateFrame("Frame", nil, frame)
        holder:SetSize(200, 16)
        holder:SetFrameLevel((frame:GetFrameLevel() or 1) + 50)
        if levelText then
            holder:SetPoint("TOP", levelText, "BOTTOM", 0, -3)
        else
            holder:SetPoint("TOP", frame, "TOP", 0, -56)
        end
        t = holder:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        t:SetPoint("CENTER")
        t:SetJustifyH("CENTER")
        avgText[prefix] = t
        ns:Diag("ilvl.anchor." .. prefix, levelText and "under level text" or "window top (no level text found)")
    end
    if on and avg then
        local c = M.Color(avg)
        t:SetText(("|cffffffffItem level|r |cff%02x%02x%02x%.1f|r"):format(c[1] * 255, c[2] * 255, c[3] * 255, avg))
        t:Show()
    else
        t:Hide()
    end
end

function M.Update()
    Paint("Character", "player", PaperDollFrame, CharacterLevelText)
end

function M.UpdateInspect()
    local unit = InspectFrame and InspectFrame.unit
    if unit then Paint("Inspect", unit, InspectPaperDollFrame, InspectLevelText) end
end

local hooked, inspectHooked = false, false
local function Hook()
    if not hooked and PaperDollFrame then
        hooked = true
        PaperDollFrame:HookScript("OnShow", function() M.Update() end)
    end
    if not inspectHooked and InspectPaperDollFrame then
        inspectHooked = true
        InspectPaperDollFrame:HookScript("OnShow", function() M.UpdateInspect() end)
    end
end

ns:RegisterModule("CharacterIlvl", {
    onOptionChanged = function(path)
        if path == "character.ilvl" then M.Update(); M.UpdateInspect() end
    end,
    onInit = function() Hook() end,
    events = {
        PLAYER_EQUIPMENT_CHANGED = function() M.Update() end,
        PLAYER_AVG_ITEM_LEVEL_UPDATE = function() M.Update() end,
        GET_ITEM_INFO_RECEIVED = function() M.Update(); M.UpdateInspect() end,
        PLAYER_ENTERING_WORLD = function() Hook() end,
        -- the inspect window is loaded on demand
        ADDON_LOADED = function(_, name) if name == "Blizzard_InspectUI" then Hook() end end,
        INSPECT_READY = function() Hook(); M.UpdateInspect() end,
        UNIT_INVENTORY_CHANGED = function() M.UpdateInspect() end,
    },
})
