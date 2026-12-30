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
    local v = fx
    for _, k in ipairs(STATS) do v = v + Tier(t[k], M.weights[k]) end
    if weapon then
        v = v + weapon.wdps * M.wdps + ((weapon.speed or D.speedRef) - D.speedRef) * M.speed
        if weapon.s == "MH" then v = v - M.oneHand end
    end
    return v, t, count, fx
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

--- What you wear: rows, and the names of pieces whose stats could not be read.
function GS.Worn()
    local D, rows, unread = ns.GearScoreData, {}, {}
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
            if r then rows[#rows + 1] = r else unread[#unread + 1] = id end
        end
    end
    return rows, unread
end

--- The score. { mode, score (0 to 100), value, ceiling, noRaid (score of the best set without
--- raid drops), totals, ceilTotals, unread = item ids not counted }
function GS.Compute(mode)
    mode = (mode == "pve" or mode == "pvp") and mode or GS.Mode()
    local D = ns.GearScoreData
    local M = D and D.modes[mode]
    if not M then return nil end
    local rows, unread = GS.Worn()
    local v, t = GS.Value(rows, mode)
    local ceil = M.ceiling
    return {
        mode = mode, label = M.label, why = M.why,
        value = v, ceiling = ceil,
        score = ceil > 0 and math.max(0, math.min(100, v / ceil * 100)) or 0,
        noRaid = ceil > 0 and M.noRaid / ceil * 100 or 0,
        totals = t, ceilTotals = M.totals, unread = unread,
    }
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
            usage = "/sb score [pve | pvp]",
            run = function(args)
                local a = tostring(args or ""):lower()
                if a:find("pvp") then GS.SetMode("pvp") elseif a:find("pve") then GS.SetMode("pve") end
                local res = GS.Compute()
                if not res then ns:Print("Gear score: no data loaded.") return end
                ns:Print(("Gear score, %s: %.0f / 100 (%.0f of %.0f points; best set without raid drops = %.0f)."):format(
                    res.label, res.score, res.value, res.ceiling, res.noRaid))
                ns:Print(GS.StatLine(res))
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
