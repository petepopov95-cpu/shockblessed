-------------------------------------------------------------------------------
-- Shockblessed -- GoldData.lua
--
-- Gold "modules": each one is a plan you can follow. Where to go (map pins
-- you can click), what to kill and how, what drops, and what to do with
-- each item. Fit for Kaladin: level 58-60 Shockadin, Alchemy 300,
-- Leatherworking 250, no gathering profession. Researched 2026-12-19.
--
--   gph     { low, typical, high } gold per hour: the figure the page shows
--   basis   what that figure is: "measured" (somebody timed it and published
--           the number), "reported" (a guide's claim, not timed for this
--           character) or "estimate" (our own guess). Shown on the tile.
--   cited   { low, typical, high } the source's own figure when it differs
--           from gph, with citedBy = who said it. Both are shown, apart.
--   iconItem  an item id: its icon is asked from the client, so it cannot
--           be a wrong texture name. icon is the fallback.
--   craft   { name, out = item id, reagents = { { id, count }, ... } }: the
--           profit is computed from live auction prices
--   kind    "solo" | "group" | "cooldown" | "craft" | "locked"
--   pins    { label, zone, map (uiMapID guess, checked by name), x, y }
--   steps   what to do, in order
--   loot    { id, name, what = "ah" | "vendor" | "keep" | "learn", note }
--   by      where the number comes from, with its date
-------------------------------------------------------------------------------
local _, ns = ...

local G = {}
ns.GoldData = G

G.updated = "2026-12-21"
-- gold = the fallback price, used only while no auction price is known
G.goal = { name = "Blade of Hanna", id = 2801, gold = 600, equip = 16, priced = "21 Dec 2026",
    note = "Needs level 59. Listings have run 600 to 800g." }

-------------------------------------------------------------------------------
-- One price path. Copper, who said it, and how old it is in seconds.
-- The data module's FG.Quote when it is there, else Forever Guide's last
-- scan, else Auctionator (whose age comes in whole days).
-------------------------------------------------------------------------------
local SOURCE_WORDS = { fg = "Forever Guide", auctionator = "Auctionator" }

function G.Quote(id)
    local FG = ns.FG
    if not (id and FG) then return nil end
    if type(FG.Quote) == "function" then
        local ok, copper, source, age = pcall(FG.Quote, id)
        if ok and type(copper) == "number" and copper > 0 then return copper, source, age end
        if ok then return nil end
    end
    if type(FG.Value) ~= "function" then return nil end
    local ok, copper, source, info = pcall(FG.Value, id)
    if not ok or type(copper) ~= "number" then return nil end
    local age = type(info) == "table" and info.age or nil
    if source == "auctionator" then
        local A = rawget(_G, "Auctionator")
        local api = type(A) == "table" and type(A.API) == "table" and A.API.v1
        if type(api) == "table" and type(api.GetAuctionAgeByItemID) == "function" then
            local ok2, days = pcall(api.GetAuctionAgeByItemID, "Shockblessed", id)
            if ok2 and type(days) == "number" then age = days * 86400 end
        end
    end
    return copper, source, age
end

-- "Auctionator, 2 days old"
function G.QuoteText(source, age)
    local who = SOURCE_WORDS[source or ""] or (type(source) == "string" and source ~= "" and source) or "auction data"
    local old
    if type(age) ~= "number" then old = "age unknown"
    elseif source == "auctionator" then         -- it only knows whole days
        local d = math.floor(age / 86400)
        old = d == 0 and "seen today" or (d == 1 and "1 day old" or (d .. " days old"))
    elseif age < 3600 then old = "under an hour old"
    elseif age < 2 * 86400 then
        local h = math.floor(age / 3600)
        old = h == 1 and "1 hour old" or (h .. " hours old")
    else old = math.floor(age / 86400) .. " days old" end
    return who .. ", " .. old
end

-- What you save for: your own goal (saved per character) or the one above.
-- The amount follows the live auction price unless you typed one by hand:
--   live    true when gold is the live quote
--   quote   { copper, source, age } whenever a price is known
--   typed   true when the amount is your own figure
function G.Goal()
    local db = ns.cdb or {}
    local own = db.goldGoalItem
    local goal
    if own then
        goal = { name = own.name, id = own.id, gold = db.goldGoal or G.goal.gold, own = true }
    else
        goal = { name = G.goal.name, id = G.goal.id, equip = G.goal.equip, note = G.goal.note,
            priced = G.goal.priced, gold = db.goldGoal or G.goal.gold }
    end
    -- a saved amount without the "follow the auction" mark was typed by hand
    goal.typed = db.goldGoal ~= nil and not db.goldGoalLive
    local copper, source, age = G.Quote(goal.id)
    if copper then
        goal.quote = { copper = copper, source = source, age = age }
        if not goal.typed then
            goal.gold = math.max(1, math.ceil(copper / 10000))
            goal.live = true
        end
    end
    return goal
