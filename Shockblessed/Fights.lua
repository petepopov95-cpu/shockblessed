-------------------------------------------------------------------------------
-- Shockblessed -- Fights.lua
--
-- The fight recorder and the after-fight report.
--
-- Nothing is counted by us: the combat log is closed to addons. Damage comes
-- from the game's own meter (C_DamageMeter), read after combat when its
-- values are plain again. Our own part is the time spent in combat, the
-- place, and how many enemies we could see.
--
-- One row per session of the game's meter, named by (epoch, session id).
-- A session that grows (the game kept it open over a second pull) REPLACES
-- its row and raises `rev`; its damage is never added a second time.
-- Damage per second is always: my damage / my own seconds in combat.
--
-- What a page needs:
--
--   ns.History.Rows("f")     the fight rows, oldest first (fields: see
--                            History.COLS.f; nil means unknown)
--   F.DPS(row)               damage per second, or nil
--   F.Usual(row)             the comparison for a row:
--                              { n, usual, pct, band, tone, best, level, label, reason }
--                            n = similar earlier fights found; usual / pct /
--                            band / tone are set from 5 fights up; tone is
--                            "good" | "flat" | "warn"; reason says why a row
--                            is not compared ("loose", "died", "short",
--                            "dummy", "pvp", "nometer", "notime", "low")
--   F.Text(row)              line 1 (facts), line 2 (verdict or nil), tone
--   F.Line()                 the last fight in one short line (pop-out)
--   F.Enemies(row)           { { id, name, type, class, seen, group, my }, ... }
--                            group = whole group's damage into that kind
--   F.Spells(row)            { { id, name, dmg, overkill }, ... }   id 0 = the rest
--   F.CountText(row)         "3 enemies" / "at least 3 enemies" /
--                            "up to 3 enemies at once" / nil
--   F.BossName(row)          name when the row is a boss fight
--   F.Listable(row)          false for stray hits under 8 seconds
--   F.Days(place, groupKind) per-day series, oldest first:
--                              { day, place, group_kind, fights, combat_s, my_dmg,
--                                p25, p50, p75, max, sp, live }
--                            closed days come from the stored day rows, the
--                            open ones are worked out from the fight rows
--                            (live = true). One entry per day, place and
--                            group kind; pass nil to get them all. Do not
--                            average the medians of different entries.
--   F.OnReport(fn)           fn(row) when a fight was just recorded
-------------------------------------------------------------------------------
local _, ns = ...

local F = {}
ns.Fights = F

local H = ns.History
local T = ns.Theme
local Plain, IsSecret = ns.Plain, ns.IsSecret
local floor = math.floor

local MIN_LIST = 8           -- shorter pulls are kept but not listed
local MIN_COMPARE = 15       -- shorter fights never enter "usual"
local NEED = 5               -- similar fights before a verdict is given
local WINDOW = 15            -- most recent similar fights used
local WINDOW_DAYS = 60

local function Diag(key, text) ns:Diag(key, text) end

-- A fault in here must never become a Lua error in the middle of a fight:
-- it goes to the notebook and the fight is simply not recorded.
local function Safe(key, fn)
    return function(...)
        local ok, err = pcall(fn, ...)
        if not ok then Diag("fight.error." .. key, tostring(err)) end
    end
end

-------------------------------------------------------------------------------
-- The game's meter
-------------------------------------------------------------------------------
local function Meter()
    local M = rawget(_G, "C_DamageMeter")
    return type(M) == "table" and M or nil
end

local function MeterType(name, fallback)
    local E = rawget(_G, "Enum")
    local t = type(E) == "table" and rawget(E, "DamageMeterType")
    local v = type(t) == "table" and rawget(t, name)
    return type(v) == "number" and v or fallback
end
local T_DONE = MeterType("DamageDone", 0)
local T_TAKEN = MeterType("DamageTaken", 7)
local T_ENEMY = MeterType("EnemyDamageTaken", 10)

-- { {id, name, dur}, ... } oldest first; nil when the list cannot be read
local function Sessions()
    local M = Meter()
    if not (M and type(M.GetAvailableCombatSessions) == "function") then return nil end
    local out
    local ok = pcall(function()
        local list = M.GetAvailableCombatSessions()
        if type(list) ~= "table" or IsSecret(list) then return end
        local tmp = {}
        for _, s in ipairs(list) do
            local id = Plain(s.sessionID)
            if type(id) == "number" then
                local name, dur = Plain(s.name), Plain(s.durationSeconds)
                tmp[#tmp + 1] = { id = id, name = type(name) == "string" and name or nil,
                    dur = type(dur) == "number" and dur or nil }
            end
        end
        table.sort(tmp, function(a, b) return a.id < b.id end)
        out = tmp
    end)
    return ok and out or nil
end

local function Sources(id, dtype)
    local M = Meter()
    local ok, s = pcall(M.GetCombatSessionFromID, id, dtype)
    if not ok or type(s) ~= "table" or IsSecret(s) then return nil end
    local src = s.combatSources
    if type(src) ~= "table" or IsSecret(src) then return nil end
    return src, s
end

-- My own share of the damage into one enemy kind. The meter merges that
-- row over the whole group, so this asks for the row's spell list and adds
-- the parts whose attacker is me. Unproven on this client: any doubt gives
-- nil, and the field stays empty.
local function MyShare(id, kind, me)
    local M = Meter()
    if type(M.GetCombatSessionSourceFromID) ~= "function" or not kind.guid then return nil end
    local sum, found = 0, false
    local ok = pcall(function()
        local src = M.GetCombatSessionSourceFromID(id, T_ENEMY, kind.guid, kind.id)
        if type(src) ~= "table" or IsSecret(src) then return end
        for _, sp in ipairs(src.combatSpells or {}) do
            local d = sp.combatSpellDetails
            if type(d) == "table" and not IsSecret(d) then
                local list = (d.unitName ~= nil) and { d } or d
                local single = d.unitName ~= nil
                for _, e in ipairs(list) do
                    if Plain(e.unitName) == me and Plain(e.isPet) ~= true then
                        local a = Plain(e.amount)
                        if type(a) ~= "number" and single then a = Plain(sp.totalAmount) end
                        if type(a) == "number" then sum, found = sum + a, true end
                    end
                end
            end
        end
    end)
    if not ok or not found or sum > kind.dmg * 1.01 then return nil end
    return floor(sum + 0.5)
end

