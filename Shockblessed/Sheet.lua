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
--   amber  "Upgrade"   a C item
--   grey   "Not rated" an item the lists do not know: no grade, no claim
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
local SIDE_W, SIDE_MIN = 270, 820     -- the open slot's card beside the doll, and the page width it needs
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
    -- an item the lists do not know has no grade: say so, and do not call it an upgrade slot
    unlisted = { label = "Not rated", color = C.text2, words = "Not on the lists, so it has no grade. It may be better or worse than the listed pieces" },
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

-------------------------------------------------------------------------------
-- Rating and sets
-------------------------------------------------------------------------------
-- An option's worth on the preset's scale: spell-power-equivalents against the
-- best pre-raid piece of its slot. nil for the slots graded by hand only
-- (trinkets, weapons, libram) and for pieces the preset does not list.
local function Score(o)
    if not o then return nil end
    if o.gain then return o.gain end
    if o.loss then return -o.loss end
    return nil
end
S.Score = Score

local function SetOfItem(id)
    if not id then return nil end
    for _, set in ipairs((ns.GearData and ns.GearData.sets) or {}) do
        for _, sid in ipairs(set.ids) do
            if sid == id then return set end
        end
    end
    return nil
end

--- The sets you wear pieces of, from a Compute() list:
--- { { set =, n = pieces worn, value = what the live bonuses are worth } }.
function S.Sets(list)
    local out, by = {}, {}
    for _, r in ipairs(list or {}) do
        local set = SetOfItem(r.id)
        if set then
            local e = by[set]
            if not e then
                e = { set = set, n = 0 }
                by[set] = e
                out[#out + 1] = e
            end
            e.n = e.n + 1
        end
    end
    local GP = ns.GearPresets
    for _, e in ipairs(out) do e.value = GP and GP.SetValue(e.set, e.n) or 0 end
    return out, by
end

--- What putting option `o` into slot `r` does to a set bonus. nil when it
--- touches none; else { text, cost, bonus }: cost = the worth of a bonus it
--- breaks, or of one you are a single piece from; bonus = of one it completes.
function S.SetEffect(r, o)
    local by = S.setState
    if not (by and r and o) then return nil end
    local GP = ns.GearPresets
    local from, to = SetOfItem(r.id), SetOfItem(o.id)
    if from == to then return nil end
    local parts, cost, bonus = {}, 0, 0
    if from and by[from] then
        local n = by[from].n
        for _, b in ipairs(from.bonuses) do
            local v = GP and GP.BonusValue(b) or 0
            if b.n == n then
                parts[#parts + 1] = ("breaks your %d-piece"):format(b.n)
                cost = cost + v
            elseif b.n == n + 1 and v > 0 then
                parts[#parts + 1] = ("you are 1 piece from the %d-piece"):format(b.n)
                cost = cost + v
            end
        end
    end
    if to then
        local n = (by[to] and by[to].n or 0) + 1
        for _, b in ipairs(to.bonuses) do
            if b.n == n then
                parts[#parts + 1] = ("completes your %d-piece"):format(b.n)
                bonus = bonus + (GP and GP.BonusValue(b) or 0)
            end
        end
    end
    if #parts == 0 then return nil end
    return { text = table.concat(parts, ", "), cost = cost, bonus = bonus, set = from or to }
end

--- What the set bonus that would go if slot `r` were emptied is worth: 0 when
--- the piece is in no set, or the set has a piece to spare.
function S.SetWorth(r)
    local set = SetOfItem(r.id)
    local e = set and S.setState and S.setState[set]
    local v, GP = 0, ns.GearPresets
    for _, b in ipairs(e and set.bonuses or {}) do
        if b.n == e.n then v = v + (GP and GP.BonusValue(b) or 0) end
    end
    return v
end

-- How much better option `o` is than what slot `r` wears, set bonuses
-- included. nil when either piece has no number.
local function Net(r, o)
    local eff = S.SetEffect(r, o)
    local a, b = Score(o), Score(r.opt)
    if a and b then return a - b - (eff and eff.cost or 0) + (eff and eff.bonus or 0), eff end
    return nil, eff
end

--- Does a set bonus keep option `o` out of slot `r`? True when the swap costs
--- a bonus and the piece does not make up for it (or has no number to show
--- that it does). Also returns the net figure and the effect.
function S.HeldBack(r, o)
    local net, eff = Net(r, o)
    if not (eff and eff.cost > 0) then return false, net, eff end
    return net == nil or net <= 0, net, eff
end

--- Is raid piece `o` a step up from slot `r`? Not when a set bonus holds it
--- back, nor when the numbers put it level with or behind the worn piece.
function S.Beats(r, o)
    local held, net = S.HeldBack(r, o)
    return not held and (net == nil or net > 0.25)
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
    byKey.MainHand.twoHander = twoHander or nil
    local _, setState = S.Sets(out)
    S.setState = setState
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
                -- a worn piece that holds a set bonus up is graded with that
                -- bonus: taking it off loses both
                local base, GP = Score(r.opt), ns.GearPresets
                r.setWorth = S.SetWorth(r)
                if base and r.setWorth > 0 and r.grade ~= "X" and GP then
                    r.grade = GP.Grade(-(base + r.setWorth))
                end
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
                        -- a piece that costs more set bonus than it brings is not a next step
                        if S.HeldBack(r, o) then
                            r.held = r.held or {}
                            r.held[#r.held + 1] = o
                        elseif skip > 0 then skip = skip - 1 else r.next = o break end
                    end
                end
                if def.pair then pairUp[def.pair] = (pairUp[def.pair] or 0) + 1 end
                -- a set piece that completes a bonus can be worth more than the
                -- piece the slot-by-slot list puts first: compare with the bonus added
                local base = r.next and Score(r.next)
                if base and not def.pair then
                    local eff0 = S.SetEffect(r, r.next)
                    base = base + (eff0 and (eff0.bonus - eff0.cost) or 0)
                    for _, o in ipairs(pre) do
                        local eff = o ~= r.next and o ~= r.opt and o.grade ~= "X" and S.SetEffect(r, o)
                        local sc = eff and eff.bonus > 0 and Score(o)
                        if sc and not (o.id and WornAnywhere(o.id)) and sc + eff.bonus - eff.cost > base then
                            base = sc + eff.bonus - eff.cost
                            r.next, r.nextWhy = o, eff.text
                        end
                    end
                end
            else
                for _, o in ipairs(raid) do
                    if o.grade == "S" and o.id ~= r.id and o.name ~= r.name and not (o.id and WornAnywhere(o.id)) and S.Beats(r, o) then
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
    -- up = slots known to want a better piece; unrated = worn items the lists
    -- do not know (not counted as upgrades: nothing says they are weak)
    local n = { bis = 0, near = 0, solid = 0, up = 0, unrated = 0, total = 0, noEnchant = 0 }
    local low, lowLabel, sum, cnt
    sum, cnt = 0, 0
    for _, r in ipairs(list) do
        local st = r.state
        if st ~= "cosmetic" and st ~= "na" then
            n.total = n.total + 1
            if st == "bis" then n.bis = n.bis + 1
            elseif st == "near" then n.near = n.near + 1
            elseif st == "solid" then n.solid = n.solid + 1
            elseif st == "unlisted" then n.unrated = n.unrated + 1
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
-- Better pieces already in the bags
-------------------------------------------------------------------------------
-- the lists one slot row draws from; a weapon is only compared with weapons
-- of its own kind (a one-hander is no upgrade for a two-hander)
local function CandidateOptions(r)
    local def = r.def
    local names = def.data or {}
    if def.weapon and r.id then
        for _, name in ipairs(names) do
            local pre, raid = Lists({ data = { name } })
            if Find(pre, r.id, r.name) or Find(raid, r.id, r.name) then names = { name } break end
        end
        if #names > 1 then names = { names[1] } end       -- an extra two-hander from GearData.weapons
    end
    local pre, raid = Lists({ data = names })
    local out, seen = {}, {}
    for _, list in ipairs({ raid, pre }) do
        for _, o in ipairs(list) do
            if o.id and o.grade ~= "X" and not seen[o.id] then
                seen[o.id] = true
                out[#out + 1] = o
            end
        end
    end
    return out
end

-- best first: by number when both have one, else by grade
local function BetterOption(a, b)
    local sa, sb = Score(a), Score(b)
    if sa and sb and sa ~= sb then return sa > sb end
    local ga, gb = RANK[a.grade or ""] or 5, RANK[b.grade or ""] or 5
    if ga ~= gb then return ga < gb end
    return (a.rank or 999) < (b.rank or 999)
end

local ownedErr
--- Pieces in your bags that rate higher than what you wear in that slot under
--- the preset in force. Rings and trinkets are compared with the weaker of the
--- two worn. Returns an array, best gain first, empty when there is none:
---   { slot = inventory slot id, slotName, slotKey, wornId, wornName,
---     betterId, betterName, gain, grade, wornGrade, note }
--- gain = spell-power-equivalents, set bonuses included; nil where the slot is
--- graded by hand only (trinkets, weapons, libram) or was empty: read `grade`
--- and `wornGrade` there. A worn item the lists do not know is never listed:
--- nothing says the bag piece beats it.
function S.OwnedBetter(list, byKey)
    local out = {}
    local ok, err = pcall(function()
        if not list then list, byKey = S.Compute() end
        local groups, byPair = {}, {}
        for _, r in ipairs(list) do
            if r.pre and r.state ~= "cosmetic" and r.state ~= "na" then
                local pair = r.def.pair
                if pair then
                    if not byPair[pair] then byPair[pair] = {} groups[#groups + 1] = byPair[pair] end
                    table.insert(byPair[pair], r)
                else
                    groups[#groups + 1] = { r }
                end
            end
        end
        for _, rows in ipairs(groups) do
            local pool = {}
            for _, o in ipairs(CandidateOptions(rows[1])) do
                if BagCount(o.id) > 0 and not WornAnywhere(o.id) then pool[#pool + 1] = o end
            end
            if #pool > 0 then
                table.sort(pool, BetterOption)
                -- weakest worn first: an empty slot, then the lower rating
                local order = {}
                for _, r in ipairs(rows) do order[#order + 1] = r end
                table.sort(order, function(a, b)
                    if (a.id == nil) ~= (b.id == nil) then return a.id == nil end
                    if a.opt and b.opt and a.opt ~= b.opt then return BetterOption(b.opt, a.opt) end
                    return a.inv < b.inv
                end)
                for _, r in ipairs(order) do
                    for i, o in ipairs(pool) do
                        local better, gain, note = false, nil, nil
                        if not r.id then
                            better = true
                            local eff = S.SetEffect(r, o)
                            note = eff and eff.text or nil
                        elseif r.opt then
                            local held, net, eff = S.HeldBack(r, o)
                            note = eff and eff.text or nil
                            if net then
                                better, gain = net > 0.25, net
                            else
                                better = not held and Better(o.grade, r.grade)
                            end
                        end
                        if better then
                            out[#out + 1] = { slot = r.inv, slotName = r.def.label, slotKey = r.def.key,
                                wornId = r.id, wornName = r.name, betterId = o.id, betterName = o.name,
                                gain = gain, grade = o.grade, wornGrade = r.grade, note = note }
                            table.remove(pool, i)
                            break
                        end
                    end
                end
            end
        end
        table.sort(out, function(a, b)
            if (a.gain or -1) ~= (b.gain or -1) then return (a.gain or -1) > (b.gain or -1) end
            return a.slot < b.slot
        end)
    end)
    if not ok and not ownedErr then
        ownedErr = true
        ns:Diag("sheet.owned", tostring(err))
    end
    return ok and out or {}
end

-------------------------------------------------------------------------------
-- Missing enchants
-------------------------------------------------------------------------------
-- best known price in copper, or nil
local function Price(id)
    local FG = ns.FG
    if not (FG and id) then return nil end
    if type(FG.Quote) == "function" then
        local ok, q = pcall(FG.Quote, id)
        if ok and type(q) == "table" then q = q.price or q.copper or q.value end
        if ok and type(q) == "number" and q > 0 then return q end
    end
    if type(FG.Value) == "function" then
        local ok, v = pcall(FG.Value, id)
        if ok and type(v) == "number" and v > 0 then return v end
    end
    return nil
end

--- The enchants your worn pieces lack, yours to make first, then by gain:
--- { slotKey, slotName, name, what, gain, cost (copper or nil), known, parts,
---   own (you can make it), how, alt }. cost is the kit's auction price or the
--- sum of the materials, and only when every material has a price.
function S.Enchants(list)
    local out = {}
    local G, GP, X = ns.GearData, ns.GearPresets, ns.RXPLite
    if not list then list = S.Compute() end
    for _, r in ipairs(list) do
        if r.noEnchant then
            local e
            for _, c in ipairs((G and G.enchants) or {}) do
                if c.slot == r.def.key and (not c.twoHand or r.twoHander) then e = c break end
            end
            local row = { slotKey = r.def.key, slotName = r.def.label, name = e and e.name or tostring(r.enchant),
                what = e and e.what, how = e and e.how, alt = e and e.alt, gain = 0 }
            if e then
                row.gain = GP and GP.StatValue(e) or (e.sp or 0)
                local rank = e.self and X and X.SkillRank and X.SkillRank(e.self)
                row.own = (type(rank) == "number" and rank >= (e.level or 0)) or nil
                row.skill = e.self
                local mats = e.mats or {}
                local sum, known, parts = 0, 0, #mats / 2
                for i = 1, #mats, 2 do
                    local p = Price(mats[i])
                    if p then sum, known = sum + p * mats[i + 1], known + 1 end
                end
                row.known, row.parts = known, parts
                local kit = e.kit and Price(e.kit)
                if parts > 0 and known == parts then row.cost, row.costOf = sum, "materials" end
                -- a kit you cannot make yourself is bought, so its own price counts
                if kit and not (row.own and row.cost) then row.cost, row.costOf = kit, "auction" end
            end
            out[#out + 1] = row
        end
    end
    table.sort(out, function(a, b)
        if (a.own and 1 or 0) ~= (b.own and 1 or 0) then return a.own ~= nil end
        if a.gain ~= b.gain then return a.gain > b.gain end
        return a.slotName < b.slotName
    end)
    return out
end

-- The tooltip lines for one option (grade in words, source, cost, notes).
local GRADE_WORDS = { S = "Best in slot", A = "Near best in slot", B = "A solid piece", C = "Budget or filler", X = "Not usable by you" }
function S.ResearchLines(o)
    local lines = { { " ", 1, 1, 1 } }
    local c = T.GRADE and T.GRADE[o.grade or ""]
    if c and GRADE_WORDS[o.grade] then lines[#lines + 1] = { GRADE_WORDS[o.grade], c[1], c[2], c[3] } end
    if o.dps then lines[#lines + 1] = { ("%+.1f DPS against the sim's pick"):format(o.dps), 0.7, 0.7, 0.7 } end
    if o.src then lines[#lines + 1] = { "From: " .. o.src, 0.75, 0.85, 1 } end
    if o.speed then lines[#lines + 1] = { ("Speed %.2f, %.1f weapon DPS"):format(o.speed, o.weaponDps or 0), 0.7, 0.7, 0.7 } end
    if o.cost then lines[#lines + 1] = { ("Auction house: about %dg (EU, 17 Dec)"):format(o.cost), 1, 0.82, 0.2 } end
    if o.req == "lvl60" then lines[#lines + 1] = { "Needs level 60", 1, 0.5, 0.4 }
    elseif o.req then lines[#lines + 1] = { "Needs: " .. tostring(o.req), 1, 0.5, 0.4 } end
    if o.note then lines[#lines + 1] = { o.note, 0.7, 0.7, 0.7 } end
    if o.oneOf then lines[#lines + 1] = { o.oneOf, 1, 0.82, 0.2 } end
    if o.check then lines[#lines + 1] = { "Sources disagree on this one: check in game", 1, 0.82, 0.2 } end
    return lines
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

local function GradeTag(o, grade)
    grade = grade or o.grade
    return grade and T.Hex(grade, grade .. " ") or ""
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
    if r.owned then
        GameTooltip:AddLine("Better piece in your bags: " .. tostring(r.owned.betterName), C.good[1], C.good[2], C.good[3], true)
    end
    local nx = r.next or r.raidNext
    if nx then
        local lead = r.raidNext and "Raid upgrade: " or (r.state == "unlisted" and "Best listed piece: " or "Next: ")
        GameTooltip:AddLine(lead .. nx.name .. (nx.grade and (" (" .. nx.grade .. ")") or ""), 1, 0.82, 0, true)
        if nx.src then GameTooltip:AddLine("From: " .. nx.src, 0.75, 0.85, 1, true) end
        if r.nextWhy then GameTooltip:AddLine("Ahead of the list's first pick because it " .. r.nextWhy .. ".", 0.7, 0.7, 0.7, true) end
    end
    if r.held then
        GameTooltip:AddLine(("Kept for the set bonus: %s would cost more bonus than it brings."):format(r.held[1].name), 0.7, 0.7, 0.7, true)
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
    local tw = w - tx - 4
    name:SetWidth(tw)
    name:SetWordWrap(true)
    if name.SetMaxLines then name:SetMaxLines(2) end
    name:SetJustifyH(left and "LEFT" or "RIGHT")
    if r.id then
        name:SetText(r.name)
        name:SetTextColor(QualityColor(r.quality))
    else
        name:SetText(def.label)
        name:SetTextColor(C.text3[1], C.text3[2], C.text3[3])
    end

    local two = (name:GetStringHeight() or 13) > 20      -- a long name takes a second line
    local py = two and -31 or -18
    local anchor
    if meta.label then
        local pill = Pill(b, meta.label, col, meta.solid)
        pill:SetPoint(left and "TOPLEFT" or "TOPRIGHT", left and tx or -tx, py)
        anchor = pill
    end
    local note = r.noEnchant and "no enchant" or (not meta.label and (r.state == "na" and "two-hander" or "cosmetic")) or nil
    if note then
        local e = T.Text(b, "small")
        if anchor then
            e:SetPoint(left and "LEFT" or "RIGHT", anchor, left and "RIGHT" or "LEFT", left and 6 or -6, 0)
        else
            e:SetPoint(left and "TOPLEFT" or "TOPRIGHT", left and tx or -tx, py - 2)
        end
        e:SetText(note)
        local ec = r.noEnchant and C.warn or C.text3
        e:SetTextColor(ec[1], ec[2], ec[3])
    end

    local sub = T.Text(b, "small")
    sub:SetPoint(left and "TOPLEFT" or "TOPRIGHT", left and tx or -tx, -36)
    -- the longest wording that fits; the tooltip always has all of it
    local tries = {}
    if two then
    elseif r.owned then
        tries = { T.Hex("good", "in your bags: " .. r.owned.betterName), T.Hex("good", "better in your bags") }
    elseif r.next then
        local nx = GradeTag(r.next) .. T.Hex("text2", r.next.name)
        tries = { T.Hex("text2", r.state == "unlisted" and "listed best: " or "next: ") .. nx, nx }
    elseif r.held then
        tries = { T.Hex("text3", "kept for the set bonus"), T.Hex("text3", "set piece") }
    elseif r.raidNext then
        tries = { T.Hex("text3", "raid: " .. r.raidNext.name), T.Hex("text3", r.raidNext.name) }
    elseif r.state == "bis" then
        tries = { T.Hex("text3", "nothing better before raids"), T.Hex("text3", "best before raids") }
    end
    for _, s in ipairs(tries) do
        sub:SetText(s)
        if (sub:GetStringWidth() or 0) <= tw then break end
        sub:SetText("")
    end

    b:SetScript("OnEnter", function(self) SlotTip(self, r) end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if not def.cosmetic then
        b:SetScript("OnClick", function()
            S.selected = def.key
            Rebuild()
            if ns.Guide and ns.Guide.ScrollTo then ns.Guide:ScrollTo(S.detailY) end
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
    card:SetSize(width, 130)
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
    if n.unrated > 0 then Counter(n.unrated, "Not rated", STATE.unlisted.color) end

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
        why:SetPoint("TOPLEFT", 12, -106)
        why:SetPoint("RIGHT", -12, 0)
        why:SetText(T.Hex("text3", GP.info[cur].why))
        if why.SetWordWrap then why:SetWordWrap(false) end
    end

    -- the gear score: everything worn against a target set, for PvE or PvP
    local GS = ns.GearScore
    local okScore, res = pcall(function() return GS and GS.Compute() end)
    if not (okScore and res) then return 130 end
    local function Row(yy, label, keys, infoOf, current, pick)
        local lab = T.Text(card, "meta")
        lab:SetPoint("TOPLEFT", 12, yy - 6)
        lab:SetText(label)
        local sx = 12 + math.floor((lab:GetStringWidth() or 70) + 10)
        for _, key in ipairs(keys) do
            local info = infoOf(key)
            local b = T.Button(card, info.label, "secondary", nil, function()
                pick(key)
                Rebuild()
            end, 22)
            b:SetPoint("TOPLEFT", sx, yy)
            b:SetSelected(current == key)
            T.Tip(b, info.label, info.why)
            sx = sx + b:GetWidth() + 6
        end
        return sx
    end
    local sx = Row(-130, "Gear score", { "pve", "pvp" }, function(k) return ns.GearScoreData.modes[k] end, res.mode, GS.SetMode)
    local num = T.Text(card, "meta")
    num:SetPoint("TOPLEFT", sx + 8, -136)
    num:SetText(T.Hex(res.score >= 85 and "good" or (res.score >= 60 and "warn" or "bad"), ("%.0f / 100"):format(res.score)))
    sx = Row(-158, "Measured against", { "raid", "pre" }, function(k) return GS.TARGETS[k] end, res.target, GS.SetTarget)
    local other = T.Text(card, "meta")
    other:SetPoint("TOPLEFT", sx + 8, -164)
    other:SetText(T.Hex("text3", ("%s: %.0f"):format(GS.TARGETS[res.otherTarget].short, res.otherScore)))
    local stats = T.Text(card, "meta")
    stats:SetPoint("TOPLEFT", 12, -188)
    stats:SetPoint("RIGHT", -12, 0)
    stats:SetText(T.Hex("text3", "You / target:   " .. GS.StatLine(res)
        .. (#res.unread > 0 and ("   (%d piece(s) not read)"):format(#res.unread) or "")))
    if stats.SetWordWrap then stats:SetWordWrap(false) end
    local parts = T.Text(card, "meta")
    parts:SetPoint("TOPLEFT", 12, -208)
    parts:SetPoint("RIGHT", -12, 0)
    parts:SetText(T.Hex("text3", "Your points from:   " .. GS.PartsLine(res, 7)))
    if parts.SetWordWrap then parts:SetWordWrap(false) end
    card:SetHeight(232)
    return 232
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
    icon:SetEdge(T.GRADE[(worn and r.grade) or o.grade or ""] or C.bronze, 0.95)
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
    local worth = worn and Score(o) and r.setWorth or 0
    name:SetText(GradeTag(o, worth > 0 and r.grade or nil) .. (o.grade == "X" and T.Hex("text3", o.name) or o.name) .. mark)
    local bits = {}
    if o.src then
        local d = o.drop
        local cond = d and d.cond
        if d and d.kind == "summon" then cond = "summoned boss: only with the Tier 0.5 brazier"
        elseif d and d.kind == "quest" then cond = "a quest reward: certain with the quest, never without" end
        bits[#bits + 1] = o.src .. ((d and d.pct) and T.Hex("gold", ("  %g%%"):format(d.pct)) or "")
            .. (cond and T.Hex("text2", " (" .. cond .. ")") or "")
    end
    if o.oneOf then bits[#bits + 1] = T.Hex("warn", o.oneOf) end
    if not worn then
        local held, net, eff = S.HeldBack(r, o)
        if eff then
            local t = eff.text
            if held then
                t = t .. (net and (": not worth it at %+.1f after the bonus"):format(net) or ": no number says it makes up for that")
            elseif net and eff.cost > 0 then
                t = t .. (": still %+.1f after the bonus"):format(net)
            end
            bits[#bits + 1] = T.Hex(eff.cost > 0 and "warn" or "good", t)
        end
    end
    if o.id and not o.drop and FG and FG.Value and not worn and not bags then
        local price, _, info = FG.Value(o.id)
        if price then bits[#bits + 1] = T.Hex("gold", "auction " .. FG.Gold(price)) .. ((info and info.gone) and T.Hex("text3", " (last seen)") or "") end
    end
    -- the gear score's verdict: the whole change, caps and set bonuses included
    local GS = ns.GearScore
    if GS and GS.Swap and o.id and not worn and not wornElsewhere and r.inv then
        local okSwap, sw = pcall(GS.Swap, r.inv, o.id)
        if okSwap and sw then
            local word = sw.points > 0.05 and "upgrade" or (sw.points < -0.05 and "downgrade" or "no change")
            table.insert(bits, 1, T.Hex(sw.points > 0.05 and "good" or (sw.points < -0.05 and "bad" or "text3"),
                ("%s %+.1f points"):format(word, sw.points)) .. (sw.note and T.Hex("text2", " (" .. sw.note .. ")") or ""))
        end
    end
    local GP = ns.GearPresets
    local line = GP and GP.StatLine(o)
    if line then bits[#bits + 1] = T.Hex("text", line) end
    if o.loss and o.loss > 0.05 then bits[#bits + 1] = T.Hex("warn", ("%.1f behind the best set"):format(o.loss))
    elseif o.loss then bits[#bits + 1] = T.Hex("good", "in the best set")
    elseif o.gain and o.gain > 0.05 then bits[#bits + 1] = T.Hex("good", ("+%.1f over the best pre-raid piece"):format(o.gain))
    elseif o.gain then bits[#bits + 1] = ("%.1f against the best pre-raid piece"):format(o.gain)
    elseif o.dps then bits[#bits + 1] = ("%+.1f DPS"):format(o.dps) end
    if worth > 0 then bits[#bits + 1] = T.Hex("good", ("+%.0f from your set bonus"):format(worth)) end
    if o.cost then bits[#bits + 1] = ("about %dg"):format(o.cost) end
    if o.req then bits[#bits + 1] = "needs " .. tostring(o.req) end
    local m = T.Text(f, "small")
    m:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -4)
    m:SetWidth(w - 43 + bx - 4)
    m:SetWordWrap(true)
    m:SetText(table.concat(bits, "  ·  "))
    local h = math.max(38, 26 + math.ceil(m:GetStringHeight() or 10))
    f:SetHeight(h)
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if o.id and C_Item and C_Item.DoesItemExistByID and C_Item.DoesItemExistByID(o.id) then
            GameTooltip:SetItemByID(o.id)
        else
            GameTooltip:SetText(o.name)
        end
        local ok, lines = pcall(S.ResearchLines, o)
        for _, l in ipairs(ok and lines or {}) do GameTooltip:AddLine(l[1], l[2] or 0.9, l[3] or 0.9, l[4] or 0.9, true) end
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return h + 2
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
    words:SetPoint("RIGHT", -94, 0)
    words:SetText(meta.words)
    local up = T.Button(card, "Back to top", "ghost", 84, function() ns.Guide:ScrollTo() end, 18)
    up:SetPoint("TOPRIGHT", -8, cy + 2)
    cy = cy - 20
    if r.owned then
        local ow = r.owned
        local eq = T.Button(card, "Equip", "primary", nil, function() S.Equip(ow.betterId, r.inv, ow.betterName) end, 20)
        eq:SetPoint("TOPLEFT", 12, cy + 2)
        local t = T.Text(card, "meta", "OVERLAY", true)
        t:SetPoint("TOPLEFT", 12 + eq:GetWidth() + 8, cy - 1)
        t:SetWidth(width - 32 - eq:GetWidth())
        t:SetText(T.Hex("good", "Better piece in your bags: ") .. T.Hex("text", ow.betterName)
            .. (ow.gain and T.Hex("good", ("  %+.1f"):format(ow.gain)) or "")
            .. (ow.note and T.Hex("text2", "  (" .. ow.note .. ")") or ""))
        cy = cy - math.max(22, math.ceil(t:GetStringHeight() or 14) + 8)
    end
    if r.held then
        local names = {}
        for i, o in ipairs(r.held) do if i <= 3 then names[#names + 1] = o.name end end
        local t = T.Text(card, "meta", "OVERLAY", true)
        t:SetPoint("TOPLEFT", 12, cy)
        t:SetWidth(width - 24)
        t:SetText(T.Hex("gold", "Set: ") .. ("this piece is part of your set bonus. %s would cost more bonus than %s."):format(
            table.concat(names, ", "), #r.held == 1 and "it brings" or "they bring"))
        cy = cy - math.max(14, math.ceil(t:GetStringHeight() or 14)) - 6
    end
    if r.enchant and not r.enchant:find("^None") then
        local e = T.Text(card, "meta", "OVERLAY", true)
        e:SetPoint("TOPLEFT", 12, cy)
        e:SetWidth(width - 24)
        e:SetText((r.noEnchant and T.Hex("warn", "No enchant yet. ") or (r.id and T.Hex("good", "Enchanted. ") or "")) .. "Wanted: " .. r.enchant)
        cy = cy - math.max(14, math.ceil(e:GetStringHeight() or 14)) - 6
    end
    -- the slot's advice (RoadmapData; only lines that hold under both presets are left there)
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

local function Line(card, y, width, text, kind)
    local fs = T.Text(card, kind or "meta", "OVERLAY", true)
    fs:SetPoint("TOPLEFT", 12, y)
    fs:SetWidth(width - 24)
    fs:SetText(text)
    return math.max(14, math.ceil(fs:GetStringHeight() or 14)) + 4
end

-- One card per set you wear pieces of: how many, what each count gives, what
-- it is counted as, and which suggestions it held back.
local function SetCards(parent, y, width, list)
    local GP = ns.GearPresets
    local total = 0
    for _, e in ipairs((S.Sets(list))) do
        local set, n = e.set, e.n
        local card = T.Card(parent, set.name .. " set", ("%d of %d worn"):format(n, set.slots or #set.ids))
        card:SetPoint("TOPLEFT", 0, y - total)
        card:SetWidth(width)
        local cy = card.top
        local bits = {}
        for _, b in ipairs(set.bonuses) do
            local have = n >= b.n
            local t = ("%d pieces = %s"):format(b.n, b.text)
            if have then t = T.Hex("good", t)
            elseif b.n == n + 1 then t = T.Hex("gold", t .. " (1 more piece)")
            else t = T.Hex("text3", t) end
            bits[#bits + 1] = t
        end
        cy = cy - Line(card, cy, width, ("%s %d of %d: "):format(set.name, n, set.slots or #set.ids) .. table.concat(bits, T.Hex("text3", ", ")))
        if GP then
            local uptime = math.floor(GP.SET_PROC_UPTIME * 100 + 0.5)
            cy = cy - Line(card, cy, width, T.Hex("text2", ("Counted as %.0f spell power now (%s). The 4-piece proc is counted as up %d%% of the time: that is an assumption, nobody has measured it."):format(
                e.value, GP.info[GP.Current()].label, uptime)), "small")
        end
        local held = {}
        for _, r in ipairs(list) do
            if r.held and SetOfItem(r.id) == set then
                local _, net, eff = S.HeldBack(r, r.held[1])
                held[#held + 1] = ("%s (%s: %s)"):format(r.def.label, r.held[1].name, eff and eff.text or "set bonus")
            end
        end
        if #held > 0 then
            cy = cy - Line(card, cy, width, T.Hex("gold", "Kept for the set: ") .. table.concat(held, "; ")
                .. T.Hex("text2", ". A swap is only suggested when it brings more than the bonus it costs."))
        end
        card:SetHeight(-cy + 8)
        total = total + card:GetHeight() + GAP
    end
    return total
end

-- The target set of the gear score, slot by slot, with what each missing piece would add.
-- Folded by default; S.showTarget opens it.
local function TargetCard(parent, y, width)
    local GS = ns.GearScore
    if not (GS and GS.Preview) then return 0 end
    local ok, rows = pcall(GS.Preview)
    if not ok or type(rows) ~= "table" or #rows == 0 then return 0 end
    local target, mode = GS.TARGETS[GS.Target()], ns.GearScoreData.modes[GS.Mode()]
    local worn, gain = 0, 0
    for _, e in ipairs(rows) do
        if e.worn then worn = worn + 1 elseif e.swap and e.swap.points > 0 then gain = gain + e.swap.points end
    end
    local card = T.Card(parent, "Target set: " .. target.label .. ", " .. mode.label, ("you wear %d of %d"):format(worn, #rows))
    card:SetPoint("TOPLEFT", 0, y)
    card:SetWidth(width)
    local cy = card.top
    local b = T.Button(card, S.showTarget and "Hide the list" or "Show the list", "secondary", nil, function()
        S.showTarget = not S.showTarget
        Rebuild()
    end, 22)
    b:SetPoint("TOPLEFT", 12, cy)
    -- the character model wears the target set only on a Shift-click, never by itself
    local dress = T.Button(card, S.dressedTarget and "Shift-click: your own gear again" or "Shift-click: try the set on", "ghost", nil, function()
        if not (IsShiftKeyDown and IsShiftKeyDown()) then
            ns:Print("Hold Shift and click to dress the character model in the target set.")
            return
        end
        local model = S.model
        if not (model and type(model.TryOn) == "function") then
            -- this model cannot dress: use the game's own dressing room window
            local n = 0
            if type(DressUpItemLink) == "function" then
                for _, e in ipairs(rows) do
                    if pcall(DressUpItemLink, "item:" .. e.id) then n = n + 1 end
                end
            end
            ns:Diag("sheet.tryTarget", ("dressing room, %d of %d"):format(n, #rows))
            if n == 0 then ns:Print("The client gave no way to try the set on.") end
            return
        end
        if S.dressedTarget then
            pcall(model.SetUnit, model, "player")
            S.dressedTarget = nil
        else
            local n = 0
            for _, e in ipairs(rows) do
                if pcall(model.TryOn, model, "item:" .. e.id) then n = n + 1 end
            end
            S.dressedTarget = true
            ns:Diag("sheet.tryTarget", ("tried on %d of %d"):format(n, #rows))
        end
        Rebuild()
    end, 22)
    dress:SetPoint("LEFT", b, "RIGHT", 8, 0)
    T.Tip(dress, "Try the target set on", "Hold Shift and click: the model in the middle wears the target set. Shift-click again for your own gear. Nothing is equipped or bought.")
    cy = cy - 28
    if S.showTarget then
        for _, e in ipairs(rows) do
            local t = T.Hex("heading", e.slot .. ": ") .. e.name .. (e.raid and T.Hex("text3", "  (raid)") or "")
            if e.worn then
                t = t .. T.Hex("good", "  ·  worn")
            elseif e.swap then
                t = t .. T.Hex(e.swap.points >= 0 and "good" or "warn", ("  ·  %+.1f points now"):format(e.swap.points))
                if e.swap.note then t = t .. T.Hex("text2", "  ·  " .. e.swap.note) end
            end
            cy = cy - Line(card, cy, width, t) - 2
        end
        cy = cy - Line(card, cy, width, T.Hex("text3", "Points now = what the piece adds to what you wear today, one swap at a time. "
            .. "A piece can show a minus while it breaks a set bonus or wastes hit you do not have yet; the set only pays off together."), "small")
    end
    card:SetHeight(-cy + 6)
    return card:GetHeight() + GAP
end

-- The missing enchants, the ones you can make yourself first, then by gain.
local function EnchantCard(parent, y, width, list)
    local rows = S.Enchants(list)
    if #rows == 0 then return 0 end
    local FG = ns.FG
    local card = T.Card(parent, "Enchants to add", ("%d missing"):format(#rows))
    card:SetPoint("TOPLEFT", 0, y)
    card:SetWidth(width)
    local cy = card.top
    local anyPrice = false
    for _, e in ipairs(rows) do
        local t = T.Hex("heading", e.slotName .. ": ") .. e.name
        if e.what then t = t .. T.Hex("text2", "  ·  " .. e.what) end
        if e.gain and e.gain > 0 then t = t .. T.Hex("good", ("  ·  worth %.0f"):format(e.gain)) end
        local c
        if e.cost and FG and FG.Gold then
            anyPrice = true
            c = (e.costOf == "auction" and "on the auction house about " or "materials about ") .. tostring(FG.Gold(e.cost))
        elseif e.parts and e.parts > 0 then
            c = e.known > 0 and ("no price for %d of its %d materials"):format(e.parts - e.known, e.parts) or "no auction price for its materials yet"
        end
        local who = e.own and T.Hex("good", "you can make it (" .. tostring(e.skill) .. ")") or nil
        local tail = {}
        if who then tail[#tail + 1] = who end
        if c then tail[#tail + 1] = T.Hex(e.cost and "gold" or "text3", c) end
        if e.how then tail[#tail + 1] = T.Hex("text2", e.how) end
        if e.alt then tail[#tail + 1] = T.Hex("text2", e.alt) end
        if #tail > 0 then t = t .. "\n    " .. table.concat(tail, T.Hex("text3", "  ·  ")) end
        cy = cy - Line(card, cy, width, t) - 2
    end
    cy = cy - Line(card, cy, width, T.Hex("text3", "Worth = spell power, with other stats turned into it by the preset's weights. "
        .. (anyPrice and "Prices are the last auction scan." or "Scan the auction house once to see what the materials cost.")), "small")
    card:SetHeight(-cy + 6)
    return card:GetHeight() + GAP
end

function S.Page(frame, width)
    local list, byKey = S.Compute()
    -- pieces in the bags that beat the worn one: shown on the slot and in its options
    for _, e in ipairs(S.OwnedBetter(list, byKey)) do
        if byKey[e.slotKey] then byKey[e.slotKey].owned = e end
    end
    -- With the stats column away (hidden, or popped out) and room to spare, the open slot's
    -- card stands on the right beside the doll, where the stats were, instead of at the
    -- bottom of a long page.
    local dash = ns.Guide and ns.Guide.dash
    local side = width >= SIDE_MIN and not (dash and dash.IsShown and dash:IsShown())
    local leftW = side and (width - SIDE_W - GAP) or width
    local y = 0
    y = y - Header(frame, y, width, list) - GAP
    local top = y
    y = y - Doll(frame, y, leftW, list, byKey) - GAP
    y = y - TargetCard(frame, y, leftW)
    y = y - SetCards(frame, y, leftW, list)
    y = y - EnchantCard(frame, y, leftW, list)
    -- the open slot: yours, else a free upgrade from the bags, else the first
    -- one known to want a better piece, else an item the lists cannot rate
    local sel = S.selected and byKey[S.selected]
    if not (sel and sel.pre) then
        sel = nil
        for _, pass in ipairs({ "owned", "weak", "unlisted", "any" }) do
            for _, r in ipairs(list) do
                if not sel and r.pre then
                    if (pass == "owned" and r.owned) or (pass == "weak" and (r.state == "empty" or r.state == "weak"))
                        or (pass == "unlisted" and r.state == "unlisted") or pass == "any" then
                        sel = r
                    end
                end
            end
        end
    end
    S.sideDetail = side or nil
    if side then
        local col = CreateFrame("Frame", nil, frame)
        col:SetPoint("TOPLEFT", leftW + GAP, top)
        col:SetSize(SIDE_W, 40)
        local h = Detail(col, 0, SIDE_W, sel)
        col:SetHeight(math.max(40, h))
        S.detailY = -top
        y = math.min(y, top - h - 4)
    else
        S.detailY = -y
        y = y - Detail(frame, y, width, sel) - 4
    end
    -- item level over time, a small graph kept by PagesHistory.lua (0 when it is not there)
    if ns.HistoryBits and ns.HistoryBits.GearChart then y = y - ns.HistoryBits.GearChart(frame, leftW, y - 6, 10) end
    return -y
end

if ns.Pages then ns.Pages.sheet = S.Page end

ns:RegisterModule("Sheet", {
    dump = function()
        local ok, list = pcall(S.Compute)
        if not ok then return { "compute failed: " .. tostring(list) } end
        local n = S.Counts(list)
        local sets = {}
        for _, e in ipairs((S.Sets(list))) do sets[#sets + 1] = ("%s %d (%.0f)"):format(e.set.name, e.n, e.value) end
        return { ("bis %d, near %d, solid %d, to upgrade %d, not rated %d of %d; enchants missing %d; better in bags %d; sets %s; model %s"):format(
            n.bis, n.near, n.solid, n.up, n.unrated, n.total, n.noEnchant, #S.OwnedBetter(), #sets > 0 and table.concat(sets, ", ") or "none",
            S.model and "yes" or "no") }
    end,
})
