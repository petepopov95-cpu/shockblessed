-------------------------------------------------------------------------------
-- Shockblessed -- PagesHistory.lua: the History page
--
-- Four tabs over the long-term records (History.lua, Fights.lua), drawn with
-- the graph widget (Charts.lua):
--   Fights   the last fight in words and bars, damage per second over time
--            (dots, each day's median, the usual for fights like the one
--            shown), and the last ten fights as a table
--   Gold     gold held per day, with the goal as a dashed line
--   Gear     equipped item level and the preset's weighted value, as two
--            separate graphs (never one mixed axis)
--   Crafts   a price line per watched item, and what your crafts earned
--
-- The page is built ONCE. Guide.lua makes a new host frame on every rebuild
-- and lets the old one go; this page moves itself into the new host instead
-- of making frames again. A tab's frames are made the first time it is opened.
--
-- Nothing is worked out in combat: the page keeps what it showed and says so,
-- then repaints after the fight. A new record repaints only while the page
-- is on screen.
--
--   ns.Pages.history(parent, width) -> height
--   ns.HistoryBits.GoldChart(parent, width, y, gap) -> height used (0 = none)
--   ns.HistoryBits.GearChart(parent, width, y, gap) -> height used
--       small cards for the Gold and Gear pages, also built once.
-------------------------------------------------------------------------------
local _, ns = ...

local T = ns.Theme
local H, F, Charts = ns.History, ns.Fights, ns.Charts
-- without the records or the graph widget there is no page; Guide.lua then
-- says "This page did not load."
if not (ns.Pages and T and H and F and Charts and Charts.New) then return end

local C = T.C
local GAP, PAD = 12, 14
local floor, ceil, abs, max, min = math.floor, math.ceil, math.abs, math.max, math.min
local DAY = 86400

local Bits = {}
ns.HistoryBits = Bits

-------------------------------------------------------------------------------
-- Words and numbers
-------------------------------------------------------------------------------
local function Commas(n)
    local s = ("%.0f"):format(n or 0)
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""):gsub("^%-,", "-"))
end

local function Clock(sec)
    sec = floor((sec or 0) + 0.5)
    return ("%d:%02d"):format(floor(sec / 60), sec % 60)
end

-- "12g 40s" from copper; signed puts a plus in front of a gain
local function Coins(copper, signed)
    if type(copper) ~= "number" then return "?" end
    local neg = copper < 0
    local a = floor(abs(copper) + 0.5)
    local g, s = floor(a / 10000), floor((a % 10000) / 100)
    local text
    if g >= 100 then text = Commas(g) .. "g"
    elseif g > 0 then text = s > 0 and ("%dg %ds"):format(g, s) or (g .. "g")
    else text = s .. "s" end
    if a < 100 then neg = false end
    return (neg and "-" or (signed and "+" or "")) .. text
end
local function Gain(copper)
    if abs(copper) < 100 then return T.Hex("text2", "no change") end
    return T.Hex(copper >= 0 and "good" or "bad", Coins(copper, true))
end

local function DateOf(t) return date("%d %b", t) end
-- a day number shown as a date: noon, so no time zone turns it into the day before
local function DayText(day) return date("%d %b", day * DAY + DAY / 2) end

local function WhenText(at)
    if not at then return "time not known" end
    local today = date("%d %b %Y")
    if date("%d %b %Y", at) == today then return "Today " .. date("%H:%M", at) end
    if date("%d %b %Y", at) == date("%d %b %Y", time() - DAY) then return "Yesterday " .. date("%H:%M", at) end
    return date("%d %b %H:%M", at)
end

local function GoldAxis(y)
    if abs(y) >= 100 or y == floor(y) then return ("%sg"):format(Commas(y)) end
    return ("%.1fg"):format(y)
end

local function Sig(...)
    local t = {}
    for i = 1, select("#", ...) do t[i] = tostring((select(i, ...))) end
    return table.concat(t, "|")
end

local function Percentile(sorted, p)
    local n = #sorted
    if n == 0 then return nil end
    local pos = (n - 1) * p + 1
    local lo = floor(pos)
    local hi = min(n, lo + 1)
    return sorted[lo] + (sorted[hi] - sorted[lo]) * (pos - lo)
end

local itemNames = {}
local function ItemName(id)
    id = tonumber(id)
    if not id then return "?" end
    if itemNames[id] then return itemNames[id] end
    local name
    local fn = (C_Item and C_Item.GetItemNameByID) or rawget(_G, "GetItemInfo")
    if fn then
        local ok, n = pcall(fn, id)
        n = ok and ns.Plain(n) or nil
        if type(n) == "string" and n ~= "" then name = n end
    end
    if name then
        itemNames[id] = name
        return name
    end
    -- not in the client's cache yet: a recipe we know may name it
    local prof = ns.GuideData and ns.GuideData.professions
    for _, t in ipairs((prof and prof.timers) or {}) do
        for _, c in ipairs(t.crafts or {}) do
            if c.out == id and c.name then return c.name end
        end
    end
    return "Item " .. id
end

-------------------------------------------------------------------------------
-- What the page remembers (ShockblessedDB.ui.history)
-------------------------------------------------------------------------------
local function Get(key, default)
    local v = ns.UI and ns.UI.Get and ns.UI.Get("history." .. key)
    if v == nil then return default end
    return v
end
local function Put(key, value)
    if ns.UI and ns.UI.Set then ns.UI.Set("history." .. key, value) end
end

local RANGES = {
    { key = "7", label = "7 days", days = 7 },
    { key = "30", label = "30 days", days = 30 },
    { key = "90", label = "90 days", days = 90 },
    { key = "all", label = "All" },
}
local function Range()
    local want = Get("range", "30")
    for _, r in ipairs(RANGES) do if r.key == want then return r end end
    return RANGES[2]
end
local function RangeWords(r)
    return r.days and ("the last " .. r.label) or "all the time on record"
end

