-------------------------------------------------------------------------------
-- Shockblessed -- Looks.lua
--
-- The Transmog tab: your character in the storm hall on the left; on the right
-- either whole outfits (grouped, with what fans say about them) or single
-- pieces slot by slot. Click one and the model wears it. Nothing is equipped
-- and nothing in your bags is touched: the model is a dressing room.
--
-- The outfit you put together is remembered per character (ns.cdb.looks);
-- which list is open is kept in ns.cdb.looksView.
-------------------------------------------------------------------------------
local _, ns = ...

local M = {}
ns.Looks = M

local T = ns.Theme
local C = T.C

local MODEL_H = 470
local MIN_W = 560
local GAP = 12
local OUTFIT_H, OPT_H = 30, 34
local OUTFIT_ROWS, OPT_ROWS = 7, 8

M.width = 856        -- used by the old Guide.lua host only

local function Saved()
    local db = ns.cdb or {}
    db.looks = db.looks or {}
    return db.looks
end

local function View()
    local db = ns.cdb or {}
    db.looksView = db.looksView or {}
    return db.looksView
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

-- What the model should wear on top of the player's own gear: nothing at all
-- ("Undress", remembered in the view), or the saved pieces.
local function Wear()
    local model = M.model
    if not model then return end
    if View().bare then
        pcall(model.Undress, model)
        return
    end
    for _, slot in ipairs(ns.LooksData.slots) do
        local id = Saved()[slot.key]
        if id == 0 then
            pcall(model.UndressSlot, model, slot.inv)
        elseif id then
            TryOn(Find(slot.key, id))
        end
    end
end

--- Dress the model as the player, then put the saved outfit on top. A model
--- that is still loading can drop pieces, so the outfit goes on once now and
--- once more when the model reports it has loaded (or, on a client without
--- that script, on the next frame).
local dressing = 0
function M:Dress()
    local model = M.model
    if not model then return end
    dressing = dressing + 1
    local token = dressing
    local ran = false          -- once only: trying a piece on must never start this again
    local function Again()
        if ran then return end
        ran = true
        if token == dressing and M.model == model then Wear() end
    end
    local scripted = false
    if model.HasScript and model.SetScript then
        local ok, has = pcall(model.HasScript, model, "OnModelLoaded")
        if ok and has then
            scripted = pcall(model.SetScript, model, "OnModelLoaded", Again)
        end
    end
    pcall(model.SetUnit, model, "player")
    Wear()
    if not scripted and C_Timer and C_Timer.After then C_Timer.After(0, Again) end
end

-- The painted hall behind the character (the author's art, shared with the
-- character window skin). It sits above a flat fill, like all art.
local function Hall(box, width, height)
    T.Fill(box, C.sunken, 1, "BACKGROUND", -8)
    if T.ArtOn() then
        local pic = box:CreateTexture(nil, "BACKGROUND", nil, -6)
        pcall(pic.SetTexture, pic, T.MEDIA .. "sb_ui_char_backdrop")
        pic:SetPoint("TOPLEFT", 2, -2)
        pic:SetPoint("BOTTOMRIGHT", -2, 2)
        -- the painting is 895 x 1120: cut its sides, never squash it
        local show = math.min(1, (width / height) / (895 / 1120))
        pic:SetTexCoord(0.5 - show / 2, 0.5 + show / 2, 0, 1)
        T.Glow(box, C.goldL, 0.10, 260, "CENTER", 0, -40, -5)
    end
    local top = CreateFrame("Frame", nil, box)
    top:SetAllPoints()
    top:SetFrameLevel(box:GetFrameLevel() + 5)
    local F = T.FRAME
    if not T.Slice(top, "frame", F[1], F[1], F[2], F[4], "BORDER", 1, 1) then T.Border(top, C.bronze, 0.9) end
end

-- One dressing room model for the whole session. The client never frees a
-- frame, so every visit moves this one into the new page instead of making
-- another (the Gear page does the same with its model).
local keptModel
local function PlaceModel(model, box)
    model:SetParent(box)
    model:ClearAllPoints()
    model:SetPoint("TOPLEFT", 4, -4)
    model:SetPoint("BOTTOMRIGHT", -4, 4)
    model:SetFrameLevel(box:GetFrameLevel() + 1)
    model:Show()
end

