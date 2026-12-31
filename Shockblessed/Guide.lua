-------------------------------------------------------------------------------
-- Shockblessed -- Guide.lua
--
-- The main window: Overview, Activities, Gear (the character sheet),
-- Trinkets, Consumables, Transmog, plus Settings and Help. The frame follows
-- the Forever Guide addon's layout (see the Window section, Theme.lua); each
-- page is scrolled by AceGUI-3.0 (Libs\AceGUI-3.0, from the Ace3 project).
-- The new pages are drawn by Pages.lua, the character sheet by
-- CharacterTab.lua, the transmog page by Looks.lua.
--
-- The guide is advisory: it never uses an item and never sends a protected
-- action. Ticks live in ShockblessedDB.ui.guideTicks.
-------------------------------------------------------------------------------
local _, ns = ...

local AceGUI = LibStub("AceGUI-3.0")
local UI = ns.UI

local M = {}
ns.Guide = M

M.tab = "overview"
M.rows = {}            -- live rows of the open page: { fn = function() ... end }


-- Colours follow Theme.lua (Forever Guide palette): gold headings,
-- parchment text, green = done, amber = needs care.
local GOLD  = { 1.00, 0.82, 0.00 }      -- headings
local GREY  = { 0.663, 0.624, 0.545 }   -- secondary text
local WHITE = { 0.925, 0.890, 0.812 }   -- body text (parchment)
local GREEN = { 0.36, 0.77, 0.43 }
local BLUE  = { 0.42, 0.86, 0.80 }
local AMBER = { 0.91, 0.64, 0.23 }
local DIM   = { 0.60, 0.57, 0.50 }
local FLAT = "Interface\\Buttons\\WHITE8X8"

local function NewFont(name, size, spacing)
    local f = CreateFont(name)
    f:SetFont(STANDARD_TEXT_FONT, size, "")
    f:SetSpacing(spacing or 0)
    f:SetShadowColor(0, 0, 0, 0)
    return f
end
local F = {
    title   = NewFont("ShockblessedFontTitle", 20),
    strong  = NewFont("ShockblessedFontStrong", 14, 2),
    body    = NewFont("ShockblessedFontBody", 13, 3),
    small   = NewFont("ShockblessedFontSmall", 11, 2),
    section = NewFont("ShockblessedFontSection", 11),
}

local TICK_ON  = "Interface\\RaidFrame\\ReadyCheck-Ready"
local TICK_OFF = "Interface\\COMMON\\Indicator-Gray"
local COIN     = "Interface\\Icons\\INV_Misc_Coin_16"
local CHARACTER_W, CHARACTER_H = 856, 600

-------------------------------------------------------------------------------
-- Saved state
-------------------------------------------------------------------------------
local function Saved(key)
    local t = UI.Get(key)
    if type(t) ~= "table" then
        t = {}
        UI.Set(key, t)
    end
    return t
end

local function GetTick(key) return Saved("guideTicks")[key] == true end
local function SetTick(key, value) Saved("guideTicks")[key] = value and true or nil end

-- Keys are built from what the row is about, so editing the guide text of
-- another row never loses a tick. Same hash as the first version of the guide.
local function Hash(text)
    local h = 5381
    for i = 1, #text do h = (h * 33 + text:byte(i)) % 4294967296 end
    return string.format("%08x", h)
end

-- Reads a tick, moving it over from the old position-based key if needed.
local function GetTickStable(key, legacy)
    if GetTick(key) then return true end
    if legacy and GetTick(legacy) then
        SetTick(key, true)
        SetTick(legacy, false)
        return true
    end
    return false
end

function M:GetTick(key) return GetTick(key) end
function M:SetTick(key, value) SetTick(key, value) end

-------------------------------------------------------------------------------
-- Items
-------------------------------------------------------------------------------
local function ItemCount(id)
    if type(id) ~= "number" then return 0 end
    return C_Item.GetItemCount(id) or 0
end

--- "equipped" | "bags" | nil
local function ItemState(id)
    if type(id) ~= "number" then return nil end
    local equipped = C_Item.IsEquippedItem or IsEquippedItem
    if equipped and equipped(id) then return "equipped" end
    if ItemCount(id) > 0 then return "bags" end
    return nil
end

function M:ItemState(id) return ItemState(id) end
function M:InvalidateItemCache() end      -- kept for CharacterTab; nothing is cached now

local function Escape(texture, size)
    return ("|T%s:%d|t "):format(tostring(texture), size or 14)
end

local function ItemIcon(id)
    if type(id) ~= "number" then return nil end
    return C_Item.GetItemIconByID(id)
end

local function WithIcon(id, text)
    local icon = ItemIcon(id)
    return icon and (Escape(icon, 16) .. text) or text
end

local function OwnedSuffix(id)
    local state = ItemState(id)
    if state == "equipped" then return "  |cff5cc46eworn|r" end
    if state == "bags" then return "  |cff8cbf78in bags|r" end
    return ""
end

--- Draws each reference's icon in front of the words it names.
local function Decorate(text, refs)
    for _, ref in ipairs(refs or {}) do
        local icon = (ref.kind == "item" and ItemIcon(ref.id)) or (ref.kind == "currency" and COIN) or nil
        if icon and type(ref.at) == "string" then
            local from, pos = 1, nil
            for _ = 1, ref.nth or 1 do
                pos = text:find(ref.at, from, true)
                if not pos then break end
                from = pos + 1
            end
            if pos then text = text:sub(1, pos - 1) .. Escape(icon) .. text:sub(pos) end
        end
    end
    return text
end

local function ItemExists(id)
    if type(id) ~= "number" then return false end
    if C_Item.DoesItemExistByID then return C_Item.DoesItemExistByID(id) ~= false end
    return true
end

local function HideTooltip() GameTooltip:Hide() end