-- How much time the damage graph's axis covers. The window ends at the newest
-- fight that fits the filters, not at this moment, so a short scale still shows
-- the last session a day later. bucket: the stretch one median stands for.
local HOUR = 3600
local SCALES = {
    { key = "1h", label = "1h", words = "1 hour", span = HOUR, bucket = 600, each = "10 minutes" },
    { key = "6h", label = "6h", words = "6 hours", span = 6 * HOUR, bucket = HOUR, each = "hour" },
    { key = "24h", label = "24h", words = "24 hours", span = DAY, bucket = 2 * HOUR, each = "2 hours" },
    { key = "3d", label = "3d", words = "3 days", span = 3 * DAY, bucket = 6 * HOUR, each = "6 hours" },
    { key = "7d", label = "7d", words = "7 days", span = 7 * DAY, bucket = DAY, each = "day" },
    { key = "30d", label = "30d", words = "30 days", span = 30 * DAY, bucket = DAY, each = "day" },
    { key = "90d", label = "90d", words = "90 days", span = 90 * DAY, bucket = DAY, each = "day" },
    { key = "all", label = "All", bucket = DAY, each = "day" },
}
local function Scale()
    local want = Get("scale", "all")
    for _, s in ipairs(SCALES) do if s.key == want then return s end end
    return SCALES[#SCALES]
end

local TABS = {
    { key = "fights", label = "Fights" },
    { key = "gold", label = "Gold" },
    { key = "gear", label = "Gear" },
    { key = "crafts", label = "Crafts and prices" },
}
local function Tab()
    local want = Get("tab", "fights")
    for _, t in ipairs(TABS) do if t.key == want then return t.key end end
    return "fights"
end

-------------------------------------------------------------------------------
-- Small widgets, each built once
-------------------------------------------------------------------------------
-- the graph is redrawn only when what it shows has changed
local function SetChart(chart, sig, build)
    if chart.sbSig ~= sig or not chart.spec then
        chart.sbSig = sig
        chart:Set(build())
    elseif chart.stale and chart.frame:IsVisible() and not InCombatLockdown() then
        -- it was set while hidden and nothing told it that it is on screen now
        chart:Draw()
    end
end

local function Place(frame, parent, x, y, w, h)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    if w then frame:SetWidth(w) end
    if h then frame:SetHeight(h) end
end

local function TextHeight(fs, least)
    return max(least or 13, ceil(fs:GetStringHeight() or least or 13))
end

-- wrapped text at a spot; returns its height
local function Para(fs, parent, x, y, w, text)
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    fs:SetWidth(w)
    fs:SetText(text or "")
    if not text or text == "" then
        fs:Hide()
        return 0
    end
    fs:Show()
    return TextHeight(fs)
end

-- one short horizontal bar: name, figure, and a thin bar under them
local function MakeBar(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(20)
    f.name = T.Text(f, "meta")
    f.name:SetPoint("TOPLEFT", 0, 0)
    f.name:SetTextColor(C.text[1], C.text[2], C.text[3])
    f.value = T.Text(f, "small")
    f.value:SetPoint("TOPRIGHT", 0, -1)
    f.value:SetJustifyH("RIGHT")
    f.track = f:CreateTexture(nil, "BACKGROUND")
    f.track:SetPoint("BOTTOMLEFT")
    f.track:SetPoint("BOTTOMRIGHT")
    f.track:SetHeight(4)
    f.track:SetColorTexture(C.sunken[1], C.sunken[2], C.sunken[3], 1)
    f.fill = f:CreateTexture(nil, "ARTWORK")
    f.fill:SetPoint("BOTTOMLEFT")
    f.fill:SetHeight(4)
    function f:Set(width, name, value, frac, color)
        self:SetWidth(width)
        self.name:SetWidth(floor(width * 0.5))
        self.value:SetWidth(floor(width * 0.5) - 6)
        self.name:SetText(name)
        self.value:SetText(value)
        frac = max(0, min(1, frac or 0))
        self.fill:SetWidth(max(1, floor(width * frac)))
        self.fill:SetColorTexture(color[1], color[2], color[3], 0.9)
        self.fill:SetShown(frac > 0)
        self:Show()
    end
    f:Hide()
    return f
end

-- a plain table: a line of headings and n rows. cols = { { title, w = share
-- of the width, right = true }, ... }. onClick(data) makes the rows buttons.
local function MakeTable(parent, cols, n, onClick)
    local t = { rows = {}, head = {}, cols = cols, n = n }
    for i, c in ipairs(cols) do
        local fs = T.Text(parent, "small")
        fs:SetText(c.title)
        fs:SetJustifyH(c.right and "RIGHT" or "LEFT")
        t.head[i] = fs
    end
    t.rule = parent:CreateTexture(nil, "ARTWORK")
    t.rule:SetHeight(1)
    t.rule:SetColorTexture(C.bronze[1], C.bronze[2], C.bronze[3], 0.5)
    for r = 1, n do
        local b = CreateFrame(onClick and "Button" or "Frame", nil, parent)
        b:SetHeight(20)
        b.mark = b:CreateTexture(nil, "BACKGROUND")
        b.mark:SetAllPoints()
        b.mark:SetColorTexture(C.teal[1], C.teal[2], C.teal[3], 0.18)
        b.mark:Hide()
        if onClick then
            local hl = b:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(C.goldL[1], C.goldL[2], C.goldL[3], 0.08)
            b:SetScript("OnClick", function(self) if self.data then onClick(self.data) end end)
        end
        b.cells = {}
        for i, c in ipairs(cols) do
            local fs = T.Text(b, "meta")
            fs:SetJustifyH(c.right and "RIGHT" or "LEFT")
            fs:SetTextColor(C.text[1], C.text[2], C.text[3])
            b.cells[i] = fs
        end
        b:Hide()
        t.rows[r] = b
    end
    -- puts the headings and rows at x, y for a width; returns the height of `shown` rows
    function t:Place(x, y, width, shown)
        if self.px ~= x or self.py ~= y or self.pw ~= width then
            self.px, self.py, self.pw = x, y, width
            local cx = 0
            for i, c in ipairs(self.cols) do
                local w = floor(width * c.w)
                local fs = self.head[i]
                fs:ClearAllPoints()
                fs:SetPoint("TOPLEFT", parent, "TOPLEFT", x + cx + 4, y)
                fs:SetWidth(w - 8)
                for r = 1, self.n do
                    local cell = self.rows[r].cells[i]
                    cell:ClearAllPoints()
                    cell:SetPoint("LEFT", self.rows[r], "LEFT", cx + 4, 0)
                    cell:SetWidth(w - 8)
                end
                cx = cx + w
            end
            self.rule:ClearAllPoints()
            self.rule:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 15)
            self.rule:SetWidth(width)
            for r = 1, self.n do Place(self.rows[r], parent, x, y - 18 - (r - 1) * 20, width) end
        end
        for r = 1, self.n do self.rows[r]:SetShown(r <= shown) end
        for i = 1, #self.head do self.head[i]:SetShown(shown > 0) end
        self.rule:SetShown(shown > 0)
        return shown > 0 and (18 + shown * 20) or 0
    end
    return t
end

-- a row of small choice buttons. options = { { value, text }, ... }; w = one
-- width for every button (default: as wide as its text)
local function MakeChips(parent, label, options, get, set, w)
    local g = { buttons = {} }
    g.label = T.Text(parent, "small")
    g.label:SetText(label)
    for i, o in ipairs(options) do
        local b = T.Button(parent, o[2], "secondary", w, function() set(o[1]) end, 22)
        b.value = o[1]
        g.buttons[i] = b
    end
    function g:Place(x, y)
        self.label:ClearAllPoints()
        self.label:SetPoint("LEFT", parent, "TOPLEFT", x, y - 11)
        x = x + ceil(self.label:GetStringWidth() or 40) + 8
        for _, b in ipairs(self.buttons) do
            Place(b, parent, x, y)
            x = x + b:GetWidth() + 4
        end
        return x
    end
    function g:Refresh()
        local v = get()
        for _, b in ipairs(self.buttons) do b:SetSelected(b.value == v) end
    end
    return g
end

-------------------------------------------------------------------------------
-- The page
-------------------------------------------------------------------------------
local page                  -- the one frame of the page
local sections = {}         -- key -> { frame, Paint(sec, width) -> height }
local builders = {}
local dirty, pending, painting = false, false, false
local Repaint

local function Hosted()
    local G = ns.Guide
    return G and G.IsShown and G:IsShown() and G.tab == "history" and G.Rebuild ~= nil
end

-- The page needs another height (a tab, a longer table): the window's scroll
-- area only learns that from a rebuild. The frames here are kept.
local function Regrow()
    if Hosted() then
        ns.Guide:Rebuild()
    end
end

local function StatusText()
    local function N(kind, one, many)
        local n = H.Count(kind)
        return n .. " " .. (n == 1 and one or many)
    end
    return "On record: " .. N("f", "fight", "fights") .. ", " .. N("m", "day of gold", "days of gold") .. ", "
        .. N("g", "gear note", "gear notes") .. ", " .. N("c", "craft", "crafts") .. "."
end

-- lays the header out and paints the open tab; returns the page's height
local function PaintAll(width)
    local pg = page
    pg.width = width
    local tab, range = Tab(), Range()

    local x = 0
    for _, b in ipairs(pg.tabs) do
        Place(b, pg, x, 0)
        b:SetSelected(b.key == tab)
        x = x + b:GetWidth() + 4
    end
    -- the Fights tab has its own time scale, beside its graph
    local ranged = tab ~= "fights"
    local need = 0
    for _, b in ipairs(pg.ranges) do
        b:SetShown(ranged)
        if ranged then need = need + b:GetWidth() + 4 end
    end
    -- the range choice sits right of the tabs, or under them on a narrow window
    local oneRow = x + 16 + need <= width
    local rx, ry = oneRow and (width - need + 4) or 0, oneRow and -1 or -32
    for _, b in ipairs(pg.ranges) do
        Place(b, pg, rx, ry)
        b:SetSelected(b.key == range.key)
        rx = rx + b:GetWidth() + 4
    end
    local y = oneRow and -32 or -62
    pg.status:ClearAllPoints()
    pg.status:SetPoint("TOPLEFT", pg, "TOPLEFT", 2, y)
    pg.status:SetWidth(width - 4)
    y = y - 20

    for key, sec in pairs(sections) do sec.frame:SetShown(key == tab) end
    local sec = sections[tab]
    if not sec then
        sec = { frame = CreateFrame("Frame", nil, pg) }
        sections[tab] = sec
        builders[tab](sec)
    end
    Place(sec.frame, pg, 0, y, width)
    sec.frame:Show()

    local h = sec.height or 300
    if InCombatLockdown() then
        -- keep what is shown; the numbers wait for the end of the fight
        dirty = true
        pg.status:SetText(T.Hex("warn", "In a fight. This page updates when it ends."))
        ns:AfterCombat("history.page", function() if dirty and Repaint then Repaint() end end)
    else
        dirty = false
        local err
        local ok, got = xpcall(sec.Paint, function(e) err = tostring(e) .. (debugstack and debugstack(2, 6, 0) or "") return e end, sec, width)
        if ok and type(got) == "number" then
            h = got
            pg.status:SetText(StatusText())
        else
            if ns.Diag then ns:Diag("history.page." .. tab, tostring(err)) end
            pg.status:SetText(T.Hex("bad", "This part could not be drawn. Type /sb debug for details."))
        end
    end
    sec.height = h
    sec.frame:SetHeight(h)
    local total = -y + h + 4
    pg:SetSize(width, total)
    pg.height = total
    return total
end

-- after a new record, a click, or the end of a fight
function Repaint()
    if not page or not page:IsVisible() then
        dirty = true
        return
    end
    if painting then return end
    painting = true
    local before = page.height
    local ok, err = pcall(PaintAll, page.width or 600)
    painting = false
    if not ok and ns.Diag then ns:Diag("history.repaint", tostring(err)) end
    if ok and page.height ~= before and not InCombatLockdown() then Regrow() end
end

local function BuildPage()
    local pg = CreateFrame("Frame")
    pg:SetSize(600, 300)
    pg.tabs, pg.ranges = {}, {}
    for i, t in ipairs(TABS) do
        local b = T.Button(pg, t.label, "secondary", nil, function()
            if Tab() == t.key then return end
            Put("tab", t.key)
            if Hosted() then Regrow() else Repaint() end
        end, 26)
        b.key = t.key
        pg.tabs[i] = b
    end
    for i, r in ipairs(RANGES) do
        local b = T.Button(pg, r.label, "secondary", nil, function()
            if Range().key == r.key then return end
            Put("range", r.key)
            Repaint()
        end, 24)
        b.key = r.key
        T.Tip(b, r.label, r.days and ("The graphs on Gold, Gear and Crafts show " .. RangeWords(r) .. ".")
            or "The graphs on Gold, Gear and Crafts show everything on record.")
        pg.ranges[i] = b
    end
    pg.status = T.Text(pg, "small")
    -- shown again without a rebuild (the window was closed and opened)
    pg:SetScript("OnShow", function() if dirty then Repaint() end end)
    return pg
end

ns.Pages.history = function(parent, width)
    if not page then page = BuildPage() end
    width = max(300, tonumber(width) or 600)
    -- moving into the new host can fire OnShow: it must not start a repaint
    -- (and through it a rebuild) in the middle of this one
    painting = true
    page:SetParent(parent)
    page:ClearAllPoints()
    page:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, 0)
    page:Show()
    local ok, h = pcall(PaintAll, width)
    painting = false
    if not ok then error(h, 0) end
    return h
