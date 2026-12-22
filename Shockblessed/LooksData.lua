-------------------------------------------------------------------------------
-- Shockblessed -- LooksData.lua
--
-- Pieces for the Transmog tab: what Kaladin could wear for the gold-and-steel
-- knight with a dark blue tabard and a silver spear.  Nothing here is about
-- power; every entry is a look and where to get it.
--
-- Ids: Premier (PvP) ids from wowforevertalent.com and Wowhead Forever,
-- Justice ids from conquestcapped.com, Soulforge and Astral Veil from the
-- vetted GearData.  Entries marked `classic` carry the Classic id, which the
-- client confirms by name before it is used (Looks.lua drops an id whose
-- in-game name differs).  An entry without an id is listed with its source
-- but cannot be previewed.
-------------------------------------------------------------------------------
local _, ns = ...

local PVP10 = "Honour vendor, Champions' Hall in Stormwind. Rare, Rank 10, level 55. Honour Points and Battleground Marks."
local function pvp13(rank)
    return ("Honour vendor, Champions' Hall in Stormwind. Epic, Rank %d, level 60."):format(rank)
end
local T1 = "Tier 1 token from a raid boss (Onyxia's Lair, Barrow Deeps, Hyjal Summit); hand in to Loren Ravenlock on Mount Hyjal."
local T1_CRAFT = "Tier 1. No token drops yet: Blacksmithing craft only for now."
local IMPERIAL = "Blacksmithing craft (Imperial Plate), or the auction house."

local L = {}
ns.LooksData = L

L.slots = {
    { key = "head",     label = "Head",      inv = 1 },
    { key = "shoulder", label = "Shoulders", inv = 3 },
    { key = "back",     label = "Cloak",     inv = 15 },
    { key = "chest",    label = "Chest",     inv = 5 },
    { key = "tabard",   label = "Tabard",    inv = 19 },
    { key = "wrist",    label = "Wrists",    inv = 9 },
    { key = "hands",    label = "Hands",     inv = 10 },
    { key = "waist",    label = "Waist",     inv = 6 },
    { key = "legs",     label = "Legs",      inv = 7 },
    { key = "feet",     label = "Feet",      inv = 8 },
    { key = "mainhand", label = "Weapon",    inv = 16 },
}

