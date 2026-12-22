-------------------------------------------------------------------------------
-- Shockblessed -- Theme.lua
--
-- The look shared by the main window, the trinket bar and the settings page.
-- Layout and palette follow the Forever Guide addon's window (dark ink
-- surfaces, bronze frames, gold headings, parchment text, teal only on things
-- you can click), redrawn here with flat colour textures: no image files.
--
--   T.C / T.Hex          colours
--   T.Text               font strings in the theme's type scale
--   T.Fill / T.Border    flat fill and a 1 px frame
--   T.Panel / T.Card     sunken panel, card with a heading
--   T.Button             primary / secondary / ghost buttons
--   T.Icon               item or spell icon in a thin frame
--   T.Tip / T.TipAt      a simple tooltip on hover, and where tooltips open
--   T.STRATA / T.Strata  which layer each kind of frame draws on
--   T.TIERS              the four stat tier colours (never follow the accent)
--   T.Bar                a value bar with an optional cap marker
--   T.Check, T.Choice, T.Stepper, T.Swatches   settings controls bound to get/set
--   T.ApplyAccent        the colour of everything you can click (ui.accent)
-------------------------------------------------------------------------------
local _, ns = ...

local T = {}
ns.Theme = T

local FLAT = "Interface\\Buttons\\WHITE8X8"
T.FLAT = FLAT

local C = {
    ink     = { 0.051, 0.063, 0.086 },
    panel   = { 0.078, 0.094, 0.125 },
    panel2  = { 0.110, 0.126, 0.160 },
    sunken  = { 0.035, 0.043, 0.060 },
    bronzeD = { 0.29, 0.22, 0.13 },
    bronze  = { 0.54, 0.41, 0.22 },
    gold    = { 0.81, 0.65, 0.36 },
    goldL   = { 0.96, 0.84, 0.57 },
    teal    = { 0.247, 0.722, 0.690 },
    tealL   = { 0.42, 0.86, 0.80 },
    heading = { 1, 0.82, 0 },
    text    = { 0.925, 0.890, 0.812 },
    text2   = { 0.663, 0.624, 0.545 },
    text3   = { 0.60, 0.57, 0.50 },      -- decoration only: content uses text2
    good    = { 0.36, 0.77, 0.43 },
    warn    = { 0.91, 0.64, 0.23 },
    bad     = { 0.90, 0.38, 0.35 },
    -- the warm set used by the Gold page: warm dark surfaces,
    -- cream text, one terracotta accent
    warm    = { 0.118, 0.106, 0.098 },
    warm2   = { 0.165, 0.149, 0.137 },
    warmE   = { 0.33, 0.27, 0.23 },
    cream   = { 0.961, 0.929, 0.867 },
    clay    = { 0.85, 0.47, 0.34 },
    clayL   = { 0.94, 0.63, 0.51 },
    clayD   = { 0.42, 0.22, 0.15 },
}
T.C = C

-- The clickable colour. C.teal and C.tealL are changed in place, because
-- every file and button style holds on to those two tables.
T.ACCENTS = {
    { key = "teal",    text = "Storm",   color = { 0.247, 0.722, 0.690 }, light = { 0.42, 0.86, 0.80 } },
    { key = "blue",    text = "Azure",   color = { 0.25, 0.55, 0.90 },    light = { 0.52, 0.76, 1.00 } },
    { key = "gold",    text = "Gold",    color = { 0.85, 0.63, 0.20 },    light = { 1.00, 0.84, 0.45 } },
    { key = "violet",  text = "Violet",  color = { 0.58, 0.38, 0.88 },    light = { 0.78, 0.64, 1.00 } },
    { key = "green",   text = "Emerald", color = { 0.27, 0.68, 0.36 },    light = { 0.52, 0.88, 0.58 } },
    { key = "crimson", text = "Crimson", color = { 0.80, 0.25, 0.25 },    light = { 1.00, 0.56, 0.52 } },
}

-- grade letters from GearData
T.GRADE = {
    S = { 1.00, 0.50, 0.00 },     -- legendary orange: consensus BiS
    A = { 0.64, 0.21, 0.93 },     -- epic purple
    B = { 0.00, 0.44, 0.87 },     -- rare blue
    C = { 0.60, 0.60, 0.60 },
    X = { 0.40, 0.40, 0.40 },
}

-- The same letters as text: the true purple and blue are too dark to read on
-- a dark card, so words use a lighter shade. Icon borders keep T.GRADE.
T.GRADE_TEXT = {
    S = { 1.00, 0.55, 0.10 },
    A = { 0.78, 0.50, 1.00 },
    B = { 0.35, 0.65, 1.00 },
    C = { 0.70, 0.70, 0.70 },
    X = { 0.52, 0.52, 0.52 },
}

-- Stat tiers: normal, high gear, + buffs, + procs. Fixed colours of their
-- own, so the button colour you pick never changes what a number means.
T.TIERS = {
    { 0.663, 0.624, 0.545 },
    { 0.45, 0.70, 0.95 },
    { 0.81, 0.65, 0.36 },
    { 1.00, 0.50, 0.00 },
}

-- One rule for what draws over what, written once:
--   hud     things that stay on screen while you play (buttons, pop-outs)
--   window  the main window and toasts
--   flyout  short-lived panels: the ring, lists, the move banner
--   menu    a list opened from the window; always on top of it
T.STRATA = { hud = "MEDIUM", window = "HIGH", flyout = "DIALOG", menu = "FULLSCREEN_DIALOG" }
function T.Strata(frame, kind)
    frame:SetFrameStrata(T.STRATA[kind] or T.STRATA.hud)
    return frame
end

local function hex(c) return ("ff%02x%02x%02x"):format(c[1] * 255, c[2] * 255, c[3] * 255) end
function T.Hex(key, s)
    local c = C[key] or T.GRADE_TEXT[key] or C.text
    return "|c" .. hex(c) .. tostring(s) .. "|r"
end
-- the same for a colour that has no name: T.HexOf({ r, g, b }, text)
function T.HexOf(c, s)
    return "|c" .. hex(c or C.text) .. tostring(s) .. "|r"
end

-------------------------------------------------------------------------------
-- Type scale
-------------------------------------------------------------------------------
local DISPLAY = "Fonts\\MORPHEUS.TTF"
local SPECS = {
    -- key = { file, size, colour }
    display = { DISPLAY, 24, "heading" },
    title   = { DISPLAY, 19, "heading" },
    card    = { DISPLAY, 16, "heading" },
    nav     = { nil, 14, "text" },
    name    = { nil, 14, "text" },
    body    = { nil, 13, "text" },
    meta    = { nil, 12, "text2" },
    small   = { nil, 11, "text2" },
    button  = { nil, 12, "tealL" },
    number  = { nil, 14, "text" },
    big     = { nil, 22, "text" },
}
local fonts = {}
local function Font(key)
    if fonts[key] then return fonts[key] end
    local spec = SPECS[key] or SPECS.body
    local f = CreateFont("ShockblessedTheme_" .. key)
    local ok = spec[1] and pcall(f.SetFont, f, spec[1], spec[2], "")
    if not ok then f:SetFont(STANDARD_TEXT_FONT, spec[2], "") end
    local c = C[spec[3]]
    f:SetTextColor(c[1], c[2], c[3])
    f:SetShadowColor(0, 0, 0, 0.9)
    f:SetShadowOffset(1, -1)
    fonts[key] = f
    return f
