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
--
-- The outfits added on 2026-12-22 (town clothes, old plate and mail sets)
-- were researched on forums and item page comments; each set names what was
-- read in `fans`, with the address in `url`. Their ids were checked against
-- wowhead.com/forever and the Forever item list, and are `classic` too, so
-- the client still has the last word.
-------------------------------------------------------------------------------
local _, ns = ...

local PVP10 = "Honour vendor, Champions' Hall in Stormwind. Rare, Rank 10, level 55. Honour Points and Battleground Marks."
local function pvp13(rank)
    return ("Honour vendor, Champions' Hall in Stormwind. Epic, Rank %d, level 60."):format(rank)
end
local T1 = "Tier 1 token from a raid boss (Onyxia's Lair, Barrow Deeps, Hyjal Summit); hand in to Loren Ravenlock on Mount Hyjal."
local T1_CRAFT = "Tier 1. No token drops yet: Blacksmithing craft only for now."
local IMPERIAL = "Blacksmithing craft (Imperial Plate), or the auction house."

local LF = " Lightforge set (dungeon set 1)."
local OL = "Uncommon, binds on equip: random drop from level 43 to 50 monsters, or the auction house."
local DB = "Scholomance."
local SM = "Scarlet Monastery."
local NOTYET = "The Classic source is not open in Forever yet: "
local TAILOR = "Tailoring, or the auction house."

local L = {}
ns.LooksData = L

