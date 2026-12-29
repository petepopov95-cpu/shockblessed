-------------------------------------------------------------------------------
-- Shockblessed -- Planner.lua
--
-- The Activities section: pick something to chase and follow it step by
-- step, with every step ticked off from your quest log, bags, equipped gear,
-- zone, skills and money (RXP/RXPLite.lua).
--
--   RestedXP guides   the Soulforge Set Guide (Parts 1-4), attunements and
--                     keys, imported from RestedXP Guides as they are
--   Gear upgrades     every S/A piece that beats what you wear, grouped by
--                     where it comes from (dungeon, Tier 0.5, craft, Reals
--                     vendor, reputation, raids); a goal writes the steps
--                     (key, travel, boss, craft, AH, Reals, reputation, equip)
--   Transmog          the pieces you picked on the Transmog page
--   Gold              a gold target with one of the Gold page's farms
--   Any item          /sb goal <item link or id>
--
-- Goals are written in RestedXP's step format, so one runner shows them all.
-- Saved per character in ShockblessedCharDB.planner.
-------------------------------------------------------------------------------
local _, ns = ...

local PL = {}
ns.Planner = PL

local T = ns.Theme
local C = T.C
local X = ns.RXPLite
local GAP = 12

local function DB()
    local cdb = ns.cdb
    if not cdb then return { goals = {} } end
    cdb.planner = cdb.planner or {}
    cdb.planner.goals = cdb.planner.goals or {}
    if cdb.planner.chat == nil then cdb.planner.chat = true end
    if cdb.planner.autoPin == nil then cdb.planner.autoPin = true end
    return cdb.planner
end
PL.DB = DB

-------------------------------------------------------------------------------
-- Data lookups
-------------------------------------------------------------------------------
local SLOT_INV = {
    ["Head"] = { 1 }, ["Neck"] = { 2 }, ["Shoulders"] = { 3 }, ["Back"] = { 15 }, ["Chest"] = { 5 },
    ["Wrists"] = { 9 }, ["Hands"] = { 10 }, ["Waist"] = { 6 }, ["Legs"] = { 7 }, ["Feet"] = { 8 },
    ["Rings"] = { 11, 12 }, ["Trinkets"] = { 13, 14 }, ["Main hand (2H)"] = { 16 },
    ["Main hand (1H + shield)"] = { 16 }, ["Off hand (shield)"] = { 17 }, ["Relic (libram)"] = { 18 },
}
PL.SLOT_INV = SLOT_INV

-- where each instance is entered, the key it needs and RestedXP's key guide
local INSTANCES = {
    ["Stratholme"] = { zone = "Eastern Plaguelands", x = 27.0, y = 11.5, map = 1423, note = "Main gate (Live side); the service entrance (Undead side) is on the east wall" },
    ["Scholomance"] = { zone = "Western Plaguelands", x = 69.7, y = 73.2, map = 1422, key = 13704, keyName = "Skeleton Key", guide = "Scholomance Key (A)" },
    ["Upper Blackrock Spire"] = { zone = "Burning Steppes", note = "Blackrock Mountain, through the Burning Steppes", key = 12344, keyName = "Seal of Ascension", guide = "Upper Blackrock Spire Key" },
    ["UBRS"] = "Upper Blackrock Spire",
    ["Lower Blackrock Spire"] = { zone = "Burning Steppes", note = "Blackrock Mountain, through the Burning Steppes" },
    ["LBRS"] = "Lower Blackrock Spire",
    ["Blackrock Depths"] = { zone = "Burning Steppes", note = "Blackrock Mountain", key = 11000, keyName = "Shadowforge Key", guide = "Blackrock Depths Key", keyOptional = true },
    ["Dire Maul"] = { zone = "Feralas", note = "Dire Maul in central Feralas", key = 18249, keyName = "Crescent Key", guide = "Dire Maul Key", keyOptional = true },
    -- the three wings are three instances with their own bosses: one run is one wing
    ["Dire Maul North"] = { zone = "Feralas", note = "Dire Maul, the north wing (Gordok ogres)", key = 18249, keyName = "Crescent Key", guide = "Dire Maul Key", keyOptional = true },
    ["Dire Maul East"] = { zone = "Feralas", note = "Dire Maul, the east wing (Warpwood Quarter)" },
    ["Dire Maul West"] = { zone = "Feralas", note = "Dire Maul, the west wing (Capital Gardens)", key = 18249, keyName = "Crescent Key", guide = "Dire Maul Key", keyOptional = true },
    ["Molten Core"] = { zone = "Burning Steppes", note = "Blackrock Depths, then the portal", guide = "Molten Core Attunement" },
    ["Onyxia's Lair"] = { zone = "Dustwallow Marsh", guide = "Onyxia Attunement (A)" },
    ["Blackwing Lair"] = { zone = "Burning Steppes", guide = "Blackwing Lair Attunement" },
    ["Zul'Gurub"] = { zone = "Stranglethorn Vale", raid = true },
    ["Hyjal Summit"] = { raid = true }, ["Barrow Deeps"] = { raid = true },
    ["Maraudon"] = { zone = "Desolace" }, ["Shaper's Terrace"] = {},
    ["Blackmaw Hold"] = {}, ["Gnomeregan"] = { zone = "Dun Morogh" }, ["Zul'Farrak"] = { zone = "Tanaris" },
}
INSTANCES["Molten Core"].raid, INSTANCES["Onyxia's Lair"].raid, INSTANCES["Blackwing Lair"].raid = true, true, true
local function Instance(name)
    local i = INSTANCES[name]
    if type(i) == "string" then name = i i = INSTANCES[i] end
    return i, name
end

