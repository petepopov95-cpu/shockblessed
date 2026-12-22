-------------------------------------------------------------------------------
-- Shockblessed -- RoadmapData.lua
--
-- The level-58 gear roadmap for Kaladin (Alliance Shockadin, LW 250, Alch 300).
-- Per slot: what to chase now (reachable at 58), whether the Lightforge (T0)
-- piece is worth farming for its Soulforge (T0.5) upgrade, and the final pick
-- at 60+. Grades and DPS deltas come from GearData.lua (SixtySim etc.).
--
-- Drop sources checked 2026-12-19 against: wowtbc.gg Forever Stratholme loot
-- table (Timmy: Lightforge Gauntlets; Balnazzar: Lightforge Boots, Hammer of
-- the Grand Crusader; Rivendare: Lightforge Legplates; Willey: Nacreous Shell
-- Necklace), metaforge.app (Lightforge Spaulders: The Beast, UBRS, ~18-20%),
-- lfcarry.com Lightforge guide, conquestcapped.com Tier 0.5 questline (all
-- quests need level 58; four turn-ins). `check = true` = sources disagree.
--
-- priority: lower = chase sooner (gain for the effort at 58).
--
-- 2026-12-22: the grades in this file are the level-58 ones and are no longer
-- shown; GearPresets grades the lists now. The `advice` lines are printed on
-- the Gear page, so the ones that argued with the current grades (hands,
-- chest, shoulders, feet) were removed and the rest say only what holds in
-- both presets. Do not put "best" or "beats" in an advice line again.
-------------------------------------------------------------------------------
local _, ns = ...

local R = {}
ns.RoadmapData = R

R.updated = "2026-12-19"

-- Tier 0.5 turn-ins, in quest order. Each consumes the listed Lightforge pieces.
R.chain = {
    { step = 1, quest = "An Earnest Proposition", gives = "Soulforge Bracers", t0 = { 16722 },
      note = "Starts with Deliana in Ironforge. Bracers are Bind on Equip: buy them." },
    { step = 2, quest = "Just Compensation", gives = "Soulforge Belt + Gauntlets", t0 = { 16723, 16724 },
      note = "Belt is Bind on Equip; Gauntlets drop from Timmy the Cruel (Stratholme Live)." },
    { step = 3, quest = "Anthion's Parting Words", gives = "Soulforge Spaulders, Legplates, Warboots", t0 = { 16729, 16728, 16725 },
      note = "Shoulders: The Beast (UBRS). Legs: Baron Rivendare. Boots: Balnazzar." },
    { step = 4, quest = "Saving the Best for Last", gives = "Soulforge Greathelm + Breastplate", t0 = { 16727, 16726 },
      note = "Helm: Darkmaster Gandling (Scholomance). Chest: General Drakkisath (UBRS). Ends with Lord Valthalak." },
}

R.lightforge = {
    [16727] = "Lightforge Helm",   [16729] = "Lightforge Spaulders", [16726] = "Lightforge Breastplate",
    [16722] = "Lightforge Bracers", [16724] = "Lightforge Gauntlets", [16723] = "Lightforge Belt",
    [16728] = "Lightforge Legplates", [16725] = "Lightforge Boots",
}

-- Runs worth doing at 58, best first.
R.runs = {
    { name = "Stratholme Live", why = "Nacreous Shell Necklace (Willey), Hammer of the Grand Crusader + Lightforge Boots (Balnazzar), Lightforge Gauntlets (Timmy)" },
    { name = "Upper Blackrock Spire", why = "Lightforge Spaulders (The Beast), Briarwood Reed (Jed), Lightforge Breastplate (Drakkisath)" },
    { name = "Scholomance", why = "Don Mauricio's Band (Gandling), Lightforge Helm (Gandling), Barovian Family Sword (Jandice)" },
    { name = "Lower Blackrock Spire", why = "Heart of Wyrmthalak, Smolderweb's Eye (hit), Lightforge Belt off trash" },
}

