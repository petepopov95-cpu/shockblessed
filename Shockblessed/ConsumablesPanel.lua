-------------------------------------------------------------------------------
-- Shockblessed -- ConsumablesPanel.lua
--
-- The pre-pull check: one row per slot saying whether it is active, what you
-- would use and how many you carry. Click an icon to use it. The panel hides
-- itself when combat starts; it is a preparation tool and holds secure
-- buttons that could not be hidden later in the fight.
-------------------------------------------------------------------------------
local _, ns = ...
local D = ns.ConsumableData
local C = ns.Consumables
local R = ns.ConsumablesRing

local P = {}
C.Panel = P

local ROW, ICON, WIDTH = 30, 26, 360
local GREEN, YELLOW, RED, GREY = "|cff40ff40", "|cffffd040", "|cffff5050", "|cff999999"

local function Duration(seconds)
    if not seconds then return "" end
    if seconds >= 3600 then return ("%dh %dm"):format(seconds / 3600, (seconds % 3600) / 60) end
    if seconds >= 60 then return ("%dm"):format(seconds / 60) end
    return ("%ds"):format(seconds)
end

local function StatusText(slot, st)
    local carry = st.owned > 0 and ("%d in bags"):format(st.owned) or "none in bags"
    if slot.kind == "potion" or slot.kind == "rune" then
        return (st.owned > 0 and GREEN or RED) .. carry .. "|r"
    end
    if st.active then
        local left = st.remaining and (" " .. Duration(st.remaining)) or ""
        local low = st.remaining and st.remaining < 300
        return (low and YELLOW or GREEN) .. "active" .. left .. "|r" .. GREY .. " - " .. carry .. "|r"
    end
    if st.needsLevel then return GREY .. ("needs level %d"):format(st.needsLevel) .. " - " .. carry .. "|r" end
    if st.count > 0 then return YELLOW .. "missing - click to use|r" .. GREY .. " - " .. carry .. "|r" end
    return RED .. "missing - " .. carry .. "|r"
end

local function Build()
    if P.frame or InCombatLockdown() then return end
    local f = CreateFrame("Frame", "ShockblessedReadiness", UIParent, "BackdropTemplate")
    f:SetSize(WIDTH, 64 + #D.slots * ROW)
    f:SetPoint("CENTER", UIParent, "CENTER", 260, 40)
    f:SetFrameStrata("DIALOG")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self)
        -- it holds secure buttons: nothing is moved once a fight has started
        ns:AfterCombat("readiness-dragstop", function() self:StopMovingOrSizing() end)
    end)
    f:SetBackdrop({
        bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1,
    })
    f:SetBackdropColor(0.05, 0.05, 0.07, 0.92)
    f:SetBackdropBorderColor(0.8, 0.65, 0.25, 0.9)
    f:Hide()
    table.insert(UISpecialFrames, "ShockblessedReadiness")

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 12, -10)
    title:SetText("Ready to pull?")
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)

    P.summary = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    P.summary:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)

    P.rows = {}
    for _, slot in ipairs(D.slots) do
        local b = R.NewUseButton(f, slot.key, ICON + 4)
        b.pickerAnchor = f
        R.Register(b)
        local label = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        label:SetPoint("TOPLEFT", b, "TOPRIGHT", 8, -1)
        label:SetWidth(WIDTH - 60)
        label:SetJustifyH("LEFT")
        local status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        status:SetPoint("TOPLEFT", label, "BOTTOMLEFT", 0, -1)
        status:SetWidth(WIDTH - 60)
        status:SetJustifyH("LEFT")
        P.rows[slot.key] = { button = b, label = label, status = status }
    end

    f:SetScript("OnShow", function() C:Refresh() end)
    P.frame = f
    P.Layout()
    R.WriteAll()
end

-- One row per group that is shown; the rows hold secure buttons, so the
-- layout only changes out of combat.
function P.Layout()
    if not P.frame or InCombatLockdown() then return end
    local slots = C:VisibleSlots()
    local keys = {}
    for i, slot in ipairs(slots) do keys[i] = slot.key end
    local signature = table.concat(keys, ",")
    if signature == P.layoutSignature then return end
    P.layoutSignature = signature
    for _, row in pairs(P.rows) do
        row.button:Hide()
        row.label:Hide()
        row.status:Hide()
    end
    for i, slot in ipairs(slots) do
        local row = P.rows[slot.key]
        row.button:ClearAllPoints()
        row.button:SetPoint("TOPLEFT", P.frame, "TOPLEFT", 10, -54 - (i - 1) * ROW)
        row.button:Show()
        row.label:Show()
        row.status:Show()
    end
    P.frame:SetHeight(64 + #slots * ROW)
end

local function Paint()
    if not P.frame or not P.frame:IsShown() then return end
    P.Layout()
    for _, slot in ipairs(D.slots) do
        local row, st = P.rows[slot.key], C.state[slot.key]
        if st then
            R.PaintUseButton(row.button, st)
            row.label:SetText(slot.label .. GREY .. ": " .. C:Name(st.item) .. "|r")
            row.status:SetText(StatusText(slot, st))
        end
    end
    local missing = C:Missing()
    if C.stale then
        P.summary:SetText(GREY .. "last checked before combat|r")
    elseif #missing == 0 then
        P.summary:SetText(GREEN .. "All set.|r")
    else
        P.summary:SetText(YELLOW .. ("%d to sort out. Right-click an icon to choose its item."):format(#missing) .. "|r")
    end
end

function P:Show()
    if InCombatLockdown() then
        ns:Print("the readiness panel opens out of combat")
        return
    end
    Build()
    P.frame:Show()
end

function P:Toggle()
    if P.frame and P.frame:IsShown() then
        if not InCombatLockdown() then P.frame:Hide() end
    else
        P:Show()
    end
end

ns:RegisterModule("readiness", {
    onInit = function() C:OnChange(Paint) end,
    events = {
        -- still allowed here: lockdown starts after this event's handlers
        PLAYER_REGEN_DISABLED = function()
            if P.frame and P.frame:IsShown() then P.frame:Hide() end
        end,
    },
})