local function BuildModel(parent, width)
    local box = CreateFrame("Frame", nil, parent)
    box:SetPoint("TOPLEFT", 0, 0)
    box:SetSize(width, MODEL_H)
    Hall(box, width, MODEL_H)

    if keptModel then
        if pcall(PlaceModel, keptModel, box) then return keptModel end
        keptModel = nil        -- it would not move: make a new one below
    end
    local ok, model = pcall(CreateFrame, "DressUpModel", nil, box)
    if not ok or type(model) ~= "table" or type(model.TryOn) ~= "function" then
        local text = T.Text(box, "body", nil, true)
        text:SetPoint("CENTER")
        text:SetWidth(width - 40)
        text:SetText("This client did not give the addon a dressing room model. The list still shows where each piece comes from.")
        ns:Diag("looks.model", "no DressUpModel")
        return nil
    end
    PlaceModel(model, box)
    keptModel = model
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
-- What an outfit is made of
-------------------------------------------------------------------------------
local function FindSet(key)
    for _, s in ipairs(ns.LooksData.sets) do
        if s.key == key then return s end
    end
end

--- The outfit's choice for one slot: an entry, 0 (hidden) or nil (as worn).
--- Second result: true when a piece is still loading and may change this.
local function Pick(set, slotKey)
    local waiting = false
    for _, id in ipairs(set.pick and set.pick[slotKey] or {}) do
        if id == 0 then return 0, waiting end
        local entry = Find(slotKey, id)
        if entry and Usable(entry) then return entry, waiting end
        if entry and State(entry) == "wait" then waiting = true end
    end
    for _, entry in ipairs(ns.LooksData.items[slotKey] or {}) do
        if entry.set == set.key then
            if Usable(entry) then return entry, waiting end
            if State(entry) == "wait" then waiting = true end
        end
    end
    return set.bare and 0 or nil, waiting
end

--- Every piece an outfit asks for (first choice per slot), shown or not.
local function Pieces(set)
    local out = {}
    for _, slot in ipairs(ns.LooksData.slots) do
        local pick = Pick(set, slot.key)
        if type(pick) ~= "table" then
            pick = nil
            for _, id in ipairs(set.pick and set.pick[slot.key] or {}) do
                if id == 0 then break end
                pick = pick or Find(slot.key, id)
            end
            if not pick then
                for _, entry in ipairs(ns.LooksData.items[slot.key] or {}) do
                    if entry.set == set.key then pick = entry break end
                end
            end
        end
        if pick then out[#out + 1] = { slot = slot, entry = pick } end
    end
    return out
end
M.Pieces = Pieces

-- total, owned, and pieces the client does not know
local function Count(set)
    local total, owned, unknown = 0, 0, 0
    for _, p in ipairs(Pieces(set)) do
        total = total + 1
        if p.entry.id and Owned(p.entry.id) then owned = owned + 1 end
        if State(p.entry) == nil then unknown = unknown + 1 end
    end
    return total, owned, unknown
end

-------------------------------------------------------------------------------
-- Tooltips
-------------------------------------------------------------------------------
local function PieceTip(owner, entry)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local state = State(entry)
    if state == "ok" then
        GameTooltip:SetItemByID(entry.id)
    else
        GameTooltip:SetText(entry.name, 1, 1, 1)
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine("Where: " .. entry.src, C.goldL[1], C.goldL[2], C.goldL[3], true)
    if state == nil then
        GameTooltip:AddLine("The client does not know this item under this name, so it cannot be previewed.",
            C.text2[1], C.text2[2], C.text2[3], true)
    elseif state == "wait" then
        GameTooltip:AddLine("Loading from the server. Hover again in a moment.", C.text2[1], C.text2[2], C.text2[3], true)
    end
    GameTooltip:Show()
end

local function OutfitTip(owner, set)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(set.label, C.heading[1], C.heading[2], C.heading[3])
    for _, p in ipairs(Pieces(set)) do
        local note = State(p.entry) == nil and T.Hex("text3", "  no preview")
            or (p.entry.id and Owned(p.entry.id) and T.Hex("good", "  owned")) or ""
        GameTooltip:AddLine(p.slot.label .. ": " .. p.entry.name .. note, 1, 1, 1)
        GameTooltip:AddLine(p.entry.src, C.text2[1], C.text2[2], C.text2[3], true)
    end
    if set.url then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Read at " .. set.url:gsub("^https?://", ""), C.text3[1], C.text3[2], C.text3[3], true)
    end
    GameTooltip:Show()
end

-------------------------------------------------------------------------------
-- Small widgets
-------------------------------------------------------------------------------
local function Row(parent, width, height)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height)
    b.sel = T.Fill(b, C.teal, 0.16, "BACKGROUND", 1)
    b.sel:Hide()
    b.mark = b:CreateTexture(nil, "BORDER")
    b.mark:SetPoint("TOPLEFT")
    b.mark:SetPoint("BOTTOMLEFT")
    b.mark:SetWidth(2)
    b.mark:SetColorTexture(C.teal[1], C.teal[2], C.teal[3], 1)
    b.mark:Hide()
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(C.goldL[1], C.goldL[2], C.goldL[3], 0.07)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    function b:Select(on)
        self.sel:SetShown(on)
        self.mark:SetShown(on)
    end
    return b