L.slots = {
    { key = "head",     label = "Head",      inv = 1 },
    { key = "shoulder", label = "Shoulders", inv = 3 },
    { key = "back",     label = "Cloak",     inv = 15 },
    { key = "chest",    label = "Chest",     inv = 5 },
    { key = "shirt",    label = "Shirt",     inv = 4 },
    { key = "tabard",   label = "Tabard",    inv = 19 },
    { key = "wrist",    label = "Wrists",    inv = 9 },
    { key = "hands",    label = "Hands",     inv = 10 },
    { key = "waist",    label = "Waist",     inv = 6 },
    { key = "legs",     label = "Legs",      inv = 7 },
    { key = "feet",     label = "Feet",      inv = 8 },
    { key = "mainhand", label = "Weapon",    inv = 16 },
    { key = "offhand",  label = "Shield",    inv = 17 },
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
        { id = 16727, name = "Lightforge Helm", classic = true, src = "Scholomance, Darkmaster Gandling." .. LF, set = "lightforge" },
        { id = 10207, name = "Overlord's Crown", classic = true, src = OL, set = "overlord" },
        { id = 16731, name = "Helm of Valor", classic = true, src = "Scholomance, Darkmaster Gandling.", set = "valor" },
        { id = 7719, name = "Raging Berserker's Helm", classic = true, src = "Scarlet Monastery Armory, Herod. Mail." },
        { id = 16955, name = "Judgement Crown", classic = true, src = NOTYET .. "Classic tier 2.", set = "judgement" },
        { id = 21387, name = "Avenger's Crown", classic = true, src = NOTYET .. "Temple of Ahn'Qiraj.", set = "avenger" },
        { id = 22428, name = "Redemption Headpiece", classic = true, src = NOTYET .. "Naxxramas.", set = "redemption" },
        { id = 8749, name = "Crochet Hat", classic = true, src = "Grey cloth hat. Random drop from troll and other level 40 monsters, or the auction house." },
        { id = 19972, name = "Lucky Fishing Hat", classic = true, src = "Stranglethorn Fishing Extravaganza, reward for the rare fish." },
        { id = 10030, name = "Admiral's Hat", classic = true, src = TAILOR },
        { id = 2955, name = "First Mate Hat", classic = true, src = "Very rare drop from Bloodsail pirates in Stranglethorn, or the auction house." },
        { id = 21524, name = "Red Winter Hat", classic = true, src = "Feast of Winter Veil: seasonal drop from dungeon bosses and other monsters." },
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
        { id = 16729, name = "Lightforge Spaulders", classic = true, src = "Blackrock Spire." .. LF, set = "lightforge" },
        { id = 10209, name = "Overlord's Spaulders", classic = true, src = OL, set = "overlord" },
        { id = 16733, name = "Spaulders of Valor", classic = true, src = "Blackrock Spire, Warchief Rend Blackhand.", set = "valor" },
        { id = 7718, name = "Herod's Shoulder", classic = true, src = "Scarlet Monastery Armory, Herod. Mail." },
        { id = 16953, name = "Judgement Spaulders", classic = true, src = NOTYET .. "Blackwing Lair.", set = "judgement" },
        { id = 21391, name = "Avenger's Pauldrons", classic = true, src = NOTYET .. "Temple of Ahn'Qiraj.", set = "avenger" },
        { id = 22429, name = "Redemption Spaulders", classic = true, src = NOTYET .. "Naxxramas.", set = "redemption" },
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
        { id = 16726, name = "Lightforge Breastplate", classic = true, src = "Blackrock Spire, General Drakkisath." .. LF, set = "lightforge" },
        { id = 10203, name = "Overlord's Chestplate", classic = true, src = OL, set = "overlord" },
        { id = 16730, name = "Breastplate of Valor", classic = true, src = "Blackrock Spire, General Drakkisath.", set = "valor" },
        { id = 14624, name = "Deathbone Chestplate", classic = true, src = DB, set = "deathbone" },
        { id = 10328, name = "Scarlet Chestpiece", classic = true, src = SM .. " Rare drop. Mail.", set = "scarlet" },
        { id = 16958, name = "Judgement Breastplate", classic = true, src = NOTYET .. "Blackwing Lair.", set = "judgement" },
        { id = 21389, name = "Avenger's Breastplate", classic = true, src = NOTYET .. "Temple of Ahn'Qiraj.", set = "avenger" },
        { id = 22425, name = "Redemption Tunic", classic = true, src = NOTYET .. "Naxxramas.", set = "redemption" },
        { id = 6263, name = "Blue Overalls", classic = true, src = TAILOR },
        { id = 10036, name = "Tuxedo Jacket", classic = true, src = TAILOR },
        { id = 6241, name = "White Linen Robe", classic = true, src = TAILOR },
        { id = 21541, name = "Festive Black Pant Suit", classic = true, src = "Lunar Festival quest reward (seasonal)." },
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
        { id = 23192, name = "Tabard of the Scarlet Crusade", classic = true, src = "Scarlet Monastery Armory: about 1% from the Scarlet Trainees after Herod." },
        { id = 22999, name = "Tabard of the Argent Dawn", classic = true, src = "Scourge Invasion event. May not be obtainable right now." },
    },
    shirt = {
        { id = 16059, name = "Common Brown Shirt", classic = true, src = "Clothing vendors in Stormwind and Ironforge." },
        { id = 2575, name = "Red Linen Shirt", classic = true, src = TAILOR },
        { id = 2579, name = "Green Linen Shirt", classic = true, src = TAILOR },
        { id = 10034, name = "Tuxedo Shirt", classic = true, src = TAILOR },
        { id = 6795, name = "White Swashbuckler's Shirt", classic = true, src = TAILOR },
        { id = 6796, name = "Red Swashbuckler's Shirt", classic = true, src = TAILOR },
        { id = 4336, name = "Black Swashbuckler's Shirt", classic = true, src = TAILOR },
        { id = 4334, name = "Formal White Shirt", classic = true, src = TAILOR },
        { id = 4335, name = "Rich Purple Silk Shirt", classic = true, src = TAILOR },
        -- the game spells it Sanders'; the old spelling stays as a second name in case this client differs
        { id = 3342, name = "Captain Sanders' Shirt", names = { "Captain Sander's Shirt" }, classic = true,
          src = "Westfall quest, Captain Sanders' Hidden Treasure." },
        { id = 45, name = "Squire's Shirt", classic = true, src = "What a human paladin starts the game in." },
    },
    offhand = {
        { id = 7726, name = "Aegis of the Scarlet Commander", classic = true, src = "Scarlet Monastery Cathedral, Scarlet Commander Mograine." },
        { id = 9974, name = "Overlord's Shield", classic = true, src = OL },
    },
    wrist = {
        { id = 272778, name = "Premier Knight-Captain's Chevalier Armguards", src = pvp13(8), set = "fm" },
        { id = 272721, name = "Premier Chevalier Armsplints", src = PVP10, set = "chevalier" },
        { id = 273327, name = "Premier Knight-Captain's Luminous Armguards", src = pvp13(8), set = "fmholy" },
        { id = 273364, name = "Premier Luminous Armsplints", src = PVP10, set = "luminous" },
        { id = 226970, name = "Soulforge Bracers", src = "Tier 0.5 quest chain, first step.", set = "soulforge" },
        { id = 12425, name = "Imperial Plate Bracers", classic = true, src = IMPERIAL, set = "imperial" },
        { id = 16722, name = "Lightforge Bracers", classic = true, src = "Scholomance, or the auction house." .. LF, set = "lightforge" },
        { id = 10202, name = "Overlord's Vambraces", classic = true, src = OL, set = "overlord" },
        { id = 16735, name = "Bracers of Valor", classic = true, src = "Blackrock Spire, or the auction house.", set = "valor" },
        { id = 10333, name = "Scarlet Wristguards", classic = true, src = SM .. " Mail.", set = "scarlet" },
        { id = 16951, name = "Judgement Bindings", classic = true, src = NOTYET .. "Blackwing Lair.", set = "judgement" },
        { id = 22424, name = "Redemption Wristguards", classic = true, src = NOTYET .. "Naxxramas.", set = "redemption" },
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
        { id = 16724, name = "Lightforge Gauntlets", classic = true, src = "Stratholme, or the auction house." .. LF, set = "lightforge" },
        { id = 10205, name = "Overlord's Gauntlets", classic = true, src = OL, set = "overlord" },
        { id = 16737, name = "Gauntlets of Valor", classic = true, src = "Stratholme, Ramstein the Gorger.", set = "valor" },
        { id = 14622, name = "Deathbone Gauntlets", classic = true, src = DB, set = "deathbone" },
        { id = 10331, name = "Scarlet Gauntlets", classic = true, src = SM .. " Mail.", set = "scarlet" },
        { id = 16956, name = "Judgement Gauntlets", classic = true, src = NOTYET .. "Blackwing Lair.", set = "judgement" },
        { id = 21623, name = "Gauntlets of the Righteous Champion", classic = true, src = NOTYET .. "Temple of Ahn'Qiraj.", set = "avenger" },
        { id = 22426, name = "Redemption Handguards", classic = true, src = NOTYET .. "Naxxramas.", set = "redemption" },
        { id = 6202, name = "Fingerless Gloves", classic = true, src = TAILOR },
    },
    waist = {
        { id = 272779, name = "Premier Knight-Captain's Chevalier Belt", src = pvp13(8), set = "fm" },
        { id = 272720, name = "Premier Chevalier Cinch", src = PVP10, set = "chevalier" },
        { id = 273328, name = "Premier Knight-Captain's Luminous Belt", src = pvp13(8), set = "fmholy" },
        { id = 273366, name = "Premier Luminous Cinch", src = PVP10, set = "luminous" },
        { id = 226971, name = "Soulforge Belt", src = "Tier 0.5 quest chain.", set = "soulforge" },
        { id = 12424, name = "Imperial Plate Belt", classic = true, src = IMPERIAL, set = "imperial" },
        { id = 16723, name = "Lightforge Belt", classic = true, src = "Stratholme, or the auction house." .. LF, set = "lightforge" },
        { id = 10206, name = "Overlord's Girdle", classic = true, src = OL, set = "overlord" },
        { id = 16736, name = "Belt of Valor", classic = true, src = "Stratholme, or the auction house.", set = "valor" },
        { id = 14620, name = "Deathbone Girdle", classic = true, src = DB, set = "deathbone" },
        { id = 10329, name = "Scarlet Belt", classic = true, src = SM .. " Mail.", set = "scarlet" },
        { id = 16952, name = "Judgement Belt", classic = true, src = NOTYET .. "Blackwing Lair.", set = "judgement" },
        { id = 21606, name = "Belt of the Fallen Emperor", classic = true, src = NOTYET .. "Temple of Ahn'Qiraj.", set = "avenger" },
        { id = 22431, name = "Redemption Girdle", classic = true, src = NOTYET .. "Naxxramas.", set = "redemption" },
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
        { id = 16728, name = "Lightforge Legplates", classic = true, src = "Stratholme, Baron Rivendare." .. LF, set = "lightforge" },
        { id = 10208, name = "Overlord's Legplates", classic = true, src = OL, set = "overlord" },
        { id = 16732, name = "Legplates of Valor", classic = true, src = "Stratholme, Baron Rivendare.", set = "valor" },
        { id = 14623, name = "Deathbone Legguards", classic = true, src = DB, set = "deathbone" },
        { id = 10330, name = "Scarlet Leggings", classic = true, src = SM .. " Mail.", set = "scarlet" },
        { id = 16954, name = "Judgement Legplates", classic = true, src = NOTYET .. "Molten Core.", set = "judgement" },
        { id = 21390, name = "Avenger's Legguards", classic = true, src = NOTYET .. "Temple of Ahn'Qiraj.", set = "avenger" },
        { id = 22427, name = "Redemption Legguards", classic = true, src = NOTYET .. "Naxxramas.", set = "redemption" },
        { id = 10035, name = "Tuxedo Pants", classic = true, src = TAILOR },
        { id = 4343, name = "Brown Linen Pants", classic = true, src = TAILOR },
        { id = 44, name = "Squire's Pants", classic = true, src = "What a human paladin starts the game in." },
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
        { id = 16725, name = "Lightforge Boots", classic = true, src = "Stratholme, Balnazzar." .. LF, set = "lightforge" },
        { id = 10201, name = "Overlord's Greaves", classic = true, src = OL, set = "overlord" },
        { id = 16734, name = "Boots of Valor", classic = true, src = "Scholomance, Kirtonos the Herald.", set = "valor" },
        { id = 14621, name = "Deathbone Sabatons", classic = true, src = DB, set = "deathbone" },
        { id = 10332, name = "Scarlet Boots", classic = true, src = SM .. " Rare drop. Mail.", set = "scarlet" },
        { id = 16957, name = "Judgement Sabatons", classic = true, src = NOTYET .. "Blackwing Lair.", set = "judgement" },
        { id = 21388, name = "Avenger's Greaves", classic = true, src = NOTYET .. "Temple of Ahn'Qiraj.", set = "avenger" },
        { id = 22430, name = "Redemption Boots", classic = true, src = NOTYET .. "Naxxramas.", set = "redemption" },
        { id = 840, name = "Heavy Weave Shoes", classic = true, src = "Clothing vendors in Stormwind and Ironforge." },
        { id = 792, name = "Knitted Sandals", classic = true, src = "Clothing vendors in Stormwind and elsewhere." },
        { id = 19969, name = "Nat Pagle's Extreme Anglin' Boots", classic = true, src = "Stranglethorn Fishing Extravaganza, reward for a rare fish." },
        { id = 43, name = "Squire's Boots", classic = true, src = "What a human paladin starts the game in." },
    },
    mainhand = {
        { id = 272849, name = "Premier Grand Marshal's Glaive",
          src = "Champions' Hall in Stormwind. Epic polearm, Rank 14, level 60, speed 3.80." },
        { id = 19106, name = "Ice Barbed Spear", classic = true,
          src = "Alterac Valley quest reward (Hero of the Stormpike line, or Korrak the Bloodrager)." },
        { id = 278202, name = "Dreampiercer", classic = true, src = "Raid drop, Bandalar in Hyjal Summit. Epic polearm." },
        { id = 278614, name = "Strataspike", classic = true, src = "Raid drop, Amethrax in the Barrow Deeps. Epic polearm." },
        { id = 278228, name = "Halberd of Regret", classic = true, src = "Raid drop, Gharalis the Abyssal in Hyjal Summit. Epic polearm." },
        { id = 281296, name = "Knight's Lance", classic = true, src = "New Forever polearm. Where it drops is not in public databases yet." },
        { id = 7717, name = "Ravager", classic = true, src = "Scarlet Monastery Armory, Herod. Two-handed axe." },
        { id = 7960, name = "Truesilver Champion", classic = true, src = "Blacksmithing, or the auction house. Two-handed sword." },
        { id = 1485, name = "Pitchfork", classic = true, src = "Drops from Farmer Ray, or the auction house. Polearm." },
        { id = 5956, name = "Blacksmith Hammer", classic = true, src = "Trade goods vendors in every city." },
        { id = 6365, name = "Strong Fishing Pole", classic = true, src = "Fishing vendors, limited stock." },
    },
}

