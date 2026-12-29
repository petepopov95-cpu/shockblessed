local _, ns = ...
-- Shockblessed: two gear presets, Raid and Dungeons & world.
-- GENERATED on 2026-12-29 by research/presets/build-2026-12-29.py from item stats read on
-- Wowhead's Forever pages and the weights argued in research/presets/*.md.
-- loss = spell-power-equivalents behind the best whole set that meets the
-- preset's hit target (0 = part of that set). gain (raid drops) = the same,
-- ahead of it. Both lists use one rule for the letter (P.Grade). Slots without stat-only value (trinkets, weapons, libram)
-- keep the researched order.

local P = {}
ns.GearPresets = P

P.info = {
    raid = { label = "Raid", why = "Level 63 bosses: 8% hit from gear caps melee; Holy spells then miss 1%.", hit = 8,
        weights = { sp = 1, crit = 13.9, int = 0.43, str = 0.64, agi = 0.65, ap = 0.27, haste = 12.9, mp5 = 0, hitBelow = 19, hitAbove = 4 },
        totals = { sp = 185, holy = 18, hit = 8.0, crit = 6.0, int = 108 } },
    dungeon = { label = "Dungeons & world", why = "Level 62 and below: 5% hit is enough, Holy spells never miss. More spell power, crit and intellect instead.", hit = 5,
        weights = { sp = 1, crit = 12.0, int = 0.6, str = 0.4, agi = 0.5, ap = 0.17, haste = 10, mp5 = 0.5, hitBelow = 10, hitAbove = 2 },
        totals = { sp = 216, holy = 18, hit = 5.0, crit = 6.0, int = 132 } },
}

