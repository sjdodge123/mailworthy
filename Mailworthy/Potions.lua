-- Potions (a tester, 2026-12-03, forwarded by the operator: "still not seeing potions binding options").
-- What a potions binding takes (Routes, "Healing potions to Bob", "Mana potions to Carol") and what a
-- payback idea calls a healing or a mana potion (Paybacks.lua): Classic's healing and mana potions, by
-- item ID.
--
-- The operator's picks (2026-12-03, on media/potions-binding-prototype.html; docs/ALGORITHM-RESEARCH.md
-- section 10):
--   1A  healing and mana potions only, these 12 items; a mana potion never goes to a player who was a
--       warrior or a rogue when bound (as a payback idea leaves it out);
--   2A  like a profession's materials: whatever the price, under the binding's cap;
--   3A  nothing keeps a potion for this character but the lock, as before;
--   4A  never a guild template rule (an older Mailworthy drops a rule whose skill line it doesn't know
--       and then never completes the template: Guild.DecodePart, Comms.Assembler). Replaced on
--       2026-12-10 (operator: "the health/mana pots dont have guild equivalents"): a guild's template
--       names a player for each kind, in a message of its own (Guild.lua, "C2"), by that player's level
--       and class in the roster (Routes.GuildFits);
--   5A  the row under the class row.
-- Two bindings, one per kind (operator, 2026-12-04: "i want separate bindings for healing and mana
-- potions"; picks: "Two rows replace it", "Split it in two", "No Mana row for them", "Healing potions /
-- Mana potions"): a Healing potions binding takes the six healing potions, a Mana potions binding the six
-- mana potions, each with its own player, cap and Remove. The one binding for both that 0.51 and 0.52
-- saved becomes the two at login (Routes.MigratePotions). A warrior or a rogue is never offered Mana
-- potions, and a Mana potions binding for one takes nothing.
--
-- By item ID, not by the game's item class: how Forever files consumables (one subclass, as Classic Era
-- does, or Potion / Elixir / Flask) isn't known, and an ID holds before the item's data loads. Each ID
-- was checked against Wowhead Classic's tooltip data (2026-12-03): the name, and that none binds. A
-- potion Forever adds under a new ID isn't one here (README "Beta unknowns").
local _, ns = ...

local Potions = {}
ns.Potions = Potions

Potions.HEALING_NAMES = {
    [118] = "Minor Healing Potion", [858] = "Lesser Healing Potion", [929] = "Healing Potion",
    [1710] = "Greater Healing Potion", [3928] = "Superior Healing Potion", [13446] = "Major Healing Potion",
}
Potions.MANA_NAMES = {
    [2455] = "Minor Mana Potion", [3385] = "Lesser Mana Potion", [3827] = "Mana Potion",
    [6149] = "Greater Mana Potion", [13443] = "Superior Mana Potion", [13444] = "Major Mana Potion",
}
-- itemID -> true (Paybacks reads these as its own HEALING / MANA).
Potions.HEALING, Potions.MANA = {}, {}
for id in pairs(Potions.HEALING_NAMES) do Potions.HEALING[id] = true end
for id in pairs(Potions.MANA_NAMES) do Potions.MANA[id] = true end
-- The classes without mana: a mana potion is nothing to them.
Potions.NO_MANA = { WARRIOR = true, ROGUE = true }

--- Pure: "healing" / "mana" for one of the potions above, nil for anything else.
function Potions.Kind(itemID)
    itemID = tonumber(itemID) or -1
    if Potions.HEALING[itemID] then return "healing" end
    if Potions.MANA[itemID] then return "mana" end
    return nil
end

--- Pure: does a class token ("WARRIOR") name a class without mana? An unknown class (nil) doesn't.
function Potions.NoMana(class)
    return class ~= nil and Potions.NO_MANA[class] == true
end

-- The two kinds, in the order the friends window lists them, and the name each has everywhere a binding
-- is named (the step 2 row, the bindings list, the mail window's "To:" line, the row's reason, the hint;
-- operator, 2026-12-04). The mail row's chip reads "to <name>", as for every binding.
Potions.KINDS = { "healing", "mana" }
Potions.NAMES = { healing = "Healing potions", mana = "Mana potions" }

--- Pure: is `kind` one a player of `class` (a token, or nil when it isn't known) can be bound for?
--- Healing potions always, mana potions unless the class has no mana.
function Potions.Offered(kind, class)
    if kind == "mana" then return not Potions.NoMana(class) end
    return kind == "healing"
end

--- Pure: does a binding for `kind` ("healing" / "mana") to a player of `class` (a token, or nil when it
--- wasn't known when bound) take this item? Only a potion of its own kind, and a mana potion never for
--- a class without mana.
function Potions.Takes(itemID, kind, class)
    local is = Potions.Kind(itemID)
    return is ~= nil and is == kind and Potions.Offered(kind, class)
end
