-------------------------------------------------------------------------------
-- Shockblessed -- Looks.lua
--
-- The Transmog tab: your character on the left, one row per slot on the right.
-- Click a slot, click a piece, and the model wears it. Nothing is equipped and
-- nothing in your bags is touched: the model is a dressing room.
--
-- The outfit you put together is remembered per character (ns.cdb.looks).
-------------------------------------------------------------------------------
local _, ns = ...

local M = {}
ns.Looks = M

local FLAT = "Interface\\Buttons\\WHITE8X8"
local ACCENT = { 0.85, 0.47, 0.34 }
local CREAM  = { 0.94, 0.93, 0.90 }
local MUTED  = { 0.69, 0.68, 0.65 }
local DIM    = { 0.53, 0.52, 0.50 }
local GREEN  = { 0.55, 0.75, 0.47 }
local RAISED = { 0.19, 0.18, 0.17 }
local BORDER = { 0.24, 0.23, 0.21 }

local MODEL_W, MODEL_H = 300, 470
local LIST_X = MODEL_W + 24
local SLOT_H, OPT_H = 24, 36

M.width = 856

local function Saved()
    local db = ns.cdb or {}
    db.looks = db.looks or {}
    return db.looks
end

-------------------------------------------------------------------------------
-- Items: an id is used only when the client knows it under the same name
-------------------------------------------------------------------------------
local function ClientName(id)
    local get = C_Item and C_Item.GetItemInfo or GetItemInfo
    if not get then return nil end
    local ok, name = pcall(get, id)
    if ok and type(name) == "string" then return name end
    return nil
end

local function NameMatches(entry, name)
    name = name:lower()
    if name == entry.name:lower() then return true end
    for _, alias in ipairs(entry.names or {}) do
        if name == alias:lower() then return true end
    end
    return false
end

--- "ok" (preview works), "wait" (client is still loading the item), or nil.
local function State(entry)
    local id = entry.id
    if type(id) ~= "number" then return nil end
    if C_Item and C_Item.DoesItemExistByID then
        local ok, exists = pcall(C_Item.DoesItemExistByID, id)
        if ok and exists == false then return nil end
    end
    local name = ClientName(id)
    if not name then
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
        return "wait"
    end
    if not NameMatches(entry, name) then return nil end
    return "ok"
end
M.State = State

--- Can the model wear it now? Ids from Forever databases are trusted while the
--- client is still loading them; Classic ids wait until the name is confirmed.
local function Usable(entry)
    local state = State(entry)
    return state == "ok" or (state == "wait" and not entry.classic)
end

local function Find(slotKey, id)
    for _, entry in ipairs(ns.LooksData.items[slotKey] or {}) do
        if entry.id == id then return entry end
    end
end

local function Owned(id)
    local count = C_Item and C_Item.GetItemCount or GetItemCount
    if not count then return false end
    local ok, n = pcall(count, id, true)
    return ok and type(n) == "number" and n > 0
end

-------------------------------------------------------------------------------
-- The model
-------------------------------------------------------------------------------
local function TryOn(entry)
    local model = M.model
    if not (model and entry and Usable(entry)) then return false end
    local ok, err = pcall(model.TryOn, model, "item:" .. entry.id)
    if not ok then
        ns:Diag("looks.tryon", "TryOn failed: " .. tostring(err))
        return false
    end
    ns:Diag("looks.tryon", "TryOn ok, item " .. entry.id)
    return true
end

--- Dress the model as the player, then put the saved outfit on top.
function M:Dress()
    local model = M.model
    if not model then return end
    pcall(model.SetUnit, model, "player")
    for _, slot in ipairs(ns.LooksData.slots) do
        local id = Saved()[slot.key]
        if id == 0 then
            pcall(model.UndressSlot, model, slot.inv)
        elseif id then
            TryOn(Find(slot.key, id))
        end
    end
end

