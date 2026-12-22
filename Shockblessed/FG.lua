-- Shockblessed: FG.lua
-- Read-only, defensive access to the Forever Guide addon when it is installed.
-- Checked against Forever Guide 1.40.1 (ForeverGuideDB.schema == 1).
local _, ns = ...

local FG = {}
ns.FG = FG

local NAME = "ForeverGuide"
local KNOWN_SCHEMA = 1

local function secret(v) return issecretvalue ~= nil and issecretvalue(v) end
local function tbl(v) if type(v) == "table" then return v end end
local function num(v) if type(v) == "number" and not secret(v) and v == v then return v end end
local function now() return (time and time()) or 0 end

-- pcall wrapper: a change in the other addon's data must never raise an error in ours
local function safe(fn, ...)
    local ok, a, b, c = pcall(fn, ...)
    if ok then return a, b, c end
    if ns.Diag then ns:Diag("fg.bridge", tostring(a)) end
    return nil
end

function FG.IsLoaded()
    local f = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if type(f) ~= "function" then return false end
    local ok, a, b = pcall(f, NAME)          -- (loadedOrLoading, loaded)
    return ok and (b == true or (b == nil and a == true)) or false
end

local function root()
    if not FG.IsLoaded() then return nil end
    return tbl(rawget(_G, "ForeverGuideDB"))
end

function FG.Version()
    local meta = (C_AddOns and C_AddOns.GetAddOnMetadata) or GetAddOnMetadata
    if not (meta and FG.IsLoaded()) then return nil end
    local ok, v = pcall(meta, NAME, "Version")
    return ok and type(v) == "string" and v or nil
end

-- true: data layout is the one this file was written against
function FG.Compatible()
    local r = root()
    return r ~= nil and num(r.schema) == KNOWN_SCHEMA
end

