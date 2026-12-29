-------------------------------------------------------------------------------
-- Killcard.lua: a painted card when a boss dies (the author's picture, 29 Dec)
--
-- A gold-framed card with the boss's name slides in near the top of the
-- screen, stays a few seconds and fades. Shown on BOSS_KILL, or ENCOUNTER_END
-- with a kill, whichever comes first for that boss.
-- Picture: Media\sb_ui_killcard.tga (1024 x 512, the card fills its width).
-------------------------------------------------------------------------------
local _, ns = ...

local M = {}
ns.Killcard = M

local MEDIA = "Interface\\AddOns\\Shockblessed\\Media\\"
local WIDTH = 420               -- on a screen 1080 units high
local STAY = 4.5
local DEFAULTS = { enabled = true, size = 1 }

local card, group
local last, lastAt = nil, 0
local shown = 0

local function DB() return ns.db.killcard end

local function Build()
    if card then return end
    card = CreateFrame("Frame", "ShockblessedKillcard", UIParent)
    card:SetFrameStrata("HIGH")
    card:EnableMouse(false)
    card:Hide()
    card.art = card:CreateTexture(nil, "ARTWORK")
    card.art:SetAllPoints()
    card.art:SetTexture(MEDIA .. "sb_ui_killcard")
    card.small = card:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    card.small:SetPoint("CENTER", card, "CENTER", 0, 20)
    card.small:SetTextColor(0.72, 0.86, 1)
    card.small:SetText("Defeated")
    card.name = card:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    card.name:SetPoint("CENTER", card, "CENTER", 0, -8)
    card.name:SetTextColor(1, 0.9, 0.6)

    group = card:CreateAnimationGroup()
    local fadeIn = group:CreateAnimation("Alpha")
    fadeIn:SetFromAlpha(0); fadeIn:SetToAlpha(1); fadeIn:SetDuration(0.35); fadeIn:SetOrder(1)
    local drop = group:CreateAnimation("Translation")
    drop:SetOffset(0, -18); drop:SetDuration(0.35); drop:SetOrder(1); drop:SetSmoothing("OUT")
    local fadeOut = group:CreateAnimation("Alpha")
    fadeOut:SetFromAlpha(1); fadeOut:SetToAlpha(0); fadeOut:SetDuration(0.9); fadeOut:SetOrder(2); fadeOut:SetStartDelay(STAY)
    group:SetScript("OnFinished", function() card:Hide() end)
end

local function Show(name)
    name = ns.Plain(name)
    if type(name) ~= "string" or name == "" then name = "Boss" end
    local now = GetTime()
    if name == last and now - lastAt < 10 then return end       -- both events fire for one kill
    last, lastAt = name, now
    if DB().enabled == false then return end
    Build()
    local k = (tonumber(UIParent:GetHeight()) or 1080) / 1080
    if not (k > 0.3 and k < 3) then k = 1 end
    local w = WIDTH * k * (DB().size or 1)
    card:SetSize(w, w / 2)
    card:ClearAllPoints()
    card:SetPoint("TOP", UIParent, "TOP", 0, -110 * k)
    card.name:SetText(name)
    card.name:SetWidth(w * 0.74)
    card.name:SetMaxLines(1)
    shown = shown + 1
    group:Stop()
    card:SetAlpha(1)
    card:Show()
    group:Play()
end

M.onInit = function()
    local db = ns.db
    if type(db.killcard) ~= "table" then db.killcard = {} end
    for k, v in pairs(DEFAULTS) do
        if db.killcard[k] == nil then db.killcard[k] = v end
    end
end

M.events = {
    BOSS_KILL = function(_, _, name) Show(name) end,
    ENCOUNTER_END = function(_, _, name, _, _, success)
        success = ns.Plain(success)
        if success == 1 or success == true then Show(name) end
    end,
}

M.slash = {
    killcard = {
        desc = "the boss kill card: on, off, size 0.5-2, test",
        run = function(args)
            local a, b = (args or ""):lower():match("^%s*(%S*)%s*(%S*)")
            local db = DB()
            if a == "test" then
                last = nil
                local was = db.enabled
                db.enabled = true
                Show("Baron Rivendare")
                db.enabled = was
                return
            elseif a == "size" and tonumber(b) then
                db.size = math.min(2, math.max(0.5, tonumber(b)))
            else
                local v = ns:ParseToggle(args)
                if v == nil then v = db.enabled == false end
                db.enabled = v
            end
            ns:Print(("boss kill card %s, size %s"):format(db.enabled ~= false and "on" or "off", tostring(db.size)))
        end,
    },
}

M.dump = function()
    return { ("boss kill card: %s, shown %d times this session"):format(DB().enabled ~= false and "on" or "off", shown) }
end

ns:RegisterModule("Killcard", M)