end
T.Font = Font

function T.ApplyAccent()
    local want = ns.UI.Get("accent")
    local pick = T.ACCENTS[1]
    for _, a in ipairs(T.ACCENTS) do if a.key == want then pick = a end end
    for i = 1, 3 do C.teal[i], C.tealL[i] = pick.color[i], pick.light[i] end
    if fonts.button then fonts.button:SetTextColor(C.tealL[1], C.tealL[2], C.tealL[3]) end
end

function T.Text(parent, kind, layer, wrap)
    local fs = parent:CreateFontString(nil, layer or "OVERLAY")
    fs:SetFontObject(Font(kind or "body"))
    fs:SetJustifyH("LEFT")
    if wrap then
        fs:SetWordWrap(true)
        if fs.SetNonSpaceWrap then fs:SetNonSpaceWrap(false) end
    else
        fs:SetWordWrap(false)
    end
    return fs
end

-------------------------------------------------------------------------------
-- Surfaces
-------------------------------------------------------------------------------
function T.Fill(frame, color, alpha, layer, sub)
    local t = frame:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    t:SetAllPoints()
    t:SetColorTexture(color[1], color[2], color[3], alpha or 1)
    return t
end

-- A 1 px (or `size`) frame drawn just inside `frame`. Returns a group with
-- SetColor / Show / Hide.
function T.Border(frame, color, alpha, size, layer)
    size = size or 1
    color = color or C.bronze
    local g = { tex = {} }
    local specs = {
        { "TOPLEFT", 0, 0, "TOPRIGHT", 0, -size },
        { "BOTTOMLEFT", 0, size, "BOTTOMRIGHT", 0, 0 },
        { "TOPLEFT", 0, 0, "BOTTOMLEFT", size, 0 },
        { "TOPRIGHT", -size, 0, "BOTTOMRIGHT", 0, 0 },
    }
    for i, s in ipairs(specs) do
        local t = frame:CreateTexture(nil, layer or "BORDER")
        t:SetPoint("TOPLEFT", frame, s[1], s[2], s[3])
        t:SetPoint("BOTTOMRIGHT", frame, s[4], s[5], s[6])
        t:SetColorTexture(color[1], color[2], color[3], alpha or 1)
        g.tex[i] = t
    end
    function g:SetColor(c, a) for _, t in ipairs(self.tex) do t:SetColorTexture(c[1], c[2], c[3], a or 1) end end
    function g:Show() for _, t in ipairs(self.tex) do t:Show() end end
    function g:Hide() for _, t in ipairs(self.tex) do t:Hide() end end
    function g:SetShown(v) if v then self:Show() else self:Hide() end end
    return g
end

-------------------------------------------------------------------------------
-- Art: our own textures in Media\ (drawn by research/art/make_textures.py, or
-- supplied by the author). Every image layer sits ABOVE a flat colour layer, so a
-- missing file only means the flat look of before.
-------------------------------------------------------------------------------
local MEDIA = "Interface\\AddOns\\Shockblessed\\Media\\"
T.MEDIA = MEDIA
-- true only for files that really ship in Media\ (sb_<key>.tga)
T.ART = {
    paper = true, rays = true, vignette = true, glow = true, card = true,
    -- the author's art (research/art/petar, converted by convert_art.py)
    frame = true, divider = true, icon = true, logo = true, bg = true, panel = true,
    preset_raid = true, preset_dungeon = true,
    hero_overview = true, hero_alt = true, hero_activities = true, hero_gear = true, hero_trinkets = true,
    hero_consumables = true, hero_gold = true, hero_looks = true,
    ring = true, slot = true, slotrune = true, trinkets = true, hover = true,
    wheel = true, socket = true, socket_glow = true, socket_empty = true, hub = true,
    cursor_ring = true, cursor_mark = true,
}
-- the ornate frame: file size, margin, corner size on a window / on a small panel
T.FRAME = { 256, 64, 34, 22 }
T.artLoaded = {}

function T.ArtOn()
    return not (ns.UI and ns.UI.Get and ns.UI.Get("art") == false)
end

-- A texture from Media\, or nil when the file is not shipped or art is off.
function T.Art(parent, key, layer, sub, tile)
    if not T.ART[key] or not T.ArtOn() then return nil end
    local t = parent:CreateTexture(nil, layer or "BACKGROUND", nil, sub or 0)
    local ok
    if tile then
        ok = pcall(t.SetTexture, t, MEDIA .. "sb_" .. key, "REPEAT", "REPEAT")
        if ok then
            if t.SetHorizTile then pcall(t.SetHorizTile, t, true) end
            if t.SetVertTile then pcall(t.SetVertTile, t, true) end
        end
    else
        ok = pcall(t.SetTexture, t, MEDIA .. "sb_" .. key)
    end
    if not ok then t:Hide() T.artLoaded[key] = false return nil end
    T.artLoaded[key] = true
    return t
end

