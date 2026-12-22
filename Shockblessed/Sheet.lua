-------------------------------------------------------------------------------
-- Shockblessed -- Sheet.lua
--
-- The Gear page: the character sheet, laid out like the game's own
-- character window: Head, Neck, Shoulders, Back, Chest, Shirt, Tabard, Wrists
-- down the left; Hands, Waist, Legs, Feet, the rings and the trinkets down
-- the right; main hand, off hand and relic under the model.
--
-- Every slot says how good the worn item is (GearData grades):
--   gold   "BiS"       the slot's best piece, or any S item
--   green  "Near BiS"  an A item: best in one guide, or within about 3 DPS
--   bronze "Solid"     a B item
--   amber  "Upgrade"   a C item, or one the lists do not know
--   red    "Empty"
-- and names the next piece to chase. Click a slot for all its options, with
-- Equip (when it is in your bags) and Plan (opens it in Activities).
--
-- The stat tables the old sheet carried live in the stats column now
-- (StatDash.lua). The old sheet (CharacterTab.lua) is no longer shown.
-------------------------------------------------------------------------------
local _, ns = ...

local S = {}
ns.Sheet = S

local T = ns.Theme
local C = T.C
local GAP = 10
local ROW_H, ICON = 54, 44

local DOLL = {
    left = {
        { key = "Head",      label = "Head",      inv = 1,  name = "HeadSlot",     data = { "Head" } },
        { key = "Neck",      label = "Neck",      inv = 2,  name = "NeckSlot",     data = { "Neck" } },
        { key = "Shoulders", label = "Shoulders", inv = 3,  name = "ShoulderSlot", data = { "Shoulders" } },
        { key = "Back",      label = "Back",      inv = 15, name = "BackSlot",     data = { "Back" } },
        { key = "Chest",     label = "Chest",     inv = 5,  name = "ChestSlot",    data = { "Chest" } },
        { key = "Shirt",     label = "Shirt",     inv = 4,  name = "ShirtSlot",    cosmetic = true },
        { key = "Tabard",    label = "Tabard",    inv = 19, name = "TabardSlot",   cosmetic = true },
        { key = "Wrists",    label = "Wrists",    inv = 9,  name = "WristSlot",    data = { "Wrists" } },
    },
    right = {
        { key = "Hands",    label = "Hands",     inv = 10, name = "HandsSlot",    data = { "Hands" } },
        { key = "Waist",    label = "Waist",     inv = 6,  name = "WaistSlot",    data = { "Waist" } },
        { key = "Legs",     label = "Legs",      inv = 7,  name = "LegsSlot",     data = { "Legs" } },
        { key = "Feet",     label = "Feet",      inv = 8,  name = "FeetSlot",     data = { "Feet" } },
        { key = "Finger1",  label = "Ring 1",    inv = 11, name = "Finger0Slot",  data = { "Rings" }, pair = "Rings" },
        { key = "Finger2",  label = "Ring 2",    inv = 12, name = "Finger1Slot",  data = { "Rings" }, pair = "Rings" },
        { key = "Trinket1", label = "Trinket 1", inv = 13, name = "Trinket0Slot", data = { "Trinkets" }, pair = "Trinkets" },
        { key = "Trinket2", label = "Trinket 2", inv = 14, name = "Trinket1Slot", data = { "Trinkets" }, pair = "Trinkets" },
    },
    bottom = {
        { key = "MainHand", label = "Main hand", inv = 16, name = "MainHandSlot",      data = { "Main hand (2H)", "Main hand (1H + shield)" }, weapon = true },
        { key = "OffHand",  label = "Off hand",  inv = 17, name = "SecondaryHandSlot", data = { "Off hand (shield)" }, offhand = true },
        { key = "Relic",    label = "Relic",     inv = 18, name = "RangedSlot",        data = { "Relic (libram)" } },
    },
}
S.DOLL = DOLL

local STATE = {
    bis      = { label = "BiS",      color = C.goldL,  tint = 0.20, solid = true, words = "Best in slot: nothing to do here" },
    near     = { label = "Near BiS", color = C.good,   tint = 0.13, words = "Near best in slot: good enough until raids" },
    solid    = { label = "Solid",    color = C.bronze, words = "A solid piece; a better one exists" },
    weak     = { label = "Upgrade",  color = C.warn,   words = "Budget or filler: worth replacing" },
    unlisted = { label = "Upgrade",  color = C.warn,   words = "Not on any Shockadin list: worth replacing" },
    empty    = { label = "Empty",    color = C.bad,    words = "Nothing equipped" },
    na       = { label = nil,        color = C.text3,  words = "Not used with a two-hander" },
    cosmetic = { label = nil,        color = C.text3,  words = "Cosmetic slot" },
}
local RANK = { S = 1, A = 2, B = 3, C = 4, X = 6 }
local function Better(a, b) return (RANK[a or ""] or 5) < (RANK[b or ""] or 5) end

