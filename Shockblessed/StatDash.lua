-------------------------------------------------------------------------------
-- Shockblessed -- StatDash.lua
--
-- The live character column on the right of the main window: your numbers
-- against four tiers (normal / high gear / + raid buffs / + procs), shown on
-- every section except Settings and Help, repainted as stats change.
--
-- Reads: GetSpellBonusDamage(2), GetCombatRatingBonus(CR_HIT_MELEE) +
-- GetHitModifier(), GetSpellCritChance(2), GetCritChance(), UnitAttackPower,
-- UnitStat, UnitPowerMax, GetManaRegen, UnitArmor. Every read goes through
-- pcall and ns.Plain: when the client hides your stats in combat (secret
-- values) the column keeps the numbers from before the pull, in grey.
--
-- The tier numbers are estimates for a level-60 Shockadin in pre-raid to
-- MC/BWL gear (Forever's spell-power items, the GuideData consumables, the
-- usual world buffs). They are a yardstick, not a rule.
-------------------------------------------------------------------------------
local _, ns = ...

local D = {}
ns.StatDash = D

local T = ns.Theme
local C = T.C

D.WIDTH = 236
local ROW_H = 34      -- label, number and the bar with its threshold marks; no small print
local DIVINE_PRECISION = 8

D.TIER_NAMES = { "Normal", "High gear", "+ Buffs", "+ Procs" }
-- fixed colours of their own (Theme.lua): the button colour you pick in the
-- settings never changes what a tier looks like
local TIER_COLORS = T.TIERS
D.TIER_COLORS = TIER_COLORS

-- The one place the hit numbers come from. Forever has a single hit stat:
-- gear hit counts for swings and spells alike, and Divine Precision adds
-- its own 8% to Holy spells only. Everything that shows hit (this column,
-- the rail, Overview) asks here, so two pages can never disagree.
--   gearHit    what to reach from gear: 8 for the raid preset, 5 for dungeons
--   talentHit  Divine Precision, Holy spells only
--   holyCap    the most Holy spell hit that counts
--   text       one sentence that explains it
function ns.Caps()
    local raid = not (ns.cdb and ns.cdb.gearPreset == "dungeon")
    local caps = { gearHit = raid and 8 or 5, talentHit = DIVINE_PRECISION, holyCap = 16, preset = raid and "raid" or "dungeon" }
    if raid then
        caps.text = "8% hit from gear is the goal. It caps melee and, with Divine Precision, gives Holy spells 16%, the most that counts."
    else
        caps.text = "5% hit from gear is the goal in dungeons. It covers your swings, and with Divine Precision your Holy spells never miss there."
    end
    return caps
end

D.STATS = {
    { key = "sp", label = "Spell power (Holy)", tiers = { 250, 450, 700, 750 }, alarm = true,
      tip = "Your first stat after hit. +Buffs: flask 150, elixirs 75, brilliant oil 36. +Procs: Hexcalibur, trinkets." },
    { key = "hit", label = "Hit (gear)", tiers = { 5, 8, 8, 8 }, pct = true, cap = 8, alarm = true,
      tip = "Forever has one hit stat. 8% caps melee against raid bosses. Divine Precision adds 8% for Holy spells, so 8% from gear also puts Holy at the 16% cap." },
    { key = "scrit", label = "Spell crit (Holy)", tiers = { 9, 16, 28, 33 }, pct = true,
      tip = "+Buffs: Moonkin, Rallying Cry, Songflower, Slip'kik, Elixir of Sages, wizard oil. +Procs: Weakness Analyzer." },
    { key = "mcrit", label = "Melee crit", tiers = { 8, 14, 26, 26 }, pct = true,
      tip = "Seal of Righteousness and Holy Strike swings." },
    { key = "ap", label = "Attack power", tiers = { 650, 900, 1350, 1400 },
      tip = "Battle Shout, Might, Juju Power, Mongoose and the like." },
    { key = "int", label = "Intellect", tiers = { 150, 230, 320, 320 },
      tip = "Mana pool and a little spell crit. Arcane Intellect and Kings add most of the buffed tier." },
    { key = "mana", label = "Mana", tiers = { 4500, 6000, 8000, 8000 } },
    { key = "mp5", label = "Mana per 5 (casting)", tiers = { 20, 45, 80, 90 },
      tip = "Wisdom, Mageblood and gear MP5. Read while casting, so spirit does not count." },
    { key = "sta", label = "Stamina", tiers = { 250, 320, 420, 420 } },
    { key = "armor", label = "Armor", tiers = { 4000, 5500, 7000, 7000 } },
}

