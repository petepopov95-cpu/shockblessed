-------------------------------------------------------------------------------
-- Shockblessed -- History.lua
--
-- Long-term records for one character, in the saved variable
-- ShockblessedHistory: fights, fight days, crafts, gear snapshots, gold days,
-- watched prices, recipes and a creature dictionary.
--
-- Each record is ONE delimited string ("412|1|1797986401|l|41.2|..."), not a
-- table: it is far smaller on disk and makes far fewer tables for the game
-- to load. `cols` in the file names the fields, so the file explains itself
-- and the outside converter never needs this source. The exact layout is in
-- the contract file history-format.md; columns may only be appended.
--
-- What a page needs (everything returns plain Lua values, never strings to
-- split yourself):
--
--   H.Rows(kind [, id])      decoded rows, oldest first. kind is "f" fights,
--                            "d" fight days, "c" crafts, "g" gear, "m" gold
--                            days, or "p" with an item id for price days.
--                            Fields carry the names in H.COLS; a field that
--                            is unknown is nil (0 means measured zero).
--                            The list is cached and shared: do not change it.
--   H.Get("n", creatureID)   { name, type, class }   or nil
--   H.Get("r", recipeSpell)  { out, yield, reagents = "id:qty,id:qty", name }
--   H.List(text)             "a,b;c,d" -> { {a, b}, {c, d} } as numbers
--   H.Items(text)            gear items -> { {slot, itemID, enchant, suffix, ilvl}, ... }
--   H.OnChange(fn)           fn(kind) after a row was added or replaced
--                            (not for the creature dictionary, which changes
--                            in fights). Redraw only while your page shows.
--   H.Day(t)                 UTC day number of a time; H.DayTime(day) back
--
--   Per-day series:
--     fights   ns.Fights.Days(place, groupKind)       (see Fights.lua)
--     gold     H.Rows("m")      { day, open, close, min, max, played_s }, copper
--     gear     H.Rows("g")      { at, ilvl_eq, bis, near, rated, preset, items, ... }
--     prices   H.Rows("p", id)  { day, last, low, high, qty, src, seen_at, span }
--              H.Watched()      the item ids being sampled (at most 40)
--              H.Pin(id, on)    pin or unpin an item (at most 10 pins)
--   Crafts:
--     H.Rows("c")               { at, recipe, times, qty, cost, sale_net, item, flags }
--     H.CraftProfit(row)        profit when made, profit if made today, info
--                               (either may be nil: a price was missing)
--     H.CraftSeries(item)       { {day, cost, sale_net, stale}, ... } from the
--                               watched prices, for a product of a known recipe
--
-- Writing (recorders only): H.Add, H.Replace, H.Set. Every value is checked
-- with ns.IsSecret first; a row with a hidden value is refused, not saved.
-------------------------------------------------------------------------------
local _, ns = ...

local H = {}
ns.History = H

local VERSION = 1

-- Field order per kind. Append only; never reorder or rename.
local COLS = {
    f = "seq|rev|at|end_src|combat_s|meter_s|pulls|epoch|sid|my_dmg|group_dmg|my_taken|deaths|mana_used|mana_max|place|inst|group|boss|kinds|count|nq|level|ilvl|sp|gear_seq|flags|enemies|spells|sname|zone|holy",
    d = "day|place|group_kind|fights|combat_s|my_dmg|dps_p25|dps_p50|dps_p75|dps_max|sp_p50",
    c = "seq|at|recipe|times|qty|cost|sale_net|price_at|price_src|flags|item",
    g = "seq|at|level|ilvl_eq|ilvl_all|bis|near|rated|preset|rules_ver|score|sp|hit|crit|int|items",
    m = "day|open|close|min|max|played_s",
    p = "day|last|low|high|qty|src|seen_at|span",
    r = "out|yield|reagents|name",
    n = "name|type|class",
}
H.COLS = COLS

-- fields that stay text when decoded; every other field becomes a number
local TEXT = {
    f = { end_src = 1, place = 1, boss = 1, nq = 1, flags = 1, enemies = 1, spells = 1, sname = 1, holy = 1 },
    d = { place = 1, group_kind = 1 },
    c = { price_src = 1, flags = 1 },
    g = { preset = 1, rules_ver = 1, items = 1 },
    m = {},
    p = { src = 1 },
    r = { reagents = 1, name = 1 },
    n = { name = 1, class = 1 },
}
local SEQ = { f = true, c = true, g = true }        -- kinds that number their rows
local KEYED = { r = true, n = true }                -- one row per id, not a list

-- how much stays in the game (the converter keeps everything)
local KEEP = { f = 2000, c = 1500, g = 500 }
local KEEP_DAYS = 730
local PRICE_ITEMS, PRICE_DAYS, PRICE_WEEKS = 40, 120, 104
local KEEP_N, KEEP_R = 1500, 200
H.KEEP = KEEP

local floor, find, sub = math.floor, string.find, string.sub

