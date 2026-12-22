-------------------------------------------------------------------------------
-- Shockblessed -- GoldData.lua
--
-- Gold "modules": each one is a plan you can follow. Where to go (map pins
-- you can click), what to kill and how, what drops, and what to do with
-- each item. Fit for Kaladin: level 58-60 Shockadin, Alchemy 300,
-- Leatherworking 250, no gathering profession. Researched 2026-12-19.
--
--   gph     { low, typical, high } gold per hour
--   kind    "solo" | "group" | "cooldown" | "locked"
--   pins    { label, zone, map (uiMapID guess, checked by name), x, y }
--   steps   what to do, in order
--   loot    { id, name, what = "ah" | "vendor" | "keep" | "learn", note }
--   by      where the number comes from, with its date
-------------------------------------------------------------------------------
local _, ns = ...

local G = {}
ns.GoldData = G

G.updated = "2026-12-21"
G.goal = { name = "Blade of Hanna", id = 2801, gold = 600, note = "Needs level 59. Watch the AH: listings have run 600-800g." }

-- what each loot action means, shown as a coloured tag on the item
G.actions = {
    ah     = { label = "Sell on AH",  color = "good" },
    vendor = { label = "Vendor",      color = "text2" },
    keep   = { label = "Keep / use",  color = "gold" },
    learn  = { label = "Learn or sell", color = "clayL" },
}

