-- SpellIcons.lua: the author's painted paladin spell icons on the action bars.
-- Only the picture on each bar button is changed (allowed in combat); nothing
-- else about the button is touched, and buff icons are left alone.
local _, ns = ...
local I = {}
ns.SpellIcons = I

local MEDIA = (ns.Theme and ns.Theme.MEDIA or "Interface\\AddOns\\Shockblessed\\Media\\") .. "sb_spell_"
I.MAP = {
    ["Holy Shock"] = "holyshock", ["Judgement"] = "judgement", ["Holy Strike"] = "holystrike", ["Exorcism"] = "exorcism",
    ["Holy Wrath"] = "holywrath", ["Hammer of Wrath"] = "hammerofwrath", ["Consecration"] = "consecration",
    ["Hammer of Justice"] = "hammerofjustice",
    ["Seal of Righteousness"] = "sealrighteousness", ["Seal of Command"] = "sealcommand", ["Seal of Wisdom"] = "sealwisdom",
    ["Seal of Light"] = "seallight", ["Seal of the Crusader"] = "sealcrusader", ["Seal of Justice"] = "sealjustice", ["Seal of Fury"] = "sealfury",
    ["Flash of Light"] = "flashoflight", ["Holy Light"] = "holylight", ["Lay on Hands"] = "layonhands",
    ["Cleanse"] = "cleanse", ["Purify"] = "cleanse", ["Redemption"] = "redemption", ["Divine Favor"] = "divinefavor",
    ["Divine Shield"] = "divineshield", ["Divine Protection"] = "divineprotection",
    ["Blessing of Protection"] = "blessingprotection", ["Blessing of Freedom"] = "blessingfreedom",
    ["Blessing of Sacrifice"] = "blessingsacrifice", ["Divine Intervention"] = "divineintervention",
    ["Righteous Fury"] = "righteousfury", ["Blessing of Might"] = "blessingmight", ["Blessing of Wisdom"] = "blessingwisdom",
    ["Blessing of Kings"] = "blessingkings", ["Devotion Aura"] = "devotionaura", ["Retribution Aura"] = "retributionaura",
    ["Concentration Aura"] = "concentrationaura", ["Fire Resistance Aura"] = "fireaura",
    ["Frost Resistance Aura"] = "frostaura", ["Shadow Resistance Aura"] = "shadowaura",
    ["Turn Undead"] = "turnundead", ["Summon Charger"] = "charger", ["Summon Warhorse"] = "charger",
}
local BARS = { "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarRightButton",
    "MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button" }

