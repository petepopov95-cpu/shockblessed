local _, ns = ...
-- Shockblessed: the gear score. One number from 0 to 100 for everything you wear, in one
-- of two modes (PvE DPS, PvP DPS). Every stat point is turned into spell-power-equivalents
-- with the mode's weights, capped where the game caps it, and the total is divided by the
-- total of the best set that can be worn today (GearScoreData, D.modes[mode].ceiling).
-- Enchants are left out on both sides. The numbers and their sources: GearScoreData.lua.

local GS = {}
ns.GearScore = GS

local STATS = { "sp", "spHoly", "hit", "crit", "spellCrit", "meleeCrit", "int", "str", "agi", "sta", "ap", "mp5", "spi", "haste", "exp" }
GS.STATS = STATS
-- inventory slots that count (shirt 4 and tabard 19 do not)
local SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }

function GS.Mode()
    local k = ns.cdb and ns.cdb.scoreMode
    return (k == "pvp") and "pvp" or "pve"
end

function GS.SetMode(mode)
    if mode ~= "pve" and mode ~= "pvp" then return GS.Mode() end
    if ns.cdb then ns.cdb.scoreMode = mode end
    return mode
end

-- What the score is measured against: "raid" = the best set there is, raid drops included;
-- "pre" = the best set that needs no raid (dungeons, crafts, quests, reputations, honour).
function GS.Target()
    local k = ns.cdb and ns.cdb.scoreTarget
    return (k == "pre") and "pre" or "raid"
end

function GS.SetTarget(target)
    if target ~= "raid" and target ~= "pre" then return GS.Target() end
    if ns.cdb then ns.cdb.scoreTarget = target end
    return target
end

GS.TARGETS = {
    raid = { label = "Best with raid drops", short = "raid best", why = "The best set that exists today: every drop of Hyjal Summit, Barrow Deeps and Onyxia's Lair, Justice, honour gear and everything before raids." },
    pre = { label = "Best before raids", short = "pre-raid best", why = "The best set you can build without setting foot in a raid: dungeons, crafts, quests, reputations and honour gear. A score over 100 means raid drops have taken you past it." },
}

--- The set a mode is measured against: { ceiling =, totals =, set = { item ids } }.
function GS.Goal(mode, target)
    local D = ns.GearScoreData
    local M = D and D.modes[mode]
    if not M then return nil end
    if (target or GS.Target()) == "pre" and M.pre then return M.pre end
    return M
end

--- What `x` points of a stat are worth: a flat weight, or steps { { up to, per point } }.
--- Points past the last step are worth nothing.
local function Tier(x, w)
    if type(w) ~= "table" then return x * (w or 0) end
    local v, prev = 0, 0
    for _, step in ipairs(w) do
        if x > prev then v = v + (math.min(x, step[1]) - prev) * step[2] end
        prev = step[1]
    end
    return v
end
GS.Tier = Tier

-- Reading the stats of a piece the data file does not list, from its tooltip lines.
-- The patterns mirror research/gearscore/parse.py.
local LINE = {
    { "^%+(%d+) Strength", "str" }, { "^%+(%d+) Agility", "agi" }, { "^%+(%d+) Stamina", "sta" },
    { "^%+(%d+) Intellect", "int" }, { "^%+(%d+) Spirit", "spi" },
    { "Improves your chance to hit by ([%d%.]+)%%", "hit" },
    { "Improves your chance to get a critical strike by ([%d%.]+)%%", "crit" },
    { "Improves your chance to get a [Cc]ritical [Ss]trike with [Ss]pells by ([%d%.]+)%%", "spellCrit" },
    { "Increases damage and healing done by magical spells and effects by up to (%d+)", "sp" },
    { "damage done by up to (%d+) for all magical spells and effects%.$", "sp" },
    { "Increases damage done by Holy spells and effects by up to (%d+)", "spHoly" },
    { "^Equip: %+(%d+) Attack Power%.", "ap" },
    { "Restores (%d+) [Mm]ana per 5 sec%.$", "mp5" },
    { "attack speed and casting speed by ([%d%.]+)%%", "haste" },
    { "attack and casting speed by ([%d%.]+)%%", "haste" },
    { "Dodged or Parried by ([%d%.]+)%%", "exp" },
}

--- Stats from a list of tooltip text lines. Returns a row like the data file's, or nil.
function GS.ParseLines(lines)
    local row, found = {}, false
    for _, text in ipairs(lines or {}) do
        if type(text) == "string" then
            for _, p in ipairs(LINE) do
                local n = text:match(p[1])
                if n then
                    row[p[2]] = (row[p[2]] or 0) + tonumber(n)
                    found = true
                    break
                end
            end
            local dps = text:match("^%(([%d%.]+) damage per second%)")
            if dps then row.wdps = tonumber(dps) end
        end
    end
    return found and row or nil
