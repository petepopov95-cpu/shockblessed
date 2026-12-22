-- Macros.lua: installs Kaladin's curated Shockadin macros into the game's
-- own macro list (account-wide), so the server stores them. Editing
-- WTF\...\macros-cache.txt does not work on Forever: the server copy wins.
--
-- Runs only when you type /sb macros. It never deletes a macro; one that
-- already has a name from the list below is overwritten with the curated text.
local _, ns = ...

local MACRO_SET = 1          -- bump when the list changes
local ICON = 134400          -- question mark = icon follows #showtooltip

-- name, body. Kept under 255 characters each.
local DEFS = {
    { "Judge", "#showtooltip Holy Strike\n/startattack [harm,nodead]\n/cast [harm,nodead] Judgement\n/cast [harm,nodead] Holy Strike" },
    { "HShock", "#showtooltip Holy Shock\n/cast [mod:shift,@player][@mouseover,help,nodead][nodead,exists][@player] Holy Shock" },
    { "Burst", "#showtooltip Holy Shock\n/startattack [harm,nodead]\n/cast Divine Favor\n/cast [harm,nodead] Holy Shock" },
    { "HoJ", "#showtooltip Hammer of Justice\n/stopcasting\n/startattack [harm,nodead]\n/cast [mod:shift,@focus,harm,nodead][@mouseover,harm,nodead][harm,nodead] Hammer of Justice" },
    { "HoW", "#showtooltip Hammer of Wrath\n/startattack [harm,nodead]\n/cast [harm,nodead] Hammer of Wrath" },
    { "Exo", "#showtooltip Exorcism\n/cast [@mouseover,harm,nodead][harm,nodead] Exorcism" },
    { "Seal", "#showtooltip\n/cast [mod:shift] Seal of Wisdom; Seal of Righteousness" },
    { "Heal", "#showtooltip\n/cast [mod:shift,@mouseover,help,nodead][mod:shift,help,nodead][mod:shift,@player] Flash of Light; [@mouseover,help,nodead][help,nodead][@player] Holy Light" },
    { "LoH", "#showtooltip Lay on Hands\n/cast [@mouseover,help,nodead][help,nodead][@player] Lay on Hands" },
    { "Cleanse", "#showtooltip Cleanse\n/cast [@mouseover,help,nodead][help,nodead][@player] Cleanse" },
    { "Purify", "#showtooltip Purify\n/cast [@mouseover,help,nodead][help,nodead][@player] Purify" },
    { "BoP-BoF", "#showtooltip\n/cast [mod:shift,@mouseover,help,nodead][mod:shift,help,nodead][mod:shift,@player] Blessing of Freedom; [@mouseover,help,nodead][help,nodead][@player] Blessing of Protection" },
    { "BoM", "#showtooltip Blessing of Might\n/cast [@mouseover,help,nodead][help,nodead][@player] Blessing of Might" },
    { "BoM6", "#showtooltip Blessing of Might(Rank 6)\n/cast [@mouseover,help,nodead][help,nodead][@player] Blessing of Might(Rank 6)" },
    { "BoW", "#showtooltip Blessing of Wisdom\n/cast [@mouseover,help,nodead][help,nodead][@player] Blessing of Wisdom" },
    { "BoW5", "#showtooltip Blessing of Wisdom(Rank 5)\n/cast [@mouseover,help,nodead][help,nodead][@player] Blessing of Wisdom(Rank 5)" },
    { "Kings", "#showtooltip Blessing of Kings\n/cast [@mouseover,help,nodead][help,nodead][@player] Blessing of Kings" },
    { "GBoK", "#showtooltip Greater Blessing of Kings\n/cast [@mouseover,help,nodead][help,nodead][@player] Greater Blessing of Kings" },
    { "GBoW", "#showtooltip Greater Blessing of Wisdom(Rank 1)\n/cast [@mouseover,help,nodead][help,nodead][@player] Greater Blessing of Wisdom(Rank 1)" },
    { "GBoM", "#showtooltip Greater Blessing of Might(Rank 1)\n/cast [@mouseover,help,nodead][help,nodead][@player] Greater Blessing of Might(Rank 1)" },
    { "Rez", "#showtooltip Redemption\n/cast [@mouseover,help,dead][help,dead] Redemption" },
}

local M = {}
ns.Macros = M
M.DEFS, M.SET = DEFS, MACRO_SET

