-------------------------------------------------------------------------------
-- Shockblessed -- Pages.lua
--
-- The pages of the main window that are drawn as plain frames in the Theme
-- (Guide.lua hosts each one inside its scroll area):
--   overview   the dashboard: your numbers against the caps, gear progress
--              and what to chase next, ready check, module switches, the
--              next up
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
    f:SetSize(width, 34)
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
    local m = T.Text(f, "meta")
    m:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -3)
    m:SetPoint("RIGHT", 0, 0)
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

local function OverviewStats(parent, x, y, w)
    local card = T.Card(parent, "Your numbers", "live")
    card:SetPoint("TOPLEFT", x, y)
    card:SetSize(w, 270)
    local cy = card.top
    local sp = { StatRow(card, cy, w, "Spell power (Holy)") }
    local sh = { StatRow(card, cy - 38, w, "Spell hit (gear + Divine Precision)") }
    local mh = { StatRow(card, cy - 76, w, "Melee hit (Judgement, Holy Strike)") }
    local cr = { StatRow(card, cy - 114, w, "Spell crit") }
    local it = { StatRow(card, cy - 152, w, "Intellect  /  mana") }
    local note = Para(card, 14, cy - 192, w - 28,
        "Gold marks are the raid-boss caps (17% spell, 8% melee). Spell power is the stat you want most after the hit caps.", "small")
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

