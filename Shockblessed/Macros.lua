-- Macros.lua: Kaladin's curated Shockadin macros for the game's own macro
-- list (account-wide), so the server stores them. Editing
-- WTF\...\macros-cache.txt does not work on Forever: the server copy wins.
--
-- Nothing here runs by itself. The set is installed only when you ask:
-- /sb macros, or the button in Settings > Buttons. It is for paladins only,
-- makes one attempt per request, checks for free slots first, never deletes
-- a macro, and saves every macro it replaces so that /sb macros undo can put
-- it back (ShockblessedDB.macroBackup).
local _, ns = ...

local MACRO_SET = 1          -- the version of the list below
local ICON = 134400          -- question mark = icon follows #showtooltip
local ACCOUNT_SLOTS = 120    -- account macros live in indexes 1..120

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

function M.IsPaladin()
    local ok, _, class = pcall(UnitClass, "player")
    return ok and class == "PALADIN"
end

-- Looks before it touches anything. Returns the plan, or nil and a reason.
--   plan.create   names that need a new account slot
--   plan.replace  { index, name, icon, body } of your macros that will be overwritten
--   plan.same     how many are already the curated text
--   plan.skipped  names taken by one of your character macros (left alone)
local function Plan()
    local plan = { create = {}, replace = {}, same = 0, skipped = {} }
    for _, def in ipairs(DEFS) do
        local name, body = def[1], def[2]
        local idx = GetMacroIndexByName(name) or 0
        if idx > ACCOUNT_SLOTS then
            plan.skipped[#plan.skipped + 1] = name
        elseif idx > 0 then
            local n, icon, text = GetMacroInfo(idx)
            if text == body then
                plan.same = plan.same + 1
            else
                plan.replace[#plan.replace + 1] = { index = idx, name = n or name, icon = icon, body = text or "", def = def }
            end
        else
            plan.create[#plan.create + 1] = def
        end
    end
    local account = GetNumMacros()
    plan.free = ACCOUNT_SLOTS - (tonumber(account) or 0)
    return plan
end

--- Installs the set. Only ever called because you asked (the command or the
--- Settings button). One attempt: whatever happens, it does not try again
--- by itself.
function M.Install()
    if not M.IsPaladin() then
        ns:Print("the macro set is for paladins. Nothing was changed.")
        return false
    end
    if InCombatLockdown() then
        ns:Print("macros cannot be changed in a fight. Nothing was changed; ask again after it.")
        return false
    end
    local ok, plan = pcall(Plan)
    if not ok then
        ns:Diag("macros.install", "could not read the macro list: " .. tostring(plan))
        ns:Print("the macro list could not be read. Nothing was changed (see /sb debug).")
        return false
    end
    if ns.db then ns.db.macroSet = MACRO_SET end        -- the attempt is on record, whatever follows
    if #plan.create > plan.free then
        ns:Diag("macros.install", ("needs %d free slots, has %d"):format(#plan.create, plan.free))
        ns:Print(("the macro set needs %d free account macro slots and you have %d. Nothing was changed. Free some in /macro, then /sb macros."):format(#plan.create, plan.free))
        return false
    end

    -- Save what will be overwritten BEFORE the first write. A macro that still
    -- holds the curated text from an earlier install keeps its older saved
    -- original, so installing twice never loses what was yours.
    local old = type(ns.db.macroBackup) == "table" and ns.db.macroBackup.items or {}
    local kept = {}
    for _, e in ipairs(old) do if type(e) == "table" and e.name then kept[e.name] = e end end
    local items = {}
    for _, r in ipairs(plan.replace) do
        items[#items + 1] = { name = r.name, icon = r.icon, body = r.body }
        kept[r.name] = nil
    end
    for _, def in ipairs(DEFS) do
        if kept[def[1]] then items[#items + 1] = kept[def[1]] end
    end
    ns.db.macroBackup = { at = time(), set = MACRO_SET, items = items }

    local created, updated, failed = 0, 0, {}
    for _, r in ipairs(plan.replace) do
        local okE, err = pcall(EditMacro, r.index, r.def[1], ICON, r.def[2])
        if okE then updated = updated + 1 else failed[#failed + 1] = r.def[1] .. ": " .. tostring(err) end
    end
    for _, def in ipairs(plan.create) do
        local okC, err = pcall(CreateMacro, def[1], ICON, def[2], nil)
        if okC then created = created + 1 else failed[#failed + 1] = def[1] .. ": " .. tostring(err) end
    end

    local summary = ("set %d: %d added, %d replaced (saved first), %d already in place, %d left alone, %d failed"):format(
        MACRO_SET, created, updated, plan.same, #plan.skipped, #failed)
    ns:Diag("macros.install", summary .. (#failed > 0 and (" | " .. table.concat(failed, "; ")) or ""))
    ns:Print("macros " .. summary .. ". Open /macro to see them.")
    if updated > 0 then ns:Print(("%d of your own macros were replaced. /sb macros undo puts them back."):format(updated)) end
    if #plan.skipped > 0 then
        ns:Print("left alone, because a character macro of yours has the name: " .. table.concat(plan.skipped, ", "))
    end
    for _, f in ipairs(failed) do print("  " .. f) end
    return #failed == 0
end

--- Puts back every macro the install replaced. Macros the set added stay:
--- nothing is ever deleted for you.
function M.Undo()
    local backup = ns.db and ns.db.macroBackup
    if type(backup) ~= "table" or type(backup.items) ~= "table" or #backup.items == 0 then
        ns:Print("there is nothing to undo: no macro of yours was replaced.")
        return false
    end
    if InCombatLockdown() then
        ns:Print("macros cannot be changed in a fight. Ask again after it.")
        return false
    end
    local restored, failed, left = 0, {}, {}
    for _, e in ipairs(backup.items) do
        local okR, err = pcall(function()
            local idx = GetMacroIndexByName(e.name) or 0
            if idx > 0 and idx <= ACCOUNT_SLOTS then
                EditMacro(idx, e.name, e.icon or ICON, e.body or "")
            else
                local account = GetNumMacros()
                if ACCOUNT_SLOTS - (tonumber(account) or 0) < 1 then error("no free macro slot") end
                CreateMacro(e.name, e.icon or ICON, e.body or "", nil)
            end
        end)
        if okR then restored = restored + 1 else
            failed[#failed + 1] = tostring(e.name) .. ": " .. tostring(err)
            left[#left + 1] = e
        end
    end
    -- what could not be put back stays saved for another try
    if #left > 0 then backup.items = left else ns.db.macroBackup = nil end
    ns:Diag("macros.undo", ("%d restored, %d failed"):format(restored, #failed))
    ns:Print(("macros: %d of your own put back%s. Macros the set added are still in /macro; delete them there if you do not want them."):format(
        restored, #failed > 0 and (", " .. #failed .. " failed and are still saved") or ""))
    for _, f in ipairs(failed) do print("  " .. f) end
    return #failed == 0
end

-- One line at login, only while the set has never been installed (or
-- refused) on this account, and only for a paladin.
local hinted = false
local function Hint()
    if hinted or not ns.db or ns.db.macroSet ~= nil then return end
    hinted = true
    if not M.IsPaladin() then return end
    C_Timer.After(6, function()
        if ns.db.macroSet ~= nil then return end
        ns:Print(("a set of %d Shockadin macros is ready. /sb macros installs it: nothing is deleted, and /sb macros undo puts your own back."):format(#DEFS))
    end)
end

ns:RegisterModule("macros", {
    events = {
        PLAYER_ENTERING_WORLD = Hint,
    },
    slash = {
        macros = { desc = "install the Shockadin macros, or 'undo' to put your own back", usage = "/sb macros [undo]",
            run = function(arg)
                local a = (arg or ""):lower():match("^%s*(%S*)")
                if a == "undo" then M.Undo() else M.Install() end
            end },
    },
    dump = function()
        local b = ns.db and ns.db.macroBackup
        return { ("installed set %s of %d, %d of your macros saved for undo"):format(tostring(ns.db and ns.db.macroSet), MACRO_SET,
            type(b) == "table" and type(b.items) == "table" and #b.items or 0) }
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
    -- a thing that stays on screen: under the main window, like the rest (Theme.STRATA)
    btn:SetFrameStrata(T and T.STRATA and T.STRATA.hud or "MEDIUM")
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

-- back to the middle of the screen, and shown again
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
--
-- While it is on, each item carries a handle on top of it:
--   drag          moves it
--   mouse wheel   one step up or down; with Shift, left or right
--   right-click   that item goes back to its default place
-- The banner has Done (keep; Escape does the same) and Cancel (everything
-- back to where it was when the mode started). Leaving the mode puts back
-- what it borrowed: a hover button you had hidden is hidden again, and the
-- window reopens on the page it was on.
local V = { marked = {} }
ns.Mover = V

-- A teal tint and a name on a frame while the mode is on. Called by the
-- modules that own the frames.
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

local function Cmd(name, arg)
    return function()
        local c = ns.commands[name]
        if c then c.run(arg) end
    end
end

-- Everything that can be moved. frame() finds it (most are built on demand,
-- so it may not exist yet); drag(f) is the part that carries the item's own
-- drag scripts when that is not the frame itself; reset puts it back to its
-- default place (true as second result = the place still has to be saved).
local ITEMS = {
    { key = "hover", label = "Hover button", frame = function() return _G.ShockblessedHover end,
        reset = function(f) f:ClearAllPoints() f:SetPoint("CENTER", UIParent, "CENTER", 0, 110) return true end },
    { key = "ring", label = "Consumables ring", frame = function() return _G.ShockblessedRingButton end, reset = Cmd("ring", "reset") },
    { key = "dash", label = "Ready square", frame = function() return _G.ShockblessedDashboard end,
        drag = function(f) return f.grab end, reset = Cmd("dash", "reset"),
        -- it can also be reshaped, so Cancel puts back more than its place
        snapshot = function() return ns.Dashboard.Snapshot() end, restore = function(s) return ns.Dashboard.Restore(s) end },
    { key = "trinkets", label = "Trinket bar", frame = function() return _G.ShockblessedTrinketBar end,
        drag = function(f) return f.drag end, reset = Cmd("trinkets", "reset") },
    { key = "icon", label = "Revelation icon", frame = function() return _G.ShockblessedProcIcon end,
        reset = function(f) f:ClearAllPoints() f:SetPoint("CENTER", UIParent, "CENTER", 0, 180) return true end },
    { key = "bubble", label = "Bubble warning", frame = function() return _G.ShockblessedBubbleWarning end, reset = Cmd("bubble", "reset") },
    { key = "stats", label = "Stats window", frame = function() return _G.ShockblessedStats end,
        reset = function(f) f:ClearAllPoints() f:SetPoint("RIGHT", UIParent, "RIGHT", -40, 0) return true end },
    { key = "tracker", label = "Activity tracker", frame = function() return _G.ShockblessedTracker end,
        reset = function(f) f:ClearAllPoints() f:SetPoint("RIGHT", UIParent, "RIGHT", -300, 120) return true end },
}
for _, key in ipairs({ "emblem", "vengeance", "soulforge" }) do
    ITEMS[#ITEMS + 1] = { key = "proc_" .. key, label = key:sub(1, 1):upper() .. key:sub(2) .. " icon",
        frame = function() return _G["ShockblessedProc_" .. key] end,
        reset = function()
            if ns.cdb and type(ns.cdb.procPoints) == "table" then ns.cdb.procPoints[key] = nil end
            if ns.Procs and ns.Procs.Refresh then ns.Procs.Refresh() end
        end }
end

-- Every module saves its place in its own OnDragStop. Running the item's own
-- start and stop scripts back to back saves the place it has now, in exactly
-- the form a real drag would, without this file knowing where each one keeps it.
local function Save(item, f)
    local d = (item.drag and item.drag(f)) or f
    if not (d and d.GetScript) then return end
    local start, stop = d:GetScript("OnDragStart"), d:GetScript("OnDragStop")
    -- (a hidden item is not picked up; its stop script alone saves the place)
    if start and d:IsVisible() then pcall(start, d, "LeftButton") end
    if stop then pcall(stop, d) end
end

local function Place(f, p)
    f:ClearAllPoints()
    f:SetPoint(p[1] or "CENTER", p[2] or UIParent, p[3] or p[1] or "CENTER", p[4] or 0, p[5] or 0)
end

local function Nudge(item, f, dx, dy)
    if InCombatLockdown() or not ns.moving then return end
    local p = { f:GetPoint(1) }
    if not p[1] then return end
    p[4], p[5] = (p[4] or 0) + dx, (p[5] or 0) + dy
    Place(f, p)
    Save(item, f)
end

local function ResetOne(item, f)
    if InCombatLockdown() then return false end
    local ok, save = pcall(item.reset, f)
    if not ok then ns:Diag("mover.reset", item.key .. ": " .. tostring(save)) return false end
    if save then Save(item, f) end
    return true
end

--- Puts one item back to its default place, by key ("stats", "tracker",
--- "hover", ...). Works outside move mode too; Settings uses it.
function V.ResetItem(key)
    for _, item in ipairs(ITEMS) do
        if item.key == key then
            local f = item.frame()
            if not f then return false end
            local was = ns.moving
            ns.moving = true                -- the items' own drag scripts ask for it
            local ok = ResetOne(item, f)
            ns.moving = was
            return ok
        end
    end
    return false
end

-- The handle: an invisible button over the item, made once per item.
local function Handle(item, f)
    if f.sbMoveHandle then return f.sbMoveHandle end
    local h = CreateFrame("Button", nil, f)
    local over = (item.drag and item.drag(f)) or f
    h:SetAllPoints(over)
    h:SetFrameLevel((over:GetFrameLevel() or 1) + 10)
    h:RegisterForClicks("RightButtonUp")
    h:RegisterForDrag("LeftButton")
    h:EnableMouseWheel(true)
    local hl = h:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints()
    hl:SetColorTexture(1, 0.84, 0.45, 0.18)
    local function StopDrag(self)
        if not self.dragging then return end
        self.dragging = nil
        local d = (item.drag and item.drag(f)) or f
        local s = d:GetScript("OnDragStop")
        if s then pcall(s, d) end
    end
    h:SetScript("OnDragStart", function(self)
        if InCombatLockdown() or not ns.moving then return end
        local d = (item.drag and item.drag(f)) or f
        local s = d:GetScript("OnDragStart")
        if s then
            self.dragging = true
            pcall(s, d, "LeftButton")
        end
    end)
    h:SetScript("OnDragStop", StopDrag)
    -- A fight starting in the middle of a drag: the mode ends inside the
    -- "fight started" event, where the game still allows the item to be let go.
    h:SetScript("OnHide", StopDrag)
    h:SetScript("OnMouseWheel", function(_, delta)
        if IsShiftKeyDown() then Nudge(item, f, delta, 0) else Nudge(item, f, 0, delta) end
    end)
    h:SetScript("OnClick", function(_, button)
        if button == "RightButton" and ns.moving and ResetOne(item, f) then
            ns:Print(item.label:lower() .. " is back in its default place.")
        end
    end)
    h:SetScript("OnEnter", function(self)
        local T = ns.Theme
        if T and T.TipAt then T.TipAt(self, "down") else GameTooltip:SetOwner(self, "ANCHOR_BOTTOM") end
        GameTooltip:SetText(item.label, 1, 0.82, 0)
        GameTooltip:AddLine("Drag to move.", 0.93, 0.89, 0.81)
        GameTooltip:AddLine("Mouse wheel: one step up or down. With Shift: left or right.", 0.93, 0.89, 0.81, true)
        GameTooltip:AddLine("Right-click: back to its default place.", 0.93, 0.89, 0.81, true)
        GameTooltip:Show()
    end)
    h:SetScript("OnLeave", function() GameTooltip:Hide() end)
    h:Hide()
    f.sbMoveHandle = h
    return h
end

local banner
local function Banner()
    if banner then return banner end
    local T = ns.Theme
    banner = CreateFrame("Frame", "ShockblessedMoveBanner", UIParent)
    banner:SetSize(560, 62)
    banner:SetPoint("TOP", UIParent, "TOP", 0, -90)
    T.Strata(banner, "flyout")
    banner:EnableMouse(true)
    T.FloatFrame(banner, 0.92)
    local a = T.Text(banner, "card")
    a:SetPoint("TOPLEFT", 16, -10)
    a:SetText("Moving Shockblessed buttons")
    local b = T.Text(banner, "meta")
    b:SetPoint("TOPLEFT", a, "BOTTOMLEFT", 0, -5)
    b:SetText("Drag a tinted item. Wheel: one step (Shift: sideways). Right-click: default place.")
    local done = T.Button(banner, "Done", "primary", 70, function() V.Set(false) end, 26)
    done:SetPoint("TOPRIGHT", -12, -8)
    T.Tip(done, "Done", "Keeps the new places and locks everything again. Escape does the same.")
    local cancel = T.Button(banner, "Cancel", "secondary", 70, function() V.Cancel() end, 26)
    cancel:SetPoint("RIGHT", done, "LEFT", -6, 0)
    T.Tip(cancel, "Cancel", "Puts everything back where it was when you started, then locks it.")
    -- Escape = Done: the game hides this frame, and hiding it ends the mode
    table.insert(UISpecialFrames, "ShockblessedMoveBanner")
    banner:Hide()
    banner:SetScript("OnHide", function() if ns.moving then V.Set(false) end end)
    return banner
end

-- what the mode found when it started, put back when it ends
local entry

local function Enter()
    entry = { places = {}, shapes = {} }
    -- the big window would cover what you want to drag: it steps aside
    local G = ns.Guide
    if G and G.IsShown then
        pcall(function()
            if G:IsShown() then
                entry.tab = G.tab
                G:Hide()
            end
        end)
    end
    -- the hover button is shown for the length of the mode even if you hid
    -- it; the saved choice is not touched
    if ns.Hover and ns.cdb then
        entry.hoverHidden = (ns.cdb.hover or {}).hidden and true or false
        pcall(function() ns.Hover.Button():Show() ns.Hover.Refresh() end)
    end
    for _, item in ipairs(ITEMS) do
        local ok, f = pcall(item.frame)
        if ok and f then
            local okp, p = pcall(function() return { f:GetPoint(1) } end)
            if item.snapshot then entry.shapes[item.key] = item.snapshot()
            elseif okp and p[1] then entry.places[item.key] = p end
            local okh, h = pcall(Handle, item, f)
            if okh and h then h:Show() end
        end
    end
end

local function Leave()
    for _, item in ipairs(ITEMS) do
        local ok, f = pcall(item.frame)
        if ok and f and f.sbMoveHandle then f.sbMoveHandle:Hide() end
    end
    local e = entry
    entry = nil
    if not e then return end
    if e.hoverHidden then
        local b = _G.ShockblessedHover
        if b then b:Hide() end
    end
    -- back to the page you came from, but never into the start of a fight.
    -- One frame later: Escape closes every special window in the same pass.
    if e.tab and not InCombatLockdown() then
        C_Timer.After(0, function()
            if ns.moving or InCombatLockdown() then return end
            local G = ns.Guide
            if G and G.SelectTab then pcall(G.SelectTab, G, e.tab) end
        end)
    end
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
    local was = ns.moving and true or false
    ns.moving = on
    -- parts that have their own lock setting follow the mode
    for _, path in ipairs({ "procs.locked", "trinkets.locked", "dashboard.locked" }) do
        pcall(ns.SetOption, ns, path, not on)
    end
    for _, f in ipairs(V.marked) do
        local m = f.sbMoveMark
        m[1]:SetShown(on); m[2]:SetShown(on)
    end
    if on and not was then
        local ok, err = pcall(Enter)
        if not ok then ns:Diag("mover.enter", tostring(err)) end
    elseif not on then
        local ok, err = pcall(Leave)
        if not ok then ns:Diag("mover.leave", tostring(err)) end
    end
    if on or banner then Banner():SetShown(on) end
    if ns.Guide and ns.Guide.moveButton and ns.Guide.moveButton.SetSelected then pcall(ns.Guide.moveButton.SetSelected, ns.Guide.moveButton, on) end
    if not quiet then
        ns:Print(on and "move mode ON: drag the tinted items, then click Done (Escape and /sb move do the same). Cancel puts them back."
            or "buttons locked.")
    end
    return true
end
function V.Toggle() return V.Set(not ns.moving) end

--- Ends the mode and puts every item back where it was when it started.
function V.Cancel()
    if not ns.moving then return false end
    if InCombatLockdown() then return V.Set(false) end
    local n = 0
    for _, item in ipairs(ITEMS) do
        local p = entry and entry.places[item.key]
        local ok, f = pcall(item.frame)
        local shape = entry and entry.shapes[item.key]
        if shape then
            local okr, changed = pcall(item.restore, shape)
            if not okr then ns:Diag("mover.restore", item.key .. ": " .. tostring(changed)) end
            if okr and changed then n = n + 1 end
        elseif p and ok and f then
            local now = { f:GetPoint(1) }
            if now[1] ~= p[1] or now[2] ~= p[2] or now[3] ~= p[3]
                or math.abs((now[4] or 0) - (p[4] or 0)) > 0.01 or math.abs((now[5] or 0) - (p[5] or 0)) > 0.01 then
                pcall(Place, f, p)
                pcall(Save, item, f)
                n = n + 1
            end
        end
    end
    V.Set(false, true)
    ns:Print(n > 0 and ("move cancelled: %d back where they were. Buttons locked."):format(n) or "move cancelled: nothing had moved. Buttons locked.")
    return true
end

ns:RegisterModule("mover", {
    events = {
        PLAYER_ENTERING_WORLD = function() if not ns.moving then V.Set(false, true) end end,   -- always locked when you log in
        PLAYER_REGEN_DISABLED = function() if ns.moving then V.Set(false, true); ns:Print("fight started: buttons locked where they are.") end end,
    },
    slash = {
        move = { desc = "move every Shockblessed button: on, then Done", usage = "/sb move",
            run = function() V.Toggle() end },
    },
    dump = function() return { "move mode: " .. tostring(ns.moving and true or false) } end,
})

-- ---------------------------------------------------------------------------
-- Cursor ring: a glowing ring that follows the mouse so it is easy to find.
--
-- The rule (22 Dec review): the game owns the pointer, the addon owns the
-- ring. The ring is drawn around the real pointer, never takes clicks, hides
-- while you steer with the mouse held and over Shockblessed's own windows,
-- and pulses once when a fight starts or when you shake the mouse.
--
-- Earlier versions swapped the game's pointer for a painted one over the
-- world. An addon cannot hold the pointer there: the game kept putting its
-- own back, which flickered, and it needed the software pointer for every
-- login. That is gone. One optional mode is left (cdb.cursor.mode):
--   "ring"  the default: only the ring, the pointer is the game's own
--   "own"   a painted pointer over Shockblessed's own windows only. It needs
--           the game's software pointer (HardwareCursor 0), which follows the
--           mouse a little late and can flicker; the setting says so. Leaving
--           this mode gives the hardware pointer back.
local K = {}
ns.CursorRing = K
local kf, driver

local function KDB()
    ns.cdb.cursor = ns.cdb.cursor or {}
    return ns.cdb.cursor
end

local function GetHW()
    local ok, v = pcall(function() return (C_CVar and C_CVar.GetCVar and C_CVar.GetCVar("HardwareCursor")) or GetCVar("HardwareCursor") end)
    return ok and v ~= nil and tostring(v) or nil
end
function K.Software() return GetHW() == "0" end

-- The pointer setting is the game's, so it is only written when a mode
-- needs it or stops needing it, never as a habit at login.
local function SetHW(value, why)
    if GetHW() == value then return true end
    if InCombatLockdown() then
        ns:AfterCombat("cursor-hw", function() SetHW(value, why) end)
        return false
    end
    local ok = pcall(function()
        if C_CVar and C_CVar.SetCVar then C_CVar.SetCVar("HardwareCursor", value) else SetCVar("HardwareCursor", value) end
    end)
    ns:Diag("cursor.cvar", ("HardwareCursor set to %s (%s): %s, now %s"):format(value, why, tostring(ok), tostring(GetHW())))
    return ok
end

function K.Mode()
    return KDB().mode == "own" and "own" or "ring"
end

-- Once per character: the retired modes become "ring", and if this addon
-- had switched the game to its software pointer, the hardware one is restored.
local function Migrate(db)
    if db.v == 2 then return end
    db.v = 2
    local old = db.mode
    local ours = old == "swap" or old == "solo" or old == "smart"
    -- no saved mode meant "swap" too, unless the ring was off; only undo the
    -- pointer setting where the notebook shows that we were the ones to set it
    if old == nil and not db.off and ns.db and type(ns.db.diag) == "table" and ns.db.diag["cursor.cvar"] then ours = true end
    if old ~= "own" then db.mode = "ring" end
    db.reblank, db.tips, db.file, db.px = nil, nil, nil, nil
    if ours and db.mode == "ring" then SetHW("1", "the pointer-swap mode is retired") end
    ns:Diag("cursor.migrate", ("mode %s -> %s, hardware pointer restored: %s"):format(tostring(old), tostring(db.mode), tostring(ours)))
end

--- Chooses the mode: "ring" or "own". Switching to "own" turns the game's
--- software pointer on; switching away turns the hardware pointer back on.
function K.SetMode(mode)
    local db = KDB()
    mode = mode == "own" and "own" or "ring"
    local was = K.Mode()
    db.mode = mode
    if mode == "ring" and was == "own" then SetHW("1", "left the painted pointer") end
    K.Apply()
end

-- Your own windows: the ring hides over them, and in "own" mode the painted
-- pointer shows over them.
local OWN = { "ShockblessedGuide", "ShockblessedReadiness", "ShockblessedStats", "ShockblessedTracker", "ShockblessedRing", "ShockblessedPicker",
    "ShockblessedTrinketFlyout13", "ShockblessedTrinketFlyout14", "ShockblessedMoveBanner", "ShockblessedReshape" }
local function OverOwn()
    for _, name in ipairs(OWN) do
        local f = _G[name]
        if f and f:IsShown() and f:IsMouseOver() then return true end
    end
    return false
end

-- A pointer file the game cannot use shows nothing under the software
-- pointer (seen live 22 Dec): that hides the real pointer over our windows
-- while the painted one is drawn at the mouse.
local BLANK = "Interface\\AddOns\\Shockblessed\\Media\\sb_lab_d"
local blanked = false
local function Painted(on)
    if not kf then return end
    if on then
        pcall(SetCursor, BLANK)
        if not blanked then
            blanked = true
            kf.mark:Show()
        end
    elseif blanked then
        blanked = false
        pcall(SetCursor, nil)
        kf.mark:Hide()
    end
end

function K.Pulse()
    if kf and kf.pulse and kf.ring:IsShown() then pcall(function() kf.pulse:Stop() kf.pulse:Play() end) end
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
        -- without the painted ring: the soft glow, tinted gold
        kf.ring:SetTexture(T and T.MEDIA and (T.MEDIA .. "sb_glow") or "Interface\\Cooldown\\star4")
        kf.ring:SetVertexColor(1, 0.82, 0.35, 0.8)
    end
    -- the painted pointer ("own" mode): its tip is its top-left corner, like the real one's
    kf.mark = kf:CreateTexture(nil, "OVERLAY")
    kf.mark:SetPoint("TOPLEFT", kf, "CENTER", 0, 0)
    kf.mark:SetTexture((T and T.MEDIA or "Interface\\AddOns\\Shockblessed\\Media\\") .. "sb_curt64_point")
    kf.mark:Hide()
    -- one pulse on demand (no endless breathing): dim and back, twice
    local ok, pulse = pcall(function()
        local g = kf.ring:CreateAnimationGroup()
        for i, to in ipairs({ 0.25, 1, 0.25, 1 }) do
            local a = g:CreateAnimation("Alpha")
            a:SetFromAlpha(i % 2 == 1 and 1 or 0.25)
            a:SetToAlpha(to)
            a:SetDuration(0.14)
            a:SetOrder(i)
        end
        return g
    end)
    if ok then kf.pulse = pulse end

    -- One handler does everything. Every frame: only the place, and only when
    -- the mouse moved. About 15 times a second: what the ring and the painted
    -- pointer should show.
    driver = CreateFrame("Frame")
    local lastX, lastY, acc = nil, nil, 0
    local dir, turns, turnAt = 0, 0, 0
    driver:SetScript("OnUpdate", function(_, elapsed)
        local x, y = GetCursorPosition()
        if x ~= lastX or y ~= lastY then
            -- a shake: the mouse turns round sideways three times within a second
            local dx = x - (lastX or x)
            if dx > 12 or dx < -12 then
                local d = dx > 0 and 1 or -1
                if d ~= dir then
                    local now = GetTime()
                    turns = (now - turnAt < 0.35) and turns + 1 or 1
                    turnAt, dir = now, d
                    if turns >= 4 then turns = 0; K.Pulse() end
                end
            end
            lastX, lastY = x, y
            local s = UIParent:GetEffectiveScale()
            kf:ClearAllPoints()
            kf:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x / s, y / s)
        end
        if blanked then pcall(SetCursor, BLANK) end      -- only while the painted pointer is up
        acc = acc + elapsed
        if acc < 0.066 then return end
        acc = 0
        local db = KDB()
        local looking = IsMouselooking and IsMouselooking()
        local okO, over = pcall(OverOwn)
        over = okO and over
        local ring = not db.off and not looking and not over
        if kf.ring:IsShown() ~= ring then kf.ring:SetShown(ring) end
        if db.mode == "own" then
            Painted(over and not looking and K.Software() and not (GetCursorInfo and GetCursorInfo()))
        elseif blanked then
            Painted(false)
        end
    end)
    return kf
end

function K.Apply()
    local db = KDB()
    Migrate(db)
    local mode = K.Mode()
    -- the painted pointer needs the game's software pointer; nothing else does
    if mode == "own" and not K.Software() then
        SetHW("0", "the painted pointer over my windows is on")
        if not K.Software() and not InCombatLockdown() then
            ns:Print("the painted pointer needs the game's software pointer: type /console HardwareCursor 0 and /reload.")
        end
    end
    if db.off and mode ~= "own" then
        -- nothing to draw: the per-frame handler stops too
        if kf then Painted(false) kf:Hide() end
        if driver then driver:Hide() end
        return
    end
    local f = K.Build()
    local size = db.size or 36
    f:SetSize(size, size)
    local m = db.ptr or 36
    f.mark:SetSize(m, m)
    if mode ~= "own" then Painted(false) end
    f:Show()
    driver:Show()
end

ns:RegisterModule("cursor", {
    events = {
        PLAYER_ENTERING_WORLD = function() if ns.cdb then pcall(K.Apply) end end,
        PLAYER_REGEN_DISABLED = function() K.Pulse() end,
    },
    slash = {
        cursor = { desc = "glowing ring around the mouse pointer", usage = "/sb cursor [on|off|size 20-160|mode ring|mode own|px 20-96]  (no word = show the state)",
            run = function(arg)
                local a, n = (arg or ""):lower():match("^%s*(%S*)%s*(%S*)")
                local db = KDB()
                if a == "on" then db.off = nil
                elseif a == "off" then db.off = true
                elseif a == "toggle" then db.off = not db.off or nil
                elseif a == "size" and tonumber(n) then db.size = math.max(20, math.min(160, tonumber(n)))
                elseif a == "px" and tonumber(n) then db.ptr = math.max(20, math.min(96, tonumber(n)))
                elseif a == "mode" and (n == "ring" or n == "own") then K.SetMode(n)
                elseif a == "mode" then
                    ns:Print("pointer modes: ring (the game's own pointer, the default) or own (a painted pointer over Shockblessed's windows). The mode that swapped the pointer everywhere is gone: it flickered.")
                    return
                end
                K.Apply()
                ns:Print(("cursor ring %s; painted pointer %s; the game's pointer is %s"):format(
                    db.off and "off" or ("on, size " .. (db.size or 36)),
                    K.Mode() == "own" and ("over my windows, " .. tostring(db.ptr or 36) .. " px") or "off",
                    K.Software() and "the software one" or "the hardware one"))
            end },
    },
    dump = function()
        local db = ns.cdb and ns.cdb.cursor or {}
        return { ("cursor ring: %s, size %s, mode %s, HardwareCursor %s"):format(db.off and "off" or "on", tostring(db.size or 36),
            tostring(db.mode or "ring"), tostring(GetHW())) }
    end,
})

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