--- The tooltip of a row: the client's own item tooltip for one item, a short
--- list when the row names several things.
local function ShowTooltip(owner, item, refs, extra)
    local items = {}
    if ItemExists(item) then items[#items + 1] = item end
    local reals
    for _, ref in ipairs(refs or {}) do
        if ref.kind == "item" and ItemExists(ref.id) then items[#items + 1] = ref.id end
        if ref.kind == "currency" then reals = ref end
    end
    if #items == 0 and not reals and not extra then return end

    ns.Theme.TipAt(owner, "side")       -- outside the window, beside the row
    if #items == 1 and not reals then
        GameTooltip:SetItemByID(items[1])
    else
        GameTooltip:SetText(#items > 0 and "In this step" or "Shockblessed", GOLD[1], GOLD[2], GOLD[3])
        for _, id in ipairs(items) do
            local name = C_Item.GetItemNameByID(id) or ("item " .. id)
            local n = ItemCount(id)
            GameTooltip:AddDoubleLine(WithIcon(id, name), n > 0 and ("x" .. n) or "none", 1, 1, 1,
                n > 0 and 0.35 or 0.6, n > 0 and 0.85 or 0.6, n > 0 and 0.45 or 0.6)
        end
        if reals then
            local info = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(reals.id)
            local have = info and ns.Plain(info.quantity)
            GameTooltip:AddDoubleLine(Escape(COIN) .. "Tarnished Undermine Reals",
                have and ("you have " .. have) or "", 1, 1, 1, 0.7, 0.7, 0.7)
        end
    end
    for _, line in ipairs(extra or {}) do
        GameTooltip:AddLine(line[1], line[2], line[3], line[4], true)
    end
    GameTooltip:Show()
end

-------------------------------------------------------------------------------
-- Row builders: every page is a list of these
-------------------------------------------------------------------------------
-- A flat button in the window's own style, registered as an AceGUI widget so
-- the library lays it out and recycles it like any other.
do
    local Type, Version = "ShockblessedButton", 1
    local function Paint(self, hover)
        -- disabled = the current choice: teal, like a selected rail row
        local C = ns.Theme.C
        if self.disabled then
            self.frame:SetBackdropColor(C.teal[1], C.teal[2], C.teal[3], 0.28)
            self.frame:SetBackdropBorderColor(C.teal[1], C.teal[2], C.teal[3], 0.9)
            self.text:SetTextColor(1, 1, 1)
        else
            self.frame:SetBackdropColor(C.panel2[1], C.panel2[2], C.panel2[3], 1)
            local e = hover and C.goldL or C.bronze
            self.frame:SetBackdropBorderColor(e[1], e[2], e[3], 1)
            self.text:SetTextColor(C.tealL[1], C.tealL[2], C.tealL[3])
        end
    end
    local methods = {
        OnAcquire = function(self)
            self:SetHeight(26)
            self:SetWidth(160)
            self:SetDisabled(false)
            self:SetText("")
        end,
        SetText = function(self, text) self.text:SetText(text) end,
        SetDisabled = function(self, disabled)
            self.disabled = disabled and true or false
            self.frame:EnableMouse(not self.disabled)
            Paint(self)
        end,
    }
    local function Constructor()
        local frame = CreateFrame("Button", nil, UIParent, "BackdropTemplate")
        frame:Hide()
        frame:SetBackdrop({ bgFile = FLAT, edgeFile = FLAT, edgeSize = 1 })
        local text = frame:CreateFontString(nil, "OVERLAY")
        text:SetFontObject(F.small)
        text:SetPoint("CENTER")
        local widget = { frame = frame, text = text, type = Type }
        for name, fn in pairs(methods) do widget[name] = fn end
        frame:SetScript("OnEnter", function() Paint(widget, true) end)
        frame:SetScript("OnLeave", function() Paint(widget, false) end)
        frame:SetScript("OnClick", function()
            PlaySound(SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or 856)
            widget:Fire("OnClick")
        end)
        return AceGUI:RegisterAsWidget(widget)
    end
    AceGUI:RegisterWidgetType(Type, Constructor, Version)
end

local function Line(page, text, color, font)
    local w = AceGUI:Create("Label")
    w:SetFullWidth(true)
    w:SetFontObject(font or F.body)
    color = color or WHITE
    w:SetColor(color[1], color[2], color[3])
    w:SetText(text)
    page:AddChild(w)
    return w
end

local function Gap(page)
    return Line(page, " ", WHITE, F.small)
end

--- A section label: small, upper case, in the accent, with air above it.
local function Heading(page, text)
    Gap(page)
    return Line(page, text:upper(), GOLD, F.section)
end

--- The top of a page: what this page is, then one line on how to use it.
local function Title(page, title, lead)
    Line(page, title, WHITE, F.title)
    if lead and lead ~= "" then Line(page, lead, GREY, F.body) end
end

--- A line that stands out: the one thing to do next.
local function Callout(page, label, text, color)
    color = color or GOLD
    return Line(page, ("|cff%02x%02x%02x%s|r  %s"):format(color[1] * 255, color[2] * 255, color[3] * 255,
        label:upper(), text), WHITE, F.strong)
end

--- A line that is recomputed when bags, ticks or timers change.
local function Live(page, key, fn)
    local w = Line(page, "", GOLD, F.strong)
    local function Paint()
        local text, color = fn()
        color = color or GOLD
        w:SetColor(color[1], color[2], color[3])
        w:SetText(text or "")
        return text
    end
    M.rows[key] = { fn = Paint }
    Paint()
    return w
end

--- A row with a tooltip and an optional click.
local function Row(page, text, opts)
    local w = AceGUI:Create("InteractiveLabel")
    w:SetFullWidth(true)
    w:SetFontObject(F.body)
    w:SetText(text)
    w:SetCallback("OnEnter", function(widget) ShowTooltip(widget.frame, opts.item, opts.refs, opts.extra) end)
    w:SetCallback("OnLeave", HideTooltip)
    if opts.click then
        w:SetHighlight(FLAT)
        w.highlight:SetVertexColor(1, 1, 1, 0.05)
        w:SetCallback("OnClick", opts.click)
    end
    page:AddChild(w)
    return w
end

--- A row you tick. An item row is also ticked by owning the item.
local function Tick(page, key, text, opts)
    opts = opts or {}
    local w
    local function Paint()
        local owned = opts.item and ItemState(opts.item) ~= nil
        local on = owned or GetTickStable(key, opts.legacy)
        w:SetImage(on and TICK_ON or TICK_OFF)
        w:SetImageSize(16, 16)
        local c = on and DIM or WHITE
        w:SetColor(c[1], c[2], c[3])
        w:SetText(text .. (opts.item and OwnedSuffix(opts.item) or ""))
    end
    opts.click = function()
        SetTick(key, not GetTick(key))
        Paint()
        M:RepaintProgress()
    end
    w = Row(page, text, opts)
    local rowKey = "tick:" .. key
    while M.rows[rowKey] do rowKey = rowKey .. "+" end      -- an item listed twice keeps both rows live
    M.rows[rowKey] = { fn = Paint }
    Paint()
    return w
end

local function Button(page, text, width, click)
    local w = AceGUI:Create("ShockblessedButton")
    w:SetText(text)
    w:SetWidth(width)
    w:SetCallback("OnClick", click)
    page:AddChild(w)
    return w
end

local function CountTicks(keys)
    local n = 0
    for _, key in ipairs(keys) do
        if GetTick(key) then n = n + 1 end
    end
    return n
end

function M:RepaintProgress()
    for _, row in pairs(self.rows) do row.fn() end
end

-- Bag and equipment events arrive in bursts, and most of them change nothing
-- a page shows (a looted grey, a used bandage). A page is only drawn again
-- when its signature changed: what you wear, how many you carry of every item
-- the data files name, and your gold in whole pieces.
local sigIds, sigIdsAt
local function CollectIds(t, out, depth, seen)
    if type(t) ~= "table" or depth > 7 or seen[t] then return end
    seen[t] = true
    for k, v in pairs(t) do
        if k == "id" and type(v) == "number" then
            out[v] = true
        elseif k == "ids" and type(v) == "table" then
            for _, id in ipairs(v) do if type(id) == "number" then out[id] = true end end
        elseif type(v) == "table" then
            CollectIds(v, out, depth + 1, seen)
        end
    end
end

local function ListedIds()
    local now = GetTime()
    if sigIds and now - (sigIdsAt or 0) < 60 then return sigIds end       -- presets learn ids after login
    local set, seen = {}, {}
    local GD = ns.GearData or {}
    CollectIds(GD.gear, set, 1, seen)
    CollectIds(GD.raid, set, 1, seen)
    CollectIds(GD.soulforge, set, 1, seen)
    CollectIds(ns.GuideData and ns.GuideData.consumables, set, 1, seen)
    local goal = ns.GoldData and ns.GoldData.Goal and select(2, pcall(ns.GoldData.Goal))
    if type(goal) == "table" and type(goal.id) == "number" then set[goal.id] = true end
    local list = {}
    for id in pairs(set) do list[#list + 1] = id end
    table.sort(list)
    sigIds, sigIdsAt = list, now
    return list
end

function M:Signature()
    local ok, sig = pcall(function()
        local parts = { self.tab or "" }
        for slot = 1, 19 do
            local id = ns.Plain(GetInventoryItemID("player", slot))
            parts[#parts + 1] = tostring(id or 0)
        end
        for _, id in ipairs(ListedIds()) do
            local n = ItemCount(id)
            if n > 0 then parts[#parts + 1] = id .. "x" .. n end
        end
        if self.tab == "trinkets" and ns.Trinkets and ns.Trinkets.BagTrinkets then
            for _, t in ipairs(ns.Trinkets.BagTrinkets()) do parts[#parts + 1] = "t" .. tostring(t.id) end
        end
        if self.tab == "gold" or self.tab == "overview" then
            parts[#parts + 1] = "g" .. math.floor((ns.Plain(GetMoney()) or 0) / 10000)
        end
        return table.concat(parts, ",")
    end)
    if not ok then
        ns:Diag("guide.signature", tostring(sig))
        return nil            -- unknown: the caller draws the page again
    end
    return sig
end

-- Is the player in the middle of something a new page would break? An open
-- list would close, a line being typed would lose the keyboard, a tooltip
-- being read would vanish.
local function InWindow(frame)
    local f = M.frame
    for _ = 1, 40 do
        if not frame or type(frame) ~= "table" or not frame.GetParent then return false end
        if frame == f then return true end
        frame = frame:GetParent()
    end
    return false
end

local function Busy()
    if ns.Theme.MenuOpen() then return "menu" end
    local ok, focus = pcall(function() return GetCurrentKeyBoardFocus and GetCurrentKeyBoardFocus() end)
    if ok and focus and InWindow(focus) then return "typing" end
    local ok2, tip = pcall(function() return GameTooltip:IsShown() and GameTooltip:GetOwner() end)
    if ok2 and tip and InWindow(tip) then return "tooltip" end
    return nil
end

local DRAWN = { overview = true, trinkets = true, gold = true, gear = true, character = true }

--- Bag and equipment changes, once per burst. Never builds a page in a
--- fight: the change is remembered and drawn when the fight is over.
function M:RefreshItemStates()
    if self.refreshQueued then return end
    self.refreshQueued = true
    C_Timer.After(0.3, function()
        self.refreshQueued = false
        if not self:IsShown() then self.itemsDirty = nil return end
        if not DRAWN[self.tab] then self:RepaintProgress() return end
        if InCombatLockdown() then
            self.itemsDirty = true        -- PLAYER_REGEN_ENABLED comes back here
            self:RepaintProgress()
            return
        end
        if Busy() then
            self.itemsDirty = true
            C_Timer.After(0.5, function() if M.itemsDirty then M:RefreshItemStates() end end)
            return
        end
        self.itemsDirty = nil
        local sig = self:Signature()
        if sig and sig == self.itemSig then
            self.skipCount = (self.skipCount or 0) + 1
            self:RepaintProgress()
            return
        end
        self:Rebuild()
    end)
end

-------------------------------------------------------------------------------
-- Consumables
-------------------------------------------------------------------------------
local function PresetItems(name)
    local preset = (ns.GuideData.loadout or {})[name]
    if type(preset) ~= "table" then return nil end
    local items = {}
    if preset.base then
        items = PresetItems(preset.base) or {}
    else
        for _, item in ipairs(preset.items or {}) do items[#items + 1] = item end
    end
    for _, over in ipairs(preset.override or {}) do
        local replaced = false
        for i, item in ipairs(items) do
            if item.entry == over.entry then
                items[i] = { entry = over.replace, label = over.label or over.replace }
                replaced = true
            end
        end
        if not replaced then items[#items + 1] = { entry = over.replace, label = over.label or over.replace } end
    end
    return items, preset
end

function M:PresetItems(name)
    local items, preset = PresetItems(name)
    return items or {}, preset
end

--- Points the consumables ring at a preset. Nothing is used: this only
--- changes which item each ring slot prefers. Returns applied, skipped, label.
function M:ApplyPreset(name)
    local C = ns.Consumables
    if not C then return 0, 0, "the ring is not ready" end
    local items, preset = PresetItems(name)
    if not items then return 0, 0, "unknown preset" end

    -- false marks a slot that had no preference, so undo can clear it again
    local backup = {}
    for _, def in ipairs(C.defs) do
        backup[def.key] = C:Selections()[def.key] or false
    end
    UI.Set("guideLoadoutBackup", backup)

    local applied, skipped = 0, 0
    for _, item in ipairs(items) do
        local entry = C:Entry(item.entry)
        if entry and C:SetSelection(entry.slot, item.entry) then
            applied = applied + 1
        else
            skipped = skipped + 1
        end
    end
    return applied, skipped, preset.label
end

function M:UndoPreset()
    local C = ns.Consumables
    local backup = UI.Get("guideLoadoutBackup")
    if not C or type(backup) ~= "table" then return 0 end
    local n = 0
    for slotKey, itemKey in pairs(backup) do
        if C:SetSelection(slotKey, itemKey or nil) then n = n + 1 end
    end
    UI.Set("guideLoadoutBackup", nil)
    return n
end

local function BuildConsumables(page, DATA)
    Title(page, "Consumables", "One flask stacks with one elixir per stat group, one Well Fed, chili and a " ..
        "weapon oil. The consumables ring uses them. This page says what to carry and why.")
    Live(page, "cons.missing", function()
        local missing = {}
        for _, c in ipairs(DATA.consumables or {}) do
            if c.id and ItemCount(c.id) == 0 then missing[#missing + 1] = c.pick end
        end
        if #missing == 0 then return "You carry the full stack.", GREEN end
        return ("To buy or craft (%d): %s"):format(#missing, table.concat(missing, ", ")), AMBER
    end)

    Heading(page, "The full stack")
    for _, c in ipairs(DATA.consumables or {}) do
        local w = Row(page, "", { item = c.id })
        local function Paint()
            local n = ItemCount(c.id)
            local status = n > 0 and ("|cff8cbf78x%d|r"):format(n) or "|cffe0705cbuy|r"
            w:SetText(("%s   %s   |cffb0aea5%s|r"):format(WithIcon(c.id, c.pick), status, c.slot))
            return n > 0 and ("x" .. n) or "buy"
        end
        M.rows["cons:" .. (c.id and tostring(c.id) or Hash(c.slot))] = { fn = Paint }
        Paint()
        Line(page, c.effect .. (c.caveat and ("  |cffe0a95b" .. c.caveat .. "|r") or ""), GREY, F.small)
    end

    -- every stacking group the ring knows, with what you carry of each
    local CD, CS = ns.ConsumableData, ns.Consumables
    if CD and CS then
        Heading(page, "What cancels what")
        Line(page, "Each line is one group: of the items in it, only one counts at a time. " ..
            "Different groups stack with each other.", GREY, F.small)
        for _, slot in ipairs(CD.slots) do
            Line(page, slot.label .. (slot.optional and "   |cff87867fshown on the ring when you carry one|r" or ""), WHITE, F.strong)
            if slot.rule then Line(page, slot.rule, AMBER, F.small) end
            local names = {}
            for _, itemKey in ipairs(slot.items) do
                local n = CS:Count(itemKey)
                names[#names + 1] = CS:Name(itemKey) .. (n > 0 and (" |cff8cbf78x" .. n .. "|r") or "")
            end
            Line(page, table.concat(names, ",  "), GREY, F.small)
        end
    end

    Heading(page, "Ring presets")
    Line(page, "A preset only changes which item each ring slot prefers. It never uses anything.", GREY)
    for _, name in ipairs({ "general", "survival" }) do
        local preset = (DATA.loadout or {})[name]
        if preset then
            Button(page, "Use: " .. preset.label, 220, function()
                local applied, skipped = M:ApplyPreset(name)
                ns:Print(("%s: %d ring slots set%s."):format(preset.label, applied,
                    skipped > 0 and (", " .. skipped .. " skipped") or ""))
            end)
            Line(page, preset.note, GREY)
        end
    end
    Button(page, "Undo the last preset", 220, function()
        ns:Print(("Ring preferences restored (%d slots)."):format(M:UndoPreset()))
    end)
    Gap(page)
    Button(page, "Ready to pull? Open the check", 220, function()
        local panel = ns.Consumables and ns.Consumables.Panel
        if panel and panel.Show then panel:Show() end
    end)
end

-------------------------------------------------------------------------------
-- Character: CharacterTab.lua draws into a plain frame hosted in the tab
-------------------------------------------------------------------------------
local function BuildCharacter(page)
    local CT = ns.CharacterTab
    if not (CT and CT.Build) then
        Line(page, "The character page did not load.", AMBER)
        return
    end
    local host = AceGUI:Create("SimpleGroup")
    host:SetFullWidth(true)
    host:SetAutoAdjustHeight(false)
    host:SetLayout("Fill")
    page:AddChild(host)

    if CT.Release then CT:Release() end
    if M.characterFrame then
        M.characterFrame:Hide()
        M.characterFrame:SetParent(nil)
    end
    local frame = CreateFrame("Frame", nil, host.content)
    frame:SetPoint("TOPLEFT")
    frame:SetSize(CHARACTER_W, CHARACTER_H)
    M.characterFrame = frame

    local bottom = CT.Build(frame)
    local height = type(bottom) == "number" and math.abs(bottom) or CHARACTER_H
    if height < 100 then height = CHARACTER_H end
    frame:SetHeight(height)
    host:SetHeight(height + 10)
    host:SetCallback("OnRelease", function()
        if M.characterFrame == frame then
            if CT.Release then CT:Release() end
            M.characterFrame = nil
        end
        frame:Hide()
        frame:SetParent(nil)
    end)
end

-------------------------------------------------------------------------------
-- Transmog: Looks.lua draws into a plain frame, the same way
-------------------------------------------------------------------------------
local function BuildLooks(page)
    local LK = ns.Looks
    if not (LK and LK.Build and ns.LooksData) then
        Line(page, "The transmog page did not load.", AMBER)
        return
    end
    Title(page, "Transmog", "Try pieces on your character without equipping them. Each one says where it comes from.")
    Gap(page)
    local host = AceGUI:Create("SimpleGroup")
    host:SetFullWidth(true)
    host:SetAutoAdjustHeight(false)
    host:SetLayout("Fill")
    page:AddChild(host)

    LK:Release()
    local frame = CreateFrame("Frame", nil, host.content)
    frame:SetPoint("TOPLEFT")
    frame:SetSize(LK.width, 600)
    local height = LK.Build(frame)
    frame:SetHeight(height)
    host:SetHeight(height + 10)
    host:SetCallback("OnRelease", function()
        if LK.frame == frame then LK:Release() end
        frame:Hide()
        frame:SetParent(nil)
    end)
end

-------------------------------------------------------------------------------
-- Window
--
-- Laid out like the Forever Guide addon's window: a header (logo, title,
-- who you are, Settings / Help / Close), a left rail with one row per
-- section (icon, name and a live line under it), the section's page, and a
-- status line at the bottom. Pages are scrolled by AceGUI; the new pages
-- (Pages.lua) draw into plain frames hosted inside the scroll.
-------------------------------------------------------------------------------
local Theme = ns.Theme
local TC = Theme.C
local WIN_W, WIN_H = 1100, 700
local HEADER_H, RAIL_W, STATUS_H, PAD = 60, 200, 26, 8

-- A raw page from Pages.lua (frame, width) -> height, hosted in the scroll.
local HERO = {
    overview    = { "alt", nil, "Level 60 Shockadin. How strong you are, and the next best thing to do." },
    planner     = { "activities", "Activities", "Pick a goal and follow its steps: guides, gear pieces, gold." },
    sheet       = { "gear", "Gear", "Every slot against the best piece for the preset you play." },
    trinkets    = { "trinkets", "Trinkets", "What to wear, what to chase, what to swap in for a fight." },
    consumables = { "consumables", "Consumables", "Two presets, one item per line. Click a line to choose its item." },
    gold        = { "gold", "Gold", "Your goal, your pace, and the farms that pay for it." },
    settings    = { "alt", "Settings", "Pick a tab. Everything you change is applied at once." },
    help        = { "alt", "Help", "Commands and what each part does." },
    looks       = { "looks", "Transmog", "Whole outfits and single pieces, tried on your own character." },
    history     = { "alt", "History", "Your fights, gold, gear and crafts over time." },
}

-- A page is never drawn narrower than PAGE_MIN (the stats column gives way
-- first, see PlaceDash) and never wider than PAGE_MAX: on a big window the
-- page stays a readable width in the middle instead of stretching.
local PAGE_MIN, PAGE_MAX = 560, 900

local function Hosted(key)
    return function(page)
        local P = ns.Pages and ns.Pages[key]
        if not P then
            Line(page, "This page did not load.", AMBER)
            return
        end
        local host = AceGUI:Create("SimpleGroup")
        host:SetFullWidth(true)
        host:SetAutoAdjustHeight(false)
        host:SetLayout("Fill")
        page:AddChild(host)
        local room = (M.body and M.body.frame:GetWidth() or 820) - 24
        -- the gear page puts the open slot's card beside the doll when the stats column
        -- is away, so it may use that much more of a wide window
        local cap = PAGE_MAX + ((key == "sheet" and not (M.dash and M.dash:IsShown())) and 280 or 0)
        local width = math.max(PAGE_MIN, math.min(cap, room))
        local frame = CreateFrame("Frame", nil, host.content)
        frame:SetPoint("TOPLEFT", math.max(0, math.floor((room - width) / 2)), 0)
        frame:SetSize(width, 600)
        M.pageWidth = width
        -- the painted banner of the section, then the page under it
        local top, target = 0, frame
        local h = HERO[key]
        if h and Theme.ART["hero_" .. h[1]] and Theme.ArtOn() then
            local title = h[2]
            if not title then
                local okn, n = pcall(UnitName, "player")
                title = (okn and type(n) == "string" and not ns.IsSecret(n)) and n or "Shockblessed"
            end
            local hero = Theme.Hero(frame, h[1], 96, title, h[3])
            hero:SetPoint("TOPLEFT")
            hero:SetWidth(width)
            top = 96 + 10
            target = CreateFrame("Frame", nil, frame)
            target:SetPoint("TOPLEFT", 0, -top)
            target:SetSize(width, 600)
        end
        M.pageTop = top
        local err
        local ok, height = xpcall(P, function(e) err = e; return e end, target, width)
        if not ok then
            ns:Diag("page." .. key, tostring(err))
            -- the details are in the notebook (/sb debug), not in the player's face
            local fs = Theme.Text(frame, "body", "OVERLAY", true)
            fs:SetPoint("BOTTOMLEFT", 4, 4)
            fs:SetPoint("RIGHT", -4, 0)
            fs:SetTextColor(TC.bad[1], TC.bad[2], TC.bad[3])
            fs:SetText("This page could not be drawn. Type /sb debug for details.")
            height = math.max(200, select(2, frame:GetSize()) or 200)
        end
        height = type(height) == "number" and height or 200
        if target ~= frame then target:SetHeight(height) end
        height = height + top
        frame:SetHeight(height)
        host:SetHeight(height + 10)
        host:SetCallback("OnRelease", function()
            frame:Hide()
            frame:SetParent(nil)
        end)
    end
end

-- The Gear section is the character sheet (Sheet.lua). The old sheet
-- (CharacterTab.lua) only draws if Sheet.lua did not load.
local function BuildGearSection(page, DATA)
    if ns.Pages and ns.Pages.sheet then
        Hosted("sheet")(page, DATA)
    else
        BuildCharacter(page)
    end
end

local SECTIONS = {
    { key = "overview",    label = "Overview",    icon = "Spell_Holy_HolyBolt" },
    { key = "planner",     label = "Activities",  icon = "INV_Misc_Map_01" },
    { key = "gear",        label = "Gear",        icon = "INV_Chest_Plate03" },
    { key = "trinkets",    label = "Trinkets",    icon = "INV_Jewelry_Talisman_10" },
    { key = "consumables", label = "Consumables", icon = "INV_Potion_76" },
    { key = "gold",        label = "Gold",        icon = "INV_Misc_Coin_02" },
    { key = "history",     label = "History",     icon = "INV_Misc_Book_09" },
    { key = "looks",       label = "Transmog",    icon = "INV_Misc_Desecrated_PlateChest" },
}
local EXTRA = {
    { key = "settings", label = "Settings" },
    { key = "help",     label = "Help" },
}
M.SECTIONS = SECTIONS

local BUILDERS = {
    overview    = Hosted("overview"),
    planner     = Hosted("planner"),
    gear        = BuildGearSection,
    character   = BuildGearSection,       -- old key: the minimap button and /sb guide
    trinkets    = Hosted("trinkets"),
    consumables = Hosted("consumables"),
    gold        = Hosted("gold"),
    history     = Hosted("history"),      -- PagesHistory.lua; "did not load" until it ships
    looks       = function(page, data)       -- Looks.lua loads later: look when the page opens
        if ns.Pages and ns.Pages.looks then return Hosted("looks")(page, data) end
        return BuildLooks(page)
    end,
    settings    = Hosted("settings"),
    help        = Hosted("help"),
}

-- the live line under each rail entry
local function RailSub(key)
    local Pg = ns.Pages
    if Pg and Pg.Summary then
        local ok, text = pcall(Pg.Summary, key)
        if ok then return text end
    end
    return nil
end

local function Footer(key)
    if key == "planner" then return "Steps tick themselves off from your quest log, bags, gear and zone. Click a step with a place to pin it on your map."
    elseif key == "overview" then return "Live numbers from your character, and the next best thing to do."
    elseif key == "gear" then return "Gold = best in slot, green = near it, amber = worth replacing. Click a slot for its options; Plan sends one to Activities."
    elseif key == "trinkets" then return "Point at a trinket for what it does and where it drops. Swaps in combat wait for combat to end."
    elseif key == "consumables" then return "Click a line to choose its item. The consumables ring uses the active preset."
    elseif key == "gold" then return "Each rate says if it is measured, reported or an estimate. Time a farm yourself with Start this farm."
    elseif key == "history" then return "Kept for this character only. Nothing here leaves your computer."
    elseif key == "looks" then return "Try-on only: nothing is equipped or bought."
    elseif key == "settings" then
        local S = ns.Settings
        if S and S.PlacesOn and S.PlacesOn() then
            return ("Per place is on: Nameplates, In a fight and Buttons now change only %s. The rest is the same everywhere."):format((S.PLACES[S.Place()] or "this place"):lower())
        end
        return "Most settings are shared by all your characters; places, hover casting, the mouse pointer and chat lines are kept per character."
    end
    return "/sb help lists every command."
end

local function BuildPage(key)
    local body = M.body
    body:ReleaseChildren()
    M.rows = {}
    HideTooltip()
    Theme.CloseMenu()

    local scroll = AceGUI:Create("ScrollFrame")
    scroll:SetLayout("List")
    M.scrollStatus = M.scrollStatus or {}
    M.scrollStatus[key] = M.scrollStatus[key] or {}
    scroll:SetStatusTable(M.scrollStatus[key])
    body:AddChild(scroll)
    M.scroll = scroll
    -- the slim themed bar; put back when the page lets go of the widget
    Theme.SkinScrollBar(scroll.scrollbar)
    scroll:SetCallback("OnRelease", function(w) Theme.UnskinScrollBar(w.scrollbar) end)

    local DATA = ns.GuideData
    if type(DATA) ~= "table" then
        Line(scroll, "The guide data did not load.", AMBER)
        return
    end
    scroll:PauseLayout()
    BUILDERS[key](scroll, DATA)
    scroll:ResumeLayout()
    scroll:DoLayout()
    M.buildCount = (M.buildCount or 0) + 1
end

local statusMsg, statusAt
function M:UpdateRail()
    if not self.rail then return end
    local cur = (self.tab == "character") and "gear" or self.tab
    for _, b in ipairs(self.railItems) do
        local on = b.key == cur
        b.sel:SetShown(on)
        b.bar:SetShown(on)
        local c = on and { 1, 1, 1 } or TC.text
        b.label:SetTextColor(c[1], c[2], c[3])
        b.sub:SetText(RailSub(b.key) or "")
    end
    for _, b in ipairs(self.headerButtons or {}) do b:SetSelected(b.key == cur) end
    if self.status then
        local now = GetTime()
        if statusMsg and now - (statusAt or 0) < 8 then
            self.status:SetText(statusMsg)
            self.status:SetTextColor(TC.text[1], TC.text[2], TC.text[3])
        else
            self.status:SetText(Footer(cur))
            self.status:SetTextColor(TC.text2[1], TC.text2[2], TC.text2[3])
        end
    end
end

--- A short message in the status line for 8 seconds.
function M:Status(msg)
    statusMsg, statusAt = msg, GetTime()
    self:UpdateRail()
    C_Timer.After(8.1, function() M:UpdateRail() end)
end

local function SavePlace(f)
    local status = Saved("guideWindow")
    status.width, status.height = math.floor(f:GetWidth() + 0.5), math.floor(f:GetHeight() + 0.5)
    local point, _, _, x, y = f:GetPoint()
    status.point, status.x, status.y = point, x, y
    status.layout = 3
end

-- The smallest and largest size the window may take on this screen. The
-- largest leaves a few pixels free, so the resize corner can never end up
-- outside the screen.
local function Bounds()
    local sw, sh = UIParent:GetWidth(), UIParent:GetHeight()
    if type(sw) ~= "number" or sw < 400 then sw = 1280 end
    if type(sh) ~= "number" or sh < 300 then sh = 720 end
    local scale = UI.Get("windowScale") or 1        -- the window's own units
    sw, sh = sw / scale, sh / scale
    local maxW, maxH = math.floor(sw - 8), math.floor(sh - 8)
    return math.min(1000, maxW), math.min(600, maxH), maxW, maxH, sw, sh
end

--- Makes the window fit the screen. mode "default" = the stock size, centred;
--- "max" = fill the screen (again = back to the size before); nil = only
--- repair a window that is larger than the screen or hangs outside it.
function M:FitWindow(mode)
    local f = self.frame
    if not f then return false end
    local minW, minH, maxW, maxH, sw, sh = Bounds()
    if f.SetResizeBounds then f:SetResizeBounds(minW, minH, maxW, maxH) end
    local status = Saved("guideWindow")
    local w, h = f:GetWidth() or WIN_W, f:GetHeight() or WIN_H
    local place          -- where to put it: nil = the middle of the screen
    if mode == "default" then
        w, h = WIN_W, WIN_H
        status.maximized, status.backW, status.backH, status.backPlace = nil, nil, nil, nil
    elseif mode == "max" then
        if status.maximized then
            -- back to the size AND the place from before
            w, h = status.backW or WIN_W, status.backH or WIN_H
            place = status.backPlace
            status.maximized, status.backW, status.backH, status.backPlace = nil, nil, nil, nil
        else
            status.backW, status.backH = math.min(w, maxW), math.min(h, maxH)
            local point, _, _, x, y = f:GetPoint()
            status.backPlace = point and { point, x or 0, y or 0 } or nil
            w, h = maxW, maxH
            status.maximized = true
        end
    end
    local cw, ch = math.max(minW, math.min(maxW, w)), math.max(minH, math.min(maxH, h))
    local left, right, top, bottom = f:GetLeft(), f:GetRight(), f:GetTop(), f:GetBottom()
    local outside = type(left) == "number" and type(bottom) == "number" and type(right) == "number" and type(top) == "number"
        and (left < -2 or bottom < -2 or right > sw + 2 or top > sh + 2)
    local changed = mode ~= nil or cw ~= w or ch ~= h or outside
    if not changed then return false end
    f:SetSize(cw, ch)
    f:ClearAllPoints()
    if type(place) == "table" and type(place[1]) == "string" then
        f:SetPoint(place[1], UIParent, place[1], tonumber(place[2]) or 0, tonumber(place[3]) or 0)
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    SavePlace(f)
    ns:Diag("guide.fit", ("%s -> %dx%d on a %dx%d screen"):format(tostring(mode or "repair"), cw, ch, sw, sh))
    if self.maxButton then self.maxButton:SetSelected(status.maximized and true or false) end
    return true
end

-- A square header button with a drawn window glyph: "max" = one frame,
-- "default" = two stacked frames (Windows' restore)
local function WindowButton(parent, kind, onClick)
    local b = Theme.Button(parent, "", "ghost", 28, onClick, 28)
    local c = TC.tealL
    b.glyph = {}
    local function Line(w, h, x, y)
        local t = b:CreateTexture(nil, "OVERLAY")
        t:SetColorTexture(c[1], c[2], c[3], 0.95)
        b.glyph[#b.glyph + 1] = t
        t:SetSize(w, h)
        t:SetPoint("BOTTOMLEFT", b, "CENTER", x, y)
    end
    if kind == "max" then
        Line(12, 2, -6, 4) Line(12, 1, -6, -6) Line(1, 12, -6, -6) Line(1, 12, 5, -6)
    else
        -- the front frame
        Line(9, 2, -6, 1) Line(9, 1, -6, -6) Line(1, 9, -6, -6) Line(1, 9, 2, -6)
        -- the frame behind it: top and right edge
        Line(9, 2, -3, 4) Line(1, 9, 5, -3) Line(1, 3, -3, 3) Line(3, 1, 3, -3)
    end
    return b
end

local function RailItem(rail, def, i)
    local b = CreateFrame("Button", nil, rail)
    b.key = def.key
    b:SetHeight(46)
    b:SetPoint("TOPLEFT", 8, -10 - (i - 1) * 50)     -- LayoutRail closes the gaps of hidden ones
    b:SetPoint("RIGHT", -8, 0)
    b.sel = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    b.sel:SetAllPoints()
    b.sel:SetColorTexture(TC.teal[1], TC.teal[2], TC.teal[3], 0.13)
    b.sel:Hide()
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(TC.goldL[1], TC.goldL[2], TC.goldL[3], 0.06)
    b.bar = b:CreateTexture(nil, "ARTWORK")
    b.bar:SetColorTexture(TC.teal[1], TC.teal[2], TC.teal[3], 1)
    b.bar:SetPoint("TOPLEFT", 0, -7)
    b.bar:SetPoint("BOTTOMLEFT", 0, 7)
    b.bar:SetWidth(3)
    b.bar:Hide()
    b.icon = Theme.Icon(b, 28, def.icon)
    b.icon:SetPoint("LEFT", 9, 0)
    b.label = Theme.Text(b, "nav")
    b.label:SetPoint("TOPLEFT", b.icon, "TOPRIGHT", 10, -1)
    b.label:SetPoint("RIGHT", -4, 0)
    b.label:SetText(def.label)
    b.sub = Theme.Text(b, "meta")
    b.sub:SetPoint("TOPLEFT", b.label, "BOTTOMLEFT", 0, -3)
    b.sub:SetPoint("RIGHT", -4, 0)
    b:SetScript("OnClick", function() M:SelectTab(def.key) end)
    return b
end

-- Sections you hid in the settings leave no gap. Overview always stays.
function M:LayoutRail()
    local hide, n = UI.Get("hideSections") or {}, 0
    for _, b in ipairs(self.railItems) do
        local shown = b.key == "overview" or not hide[b.key]
        b:SetShown(shown)
        if shown then
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 8, -10 - n * 50)
            b:SetPoint("RIGHT", -8, 0)
            n = n + 1
        end
    end
end

-- Your choices for the window itself: size, see-through, colour, sections.
function M:ApplyLook()
    local f = self.frame
    if not f then return end
    f:SetScale(UI.Get("windowScale") or 1)
    f:SetSolid(UI.Get("windowSolid") or 1)
    self:LayoutRail()
    local a, l = TC.teal, TC.tealL
    for _, b in ipairs(self.railItems) do
        b.sel:SetColorTexture(a[1], a[2], a[3], 0.13)
        b.bar:SetColorTexture(a[1], a[2], a[3], 1)
    end
    for _, b in ipairs(self.windowButtons) do
        for _, t in ipairs(b.glyph) do t:SetColorTexture(l[1], l[2], l[3], 0.95) end
    end
end

function M:EnsureFrame()
    if self.frame then return self.frame end
    local status = Saved("guideWindow")
    if status.layout ~= 3 then status.width, status.height = nil, nil end   -- the old window's size does not fit (the stats column)

    local f = CreateFrame("Frame", "ShockblessedGuide", UIParent)
    Theme.Strata(f, "window")
    f:SetToplevel(true)
    f:SetScale(UI.Get("windowScale") or 1)
    f:SetSize(status.width or WIN_W, status.height or WIN_H)
    f:SetPoint(status.point or "CENTER", UIParent, status.point or "CENTER", status.x or 0, status.y or 0)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetResizable(true)
    do
        local minW, minH, maxW, maxH = Bounds()
        if f.SetResizeBounds then f:SetResizeBounds(minW, minH, maxW, maxH) end
    end
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() SavePlace(self) end)
    -- the pop-out stats step aside while the window shows the same list, and
    -- come back when it closes (StatDash.Sync)
    local function SyncStats() if ns.StatDash and ns.StatDash.Sync then pcall(ns.StatDash.Sync) end end
    f:SetScript("OnHide", function() HideTooltip() SyncStats() end)
    f:SetScript("OnShow", function()
        if M.frame and M:FitWindow() then M:Rebuild() end
        M:UpdateRail()
        SyncStats()
    end)
    table.insert(UISpecialFrames, "ShockblessedGuide")      -- Escape closes it
    Theme.WindowFrame(f)

    -- header
    local header = CreateFrame("Frame", nil, f)
    header:SetPoint("TOPLEFT", PAD, -PAD)
    header:SetPoint("TOPRIGHT", -PAD, -PAD)
    header:SetHeight(HEADER_H)
    Theme.Fill(header, { 0, 0, 0 }, 0.32)
    local div = header:CreateTexture(nil, "ARTWORK")
    div:SetPoint("BOTTOMLEFT", 24, -1)
    div:SetPoint("BOTTOMRIGHT", -24, -1)
    div:SetHeight(1)
    div:SetColorTexture(TC.bronze[1], TC.bronze[2], TC.bronze[3], 0.6)
    local logo
    if Theme.ART.logo and Theme.ArtOn() then
        logo = CreateFrame("Frame", nil, header)
        logo:SetSize(46, 46)
        local lt = Theme.Art(logo, "logo", "ARTWORK", 0)
        if lt then lt:SetAllPoints() end
        logo:SetPoint("LEFT", 12, 0)
    else
        logo = Theme.Icon(header, 40, "Spell_Holy_SearingLight")
        logo:SetPoint("LEFT", 14, 0)
        logo:SetEdge(TC.gold, 1)
    end
    local title = Theme.Text(header, "title")
    title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 12, -1)
    title:SetText("Shockblessed")
    local who = Theme.Text(header, "small")
    who:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 1, -4)
    f.who = who

    -- Right to left: window controls, then Help, Settings and Stats (what the
    -- window shows), then the two things that act on the game screen.
    local close = Theme.Button(header, "x", "ghost", 28, function() f:Hide() end, 28)
    close:SetPoint("RIGHT", -6, 0)
    Theme.Tip(close, "Close", "Escape closes the window too.")
    -- window buttons, as on a Windows title bar: fill the screen, default size
    local max = WindowButton(header, "max", function()
        M:FitWindow("max")
        M:Rebuild()
    end)
    max:SetPoint("RIGHT", close, "LEFT", -2, 0)
    Theme.Tip(max, "Fill the screen", "Makes the window as large as the screen. Click again to go back to the size and place from before.")
    self.maxButton = max
    local restore = WindowButton(header, "default", function()
        M:FitWindow("default")
        M:Rebuild()
        M:Status("Window back to its default size, centred.")
    end)
    restore:SetPoint("RIGHT", max, "LEFT", -2, 0)
    Theme.Tip(restore, "Default size", "Puts the window back to its default size in the middle of the screen. /sb window does the same.")
    self.windowButtons = { max, restore }
    self.headerButtons = {}
    local help = Theme.Button(header, "?", "secondary", 28, function()
        M:SelectTab(M.tab == "help" and (M.lastSection or "overview") or "help")
    end, 28)
    help.key = "help"
    help:SetPoint("RIGHT", restore, "LEFT", -10, 0)
    Theme.Tip(help, "Help", "What each section does, the commands and the colours.")
    local settings = Theme.Button(header, "Settings", "secondary", nil, function()
        M:SelectTab(M.tab == "settings" and (M.lastSection or "overview") or "settings")
    end, 28)
    settings:SetIcon("Interface\\Icons\\INV_Misc_Gear_01")
    settings.key = "settings"
    settings:SetPoint("RIGHT", help, "LEFT", -6, 0)
    Theme.Tip(settings, "Settings", "Colours, sizes, what shows in a fight, and separate settings for the open world, dungeons and raids.")
    self.headerButtons = { help, settings }
    local stats = Theme.Button(header, "Stats", "secondary", nil, function(self)
        if self.dimmed then return end          -- Settings and Help have no stats column
        local float = UI.Get("statFloat")
        if type(float) == "table" and float.shown and ns.StatDash and ns.StatDash.Float then
            -- popped out: this button docks it back into the window
            ns.StatDash.Float(false)
            UI.Set("dashHidden", nil)
        else
            UI.Set("dashHidden", not UI.Get("dashHidden") or nil)
        end
        M:Rebuild()
        if ns.StatDash and ns.StatDash.Sync then pcall(ns.StatDash.Sync) end
    end, 28)
    stats:SetIcon("Interface\\Icons\\INV_Misc_Spyglass_03")
    stats:SetPoint("RIGHT", settings, "LEFT", -6, 0)
    Theme.Tip(stats, "Live stats", function()
        if M.tab == "settings" or M.tab == "help" then return "Not shown on Settings and Help." end
        if type(UI.Get("statFloat")) == "table" and UI.Get("statFloat").shown then return "Popped out into its own window, so the page has the room. Click to dock it back here." end
        if M.dashNarrow then return "Hidden: the window is too narrow. Make the window wider and the column comes back." end
        return "Shows or hides the column of your numbers against the tiers."
    end)
    self.statsButton = stats
    -- the parts used in a fight, switched on and off from one list
    local SWITCHES = {
        { "plates.enabled", "Nameplate overlays", "Colours, marks and the 20% line on enemy nameplates." },
        { "plates.execute", "Hammer of Wrath light", "Lights a plate at 20% health or less.", needs = "plates.enabled" },
        { "trinkets.enabled", "Trinket bar", "The two trinket buttons on screen." },
    }
    local quick
    quick = Theme.Button(header, "Quick switches", "secondary", nil, function()
        if Theme.MenuOpen() then Theme.CloseMenu() return end
        Theme.Menu(f, quick, "Quick switches", function()
            local list = {}
            for _, sw in ipairs(SWITCHES) do
                local off = sw.needs and not ns:GetOption(sw.needs)
                list[#list + 1] = {
                    text = sw[2], tick = ns:GetOption(sw[1]) and true or false, keep = true,
                    sub = off and "Does nothing while Nameplate overlays is off." or sw[3],
                    pick = function()
                        ns:SetOption(sw[1], not ns:GetOption(sw[1]))
                        M:Status(sw[2] .. (ns:GetOption(sw[1]) and " on" or " off"))
                    end,
                }
            end
            return list
        end, 300)
    end, 24)
    quick:SetPoint("RIGHT", stats, "LEFT", -18, 0)
    Theme.Tip(quick, "Quick switches", "Turn the nameplate overlays, the Hammer of Wrath light and the trinket bar on or off. All of them are also in Settings.")
    self.quickButton = quick
    local mv = Theme.Button(header, "Move buttons", "secondary", nil, nil, 24)
    mv:SetPoint("RIGHT", quick, "LEFT", -6, 0)
    mv:SetScript("OnClick", function() if ns.Mover then ns.Mover.Toggle() end end)
    Theme.Tip(mv, "Move buttons", "Unlocks everything Shockblessed puts on screen so you can drag it. This window steps aside and comes back when you click Done.")
    self.moveButton = mv

    -- rail
    local rail = CreateFrame("Frame", nil, f)
    rail:SetPoint("TOPLEFT", PAD, -(PAD + HEADER_H + 4))
    rail:SetPoint("BOTTOMLEFT", PAD, PAD + STATUS_H)
    rail:SetWidth(RAIL_W)
    Theme.Fill(rail, TC.panel, 0.85)
    local rline = rail:CreateTexture(nil, "BORDER")
    rline:SetPoint("TOPRIGHT")
    rline:SetPoint("BOTTOMRIGHT")
    rline:SetWidth(1)
    rline:SetColorTexture(TC.bronze[1], TC.bronze[2], TC.bronze[3], 0.55)
    self.railItems = {}
    for i, def in ipairs(SECTIONS) do self.railItems[i] = RailItem(rail, def, i) end
    local ver = Theme.Text(rail, "small")
    ver:SetPoint("BOTTOMLEFT", 12, 10)
    ver:SetText("v" .. tostring(ns.VERSION) .. "   /sb help")
    self.rail = rail

    -- status line
    local st = CreateFrame("Frame", nil, f)
    st:SetPoint("BOTTOMLEFT", PAD, PAD)
    st:SetPoint("BOTTOMRIGHT", -PAD, PAD)
    st:SetHeight(STATUS_H)
    Theme.Fill(st, { 0, 0, 0 }, 0.3)
    self.status = Theme.Text(st, "meta")
    self.status:SetPoint("LEFT", 12, 0)
    self.status:SetPoint("RIGHT", -28, 0)

    local grip = CreateFrame("Button", nil, f)
    grip:SetSize(16, 16)
    grip:SetPoint("BOTTOMRIGHT", -4, 4)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    -- While the corner is dragged the stats column gives way or comes back at
    -- once (no new frames). The page itself is drawn again only when its
    -- width has moved by 40 or more, at most every 0.15 s: a rebuild makes
    -- new frames, and the game never frees those.
    local function WhileSizing(self, elapsed)
        self.acc = (self.acc or 0) + elapsed
        if self.acc < 0.15 then return end
        self.acc = 0
        M:PlaceDash()
        local room = (M.body and M.body.frame:GetWidth() or 820) - 24
        local want = math.max(PAGE_MIN, math.min(PAGE_MAX, room))
        if math.abs(want - (M.pageWidth or want)) >= 40 then M:Rebuild() end
    end
    grip:SetScript("OnMouseDown", function(self)
        f:StartSizing("BOTTOMRIGHT")
        self.acc = 0
        self:SetScript("OnUpdate", WhileSizing)
    end)
    grip:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
    grip:SetScript("OnMouseUp", function(self)
        self:SetScript("OnUpdate", nil)
        f:StopMovingOrSizing()
        local st = Saved("guideWindow")
        st.maximized, st.backW, st.backH, st.backPlace = nil, nil, nil, nil
        if M.maxButton then M.maxButton:SetSelected(false) end
        SavePlace(f)
        M:FitWindow()
        M:Rebuild()
    end)

    -- the page: an AceGUI group in the content area
    local body = AceGUI:Create("SimpleGroup")
    body:SetLayout("Fill")
    body.frame:SetParent(f)
    body.frame:ClearAllPoints()
    body.frame:SetPoint("TOPLEFT", rail, "TOPRIGHT", 14, -8)
    body.frame:SetPoint("BOTTOMRIGHT", st, "TOPRIGHT", -6, 6)
    body.frame:Show()

    -- the live stats column on the right (StatDash.lua)
    if ns.StatDash then
        local dash = ns.StatDash.Create(f)
        dash:SetPoint("TOPRIGHT", -PAD, -(PAD + HEADER_H + 4))
        dash:SetPoint("BOTTOMRIGHT", -PAD, PAD + STATUS_H)
        self.dash = dash
    end
    self.statusBar = st

    self.frame, self.body = f, body
    self:ApplyLook()
    self:FitWindow()        -- a saved size from a bigger screen or UI scale must still fit
    if self.maxButton then self.maxButton:SetSelected(Saved("guideWindow").maximized and true or false) end
    return f
end

-- The stats column shows on every section but Settings and Help, unless you
-- hid it (header button "Stats"). On a narrow window it gives way, so the
-- page is never cut off on the right: the page needs PAGE_MIN plus its
-- scrollbar and margins.
function M:PlaceDash()
    local dash, body, f = self.dash, self.body, self.frame
    if not (dash and body and f) then return end
    local page = self.tab ~= "settings" and self.tab ~= "help"
    -- popped out (StatDash.Float): the stats live in their own window, so the column
    -- leaves the room to the page
    local float = UI.Get("statFloat")
    local popped = type(float) == "table" and float.shown == true
    local wanted = page and not UI.Get("dashHidden") and not popped
    local need = PAD + RAIL_W + 14 + 8 + (ns.StatDash and ns.StatDash.WIDTH or 236) + PAD + PAGE_MIN + 24
    local roomy = (f:GetWidth() or WIN_W) >= need
    local show = wanted and roomy
    self.dashNarrow = wanted and not roomy
    if dash:IsShown() ~= show then dash:SetShown(show) end
    body.frame:ClearAllPoints()
    body.frame:SetPoint("TOPLEFT", self.rail, "TOPRIGHT", 14, -8)
    if show then
        body.frame:SetPoint("BOTTOMRIGHT", dash, "BOTTOMLEFT", -8, 6)
    else
        body.frame:SetPoint("BOTTOMRIGHT", self.statusBar, "TOPRIGHT", -6, 6)
    end
    if self.statsButton then
        self.statsButton:SetSelected(show)
        self.statsButton:SetDimmed(not page)
    end
end

function M:Rebuild()
    if not self.frame then return false end
    self:PlaceDash()
    BuildPage(self.tab)
    self.itemSig = self:Signature()       -- what this drawing shows; see RefreshItemStates
    self.itemsDirty = nil
    self:UpdateRail()
    return true
end

-- Glides the open page to a spot: y pixels below its banner (nil = the top).
local glide = CreateFrame("Frame")
glide:Hide()
glide:SetScript("OnUpdate", function(self, elapsed)
    local s = M.scroll
    if s ~= self.scroll or not M:IsShown() then self:Hide() return end
    self.t = math.min(1, self.t + elapsed / 0.25)
    local room = (s.content:GetHeight() or 0) - (s.scrollframe:GetHeight() or 0)
    if room > 0 then
        local to = math.max(0, math.min(room, self.to))
        s.status.offset = self.from + (to - self.from) * (1 - (1 - self.t) ^ 2)
        s:FixScroll()
    end
    if self.t >= 1 then self:Hide() end
end)

function M:ScrollTo(y)
    if not (self.scroll and self.scroll.status) then return end
    glide.scroll, glide.t = self.scroll, 0
    glide.from = self.scroll.status.offset or 0
    glide.to = y and (y + (self.pageTop or 0) - 4) or 0
    glide:Show()
end

--- Opens the window on a section, by key or label in any case.
function M:SelectTab(name)
    if type(name) ~= "string" then return false end
    local want, key = name:lower(), nil
    if BUILDERS[want] then key = want end
    for _, s in ipairs(SECTIONS) do if s.label:lower() == want then key = s.key end end
    for _, s in ipairs(EXTRA) do if s.label:lower() == want then key = s.key end end
    if want == "roadmap" or want == "gear" or want == "character" or want == "gear & roadmap" then key = "gear" end
    if want == "activities" then key = "planner" end
    if not key then return false end
    if key ~= "settings" and key ~= "help" then
        UI.Set("guideTab", key)
        M.lastSection = key
    end
    local f = self:EnsureFrame()
    f.who:SetText(("%s  ·  level %s Shockadin"):format(UnitName("player") or "", tostring(UnitLevel("player") or "?")))
    f:Show()
    if f.Raise then f:Raise() end       -- over anything else on the same layer, also when opened by a command
    self.tab = key
    statusMsg = nil
    return self:Rebuild()
end

-- The window opens on Overview; OpenLast (shift-click on the minimap button)
-- returns to the section you were on.
function M:Open(last)
    local saved = UI.Get("guideTab")
    last = last or UI.Get("openLast") == true
    local tab = last and saved or "overview"
    if type(tab) ~= "string" or not BUILDERS[tab] then tab = "overview" end
    local ok = self:SelectTab(tab)
    if not last then UI.Set("guideTab", saved) end
    return ok
end

function M:OpenLast() return self:Open(true) end

function M:Hide()
    if self.frame then self.frame:Hide() end
end

function M:IsShown()
    return self.frame ~= nil and self.frame:IsShown()
end

function M:Toggle()
    if self:IsShown() then
        self:Hide()
        return false
    end
    return self:Open()
end
-------------------------------------------------------------------------------
-- Profession cooldown alerts: one chat line and a sound when a timer you
-- started runs out. A cast of the shaker or the transmute starts its timer.
-------------------------------------------------------------------------------
local function CheckTimers()
    local prof = ns.GuideData and ns.GuideData.professions
    if not prof then return end
    local timers, told = Saved("guideTimers"), Saved("guideTimersTold")
    local now = time()
    for _, t in ipairs(prof.timers or {}) do
        local started = timers[t.name]
        if type(started) == "number" and now >= started + t.hours * 3600 and told[t.name] ~= started then
            told[t.name] = started
            if UI.Get("timerAlert") ~= false then ns:Print("|cff40ff40" .. t.name .. " is ready.|r") end
            if UI.Get("timerSound") ~= false and SOUNDKIT and SOUNDKIT.READY_CHECK then PlaySound(SOUNDKIT.READY_CHECK) end
        end
    end
    if M:IsShown() and M.tab == "professions" then M:RepaintProgress() end
end

local AUTO_TIMERS = {
    { match = { "Salt Shaker", "Refined Deeprock Salt" }, timer = "Salt Shaker - Refined Deeprock Salt" },
    { match = { "Transmute: Arcanite", "Transmute: Legionite" }, timer = "Transmute: Arcanite / Legionite" },
}

function M:OnPlayerCast(spellID)
    local name = ns.Plain(C_Spell.GetSpellName(spellID))
    if type(name) ~= "string" then return false end
    for _, rule in ipairs(AUTO_TIMERS) do
        for _, match in ipairs(rule.match) do
            if name == match then
                Saved("guideTimers")[rule.timer] = time()
                ns:Print(rule.timer .. " cooldown started.")
                if self:IsShown() and self.tab == "professions" then self:RepaintProgress() end
                return true
            end
        end
    end
    return false
end

M.onInit = function()
    if not M.ticker then
        M.ticker = C_Timer.NewTicker(60, CheckTimers)
        C_Timer.After(10, CheckTimers)
    end
end

M.onOptionChanged = function(path)
    if path == "ui.accent" then
        Theme.ApplyAccent()
        M:ApplyLook()
        if M:IsShown() then M:Rebuild() end
    elseif path == "ui.windowScale" then
        M:ApplyLook()
        if M:FitWindow() and M:IsShown() then M:Rebuild() end
    elseif path == "ui.windowSolid" or path:find("^ui%.hideSections") then
        M:ApplyLook()
    end
end

M.slash = {
    ["guide"] = {
        desc = "open the Shockblessed window (overview, activities, gear, consumables)",
        usage = "/sb guide",
        run = function() M:Open() end,
    },
    ["window"] = {
        desc = "put the Shockblessed window back to its default size, centred",
        usage = "/sb window",
        run = function()
            M:Open(true)
            M:FitWindow("default")
            M:Rebuild()
            ns:Print("Window back to its default size, centred.")
        end,
    },
}

M.dump = function()
    local rows = 0
    for _ in pairs(M.rows) do rows = rows + 1 end
    return {
        "guide: " .. (M:IsShown() and "open" or "closed") .. " tab=" .. tostring(M.tab) ..
            " live rows=" .. rows .. " builds=" .. tostring(M.buildCount or 0) ..
            " skipped=" .. tostring(M.skipCount or 0) .. (M.itemsDirty and " (a change is waiting)" or ""),
    }
end

local function ScreenChanged()
    if M.frame and M:FitWindow() and M:IsShown() then M:Rebuild() end
end

M.events = {
    DISPLAY_SIZE_CHANGED = ScreenChanged,
    UI_SCALE_CHANGED = ScreenChanged,
    BAG_UPDATE_DELAYED = function() if M:IsShown() then M:RefreshItemStates() end end,
    PLAYER_EQUIPMENT_CHANGED = function() if M:IsShown() then M:RefreshItemStates() end end,
    -- what changed during the fight is drawn now
    PLAYER_REGEN_ENABLED = function() if M.itemsDirty and M:IsShown() then M:RefreshItemStates() end end,
    UNIT_SPELLCAST_SUCCEEDED = function(_, unit, _, spellID)
        -- spell ids are withheld in combat; profession casts never are
        if unit ~= "player" or ns.IsSecret(spellID) or not spellID then return end
        M:OnPlayerCast(spellID)
    end,
}

ns:RegisterModule("Guide", M)
