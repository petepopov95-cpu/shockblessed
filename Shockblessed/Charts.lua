-------------------------------------------------------------------------------
-- Shockblessed -- Charts.lua: the graph widget
--
-- Written for this addon; no library. Sloped lines use the game's own Line
-- objects, everything else is flat textures.
--
--   local chart = ns.Charts.New(parent, width, height)
--   chart:SetPoint(...)                 (or chart.frame:SetPoint)
--   chart:Set({
--       series = {                      -- up to 3
--           { name = "Damage", color = { r, g, b }, style = "line",   -- "line" | "step" | "dots" | "bars"
--             points = { { x = 1, y = 10, tip = "text", id = any }, ... },   -- y = nil: not known
--             band = { { x, lo, hi }, ... } },   -- shaded range; band = true shades each bucket's min..max
--       },
--       marks = { { y = 100, label = "Usual", color = { r, g, b } } },
--       xFormat = function(x) end, yFormat = function(y) end,
--       zeroBased = true,               -- the y axis starts at zero (bars always do)
--       empty = "text when there is nothing", note = "small text under the plot",
--       onClick = function(point, seriesIndex, info) end,
--       gapBreak = 3,                   -- a line or shaded range breaks over an x distance greater than this
--       xMin = 0, xMax = 10,            -- the x axis covers at least this (default: just the points)
--   })
--   chart:Resize(w, h)
--
--   local spark = ns.Charts.Spark(parent, w, h)
--   spark:Set(values, markY, color)     -- values: array of numbers, false = not known
--
-- The chart keeps the spec table it was given (it does not copy the points).
-- More than 120 points in a series are reduced to 120 x-buckets first: the
-- median for lines, dots and bars, the last value for steps. A reduced point
-- remembers how many points it stands for and their lowest and highest value.
-- onClick gets the original point (the last one in a merged bucket) and
-- info = { x, y, lo, hi, n }.
--
-- Nothing runs per frame except while the mouse is over a plot. Frames,
-- textures, lines and labels are made once and reused. In combat nothing is
-- redrawn: the chart is marked stale and drawn after the fight. A hidden chart
-- is drawn when it is next shown.
-------------------------------------------------------------------------------
local _, ns = ...

local T = ns.Theme
local C = T.C
local Charts = {}
ns.Charts = Charts

local floor, ceil, abs, max, min = math.floor, math.ceil, math.abs, math.max, math.min
local HUGE = math.huge
local Plain = ns.Plain or function(v) return v end

local MAX_BUCKETS = 120
local MAX_SERIES = 3
local FLAT = T.FLAT or "Interface\\Buttons\\WHITE8X8"

local all = {}              -- every chart and sparkline, for the redraw after combat

-------------------------------------------------------------------------------
-- Pools. A pool is an array plus n (taken this draw) and shown (taken last
-- draw); Done() hides what the last draw used and this one did not.
-------------------------------------------------------------------------------
local function Pool() return { n = 0, shown = 0 } end
local function Begin(p) p.n = 0 end
local function Done(p)
    for i = p.n + 1, p.shown do p[i]:Hide() end
    p.shown = p.n
end

-- A flat rectangle; x, y from the bottom left of the plot.
local function Rect(o, layer, sub, x, y, w, h, c, a)
    local p = o.rects
    local n = p.n + 1
    p.n = n
    local t = p[n]
    if not t then
        t = o.plot:CreateTexture(nil, "ARTWORK")
        p[n] = t
    end
    t:SetDrawLayer(layer, sub)
    t:ClearAllPoints()
    t:SetPoint("BOTTOMLEFT", o.plot, "BOTTOMLEFT", x, y)
    t:SetSize(max(1, w), max(1, h))
    t:SetColorTexture(c[1], c[2], c[3], a or 1)
    t:Show()
    return t
end

-- A dot: a square turned 45 degrees (a plain square when the client cannot turn it).
local function NewDot(parent, layer, sub)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 4)
    t:SetTexture(FLAT)
    if t.SetRotation then pcall(t.SetRotation, t, 0.7854) end
    return t
end
local function Dot(o, x, y, size, c, a)
    local p = o.dots
    local n = p.n + 1
    p.n = n
    local t = p[n]
    if not t then
        t = NewDot(o.plot)
        p[n] = t
    end
    t:ClearAllPoints()
    t:SetPoint("CENTER", o.plot, "BOTTOMLEFT", x, y)
    t:SetSize(size, size)
    t:SetVertexColor(c[1], c[2], c[3], a or 1)
    t:Show()
    return t
end

-- nil = not tried yet. false = this client has no usable Line object, so
-- sloped lines are drawn as short flat steps.
local hasLine

local function NewLine(o)
    if hasLine == false then return nil end
    local ok, l = pcall(o.plot.CreateLine, o.plot, nil, "ARTWORK", nil, 2)
    if ok and l and l.SetStartPoint and l.SetEndPoint and l.SetThickness and l.SetColorTexture then
        hasLine = true
        return l
    end
    hasLine = false
    if ns.Diag then pcall(ns.Diag, ns, "charts.noline", "No Line object on this client; graphs use short steps.") end
    return nil
end

local function Seg(o, x1, y1, x2, y2, c, a, th)
    th = th or 2
    if hasLine ~= false then
        local p = o.lines
        local l = p[p.n + 1]
        if not l then
            l = NewLine(o)
            if l then p[p.n + 1] = l end
        end
        if l then
            p.n = p.n + 1
            l:SetThickness(th)
            l:SetStartPoint("BOTTOMLEFT", o.plot, x1, y1)
            l:SetEndPoint("BOTTOMLEFT", o.plot, x2, y2)
            l:SetColorTexture(c[1], c[2], c[3], a or 1)
            l:Show()
            return
        end
    end
    -- no Line object: a staircase of small rectangles along the segment
    local dx, dy = x2 - x1, y2 - y1
    local steps = min(32, max(1, ceil(max(abs(dx), abs(dy)) / 3)))
    local sx, sy = dx / steps, dy / steps
    local w, h = max(th, abs(sx)), max(th, abs(sy))
    for k = 0, steps - 1 do
        local ax, ay = x1 + sx * k, y1 + sy * k
        Rect(o, "ARTWORK", 2, min(ax, ax + sx), min(ay, ay + sy) - th / 2, w, h, c, a)
    end