-------------------------------------------------------------------------------
-- Reading
-------------------------------------------------------------------------------
local function Call(fn, ...)
    local f = type(fn) == "string" and _G[fn] or fn
    if type(f) ~= "function" then return nil end
    local ok, a, b, c, d = pcall(f, ...)
    if not ok then return nil end
    return ns.Plain(a), ns.Plain(b), ns.Plain(c), ns.Plain(d)
end

local function Link(inv)
    local l = Call("GetInventoryItemLink", "player", inv)
    return type(l) == "string" and l ~= "" and l or nil
end

local function ItemName(id, link)
    local n = link and link:match("%[(.-)%]")
    if n and n ~= "" then return n end
    local f = (C_Item and C_Item.GetItemNameByID) or GetItemInfo
    n = id and Call(f, id)
    return type(n) == "string" and n or (id and ("item " .. id)) or "?"
end

local function ItemIcon(id)
    local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if id and fn then
        local ok, _, _, _, _, icon = pcall(fn, id)
        if ok and icon then return icon end
    end
    return 134400
end

local function EquipLoc(id)
    local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if id and fn then
        local ok, _, _, _, loc = pcall(fn, id)
        if ok and type(loc) == "string" then return loc end
    end
    return nil
end

local function BagCount(id)
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    local n = id and Call(f, id)
    return tonumber(n) or 0
end

local function WornAnywhere(id)
    if not id then return false end
    for slot = 1, 19 do
        if Call("GetInventoryItemID", "player", slot) == id then return true end
    end
    return false
end