end

-------------------------------------------------------------------------------
-- Fights
-------------------------------------------------------------------------------
local PLACE = { w = "World", d = "Dungeon", r = "Raid", p = "PvP" }
local selSeq                -- the fight picked by a click; nil = the last one

-- the same rules Fights.lua uses to let a fight into "usual"
local function Comparable(row)
    return row.at ~= nil and row.my_dmg ~= nil and (row.combat_s or 0) >= 15 and row.place ~= "p"
        and not (row.flags or ""):find("[txny]")
end
local function EnemyBand(row)
    local n = row.count
    if not n or row.nq == "u" or row.nq == nil then n = row.kinds end
    if not n or n < 1 then return nil end
    return n == 1 and 1 or (n <= 3 and 2 or 3)
end

local function MainName(row)
    local ok, boss = pcall(F.BossName, row)
    if ok and boss then return boss end
    return row.sname
end

local function CountOf(row)
    local ok, text = pcall(F.CountText, row)
    if ok and text then return text end
    if row.kinds then return row.kinds == 1 and "1 kind of enemy" or ("%d kinds of enemy"):format(row.kinds) end
    return nil
end

-- "Scarshield Legionnaire, 3 enemies, 0:41, dungeon, Today 14:05"
local function FightShort(row)
    local parts = {}
    parts[#parts + 1] = MainName(row)
    parts[#parts + 1] = CountOf(row)
    if row.combat_s then parts[#parts + 1] = Clock(row.combat_s) end
    if PLACE[row.place] then parts[#parts + 1] = PLACE[row.place]:lower() end
    parts[#parts + 1] = WhenText(row.at)
    return table.concat(parts, ", ")
end

-- a dot's hover text is only worked out when the mouse asks for it
local FightTip = { __index = function(t, k)
    if k ~= "tip" then return nil end
    local row = rawget(t, "id")
    local ok, text = pcall(FightShort, row)
    text = ok and text or ""
    rawset(t, "tip", text)
    return text
end }

local function FindBySeq(seq)
    local rows = H.Rows("f")
    for i = #rows, 1, -1 do
        local s = rows[i].seq
        if s == seq then return rows[i] end
        if s and s < seq then return nil end
    end
    return nil
end

local function LastFight()
    local ok, row = pcall(F.Last)
    return ok and type(row) == "table" and row or nil
end

local function Filters()
    return tonumber(Get("band", 0)) or 0, Get("place", "any"), Get("boss", false) == true
end

-- "+23%" in the tone's colour, or a few plain words why there is no figure
local WHY = { died = "died", loose = "partly measured", dummy = "dummy", pvp = "players", short = "too short",
    nometer = "no figure", notime = "time not known", low = "little damage" }
local function UsualShort(row)
    local ok, u = pcall(F.Usual, row)
    if not ok or type(u) ~= "table" then return "" end
    if u.reason then return T.Hex("text2", WHY[u.reason] or "not compared") end
    if u.usual and u.pct then
        local pct = floor(abs(u.pct) * 100 + 0.5)
        if u.tone == "good" then return T.Hex("good", pct .. "% above") end
        if u.tone == "warn" then return T.Hex("warn", pct .. "% below") end
        return T.Hex("text2", ((u.pct >= 0 or pct == 0) and "+" or "-") .. pct .. "%, normal")
    end
    if (u.n or 0) == 0 then return T.Hex("text2", "first like it") end
    return T.Hex("text2", ("%d of %d needed"):format(u.n, u.need or 5))
end

local function FightSpec(shown, scale)
    local band, place, boss = Filters()
    local rows = H.Rows("f")
    local fits, newest, total, usable = {}, nil, 0, 0
    for i = 1, #rows do
        local r = rows[i]
        if F.Listable(r) then
            total = total + 1
            local dps = F.DPS(r)
            -- a fight the game's meter only partly covered has no honest figure
            if dps and r.at and not (r.flags or ""):find("t", 1, true) then
                usable = usable + 1
                if (band == 0 or EnemyBand(r) == band) and (place == "any" or r.place == place)
                    and (not boss or r.boss ~= nil) then
                    fits[#fits + 1] = { row = r, dps = dps }
                    if not newest or r.at > newest then newest = r.at end
                end
            end
        end
    end

    -- the fights inside the time scale, and the stretches of time they fall in
    local since = scale.span and newest and (newest - scale.span) or nil
    local pts, nComp, hi = {}, 0, nil
    local groups, order = {}, {}
    for _, e in ipairs(fits) do
        local r, dps = e.row, e.dps
        if not since or r.at >= since then
            pts[#pts + 1] = setmetatable({ x = r.at, y = dps, id = r }, FightTip)
            if r == shown then hi = setmetatable({ x = r.at, y = dps, id = r }, FightTip) end
            if Comparable(r) then
                nComp = nComp + 1
                local k = floor(r.at / scale.bucket)
                local g = groups[k]
                if not g then
                    g = { key = k, sum = 0 }
                    groups[k] = g
                    order[#order + 1] = g
                end
                g[#g + 1] = dps
                g.sum = g.sum + r.at
            end
        end
    end

    -- over a day or two the date alone would repeat along the axis
    local first, lastAt = pts[1] and pts[1].x, pts[#pts] and pts[#pts].x
    local span = scale.span or (first and lastAt and lastAt - first) or 0
    local xFormat = DateOf
    if span <= HOUR then xFormat = function(x) return date("%H:%M", x) end
    elseif span <= 3 * DAY then xFormat = function(x) return date("%a %H:%M", x) end end
    local spec = {
        series = { { name = "Fights", style = "dots", color = C.teal, points = pts } },
        xFormat = xFormat,
        xMin = since, xMax = since and newest,
        yFormat = function(y) return Commas(y) end,
        zeroBased = true,
        gapBreak = 3 * scale.bucket,
        onClick = function(p)
            local row = p and rawget(p, "id")
            if type(row) ~= "table" then return end
            selSeq = row.seq
            Repaint()
        end,
    }
    if total == 0 then
        spec.empty = "No fights recorded yet. Fight something and this fills in."
    elseif usable == 0 then
        spec.empty = "No fight here has both a time and a damage figure yet."
    else
        spec.empty = "No fights match these choices. Set a filter back to Any."
    end
    -- a trend only from five fights up; fewer are shown as dots alone
    if nComp >= 5 then
        table.sort(order, function(a, b) return a.key < b.key end)
        local med, shade = {}, {}
        for _, g in ipairs(order) do
            table.sort(g)
            -- at the average time of its fights, so it never lies outside the axis
            local x = g.sum / #g
            med[#med + 1] = { x = x, y = Percentile(g, 0.5),
                tip = (#g == 1 and "1 fight" or (#g .. " fights")) .. (scale.bucket == DAY and " that day" or " around then") }
            if #g >= 2 then shade[#shade + 1] = { x, Percentile(g, 0.25), Percentile(g, 0.75) } end
        end
        spec.series[#spec.series + 1] = { name = scale.bucket == DAY and "Daily median" or "Median", style = "line", color = C.gold, points = med, band = shade }
    end
    if hi then
        spec.series[#spec.series + 1] = { name = "Shown fight", style = "dots", color = C.cream, points = { hi } }
        local ok, u = pcall(F.Usual, shown)
        if ok and type(u) == "table" and u.usual then
            spec.marks = { { y = u.usual, label = "Usual", color = C.goldL } }
        end
    end
    return spec, { shown = #pts, comparable = nComp, marked = hi ~= nil, newest = newest }
end

local function PaintFightCard(sec, shown, isLast, w)
    local card = sec.card
    local inner = w - 2 * PAD
    card.title:SetText(isLast and "Last fight" or "Fight picked from the graph or the list")
    sec.back:SetShown(not isLast and shown ~= nil)
    local cy = card.top
    if not shown then
        sec.when:Hide()
        cy = cy - Para(sec.line1, card, PAD, cy, inner, T.Hex("text2", "No fights recorded yet. Fight something and this fills in.")) - 6
        cy = cy - Para(sec.line2, card, PAD, cy, inner, T.Hex("text2",
            "After each fight this card says how many enemies there were, how long it took, "
            .. "your damage, and whether that was above or below what you usually do.")) - 4
        sec.line2:SetTextColor(C.text2[1], C.text2[2], C.text2[3])
        sec.headE:Hide() sec.headS:Hide() sec.noE:Hide() sec.noS:Hide()
        for i = 1, 5 do sec.barsE[i]:Hide() sec.barsS[i]:Hide() end
        card:SetHeight(-cy + 10)
        return -cy + 10
    end

    local bits = { WhenText(shown.at) }
    if PLACE[shown.place] then bits[#bits + 1] = PLACE[shown.place] end
    if shown.group and shown.group > 1 then bits[#bits + 1] = ("group of %d"):format(shown.group) end
    if shown.sname and not shown.boss then bits[#bits + 1] = shown.sname end
    cy = cy - Para(sec.when, card, PAD, cy, inner, table.concat(bits, "  ·  ")) - 4

    local ok, line1, line2, tone = pcall(F.Text, shown)
    if not ok then line1, line2, tone = "This fight could not be read.", nil, nil end
    cy = cy - Para(sec.line1, card, PAD, cy, inner, line1 or "") - 4
    local col = tone == "good" and C.good or tone == "warn" and C.warn or C.text2
    sec.line2:SetTextColor(col[1], col[2], col[3])
    local h2 = Para(sec.line2, card, PAD, cy, inner, line2)
    cy = cy - h2 - (h2 > 0 and 10 or 6)

    -- two columns of bars: who was fought, and with what
    local colW = floor((inner - 24) / 2)
    local x2 = PAD + colW + 24
    local okE, enemies = pcall(F.Enemies, shown)
    local okS, spells = pcall(F.Spells, shown)
    enemies, spells = okE and enemies or {}, okS and spells or {}
    local anyMine = false
    for _, e in ipairs(enemies) do if e.my then anyMine = true end end
    if #enemies == 0 and #spells == 0 then
        -- an older record: one line, not two empty columns
        sec.headE:Hide() sec.headS:Hide() sec.noS:Hide()
        for i = 1, 5 do sec.barsE[i]:Hide() sec.barsS[i]:Hide() end
        cy = cy - Para(sec.noE, card, PAD, cy, inner, "The enemies and spells of this fight were not noted.") - 8
        card:SetHeight(-cy + 4)
        return -cy + 4
    end
    sec.headE:ClearAllPoints()
    sec.headE:SetPoint("TOPLEFT", card, "TOPLEFT", PAD, cy)
    sec.headE:SetText(anyMine and "ENEMIES, YOUR DAMAGE INTO EACH" or "ENEMIES, THE WHOLE GROUP'S DAMAGE INTO EACH")
    sec.headE:SetWidth(colW)
    sec.headE:Show()
    sec.headS:ClearAllPoints()
    sec.headS:SetPoint("TOPLEFT", card, "TOPLEFT", x2, cy)
    sec.headS:SetText("YOUR SPELLS")
    sec.headS:Show()
    cy = cy - 18

    local top = 0
    for _, e in ipairs(enemies) do top = max(top, (anyMine and e.my) or e.group or 0) end
    local nE = min(5, #enemies)
    for i = 1, 5 do
        local e, bar = enemies[i], sec.barsE[i]
        if e and i <= nE then
            local v = (anyMine and e.my) or e.group
            local name = e.name .. ((e.seen and e.seen > 1) and ("  x" .. e.seen) or "")
            local value
            if anyMine and e.my then
                value = Commas(e.my) .. (e.group and (" of " .. Commas(e.group)) or "")
            elseif e.group then
                value = Commas(e.group) .. ((shown.group or 1) > 1 and " by the group" or "")
            else
                value = "not known"
            end
            Place(bar, card, PAD, cy - (i - 1) * 24)
            bar:Set(colW, name, value, (v and top > 0) and v / top or 0, e.id == 0 and C.text2 or C.teal)
        else
            bar:Hide()
        end
    end
    sec.noE:SetShown(nE == 0)
    if nE == 0 then Para(sec.noE, card, PAD, cy, colW, "The enemies of this fight were not noted.") end

    top = 0
    for _, s in ipairs(spells) do top = max(top, s.dmg or 0) end
    local nS = min(5, #spells)
    for i = 1, 5 do
        local s, bar = spells[i], sec.barsS[i]
        if s and i <= nS then
            local share = (shown.my_dmg and shown.my_dmg > 0 and s.dmg) and ("  %d%%"):format(floor(s.dmg / shown.my_dmg * 100 + 0.5)) or ""
            Place(bar, card, x2, cy - (i - 1) * 24)
            bar:Set(colW, s.name, s.dmg and (Commas(s.dmg) .. share) or "not known",
                (s.dmg and top > 0) and s.dmg / top or 0, s.id == 0 and C.text2 or C.gold)
        else
            bar:Hide()
        end
    end
    sec.noS:SetShown(nS == 0)
    if nS == 0 then Para(sec.noS, card, x2, cy, colW, "The spells of this fight were not noted.") end

    cy = cy - max(1, nE, nS) * 24 - 6
    card:SetHeight(-cy + 4)
    return -cy + 4
end

function builders.fights(sec)
    local f = sec.frame

    -- 1. the fight in words and bars
    local card = T.Card(f, "Last fight")
    sec.card = card
    sec.back = T.Button(card, "Show the last fight", "secondary", nil, function()
        selSeq = nil
        Repaint()
    end, 22)
    sec.back:SetPoint("TOPRIGHT", -12, -7)
    sec.when = T.Text(card, "meta")
    sec.line1 = T.Text(card, "body", "OVERLAY", true)
    sec.line2 = T.Text(card, "body", "OVERLAY", true)
    sec.headE, sec.headS = T.Text(card, "small"), T.Text(card, "small")
    sec.noE, sec.noS = T.Text(card, "meta", "OVERLAY", true), T.Text(card, "meta", "OVERLAY", true)
    sec.barsE, sec.barsS = {}, {}
    for i = 1, 5 do sec.barsE[i], sec.barsS[i] = MakeBar(card), MakeBar(card) end

    -- 2. damage per second over time
    local cc = T.Card(f, "Damage per second")
    sec.chartCard = cc
    local function Chip(key, default)
        return function() return Get(key, default) end, function(v)
            Put(key, v)
            Repaint()
        end
    end
    local getB, setB = Chip("band", 0)
    sec.chipsBand = MakeChips(cc, "Enemies", { { 0, "Any" }, { 1, "1" }, { 2, "2-3" }, { 3, "4+" } }, getB, setB)
    local getP, setP = Chip("place", "any")
    sec.chipsPlace = MakeChips(cc, "Place", { { "any", "Any" }, { "w", "World" }, { "d", "Dungeon" }, { "r", "Raid" } }, getP, setP)
    local scales = {}
    for i, s in ipairs(SCALES) do scales[i] = { s.key, s.label } end
    local getS, setS = Chip("scale", "all")
    sec.chipsScale = MakeChips(cc, "Time", scales, getS, setS, 46)
    for i, s in ipairs(SCALES) do
        T.Tip(sec.chipsScale.buttons[i], s.words or "All", s.words
            and ("The graph covers " .. s.words .. ", up to the newest fight that fits the other choices.")
            or "The graph covers every fight on record.")
    end
    sec.bossChip = T.Button(cc, "Bosses only", "secondary", nil, function()
        Put("boss", not (Get("boss", false) == true))
        Repaint()
    end, 22)
    T.Tip(sec.bossChip, "Bosses only", "Shows only fights the game named as a boss encounter.")
    sec.chart = Charts.New(cc, 400, 200)
    sec.caption = T.Text(cc, "small", "OVERLAY", true)

    -- 3. the last ten
    local tc = T.Card(f, "Last 10 fights", "Click a row to look at that fight.")
    sec.tableCard = tc
    sec.table = MakeTable(tc, {
        { title = "WHEN", w = 0.18 }, { title = "WHERE", w = 0.12 }, { title = "ENEMIES", w = 0.30 },
        { title = "LENGTH", w = 0.11, right = true }, { title = "DPS", w = 0.09, right = true },
        { title = "AGAINST USUAL", w = 0.20, right = true },
    }, 10, function(row)
        selSeq = row.seq
        Repaint()
    end)
    sec.tableEmpty = T.Text(tc, "meta", "OVERLAY", true)

    function sec.Paint(self, w)
        local scale = Scale()
        local last = LastFight()
        local shown = selSeq and FindBySeq(selSeq) or nil
        if not shown then
            selSeq = nil
            shown = last
        end
        local y = 0
        Place(card, f, 0, y, w)
        y = y - PaintFightCard(self, shown, shown == last, w) - GAP

        -- the graph
        Place(cc, f, 0, y, w)
        local cy = cc.top
        local x = self.chipsBand:Place(PAD, cy)
        Place(self.bossChip, cc, x + 12, cy)
        self.chipsBand:Refresh()
        self.bossChip:SetSelected(Get("boss", false) == true)
        cy = cy - 26
        self.chipsPlace:Place(PAD, cy)
        self.chipsPlace:Refresh()
        cy = cy - 26
        self.chipsScale:Place(PAD, cy)
        self.chipsScale:Refresh()
        cy = cy - 30
        local chart = self.chart
        if chart.w ~= w - 20 then chart:Resize(w - 20, 200) end
        chart:ClearAllPoints()
        chart:SetPoint("TOPLEFT", cc, "TOPLEFT", 10, cy)
        local rows = H.Rows("f")
        local newest = rows[#rows]
        local band, place, boss = Filters()
        local info
        local sig = Sig(#rows, newest and newest.seq, newest and newest.rev, scale.key, band, place, boss, shown, w)
        SetChart(chart, sig, function()
            local spec
            spec, info = FightSpec(shown, scale)
            self.info = info
            return spec
        end)
        info = info or self.info or { shown = 0, comparable = 0 }
        cy = cy - 200 - 4
        local words = {}
        if info.shown > 0 then
            if info.comparable < 5 then
                words[#words + 1] = T.Hex("text", ("%d of 5 fights needed before a median line is drawn."):format(info.comparable))
            else
                words[#words + 1] = ("Dots are fights (with many, one dot stands for several). The line is the median for each %s, the shaded part the middle half."):format(scale.each)
            end
            if scale.words then
                words[#words + 1] = ("The graph covers %s up to %s."):format(scale.words, WhenText(info.newest))
            end
            if info.marked then
                local ok, u = pcall(F.Usual, shown)
                if ok and type(u) == "table" and u.usual then
                    words[#words + 1] = ("The pale dot is the fight shown above; the dashed line is your usual for %s."):format(u.label or "fights like it")
                else
                    words[#words + 1] = "The pale dot is the fight shown above."
                end
            elseif shown then
                words[#words + 1] = "The fight shown above is outside this view."
            end
            words[#words + 1] = "More enemies, a longer fight or a better group can raise damage without better play."
        end
        cy = cy - Para(self.caption, cc, PAD, cy, w - 2 * PAD, table.concat(words, " ")) - 10
        cc:SetHeight(-cy)
        y = y + cy - GAP

        -- the table: newest first
        Place(tc, f, 0, y, w)
        local list = {}
        for i = #rows, 1, -1 do
            if F.Listable(rows[i]) then
                list[#list + 1] = rows[i]
                if #list >= 10 then break end
            end
        end
        local tbl = self.table
        for i = 1, tbl.n do
            local row, b = list[i], tbl.rows[i]
            b.data = row
            if row then
                local dps = F.DPS(row)
                local name = MainName(row)
                local count = CountOf(row)
                b.cells[1]:SetText(WhenText(row.at))
                b.cells[2]:SetText(PLACE[row.place] or T.Hex("text2", "not noted"))
                b.cells[3]:SetText((name and count) and (name .. " (" .. count .. ")") or name or count or T.Hex("text2", "not noted"))
                b.cells[4]:SetText(row.combat_s and Clock(row.combat_s) or T.Hex("text2", "?"))
                -- a fight the meter only partly covered has no exact figure
                local loose = (row.flags or ""):find("t", 1, true)
                b.cells[5]:SetText(dps and (loose and T.Hex("text2", "about " .. Commas(dps)) or Commas(dps)) or T.Hex("text2", "?"))
                b.cells[6]:SetText(UsualShort(row))
                b.mark:SetShown(row == shown)
            end
        end
        local th = tbl:Place(PAD, tc.top, w - 2 * PAD, #list)
        if #list == 0 then
            th = Para(self.tableEmpty, tc, PAD, tc.top, w - 2 * PAD, "No fights recorded yet. Fights of 8 seconds or more are listed here.")
        else
            self.tableEmpty:Hide()
        end
        tc:SetHeight(-tc.top + th + 12)
        y = y - (-tc.top + th + 12)
        return -y
    end
end

-------------------------------------------------------------------------------
-- Gold
-------------------------------------------------------------------------------
local function GoalInfo()
    local ok, goal = pcall(function() return ns.GoldData.Goal() end)
    if ok and type(goal) == "table" and type(goal.gold) == "number" and goal.gold > 0 then return goal end
    return nil
end

-- the graph of gold held; minDay nil = everything
local function GoldSpec(minDay)
    local pts, shade, top = {}, {}, 0
    for _, r in ipairs(H.Rows("m")) do
        if r.day and (not minDay or r.day >= minDay) then
            local y = r.close and r.close / 10000 or nil
            local tip
            if r.open and r.close then tip = "That day: " .. Coins(r.close - r.open, true) end
            pts[#pts + 1] = { x = r.day, y = y, tip = tip }
            if y and y > top then top = y end
            if r.min and r.max and r.max > r.min then shade[#shade + 1] = { r.day, r.min / 10000, r.max / 10000 } end
        end
    end
    local spec = {
        series = { { name = "Gold", style = "step", color = C.teal, points = pts, band = shade } },
        xFormat = DayText, yFormat = GoldAxis,
        empty = "Gold is noted once a day; come back tomorrow for a line.",
    }
    -- a goal far above what you hold would squash the line flat: then it is
    -- said in words instead
    local goal = GoalInfo()
    local far = false
    if goal and #pts > 0 then
        if goal.gold <= max(top * 3, top + 200) then
            spec.marks = { { y = goal.gold, label = "Goal", color = C.gold } }
        else
            far = true
        end
    end
    return spec, #pts, goal, far
end

local function GoldLine()
    local rows = H.Rows("m")
    local last = rows[#rows]
    if not last or not last.close then return nil end
    local today = H.Day()
    local parts = {}
    if last.day == today and last.open then
        parts[#parts + 1] = "Today " .. Gain(last.close - last.open)
    end
    local ref
    for i = #rows, 1, -1 do
        if rows[i].day and rows[i].day <= today - 7 and rows[i].close then ref = rows[i] break end
    end
    if ref then
        parts[#parts + 1] = (#parts > 0 and "this week " or "This week ") .. Gain(last.close - ref.close)
    elseif rows[1] and rows[1].open and rows[1].day and (#rows > 1) then
        parts[#parts + 1] = ((#parts > 0 and "since %s " or "Since %s "):format(DayText(rows[1].day))) .. Gain(last.close - rows[1].open)
    end
    if #parts == 0 then return nil end
    return table.concat(parts, ", ") .. "."
end

local function GoldSig(range)
    local rows = H.Rows("m")
    local last = rows[#rows]
    local goal = GoalInfo()
    return Sig(#rows, last and last.day, last and last.close, last and last.min, last and last.max, range, H.Day(), goal and goal.gold)
end

function builders.gold(sec)
    local f = sec.frame
    local card = T.Card(f, "Gold held")
    sec.card = card
    sec.chart = Charts.New(card, 400, 210)
    sec.line = T.Text(card, "body", "OVERLAY", true)
    sec.caption = T.Text(card, "small", "OVERLAY", true)

    function sec.Paint(self, w)
        local range = Range()
        Place(card, f, 0, 0, w)
        card.meta:SetText(range.days and ("the last " .. range.label) or "everything on record")
        local cy = card.top
        local chart = self.chart
        if chart.w ~= w - 20 then chart:Resize(w - 20, 210) end
        chart:ClearAllPoints()
        chart:SetPoint("TOPLEFT", card, "TOPLEFT", 10, cy)
        local minDay = range.days and (H.Day() - range.days + 1) or nil
        SetChart(chart, Sig(GoldSig(range.key), w), function()
            local spec, n, goal, far = GoldSpec(minDay)
            self.n, self.goal, self.far = n, goal, far
            return spec
        end)
        cy = cy - 210 - 6
        local n = self.n or 0
        local line = GoldLine()
        if n == 1 then
            line = (line and (line .. " ") or "") .. T.Hex("text2", "Gold is noted once a day; come back tomorrow for a line.")
        elseif n == 0 and H.Count("m") > 0 then
            line = T.Hex("text2", "No gold was noted in " .. RangeWords(range) .. ". Pick a longer range.")
        end
        local lh = Para(self.line, card, PAD, cy, w - 2 * PAD, line)
        cy = cy - lh - (lh > 0 and 6 or 0)
        local words = {}
        if n > 0 then
            words[#words + 1] = "Each step is the gold you held when you were last seen that day. The shaded part is that day's lowest and highest."
            if self.goal and self.far then
                words[#words + 1] = ("Your goal of %sg%s is far above this graph, so it is not drawn."):format(
                    Commas(self.goal.gold), self.goal.name and (" for " .. self.goal.name) or "")
            elseif self.goal then
                words[#words + 1] = ("The dashed line is your goal: %sg%s."):format(
                    Commas(self.goal.gold), self.goal.name and (" for " .. self.goal.name) or "")
            end
        end
        cy = cy - Para(self.caption, card, PAD, cy, w - 2 * PAD, table.concat(words, " ")) - 10
        card:SetHeight(-cy)
        return -cy
    end
end

-------------------------------------------------------------------------------
-- Gear
-------------------------------------------------------------------------------
local SLOT = { "Head", "Neck", "Shoulder", "Shirt", "Chest", "Waist", "Legs", "Feet", "Wrist", "Hands",
    "Ring 1", "Ring 2", "Trinket 1", "Trinket 2", "Back", "Main hand", "Off hand", "Ranged", "Tabard" }

local function PresetLabel(key)
    local info = ns.GearPresets and ns.GearPresets.info and ns.GearPresets.info[key]
    return info and info.label or (key and tostring(key)) or nil
end

-- The preset's weighted value of a gear note. The stored row has a `score`
-- field that the recorder does not fill yet, so this is worked out from the
-- stats noted with the gear: spell power, plus crit, hit and intellect turned
-- into spell power by the preset's weights. nil when a part is not known.
local function GearValue(row)
    if type(row.score) == "number" then return row.score end
    local info = ns.GearPresets and ns.GearPresets.info and ns.GearPresets.info[row.preset or ""]
    local w = info and info.weights
    if not (w and row.sp and row.crit and row.int) then return nil end
    local hit, cap = row.hit or 0, info.hit or 0
    return row.sp * (w.sp or 1) + row.crit * (w.crit or 0) + row.int * (w.int or 0)
        + min(hit, cap) * (w.hitBelow or 0) + max(0, hit - cap) * (w.hitAbove or 0)
end

-- what changed against the note before, worked out when the mouse asks
local GearTip = { __index = function(t, k)
    if k ~= "tip" then return nil end
    local text = ""
    pcall(function()
        local row, prev = rawget(t, "row"), rawget(t, "prev")
        if not row then return end
        if not prev then
            text = "First gear note."
            return
        end
        local was = {}
        for _, e in ipairs(H.Items(prev.items)) do if e[1] then was[e[1]] = e[2] end end
        local out = {}
        for _, e in ipairs(H.Items(row.items)) do
            if e[1] and e[2] and was[e[1]] ~= e[2] and #out < 4 then
                out[#out + 1] = (SLOT[e[1]] or ("Slot " .. e[1])) .. ": " .. ItemName(e[2])
            end
        end
        text = #out > 0 and ("Changed: " .. table.concat(out, ", ")) or "Same pieces; an enchant or the preset changed."
    end)
    rawset(t, "tip", text)
    return text
end }

-- one step line from the gear notes. value(row) gives y. The level held at
-- the start of the range and the level held now are added, so a line that
-- has not changed for weeks still reads as a line.
local function GearSpec(since, value, name, color, breakOnPreset)
    local rows = H.Rows("g")
    local pts, known = {}, 0
    local carried, prev, lastY, lastRow
    for _, r in ipairs(rows) do
        if r.at then
            local y = value(r)
            if since and r.at < since then
                carried = r
            else
                if carried then
                    local cy = value(carried)
                    if cy then
                        pts[#pts + 1] = { x = since, y = cy, tip = "Unchanged since " .. DateOf(carried.at) .. "." }
                        known = known + 1
                    end
                    prev, carried = carried, nil
                end
                -- another preset or other rules: the two parts cannot be compared
                if breakOnPreset and prev and (prev.preset ~= r.preset or prev.rules_ver ~= r.rules_ver) then
                    pts[#pts + 1] = { x = r.at - 1 }
                end
                pts[#pts + 1] = setmetatable({ x = r.at, y = y, row = r, prev = prev }, GearTip)
                if y then known = known + 1 end
                prev = r
            end
            lastY, lastRow = y, r
        end
    end
    if carried then
        -- nothing changed inside the range: the level held all through it
        local cy = value(carried)
        if cy then
            pts[#pts + 1] = { x = since, y = cy, tip = "Unchanged since " .. DateOf(carried.at) .. "." }
            known = known + 1
        end
    end
    local now = time()
    if lastY and lastRow and now - lastRow.at > 3600 then
        pts[#pts + 1] = { x = now, y = lastY, tip = "Now. Unchanged since " .. DateOf(lastRow.at) .. "." }
    end
    return {
        series = { { name = name, style = "step", color = color, points = pts } },
        xFormat = DateOf,
        yFormat = function(y) return y == floor(y) and ("%d"):format(y) or ("%.1f"):format(y) end,
        empty = #rows == 0 and "No gear noted yet. It is noted shortly after you log in, and again when you change a piece."
            or "Not known for the gear notes so far.",
    }, known
end

local function GearSig(range)
    local rows = H.Rows("g")
    local last = rows[#rows]
    return Sig(#rows, last and last.seq, last and last.at, last and last.ilvl_eq, range, floor(time() / 3600))
end

function builders.gear(sec)
    local f = sec.frame
    local c1 = T.Card(f, "Equipped item level")
    local c2 = T.Card(f, "Gear value")
    sec.c1, sec.c2 = c1, c2
    sec.chart1, sec.chart2 = Charts.New(c1, 400, 170), Charts.New(c2, 400, 170)
    sec.line1 = T.Text(c1, "body", "OVERLAY", true)
    sec.cap1 = T.Text(c1, "small", "OVERLAY", true)
    sec.cap2 = T.Text(c2, "small", "OVERLAY", true)

    function sec.Paint(self, w)
        local range = Range()
        local since = range.days and (time() - range.days * DAY) or nil
        local rows = H.Rows("g")
        local last = rows[#rows]
        local sig = Sig(GearSig(range.key), w)
        local meta = range.days and ("the last " .. range.label) or "everything on record"

        Place(c1, f, 0, 0, w)
        c1.meta:SetText(meta)
        local cy = c1.top
        if self.chart1.w ~= w - 20 then self.chart1:Resize(w - 20, 170) end
        self.chart1:ClearAllPoints()
        self.chart1:SetPoint("TOPLEFT", c1, "TOPLEFT", 10, cy)
        SetChart(self.chart1, sig, function()
            local spec
            spec, self.known1 = GearSpec(since, function(r) return r.ilvl_eq end, "Item level", C.teal, false)
            return spec
        end)
        cy = cy - 170 - 6
        local line
        if last then
            local bits = {}
            if last.ilvl_eq then bits[#bits + 1] = ("Item level %.1f now."):format(last.ilvl_eq) end
            if last.rated and last.rated > 0 and last.bis and last.near then
                bits[#bits + 1] = ("Best piece in %d and near best in %d of %d rated slots."):format(last.bis, last.near, last.rated)
            end
            if #rows == 1 then bits[#bits + 1] = T.Hex("text2", "One gear note so far. The line moves when you change a piece.") end
            line = table.concat(bits, " ")
        end
        local lh = Para(self.line1, c1, PAD, cy, w - 2 * PAD, line)
        cy = cy - lh - (lh > 0 and 6 or 0)
        cy = cy - Para(self.cap1, c1, PAD, cy, w - 2 * PAD, last
            and "The average level of what you wear, noted when a piece changes. Move the mouse over a step to see what changed." or nil) - 10
        c1:SetHeight(-cy)
        local y = cy - GAP

        Place(c2, f, 0, y, w)
        local preset = last and PresetLabel(last.preset)
        c2.title:SetText(preset and ("Gear value, " .. preset .. " preset") or "Gear value")
        c2.meta:SetText(meta)
        cy = c2.top
        if self.chart2.w ~= w - 20 then self.chart2:Resize(w - 20, 170) end
        self.chart2:ClearAllPoints()
        self.chart2:SetPoint("TOPLEFT", c2, "TOPLEFT", 10, cy)
        SetChart(self.chart2, sig, function()
            local spec
            spec, self.known2 = GearSpec(since, GearValue, "Value", C.gold, true)
            if #rows == 0 then
                spec.empty = "This fills in with the first gear note."
            else
                spec.empty = "The value needs your spell power, crit and intellect at the time. They were not readable for the gear notes so far."
            end
            return spec
        end)
        cy = cy - 170 - 6
        cy = cy - Para(self.cap2, c2, PAD, cy, w - 2 * PAD, last and
            ("Spell power, with crit, hit and intellect turned into spell power by the preset's weights. "
            .. "It is worked out from your stats at the moment the gear was noted, so a buff you had then is counted. "
            .. "The line breaks where the preset or its rules changed. This is a separate scale from item level.") or nil) - 10
        c2:SetHeight(-cy)
        return -(y + cy)
    end
end

-------------------------------------------------------------------------------
-- Crafts and prices
-------------------------------------------------------------------------------
local function Watched()
    local ok, list = pcall(H.Watched)
    return ok and type(list) == "table" and list or {}
end

-- the item whose price is shown: the saved one while it is still watched,
-- else the first watched item that has a price, else the first
local function PickedItem(list)
    local want = tonumber(Get("item", 0))
    local first
    for _, id in ipairs(list) do
        if id == want then return id end
        if not first and H.Count("p", id) > 0 then first = id end
    end
    return first or list[1]
end

local function LastPrice(id)
    local rows = H.Rows("p", id)
    for i = #rows, 1, -1 do
        if rows[i].last then return rows[i].last, rows[i].day end
    end
    return nil
end

local function PriceSpec(id, minDay)
    local series, n = {}, 0
    local ok, craft = pcall(H.CraftSeries, id)
    craft = ok and type(craft) == "table" and craft or {}
    local sale, cost = {}, {}
    for _, e in ipairs(craft) do
        if e.day and (not minDay or e.day >= minDay) then
            local tip = e.stale and "A material price was a few days old." or nil
            sale[#sale + 1] = { x = e.day, y = e.sale_net and e.sale_net / 10000 or nil, tip = tip }
            cost[#cost + 1] = { x = e.day, y = e.cost and e.cost / 10000 or nil, tip = tip }
        end
    end
    local crafted = #sale > 0
    if crafted then
        -- something you can make: what one craft sells for and what it costs
        series[1] = { name = "Sale after cut", style = "line", color = C.teal, points = sale }
        series[2] = { name = "Materials", style = "line", color = C.clay, points = cost }
        local made = {}
        for _, r in ipairs(H.Rows("c")) do
            local day = r.at and H.Day(r.at)
            if r.item == id and day and (not minDay or day >= minDay) and r.sale_net and (r.times or 0) > 0 then
                made[#made + 1] = { x = day, y = r.sale_net / r.times / 10000,
                    tip = ("You crafted it %s."):format(r.times == 1 and "once" or (r.times .. " times")) }
            end
        end
        if #made > 0 then series[3] = { name = "You crafted", style = "dots", color = C.cream, points = made } end
        n = #sale
    else
        local pts, shade = {}, {}
        for _, r in ipairs(H.Rows("p", id)) do
            if r.day and (not minDay or r.day >= minDay) then
                pts[#pts + 1] = { x = r.day, y = r.last and r.last / 10000 or nil,
                    tip = r.qty and (Commas(r.qty) .. " listed") or nil }
                if r.low and r.high and r.high > r.low then shade[#shade + 1] = { r.day, r.low / 10000, r.high / 10000 } end
            end
        end
        series[1] = { name = "Price", style = "line", color = C.teal, points = pts, band = shade }
        n = #pts
    end
    return {
        series = series, xFormat = DayText, yFormat = GoldAxis, gapBreak = 7,
        empty = H.Count("p", id) > 0 and "No price was seen in this range. Pick a longer one."
            or "No price seen for this item yet. Scan the auction house with Forever Guide or Auctionator.",
    }, n, crafted
end

-- crafts in the range, added up per item; today's figure is asked once per item
local function CraftTable(since)
    local by, order = {}, {}
    for _, r in ipairs(H.Rows("c")) do
        if r.at and (not since or r.at >= since) then
            local key = r.item or ("r" .. tostring(r.recipe))
            local a = by[key]
            if not a then
                a = { item = r.item, recipe = r.recipe, times = 0, qty = 0, was = 0, wasKnown = 0, rows = 0, rough = false }
                by[key] = a
                order[#order + 1] = a
            end
            local times = r.times or 1
            a.rows = a.rows + 1
            a.times = a.times + times
            a.qty = a.qty + (r.qty or times)
            if r.sale_net and r.cost then
                a.was = a.was + (r.sale_net - r.cost)
                a.wasKnown = a.wasKnown + 1
            end
            if (r.flags or ""):find("[es]") then a.rough = true end
        end
    end
    for _, a in ipairs(order) do
        local ok, _, today, money = pcall(H.CraftProfit, { recipe = a.recipe, item = a.item, times = a.times, qty = a.qty })
        if ok then
            a.today = today
            if type(money) == "table" and money.stale then a.rough = true end
        end
        if a.item then
            a.name = ItemName(a.item)
        else
            local rec = a.recipe and H.Get("r", a.recipe)
            a.name = rec and rec.name or "Unknown craft"
        end
    end
    table.sort(order, function(a, b)
        if a.times ~= b.times then return a.times > b.times end
        return tostring(a.name) < tostring(b.name)
    end)
    return order
end

function builders.crafts(sec)
    local f = sec.frame
    local MAXROWS = 8

    -- 1. prices
    local pc = T.Card(f, "Prices of watched items")
    sec.priceCard = pc
    local function Step(by)
        local list = Watched()
        if #list == 0 then return end
        local cur, at = PickedItem(list), 1
        for i, id in ipairs(list) do if id == cur then at = i end end
        at = (at - 1 + by) % #list + 1
        Put("item", list[at])
        Repaint()
    end
    sec.prev = T.Button(pc, "<", "secondary", 26, function() Step(-1) end, 24)
    sec.next = T.Button(pc, ">", "secondary", 26, function() Step(1) end, 24)
    T.Tip(sec.prev, "Previous item")
    T.Tip(sec.next, "Next item")
    local menuPage = 0
    sec.pick = T.Button(pc, "Pick an item", "secondary", 240, function(self)
        local window = ns.Guide and ns.Guide.frame
        if not (window and T.Menu) then
            Step(1)
            return
        end
        local list = Watched()
        local cur = PickedItem(list)
        for i, id in ipairs(list) do if id == cur then menuPage = floor((i - 1) / 10) end end
        -- ten to a list, so it never grows taller than the window
        T.Menu(window, self, "Watched items", function()
            local out = {}
            if menuPage * 10 >= #list then menuPage = 0 end
            for i = menuPage * 10 + 1, min(#list, menuPage * 10 + 10) do
                local id = list[i]
                local price, day = LastPrice(id)
                local icon
                if C_Item and C_Item.GetItemIconByID then
                    local ok, tex = pcall(C_Item.GetItemIconByID, id)
                    icon = ok and tex or nil
                end
                out[#out + 1] = { icon = icon, text = ItemName(id), on = id == cur,
                    right = price and Coins(price) or "no price yet",
                    sub = day and ("last seen " .. DayText(day)) or nil,
                    pick = function()
                        Put("item", id)
                        Repaint()
                    end }
            end
            if #list > 10 then
                out[#out + 1] = { icon = "INV_Misc_Note_01", text = "More items", keep = true,
                    right = ("%d to %d of %d"):format(menuPage * 10 + 1, min(#list, menuPage * 10 + 10), #list),
                    pick = function() menuPage = menuPage + 1 end }
            end
            return out
        end, 340)
    end, 24)
    T.Tip(sec.pick, "Watched items", "Prices are kept for your gold goal, the materials and products of your crafts, and items you pinned. "
        .. "A price is stored only on a day an auction scan saw it.")
    sec.pickInfo = T.Text(pc, "meta")
    sec.chart = Charts.New(pc, 400, 190)
    sec.priceCap = T.Text(pc, "small", "OVERLAY", true)

    -- 2. what the crafts earned
    local cc = T.Card(f, "Craft profit")
    sec.craftCard = cc
    sec.craftIntro = T.Text(cc, "meta", "OVERLAY", true)
    sec.table = MakeTable(cc, {
        { title = "ITEM", w = 0.38 }, { title = "TIMES CRAFTED", w = 0.18, right = true },
        { title = "PROFIT THEN", w = 0.20, right = true }, { title = "AT TODAY'S PRICE", w = 0.24, right = true },
    }, MAXROWS)
    sec.craftFoot = T.Text(cc, "small", "OVERLAY", true)

    function sec.Paint(self, w)
        local range = Range()
        local inner = w - 2 * PAD
        local minDay = range.days and (H.Day() - range.days + 1) or nil
        local since = range.days and (time() - range.days * DAY) or nil
        local meta = range.days and ("the last " .. range.label) or "everything on record"

        Place(pc, f, 0, 0, w)
        pc.meta:SetText(meta)
        local cy = pc.top
        local list = Watched()
        local id = PickedItem(list)
        local chart = self.chart
        if chart.w ~= w - 20 then chart:Resize(w - 20, 190) end
        local has = id ~= nil
        self.prev:SetShown(has) self.next:SetShown(has) self.pick:SetShown(has) self.pickInfo:SetShown(has)
        if has then
            local at = 1
            for i, v in ipairs(list) do if v == id then at = i end end
            Place(self.prev, pc, PAD, cy)
            Place(self.pick, pc, PAD + 30, cy)
            Place(self.next, pc, PAD + 30 + 240 + 4, cy)
            self.pick:SetText(ItemName(id))
            local price, day = LastPrice(id)
            self.pickInfo:ClearAllPoints()
            self.pickInfo:SetPoint("LEFT", self.next, "RIGHT", 10, 0)
            self.pickInfo:SetText(("%d of %d"):format(at, #list) .. (price and ("  ·  %s on %s"):format(Coins(price), DayText(day)) or ""))
            cy = cy - 30
        end
        chart:ClearAllPoints()
        chart:SetPoint("TOPLEFT", pc, "TOPLEFT", 10, cy)
        local prices = id and H.Rows("p", id) or {}
        local newest = prices[#prices]
        SetChart(chart, Sig(id, #prices, newest and newest.day, newest and newest.last, H.Count("c"), range.key, H.Day(), w), function()
            if not id then
                self.pn, self.crafted = 0, false
                return { series = {}, empty = "No items are watched yet. Your gold goal and what you craft are watched once prices are known." }
            end
            local spec
            spec, self.pn, self.crafted = PriceSpec(id, minDay)
            return spec
        end)
        cy = cy - 190 - 6
        local cap
        if (self.pn or 0) > 0 then
            if self.crafted then
                cap = "One craft: what it sells for after the 5% auction cut, and what its materials cost. The gap between the lines is the profit. "
                    .. "A day is drawn only when every price was seen within three days of it."
            else
                cap = "The price an auction scan saw that day; the shaded part is that day's lowest and highest. Days without a scan are left out, not guessed."
            end
            if self.pn == 1 then cap = "One price so far; a line needs a second day. " .. cap end
        end
        cy = cy - Para(self.priceCap, pc, PAD, cy, inner, cap) - 10
        pc:SetHeight(-cy)
        local y = cy - GAP

        Place(cc, f, 0, y, w)
        cc.meta:SetText(meta)
        cy = cc.top
        cy = cy - Para(self.craftIntro, cc, PAD, cy, inner,
            "Profit is what the product sells for, less the 5% auction cut, less the materials. "
            .. "Deposits and listings that do not sell are not counted, so this is an estimate, not a sale.") - 8
        local crafts = CraftTable(since)
        local tbl = self.table
        local shown = min(#crafts, tbl.n)
        local anyRough = false
        for i = 1, shown do
            local a, b = crafts[i], tbl.rows[i]
            if a.rough then anyRough = true end
            b.cells[1]:SetText(a.name .. (a.rough and " *" or ""))
            b.cells[2]:SetText(Commas(a.times))
            if a.wasKnown == 0 then
                b.cells[3]:SetText(T.Hex("text2", "a price was missing"))
            else
                b.cells[3]:SetText(Gain(a.was) .. (a.wasKnown < a.rows and T.Hex("text2", (" (%d of %d)"):format(a.wasKnown, a.rows)) or ""))
            end
            b.cells[4]:SetText(a.today and Gain(a.today) or T.Hex("text2", "no price today"))
        end
        local th = tbl:Place(PAD, cy, inner, shown)
        cy = cy - th
        local foot
        if #crafts == 0 then
            foot = T.Hex("text", H.Count("c") == 0 and "No crafts recorded yet. Craft something and it is listed here."
                or ("No crafts in " .. RangeWords(range) .. ". Pick a longer range."))
        else
            local bits = {}
            if #crafts > shown then bits[#bits + 1] = ("And %d more items, crafted less often."):format(#crafts - shown) end
            if anyRough then bits[#bits + 1] = "* a price was a few days old, or the craft was counted from the cast." end
            bits[#bits + 1] = "\"Profit then\" uses the prices of the day you crafted; the last column prices the same crafts today."
            foot = table.concat(bits, " ")
        end
        cy = cy - (th > 0 and 6 or 0) - Para(self.craftFoot, cc, PAD, cy - (th > 0 and 6 or 0), inner, foot) - 10
        cc:SetHeight(-cy)
        return -(y + cy)
    end
end

-------------------------------------------------------------------------------
-- Small cards for the Gold and Gear pages. One of each, moved into whichever
-- page frame asks. With fewer than two points there is no graph to draw, so
-- the card is one line of text.
-------------------------------------------------------------------------------
local bits = {}

local function BitCard(key, title, tab)
    local b = bits[key]
    if b then return b end
    b = {}
    b.card = T.Card(UIParent, title)
    b.card:Hide()
    b.open = T.Button(b.card, "Open History", "secondary", nil, function()
        Put("tab", tab)
        if ns.Guide and ns.Guide.SelectTab then ns.Guide:SelectTab("history") end
    end, 22)
    b.open:SetPoint("TOPRIGHT", -12, -7)
    T.Tip(b.open, "History", "The full graphs, with a choice of 7, 30 or 90 days or everything.")
    b.chart = Charts.New(b.card, 400, 120)
    b.text = T.Text(b.card, "meta", "OVERLAY", true)
    bits[key] = b
    return b
end

-- returns the height used including the gap, 0 when nothing was placed
local function BitPlace(key, title, tab, parent, width, y, gap, fill)
    local ok, used = pcall(function()
        local b = BitCard(key, title, tab)
        local card = b.card
        card:SetParent(parent)
        Place(card, parent, 0, y or 0, width)
        card:Show()
        b.width = width
        local h = b.height or 70
        if not InCombatLockdown() then
            h = fill(b, width)
            b.height = h
        end
        card:SetHeight(h)
        return h + (gap or 0)
    end)
    if ok and type(used) == "number" then return used end
    if not ok and ns.Diag then ns:Diag("history.bit." .. key, tostring(used)) end
    if bits[key] then bits[key].card:Hide() end
    return 0
end

local function BitFill(b, width, sig, build, words)
    local card = b.card
    local cy = card.top
    local spec, n = nil, b.n
    if b.sig ~= sig then
        spec, n = build()
        b.sig, b.n, b.spec = sig, n, spec
    end
    if (n or 0) >= 2 then
        if b.chart.w ~= width - 20 then b.chart:Resize(width - 20, 120) end
        b.chart:ClearAllPoints()
        b.chart:SetPoint("TOPLEFT", card, "TOPLEFT", 10, cy)
        b.chart:Show()
        SetChart(b.chart, sig, function() return b.spec end)
        cy = cy - 120 - 4
    else
        b.chart:Hide()
    end
    cy = cy - Para(b.text, card, PAD, cy, width - 2 * PAD, words(n or 0)) - 10
    return -cy
end

local function GoldBitFill(b, width)
    return BitFill(b, width, Sig(GoldSig("30"), width), function()
        local spec, n = GoldSpec(H.Day() - 29)
        return spec, n
    end, function(n)
        local line = GoldLine()
        if n < 2 then
            return (line and (line .. " ") or "") .. "Gold is noted once a day; come back tomorrow for a line."
        end
        return (line and (line .. " ") or "") .. T.Hex("text2", "Gold held at the end of each day, last 30 days.")
    end)
end

local function GearBitFill(b, width)
    return BitFill(b, width, Sig(GearSig("90"), width), function()
        -- a graph needs a change: one note, or the same level all through, is said in words
        local spec, known = GearSpec(time() - 90 * DAY, function(r) return r.ilvl_eq end, "Item level", C.teal, false)
        local lo, hi
        for _, p in ipairs(spec.series[1].points) do
            if p.y then
                lo, hi = min(lo or p.y, p.y), max(hi or p.y, p.y)
            end
        end
        return spec, (known >= 2 and lo ~= hi) and known or min(known, 1)
    end, function(n)
        local rows = H.Rows("g")
        local last = rows[#rows]
        local now = last and last.ilvl_eq and ("Item level %.1f now. "):format(last.ilvl_eq) or ""
        if not last then return "No gear noted yet. It is noted shortly after you log in, and again when you change a piece." end
        if n < 2 then return now .. "It has not changed since it was first noted; a line appears when it does." end
        return now .. T.Hex("text2", "Equipped item level, last 90 days.")
    end)
end

function Bits.GoldChart(parent, width, y, gap)
    return BitPlace("gold", "Gold over time", "gold", parent, width, y, gap, GoldBitFill)
end

function Bits.GearChart(parent, width, y, gap)
    return BitPlace("gear", "Item level over time", "gear", parent, width, y, gap, GearBitFill)
end

local function BitsChanged()
    for key, b in pairs(bits) do
        if b.card:IsVisible() and b.width and not InCombatLockdown() then
            local ok, h = pcall(key == "gold" and GoldBitFill or GearBitFill, b, b.width)
            -- a card that grew or shrank needs its page laid out again
            if ok and h ~= b.height and ns.Guide and ns.Guide.IsShown and ns.Guide:IsShown() then
                ns.Guide:Rebuild()
            end
        end
    end
end

-------------------------------------------------------------------------------
-- New records. Several arrive together after a fight: one repaint for all,
-- and only while something of ours is on screen.
-------------------------------------------------------------------------------
local function Changed()
    if page and not page:IsVisible() then dirty = true end
    if pending then return end
    local pageUp = page and page:IsVisible()
    local bitUp = false
    for _, b in pairs(bits) do if b.card:IsVisible() then bitUp = true end end
    if not (pageUp or bitUp) then return end
    pending = true
    C_Timer.After(0.3, function()
        pending = false
        if page and page:IsVisible() then Repaint() end
        pcall(BitsChanged)
    end)
end

H.OnChange(function() Changed() end)
F.OnReport(function() Changed() end)
