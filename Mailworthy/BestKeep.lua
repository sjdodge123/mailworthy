-- Keep my best bandage and potions (operator, 2026-12-06: "can you add a check for the inventory to keep
-- the highest level bandage in the inventory, but V the rest. right now mailworthy marks all of them for
-- vendor, but most people keep at least 1 stack of the highest level bandage they can use"; then: "the
-- same logic should apply for health and mana potions, if the class of the player can use mana").
--
-- Of each kind (bandage, healing potion, mana potion) the best one in the bags that this character can
-- use stays; the others follow the normal rule, as before. "Can use": a bandage needs a First Aid skill,
-- a potion a level; a mana potion is nothing to a warrior or a rogue (Potions.NO_MANA). One this
-- character can't use yet is never the best: a level 30's Major Healing Potion is valued like any item.
--
-- The operator's picks (2026-12-06; docs/ALGORITHM-RESEARCH.md section 11):
--   "Every stack of it": every stack of the best one stays (3 stacks of Heavy Runecloth Bandage and one
--       of Runecloth: the 60 Heavy stay, the 20 Runecloth follow the rule), not one stack;
--   "Me first": it stays before a Healing potions or Mana potions binding takes it (and any other
--       binding), which gets the lower ones. Replaces pick 3A of 2026-12-03 ("nothing keeps a potion for
--       this character but the lock");
--   "Settings toggle": "Keep my best bandage and potions", for each character, on by default, off by
--       default on the bank alt (it holds things to sell); `/mw feature keepBest` beside it;
--   "best one you can use": the row reads "the best bandage you can use (First Aid 225)" / "the best
--       healing potion you can use (level 45)", the number this character's own.
--
-- Like a class's reagent (ClassSkills.REAGENTS), it is no hard keep: the row's pick, a bank pin, a vendor
-- pin and Return to sender still move it, and a lock still wins. It stays in the bags, with no bag tag:
-- it is used from there, not banked.
--
-- By item ID, as Potions.lua has its potions: each ID's name and what it needs were checked against
-- Wowhead's Forever and Classic tooltip data (2026-12-06; nether.wowhead.com/forever/tooltip/item/<id>:
-- "Requires First Aid (225)", "Requires Level 45"; Minor Healing Potion has no such line: level 1). A
-- bandage or potion Forever adds under a new ID isn't one here (README "Beta unknowns"), nor are the
-- battleground bandages.
local _, ns = ...

local BestKeep = {}
ns.BestKeep = BestKeep

local call = ns.Util.Call

BestKeep.FIRST_AID = 129 -- the skill line (Tiers.DONE's)
BestKeep.FEATURE = "keepBest"

-- itemID -> the First Aid skill using it needs.
BestKeep.BANDAGES = {
    [1251] = 1,     -- Linen Bandage
    [2581] = 20,    -- Heavy Linen Bandage
    [3530] = 50,    -- Wool Bandage
    [3531] = 75,    -- Heavy Wool Bandage
    [6450] = 100,   -- Silk Bandage
    [6451] = 125,   -- Heavy Silk Bandage
    [8544] = 150,   -- Mageweave Bandage
    [8545] = 175,   -- Heavy Mageweave Bandage
    [14529] = 200,  -- Runecloth Bandage
    [14530] = 225,  -- Heavy Runecloth Bandage
}
-- itemID -> the level drinking it needs (Potions.HEALING / Potions.MANA: the same 12).
BestKeep.LEVELS = {
    [118] = 1, [858] = 3, [929] = 12, [1710] = 21, [3928] = 35, [13446] = 45,     -- healing, Minor to Major
    [2455] = 5, [3385] = 14, [3827] = 22, [6149] = 31, [13443] = 41, [13444] = 49, -- mana, Minor to Major
}

-- The kinds, and the word each has in the row's reason.
BestKeep.KINDS = { "bandage", "healing", "mana" }
BestKeep.NAMES = { bandage = "bandage", healing = "healing potion", mana = "mana potion" }

--- Pure: "bandage" / "healing" / "mana" for one of the items above, nil for anything else.
function BestKeep.Kind(itemID)
    itemID = tonumber(itemID) or -1
    if BestKeep.BANDAGES[itemID] then return "bandage" end
    return BestKeep.LEVELS[itemID] and ns.Potions.Kind(itemID) or nil
end

--- Pure: what using it needs: a bandage's First Aid skill, a potion's level; nil for anything else.
function BestKeep.Needs(itemID)
    itemID = tonumber(itemID) or -1
    return BestKeep.BANDAGES[itemID] or BestKeep.LEVELS[itemID]
end

--- Pure: can `me` ({ level, firstAid, class }: BestKeep.Me) use it? A bandage with that First Aid skill
--- (none without the profession), a potion at that level, a mana potion never on a class without mana.
--- An unknown level or skill uses nothing (the item then follows the normal rule, as before).
function BestKeep.Usable(itemID, me)
    local kind, need = BestKeep.Kind(itemID), BestKeep.Needs(itemID)
    if not kind or not need or type(me) ~= "table" then return false end
    if kind == "bandage" then return (tonumber(me.firstAid) or 0) >= need end
    if kind == "mana" and ns.Potions.NoMana(me.class) then return false end
    return (tonumber(me.level) or 0) >= need
end

--- Pure: of the item IDs in `ids`, the best of each kind that `me` can use (the one that needs the
--- most): { bandage = itemID, healing = itemID, mana = itemID }, a kind left out when there is none.
function BestKeep.Pick(ids, me)
    local best = {}
    for _, id in ipairs(ids or {}) do
        id = tonumber(id) or -1
        local kind = BestKeep.Kind(id)
        if kind and BestKeep.Usable(id, me) then
            local now = best[kind]
            if not now or BestKeep.Needs(id) > BestKeep.Needs(now) then best[kind] = id end
        end
    end
    return best
end

--- Pure: what fills the keep's reason ("the best %s", Valuation.KINDS.best): "bandage you can use
--- (First Aid 225)" / "healing potion you can use (level 45)", the number this character's own.
function BestKeep.Text(kind, me)
    me = type(me) == "table" and me or {}
    local by = kind == "bandage" and ("First Aid " .. tostring(me.firstAid)) or ("level " .. tostring(me.level))
    return string.format("%s you can use (%s)", tostring(BestKeep.NAMES[kind] or kind), by)
end

-- The level PLAYER_LEVEL_UP last gave: the game's own answer may still be the old one while that event runs.
local leveled

--- This character, for BestKeep.Usable: its level, its class and its First Aid skill (`professions`:
--- Characters.Professions' list, a scan's `settings.professions`; nil without the profession).
function BestKeep.Me(professions)
    local firstAid
    for _, p in ipairs(type(professions) == "table" and professions or {}) do
        if type(p) == "table" and tonumber(p.skillLine) == BestKeep.FIRST_AID then firstAid = tonumber(p.rank) end
    end
    local level = tonumber((call(rawget(_G, "UnitLevel"), "player")))
    if leveled and (not level or leveled > level) then level = leveled end
    return { level = level, class = ns.Classes.Mine(), firstAid = firstAid }
end

-- A level or a skill gained changes what this character can use, with nothing in the bags changing: a
-- scan's inputs changed (Codex review, 2026-12-06: the bag tags' cached scan still said V for a Lesser
-- Healing Potion after the level that made it the best one). A level redraws the tags now; a skill, which
-- changes more often, lazily: the cached scan is read again at its next use. SKILL_LINES_CHANGED (First
-- Aid's skill) isn't seen on Forever: Core registers events under pcall, and a bandage made changes the
-- bags anyway (README "Beta unknowns").
ns.On("PLAYER_LEVEL_UP", function(level)
    leveled = tonumber(level) or leveled
    if ns.Bags then ns.Bags.InputsChanged("level") end
end)
ns.On("SKILL_LINES_CHANGED", function()
    if ns.Bags then ns.Bags.InputsChanged("skill", true) end
end)

--- Is the keep on for a scan with these settings? The feature switch, and the character's own setting
--- (Settings: "Keep my best bandage and potions"; Config.Values turns it off on the bank alt until it
--- is set there). Settings that don't say (a spec's own) leave it on.
function BestKeep.On(settings)
    if not ns.Features.On(BestKeep.FEATURE) then return false end
    return type(settings) ~= "table" or settings.keepBest ~= false
end

--- For a bag scan (Bags.Evaluate, once): itemID -> { kind, text } for the best bandage, healing potion
--- and mana potion in `groups` (Bags.Group's items: every stack in the bags, whatever its state) that
--- this character can use; nil while the keep is off. Valuation.Evaluate reads it as `item.best`.
function BestKeep.InBags(groups, settings)
    if not BestKeep.On(settings) then return nil end
    local me = BestKeep.Me(type(settings) == "table" and settings.professions or nil)
    local ids = {}
    for _, g in ipairs(groups or {}) do ids[#ids + 1] = g.itemID end
    local facts = {}
    for kind, id in pairs(BestKeep.Pick(ids, me)) do
        facts[id] = { kind = kind, text = BestKeep.Text(kind, me) }
    end
    return facts
end