end

-- Buttons side by side, all the same width.
local function Strip(parent, y, width, list, click)
    local gap = 4
    local w = math.floor((width - gap * (#list - 1)) / #list)
    local out = {}
    for i, o in ipairs(list) do
        local b = T.Button(parent, o.label, "secondary", w, function() click(o.key) end, 22)
        b:SetPoint("TOPLEFT", (i - 1) * (w + gap), y)
        b.key = o.key
        if (b.label:GetStringWidth() or 0) > w - 6 then b.label:SetFontObject(T.Font("small")) end
        out[i] = b
    end
    return out
end

-- "1 / 3" with an arrow on each side
local function Pager(parent, width, y, turn)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", 0, y)
    f:SetSize(width, 20)
    local back = T.Button(f, "<", "ghost", 26, function() turn(-1) end, 20)
    back:SetPoint("LEFT")
    local on = T.Button(f, ">", "ghost", 26, function() turn(1) end, 20)
    on:SetPoint("RIGHT")
    f.text = T.Text(f, "small")
    f.text:SetPoint("CENTER")
    function f:Set(page, pages)
        self:SetShown(pages > 1)
        self.text:SetText(("%d / %d"):format(page, pages))
    end
    return f
end

-------------------------------------------------------------------------------
-- Painting
-------------------------------------------------------------------------------
local function PaintOutfits()
    local v = View()
    for _, b in ipairs(M.groupTabs) do b:SetSelected(b.key == M.group) end
    local list = {}
    for _, s in ipairs(ns.LooksData.sets) do
        if s.group == M.group then list[#list + 1] = s end
    end
    for i, row in ipairs(M.outfitRows) do
        local set = list[i]
        row.set = set
        row:SetShown(set ~= nil)
        if set then
            local total, owned, unknown = Count(set)
            row.name:SetText(set.label)
            row:Select(v.outfit == set.key)
            if unknown >= total then
                row.meta:SetText(T.Hex("text3", "no preview"))
            elseif unknown > 0 then
                row.meta:SetText(T.Hex("warn", ("%d of %d pieces show"):format(total - unknown, total)))
            elseif owned > 0 then
                row.meta:SetText(T.Hex("good", ("own %d of %d"):format(owned, total)))
            else
                row.meta:SetText(("%d pieces"):format(total))
            end
        end
    end
    local set = FindSet(v.outfit)
    if not set then
        M.info.title:SetText(v.bare and "Undressed" or "Pick an outfit")
        M.info.body:SetText("Click one to try it on. Hover over it to see every piece and where it comes from.")
        return
    end
    M.info.title:SetText(set.label)
    local lines = { set.look, T.Hex("text2", ns.LooksData.wear[set.wear] or "") }
    if set.group == "later" then lines[2] = T.Hex("warn", "Its Classic source is not in Forever yet: to look at only.") end
    -- an outfit this client can only partly show says so, before the fan notes
    local total, _, unknown = Count(set)
    if total > 0 and unknown >= total then
        lines[#lines + 1] = T.Hex("warn", ("0 of %d pieces show. This client does not know them under these names."):format(total))
    elseif unknown > 0 then
        lines[#lines + 1] = T.Hex("warn", ("%d of %d pieces show. Hover over the outfit to see which are missing."):format(total - unknown, total))
    end
    if set.fans then lines[#lines + 1] = T.Hex("text2", set.fans) end
    M.info.body:SetText(table.concat(lines, "\n"))
end

local function PaintPieces()
    local data, saved = ns.LooksData, Saved()
    for _, b in ipairs(M.slotRows) do
        local id = saved[b.slot.key]
        b:Select(M.open == b.slot.key)
        b.label:SetTextColor(unpack(id and C.goldL or C.text))
        b.dot:SetShown(id ~= nil)
    end
    local list = { "worn", "hide" }
    for _, entry in ipairs(data.items[M.open] or {}) do list[#list + 1] = entry end
    local pages = math.max(1, math.ceil(#list / OPT_ROWS))
    M.page = math.max(1, math.min(M.page or 1, pages))
    M.pager:Set(M.page, pages)
    local chosen = saved[M.open]
    for i, row in ipairs(M.optRows) do
        local entry = list[(M.page - 1) * OPT_ROWS + i]
        row.entry = entry
        row:SetShown(entry ~= nil)
        if entry == "worn" then
            row.name:SetText("As worn")
            row.src:SetText("What you have equipped in this slot.")
            row.name:SetTextColor(unpack(C.text))
            row:Select(chosen == nil)
        elseif entry == "hide" then
            row.name:SetText("Hidden")
            row.src:SetText("Nothing in this slot.")
            row.name:SetTextColor(unpack(C.text))
            row:Select(chosen == 0)
        elseif entry then
            local state = State(entry)
            row.name:SetText((entry.id and Owned(entry.id) and T.Hex("good", "Owned  ") or "")
                .. (state == nil and T.Hex("text3", "No preview  ") or "") .. entry.name)
            row.name:SetTextColor(unpack(state == nil and C.text2 or C.text))
            row.src:SetText(entry.src)
            row:Select(chosen ~= nil and chosen == entry.id)
        end
    end
end

local function Paint()
    if not M.frame then return end
    if M.undress and M.undress.SetSelected then M.undress:SetSelected(View().bare == true) end
    local pieces = View().mode == "pieces"
    for _, b in ipairs(M.modeTabs) do b:SetSelected((b.key == "pieces") == pieces) end
    M.outfitPane:SetShown(not pieces)
    M.piecePane:SetShown(pieces)
    if pieces then PaintPieces() else PaintOutfits() end
end

-------------------------------------------------------------------------------
-- Choosing
-------------------------------------------------------------------------------
local function Choose(slotKey, entry)
    if type(entry) == "table" and not Usable(entry) then return end       -- nothing to show on the model
    M.waiting = nil
    View().outfit = nil                    -- it is your own mix now
    View().bare = nil
    if entry == "hide" then
        Saved()[slotKey] = 0
    else
        Saved()[slotKey] = type(entry) == "table" and entry.id or nil
    end
    if type(entry) ~= "table" or not TryOn(entry) then M:Dress() end
    Paint()
end

--- Put on a whole outfit. It replaces what was picked before: slots the
--- outfit says nothing about go back to what you wear (or stay bare).
function M:ApplySet(key)
    local set = FindSet(key)
    if not set then return end
    local saved, waiting = Saved(), false
    for _, slot in ipairs(ns.LooksData.slots) do
        local pick, wait = Pick(set, slot.key)
        saved[slot.key] = type(pick) == "table" and pick.id or pick
        waiting = waiting or wait
    end
    View().outfit = key
    View().bare = nil
    M.waiting = waiting and key or nil     -- finish when the item data arrives
    M:Dress()
    Paint()
end

function M:Reset()
    local saved = Saved()
    for k in pairs(saved) do saved[k] = nil end
    View().outfit, M.waiting = nil, nil
    View().bare = nil
    M:Dress()
    Paint()
end

--- "Undress" is a state of its own: nothing on, no outfit picked. It stays
--- that way through redraws and reloads until an outfit, a piece or
--- "What I wear" is chosen.
function M:Undress()
    local saved = Saved()
    for k in pairs(saved) do saved[k] = nil end
    View().outfit, M.waiting = nil, nil
    View().bare = true
    M:Dress()
    Paint()
end

-------------------------------------------------------------------------------
-- Build
-------------------------------------------------------------------------------
local function BuildOutfits(pane, width)
    M.groupTabs = Strip(pane, 0, width, ns.LooksData.groups, function(key)
        M.group = key
        Paint()
    end)
    M.outfitRows = {}
    for i = 1, OUTFIT_ROWS do
        local row = Row(pane, width, OUTFIT_H)
        row:SetPoint("TOPLEFT", 0, -30 - (i - 1) * OUTFIT_H)
        row.meta = T.Text(row, "meta")
        row.meta:SetPoint("RIGHT", -8, 0)
        row.meta:SetJustifyH("RIGHT")
        row.name = T.Text(row, "name")
        row.name:SetPoint("LEFT", 10, 0)
        row.name:SetPoint("RIGHT", row.meta, "LEFT", -8, 0)
        if row.name.SetMaxLines then row.name:SetMaxLines(1) end      -- a long name ends in an ellipsis
        row:SetScript("OnClick", function(self) M:ApplySet(self.set.key) end)
        row:SetScript("OnEnter", function(self) OutfitTip(self, self.set) end)
        M.outfitRows[i] = row
    end
    local y = -30 - OUTFIT_ROWS * OUTFIT_H - 8
    local info = CreateFrame("Frame", nil, pane)
    info:SetPoint("TOPLEFT", 0, y)
    info:SetSize(width, MODEL_H - 40 - 28 + y)
    T.Fill(info, C.sunken, 0.55, "BACKGROUND", 1)
    T.Border(info, C.bronzeD, 0.9)
    info.title = T.Text(info, "card")
    info.title:SetPoint("TOPLEFT", 10, -8)
    info.title:SetPoint("RIGHT", -10, 0)
    info.body = T.Text(info, "body", nil, true)
    info.body:SetPoint("TOPLEFT", 10, -30)
    info.body:SetPoint("BOTTOMRIGHT", -10, 6)      -- text that does not fit ends in an ellipsis inside the box
    if info.body.SetJustifyV then info.body:SetJustifyV("TOP") end
    info.body:SetSpacing(3)
    M.info = info
end

local function BuildPieces(pane, width)
    local cols, gap, h = 4, 4, 22
    local w = math.floor((width - gap * (cols - 1)) / cols)
    M.slotRows = {}
    for i, slot in ipairs(ns.LooksData.slots) do
        local b = Row(pane, w, h)
        local col, line = (i - 1) % cols, math.floor((i - 1) / cols)
        b:SetPoint("TOPLEFT", col * (w + gap), -line * (h + gap))
        b.slot = slot
        T.Fill(b, C.sunken, 0.6, "BACKGROUND", 0)
        T.Border(b, C.bronzeD, 0.9)
        b.label = T.Text(b, "meta")
        b.label:SetPoint("LEFT", 8, 0)
        b.label:SetText(slot.label)
        b.dot = b:CreateTexture(nil, "ARTWORK")      -- this slot was changed
        b.dot:SetSize(4, 4)
        b.dot:SetPoint("RIGHT", -5, 0)
        b.dot:SetColorTexture(C.goldL[1], C.goldL[2], C.goldL[3], 1)
        b:SetScript("OnClick", function()
            M.open, M.page = slot.key, 1
            Paint()
        end)
        M.slotRows[i] = b
    end
    local y = -math.ceil(#ns.LooksData.slots / cols) * (h + gap) - 4
    M.optRows = {}
    for i = 1, OPT_ROWS do
        local row = Row(pane, width, OPT_H)
        row:SetPoint("TOPLEFT", 0, y - (i - 1) * OPT_H)
        row.name = T.Text(row, "body")
        row.name:SetPoint("TOPLEFT", 10, -3)
        row.name:SetPoint("RIGHT", -6, 0)
        row.src = T.Text(row, "small")
        row.src:SetPoint("TOPLEFT", 10, -18)
        row.src:SetPoint("RIGHT", -6, 0)
        row.src:SetTextColor(C.text2[1], C.text2[2], C.text2[3])
        -- one line each: a long source ends in an ellipsis; the tooltip has it in full
        for _, fs in ipairs({ row.name, row.src }) do
            if fs.SetMaxLines then fs:SetMaxLines(1) end
        end
        row:SetScript("OnClick", function(self) Choose(M.open, self.entry) end)
        row:SetScript("OnEnter", function(self)
            if type(self.entry) == "table" then PieceTip(self, self.entry) end
        end)
        M.optRows[i] = row
    end
    M.pager = Pager(pane, width, y - OPT_ROWS * OPT_H - 2, function(step)
        M.page = (M.page or 1) + step
        Paint()
    end)
end

--- Draws the page `width` wide and returns its height.
function M.Draw(frame, width)
    M:Release()
    local data = ns.LooksData
    width = math.max(MIN_W, width)
    M.frame = frame
    M.open = M.open or "chest"
    M.group = M.group or (FindSet(View().outfit) or {}).group or "paladin"
    for _, list in pairs(data.items) do            -- ask the client for every piece up front
        for _, entry in ipairs(list) do State(entry) end
    end

    local modelW = math.min(360, math.floor(width * 0.42))
    M.model = BuildModel(frame, modelW)

    -- under the model: a way back
    local bw = math.floor((modelW - 6) / 2)
    local reset = T.Button(frame, "What I wear", "secondary", bw, function() M:Reset() end)
    reset:SetPoint("TOPLEFT", 0, -(MODEL_H + 8))
    local undress = T.Button(frame, "Undress", "secondary", bw, function() M:Undress() end)
    undress:SetPoint("LEFT", reset, "RIGHT", 6, 0)
    M.undress = undress
    local hint = T.Text(frame, "small")
    hint:SetPoint("LEFT", undress, "RIGHT", GAP + 2, 0)
    hint:SetPoint("RIGHT", frame, "RIGHT", -4, 0)
    hint:SetText("Drag the model to turn it. Nothing is equipped or bought.")

    -- the lists
    local side = CreateFrame("Frame", nil, frame)
    side:SetPoint("TOPLEFT", modelW + GAP, 0)
    side:SetSize(width - modelW - GAP, MODEL_H)
    T.Surface(side)
    local inner = width - modelW - GAP - 20
    local body = CreateFrame("Frame", nil, side)
    body:SetPoint("TOPLEFT", 10, -10)
    body:SetSize(inner, MODEL_H - 20)
    M.modeTabs = Strip(body, 0, inner, { { key = "outfits", label = "Whole outfits" }, { key = "pieces", label = "Single pieces" } },
        function(key)
            View().mode = key
            Paint()
        end)
    local function Pane()
        local f = CreateFrame("Frame", nil, body)
        f:SetPoint("TOPLEFT", 0, -32)
        f:SetSize(inner, MODEL_H - 52)
        return f
    end
    M.outfitPane, M.piecePane = Pane(), Pane()
    BuildOutfits(M.outfitPane, inner)
    BuildPieces(M.piecePane, inner)

    -- good to know
    local y = -(MODEL_H + 44)
    local card = T.Card(frame, "Good to know")
    card:SetPoint("TOPLEFT", 0, y)
    card:SetWidth(width)
    local cy = card.top
    for _, note in ipairs(data.notes) do
        local fs = T.Text(card, "body", nil, true)
        fs:SetPoint("TOPLEFT", 14, cy)
        fs:SetWidth(width - 28)
        fs:SetText(T.Hex("goldL", note[1] .. ".") .. " " .. note[2])
        cy = cy - math.max(14, fs:GetStringHeight() or 28) - 8
    end
    card:SetHeight(-cy + 6)

    Paint()
    if M.model and frame:IsVisible() then M:Dress() end
    return -y + card:GetHeight() + 8
end

-- the page Guide.lua hosts under the painted banner
if ns.Pages then
    ns.Pages.looks = function(frame, width) return M.Draw(frame, width) end
end

--- The old host in Guide.lua: a bare frame of M.width, no banner of its own.
function M.Build(frame)
    local body = ns.Guide and ns.Guide.body
    local width = body and body.frame and body.frame:GetWidth()
    width = math.max(MIN_W, (width or M.width) - 24)
    frame:SetWidth(width)
    local top = 0
    if T.ART.hero_looks and T.ArtOn() then
        local hero = T.Hero(frame, "looks", 96, "Transmog", "Whole outfits and single pieces, tried on your own character.")
        hero:SetPoint("TOPLEFT")
        hero:SetWidth(width)
        top = 106
    end
    local page = CreateFrame("Frame", nil, frame)
    page:SetPoint("TOPLEFT", 0, -top)
    page:SetSize(width, 600)
    local height = M.Draw(page, width)
    page:SetHeight(height)
    M.frame = frame
    return height + top
end

function M:Release()
    M.model, M.frame, M.slotRows, M.optRows, M.outfitRows = nil, nil, nil, nil, nil
    M.modeTabs, M.groupTabs, M.outfitPane, M.piecePane, M.info, M.pager = nil, nil, nil, nil, nil, nil
    M.undress = nil
end

-- your own gear changed while the tab is open: dress the model again
ns:On("UNIT_MODEL_CHANGED", function(_, unit)
    if unit ~= "player" or M.redress then return end
    if not (M.model and M.frame and M.frame:IsVisible()) then return end
    M.redress = true
    C_Timer.After(0.2, function()
        M.redress = nil
        if M.model and M.frame and M.frame:IsVisible() then M:Dress() end
    end)
end)

-- item data arriving late: finish the outfit and repaint
ns:On("GET_ITEM_INFO_RECEIVED", function()
    if M.frame and M.frame:IsVisible() and not M.repaint then
        M.repaint = true
        C_Timer.After(0.3, function()
            M.repaint = nil
            if not M.frame then return end
            if M.waiting then M:ApplySet(M.waiting) else Paint() end
        end)
    end
end)