function M.Install(quiet)
    if InCombatLockdown() then
        ns:AfterCombat("macros", function() M.Install(quiet) end)
        return
    end
    local created, updated, failed = 0, 0, {}
    for _, def in ipairs(DEFS) do
        local name, body = def[1], def[2]
        local idx = GetMacroIndexByName(name)
        local okc, err
        if idx and idx > 0 then
            okc, err = pcall(EditMacro, idx, name, ICON, body)
            if okc then updated = updated + 1 end
        else
            okc, err = pcall(CreateMacro, name, ICON, body, nil)
            if okc then created = created + 1 end
        end
        if not okc then failed[#failed + 1] = name .. ": " .. tostring(err) end
    end

    local summary = ("set %d: %d created, %d updated, %d failed"):format(
        MACRO_SET, created, updated, #failed)
    ns:Diag("macros.install", summary .. (#failed > 0 and (" | " .. table.concat(failed, "; ")) or ""))
    if #failed == 0 then ns.db.macroSet = MACRO_SET end
    if not quiet or #failed > 0 then
        ns:Print("macros " .. summary .. ". Open /macro to see them.")
        for _, f in ipairs(failed) do print("  " .. f) end
    end
end

-- One hint after login until the set has been installed.
local told = false
local function Hint()
    if told or not ns.db or (ns.db.macroSet or 0) >= MACRO_SET then return end
    told = true
    ns:Print(("%d Shockadin macros are ready: type /sb macros to add them to your macro list."):format(#DEFS))
end

ns:RegisterModule("macros", {
    events = {
        PLAYER_ENTERING_WORLD = Hint,
    },
    slash = {
        macros = { desc = "add or refresh the curated Shockadin macros", run = function() M.Install(false) end },
    },
    dump = function()
        return { ("installed set %s of %d"):format(tostring(ns.db and ns.db.macroSet), MACRO_SET) }
    end,
})

-- ---------------------------------------------------------------------------
-- Hover casting: one on-screen switch for the game's own "mouseover cast"
-- setting. While it is on, every spell on the action bars goes to the unit
-- under the cursor when its key or button is pressed (no target change, no
-- macro needed). The game never lets an addon cast without a key or click
-- press, so "hover" picks the target; the press still fires the spell.
local H = {}
ns.Hover = H
local CVAR, CVAR_KEY = "enableMouseoverCast", "mouseoverCastKey"

local function GetCV(name)
    local ok, v = pcall(function()
        if C_CVar and C_CVar.GetCVar then return C_CVar.GetCVar(name) end
        return GetCVar(name)
    end)
    if ok then return v end
end
local function SetCV(name, value)
    return pcall(function()
        if C_CVar and C_CVar.SetCVar then return C_CVar.SetCVar(name, value) end
        return SetCVar(name, value)
    end)
end

function H.Supported() return GetCV(CVAR) ~= nil end
function H.IsOn() return GetCV(CVAR) == "1" end

function H.Set(on, quiet)
    if not H.Supported() then
        ns:Diag("hover.set", "this client has no " .. CVAR .. " setting")
        if not quiet then ns:Print("hover casting: this client has no built-in mouseover cast setting, so only the macros can do it.") end
        return false
    end
    if InCombatLockdown() then
        ns:AfterCombat("hover", function() H.Set(on, quiet) end)
        if not quiet then ns:Print("hover casting switches when the fight ends.") end
        return
    end
    local ok1 = SetCV(CVAR, on and "1" or "0")
    if on then SetCV(CVAR_KEY, "NONE") end          -- no modifier needed
    local now = H.IsOn()
    ns:Diag("hover.set", ("asked %s, set ok %s, reads %s, key %s"):format(tostring(on), tostring(ok1), tostring(GetCV(CVAR)), tostring(GetCV(CVAR_KEY))))
    if ns.cdb then ns.cdb.hover = ns.cdb.hover or {}; ns.cdb.hover.on = now end
    H.Refresh()
    if not quiet then
        if now == (on and true or false) then
            ns:Print(on and "hover casting ON: bar spells go to whatever is under your cursor." or "hover casting OFF: bar spells go to your target.")
        else
            ns:Print("hover casting: the game refused the change (see /sb debug).")
        end
    end
    return now
end
function H.Toggle() return H.Set(not H.IsOn()) end

local btn
function H.Refresh()
    if not btn then return end
    local on = H.IsOn()
    btn.icon:SetDesaturated(not on)
    btn.icon:SetVertexColor(on and 1 or 0.8, on and 1 or 0.8, on and 1 or 0.8)
    btn.ring:SetVertexColor(on and 1 or 0.45, on and 0.82 or 0.4, on and 0.35 or 0.35, 1)
    btn.label:SetText(on and "|cffffd259HOVER|r" or "|cff8a8478target|r")
    if btn.glow then btn.glow:SetShown(on) end
end

function H.Button()
    if btn then return btn end
    local T = ns.Theme
    local db = ns.cdb and ns.cdb.hover or {}
    btn = CreateFrame("Button", "ShockblessedHover", UIParent)
    btn:SetSize(40, 40)
    btn:SetFrameStrata("HIGH")
    btn:SetClampedToScreen(true)
    btn:SetMovable(true)
    btn:RegisterForDrag("LeftButton")
    btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    btn:SetPoint(db.point or "CENTER", UIParent, db.point or "CENTER", db.x or 0, db.y or 110)
    local bg = btn:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.04, 0.06, 0.10, 0.9)
    btn.icon = btn:CreateTexture(nil, "ARTWORK")
    btn.icon:SetPoint("TOPLEFT", 3, -3); btn.icon:SetPoint("BOTTOMRIGHT", -3, 3)
    local art = T and T.ART and T.ART.hover and T.ArtOn() and T.MEDIA and (T.MEDIA .. "sb_hover")
    if art then bg:Hide(); btn.icon:SetAllPoints() end
    btn.icon:SetTexture(art or "Interface\\Icons\\Ability_Marksmanship")
    if not art then btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    btn.ring = btn:CreateTexture(nil, "BORDER"); btn.ring:SetPoint("TOPLEFT", -1, 1); btn.ring:SetPoint("BOTTOMRIGHT", 1, -1)
    btn.ring:SetColorTexture(1, 1, 1, 1)
    if art then btn.ring:Hide() end
    if T and T.Glow then local ok, g = pcall(T.Glow, btn, { 1, 0.82, 0.35 }, 0.55, 76, "CENTER", 0, 0); if ok then btn.glow = g end end
    btn.label = btn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    btn.label:SetPoint("TOP", btn, "BOTTOM", 0, -2)
    btn:SetScript("OnDragStart", function(self) if ns.moving then self:StartMoving() end end)
    btn:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local p, _, _, x, y = self:GetPoint(1)
        ns.cdb.hover = ns.cdb.hover or {}
        ns.cdb.hover.point, ns.cdb.hover.x, ns.cdb.hover.y = p, x, y
    end)
    btn:SetScript("OnClick", function(_, button)
        if ns.moving then return end
        if button == "RightButton" then H.Show(false); ns:Print("hover button hidden. /sb hover show brings it back.") return end
        H.Toggle()
    end)
    btn:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine("Hover casting", 1, 0.82, 0.35)
        GameTooltip:AddLine(H.IsOn() and "On: spells on your bars go to the unit under the cursor." or "Off: spells go to your target.", 1, 1, 1, true)
        GameTooltip:AddLine("Click to switch. Right-click to hide. Move it with Move buttons (/sb move).", 0.7, 0.7, 0.7, true)
        GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() GameTooltip:Hide() end)
    if ns.Mover then ns.Mover.Mark(btn, "hover") end
    H.Refresh()
    return btn
end

function H.Show(show)
    ns.cdb.hover = ns.cdb.hover or {}
    ns.cdb.hover.hidden = not show or nil
    if show then H.Button():Show(); H.Refresh() elseif btn then btn:Hide() end
    H.Note()
end

-- back to the middle of the screen, above everything
function H.Reset()
    ns.cdb.hover = ns.cdb.hover or {}
    local d = ns.cdb.hover
    d.point, d.x, d.y, d.hidden = nil, nil, nil, nil
    local b = H.Button()
    b:ClearAllPoints()
    b:SetPoint("CENTER", UIParent, "CENTER", 0, 110)
    b:Show(); H.Refresh(); H.Note()
end

function H.Note()
    if not btn then ns:Diag("hover.button", "not built") return end
    local ok, text = pcall(function()
        local p, _, _, x, y = btn:GetPoint(1)
        return ("shown %s, at %s %d,%d, size %d, alpha %.1f, supported %s, on %s"):format(tostring(btn:IsShown()), tostring(p),
            x or 0, y or 0, btn:GetWidth() or 0, btn:GetAlpha() or 0, tostring(H.Supported()), tostring(H.IsOn()))
    end)
    ns:Diag("hover.button", ok and text or ("error: " .. tostring(text)))
end

ns:RegisterModule("hover", {
    events = {
        PLAYER_ENTERING_WORLD = function()
            if not ns.cdb then return end
            local db = ns.cdb.hover or {}
            local ok, err = pcall(function()
                if not db.hidden then H.Button():Show() end
                H.Refresh()
            end)
            if ok then H.Note() else ns:Diag("hover.button", "build error: " .. tostring(err)) end
        end,
    },
    slash = {
        hover = { desc = "hover casting: bar spells go to the unit under the cursor", usage = "/sb hover [on|off|show|hide|reset]",
            run = function(arg)
                arg = (arg or ""):lower():match("^%s*(%S*)")
                if arg == "on" then H.Set(true) elseif arg == "off" then H.Set(false)
                elseif arg == "show" then H.Show(true) elseif arg == "hide" then H.Show(false)
                elseif arg == "reset" then H.Reset(); ns:Print("hover button is back in the middle of the screen.")
                else H.Toggle() end
            end },
    },
    dump = function()
        return { ("hover cast: supported %s, on %s, key %s"):format(tostring(H.Supported()), tostring(H.IsOn()), tostring(GetCV(CVAR_KEY))) }
    end,
})

-- ---------------------------------------------------------------------------
-- Move buttons: the one way to move anything Shockblessed puts on screen.
-- Outside this mode every button is locked. /sb move, or "Move buttons" in
-- the window header. Ends by itself when a fight starts.
local V = { marked = {} }
ns.Mover = V

function V.Mark(frame, label)
    if not frame or frame.sbMoveMark then return end
    local t = frame:CreateTexture(nil, "OVERLAY", nil, 7)
    t:SetAllPoints()
    t:SetColorTexture(0.25, 0.85, 0.80, 0.30)
    local fs = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("BOTTOM", frame, "TOP", 0, 2)
    fs:SetText((label or "") .. ": drag me")
    frame.sbMoveMark = { t, fs }
    t:SetShown(ns.moving and true or false); fs:SetShown(ns.moving and true or false)
    V.marked[#V.marked + 1] = frame
end

local banner
local function Banner()
    if banner then return banner end
    banner = CreateFrame("Frame", "ShockblessedMoveBanner", UIParent)
    banner:SetSize(430, 54)
    banner:SetPoint("TOP", UIParent, "TOP", 0, -90)
    banner:SetFrameStrata("DIALOG")
    local bg = banner:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.04, 0.06, 0.10, 0.92)
    local line = banner:CreateTexture(nil, "BORDER"); line:SetPoint("TOPLEFT"); line:SetPoint("TOPRIGHT"); line:SetHeight(2)
    line:SetColorTexture(0.25, 0.85, 0.80, 1)
    local a = banner:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    a:SetPoint("TOPLEFT", 12, -9); a:SetText("Moving Shockblessed buttons")
    local b = banner:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    b:SetPoint("TOPLEFT", a, "BOTTOMLEFT", 0, -4); b:SetText("Drag anything tinted teal. Everything locks again when you click Done.")
    local done = CreateFrame("Button", nil, banner, "UIPanelButtonTemplate")
    done:SetSize(70, 24); done:SetPoint("RIGHT", -10, 0); done:SetText("Done")
    done:SetScript("OnClick", function() V.Set(false) end)
    return banner
end

function V.Set(on, quiet)
    on = on and true or false
    if on and InCombatLockdown() then
        if not quiet then ns:Print("buttons can only be moved out of combat.") end
        return false
    end
    if not on and InCombatLockdown() then
        ns:AfterCombat("mover", function() V.Set(false, true) end)
    end
    ns.moving = on
    -- parts that have their own lock setting follow the mode
    for _, path in ipairs({ "procs.locked", "trinkets.locked", "dashboard.locked" }) do
        pcall(ns.SetOption, ns, path, not on)
    end
    if on then
        -- the big window would cover what you want to drag: close it
        local G = ns.Guide
        if G and G.IsShown and G.Hide then pcall(function() if G:IsShown() then G:Hide() end end) end
        -- make sure everything that can be moved is on screen to be moved
        if ns.Hover and ns.cdb then pcall(ns.Hover.Show, true) end
    end
    for _, f in ipairs(V.marked) do
        local m = f.sbMoveMark
        m[1]:SetShown(on); m[2]:SetShown(on)
    end
    Banner():SetShown(on)
    if ns.Guide and ns.Guide.moveButton and ns.Guide.moveButton.SetSelected then pcall(ns.Guide.moveButton.SetSelected, ns.Guide.moveButton, on) end
    if not quiet then ns:Print(on and "move mode ON: drag the tinted buttons, then click Done (or /sb move)." or "buttons locked.") end
    return true
end
function V.Toggle() return V.Set(not ns.moving) end

ns:RegisterModule("mover", {
    events = {
        PLAYER_ENTERING_WORLD = function() if not ns.moving then V.Set(false, true) end end,   -- always locked when you log in
        PLAYER_REGEN_DISABLED = function() if ns.moving then V.Set(false, true); ns:Print("fight started: buttons locked.") end end,
    },
    slash = {
        move = { desc = "move every Shockblessed button: on, then Done", usage = "/sb move",
            run = function() V.Toggle() end },
    },
    dump = function() return { "move mode: " .. tostring(ns.moving and true or false) } end,
})

-- ---------------------------------------------------------------------------
-- Cursor ring: a glowing ring (and, once its art ships, a small spear-tip
-- mark) that follows the mouse so it is easy to find. An addon cannot replace
-- the game's own pointer; this is drawn around it and never takes clicks.
local K = {}
ns.CursorRing = K
local kf

local function KDB()
    ns.cdb.cursor = ns.cdb.cursor or {}
    return ns.cdb.cursor
end

function K.Build()
    if kf then return kf end
    local T = ns.Theme
    kf = CreateFrame("Frame", "ShockblessedCursor", UIParent)
    kf:SetFrameStrata("TOOLTIP")
    kf:SetSize(64, 64)
    kf:EnableMouse(false)
    local artOn = T and T.ArtOn and T.ArtOn()
    kf.ring = kf:CreateTexture(nil, "ARTWORK")
    kf.ring:SetAllPoints()
    kf.ring:SetBlendMode("ADD")
    if artOn and T.ART.cursor_ring then
        kf.ring:SetTexture(T.MEDIA .. "sb_cursor_ring")
    else
        -- until the painted ring ships: the soft glow, tinted gold
        kf.ring:SetTexture(T and T.MEDIA and (T.MEDIA .. "sb_glow") or "Interface\\Cooldown\\star4")
        kf.ring:SetVertexColor(1, 0.82, 0.35, 0.8)
    end
    -- the drawn pointer: its tip is its top-left corner, like the real one's.
    -- Shown while the game's own pointer is blanked (see K.Pointer).
    kf.mark = kf:CreateTexture(nil, "OVERLAY")
    kf.mark:SetPoint("TOPLEFT", kf, "CENTER", 0, 0)
    kf.mark:Hide()
    local pulse = kf.ring:CreateAnimationGroup()
    local a = pulse:CreateAnimation("Alpha")
    a:SetFromAlpha(1); a:SetToAlpha(0.65); a:SetDuration(0.9)
    pulse:SetLooping("BOUNCE"); pulse:Play()
    local lastX, lastY
    kf:SetScript("OnUpdate", function(self)
        K.Pointer()
        local x, y = GetCursorPosition()
        if x == lastX and y == lastY then return end
        lastX, lastY = x, y
        local s = UIParent:GetEffectiveScale()
        self:ClearAllPoints()
        self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / s, y / s)
    end)
    -- the pointer is hidden while you steer with the mouse held: hide the ring too
    local watch = CreateFrame("Frame")
    watch:SetScript("OnUpdate", function()
        if not kf or KDB().off then return end
        local looking = IsMouselooking and IsMouselooking()
        if looking and kf:IsShown() then kf:Hide() elseif not looking and not kf:IsShown() then kf:Show() end
    end)
    return kf
end

-- The real pointer picture. Research (22 Dec): SetCursor does nothing while
-- the mouse is over the 3D world, and files in Interface\Cursor are ignored.
-- What can work: an invisible full-screen frame that takes mouse MOTION only
-- (clicks and camera drag pass through). While the mouse is "over" it, the
-- game lets SetCursor hold our picture. Modes (cdb.cursor.mode):
--   "swap"  catcher frame, motion also passed on to the world (tooltips, hover)
--   "solo"  catcher frame, motion kept (world shows no tooltip / mouseover)
--   "smart" as solo, but the world is asked what is under the mouse (picture + our own tooltip)
--   "ring"  no pointer swap, only the ring
-- The picture is chosen from what is under the mouse, as far as an addon can tell.
K.NAMES = { "point", "attack", "loot", "speak", "buy", "repair", "trainer", "quest", "questturnin",
    "taxi", "inn", "mail", "interact", "herb", "mine", "skin" }
local catcher, catcherMode
local lastKind, enterCount = nil, 0

function K.Tex(kind)
    local db = KDB()
    local px = db.px == 64 and 64 or 32
    return (ns.Theme and ns.Theme.MEDIA or "Interface\\AddOns\\Shockblessed\\Media\\")
        .. (db.file == "tga" and "sb_curt" or "sb_cur") .. px .. "_" .. kind
end

local TITLE = {
    { "trainer", "trainer" }, { "flight master", "taxi" }, { "gryphon master", "taxi" }, { "hippogryph master", "taxi" },
    { "innkeeper", "inn" }, { "repair", "repair" }, { "armorer", "repair" }, { "blacksmith", "repair" }, { "weaponsmith", "repair" },
    { "merchant", "buy" }, { "vendor", "buy" }, { "supplies", "buy" }, { "goods", "buy" }, { "trade", "buy" }, { "quartermaster", "buy" },
}
local function TipText()
    local out = {}
    for i = 1, 4 do
        local fs = _G["GameTooltipTextLeft" .. i]
        local t = fs and fs.GetText and ns.Plain(fs:GetText())
        if type(t) == "string" then out[#out + 1] = t:lower() end
    end
    return table.concat(out, "\n")
end

function K.Kind()
    local ok, kind = pcall(function()
        if UnitExists("mouseover") then
            if ns.Plain(UnitIsDead("mouseover")) then
                if TipText():find("skinnable", 1, true) then return "skin" end
                return ns.Plain(UnitIsPlayer("mouseover")) and "point" or "loot"
            end
            if ns.Plain(UnitCanAttack("player", "mouseover")) then return "attack" end
            if ns.Plain(UnitIsPlayer("mouseover")) then return "point" end
            local text = TipText()
            for _, pair in ipairs(TITLE) do if text:find(pair[1], 1, true) then return pair[2] end end
            return "speak"
        end
        if GameTooltip and GameTooltip:IsShown() and GameTooltip:GetOwner() == UIParent then
            local text = TipText()
            if text:find("mailbox", 1, true) then return "mail" end
            if text:find("herbalism", 1, true) then return "herb" end
            if text:find("mining", 1, true) then return "mine" end
            return "interact"
        end
        return "point"
    end)
    return ok and kind or "point"
end

local function BuildCatcher(mode)
    if catcher and catcherMode == mode then return catcher end
    if InCombatLockdown() then ns:AfterCombat("cursor-catcher", function() K.Apply() end) return catcher end
    local report = {}
    if not catcher then
        catcher = CreateFrame("Frame", "ShockblessedCursorCatcher", UIParent)
        catcher:SetAllPoints(UIParent)
        catcher:SetFrameStrata("BACKGROUND")
        catcher:SetFrameLevel(0)
        catcher:SetScript("OnEnter", function()
            enterCount = enterCount + 1
            if enterCount <= 3 then ns:Diag("cursor.enter", "catcher got the mouse (" .. tostring(catcherMode) .. ")") end
            lastKind = nil
        end)
        catcher:SetScript("OnLeave", function() lastKind = nil; pcall(SetCursor, nil) end)
    end
    local function try(name, ...)
        local fn = catcher[name]
        if type(fn) ~= "function" then report[#report + 1] = name .. " missing" return false end
        local ok, err = pcall(fn, catcher, ...)
        report[#report + 1] = name .. (ok and " ok" or (" refused: " .. tostring(err)))
        return ok
    end
    try("EnableMouse", false)
    local motion = try("SetMouseMotionEnabled", true) or try("EnableMouseMotion", true)
    try("SetMouseClickEnabled", false)
    local passed = try("SetPropagateMouseMotion", mode == "swap")
    catcherMode = mode
    catcher:SetShown(motion and true or false)
    -- Live finding (22 Dec): if the game refuses the pass-through setting (it
    -- does in combat), the sheet would keep the mouse to itself and hover
    -- casting on the world dies. Never leave it up in that state.
    if mode == "swap" and not passed then
        catcher:Hide()
        pcall(SetCursor, nil)
        if InCombatLockdown() then ns:AfterCombat("cursor.apply", function() K.Apply() end) end
    end
    ns:Diag("cursor.catcher", mode .. ": " .. table.concat(report, "; "))
    return catcher
end

function K.Mode()
    local db = KDB()
    if db.off then return "ring" end
    -- Confirmed live 22 Dec: swap + instant re-blank gives clean changing pictures and keeps
    -- hover casting. solo and smart block the world mouseover (hover casting dies): retired.
    local m = db.mode or "swap"
    if m == "solo" or m == "smart" then m = "swap" end
    return m      -- swap flickered with a black box on Forever (22 Dec): off unless asked for
end

-- Live finding (22 Dec): with the game's software pointer (HardwareCursor 0)
-- a pointer file the game cannot use shows NOTHING instead of a black box.
-- So the real pointer is blanked that way while the catcher has the mouse,
-- and the pointer picture is drawn by us at the mouse position.
function K.Software()
    local ok, v = pcall(function() return (C_CVar and C_CVar.GetCVar and C_CVar.GetCVar("HardwareCursor")) or GetCVar("HardwareCursor") end)
    return ok and tostring(v) == "0"
end
local BLANK = "Interface\\AddOns\\Shockblessed\\Media\\sb_lab_d"
local shownKind
local function Mark(kind)
    if not kf or not kf.mark then return end
    if not kind then if shownKind then shownKind = nil; kf.mark:Hide() end return end
    if kind ~= shownKind then
        shownKind = kind
        kf.mark:SetTexture((ns.Theme and ns.Theme.MEDIA or "Interface\\AddOns\\Shockblessed\\Media\\") .. "sb_curt64_" .. kind)
        kf.mark:Show()
        ns:Diag("cursor.kind", kind)
    end
end

-- "own" mode: your pointer pictures only over Shockblessed's own windows.
local OWN = { "ShockblessedGuide", "ShockblessedReadiness", "ShockblessedStats", "ShockblessedTracker", "ShockblessedRing", "ShockblessedPicker", "ShockblessedCursorLab",
    "ShockblessedTrinketFlyout13", "ShockblessedTrinketFlyout14", "ShockblessedMoveBanner" }
local function OverOwn()
    local g = ns.Guide and ns.Guide.frame
    if g and g.IsShown and g:IsShown() and g:IsMouseOver() then return true end
    for _, name in ipairs(OWN) do
        local f = _G[name]
        if f and f:IsShown() and f:IsMouseOver() then return true end
    end
    return false
end

-- "smart" mode: the catcher keeps the mouse (so the game's pointer stays
-- hidden, as in solo), and what is under the mouse in the world is asked for
-- directly (C_TooltipInfo.GetWorldCursor). That gives the pointer picture and
-- lets us show the tooltip ourselves.
local smartTold, smartTip, smartAt, smartKind = false, false, 0, "point"
local function LineText(line)
    local t = line and ns.Plain(line.leftText)
    return type(t) == "string" and t:lower() or ""
end
local function SmartKind(data)
    local lines = data.lines or {}
    local text = {}
    for i = 1, math.min(#lines, 5) do text[#text + 1] = LineText(lines[i]) end
    text = table.concat(text, "\n")
    local guid = ns.Plain(data.guid)
    local kindOf = type(guid) == "string" and guid:match("^(%a+)") or nil
    if kindOf == "GameObject" or (not guid and #lines > 0) then
        if text:find("mailbox", 1, true) then return "mail" end
        if text:find("herbalism", 1, true) then return "herb" end
        if text:find("mining", 1, true) then return "mine" end
        return "interact"
    end
    if kindOf == "Player" then
        local c = lines[1] and lines[1].leftColor
        local r, g = c and ns.Plain(c.r), c and ns.Plain(c.g)
        if r and g and r > 0.9 and g < 0.3 then return "attack" end
        return "point"
    end
    if text:find("skinnable", 1, true) then return "skin" end
    if text:find("corpse", 1, true) then return "loot" end
    local token = guid and UnitTokenFromGUID and ns.Plain(UnitTokenFromGUID(guid))
    if token then
        if ns.Plain(UnitIsDead(token)) then return "loot" end
        if ns.Plain(UnitCanAttack("player", token)) then return "attack" end
    else
        local c = lines[1] and lines[1].leftColor
        local r, g = c and ns.Plain(c.r), c and ns.Plain(c.g)
        if r and g and r > 0.9 and g < 0.3 then return "attack" end            -- red name: hostile
        if r and g and r > 0.9 and g > 0.7 then return "attack" end            -- yellow name: attackable neutral
    end
    for _, pair in ipairs(TITLE) do if text:find(pair[1], 1, true) then return pair[2] end end
    return "speak"
end
local function SmartTooltip(data)
    if not data then
        if smartTip then smartTip = false; GameTooltip:Hide() end
        return
    end
    pcall(function()
        GameTooltip:SetOwner(UIParent, "ANCHOR_CURSOR_RIGHT", 24, -8)
        GameTooltip:ClearLines()
        for i, line in ipairs(data.lines or {}) do
            local c = line.leftColor
            local r, g, b = c and c.r or 1, c and c.g or 1, c and c.b or 1
            if line.leftText then
                if line.rightText then GameTooltip:AddDoubleLine(line.leftText, line.rightText, r, g, b, r, g, b)
                else GameTooltip:AddLine(line.leftText, r, g, b, i > 1) end
            end
        end
        GameTooltip:Show()
        smartTip = true
    end)
end
local function SmartSample()
    local now = GetTime()
    if now - smartAt < 0.08 then return smartKind end
    smartAt = now
    local ok, data = pcall(function() return C_TooltipInfo and C_TooltipInfo.GetWorldCursor and C_TooltipInfo.GetWorldCursor() end)
    if not smartTold and (not ok or (C_TooltipInfo == nil) or not (C_TooltipInfo and C_TooltipInfo.GetWorldCursor)) then
        smartTold = true
        ns:Print("smart pointer: this client cannot be asked what is under the mouse, so pictures will not change. /sb cursor mode swap goes back.")
    end
    smartState = (not (C_TooltipInfo and C_TooltipInfo.GetWorldCursor)) and "the game has no such question"
        or (not ok and ("refused: " .. tostring(data))) or (type(data) == "table" and data.lines and #data.lines > 0 and "answers") or (smartState == "answers" and "answers" or "asked, no answer yet")
    if ok and type(data) == "table" and data.lines and #data.lines > 0 then
        if not smartTold then smartTold = true; ns:Diag("cursor.smart", "world info available") end
        local okK, kind = pcall(SmartKind, data)
        smartKind = okK and kind or "point"
        if KDB().tips ~= false then SmartTooltip(data) end
    else
        smartKind = "point"
        SmartTooltip(nil)
    end
    return smartKind
end

-- swap mode: the world puts its own pointer back whenever the mouse is on
-- something it can act on. The game says so (CURSOR_CHANGED), and we blank it
-- again at once instead of waiting for the next frame.
local reblank, reblankSeen = 0, 0
local smartState = "not tried"
function K.Reblank()
    if lastKind ~= "blank" or K.Mode() ~= "swap" or KDB().reblank == false then return end
    reblankSeen = reblankSeen + 1
    if reblank >= 3 then return end
    reblank = reblank + 1
    pcall(SetCursor, BLANK)
end
ns:On("CURSOR_CHANGED", function() K.Reblank() end)
ns:On("UPDATE_MOUSEOVER_UNIT", function() K.Reblank() end)

function K.Pointer()
    reblank = 0
    local mode = K.Mode()
    if mode == "own" then
        local ok, over = pcall(OverOwn)
        if ok and over and K.Software() and not (GetCursorInfo and GetCursorInfo()) then
            pcall(SetCursor, BLANK)
            lastKind = "blank"
            Mark("point")
        else
            if lastKind then lastKind = nil; pcall(SetCursor, nil) end
            Mark(nil)
        end
        return
    end
    if mode == "ring" or not catcher or not catcher:IsShown() or not K.Software() then Mark(nil) return end
    local ok, over = pcall(function()
        if catcher.IsMouseMotionFocus then return catcher:IsMouseMotionFocus() end
        return catcher:IsMouseOver()
    end)
    if not ok or not over
        or (GetCursorInfo and GetCursorInfo()) or (SpellIsTargeting and SpellIsTargeting()) or (IsMouselooking and IsMouselooking()) then
        if lastKind then lastKind = nil; pcall(SetCursor, nil) end
        if smartTip then smartTip = false; pcall(GameTooltip.Hide, GameTooltip) end
        Mark(nil)
        return
    end
    pcall(SetCursor, BLANK)
    lastKind = "blank"
    Mark(mode == "smart" and SmartSample() or K.Kind())
end

function K.Apply()
    local db = KDB()
    local mode = K.Mode()
    if mode == "ring" or mode == "own" then
        if catcher then catcher:Hide(); pcall(SetCursor, nil) end
    else
        pcall(BuildCatcher, mode)
        -- the pictures need the game's software pointer: put it in place ourselves at every login
        if not K.Software() and not InCombatLockdown() then
            local ok = pcall(function()
                if C_CVar and C_CVar.SetCVar then C_CVar.SetCVar("HardwareCursor", "0") else SetCVar("HardwareCursor", "0") end
            end)
            ns:Diag("cursor.cvar", "HardwareCursor set to 0: " .. tostring(ok) .. ", now " .. tostring(K.Software()))
        end
        if not K.Software() then ns:Print("pointer pictures need the game's software pointer: type /console HardwareCursor 0 and /reload.") end
    end
    if db.off then if kf then kf:Hide() end return end
    local f = K.Build()
    local size = db.size or 36
    f:SetSize(size, size)
    if f.mark then local m = db.ptr or 36; f.mark:SetSize(m, m) end
    f:Show()
end

ns:RegisterModule("cursor", {
    events = { PLAYER_ENTERING_WORLD = function() if ns.cdb then pcall(K.Apply) end end },
    slash = {
        cursor = { desc = "glowing ring around the mouse pointer", usage = "/sb cursor [on|off|size 20-160|mode swap|mode own|mode ring|px 20-96|reblank on|reblank off]  (no word = show the state)",
            run = function(arg)
                local a, n = (arg or ""):lower():match("^%s*(%S*)%s*(%S*)")
                local db = KDB()
                if a == "on" then db.off = nil
                elseif a == "off" then db.off = true
                elseif a == "size" and tonumber(n) then db.size = math.max(20, math.min(160, tonumber(n)))
                elseif a == "mode" and (n == "swap" or n == "ring" or n == "own") then db.mode = n
                elseif a == "reblank" then if n == "off" then db.reblank = false else db.reblank = nil end
                elseif a == "tips" then if n == "off" then db.tips = false else db.tips = nil end
                elseif a == "px" and tonumber(n) then db.ptr = math.max(20, math.min(96, tonumber(n)))
                elseif a == "file" and (n == "blp" or n == "tga") then db.file = n
                elseif a == "lab" then K.Lab() return
                elseif a == "test" then
                    -- over any window: does the game accept our pointer file at all?
                    ns:Print("pointer test: " .. tostring(select(2, pcall(SetCursor, K.Tex("attack")))) .. " (hold the mouse over a Shockblessed window)")
                    return
                elseif a == "toggle" then db.off = not db.off or nil end
                K.Apply()
                ns:Print("cursor ring " .. (db.off and "off" or ("on, size " .. (db.size or 36))) .. ("; pointer mode %s, drawn at %s px, software pointer %s"):format(K.Mode(), tostring(db.ptr or 36), K.Software() and "on" or "off")
                    .. "; smart: " .. smartState .. "; pointer put back by the game " .. reblankSeen .. " times")
            end },
    },
    dump = function() local db = ns.cdb and ns.cdb.cursor or {} return { ("cursor ring: %s, size %s"):format(db.off and "off" or "on", tostring(db.size or 36)) } end,
})

-- ---------------------------------------------------------------------------
-- Pointer lab (/sb cursor lab): a small window of numbered squares. Holding
-- the mouse over a square asks the game to show one test pointer file; the
-- square that shows the coin pouch (not a black box, not the gauntlet) names
-- the file format this client accepts for SetCursor.
local LAB = {
    { "1", "sb_lab_a", "BLP raw 32" }, { "2", "sb_lab_b", "BLP palette 32" }, { "3", "sb_lab_c", "BLP palette+mips 32" },
    { "4", "sb_lab_d", "TGA 32" }, { "5", "sb_lab_e", "BLP palette 64" }, { "6", "sb_lab_f", "TGA 64" },
    { "7", "sb_lab_g", "BLP palette 128" }, { "8", "sb_lab_d.tga", "TGA 32 with .tga" }, { "9", "sb_lab_b.blp", "BLP palette 32 with .blp" },
    { "A", "ATTACK_CURSOR", "game's own sword (control)", true }, { "B", "Interface\\Cursor\\Taxi", "game's own boot/wing (control)", true },
    { "C", "Interface\\Cursor\\sb_lab_b", "game folder: BLP palette 32", true },
    { "D", "Interface\\Cursor\\sb_lab_a", "game folder: BLP raw 32", true },
    { "E", "Interface\\Cursor\\sb_lab_d", "game folder: TGA 32", true },
    { "F", "Interface\\Cursor\\sb_lab_e", "game folder: BLP palette 64", true },
}
local lab
function K.Lab()
    if lab then lab:SetShown(not lab:IsShown()) return lab end
    local media = (ns.Theme and ns.Theme.MEDIA) or "Interface\\AddOns\\Shockblessed\\Media\\"
    lab = CreateFrame("Frame", "ShockblessedCursorLab", UIParent)
    lab:SetSize(4 * 74 + 20, 4 * 74 + 64)
    lab:SetPoint("CENTER", 0, 60)
    lab:SetFrameStrata("DIALOG")
    lab:EnableMouse(true)
    local bg = lab:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetColorTexture(0.05, 0.07, 0.11, 0.96)
    local title = lab:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 12, -8); title:SetText("Pointer test: hold the mouse on each square")
    local sub = lab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -3); sub:SetText("Which squares turn the pointer into a coin pouch?")
    local close = CreateFrame("Button", nil, lab, "UIPanelCloseButton"); close:SetPoint("TOPRIGHT", 2, 2)
    lab.note = lab:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    lab.note:SetPoint("BOTTOMLEFT", 12, 8)
    for i, def in ipairs(LAB) do
        local b = CreateFrame("Frame", nil, lab)
        b:SetSize(66, 66)
        b:SetPoint("TOPLEFT", 12 + ((i - 1) % 4) * 74, -44 - math.floor((i - 1) / 4) * 74)
        b:EnableMouse(true)
        local t = b:CreateTexture(nil, "BACKGROUND"); t:SetAllPoints(); t:SetColorTexture(0.16, 0.22, 0.30, 1)
        local n = b:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge"); n:SetPoint("CENTER"); n:SetText(def[1])
        local path = def[4] and def[2] or (media .. def[2])
        b:SetScript("OnEnter", function()
            local ok, res = pcall(SetCursor, path)
            lab.note:SetText(def[1] .. ": " .. def[3] .. (ok and "" or "  (refused)"))
            ns:Diag("cursor.lab." .. def[1], def[3] .. " -> " .. tostring(ok) .. " " .. tostring(res))
        end)
        b:SetScript("OnLeave", function() pcall(SetCursor, nil); lab.note:SetText("") end)
    end
    return lab
end

-- ---------------------------------------------------------------------------
-- Hover casting, second way. The game's own mouseover setting already covers
-- party frames, raid frames and nameplates (all of them set "mouseover").
-- Where that setting does not exist, the same is done on the standard action
-- buttons: a secure state driver points their "unit" at mouseover while
-- something is under the mouse, and clears it otherwise. Works in combat;
-- can only be switched on or off out of combat.
local BARS = { "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarRightButton",
    "MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button" }
local driver, driverOn, driverCount = nil, false, 0

function H.Driver(on)
    if InCombatLockdown() then ns:AfterCombat("hover-driver", function() H.Driver(on) end) return end
    local ok, err = pcall(function()
        if not driver then
            driver = CreateFrame("Frame", "ShockblessedHoverDriver", UIParent, "SecureHandlerStateTemplate")
            driverCount = 0
            for _, bar in ipairs(BARS) do
                for i = 1, 12 do
                    local b = _G[bar .. i]
                    if b and b.SetAttribute then
                        driverCount = driverCount + 1
                        driver:SetFrameRef("b" .. driverCount, b)
                    end
                end
            end
            driver:SetAttribute("n", driverCount)
            driver:SetAttribute("_onstate-sbhover", [[
                local unit = (newstate == "1") and "mouseover" or nil
                for i = 1, self:GetAttribute("n") do
                    local b = self:GetFrameRef("b" .. i)
                    if b then b:SetAttribute("unit", unit) end
                end
            ]])
        end
        if on then
            RegisterStateDriver(driver, "sbhover", "[@mouseover,exists,nodead] 1; 0")
        else
            UnregisterStateDriver(driver, "sbhover")
            driver:SetAttribute("state-sbhover", "0")
        end
        driverOn = on and true or false
    end)
    ns:Diag("hover.driver", ok and ("%s on %d buttons"):format(on and "on" or "off", driverCount) or ("error: " .. tostring(err)))
    return ok
end

-- Which way is in use: the game setting when it exists, else the driver.
local baseSet, baseIsOn = H.Set, H.IsOn
function H.IsOn()
    if H.Supported() then return baseIsOn() end
    return driverOn
end
function H.Set(on, quiet)
    if H.Supported() then return baseSet(on, quiet) end
    if InCombatLockdown() then
        ns:AfterCombat("hover", function() H.Set(on, quiet) end)
        if not quiet then ns:Print("hover casting switches when the fight ends.") end
        return
    end
    local ok = H.Driver(on)
    if ns.cdb then ns.cdb.hover = ns.cdb.hover or {}; ns.cdb.hover.driver = (ok and on) and true or nil end
    H.Refresh()
    if not quiet then
        ns:Print(ok and (on and "hover casting ON (my own way, the game has no setting for it): bar spells go to whatever is under your cursor, including party frames, raid frames and nameplates."
            or "hover casting OFF: bar spells go to your target.") or "hover casting could not be set up (see /sb debug).")
    end
    return ok and on
end
ns:On("PLAYER_ENTERING_WORLD", function()
    if ns.cdb and ns.cdb.hover and ns.cdb.hover.driver and not H.Supported() and not driverOn then H.Driver(true); H.Refresh() end
end)
