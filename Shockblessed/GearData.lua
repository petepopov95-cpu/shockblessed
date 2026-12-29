local _, ns = ...
-- Shockblessed: vetted Shockadin gear dataset for WoW: Forever (1.60.1)
-- Compiled 2026-12-17 from 10 public guides and two sims (see SOURCES).
-- Character: Kaladin, Human (Alliance) Paladin, level 56, Alchemy 300 / Leatherworking 250.
--
-- Drop-in replacement for GuideData.gear (pre-raid) plus a parallel raid list.
-- Each option keeps the fields the Character tab already reads (name, id, note)
-- and adds:
--   grade  "S" consensus BiS (3+ sources or best sim result)
--          "A" BiS in at least one source, or within ~3 DPS of the sim BiS
--          "B" solid alternative, within ~8 DPS, or the "realistic set" pick
--          "C" budget / situational / filler
--          "X" not usable by Kaladin (other faction or a profession he lacks); shown greyed
--   by     source keys that list the item (see SOURCES)
--   dps    SixtySim DPS change against the slot's sim pick (nil = not simmed)
--   src    where it comes from
--   req    restriction: "Alliance", "Horde", "Engineering", "Tailoring" etc,
--          or "lvl60" for Reals vendor items
--   check  true when sources disagree on the item or its source: verify in game
-- Options are sorted best first; options[1] is the slot's BiS for Kaladin
-- (Alliance, no Engineering), which is not always the sims' pick.

local SOURCES = {
    SS = { name = "SixtySim Shockadin gear (sim, Horde set, 5,000 iterations)", date = "2026-12-16",
           url = "https://sixtysim.com/guides/paladin/shockadin/gear/" },
    MS = { name = "MythicSim Shockadin BiS (sim, marked provisional)", date = "2026-12-16",
           url = "https://mythicsim.com/wow-forever/bis/shockadin-paladin" },
    CC = { name = "ConquestCapped Shockadin BiS (Kir)", date = "2026-12-15",
           url = "https://conquestcapped.com/guides/wow-forever/wow-forever-shockadin-paladin-bis/" },
    WH = { name = "Wowhead Retribution BiS, Shockadin tabs (Surveillant)", date = "2026-12-13",
           url = "https://www.wowhead.com/forever/guide/classes/paladin/retribution/bis-gear" },
    ZK = { name = "Zockify Shockadin build", date = "2026-12-16",
           url = "https://www.zockify.com/forever/paladin/shockadin/" },
    FS = { name = "Forever Sync Shockadin pre-raid (mirrors ConquestCapped 22 Nov)", date = "2026-12-05",
           url = "https://foreversync.app/tools/bis/paladin/shockadin" },
    WP = { name = "Warperia Shockadin pre-raid", date = "2026-11-28",
           url = "https://warperia.com/guides/forever-shockadin-paladin-pre-raid-bis/" },
    WV = { name = "WowVendor Paladin BiS, Shockadin table", date = "2026-12-14",
           url = "https://wowvendor.com/media/wow-forever/paladin-bis/" },
    BB = { name = "BisBeard Paladin pre-raid (spell-oriented Ret)", date = "2026-12-14",
           url = "https://forever.bisbeard.com/guides/paladin-pre-raid-bis" },
    BL = { name = "wowforeverbislist Holy Shock Ret", date = "undated",
           url = "https://wowforeverbislist.com/preraid/paladin/" },
}

