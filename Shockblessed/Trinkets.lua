-------------------------------------------------------------------------------
-- Shockblessed -- Trinkets.lua
--
-- A small bar with your two trinkets that stays on screen:
--   * left click uses the trinket (secure, works in combat)
--   * hovering (or right-click, by setting) opens a list panel above it with
--     every trinket in your bags, best first by its grade in GearData (S, A,
--     B, C), then by item level. Each row shows grade, effect, cooldown and
--     an arrow for better / worse than what you wear. Click: this slot;
--     right-click: the other slot; Shift-hover: the game's full tooltip
--   * right-click pins the flyout open; right-click again closes it
--   * trinkets cannot be swapped in combat: a click in combat queues the swap
--     ("queued" on the button) and it happens the moment combat ends
--   * greyed "ghost" icons show top-graded trinkets you do not own yet, with
--     where they drop in the tooltip (Settings: show missing BiS)
--
-- Options: ShockblessedDB.trinkets; position: ShockblessedCharDB.trinketPoint.
-------------------------------------------------------------------------------
local _, ns = ...

local M = {}
ns.Trinkets = M

local SLOTS = { 13, 14 }
local GHOST_GRADES = { S = true, A = true }
local GRADE_RANK = { S = 1, A = 2, B = 3, C = 4, X = 6 }

local holder, buttons, flyouts = nil, {}, {}
local queued = {}          -- slot -> { link =, name = }
local pinned = nil         -- slot whose flyout is pinned open

local function DB() return ns.db.trinkets end
local function T() return ns.Theme end

-------------------------------------------------------------------------------
-- Data
-------------------------------------------------------------------------------
local gradeById, gradeByName, trinketList