L.items = {
    head = {
        { id = 272783, name = "Premier Field Marshal's Chevalier Faceguard", src = pvp13(13), set = "fm" },
        { id = 272743, name = "Premier Chevalier Headguard", src = PVP10, set = "chevalier" },
        { id = 273332, name = "Premier Field Marshal's Luminous Faceguard", src = pvp13(13), set = "fmholy" },
        { id = 272854, name = "Premier Luminous Headguard", src = PVP10, set = "luminous" },
        { id = 16474, name = "Field Marshal's Lamellar Faceguard", classic = true, set = "lamellar",
          src = "The Classic Rank 13 helm. May not be obtainable in Forever; here to compare the look." },
        { id = 280930, name = "Justice Crown", src = T1, set = "justice" },
        { id = 280936, name = "Justice Headpiece", src = T1, set = "justiceholy" },
        { id = 226976, name = "Soulforge Greathelm", src = "Tier 0.5 quest, Saving the Best for Last.", set = "soulforge" },
        { id = 12427, name = "Imperial Plate Helm", classic = true, src = IMPERIAL, set = "imperial" },
    },
    shoulder = {
        { id = 272785, name = "Premier Marshal's Chevalier Pauldrons", src = pvp13(12), set = "fm" },
        { id = 272745, name = "Premier Chevalier Shoulders", src = PVP10, set = "chevalier" },
        { id = 273334, name = "Premier Marshal's Luminous Pauldrons", src = pvp13(12), set = "fmholy" },
        { id = 272855, name = "Premier Luminous Shoulders", src = PVP10, set = "luminous" },
        { id = 16476, name = "Field Marshal's Lamellar Pauldrons", classic = true, set = "lamellar",
          src = "The Classic eagle pauldrons. May not be obtainable in Forever; here to compare the look." },
        { id = 280929, name = "Justice Spaulders", src = T1, set = "justice" },
        { id = 280935, name = "Justice Epaulets", src = T1, set = "justiceholy" },
        { id = 226969, name = "Soulforge Spaulders", src = "Tier 0.5 quest, Anthion's Parting Words.", set = "soulforge" },
        { id = 12428, name = "Imperial Plate Shoulders", classic = true, src = IMPERIAL, set = "imperial" },
    },
    back = {
        { id = 278539, name = "Astral Veil", src = "Hyjal Summit, Vaelorian." },
        { id = 17078, name = "Sapphiron Drape", classic = true, src = "Onyxia's Lair, Onyxia." },
    },
    chest = {
        { id = 272782, name = "Premier Field Marshal's Chevalier Chestplate", src = pvp13(13), set = "fm" },
        { id = 272742, name = "Premier Chevalier Breastplate", src = PVP10, set = "chevalier" },
        { id = 273331, name = "Premier Field Marshal's Luminous Chestplate", src = pvp13(13), set = "fmholy" },
        { id = 272852, name = "Premier Luminous Breastplate", src = PVP10, set = "luminous" },
        { id = 16473, name = "Field Marshal's Lamellar Chestplate", classic = true, set = "lamellar",
          src = "The Classic Rank 13 chest. May not be obtainable in Forever; here to compare the look." },
        { id = 280928, name = "Justice Breastplate", src = T1, set = "justice" },
        { id = 280934, name = "Justice Tunic", src = T1, set = "justiceholy" },
        { id = 226973, name = "Soulforge Breastplate", src = "Tier 0.5 quest chain (upgrade of Lightforge Breastplate).", set = "soulforge" },
        { id = 12422, name = "Imperial Plate Chest", classic = true, src = IMPERIAL, set = "imperial" },
    },
    tabard = {
        { id = 5976, name = "Guild Tabard", classic = true,
          src = "Guild tabard vendor in Stormwind. Navy and silver with your guild's crest is the closest to the artwork." },
        { id = 15198, name = "Knight's Colors", classic = true, src = "Officer Areyn, Champions' Hall in Stormwind. PvP rank reward." },
        { id = 15196, name = "Private's Tabard", classic = true, src = "Officer Areyn, Champions' Hall in Stormwind. PvP rank reward." },
        { id = 19506, name = "Silverwing Battle Tabard", classic = true, src = "Illiyana Moonblaze, Silverwing Grove in Ashenvale. Warsong Gulch marks." },
        { id = 19032, name = "Stormpike Battle Tabard", classic = true, src = "Thanthaldis Snowgleam, Alterac Mountains. Alterac Valley marks." },
        { id = 45574, name = "Stormwind Tabard", classic = true, names = { "Tabard of Stormwind" },
          src = "Stormwind faction vendor. Listed among the tabards Forever added; id not confirmed." },
    },
    wrist = {
        { id = 272778, name = "Premier Knight-Captain's Chevalier Armguards", src = pvp13(8), set = "fm" },
        { id = 272721, name = "Premier Chevalier Armsplints", src = PVP10, set = "chevalier" },
        { id = 273327, name = "Premier Knight-Captain's Luminous Armguards", src = pvp13(8), set = "fmholy" },
        { id = 273364, name = "Premier Luminous Armsplints", src = PVP10, set = "luminous" },
        { id = 226970, name = "Soulforge Bracers", src = "Tier 0.5 quest chain, first step.", set = "soulforge" },
        { id = 12425, name = "Imperial Plate Bracers", classic = true, src = IMPERIAL, set = "imperial" },
    },
    hands = {
        { id = 272780, name = "Premier Lieutenant Commander's Chevalier Gloves", src = pvp13(10), set = "fm" },
        { id = 272719, name = "Premier Chevalier Gauntlets", src = PVP10, set = "chevalier" },
        { id = 273329, name = "Premier Lieutenant Commander's Luminous Gloves", src = pvp13(10), set = "fmholy" },
        { id = 273363, name = "Premier Luminous Gauntlets", src = PVP10, set = "luminous" },
        { id = 16471, name = "Marshal's Lamellar Gloves", classic = true, set = "lamellar",
          src = "Classic Rank 12 gloves. May not be obtainable in Forever; here to compare the look." },
        { id = 280925, name = "Justice Gauntlets", src = T1_CRAFT, set = "justice" },
        { id = 280931, name = "Justice Gloves", src = T1_CRAFT, set = "justiceholy" },
        { id = 226975, name = "Soulforge Gauntlets", src = "Tier 0.5 quest, Just Compensation.", set = "soulforge" },
    },
    waist = {
        { id = 272779, name = "Premier Knight-Captain's Chevalier Belt", src = pvp13(8), set = "fm" },
        { id = 272720, name = "Premier Chevalier Cinch", src = PVP10, set = "chevalier" },
        { id = 273328, name = "Premier Knight-Captain's Luminous Belt", src = pvp13(8), set = "fmholy" },
        { id = 273366, name = "Premier Luminous Cinch", src = PVP10, set = "luminous" },
        { id = 226971, name = "Soulforge Belt", src = "Tier 0.5 quest chain.", set = "soulforge" },
        { id = 12424, name = "Imperial Plate Belt", classic = true, src = IMPERIAL, set = "imperial" },
    },
    legs = {
        { id = 272784, name = "Premier Marshal's Chevalier Legplates", src = pvp13(12), set = "fm" },
        { id = 272744, name = "Premier Chevalier Leggings", src = PVP10, set = "chevalier" },
        { id = 273333, name = "Premier Marshal's Luminous Legplates", src = pvp13(12), set = "fmholy" },
        { id = 272853, name = "Premier Luminous Leggings", src = PVP10, set = "luminous" },
        { id = 16475, name = "Marshal's Lamellar Legplates", classic = true, set = "lamellar",
          src = "Classic Rank 12 legs. May not be obtainable in Forever; here to compare the look." },
        { id = 280927, name = "Justice Leggings", src = T1_CRAFT, set = "justice" },
        { id = 280933, name = "Justice Legplates", src = T1_CRAFT, set = "justiceholy" },
        { id = 226972, name = "Soulforge Legplates", src = "Tier 0.5 quest, Anthion's Parting Words.", set = "soulforge" },
        { id = 12429, name = "Imperial Plate Leggings", classic = true, src = IMPERIAL, set = "imperial" },
    },
    feet = {
        { id = 272781, name = "Premier Knight-Champion's Chevalier Boots", src = pvp13(9), set = "fm" },
        { id = 272718, name = "Premier Chevalier Sabatons", src = PVP10, set = "chevalier" },
        { id = 273330, name = "Premier Knight-Champion's Luminous Boots", src = pvp13(9), set = "fmholy" },
        { id = 273365, name = "Premier Luminous Sabatons", src = PVP10, set = "luminous" },
        { id = 16472, name = "Marshal's Lamellar Boots", classic = true, set = "lamellar",
          src = "Classic Rank 12 boots. May not be obtainable in Forever; here to compare the look." },
        { id = 280926, name = "Justice Greaves", src = T1, set = "justice" },
        { id = 280932, name = "Justice Treads", src = T1, set = "justiceholy" },
        { id = 226974, name = "Soulforge Warboots", src = "Tier 0.5 quest chain.", set = "soulforge" },
        { id = 12426, name = "Imperial Plate Boots", classic = true, src = IMPERIAL, set = "imperial" },
    },
    mainhand = {
        { id = 272849, name = "Premier Grand Marshal's Glaive",
          src = "Champions' Hall in Stormwind. Epic polearm, Rank 14, level 60, speed 3.80." },
        { id = 19106, name = "Ice Barbed Spear", classic = true,
          src = "Alterac Valley quest reward (Hero of the Stormpike line, or Korrak the Bloodrager)." },
        { name = "Dreampiercer", src = "New Forever polearm. Source and id not in public databases yet." },
        { name = "Strataspike", src = "New Forever polearm. Source and id not in public databases yet." },
        { name = "Halberd of Regret", src = "New Forever polearm. Source and id not in public databases yet." },
        { name = "Knight's Lance", src = "New Forever polearm. Source and id not in public databases yet." },
    },
}