-- item stats by name: sp, holy-only sp, hit %, crit %, int, str, agi, sta, mp5, ap
P.stats = {
    ["Stalwart Helm"] = { 38, 0, 2, 0, 0, 12, 0, 0, 0, 0, id = 250599 },
    ["Lionheart Helm"] = { 0, 0, 2, 2, 0, 18, 0, 0, 0, 0, id = 12640 },
    ["Blue Dragonscale Helm"] = { 25, 0, 1, 0, 18, 0, 0, 0, 0, 0, id = 252604 },
    ["Spellweaver's Turban"] = { 33, 0, 1, 0, 0, 0, 0, 0, 0, 0, id = 22267 },
    ["Soulforge Greathelm"] = { 14, 0, 0, 1, 17, 16, 0, 17, 2, 0, id = 226976 },
    ["Scarlet Executioner's Guise"] = { 0, 0, 1.5, 0, 0, 24, 0, 0, 0, 0, id = 284086 },
    ["Nacreous Shell Necklace"] = { 9, 0, 1, 0, 8, 0, 0, 7, 0, 0, id = 22403 },
    ["Beads of Ogre Might"] = { 0, 0, 1, 0, 0, 0, 0, 7, 0, 24, id = 22150 },
    ["Pendant of Celerity"] = { 0, 0, 1, 0, 0, 0, 10, 0, 0, 0, id = 22340 },
    ["Star of Mystaria"] = { 0, 0, 1.3, 0, 7, 0, 0, 7, 0, 0, id = 12103 },
    ["Sentimental Locket"] = { 0, 0, 1, 0, 0, 7, 0, 0, 0, 0, id = 276740 },
    ["Mark of Fordring"] = { 0, 0, 0, 1, 0, 0, 0, 0, 0, 26, id = 15411 },
    ["Amulet of the Darkmoon"] = { 0, 0, 0, 0, 0, 10, 19, 10, 0, 0, id = 19491 },
    ["Lady Maye's Pendant"] = { 11, 0, 0, 0, 19, 0, 0, 10, 0, 0, id = 14558 },
    ["Soulforge Spaulders"] = { 8, 0, 0, 0, 11, 10, 0, 11, 0, 0, id = 226969 },
    ["Mantle of the Timbermaw"] = { 17, 0, 0, 1, 13, 0, 0, 0, 0, 0, id = 19050 },
    ["Shroud of the Nathrezim"] = { 7, 0, 0, 1, 16, 0, 0, 0, 0, 0, id = 18720 },
    ["Arcanoweave Cloak"] = { 16, 0, 1, 0, 8, 0, 0, 0, 0, 0, id = 272411 },
    ["Howler's Furs"] = { 0, 0, 1, 0, 0, 0, 0, 8, 0, 28, id = 272414 },
    ["Cloak of Flames"] = { 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, id = 3475 },
    ["Hide of the Wild"] = { 14, 0, 0, 0, 10, 0, 0, 8, 0, 0, id = 18510 },
    ["Heliotrope Cloak"] = { 0, 0, 0, 1, 10, 0, 0, 0, 0, 0, id = 18496 },
    ["Regal Direhorn Drape"] = { 12, 0, 0, 0, 0, 0, 0, 11, 0, 18, id = 280045 },
    ["Summit Drape"] = { 0, 0, 0, 0, 10, 8, 0, 0, 0, 0, id = 275668 },
    ["Dawn Armor"] = { 0, 0, 1, 1, 0, 0, 37, 0, 0, 0, id = 252483 },
    ["Soulforge Breastplate"] = { 18, 0, 0, 1, 17, 16, 0, 17, 0, 0, id = 226973 },
    ["Robes of Dark Summons"] = { 21, 0, 1.8, 0, 0, 0, 0, 14, 0, 0, id = 280057 },
    ["Timbermaw Tunic"] = { 0, 0, 0, 1, 0, 33, 18, 0, 0, 0, id = 252484 },
    ["Savage Gladiator Chain"] = { 0, 0, 0, 1.5, 0, 16, 14, 18, 0, 0, id = 11726 },
    ["Dryad's Wrist Bindings"] = { 22, 0, 0, 0, 8, 0, 0, 8, 0, 0, id = 19595 },
    ["Soulforge Bracers"] = { 9, 0, 0, 0, 9, 9, 0, 10, 0, 0, id = 226970 },
    ["Forest Stalker's Bracers"] = { 0, 0, 0, 0, 0, 11, 19, 8, 0, 0, id = 19587 },
    ["Blackmaw Bindings"] = { 10, 0, 0, 0, 0, 0, 14, 0, 0, 0, id = 287030 },
    ["Vambraces of the Sadist"] = { 0, 0, 0, 1, 0, 7, 0, 8, 0, 0, id = 13400 },
    ["Battleborn Armbraces"] = { 0, 0, 1, 1, 0, 0, 0, 0, 0, 0, id = 12936 },
    ["Sublime Wristguards"] = { 12, 0, 0, 0, 10, 0, 0, 6, 0, 0, id = 18497 },
    ["Storm Gauntlets"] = { 18, 0, 1, 0, 0, 0, 0, 7, 0, 0, id = 12632 },
    ["Heartflame Gauntlets"] = { 0, 18, 0, 1, 14, 0, 0, 0, 0, 0, id = 280028 },
    ["Soulforge Gauntlets"] = { 9, 0, 0, 1, 10, 9, 0, 10, 0, 0, id = 226975 },
    ["Stormshroud Gloves"] = { 0, 0, 1, 1, 0, 0, 0, 0, 0, 0, id = 21278 },
    ["Gloves of Holy Might"] = { 0, 0, 0, 1, 0, 0, 0, 0, 0, 10, id = 867 },
    ["Gordok's Gauntlets"] = { 11, 0, 0, 1, 10, 0, 0, 10, 0, 0, id = 18367 },
    ["Belt of the Archmage"] = { 20, 0, 0, 1, 16, 0, 0, 10, 0, 0, id = 18405 },
    ["Soulforge Belt"] = { 8, 0, 1, 0, 11, 10, 0, 11, 0, 0, id = 226971 },
    ["Vindicator's Belt"] = { 16, 0, 0, 0, 0, 24, 0, 11, 0, 0, id = 272404 },
    ["Ketharas' Linked Belt"] = { 20, 0, 0, 0, 13, 0, 0, 10, 0, 0, id = 275741 },
    ["Barrage Girdle"] = { 23, 0, 0, 0, 8, 0, 0, 8, 0, 0, id = 18721 },
    ["Ban'thok Sash"] = { 12, 0, 1, 0, 10, 0, 0, 10, 0, 0, id = 11662 },
    ["Champion's Legplates"] = { 38, 0, 0, 1, 0, 18, 0, 0, 0, 0, id = 250598 },
    ["Pristine Scorpid Leggings"] = { 38, 0, 0, 1, 0, 18, 0, 0, 0, 0, id = 252606 },
    ["Ironfeather Leggings"] = { 38, 0, 0, 1, 18, 0, 0, 0, 0, 0, id = 252486 },
    ["Sentinel's Lamellar Legguards"] = { 25, 0, 1, 1, 0, 21, 0, 21, 0, 0, id = 22753 },
    ["Soulforge Legplates"] = { 11, 0, 0, 0, 19, 17, 0, 17, 0, 0, id = 226972 },
    ["Skyshroud Leggings"] = { 30, 0, 0, 0, 12, 0, 0, 11, 0, 0, id = 13170 },
    ["Greaves of Withering Despair"] = { 11, 0, 1, 0, 10, 0, 0, 10, 0, 0, id = 22240 },
    ["Bloodmail Boots"] = { 0, 0, 1, 0, 10, 9, 8, 10, 0, 0, id = 14616 },
    ["Windreaver Greaves"] = { 0, 0, 1, 0, 4, 0, 20, 0, 0, 0, id = 13967 },
    ["Kayser's Boots of Precision"] = { 4, 0, 1, 0, 18, 0, 0, 11, 0, 0, id = 22231 },
    ["Soulforge Warboots"] = { 13, 0, 0, 0, 12, 12, 0, 13, 4, 0, id = 226974 },
    ["Omnicast Boots"] = { 20, 0, 0, 0, 12, 0, 0, 8, 0, 0, id = 11822 },
    ["Dragonrider Boots"] = { 18, 0, 0, 0, 16, 0, 0, 5, 0, 0, id = 18102 },
    ["Don Julio's Band"] = { 0, 0, 1, 1, 0, 0, 0, 10, 0, 14, id = 19325 },
    ["Channeler's Ring"] = { 9, 0, 1, 0, 14, 0, 0, 0, 0, 0, id = 272406 },
    ["Don Mauricio's Band of Domination"] = { 11, 0, 0, 1, 0, 0, 0, 10, 0, 0, id = 22433 },
    ["Maiden's Circle"] = { 18, 0, 0, 0, 7, 0, 0, 0, 0, 0, id = 13001 },
    ["Songstone of Ironforge"] = { 18, 0, 0, 0, 7, 0, 0, 0, 0, 0, id = 12543 },
    ["Rune Band of Wizardry"] = { 13, 0, 1, 0, 0, 0, 0, 7, 0, 0, id = 22339 },
    ["Jereman's Bauble"] = { 15, 0, 0, 0, 11, 0, 0, 0, 0, 0, id = 275738 },
    ["Band of the Damned"] = { 15, 0, 0, 0, 11, 0, 0, 0, 0, 0, id = 276073 },
    ["Cutthroat's Signet"] = { 0, 0, 1, 0, 0, 0, 14, 8, 0, 0, id = 272408 },
    ["Ring of Demonic Guile"] = { 0, 0, 1, 0, 10, 0, 0, 0, 4, 0, id = 18314 },
    ["Tarnished Elven Ring"] = { 0, 0, 1, 0, 0, 0, 10, 0, 0, 0, id = 18500 },
    ["Blackstone Ring"] = { 0, 0, 1, 0, 0, 0, 0, 6, 0, 20, id = 17713 },
    ["Crown of the Hollow Queen"] = { 29, 0, 1, 0, 18, 0, 0, 19, 0, 0, id = 278615 },
    ["Justice Crown"] = { 20, 0, 0, 0, 21, 22, 0, 18, 0, 0, id = 280930 },
    ["Gorget of Remorse"] = { 0, 0, 0.5, 0, 0, 17, 0, 14, 0, 0, id = 278475 },
    ["Shockseed Amulet"] = { 15, 0, 0, 1, 0, 0, 0, 13, 0, 0, id = 278546 },
    ["King's Covenant"] = { 27, 0, 1.1, 0, 6, 0, 0, 0, 0, 0, id = 278495 },
    ["Auroral Epaulets"] = { 26, 0, 2.1, 0, 10, 0, 0, 0, 0, 0, id = 278607 },
    ["Justice Spaulders"] = { 12, 0, 1.1, 0, 13, 17, 0, 13, 0, 0, id = 280929 },
    ["Pauldrons of the Hollow God"] = { 18, 0, 1.5, 0, 22, 0, 0, 10, 0, 0, id = 278431 },
    ["Deepburn Mantle"] = { 26, 0, 1.5, 1, 0, 0, 0, 11, 0, 0, id = 278946 },
    ["Astral Veil"] = { 19, 0, 1.1, 0, 10, 0, 0, 10, 0, 0, id = 278539 },
    ["Eskhandar's Pelt"] = { 0, 0, 1, 1, 0, 0, 0, 10, 0, 16, id = 18204 },
    ["Omenfur Pelt"] = { 0, 0, 1.3, 0, 0, 0, 18, 10, 0, 0, id = 278962 },
    ["Justice Breastplate"] = { 15, 0, 0, 0, 17, 19, 0, 22, 0, 0, id = 280928 },
    ["Starshaper Vestments"] = { 36, 0, 0, 1, 21, 0, 0, 15, 0, 0, id = 278307 },
    ["Breastplate of the Drowned Moon"] = { 27, 0, 0, 1.5, 23, 0, 0, 12, 0, 0, id = 278931 },
    ["Convergence Plate"] = { 0, 24, 0, 0, 16, 26, 0, 23, 0, 0, id = 278500 },
    ["Vambraces of Echoing Stone"] = { 23, 0, 0, 1, 7, 0, 0, 8, 0, 0, id = 279494 },
    ["Sky-Shorn Bracers"] = { 0, 0, 0, 0, 13, 0, 15, 5, 0, 0, id = 278473 },
    ["Huntmaster's Gauntlets"] = { 13, 0, 0, 0, 12, 23, 0, 16, 0, 0, id = 278277 },
    ["Justice Gauntlets"] = { 15, 0, 1.1, 0, 13, 14, 0, 16, 0, 0, id = 280925 },
    ["Gloves of Unbound Thought"] = { 18, 0, 0, 1, 20, 0, 0, 13, 0, 0, id = 279485 },
    ["Grips of Fading Life"] = { 0, 0, 0, 1.5, 0, 26, 0, -20, 0, 0, id = 278239 },
    ["Gloves of Distant Self"] = { 25, 0, 0, 1.5, 16, 0, 0, 0, 0, 0, id = 278971 },
    ["Girdle of the Drowned"] = { 14, 0, 1, 0, 13, 16, 0, 14, 0, 0, id = 278424 },
    ["Wildkeeper's Cord"] = { 16, 0, 1.5, 0, 11, 0, 0, 13, 5, 0, id = 278204 },
    ["Warbelt of the Wildlord"] = { 9, 0, 0.8, 0, 12, 26, 0, 18, 0, 0, id = 279497 },
    ["Rootbound Girdle"] = { 21, 0, 1, 0, 0, 0, 0, 21, 0, 0, id = 278240 },
    ["Moonsplitter Cord"] = { 0, 0, 1, 1, 13, 0, 24, 0, 0, 0, id = 278308 },
    ["Miststalker Leggings"] = { 36, 0, 0, 2, 12, 0, 0, 0, 0, 0, id = 278414 },
    ["Justice Leggings"] = { 13, 0, 0, 1, 20, 20, 0, 21, 0, 0, id = 280927 },
    ["Undertow Legplates"] = { 0, 26, 0, 1.5, 12, 28, 0, 0, 0, 0, id = 278932 },
    ["Justice Greaves"] = { 16, 0, 0, 1, 11, 16, 0, 12, 0, 0, id = 280926 },
    ["Phasewalkers"] = { 28, 0, 0, 0, 17, 0, 0, 0, 0, 0, id = 278301 },
    ["Direclaw Greaves"] = { 0, 23, 0, 1, 8, 25, 0, 0, 0, 0, id = 278459 },
    ["Ring of Violet Diamonds"] = { 19, 0, 0, 0, 10, 11, 0, 0, 0, 0, id = 278921 },
    ["Band of the Bound Wyrm"] = { 15, 0, 1.3, 0, 0, 0, 0, 8, 0, 0, id = 278395 },
    ["Ring of Last Light"] = { 0, 0, 0.8, 1, 0, 12, 0, 10, 0, 0, id = 278311 },
    ["Gloomrunner's Ring"] = { 0, 0, 1.5, 0, 0, 0, 13, 13, 0, 0, id = 278426 },
    ["Warden's Signet of Brilliance"] = { 18, 0, 0, 1, 0, 0, 0, 13, 0, 0, id = 275982 },
    ["Band of Fallen Ambition"] = { 0, 0, 1.6, 0, 0, 16, 14, 0, 0, 0, id = 280212 },
}

