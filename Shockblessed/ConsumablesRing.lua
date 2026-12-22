-------------------------------------------------------------------------------
-- Shockblessed -- ConsumablesRing.lua
--
-- A button on screen opens a ring with one chamber per consumable slot.
--   button  left: open or close the ring (works in combat)
--           right: the readiness panel; it moves in move mode (/sb move)
--   chamber left: use the item (works in combat); the ring stays open and
--                 closes from its centre or from the button
--           right: a list of that slot's items with bag counts; click one
--                  to make it the slot's item (out of combat)
--
-- Every secure attribute is written out of combat. A change that arrives in
-- a fight (you looted a new potion, or drank the last one) is applied when
-- the fight ends; until then a chamber shows the item its button really
-- holds, greyed at zero, never one it cannot use.
-------------------------------------------------------------------------------
local _, ns = ...
local D = ns.ConsumableData
local C = ns.Consumables

local R = {}
ns.ConsumablesRing = R

local MEDIA = "Interface\\AddOns\\Shockblessed\\Media\\"
local BUTTON, CHAMBER, ICON, HUB = 44, 52, 34, 58
local GOLD = { 1, 0.82, 0.3 }

-- Painted wheel (the author's art, Media\sb_wheel / sb_socket / sb_hub ...):
-- the socket ring is drawn above the icon, whose corners hide under it.
local SOCKET_HOLE = 0.70       -- the socket's round window, as a share of its width
local WHEEL_FIELD = 0.80       -- the backdrop's dark field, as a share of its width
local function WheelArt()
    local Th = ns.Theme
    return Th and Th.ART and Th.ART.wheel and Th.ArtOn() and true or false
end

local function RingRadius(n)
    -- chambers sit edge to edge with a small gap, never closer than the hub
    return math.max(HUB / 2 + CHAMBER / 2 + 8, (n * (CHAMBER + 8)) / (2 * math.pi))
end

-------------------------------------------------------------------------------
-- Secure actions
-------------------------------------------------------------------------------
local function WriteAction(button, itemKey)
    local item = itemKey and D.items[itemKey]
    local id = item and item.id
    button:SetAttribute("type1", id and "item" or nil)
    button:SetAttribute("item1", id and ("item:%d"):format(id) or nil)
    button.itemKey, button.itemId = itemKey, id
end

-- Ctrl-click: put the item's name in the Auction House search and search.
function R.SearchAuction(itemKey)
    local item = itemKey and D.items[itemKey]
    if not item then return end
    local name = item.id and C_Item.GetItemNameByID(item.id)
    name = (type(name) == "string" and not ns.IsSecret(name) and name) or item.name
    local done = false
    local ah = AuctionHouseFrame
    if ah and ah:IsShown() and ah.SearchBar then
        done = pcall(function()
            if ah.SetDisplayMode and AuctionHouseFrameDisplayMode and AuctionHouseFrameDisplayMode.Buy then
                ah:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
            end
            local bar = ah.SearchBar
            if bar.SetSearchText then bar:SetSearchText(name) else bar.SearchBox:SetText(name) end
            if bar.StartSearch then bar:StartSearch() end
        end)
    elseif BrowseName and AuctionFrame and AuctionFrame:IsShown() then
        done = pcall(function()
            BrowseName:SetText(name)
            if AuctionFrameBrowse_Search then AuctionFrameBrowse_Search() end
        end)
    end
    ns:Diag("ring.ahSearch", ("%s done=%s"):format(name, tostring(done)))
    if not done then ns:Print("Open the Auction House, then Ctrl-click to search for " .. name .. ".") end
end

-- A secure use-button for one slot. Left-click only; ctrl-left searches the AH.
function R.NewUseButton(parent, slotKey, size)
    local b = CreateFrame("Button", nil, parent, "SecureActionButtonTemplate")
    b:SetSize(size, size)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b:SetAttribute("useOnKeyDown", false)
    b:SetAttribute("ctrl-type1", "macro")
    b:SetAttribute("ctrl-macrotext1", "")
    b.slotKey = slotKey

    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("CENTER")
    b.icon:SetSize(size - 6, size - 6)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)

    b.cooldown = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cooldown:SetAllPoints(b.icon)
    b.cooldown:SetDrawEdge(false)

    b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
    b.count:SetPoint("BOTTOMRIGHT", b.icon, "BOTTOMRIGHT", 1, 1)

    b:HookScript("OnClick", function(self, mouse)
        if mouse == "RightButton" then R.TogglePicker(self)
        elseif IsControlKeyDown() then R.SearchAuction(self.itemKey) end
    end)
    b:SetScript("OnEnter", function(self) R.ShowTooltip(self) end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    return b
end

function R.ShowTooltip(b)
    local slot = D.slotByKey[b.slotKey]
    local item = b.itemKey and D.items[b.itemKey]
    GameTooltip:SetOwner(b, "ANCHOR_RIGHT")
    if item and item.id then
        GameTooltip:SetItemByID(item.id)
    else
        GameTooltip:SetText(item and item.name or slot.label)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(slot.label .. (item and (": " .. item.note) or ""), GOLD[1], GOLD[2], GOLD[3], true)
    if slot.rule then GameTooltip:AddLine(slot.rule, 1, 0.75, 0.4, true) end
    if item and item.source then
        GameTooltip:AddLine("Get it: " .. item.source, 0.7, 0.7, 0.7, true)
    end
    GameTooltip:AddLine("Right-click: choose the " .. slot.label:lower(), 0.6, 0.6, 0.6)
    GameTooltip:AddLine("Ctrl-click: search the Auction House", 0.6, 0.6, 0.6)
    GameTooltip:Show()
end

-- Visual state of one use-button; safe in combat (no secure writes).
function R.PaintUseButton(b, st)
    local itemKey, count = st.item, st.count
    if InCombatLockdown() and b.itemKey and b.itemKey ~= itemKey and D.items[b.itemKey] then
        -- The slot moved on to another item (the preferred one ran out), but
        -- the button cannot change in a fight. Show what a click will really
        -- use: the old item, with its real count.
        itemKey = b.itemKey
        count = C:Count(itemKey)
    end
    b.icon:SetTexture(C:Icon(itemKey))
    b.icon:SetDesaturated(count == 0)
    b.icon:SetAlpha(count == 0 and (b.painted and 0.3 or 0.45) or 1)
    b.count:SetText(count > 0 and count or "")
    local item = D.items[itemKey]
    if item and item.id then
        local ok, start, duration = pcall(C_Container.GetItemCooldown, item.id)
        -- real cooldowns only: the 1.5 s global cooldown just flashed a "1" on every socket
        if ok and start then
            local d = ns.Plain(duration)
            if d == nil or d > 2 then pcall(b.cooldown.SetCooldown, b.cooldown, start, duration)
            else pcall(b.cooldown.SetCooldown, b.cooldown, 0, 0) end
        end
    end
    itemKey = st.item
    item = D.items[itemKey]
    if itemKey ~= b.itemKey or (item and item.id) ~= b.itemId then
        if InCombatLockdown() then
            ns:AfterCombat("ring-actions", R.WriteAll)
        else
            WriteAction(b, itemKey)
        end
    end
end

-------------------------------------------------------------------------------
-- The picker: every item of one slot, with what you carry. It sits beside
-- the ring or the panel, never on top of it, and every row is one fixed-height
-- line pair, so nothing can overlap.
-------------------------------------------------------------------------------
local PICK_W, PICK_ROW, PICK_HEAD = 340, 38, 30
local picker

local function BuildPicker()
    local f = CreateFrame("Frame", "ShockblessedPicker", UIParent, "BackdropTemplate")
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    f:SetBackdropColor(0.05, 0.05, 0.07, 0.96)
    f:SetBackdropBorderColor(0.8, 0.65, 0.25, 0.9)
    f:Hide()
    table.insert(UISpecialFrames, "ShockblessedPicker")
    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.title:SetPoint("TOPLEFT", 10, -9)
    local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", 2, 2)
    f.rows = {}
    return f
end

local function PickerRow(i)
    local row = picker.rows[i]
    if row then return row end
    row = CreateFrame("Button", nil, picker)
    row:SetSize(PICK_W - 12, PICK_ROW - 2)
    row:SetPoint("TOPLEFT", picker, "TOPLEFT", 6, -PICK_HEAD - (i - 1) * PICK_ROW)
    row.mark = row:CreateTexture(nil, "BACKGROUND")
    row.mark:SetAllPoints()
    row.mark:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 0.18)
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.08)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(30, 30)
    row.icon:SetPoint("LEFT", 3, 0)
    row.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    row.count = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.count:SetPoint("TOPRIGHT", -6, -4)
    row.count:SetWidth(70)
    row.count:SetJustifyH("RIGHT")
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.name:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", 7, -1)
    row.name:SetPoint("RIGHT", row.count, "LEFT", -4, 0)
    row.name:SetJustifyH("LEFT")
    row.name:SetWordWrap(false)
    row.note = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.note:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", 7, 1)
    row.note:SetPoint("RIGHT", row, "RIGHT", -6, 0)
    row.note:SetJustifyH("LEFT")
    row.note:SetWordWrap(false)
    row.note:SetTextColor(0.7, 0.7, 0.7)
    row:SetScript("OnClick", function(self)
        if IsControlKeyDown() then R.SearchAuction(self.itemKey); return end
        if InCombatLockdown() then return end
        C:SetSelection(picker.slotKey, self.itemKey)
        picker:Hide()
    end)
    row:SetScript("OnEnter", function(self)
        local item = D.items[self.itemKey]
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if item.id then
            GameTooltip:SetItemByID(item.id)
        else
            GameTooltip:SetText(item.name, 1, 1, 1)
            GameTooltip:AddLine("Recognised by name once it is in your bags.", 0.6, 0.6, 0.6, true)
        end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(item.note, GOLD[1], GOLD[2], GOLD[3], true)
        if item.source then GameTooltip:AddLine("Get it: " .. item.source, 0.7, 0.7, 0.7, true) end
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    picker.rows[i] = row
    return row
end

local function PaintPicker()
    if not picker or not picker:IsShown() then return end
    local slot = D.slotByKey[picker.slotKey]
    local current = C.state[slot.key] and C.state[slot.key].item
    picker.title:SetText("Choose: " .. slot.label)
    for i, itemKey in ipairs(slot.items) do
        local row = PickerRow(i)
        local count, level = C:Count(itemKey), C:TooHigh(itemKey)
        row.itemKey = itemKey
        row.icon:SetTexture(C:Icon(itemKey))
        row.icon:SetDesaturated(count == 0)
        row.name:SetText(C:Name(itemKey))
        row.note:SetText(level and ("Needs level " .. level .. ". " .. D.items[itemKey].note) or D.items[itemKey].note)
        if count > 0 then
            row.count:SetText("|cff40ff40" .. count .. " in bags|r")
        else
            row.count:SetText("|cff999999none|r")
        end
        row.mark:SetShown(itemKey == current)
        row:Show()
    end
    for i = #slot.items + 1, #picker.rows do picker.rows[i]:Hide() end
    picker:SetSize(PICK_W, PICK_HEAD + #slot.items * PICK_ROW + 6)
end

-- Opens beside `b`'s ring or panel (b.pickerAnchor), on the side with room.
function R.TogglePicker(b)
    if InCombatLockdown() then
        ns:Print("items can be switched out of combat")
        return
    end
    picker = picker or BuildPicker()
    if picker:IsShown() and picker.slotKey == b.slotKey then
        picker:Hide()
        return
    end
    picker.slotKey = b.slotKey
    local anchor = b.pickerAnchor or b
    picker:ClearAllPoints()
    local right = anchor:GetRight() or 0
    if right + PICK_W + 8 > GetScreenWidth() then
        picker:SetPoint("RIGHT", anchor, "LEFT", -8, 0)
    else
        picker:SetPoint("LEFT", anchor, "RIGHT", 8, 0)
    end
    picker:Show()
    PaintPicker()
end

function R.HidePicker()
    if picker then picker:Hide() end
end

local useButtons = {}     -- every use-button of the ring and the panel
function R.Register(b) useButtons[#useButtons + 1] = b end
function R.WriteAll()
    for _, b in ipairs(useButtons) do
        local st = C.state[b.slotKey]
        if st then WriteAction(b, st.item) end
    end
end

-------------------------------------------------------------------------------
-- The ring
-------------------------------------------------------------------------------
local function SavePosition(f)
    local point, _, _, x, y = f:GetPoint(1)
    ns.cdb.consumables.ringPoint = { point = point, x = x, y = y }
end

local function Build()
    if R.button or InCombatLockdown() then return end
    ns.cdb.consumables = ns.cdb.consumables or {}
    local pos = ns.cdb.consumables.ringPoint or { point = "BOTTOM", x = 0, y = 220 }

    -- the button on screen
    local button = CreateFrame("Button", "ShockblessedRingButton", UIParent, "SecureHandlerClickTemplate")
    button:SetSize(BUTTON, BUTTON)
    button:SetPoint(pos.point, UIParent, pos.point, pos.x, pos.y)
    button:SetMovable(true)
    button:SetClampedToScreen(true)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    button:SetScript("OnDragStart", function(self)
        if ns.moving and not InCombatLockdown() then self:StartMoving() end
    end)
    button:SetScript("OnDragStop", function(self)
        -- a secure button: a drag that a fight interrupted ends with the fight
        ns:AfterCombat("ring-dragstop", function()
            self:StopMovingOrSizing()
            SavePosition(self)
        end)
    end)
    if ns.Mover then ns.Mover.Mark(button, "consumables") end
    local art = button:CreateTexture(nil, "BACKGROUND")
    art:SetAllPoints()
    art:SetTexture(MEDIA .. "hub.tga")
    local icon = button:CreateTexture(nil, "ARTWORK")
    local Th = ns.Theme
    if Th and Th.ART and Th.ART.ring and Th.ArtOn() then
        -- painted medallion: the whole button is the picture
        art:Hide()
        icon:SetAllPoints()
        icon:SetTexture(MEDIA .. "sb_ring")
    else
        icon:SetPoint("CENTER")
        icon:SetSize(BUTTON - 14, BUTTON - 14)
        icon:SetTexture(C:Icon("flask_supreme_power"))
        icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    end
    button.badge = button:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    button.badge:SetPoint("TOP", button, "BOTTOM", 0, -2)
    button:HookScript("OnClick", function(_, mouse)
        if mouse == "RightButton" and C.Panel then C.Panel:Toggle() end
    end)
    button:SetScript("OnEnter", function(self)
        local have, want = C:Summary()
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Consumables", 1, 1, 1)
        GameTooltip:AddLine(("%d of %d buffs active%s"):format(have, want, C.stale and " (before combat)" or ""),
            GOLD[1], GOLD[2], GOLD[3])
        GameTooltip:AddLine("Left-click: ring   Right-click: readiness   Move: /sb move", 0.6, 0.6, 0.6)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", GameTooltip_Hide)

    -- the ring around it; sized and filled by R.Layout
    local ring = CreateFrame("Frame", "ShockblessedRing", UIParent)
    ring:SetPoint("CENTER", button, "CENTER")
    ring:SetFrameStrata("DIALOG")
    ring:Hide()

    local disc = ring:CreateTexture(nil, "BACKGROUND")
    disc:SetPoint("CENTER")
    R.disc = disc
    local painted = WheelArt()
    disc:SetTexture(MEDIA .. (painted and "sb_wheel" or "disc.tga"))
    disc:SetAlpha(painted and 0.96 or 0.85)

    local fade = ring:CreateAnimationGroup()
    local alpha = fade:CreateAnimation("Alpha")
    alpha:SetFromAlpha(0)
    alpha:SetToAlpha(1)
    alpha:SetDuration(0.15)
    ring:SetScript("OnShow", function()
        fade:Restart()
        C:Refresh()
        R.KeepOnScreen()                -- after the refresh: that may have resized the ring
    end)
    ring:SetScript("OnHide", R.HidePicker)

    -- the hub closes the ring (left) or opens the panel (right)
    local hub = CreateFrame("Button", nil, ring, "SecureHandlerClickTemplate")
    hub:SetSize(HUB, HUB)
    hub:SetPoint("CENTER")
    hub:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local hubArt = hub:CreateTexture(nil, "ARTWORK")
    hubArt:SetAllPoints()
    hubArt:SetTexture(MEDIA .. (WheelArt() and "sb_hub" or "hub.tga"))
    hub.caption = ring:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    hub.caption:SetPoint("TOP", ring, "BOTTOM", 0, 2)
    hub:SetAttribute("_onclick", [[ if button == "LeftButton" then self:GetParent():Hide() end ]])
    hub:HookScript("OnClick", function(_, mouse)
        if mouse == "RightButton" and C.Panel then C.Panel:Toggle() end
    end)

    -- one chamber per slot, from twelve o'clock clockwise
    R.chambers = {}
    for _, slot in ipairs(D.slots) do
        local b = R.NewUseButton(ring, slot.key, CHAMBER)
        b:SetFrameLevel(hub:GetFrameLevel() + 2)
        b.pickerAnchor = ring
        if painted then
            -- window: faint bottle under the icon; socket ring, glow and count on a
            -- plain frame above the cooldown wheel (a Cooldown frame's own regions
            -- only draw while a cooldown runs)
            local hole = math.floor(CHAMBER * SOCKET_HOLE)
            local back = b:CreateTexture(nil, "BACKGROUND")
            back:SetPoint("CENTER")
            back:SetSize(hole + 2, hole + 2)
            back:SetTexture(MEDIA .. "sb_socket_empty")
            b.icon:SetSize(hole - 2, hole - 2)
            b.cooldown:SetAllPoints(b.icon)
            b.top = CreateFrame("Frame", nil, b)
            b.top:SetAllPoints(b)
            b.top:SetFrameLevel(b.cooldown:GetFrameLevel() + 2)
            local sock = b.top:CreateTexture(nil, "ARTWORK")
            sock:SetAllPoints()
            sock:SetTexture(MEDIA .. "sb_socket")
            b.glow = b.top:CreateTexture(nil, "OVERLAY")
            b.glow:SetPoint("CENTER")
            b.glow:SetSize(CHAMBER * 1.15, CHAMBER * 1.15)
            b.glow:SetTexture(MEDIA .. "sb_socket_glow")
            b.glow:SetBlendMode("ADD")
            b.count:SetParent(b.top)
            b.count:SetDrawLayer("OVERLAY", 7)
            b.count:ClearAllPoints()
            b.count:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -4, 4)
            b.painted = true
        else
        local frame = b:CreateTexture(nil, "BACKGROUND")
        frame:SetAllPoints()
        frame:SetTexture(MEDIA .. "slot.tga")
        b.glow = b:CreateTexture(nil, "OVERLAY")
        b.glow:SetAllPoints()
        b.glow:SetTexture(MEDIA .. "slot_glow.tga")
        b.glow:SetBlendMode("ADD")
        end
        b:HookScript("OnEnter", function() hub.caption:SetText(slot.label) end)
        b:HookScript("OnLeave", function() hub.caption:SetText("") end)
        -- using an item leaves the ring open (the author, 22 Dec): it closes only
        -- from its centre or from the on-screen button
        R.Register(b)
        R.chambers[slot.key] = b
    end

    button:SetFrameRef("ring", ring)
    button:SetAttribute("_onclick", [[
        if button == "LeftButton" then
            local ring = self:GetFrameRef("ring")
            if ring:IsShown() then ring:Hide() else ring:Show() end
        end
    ]])

    R.button, R.ring, R.hub = button, ring, hub
    C:Refresh()
    R.Layout()
    R.WriteAll()
end

-- The ring is centred on its button; near a screen edge some chambers would
-- be off screen and out of reach. So it is shifted inward by what sticks out.
-- It holds secure buttons: in a fight it stays where it last was.
function R.KeepOnScreen()
    local ring, button = R.ring, R.button
    if not ring or not button or InCombatLockdown() then return end
    local ok, err = pcall(function()
        local x, y = button:GetCenter()
        local w, h = ring:GetSize()
        local scale = button:GetEffectiveScale() / UIParent:GetEffectiveScale()
        local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
        if not (x and y and w and h and sw and sh) or w <= 0 or sw <= 0 or scale <= 0 then return end
        x, y, w, h = x * scale, y * scale, w * scale / 2 + 4, h * scale / 2 + 4
        local dx, dy = 0, 0
        if w * 2 <= sw then
            if x - w < 0 then dx = w - x elseif x + w > sw then dx = sw - w - x end
        end
        if h * 2 <= sh then
            if y - h < 0 then dy = h - y elseif y + h > sh then dy = sh - h - y end
        end
        dx, dy = math.floor(dx / scale + 0.5), math.floor(dy / scale + 0.5)
        if dx == ring.shiftX and dy == ring.shiftY then return end
        ring.shiftX, ring.shiftY = dx, dy
        ring:ClearAllPoints()
        ring:SetPoint("CENTER", button, "CENTER", dx, dy)
    end)
    if not ok then ns:Diag("ring.clamp", tostring(err)) end
end

-- Places a chamber for every group that is shown (the core groups, plus any
-- optional group you carry something from), from twelve o'clock clockwise.
-- Chambers are secure buttons, so this waits for the end of combat.
function R.Layout()
    if not R.ring then return end
    local slots = C:VisibleSlots()
    local keys = {}
    for i, slot in ipairs(slots) do keys[i] = slot.key end
    local signature = table.concat(keys, ",")
    if signature == R.layoutSignature then return end
    if InCombatLockdown() then
        ns:AfterCombat("ring-layout", R.Layout)
        return
    end
    R.layoutSignature = signature
    local n = #slots
    local radius = RingRadius(n)
    R.ring:SetSize(2 * radius + CHAMBER, 2 * radius + CHAMBER)
    if WheelArt() then
        -- every socket sits inside the bronze rim, on the dark field
        local d = (2 * radius + CHAMBER + 10) / WHEEL_FIELD
        R.disc:SetSize(d, d)
    else
        R.disc:SetSize(2 * radius + CHAMBER + 10, 2 * radius + CHAMBER + 10)
    end
    for _, b in pairs(R.chambers) do b:Hide() end
    for i, slot in ipairs(slots) do
        local angle = math.pi / 2 - (i - 1) * 2 * math.pi / n
        local b = R.chambers[slot.key]
        b:ClearAllPoints()
        b:SetPoint("CENTER", R.ring, "CENTER", radius * math.cos(angle), radius * math.sin(angle))
        b:Show()
    end
end

local function Paint()
    if not R.button then return end
    R.Layout()
    for slotKey, b in pairs(R.chambers) do
        local st = C.state[slotKey]
        if st then
            R.PaintUseButton(b, st)
            local slot = D.slotByKey[slotKey]
            local wantsBuff = slot.kind == "buff" or slot.kind == "weapon"
            b.glow:SetShown(wantsBuff and st.active)
        end
    end
    local have, want = C:Summary()
    R.button.badge:SetText(("%d/%d"):format(have, want))
    if have == want then
        R.button.badge:SetTextColor(0.3, 1, 0.3)
    else
        R.button.badge:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    end
end

local function ApplyShown()
    if not R.button then return end
    ns:AfterCombat("ring-shown", function()
        local shown = ns:GetOption("consumables.ring") and true or false
        R.button:SetShown(shown)
        if not shown then R.ring:Hide() end
    end)
end

function R:Toggle()
    if not R.ring then return end
    if InCombatLockdown() then
        ns:Print("the ring opens from its button in combat")
        return
    end
    R.ring:SetShown(not R.ring:IsShown())
end

ns:RegisterModule("ring", {
    events = {
        PLAYER_LOGIN = function()
            -- the ring is made of secure buttons: after a login or /reload
            -- in a fight it is built when the fight ends
            ns:AfterCombat("ring-build", function()
                Build()
                ApplyShown()
            end)
        end,
        PLAYER_REGEN_DISABLED = function() R.HidePicker() end,
    },
    onInit = function()
        C:OnChange(Paint)
        C:OnChange(PaintPicker)
    end,
    onOptionChanged = function(path)
        if path == "consumables.ring" then ApplyShown() end
    end,
    slash = {
        ring = { desc = "open the consumables ring; 'reset' moves its button back", run = function(args)
            if args == "reset" and not InCombatLockdown() and R.button then
                ns.cdb.consumables.ringPoint = nil
                R.button:ClearAllPoints()
                R.button:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 220)
                return
            end
            R:Toggle()
        end },
    },
    dump = function()
        local n = 0
        for _ in pairs(R.chambers or {}) do n = n + 1 end
        return { ("button %s, %d chambers, ring %s"):format(R.button and "built" or "missing", n,
            R.ring and (R.ring:IsShown() and "open" or "closed") or "-") }
    end,
})
