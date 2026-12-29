-------------------------------------------------------------------------------
-- Shockblessed -- Pages.lua
--
-- The pages of the main window that are drawn as plain frames in the Theme
-- (Guide.lua hosts each one inside its scroll area):
--   overview   the dashboard: three meters, what to do next (ranked: free
--              and ready first, then runs, then buys), cooldowns and
--              lockouts, and your numbers while the stats column is hidden
--   (the gear sheet is Sheet.lua, Activities is Planner.lua; the old
--   level-58 roadmap page was retired on 21 Dec 2026)
--   trinkets   the trinket bar's settings and every trinket ranked
--   settings   tabs of switches, sizes and colours (what they do lives in
--              Settings.lua and in each module)
--   help       commands and what the colours mean
-- Each builder is (frame, width) -> height. Pages.Summary(key) gives the
-- live line under each rail entry.
-------------------------------------------------------------------------------
local _, ns = ...

local P = {}
ns.Pages = P

local T = ns.Theme
local C = T.C
local GAP = 12

-------------------------------------------------------------------------------
-- Reads
-------------------------------------------------------------------------------
local function N(fnName, ...)
    local f = _G[fnName]
    if type(f) ~= "function" then return nil end
    local ok, v = pcall(f, ...)
    if not ok then return nil end
    v = ns.Plain(v)
    return type(v) == "number" and v or nil
end

local function RatingBonus(constName)
    local idx = _G[constName]
    if type(idx) ~= "number" then return nil end
    return N("GetCombatRatingBonus", idx)
end

-- Divine Precision 2/2 adds 8% Holy spell hit that the client's number does
-- not include (both Shockadin builds take it; see CharacterTab.lua).
local DIVINE_PRECISION = 8

function P.Stats()
    local caps = ns.GearData and ns.GearData.CAPS or { meleeHit = 8, spellHit = 17 }
    local s = {}
    s.spellPower = N("GetSpellBonusDamage", 2)
    local sr, sm = RatingBonus("CR_HIT_SPELL"), N("GetSpellHitModifier")
    if sr or sm then s.spellHit = (sr or 0) + (sm or 0) + DIVINE_PRECISION end
    local mr, mm = RatingBonus("CR_HIT_MELEE"), N("GetHitModifier")
    if mr or mm then s.meleeHit = (mr or 0) + (mm or 0) end
    s.spellCrit = N("GetSpellCritChance", 2)
    s.int = N("UnitStat", "player", 4)
    s.mana = N("UnitPowerMax", "player", 0)
    s.capSpell, s.capMelee = caps.spellHit or 17, caps.meleeHit or 8
    -- one set of caps for the whole window: the stats column's, when it
    -- offers them, so Overview and the column cannot disagree
    if type(ns.Caps) == "function" then
        local ok, c = pcall(ns.Caps)
        if ok and type(c) == "table" then
            if type(c.gearHit) == "number" then s.capMelee = c.gearHit end
            if type(c.holyCap) == "number" then s.capSpell = c.holyCap end
            -- the gear goal plus the talent is all Holy is asked to reach
            if type(c.gearHit) == "number" and type(c.talentHit) == "number" then
                s.capSpell = math.min(s.capSpell, c.gearHit + c.talentHit)
            end
            if type(c.text) == "string" and c.text ~= "" then s.capText = c.text end
        end
    end
    return s
end

-- grade of any item id from GearData (pre-raid list first, then raid)
local gradeIndex
function P.GradeOf(id)
    if not id then return nil end
    if not gradeIndex then
        gradeIndex = {}
        local G = ns.GearData or {}
        for _, list in ipairs({ G.raid or {}, G.gear or {} }) do
            for _, g in ipairs(list) do
                for _, o in ipairs(g.options or {}) do
                    if o.id then gradeIndex[o.id] = o end
                end
            end
        end
    end
    local o = gradeIndex[id]
    return o and o.grade, o
end

local function Icon(id)
    local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if id and fn then
        local ok, _, _, _, _, icon = pcall(fn, id)
        if ok and icon then return icon end
    end
    return 134400
end

local function Count(id)
    if not id then return 0 end
    local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
    local ok, n = pcall(fn or function() return 0 end, id, true)
    return (ok and tonumber(n)) or 0
end

local function Ids(pick)
    if not pick then return {} end
    if pick.ids then return pick.ids end
    return { pick.id }
end