P.raid = {
    ["Head"] = {
        pre = { { "Stalwart Helm", "S", 0 }, { "Lionheart Helm", "B", 6.4 }, { "Soulforge Greathelm", "C", 23.3 }, { "Spellweaver's Turban", "C", 24.2 }, { "Blue Dragonscale Helm", "C", 24.4 }, { "Scarlet Executioner's Guise", "C", 39.8 } },
        raid = { { "Stalwart Helm", "S", 0 }, { "Crown of the Hollow Queen", "C", -20.4 }, { "Justice Crown", "C", -25.6 } },
    },
    ["Neck"] = {
        pre = { { "Nacreous Shell Necklace", "S", 0 }, { "Mark of Fordring", "A", 3 }, { "Lady Maye's Pendant", "A", 4.8 }, { "Amulet of the Darkmoon", "A", 5.2 }, { "Pendant of Celerity", "A", 5.9 }, { "Beads of Ogre Might", "A", 6 }, { "Sentimental Locket", "B", 8 }, { "Star of Mystaria", "B", 8.2 } },
        raid = { { "King's Covenant", "S", 17.5 }, { "Shockseed Amulet", "S", 5 }, { "Gorget of Remorse", "S", 4.2 }, { "Nacreous Shell Necklace", "S", 0 } },
    },
    ["Shoulders"] = {
        pre = { { "Mantle of the Timbermaw", "S", 0 }, { "Soulforge Spaulders", "A", 3.5 }, { "Shroud of the Nathrezim", "B", 8.7 } },
        raid = { { "Deepburn Mantle", "S", 16.5 }, { "Auroral Epaulets", "S", 15.8 }, { "Pauldrons of the Hollow God", "S", 4 }, { "Justice Spaulders", "S", 3.5 } },
    },
    ["Back"] = {
        pre = { { "Arcanoweave Cloak", "S", 0 }, { "Howler's Furs", "B", 11.9 }, { "Hide of the Wild", "B", 12.6 }, { "Heliotrope Cloak", "B", 12.7 }, { "Regal Direhorn Drape", "C", 14.1 }, { "Cloak of Flames", "C", 19.4 }, { "Summit Drape", "C", 21.5 } },
        raid = { { "Astral Veil", "S", 4.3 }, { "Eskhandar's Pelt", "A", -1.2 }, { "Omenfur Pelt", "B", -6.5 } },
    },
    ["Chest"] = {
        pre = { { "Soulforge Breastplate", "S", 0 }, { "Dawn Armor", "S", 0.4 }, { "Timbermaw Tunic", "A", 2.7 }, { "Savage Gladiator Chain", "B", 9.3 }, { "Robes of Dark Summons", "B", 10.6 } },
        raid = { { "Convergence Plate", "S", 14 }, { "Starshaper Vestments", "S", 9.5 }, { "Breastplate of the Drowned Moon", "S", 8.3 }, { "Justice Breastplate", "S", 7.3 } },
    },
    ["Wrists"] = {
        pre = { { "Dryad's Wrist Bindings", "S", 0 }, { "Battleborn Armbraces", "S", 0.5 }, { "Forest Stalker's Bracers", "B", 6.1 }, { "Blackmaw Bindings", "B", 6.3 }, { "Soulforge Bracers", "B", 6.8 }, { "Vambraces of the Sadist", "B", 7.1 }, { "Sublime Wristguards", "B", 9.1 } },
        raid = { { "Vambraces of Echoing Stone", "S", 14.5 }, { "Dryad's Wrist Bindings", "S", 0 }, { "Sky-Shorn Bracers", "B", -10.1 } },
    },
    ["Hands"] = {
        pre = { { "Heartflame Gauntlets", "S", 0 }, { "Soulforge Gauntlets", "A", 4.4 }, { "Gordok's Gauntlets", "B", 8.2 }, { "Storm Gauntlets", "B", 8.3 }, { "Stormshroud Gloves", "B", 12.4 }, { "Gloves of Holy Might", "C", 20.8 } },
        raid = { { "Gloves of Distant Self", "S", 15.3 }, { "Huntmaster's Gauntlets", "S", 10.8 }, { "Justice Gauntlets", "S", 3.6 }, { "Gloves of Unbound Thought", "S", 3.1 }, { "Grips of Fading Life", "S", 0.1 } },
    },
    ["Waist"] = {
        pre = { { "Belt of the Archmage", "S", 0 }, { "Vindicator's Belt", "B", 9.4 }, { "Soulforge Belt", "B", 10.6 }, { "Ban'thok Sash", "B", 13.4 }, { "Barrage Girdle", "C", 14.3 }, { "Ketharas' Linked Belt", "C", 15.2 } },
        raid = { { "Moonsplitter Cord", "S", 5.4 }, { "Girdle of the Drowned", "S", 0.1 }, { "Belt of the Archmage", "S", 0 }, { "Warbelt of the Wildlord", "A", -2.7 }, { "Wildkeeper's Cord", "B", -7 }, { "Rootbound Girdle", "B", -8.7 }, { "Soulforge Belt", "B", -10.6 } },
    },
    ["Legs"] = {
        pre = { { "Sentinel's Lamellar Legguards", "S", 0 }, { "Champion's Legplates", "S", 0.4 }, { "Pristine Scorpid Leggings", "S", 0.4 }, { "Ironfeather Leggings", "A", 4.2 }, { "Skyshroud Leggings", "C", 28.7 }, { "Soulforge Legplates", "C", 33.8 } },
        raid = { { "Undertow Legplates", "S", 5.3 }, { "Miststalker Leggings", "S", 5.1 }, { "Champion's Legplates", "S", -0.4 }, { "Justice Leggings", "C", -15.5 } },
    },
    ["Feet"] = {
        pre = { { "Greaves of Withering Despair", "S", 0 }, { "Bloodmail Boots", "S", 0 }, { "Windreaver Greaves", "S", 0.6 }, { "Soulforge Warboots", "S", 1 }, { "Omnicast Boots", "A", 1.6 }, { "Dragonrider Boots", "A", 1.9 }, { "Kayser's Boots of Precision", "A", 3.6 } },
        raid = { { "Direclaw Greaves", "S", 28.8 }, { "Justice Greaves", "S", 18.1 }, { "Phasewalkers", "S", 8.5 } },
    },
    ["Rings"] = {
        pre = { { "Don Julio's Band", "S", 0 }, { "Channeler's Ring", "S", 0 }, { "Don Mauricio's Band of Domination", "A", 1.6 }, { "Rune Band of Wizardry", "A", 2 }, { "Maiden's Circle", "A", 5.5 }, { "Songstone of Ironforge", "A", 5.5 }, { "Cutthroat's Signet", "A", 5.9 }, { "Jereman's Bauble", "B", 6.8 }, { "Band of the Damned", "B", 6.8 }, { "Tarnished Elven Ring", "B", 8.5 }, { "Blackstone Ring", "B", 9.6 }, { "Ring of Demonic Guile", "B", 10.7 } },
        raid = { { "Ring of Violet Diamonds", "S", 17.7 }, { "Band of Fallen Ambition", "S", 7.8 }, { "Warden's Signet of Brilliance", "S", 5.4 }, { "Ring of Last Light", "S", 2.8 }, { "Band of the Bound Wyrm", "S", 1.2 }, { "Don Julio's Band", "S", 0 }, { "Channeler's Ring", "S", 0 }, { "Rune Band of Wizardry", "A", -2 }, { "Gloomrunner's Ring", "A", -4.6 } },
    },
}