local function Index()
    if gradeById then return end
    gradeById, gradeByName, trinketList = {}, {}, {}
    local gear = ns.GearData and ns.GearData.gear or {}
    for _, g in ipairs(gear) do
        if g.slot == "Trinkets" then
            for _, o in ipairs(g.options or {}) do
                if o.id then gradeById[o.id] = o end
                if o.name then gradeByName[o.name:lower()] = o end
                trinketList[#trinketList + 1] = o
            end
        end
    end
end

function M.GradeOf(id, name)
    Index()
    return (id and gradeById[id]) or (name and gradeByName[name:lower()]) or nil
end

local function GetInfoInstant(id)
    local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not fn then return nil end
    local ok, itemID, _, _, equipLoc, icon = pcall(fn, id)
    if not ok then return nil end
    return itemID, equipLoc, icon
end

local function ItemLevel(link)
    local fn = (C_Item and C_Item.GetDetailedItemLevelInfo) or GetDetailedItemLevelInfo
    local ok, lvl = pcall(fn or function() end, link)
    return ok and tonumber(lvl) or 0
end

local function ItemName(id, link)
    local fn = (C_Item and C_Item.GetItemNameByID) or nil
    local name = fn and fn(id)
    if not name and link then name = link:match("%[(.-)%]") end
    return name
end

local function ContainerSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then return C_Container.GetContainerNumSlots(bag) or 0 end
    return GetContainerNumSlots and GetContainerNumSlots(bag) or 0
end

local function ContainerItem(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local info = C_Container.GetContainerItemInfo(bag, slot)
        if info then return info.itemID, info.hyperlink, info.iconFileID end
        return nil
    end
end

-- Every trinket in the bags: { id, link, icon, name, bag, slot, grade, ilvl }
function M.BagTrinkets()
    local list = {}
    for bag = 0, (tonumber(NUM_BAG_SLOTS) or 4) do
        for slot = 1, ContainerSlots(bag) do
            local id, link, icon = ContainerItem(bag, slot)
            if id then
                local _, equipLoc, icon2 = GetInfoInstant(id)
                if equipLoc == "INVTYPE_TRINKET" then
                    local name = ItemName(id, link)
                    local g = M.GradeOf(id, name)
                    list[#list + 1] = { id = id, link = link, icon = icon or icon2, name = name, bag = bag, slot = slot,
                        grade = g and g.grade, info = g, ilvl = ItemLevel(link or id) }
                end
            end
        end
    end
    table.sort(list, function(a, b)
        local ra, rb = GRADE_RANK[a.grade or ""] or 5, GRADE_RANK[b.grade or ""] or 5
        if ra ~= rb then return ra < rb end
        if a.ilvl ~= b.ilvl then return a.ilvl > b.ilvl end
        return (a.name or "") < (b.name or "")
    end)
    return list
end

local function Equipped(slot)
    local id = GetInventoryItemID("player", slot)
    if not id then return nil end
    local link = GetInventoryItemLink("player", slot)
    local name = ItemName(id, link)
    local g = M.GradeOf(id, name)
    return { id = id, link = link, name = name, icon = GetInventoryItemTexture("player", slot),
        grade = g and g.grade, info = g }
end
M.Equipped = Equipped

-- Top-graded trinkets you neither wear nor carry, usable by Kaladin.
function M.Missing()
    Index()
    local have = {}
    for _, s in ipairs(SLOTS) do
        local id = GetInventoryItemID("player", s)
        if id then have[id] = true end
    end
    for _, t in ipairs(M.BagTrinkets()) do have[t.id] = true end
    local out = {}
    for _, o in ipairs(trinketList) do
        if o.id and GHOST_GRADES[o.grade] and not have[o.id] and o.grade ~= "X" then out[#out + 1] = o end
    end
    return out
end

-------------------------------------------------------------------------------
-- Swapping
-------------------------------------------------------------------------------
local function Equip(item, slot)
    local fn = (C_Item and C_Item.EquipItemByName) or EquipItemByName
    if not fn then return end
    fn(item.link or item.id, slot)
end

function M.Swap(item, slot)
    if InCombatLockdown() then
        queued[slot] = item
        ns:AfterCombat("trinket" .. slot, function()
            local q = queued[slot]
            queued[slot] = nil
            if q then Equip(q, slot) end
            M.Refresh()
        end)
        ns:Print(("%s will go in the %s trinket slot when combat ends."):format(item.name or "trinket",
            slot == 13 and "top" or "bottom"))
    else
        Equip(item, slot)
    end
    M.Refresh()
end

-------------------------------------------------------------------------------
-- Flyout
-------------------------------------------------------------------------------
local closeAt = {}

local function GradeTag(parent)
    local fs = T().Text(parent, "small", "OVERLAY")
    fs:SetPoint("BOTTOMRIGHT", -2, 2)
    fs:SetJustifyH("RIGHT")
    return fs
end

local function SetGrade(fs, grade)
    if grade then
        local c = T().GRADE[grade] or T().C.text
        fs:SetText(grade)
        fs:SetTextColor(c[1], c[2], c[3])
        fs:Show()
    else
        fs:Hide()
    end
end

-- The picker: a readable list panel above the button. Every row says what
-- the trinket is and does, so nothing needs a hover. Hovering only lights
-- the row; Shift-hover shows the game's full tooltip.
--   left-click   equip in the slot this list belongs to
--   right-click  equip in the other trinket slot
local ROW_H, PANEL_W = 36, 300
local ARROW_UP = "Interface\\Buttons\\Arrow-Up-Up"
local ARROW_DOWN = "Interface\\Buttons\\Arrow-Down-Up"

local effectCache = {}
-- one short line: the item's Use effect, else its note, else its source
local function Effect(it)
    if it.id and effectCache[it.id] then return effectCache[it.id] end
    local text
    local getSpell = (C_Item and C_Item.GetItemSpell) or GetItemSpell
    if it.id and getSpell then
        local ok, _, spellID = pcall(getSpell, it.id)
        if ok and spellID and C_Spell and C_Spell.GetSpellDescription then
            local ok2, d = pcall(C_Spell.GetSpellDescription, spellID)
            if ok2 and type(d) == "string" and not ns.IsSecret(d) and d ~= "" then
                d = d:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%s+", " ")
                d = d:match("^(.-%.)%s") or d
                -- the usual Classic wording, shortened
                d = d:gsub("[Ii]ncreases damage and healing done by magical spells and effects by up to (%d+)", "+%1 spell power")
                d = d:gsub("[Ii]ncreases damage done by magical spells and effects by up to (%d+)", "+%1 spell damage")
                d = d:gsub("[Ii]ncreases your chance to hit with spells by (%d+)%%", "+%1%% spell hit")
                if #d > 64 then d = d:sub(1, 61) .. "..." end
                text = "Use: " .. d
            end
        end
    end
    local info = it.info or (it.id and M.GradeOf(it.id, it.name))
    text = text or (info and info.note)
    -- Only real text is kept. "Passive" may just mean the description has not
    -- loaded yet, so that answer is worked out again next time.
    if it.id and text then effectCache[it.id] = text end
    return text or "Passive (equip bonus)"
end

-- seconds left on the item's cooldown in the bags (0 = ready)
local function CooldownLeft(it)
    if not (it.bag and C_Container and C_Container.GetContainerItemCooldown) then return 0 end
    local ok, start, dur = pcall(C_Container.GetContainerItemCooldown, it.bag, it.slot)
    start, dur = ok and ns.Plain(start), ok and ns.Plain(dur)
    if type(start) ~= "number" or type(dur) ~= "number" or start == 0 or dur <= 1.5 then return 0 end
    return math.max(0, start + dur - GetTime())
end

local function Short(sec)
    if sec >= 60 then return ("%dm"):format(math.ceil(sec / 60)) end
    return ("%ds"):format(math.ceil(sec))
end

local function Rank(g) return GRADE_RANK[g or ""] or 5 end

local function Row(fly)
    local C = T().C
    local r = CreateFrame("Button", nil, fly)
    r:SetSize(PANEL_W - 8, ROW_H)
    r:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(C.goldL[1], C.goldL[2], C.goldL[3], 0.10)
    r.icon = T().Icon(r, ROW_H - 6)
    r.icon:SetPoint("LEFT", 3, 0)
    r.name = T().Text(r, "body")
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 8, -1)
    r.name:SetPoint("RIGHT", -64, 0)
    r.effect = T().Text(r, "small")
    r.effect:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -3)
    r.effect:SetPoint("RIGHT", -8, 0)
    r.status = T().Text(r, "meta")
    r.status:SetPoint("TOPRIGHT", -24, -4)
    r.status:SetJustifyH("RIGHT")
    r.arrow = r:CreateTexture(nil, "OVERLAY")
    r.arrow:SetSize(16, 16)
    r.arrow:SetPoint("TOPRIGHT", -4, -2)
    r:SetScript("OnEnter", function(self)
        self.hovered = true
        if IsShiftKeyDown() then M.ShowFullTip(self) end
    end)
    r:SetScript("OnLeave", function(self)
        self.hovered = false
        GameTooltip:Hide()
    end)
    r:SetScript("OnClick", function(self, button)
        if self.ghost or not self.item then return end
        local target = fly.slot
        if button == "RightButton" then target = SLOTS[1] == fly.slot and SLOTS[2] or SLOTS[1] end
        M.Swap(self.item, target)
        if pinned ~= fly.slot then fly:Hide() end
    end)
    return r
end

function M.ShowFullTip(row)
    local it = row.item
    if not it then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    if it.bag then GameTooltip:SetBagItem(it.bag, it.slot)
    elseif it.id and C_Item and C_Item.DoesItemExistByID and C_Item.DoesItemExistByID(it.id) then GameTooltip:SetItemByID(it.id)
    else GameTooltip:SetText(it.name or "?") end
    GameTooltip:Show()
end

local function BuildFlyout(slot, anchor)
    local C = T().C
    local fly = CreateFrame("Frame", nil, UIParent)
    fly.slot = slot
    fly:SetFrameStrata("DIALOG")
    fly:SetClampedToScreen(true)
    fly:SetWidth(PANEL_W)
    fly:Hide()
    T().Fill(fly, C.ink, 0.95)
    T().Border(fly, C.bronze, 0.9)
    fly.title = T().Text(fly, "name")
    if T().ART and T().ART.trinkets and T().ArtOn() then
        local li = fly:CreateTexture(nil, "ARTWORK")
        li:SetSize(16, 16)
        li:SetPoint("TOPLEFT", 8, -6)
        li:SetTexture(T().MEDIA .. "sb_trinkets")
        fly.title:SetPoint("TOPLEFT", 28, -8)
    else
        fly.title:SetPoint("TOPLEFT", 10, -8)
    end
    fly.title:SetTextColor(C.heading[1], C.heading[2], C.heading[3])
    fly.hint = T().Text(fly, "small")
    fly.hint:SetPoint("TOP", fly.title, "BOTTOM", 0, -3)
    fly.hint:SetPoint("LEFT", fly, "LEFT", 10, 0)
    fly.hint:SetText("Click: this slot  ·  Right-click: other slot  ·  Shift: full tooltip")
    fly.rows = {}
    fly.empty = T().Text(fly, "meta")
    fly.empty:SetText("No other trinkets in your bags")
    fly:EnableMouse(true)
    fly.anchor = anchor
    -- close button for a pinned list; Escape closes any list
    local x = CreateFrame("Button", nil, fly)
    x:SetSize(16, 16)
    x:SetPoint("TOPRIGHT", -6, -6)
    T().Fill(x, C.panel2, 1)
    T().Border(x, C.bronze, 0.9)
    local xl = T().Text(x, "small")
    xl:SetPoint("CENTER", 0, 0)
    xl:SetText("x")
    x:SetScript("OnClick", function()
        if pinned == slot then pinned = nil end
        fly:Hide()
    end)
    local name = "ShockblessedTrinketFlyout" .. slot
    _G[name] = fly
    if UISpecialFrames then tinsert(UISpecialFrames, name) end
    fly:SetScript("OnHide", function()
        if pinned == slot then pinned = nil end
        GameTooltip:Hide()
    end)
    -- Shift pressed or released while a row is hovered; cooldowns tick
    local since = 0
    fly:SetScript("OnUpdate", function(self, elapsed)
        local shift = IsShiftKeyDown()
        for _, r in ipairs(self.rows) do
            if r.hovered and r:IsShown() then
                if shift and not GameTooltip:IsOwned(r) then M.ShowFullTip(r)
                elseif not shift and GameTooltip:IsOwned(r) then GameTooltip:Hide() end
            end
        end
        since = since + elapsed
        if since > 1 then
            since = 0
            for _, r in ipairs(self.rows) do if r:IsShown() and r.paintStatus then r:paintStatus() end end
        end
    end)
    return fly
end

local function FillFlyout(fly)
    local C = T().C
    local other = SLOTS[1] == fly.slot and SLOTS[2] or SLOTS[1]
    local worn = Equipped(fly.slot)
    local otherId = GetInventoryItemID("player", other)
    fly.title:SetText((fly.slot == 13 and "Top trinket" or "Bottom trinket") ..
        T().Hex("text2", worn and ("  ·  wearing " .. (worn.name or "?")) or "  ·  empty"))
    local list = {}
    for _, t in ipairs(M.BagTrinkets()) do list[#list + 1] = t end
    if DB().ghosts then
        for _, g in ipairs(M.Missing()) do
            if g.id ~= otherId then list[#list + 1] = { id = g.id, name = g.name, grade = g.grade, info = g, ghost = true } end
        end
    end
    local top = -44
    for i, it in ipairs(list) do
        local r = fly.rows[i] or Row(fly)
        fly.rows[i] = r
        r.item, r.ghost = it, it.ghost
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 4, top - (i - 1) * (ROW_H + 2))
        local icon = it.icon
        if not icon and it.id then local _, _, ic = GetInfoInstant(it.id); icon = ic end
        r.icon:SetIcon(icon or 134400)
        r.icon.tex:SetDesaturated(it.ghost and true or false)
        r.icon:SetAlpha(it.ghost and 0.5 or 1)
        local gc = it.grade and T().GRADE[it.grade]
        r.icon:SetEdge(gc or C.bronze, gc and 0.95 or 0.7)
        local gradeTag = it.grade and T().Hex(it.grade, it.grade .. "  ") or ""
        r.name:SetText(gradeTag .. (it.ghost and T().Hex("text3", it.name or "?") or (it.name or "?")))
        r.effect:SetText(it.ghost and T().Hex("text3", "Not owned: " .. ((it.info and it.info.src) or "see Gear page"))
            or Effect(it))
        -- better or worse than what this slot wears, by grade
        local wr, ir = Rank(worn and worn.grade), Rank(it.grade)
        if it.ghost or not worn or wr == ir then
            r.arrow:Hide()
        else
            r.arrow:SetTexture(ir < wr and ARROW_UP or ARROW_DOWN)
            local c = ir < wr and C.good or C.bad
            r.arrow:SetVertexColor(c[1], c[2], c[3])
            r.arrow:Show()
        end
        function r:paintStatus()
            if self.ghost then self.status:SetText(""); return end
            local id = self.item.id
            local q = (queued[fly.slot] and queued[fly.slot].id == id) or (queued[other] and queued[other].id == id)
            local left = CooldownLeft(self.item)
            self.status:SetText(q and T().Hex("warn", "queued") or
                (left > 0 and T().Hex("text2", Short(left)) or T().Hex("good", "ready")))
        end
        r:paintStatus()
        r:Show()
    end
    for i = #list + 1, #fly.rows do fly.rows[i]:Hide() end
    fly.empty:ClearAllPoints()
    fly.empty:SetPoint("TOPLEFT", 10, top - 4)
    fly.empty:SetShown(#list == 0)
    local h = -top + math.max(1, #list) * (ROW_H + 2) + 6
    fly:SetSize(PANEL_W, h)
    fly:ClearAllPoints()
    fly:SetPoint("BOTTOM", fly.anchor, "TOP", 0, 6)
end

local function OpenFlyout(slot)
    local fly = flyouts[slot]
    if not fly then return end
    for s, other in pairs(flyouts) do if s ~= slot and pinned ~= s then other:Hide() end end
    FillFlyout(fly)
    closeAt[slot] = nil
    fly:Show()
end

local function CloseFlyout(slot)
    if flyouts[slot] then flyouts[slot]:Hide() end
    closeAt[slot] = nil
end

-------------------------------------------------------------------------------
-- The bar
-------------------------------------------------------------------------------
local function UpdateButton(b)
    local e = Equipped(b.slot)
    b.item = e
    b.icon:SetIcon(e and e.icon or (b.plate and (T().MEDIA .. "sb_slotrune")) or 134400)
    b.icon.tex:SetDesaturated(not e)
    local gc = e and e.grade and T().GRADE[e.grade]
    b.icon:SetEdge(gc or T().C.bronze, 0.95)
    SetGrade(b.grade, e and e.grade)
    b.queued:SetShown(queued[b.slot] ~= nil)
    local ok, start, duration, enable = pcall(GetInventoryItemCooldown, "player", b.slot)
    if ok and start then pcall(b.cd.SetCooldown, b.cd, start, duration) end
end

local function SavePoint()
    local p, _, rp, x, y = holder:GetPoint()
    ns.cdb.trinketPoint = { point = p, rel = rp, x = x, y = y }
end

local function ApplyPoint()
    local pt = ns.cdb.trinketPoint or {}
    holder:ClearAllPoints()
    holder:SetPoint(pt.point or "BOTTOM", UIParent, pt.rel or "BOTTOM", pt.x or 220, pt.y or 140)
end

-- With the painted slot plate each button sits in the plate's round window:
-- the plate is drawn 1.56x the button, so buttons stand further apart.
local PLATE = 1.56
local function PlateOn()
    local Th = T()
    return Th.ART and Th.ART.slot and Th.ArtOn() and true or false
end
local function Layout()
    if not holder then return end
    local size = DB().size
    local art = PlateOn()
    local step = art and math.floor(size * PLATE + 2) or (size + 4)
    local pad = art and math.floor(size * (PLATE - 1) / 2 + 1) or 4
    holder:SetSize(pad * 2 + step + size, art and math.floor(size * PLATE + 2) or (size + 8))
    if holder.bg then holder.bg:SetShown(not art) end
    if holder.edge and holder.edge.SetShown then holder.edge:SetShown(not art) end
    for i, b in ipairs(buttons) do
        b:SetSize(size, size)
        b:ClearAllPoints()
        b:SetPoint("LEFT", holder, "LEFT", pad + (i - 1) * step, 0)
        if b.plate then b.plate:SetSize(size * PLATE, size * PLATE) end
    end
end

local function NewButton(slot, index)
    local size = DB().size
    local b = CreateFrame("Button", "ShockblessedTrinket" .. slot, holder, "SecureActionButtonTemplate")
    b.slot = slot
    b:SetSize(size, size)
    b:SetPoint("LEFT", holder, "LEFT", 4 + (index - 1) * (size + 4), 0)
    b:RegisterForClicks("AnyUp", "AnyDown")
    b:SetAttribute("type1", "macro")
    b:SetAttribute("macrotext1", "/use " .. slot)
    b.icon = T().Icon(b, size)
    b.icon:SetAllPoints()
    b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
    b.cd:SetPoint("TOPLEFT", 1, -1)
    b.cd:SetPoint("BOTTOMRIGHT", -1, 1)
    if b.cd.SetDrawEdge then b.cd:SetDrawEdge(false) end
    -- a plain frame above the wheel: a Cooldown frame draws its own regions
    -- only while a cooldown runs (live 22 Dec: plate and grade were invisible)
    b.cd:SetFrameLevel(b.icon:GetFrameLevel() + 2)
    b.top = CreateFrame("Frame", nil, b)
    b.top:SetAllPoints(b)
    b.top:SetFrameLevel(b.cd:GetFrameLevel() + 2)
    if PlateOn() then
        b.plate = b.top:CreateTexture(nil, "ARTWORK")
        b.plate:SetTexture(T().MEDIA .. "sb_slot")
        b.plate:SetPoint("CENTER", b, "CENTER", 0, 0)
        b.plate:SetSize(size * PLATE, size * PLATE)
        if b.icon.edge and b.icon.edge.Hide then pcall(b.icon.edge.Hide, b.icon.edge) end
    end
    b.grade = GradeTag(b)
    b.grade:SetParent(b.top)
    b.queued = T().Text(b.top, "small")
    b.queued:SetPoint("TOP", 0, -2)
    b.queued:SetText(T().Hex("warn", "queued"))
    b.queued:Hide()
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 1, 1, 0.12)
    b:HookScript("OnEnter", function(self)
        -- with the hover list, the list itself says what is worn: no
        -- tooltip on top of it (Shift shows the item tooltip)
        -- In a fight the list never opens by hover: nothing can be swapped
        -- there and the panel would cover the world. Right-click still opens
        -- it, to queue a swap.
        local hover = DB().flyout == "hover" and not InCombatLockdown()
        if hover and not IsShiftKeyDown() then
            OpenFlyout(slot)
            return
        end
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        if GetInventoryItemID("player", slot) then GameTooltip:SetInventoryItem("player", slot)
        else GameTooltip:SetText(slot == 13 and "Top trinket slot (empty)" or "Bottom trinket slot (empty)") end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Left click: use.  Right-click: pin the list open.", 0.42, 0.86, 0.80, true)
        if hover then GameTooltip:AddLine("Hover to choose another trinket.", 0.42, 0.86, 0.80, true) end
        GameTooltip:Show()
        if hover then OpenFlyout(slot) end
    end)
    b:HookScript("OnLeave", function()
        GameTooltip:Hide()
        if pinned ~= slot then closeAt[slot] = GetTime() + 0.35 end
    end)
    b:HookScript("OnMouseUp", function(_, button)
        if button ~= "RightButton" then return end
        if pinned == slot then
            pinned = nil
            CloseFlyout(slot)
        else
            if pinned then CloseFlyout(pinned) end
            pinned = slot
            OpenFlyout(slot)
        end
    end)
    flyouts[slot] = BuildFlyout(slot, b)
    return b
end

local function Build()
    if holder then return end
    local size = DB().size
    holder = CreateFrame("Frame", "ShockblessedTrinketBar", UIParent)
    holder:SetSize(size * 2 + 12, size + 8)
    holder:SetClampedToScreen(true)
    holder:SetMovable(true)
    holder.bg = T().Fill(holder, T().C.ink, 0.75)
    holder.edge = T().Border(holder, T().C.bronzeD, 1)
    ApplyPoint()
    for i, slot in ipairs(SLOTS) do buttons[i] = NewButton(slot, i) end
    Layout()

    -- drag handle shown while unlocked; it sits over the buttons
    holder.drag = CreateFrame("Frame", nil, holder)
    holder.drag:SetAllPoints()
    holder.drag:SetFrameLevel(holder:GetFrameLevel() + 20)
    T().Fill(holder.drag, T().C.teal, 0.25)
    local dl = T().Text(holder.drag, "small")
    dl:SetPoint("CENTER")
    dl:SetText("drag")
    holder.drag:EnableMouse(true)
    holder.drag:RegisterForDrag("LeftButton")
    holder.drag:SetScript("OnDragStart", function() if not InCombatLockdown() then holder:StartMoving() end end)
    holder.drag:SetScript("OnDragStop", function()
        -- the bar holds secure buttons: a drag that a fight interrupted is
        -- finished when the fight ends
        ns:AfterCombat("trinket-dragstop", function() holder:StopMovingOrSizing(); SavePoint() end)
    end)
    holder.drag:Hide()

    -- flyouts close by themselves: a list that is not pinned goes away
    -- once the mouse has been off both it and its button for a moment,
    -- whatever enter/leave events the client sent (or didn't)
    local away = {}
    -- MouseIsOver is gone on this client: use the frame method
    local function Over(f)
        if not f then return false end
        if f.IsMouseOver then
            local ok, v = pcall(f.IsMouseOver, f)
            if ok and not ns.IsSecret(v) then return v and true or false end
        end
        return true   -- can't tell: keep it open rather than flicker
    end
    holder:SetScript("OnUpdate", function(_, elapsed)
        for slot, fly in pairs(flyouts) do
            if fly:IsShown() and pinned ~= slot then
                local over = Over(fly) or Over(fly.anchor)
                away[slot] = over and 0 or ((away[slot] or 0) + elapsed)
                if away[slot] > 0.35 then CloseFlyout(slot); away[slot] = 0 end
            else
                away[slot] = 0
            end
        end
    end)
end

function M.Refresh()
    if not holder then return end
    for _, b in ipairs(buttons) do UpdateButton(b) end
    for slot, fly in pairs(flyouts) do
        if fly:IsShown() then FillFlyout(fly) end
    end
end

local function ApplyShown()
    if not ns.db then return end
    -- Building makes secure buttons, so that too waits for the end of a fight
    -- (a /reload in combat, or switching the bar on for the first time there).
    ns:AfterCombat("trinket-bar", function()
        if DB().enabled then Build() end
        if not holder then return end
        holder:SetShown(DB().enabled)
        holder:SetScale(DB().scale or 1)
        holder.drag:SetShown(not DB().locked)
        M.Refresh()
    end)
end
M.Apply = ApplyShown

function M.IsShown() return holder and holder:IsShown() or false end

-------------------------------------------------------------------------------
-- Module
-------------------------------------------------------------------------------
M.onInit = function() end

M.events = {
    PLAYER_ENTERING_WORLD = ApplyShown,
    PLAYER_EQUIPMENT_CHANGED = function(_, slot) if slot == 13 or slot == 14 then M.Refresh() end end,
    BAG_UPDATE_DELAYED = function() M.Refresh() end,
    BAG_UPDATE_COOLDOWN = function() M.Refresh() end,
    PLAYER_REGEN_DISABLED = function()
        -- a list left open by hover would cover the screen in a fight
        for slot in pairs(flyouts) do if pinned ~= slot then CloseFlyout(slot) end end
    end,
}

M.onOptionChanged = function(path)
    if path:find("^trinkets%.") then
        if path == "trinkets.size" and holder then
            ns:AfterCombat("trinket-size", function()
                Layout()
            end)
        end
        ApplyShown()
    end
end

M.slash = {
    trinkets = {
        desc = "trinket bar: on|off|lock|unlock|reset",
        run = function(args)
            local a = (args or ""):match("^%s*(%S*)"):lower()
            if a == "lock" or a == "unlock" then
                ns:SetOption("trinkets.locked", a == "lock")
                ns:Print("trinket bar " .. (a == "lock" and "locked" or "unlocked: drag it, then /sb trinkets lock"))
            elseif a == "reset" then
                ns.cdb.trinketPoint = nil
                if holder then ns:AfterCombat("trinket-reset", ApplyPoint) end
                ns:Print("trinket bar moved back")
            else
                local v = ns:ParseToggle(args)
                if v == nil then v = not DB().enabled end
                ns:SetOption("trinkets.enabled", v)
                ns:Print("trinket bar " .. (v and "on" or "off"))
            end
        end,
    },
}

M.dump = function()
    local bag = M.BagTrinkets()
    local names = {}
    for _, t in ipairs(bag) do names[#names + 1] = (t.name or t.id) .. (t.grade and (" " .. t.grade) or "") end
    local e13, e14 = Equipped(13), Equipped(14)
    return {
        ("bar=%s locked=%s flyout=%s ghosts=%s"):format(tostring(holder and holder:IsShown()),
            tostring(DB().locked), tostring(DB().flyout), tostring(DB().ghosts)),
        ("worn: %s / %s"):format(e13 and (e13.name or e13.id) or "-", e14 and (e14.name or e14.id) or "-"),
        ("in bags (%d): %s"):format(#bag, table.concat(names, ", ")),
    }
end

ns:RegisterModule("Trinkets", M)