local function Lists(def)
    local G = ns.GearData or {}
    local pre, raid, enchant = {}, {}, nil
    for _, name in ipairs(def.data or {}) do
        for _, g in ipairs(G.gear or {}) do
            if g.slot == name then
                for _, o in ipairs(g.options or {}) do pre[#pre + 1] = o end
                enchant = enchant or g.enchant
            end
        end
        for _, g in ipairs(G.raid or {}) do
            if g.slot == name then
                for _, o in ipairs(g.options or {}) do raid[#raid + 1] = o end
            end
        end
    end
    return pre, raid, enchant
end

local function Find(list, id, name)
    for _, o in ipairs(list) do
        if o.id and o.id == id then return o end
    end
    -- same name under another id (the list's id can be a guess)
    for _, o in ipairs(list) do
        if name and o.name == name then return o end
    end
    return nil
end

local function Read(def)
    local r = { def = def, inv = def.inv }
    r.emptyTexture = select(2, Call("GetInventorySlotInfo", def.name))
    r.id = Call("GetInventoryItemID", "player", def.inv)
    if type(r.id) ~= "number" then r.id = nil end
    if r.id then
        r.link = Link(def.inv)
        r.name = ItemName(r.id, r.link)
        r.texture = Call("GetInventoryItemTexture", "player", def.inv) or ItemIcon(r.id)
        r.quality = Call("GetInventoryItemQuality", "player", def.inv)
        local f = C_Item and C_Item.GetDetailedItemLevelInfo or GetDetailedItemLevelInfo
        local lvl = r.link and Call(f, r.link)
        r.ilvl = type(lvl) == "number" and lvl > 0 and lvl or nil
        local e = r.link and r.link:match("item:%-?%d+:(%-?%d*)")
        r.enchantId = e and (tonumber(e) or 0) or nil
        local cur, max = Call("GetInventoryItemDurability", def.inv)
        if type(cur) == "number" and type(max) == "number" and max > 0 then r.durability = cur / max end
    end
    return r
end

--- Every slot, in doll order, with its state and the next piece to chase.
function S.Compute()
    local out, byKey = {}, {}
    local pairUp = {}       -- pair name -> upgrades already handed out
    for _, col in ipairs({ "left", "right", "bottom" }) do
        for _, def in ipairs(DOLL[col]) do
            local r = Read(def)
            r.col = col
            out[#out + 1] = r
            byKey[def.key] = r
        end
    end
    local twoHander = byKey.MainHand.id and EquipLoc(byKey.MainHand.id) == "INVTYPE_2HWEAPON"
    for _, r in ipairs(out) do
        local def = r.def
        if def.cosmetic then
            r.state = "cosmetic"
        elseif def.offhand and twoHander and not r.id then
            r.state = "na"
        else
            local pre, raid, enchant = Lists(def)
            r.pre, r.raid, r.enchant = pre, raid, enchant
            local top, want = {}, def.pair and 2 or 1
            for _, o in ipairs(pre) do
                if #top < want and o.grade ~= "X" then top[#top + 1] = o end
            end
            if r.id then
                local o = Find(pre, r.id, r.name)
                local ro = Find(raid, r.id, r.name)
                if not o and not ro and def.weapon then
                    o = Find((ns.GearData and ns.GearData.weapons) or {}, r.id, r.name)
                end
                r.opt = o or ro
                r.grade = (o and o.grade) or (ro and ro.grade)
                local isTop = false
                for _, t in ipairs(top) do if t == o then isTop = true end end
                if isTop or r.grade == "S" then r.state = "bis"
                elseif r.grade == "A" then r.state = "near"
                elseif r.grade == "B" then r.state = "solid"
                elseif r.grade then r.state = "weak"
                else r.state = "unlisted" end
                if enchant and not enchant:find("^None") and r.enchantId == 0 then r.noEnchant = true end
            else
                r.state = "empty"
            end
            -- the next piece: the best usable one you do not wear that beats this
            if r.state ~= "bis" then
                local skip = def.pair and (pairUp[def.pair] or 0) or 0
                for _, o in ipairs(pre) do
                    if o.grade ~= "X" and o ~= r.opt and not (o.id and WornAnywhere(o.id)) and (not r.grade or Better(o.grade, r.grade)) then
                        if skip > 0 then skip = skip - 1 else r.next = o break end
                    end
                end
                if def.pair then pairUp[def.pair] = (pairUp[def.pair] or 0) + 1 end
            else
                for _, o in ipairs(raid) do
                    if o.grade == "S" and o.id ~= r.id and o.name ~= r.name and not (o.id and WornAnywhere(o.id)) then
                        r.raidNext = o
                        break
                    end
                end
            end
        end
    end
    return out, byKey
end

function S.Counts(list)
    local n = { bis = 0, near = 0, solid = 0, up = 0, total = 0, noEnchant = 0 }
    local low, lowLabel, sum, cnt
    sum, cnt = 0, 0
    for _, r in ipairs(list) do
        local st = r.state
        if st ~= "cosmetic" and st ~= "na" then
            n.total = n.total + 1
            if st == "bis" then n.bis = n.bis + 1
            elseif st == "near" then n.near = n.near + 1
            elseif st == "solid" then n.solid = n.solid + 1
            else n.up = n.up + 1 end
            if r.noEnchant then n.noEnchant = n.noEnchant + 1 end
            if r.ilvl then sum, cnt = sum + r.ilvl, cnt + 1 end
        end
        if r.durability and (not low or r.durability < low) then low, lowLabel = r.durability, r.def.label end
    end
    n.ilvl = cnt > 0 and (sum / cnt) or nil
    n.durability, n.durabilityLabel = low, lowLabel
    return n
end

-------------------------------------------------------------------------------
-- Drawing
-------------------------------------------------------------------------------
local function Rebuild() if ns.Guide then ns.Guide:Rebuild() end end

local function Pill(parent, text, col, solid)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(15)
    T.Fill(f, col, solid and 0.92 or 0.16, "BACKGROUND")
    if not solid then T.Border(f, col, 0.75) end
    f.text = T.Text(f, "small")
    f.text:SetPoint("CENTER", 0, 0)
    f.text:SetText(text)
    if solid then
        f.text:SetTextColor(0.10, 0.08, 0.04)
        f.text:SetShadowColor(0, 0, 0, 0)
    else
        f.text:SetTextColor(col[1], col[2], col[3])
    end
    f:SetWidth(math.floor((f.text:GetStringWidth() or 30) + 12))
    return f
end

local function QualityColor(q)
    local t = ITEM_QUALITY_COLORS and q and ITEM_QUALITY_COLORS[q]
    if type(t) == "table" and type(t.r) == "number" then return t.r, t.g, t.b end
    return C.text[1], C.text[2], C.text[3]
end

local function GradeTag(o)
    return o.grade and T.Hex(o.grade, o.grade .. " ") or ""
end

local function SlotTip(owner, r)
    local meta = STATE[r.state]
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local shown = false
    if r.id then shown = pcall(GameTooltip.SetInventoryItem, GameTooltip, "player", r.inv) end
    if not shown or not r.id then GameTooltip:SetText(r.def.label, C.heading[1], C.heading[2], C.heading[3]) end
    GameTooltip:AddLine(" ")
    local c = meta.color
    GameTooltip:AddLine(r.def.label .. ": " .. meta.words, c[1], c[2], c[3], true)
    if r.opt and r.opt.note then GameTooltip:AddLine(r.opt.note, 0.7, 0.7, 0.7, true) end
    if r.noEnchant then GameTooltip:AddLine("No enchant. Wanted: " .. tostring(r.enchant), C.warn[1], C.warn[2], C.warn[3], true) end
    local nx = r.next or r.raidNext
    if nx then
        GameTooltip:AddLine((r.raidNext and "Raid upgrade: " or "Next: ") .. nx.name .. (nx.grade and (" (" .. nx.grade .. ")") or ""), 1, 0.82, 0, true)
        if nx.src then GameTooltip:AddLine("From: " .. nx.src, 0.75, 0.85, 1, true) end
    end
    if not r.def.cosmetic then GameTooltip:AddLine("Click for every option in this slot.", C.tealL[1], C.tealL[2], C.tealL[3]) end
    GameTooltip:Show()
end

-- side "L": icon on the left edge, text to its right; "R": mirrored
local function Cell(parent, r, x, y, w, side)
    local def, meta = r.def, STATE[r.state]
    local col = meta.color
    local b = CreateFrame("Button", nil, parent)
    b:SetPoint("TOPLEFT", x, y)
    b:SetSize(w, ROW_H - 6)
    if meta.tint then
        local t = b:CreateTexture(nil, "BACKGROUND")
        t:SetAllPoints()
        t:SetTexture(T.FLAT)
        local ok = CreateColor and pcall(function()
            local a, z = CreateColor(col[1], col[2], col[3], meta.tint), CreateColor(col[1], col[2], col[3], 0)
            t:SetGradient("HORIZONTAL", side == "L" and a or z, side == "L" and z or a)
        end)
        if not ok then t:SetColorTexture(col[1], col[2], col[3], meta.tint * 0.5) end
    end
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(C.goldL[1], C.goldL[2], C.goldL[3], 0.08)
    if S.selected == def.key then T.Border(b, C.teal, 0.9) end

    local icon = T.Icon(b, ICON, r.texture or r.emptyTexture)
    icon:SetPoint(side == "L" and "LEFT" or "RIGHT", side == "L" and 3 or -3, 0)
    icon:SetEdge(col, 1)
    if r.state == "bis" or r.state == "near" then
        T.Border(icon, col, 1, 2, "OVERLAY")
        local glow = b:CreateTexture(nil, "BACKGROUND", nil, 2)
        glow:SetPoint("TOPLEFT", icon, "TOPLEFT", -3, 3)
        glow:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 3, -3)
        glow:SetColorTexture(col[1], col[2], col[3], r.state == "bis" and 0.38 or 0.22)
    end
    if not r.id then
        if icon.tex.SetDesaturated then icon.tex:SetDesaturated(true) end
        icon.tex:SetAlpha(0.45)
    end
    if r.ilvl then
        local lv = T.Text(icon, "meta")
        lv:SetPoint("BOTTOMRIGHT", -2, 2)
        lv:SetText(math.floor(r.ilvl + 0.5))
        local lc = ns.CharacterIlvl and ns.CharacterIlvl.Color and ns.CharacterIlvl.Color(r.ilvl) or C.text
        lv:SetTextColor(lc[1], lc[2], lc[3])
    end

    local tx = ICON + 12
    local left = side == "L"
    local name = T.Text(b, "name")
    name:SetPoint(left and "TOPLEFT" or "TOPRIGHT", left and tx or -tx, -2)
    name:SetPoint(left and "RIGHT" or "LEFT", left and -2 or 2, 0)
    name:SetJustifyH(left and "LEFT" or "RIGHT")
    if r.id then
        name:SetText(r.name)
        name:SetTextColor(QualityColor(r.quality))
    else
        name:SetText(def.label)
        name:SetTextColor(C.text3[1], C.text3[2], C.text3[3])
    end

    local anchor
    if meta.label then
        local pill = Pill(b, meta.label, col, meta.solid)
        pill:SetPoint(left and "TOPLEFT" or "TOPRIGHT", left and tx or -tx, -18)
        anchor = pill
    end
    local note = r.noEnchant and "no enchant" or (not meta.label and (r.state == "na" and "two-hander" or "cosmetic")) or nil
    if note then
        local e = T.Text(b, "small")
        if anchor then
            e:SetPoint(left and "LEFT" or "RIGHT", anchor, left and "RIGHT" or "LEFT", left and 6 or -6, 0)
        else
            e:SetPoint(left and "TOPLEFT" or "TOPRIGHT", left and tx or -tx, -20)
        end
        e:SetText(note)
        local ec = r.noEnchant and C.warn or C.text3
        e:SetTextColor(ec[1], ec[2], ec[3])
    end

    local sub = T.Text(b, "small")
    sub:SetPoint(left and "TOPLEFT" or "TOPRIGHT", left and tx or -tx, -36)
    sub:SetPoint(left and "RIGHT" or "LEFT", left and -2 or 2, 0)
    sub:SetJustifyH(left and "LEFT" or "RIGHT")
    if r.next then
        sub:SetText(T.Hex("text2", "next: ") .. GradeTag(r.next) .. T.Hex("text2", r.next.name))
    elseif r.raidNext then
        sub:SetText(T.Hex("text3", "raid: " .. r.raidNext.name))
    elseif r.state == "bis" then
        sub:SetText(T.Hex("text3", "nothing better before raids"))
    else
        sub:SetText("")
    end

    b:SetScript("OnEnter", function(self) SlotTip(self, r) end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if not def.cosmetic then
        b:SetScript("OnClick", function()
            S.selected = def.key
            Rebuild()
        end)
    end
    return b
end

local function PlaceModel(parent, x, y, w, h)
    local bg = CreateFrame("Frame", nil, parent)
    bg:SetPoint("TOPLEFT", x, y)
    bg:SetSize(w, h)
    T.Fill(bg, { 0, 0, 0 }, 0.35, "BACKGROUND")
    T.Border(bg, C.bronzeD, 0.8)
    local CM = ns.CharacterModel
    local model = S.model
    if model then
        local ok = pcall(function()
            model:SetParent(bg)
            model:ClearAllPoints()
            model:SetPoint("TOPLEFT", 2, -2)
            model:SetPoint("BOTTOMRIGHT", -2, 2)
            model:Show()
        end)
        if not ok then model = nil end
    end
    if not model and CM and CM.Create then
        local ok, fr = pcall(CM.Create, bg, w - 4, h - 4)
        if ok and type(fr) == "table" then
            model = fr
            pcall(function()
                fr:ClearAllPoints()
                fr:SetPoint("TOPLEFT", 2, -2)
                fr:SetPoint("BOTTOMRIGHT", -2, 2)
                fr:Show()
            end)
        end
    end
    S.model = model
    if model and CM and CM.Refresh then pcall(CM.Refresh, CM) end
    if not model then
        local fs = T.Text(bg, "small", "OVERLAY", true)
        fs:SetPoint("CENTER")
        fs:SetWidth(w - 16)
        fs:SetJustifyH("CENTER")
        fs:SetText("The client did not give a character model.")
    end
    return bg
end

local function Header(parent, y, width, list)
    local n = S.Counts(list)
    local card = CreateFrame("Frame", nil, parent)
    card:SetPoint("TOPLEFT", 0, y)
    card:SetSize(width, 112)
    T.Surface(card, C.panel, 0.92, C.bronzeD)

    -- the counters double as the legend
    local x = 12
    local function Counter(count, label, col, solid)
        local p = Pill(card, tostring(count), col, solid)
        p:SetPoint("TOPLEFT", x, -10)
        local t = T.Text(card, "body")
        t:SetPoint("LEFT", p, "RIGHT", 6, 0)
        t:SetText(label)
        t:SetTextColor(col[1], col[2], col[3])
        x = x + p:GetWidth() + 6 + math.floor((t:GetStringWidth() or 40) + 16)
    end
    Counter(n.bis, "BiS", STATE.bis.color, true)
    Counter(n.near, "Near BiS", STATE.near.color)
    Counter(n.solid, "Solid", STATE.solid.color)
    Counter(n.up, "To upgrade", STATE.weak.color)

    local right = T.Text(card, "meta")
    right:SetPoint("TOPRIGHT", -12, -11)
    right:SetJustifyH("RIGHT")
    right:SetText(n.ilvl and ("item level " .. T.Hex("text", ("%.1f"):format(n.ilvl))) or "")

    -- one segment per slot, in the order of the doll
    local segs = {}
    for _, r in ipairs(list) do
        if r.state ~= "cosmetic" and r.state ~= "na" then segs[#segs + 1] = r end
    end
    local sw = (width - 24 - (#segs - 1) * 2) / math.max(1, #segs)
    for i, r in ipairs(segs) do
        local c = STATE[r.state].color
        local t = card:CreateTexture(nil, "ARTWORK")
        t:SetPoint("TOPLEFT", 12 + (i - 1) * (sw + 2), -34)
        t:SetSize(sw, 6)
        t:SetColorTexture(c[1], c[2], c[3], (r.state == "bis" or r.state == "near") and 1 or 0.55)
    end

    local parts = {}
    if n.noEnchant > 0 then
        parts[#parts + 1] = T.Hex("warn", ("%d enchant%s missing"):format(n.noEnchant, n.noEnchant == 1 and "" or "s"))
    else
        parts[#parts + 1] = T.Hex("good", "all enchants on")
    end
    if n.durability then
        local pct = math.floor(n.durability * 100 + 0.5)
        parts[#parts + 1] = T.Hex(pct < 25 and "bad" or (pct < 60 and "warn" or "good"), ("durability %d%%"):format(pct))
            .. (pct < 100 and T.Hex("text3", " (" .. n.durabilityLabel .. ")") or "")
    end
    parts[#parts + 1] = T.Hex("text3", "click a slot for its options")
    local line = T.Text(card, "meta")
    line:SetPoint("TOPLEFT", 12, -52)
    line:SetPoint("RIGHT", -12, 0)
    line:SetText(table.concat(parts, T.Hex("text3", "   ·   ")))

    -- which content the lists are graded for
    local GP = ns.GearPresets
    if GP then
        local cur = GP.Current()
        local lab = T.Text(card, "meta")
        lab:SetPoint("TOPLEFT", 12, -82)
        lab:SetText("Gear for")
        local px = 12 + math.floor((lab:GetStringWidth() or 50) + 10)
        for _, key in ipairs({ "raid", "dungeon" }) do
            local b = T.Button(card, GP.info[key].label, "secondary", nil, function()
                GP.Apply(key)
                S.selected = nil
                Rebuild()
            end, 22)
            local em = T.Art(card, key == "raid" and "preset_raid" or "preset_dungeon", "ARTWORK", 0)
            if em then
                em:SetSize(24, 24)
                em:SetPoint("TOPLEFT", px, -75)
                px = px + 28
            end
            b:SetPoint("TOPLEFT", px, -76)
            b:SetSelected(cur == key)
            T.Tip(b, GP.info[key].label, GP.info[key].why .. " Grades, the best-in-slot marks and the hit target in the stats column all follow this.")
            px = px + b:GetWidth() + 6
        end
        local why = T.Text(card, "meta")
        why:SetPoint("TOPLEFT", px + 6, -82)
        why:SetPoint("RIGHT", -12, 0)
        why:SetText(T.Hex("text3", GP.info[cur].why))
        if why.SetWordWrap then why:SetWordWrap(false) end
    end
    return 112
end

local function Doll(parent, y, width, list, byKey)
    local modelW = math.max(160, math.min(280, width - 2 * 236 - 2 * GAP))
    local colW = math.floor((width - modelW - 2 * GAP - 16) / 2)
    local rows = math.max(#DOLL.left, #DOLL.right)
    local dollH = rows * ROW_H
    local card = CreateFrame("Frame", nil, parent)
    card:SetPoint("TOPLEFT", 0, y)
    card:SetSize(width, dollH + ROW_H + 26)
    T.Surface(card, C.panel, 0.92, C.bronzeD)

    for i, def in ipairs(DOLL.left) do Cell(card, byKey[def.key], 8, -8 - (i - 1) * ROW_H, colW, "L") end
    for i, def in ipairs(DOLL.right) do Cell(card, byKey[def.key], width - 8 - colW, -8 - (i - 1) * ROW_H, colW, "R") end
    PlaceModel(card, 8 + colW + GAP, -8, modelW, dollH - 6)

    -- weapons under the model, like the game's window
    local n = #DOLL.bottom
    local bw = math.floor((width - 16 - (n - 1) * GAP) / n)
    local by = -8 - dollH - 6
    local rule = card:CreateTexture(nil, "ARTWORK")
    rule:SetPoint("TOPLEFT", 12, by + 3)
    rule:SetPoint("TOPRIGHT", -12, by + 3)
    rule:SetHeight(1)
    rule:SetColorTexture(C.bronze[1], C.bronze[2], C.bronze[3], 0.3)
    for i, def in ipairs(DOLL.bottom) do
        Cell(card, byKey[def.key], 8 + (i - 1) * (bw + GAP), by - 4, bw, "L")
    end
    return card:GetHeight()
end

--- Equips an item from your bags into a slot (out of combat).
function S.Equip(id, inv, label)
    local G = ns.Guide
    if InCombatLockdown() then
        if G then G:Status("Cannot change gear in combat.") end
        return false
    end
    local f = (C_Item and C_Item.EquipItemByName) or EquipItemByName
    local ok = type(f) == "function" and pcall(f, id, inv)
    ns:Diag("sheet.equip", ("%s -> slot %s ok=%s"):format(tostring(id), tostring(inv), tostring(ok)))
    if G then G:Status(ok and ("Equipping " .. (label or "item") .. ".") or "The client refused to equip it.") end
    return ok
end

local function OptionRow(card, o, y, w, r)
    local worn = (o.id and o.id == r.id) or (r.id and o.name == r.name) or false
    local wornElsewhere = not worn and o.id and WornAnywhere(o.id)
    local bags = o.id and not worn and not wornElsewhere and BagCount(o.id) > 0
    local f = CreateFrame("Frame", nil, card)
    f:SetPoint("TOPLEFT", 10, y)
    f:SetSize(w, 38)
    f:EnableMouse(true)
    if worn then
        local c = STATE[r.state].color
        T.Fill(f, c, 0.12, "BACKGROUND")
        T.Border(f, c, 0.5)
    end
    local icon = T.Icon(f, 32, ItemIcon(o.id))
    icon:SetPoint("LEFT", 3, 0)
    icon:SetEdge(T.GRADE[o.grade or ""] or C.bronze, 0.95)
    if o.grade == "X" and icon.tex.SetDesaturated then icon.tex:SetDesaturated(true) end

    local bx = -4
    local function Btn(text, style, fn, tip)
        local b = T.Button(f, text, style, nil, fn, 22)
        b:SetPoint("RIGHT", bx, 0)
        bx = bx - b:GetWidth() - 6
        if tip then T.Tip(b, text, tip) end
    end
    if bags then
        Btn("Equip", "primary", function() S.Equip(o.id, r.inv, o.name) end, "It is in your bags: put it on now.")
    elseif o.id and not worn and not wornElsewhere and o.grade ~= "X" and ns.Planner then
        Btn("Plan", "secondary", function()
            ns.Planner.Add({ kind = "item", id = o.id, title = o.name })
            ns.Guide:SelectTab("planner")
        end, "Writes the steps to get it and opens them in Activities.")
    end

    local FG = ns.FG
    if o.id and FG and FG.CanOpen and FG.CanOpen() then
        Btn("Guide", "ghost", function() FG.Find(o.id) end, "Opens this item in Forever Guide: every source, the map and the auction price.")
    end

    local name = T.Text(f, "body")
    name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -2)
    name:SetPoint("RIGHT", bx - 4, 0)
    local mark = worn and T.Hex("good", "   equipped") or (wornElsewhere and T.Hex("good", "   in the other slot"))
        or (bags and T.Hex("good", "   in your bags")) or ""
    name:SetText(GradeTag(o) .. (o.grade == "X" and T.Hex("text3", o.name) or o.name) .. mark)
    local bits = {}
    if o.src then
        bits[#bits + 1] = o.src .. ((o.drop and o.drop.pct) and T.Hex("gold", ("  %g%%"):format(o.drop.pct)) or "")
    end
    if o.id and not o.drop and FG and FG.Value and not worn and not bags then
        local price, _, info = FG.Value(o.id)
        if price then bits[#bits + 1] = T.Hex("gold", "auction " .. FG.Gold(price)) .. ((info and info.gone) and T.Hex("text3", " (last seen)") or "") end
    end
    local GP = ns.GearPresets
    local line = GP and GP.StatLine(o)
    if line then bits[#bits + 1] = T.Hex("text", line) end
    if o.loss and o.loss > 0.05 then bits[#bits + 1] = T.Hex("warn", ("%.1f behind the best set"):format(o.loss))
    elseif o.loss then bits[#bits + 1] = T.Hex("good", "in the best set")
    elseif o.gain and o.gain > 0.05 then bits[#bits + 1] = T.Hex("good", ("+%.1f over the best pre-raid piece"):format(o.gain))
    elseif o.gain then bits[#bits + 1] = ("%.1f against the best pre-raid piece"):format(o.gain)
    elseif o.dps then bits[#bits + 1] = ("%+.1f DPS"):format(o.dps) end
    if o.cost then bits[#bits + 1] = ("about %dg"):format(o.cost) end
    if o.req then bits[#bits + 1] = "needs " .. tostring(o.req) end
    local m = T.Text(f, "small")
    m:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -4)
    m:SetPoint("RIGHT", bx - 4, 0)
    m:SetText(table.concat(bits, "  ·  "))
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if o.id and C_Item and C_Item.DoesItemExistByID and C_Item.DoesItemExistByID(o.id) then
            GameTooltip:SetItemByID(o.id)
        else
            GameTooltip:SetText(o.name)
        end
        local RL = ns.CharacterTab and ns.CharacterTab.ResearchLines
        local ok, lines = pcall(RL or function() return {} end, o)
        for _, l in ipairs(ok and lines or {}) do GameTooltip:AddLine(l[1], l[2] or 0.9, l[3] or 0.9, l[4] or 0.9, true) end
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return 40
end

local function Detail(parent, y, width, r)
    if not r or not r.pre then return 0 end
    local meta = STATE[r.state]
    local card = T.Card(parent, r.def.label, r.id and r.name or "empty")
    card:SetPoint("TOPLEFT", 0, y)
    card:SetWidth(width)
    local cy = card.top
    local pill = meta.label and Pill(card, meta.label, meta.color, meta.solid)
    local sx = 12
    if pill then
        pill:SetPoint("TOPLEFT", 12, cy)
        sx = sx + pill:GetWidth() + 8
    end
    local words = T.Text(card, "meta")
    words:SetPoint("TOPLEFT", sx, cy - 1)
    words:SetPoint("RIGHT", -12, 0)
    words:SetText(meta.words)
    cy = cy - 20
    if r.enchant and not r.enchant:find("^None") then
        local e = T.Text(card, "meta", "OVERLAY", true)
        e:SetPoint("TOPLEFT", 12, cy)
        e:SetWidth(width - 24)
        e:SetText((r.noEnchant and T.Hex("warn", "No enchant yet. ") or (r.id and T.Hex("good", "Enchanted. ") or "")) .. "Wanted: " .. r.enchant)
        cy = cy - math.max(14, math.ceil(e:GetStringHeight() or 14)) - 6
    end
    -- the slot's advice (written for the old roadmap, kept here)
    for _, rs in ipairs((ns.RoadmapData and ns.RoadmapData.slots) or {}) do
        for _, dn in ipairs(r.def.data or {}) do
            if rs.slot == dn and rs.advice then
                local n = T.Text(card, "meta", "OVERLAY", true)
                n:SetPoint("TOPLEFT", 12, cy)
                n:SetWidth(width - 24)
                n:SetText(T.Hex("gold", "Note: ") .. rs.advice)
                cy = cy - math.max(14, math.ceil(n:GetStringHeight() or 14)) - 6
            end
        end
    end
    local function Group(title, list)
        if #list == 0 then return end
        local h = T.Text(card, "name")
        h:SetPoint("TOPLEFT", 12, cy)
        h:SetText(title)
        h:SetTextColor(C.heading[1], C.heading[2], C.heading[3])
        cy = cy - 20
        for _, o in ipairs(list) do cy = cy - OptionRow(card, o, cy, width - 20, r) end
        cy = cy - 6
    end
    Group("Before raids, best first", r.pre)
    Group("From raids", r.raid)
    card:SetHeight(-cy + 6)
    return card:GetHeight()
end

function S.Page(frame, width)
    local list, byKey = S.Compute()
    local y = 0
    y = y - Header(frame, y, width, list) - GAP
    y = y - Doll(frame, y, width, list, byKey) - GAP
    -- the open slot: yours, else the first one that wants an upgrade
    local sel = S.selected and byKey[S.selected]
    if not (sel and sel.pre) then
        sel = nil
        for _, r in ipairs(list) do
            if not sel and (r.state == "empty" or r.state == "weak" or r.state == "unlisted") then sel = r end
        end
        for _, r in ipairs(list) do
            if not sel and r.pre then sel = r end
        end
    end
    y = y - Detail(frame, y, width, sel) - 4
    return -y
end

if ns.Pages then ns.Pages.sheet = S.Page end

ns:RegisterModule("Sheet", {
    dump = function()
        local ok, list = pcall(S.Compute)
        if not ok then return { "compute failed: " .. tostring(list) } end
        local n = S.Counts(list)
        return { ("bis %d, near %d, solid %d, to upgrade %d of %d; enchants missing %d; model %s"):format(
            n.bis, n.near, n.solid, n.up, n.total, n.noEnchant, S.model and "yes" or "no") }
    end,
})