-- Raid and world buffs, by spell id (Classic ids; names come from the aura).
-- Only checked out of combat, where your own auras are readable.
D.BUFFS = {
    10157, 23028,          -- Arcane Intellect, Arcane Brilliance
    9885, 21850,           -- Mark / Gift of the Wild
    10938, 21564,          -- Power Word / Prayer of Fortitude
    20217, 25898,          -- Blessing / Greater Blessing of Kings
    19838, 25916,          -- Might
    19854, 25918,          -- Wisdom
    25289, 24907, 24932,   -- Battle Shout, Moonkin Aura, Leader of the Pack
    22888, 15366, 24425, 16609, -- Rallying Cry, Songflower, Spirit of Zandalar, Warchief's Blessing
    22817, 22818, 22820,   -- Fengus', Mol'dar's, Slip'kik's
    23768, 17628, 17539,   -- Sayge's, Supreme Power, Greater Arcane Elixir
}

-------------------------------------------------------------------------------
-- Reading
-------------------------------------------------------------------------------
local function N(fn, ...)
    local f = type(fn) == "string" and _G[fn] or fn
    if type(f) ~= "function" then return nil end
    local ok, v = pcall(f, ...)
    if not ok then return nil end
    v = ns.Plain(v)
    return type(v) == "number" and v or nil
end

local function Multi(fn, ...)
    local f = _G[fn]
    if type(f) ~= "function" then return nil end
    local r = { pcall(f, ...) }
    if not r[1] then return nil end
    table.remove(r, 1)
    for i = 1, #r do r[i] = ns.Plain(r[i]) end
    return r
end

local function Rating(const)
    local idx = _G[const]
    if type(idx) ~= "number" then return nil end
    return N("GetCombatRatingBonus", idx)
end

-- Blessing of Wisdom ranks and what each restores per 5 seconds
local WISDOM = { [19742] = 10, [19850] = 15, [19852] = 20, [19853] = 25, [19854] = 30, [25290] = 33, [25894] = 30, [25918] = 33 }
function D.Wisdom()
    local f = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
    if not f or InCombatLockdown() then return nil end
    for id, amount in pairs(WISDOM) do
        local ok, a = pcall(f, id)
        if ok and type(a) == "table" then
            local p = type(a.points) == "table" and ns.Plain(a.points[1]) or nil
            return (type(p) == "number" and p > 0) and p or amount
        end
    end
    return nil
end