-- the instance a source text starts with: "Stratholme, Cannon Master Willey"
local function MatchInstance(src)
    local best
    for key in pairs(INSTANCES) do
        if src:sub(1, #key) == key and (not best or #key > #best) then best = key end
    end
    if best then
        local inst, canon = Instance(best)
        local rest = src:sub(#best + 1):gsub("^[,%s]+", "")
        return inst, canon, rest ~= "" and rest or nil
    end
    local place, boss = src:match("^([^,;:]+), ([^;]+)$")
    if place and #place <= 28 then return {}, place, boss end
    return nil
end

local FACTIONS = {
    ["Silverwing Sentinels"] = { id = 890, how = "Warsong Gulch" },
    ["Stormpike Guard"] = { id = 730, how = "Alterac Valley" },
    ["Argent Dawn"] = { id = 529 }, ["Timbermaw Hold"] = { id = 576 }, ["Thorium Brotherhood"] = { id = 59 },
    ["Hydraxian Waterlords"] = { id = 749 }, ["Cenarion Circle"] = { id = 609 }, ["Zandalar Tribe"] = { id = 270 },
}
local REALS_PIN = { zone = "Stranglethorn Vale", map = 1434, x = 28.4, y = 75.8 }   -- Pix Xizzix, Booty Bay

local gearIndex
local function GearIndex()
    if gearIndex then return gearIndex end
    gearIndex = {}
    local G = ns.GearData or {}
    for _, list in ipairs({ G.gear or {}, G.raid or {} }) do
        for _, g in ipairs(list) do
            for _, o in ipairs(g.options or {}) do
                if o.id and not gearIndex[o.id] then gearIndex[o.id] = { opt = o, slot = g.slot } end
            end
        end
    end
    return gearIndex
end
PL.GearInfo = function(id) return GearIndex()[id] end

local GRADE_RANK = { S = 1, A = 2, B = 3, C = 4, X = 6 }
local function GradeOf(id)
    local e = id and GearIndex()[id]
    return e and e.opt.grade
end
local function Better(a, b) return (GRADE_RANK[a or ""] or 5) < (GRADE_RANK[b or ""] or 5) end

local function Icon(id)
    local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if id and fn then
        local ok, _, _, _, _, icon = pcall(fn, id)
        if ok and icon then return icon end
    end
    return 134400
end

-- which Soulforge part gives this item (RoadmapData chain step = part)
local function SoulforgePart(id)
    local R = ns.RoadmapData
    for _, s in ipairs((R and R.slots) or {}) do
        local t0 = s.t0
        if t0 and t0.soul and t0.soul.id == id then return t0.step end
    end
    return nil
end
local PART_NAMES = { "Part 1: Bracers", "Part 2: Belt & Gloves", "Part 3: Pants, Shoulders & Boots", "Part 4: Helm & Chest" }

--- Where an item comes from, read from its GearData source text.
--- kind: t05 / reals / rep / craft / ah / inst / tier / other; group = the
--- heading it is listed under in Activities.
function PL.Classify(id, src)
    src = src or ""
    local c = { src = src }
    local low = src:lower()
    local skill, lvl = src:match("(%a+) (%d+) craft")
    local faction = src:match("^(.-) Exalted")
    c.part = SoulforgePart(id)
    if c.part or src:find("Tier 0%.5 quest") then
        c.kind, c.group, c.rank = "t05", "Tier 0.5 chain (Soulforge Set Guide)", 2
    elseif tonumber(src:match("(%d+) Reals")) then
        c.kind, c.group, c.rank, c.reals = "reals", "Reals vendor: Pix Xizzix, Booty Bay", 4, tonumber(src:match("(%d+) Reals"))
    elseif faction and faction ~= "" then
        c.kind, c.group, c.rank, c.faction = "rep", "Reputation", 5, faction
    elseif skill then
        c.kind, c.group, c.rank, c.skill, c.level = "craft", "Crafted or auction house", 3, skill, lvl
    elseif low:find("world drop") or low:find("boe") or low:find("auction") or low:find("^craft") then
        c.kind, c.group, c.rank = "ah", "Crafted or auction house", 3
    elseif low:find("^tier 1") then
        c.kind, c.group, c.rank = "tier", "Raids", 6
    else
        local inst, name, rest = MatchInstance(src)
        if inst then
            c.kind, c.inst, c.instName, c.boss = "inst", inst, name, rest
            c.group, c.rank = inst.raid and "Raids" or name, inst.raid and 6 or 1
        else
            c.kind, c.group, c.rank = "other", "Other", 7
        end
    end
    return c
end

-------------------------------------------------------------------------------
-- Writing goals as guide text
-------------------------------------------------------------------------------
local function Esc(s) return (tostring(s or ""):gsub("[\r\n]", " ")) end

local function Header(lines, subgroup, name)
    lines[#lines + 1] = "#forever"
    lines[#lines + 1] = "#group Shockblessed Planner"
    lines[#lines + 1] = "#subgroup " .. subgroup
    lines[#lines + 1] = "#name " .. Esc(name)
end

local function Travel(lines, inst, instName)
    if not inst or not inst.zone then return end
    lines[#lines + 1] = "step"
    lines[#lines + 1] = "    #completewith next"
    if inst.x then
        lines[#lines + 1] = ("    .goto %d/0,0,0--c:%s,%.1f,%.1f"):format(inst.map or 0, inst.zone, inst.x, inst.y)
    end
    -- standing inside the place itself counts as having travelled there
    lines[#lines + 1] = "    #arrive " .. Esc(instName)
    lines[#lines + 1] = ("    .zone %s >>Travel to |cFFfa9602%s|r (%s)%s"):format(inst.zone, instName, inst.zone,
        inst.note and (". " .. inst.note) or "")
end

-- The door key is a note on the step, not a step of its own: one key holder
-- opens the door for the whole group, so a missing key must not block the plan.
local function KeyNote(lines, inst)
    if not (inst and inst.key) or inst.keyOptional then return end
    if X.Count(inst.key) > 0 then return end
    lines[#lines + 1] = ("    +The door needs the |cRXP_LOOT_%s|r: yours or one group member's is enough. RestedXP's \"%s\" guide below the goals gets you your own"):format(
        inst.keyName or "key", inst.guide or "key")
end

--- Steps to get one item. `info` = { name, src, slot, cost, transmog }.
function PL.ItemText(id, info)
    info = info or {}
    local gi = GearIndex()[id]
    local opt = gi and gi.opt or {}
    local name = info.name or opt.name or X.ItemName(id)
    local src = info.src or opt.src or ""
    local slot = info.slot or (gi and gi.slot)
    local lines = {}
    Header(lines, info.transmog and "Transmog" or "Gear", name)
    local c = PL.Classify(id, src)
    local ah = opt.cost and (". Auction house: about " .. opt.cost .. "g") or ""
    local function Step(...)
        lines[#lines + 1] = "step"
        for i = 1, select("#", ...) do lines[#lines + 1] = "    " .. (select(i, ...)) end
    end

    if c.kind == "t05" then
        Step((">>A Tier 0.5 quest reward: follow RestedXP's Soulforge Set Guide%s (pick it under RestedXP guides below). It ticks off here too"):format(
            c.part and (", |cRXP_WARN_" .. (PART_NAMES[c.part] or "") .. "|r") or ""),
            (".collect %d,1"):format(id))
    elseif c.kind == "reals" then
        local cur = ns.GuideData and ns.GuideData.currency
        Step((".currency %d,%d,%d >>Earn %d |cRXP_WARN_%s|r. Bank what you cannot carry: the carry cap is reported at 165 to 250"):format(
            cur and cur.id or 0, c.reals, id, c.reals, "Tarnished Undermine Reals"))
        Travel(lines, REALS_PIN, "Booty Bay")
        Step((".goto %d/0,0,0--c:%s,%.1f,%.1f"):format(REALS_PIN.map, REALS_PIN.zone, REALS_PIN.x, REALS_PIN.y),
            (".collect %d,1 >>Buy it from |cRXP_FRIENDLY_Pix Xizzix|r in Booty Bay for %d Reals"):format(id, c.reals))
    elseif c.kind == "rep" then
        local f = FACTIONS[c.faction]
        if f then
            Step((".reputation %d,exalted >>Reach |cRXP_WARN_Exalted|r with the %s%s"):format(f.id, c.faction, f.how and (" (" .. f.how .. ")") or ""))
        else
            Step((">>Reach Exalted with the %s"):format(Esc(c.faction)))
        end
        Step((".collect %d,1 >>Buy it from the %s quartermaster"):format(id, Esc(c.faction)))
    elseif c.kind == "craft" then
        local rank = X.SkillRank(c.skill)
        if rank then
            Step((".skill %s,%s >>Raise %s to %s"):format(c.skill, c.level, c.skill, c.level))
            Step((".collect %d,1 >>Craft it (%s %s)%s"):format(id, c.skill, c.level,
                opt.cost and (", or buy it on the auction house for about " .. opt.cost .. "g") or ""))
        else
            Step((".collect %d,1 >>It is a %s %s craft you do not have: buy it on the |cRXP_BUY_auction house|r%s or ask a crafter in trade chat"):format(
                id, c.skill, c.level, opt.cost and (" (about " .. opt.cost .. "g)") or ""))
        end
    elseif c.kind == "ah" then
        Step((".collect %d,1 >>%s. Watch the |cRXP_BUY_auction house|r%s"):format(id, Esc(src), opt.cost and (": about " .. opt.cost .. "g") or ""))
    elseif c.kind == "inst" then
        Travel(lines, c.inst, c.instName)
        local boss = c.boss and Esc(c.boss)
        local low = (boss or ""):lower()
        local d = opt.drop
        local kind = d and d.kind
        local how
        if kind == "quest" then
            how = ("A reward of the quest |cRXP_WARN_%s|r in |cFFfa9602%s|r: certain once you hold the quest, never without it"):format(Esc(d.questName), c.instName)
        elseif kind == "summon" or low:find("valthalak") or low:find("kormok") or low:find("isalien") then
            how = ("Kill |cRXP_ENEMY_%s|r in |cFFfa9602%s|r and loot it. A summoned boss: only someone holding the brazier from the Tier 0.5 chain (Soulforge Set Guide, Part 4) can call it"):format(boss or "the boss", c.instName)
        elseif kind == "rare" then
            how = ("Kill |cRXP_ENEMY_%s|r in |cFFfa9602%s|r and loot it. A rare spawn: not there on every run"):format(boss or "the boss", c.instName)
        elseif kind == "event" then
            how = ("|cFFfa9602%s|r: %s. Only %s"):format(c.instName, boss or "an event", Esc(d.cond or "on some runs"))
        elseif not boss then
            how = ("It drops in |cFFfa9602%s|r"):format(c.instName)
        elseif low:find("demise") or low:find("chain") or low:find("quest") or low:find("tribute") then
            how = ("|cFFfa9602%s|r: %s. A quest or event reward, not a plain boss drop"):format(c.instName, boss)
        else
            how = ("Kill |cRXP_ENEMY_%s|r in |cFFfa9602%s|r and loot it"):format(boss, c.instName)
        end
        Step((".collect %d,1 >>%s%s"):format(id, how, ah))
        KeyNote(lines, c.inst)
        if opt.oneOf then lines[#lines + 1] = "    +|cRXP_WARN_" .. Esc(opt.oneOf) .. "|r" end
    elseif src ~= "" then
        Step((".collect %d,1 >>%s%s"):format(id, Esc(src), ah))
    else
        Step((".collect %d,1 >>Get it: the source is not in Shockblessed's data. Check the item on Wowhead (Forever) or the auction house"):format(id))
    end
    if opt.check then
        lines[#lines + 1] = "    +|cRXP_WARN_The guides disagree on where this comes from: check the item in game first|r"
    end

    lines[#lines + 1] = "step"
    if info.transmog then
        lines[#lines + 1] = ("    .itemcount %d,1 >>Keep it in your bags and pick it on the Transmog page"):format(id)
    else
        local inv = slot and SLOT_INV[slot]
        lines[#lines + 1] = ("    .equip %d,%d >>Equip it%s"):format(inv and inv[1] or 0, id,
            inv and #inv > 1 and " (either slot)" or "")
    end
    return table.concat(lines, "\n"), name
end

--- A gold target with one Gold page farm.
function PL.GoldText(mod, goal)
    local lines = {}
    local target = goal and goal.gold or 500
    Header(lines, "Gold", ("%dg%s"):format(target, goal and goal.name and (" for " .. goal.name) or ""))
    local pin = mod.pins and mod.pins[1]
    if pin then
        lines[#lines + 1] = "step"
        lines[#lines + 1] = "    #completewith next"
        lines[#lines + 1] = ("    .goto %d/0,0,0--c:%s,%.1f,%.1f"):format(pin[3] or 0, pin[2], pin[4], pin[5])
        lines[#lines + 1] = ("    .zone %s >>Travel to |cFFfa9602%s|r: %s"):format(pin[2], pin[2], Esc(pin[1]))
    end
    lines[#lines + 1] = "step"
    lines[#lines + 1] = ("    .money %d >>Farm |cRXP_WARN_%s|r until you have %dg"):format(target, Esc(mod.name), target)
    for _, s in ipairs(mod.steps or {}) do lines[#lines + 1] = "    +" .. Esc(s) end
    if goal and goal.id then
        lines[#lines + 1] = "step"
        lines[#lines + 1] = ("    .collect %d,1 >>Buy |cRXP_LOOT_%s|r on the |cRXP_BUY_auction house|r"):format(goal.id, Esc(goal.name))
        if goal.equip then
            lines[#lines + 1] = "step"
            lines[#lines + 1] = ("    .equip %d,%d >>Equip it"):format(goal.equip, goal.id)
        end
    end
    return table.concat(lines, "\n")
end

-------------------------------------------------------------------------------
-- Goals
-------------------------------------------------------------------------------
-- goal = { key, kind = "rxp"|"item"|"transmog"|"gold", id, mod, title }
local function GoalKey(goal)
    if goal.kind == "rxp" then return goal.key end
    if goal.kind == "gold" then return "goal:gold:" .. tostring(goal.mod) end
    return ("goal:%s:%d"):format(goal.kind, goal.id or 0)
end

-- (re)writes a goal's text; returns the runner key
function PL.Materialize(goal)
    if goal.kind == "rxp" then return goal.key end
    local key = GoalKey(goal)
    local text
    if goal.kind == "item" or goal.kind == "transmog" then
        text = PL.ItemText(goal.id, { transmog = goal.kind == "transmog", name = goal.name, src = goal.src })
    elseif goal.kind == "gold" then
        local GD = ns.GoldData
        local mod
        for _, m in ipairs((GD and GD.modules) or {}) do if m.key == goal.mod then mod = m end end
        if not mod then return nil end
        text = PL.GoldText(mod, GD.Goal())
    end
    if text then X.SetGenerated(key, text) end
    return key
end

function PL.Add(goal, activate)
    local db = DB()
    goal.key = GoalKey(goal)
    local found
    for _, g in ipairs(db.goals) do if g.key == goal.key then found = g end end
    if not found then
        table.insert(db.goals, 1, goal)
        found = goal
    end
    if activate ~= false then db.active = goal.key end
    PL.Materialize(found)
    PL.lastCurrent = nil
    return found
end

function PL.Remove(key)
    local db = DB()
    for i = #db.goals, 1, -1 do
        local g = db.goals[i]
        if g.key == key then
            table.remove(db.goals, i)
            -- a goal we wrote takes its hand ticks with it; a RestedXP guide
            -- keeps them (it stays in the list below with its progress)
            if g.kind ~= "rxp" then X.ResetTicks(key) end
        end
    end
    if db.active == key then db.active = db.goals[1] and db.goals[1].key or nil end
    PL.lastCurrent = nil
end

--- Makes a saved goal the active one. Returns true when it is.
function PL.Activate(key)
    local db = DB()
    for _, g in ipairs(db.goals) do
        if g.key == key then
            db.active = key
            PL.lastCurrent = nil
            PL.Materialize(g)
            return true
        end
    end
    -- not saved yet but a RestedXP guide we know: save and start it
    local guide = type(key) == "string" and X.Get(key)
    if guide and not guide.generated then
        PL.Add({ kind = "rxp", key = key, title = guide.name })
        return true
    end
    return false
end

function PL.Active()
    local db = DB()
    if not db.active then return nil end
    for _, g in ipairs(db.goals) do
        if g.key == db.active then return g, PL.Materialize(g) end
    end
    return nil
end

local function GoalTitle(goal)
    if goal.kind == "gold" and ns.GoldData then       -- the amount follows the goal you set
        for _, m in ipairs(ns.GoldData.modules) do
            if m.key == goal.mod then return ("%dg: %s"):format(ns.GoldData.Goal().gold, m.name) end
        end
    end
    if goal.title then return goal.title end
    local g = X.Get(PL.Materialize(goal) or "")
    return g and g.name or "?"
end

--- Saved goals you could pick up again, when none is active: the unfinished
--- ones, most progressed first. { key, title, done, total }. Empty while a
--- goal is active.
function PL.Resumable()
    local out = {}
    local db = DB()
    if PL.Active() then return out end
    for _, goal in ipairs(db.goals) do
        local ok, key = pcall(PL.Materialize, goal)
        if ok and key then
            local _, _, done, total = X.Evaluate(key)
            if total and total > 0 and (done or 0) < total then
                out[#out + 1] = { key = goal.key, title = GoalTitle(goal), done = done or 0, total = total }
            end
        end
    end
    table.sort(out, function(a, b)
        local ra, rb = a.done / a.total, b.done / b.total
        if ra ~= rb then return ra > rb end
        if a.done ~= b.done then return a.done > b.done end
        return a.title < b.title
    end)
    return out
end

-- Where a goal takes you next: a dungeon when we can tell, else the zone of
-- its next step. Goals with the same answer can be done on one trip.
local instNames
local function Destination(goal, key)
    if goal.kind == "item" or goal.kind == "transmog" then
        local gi = GearIndex()[goal.id]
        local c = PL.Classify(goal.id, goal.src or (gi and gi.opt.src) or "")
        if c.kind == "inst" and c.instName then return c.instName end
    end
    local steps, cur = X.Evaluate(key or "")
    if not (steps and cur) then return nil end
    if not instNames then
        instNames = {}
        for name in pairs(INSTANCES) do
            if #name >= 4 then instNames[#instNames + 1] = name end
        end
        table.sort(instNames, function(a, b) return #a > #b end)
    end
    local zone
    local seen = 0
    for i = cur, #steps do
        local s = steps[i]
        if s.state ~= "done" and s.state ~= "skipped" then
            seen = seen + 1
            if seen > 3 then break end
            -- a dungeon named in the step's own words wins
            for _, e in ipairs(s.elements) do
                local t = e.text
                if type(t) == "string" then
                    for _, name in ipairs(instNames) do
                        if t:find(name, 1, true) then
                            local _, canon = Instance(name)
                            return canon
                        end
                    end
                end
                if not zone and e.tag == "zone" then zone = e.zone end
            end
            if not zone and s.pins and s.pins[1] then zone = s.pins[1].zone end
        end
    end
    return zone
end
PL.Destination = Destination

-------------------------------------------------------------------------------
-- Live: auto pin and a chat line when the step changes
-------------------------------------------------------------------------------
local function StepLine(step)
    for _, e in ipairs(step.elements) do
        local t = X.ElementText(e)
        if t and not e.done then return t end
    end
    local e = step.elements[1]
    return e and X.ElementText(e) or "next step"
end

function PL.Check()
    local goal, key = PL.Active()
    if not key then return end
    local steps, cur, done, total = X.Evaluate(key)
    PL.state = { key = key, cur = cur, done = done, total = total }
    local marker = key .. "#" .. tostring(cur)
    if PL.lastCurrent == marker then return end
    local first = PL.lastCurrent == nil
    PL.lastCurrent = marker
    -- Each step is announced once a session. One that merely comes back (you
    -- sold the item, left the zone, unticked it) gets no second chat line and
    -- does not move the map pin again.
    PL.said = PL.said or {}
    local tag = key .. "#" .. (cur and tostring(steps and steps[cur] and steps[cur].id or cur) or "done")
    local again = PL.said[tag]
    PL.said[tag] = true
    if first or not steps or again then return end
    local db = DB()
    if not cur then
        if db.chat then ns:Print(("%s: done."):format(GoalTitle(goal))) end
        return
    end
    local step = steps[cur]
    if db.chat then
        local plain = StepLine(step):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")
        ns:Print(("next (%d/%d): %s"):format(done + 1, total, plain))
    end
    -- the third argument: only over a pin we set ourselves, never over yours
    if db.autoPin and step.pins then X.Pin(step, true, true) end
end

-------------------------------------------------------------------------------
-- The page
-------------------------------------------------------------------------------
local function Para(parent, x, y, width, text, kind)
    local fs = T.Text(parent, kind or "body", "OVERLAY", true)
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetWidth(width)
    fs:SetText(text)
    return fs, math.max(12, math.ceil(fs:GetStringHeight() or 12))
end

local function Rebuild() if ns.Guide then ns.Guide:Rebuild() end end

PL.showAll = false

local STATE_MARK = {
    done = { "|TInterface\\RaidFrame\\ReadyCheck-Ready:14|t", C.text3 },
    current = { "|TInterface\\ChatFrame\\ChatFrameExpandArrow:14|t", C.text },
    ["next"] = { "|TInterface\\ChatFrame\\ChatFrameExpandArrow:14|t", C.text },
    todo = { "·", C.text2 },
    skipped = { "–", C.text3 },
}

local function StepRow(parent, step, y, width, key)
    local mark = STATE_MARK[step.state] or STATE_MARK.todo
    local active = step.state == "current" or step.state == "next"
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", 12, y)
    f:SetWidth(width)
    if active then
        T.Fill(f, C.teal, 0.10, "BACKGROUND")
        local bar = f:CreateTexture(nil, "ARTWORK")
        bar:SetPoint("TOPLEFT")
        bar:SetPoint("BOTTOMLEFT")
        bar:SetWidth(3)
        bar:SetColorTexture(C.teal[1], C.teal[2], C.teal[3], 1)
    end
    local num = T.Text(f, "meta")
    num:SetPoint("TOPLEFT", 8, -5)
    num:SetText(mark[1] .. " " .. step.index)
    local x, h = 58, 5
    local tw = width - x - 8
    for _, e in ipairs(step.elements) do
        local t = X.ElementText(e)
        if t then
            if e.done == true then t = t .. "  " .. T.Hex("good", "done") end
            if e.done == false and e.prog then t = t .. "  " .. T.Hex("warn", e.prog) end
            local fs, lh = Para(f, x, -h, tw, t, active and "body" or "meta")
            if step.state == "done" or step.state == "skipped" then fs:SetTextColor(C.text3[1], C.text3[2], C.text3[3]) end
            h = h + lh + 3
        end
    end
    local extra = {}
    if step.who then extra[#extra + 1] = "Target: " .. table.concat(step.who, ", ") end
    local pin = step.pins and step.pins[1]
    if pin then extra[#extra + 1] = ("%s %.1f, %.1f"):format(pin.zone or "?", pin.x, pin.y) end
    if step.state == "skipped" then extra[#extra + 1] = "not for you now (quest state)" end
    if #extra > 0 then
        local _, lh = Para(f, x, -h, tw, T.Hex("text3", table.concat(extra, "   ·   ")), "small")
        h = h + lh + 3
    end
    h = math.max(h + 4, 24)
    f:SetHeight(h)
    if pin then
        f:EnableMouse(true)
        f:SetScript("OnMouseUp", function() X.Pin(step) end)
        T.Tip(f, "Step " .. step.index, "Click to put a pin on your map.")
    end
    return h
end

local function ActiveCard(parent, y, width)
    local goal, key = PL.Active()
    if not key then
        local card = T.Card(parent, "No activity yet", "pick one below")
        card:SetPoint("TOPLEFT", 0, y)
        card:SetWidth(width)
        local _, h = Para(card, 14, card.top, width - 28,
            "Pick a RestedXP guide (the Soulforge set, attunements, keys), a gear piece, a transmog piece or a gold goal. "
            .. "Each step ticks itself off from your quest log, bags, gear and zone; talk-to and kill steps get a Done button.", "body")
        card:SetHeight(-card.top + h + 14)
        return card:GetHeight()
    end
    local steps, cur, done, total = X.Evaluate(key)
    local g = X.Get(key)
    local card = T.Card(parent, g and g.name or "?", ("%d of %d steps"):format(done or 0, total or 0))
    card:SetPoint("TOPLEFT", 0, y)
    card:SetWidth(width)
    local cy = card.top
    local sub = T.Text(card, "meta")
    sub:SetPoint("TOPLEFT", 14, cy)
    sub:SetText((g and g.subgroup or "") .. (g and g.generated and "  ·  written by Shockblessed from your gear" or "  ·  RestedXP guide"))
    cy = cy - 16
    local bar = T.Bar(card, 6)
    bar:SetPoint("TOPLEFT", 14, cy)
    bar:SetWidth(width - 28)
    bar:Set(done or 0, math.max(1, total or 1), nil, (cur == nil) and C.good or C.teal)
    cy = cy - 16

    -- buttons
    local bx = 14
    local function Btn(text, style, fn, tip)
        local b = T.Button(card, text, style, nil, fn, 24)
        b:SetPoint("TOPLEFT", bx, cy)
        bx = bx + b:GetWidth() + 6
        if tip then T.Tip(b, text, tip) end
        return b
    end
    if cur then
        Btn("Step done", "primary", function() X.Tick(key, steps[cur].index, true) PL.Check() Rebuild() end,
            "For steps the game cannot tell me about (talk to someone, kill something). Saved per character.")
        if steps[cur].pins then Btn("Map pin", "secondary", function() X.Pin(steps[cur]) end) end
    end
    local lastTick
    for _, s in ipairs(steps or {}) do if s.ticked then lastTick = s end end
    if lastTick then Btn("Undo", "secondary", function() X.Tick(key, lastTick.index, false) Rebuild() end, "Untick the last step you marked done.") end
    if g and not g.generated and X.HasRXP() then
        Btn("Open in RestedXP", "secondary", function()
            if X.OpenInRXP(key) then ns.Guide:Status("Opened in RestedXP's window.") else ns.Guide:Status("RestedXP did not open it (see /sb debug).") end
        end, "Runs the same guide in RestedXP's own window, with its arrow and auto-accept.")
    end
    Btn(PL.showAll and "Show fewer" or "All steps", "ghost", function() PL.showAll = not PL.showAll Rebuild() end)
    Btn("Stop", "ghost", function() DB().active = nil Rebuild() end, "Keeps the goal in your list; nothing is lost.")
    cy = cy - 34

    -- steps: a window round the current one
    local from, to = 1, #(steps or {})
    if not PL.showAll and cur then
        from = math.max(1, cur - 2)
        to = math.min(#steps, cur + 9)
    elseif not PL.showAll and not cur then
        from = math.max(1, #steps - 3)
    end
    if from > 1 then
        Para(card, 14, cy, width - 28, T.Hex("text3", ("%d earlier steps"):format(from - 1)), "small")
        cy = cy - 16
    end
    for i = from, to do
        local s = steps[i]
        if s.state ~= "skipped" or PL.showAll then
            local h = StepRow(card, s, cy, width - 24, key)
            cy = cy - h - 2
        end
    end
    if to < #(steps or {}) then
        Para(card, 14, cy, width - 28, T.Hex("text3", ("%d more steps"):format(#steps - to)), "small")
        cy = cy - 16
    end
    if not cur and steps and #steps > 0 then
        Para(card, 14, cy - 4, width - 28, T.Hex("good", "All done."), "body")
        cy = cy - 24
    end
    -- the step rows hang off card; shift them right of the padding
    card:SetHeight(-cy + 10)
    return card:GetHeight()
end

local function GoalChips(parent, y, width)
    local db = DB()
    if #db.goals == 0 then return 0 end
    local head = T.Text(parent, "meta")
    head:SetPoint("TOPLEFT", 2, y)
    head:SetText("Your goals (click to switch, right-click to remove):")
    local x, cy = 0, y - 18
    -- goals that take you to the same place next stand together, with the
    -- place named, so one trip can serve them all
    local groups, order, single = {}, {}, {}
    for _, goal in ipairs(db.goals) do
        local key = PL.Materialize(goal)
        local okD, dest = pcall(Destination, goal, key)
        dest = okD and dest or nil
        local e = { goal = goal, key = key }
        if dest then
            if not groups[dest] then groups[dest] = { name = dest } order[#order + 1] = groups[dest] end
            table.insert(groups[dest], e)
        else
            single[#single + 1] = e
        end
    end
    local function Chip(e)
        local goal = e.goal
        local _, _, done, total = X.Evaluate(e.key or "")
        local label = GoalTitle(goal) .. (total and total > 0 and ("  %d/%d"):format(done, total) or "")
        local b = T.Button(parent, label, "secondary", nil, nil, 24)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnClick", function(_, btn)
            if btn == "RightButton" then PL.Remove(goal.key) else db.active = goal.key PL.lastCurrent = nil end
            Rebuild()
        end)
        b:SetSelected(db.active == goal.key)
        if x > 0 and x + b:GetWidth() > width then x, cy = 0, cy - 30 end
        b:SetPoint("TOPLEFT", x, cy)
        x = x + b:GetWidth() + 6
    end
    local any = false
    for _, g in ipairs(order) do
        if #g >= 2 then
            if any then x, cy = 0, cy - 30 end
            any = true
            local lab = T.Text(parent, "meta")
            lab:SetPoint("TOPLEFT", x, cy - 5)
            lab:SetText(T.Hex("gold", g.name) .. T.Hex("text2", (": %d goals"):format(#g)))
            x = x + math.floor((lab:GetStringWidth() or 80) + 10)
            for _, e in ipairs(g) do Chip(e) end
        else
            single[#single + 1] = g[1]
        end
    end
    if any and #single > 0 then x, cy = 0, cy - 30 end
    -- the rest keep the order they were added in
    local pos = {}
    for i, goal in ipairs(db.goals) do pos[goal] = i end
    table.sort(single, function(a, b) return (pos[a.goal] or 0) < (pos[b.goal] or 0) end)
    for _, e in ipairs(single) do Chip(e) end
    return -(cy - 24 - y)
end

local function Section(parent, y, width, title, meta)
    local card = T.Card(parent, title, meta)
    card:SetPoint("TOPLEFT", 0, y)
    card:SetWidth(width)
    return card
end

local function RXPSection(parent, y, width)
    local list = X.List()
    local card = Section(parent, y, width, "RestedXP guides", X.HasRXP() and "RestedXP installed" or "imported")
    local groups, order = {}, {}
    for _, g in ipairs(list) do
        local sg = g.subgroup or g.group
        if not groups[sg] then groups[sg] = {} order[#order + 1] = sg end
        table.insert(groups[sg], g)
    end
    local cy = card.top
    for _, sg in ipairs(order) do
        local h = T.Text(card, "name")
        h:SetPoint("TOPLEFT", 14, cy)
        h:SetText(sg)
        cy = cy - 20
        local x = 14
        for _, g in ipairs(groups[sg]) do
            local _, _, done, total = X.Evaluate(g.key)
            local complete = total and total > 0 and done == total
            local b = T.Button(card, g.name .. (total and ("  " .. T.Hex(complete and "good" or "text3", ("%d/%d"):format(done, total))) or ""), "secondary", nil, function()
                PL.Add({ kind = "rxp", key = g.key, title = g.name })
                Rebuild()
            end, 24)
            if x + b:GetWidth() > width - 14 then x, cy = 14, cy - 30 end
            b:SetPoint("TOPLEFT", x, cy)
            x = x + b:GetWidth() + 6
        end
        cy = cy - 34
    end
    if #order == 0 then
        Para(card, 14, cy, width - 28, "No guide loaded (RXP\\Guides is missing?).", "meta")
        cy = cy - 20
    end
    card:SetHeight(-cy + 4)
    return card:GetHeight()
end

local function ItemButton(parent, id, label, sub, onClick, tipLines)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(34)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(C.goldL[1], C.goldL[2], C.goldL[3], 0.07)
    local icon = T.Icon(b, 28, Icon(id))
    icon:SetPoint("LEFT", 2, 0)
    local g = GradeOf(id)
    if g then icon:SetEdge(T.GRADE[g], 0.95) end
    local n = T.Text(b, "body")
    n:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -1)
    n:SetPoint("RIGHT", -4, 0)
    n:SetText(label)
    local m = T.Text(b, "small")
    m:SetPoint("TOPLEFT", n, "BOTTOMLEFT", 0, -3)
    m:SetPoint("RIGHT", -4, 0)
    m:SetText(sub or "")
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if id and C_Item and C_Item.DoesItemExistByID and C_Item.DoesItemExistByID(id) then GameTooltip:SetItemByID(id)
        else GameTooltip:SetText(label) end
        for _, l in ipairs(tipLines or {}) do GameTooltip:AddLine(l, 1, 0.82, 0, true) end
        GameTooltip:AddLine("Click to plan it.", C.tealL[1], C.tealL[2], C.tealL[3])
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

-- Every piece that would improve a slot and that you do not own yet, grouped
-- by where it comes from: one dungeon run, the Reals vendor, a craft...
function PL.Wanted()
    local S = ns.Sheet
    local out, seen = {}, {}
    if not S then return out end
    local function add(o, r, raid)
        if not o.id or seen[o.id] or o.grade == "X" then return end
        if X.Worn(o.id) or X.Count(o.id) > 0 then return end
        -- a quest reward whose quest is handed in was not picked: it cannot be had now
        local d = o.drop
        if d and d.kind == "quest" and d.quests and X.QuestState(unpack(d.quests)) == "done" then return end
        -- a piece that would cost more set bonus than it brings is not wanted
        if S.HeldBack and S.HeldBack(r, o) then return end
        seen[o.id] = true
        out[#out + 1] = { opt = o, slot = r.def.label, raid = raid, c = PL.Classify(o.id, o.src) }
    end
    for _, r in ipairs((S.Compute())) do
        if r.pre and r.state ~= "bis" then
            for _, o in ipairs(r.pre) do
                if (o.grade == "S" or o.grade == "A") and (not r.grade or Better(o.grade, r.grade)) then add(o, r) end
            end
        end
        for _, o in ipairs(r.raid or {}) do
            -- the slots scored by stats are sorted best first: only the first that beats yours
            if o.grade == "S" and o.id ~= r.id and (not S.Beats or S.Beats(r, o)) then
                add(o, r, true)
                if o.gain then break end
            end
        end
    end
    return out
end

local function GroupMeta(c)
    if c.kind == "reals" then
        local have = ns.Pages and ns.Pages.Reals and ns.Pages.Reals()
        return have and ("you have %d Reals"):format(have) or "Reals"
    elseif c.kind == "craft" or c.kind == "ah" then
        local lw = X.SkillRank("Leatherworking")
        return lw and ("your Leatherworking: %d"):format(lw) or ""
    elseif c.kind == "inst" then
        -- what a run there is worth besides the pieces, and what it needs
        local bits = {}
        if c.inst and c.inst.key and not c.inst.keyOptional and X.Count(c.inst.key) == 0 then
            bits[#bits + 1] = (c.inst.keyName or "key") .. ": one in the group is enough"
        end
        local ran = false
        for name in pairs(PL.RunsToday()) do
            if PL.SameInstance(c.instName, name) then ran = true end
        end
        local reals = PL.RealsFor and PL.RealsFor(c.instName)
        if reals then bits[#bits + 1] = ran and "Reals earned today" or ("+" .. tostring(reals) .. " Reals today") end
        -- the hourly count only once it is close to the limit of 5
        local entries, capped = PL.EntryText(c.instName)
        if entries and PL.EntriesHour(c.instName) >= PL.ENTRY_CAP - 2 then
            bits[#bits + 1] = capped and T.Hex("bad", entries .. ": the hourly limit") or entries
        end
        return table.concat(bits, "  \194\183  ")
    elseif c.kind == "t05" then
        return "RestedXP's guide, Parts 1 to 4"
    end
    return ""
end

local function SourcesSection(parent, y, width)
    local card = Section(parent, y, width, "Gear upgrades, by source", "S and A pieces you do not own")
    local cy = card.top
    local wanted = PL.Wanted()
    local groups, order = {}, {}
    for i, w in ipairs(wanted) do
        local name = w.raid and "Raids" or w.c.group
        local g = groups[name]
        if not g then
            g = { name = name, rank = w.raid and 6 or w.c.rank, first = i, items = {}, c = w.c }
            groups[name] = g
            order[#order + 1] = g
        end
        g.items[#g.items + 1] = w
    end
    table.sort(order, function(a, b)
        if a.rank ~= b.rank then return a.rank < b.rank end
        if a.rank == 1 and #a.items ~= #b.items then return #a.items > #b.items end
        return a.first < b.first
    end)
    local colW = math.floor((width - 28 - 8) / 2)
    for _, g in ipairs(order) do
        local h = T.Text(card, "name")
        h:SetPoint("TOPLEFT", 14, cy)
        h:SetText(g.name .. T.Hex("text3", ("   %d piece%s"):format(#g.items, #g.items == 1 and "" or "s")))
        h:SetTextColor(C.heading[1], C.heading[2], C.heading[3])
        local m = T.Text(card, "small")
        m:SetPoint("TOPRIGHT", -14, cy - 2)
        m:SetJustifyH("RIGHT")
        m:SetText(g.rank == 6 and "" or GroupMeta(g.c))
        cy = cy - 22
        local col = 0
        for _, w in ipairs(g.items) do
            local o = w.opt
            local where = w.c.boss or (w.c.kind == "reals" and (w.c.reals .. " Reals")) or (w.c.kind == "rep" and (w.c.faction .. " Exalted")) or o.src or "?"
            if g.rank == 6 and w.c.instName then where = w.c.instName .. (w.c.boss and (", " .. w.c.boss) or "") end
            where = where:gsub(";.*", ""):gsub("^%u%u: ", "")      -- the tooltip has the whole note
            local b = ItemButton(card, o.id, T.Hex(o.grade or "C", (o.grade or "") .. " ") .. o.name, w.slot .. "  ·  " .. where, function()
                PL.Add({ kind = "item", id = o.id, title = o.name })
                Rebuild()
            end, { "From: " .. (o.src or "?"), o.note })
            b:SetPoint("TOPLEFT", 14 + col * (colW + 8), cy)
            b:SetWidth(colW)
            col = col + 1
            if col == 2 then col, cy = 0, cy - 38 end
        end
        if col == 1 then cy = cy - 38 end
        cy = cy - 8
    end
    if #order == 0 then
        Para(card, 14, cy, width - 28, T.Hex("good", "Nothing to chase: every slot is at its best piece or you already own it."), "body")
        cy = cy - 22
    end
    Para(card, 14, cy - 2, width - 28, T.Hex("text3", "Every option of a slot, with Plan and Equip buttons, is on the Gear page. Any other item: /sb goal and shift-click its link."), "small")
    card:SetHeight(-cy + 26)
    return card:GetHeight()
end

local function LooksSection(parent, y, width)
    local L = ns.LooksData
    local chosen = ns.cdb and ns.cdb.looks
    local card = Section(parent, y, width, "Transmog", "picked on the Transmog page")
    local cy = card.top
    local n, col = 0, 0
    local colW = math.floor((width - 28 - 8) / 2)
    for _, slot in ipairs((L and L.slots) or {}) do
        local id = chosen and tonumber(chosen[slot.key])
        if id and id > 0 and X.Count(id) == 0 then
            local entry
            for _, e in ipairs((L.items or {})[slot.key] or {}) do if e.id == id then entry = e end end
            local nm = entry and entry.name or X.ItemName(id)
            local b = ItemButton(card, id, nm, slot.label .. "  ·  " .. (entry and entry.src or "?"), function()
                PL.Add({ kind = "transmog", id = id, title = nm, name = nm, src = entry and entry.src })
                Rebuild()
            end)
            b:SetPoint("TOPLEFT", 14 + col * (colW + 8), cy)
            b:SetWidth(colW)
            n, col = n + 1, col + 1
            if col == 2 then col, cy = 0, cy - 40 end
        end
    end
    if col == 1 then cy = cy - 40 end
    if n == 0 then
        Para(card, 14, cy, width - 28, "Nothing to chase: pick pieces on the Transmog page first (ones you already own are left out).", "meta")
        cy = cy - 20
    end
    card:SetHeight(-cy + 6)
    return card:GetHeight()
end

local function GoldSection(parent, y, width)
    local GD = ns.GoldData
    if not GD then return 0 end
    local goal = GD.Goal()
    local card = Section(parent, y, width, "Gold", goal and ("%dg for %s"):format(goal.gold, goal.name) or "")
    local cy, x = card.top, 14
    for _, m in ipairs(GD.modules or {}) do
        if m.gph and m.kind ~= "locked" then
            local b = T.Button(card, m.name .. T.Hex("text3", ("  ~%dg/h"):format(m.gph[2])), "warm", nil, function()
                PL.Add({ kind = "gold", mod = m.key, title = ("%dg: %s"):format(goal and goal.gold or 0, m.name) })
                Rebuild()
            end, 24)
            if x + b:GetWidth() > width - 14 then x, cy = 14, cy - 30 end
            b:SetPoint("TOPLEFT", x, cy)
            x = x + b:GetWidth() + 6
        end
    end
    cy = cy - 34
    card:SetHeight(-cy + 4)
    return card:GetHeight()
end

local function OptionsLine(parent, y, width)
    local db = DB()
    local x = 0
    local function Toggle(label, field, tip)
        local b = T.Button(parent, label, "ghost", nil, nil, 22)
        b:SetSelected(db[field] and true or false)
        b:SetScript("OnClick", function(self) db[field] = not db[field] self:SetSelected(db[field]) end)
        b:SetPoint("TOPLEFT", x, y)
        T.Tip(b, label, tip)
        x = x + b:GetWidth() + 6
    end
    Toggle("Chat line on each new step", "chat", "Prints the next step in chat when one ticks off, also with this window closed.")
    Toggle("Pin each new step", "autoPin", "Puts the map pin on the next step's spot when one ticks off.")
    local pop = T.Button(parent, "Pop out tracker", "secondary", nil, function() PL.Tracker() end, 24)
    pop:SetPoint("TOPLEFT", x, y)
    T.Tip(pop, "Pop out tracker", "The active goal in a small window of its own: current step, Step done and Map pin. Drag it anywhere. /sb tracker does the same.")
    return 24
end

function PL.Page(frame, width)
    local y = 0
    y = y - ActiveCard(frame, y, width) - GAP
    local h = GoalChips(frame, y, width)
    if h > 0 then y = y - h - GAP end
    y = y - OptionsLine(frame, y, width) - GAP
    y = y - RXPSection(frame, y, width) - GAP
    y = y - SourcesSection(frame, y, width) - GAP
    y = y - LooksSection(frame, y, width) - GAP
    y = y - GoldSection(frame, y, width) - 4
    return -y
end

if ns.Pages then
    ns.Pages.planner = PL.Page
    local summary = ns.Pages.Summary
    ns.Pages.Summary = function(key)
        if key == "planner" then
            local goal, k = PL.Active()
            if not k then return "nothing picked yet" end
            local _, cur, done, total = X.Evaluate(k)
            return total and total > 0 and ("%d of %d steps done"):format(done or 0, total) or "activity picked"
        end
        return summary and summary(key)
    end
end

-------------------------------------------------------------------------------
-- Events and /sb goal
-------------------------------------------------------------------------------
local queued
local function Changed()
    if queued then return end
    queued = true
    C_Timer.After(0.6, function()
        queued = false
        if InCombatLockdown() then return end
        PL.Check()
        local G = ns.Guide
        if G and G:IsShown() and G.tab == "planner" then G:Rebuild() end
    end)
end

local events = {}
for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_TURNED_IN", "QUEST_ACCEPTED", "BAG_UPDATE_DELAYED",
    "PLAYER_EQUIPMENT_CHANGED", "ZONE_CHANGED_NEW_AREA", "PLAYER_MONEY", "SKILL_LINES_CHANGED",
    "UPDATE_FACTION", "PLAYER_REGEN_ENABLED" }) do
    events[e] = Changed
end
events.PLAYER_ENTERING_WORLD = function()
    C_Timer.After(3, function() PL.Check() end)
end

-------------------------------------------------------------------------------
-- Lockouts and runs: what the game says you are saved to, plus our own note
-- of which instances you entered today (the game keeps no list of 5-player
-- runs without a lockout).
-------------------------------------------------------------------------------
-- When today's daily things began: the server's daily reset where the client
-- tells us how far off the next one is, else local midnight. Reals are paid
-- once per day per boss, and the day turns at the reset, not at midnight.
local function DayStart(now)
    now = now or time()
    local f = C_DateAndTime and C_DateAndTime.GetSecondsUntilDailyReset
    if type(f) == "function" then
        local ok, left = pcall(f)
        left = ok and ns.Plain(left) or nil
        if type(left) == "number" and left > 0 and left <= 86400 then return now + left - 86400, true end
    end
    local d = date("*t", now)
    d.hour, d.min, d.sec = 0, 0, 0
    return time(d), false
end
PL.DayStart = DayStart
local function Today(t) return type(t) == "number" and t >= DayStart() end

-- our name for a dungeon against the client's: the same, or one inside the
-- other ("Blackrock Spire" is all the client says for both halves, "Dire
-- Maul" for all three wings)
local function SameInstance(ours, theirs)
    if type(ours) ~= "string" or type(theirs) ~= "string" then return false end
    if ours == theirs then return true, true end
    if #theirs >= 5 and ours:find(theirs, 1, true) then return true, false end
    if #ours >= 5 and theirs:find(ours, 1, true) then return true, false end
    return false
end
-- "Blackrock Spire (either half)": what to call a count that cannot be split
local function SharedLabel(theirs)
    if theirs == "Blackrock Spire" then return theirs .. " (either half)" end
    if theirs == "Dire Maul" then return theirs .. " (any wing)" end
    return theirs
end
PL.SharedLabel = SharedLabel
PL.SameInstance = SameInstance

local function InstanceNow()
    local ok, name, kind = pcall(GetInstanceInfo)
    name, kind = ok and ns.Plain(name) or nil, ok and ns.Plain(kind) or nil
    if type(name) ~= "string" or (kind ~= "party" and kind ~= "raid") then return nil end
    return name, kind
end

-- An empty instance resets itself after 30 minutes; a party leader can reset
-- it at once. So coming back in is a new entry when the game said "has been
-- reset", or when you were outside for longer than this.
local RESET_GAP = 1800
PL.ENTRY_CAP = 5

local function CountEntry(db, name, kind, now)
    db.runs = db.runs or {}
    local r = db.runs[name]
    if not r or not Today(r.last) then
        r = { count = 0, kind = kind }
        db.runs[name] = r
    end
    r.count = (r.count or 0) + 1
    r.last, r.kind = now, kind
    -- the hourly limit is per dungeon ("reset and enter each dungeon a maximum
    -- of 5 times per hour"), so the entries are kept per dungeon
    if kind == "party" then
        db.entriesBy = db.entriesBy or {}
        local list = db.entriesBy[name] or {}
        db.entriesBy[name] = list
        list[#list + 1] = now
        while #list > 8 do table.remove(list, 1) end
    end
end

local function UncountEntry(db, name)
    local r = db.runs and db.runs[name]
    if r and (r.count or 0) > 0 then r.count = r.count - 1 end
    local list = db.entriesBy and db.entriesBy[name]
    if list and #list > 0 then table.remove(list) end
end

--- Call on every loading screen and when leaving the world. Notes a dungeon
--- entry when this is a new copy of the instance, as far as can be told:
--- a /reload inside is never a new entry; walking back in is one only after a
--- reset message or more than 30 minutes outside. PL.SampleUnit then corrects
--- it from a creature's id where the client lets us read one.
function PL.NoteInstance(isLogin, isReload, leaving)
    local db = DB()
    local now = time()
    db.entries = nil                 -- the old pooled list: cannot be split by dungeon
    local v = db.visit
    if leaving then
        if type(v) == "table" and not v.left then v.left = now end
        return
    end
    local name, kind = InstanceNow()
    if not name then
        if type(v) == "table" and not v.left then v.left = now end
        return
    end
    local same = type(v) == "table" and v.name == name
    local new
    if not same then new = true
    elseif isReload then new = false
    elseif v.reset then new = true
    elseif v.left then new = (now - v.left) > RESET_GAP
    else new = false end             -- never saw you leave: the same visit
    if new then
        db.visit = { name = name, kind = kind, t = now, counted = true }
        CountEntry(db, name, kind, now)
    else
        v.left = nil
    end
    PL.needUid = true
end

-- Every creature of one copy of an instance carries the same number in its
-- id (Creature-0-server-map-COPY-npc-spawn). A new number is a new copy.
local function CopyOf(unit)
    local ok, guid = pcall(UnitGUID, unit)
    guid = ok and ns.Plain(guid) or nil
    if type(guid) ~= "string" then return nil end
    return guid:match("^Creature%-%d+%-%d+%-%d+%-(%d+)%-") or guid:match("^Vehicle%-%d+%-%d+%-%d+%-(%d+)%-")
end

--- Looks at one unit (target, mouseover, a nameplate) once per loading screen
--- to learn which copy of the instance this is, and corrects the entry count.
function PL.SampleUnit(unit)
    if not PL.needUid then return end
    -- never in a fight: unit ids can be hidden there, and nothing is lost by
    -- waiting for the next look at a creature between pulls
    if InCombatLockdown() then return end
    local db = DB()
    local v = db.visit
    local name, kind = InstanceNow()
    if not (name and type(v) == "table" and v.name == name) then
        PL.needUid = false
        return
    end
    local uid = CopyOf(unit)
    if not uid then return end
    PL.needUid = false
    db.lastUid = db.lastUid or {}
    local prev = db.lastUid[name]
    local did = "kept"
    if v.uid == nil then
        if v.counted and prev == uid then
            UncountEntry(db, name)        -- back in the copy we already counted
            v.counted = false
            did = "uncounted (same copy)"
        elseif not v.counted and prev and prev ~= uid then
            CountEntry(db, name, kind, time())
            v.counted = true
            did = "counted (new copy)"
        end
    elseif v.uid ~= uid then
        CountEntry(db, name, kind, time())  -- a fresh copy we took for the old one
        v.t, v.counted = time(), true
        did = "counted (new copy)"
    end
    v.uid, v.reset = uid, nil
    db.lastUid[name] = uid
    ns:Diag("planner.copy", ("%s copy %s (was %s): %s"):format(name, uid, tostring(prev), did))
end

-- "Zul'Farrak has been reset."
local resetPattern
local function OnSystemMessage(_, msg)
    local v = ns.cdb and ns.cdb.planner and ns.cdb.planner.visit
    if type(v) ~= "table" then return end
    msg = ns.Plain(msg)
    if type(msg) ~= "string" then return end
    if not resetPattern then
        local fmt = rawget(_G, "INSTANCE_RESET_SUCCESS")
        if type(fmt) ~= "string" then fmt = "%s has been reset." end
        resetPattern = "^" .. fmt:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0"):gsub("%%s", "(.+)") .. "$"
    end
    local which = msg:match(resetPattern)
    if which and SameInstance(v.name, which) then v.reset = true end
end

--- Entries of one dungeon in the last hour (our own count): n, seconds until
--- the oldest drops off, and the name the client counts it under. With no
--- name: the busiest dungeon, so a caller that asks "is anything capped" gets
--- a true answer about one dungeon, never a sum over several.
function PL.EntriesHour(name)
    local now = time()
    local bestN, bestLeft, bestName = 0, nil, nil
    for theirs, list in pairs(DB().entriesBy or {}) do
        if type(list) == "table" and (name == nil or SameInstance(name, theirs)) then
            local n, oldest = 0, nil
            for _, t in ipairs(list) do
                if type(t) == "number" and now - t < 3600 then
                    n = n + 1
                    if not oldest or t < oldest then oldest = t end
                end
            end
            if n > bestN then bestN, bestLeft, bestName = n, oldest and (3600 - (now - oldest)) or nil, theirs end
        end
    end
    return bestN, bestLeft, bestName
end

--- "5 for Zul'Farrak this hour", or nil when you have not been in.
function PL.EntryText(name)
    local n, _, theirs = PL.EntriesHour(name)
    if n <= 0 then return nil end
    return ("%d for %s this hour"):format(n, SharedLabel(theirs or name or "this dungeon")), n >= PL.ENTRY_CAP
end

--- Quests in the log, counted under each zone header: { ["Scholomance"] = 3 }.
function PL.QuestHeaders()
    local out = {}
    pcall(function()
        local header
        if GetNumQuestLogEntries and GetQuestLogTitle then
            for i = 1, GetNumQuestLogEntries() do
                local title, _, _, isHeader = GetQuestLogTitle(i)
                if type(title) == "string" and not ns.IsSecret(title) then
                    if isHeader then header = title
                    elseif header then out[header] = (out[header] or 0) + 1 end
                end
            end
        elseif C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
            for i = 1, C_QuestLog.GetNumQuestLogEntries() do
                local q = C_QuestLog.GetInfo(i)
                if type(q) == "table" and type(q.title) == "string" and not ns.IsSecret(q.title) then
                    if q.isHeader then header = q.title
                    elseif header and not q.isHidden then out[header] = (out[header] or 0) + 1 end
                end
            end
        end
    end)
    return out
end

--- Instances entered today: name -> count.
function PL.RunsToday()
    local out = {}
    for name, r in pairs(DB().runs or {}) do
        if Today(r.last) and (r.count or 1) > 0 then out[name] = r.count or 1 end
    end
    return out
end

--- The game's saved instances: { name, raid, locked, resetIn (seconds), done, total }.
function PL.Saved()
    local out = {}
    local ok, n = pcall(GetNumSavedInstances)
    if not ok or type(n) ~= "number" then return out end
    for i = 1, n do
        local ok2, name, _, reset, _, locked, _, _, isRaid, _, _, total, done = pcall(GetSavedInstanceInfo, i)
        if ok2 and type(name) == "string" and (locked or (type(reset) == "number" and reset > 0)) then
            out[#out + 1] = { name = name, raid = isRaid and true or false, locked = locked and true or false,
                resetIn = type(reset) == "number" and reset or nil, done = tonumber(done), total = tonumber(total) }
        end
    end
    return out
end

--- What each craft of a cooldown pays at the last auction scan (Forever Guide's
--- or Auctionator's prices): list of { name, profit (copper), age }, best first.
--- Empty when no prices are known. The auction house keeps 5%.
function PL.CraftProfits(cd)
    local out = {}
    local FG = ns.FG
    if not (FG and FG.Value and cd and cd.crafts) then return out end
    for _, c in ipairs(cd.crafts) do
        local sell, _, info = FG.Value(c.out)
        local cost, ok = 0, sell ~= nil
        for _, r in ipairs(c.reagents or {}) do
            local p = FG.Value(r[1])
            if p then cost = cost + p * (r[2] or 1) else ok = false end
        end
        if ok then out[#out + 1] = { name = c.name, profit = math.floor(sell * 0.95) - cost, age = info and info.age } end
    end
    table.sort(out, function(a, b) return a.profit > b.profit end)
    return out
end

--- "Legionite +14g, Arcanite +9g" or nil
function PL.ProfitText(cd)
    local list = PL.CraftProfits(cd)
    if #list == 0 then return nil end
    local parts = {}
    for i, p in ipairs(list) do
        if i <= 2 then parts[#parts + 1] = ("%s %s%s"):format(p.name, p.profit >= 0 and "+" or "", ns.FG.Gold(p.profit)) end
    end
    return table.concat(parts, ", "), list[1]
end

--- Profession cooldowns we time ourselves: { name, ready, left (seconds), known }.
function PL.Cooldowns()
    local out = {}
    local timers = ns.UI.Get("guideTimers")
    local prof = ns.GuideData and ns.GuideData.professions
    for _, t in ipairs((prof and prof.timers) or {}) do
        local started = type(timers) == "table" and timers[t.name] or nil
        local left = type(started) == "number" and (started + t.hours * 3600 - time()) or nil
        out[#out + 1] = { name = t.name, hours = t.hours, known = left ~= nil, ready = left == nil or left <= 0, left = left and math.max(0, left) or nil,
            crafts = t.crafts }
    end
    return out
end

-- How the run score is put together. One point = a tenth of a certain A piece.
PL.UNKNOWN_DROP = 0.10      -- a boss drop with no known chance counts as 10%
-- ASSUMPTION: how often a rare spawn is up when no source gives a figure (Jed
-- Runewatcher: warcraft.wiki.gg says "rare spawn" and no number). A third.
PL.RARE_SPAWN = 1 / 3
-- 200 Reals buy three S pieces (cloak 75, ring 75, libram 50), so one Real is
-- worth 3 * 20 / 200 points while you still have Reals pieces to buy.
PL.REAL_POINTS = 0.3
PL.RERUN_FACTOR = 0.5       -- a dungeon already run today: its loot counts half, its Reals not at all

-- chance per run (0..1), the short condition to show, and whether the chance is a known figure
local function DropChance(o)
    local d = o.drop
    local kind = d and d.kind or "boss"
    if not d then return PL.UNKNOWN_DROP, nil, false, kind end
    if d.run then return d.run, d.cond, true, kind end
    if kind == "quest" then
        local st = X.QuestState(unpack(d.quests or {}))
        if st == "active" then return 1, "quest in your log: certain", true, kind end
        if st == "ready" then return 0, "quest is ready: hand it in, no run needed", true, kind, true end
        if st == "done" then return 0, "quest already handed in", true, kind end
        return 0, "pick up the quest first", true, kind
    elseif kind == "summon" then
        if X.Count(d.needs) > 0 or X.Count(d.any) > 0 then
            return d.pct and d.pct / 100 or PL.UNKNOWN_DROP, "summoned with your brazier", d.pct ~= nil, kind
        end
        return 0, "needs the Tier 0.5 brazier", true, kind
    elseif kind == "rare" or kind == "event" then
        local spawn = d.spawn or (kind == "rare" and PL.RARE_SPAWN or 1)
        local cond = d.cond
        if d.pct and cond then cond = ("%g%% %s"):format(d.pct, cond) end
        return spawn * (d.pct and d.pct / 100 or PL.UNKNOWN_DROP), cond, d.pct ~= nil, kind
    end
    return d.pct and d.pct / 100 or PL.UNKNOWN_DROP, nil, d.pct ~= nil, kind
end
PL.DropChance = DropChance

-- GuideData.dailies: Reals a full clear pays once a day. "3-5" counts as 3, "11+" as 11.
local function RealsFor(name, side)
    local list = ns.GuideData and ns.GuideData.dailies
    local place = name
    if name == "Stratholme" then place = side == "undead" and "Stratholme Undead" or "Stratholme Living" end
    for _, d in ipairs(list or {}) do
        if d.place == place then
            local n = tonumber(d.reals) or tonumber(tostring(d.reals):match("^(%d+)"))
            return n, tostring(d.reals), d.perHour
        end
    end
    return nil
end

PL.RealsFor = RealsFor

--- Reals you still have to earn for the Reals-vendor pieces you want: short, cost of them all, balance.
function PL.RealsNeed(wanted)
    local cost = 0
    for _, w in ipairs(wanted or PL.Wanted()) do
        if not w.raid and w.c and w.c.kind == "reals" then cost = cost + (w.c.reals or 0) end
    end
    local have = ns.Pages and ns.Pages.Reals and tonumber((ns.Pages.Reals()))
    return math.max(0, cost - (have or 0)), cost, have
end

--- Dungeons ranked by what one run is likely to bring: wanted pieces by their
--- chance per run, quests in the log, and the Reals not yet earned there today.
--- { name, pieces = {names}, list = {...}, score, expect, known, quests, fav,
---   ranToday, reals, conditions, ... } best first. Per list entry: name, id,
--- pct (per kill), chance (per run), kind, cond, boss, fav, grade.
function PL.DungeonPicks()
    local by, order = {}, {}
    local FG = ns.FG
    local wanted = PL.Wanted()
    for _, w in ipairs(wanted) do
        if not w.raid and w.c and w.c.kind == "inst" and w.c.group then
            local g = by[w.c.group]
            if not g then
                g = { name = w.c.group, pieces = {}, list = {}, score = 0, expect = 0, known = 0 }
                by[w.c.group] = g
                order[#order + 1] = g
            end
            local d = w.opt.drop
            local value = (w.opt.grade == "S" and 2 or 1)
            local fav = FG and FG.IsFavourite and FG.IsFavourite(w.opt.id)
            if fav then value = value * 1.5 g.fav = true end
            -- chance per run = the chance the boss is there at all x the chance it drops
            local chance, cond, known, kind, handIn = DropChance(w.opt)
            if known then g.expect = g.expect + chance g.known = g.known + 1 end
            if d and d.side == "live side" then g.live = true elseif d and d.key == "stratdead" then g.undead = true end
            g.pieces[#g.pieces + 1] = w.opt.name
            g.list[#g.list + 1] = { name = w.opt.name, id = w.opt.id, pct = d and d.pct, boss = d and d.boss, fav = fav, grade = w.opt.grade,
                kind = kind, chance = chance, cond = cond, handIn = handIn }
            g.gear = (g.gear or 0) + value * chance * 10
        end
    end
    local today = PL.RunsToday()
    local heads = PL.QuestHeaders()
    local needReals = PL.RealsNeed(wanted)
    for _, g in ipairs(order) do
        local shared              -- the client's name when it is not ours: counts cannot be split
        g.ranToday = nil
        for name, n in pairs(today) do
            local same, exact = SameInstance(g.name, name)
            if same then
                g.ranToday = math.max(g.ranToday or 0, n)
                if not exact then shared = name end
            end
        end
        -- quests in the log that belong to this dungeon make the run worth more
        for head, n in pairs(heads) do
            local same, exact = SameInstance(g.name, head)
            if same then
                g.quests = (g.quests or 0) + n
                if not exact then shared = head end
            end
        end
        g.shared = shared and SharedLabel(shared) or nil
        -- Reals: paid once a day per boss, so a dungeon entered since the reset has none left
        local full, text, perHour = RealsFor(g.name, (g.undead and not g.live) and "undead" or "live")
        g.realsFull, g.realsText, g.realsPerHour = full, text, perHour
        g.reals = full and (g.ranToday and 0 or full) or nil
        g.realsWanted = needReals > 0
        g.gear = g.gear or 0
        g.score = g.gear * (g.ranToday and PL.RERUN_FACTOR or 1)
        if g.quests then g.score = g.score + math.min(g.quests, 4) * 0.6 end
        if needReals > 0 and g.reals then g.score = g.score + math.min(g.reals, needReals) * PL.REAL_POINTS end
        table.sort(g.list, function(a, b)
            if a.chance ~= b.chance then return a.chance > b.chance end
            return (a.pct or 0) > (b.pct or 0)
        end)
        -- our own entry count for this dungeon this hour
        g.entries, g.entriesLeft = PL.EntriesHour(g.name)
        g.entriesText, g.capped = PL.EntryText(g.name)
        -- the short conditions line: what each chance depends on
        local conds = {}
        for _, it in ipairs(g.list) do
            if it.cond and #conds < 3 then
                conds[#conds + 1] = (it.kind == "rare" or (it.kind == "event" and it.pct)) and it.cond or (it.name .. ": " .. it.cond)
            end
        end
        if g.shared then conds[#conds + 1] = "runs and quests counted for " .. g.shared end
        g.conditions = #conds > 0 and table.concat(conds, "; ") or nil
    end
    -- a place where nothing can drop for you right now (only a quest not yet
    -- picked up, a boss you cannot summon) is not a run to suggest
    for i = #order, 1, -1 do
        if order[i].score <= 0 then table.remove(order, i) end
    end
    table.sort(order, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        return a.name < b.name
    end)
    return order
end

-------------------------------------------------------------------------------
-- The tracker: the active goal in a small window of its own
-------------------------------------------------------------------------------
local function TrackDB()
    local t = ns.UI.Get("trackFloat")
    if type(t) ~= "table" then t = {} ns.UI.Set("trackFloat", t) end
    return t
end

local function Strip(s) return (tostring(s or ""):gsub("|T.-|t", "")) end

function PL.PaintTracker()
    local f = PL.tracker
    if not (f and f:IsVisible()) then return end
    local goal, key = PL.Active()
    local steps, cur, done, total
    if key then steps, cur, done, total = X.Evaluate(key) end
    f.cur = nil
    if not (goal and steps) then
        f.title:SetText(T.Hex("text3", "No activity picked"))
        f.count:SetText("")
        f.bar:Set(0, 1)
        f.step:SetText("Open Activities and pick a guide, a gear piece or a gold goal.")
        f.nextStep:SetText("")
        f.done:Hide() f.pin:Hide()
    else
        f.title:SetText(T.Hex("gold", GoalTitle(goal)))
        f.count:SetText(("%d / %d"):format(done or 0, total or #steps))
        f.bar:Set(done or 0, math.max(1, total or #steps), nil, C.teal)
        local step = cur and steps[cur]
        if step then
            local lines = {}
            for _, e in ipairs(step.elements or {}) do
                local t = X.ElementText(e)
                if t then lines[#lines + 1] = (e.done and T.Hex("good", "+ ") or T.Hex("gold", "> ")) .. Strip(t) .. (e.prog and T.Hex("text2", "  " .. tostring(e.prog)) or "") end
            end
            f.step:SetText(#lines > 0 and table.concat(lines, "\n") or "next step")
            local nx
            for i = cur + 1, #steps do if steps[i].state ~= "done" and steps[i].state ~= "skipped" then nx = steps[i] break end end
            f.nextStep:SetText(nx and (T.Hex("text3", "then: " .. Strip(StepLine(nx)):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))) or "")
            f.cur, f.key = step, key
            f.done:Show()
            f.pin:SetShown(step.pins ~= nil)
        else
            f.step:SetText(T.Hex("good", "Finished. Pick the next one in Activities."))
            f.nextStep:SetText("")
            f.done:Hide() f.pin:Hide()
        end
    end
    local h = 64 + math.max(14, math.ceil(f.step:GetStringHeight() or 14)) + 6
    f.nextStep:ClearAllPoints()
    f.nextStep:SetPoint("TOPLEFT", 10, -h)
    h = h + ((f.nextStep:GetText() or "") ~= "" and (math.max(12, math.ceil(f.nextStep:GetStringHeight() or 12)) + 6) or 0)
    f:SetHeight(h + 34)
end

function PL.Tracker(show)
    local db = TrackDB()
    if show == nil then show = not db.shown end
    db.shown = show and true or nil
    if not show then
        if PL.tracker then PL.tracker:Hide() end
        return false
    end
    if not PL.tracker then
        local W = 280
        local f = CreateFrame("Frame", "ShockblessedTracker", UIParent)
        f:SetFrameStrata("MEDIUM")
        f:SetSize(W, 120)
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) if ns.moving then self:StartMoving() end end)
        f:SetScript("OnDragStop", function(self)
            self:StopMovingOrSizing()
            local d = TrackDB()
            local point, _, rel, x, y = self:GetPoint()
            d.point, d.rel, d.x, d.y = point, rel, x, y
        end)
        T.FloatFrame(f, 0.86)
        local close = T.Button(f, "x", "ghost", 22, function() PL.Tracker(false) end, 22)
        close:SetPoint("TOPRIGHT", -4, -4)
        local lock = T.Button(f, "", "ghost", 44, nil, 22)
        lock:SetPoint("RIGHT", close, "LEFT", -2, 0)
        local function LockText() lock:SetText(TrackDB().locked and "locked" or "lock") end
        lock:SetScript("OnClick", function() local d = TrackDB() d.locked = not d.locked or nil LockText() end)
        LockText()
        lock:Hide()            -- one "Move buttons" mode moves everything now
        if ns.Mover then ns.Mover.Mark(f, "tracker") end
        f.title = T.Text(f, "body")
        f.title:SetPoint("TOPLEFT", 10, -9)
        f.title:SetPoint("RIGHT", lock, "LEFT", -6, 0)
        if f.title.SetWordWrap then f.title:SetWordWrap(false) end
        f.bar = T.Bar(f, 6)
        f.bar:SetPoint("TOPLEFT", 10, -34)
        f.bar:SetWidth(W - 20 - 56)
        f.count = T.Text(f, "meta")
        f.count:SetPoint("LEFT", f.bar, "RIGHT", 8, 0)
        f.step = T.Text(f, "body", "OVERLAY", true)
        f.step:SetPoint("TOPLEFT", 10, -50)
        f.step:SetWidth(W - 20)
        f.step:SetJustifyH("LEFT")
        f.nextStep = T.Text(f, "meta", "OVERLAY", true)
        f.nextStep:SetWidth(W - 20)
        f.nextStep:SetJustifyH("LEFT")
        f.done = T.Button(f, "Step done", "primary", nil, function()
            if f.cur and f.key then
                X.Tick(f.key, f.cur.index, true)
                PL.Check()
                PL.PaintTracker()
                if ns.Guide and ns.Guide:IsShown() then ns.Guide:Rebuild() end
            end
        end, 22)
        f.done:SetPoint("BOTTOMLEFT", 10, 8)
        T.Tip(f.done, "Step done", "For steps the game cannot tell me about (talk to someone, kill something).")
        f.pin = T.Button(f, "Map pin", "secondary", nil, function() if f.cur then X.Pin(f.cur) end end, 22)
        f.pin:SetPoint("LEFT", f.done, "RIGHT", 6, 0)
        local open = T.Button(f, "Open", "ghost", 50, function() if ns.Guide then ns.Guide:SelectTab("planner") end end, 22)
        open:SetPoint("BOTTOMRIGHT", -6, 8)
        local acc = 0
        f:SetScript("OnUpdate", function(_, el)
            acc = acc + el
            if acc < 1 then return end
            acc = 0
            PL.PaintTracker()
        end)
        PL.tracker = f
    end
    local f = PL.tracker
    f:ClearAllPoints()
    f:SetPoint(db.point or "RIGHT", UIParent, db.rel or db.point or "RIGHT", db.x or -300, db.y or 120)
    f:Show()
    PL.PaintTracker()
    return true
end

-------------------------------------------------------------------------------
-- Upgrade alert: a listed piece that beats what you wear lands in your bags
-------------------------------------------------------------------------------
local seenInBags

local function Toast(o, slotLabel, why)
    local f = PL.toast
    if not f then
        f = CreateFrame("Button", "ShockblessedToast", UIParent)
        f:SetFrameStrata("HIGH")
        f:SetSize(380, 56)
        f:SetPoint("TOP", UIParent, "TOP", 0, -140)
        T.Fill(f, C.ink, 0.92)
        T.Backdrop(f, 1, { plain = true, alpha = 0.6, vignette = 0.4 })
        T.Glow(f, C.gold, 0.22, 160, "LEFT", 30, 0)
        local edge = T.Slice(f, "card", 64, 64, 16, 12, "BORDER", 1, 0)
        if edge then edge:SetColor(C.gold, 1) else T.Border(f, C.gold, 1) end
        f.icon = T.Icon(f, 40)
        f.icon:SetPoint("LEFT", 8, 0)
        f.head = T.Text(f, "body")
        f.head:SetPoint("TOPLEFT", f.icon, "TOPRIGHT", 10, -3)
        f.head:SetPoint("RIGHT", -10, 0)
        f.sub = T.Text(f, "meta")
        f.sub:SetPoint("TOPLEFT", f.head, "BOTTOMLEFT", 0, -5)
        f.sub:SetPoint("RIGHT", -10, 0)
        f:SetScript("OnClick", function(self)
            self:Hide()
            if ns.Sheet then ns.Sheet.selected = self.slotKey end
            if ns.Guide and ns.Guide:SelectTab("gear") and ns.Sheet then ns.Guide:ScrollTo(ns.Sheet.detailY) end
        end)
        PL.toast = f
    end
    local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local ok, _, _, _, _, icon = pcall(fn, o.id)
    f.icon:SetIcon(ok and icon or 134400)
    f.icon:SetEdge(T.GRADE[o.grade or ""] or C.gold, 1)
    f.head:SetText(T.Hex("gold", "Upgrade in your bags: ") .. (o.grade and T.Hex(o.grade, o.grade .. " ") or "") .. o.name)
    f.sub:SetText(("%s  ·  %s  ·  click to open the gear sheet"):format(slotLabel, why))
    f.slotKey = PL.toastSlot
    f:Show()
    -- Forever Guide shows its own upgrade toast at the same spot: sit below it
    local function Place()
        local other = ns.FG and ns.FG.VisibleToast and ns.FG.VisibleToast()
        f:ClearAllPoints()
        if other then f:SetPoint("TOP", other, "BOTTOM", 0, -6)
        else f:SetPoint("TOP", UIParent, "TOP", 0, -140) end
    end
    pcall(Place)
    local theirs = rawget(_G, "ForeverGuideUpgradeToast")
    if type(theirs) == "table" and theirs.HookScript and not PL.toastHooked then
        PL.toastHooked = true
        pcall(theirs.HookScript, theirs, "OnShow", function() if PL.toast and PL.toast:IsShown() then pcall(Place) end end)
    end
    f.stamp = GetTime()
    local stamp = f.stamp
    C_Timer.After(12, function() if PL.toast and PL.toast.stamp == stamp then PL.toast:Hide() end end)
    pcall(PlaySound, 8959)
    ns:Print(("upgrade in your bags: %s for %s (%s)."):format(o.name, slotLabel, why))
end

function PL.ScanUpgrades()
    local S = ns.Sheet
    if not S then return 0 end
    local first = seenInBags == nil
    seenInBags = seenInBags or {}
    local ok, list = pcall(S.Compute)
    if not ok then error(list, 0) end       -- the caller logs it once
    local now, found = {}, 0
    for _, r in ipairs(list) do
        local function look(o, raid)
            if not o.id or o.grade == "X" or now[o.id] then return end
            if X.Count(o.id) > 0 and not X.Worn(o.id) then
                now[o.id] = true
                -- an item the lists cannot rate is not called worse than a listed one,
                -- and a piece that costs more set bonus than it brings is no upgrade
                local better = (not r.id) or (r.grade and Better(o.grade, r.grade)) or (raid and r.grade and (o.gain or 0) > 0 and r.state ~= "bis")
                if better and S.HeldBack and S.HeldBack(r, o) then better = false end
                if better and not seenInBags[o.id] and not first and (o.grade == "S" or o.grade == "A" or o.grade == "B") then
                    found = found + 1
                    PL.toastSlot = r.def.key
                    Toast(o, r.def.label, r.id and ("better than your " .. tostring(r.name)) or "the slot is empty")
                end
            end
        end
        for _, o in ipairs(r.pre or {}) do look(o) end
        for _, o in ipairs(r.raid or {}) do look(o, true) end
    end
    seenInBags = now
    return found
end

-- The scan reads the whole sheet, and bag events come in bursts (looting,
-- sorting): one scan a second and a half after the first event covers them
-- all. A failure is written to the notebook once, not dropped.
local scanQueued, scanFailed
local function RunScan()
    scanQueued = false
    if InCombatLockdown() then
        scanQueued = "combat"          -- picked up when the fight ends
        return
    end
    local ok, err = pcall(PL.ScanUpgrades)
    if not ok and not scanFailed then
        scanFailed = true
        ns:Diag("planner.scan", tostring(err))
    end
end
local function QueueScan()
    if scanQueued then return end
    scanQueued = true
    C_Timer.After(1.5, RunScan)
end
PL.QueueScan = QueueScan

do
    local prevBag = events.BAG_UPDATE_DELAYED
    events.BAG_UPDATE_DELAYED = function(...)
        if prevBag then prevBag(...) end
        QueueScan()
    end
    local prevRegen = events.PLAYER_REGEN_ENABLED
    events.PLAYER_REGEN_ENABLED = function(...)
        if prevRegen then prevRegen(...) end
        if scanQueued == "combat" then
            scanQueued = false
            QueueScan()
        end
    end
    local prevWorld = events.PLAYER_ENTERING_WORLD
    events.PLAYER_ENTERING_WORLD = function(event, isLogin, isReload)
        if prevWorld then prevWorld(event, isLogin, isReload) end
        if seenInBags == nil then QueueScan() end
        pcall(PL.NoteInstance, isLogin, isReload)
        if RequestRaidInfo then pcall(RequestRaidInfo) end
        if TrackDB().shown and not (PL.tracker and PL.tracker:IsShown()) then PL.Tracker(true) end
    end
    events.PLAYER_LEAVING_WORLD = function() pcall(PL.NoteInstance, nil, nil, true) end
    events.CHAT_MSG_SYSTEM = function(...) pcall(OnSystemMessage, ...) end
    -- one look at a creature per loading screen tells which copy of the dungeon this is
    events.PLAYER_TARGET_CHANGED = function() if PL.needUid then pcall(PL.SampleUnit, "target") end end
    events.UPDATE_MOUSEOVER_UNIT = function() if PL.needUid then pcall(PL.SampleUnit, "mouseover") end end
    events.NAME_PLATE_UNIT_ADDED = function(_, unit) if PL.needUid then pcall(PL.SampleUnit, unit) end end
end

ns:RegisterModule("Planner", {
    events = events,
    slash = {
        tracker = {
            desc = "show or hide the activity tracker window",
            usage = "/sb tracker",
            run = function() ns:Print(PL.Tracker() and "Tracker shown. Move it with /sb move." or "Tracker hidden.") end,
        },
        goal = {
            desc = "plan any item: /sb goal <shift-click a link, or an item id>",
            run = function(args)
                local id = tonumber((args or ""):match("item:(%d+)") or (args or ""):match("^%s*(%d+)%s*$"))
                if not id then
                    ns:Print("usage: /sb goal <item link or id>")
                    return
                end
                local goal = PL.Add({ kind = "item", id = id })
                goal.title = X.ItemName(id)
                if ns.Guide then ns.Guide:SelectTab("planner") end
            end,
        },
    },
    dump = function()
        local goal, key = PL.Active()
        local list = X.List()
        local s = PL.state or {}
        local n, _, where = PL.EntriesHour()
        local v = DB().visit
        local _, server = DayStart()
        return { ("guides %d, goals %d, active %s step %s (%s/%s), RestedXP %s"):format(#list, #DB().goals,
            tostring(key), tostring(s.cur), tostring(s.done), tostring(s.total), X.HasRXP() and "loaded" or "not loaded"),
            ("entries this hour: %d in %s; last instance %s copy %s; day starts at %s"):format(n, tostring(where),
                tostring(type(v) == "table" and v.name or nil), tostring(type(v) == "table" and v.uid or nil),
                server and "the server's daily reset" or "local midnight (the client gave no reset time)") }
    end,
})