P.dungeon = {
    ["Head"] = {
        pre = { { "Stalwart Helm", "S", 0 }, { "Lionheart Helm", "B", 11.6 }, { "Blue Dragonscale Helm", "C", 15.6 }, { "Spellweaver's Turban", "C", 17.1 }, { "Soulforge Greathelm", "C", 17.8 }, { "Scarlet Executioner's Guise", "C", 36.5 } },
        raid = { { "Stalwart Helm", "S", 0 }, { "Crown of the Hollow Queen", "B", -11.6 }, { "Justice Crown", "C", -20 } },
    },
    ["Neck"] = {
        pre = { { "Nacreous Shell Necklace", "S", 0 }, { "Lady Maye's Pendant", "S", 0 }, { "Mark of Fordring", "A", 6 }, { "Star of Mystaria", "B", 8.3 }, { "Pendant of Celerity", "B", 8.8 }, { "Amulet of the Darkmoon", "B", 8.9 }, { "Beads of Ogre Might", "B", 9.7 }, { "Sentimental Locket", "B", 11 } },
        raid = { { "King's Covenant", "S", 17 }, { "Shockseed Amulet", "S", 4.6 }, { "Nacreous Shell Necklace", "S", 0 }, { "Gorget of Remorse", "A", -3.7 } },
    },
    ["Shoulders"] = {
        pre = { { "Mantle of the Timbermaw", "S", 0 }, { "Shroud of the Nathrezim", "B", 7.4 }, { "Soulforge Spaulders", "B", 10.2 } },
        raid = { { "Deepburn Mantle", "S", 10.8 }, { "Auroral Epaulets", "S", 9.4 }, { "Pauldrons of the Hollow God", "S", 4 }, { "Justice Spaulders", "A", -1.4 } },
    },
    ["Back"] = {
        pre = { { "Arcanoweave Cloak", "S", 0 }, { "Hide of the Wild", "B", 9.4 }, { "Heliotrope Cloak", "B", 11.4 }, { "Regal Direhorn Drape", "C", 14.4 }, { "Howler's Furs", "C", 16 }, { "Summit Drape", "C", 20.2 }, { "Cloak of Flames", "C", 20.8 } },
        raid = { { "Astral Veil", "S", 4.4 }, { "Eskhandar's Pelt", "B", -6.1 }, { "Omenfur Pelt", "B", -10.2 } },
    },
    ["Chest"] = {
        pre = { { "Soulforge Breastplate", "S", 0 }, { "Dawn Armor", "B", 7.5 }, { "Timbermaw Tunic", "B", 12.4 }, { "Robes of Dark Summons", "B", 13.6 }, { "Savage Gladiator Chain", "C", 15.2 } },
        raid = { { "Starshaper Vestments", "S", 14 }, { "Breastplate of the Drowned Moon", "S", 12.2 }, { "Convergence Plate", "S", 6.3 }, { "Justice Breastplate", "S", -1 } },
    },
    ["Wrists"] = {
        pre = { { "Dryad's Wrist Bindings", "S", 0 }, { "Battleborn Armbraces", "B", 6.2 }, { "Sublime Wristguards", "B", 8.9 }, { "Soulforge Bracers", "B", 9.5 }, { "Blackmaw Bindings", "B", 9.9 }, { "Vambraces of the Sadist", "B", 12.7 }, { "Forest Stalker's Bracers", "B", 13.6 } },
        raid = { { "Vambraces of Echoing Stone", "S", 11.7 }, { "Dryad's Wrist Bindings", "S", 0 }, { "Sky-Shorn Bracers", "B", -12.2 } },
    },
    ["Hands"] = {
        pre = { { "Heartflame Gauntlets", "S", 0 }, { "Soulforge Gauntlets", "B", 7.3 }, { "Gordok's Gauntlets", "B", 8.9 }, { "Storm Gauntlets", "B", 11.3 }, { "Stormshroud Gloves", "C", 17.3 }, { "Gloves of Holy Might", "C", 24.2 } },
        raid = { { "Gloves of Distant Self", "S", 14.7 }, { "Gloves of Unbound Thought", "S", 4.1 }, { "Huntmaster's Gauntlets", "S", 0.3 }, { "Justice Gauntlets", "S", -0.7 }, { "Grips of Fading Life", "B", -9.5 } },
    },
    ["Waist"] = {
        pre = { { "Belt of the Archmage", "S", 0 }, { "Barrage Girdle", "B", 13.2 }, { "Ketharas' Linked Belt", "B", 13.8 }, { "Soulforge Belt", "C", 14.4 }, { "Ban'thok Sash", "C", 15 }, { "Vindicator's Belt", "C", 16 } },
        raid = { { "Belt of the Archmage", "S", 0 }, { "Moonsplitter Cord", "A", -1.2 }, { "Girdle of the Drowned", "A", -4.8 }, { "Wildkeeper's Cord", "B", -6.9 }, { "Warbelt of the Wildlord", "B", -8.4 }, { "Rootbound Girdle", "B", -12 }, { "Soulforge Belt", "C", -14.4 } },
    },
    ["Legs"] = {
        pre = { { "Ironfeather Leggings", "S", 0 }, { "Champion's Legplates", "A", 3.6 }, { "Pristine Scorpid Leggings", "A", 3.6 }, { "Sentinel's Lamellar Legguards", "B", 6.8 }, { "Skyshroud Leggings", "C", 23.6 }, { "Soulforge Legplates", "C", 31.6 } },
        raid = { { "Miststalker Leggings", "S", 6.4 }, { "Undertow Legplates", "S", 0.8 }, { "Champion's Legplates", "A", -3.6 }, { "Justice Leggings", "C", -15.8 } },
    },
    ["Feet"] = {
        pre = { { "Dragonrider Boots", "S", 0 }, { "Omnicast Boots", "S", 0.4 }, { "Soulforge Warboots", "S", 0.6 }, { "Greaves of Withering Despair", "A", 2 }, { "Kayser's Boots of Precision", "A", 4.2 }, { "Bloodmail Boots", "A", 5.4 }, { "Windreaver Greaves", "B", 6.6 } },
        raid = { { "Direclaw Greaves", "S", 21.5 }, { "Justice Greaves", "S", 13.4 }, { "Phasewalkers", "S", 10.6 } },
    },
    ["Rings"] = {
        pre = { { "Don Julio's Band", "S", 0 }, { "Channeler's Ring", "S", 0 }, { "Don Mauricio's Band of Domination", "S", 0 }, { "Maiden's Circle", "S", 0.2 }, { "Jereman's Bauble", "S", 0.7 }, { "Songstone of Ironforge", "S", 0.8 }, { "Band of the Damned", "S", 0.8 }, { "Rune Band of Wizardry", "A", 1.4 }, { "Ring of Demonic Guile", "B", 6.4 }, { "Cutthroat's Signet", "B", 7.4 }, { "Tarnished Elven Ring", "B", 9.4 }, { "Blackstone Ring", "B", 11 } },
        raid = { { "Ring of Violet Diamonds", "S", 14.4 }, { "Warden's Signet of Brilliance", "S", 7 }, { "Band of the Bound Wyrm", "S", 1.2 }, { "Band of Fallen Ambition", "S", 0.6 }, { "Ring of Last Light", "S", 0.4 }, { "Don Julio's Band", "S", -0 }, { "Channeler's Ring", "S", 0 }, { "Rune Band of Wizardry", "A", -1.4 }, { "Gloomrunner's Ring", "B", -6.9 } },
    },
}

