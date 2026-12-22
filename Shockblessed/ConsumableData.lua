-------------------------------------------------------------------------------
-- Shockblessed -- ConsumableData.lua
--
-- The curated consumables for a Shockadin, grouped by stacking slot. Only one
-- buff per slot counts at a time, so a slot is also the unit the ring and the
-- readiness panel work in.
--
-- Stacking rules (Epiccarry, 13 Dec 2026; Method):
--   * one flask; it stacks with elixirs
--   * one elixir per stat group, no battle/guardian split
--   * one Well Fed, plus Dragonbreath Chili, plus one alcohol
--   * one oil or stone per weapon
--   * all potions share a 2 min cooldown; runes share a separate one
-------------------------------------------------------------------------------
local _, ns = ...

local D = {}
ns.ConsumableData = D

-- kind:
--   buff    an aura on the player; readiness wants it active
--   weapon  a temporary weapon enchant; readiness wants it active
--   potion  used in the fight; readiness only checks you carry some
--   rune    as potion, on its own cooldown
-- A slot is one stacking group: of everything listed in it, only one counts
-- at a time (a second one overwrites the first or adds nothing). Groups are
-- from Epiccarry's Forever stacking guide, cross-read with RankedBoost and
-- WarcraftMaps (17 Dec 2026). `rule` is shown on the ring.
--
-- optional = true: a physical or situational group. Its chamber appears on
-- the ring only while you carry something from it, and the readiness check
-- never asks for it.
D.slots = {
    { key = "flask",  label = "Flask",              kind = "buff",
      rule = "One flask at a time. Stacks with every elixir.",
      items = { "flask_supreme_power", "flask_distilled_wisdom", "flask_titans",
                "flask_natural_accuracy", "flask_natural_aggression" } },
    { key = "power",  label = "Spell power elixir", kind = "buff",
      rule = "One Arcane Elixir rank at a time. Stacks with Holy Power.",
      items = { "elixir_greater_arcane", "elixir_arcane", "elixir_lesser_arcane" } },
    { key = "holy",   label = "Holy elixir",        kind = "buff",
      rule = "Its own group: stacks with Greater Arcane.",
      items = { "elixir_holy_power" } },
    { key = "crit",   label = "Crit elixir",        kind = "buff",
      rule = "Only one 2% crit elixir counts. Owl also fills the intellect group, Mongoose the agility group and Grizzly the strength group.",
      items = { "elixir_owl", "elixir_sages", "elixir_mongoose", "elixir_grizzly", "elixir_whale" } },
    { key = "regen",  label = "Mana regen elixir",  kind = "buff",
      rule = "One Mageblood rank at a time.",
      items = { "elixir_greater_mageblood", "elixir_mageblood", "elixir_lesser_mageblood",
                "elixir_minor_mageblood", "elixir_wicked_regeneration" } },
    { key = "strength", label = "Strength elixir",  kind = "buff", optional = true,
      rule = "One strength elixir or Juju Power. Juju Power overwrites Greater Strength; Grizzly (crit group) also sits here.",
      items = { "juju_power", "elixir_greater_strength", "elixir_giants" } },
    { key = "agility", label = "Agility elixir",    kind = "buff", optional = true,
      rule = "One agility elixir. Mongoose (crit group) also sits here, so do not drink both.",
      items = { "elixir_greater_agility", "elixir_cunning" } },
    { key = "attack", label = "Attack power",       kind = "buff", optional = true,
      rule = "Juju Might and the firewaters do not stack: one of them.",
      items = { "juju_might", "winterfall_firewater", "distilled_firewater" } },
    { key = "intellect", label = "Intellect elixir", kind = "buff", optional = true,
      rule = "One intellect elixir. Elixir of the Owl (crit group) already gives Intellect, so these add nothing on top of it, nor under a mage's Arcane Intellect.",
      items = { "elixir_greater_intellect", "elixir_the_sages", "elixir_intellect" } },
    { key = "blasted", label = "Blasted Lands buff", kind = "buff", optional = true,
      rule = "Only one Blasted Lands buff at a time.",
      items = { "blasted_cerebral_cortex", "blasted_roids", "blasted_scorpok", "blasted_gizzard_gum", "blasted_lung_juice" } },
    { key = "food",   label = "Well Fed",           kind = "buff", auraNames = { "Well Fed" },
      rule = "One Well Fed at a time. Stacks with chili and one alcohol.",
      items = { "food_baked_salmon", "food_nightfin_soup", "food_runn_tum", "food_desert_dumplings", "food_sagefish_delight" } },
    { key = "chili",  label = "Chili",              kind = "buff",
      rule = "Its own effect: stacks with Well Fed.",
      items = { "food_dragonbreath_chili" } },
    { key = "oil",    label = "Weapon oil or stone", kind = "weapon",
      rule = "One oil or stone on the weapon.",
      items = { "oil_brilliant_wizard", "oil_wizard", "oil_brilliant_mana", "stone_elemental", "stone_dense" } },
    { key = "burst",  label = "Burst potion",       kind = "potion",
      rule = "Every potion shares one 2 minute cooldown.",
      items = { "potion_major_spellblasting", "potion_superior_spellblasting", "potion_major_frenzy" } },
    { key = "mana",   label = "Mana potion",        kind = "potion",
      rule = "Every potion shares one 2 minute cooldown.",
      items = { "potion_major_mana", "potion_superior_mana", "potion_major_rejuvenation" } },
    { key = "heal",   label = "Healing potion",     kind = "potion", optional = true,
      rule = "Every potion shares one 2 minute cooldown.",
      items = { "potion_major_healing", "potion_superior_healing" } },
    { key = "rune",   label = "Rune",               kind = "rune",
      rule = "Runes and healthstones share a 2 minute cooldown, separate from potions.",
      items = { "rune_demonic", "rune_dark" } },
}