-------------------------------------------------------------------------------
-- Auction prices: ForeverGuideDB.ah["<realm>-<side>"].items[id] = { m, q, t, a, g, s }
-------------------------------------------------------------------------------
local function realmNames()
    local out, seen = {}, {}
    for _, fn in ipairs({ GetNormalizedRealmName, GetRealmName }) do
        local ok, r = pcall(function() return fn and fn() end)
        if ok and type(r) == "string" and r ~= "" and not secret(r) and not seen[r] then
            seen[r] = true
            out[#out + 1] = r
        end
    end
    -- Forever Guide 1.40 names its stores "?-Alliance" / "?-Neutral" on this
    -- client (seen in its saved data, 22 Dec), so "?" is the last thing tried.
    if not seen["?"] then out[#out + 1] = "?" end
    return out
end

local function sides()
    local f = UnitFactionGroup and UnitFactionGroup("player")
    f = (f == "Alliance" or f == "Horde") and f or "Neutral"
    local out, seen = {}, {}
    for _, s in ipairs({ f, "Neutral", "Alliance", "Horde" }) do
        if not seen[s] then seen[s] = true; out[#out + 1] = s end
    end
    return out
end

-- every price store for this realm, own faction first; skips ah.lastScan / lastResult / okMethod
local function stores()
    local r = root()
    local ah = r and tbl(r.ah)
    local out = {}
    if not ah then return out end
    for _, side in ipairs(sides()) do
        for _, realm in ipairs(realmNames()) do
            local s = tbl(ah[realm .. "-" .. side])
            if s and tbl(s.items) then out[#out + 1] = { store = s, side = side } end
        end
    end
    return out
end

-- copper per unit, info = { age = seconds, qty, avg, gone, shared, side }   or nil
function FG.Price(itemId)
    itemId = tonumber(itemId)
    if not itemId then return nil end
    return safe(function()
        for _, s in ipairs(stores()) do
            local e = tbl(s.store.items[itemId])
            local m = e and num(e.m)
            if m and m > 0 and m < 2000000000 then
                local t = num(e.t)
                return math.floor(m + 0.5), {
                    age = t and math.max(0, now() - t) or nil,
                    qty = num(e.q), avg = num(e.a),
                    gone = e.g ~= nil,          -- not on sale at the last full scan: m is the last known price
                    shared = e.s ~= nil,        -- from a guild peer, not the player's own scan
                    side = s.side,
                }
            end
        end
    end)
end

-- seconds since the last full scan of the first store that has one; nil = never scanned
function FG.PriceAge()
    return safe(function()
        for _, s in ipairs(stores()) do
            local last = num(s.store.last)
            if last and last > 0 then return math.max(0, now() - last), s.side end
        end
    end)
end

-- "fresh" (< 6 h), "aging" (< 3 d), "stale", or nil; same cut-offs Forever Guide shows
function FG.Freshness(age)
    age = num(age)
    if not age then return nil end
    if age < 6 * 3600 then return "fresh" end
    if age < 3 * 86400 then return "aging" end
    return "stale"
end

-- copper per unit at an unlimited-stock vendor the player has visited (may be fractional)
function FG.VendorPrice(itemId)
    itemId = tonumber(itemId)
    local r = root()
    local v = r and tbl(r.vendor)
    local p = v and itemId and num(v[itemId])
    return (p and p > 0) and p or nil
end

-------------------------------------------------------------------------------
-- Favourites and personal drop sightings
-------------------------------------------------------------------------------
-- list of item ids starred in Forever Guide, newest first
function FG.Favourites()
    local out = {}
    safe(function()
        local r = root()
        for id, t in pairs((r and tbl(r.fav)) or {}) do
            if num(id) then out[#out + 1] = { id = id, t = num(t) or 0 } end
        end
        table.sort(out, function(a, b) if a.t ~= b.t then return a.t > b.t end return a.id < b.id end)
        for i, e in ipairs(out) do out[i] = e.id end
    end)
    return out
end

-- how many times this character looted itemId from boss npcId (nil = never / unknown)
function FG.SeenFromBoss(npcId, itemId)
    return safe(function()
        local r = root()
        local b = r and tbl(r.bossloot)
        local e = b and tbl(b[tonumber(npcId) or 0])
        e = e and tbl(e[tonumber(itemId) or 0])
        return e and num(e.n) or nil
    end)
end

-------------------------------------------------------------------------------
-- Announcements: do the two addons overlap?
-------------------------------------------------------------------------------
-- Forever Guide's own "upgrade dropped" toast and chat line are on (default on)
function FG.LootAlertsOn()
    local r = root()
    if not r then return false end
    local g = tbl(r.gear)
    return not (g and g.lootCmp == false)
end

-- its toast frame when it exists and is on screen (created lazily on first use)
function FG.VisibleToast()
    local f = rawget(_G, "ForeverGuideUpgradeToast")
    if type(f) == "table" and f.IsShown then
        local ok, shown = pcall(f.IsShown, f)
        if ok and shown then return f end
    end
end

-------------------------------------------------------------------------------
-- Deep links through its slash handlers
-------------------------------------------------------------------------------
local function slash(key, msg)
    if not FG.IsLoaded() then return false, "absent" end
    if InCombatLockdown and InCombatLockdown() then return false, "combat" end
    local h = SlashCmdList and SlashCmdList[key]
    if type(h) ~= "function" then return false, "changed" end
    local ok, err = pcall(h, msg or "")
    if ok then return true end
    return false, tostring(err)
end

-- our name -> the English keyword FOREVERGUIDE_MAIN understands (Dungeons.lua:2848-3015)
local SECTION = {
    home = "home", groups = "groups", settings = "settings", help = "help",
    auction = "profit", professions = "profs", gear = "gear", rares = "rares",
    items = "search", raids = "raids", raidloot = "raidloot",
}
-- words that change settings or start a scan: never pass them through as a "dungeon"
local UNSAFE = { "^ah", "^auction", "^gamepad", "^button", "^net", "^network", "^layer", "^pins", "^questpins",
    "^tips", "^lang", "^export", "^share", "^journal", "^sparkles", "^gear%s+%S", "^rares%s+%S", "^prof%s+window" }

-- FG.Open()                    show the window (never closes it)
-- FG.Open("search", "text")    item search; a single hit opens the item card
-- FG.Open("dungeon", "scholo") that dungeon's page (quests tab)
-- FG.Open("auction")           a section: home groups settings help auction professions gear rares items raids raidloot
-- FG.Open("books")             the Books section
-- returns true, or false and a reason: "absent" | "combat" | "changed" | "unknown" | error text
function FG.Open(target, text)
    if target == nil or target == "" then
        local f = rawget(_G, "ForeverGuideFrame")
        if type(f) == "table" and f.IsShown and f:IsShown() then
            pcall(function() f:Raise() end)
            return true
        end
        return slash("FOREVERGUIDE_MAIN", "")        -- "" toggles, so only when it is not shown
    end
    if target == "search" then return slash("FOREVERGUIDE_FIND", tostring(text or "")) end
    if target == "books" then return slash("FOREVERGUIDE_BOOKS", "window") end
    if target == "dungeon" then
        local key = strtrim(tostring(text or "")):lower()
        if key == "" then return false, "unknown" end
        for _, pat in ipairs(UNSAFE) do if key:find(pat) then return false, "unknown" end end
        return slash("FOREVERGUIDE_MAIN", key)
    end
    local word = SECTION[target]
    if not word then return false, "unknown" end
    return slash("FOREVERGUIDE_MAIN", word)
end

-- one line for /sb debug
function FG.Health()
    if not FG.IsLoaded() then return "Forever Guide: not loaded" end
    local age, side = FG.PriceAge()
    return ("Forever Guide %s, data layout %s, prices %s"):format(tostring(FG.Version() or "?"),
        FG.Compatible() and "as expected" or "changed (reads are best effort)",
        age and (("%s, %d min old"):format(side, age / 60)) or "none yet")
end

-------------------------------------------------------------------------------
-- Shockblessed additions
-------------------------------------------------------------------------------
-- Auctionator's price and how old it is. Its public API gives the age in
-- whole days; both calls are guarded because it is another author's addon.
local function auctionator(itemId)
    local A = rawget(_G, "Auctionator")
    local api = tbl(A) and tbl(A.API) and tbl(A.API.v1)
    if not (api and type(api.GetAuctionPriceByItemID) == "function") then return nil end
    local ok, v = pcall(api.GetAuctionPriceByItemID, "Shockblessed", itemId)
    v = ok and num(v) or nil
    if not (v and v > 0) then return nil end
    local days
    if type(api.GetAuctionAgeByItemID) == "function" then
        local oka, d = pcall(api.GetAuctionAgeByItemID, "Shockblessed", itemId)
        d = oka and num(d) or nil
        if d and d >= 0 then days = math.floor(d) end
    end
    return v, days
end

-- The best auction price we can find, and how much to trust it.
-- Returns copper per unit, source ("fg" | "auctionator"), age in seconds
-- (nil when the source cannot say), info.
--   info for "fg": { age, qty, avg, gone, shared, side }
--   info for "auctionator": { age, days }
-- When both addons know the item and both know its age, the newer one wins;
-- otherwise Forever Guide's, as before.
function FG.Quote(itemId)
    itemId = tonumber(itemId)
    if not itemId then return nil end
    local p, info = FG.Price(itemId)
    local ap, days = safe(auctionator, itemId)
    local aAge = days and days * 86400 or nil
    -- Auctionator only says "n days ago", which can mean almost n + 1 days:
    -- it wins only when even that is newer than Forever Guide's scan.
    if p and ap and info and info.age and days and (days + 1) * 86400 <= info.age then
        p = nil
    end
    if p then return p, "fg", info and info.age or nil, info end
    if ap then return ap, "auctionator", aAge, { age = aAge, days = days } end
    return nil
end

-- Kept for the callers that only want a price: copper, source, info.
function FG.Value(itemId)
    local copper, source, _, info = FG.Quote(itemId)
    return copper, source, info
end

-- "12g 40s" from copper
function FG.Gold(copper)
    copper = num(copper)
    if not copper then return nil end
    local neg = copper < 0
    copper = math.floor(math.abs(copper) + 0.5)
    local g, s = math.floor(copper / 10000), math.floor((copper % 10000) / 100)
    local text
    if g >= 100 then text = ("%dg"):format(g)
    elseif g > 0 then text = ("%dg %ds"):format(g, s)
    else text = ("%ds"):format(s) end
    return (neg and "-" or "") .. text
end

-- "3 h" / "4 d" from seconds
function FG.AgeText(age)
    age = num(age)
    if not age then return nil end
    if age < 5400 then return ("%d min"):format(math.max(1, age / 60)) end
    if age < 2 * 86400 then return ("%d h"):format(age / 3600) end
    return ("%d d"):format(age / 86400)
end

-- is this item starred in Forever Guide?
function FG.IsFavourite(itemId)
    local r = root()
    local f = r and tbl(r.fav)
    return (f and itemId and f[tonumber(itemId)] ~= nil) or false
end

-- open Forever Guide's source card for an item id
function FG.Find(itemId)
    itemId = tonumber(itemId)
    if not itemId then return false, "unknown" end
    return FG.Open("search", "#" .. itemId)
end

-- can the buttons be offered at all?
function FG.CanOpen()
    return FG.IsLoaded() and SlashCmdList ~= nil and type(SlashCmdList.FOREVERGUIDE_MAIN) == "function"
end

-- our instance names -> Forever Guide's dungeon keys
local DUNGEON_KEY = {
    ["Blackrock Depths"] = "brd", ["Lower Blackrock Spire"] = "lbrs", ["Upper Blackrock Spire"] = "ubrs",
    ["Blackrock Spire"] = "lbrs", ["Scholomance"] = "scholo", ["Stratholme"] = "stratlive",
    ["Stratholme (Live)"] = "stratlive", ["Stratholme (Undead)"] = "stratdead",
    ["Dire Maul"] = "dme", ["Dire Maul East"] = "dme", ["Dire Maul North"] = "dmn", ["Dire Maul West"] = "dmw",
    ["Blackmaw Hold"] = "blackmaw", ["Shaper's Terrace"] = "shapers", ["Maraudon"] = "mara",
    ["Zul'Farrak"] = "zf", ["Sunken Temple"] = "st", ["The Temple of Atal'Hakkar"] = "st",
}
function FG.DungeonKey(name)
    if type(name) ~= "string" then return nil end
    if DUNGEON_KEY[name] then return DUNGEON_KEY[name] end
    for k, v in pairs(DUNGEON_KEY) do
        if name:find(k, 1, true) then return v end
    end
end
function FG.OpenDungeon(name)
    local key = FG.DungeonKey(name)
    if not key then return FG.Open() end
    return FG.Open("dungeon", key)
end

if ns.RegisterModule then
    ns:RegisterModule("FG", {
        slash = {
            fg = {
                desc = "what Shockblessed can read from Forever Guide",
                usage = "/sb fg",
                run = function() ns:Print(FG.Health()) end,
            },
        },
        dump = function() return { FG.Health() } end,
    })
end