-- ---------------------------------------------------------------------------
-- Applying a preset re-grades and re-sorts GearData's lists in place, so the
-- gear sheet, the overview, the trinket-free slots of Activities and every
-- other reader follow it without knowing about presets.

local ORDER = { S = 1, A = 2, B = 3, C = 4, X = 9 }

--- The letter for a gap in spell-power-equivalents behind the slot's best
--- pre-raid piece (negative = ahead of it). The one rule for both lists.
function P.Grade(gap)
    if gap <= 1 then return "S" elseif gap <= 6 then return "A" elseif gap <= 14 then return "B" end
    return "C"
end

function P.Current()
    local k = ns.cdb and ns.cdb.gearPreset
    return (k == "dungeon" or k == "raid") and k or "raid"
end

local function Regrade(groups, preset, field, key)
    for _, g in ipairs(groups or {}) do
        local plan = preset[g.slot] and preset[g.slot][field]
        if plan then
            local byName = {}
            for i, row in ipairs(plan) do byName[row[1]] = { i = i, grade = row[2], value = row[3] } end
            for i, o in ipairs(g.options or {}) do
                o.order0 = o.order0 or i
                o.grade0 = o.grade0 or o.grade or "C"
                local st = P.stats[o.name]
                if st then
                    o.stats = st
                    if not o.id and st.id then o.id = st.id end
                end
                local p = byName[o.name]
                o.loss, o.gain = nil, nil
                if o.grade0 == "X" then
                    o.grade, o.rank = "X", 900 + i
                elseif p then
                    o.grade, o.rank = P.Grade(key == "gain" and -p.value or p.value), p.i
                    o[key] = p.value
                else
                    o.grade, o.rank = (ORDER[o.grade0] or 4) < 3 and "B" or o.grade0, 500 + i
                end
            end
            table.sort(g.options, function(a, b) return (a.rank or 999) < (b.rank or 999) end)
        end
    end