end

local function Label(o, text, c, kind)
    local p = o.labels
    local n = p.n + 1
    p.n = n
    local fs = p[n]
    if not fs then
        fs = T.Text(o.frame, kind or "small")
        p[n] = fs
    end
    fs:ClearAllPoints()
    fs:SetText(text)
    fs:SetTextColor(c[1], c[2], c[3])
    fs:Show()
    return fs
end

-------------------------------------------------------------------------------
-- Numbers
-------------------------------------------------------------------------------
local LOG10 = math.log(10)

-- a step of 1, 2 or 5 times a power of ten, not smaller than raw
local function NiceStep(raw)
    if not (raw > 0) or raw == HUGE then return 1 end
    local mag = 10 ^ floor(math.log(raw) / LOG10)
    local f = raw / mag
    if f <= 1.0001 then return mag end
    if f <= 2.0001 then return 2 * mag end
    if f <= 5.0001 then return 5 * mag end
    return 10 * mag
end

-- rounded axis limits around lo..hi and the step between grid lines
local function NiceRange(lo, hi)
    if hi < lo then lo, hi = hi, lo end
    if hi == lo then
        -- every value is the same: open a little room around it
        local d = abs(lo) * 0.1
        if d == 0 then d = 1 end
        lo, hi = lo - d, hi + d
    end
    local step = NiceStep((hi - lo) / 4)
    local nlo = floor(lo / step + 1e-9) * step
    local nhi = ceil(hi / step - 1e-9) * step
    if nhi <= nlo then nhi = nlo + step end
    return nlo, nhi, step
end

local function DefaultY(v, step)
    local a = abs(v)
    local s
    if a >= 1e6 then s = ("%.1fm"):format(v / 1e6)
    elseif a >= 1e4 then s = ("%.0fk"):format(v / 1e3)
    elseif a >= 1e3 then s = ("%.1fk"):format(v / 1e3)
    elseif (step or 1) >= 1 or v == floor(v) then return ("%d"):format(floor(v + 0.5))
    else
        -- as many decimals as the grid step needs (0.5 -> 1, 0.005 -> 3)
        local d = max(1, min(4, ceil(-math.log(step) / LOG10 - 1e-6)))
        return ("%." .. d .. "f"):format(v)
    end
    return (s:gsub("%.0([km])$", "%1"))
end
local function DefaultX(v)
    if v == floor(v) then return ("%d"):format(v) end
    return ("%.1f"):format(v)
end

-- A caller's format function must never break a draw or a hover.
local function Fmt(f, v, fallback, step)
    if f then
        local ok, s = pcall(f, v)
        if ok and s ~= nil then return tostring(s) end
    end
    return fallback(v, step)
end

-- a plain, finite number, or nil
local function Num(v)
    v = Plain(v)
    if type(v) ~= "number" or v ~= v or v == HUGE or v == -HUGE then return nil end
    return v
end

local function ByX(a, b) return a.x < b.x end
local function ByPy(a, b) return a.py < b.py end

local function Trim(t, n)
    for i = #t, n + 1, -1 do t[i] = nil end
end

local function Median(ys, k)
    Trim(ys, k)
    table.sort(ys)
    if k % 2 == 1 then return ys[(k + 1) / 2] end
    return (ys[k / 2] + ys[k / 2 + 1]) / 2
end

-------------------------------------------------------------------------------
-- Reducing a series to records. Records are reused between draws.
--   rec = { x, y (nil = not known), lo, hi, n (points it stands for), src, px, py }
-------------------------------------------------------------------------------
local sortBuf, ysBuf = {}, {}

local function Rec(list, i)
    local r = list[i]
    if not r then
        r = {}
        list[i] = r
    end
    return r
end

-- points in x order; the caller's table when it is already ordered
local function Ordered(points)
    local n, sorted, last = 0, true, -HUGE
    for i = 1, #points do
        local p = points[i]
        local x = type(p) == "table" and Num(p.x)
        if x then
            n = n + 1
            if x < last then sorted = false end
            last = x
        else
            sorted = false          -- a hole: use the cleaned copy
        end
    end
    if sorted then return points, n end
    local k = 0
    for i = 1, #points do
        local p = points[i]
        if type(p) == "table" and Num(p.x) then
            k = k + 1
            sortBuf[k] = p
        end
    end
    Trim(sortBuf, k)
    table.sort(sortBuf, ByX)
    return sortBuf, k
end

local function Reduce(list, points, style, xmin, xmax)
    local pts, n = Ordered(points)
    local out = 0
    if n <= MAX_BUCKETS then
        for i = 1, n do
            local p = pts[i]
            local y = Num(p.y)
            out = out + 1
            local r = Rec(list, out)
            r.x, r.y, r.lo, r.hi, r.n, r.src = p.x, y, y, y, y and 1 or 0, p
        end
        return out
    end
    local bw = (xmax - xmin) / MAX_BUCKETS
    local i = 1
    while i <= n do
        local b = bw > 0 and min(MAX_BUCKETS - 1, floor((pts[i].x - xmin) / bw)) or 0
        local k, lo, hi, sumx, lastP, lastAny = 0, HUGE, -HUGE, 0, nil, nil
        while i <= n do
            local p = pts[i]
            if (bw > 0 and min(MAX_BUCKETS - 1, floor((p.x - xmin) / bw)) or 0) ~= b then break end
            local y = Num(p.y)
            if y then
                k = k + 1
                ysBuf[k] = y
                if y < lo then lo = y end
                if y > hi then hi = y end
                sumx = sumx + p.x
                lastP = p
            end
            lastAny = p
            i = i + 1
        end
        out = out + 1
        local r = Rec(list, out)
        if k == 0 then
            r.x, r.y, r.lo, r.hi, r.n, r.src = lastAny.x, nil, nil, nil, 0, lastAny
        elseif style == "step" then
            r.x, r.y, r.lo, r.hi, r.n, r.src = lastP.x, Num(lastP.y), lo, hi, k, lastP
        else
            r.x, r.y, r.lo, r.hi, r.n, r.src = sumx / k, Median(ysBuf, k), lo, hi, k, lastP
        end
    end
    return out
end