-- Nine-slice frame with an empty centre: file tw x th, margin m (file px),
-- corner size cs on screen, pushed outward by inset.
function T.Slice(frame, key, tw, th, m, cs, layer, sub, inset)
    if not T.ART[key] or not T.ArtOn() then return nil end
    local a, b, c, d = m / tw, 1 - m / tw, m / th, 1 - m / th
    local uv = { { 0, a, 0, c }, { a, b, 0, c }, { b, 1, 0, c }, { 0, a, c, d }, false, { b, 1, c, d },
                 { 0, a, d, 1 }, { a, b, d, 1 }, { b, 1, d, 1 } }
    local g, t = { tex = {} }, {}
    for i, q in ipairs(uv) do
        if q then
            local x = T.Art(frame, key, layer or "BORDER", sub or 6)
            if not x then return nil end
            x:SetTexCoord(q[1], q[2], q[3], q[4])
            t[i] = x
            g.tex[#g.tex + 1] = x
        end
    end
    local o = inset or 0
    t[1]:SetSize(cs, cs) t[1]:SetPoint("TOPLEFT", -o, o)
    t[3]:SetSize(cs, cs) t[3]:SetPoint("TOPRIGHT", o, o)
    t[7]:SetSize(cs, cs) t[7]:SetPoint("BOTTOMLEFT", -o, -o)
    t[9]:SetSize(cs, cs) t[9]:SetPoint("BOTTOMRIGHT", o, -o)
    t[2]:SetPoint("TOPLEFT", t[1], "TOPRIGHT")   t[2]:SetPoint("BOTTOMRIGHT", t[3], "BOTTOMLEFT")
    t[8]:SetPoint("TOPLEFT", t[7], "TOPRIGHT")   t[8]:SetPoint("BOTTOMRIGHT", t[9], "BOTTOMLEFT")
    t[4]:SetPoint("TOPLEFT", t[1], "BOTTOMLEFT") t[4]:SetPoint("BOTTOMRIGHT", t[7], "TOPRIGHT")
    t[6]:SetPoint("TOPLEFT", t[3], "BOTTOMLEFT") t[6]:SetPoint("BOTTOMRIGHT", t[9], "TOPRIGHT")
    function g:SetColor(col, al) for _, x in ipairs(self.tex) do x:SetVertexColor(col[1], col[2], col[3], al or 1) end end
    function g:Show() for _, x in ipairs(self.tex) do x:Show() end end
    function g:Hide() for _, x in ipairs(self.tex) do x:Hide() end end
    function g:SetShown(v) if v then self:Show() else self:Hide() end end
    return g
end

-- A soft light: always additive, always tinted.
function T.Glow(frame, color, alpha, size, point, x, y, sub)
    local t = T.Art(frame, "glow", "BACKGROUND", sub or -1)
    if not t then return nil end
    t:SetBlendMode("ADD")
    t:SetVertexColor(color[1], color[2], color[3], alpha or 0.12)
    t:SetSize(size or 200, size or 200)
    t:SetPoint("CENTER", frame, point or "TOPRIGHT", x or 0, y or 0)
    return t
end

-- An ornament line with a gem in the middle; falls back to a 1 px rule.
-- Returns a frame: anchor its LEFT and RIGHT. The painted divider keeps its
-- own colours; the middle piece is never stretched.
function T.Divider(parent, color, alpha, height)
    local f = CreateFrame("Frame", nil, parent)
    height = height or 18
    f:SetHeight(height)
    local mid = T.Art(f, "divider", "ARTWORK", 0)
    if mid then
        local l, r = T.Art(f, "divider", "ARTWORK", 0), T.Art(f, "divider", "ARTWORK", 0)
        local u0, u1 = 0.36, 0.64
        mid:SetTexCoord(u0, u1, 0, 1)
        mid:SetSize(height * (u1 - u0) * 512 / 64, height)
        mid:SetPoint("CENTER")
        l:SetTexCoord(0, u0, 0, 1)
        l:SetPoint("TOPLEFT")
        l:SetPoint("BOTTOMRIGHT", mid, "BOTTOMLEFT")
        r:SetTexCoord(u1, 1, 0, 1)
        r:SetPoint("TOPRIGHT")
        r:SetPoint("BOTTOMLEFT", mid, "BOTTOMRIGHT")
        for _, t in ipairs({ mid, l, r }) do t:SetAlpha(alpha or 0.9) end
    else
        local t = f:CreateTexture(nil, "ARTWORK")
        t:SetPoint("LEFT")
        t:SetPoint("RIGHT")
        t:SetHeight(1)
        color = color or C.bronze
        t:SetColorTexture(color[1], color[2], color[3], (alpha or 0.7) * 0.5)
    end
    return f
end

-- The backdrop of a window or floating panel: paper, light rays, vignette.
-- `frame` keeps its flat fill underneath.
function T.Backdrop(frame, inset, opts)
    opts = opts or {}
    inset = inset or 4
    local function place(t)
        t:SetPoint("TOPLEFT", inset, -inset)
        t:SetPoint("BOTTOMRIGHT", -inset, inset)
    end
    local out = {}
    local bg = T.Art(frame, opts.image or "bg", "BACKGROUND", -7)
    if bg then
        place(bg)
        bg:SetAlpha(opts.alpha or 1)
        out.bg = bg
        opts.vignette = opts.vignette or 0.3      -- the painting has its own
    else
        local paper = T.Art(frame, "paper", "BACKGROUND", -7, true)
        if paper then place(paper) paper:SetAlpha(opts.alpha or 1) out.paper = paper end
        if not opts.plain then
            local rays = T.Art(frame, "rays", "BACKGROUND", -6)
            if rays then
                place(rays)
                rays:SetVertexColor(C.goldL[1], C.goldL[2], C.goldL[3], opts.rays or 0.10)
                out.rays = rays
            end
        end
    end
    local vig = T.Art(frame, "vignette", "BACKGROUND", -4)
    if vig then place(vig) vig:SetAlpha(opts.vignette or 0.7) out.vignette = vig end
    return out
end

-- The double frame of a window: dark bronze outside, bronze 1 px inside.
function T.WindowFrame(frame)
    local layers = { { T.Fill(frame, C.ink, 0.97, "BACKGROUND", -8), 1 } }
    local drop = T.Backdrop(frame, 4)
    layers[#layers + 1] = drop.bg and { drop.bg, 1 }
    layers[#layers + 1] = drop.paper and { drop.paper, 1 }
    layers[#layers + 1] = drop.rays and { drop.rays, 0.10 }
    layers[#layers + 1] = drop.vignette and { drop.vignette, drop.bg and 0.3 or 0.7 }
    local inner = CreateFrame("Frame", nil, frame)
    inner:SetPoint("TOPLEFT", 3, -3)
    inner:SetPoint("BOTTOMRIGHT", -3, 3)
    local F = T.FRAME
    local slice = T.Slice(frame, "frame", F[1], F[1], F[2], F[3], "BORDER", 6, 2)
    if not slice then
        T.Border(frame, C.bronzeD, 1, 3, "BORDER")
        T.Border(inner, C.bronze, 0.8, 1, "BORDER")
    end
    -- a soft lighter band at the top, like light on a desk
    local band = frame:CreateTexture(nil, "BACKGROUND", nil, -5)
    band:SetPoint("TOPLEFT", 4, -4)
    band:SetPoint("TOPRIGHT", -4, -4)
    band:SetHeight(140)
    band:SetTexture(FLAT)
    local ok = CreateColor and pcall(band.SetGradient, band, "VERTICAL",
        CreateColor(C.ink[1], C.ink[2], C.ink[3], 0), CreateColor(C.panel2[1], C.panel2[2], C.panel2[3], 0.55))
    if not ok then band:SetColorTexture(C.panel2[1], C.panel2[2], C.panel2[3], 0.25) end
    -- how solid the window's background is: 1 = as designed
    function frame:SetSolid(a)
        for _, l in ipairs(layers) do l[1]:SetAlpha(l[2] * a) end
        band:SetShown(a > 0.95)
    end
    return inner
end

-- A floating panel (pop-out stats, tracker, toast): translucent fill so the
-- world shows through a little, paper, card frame.
-- artAlpha: how solid the painted background is (default 0.9); the two layers
-- together give the see-through amount (0.35 + 0.4 = about 60% solid).
function T.FloatFrame(frame, alpha, artAlpha)
    T.Fill(frame, C.ink, alpha or 0.86, "BACKGROUND", -8)
    local bg = T.Art(frame, "panel", "BACKGROUND", -7)
    if bg then
        bg:SetAllPoints()
        bg:SetAlpha(artAlpha or 0.9)
    else
        T.Backdrop(frame, 1, { plain = true, alpha = 0.55, vignette = 0.5 })
    end
    local F = T.FRAME
    local slice = T.Slice(frame, "frame", F[1], F[1], F[2], F[4], "BORDER", 1, 2)
    if not slice then T.Border(frame, C.bronze, 0.9) end
    return slice
end

-- A banner: painted art on the left (its right half fades out in the file),
-- title and one line to the right. Without sb_hero_<key> it is a plain strip.
function T.Hero(parent, key, height, title, sub)
    local f = CreateFrame("Frame", nil, parent)
    height = height or 96
    f:SetWidth(math.max(40, (parent.GetWidth and parent:GetWidth()) or 400))
    f:SetHeight(height)
    T.Fill(f, C.sunken, 0.92, "BACKGROUND", -2)
    local x = 18
    local art = CreateFrame("Frame", nil, f)
    art:SetPoint("TOPLEFT", 2, -2)
    art:SetPoint("BOTTOMLEFT", 2, 2)
    art:SetWidth((height - 4) * 4)
    local tex = T.Art(art, "hero_" .. tostring(key), "BACKGROUND", -5)
    if tex then
        tex:SetAllPoints()
        f.art = art
        x = math.floor(height * 2.2)
    else
        T.Glow(f, C.gold, 0.16, height * 3, "LEFT", 40, 0)
    end
    local top = CreateFrame("Frame", nil, f)
    top:SetAllPoints()
    top:SetFrameLevel(f:GetFrameLevel() + 3)
    local F = T.FRAME
    local slice = T.Slice(top, "frame", F[1], F[1], F[2], F[4], "BORDER", 1, 1)
    if not slice then T.Border(top, C.bronze, 0.9) end
    f.title = T.Text(top, "title")
    f.title:SetPoint("TOPLEFT", x, -math.floor(height * 0.26))
    f.title:SetText(title or "")
    f.sub = T.Text(top, "body")
    f.sub:SetPoint("TOPLEFT", f.title, "BOTTOMLEFT", 1, -7)
    f.sub:SetWidth(math.max(120, f:GetWidth() - x - 24))
    f.sub:SetWordWrap(true)
    f.sub:SetText(sub or "")
    f.top = top
    return f
end

-- Card-style surface for frames that are not T.Card: fill, sheen, cut-corner frame.
function T.Surface(frame, fill, alpha, edge, glow)
    local art = T.ART.paper and T.ArtOn()
    T.Fill(frame, fill or C.panel, art and math.min(alpha or 0.92, 0.82) or (alpha or 0.92), "BACKGROUND", -2)
    if glow then T.Glow(frame, glow, 0.14, 220, "TOPRIGHT", -40, -10) end
    local slice = T.Slice(frame, "card", 64, 64, 16, 12, "BORDER", 1, 0)
    if slice then slice:SetColor(edge or C.bronzeD, 1) return slice end
    return T.Border(frame, edge or C.bronzeD, 1)
end

function T.Panel(frame, alpha)
    T.Fill(frame, C.sunken, alpha or 0.85, "BACKGROUND", -2)
    return T.Border(frame, C.bronzeD, 0.9)
end

-- A card: panel + heading (+ optional right-side meta text). Returns the
-- frame; content goes below card.top (a y offset).
function T.Card(parent, title, meta)
    local f = CreateFrame("Frame", nil, parent)
    -- a frame with one anchor and no width is not drawn at all: start with
    -- the parent's width, callers narrow it with SetSize / SetWidth
    f:SetWidth(math.max(40, (parent.GetWidth and parent:GetWidth()) or 400))
    local art = T.ART.paper and T.ArtOn()
    T.Fill(f, C.panel, art and 0.80 or 0.92, "BACKGROUND", -2)
    if art then
        -- light from above: the top of a card is a touch brighter
        local sheen = f:CreateTexture(nil, "BACKGROUND", nil, -1)
        sheen:SetPoint("TOPLEFT", 1, -1)
        sheen:SetPoint("TOPRIGHT", -1, -1)
        sheen:SetHeight(64)
        sheen:SetTexture(FLAT)
        local p = C.panel2
        local ok = CreateColor and pcall(sheen.SetGradient, sheen, "VERTICAL",
            CreateColor(p[1], p[2], p[3], 0), CreateColor(p[1], p[2], p[3], 0.55))
        if not ok then sheen:Hide() end
    end
    f.frame = T.Slice(f, "card", 64, 64, 16, 12, "BORDER", 1, 0)
    if f.frame then f.frame:SetColor(C.bronzeD, 1) else T.Border(f, C.bronzeD, 1) end
    f.title = T.Text(f, "card")
    f.title:SetPoint("TOPLEFT", 12, -10)
    f.title:SetText(title or "")
    f.meta = T.Text(f, "meta")
    f.meta:SetPoint("TOPRIGHT", -12, -13)
    f.meta:SetPoint("TOPLEFT", f.title, "TOPRIGHT", 10, -3)      -- never over the title
    f.meta:SetJustifyH("RIGHT")
    f.meta:SetText(meta or "")
    local rule = T.Divider(f, C.bronze, 0.9, 16)
    rule:SetPoint("LEFT", f, "TOPLEFT", 12, -32)
    rule:SetPoint("RIGHT", f, "TOPRIGHT", -12, -32)
    f.top = -40
    return f
end

-------------------------------------------------------------------------------
-- Buttons
-------------------------------------------------------------------------------
local STYLES = {
    primary   = { fill = C.teal, fillA = 0.30, edge = C.teal, edgeA = 0.9, text = { 1, 1, 1 } },
    secondary = { fill = C.panel2, fillA = 0.95, edge = C.bronze, edgeA = 0.8, text = C.tealL },
    ghost     = { fill = C.panel2, fillA = 0.0, edge = C.bronze, edgeA = 0.0, text = C.tealL },
    clay      = { fill = C.clay, fillA = 0.85, edge = C.clayL, edgeA = 0.9, text = C.cream },
    warm      = { fill = C.warm2, fillA = 1, edge = C.warmE, edgeA = 1, text = C.cream },
}

function T.Button(parent, text, style, width, onClick, height)
    local s = STYLES[style or "secondary"] or STYLES.secondary
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(height or 24)
    b.bg = T.Fill(b, s.fill, s.fillA, "BACKGROUND")
    b.edge = T.Border(b, s.edge, s.edgeA)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(C.goldL[1], C.goldL[2], C.goldL[3], 0.08)
    b.label = T.Text(b, "button")
    b.label:SetPoint("CENTER")
    b.label:SetText(text or "")
    b.label:SetTextColor(s.text[1], s.text[2], s.text[3])
    b.style = s
    b:SetWidth(width or math.max(60, math.floor((b.label:GetStringWidth() or 40) + 24)))
    if onClick then b:SetScript("OnClick", onClick) end
    function b:SetText(t)
        self.label:SetText(t)
        if not width then self:SetWidth(math.max(60, math.floor((self.label:GetStringWidth() or 40) + 24))) end
    end
    function b:SetIcon(icon)
        if not self.icon then
            self.icon = self:CreateTexture(nil, "ARTWORK")
            self.icon:SetSize(16, 16)
            self.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
        self.icon:SetTexture(icon)
        self.icon:SetPoint("LEFT", 8, 0)
        self.label:ClearAllPoints()
        self.label:SetPoint("LEFT", self.icon, "RIGHT", 6, 0)
        if not width then self:SetWidth(math.floor((self.label:GetStringWidth() or 40) + 42)) end
    end
    -- selected state for segmented choices and rail-like groups
    function b:SetSelected(on)
        if on then
            self.bg:SetColorTexture(C.teal[1], C.teal[2], C.teal[3], 0.28)
            self.edge:SetColor(C.teal, 0.9)
            self.label:SetTextColor(1, 1, 1)
        else
            self.bg:SetColorTexture(s.fill[1], s.fill[2], s.fill[3], s.fillA)
            self.edge:SetColor(s.edge, s.edgeA)
            self.label:SetTextColor(s.text[1], s.text[2], s.text[3])
        end
    end
    -- dimmed = cannot be used right now. It still takes the mouse, so its
    -- tooltip can say why; the click handler asks b.dimmed.
    function b:SetDimmed(on)
        self.dimmed = on and true or false
        self:SetAlpha(on and 0.4 or 1)
    end
    return b
end

-------------------------------------------------------------------------------
-- Icons and tooltips
-------------------------------------------------------------------------------
function T.Icon(parent, size, icon)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(size, size)
    T.Fill(f, { 0, 0, 0 }, 0.9, "BACKGROUND")
    f.tex = f:CreateTexture(nil, "ARTWORK")
    f.tex:SetPoint("TOPLEFT", 1, -1)
    f.tex:SetPoint("BOTTOMRIGHT", -1, 1)
    f.tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    if icon then f.tex:SetTexture(type(icon) == "string" and not icon:find("\\") and ("Interface\\Icons\\" .. icon) or icon) end
    f.edge = T.Border(f, C.bronze, 0.9, 1, "OVERLAY")
    function f:SetIcon(i) self.tex:SetTexture(i) end
    function f:SetEdge(c, a) self.edge:SetColor(c or C.bronze, a or 0.9) end
    return f
end

-- Where a tooltip opens, so it does not cover what you are reading:
--   "down"  under the thing (above it near the bottom of the screen): header
--           controls, tiles, buttons
--   "side"  outside the window, on the side the row is nearer to: list rows
--           (beside the row when the window touches that edge of the screen)
-- The window is the outermost frame the owner sits in.
function T.TipAt(owner, where)
    local tip = GameTooltip
    local ok = pcall(function()
        tip:SetOwner(owner, "ANCHOR_NONE")
        tip:ClearAllPoints()
        local ui = UIParent:GetEffectiveScale() or 1
        if where == "side" then
            local win = owner
            for _ = 1, 30 do
                local p = win:GetParent()
                if not p or p == UIParent then break end
                win = p
            end
            local ws, os = (win:GetEffectiveScale() or 1) / ui, (owner:GetEffectiveScale() or 1) / ui
            local left, right = (win:GetLeft() or 0) * ws, (win:GetRight() or 0) * ws
            local top = (owner:GetTop() or 0) * os
            local mid = ((owner:GetLeft() or 0) + (owner:GetRight() or 0)) / 2 * os
            local screen = UIParent:GetWidth() or 1280
            local ROOM = 300          -- a tooltip is about this wide
            local toRight = mid >= (left + right) / 2
            if toRight and screen - right >= ROOM then
                tip:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", right + 6, top)
            elseif not toRight and left >= ROOM then
                tip:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", left - 6, top)
            elseif toRight then
                -- the window touches that edge of the screen: beside the row, inside
                tip:SetPoint("TOPRIGHT", owner, "TOPLEFT", -6, 0)
            else
                tip:SetPoint("TOPLEFT", owner, "TOPRIGHT", 6, 0)
            end
        elseif ((owner:GetBottom() or 400) * (owner:GetEffectiveScale() or 1) / ui) < 180 then
            tip:SetPoint("BOTTOM", owner, "TOP", 0, 6)
        else
            tip:SetPoint("TOP", owner, "BOTTOM", 0, -6)
        end
    end)
    if not ok then GameTooltip:SetOwner(owner, "ANCHOR_RIGHT") end
    return tip
end

-- title and body may be functions, evaluated on hover. where: see T.TipAt
-- ("down" when left out).
function T.Tip(frame, title, body, where)
    frame:HookScript("OnEnter", function(self)
        local t = type(title) == "function" and title(self) or title
        local b = type(body) == "function" and body(self) or body
        if (not t or t == "") and (not b or b == "") then return end
        T.TipAt(self, where or "down")
        GameTooltip:SetText(t or "", C.heading[1], C.heading[2], C.heading[3])
        if b and b ~= "" then GameTooltip:AddLine(b, C.text[1], C.text[2], C.text[3], true) end
        GameTooltip:Show()
    end)
    frame:HookScript("OnLeave", function() GameTooltip:Hide() end)
end

-------------------------------------------------------------------------------
-- Bars
-------------------------------------------------------------------------------
-- A horizontal bar 0..max with an optional cap line.
function T.Bar(parent, height)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(height or 8)
    T.Fill(f, C.sunken, 1, "BACKGROUND")
    T.Border(f, C.bronzeD, 1)
    f.fill = f:CreateTexture(nil, "ARTWORK")
    f.fill:SetPoint("TOPLEFT", 1, -1)
    f.fill:SetPoint("BOTTOMLEFT", 1, 1)
    f.fill:SetColorTexture(C.teal[1], C.teal[2], C.teal[3], 0.9)
    f.cap = f:CreateTexture(nil, "OVERLAY")
    f.cap:SetWidth(2)
    f.cap:SetPoint("TOP", 0, 2)
    f.cap:SetPoint("BOTTOM", 0, -2)
    f.cap:SetColorTexture(C.goldL[1], C.goldL[2], C.goldL[3], 1)
    f.cap:Hide()
    -- value, max (bar length), cap (marker), colour
    function f:Set(value, max, cap, color)
        local w = (self:GetWidth() or 100) - 2
        max = (max and max > 0) and max or 1
        local frac = math.min(1, math.max(0, (value or 0) / max))
        self.fill:SetWidth(math.max(1, w * frac))
        self.fill:SetShown(frac > 0)
        color = color or C.teal
        self.fill:SetColorTexture(color[1], color[2], color[3], 0.9)
        if cap then
            self.cap:ClearAllPoints()
            local x = 1 + w * math.min(1, cap / max)
            self.cap:SetPoint("TOP", self, "TOPLEFT", x, 2)
            self.cap:SetPoint("BOTTOM", self, "BOTTOMLEFT", x, -2)
            self.cap:Show()
        else
            self.cap:Hide()
        end
    end
    return f
end

-------------------------------------------------------------------------------
-- Settings controls. Each takes get() and set(value) and exposes :Refresh().
-------------------------------------------------------------------------------
function T.Check(parent, label, get, set, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetHeight(22)
    local box = CreateFrame("Frame", nil, b)
    box:SetSize(16, 16)
    box:SetPoint("LEFT", 0, 0)
    T.Fill(box, C.sunken, 1)
    T.Border(box, C.bronze, 0.9)
    b.mark = box:CreateTexture(nil, "ARTWORK")
    b.mark:SetPoint("TOPLEFT", 3, -3)
    b.mark:SetPoint("BOTTOMRIGHT", -3, 3)
    b.mark:SetColorTexture(C.teal[1], C.teal[2], C.teal[3], 1)
    b.label = T.Text(b, "body")
    b.label:SetPoint("LEFT", box, "RIGHT", 8, 0)
    b.label:SetText(label)
    b:SetWidth(math.floor((b.label:GetStringWidth() or 100) + 30))
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(C.goldL[1], C.goldL[2], C.goldL[3], 0.05)
    function b:Refresh() self.mark:SetShown(get() and true or false) end
    b:SetScript("OnClick", function(self)
        set(not get())
        self:Refresh()
    end)
    if tip then T.Tip(b, label, tip, "side") end
    b:Refresh()
    return b
end

-- Choice, Stepper and Swatches start their controls at the same x, so a
-- card of them reads as one column.
T.LABEL_W = 150

-- options = { { value = "...", text = "..." }, ... }
-- room: the width there is. When label and buttons do not fit on one line,
-- the buttons go on a second line under the label.
function T.Choice(parent, label, options, get, set, tip, room)
    local f = CreateFrame("Frame", nil, parent)
    f.label = T.Text(f, "body")
    f.label:SetText(label)
    f.buttons = {}
    local prev, total = nil, 0
    for i, o in ipairs(options) do
        local b = T.Button(f, o.text, "secondary", nil, function()
            set(o.value)
            f:Refresh()
        end, 22)
        b.value = o.value
        if prev then b:SetPoint("LEFT", prev, "RIGHT", 4, 0) end
        total = total + b:GetWidth() + (prev and 4 or 0)
        prev = b
        f.buttons[i] = b
    end
    local labelW = math.max(T.LABEL_W, math.ceil((f.label:GetStringWidth() or 0) + 12))
    local first = f.buttons[1]
    if room and labelW + total > room then
        f:SetHeight(48)
        f.label:SetPoint("TOPLEFT", 0, -3)
        if first then first:SetPoint("TOPLEFT", 0, -24) end
    else
        f:SetHeight(24)
        f.label:SetPoint("LEFT", 0, 0)
        if first then first:SetPoint("LEFT", labelW, 0) end
    end
    f:SetWidth(room or 400)
    function f:Refresh()
        local v = get()
        for _, b in ipairs(self.buttons) do b:SetSelected(b.value == v) end
    end
    if tip then T.Tip(f, label, tip, "side") end
    f:EnableMouse(true)
    f:Refresh()
    return f
end

-- A number with - and +. The buttons dim at the ends of the range, repeat
-- while held, and the mouse wheel over them steps too.
function T.Stepper(parent, label, get, set, lo, hi, step, fmt)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(400, 24)
    f.label = T.Text(f, "body")
    f.label:SetPoint("LEFT", 0, 0)
    f.label:SetWidth(T.LABEL_W - 6)
    f.label:SetText(label)
    local minus = T.Button(f, "-", "secondary", 22, nil, 22)
    minus:SetPoint("LEFT", T.LABEL_W, 0)
    f.value = T.Text(f, "number")
    f.value:SetWidth(54)
    f.value:SetJustifyH("CENTER")
    f.value:SetPoint("LEFT", minus, "RIGHT", 2, 0)
    local plus = T.Button(f, "+", "secondary", 22, nil, 22)
    plus:SetPoint("LEFT", f.value, "RIGHT", 2, 0)
    local function round(v) return math.floor(v / step + 0.5) * step end
    function f:Refresh()
        local v = get() or lo
        self.value:SetText(fmt and fmt(v) or tostring(v))
        minus:SetDimmed(v <= lo + step / 1000)
        plus:SetDimmed(v >= hi - step / 1000)
    end
    local function Step(dir)
        local v = get() or lo
        local to = math.max(lo, math.min(hi, round(v + dir * step)))
        if to == v then return false end
        set(to)
        f:Refresh()
        return true
    end
    -- one step on the press, then again and again while the button is held
    local function Hold(b, dir)
        b:SetScript("OnMouseDown", function(self, button)
            if button ~= "LeftButton" or self.dimmed then return end
            Step(dir)
            local wait = 0.45
            self:SetScript("OnUpdate", function(me, el)
                wait = wait - el
                if wait > 0 then return end
                wait = 0.09
                if not Step(dir) then me:SetScript("OnUpdate", nil) end
            end)
        end)
        local function Stop(self) self:SetScript("OnUpdate", nil) end
        b:SetScript("OnMouseUp", Stop)
        b:SetScript("OnHide", Stop)
    end
    Hold(minus, -1)
    Hold(plus, 1)
    -- the wheel counts only over the - value + group, so that scrolling the
    -- page past a row changes nothing
    local wheel = CreateFrame("Frame", nil, f)
    wheel:SetPoint("TOPLEFT", minus, "TOPLEFT")
    wheel:SetPoint("BOTTOMRIGHT", plus, "BOTTOMRIGHT")
    wheel:SetFrameLevel(f:GetFrameLevel())
    wheel:EnableMouseWheel(true)
    wheel:SetScript("OnMouseWheel", function(_, delta) Step(delta > 0 and 1 or -1) end)
    f:Refresh()
    return f
end

-- A line to type in. onEnter(text) runs on Enter.
function T.Edit(parent, width, text, onEnter, number)
    local e = CreateFrame("EditBox", nil, parent)
    e:SetSize(width, 26)
    T.Fill(e, C.sunken, 1)
    local edge = T.Border(e, C.bronze, 0.9)
    e:SetFontObject(T.Font("body"))
    e:SetAutoFocus(false)
    e:SetTextInsets(8, 8, 0, 0)
    e:SetMaxLetters(number and 6 or 60)
    if number then e:SetNumeric(true) end
    e:SetText(text or "")
    e:SetCursorPosition(0)
    e:SetScript("OnEditFocusGained", function() edge:SetColor(C.teal, 1) end)
    e:SetScript("OnEditFocusLost", function() edge:SetColor(C.bronze, 0.9) end)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
        if onEnter then onEnter(self:GetText()) end
    end)
    return e
end

-- One list to choose from, opened under (or above) the thing you clicked. It
-- belongs to `window`, so the scroll area does not cut it off; a click
-- anywhere else closes it, and so does Escape (out of combat).
-- options = { { icon, text, right, sub, on, pick = function }, ... }, or a
-- function that returns such a list. Two more fields make a list of switches:
--   tick = true / false   a tick box in place of the icon
--   keep = true           the list stays open after the click, repainted
local menu
function T.CloseMenu() if menu then menu.catch:Hide() end end
function T.MenuOpen() return menu ~= nil and menu.catch:IsShown() end

-- Escape closes the open list and nothing else. The game only lets a frame
-- hold a key back outside combat, so in a fight the list leaves the keyboard
-- alone and Escape closes the window as before.
local function MenuKeys(catch)
    if InCombatLockdown() or not catch.SetPropagateKeyboardInput then
        pcall(catch.EnableKeyboard, catch, false)
        return
    end
    if not pcall(catch.SetPropagateKeyboardInput, catch, true) then return end
    catch:SetScript("OnKeyDown", function(self, key)
        if InCombatLockdown() then return end
        if key == "ESCAPE" then
            pcall(self.SetPropagateKeyboardInput, self, false)
            self:Hide()
        else
            pcall(self.SetPropagateKeyboardInput, self, true)
        end
    end)
    pcall(catch.EnableKeyboard, catch, true)
end

function T.Menu(window, anchor, title, options, width)
    width = width or 330
    local list = type(options) == "function" and options() or options
    if not menu then
        local catch = CreateFrame("Button", nil, window)
        catch:SetAllPoints(window)
        T.Strata(catch, "menu")
        catch:RegisterForClicks("AnyUp")
        catch:EnableMouseWheel(true)
        catch:SetScript("OnMouseWheel", function(self) self:Hide() end)
        catch:SetScript("OnClick", function(self) self:Hide() end)
        catch:SetScript("OnHide", function(self) self:Hide() end)       -- also when the window closes
        -- a fight starting with the list open: give the keyboard back at once
        catch:SetScript("OnEvent", function(self) pcall(self.EnableKeyboard, self, false) end)
        pcall(catch.RegisterEvent, catch, "PLAYER_REGEN_DISABLED")
        menu = CreateFrame("Frame", nil, catch)
        menu.catch, menu.rows = catch, {}
        menu:EnableMouse(true)
        menu:SetClampedToScreen(true)
        T.Fill(menu, C.ink, 0.98, "BACKGROUND", -2)
        T.Border(menu, C.bronze, 1)
        menu.title = T.Text(menu, "small")
        menu.title:SetPoint("TOPLEFT", 10, -8)
    end
    menu.title:SetText((title or ""):upper())
    menu:SetWidth(width)
    local y = -26
    for i, o in ipairs(list) do
        local r = menu.rows[i]
        if not r then
            r = CreateFrame("Button", nil, menu)
            r.mark = T.Fill(r, C.teal, 0.22, "BACKGROUND")
            local hl = r:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints()
            hl:SetColorTexture(C.goldL[1], C.goldL[2], C.goldL[3], 0.10)
            r.icon = T.Icon(r, 28)
            r.icon:SetPoint("TOPLEFT", 5, -4)
            r.box = CreateFrame("Frame", nil, r)
            r.box:SetSize(16, 16)
            r.box:SetPoint("TOPLEFT", 11, -10)
            T.Fill(r.box, C.sunken, 1)
            T.Border(r.box, C.bronze, 0.9)
            r.tick = r.box:CreateTexture(nil, "ARTWORK")
            r.tick:SetPoint("TOPLEFT", 3, -3)
            r.tick:SetPoint("BOTTOMRIGHT", -3, 3)
            r.right = T.Text(r, "meta")
            r.right:SetPoint("TOPRIGHT", -8, -6)
            r.text = T.Text(r, "body")
            r.text:SetPoint("TOPLEFT", 42, -5)
            r.text:SetPoint("TOPRIGHT", r.right, "TOPLEFT", -8, 1)
            r.sub = T.Text(r, "meta", "OVERLAY", true)
            r.sub:SetPoint("TOPLEFT", 42, -22)
            menu.rows[i] = r
        end
        local ticked = o.tick ~= nil
        r.icon:SetShown(not ticked)
        r.box:SetShown(ticked)
        if ticked then
            r.tick:SetColorTexture(C.teal[1], C.teal[2], C.teal[3], 1)
            r.tick:SetShown(o.tick and true or false)
        else
            local icon = o.icon or "INV_Misc_QuestionMark"
            r.icon:SetIcon(type(icon) == "string" and not icon:find("\\") and ("Interface\\Icons\\" .. icon) or icon)
        end
        r.text:SetText(o.text)
        r.right:SetText(o.right or "")
        r.sub:SetWidth(width - 60)
        r.sub:SetText(o.sub or "")
        r.mark:SetColorTexture(C.teal[1], C.teal[2], C.teal[3], 0.22)
        r.mark:SetShown(o.on and true or false)
        r.icon:SetEdge(o.on and C.teal or C.bronze, 1)
        local h = math.max(36, 22 + ((o.sub and o.sub ~= "") and math.ceil(r.sub:GetStringHeight() or 13) or 0) + 6)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 5, y)
        r:SetSize(width - 10, h)
        r:SetScript("OnClick", function()
            if o.keep then
                o.pick()
                T.Menu(window, anchor, title, options, width)
            else
                T.CloseMenu()
                o.pick()
            end
        end)
        r:Show()
        y = y - h - 2
    end
    for i = #list + 1, #menu.rows do menu.rows[i]:Hide() end
    menu:SetHeight(-y + 4)
    -- under the line, or above it when there is no room below in the window
    menu:ClearAllPoints()
    local below = (anchor:GetBottom() or 0) - (window:GetBottom() or 0)
    if below < -y + 12 and (window:GetTop() or 0) - (anchor:GetTop() or 0) > below then
        menu:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 3)
    else
        menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -3)
    end
    menu.catch:Show()
    MenuKeys(menu.catch)
    return menu
end

-------------------------------------------------------------------------------
-- The scrollbar of a page: a slim bronze thumb in a sunken track, no arrows.
-- The bar comes from AceGUI's pool, which other addons can share, so
-- UnskinScrollBar puts every part back when the page lets go of it.
-------------------------------------------------------------------------------
local function BarParts(bar)
    local name = bar.GetName and bar:GetName()
    local up = bar.ScrollUpButton or (name and _G[name .. "ScrollUpButton"])
    local down = bar.ScrollDownButton or (name and _G[name .. "ScrollDownButton"])
    local thumb = bar.GetThumbTexture and bar:GetThumbTexture() or bar.ThumbTexture
    return up, down, thumb
end

function T.SkinScrollBar(bar)
    if not bar or bar.sbSkin then return end
    local ok, err = pcall(function()
        local up, down, thumb = BarParts(bar)
        local keep = { points = {} }
        for i = 1, (bar:GetNumPoints() or 0) do keep.points[i] = { bar:GetPoint(i) } end
        keep.width = bar:GetWidth()
        if thumb then
            keep.thumbTex, keep.thumbW, keep.thumbH = thumb:GetTexture(), thumb:GetWidth(), thumb:GetHeight()
            keep.coords = { thumb:GetTexCoord() }
        end
        bar.sbSkin = keep
        if up then keep.up = up:IsShown() up:Hide() end
        if down then keep.down = down:IsShown() down:Hide() end
        -- without the arrows the track can use the whole height
        local parent = bar:GetParent()
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", parent, "TOPRIGHT", 8, -2)
        bar:SetPoint("BOTTOMLEFT", parent, "BOTTOMRIGHT", 8, 2)
        bar:SetWidth(8)
        if thumb then
            thumb:SetColorTexture(C.bronze[1], C.bronze[2], C.bronze[3], 0.95)
            thumb:SetSize(6, 48)
        end
        if not bar.sbTrack then
            bar.sbTrack = bar:CreateTexture(nil, "BACKGROUND", nil, 1)
            bar.sbTrack:SetAllPoints()
            bar.sbTrack:SetColorTexture(C.sunken[1], C.sunken[2], C.sunken[3], 0.9)
            bar.sbEdge = bar:CreateTexture(nil, "BACKGROUND", nil, 2)
            bar.sbEdge:SetPoint("TOPLEFT")
            bar.sbEdge:SetPoint("BOTTOMLEFT")
            bar.sbEdge:SetWidth(1)
            bar.sbEdge:SetColorTexture(C.bronzeD[1], C.bronzeD[2], C.bronzeD[3], 0.9)
        end
        bar.sbTrack:Show()
        bar.sbEdge:Show()
    end)
    if not ok and ns.Diag then ns:Diag("theme.scrollbar", tostring(err)) end
end

function T.UnskinScrollBar(bar)
    local keep = bar and bar.sbSkin
    if not keep then return end
    bar.sbSkin = nil
    pcall(function()
        local up, down, thumb = BarParts(bar)
        if up and keep.up then up:Show() end
        if down and keep.down then down:Show() end
        if bar.sbTrack then bar.sbTrack:Hide() bar.sbEdge:Hide() end
        if thumb then
            if keep.thumbTex then thumb:SetTexture(keep.thumbTex) end
            if keep.coords and #keep.coords >= 4 then thumb:SetTexCoord(unpack(keep.coords)) end
            if keep.thumbW and keep.thumbW > 0 then thumb:SetSize(keep.thumbW, keep.thumbH) end
        end
        if #keep.points > 0 then
            bar:ClearAllPoints()
            for _, p in ipairs(keep.points) do bar:SetPoint(unpack(p)) end
        end
        if keep.width and keep.width > 0 then bar:SetWidth(keep.width) end
    end)
end

-- A row of colours to pick from. options = { { value = ..., color = {r,g,b},
-- text = "tooltip" }, ... }. With `free`, the value is the colour itself and
-- "More" opens the game's own colour picker.
local function SameColor(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for i = 1, 3 do if math.abs((a[i] or 0) - (b[i] or 0)) > 0.005 then return false end end
    return true
end

function T.Swatches(parent, label, options, get, set, free)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(400, 24)
    f.label = T.Text(f, "body")
    f.label:SetPoint("LEFT", 0, 0)
    f.label:SetWidth(T.LABEL_W - 6)
    f.label:SetText(label)
    f.buttons = {}
    for i, o in ipairs(options) do
        local b = CreateFrame("Button", nil, f)
        b:SetSize(20, 20)
        b:SetPoint("LEFT", T.LABEL_W + (i - 1) * 24, 0)
        T.Fill(b, o.color, 1, "ARTWORK")
        b.edge = T.Border(b, C.bronzeD, 1, 1, "OVERLAY")
        b.pick = T.Border(b, { 1, 1, 1 }, 1, 2, "OVERLAY")
        b.value = o.value
        b:SetScript("OnClick", function() set(o.value) f:Refresh() end)
        if o.text then T.Tip(b, o.text) end
        f.buttons[i] = b
    end
    if free then
        local own = CreateFrame("Frame", nil, f)
        own:SetSize(20, 20)
        own:SetPoint("LEFT", T.LABEL_W + #options * 24, 0)
        own.tex = T.Fill(own, { 1, 1, 1 }, 1, "ARTWORK")
        T.Border(own, { 1, 1, 1 }, 1, 2, "OVERLAY")
        f.own = own
        local picker = ColorPickerFrame
        if picker and picker.SetupColorPickerAndShow then
            local more = T.Button(f, "More", "secondary", 52, function()
                local was = get()
                picker:SetupColorPickerAndShow({
                    r = was[1], g = was[2], b = was[3], hasOpacity = false,
                    swatchFunc = function()
                        local r, g, b = picker:GetColorRGB()
                        set({ r, g, b })
                        f:Refresh()
                    end,
                    cancelFunc = function() set(was) f:Refresh() end,
                })
            end, 22)
            more:SetPoint("LEFT", own, "RIGHT", 6, 0)
        end
    end
    function f:Refresh()
        local v, listed = get(), false
        for _, b in ipairs(self.buttons) do
            local on = SameColor(b.value, v)
            b.pick:SetShown(on)
            listed = listed or on
        end
        if self.own then
            self.own:SetShown(not listed)
            self.own.tex:SetColorTexture(v[1], v[2], v[3], 1)
        end
    end
    f:Refresh()
    return f
end

-- Lays controls out top to bottom from (x, y) in `parent`; returns the next y.
function T.Stack(parent, list, x, y, gap)
    for _, w in ipairs(list) do
        w:ClearAllPoints()
        w:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
        y = y - (w:GetHeight() or 22) - (gap or 6)
    end
    return y
end