end

--- Switches the lists to "raid" or "dungeon". Returns the preset in force.
function P.Apply(which)
    local G = ns.GearData
    if which ~= "dungeon" and which ~= "raid" then which = P.Current() end
    if ns.cdb then ns.cdb.gearPreset = which end
    if not G then return which end
    Regrade(G.gear, P[which], "pre", "loss")
    Regrade(G.raid, P[which], "raid", "gain")
    P.applied = which
    -- the stats column's hit target follows the preset
    local D = ns.StatDash
    for _, def in ipairs((D and D.STATS) or {}) do
        if def.key == "hit" then
            local hit = P.info[which].hit
            def.tiers = { math.max(0, hit - 2), hit, hit, hit }
            def.cap = hit
            def.tip = which == "raid"
                and "Forever has one hit stat. Level 63 bosses: 8% from gear caps melee, and with Divine Precision Holy spells then miss only 1%. Hit above 8% is worth very little."
                or "Dungeons and the open world (level 62 and below): about 5% from gear covers your swings and seal hits, and Holy spells never miss thanks to Divine Precision. Hit above that is wasted here."
        end
    end
    ns:Diag("gear.preset", which)
    return which
end

-- ---------------------------------------------------------------------------
-- Set bonuses. The lists above were built slot by slot with no set value in
-- them, so a set's worth is added here, on the same scale (spell-power-
-- equivalents under the preset in force).

