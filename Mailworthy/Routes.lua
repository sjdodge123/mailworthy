-- Bindings: "send my Enchanting materials to Bob" (operator, 2026-10-26). A binding
-- ties one crafting profession to one player (a guild member, a party member or
-- one of the player's own characters): every trade good that profession uses
-- (Valuation.PROFESSION_MATS) is mailed to that player instead of being valued
-- for the auction house, until the binding is removed. Saved for all the
-- account's characters on this realm + faction (MailworthyDB.routes) or for this
-- character only (MailworthyCharDB.routes); this character's bindings win.
--
-- A profession binding also takes its profession's recipes (item class 9, Valuation.RecipeProfession;
-- operator, 2026-11-08: "recipes should go to their respective profession mappings"), cap included.
--
-- Safety: locks, soulbound / quest / in-use items, profession tools and the ranged weapon's ammo still
-- stay; a binding never mails what the normal rule wouldn't touch. The price
-- cap ("to my alt at 10s each or more", a stepper on the binding) keeps a material
-- the market suddenly wants: at or above the cap the normal rule applies and
-- the item goes to the bank alt. "Skip once" drops a binding for this mailbox
-- visit (cleared at MAIL_CLOSED). The recipient is always shown in the window.
-- When the bound player runs Mailworthy, its hello (Comms) lists their
-- characters' crafting professions, and the mail goes to the one that has the
-- bound profession: the player themself when they do, their crafter when they
-- don't, the player when nothing is known (operator, 2026-10-26: the goal is
-- the friend who actually has the profession, never their alt for the AH).
--
-- A class binding (operator, 2026-11-08: "this is a mage only item, id like to be able to friend
-- mail these types of items too"): { to, class = "MAGE" } instead of a profession. It takes
-- items only that class may use (the tooltip's "Classes: Mage", Classes.lua) and this character
-- can't, with the same hard keeps and price cap; the mail goes to the player named. It also takes
-- what that class's own skill levels on (ClassSkills.lua, 2026-11-20): locked lockboxes for a rogue,
-- Comprehension scrolls for a mage, like a profession's materials (Routes.SkillItem).
--
-- A potions binding (a tester, 2026-12-03: "still not seeing potions binding options"; the operator's
-- picks 1A to 5A the same day, media/potions-binding-prototype.html), one per kind (operator,
-- 2026-12-04: "i want separate bindings for healing and mana potions"): { to, potions = "healing" or
-- "mana", toClass }. It takes Classic's healing or mana potions by item ID (Potions.lua), like a
-- profession's materials: whatever their price, under the cap (2A). A Mana potions binding is never made
-- for a player who is a warrior or a rogue when bound (`toClass`, 1A), and one saved for such a player
-- takes nothing. The mail goes to the player named: they drink them. Nothing keeps a potion for this
-- character but the lock (3A); never a suggestion (4A), and a guild rule since 2026-12-10 (below). The one binding for both kinds
-- that 0.51 and 0.52 saved (`potions = true`) becomes the two at login (Routes.MigratePotions).
--
-- A food binding (Food.lua; operator, 2026-12-09, pick 5A on media/food-routing-prototype.html), one per
-- kind of eater: { to, food = "tank" / "strength" / "agility" / "caster" / "healer" / "fishing" /
-- "herbalism", toClass }. It takes the buffed foods that kind of eater is best served by (Food.TierFor: a
-- Tank food binding the Stamina and Armor foods), like a profession's materials: whatever their price,
-- under the cap. The mail goes to the player named: they eat it. This account's own characters come
-- first (Bags' `decide`: a food one of them is best for never reaches a binding); never a suggestion
-- (pick 6A).
--
-- A guild's food or potion rule (Guild.Rules; operator, 2026-12-10, media/guild-food-prototype.html) is
-- one of those two with scope "guild", plus what the roster says of its player right now (Routes.Active:
-- `member`, `level`, `toClass` from Routes.Member). Routes.GuildFits holds it to them: never a player the
-- roster doesn't list, never a mana potion for a class it doesn't give, and by the rule only a food or
-- a potion the player is old enough for and less than GUILD_SPAN levels past (a row's pick skips that
-- last part). Of a player's own Food binding and a guild food rule the player's own goes first, however
-- well the guild's fits (Routes.Takers).
--
-- Who can be bound: the party / raid (unit tokens), the guild (C_Club member
-- info, which carries each member's two professions and presence, as Blizzard's
-- Communities roster reads it on Forever; GetGuildRosterInfo as the fallback),
-- the account's known characters, and whoever Comms heard from. Every game call
-- is guarded; a missing API just means a shorter list.
local _, ns = ...

local Routes = {}
ns.Routes = Routes

-- Copper per unit; nil = no cap. Every step is an even number of copper: a guild template rule's
-- gear switch travels as an odd cap (Guild.lua, the wire). From 50c (operator, 2026-11-11: "if
-- they only step through gold values that wont be very helpful early game. even 50s will not be
-- used until level 30+"; "add 1s and 50c as lowest options as well").
Routes.CAP_STEPS = { 50, 100, 500, 1000, 2500, 5000, 10000, 20000, 50000, 100000, 250000, 500000, 1000000 }
-- 10s each for a new binding (Valuation.DEFAULT_CAP). A saved binding keeps the cap it has.
Routes.DEFAULT_CAP = ns.Valuation.DEFAULT_CAP
-- Bindings per scope: a guard against a damaged save, not a limit a player should meet (a player, 2026-12-23:
-- "Max bindings reached on Mailworthy. Why is there a max binding?"; it was 12, with no reason on record).
Routes.MAX = 100
Routes.FULL = Routes.MAX .. " bindings is the limit: remove one first" -- why nothing more is added
Routes.SCOPES = { account = "All my characters", character = "This character" }
Routes.SCOPE_REPORT = { account = "all my characters", character = "this character", guild = "guild template",
    visit = "this visit", group = "while grouped" }
-- Short-lived bindings, from a suggestion (docs/RECOMMENDATIONS.md; operator, 2026-11-22): "visit" lasts
-- until the mailbox closes (an alt's, like Skip once in reverse), "group" while the bound player is in the
-- player's group (a party member's: "While grouped"). Kept in memory only, never saved.
Routes.TEMP = { visit = "this visit", group = "while grouped" }
Routes.ROUTE = "friend"     -- the verdict route of a diverted item
-- What Routes.Add takes for a potions binding, by kind, and its key's first part.
Routes.POTIONS = { healing = "potions:healing", mana = "potions:mana" }
-- What Routes.Add takes for a food binding, by kind of eater (Food.GROUPS), and its key's first part.
Routes.FOOD = {}
for _, group in ipairs(ns.Food.GROUPS) do Routes.FOOD[group] = "food:" .. group end

-- Verdicts a binding never overrides (AGENTS safety: never a locked item, and nothing the game
-- wouldn't let us attach): the kinds flagged `hard` in Valuation.KINDS (Valuation.HardKeep).

-- Verdicts a class binding doesn't override either: AGENTS safety keeps anything but white items
-- (without a price source) in the bags (Codex review, 2026-11-08), and an item with no auction
-- price goes to the bank alt, not a class binding (operator, 2026-11-08: the price cap can't be
-- checked without a price).
function Routes.PriceKeep(verdict)
    -- A verdict that replaced another (an enchanter's disenchant-here, Valuation) is judged by the one it replaced.
    if type(verdict) == "table" and type(verdict.was) == "table" then return Routes.PriceKeep(verdict.was) end
    if verdict and verdict.action == "mail" and verdict.route == ns.Valuation.NO_PRICE then return true end
    if not (verdict and verdict.action == "keep") then return false end
    return ns.Valuation.Flag(verdict, "priceKeep")
end

local skipped = {} -- route key -> true for this mailbox visit

local Util = ns.Util
local call = Util.Call

local function accountList() return Util.Store(MailworthyDB, "routes", (Util.RealmKey())) end

local function charList() return Util.Store(MailworthyCharDB, "routes") end

local function listFor(scope)
    return scope == "character" and charList() or accountList()
end

--- Pure: a player name as mail wants it (Characters.Clean: spaces collapsed, any "-Realm" dropped).
Routes.Clean = ns.Characters.Clean

-- An Enchanting binding also takes green and blue weapons and armor (operator, 2026-11-06:
-- "the enchanter binding ... should also include green or blue items that can be used for
-- disenchanting"): what the friend disenchants. The binding's price cap still sends a piece
-- the auction house pays well for to the bank alt; soulbound gear never leaves (a hard keep).
Routes.ENCHANTING = 333
Routes.GEAR_QUALITIES = { [2] = true, [3] = true } -- uncommon (green), rare (blue)
-- The Gear switch on an Enchanting binding (a CurseForge comment, 2026-11-11: "the option to only
-- send green/blue items if the disenchant value is greater than vendor/ah"; operator: "on each
-- enchanting binding"): `route.gear` = nil (every green and blue piece, as before) or GEAR_DE (a
-- piece goes only when disenchanting it pays more than the auction house and a vendor would;
-- Routes.GearBeaten). A piece without a disenchant value still goes (operator: "sent anyway as
-- today"). Dust, essences, shards and recipes aren't touched by it. A new Enchanting binding, short-lived
-- binding or guild rule starts with the switch on (Routes.NewGear; operator, 2026-11-29: "Change the
-- default", after a 25s green that disenchants for 3s went to a guild enchanter); one saved before keeps
-- what it has (nil: every piece).
Routes.GEAR_DE = "de"
-- What a binding takes, when it differs from the profession's own list (primary materials only).
Routes.BINDING_MATS = { [333] = "dust, essences, shards, green and blue gear", [129] = "cloth" }

--- The crafting professions a binding can name: { { id, name, mats }, ... } by name.
function Routes.Professions()
    local list = {}
    for id, p in pairs(ns.Valuation.PROFESSION_MATS) do
        list[#list + 1] = { id = id, name = p.name, mats = (Routes.BINDING_MATS[id] or p.mats) .. ", recipes" }
    end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

function Routes.ProfessionName(id)
    local p = ns.Valuation.PROFESSION_MATS[tonumber(id) or -1]
    return p and p.name or nil
end

--- Pure: the binding takes gear to disenchant (an Enchanting binding): the one with a Gear switch.
function Routes.TakesGear(route)
    return route ~= nil and not route.class and tonumber(route.profession) == Routes.ENCHANTING
end

--- Pure: the item ID a record is a binding for ("this item always to Bob"; Leather board, operator, 2026-12-24:
--- "possible allow a new binding to form based on the input"), or nil: `item`, and nothing else a binding is told by.
function Routes.ItemOf(route)
    if type(route) ~= "table" or route.profession ~= nil or route.class ~= nil or route.potions ~= nil
        or route.food ~= nil then return nil end
    return tonumber(route.item)
end

--- Pure: a green or blue weapon or armor piece (what an Enchanting binding takes to disenchant).
function Routes.IsGear(item)
    return Routes.GEAR_QUALITIES[tonumber(item.quality) or -1] == true and ns.Valuation.CanDisenchant(item)
end

--- Pure: a new binding's or guild rule's Gear switch: on (GEAR_DE) for Enchanting, nil for anything else.
function Routes.NewGear(profession)
    return tonumber(profession) == Routes.ENCHANTING and Routes.GEAR_DE or nil
end

--- Pure: "Gear: all green and blue" / "Gear: only when disenchanting pays more" (the switch's
--- button), or nil for a binding that takes no gear.
function Routes.GearText(route)
    if not Routes.TakesGear(route) then return nil end
    return route.gear == Routes.GEAR_DE and "Gear: only when disenchanting pays more" or "Gear: all green and blue"
end

--- Pure: with the Gear switch on "only when disenchanting pays more", why this piece doesn't go
--- to the binding, or nil when it goes: { to, de (the disenchant value after postage), best
--- (what beats or matches it), by = "auction" / "vendor" }. Nil too with the switch off, for
--- anything but gear, and for a piece without a disenchant value (it goes, as before). The
--- auction side is the verdict's net (after cut, deposit and postage; none without a current
--- auction price), the vendor side what a vendor pays for the stack. Without a price source there
--- is no `price`: a disenchant addon's own value then comes as `item.de` (Bags.Evaluate).
function Routes.GearBeaten(route, item, verdict, price, settings)
    if not (Routes.TakesGear(route) and route.gear == Routes.GEAR_DE and Routes.IsGear(item)) then return nil end
    local de = type(price) == "table" and tonumber(price.de) or tonumber(item.de)
    if not de then return nil end
    local n = item.count or 1
    local net = math.floor(de * n) - (settings and settings.postage or 30) * (item.stacks or 1)
    local best, by = (tonumber(item.vendor) or 0) * n, "vendor"
    local ah = type(verdict) == "table" and tonumber(verdict.ahNet) or nil
    if ah and ah > best then best, by = ah, "auction" end
    if net > best then return nil end
    return { to = route.to, de = net, best = best, by = by }
end

--- Pure: "Enchanting materials" (the profession's materials, for rows and subjects), or
--- "Mage items" for a class binding.
function Routes.What(route)
    if route.payback then return "Made for them" end -- a payback pick (Paybacks.lua)
    if route.handDown then return "A bigger bag for them" end -- a spare bag to an alt (HandDown.lua)
    if route.foodTo then return ns.Food.NAMES[route.kind] or "Food" end -- a food to an own character (Food.lua)
    if Routes.ItemOf(route) then return ns.Locks.NameOf(Routes.ItemOf(route), route.link) end
    local potions = Routes.PotionsKind(route)
    if potions then return ns.Potions.NAMES[potions] end
    local food = Routes.FoodGroup(route)
    if food then return ns.Food.GROUP_NAMES[food] end
    if route.class then return (ns.Classes.Name(route.class) or tostring(route.class)) .. " items" end
    return (Routes.ProfessionName(route.profession) or "?") .. " materials"
end

function Routes.Key(profession, to)
    return tostring(profession) .. "|" .. tostring(to):lower()
end

--- A saved binding's key: "333|bob" for a profession, "class:MAGE|bob" for a class,
--- "potions:healing|bob" / "potions:mana|bob" for potions, "item:2452|bob" for one item.
function Routes.KeyOf(r)
    if Routes.ItemOf(r) then return Routes.Key("item:" .. Routes.ItemOf(r), r.to) end
    local potions = Routes.PotionsKind(r)
    if potions then return Routes.Key(Routes.POTIONS[potions], r.to) end
    local food = Routes.FoodGroup(r)
    if food then return Routes.Key(Routes.FOOD[food], r.to) end -- "food:tank|bob"
    return Routes.Key(r.class and ("class:" .. tostring(r.class)) or r.profession, r.to)
end

--- Pure: the kind of eater a record is a food binding for ("tank", "fishing", ...: Food.GROUPS), or nil:
--- `food` exactly one of them, and neither a profession, a class nor potions (as Routes.PotionsKind: a
--- record with a profession and a stray `food` is its profession's binding).
function Routes.FoodGroup(route)
    if type(route) ~= "table" or route.profession ~= nil or route.class ~= nil or route.potions ~= nil then return nil end
    local group = route.food
    return type(group) == "string" and Routes.FOOD[group] ~= nil and group or nil
end

--- Pure: is this record a food binding?
function Routes.IsFood(route)
    return Routes.FoodGroup(route) ~= nil
end

--- Pure: the kind of eater that `what`, as Routes.Add takes it, names, or nil.
function Routes.FoodWhat(what)
    for group, name in pairs(Routes.FOOD) do
        if what == name then return group end
    end
    return nil
end

--- Pure: the kind of potions a record is a binding for, "healing" or "mana", or nil: `potions` exactly
--- one of the two, and neither a profession nor a class (Codex review, 2026-12-03: a record with a
--- profession and a stray `potions = "yes"` took potions; such a record is its profession's or its
--- class's binding, as before). The old `potions = true` (both kinds, 0.51 and 0.52) is no binding
--- either: Routes.MigratePotions makes the two of it at login.
function Routes.PotionsKind(route)
    if type(route) ~= "table" or route.profession ~= nil or route.class ~= nil then return nil end
    local kind = route.potions
    return type(kind) == "string" and Routes.POTIONS[kind] ~= nil and kind or nil
end

--- Pure: is this record a potions binding (Healing potions or Mana potions)?
function Routes.IsPotions(route)
    return Routes.PotionsKind(route) ~= nil
end

--- Pure: the kind ("healing" / "mana") that `what`, as Routes.Add takes it, names, or nil.
function Routes.PotionsWhat(what)
    for kind, name in pairs(Routes.POTIONS) do
        if what == name then return kind end
    end
    return nil
end

--- Pure: the class skill (ClassSkills.SKILLS' entry) whose item a class binding takes like a profession
--- binding takes its materials: a locked lockbox for a rogue's binding, a Comprehension scroll for a
--- mage's (`item.classSkill`, Bags from ClassSkills.lua; a CurseForge comment and the operator,
--- 2026-11-20: "Lock boxes can route to rouges for training ... comprehension items to mages"). Nil for
--- anything else. Whatever its price, under the cap when there is one (operator: "Like profession
--- mats"): Routes.Takers skips the class binding's price rule for it. On a rogue or a mage itself the
--- item stays first (Valuation: `neededBy`), as a profession's material does.
--- A class's reagents too (ClassSkills.REAGENTS: a shaman's Fish Oil; operator, 2026-12-02, picks 4A
--- and 5A): the same way, by item ID.
function Routes.SkillItem(route, item)
    if not route.class then return nil end
    local skill = item.classSkill and ns.ClassSkills.SKILLS[item.classSkill] or nil
    if skill and skill.class == route.class then return skill end
    return ns.ClassSkills.Reagent(item.itemID, route.class)
end

--- Pure: the item is one of the binding's profession's primary materials: a trade good of its
--- own subclasses (cloth for Tailoring, herbs for Alchemy), or, for Enchanting, a green or
--- blue weapon or armor piece to disenchant; or a recipe the profession learns. What a profession uses on the side (Tiers.KEEP:
--- an engineer's Linen Cloth, a blacksmith's gems) isn't mailed to a binding (2026-11-07: "only
--- focus on the primary materials ... they can ask or acquire some minor pieces"); it follows
--- the normal rule. A material the bound player's skill (`route.skill`, Routes.Skill) is past
--- (Tiers) doesn't match, unless `tiers` is false or converting it still pays
--- (Tiers.WorthConverting with `priceOf`: the friend converts it); the second return is then true.
--- A guild food or potion rule (Routes.GuildFits) that leaves the item off for the member's level,
--- class or place in the roster doesn't match either; the third return is then true. `anyLevel`: a row's
--- pick, which the level rule doesn't hold ("my click wins").
function Routes.Matches(route, item, tiers, priceOf, anyLevel)
    -- A binding for one item: that item, whatever it is (Routes.Divertible has said it may be mailed at all).
    if Routes.ItemOf(route) then return Routes.ItemOf(route) == tonumber(item.itemID) end
    -- A potions binding: Classic's healing or mana potions by item ID, its own kind only (Potions.lua;
    -- operator, 2026-12-03, pick 1A; 2026-12-04, one binding per kind), a mana potion only for a player
    -- whose class, as known when bound, has mana.
    local potions = Routes.PotionsKind(route)
    if potions then
        if not ns.Potions.Takes(item.itemID, potions, route.toClass) then return false end
        local fits = Routes.GuildFits(route, ns.BestKeep.LEVELS[tonumber(item.itemID) or -1], false, anyLevel)
        return fits, nil, not fits or nil
    end
    -- A food binding: the buffed foods its kind of eater is best served by (item.food, Bags from Food.lua;
    -- operator, 2026-12-09, pick 5A).
    local food = Routes.FoodGroup(route)
    if food then
        if not (type(item.food) == "table" and ns.Food.TierFor(item.food.kind, food) ~= nil) then return false end
        local fits = Routes.GuildFits(route, item.food.level, ns.Food.SKILLS[item.food.kind] ~= nil, anyLevel)
        return fits, nil, not fits or nil
    end
    if route.class then -- a class binding: what only that class may use, and this character can't
        return Routes.SkillItem(route, item) ~= nil
            or ns.Classes.ForOther(item.classes, route.class, item.myClass) == true
    end
    if Routes.TakesGear(route) and Routes.IsGear(item) then return true end
    -- A recipe its profession learns (operator, 2026-11-08: "recipes should go to their respective
    -- profession mappings"); the cap still sends a recipe the auction house pays well for to the bank alt.
    local recipeFor = ns.Valuation.RecipeProfession(item)
    if recipeFor then return recipeFor == tonumber(route.profession) end
    local p = ns.Valuation.PROFESSION_MATS[tonumber(route.profession) or -1]
    if not (p and item.classID == ns.Valuation.TRADE_GOODS and p.subclasses[item.subclassID] == true) then
        return false
    end
    if tiers ~= false and ns.Tiers.Outgrown(route.profession, item.itemID, route.skill)
        and not ns.Tiers.WorthConverting(route.profession, item.itemID, priceOf) then
        return false, true
    end
    return true
end

-- A guild food or potion rule takes a food or a potion only while its member is less than this many
-- levels past it (operator, 2026-12-10, media/guild-food-prototype.html pick 3A: "within two steps of
-- their level": food comes in steps of ten levels). For potions too (operator, the same day, asked "Should
-- guild potion rules use the same 20-level rule as food?": "Yes, keep 20 levels"). Judgement, not measured;
-- docs/ALGORITHM-RESEARCH.md 15.
Routes.GUILD_SPAN = 20

--- Pure: may a guild food or potion rule (`route`: scope "guild", with `member`, `level` and `toClass`
--- from the roster, Routes.Active) take something that needs level `need`? Any other binding: yes.
--- * never for a player the roster doesn't list right now (the template named them when it was taken);
--- * a mana potion never for a member whose class the roster doesn't give (a warrior or a rogue is
---   refused by Potions.Takes before this): what can't be checked doesn't go;
--- * pick 3A: the member is old enough for it, and less than GUILD_SPAN levels past it (`anySpan`: Fishing
---   and Herbalism food, old enough is enough); a level the roster or the item doesn't give: no.
--- `anyLevel` (a row's pick: "my click wins") skips the level rule only.
function Routes.GuildFits(route, need, anySpan, anyLevel)
    if type(route) ~= "table" or route.scope ~= "guild" then return true end
    if route.member ~= true then return false end
    if Routes.PotionsKind(route) == "mana" and route.toClass == nil then return false end
    if anyLevel then return true end
    local level = tonumber(route.level)
    need = tonumber(need)
    if not level or not need or level < need then return false end
    return anySpan == true or level < need + Routes.GUILD_SPAN
end

local function has(ids, profession)
    for _, id in ipairs(ids or {}) do
        if tonumber(id) == tonumber(profession) then return true end
    end
    return false
end

--- Pure: who gets a binding's mail given what the bound player's Mailworthy said (`peer`,
--- or nil): the player when they have the profession or nothing is known, else the first
--- of their characters that has it. Second return: true when it's another character.
function Routes.Crafter(route, peer)
    if route.class or Routes.ItemOf(route) then return route.to, false end -- the player named: they're the class
    if Routes.IsPotions(route) then return route.to, false end -- the player named: they drink them
    if Routes.IsFood(route) or route.foodTo then return route.to, false end -- the player named: they eat it (Food.lua)
    if route.payback then return route.to, false end -- a payback (Paybacks.lua): the character who mailed us
    if route.handDown then return route.to, false end -- a spare bag (HandDown.lua): the alt that could use it
    if not peer or has(peer.professions, route.profession) then return route.to, false end
    for _, c in ipairs(peer.characters or {}) do
        if has(c.professions, route.profession) then return c.name, true end
    end
    return route.to, false
end

--- Where a binding's mail goes right now (Routes.Crafter with the peer heard from).
function Routes.Recipient(route)
    return Routes.Crafter(route, ns.Comms and ns.Comms.Peer(route.to) or nil)
end

-- The guild roster's members by lower-case name (the first of a name wins), with their C_Club member
-- info: it carries profession1ID / profession1Rank, as Blizzard's Communities roster sorts by them.
local function guildRoster()
    local byName = {}
    if call(IsInGuild) ~= true then return byName end
    local club = rawget(_G, "C_Club")
    local clubId = type(club) == "table" and call(club.GetGuildClubId) or nil
    local members = clubId and call(club.GetClubMembers, clubId) or nil
    for _, memberId in ipairs(type(members) == "table" and members or {}) do
        local info = call(club.GetMemberInfo, clubId, memberId)
        if type(info) == "table" and info.name then
            local key = tostring(Routes.Clean(info.name)):lower()
            if byName[key] == nil then byName[key] = info end
        end
    end
    return byName
end

-- The guild roster's rank for a member's primary profession. `cache` (optional): a table that keeps
-- the roster for several calls (Routes.Active: one roster walk per scan, not one per binding).
local function guildSkill(name, profession, cache)
    local roster
    if cache then
        cache.roster = cache.roster or guildRoster()
        roster = cache.roster
    else
        roster = guildRoster()
    end
    local info = roster[name:lower()]
    if not info then return nil end
    if tonumber(info.profession1ID) == profession then return tonumber(info.profession1Rank) end
    if tonumber(info.profession2ID) == profession then return tonumber(info.profession2Rank) end
    return nil
end

-- The guild roster by lower-case name as { level, class (a token) }, from C_Club's member info, or
-- GetGuildRosterInfo where that gives no members (its 4th return the level, its 11th the class token,
-- as guildCandidates reads them). `cache`: as guildSkill's.
local function guildMembers(cache)
    if cache and cache.members then return cache.members end
    local roster
    if cache then
        cache.roster = cache.roster or guildRoster()
        roster = cache.roster
    else
        roster = guildRoster()
    end
    local members = {}
    for key, info in pairs(roster) do
        members[key] = { level = tonumber(info.level), class = ns.Classes.Token(info.classID) }
    end
    if next(members) == nil and call(IsInGuild) == true then
        for i = 1, tonumber((call(GetNumGuildMembers))) or 0 do
            local name, _, _, level, _, _, _, _, _, _, class = call(GetGuildRosterInfo, i)
            local key = name and Routes.Clean(name)
            key = key and key:lower()
            if key and members[key] == nil then
                members[key] = { level = tonumber(level), class = ns.Classes.Token(class) }
            end
        end
    end
    if cache then cache.members = members end
    return members
end

--- A guild member's level and class token as this character's roster gives them right now (each nil
--- when it doesn't), and whether the roster lists them at all: what a guild food or potion rule is
--- checked against (Routes.GuildFits). `cache` (optional): as Routes.Skill's.
function Routes.Member(name, cache)
    name = Routes.Clean(name)
    local m = name and guildMembers(cache)[name:lower()] or nil
    if not m then return nil, nil, false end
    return m.level, m.class, true
end

local function ownSkill(name, profession)
    -- This character (a binding to yourself): its live professions; Characters.Mailable leaves it out
    -- (Codex review, 2026-11-14: a self binding kept what its own skill had outgrown).
    if Routes.IsMe(name) then
        for _, p in ipairs(ns.Characters.Professions() or {}) do
            if tonumber(p.skillLine) == profession then return tonumber(p.rank) end
        end
        return nil
    end
    -- A saved record is data: a professions list that isn't one, or an entry of it that isn't a table, is
    -- skipped (Codex review, 2026-12-06: one damaged entry errored here and took every alt suggestion with it).
    for _, entry in ipairs(ns.Characters.Mailable()) do
        if tostring(entry.name):lower() == name:lower() then
            for _, p in ipairs(type(entry.professions) == "table" and entry.professions or {}) do
                if type(p) == "table" and tonumber(p.skillLine) == profession then return tonumber(p.rank) end
            end
        end
    end
    return nil
end

--- The skill in a binding's profession of the character that gets its mail, or nil when
--- unknown: the highest of what their Mailworthy said (Comms "S2"), this account's own
--- character's last login, and the guild roster (primary professions only). Skill only
--- grows, so the highest is the latest. `cache` (optional, a table): keeps the guild roster between
--- calls (Routes.Active passes one per scan).
function Routes.Skill(route, cache)
    if route.class or Routes.IsPotions(route) or Routes.IsFood(route) or Routes.ItemOf(route) then return nil end
    local to = Routes.Recipient(route)
    local profession = tonumber(route.profession)
    local best
    for _, skill in ipairs({ ns.Comms and ns.Comms.Skill(to, profession) or false, ownSkill(to, profession) or false,
        guildSkill(to, profession, cache) or false }) do
        if skill and (not best or skill > best) then best = skill end
    end
    return best
end

--- Is `name` this character (a binding's recipient, cleaned and case-blind as Mailer.Blocker reads it)?
function Routes.IsMe(name)
    local me = ns.PlayerName and ns.PlayerName()
    if not name or not me then return false end
    return tostring(Routes.Clean(name) or name):lower() == tostring(Routes.Clean(me) or me):lower()
end

local GROUP = { character = 1, account = 2, visit = 2, group = 2, guild = 3 }

-- This account's other characters here, by Util.NameKey.
local function ownAlts()
    local alts = {}
    for _, entry in ipairs(ns.Characters.Mailable()) do
        local key = Util.NameKey(Routes.Clean(entry.name))
        if key then alts[key] = true end
    end
    return alts
end

--- Pure: the bindings of `list` that all take `item`, in the order they get it (a new list; the first is
--- the one Routes.Divert uses):
--- * one for this very item before any for its kind (this character's, then the account's);
--- * this character's, then the account's, then the guild's (this character's win, personal wins);
--- * within one of those the recipient with the lower skill in their profession (`skill`, Routes.Active;
---   operator, 2026-11-07, Blacksmithing and Engineering both taking metal and stone: "Lowest skill
---   first", so both crafters keep levelling), a known skill before an unknown one; else the list's order;
--- * except this account's own characters (`own`) bound for the SAME profession: they stand in that order
---   as one, at the lowest skill among them, and among them the highest skill gets it (operator, 2026-12-23,
---   pick "Highest skill first": "Linen goes to the Tailoring 110 alt until it reaches 115, then to the 34
---   alt. Finishes one crafter first."). One that is past the material (Tiers; it takes it only to convert
---   it, or by a row's pick) comes after those that still use it. As one, because pair by pair it would
---   have no first: own 110 before own 34, own 34 before a friend's 60, the friend's 60 before own 110.
---   So whether a friend or one of your own gets a material is decided as before.
--- `tiers` false: the tier table is off, nobody is past anything.
function Routes.Order(list, item, tiers)
    local rows, groups = {}, {}
    for i, r in ipairs(list or {}) do
        local scope, skill, profession = GROUP[r.scope] or 2, tonumber(r.skill) or math.huge, tonumber(r.profession)
        if Routes.ItemOf(r) then scope = scope - GROUP.guild end
        local row = { r = r, i = i, scope = scope, skill = skill, place = skill, unit = i,
            past = tiers ~= false and profession ~= nil and ns.Tiers.Outgrown(profession, item.itemID, r.skill) }
        if r.own and profession and scope ~= GROUP.guild then
            local id = scope .. "|" .. profession
            local g = groups[id] or {}
            groups[id], row.group = g, g
            -- where its first lowest-skilled member stands, so a tie with anyone else falls as it did before
            if not g.place or skill < g.place then g.place, g.unit = skill, i end
        end
        rows[i] = row
    end
    for _, row in ipairs(rows) do
        if row.group then row.place, row.unit = row.group.place, row.group.unit end
    end
    table.sort(rows, function(a, b)
        if a.scope ~= b.scope then return a.scope < b.scope end
        if a.place ~= b.place then return a.place < b.place end
        if a.unit ~= b.unit then return a.unit < b.unit end
        if a.past ~= b.past then return b.past end
        if a.skill ~= b.skill then -- the same profession's own characters: the highest, an unknown one last
            if a.skill == math.huge or b.skill == math.huge then return b.skill == math.huge end
            return a.skill > b.skill
        end
        return a.i < b.i
    end)
    local out = {}
    for i, row in ipairs(rows) do out[i] = row.r end
    return out
end

--- Pure: divert an item to a binding. `verdict` is Valuation.Evaluate's result for the
--- item, `routes` the active bindings (Routes.Active()). Returns the new verdict, or nil
--- when no binding applies; a second return names the binding whose cap kept the item on
--- the normal rule, a third the binding whose player's skill is past the material (Tiers), a
--- fourth why a piece of gear didn't go to an Enchanting binding whose Gear switch is on
--- (Routes.GearBeaten: disenchanting pays no more than selling it), a fifth, when no binding took it, the
--- guild food or potion rule that left it off for its member's level (Routes.GuildFits).
--- Several bindings taking the item (metal and stone: Blacksmithing and Engineering): the first
--- by Routes.Order; its cap and its Gear switch decide, as if it were the only one.
function Routes.Divert(item, verdict, price, settings, routes)
    if not Routes.Divertible(verdict, price) then return nil end
    -- A binding for this very item, made on this character ("just this item", Moves.AlwaysOffer): the player put it
    -- there past what this character keeps for itself, so it goes past the me-first rules below, as a saved Alt
    -- does. One for all the account's characters doesn't: each of them comes first with what it uses itself.
    local mine = false
    for _, r in ipairs(routes or {}) do
        mine = mine or (r.scope == "character" and Routes.ItemOf(r) ~= nil and Routes.Matches(r, item))
    end
    -- Me first (operator, 2026-11-14: "Make me a profit/level my professions first, then the same to
    -- my friend rules, then the same to my guild rules"): what this character's own professions still
    -- use (Valuation's profession keep, its "on my bank alt" mail, an enchanter's disenchant-here) stays
    -- with it, whatever binding takes the material. The row's button (Routes.Pick) sends it anyway.
    if verdict and verdict.neededBy and not mine then return nil end
    -- A spare bag this character could put on (Valuation's `spareBag` keep, HandDown.lua; operator,
    -- 2026-12-06, pick "It stays": before any binding). The row's button still sends it, but for a bag a binding
    -- naming this character keeps (`forMe` below, as the best potion's; Codex review, 2026-12-26).
    local unit, capUnit = Routes.Units(item, price, settings)
    -- A recipe this character already knows (item.known, Recipes.lua; operator, 2026-11-14: "already
    -- known crafting recipes should continue down regular routing rules"): a binding naming this
    -- character doesn't keep it here; another binding or the regular rules take it.
    local takers, outgrown, levelOff = Routes.Takers(item, verdict, price, unit, routes, settings and settings.tiers,
        settings and settings.priceOf, item.known)
    local route = Routes.Order(takers, item, settings and settings.tiers)[1]
    if not route then return nil, nil, outgrown, nil, levelOff end
    mine = mine and Routes.ItemOf(route) ~= nil -- (a binding naming this character may have come before it)
    if verdict and not mine and (verdict.neededBy or verdict.spareBag and not Routes.IsMe((Routes.Recipient(route)))) then
        return nil
    end
    -- Me first too for the best bandage or potion this character can use (Valuation's `best` keep,
    -- BestKeep.lua; operator, 2026-12-06, pick "Me first"): no binding takes it, a Healing potions or Mana
    -- potions binding neither; the row's button still sends it. A binding naming this character makes it
    -- this character's all the same (Routes.Force: `forMe`), so no pick moves it, as before.
    if verdict and verdict.best and not mine and not Routes.IsMe((Routes.Recipient(route))) then return nil end
    -- The same for a buffed food this character is the best of its account for (Valuation's `food` keep,
    -- Food.lua; operator, 2026-12-09: this character, its account's characters, then the bindings): no
    -- binding takes it, and the row's button still sends it; a binding naming this character makes it this
    -- character's (`forMe`: no pick moves it; Codex review, 2026-12-09: returning before the binding was
    -- known left Bob's binding on the row's switch beside one naming this character).
    if verdict and verdict.food and not mine and not Routes.IsMe((Routes.Recipient(route))) then return nil end
    if route.cap and capUnit and capUnit >= route.cap then return nil, route end
    local beaten = Routes.GearBeaten(route, item, verdict, price, settings)
    if beaten then return nil, nil, outgrown, beaten end
    return Routes.Force(item, route, unit, settings)
end

--- Pure: the bindings of `routes` that take `item`, in their order (Routes.Divert's and Routes.Choices'
--- one filter): its profession's materials or its class's items (Routes.Matches, with `tiers` and
--- `priceOf`); a class binding only with a current auction price when there is a price source (the cap is
--- checked against it: an item without one goes to the bank alt, whatever its route; a disenchant value
--- alone isn't one; Codex review, 2026-11-08), except its class skill's items (Routes.SkillItem: a
--- lockbox, a Comprehension scroll), which go whatever their price like a profession's materials;
--- with `notMe`, never a binding whose recipient is this character. Second return: the first
--- binding whose player's skill is past the material (Tiers).
function Routes.Takers(item, verdict, price, unit, routes, tiers, priceOf, notMe, anyLevel)
    local list, outgrown, levelOff = {}, nil, nil
    for _, r in ipairs(routes or {}) do
        local matches, past, off = Routes.Matches(r, item, tiers, priceOf, anyLevel)
        if off then levelOff = levelOff or r end
        if matches and r.class and not Routes.SkillItem(r, item)
            and not Routes.ClassPriced(verdict, price, unit) then
            matches = false
        end
        if matches and notMe and Routes.IsMe((Routes.Recipient(r))) then matches = false end
        if past then outgrown = outgrown or r end
        if matches then list[#list + 1] = r end
    end
    -- A binding for one item never takes it off a binding that names this character: that one keeps it here (as it
    -- holds a move on the board, Moves.Refused).
    local forMe = false
    for _, r in ipairs(list) do forMe = forMe or Routes.IsMe((Routes.Recipient(r))) end
    for i = forMe and #list or 0, 1, -1 do
        if Routes.ItemOf(list[i]) and not Routes.IsMe((Routes.Recipient(list[i]))) then table.remove(list, i) end
    end
    -- Food bindings: only the ones the food fits best (Food.TierFor: Intellect food to a Caster food
    -- binding before a Healer food one), among the player's own and among the guild's rules apart: a
    -- binding of the player's own comes before any guild rule, however well that one fits (Routes.Order;
    -- operator, 2026-11-14: "then the same to my friend rules, then the same to my guild rules").
    local kind = type(item.food) == "table" and item.food.kind or nil
    if kind then
        local best = {}
        for _, r in ipairs(list) do
            local tier, side = ns.Food.TierFor(kind, Routes.FoodGroup(r)), r.scope == "guild"
            if tier and (not best[side] or tier < best[side]) then best[side] = tier end
        end
        if next(best) ~= nil then
            local kept = {}
            for _, r in ipairs(list) do
                local tier = ns.Food.TierFor(kind, Routes.FoodGroup(r))
                if not tier or tier == best[r.scope == "guild"] then kept[#kept + 1] = r end
            end
            list = kept
        end
    end
    return list, outgrown, levelOff
end

--- Pure: a binding may take an item with this verdict at all: never a hard keep, a pinned item (Pins.lua:
--- it goes to the bank alt, the player asked for exactly that) or after a failed price call (AGENTS safety;
--- Codex review, 2026-11-08). The row's button (Routes.Choices) is held to the same.
function Routes.Divertible(verdict, price)
    if ns.Valuation.HardKeep(verdict) then return false end
    if verdict and (verdict.pinned or verdict.sellPin or verdict.failed) then return false end
    -- A binding naming this character keeps the item here (Routes.Force): no pick moves it (AGENTS Safety).
    if verdict and verdict.forMe then return false end
    if type(price) == "table" and price.failed then return false end
    return true
end

--- Pure: a class binding's price rule (AGENTS: an item without a current auction price goes to the bank
--- alt, never to a class binding): true when it may take the item.
function Routes.ClassPriced(verdict, price, unit)
    return not (Routes.PriceKeep(verdict) or (type(price) == "table" and unit == nil))
end

--- Pure: the current auction unit price (none past the age limit), and the unit price a binding's cap is
--- checked against: the current one; for a recipe an old one too, so a recipe the auction house paid well
--- for isn't given away on a stale price (Codex review, 2026-11-08); for a green or blue piece of gear the
--- vendor price when it is higher (operator, 2026-11-14: "something that vendors or AH for 70s gives me a
--- substantial profit and i would want to sell that instead": a piece with no auction price but a 70s
--- vendor price isn't given to the enchanter under a 50s cap).
function Routes.Units(item, price, settings)
    local unit
    if type(price) == "table" and price.ah ~= nil
        and (price.age == nil or price.age <= (settings and settings.maxAgeDays or math.huge)) then
        -- one price for the item: TSM's market value caps it here too, and a trade good's depth counts
        unit = ns.Valuation.UnitPrice(price, nil, item)
    end
    local capUnit = unit
    if capUnit == nil and ns.Valuation.RecipeProfession(item) and type(price) == "table" and price.ah ~= nil then
        capUnit = ns.Valuation.UnitPrice(price)
    end
    if Routes.IsGear(item) then
        local vendor = tonumber(item.vendor)
        if vendor and vendor > 0 and (capUnit == nil or vendor > capUnit) then capUnit = vendor end
    end
    return unit, capUnit
end

--- Pure: the verdict that mails `item` to `route`'s recipient, past its cap, Gear switch and the profession
--- keep (Divert has checked those; a row pick, Routes.Choices, skips them on purpose). A binding naming
--- this character keeps the item here instead (it is saved for all the account's characters, so on the
--- bound one it names itself: Cooking bound to Androl from another alt, Androl at the mailbox,
--- rl-companion 2026-11-14): not to the bank alt, which would mail it straight back, and never in a mail
--- to this character (Mailer.Blocker). `unit`: the current auction unit price (Routes.Units).
function Routes.Force(item, route, unit, settings)
    local to, crafter = Routes.Recipient(route)
    if Routes.IsMe(to) then
        if Routes.ItemOf(route) then return ns.Valuation.Keep(ns.Valuation.K.oneForMe, { forMe = route.key }) end
        return ns.Valuation.Keep(ns.Valuation.K.forMe, { forMe = route.key }, Routes.What(route))
    end
    local n = item.count or 1
    local skill = Routes.SkillItem(route, item)
    local reason = Routes.What(route) .. " go to " .. tostring(to)
    local one = Routes.ItemOf(route) ~= nil
    if one then reason = "always to " .. tostring(to) .. ": your binding for this item" end
    local guildFood = route.scope == "guild" and Routes.FoodGroup(route) or nil
    if guildFood and type(item.food) == "table" then
        -- A guild food rule's row says the kind of food and why, as an own character's does (operator,
        -- 2026-12-10, pick 7A): "Stamina food: the guild's Tank food rule".
        reason = tostring(ns.Food.NAMES[item.food.kind] or "Food") .. ": the guild's " .. Routes.What(route) .. " rule"
    elseif skill then -- "Lockboxes go to Bob"
        reason = skill.items:sub(1, 1):upper() .. skill.items:sub(2) .. " go to " .. tostring(to)
    elseif ns.Valuation.RecipeProfession(item) and Routes.ProfessionName(route.profession) then
        reason = Routes.ProfessionName(route.profession) .. " recipe goes to " .. tostring(to)
    end
    return {
        action = "mail", route = Routes.ROUTE, to = to, crafter = crafter, key = route.key,
        -- (what is bound item by item shares its mails, as what is moved there once does: no `what`)
        what = not one and Routes.What(route) or nil, one = one or nil,
        reason = reason,
        vendor = (item.vendor or 0) * n, postage = (settings and settings.postage or 30) * (item.stacks or 1),
        ahUnit = unit,
        -- A guild template rule's mail (Guild.Rules): the mail log tags it and the guild contributions
        -- count it (Contributions.lua); personal and class bindings carry none.
        -- `what`: a food or potion rule's kind ("food:tank", Guild.ExtraWhat), which has no profession.
        guild = route.scope == "guild" and { key = route.guildKey, profession = tonumber(route.profession),
            what = ns.Guild and ns.Guild.ExtraWhat(route) or nil, rev = tonumber(route.rev) } or nil,
    }
end

-- Row picks (this mailbox visit) ------------------------------------------------------
-- The button on each row of the mailbox window (operator, 2026-11-14: "i want to click next to that
-- copper bar and toggle it to 2) click again and toggles it to 3) ... so with 2 clicks it would actually
-- route the copper bar to Jold for that round of sending"): the item goes where the player picked, for
-- this visit (cleared at MAIL_CLOSED, like Skip once). The choices are the item's own verdict ("mine":
-- keep / AH / DE / V / bank) and each binding whose profession or class takes it, friends' before the
-- guild's (Routes.Order). A pick wins over the profession keep, the binding's price cap, its Gear switch
-- and the tier table (operator: "my click wins"), never over a hard keep, a pin, a failed price call, a
-- class binding's price rule, Return to sender or a binding naming this character.

Routes.MINE = "mine"
-- Here or on the alt (operator, 2026-11-21: "For the bank here vs bank alt items, i want the item to still
-- appear in the UI at the mailbox ... I want to be able to click a toggle between Here/Alt"; "can this use
-- the same ui interaction that the other toggle does, the me/friend/guild toggle? i want the ui to be
-- uniform"): on a bank-here row (BH) the item's own rule is "Here", and Alt, after it, mails it to the bank
-- alt this visit, as a bank pin would. Bindings' keys never take this value (Routes.Key: "<profession>|<name>").
Routes.ALT = "alt"
Routes.HERE = "here" -- a banked row's own rule, with Routes.ALT (Routes.BankBase); never a pick state
local picks = {} -- item link -> Routes.MINE, Routes.ALT or a binding's key

--- Pure: the bindings a row's button can send `item` to, in order (Routes.Order): those whose
--- profession or class takes it (the tier table aside), not naming this character. `verdict` is the
--- item's own (Valuation.Evaluate's, before any binding); none for what no binding may take.
function Routes.Choices(item, verdict, price, settings, routes)
    if not Routes.Divertible(verdict, price) then return {} end
    -- A class skill's item (a rogue's lockbox) that a binding names this character for: on that
    -- character Valuation keeps it first (`neededBy`), so Routes.Divert never reaches the binding and
    -- `forMe` isn't set; no pick moves it all the same (AGENTS Safety; Codex review, 2026-11-20).
    -- So too a binding for this very item (Codex review, 2026-12-26: "Wool Cloth to Penny" from another alt, and on
    -- Penny, whose Tailoring keeps it, the Friend segment mailed it to Bob).
    for _, r in ipairs(routes or {}) do
        local one = Routes.ItemOf(r) ~= nil and Routes.Matches(r, item)
        if (one or Routes.SkillItem(r, item)) and Routes.IsMe((Routes.Recipient(r))) then return {} end
    end
    local unit = Routes.Units(item, price, settings)
    local list = Routes.Takers(item, verdict, price, unit, routes, false, nil, true, true)
    table.sort(list, function(a, b) return tostring(a.key) < tostring(b.key) end) -- what Order leaves tied
    return Routes.Order(list, item, settings and settings.tiers)
end

--- Pure: a verdict for what this character banks itself (BH): a bank-here pin, or what its own profession
--- still uses (Valuation.BankForCraft). Its row's own rule is "Here".
function Routes.BankHere(verdict)
    if type(verdict) ~= "table" then return false end
    return ns.Valuation.BankForCraft(verdict)
        or (verdict.pinned == true and ns.Valuation.Is(verdict, ns.Valuation.K.pinHere))
end

--- Pure: a bank-here row's Alt (Routes.ALT) may mail `item` to the bank alt this visit: a BH verdict
--- (Routes.BankHere), a bank alt that takes this visit's mail (`settings.hold` nil: one is saved, it is
--- not this character and it isn't skipped), the item's data loaded, and never a hard keep, a failed price
--- call or a binding naming this character (AGENTS Safety: as for a bank pin; `routes`, the bindings in
--- force: one for the item's profession or class that names this character keeps it, tier table aside, as
--- the account's other characters mail it here; Codex review, 2026-11-21: Valuation keeps the material
--- for the profession first, so `forMe` isn't set). A tag's scan (`settings.forTags`) offers it too, so
--- the bag tag follows the pick.
function Routes.AltOffered(item, verdict, price, settings, routes)
    if not Routes.BankHere(verdict) or (settings and settings.hold) then return false end
    if ns.Valuation.HardKeep(verdict) or verdict.failed or verdict.forMe then return false end
    if type(price) == "table" and price.failed then return false end
    if type(item) ~= "table" or item.vendor == nil then return false end
    for _, r in ipairs(routes or {}) do
        if Routes.IsMe((Routes.Recipient(r))) and Routes.Matches(r, item, false) then return false end
    end
    return true
end

--- Pure: the verdict that mails `item` to the bank alt for a row's Alt (Routes.AltOffered), as a bank pin's
--- (Valuation.Evaluate, `item.pin` "bank"): banked there. `altPick` keeps the send switches off it, as off a
--- pin (Bags.ApplySendSwitches): the player asked for exactly this. Its gain and auction unit price are the
--- item's own rule's without the bank-here pin and the profession keep (Codex review, 2026-11-21: a priced
--- bar was totalled as "no auction price yet"); none when that rule has none.
function Routes.ToBankAlt(item, settings, price)
    local plain = ns.Valuation.WithoutProfessions(settings)
    local unpinned = {}
    for k, v in pairs(item) do unpinned[k] = v end
    unpinned.pin = nil
    local normal = ns.Valuation.Evaluate(unpinned, price, plain)
    return { action = "mail", route = "bank", reason = "bank: you picked Alt", altPick = true,
        listRoute = (normal.action == "mail" and normal.route ~= "bank" and normal.route) or normal.listRoute or "common",
        -- A long shot (Valuation.LongShot) has no gain of its own: banked, it is worth what the median says,
        -- as before that rule (Codex review, 2026-11-30: with none it was totalled as "no price yet").
        gain = normal.gain or (normal.longShot and normal.longShot.atMedian), ahUnit = normal.ahUnit,
        vendor = (item.vendor or 0) * (item.count or 1), postage = (settings and settings.postage or 0) * (item.stacks or 1) }
end

-- A kept row's AH (operator, 2026-12-10, picks 1A and 2B on media/route-override-prototype.html: "I saw
-- it showed BH and there wasnt an easy way to override that and send it to auction"): a third place on
-- a banked row's switch, Here | Alt | AH. AH mails the item to the bank alt to be sold, for this visit
-- only (a pick, like a binding's: cleared at MAIL_CLOSED), where Here and Alt are remembered. On a
-- material a profession keeps, a price spike (Valuation.Spike) picks it by itself (Bags' `decide`).
Routes.AH = "ah"

--- Pure: may a banked row's AH (Routes.AH) mail `item` to the bank alt to be sold: a banked verdict
--- (Routes.BankBase: BH, or a material its profession's switch mails), a price source and a price call
--- that didn't fail, and a row's Alt's other limits (Routes.AltOffered: a bank alt that takes this visit's
--- mail, the item's data loaded, never a hard keep or a binding naming this character).
function Routes.SellOffered(item, verdict, price, settings, routes)
    if type(price) ~= "table" or price.failed then return false end
    if not Routes.BankBase(verdict) or (settings and settings.hold) then return false end
    if ns.Valuation.HardKeep(verdict) or verdict.failed or verdict.forMe then return false end
    if type(item) ~= "table" or item.vendor == nil then return false end
    for _, r in ipairs(routes or {}) do
        if Routes.IsMe((Routes.Recipient(r))) and Routes.Matches(r, item, false) then return false end
    end
    return true
end

--- Pure: the AH place on a banked row's switch (a choice, after the bindings: `ah`, key Routes.AH), or
--- nil when it isn't offered. `spike`: the price spike on it (Valuation.Spike), only for a material a
--- profession keeps (never a bank-here pin: the player's own decision).
function Routes.SellChoice(item, verdict, price, settings, routes)
    if not Routes.SellOffered(item, verdict, price, settings, routes) then return nil end
    local crafted = verdict.neededBy ~= nil and not verdict.pinned
    return { key = Routes.AH, ah = true, scope = "ah", label = "AH",
        spike = crafted and ns.Valuation.Spike(item, price, settings) or nil }
end

--- Pure: the verdict that mails `item` to the bank alt to be sold (a row's AH, or a spike's own move):
--- route "ah". Its figures are the item's own rule's without the profession keep and the bank-here pin
--- (as Routes.ToBankAlt), or the spike's when there is one (`spike`: today's price, where the rule
--- counts the median). No gain when the rule has none to stand behind (the row then shows none).
function Routes.ToAuction(item, settings, price, spike)
    local plain = ns.Valuation.WithoutProfessions(settings)
    local unpinned = {}
    for k, v in pairs(item) do unpinned[k] = v end
    unpinned.pin = nil
    local normal = ns.Valuation.Evaluate(unpinned, price, plain)
    local sells = normal.action == "mail" and normal.route == "ah" and not normal.longShot
    local r = { action = "mail", route = "ah", sell = true, reason = "auction house: you picked AH",
        vendor = (item.vendor or 0) * (item.count or 1), postage = (settings and settings.postage or 0) * (item.stacks or 1),
        ahUnit = normal.ahUnit, deposit = normal.deposit, depositCounted = normal.depositCounted,
        gain = sells and normal.gain or nil, threshold = normal.threshold }
    if spike then
        r.spike, r.ahUnit, r.usual = spike, spike.unit, spike.usual
        r.deposit, r.depositCounted, r.gain = spike.deposit, spike.depositCounted, spike.gain
    end
    return r
end

--- Pure: where an item's own rule banks it: "here" (BH: Routes.BankHere), Routes.ALT (its profession's
--- switch sends it to the bank alt to hold: Valuation's `craftBank`), or nil for a row that isn't
--- banked. Such a row's switch says Here | Alt, and the side that isn't its own rule is saved for this
--- character (BankWhere.lua), not picked for one visit.
function Routes.BankBase(verdict)
    if type(verdict) ~= "table" then return nil end
    if verdict.craftBank == true and verdict.action == "mail" then return Routes.ALT end
    return Routes.BankHere(verdict) and Routes.HERE or nil
end

--- Pure: the verdict that keeps `item` to bank on this character although its profession's switch
--- sends its materials to the bank alt (a row's saved Here, BankWhere): the item's own rule with that
--- switch on Here, so every hard keep, pin and price rule still comes first.
function Routes.ToBankHere(item, settings, price)
    local v = ns.Valuation.Evaluate(item, price, ns.Valuation.AltAsHere(settings))
    v.remembered = true
    return v
end

--- Pure: a row's states in the order its button cycles them: the item's own (Routes.MINE), then Alt when
--- offered (`alt`: Routes.AltOffered), then each binding (Routes.Choices). One state: nothing to pick.
function Routes.PickStates(choices, alt)
    local states = { Routes.MINE }
    if alt then states[#states + 1] = Routes.ALT end
    for _, r in ipairs(choices or {}) do states[#states + 1] = r.key end
    return states
end

--- Pure: the state after `current` (Routes.MINE, Routes.ALT or a key) in Routes.PickStates: what one press
--- of the row's button picks. Nil when there is nothing to pick between.
function Routes.NextPick(current, choices, alt)
    local states = Routes.PickStates(choices, alt)
    if #states < 2 then return nil end
    for i, s in ipairs(states) do
        if s == current then return states[i % #states + 1] end
    end
    return states[1]
end

--- Pure: what a valued item's pick is kept by: its link, or for a share of a spare bag's stacks its own
--- key (`item.pickKey`, Bags' planBags: one row stays, another goes to an alt, each with its switch).
function Routes.PickKey(item)
    return type(item) == "table" and (item.pickKey or item.link) or nil
end

function Routes.Pick(link, state)
    if not link then return end
    picks[link] = state
    ns.Bags.InputsChanged("pick")
end

--- Set a row's switch to `state` (Routes.MINE, Routes.ALT or a binding's key) for a valued item
--- (Bags.Evaluate's: `item.bankRow`, `item.bankFor`). On a banked row (Routes.BankBase) Here and Alt are
--- saved for this character (BankWhere: the side that isn't the item's own rule; its own side forgets
--- the saved one) and the visit's pick is dropped; a binding, and Me on any other row, is picked for
--- this visit as before (Routes.Pick). Returns, for a saved side, { itemID, link, where, before (the
--- entry it replaced), pick (the visit's pick it dropped, for an Undo), profession = { id, name } or nil };
--- nil for a visit's pick or when nothing was saved (a send is running).
function Routes.Choose(item, state, how)
    if type(item) ~= "table" or not item.link then return nil end
    ns.Moves.Drop(Routes.PickKey(item)) -- moved on the Leather board before: the switch is the later word
    -- Held for another character (Held.lua): Me releases it to its own rule, Held holds it again; saved.
    if state == ns.Held.KEY or item.pickState == ns.Held.KEY then
        ns.Held.Release(item.itemID, state ~= ns.Held.KEY)
        return nil
    end
    -- (with a binding for this very item on a banked row, Here and Alt are picks for the visit too: a side saved
    -- would say nothing against the binding)
    if item.bankRow and not item.one and (state == Routes.MINE or state == Routes.ALT) then
        local where = state == Routes.ALT and Routes.ALT or Routes.HERE
        -- While a price spike would move it to the auction house by itself (`item.spike`, Bags' `decide`),
        -- neither side is its own rule: the side pressed is saved, and holds it there through the spike.
        local own = not item.spike and item.bankRow or nil
        local ok, before = ns.BankWhere.Set(item.itemID, where ~= own and where or nil, item.link,
            item.bankFor and item.bankFor.id, how or "row")
        if not ok then return nil end
        local dropped = picks[Routes.PickKey(item)]
        if dropped ~= nil then Routes.Pick(Routes.PickKey(item), nil) end
        return { itemID = item.itemID, link = item.link, where = where, before = before, pick = dropped,
            profession = item.bankFor }
    end
    -- AH on a banked row: this visit's pick. A side saved to hold it through a spike (the row's own side,
    -- above) is forgotten with it, so the next spike moves it again; a saved other side stays.
    if state == Routes.AH and item.bankRow and ns.BankWhere.Get(item.itemID) == item.bankRow then
        if not ns.BankWhere.Set(item.itemID, nil, item.link, item.bankFor and item.bankFor.id, how or "row") then return nil end
    end
    Routes.Pick(Routes.PickKey(item), state)
    return nil
end
--- The pick kept by `link` (an item's link, or Routes.PickKey's key for a spare bag's share).
function Routes.Picked(link) return link and picks[link] or nil end
function Routes.ClearPicks() picks = {} end

--- Pure: a row's state as its button names it: "Me" for the item's own verdict ("Here" on a bank-here
--- row, `here`: Routes.BankHere), "Alt" for the bank alt (Routes.ALT), "Friend" for the player's own
--- binding (this character's or all of them), "Guild" for a guild template rule, the first name of the
--- player a payback goes back to or of the alt a spare bag is handed down to (HandDown.lua).
function Routes.PickLabel(state, choices, here)
    if state == Routes.ALT then return "Alt" end
    if state == nil or state == Routes.MINE then return here and "Here" or "Me" end
    for _, r in ipairs(choices or {}) do
        if r.key == state then
            if r.held then return ns.Held.LABEL end -- stored here for another character (Held.lua)
            if r.ah then return "AH" end -- a kept row's way to the auction house (Routes.SellChoice)
            if r.payback then return r.label or "Back" end -- the player paid back's first name (Paybacks.lua)
            if r.handDown then return r.label or "Alt" end -- the alt's first name (HandDown.lua)
            return r.scope == "guild" and "Guild" or "Friend"
        end
    end
    return here and "Here" or "Me"
end

-- Saved bindings ----------------------------------------------------------------

local function withKeys(list, scope)
    local out = {}
    for _, r in ipairs(list) do
        if type(r) == "table" and r.to
            and (r.profession or r.class or Routes.IsPotions(r) or Routes.IsFood(r) or Routes.ItemOf(r)) then
            local copy = {}
            for k, v in pairs(r) do copy[k] = v end
            copy.scope, copy.key = scope, Routes.KeyOf(r)
            out[#out + 1] = copy
        end
    end
    return out
end

local temp = {} -- short-lived bindings (Routes.TEMP), in the order they were made

local function tempCopies()
    local out = {}
    for _, r in ipairs(temp) do
        local copy = {}
        for k, v in pairs(r) do copy[k] = v end
        out[#out + 1] = copy
    end
    return out
end

local function tempIndex(key)
    for i, r in ipairs(temp) do
        if r.key == key then return i end
    end
    return nil
end

--- The player's own bindings (the friends window's): this character's, then the account's.
function Routes.Personal()
    local list = withKeys(charList(), "character")
    for _, r in ipairs(withKeys(accountList(), "account")) do list[#list + 1] = r end
    return list
end

--- Every binding that applies to this character: this character's first, then the
--- account's for this realm + faction, then the short-lived ones from a suggestion (Routes.TEMP), then
--- the guild template's rules while the player has them on (Guild.Rules: personal bindings and this
--- character's professions come first).
--- Each carries `scope` ("character" / "account" / "visit" / "group" / "guild") and `key`.
function Routes.List()
    local list = Routes.Personal()
    for _, r in ipairs(tempCopies()) do list[#list + 1] = r end
    if ns.Guild then
        for _, r in ipairs(ns.Guild.Rules(list)) do list[#list + 1] = r end
    end
    return list
end

function Routes.Count() return #Routes.List() end

--- The bindings in force for this mailbox visit (not skipped once), each with the
--- recipient's `skill` (Routes.Skill) for the material tiers. The guild roster is walked once for
--- all of them (every bag scan calls this).
--- `own`: its mail goes to one of this account's characters (Routes.Order: your own alts of one profession).
function Routes.Active()
    local list, cache = {}, {}
    local alts = ownAlts()
    for _, r in ipairs(Routes.List()) do
        if not skipped[r.key] then
            r.skill = Routes.Skill(r, cache)
            local to = Routes.Recipient(r)
            r.own = (Routes.IsMe(to) or alts[Util.NameKey(Routes.Clean(to)) or ""] == true) or nil
            -- A guild food or potion rule (Guild.Rules): the member's level and class are the roster's now.
            if r.scope == "guild" and (Routes.IsFood(r) or Routes.IsPotions(r)) then
                r.level, r.toClass, r.member = Routes.Member(r.to, cache)
            end
            list[#list + 1] = r
        end
    end
    return list
end

local function find(key)
    for _, scope in ipairs({ "character", "account" }) do
        local list = listFor(scope)
        for i, r in ipairs(list) do
            if type(r) == "table" and Routes.KeyOf(r) == key then return list, i, r, scope end
        end
    end
    return nil
end

function Routes.Get(key)
    local _, _, r, scope = find(key)
    if not r then
        local i = tempIndex(key)
        if not i then return nil end
        local copy = {}
        for k, v in pairs(temp[i]) do copy[k] = v end
        return copy
    end
    local copy = {}
    for k, v in pairs(r) do copy[k] = v end
    copy.scope, copy.key = scope, key
    return copy
end

--- Add a binding. `what`: a crafting profession's skill line ID, a class token ("MAGE") for
--- a class binding, Routes.POTIONS.healing / Routes.POTIONS.mana for a potions binding, or Routes.FOOD[group]
--- for a food binding (Food.GROUPS). opts: scope
--- ("account" default / "character"), cap (copper; false = none), gear (an Enchanting binding's Gear
--- switch: nil = on, Routes.NewGear; false = every piece), class (a potions binding: the bound player's
--- class when it is known, saved as `toClass`: no Mana potions binding for a warrior or a rogue).
--- Returns the binding, or nil and why.
function Routes.Add(name, what, opts)
    opts = opts or {}
    name = Routes.Clean(name)
    if not name then return nil, "no name" end
    -- A binding to yourself (operator, 2026-11-14: "i dont yet have leather working but i plan on picking
    -- it up but its defaulting to my guild rule"): this character keeps the materials (Routes.Force), the
    -- guild's rule for that profession is left out ("personal wins", Guild.Rules), and with "All my
    -- characters" the others mail them here. Not for a class: this character's class items are its own.
    local toSelf = Routes.IsMe(name)
    local profession, class, potions = tonumber(what), nil, Routes.PotionsWhat(what)
    local food = Routes.FoodWhat(what)
    local toClass
    if food then
        profession = nil -- (a binding to yourself: your other characters mail that kind of food here)
        toClass = toSelf and ns.Classes.Mine() or (opts.class and ns.Classes.Token(opts.class)) or nil
    elseif potions then
        profession = nil -- (a binding to yourself: your other characters mail their potions here)
        toClass = toSelf and ns.Classes.Mine() or (opts.class and ns.Classes.Token(opts.class)) or nil
        -- No Mana potions binding for a warrior or a rogue (operator, 2026-12-04: "No Mana row for them").
        if not ns.Potions.Offered(potions, toClass) then
            return nil, "a " .. tostring(ns.Classes.Name(toClass) or toClass):lower() .. " has no mana"
        end
    elseif not profession then
        class = type(what) == "string" and ns.Classes.Token(what) or nil
        if not class then return nil, "not a crafting profession or a class" end
        if toSelf then return nil, "a class binding to this character means nothing" end
    elseif not Routes.ProfessionName(profession) then
        return nil, "not a crafting profession"
    end
    local route = { to = name, profession = profession, class = class,
        cap = opts.cap == nil and Routes.DEFAULT_CAP or (opts.cap or nil), at = Util.Now() }
    if potions then route.potions, route.toClass = potions, toClass end
    if food then route.food, route.toClass = food, toClass end
    if opts.gear ~= false then route.gear = Routes.NewGear(profession) end
    local key = Routes.KeyOf(route)
    if find(key) then return nil, "already bound" end
    local scope = opts.scope == "character" and "character" or "account"
    local list = listFor(scope)
    if #list >= Routes.MAX then return nil, Routes.FULL end
    local i = tempIndex(key)
    if i then table.remove(temp, i) end -- bound for good: the short-lived one goes (only once it is saved)
    list[#list + 1] = route
    ns.Log.Add("routes", "bound %s to %s (%s)", Routes.What(route), name, scope)
    ns.Bags.InputsChanged("routes")
    return Routes.Get(key)
end

--- Bind one item to a player ("just this item" on the Leather board; made on the player's press like any binding).
--- `scope` "account", or "character" for one this character would otherwise keep for itself (Routes.Divert). No price
--- cap: the player named the item (the Mail routing window can give it one). Returns the binding, or nil and why.
function Routes.AddItem(name, itemID, link, scope)
    name, itemID = Routes.Clean(name), tonumber(itemID)
    if not (name and itemID) then return nil, "no name" end
    if Routes.IsMe(name) then return nil, "that's this character" end
    local route = { to = name, item = itemID, link = link, at = Util.Now() }
    local key = Routes.KeyOf(route)
    if find(key) then return nil, "already bound" end
    local list = listFor(scope)
    if #list >= Routes.MAX then return nil, Routes.FULL end
    list[#list + 1] = route
    ns.Log.Add("routes", "bound %s to %s (%s)", tostring(link or itemID), name, tostring(scope))
    ns.Bags.InputsChanged("routes")
    return Routes.Get(key)
end

--- Drop every binding for this one item (one rule per item: a new one takes its place). Returns what puts them back,
--- or nil when there was none.
function Routes.DropItem(itemID)
    local gone = {}
    for _, scope in ipairs({ "character", "account" }) do
        local list = listFor(scope)
        for i = #list, 1, -1 do
            if Routes.ItemOf(list[i]) == tonumber(itemID) then gone[#gone + 1] = { list, table.remove(list, i) } end
        end
    end
    if #gone == 0 then return nil end
    ns.Bags.InputsChanged("routes")
    return function()
        for _, g in ipairs(gone) do table.insert(g[1], g[2]) end
        ns.Bags.InputsChanged("routes")
    end
end

function Routes.Remove(key)
    local list, i, r = find(key)
    if not list then
        local t = tempIndex(key)
        if not t then return false end
        r = table.remove(temp, t)
        skipped[key] = nil
        ns.Log.Add("routes", "unbound %s to %s (%s)", Routes.What(r), r.to, r.scope)
        ns.Bags.InputsChanged("routes")
        return true
    end
    table.remove(list, i)
    skipped[key] = nil
    ns.Log.Add("routes", "unbound %s to %s", Routes.What(r), r.to)
    ns.Bags.InputsChanged("routes")
    return true
end

--- Add a short-lived binding from a suggestion: `scope` "visit" (until the mailbox closes) or "group"
--- (while `name` is in the player's group). A crafting profession only, never this character, never
--- one already bound. Returns the binding, or nil and why. Same rules as any binding: Routes.Divert
--- takes it like an account binding (hard keeps, cap, tiers, me first).
function Routes.AddTemp(name, profession, scope)
    name = Routes.Clean(name)
    profession = tonumber(profession)
    if not name then return nil, "no name" end
    if not Routes.TEMP[scope] then return nil, "not a short-lived scope" end
    if not (profession and Routes.ProfessionName(profession)) then return nil, "not a crafting profession" end
    if Routes.IsMe(name) then return nil, "that's this character" end
    if scope == "group" and not Routes.InGroup(name) then return nil, "not in your group" end
    local route = { to = name, profession = profession, cap = Routes.DEFAULT_CAP, gear = Routes.NewGear(profession),
        at = Util.Now(), scope = scope }
    route.key = Routes.KeyOf(route)
    if find(route.key) or tempIndex(route.key) then return nil, "already bound" end
    temp[#temp + 1] = route
    ns.Log.Add("routes", "bound %s to %s (%s)", Routes.What(route), name, scope)
    ns.Bags.InputsChanged("routes")
    return Routes.Get(route.key)
end

--- Drop the short-lived bindings of one scope, or those `keep(route)` says no to. Returns how many went.
local function dropTemp(test)
    local n = 0
    for i = #temp, 1, -1 do
        if test(temp[i]) then
            local r = table.remove(temp, i)
            skipped[r.key] = nil
            ns.Log.Add("routes", "%s to %s ended (%s)", Routes.What(r), r.to, r.scope)
            n = n + 1
        end
    end
    if n > 0 then ns.Bags.InputsChanged("routes") end
    return n
end

--- The names in the player's group right now (lower case), or an empty table when not grouped.
function Routes.GroupNames()
    local names = {}
    local n = tonumber((call(GetNumGroupMembers))) or 0
    local raid = call(IsInRaid) == true
    for i = 1, n do
        local unit = raid and ("raid" .. i) or ("party" .. (i - 1))
        if unit ~= "party0" then
            local name = Routes.Clean(call(GetUnitName, unit, true) or call(UnitName, unit))
            if name then names[name:lower()] = true end
        end
    end
    return names
end

--- Is `name` in the player's group?
function Routes.InGroup(name)
    local key = Util.NameKey(Routes.Clean(name))
    return key ~= nil and Routes.GroupNames()[key] == true
end

--- The group changed: a "while grouped" binding ends once its player isn't in it. Not while a send
--- runs (Codex review, 2026-11-22): nothing changes the list during a run (AGENTS.md: what was previewed is
--- what is sent), so the run the player pressed Send on finishes as previewed and the binding ends after
--- it (Mailer.OnChanged checks again).
local groupPending = false
function Routes.GroupChanged()
    if ns.Mailer and ns.Mailer.Busy() then
        groupPending = true
        return 0
    end
    groupPending = false
    local names = Routes.GroupNames()
    return dropTemp(function(r) return r.scope == "group" and not names[tostring(r.to):lower()] end)
end

--- A run ended: a group change that came during it applies now.
function Routes.AfterRun()
    if groupPending and ns.Mailer and not ns.Mailer.Busy() then Routes.GroupChanged() end
end

--- The short-lived bindings in force, for specs and the report.
function Routes.Temp() return tempCopies() end
function Routes.ClearTemp() temp = {} end

--- Move a binding between "account" and "character". Returns true, or false and, when that list is full, why.
function Routes.SetScope(key, scope)
    local list, i, r, current = find(key)
    if not list or current == scope or not Routes.SCOPES[scope] then return false end
    local target = listFor(scope)
    if #target >= Routes.MAX then return false, Routes.FULL end
    table.remove(list, i)
    target[#target + 1] = r
    ns.Log.Add("routes", "%s to %s now %s", Routes.What(r), r.to, scope)
    ns.Bags.InputsChanged("routes")
    return true
end

function Routes.ToggleScope(key)
    local r = Routes.Get(key)
    if not r then return false end
    return Routes.SetScope(key, r.scope == "account" and "character" or "account")
end

--- Pure: the next cap in direction +1 / -1; past the top step the cap goes (nil = none).
function Routes.NextCap(cap, dir)
    local steps = Routes.CAP_STEPS
    if cap == nil then
        if dir > 0 then return nil end
        return steps[#steps]
    end
    local i, nearest = 1, math.huge
    for j, v in ipairs(steps) do
        if math.abs(v - cap) < nearest then i, nearest = j, math.abs(v - cap) end
    end
    if dir > 0 then return steps[i + 1] end -- nil past the last step: no cap
    return steps[math.max(1, i - 1)]
end

--- A binding to change in place: a saved one, or a short-lived one (its cap and Gear switch hold for its life).
local function editable(key)
    local _, _, r = find(key)
    if r then return r end
    local i = tempIndex(key)
    return i and temp[i] or nil
end

function Routes.StepCap(key, dir)
    local r = editable(key)
    if not r then return end
    r.cap = Routes.NextCap(r.cap, dir)
    ns.Log.Add("routes", "%s to %s: cap %s", Routes.What(r), r.to, r.cap and ns.Valuation.Money(r.cap) or "none")
    ns.Bags.InputsChanged("routes")
end

--- Flip an Enchanting binding's Gear switch (Routes.GEAR_DE / every piece). Returns true when
--- the binding has one.
function Routes.ToggleGear(key)
    local r = editable(key)
    if not Routes.TakesGear(r) then return false end
    r.gear = r.gear ~= Routes.GEAR_DE and Routes.GEAR_DE or nil
    ns.Log.Add("routes", "%s to %s: %s", Routes.What(r), r.to, Routes.GearText(r))
    ns.Bags.InputsChanged("routes")
    return true
end

--- Pure: "to my alt at 10s each or more" / "no price cap".
function Routes.CapText(route)
    if not route.cap then return "no price cap" end
    return "to my alt at " .. ns.Valuation.Money(route.cap) .. " each or more"
end

--- Pure: "Enchanting materials to Bob Surname".
function Routes.Describe(route)
    return Routes.What(route) .. " to " .. tostring(route.to)
end

-- Skip once (this mailbox visit) --------------------------------------------------

function Routes.SkipOnce(key)
    for _, r in ipairs(Routes.List()) do
        if r.key == key then skipped[key] = true end
    end
    ns.Bags.InputsChanged("skip")
end

function Routes.Unskip(key)
    skipped[key] = nil
    ns.Bags.InputsChanged("skip")
end
function Routes.Skipped(key) return skipped[key] == true end
function Routes.ClearSkips() skipped = {} end

ns.On("MAIL_CLOSED", function()
    Routes.ClearSkips()
    Routes.ClearPicks()
    dropTemp(function(r) return r.scope == "visit" end)
    ns.Bags.InputsChanged("visit over", true)
end)

ns.On("GROUP_ROSTER_UPDATE", function() Routes.GroupChanged() end)
--- Pure: one saved list with every old Potions binding (0.51, 0.52: `potions = true`, healing and mana
--- potions to one player) made into the two it stands for (operator, 2026-12-04: "Split it in two"):
--- Healing potions and Mana potions to that player, where it was in the list, with its cap, date and
--- class; healing only for a warrior or a rogue (who got no mana potions before either). One the list
--- already holds isn't made twice. A record with a profession or a class is that binding, as before. The
--- split may leave the list one over Routes.MAX: nothing is dropped (what was mailed before still is),
--- and nothing more can be added until one is removed. Returns the number of bindings it split.
function Routes.SplitPotions(list)
    if type(list) ~= "table" then return 0 end
    local have, split = {}, 0
    for _, r in ipairs(list) do
        if Routes.IsPotions(r) and r.to then have[Routes.KeyOf(r)] = true end
    end
    local i = 1
    while i <= #list do
        local r = list[i]
        if type(r) == "table" and r.potions == true and r.profession == nil and r.class == nil and r.to then
            table.remove(list, i)
            split = split + 1
            for _, kind in ipairs(ns.Potions.KINDS) do
                local copy = {}
                for k, v in pairs(r) do copy[k] = v end
                copy.potions = kind
                local key = Routes.KeyOf(copy)
                if ns.Potions.Offered(kind, r.toClass) and not have[key] then
                    have[key] = true
                    table.insert(list, i, copy)
                    i = i + 1
                end
            end
        else
            i = i + 1
        end
    end
    return split
end

--- Split the old Potions bindings of this character and of every realm of the account (login).
function Routes.MigratePotions()
    local split = Routes.SplitPotions(MailworthyCharDB and MailworthyCharDB.routes)
    for _, list in pairs(Util.Table(MailworthyDB and MailworthyDB.routes)) do
        split = split + Routes.SplitPotions(list)
    end
    if split > 0 then
        ns.Log.Add("routes", "%d Potions binding(s) split into Healing potions and Mana potions", split)
        ns.Bags.InputsChanged("routes")
    end
    return split
end

ns.On("PLAYER_LOGIN", function()
    Routes.MigratePotions()
    ns.Mailer.OnChanged(Routes.AfterRun)
end)

-- Candidates: who can be bound ------------------------------------------------------

local function presenceOnline(presence)
    local enum = rawget(_G, "Enum")
    local p = type(enum) == "table" and enum.ClubMemberPresence or {}
    local offline, unknown = p.Offline or 3, p.Unknown or 0
    return presence ~= nil and presence ~= offline and presence ~= unknown
end

local function addCandidate(list, byName, c)
    c.name = Routes.Clean(c.name)
    if not c.name or c.name:lower() == tostring(ns.PlayerName()):lower() then return end
    local entry = byName[c.name:lower()]
    if not entry then
        entry = { name = c.name, sources = {}, professions = {}, professionSet = {}, online = false }
        byName[c.name:lower()] = entry
        list[#list + 1] = entry
    end
    entry.sources[c.source] = true
    entry.online = entry.online or c.online == true
    entry.class, entry.level = entry.class or ns.Classes.Token(c.class), entry.level or c.level
    for _, id in ipairs(c.professions or {}) do
        id = tonumber(id)
        if Routes.ProfessionName(id) and not entry.professionSet[id] then
            entry.professionSet[id] = true
            entry.professions[#entry.professions + 1] = id
        end
    end
end

local function groupCandidates(list, byName)
    local n = tonumber((call(GetNumGroupMembers))) or 0
    if n == 0 then return end
    local raid = call(IsInRaid) == true
    for i = 1, n do
        local unit = raid and ("raid" .. i) or ("party" .. (i - 1))
        if unit ~= "party0" then
            local name = call(GetUnitName, unit, true) or call(UnitName, unit)
            if name then
                local _, class = call(UnitClass, unit)
                addCandidate(list, byName, { name = name, source = "party", online = call(UnitIsConnected, unit) ~= false,
                    class = class, level = call(UnitLevel, unit) })
            end
        end
    end
end

local function guildCandidates(list, byName)
    if call(IsInGuild) ~= true then return end
    local club = rawget(_G, "C_Club")
    local clubId = type(club) == "table" and call(club.GetGuildClubId) or nil
    local members = clubId and call(club.GetClubMembers, clubId) or nil
    if type(members) == "table" and #members > 0 then
        for _, memberId in ipairs(members) do
            local info = call(club.GetMemberInfo, clubId, memberId)
            if type(info) == "table" and info.name and not info.isSelf then
                addCandidate(list, byName, { name = info.name, source = "guild", online = presenceOnline(info.presence),
                    level = info.level, class = ns.Classes.Token(info.classID),
                    professions = { info.profession1ID, info.profession2ID } })
            end
        end
        return
    end
    for i = 1, tonumber((call(GetNumGuildMembers))) or 0 do
        local name, _, _, level, _, _, _, _, online, _, class = call(GetGuildRosterInfo, i)
        if name then
            addCandidate(list, byName, { name = name, source = "guild", online = online == true, level = level, class = class })
        end
    end
end

local function altCandidates(list, byName)
    for _, entry in ipairs(ns.Characters.Mailable()) do
        local ids = {}
        for _, p in ipairs(type(entry.professions) == "table" and entry.professions or {}) do
            if type(p) == "table" then ids[#ids + 1] = p.skillLine end
        end
        addCandidate(list, byName, { name = entry.name, source = "alt", class = entry.class, level = entry.level,
            professions = ids })
    end
end

local function peerCandidates(list, byName)
    if not ns.Comms then return end
    for _, peer in pairs(ns.Comms.Peers()) do
        addCandidate(list, byName, { name = peer.name, source = "mailworthy", professions = peer.professions })
        local entry = byName[Util.NameKey(peer.name) or ""]
        if entry then entry.peer = peer end
    end
end

--- Pure: a candidate's professions Mailworthy can bind, by name: { { id, name }, ... }.
function Routes.Suggested(candidate)
    local list = {}
    for _, id in ipairs(candidate.professions or {}) do list[#list + 1] = { id = id, name = Routes.ProfessionName(id) } end
    table.sort(list, function(a, b) return a.name < b.name end)
    return list
end

--- Pure: "Bob Surname - Enchanting, Tailoring - online - guild, Mailworthy". `nameText` shows in
--- place of the name (the friends window's: the name with the Mailworthy mark, Comms.Mark).
function Routes.CandidateText(c, nameText)
    local parts = { nameText or c.name }
    local profs = {}
    for _, p in ipairs(Routes.Suggested(c)) do profs[#profs + 1] = p.name end
    if #profs > 0 then parts[#parts + 1] = table.concat(profs, ", ") end
    if c.online then parts[#parts + 1] = "online" end
    local where = {}
    if c.sources.me then where[#where + 1] = "you" end
    for _, s in ipairs({ "party", "guild", "alt" }) do
        if c.sources[s] then where[#where + 1] = s == "alt" and "my character" or s end
    end
    if c.sources.mailworthy or c.peer then where[#where + 1] = "Mailworthy" end
    if #where > 0 then parts[#parts + 1] = table.concat(where, ", ") end
    return table.concat(parts, " - ")
end

--- Everyone this character could bind: online players first, then the account's own
--- characters, then Mailworthy users, then party before guild, by name. Each: { name, sources = { party / guild / alt /
--- mailworthy }, online, class, level, professions = { ids... }, peer }.
function Routes.Candidates()
    local list, byName = {}, {}
    groupCandidates(list, byName)
    guildCandidates(list, byName)
    altCandidates(list, byName)
    peerCandidates(list, byName)
    local rank = { party = 1, guild = 2, alt = 3 }
    local function best(c)
        local r = 9
        for s, n in pairs(rank) do if c.sources[s] and n < r then r = n end end
        return r
    end
    table.sort(list, function(a, b)
        if a.online ~= b.online then return a.online end
        local aa, ab = a.sources.alt == true, b.sources.alt == true -- own characters: mail always arrives
        if aa ~= ab then return aa end
        local pa, pb = a.peer ~= nil, b.peer ~= nil
        if pa ~= pb then return pa end
        local ra, rb = best(a), best(b)
        if ra ~= rb then return ra < rb end
        return a.name < b.name
    end)
    return list
end

-- A crafter of your own (QoL pass F, operator 2026-11-09: "8"; media/qol-prototype.png) ------
-- When the scan holds what a known character of this account crafts with, and no binding takes
-- it, the mail window offers the binding: "Sadie Ember is your enchanter (skill 140). ...". Bind
-- is an ordinary personal binding (Routes.Add), so the list redraws with "to Sadie" before
-- anything is sent; "Not for Sadie" is remembered for that character and profession.

Routes.CRAFTER = { [164] = "blacksmith", [202] = "engineer", [165] = "leatherworker", [197] = "tailor",
    [171] = "alchemist", [333] = "enchanter", [185] = "cook" }

local function dismissals() return Util.Store(MailworthyDB, "crafterOffers", (Util.RealmKey())) end
local function offerKey(name, profession) return tostring(name):lower() .. "|" .. tostring(tonumber(profession)) end

--- "Not for <name>": never offer this character this profession's materials again.
function Routes.DismissOffer(name, profession) dismissals()[offerKey(name, profession)] = true end
function Routes.OfferDismissed(name, profession) return dismissals()[offerKey(name, profession)] == true end
--- Take a "Not for <name>" back (the Suggested bindings window: a second press on the lit button).
function Routes.RestoreOffer(name, profession) dismissals()[offerKey(name, profession)] = nil end

--- Suggested bindings for a scan (Bags.Evaluate's result; docs/RECOMMENDATIONS.md, operator 2026-11-22:
--- "Party and alts only"): crafters in the player's group (their profession from their Mailworthy's hello
--- or, for a guild member, the guild roster), players this account owes (paying back in kind: `owed`, This
--- visit) and this account's own characters, each for a crafting
--- profession that would take some of the list. A list, the party first (a guild member of it before
--- the others), then the alts, then by how many rows each takes, then by name:
--- { name, profession, skill, count (list rows it would take), items, gearOnly, party, sources, scope }
--- (`scope`: the short-lived binding it offers, "group" for a party member, "visit" for an alt).
--- Never this character, the bank alt (`bankAlt`), a profession this character has itself (it keeps
--- those materials: me first), a profession any binding already names, or a dismissed pair.
---
--- The count is what the binding would really do (Codex review, 2026-11-09): every item of the scan is
--- run through Routes.Divert with the bindings in force plus the suggested one, as the next scan
--- will, so another binding that wins the item (Routes.Order, its cap), the crafter's real skill
--- (Routes.Skill: the roster's or their Mailworthy's, not only the saved rank), the price cap and
--- the hard keeps all count; and an item staying today that the binding would take counts too.
--- A binding whose mail would be redirected to another character (Routes.Recipient) isn't suggested.
function Routes.Suggestions(scan, bankAlt)
    if type(scan) ~= "table" then return {} end
    local settings = scan.settings or {}
    local taken = {}
    for _, p in ipairs(type(settings.professions) == "table" and settings.professions or {}) do
        taken[tonumber(p.skillLine) or -1] = true
    end
    for _, r in ipairs(Routes.List()) do
        if r.profession then taken[tonumber(r.profession)] = true end
    end
    -- Each item with the verdict it has before any binding (a held or diverted one is valued again).
    local items = {}
    for _, list in ipairs({ scan.mail or {}, scan.keep or {} }) do
        for _, item in ipairs(list) do
            -- What is held for another character (Held.lua) is no binding's: it suggests none.
            local r = type(item.result) == "table" and item.result or {}
            local ok, verdict = pcall(ns.Valuation.Evaluate, item, item.price, settings)
            if ok and type(verdict) == "table" and not r.heldFor and not r.sendBack then
                -- Without a price source the scan reads a disenchant addon's value only while a binding has
                -- the Gear switch on (Bags: `item.de`); a suggested Enchanting binding starts with it on
                -- (Routes.NewGear), so it is judged on that value too (Codex review, 2026-11-29).
                local sim = item
                if item.price == nil and item.de == nil and Routes.IsGear(item) and ns.Prices then
                    local okDE, de = pcall(ns.Prices.DisenchantValueFor, item.link)
                    if okDE and tonumber(de) then
                        sim = {}
                        for k, v in pairs(item) do sim[k] = v end
                        sim.de = de
                    end
                end
                items[#items + 1] = { item = sim, orig = item, verdict = verdict }
            end
        end
    end
    if #items == 0 then return {} end
    local alt = Util.NameKey(bankAlt) or ""
    local active = Routes.Active()
    local out = {}
    -- Pay back in kind (docs/RECOMMENDATIONS.md section 2, gatherers; 2026-11-22): a player this account owes
    -- (Ledger.Debts, any of their characters) whose profession uses something here, for this visit.
    local owedBy = {}
    if ns.Ledger and ns.Ledger.On() then
        for _, d in ipairs(ns.Ledger.Debts()) do owedBy[tostring(d.name):lower()] = true end
    end
    local memo = {} -- profession|skill -> the items a binding of that profession at that skill takes
    local cache = {} -- Routes.Skill's guild roster, read once for every candidate (Codex review, 2026-11-22)
    for _, c in ipairs(Routes.Candidates()) do
        local name = c.name
        local lower = name and name:lower()
        local party, own = c.sources.party == true, c.sources.alt == true
        local owed = not own and next(owedBy) ~= nil and owedBy[tostring(ns.Ledger.Owner(name)):lower()] == true
        if name and (party or own or owed) and lower ~= alt and not Routes.IsMe(name) then
            for _, id in ipairs(c.professions or {}) do
                id = tonumber(id)
                if id and Routes.ProfessionName(id) and not taken[id] and not Routes.OfferDismissed(name, id) then
                    local route = { to = name, profession = id, cap = Routes.DEFAULT_CAP, gear = Routes.NewGear(id),
                        scope = party and "group" or "visit" }
                    route.key = Routes.KeyOf(route)
                    route.skill = Routes.Skill(route, cache)
                    local to = Routes.Recipient(route)
                    if tostring(to):lower() == lower then
                        local mkey = id .. "|" .. tostring(route.skill)
                        local took = memo[mkey]
                        if not took then
                            took = {}
                            local routes = { route }
                            for _, r in ipairs(active) do routes[#routes + 1] = r end
                            for _, it in ipairs(items) do
                                local ok, verdict = pcall(Routes.Divert, it.item, it.verdict, it.item.price, settings, routes)
                                if ok and verdict and verdict.key == route.key then took[#took + 1] = it.orig end
                            end
                            memo[mkey] = took
                        end
                        if #took > 0 then
                            local s = { name = name, profession = id, skill = route.skill, count = #took, items = took,
                                gearOnly = true, party = party, owed = owed or nil, sources = c.sources, scope = route.scope,
                                key = route.key }
                            for _, item in ipairs(took) do
                                local class = tonumber(item.classID)
                                if class ~= 2 and class ~= 4 then s.gearOnly = false end
                            end
                            out[#out + 1] = s
                        end
                    end
                end
            end
        end
    end
    local function rank(s)
        if s.party then return s.sources.guild and 1 or 2 end
        if s.owed then return 3 end -- paying back in kind, before your own characters
        return 4
    end
    table.sort(out, function(a, b)
        local ra, rb = rank(a), rank(b)
        if ra ~= rb then return ra < rb end
        if a.count ~= b.count then return a.count > b.count end
        if a.name ~= b.name then return a.name < b.name end
        return a.profession < b.profession
    end)
    return out
end

--- The first suggestion (Routes.Suggestions), or nil.
function Routes.Offer(scan, bankAlt)
    return Routes.Suggestions(scan, bankAlt)[1]
end

--- This account's other characters here and the crafting professions a saved binding could name for them,
--- whatever the bags hold (operator, 2026-12-06: "For every alt i have when i log in, i want to suggest
--- mailworthy bindings next login"; media/alt-bindings-prototype.html, picks 3A "Suggested, I press" and
--- 4A "All eight"): the Suggested bindings window's rows (SuggestUI.lua) and Quick setup's step 3. By name,
--- then by profession: { name, profession, professionName, skill, key, bound, class }.
--- `bound`: the player already has that very binding (the row shows Bound). Otherwise never the bank alt
--- (`bankAlt`), this character, a profession this character has itself (me first), a profession one of the
--- player's own bindings gives to a friend or to this character (alts that share a profession are all listed,
--- also once one of them is bound: Routes.Order shares the materials out; operator, 2026-12-23),
--- a pair the player said "Not for" to (Routes.DismissOffer), or a binding whose mail would be redirected
--- to another character (Routes.Recipient); as Routes.Suggestions leaves them out. A guild rule for the
--- profession doesn't hide the row: the player's own bindings come before the guild's.
--- It makes no binding and mails nothing: a row becomes a binding only on a press (Routes.Add).
function Routes.AltCrafters(bankAlt)
    local mine, taken, bound, alts = {}, {}, {}, ownAlts()
    for _, p in ipairs(ns.Characters.Professions() or {}) do mine[tonumber(p.skillLine) or -1] = true end
    for _, r in ipairs(Routes.Personal()) do
        if r.profession then
            if not alts[Util.NameKey(Routes.Clean(r.to)) or ""] then taken[tonumber(r.profession) or -1] = true end
            bound[r.key] = true
        end
    end
    local alt = Util.NameKey(bankAlt) or ""
    local out, cache = {}, {}
    for _, entry in ipairs(ns.Characters.Mailable()) do
        local name = Routes.Clean(entry.name)
        local lower = name and name:lower()
        if name and not Routes.IsMe(name) then
            local listed = {}
            for _, p in ipairs(type(entry.professions) == "table" and entry.professions or {}) do
                local id = type(p) == "table" and tonumber(p.skillLine) or nil
                if id and Routes.ProfessionName(id) and not listed[id] then
                    listed[id] = true
                    local key = Routes.Key(id, name)
                    local route = { to = name, profession = id }
                    local open = lower ~= alt and not mine[id] and not taken[id] and not Routes.OfferDismissed(name, id)
                        and tostring(Routes.Recipient(route)):lower() == lower
                    if bound[key] or open then
                        out[#out + 1] = { name = name, profession = id, professionName = Routes.ProfessionName(id),
                            skill = Routes.Skill(route, cache) or tonumber(p.rank), key = key, bound = bound[key] == true,
                            class = entry.class }
                    end
                end
            end
        end
    end
    table.sort(out, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.professionName < b.professionName
    end)
    return out
end

--- This character as a candidate: for a guild template rule naming its author (2026-11-07: "I
--- should be able to set routing to me in the guild template as well"), and for a binding of the
--- player's own (2026-11-14: a profession they plan to pick up). Here the binding keeps the
--- materials (Routes.Force); the guild's other members (and this account's other characters) mail you.
function Routes.Me()
    local name = Routes.Clean(ns.PlayerName())
    if not name then return nil end
    local ids = {}
    for _, p in ipairs(ns.Characters.Professions()) do
        local id = tonumber(p.skillLine)
        if Routes.ProfessionName(id) then ids[#ids + 1] = id end
    end
    return { name = name, sources = { me = true, guild = true }, professions = ids, professionSet = {}, online = true }
end

local lastRosterRequest = -math.huge
--- Ask the game for a fresh guild roster (what Blizzard's mail window does when the
--- auto-complete list is empty), at most every 10 s.
function Routes.RequestRoster()
    local now = call(GetTime) or 0
    if now - lastRosterRequest < 10 then return end
    lastRosterRequest = now
    local guild = rawget(_G, "C_GuildInfo")
    if call(IsInGuild) == true and type(guild) == "table" then call(guild.GuildRoster) end
end

--- One line per binding for /mw report.
function Routes.ReportLines()
    local lines = {}
    for _, r in ipairs(Routes.List()) do
        local to, crafter = Routes.Recipient(r)
        local skill = Routes.Skill(r)
        local past = skill and ns.Tiers.PastText(r.profession, skill) or ""
        local gear = Routes.GearText(r)
        lines[#lines + 1] = string.format("binding: %s (%s, %s%s%s, skill %s%s%s)", Routes.Describe(r),
            Routes.SCOPE_REPORT[r.scope] or tostring(r.scope), Routes.CapText(r),
            gear and r.gear and (", " .. gear:lower()) or "",
            crafter and (", delivered to their crafter " .. to) or "", skill and tostring(skill) or "unknown",
            past ~= "" and (": past " .. past) or "",
            skipped[r.key] and ", skipped this visit" or "")
    end
    return lines
end