-- Slots that still want an upgrade (Sheet.lua reads what you wear), the
-- weakest first. Each entry is a sheet record with .next = the piece to chase.
local SEVERITY = { empty = 1, unlisted = 2, weak = 3, solid = 4, near = 5 }
function P.OpenSteps()
    local S = ns.Sheet
    if not S then return {} end
    local out = {}
    for i, r in ipairs((S.Compute())) do
        if r.next and SEVERITY[r.state] then
            r.order = i
            out[#out + 1] = r
        end
    end
    table.sort(out, function(x, y)
        if SEVERITY[x.state] ~= SEVERITY[y.state] then return SEVERITY[x.state] < SEVERITY[y.state] end
        return x.order < y.order
    end)
    return out
end

-- slots at BiS or near it, of all rated slots
function P.GearScore()
    local S = ns.Sheet
    if not S then return 0, 0 end
    local n = S.Counts((S.Compute()))
    return n.bis + n.near, n.total
end

-------------------------------------------------------------------------------
-- Small drawing helpers
-------------------------------------------------------------------------------
local function ItemTip(owner, id, lines)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    local exists = id and C_Item and C_Item.DoesItemExistByID and C_Item.DoesItemExistByID(id)
    if exists then GameTooltip:SetItemByID(id) else GameTooltip:SetText("Item not known to the client yet") end
    for _, l in ipairs(lines or {}) do
        GameTooltip:AddLine(l[1], l[2] or 0.9, l[3] or 0.9, l[4] or 0.9, true)
    end
    GameTooltip:Show()
end

-- An item line: icon, name (grade coloured), one meta line under it.
local function ItemLine(parent, x, y, width, pick, meta, state)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", x, y)
    f:SetSize(width, 42)
    local id = Ids(pick)[1]
    local icon = T.Icon(f, 30, Icon(id))
    icon:SetPoint("LEFT", 0, 0)
    local gc = pick.grade and T.GRADE[pick.grade]
    icon:SetEdge(gc or C.bronze, 0.95)
    local name = T.Text(f, "body")
    name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -1)
    name:SetPoint("RIGHT", 0, 0)
    local tag = pick.grade and T.Hex(pick.grade, pick.grade .. " ") or ""
    local mark = state == "worn" and T.Hex("good", "  worn") or (state == "bags" and T.Hex("good", "  in bags") or "")
    name:SetText(tag .. (pick.name or "?") .. mark)
    local m = T.Text(f, "meta", "OVERLAY", true)
    m:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -3)
    m:SetWidth(width - 38)
    if m.SetMaxLines then m:SetMaxLines(2) end
    m:SetText((meta or pick.where or "") .. (pick.check and T.Hex("warn", "  (check in game)") or ""))
    f:EnableMouse(true)
    f:SetScript("OnEnter", function(self)
        local lines = {}
        if pick.where then lines[#lines + 1] = { "Where: " .. pick.where, 1, 0.82, 0 } end
        if pick.check then lines[#lines + 1] = { "Sources disagree on this one: check it in game.", 0.91, 0.64, 0.23 } end
        if pick.ids and #pick.ids > 1 then lines[#lines + 1] = { "Two items: " .. pick.name, 0.8, 0.8, 0.8 } end
        ItemTip(self, id, lines)
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return f
end

local function Para(parent, x, y, width, text, kind)
    local fs = T.Text(parent, kind or "body", "OVERLAY", true)
    fs:SetPoint("TOPLEFT", x, y)
    fs:SetWidth(width)
    fs:SetText(text)
    return fs, math.max(14, math.ceil(fs:GetStringHeight() or 14))
end

local function Live(key, fn)
    local G = ns.Guide
    if G and G.rows then G.rows["page:" .. key] = { fn = fn } end
    fn()
end

-------------------------------------------------------------------------------
-- Overview
-------------------------------------------------------------------------------
local function StatRow(card, y, width, label)
    local l = T.Text(card, "body")
    l:SetPoint("TOPLEFT", 14, y)
    l:SetText(label)
    local v = T.Text(card, "number")
    v:SetPoint("TOPRIGHT", -14, y)
    v:SetJustifyH("RIGHT")
    local bar = T.Bar(card, 6)
    bar:SetPoint("TOPLEFT", 14, y - 18)
    bar:SetWidth(width - 28)
    return v, bar
end

local function fmt(v, pct) if not v then return "?" end return pct and ("%.1f%%"):format(v) or tostring(math.floor(v + 0.5)) end

local Money, GoalGold, Reals      -- defined with the Gold and Reals sections below

-- Drawn only while the stats column is hidden: the column shows the same
-- numbers, and one copy is enough.
local function OverviewStats(parent, x, y, w)
    local card = T.Card(parent, "Your numbers", "live")
    card:SetPoint("TOPLEFT", x, y)
    card:SetSize(w, 270)
    local cy = card.top
    local sp = { StatRow(card, cy, w, "Spell power (Holy)") }
    local sh = { StatRow(card, cy - 38, w, "Spell hit") }
    local mh = { StatRow(card, cy - 76, w, "Melee hit") }
    local cr = { StatRow(card, cy - 114, w, "Spell crit") }
    local it = { StatRow(card, cy - 152, w, "Intellect  /  mana") }
    local now = P.Stats()
    local _, nh = Para(card, 14, cy - 192, w - 28, now.capText or
        ("Gold marks are the raid-boss caps: %d%% spell, %d%% melee. Spell hit counts Divine Precision."):format(now.capSpell, now.capMelee), "small")
    card.need = -cy + 192 + nh + 12
    Live("ov.stats", function()
        local s = P.Stats()
        sp[1]:SetText(fmt(s.spellPower))
        sp[2]:Set(s.spellPower or 0, 600, nil, C.gold)
        local function hit(row, v, cap)
            local short = v and (cap - v) or nil
            row[1]:SetText(v and (fmt(v, true) .. " / " .. cap .. "%" ..
                (short and short > 0.05 and T.Hex("bad", ("  %.1f short"):format(short)) or T.Hex("good", "  capped"))) or "?")
            row[2]:Set(v or 0, cap * 1.25, cap, (v and v >= cap) and C.good or C.warn)
        end
        hit(sh, s.spellHit, s.capSpell)
        hit(mh, s.meleeHit, s.capMelee)
        cr[1]:SetText(fmt(s.spellCrit, true))
        cr[2]:Set(s.spellCrit or 0, 30, nil, C.teal)
        it[1]:SetText(fmt(s.int) .. "  /  " .. fmt(s.mana))
        it[2]:Set(s.int or 0, 400, nil, C.teal)
    end)
    return card
end

-------------------------------------------------------------------------------
-- Consumables: what is missing, split by what you can do about it
-------------------------------------------------------------------------------
-- Every helpful aura on you, by spell id and by name. nil in combat (aura
-- fields may be secret there) or when the read fails.
local function ActiveAuras()
    if InCombatLockdown() then return nil end
    local set = {}
    local ok = pcall(function()
        for i = 1, 80 do
            local a = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
            if not a then break end
            local id, name = ns.Plain(a.spellId), ns.Plain(a.name)
            if id then set[id] = true end
            if name then set[name] = true end
        end
    end)
    return ok and set or nil
end

-- Which item of a group is the one running now, found by its use spell:
-- item key and its place in the group's list. nil when it cannot be told
-- (food and oils do not show their item in the aura).
local function ActiveItem(CS, slot, set)
    local spells, nameCount = {}, {}
    for i, k in ipairs(slot.items) do
        local e = CS:Entry(k)
        if e and e.id then
            local ok, sname, sid = pcall(C_Item.GetItemSpell, e.id)
            sname, sid = ok and ns.Plain(sname) or nil, ok and ns.Plain(sid) or nil
            if sname or sid then
                spells[i] = { sname, sid }
                if sname then nameCount[sname] = (nameCount[sname] or 0) + 1 end
            end
        end
    end
    for i, k in ipairs(slot.items) do
        local sp = spells[i]
        if sp and sp[2] and set[sp[2]] then return k, i end
    end
    for i, k in ipairs(slot.items) do       -- a name only when one item has it
        local sp = spells[i]
        if sp and sp[1] and nameCount[sp[1]] == 1 and set[sp[1]] then return k, i end
    end
    return nil
end

--- The gaps in the active preset:
---   use     carried but not active: drink, eat or apply it now
---   buy     not carried at all: buy or craft it
---   weaker  a lesser rank is active than the one the preset asks for
--- Each entry is { slot, name, count, want }.
function P.ConsGaps()
    local CS = ns.Consumables
    local out = { use = {}, buy = {}, weaker = {} }
    if not (CS and CS.Missing and CS.state and CS.Name) then return out end
    local ok, miss = pcall(CS.Missing, CS)
    for _, slot in ipairs(ok and miss or {}) do
        local st = CS.state[slot.key]
        local name = (st and st.item and CS:Name(st.item)) or slot.label
        if st and (st.owned or 0) > 0 and (slot.kind == "buff" or slot.kind == "weapon") then
            out.use[#out.use + 1] = { slot = slot, name = name, count = st.count or 0 }
        else
            out.buy[#out.buy + 1] = { slot = slot, name = name, item = st and st.item }
        end
    end
    local set = ActiveAuras()
    local sel = set and CS.Selections and CS:Selections() or nil
    if sel and CS.Entry then
        for _, slot in ipairs((ns.ConsumableData and ns.ConsumableData.slots) or {}) do
            local st, want = CS.state[slot.key], sel[slot.key]
            if slot.ranked and want and st and st.active then
                local wantAt
                for i, k in ipairs(slot.items) do if k == want then wantAt = i end end
                local okA, key, at = pcall(ActiveItem, CS, slot, set)
                if okA and key and wantAt and at > wantAt then
                    out.weaker[#out.weaker + 1] = { slot = slot, name = CS:Name(key), want = CS:Name(want),
                        count = CS.Count and CS:Count(want) or 0 }
                end
            end
        end
    end
    return out
end

local function Names(list, max)
    local names = {}
    for i, e in ipairs(list) do if i <= max then names[#names + 1] = e.name end end
    return table.concat(names, ", ") .. (#list > max and " and more" or "")
end

-------------------------------------------------------------------------------
-- What to do next
-------------------------------------------------------------------------------
local function InBags(id)
    if not id then return 0 end
    local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
    local ok, n = pcall(fn or function() return 0 end, id, false)
    return (ok and tonumber(n)) or 0
end

-- Goals with steps left, for "Resume": { key, title, done, total }. The
-- planner's own list when it offers one, else worked out here.
local function Resumable()
    local PL, X = ns.Planner, ns.RXPLite
    local out = {}
    if not PL then return out end
    if type(PL.Resumable) == "function" then
        local ok, list = pcall(PL.Resumable)
        if ok and type(list) == "table" then return list end
    end
    if not (X and X.Evaluate and PL.DB and PL.Materialize) then return out end
    local okD, db = pcall(PL.DB)
    for _, g in ipairs((okD and type(db) == "table" and db.goals) or {}) do
        local okM, key = pcall(PL.Materialize, g)
        if okM and key then
            local okE, steps, _, done, total = pcall(X.Evaluate, key)
            if okE and steps and type(total) == "number" and total > 0 and (done or 0) < total then
                local title = g.title
                if not title and X.Get then
                    local okG, guide = pcall(X.Get, key)
                    title = okG and guide and guide.name
                end
                out[#out + 1] = { key = g.key or key, title = title or "your activity", done = done or 0, total = total }
            end
        end
    end
    return out
end

local function Activate(key)
    local PL = ns.Planner
    if not (PL and key) then return end
    if type(PL.Activate) == "function" then
        if pcall(PL.Activate, key) then return end
    end
    local ok, db = pcall(PL.DB)
    if ok and type(db) == "table" then
        db.active = key
        PL.lastCurrent = nil
    end
end

-- Reals a dungeon pays on its first clear of the day, from the guide data.
local function DailyReals(name)
    for _, d in ipairs((ns.GuideData and ns.GuideData.dailies) or {}) do
        if d.place == name then return d.reals end
    end
    return nil
end

-- Every candidate gets a tier (what kind of thing it is) and a gain inside
-- the tier. The list is sorted by those, so nothing you must save for can
-- stand above something you can do now:
--   1 free and instant: equip from the bags, a ready cooldown, resume a goal,
--     and anything wrong with what you wear
--   2 the step of the activity you picked
--   3 the best run now
--   4 before the pull: consumables you carry but have not used
--   5 buys you can afford
--   6 things to save for or chase
--   7 nothing picked yet
local function OverviewNext(parent, x, y, w)
    local card = T.Card(parent, "What to do next", "free and ready first, then runs, then buys")
    card:SetPoint("TOPLEFT", x, y)
    local list = {}
    local function Add(tier, gain, icon, title, text, button, fn)
        list[#list + 1] = { tier = tier, gain = tonumber(gain) or 0, icon = icon, title = title, text = text,
            button = button, fn = fn, n = #list }
    end
    local function Go(tab) return function() ns.Guide:SelectTab(tab) end end
    local function Span(sec)
        if sec >= 86400 then return ("%dd %dh"):format(math.floor(sec / 86400), math.floor(sec % 86400 / 3600)) end
        if sec >= 3600 then return ("%dh %dm"):format(math.floor(sec / 3600), math.floor(sec % 3600 / 60)) end
        return ("%dm"):format(math.max(1, math.floor(sec / 60)))
    end

    local PL, X, S, TR, GD, FG = ns.Planner, ns.RXPLite, ns.Sheet, ns.Trinkets, ns.GoldData, ns.FG
    local gold = Money()
    local copperHave = gold * 10000
    local function Coins(copper) return (FG and FG.Gold and FG.Gold(copper)) or (math.floor(copper / 10000) .. "g") end
    local function EquipNow(id, inv, label)
        return function()
            if S and S.Equip then S.Equip(id, inv, label) return end
            if InCombatLockdown() then ns.Guide:Status("Cannot change gear in combat.") return end
            pcall((C_Item and C_Item.EquipItemByName) or EquipItemByName, id, inv)
        end
    end
    local function Worn(inv)
        local ok, id = pcall(GetInventoryItemID, "player", inv)
        return ok and ns.Plain(id) or nil
    end

    ---------------------------------------------------------------- tier 1
    -- something wrong with what you wear (the old "Ready to pull" card)
    local equipSeen = {}
    local bagTrinkets
    if TR and TR.Equipped and TR.BagTrinkets then
        local okB, bt = pcall(TR.BagTrinkets)
        bagTrinkets = okB and type(bt) == "table" and bt or {}
        local nextBag = 1
        for _, slot in ipairs({ 13, 14 }) do
            if not Worn(slot) then
                local t = bagTrinkets[nextBag]
                if t and TR.Swap then
                    nextBag = nextBag + 1
                    t.taken = true
                    if t.id then equipSeen[t.id] = true end
                    Add(1, 95, t.icon or Icon(t.id), "Empty trinket slot: equip " .. (t.name or "a trinket"),
                        "It is in your bags. An empty slot gives nothing.", "Equip", function() TR.Swap(t, slot) end)
                else
                    Add(1, 95, "INV_Misc_QuestionMark", "Empty trinket slot",
                        "You carry no trinket to put in it.", "See trinkets", Go("trinkets"))
                end
            end
        end
    end
    if not Worn(16) then
        Add(1, 99, "INV_Sword_04", "No weapon equipped", "Seals and judgements need one.", "See the slot", Go("gear"))
    end
    if not Worn(18) then
        Add(1, 60, "INV_Misc_Book_09", "No libram equipped", "The relic slot is empty.", "See the slot", Go("gear"))
    end

    -- upgrades already in the bags: free, takes a second
    local owned
    if S and type(S.OwnedBetter) == "function" then
        local ok, l = pcall(S.OwnedBetter)
        if ok and type(l) == "table" then owned = l end
    end
    if owned then
        for i, o in ipairs(owned) do
            if i <= 3 and o.betterId and not equipSeen[o.betterId] then
                equipSeen[o.betterId] = true
                local g = tonumber(o.gain)
                local how = ""
                if g and g > 0 then how = T.Hex("good", (" by about %.0f spell power"):format(g))
                elseif o.grade and o.wornGrade then how = (": graded %s against %s"):format(o.grade, o.wornGrade)
                elseif not o.wornId then how = ": the slot is empty" end
                Add(1, 80 + math.min(15, math.max(0, g or 0)) - i * 0.01, Icon(o.betterId), "Equip: " .. (o.betterName or "an upgrade"),
                    ("%s: it is in your bags and beats what you wear%s."):format(o.slotName or "Gear", how) ..
                        (type(o.note) == "string" and o.note ~= "" and ("  " .. T.Hex("text2", o.note)) or ""),
                    "Equip", EquipNow(o.betterId, o.slot, o.betterName))
            end
        end
    else
        -- until the gear sheet lists them: the piece it wants next is in the bags
        for i, s in ipairs(P.OpenSteps()) do
            local nx = s.next
            if nx and nx.id and not equipSeen[nx.id] and s.def and s.def.inv and not s.def.pair and InBags(nx.id) > 0 then
                equipSeen[nx.id] = true
                Add(1, 85 - i * 0.01, Icon(nx.id), "Equip: " .. (nx.name or "an upgrade"),
                    ("%s: it is in your bags and beats what you wear."):format(s.def.label or "Gear"),
                    "Equip", EquipNow(nx.id, s.def.inv, nx.name))
            end
        end
        -- and a trinket in the bags graded above one you wear
        local RANK = { S = 1, A = 2, B = 3, C = 4 }
        local worst, worstSlot, worstName
        for _, slot in ipairs({ 13, 14 }) do
            local okE, e = pcall(TR and TR.Equipped or error, slot)
            if okE and e then
                local r = RANK[e.grade or ""] or 5
                if not worst or r > worst then worst, worstSlot, worstName = r, slot, e.name end
            end
        end
        for _, t in ipairs(bagTrinkets or {}) do
            local r = RANK[t.grade or ""]
            if r and worst and r < worst and not t.taken and TR.Swap then
                equipSeen[t.id] = true
                Add(1, 84, t.icon or Icon(t.id), "Equip: " .. (t.name or "a trinket"),
                    ("Trinket: graded %s, in your bags. You wear %s, graded %s."):format(t.grade, worstName or "a trinket",
                        worst == 5 and "lower or not at all" or (({ "S", "A", "B", "C" })[worst])),
                    "Equip", function() TR.Swap(t, worstSlot) end)
                break
            end
        end
    end

    -- profession cooldowns: ready and timed = free gold that takes a minute
    if PL and PL.Cooldowns then
        local okC, cds = pcall(PL.Cooldowns)
        for _, cd in ipairs(okC and cds or {}) do
            if cd.ready then
                local pay, top
                if PL.ProfitText then
                    local okP, a, b = pcall(PL.ProfitText, cd)
                    if okP then pay, top = a, b end
                end
                local head = cd.name:gsub(" %- .*", "")
                local modKey
                for _, m in ipairs((GD and GD.modules) or {}) do if m.timer == cd.name then modKey = m.key end end
                local open = function() if modKey and P.ShowFarm then P.ShowFarm(modKey) else ns.Guide:SelectTab("gold") end end
                local profit = top and tonumber(top.profit)
                local payText = pay and (T.Hex("gold", "At the last auction prices: " .. pay .. ".") .. "  ") or ""
                if profit and profit <= 0 then
                    Add(6, 2, "INV_Misc_PocketWatch_01", "Cooldown ready, but no profit today: " .. head,
                        payText .. "Wait for better prices, or use it for your own needs.", "Open the plan", open)
                elseif cd.known then
                    Add(1, 70 + math.min(9, (profit or 0) / 100000), "INV_Misc_PocketWatch_01", "Craft now: " .. head,
                        payText .. T.Hex("good", "Ready.") .. " Do it first: the next one counts from the cast.", "Open the plan", open)
                else
                    Add(5, 1, "INV_Misc_PocketWatch_01", "Not timed yet: " .. head,
                        payText .. "No cast seen on this character. Use it once and the next one is timed.", "Open the plan", open)
                end
            end
        end
    end

    ------------------------------------------------------------- tiers 1, 2, 7
    -- the activity: its step when one is active, else the one to resume
    local goal, key
    if PL and X and PL.Active then
        local ok, g, k2 = pcall(PL.Active)
        if ok then goal, key = g, k2 end
    end
    if goal and key then
        local ok, steps, cur, done, total = pcall(X.Evaluate, key)
        if ok and steps and total and done and done >= total then
            Add(6, 5, "INV_Misc_Map_01", "Finished: " .. (goal.title or "your activity"),
                T.Hex("good", "Every step is done.") .. " Pick the next one.", "Pick the next", Go("planner"))
        else
            local line = "pick up where you left off"
            if ok and steps and cur and steps[cur] then
                for _, e in ipairs(steps[cur].elements or {}) do
                    local t = X.ElementText(e)
                    if t and not e.done then line = (X.Clean and X.Clean(t)) or t break end
                end
                line = ("Step %d of %d: %s"):format((done or 0) + 1, total or #steps, line)
            end
            Add(2, 50, "INV_Misc_Map_01", "Continue: " .. (goal.title or "your activity"), line, "See the steps", Go("planner"))
        end
    else
        local res = Resumable()
        local best
        for _, r in ipairs(res) do
            local f = (tonumber(r.done) or 0) / math.max(1, tonumber(r.total) or 1)
            if not best or f > best.f then best = { r = r, f = f } end
        end
        if best then
            local r = best.r
            local others = #res - 1
            Add(1, 40 + best.f * 10, "INV_Misc_Map_01",
                ("%s: %s (%d of %d)"):format((r.done or 0) > 0 and "Resume" or "Start", r.title or "your activity", r.done or 0, r.total or 0),
                "You started it and no activity is active now." ..
                    (others > 0 and (" %d more in progress on the Activities page."):format(others) or ""),
                "Resume", function()
                    Activate(r.key)
                    ns.Guide:Status("Resumed: " .. (r.title or "your activity") .. ".")
                    ns.Guide:Rebuild()
                end)
        else
            local count = 0
            if PL and PL.DB then
                local okD, db = pcall(PL.DB)
                count = (okD and type(db) == "table" and db.goals and #db.goals) or 0
            end
            if count == 0 then
                Add(7, 0, "INV_Misc_Map_01", "Pick an activity",
                    "Choose a guide, a gear piece or a gold goal to get steps here.", "Choose one", Go("planner"))
            end
        end
    end

    ---------------------------------------------------------------- tier 3
    -- the dungeon worth the most per run, and where today's Reals are
    if PL and PL.DungeonPicks then
        local ok, picks = pcall(PL.DungeonPicks)
        picks = ok and type(picks) == "table" and picks or {}
        local best = picks[1]
        local have = Reals()
        local function RealsOf(p) return p.reals or DailyReals(p.name) end
        local function RealsText(p)
            local r = RealsOf(p)
            if not r then return nil end
            if p.ranToday then return T.Hex("text3", "Reals here pay once a day for each boss, and you ran it today.") end
            return T.Hex("gold", ("%s today: +%s Reals"):format(p.name, tostring(r))) ..
                (have and T.Hex("text2", (" (you have %d)"):format(have)) or "")
        end
        local function Open(p)
            if FG and FG.CanOpen and FG.CanOpen() and FG.DungeonKey and FG.DungeonKey(p.name) then
                return "Quests and loot", function() FG.OpenDungeon(p.name) end
            end
            return "See activities", Go("planner")
        end
        if best then
            local parts = {}
            -- the chance per run when the planner gives one (a rare spawn or a
            -- quest reward is not the plain drop chance); pieces that cannot
            -- come from this run are left to the conditions line
            local more = 0
            for _, it in ipairs(best.list or {}) do
                local run = type(it.chance) == "number" and it.chance or nil
                if run == nil or run > 0 then
                    if #parts < 3 then
                        local pct = run and math.floor(run * 100 + 0.5) or it.pct
                        parts[#parts + 1] = pct and ("%s %s"):format(it.name, T.Hex("gold", ("%g%%"):format(pct))) or it.name
                    else
                        more = more + 1
                    end
                end
            end
            local text = table.concat(parts, ", ") .. (more > 0 and " and more" or "")
            if #parts > 0 and type((best.list[1] or {}).chance) == "number" then text = text .. T.Hex("text2", " a run") end
            if best.quests then text = T.Hex("good", ("%d quest%s in your log"):format(best.quests, best.quests == 1 and "" or "s")) .. "  ·  " .. text end
            if type(best.conditions) == "string" and best.conditions ~= "" then text = text .. "  " .. T.Hex("warn", best.conditions) end
            local rt = RealsText(best)
            if rt then text = text .. "\n" .. rt end
            if best.entriesText ~= nil or best.capped ~= nil then
                -- the planner counts entries for this dungeon itself
                if best.capped and type(best.entriesText) == "string" then
                    text = T.Hex("bad", "Hourly cap reached: " .. best.entriesText .. ".") .. "  " .. text
                end
            else
                local n, left = 0, nil
                if PL.EntriesHour then
                    local okE, a, b = pcall(PL.EntriesHour)
                    if okE then n, left = tonumber(a) or 0, tonumber(b) end
                end
                if n >= (PL.ENTRY_CAP or 5) and left then
                    text = T.Hex("bad", ("Hourly dungeon cap reached, next entry in %s."):format(Span(left))) .. "  " .. text
                end
            end
            local title = "Best run now: " .. best.name
            if best.ranToday then title = title .. T.Hex("text3", ("  (run %d today)"):format(best.ranToday)) end
            local label, fn = Open(best)
            Add(3, 50, "INV_Misc_Key_14", title, text, label, fn)
        end
        -- another dungeon whose Reals are still unearned today
        local rp, rv
        for i, p in ipairs(picks) do
            local v = tonumber(tostring(RealsOf(p) or ""):match("%d+"))
            if i > 1 and v and not p.ranToday and (not rv or v > rv) then rp, rv = p, v end
        end
        local bestV = best and not best.ranToday and tonumber(tostring(RealsOf(best) or ""):match("%d+")) or 0
        if rp and rv > bestV then
            local label, fn = Open(rp)
            Add(3, 40, "INV_Misc_Coin_02", ("Reals: %s today: +%s Reals"):format(rp.name, tostring(RealsOf(rp))),
                (have and ("You have %d. "):format(have) or "") .. "Each boss pays once a day, so a dungeon you have not run today pays in full.",
                label, fn)
        end
    end

    ------------------------------------------------------------ tiers 4 to 6
    -- consumables of the active preset
    local CS = ns.Consumables
    if CS and CS.Missing then
        local gaps = P.ConsGaps()
        local label = "Consumables"
        local pk = CS.PresetKey and CS:PresetKey()
        for _, pr in ipairs(CS.PRESETS or {}) do if pr.key == pk then label = pr.label end end
        if #gaps.use > 0 or #gaps.weaker > 0 then
            local bits = {}
            if #gaps.use > 0 then bits[#bits + 1] = "Use now: " .. Names(gaps.use, 4) .. "." end
            for i, g in ipairs(gaps.weaker) do
                if i <= 2 then bits[#bits + 1] = T.Hex("warn", ("Weaker rank active: %s, not %s."):format(g.name, g.want)) end
            end
            Add(4, 30, "INV_Potion_76", "Before you pull: " .. label, table.concat(bits, "  "), "Check readiness", function()
                if CS.Panel and CS.Panel.Show then CS.Panel:Show() else ns.Guide:SelectTab("consumables") end
            end)
        end
        if #gaps.buy > 0 then
            local cost, priced = 0, 0
            for _, g in ipairs(gaps.buy) do
                local e = g.item and CS.Entry and CS:Entry(g.item)
                local c = e and e.id and GD and GD.Quote and GD.Quote(e.id)
                if c then cost, priced = cost + c, priced + 1 end
            end
            local can = priced > 0 and cost <= copperHave
            Add(can and 5 or 6, 20, "INV_Potion_83", "Buy or craft: " .. Names(gaps.buy, 4),
                label .. ": you carry none of these." .. (priced > 0 and ("  One of each: about %s%s."):format(Coins(cost),
                    priced < #gaps.buy and (", %d not priced"):format(#gaps.buy - priced) or "") or ""),
                "Pick items", Go("consumables"))
        end
    end

    -- the gold goal: one "save for", the same one the Gold page shows
    local goalId
    if GD and GD.Goal then
        local g = GD.Goal()
        goalId = g.id
        local ownsIt = g.id and (InBags(g.id) > 0 or (g.equip and Worn(g.equip) == g.id))
        if not ownsIt and (g.gold or 0) > 0 then
            local src = g.quote and ("  Price: " .. GD.QuoteText(g.quote.source, g.quote.age) .. ".") or
                (g.typed and "  Price typed by hand." or "  No auction price seen yet.")
            if gold >= g.gold then
                Add(5, 60, g.id and Icon(g.id) or "INV_Misc_Coin_02", ("Buy: %s (%dg)"):format(g.name, g.gold),
                    ("You have %dg: enough.%s"):format(gold, src), "Open the goal", Go("gold"))
            else
                local farm = P.Farm and P.Farm()
                local rate, word = nil, nil
                if farm and GD.Rate then rate, word = GD.Rate(farm) end
                local need = g.gold - gold
                Add(6, 60, g.id and Icon(g.id) or "INV_Misc_Coin_02", ("Save for: %s (%dg)"):format(g.name, g.gold),
                    ("You have %dg, %dg to go%s.%s"):format(gold, need,
                        (rate and rate > 0) and (": about %.1f hours at %s (%d g/h, %s)"):format(need / rate, farm.name, rate, word) or "", src),
                    "See the farms", Go("gold"))
            end
        end
    end

    -- gear: buys you can afford, then what to save for, then the top chase
    local buys, saves, chases, realBuys = 0, 0, 0, 0
    local GP = ns.GearPresets
    local preset = GP and GP.info and GP.Current and GP.info[GP.Current()] and GP.info[GP.Current()].label or "Raid"
    local function SeeSlot() ns.Guide:SelectTab("gear") end
    for i, s in ipairs(P.OpenSteps()) do
        local nx = s.next
        if nx and nx.id ~= goalId and not equipSeen[nx.id or 0] and not (nx.id and InBags(nx.id) > 0) then
            local gain = tonumber(s.gain) or tonumber(nx.gain) or (20 - i)
            local c
            if PL and PL.Classify then
                local okK, ck = pcall(PL.Classify, nx.id, nx.src)
                c = okK and type(ck) == "table" and ck or nil
            end
            local kind = c and c.kind
            local slotName = (s.def and s.def.label) or "Gear"
            local copper, source, age
            if GD and GD.Quote then copper, source, age = GD.Quote(nx.id) end
            if kind == "reals" and c.reals then
                local r = Reals()
                if r and r >= c.reals and realBuys < 1 then
                    realBuys = realBuys + 1
                    Add(5, gain, Icon(nx.id), ("Buy with Reals: %s"):format(nx.name),
                        ("%s  ·  %d Reals, you have %d. Pix Xizzix, Booty Bay."):format(slotName, c.reals, r), "See the slot", SeeSlot)
                elseif saves < 1 then
                    saves = saves + 1
                    Add(6, gain, Icon(nx.id), ("Save Reals for: %s (%d Reals)"):format(nx.name, c.reals),
                        ("%s  ·  %s"):format(slotName, r and ("you have %d, %d to go"):format(r, c.reals - r) or "Pix Xizzix, Booty Bay"),
                        "See the slot", SeeSlot)
                end
            elseif copper then
                local price = ("%s (%s)"):format(Coins(copper), GD.QuoteText(source, age))
                if copper <= copperHave and buys < 2 then
                    buys = buys + 1
                    Add(5, gain, Icon(nx.id), ("Buy: %s (%s)"):format(nx.name, Coins(copper)),
                        ("%s  ·  %s  ·  you have %dg"):format(slotName, price, gold), "See the slot", SeeSlot)
                elseif copper > copperHave and saves < 1 then
                    saves = saves + 1
                    Add(6, gain, Icon(nx.id), ("Save for: %s (%s)"):format(nx.name, Coins(copper)),
                        ("%s  ·  %s  ·  you have %dg, %s to go"):format(slotName, price, gold, Coins(copper - copperHave)),
                        "See the slot", SeeSlot)
                end
            elseif (kind == "ah" or kind == "craft") and saves < 1 then
                saves = saves + 1
                Add(6, gain, Icon(nx.id), ("Save for: %s (no auction price seen)"):format(nx.name),
                    ("%s  ·  %s"):format(slotName, nx.src or "source unknown"), "See the slot", SeeSlot)
            elseif chases < 1 and kind ~= "ah" and kind ~= "craft" then
                chases = chases + 1
                Add(6, gain - 100, Icon(nx.id), ("Gear to chase (%s): %s"):format(preset, nx.name),
                    ("%s  ·  %s"):format(slotName, nx.src or "source unknown"), "See the slot", SeeSlot)
            end
        end
    end

    ------------------------------------------------------------------ draw
    table.sort(list, function(a, b)
        if a.tier ~= b.tier then return a.tier < b.tier end
        if a.gain ~= b.gain then return a.gain > b.gain end
        return a.n < b.n
    end)
    local cy = card.top
    local function Row(r)
        local f = CreateFrame("Frame", nil, card)
        f:SetPoint("TOPLEFT", 14, cy)
        f:SetSize(w - 28, 40)
        local ic = T.Icon(f, 34, r.icon)
        ic:SetPoint("LEFT", 0, 0)
        local b
        if r.button then
            -- the things you can do this second get the strong button
            b = T.Button(f, r.button, r.tier == 1 and "primary" or "secondary", nil, r.fn, 24)
            b:SetPoint("RIGHT", 0, 0)
        end
        local tw = w - 28 - 44 - (b and b:GetWidth() + 10 or 0)
        local t = T.Text(f, "body", "OVERLAY", true)
        t:SetPoint("TOPLEFT", 44, -3)
        t:SetWidth(tw)
        t:SetText(T.Hex(r.tier >= 6 and "text2" or "gold", r.title))
        local m = T.Text(f, "meta", "OVERLAY", true)
        m:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -4)
        m:SetWidth(tw)
        if m.SetMaxLines then m:SetMaxLines(3) end
        m:SetText(r.text or "")
        local h = math.max(40, math.ceil((t:GetStringHeight() or 12) + math.min(40, m:GetStringHeight() or 12)) + 12)
        f:SetHeight(h)
        cy = cy - h - 6
    end
    -- everything you can do now is shown; of the rest, the top three
    local later = 0
    for _, r in ipairs(list) do
        if r.tier == 6 then later = later + 1 end
        if r.tier ~= 6 or later <= 3 then Row(r) end
    end
    if #list == 0 then
        local _, h = Para(card, 14, cy, w - 28, T.Hex("good", "Nothing is waiting. Gear, consumables and cooldowns are all in order."))
        cy = cy - h - 8
    end
    card:SetSize(w, -cy + 8)
    return card, -cy + 8
end

-- Three big meters across the top: how far the character is on gear, on
-- being ready to pull, and on the gold goal. Each opens its section.
local function OverviewHero(parent, width)
    local H = 98
    local w = math.floor((width - 2 * GAP) / 3)
    local function Tile(i, title, big, small, frac, color, tab, tip)
        local f = CreateFrame("Button", nil, parent)
        f:SetPoint("TOPLEFT", (i - 1) * (w + GAP), 0)
        f:SetSize(w, H)
        T.Surface(f, C.panel2, 0.92, C.bronze, C.gold)
        local hl = f:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(C.goldL[1], C.goldL[2], C.goldL[3], 0.06)
        local t = T.Text(f, "small")
        t:SetPoint("TOPLEFT", 14, -10)
        t:SetPoint("RIGHT", -12, 0)
        t:SetText(title:upper())
        local n = T.Text(f, "title")
        n:SetPoint("TOPLEFT", 14, -26)
        n:SetText(big)
        n:SetTextColor(color[1], color[2], color[3])
        local m = T.Text(f, "meta")
        m:SetPoint("TOPLEFT", 14, -52)
        m:SetPoint("RIGHT", -12, 0)
        if m.SetWordWrap then m:SetWordWrap(false) end
        m:SetText(small)
        local bar = T.Bar(f, 10)
        bar:SetPoint("BOTTOMLEFT", 14, 12)
        bar:SetWidth(w - 28)
        bar:Set(math.max(0, math.min(1, frac or 0)), 1, nil, color)
        f:SetScript("OnClick", function() ns.Guide:SelectTab(tab) end)
        T.Tip(f, title, tip)
    end
    -- gear
    local good, total = P.GearScore()
    local GP = ns.GearPresets
    local preset = GP and GP.info[GP.Current()].label or "Raid"
    local gf = total > 0 and good / total or 0
    Tile(1, "Gear · " .. preset, ("%d / %d"):format(good, total), "slots at BiS or near it", gf,
        gf >= 0.8 and C.good or (gf >= 0.5 and C.gold or C.warn), "gear", "Counts the slots that hold the best or a near-best piece for the gear preset you picked on the Gear sheet. Click to open it.")
    -- ready to pull
    local CS = ns.Consumables
    local have, want = 0, 0
    if CS and CS.Summary then
        local ok, a, b = pcall(CS.Summary, CS)
        if ok then have, want = a or 0, b or 0 end
    end
    local rf = want > 0 and have / want or 0
    Tile(2, "Ready to pull", ("%d / %d"):format(have, want), "preset buffs active", rf,
        rf >= 0.99 and C.good or (rf >= 0.5 and C.gold or C.warn), "consumables", "How many groups of the active consumable preset are running on you right now. Click to open Consumables.")
    -- gold
    local goal, money = GoalGold(), Money()
    local of = goal > 0 and money / goal or 0
    local rate = P.GoldRate()
    local left = math.max(0, goal - money)
    Tile(3, "Gold · " .. (ns.GoldData and ns.GoldData.Goal().name or "goal"), ("%dg"):format(money),
        left <= 0 and "you can buy it" or (("of %dg"):format(goal) .. (rate and rate > 0 and ("  ·  about %.0f h"):format(left / rate) or "")), of,
        of >= 1 and C.good or C.gold, "gold", "Your gold against the goal on the Gold page. Click to open it.")
    return H
end

-- Cooldowns, today's dungeon runs and this week's raid lockouts
local function OverviewLockouts(parent, x, y, w)
    local PL = ns.Planner
    local card = T.Card(parent, "Cooldowns and lockouts", "today and this week")
    card:SetPoint("TOPLEFT", x, y)
    local cy = card.top
    local colW = math.floor((w - 28 - 2 * GAP) / 3)
    local function Span(sec)
        if sec >= 86400 then return ("%dd %dh"):format(math.floor(sec / 86400), math.floor(sec % 86400 / 3600)) end
        if sec >= 3600 then return ("%dh %dm"):format(math.floor(sec / 3600), math.floor(sec % 3600 / 60)) end
        return ("%dm"):format(math.max(1, math.floor(sec / 60)))
    end
    local function Column(i, title, lines)
        local h = T.Text(card, "small")
        h:SetPoint("TOPLEFT", 14 + (i - 1) * (colW + GAP), cy)
        h:SetText(title:upper())
        local ly = cy - 18
        if #lines == 0 then lines[1] = T.Hex("text3", "nothing yet") end
        for _, l in ipairs(lines) do
            local t = T.Text(card, "meta")
            t:SetPoint("TOPLEFT", 14 + (i - 1) * (colW + GAP), ly)
            t:SetWidth(colW)
            t:SetWordWrap(true)
            t:SetText(l)
            ly = ly - math.max(17, math.ceil(t:GetStringHeight() or 12) + 5)
        end
        return -ly
    end
    local a, b, c = {}, {}, {}
    if PL and PL.Cooldowns then
        for _, cd in ipairs(PL.Cooldowns()) do
            local name = cd.name:gsub(" %- .*", "")
            a[#a + 1] = name .. "  " .. (not cd.known and T.Hex("text3", "not timed yet") or (cd.ready and T.Hex("good", "ready") or T.Hex("warn", Span(cd.left))))
            local pay = PL.ProfitText and PL.ProfitText(cd)
            if pay then a[#a + 1] = T.Hex("text2", "pays ") .. T.Hex("gold", pay) end
        end
    end
    local saved = (PL and PL.Saved and PL.Saved()) or {}
    local today = (PL and PL.RunsToday and PL.RunsToday()) or {}
    local names = {}
    for name in pairs(today) do names[#names + 1] = name end
    table.sort(names)
    if PL and PL.EntriesHour then
        local n, left, where = PL.EntriesHour()
        local cap = PL.ENTRY_CAP or 5
        n = tonumber(n) or 0
        if n > 0 then
            b[#b + 1] = T.Hex(n >= cap and "bad" or "text2", ("Entries this hour  %d / %d"):format(n, cap) ..
                (type(where) == "string" and (" for " .. where) or "")) ..
                ((n >= cap - 1 and left) and T.Hex("warn", "  one frees in " .. Span(left)) or "")
        end
    end
    for _, name in ipairs(names) do b[#b + 1] = T.Hex("good", "run ") .. name .. (today[name] > 1 and T.Hex("text2", "  x" .. today[name]) or "") end
    for _, sv in ipairs(saved) do
        local line = sv.name .. ((sv.total and sv.total > 0) and T.Hex("text2", ("  %d/%d"):format(sv.done or 0, sv.total)) or "") ..
            (sv.resetIn and T.Hex("warn", "  resets in " .. Span(sv.resetIn)) or "")
        if sv.raid then c[#c + 1] = line else b[#b + 1] = T.Hex("warn", "saved ") .. line end
    end
    if #c == 0 then c[1] = T.Hex("good", "every raid is open") end
    local h1 = Column(1, "Profession cooldowns", a)
    local h2 = Column(2, "Dungeons today", b)
    local h3 = Column(3, "Raids this week", c)
    local h = math.max(h1, h2, h3) + 8
    card:SetSize(w, h)
    return h
end

function P.overview(frame, width)
    local hh = OverviewHero(frame, width)
    local _, h = OverviewNext(frame, 0, -(hh + GAP), width)
    local lh = OverviewLockouts(frame, 0, -(hh + GAP + h + GAP), width)
    local y = -(hh + GAP + h + GAP + lh)
    -- the stats column shows your numbers already: the card is only for
    -- when the column is hidden
    local G = ns.Guide
    local column = false
    if G and type(G.dash) == "table" and G.dash.IsShown then
        local ok, shown = pcall(G.dash.IsShown, G.dash)
        column = ok and shown and true or false
    end
    if not column then
        y = y - GAP
        local a = OverviewStats(frame, 0, y, width)
        local ch = math.max(240, a.need)
        a:SetHeight(ch)
        y = y - ch
    end
    return -y + 8
end

-------------------------------------------------------------------------------
-- Reals (the Undermine currency)
-------------------------------------------------------------------------------
function Reals()
    local cur = ns.GuideData and ns.GuideData.currency
    if not (cur and C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo) then return nil end
    local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, cur.id)
    return ok and info and ns.Plain(info.quantity) or nil
end
P.Reals = Reals

-------------------------------------------------------------------------------
-- Trinkets
-------------------------------------------------------------------------------
-- Trinkets that are worth more in some places: what the place must hold,
-- and what the trinket then does (from the item tooltips).
local TRINKET_PLACE = {
    [19812] = { kind = "undead", text = "adds 46 spell damage against undead" },
    [22268] = { kind = "dragonkin", text = "has its proc doubled against dragonkin: 70 spell power for 10 s" },
}
local PLACE_KIND = {
    ["Western Plaguelands"] = "undead", ["Eastern Plaguelands"] = "undead", ["Stratholme"] = "undead",
    ["Scholomance"] = "undead", ["Naxxramas"] = "undead",
    ["Blackrock Spire"] = "dragonkin", ["Upper Blackrock Spire"] = "dragonkin",
    ["Onyxia's Lair"] = "dragonkin", ["Blackwing Lair"] = "dragonkin",
}
-- Two rewards of one quest: you can take only one of them.
local SAME_QUEST = {
    [13965] = "General Drakkisath's Demise", [13968] = "General Drakkisath's Demise",
}
local SAME_QUEST_SRC = {
    [13968] = "Quest reward: General Drakkisath's Demise (Upper Blackrock Spire). Not a drop.",
}
-- Trinkets with no grade: why they are still worth carrying.
local UTILITY_WHY = {
    [12846] = "No stats. Wear it in Stratholme and Scholomance: the undead then drop Scourgestones for Argent Dawn reputation.",
}
local UTILITY_ANY = "Not on any Shockadin list: it adds no spell power, hit or crit worth a slot. Keep it for what its Use does."

local function Here()
    local ok, zone = pcall(GetRealZoneText)
    zone = ok and ns.Plain(zone) or nil
    return type(zone) == "string" and zone ~= "" and zone or nil
end

-- One trinket: icon, name, grade letter, and a click for what you can do
-- with it. Everything else is in the tooltip.
local function TrinketCell(parent, x, y, w, item, info, state)
    local TR = ns.Trinkets
    local f = CreateFrame("Button", nil, parent)
    f:SetPoint("TOPLEFT", x, y)
    f:SetSize(w, 42)
    local grade = item.grade or info.grade
    local gc = grade and T.GRADE[grade]
    T.Fill(f, state == "worn" and C.good or C.panel2, state == "worn" and 0.14 or 0.55, "BACKGROUND")
    local hl = f:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(C.goldL[1], C.goldL[2], C.goldL[3], 0.07)
    local icon = T.Icon(f, 34, item.icon or Icon(item.id))
    icon:SetPoint("LEFT", 4, 0)
    icon:SetEdge(gc or C.bronze, 0.95)
    local score = T.Text(f, grade and "card" or "small")
    score:SetPoint("RIGHT", -8, 0)
    score:SetText(grade or "utility")
    local c = gc or C.text2
    score:SetTextColor(c[1], c[2], c[3])
    local name = T.Text(f, "body", "OVERLAY", true)
    name:SetPoint("LEFT", 45, 0)
    name:SetWidth(w - 45 - (grade and 26 or 50))
    if name.SetMaxLines then name:SetMaxLines(2) end
    local quest = item.id and SAME_QUEST[item.id]
    name:SetText((item.name or "?") .. (quest and ("\n" .. T.Hex("warn", "pick one (same quest)")) or ""))

    -- what a click offers: equip from the bags, plan one you do not own
    local function Options()
        local options = {}
        if state == "bags" and TR and TR.Swap then
            for i, slot in ipairs({ 13, 14 }) do
                local okE, e = pcall(TR.Equipped, slot)
                options[#options + 1] = { icon = item.icon or Icon(item.id), text = ("Equip in trinket slot %d"):format(i),
                    sub = ((okE and e and e.name) and ("Replaces " .. e.name .. ".") or "The slot is empty.") ..
                        (InCombatLockdown() and " You are in combat: it goes in when the fight ends." or ""),
                    pick = function() TR.Swap(item, slot) end }
            end
        elseif state == "get" and item.id and ns.Planner and ns.Planner.Add then
            options[#options + 1] = { icon = "INV_Misc_Map_01", text = "Plan it",
                sub = "Writes the steps to get it and opens them in Activities.",
                pick = function()
                    ns.Planner.Add({ kind = "item", id = item.id, title = item.name })
                    ns.Guide:SelectTab("planner")
                end }
        end
        local FG = ns.FG
        if item.id and FG and FG.CanOpen and FG.Find and FG.CanOpen() then
            options[#options + 1] = { icon = "INV_Misc_Book_09", text = "Open in Forever Guide",
                sub = "Every source, the map and the auction price.", pick = function() FG.Find(item.id) end }
        end
        return options
    end
    f:SetScript("OnClick", function(self)
        GameTooltip:Hide()
        local options = Options()
        if #options == 0 then return end
        T.Menu(ns.Guide.frame, self, item.name or "Trinket", options, math.max(300, w))
    end)
    f:SetScript("OnEnter", function(self)
        local lines = {}
        if not grade then
            lines[#lines + 1] = { "Utility: " .. (UTILITY_WHY[item.id or 0] or UTILITY_ANY), C.text2[1], C.text2[2], C.text2[3] }
        end
        if info.note then lines[#lines + 1] = { info.note } end
        local src = (item.id and SAME_QUEST_SRC[item.id]) or info.src
        if src then lines[#lines + 1] = { "From: " .. src, 1, 0.82, 0 } end
        if quest then
            lines[#lines + 1] = { ("Pick one: Blackhand's Breadth and Eye of the Beast are rewards of the same quest, %s. You can take only one."):format(quest),
                C.warn[1], C.warn[2], C.warn[3] }
        end
        if info.req then lines[#lines + 1] = { tostring(info.req), C.warn[1], C.warn[2], C.warn[3] } end
        if state == "worn" then lines[#lines + 1] = { "You are wearing it.", 0.36, 0.77, 0.43 }
        elseif state == "bags" then lines[#lines + 1] = { "Click to equip it in slot 1 or slot 2.", C.tealL[1], C.tealL[2], C.tealL[3] }
        elseif state == "get" and item.id and ns.Planner then lines[#lines + 1] = { "Click to plan how to get it.", C.tealL[1], C.tealL[2], C.tealL[3] } end
        ItemTip(self, item.id, lines)
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

function P.trinkets(frame, width)
    local TR = ns.Trinkets
    if not TR then return 40 end
    local bar = CreateFrame("Frame", nil, frame)
    bar:SetPoint("TOPLEFT", 0, 0)
    bar:SetSize(width, 38)
    T.Surface(bar, C.panel, 0.92, C.bronzeD)
    local on = T.Check(bar, "Show the trinket bar", function() return ns:GetOption("trinkets.enabled") end,
        function(v) ns:SetOption("trinkets.enabled", v) end)
    on:SetPoint("LEFT", 14, 0)
    local set = T.Button(bar, "Bar settings", "secondary", nil, function() P.OpenSettings("bars") end, 24)
    set:SetPoint("RIGHT", -10, 0)
    T.Tip(set, "Bar settings", "Size, scale, how its list opens and the greyed trinkets, on the Settings page.")

    local card = T.Card(frame, "Trinkets", "S is best  ·  click one to equip or plan it")
    card:SetPoint("TOPLEFT", 0, -38 - GAP)
    card:SetWidth(width)
    local cy = card.top
    local cols = width >= 860 and 4 or 3
    local cw = math.floor((width - 24 - (cols - 1) * 6) / cols)

    local worn, bags = {}, TR.BagTrinkets()
    for _, slot in ipairs({ 13, 14 }) do
        local e = TR.Equipped(slot)
        if e then worn[#worn + 1] = e end
    end
    -- everything listed that you do not own: the strong ones, then the situational ones
    local have = {}
    for _, list in ipairs({ worn, bags }) do
        for _, t in ipairs(list) do if t.id then have[t.id] = true end end
    end
    -- the other reward of a quest you already took a trinket from is gone
    local taken = {}
    for id, quest in pairs(SAME_QUEST) do if have[id] then taken[quest] = true end end
    local strong, situational, raid, seen = {}, {}, {}, {}
    local G = ns.GearData or {}
    local byId = {}
    for _, g in ipairs(G.gear or {}) do
        if g.slot == "Trinkets" then
            for _, o in ipairs(g.options or {}) do
                if o.id then byId[o.id] = o end
                if o.id and not have[o.id] and o.grade ~= "X" and not seen[o.id] and not taken[SAME_QUEST[o.id] or ""] then
                    seen[o.id] = true
                    if o.grade == "C" then situational[#situational + 1] = o else strong[#strong + 1] = o end
                end
            end
        end
    end
    for _, g in ipairs(G.raid or {}) do
        if g.slot == "Trinkets" then
            for _, o in ipairs(g.options or {}) do
                if o.id and not have[o.id] and not seen[o.id] then seen[o.id] = true raid[#raid + 1] = o end
            end
        end
    end

    -- where you are, and the trinket that is special there
    local zone = Here()
    if zone then
        local kind = PLACE_KIND[zone]
        local line = "Here: " .. T.Hex("gold", zone) .. "."
        local said = false
        for id, tp in pairs(TRINKET_PLACE) do
            if tp.kind == kind then
                local o = byId[id]
                local nm = (o and o.name) or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or "A trinket"
                local st = "you do not own it"
                for _, t in ipairs(worn) do if t.id == id then st = T.Hex("good", "you wear it") end end
                for _, t in ipairs(bags) do if t.id == id then st = T.Hex("warn", "it is in your bags: click it below to equip") end end
                line = line .. ("  %s %s (%s)."):format(nm, tp.text, st)
                said = true
            end
        end
        if not said then line = line .. T.Hex("text2", "  No trinket on the list is special here.") end
        local _, lh = Para(card, 14, cy, width - 28, line, "body")
        cy = cy - lh - 8
    end

    local function Group(title, list, state)
        if #list == 0 then return end
        local h = T.Text(card, "small")
        h:SetPoint("TOPLEFT", 14, cy - 4)
        h:SetText(("%s (%d)"):format(title, #list))
        cy = cy - 20
        for i, t in ipairs(list) do
            local col = (i - 1) % cols
            TrinketCell(card, 12 + col * (cw + 6), cy, cw, t, t.info or t, state)
            if col == cols - 1 or i == #list then cy = cy - 48 end
        end
        cy = cy - 4
    end
    Group("WEARING", worn, "worn")
    Group("IN YOUR BAGS: CLICK TO EQUIP", bags, "bags")
    Group("STILL TO GET", strong, "get")
    Group("SITUATIONAL: MANA, ZONES, FILLERS", situational, "get")
    Group("FROM RAIDS", raid, "get")
    card:SetHeight(-cy + 6)
    return 38 + GAP - cy + 14
end

-------------------------------------------------------------------------------
-- Consumables: two presets, one line per stacking group
-------------------------------------------------------------------------------
-- What an hour with a preset costs. Buffs count by how long one bought item
-- lasts (an oil bottle has five uses); potions and runes are per use.
local function PresetCost(CS, CD, view)
    local GD = ns.GoldData
    local c = { hour = 0, use = 0, priced = 0, missing = 0, untimed = 0 }
    if not (GD and GD.Quote) then return c end
    for _, slot in ipairs(CD.slots) do
        local item = CS:PresetItem(view, slot.key)
        local e = item and item ~= "none" and CS:Entry(item)
        if e and e.id then
            local p = GD.Quote(e.id)
            if not p then
                c.missing = c.missing + 1
            elseif slot.kind == "potion" or slot.kind == "rune" then
                c.use, c.priced = c.use + p, c.priced + 1
            else
                local lasts = CD.Lasts and CD.Lasts(e)
                if lasts and lasts > 0 then
                    c.hour, c.priced = c.hour + p * 60 / lasts, c.priced + 1
                else
                    c.untimed = c.untimed + 1
                end
            end
        end
    end
    return c
end

function P.consumables(frame, width)
    local CS, CD = ns.Consumables, ns.ConsumableData
    if not (CS and CD and CS.PRESETS) then return 40 end
    pcall(CS.Refresh, CS)
    local active = CS:PresetKey()
    local view = P.consView or active or "raid"
    P.consView = view
    local function Rebuild() if ns.Guide then ns.Guide:Rebuild() end end
    local function Source(e) return (CD.Source and CD.Source(e)) or (e and e.source) end

    local head = T.Card(frame, "Consumables", "one item per group  ·  potions share a cooldown")
    head:SetPoint("TOPLEFT", 0, 0)
    head:SetWidth(width)
    local x = 14
    for _, pr in ipairs(CS.PRESETS) do
        local em = T.Art(head, pr.key == "raid" and "preset_raid" or "preset_dungeon", "ARTWORK", 0)
        if em then
            em:SetSize(28, 28)
            em:SetPoint("TOPLEFT", x, head.top + 1)
            x = x + 32
        end
        local b = T.Button(head, pr.label, "secondary", nil, function() P.consView = pr.key Rebuild() end, 26)
        b:SetPoint("TOPLEFT", x, head.top)
        b:SetSelected(view == pr.key)
        T.Tip(b, pr.label, pr.why .. " Click to look at it and edit it.")
        x = x + b:GetWidth() + 6
    end
    local use = T.Button(head, active == view and "On the ring now" or "Use this preset", active == view and "ghost" or "primary", nil, function()
        CS:UsePreset(view)
        ns.Guide:Status("The ring now uses the preset: " .. view .. ".")
        Rebuild()
    end, 26)
    use:SetPoint("TOPRIGHT", -14, head.top)
    T.Tip(use, "Use this preset", "Points the consumables ring and the readiness check at this preset. Nothing is drunk.")
    local reset = T.Button(head, "Reset", "ghost", nil, function() CS:ResetPreset(view) Rebuild() end, 26)
    reset:SetPoint("RIGHT", use, "LEFT", -6, 0)
    T.Tip(reset, "Reset", "Puts this preset back to the stock list.")
    local hint = T.Text(head, "meta")
    hint:SetPoint("TOPLEFT", 14, head.top - 34)
    hint:SetWidth(width - 28)
    hint:SetWordWrap(true)
    local lines = { "Click a line to choose its item. The buffs stack with each other. Potions do not: every potion shares one 2 minute cooldown, and runes share another." }
    local FG = ns.FG
    local cost = PresetCost(CS, CD, view)
    if cost.priced > 0 and FG and FG.Gold then
        local bits = {}
        if cost.hour > 0 then
            bits[#bits + 1] = T.Hex("gold", ("An hour of this preset costs about %s"):format(FG.Gold(cost.hour))) ..
                T.Hex("text2", ": each buff by how long it lasts (flask 2 h, elixirs 1 h, food 15 min, an oil bottle five uses).")
        end
        if cost.use > 0 then
            bits[#bits + 1] = T.Hex("gold", ("Potions and runes: %s for one of each"):format(FG.Gold(cost.use))) ..
                T.Hex("text2", ", on top, each time you drink.")
        end
        local gaps = {}
        if cost.missing > 0 then gaps[#gaps + 1] = ("%d not priced"):format(cost.missing) end
        if cost.untimed > 0 then gaps[#gaps + 1] = ("%d with no known length"):format(cost.untimed) end
        local age = FG.PriceAge and FG.PriceAge()
        if age and FG.AgeText then gaps[#gaps + 1] = ("Forever Guide prices %s old"):format(FG.AgeText(age)) end
        if #gaps > 0 then bits[#bits + 1] = T.Hex("text2", "(" .. table.concat(gaps, ", ") .. ")") end
        lines[#lines + 1] = table.concat(bits, "  ")
    end
    -- what to do about the preset on the ring: use, buy, or a weak rank
    local weakerBy = {}
    if view == active then
        local gaps = P.ConsGaps()
        if #gaps.use > 0 then lines[#lines + 1] = T.Hex("warn", "Use now") .. " (in your bags, not active): " .. Names(gaps.use, 8) .. "." end
        if #gaps.buy > 0 then lines[#lines + 1] = T.Hex("bad", "Buy or craft") .. " (you carry none): " .. Names(gaps.buy, 8) .. "." end
        for _, g in ipairs(gaps.weaker) do
            weakerBy[g.slot.key] = g
            lines[#lines + 1] = T.Hex("warn", "Weaker rank active") .. (": %s is running, the preset asks for %s%s."):format(g.name, g.want,
                (g.count or 0) > 0 and (" (you carry %d)"):format(g.count) or "")
        end
        if #gaps.use == 0 and #gaps.buy == 0 and #gaps.weaker == 0 then
            lines[#lines + 1] = T.Hex("good", "Everything in this preset is active or carried.")
        end
    end
    hint:SetText(table.concat(lines, "\n"))
    head:SetHeight(-(head.top - 34) + math.ceil(hint:GetStringHeight() or 11) + 12)
    local y = -(head:GetHeight() + GAP)

    local list = T.Card(frame, view == "raid" and "Raid (expensive)" or "Dungeons (cheap)", active == view and "active" or "not on the ring")
    list:SetPoint("TOPLEFT", 0, y)
    list:SetWidth(width)
    local cy = list.top
    local colW = math.floor((width - 28 - GAP) / 2)
    local n = 0
    for _, slot in ipairs(CD.slots) do
        local item = CS:PresetItem(view, slot.key)
        if not slot.optional or (item and item ~= "none") or (CS.state[slot.key] and CS.state[slot.key].owned > 0) then
            local col = n % 2
            local f = CreateFrame("Button", nil, list)
            f:SetPoint("TOPLEFT", 14 + col * (colW + GAP), cy)
            f:SetSize(colW, 44)
            T.Fill(f, C.panel2, 0.55, "BACKGROUND")
            local hl = f:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(C.goldL[1], C.goldL[2], C.goldL[3], 0.07)
            local none = not item or item == "none"
            local ic = T.Icon(f, 34, none and "INV_Misc_QuestionMark" or CS:Icon(item))
            ic:SetPoint("LEFT", 5, 0)
            if none and ic.tex and ic.tex.SetDesaturated then ic.tex:SetDesaturated(true) end
            local count = none and 0 or CS:Count(item)
            local st = CS.state[slot.key]
            local t = T.Text(f, "body")
            t:SetPoint("TOPLEFT", ic, "TOPRIGHT", 9, -3)
            t:SetPoint("RIGHT", -34, 0)
            t:SetText(none and T.Hex("text3", "Nothing") or CS:Name(item))
            local num = T.Text(f, "body")
            num:SetPoint("TOPRIGHT", -8, -8)
            num:SetText(none and "" or T.Hex(count > 0 and "good" or "warn", "x" .. count))
            local m = T.Text(f, "meta")
            m:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -4)
            m:SetPoint("RIGHT", -8, 0)
            if m.SetWordWrap then m:SetWordWrap(false) end
            -- one word for where this line stands: running, in the bags, or to buy
            local weak = weakerBy[slot.key]
            local timed = slot.kind == "buff" or slot.kind == "weapon"
            local where = ""
            if none then where = ""
            elseif weak then where = T.Hex("warn", "  weaker rank active: " .. weak.name)
            elseif timed and st and st.active then where = T.Hex("good", "  active")
            elseif count > 0 then where = timed and T.Hex("warn", "  use now") or T.Hex("good", "  carried")
            else where = T.Hex("bad", "  buy or craft") end
            m:SetText(T.Hex("gold", slot.label) .. where)
            f:SetScript("OnClick", function(self)
                GameTooltip:Hide()
                local options = {}
                local function Add(key, name, o)
                    o.text, o.on = name, key == (item or "none")
                    o.pick = function() CS:SetPresetItem(view, slot.key, key) Rebuild() end
                    options[#options + 1] = o
                end
                for _, k in ipairs(slot.items) do
                    local e, have = CS:Entry(k), CS:Count(k)
                    local sub = {}
                    if e and e.note then sub[1] = e.note end
                    local src = Source(e)
                    if src then sub[#sub + 1] = T.Hex("text3", src) end
                    Add(k, CS:Name(k), { icon = CS:Icon(k), sub = table.concat(sub, "  ·  "),
                        right = T.Hex(have > 0 and "good" or "text3", "x" .. have) })
                end
                Add("none", "Nothing", { sub = "Leave this group out of the preset." })
                T.Menu(ns.Guide.frame, self, slot.label, options, math.max(330, colW))
            end)
            f:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(slot.label, 1, 0.82, 0)
                GameTooltip:AddLine(slot.rule or "", 0.9, 0.9, 0.9, true)
                if not none then
                    local e = CS:Entry(item)
                    if e and e.note then GameTooltip:AddLine(CS:Name(item) .. ": " .. e.note, 0.7, 0.7, 0.7, true) end
                    local src = Source(e)
                    if src then GameTooltip:AddLine("From: " .. src, 0.75, 0.85, 1, true) end
                    local GD = ns.GoldData
                    local p, source, age
                    if e and e.id and GD and GD.Quote then p, source, age = GD.Quote(e.id) end
                    if p and FG and FG.Gold then
                        local lasts = CD.Lasts and CD.Lasts(e)
                        GameTooltip:AddLine(("Price: %s each (%s)%s"):format(FG.Gold(p), GD.QuoteText(source, age),
                            (timed and lasts) and (", about %s an hour"):format(FG.Gold(p * 60 / lasts)) or ""), 1, 0.82, 0, true)
                    end
                end
                if weak then GameTooltip:AddLine(("%s is running. It is a weaker rank than %s."):format(weak.name, weak.want), C.warn[1], C.warn[2], C.warn[3], true) end
                GameTooltip:AddLine("Click to choose.", C.tealL[1], C.tealL[2], C.tealL[3])
                GameTooltip:Show()
            end)
            f:SetScript("OnLeave", function() GameTooltip:Hide() end)
            n = n + 1
            if col == 1 then cy = cy - 50 end
        end
    end
    if n % 2 == 1 then cy = cy - 50 end
    list:SetHeight(-cy + 8)
    return -y + list:GetHeight() + 8
end

-------------------------------------------------------------------------------
-- Settings
-------------------------------------------------------------------------------
local function Bind(path)
    if path:find("^ui%.") then
        return function() return ns.UI.Get(path:sub(4)) end, function(v) ns.UI.Set(path:sub(4), v) end
    end
    return function() return ns:GetOption(path) end, function(v) ns:SetOption(path, v) end
end

-- One row of a settings card. A row is a table:
--   path / choice / step / swatch = option path ("ui.x" lives in ns.UI)
--   check = true with get and set  = a switch that is not a plain option
--   on = true       an option that counts as on until it is switched off
--   def             stock value, for rows without one in ns.DEFAULTS
--   button, run     (confirm = true asks for a second click)
--   note            a line of text        draw(card, width) = your own control
local function RowAccess(r)
    if r.get then return r.get, r.set end
    local get, set = Bind(r.path or r.choice or r.step or r.swatch)
    if r.on then return function() return get() ~= false end, set end
    if r.def ~= nil then
        return function()
            local v = get()
            if v == nil then return r.def end
            return v
        end, set
    end
    return get, set
end

local function RowDefault(r)
    if r.on then return true end
    if r.def ~= nil then return r.def end
    local path = r.path or r.choice or r.step or r.swatch
    if path and not path:find("^ui%.") then return ns.Settings.Default(path) end
    return nil
end

local Percent = function(v) return ("%d%%"):format(math.floor(v * 100 + 0.5)) end

local function ConfirmButton(card, r)
    local b = T.Button(card, r.button, "secondary", nil, nil, 22)
    local armed = false
    b:SetScript("OnClick", function(self)
        if r.confirm and not armed then
            armed = true
            self:SetText("Click again to confirm")
            C_Timer.After(4, function() armed = false; self:SetText(r.button) end)
            return
        end
        armed = false
        self:SetText(r.button)
        r.run()
    end)
    if r.tip then T.Tip(b, r.button, r.tip) end
    return b
end

-- controls: every control of the page, so that one change repaints them all
local function SettingsCard(parent, title, rows, w, controls)
    local card = T.Card(parent, title)
    local list = {}
    for _, r in ipairs(rows) do
        local c
        if r.note then
            c = CreateFrame("Frame", nil, card)
            local fs = T.Text(c, "meta", "OVERLAY", true)
            fs:SetPoint("TOPLEFT")
            fs:SetWidth(w - 28)
            fs:SetText(type(r.note) == "function" and r.note() or r.note)
            c:SetSize(w - 28, math.ceil(fs:GetStringHeight() or 12) + 2)
        elseif r.draw then
            c = r.draw(card, w - 28)
        elseif r.button then
            c = ConfirmButton(card, r)
        else
            local get, write = RowAccess(r)
            local function set(v)
                write(v)
                for _, other in ipairs(controls) do if other.Refresh then other:Refresh() end end
            end
            if r.choice then c = T.Choice(card, r.text, r.options, get, set, r.tip, w - 28)
            elseif r.step then c = T.Stepper(card, r.text, get, set, r.min, r.max, r.by, r.fmt)
            elseif r.swatch then c = T.Swatches(card, r.text, r.options, get, set, r.free)
            else c = T.Check(card, r.text, get, set, r.tip) end
        end
        list[#list + 1] = c
        controls[#controls + 1] = c
    end
    local h = -T.Stack(card, list, 14, card.top, 6) + 8
    card:SetSize(w, h)
    return card, h
end

-- colours to pick from for the nameplates
local PALETTE = {}
for _, c in ipairs({
    { "Purple", 0.78, 0.35, 1.00 }, { "Teal", 0.30, 0.95, 0.85 }, { "Gold", 1.00, 0.82, 0.20 }, { "Sky blue", 0.35, 0.75, 1.00 },
    { "Green", 0.40, 1.00, 0.35 }, { "Pink", 1.00, 0.45, 0.75 }, { "White", 1.00, 1.00, 1.00 },
}) do
    local rgb = { c[2], c[3], c[4] }
    PALETTE[#PALETTE + 1] = { value = rgb, color = rgb, text = c[1] }
end
local ACCENTS = {}
for _, a in ipairs(T.ACCENTS) do ACCENTS[#ACCENTS + 1] = { value = a.key, color = a.color, text = a.text } end

-- three small health bars in the colours you picked
local function PlatePreview(card, width)
    local f = CreateFrame("Frame", nil, card)
    f:SetSize(width, 56)
    local bars, barW = {}, math.floor((width - 40) / 3)
    for i, d in ipairs({ { "demon", "Demon", 0.7, 0.38, "tintDemon" }, { "undead", "Undead", 0.55, 0.34, "tintUndead" }, { "execute", "20% health", 0.2, 0, "execute" } }) do
        local b = CreateFrame("Frame", nil, f)
        b:SetSize(barW, 16)
        b:SetPoint("TOPLEFT", 4 + (i - 1) * (barW + 16), -26)
        T.Fill(b, { 0.08, 0.03, 0.03 }, 1, "BACKGROUND")
        local red = b:CreateTexture(nil, "ARTWORK", nil, 0)
        red:SetPoint("TOPLEFT")
        red:SetPoint("BOTTOMLEFT")
        red:SetWidth(math.max(1, barW * d[3]))
        red:SetColorTexture(0.75, 0.12, 0.10, 1)
        b.wash = b:CreateTexture(nil, "ARTWORK", nil, 1)
        b.wash:SetAllPoints(red)
        b.edge = T.Border(b, C.gold, 1, 2, "OVERLAY")
        b.tag = T.Text(b, "small")
        b.tag:SetPoint("BOTTOMLEFT", b, "TOPLEFT", 0, 4)
        b.tag:SetText(d[2])
        b.def = d
        bars[i] = b
    end
    function f:Refresh()
        local p = ns.db.plates
        for _, b in ipairs(bars) do
            local d = b.def
            local c = p.colors[d[1]]
            local on = p.enabled and p[d[5]]
            if d[1] == "execute" then on = on and p.executeStyle ~= "icon" end
            b.wash:SetColorTexture(c[1], c[2], c[3], on and math.min(1, d[4] * (p.wash or 1)) or 0)
            b.edge:SetColor(c, 1)
            b.edge:SetShown(on)
            b.tag:SetTextColor(c[1], c[2], c[3])
        end
    end
    f:Refresh()
    return f
end

-- "hide" tables hold what is switched off; the switches show what is on
local function HideRow(path, key, text, def)
    local get, set = Bind(path)
    return { text = text, def = def,
        get = function() return not (get() or {})[key] end,
        set = function(v)
            local t = ns.Settings.Copy(get() or {})
            t[key] = (not v) and true or nil
            set(t)
        end }
end

local function CharDB(key)
    ns.cdb[key] = ns.cdb[key] or {}
    return ns.cdb[key]
end

local TRINKETS = {
    { path = "trinkets.enabled", text = "Show the trinket bar" },
    { path = "trinkets.ghosts", text = "Show top trinkets you do not own, greyed" },
    { choice = "trinkets.flyout", text = "Open the list on", options = { { value = "hover", text = "Hover" }, { value = "click", text = "Right-click" } } },
    { step = "trinkets.size", text = "Button size", min = 28, max = 56, by = 2 },
    { step = "trinkets.scale", text = "Scale", min = 0.6, max = 1.6, by = 0.1, fmt = Percent },
}

local function MoveButton()
    return { button = "Move buttons", run = function() ns.Mover.Toggle() end,
        tip = "Unlocks everything Shockblessed puts on screen. This window steps aside while you drag and comes back when you click Done." }
end

local TABS = {
    { key = "window", text = "Window", cards = function()
        local sections = {}
        for _, s in ipairs(ns.Guide.SECTIONS) do
            if s.key ~= "overview" then sections[#sections + 1] = HideRow("ui.hideSections", s.key, s.label, true) end
        end
        return {
            { "Look", {
                { swatch = "ui.accent", text = "Button colour", options = ACCENTS, def = "teal" },
                { step = "ui.windowScale", text = "Window size", min = 0.7, max = 1.3, by = 0.05, fmt = Percent, def = 1 },
                { step = "ui.windowSolid", text = "Solid background", min = 0.3, max = 1, by = 0.1, fmt = Percent, def = 1 },
                { path = "ui.art", text = "Painted pictures and frames (after a reload)", on = true },
                { button = "Reload the interface", run = function() ReloadUI() end },
                { button = "Reset the window size and place", run = function() ns.Guide:FitWindow("default"); ns.Guide:Rebuild() end },
            } },
            { "Menu on the left", sections },
            { "Opening", {
                { path = "ui.openLast", text = "Open on the page I was on last", def = false,
                    tip = "Off: the window always opens on Overview." },
                { text = "Live stats column", def = true,
                    get = function() return not ns.UI.Get("dashHidden") end,
                    set = function(v) ns.UI.Set("dashHidden", not v or nil) end },
                { path = "ui.minimap.shown", text = "Minimap button", on = true },
            } },
            { "Around the game", {
                { path = "character.ilvl", text = "Item levels on the character and inspect windows" },
                { text = "Painted spell icons on the action bars", def = true,
                    get = function() return ns.SpellIcons.IsOn() end,
                    set = function(v)
                        CharDB("spellIcons").off = (not v) and true or nil
                        ns.SpellIcons.Refresh()
                        ns.Dashboard.Rebuild()
                    end },
                { text = "Painted game UI (needs EllesmereUI)",
                    tip = "Changes EllesmereUI's own look and puts it back when you switch it off. Outside a fight only; reload once afterwards.",
                    get = function() return ns.UISkin.IsOn() end, set = function(v) ns.UISkin.Set(v) end },
            } },
        }
    end },
    { key = "plates", text = "Nameplates", cards = function()
        return {
            { "Undead and demons", {
                { path = "plates.enabled", text = "Overlays on nameplates" },
                { path = "plates.tintDemon", text = "Colour demons" },
                { swatch = "plates.colors.demon", text = "Demon colour", options = PALETTE, free = true },
                { path = "plates.tintUndead", text = "Colour undead" },
                { swatch = "plates.colors.undead", text = "Undead colour", options = PALETTE, free = true },
                { step = "plates.wash", text = "Colour strength", min = 0, max = 2, by = 0.2, fmt = Percent },
                { path = "plates.typeTag", text = "Demon / Undead tag above the bar" },
            } },
            { "Preview", {
                { draw = PlatePreview },
                { button = "Test on visible plates", run = function() ns.commands.plates.run("test") end },
            } },
            { "Bubbles", {
                { path = "plates.bubble", text = "Red plate: do not attack an immune enemy",
                    tip = "Divine Shield, Blessing of Protection, Ice Block and the like. In a fight the game hides enemy buffs and only tells big defensives apart, so Shield Wall and similar can turn red too." },
                { path = "plates.bubbleWarn", text = "Warning on screen when it is your target" },
                { path = "plates.bubbleAbsorb", text = "Red border for absorb shields too",
                    tip = "Power Word: Shield, Ice Barrier, Mana Shield. You can break those, so this is off by default." },
                { button = "Test for 8 seconds", run = function() ns.Bubble.Test() end },
            } },
            { "Hammer of Wrath", {
                { path = "plates.execute", text = "Light plates at 20% health or less",
                    tip = "The game evaluates the hidden health for the addon, so this works in combat without reading the number." },
                { path = "plates.executeTick", text = "Tick at 20% on every enemy bar" },
                { choice = "plates.executeStyle", text = "Show", options = {
                    { value = "both", text = "Frame + icon" }, { value = "frame", text = "Frame" }, { value = "icon", text = "Icon" } } },
                { swatch = "plates.colors.execute", text = "Colour", options = PALETTE, free = true },
            } },
            { "Stuns and judgements", {
                { path = "plates.stunIcon", text = "Stun icon beside the bar" },
                { path = "plates.stunBox", text = "Gold box while stunned (Judgement of Command)" },
                { path = "plates.stunWide", text = "Also sleep, sap, polymorph, banish" },
                { path = "plates.ccDistinct", text = "Mark breakable crowd control differently from stuns",
                    tip = "Sleep, sap, polymorph and banish break on damage. With this on they get their own mark, so you do not hit them by mistake." },
                { path = "plates.judgeMarker", text = "Corner mark after you judge a unit" },
                { swatch = "plates.colors.judge", text = "Mark colour", options = PALETTE, free = true },
                { step = "plates.judgeSeconds", text = "Mark stays for", min = 4, max = 30, by = 2, fmt = function(v) return v .. " s" end },
            } },
        }
    end },
    { key = "fight", text = "In a fight", cards = function()
        local spells = {}
        for _, list in ipairs({ ns.Dashboard.SPELLS, ns.Dashboard.EMERGENCY }) do
            for _, name in ipairs(list) do
                if ns.Dashboard.KnownSpell(name) then spells[#spells + 1] = HideRow("dashboard.hide", name, name, true) end
            end
        end
        local icons = {
            { path = "procs.enabled", text = "Show proc icons" },
            HideRow("procs.hide", "revelation", "Revelation", true),
        }
        for _, d in ipairs({ { "vengeance", "Vengeance" }, { "soulforge", "Soulforge, 4 pieces" }, { "hexcalibur", "Hexcalibur" }, { "emblem", "Draconic Infused Emblem" } }) do
            icons[#icons + 1] = HideRow("procs.hide", d[1], d[2], true)
        end
        icons[#icons + 1] = { step = "procs.size", text = "Icon size", min = 32, max = 96, by = 4 }
        icons[#icons + 1] = MoveButton()
        return {
            { "Ready square", {
                { path = "dashboard.enabled", text = "Show the spells you can press" },
                { path = "dashboard.rangeDim", text = "Dim ready spells that are out of range" },
                { path = "dashboard.emergencyByHealth", text = "Show emergency spells only when your health is low" },
                { step = "dashboard.scale", text = "Size", min = 0.5, max = 2, by = 0.05, fmt = Percent },
                { step = "dashboard.perRow", text = "Icons in a row", min = 1, max = #ns.Dashboard.SPELLS + 1, by = 1 },
                { step = "dashboard.gap", text = "Space between", min = 0, max = 40, by = 2 },
                { step = "dashboard.middle", text = "Gap in the middle", min = 0, max = 600, by = 20 },
                { choice = "dashboard.align", text = "Line up", options = { { value = "left", text = "Left" }, { value = "center", text = "Centre" }, { value = "right", text = "Right" } } },
                MoveButton(),
            } },
            { "Spells in the square", spells },
            { "Proc icons", icons },
        }
    end },
    { key = "effects", text = "Effects", cards = function()
        local seals, procs, auras = {}, {}, {}
        for _, d in ipairs(ns.Effects.LIST) do
            local list = d.seal and seals or d.aura and auras or procs
            list[#list + 1] = HideRow("effects.hide", d.key, d.label, true)
        end
        auras[#auras + 1] = { note = "A thin sigil on the floor around you while the aura is up. It follows the two settings above: when to show, and brightness." }
        local spells = {
            HideRow("effects.hide", ns.Effects.WRATH.key, ns.Effects.WRATH.label, true),
            { button = "Show me Holy Wrath", run = function() ns.Effects.PreviewWrath() end,
                tip = "Plays the charge and the release once, without casting." },
        }
        return {
            { "Around your character", {
                { note = "Drawn on the screen, not in the world: they stay in the middle and do not follow the sword or a turn of the camera." },
                { path = "effects.enabled", text = "Show seal and proc effects" },
                { choice = "effects.when", text = "Show them", options = { { value = "always", text = "Always" }, { value = "fight", text = "In a fight" } } },
                { step = "effects.strength", text = "Brightness", min = 0.2, max = 1, by = 0.1, fmt = Percent },
                { button = "Show me all of them", run = function() ns.Effects.Preview() end,
                    tip = "Plays each effect for four seconds, also the ones you do not have now." },
            } },
            { "Fit to your character", {
                { path = "effects.zoom", text = "Follow the camera distance (not during a fight)" },
                { step = "effects.size", text = "Size", min = 0.5, max = 2, by = 0.05, fmt = Percent },
                { step = "effects.height", text = "Higher or lower", min = -100, max = 100, by = 5 },
            } },
            { "Seals", seals },
            { "Auras", auras },
            { "Procs", procs },
            { "Spells", spells },
        }
    end },
    { key = "bars", text = "Buttons", cards = function()
        local trinkets = { MoveButton() }
        for i, r in ipairs(TRINKETS) do table.insert(trinkets, i, r) end
        return {
            { "Trinket bar", trinkets },
            { "Consumables", {
                { path = "consumables.ring", text = "Consumables ring button" },
                { path = "consumables.readyCheck", text = "Check consumables on a ready check" },
                { button = "Open the readiness panel", run = function() ns.Consumables.Panel:Show() end },
            } },
            { "Pop-out windows", {
                { text = "Live stats", get = function() return (ns.UI.Get("statFloat") or {}).shown == true end, set = function(v) ns.StatDash.Float(v) end },
                { text = "Activity tracker", get = function() return (ns.UI.Get("trackFloat") or {}).shown == true end, set = function(v) ns.Planner.Tracker(v) end },
            } },
            { "Places on screen", {
                { note = "Puts the proc icons, ready square, trinket bar, ring button, hover button and the two pop-out windows back where they started. To put back only one, right-click it in Move buttons." },
                { button = "Move everything back", confirm = true, run = function()
                    ns:AfterCombat("settings-places-back", function()
                        for _, cmd in ipairs({ "icon", "dash", "trinkets", "ring" }) do ns.commands[cmd].run("reset") end
                        if not CharDB("hover").hidden then ns.Hover.Reset() end
                        if ns.Mover and ns.Mover.ResetItem then
                            ns.Mover.ResetItem("stats")
                            ns.Mover.ResetItem("tracker")
                        end
                    end)
                end },
            } },
            { "Macros", {
                { note = function()
                    local M = ns.Macros
                    if not (M and M.IsPaladin and M.IsPaladin()) then return "The macro set is for paladins. Nothing is installed on this character." end
                    return ("A set of %d Shockadin macros for the game's own macro list. Nothing is ever deleted. A macro of yours with the same name is saved first, and Undo puts it back."):format(#M.DEFS)
                end },
                { button = "Install the macros", confirm = true, run = function() ns.Macros.Install() end,
                    tip = "Same as /sb macros. Needs a free account macro slot for every macro you do not have yet." },
                { button = "Undo: put my own macros back", confirm = true, run = function() ns.Macros.Undo() end,
                    tip = "Same as /sb macros undo. Restores every macro the install replaced." },
            } },
        }
    end },
    { key = "mouse", text = "Mouse", cards = function()
        local function Cursor() return CharDB("cursor") end
        local function Row(field, stock)
            return function() return Cursor()[field] or stock end,
                function(v) Cursor()[field] = v; ns.CursorRing.Apply() end
        end
        local getSize, setSize = Row("size", 36)
        local getPtr, setPtr = Row("ptr", 36)
        return {
            { "Hover casting", {
                { text = "Cast on whatever is under the mouse", get = function() return ns.Hover.IsOn() end, set = function(v) ns.Hover.Set(v) end,
                    tip = "Spells on your bars go to the unit under the cursor: bodies, party and raid frames, nameplates." },
                { text = "Hover button on screen", def = true, get = function() return not CharDB("hover").hidden end, set = function(v) ns.Hover.Show(v) end },
                { button = "Bring the button to the middle", run = function() ns.Hover.Reset() end },
            } },
            { "Pointer", {
                { text = "Glowing ring around the pointer", def = true, get = function() return not Cursor().off end,
                    set = function(v) Cursor().off = (not v) and true or nil; ns.CursorRing.Apply() end,
                    tip = "Helps you find the mouse. It pulses once when a fight starts or when you shake the mouse, and hides over Shockblessed's own windows." },
                { step = true, text = "Ring size", min = 20, max = 160, by = 4, get = getSize, set = setSize, def = 36 },
                { choice = true, text = "Painted pointer", def = "ring",
                    get = function() return ns.CursorRing.Mode() end, set = function(v) ns.CursorRing.SetMode(v) end,
                    options = { { value = "ring", text = "Off" }, { value = "own", text = "Over my windows" } } },
                { note = "The painted pointer switches the game to its software pointer, which follows the mouse a little late and can flicker. Off gives the game's own pointer back." },
                { step = true, text = "Pointer size", min = 20, max = 96, by = 4, get = getPtr, set = setPtr, def = 36 },
            } },
        }
    end },
    { key = "messages", text = "Messages", cards = function()
        local function Flag(key, field)
            return function() return CharDB(key)[field] ~= false end, function(v) CharDB(key)[field] = v end
        end
        -- "all" | "notable" | "off": the option Fights.lua reads (fights.chat).
        -- Anything else it finds there counts as "notable", as it does there.
        local function getFight()
            local v = ns:GetOption("fights.chat")
            if v == "all" or v == "off" then return v end
            return "notable"
        end
        local function setFight(v) ns:SetOption("fights.chat", v) end
        local getStep, setStep = Flag("planner", "chat")
        local getPin, setPin = Flag("planner", "autoPin")
        return {
            { "Chat", {
                { choice = true, text = "After-fight line in chat", get = getFight, set = setFight, def = "notable",
                    options = { { value = "all", text = "Every fight" }, { value = "notable", text = "Notable fights" }, { value = "off", text = "Off" } },
                    tip = "One line when a fight ends. Notable fights: bosses, fights of 20 seconds or more, and results outside your usual range. /sb fight lists the last ones either way." },
                { text = "Next step when an activity step is done", get = getStep, set = setStep, def = true },
                { path = "ui.timerAlert", text = "Profession cooldown is ready", on = true },
            } },
            { "Sound and map", {
                { path = "ui.timerSound", text = "Sound when a profession cooldown is ready", on = true },
                { text = "Map pin on each new activity step", get = getPin, set = setPin, def = true },
            } },
        }
    end },
    { key = "places", text = "Per place", cards = function()
        local S = ns.Settings
        return {
            { "Settings per place", {
                { text = "Keep separate settings for each kind of place", get = S.PlacesOn, set = function(v)
                    S.SetPlaces(v)
                    ns.Guide:Rebuild()
                end },
                { note = function()
                    if not S.PlacesOn() then
                        return "Off: one set of settings everywhere. Switched on, the open world, dungeons, raids and battlegrounds each remember their own."
                    end
                    return "You are in: " .. T.Hex("gold", S.PLACES[S.Place()]) .. ". What you change now counts only for this kind of place, and comes back by itself when you return."
                end },
                { button = "Use my current settings in every place", confirm = true, run = function()
                    S.SameEverywhere()
                    ns.Guide:Status("Every place now starts from the settings you have here.")
                end },
            } },
            { "What is kept per place", {
                { note = "Nameplates, ready square, proc icons, trinket bar and consumables. A place you have not visited yet starts with the settings you arrive with." },
                { note = "The same everywhere: the window's look, the mouse, messages, and where things sit on your screen." },
            } },
        }
    end },
}

local settingsTab = "window"
function P.OpenSettings(tab)
    settingsTab = tab
    ns.Guide:SelectTab("settings")
end
local undo          -- { [row id] = value before } after "defaults", until you leave the tab

function P.settings(frame, width)
    local tab = TABS[1]
    local x = 0
    for _, t in ipairs(TABS) do
        if t.key == settingsTab then tab = t end
        local b = T.Button(frame, t.text, "secondary", nil, function()
            settingsTab, undo = t.key, nil
            if ns.Guide.scrollStatus then ns.Guide.scrollStatus.settings = nil end
            ns.Guide:Rebuild()
        end, 26)
        b:SetPoint("TOPLEFT", x, 0)
        b:SetSelected(t.key == settingsTab)
        x = x + b:GetWidth() + 5
    end
    -- with separate settings per place on, these three tabs change only the
    -- kind of place you are in: say which one, where the eye already is
    local S = ns.Settings
    local cardsTop = 26 + GAP
    if S and S.PlacesOn and S.PlacesOn() and (tab.key == "plates" or tab.key == "fight" or tab.key == "bars") then
        local where = S.PLACES[S.Place()] or "this place"
        local e = T.Button(frame, "Editing: " .. where, "ghost", nil, function()
            settingsTab, undo = "places", nil
            ns.Guide:Rebuild()
        end, 26)
        if x + e:GetWidth() <= width then
            e:SetPoint("TOPRIGHT", 0, 0)
        else                                -- a narrow window: its own line under the tabs
            e:SetPoint("TOPLEFT", 0, -30)
            cardsTop = cardsTop + 30
        end
        e.label:SetTextColor(C.gold[1], C.gold[2], C.gold[3])
        T.Tip(e, "Editing: " .. where, "Separate settings per place are on. What you change on this tab counts only for " ..
            where:lower() .. ". Click for the Per place tab.")
    end

    -- each card goes under the shorter column
    local half = math.floor((width - GAP) / 2)
    local left, right = cardsTop, cardsTop
    local controls, cards = {}, tab.cards()
    for _, c in ipairs(cards) do
        local card, h = SettingsCard(frame, c[1], c[2], half, controls)
        if left <= right then
            card:SetPoint("TOPLEFT", 0, -left)
            left = left + h + GAP
        else
            card:SetPoint("TOPLEFT", half + GAP, -right)
            right = right + h + GAP
        end
    end

    local y = math.max(left, right)
    -- defaults for the rows of this tab that have one, with a way back
    local rows = {}
    for i, c in ipairs(cards) do
        for j, r in ipairs(c[2]) do
            local def
            if not (r.button or r.note or r.draw) then def = RowDefault(r) end
            if def ~= nil then rows[#rows + 1] = { id = i .. "." .. j, row = r, def = def } end
        end
    end
    if #rows > 0 then
        local b = T.Button(frame, undo and "Undo: bring my settings back" or "Put this tab back to its defaults", "secondary", nil, function()
            local S, before, now = ns.Settings, undo, {}
            for _, e in ipairs(rows) do
                local get, set = RowAccess(e.row)
                local want = e.def
                now[e.id] = S.Copy(get())
                if before then want = before[e.id] end
                if want ~= nil and not S.Same(want, now[e.id]) then set(want) end
            end
            undo = (not before) and now or nil
            ns.Guide:Rebuild()
        end, 24)
        b:SetPoint("TOPLEFT", 0, -y)
        y = y + 32
    end
    return y
end

-------------------------------------------------------------------------------
-- Help
-------------------------------------------------------------------------------
-- "Purple" for a colour you may have changed: the nearest plain name
local function ColorWord(c)
    if type(c) ~= "table" then return "coloured" end
    local best, name = 9, "coloured"
    for _, o in ipairs(PALETTE) do
        local d = math.abs(o.color[1] - c[1]) + math.abs(o.color[2] - c[2]) + math.abs(o.color[3] - c[3])
        if d < best then best, name = d, o.text end
    end
    return T.HexOf(c, best < 0.35 and name or "your colour")
end

function P.help(frame, width)
    local colors = (ns.db and ns.db.plates and ns.db.plates.colors) or {}
    -- every command, straight from the list /sb help prints, so it cannot go stale
    local names, lines = {}, {}
    for cmd in pairs(ns.commands or {}) do names[#names + 1] = cmd end
    table.sort(names)
    for _, cmd in ipairs(names) do
        local e = ns.commands[cmd]
        lines[#lines + 1] = T.Hex("goldL", ((e.usage or ("/sb " .. cmd)):gsub("|", "||"))) .. "  " .. (e.desc or "")
    end
    local topics = {
        { "Sections", {
            "Overview: how strong you are and the next best thing to do.",
            "Activities: pick a goal and follow its steps.",
            "Gear: every slot in the game's own order. Gold = best in slot, green = near it. Click a slot for its options.",
            "Trinkets: what to wear, what to chase, and the trinket bar.",
            "Consumables: what to carry, and the presets of the consumables ring.",
            "Gold: your goal, your pace and the farms that pay for it.",
            "History: your fights, gold, gear and crafts over time.",
            "Transmog: try looks on without equipping anything.",
            "Settings (top right): colours, sizes and what shows in a fight.",
        } },
        { "Nameplates", {
            ColorWord(colors.demon) .. " = demon, " .. ColorWord(colors.undead) .. " = undead. You pick both colours in Settings, Nameplates.",
            "Tick at 20% health; a " .. ColorWord(colors.execute) .. " frame and a hammer icon mean Hammer of Wrath can be cast on that unit.",
            "Bright red plate with DON'T ATTACK = that enemy is immune (Divine Shield, Ice Block and so on). /sb bubble check lists what the game can show in a fight.",
            "Box while stunned (off by default, for Seal of Command): Judgement of Command hits harder on a stunned unit.",
        } },
        { "Grades", {
            T.Hex("S", "S") .. " consensus best in slot,  " .. T.Hex("A", "A") .. " best in one source or within about 3 DPS,  " ..
                T.Hex("B", "B") .. " solid,  " .. T.Hex("C", "C") .. " filler,  " .. T.Hex("X", "X") .. " not for you (Horde or Engineering).",
        } },
        { "Moving things", {
            "Everything Shockblessed puts on screen is locked. Move buttons (in the header, or /sb move) unlocks all of it at once.",
            "Drag an item. The mouse wheel nudges it one step; hold Shift for sideways. Right-click puts that one item back.",
            "Done or Escape keeps the new places. Cancel puts everything back where it was. A fight ends it by itself.",
        } },
        { "Gold", {
            "Set what you save for with Change goal on the Gold page, or with /sb goal.",
            "The session counter starts at login. Repairs and things you buy count against it.",
            "Each farm rate says if it is measured, reported or an estimate; your realm's prices move them.",
        } },
        { "History", {
            "Fights, gold, gear and crafts are noted as you play, for this character only.",
            "Nothing is sent anywhere. The notes live in the addon's saved file on your computer.",
        } },
        { "Trinket swaps", {
            "The game does not allow trinket swaps in combat. A swap clicked in combat waits and happens as soon as combat ends; the button says \"queued\" until then.",
        } },
        { "Commands", lines },
    }
    -- one card per topic, each under the shorter of two columns
    local half = math.floor((width - GAP) / 2)
    local left, right = 0, 0
    for _, t in ipairs(topics) do
        local wide = t[1] == "Commands"
        local w = wide and width or half
        local card = T.Card(frame, t[1])
        local cy = card.top
        for _, line in ipairs(t[2]) do
            local _, ph = Para(card, 14, cy, w - 28, line)
            cy = cy - ph - (wide and 4 or 8)
        end
        local h = -cy + 8
        card:SetSize(w, h)
        if wide then
            local y = math.max(left, right)
            card:SetPoint("TOPLEFT", 0, -y)
            left, right = y + h + GAP, y + h + GAP
        elseif left <= right then
            card:SetPoint("TOPLEFT", 0, -left)
            left = left + h + GAP
        else
            card:SetPoint("TOPLEFT", half + GAP, -right)
            right = right + h + GAP
        end
    end
    return math.max(left, right)
end

-------------------------------------------------------------------------------
-- Gold
-------------------------------------------------------------------------------
local session = { start = nil, at = nil }

function Money() return math.floor((GetMoney() or 0) / 10000) end

function P.GoldRate()
    if not session.start then return nil end
    local hours = (GetTime() - session.at) / 3600
    local gained = Money() - session.start
    if hours < 0.05 then return nil, gained, hours end
    return gained / hours, gained, hours
end

function GoalGold()
    return ns.GoldData and ns.GoldData.Goal().gold or 600
end

-- the farm you picked ("Set as my farm"), else the best solo one
local function MyFarm()
    local GD = ns.GoldData
    local key = ns.cdb and ns.cdb.goldFarm
    for _, m in ipairs(GD.modules) do if m.key == key and m.gph and m.kind ~= "locked" then return m end end
    return GD.Best()
end
P.Farm = MyFarm

-- Changing the goal: what you typed so far, kept while the page redraws.
local draft         -- { name, id, gold } while you edit, else nil

-- An item from a link, an id, or a name the client knows: id, name, icon.
local function ReadItem(text)
    text = tostring(text or "")
    local ask = tonumber(text:match("item:(%d+)") or text:match("^%s*(%d+)%s*$")) or text:match("^%s*(.-)%s*$")
    if ask == "" then return nil end
    local get = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local ok, name, link = pcall(get, ask)
    if not ok or type(name) ~= "string" then name = text:match("%[(.-)%]") end
    local id = type(ask) == "number" and ask or (type(link) == "string" and tonumber(link:match("item:(%d+)"))) or nil
    return id, name or (type(ask) == "string" and ask or nil)
end

-- What the item was last listed for, in whole gold.
local function AuctionGold(id)
    local GD = ns.GoldData
    local price = id and GD and GD.Quote and GD.Quote(id)
    return price and math.max(1, math.ceil(price / 10000)) or nil
end

-- typed = the amount is your own figure and stays; otherwise the goal
-- follows the item's auction price whenever one is known (gold is kept as
-- the fallback for a day with no price)
function P.SetGoal(name, id, gold, typed)
    local db, stock = ns.cdb, ns.GoldData.goal
    db.goldGoalItem = not (id == stock.id or name == stock.name) and { name = name, id = id } or nil
    db.goldGoal = gold
    db.goldGoalLive = (not typed) or nil
end

-- Links you shift-click go into the goal box while you are typing in it.
local goalEdit
local function TakeItem(text)
    if not (goalEdit and draft) then return end
    local id, name = ReadItem(text)
    if not name then return end
    draft.id, draft.name = id, name
    local price = AuctionGold(id)
    draft.gold, draft.typed = price or draft.gold, false
    ns.Guide:Rebuild()
end
local function OnLink(link)
    if goalEdit and goalEdit:IsVisible() and goalEdit:HasFocus() and type(link) == "string" then TakeItem(link) end
end
if type(ChatEdit_InsertLink) == "function" then hooksecurefunc("ChatEdit_InsertLink", OnLink)
elseif type(ChatFrameUtil) == "table" and ChatFrameUtil.InsertLink then hooksecurefunc(ChatFrameUtil, "InsertLink", OnLink) end

local function GoalSuggestions(anchor)
    local stock = ns.GoldData.goal
    local options, seen = {}, {}
    local function Add(id, name, sub)
        if seen[id] or #options >= 8 then return end
        seen[id] = true
        local gold = AuctionGold(id)
        options[#options + 1] = { icon = Icon(id), text = name, on = draft.id == id, sub = sub,
            right = gold and T.Hex("gold", gold .. "g") or T.Hex("text3", "no price seen"),
            pick = function()
                draft.id, draft.name, draft.gold = id, name, gold or (id == stock.id and stock.gold) or draft.gold
                draft.typed = false
                ns.Guide:Rebuild()
            end }
    end
    Add(stock.id, stock.name, stock.note)
    local PL = ns.Planner
    local ok, wanted = pcall(PL and PL.Wanted or function() return {} end)
    for _, w in ipairs(ok and wanted or {}) do
        if w.c.kind == "ah" or w.c.kind == "craft" or AuctionGold(w.opt.id) then
            Add(w.opt.id, w.opt.name, w.slot .. "  ·  " .. (w.opt.src or "?"))
        end
    end
    T.Menu(ns.Guide.frame, anchor, "Gear you can buy", options, 360)
end

-- The two boxes under the goal. Returns their height.
local function GoalEditor(card, y, w)
    local function Label(x, text)
        local l = T.Text(card, "small")
        l:SetPoint("TOPLEFT", x, y)
        l:SetText(text)
    end
    local goldX = w - 14 - 90
    Label(14, "WHAT ARE YOU SAVING FOR?")
    Label(goldX, "PRICE IN GOLD")
    local item = T.Edit(card, goldX - 14 - 10 - 104, draft.name)
    item:SetPoint("TOPLEFT", 14, y - 14)
    goalEdit = item
    local gold = T.Edit(card, 90, tostring(draft.gold), nil, true)
    gold:SetPoint("TOPLEFT", goldX, y - 14)
    item:SetScript("OnTextChanged", function(self, user)
        if user then draft.name, draft.id = self:GetText(), nil end
    end)
    gold:SetScript("OnTextChanged", function(self, user)
        if user then draft.gold, draft.typed = tonumber(self:GetText()) or 0, true end
    end)
    local function Drop()
        local kind, id = GetCursorInfo()
        if kind ~= "item" or not id then return end
        ClearCursor()
        TakeItem(tostring(id))
    end
    item:SetScript("OnReceiveDrag", Drop)
    item:HookScript("OnMouseDown", Drop)
    local pick = T.Button(card, "Suggestions", "secondary", 98, nil, 26)
    pick:SetPoint("LEFT", item, "RIGHT", 6, 0)
    pick:SetScript("OnClick", function(self) GoalSuggestions(item) end)
    local function Save()
        local id, name = draft.id, draft.name
        if not id then
            id, name = ReadItem(draft.name)
        end
        if not name or (draft.gold or 0) < 1 then
            ns.Guide:Status("Give the goal a name and a price of at least 1 gold.")
            return
        end
        P.SetGoal(name, id, draft.gold, draft.typed)
        draft = nil
        ns.Guide:Rebuild()
    end
    item:HookScript("OnEnterPressed", Save)
    gold:HookScript("OnEnterPressed", Save)
    local save = T.Button(card, "Save goal", "primary", 90, Save, 24)
    save:SetPoint("TOPLEFT", goldX, y - 48)
    local cancel = T.Button(card, "Cancel", "ghost", 70, function() draft = nil ns.Guide:Rebuild() end, 24)
    cancel:SetPoint("RIGHT", save, "LEFT", -4, 0)
    local tip = T.Text(card, "meta", "OVERLAY", true)
    tip:SetPoint("TOPLEFT", 14, y - 47)
    tip:SetWidth(goldX - 14 - 84)
    tip:SetText("Type a name, drag an item in, or click the box and shift-click a link. It can be anything, a mount too. " ..
        "Leave the suggested price and the goal follows the auction price. Type your own and it stays.")
    return 80 + math.max(0, math.ceil(tip:GetStringHeight() or 24) - 26)
end

local function GoalCard(parent, width)
    local goal = ns.GoldData.Goal()
    local card = T.Card(parent, "Saving for")
    card:SetPoint("TOPLEFT", 0, 0)
    card:SetWidth(width)
    local icon = T.Icon(card, 40, goal.id and Icon(goal.id) or "INV_Misc_Coin_02")
    icon:SetPoint("TOPLEFT", 14, card.top)
    icon:SetEdge(T.GRADE.S, 1)
    icon:EnableMouse(true)
    icon:SetScript("OnEnter", function(self)
        if goal.id then ItemTip(self, goal.id, { goal.note and { goal.note, 1, 0.82, 0 } }) end
    end)
    icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local change = T.Button(card, "Change goal", "secondary", 104, function()
        draft = { name = goal.name, id = goal.id, gold = goal.gold, typed = goal.typed }
        ns.Guide:Rebuild()
    end, 24)
    change:SetPoint("TOPRIGHT", -14, card.top - 2)
    T.Tip(change, "Change goal", "Pick what you save for and what it costs. Overview, Activities and the hours below follow it.")
    change:SetShown(draft == nil)
    local name = T.Text(card, "name")
    name:SetPoint("TOPLEFT", 66, card.top - 2)
    name:SetWidth(width - 66 - 130)
    name:SetText(goal.name)
    local big = T.Text(card, "big")
    big:SetPoint("TOPLEFT", 66, card.top - 19)
    local cy = card.top - 52
    local bar = T.Bar(card, 10)
    bar:SetPoint("TOPLEFT", 14, cy)
    bar:SetWidth(width - 28)
    cy = cy - 18
    local eta = T.Text(card, "body", "OVERLAY", true)
    eta:SetPoint("TOPLEFT", 14, cy)
    eta:SetWidth(width - 28)
    local market = T.Text(card, "meta", "OVERLAY", true)
    market:SetPoint("TOPLEFT", eta, "BOTTOMLEFT", 0, -6)
    market:SetWidth(width - 28)
    Live("gold.goal", function()
        local GD = ns.GoldData
        goal = GD.Goal()                -- the amount follows the auction price
        local have = Money()
        big:SetText(("%dg  /  %dg"):format(have, goal.gold))
        bar:Set(have, goal.gold, nil, have >= goal.gold and C.good or C.gold)
        local need = goal.gold - have
        if need <= 0 then
            eta:SetText(T.Hex("good", "You have enough: go and buy it."))
        else
            local best = MyFarm()
            local per, word = GD.Rate(best)
            local rate = P.GoldRate()
            local text = ("%dg to go"):format(need)
            if per and per > 0 then
                text = text .. (": about %.1f hours at %s (%d g/h, %s)"):format(need / per, best.name, per, word)
            end
            if rate and rate > 5 then text = text .. ("; %.1f hours at this session's pace (%dg/h)"):format(need / rate, rate) end
            eta:SetText(text .. ".")
        end
        -- where the amount comes from, in words
        local bits = { goal.note }
        local q = goal.quote
        local FG = ns.FG
        local function Coins(copper) return (FG and FG.Gold and FG.Gold(copper)) or (math.floor(copper / 10000) .. "g") end
        if goal.live and q then
            bits[#bits + 1] = T.Hex((q.age and q.age > 3 * 86400) and "warn" or "text2",
                ("Price: %s (%s). The goal follows it."):format(Coins(q.copper), GD.QuoteText(q.source, q.age)))
        elseif goal.typed then
            bits[#bits + 1] = ("Price typed by hand: %dg."):format(goal.gold) ..
                (q and ("  Last listed at %s (%s)."):format(Coins(q.copper), GD.QuoteText(q.source, q.age)) or "")
        elseif goal.id then
            bits[#bits + 1] = T.Hex("text2", ("No auction price seen for it yet: using %dg%s."):format(goal.gold,
                goal.priced and (", the figure of " .. goal.priced) or ""))
        end
        local out = {}
        for i = 1, 3 do if bits[i] then out[#out + 1] = bits[i] end end
        market:SetText(table.concat(out, "  "))
    end)
    cy = cy - math.ceil(eta:GetStringHeight() or 12) - 6 - math.ceil(market:GetStringHeight() or 11) - 12
    goalEdit = nil
    if draft then cy = cy - GoalEditor(card, cy, width) end
    card:SetHeight(-cy)
    return -cy
end

-- One line: gold per hour since login or Restart.
local function SessionCard(parent, y, w)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", 0, y)
    f:SetSize(w, 38)
    T.Surface(f, C.panel, 0.92, C.bronzeD)
    local line = T.Text(f, "body")
    line:SetPoint("LEFT", 14, 0)
    Live("gold.session", function()
        local rate, gained, hours = P.GoldRate()
        gained, hours = gained or 0, hours or 0
        line:SetText("This session: " .. (rate and T.Hex("gold", ("%dg an hour"):format(rate)) or T.Hex("text3", "timing...")) ..
            ("  ·  %s in %s"):format(T.Hex(gained >= 0 and "good" or "bad", gained .. "g"),
                hours >= 1 and ("%.1f h"):format(hours) or ("%d min"):format(hours * 60)))
    end)
    local b = T.Button(f, "Restart the timer", "secondary", nil, function()
        session.start, session.at = Money(), GetTime()
        ns.Guide:Rebuild()
    end, 24)
    b:SetPoint("RIGHT", -10, 0)
    T.Tip(b, "This session", "Counts from login or from Restart. Repairs and things you buy count against it.")
    return 38
end

local viewKey -- which module the page shows in full (this session)

local function ViewModule()
    local GD = ns.GoldData
    local key = viewKey or (ns.cdb and ns.cdb.goldFarm)
    for _, m in ipairs(GD.modules) do if m.key == key then return m end end
    return GD.Best()
end

local KIND = {
    solo     = { "Solo", "good" },
    group    = { "Group", "warn" },
    cooldown = { "Cooldown", "clayL" },
    craft    = { "Craft", "clayL" },
    locked   = { "Herbalism", "bad" },
}

local function RateText(m)
    local per = ns.GoldData.Rate(m)
    if per then return ("%d g/h"):format(per) end
    return m.every and ("every %dh"):format(m.every) or "craft"
end

--- Opens the Gold page on one module's plan.
function P.ShowFarm(key)
    viewKey = key
    ns.Guide:SelectTab("gold")
    if P.planY then ns.Guide:ScrollTo(P.planY) end
end

-- A module's icon: the item's own when it names one, so a texture name
-- cannot be wrong; its written icon otherwise.
local function ModIcon(m)
    if m.iconItem then
        local tex = Icon(m.iconItem)
        if tex and tex ~= 134400 then return tex end
    end
    return m.icon
end

-- What a cooldown or a craft pays, from the auction prices known now:
-- "Refined Deeprock Salt +12g 53s", the profit in copper. nil when a price
-- is missing (the plan then shows its dated figure).
local function LiveProfit(m)
    local PL = ns.Planner
    if not PL then return nil end
    if m.timer and PL.Cooldowns and PL.ProfitText then
        local ok, cds = pcall(PL.Cooldowns)
        for _, cd in ipairs(ok and cds or {}) do
            if cd.name == m.timer then
                local ok2, text, top = pcall(PL.ProfitText, cd)
                if ok2 and text then return text, top and top.profit end
            end
        end
    elseif m.craft and PL.CraftProfits then
        local ok, list = pcall(PL.CraftProfits, { crafts = { m.craft } })
        local top = ok and type(list) == "table" and list[1]
        if top and top.profit and ns.FG and ns.FG.Gold then
            return ("%s %s%s"):format(top.name, top.profit >= 0 and "+" or "", ns.FG.Gold(top.profit)), top.profit
        end
    end
    return nil
end

local BASIS_COLOR = { own = "good", measured = "text", reported = "text2", estimate = "warn" }

local function Clock(sec)
    if sec >= 3600 then return ("%dh %dm"):format(math.floor(sec / 3600), math.floor(sec % 3600 / 60)) end
    return ("%d min"):format(math.floor(sec / 60))
end

-- A map pin: set a waypoint on the zone (checked by name), print it, and
-- open the map on right-click.
local function ResolveMap(pin)
    local id, zone = pin[3], pin[2]
    local get = C_Map and C_Map.GetMapInfo
    if not get then return nil end
    local ok, info = pcall(get, id)
    if ok and info and info.name == zone then return id end
    for try = 1400, 1460 do
        local ok2, i2 = pcall(get, try)
        if ok2 and i2 and i2.name == zone then return try end
    end
    return nil
end

local function SetPin(pin)
    local map = ResolveMap(pin)
    local placed = false
    if map and C_Map.SetUserWaypoint and UiMapPoint and UiMapPoint.CreateFromCoordinates then
        placed = pcall(function()
            if C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(map) == false then error("no pins here") end
            C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(map, pin[4] / 100, pin[5] / 100))
            if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then C_SuperTrack.SetSuperTrackedUserWaypoint(true) end
        end)
    end
    ns:Diag("gold.pin", ("%s map=%s placed=%s"):format(pin[1], tostring(map), tostring(placed)))
    ns:Print(("%s: %s %.1f, %.1f%s"):format(pin[1], pin[2], pin[4], pin[5],
        placed and " (pin set on your map)" or " (type /way or check your map)"))
    return map
end

local function OpenMap(pin)
    local map = ResolveMap(pin)
    pcall(function()
        if not (WorldMapFrame and WorldMapFrame:IsShown()) then ToggleWorldMap() end
        if map and WorldMapFrame.SetMapID then WorldMapFrame:SetMapID(map) end
    end)
end

-- the warm card used on this page
local function WarmCard(parent, y, width)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", 0, y)
    f:SetWidth(width)
    T.Fill(f, C.warm, 0.96, "BACKGROUND", -2)
    T.Border(f, C.warmE, 1)
    return f
end

local function Pill(parent, text, color, fill)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(18)
    T.Fill(f, fill or C.warm2, 1, "BACKGROUND")
    T.Border(f, color, 0.8)
    f.text = T.Text(f, "small")
    f.text:SetPoint("CENTER", 0, 0)
    f.text:SetText(text)
    f.text:SetTextColor(color[1], color[2], color[3])
    f:SetWidth(math.floor((f.text:GetStringWidth() or 40) + 14))
    return f
end

-- The module picker: one clickable tile per module.
local function ModuleTiles(parent, y, width)
    local GD = ns.GoldData
    local cols = width >= 800 and 4 or 3
    local tileW = math.floor((width - (cols - 1) * 8) / cols)
    local tileH = 78
    local shown, mine = ViewModule(), MyFarm()
    local running = GD.FarmOpen()
    for i, m in ipairs(GD.modules) do
        local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
        local t = CreateFrame("Button", nil, parent)
        t:SetPoint("TOPLEFT", col * (tileW + 8), y - row * (tileH + 8))
        t:SetSize(tileW, tileH)
        local on = m == shown
        T.Fill(t, on and C.warm2 or C.warm, 1, "BACKGROUND")
        local edge = T.Border(t, on and C.clay or C.warmE, 1, on and 2 or 1)
        local hl = t:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(C.clay[1], C.clay[2], C.clay[3], 0.10)
        local icon = T.Icon(t, 40, ModIcon(m))
        icon:SetPoint("LEFT", 10, 0)
        icon:SetEdge(m.kind == "locked" and C.text3 or C.clay, 0.95)
        if m.kind == "locked" and icon.tex.SetDesaturated then icon.tex:SetDesaturated(true) end
        local name = T.Text(t, "body", "OVERLAY", true)
        name:SetPoint("TOPLEFT", 59, -10)
        name:SetWidth(tileW - 59 - 6)
        if name.SetMaxLines then name:SetMaxLines(2) end
        name:SetTextColor(C.cream[1], C.cream[2], C.cream[3])
        name:SetText(m.name)
        local k = KIND[m.kind] or KIND.solo
        local sub = T.Text(t, "meta")
        sub:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -4)
        sub:SetPoint("RIGHT", -8, 0)
        -- the rate and what kind of number it is; a craft shows today's profit
        local _, word, basis = GD.Rate(m)
        local second
        if word then second = T.Hex(BASIS_COLOR[basis] or "text2", word)
        else
            local _, profit = LiveProfit(m)
            second = profit and T.Hex(profit > 0 and "good" or "bad", (profit >= 0 and "+" or "") .. ns.FG.Gold(profit)) or ""
        end
        sub:SetText(T.Hex(m.gph and "clayL" or "text2", RateText(m)) .. "  " .. second)
        local tag = T.Text(t, "small")
        tag:SetPoint("BOTTOMLEFT", 59, 7)
        tag:SetText((running and running.key == m.key) and T.Hex("good", "Timing now") or
            (m == mine and T.Hex("gold", "My farm") or T.Hex(k[2], k[1])))
        t:SetScript("OnClick", function()
            viewKey = m.key
            ns.Guide:Rebuild()
            ns.Guide:ScrollTo(P.planY)
        end)
        T.Tip(t, m.name, m.pitch .. "\n\nClick to go to its plan.")
        t.edge = edge
    end
    local rows = math.ceil(#GD.modules / cols)
    return rows * (tileH + 8) - 8
end

-- The open module: where, what to do, what drops and what to do with it.
local function ModuleCard(parent, y, width)
    local GD = ns.GoldData
    local m = ViewModule()
    local card = WarmCard(parent, y, width)
    -- terracotta spine
    local spine = card:CreateTexture(nil, "ARTWORK")
    spine:SetPoint("TOPLEFT", 0, 0)
    spine:SetPoint("BOTTOMLEFT", 0, 0)
    spine:SetWidth(3)
    spine:SetColorTexture(C.clay[1], C.clay[2], C.clay[3], 1)

    local icon = T.Icon(card, 52, ModIcon(m))
    icon:SetPoint("TOPLEFT", 18, -16)
    icon:SetEdge(C.clay, 1)
    local title = T.Text(card, "title")
    title:SetPoint("TOPLEFT", icon, "TOPRIGHT", 14, -2)
    title:SetTextColor(C.cream[1], C.cream[2], C.cream[3])
    title:SetText(m.name)
    local k = KIND[m.kind] or KIND.solo
    local line = T.Text(card, "meta")
    line:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -5)
    line:SetText(T.Hex(k[2], k[1]) .. T.Hex("text2", "  ·  " .. m.zone .. "  ·  " .. m.level))

    local up = T.Button(card, "Back to top", "ghost", 84, function() ns.Guide:ScrollTo() end, 18)
    up:SetPoint("TOPRIGHT", -12, -60)
    -- rate on the right
    local rate = T.Text(card, "big")
    rate:SetPoint("TOPRIGHT", -18, -16)
    rate:SetJustifyH("RIGHT")
    rate:SetTextColor(C.clayL[1], C.clayL[2], C.clayL[3])
    local per, word, basis = GD.Rate(m)
    rate:SetText(per and ("%d g/h"):format(per) or (m.every and ("%d h"):format(m.every) or "craft"))
    local range = T.Text(card, "small")
    range:SetPoint("TOPRIGHT", rate, "BOTTOMRIGHT", 0, -3)
    range:SetJustifyH("RIGHT")
    range:SetText(per and (basis == "own" and T.Hex("good", word) or
        (("%d-%d g/h, "):format(m.gph[1], m.gph[3]) .. T.Hex(BASIS_COLOR[basis] or "text2", word)))
        or (m.every and "between two casts" or ""))

    local inner = width - 36
    local cy = -82
    local _, hp = Para(card, 18, cy, inner, m.pitch, "body")
    cy = cy - hp - 12
    -- what kind of number the rate is, with the source's own figure apart
    if m.gph then
        local own, hours, sessions = GD.OwnRate(m.key)
        local lines = {}
        if own and basis == "own" then
            lines[#lines + 1] = T.Hex("good", ("Your own rate: %d g/h"):format(own)) ..
                (", the median of %d timed session%s (%.1f hours)."):format(sessions, sessions == 1 and "" or "s", hours)
        elseif own then
            lines[#lines + 1] = T.Hex("warn", ("Your own timed sessions lost gold (%d g/h over %.1f hours), so the figure below is shown instead."):format(own, hours))
        end
        if m.cited then
            local c = m.cited
            lines[#lines + 1] = ("The source reports %d to %d g/h%s: %s."):format(c[1], c[#c],
                c[3] and (", typical " .. c[2]) or "", m.citedBy or "see below")
            lines[#lines + 1] = T.Hex("warn", ("%d to %d g/h is an estimate for a Shockadin, not a measurement."):format(m.gph[1], m.gph[3]))
        elseif m.basis == "measured" then
            lines[#lines + 1] = ("%d to %d g/h was measured by the source. Nobody timed it on this character."):format(m.gph[1], m.gph[3])
        elseif m.basis == "reported" then
            lines[#lines + 1] = ("%d to %d g/h is what the source reports. Nobody timed it on this character."):format(m.gph[1], m.gph[3])
        else
            lines[#lines + 1] = T.Hex("warn", ("%d to %d g/h is an estimate. No timed figure exists for this farm."):format(m.gph[1], m.gph[3]))
        end
        if basis ~= "own" and m.kind ~= "locked" then
            lines[#lines + 1] = T.Hex("text2", hours > 0 and ("You have timed %s here. After one hour your own rate replaces this."):format(Clock(hours * 3600))
                or "Press Start this farm when you begin. After one hour of your own sessions, your rate replaces this.")
        end
        local _, hb = Para(card, 18, cy, inner, table.concat(lines, "\n"), "meta")
        cy = cy - hb - 12
    elseif m.perUse or m.craft or m.timer then
        -- cooldowns and crafts: today's profit from the prices known now
        local text, profit = LiveProfit(m)
        local line
        if text then
            line = T.Hex(profit and profit <= 0 and "bad" or "clayL", "At the auction prices known now: " .. text ..
                (m.timer and " per use" or " each, after the 5% auction cut") .. ".")
        else
            line = T.Hex("text2", "No live price for every reagent yet. ") .. T.Hex("clayL", (m.perUse or "") .. ".")
        end
        local _, hu = Para(card, 18, cy, inner, line, "body")
        cy = cy - hu - 12
    end

    -- WHERE: pin buttons
    local function Label(text)
        local l = T.Text(card, "small")
        l:SetPoint("TOPLEFT", 18, cy)
        l:SetText(text)
        l:SetTextColor(C.clay[1], C.clay[2], C.clay[3])
        cy = cy - 16
    end
    if m.pins and #m.pins > 0 then
        Label("WHERE TO GO")
        local x = 18
        for _, pin in ipairs(m.pins) do
            local b = T.Button(card, ("%s  %.0f, %.0f"):format(pin[1], pin[4], pin[5]), "warm", nil, nil, 26)
            b:SetIcon("Interface\\Icons\\INV_Misc_Map_01")
            b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
            b:SetScript("OnClick", function(_, button)
                if button == "RightButton" then OpenMap(pin) else SetPin(pin) end
            end)
            T.Tip(b, pin[1], pin[2] .. (" %.1f, %.1f"):format(pin[4], pin[5]) ..
                "\n\nLeft-click: put a pin on your map.\nRight-click: open the map there.")
            if x + b:GetWidth() > width - 18 and x > 18 then x = 18; cy = cy - 32 end
            b:SetPoint("TOPLEFT", x, cy)
            x = x + b:GetWidth() + 8
        end
        cy = cy - 38
    end

    -- WHAT TO DO: numbered steps
    if m.steps and #m.steps > 0 then
        Label("WHAT TO DO")
        for i, s in ipairs(m.steps) do
            local n = T.Text(card, "name")
            n:SetPoint("TOPLEFT", 18, cy)
            n:SetText(T.Hex("clay", i .. "."))
            local _, h = Para(card, 38, cy, inner - 20, s, "body")
            cy = cy - h - 6
        end
        cy = cy - 8
    end

    -- cooldown status
    if m.timer then
        local timers = ns.UI.Get("guideTimers") or {}
        local started = timers[m.timer]
        local st
        if type(started) == "number" then
            local left = started + (m.every or 47) * 3600 - time()
            st = left <= 0 and T.Hex("good", "Ready now: cast it.") or
                T.Hex("text2", ("Ready in %dh %dm."):format(left / 3600, (left % 3600) / 60))
        else
            st = T.Hex("text3", "Not tracked yet: it starts by itself the next time you cast it.")
        end
        local _, h = Para(card, 18, cy, inner, st, "body")
        cy = cy - h - 12
    end

    -- WHAT DROPS: clickable item icons with what to do with each
    if m.loot and #m.loot > 0 then
        Label("WHAT YOU GET AND WHAT TO DO WITH IT")
        local cols = width >= 640 and 3 or 2
        local cw = math.floor((inner - (cols - 1) * 10) / cols)
        local rowH = cols == 2 and 62 or 74
        for i, it in ipairs(m.loot) do
            local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
            local cell = CreateFrame("Button", nil, card)
            cell:SetPoint("TOPLEFT", 18 + col * (cw + 10), cy - row * (rowH + 6))
            cell:SetSize(cw, rowH)
            T.Fill(cell, C.warm2, 1, "BACKGROUND")
            T.Border(cell, C.warmE, 1)
            local hl = cell:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(C.clay[1], C.clay[2], C.clay[3], 0.10)
            local ic = T.Icon(cell, 38, it.id and Icon(it.id) or it.icon)
            ic:SetPoint("LEFT", 7, 0)
            local a = GD.actions[it.what] or GD.actions.ah
            ic:SetEdge(C[a.color] or C.clay, 1)
            local nm = T.Text(cell, "body")
            nm:SetPoint("TOPLEFT", 53, -7)
            nm:SetPoint("RIGHT", -6, 0)
            nm:SetTextColor(C.cream[1], C.cream[2], C.cream[3])
            local have = it.id and Count(it.id) or 0
            nm:SetText(it.name .. (have > 0 and T.Hex("good", ("  x%d"):format(have)) or ""))
            local tag = T.Text(cell, "small")
            tag:SetPoint("TOPLEFT", nm, "BOTTOMLEFT", 0, -3)
            tag:SetPoint("RIGHT", -6, 0)
            tag:SetText(T.Hex(a.color, a.label) .. T.Hex("text2", "  " .. (it.note or "")))
            tag:SetWordWrap(true)
            tag:SetHeight(rowH - 26)
            tag:SetJustifyV("TOP")
            cell:SetScript("OnEnter", function(self)
                local lines = { { a.label .. ": " .. (it.note or ""), C.clayL[1], C.clayL[2], C.clayL[3] } }
                if have > 0 then lines[#lines + 1] = { ("You carry %d."):format(have), 0.36, 0.77, 0.43 } end
                if it.id then lines[#lines + 1] = { "Shift-click to link it in chat.", 0.6, 0.6, 0.6 } end
                if it.id then ItemTip(self, it.id, lines)
                else
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:SetText(it.name, C.cream[1], C.cream[2], C.cream[3])
                    GameTooltip:AddLine(lines[1][1], lines[1][2], lines[1][3], lines[1][4], true)
                    GameTooltip:Show()
                end
            end)
            cell:SetScript("OnLeave", function() GameTooltip:Hide() end)
            cell:SetScript("OnClick", function()
                if it.id and IsShiftKeyDown() then
                    local link = select(2, GetItemInfo(it.id))
                    if link and ChatEdit_InsertLink then ChatEdit_InsertLink(link) end
                end
            end)
        end
        cy = cy - math.ceil(#m.loot / cols) * (rowH + 6) - 8
    end

    -- your own timing: Start when you begin, Stop when you are done
    if m.gph and m.kind ~= "locked" then
        local open = GD.FarmOpen()
        local here = open and open.key == m.key
        local b = T.Button(card, here and "Stop" or "Start this farm", here and "warm" or "clay", 150, function()
            if here then
                local e = GD.FarmStop()
                if e then
                    local gained, span = (e.g1 - e.g0) / 10000, e.t1 - e.t0
                    ns.Guide:Status(("Logged: %s%dg in %s, %d g/h."):format(gained >= 0 and "+" or "", gained, Clock(span), gained / (span / 3600)))
                else
                    ns.Guide:Status("Too short to log: under a minute.")
                end
            elseif GD.FarmStart(m.key) then
                ns.Guide:Status("Timing " .. m.name .. ". Press Stop when you are done.")
            end
            ns.Guide:Rebuild()
        end, 26)
        b:SetPoint("TOPLEFT", 18, cy)
        T.Tip(b, here and "Stop" or "Start this farm", "Notes the time and your gold now and again when you stop. " ..
            "After an hour of sessions on one farm, its tile and the hours to your goal use your own median rate. Repairs and purchases count against it.")
        local run = T.Text(card, "body", "OVERLAY", true)
        run:SetPoint("LEFT", b, "RIGHT", 12, 0)
        run:SetWidth(inner - 174)
        Live("gold.farm", function()
            local o = GD.FarmOpen()
            if o and o.key == m.key and type(o.t0) == "number" and type(o.g0) == "number" then
                local gained = math.floor(((ns.Plain(GetMoney()) or o.g0) - o.g0) / 10000)
                run:SetText(T.Hex("good", "Timing: ") .. ("%s%dg in %s"):format(gained >= 0 and "+" or "", gained, Clock(time() - o.t0)))
            elseif o then
                local other
                for _, om in ipairs(GD.modules) do if om.key == o.key then other = om.name end end
                run:SetText(T.Hex("text2", ("Timing %s now. Starting here stops that one."):format(other or "another farm")))
            else
                local _, hours, sessions = GD.OwnRate(m.key)
                run:SetText(T.Hex("text2", sessions > 0 and ("%d session%s logged, %s in all."):format(sessions, sessions == 1 and "" or "s", Clock(hours * 3600))
                    or "No session of your own logged yet."))
            end
        end)
        cy = cy - 38
    end

    -- footer: source and "set as my farm"
    local mine = MyFarm() == m
    local _, hs = Para(card, 18, cy, inner - 170, T.Hex("text3", "Numbers: " .. m.by), "small")
    if m.gph and m.kind ~= "locked" then
        local b = T.Button(card, mine and "This is my farm" or "Set as my farm", mine and "warm" or "clay", 150, function()
            ns.cdb.goldFarm = m.key
            ns.Guide:Rebuild()
        end, 26)
        b:SetPoint("TOPRIGHT", -18, cy + 4)
        if mine then b:Disable() end
        T.Tip(b, "Your farm", "The goal card counts hours to your goal at this farm's rate: your own once you have timed an hour, else the figure shown.")
    end
    cy = cy - math.max(hs, 24) - 14
    card:SetHeight(-cy)
    return -cy
end

local function SourcesLine(parent, y, width)
    local _, h = Para(parent, 4, y, width - 8,
        T.Hex("text2", "Every rate says what it is: measured by its source, reported by a guide, or an estimate. " ..
            "None was timed on this character until you press Start this farm; after an hour, your own rate replaces it.\n") ..
        T.Hex("text3", "Sources: " .. table.concat(ns.GoldData.sources, "  ·  ") .. ". Your realm's AH moves every number."), "small")
    return h
end

function P.gold(frame, width)
    if not ns.GoldData then return 40 end
    local y = -GoalCard(frame, width) - GAP
    y = y - SessionCard(frame, y, width) - GAP
    -- gold per day, a small graph kept by PagesHistory.lua (0 when it is not there)
    if ns.HistoryBits and ns.HistoryBits.GoldChart then y = y - ns.HistoryBits.GoldChart(frame, width, y, GAP) end
    local head = T.Text(frame, "card")
    head:SetPoint("TOPLEFT", 2, y)
    head:SetTextColor(C.cream[1], C.cream[2], C.cream[3])
    head:SetText("Ways to make gold " .. T.Hex("clay", "·") .. T.Hex("text2", "  click one to go to its plan"))
    y = y - 26
    y = y - ModuleTiles(frame, y, width) - GAP
    P.planY = -y
    y = y - ModuleCard(frame, y, width) - GAP
    y = y - SourcesLine(frame, y, width) - 4
    return -y
end

-- the session counter starts at login
local goldModule = {
    events = {
        PLAYER_ENTERING_WORLD = function(_, initial)
            if not session.start then session.start, session.at = Money(), GetTime() end
            -- a farm left timing over a logout ended when you were last seen
            local GD = ns.GoldData
            if initial == true and GD and GD.FarmCloseStale then pcall(GD.FarmCloseStale) end
        end,
        PLAYER_LOGOUT = function()
            local GD = ns.GoldData
            if GD and GD.FarmTouch then pcall(GD.FarmTouch) end
        end,
        PLAYER_MONEY = function()
            local GD = ns.GoldData
            if GD and GD.FarmTouch then pcall(GD.FarmTouch) end
            local G = ns.Guide
            if G and G:IsShown() and G.tab == "gold" and G.rows["page:gold.goal"] then
                G.rows["page:gold.goal"].fn()
                if G.rows["page:gold.session"] then G.rows["page:gold.session"].fn() end
                if G.rows["page:gold.farm"] then G.rows["page:gold.farm"].fn() end
            end
        end,
    },
}
ns:RegisterModule("Gold", goldModule)

-------------------------------------------------------------------------------
-- Rail lines
-------------------------------------------------------------------------------
function P.Summary(key)
    if key == "overview" then
        local s = P.Stats()
        if s.spellPower then
            -- hit from gear against the goal for the preset you play: the
            -- same pair the stats column leads with (ns.Caps, StatDash.lua)
            local hit = s.meleeHit and (("%.1f"):format(s.meleeHit):gsub("%.0$", "")) or "?"
            return ("%d SP  ·  %s of %d%% hit"):format(s.spellPower, hit, ns.Caps().gearHit)
        end
    elseif key == "gear" then
        local good, total = P.GearScore()
        return ("%d of %d near BiS"):format(good, total)
    elseif key == "trinkets" then
        if not ns.Trinkets then return nil end
        local n = #ns.Trinkets.BagTrinkets()
        return (ns:GetOption("trinkets.enabled") and "bar on" or "bar off") .. ("  ·  %d in bags"):format(n)
    elseif key == "consumables" then
        local CS = ns.Consumables
        if CS and CS.Summary then
            local ok, have, want = pcall(CS.Summary, CS)
            if ok and want then return ("%d of %d buffs active"):format(have, want) end
        end
    elseif key == "gold" then
        return ("%dg of %dg"):format(Money(), GoalGold())
    elseif key == "looks" then
        return "try on new looks"
    elseif key == "history" then
        local H = ns.History
        if H and H.Summary then
            local ok, text = pcall(H.Summary)
            if ok and type(text) == "string" then return text end
        end
        return "your record so far"
    end
    return nil
end
