--[[ ---------------------------------------------------------------------------
  GuideData.lua — Shockblessed guide dataset (the "Shockblessed Tab")

  Source: the user's "WoW Forever Shockadin Gearing Roadmap" PDF (Level 55 to 60
  Shockadin DPS Roadmap, for World of Warcraft: Forever), read on 2026-12-13.
  Everything in here comes from that document; four consumable ids (13512, 13454, 13452, 13935) come from the addon's own verified dataset. Where the document gives
  an item id (its own reference list links to foreverchanges.pro/item/<id>/...),
  the id is included so the addon can check your bags. Where it does not, the
  id is nil and the item is listed by name only - the addon never guesses.

  FIELD CONTRACT
    id          item id when the document publishes one (nil otherwise)
    name        display name
    note        short line under the name
    level       required character level, when the document states one

  The guide is advisory only: it never blocks anything, never writes a CVar and
  never sends a protected action on its own.
----------------------------------------------------------------------------  ]]

local DATA = {

    meta = {
        title   = "Shockblessed Guide",
        game    = "World of Warcraft: Forever",
        build   = "1.60.1.71346",
        source  = "Level 55 to 60 Shockadin DPS Roadmap (user PDF, December 2026)",
        spec    = "Shockadin - Holy Paladin DPS, level 60",
    },

    -- Tarnished Undermine Reals.  "Reals" is not a stock currency name, so the
    -- id below is the client's own currency id, read from the installed
    -- ForeverDungeonJournal (Systems/UndermineReals.lua: REAL_CURRENCY = 3469)
    -- and cross-checked against the public Forever tooltip API for the matching
    -- item 226404 ("Tarnished Undermine Real", icon inv_misc_coin_16).  See
    -- tools/research/guide-rich-icons.md for the whole route.
    currency = {
        id    = 3469,
        item  = 226404,
        name  = "Tarnished Undermine Real",
        short = "Reals",
    },

    -- The place icons.  A place with a `map` can be confirmed by the client:
    -- the tooltip only uses the id when C_Map.GetMapInfo(map).name is exactly
    -- the place name, so a wrong id can never put a wrong name on screen.  The
    -- five ids below are the dungeon entrance maps published by the installed
    -- ForeverDungeonJournal (Data/DungeonEntrances.lua); every other place is
    -- named by the guide itself and carries no map id.
    places = {
        ["Blackmaw Hold"]    = { map = 1447 },
        ["Sunken Temple"]    = { map = 1435 },
        ["Blackrock Depths"] = { map = 1427 },
        ["Scholomance"]      = { map = 1422 },
        ["Shaper's Terrace"] = { map = 1449 },
    },

    ------------------------------------------------------------------ rotation
    rotation = {
        summary = "Shockadin DPS is a hybrid Retribution/Holy spec. Judgement no " ..
            "longer consumes your Seal, so the rotation is a tight 10 second clock " ..
            "built on three instant cooldowns.",
        builds = {
            { name = "21 / 0 / 30", role = "Primary (DPS)",
              note = "Primary PvE template. Uses Benediction, Improved Judgement, " ..
                     "Conviction, Sanctified Judgement, Vindication, Seal of Command, " ..
                     "Pursuit of Justice, Sacred Arbiter, Two-Handed Weapon " ..
                     "Specialization, Vengeance and Champion of the Light." },
            { name = "23 / 0 / 28", role = "Alternative (DPS)",
              note = "Moves 2 points out of Champion of the Light into Holy's " ..
                     "Consecrated Ground (+10% Holy spell damage against the first " ..
                     "four targets inside your Consecration)." },
            { name = "31 / 11 / 9", role = "Second spec (Holy Healer)",
              note = "Keeps instant healer invitations open for endgame dungeons " ..
                     "when DPS spots fill slowly. Say up front if you roll on " ..
                     "DPS or Tier 0 pieces." },
        },
        priority = {
            "Seal of Righteousness - keep it up; with your weapon it beats Command by ~150 DPS (your own test, Dec 2026)",
            "Judgement - instant, on cooldown, it is your main attack",
            "Holy Strike - instant, on cooldown",
            "Holy Shock - instant, on cooldown (the spell damage proc of the spec)",
            "Consecration - keep the ground under the boss",
            "Exorcism - extra damage against Undead and Demons",
            "Hammer of Wrath - execute below 20% target health",
        },

        -- The stun window.  Every number here is the client's own at level 60;
        -- tools/research/seal-of-command-2h.md carries the sources.
        stun = {
            "Seal of Command's judgement deals 169.5 to 186.5 Holy damage at " ..
            "level 60, and 339 to 373 if the target is stunned or incapacitated. " ..
            "That is exactly double, and it only applies while the target is " ..
            "stunned - so stun first, then Judge.",
            "Hammer of Justice is the stun to use: 6 seconds, 60 second cooldown.",
            "The nameplate stun box lights up while an enemy is stunned or " ..
            "incapacitated. Judge while it is lit.",
            "Seal of Righteousness's judgement never doubles, so it has no stun " ..
            "window at all.",
            "Bosses ignore stuns, so the doubled judgement never opens on a boss.",
        },
        stats = {
            { label = "Unified Hit",  cap = "8%",
              note = "Hit improves melee attacks and spell casts at the same time. " ..
                     "Divine Precision (2/2) supplies 8% Holy Spell Hit, which brings " ..
                     "Holy Shock to 16% Spell Hit - only a 1% gap left on boss casts." },
            { label = "Expertise",    cap = "6.5%",
              note = "Removes dodges from behind. Worth more per point than raw " ..
                     "Spell Power, so prefer Hit-bearing Plate, Mail and jewelry." },
            { label = "Spell Power", cap = "2.47 EP per point",
              note = "Scales Holy Shock, Judgement (0.429 coefficient), Holy Strike, " ..
                     "Consecration, Seal of Command (0.29) and Seal of Righteousness " ..
                     "(0.076-0.12 per swing)." },
            { label = "Strength",    cap = "2.40 EP per point",
              note = "Champion of the Light converts 60% of Intellect into Spell Damage." },
            { label = "Critical Strike", cap = "42.0 EP per 1%",
              note = "From the document's EP chart on page 3 - the body text only lists Hit, Expertise, Spell Power and Strength." },
            { label = "Haste", cap = "27.3 EP per 1%",
              note = "From the document's EP chart on page 3." },
            { label = "Holy Damage", cap = "2.06 EP per point",
              note = "From the document's EP chart on page 3." },
            { label = "Agility", cap = "1.91 EP per point",
              note = "From the document's EP chart on page 3 - only worth taking when the build or weapon speed needs it." },
        },
        weapons = {
            { kind = "Fast two-hander (2.00-2.10 speed)",
              seal = "Seal of Command",
              note = "Blade of Hanna, Hammer of Divine Might, Barovian Family Sword. " ..
                     "Seal of Command's proc is 70% of normal weapon damage, so it is " ..
                     "the seal on a two-hander; keep Righteousness in the other seal " ..
                     "slot." },
            { kind = "Heavy two-hander (2.70-3.60 speed)",
              seal = "Seal of Command",
              note = "Treant's Bane or The Unstoppable Force. The proc is 70% of normal " ..
                     "weapon damage, so the heavier the weapon the bigger it hits. " ..
                     "Judgement of Command no longer triggers weapon procs (Libram of " ..
                     "Law still boosts it by 4%)." },
            { kind = "One-hander plus off-hand (swap)",
              seal = "Any",
              note = "Hammer of the Fallen Thane (+68 Spell Power) with Faintly Glowing " ..
                     "Orb or a shield - superb for soloing elites, off-healing and PvP " ..
                     "before switching back to the two-hander." },
        },
    },

    ---------------------------------------------------------------------- gear
    -- slot, the optimal item first, then the realistic / farmable alternatives,
    -- then the enchant and the affordable self-crafted alternative.
    gear = {
        { slot = "Head",
          options = {
            { name = "Stalwart Helm", id = 250599, hit = 2, note = "+12 Str, 2% Hit, +38 SP (Blacksmithing 300)" },
            { name = "Lionheart Helm", id = nil, note = "Blacksmithing alternative to Stalwart" },
            { name = "Blue Dragonscale Helm", id = 252604, hit = 1, note = "+18 Int, 1% Hit, +25 SP (Leatherworking 300)" },
            { name = "Mask of the Unforgiven", id = 13404, hit = 2, note = "Stratholme live, 2% Hit, 1% Crit (20%)" },
            { name = "Soulforge Helm", id = nil, note = "Tier 0.5" },
          },
          enchant = "Arcanum of Focus (Dire Maul Libram quest)",
          cheap = "Skip until the final BiS helm - Libram quests are costly" },

        { slot = "Neck",
          options = {
            { name = "Nacreous Shell Necklace", id = 22403, hit = 1, note = "+8 Int, +7 Sta, 1% Hit, +9 SP (Cannon Master Willey, Stratholme live, 23%)" },
            { name = "Beads of Ogre Mojo", id = nil, note = "Dire Maul Tier 0.5 quest" },
            { name = "Mark of Fordring", id = nil, note = "In Dreams chain" },
          },
          enchant = "Enchant Necklace - Spell Power (+6 SP, Enchanting 210)",
          cheap = "Same enchant - it is the only caster neck enchant and only moderately priced" },

        { slot = "Shoulders",
          options = {
            { name = "Soulforge Spaulders", id = 226969, expertise = 1, note = "+11 Int, +10 Str, 1% Expertise, +8 SP (T0.5 stage 3)" },
            { name = "Hermit's Pauldron", id = nil, note = "Mount Hyjal" },
            { name = "Mantle of the Timbermaw", id = nil, note = "Tailoring" },
          },
          enchant = "None in phase 1 pre-raid",
          cheap = "None" },

        { slot = "Back",
          options = {
            { name = "Arcanoweave Cloak", id = 272411, hit = 1, note = "+8 Int, 1% Hit, +16 SP (Pix Xizzix, 75 Reals, ilvl 65)" },
            { name = "Regal Direhorn Drape", id = nil, note = "Shaper's Terrace (27%)" },
            { name = "Shroud of the Exile", id = nil, note = "In Dreams" },
            { name = "Wisdom of Ursol", id = nil, note = "Blackmaw" },
          },
          enchant = "Enchant Cloak - Agility (+5 Agi)",
          cheap = "Enchant Cloak - Lesser Agility or Greater Defense (+60 Armor)" },

        { slot = "Chest",
          options = {
            { name = "Soulforge Breastplate", id = 226973, note = "+16 Str, +17 Int, 1% Crit, +18 SP - the Radiant chest of set 1673 (T0.5 stage 4)" },
            { name = "Burnished Pridescales", id = 280073, hit = 1, note = "Blackmaw Hold bridge boss (Unbound Spirit), 1% Hit, 43%" },
          },
          enchant = "Enchant Chest - Greater Stats (+4 all stats)",
          cheap = "Mystic Rugged Armor Kit (+6 SP, +40 Armor) or Stats (+3 all stats)" },

        { slot = "Wrists",
          options = {
            { name = "Soulforge Bracers", id = 226970, note = "+9 Int, +9 Str, +8-9 SP (T0.5 stage 1)" },
            { name = "Blackmaw Bindings", id = 287030, note = "Blackmaw Hold bridge boss, BoE Mail, +10 SP" },
            { name = "Battleborn Armbraces", id = 12936, hit = 1, note = "Upper Blackrock Spire (Rend, 16%), 1% Hit, 1% Crit" },
          },
          enchant = "Enchant Bracer - Greater Spellpower (+16 SP)",
          cheap = "Superior Intellect (+9 Int) or Greater Strength (+7 Str)" },

        { slot = "Hands",
          options = {
            { name = "Storm Gauntlets", id = 12632, hit = 1, note = "1% Hit, +18 SP, +3 Lightning per swing (Leatherworking 270, wearable at 54)" },
            { name = "Soulforge Gauntlets", id = 226975, note = "+9 Str, 1% Crit, +9-11 SP (T0.5 stage 2)" },
            { name = "Gordok's Gauntlets", id = 18367, note = "Dire Maul quest, +14 Crit Rating, +11 SP" },
          },
          enchant = "Enchant Gloves - Holy Power (+20 Holy damage)",
          cheap = "Mystic Rugged Armor Kit (+6 SP) or Minor Haste (+1% speed)" },

        { slot = "Waist",
          options = {
            { name = "Soulforge Belt", id = 226971, hit = 1, note = "+11 Int, 1% Hit, +8 SP (T0.5 stage 2)" },
            { name = "Ketharas' Linked Belt", id = 275741, note = "+13 Int, +20 SP (Work Well Done, Mount Hyjal)" },
            { name = "Belt of the Archmage", id = nil, note = "Tailoring" },
            { name = "Ban'thok Sash", id = 11662, hit = 1, note = "Blackrock Depths, 1% Hit, +12 SP (Ok'thor, 30%)" },
          },
          enchant = "None",
          cheap = "None" },

        { slot = "Legs",
          options = {
            { name = "Pristine Scorpid Leggings", id = 252606, note = "Mail, +18 Str, 1% Crit, +38 SP (Leatherworking 300)" },
            { name = "Ironfeather Leggings", id = 252486, note = "Leather, +18 Int, 1% Crit, +38 SP (Leatherworking 300)" },
            { name = "Soulforge Legplates", id = nil, note = "Radiant T0.5 stage 3" },
            { name = "Legplates of Reinforced Crystal", id = nil, note = "Shaper's Terrace (Nanaya, 26%)" },
          },
          enchant = "Arcanum of Focus (Dire Maul Libram quest) or Lesser Arcanum of Voracity (+8 Str)",
          cheap = "Mystic Rugged Armor Kit (+6 SP, +40 Armor)" },

        { slot = "Feet",
          options = {
            { name = "Soulforge Warboots", id = 226974, note = "+12 Int, +13 Sta, +13 SP, 4 MP5 (T0.5 stage 3)" },
            { name = "Omnicast Boots", id = nil, note = "Blackrock Depths" },
            { name = "Waterspout Boots", id = nil, note = "Dire Maul East" },
          },
          enchant = "Mystic Rugged Armor Kit (+6 SP, +40 Armor)",
          cheap = "Mystic Thick Armor Kit (+5 SP), Agility (+5 Agi) or Minor Speed" },

        { slot = "Finger 1",
          options = {
            { name = "Channeler's Ring", id = 272406, hit = 1, note = "+14 Int, 1% Hit, +9 SP (Pix Xizzix, 75 Reals, ilvl 65)" },
            { name = "Ring of Demonic Guile", id = 18314, hit = 1, note = "Dire Maul East (Alzzin, 19%), 1% Hit, 4 MP5" },
          },
          enchant = "None",
          cheap = "None" },

        { slot = "Finger 2",
          options = {
            { name = "Rune Band of Wizardry", id = 22339, hit = 1, note = "Lord Valthalak (Upper Blackrock Spire), 1% Hit, +13 SP" },
            { name = "Songstone of Ironforge", id = 12543, note = "+7 Int, +18 SP, +2 Spell Pen (The Princess's Surprise)" },
            { name = "Don Mauricio's Band of Domination", id = 22433, note = "Scholomance (Gandling, 12%), 1% Crit, +11 SP" },
            { name = "Jereman's Bauble", id = 275738, note = "+11 Int, +15 SP (Mount Hyjal)" },
            { name = "Don Julio's Band", id = 19325, note = "Alterac Valley Exalted" },
          },
          enchant = "None",
          cheap = "None" },

        { slot = "Trinket 1",
          options = {
            { name = "Smolderweb's Eye", id = 13213, hit = 1, note = "1% Hit, +5 Nature Res, Disarm cleanse (Mother Smolderweb, Lower Blackrock Spire, 12%)" },
            { name = "Sanctified Orb", id = 20512, note = "Alliance Sunken Temple class quest, +15 SP + mana restore" },
          },
          enchant = "None",
          cheap = "None" },

        { slot = "Trinket 2",
          options = {
            { name = "Blackhand's Breadth", id = nil, note = "General Drakkisath's Demise - highest simmed Shockadin trinket" },
            { name = "Eye of the Beast", id = 13968, hit = 1, note = "+1% Spell Crit, on use +7% Spell Hit for 20 sec - best for boss Holy Shock burst" },
            { name = "Heart of Wyrmthalak", id = 22321, note = "Lower Blackrock Spire (Overlord Wyrmthalak, 11%)" },
            { name = "Weakness Analyzer", id = 272438, note = "+18 SP, +5% crit (Pix Xizzix, 125 Reals)" },
            { name = "Draconic Infused Emblem", id = 22268, note = "Upper Blackrock Spire (Drakkisath, 7.5%), +35 SP proc / +70 SP vs Dragonkin" },
          },
          enchant = "None",
          cheap = "None" },

        { slot = "Main hand (2H)",
          options = {
            { name = "Treant's Bane", id = 18538, note = "2.70 speed, 59.4 DPS, 2% Crit, fire proc (Dire Maul North Tribute, 0.38%)" },
            { name = "Blade of Hanna", id = nil, note = "World drop, fast 2H for Seal of Righteousness" },
            { name = "Hammer of Divine Might", id = 22333, note = "Kormok, 2.10 speed, +44-45 SP" },
            { name = "Barovian Family Sword", id = 14541, note = "Jandice Barov, 2.10 speed" },
            { name = "Hammer of the Grand Crusader", id = 18717, note = "Balnazzar, 2.70 speed, +45 SP" },
          },
          enchant = "Enchant 2H Weapon - Spellblasting (+65 SP) or Crusader (+100 Str proc on a melee 2H)",
          cheap = "Enchant 2H Weapon - Lesser Strength (+15 Str) or Superior Impact (+9 Dmg)" },

        { slot = "Main hand (1H swap)",
          options = {
            { name = "Hand of Edward the Odd", id = nil, note = "BoE" },
            { name = "Blade of Necromancy", id = nil, note = "Kormok" },
            { name = "Hammer of the Fallen Thane", id = nil, note = "+68 SP, +10 Int, 2 MP5 (Orthas paladin chain)" },
          },
          enchant = "Enchant Weapon - Revelation (direct spell crit proc) - Off-hand: Wisdom",
          cheap = "Revelation is Enchanting 140 and already budget-friendly" },

        { slot = "Off hand",
          options = {
            { name = "Faintly Glowing Orb", id = 279912, note = "+13 Sta, +8 Spirit, +11 SP (Shaper's Terrace quest)" },
          },
          enchant = "None",
          cheap = "None" },

        { slot = "Relic (libram)",
          options = {
            { name = "Libram of Law", id = 272435, note = "+4% Judgement damage, also boosts Judgement of Command (Pix Xizzix, 50 Reals, ilvl 65)" },
            { name = "Libram of Fervor", id = nil, note = "World drop" },
            { name = "Libram of Hope", id = 22401, note = "Dire Maul East (Isalien)" },
          },
          enchant = "None",
          cheap = "None" },
    },

    -- The hit budget. Only the items on this list are counted, and only the
    -- ones you actually own, so the number answers one question: how much of
    -- the 8% unified-hit cap the listed gear already covers. It is NOT your
    -- character's total hit.
    hitBudget = {
        cap = 8,
        note = "Only the items on this list are counted, and only the ones you " ..
               "actually own. This is NOT your character's total hit: talents, " ..
               "blessings, world buffs and items outside the list are not in it.",
    },

    -- Tarnished Undermine Reals: Pix Xizzix, Booty Bay (28.4, 75.8). Items need
    -- level 60 to equip but Reals can be earned from level 55.
    reals = {
        { name = "Arcanoweave Cloak",   id = 272411, cost = 75,  core = true, note = "Buy first - 1% Hit, +16 SP, ilvl 65" },
        { name = "Channeler's Ring",     id = 272406, cost = 75,  core = true, note = "1% Hit, +14 Int, +9 SP" },
        { name = "Libram of Law",        id = 272435, cost = 50,  core = true, note = "+4% Judgement damage. The core order is 200 Reals and the carry cap is reported at 165-250 Reals, so bank what you cannot carry" },
        { name = "Weakness Analyzer",    id = 272438, cost = 125, note = "Only if you still lack a second trinket - you may equip only one Undermine trinket at a time" },
        { name = "Vindicator's Belt",    id = nil,     cost = 100, note = "Skip - Soulforge Belt and Ketharas' Linked Belt make it unnecessary" },
    },

    --------------------------------------------------------------- consumables
    -- The full non-overriding stack. Forever has no battle/guardian elixir
    -- split: one flask, then one elixir per stat group (Epiccarry, 13 Dec 2026).
    consumables = {
        { slot = "Flask (1 active)",
          pick = "Flask of Supreme Power", id = 13512,
          effect = "Spell damage for 2 hours, persists through death",
          caveat = "Stacks with every elixir. Natural Accuracy / Precision only help in Hyjal and the Barrow Deeps." },
        { slot = "General spell power elixir",
          pick = "Greater Arcane Elixir", id = 13454,
          effect = "+35 spell damage for 1 hour (since the 11 Dec hotfix)",
          caveat = "Does not stack with Arcane Elixir. Stacks with Elixir of Holy Power." },
        { slot = "Holy spell power elixir",
          pick = "Elixir of Holy Power", id = 21546,
          effect = "+40 Holy spell damage (Alchemy 250; recipe from Dark Iron mobs in Searing Gorge)",
          caveat = "Stacks with Greater Arcane Elixir for +75 Holy spell damage from elixirs." },
        { slot = "Crit elixir (pick one)",
          pick = "Elixir of the Owl", id = 250337,
          effect = "+25 Intellect, +2% crit for 1 hour",
          caveat = "Owl, Sages and Mongoose are reported to share one crit group, so drink only one." },
        { slot = "Mana regen elixir",
          pick = "Greater Mageblood Elixir", id = 250341,
          effect = "20 mana every 5 seconds",
          caveat = "Does not stack with the original Mageblood." },
        { slot = "Well Fed (1 active)",
          pick = "Baked Salmon", id = 13935,
          effect = "Well Fed for 15 minutes",
          caveat = "One Well Fed buff at a time." },
        { slot = "Chili",
          pick = "Dragonbreath Chili", id = 12217,
          effect = "Fire breath proc for 10 minutes",
          caveat = "Stacks with Well Fed and with one alcohol." },
        { slot = "Weapon oil (1 per weapon)",
          pick = "Brilliant Wizard Oil", id = 20749,
          effect = "+36 spell power, +1% spell crit for 30 minutes",
          caveat = "An Enchanting item: buy it. Wizard Oil is the budget pick." },
        { slot = "Potions (shared 2 min cooldown)",
          pick = "Major Spellblasting Potion", id = 250937,
          effect = "+47 spell damage for 30 seconds on the pull; Major Mana Potion after",
          caveat = "Every potion shares one cooldown." },
        { slot = "Runes (own 2 min cooldown)",
          pick = "Demonic Rune", id = 12662,
          effect = "Mana; can follow a potion straight away",
          caveat = "Shares its cooldown with Dark Rune, Major Healthstone and mana gems." },
    },

    -- Presets: entry keys from ConsumableData.lua. Applying one only changes
    -- which item each ring slot prefers; nothing is ever used by the guide.
    loadout = {
        general = {
            label = "Raid stack",
            note = "Supreme Power, both spell power elixirs, Owl, Greater Mageblood, " ..
                   "salmon, chili, Brilliant Wizard Oil and Spellblasting.",
            items = {
                { entry = "flask_supreme_power",        label = "Flask of Supreme Power" },
                { entry = "elixir_greater_arcane",      label = "Greater Arcane Elixir" },
                { entry = "elixir_holy_power",          label = "Elixir of Holy Power" },
                { entry = "elixir_owl",                 label = "Elixir of the Owl" },
                { entry = "elixir_greater_mageblood",   label = "Greater Mageblood" },
                { entry = "food_baked_salmon",          label = "Baked Salmon" },
                { entry = "food_dragonbreath_chili",    label = "Dragonbreath Chili" },
                { entry = "oil_brilliant_wizard",       label = "Brilliant Wizard Oil" },
                { entry = "potion_major_spellblasting", label = "Major Spellblasting Potion" },
                { entry = "rune_demonic",               label = "Demonic Rune" },
            },
        },
        survival = {
            label = "Survival stack",
            note = "The raid stack with Flask of the Titans, for hard content and PvP.",
            base = "general",
            override = {
                { entry = "flask_supreme_power", replace = "flask_titans", label = "Flask of the Titans" },
            },
        },
    },

    ------------------------------------------------------------------- roadmap
    -- Every step below is a VERBATIM line from the document and must never be
    -- re-worded: the tick key is Hash(step), so a change here would lose the
    -- player's ticks.  Two arrays run beside `steps`, in the same order:
    --
    --   groups[j]  the place step j belongs to (false = no place named).  A
    --              heading with that place's icon is drawn whenever the group
    --              changes, which is what turns the page into a list.
    --   refs[j]    the icons drawn INSIDE step j.  A reference is
    --                { kind = "item",     id = <item id>,   at = "<words>" }
    --                { kind = "currency", id = <currency id>, amount = <n>, at = "<words>" }
    --                { kind = "zone",     name = "<place>",  at = "<words>" }
    --              and the icon is drawn immediately before the words named by
    --              `at`; the words themselves are untouched.  `at` must appear
    --              in the step exactly once, or carry `nth` to pick one.
    roadmap = {
        { level = 55, title = "Professions, Sunken Temple, Blackmaw Hold, Blackrock Depths",
          steps = {
            "Push Leatherworking to 250 and buy a Salt Shaker for the 71 hour Refined Deeprock Salt cooldown.",
            "Push Alchemy to 275 and buy Recipe: Transmute Arcanite from Alchemist Pestlezugg in Gadgetzan for the 47 hour cycle.",
            "Booty Bay (28.4, 75.8): buy the Cozy Sleeping Bag from Rix Xizzix (+3% XP) and take Show Me the Money! from Pix Xizzix.",
            "Azeroth Commerce Authority, Redridge Mountains (11, 72): track Waylaid Crates toward Honored (90 Favor for Pattern: Mystic Rugged Armor Kit, 180 Favor for Recipe: Major Spellblasting Potion).",
            "Sunken Temple class quest (6 Reals): Commander Ashlam Valorfist at Chillwind Camp - Sanctified Orb, Chivalrous Signet, Lightforged Blade.",
            "Blackmaw Hold (7 Reals, ~61,000 quest XP): the Alliance quest chains - Beneath Nordrassil, Get to the Roots of It, The Twin Bears, Claws That Rend Tusks that Gore, Blackmaw Magic, Blackmaw Pouches.",
            "Blackmaw Hold drops: Wisdom of Ursol (The Twin Bears), Burnished Pridescales (Unbound Spirit), Blackmaw Bindings (Legashi Subjugator).",
            "Blackrock Depths chains: The Smoldering Ruins of Thaurissan (Royal Historian Archesonus, Ironforge) and Onyxia Attunement (Helendis Riverhorn, Morgan's Vigil).",
            "Blackrock Depths: The Fate of the Kingdom (keep Princess Moira alive) for Songstone of Ironforge; farm Ring of Law loops for Ban'thok Sash, Hand of Justice, Spritecaster Cape and Libram of Truth.",
            "Optional: farm Dark Iron Slavers, Taskmasters and Watchmen in Searing Gorge for Recipe: Elixir of Holy Power; Alterac Valley for Ice Barbed Spear, Don Julio's Band and The Unstoppable Force.",
          },
          groups = {
            false,                  -- no place named: the Salt Shaker is an AH buy
            "Gadgetzan",
            "Booty Bay",
            "Redridge Mountains",
            "Sunken Temple",
            "Blackmaw Hold",
            "Blackmaw Hold",
            "Blackrock Depths",
            "Blackrock Depths",
            "Searing Gorge",
          },
          refs = {
            { { kind = "item", id = 15846, at = "Salt Shaker" },
              { kind = "item", id = 15409, at = "Refined Deeprock Salt" } },
            { { kind = "item", id = 12958, at = "Recipe: Transmute Arcanite" },
              { kind = "zone", name = "Gadgetzan", at = "Gadgetzan" } },
            { { kind = "zone", name = "Booty Bay", at = "Booty Bay" },
              { kind = "item", id = 211527, at = "Cozy Sleeping Bag" } },
            { { kind = "zone", name = "Redridge Mountains", at = "Redridge Mountains" },
              { kind = "item", id = 252941, at = "Pattern: Mystic Rugged Armor Kit" },
              { kind = "item", id = 250981, at = "Recipe: Major Spellblasting Potion" } },
            { { kind = "zone", name = "Sunken Temple", at = "Sunken Temple" },
              { kind = "currency", id = 3469, amount = 6, at = "(6 Reals" },
              { kind = "zone", name = "Chillwind Camp", at = "Chillwind Camp" },
              { kind = "item", id = 20512, at = "Sanctified Orb" },
              { kind = "item", id = 20505, at = "Chivalrous Signet" },
              { kind = "item", id = 20504, at = "Lightforged Blade" } },
            { { kind = "zone", name = "Blackmaw Hold", at = "Blackmaw Hold" },
              { kind = "currency", id = 3469, amount = 7, at = "(7 Reals" } },
            { { kind = "zone", name = "Blackmaw Hold", at = "Blackmaw Hold" },
              { kind = "item", id = 279892, at = "Wisdom of Ursol" },
              { kind = "item", id = 280073, at = "Burnished Pridescales" },
              { kind = "item", id = 287030, at = "Blackmaw Bindings" } },
            { { kind = "zone", name = "Blackrock Depths", at = "Blackrock Depths" },
              { kind = "zone", name = "Ironforge", at = "Ironforge" },
              { kind = "zone", name = "Morgan's Vigil", at = "Morgan's Vigil" } },
            { { kind = "zone", name = "Blackrock Depths", at = "Blackrock Depths" },
              { kind = "item", id = 12543, at = "Songstone of Ironforge" },
              { kind = "item", id = 11662, at = "Ban'thok Sash" },
              { kind = "item", id = 11815, at = "Hand of Justice" },
              { kind = "item", id = 11623, at = "Spritecaster Cape" },
              { kind = "item", id = 22400, at = "Libram of Truth" } },
            { { kind = "zone", name = "Searing Gorge", at = "Searing Gorge" },
              { kind = "zone", name = "Alterac Valley", at = "Alterac Valley" },
              { kind = "item", id = 19106, at = "Ice Barbed Spear" },
              { kind = "item", id = 19325, at = "Don Julio's Band" },
              { kind = "item", id = 19323, at = "The Unstoppable Force" } },
          } },
        { level = 56, title = "Self-crafted gloves, Dire Maul, Lower Blackrock Spire",
          steps = {
            "Craft Storm Gauntlets at Leatherworking 270 (Pattern from Magnus Frostwake, Western Plaguelands): +1% Hit, +18 Spell Power, +3 Lightning damage per swing.",
            "Dire Maul East (no key): kill Pusillin for the Crescent Key, then Alzzin the Wildshaper for Ring of Demonic Guile (19%).",
            "Dire Maul East: The Light and How To Swing It from a Dusty Tome for Royal Seal of Eldre'Thalas at the Athenaeum.",
            "Lower Blackrock Spire daily (10 Reals): Smolderweb's Eye (Mother Smolderweb, 12%), Heart of Wyrmthalak (Overlord Wyrmthalak, 11%), General Drakkisath's Command, all three Seal of Ascension Gemstones.",
            "Lower Blackrock Spire bridge: Skyshroud Leggings (Omokk, 12.5%) and Pattern: Ironfeather Leggings (Firebrand Invoker, Blackrock Spire).",
            "Join Dire Maul North Tribute groups for Treant's Bane (0.38%), Tarnished Elven Ring, and Gordok's Gauntlets (+14 Crit, +11 SP) from Prince Tortheldrin's chest.",
          },
          groups = {
            "Western Plaguelands",
            "Dire Maul East",
            "Dire Maul East",
            "Lower Blackrock Spire",
            "Lower Blackrock Spire",
            "Dire Maul North",
          },
          refs = {
            { { kind = "item", id = 12632, at = "Storm Gauntlets" },
              { kind = "zone", name = "Western Plaguelands", at = "Western Plaguelands" } },
            { { kind = "zone", name = "Dire Maul East", at = "Dire Maul East" },
              { kind = "item", id = 18249, at = "Crescent Key" },
              { kind = "item", id = 18314, at = "Ring of Demonic Guile" } },
            { { kind = "zone", name = "Dire Maul East", at = "Dire Maul East" },
              { kind = "item", id = 18359, at = "The Light and How To Swing It" } },
            { { kind = "zone", name = "Lower Blackrock Spire", at = "Lower Blackrock Spire" },
              { kind = "currency", id = 3469, amount = 10, at = "(10 Reals" },
              { kind = "item", id = 13213, at = "Smolderweb's Eye" },
              { kind = "item", id = 22321, at = "Heart of Wyrmthalak" },
              { kind = "item", id = 12780, at = "General Drakkisath's Command" } },
            { { kind = "zone", name = "Lower Blackrock Spire", at = "Lower Blackrock Spire" },
              { kind = "item", id = 13170, at = "Skyshroud Leggings" },
              { kind = "item", id = 252895, at = "Pattern: Ironfeather Leggings" } },
            { { kind = "zone", name = "Dire Maul North", at = "Dire Maul North" },
              { kind = "item", id = 18538, at = "Treant's Bane" },
              { kind = "item", id = 18500, at = "Tarnished Elven Ring" },
              { kind = "item", id = 18367, at = "Gordok's Gauntlets" } },
          } },
        { level = "57-58", title = "The Mount Hyjal window - five must-not-miss pickups",
          steps = {
            "Route: Felwood - Timbermaw Hold - Everlook, Winterspring - south through Darkwhisper Gorge.",
            "Sebelia (70.8, 51.4): the three part Hyjal/Everlook mail chain for the 18 slot Hyjal Postal Satchel and the Hyjal Postal Clasp (+5% run/swim speed).",
            "Ketharas (73.2, 81.8) - Tiala Whitemane (68.8, 50.4): Paying Back the Pact and Ve'han's Fall leading into Work Well Done - Ketharas' Linked Belt or Hermit's Pauldron, plus 650 Guardians of Hyjal reputation.",
            "Tiala Whitemane (68.8, 50.6): Return to Jereman - summon him with the Crow Effigy on the Cradle of Tranquility bridge (41.5, 45.3) for Jereman's Bauble.",
            "Tiala Whitemane (68.9, 50.5): Summit Drape as a temporary cloak (+8 Str, +10 Int).",
            "Dala Fairmaw (21.0, 78.6): Deadwood Tribal Beads for a second 18 slot bag (Barkskin Satchel).",
            "Felguard Sentinels and Mazzogore in Hyjal: Recipe: Transmute Legionite; bank the ~100-200g of quest gold toward Tier 0.5.",
          },
          groups = {
            "Felwood",
            "Mount Hyjal",
            "Mount Hyjal",
            "Mount Hyjal",
            "Mount Hyjal",
            "Mount Hyjal",
            "Mount Hyjal",
          },
          refs = {
            { { kind = "zone", name = "Felwood", at = "Felwood" },
              { kind = "zone", name = "Timbermaw Hold", at = "Timbermaw Hold" },
              { kind = "zone", name = "Everlook", at = "Everlook" },
              { kind = "zone", name = "Winterspring", at = "Winterspring" },
              { kind = "zone", name = "Darkwhisper Gorge", at = "Darkwhisper Gorge" } },
            { { kind = "zone", name = "Mount Hyjal", at = "Hyjal", nth = 1 },
              { kind = "item", id = 260307, at = "Hyjal Postal Satchel" } },
            { { kind = "item", id = 275741, at = "Ketharas' Linked Belt" } },
            { { kind = "item", id = 275738, at = "Jereman's Bauble" } },
            { { kind = "item", id = 275668, at = "Summit Drape" } },
            { { kind = "item", id = 263439, at = "Deadwood Tribal Beads" },
              { kind = "item", id = 262801, at = "(Barkskin Satchel)" } },
            { { kind = "zone", name = "Mount Hyjal", at = "Hyjal" },
              { kind = "item", id = 284871, at = "Recipe: Transmute Legionite" } },
          } },
        { level = "58-59", title = "Tier 0.5 ignition, endgame dungeons, profession blueprints",
          steps = {
            "Keep the Argent Dawn Commission equipped inside Stratholme and Scholomance for Argent Dawn Honored before Tier 0.5 stage 4.",
            "Tier 0.5 stage 1: 15 Winterspring Blood Samples and 20g to Deliana (43.6, 52.0) for Radiant Soulforge Bracers.",
            "Tier 0.5 stage 2: BoE Lightforge Belt and Lightforge Gauntlets on Just Compensation for Radiant Soulforge Belt and Soulforge Gauntlets (activates the 3 piece 8 MP5 bonus).",
            "Scholomance daily (13 Reals): Barovian Family Sword (Jandice, 8.9%), Don Mauricio's Band of Domination (Gandling, 12%), Lightforge Helm, Blueprint: Sewing Machine (Vectus, ~4%), Blueprint: Alchemy Laboratory and Recipe: Flask of Supreme Power (Ras Frostwhisper, 4.5%).",
            "Stratholme: Orthas' paladin chain for Hammer of the Fallen Thane; In Dreams chain for Mark of Fordring or Shroud of the Exile; Blood of the Martyr (The Medallion of Faith - Aurius' Reckoning, +10 Int / +12 SP ring).",
            "Stratholme Living: Nacreous Shell Necklace (Cannon Master Willey, 23%), Mask of the Unforgiven (20%), Hammer of the Grand Crusader (Balnazzar, 21%), Lightforge Boots (Dathrohan, ~20%).",
            "Stratholme Undead: Baron Rivendare for Lightforge Legplates (~10%); finish the 45 minute timed Baron run (Dead Man's Plea).",
            "Shaper's Terrace (6 Reals, ~35,300 quest XP): Mapping the Way Forward (Curator Thorius, Ironforge) and Panic at the Digsite - Faintly Glowing Orb, Regal Direhorn Drape, Legplates of Reinforced Crystal, Hammer of Thundering Hooves, Pattern: Blue Dragonscale Helm.",
            "Craft Pristine Scorpid Leggings or Ironfeather Leggings at Leatherworking 300 once you have the Sewing Machine blueprint.",
          },
          groups = {
            "Stratholme",
            "Winterspring",
            false,                  -- the Tier 0.5 hand-ins name no place
            "Scholomance",
            "Stratholme",
            "Stratholme",
            "Stratholme",
            "Shaper's Terrace",
            false,                  -- a crafting step, no place named
          },
          refs = {
            { { kind = "item", id = 12846, at = "Argent Dawn Commission" },
              { kind = "zone", name = "Stratholme", at = "Stratholme" },
              { kind = "zone", name = "Scholomance", at = "Scholomance" } },
            { { kind = "zone", name = "Winterspring", at = "Winterspring" },
              { kind = "item", id = 226970, at = "Radiant Soulforge Bracers" } },
            { { kind = "item", id = 16723, at = "Lightforge Belt" },
              { kind = "item", id = 16724, at = "Lightforge Gauntlets" },
              { kind = "item", id = 226971, at = "Radiant Soulforge Belt" },
              { kind = "item", id = 226975, at = "Soulforge Gauntlets" } },
            { { kind = "zone", name = "Scholomance", at = "Scholomance" },
              { kind = "currency", id = 3469, amount = 13, at = "(13 Reals" },
              { kind = "item", id = 14541, at = "Barovian Family Sword" },
              { kind = "item", id = 22433, at = "Don Mauricio's Band of Domination" },
              { kind = "item", id = 16727, at = "Lightforge Helm" },
              { kind = "item", id = 273121, at = "Blueprint: Sewing Machine" },
              { kind = "item", id = 273112, at = "Blueprint: Alchemy Laboratory" },
              { kind = "item", id = 13521, at = "Recipe: Flask of Supreme Power" } },
            { { kind = "zone", name = "Stratholme", at = "Stratholme" },
              { kind = "item", id = 227935, at = "Hammer of the Fallen Thane" },
              { kind = "item", id = 15411, at = "Mark of Fordring" },
              { kind = "item", id = 15421, at = "Shroud of the Exile" },
              { kind = "item", id = 17045, at = "Blood of the Martyr" },
              { kind = "item", id = 12845, at = "Medallion of Faith" } },
            { { kind = "zone", name = "Stratholme", at = "Stratholme" },
              { kind = "item", id = 22403, at = "Nacreous Shell Necklace" },
              { kind = "item", id = 13404, at = "Mask of the Unforgiven" },
              { kind = "item", id = 18717, at = "Hammer of the Grand Crusader" },
              { kind = "item", id = 16725, at = "Lightforge Boots" } },
            { { kind = "zone", name = "Stratholme", at = "Stratholme" },
              { kind = "item", id = 16728, at = "Lightforge Legplates" } },
            { { kind = "zone", name = "Shaper's Terrace", at = "Shaper's Terrace" },
              { kind = "currency", id = 3469, amount = 6, at = "(6 Reals" },
              { kind = "zone", name = "Ironforge", at = "Ironforge" },
              { kind = "item", id = 279912, at = "Faintly Glowing Orb" },
              { kind = "item", id = 280045, at = "Regal Direhorn Drape" },
              { kind = "item", id = 280024, at = "Legplates of Reinforced Crystal" },
              { kind = "item", id = 280018, at = "Hammer of Thundering Hooves" },
              { kind = "item", id = 252938, at = "Pattern: Blue Dragonscale Helm" } },
            { { kind = "item", id = 252606, at = "Pristine Scorpid Leggings" },
              { kind = "item", id = 252486, at = "Ironfeather Leggings" } },
          } },
        { level = "59-60", title = "Upper Blackrock Spire, finishing Tier 0.5, raid launch",
          steps = {
            "Upper Blackrock Spire daily (6 Reals, needs one key holder with the Seal of Ascension): General Drakkisath for Blood of the Black Dragon Champion and the Drakefire Amulet (Haleh, Winterspring).",
            "Finish General Drakkisath's Demise: Blackhand's Breadth or Eye of the Beast.",
            "Upper Blackrock Spire also: Lightforge Spaulders (The Beast, ~17%), Lightforge Breastplate (Drakkisath, ~10%), Battleborn Armbraces (Rend, 16%), Draconic Infused Emblem (Drakkisath, 7.5%), Briarwood Reed (Jed Runewatcher, 30%).",
            "Tier 0.5 materials (Blackrock Depths and the Ethereal arenas): 3 Dark Iron Bars, 20 Enchanted Leather, 3 Mooncloth, 4 Cured Rugged Hides; Falrin Treeshaper in the Dire Maul Library, 25 Ogre Warbeads, 1 Jeering Spectre's Essence, 4 Dark Runes, 8 Large Brilliant Shards, defeat Theldren in BRD Arena 2.",
            "Tier 0.5 stage 3: Lightforge Boots, Legs and Shoulders to Deliana for Radiant Soulforge Spaulders, Warboots and Legplates (activates the 4 piece +65 Spell Power proc).",
            "Three Kings of Flame and summon Kormok in Scholomance (Hammer of Divine Might, Blade of Necromancy) and Mor Grayhoof; 20 Bloodkelp on Alcaz Island, 40 Blackrock Bracers plus 1 Flask of Supreme Power, defeat Lord Valthalak (Rune Band of Wizardry).",
            "Tier 0.5 stage 4: Lightforge Helm and Chest to Deliana for Radiant Soulforge Breastplate and Soulforge Helm or Greathelm, earning +1 Legacy Point.",
            "Level 60 ding checklist: spend 200+ Reals at Pix Xizzix on Arcanoweave Cloak (75), Channeler's Ring (75) and Libram of Law (50); take his weekly In Demand satchel.",
            "Respec to 21/0/30 with 31/11/9 on the second spec and audit the 8% unified Hit cap.",
            "Finish the affordable enchants: Mystic Rugged Armor Kit on feet, legs and any unenchanted hands or chest, Enchant Necklace - Spell Power, Enchant 2H Weapon - Spellblasting.",
            "Lord Grayson Shadowbreaker's Epic Charger chain in Stormwind Cathedral (~350g plus mats) unlocks Journeyman Riding.",
          },
          groups = {
            "Upper Blackrock Spire",
            "Upper Blackrock Spire",
            "Upper Blackrock Spire",
            "Blackrock Depths",
            false,                  -- the Tier 0.5 hand-in names no place
            "Scholomance",
            false,                  -- the Tier 0.5 hand-in names no place
            false,                  -- Pix Xizzix is named, Booty Bay is not
            false,
            false,
            "Stormwind",
          },
          refs = {
            { { kind = "zone", name = "Upper Blackrock Spire", at = "Upper Blackrock Spire" },
              { kind = "currency", id = 3469, amount = 6, at = "(6 Reals" },
              { kind = "item", id = 12344, at = "Seal of Ascension" },
              { kind = "item", id = 16663, at = "Blood of the Black Dragon Champion" },
              { kind = "item", id = 16309, at = "Drakefire Amulet" },
              { kind = "zone", name = "Winterspring", at = "Winterspring" } },
            { { kind = "item", id = 13965, at = "Blackhand's Breadth" },
              { kind = "item", id = 13968, at = "Eye of the Beast" } },
            { { kind = "zone", name = "Upper Blackrock Spire", at = "Upper Blackrock Spire" },
              { kind = "item", id = 16729, at = "Lightforge Spaulders" },
              { kind = "item", id = 16726, at = "Lightforge Breastplate" },
              { kind = "item", id = 12936, at = "Battleborn Armbraces" },
              { kind = "item", id = 22268, at = "Draconic Infused Emblem" },
              { kind = "item", id = 12930, at = "Briarwood Reed" } },
            { { kind = "zone", name = "Blackrock Depths", at = "(Blackrock Depths" },
              { kind = "item", id = 11371, at = "Dark Iron Bars" },
              { kind = "item", id = 12810, at = "Enchanted Leather" },
              { kind = "item", id = 14342, at = "Mooncloth" },
              { kind = "item", id = 15407, at = "Cured Rugged Hides" },
              { kind = "zone", name = "Dire Maul", at = "Dire Maul" },
              { kind = "item", id = 21982, at = "Ogre Warbeads" },
              { kind = "item", id = 22224, at = "Jeering Spectre's Essence" },
              { kind = "item", id = 20520, at = "Dark Runes" },
              { kind = "item", id = 14344, at = "Large Brilliant Shards" } },
            { { kind = "item", id = 16725, at = "Lightforge Boots" },
              { kind = "item", id = 226969, at = "Radiant Soulforge Spaulders" },
              { kind = "item", id = 226974, at = "Warboots" },
              { kind = "item", id = 226972, at = "Legplates" } },
            { { kind = "zone", name = "Scholomance", at = "Scholomance" },
              { kind = "item", id = 22333, at = "(Hammer of Divine Might" },
              { kind = "item", id = 22332, at = "Blade of Necromancy" },
              { kind = "zone", name = "Alcaz Island", at = "Alcaz Island" },
              { kind = "item", id = 13512, at = "Flask of Supreme Power" },
              { kind = "item", id = 22339, at = "(Rune Band of Wizardry)" } },
            { { kind = "item", id = 16727, at = "Lightforge Helm" },
              { kind = "item", id = 16726, at = "Chest" },
              { kind = "item", id = 226973, at = "Radiant Soulforge Breastplate" },
              { kind = "item", id = 226976, at = "Soulforge Helm" },
              { kind = "item", id = 226997, at = "Greathelm" } },
            { { kind = "currency", id = 3469, amount = "200+", at = "200+ Reals" },
              { kind = "item", id = 272411, at = "Arcanoweave Cloak" },
              { kind = "item", id = 272406, at = "Channeler's Ring" },
              { kind = "item", id = 272435, at = "Libram of Law" } },
            { },
            { { kind = "item", id = 252487, at = "Mystic Rugged Armor Kit" } },
            { { kind = "zone", name = "Stormwind", at = "Stormwind" } },
          } },
    },

    ---------------------------------------------------------------- professions
    professions = {
        timers = {
            { name = "Salt Shaker - Refined Deeprock Salt", hours = 71,
              refs = { { kind = "item", id = 15846, at = "Salt Shaker" },
                       { kind = "item", id = 15409, at = "Refined Deeprock Salt" } },
              note = "Leatherworking 250. Buy a Salt Shaker on the AH (~3-4g) and use cheap Deeprock Salt.",
              crafts = { { name = "Refined Deeprock Salt", out = 15409, reagents = { { 8150, 1 } } } } },
            { name = "Transmute: Arcanite / Legionite", hours = 47,
              refs = { },
              crafts = { { name = "Arcanite", out = 12360, reagents = { { 12359, 1 }, { 12363, 1 } } },
                         -- Forever recipe (ids as Forever Guide lists them): 251291 + 248819 -> 251290
                         { name = "Legionite", out = 251290, reagents = { { 251291, 1 }, { 248819, 1 } } } },
              note = "Alchemy 275. Arcanite and Legionite share the cooldown - craft whichever has the better spread that day." },
        },
        crafts = {
            "Mystic Rugged Armor Kit (Leatherworking 235, pattern costs 90 Merchant's Favor at Honored with the Azeroth Commerce Authority, Daniel Stitchsong, Redridge 11, 72) - sells ~370 units a day; also your own +6 Spell Power chest/leg/hand enchant.",
            "Wild Leather Armor Kit (Leatherworking 300, +2g 55s a unit, 218 a day) if you get the pattern.",
            "Warbear Woolies (Leatherworking 260, Timbermaw Friendly, +4g 90s) and Storm Gauntlets (Leatherworking 270, +7g 61s - your own BiS gloves).",
            "Blue Dragonscale Helm (Leatherworking 300, +82g 89s a unit, 5 a day) - pattern drops in Shaper's Terrace.",
            "Levelling route under Leatherworking 300: Cured Rugged Hide (225-233), Rugged Armor Kit (233-238), Forceful Rugged Armor Kit (238-243), Wicked Leather Gauntlets (243-258), Frostsaber Boots from Qia in Winterspring (258-280).",
        },
        notes = {
            "Automatic detection is not available: neither the Salt Shaker nor " ..
            "the Arcanite / Legionite transmute has a published spell id on this " ..
            "client, so both countdowns are manual. Start them when you use the " ..
            "item and reset them if the craft fails.",
            "Live professions have no passive combat perks: Alchemy does not grant Mixology and standard Healing Potions moved to First Aid.",
            "December 11 cut herb costs and doubled stat elixirs to 1 hour, which compressed flask and elixir prices - check live spreads before buying raw materials.",
            "Selling Refined Deeprock Salt usually beats converting it into Cured Rugged Hide (-24c margin) unless you need four hides for Tier 0.5 stage 3 and your leatherworking legs.",
            "Keep a 220g+ reserve for Tier 0.5 quest fees and materials, and about 350g for the Alliance Epic Charger chain.",
        },
    },

    --------------------------------------------------------------------- raids
    raids = {
        { name = "Barrow Deeps", size = "10 player",
          items = { "No attunement - walk straight in",
                    "Clear trash to Friendly to start the scaling Initiate's Signet of Brilliance ring",
                    "Natural Accuracy / Natural Aggression flasks work here (+2% Hit or Crit)" } },
        { name = "Hyjal Summit", size = "20 player",
          items = { "No attunement",
                    "Bosses award Guardians of Hyjal reputation toward Revered's Rousing Seed Pod",
                    "Natural Accuracy / Natural Aggression flasks work here too" } },
        { name = "Onyxia's Lair", size = "40 player",
          items = { "Carry your Drakefire Amulet",
                    "Rank 3 Fire Resistance Aura",
                    "Greater Fire Protection Potions",
                    "Full non-overriding consumable stack" },
          -- parallel to `items`; only the lines whose item id this file already
          -- publishes carry a reference, so nothing here is a guess.
          itemRefs = {
            [1] = { { kind = "item", id = 16309, at = "Drakefire Amulet" } },
          } },
    },

    ------------------------------------------------------------------ tier 0.5
    tier = {
        note = "Always pick the Radiant (Retribution/damage) box at each Tier 0.5 exchange - " ..
               "never the healing (Merciful) or tank (Divine Will) boxes.",
        pieces = {
            { name = "Radiant Soulforge Bracers",    id = 226970 },
            { name = "Radiant Soulforge Belt",        id = 226971 },
            { name = "Radiant Soulforge Spaulders",   id = 226969 },
            { name = "Radiant Soulforge Warboots",    id = 226974 },
            { name = "Radiant Soulforge Gauntlets",   id = 226975 },
            { name = "Radiant Soulforge Legplates",   id = 226972 },
            { name = "Radiant Soulforge Breastplate", id = 226973 },
            { name = "Soulforge Helm",                 id = 226976 },
            { name = "Soulforge Greathelm",            id = 226997, alt = "helm" },
        },
        bonuses = {
            "3 pieces: 8 MP5",
            "4 pieces: a melee-hit and spellcast proc for +65 Spell Power for 10 seconds",
            "6 pieces: a flat +23 Spell Power",
        },
        stages = {
            { stage = 1, item = "Radiant Soulforge Bracers", where = "An Earnest Proposition - 15 Winterspring Blood Samples and 20g to Deliana (Ironforge 43.6, 52.0)",
              refs = { { kind = "item", id = 226970, at = "Radiant Soulforge Bracers" } } },
            { stage = 2, item = "Radiant Soulforge Belt and Gauntlets", where = "Just Compensation - BoE Lightforge Belt and Lightforge Gauntlets",
              refs = { { kind = "item", id = 226971, at = "Radiant Soulforge Belt" },
                       { kind = "item", id = 226975, at = "Gauntlets" } } },
            { stage = 3, item = "Radiant Soulforge Spaulders, Warboots and Legplates", where = "Anthion's Parting Words - Lightforge Boots, Legs and Shoulders to Deliana; the Legplates also need Falrin Treeshaper in the Dire Maul Library",
              refs = { { kind = "item", id = 226969, at = "Radiant Soulforge Spaulders" },
                       { kind = "item", id = 226974, at = "Warboots" },
                       { kind = "item", id = 226972, at = "Legplates" } } },
            { stage = 4, item = "Radiant Soulforge Breastplate, Soulforge Helm or Greathelm", where = "Saving the Best for Last - Deliana",
              refs = { { kind = "item", id = 226973, at = "Radiant Soulforge Breastplate" },
                       { kind = "item", id = 226976, at = "Soulforge Helm" },
                       { kind = "item", id = 226997, at = "Greathelm" } } },
        },
    },

    -------------------------------------------------------------------- dailies
    -- Every eligible endgame dungeon boss awards its Tarnished Undermine Reals
    -- once per day; instance resets do not refresh the daily drop.
    dailies = {
        { place = "Scholomance",           reals = 13,   perHour = 11 },
        { place = "Stratholme Living",     reals = 8,    perHour = 11 },
        { place = "Lower Blackrock Spire", reals = 10,   perHour = 9 },
        { place = "Upper Blackrock Spire", reals = 6,    perHour = 9 },
        { place = "Stratholme Undead",     reals = 7,    perHour = 8 },
        { place = "Blackmaw Hold",         reals = 7,    perHour = 7 },
        { place = "Shaper's Terrace",      reals = 6,    perHour = 7 },
        { place = "Dire Maul East",        reals = "3-5", perHour = 7 },
        { place = "Sunken Temple",         reals = 6,    perHour = 5 },
        { place = "Dire Maul West",        reals = "3-5", perHour = 5 },
        { place = "Dire Maul North",       reals = "3-5", perHour = 4 },
        { place = "Blackrock Depths",      reals = "11+",  perHour = "route dependent" },
    },

    -- The level 60 to-do list: the endgame checklist the document's last
    -- roadmap step describes.
    ding = {
        "Spend 200+ Reals at Pix Xizzix on the Arcanoweave Cloak (75), the Channeler's Ring (75) and the Libram of Law (50).",
        "Take Pix Xizzix's weekly In Demand satchel.",
        "Respec to 21/0/30, with 31/11/9 on the second spec, and audit the 8% unified hit cap.",
        "Finish the affordable enchants: Mystic Rugged Armor Kit on feet, legs and any unenchanted hands or chest, Enchant Necklace - Spell Power, Enchant 2H Weapon - Spellblasting.",
        "Lord Grayson Shadowbreaker's Epic Charger chain in Stormwind Cathedral (~350g plus the mats) unlocks Journeyman Riding.",
        "Keep a 220g+ reserve for the Tier 0.5 quest fees and materials.",
    },

    -- parallel to `ding`; every id below is already published by this file
    -- (the roadmap refs and tier.pieces), so nothing here is a guess.
    dingRefs = {
        { { kind = "currency", id = 3469, amount = "200+", at = "200+ Reals" },
          { kind = "item", id = 272411, at = "Arcanoweave Cloak" },
          { kind = "item", id = 272406, at = "Channeler's Ring" },
          { kind = "item", id = 272435, at = "Libram of Law" } },
        nil,
        nil,
        { { kind = "item", id = 252487, at = "Mystic Rugged Armor Kit" } },
        { { kind = "zone", name = "Stormwind", at = "Stormwind" } },
        nil,
    },

    ------------------------------------------------------------------ reminders
    reminders = {
        "One daily clear of each dungeon beats chaining resets: Reals are once per day.",
        "World buffs are removed automatically when you enter a raid instance.",
        "The December 7 hotfix binds boss loot on pickup to players present at the kill.",
        "The Cozy Sleeping Bag (+3% XP) and the Leatherworking camp objects (up to 5% of a level in Rested XP) stretch every clear.",
    },
}

-- Published on the addon namespace for Guide.lua (same pattern as
-- consumables-data.lua): the file is loaded by the client through the TOC, so
-- this is how the data reaches the module.
local ADDON_NAME, ns = ...
if type(ns) == "table" then ns.GuideData = DATA end

return DATA