-- an explicit band { {x, lo, hi}, ... } to at most 120 columns
local function ReduceBand(list, band, xmin, xmax)
    local n = #band
    local bw = (xmax - xmin) / MAX_BUCKETS
    local merge = n > MAX_BUCKETS and bw > 0
    local out, lastB = 0, nil
    for i = 1, n do
        local e = band[i]
        local x = type(e) == "table" and Num(e.x or e[1])
        local lo = x and Num(e.lo or e[2])
        local hi = x and Num(e.hi or e[3])
        if x and lo and hi then
            if hi < lo then lo, hi = hi, lo end
            local b = merge and min(MAX_BUCKETS - 1, floor((x - xmin) / bw)) or i
            if b == lastB and out > 0 then
                local r = list[out]
                r.x = x
                if lo < r.lo then r.lo = lo end
                if hi > r.hi then r.hi = hi end
            else
                out = out + 1
                local r = Rec(list, out)
                r.x, r.lo, r.hi = x, lo, hi
                lastB = b
            end
        end
    end
    return out
end

-------------------------------------------------------------------------------
-- The chart
-------------------------------------------------------------------------------
local Chart = {}
Chart.__index = Chart

local DEFAULT_COLORS = { C.teal, C.gold, C.clay }

local function HoverHide(c)
    c.hkey = nil
    c.hi, c.hs = nil, nil
    c.guide:Hide()
    c.ringOut:Hide()
    c.ringIn:Hide()
    if GameTooltip:IsOwned(c.hover) then GameTooltip:Hide() end
end

local function HoverShow(c, i, s)
    local spec = c.spec
    local px = c.hx[i]
    c.guide:ClearAllPoints()
    c.guide:SetPoint("BOTTOMLEFT", c.plot, "BOTTOMLEFT", floor(px), 0)
    c.guide:SetHeight(max(1, c.plotH))
    c.guide:Show()
    local py = c.plotH / 2
    local rec = s > 0 and c.hr[s][i]
    if rec and rec.y then
        py = rec.py
        local col = c.colors[s]
        c.ringOut:ClearAllPoints()
        c.ringOut:SetPoint("CENTER", c.plot, "BOTTOMLEFT", rec.px, rec.py)
        c.ringOut:SetVertexColor(col[1], col[2], col[3], 1)
        c.ringIn:ClearAllPoints()
        c.ringIn:SetPoint("CENTER", c.plot, "BOTTOMLEFT", rec.px, rec.py)
        c.ringOut:Show()
        c.ringIn:Show()
    else
        c.ringOut:Hide()
        c.ringIn:Hide()
    end

    local tt = GameTooltip
    tt:SetOwner(c.hover, "ANCHOR_NONE")
    tt:ClearAllPoints()
    if px < c.plotW / 2 then
        tt:SetPoint("BOTTOMLEFT", c.plot, "BOTTOMLEFT", px + 14, py + 10)
    else
        tt:SetPoint("BOTTOMRIGHT", c.plot, "BOTTOMLEFT", px - 14, py + 10)
    end
    tt:SetText(Fmt(spec.xFormat, c.hv[i], DefaultX), C.heading[1], C.heading[2], C.heading[3])
    for k = 1, c.ns do
        local r = c.hr[k][i]
        if r then
            local col = c.colors[k]
            local name = c.names[k] or "Value"
            if r.y then
                tt:AddDoubleLine(name, Fmt(spec.yFormat, r.y, DefaultY, c.ystep), col[1], col[2], col[3], 1, 1, 1)
                if r.n > 1 then
                    tt:AddLine(("%d records here, from %s to %s"):format(r.n,
                        Fmt(spec.yFormat, r.lo, DefaultY, c.ystep), Fmt(spec.yFormat, r.hi, DefaultY, c.ystep)),
                        C.text2[1], C.text2[2], C.text2[3])
                elseif r.src and type(r.src.tip) == "string" then
                    tt:AddLine(r.src.tip, C.text[1], C.text[2], C.text[3], true)
                end
            else
                tt:AddDoubleLine(name, "not known", col[1], col[2], col[3], C.text2[1], C.text2[2], C.text2[3])
            end
        end
    end
    local marks = spec.marks
    if type(marks) == "table" then
        for _, m in ipairs(marks) do
            local y = type(m) == "table" and Num(m.y)
            if y then
                local col = m.color or C.gold
                tt:AddDoubleLine(m.label or "Mark", Fmt(spec.yFormat, y, DefaultY, c.ystep),
                    col[1], col[2], col[3], C.text2[1], C.text2[2], C.text2[3])
            end
        end
    end
    if spec.onClick and rec and rec.y then
        tt:AddLine("Click to open.", C.tealL[1], C.tealL[2], C.tealL[3])
    end
    tt:Show()
end

-- Runs only while the mouse is over the plot. No tables, no strings: it finds
-- the nearest x by binary search and does the rest only when that changes.
local function HoverUpdate(self)
    local c = self.chart
    local n = c.hn
    if n == 0 then return end
    local left, bottom = self:GetLeft(), self:GetBottom()
    if not left or not bottom then return end
    local scale = self:GetEffectiveScale() or 1
    if scale == 0 then scale = 1 end
    local cx, cy = GetCursorPosition()
    local x, y = cx / scale - left, cy / scale - bottom
    local hx = c.hx
    local lo, hi = 1, n
    while lo < hi do
        local mid = floor((lo + hi) / 2)
        if hx[mid] < x then lo = mid + 1 else hi = mid end
    end
    if lo > 1 and x - hx[lo - 1] <= hx[lo] - x then lo = lo - 1 end
    -- of the series with a value here, the one closest to the mouse
    local s, best = 0, HUGE
    for k = 1, c.ns do
        local r = c.hr[k][lo]
        if r and r.y then
            local d = abs(r.py - y)
            if d < best then s, best = k, d end
        end
    end
    local key = lo * 8 + s
    if key == c.hkey then return end
    c.hkey, c.hi, c.hs = key, lo, s
    HoverShow(c, lo, s)
end

local function HoverEnter(self) self:SetScript("OnUpdate", HoverUpdate) end
local function HoverLeave(self)
    self:SetScript("OnUpdate", nil)
    HoverHide(self.chart)
