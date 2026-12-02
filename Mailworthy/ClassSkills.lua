-- Class skills (a CurseForge comment, 2026-11-20: "Could you add the option to send lockboxes to a
-- rogue friend/alt?"; operator, same day: "Lock boxes can route to rouges for training ...
-- comprehension items to mages(class specific profession)"). Two classes have a skill of their own
-- that levels on items anyone can loot: a rogue's Lockpicking on locked lockboxes, a mage's
-- Comprehension on scrolls. A class binding (Routes, "Rogue items to Bob") takes them like a
-- profession binding takes its materials: whatever their price, under the binding's cap when there is
-- one (operator: "Like profession mats"). On a rogue or a mage itself they stay in the bags, like a
-- profession's materials ("Yes, they stay"). Without a binding the normal rule applies, as before.
--
-- How an item is known:
-- 1. Lockboxes: Classic's by item ID (LOCKBOXES; each checked against Wowhead Classic's tooltip,
--    2026-11-20: all say "Locked" and "Requires Lockpicking (N)", none binds; no API, so it holds
--    before item data loads), or the tooltip's "Locked" line (LOCKED), or its "Requires Lockpicking
--    (N)" line (ITEM_MIN_SKILL).
-- 2. Comprehension scrolls: the tooltip's "Requires Comprehension (N)" line (ITEM_MIN_SKILL).
-- The tooltip is C_TooltipInfo.GetItemByID (TooltipInfoDocumentation.lua on Forever, as Classes.lua
-- and Conjured.lua read it). Forever's global strings aren't in the source mirror, so LOCKED and
-- ITEM_MIN_SKILL are nil-checked with the English text as the fallback, and the skill's name is
-- compared in English (README "Beta unknowns"; /mw report says what was found). Every call is
-- pcall'd. A "neither" answer is remembered only once the item's data is loaded
-- (C_Item.IsItemDataCachedByID), and forgotten at each mailbox visit.
--
-- A lockbox someone already picked (unlocked, not opened yet) trains nobody: its bag slot's own
-- tooltip (C_TooltipInfo.GetBagItem, same documentation) has no "Locked" line any more. It is then
-- no lockbox for a binding or for a rogue's keep, and follows the normal rule as before. The lock
-- state is counted per kind of lockbox over all the bags (ClassSkills.Count, Bags' gatherFacts), and
-- both ways are the careful one: a binding takes a kind only while every one of its boxes is known to
-- be locked, a rogue keeps it while any is locked or can't be told. The slots' tooltips are read once
-- per scan, only for a lockbox and only where Lockpicking matters (a rogue, or a binding for one);
-- /mw report reads them whoever asks, to say what it found.
local _, ns = ...

local ClassSkills = {}
ns.ClassSkills = ClassSkills

ClassSkills.LOCKPICKING = "lockpicking"
ClassSkills.COMPREHENSION = "comprehension"

-- id -> the class that has the skill, the skill's English name (what ITEM_MIN_SKILL names), and
-- what its items are called on a row ("Lockboxes go to Bob").
ClassSkills.SKILLS = {
    lockpicking = { class = "ROGUE", name = "Lockpicking", items = "lockboxes" },
    comprehension = { class = "MAGE", name = "Comprehension", items = "Comprehension scrolls" },
}
ClassSkills.ORDER = { "comprehension", "lockpicking" }

ClassSkills.LOCKED = "Locked"              -- LOCKED in English
ClassSkills.MIN_SKILL = "Requires %s (%d)" -- ITEM_MIN_SKILL in English

-- Classic's lockboxes, junkboxes and locked chests (tradeable, "Locked", "Requires Lockpicking").
ClassSkills.LOCKBOXES = {
    [4632] = "Ornate Bronze Lockbox", [4633] = "Heavy Bronze Lockbox", [4634] = "Iron Lockbox",
    [4636] = "Strong Iron Lockbox", [4637] = "Steel Lockbox", [4638] = "Reinforced Steel Lockbox",
    [5758] = "Mithril Lockbox", [5759] = "Thorium Lockbox", [5760] = "Eternium Lockbox",
    [16882] = "Battered Junkbox", [16883] = "Worn Junkbox", [16884] = "Sturdy Junkbox", [16885] = "Heavy Junkbox",
    [6354] = "Small Locked Chest", [6355] = "Sturdy Locked Chest", [13875] = "Ironbound Locked Chest",
    [13918] = "Reinforced Locked Chest",
}

-- Classic's class reagents (operator, 2026-12-02: "i just set up shaman item routing to a player and fish oil
-- (shaman reagent) isnt being routed", "this type of reagent routing should be applied to all classes"; picks
-- 4A, 5A, 6A on media/vendor-dock-prototype.html): what a class's own spells use up. Anyone can carry them, so
-- their tooltip has no "Classes:" line (Classes.lua) and the game has no call that names another class's
-- reagents: they are known by item ID, each checked against Wowhead Classic (2026-12-02). A class binding
-- takes them like its class skill's items: whatever their price, under its cap (4A); on a character of that
-- class they stay (5A); the vendor-bought ones are listed too (6A). Soul Shards are soulbound (a hard keep
-- already); a hunter's ammo has its own rule (Ammo.lua); a warrior has none. Light Feather is a mage's and
-- a priest's: the first binding (Routes.Before) takes it, as with any item two bindings match. Not the vials
-- (Empty, Leaded, Crystal) a rogue's poisons use: Alchemy uses them as much, and a rogue binding took an
-- alchemist's vials past "me first" (Codex review, 2026-12-02); they follow the normal rule as before.
-- itemID -> { class token = the spell that uses it up } (the keep's reason: "your Water Walking needs it").
ClassSkills.REAGENTS = {
    [17058] = { SHAMAN = "Water Walking" }, -- Fish Oil
    [17057] = { SHAMAN = "Water Breathing" }, -- Shiny Fish Scales
    [17030] = { SHAMAN = "Reincarnation" }, -- Ankh
    [17056] = { MAGE = "Slow Fall", PRIEST = "Levitate" }, -- Light Feather
    [17020] = { MAGE = "Arcane Brilliance" }, -- Arcane Powder
    [17031] = { MAGE = "Teleport" }, -- Rune of Teleportation
    [17032] = { MAGE = "Portal" }, -- Rune of Portals
    [17028] = { PRIEST = "Prayer of Fortitude" }, -- Holy Candle
    [17029] = { PRIEST = "Prayer of Fortitude" }, -- Sacred Candle
    [17033] = { PALADIN = "Divine Intervention" }, -- Symbol of Divinity
    [21177] = { PALADIN = "Greater Blessings" }, -- Symbol of Kings
    [17021] = { DRUID = "Gift of the Wild" }, -- Wild Berries
    [17026] = { DRUID = "Gift of the Wild" }, -- Wild Thornroot
    [17034] = { DRUID = "Rebirth" }, -- Maple Seed
    [17035] = { DRUID = "Rebirth" }, -- Stranglethorn Seed
    [17036] = { DRUID = "Rebirth" }, -- Ashwood Seed
    [17037] = { DRUID = "Rebirth" }, -- Hornbeam Seed
    [17038] = { DRUID = "Rebirth" }, -- Ironwood Seed
    [5140] = { ROGUE = "Vanish" }, -- Flash Powder
    [2928] = { ROGUE = "Poisons" }, -- Dust of Decay
    [2930] = { ROGUE = "Poisons" }, -- Essence of Pain
    [5173] = { ROGUE = "Poisons" }, -- Deathweed
    [8923] = { ROGUE = "Poisons" }, -- Essence of Agony
    [8924] = { ROGUE = "Poisons" }, -- Dust of Deterioration
    [5565] = { WARLOCK = "Inferno" }, -- Infernal Stone
    [16583] = { WARLOCK = "Ritual of Doom" }, -- Demonic Figurine
}

--- Pure: the spell of `class`'s that uses this item up ("Water Walking"), or nil when it isn't one of
--- that class's reagents (by item ID: no item data needed).
function ClassSkills.ReagentSpell(itemID, class)
    local set = ClassSkills.REAGENTS[tonumber(itemID) or -1]
    return set ~= nil and class ~= nil and set[class] or nil
end

--- Pure: is this item one of `class`'s reagents?
function ClassSkills.IsReagent(itemID, class)
    return ClassSkills.ReagentSpell(itemID, class) ~= nil
end

--- Pure: what a class binding takes as its reagents, as a class skill's entry is shaped
--- ({ class, name, items }: "Shaman reagents go to Bob"), or nil when `itemID` isn't one of `class`'s.
function ClassSkills.Reagent(itemID, class)
    if not ClassSkills.IsReagent(itemID, class) then return nil end
    local name = ns.Classes.Name(class) or tostring(class)
    return { class = class, name = name .. " reagents", items = name .. " reagents", reagent = true }
end

-- itemID -> a skill id (the tooltip names it) / false (it doesn't, and the item's data was loaded)
local cache = {}

local call = ns.Util.Call

-- The text of a tooltip data line (surfaced field, or the args of an older client).
local function lineText(line)
    if type(line) ~= "table" then return nil end
    if type(line.leftText) == "string" then return line.leftText end
    for _, arg in ipairs(type(line.args) == "table" and line.args or {}) do
        if type(arg) == "table" and arg.field == "leftText" then return arg.stringVal end
    end
    return nil
end

-- A line's text without colour codes (|cAARRGGBB, |cnNAME:) or spaces around it.
local function plain(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]+:", ""):gsub("|r", ""):match("^%s*(.-)%s*$"))
end

--- Pure: a Lua pattern for the client's "Requires %s (%d)" (ITEM_MIN_SKILL; "%1$s" forms too),
--- capturing the skill's name.
function ClassSkills.SkillPattern(format)
    format = type(format) == "string" and format:find("%%%d*%$?s") and format or ClassSkills.MIN_SKILL
    local p = format:gsub("%%%d+%$", "%%"):gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")
    return "^" .. p:gsub("%%s", "(.-)"):gsub("%%d", "%%d+") .. "$"
end

-- A line's parts: the two texts may share one line ("Locked", a line break, "Requires Lockpicking (1)").
local function split(text)
    local list = {}
    for part in plain(text):gmatch("[^\r\n]+") do list[#list + 1] = part:match("^%s*(.-)%s*$") end
    return list
end

--- Pure: is this tooltip line the "Locked" line? `label` is LOCKED (the client's own text).
function ClassSkills.IsLockedLine(text, label)
    if type(text) ~= "string" then return false end
    label = type(label) == "string" and label ~= "" and label or ClassSkills.LOCKED
    for _, part in ipairs(split(text)) do
        if part == label then return true end
    end
    return false
end

--- Pure: the class skill a tooltip's lines name ("lockpicking" / "comprehension"), or nil.
--- `texts`: the lines' texts; `locked`: LOCKED; `minSkill`: ITEM_MIN_SKILL.
function ClassSkills.Read(texts, locked, minSkill)
    local pattern = ClassSkills.SkillPattern(minSkill)
    local found
    for _, text in ipairs(texts or {}) do
        if type(text) == "string" then
            if ClassSkills.IsLockedLine(text, locked) then return ClassSkills.LOCKPICKING end
            for _, part in ipairs(split(text)) do
                local name = part:match(pattern)
                for _, id in ipairs(ClassSkills.ORDER) do
                    if name and name:lower() == ClassSkills.SKILLS[id].name:lower() then found = found or id end
                end
            end
        end
    end
    return found
end

-- Is the item's data loaded, so its tooltip is whole? Unknown (no such call) counts as no.
local function loaded(itemID)
    local items = rawget(_G, "C_Item")
    return type(items) == "table" and call(items.IsItemDataCachedByID, itemID) == true
end

local function texts(data)
    local list = {}
    for _, line in ipairs(data.lines) do list[#list + 1] = lineText(line) or false end
    return list
end

--- Pure: is this item ID one of Classic's lockboxes?
function ClassSkills.Known(itemID)
    return ClassSkills.LOCKBOXES[tonumber(itemID) or -1] ~= nil
end

--- The class skill an item trains ("lockpicking" for a lockbox, "comprehension" for a mage's
--- scroll), or false. A "neither" is asked again next time until the item's data is loaded.
function ClassSkills.Of(itemID)
    itemID = tonumber(itemID)
    if not itemID then return false end
    if ClassSkills.Known(itemID) then return ClassSkills.LOCKPICKING end
    if cache[itemID] ~= nil then return cache[itemID] end
    local info = rawget(_G, "C_TooltipInfo")
    local data = type(info) == "table" and call(info.GetItemByID, itemID) or nil
    if type(data) ~= "table" or type(data.lines) ~= "table" then return false end
    local id = ClassSkills.Read(texts(data), rawget(_G, "LOCKED"), rawget(_G, "ITEM_MIN_SKILL"))
    if id then
        cache[itemID] = id
        return id
    end
    if #data.lines > 0 and loaded(itemID) then cache[itemID] = false end
    return false
end

--- Is the lockbox in this bag slot already unlocked? true: its own tooltip, read whole, has no
--- "Locked" line; false: it has one; nil when it can't be told (no such call, a failed one, the
--- tooltip not loaded yet). Unknown is neither: no binding takes such a box, and a rogue keeps it
--- (Codex review, 2026-11-20: unknown counted as locked sent an unlocked box to a binding).
function ClassSkills.Opened(bag, slot, itemID)
    local info = rawget(_G, "C_TooltipInfo")
    local data = type(info) == "table" and call(info.GetBagItem, bag, slot) or nil
    if type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
    local label = rawget(_G, "LOCKED")
    for _, line in ipairs(data.lines) do
        if ClassSkills.IsLockedLine(lineText(line), label) then return false end
    end
    if #data.lines == 0 or not loaded(itemID) then return nil end
    return true
end

--- The lock states of a kind of lockbox over bag items (Bags.Group's shape: itemID, slots), every
--- group of `itemID` counted (the same box in use or soulbound is a group of its own):
--- { locked, opened, unknown } slot counts.
function ClassSkills.Count(itemID, groups)
    local n = { locked = 0, opened = 0, unknown = 0 }
    for _, item in ipairs(groups or {}) do
        if item.itemID == itemID then
            for _, s in ipairs(item.slots or {}) do
                local opened = ClassSkills.Opened(s.bag, s.slot, itemID)
                local state = opened == nil and "unknown" or (opened and "opened" or "locked")
                n[state] = n[state] + 1
            end
        end
    end
    return n
end

--- Pure: the skill ids of a class token ("ROGUE" -> { "lockpicking" }).
function ClassSkills.OfClass(class)
    local list = {}
    for _, id in ipairs(ClassSkills.ORDER) do
        if class ~= nil and ClassSkills.SKILLS[id].class == class then list[#list + 1] = id end
    end
    return list
end

--- Pure: does `class` have any reagents in ClassSkills.REAGENTS?
function ClassSkills.HasReagents(class)
    for _, set in pairs(ClassSkills.REAGENTS) do
        if class ~= nil and set[class] then return true end
    end
    return false
end

--- Pure: what a class binding takes beside the class-only items ("reagents, lockboxes" for "ROGUE"), or nil.
function ClassSkills.ItemsText(class)
    local parts = {}
    if ClassSkills.HasReagents(class) then parts[#parts + 1] = "reagents" end
    for _, id in ipairs(ClassSkills.OfClass(class)) do parts[#parts + 1] = ClassSkills.SKILLS[id].items end
    return #parts > 0 and table.concat(parts, ", ") or nil
end

--- How an item is known: "item ID", "tooltip", or nil when it trains no class skill.
function ClassSkills.How(itemID)
    if ClassSkills.Known(itemID) then return "item ID" end
    return ClassSkills.Of(itemID) and "tooltip" or nil
end

--- /mw report: whether the client has the tooltip's texts, and what in the bags trains a class skill.
function ClassSkills.ReportLines()
    local locked, minSkill = rawget(_G, "LOCKED"), rawget(_G, "ITEM_MIN_SKILL")
    local names = {}
    for _, item in ipairs(ns.Bags.Group(ns.Bags.Slots())) do
        local id, how = ClassSkills.Of(item.itemID), ClassSkills.How(item.itemID)
        if id and how then
            local n = id == ClassSkills.LOCKPICKING and ClassSkills.Count(item.itemID, { item }) or { opened = 0, unknown = 0 }
            names[#names + 1] = string.format("%s (%s, %s%s%s)", tostring(item.link), ClassSkills.SKILLS[id].name, how,
                n.opened > 0 and string.format(", %d of %d already unlocked: no binding takes it", n.opened, item.stacks) or "",
                n.unknown > 0 and string.format(", %d of %d lock state unknown: no binding takes it", n.unknown, item.stacks)
                    or "")
        end
    end
    return { string.format("class skills (lockboxes, Comprehension scrolls): %s, %s; in your bags: %s",
        type(locked) == "string" and ("LOCKED = \"" .. locked .. "\"")
            or "no LOCKED text, comparing with \"" .. ClassSkills.LOCKED .. "\"",
        type(minSkill) == "string" and ("ITEM_MIN_SKILL = \"" .. minSkill .. "\"")
            or "no ITEM_MIN_SKILL text, comparing with \"" .. ClassSkills.MIN_SKILL .. "\"",
        #names > 0 and table.concat(names, ", ") or "none") }
end

--- Forget what the tooltips said ("neither" only, by default: a found line stays found).
function ClassSkills.Forget(all)
    if all then cache = {} return end
    for itemID, id in pairs(cache) do
        if id == false then cache[itemID] = nil end
    end
end

-- Each mailbox visit asks the tooltips again, once.
ns.On("MAIL_SHOW", function() ClassSkills.Forget() end)