G.modules = {
    {
        key = "zulmashar", name = "Zul'Mashar trolls", icon = "INV_Misc_Idol_03",
        zone = "Eastern Plaguelands", kind = "solo", level = "57-59 mobs",
        gph = { 35, 42, 50 }, best = true,
        pitch = "Still your best open-world farm, but expect 35 to 50 gold an hour as a Shockadin, not the 94 the guides quote.",
        pins = {
            { "Pyramid (stay here at 58)", "Eastern Plaguelands", 1423, 63.5, 7.5 },
            { "Lower camp", "Eastern Plaguelands", 1423, 62.8, 11.8 },
        },
        steps = {
            "Fly to Light's Hope Chapel, ride north-east to the troll city.",
            "Pull Mossflayer Shadowhunters first: easiest kills. Kill Scouts fast before they run.",
            "Never pull two Cannibals: their hex chains. Consecration + Holy Shock, Seal of Righteousness.",
            "Loop the pyramid with 1-2 pulls at a time. Sell at Light's Hope every 20 minutes.",
        },
        loot = {
            { id = 14047, name = "Runecloth", what = "ah", note = "Only 4s each on this realm (21 Dec): vendor-value drops carry this farm, not cloth." },
            { id = 12804, name = "Powerful Mojo", what = "ah", note = "83s each on 21 Dec; vendor is 20s, so always AH." },
            { id = nil, name = "Grey drops", icon = "INV_Misc_Bone_HumanSkull_01", what = "vendor", note = "A third of the gold. Vendor every trip." },
            { id = nil, name = "Solid Chests", icon = "INV_Box_02", what = "keep", note = "Open them: greens and the odd epic. AH the greens." },
        },
        by = "ConquestCapped 17 Dec 2026 (50 / 94 / 150 g/h); mein-mmo 4 Dec (~150 with a lucky epic)",
    },
    {
        key = "strat", name = "Stratholme Live", icon = "Spell_Holy_SealOfRighteousness",
        zone = "Eastern Plaguelands", kind = "group", level = "58-60, group",
        gph = { 30, 45, 60 },
        pitch = "Gold and gear at once: your roadmap pieces drop here too.",
        pins = { { "Stratholme gate", "Eastern Plaguelands", 1423, 27.0, 11.5 } },
        steps = {
            "Find a group in LFG or the world channel; run the Scarlet side.",
            "Grab every Righteous Orb: Truefaith and Lightforge crafters buy them.",
            "Roll on Nacreous Shell Necklace, Hammer of the Grand Crusader, Lightforge boots and gloves.",
            "Max 5 instances an hour: reset at the gate, don't wait for the lockout.",
        },
        loot = {
            { id = 12811, name = "Righteous Orb", what = "ah", note = "~14g each on EU." },
            { id = 14047, name = "Runecloth", what = "ah", note = "Steady filler." },
            { id = 12808, name = "Essence of Undeath", what = "ah", note = "Sells to alchemists and enchanters." },
        },
        by = "timesaver.gg prices 13 Nov 2026 (no measured g/h; range is an estimate)",
    },
    {
        key = "scholo", name = "Scholomance jackpot", icon = "INV_Potion_41",
        zone = "Western Plaguelands", kind = "group", level = "58-60, group",
        gph = { 30, 45, 60 },
        pitch = "Swingy: most runs are small, one recipe pays for the Blade.",
        pins = { { "Caer Darrow entrance", "Western Plaguelands", 1422, 69.7, 73.2 } },
        steps = {
            "Needs the Skeleton Key quest line (or a group member with it).",
            "Clear to the bosses; the Flask recipe drops off trash and bosses.",
            "You have Alchemy 300: learn it only if you'll craft flasks every week, else sell it.",
        },
        loot = {
            { id = 13521, name = "Recipe: Flask of Supreme Power", what = "learn", note = "~300g on EU. Sell it to buy the Blade, or learn it and sell flasks." },
            { id = 13512, name = "Flask of Supreme Power", what = "ah", note = "What the recipe makes: raiders pay well before resets." },
            { id = 14047, name = "Runecloth", what = "ah", note = "Filler." },
        },
        by = "timesaver.gg prices 13 Nov 2026",
    },
    {
        key = "water", name = "Plague water elementals", icon = "Spell_Frost_SummonWaterElemental",
        zone = "Eastern Plaguelands", kind = "solo", level = "55-58 mobs",
        gph = { 20, 35, 50 },
        pitch = "Quiet and easy. Good when Zul'Mashar is crowded.",
        pins = {
            { "Infectis Scar", "Eastern Plaguelands", 1423, 51.0, 50.0 },
            { "Pestilent Scar", "Eastern Plaguelands", 1423, 71.0, 34.0 },
        },
        steps = {
            "Kill Blighted Surges and Plague Monstrosities along the scars.",
            "Big HP, little damage: Holy Shock and Seal of Righteousness only.",
            "Combine 2 Globes of Water into an Essence if the Essence sells higher.",
        },
        loot = {
            { id = 7080, name = "Essence of Water", what = "ah", note = "Fire resist and flask crafters buy it." },
            { id = 7079, name = "Globe of Water", what = "ah", note = "Or combine into Essence." },
            { id = 7070, name = "Elemental Water", what = "ah", note = "Small, but it stacks up." },
        },
        by = "rankedboost / timesaver.gg Forever guides, Dec 2026 (20-50 g/h)",
    },
    {
        key = "zulfarrak", name = "Zul'Farrak boss rush", icon = "INV_Misc_Head_Troll_01",
        zone = "Tanaris", kind = "solo", level = "44-48 dungeon, solo",
        gph = { 35, 42, 50 },
        pitch = "Almost all vendor gold, so it does not depend on the auction house. Five dungeon entries an hour at most.",
        steps = {
            "Run the bosses, skip what you can, vendor everything.",
            "Reset and repeat: the game allows 5 dungeon entries an hour.",
            "The Mallet of Zul'Farrak is optional.",
            "Time one hour yourself: the 55 to 75 g/h figures are from Protection paladins.",
        },
        loot = {
            { id = nil, name = "Boss greens and blues", icon = "INV_Chest_Chain_05", what = "vendor", note = "The bulk of the gold." },
            { id = nil, name = "Grey drops", icon = "INV_Misc_Bone_HumanSkull_01", what = "vendor", note = "Vendor every run." },
        },
        by = "Gold research, 21 Dec 2026: Protection 55-75 g/h, Shockadin estimated 35-50",
    },
    {
        key = "air", name = "Dust Stormers", icon = "Spell_Nature_Cyclone",
        zone = "Silithus", kind = "solo", level = "55-57 mobs",
        gph = { 10, 13, 20 },
        pitch = "Easy kills, but slow money: measured at only ~13 g/h.",
        pins = { { "Western storms", "Silithus", 1451, 26.0, 18.5 } },
        steps = {
            "Circle the north-west between 20,21 and 32,16.",
            "Only worth it on raid nights when Essence of Air spikes.",
        },
        loot = {
            { id = 7082, name = "Essence of Air", what = "ah", note = "Sell on raid nights." },
            { id = 7069, name = "Elemental Air", what = "ah", note = "Small." },
            { id = 7081, name = "Breath of Wind", what = "ah", note = "Combine 5 into an Essence." },
        },
        by = "ConquestCapped measured ~13 g/h (Dec 2026); older guides claimed 60-90",
    },
    {
        key = "arcanite", name = "Arcanite transmute", icon = "INV_Misc_StoneTablet_05",
        zone = "Anywhere", kind = "cooldown", level = "Alchemy 275",
        gph = nil, perUse = "+10g a cast (crystal 13g + thorium, bar 24g45 on 21 Dec)", every = 47, timer = "Transmute: Arcanite / Legionite",
        pitch = "About +10g every two days on your realm's prices. Cast it before every farm.",
        steps = {
            "Buy Thorium Bar and Arcane Crystal on the AH when cheap.",
            "Transmute (needs a Philosopher's Stone); sell the bar.",
            "Legionite Bar uses the same cooldown and sold ~29g on 18 Dec: check which pays more.",
        },
        loot = {
            { id = 12359, name = "Thorium Bar", what = "keep", note = "Reagent." },
            { id = 12363, name = "Arcane Crystal", what = "keep", note = "Reagent." },
            { id = 12360, name = "Arcanite Bar", what = "ah", note = "The product." },
        },
        by = "wow.gg profession cooldowns; AH notes 18 Dec 2026",
    },
    {
        key = "salt", name = "Salt Shaker", icon = "INV_Misc_Food_Snack_05",
        zone = "Anywhere", kind = "cooldown", level = "Leatherworking 250",
        gph = nil, perUse = "+12g60 per use: sell the salt raw (13g30), do not cure hides", every = 71, timer = "Salt Shaker - Refined Deeprock Salt",
        pitch = "Only if you own a Salt Shaker (an Engineering craft: buy one).",
        steps = {
            "Check Refined Deeprock Salt price first.",
            "Buy Deeprock Salt, use the Shaker, sell the refined salt.",
        },
        loot = {
            { id = 8150, name = "Deeprock Salt", what = "keep", note = "Reagent." },
            { id = 15409, name = "Refined Deeprock Salt", what = "ah", note = "Leatherworkers buy it for cured hides." },
        },
        by = "wowforever.vi.ki gold guide, Nov 2026",
    },
    {
        key = "armorkit", name = "Mystic Rugged Armor Kits", icon = "INV_Misc_ArmorKit_09",
        zone = "Your bags", kind = "craft", level = "Leatherworking 235",
        gph = nil, perUse = "sells 6g68, 337 listed (21 Dec); reagent cost not verified",
        pitch = "Your Leatherworking already makes something people buy every day.",
        pins = { { "Daniel Stitchsong (pattern)", "Redridge Mountains", 1433, 11.0, 72.0 } },
        steps = {
            "Pattern: 90 Merchant's Favor at Honored with the Azeroth Commerce Authority.",
            "Buy Rugged Leather when it is cheap, craft a batch, list 5-10 at a time.",
            "It is also your own +6 Spell Power chest/leg/hand enchant.",
        },
        loot = {
            { id = 252487, name = "Mystic Rugged Armor Kit", what = "ah", note = "List small batches; undercut gently." },
            { id = 8170, name = "Rugged Leather", what = "keep", note = "Reagent: buy cheap mornings." },
        },
        by = "GuideData professions research, Dec 2026",
    },
    {
        key = "marefoil", name = "Marefoil herbs", icon = "INV_Misc_Herb_11",
        zone = "Mount Hyjal", kind = "locked", level = "Herbalism",
        gph = { 35, 55, 75 }, need = "Herbalism",
        pitch = "Needs Herbalism. Maybe 35 to 75 gold an hour now: herb nodes were doubled on 17 Dec and prices are falling.",
        steps = {
            "Swapping Leatherworking for Herbalism would cost you Dawn Armor and Ironfeather Leggings later.",
            "Worth it only if you give up on LW 300.",
        },
        loot = {},
        by = "Your Auctionator scan, 21 Dec: Dreamfoil 40s, Gromsblood 40s, Marefoil 1g69. The 284 g/h claim predates the node change",
    },
}

G.sources = {
    "Your own Auctionator full scan, 21 Dec 2026 (EU, Alliance). A realistic week is 100 to 200 gold",
    "conquestcapped.com WoW Forever gold farms (17 Dec 2026)",
    "warcraftmaps.com/auction-house/gold-farms (16 Dec 2026)",
    "mein-mmo.de Zul'Mashar (4 Dec 2026)",
    "timesaver.gg dungeons and Essence of Water (Nov-Dec 2026)",
    "wowforever.vi.ki/gold-guide (Nov 2026)",
}

-- best solo farm you can do now: the goal ETA uses it
function G.Best()
    for _, m in ipairs(G.modules) do if m.best then return m end end
    return G.modules[1]
end