-- ASSUMPTION: how much of the time the Soulforge 4-piece proc (up to 65 spell
-- power for 10 s) is up. Nobody has measured it in Forever. 20% is a guess; at
-- that figure the proc counts as 13 spell power. Change it here once the proc
-- tracker (Procs.lua, "soulforge") has a measured uptime.
P.SET_PROC_UPTIME = 0.20

--- What one bonus line of a set is worth under the preset in force.
function P.BonusValue(b)
    local w = P.info[P.Current()].weights
    return (b.sp or 0) * (w.sp or 1) + (b.mp5 or 0) * (w.mp5 or 0)
        + (b.haste or 0) * (w.haste or 0) + (b.ap or 0) * (w.ap or 0)
        + (b.procSp or 0) * P.SET_PROC_UPTIME * (w.sp or 1)
end

--- What wearing n pieces of a set is worth in all.
function P.SetValue(set, n)
    local v = 0
    for _, b in ipairs(set.bonuses or {}) do
        if n >= b.n then v = v + P.BonusValue(b) end
    end
    return v
end

--- What a flat stat bundle is worth: { sp =, int =, str =, agi =, stats = (all stats) }.
function P.StatValue(t)
    local w = P.info[P.Current()].weights
    local all = t.stats or 0
    return (t.sp or 0) * (w.sp or 1) + ((t.int or 0) + all) * (w.int or 0)
        + ((t.str or 0) + all) * (w.str or 0) + ((t.agi or 0) + all) * (w.agi or 0)