function D.Read()
    local s = {}
    s.sp = N("GetSpellBonusDamage", 2)
    local r, m = Rating("CR_HIT_MELEE"), N("GetHitModifier")
    if r or m then s.hit = (r or 0) + (m or 0) end
    s.scrit = N("GetSpellCritChance", 2)
    s.mcrit = N("GetCritChance")
    local ap = Multi("UnitAttackPower", "player")
    if ap and type(ap[1]) == "number" then s.ap = ap[1] + (tonumber(ap[2]) or 0) + (tonumber(ap[3]) or 0) end
    s.int = N("UnitStat", "player", 4)
    s.sta = N("UnitStat", "player", 3)
    s.mana = N("UnitPowerMax", "player", 0)
    local now = N("UnitPower", "player", 0)
    if now then D.manaNow = now end            -- kept for the fight report
    local regen = Multi("GetManaRegen")
    if regen and type(regen[2]) == "number" then
        s.mp5 = regen[2] * 5
        -- Blessing of Wisdom is a mana tick, not regeneration, so the game's
        -- number leaves it out (seen live 21 Dec): add it while it is on you
        local w = D.Wisdom()
        if w then
            s.mp5 = s.mp5 + w
            D.wisdom = w
        elseif not InCombatLockdown() then
            D.wisdom = nil
        elseif D.wisdom then
            s.mp5 = s.mp5 + D.wisdom
        end
    end
    local ar = Multi("UnitArmor", "player")
    if ar then s.armor = tonumber(ar[2]) or tonumber(ar[1]) end
    local n = 0
    for _ in pairs(s) do n = n + 1 end
    return s, n
end

-- The same single-value reads without unwrapping: in combat these come back
-- as secret values. We cannot compare or add them, but the game lets a text
-- and a status bar show them, so the row stays live.
local RAW = {
    sp = function() return GetSpellBonusDamage(2) end,
    scrit = function() return GetSpellCritChance(2) end,
    mcrit = function() return GetCritChance() end,
    int = function() return (UnitStat("player", 4)) end,
    sta = function() return (UnitStat("player", 3)) end,
    mana = function() return (UnitPowerMax("player", 0)) end,
    -- the second return of UnitArmor is the effective armor: one value, so it can stay live
    armor = function() local _, eff = UnitArmor("player") return eff end,
}
function D.ReadRaw()
    local out = {}
    for k, fn in pairs(RAW) do
        local ok, v = pcall(fn)
        if ok and v ~= nil and ns.IsSecret(v) then out[k] = v end
    end
    return out
end

