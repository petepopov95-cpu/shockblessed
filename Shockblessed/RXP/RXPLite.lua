-------------------------------------------------------------------------------
-- Shockblessed -- RXP/RXPLite.lua
--
-- A small runner for RestedXP guide text, inside Shockblessed's own window.
--
-- The guides in RXP\Guides\ are RestedXP's own files (Soulforge Set Guide,
-- attunements, keys), copied as they are apart from their first lines (see
-- RXP\NOTICE.txt). The planner (Planner.lua) writes its goals in the same
-- step format, so one runner shows both.
--
-- What is RestedXP's: the guide text and its format, and Applies(), which
-- follows RXP's `<< class/race/faction` filter (GuideLoader.lua `applies`).
-- What is ours: the parser below (a reimplementation of the format) and the
-- step tracking, which reads your quest log, bags, equipped gear, zone,
-- reputation, skills and money. It never accepts, turns in or clicks
-- anything. RestedXP Guides is licensed CC BY-NC-SA 4.0 (RXP\LICENSE).
--
-- When RXPGuides itself is loaded, OpenInRXP() starts the same guide in
-- RXP's window (its arrow, auto-accept and quest data). Nothing here creates
-- RXP's globals (RXP, RXPGuides) or touches its saved variables.
-------------------------------------------------------------------------------
local _, ns = ...

local X = {}
ns.RXPLite = X

X.raw = {}        -- { text, source } in load order
X.guides = {}     -- key -> header table (parsed lazily)
X.list = {}       -- headers in display order
X.generated = {}  -- key -> text, from the planner
local cache = {}  -- key -> last evaluation (0.3 s)