end

-------------------------------------------------------------------------------
-- Your own farm log. "Start this farm" notes the time and your gold, "Stop"
-- closes the entry. After an hour of entries for one farm, its rate is the
-- median of your own sessions instead of anybody's claim.
--   ns.cdb.farmLog = { open = { key, t0, g0, seen, g }, [1..200] = { key, t0, t1, g0, g1 } }
-- Money is in copper, times are time() so a reload keeps the session.
-------------------------------------------------------------------------------
local LOG_CAP = 200
local MIN_SESSION = 300        -- shorter sessions say nothing about a rate

local function Log()
    local db = ns.cdb
    if not db then return nil end
    if type(db.farmLog) ~= "table" then db.farmLog = {} end
    return db.farmLog
end

local function Copper()
    local ok, v = pcall(GetMoney)
    v = ok and ns.Plain(v) or nil
    return type(v) == "number" and v or nil
end

function G.FarmOpen()
    local log = Log()
    return log and type(log.open) == "table" and log.open or nil
end

-- at = when it ended and gold = what you had then; both default to now
function G.FarmStop(at, gold)
    local log = Log()
    local o = log and log.open
    if type(o) ~= "table" then return nil end
    log.open = nil
    local t1, g1 = at or time(), gold or Copper()
    if not (type(o.t0) == "number" and type(o.g0) == "number" and g1) or t1 - o.t0 < 60 then return nil end
    local entry = { key = o.key, t0 = o.t0, t1 = t1, g0 = o.g0, g1 = g1 }
    log[#log + 1] = entry
    while #log > LOG_CAP do table.remove(log, 1) end
    return entry
end

function G.FarmStart(key)
    local log = Log()
    local gold = Copper()
    if not (log and key and gold) then return false end
    if log.open then G.FarmStop() end
    log.open = { key = key, t0 = time(), g0 = gold, seen = time(), g = gold }
    return true
end

-- keeps "last seen" fresh, so a session left open over a logout can be
-- closed at the moment you were last there
function G.FarmTouch()
    local o = G.FarmOpen()
    if not o then return end
    o.seen, o.g = time(), Copper() or o.g
end

-- a session still open at login ended when you were last seen
function G.FarmCloseStale()
    local o = G.FarmOpen()
    if o then return G.FarmStop(o.seen or o.t0, o.g or o.g0) end
end

-- your median gold per hour on a farm, the hours behind it and the number
-- of sessions; nil rate until there is an hour of your own data
function G.OwnRate(key)
    local log = Log()
    if not (log and key) then return nil, 0, 0 end
    local rates, seconds = {}, 0
    for _, e in ipairs(log) do
        if type(e) == "table" and e.key == key and type(e.t0) == "number" and type(e.t1) == "number"
            and type(e.g0) == "number" and type(e.g1) == "number" then
            local span = e.t1 - e.t0
            if span >= MIN_SESSION then
                seconds = seconds + span
                rates[#rates + 1] = (e.g1 - e.g0) / 10000 / (span / 3600)
            end
        end
    end
    local hours = seconds / 3600
    if hours < 1 or #rates == 0 then return nil, hours, #rates end
    table.sort(rates)
    local n = #rates
    local median = n % 2 == 1 and rates[(n + 1) / 2] or (rates[n / 2] + rates[n / 2 + 1]) / 2
    return median, hours, n
end

G.BASIS = {
    measured = "measured",
    reported = "reported",
    estimate = "estimate",
    own      = "your own rate",
}

-- The rate a module is shown and counted with: gold per hour, the word for
-- what kind of number it is, and the key of that word.
function G.Rate(m)
    if not m then return nil end
    local own = G.OwnRate(m.key)
    if own and own > 0 then return own, G.BASIS.own, "own" end
    if m.gph then return m.gph[2], G.BASIS[m.basis or "estimate"] or G.BASIS.estimate, m.basis or "estimate" end
    return nil
end

-- what each loot action means, shown as a coloured tag on the item
G.actions = {
    ah     = { label = "Sell on AH",  color = "good" },
    vendor = { label = "Vendor",      color = "text2" },
    keep   = { label = "Keep / use",  color = "gold" },
    learn  = { label = "Learn or sell", color = "clayL" },
}

G.modules = {
    {
        key = "zulmashar", name = "Zul'Mashar trolls", icon = "INV_Misc_Idol_03", iconItem = 12804,
        zone = "Eastern Plaguelands", kind = "solo", level = "57-59 mobs",
        gph = { 35, 42, 50 }, best = true, basis = "estimate",
        cited = { 50, 94, 150 }, citedBy = "ConquestCapped, 17 Dec 2026",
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
        key = "strat", name = "Stratholme Live", icon = "Spell_Holy_SealOfRighteousness", iconItem = 12811,
        zone = "Eastern Plaguelands", kind = "group", level = "58-60, group",
        gph = { 30, 45, 60 }, basis = "estimate",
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
        by = "timesaver.gg item prices, 13 Nov 2026. It gives no gold per hour: the range is our estimate",
    },
    {
        key = "scholo", name = "Scholomance jackpot", icon = "INV_Potion_41", iconItem = 13512,
        zone = "Western Plaguelands", kind = "group", level = "58-60, group",
        gph = { 30, 45, 60 }, basis = "estimate",
        pitch = "Swingy: most runs pay little. The Flask recipe is about a 1 in 22 drop from one boss, and the whole group rolls for it.",
        pins = { { "Caer Darrow entrance", "Western Plaguelands", 1422, 69.7, 73.2 } },
        steps = {
            "Needs the Skeleton Key quest line (or a group member with it).",
            "Kill Ras Frostwhisper: the Flask recipe is his drop, about 4.5% a kill (Wowhead). At about 300g that is worth roughly 13g a run before the roll.",
            "You have Alchemy 300: learn it only if you'll craft flasks every week, else sell it.",
        },
        loot = {
            { id = 13521, name = "Recipe: Flask of Supreme Power", what = "learn", note = "About 300g on EU (13 Nov), half the Blade's price. Sell it, or learn it and sell flasks." },
            { id = 13512, name = "Flask of Supreme Power", what = "ah", note = "What the recipe makes: raiders pay well before resets." },
            { id = 14047, name = "Runecloth", what = "ah", note = "Filler." },
        },
        by = "timesaver.gg item prices, 13 Nov 2026. It gives no gold per hour: the range is our estimate. Recipe drop: Wowhead, Ras Frostwhisper 4.56%",
    },
    {
        key = "water", name = "Plague water elementals", icon = "Spell_Frost_SummonWaterElemental", iconItem = 7080,
        zone = "Eastern Plaguelands", kind = "solo", level = "55-58 mobs",
        gph = { 20, 35, 50 }, basis = "reported",
        pitch = "Quiet and easy. Good when Zul'Mashar is crowded.",
        pins = {
            { "Infectis Scar", "Eastern Plaguelands", 1423, 51.0, 50.0 },
            { "Pestilent Scar", "Eastern Plaguelands", 1423, 71.0, 34.0 },
        },
        steps = {
            "Kill Blighted Surges and Plague Monstrosities along the scars.",
            "Big HP, little damage: Holy Shock and Seal of Righteousness only.",
        },
        loot = {
            { id = 7080, name = "Essence of Water", what = "ah", note = "Fire resist and flask crafters buy it." },
            { id = 7079, name = "Globe of Water", what = "ah", note = "Sell as it is: it cannot be combined." },
            { id = 7070, name = "Elemental Water", what = "ah", note = "Small, but it stacks up." },
        },
        by = "rankedboost / timesaver.gg Forever guides, Dec 2026 (20-50 g/h)",
    },
    {
        key = "zulfarrak", name = "Zul'Farrak boss rush", icon = "INV_Misc_Head_Troll_01",
        zone = "Tanaris", kind = "solo", level = "44-48 dungeon, solo",
        gph = { 35, 42, 50 }, basis = "estimate",
        cited = { 55, 75 }, citedBy = "Protection paladins, gold research of 21 Dec 2026",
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
        key = "air", name = "Dust Stormers", icon = "Spell_Nature_Cyclone", iconItem = 7082,
        zone = "Silithus", kind = "solo", level = "55-57 mobs",
        gph = { 10, 13, 20 }, basis = "measured",
        pitch = "Easy kills, but slow money: measured at only ~13 g/h.",
        pins = { { "Western storms", "Silithus", 1451, 26.0, 18.5 } },
        steps = {
            "Circle the north-west between 20,21 and 32,16.",
            "Only worth it on raid nights when Essence of Air spikes.",
        },
        loot = {
            { id = 7082, name = "Essence of Air", what = "ah", note = "Sell on raid nights." },
            { id = 7069, name = "Elemental Air", what = "ah", note = "Small." },
            { id = 7081, name = "Breath of Wind", what = "ah", note = "Small. Sell as it is: it cannot be combined." },
        },
        by = "ConquestCapped measured ~13 g/h (Dec 2026); older guides claimed 60-90",
    },
    {
        key = "arcanite", name = "Arcanite transmute", icon = "INV_Misc_StoneTablet_05", iconItem = 12360,
        zone = "Anywhere", kind = "cooldown", level = "Alchemy 275",
        -- perUse is the dated fallback, shown only while no live price is known
        gph = nil, perUse = "+10g a cast on 21 Dec prices (crystal 13g + thorium, bar 24g 45s)", every = 47, timer = "Transmute: Arcanite / Legionite",
        pitch = "A small profit every two days. Cast it before every farm.",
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
        key = "salt", name = "Salt Shaker", icon = "INV_Egg_05", iconItem = 15846,
        zone = "Anywhere", kind = "cooldown", level = "Leatherworking 250",
        gph = nil, perUse = "+12g 60s per use on 21 Dec prices (salt sold raw at 13g 30s)", every = 71, timer = "Salt Shaker - Refined Deeprock Salt",
        pitch = "Only if you own a Salt Shaker (an Engineering craft: buy one).",
        steps = {
            "Check Refined Deeprock Salt price first.",
            "Buy Deeprock Salt, use the Shaker, sell the refined salt raw. Curing hides with it loses money.",
        },
        loot = {
            { id = 8150, name = "Deeprock Salt", what = "keep", note = "Reagent." },
            { id = 15409, name = "Refined Deeprock Salt", what = "ah", note = "Leatherworkers buy it for cured hides." },
        },
        by = "wowforever.vi.ki gold guide, Nov 2026",
    },
    {
        key = "armorkit", name = "Mystic Rugged Armor Kits", icon = "INV_Misc_ArmorKit_09", iconItem = 252487,
        zone = "Your bags", kind = "craft", level = "Leatherworking 235",
        gph = nil, perUse = "Sold for 6g 68s on 21 Dec (337 listed). The reagent cost was not checked then",
        -- reagents from the recipe's Wowhead tooltip (spell 1254966), 22 Dec 2026
        craft = { name = "Mystic Rugged Armor Kit", out = 252487,
            reagents = { { 15564, 1 }, { 11176, 2 }, { 13444, 2 }, { 249429, 1 }, { 248824, 1 } } },
        pitch = "Your Leatherworking makes something people buy every day. Whether it pays depends on five reagents, so the profit is worked out from today's prices.",
        pins = { { "Daniel Stitchsong (pattern)", "Redridge Mountains", 1433, 11.0, 72.0 } },
        steps = {
            "Pattern: 90 Merchant's Favor at Honored with the Azeroth Commerce Authority.",
            "One kit takes a Rugged Armor Kit, 2 Dream Dust, 2 Major Mana Potions, a Pristine Scale and a Fel Hide.",
            "Craft a batch only when the profit line above is positive. List 5 to 10 at a time.",
            "It is also your own +6 Spell Power chest/leg/hand enchant.",
        },
        loot = {
            { id = 252487, name = "Mystic Rugged Armor Kit", what = "ah", note = "List small batches; undercut gently." },
            { id = 15564, name = "Rugged Armor Kit", what = "keep", note = "Reagent: one a kit." },
            { id = 11176, name = "Dream Dust", what = "keep", note = "Reagent: two a kit." },
            { id = 13444, name = "Major Mana Potion", what = "keep", note = "Reagent: two a kit. Your Alchemy makes it." },
            { id = 249429, name = "Pristine Scale", what = "keep", note = "Reagent: one a kit." },
            { id = 248824, name = "Fel Hide", what = "keep", note = "Reagent: one a kit." },
        },
        by = "GuideData professions research, Dec 2026",
    },
    {
        key = "marefoil", name = "Marefoil herbs", icon = "INV_Misc_Herb_11",
        zone = "Mount Hyjal", kind = "locked", level = "Herbalism",
        gph = { 35, 55, 75 }, need = "Herbalism", basis = "estimate",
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