local NAMES = {}
for kind, text in pairs(COLS) do
    local list = {}
    for name in text:gmatch("[^|]+") do list[#list + 1] = name end
    NAMES[kind] = list
end

-------------------------------------------------------------------------------
-- The store
-------------------------------------------------------------------------------
local root
local cache, cacheP, cacheK = {}, {}, { r = {}, n = {} }
local listeners, quiet, dirtyKinds = {}, false, {}

local function NewStoreId()
    local chars, id = "abcdefghijklmnopqrstuvwxyz0123456789", ""
    for _ = 1, 4 do
        local i = math.random(1, #chars)
        id = id .. chars:sub(i, i)
    end
    return id .. "-" .. tostring(time())
end

local function Diag(key, text)
    if ns.Diag then ns:Diag(key, text) end
end

-- a fault in a recorder goes to the notebook, never to the screen
local function Safe(key, fn)
    return function(...)
        local ok, err = pcall(fn, ...)
        if not ok then Diag("history.error." .. key, tostring(err)) end
    end
end

-- The saved table, made ready. A file from a newer build (larger v, or
-- columns this build does not know) is left untouched: we then work on a
-- table that is never saved, so nothing in the newer file can be damaged.
local function Root()
    if root then return root end
    local h = rawget(_G, "ShockblessedHistory")
    if type(h) ~= "table" then
        h = {}
        ShockblessedHistory = h
    end
    local foreign = type(h.v) == "number" and h.v > VERSION
    if not foreign and type(h.cols) == "table" then
        for kind, text in pairs(COLS) do
            local have = h.cols[kind]
            if type(have) == "string" and have ~= text and text:sub(1, #have + 1) ~= have .. "|" then
                foreign = true
            end
        end
    end
    if foreign then
        H.readOnly = true
        Diag("history.version", "saved history is from a newer build (v " .. tostring(h.v) .. "); not written this session")
        h = {}
    end
    h.v = VERSION
    if type(h.store) ~= "string" then h.store = NewStoreId() end
    if type(h.seq) ~= "table" then h.seq = {} end
    for kind in pairs(SEQ) do h.seq[kind] = tonumber(h.seq[kind]) or 0 end
    h.epoch = tonumber(h.epoch) or 1
    h.cols = {}
    for kind, text in pairs(COLS) do
        h.cols[kind] = text
        if type(h[kind]) ~= "table" then h[kind] = {} end
    end
    if type(h.st) ~= "table" then h.st = {} end
    if type(h.char) ~= "table" then h.char = {} end
    root = h
    return root
end
H.Root = Root

-- who this file belongs to; filled once the game knows (at login)
local function StampChar()
    local c = Root().char
    local ok, name, realm = pcall(function() return UnitName("player"), GetRealmName() end)
    if ok then
        name, realm = ns.Plain(name), ns.Plain(realm)
        if type(name) == "string" then c.name = name end
        if type(realm) == "string" then c.realm = realm end
    end
    local okc, _, class = pcall(UnitClass, "player")
    class = okc and ns.Plain(class) or nil
    if type(class) == "string" then c.class = class end
    local okg, guid = pcall(UnitGUID, "player")
    guid = okg and ns.Plain(guid) or nil
    if type(guid) == "string" then c.guid = guid end
end

-- private working state that is saved with the file (the converter ignores it)
function H.State() return Root().st end

-------------------------------------------------------------------------------
-- Encode and decode
-------------------------------------------------------------------------------
local function Split(s, sep)
    local out, n, pos = {}, 0, 1
    while true do
        local a = find(s, sep, pos, true)
        n = n + 1
        if not a then
            out[n] = sub(s, pos)
            break
        end
        out[n] = sub(s, pos, a - 1)
        pos = a + 1
    end
    return out, n
end
H.Split = Split

-- a name made safe for a field: no separators, no control characters
function H.Clean(s)
    if type(s) ~= "string" or ns.IsSecret(s) then return nil end
    s = s:gsub("[|;,%c]", " "):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
    return s
end

local function Decode(kind, text)
    local row = {}
    if type(text) ~= "string" then return row end
    local parts = Split(text, "|")
    local names, isText = NAMES[kind], TEXT[kind]
    for i = 1, #names do
        local v = parts[i]
        if v ~= nil and v ~= "" then
            local name = names[i]
            if isText[name] then row[name] = v else row[name] = tonumber(v) end
        end
    end
    return row
end

-- returns the string, or nil and why
local function Encode(kind, fields)
    local names, out = NAMES[kind], {}
    for i = 1, #names do
        local v = fields[names[i]]
        if v == nil then
            out[i] = ""
        elseif ns.IsSecret(v) then
            return nil, "hidden value in " .. names[i]
        elseif type(v) == "number" then
            if v ~= v or v == math.huge or v == -math.huge then
                out[i] = ""
            elseif v == floor(v) then
                out[i] = ("%.0f"):format(v)
            else
                out[i] = ("%.1f"):format(v)
            end
        elseif type(v) == "string" then
            out[i] = (v:gsub("[|%c]", " "))
        else
            return nil, "bad type in " .. names[i]
        end
    end
    return table.concat(out, "|")
end

local function Changed(kind)
    if kind == "n" then return end                 -- learned in fights; nobody redraws for it
    if quiet then dirtyKinds[kind] = true return end
    for i = 1, #listeners do
        local ok, err = pcall(listeners[i], kind)
        if not ok then Diag("history.listener", tostring(err)) end
    end
end

function H.OnChange(fn)
    if type(fn) == "function" then listeners[#listeners + 1] = fn end
end

-- Many writes, one notice (migration, pruning).
function H.Quiet(on)
    quiet = on and true or false
    if not quiet then
        local kinds = dirtyKinds
        dirtyKinds = {}
        for kind in pairs(kinds) do Changed(kind) end
    end
end

local function RawList(kind, id)
    local h = Root()
    if kind == "p" then
        id = tonumber(id)
        if not id then return nil end
        if type(h.p[id]) ~= "table" then h.p[id] = {} end
        return h.p[id]
    end
    return h[kind]
end

local function CacheFor(kind, id)
    if kind == "p" then
        id = tonumber(id)
        local c = cacheP[id]
        if not c then
            c = {}
            local raw = Root().p[id]
            for i = 1, type(raw) == "table" and #raw or 0 do c[i] = Decode("p", raw[i]) end
            cacheP[id] = c
        end
        return c
    end
    local c = cache[kind]
    if not c then
        c = {}
        local raw = Root()[kind]
        for i = 1, #raw do c[i] = Decode(kind, raw[i]) end
        cache[kind] = c
    end
    return c
end

function H.Rows(kind, id)
    if KEYED[kind] or not COLS[kind] then return {} end
    if kind == "p" and not tonumber(id) then return {} end
    return CacheFor(kind, id)
end

function H.Count(kind, id)
    return #H.Rows(kind, id)
end

-- Appends a row. Returns its place in the list and the decoded row, or nil.
function H.Add(kind, fields, id)
    if KEYED[kind] or not COLS[kind] then return nil end
    local h = Root()
    local raw = RawList(kind, id)
    if not raw then return nil end
    if SEQ[kind] then fields.seq = h.seq[kind] + 1 end
    local text, why = Encode(kind, fields)
    if not text then
        Diag("history.reject", kind .. ": " .. tostring(why))
        return nil
    end
    if SEQ[kind] then h.seq[kind] = fields.seq end
    local list = CacheFor(kind, id)
    raw[#raw + 1] = text
    local row = Decode(kind, text)
    list[#raw] = row
    Changed(kind)
    return #raw, row
end

-- Rewrites the row at `index`. Returns the decoded row, or nil.
function H.Replace(kind, index, fields, id)
    if KEYED[kind] or not COLS[kind] then return nil end
    local raw = RawList(kind, id)
    if not (raw and raw[index]) then return nil end
    local text, why = Encode(kind, fields)
    if not text then
        Diag("history.reject", kind .. ": " .. tostring(why))
        return nil
    end
    local list = CacheFor(kind, id)
    if raw[index] == text then return list[index] end
    raw[index] = text
    local row = Decode(kind, text)
    list[index] = row
    Changed(kind)
    return row
end

-- Recipes and creatures: one row per id.
function H.Get(kind, id)
    if not KEYED[kind] then return nil end
    id = tonumber(id)
    if not id then return nil end
    local c = cacheK[kind]
    local row = c[id]
    if row == nil then
        local text = Root()[kind][id]
        row = text and Decode(kind, text) or false
        c[id] = row
    end
    return row or nil
end

function H.Set(kind, id, fields)
    if not KEYED[kind] then return nil end
    id = tonumber(id)
    if not id or ns.IsSecret(id) then return nil end
    local text, why = Encode(kind, fields)
    if not text then
        Diag("history.reject", kind .. ": " .. tostring(why))
        return nil
    end
    local store = Root()[kind]
    if store[id] == text then return H.Get(kind, id) end
    store[id] = text
    cacheK[kind][id] = Decode(kind, text)
    Changed(kind)
    return cacheK[kind][id]
end

-- "a,b;c,d" -> { {a, b}, {c, d} }; an empty part is nil
function H.List(text, inner)
    local out = {}
    if type(text) ~= "string" or text == "" then return out end
    for _, entry in ipairs(Split(text, ";")) do
        if entry ~= "" then
            local parts, n = Split(entry, inner or ",")
            local e = {}
            for i = 1, n do e[i] = tonumber(parts[i]) end
            out[#out + 1] = e
        end
    end
    return out
end

function H.Items(text)
    return H.List(text, ":")
end

function H.Day(t)
    return floor((t or time()) / 86400)
end
function H.DayTime(day)
    return day * 86400
end

-------------------------------------------------------------------------------
-- Retention. Once per login, out of combat. Each list is rebuilt in one pass.
-------------------------------------------------------------------------------
local beforePrune = {}
function H.BeforePrune(fn) beforePrune[#beforePrune + 1] = fn end

local function Tail(kind, keep)
    local raw = Root()[kind]
    local n = #raw
    if n <= keep then return 0 end
    local out, from = {}, n - keep
    for i = from + 1, n do out[i - from] = raw[i] end
    Root()[kind] = out
    cache[kind] = nil
    return from
end

local function DropOldDays(kind, minDay)
    local raw = Root()[kind]
    local out, dropped = {}, 0
    for i = 1, #raw do
        local day = tonumber(raw[i]:match("^(%d+)|"))
        if day and day < minDay then dropped = dropped + 1 else out[#out + 1] = raw[i] end
    end
    if dropped > 0 then
        Root()[kind] = out
        cache[kind] = nil
    end
    return dropped
end

local function Median(list)
    table.sort(list)
    local n = #list
    if n == 0 then return nil end
    if n % 2 == 1 then return list[(n + 1) / 2] end
    return (list[n / 2] + list[n / 2 + 1]) / 2
end
H.Median = Median

-- Price days older than PRICE_DAYS become one row a week; weeks older than
-- PRICE_WEEKS go. Returns how many rows went.
local function FoldPrices(id, today)
    local rows = H.Rows("p", id)
    local out, weeks, order, dropped = {}, {}, {}, 0
    for _, r in ipairs(rows) do
        local day = r.day or 0
        if (r.span or 1) >= 7 then
            if day >= today - PRICE_WEEKS * 7 then out[#out + 1] = r else dropped = dropped + 1 end
        elseif day < today - PRICE_DAYS then
            local w = floor(day / 7) * 7
            if not weeks[w] then
                weeks[w] = {}
                order[#order + 1] = w
            end
            table.insert(weeks[w], r)
        else
            out[#out + 1] = r
        end
    end
    if #order == 0 and dropped == 0 then return 0 end
    local folded = {}
    for _, w in ipairs(order) do
        local lasts, low, high, lastRow = {}, nil, nil, nil
        for _, r in ipairs(weeks[w]) do
            if r.last then lasts[#lasts + 1] = r.last end
            local lo, hi = r.low or r.last, r.high or r.last
            if lo and (not low or lo < low) then low = lo end
            if hi and (not high or hi > high) then high = hi end
            lastRow = r
        end
        local med = Median(lasts)
        dropped = dropped + #weeks[w] - 1
        if w >= today - PRICE_WEEKS * 7 then
            folded[#folded + 1] = { day = w, last = med and floor(med + 0.5) or nil, low = low, high = high,
                qty = lastRow.qty, src = lastRow.src, seen_at = lastRow.seen_at, span = 7 }
        else
            dropped = dropped + 1
        end
    end
    for _, r in ipairs(out) do folded[#folded + 1] = r end
    table.sort(folded, function(a, b) return (a.day or 0) < (b.day or 0) end)
    local raw = {}
    for _, r in ipairs(folded) do
        local text = Encode("p", r)
        if text then raw[#raw + 1] = text end
    end
    Root().p[id] = raw
    cacheP[id] = nil
    return dropped
end

-- keep the ids in `used` first, then others, up to `keep`. `used` is a
-- function, so the rows are only walked when something has to go.
local function TrimKeyed(kind, keep, used)
    local store = Root()[kind]
    local n = 0
    for _ in pairs(store) do n = n + 1 end
    if n <= keep then return 0 end
    used = used()
    local out, kept = {}, 0
    for id, text in pairs(store) do
        if used[id] and kept < keep then
            out[id] = text
            kept = kept + 1
        end
    end
    for id, text in pairs(store) do
        if kept >= keep then break end
        if not out[id] then
            out[id] = text
            kept = kept + 1
        end
    end
    Root()[kind] = out
    cacheK[kind] = {}
    return n - kept
end

local pruned
function H.Prune(force)
    if (pruned and not force) or H.readOnly then return end
    if InCombatLockdown() then return end
    pruned = true
    H.Quiet(true)
    local ok, err = pcall(function()
        for _, fn in ipairs(beforePrune) do
            local okb, e = pcall(fn)
            if not okb then Diag("history.prune", "before: " .. tostring(e)) end
        end
        local today = H.Day()
        local gone = {}
        for kind, keep in pairs(KEEP) do gone[kind] = Tail(kind, keep) end
        gone.d = DropOldDays("d", today - KEEP_DAYS)
        gone.m = DropOldDays("m", today - KEEP_DAYS)

        -- prices: unwatched items go first when there are too many
        local watched, ids = {}, {}
        for _, id in ipairs(H.Watched()) do watched[id] = true end
        for id in pairs(Root().p) do ids[#ids + 1] = id end
        if #ids > PRICE_ITEMS then
            table.sort(ids, function(a, b)
                if (watched[a] and 1 or 0) ~= (watched[b] and 1 or 0) then return watched[a] ~= nil end
                local ra, rb = Root().p[a], Root().p[b]
                return (tonumber((ra[#ra] or ""):match("^(%d+)")) or 0) > (tonumber((rb[#rb] or ""):match("^(%d+)")) or 0)
            end)
            for i = PRICE_ITEMS + 1, #ids do
                Root().p[ids[i]] = nil
                cacheP[ids[i]] = nil
            end
        end
        gone.p = 0
        for id in pairs(Root().p) do gone.p = gone.p + FoldPrices(id, today) end

        -- the dictionaries: keep what the kept rows still point at
        gone.n = TrimKeyed("n", KEEP_N, function()
            local used = {}
            for _, row in ipairs(H.Rows("f")) do
                for _, e in ipairs(H.List(row.enemies)) do if e[1] then used[e[1]] = true end end
                local b = row.boss and tonumber(row.boss:match("^c(%d+)"))
                if b then used[b] = true end
            end
            return used
        end)
        gone.r = TrimKeyed("r", KEEP_R, function()
            local used = {}
            for _, row in ipairs(H.Rows("c")) do if row.recipe then used[row.recipe] = true end end
            return used
        end)

        local parts = {}
        for _, kind in ipairs({ "f", "d", "c", "g", "m", "p", "n", "r" }) do
            if (gone[kind] or 0) > 0 then parts[#parts + 1] = kind .. "-" .. gone[kind] end
        end
        if #parts > 0 then Diag("history.prune", table.concat(parts, " ")) end
    end)
    if not ok then Diag("history.prune", "failed: " .. tostring(err)) end
    H.Quiet(false)
end

-------------------------------------------------------------------------------
-- Item level and gear snapshots
-------------------------------------------------------------------------------
local GEAR_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }   -- no shirt, no tabard

local function LinkLevel(link)
    local fn = (C_Item and C_Item.GetDetailedItemLevelInfo) or rawget(_G, "GetDetailedItemLevelInfo")
    if not (fn and link) then return nil end
    local ok, lvl = pcall(fn, link)
    lvl = ok and ns.Plain(lvl) or nil
    return type(lvl) == "number" and lvl > 0 and lvl or nil
end

-- "slot:itemID:enchant:suffix:ilvl;..." and the plain average over worn slots
local function WornItems()
    local parts, sum, n = {}, 0, 0
    for _, slot in ipairs(GEAR_SLOTS) do
        local ok, link = pcall(GetInventoryItemLink, "player", slot)
        link = ok and ns.Plain(link) or nil
        if type(link) == "string" then
            local id, enchant, suffix = link:match("item:(%d+):(%-?%d*):%-?%d*:%-?%d*:%-?%d*:%-?%d*:(%-?%d*)")
            if not id then id = link:match("item:(%d+)") end
            if id then
                local lvl = LinkLevel(link)
                if lvl then sum, n = sum + lvl, n + 1 end
                parts[#parts + 1] = ("%d:%s:%s:%s:%s"):format(slot, id,
                    (enchant and enchant ~= "" and enchant ~= "0") and enchant or "",
                    (suffix and suffix ~= "" and suffix ~= "0") and suffix or "",
                    lvl and ("%.0f"):format(lvl) or "")
            end
        end
    end
    return table.concat(parts, ";"), (n > 0 and sum / n or nil)
end

-- equipped item level, item level with bags; the game's own number when it
-- has one, else the plain average of the worn slots
function H.ItemLevel()
    local eq, all
    local fn = rawget(_G, "GetAverageItemLevel")
    if fn then
        local ok, a, b = pcall(fn)
        if ok then
            a, b = ns.Plain(a), ns.Plain(b)
            if type(a) == "number" and a > 0 then all = a end
            if type(b) == "number" and b > 0 then eq = b end
        end
    end
    if not eq then
        local _, avg = WornItems()
        eq = avg or all
    end
    return eq, all
end

local function Round1(v)
    return type(v) == "number" and floor(v * 10 + 0.5) / 10 or nil
end

local gearToken, gearWroteAt, gearRowUsed = 0, nil, true

-- the newest gear row's number, for a fight row to point at
function H.GearSeq()
    local rows = H.Rows("g")
    local last = rows[#rows]
    gearRowUsed = true
    return last and last.seq or nil
end

local function GearSnapshot()
    if H.readOnly then return end
    local items = WornItems()
    if items == "" then return end                 -- item links not ready yet
    local level = ns.Plain(UnitLevel("player"))
    local eq, all = H.ItemLevel()
    local f = { at = time(), level = type(level) == "number" and level or nil,
        ilvl_eq = Round1(eq), ilvl_all = Round1(all), items = items }
    pcall(function()
        local S = ns.Sheet
        if S and S.Counts and S.Compute then
            local n = S.Counts((S.Compute()))
            if type(n) == "table" then f.bis, f.near, f.rated = tonumber(n.bis), tonumber(n.near), tonumber(n.total) end
        end
    end)
    pcall(function()
        if ns.GearPresets and ns.GearPresets.Current then f.preset = H.Clean(tostring(ns.GearPresets.Current())) end
        local gd = ns.GearData
        local ver = gd and (gd.updated or gd.version)
        if ver then f.rules_ver = H.Clean(tostring(ver)) end
    end)
    pcall(function()
        local s = ns.StatDash and ns.StatDash.Read and ns.StatDash.Read()
        if type(s) == "table" then
            f.sp = type(s.sp) == "number" and floor(s.sp + 0.5) or nil
            f.hit, f.crit = Round1(s.hit), Round1(s.scrit)
            f.int = type(s.int) == "number" and floor(s.int + 0.5) or nil
        end
    end)
    local rows = H.Rows("g")
    local last = rows[#rows]
    if last and last.items == f.items and last.level == f.level and last.bis == f.bis
        and last.near == f.near and last.preset == f.preset then
        return                                      -- nothing changed: a trinket swapped back, a reload
    end
    -- at most one new row per ten minutes: the row just written is rewritten
    -- to the final state, unless a fight already points at it
    if last and gearWroteAt and (GetTime() - gearWroteAt) < 600 and not gearRowUsed then
        f.seq = last.seq
        H.Replace("g", #rows, f)
        return
    end
    if H.Add("g", f) then
        gearWroteAt, gearRowUsed = GetTime(), false
    end
end

-- ten seconds after the last equipment change, and never in combat
local function GearChanged(delay)
    gearToken = gearToken + 1
    local my = gearToken
    C_Timer.After(delay or 10, function()
        if my ~= gearToken then return end
        ns:AfterCombat("history.gear", function()
            local ok, err = pcall(GearSnapshot)
            if not ok then Diag("history.gear", tostring(err)) end
        end)
    end)
end

-------------------------------------------------------------------------------
-- Gold held, one row per UTC day
-------------------------------------------------------------------------------
local goldClock, goldLo, goldHi, goldQueued

local function GoldWrite(login)
    goldQueued = false
    if H.readOnly then return end
    local ok, money = pcall(GetMoney)
    money = ok and ns.Plain(money) or nil
    if type(money) ~= "number" then return end
    local now = GetTime()
    local add = goldClock and math.max(0, now - goldClock) or 0
    goldClock = now
    local lo = math.min(goldLo or money, money)
    local hi = math.max(goldHi or money, money)
    goldLo, goldHi = nil, nil
    local day = H.Day()
    local rows = H.Rows("m")
    local last = rows[#rows]
    if last and last.day == day then
        H.Replace("m", #rows, { day = day, open = last.open or money, close = money,
            min = math.min(last.min or lo, lo), max = math.max(last.max or hi, hi),
            played_s = floor((last.played_s or 0) + add + 0.5) })
    elseif not last or (last.day or 0) < day then
        -- a day that turned while playing opens where the last one closed
        local open = (not login and last and last.close) or money
        H.Add("m", { day = day, open = open, close = money, min = math.min(open, lo), max = math.max(open, hi),
            played_s = floor(add + 0.5) })
    end
end

-- looting fires this many times: note the extremes now, write once
local function GoldEvent()
    local ok, money = pcall(GetMoney)
    money = ok and ns.Plain(money) or nil
    if type(money) == "number" then
        goldLo = math.min(goldLo or money, money)
        goldHi = math.max(goldHi or money, money)
    end
    if goldQueued then return end
    goldQueued = true
    C_Timer.After(2, Safe("gold", function() GoldWrite(false) end))
end

-------------------------------------------------------------------------------
-- Watched prices
-------------------------------------------------------------------------------
local function StaticCrafts()
    local out = {}
    local prof = ns.GuideData and ns.GuideData.professions
    for _, t in ipairs((prof and prof.timers) or {}) do
        for _, c in ipairs(t.crafts or {}) do out[#out + 1] = c end
    end
    return out
end

local function ParseReagents(text)
    local out = {}
    for id, qty in (text or ""):gmatch("(%d+):(%d+)") do out[#out + 1] = { tonumber(id), tonumber(qty) } end
    return out
end

-- the item ids sampled: the gold goal, cooldown crafts, pins, then what was
-- crafted in the last 60 days; never more than PRICE_ITEMS
function H.Watched()
    local list, seen = {}, {}
    local function add(id)
        id = tonumber(id)
        if id and id > 0 and not seen[id] and #list < PRICE_ITEMS then
            seen[id] = true
            list[#list + 1] = id
        end
    end
    pcall(function() add(ns.GoldData.Goal().id) end)
    pcall(function()
        for _, c in ipairs(StaticCrafts()) do
            add(c.out)
            for _, r in ipairs(c.reagents or {}) do add(r[1]) end
        end
    end)
    local pins = {}
    for id in pairs(type(Root().st.pins) == "table" and Root().st.pins or {}) do pins[#pins + 1] = id end
    table.sort(pins)
    for _, id in ipairs(pins) do add(id) end
    local since = time() - 60 * 86400
    local rows = H.Rows("c")
    for i = #rows, 1, -1 do
        local row = rows[i]
        if (row.at or 0) < since then break end
        add(row.item)
        local rec = row.recipe and H.Get("r", row.recipe)
        for _, r in ipairs(ParseReagents(rec and rec.reagents)) do add(r[1]) end
    end
    return list
end

function H.Pin(id, on)
    id = tonumber(id)
    if not id then return false end
    local st = Root().st
    st.pins = type(st.pins) == "table" and st.pins or {}
    if not on then
        st.pins[id] = nil
        return true
    end
    local n = 0
    for _ in pairs(st.pins) do n = n + 1 end
    if n >= 10 and not st.pins[id] then return false end
    st.pins[id] = true
    return true
end

-- Stores a price only for the day its source saw it. Yesterday's price is
-- never written again as if it were new.
function H.SamplePrices()
    if H.readOnly or InCombatLockdown() then return 0 end
    local FG = ns.FG
    if not (FG and FG.Quote) then return 0 end
    local wrote, today, now = 0, H.Day(), time()
    H.Quiet(true)
    for _, id in ipairs(H.Watched()) do
        local ok, copper, src, age, info = pcall(FG.Quote, id)
        if ok and type(copper) == "number" and type(age) == "number" and not (info and info.gone) then
            local seenAt, day = now - age, H.Day(now - age)
            if info and info.days then                -- Auctionator only knows whole days
                day = today - info.days
                seenAt = info.days == 0 and now or H.DayTime(day)
            end
            local rows = H.Rows("p", id)
            local last = rows[#rows]
            local s = src == "fg" and "f" or "a"
            local qty = info and type(info.qty) == "number" and info.qty or nil
            if last and (last.span or 1) < 7 and last.day == day then
                if last.last ~= copper or (s == "f" and last.seen_at ~= floor(seenAt)) then
                    H.Replace("p", #rows, { day = day, last = copper, low = math.min(last.low or copper, copper),
                        high = math.max(last.high or copper, copper), qty = qty, src = s, seen_at = floor(seenAt), span = 1 }, id)
                    wrote = wrote + 1
                end
            elseif not last or (last.day or 0) < day then
                H.Add("p", { day = day, last = copper, low = copper, high = copper, qty = qty, src = s,
                    seen_at = floor(seenAt), span = 1 }, id)
                wrote = wrote + 1
            end
        end
    end
    H.Quiet(false)
    return wrote
end

local priceToken = 0
local function SampleSoon(delay)
    priceToken = priceToken + 1
    local my = priceToken
    C_Timer.After(delay, function()
        if my ~= priceToken then return end
        ns:AfterCombat("history.prices", function()
            local ok, err = pcall(H.SamplePrices)
            if not ok then Diag("history.prices", tostring(err)) end
        end)
    end)
end

-------------------------------------------------------------------------------
-- Crafts
-------------------------------------------------------------------------------
local notRecipe = {}

-- What a recipe makes and needs: { out, yield, reagents = { {id, qty} }, name }.
-- From what we stored, the game's recipe data when this client has it, or
-- the cooldown crafts in the guide (matched by the item made).
local function RecipeInfo(spellID, itemID)
    local rec = spellID and H.Get("r", spellID)
    if rec and rec.out then
        return { out = rec.out, yield = rec.yield or 1, reagents = ParseReagents(rec.reagents), name = rec.name }
    end
    local TS = rawget(_G, "C_TradeSkillUI")
    if spellID and not notRecipe[spellID] and type(TS) == "table" and type(TS.GetRecipeSchematic) == "function" then
        local ok, s = pcall(TS.GetRecipeSchematic, spellID, false)
        if ok and type(s) == "table" and not ns.IsSecret(s) then
            local info
            pcall(function()
                local out = ns.Plain(s.outputItemID)
                if type(out) ~= "number" then return end
                local reagents = {}
                for _, slot in ipairs(s.reagentSlotSchematics or {}) do
                    local first = slot.reagents and slot.reagents[1]
                    local id, qty = first and ns.Plain(first.itemID), ns.Plain(slot.quantityRequired)
                    if type(id) == "number" and type(qty) == "number" and qty > 0 then reagents[#reagents + 1] = { id, qty } end
                end
                info = { out = out, yield = tonumber(ns.Plain(s.quantityMin)) or 1, reagents = reagents,
                    name = H.Clean(ns.Plain(s.name)) }
            end)
            if info then return info end
        end
        notRecipe[spellID] = true
    end
    if itemID then
        for _, c in ipairs(StaticCrafts()) do
            if c.out == itemID then
                return { out = c.out, yield = 1, reagents = c.reagents or {}, name = H.Clean(c.name), static = true }
            end
        end
    end
    return nil
end

-- copper for one unit of a reagent: the cheaper of the auction price and a
-- vendor the player has visited. Second value: true when the auction price
-- used was gone or older than three days.
local function ReagentPrice(id)
    local FG = ns.FG
    if not FG then return nil end
    local copper, _, age, info = FG.Quote(id)
    local stale = copper ~= nil and (age == nil or age > 3 * 86400 or (info and info.gone) or false)
    local vendor = FG.VendorPrice and FG.VendorPrice(id)
    if vendor and (not copper or vendor <= copper) then return vendor, false end
    return copper, stale
end

-- cost of ONE craft and what its product sells for, at today's prices
local function CraftMoney(info, qty)
    local out = { stale = false }
    local FG = ns.FG
    if not (FG and info) then return out end
    local cost, known = 0, #(info.reagents or {}) > 0
    for _, r in ipairs(info.reagents or {}) do
        local p, stale = ReagentPrice(r[1])
        if p then
            cost = cost + p * (r[2] or 1)
            if stale then out.stale = true end
        else
            known = false
        end
    end
    if known then out.cost = floor(cost + 0.5) end
    local price, src, age, pinfo = FG.Quote(info.out)
    if price then
        out.price, out.src = price, (src == "fg" and "f" or "a")
        if age == nil or age > 3 * 86400 or (pinfo and pinfo.gone) then out.stale = true end
        out.sale = floor(price * (qty or info.yield or 1) * 0.95)
    end
    return out
end

local lastCraft          -- { index, t, item, recipe } of the batch still open
local lastCast           -- { id, t, handled }
local craftEvent = false -- does TRADE_SKILL_ITEM_CRAFTED_RESULT exist here

local function RecordCraft(itemID, qty, spellID, info, estimated)
    if H.readOnly then return end
    local now = GetTime()
    local money = CraftMoney(info, qty)
    local flags = (estimated and "e" or "") .. (money.stale and "s" or "")
    local rows = H.Rows("c")
    if lastCraft and lastCraft.item == itemID and lastCraft.recipe == spellID and (now - lastCraft.t) <= 5
        and rows[lastCraft.index] then
        local old = rows[lastCraft.index]
        local f = {}
        for k, v in pairs(old) do f[k] = v end
        f.times = (old.times or 1) + 1
        f.qty = (old.qty or 0) + qty
        f.cost = (old.cost and money.cost) and (old.cost + money.cost) or nil
        f.sale_net = (old.sale_net and money.sale) and (old.sale_net + money.sale) or nil
        local fl = old.flags or ""
        for ch in flags:gmatch(".") do if not fl:find(ch, 1, true) then fl = fl .. ch end end
        f.flags = fl
        H.Replace("c", lastCraft.index, f)
        lastCraft.t = now
    else
        local index = H.Add("c", { at = time(), recipe = spellID, times = 1, qty = qty, cost = money.cost,
            sale_net = money.sale, price_at = money.price, price_src = money.src, flags = flags, item = itemID })
        lastCraft = index and { index = index, t = now, item = itemID, recipe = spellID } or nil
    end
    if spellID and info and info.out and not H.Get("r", spellID) then
        local parts = {}
        for _, r in ipairs(info.reagents or {}) do parts[#parts + 1] = ("%d:%d"):format(r[1], r[2] or 1) end
        local name = info.name
        if not name and C_Spell and C_Spell.GetSpellName then
            local ok, n = pcall(C_Spell.GetSpellName, spellID)
            name = ok and H.Clean(ns.Plain(n)) or nil
        end
        H.Set("r", spellID, { out = info.out, yield = info.yield or 1, reagents = table.concat(parts, ","), name = name })
    end
    SampleSoon(3)
end

-- the game's own craft result: a table on newer clients, plain values on older
local function OnCraftResult(_, a, b)
    local itemID, qty
    if type(a) == "table" and not ns.IsSecret(a) then
        local ok = pcall(function() itemID, qty = ns.Plain(a.itemID), ns.Plain(a.quantity) end)
        if not ok then return end
    else
        itemID, qty = ns.Plain(a), ns.Plain(b)
    end
    if type(itemID) ~= "number" then return end
    qty = type(qty) == "number" and qty > 0 and qty or 1
    local spellID
    if lastCast and (GetTime() - lastCast.t) <= 5 then
        spellID = lastCast.id
        lastCast.handled = true
    end
    local info = RecipeInfo(spellID, itemID)
    if info and info.out and info.out ~= itemID then return end   -- a side result, not the recipe's product
    Diag("craft.event", ("item %s x%s spell %s"):format(tostring(itemID), tostring(qty), tostring(spellID)))
    RecordCraft(itemID, qty, spellID, info, false)
end

-- No craft event on this client (or it stayed silent): a finished cast of a
-- recipe we know counts as one craft with the usual yield, marked estimated.
local function OnCast(_, unit, _, spellID)
    if unit ~= "player" or ns.IsSecret(spellID) or type(spellID) ~= "number" then return end
    if InCombatLockdown() then return end
    local cast = { id = spellID, t = GetTime() }
    lastCast = cast
    if H.readOnly then return end
    C_Timer.After(craftEvent and 1.5 or 0.3, Safe("estimate", function()
        if cast.handled then return end
        local ok, info = pcall(RecipeInfo, spellID, nil)
        if not ok or not info or not info.out then return end
        cast.handled = true
        Diag("craft.estimate", ("spell %s item %s"):format(tostring(spellID), tostring(info.out)))
        RecordCraft(info.out, info.yield or 1, spellID, info, true)
    end))
end

-- profit when it was made (stored), profit if made today (from today's
-- prices), and { cost, sale, stale } for today. Estimated: the auction cut is
-- taken off, deposits and undercutting are not.
function H.CraftProfit(row)
    if type(row) ~= "table" then return nil end
    local was = (row.sale_net and row.cost) and (row.sale_net - row.cost) or nil
    local info = RecipeInfo(row.recipe, row.item)
    local today
    local money = CraftMoney(info, 1)
    local times, qty = row.times or 1, row.qty or 1
    if money.cost and money.price then
        money.cost = money.cost * times
        money.sale = floor(money.price * qty * 0.95)
        today = money.sale - money.cost
    end
    return was, today, money
end

-- cost and sale value per day for one craft of the recipe that makes `item`,
-- from the watched price rows. A price up to three days old is used and
-- marked stale; a day with any price missing is left out.
function H.CraftSeries(item)
    local out = {}
    item = tonumber(item)
    local info
    for id, _ in pairs(Root().r) do
        local rec = H.Get("r", id)
        if rec and rec.out == item then info = RecipeInfo(id, item) break end
    end
    info = info or RecipeInfo(nil, item)
    if not info then return out end
    local function at(id, day)
        local rows = H.Rows("p", id)
        for i = #rows, 1, -1 do
            local r = rows[i]
            if (r.day or 0) <= day then
                if day - r.day <= 3 or ((r.span or 1) >= 7 and day - r.day < 7) then return r.last, r.day ~= day end
                return nil
            end
        end
    end
    for _, r in ipairs(H.Rows("p", item)) do
        local day, cost, stale, ok = r.day, 0, false, r.last ~= nil
        for _, re in ipairs(info.reagents or {}) do
            local p, old = at(re[1], day)
            local vendor = ns.FG and ns.FG.VendorPrice and ns.FG.VendorPrice(re[1])
            if vendor and (not p or vendor <= p) then p, old = vendor, false end
            if p then
                cost = cost + p * (re[2] or 1)
                stale = stale or old
            else
                ok = false
            end
        end
        if ok and #(info.reagents or {}) > 0 then
            out[#out + 1] = { day = day, cost = floor(cost + 0.5), sale_net = floor(r.last * (info.yield or 1) * 0.95), stale = stale }
        end
    end
    return out
end

-------------------------------------------------------------------------------
-- Module
-------------------------------------------------------------------------------
local function Sizes()
    local h, parts, bytes = Root(), {}, 0
    for _, kind in ipairs({ "f", "d", "c", "g", "m" }) do
        local n = #h[kind]
        for i = 1, n do bytes = bytes + #h[kind][i] end
        parts[#parts + 1] = ("%s %d"):format(({ f = "fights", d = "fight days", c = "crafts", g = "gear", m = "gold days" })[kind], n)
    end
    local items, prices = 0, 0
    for _, list in pairs(h.p) do
        items = items + 1
        prices = prices + #list
        for i = 1, #list do bytes = bytes + #list[i] end
    end
    local creatures, recipes = 0, 0
    for _, text in pairs(h.n) do creatures = creatures + 1; bytes = bytes + #text end
    for _, text in pairs(h.r) do recipes = recipes + 1; bytes = bytes + #text end
    parts[#parts + 1] = ("prices %d for %d items"):format(prices, items)
    parts[#parts + 1] = ("creatures %d"):format(creatures)
    parts[#parts + 1] = ("recipes %d"):format(recipes)
    return table.concat(parts, ", "), bytes
end

local loggedIn
ns:RegisterModule("History", {
    onInit = function() Root() end,
    events = {
        PLAYER_ENTERING_WORLD = Safe("login", function()
            if loggedIn then return end
            loggedIn = true
            Root()
            StampChar()
            goldClock = GetTime()
            GoldWrite(true)
            GearChanged(10)
            SampleSoon(20)
            C_Timer.After(45, function() ns:AfterCombat("history.prune", function() H.Prune() end) end)
        end),
        PLAYER_MONEY = Safe("gold", GoldEvent),
        PLAYER_LOGOUT = function() pcall(GoldWrite, false) end,
        PLAYER_EQUIPMENT_CHANGED = function() GearChanged(10) end,
        AUCTION_HOUSE_CLOSED = function() SampleSoon(3) end,
        UNIT_SPELLCAST_SUCCEEDED = Safe("cast", OnCast),
    },
    slash = {
        history = {
            desc = "what the long-term records hold",
            usage = "/sb history",
            run = function()
                local text, bytes = Sizes()
                ns:Print(("History: %s. About %d KB. Saved when you log out or reload."):format(text, math.ceil(bytes / 1024)))
            end,
        },
    },
    dump = function()
        local text, bytes = Sizes()
        local h = Root()
        return { ("store %s v%s epoch %s mig %s%s: %s, %d bytes"):format(tostring(h.store), tostring(h.v), tostring(h.epoch),
            tostring(h.mig), H.readOnly and " READ ONLY (newer file)" or "", text, bytes),
            "craft event " .. (craftEvent and "present" or "missing: crafts are estimated from casts") }
    end,
})
craftEvent = ns:On("TRADE_SKILL_ITEM_CRAFTED_RESULT", Safe("craft", OnCraftResult)) and true or false