-- Caps the sources agree on (level 63 raid bosses):
--   melee hit 8% (Holy Shock's melee-table parts, Judgement, Seal procs)
--   spell hit 17%, Divine Precision 2/2 counts +8% spell hit for Holy (CC), so
--   gear needs ~9% to cover both. Wowhead's generic note says precision talents
--   give "up to 3%"; ConquestCapped's 8% figure matches the author's in-game tooltip.
--   Expertise soft cap 6.5% (WH).
-- Stat priority (SS, WH, CC): spell damage > hit to cap > fast 2H > crit > Int > Str.
local CAPS = { meleeHit = 8, spellHit = 17, divinePrecisionSpellHit = 8, expertiseSoft = 6.5 }

local gear = {
    { slot = "Head",
      options = {
        { name = "Stalwart Helm", id = 250599, grade = "S", by = {"SS","MS","CC","WH","WP","FS","ZK","WV","BB"},
          src = "Blacksmithing 300 craft, BoE", note = "+38 SP, 2% hit. Every Shockadin list's head" },
        { name = "Lionheart Helm", id = 12640, grade = "A", dps = -4.62, by = {"SS","WH","ZK","BL"},
          src = "Blacksmithing 300 craft", note = "Strength-leaning; WH prefers Stalwart for Shockadin" },
        { name = "Blue Dragonscale Helm", id = 252604, grade = "B", dps = -16.5, by = {"SS","ZK"},
          src = "Leatherworking 300 craft", note = "1% hit, +25 SP; craftable once LW is 300" },
        { name = "Spellweaver's Turban", id = 22267, grade = "B", dps = -16.5, by = {"SS"},
          src = "Upper Blackrock Spire, Lord Valthalak" },
        { name = "Soulforge Greathelm", id = 226976, grade = "B", dps = -20.2, by = {"SS","FS","CC"},
          src = "Tier 0.5 quest, Saving the Best for Last", note = "Counts toward the Soulforge 4/6 piece bonus" },
        { name = "Scarlet Executioner's Guise", id = 284086, grade = "C", dps = -20.7, by = {"SS"}, src = "unconfirmed" },
      },
      enchant = "Arcanum of Focus (+8 SP); Arcanum of Rapidity (1% haste) is level in sims (SS)",
      cheap = "Skip until the final helm" },

    { slot = "Neck",
      options = {
        { name = "Nacreous Shell Necklace", id = 22403, grade = "S", by = {"SS","MS","CC","WH","WP","FS","BB","ZK"},
          src = "Stratholme, Cannon Master Willey", note = "1% hit" },
        { name = "Beads of Ogre Might", id = 22150, grade = "A", dps = -3.42, by = {"SS","ZK"},
          src = "Dire Maul, Falrin's Vendetta chain" },
        { name = "Pendant of Celerity", id = 22340, grade = "A", dps = -3.96, by = {"SS","ZK"},
          src = "Upper Blackrock Spire, Lord Valthalak" },
        { name = "Star of Mystaria", id = 12103, grade = "B", dps = -4.10, by = {"SS"}, src = "Quest (Scholomance area)", check = true },
        { name = "Sentimental Locket", id = 276740, grade = "B", dps = -4.51, by = {"SS"}, src = "Forever quest", check = true },
        { name = "Mark of Fordring", id = 15411, grade = "B", by = {"WH"}, src = "In Dreams quest chain" },
        { name = "Amulet of the Darkmoon", id = 19491, grade = "B", by = {"WH"}, src = "Darkmoon Faire" },
        { name = "Lady Maye's Pendant", id = 14558, grade = "C", dps = -6.64, by = {"SS"}, src = "Stratholme" },
      },
      enchant = "Enchant Necklace - Spell Power (+6 SP)",
      cheap = "Same enchant" },

    { slot = "Shoulders",
      options = {
        { name = "Soulforge Spaulders", id = 226969, grade = "S", dps = 0, by = {"SS","CC","WH","WP","FS"},
          src = "Tier 0.5 quest, Anthion's Parting Words", note = "Counts toward the Soulforge set bonuses" },
        { name = "Mantle of the Timbermaw", id = 19050, grade = "S", by = {"SS","BB","ZK"},
          src = "Tailoring 290 craft", req = "Tailoring pattern; check whether BoE", check = true },
        { name = "Shroud of the Nathrezim", id = 18720, grade = "B", dps = -4.49, by = {"SS"}, src = "Dire Maul" },
        { name = "Darkspear Pauldrons", id = 272105, grade = "X", dps = -3.52, by = {"SS","ZK"}, src = "Darkspear Raiders Exalted", req = "Horde" },
      },
      enchant = "None in phase 1 pre-raid",
      cheap = "None" },

    { slot = "Back",
      options = {
        { name = "Arcanoweave Cloak", id = 272411, grade = "S", by = {"SS","MS","CC","WH","WP","FS","BB","ZK"},
          src = "Pix Xizzix, 75 Reals", req = "lvl60", note = "1% hit, +16 SP" },
        { name = "Howler's Furs", id = 272414, grade = "A", dps = -6.21, by = {"SS","WH","FS","ZK"},
          src = "Pix Xizzix, 75 Reals", req = "lvl60" },
        { name = "Cloak of Flames", id = 3475, grade = "B", dps = -10.2, by = {"SS","ZK"}, src = "World drop" },
        { name = "Hide of the Wild", id = 18510, grade = "B", dps = -10.5, by = {"SS"}, src = "Leatherworking craft" },
        { name = "Heliotrope Cloak", id = 18496, grade = "C", dps = -11.4, by = {"SS"}, src = "Dire Maul" },
        { name = "Regal Direhorn Drape", id = 280045, grade = "C", dps = -11.5, by = {"SS"}, src = "Shaper's Terrace" },
        { name = "Summit Drape", id = nil, grade = "C", by = {}, src = "Mount Hyjal quest", note = "Levelling filler only (+8 Str +10 Int)" },
      },
      enchant = "Enchant Cloak - Agility (+5 Agi)",
      cheap = "Lesser Agility" },

    { slot = "Chest",
      options = {
        { name = "Dawn Armor", id = 252483, grade = "S", by = {"SS","MS","ZK"},
          src = "Leatherworking 300 craft", note = "SixtySim's pre-raid pick; your own craft once Leatherworking is 300" },
        { name = "Soulforge Breastplate", id = 226973, grade = "A", dps = -3.36, by = {"SS","CC","WH","WP","FS","WV","BB","BL"},
          src = "Tier 0.5 quest, Saving the Best for Last", note = "Pick this instead while chasing the 6-piece +23 SP bonus" },
        { name = "Robes of Dark Summons", id = 280057, grade = "B", dps = -4.92, by = {"SS","ZK"}, src = "Blackmaw Hold, Impaan the Imprisoner" },
        { name = "Timbermaw Tunic", id = 252484, grade = "B", dps = -5.80, by = {"SS","WH"}, src = "Leatherworking craft", check = true },
        { name = "Savage Gladiator Chain", id = 11726, grade = "C", dps = -8.41, by = {"SS"}, src = "Blackrock Depths" },
      },
      enchant = "Enchant Chest - Greater Stats (+4 all)",
      cheap = "Mystic Rugged Armor Kit or Stats (+3)" },

    { slot = "Wrists",
      options = {
        { name = "Dryad's Wrist Bindings", id = 19595, grade = "S", by = {"SS","ZK","BB"},
          src = "Silverwing Sentinels Exalted (Alliance) / also listed on the Reals vendor by BB", check = true },
        { name = "Soulforge Bracers", id = 226970, grade = "A", dps = -3.57, by = {"SS","CC","WH","WP","FS","WV"},
          src = "Tier 0.5 quest, An Earnest Proposition" },
        { name = "Forest Stalker's Bracers", id = 19587, grade = "B", dps = -3.94, by = {"SS","ZK"}, src = "Silverwing Sentinels Exalted" },
        { name = "Blackmaw Bindings", id = 287030, grade = "B", dps = -4.13, by = {"SS"}, src = "Blackmaw Hold, Legashi Subjugator (BoE)" },
        { name = "Vambraces of the Sadist", id = 13400, grade = "B", dps = -4.58, by = {"SS"}, src = "Stratholme" },
        { name = "Battleborn Armbraces", id = 12936, grade = "B", by = {"MS"}, src = "Upper Blackrock Spire, Rend", note = "1% hit, 1% crit; MythicSim's pre-raid pick" },
        { name = "Sublime Wristguards", id = 18497, grade = "C", dps = -4.78, by = {"SS"}, src = "Dire Maul" },
      },
      enchant = "Enchant Bracer - Greater Spellpower (+16 SP)",
      cheap = "Superior Intellect" },

    { slot = "Hands",
      options = {
        { name = "Storm Gauntlets", id = 12632, grade = "S", by = {"SS","CC","FS","BB","ZK"},
          src = "Craft; sources split between Leatherworking 270 (ZK, FS) and Blacksmithing (BB)", check = true,
          note = "1% hit, +18 SP" },
        { name = "Heartflame Gauntlets", id = 280028, grade = "A", dps = -4.40, by = {"SS","ZK"}, src = "Shaper's Terrace, Cinder or Vitrix" },
        { name = "Soulforge Gauntlets", id = 226975, grade = "B", dps = -6.12, by = {"SS","CC","WH","WP","FS","WV"}, src = "Tier 0.5 quest, Just Compensation" },
        { name = "Stormshroud Gloves", id = 21278, grade = "B", dps = -6.44, by = {"SS"}, src = "Leatherworking craft" },
        { name = "Gloves of Holy Might", id = 867, grade = "B", dps = -6.44, by = {"SS"}, src = "World drop (BoE)" },
        { name = "Gordok's Gauntlets", id = 18367, grade = "C", dps = -7.97, by = {"SS"}, src = "Dire Maul North tribute" },
      },
      enchant = "Enchant Gloves - Holy Power (+20 Holy)",
      cheap = "Mystic Rugged Armor Kit" },

    { slot = "Waist",
      options = {
        { name = "Belt of the Archmage", id = 18405, grade = "S", by = {"SS","CC","FS","BB"},
          src = "Tailoring 295 craft, BoE" },
        { name = "Soulforge Belt", id = 226971, grade = "A", by = {"MS","WH","WP","FS","WV","BL"},
          src = "Tier 0.5 quest, Just Compensation", note = "1% hit; MythicSim keeps it even in its raid set" },
        { name = "Vindicator's Belt", id = 272404, grade = "B", dps = -5.13, by = {"SS","ZK","WV"},
          src = "Pix Xizzix, 100 Reals", req = "lvl60" },
        { name = "Ketharas' Linked Belt", id = 275741, grade = "B", dps = -7.64, by = {"SS"}, src = "Mount Hyjal, Work Well Done" },
        { name = "Barrage Girdle", id = 18721, grade = "C", dps = -7.25, by = {"SS"}, src = "Dire Maul" },
        { name = "Ban'thok Sash", id = 11662, grade = "C", by = {}, src = "Blackrock Depths, Ok'thor", note = "1% hit filler only, no source ranks it" },
      },
      enchant = "None", cheap = "None" },

    { slot = "Legs",
      options = {
        { name = "Champion's Legplates", id = 250598, grade = "S", by = {"SS","FS","ZK"}, src = "Blacksmithing 300 craft" },
        { name = "Pristine Scorpid Leggings", id = 252606, grade = "S", dps = 0, by = {"SS","WH","WP","WV","BL"}, src = "Leatherworking 300 craft" },
        { name = "Ironfeather Leggings", id = 252486, grade = "S", dps = 0, by = {"SS","MS","WH","WV","BB","ZK"}, src = "Leatherworking 300 craft" },
        { name = "Sentinel's Lamellar Legguards", id = 22753, grade = "A", by = {"FS","CC","ZK"},
          src = "Silverwing Sentinels Exalted", req = "Alliance", note = "Adds 1% melee hit" },
        { name = "Soulforge Legplates", id = 226972, grade = "B", by = {"FS","CC"}, src = "Tier 0.5 quest, Anthion's Parting Words" },
        { name = "Skyshroud Leggings", id = 13170, grade = "C", by = {}, src = "Lower Blackrock Spire, Omokk", note = "Levelling filler" },
      },
      enchant = "Arcanum of Rapidity (SS pick) or Arcanum of Focus",
      cheap = "Mystic Rugged Armor Kit" },

    { slot = "Feet",
      options = {
        { name = "Greaves of Withering Despair", id = 22240, grade = "S", by = {"SS"}, src = "Stratholme" },
        { name = "Bloodmail Boots", id = 14616, grade = "S", dps = 0, by = {"SS"}, src = "Scholomance (Bloodmail set)" },
        { name = "Windreaver Greaves", id = 13967, grade = "S", dps = 0, by = {"SS"}, src = "World drop (BoE)" },
        { name = "Kayser's Boots of Precision", id = 22231, grade = "S", dps = 0, by = {"SS"}, src = "Upper Blackrock Spire quest" },
        { name = "Soulforge Warboots", id = 226974, grade = "A", dps = -4.78, by = {"SS","CC","WH","WP","FS","WV"},
          src = "Tier 0.5 quest, Anthion's Parting Words", note = "Best choice while building the 6-piece bonus" },
        { name = "Omnicast Boots", id = 11822, grade = "B", dps = -5.28, by = {"SS"}, src = "Blackrock Depths" },
        { name = "Dragonrider Boots", id = nil, grade = "B", by = {"BB"}, src = "Upper Blackrock Spire, Rend" },
      },
      enchant = "Mystic Rugged Armor Kit (+6 SP, +40 armor)",
      cheap = "Agility (+5)" },

    -- rings: both fingers draw from one list; the tab should not split them
    { slot = "Rings",
      options = {
        { name = "Don Julio's Band", id = 19325, grade = "S", by = {"SS","MS","WH","WP","BB"}, src = "Stormpike Guard Exalted (Alterac Valley)", note = "1% hit" },
        { name = "Channeler's Ring", id = 272406, grade = "S", dps = 0, by = {"SS","CC","WH","WP","FS","BB"}, src = "Pix Xizzix, 75 Reals", req = "lvl60", note = "1% hit" },
        { name = "Don Mauricio's Band of Domination", id = 22433, grade = "S", by = {"SS","FS"}, src = "Scholomance, Darkmaster Gandling" },
        { name = "Maiden's Circle", id = 13001, grade = "A", dps = -2.04, by = {"SS","FS"}, src = "World drop (BoE)" },
        { name = "Songstone of Ironforge", id = 12543, grade = "A", by = {"MS"}, src = "Blackrock Depths, The Fate of the Kingdom", req = "Alliance",
          note = "Alliance twin of Eye of Orgrimmar (-2.07)" },
        { name = "Rune Band of Wizardry", id = 22339, grade = "A", dps = -2.08, by = {"SS","CC","FS"}, src = "Upper Blackrock Spire, Lord Valthalak", note = "1% hit" },
        { name = "Jereman's Bauble", id = 275738, grade = "A", dps = -2.48, by = {"SS"}, src = "Mount Hyjal, Return to Jereman" },
        { name = "Band of the Damned", id = 276073, grade = "A", dps = -2.49, by = {"SS"}, src = "Scholomance, Vectus" },
        { name = "Cutthroat's Signet", id = 272408, grade = "B", dps = -4.13, by = {"SS"}, src = "Pix Xizzix", req = "lvl60" },
        { name = "Ring of Demonic Guile", id = 18314, grade = "B", by = {"FS","CC"}, src = "Dire Maul East, Alzzin", note = "1% hit; ConquestCapped's realistic set" },
        { name = "Tarnished Elven Ring", id = 18500, grade = "B", dps = -5.73, by = {"SS"}, src = "Dire Maul North tribute" },
        { name = "Blackstone Ring", id = 17713, grade = "C", dps = -6.11, by = {"SS"}, src = "Blackrock Depths quest" },
      },
      enchant = "None", cheap = "None" },

    { slot = "Trinkets",
      options = {
        { name = "Blackhand's Breadth", id = 13965, grade = "S", by = {"SS","WH","WP","ZK","BB"}, src = "Upper Blackrock Spire, General Drakkisath's Demise (quest)",
          oneOf = "One reward of General Drakkisath's Demise: you pick this or Eye of the Beast, not both" },
        { name = "Weakness Analyzer", id = 272438, grade = "S", dps = 0, by = {"SS","WH","FS","WV","ZK"}, src = "Pix Xizzix, 125 Reals", req = "lvl60",
          note = "Only one Undermine trinket may be equipped" },
        { name = "Heart of Wyrmthalak", id = 22321, grade = "A", by = {"WH","WP","CC","FS"}, src = "Lower Blackrock Spire, Overlord Wyrmthalak" },
        { name = "Briarwood Reed", id = 12930, grade = "A", dps = -2.67, by = {"SS","MS","FS","CC"}, src = "Upper Blackrock Spire, Jed Runewatcher" },
        { name = "Smolderweb's Eye", id = 13213, grade = "A", by = {"CC","FS"}, src = "Lower Blackrock Spire, Mother Smolderweb",
          note = "1% hit; ConquestCapped's pre-raid hit trinket" },
        { name = "Sanctified Orb", id = 20512, grade = "B", dps = -2.87, by = {"SS","MS"}, src = "Sunken Temple paladin quest" },
        -- not a drop from The Beast: a choice from the same quest as Blackhand's Breadth
        -- (Forever Guide DungeonData quest 5102: 13966, 13968 or 13965), so only one can be had
        { name = "Eye of the Beast", id = 13968, grade = "B", by = {"CC"}, src = "Upper Blackrock Spire, General Drakkisath's Demise (quest)",
          note = "Raid-boss pull swap: +7% spell hit for 20 s",
          oneOf = "One reward of General Drakkisath's Demise: you pick this or Blackhand's Breadth, not both" },
        { name = "Darkmoon Card: Maelstrom", id = 19289, grade = "B", by = {"CC"}, src = "Darkmoon Faire deck" },
        { name = "Jewel of the Guard Captain", id = 270225, grade = "C", dps = -2.82, by = {"SS"}, src = "Forever quest" },
        { name = "Draconic Infused Emblem", id = 22268, grade = "B", by = {}, src = "Upper Blackrock Spire, General Drakkisath (about 24%)",
          note = "Proc on harmful spells: +35 spell power for 10 s, doubled against Dragonkin" },
        { name = "Rune of the Dawn", id = 19812, grade = "B", by = {}, src = "Stratholme quest, The Active Agent (Betina Bigglezink)",
          note = "+46 spell damage against Undead only: the pick for Stratholme and Scholomance" },
        { name = "Burst of Knowledge", id = 11832, grade = "C", by = {}, src = "Blackrock Depths, Ambassador Flamelash (about 24%)",
          note = "8 mana per 5 s; Use: spells cost 150 less mana for 10 s (6 min). For long dungeon runs" },
        { name = "Second Wind", id = 11819, grade = "C", by = {}, src = "Blackrock Depths, Golem Lord Argelmach (about 22%)",
          note = "+5 spell damage; Use: 630 mana over 10 s (15 min), doubled in mountain zones" },
        { name = "Royal Seal of Eldre'Thalas", id = 18472, grade = "C", by = {}, src = "Dire Maul, The Light and How To Swing It (book quest)",
          note = "+7 spell damage, +22 healing; 9 mana per 5 s in Haunted areas" },
        { name = "Cleansed Vilebranch Icon", id = 270276, grade = "C", by = {}, src = "Quest, Saving Sharpbeak (Hinterlands)",
          note = "0.5% crit, +8 spell power, tripled in forest and grassland zones" },
        { name = "Chained Essence of Eranikus", id = 10455, grade = "C", by = {"ZK"}, src = "Sunken Temple quest", note = "Use: poison cloud, 140 Nature every 2 s. Only on Zockify's Horde list" },
        { name = "Gnomish Battle Chicken", id = 10725, grade = "X", by = {"SS","MS","ZK"}, src = "Engineering craft", req = "Engineering",
          note = "Sim BiS trinket but needs Engineering to use" },
        { name = "Arcanite Dragonling", id = 16022, grade = "X", by = {"SS","ZK"}, src = "Engineering 300 craft", req = "Engineering" },
      },
      enchant = "None", cheap = "None" },

    { slot = "Main hand (2H)",
      options = {
        { name = "Blade of Hanna", id = 2801, grade = "S", by = {"SS","MS","WH","WV","ZK"},
          src = "SS: Scholomance, Ras Frostwhisper; MS flags that drop unconfirmed; ZK and WH call it a world drop", check = true,
          note = "Fast 2.0 s 2H, the consensus pre-raid and phase 1 weapon" },
        { name = "Destiny", id = 647, grade = "A", by = {"WH","WV"}, src = "World drop (BoE)", note = "WH: roughly tied with Blade of Hanna" },
        { name = "Barovian Family Sword", id = 14541, grade = "A", dps = -12.9, by = {"SS","ZK"}, src = "Scholomance, Jandice Barov" },
        { name = "Treant's Bane", id = 18538, grade = "B", dps = -17.1, by = {"SS","BL"}, src = "Dire Maul North tribute (SS says world drop)", check = true },
        { name = "Hammer of Divine Might", id = 22333, grade = "B", dps = -22.3, by = {"SS","FS","CC"}, src = "Scholomance, Kormok (Tier 0.5 summon)" },
        { name = "Hammer of the Grand Crusader", id = 18717, grade = "B", by = {}, src = "Stratholme, Balnazzar (21%)",
          note = "Forever buff: +45 SP, +26 Int, 2.70 speed; not simmed. Free alternative to Hammer of Divine Might" },
        { name = "Seeping Willow", id = 12969, grade = "C", by = {}, src = "Upper Blackrock Spire, The Beast",
          note = "3.60 speed, AoE Nature proc around you; an AoE-trash weapon, not single target" },
        { name = "Manual Crowd Pummeler", id = 9449, grade = "B", dps = -23.0, by = {"SS","BB"}, src = "Gnomeregan", note = "SS opens with it, then swaps" },
        { name = "Stormcarver", id = 250617, grade = "B", by = {"CC"}, src = "BoE, Auction House" },
        { name = "Nightfall", id = 19169, grade = "C", by = {"CC"}, src = "BoE, Auction House", note = "Raid utility: proc raises spell damage taken" },
        { name = "Sul'thraze the Lasher", id = 9372, grade = "C", dps = -31.4, by = {"SS"}, src = "Zul'Farrak combine" },
      },
      enchant = "Enchant 2H Weapon - Spellblasting (+65 SP)",
      cheap = "Lesser Strength or Superior Impact" },

    { slot = "Main hand (1H + shield)",
      options = {
        { name = "Hand of Edward the Odd", id = 2243, grade = "B", by = {"CC"}, src = "World drop (BoE)", note = "+90 SP; sims prefer a 2H" },
        { name = "Blade of Necromancy", id = 22332, grade = "B", by = {"CC"}, src = "Scholomance, Kormok" },
        { name = "Mastersmith's Hammer", id = 18048, grade = "B", by = {"CC"}, src = "Upper Blackrock Spire, Goraluk Anvilcrack", note = "+68 SP, 1% hit" },
      },
      enchant = "Enchant Weapon - Revelation", cheap = "Revelation" },

    { slot = "Off hand (shield)",
      options = {
        { name = "Draconian Aegis of the Legion", id = 22336, grade = "B", by = {"CC"}, src = "Upper Blackrock Spire, Lord Valthalak" },
        { name = "Observer's Shield", id = 18485, grade = "B", by = {"CC"}, src = "Dire Maul, Cho'Rush the Observer", note = "1% hit" },
      },
      enchant = "None", cheap = "None" },

    { slot = "Relic (libram)",
      options = {
        { name = "Libram of Law", id = 272435, grade = "S", by = {"SS","MS","CC","FS","ZK"}, src = "Pix Xizzix, 50 Reals", req = "lvl60", note = "+4% Judgement" },
        { name = "Libram of Infusion", id = 279248, grade = "A", dps = -2.16, by = {"SS","WH","WV","ZK","CC"}, src = "Enchanting 300 craft (BoE per CC: Auction House)" },
        { name = "Libram of Fervor", id = 23203, grade = "A", by = {"WH","WP","WV"}, src = "World drop", note = "WH ranks it BiS; SS has it -4.79 behind Law" },
        { name = "Libram of Hope", id = 22401, grade = "B", dps = -4.79, by = {"SS","CC"}, src = "Dire Maul East, Isalien" },
        { name = "Libram of Truth", id = 22400, grade = "B", dps = -4.79, by = {"SS"}, src = "Blackrock Depths, Magmus" },
        { name = "Libram of Divinity", id = 23201, grade = "B", dps = -4.79, by = {"SS"}, src = "Scholomance" },
      },
      enchant = "None", cheap = "None" },
}

-- Phase 1 raid (Hyjal Summit, Barrow Deeps, Onyxia, Tier 1 "Justice"). The sims
-- note several Tier 1 drops are not yet confirmed in Forever's loot tables, and
-- Wowhead warns an item rework may change these.
local raid = {
    { slot = "Head",      options = {
        { name = "Stalwart Helm", id = 250599, grade = "S", by = {"SS","MS","CC","ZK"} },
        { name = "Crown of the Hollow Queen", id = nil, grade = "B", by = {"ZK"}, src = "Barrow Deeps, Chillhowl" },
        { name = "Justice Crown", id = nil, grade = "B", by = {"WV"}, src = "Tier 1" } } },
    { slot = "Neck",      options = {
        { name = "King's Covenant", id = 278495, grade = "S", by = {"SS"}, src = "Raid drop, Valdrus Blackthorne", check = true, note = "1.1% hit" },
        { name = "Gorget of Remorse", id = 278475, grade = "S", by = {"SS","MS","ZK"}, src = "Hyjal Summit, Nythus the Dreambound" },
        { name = "Shockseed Amulet", id = 278546, grade = "A", dps = -2.83, by = {"SS","ZK"}, src = "Hyjal Summit" },
        { name = "Nacreous Shell Necklace", id = 22403, grade = "A", by = {"CC","ZK"}, note = "Keeps 1% hit" } } },
    { slot = "Shoulders", options = {
        { name = "Deepburn Mantle", id = 278946, grade = "S", by = {"SS"}, src = "Barrow Deeps, Umbrinoth", note = "1.5% hit" },
        { name = "Auroral Epaulets", id = 278607, grade = "S", by = {"SS","CC","ZK"}, src = "Barrow Deeps, Chillhowl", note = "~2% hit" },
        { name = "Justice Spaulders", id = 280929, grade = "A", by = {"MS","ZK"}, src = "Tier 1" },
        { name = "Pauldrons of the Hollow God", id = 278431, grade = "B", dps = -7.15, by = {"SS","ZK"}, src = "Hyjal Summit" } } },
    { slot = "Back",      options = {
        { name = "Astral Veil", id = 278539, grade = "S", by = {"SS","MS","CC","ZK"}, src = "Hyjal Summit, Vaelorian", note = "~1% hit" },
        { name = "Eskhandar's Pelt", id = 18204, grade = "A", dps = -3.15, by = {"SS","ZK"}, src = "Barrow Deeps" },
        { name = "Omenfur Pelt", id = nil, grade = "B", by = {"ZK"}, src = "Barrow Deeps" } } },
    { slot = "Chest",     options = {
        { name = "Convergence Plate", id = 278500, grade = "S", by = {"SS"}, src = "Hyjal Summit, Anara Chillwind", note = "1.2% expertise" },
        { name = "Justice Breastplate", id = 280928, grade = "S", by = {"SS","MS","ZK","WV"}, src = "Tier 1" },
        { name = "Starshaper Vestments", id = 278307, grade = "A", dps = -11.6, by = {"SS","CC","ZK"}, src = "Hyjal Summit" },
        { name = "Breastplate of the Drowned Moon", id = nil, grade = "B", by = {"ZK"}, src = "Barrow Deeps" } } },
    { slot = "Wrists",    options = {
        { name = "Vambraces of Echoing Stone", id = 279494, grade = "S", by = {"SS","MS","CC","ZK"}, src = "Barrow Deeps, Amethrax" },
        { name = "Dryad's Wrist Bindings", id = 19595, grade = "A", dps = -7.66, by = {"SS","ZK"} },
        { name = "Sky-Shorn Bracers", id = nil, grade = "B", by = {"ZK"}, src = "Hyjal Summit" } } },
    { slot = "Hands",     options = {
        { name = "Gloves of Distant Self", id = 278971, grade = "S", by = {"SS"}, src = "Barrow Deeps, Del'lynar's Effects" },
        { name = "Huntmaster's Gauntlets", id = 278277, grade = "S", by = {"SS","ZK"}, src = "Hyjal Summit, Sylvestris Dusksong" },
        { name = "Justice Gauntlets", id = 280925, grade = "A", by = {"MS","CC","WV"}, src = "Tier 1",
          note = "CC links a crafted BoE version, id 273909", check = true },
        { name = "Gloves of Unbound Thought", id = 279485, grade = "A", dps = -3.55, by = {"SS","ZK"}, src = "Hyjal Summit" },
        { name = "Grips of Fading Life", id = nil, grade = "B", by = {"ZK"}, req = "Alliance list" } } },
    { slot = "Waist",     options = {
        { name = "Moonsplitter Cord", id = 278308, grade = "S", by = {"SS"}, src = "Hyjal Summit, Anara Chillwind", note = "1% hit" },
        { name = "Girdle of the Drowned", id = 278424, grade = "S", by = {"SS","ZK"}, src = "Hyjal Summit, Old Gloomlurker" },
        { name = "Wildkeeper's Cord", id = 278204, grade = "S", dps = 0, by = {"SS","ZK"}, src = "Hyjal Summit" },
        { name = "Belt of the Archmage", id = 18405, grade = "A", by = {"CC"} },
        { name = "Soulforge Belt", id = 226971, grade = "A", by = {"MS"} },
        { name = "Warbelt of the Wildlord", id = nil, grade = "B", by = {"ZK"}, src = "Barrow Deeps", req = "Alliance list" },
        { name = "Rootbound Girdle", id = nil, grade = "B", by = {"WV"} } } },
    { slot = "Legs",      options = {
        { name = "Miststalker Leggings", id = 278414, grade = "S", by = {"SS","CC","ZK"}, src = "Hyjal Summit, Old Gloomlurker" },
        { name = "Justice Leggings", id = 280927, grade = "A", by = {"MS"}, src = "Tier 1" },
        { name = "Champion's Legplates", id = 250598, grade = "A", dps = -3.37, by = {"SS","ZK"} },
        { name = "Undertow Legplates", id = 278932, grade = "B", by = {"WV"} } } },
    { slot = "Feet",      options = {
        { name = "Direclaw Greaves", id = 278459, grade = "S", by = {"SS"}, src = "Hyjal Summit, Lady Starsong" },
        { name = "Justice Greaves", id = 280926, grade = "S", by = {"SS","MS","CC","ZK","WV"}, src = "Tier 1 token" },
        { name = "Phasewalkers", id = 278301, grade = "B", dps = -19.6, by = {"SS","ZK"}, src = "Hyjal Summit" } } },
    { slot = "Rings",     options = {
        { name = "Band of Fallen Ambition", id = 280212, grade = "S", by = {"SS"}, src = "Raid drop, Valdrus Blackthorne", check = true, note = "1.6% hit" },
        { name = "Ring of Violet Diamonds", id = 278921, grade = "S", by = {"SS","MS","CC","ZK"}, src = "Barrow Deeps, Amethrax", note = "1% expertise" },
        { name = "Don Julio's Band", id = 19325, grade = "S", by = {"SS","ZK"} },
        { name = "Band of the Bound Wyrm", id = 278395, grade = "A", by = {"MS"}, src = "Hyjal Summit, Nythus" },
        { name = "Ring of Last Light", id = 278311, grade = "A", dps = 0, by = {"SS","ZK"}, src = "Hyjal Summit" },
        { name = "Gloomrunner's Ring", id = 278426, grade = "A", dps = 0, by = {"SS","ZK"}, src = "Hyjal Summit" },
        { name = "Channeler's Ring", id = 272406, grade = "A", dps = 0, by = {"SS"} },
        { name = "Rune Band of Wizardry", id = 22339, grade = "A", dps = -2.52, by = {"SS","CC"} },
        { name = "Warden's Signet of Brilliance", id = 275982, grade = "B", dps = -5.91, by = {"SS","ZK"}, src = "The Watchers Exalted" } } },
    { slot = "Trinkets",  options = {
        { name = "Shard of the Scale", id = 17064, grade = "S", by = {"SS","ZK"}, src = "Onyxia", note = "Dragonkin-only spell damage" },
        { name = "Bark of the Scale", id = 278476, grade = "S", by = {"SS"}, src = "Hyjal Summit, Nythus the Dreambound", note = "Dragonkin only: +33 spell damage, and +53 more with Shard of the Scale" },
        { name = "Prism of Duality", id = 278304, grade = "S", by = {"CC"}, src = "raid drop", note = "~1.2% hit" },
        { name = "Weakness Analyzer", id = 272438, grade = "A", by = {"SS","ZK","WV"}, note = "<1% behind Shard in SS" },
        { name = "Blackhand's Breadth", id = 13965, grade = "A", by = {"ZK"} },
        { name = "Briarwood Reed", id = 12930, grade = "B", by = {"MS"} },
        { name = "Sanctified Orb", id = 20512, grade = "B", by = {"MS"} } } },
    { slot = "Main hand (2H)", options = {
        { name = "Blade of Hanna", id = 2801, grade = "S", by = {"SS","MS","ZK"}, check = true },
        { name = "Worldspine Maul", id = 278427, grade = "A", by = {"CC"}, src = "Hyjal Summit, The Wild King", note = "3.50 speed; CC's raid pick" },
        { name = "Abysswalker Greathammer", id = 280206, grade = "A", by = {"CC","WV"}, src = "Hyjal Summit, Gharalis the Abyssal", note = "Holy proc tripled vs Undead and Demons" },
        { name = "Halberd of Regret", id = nil, grade = "B", by = {"ZK"}, src = "Hyjal Summit" },
        { name = "Hexcalibur", id = 278661, grade = "C", dps = -33.0, by = {"SS","CC"}, src = "Barrow Deeps, Well of Sorrow", note = "SixtySim, 18 Dec, with Seal of Righteousness: 33 DPS behind Blade of Hanna. +28 Str, +16 Int and a +50 spell damage proc" } } },
    { slot = "Relic (libram)", options = {
        { name = "Libram of Law", id = 272435, grade = "S", by = {"SS","MS","CC","ZK"} },
        { name = "Libram of Infusion", id = 279248, grade = "A", dps = -2.16, by = {"SS","ZK","WV"} },
        { name = "Libram of the Wild Sky", id = 278278, grade = "C", by = {"CC"}, src = "Hyjal Summit, Sylvestris Dusksong", note = "Beast fights only" } } },
}

-- Soulforge (Tier 0.5). Set bonuses read on 2026-12-22 from the item tooltips
-- (https://nether.wowhead.com/forever/tooltip/item/226973, same text on 226976
-- and 226997): 2 = +8 all resistances; 3 = 8 mana per 5 s; 4 = a chance on melee
-- swings and spell casts for up to 65 spell power for 10 s; 5 = 7% to silence a
-- caster who hits you (once a minute); 6 = up to 23 spell power. WH and CC treat
-- the 6-piece as worth more than the sum of the sims' per-slot picks.
-- The head has two pieces in the set (Greathelm 226976, Helm 226997).
local soulforge = { 226976, 226997, 226969, 226973, 226970, 226975, 226971, 226972, 226974 }
local sets = {
    { key = "soulforge", name = "Soulforge", slots = 8, ids = soulforge,
      -- sp / mp5 are always on; procSp is a proc whose uptime nobody has measured
      -- (GearPresets.SET_PROC_UPTIME is the assumption used to value it)
      bonuses = {
        { n = 2, text = "+8 all resistances" },
        { n = 3, text = "8 mana per 5 s", mp5 = 8 },
        { n = 4, text = "proc: up to 65 spell power for 10 s", procSp = 65 },
        { n = 5, text = "7% to silence a caster who hits you" },
        { n = 6, text = "+23 spell power", sp = 23 },
      } },
    -- Tier 1. Bonuses read on 2026-12-29 from wowhead.com/forever/item-set=2106.
    -- The +36 attack power against Undead (4 pieces) is not counted.
    { key = "justice", name = "Justice", slots = 6, ids = { 280930, 280929, 280928, 280925, 280927, 280926 },
      bonuses = {
        { n = 2, text = "1% attack and casting speed", haste = 1 },
        { n = 3, text = "Hammer of Justice cooldown 5 s shorter" },
        { n = 4, text = "+24 attack power, +36 more against Undead", ap = 24 },
        { n = 5, text = "Judgement cooldown 0.5 s shorter" },
      } },
}

-- Enchants this build wants, per slot of the gear sheet. Which slots Forever can
-- enchant: its Enchanting book has chest, bracer, glove, boots, cloak, two-hand,
-- weapon, shield, off-hand and amulet sections and nothing for rings, belts,
-- shoulders or helms (Forever Guide 1.40.1 ProfessionData, client build 1.60.1,
-- read 2026-12-22; the amulet enchants also on blizzardwatch.com, 2026-09-21).
-- Head and legs take an Arcanum (a Dire Maul libram hand-in), chest, hands,
-- legs and feet take an armor kit. mats = { item id, count, ... } from the
-- same recipe list, priced live when an auction price is known; kit = an item
-- that can be bought or crafted as it is; self = Kaladin's Leatherworking makes it.
-- gain = spell-power-equivalents for sorting (holy counts in full: Holy Shock,
-- Judgement and Consecration are Holy; stats via the preset weights when used).
local enchants = {
    { slot = "MainHand", name = "Enchant 2H Weapon - Spellblasting", what = "+65 spell power", sp = 65, twoHand = true,
      mats = { 20725, 3, 16204, 24, 12938, 1, 8831, 6 } },
    { slot = "Hands", name = "Enchant Gloves - Holy Power", what = "+20 Holy spell power", sp = 20,
      mats = { 20725, 2, 14344, 5, 13180, 5, 12735, 2 } },
    { slot = "Wrists", name = "Enchant Bracer - Greater Spellpower", what = "+16 spell power", sp = 16,
      mats = { 16203, 3, 16204, 9, 12808, 12, 8831, 2 } },
    { slot = "Head", name = "Arcanum of Focus", what = "+8 spell power", sp = 8, kit = 18330,
      how = "Libram of Focus hand-in in Dire Maul" },
    { slot = "Legs", name = "Arcanum of Focus", what = "+8 spell power", sp = 8, kit = 18330,
      how = "Libram of Focus hand-in in Dire Maul; a Mystic Rugged Armor Kit (+6) is the cheap one" },
    { slot = "Neck", name = "Enchant Necklace - Spell Power", what = "+6 spell power", sp = 6,
      mats = { 11175, 5, 11178, 3, 11176, 8, 249409, 4, 249430, 4 } },
    { slot = "Feet", name = "Mystic Rugged Armor Kit", what = "+6 spell power, +40 armor", sp = 6, kit = 252487, self = "Leatherworking", level = 235,
      mats = { 15564, 1, 11176, 2, 13444, 2, 249429, 1, 248824, 1 } },
    { slot = "Chest", name = "Enchant Chest - Greater Stats", what = "+4 all stats", stats = 4,
      mats = { 14344, 4, 16204, 15, 16203, 10 },
      alt = "a Mystic Rugged Armor Kit (+6 spell power) is close and you can make it" },
    { slot = "Back", name = "Enchant Cloak - Agility", what = "+5 Agility", agi = 5,
      mats = { 16203, 3, 16204, 9, 7078, 1 } },
}

-- Cost on the auction house, WoW: Forever EU Normal Alliance, scanned 17 Dec 2026
-- ~00:40 UTC (wowauctions.net; Stalwart Helm US history from bootybaybroker.com:
-- 558g on 10 Dec falling to 450g on 17 Dec). Gold, rounded. nil = never listed
-- (bind on pickup) or not checked. The Character tab can show these as a
-- "~800g AH" tag and dim them when budget mode is on.
local costs = {
    [2801]   = 800,  -- Blade of Hanna (BoE, req 59; 700-1500g across EU realms)
    [2243]   = 575,  -- Hand of Edward the Odd
    [647]    = 450,  -- Destiny
    [18405]  = 420,  -- Belt of the Archmage
    [250599] = 390,  -- Stalwart Helm
    [19050]  = 280,  -- Mantle of the Timbermaw
    [279248] = 240,  -- Libram of Infusion
    [252483] = 178,  -- Dawn Armor (the author can craft at LW 300)
    [23203]  = 174,  -- Libram of Fervor
    [13001]  = 60,   -- Maiden's Circle
    [252486] = 44,   -- Ironfeather Leggings (level with the BiS legs in SixtySim)
    [867]    = 31,   -- Gloves of Holy Might
}

-- Budget path: the best option per slot that drops in a dungeon or raid, comes
-- from a quest, a Reals vendor or the author's own Leatherworking, or costs under
-- ~100g. dps is SixtySim's loss against the slot's BiS where it was simmed.
local budget = {
    Head      = { name = "Blue Dragonscale Helm", id = 252604, dps = -16.5, how = "own LW 300 craft; or Soulforge Greathelm (quest, -20.2)" },
    Neck      = { name = "Nacreous Shell Necklace", id = 22403, dps = 0, how = "Blackrock Depths drop (High Interrogator Gerstahn); the BiS is already free" },
    Shoulders = { name = "Soulforge Spaulders", id = 226969, dps = 0, how = "Tier 0.5 quest; level with the 280g Mantle" },
    Back      = { name = "Arcanoweave Cloak", id = 272411, dps = 0, how = "75 Reals" },
    Chest     = { name = "Dawn Armor", id = 252483, dps = 0, how = "own LW 300 craft; Soulforge Breastplate (quest) -3.4" },
    Wrists    = { name = "Soulforge Bracers", id = 226970, dps = -3.57, how = "Tier 0.5 quest; Blackmaw Bindings (drop) -4.1" },
    Hands     = { name = "Storm Gauntlets", id = 12632, dps = 0, how = "already worn" },
    Waist     = { name = "Soulforge Belt", id = 226971, how = "Tier 0.5 quest, 1% hit; instead of the 420g Belt of the Archmage" },
    Legs      = { name = "Ironfeather Leggings", id = 252486, dps = 0, how = "own LW 300 craft or ~44g; level with the BiS" },
    Feet      = { name = "Greaves of Withering Despair", id = 22240, dps = 0, how = "Stratholme drop; the BiS is already free" },
    Rings     = { name = "Don Julio's Band + Don Mauricio's Band of Domination", ids = { 19325, 22433 }, dps = 0, how = "AV rep + Scholomance; Maiden's Circle ~60g is -2" },
    Trinkets  = { name = "Blackhand's Breadth + Briarwood Reed", ids = { 13965, 12930 }, how = "UBRS quest + UBRS drop; Weakness Analyzer is 125 Reals" },
    ["Main hand (2H)"] = { name = "Barovian Family Sword", id = 14541, dps = -12.9, how = "Scholomance drop; Treant's Bane -17.1, Hammer of Divine Might -22.3; see weapons below" },
    ["Relic (libram)"] = { name = "Libram of Law", id = 272435, dps = 0, how = "50 Reals" },
}

-- Slow, high-damage two-handers from dungeons and raids, beyond the sim lists.
-- SixtySim prefers a fast 2H for Shockadin (Blade of Hanna, 2.00); these trade
-- that for weapon damage, stats, or an AoE proc. Stats are Forever 1.60.1
-- tooltips from foreverchanges.pro and wowforeverbuilds.com.
local weapons = {
    { name = "Seeping Willow", id = 12969, speed = 3.60, dps = 53.9, req = 58, grade = "B",
      src = "Upper Blackrock Spire, The Beast (~13-15%)",
      note = "AoE proc: 51 Nature every 2 s to all enemies within 8 yd for 10 s (Forever rework). Good for AoE trash with Consecration; no stats" },
    { name = "Hammer of the Grand Crusader", id = 18717, speed = 2.70, dps = 40.0, req = 58, grade = "B",
      src = "Stratholme, Balnazzar (21%)",
      note = "Forever buff: +45 spell damage, +26 Int, +17 Spi, +10 Sta. Same SP as Hammer of Divine Might; not simmed" },
    { name = "Hammer of Divine Might", id = 22333, speed = 2.10, dps = 39.3, grade = "B", simDps = -22.3,
      src = "Scholomance, Kormok", note = "+45 SP, +26 Int" },
    { name = "Treant's Bane", id = 18538, speed = 2.70, dps = 59.4, grade = "B", simDps = -17.1,
      src = "Dire Maul North tribute", note = "2% crit, fire proc" },
    { name = "Barovian Family Sword", id = 14541, speed = 2.10, grade = "A", simDps = -12.9, src = "Scholomance, Jandice Barov" },
    { name = "Hand of the Zealous", id = nil, speed = 3.70, dps = 51.4, req = 55, grade = "C",
      src = "unknown (datamined)", check = true, note = "+16 Int, +14 crit rating, +22 Sta" },
    { name = "Stormcarver", id = 250617, speed = 3.60, dps = 53.9, req = 58, grade = "B",
      src = "Blacksmithing 300 craft (BoE)", note = "+32 SP, +15 Str" },
    { name = "Forest Defender's Axe", id = nil, speed = 3.30, dps = 61.5, grade = "B",
      src = "Blacksmithing 300 craft", check = true, note = "+28 SP, +18 Str, +27 Sta" },
    { name = "Blackblade of Shahram", id = 12592, speed = 3.50, dps = 59.4, req = 58, grade = "C",
      src = "Upper Blackrock Spire, General Drakkisath (~1%)", note = "Proc summons Shahram (random effects); no stats" },
    { name = "Hexcalibur", id = 278661, speed = 3.40, dps = 67.1, grade = "C", simDps = -33.0,
      src = "Barrow Deeps, Well of Sorrow", note = "+28 Str, +16 Int; proc up to +50 spell damage for 10 s" },
    { name = "Abysswalker Greathammer", id = 280206, speed = 3.60, dps = 67.1, grade = "A",
      src = "Hyjal Summit, Gharalis the Abyssal", note = "Holy proc 151-185, tripled vs Undead and Demons" },
    { name = "Worldspine Maul", id = 278427, speed = 3.50, dps = 61.4, grade = "A",
      src = "Hyjal Summit, The Wild King", note = "+22 Str, 1% crit, +20 SP; ConquestCapped's raid pick" },
    { name = "Wyr'raendor, the Rotcleaver", id = 278217, speed = 3.70, dps = 67.0, req = 60, grade = "C",
      src = "Hyjal Summit, Ancient of Decay", note = "Proc 105-147 Nature to target and its nearest ally, x3 vs Plants/Undead; +29 Str, no SP" },
}


-- Added by the addon build: publish the research tables and tag each gear
-- option with its auction cost, the budget pick for its slot and, for the
-- two-handers, weapon speed and DPS, so the character tab can show them.
local weaponById = {}
for _, w in ipairs(weapons) do if w.id then weaponById[w.id] = w end end

for _, g in ipairs(gear) do
    local pick = budget[g.slot]
    local budgetIds = {}
    if pick then
        if pick.id then budgetIds[pick.id] = true end
        for _, id in ipairs(pick.ids or {}) do budgetIds[id] = true end
    end
    for _, opt in ipairs(g.options or {}) do
        if opt.id then
            opt.cost = costs[opt.id]
            if budgetIds[opt.id] then opt.budget = pick.how or true end
            local w = weaponById[opt.id]
            if w then opt.speed, opt.weaponDps = w.speed, w.dps end
        end
    end
end

ns.GearData = { SOURCES = SOURCES, CAPS = CAPS, gear = gear, raid = raid, soulforge = soulforge,
                sets = sets, enchants = enchants,
                costs = costs, budget = budget, weapons = weapons }

-- The guide and the character tab read their gear lists from GuideData.
if ns.GuideData then
    ns.GuideData.gear = gear
    ns.GuideData.raidGear = raid
end