-- Whole outfits, one click each.
L.sets = {
    -- Kaladin Stormblessed (Stormlight Archive): gold-and-steel winged plate, no
    -- helm, dark blue tabard, silver-blue spear, dark cloak. Each slot lists
    -- its picks best first; the first one the client can show is used.
    { key = "kaladin", label = "Kaladin Stormblessed", pick = {
        head     = { 0 },                               -- 0 = hidden
        shoulder = { 272785, 272745, 16476 },
        back     = { 278539, 17078 },
        chest    = { 272782, 272742, 16473 },
        tabard   = { 15198, 5976, 19032 },
        wrist    = { 272778, 272721 },
        hands    = { 272780, 272719, 16471 },
        waist    = { 272779, 272720 },
        legs     = { 272784, 272744, 16475 },
        feet     = { 272781, 272718, 16472 },
        mainhand = { 19106, 272849 },
    } },
    { key = "fm",        label = "Field Marshal" },
    { key = "chevalier", label = "Chevalier (rare)" },
    { key = "fmholy",    label = "Luminous (epic)" },
    { key = "lamellar",  label = "Classic Lamellar" },
    { key = "justice",   label = "Justice" },
    { key = "soulforge", label = "Soulforge" },
    { key = "imperial",  label = "Imperial Plate" },
}

L.notes = {
    { "Blue glow", "Enchant Weapon - Icy Chill gives the frost glow, but it replaces your real weapon enchant, and players say the glow is faint on this engine. It cannot be previewed here." },
    { "Book on the belt", "No match found. Librams sit in the relic slot and are not drawn on the character." },
    { "Tabard crest", "Only a guild tabard lets you choose navy cloth with a silver crest." },
}
