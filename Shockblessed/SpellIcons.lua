-- SpellIcons.lua: Kaladin's painted paladin spell icons on the action bars.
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
    ["Seal of Light"] = "seallight", ["Seal of the Crusader"] = "sealcrusader", ["Seal of Justice"] = "sealjustice",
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
local stats = { seen = 0, painted = 0, macro = 0 }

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
        if key then if kind == "macro" then stats.macro = stats.macro + 1 end return key end
    end
    return nil
end

local function Paint(button)
    local icon = button and (button.icon or button.Icon)
    local action = button and ns.Plain(button.action)
    if not action and button and button.GetAttribute then action = ns.Plain(button:GetAttribute("action")) end
    action = tonumber(action)
    if not icon or not action or action == 0 then return end
    if button.IsVisible and ns.Plain(button:IsVisible()) == false then return end
    stats.seen = stats.seen + 1
    local key = I.IsOn() and KeyFor(action) or nil
    if key then
        icon:SetTexture(MEDIA .. key)
        painted[button] = key
        stats.painted = stats.painted + 1
    elseif painted[button] then
        painted[button] = nil
        local tex = GetActionTexture(action)
        if tex then icon:SetTexture(tex) end
    end
end

function I.Refresh()
    if not ns.cdb then return end
    stats.seen, stats.painted, stats.macro = 0, 0, 0
    pcall(LearnTextures)
    for _, b in ipairs(Buttons()) do
        local ok, err = pcall(Paint, b)
        if not ok and not I.failed then I.failed = true; ns:Diag("icons.error", tostring(err)) end
    end
    ns:Diag("icons.bars", ("%d buttons seen, %d painted (%d through macros), %d EllesmereUI buttons"):format(stats.seen, stats.painted, stats.macro, I.eab or 0))
end

-- the game redraws a button's picture whenever the button updates; repaint
-- right after (hook on the button's own Update where it has one), and on a
-- slow timer as a safety net
local hooked = false
local function Hook()
    if hooked then return end
    hooked = true
    local n = 0
    for _, bar in ipairs(BARS) do
        for i = 1, 12 do
            local b = rawget(_G, bar .. i)
            if b then
                for _, method in ipairs({ "Update", "UpdateAction" }) do
                    if type(b[method]) == "function" then
                        if pcall(hooksecurefunc, b, method, function(self) pcall(Paint, self) end) then n = n + 1 end
                    end
                end
            end
        end
    end
    ns:Diag("icons.hook", n .. " button hooks")
    local t, f = 0, CreateFrame("Frame")
    f:SetScript("OnUpdate", function(_, dt)
        t = t + dt
        if t < 0.2 then return end
        t = 0
        I.Refresh()
    end)
end

local function Later() if C_Timer and C_Timer.After then C_Timer.After(0, I.Refresh) else I.Refresh() end end

ns:RegisterModule("spellicons", {
    events = {
        PLAYER_ENTERING_WORLD = function() Hook(); I.Rescan(); Later() end,
        ACTIONBAR_SLOT_CHANGED = Later,
        ACTIONBAR_PAGE_CHANGED = Later,
        UPDATE_BONUS_ACTIONBAR = Later,
        SPELLS_CHANGED = function() texturesAt = 0; Later() end,
        UPDATE_MACROS = Later,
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