-- names of the known buffs you have now (out of combat only)
function D.Buffs()
    local out = {}
    local f = C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID
    if not f or InCombatLockdown() then return out end
    for _, id in ipairs(D.BUFFS) do
        local ok, a = pcall(f, id)
        if ok and type(a) == "table" then
            local name = ns.Plain(a.name)
            out[#out + 1] = type(name) == "string" and name or tostring(id)
        end
    end
    return out
end

local function Reached(v, tiers)
    local r = 0
    for i, t in ipairs(tiers) do if v >= t then r = i end end
    return r
end
D.Reached = Reached

local function Fmt(v, pct)
    if not v then return "?" end
    return pct and ("%.1f%%"):format(v) or tostring(math.floor(v + 0.5))
end

-------------------------------------------------------------------------------
-- The column
-------------------------------------------------------------------------------
local snap, buffs = {}, {}

local function Row(parent, def, y, w)
    local f = CreateFrame("Frame", nil, parent)
    f:SetPoint("TOPLEFT", 10, y)
    f:SetSize(w, ROW_H - 4)
    f:EnableMouse(true)
    f.label = T.Text(f, "body")
    f.label:SetPoint("TOPLEFT", 0, 0)
    f.label:SetText(def.label)
    f.value = T.Text(f, "number")
    f.value:SetPoint("TOPRIGHT", 0, 0)
    f.value:SetJustifyH("RIGHT")
    f.bar = T.Bar(f, 6)
    f.bar:SetPoint("TOPLEFT", 0, -17)
    f.bar:SetWidth(w)
    -- a real status bar on top, used only for values the game hides in combat
    local ok, sb = pcall(CreateFrame, "StatusBar", nil, f.bar)
    if ok and sb and sb.SetStatusBarTexture then
        sb:SetPoint("TOPLEFT", 1, -1)
        sb:SetPoint("BOTTOMRIGHT", -1, 1)
        sb:SetStatusBarTexture(T.FLAT)
        sb:SetStatusBarColor(C.tealL[1], C.tealL[2], C.tealL[3], 0.95)
        sb:Hide()
        f.sbar = sb
    end
    f.ticks = {}
    for i = 1, 4 do
        local t = f.bar:CreateTexture(nil, "OVERLAY")
        t:SetWidth(1)
        t:SetPoint("TOP", 0, 2)
        t:SetPoint("BOTTOM", 0, -2)
        local c = TIER_COLORS[i]
        t:SetColorTexture(c[1], c[2], c[3], 0.95)
        f.ticks[i] = t
    end
    f.sub = T.Text(f, "small")
    f.sub:SetPoint("TOPLEFT", 0, -27)
    f.sub:SetPoint("RIGHT", 0, 0)
    f.sub:Hide()            -- the author, 21 Dec: only the thresholds, no "x short of" lines
    f.def = def
    f:SetScript("OnEnter", function(self)
        T.TipAt(self, "side")           -- outside the window or the pop-out, never over the rows
        GameTooltip:SetText(def.label, C.heading[1], C.heading[2], C.heading[3])
        for i, name in ipairs(D.TIER_NAMES) do
            local c = TIER_COLORS[i]
            GameTooltip:AddDoubleLine(name, Fmt(def.tiers[i], def.pct), c[1], c[2], c[3], 1, 1, 1)
        end
        if def.key == "hit" then
            local v, caps = snap.hit, ns.Caps()
            GameTooltip:AddLine(("Holy spells: %s of %d%% with Divine Precision"):format(
                v and Fmt(math.min(caps.holyCap, v + caps.talentHit), true) or "?", caps.holyCap), 0.9, 0.9, 0.9, true)
            GameTooltip:AddLine(caps.text, C.text[1], C.text[2], C.text[3], true)
        elseif def.tip then
            GameTooltip:AddLine(def.tip, C.text[1], C.text[2], C.text[3], true)
        end
        GameTooltip:AddLine("Tier numbers are estimates for a level-60 Shockadin.", C.text2[1], C.text2[2], C.text2[3], true)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return f
end

-- Shows a hidden (secret) value as it is: the number and the bar are live,
-- only the tier words are missing because we may not compare it.
local function PaintSecret(f, secret, max)
    local def = f.def
    local ok = pcall(f.value.SetFormattedText, f.value, def.pct and "%.1f%%" or "%d", secret)
    if not ok then ok = pcall(f.value.SetText, f.value, secret) end
    if not ok then return false end
    f.value:SetTextColor(C.tealL[1], C.tealL[2], C.tealL[3])
    if f.sbar then
        local ok2 = pcall(function()
            f.sbar:SetMinMaxValues(0, max)
            f.sbar:SetValue(secret)
        end)
        f.sbar:SetShown(ok2)
        if ok2 then f.bar.fill:Hide() end
    end
    f.sub:SetText(T.Hex("good", "live in combat") .. T.Hex("text3", "  ·  procs included"))
    return true
end

local function PaintRow(f, v, target, stale, secret)
    local def = f.def
    local tiers = def.tiers
    local max = tiers[4] * 1.15
    if f.sbar then f.sbar:Hide() end
    local w = f.bar:GetWidth() or 200
    for i, t in ipairs(f.ticks) do
        t:ClearAllPoints()
        local x = 1 + (w - 2) * math.min(1, tiers[i] / max)
        t:SetPoint("TOP", f.bar, "TOPLEFT", x, 2)
        t:SetPoint("BOTTOM", f.bar, "BOTTOMLEFT", x, -2)
    end
    if secret ~= nil and PaintSecret(f, secret, max) then return end
    if not v then
        f.value:SetText("?")
        f.bar:Set(0, max)
        f.sub:SetText("not readable here")
        return
    end
    local r = Reached(v, tiers)
    -- Below the first tier: red only where it matters to a Shockadin (hit and
    -- spell power). Armor, stamina and the rest are grey, not an alarm.
    local col = r > 0 and TIER_COLORS[r] or (def.alarm and C.bad or C.text3)
    if stale then col = C.text3 end
    local text = Fmt(v, def.pct)
    if def.key == "hit" then
        local caps = ns.Caps()
        text = text .. T.Hex("text2", "  / Holy " .. Fmt(math.min(caps.holyCap, v + caps.talentHit), true))
    end
    f.value:SetText(text)
    f.value:SetTextColor(col[1], col[2], col[3])
    f.bar:Set(v, max, nil, col)
    local goal = tiers[target]
    local sub
    if def.cap and v >= def.cap - 0.05 then
        sub = T.Hex("good", "capped")
    elseif r == 0 then
        sub = T.Hex("bad", ("below normal (%s)"):format(Fmt(tiers[1], def.pct)))
    elseif v >= goal then
        sub = T.Hex("good", D.TIER_NAMES[r]) .. T.Hex("text3", r < 4 and ("  ·  next %s %s"):format(D.TIER_NAMES[r + 1], Fmt(tiers[r + 1], def.pct)) or "")
    else
        sub = D.TIER_NAMES[r] .. T.Hex("warn", ("  ·  %s short of %s"):format(Fmt(goal - v, def.pct), D.TIER_NAMES[target]))
    end
    f.sub:SetText(sub)
end

D.frames = {}

local function Fill(f, top)
    f.rows = {}
    local y = top
    for _, def in ipairs(D.STATS) do
        f.rows[#f.rows + 1] = Row(f, def, y, D.WIDTH - 20)
        y = y - ROW_H
    end
    D.frames[#D.frames + 1] = f
    D.Beat()
    return y
end

-------------------------------------------------------------------------------
-- The pop-out: the same rows in a small window of their own that you can
-- place anywhere in move mode (/sb move) and keep on screen while you play.
-------------------------------------------------------------------------------
local function FloatDB()
    local t = ns.UI.Get("statFloat")
    if type(t) ~= "table" then t = {} ns.UI.Set("statFloat", t) end
    return t
end

-- The pop-out and the window's column are the same list, so only one of them
-- shows: while the window shows its column the pop-out steps aside, and it
-- comes back when the window closes. The saved choice (statFloat.shown) is
-- never changed by this.
function D.Sync()
    if not ns.db then return end
    local db = FloatDB()
    local docked = D.frame ~= nil and D.frame:IsVisible()
    if db.shown and not docked then
        if not (D.float and D.float:IsShown()) then D.Float(true) end
    elseif D.float and D.float:IsShown() then
        D.float:Hide()
    end
    if D.pop then D.pop:SetText(db.shown and "Dock" or "Pop out") end
end

local function ActivityLine()
    local PL, X = ns.Planner, ns.RXPLite
    if not (PL and X) then return nil end
    local ok, goal, key = pcall(PL.Active)
    if not (ok and goal and key) then return nil end
    local ok2, steps, cur, done, total = pcall(X.Evaluate, key)
    if not (ok2 and steps) then return nil end
    local text = "done"
    local step = cur and steps[cur]
    for _, e in ipairs((step and step.elements) or {}) do
        local t = X.ElementText(e)
        if t and not e.done then text = (X.Clean and X.Clean(t)) or t break end
    end
    return goal.title or "Activity", ("%d/%d  %s"):format(done or 0, total or #steps, text)
end

function D.Float(show)
    local db = FloatDB()
    if show == nil then show = not db.shown end
    db.shown = show and true or nil
    if not show then
        if D.float then D.float:Hide() end
        if D.pop then D.pop:SetText("Pop out") end
        return false
    end
    if not D.float then
        local f = CreateFrame("Frame", "ShockblessedStats", UIParent)
        T.Strata(f, "hud")
        f:SetClampedToScreen(true)
        f:SetMovable(true)
        f:EnableMouse(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", function(self) if ns.moving then self:StartMoving() end end)
        f:SetScript("OnDragStop", function(self)
            self:StopMovingOrSizing()
            local d = FloatDB()
            local point, _, rel, x, y = self:GetPoint()
            d.point, d.rel, d.x, d.y = point, rel, x, y
        end)
        T.FloatFrame(f, 0.35, 0.4)        -- the author: 40% see-through
        f.title = T.Text(f, "card")
        f.title:SetPoint("TOPLEFT", 10, -8)
        f.title:SetText("Live character")
        local close = T.Button(f, "x", "ghost", 22, function() D.Float(false) if ns.Guide and ns.Guide:IsShown() then ns.Guide:Rebuild() end end, 22)
        close:SetPoint("TOPRIGHT", -4, -4)
        local lock = T.Button(f, "", "ghost", 44, nil, 22)
        lock:SetPoint("RIGHT", close, "LEFT", -2, 0)
        local function LockText() lock:SetText(FloatDB().locked and "locked" or "lock") end
        lock:SetScript("OnClick", function() local d = FloatDB() d.locked = not d.locked or nil LockText() end)
        LockText()
        lock:Hide()            -- one "Move buttons" mode moves everything now
        if ns.Mover then ns.Mover.Mark(f, "stats") end
        T.Tip(lock, "Lock", "Locked: the window cannot be dragged by accident.")
        local minus = T.Button(f, "-", "ghost", 20, function() local d = FloatDB() d.scale = math.max(0.6, (d.scale or 1) - 0.1) f:SetScale(d.scale) end, 22)
        local plus = T.Button(f, "+", "ghost", 20, function() local d = FloatDB() d.scale = math.min(1.6, (d.scale or 1) + 0.1) f:SetScale(d.scale) end, 22)
        plus:SetPoint("RIGHT", lock, "LEFT", -2, 0)
        minus:SetPoint("RIGHT", plus, "LEFT", 0, 0)
        f.ctx = T.Text(f, "small", "OVERLAY", true)
        f.ctx:SetPoint("TOPLEFT", 10, -30)
        f.ctx:SetWidth(D.WIDTH - 20)
        local y = Fill(f, -58)
        -- the activity you follow, under the stats
        f.actTitle = T.Text(f, "body")
        f.actTitle:SetPoint("TOPLEFT", 10, y - 2)
        f.actTitle:SetPoint("RIGHT", -10, 0)
        if f.actTitle.SetWordWrap then f.actTitle:SetWordWrap(false) end
        f.actStep = T.Text(f, "meta", "OVERLAY", true)
        f.actStep:SetPoint("TOPLEFT", 10, y - 20)
        f.actStep:SetWidth(D.WIDTH - 20)
        f.fight = T.Text(f, "small")
        f.fight:SetPoint("BOTTOMLEFT", 10, 8)
        f.fight:SetPoint("RIGHT", -10, 0)
        if f.fight.SetWordWrap then f.fight:SetWordWrap(false) end
        f.bodyH = -y
        f:SetSize(D.WIDTH, -y + 72)
        D.float = f
    end
    local f = D.float
    f:SetScale(db.scale or 1)
    f:ClearAllPoints()
    f:SetPoint(db.point or "RIGHT", UIParent, db.rel or db.point or "RIGHT", db.x or -40, db.y or 0)
    if D.pop then D.pop:SetText("Dock") end
    -- the window is showing the same list right now: wait until it closes
    if D.frame and D.frame:IsVisible() then
        f:Hide()
        return true, "docked"
    end
    f:Show()
    buffs = D.Buffs()
    D.Paint()
    return true
end

function D.Create(parent)
    if D.frame then return D.frame end
    local f = CreateFrame("Frame", nil, parent)
    f:SetWidth(D.WIDTH)
    if f.SetClipsChildren then pcall(f.SetClipsChildren, f, true) end
    T.Fill(f, C.panel, 0.85)
    local line = f:CreateTexture(nil, "BORDER")
    line:SetPoint("TOPLEFT")
    line:SetPoint("BOTTOMLEFT")
    line:SetWidth(1)
    line:SetColorTexture(C.bronze[1], C.bronze[2], C.bronze[3], 0.55)

    f.title = T.Text(f, "card")
    f.title:SetPoint("TOPLEFT", 10, -10)
    f.title:SetText("Live character")
    f.ctx = T.Text(f, "meta", "OVERLAY", true)
    f.ctx:SetPoint("TOPLEFT", 10, -32)
    f.ctx:SetWidth(D.WIDTH - 20)
    f.legend = T.Text(f, "small")
    f.legend:SetPoint("TOPLEFT", 10, -62)
    -- each tier's name in its own colour (the marks on the bars use the
    -- same four); kept short so it fits the column at the larger type size
    local parts = {}
    for i, n in ipairs(D.TIER_NAMES) do
        parts[#parts + 1] = T.HexOf(TIER_COLORS[i], (n:gsub("^%+ ", "+")))
    end
    f.legend:SetText(table.concat(parts, "   "))

    local pop = T.Button(f, "Pop out", "ghost", 62, function()
        local on = D.Float()
        -- popped out, the column leaves its room to the page (Guide PlaceDash)
        if ns.Guide and ns.Guide.Rebuild and ns.Guide:IsShown() then ns.Guide:Rebuild() end
        D.Sync()
        if ns.Guide and ns.Guide.Status then
            ns.Guide:Status(on and "Stats popped out: they have their own window now, and this one gives the room to the page. The Stats button docks them back."
                or "Stats docked: they show in this window only.")
        end
    end, 20)
    pop:SetPoint("TOPRIGHT", -6, -8)
    T.Tip(pop, function() return FloatDB().shown and "Dock" or "Pop out" end, function()
        if FloatDB().shown then return "The stats are popped out: they stay on screen in a small window of their own when this window is closed. Click to keep them in this window only." end
        return "Keeps these stats on screen in a small window of their own when this window is closed. Move it with Move buttons (/sb move). /sb stats does the same."
    end)
    D.pop = pop
    Fill(f, -80)
    f:SetScript("OnShow", function() buffs = D.Buffs() D.Paint() D.Sync() end)
    f:SetScript("OnHide", function() D.Sync() end)
    D.frame = f
    D.Sync()
    return f
end

function D.Paint()
    local any = false
    for _, f in ipairs(D.frames) do if f:IsVisible() then any = true end end
    if not any then return end
    local combat = InCombatLockdown()
    local live, n = D.Read()
    local raw = combat and D.ReadRaw() or {}
    if not next(snap) and ns.cdb and type(ns.cdb.statSnap) == "table" then snap = ns.cdb.statSnap end
    -- per stat: the live value when the client gives it, else the last one
    local hidden, shownSecret = 0, 0
    for _, def in ipairs(D.STATS) do
        local k = def.key
        if live[k] ~= nil then snap[k] = live[k]
        elseif raw[k] ~= nil then shownSecret = shownSecret + 1
        else hidden = hidden + 1 end
    end
    if ns.cdb then ns.cdb.statSnap = snap end
    if combat and not D.toldCombat then
        D.toldCombat = true
        ns:Diag("dash.combat", ("in combat: %d plain, %d shown as hidden values, %d from before the pull (of %d)"):format(n, shownSecret, hidden, #D.STATS))
    end
    local buffed = #buffs >= 2
    local target = buffed and 3 or 2
    local ctx
    if combat and (hidden > 0 or shownSecret > 0) then
        ctx = T.Hex("good", ("In combat: %d live"):format(n + shownSecret)) .. (hidden > 0 and T.Hex("text2", (", %d grey from before the pull."):format(hidden)) or ".")
    elseif combat then
        ctx = T.Hex("good", "In combat, live: trinket and weapon procs show here.")
    elseif buffed then
        ctx = ("%d raid buffs on: aim for %s"):format(#buffs, T.HexOf(TIER_COLORS[3], "+ Buffs"))
    else
        ctx = ("%s: aim for %s"):format(#buffs == 1 and "One buff" or "Unbuffed", T.HexOf(TIER_COLORS[2], "High gear"))
    end
    for _, f in ipairs(D.frames) do
        if f:IsVisible() then
            f.ctx:SetText(ctx)
            for _, row in ipairs(f.rows) do
                local k = row.def.key
                local ok = pcall(PaintRow, row, snap[k], target, live[k] == nil, live[k] == nil and raw[k] or nil)
                if not ok then pcall(PaintRow, row, snap[k], target, true) end
            end
            if f.actTitle then
                local title, step = ActivityLine()
                f.actTitle:SetText(title and T.Hex("gold", title) or T.Hex("text2", "No activity picked"))
                f.actStep:SetText(step or "")
            end
            if f.fight then f.fight:SetText(D.FightLine and D.FightLine() or "") end
        end
    end
end

-- Events only mark the column dirty; one repaint follows 0.2 s later. A slow
-- heartbeat repaints anyway (every 3 s, every second in a fight), because
-- this client lacks some of the stat events and hides changes in combat.
-- One timer for the column and the pop-out together, and it stands still
-- while neither is on screen.
local dirty, beat
local function Dirty() dirty = true end
function D.Beat()
    if beat then return end
    beat = CreateFrame("Frame")
    local acc = 0
    beat:SetScript("OnUpdate", function(_, el)
        acc = acc + el
        if dirty then
            if acc < 0.2 then return end
        elseif acc < (InCombatLockdown() and 1 or 3) then
            return
        end
        acc, dirty = 0, false
        D.Paint()
    end)
end

local events = {}
for _, e in ipairs({ "PLAYER_EQUIPMENT_CHANGED", "UNIT_INVENTORY_CHANGED", "UNIT_STATS_CHANGED",
    "UNIT_ATTACK_POWER", "UNIT_RESISTANCES", "UNIT_MAXPOWER", "UNIT_DAMAGE", "PLAYER_DAMAGE_DONE_MODS",
    "SPELL_POWER_CHANGED", "COMBAT_RATING_UPDATE", "CHARACTER_POINTS_CHANGED", "PLAYER_LEVEL_UP" }) do
    events[e] = Dirty
end
events.UNIT_AURA = function(_, unit)
    if unit ~= "player" then return end
    if not InCombatLockdown() then buffs = D.Buffs() end
    Dirty()
end
-------------------------------------------------------------------------------
-- Fight report: it lives in Fights.lua now (recorder, "against usual", chat
-- line, /sb fight). This file only shows its one-line form in the pop-out.
-------------------------------------------------------------------------------
D.FightLine = function() return ns.Fights and ns.Fights.Line() or "" end
D.Dirty = Dirty                                   -- Fights.lua asks for a repaint after a fight

events.PLAYER_REGEN_ENABLED = function()
    D.toldCombat = false
    buffs = D.Buffs()
    Dirty()
end

events.PLAYER_ENTERING_WORLD = function()
    if FloatDB().shown and not (D.float and D.float:IsShown()) then D.Float(true) end
end

ns:RegisterModule("StatDash", {
    events = events,
    slash = {
        ["stats"] = {
            desc = "show or hide the pop-out stats window",
            usage = "/sb stats",
            run = function()
                local on, why = D.Float()
                if not on then ns:Print("Stats window hidden.")
                elseif why == "docked" then ns:Print("Stats window on. It shows when you close the Shockblessed window, which has the same list.")
                else ns:Print("Stats window shown. To move it: /sb move.") end
            end,
        },
    },
    dump = function()
        local s, n = D.Read()
        return { ("readable %d/10  sp=%s hit=%s scrit=%s  buffs=%d"):format(n, tostring(s.sp), tostring(s.hit), tostring(s.scrit), #D.Buffs()) }
    end,
})