local function BuildModel(parent)
    local box = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    box:SetPoint("TOPLEFT", 0, 0)
    box:SetSize(MODEL_W, MODEL_H)
    box:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
    box:SetBackdropColor(0.09, 0.09, 0.09, 1)
    box:SetBackdropBorderColor(BORDER[1], BORDER[2], BORDER[3], 1)

    local ok, model = pcall(CreateFrame, "DressUpModel", nil, box)
    if not ok or type(model) ~= "table" or type(model.TryOn) ~= "function" then
        local text = box:CreateFontString(nil, "OVERLAY")
        text:SetFontObject("ShockblessedFontBody")
        text:SetPoint("CENTER")
        text:SetWidth(MODEL_W - 40)
        text:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
        text:SetText("This client did not give the addon a dressing room model. The list still shows where each piece comes from.")
        ns:Diag("looks.model", "no DressUpModel")
        return nil
    end
    model:SetPoint("TOPLEFT", 1, -1)
    model:SetPoint("BOTTOMRIGHT", -1, 1)
    ns:Diag("looks.model", "DressUpModel created")

    -- drag to turn
    local angle, lastX = 0, nil
    model:EnableMouse(true)
    model:SetScript("OnMouseDown", function(self)
        lastX = GetCursorPosition()
        self:SetScript("OnUpdate", function()
            local x = GetCursorPosition()
            if lastX then
                angle = angle + (x - lastX) * 0.01
                pcall(self.SetFacing, self, angle)
            end
            lastX = x
        end)
    end)
    model:SetScript("OnMouseUp", function(self)
        lastX = nil
        self:SetScript("OnUpdate", nil)
    end)
    -- a model dressed while hidden stays empty, so dress on every show
    model:SetScript("OnShow", function() M:Dress() end)
    return model
end

-------------------------------------------------------------------------------
-- Small widgets
-------------------------------------------------------------------------------
local function Text(parent, font, color)
    local fs = parent:CreateFontString(nil, "OVERLAY")
    fs:SetFontObject(font)
    fs:SetJustifyH("LEFT")
    fs:SetWordWrap(false)
    fs:SetTextColor(color[1], color[2], color[3])
    return fs
end

local function Row(parent, height)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(height)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.05)
    b.mark = b:CreateTexture(nil, "BACKGROUND")
    b.mark:SetPoint("TOPLEFT")
    b.mark:SetPoint("BOTTOMLEFT")
    b.mark:SetWidth(2)
    b.mark:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 1)
    b.mark:Hide()
    return b
end

local function Pill(parent, label, click)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
    b:SetBackdropColor(RAISED[1], RAISED[2], RAISED[3], 1)
    b:SetBackdropBorderColor(BORDER[1], BORDER[2], BORDER[3], 1)
    b.text = Text(b, "ShockblessedFontSmall", CREAM)
    b.text:SetPoint("CENTER")
    b.text:SetText(label)
    b:SetSize(math.max(60, (b.text:GetStringWidth() or 60) + 18), 22)
    b:SetScript("OnEnter", function(self) self:SetBackdropBorderColor(ACCENT[1], ACCENT[2], ACCENT[3], 1) end)
    b:SetScript("OnLeave", function(self) self:SetBackdropBorderColor(BORDER[1], BORDER[2], BORDER[3], 1) end)
    b:SetScript("OnClick", click)
    return b
end

local function ShowTooltip(owner, entry)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local state = State(entry)
    if state == "ok" then
        GameTooltip:SetItemByID(entry.id)
    else
        GameTooltip:SetText(entry.name, 1, 1, 1)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Where: " .. entry.src, ACCENT[1], ACCENT[2], ACCENT[3], true)
    if state == nil then
        GameTooltip:AddLine("The client does not know this item under this name, so it cannot be previewed.",
            MUTED[1], MUTED[2], MUTED[3], true)
    elseif state == "wait" then
        GameTooltip:AddLine("Loading from the server. Hover again in a moment.", MUTED[1], MUTED[2], MUTED[3], true)
    end
    GameTooltip:Show()
end

-------------------------------------------------------------------------------
-- Painting
-------------------------------------------------------------------------------
local function PaintSlots()
    for _, row in ipairs(M.slotRows or {}) do
        local id = Saved()[row.slot.key]
        local entry = id and Find(row.slot.key, id)
        row.mark:SetShown(M.open == row.slot.key)
        if id == 0 then
            row.value:SetText("hidden")
            row.value:SetTextColor(MUTED[1], MUTED[2], MUTED[3])
        elseif entry then
            row.value:SetText(entry.name)
            row.value:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
        else
            row.value:SetText("as worn")
            row.value:SetTextColor(DIM[1], DIM[2], DIM[3])
        end
    end