end

--- One line of an option's stats, for lists.
function P.StatLine(o)
    local s = o and (o.stats or P.stats[o.name])
    if not s then return nil end
    local bits = {}
    local function add(v, fmt) if v and v ~= 0 then bits[#bits + 1] = fmt:format(v) end end
    add(s[1], "%d SP") add(s[2], "%d Holy SP") add(s[3], "%g%% hit") add(s[4], "%g%% crit")
    add(s[5], "%d Int") add(s[6], "%d Str") add(s[7], "%d Agi") add(s[9], "%d mp5") add(s[10], "%d AP")
    return #bits > 0 and table.concat(bits, ", ") or nil
end

ns:RegisterModule("GearPresets", {
    onInit = function() P.Apply() end,
    slash = {
        ["preset"] = {
            desc = "gear lists for raids or for dungeons and the open world",
            usage = "/sb preset raid | dungeon",
            run = function(args)
                local a = tostring(args or ""):lower()
                local which = a:find("dun") and "dungeon" or (a:find("raid") and "raid") or (P.Current() == "raid" and "dungeon" or "raid")
                P.Apply(which)
                ns:Print("Gear lists now for: " .. P.info[which].label .. ". " .. P.info[which].why)
                if ns.Guide and ns.Guide:IsShown() then ns.Guide:Rebuild() end
            end,
        },
    },
    dump = function() return { "gear preset: " .. tostring(P.applied) } end,
})