-- Leatherworking 250 -> 300 unlocks three top crafts.
R.profession = {
    skill = "Leatherworking", need = 300,
    unlocks = {
        { name = "Dawn Armor", id = 252483, slot = "Chest", grade = "S" },
        { name = "Ironfeather Leggings", id = 252486, slot = "Legs", grade = "S" },
        { name = "Blue Dragonscale Helm", id = 252604, slot = "Head", grade = "B" },
    },
}

-- inv = inventory slot ids. now/then/final = { name, id, where, grade }.
-- t0 = the Lightforge piece and its Soulforge upgrade; worth = farm it or not.
R.slots = {
    { slot = "Neck", inv = { 2 }, priority = 1,
      now = { name = "Nacreous Shell Necklace", id = 22403, grade = "S", where = "Stratholme Live, Cannon Master Willey" },
      final = { name = "Nacreous Shell Necklace", id = 22403, grade = "S", where = "stays BiS until Gorget of Remorse (Hyjal)" },
      advice = "A free drop with 1% hit." },

    { slot = "Shoulders", inv = { 3 }, priority = 2,
      now = { name = "Lightforge Spaulders", id = 16729, grade = "B", where = "Upper Blackrock Spire, The Beast (~19%)" },
      t0 = { id = 16729, soul = { name = "Soulforge Spaulders", id = 226969, grade = "S" }, step = 3, worth = true },
      final = { name = "Soulforge Spaulders", id = 226969, grade = "S", where = "Tier 0.5 step 3" },
      advice = "Lightforge Spaulders drop from The Beast (Upper Blackrock Spire); the Soulforge pair counts toward the set bonuses." },

    { slot = "Trinkets", inv = { 13, 14 }, priority = 3,
      now = { name = "Briarwood Reed + Heart of Wyrmthalak", ids = { 12930, 22321 }, grade = "A", where = "UBRS, Jed Runewatcher; LBRS, Overlord Wyrmthalak" },
      next = { name = "Blackhand's Breadth", id = 13965, grade = "S", where = "UBRS, General Drakkisath's Demise (quest)" },
      final = { name = "Blackhand's Breadth + Weakness Analyzer", ids = { 13965, 272438 }, grade = "S", where = "Weakness Analyzer: 125 Reals at 60" },
      advice = "Keep Smolderweb's Eye (1% hit) in your bags while you are short of hit. The trinket bar swaps them." },

    { slot = "Main hand (2H)", inv = { 16 }, priority = 4,
      now = { name = "Hammer of the Grand Crusader", id = 18717, grade = "B", where = "Stratholme Live, Balnazzar (21%)" },
      next = { name = "Blade of Hanna", id = 2801, grade = "S", where = "Disputed: Scholomance (Ras Frostwhisper) or world drop; check the AH", check = true },
      final = { name = "Blade of Hanna", id = 2801, grade = "S", where = "pre-raid and phase 1 weapon" },
      advice = "Grand Crusader is the free +45 spell power stopgap; buy Blade of Hanna when you see it." },

    { slot = "Rings", inv = { 11, 12 }, priority = 5,
      now = { name = "Don Mauricio's Band of Domination", id = 22433, grade = "S", where = "Scholomance, Darkmaster Gandling" },
      next = { name = "Rune Band of Wizardry", id = 22339, grade = "A", where = "UBRS, Lord Valthalak (end of the T0.5 chain), 1% hit" },
      final = { name = "Channeler's Ring + Don Julio's Band", ids = { 272406, 19325 }, grade = "S", where = "75 Reals at 60; Stormpike Guard Exalted" },
      advice = "Maiden's Circle (Bind on Equip) is a fine buy in the meantime." },

    { slot = "Wrists", inv = { 9 }, priority = 6,
      now = { name = "Lightforge Bracers", id = 16722, grade = "C", where = "Bind on Equip: Auction House or Scholomance trash" },
      t0 = { id = 16722, soul = { name = "Soulforge Bracers", id = 226970, grade = "A" }, step = 1, worth = true },
      final = { name = "Dryad's Wrist Bindings", id = 19595, grade = "S", where = "Silverwing Sentinels Exalted", check = true },
      advice = "Cheapest T0.5 piece: buy Lightforge Bracers and do step 1 right away." },

    { slot = "Waist", inv = { 6 }, priority = 7,
      now = { name = "Lightforge Belt", id = 16723, grade = "C", where = "Bind on Equip: AH, or Stratholme / LBRS trash" },
      t0 = { id = 16723, soul = { name = "Soulforge Belt", id = 226971, grade = "A" }, step = 2, worth = true },
      final = { name = "Belt of the Archmage", id = 18405, grade = "S", where = "Tailoring 295 craft, Bind on Equip (~420g)" },
      advice = "Soulforge Belt keeps 1% hit and is nearly free; Belt of the Archmage is the gold sink." },

    { slot = "Head", inv = { 1 }, priority = 8,
      now = { name = "Stalwart Helm", id = 250599, grade = "S", where = "Blacksmithing 300 craft, Bind on Equip: Auction House" },
      t0 = { id = 16727, soul = { name = "Soulforge Greathelm", id = 226976, grade = "B" }, step = 4, worth = false },
      final = { name = "Stalwart Helm", id = 250599, grade = "S", where = "stays BiS into raid" },
      advice = "Lightforge Helm is needed to finish the Tier 0.5 chain, whatever you wear." },

    { slot = "Feet", inv = { 8 }, priority = 9,
      now = { name = "Greaves of Withering Despair", id = 22240, grade = "S",
              where = "Blackrock Depths, High Interrogator Gerstahn (SixtySim lists it; Forever reworked)", check = true },
      t0 = { id = 16725, soul = { name = "Soulforge Warboots", id = 226974, grade = "A" }, step = 3, worth = false },
      final = { name = "Justice Greaves", id = 280926, grade = "S", where = "Tier 1 token" },
      advice = nil },

    { slot = "Hands", inv = { 10 }, priority = 10,
      now = { name = "Storm Gauntlets", id = 12632, grade = "S", where = "Craft (sources split LW 270 / BS), Auction House", check = true },
      t0 = { id = 16724, soul = { name = "Soulforge Gauntlets", id = 226975, grade = "B" }, step = 2, worth = false },
      final = { name = "Huntmaster's Gauntlets", id = 278277, grade = "S", where = "Hyjal Summit" },
      advice = nil },

    { slot = "Back", inv = { 15 }, priority = 11,
      now = { name = "Cloak of Flames", id = 3475, grade = "B", where = "World drop, Bind on Equip" },
      final = { name = "Arcanoweave Cloak", id = 272411, grade = "S", where = "Pix Xizzix, 75 Reals at 60" },
      advice = "Arcanoweave is 75 Reals at Pix Xizzix, not gold." },

    { slot = "Chest", inv = { 5 }, priority = 12,
      now = { name = "Robes of Dark Summons", id = 280057, grade = "B", where = "Blackmaw Hold, Impaan the Imprisoner" },
      t0 = { id = 16726, soul = { name = "Soulforge Breastplate", id = 226973, grade = "A" }, step = 4, worth = false },
      next = { name = "Dawn Armor", id = 252483, grade = "S", where = "Your own Leatherworking 300 craft" },
      final = { name = "Justice Breastplate", id = 280928, grade = "S", where = "Tier 1" },
      advice = nil },

    { slot = "Legs", inv = { 7 }, priority = 13,
      now = { name = "Champion's Legplates", id = 250598, grade = "S", where = "Blacksmithing 300 craft, Auction House" },
      t0 = { id = 16728, soul = { name = "Soulforge Legplates", id = 226972, grade = "B" }, step = 3, worth = false },
      next = { name = "Ironfeather Leggings", id = 252486, grade = "S", where = "Your own Leatherworking 300 craft" },
      final = { name = "Miststalker Leggings", id = 278414, grade = "S", where = "Hyjal Summit" },
      advice = "Ironfeather Leggings are your own craft once Leatherworking is 300." },

    { slot = "Relic (libram)", inv = { 18 }, priority = 14,
      now = { name = "Libram of Truth", id = 22400, grade = "B", where = "Blackrock Depths, Magmus" },
      final = { name = "Libram of Law", id = 272435, grade = "S", where = "Pix Xizzix, 50 Reals at 60" },
      advice = "Any of the 1.10 librams is level; Law at 60 is +4% Judgement." },
}

