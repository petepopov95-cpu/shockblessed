-------------------------------------------------------------------------------
-- Shockblessed -- CharacterTab.lua
--
-- The character screen: the first tab of the app menu.  It is our own paper
-- doll, not Blizzard's: the client's character frame is a UIPanel-driven frame
-- with no tab-registration API at all, its doll is a ModelScene rather than a
-- PlayerModel, and its stat rows print max(melee, ranged, spell) for hit and
-- crit - so on a melee paladin the row can show a number that has nothing to do
-- with Holy Shock.  See tools/research/character-sheet-tab.md sections 2.3 and
-- 3.4.  Nothing here reparents, hides or resizes anything of Blizzard's.
--
-- What is on the page:
--
--   * the character model in the middle (CharacterModel.lua, two routes)
--   * two columns of equipped-item slots flanking it, including the relic slot
--     (inventory slot 18, which the guide's own equipment scan stops short of)
--   * a stat block that answers the Shockadin questions: unified hit against
--     the 8% cap AND Holy spell hit against the 16% boss cap with the Divine
--     Precision contribution named, each with its shortfall; spell power,
--     spell crit, expertise, mana regeneration, mana pool, armour and damage
--     reduction.  A value the client withholds reads "hidden in combat" rather
--     than a stale number.
--   * right-click a slot row: it expands in place with the guide's own option
--     list, the BiS first, each entry carrying a three-state mark (gold tick =
--     worn, green tick = in your bags, grey dot = not owned, and no mark at all
--     for an entry with no published item id - the project never guesses).
--   * left-click an entry in an expanded row: it equips into THAT slot.
--
-- The guide's own helpers are used wherever they are reachable from another
-- file (ns.Guide:ItemState for owned / worn / in bags, its tick helpers, its
-- exported MakeIcon / RowHeight / StatusFor the moment the guide publishes
-- them).  The rest - the icon button, the tooltip, the text measuring - is the
-- same client call sequence the guide uses, because those three are file-local
-- to Guide.lua and Guide.lua belongs to the guide work.
--
-- Nothing here polls: the page repaints in place from the events the client
-- sends, so the scroll position and the expanded rows survive a bag change.
-------------------------------------------------------------------------------
local ADDON_NAME, ns = ...

local M = {}
ns.CharacterTab = M

-------------------------------------------------------------------------------
-- Widget helpers
--
-- ns.UI (Onboarding.lua) owns these.  They are used when it loaded, and the
-- same contract is answered locally when it did not: the guide's Character tab
-- must never take the whole window down because another file failed to load.
-------------------------------------------------------------------------------
local function FallbackCall(obj, method, ...)
    if type(obj) ~= "table" then return false end
    local ok, fn = pcall(function() return obj[method] end)
    if not ok or type(fn) ~= "function" then return false end
    return (pcall(fn, obj, ...) and true) or false
end

local function FallbackNewFrame(frameType, name, parent, template)
    local create = _G.CreateFrame
    if type(create) ~= "function" then return nil, false end
    if template ~= nil then
        local ok, f = pcall(create, frameType, name, parent, template)
        if ok and type(f) == "table" then return f, true end
    end
    local ok2, f2 = pcall(create, frameType, name, parent)
    if ok2 and type(f2) == "table" then return f2, false end
    return nil, false
end

local function FallbackNewFont(parent, template, size)
    if type(parent) ~= "table" then return nil end
    local ok, fs = pcall(parent.CreateFontString, parent, nil, "ARTWORK", template or "ShockblessedFontBody")
    if not ok or type(fs) ~= "table" then
        local ok2, fs2 = pcall(parent.CreateFontString, parent, nil, "ARTWORK")
        if not ok2 then return nil end
        fs = fs2
    end
    if size then FallbackCall(fs, "SetFont", "Fonts\\FRIZQT__.TTF", size, "") end
    return fs
end

local function FallbackSetText(fs, text)
    return FallbackCall(fs, "SetText", text)
end

local function FallbackSetShown(frame, shown)
    if type(frame) ~= "table" then return false end
    if FallbackCall(frame, "SetShown", shown and true or false) then return true end
    if shown then return FallbackCall(frame, "Show") end
    return FallbackCall(frame, "Hide")
end

local function FallbackNewButton(parent, text, width, height)
    local b = FallbackNewFrame("Button", nil, parent, "UIPanelButtonTemplate")
    if not b then return nil end
    FallbackCall(b, "SetSize", width or 110, height or 22)
    FallbackCall(b, "SetNormalFontObject", "ShockblessedFontSmall")
    FallbackCall(b, "SetText", text)
    return b
end

local UI = ns.UI
local Call = (UI and UI.Call) or FallbackCall
local NewFrame = (UI and UI.NewFrame) or FallbackNewFrame
local NewFont = (UI and UI.NewFont) or FallbackNewFont
local SetText = (UI and UI.SetText) or FallbackSetText
local SetShown = (UI and UI.SetShown) or FallbackSetShown
local NewButton = (UI and UI.NewButton) or FallbackNewButton

-------------------------------------------------------------------------------
-- Layout
-------------------------------------------------------------------------------
local PAGE_W_FALLBACK = 856          -- the guide's content frame is 900-14-30
local MARGIN = 10
local COL_W = 250                    -- one slot column
local COL_GAP = 10
local ROW_H = 24                     -- a collapsed slot row
local SLOT_ICON = 20
local OPT_ICON = 16                  -- the guide's MakeIcon is 16 px
local TICK = 14
local MODEL_W, MODEL_H = 300, 320
local HEAD_H = 24
local STATUS_H = 18
local ZONE_GAP = 16
local STAT_COL_W = 410
local STAT_GAP = 16
local STAT_LABEL_W = 170
local STAT_VALUE_W = 130
local STAT_STATUS_W = 110
local TEXT_PAD = 8

-- The per-character fallback the guide's own measuring uses when the client
-- cannot answer FontString:GetStringHeight().
local PX_PER_CHAR = 6.4
local LINE_H = 15
local ROW_PAD = 6

-- The guide window's palette: cream text, one terracotta accent.
local GOLD = { 0.85, 0.47, 0.34 }
local GREEN = { 0.55, 0.75, 0.47 }
local RED = { 0.88, 0.44, 0.36 }
local GREY = { 0.69, 0.68, 0.65 }
local DIM = { 0.53, 0.52, 0.50 }
local WHITE = { 0.94, 0.93, 0.90 }
local GRADE_COLORS, ResearchLines     -- defined with the gear research helpers

local HIDDEN = "hidden in combat"

-------------------------------------------------------------------------------
-- The slot table
--
-- `inv` is the client's own slot name, handed to C_PaperDollInfo.GetInventorySlotInfo
-- at run time: the inventory id is never hard-coded, and a client without that
-- API still gets a readable row (equipping then refuses with a clear message).
-- `data` names the GuideData.gear entries whose options the row expands into;
-- "Main hand (1H swap)" is an alternative for the main hand, never a slot of
-- its own, and the relic row is the libram.
-------------------------------------------------------------------------------
local SLOT_DEFS = {
    { key = "Head",      label = "Head",      inv = "HeadSlot",          data = { "Head" },                left = true },
    { key = "Neck",      label = "Neck",      inv = "NeckSlot",          data = { "Neck" },                left = true },
    { key = "Shoulders", label = "Shoulders", inv = "ShoulderSlot",      data = { "Shoulders" },           left = true },
    { key = "Back",      label = "Back",      inv = "BackSlot",          data = { "Back" },                left = true },
    { key = "Chest",     label = "Chest",     inv = "ChestSlot",         data = { "Chest" },               left = true },
    { key = "Wrists",    label = "Wrists",    inv = "WristSlot",         data = { "Wrists" },              left = true },
    { key = "Hands",     label = "Hands",     inv = "HandsSlot",         data = { "Hands" },               left = true },
    { key = "Waist",     label = "Waist",     inv = "WaistSlot",         data = { "Waist" },               left = true },
    { key = "Legs",      label = "Legs",      inv = "LegsSlot",          data = { "Legs" },                left = true },
    { key = "Feet",      label = "Feet",      inv = "FeetSlot",          data = { "Feet" },                left = false },
    { key = "Finger1",   label = "Finger 1",  inv = "Finger0Slot",       data = { "Rings" }  ,            left = false },
    { key = "Finger2",   label = "Finger 2",  inv = "Finger1Slot",       data = { "Rings" }  ,            left = false },
    { key = "Trinket1",  label = "Trinket 1", inv = "Trinket0Slot",      data = { "Trinkets" } ,           left = false },
    { key = "Trinket2",  label = "Trinket 2", inv = "Trinket1Slot",      data = { "Trinkets" } ,           left = false },
    { key = "MainHand",  label = "Main hand", inv = "MainHandSlot",      data = { "Main hand (2H)", "Main hand (1H + shield)" } },
    { key = "OffHand",   label = "Off hand",  inv = "SecondaryHandSlot", data = { "Off hand (shield)" },            left = false },
    { key = "Relic",     label = "Relic",     inv = "RangedSlot",        data = { "Relic (libram)" },      left = false },
}

-------------------------------------------------------------------------------
-- State
-------------------------------------------------------------------------------
M.page = nil
M.built = false
M.buildCount = 0
M.slots = {}        -- the built slot records, both columns
M.expanded = {}     -- slot key -> true; kept across a rebuild inside a session
M.rows = {}         -- live stat rows, repainted in place
M.live = {}         -- live slot / option records, repainted in place
M.pendingIcons = {} -- item id -> { texture, ... } waiting for item data
M.status = nil      -- the status FontString under the header
M.modelKind = "none"
M.stats = { equips = 0, refusedCombat = 0, refusedOther = 0, refreshes = 0, last = nil }
M.lastY = -40

-------------------------------------------------------------------------------
-- Reading client objects without raising
-------------------------------------------------------------------------------
local function Probe(obj, method)
    if type(obj) ~= "table" then return nil end
    local ok, fn = pcall(function() return obj[method] end)
    if ok and type(fn) == "function" then return fn end
    return nil
end

local function Read(obj, key)
    if type(obj) ~= "table" then return nil end
    local ok, v = pcall(function() return obj[key] end)
    if ok then return v end
    return nil
end

--- A global function, or nil when this client does not have it.
local function GlobalFn(name)
    local fn = _G[name]
    if type(fn) == "function" then return fn end
    return nil
end

--- Call a global, never raising.  Every value it produced is returned.
local function Call0(name, ...)
    local fn = GlobalFn(name)
    if not fn then return nil end
    local ok, a, b, c, d = pcall(fn, ...)
    if not ok then return nil end
    return a, b, c, d
end

--- A value the client withholds is never compared, concatenated or used in
--- arithmetic: it comes back as nil with `secret` true.
local function Plain(v)
    local isSecret = _G.issecretvalue
    if type(isSecret) == "function" then
        local ok, r = pcall(isSecret, v)
        if ok and r == true then return nil, true end
    end
    return v, false
end

--- Read a number from a client call.  Returns (number, nil) or (nil, reason).
local function ReadNumber(fn, ...)
    if type(fn) ~= "function" then return nil, "missing" end
    local ok, v = pcall(fn, ...)
    if not ok then return nil, "raised" end
    local plain, secret = Plain(v)
    if secret then return nil, "secret" end
    if type(plain) ~= "number" then return nil, "type" end
    return plain, nil
end

local function Num(name, ...)
    return ReadNumber(GlobalFn(name), ...)
end

-------------------------------------------------------------------------------
-- Formatting
-------------------------------------------------------------------------------
local function fmtPct(v)
    return string.format("%.2f%%", v)
end

local function fmtNum(v)
    local s = tostring(math.floor(v + 0.5))
    local sign = ""
    if string.sub(s, 1, 1) == "-" then
        sign = "-"
        s = string.sub(s, 2)
    end
    local out = ""
    while #s > 3 do
        out = "," .. string.sub(s, -3) .. out
        s = string.sub(s, 1, -4)
    end
    return sign .. s .. out
end

local function fmtOne(v)
    return string.format("%.1f", v)
end

-------------------------------------------------------------------------------
-- The guide's own helpers
--
-- The guide owns the item logic; this tab consumes it instead of building a
-- second copy.  StatusFor, MakeIcon and RowHeight are file-local to Guide.lua
-- today, so each one is used the moment the guide exports it and otherwise
-- answered with the same client call sequence the guide itself uses.
-------------------------------------------------------------------------------
local function Guide()
    local G = ns.Guide
    if type(G) == "table" then return G end
    return nil
end

--- "equipped" | "bags" | nil - the guide's own owned-item answer.
local function OwnedState(id)
    if type(id) ~= "number" then return nil end
    local G = Guide()
    if G and type(G.ItemState) == "function" then
        local ok, state = pcall(G.ItemState, G, id)
        if ok then return state end
    end
    return nil
end

--- The guide's StatusFor: the word and colour for an item id.
local function StatusFor(id)
    local G = Guide()
    if G and type(G.StatusFor) == "function" then
        local ok, text, color = pcall(G.StatusFor, G, id)
        if ok and type(text) == "string" then return text, color end
    end
    local state = OwnedState(id)
    if state == "equipped" then return "equipped", GOLD end
    if state == "bags" then return "in bags", GREEN end
    return "", GREY
end

--- The guide's RowHeight: how tall the row holding `fs` must be.
local function RowHeight(fs, text, width, minH)
    local G = Guide()
    if G and type(G.RowHeight) == "function" then
        local ok, h = pcall(G.RowHeight, G, fs, text, width, minH)
        if ok and type(h) == "number" and h > 0 then return h end
    end
    if not fs then return minH end
    local getHeight = Probe(fs, "GetStringHeight")
    if getHeight then
        local ok, h = pcall(getHeight, fs)
        if ok and type(h) == "number" and h > 0 then
            return math.max(minH, math.ceil(h) + ROW_PAD)
        end
    end
    local len = type(text) == "string" and #text or 0
    local lines = math.max(1, math.ceil((len * PX_PER_CHAR) / math.max(1, width)))
    return math.max(minH, lines * LINE_H + ROW_PAD)
end

--- The guide's WrapFont: bound the region and let it wrap.
local function WrapFont(fs, width)
    if not fs then return end
    Call(fs, "SetWidth", width)
    Call(fs, "SetWordWrap", true)
    Call(fs, "SetJustifyH", "LEFT")
    Call(fs, "SetJustifyV", "TOP")
end

-------------------------------------------------------------------------------
-- Item data, icons and the client's own tooltip
-------------------------------------------------------------------------------
local function IsTexture(v)
    if type(v) == "number" then return v > 0 end
    return type(v) == "string" and v ~= ""
end

--- The texture for an item id, or nil when the client cannot answer yet.
local function ItemTexture(id, allowRequest)
    if type(id) ~= "number" then return nil end
    local C = _G.C_Item
    if type(C) == "table" then
        local fn = Probe(C, "GetItemIconByID")
        if fn then
            local ok, v = pcall(fn, id)
            if ok and IsTexture(v) then return v end
        end
        fn = Probe(C, "GetItemIcon")
        if fn then
            local ok, v = pcall(fn, id)
            if ok and IsTexture(v) then return v end
        end
        fn = Probe(C, "GetItemInfoInstant")
        if fn then
            local ok, _a, _b, _c, _d, icon = pcall(fn, id)
            if ok and IsTexture(icon) then return icon end
        end
        if allowRequest then
            fn = Probe(C, "GetItemInfo")
            if fn then
                local ok, _1, _2, _3, _4, _5, _6, _7, _8, _9, tex = pcall(fn, id)
                if ok and IsTexture(tex) then return tex end
            end
        end
    end
    local g = GlobalFn("GetItemIcon")
    if g then
        local ok, v = pcall(g, id)
        if ok and IsTexture(v) then return v end
    end
    return nil
end

local function RequestItemData(id)
    local C = _G.C_Item
    local fn = type(C) == "table" and Probe(C, "RequestLoadItemDataByID") or nil
    if fn then pcall(fn, id) end
end

local function RememberPending(id, tex)
    if type(id) ~= "number" or type(tex) ~= "table" then return end
    local list = M.pendingIcons[id]
    if not list then
        list = {}
        M.pendingIcons[id] = list
    end
    list[#list + 1] = tex
end

--- Fill in the icons whose item data arrived after the page was built.
local function ItemDataArrived(itemID)
    if type(itemID) ~= "number" then return 0 end
    local list = M.pendingIcons[itemID]
    if not list then return 0 end
    local tex = ItemTexture(itemID, true)
    if not tex then return 0 end
    M.pendingIcons[itemID] = nil
    local n = 0
    for _, t in ipairs(list) do
        if Call(t, "SetTexture", tex) then n = n + 1 end
    end
    return n
end

--- The item name the client knows, or nil.
local function ItemName(id)
    if type(id) ~= "number" then return nil end
    local C = _G.C_Item
    if type(C) == "table" then
        local fn = Probe(C, "GetItemNameByID")
        if fn then
            local ok, v = pcall(fn, id)
            local plain = ok and Plain(v) or nil
            if type(plain) == "string" and plain ~= "" then return plain end
        end
        fn = Probe(C, "GetItemInfo")
        if fn then
            local ok, v = pcall(fn, id)
            local plain = ok and Plain(v) or nil
            if type(plain) == "string" and plain ~= "" then return plain end
        end
    end
    local g = GlobalFn("GetItemInfo")
    if g then
        local ok, v = pcall(g, id)
        local plain = ok and Plain(v) or nil
        if type(plain) == "string" and plain ~= "" then return plain end
    end
    return nil
end

--- The client's own quality colour for an item quality, or white.
local function QualityColor(quality)
    if type(quality) ~= "number" then return WHITE end
    local C = _G.C_Item
    local fn = type(C) == "table" and Probe(C, "GetItemQualityColor") or nil
    if fn then
        local ok, r, g, b = pcall(fn, quality)
        if ok and type(r) == "number" and type(g) == "number" and type(b) == "number" then
            return { r, g, b }
        end
    end
    return WHITE
end

local function HideTooltip()
    local tt = _G.GameTooltip
    if type(tt) ~= "table" then return end
    Call(tt, "Hide")
    local hide = GlobalFn("GameTooltip_HideShoppingTooltips")
    if hide then pcall(hide, tt) end
end

--- The client's own compare step, exactly as its item buttons run it.
local function CompareTick()
    local tt = _G.GameTooltip
    if type(tt) ~= "table" then return end
    local util = _G.TooltipUtil
    local want = false
    local fn = type(util) == "table" and Probe(util, "ShouldDoItemComparison") or nil
    if fn then
        local ok, r = pcall(fn, tt)
        want = (ok and r == true)
    else
        local im = GlobalFn("IsModifiedClick")
        if im then
            local ok, r = pcall(im, "COMPAREITEMS")
            want = (ok and r == true)
        end
    end
    if want then
        local show = GlobalFn("GameTooltip_ShowCompareItem")
        if show then pcall(show, tt) end
    else
        local hide = GlobalFn("GameTooltip_HideShoppingTooltips")
        if hide then pcall(hide, tt) end
    end
end

--- The client's own item tooltip.  No line is ever added by hand: a tooltip
--- that is not the client's cannot be Shift-compared.
local function ShowItemTooltip(owner, id)
    local tt = _G.GameTooltip
    if type(tt) ~= "table" then return false end
    -- An id the client does not know makes its tooltip refresh raise later,
    -- outside any pcall here, so such an id never reaches the tooltip.
    if type(id) ~= "number" then return false end
    do
        local CI = _G.C_Item
        if type(CI) == "table" and type(CI.DoesItemExistByID) == "function" then
            local okE, exists = pcall(CI.DoesItemExistByID, id)
            if okE and exists == false then return false end
        end
    end
    if not Call(tt, "SetOwner", owner, "ANCHOR_RIGHT") then return false end
    local shown = false
    local fn = Probe(tt, "SetItemByID")
    if fn then shown = pcall(fn, tt, id) end
    if not shown then
        local fn2 = Probe(tt, "SetHyperlink")
        if fn2 then shown = pcall(fn2, tt, "item:" .. tostring(id)) end
    end
    if not shown then
        Call(tt, "Hide")
        return false
    end
    Call(tt, "Show")
    return true
end

--- A 16 px button holding an item icon, with the client's own tooltip on it.
-- The guide's MakeIcon is used when the guide exports it; the fallback below
-- makes the same client calls in the same order.
local function LocalMakeIcon(parent, ref)
    local b = NewFrame("Button", nil, parent)
    if not b then return nil end
    Call(b, "SetSize", OPT_ICON, OPT_ICON)
    Call(b, "EnableMouse", true)
    local tex = nil
    local ok, t = pcall(b.CreateTexture, b, nil, "ARTWORK")
    if ok then tex = t end
    if tex then Call(tex, "SetAllPoints", b) end
    local texture = ItemTexture(ref.id, false)
    if tex then
        if texture then
            Call(tex, "SetTexture", texture)
        else
            RequestItemData(ref.id)
            RememberPending(ref.id, tex)
        end
    end
    b.__ref = ref
    Call(b, "SetScript", "OnEnter", function(self)
        if ShowItemTooltip(self, ref.id) then
            Call(self, "SetScript", "OnUpdate", function() CompareTick() end)
        end
    end)
    Call(b, "SetScript", "OnLeave", function(self)
        Call(self, "SetScript", "OnUpdate", nil)
        HideTooltip()
    end)
    return b
end

local function MakeIcon(parent, ref)
    local G = Guide()
    if G and type(G.MakeIcon) == "function" then
        local ok, icon = pcall(G.MakeIcon, G, parent, ref)
        if ok and type(icon) == "table" then return icon end
    end
    return LocalMakeIcon(parent, ref)
end

-------------------------------------------------------------------------------
-- The client APIs this tab reads
-------------------------------------------------------------------------------
local function InCombat()
    if type(ns.InLockdown) == "function" then
        local ok, v = pcall(ns.InLockdown, ns)
        if ok and v == true then return true end
    end
    local f = GlobalFn("InCombatLockdown")
    if f then
        local ok, v = pcall(f)
        if ok and v == true then return true end
    end
    return false
end

--- C_Secrets.ShouldUnitStatsBeSecret - the check the stat block is built on.
local function StatsSecret()
    local S = _G.C_Secrets
    local fn = type(S) == "table" and Probe(S, "ShouldUnitStatsBeSecret") or nil
    if not fn then return false end
    local ok, v = pcall(fn)
    if not ok then
        local ok2, v2 = pcall(fn, "player")
        if not ok2 then return false end
        v = v2
    end
    local plain, secret = Plain(v)
    if secret then return true end
    return plain == true
end

--- C_PaperDollInfo.GetInventorySlotInfo -> invSlot, texture, checkRelic
local function SlotInfo(invName)
    local P = _G.C_PaperDollInfo
    local fn = type(P) == "table" and Probe(P, "GetInventorySlotInfo") or nil
    if not fn then return nil, nil, nil, "C_PaperDollInfo.GetInventorySlotInfo is missing" end
    local ok, id, tex, relic = pcall(fn, invName)
    if not ok then return nil, nil, nil, "GetInventorySlotInfo(\"" .. tostring(invName) .. "\") raised" end
    local plainId, secret = Plain(id)
    if secret then return nil, nil, nil, "the client withheld the slot id" end
    if type(plainId) ~= "number" then
        return nil, nil, nil, "the client does not know the slot name " .. tostring(invName)
    end
    return plainId, Plain(tex), (relic == true), nil
end

local function WornItemID(invSlot)
    if type(invSlot) ~= "number" then return nil end
    local v = Call0("GetInventoryItemID", "player", invSlot)
    local plain = Plain(v)
    if type(plain) == "number" then return plain end
    return nil
end

local function WornTexture(invSlot)
    if type(invSlot) ~= "number" then return nil end
    local v = Call0("GetInventoryItemTexture", "player", invSlot)
    local plain = Plain(v)
    if IsTexture(plain) then return plain end
    return nil
end

local function WornQuality(invSlot)
    if type(invSlot) ~= "number" then return nil end
    local v = Call0("GetInventoryItemQuality", "player", invSlot)
    local plain = Plain(v)
    if type(plain) == "number" then return plain end
    return nil
end

local function WornLink(invSlot)
    if type(invSlot) ~= "number" then return nil end
    local plain = Plain((Call0("GetInventoryItemLink", "player", invSlot)))
    if type(plain) == "string" and plain ~= "" then return plain end
    return nil
end

--- The worn item's real item level (upgrades included where the client knows).
local function WornItemLevel(invSlot)
    local link = WornLink(invSlot)
    if not link then return nil end
    local CI = _G.C_Item
    local detailed = (type(CI) == "table" and Probe(CI, "GetDetailedItemLevelInfo"))
        or GlobalFn("GetDetailedItemLevelInfo")
    if detailed then
        local ok, v = pcall(detailed, link)
        local p = ok and Plain(v) or nil
        if type(p) == "number" and p > 0 then return p end
    end
    local info = (type(CI) == "table" and Probe(CI, "GetItemInfo")) or GlobalFn("GetItemInfo")
    if info then
        local ok, _n, _l, _q, lvl = pcall(info, link)
        local p = ok and Plain(lvl) or nil
        if type(p) == "number" and p > 0 then return p end
    end
    return nil
end

--- 0..1, or nil for an item without durability.
local function WornDurability(invSlot)
    if type(invSlot) ~= "number" then return nil end
    local cur, max = Call0("GetInventoryItemDurability", invSlot)
    cur, max = Plain(cur), Plain(max)
    if type(cur) == "number" and type(max) == "number" and max > 0 then
        return cur / max
    end
    return nil
end

--- The permanent enchant id from the item link (0 = none), nil if unreadable.
local function WornEnchant(invSlot)
    local link = WornLink(invSlot)
    if not link then return nil end
    local e = string.match(link, "item:%-?%d+:(%-?%d*)")
    if e == nil then return nil end
    return tonumber(e) or 0
end

--- The bags the player carries, 0 (backpack) first.  NUM_BAG_SLOTS is the
--- client's own constant; the fallback is only used when it is missing.
local function BagCount()
    local n = tonumber(_G.NUM_BAG_SLOTS)
    if type(n) ~= "number" or n < 1 then n = 4 end
    return n
end

--- Where an item sits in the bags: bag, slot - or nil when it is not there.
local function FindInBags(itemID)
    if type(itemID) ~= "number" then return nil end
    local C = _G.C_Container
    if type(C) ~= "table" then return nil end
    local numSlots = Probe(C, "GetContainerNumSlots")
    local getID = Probe(C, "GetContainerItemID")
    if not numSlots or not getID then return nil end
    for bag = 0, BagCount() do
        local ok, n = pcall(numSlots, bag)
        if ok and type(n) == "number" then
            for slot = 1, n do
                local ok2, id = pcall(getID, bag, slot)
                if ok2 then
                    local plain = Plain(id)
                    if plain == itemID then return bag, slot end
                end
            end
        end
    end
    return nil
end

-------------------------------------------------------------------------------
-- Messages
-------------------------------------------------------------------------------
local function Say(text, color)
    M.stats.last = text
    if M.status then
        SetText(M.status, text)
        local c = color or GREY
        Call(M.status, "SetTextColor", c[1], c[2], c[3])
    end
    if type(ns.Print) == "function" then
        pcall(ns.Print, ns, text)
    end
end

-------------------------------------------------------------------------------
-- The stat block
-------------------------------------------------------------------------------
--- The caps come from the guide's own data where it publishes them.
local function Caps()
    local cap8, capExpertise = 8, 6.5
    local DATA = ns.GuideData
    if type(DATA) == "table" then
        local budget = DATA.hitBudget
        if type(budget) == "table" and type(budget.cap) == "number" then cap8 = budget.cap end
        local stats = type(DATA.rotation) == "table" and DATA.rotation.stats or nil
        if type(stats) == "table" then
            for _, s in ipairs(stats) do
                if type(s) == "table" and s.label == "Expertise" and type(s.cap) == "string" then
                    local n = tonumber(string.match(s.cap, "(%d+%.?%d*)"))
                    if n then capExpertise = n end
                end
            end
        end
    end
    -- The boss cap is the classic 17% miss against a +3 target minus the 1%
    -- floor that cannot be removed; the guide's own note says Divine Precision
    -- 2/2 "brings Holy Shock to 16% Spell Hit" (GuideData.lua, Unified Hit row).
    return cap8, 16, capExpertise
end

-- Divine Precision 2/2 is worth 8% Holy spell hit on this client.  The number
-- is the guide's own published fact (GuideData.lua, Unified Hit note); it is
-- only ever NAMED in the note, never added to a measured value.
local DIVINE_PRECISION_HOLY_HIT = 8

local function RatingBonus(constantName)
    local index = _G[constantName]
    if type(index) ~= "number" then return nil, constantName .. " is not defined on this client" end
    local v, err = ReadNumber(GlobalFn("GetCombatRatingBonus"), index)
    if v == nil then return nil, "GetCombatRatingBonus(" .. constantName .. ") " .. tostring(err) end
    return v, nil
end

local function SumHit(rating, ratingErr, modifier, modifierErr)
    if rating == nil and modifier == nil then
        return nil, tostring(ratingErr) .. "; " .. tostring(modifierErr)
    end
    return (rating or 0) + (modifier or 0), nil
end

local function Shortfall(value, cap)
    if value == nil then return "", GREY end
    local short = cap - value
    if short <= 0.005 then return "cap reached", GREEN end
    return fmtPct(short) .. " short", RED
end

--- The measured unified hit: rating plus the non-rating part, both read from
--- the client.  Returns total, rating, modifier, ratingError, modifierError.
local function UnifiedTotal()
    local rating, rerr = RatingBonus("CR_HIT_MELEE")
    local modifier, merr = Num("GetHitModifier")
    local total = SumHit(rating, rerr, modifier, merr)
    return total, rating, modifier, rerr, merr
end

local function UnifiedHit()
    local cap8 = Caps()
    local total, rating, modifier, rerr = UnifiedTotal()
    if total == nil then
        return "not reported by this client", GREY, "", GREY,
            "the client answered neither GetCombatRatingBonus(CR_HIT_MELEE) nor GetHitModifier()"
    end
    local note = string.format("gear %s + effects %s. Level 60 mobs need 5%%, raid bosses 8%%.",
        rating and fmtPct(rating) or "?", modifier and fmtPct(modifier) or "?")
    local status, scolor = Shortfall(total, cap8)
    return fmtPct(total) .. " / " .. fmtNum(cap8) .. "%", WHITE, status, scolor, note
end

local function HolySpellHit()
    local _, cap16 = Caps()
    local rating, rerr = RatingBonus("CR_HIT_SPELL")
    local modifier, merr = Num("GetSpellHitModifier")
    local total = SumHit(rating, rerr, modifier, merr)
    if total == nil then
        return "not reported by this client", GREY, "", GREY,
            "the client answered neither GetCombatRatingBonus(CR_HIT_SPELL) nor GetSpellHitModifier()"
    end
    -- Divine Precision 2/2 (in both Shockadin builds) adds 8% Holy spell hit
    -- that the client does not include in its own number.
    local withTalent = total + DIVINE_PRECISION_HOLY_HIT
    local note = string.format("gear %s + Divine Precision %d%%. Level 60 mobs need 4%%, raid bosses 16%%.",
        fmtPct(total), DIVINE_PRECISION_HOLY_HIT)
    local status, scolor = Shortfall(withTalent, cap16)
    return fmtPct(withTalent) .. " / " .. fmtNum(cap16) .. "%", WHITE, status, scolor, note
end

local function Expertise()
    local _, _, cap = Caps()
    local v, err = Num("GetExpertisePercent")
    if v == nil then
        v, err = Num("GetExpertise")
    end
    if v == nil then
        return "not reported by this client", GREY, "", GREY,
            "GetExpertisePercent() / GetExpertise() " .. tostring(err)
    end
    local status, scolor = Shortfall(v, cap)
    return fmtPct(v) .. " / " .. fmtOne(cap) .. "%", WHITE, status, scolor,
        "removes dodges; parries too when attacking from the front"
end

local function SpellPower()
    local holy, err = Num("GetSpellBonusDamage", 2)
    if holy == nil then
        return "not reported by this client", GREY, "", GREY,
            "GetSpellBonusDamage(2) " .. tostring(err)
    end
    local lo, hi = holy, holy
    for school = 2, 7 do
        local v = Num("GetSpellBonusDamage", school)
        if v ~= nil then
            if v < lo then lo = v end
            if v > hi then hi = v end
        end
    end
    local note = "[GetSpellBonusDamage(2)]  Holy Shock, Exorcism, Consecration, Judgement"
    if lo ~= hi then
        note = note .. string.format("; other schools %s to %s", fmtNum(lo), fmtNum(hi))
    else
        note = note .. "; the same in every school"
    end
    return fmtNum(holy), WHITE, "", GREY, note
end

local function SpellCrit()
    local v, err = Num("GetSpellCritChance", 2)
    if v == nil then
        return "not reported by this client", GREY, "", GREY,
            "GetSpellCritChance(2) " .. tostring(err)
    end
    return fmtPct(v), WHITE, "", GREY, "[GetSpellCritChance(2)]  Holy school; 150% crits, feeds Vengeance"
end

local function SpellPenetration()
    local v, err = Num("GetSpellPenetration")
    if v == nil then
        return "not reported by this client", GREY, "", GREY,
            "GetSpellPenetration() " .. tostring(err)
    end
    return fmtNum(v), WHITE, "", GREY, "[GetSpellPenetration()]  only matters against resistances"
end

--- One of the client's three mana numbers.  The client does not label their
--- units, so the row names the call and says nothing the client has not said.
local function ManaValue(name, api)
    return function()
        local v, err = Num(name)
        if v == nil then
            return "not reported by this client", GREY, "", GREY, api .. " " .. tostring(err)
        end
        return fmtNum(v), WHITE, "", GREY, ""
    end
end

local function ManaPool()
    local v, err = ReadNumber(GlobalFn("UnitPowerMax"), "player", 0)
    if v == nil then
        return "not reported by this client", GREY, "", GREY, "UnitPowerMax(\"player\", 0) " .. tostring(err)
    end
    return fmtNum(v), WHITE, "", GREY, "[UnitPowerMax(\"player\", 0)]  the buffer for a long fight"
end

local function ArmorValue()
    local v, err = Num("UnitArmor", "player")
    if v == nil then
        return "not reported by this client", GREY, "", GREY, "UnitArmor(\"player\") " .. tostring(err)
    end
    return fmtNum(v), WHITE, "", GREY, "[UnitArmor(\"player\")]"
end

local function ReductionValue(againstTarget)
    return function()
        local armor, aerr = Num("UnitArmor", "player")
        if armor == nil then
            return "not reported by this client", GREY, "", GREY, "UnitArmor(\"player\") " .. tostring(aerr)
        end
        local P = _G.C_PaperDollInfo
        local fn
        if againstTarget then
            fn = type(P) == "table" and Probe(P, "GetArmorEffectivenessAgainstTarget") or nil
        else
            fn = type(P) == "table" and Probe(P, "GetArmorEffectiveness") or nil
        end
        if not fn then
            return "not reported by this client", GREY, "", GREY,
                "C_PaperDollInfo." ..
                    (againstTarget and "GetArmorEffectivenessAgainstTarget" or "GetArmorEffectiveness") ..
                    " is missing"
        end
        local ok, v = pcall(fn, armor, 63)
        if not ok then
            if againstTarget then return "no target", GREY, "", GREY, "the client did not answer for your target" end
            return "not reported by this client", GREY, "", GREY, "GetArmorEffectiveness(armor, 63) raised"
        end
        local plain, secret = Plain(v)
        if secret then return nil, nil, nil, nil, nil, "secret" end
        if type(plain) ~= "number" then
            if againstTarget then return "no target", GREY, "", GREY, "the client did not answer for your target" end
            return "not reported by this client", GREY, "", GREY, "the client did not answer a number"
        end
        local note = againstTarget
            and "[C_PaperDollInfo.GetArmorEffectivenessAgainstTarget(armor)]"
            or "[C_PaperDollInfo.GetArmorEffectiveness(armor, 63)]  against a level 63 attacker"
        return fmtPct(plain), WHITE, "", GREY, note
    end
end

-------------------------------------------------------------------------------
-- Progression: what stands between Kaladin and the level 60 Shockadin kit
-------------------------------------------------------------------------------
local function LevelRow()
    local level = Plain(UnitLevel("player")) or 0
    if level >= 60 then return "60", GREEN, "max level", GREEN, "" end
    local xp, xpMax = Plain(UnitXP("player")), Plain(UnitXPMax("player"))
    local status = ""
    if type(xp) == "number" and type(xpMax) == "number" and xpMax > 0 then
        status = ("%d%% to %d"):format(math.floor(100 * xp / xpMax), level + 1)
    end
    return level .. " / 60", WHITE, status, GOLD, "Level 60 unlocks the Reals gear and the Libram of Law."
end

local function RealsData()
    local DATA = ns.GuideData
    return DATA and DATA.currency, DATA and DATA.reals or {}
end

local function CoreOrder()
    local _, reals = RealsData()
    local total, items = 0, {}
    for _, r in ipairs(reals) do
        if r.core then
            total = total + (r.cost or 0)
            items[#items + 1] = r
        end
    end
    return total, items
end

local function Owned(id)
    if type(id) ~= "number" then return false end
    local state = OwnedState(id)
    if state then return true end
    local ok, n = pcall(C_Item.GetItemCount, id, true)
    return ok and type(n) == "number" and n > 0
end

local function RealsRow()
    local currency = RealsData()
    local info = currency and C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo(currency.id)
    local have = info and Plain(info.quantity)
    if type(have) ~= "number" then return "not reported", GREY, "", GREY, "" end
    -- what the core order still costs, after what you already own
    local need = 0
    local _, items = CoreOrder()
    for _, r in ipairs(items) do
        if not Owned(r.id) then need = need + (r.cost or 0) end
    end
    local status, color = "enough", GREEN
    if have < need then status, color = (need - have) .. " to go", RED end
    return have .. " / " .. need, WHITE, status, color,
        "Pix Xizzix, Booty Bay (28.4, 75.8). Bank what you cannot carry."
end

local function CoreGearRow()
    local _, items = CoreOrder()
    local owned, missing = 0, {}
    for _, r in ipairs(items) do
        if Owned(r.id) then owned = owned + 1 else missing[#missing + 1] = r.name end
    end
    if #items == 0 then return "", GREY, "", GREY, "" end
    local color = owned == #items and GREEN or GOLD
    local note = #missing > 0 and ("Still to buy: " .. table.concat(missing, ", ") .. ".") or "All bought."
    return owned .. " / " .. #items, WHITE, owned == #items and "done" or "", color, note
end

local function DurabilityRow()
    local lowest, where = nil, nil
    for slot = 1, 18 do
        local d = WornDurability(slot)
        if d and (not lowest or d < lowest) then lowest, where = d, slot end
    end
    if not lowest then return "-", GREY, "", GREY, "" end
    local pct = math.floor(lowest * 100 + 0.5)
    local color, status = GREEN, ""
    if pct < 25 then color, status = RED, "repair now"
    elseif pct < 50 then color, status = GOLD, "repair soon" end
    local name = where and _G[({ [1] = "HEADSLOT", [3] = "SHOULDERSLOT", [5] = "CHESTSLOT", [6] = "WAISTSLOT",
        [7] = "LEGSSLOT", [8] = "FEETSLOT", [9] = "WRISTSLOT", [10] = "HANDSSLOT", [16] = "MAINHANDSLOT",
        [17] = "SECONDARYHANDSLOT" })[where] or ""]
    return pct .. "%", color, status, color, type(name) == "string" and name ~= "" and ("Lowest: " .. name .. ".") or ""
end

local STAT_GROUPS = {
    { title = "PROGRESSION", column = 1, rows = {
        { key = "prog.level",  label = "Level",            fn = LevelRow },
        { key = "prog.reals",  label = "Reals (core order)", fn = RealsRow },
        { key = "prog.gear",   label = "Core Reals gear",  fn = CoreGearRow },
        { key = "prog.dura",   label = "Durability",       fn = DurabilityRow },
    } },
    { title = "HIT AND CAPS", column = 2, rows = {
        { key = "hit.unified", label = "Melee hit",         fn = UnifiedHit },
        { key = "hit.spell",   label = "Holy spell hit",    fn = HolySpellHit },
        { key = "expertise",   label = "Expertise",         fn = Expertise },
    } },
    { title = "DEFENSE", column = 1, rows = {
        { key = "def.armor",     label = "Armour",                     fn = ArmorValue },
        { key = "def.reduction", label = "Damage reduction (lvl 63)",  fn = ReductionValue(false) },
        { key = "def.target",    label = "Damage reduction vs target", fn = ReductionValue(true) },
    } },
    { title = "SPELL", column = 2, rows = {
        { key = "spell.power", label = "Spell power (Holy)", fn = SpellPower },
        { key = "spell.crit",  label = "Spell crit (Holy)",  fn = SpellCrit },
        { key = "spell.pen",   label = "Spell penetration",  fn = SpellPenetration },
    } },
    { title = "MANA", column = 1, rows = {
        { key = "mana.regen",  label = "Mana regen",
          fn = ManaValue("GetManaRegen", "GetManaRegen()") },
        { key = "mana.spirit", label = "Spirit regen",
          fn = ManaValue("GetManaRegenFromSpirit", "GetManaRegenFromSpirit()") },
        { key = "mana.power",  label = "Power regen",
          fn = ManaValue("GetPowerRegen", "GetPowerRegen(0)") },
        { key = "mana.pool",   label = "Mana pool", fn = ManaPool },
    } },
}

-------------------------------------------------------------------------------
-- Painting a stat row
-------------------------------------------------------------------------------
local function PaintStatRow(entry)
    if not entry or not entry.value then return end
    local secret = StatsSecret()
    local value, vcolor, status, scolor, note
    if secret then
        value, vcolor = HIDDEN, GREY
        status, scolor = "", GREY
        note = "the client withholds your stats in combat; they come back when the fight ends"
    else
        local ok, a, b, c, d, e = pcall(entry.fn)
        if ok then
            value, vcolor, status, scolor, note = a, b, c, d, e
            if e == "secret" then
                value, vcolor = HIDDEN, GREY
                status, scolor = "", GREY
                note = "the client withheld this value"
            end
        end
        if type(value) ~= "string" or value == "" then
            value, vcolor = "not reported by this client", GREY
        end
    end
    SetText(entry.value, value)
    Call(entry.value, "SetTextColor", vcolor[1], vcolor[2], vcolor[3])
    if entry.status then
        SetText(entry.status, status or "")
        local c = scolor or GREY
        Call(entry.status, "SetTextColor", c[1], c[2], c[3])
    end
    if entry.note then
        -- notes are for the player: no API names
        note = (note or ""):gsub("%s*%[[^%]]*%]%s*", " "):gsub("^%s+", "")
        SetText(entry.note, note)
    end
end

-------------------------------------------------------------------------------
-- Slot rows
-------------------------------------------------------------------------------
local function Place(frame, x, y, w, h)
    if type(frame) ~= "table" then return end
    Call(frame, "ClearAllPoints")
    Call(frame, "SetPoint", "TOPLEFT", M.page, "TOPLEFT", x, y)
    if w and h then Call(frame, "SetSize", w, h) end
end

local function SetColor(fs, color)
    if not fs or type(color) ~= "table" then return end
    Call(fs, "SetTextColor", color[1], color[2], color[3])
end

--- The three-state mark.  A tick is the client's own check-button glyph (no
--- texture path of ours is involved); the "not owned" mark is a plain grey dot.
--- An entry with no published item id gets no mark at all.
local function BuildMark(parent, x, y)
    local cb = NewFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    if cb then
        Call(cb, "SetSize", TICK, TICK)
        Call(cb, "SetPoint", "TOPLEFT", parent, "TOPLEFT", x, y)
        Call(cb, "EnableMouse", false)
        Call(cb, "SetChecked", false)
    end
    local dot = nil
    local ok, tex = pcall(parent.CreateTexture, parent, nil, "ARTWORK")
    if ok and type(tex) == "table" then
        dot = tex
        Call(dot, "SetSize", 5, 5)
        Call(dot, "SetPoint", "TOPLEFT", parent, "TOPLEFT", x + 5, y - 5)
        if not Call(dot, "SetColorTexture", DIM[1], DIM[2], DIM[3], 1) then
            Call(dot, "SetTexture", DIM[1], DIM[2], DIM[3], 1)
        end
        SetShown(dot, false)
    end
    return cb, dot
end

--- Paint one mark for an owned-state answer.  `state` is the guide's own
--- "equipped" / "bags" / nil; `hasID` says whether the entry publishes an id.
local function PaintMark(rec, state, hasID)
    if not rec then return end
    local cb, dot = rec.mark, rec.dot
    local status, color
    if not hasID then
        if cb then SetShown(cb, false) end
        if dot then SetShown(dot, false) end
        SetText(rec.status, "")
        rec.state = "noid"
        return
    end
    if state == "equipped" then
        if cb then
            SetShown(cb, true)
            Call(cb, "SetChecked", true)
            local tex = Probe(cb, "GetCheckedTexture")
            if tex then
                local ok, t = pcall(tex, cb)
                if ok and type(t) == "table" then Call(t, "SetVertexColor", GOLD[1], GOLD[2], GOLD[3]) end
            end
        end
        if dot then SetShown(dot, false) end
        status, color = "worn", GOLD
        rec.state = "worn"
    elseif state == "bags" then
        if cb then
            SetShown(cb, true)
            Call(cb, "SetChecked", true)
            local tex = Probe(cb, "GetCheckedTexture")
            if tex then
                local ok, t = pcall(tex, cb)
                if ok and type(t) == "table" then Call(t, "SetVertexColor", GREEN[1], GREEN[2], GREEN[3]) end
            end
        end
        if dot then SetShown(dot, false) end
        status, color = "in bags", GREEN
        rec.state = "bags"
    else
        if cb then SetShown(cb, false) end
        if dot then SetShown(dot, true) end
        status, color = "", GREY     -- the grey dot already says "not owned"
        rec.state = "none"
    end
    SetText(rec.status, status)
    SetColor(rec.status, color)
end

--- The slot's worn item, repainted in place.
local function PaintSlotRow(rec)
    if not rec then return end
    local id = WornItemID(rec.invSlot)
    rec.wornID = id
    local name = id and ItemName(id) or nil
    local quality = WornQuality(rec.invSlot)
    local texture = WornTexture(rec.invSlot)
    if not texture and id then texture = ItemTexture(id, false) end

    if rec.icon then
        if texture then
            Call(rec.icon, "SetTexture", texture)
        elseif rec.slotTexture then
            Call(rec.icon, "SetTexture", rec.slotTexture)
        end
    end
    if id and not texture then
        RequestItemData(id)
        if rec.icon then RememberPending(id, rec.icon) end
    end
    if rec.name then
        if id then
            SetText(rec.name, name or ("item " .. tostring(id)))
            SetColor(rec.name, QualityColor(quality))
        else
            SetText(rec.name, rec.emptyText or "empty")
            SetColor(rec.name, DIM)
        end
    end
    if rec.chevron then
        SetText(rec.chevron, rec.expanded and "-" or "+")
    end

    local ilvl = id and WornItemLevel(rec.invSlot) or nil
    rec.itemLevel = ilvl
    if rec.ilvl then
        SetText(rec.ilvl, ilvl and tostring(math.floor(ilvl + 0.5)) or "")
        SetColor(rec.ilvl, QualityColor(quality))
    end

    local dur = id and WornDurability(rec.invSlot) or nil
    rec.durability = dur
    if rec.durBar then
        if dur and dur < 1 then
            Call(rec.durBar, "SetWidth", math.max(1, SLOT_ICON * dur))
            if dur < 0.25 then
                Call(rec.durBar, "SetColorTexture", 0.88, 0.44, 0.36, 1)
            elseif dur < 0.6 then
                Call(rec.durBar, "SetColorTexture", 0.88, 0.66, 0.36, 1)
            else
                Call(rec.durBar, "SetColorTexture", 0.55, 0.75, 0.47, 1)
            end
            SetShown(rec.durBar, true)
        else
            SetShown(rec.durBar, false)
        end
    end

    -- Off-hand enchants only go on shields: a held-in-off-hand item is fine bare.
    local wants = rec.wantsEnchant and id ~= nil
    if wants and rec.key == "OffHand" then
        local equipLoc = nil
        local CI = _G.C_Item
        local info = (type(CI) == "table" and Probe(CI, "GetItemInfoInstant")) or GlobalFn("GetItemInfoInstant")
        if info then
            local ok, _id, _t, _st, loc = pcall(info, id)
            if ok then equipLoc = Plain(loc) end
        end
        wants = (equipLoc == "INVTYPE_SHIELD")
    end
    local ench = wants and WornEnchant(rec.invSlot) or nil
    rec.missingEnchant = (wants and ench == 0) and true or false
    if rec.labelFS then
        if rec.missingEnchant then
            SetText(rec.labelFS, rec.label .. " |cffe0705c!|r")
            SetColor(rec.labelFS, RED)
        else
            SetText(rec.labelFS, rec.label)
            SetColor(rec.labelFS, GREY)
        end
    end
end

--- The one-glance summary under the header: item level, BiS, enchants, repairs.
local function PaintSummary()
    if not M.summary then return end
    local lvlSum, lvlN, empty = 0, 0, 0
    local bisWorn, bisKnown, seenBis = 0, 0, {}
    local missing = {}
    local lowest, lowestLabel = nil, nil
    for i = 1, #M.slots do
        local rec = M.slots[i]
        if rec.wornID then
            if rec.itemLevel then lvlSum, lvlN = lvlSum + rec.itemLevel, lvlN + 1 end
        elseif rec.key ~= "OffHand" and rec.key ~= "Relic" then
            empty = empty + 1
        end
        local bis = rec.options and rec.options[1]
        if bis and bis.id and not seenBis[bis.id] then
            seenBis[bis.id] = true
            bisKnown = bisKnown + 1
            if bis.live and bis.live.state == "worn" then bisWorn = bisWorn + 1 end
        end
        if rec.missingEnchant then missing[#missing + 1] = rec.label end
        if rec.durability and (lowest == nil or rec.durability < lowest) then
            lowest, lowestLabel = rec.durability, rec.label
        end
    end

    local parts = {}
    if lvlN > 0 then
        parts[#parts + 1] = ("Equipped item level |cfff0eee6%.1f|r"):format(lvlSum / lvlN)
    end
    if bisKnown > 0 then
        local c = (bisWorn == bisKnown) and "|cff8cbf78" or "|cfff0eee6"
        parts[#parts + 1] = ("BiS worn %s%d of %d|r"):format(c, bisWorn, bisKnown)
    end
    if lowest then
        local c = (lowest < 0.25 and "|cffe0705c") or (lowest < 0.6 and "|cffe0a95b") or "|cff8cbf78"
        local txt = ("Durability %s%d%%|r"):format(c, math.floor(lowest * 100 + 0.5))
        if lowest < 1 then txt = txt .. " (" .. lowestLabel .. ")" end
        parts[#parts + 1] = txt
    end
    if empty > 0 then
        parts[#parts + 1] = ("|cffe0705c%d empty slot(s)|r"):format(empty)
    end
    SetText(M.summary, table.concat(parts, "    "))
    SetColor(M.summary, GOLD)

    if M.summary2 then
        if #missing > 0 then
            SetText(M.summary2, "Missing enchants: " .. table.concat(missing, ", ") ..
                "  (right-click the slot to see which one)")
            SetColor(M.summary2, RED)
        else
            SetText(M.summary2, "Every slot the guide wants enchanted is enchanted.")
            SetColor(M.summary2, GREEN)
        end
    end
end

--- Paint every option row of a slot from the guide's owned-item answer.
local function PaintSlotOptions(rec)
    for i = 1, #(rec.options or {}) do
        local opt = rec.options[i]
        local live = opt.live
        if live then
            local hasID = type(opt.id) == "number"
            local state = hasID and OwnedState(opt.id) or nil
            PaintMark(live, state, hasID)
        end
    end
end

-------------------------------------------------------------------------------
-- Gear research (GearData.lua): the grade colours and the tooltip lines
-------------------------------------------------------------------------------
GRADE_COLORS = {
    -- item quality colours, as on the guide's Gear page
    S = { 1, 0.5, 0 }, A = { 0.64, 0.21, 0.93 }, B = { 0.42, 0.61, 0.80 },
    C = { 0.55, 0.75, 0.47 }, X = { 0.5, 0.5, 0.5 },
}
local GRADE_WORDS = {
    S = "S: best in slot in most guides and sims",
    A = "A: best in slot in one guide, or within about 3 DPS",
    B = "B: solid alternative",
    C = "C: budget or situational",
    X = "Not usable by Kaladin",
}

function ResearchLines(opt)
    local lines = { { " ", 1, 1, 1 } }
    local c = GRADE_COLORS[opt.grade or ""]
    if c then lines[#lines + 1] = { GRADE_WORDS[opt.grade], c[1], c[2], c[3] } end
    if opt.dps then lines[#lines + 1] = { ("%+.1f DPS against the sim's pick"):format(opt.dps), 0.7, 0.7, 0.7 } end
    if opt.src then lines[#lines + 1] = { "From: " .. opt.src, 0.75, 0.85, 1 } end
    if opt.speed then
        lines[#lines + 1] = { ("Speed %.2f, %.1f weapon DPS"):format(opt.speed, opt.weaponDps or 0), 0.7, 0.7, 0.7 }
    end
    if opt.cost then
        lines[#lines + 1] = { ("Auction house: about %dg (EU, 17 Dec)"):format(opt.cost), 1, 0.82, 0.2 }
    end
    if opt.budget then
        local how = type(opt.budget) == "string" and (": " .. opt.budget) or ""
        lines[#lines + 1] = { "Budget pick for this slot" .. how, 0.35, 0.85, 0.45 }
    end
    if opt.req == "lvl60" then
        lines[#lines + 1] = { "Needs level 60", 1, 0.5, 0.4 }
    elseif opt.req then
        lines[#lines + 1] = { "Needs: " .. opt.req, 1, 0.5, 0.4 }
    end
    if opt.note then lines[#lines + 1] = { opt.note, 0.7, 0.7, 0.7 } end
    if (opt.sources or 0) > 0 then
        lines[#lines + 1] = { ("Listed by %d of 10 sources"):format(opt.sources), 0.5, 0.5, 0.5 }
    end
    if opt.check then lines[#lines + 1] = { "Sources disagree on this one: check in game", 1, 0.82, 0.2 } end
    return lines
end

M.ResearchLines = ResearchLines     -- the guide's gear page shows the same lines

-------------------------------------------------------------------------------
-- Building one slot row
-------------------------------------------------------------------------------
local function BuildSlotRow(def, x, y)
    local rec = {
        key = def.key,
        label = def.label,
        inv = def.inv,
        left = def.left and true or false,
        options = {},
        expanded = M.expanded[def.key] and true or false,
        detailH = 0,
    }

    local invSlot, slotTexture, checkRelic, err = SlotInfo(def.inv)
    rec.invSlot = invSlot
    rec.slotTexture = slotTexture
    rec.checkRelic = checkRelic
    rec.slotError = err
    rec.emptyText = "empty"

    -- The relic row is the libram slot; the client reaches it through the
    -- ranged slot's checkRelic flag.
    if def.key == "Relic" then
        local hasRelic = Call0("UnitHasRelicSlot", "player")
        rec.label = (hasRelic == true) and "Relic (libram)" or "Ranged"
    end

    local row = NewFrame("Button", nil, M.page)
    if not row then return nil end
    rec.frame = row
    Call(row, "SetSize", COL_W, ROW_H)
    Call(row, "EnableMouse", true)
    Call(row, "RegisterForClicks", "RightButtonUp")
    Place(row, x, y, COL_W, ROW_H)

    -- the worn item's icon
    local iconBtn = NewFrame("Button", nil, row)
    if iconBtn then
        Call(iconBtn, "SetSize", SLOT_ICON, SLOT_ICON)
        Call(iconBtn, "SetPoint", "TOPLEFT", row, "TOPLEFT", 2, -2)
        Call(iconBtn, "EnableMouse", true)
        local ok, tex = pcall(iconBtn.CreateTexture, iconBtn, nil, "ARTWORK")
        if ok and type(tex) == "table" then
            rec.icon = tex
            Call(tex, "SetAllPoints", iconBtn)
        end
        -- item level, written on the icon like the popular item-level addons
        local lvl = NewFont(iconBtn, "NumberFontNormalSmall")
        if lvl then
            Call(lvl, "SetFont", "Fonts\\ARIALN.TTF", 10, "OUTLINE")
            Call(lvl, "SetPoint", "BOTTOMRIGHT", iconBtn, "BOTTOMRIGHT", 2, -1)
            SetText(lvl, "")
            rec.ilvl = lvl
        end
        -- a thin bar under the icon when the item is damaged
        local okBar, bar = pcall(iconBtn.CreateTexture, iconBtn, nil, "OVERLAY")
        if okBar and type(bar) == "table" then
            Call(bar, "SetPoint", "TOPLEFT", iconBtn, "BOTTOMLEFT", 0, -1)
            Call(bar, "SetSize", SLOT_ICON, 2)
            Call(bar, "SetColorTexture", 0.55, 0.75, 0.47, 1)
            SetShown(bar, false)
            rec.durBar = bar
        end
        Call(iconBtn, "SetScript", "OnEnter", function(self)
            local id = rec.wornID
            if id and ShowItemTooltip(self, id) then
                Call(self, "SetScript", "OnUpdate", function() CompareTick() end)
            end
        end)
        Call(iconBtn, "SetScript", "OnLeave", function(self)
            Call(self, "SetScript", "OnUpdate", nil)
            HideTooltip()
        end)
        Call(iconBtn, "SetScript", "OnClick", function(_, button)
            if button == "RightButton" then M:ToggleSlot(rec.key) end
        end)
        Call(iconBtn, "RegisterForClicks", "RightButtonUp")
    end

    local label = NewFont(row, "ShockblessedFontSmall")
    if label then
        Call(label, "SetPoint", "TOPLEFT", row, "TOPLEFT", SLOT_ICON + 8, -5)
        WrapFont(label, 76)
        SetText(label, rec.label)
        SetColor(label, GREY)
    end
    rec.labelFS = label

    -- does the guide want an enchant on this slot?
    do
        local DATA = ns.GuideData
        local first = def.data and def.data[1]
        for _, g in ipairs((type(DATA) == "table" and DATA.gear) or {}) do
            if type(g) == "table" and g.slot == first and type(g.enchant) == "string" then
                if not string.find(g.enchant, "^None") then
                    rec.wantsEnchant = true
                    rec.enchantText = g.enchant
                end
            end
        end
    end

    local name = NewFont(row, "ShockblessedFontBody")
    if name then
        Call(name, "SetPoint", "TOPLEFT", row, "TOPLEFT", SLOT_ICON + 88, -4)
        Call(name, "SetWidth", COL_W - SLOT_ICON - 88 - 16)
        Call(name, "SetHeight", 14)
        Call(name, "SetWordWrap", false)
        Call(name, "SetJustifyH", "LEFT")
        SetText(name, "")
    end
    rec.name = name

    local chevron = NewFont(row, "ShockblessedFontBody")
    if chevron then
        Call(chevron, "SetPoint", "TOPRIGHT", row, "TOPRIGHT", -4, -4)
        SetText(chevron, rec.expanded and "-" or "+")
        SetColor(chevron, GOLD)
    end
    rec.chevron = chevron

    Call(row, "SetScript", "OnClick", function(_, button)
        if button == "RightButton" then M:ToggleSlot(rec.key) end
    end)

    -- the expansion: the guide's own option list, the BiS first
    local detail = NewFrame("Frame", nil, M.page)
    rec.detail = detail
    local dy = 0
    if detail then
        Call(detail, "SetSize", COL_W, 10)
        Call(detail, "EnableMouse", false)

        local DATA = ns.GuideData
        local gear = type(DATA) == "table" and DATA.gear or nil
        local first = true
        for _, dataName in ipairs(def.data or {}) do
            local entry = nil
            if type(gear) == "table" then
                for _, g in ipairs(gear) do
                    if type(g) == "table" and g.slot == dataName then entry = g; break end
                end
            end
            if entry then
                for i = 1, #(entry.options or {}) do
                    local o = entry.options[i]
                    local opt = {
                        name = type(o.name) == "string" and o.name or ("option " .. tostring(i)),
                        id = type(o.id) == "number" and o.id or nil,
                        note = type(o.note) == "string" and o.note or nil,
                        grade = o.grade, src = o.src, req = o.req, dps = o.dps, check = o.check,
                        sources = type(o.by) == "table" and #o.by or 0,
                        dataSlot = dataName,
                        bis = first,
                    }
                    first = false
                    rec.options[#rec.options + 1] = opt

                    local optRow = NewFrame("Button", nil, detail)
                    if optRow then
                        Call(optRow, "SetSize", COL_W - 8, ROW_H)
                        Call(optRow, "EnableMouse", true)
                        Call(optRow, "RegisterForClicks", "LeftButtonUp")
                        Call(optRow, "SetPoint", "TOPLEFT", detail, "TOPLEFT", 8, dy)

                        local mark, dot = BuildMark(optRow, 2, -4)
                        local live = { mark = mark, dot = dot }
                        opt.row = optRow
                        local icon = MakeIcon(optRow, { kind = "item", id = opt.id })
                        if icon then
                            Call(icon, "SetPoint", "TOPLEFT", optRow, "TOPLEFT", 22, -4)
                        end

                        -- The grade letter, then the name on one line, never
                        -- wrapped: a long name is cut with "..." and the tooltip
                        -- has it in full.
                        local gradeColor = GRADE_COLORS[opt.grade or ""] or WHITE
                        local gradeF = NewFont(optRow, "ShockblessedFontBody")
                        if gradeF then
                            Call(gradeF, "SetPoint", "TOPLEFT", optRow, "TOPLEFT", 42, -4)
                            SetText(gradeF, opt.grade == "X" and "-" or (opt.grade or ""))
                            SetColor(gradeF, gradeColor)
                        end
                        local optName = NewFont(optRow, "ShockblessedFontBody")
                        if optName then
                            Call(optName, "SetPoint", "TOPLEFT", optRow, "TOPLEFT", 56, -4)
                            Call(optName, "SetWidth", COL_W - 8 - 56 - 46)
                            Call(optName, "SetHeight", 14)
                            Call(optName, "SetWordWrap", false)
                            Call(optName, "SetJustifyH", "LEFT")
                            SetText(optName, opt.name)
                            SetColor(optName, opt.grade == "X" and DIM or WHITE)
                        end

                        local status = NewFont(optRow, "ShockblessedFontSmall")
                        if status then
                            Call(status, "SetPoint", "TOPRIGHT", optRow, "TOPRIGHT", -2, -5)
                            -- auction price when it has one, else the budget tag
                            if opt.cost then
                                SetText(status, ("~%dg"):format(opt.cost))
                                SetColor(status, GOLD)
                            elseif opt.budget then
                                SetText(status, "budget")
                                SetColor(status, GREEN)
                            else
                                SetText(status, "")
                            end
                        end
                        live.status = status
                        opt.live = live

                        Call(optRow, "SetScript", "OnClick", function(_, button)
                            if button == "LeftButton" then
                                M:EquipIntoSlot(rec.key, opt.id, opt.name)
                            end
                        end)
                        Call(optRow, "SetScript", "OnEnter", function(self)
                            if opt.id and ShowItemTooltip(self, opt.id) then
                                Call(self, "SetScript", "OnUpdate", function() CompareTick() end)
                            else
                                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                                GameTooltip:SetText(opt.name, 1, 1, 1)
                            end
                            for _, line in ipairs(ResearchLines(opt)) do
                                GameTooltip:AddLine(line[1], line[2], line[3], line[4], true)
                            end
                            GameTooltip:Show()
                        end)
                        Call(optRow, "SetScript", "OnLeave", function(self)
                            Call(self, "SetScript", "OnUpdate", nil)
                            HideTooltip()
                        end)

                        local h = ROW_H
                        if opt.note then
                            local noteF = NewFont(optRow, "ShockblessedFontSmall")
                            if noteF then
                                local noteW = COL_W - 8 - 42 - TEXT_PAD
                                Call(noteF, "SetPoint", "TOPLEFT", optRow, "TOPLEFT", 42, -ROW_H + 2)
                                WrapFont(noteF, noteW)
                                SetText(noteF, opt.note)
                                SetColor(noteF, GREY)
                                h = ROW_H + RowHeight(noteF, opt.note, noteW, 0) - ROW_PAD
                            end
                        end
                        Call(optRow, "SetSize", COL_W - 8, h)
                        dy = dy - h
                    end
                end

                for _, line in ipairs({
                    { "enchant", entry.enchant },
                    { "cheaper", entry.cheap },
                }) do
                    local text = type(line[2]) == "string" and line[2] or nil
                    if text and text ~= "" and text ~= "None" then
                        local f = NewFont(detail, "ShockblessedFontSmall")
                        if f then
                            local w = COL_W - 8 - 42 - TEXT_PAD
                            Call(f, "SetPoint", "TOPLEFT", detail, "TOPLEFT", 42, dy - 2)
                            WrapFont(f, w)
                            SetText(f, line[1] .. ": " .. text)
                            SetColor(f, { 0.75, 0.85, 1 })
                            dy = dy - RowHeight(f, line[1] .. ": " .. text, w, 16)
                        end
                    end
                end
            end
        end

        rec.detailH = math.max(0, -dy) + 6
        Call(detail, "SetSize", COL_W, rec.detailH)
    end

    PaintSlotRow(rec)
    PaintSlotOptions(rec)
    return rec
end

-------------------------------------------------------------------------------
-- Layout
-------------------------------------------------------------------------------
local function PageWidth()
    local page = M.page
    if type(page) ~= "table" then return PAGE_W_FALLBACK end
    local getW = Probe(page, "GetWidth")
    if getW then
        local ok, w = pcall(getW, page)
        if ok and type(w) == "number" and w > 200 then return w end
    end
    return PAGE_W_FALLBACK
end

local function ColumnX(left, pageW)
    if left then return MARGIN end
    return pageW - MARGIN - COL_W
end

--- Put every row of one column where it belongs and return the column bottom.
local function LayoutColumn(list, x, yTop)
    local y = yTop
    for i = 1, #list do
        local rec = list[i]
        Place(rec.frame, x, y, COL_W, ROW_H)
        rec.y = y
        local h = ROW_H
        if rec.detail then
            if rec.expanded then
                Place(rec.detail, x, y - ROW_H, COL_W, rec.detailH)
                SetShown(rec.detail, true)
                h = h + rec.detailH
            else
                SetShown(rec.detail, false)
            end
        end
        y = y - h
    end
    return y
end

local function LayoutAll()
    local pageW = PageWidth()
    local left, right = {}, {}
    for i = 1, #M.slots do
        if M.slots[i].left then left[#left + 1] = M.slots[i] else right[#right + 1] = M.slots[i] end
    end
    local yTop = M.zoneTop or -100
    local leftBottom = LayoutColumn(left, ColumnX(true, pageW), yTop)
    local rightBottom = LayoutColumn(right, ColumnX(false, pageW), yTop)
    local modelBottom = yTop - MODEL_H
    local dollBottom = math.min(leftBottom, rightBottom, modelBottom)
    if M.statsHost then
        local statsTop = dollBottom - ZONE_GAP
        Place(M.statsHost, MARGIN, statsTop, pageW - 2 * MARGIN, 10)
        M.statsTop = statsTop
    end
    return dollBottom
end

-------------------------------------------------------------------------------
-- The stat block
-------------------------------------------------------------------------------
local function BuildStats(host, pageW)
    local colW = math.max(300, math.floor((pageW - 2 * MARGIN - STAT_GAP) / 2))
    local colX = { [1] = 0, [2] = colW + STAT_GAP }
    local bottoms = { [1] = 0, [2] = 0 }

    for g = 1, #STAT_GROUPS do
        local group = STAT_GROUPS[g]
        local x0 = colX[group.column] or 0
        local y = bottoms[group.column] or 0

        local head = NewFont(host, "ShockblessedFontBody")
        if head then
            Call(head, "SetPoint", "TOPLEFT", host, "TOPLEFT", x0, y)
            WrapFont(head, colW)
            SetText(head, group.title)
            SetColor(head, GOLD)
            y = y - 20
        end

        for r = 1, #group.rows do
            local row = group.rows[r]
            local label = NewFont(host, "ShockblessedFontBody")
            if label then
                Call(label, "SetPoint", "TOPLEFT", host, "TOPLEFT", x0, y - 3)
                WrapFont(label, STAT_LABEL_W)
                SetText(label, row.label)
                SetColor(label, WHITE)
            end
            local value = NewFont(host, "ShockblessedFontBody")
            if value then
                Call(value, "SetPoint", "TOPLEFT", host, "TOPLEFT", x0 + STAT_LABEL_W, y - 3)
                WrapFont(value, STAT_VALUE_W)
                Call(value, "SetJustifyH", "RIGHT")
                SetText(value, "")
            end
            local status = NewFont(host, "ShockblessedFontSmall")
            if status then
                Call(status, "SetPoint", "TOPLEFT", host, "TOPLEFT",
                    x0 + STAT_LABEL_W + STAT_VALUE_W, y - 4)
                WrapFont(status, STAT_STATUS_W)
                Call(status, "SetJustifyH", "RIGHT")
                SetText(status, "")
            end
            local note = NewFont(host, "ShockblessedFontSmall")
            local noteH = 0
            if note then
                Call(note, "SetPoint", "TOPLEFT", host, "TOPLEFT", x0, y - 22)
                WrapFont(note, colW)
                SetText(note, "")
                SetColor(note, GREY)
            end

            local entry = { key = row.key, fn = row.fn, value = value, status = status, note = note }
            M.rows[row.key] = entry
            PaintStatRow(entry)

            local h = 24
            if note then
                local getText = Probe(note, "GetText")
                local text = nil
                if getText then
                    local ok, v = pcall(getText, note)
                    if ok and type(v) == "string" then text = v end
                end
                h = h + RowHeight(note, text or "", colW, 0) - ROW_PAD
            end
            y = y - h
        end
        bottoms[group.column] = y - 12
    end

    local bottom = math.min(bottoms[1] or 0, bottoms[2] or 0)
    return bottom
end

-------------------------------------------------------------------------------
-- Public: toggling, refreshing, equipping
-------------------------------------------------------------------------------
function M:ToggleSlot(key)
    for i = 1, #M.slots do
        local rec = M.slots[i]
        if rec.key == key then
            rec.expanded = not rec.expanded
            M.expanded[key] = rec.expanded and true or nil
            LayoutAll()
            return rec.expanded
        end
    end
    return false
end

--- Repaint everything that depends on the client, in place.  The page is never
--- rebuilt, so the scroll position and the expanded rows survive.
function M:Refresh()
    if not self.built or type(self.page) ~= "table" then return 0 end
    local G = Guide()
    if G and type(G.InvalidateItemCache) == "function" then
        pcall(G.InvalidateItemCache, G)
    end
    local n = 0
    for i = 1, #self.slots do
        PaintSlotRow(self.slots[i])
        PaintSlotOptions(self.slots[i])
        n = n + 1
    end
    for _key, entry in pairs(self.rows) do
        PaintStatRow(entry)
        n = n + 1
    end
    if self.header then self:PaintHeader() end
    PaintSummary()
    self.stats.refreshes = (self.stats.refreshes or 0) + 1
    return n
end

function M:ClearStatus()
    if self.status then
        SetText(self.status, "")
        SetColor(self.status, GREY)
    end
    self.stats.last = nil
end

--- Left-click an entry in an expanded row: equip it into THAT slot.
-- Returns (ok, reason).  Refuses in combat with a message rather than failing
-- silently, and never raises when the item is already equipped.
function M:EquipIntoSlot(slotKey, itemID, itemLabel)
    local rec = nil
    for i = 1, #self.slots do
        if self.slots[i].key == slotKey then rec = self.slots[i]; break end
    end
    if not rec then return false, "unknown slot" end

    local label = itemLabel or (type(itemID) == "number" and (ItemName(itemID) or ("item " .. tostring(itemID)))) or "that item"

    if type(itemID) ~= "number" then
        self.stats.refusedOther = (self.stats.refusedOther or 0) + 1
        Say(label .. " has no published item id, so there is nothing to equip", GREY)
        return false, "no id"
    end

    if InCombat() then
        self.stats.refusedCombat = (self.stats.refusedCombat or 0) + 1
        Say("cannot equip " .. label .. " in combat -- try again when the fight ends", RED)
        return false, "combat"
    end

    if type(rec.invSlot) ~= "number" then
        self.stats.refusedOther = (self.stats.refusedOther or 0) + 1
        Say("this client did not give the " .. rec.label .. " slot an inventory id (" ..
            tostring(rec.slotError or "unknown") .. "), so nothing was equipped", RED)
        return false, "no slot id"
    end

    local worn = WornItemID(rec.invSlot)
    if worn == itemID then
        Say(label .. " is already equipped in " .. rec.label, GOLD)
        return false, "already equipped"
    end

    local bag, bagSlot = FindInBags(itemID)
    if not bag then
        self.stats.refusedOther = (self.stats.refusedOther or 0) + 1
        Say(label .. " is not in your bags, so it cannot be equipped", GREY)
        return false, "not in bags"
    end

    local pickupInventory = GlobalFn("PickupInventoryItem")
    if not pickupInventory then
        self.stats.refusedOther = (self.stats.refusedOther or 0) + 1
        Say("this client does not expose PickupInventoryItem, so the tab cannot equip for you", RED)
        return false, "no pickup api"
    end

    -- Take the item out of the bag, drop it into the slot, and put whatever was
    -- worn there back into the bag slot we just emptied.
    local C = _G.C_Container
    local pickupContainer = type(C) == "table" and Probe(C, "PickupContainerItem") or nil
    local pickup = pickupContainer or GlobalFn("PickupItem")
    if not pickup then
        self.stats.refusedOther = (self.stats.refusedOther or 0) + 1
        Say("this client does not expose a bag pickup call, so nothing was equipped", RED)
        return false, "no pickup api"
    end

    local okPick = pcall(pickup, bag, bagSlot)
    if not okPick then
        pcall(Call0, "ClearCursor")
        self.stats.refusedOther = (self.stats.refusedOther or 0) + 1
        Say("the client refused to pick " .. label .. " up from your bags", RED)
        return false, "pickup refused"
    end

    local okDrop = pcall(pickupInventory, rec.invSlot)
    if not okDrop then
        pcall(Call0, "ClearCursor")
        self.stats.refusedOther = (self.stats.refusedOther or 0) + 1
        Say("the client refused to put " .. label .. " into " .. rec.label, RED)
        return false, "drop refused"
    end

    local cursorHas = Call0("CursorHasItem")
    if cursorHas == true then
        local okBack = pcall(pickup, bag, bagSlot)
        if not okBack then pcall(Call0, "ClearCursor") end
    end

    local now = WornItemID(rec.invSlot)
    if now ~= itemID then
        local stillOnCursor = Call0("CursorHasItem")
        if stillOnCursor == true then pcall(Call0, "ClearCursor") end
        self.stats.refusedOther = (self.stats.refusedOther or 0) + 1
        Say("the client would not put " .. label .. " into " .. rec.label .. " (nothing was changed)", RED)
        return false, "not equipped"
    end

    self.stats.equips = (self.stats.equips or 0) + 1
    local G = Guide()
    if G and type(G.InvalidateItemCache) == "function" then pcall(G.InvalidateItemCache, G) end
    if G and type(G.RefreshItemStates) == "function" then pcall(G.RefreshItemStates, G) end
    self:Refresh()
    Say("equipped " .. label .. " into " .. rec.label, GREEN)
    return true, "equipped"
end

-------------------------------------------------------------------------------
-- The header
-------------------------------------------------------------------------------
function M:PaintHeader()
    if not self.header then return end
    local name = Call0("UnitName", "player")
    local level = Call0("UnitLevel", "player")
    local race = Call0("UnitRace", "player")
    local class = Call0("UnitClass", "player")
    local ilvl = Call0("GetAverageItemLevel")

    local parts = {}
    local n = Plain(name)
    if type(n) == "string" and n ~= "" then parts[#parts + 1] = n end
    local l = Plain(level)
    if type(l) == "number" then
        local line = "level " .. tostring(l)
        local r = Plain(race)
        local c = Plain(class)
        if type(r) == "string" and r ~= "" then line = line .. " " .. r end
        if type(c) == "string" and c ~= "" then line = line .. " " .. c end
        parts[#parts + 1] = line
    end
    local i = Plain(ilvl)
    if type(i) == "number" then
        parts[#parts + 1] = "item level " .. fmtOne(i)
    else
        parts[#parts + 1] = "item level not reported by this client"
    end
    SetText(self.header, table.concat(parts, "  -  "))
    SetColor(self.header, GOLD)
end

-------------------------------------------------------------------------------
-- Build
-------------------------------------------------------------------------------
local function ResetState()
    M.slots = {}
    M.rows = {}
    M.live = {}
    M.pendingIcons = {}
    M.status = nil
    M.header = nil
    M.statsHost = nil
    M.model = nil
    M.modelKind = "none"
    M.zoneTop = nil
    M.summary = nil
    M.summary2 = nil
end

--- The entry point the guide's Character tab calls: Build(page).
-- Also answers a method call (CharacterTab:Build(page)).  Returns the bottom
-- of the page as a negative y, which is what the guide's builders return, so
-- the guide can size its content frame from it.  Never raises.
function M.Build(a, b)
    local page = (a == M) and b or a
    if type(page) ~= "table" then
        return -40
    end
    if M.page == page and M.built then
        M:Refresh()
        return M.lastY
    end

    ResetState()
    M.page = page
    local pageW = PageWidth()

    local y = -10

    -- header: who this is
    local header = NewFont(page, "ShockblessedFontTitle")
    if header then
        Call(header, "SetPoint", "TOPLEFT", page, "TOPLEFT", MARGIN, y)
        WrapFont(header, pageW - MARGIN - 120)
        SetText(header, "")
        M.header = header
    end
    local refresh = NewButton(page, "Refresh", 100, 22)
    if refresh then
        Call(refresh, "SetPoint", "TOPRIGHT", page, "TOPRIGHT", -MARGIN, y + 2)
        Call(refresh, "SetScript", "OnClick", function() M:Refresh() end)
    end
    y = y - HEAD_H
    M:PaintHeader()

    -- the status line: what the last click did, and why it refused
    local status = NewFont(page, "ShockblessedFontSmall")
    if status then
        Call(status, "SetPoint", "TOPLEFT", page, "TOPLEFT", MARGIN, y)
        WrapFont(status, pageW - 2 * MARGIN)
        SetText(status, "Right-click a slot to see its BiS and the alternatives. " ..
            "Left-click an item in an expanded row to equip it into that slot.")
        SetColor(status, GREY)
        M.status = status
    end
    y = y - STATUS_H

    local summary = NewFont(page, "ShockblessedFontBody")
    if summary then
        Call(summary, "SetPoint", "TOPLEFT", page, "TOPLEFT", MARGIN, y - 2)
        WrapFont(summary, pageW - 2 * MARGIN)
        M.summary = summary
    end
    local summary2 = NewFont(page, "ShockblessedFontSmall")
    if summary2 then
        Call(summary2, "SetPoint", "TOPLEFT", page, "TOPLEFT", MARGIN, y - 20)
        WrapFont(summary2, pageW - 2 * MARGIN)
        M.summary2 = summary2
    end
    y = y - 38
    M.zoneTop = y - 4

    -- the model, in the middle
    local modelX = MARGIN + COL_W + COL_GAP
    local zoneW = pageW - 2 * (MARGIN + COL_W + COL_GAP)
    local CM = ns.CharacterModel
    if CM and type(CM.Create) == "function" then
        local ok, frame, kind = pcall(CM.Create, page, MODEL_W, MODEL_H)
        if ok then
            M.model, M.modelKind = frame, kind
        end
    end
    if M.model then
        local mx = modelX + math.max(0, math.floor((zoneW - MODEL_W) / 2))
        Call(M.model, "SetPoint", "TOPLEFT", page, "TOPLEFT", mx, M.zoneTop)
        SetShown(M.model, true)
        -- a dark panel behind the doll, like the character frame's backdrop
        local okBg, bg = pcall(page.CreateTexture, page, nil, "BACKGROUND")
        if okBg and type(bg) == "table" then
            Call(bg, "SetPoint", "TOPLEFT", M.model, "TOPLEFT", 0, 0)
            Call(bg, "SetPoint", "BOTTOMRIGHT", M.model, "BOTTOMRIGHT", 0, 0)
            Call(bg, "SetColorTexture", 0, 0, 0, 0.35)
        end
    else
        local f = NewFont(page, "ShockblessedFontBody")
        if f then
            Call(f, "SetPoint", "TOPLEFT", page, "TOPLEFT", modelX, M.zoneTop - 8)
            WrapFont(f, math.max(120, zoneW))
            SetText(f, "The character model is not available on this client " ..
                "(no PlayerModel, and no ModelSceneUtil.SetUpCharacterSheetScene). " ..
                "The slots and the stats still work.")
            SetColor(f, GREY)
        end
    end

    -- the two slot columns
    for i = 1, #SLOT_DEFS do
        local def = SLOT_DEFS[i]
        local rec = BuildSlotRow(def, ColumnX(def.left and true or false, pageW), M.zoneTop)
        if rec then M.slots[#M.slots + 1] = rec end
    end

    PaintSummary()

    -- the stat block, under the doll
    local host = NewFrame("Frame", nil, page)
    if host then
        M.statsHost = host
        Call(host, "SetSize", pageW - 2 * MARGIN, 10)
        Call(host, "EnableMouse", false)
    end
    local statsBottom = 0
    if host then
        statsBottom = BuildStats(host, pageW)
        Call(host, "SetSize", pageW - 2 * MARGIN, math.max(10, -statsBottom))
    end

    local dollBottom = LayoutAll()
    local bottom = dollBottom - ZONE_GAP
    if host then bottom = M.statsTop + statsBottom end

    M.built = true
    M.buildCount = (M.buildCount or 0) + 1
    M.lastY = bottom - 16
    Call(page, "SetSize", pageW, -M.lastY)
    return M.lastY
end

--- Drop the page: its frames are gone.
function M:Release()
    local CM = ns.CharacterModel
    if CM and type(CM.Release) == "function" then pcall(CM.Release, CM) end
    ResetState()
    self.page = nil
    self.built = false
end

-------------------------------------------------------------------------------
-- Module
-------------------------------------------------------------------------------
M.events = {
    BAG_UPDATE = function() M:Refresh() end,
    BAG_UPDATE_DELAYED = function() M:Refresh() end,
    UNIT_INVENTORY_CHANGED = function() M:Refresh() end,
    PLAYER_EQUIPMENT_CHANGED = function() M:Refresh() end,
    PLAYER_AVG_ITEM_LEVEL_UPDATE = function() M:Refresh() end,
    COMBAT_RATING_UPDATE = function() M:Refresh() end,
    UNIT_STATS_CHANGED = function() M:Refresh() end,
    PLAYER_TARGET_CHANGED = function() M:Refresh() end,
    PLAYER_REGEN_DISABLED = function() M:Refresh() end,
    PLAYER_REGEN_ENABLED = function() M:Refresh() end,
    ITEM_DATA_LOAD_RESULT = function(_, itemID) return ItemDataArrived(itemID) end,
    GET_ITEM_INFO_RECEIVED = function(_, itemID) return ItemDataArrived(itemID) end,
}

M.dump = function()
    local expanded = 0
    for _k in pairs(M.expanded or {}) do expanded = expanded + 1 end
    local relic = nil
    for i = 1, #M.slots do
        if M.slots[i].key == "Relic" then relic = M.slots[i].invSlot end
    end
    return {
        "character tab: " .. ((M.built and "built") or "not built") ..
            "  slots=" .. tostring(#M.slots) ..
            "  relicSlot=" .. tostring(relic) ..
            "  expanded=" .. tostring(expanded),
        "character tab: model=" .. tostring(M.modelKind) ..
            "  statsSecret=" .. tostring(StatsSecret()),
        "character tab: equips=" .. tostring(M.stats.equips or 0) ..
            "  refusedInCombat=" .. tostring(M.stats.refusedCombat or 0) ..
            "  refusedOther=" .. tostring(M.stats.refusedOther or 0) ..
            "  refreshes=" .. tostring(M.stats.refreshes or 0),
        "character tab: last=" .. tostring(M.stats.last or "-"),
    }
end

-- Core.lua owns the module registry.  When it did not load there is nothing to
-- register with, and the tab still answers Build(page) for the guide.
if type(ns.RegisterModule) == "function" then
    ns:RegisterModule("CharacterTab", M)
end
