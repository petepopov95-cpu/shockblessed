-------------------------------------------------------------------------------
-- Shockblessed -- Consumables.lua
--
-- What you carry, what is active and what each slot should use. The ring and
-- the readiness panel draw from this; neither reads the client on its own.
--
-- Auras are read only out of combat: on this client they turn secret in a
-- fight. The last out-of-combat reading is kept and marked stale until the
-- fight ends.
-------------------------------------------------------------------------------
local _, ns = ...
local D = ns.ConsumableData

local C = {}
ns.Consumables = C

C.defs = D.slots           -- the guide reads defs[i].key / .candidates
for _, slot in ipairs(D.slots) do slot.candidates = slot.items end

C.state = {}               -- slotKey -> { active, remaining, item, count, owned }
C.stale = false            -- true while in combat: the aura half is the pre-combat reading
C.checkedAt = 0

local listeners = {}
function C:OnChange(fn) listeners[#listeners + 1] = fn end
local function Changed()
    for _, fn in ipairs(listeners) do xpcall(fn, geterrorhandler()) end
end

-------------------------------------------------------------------------------
-- Items
-------------------------------------------------------------------------------
function C:Entry(itemKey)
    return D.items[itemKey]
end

function C:PlayerLevel()
    return UnitLevel("player") or 60
end

function C:Count(itemKey)
    local item = D.items[itemKey]
    if not item or not item.id then return 0 end
    return C_Item.GetItemCount(item.id) or 0
end

function C:Icon(itemKey)
    local item = D.items[itemKey]
    if not item or not item.id then return 134400 end
    return C_Item.GetItemIconByID(item.id) or 134400   -- question mark
end

function C:Name(itemKey)
    local item = D.items[itemKey]
    if not item then return itemKey end
    return (item.id and C_Item.GetItemNameByID(item.id)) or item.name
end

-- The level the item needs, when that is above yours; nil when you can use
-- it (or the client has not cached the item yet).
function C:TooHigh(itemKey)
    local item = D.items[itemKey]
    local minLevel = item and item.id and select(5, C_Item.GetItemInfo(item.id))
    if type(minLevel) == "number" and minLevel > self:PlayerLevel() then return minLevel end
    return nil
end

-------------------------------------------------------------------------------
-- Selections: the item a slot prefers. The slot falls back to the first
-- candidate you carry when the preferred one runs out.
-------------------------------------------------------------------------------
function C:Selections()
    local cdb = ns.cdb
    if not cdb then return {} end
    cdb.consumables = cdb.consumables or {}
    cdb.consumables.selections = cdb.consumables.selections or {}
    return cdb.consumables.selections
end

-- live view for the guide; reassigned on init so it points at saved data
C.selections = {}

function C:SetSelection(slotKey, itemKey)
    local slot = D.slotByKey[slotKey]
    if not slot then return false end
    if itemKey ~= nil and (not D.items[itemKey] or D.items[itemKey].slot ~= slotKey) then
        return false
    end
    self:Selections()[slotKey] = itemKey
    self:Refresh()
    return true
end

-------------------------------------------------------------------------------
-- Presets: one item (or none) per group. Everything in a preset can be
-- active at the same time, because each group is one stacking slot.
-------------------------------------------------------------------------------
C.PRESETS = {
    { key = "raid", label = "Raid (expensive)", why = "The full stack for raid bosses." },
    { key = "dungeon", label = "Dungeons (cheap)", why = "Cheap and self-made: what is worth drinking for a dungeon run or farming." },
}
local PRESET_DEFAULTS = {
    raid = { flask = "flask_supreme_power", power = "elixir_greater_arcane", holy = "elixir_holy_power", crit = "elixir_owl",
             regen = "elixir_greater_mageblood", food = "food_baked_salmon", chili = "food_dragonbreath_chili",
             oil = "oil_brilliant_wizard", burst = "potion_major_spellblasting", mana = "potion_major_mana", rune = "rune_demonic" },
    dungeon = { flask = "none", power = "elixir_arcane", holy = "elixir_holy_power", crit = "none",
                regen = "elixir_mageblood", food = "food_baked_salmon", chili = "none",
                oil = "oil_wizard", burst = "none", mana = "potion_superior_mana", rune = "rune_demonic" },
}

local function PresetDB()
    local cdb = ns.cdb
    if not cdb then return { presets = { raid = {}, dungeon = {} }, preset = "raid" } end
    cdb.consumables = cdb.consumables or {}
    local db = cdb.consumables
    if type(db.presets) ~= "table" then db.presets = {} end
    for key, def in pairs(PRESET_DEFAULTS) do
        if type(db.presets[key]) ~= "table" then
            db.presets[key] = {}
            for slot, item in pairs(def) do db.presets[key][slot] = item end
        end
    end
    return db
end

function C:PresetKey()
    local db = PresetDB()
    return db.preset                -- nil until you pick one: the ring keeps its own choices
end

--- The item key a preset holds for a group, "none", or nil (optional group, not set).
function C:PresetItem(preset, slotKey)
    return PresetDB().presets[preset] and PresetDB().presets[preset][slotKey]
end

--- True when the active preset says "nothing from this group".
function C:Skipped(slotKey)
    local db = PresetDB()
    return db.preset ~= nil and db.presets[db.preset] and db.presets[db.preset][slotKey] == "none" or false
end

--- Changes one line of a preset; itemKey nil or "none" = nothing from this group.
function C:SetPresetItem(preset, slotKey, itemKey)
    local db = PresetDB()
    local slot = D.slotByKey[slotKey]
    if not (db.presets[preset] and slot) then return false end
    if itemKey ~= nil and itemKey ~= "none" and (not D.items[itemKey] or D.items[itemKey].slot ~= slotKey) then return false end
    db.presets[preset][slotKey] = itemKey or "none"
    if db.preset == preset then self:UsePreset(preset) end
    return true
end

--- Next choice for a group: its items in order, then none, then round again.
function C:CyclePresetItem(preset, slotKey, back)
    local slot = D.slotByKey[slotKey]
    if not slot then return false end
    local list = { "none" }
    for _, k in ipairs(slot.items) do list[#list + 1] = k end
    local cur = self:PresetItem(preset, slotKey) or "none"
    local at = 1
    for i, k in ipairs(list) do if k == cur then at = i end end
    at = at + (back and -1 or 1)
    if at > #list then at = 1 elseif at < 1 then at = #list end
    return self:SetPresetItem(preset, slotKey, list[at])
end

--- Points every group (and so the ring) at a preset. Nothing is used.
function C:UsePreset(preset)
    local db = PresetDB()
    local p = db.presets[preset]
    if not p then return false end
    db.preset = preset
    local sel = self:Selections()
    for _, slot in ipairs(D.slots) do
        local item = p[slot.key]
        if item == "none" then sel[slot.key] = nil
        elseif item and D.items[item] then sel[slot.key] = item
        elseif not slot.optional then sel[slot.key] = nil end
    end
    self:Refresh()
    return true
end

--- Puts a preset back to the stock list.
function C:ResetPreset(preset)
    local db = PresetDB()
    if not PRESET_DEFAULTS[preset] then return false end
    db.presets[preset] = nil
    PresetDB()
    if db.preset == preset then self:UsePreset(preset) end
    return true
end

-- The item the slot uses now: the preferred one if you carry it, else the
-- first carried candidate, else the preferred (shown as missing).
function C:Pick(slotKey)
    local slot = D.slotByKey[slotKey]
    if not slot then return nil end
    local preferred = self:Selections()[slotKey]
    if preferred and self:Count(preferred) > 0 then return preferred end
    for _, itemKey in ipairs(slot.items) do
        if self:Count(itemKey) > 0 and not self:TooHigh(itemKey) then return itemKey end
    end
    return preferred or slot.items[1]
end

-------------------------------------------------------------------------------
-- Active buffs (out of combat only)
-------------------------------------------------------------------------------
local auraToSlot = {}      -- spellID or aura name -> slotKey
local requested = {}
local mapStale = false     -- item data arrived: rebuild the map at the next refresh

local function BuildAuraMap()
    wipe(auraToSlot)
    for _, slot in ipairs(D.slots) do
        for _, name in ipairs(slot.auraNames or {}) do auraToSlot[name] = slot.key end
        for _, itemKey in ipairs(slot.items) do
            local id = D.items[itemKey].id
            if id then
                local spellName, spellID = C_Item.GetItemSpell(id)
                if spellID then auraToSlot[spellID] = slot.key end
                if spellName then auraToSlot[spellName] = slot.key end
                -- asked for once only: an id the client does not know never answers
                if not spellID and C_Item.RequestLoadItemDataByID and not requested[id] then
                    requested[id] = true
                    C_Item.RequestLoadItemDataByID(id)
                end
            end
        end
    end
end

local function ReadAuras(out)
    local now = GetTime()
    for i = 1, 80 do
        local aura = C_UnitAuras.GetAuraDataByIndex("player", i, "HELPFUL")
        if not aura then break end
        local id, name = ns.Plain(aura.spellId), ns.Plain(aura.name)
        local slotKey = (id and auraToSlot[id]) or (name and auraToSlot[name])
        if slotKey then
            local expires = ns.Plain(aura.expirationTime)
            local remaining = (expires and expires > 0) and (expires - now) or nil
            out[slotKey] = { remaining = remaining, name = name }
        end
    end
end

local function ReadWeapon(out)
    local has, expiresMs = GetWeaponEnchantInfo()
    has, expiresMs = ns.Plain(has), ns.Plain(expiresMs)
    if has then out.oil = { remaining = expiresMs and expiresMs / 1000 or nil } end
end

-------------------------------------------------------------------------------
-- Item ids by name
--
-- Forever has items this file has no id for, and a Classic id can be wrong
-- here. So the bags are the authority: an item whose in-game name matches an
-- entry gives that entry its id (remembered per character), and an untrusted
-- id whose in-game name does not match is dropped.
-------------------------------------------------------------------------------
local nameToKey = {}
for key, item in pairs(D.items) do
    nameToKey[item.name:lower()] = key
    for _, alias in ipairs(item.names or {}) do nameToKey[alias:lower()] = key end
end

local function Learned()
    local cdb = ns.cdb
    if not cdb then return {} end
    cdb.consumables = cdb.consumables or {}
    cdb.consumables.learnedIds = cdb.consumables.learnedIds or {}
    return cdb.consumables.learnedIds
end

-- Returns true when an id changed.
local function LearnIds()
    local changed = false
    for key, item in pairs(D.items) do
        if item.id and not item.trusted and not item.learned then
            local name = C_Item.GetItemNameByID(item.id)
            if type(name) == "string" and nameToKey[name:lower()] ~= key then
                item.id, changed = nil, true
            end
        end
    end
    for bag = 0, 5 do      -- backpack, four bags, reagent bag
        for slot = 1, (C_Container.GetContainerNumSlots(bag) or 0) do
            local id = C_Container.GetContainerItemID(bag, slot)
            local name = id and C_Item.GetItemNameByID(id)
            local key = type(name) == "string" and nameToKey[name:lower()]
            local item = key and D.items[key]
            if item and item.id ~= id then
                item.id, item.learned, changed = id, true, true
                Learned()[key] = id
            end
        end
    end
    return changed
end

local function ApplyLearned()
    for key, id in pairs(Learned()) do
        local item = D.items[key]
        if item and type(id) == "number" then item.id, item.learned = id, true end
    end
end

-- A slot's chamber and readiness row are shown for every core group, and for
-- an optional group once you carry something from it or picked an item.
function C:IsVisible(slot)
    if not slot.optional then return true end
    local st = self.state[slot.key]
    return (st and st.owned > 0) or self:Selections()[slot.key] ~= nil
end

function C:VisibleSlots()
    local out = {}
    for _, slot in ipairs(D.slots) do
        if self:IsVisible(slot) then out[#out + 1] = slot end
    end
    return out
end

-------------------------------------------------------------------------------
-- Refresh
-------------------------------------------------------------------------------
local lastAuras = {}

function C:Refresh()
    local inCombat = InCombatLockdown()
    if mapStale then
        mapStale = false
        pcall(BuildAuraMap)
    end
    if not inCombat then
        local ok, changed = pcall(LearnIds)
        if ok and changed then BuildAuraMap() end
        local auras = {}
        if pcall(ReadAuras, auras) then
            pcall(ReadWeapon, auras)
            lastAuras = auras
            self.checkedAt = GetTime()
        end
    end
    self.stale = inCombat
    local now = GetTime()
    for _, slot in ipairs(D.slots) do
        local pick = self:Pick(slot.key)
        local owned = 0
        for _, itemKey in ipairs(slot.items) do owned = owned + self:Count(itemKey) end
        local active = lastAuras[slot.key]
        local remaining = active and active.remaining
        if remaining and inCombat then remaining = remaining - (now - self.checkedAt) end
        self.state[slot.key] = {
            item = pick,
            count = self:Count(pick),
            owned = owned,
            active = active ~= nil and (remaining == nil or remaining > 0),
            remaining = remaining,
            needsLevel = self:TooHigh(pick),
        }
    end
    Changed()
end

-- Slots that should be active and are not, as a list of slot tables.
function C:Missing()
    local out = {}
    for _, slot in ipairs(D.slots) do
        local st = self.state[slot.key]
        if not st or st.needsLevel or (slot.optional and st.owned == 0) or self:Skipped(slot.key) then
            -- nothing you can do about it yet, or a group you do not carry
        elseif (slot.kind == "buff" or slot.kind == "weapon") and not st.active then
            out[#out + 1] = slot
        elseif (slot.kind == "potion" or slot.kind == "rune") and st.owned == 0 then
            out[#out + 1] = slot
        end
    end
    return out
end

function C:Summary()
    local want, have = 0, 0
    for _, slot in ipairs(D.slots) do
        local st = self.state[slot.key]
        if (slot.kind == "buff" or slot.kind == "weapon") and not (slot.optional and not (st and st.owned > 0)) and not self:Skipped(slot.key) then
            want = want + 1
            if st and st.active then have = have + 1 end
        end
    end
    return have, want
end

-- the bag changes come in bursts; one refresh per frame is plenty
local pending = false
local function Soon()
    if pending then return end
    pending = true
    C_Timer.After(0.1, function()
        pending = false
        C:Refresh()
    end)
end
C.RefreshSoon = Soon

-------------------------------------------------------------------------------
-- Module
-------------------------------------------------------------------------------
local function ReadyCheck()
    if not ns:GetOption("consumables.readyCheck") then return end
    C:Refresh()
    local missing = C:Missing()
    if #missing == 0 then
        ns:Print("|cff40ff40consumables: all set|r")
        return
    end
    local names = {}
    for _, slot in ipairs(missing) do names[#names + 1] = slot.label end
    ns:Print("|cffffd040missing:|r " .. table.concat(names, ", "))
    if C.Panel then C.Panel:Show() end
end

ns:RegisterModule("consumables", {
    onInit = function()
        C.selections = C:Selections()
        ApplyLearned()
        BuildAuraMap()
    end,
    events = {
        PLAYER_ENTERING_WORLD = function() mapStale = true; Soon() end,
        -- arrives in bursts of a hundred (auction house, first login): the
        -- map is rebuilt once, inside the one delayed refresh
        GET_ITEM_INFO_RECEIVED = function() mapStale = true; Soon() end,
        BAG_UPDATE_DELAYED = Soon,
        BAG_UPDATE_COOLDOWN = Soon,
        UNIT_INVENTORY_CHANGED = function(_, unit) if unit == "player" then Soon() end end,
        UNIT_AURA = function(_, unit) if unit == "player" and not InCombatLockdown() then Soon() end end,
        PLAYER_LEVEL_UP = Soon,
        PLAYER_REGEN_DISABLED = function() C.stale = true; Changed() end,
        PLAYER_REGEN_ENABLED = Soon,
        READY_CHECK = ReadyCheck,
    },
    slash = {
        ready = { desc = "show the consumables readiness panel", run = function()
            if C.Panel then C.Panel:Toggle() end
        end },
    },
    dump = function()
        C:Refresh()
        local have, want = C:Summary()
        local lines = { ("%d of %d buffs active%s"):format(have, want, C.stale and " (stale: in combat)" or "") }
        for _, slot in ipairs(D.slots) do
            local st = C.state[slot.key]
            lines[#lines + 1] = ("%s: %s x%d%s"):format(slot.label, C:Name(st.item), st.count,
                st.active and " (active)" or "")
        end
        return lines
    end,
})