-- The whole road, by level. Item steps tick themselves when you own the
-- item (worn, bags or bank); the others are ticked by clicking them.
-- gold / reals = what the step costs.
R.milestones = {
    { key = "58", label = "Level 58", title = "Free dungeon BiS and the cheap end of the Tier 0.5 chain", steps = {
        { text = "Stratholme Live: Nacreous Shell Necklace (Willey)", id = 22403 },
        { text = "Stratholme Live: Hammer of the Grand Crusader (Balnazzar), your stopgap 2H", id = 18717 },
        { text = "Buy Lightforge Bracers on the AH, hand in An Earnest Proposition", id = 226970, gold = 40 },
        { text = "UBRS: Lightforge Spaulders (The Beast) for step 3", id = 16729 },
        { text = "UBRS: Briarwood Reed (Jed Runewatcher)", id = 12930 },
        { text = "LBRS: Heart of Wyrmthalak and Smolderweb's Eye", id = 22321 },
        { text = "Scholomance: Don Mauricio's Band of Domination (Gandling)", id = 22433 },
        { text = "Start earning Reals (count from level 55): 200 for the core order at 60" },
        { text = "Save gold: Blade of Hanna is the next big buy (see Gold)" },
    } },
    { key = "59", label = "Level 59", title = "The weapon, then the belt and gloves step", steps = {
        { text = "Buy Blade of Hanna (needs 59): the biggest single upgrade", id = 2801, gold = 600 },
        { text = "Stalwart Helm from the AH (~393g) if you have not got it", id = 250599, gold = 393 },
        { text = "Lightforge Belt (AH) + Lightforge Gauntlets (Timmy): Just Compensation -> Soulforge Belt", id = 226971 },
        { text = "Leatherworking to 300: Dawn Armor and Ironfeather Leggings become free crafts", id = 252483 },
    } },
    { key = "60", label = "Level 60", title = "Reals vendor, finish the chain, reputation rings and bracers", steps = {
        { text = "Pix Xizzix (Booty Bay): Arcanoweave Cloak, 75 Reals", id = 272411, reals = 75 },
        { text = "Pix Xizzix: Channeler's Ring, 75 Reals", id = 272406, reals = 75 },
        { text = "Pix Xizzix: Libram of Law, 50 Reals", id = 272435, reals = 50 },
        { text = "Anthion's Parting Words -> Soulforge Spaulders", id = 226969 },
        { text = "UBRS: General Drakkisath's Demise -> Blackhand's Breadth", id = 13965 },
        { text = "Saving the Best for Last + Lord Valthalak -> Rune Band of Wizardry", id = 22339 },
        { text = "Pix Xizzix: Weakness Analyzer, 125 Reals (one Undermine trinket at a time)", id = 272438, reals = 125 },
        { text = "Silverwing Sentinels Exalted (Warsong Gulch): Dryad's Wrist Bindings", id = 19595 },
        { text = "Stormpike Guard Exalted (Alterac Valley): Don Julio's Band", id = 19325 },
        { text = "Optional gold sink: Belt of the Archmage (~420g)", id = 18405, gold = 420 },
    } },
    { key = "raid", label = "Raid", title = "Phase 1: Hyjal Summit, Barrow Deeps, Onyxia, Tier 1 Justice", steps = {
        { text = "Hyjal Summit: Gorget of Remorse (Nythus the Dreambound)", id = 278475 },
        { text = "Hyjal Summit: Astral Veil (Vaelorian), ~1% hit", id = 278539 },
        { text = "Barrow Deeps: Auroral Epaulets (Chillhowl), ~2% hit", id = 278607 },
        { text = "Barrow Deeps: Vambraces of Echoing Stone + Ring of Violet Diamonds (Amethrax)", id = 279494 },
        { text = "Hyjal Summit: Huntmaster's Gauntlets (Sylvestris Dusksong)", id = 278277 },
        { text = "Hyjal Summit: Miststalker Leggings + Girdle of the Drowned (Old Gloomlurker)", id = 278414 },
        { text = "Tier 1 Justice: Breastplate and Greaves", id = 280928 },
        { text = "Fully geared: every slot at its raid pick (see the Raid column below)" },
    } },
}