-- name is what the item is called in game: an item with no id here (or a
-- wrong one) is recognised in your bags by its name and its id is learned
-- from there. names lists other spellings. source says how Kaladin gets it
-- (Alchemy 300, Cooking 14). Recipe skill levels for Classic-era items are
-- approximate.
D.items = {
    flask_supreme_power        = { id = 13512,  name = "Flask of Supreme Power",     note = "Spell damage, 2 h, persists through death", source = "Alchemy 300 (recipe: Flask of Supreme Power)" },
    flask_distilled_wisdom     = { id = 13511,  name = "Flask of Distilled Wisdom",  note = "Maximum mana, for long fights", source = "Alchemy 300" },
    flask_titans               = { id = 13510,  name = "Flask of the Titans",        note = "Health, for hard pulls and PvP", source = "Alchemy 300 (recipe: Flask of the Titans)" },
    flask_natural_accuracy     = { name = "Flask of Natural Accuracy",   note = "+2% hit, only in Hyjal and the Barrow Deeps", source = "Guardians of Hyjal" },
    flask_natural_aggression   = { name = "Flask of Natural Aggression", note = "+2% crit, only in Hyjal and the Barrow Deeps", source = "Guardians of Hyjal" },
    elixir_greater_arcane      = { id = 13454,  name = "Greater Arcane Elixir",      note = "+35 spell damage; stacks with Holy Power", source = "Alchemy 285" },
    elixir_arcane              = { id = 9155,   name = "Arcane Elixir",              note = "Weaker Greater Arcane; does not stack with it", source = "Alchemy 235" },
    elixir_lesser_arcane       = { name = "Lesser Arcane Elixir",        note = "Weakest rank", source = "Alchemy" },
    elixir_holy_power          = { id = 21546,  name = "Elixir of Holy Power",       note = "+40 Holy damage; stacks with Greater Arcane", source = "Alchemy 250; recipe drops from Dark Iron mobs in Searing Gorge" },
    elixir_owl                 = { id = 250337, name = "Elixir of the Owl",          note = "+25 Int, +2% crit; the caster pick", source = "Alchemy 280; recipe from Merchant's Favor vendors (Honored)" },
    elixir_sages               = { id = 250338, name = "Elixir of Sages",            note = "+25 Spirit, +2% crit. Not the level 38 Elixir of the Sages, which is in the intellect group", source = "Alchemy 275; recipe from Merchant's Favor vendors (Honored)" },
    elixir_mongoose            = { id = 13452,  name = "Elixir of the Mongoose",     note = "+25 Agi, +2% crit; blocks other agility elixirs", source = "Alchemy 280" },
    elixir_grizzly             = { name = "Elixir of the Grizzly",       note = "+25 Str, +2% crit; blocks other strength elixirs", source = "Alchemy" },
    elixir_whale               = { name = "Elixir of the Whale",         note = "+2% crit", source = "Alchemy" },
    elixir_greater_mageblood   = { id = 250341, name = "Greater Mageblood Elixir",   note = "20 mana every 5 s", source = "Alchemy 185; recipe from Merchant's Favor vendors (Friendly)" },
    elixir_mageblood           = { id = 20007,  name = "Mageblood Elixir", names = { "Mageblood Potion" }, note = "12 mana every 5 s", source = "Alchemy" },
    elixir_lesser_mageblood    = { name = "Lesser Mageblood Elixir",     note = "Lower rank", source = "Alchemy" },
    elixir_minor_mageblood     = { name = "Minor Mageblood Elixir",      note = "Lowest rank", source = "Alchemy" },
    elixir_wicked_regeneration = { name = "Elixir of Wicked Regeneration", note = "Mana and health regen; also blocks Troll's Blood", source = "Alchemy" },
    juju_power                 = { id = 12451,  name = "Juju Power",                 note = "+30 Str; overwrites Greater Strength", source = "Winterspring: Frostmaul E'ko to Witch Doctor Mau'ari" },
    elixir_greater_strength    = { name = "Elixir of Greater Strength",  note = "+25 Str", source = "Alchemy" },
    elixir_giants              = { id = 9206,   name = "Elixir of Giants",           note = "+25 Str (the Classic name)", source = "Alchemy 245" },
    elixir_greater_agility     = { id = 9187,   name = "Elixir of Greater Agility",  note = "+25 Agi", source = "Alchemy 240" },
    elixir_cunning             = { name = "Elixir of Cunning",           note = "+25 Agi and Int", source = "Alchemy" },
    juju_might                 = { id = 12460,  name = "Juju Might",                 note = "+40 attack power", source = "Winterspring: Winterfall E'ko to Witch Doctor Mau'ari" },
    winterfall_firewater       = { id = 12820,  name = "Winterfall Firewater",       note = "+35 melee attack power, 20 min", source = "Winterfall furbolgs, Winterspring; Auction House" },
    distilled_firewater        = { name = "Distilled Firewater",         note = "Same buff as Winterfall Firewater", source = "Auction House" },
    elixir_greater_intellect   = { id = 9179,   name = "Elixir of Greater Intellect", note = "+25 Int (becomes spell damage through Champion of the Light)", source = "Alchemy 235" },
    elixir_the_sages           = { id = 13447,  name = "Elixir of the Sages",        note = "+18 Int and Spirit, no crit. A different item from Elixir of Sages; also fills the spirit group", source = "Alchemy 270; Noggle's Lost Satchel" },
    elixir_intellect           = { name = "Elixir of Intellect",         note = "Lower rank", source = "Alchemy" },
    blasted_cerebral_cortex    = { id = 8423,   name = "Cerebral Cortex Compound",   note = "+25 Int, 1 h", source = "Blasted Lands hand-in quest" },
    blasted_roids              = { id = 8410,   name = "R.O.I.D.S.",                 note = "+25 Str, 1 h", source = "Blasted Lands hand-in quest" },
    blasted_scorpok            = { id = 8412,   name = "Ground Scorpok Assay",       note = "+25 Agi, 1 h", source = "Blasted Lands hand-in quest" },
    blasted_gizzard_gum        = { id = 8424,   name = "Gizzard Gum",                note = "+25 Spirit, 1 h", source = "Blasted Lands hand-in quest" },
    blasted_lung_juice         = { id = 8411,   name = "Lung Juice Cocktail",        note = "+25 Sta, 1 h", source = "Blasted Lands hand-in quest" },
    food_baked_salmon          = { id = 13935,  name = "Baked Salmon",               note = "Well Fed, 15 min", source = "Cooking 275 (yours is 14): buy it from the Auction House" },
    food_nightfin_soup         = { id = 13931,  name = "Nightfin Soup",              note = "Mana regen Well Fed", source = "Cooking 250 (yours is 14): buy it from the Auction House" },
    food_runn_tum              = { id = 18254,  name = "Runn Tum Tuber Surprise",    note = "+10 Int Well Fed", source = "Cooking 275; Dire Maul tubers; Auction House" },
    food_desert_dumplings      = { id = 20452,  name = "Smoked Desert Dumplings",    note = "+20 Str Well Fed", source = "Cooking 285; Silithus; Auction House" },
    food_sagefish_delight      = { id = 21217,  name = "Sagefish Delight",           note = "Mana regen Well Fed", source = "Cooking 175; Auction House" },
    food_dragonbreath_chili    = { id = 12217,  name = "Dragonbreath Chili",         note = "Stacks with Well Fed, 10 min", source = "Cooking 200 (yours is 14): buy it from the Auction House" },
    oil_brilliant_wizard       = { id = 20749,  name = "Brilliant Wizard Oil",       note = "+36 spell power, +1% crit, 30 min", source = "Enchanting: buy it from the Auction House" },
    oil_wizard                 = { id = 20750,  name = "Wizard Oil",                 note = "Spell power, 30 min", source = "Enchanting: buy it from the Auction House" },
    oil_brilliant_mana         = { id = 20748,  name = "Brilliant Mana Oil",         note = "Mana regen and healing, 30 min", source = "Enchanting: buy it from the Auction House" },
    stone_elemental            = { id = 18262,  name = "Elemental Sharpening Stone", note = "+2% melee crit, 30 min", source = "Blacksmithing 300; Auction House" },
    stone_dense                = { id = 12404,  name = "Dense Sharpening Stone",     note = "+8 weapon damage, 30 min", source = "Blacksmithing 250; Auction House" },
    potion_major_spellblasting = { id = 250937, name = "Major Spellblasting Potion", note = "+47 spell damage for 30 s", source = "Alchemy 285; recipe from Merchant's Favor vendors (Honored)" },
    potion_superior_spellblasting = { name = "Superior Spellblasting Potion", note = "Lower rank of the spell damage potion", source = "Alchemy" },
    potion_major_frenzy        = { name = "Major Frenzy Potion",         note = "Melee burst", source = "Alchemy" },
    potion_major_mana          = { id = 13444,  name = "Major Mana Potion",          note = "Mana", source = "Alchemy 295" },
    potion_superior_mana       = { id = 13443,  name = "Superior Mana Potion",       note = "Less mana, cheaper", source = "Alchemy 260" },
    potion_major_rejuvenation  = { id = 18253,  name = "Major Rejuvenation Potion",  note = "Health and mana", source = "Alchemy 300" },
    potion_major_healing       = { id = 13446,  name = "Major Healing Potion",       note = "Health", source = "Alchemy 275" },
    potion_superior_healing    = { id = 3928,   name = "Superior Healing Potion",    note = "Less health, cheaper", source = "Alchemy 215" },
    rune_demonic               = { id = 12662,  name = "Demonic Rune",               note = "Mana; rune cooldown, separate from potions", source = "Drops in level 55+ dungeons; Auction House" },
    rune_dark                  = { id = 20520,  name = "Dark Rune",                  note = "Mana; rune cooldown, separate from potions", source = "Drops from undead in Scholomance and Stratholme; Auction House" },
}

D.slotByKey = {}
for i, slot in ipairs(D.slots) do
    slot.index = i
    D.slotByKey[slot.key] = slot
    for _, itemKey in ipairs(slot.items) do D.items[itemKey].slot = slot.key end
end
for key, item in pairs(D.items) do item.key = key end

-- Ids checked in game on Kaladin (the ring used and counted these). Every
-- other id is from Classic references and is dropped if the client's name
-- for it does not match, so a wrong id can never use the wrong item.
for _, key in ipairs({
    "flask_supreme_power", "flask_titans", "elixir_greater_arcane", "elixir_arcane", "elixir_holy_power",
    "elixir_owl", "elixir_sages", "elixir_mongoose", "elixir_greater_mageblood", "elixir_mageblood",
    "food_baked_salmon", "food_nightfin_soup", "food_dragonbreath_chili", "oil_brilliant_wizard", "oil_wizard",
    "potion_major_spellblasting", "potion_major_mana", "rune_demonic", "rune_dark",
}) do D.items[key].trusted = true end

