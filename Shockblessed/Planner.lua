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
    ["Dire Maul North"] = "Dire Maul", ["Dire Maul East"] = "Dire Maul", ["Dire Maul West"] = "Dire Maul",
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
    lines[#lines + 1] = ("    .zone %s >>Travel to |cFFfa9602%s|r (%s)%s"):format(inst.zone, instName, inst.zone,
        inst.note and (". " .. inst.note) or "")
end

local function KeyStep(lines, inst)
    if not (inst and inst.key) or inst.keyOptional then return end
    lines[#lines + 1] = "step"
    lines[#lines + 1] = ("    .collect %d,1 >>You need the |cRXP_LOOT_%s|r. Open RestedXP's \"%s\" guide below the goals if you do not have it. Already on your key ring? Press Step done"):format(
        inst.key, inst.keyName or "key", inst.guide or "key")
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
        KeyStep(lines, c.inst)
        Travel(lines, c.inst, c.instName)
        local boss = c.boss and Esc(c.boss)
        local low = (boss or ""):lower()
        local how
        if not boss then
            how = ("It drops in |cFFfa9602%s|r"):format(c.instName)
        elseif low:find("demise") or low:find("chain") or low:find("quest") or low:find("tribute") then
            how = ("|cFFfa9602%s|r: %s. A quest or event reward, not a plain boss drop"):format(c.instName, boss)
        else
            how = ("Kill |cRXP_ENEMY_%s|r in |cFFfa9602%s|r and loot it"):format(boss, c.instName)
            if low:find("valthalak") or low:find("kormok") then
                how = how .. ". A summoned boss: you need the brazier from the Tier 0.5 chain (Soulforge Set Guide, Part 4)"
            end
        end
        Step((".collect %d,1 >>%s%s"):format(id, how, ah))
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
        lines[#lines + 1] = "step"
        lines[#lines + 1] = ("    .equip 16,%d >>Equip it"):format(goal.id)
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
        text = PL.GoldText(mod, GD.goal)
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
    for i = #db.goals, 1, -1 do if db.goals[i].key == key then table.remove(db.goals, i) end end
    if db.active == key then db.active = db.goals[1] and db.goals[1].key or nil end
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
    if goal.title then return goal.title end
    local g = X.Get(PL.Materialize(goal) or "")
    return g and g.name or "?"
end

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
    if first or not steps then return end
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
    if db.autoPin and step.pins then X.Pin(step, true) end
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
    for _, goal in ipairs(db.goals) do
        local key = PL.Materialize(goal)
        local _, _, done, total = X.Evaluate(key or "")
        local label = GoalTitle(goal) .. (total and total > 0 and ("  %d/%d"):format(done, total) or "")
        local b = T.Button(parent, label, "secondary", nil, nil, 24)
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        b:SetScript("OnClick", function(_, btn)
            if btn == "RightButton" then PL.Remove(goal.key) else db.active = goal.key PL.lastCurrent = nil end
            Rebuild()
        end)
        b:SetSelected(db.active == goal.key)
        if x + b:GetWidth() > width then x, cy = 0, cy - 30 end
        b:SetPoint("TOPLEFT", x, cy)
        x = x + b:GetWidth() + 6
    end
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
    local card = Section(parent, y, width, "RestedXP guides", X.HasRXP() and "RestedXP is installed too" or "imported")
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
            if o.grade == "S" and o.id ~= r.id then add(o, r, true) end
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
    elseif c.kind == "inst" and c.inst and c.inst.key and not c.inst.keyOptional then
        return "needs the " .. (c.inst.keyName or "key")
    elseif c.kind == "t05" then
        return "RestedXP's guide, Parts 1 to 4"
    end
    return ""
end

local function SourcesSection(parent, y, width)
    local card = Section(parent, y, width, "Gear upgrades, by where they come from", "S and A pieces you do not own")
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
    local card = Section(parent, y, width, "Transmog", "pieces you picked on the Transmog page")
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
    local goal = GD.goal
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
            if not k then return "pick something to chase" end
            local _, cur, done, total = X.Evaluate(k)
            return (GoalTitle(goal) or "?") .. ("  ·  %d/%d"):format(done or 0, total or 0)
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
local function Day(t) return date("%Y-%m-%d", t or time()) end

function PL.NoteInstance()
    local ok, name, kind = pcall(GetInstanceInfo)
    if not ok or type(name) ~= "string" or (kind ~= "party" and kind ~= "raid") then return end
    local db = DB()
    db.runs = db.runs or {}
    local r = db.runs[name]
    local now = time()
    if not r or Day(r.last) ~= Day(now) then
        r = { count = 0, kind = kind }
        db.runs[name] = r
    end
    if not r.last or now - r.last > 1800 then
        r.count = (r.count or 0) + 1
        -- the hourly cap counts entries of any 5-player dungeon
        if kind == "party" then
            db.entries = db.entries or {}
            table.insert(db.entries, now)
            while #db.entries > 12 do table.remove(db.entries, 1) end
        end
    end
    r.last, r.kind = now, kind
end

--- Dungeon entries in the last hour (our own count): n, seconds until the oldest one drops off.
PL.ENTRY_CAP = 5
function PL.EntriesHour()
    local n, oldest = 0, nil
    local now = time()
    for _, t in ipairs(DB().entries or {}) do
        if type(t) == "number" and now - t < 3600 then
            n = n + 1
            if not oldest or t < oldest then oldest = t end
        end
    end
    return n, oldest and (3600 - (now - oldest)) or nil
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
        if r.last and Day(r.last) == Day() then out[name] = r.count or 1 end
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

--- Dungeons ranked by how many wanted pieces drop there: { name, pieces = {names}, ranToday }.
function PL.DungeonPicks()
    local by, order = {}, {}
    local FG = ns.FG
    for _, w in ipairs(PL.Wanted()) do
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
            -- a known drop chance turns "a piece is here" into "how likely per run";
            -- unknown chances count as a modest 10%
            local chance = d and d.pct and (d.pct / 100) or 0.10
            if d and d.pct then g.expect = g.expect + chance g.known = g.known + 1 end
            g.pieces[#g.pieces + 1] = w.opt.name
            g.list[#g.list + 1] = { name = w.opt.name, id = w.opt.id, pct = d and d.pct, boss = d and d.boss, fav = fav, grade = w.opt.grade }
            g.score = g.score + value * chance * 10
        end
    end
    local today = PL.RunsToday()
    local heads = PL.QuestHeaders()
    for _, g in ipairs(order) do
        for name, n in pairs(today) do
            if name:find(g.name, 1, true) or g.name:find(name, 1, true) then g.ranToday = n end
        end
        -- quests in the log that belong to this dungeon make the run worth more
        for head, n in pairs(heads) do
            if head == g.name or g.name:find(head, 1, true) or head:find(g.name, 1, true) then
                g.quests = (g.quests or 0) + n
            end
        end
        if g.quests then g.score = g.score + math.min(g.quests, 4) * 0.6 end
        table.sort(g.list, function(a, b) return (a.pct or 0) > (b.pct or 0) end)
    end
    table.sort(order, function(a, b) return a.score > b.score end)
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
            if ns.Guide then ns.Guide:SelectTab("gear") end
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
    if not ok then return 0 end
    local now, found = {}, 0
    for _, r in ipairs(list) do
        local function look(o, raid)
            if not o.id or o.grade == "X" or now[o.id] then return end
            if X.Count(o.id) > 0 and not X.Worn(o.id) then
                now[o.id] = true
                local better = (not r.grade) or Better(o.grade, r.grade) or (raid and (o.gain or 0) > 0 and r.state ~= "bis")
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

do
    local prevBag = events.BAG_UPDATE_DELAYED
    events.BAG_UPDATE_DELAYED = function(...)
        if prevBag then prevBag(...) end
        if not InCombatLockdown() then pcall(PL.ScanUpgrades) end
    end
    local prevWorld = events.PLAYER_ENTERING_WORLD
    events.PLAYER_ENTERING_WORLD = function(...)
        if prevWorld then prevWorld(...) end
        if seenInBags == nil then pcall(PL.ScanUpgrades) end
        pcall(PL.NoteInstance)
        if RequestRaidInfo then pcall(RequestRaidInfo) end
        if TrackDB().shown and not (PL.tracker and PL.tracker:IsShown()) then PL.Tracker(true) end
    end
end

ns:RegisterModule("Planner", {
    events = events,
    slash = {
        tracker = {
            desc = "show or hide the activity tracker window",
            usage = "/sb tracker",
            run = function() ns:Print(PL.Tracker() and "Tracker shown: drag it where you want it." or "Tracker hidden.") end,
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
        return { ("guides %d, goals %d, active %s step %s (%s/%s), RestedXP %s"):format(#list, #DB().goals,
            tostring(key), tostring(s.cur), tostring(s.done), tostring(s.total), X.HasRXP() and "loaded" or "not loaded") }
    end,
})