-- Every bar button we know of: the game's own, and EllesmereUI's (it makes its
-- own buttons, EABButton<slot>, from the game's button template). The list is
-- rebuilt now and then because bar addons create buttons late.
local buttons, buttonsAt = {}, -100
local function Buttons()
    local now = GetTime()
    if now - buttonsAt < 5 and #buttons > 0 then return buttons end
    buttonsAt = now
    wipe(buttons)
    for _, bar in ipairs(BARS) do
        for i = 1, 12 do
            local b = rawget(_G, bar .. i)
            if b then buttons[#buttons + 1] = b end
        end
    end
    local eab = 0
    for slot = 1, 180 do
        local b = rawget(_G, "EABButton" .. slot)
        if b then buttons[#buttons + 1] = b; eab = eab + 1 end
    end
    I.eab = eab
    return buttons
end

function I.Rescan() buttonsAt = -100 end

local function DB()
    ns.cdb.spellIcons = ns.cdb.spellIcons or {}
    return ns.cdb.spellIcons
end
function I.IsOn() return ns.cdb and DB().off ~= true end

local function SpellName(id)
    if not id then return nil end
    local name
    if C_Spell and C_Spell.GetSpellName then name = C_Spell.GetSpellName(id) end
    if not name and GetSpellInfo then name = GetSpellInfo(id) end
    name = ns.Plain(name)
    return type(name) == "string" and name or nil
end

-- the game's own picture of each spell we have art for, so a macro that shows
-- one of them (#showtooltip) is recognised by its picture
local byTexture, texturesAt = {}, 0
local function LearnTextures()
    local now = GetTime()
    if now - texturesAt < 30 and next(byTexture) then return end
    texturesAt = now
    for name, key in pairs(I.MAP) do
        local tex
        if C_Spell and C_Spell.GetSpellTexture then tex = C_Spell.GetSpellTexture(name)
        elseif GetSpellTexture then tex = GetSpellTexture(name) end
        tex = ns.Plain(tex)
        if tex and tex ~= "" and tex ~= 0 and not byTexture[tex] then byTexture[tex] = key end
    end
end

local painted = setmetatable({}, { __mode = "k" })   -- button -> key we painted
local stats = { seen = 0, painted = 0, macro = 0, stance = 0 }
-- true while we set a picture ourselves, so the hook on SetTexture below does
-- not answer our own call
local busy = false
local function SetIcon(icon, tex)
    busy = true
    local ok, err = pcall(icon.SetTexture, icon, tex)
    busy = false
    if not ok then error(err, 0) end
end

-- second result: true when the key was found through a macro's picture
local function KeyFor(action)
    local kind, id = GetActionInfo(action)
    kind, id = ns.Plain(kind), ns.Plain(id)
    if kind == "spell" then
        local key = I.MAP[SpellName(id) or ""]
        if key then return key end
    end
    if kind == "spell" or kind == "macro" then
        local tex = ns.Plain(GetActionTexture(action))
        local key = tex and byTexture[tex]
        if key then return key, kind == "macro" end
    end
    return nil
end

-- count: only the full pass keeps the numbers for the diagnostic
local function Paint(button, count)
    local icon = button and (button.icon or button.Icon)
    local action = button and ns.Plain(button.action)
    if not action and button and button.GetAttribute then action = ns.Plain(button:GetAttribute("action")) end
    action = tonumber(action)
    if not icon or not action or action == 0 then return end
    local key, macro
    if I.IsOn() then key, macro = KeyFor(action) end
    if count then
        stats.seen = stats.seen + 1
        if key then stats.painted = stats.painted + 1 end
        if key and macro then stats.macro = stats.macro + 1 end
    end
    if key then
        SetIcon(icon, MEDIA .. key)
        painted[button] = key
    elseif painted[button] then
        painted[button] = nil
        local tex = GetActionTexture(action)
        if tex then SetIcon(icon, tex) end
    end
end

-- The stance bar (your auras). Its buttons are the game's own, also under
-- EllesmereUI, and hold a form number instead of an action.
local function PaintStance(i)
    local b = rawget(_G, "StanceButton" .. i)
    local icon = b and (b.icon or b.Icon)
    if not icon then return end
    local tex, _, _, id = GetShapeshiftFormInfo(i)
    local key = I.IsOn() and I.MAP[SpellName(ns.Plain(id)) or ""] or nil
    if key then
        SetIcon(icon, MEDIA .. key)
        painted[b] = key
        stats.stance = stats.stance + 1
    elseif painted[b] then
        painted[b] = nil
        if tex then SetIcon(icon, tex) end
    end
end
local function PaintStances()
    stats.stance = 0
    for i = 1, ns.Plain(GetNumShapeshiftForms()) or 0 do PaintStance(i) end
end

-- The game, or EllesmereUI, has just put a picture on a button: put ours back
-- in the same call, so the stock icon is never drawn. Hooked on the icon
-- itself, because EllesmereUI paints its own buttons without the game's
-- Update. Costs nothing while painted icons are off.
local hookedIcons = setmetatable({}, { __mode = "k" })
local hookCount = 0
local function HookIcon(button, repaint)
    local icon = button and (button.icon or button.Icon)
    if type(icon) ~= "table" or hookedIcons[icon] or type(icon.SetTexture) ~= "function" then return end
    hookedIcons[icon] = true
    local ok = pcall(hooksecurefunc, icon, "SetTexture", function()
        if busy or not ns.cdb or not I.IsOn() then return end
        local good, err = pcall(repaint, button)
        if not good and not I.failed then I.failed = true; ns:Diag("icons.error", tostring(err)) end
    end)
    if ok then hookCount = hookCount + 1 end
end
local function StanceOf(button)
    local id = button.GetID and ns.Plain(button:GetID())
    if type(id) == "number" and id > 0 then PaintStance(id) end
end
local function HookAll()
    local before = hookCount
    for _, b in ipairs(Buttons()) do HookIcon(b, Paint) end
    for i = 1, 10 do
        local b = rawget(_G, "StanceButton" .. i)
        if b then HookIcon(b, StanceOf) end
    end
    if hookCount ~= before then ns:Diag("icons.hook", hookCount .. " icon hooks") end
end

local lastDiag
function I.Refresh()
    if not ns.cdb then return end
    stats.seen, stats.painted, stats.macro = 0, 0, 0
    pcall(LearnTextures)
    pcall(HookAll)
    for _, b in ipairs(Buttons()) do
        local ok, err = pcall(Paint, b, true)
        if not ok and not I.failed then I.failed = true; ns:Diag("icons.error", tostring(err)) end
    end
    local ok, err = pcall(PaintStances)
    if not ok and not I.stanceFailed then I.stanceFailed = true; ns:Diag("icons.stanceError", tostring(err)) end
    -- written only when the numbers change, not on every pass
    local text = ("%s: %d buttons seen, %d painted (%d through macros), %d EllesmereUI buttons, %d stances"):format(
        I.IsOn() and "on" or "off", stats.seen, stats.painted, stats.macro, I.eab or 0, stats.stance)
    if text ~= lastDiag then lastDiag = text; ns:Diag("icons.bars", text) end
    if I.Safety then I.Safety() end
end

-- Repaints come from the icon hooks above and from the events below. The only
-- timer is a safety pass every 5 seconds, outside fights, which also finds
-- buttons a bar addon made late. Its frame is hidden while painted icons are
-- off, so then nothing runs at all.
local SAFETY = 5
local safety
function I.Safety()
    local on = I.IsOn() == true
    if not safety then
        if not on then return end
        local t = 0
        safety = CreateFrame("Frame")
        safety:SetScript("OnUpdate", function(_, dt)
            t = t + dt
            if t < SAFETY then return end
            t = 0
            if InCombatLockdown() then return end
            I.Rescan()
            I.Refresh()
        end)
    end
    safety:SetShown(on)
end

-- several events in one frame make one repaint; none while off, unless
-- pictures of ours are still on the bars
local pending = false
local function Later()
    if pending or not ns.cdb then return end
    if not I.IsOn() and not next(painted) then return end
    if not (C_Timer and C_Timer.After) then I.Refresh(); return end
    pending = true
    C_Timer.After(0, function() pending = false; I.Refresh() end)
end

ns:RegisterModule("spellicons", {
    events = {
        PLAYER_ENTERING_WORLD = function() I.Rescan(); I.Safety(); Later() end,
        ACTIONBAR_SLOT_CHANGED = Later,
        ACTIONBAR_PAGE_CHANGED = Later,
        UPDATE_BONUS_ACTIONBAR = Later,
        SPELLS_CHANGED = function() texturesAt = 0; Later() end,
        UPDATE_MACROS = Later,
        UPDATE_SHAPESHIFT_FORM = Later,
        UPDATE_SHAPESHIFT_FORMS = Later,
    },
    slash = {
        icons = { desc = "painted paladin spell icons on the action bars", usage = "/sb icons [on|off]",
            run = function(arg)
                local a = (arg or ""):lower():match("^%s*(%S*)")
                local db = DB()
                if a == "on" then db.off = nil elseif a == "off" then db.off = true end
                I.Refresh()
                ns:Print(("painted spell icons %s: %d bar buttons painted (%d of them through macros), %d EllesmereUI buttons found."):format(
                    db.off and "OFF" or "ON", stats.painted, stats.macro, I.eab or 0))
            end },
    },
    dump = function() return { ("spell icons: %s, %d painted"):format(I.IsOn() and "on" or "off", stats.painted) } end,
})