local function OverviewGear(parent, x, y, w)
    local card = T.Card(parent, "Gear progress")
    card:SetPoint("TOPLEFT", x, y)
    card:SetSize(w, 270)
    local good, total = P.GearScore()
    card.meta:SetText(("%d of %d slots at BiS or near it"):format(good, total))
    local bar = T.Bar(card, 6)
    bar:SetPoint("TOPLEFT", 14, card.top)
    bar:SetWidth(w - 28)
    bar:Set(good, total, nil, C.gold)
    local sub = T.Text(card, "meta")
    sub:SetPoint("TOPLEFT", 14, card.top - 14)
    sub:SetText("Chase next (weakest slots first):")
    local steps = P.OpenSteps()
    local cy = card.top - 34
    for i = 1, math.min(4, #steps) do
        local s = steps[i]
        local nx = s.next
        ItemLine(card, 14, cy, w - 28, { name = nx.name, id = nx.id, grade = nx.grade, where = nx.src, check = nx.check },
            s.def.label .. ": " .. (nx.src or ""), (nx.id and Count(nx.id) > 0) and "bags" or nil)
        cy = cy - 40
    end
    if #steps == 0 then
        Para(card, 14, cy, w - 28, T.Hex("good", "Every slot is at its best piece before raids, or near it."))
    end
    local open = T.Button(card, "Open the gear sheet", "secondary", nil, function() ns.Guide:SelectTab("gear") end, 22)
    open:SetPoint("BOTTOMRIGHT", -12, 10)
    return card
end

local function OverviewReady(parent, x, y, w)
    local card = T.Card(parent, "Ready to pull")
    card:SetPoint("TOPLEFT", x, y)
    card:SetSize(w, 200)
    local lines = {}
    for i = 1, 4 do
        local fs = T.Text(card, "body")
        fs:SetPoint("TOPLEFT", 14, card.top - (i - 1) * 24)
        fs:SetPoint("RIGHT", -14, 0)
        lines[i] = fs
    end
    Live("ov.ready", function()
        local CS = ns.Consumables
        if CS and CS.Summary then
            local ok, have, want = pcall(CS.Summary, CS)
            if ok and want then
                lines[1]:SetText(("Consumables: %s of %d groups carried"):format(
                    T.Hex(have >= want and "good" or "warn", have), want))
            end
        end
        local names = {}
        for _, slot in ipairs({ 13, 14 }) do
            local e = ns.Trinkets and ns.Trinkets.Equipped(slot)
            names[#names + 1] = e and ((e.grade and T.Hex(e.grade, e.grade .. " ") or "") .. (e.name or "?")) or T.Hex("bad", "empty")
        end
        lines[2]:SetText("Trinkets: " .. table.concat(names, ",  "))
        local relic = GetInventoryItemID("player", 18)
        local rg = P.GradeOf(relic)
        local rname = relic and ((C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(relic)) or "libram") or nil
        lines[3]:SetText("Libram: " .. (rname and ((rg and T.Hex(rg, rg .. " ") or "") .. rname) or T.Hex("bad", "none")))
        local mh = GetInventoryItemID("player", 16)
        local mg = P.GradeOf(mh)
        local mname = mh and ((C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(mh)) or "weapon") or nil
        lines[4]:SetText("Weapon: " .. (mname and ((mg and T.Hex(mg, mg .. " ") or "") .. mname) or T.Hex("bad", "none")))
    end)
    local b = T.Button(card, "Readiness check", "secondary", nil, function()
        if ns.Consumables and ns.Consumables.Panel then ns.Consumables.Panel:Show() end
    end, 22)
    b:SetPoint("BOTTOMLEFT", 12, 10)
    local r = T.Button(card, "Consumables", "secondary", nil, function() ns.Guide:SelectTab("consumables") end, 22)
    r:SetPoint("LEFT", b, "RIGHT", 6, 0)
    return card
end

local MODULES = {
    { "plates.enabled",    "Nameplate overlays" },
    { "plates.execute",    "Hammer of Wrath at 20%" },
    { "plates.stunBox",    "Stun box (Judgement of Command)" },
    { "procs.enabled",     "Proc icons" },
    { "dashboard.enabled", "Ready square (spells you can press)" },
    { "trinkets.enabled",  "Trinket bar" },
    { "consumables.ring",  "Consumables ring" },
}

local function OverviewModules(parent, x, y, w)
    local card = T.Card(parent, "Modules", "click to switch")
    card:SetPoint("TOPLEFT", x, y)
    card:SetSize(w, 200)
    local half = (w - 28) / 2
    for i, m in ipairs(MODULES) do
        local c = T.Check(card, m[2], function() return ns:GetOption(m[1]) end,
            function(v) ns:SetOption(m[1], v) end)
        local col = (i - 1) % 2
        local row = math.floor((i - 1) / 2)
        c:SetWidth(half - 8)
        c.label:SetWidth(half - 36)
        c:SetPoint("TOPLEFT", 14 + col * half, card.top - row * 26)
    end
    local diag = ns.db and ns.db.diag and ns.db.diag["plates.how"]
    local d = T.Text(card, "small")
    d:SetPoint("BOTTOMLEFT", 14, 12)
    d:SetPoint("RIGHT", -14, 0)
    d:SetText(diag and ("Last Hammer of Wrath check: " .. tostring(diag.text) .. ", " .. tostring(diag.at))
        or "Hammer of Wrath: no plate checked yet this install.")
    return card
end

-- What to do next, from the three places that know: Activities, the gear
-- sheet and the consumable preset.
local function OverviewNext(parent, x, y, w)
    local card = T.Card(parent, "Next best thing to do", "most valuable first")
    card:SetPoint("TOPLEFT", x, y)
    local cy = card.top
    local function Row(icon, title, text, button, fn)
        local f = CreateFrame("Frame", nil, card)
        f:SetPoint("TOPLEFT", 14, cy)
        f:SetSize(w - 28, 40)
        local ic = T.Icon(f, 34, icon)
        ic:SetPoint("LEFT", 0, 0)
        local b
        if button then
            b = T.Button(f, button, "secondary", nil, fn, 24)
            b:SetPoint("RIGHT", 0, 0)
        end
        local t = T.Text(f, "body")
        t:SetPoint("TOPLEFT", ic, "TOPRIGHT", 10, -2)
        t:SetText(T.Hex("gold", title))
        local m = T.Text(f, "meta")
        m:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -4)
        m:SetPoint("RIGHT", b and (-(b:GetWidth() + 10)) or 0, 0)
        if m.SetWordWrap then m:SetWordWrap(false) end
        m:SetText(text)
        cy = cy - 46
    end
    local function Go(tab) return function() ns.Guide:SelectTab(tab) end end

    local PL, X = ns.Planner, ns.RXPLite
    local function Span(sec)
        if sec >= 86400 then return ("%dd %dh"):format(math.floor(sec / 86400), math.floor(sec % 86400 / 3600)) end
        if sec >= 3600 then return ("%dh %dm"):format(math.floor(sec / 3600), math.floor(sec % 3600 / 60)) end
        return ("%dm"):format(math.max(1, math.floor(sec / 60)))
    end
    -- 1. profession cooldowns that are ready: free gold, takes a minute
    if PL and PL.Cooldowns then
        for _, cd in ipairs(PL.Cooldowns()) do
            if cd.ready then
                local pay = PL.ProfitText and PL.ProfitText(cd)
                local head = cd.name:gsub(" %- .*", "")
                Row("INV_Misc_PocketWatch_01", "Craft now: " .. head,
                    (pay and (T.Hex("gold", "At the last auction scan: " .. pay .. ".") .. "  ") or "") ..
                    (cd.known and T.Hex("good", "Ready.") .. " Do it first: the next one counts from the cast."
                        or "No cast seen yet on this character. Use it once and I time the next one."), "Gold", Go("gold"))
            end
        end
    end
    -- 2. the dungeon worth the most per run: drop chances of wanted pieces, quests in the log
    if PL and PL.DungeonPicks then
        local ok, picks = pcall(PL.DungeonPicks)
        local best = ok and picks[1]
        if best then
            local parts = {}
            for i, it in ipairs(best.list or {}) do
                if i <= 3 then
                    parts[#parts + 1] = it.pct and ("%s %s"):format(it.name, T.Hex("gold", ("%g%%"):format(it.pct))) or it.name
                end
            end
            local text = table.concat(parts, ", ") .. ((#(best.list or {}) > 3) and " and more" or "")
            if best.quests then text = T.Hex("good", ("%d quest%s in your log"):format(best.quests, best.quests == 1 and "" or "s")) .. "  ·  " .. text end
            local n, left = 0, nil
            if PL.EntriesHour then n, left = PL.EntriesHour() end
            if n >= (PL.ENTRY_CAP or 5) and left then
                text = T.Hex("bad", ("Hourly dungeon cap reached, next entry in %s."):format(Span(left))) .. "  " .. text
            end
            local FG = ns.FG
            local title = "Best run now: " .. best.name
            if best.ranToday then title = title .. T.Hex("text3", ("  (run %d today)"):format(best.ranToday)) end
            if FG and FG.CanOpen and FG.CanOpen() and FG.DungeonKey(best.name) then
                Row("INV_Misc_Key_14", title, text, "Quests and loot", function() FG.OpenDungeon(best.name) end)
            else
                Row("INV_Misc_Key_14", title, text, "Activities", Go("planner"))
            end
        end
    end

    -- the active activity and its current step
    local goal, key
    if PL and X then
        local ok, g, k2 = pcall(PL.Active)
        if ok then goal, key = g, k2 end
    end
    if goal and key then
        local ok, steps, cur, done, total = pcall(X.Evaluate, key)
        local line = "pick up where you left off"
        if ok and steps and cur and steps[cur] then
            for _, e in ipairs(steps[cur].elements or {}) do
                local t = X.ElementText(e)
                if t and not e.done then line = (X.Clean and X.Clean(t)) or t break end
            end
            line = ("Step %d of %d: %s"):format((done or 0) + 1, total or #steps, line)
        elseif ok and steps and total and done and done >= total then
            line = T.Hex("good", "Finished. Pick the next one.")
        end
        Row("INV_Misc_Map_01", goal.title or "Your activity", line, "Activities", Go("planner"))
    else
        Row("INV_Misc_Map_01", "No activity picked", "Choose a guide, a gear piece or a gold goal to get steps here.", "Activities", Go("planner"))
    end

    -- the best gear upgrade for the preset in force
    local steps = P.OpenSteps()
    local s = steps[1]
    local GP = ns.GearPresets
    local preset = GP and GP.info[GP.Current()].label or "Raid"
    if s and s.next then
        Row(Icon(s.next.id), ("Gear (%s): %s"):format(preset, s.next.name),
            ("%s  ·  %s"):format(s.def.label, s.next.src or "source unknown"), "Gear", Go("gear"))
    else
        Row("INV_Chest_Plate03", ("Gear (%s)"):format(preset), T.Hex("good", "Every slot is at best in slot or near it."), "Gear", Go("gear"))
    end

    -- consumables for the active preset
    local CS = ns.Consumables
    if CS and CS.Missing then
        local ok, miss = pcall(CS.Missing, CS)
        local names = {}
        for i, slot in ipairs(ok and miss or {}) do if i <= 4 then names[#names + 1] = slot.label end end
        local pk = CS.PresetKey and CS:PresetKey()
        local label = "Consumables"
        for _, pr in ipairs(CS.PRESETS or {}) do if pr.key == pk then label = "Consumables: " .. pr.label end end
        Row("INV_Potion_76", label, #names > 0 and ("Not active or not carried: " .. table.concat(names, ", ") .. ((#miss > 4) and " and more" or ""))
            or T.Hex("good", "Everything in the preset is active."), "Consumables", Go("consumables"))
    end
    card:SetSize(w, -cy + 8)
    return card, -cy + 8
end

local Money, GoalGold      -- defined with the Gold page below

-- Three big meters across the top: how far the character is on gear, on
-- being ready to pull, and on the gold goal. Each opens its section.
local function OverviewHero(parent, width)
    local H = 92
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
        t:SetText(title:upper())
        local n = T.Text(f, "title")
        n:SetPoint("TOPLEFT", 14, -26)
        n:SetText(big)
        n:SetTextColor(color[1], color[2], color[3])
        local m = T.Text(f, "meta")
        m:SetPoint("BOTTOMLEFT", n, "BOTTOMRIGHT", 10, 3)
        m:SetPoint("RIGHT", -12, 0)
        if m.SetWordWrap then m:SetWordWrap(false) end
        m:SetText(small)
        local bar = T.Bar(f, 10)
        bar:SetPoint("BOTTOMLEFT", 14, 14)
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
    Tile(1, "Gear · " .. preset, ("%d / %d"):format(good, total), "slots at best in slot or near it", gf,
        gf >= 0.8 and C.good or (gf >= 0.5 and C.gold or C.warn), "gear", "Counts the slots that hold the best or a near-best piece for the gear preset you picked on the Gear sheet. Click to open it.")
    -- ready to pull
    local CS = ns.Consumables
    local have, want = 0, 0
    if CS and CS.Summary then
        local ok, a, b = pcall(CS.Summary, CS)
        if ok then have, want = a or 0, b or 0 end
    end
    local rf = want > 0 and have / want or 0
    Tile(2, "Ready to pull", ("%d / %d"):format(have, want), "buffs of your consumable preset active", rf,
        rf >= 0.99 and C.good or (rf >= 0.5 and C.gold or C.warn), "consumables", "How many groups of the active consumable preset are running on you right now. Click to open Consumables.")
    -- gold
    local goal, money = GoalGold(), Money()
    local of = goal > 0 and money / goal or 0
    local rate = P.GoldRate()
    local left = math.max(0, goal - money)
    Tile(3, "Gold · " .. tostring((ns.GoldData and ns.GoldData.goal and ns.GoldData.goal.name) or "goal"), ("%dg"):format(money),
        left <= 0 and "you can buy it" or (("of %dg"):format(goal) .. (rate and rate > 0 and ("  ·  about %.0f h at this pace"):format(left / rate) or "")), of,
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
            if t.SetWordWrap then t:SetWordWrap(false) end
            t:SetText(l)
            ly = ly - 17
        end
        return -ly
    end
    local a, b, c = {}, {}, {}
    if PL and PL.Cooldowns then
        for _, cd in ipairs(PL.Cooldowns()) do
            local name = cd.name:gsub(" %- .*", "")
            a[#a + 1] = name .. "  " .. (not cd.known and T.Hex("text3", "not timed yet") or (cd.ready and T.Hex("good", "ready") or T.Hex("warn", Span(cd.left))))
            local pay = PL.ProfitText and PL.ProfitText(cd)
            if pay then a[#a + 1] = T.Hex("text2", "   pays ") .. T.Hex("gold", pay) end
        end
    end
    local saved = (PL and PL.Saved and PL.Saved()) or {}
    local today = (PL and PL.RunsToday and PL.RunsToday()) or {}
    local names = {}
    for name in pairs(today) do names[#names + 1] = name end
    table.sort(names)
    if PL and PL.EntriesHour then
        local n, left = PL.EntriesHour()
        local cap = PL.ENTRY_CAP or 5
        if n > 0 then
            b[#b + 1] = T.Hex(n >= cap and "bad" or "text2", ("Entries this hour  %d / %d"):format(n, cap)) ..
                ((n >= cap - 1 and left) and T.Hex("warn", "  one frees in " .. Span(left)) or "")
        end
    end
    for _, name in ipairs(names) do b[#b + 1] = T.Hex("good", "run ") .. name .. (today[name] > 1 and T.Hex("text2", "  x" .. today[name]) or "") end
    for _, sv in ipairs(saved) do
        local line = sv.name .. ((sv.total and sv.total > 0) and T.Hex("text2", ("  %d/%d"):format(sv.done or 0, sv.total)) or "") ..
            (sv.resetIn and T.Hex("warn", "  resets in " .. Span(sv.resetIn)) or "")
        if sv.raid then c[#c + 1] = line else b[#b + 1] = T.Hex("warn", "saved ") .. line end
    end
    if #c == 0 then c[1] = T.Hex("good", "No raid lockout: every raid is open this week") end
    local h1 = Column(1, "Profession cooldowns", a)
    local h2 = Column(2, "Dungeons today", b)
    local h3 = Column(3, "Raids this week", c)
    local h = math.max(h1, h2, h3) + 8
    card:SetSize(w, h)
    return h
end

function P.overview(frame, width)
    local half = math.floor((width - GAP) / 2)
    local hh = OverviewHero(frame, width)
    local _, h = OverviewNext(frame, 0, -(hh + GAP), width)
    local lh = OverviewLockouts(frame, 0, -(hh + GAP + h + GAP), width)
    h = h + GAP + lh
    local y = -(hh + GAP + h + GAP)
    OverviewStats(frame, 0, y, half)
    OverviewGear(frame, half + GAP, y, half)
    OverviewReady(frame, 0, y - 282, half)
    OverviewModules(frame, half + GAP, y - 282, half)
    return -y + 494
end

-------------------------------------------------------------------------------
-- Reals (the Undermine currency)
-------------------------------------------------------------------------------
local function Reals()
    local cur = ns.GuideData and ns.GuideData.currency
    if not (cur and C_CurrencyInfo and C_CurrencyInfo.GetCurrencyInfo) then return nil end
    local ok, info = pcall(C_CurrencyInfo.GetCurrencyInfo, cur.id)
    return ok and info and ns.Plain(info.quantity) or nil
end
P.Reals = Reals

-------------------------------------------------------------------------------
-- Trinkets
-------------------------------------------------------------------------------
local function TrinketSettings(parent, x, y, w)
    local card = T.Card(parent, "Trinket bar", "on screen, near your action bars")
    card:SetPoint("TOPLEFT", x, y)
    local function opt(path) return function() return ns:GetOption(path) end, function(v) ns:SetOption(path, v) end end
    local g1, s1 = opt("trinkets.enabled")
    local g2, s2 = opt("trinkets.locked")
    local g3, s3 = opt("trinkets.ghosts")
    local g4, s4 = opt("trinkets.flyout")
    local g5, s5 = opt("trinkets.size")
    local g6, s6 = opt("trinkets.scale")
    local list = {
        T.Check(card, "Show the trinket bar", g1, s1),
        T.Check(card, "Lock its position (untick to drag)", g2, s2),
        T.Check(card, "Show top trinkets you do not own, greyed", g3, s3),
        T.Choice(card, "Open the list on", { { value = "hover", text = "Hover" }, { value = "click", text = "Right-click" } }, g4, s4),
        T.Stepper(card, "Button size", g5, s5, 28, 56, 2),
        T.Stepper(card, "Scale", g6, s6, 0.6, 1.6, 0.1, function(v) return ("%.1f"):format(v) end),
    }
    local cy = T.Stack(card, list, 14, card.top, 6)
    local reset = T.Button(card, "Move it back", "secondary", nil, function() ns.commands.trinkets.run("reset") end, 22)
    reset:SetPoint("TOPLEFT", 14, cy - 4)
    card:SetSize(w, -cy + 40)
    return -cy + 40
end

local function TrinketList(parent, x, y, w)
    local TR = ns.Trinkets
    local card = T.Card(parent, "Your trinkets, best first")
    card:SetPoint("TOPLEFT", x, y)
    local cy = card.top
    local function line(item, meta, state)
        ItemLine(card, 14, cy, w - 28, { name = item.name or "?", id = item.id, grade = item.grade or (item.info and item.info.grade),
            where = (item.info and item.info.src) or item.src }, meta, state)
        cy = cy - 40
    end
    for _, slot in ipairs({ 13, 14 }) do
        local e = TR.Equipped(slot)
        if e then line(e, (slot == 13 and "Top slot" or "Bottom slot") .. (e.info and e.info.note and ("  ·  " .. e.info.note) or ""), "worn") end
    end
    for _, t in ipairs(TR.BagTrinkets()) do line(t, "In your bags" .. (t.info and t.info.note and ("  ·  " .. t.info.note) or ""), "bags") end
    -- everything listed that you do not own: the strong ones, then the situational ones
    local have = {}
    for _, slot in ipairs({ 13, 14 }) do local e = TR.Equipped(slot) if e and e.id then have[e.id] = true end end
    for _, t in ipairs(TR.BagTrinkets()) do if t.id then have[t.id] = true end end
    local strong, situational, raid, seen = {}, {}, {}, {}
    local G = ns.GearData or {}
    for _, g in ipairs(G.gear or {}) do
        if g.slot == "Trinkets" then
            for _, o in ipairs(g.options or {}) do
                if o.id and not have[o.id] and o.grade ~= "X" and not seen[o.id] then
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
    local function Group(title, list)
        if #list == 0 then return end
        local h = T.Text(card, "small")
        h:SetPoint("TOPLEFT", 14, cy - 4)
        h:SetText(("%s (%d)"):format(title, #list))
        cy = cy - 20
        for _, o in ipairs(list) do
            line(o, (o.note and (o.note .. "  ·  ") or "") .. T.Hex("text3", o.src or "") .. (o.req and T.Hex("warn", "  ·  " .. o.req) or ""), nil)
        end
    end
    Group("STILL TO GET", strong)
    Group("SITUATIONAL: MANA, ZONES, FILLERS", situational)
    Group("FROM RAIDS", raid)
    card:SetSize(w, -cy + 6)
    return -cy + 6
end

function P.trinkets(frame, width)
    if not ns.Trinkets then return 40 end
    local left = math.floor(width * 0.42)
    local h1 = TrinketSettings(frame, 0, 0, left)
    local h2 = TrinketList(frame, left + GAP, 0, width - left - GAP)
    return math.max(h1, h2) + 8
end

-------------------------------------------------------------------------------
-- Consumables: two presets, one line per stacking group
-------------------------------------------------------------------------------
function P.consumables(frame, width)
    local CS, CD = ns.Consumables, ns.ConsumableData
    if not (CS and CD and CS.PRESETS) then return 40 end
    pcall(CS.Refresh, CS)
    local active = CS:PresetKey()
    local view = P.consView or active or "raid"
    P.consView = view
    local function Rebuild() if ns.Guide then ns.Guide:Rebuild() end end

    local head = T.Card(frame, "Consumables", "one item per group, so everything in a preset stacks")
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
    hint:SetPoint("RIGHT", -14, 0)
    local costLine = ""
    local FG = ns.FG
    if FG and FG.Value then
        local total, priced, missing = 0, 0, 0
        for _, slot in ipairs(CD.slots) do
            local item = CS:PresetItem(view, slot.key)
            local e = item and item ~= "none" and CS:Entry(item)
            if e and e.id then
                local p = FG.Value(e.id)
                if p then total = total + p priced = priced + 1 else missing = missing + 1 end
            end
        end
        if priced > 0 then
            local age = FG.PriceAge and FG.PriceAge()
            costLine = "   " .. T.Hex("gold", ("One of each costs about %s at the auction house"):format(FG.Gold(total))) ..
                T.Hex("text3", (missing > 0 and (" (%d not priced)"):format(missing) or "") ..
                    (age and (", prices %s old"):format(FG.AgeText(age)) or "") .. ".")
        end
    end
    hint:SetText("Click a line to change it, right-click to go back." .. costLine)
    head:SetHeight(-(head.top - 34) + 24)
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
            f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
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
            t:SetPoint("RIGHT", -8, 0)
            if t.SetWordWrap then t:SetWordWrap(false) end
            t:SetText(none and T.Hex("text3", "Nothing") or (CS:Name(item) .. (count > 0 and T.Hex("good", "  x" .. count) or T.Hex("warn", "  none in bags"))))
            local m = T.Text(f, "meta")
            m:SetPoint("TOPLEFT", t, "BOTTOMLEFT", 0, -4)
            m:SetPoint("RIGHT", -8, 0)
            if m.SetWordWrap then m:SetWordWrap(false) end
            local entry = (not none) and CS:Entry(item) or nil
            m:SetText(T.Hex("gold", slot.label) .. ((st and st.active) and T.Hex("good", "  active") or "") ..
                (entry and entry.note and T.Hex("text2", "  ·  " .. entry.note) or ""))
            f:SetScript("OnClick", function(_, button)
                CS:CyclePresetItem(view, slot.key, button == "RightButton")
                Rebuild()
            end)
            f:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetText(slot.label, 1, 0.82, 0)
                GameTooltip:AddLine(slot.rule or "", 0.9, 0.9, 0.9, true)
                GameTooltip:AddLine(" ")
                for _, k in ipairs(slot.items) do
                    local e = CS:Entry(k)
                    local c = CS:Count(k)
                    GameTooltip:AddDoubleLine((k == item and "> " or "   ") .. CS:Name(k), c > 0 and ("x" .. c) or (e and e.source or ""), 1, 1, 1, 0.6, 0.6, 0.6)
                end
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
            if r.choice then c = T.Choice(card, r.text, r.options, get, set, r.tip)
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
        tip = "Unlocks everything Shockblessed puts on screen and closes this window. Drag what you like, then click Done." }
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
                { button = "Reload the interface", run = function() ReloadUI() end,
                    tip = "The live stats column also takes a new button colour after a reload." },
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
        for _, d in ipairs({ { "vengeance", "Vengeance" }, { "soulforge", "Soulforge, 4 pieces" }, { "emblem", "Draconic Infused Emblem" } }) do
            icons[#icons + 1] = HideRow("procs.hide", d[1], d[2], true)
        end
        icons[#icons + 1] = { step = "procs.size", text = "Icon size", min = 32, max = 96, by = 4 }
        icons[#icons + 1] = MoveButton()
        return {
            { "Ready square", {
                { path = "dashboard.enabled", text = "Show the spells you can press" },
                { step = "dashboard.scale", text = "Size", min = 0.6, max = 1.6, by = 0.1, fmt = Percent },
                { step = "dashboard.perRow", text = "Spells in a row", min = 2, max = 7, by = 1 },
                MoveButton(),
            } },
            { "Spells in the square", spells },
            { "Proc icons", icons },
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
                { note = "Puts the proc icons, ready square, trinket bar, ring button and hover button back where they started." },
                { button = "Move everything back", confirm = true, run = function()
                    ns:AfterCombat("settings-places-back", function()
                        for _, cmd in ipairs({ "icon", "dash", "trinkets", "ring" }) do ns.commands[cmd].run("reset") end
                        if not CharDB("hover").hidden then ns.Hover.Reset() end
                    end)
                end },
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
        local getMode, setMode = Row("mode", "swap")
        return {
            { "Hover casting", {
                { text = "Cast on whatever is under the mouse", get = function() return ns.Hover.IsOn() end, set = function(v) ns.Hover.Set(v) end,
                    tip = "Spells on your bars go to the unit under the cursor: bodies, party and raid frames, nameplates." },
                { text = "Hover button on screen", def = true, get = function() return not CharDB("hover").hidden end, set = function(v) ns.Hover.Show(v) end },
                { button = "Bring the button to the middle", run = function() ns.Hover.Reset() end },
            } },
            { "Pointer", {
                { text = "Glowing ring and pointer pictures", def = true, get = function() return not Cursor().off end,
                    set = function(v) Cursor().off = (not v) and true or nil; ns.CursorRing.Apply() end },
                { step = true, text = "Ring size", min = 20, max = 160, by = 4, get = getSize, set = setSize, def = 36 },
                { choice = true, text = "Pictures", get = getMode, set = setMode, def = "swap", options = {
                    { value = "swap", text = "Everywhere" }, { value = "own", text = "My windows" }, { value = "ring", text = "Off" } } },
                { step = true, text = "Picture size", min = 20, max = 96, by = 4, get = getPtr, set = setPtr, def = 36 },
            } },
        }
    end },
    { key = "messages", text = "Messages", cards = function()
        local function Flag(key, field)
            return function() return CharDB(key)[field] ~= false end, function(v) CharDB(key)[field] = v end
        end
        local getFight, setFight = Flag("fights", "chat")
        local getStep, setStep = Flag("planner", "chat")
        local getPin, setPin = Flag("planner", "autoPin")
        return {
            { "Chat", {
                { text = "Fight report after each fight", get = getFight, set = setFight, def = true,
                    tip = "Length, mana used and, where the game tells, your damage." },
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

    -- each card goes under the shorter column
    local half = math.floor((width - GAP) / 2)
    local left, right = 26 + GAP, 26 + GAP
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
function P.help(frame, width)
    local card = T.Card(frame, "Help")
    card:SetPoint("TOPLEFT", 0, 0)
    local cy = card.top
    local blocks = {
        { "Sections", "Overview: your numbers, what to chase next and the switches. Activities: pick a goal and follow its steps. " ..
            "Settings (top right): colours, sizes, what shows in a fight. Gear: every slot in the game's own order, gold = best in slot, green = near it; click a slot for its options. Trinkets: the trinket bar. Consumables: what to carry and the ring. Transmog: try-on." },
        { "Nameplates", "Purple = demon, teal = undead. Gold box (off by default; for Seal of Command) = stunned, Judgement of Command hits double. Gold tick = 20% " ..
            "health; gold frame and hammer icon = Hammer of Wrath is castable on that unit." },
        { "Grades", T.Hex("S", "S") .. " consensus BiS,  " .. T.Hex("A", "A") .. " BiS in one source or within ~3 DPS,  " ..
            T.Hex("B", "B") .. " solid,  " .. T.Hex("C", "C") .. " filler,  " .. T.Hex("X", "X") .. " not for you (Horde or Engineering)." },
        { "Commands", "/sb  open this window   ·   /sb trinkets lock|unlock|reset   ·   /sb plates test   ·   " ..
            "/sb icon unlock   ·   /sb ring   ·   /sb ready   ·   /sb debug   ·   /sb help" },
        { "Trinket swaps", "The game does not allow trinket swaps in combat. A swap clicked in combat waits and happens " ..
            "as soon as combat ends; the button says \"queued\" until then." },
    }
    for _, b in ipairs(blocks) do
        local h = T.Text(card, "name")
        h:SetPoint("TOPLEFT", 14, cy)
        h:SetText(T.Hex("gold", b[1]))
        local _, ph = Para(card, 14, cy - 18, width - 28, b[2])
        cy = cy - 18 - ph - 12
    end
    card:SetSize(width, -cy + 6)
    return -cy + 10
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
    local GD = ns.GoldData
    return (ns.cdb and ns.cdb.goldGoal) or (GD and GD.goal.gold) or 600
end

-- the farm you picked ("Set as my farm"), else the best solo one
local function MyFarm()
    local GD = ns.GoldData
    local key = ns.cdb and ns.cdb.goldFarm
    for _, m in ipairs(GD.modules) do if m.key == key and m.gph and m.kind ~= "locked" then return m end end
    return GD.Best()
end

local function GoalCard(parent, x, y, w)
    local GD = ns.GoldData
    local card = T.Card(parent, "Saving for " .. GD.goal.name)
    card:SetPoint("TOPLEFT", x, y)
    card:SetSize(w, 230)
    local icon = T.Icon(card, 40, Icon(GD.goal.id))
    icon:SetPoint("TOPLEFT", 14, card.top)
    icon:SetEdge(T.GRADE.S, 1)
    icon:EnableMouse(true)
    icon:SetScript("OnEnter", function(self) ItemTip(self, GD.goal.id, { { GD.goal.note, 1, 0.82, 0 } }) end)
    icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local big = T.Text(card, "big")
    big:SetPoint("TOPLEFT", icon, "TOPRIGHT", 12, -2)
    local sub = T.Text(card, "meta")
    sub:SetPoint("TOPLEFT", big, "BOTTOMLEFT", 0, -4)
    sub:SetPoint("RIGHT", -14, 0)
    local bar = T.Bar(card, 10)
    bar:SetPoint("TOPLEFT", 14, card.top - 52)
    bar:SetWidth(w - 28)
    local eta = T.Text(card, "body", "OVERLAY", true)
    eta:SetPoint("TOPLEFT", 14, card.top - 72)
    eta:SetWidth(w - 28)
    local market = T.Text(card, "meta")
    market:SetPoint("BOTTOMLEFT", 14, 46)
    market:SetPoint("RIGHT", -14, 0)
    market:SetWordWrap(false)
    local step = T.Stepper(card, "Goal", GoalGold, function(v) ns.cdb.goldGoal = v; ns.Guide:Rebuild() end, 100, 3000, 50,
        function(v) return v .. "g" end)
    step:SetPoint("BOTTOMLEFT", 14, 12)
    Live("gold.goal", function()
        local have, goal = Money(), GoalGold()
        big:SetText(("%dg  /  %dg"):format(have, goal))
        sub:SetText(GD.goal.note)
        bar:Set(have, goal, nil, have >= goal and C.good or C.gold)
        local need = goal - have
        if need <= 0 then
            eta:SetText(T.Hex("good", "You have enough. Check the AH: buy it at 59."))
        else
            local best = MyFarm()
            local rate = P.GoldRate()
            local text = ("%dg to go: about %.1f hours at %s (~%dg/h)"):format(need, need / best.gph[2], best.name, best.gph[2])
            if rate and rate > 5 then text = text .. ("; %.1f hours at this session's pace (%dg/h)"):format(need / rate, rate) end
            eta:SetText(text .. ".")
        end
        local FG = ns.FG
        if FG and FG.IsLoaded and FG.IsLoaded() then
            local price, _, info = FG.Value(GD.goal.id)
            local age = FG.PriceAge()
            local bits = {}
            if price then bits[#bits + 1] = ("%s was listed at %s%s"):format(GD.goal.name, FG.Gold(price), (info and info.gone) and " (gone at the last scan)" or "") end
            if age then
                bits[#bits + 1] = T.Hex(age > 3 * 86400 and "warn" or "text2", ("auction prices are %s old"):format(FG.AgeText(age))) ..
                    (age > 3 * 86400 and ": scan at the auction house with Forever Guide" or "")
            else
                bits[#bits + 1] = T.Hex("text3", "no Forever Guide auction scan yet on this realm")
            end
            market:SetText(table.concat(bits, "  ·  "))
        end
    end)
    return 230
end

local function SessionCard(parent, x, y, w)
    local card = T.Card(parent, "This session")
    card:SetPoint("TOPLEFT", x, y)
    card:SetSize(w, 230)
    local lines = {}
    for i = 1, 3 do
        local fs = T.Text(card, i == 1 and "big" or "body")
        fs:SetPoint("TOPLEFT", 14, card.top - (i == 1 and 0 or (12 + i * 24)))
        fs:SetPoint("RIGHT", -14, 0)
        lines[i] = fs
    end
    Live("gold.session", function()
        local rate, gained, hours = P.GoldRate()
        lines[1]:SetText(rate and ("%dg / hour"):format(rate) or T.Hex("text3", "timing..."))
        lines[2]:SetText(("Gained %s in %s"):format(gained and (gained >= 0 and T.Hex("good", gained .. "g") or T.Hex("bad", gained .. "g")) or "0g",
            hours and (hours >= 1 and ("%.1f h"):format(hours) or ("%d min"):format(hours * 60)) or "0 min"))
        lines[3]:SetText(T.Hex("text2", "Counts from login or from Restart. Repairs and AH buys count against it."))
    end)
    local b = T.Button(card, "Restart the timer", "secondary", nil, function()
        session.start, session.at = Money(), GetTime()
        ns.Guide:Rebuild()
    end, 22)
    b:SetPoint("BOTTOMLEFT", 12, 12)
    return 230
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
    locked   = { "Needs Herbalism", "bad" },
}

local function RateText(m)
    if m.gph then return ("%d g/h"):format(m.gph[2]) end
    return m.every and ("every %dh"):format(m.every) or "craft"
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
    local cols = width >= 640 and 4 or 3
    local tileW = math.floor((width - (cols - 1) * 8) / cols)
    local tileH = 64
    local shown, mine = ViewModule(), MyFarm()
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
        local icon = T.Icon(t, 40, m.icon)
        icon:SetPoint("LEFT", 10, 0)
        icon:SetEdge(m.kind == "locked" and C.text3 or C.clay, 0.95)
        if m.kind == "locked" and icon.tex.SetDesaturated then icon.tex:SetDesaturated(true) end
        local name = T.Text(t, "name")
        name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 9, -1)
        name:SetPoint("RIGHT", -8, 0)
        name:SetTextColor(C.cream[1], C.cream[2], C.cream[3])
        name:SetText(m.name)
        local k = KIND[m.kind] or KIND.solo
        local sub = T.Text(t, "meta")
        sub:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -4)
        sub:SetPoint("RIGHT", -8, 0)
        sub:SetText(T.Hex(m.gph and "clayL" or "text2", RateText(m)) .. "  " .. T.Hex(k[2], k[1]) ..
            (m == mine and T.Hex("gold", "  · my farm") or ""))
        t:SetScript("OnClick", function()
            viewKey = m.key
            ns.Guide:Rebuild()
        end)
        T.Tip(t, m.name, m.pitch .. "\n\nClick to open this plan.")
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

    local icon = T.Icon(card, 52, m.icon)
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

    -- rate on the right
    local rate = T.Text(card, "big")
    rate:SetPoint("TOPRIGHT", -18, -16)
    rate:SetJustifyH("RIGHT")
    rate:SetTextColor(C.clayL[1], C.clayL[2], C.clayL[3])
    rate:SetText(m.gph and ("%d g/h"):format(m.gph[2]) or (m.perUse or ""))
    local range = T.Text(card, "small")
    range:SetPoint("TOPRIGHT", rate, "BOTTOMRIGHT", 0, -3)
    range:SetJustifyH("RIGHT")
    range:SetText(m.gph and ("%d-%d g/h"):format(m.gph[1], m.gph[3]) or (m.every and ("every %d hours"):format(m.every) or ""))

    local inner = width - 36
    local cy = -82
    local _, hp = Para(card, 18, cy, inner, m.pitch, "body")
    cy = cy - hp - 12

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
        local rowH = 52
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
            nm:SetPoint("TOPLEFT", ic, "TOPRIGHT", 8, -1)
            nm:SetPoint("RIGHT", -6, 0)
            nm:SetTextColor(C.cream[1], C.cream[2], C.cream[3])
            local have = it.id and Count(it.id) or 0
            nm:SetText(it.name .. (have > 0 and T.Hex("good", ("  x%d"):format(have)) or ""))
            local tag = T.Text(cell, "small")
            tag:SetPoint("TOPLEFT", nm, "BOTTOMLEFT", 0, -3)
            tag:SetPoint("RIGHT", -6, 0)
            tag:SetText(T.Hex(a.color, a.label) .. T.Hex("text2", "  " .. (it.note or "")))
            tag:SetWordWrap(true)
            tag:SetHeight(24)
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
        T.Tip(b, "Your farm", "The goal card counts hours to your goal at this farm's typical rate.")
    end
    cy = cy - math.max(hs, 24) - 14
    card:SetHeight(-cy)
    return -cy
end

local function SourcesLine(parent, y, width)
    local _, h = Para(parent, 4, y, width - 8,
        T.Hex("text3", "Sources: " .. table.concat(ns.GoldData.sources, "  ·  ") .. ". Your realm's AH moves every number."), "small")
    return h
end

function P.gold(frame, width)
    if not ns.GoldData then return 40 end
    local half = math.floor((width - GAP) / 2)
    GoalCard(frame, 0, 0, half)
    SessionCard(frame, half + GAP, 0, half)
    local y = -230 - GAP
    local head = T.Text(frame, "card")
    head:SetPoint("TOPLEFT", 2, y)
    head:SetTextColor(C.cream[1], C.cream[2], C.cream[3])
    head:SetText("Ways to make gold " .. T.Hex("clay", "·") .. T.Hex("text2", "  pick one to see the plan"))
    y = y - 26
    y = y - ModuleTiles(frame, y, width) - GAP
    y = y - ModuleCard(frame, y, width) - GAP
    y = y - SourcesLine(frame, y, width) - 4
    return -y
end

-- the session counter starts at login
local goldModule = {
    events = {
        PLAYER_ENTERING_WORLD = function()
            if not session.start then session.start, session.at = Money(), GetTime() end
        end,
        PLAYER_MONEY = function()
            local G = ns.Guide
            if G and G:IsShown() and G.tab == "gold" and G.rows["page:gold.goal"] then
                G.rows["page:gold.goal"].fn()
                if G.rows["page:gold.session"] then G.rows["page:gold.session"].fn() end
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
            return ("%d SP  ·  %s hit"):format(s.spellPower, s.spellHit and ("%.0f%%"):format(s.spellHit) or "?")
        end
    elseif key == "gear" then
        local good, total = P.GearScore()
        local steps = P.OpenSteps()
        return ("%d/%d BiS or near  ·  %d to upgrade"):format(good, total, #steps)
    elseif key == "trinkets" then
        if not ns.Trinkets then return nil end
        local n = #ns.Trinkets.BagTrinkets()
        return (ns:GetOption("trinkets.enabled") and "bar on" or "bar off") .. ("  ·  %d in bags"):format(n)
    elseif key == "consumables" then
        local CS = ns.Consumables
        if CS and CS.Summary then
            local ok, have, want = pcall(CS.Summary, CS)
            local pk, label = CS.PresetKey and CS:PresetKey(), nil
            for _, pr in ipairs(CS.PRESETS or {}) do if pr.key == pk then label = pr.key == "raid" and "raid" or "dungeons" end end
            if ok and want then return (label and (label .. "  ·  ") or "") .. ("%d of %d active"):format(have, want) end
        end
    elseif key == "gold" then
        local goal = GoalGold()
        local rate = P.GoldRate()
        return ("%dg of %dg"):format(Money(), goal) .. (rate and ("  ·  %dg/h"):format(rate) or "")
    elseif key == "looks" then
        return "try-on, nothing equipped"
    end
    return nil
end