-- Whole outfits, one click each.
L.groups = {
    { key = "paladin", label = "Paladin" },
    { key = "old",     label = "Old school" },
    { key = "town",    label = "Town" },
    { key = "fun",     label = "Fun" },
    { key = "later",   label = "Not out yet" },
}

-- How an outfit can be used for real, by armour type.
L.wear = {
    plate = "Plate: the Transmogrifier can put it over your plate.",
    mail  = "Mail: wear the pieces, or put the look over other mail.",
    cloth = "Cloth: wear the pieces in town. It cannot go over plate.",
}

-- Whole outfits, one click each. A set takes every piece tagged `set = key`,
-- or its own `pick` lists: best first, 0 = hidden, and the first piece the
-- client can show is used. With `bare`, slots without a pick are hidden;
-- otherwise they stay as worn.
L.sets = {
    -- Kaladin Stormblessed (Stormlight Archive): gold-and-steel winged plate, no
    -- helm, dark blue tabard, silver-blue spear, dark cloak.
    { key = "kaladin", label = "Kaladin Stormblessed", group = "paladin", wear = "plate",
      look = "Gold and steel winged plate, navy tabard, frost spear.", pick = {
        head     = { 0 },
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
        offhand  = { 0 },
    } },
    { key = "fm",         label = "Field Marshal",      group = "paladin", wear = "plate", look = "The epic PvP plate, eagle shoulders and all." },
    { key = "chevalier",  label = "Chevalier (rare)",   group = "paladin", wear = "plate", look = "The rare version of the PvP plate." },
    { key = "fmholy",     label = "Luminous (epic)",    group = "paladin", wear = "plate", look = "The healer's PvP plate." },
    { key = "justice",    label = "Justice",            group = "paladin", wear = "plate", look = "Forever's own paladin tier 1." },
    { key = "soulforge",  label = "Soulforge",          group = "paladin", wear = "plate", look = "Tier 0.5, the upgraded Lightforge." },
    { key = "lightforge", label = "Lightforge",         group = "paladin", wear = "plate",
      look = "The classic golden dungeon plate.",
      fans = "Wowhead comments: good looking armour, but several dislike the helm.",
      url = "https://www.wowhead.com/forever/item-set=188" },

    { key = "overlord", label = "Overlord's Plate", group = "old", wear = "plate",
      look = "A plain, heavy medieval knight. Cheap on the auction house.",
      fans = "The top pick in the EU forum thread \"Medieval armor transmog\".",
      url = "https://eu.forums.blizzard.com/en/wow/t/medieval-armor-transmog/122580" },
    { key = "imperial", label = "Imperial Plate", group = "old", wear = "plate",
      look = "Blacksmith's plate that looks like the city watch.",
      fans = "Wowhead comments compare it to a Stormwind guard.",
      url = "https://www.wowhead.com/forever/item-set=321" },
    { key = "valor", label = "Battlegear of Valor", group = "old", wear = "plate",
      look = "The warrior dungeon set, worn as a plain knight.",
      fans = "Little said about it; one Wowhead comment says it looks great.",
      url = "https://www.wowhead.com/forever/item-set=189" },
    { key = "deathbone", label = "Deathbone Guardian", group = "old", wear = "plate",
      look = "A grim bone knight out of Scholomance, no helm.",
      fans = "A Wowhead commenter calls it one of the better looking armours in the game.",
      url = "https://www.wowhead.com/forever/item=14624", pick = { head = { 0 } } },
    { key = "scarlet", label = "Scarlet Crusader", group = "old", wear = "mail",
      look = "Red and white zealot with Herod's helm, shoulders and axe.",
      fans = "Wowhead comments on the tabard put these pieces together.",
      url = "https://www.wowhead.com/forever/item=23192", pick = {
        head = { 7719 }, shoulder = { 7718 }, shirt = { 2575 }, tabard = { 23192 }, mainhand = { 7717 }, offhand = { 0 },
    } },

    { key = "farmhand", label = "Westfall Farmhand", group = "town", wear = "cloth", bare = true,
      look = "Blue overalls, a sun hat and a pitchfork.",
      fans = "Wowhead comments suggest overalls and pitchfork as a farmer outfit.",
      url = "https://www.wowhead.com/forever/item=1485", pick = {
        head = { 8749 }, chest = { 6263 }, shirt = { 16059 }, feet = { 792 }, mainhand = { 1485 },
    } },
    { key = "angler", label = "Booty Bay Angler", group = "town", wear = "cloth", bare = true,
      look = "The fishing contest winner on a day off.",
      fans = "Hat and boots are named in the overalls comments; the mix is ours.",
      url = "https://www.wowhead.com/forever/item=6263", pick = {
        head = { 19972 }, chest = { 6263 }, shirt = { 16059 }, feet = { 19969, 840 }, mainhand = { 6365 },
    } },
    { key = "tuxedo", label = "Cathedral Wedding", group = "town", wear = "cloth", bare = true,
      look = "Black tie: tuxedo jacket, shirt, trousers and dark shoes.",
      fans = "Wowhead comments pair the tuxedo with exactly these shoes.",
      url = "https://www.wowhead.com/forever/item=10036", pick = {
        chest = { 10036 }, shirt = { 10034 }, legs = { 10035 }, feet = { 840 },
    } },
    { key = "noble", label = "Noble in Town", group = "town", wear = "cloth", bare = true,
      look = "Purple silk shirt over dress trousers.",
      fans = "Commenters like the shirt's true purple; the mix is ours.",
      url = "https://www.wowhead.com/forever/item=4335", pick = {
        shirt = { 4335 }, legs = { 10035 }, feet = { 840 },
    } },
    { key = "smith", label = "Forge Day Off", group = "town", wear = "cloth", bare = true,
      look = "Brown shirt, work trousers and a smith's hammer.",
      fans = "A blacksmith is named in the \"Humble mogging\" thread; the pieces are ours.",
      url = "https://us.forums.blizzard.com/en/wow/t/humble-mogging/690799", pick = {
        shirt = { 16059 }, legs = { 4343 }, feet = { 840 }, hands = { 6202 }, mainhand = { 5956 },
    } },
    { key = "initiate", label = "Cathedral Initiate", group = "town", wear = "cloth", bare = true,
      look = "A humble cleric in a white robe and sandals.",
      fans = "Wowhead comments like the robe; the mix is ours.",
      url = "https://www.wowhead.com/forever/item=6241", pick = {
        chest = { 6241 }, feet = { 792 },
    } },
    { key = "squire", label = "Day One Squire", group = "town", wear = "cloth", bare = true,
      look = "What a human paladin wears on the first day.",
      fans = "No fan page: this is simply the starting outfit.",
      url = "https://www.wowhead.com/forever/item=45", pick = {
        shirt = { 45 }, legs = { 44 }, feet = { 43 },
    } },

    { key = "admiral", label = "Admiral of the Light", group = "fun", wear = "cloth", bare = true,
      look = "Admiral's hat and a white swashbuckler's shirt.",
      fans = "The shirts are in Wowhead's Pirates' Day guide; the mix is ours.",
      url = "https://www.wowhead.com/forever/item=10030", pick = {
        head = { 10030 }, shirt = { 6795, 6796, 4336 }, legs = { 10035 }, feet = { 840 },
    } },
    { key = "deckhand", label = "Shore Leave Deckhand", group = "fun", wear = "cloth", bare = true,
      look = "First Mate Hat, sailor's shirt, barefoot.",
      fans = "Wowhead comments use the shirt for a pirate; the mix is ours.",
      url = "https://www.wowhead.com/forever/item=3342", pick = {
        head = { 2955 }, shirt = { 3342 }, legs = { 4343 },
    } },
    { key = "plumber", label = "The Plumber", group = "fun", wear = "cloth", bare = true,
      look = "Red shirt, blue overalls, one hammer.",
      fans = "A running joke in the overalls comments on Wowhead.",
      url = "https://www.wowhead.com/forever/item=6263", pick = {
        chest = { 6263 }, shirt = { 2575 }, feet = { 840 }, mainhand = { 5956 },
    } },
    { key = "winterveil", label = "Winter Veil", group = "fun", wear = "cloth", bare = true,
      look = "Red hat, red shirt, dress trousers.",
      fans = "Our own mix for the season.",
      url = "https://www.wowhead.com/forever/item=21524", pick = {
        head = { 21524 }, shirt = { 2575 }, legs = { 10035 }, feet = { 840 },
    } },
    { key = "lunar", label = "Lunar Festival Best", group = "fun", wear = "cloth", bare = true,
      look = "The festival's black suit.",
      fans = "A Wowhead commenter wears the suit to formal guild events.",
      url = "https://www.wowhead.com/forever/item=21541", pick = {
        chest = { 21541 }, feet = { 840 },
    } },

    { key = "judgement", label = "Judgement", group = "later", wear = "plate",
      look = "The hooded tier 2: the best known paladin look of all.",
      fans = "Called the most iconic paladin set in the US forum thread \"Most iconic Class sets\".",
      url = "https://us.forums.blizzard.com/en/wow/t/most-iconic-class-sets/1639165" },
    { key = "avenger", label = "Avenger's", group = "later", wear = "plate",
      look = "Strange golden Ahn'Qiraj plate. Loved or hated.",
      fans = "One of Engadget's four retribution looks; many others call it ugly.",
      url = "https://www.engadget.com/2013-04-24-four-transmog-sets-for-todays-retro-bution-paladin.html" },
    { key = "redemption", label = "Redemption", group = "later", wear = "plate",
      look = "Tier 3 from Naxxramas, the prestige set.",
      fans = "A pick in the US forum thread \"Best paladin transmog?\"; opinions differ.",
      url = "https://us.forums.blizzard.com/en/wow/t/best-paladin-transmog/486780" },
    { key = "lamellar", label = "Classic Lamellar", group = "later", wear = "plate",
      look = "The original Classic Rank 13 plate.",
      fans = "The same thread recommends it with a battleground tabard.",
      url = "https://us.forums.blizzard.com/en/wow/t/best-paladin-transmog/486780" },
}

L.notes = {
    { "Using a look for real", "The Transmogrifier only swaps looks inside one armour type: plate over plate, mail over mail, cloth over cloth. So the town clothes have to be worn, not painted over your plate (Method, Warcraft Tavern)." },
    { "Blue glow", "Enchant Weapon - Icy Chill gives the frost glow, but it replaces your real weapon enchant, and players say the glow is faint on this engine. It cannot be previewed here." },
    { "Book on the belt", "No match found. Librams sit in the relic slot and are not drawn on the character." },
    { "Tabard crest", "Only a guild tabard lets you choose navy cloth with a silver crest." },
}