end

local function TooltipRow(slot)
    if not (C_TooltipInfo and C_TooltipInfo.GetInventoryItem) then return nil end
    local ok, data = pcall(C_TooltipInfo.GetInventoryItem, "player", slot)
    if not ok or type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
    local lines = {}
    for _, l in ipairs(data.lines) do
        local t = l and l.leftText
        if type(t) == "string" and not (ns.IsSecret and ns.IsSecret(t)) then lines[#lines + 1] = t end
    end
    local ok2, row = pcall(GS.ParseLines, lines)
    return ok2 and row or nil
end

--- The worth of a list of item rows under a mode: value, stat totals, sets worn, effect points.
--- rows = { { stats..., s =, set =, fx =, wdps =, speed = }, ... }
function GS.Value(rows, mode)
    local D = ns.GearScoreData
    local M = D and D.modes[mode]
    if not M then return 0, {}, {} end
    local col = mode == "pvp" and 2 or 1
    local t, fx, count = {}, 0, {}
    for _, k in ipairs(STATS) do t[k] = 0 end
    local weapon
    for _, r in ipairs(rows) do
        for _, k in ipairs(STATS) do t[k] = t[k] + (r[k] or 0) end
        if r.fx then fx = fx + (r.fx[col] or 0) end
        if r.set then count[r.set] = (count[r.set] or 0) + 1 end
        if not weapon and r.wdps and (r.s == "2H" or r.s == "MH") then weapon = r end
    end
    for idx, n in pairs(count) do
        local set = D.sets[idx]
        for _, b in ipairs(set and set.bonuses or {}) do
            if n >= b.n then
                for _, k in ipairs(STATS) do t[k] = t[k] + (b[k] or 0) end
                if b.fx then fx = fx + (b.fx[col] or 0) end
            end
        end
    end
    -- parts: where the points come from, by stat, plus "weapon" and "effects"
    local v, parts = fx, { effects = fx }
    for _, k in ipairs(STATS) do
        local p = Tier(t[k], M.weights[k])
        parts[k] = p
        v = v + p
    end
    if weapon then
        local p = weapon.wdps * M.wdps + ((weapon.speed or D.speedRef) - D.speedRef) * M.speed
        if weapon.s == "MH" then p = p - M.oneHand end
        parts.weapon = p
        v = v + p
    end
    return v, t, count, parts
end

--- The rows for a list of item ids (used for the ceiling set and by tests).
function GS.Rows(ids)
    local D, rows = ns.GearScoreData, {}
    for _, id in ipairs(ids or {}) do
        local r = D and D.items[id]
        if r then rows[#rows + 1] = r end
    end
    return rows
end

--- What you wear: rows, the ids of pieces whose stats could not be read, and the rows by inventory slot.
function GS.Worn()
    local D, rows, unread, bySlot = ns.GearScoreData, {}, {}, {}
    for _, slot in ipairs(SLOTS) do
        local id = GetInventoryItemID and GetInventoryItemID("player", slot)
        if id then
            local r = D and D.items[id]
            if not r then
                r = TooltipRow(slot)
                if r then
                    -- a weapon the list does not know: main hand counts as two-handed when the off hand is empty
                    if slot == 16 then r.s = (GetInventoryItemID("player", 17) and "MH") or "2H" end
                end
            end
            if r then rows[#rows + 1] = r bySlot[slot] = r else unread[#unread + 1] = id end
        end
    end
    return rows, unread, bySlot
end

--- The score. { mode, score (0 to 100), value, ceiling, noRaid (score of the best set without
--- raid drops), totals, ceilTotals, unread = item ids not counted }
function GS.Compute(mode)
    mode = (mode == "pve" or mode == "pvp") and mode or GS.Mode()
    local D = ns.GearScoreData
    local M = D and D.modes[mode]
    if not M then return nil end
    local rows, unread = GS.Worn()
    local v, t, _, parts = GS.Value(rows, mode)
    local target = GS.Target()
    local goal = GS.Goal(mode, target)
    local ceil = goal.ceiling
    local otherKey = target == "pre" and "raid" or "pre"
    local other = GS.Goal(mode, otherKey)
    return {
        mode = mode, label = M.label, why = M.why, target = target, otherTarget = otherKey,
        value = v, ceiling = ceil,
        -- against the pre-raid set the score can pass 100
        score = ceil > 0 and math.max(0, v / ceil * 100) or 0,
        otherScore = (other and other.ceiling > 0) and math.max(0, v / other.ceiling * 100) or 0,
        noRaid = M.ceiling > 0 and (M.pre and M.pre.ceiling or M.noRaid) / M.ceiling * 100 or 0,
        totals = t, ceilTotals = goal.totals, parts = parts, unread = unread,
    }
end

local PART_LABEL = {
    sp = "spell power", spHoly = "Holy spell power", hit = "hit", crit = "crit", spellCrit = "spell crit", meleeCrit = "melee crit",
    int = "Intellect", str = "Strength", agi = "Agility", sta = "Stamina", ap = "attack power", mp5 = "mana per 5", spi = "Spirit",
    haste = "haste", exp = "expertise", weapon = "weapon damage", effects = "set and trinket effects",
}
GS.PART_LABEL = PART_LABEL

--- Where your points come from, biggest first: { { key, label, points }, ... }
function GS.Parts(res)
    local out = {}
    for k, p in pairs(res and res.parts or {}) do
        if math.abs(p) >= 0.5 then out[#out + 1] = { key = k, label = PART_LABEL[k] or k, points = p } end
    end
    table.sort(out, function(a, b) return a.points > b.points end)
    return out
end

function GS.PartsLine(res, max)
    local bits = {}
    for i, p in ipairs(GS.Parts(res)) do
        if i > (max or 8) then break end
        bits[#bits + 1] = ("%s %.0f"):format(p.label, p.points)
    end
    return table.concat(bits, "   ")
end

local function Flat(bySlot, skip)
    local rows = {}
    for _, slot in ipairs(SLOTS) do
        if bySlot[slot] and slot ~= skip then rows[#rows + 1] = bySlot[slot] end
    end
    return rows
end

--- What putting item `id` into inventory slot `inv` would do to the score, everything counted:
--- caps, the weapon, and set bonuses broken or completed. Returns nil when the item is not in the
--- data, else { points = change in points, score = change in score, note = what happens to a set }.
function GS.Swap(inv, id, mode)
    mode = (mode == "pve" or mode == "pvp") and mode or GS.Mode()
    local D = ns.GearScoreData
    local new = D and D.items[id]
    local goal = GS.Goal(mode)
    if not (new and goal and inv) then return nil end
    local _, _, bySlot = GS.Worn()
    local before, _, countA = GS.Value(Flat(bySlot), mode)
    local after = {}
    for k, r in pairs(bySlot) do after[k] = r end
    after[inv] = new
    if new.s == "2H" then after[17] = nil end                                   -- a two-hander empties the off hand
    if new.s == "OH" and after[16] and after[16].s == "2H" then return nil end  -- no off hand beside a two-hander
    local v, _, countB = GS.Value(Flat(after), mode)
    local notes = {}
    for idx, set in ipairs(D.sets) do
        local a, b = countA[idx] or 0, countB[idx] or 0
        if a ~= b then
            for _, bonus in ipairs(set.bonuses) do
                if a >= bonus.n and b < bonus.n then notes[#notes + 1] = ("breaks the %d-piece %s bonus"):format(bonus.n, set.name)
                elseif b >= bonus.n and a < bonus.n then notes[#notes + 1] = ("completes the %d-piece %s bonus"):format(bonus.n, set.name) end
            end
        end
    end
    return { points = v - before, score = goal.ceiling > 0 and (v - before) / goal.ceiling * 100 or 0,
        note = #notes > 0 and table.concat(notes, ", ") or nil }
end

local INV_OF = { Head = 1, Neck = 2, Shoulders = 3, Chest = 5, Waist = 6, Legs = 7, Feet = 8, Wrists = 9, Hands = 10, Back = 15, Relic = 18 }
local SLOT_WORD = { [1] = "Head", [2] = "Neck", [3] = "Shoulders", [15] = "Back", [5] = "Chest", [9] = "Wrists", [10] = "Hands", [6] = "Waist",
    [7] = "Legs", [8] = "Feet", [11] = "Ring 1", [12] = "Ring 2", [13] = "Trinket 1", [14] = "Trinket 2", [16] = "Main hand", [17] = "Off hand", [18] = "Libram" }
local ORDER = { 1, 2, 3, 15, 5, 9, 10, 6, 7, 8, 11, 12, 13, 14, 16, 17, 18 }

--- The target set, slot by slot: { { inv, slot, id, name, worn, swap = GS.Swap result, raid } }.
--- A ring or trinket you already wear keeps its slot; the others go to the free slots.
function GS.Preview(mode)
    mode = (mode == "pve" or mode == "pvp") and mode or GS.Mode()
    local D, goal = ns.GearScoreData, GS.Goal(mode)
    if not goal then return {} end
    local wornAt = {}
    for _, slot in ipairs(SLOTS) do
        local id = GetInventoryItemID and GetInventoryItemID("player", slot)
        if id then wornAt[id] = slot end
    end
    local byInv, pairsLeft = {}, { Rings = {}, Trinkets = {} }
    for _, id in ipairs(goal.set) do
        local r = D.items[id]
        if r then
            if r.s == "Rings" or r.s == "Trinkets" then
                if wornAt[id] then byInv[wornAt[id]] = id else table.insert(pairsLeft[r.s], id) end
            elseif r.s == "2H" or r.s == "MH" then byInv[16] = id
            elseif r.s == "OH" then byInv[17] = id
            elseif INV_OF[r.s] then byInv[INV_OF[r.s]] = id end
        end
    end
    for kind, slots in pairs({ Rings = { 11, 12 }, Trinkets = { 13, 14 } }) do
        for _, inv in ipairs(slots) do
            if not byInv[inv] and #pairsLeft[kind] > 0 then byInv[inv] = table.remove(pairsLeft[kind], 1) end
        end
    end
    local out = {}
    for _, inv in ipairs(ORDER) do
        local id = byInv[inv]
        if id then
            local r = D.items[id]
            local worn = wornAt[id] ~= nil
            out[#out + 1] = { inv = inv, slot = SLOT_WORD[inv], id = id, name = r.n, worn = worn, raid = r.r == 1,
                swap = (not worn) and GS.Swap(inv, id, mode) or nil }
        end
    end
    return out
end

-- the stats worth a bar, in the order shown
GS.SHOW = {
    { "sp", "Spell power", "%d" }, { "hit", "Hit", "%.1f%%" }, { "crit", "Crit", "%.1f%%" },
    { "int", "Intellect", "%d" }, { "str", "Strength", "%d" }, { "sta", "Stamina", "%d" },
}

--- One line: your total of each main stat against the ceiling set's.
function GS.StatLine(res)
    local bits = {}
    for _, def in ipairs(GS.SHOW) do
        local k, mine, top = def[1], 0, 0
        if k == "sp" then
            mine = (res.totals.sp or 0) + (res.totals.spHoly or 0)
            top = (res.ceilTotals.sp or 0) + (res.ceilTotals.spHoly or 0)
        elseif k == "crit" then
            mine = (res.totals.crit or 0) + (res.totals.spellCrit or 0)
            top = (res.ceilTotals.crit or 0) + (res.ceilTotals.spellCrit or 0)
        else
            mine, top = res.totals[k] or 0, res.ceilTotals[k] or 0
        end
        if top > 0 or mine > 0 then
            bits[#bits + 1] = ("%s " .. def[3] .. " / " .. def[3]):format(def[2], mine, top)
        end
    end
    return table.concat(bits, "   ")
end

ns:RegisterModule("GearScore", {
    slash = {
        ["score"] = {
            desc = "gear score from 0 to 100, for PvE or PvP",
            usage = "/sb score [pve | pvp] [raid | pre]",
            run = function(args)
                local a = tostring(args or ""):lower()
                if a:find("pvp") then GS.SetMode("pvp") elseif a:find("pve") then GS.SetMode("pve") end
                if a:find("pre") then GS.SetTarget("pre") elseif a:find("raid") then GS.SetTarget("raid") end
                local res = GS.Compute()
                if not res then ns:Print("Gear score: no data loaded.") return end
                ns:Print(("Gear score, %s, against the %s: %.0f / 100 (%.0f of %.0f points). Against the %s: %.0f."):format(
                    res.label, GS.TARGETS[res.target].short, res.score, res.value, res.ceiling, GS.TARGETS[res.otherTarget].short, res.otherScore))
                ns:Print("You / target:  " .. GS.StatLine(res))
                ns:Print("Your points come from:  " .. GS.PartsLine(res, 10))
                if #res.unread > 0 then ns:Print(("%d worn piece(s) could not be read and count as 0."):format(#res.unread)) end
                if ns.Guide and ns.Guide.IsShown and ns.Guide:IsShown() and ns.Guide.Rebuild then ns.Guide:Rebuild() end
            end,
        },
    },
    dump = function()
        local res = GS.Compute()
        return { res and ("gear score %s %.1f"):format(res.mode, res.score) or "gear score: no data" }
    end,
})
