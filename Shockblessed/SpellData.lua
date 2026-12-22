-------------------------------------------------------------------------------
-- Shockblessed -- SpellData.lua
--
-- Spell ids the plates and the proc icon use. Ids are classic ids unless
-- marked as Forever-only; spot-checked on Wowhead Forever in December 2026.
-------------------------------------------------------------------------------
local _, ns = ...

local D = {}
ns.SpellData = D

-- Stunned or incapacitated: Judgement of Command deals double damage.
D.stuns = {
    853, 5588, 5589, 10308,          -- Hammer of Justice
    1324513, 1324515, 1324516, 1324517, -- Hammer of Justice (Forever ids)
    13005,                           -- Hammer of Justice (NPC)
    20170,                           -- Stun (Seal of Justice)
    20066,                           -- Repentance
    7922,                            -- Charge Stun
    20253,                           -- Intercept Stun
    12809,                           -- Concussion Blow
    408, 8643, 27615,                -- Kidney Shot
    1833,                            -- Cheap Shot
    1776, 1777, 8629, 11285, 11286,  -- Gouge
    5211, 6798, 8983,                -- Bash
    9005, 9823, 9827,                -- Pounce
    20549, 1327245,                  -- War Stomp
    19136,                           -- Stormbolt
    8285,                            -- Rampage
    17307,                           -- Knockout
    15269,                           -- Blackout
    16803,                           -- Flash Freeze
    6728,                            -- Enveloping Winds
    1334278,                         -- Crushing Embrace (Forever)
    1328069,                         -- Summon Infernal stun (Forever)
}

-- Crowd control that may or may not count for the seal's bonus, and that
-- damage usually breaks. Shown only with the "wide" option on.
D.wideStuns = {
    6770, 2070, 11297,               -- Sap
    700, 1090, 20663,                -- Sleep
    118, 12824, 12825, 12826,        -- Polymorph
    18647,                           -- Banish
}

D.judgement = 20271                  -- Judgement
D.judgementOfCommand = 20966         -- the level 60 damage spell
D.sealOfCommand = 20920              -- Seal of Command, rank 5
D.sealOfCommandRanks = { 20920, 20919, 20918, 20915, 20375 }   -- highest first

D.revelationBuff = 1323419           -- the paladin's Revelation proc buff
D.revelationEnchant = 1248805        -- the weapon enchant itself

-- { [id] = true } for the plates' aura filter.
function D.StunSet(wide)
    local set = {}
    for _, id in ipairs(D.stuns) do set[id] = true end
    if wide then
        for _, id in ipairs(D.wideStuns) do set[id] = true end
    end
    return set
end

-- { [id] = true } for the breakable crowd control alone: these are shown
-- apart from stuns, because one means "hit now" and the other "do not touch".
function D.WideSet()
    local set = {}
    for _, id in ipairs(D.wideStuns) do set[id] = true end
    return set
end

-- Judgement of Command damage as the Seal of Command tooltip states it right
-- now (it scales with spell power): normalLow, normalHigh, stunLow, stunHigh.
-- nil while the client has not loaded the description.
-- The highest Seal of Command rank you know (rank 5 when none is known).
function D.KnownSealOfCommand()
    local known = _G.IsPlayerSpell or _G.IsSpellKnown
    for _, id in ipairs(D.sealOfCommandRanks) do
        if known and known(id) then return id end
    end
    return D.sealOfCommand
end

function D.JudgementRange()
    local id = D.KnownSealOfCommand()
    local text = C_Spell.GetSpellDescription(id)
    if (not text or text == "") and C_Spell.RequestLoadSpellData then
        C_Spell.RequestLoadSpellData(id)
    end
    if not text or ns.IsSecret(text) then return nil end
    text = text:gsub(",", "")
    local a, b, c, d = text:match("([%d%.]+) to ([%d%.]+) Holy damage.-([%d%.]+) to ([%d%.]+)")
    if not a then return nil end
    return tonumber(a), tonumber(b), tonumber(c), tonumber(d)
end