end
local function HoverClick(self, button)
    local c = self.chart
    local f = c.spec and c.spec.onClick
    if button ~= "LeftButton" or not f or not c.hi or not c.hs or c.hs == 0 then return end
    local r = c.hr[c.hs][c.hi]
    if r and r.y then
        local ok, err = pcall(f, r.src, c.hs, r)
        if not ok and ns.Diag then pcall(ns.Diag, ns, "charts.click", tostring(err)) end
    end
end

local function FrameShown(self)
    local c = self.chart
    if c.stale then c:Draw() end
end

function Charts.New(parent, width, height)
    local c = setmetatable({}, Chart)
    c.w, c.h = width or 300, height or 140
    c.frame = CreateFrame("Frame", nil, parent)
    c.frame:SetSize(c.w, c.h)
    c.frame.chart = c
    c.plot = CreateFrame("Frame", nil, c.frame)
    c.plot:SetPoint("BOTTOMLEFT", c.frame, "BOTTOMLEFT", 40, 20)
    c.plot:SetSize(10, 10)
    c.plotW, c.plotH = 10, 10
    c.rects, c.dots, c.lines, c.labels = Pool(), Pool(), Pool(), Pool()
    c.recs = { {}, {}, {} }
    c.rn = { 0, 0, 0 }
    c.bands = { {}, {}, {} }
    c.colors, c.names, c.styles = {}, {}, {}
    c.hx, c.hv, c.hr, c.hn = {}, {}, { {}, {}, {} }, 0
    c.ends = {}
    c.endPool = {}
    c.ns = 0

    c.emptyFS = T.Text(c.frame, "meta", "OVERLAY", true)
    c.emptyFS:SetPoint("CENTER")
    c.emptyFS:SetJustifyH("CENTER")
    c.emptyFS:Hide()
    c.noteFS = T.Text(c.frame, "small")
    c.noteFS:SetPoint("BOTTOMLEFT", 4, 1)
    c.noteFS:Hide()

    -- one mouse frame over the plot; it has an OnUpdate only while hovered
    local hover = CreateFrame("Frame", nil, c.frame)
    hover:SetAllPoints(c.plot)
    hover:SetFrameLevel(c.plot:GetFrameLevel() + 2)
    hover.chart = c
    hover:EnableMouse(false)
    hover:SetScript("OnEnter", HoverEnter)
    hover:SetScript("OnLeave", HoverLeave)
    hover:SetScript("OnHide", HoverLeave)           -- the window closed under the mouse
    hover:SetScript("OnMouseUp", HoverClick)
    c.hover = hover
    c.guide = hover:CreateTexture(nil, "ARTWORK")
    c.guide:SetWidth(1)
    c.guide:SetColorTexture(C.goldL[1], C.goldL[2], C.goldL[3], 0.45)
    c.guide:Hide()
    c.ringOut = NewDot(hover, "OVERLAY", 1)
    c.ringOut:SetSize(11, 11)
    c.ringOut:Hide()
    c.ringIn = NewDot(hover, "OVERLAY", 2)
    c.ringIn:SetSize(5, 5)
    c.ringIn:SetVertexColor(C.ink[1], C.ink[2], C.ink[3], 1)
    c.ringIn:Hide()

    c.frame:SetScript("OnShow", FrameShown)
    all[#all + 1] = c
    return c
end

-- so a chart can be placed like a frame
function Chart:SetPoint(...) self.frame:SetPoint(...) end
function Chart:ClearAllPoints() self.frame:ClearAllPoints() end
function Chart:Show() self.frame:Show() end
function Chart:Hide() self.frame:Hide() end
function Chart:SetShown(v) self.frame:SetShown(v and true or false) end

function Chart:Set(spec)
    self.spec = type(spec) == "table" and spec or nil
    self:Draw()
end

function Chart:Resize(w, h)
    w, h = w or self.w, h or self.h
    self.w, self.h = w, h
    self.frame:SetSize(w, h)
    self:Draw()
end

local function EndItem(c, py, fs)
    local n = c.endN + 1
    c.endN = n
    local e = c.endPool[n]
    if not e then
        e = {}
        c.endPool[n] = e
    end
    e.py, e.fs = py, fs
    c.ends[n] = e
end

function Chart:Draw()
    -- never draw in a fight, and never for a window that is closed
    if InCombatLockdown() or not self.frame:IsVisible() then
        self.stale = true
        return
    end
    self.stale = false
    local o = self
    Begin(o.rects) Begin(o.dots) Begin(o.lines) Begin(o.labels)
    HoverHide(o)
    o.hn = 0
    o.hover:EnableMouse(false)
    o.emptyFS:Hide()
    o.noteFS:Hide()

    local spec = o.spec
    local series = spec and type(spec.series) == "table" and spec.series or nil
    local ns_ = series and min(MAX_SERIES, #series) or 0
    o.ns = ns_

    -- 1. the x range over everything, then each series reduced to records
    local xmin, xmax = spec and Num(spec.xMin) or HUGE, spec and Num(spec.xMax) or -HUGE
    for s = 1, ns_ do
        local se = series[s]
        local pts = type(se) == "table" and type(se.points) == "table" and se.points or nil
        if pts then
            for i = 1, #pts do
                local p = pts[i]
                local x = type(p) == "table" and Num(p.x)
                if x then
                    if x < xmin then xmin = x end
                    if x > xmax then xmax = x end
                end
            end
        end
    end
    local known, anyBars, nBarSeries, maxBars = 0, false, 0, 0
    local ymin, ymax = HUGE, -HUGE
    for s = 1, ns_ do
        local se = series[s]
        local ok = type(se) == "table"
        local style = ok and se.style or "line"
        if style ~= "step" and style ~= "dots" and style ~= "bars" then style = "line" end
        o.styles[s] = style
        o.colors[s] = ok and type(se.color) == "table" and se.color or DEFAULT_COLORS[s]
        o.names[s] = ok and type(se.name) == "string" and se.name ~= "" and se.name or nil
        local n = 0
        if ok and type(se.points) == "table" and xmin <= xmax then
            n = Reduce(o.recs[s], se.points, style, xmin, xmax)
        end
        o.rn[s] = n
        local list = o.recs[s]
        local useRange = ok and se.band == true
        for i = 1, n do
            local r = list[i]
            local y = r.y
            if y then
                known = known + 1
                if y < ymin then ymin = y end
                if y > ymax then ymax = y end
                if useRange then
                    if r.lo < ymin then ymin = r.lo end
                    if r.hi > ymax then ymax = r.hi end
                end
            end
        end
        if style == "bars" then
            anyBars = true
            nBarSeries = nBarSeries + 1
            if n > maxBars then maxBars = n end
        end
        -- the shaded range
        local bn = 0
        local bl = o.bands[s]
        if ok and type(se.band) == "table" and xmin <= xmax then
            bn = ReduceBand(bl, se.band, xmin, xmax)
        elseif useRange then
            for i = 1, n do
                local r = list[i]
                if r.y then
                    bn = bn + 1
                    local b = Rec(bl, bn)
                    b.x, b.lo, b.hi = r.x, r.lo, r.hi
                end
            end
        end
        bl.n = bn
        for i = 1, bn do
            local b = bl[i]
            if b.lo < ymin then ymin = b.lo end
            if b.hi > ymax then ymax = b.hi end
        end
    end

    -- 2. nothing to show
    if known == 0 then
        Done(o.rects) Done(o.dots) Done(o.lines) Done(o.labels)
        o.emptyFS:SetWidth(max(40, o.w - 24))
        o.emptyFS:SetText(spec and type(spec.empty) == "string" and spec.empty or "Nothing recorded yet.")
        o.emptyFS:Show()
        return
    end

    -- 3. the y axis: rounded limits that hold the data, the marks and zero for bars
    local marks = type(spec.marks) == "table" and spec.marks or nil
    if marks then
        for _, m in ipairs(marks) do
            local y = type(m) == "table" and Num(m.y)
            if y then
                if y < ymin then ymin = y end
                if y > ymax then ymax = y end
            end
        end
    end
    if spec.zeroBased or anyBars then
        if ymin > 0 then ymin = 0 end
        if ymax < 0 then ymax = 0 end
    end
    local ylo, yhi, ystep = NiceRange(ymin, ymax)
    o.ystep = ystep
    local nt = floor((yhi - ylo) / ystep + 0.5)

    -- 4. labels first (their widths decide the margins), then the plot
    local leftW = 0
    local firstY = o.labels.n + 1
    for i = 0, nt do
        local fs = Label(o, Fmt(spec.yFormat, ylo + i * ystep, DefaultY, ystep), C.text3)
        local w = fs:GetStringWidth() or 0
        if w > leftW then leftW = w end
    end
    local multi = ns_ >= 2
    o.endN = 0
    local rightW = 0
    for s = 1, ns_ do
        local style = o.styles[s]
        if o.names[s] and (style == "line" or style == "step") then
            -- the last known value of this line
            local list, py = o.recs[s], nil
            for i = o.rn[s], 1, -1 do
                if list[i].y then py = list[i] break end
            end
            if py then
                local fs = Label(o, o.names[s], o.colors[s])
                local w = fs:GetStringWidth() or 0
                if w > rightW then rightW = w end
                EndItem(o, py, fs)          -- py holds the record until the plot is laid out
            end
        end
    end
    local firstMark = o.endN + 1
    if marks then
        for _, m in ipairs(marks) do
            local y = type(m) == "table" and Num(m.y)
            if y and type(m.label) == "string" and m.label ~= "" then
                local fs = Label(o, m.label, m.color or C.gold)
                local w = fs:GetStringWidth() or 0
                if w > rightW then rightW = w end
                EndItem(o, y, fs)
            end
        end
    end
    rightW = min(rightW, 110)
    local note = type(spec.note) == "string" and spec.note ~= "" and spec.note or nil
    local padL = ceil(leftW) + 10
    local padR = rightW > 0 and ceil(rightW) + 12 or 10
    local padT = multi and 22 or 8
    local padB = 18 + (note and 14 or 0)
    local plotW, plotH = o.w - padL - padR, o.h - padT - padB
    if plotW < 24 or plotH < 24 then
        -- too small to hold a graph: show nothing instead of a smear
        o.labels.n = 0
        Done(o.rects) Done(o.dots) Done(o.lines) Done(o.labels)
        return
    end
    o.plotW, o.plotH = plotW, plotH
    o.plot:ClearAllPoints()
    o.plot:SetPoint("BOTTOMLEFT", o.frame, "BOTTOMLEFT", padL, padB)
    o.plot:SetSize(plotW, plotH)

    -- x and y to pixels, from the bottom left of the plot
    local xspan, yspan = xmax - xmin, yhi - ylo
    local inset = 5
    local barW = 0
    if anyBars then
        local slot = plotW / max(1, maxBars)
        barW = max(2, min(40, slot * 0.7))
        inset = max(inset, min(slot / 2, plotW / 2 - 1))
    end
    local xscale = xspan > 0 and (plotW - 2 * inset) / xspan or 0
    local xbase = xspan > 0 and inset or plotW / 2
    local yscale = plotH / yspan

    -- 5. grid and y labels
    for i = 0, nt do
        local y = floor(i * ystep * yscale + 0.5)
        Rect(o, "BACKGROUND", 1, 0, y, plotW, 1, C.bronze, i == 0 and 0.55 or 0.22)
        local fs = o.labels[firstY + i]
        fs:SetPoint("RIGHT", o.plot, "BOTTOMLEFT", -6, y)
    end
    Rect(o, "BACKGROUND", 1, 0, 0, 1, plotH, C.bronze, 0.55)

    -- 6. records to pixels
    for s = 1, ns_ do
        local list = o.recs[s]
        for i = 1, o.rn[s] do
            local r = list[i]
            r.px = xbase + (r.x - xmin) * xscale
            r.py = r.y and (r.y - ylo) * yscale or nil
        end
    end

    -- 7. shaded ranges, under everything else: one column per entry. Neighbours
    -- meet halfway, except across a gap
    local gap = Num(spec.gapBreak)
    for s = 1, ns_ do
        local bl = o.bands[s]
        local bn = bl.n
        local se = series[s]
        local col = type(se) == "table" and type(se.bandColor) == "table" and se.bandColor or C.text2
        for i = 1, bn do
            local b = bl[i]
            local px = xbase + (b.x - xmin) * xscale
            local before = i > 1 and (not gap or b.x - bl[i - 1].x <= gap) and bl[i - 1] or nil
            local after = i < bn and (not gap or bl[i + 1].x - b.x <= gap) and bl[i + 1] or nil
            local edge = (before or after) and 0 or 6       -- one on its own still gets a width
            local l = before and (px + xbase + (before.x - xmin) * xscale) / 2 or px - edge
            local r = after and (px + xbase + (after.x - xmin) * xscale) / 2 or px + edge
            l, r = max(0, l), min(plotW, r)
            local y1, y2 = (b.lo - ylo) * yscale, (b.hi - ylo) * yscale
            if r > l then Rect(o, "BORDER", 1, l, y1, r - l, max(1, y2 - y1), col, 0.16) end
        end
    end

    -- 8. the series
    local zeroY = floor((max(ylo, min(yhi, 0)) - ylo) * yscale + 0.5)
    local barIndex = 0
    for s = 1, ns_ do
        local list, n, col, style = o.recs[s], o.rn[s], o.colors[s], o.styles[s]
        if style == "bars" then
            barIndex = barIndex + 1
            local w = barW / nBarSeries
            for i = 1, n do
                local r = list[i]
                if r.y then
                    local x = r.px - barW / 2 + (barIndex - 1) * w
                    local y = floor(r.py + 0.5)
                    Rect(o, "ARTWORK", 1, x, min(y, zeroY), max(1, w - 1), max(1, abs(y - zeroY)), col, 0.9)
                end
            end
        elseif style == "dots" then
            for i = 1, n do
                local r = list[i]
                if r.y then Dot(o, r.px, r.py, 6, col, 0.9) end
            end
        else
            local step = style == "step"
            local prev, joined = nil, false      -- prev: last known record; joined: it has a segment
            for i = 1, n do
                local r = list[i]
                if not r.y then
                    -- not known: the line stops here
                    if prev and not joined then Dot(o, prev.px, prev.py, 6, col, 1) end
                    prev, joined = nil, false
                else
                    if prev and (not gap or r.x - prev.x <= gap) then
                        if step then
                            local y1, y2 = floor(prev.py + 0.5), floor(r.py + 0.5)
                            Rect(o, "ARTWORK", 2, prev.px, y1 - 1, max(1, r.px - prev.px), 2, col, 1)
                            if y1 ~= y2 then
                                Rect(o, "ARTWORK", 2, r.px - 1, min(y1, y2) - 1, 2, abs(y2 - y1) + 2, col, 1)
                            end
                        else
                            Seg(o, prev.px, prev.py, r.px, r.py, col, 1, 2)
                        end
                        joined = true
                    else
                        if prev and not joined then Dot(o, prev.px, prev.py, 6, col, 1) end
                        joined = false
                    end
                    prev = r
                end
            end
            if prev and not joined then Dot(o, prev.px, prev.py, 6, col, 1) end
        end
    end

    -- 9. reference lines (usual, goal): dashes, so they do not read as data
    if marks then
        for _, m in ipairs(marks) do
            local y = type(m) == "table" and Num(m.y)
            if y then
                local py = floor((y - ylo) * yscale + 0.5)
                local col = m.color or C.gold
                local x = 0
                while x < plotW do
                    Rect(o, "ARTWORK", 3, x, py, min(6, plotW - x), 1, col, 0.85)
                    x = x + 10
                end
            end
        end
    end

    -- 10. names at the right end of each line and mark, pushed apart
    local en = o.endN
    for i = 1, en do
        local e = o.ends[i]
        if i < firstMark then e.py = e.py.py else e.py = (e.py - ylo) * yscale end
    end
    Trim(o.ends, en)
    table.sort(o.ends, ByPy)
    for i = 2, en do
        if o.ends[i].py < o.ends[i - 1].py + 11 then o.ends[i].py = o.ends[i - 1].py + 11 end
    end
    for i = en, 1, -1 do
        local e = o.ends[i]
        local top = i == en and plotH or (o.ends[i + 1].py - 11)
        if e.py > top then e.py = top end
        e.fs:SetPoint("LEFT", o.plot, "BOTTOMRIGHT", 6, e.py)
    end

    -- 11. legend, only when colour has to tell series apart
    if multi then
        local x = 0
        for s = 1, ns_ do
            if o.names[s] then
                Rect(o, "ARTWORK", 1, x, plotH + 8, 8, 8, o.colors[s], 1)
                local fs = Label(o, o.names[s], C.text2)
                fs:SetPoint("LEFT", o.plot, "TOPLEFT", x + 12, 12)
                x = x + 12 + ceil(fs:GetStringWidth() or 30) + 14
            end
        end
    end

    -- 12. the list the mouse searches: every x once, in order
    local hn = 0
    local hx, hv, hr = o.hx, o.hv, o.hr
    local p1, p2, p3 = 1, 1, 1
    local l1, l2, l3 = o.recs[1], o.recs[2], o.recs[3]
    local n1, n2, n3 = ns_ >= 1 and o.rn[1] or 0, ns_ >= 2 and o.rn[2] or 0, ns_ >= 3 and o.rn[3] or 0
    while true do
        local x = HUGE
        if p1 <= n1 and l1[p1].x < x then x = l1[p1].x end
        if p2 <= n2 and l2[p2].x < x then x = l2[p2].x end
        if p3 <= n3 and l3[p3].x < x then x = l3[p3].x end
        if x == HUGE then break end
        hn = hn + 1
        hv[hn] = x
        hx[hn] = xbase + (x - xmin) * xscale
        if p1 <= n1 and l1[p1].x == x then hr[1][hn] = l1[p1] p1 = p1 + 1 else hr[1][hn] = false end
        if p2 <= n2 and l2[p2].x == x then hr[2][hn] = l2[p2] p2 = p2 + 1 else hr[2][hn] = false end
        if p3 <= n3 and l3[p3].x == x then hr[3][hn] = l3[p3] p3 = p3 + 1 else hr[3][hn] = false end
    end
    o.hn = hn
    Trim(hx, hn) Trim(hv, hn) Trim(hr[1], hn) Trim(hr[2], hn) Trim(hr[3], hn)
    o.hover:EnableMouse(hn > 0)

    -- 13. x labels: each bar when there are few, else 3 to 5 evenly spaced
    local lastRight = -HUGE
    local function XLabel(v, px)
        local fs = Label(o, Fmt(spec.xFormat, v, DefaultX), C.text3)
        local w = fs:GetStringWidth() or 20
        local cx = max(w / 2 - padL + 2, min(plotW + padR - w / 2 - 2, px))
        if cx - w / 2 < lastRight + 8 then
            -- no room: give the label back
            fs:Hide()
            o.labels.n = o.labels.n - 1
            return
        end
        lastRight = cx + w / 2
        fs:SetPoint("TOP", o.plot, "BOTTOMLEFT", cx, -5)
        Rect(o, "BACKGROUND", 1, floor(px), -3, 1, 3, C.bronze, 0.55)
    end
    if anyBars and hn <= 12 then
        for i = 1, hn do XLabel(hv[i], hx[i]) end
    elseif xspan <= 0 then
        XLabel(xmin, xbase)
    else
        local cnt = max(3, min(5, floor(plotW / 90)))
        for k = 0, cnt - 1 do
            local v = xmin + xspan * k / (cnt - 1)
            XLabel(v, xbase + (v - xmin) * xscale)
        end
    end

    if note then
        o.noteFS:SetText(note)
        o.noteFS:Show()
    end
    Done(o.rects) Done(o.dots) Done(o.lines) Done(o.labels)
end

-------------------------------------------------------------------------------
-- Sparkline: a tiny line with no axes
-------------------------------------------------------------------------------
local Spark = {}
Spark.__index = Spark

function Charts.Spark(parent, w, h)
    local s = setmetatable({}, Spark)
    s.w, s.h = w or 80, h or 18
    s.frame = CreateFrame("Frame", nil, parent)
    s.frame:SetSize(s.w, s.h)
    s.frame.chart = s
    s.plot = s.frame
    s.rects, s.dots, s.lines = Pool(), Pool(), Pool()
    s.ys = {}
    s.frame:SetScript("OnShow", FrameShown)
    all[#all + 1] = s
    return s
end

Spark.SetPoint, Spark.ClearAllPoints = Chart.SetPoint, Chart.ClearAllPoints
Spark.Show, Spark.Hide, Spark.SetShown = Chart.Show, Chart.Hide, Chart.SetShown

-- values: array of numbers (false or any non-number = not known; values.n may
-- give the length). markY: a faint line across, for the usual value.
function Spark:Set(values, markY, color)
    self.values, self.markY, self.color = values, markY, color
    self:Draw()
end

function Spark:Resize(w, h)
    self.w, self.h = w or self.w, h or self.h
    self.frame:SetSize(self.w, self.h)
    self:Draw()
end

function Spark:Draw()
    if InCombatLockdown() or not self.frame:IsVisible() then
        self.stale = true
        return
    end
    self.stale = false
    local o = self
    Begin(o.rects) Begin(o.dots) Begin(o.lines)
    local values = type(o.values) == "table" and o.values or nil
    local n = values and (Num(values.n) or #values) or 0
    local ys = o.ys
    local m = 0
    local cap = max(2, floor(o.w / 3))
    if n <= cap then
        for i = 1, n do ys[i] = Num(values[i]) or false end
        m = n
    else
        -- more values than pixels to show them: the median of each slice
        local i = 1
        for b = 1, cap do
            local last = floor(b * n / cap)
            local k = 0
            while i <= last do
                local v = Num(values[i])
                if v then k = k + 1 ysBuf[k] = v end
                i = i + 1
            end
            m = m + 1
            ys[m] = k > 0 and Median(ysBuf, k) or false
        end
    end
    Trim(ys, m)
    local lo, hi, known, lastI = HUGE, -HUGE, 0, nil
    for i = 1, m do
        local v = ys[i]
        if v then
            known = known + 1
            lastI = i
            if v < lo then lo = v end
            if v > hi then hi = v end
        end
    end
    local mark = Num(o.markY)
    if known == 0 then
        Done(o.rects) Done(o.dots) Done(o.lines)
        return
    end
    if mark then
        if mark < lo then lo = mark end
        if mark > hi then hi = mark end
    end
    local col = type(o.color) == "table" and o.color or C.teal
    local pad = 3
    local w, h = o.w - 2 * pad, o.h - 2 * pad
    local span = hi - lo
    local function Y(v) return span > 0 and pad + (v - lo) / span * h or o.h / 2 end
    local function X(i) return m > 1 and pad + (i - 1) / (m - 1) * w or o.w / 2 end
    if mark then Rect(o, "BACKGROUND", 1, 0, floor(Y(mark)), o.w, 1, C.gold, 0.5) end
    local prev
    for i = 1, m do
        local v = ys[i]
        if v then
            if prev then Seg(o, X(prev), Y(ys[prev]), X(i), Y(v), col, 1, 1.5) end
            prev = i
        else
            prev = nil
        end
    end
    Dot(o, X(lastI), Y(ys[lastI]), 5, C.goldL, 1)
    Done(o.rects) Done(o.dots) Done(o.lines)
end

-------------------------------------------------------------------------------
-- Demo: /sb chart. Made-up numbers, to check the look in the game.
-------------------------------------------------------------------------------
local demo

local seed = 7
local function Rand()               -- the same numbers every time
    seed = (seed * 1103515245 + 12345) % 2147483648
    return seed / 2147483648
end

local function DemoSpecs()
    seed = 7
    local day = 86400
    local now = (time and time() or 0)
    now = now - now % day
    local function Day(x) return date("%d %b", x) end

    -- 1. fights as dots, the daily median as a line, the middle half shaded
    local fights, med, band = {}, {}, {}
    for d = 20, 0, -1 do
        if d < 9 or d > 12 then          -- four days without play: the line breaks
            local ys = {}
            for k = 1, 3 + floor(Rand() * 4) do
                local y = 620 + (20 - d) * 9 + (Rand() - 0.5) * 260
                ys[#ys + 1] = y
                fights[#fights + 1] = { x = now - d * day + k * 3000, y = y,
                    tip = "Made-up fight " .. (#fights + 1), id = #fights + 1 }
            end
            table.sort(ys)
            local x = now - d * day + 9000
            med[#med + 1] = { x = x, y = ys[ceil(#ys / 2)] }
            band[#band + 1] = { x, ys[max(1, floor(#ys / 4))], ys[min(#ys, ceil(#ys * 3 / 4) + 1)] }
        end
    end
    local a = {
        series = {
            { name = "Fights", style = "dots", color = C.teal, points = fights },
            { name = "Daily median", style = "line", color = C.gold, points = med, band = band },
        },
        xFormat = Day,
        gapBreak = 3 * day,
        note = "Dots are fights. The shaded part is the middle half of each day.",
        onClick = function(p, s) ns:Print("Chart demo: clicked point " .. tostring(p and p.id) .. " of series " .. s .. ".") end,
    }

    -- 2. gold held, as steps, with a goal
    local gold, g = {}, 2100
    for d = 30, 0, -1 do
        g = g + (Rand() < 0.2 and -400 * Rand() or 160 * Rand())
        gold[#gold + 1] = { x = now - d * day, y = (d ~= 14 and d ~= 15) and floor(g) or nil }
    end
    local b = {
        series = { { name = "Gold", style = "step", color = C.teal, points = gold } },
        marks = { { y = 5000, label = "Goal", color = C.gold } },
        xFormat = Day,
        yFormat = function(y) return ("%dg"):format(y) end,
        note = "Two days in the middle are not known, so nothing is drawn there.",
    }

    -- 3. two lines: what a craft costs and what it sells for
    local cost, sale = {}, {}
    for d = 24, 0, -1 do
        cost[#cost + 1] = { x = now - d * day, y = 38 + 6 * math.sin(d / 3) + Rand() * 3 }
        sale[#sale + 1] = { x = now - d * day, y = 52 + 9 * math.sin(d / 4 + 1) + Rand() * 4 }
    end
    local c = {
        series = {
            { name = "Sale", style = "line", color = C.teal, points = sale },
            { name = "Cost", style = "line", color = C.clay, points = cost },
        },
        xFormat = Day,
        yFormat = function(y) return ("%.1fg"):format(y) end,
        note = "The gap between the lines is the profit.",
    }

    -- 4. bars
    local names = { "Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun" }
    local bars = {}
    for i = 1, 7 do bars[i] = { x = i, y = i ~= 4 and floor(40 + Rand() * 160) or nil, tip = "Made-up day" } end
    local d = {
        series = { { name = "Fights", style = "bars", color = C.teal, points = bars } },
        marks = { { y = 110, label = "Usual" } },
        xFormat = function(x) return names[x] or "" end,
        note = "Thursday is not known: no bar, not a zero.",
    }
    return { a, b, c, d }
end

local function BuildDemo()
    local f = CreateFrame("Frame", "ShockblessedChartDemo", UIParent)
    f:SetSize(820, 560)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    T.WindowFrame(f)
    if UISpecialFrames then table.insert(UISpecialFrames, "ShockblessedChartDemo") end
    local title = T.Text(f, "title")
    title:SetPoint("TOPLEFT", 20, -16)
    title:SetText("Graph check")
    local sub = T.Text(f, "meta")
    sub:SetPoint("LEFT", title, "RIGHT", 12, -2)
    sub:SetText("Made-up numbers. Move the mouse over a graph.")
    local close = T.Button(f, "Close", "secondary", 70, function() f:Hide() end)
    close:SetPoint("TOPRIGHT", -18, -14)

    f.charts, f.cells = {}, {}
    local caps = { "Dots, median line and shaded range", "Step line with a goal", "Two lines", "Bars" }
    for i = 1, 4 do
        local cell = CreateFrame("Frame", nil, f)
        T.Panel(cell)
        local cap = T.Text(cell, "meta")
        cap:SetPoint("TOPLEFT", 10, -8)
        cap:SetText(caps[i])
        local ch = Charts.New(cell, 100, 100)
        ch:SetPoint("BOTTOMLEFT", 8, 6)
        f.cells[i], f.charts[i] = cell, ch
    end

    local spark = Charts.Spark(f, 110, 20)
    spark:SetPoint("RIGHT", close, "LEFT", -150, 0)
    local sparkCap = T.Text(f, "small")
    sparkCap:SetPoint("RIGHT", spark.frame, "LEFT", -6, 0)
    sparkCap:SetText("Small line:")
    f.spark = spark

    -- lay the four cells out for the window's size and redraw
    function f:Layout(wide)
        local w, h = wide and 980 or 820, wide and 640 or 560
        self:SetSize(w, h)
        local cw, chh = floor((w - 52) / 2), floor((h - 76) / 2)
        for i = 1, 4 do
            local cell = self.cells[i]
            cell:ClearAllPoints()
            cell:SetSize(cw, chh)
            cell:SetPoint("TOPLEFT", 20 + ((i - 1) % 2) * (cw + 12), -52 - floor((i - 1) / 2) * (chh + 8))
            self.charts[i]:Resize(cw - 16, chh - 34)
        end
    end
    local size = T.Button(f, "Change size", "secondary", 100, function()
        f.wide = not f.wide
        f:Layout(f.wide)
    end)
    size:SetPoint("RIGHT", close, "LEFT", -8, 0)

    f:Hide()
    return f
end

local function ToggleDemo()
    if InCombatLockdown() then
        ns:Print("The graph check opens after the fight.")
        ns:AfterCombat("charts.demo", ToggleDemo)
        return
    end
    if not demo then demo = BuildDemo() end
    if demo:IsShown() then
        demo:Hide()
        return
    end
    demo:Show()
    demo:Layout(demo.wide)
    local specs = DemoSpecs()
    for i = 1, 4 do demo.charts[i]:Set(specs[i]) end
    local v = {}
    for i = 1, 30 do v[i] = 700 + i * 4 + (Rand() - 0.5) * 180 end
    demo.spark:Set(v, 760, C.teal)
end

ns:RegisterModule("Charts", {
    events = {
        -- charts that changed during the fight are drawn now
        PLAYER_REGEN_ENABLED = function()
            for i = 1, #all do
                local c = all[i]
                if c.stale and c.frame:IsVisible() then c:Draw() end
            end
        end,
    },
    slash = {
        chart = { desc = "Open the graph check window (made-up numbers).", run = ToggleDemo },
    },
})