-- Everything we keep about one meter session. nil when my damage (the part
-- that matters) is not readable yet. `part` = some other read was withheld.
local function ReadSession(s)
    local M = Meter()
    if not (M and type(M.GetCombatSessionFromID) == "function") then return nil end
    local out = { id = s.id, name = s.name, dur = s.dur }
    local ok = pcall(function()
        local src, sess = Sources(s.id, T_DONE)
        if not src then return end
        local n, sum, my = 0, 0, nil
        for _, row in ipairs(src) do
            local total = Plain(row.totalAmount)
            if type(total) ~= "number" then return end
            n, sum = n + 1, sum + total
            if Plain(row.isLocalPlayer) == true then my = (my or 0) + total end
        end
        if n == 0 then return end                  -- an empty list means "not yet", not zero
        local g = Plain(sess.totalAmount)
        out.group = (type(g) == "number" and g >= sum) and g or sum
        out.my = my or 0
    end)
    if not ok or out.my == nil then return nil end

    if not pcall(function()
        local src = Sources(s.id, T_TAKEN)
        if not src then out.part = true return end
        local taken = 0
        for _, row in ipairs(src) do
            if Plain(row.isLocalPlayer) == true then
                local total = Plain(row.totalAmount)
                if type(total) ~= "number" then out.part = true return end
                taken = taken + total
            end
        end
        out.taken = taken
    end) then out.part = true end

    if not pcall(function()
        local src = Sources(s.id, T_ENEMY)
        if not src then out.part = true return end
        local kinds, order = {}, {}
        for _, row in ipairs(src) do
            local cid, dmg = Plain(row.sourceCreatureID), Plain(row.totalAmount)
            if type(cid) == "number" and type(dmg) == "number" then
                local k = kinds[cid]
                if not k then
                    local name, class, guid = Plain(row.name), Plain(row.classification), Plain(row.sourceGUID)
                    k = { id = cid, dmg = 0, name = type(name) == "string" and name or nil,
                        class = type(class) == "string" and class or nil,
                        guid = type(guid) == "string" and guid or nil }
                    kinds[cid] = k
                    order[#order + 1] = k
                end
                k.dmg = k.dmg + dmg
            else
                out.part = true
            end
        end
        table.sort(order, function(a, b) return a.dmg > b.dmg end)
        out.kinds = order
    end) then out.part = true end

    pcall(function()
        if type(M.GetCombatSessionSourceFromID) ~= "function" then return end
        local guid = Plain(UnitGUID("player"))
        if type(guid) ~= "string" then return end
        local src = M.GetCombatSessionSourceFromID(s.id, T_DONE, guid)
        if type(src) ~= "table" or IsSecret(src) then return end
        local spells = {}
        for _, sp in ipairs(src.combatSpells or {}) do
            local id, dmg, over = Plain(sp.spellID), Plain(sp.totalAmount), Plain(sp.overkillAmount)
            if type(id) == "number" and type(dmg) == "number" then
                spells[#spells + 1] = { id = id, dmg = dmg, over = type(over) == "number" and over or nil }
            end
        end
        table.sort(spells, function(a, b) return a.dmg > b.dmg end)
        out.spells = spells
    end)

    if out.kinds then
        local me = Plain(UnitName("player"))
        for _, k in ipairs(out.kinds) do
            if out.group == out.my then
                k.my = k.dmg                       -- nobody else did damage
            elseif type(me) == "string" then
                k.my = MyShare(s.id, k, me)
            end
        end
    end
    return out
end
F.ReadSession = ReadSession

-------------------------------------------------------------------------------
-- Small helpers shared by the recorder and the report
-------------------------------------------------------------------------------
local function Clock(sec)
    sec = floor((sec or 0) + 0.5)
    return ("%d:%02d"):format(floor(sec / 60), sec % 60)
end

local function Commas(n)
    local s = ("%.0f"):format(n)
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end

local function GroupKind(group)
    if not group then return nil end
    return group <= 1 and "s" or (group <= 5 and "g" or "r")
end

-- 1 = one enemy, 2 = two or three, 3 = four or more. From the count when it
-- is at least a seen minimum, otherwise from the number of kinds.
local function EnemyBand(row)
    local n = row.count
    if not n or row.nq == "u" or row.nq == nil then n = row.kinds end
    if not n or n < 1 then return nil end
    return n == 1 and 1 or (n <= 3 and 2 or 3)
end

local function LengthBand(sec)
    if not sec then return nil end
    return sec < 20 and 1 or (sec < 60 and 2 or 3)
end

local function Entry(cid)
    return cid and H.Get("n", cid) or nil
end

-- "h" when at least half of the group's damage went into undead or demons
-- (Exorcism works), "o" when at least half went into other known types
local function HolyClass(list)
    local total, holy, other = 0, 0, 0
    for _, e in ipairs(list) do
        local dmg = e.dmg or 0
        total = total + dmg
        local n = Entry(e.id)
        local t = n and n.type
        if t == 3 or t == 6 then holy = holy + dmg elseif t then other = other + dmg end
    end
    if total <= 0 then return nil end
    if holy * 2 >= total then return "h" end
    if other * 2 >= total then return "o" end
    return nil
end

function F.DPS(row)
    local cs = row and row.combat_s
    if not (row and row.my_dmg and cs and cs > 0) then return nil end
    return row.my_dmg / cs
end

function F.Listable(row)
    return row ~= nil and (row.combat_s or 0) >= MIN_LIST
end

function F.BossName(row)
    if not (row and row.boss) then return nil end
    local cid = tonumber(row.boss:match("^c(%d+)"))
    local n = Entry(cid)
    return (n and n.name) or row.sname or "Boss"
end

function F.Enemies(row)
    local out = {}
    for _, e in ipairs(H.List(row and row.enemies)) do
        local n = Entry(e[1])
        out[#out + 1] = { id = e[1], name = (e[1] == 0 and "Others") or (n and n.name) or ("Creature " .. tostring(e[1])),
            type = n and n.type, class = n and n.class, seen = e[2], group = e[3], my = e[4] }
    end
    return out
end

function F.Spells(row)
    local out = {}
    for _, e in ipairs(H.List(row and row.spells)) do
        local name
        if e[1] == 0 then
            name = "Other spells"
        elseif C_Spell and C_Spell.GetSpellName then
            local ok, n = pcall(C_Spell.GetSpellName, e[1])
            name = ok and Plain(n) or nil
        end
        out[#out + 1] = { id = e[1], name = name or ("Spell " .. tostring(e[1])), dmg = e[2], overkill = e[3] }
    end
    return out
end

-------------------------------------------------------------------------------
-- Seeing enemies during a fight. Only plain values are used; a hidden one
-- makes the count a minimum instead of being worked around.
-------------------------------------------------------------------------------
local acc            -- pulls waiting for a good read of the meter
local pull           -- the pull going on right now
local token = 0      -- a newer pull or a finished read cancels older timers
local encounter      -- { id, name } between ENCOUNTER_START and ENCOUNTER_END
local lastSets       -- { seq, sets } of the row written last, for a session that grows
local pendingRow     -- shown while the meter stays unreadable (never saved as is)
local reporters = {}

local TYPE_BY_NAME = { Beast = 1, Dragonkin = 2, Demon = 3, Elemental = 4, Giant = 5, Undead = 6,
    Humanoid = 7, Critter = 8, Mechanical = 9, ["Not specified"] = 10, Totem = 11 }
local typeNames
local function TypeId(name)
    if type(name) ~= "string" then return nil end
    if not typeNames then
        typeNames = {}
        for k, v in pairs(TYPE_BY_NAME) do typeNames[k] = v end
        local CI = rawget(_G, "C_CreatureInfo")
        if type(CI) == "table" and type(CI.GetCreatureTypeInfo) == "function" then
            for id = 1, 11 do
                local ok, info = pcall(CI.GetCreatureTypeInfo, id)
                local n = ok and type(info) == "table" and Plain(info.name)
                if type(n) == "string" then typeNames[n] = id end
            end
        end
    end
    return typeNames[name]
end

local function CreatureID(guid)
    local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
    if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
    return nil
end

-- creature id -> type, learned whenever a unit shows both plainly, so later
-- fights in instances (where the type is withheld) can still be judged
local learned = {}
local function Learn(unit, guid)
    local cid = CreatureID(guid)
    if not cid then return nil end
    local now = GetTime()
    if learned[cid] == true or (learned[cid] and now - learned[cid] < 30) then return cid end
    learned[cid] = now
    local ok, tname, tid = pcall(UnitCreatureType, unit)
    if not ok then return cid end
    tid = Plain(tid)
    if type(tid) ~= "number" then tid = TypeId(Plain(tname)) end
    local old = Entry(cid)
    if old and old.type then
        learned[cid] = true
        return cid
    end
    if not tid and old then return cid end
    local name, class = Plain(UnitName(unit)), Plain(UnitClassification(unit))
    name = type(name) == "string" and H.Clean(name) or (old and old.name)
    if not (tid or name) then return cid end
    H.Set("n", cid, { name = name, type = tid, class = type(class) == "string" and class or (old and old.class) })
    if tid then learned[cid] = true end
    return cid
end

local function NewSets()
    return { seen = {}, dead = {}, blind = false, peak = 0 }
end

-- true when the unit is an enemy in combat (counts toward the peak)
local function Consider(unit)
    local ok, result = pcall(function()
        if Plain(UnitExists(unit)) ~= true then return false end
        local can = UnitCanAttack("player", unit)
        if IsSecret(can) then
            if acc then acc.sets.blind = true end
            return false
        end
        local guid = UnitGUID(unit)
        local plainGuid = not IsSecret(guid) and type(guid) == "string"
        local cid = plainGuid and Learn(unit, guid) or nil
        if can ~= true or not acc or not pull then return false end
        local fighting = UnitAffectingCombat(unit)
        if IsSecret(fighting) then
            acc.sets.blind = true
            return false
        end
        if fighting ~= true then return false end
        if not plainGuid then
            acc.sets.blind = true
            return true
        end
        if cid then
            acc.sets.seen[guid] = cid
            if Plain(UnitIsDead(unit)) == true then acc.sets.dead[guid] = true end
        end
        return true
    end)
    return ok and result == true
end

local function Scan()
    if not (acc and pull) then return end
    local n = 0
    local ok = pcall(function()
        local plates = C_NamePlate and C_NamePlate.GetNamePlates and C_NamePlate.GetNamePlates() or {}
        for _, plate in ipairs(plates) do
            local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
            if type(unit) == "string" and Consider(unit) then n = n + 1 end
        end
    end)
    Consider("target")
    if ok and n > acc.sets.peak then acc.sets.peak = n end
end

local tickToken = 0
local function Tick(my)
    if my ~= tickToken or not pull then return end
    pcall(Scan)
    C_Timer.After(1, function() Tick(my) end)
end

local function OnDeath(guid, add)
    if not acc or IsSecret(guid) or type(guid) ~= "string" then return end
    local sets = acc.sets
    if sets.seen[guid] then
        sets.dead[guid] = true
    elseif add then
        local cid = CreatureID(guid)
        if cid then
            sets.seen[guid] = cid
            sets.dead[guid] = true
        end
    end
end

-- count, quality letter, and how many of each kind were seen.
-- kinds: { [creatureID] = true } from the meter, or nil when it is unknown
local function CountEnemies(sets, kinds, nKinds)
    local per, n, killed = {}, 0, 0
    for guid, cid in pairs(sets.seen) do
        if not kinds or kinds[cid] then
            n = n + 1
            per[cid] = (per[cid] or 0) + 1
            if sets.dead[guid] then killed = killed + 1 end
        end
    end
    nKinds = nKinds or 0
    if n > 0 then
        return math.max(n, nKinds), (not sets.blind and killed == n) and "k" or "m", per
    elseif sets.peak > 0 then
        return math.max(sets.peak, nKinds), "p", per
    end
    return nKinds > 0 and nKinds or nil, "u", per
end

-------------------------------------------------------------------------------
-- Where and with whom
-------------------------------------------------------------------------------
local function Context()
    local ctx = { place = "w", group = 1 }
    pcall(function()
        local inside, kind = IsInInstance()
        inside, kind = Plain(inside), Plain(kind)
        if kind == "party" or kind == "scenario" then ctx.place = "d"
        elseif kind == "raid" then ctx.place = "r"
        elseif kind == "pvp" or kind == "arena" then ctx.place = "p" end
        if inside then
            local id = Plain((select(8, GetInstanceInfo())))
            if type(id) == "number" then ctx.inst = id end
        end
    end)
    pcall(function()
        local n = Plain(GetNumGroupMembers())
        if type(n) == "number" and n > 1 then ctx.group = n end
    end)
    pcall(function()
        local map = Plain(C_Map.GetBestMapForUnit("player"))
        if type(map) == "number" then ctx.zone = map end
    end)
    return ctx
end

local function ReadMana()
    local ok, v = pcall(UnitPower, "player", 0)
    v = ok and Plain(v) or nil
    return type(v) == "number" and v or nil
end

-------------------------------------------------------------------------------
-- Turning a session and our pulls into a row
-------------------------------------------------------------------------------
local function FindBySeq(seq)
    local rows = H.Rows("f")
    for i = #rows, math.max(1, #rows - 50), -1 do
        if rows[i].seq == seq then return i, rows[i] end
    end
    return nil
end

-- sess may be nil (meter unreadable); old is the row being rewritten
local function Compose(sess, pulls, sets, old, deaths)
    local f = {}
    if old then for k, v in pairs(old) do f[k] = v end end
    local ctx = (pulls[1] and pulls[1].ctx) or {}
    local last = pulls[#pulls]
    local combat = old and old.combat_s or 0
    for _, p in ipairs(pulls) do combat = combat + p.dur end

    f.rev = (old and old.rev or 0) + 1
    f.at = last and last.at or (old and old.at) or time()
    f.end_src = "l"
    f.combat_s = floor(combat * 10 + 0.5) / 10
    f.pulls = (old and old.pulls or 0) + #pulls
    f.epoch = H.Root().epoch
    if not (old and old.place) then               -- a grown row keeps where it began
        f.place, f.inst, f.group, f.zone = ctx.place, ctx.inst, ctx.group, ctx.zone
    end

    -- mana: only when the read before and the read after both really worked
    local used, known = 0, #pulls > 0
    for _, p in ipairs(pulls) do
        if p.mana0 and p.mana1 then used = used + math.max(0, p.mana0 - p.mana1) else known = false end
    end
    if old and (old.pulls or 0) > 0 then
        f.mana_used = (known and old.mana_used) and (old.mana_used + used) or nil
    else
        f.mana_used = known and used or nil
    end
    if f.mana_used then
        local ok, max = pcall(UnitPowerMax, "player", 0)
        max = ok and Plain(max) or nil
        f.mana_max = type(max) == "number" and max > 0 and max or nil
        if not f.mana_max then f.mana_used = nil end
    else
        f.mana_max = nil
    end

    f.deaths = (old and old.deaths or 0) + (deaths or 0)
    local flags = {}
    if f.deaths > 0 then flags.x = true end

    local kindSet, nKinds
    if sess then
        f.sid, f.meter_s = sess.id, sess.dur
        f.my_dmg, f.group_dmg, f.my_taken = sess.my, sess.group, sess.taken
        if sess.part then flags.s = true end
        local name = sess.name
        local marked = type(name) == "string" and name:find("^%(!%)") ~= nil
        if type(name) == "string" then
            name = H.Clean((name:gsub("^%(!%)%s*", "")))
            f.sname = name
        end
        if sess.kinds then
            kindSet, nKinds = {}, #sess.kinds
            f.kinds = nKinds
            local dummy = nKinds > 0
            for _, k in ipairs(sess.kinds) do
                kindSet[k.id] = true
                local e = Entry(k.id)
                local kname = k.name and H.Clean(k.name) or nil
                if kname and (not e or e.name ~= kname or (k.class and e.class ~= k.class)) then
                    H.Set("n", k.id, { name = kname, type = e and e.type, class = k.class or (e and e.class) })
                end
                if not (kname and kname:find("[Dd]ummy")) then dummy = false end
            end
            if dummy then flags.y = true end
            f.holy = HolyClass(sess.kinds)
        end
        if marked or encounter or (old and old.boss) then
            local boss = old and old.boss
            if not boss and marked then
                for _, k in ipairs(sess.kinds or {}) do
                    if k.name and H.Clean(k.name) == name then boss = "c" .. k.id break end
                end
            end
            if not boss and encounter and type(encounter.id) == "number" then boss = "e" .. encounter.id end
            f.boss = boss or "?"
        end
        if f.meter_s and f.meter_s > 0 and f.combat_s > 0 then
            local ratio = f.combat_s / f.meter_s
            if ratio < 0.8 or ratio > 1.2 then flags.t = true end
        end
    else
        flags.n = true
        if encounter and type(encounter.id) == "number" then f.boss = "e" .. encounter.id end
    end

    -- enemies seen: join with what the row already had when the session grew
    local use = sets
    if old then
        if lastSets and lastSets.seq == old.seq then
            for guid, cid in pairs(sets.seen) do lastSets.sets.seen[guid] = cid end
            for guid in pairs(sets.dead) do lastSets.sets.dead[guid] = true end
            lastSets.sets.blind = lastSets.sets.blind or sets.blind
            lastSets.sets.peak = math.max(lastSets.sets.peak, sets.peak)
            use = lastSets.sets
        end
    end
    local count, nq, per = CountEnemies(use, kindSet, nKinds)
    if old and use == sets and (old.count or 0) > 0 then
        -- the earlier pulls' sightings are gone (a reload): keep the larger, as a minimum
        count = math.max(count or 0, old.count)
        if nq == "u" then
            nq = old.nq or "u"
        elseif not (nq == "p" and old.nq == "p") then
            nq = "m"
        end
    end
    f.count, f.nq = count, nq

    if sess and sess.kinds then
        local parts, rest = {}, 0
        for i, k in ipairs(sess.kinds) do
            if i <= 8 then
                parts[#parts + 1] = ("%d,%s,%.0f,%s"):format(k.id, per[k.id] and tostring(per[k.id]) or "", k.dmg,
                    k.my and ("%.0f"):format(k.my) or "")
            else
                rest = rest + k.dmg
            end
        end
        if #sess.kinds > 8 then parts[#parts + 1] = ("0,,%.0f,"):format(rest) end
        f.enemies = table.concat(parts, ";")
    end
    if sess and sess.spells then
        local parts, rest = {}, 0
        for i, sp in ipairs(sess.spells) do
            if i <= 6 then
                parts[#parts + 1] = ("%d,%.0f,%s"):format(sp.id, sp.dmg, sp.over and ("%.0f"):format(sp.over) or "")
            else
                rest = rest + sp.dmg
            end
        end
        if #sess.spells > 6 then parts[#parts + 1] = ("0,%.0f,"):format(rest) end
        f.spells = table.concat(parts, ";")
    end

    local level = Plain(UnitLevel("player"))
    f.level = type(level) == "number" and level or f.level
    local eq = H.ItemLevel()
    f.ilvl = eq and floor(eq * 10 + 0.5) / 10 or f.ilvl
    pcall(function()
        local sp = Plain(GetSpellBonusDamage(2))
        if type(sp) == "number" then f.sp = floor(sp + 0.5) end
    end)
    f.gear_seq = H.GearSeq() or f.gear_seq

    for ch in (old and old.flags or ""):gmatch(".") do
        if ch == "x" or ch == "s" then flags[ch] = true end
    end
    local order = ""
    for _, ch in ipairs({ "t", "s", "x", "n", "y" }) do if flags[ch] then order = order .. ch end end
    f.flags = order
    return f, use
end

-- A session read back with no time of its own (first run, a crash, fights
-- while the addon was off). It counts in enemy lists and never in "usual".
local function BackfillFields(sess)
    local saveEnc = encounter
    encounter = nil
    local f = Compose(sess, {}, NewSets(), nil, 0)
    encounter = saveEnc
    f.at, f.end_src, f.combat_s, f.pulls = nil, "b", nil, nil
    f.place, f.inst, f.group, f.zone = nil, nil, nil, nil
    f.level, f.ilvl, f.sp, f.gear_seq = nil, nil, nil, nil
    f.count, f.nq = f.kinds, "u"
    f.flags = (f.flags or ""):gsub("[tn]", "")
    f.mana_used, f.mana_max, f.deaths = nil, nil, nil
    return f
end

-------------------------------------------------------------------------------
-- "Against usual"
-------------------------------------------------------------------------------
local derived = setmetatable({}, { __mode = "k" })
local usualCache = setmetatable({}, { __mode = "k" })

local function Der(row)
    local d = derived[row]
    if d then return d end
    d = {}
    local cs, fl = row.combat_s, row.flags or ""
    d.dps = F.DPS(row)
    d.ok = d.dps ~= nil and row.at ~= nil and cs >= MIN_COMPARE and not fl:find("[txny]") and row.place ~= "p"
    d.gk = GroupKind(row.group)
    d.band = EnemyBand(row)
    d.len = LengthBand(cs)
    d.holy = row.holy
    if not d.holy and row.enemies then
        local list = {}
        for _, e in ipairs(H.List(row.enemies)) do list[#list + 1] = { id = e[1], dmg = e[3] } end
        d.holy = HolyClass(list)
    end
    if row.boss then d.boss = (row.boss == "?") and ("?" .. (row.sname or "")) or row.boss end
    derived[row] = d
    return d
end

local function Similar(level, row, d, r, e)
    if level == 1 then return e.boss == d.boss and e.gk == d.gk end
    if e.boss or r.place ~= row.place or e.gk ~= d.gk or e.band ~= d.band then return false end
    if level <= 3 and e.len ~= d.len then return false end
    if level <= 2 and e.holy ~= d.holy then return false end
    return true
end

local PLACE_WORD = { w = "open world", d = "dungeon", r = "raid", p = "PvP" }
local function GroupLabel(row, d, level)
    if level == 1 then return "fights with " .. (F.BossName(row) or "this boss") end
    local place = PLACE_WORD[row.place]
    if row.place == "w" and d.gk and d.gk ~= "s" then place = "open world group" end
    if (row.place == "d" or row.place == "r") and d.gk == "s" then place = "solo " .. place end
    local text = (place and (place .. " ") or "") .. "fights"
    if d.band then
        text = text .. " with " .. (d.band == 1 and "1 enemy" or d.band == 2 and "2-3 enemies" or "4 or more enemies")
    end
    if level == 2 then text = text .. ", same length and enemy type"
    elseif level == 3 then text = text .. ", same length" end
    return text
end

function F.Usual(row)
    if type(row) ~= "table" then return nil end
    local u = usualCache[row]
    if u then return u end
    u = { n = 0, need = NEED }
    usualCache[row] = u
    local d = Der(row)
    local fl = row.flags or ""
    if row.my_dmg == nil then u.reason = "nometer"
    elseif not row.at or not row.combat_s then u.reason = "notime"
    elseif fl:find("x", 1, true) then u.reason = "died"
    elseif fl:find("t", 1, true) then u.reason = "loose"
    elseif fl:find("y", 1, true) then u.reason = "dummy"
    elseif row.place == "p" then u.reason = "pvp"
    elseif row.combat_s < MIN_COMPARE then u.reason = "short" end
    if u.reason then return u end

    local rows = H.Rows("f")
    local idx = #rows + 1                           -- a row not saved yet compares with all
    if row.seq then
        for i = #rows, 1, -1 do
            local s = rows[i].seq
            if s == row.seq then idx = i break end
            if s and s < row.seq then idx = i + 1 break end
        end
    end
    local since = row.at - WINDOW_DAYS * 86400

    local function collect(level)
        local list = {}
        for i = idx - 1, 1, -1 do
            local r = rows[i]
            if r.at and r.at < since then break end
            local e = Der(r)
            if e.ok and Similar(level, row, d, r, e) then
                list[#list + 1] = e.dps
                if #list >= WINDOW then break end
            end
        end
        -- a fight far below the rest was not a real attempt (the wardrobe, a
        -- wipe recovery): it does not belong in "usual"
        local copy = {}
        for i, v in ipairs(list) do copy[i] = v end
        local med = H.Median(copy)
        local kept = {}
        for _, v in ipairs(list) do if not med or v >= med * 0.4 then kept[#kept + 1] = v end end
        return kept
    end

    local levels = d.boss and { 1 } or { 2, 3, 4 }
    local list, level
    for _, lv in ipairs(levels) do
        local got = collect(lv)
        list, level = got, lv                       -- the widest group is the one counted up
        if #got >= NEED then break end
    end
    u.n, u.level = #list, level
    u.label = GroupLabel(row, d, level)
    if #list < NEED then return u end

    local copy, top = {}, 0
    for i, v in ipairs(list) do
        copy[i] = v
        if v > top then top = v end
    end
    local med = H.Median(copy)
    if not med or med <= 0 then return u end
    local dev = {}
    for i, v in ipairs(list) do dev[i] = math.abs(v - med) end
    local spread = 1.4826 * (H.Median(dev) or 0) / med
    u.usual = med
    u.band = math.max(0.10, math.min(0.30, spread))
    u.pct = (d.dps - med) / med
    if d.dps < med * 0.4 then
        u.reason = "low"
        return u
    end
    u.tone = (u.pct > u.band and "good") or (u.pct < -u.band and "warn") or "flat"
    u.best = #list >= 8 and d.dps > top
    if u.best then u.tone = "good" end
    return u
end

-------------------------------------------------------------------------------
-- Words
-------------------------------------------------------------------------------
function F.CountText(row)
    local n, q = row and row.count, row and row.nq
    if not n or n < 1 or not q or q == "u" then return nil end
    local noun = n == 1 and "1 enemy" or (("%d enemies"):format(n))
    if q == "k" then return noun end
    if q == "m" then return "at least " .. noun end
    return "up to " .. noun .. " at once"
end

local function Pct(v)
    return floor(math.abs(v) * 100 + 0.5)
end

-- line 1 (facts), line 2 (verdict, or nil), tone ("good" | "flat" | "warn" | nil)
function F.Text(row)
    if type(row) ~= "table" then return nil end
    local u = F.Usual(row)
    local boss = F.BossName(row)
    local loose = u.reason == "loose"
    local parts = {}
    if not boss and not loose then parts[#parts + 1] = F.CountText(row) end
    if row.combat_s then
        parts[#parts + 1] = Clock(row.combat_s) .. (((row.pulls or 1) > 1) and (" over %d pulls"):format(row.pulls) or "")
    end
    if row.my_dmg then
        if loose then
            parts[#parts + 1] = "about " .. Commas(floor(row.my_dmg / 100 + 0.5) * 100) .. " damage"
        else
            parts[#parts + 1] = Commas(row.my_dmg) .. " damage"
            local dps = F.DPS(row)
            if dps then parts[#parts + 1] = ("%d DPS"):format(floor(dps + 0.5)) end
        end
    end
    if not row.combat_s and row.kinds then
        parts[#parts + 1] = row.kinds == 1 and "1 kind of enemy" or ("%d kinds of enemy"):format(row.kinds)
    end
    if row.mana_used and row.mana_used > 0 and row.mana_max and row.mana_max > 0 and not loose then
        parts[#parts + 1] = ("%d%% mana used"):format(floor(row.mana_used / row.mana_max * 100 + 0.5))
    end
    local line1 = (boss or "Fight") .. ": " .. table.concat(parts, ", ") .. "."
    if u.reason == "nometer" then line1 = line1 .. " The game gave no damage figure." end

    local line2, tone
    local r = u.reason
    if r == "nometer" then
        line2 = nil
    elseif r == "notime" then
        line2 = "Read back from the game's meter. Its time is not known, so it is not compared."
    elseif r == "died" then
        line2 = ("You died after %s. Not compared."):format(Clock(row.combat_s))
    elseif r == "loose" then
        if (row.meter_s or 0) > (row.combat_s or 0) then
            line2 = "Not compared: the game's meter also counted another fight."
        else
            line2 = "Not compared: the game's meter covered only part of this fight."
        end
    elseif r == "dummy" then
        line2 = "Not compared: training dummy."
    elseif r == "pvp" then
        line2 = "Not compared: fights against players differ too much."
    elseif r == "short" then
        line2 = ("Too short to compare (under %d seconds)."):format(MIN_COMPARE)
    elseif r == "low" then
        line2 = "Not compared: you did little damage for most of this fight."
    elseif u.n == 0 then
        line2 = "First fight like this. It becomes your starting point."
    elseif not u.usual then
        line2 = ("Too few fights like this to compare yet (%d of %d)."):format(u.n, NEED)
    else
        local group = ("%d %s"):format(u.n, u.label)
        local usual = floor(u.usual + 0.5)
        tone = u.tone
        if u.best then
            line2 = ("Your best of the last %s, %d%% above usual."):format(group, Pct(u.pct))
        elseif tone == "good" then
            line2 = ("%d%% above your usual %d (%s)."):format(Pct(u.pct), usual, group)
        elseif tone == "warn" then
            line2 = ("%d%% below your usual %d (%s)."):format(Pct(u.pct), usual, group)
        else
            line2 = ("About your usual %d (%s)."):format(usual, group)
        end
    end
    return line1, line2, tone
end

local function LastListable()
    if pendingRow then return pendingRow end
    local rows = H.Rows("f")
    for i = #rows, math.max(1, #rows - 40), -1 do
        if F.Listable(rows[i]) then return rows[i] end
    end
    return nil
end
F.Last = LastListable

-- "3 enemies · 0:41 · 466 DPS · +27%" for the pop-out; "" when there is none
function F.Line()
    local ok, text = pcall(function()
        local row = LastListable()
        if not row then return "" end
        local parts = {}
        local boss = F.BossName(row)
        if boss then parts[#parts + 1] = boss else parts[#parts + 1] = F.CountText(row) end
        parts[#parts + 1] = Clock(row.combat_s)
        local u = F.Usual(row)
        local dps = F.DPS(row)
        if dps and u.reason ~= "loose" then
            parts[#parts + 1] = ("%d DPS"):format(floor(dps + 0.5))
        elseif not row.my_dmg then
            parts[#parts + 1] = "no damage figure"
        end
        local out = T.Hex("text2", table.concat(parts, "  ·  "))
        if u.tone and u.pct then
            local sign = (u.pct >= 0 or Pct(u.pct) == 0) and "+" or "-"
            out = out .. T.Hex("text2", "  ·  ") .. T.Hex(u.tone == "good" and "good" or u.tone == "warn" and "warn" or "text2",
                sign .. Pct(u.pct) .. "%")
        end
        return out
    end)
    return ok and text or ""
end

function F.OnReport(fn)
    if type(fn) == "function" then reporters[#reporters + 1] = fn end
end

local function ChatMode()
    local m = ns:GetOption("fights.chat")
    if m == "all" or m == "off" then return m end
    return "notable"
end

local function Say(row)
    local line1, line2, tone = F.Text(row)
    if not line1 then return end
    ns:Print(line1)
    if line2 then
        ns:Print(T.Hex(tone == "good" and "good" or tone == "warn" and "warn" or "text2", line2))
    end
end

local function Report(row)
    if not row then return end
    local mode = ChatMode()
    if mode ~= "off" and F.Listable(row) then
        local ok, err = pcall(function()
            local _, _, tone = F.Text(row)
            local notable = row.boss ~= nil or (row.combat_s or 0) >= 20 or tone == "good" or tone == "warn"
            if mode == "all" or notable then Say(row) end
        end)
        if not ok then Diag("fight.error.report", tostring(err)) end
    end
    for _, fn in ipairs(reporters) do pcall(fn, row) end
    if ns.StatDash and ns.StatDash.Dirty then pcall(ns.StatDash.Dirty) end
end

-------------------------------------------------------------------------------
-- Reading the meter after a fight
-------------------------------------------------------------------------------
local function LastState()
    local st = H.State()
    local last = st.last
    if type(last) == "table" and last.e == H.Root().epoch and type(last.sid) == "number" then return last end
    return nil
end

local function Backfill(list)
    local n, newest = 0, nil
    for _, s in ipairs(list) do
        local sess = ReadSession(s)
        if sess then
            local _, row = H.Add("f", BackfillFields(sess))
            if row then
                n = n + 1
                newest = { e = H.Root().epoch, sid = s.id, seq = row.seq, ms = s.dur }
            end
        end
    end
    if newest then H.State().last = newest end
    return n
end

-- What the meter holds for the pulls in `acc`.
-- Returns a plan, or nil and "unreadable" | "nothing".
local function ReadNew()
    local list = Sessions()
    if not list then return nil, "unreadable" end
    local root = H.Root()
    local last = LastState()
    local newest = list[#list]
    if newest and last and newest.id < last.sid then
        -- the game started numbering again: older rows belong to an earlier epoch
        root.epoch = root.epoch + 1
        H.State().last = nil
        last = nil
        list = { newest }
    end
    local fresh, grown = {}, nil
    for _, s in ipairs(list) do
        if not last or s.id > last.sid then
            fresh[#fresh + 1] = s
        elseif s.id == last.sid and s.dur and last.ms and s.dur > last.ms then
            grown = s
        end
    end
    local nPulls = #acc.pulls
    -- each pull makes at most one session: extra older ones are strays
    local strays = {}
    while #fresh > nPulls do strays[#strays + 1] = table.remove(fresh, 1) end
    if grown and #fresh >= nPulls then grown = nil end
    if #fresh == 0 and not grown then return nil, "nothing" end

    local plan = { parts = {}, strays = strays }
    local todo = {}
    if grown then todo[#todo + 1] = { s = grown, grown = true } end
    for _, s in ipairs(fresh) do todo[#todo + 1] = { s = s } end
    for i, t in ipairs(todo) do
        local sess = ReadSession(t.s)
        if not sess then return nil, "unreadable" end
        local part = { sess = sess, grown = t.grown, pulls = {} }
        if i < #todo then
            part.pulls[1] = acc.pulls[i]
        else
            for j = i, nPulls do part.pulls[#part.pulls + 1] = acc.pulls[j] end
        end
        plan.parts[i] = part
    end
    plan.newest = todo[#todo].s
    return plan
end

local function Finish(plan)
    token = token + 1
    local a = acc
    acc, pendingRow = nil, nil
    local lastPull = a.pulls[#a.pulls]
    if lastPull and not lastPull.mana1 then lastPull.mana1 = ReadMana() end
    Diag("fight.mana", (lastPull and lastPull.mana0 and lastPull.mana1) and "both reads plain"
        or ("start " .. tostring(lastPull and lastPull.mana0 ~= nil) .. ", end " .. tostring(lastPull and lastPull.mana1 ~= nil)))
    H.Quiet(true)
    local written
    local ok, err = pcall(function()
        if #plan.strays > 0 then Backfill(plan.strays) end
        for i, part in ipairs(plan.parts) do
            local isLast = i == #plan.parts
            local row
            if part.grown then
                local idx, old = FindBySeq(LastState() and LastState().seq)
                if old and (part.sess.my or 0) >= (old.my_dmg or 0) then
                    local f, use = Compose(part.sess, part.pulls, a.sets, old, isLast and a.deaths or 0)
                    row = H.Replace("f", idx, f)
                    if row then lastSets = { seq = row.seq, sets = use } end
                end
            end
            if not row then
                local f, use = Compose(part.sess, part.pulls, a.sets, nil, isLast and a.deaths or 0)
                local _, added = H.Add("f", f)
                row = added
                if row then lastSets = { seq = row.seq, sets = use } end
            end
            written = row or written
        end
        if written then
            H.State().last = { e = H.Root().epoch, sid = plan.newest.id, seq = written.seq, ms = plan.newest.dur }
        end
    end)
    H.Quiet(false)
    if not ok then Diag("fight.write", tostring(err)) end
    Report(written)
end

-- The meter answered, but holds nothing for these pulls (a stray hit with
-- no damage), or it never became readable. Say so once; keep the pulls only
-- when a later read can still explain them.
local function GiveUp(why)
    local a = acc
    if not a then return end
    local total = 0
    for _, p in ipairs(a.pulls) do total = total + p.dur end
    if why == "nothing" then
        acc, pendingRow = nil, nil
        token = token + 1
        if total >= MIN_LIST then
            local f = Compose(nil, a.pulls, a.sets, nil, a.deaths)
            local _, row = H.Add("f", f)
            Report(row)
        end
        return
    end
    Diag("fight.read", "meter not readable after the fight; trying again later")
    if total >= MIN_LIST then
        local first = pendingRow == nil
        pendingRow = Compose(nil, a.pulls, a.sets, nil, a.deaths)
        if first and ChatMode() ~= "off" then Say(pendingRow) end
        if ns.StatDash and ns.StatDash.Dirty then pcall(ns.StatDash.Dirty) end
    end
end

local DELAYS = { 0.6, 1, 1, 1, 1, 1, 10, 45 }      -- seconds between tries; the last two are late tries

local TryRead
local function TryReadNow(my, n)
    if my ~= token or pull or not acc then return end
    if InCombatLockdown() then return end
    local plan, why = ReadNew()
    if plan then
        Diag("fight.read", ("read on try %d"):format(n))
        Finish(plan)
        return
    end
    if n == 6 or (n > 6 and why == "nothing") then GiveUp(why) end
    if not acc then return end
    if n < #DELAYS then
        C_Timer.After(DELAYS[n + 1], function() TryRead(my, n + 1) end)
    end
end
TryRead = Safe("read", TryReadNow)

-- the client says restrictions changed: values may be plain now
local function Poke()
    if not acc or pull or InCombatLockdown() then return end
    local plan = ReadNew()
    if plan then
        Diag("fight.read", "read on the restriction event")
        Finish(plan)
    end
end

local function PullStart(partial)
    token = token + 1
    if not acc then acc = { pulls = {}, sets = NewSets(), deaths = 0 } end
    pull = { t = GetTime(), ctx = Context(), mana0 = (not partial) and ReadMana() or nil, partial = partial }
    tickToken = tickToken + 1
    local my = tickToken
    Scan()
    C_Timer.After(1, function() Tick(my) end)
end

local function PullEnd()
    if not (pull and acc) then
        pull = nil
        return
    end
    Scan()                                          -- one last look while the plates still say "in combat"
    local p = pull
    pull = nil
    p.dur = math.max(0, GetTime() - p.t)
    p.at = time()
    p.mana1 = ReadMana()
    p.t = nil
    acc.pulls[#acc.pulls + 1] = p
    token = token + 1
    local my = token
    C_Timer.After(DELAYS[1], function() TryRead(my, 1) end)
end

-------------------------------------------------------------------------------
-- Day rows. Written once a UTC day has closed, so dropping old fights later
-- cannot change them.
-------------------------------------------------------------------------------
local function Percentile(sorted, p)
    local n = #sorted
    if n == 0 then return nil end
    local pos = (n - 1) * p + 1
    local lo = floor(pos)
    local hi = math.min(n, lo + 1)
    return sorted[lo] + (sorted[hi] - sorted[lo]) * (pos - lo)
end

-- groups of fight rows by day, place and group kind, for days in (after, before)
local function DayGroups(after, before)
    local groups, order = {}, {}
    for _, row in ipairs(H.Rows("f")) do
        if row.at then
            local day = H.Day(row.at)
            if day > after and day < before then
                local place, gk = row.place or "", GroupKind(row.group) or ""
                local key = day .. "|" .. place .. "|" .. gk
                local g = groups[key]
                if not g then
                    g = { day = day, place = place, group_kind = gk, fights = 0, combat_s = 0, my_dmg = 0, dps = {}, sps = {} }
                    groups[key] = g
                    order[#order + 1] = g
                end
                if F.Listable(row) then
                    g.fights = g.fights + 1
                    g.combat_s = g.combat_s + (row.combat_s or 0)
                    g.my_dmg = g.my_dmg + (row.my_dmg or 0)
                    local d = Der(row)
                    if d.ok then
                        g.dps[#g.dps + 1] = d.dps
                        if row.sp then g.sps[#g.sps + 1] = row.sp end
                    end
                end
            end
        end
    end
    table.sort(order, function(a, b)
        if a.day ~= b.day then return a.day < b.day end
        if a.place ~= b.place then return a.place < b.place end
        return a.group_kind < b.group_kind
    end)
    for _, g in ipairs(order) do
        table.sort(g.dps)
        g.p25, g.p50, g.p75 = Percentile(g.dps, 0.25), Percentile(g.dps, 0.5), Percentile(g.dps, 0.75)
        g.max = g.dps[#g.dps]
        g.sp = H.Median(g.sps)
    end
    return order
end

local function Int(v) return v and floor(v + 0.5) or nil end

function F.CloseDays()
    local root = H.Root()
    if not root.mig or H.readOnly then return 0 end
    local st = H.State()
    local today = H.Day()
    local from = tonumber(st.dday) or 0
    if from >= today - 1 then return 0 end
    local n = 0
    for _, g in ipairs(DayGroups(from, today)) do
        if g.fights > 0 then
            H.Add("d", { day = g.day, place = g.place ~= "" and g.place or nil, group_kind = g.group_kind ~= "" and g.group_kind or nil,
                fights = g.fights, combat_s = floor(g.combat_s * 10 + 0.5) / 10, my_dmg = g.my_dmg,
                dps_p25 = Int(g.p25), dps_p50 = Int(g.p50), dps_p75 = Int(g.p75), dps_max = Int(g.max), sp_p50 = Int(g.sp) })
            n = n + 1
        end
    end
    st.dday = today - 1
    return n
end

function F.Days(place, groupKind)
    local out = {}
    local function want(p, gk)
        return (place == nil or (p or "") == place) and (groupKind == nil or (gk or "") == groupKind)
    end
    for _, r in ipairs(H.Rows("d")) do
        if want(r.place, r.group_kind) then
            out[#out + 1] = { day = r.day, place = r.place, group_kind = r.group_kind, fights = r.fights,
                combat_s = r.combat_s, my_dmg = r.my_dmg, p25 = r.dps_p25, p50 = r.dps_p50, p75 = r.dps_p75,
                max = r.dps_max, sp = r.sp_p50 }
        end
    end
    local from = tonumber(H.State().dday) or 0
    for _, g in ipairs(DayGroups(from, math.huge)) do
        if g.fights > 0 and want(g.place, g.group_kind) then
            out[#out + 1] = { day = g.day, place = g.place ~= "" and g.place or nil, group_kind = g.group_kind ~= "" and g.group_kind or nil,
                fights = g.fights, combat_s = g.combat_s, my_dmg = g.my_dmg, p25 = g.p25, p50 = g.p50, p75 = g.p75,
                max = g.max, sp = g.sp, live = true }
        end
    end
    return out
end

-------------------------------------------------------------------------------
-- First run: the old 20-row list, then whatever the meter still holds
-------------------------------------------------------------------------------
local function OldFields(r)
    local f = { rev = 1, end_src = "o", nq = "u", epoch = H.Root().epoch }
    local at, dur, total, dps = tonumber(r.at), tonumber(r.dur), tonumber(r.total), tonumber(r.dps)
    f.at = at and floor(at) or nil
    f.combat_s = dur and floor(dur * 10 + 0.5) / 10 or nil
    f.pulls = 1
    local flags = ""
    if total then
        f.my_dmg = floor(total + 0.5)
        if dps and dps > 0 then f.meter_s = floor(total / dps + 0.5) end
        if f.meter_s and f.meter_s > 0 and f.combat_s and f.combat_s > 0 then
            local ratio = f.combat_s / f.meter_s
            if ratio < 0.8 or ratio > 1.2 then flags = "t" end
        end
    else
        flags = "n"
    end
    f.flags = flags
    return f
end

local migTries = 0
local function Migrate()
    local root = H.Root()
    if root.mig or H.readOnly then return true end
    if InCombatLockdown() then return false end
    local sessions = Sessions()
    migTries = migTries + 1
    if not sessions and Meter() and migTries < 4 then return false end   -- the meter may answer in a moment

    local staged
    local ok, err = pcall(function()
        local cf = ns.cdb and ns.cdb.fights
        local old = type(cf) == "table" and type(cf.list) == "table" and cf.list or {}
        local items = {}
        for i, r in ipairs(old) do
            if type(r) == "table" then items[#items + 1] = { key = i, f = OldFields(r) } end
        end
        table.sort(items, function(a, b)
            local x, y = a.f.at or 0, b.f.at or 0
            if x ~= y then return x < y end
            return a.key < b.key
        end)
        for i, it in ipairs(items) do it.key = i end
        -- a session that carried on over two reports: the later row holds the
        -- earlier one. Both are marked; nothing is quietly subtracted.
        for i = 2, #items do
            local a, b = items[i - 1].f, items[i].f
            if a.at and b.at and a.meter_s and b.meter_s and a.my_dmg and b.my_dmg
                and b.my_dmg >= a.my_dmg and b.meter_s > a.meter_s
                and b.meter_s >= a.meter_s + (b.at - a.at) - 3 then
                if not a.flags:find("t", 1, true) then a.flags = "t" .. a.flags end
                if not b.flags:find("t", 1, true) then b.flags = "t" .. b.flags end
            end
        end
        -- the meter's sessions: enrich the one old row that clearly is the
        -- same fight, keep the rest as rows without a time
        local anchor = {}                              -- session id -> item
        local extra = {}
        for _, s in ipairs(sessions or {}) do
            local sess = ReadSession(s)
            if sess then
                local match, n = nil, 0
                for _, it in ipairs(items) do
                    local f = it.f
                    if not it.sid and f.my_dmg and f.my_dmg == floor(sess.my + 0.5) and f.meter_s and s.dur
                        and math.abs(f.meter_s - s.dur) <= 1 then
                        match, n = it, n + 1
                    end
                end
                local b = BackfillFields(sess)
                if n == 1 then
                    local f = match.f
                    for _, k in ipairs({ "sid", "group_dmg", "my_taken", "kinds", "enemies", "spells", "sname", "boss", "holy" }) do
                        f[k] = b[k]
                    end
                    f.meter_s = s.dur or f.meter_s
                    f.count = b.kinds
                    if (b.flags or ""):find("y", 1, true) then f.flags = f.flags .. "y" end
                    match.sid = s.id
                    anchor[#anchor + 1] = match
                else
                    extra[#extra + 1] = { sid = s.id, f = b }
                end
            end
        end
        table.sort(anchor, function(a, b) return a.sid < b.sid end)
        for _, e in ipairs(extra) do
            local key = 0
            for _, a in ipairs(anchor) do if a.sid < e.sid then key = a.key end end
            e.key = key + e.sid / 1e7
            items[#items + 1] = e
        end
        table.sort(items, function(a, b) return a.key < b.key end)
        staged = items
    end)
    if not ok or not staged then
        Diag("fight.migrate", "failed, old list untouched: " .. tostring(err))
        return migTries >= 4 and "failed" or false
    end

    H.Quiet(true)
    local newest
    for _, it in ipairs(staged) do
        local _, row = H.Add("f", it.f)
        if row and it.sid and (not newest or it.sid > newest.sid) then
            local dur
            for _, s in ipairs(sessions or {}) do if s.id == it.sid then dur = s.dur end end
            newest = { e = root.epoch, sid = it.sid, seq = row.seq, ms = dur }
        end
    end
    if newest then H.State().last = newest end
    local cf = ns.cdb and ns.cdb.fights
    if type(cf) == "table" and type(cf.list) == "table" then
        cf.old = cf.list                               -- kept for one release
        cf.list = nil
    end
    root.mig = 1                                       -- last: a failure above leaves everything as it was
    H.Quiet(false)
    Diag("fight.migrate", ("%d rows from the old list and the meter"):format(#staged))
    return true
end

-- At login or reload: has the meter been reset since the last row, and does
-- it hold fights we never recorded?
local function Reconcile()
    if H.readOnly or acc or InCombatLockdown() then return end
    local list = Sessions()
    if not list then return end
    local root = H.Root()
    local last = LastState()
    if last then
        local found
        for _, s in ipairs(list) do if s.id == last.sid then found = s end end
        if not found or (found.dur and last.ms and found.dur + 1 < last.ms) then
            root.epoch = root.epoch + 1
            H.State().last = nil
            last = nil
            Diag("fight.epoch", "meter was reset while away; epoch " .. root.epoch)
        end
    end
    local strays = {}
    for _, s in ipairs(list) do
        if not last or s.id > last.sid then strays[#strays + 1] = s end
    end
    if #strays > 0 then
        H.Quiet(true)
        local n = Backfill(strays)
        H.Quiet(false)
        Diag("fight.backfill", ("%d unrecorded sessions read back"):format(n))
    end
end

local function Login()
    ns:AfterCombat("fights.login", Safe("migrate", function()
        local done = Migrate()
        if done ~= true then
            if done == false then C_Timer.After(8, Login) end
            return
        end
        local ok, err = pcall(Reconcile)
        if not ok then Diag("fight.reconcile", tostring(err)) end
    end))
end

-------------------------------------------------------------------------------
-- Module
-------------------------------------------------------------------------------
local function Flush()
    -- logging out with pulls the meter never explained: keep their time
    if not acc or H.readOnly then return end
    if pull then
        pull.dur, pull.at = math.max(0, GetTime() - pull.t), time()
        acc.pulls[#acc.pulls + 1] = pull
        pull = nil
    end
    local total = 0
    for _, p in ipairs(acc.pulls) do total = total + p.dur end
    if total >= MIN_LIST then H.Add("f", (Compose(nil, acc.pulls, acc.sets, nil, acc.deaths))) end
    acc = nil
end

local entered
local events = {
    PLAYER_REGEN_DISABLED = Safe("start", function() PullStart(false) end),
    PLAYER_REGEN_ENABLED = Safe("end", PullEnd),
    PLAYER_ENTERING_WORLD = Safe("login", function()
        if entered then return end
        entered = true
        -- a reload in the middle of a fight: count from here, honestly short
        if InCombatLockdown() and not pull then PullStart(true) end
        C_Timer.After(3, Login)
    end),
    PLAYER_LOGOUT = function() pcall(Flush) end,
    PLAYER_DEAD = function() if acc then acc.deaths = acc.deaths + 1 end end,
    NAME_PLATE_UNIT_ADDED = function(_, unit)
        if type(unit) == "string" then Consider(unit) end
    end,
    PLAYER_TARGET_CHANGED = function() Consider("target") end,
    ENCOUNTER_START = function(_, id, name)
        id, name = Plain(id), Plain(name)
        encounter = { id = type(id) == "number" and id or nil, name = type(name) == "string" and name or nil }
    end,
    ENCOUNTER_END = function()
        -- the read after the fight still needs it; clear it a little later
        local e = encounter
        C_Timer.After(15, function() if encounter == e then encounter = nil end end)
    end,
}

H.OnChange(function(kind)
    -- what is worked out per row stays (a rewritten row is a new table);
    -- only the comparisons can change when a fight is added
    if kind == "f" then usualCache = setmetatable({}, { __mode = "k" }) end
end)
H.BeforePrune(function() F.CloseDays() end)

ns:RegisterModule("Fights", {
    events = events,
    onInit = function()
        -- the old on / off switch lived with the character
        local cf = ns.cdb and ns.cdb.fights
        if type(cf) == "table" and type(cf.chat) == "boolean" then
            if type(ns.db.fights) ~= "table" then ns.db.fights = {} end
            ns.db.fights.chat = cf.chat and "all" or "off"
            cf.chat = nil
        end
    end,
    slash = {
        fight = {
            desc = "fight report: the last five, or all / notable / off for the chat line",
            usage = "/sb fight [all|notable|off]",
            run = function(args)
                local a = (args or ""):match("^%s*(%S*)"):lower()
                if a == "on" then a = "all" end
                if a == "all" or a == "notable" or a == "off" then
                    ns:SetOption("fights.chat", a)
                    ns:Print(a == "all" and "Fight report in chat: every fight."
                        or a == "notable" and "Fight report in chat: bosses, fights of 20 seconds or more, and results outside your usual range."
                        or "Fight report in chat: off. /sb fight still lists them.")
                    return
                end
                local rows, list = H.Rows("f"), {}
                for i = #rows, 1, -1 do
                    if F.Listable(rows[i]) then
                        table.insert(list, 1, rows[i])
                        if #list >= 5 then break end
                    end
                end
                if pendingRow then list[#list + 1] = pendingRow end
                if #list == 0 then
                    ns:Print("No fight recorded yet (fights under 8 seconds are not listed).")
                    return
                end
                for _, row in ipairs(list) do Say(row) end
            end,
        },
    },
    dump = function()
        local list = Sessions()
        local last = LastState()
        local rows = H.Rows("f")
        return {
            ("meter %s, sessions %s, epoch %s, last session %s, rows %d, chat %s"):format(
                Meter() and "present" or "missing", list and tostring(#list) or "not readable",
                tostring(H.Root().epoch), last and tostring(last.sid) or "none", #rows, ChatMode()),
            ("waiting for the meter: %s; events: restriction %s, unit died %s, party kill %s"):format(
                acc and (#acc.pulls .. " pulls") or "no", tostring(F.hasRestrictionEvent), tostring(F.hasUnitDied), tostring(F.hasPartyKill)),
        }
    end,
})
F.hasRestrictionEvent = ns:On("ADDON_RESTRICTION_STATE_CHANGED", Safe("poke", Poke)) and true or false
F.hasUnitDied = ns:On("UNIT_DIED", function(_, guid) OnDeath(guid, false) end) and true or false
F.hasPartyKill = ns:On("PARTY_KILL", function(_, _, target) OnDeath(target, true) end) and true or false
ns:On("DAMAGE_METER_RESET", function()
    local root = H.Root()
    root.epoch = root.epoch + 1
    H.State().last = nil
end)

-- for the test harness only
F._Compose, F._Migrate, F._Reconcile, F._Sessions = Compose, Migrate, Reconcile, Sessions