-------------------------------------------------------------------------------
-- Player and the `<<` filter (after RestedXP's applies())
-------------------------------------------------------------------------------
local player
local function Player()
    if player and player.faction then return player end
    local _, class = UnitClass("player")
    local _, race = UnitRace("player")
    local faction = UnitFactionGroup("player")
    player = { class = class or "", race = race or "", faction = faction }
    return player
end

local GAME = "FOREVER"
local aCache = {}

local function Applies(textEntry)
    if not textEntry or textEntry == "" then return true end
    if aCache[textEntry] ~= nil then return aCache[textEntry] end
    local p = Player()
    local level = UnitLevel("player") or 1
    local function parse(text)
        text = text:gsub("(!?)%(%s*(.-)%s*%)", function(op, m)
            if parse(m) ~= (op == "!") then return p.class else return "NULL" end
        end)
        for str in text:gmatch("[^/]+") do
            local v = true
            for entry in str:gmatch("!?[%w%d]+") do
                local negate = false
                if entry:sub(1, 1) == "!" then entry, negate = entry:sub(2), true end
                local lvl = tonumber(entry) or 0xfff
                local up = entry:upper()
                if entry == "Undead" then entry = "Scourge" end
                if up == "DK" then up = "DEATHKNIGHT" end
                local gender = (up == "MALE" and UnitSex("player") == 2) or (up == "FEMALE" and UnitSex("player") == 3)
                local match = gender or up == p.class or entry == p.race or entry == p.faction
                    or level >= lvl or up == GAME
                v = (not match) == negate
                if not v then break end
            end
            if v then return true end
        end
        return false
    end
    local ok, r = pcall(parse, textEntry)
    r = ok and r or false
    if p.faction then aCache[textEntry] = r end
    return r
end
X.Applies = Applies

-------------------------------------------------------------------------------
-- Text
-------------------------------------------------------------------------------
local COLORS = {
    WARN = "ffe8a33b", LOOT = "ff9fd8ff", ENEMY = "ffff6b5b", FRIENDLY = "ffffd200",
    BUY = "ff8fe36a", PICK = "ffd89cff",
}
local function Clean(s)
    if not s then return nil end
    s = s:gsub("|cRXP_(%u+)_", function(k) return "|c" .. (COLORS[k] or "ffffffff") end)
    s = s:gsub("\\n", "\n")
    return s
end
X.Clean = Clean

-------------------------------------------------------------------------------
-- Registering
-------------------------------------------------------------------------------
--- Adds guide text (one guide per call, like RXPGuides.RegisterGuide).
function X.Register(text, source)
    X.raw[#X.raw + 1] = { text = text, source = source or "RestedXP" }
    X.indexed = false
end

local function Lines(text)
    local i = 0
    local it = text:gmatch("[^\r\n]+")
    return function()
        local l = it()
        if not l then return nil end
        i = i + 1
        return i, l
    end
end

-- Header only: everything before the first `step`.
local function ParseHeader(text)
    local g = {}
    local hidden
    for _, line in Lines(text) do
        line = line:gsub("%-%-.*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
        if line:sub(1, 4) == "step" then break end
        if line ~= "" then
            local code, tag = line:match("^(.-)%s*<<%s*(.+)$")
            if tag then
                if code == "" then
                    if not Applies(tag) then hidden = true end
                    line = ""
                elseif Applies(tag) then
                    line = code
                else
                    line = ""
                end
            end
            local key, value = line:match("^#(%S+)%s*(.*)$")
            if key and g[key] == nil then g[key] = value end
        end
    end
    if not (g.name and g.group) then return nil end
    local gameTag = g.classic or g.tbc or g.wotlk or g.forever or g.cata or g.retail
    if gameTag and not (g.forever or g.classic) then return nil end
    if hidden then return nil end
    return g
end

local function KeyOf(g) return (g.group or "?") .. "||" .. (g.name or "?") end

function X.Index()
    if X.indexed then return end
    X.guides, X.list = {}, {}
    for _, r in ipairs(X.raw) do
        local ok, g = pcall(ParseHeader, r.text)
        if ok and g then
            g.key = KeyOf(g)
            g.text = r.text
            g.source = r.source
            X.guides[g.key] = g
            X.list[#X.list + 1] = g
        end
    end
    for key, text in pairs(X.generated) do
        local g = ParseHeader(text)
        if g then
            g.key, g.text, g.source, g.generated = key, text, "Shockblessed", true
            X.guides[key] = g
        end
    end
    X.indexed = Player().faction ~= nil
end

--- Guides from RestedXP that apply to you, grouped by subgroup.
function X.List()
    X.Index()
    return X.list
end

function X.Get(key)
    X.Index()
    return X.guides[key]
end

function X.Find(subgroup, name)
    for _, g in ipairs(X.List()) do
        if (not subgroup or g.subgroup == subgroup) and g.name == name then return g end
    end
end

--- A planner guide; key is ours ("goal:item:22403"). Re-parsed only when
--- the text changes.
function X.SetGenerated(key, text)
    if X.generated[key] == text and X.guides[key] then return X.guides[key] end
    X.generated[key] = text
    cache[key] = nil
    local g = ParseHeader(text)
    if g then
        g.key, g.text, g.source, g.generated = key, text, "Shockblessed", true
        X.guides[key] = g
    end
    return g
end

-------------------------------------------------------------------------------
-- Parsing steps
-------------------------------------------------------------------------------
local function Args(s)
    local t = {}
    s = (s or ""):gsub("%s*,%s*", ",")
    for a in s:gmatch("[^,]+") do t[#t + 1] = a end
    return t
end

local STANDING = { hated = 1, hostile = 2, unfriendly = 3, neutral = 4, friendly = 5, honored = 6, revered = 7, exalted = 8 }

local PARSE = {}
PARSE.accept = function(a) return { quest = tonumber(a[1]) } end
PARSE.turnin = function(a) return { quest = tonumber(a[1]) } end
PARSE.acceptmultiple = function(a)
    local ids = {}
    for _, v in ipairs(a) do ids[#ids + 1] = tonumber(v) end
    return { quests = ids }
end
PARSE.complete = function(a) return { quest = tonumber(a[1]), obj = tonumber(a[2]) } end
PARSE.collect = function(a) return { item = tonumber(a[1]), count = tonumber(a[2]) or 1, quest = tonumber(a[3]) } end
PARSE.itemcount = function(a) return { item = tonumber(a[1]), count = tonumber(a[2]) or 1 } end
PARSE.equip = function(a) return { slot = tonumber(a[1]), item = tonumber(a[2]) } end
PARSE.zone = function(a, raw) return { zone = raw:gsub("^%s+", ""):gsub("%s+$", "") } end
PARSE.zoneskip = PARSE.zone
PARSE.reputation = function(a)
    local st = a[2] and (tonumber(a[2]) or STANDING[a[2]:lower()])
    return { faction = tonumber(a[1]), standing = st }
end
PARSE.skill = function(a) return { skill = a[1], level = tonumber(a[2]) } end
PARSE.money = function(a) return { gold = tonumber(a[1]) } end
-- ours, not RestedXP's: .currency <currency id>,<amount>[,<item it buys>]
PARSE.currency = function(a) return { currency = tonumber(a[1]), count = tonumber(a[2]) or 1, item = tonumber(a[3]) } end
for _, gate in ipairs({ "isQuestTurnedIn", "isQuestAvailable", "isOnQuest", "isQuestComplete" }) do
    PARSE[gate] = function(a)
        local ids = {}
        for _, v in ipairs(a) do if tonumber(v) then ids[#ids + 1] = tonumber(v) end end
        return { gate = gate, quests = ids }
    end
end
for _, who in ipairs({ "target", "mob", "unitscan" }) do
    PARSE[who] = function(a, raw) return { who = raw:gsub("^%s+", ""):gsub("%s+$", "") } end
end

local function ParseGoto(args, comment)
    local p = {}
    if comment then
        p.zone, p.x, p.y = comment[1], comment[2], comment[3]
        p.map = tonumber((args[1] or ""):match("^(%d+)/"))
    elseif args[1] and not tonumber(args[1]) and tonumber(args[2]) then
        p.zone, p.x, p.y = args[1], tonumber(args[2]), tonumber(args[3])
    end
    if p.x and p.y then return p end
end

local function ParseLine(line, step, comment)
    local tag
    line = line:gsub("%s*<<%s*(.+)$", function(t) tag = t return "" end)
    if tag and not Applies(tag) then return end

    local stag, value = line:match("^#(%S+)%s*(.*)$")
    if stag then
        if step[stag] == nil then step[stag] = value ~= "" and value or true end
        return
    end

    local text
    line = line:gsub("%s*>>%s*(.*)$", function(t) if t ~= "" then text = t end return "" end)

    local cmd, rest = line:match("^%.(%S+)%s*(.*)$")
    local el
    if cmd then
        if cmd == "goto" then
            local p = ParseGoto(Args(rest), comment)
            if p then
                step.pins = step.pins or {}
                step.pins[#step.pins + 1] = p
            end
            if text then el = { tag = "text", text = text } end
        elseif PARSE[cmd] then
            el = PARSE[cmd](Args(rest), rest)
            if el then el.tag, el.text = cmd, text end
        elseif text then
            el = { tag = "text", text = text }
        end
    elseif text then
        el = { tag = "text", text = text }
    elseif line:sub(1, 1) == "+" or line:sub(1, 1) == "*" then
        el = { tag = "text", text = line:sub(2) }
    end
    if not el then return end
    if el.who then
        step.who = step.who or {}
        step.who[#step.who + 1] = el.who
        return
    end
    if el.gate then
        step.gates = step.gates or {}
        step.gates[#step.gates + 1] = el
        return
    end
    el.text = Clean(el.text)
    step.elements[#step.elements + 1] = el
end

-- what a step is about, as a short key: "collect:22403", "zone:Feralas",
-- "turnin:8961", or a number made from its words when it has nothing else
local ID_FIELDS = { "quest", "item", "zone", "faction", "skill", "gold", "currency" }
local function StepId(s)
    for _, e in ipairs(s.elements) do
        if e.tag ~= "text" then
            local arg
            for _, f in ipairs(ID_FIELDS) do
                if arg == nil and e[f] ~= nil then arg = e[f] end
            end
            if arg == nil and e.quests then arg = table.concat(e.quests, "+") end
            local extra = (e.tag == "complete" and e.obj) and ("." .. e.obj) or ""
            return e.tag .. ":" .. tostring(arg) .. extra
        end
    end
    -- words only: digits and colour codes are left out so a live price or a
    -- count in the sentence does not rename the step
    local words = ""
    for _, e in ipairs(s.elements) do words = words .. (e.text or "") end
    if s.who then words = words .. table.concat(s.who, ",") end
    local p = s.pins and s.pins[1]
    if p then words = words .. tostring(p.zone) end
    words = words:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("%d", "")
    local h = 5381
    for i = 1, #words do h = (h * 33 + words:byte(i)) % 2147483647 end
    return "text:" .. h
end

local function ParseSteps(text)
    local steps = {}
    local step
    local skip = true
    for _, raw in Lines(text) do
        local comment
        local cz, cx, cy = raw:match("%-%-c:([^,]+),([%d%.]+),([%d%.]+)")
        if cz then comment = { cz, tonumber(cx), tonumber(cy) } end
        local line = raw:gsub("%-%-.*$", ""):gsub("^%s+", ""):gsub("%s+$", "")
        if line:sub(1, 4) == "step" and (line:len() == 4 or line:sub(5, 5):match("[%s<]")) then
            local tag = line:match("<<%s*(.+)$")
            skip = tag ~= nil and not Applies(tag)
            if not skip then
                step = { elements = {}, index = #steps + 1 }
                steps[#steps + 1] = step
            end
        elseif step and not skip and line ~= "" then
            ParseLine(line, step, comment)
        end
    end
    -- a step left with nothing to show (all its lines were for other classes)
    local out = {}
    for _, s in ipairs(steps) do
        if #s.elements > 0 or s.pins or s.gates then
            s.index = #out + 1
            out[#out + 1] = s
        end
    end
    -- A name for each step that does not move when the guide grows or shrinks
    -- (a planner goal gains a key step, loses a skill step): what the step
    -- asks for, not where it stands. Hand ticks and travel latches use it.
    local seen = {}
    for _, s in ipairs(out) do
        local id = StepId(s)
        seen[id] = (seen[id] or 0) + 1
        s.id = seen[id] > 1 and (id .. "#" .. seen[id]) or id
    end
    return out
end

function X.Steps(key)
    local g = X.Get(key)
    if not g then return nil end
    if not g.steps then
        local ok, steps = pcall(ParseSteps, g.text)
        if not ok then
            ns:Diag("rxp.parse", tostring(key) .. ": " .. tostring(steps))
            steps = {}
        end
        g.steps = steps
    end
    return g.steps, g
end

-------------------------------------------------------------------------------
-- Reading the game
-------------------------------------------------------------------------------
local function TurnedIn(q)
    if not q then return false end
    local f = (C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted) or IsQuestFlaggedCompleted
    local ok, v = pcall(f or function() return false end, q)
    return ok and v == true
end

local function OnQuest(q)
    if not q then return false end
    if C_QuestLog and C_QuestLog.IsOnQuest then
        local ok, v = pcall(C_QuestLog.IsOnQuest, q)
        if ok and v ~= nil then return v == true end
    end
    if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
        local ok, v = pcall(C_QuestLog.GetLogIndexForQuestID, q)
        return ok and v ~= nil and v > 0
    end
    if GetQuestLogIndexByID then
        local ok, v = pcall(GetQuestLogIndexByID, q)
        return ok and (v or 0) > 0
    end
    return false
end

local function QuestComplete(q)
    if C_QuestLog and C_QuestLog.IsComplete then
        local ok, v = pcall(C_QuestLog.IsComplete, q)
        if ok then return v == true end
    end
    return false
end

local function Objective(q, n)
    if not (C_QuestLog and C_QuestLog.GetQuestObjectives and n) then return nil end
    local ok, objs = pcall(C_QuestLog.GetQuestObjectives, q)
    if ok and type(objs) == "table" then return objs[n] end
end

local function Count(id)
    if not id then return 0 end
    local f = (C_Item and C_Item.GetItemCount) or GetItemCount
    local ok, n = pcall(f or function() return 0 end, id, true)
    return (ok and tonumber(n)) or 0
end
X.Count = Count

local function Worn(id)
    if not id then return false end
    for slot = 1, 19 do
        if GetInventoryItemID("player", slot) == id then return true end
    end
    return false
end
X.Worn = Worn

local function Zone()
    return (GetRealZoneText and GetRealZoneText()) or (GetZoneText and GetZoneText()) or ""
end

-- Are you at (or inside) a place? The zone name, or the instance you stand
-- in; "Blackrock Spire" counts for "Upper Blackrock Spire" because the client
-- has one name for both halves.
local function InPlace(name)
    if type(name) ~= "string" or name == "" then return false end
    local zone = ns.Plain(Zone())
    if zone == name then return true end
    local ok, inst, kind = pcall(GetInstanceInfo)
    inst = ok and ns.Plain(inst) or nil
    kind = ok and ns.Plain(kind) or nil
    if type(inst) ~= "string" or (kind ~= "party" and kind ~= "raid") then return false end
    return inst == name or (#inst >= 5 and name:find(inst, 1, true) ~= nil) or (#name >= 5 and inst:find(name, 1, true) ~= nil)
end
X.InPlace = InPlace

--- "done" (handed in), "ready" (in the log, objectives met), "active" (in the
--- log) or nil, for the first of the given quest ids that is any of those.
function X.QuestState(...)
    local best
    for i = 1, select("#", ...) do
        local q = select(i, ...)
        if type(q) == "number" then
            if TurnedIn(q) then return "done" end
            if OnQuest(q) then
                if QuestComplete(q) then best = "ready" elseif not best then best = "active" end
            end
        end
    end
    return best
end

local function Standing(faction)
    local f = GetFactionInfoByID or (C_Reputation and C_Reputation.GetFactionDataByID)
    if not (f and faction) then return nil end
    local ok, a, b, c = pcall(f, faction)
    if not ok then return nil end
    if type(a) == "table" then return a.reaction end
    return c
end

local function SkillRank(name)
    if not (GetNumSkillLines and GetSkillLineInfo and name) then return nil end
    local okN, count = pcall(GetNumSkillLines)
    if not okN or type(count) ~= "number" then return nil end
    for i = 1, count do
        local ok, n, header, _, rank = pcall(GetSkillLineInfo, i)
        if ok and not header and n and n:lower() == name:lower() then return rank end
    end
    return nil
end
X.SkillRank = SkillRank

local function QuestName(q)
    local f = C_QuestLog and C_QuestLog.GetTitleForQuestID
    if f then
        local ok, t = pcall(f, q)
        if ok and t and t ~= "" then return t end
    end
    return "quest " .. tostring(q)
end

local function ItemName(id)
    local f = C_Item and C_Item.GetItemNameByID or GetItemInfo
    if f and id then
        local ok, n = pcall(f, id)
        if ok and n then return n end
    end
    return "item " .. tostring(id)
end
X.ItemName = ItemName

-- done (true/false, nil = not something we can check), progress text
local EVAL = {}
EVAL.accept = function(e) return OnQuest(e.quest) or TurnedIn(e.quest) end
EVAL.acceptmultiple = function(e)
    for _, q in ipairs(e.quests) do if not (OnQuest(q) or TurnedIn(q)) then return false end end
    return true
end
EVAL.turnin = function(e) return TurnedIn(e.quest) end
EVAL.complete = function(e)
    if TurnedIn(e.quest) then return true end
    if not OnQuest(e.quest) then return false end
    local o = Objective(e.quest, e.obj)
    if o then
        local prog = (o.numRequired and o.numRequired > 0) and ("%d/%d"):format(o.numFulfilled or 0, o.numRequired) or nil
        return o.finished == true, prog
    end
    return QuestComplete(e.quest)
end
EVAL.collect = function(e)
    if e.quest and TurnedIn(e.quest) then return true end
    local n = Count(e.item)
    if n < (e.count or 1) and (e.count or 1) == 1 and Worn(e.item) then n = 1 end
    return n >= (e.count or 1), (e.count or 1) > 1 and ("%d/%d"):format(math.min(n, e.count), e.count) or nil
end
EVAL.itemcount = EVAL.collect
EVAL.equip = function(e) return Worn(e.item) end
EVAL.zone = function(e) return Zone() == e.zone end
EVAL.zoneskip = function() return nil end
EVAL.reputation = function(e)
    local s = Standing(e.faction)
    if type(s) ~= "number" or not e.standing then return nil end
    local label = _G["FACTION_STANDING_LABEL" .. s]
    return s >= e.standing, type(label) == "string" and label or nil
end
EVAL.skill = function(e)
    local r = SkillRank(e.skill)
    if not r then return false, "not learned" end
    return r >= (e.level or 0), ("%d/%d"):format(r, e.level or 0)
end
EVAL.currency = function(e)
    if e.item and (Count(e.item) > 0 or Worn(e.item)) then return true end
    local f = C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo
    if not (f and e.currency) then return nil end
    local ok, info = pcall(f, e.currency)
    local q = ok and type(info) == "table" and ns.Plain(info.quantity) or nil
    if type(q) ~= "number" then return nil end
    return q >= e.count, ("%d/%d"):format(q, e.count)
end
EVAL.money = function(e)
    local have = math.floor((GetMoney() or 0) / 10000)
    return have >= (e.gold or 0), ("%dg/%dg"):format(have, e.gold or 0)
end

local function Gate(g)
    local any = false
    for _, q in ipairs(g.quests) do
        local v
        if g.gate == "isQuestTurnedIn" then v = TurnedIn(q)
        elseif g.gate == "isQuestAvailable" then v = not TurnedIn(q)
        elseif g.gate == "isOnQuest" then v = OnQuest(q)
        elseif g.gate == "isQuestComplete" then v = OnQuest(q) and QuestComplete(q) end
        any = any or v
    end
    return any
end

-- elements whose completion proves the steps before them
local QUESTY = { accept = true, acceptmultiple = true, turnin = true, complete = true, equip = true }

--- Element text for the window.
function X.ElementText(e)
    if e.text and e.text ~= "" then return e.text end
    if e.tag == "accept" then return "Accept " .. QuestName(e.quest)
    elseif e.tag == "turnin" then return "Turn in " .. QuestName(e.quest)
    elseif e.tag == "complete" then
        local o = OnQuest(e.quest) and Objective(e.quest, e.obj)
        return (o and o.text) or ("Complete " .. QuestName(e.quest))
    elseif e.tag == "collect" or e.tag == "itemcount" then
        return ("Collect %s%s"):format(ItemName(e.item), (e.count or 1) > 1 and (" x" .. e.count) or "")
    elseif e.tag == "equip" then return "Equip " .. ItemName(e.item)
    elseif e.tag == "zone" then return "Travel to " .. e.zone
    elseif e.tag == "reputation" then return "Reputation"
    elseif e.tag == "skill" then return ("%s %d"):format(e.skill or "?", e.level or 0)
    elseif e.tag == "money" then return ("Have %dg"):format(e.gold or 0)
    elseif e.tag == "currency" then return ("Have %d of the currency"):format(e.count or 0)
    end
    return nil
end

-------------------------------------------------------------------------------
-- Progress
-------------------------------------------------------------------------------
local function Ticks(key)
    local cdb = ns.cdb
    if not cdb then return {} end
    cdb.rxp = cdb.rxp or {}
    cdb.rxp.ticks = cdb.rxp.ticks or {}
    cdb.rxp.ticks[key] = cdb.rxp.ticks[key] or {}
    return cdb.rxp.ticks[key]
end

-- Travel steps you have reached, per guide: { [step id] = true }. A travel
-- step is true only while you stand in its zone, so without this it turned
-- back into the current step the moment you walked into the dungeon.
local function Arrived(key, create)
    local cdb = ns.cdb
    if not cdb then return nil end
    cdb.rxp = cdb.rxp or {}
    cdb.rxp.arrived = cdb.rxp.arrived or {}
    if create and not cdb.rxp.arrived[key] then cdb.rxp.arrived[key] = {} end
    return cdb.rxp.arrived[key]
end

-- Ticks used to be stored under the step's number. Move them to the step's
-- id once, by position (the best that can be known about an old tick).
local function MigrateTicks(ticks, steps)
    local old
    for k in pairs(ticks) do
        if type(k) == "number" then old = old or {} old[#old + 1] = k end
    end
    if not old then return end
    for _, i in ipairs(old) do
        local on = ticks[i]
        ticks[i] = nil
        if on == true and steps[i] and steps[i].id then ticks[steps[i].id] = true end
    end
end

--- Evaluates every step of a guide. Returns steps (each with .state =
--- "done" / "skipped" / "current" / "next" / "todo", and per element .done /
--- .prog), the current index, done count and total.
function X.Evaluate(key)
    local c = cache[key]
    if c and GetTime() - c.t < 0.3 then return c[1], c[2], c[3], c[4] end
    local steps, cur, done, total = X.EvaluateNow(key)
    cache[key] = { steps, cur, done, total, t = GetTime() }
    return steps, cur, done, total
end

function X.EvaluateNow(key)
    local steps = X.Steps(key)
    if not steps then return nil end
    local ticks = Ticks(key)
    MigrateTicks(ticks, steps)
    local arrived = Arrived(key)
    local n = #steps
    for _, s in ipairs(steps) do
        s.skipped = false
        s.here = nil
        if s.gates then
            for _, g in ipairs(s.gates) do
                if not Gate(g) then s.skipped = true end
            end
        end
        local tracked, all, questDone = 0, true, false
        local zoneOnly = true
        for _, e in ipairs(s.elements) do
            if e.tag ~= "zone" and EVAL[e.tag] then zoneOnly = false end
        end
        for _, e in ipairs(s.elements) do
            e.done, e.prog = nil, nil
            local f = EVAL[e.tag]
            if f and (e.tag ~= "zone" or zoneOnly) then
                local ok, d, prog = pcall(f, e)
                if ok and e.tag == "zone" then
                    -- inside the place the step travels to counts as there
                    -- (#arrive, written by the planner), and so does having
                    -- been there once for this guide
                    s.here = d == true or (type(s.arrive) == "string" and InPlace(s.arrive))
                    d = s.here or (arrived ~= nil and arrived[s.id] == true)
                end
                if ok and d ~= nil then
                    e.done, e.prog = d, prog
                    tracked = tracked + 1
                    if not d then all = false end
                    if d and QUESTY[e.tag] then questDone = true end
                end
            end
        end
        s.tracked = tracked
        s.own = tracked > 0 and all
        s.evidence = s.own and questDone and not s.skipped
        s.ticked = ticks[s.id] == true
        s.travel = zoneOnly and tracked > 0
    end
    -- later quest progress proves the earlier steps; #completewith next
    -- travel steps end with the step after them
    local later = false
    for i = n, 1, -1 do
        local s = steps[i]
        s.done = s.ticked or s.own or later
        if s.completewith and steps[i + 1] and steps[i + 1].done and not s.done then s.done = true end
        if s.evidence or (s.ticked and not s.skipped) then later = true end
    end
    local cur, done, total = nil, 0, 0
    for i, s in ipairs(steps) do
        if s.skipped and not s.ticked then
            s.state = "skipped"
        else
            total = total + 1
            if s.done then
                done = done + 1
                s.state = "done"
            elseif not cur then
                cur = i
                s.state = "current"
            else
                s.state = "todo"
            end
        end
    end
    -- Latch a travel step the first time you stand there with everything
    -- before it done: only then is it the step you were on, and not some
    -- later "go back to Ironforge" that happens to match where you are.
    local frontier = true
    for _, s in ipairs(steps) do
        if s.state ~= "skipped" then
            if s.travel and s.here and frontier and not (arrived and arrived[s.id]) then
                arrived = arrived or Arrived(key, true)
                if arrived then arrived[s.id] = true end
            end
            if not s.done then frontier = false end
        end
    end
    -- a travel step that runs alongside the next one shows with it
    if cur and steps[cur].completewith then
        for j = cur + 1, n do
            if steps[j].state == "todo" then steps[j].state = "next" break end
        end
    end
    return steps, cur, done, total
end

--- Tick the current step by hand (talk-to and kill steps have nothing to
--- read), or untick the last ticked one.
--- `index` is the step's number as shown (step.index); it is stored under
--- the step's id so it stays on the same step when the guide changes length.
function X.Tick(key, index, on)
    cache[key] = nil
    local t = Ticks(key)
    local steps = X.Steps(key)
    local s = steps and steps[index]
    if not s then return end
    MigrateTicks(t, steps)
    t[s.id] = on and true or nil
    -- unticking a travel step by hand also forgets that you were there
    if not on then
        local a = Arrived(key)
        if a then a[s.id] = nil end
    end
end

--- Forgets the hand ticks and travel latches of a guide.
function X.ResetTicks(key)
    cache[key] = nil
    local r = ns.cdb and ns.cdb.rxp
    if r and r.ticks then r.ticks[key] = nil end
    if r and r.arrived then r.arrived[key] = nil end
end

-------------------------------------------------------------------------------
-- Map pins
-------------------------------------------------------------------------------
local zoneIndex
local function ZoneMap(name)
    if not name then return nil end
    if not zoneIndex then
        zoneIndex = {}
        if C_Map and C_Map.GetMapChildrenInfo then
            for _, root in ipairs({ 947, 1414, 1415 }) do
                local ok, list = pcall(C_Map.GetMapChildrenInfo, root, nil, true)
                if ok and type(list) == "table" then
                    for _, m in ipairs(list) do
                        if m.name and not zoneIndex[m.name] then zoneIndex[m.name] = m.mapID end
                    end
                end
            end
        end
    end
    return zoneIndex[name]
end

local function MapName(id)
    if not (C_Map and C_Map.GetMapInfo and id) then return nil end
    local ok, info = pcall(C_Map.GetMapInfo, id)
    return ok and info and info.name or nil
end

-- The waypoint on the map right now: map id, x, y (0..1), or nil when there
-- is none. `false` when the client cannot say.
local function CurrentWaypoint()
    if not (C_Map and C_Map.HasUserWaypoint and C_Map.GetUserWaypoint) then return false end
    local ok, has = pcall(C_Map.HasUserWaypoint)
    if not ok then return false end
    if not ns.Plain(has) then return nil end
    local ok2, wp = pcall(C_Map.GetUserWaypoint)
    if not ok2 or type(wp) ~= "table" then return false end
    local pos = wp.position
    local x, y
    if type(pos) == "table" then
        if type(pos.GetXY) == "function" then
            local ok3, px, py = pcall(pos.GetXY, pos)
            if ok3 then x, y = px, py end
        else
            x, y = pos.x, pos.y
        end
    end
    return ns.Plain(wp.uiMapID), ns.Plain(x), ns.Plain(y)
end

-- Is the waypoint on the map the one we put there last? The last pin is kept
-- with the character, so a /reload does not make our own pin look foreign.
local function WaypointIsOurs()
    local map, x, y = CurrentWaypoint()
    if map == nil then return true end           -- nothing there: free to set
    if map == false then return false end         -- cannot tell: leave it alone
    local last = ns.cdb and ns.cdb.rxp and ns.cdb.rxp.pin
    if type(last) ~= "table" or type(x) ~= "number" or type(y) ~= "number" then return false end
    return last.map == map and math.abs((last.x or -1) - x) < 0.003 and math.abs((last.y or -1) - y) < 0.003
end
X.WaypointIsOurs = WaypointIsOurs

--- Puts a map pin on a step's first location. Returns true when placed.
--- `auto` = the planner moving the pin by itself on a new step: it then
--- never replaces a waypoint you (or another addon) set. A click always pins.
function X.Pin(step, quiet, auto)
    local p = step and step.pins and step.pins[1]
    if not p then return false end
    if auto and not WaypointIsOurs() then
        ns:Diag("rxp.pin", "left alone: the waypoint on the map is not ours")
        return false
    end
    local map = p.map
    if not map or (p.zone and MapName(map) ~= p.zone) then map = ZoneMap(p.zone) or map end
    local placed = false
    if map and C_Map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        placed = pcall(function()
            if C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(map) == false then error("no pins here") end
            C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, p.x / 100, p.y / 100))
            if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
        end)
    end
    if placed and ns.cdb then
        -- read back what the client stored, so the comparison later is exact
        local m, x, y = CurrentWaypoint()
        ns.cdb.rxp = ns.cdb.rxp or {}
        if m and type(x) == "number" and type(y) == "number" then
            ns.cdb.rxp.pin = { map = m, x = x, y = y }
        else
            ns.cdb.rxp.pin = { map = map, x = p.x / 100, y = p.y / 100 }
        end
    end
    ns:Diag("rxp.pin", ("%s map=%s %.1f,%.1f placed=%s"):format(tostring(p.zone), tostring(map), p.x, p.y, tostring(placed)))
    if not quiet then
        ns:Print(("%s %.1f, %.1f%s"):format(p.zone or "?", p.x, p.y, placed and " (pin set on your map)" or " (no pin: check your map)"))
    end
    return placed
end

-------------------------------------------------------------------------------
-- RestedXP itself
-------------------------------------------------------------------------------
function X.HasRXP()
    local rxp = _G.RXP
    return type(rxp) == "table" and type(rxp.LoadGuideTable) == "function"
end

--- Starts the same guide in RestedXP's own window (imported guides only).
function X.OpenInRXP(key)
    local g = X.Get(key)
    if not (g and not g.generated and X.HasRXP()) then return false end
    local ok, err = pcall(_G.RXP.LoadGuideTable, _G.RXP, g.group, g.name)
    ns:Diag("rxp.open", ("%s ok=%s %s"):format(key, tostring(ok), tostring(err or "")))
    return ok
end