end

local function PaintOptions()
    local data = ns.LooksData
    local list = { false, "hide" }               -- false = "as worn"
    for _, entry in ipairs(data.items[M.open] or {}) do list[#list + 1] = entry end
    local chosen = Saved()[M.open]
    for i, row in ipairs(M.optRows) do
        local entry = list[i]
        if entry == nil then
            row:Hide()
        else
            row.entry = entry or nil
            row:Show()
            if entry == "hide" then
                row.name:SetText("Hidden")
                row.src:SetText("Show nothing in this slot.")
                row.name:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
                row.mark:SetShown(chosen == 0)
            elseif entry == false then
                row.name:SetText("As worn")
                row.src:SetText("Show what you have equipped in this slot.")
                row.name:SetTextColor(CREAM[1], CREAM[2], CREAM[3])
                row.mark:SetShown(chosen == nil)
            else
                local state = State(entry)
                local owned = entry.id and Owned(entry.id)
                row.name:SetText(entry.name .. (owned and "  |cff8cbf78owned|r" or "")
                    .. (state == nil and "  |cff87857fno preview|r" or ""))
                local c = state == nil and MUTED or CREAM
                row.name:SetTextColor(c[1], c[2], c[3])
                row.src:SetText(entry.src)
                row.mark:SetShown(chosen ~= nil and chosen == entry.id)
            end
        end
    end
    for _, slot in ipairs(data.slots) do
        if slot.key == M.open then M.optTitle:SetText(slot.label:upper()) end
    end
end

local function Paint()
    PaintSlots()
    PaintOptions()
end

local function Choose(slotKey, entry)
    if entry == "hide" then
        Saved()[slotKey] = 0
        M:Dress()
        return Paint()
    end
    if entry and not Usable(entry) then return end       -- nothing to show on the model
    Saved()[slotKey] = entry and entry.id or nil
    if entry then
        if not TryOn(entry) then M:Dress() end
    else
        M:Dress()
    end
    Paint()
end

function M:ApplySet(key)
    local set
    for _, s in ipairs(ns.LooksData.sets) do
        if s.key == key then set = s end
    end
    for _, slot in ipairs(ns.LooksData.slots) do
        for _, id in ipairs(set and set.pick and set.pick[slot.key] or {}) do
            local entry = id ~= 0 and Find(slot.key, id)
            if id == 0 or (entry and Usable(entry)) then
                Saved()[slot.key] = id
                break
            end
        end
        for _, entry in ipairs(ns.LooksData.items[slot.key] or {}) do
            if entry.set == key and Usable(entry) then
                Saved()[slot.key] = entry.id
                break
            end
        end
    end
    M:Dress()
    Paint()
end

function M:Reset()
    local saved = Saved()
    for k in pairs(saved) do saved[k] = nil end
    M:Dress()
    Paint()
end

-------------------------------------------------------------------------------
-- Build
-------------------------------------------------------------------------------
function M.Build(frame)
    local data = ns.LooksData
    M.frame = frame
    M.open = M.open or "chest"
    M.model = BuildModel(frame)
    for _, list in pairs(data.items) do            -- ask the client for every piece up front
        for _, entry in ipairs(list) do State(entry) end
    end

    local width = M.width - LIST_X
    local y = 0

    -- under the model: what the mouse does, and a way back
    local reset = Pill(frame, "Back to what I wear", function() M:Reset() end)
    reset:SetPoint("TOPLEFT", 0, -(MODEL_H + 8))
    local undress = Pill(frame, "Undress", function()
        if M.model then pcall(M.model.Undress, M.model) end
    end)
    undress:SetPoint("LEFT", reset, "RIGHT", 6, 0)
    local hint = Text(frame, "ShockblessedFontSmall", DIM)
    hint:SetPoint("TOPLEFT", 0, -(MODEL_H + 38))
    hint:SetWidth(MODEL_W)
    hint:SetWordWrap(true)
    hint:SetText("Drag the model to turn it. This only changes the preview. Nothing is equipped.")

    -- whole outfits
    local head = Text(frame, "ShockblessedFontSection", ACCENT)
    head:SetPoint("TOPLEFT", LIST_X, y)
    head:SetText("WHOLE OUTFITS")
    y = y - 18
    local x = LIST_X
    for _, set in ipairs(data.sets) do
        local pill = Pill(frame, set.label, function() M:ApplySet(set.key) end)
        if x + pill:GetWidth() > M.width then
            x = LIST_X
            y = y - 26
        end
        pill:SetPoint("TOPLEFT", x, y)
        x = x + pill:GetWidth() + 6
    end
    y = y - 36

    -- one row per slot
    local slotsHead = Text(frame, "ShockblessedFontSection", ACCENT)
    slotsHead:SetPoint("TOPLEFT", LIST_X, y)
    slotsHead:SetText("SLOTS")
    y = y - 18
    M.slotRows = {}
    for _, slot in ipairs(data.slots) do
        local row = Row(frame, SLOT_H)
        row:SetPoint("TOPLEFT", LIST_X, y)
        row:SetWidth(width)
        row.slot = slot
        row.label = Text(row, "ShockblessedFontBody", MUTED)
        row.label:SetPoint("LEFT", 10, 0)
        row.label:SetWidth(90)
        row.label:SetText(slot.label)
        row.value = Text(row, "ShockblessedFontBody", CREAM)
        row.value:SetPoint("LEFT", 104, 0)
        row.value:SetPoint("RIGHT", -6, 0)
        row:SetScript("OnClick", function()
            M.open = slot.key
            Paint()
        end)
        M.slotRows[#M.slotRows + 1] = row
        y = y - SLOT_H
    end
    y = y - 14

    -- the pieces for the open slot
    M.optTitle = Text(frame, "ShockblessedFontSection", ACCENT)
    M.optTitle:SetPoint("TOPLEFT", LIST_X, y)
    y = y - 18
    local most = 0
    for _, list in pairs(data.items) do most = math.max(most, #list) end
    M.optRows = {}
    for i = 1, most + 2 do
        local row = Row(frame, OPT_H)
        row:SetPoint("TOPLEFT", LIST_X, y - (i - 1) * OPT_H)
        row:SetWidth(width)
        row.name = Text(row, "ShockblessedFontBody", CREAM)
        row.name:SetPoint("TOPLEFT", 10, -4)
        row.name:SetPoint("RIGHT", -6, 0)
        row.src = Text(row, "ShockblessedFontSmall", DIM)
        row.src:SetPoint("TOPLEFT", 10, -20)
        row.src:SetPoint("RIGHT", -6, 0)
        row:SetScript("OnClick", function(self) Choose(M.open, self.entry) end)
        row:SetScript("OnEnter", function(self)
            if type(self.entry) == "table" then ShowTooltip(self, self.entry) end
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        M.optRows[i] = row
    end
    y = y - (most + 2) * OPT_H - 14

    -- what cannot be shown
    local notesHead = Text(frame, "ShockblessedFontSection", ACCENT)
    notesHead:SetPoint("TOPLEFT", LIST_X, y)
    notesHead:SetText("NOT ON THE MODEL")
    y = y - 18
    for _, note in ipairs(data.notes) do
        local fs = Text(frame, "ShockblessedFontSmall", MUTED)
        fs:SetPoint("TOPLEFT", LIST_X, y)
        fs:SetWidth(width)
        fs:SetWordWrap(true)
        fs:SetText(("|cfff0ede6%s.|r %s"):format(note[1], note[2]))
        y = y - math.max(28, (fs:GetStringHeight() or 28) + 6)
    end

    Paint()
    if M.model and frame:IsVisible() then M:Dress() end
    return math.max(-y, MODEL_H + 80)
end

function M:Release()
    M.model, M.frame, M.slotRows, M.optRows, M.optTitle = nil, nil, nil, nil, nil
end

-- item data arriving late: repaint so "no preview" and names settle
ns:On("GET_ITEM_INFO_RECEIVED", function()
    if M.frame and M.optRows and M.frame:IsVisible() and not M.repaint then
        M.repaint = true
        C_Timer.After(0.3, function()
            M.repaint = nil
            if M.frame and M.optRows then Paint() end
        end)
    end
end)
