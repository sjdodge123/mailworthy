-- Send food to who eats it (operator, 2026-12-09: "add food based routing. I.e this fishing food should go
-- to my highest level fishing alt or friend binding."; "Stamina food can go to anyone, but priority on prot
-- tanks"; then, on the first options sheet: "I want each category of food to be routed to the optimal alt.
-- Additionally, the me/fisheralt me/tankalt buttons should instead just be consistent with the existing ui
-- options we already have. Me/Friend/Guild", and "do some research and find key words").
--
-- A buffed food says what it is for in its own "Use:" text: "... you will become well fed and gain 8
-- Fishing Skill for 15 min." The words after "well fed" are its kind (Food.WORDS, per client language), and
-- each kind has the characters it is best for: the highest Fishing or Herbalism skill for a skill food, a
-- role for a stat food (tank, Strength, Agility, caster, healer: a character's class, then the talent tree
-- it has the most points in, Food.Roles). Of this account's characters on this realm and faction that are
-- old enough to eat it, this one included, the best one gets it; when that is this character, it stays.
--
-- The operator's picks (2026-12-09, "All As, build it", on media/food-routing-prototype.html;
-- docs/ALGORITHM-RESEARCH.md section 14):
--   1A  every buffed food, by its key words (12 kinds); a food that only speeds you up in one zone, a
--       feast (it names an attack and a spell bonus) and any food whose words aren't known follow the
--       rules they had, as does plain food and water;
--   2A  with no press, like Hand down bags: the best character is worked out at each scan and shown
--       before Send; an alt counts once it has logged in with this version (its talents are recorded then);
--   3A  fit first, then the lowest level that can eat it (the one it is still the best food for); a skill
--       food by the highest skill;
--   4A  class, then the talent tree with the most points, recorded at each login;
--   5A  friends through bindings, one per kind of eater (Food.GROUPS: "Tank food to Bob"), made on a
--       press in Mail routing. Order: this character, its account's characters, then the player's
--       bindings; Stamina and Armor food with no tank and no binding: any of the account's characters;
--   6A  never a guild template rule (its own sheet and PR). That sheet: media/guild-food-prototype.html,
--       picked 2026-12-10 (all As): a guild's template names a player for each kind of eater (Guild.lua,
--       Routes.GuildFits), after this account's characters and the player's own bindings;
--   7A  like a profession's materials: to the account's own characters whatever the price, to a friend
--       under the binding's cap;
--   8A  "Send food to who eats it" in Settings, for each character, on (off on the bank alt until it is
--       set there: it holds food to sell); the row's reasons as Food.ToText and Food.KeepText word them.
--
-- The row's switch reads Me | Friend, as for any binding (Routes.PickLabel): a character of this account
-- is "Friend" there, as one that a saved binding names already is; who it is stands on the "To:" line,
-- the row's chip and the switch's tooltip.
--
-- Never the bank alt (it holds things to sell, and would get every level-1 food), never a character of
-- another realm or faction, never past a hard keep, a pin, a failed price call or what this character's
-- own professions keep; Return to sender still wins (Bags' splitReturns).
--
-- Read, not seen in game (README "Beta unknowns"): the sentence and the words are Forever's item text as
-- Wowhead's tooltip data gives it (nether.wowhead.com/forever/tooltip/item/<id>, 2026-12-09: 18 foods in
-- English, 13 in German, French, Spanish, Portuguese and Russian); that C_TooltipInfo.GetItemByID hands an
-- addon the same "Use:" text is assumed, as for the other tooltip lines Mailworthy reads. The talents call
-- is Characters.Talents (C_SpecializationInfo.GetSpecializationInfo, Ketho/wow-ui-source-forever).
local _, ns = ...

local Food = {}
ns.Food = Food

local Util = ns.Util
local call = Util.Call

Food.FEATURE = "food"
Food.SETTING = "sendFood"
Food.SCOPE = "food"       -- an own character's choice on the row's switch (its key: "food|<name>")
Food.CONSUMABLE = 0       -- Enum.ItemClass.Consumable: only a consumable's tooltip is read

-- The kinds --------------------------------------------------------------------------------------------

-- What each kind is called everywhere it is named: the "To:" line, the mail's subject, the row's reason.
Food.KINDS = { "fishing", "herbalism", "stamina", "armor", "strength", "agility", "attack", "crit", "spell",
    "intellect", "spirit", "healing" }
Food.NAMES = {
    fishing = "Fishing food", herbalism = "Herbalism food", stamina = "Stamina food", armor = "Armor food",
    strength = "Strength food", agility = "Agility food", attack = "Attack power food",
    crit = "Critical strike food", spell = "Spell damage food", intellect = "Intellect food",
    spirit = "Spirit food", healing = "Healing food",
}
-- A skill food: the profession (skill line) whose highest skill gets it, and its name in a reason.
Food.SKILLS = { fishing = { line = 356, name = "Fishing" }, herbalism = { line = 182, name = "Herbalism" } }
-- A stat food: the roles it is best for, the first group first ("offtank": a Feral druid, a tank only
-- when no character is one).
Food.FITS = {
    stamina = { { "tank" }, { "offtank" } }, armor = { { "tank" }, { "offtank" } },
    strength = { { "strength" } }, agility = { { "agility" } },
    attack = { { "strength", "agility" } }, crit = { { "strength", "agility" } },
    spell = { { "caster" } }, intellect = { { "caster" }, { "healer" } },
    spirit = { { "healer" }, { "caster" } }, healing = { { "healer" } },
}
-- "Stamina food can go to anyone": with no tank and no binding, any of the account's characters.
Food.ANYONE = { stamina = true, armor = true }
-- A feast names both: it is for a whole group, and follows the rules it had.
local PHYSICAL = { strength = true, agility = true, attack = true, crit = true }
local MAGIC = { spell = true, intellect = true, spirit = true, healing = true }

-- The key words, per client language: `fed` marks the sentence, then each { words, kind } (false: not
-- routed), the longer ones first (a match is blanked, so "attack power" isn't also "power" or, in
-- Russian, "сила атаки" also "сила"). Lower case as string.lower leaves them (ASCII only: an accented
-- letter keeps its case, and is written here as the game writes it mid-sentence).
Food.WORDS = {
    { locale = "enUS", fed = "well fed", words = {
        { "fishing skill", "fishing" }, { "herbalism skill", "herbalism" }, { "attack power", "attack" },
        { "spell damage", "spell" }, { "healing power", "healing" }, { "healing done", "healing" },
        { "critical strike", "crit" }, { "movement speed", false }, { "stamina", "stamina" },
        { "armor", "armor" }, { "strength", "strength" }, { "agility", "agility" },
        { "intellect", "intellect" }, { "spirit", "spirit" } } },
    { locale = "deDE", fed = "werdet ihr satt", words = {
        { "angelfertigkeit", "fishing" }, { "kräuterkundefertigkeit", "herbalism" },
        { "angriffskraft", "attack" }, { "zauberschaden", "spell" }, { "heilkraft", "healing" },
        { "kritische trefferchance", "crit" }, { "bewegungsgeschwindigkeit", false },
        { "ausdauer", "stamina" }, { "rüstung", "armor" }, { "stärke", "strength" },
        { "beweglichkeit", "agility" }, { "intelligenz", "intellect" }, { "willenskraft", "spirit" } } },
    { locale = "frFR", fed = "bien nourri", words = {
        { "compétence en pêche", "fishing" }, { "compétence en herboristerie", "herbalism" },
        { "puissance d'attaque", "attack" }, { "dégâts des sorts", "spell" },
        { "puissance des soins", "healing" }, { "coup critique", "crit" }, { "vitesse de déplacement", false },
        { "endurance", "stamina" }, { "armure", "armor" }, { "force", "strength" }, { "agilité", "agility" },
        { "intelligence", "intellect" }, { "esprit", "spirit" } } },
    { locale = "esES", fed = "bien alimentado", words = {
        { "habilidad en pesca", "fishing" }, { "habilidad en herboristería", "herbalism" },
        { "poder de ataque", "attack" }, { "daño con hechizos", "spell" }, { "poder de sanación", "healing" },
        { "golpe crítico", "crit" }, { "velocidad de movimiento", false }, { "aguante", "stamina" },
        { "armadura", "armor" }, { "fuerza", "strength" }, { "agilidad", "agility" },
        { "intelecto", "intellect" }, { "espíritu", "spirit" } } },
    { locale = "ptBR", fed = "bem alimentado", words = {
        { "perícia em pesca", "fishing" }, { "perícia em herborismo", "herbalism" },
        { "poder de ataque", "attack" }, { "dano mágico", "spell" }, { "poder de cura", "healing" },
        { "acerto crítico", "crit" }, { "velocidade de movimento", false }, { "vigor", "stamina" },
        { "armadura", "armor" }, { "força", "strength" }, { "agilidade", "agility" },
        { "intelecto", "intellect" }, { "espírito", "spirit" } } },
    { locale = "ruRU", fed = "насыщается", words = {
        { "навык рыбной ловли", "fishing" }, { "навык травничества", "herbalism" },
        { "сила атаки", "attack" }, { "урон от заклинаний", "spell" }, { "сила исцеления", "healing" },
        { "критического удара", "crit" }, { "скорость передвижения", false },
        { "выносливость", "stamina" }, { "броня", "armor" }, { "сила", "strength" },
        { "ловкость", "agility" }, { "интеллект", "intellect" }, { "дух", "spirit" } } },
}

--- Pure: a tooltip line as the words are compared with it: no colour codes, a no-break space and a
--- typographic apostrophe as the plain ones, lower case (ASCII).
local function plain(text)
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]+:", ""):gsub("|r", "")
        :gsub("\194\160", " "):gsub("\226\128\153", "'"):lower())
end

--- Pure: the kind of food a tooltip line describes ("stamina", "fishing", ...; Food.KINDS), or nil: not
--- the "well fed" sentence, no known word after it, a zone's movement speed, or a feast (an attack and a
--- spell bonus in one). Several stats: the first one named ("25 Strength and 10 Stamina": Strength).
function Food.KindOf(text)
    if type(text) ~= "string" then return nil end
    local line = plain(text)
    for _, lang in ipairs(Food.WORDS) do
        local at = line:find(lang.fed, 1, true)
        if at then
            local rest = line:sub(at + #lang.fed)
            local first, firstAt, physical, magic
            for _, w in ipairs(lang.words) do
                local s, e = rest:find(w[1], 1, true)
                if s then
                    if w[2] == false then return nil end
                    if not firstAt or s < firstAt then first, firstAt = w[2], s end
                    physical, magic = physical or PHYSICAL[w[2]], magic or MAGIC[w[2]]
                    rest = rest:sub(1, s - 1) .. string.rep(" ", e - s + 1) .. rest:sub(e + 1)
                end
            end
            if physical and magic then return nil end
            if first then return first end
        end
    end
    return nil
end

-- Who eats what (pure) ---------------------------------------------------------------------------------

-- A class's roles: by the talent tree it has the most points in (Classic's order: a warrior's third tree
-- is Protection, a paladin's first Holy, ...), else its default.
Food.CLASS_ROLES = {
    WARRIOR = { default = { "strength" }, [3] = { "tank", "strength" } },
    PALADIN = { default = { "strength" }, [1] = { "healer" }, [2] = { "tank", "strength" } },
    HUNTER = { default = { "agility" } },
    ROGUE = { default = { "agility" } },
    PRIEST = { default = { "healer" }, [3] = { "caster" } },
    SHAMAN = { default = { "strength" }, [1] = { "caster" }, [3] = { "healer" } },
    MAGE = { default = { "caster" } },
    WARLOCK = { default = { "caster" } },
    DRUID = { default = { "agility", "offtank" }, [1] = { "caster" }, [3] = { "healer" } },
}

--- Pure: the talent tree with the most points in `talents` ({ points = { n, ... }, names = { ... } }): its
--- index and its name as the game gave it, or nil with no point spent (or no talents known). The first
--- of two with as many.
function Food.Tree(talents)
    if type(talents) ~= "table" or type(talents.points) ~= "table" then return nil end
    local best, most = nil, 0
    for i, n in ipairs(talents.points) do
        n = tonumber(n) or 0
        if n > most then best, most = i, n end
    end
    if not best then return nil end
    local name = type(talents.names) == "table" and talents.names[best] or nil
    return best, type(name) == "string" and name ~= "" and name or nil
end

--- Pure: the roles of a character of `class` (a token) with these talents: { tank = true, ... }; none for
--- a class that isn't known.
function Food.Roles(class, talents)
    local def = Food.CLASS_ROLES[type(class) == "string" and class:upper() or ""]
    local set = {}
    if not def then return set end
    local tree = Food.Tree(talents)
    for _, role in ipairs(tree and def[tree] or def.default) do set[role] = true end
    return set
end

local function firstName(name) return tostring(name):match("^(%S+)") or tostring(name) end

--- Pure: "Protection warrior", "mage": a character's talent tree and class as a reason names it.
local function roleText(c)
    local _, tree = Food.Tree(c.talents)
    local class = tostring(ns.Classes.Name(c.class) or c.class or "character"):lower()
    return tree and (tree .. " " .. class) or class
end

local function skillOf(c, line)
    for _, p in ipairs(type(c.professions) == "table" and c.professions or {}) do
        if type(p) == "table" and tonumber(p.skillLine) == line then return tonumber(p.rank) or 0 end
    end
    return 0
end

--- Pure: the first of two characters: `better(a, b)` when it decides, then this character, then by name.
local function pick(list, better)
    local best
    for _, c in ipairs(list) do
        if not best or better(c, best) then
            best = c
        elseif not better(best, c) then
            if (c.me and not best.me) or (c.me == best.me and tostring(c.name) < tostring(best.name)) then best = c end
        end
    end
    return best
end

--- Pure: who a food is best for. `food`: { kind, level (what eating it needs) }; `who`: this account's
--- characters that can be told apart, this one included ({ name, me, class, level, talents, professions }).
--- Returns nil (nobody: the binding's or the item's own rule), or { kind, name, me, why, ... }:
---   why = "skill": the highest skill in the kind's profession (`skill`, `profession`);
---   why = "role": the lowest level of the first group of roles any of them has (`role`: "Protection
---       warrior");
---   why = "anyone" (Stamina and Armor food): the lowest level of them all; a binding comes first.
function Food.Plan(food, who)
    if type(food) ~= "table" or not Food.NAMES[food.kind] then return nil end
    local need, can = tonumber(food.level) or 0, {}
    for _, c in ipairs(type(who) == "table" and who or {}) do
        if type(c) == "table" and c.name and tonumber(c.level) and tonumber(c.level) >= need then can[#can + 1] = c end
    end
    local function fact(c, why, extra)
        local f = { kind = food.kind, name = c.name, me = c.me == true, why = why, level = tonumber(c.level) }
        for k, v in pairs(extra or {}) do f[k] = v end
        return f
    end
    local function lowest(list)
        return pick(list, function(a, b) return tonumber(a.level) < tonumber(b.level) end)
    end
    local skill = Food.SKILLS[food.kind]
    if skill then
        local fishers = {}
        for _, c in ipairs(can) do
            if skillOf(c, skill.line) > 0 then fishers[#fishers + 1] = c end
        end
        local best = pick(fishers, function(a, b) return skillOf(a, skill.line) > skillOf(b, skill.line) end)
        return best and fact(best, "skill", { skill = skillOf(best, skill.line), profession = skill.name }) or nil
    end
    for _, roles in ipairs(Food.FITS[food.kind] or {}) do
        local fits = {}
        for _, c in ipairs(can) do
            local has = Food.Roles(c.class, c.talents)
            for _, role in ipairs(roles) do
                if has[role] then
                    fits[#fits + 1] = c
                    break
                end
            end
        end
        local best = lowest(fits)
        if best then return fact(best, "role", { role = roleText(best) }) end
    end
    if Food.ANYONE[food.kind] then
        local best = lowest(can)
        if best then return fact(best, "anyone") end
    end
    return nil
end

--- Pure: why a food stays on this character: "your Protection warrior eats it", "you have your highest
--- Fishing (225)", "you can eat it, and you have no tank".
function Food.KeepText(fact)
    if type(fact) ~= "table" then return "" end
    if fact.why == "skill" then
        return string.format("you have your highest %s (%d)", tostring(fact.profession), tonumber(fact.skill) or 0)
    end
    if fact.why == "anyone" then return "you can eat it, and you have no tank" end
    return string.format("your %s eats it", tostring(fact.role))
end

--- Pure: why a food goes to another of this account's characters: "Fisheralt has your highest Fishing
--- (225)", "Tankalt is your Protection warrior", "Lowalt can eat it, and you have no tank".
function Food.ToText(fact)
    if type(fact) ~= "table" then return "" end
    local who = firstName(fact.to or fact.name)
    if fact.why == "skill" then
        return string.format("%s has your highest %s (%d)", who, tostring(fact.profession), tonumber(fact.skill) or 0)
    end
    if fact.why == "anyone" then return who .. " can eat it, and you have no tank" end
    return string.format("%s is your %s", who, tostring(fact.role))
end

--- Pure: the key of an own character's choice on a row's switch. Bindings' keys are "<what>|<name>"
--- (Routes.Key) with a profession, "class:", "potions:" or "food:<group>" first: never this.
function Food.Key(name)
    return Food.SCOPE .. "|" .. tostring(name):lower()
end

--- Pure: the row's choice for a food going to another of this account's characters (Food.Plan's fact,
--- not `me`): what Routes.PickStates and the switch read of a binding (key, to, scope), with `foodTo`.
--- Its segment reads "Friend" (Routes.PickLabel), as one of the account's characters does when a saved
--- binding names it.
function Food.Choice(fact)
    if type(fact) ~= "table" or fact.me or not (fact.to or fact.name) then return nil end
    local choice = { key = Food.Key(fact.to or fact.name), to = fact.to or fact.name, foodTo = true, scope = Food.SCOPE }
    for _, k in ipairs({ "kind", "why", "skill", "profession", "role", "level" }) do choice[k] = fact[k] end
    return choice
end

--- Pure: the verdict that mails a food to another of this account's characters (`fact`: the row's choice).
function Food.Result(item, fact, settings)
    local n = item.count or 1
    return {
        action = "mail", route = ns.Routes.ROUTE, to = fact.to, key = Food.Key(fact.to), what = Food.NAMES[fact.kind],
        food = { kind = fact.kind, why = fact.why, skill = fact.skill, profession = fact.profession, role = fact.role },
        reason = Food.NAMES[fact.kind] .. ": " .. Food.ToText(fact),
        vendor = (item.vendor or 0) * n, postage = (settings and settings.postage or 30) * (item.stacks or 1),
    }
end

-- Friends: a binding per kind of eater (pick 5A) ---------------------------------------------------------

-- What a food binding can name, in the order Mail routing lists them, and the name each has everywhere
-- (the row, the bindings list, the "To:" line, the mail's subject).
Food.GROUPS = { "tank", "strength", "agility", "caster", "healer", "fishing", "herbalism" }
Food.GROUP_NAMES = { tank = "Tank food", strength = "Strength food", agility = "Agility food",
    caster = "Caster food", healer = "Healer food", fishing = "Fishing food", herbalism = "Herbalism food" }

-- What each takes, for its row in Mail routing.
Food.GROUP_MATS = { tank = "Stamina and Armor food", strength = "Strength, attack power and critical strike food",
    agility = "Agility, attack power and critical strike food", caster = "spell damage, Intellect and Spirit food",
    healer = "healing, Spirit and Intellect food", fishing = "food that raises Fishing skill",
    herbalism = "food that raises Herbalism skill" }

--- Pure: how well a binding for `group` fits a food of `kind`: 1 for the first group of roles the kind is
--- best for (and for a skill food its own skill), 2 for the next, nil when the binding doesn't take it.
function Food.TierFor(kind, group)
    if not Food.GROUP_NAMES[group] then return nil end
    if Food.SKILLS[kind] then return kind == group and 1 or nil end
    for i, roles in ipairs(Food.FITS[kind] or {}) do
        for _, role in ipairs(roles) do
            if role == group then return i end
        end
    end
    return nil
end

--- Pure: the kind of eater a player of `class` (a token, or nil) most likely is: the row Mail routing
--- lights first. Class alone: a friend's talents aren't known, so the binding is the player saying it.
function Food.GroupFor(class)
    local def = Food.CLASS_ROLES[type(class) == "string" and class:upper() or ""]
    return def and def.default[1] or nil
end

-- This client ------------------------------------------------------------------------------------------

--- Can this client give an item's tooltip text? Without it no food is told apart: the feature does nothing.
function Food.CanRead()
    local tips = rawget(_G, "C_TooltipInfo")
    return type(tips) == "table" and type(tips.GetItemByID) == "function"
end

--- Is it on for a scan with these settings? The feature switch, the character's own setting (Settings:
--- "Send food to who eats it"; settings that don't say leave it on) and a client that gives tooltips.
function Food.On(settings)
    if not ns.Features.On(Food.FEATURE) or not Food.CanRead() then return false end
    return type(settings) ~= "table" or settings[Food.SETTING] ~= false
end

local cache = {} -- itemID -> kind (the tooltip has the sentence) / false (it doesn't, and its data was loaded)

local function lineText(line)
    if type(line) ~= "table" then return nil end
    if type(line.leftText) == "string" then return line.leftText end
    for _, arg in ipairs(type(line.args) == "table" and line.args or {}) do
        if type(arg) == "table" and arg.field == "leftText" then return arg.stringVal end
    end
    return nil
end

local function loaded(itemID)
    local items = rawget(_G, "C_Item")
    return type(items) == "table" and call(items.IsItemDataCachedByID, itemID) == true
end

--- The kind of food an item is (Food.KindOf over its tooltip's lines), or nil: no food Mailworthy knows,
--- or its tooltip hasn't loaded (asked again next scan until the item's data is loaded).
function Food.Of(itemID)
    itemID = tonumber(itemID)
    if not itemID then return nil end
    if cache[itemID] ~= nil then return cache[itemID] or nil end
    local info = rawget(_G, "C_TooltipInfo")
    local data = type(info) == "table" and call(info.GetItemByID, itemID) or nil
    if type(data) ~= "table" or type(data.lines) ~= "table" then return nil end
    for _, line in ipairs(data.lines) do
        local kind = Food.KindOf(lineText(line))
        if kind then
            cache[itemID] = kind
            return kind
        end
    end
    if #data.lines > 0 and loaded(itemID) then cache[itemID] = false end
    return nil
end

--- For specs: forget what was read.
function Food.Forget() cache = {} end

--- This account's characters a food could be for, this one first: { name, me, class, level, talents,
--- professions }. This character as it is now; another one (same realm and faction: Characters.Mailable)
--- as recorded at its last login, once it has logged in with this version (`talents` recorded: a table, or
--- false on a client that doesn't give them). Never the bank alt (it holds food to sell): not as another
--- character, and not as this one either (Codex review, 2026-12-09: with the switch turned on there, the
--- bank alt kept the food it fits instead of passing it on). A saved record is data: one without a
--- name that is text is skipped (the same review: a damaged one became the mail's recipient, and the
--- preview raised an error).
function Food.Who()
    local list = {}
    local name = ns.PlayerName and ns.PlayerName() or nil
    if type(name) == "string" and name ~= "" and not ns.Config.IsBankAltHere() then
        list[1] = { name = name, me = true, class = ns.Classes.Mine(), level = tonumber((call(UnitLevel, "player"))),
            talents = ns.Characters.Talents(), professions = ns.Characters.Professions() }
    end
    local bank = Util.NameKey(ns.Config.BankAlt())
    for _, c in ipairs(ns.Characters.Mailable()) do
        if type(c.name) == "string" and c.name ~= "" and c.talents ~= nil and tonumber(c.level)
            and Util.NameKey(c.name) ~= bank then
            list[#list + 1] = { name = c.name, class = ns.Classes.Token(c.class), level = tonumber(c.level),
                talents = c.talents, professions = c.professions }
        end
    end
    return list
end

--- What a scan needs to know of a food item, for Valuation and Bags' `decide`, or nil (no food, or its
--- data isn't loaded): { kind, level } and, when one of the account's characters is best for it
--- (Food.Plan over `who`, Food.Who's list read once per scan): `to` (another character: mailed there),
--- `keep` (this character: it stays, before any binding) or `keepLast` (this character, for a Stamina or
--- Armor food with no tank: it stays unless a binding takes it), with the plan's `why`.
function Food.Fact(itemID, who)
    local kind = Food.Of(itemID)
    if not kind then return nil end
    local facts = ns.Paybacks and ns.Paybacks.Facts(itemID) or nil
    if not facts then return nil end
    local fact = { kind = kind, level = tonumber(facts.minLevel) or 0 }
    local plan = Food.Plan(fact, who)
    if plan then
        for _, k in ipairs({ "why", "skill", "profession", "role" }) do fact[k] = plan[k] end
        if not plan.me then
            fact.to = plan.name
        elseif plan.why == "anyone" then
            fact.keepLast = true
        else
            fact.keep = true
        end
    end
    return fact
end

-- Report -----------------------------------------------------------------------------------------------

local function describe(c)
    local trees = {}
    local talents = c.talents
    for i, n in ipairs(type(talents) == "table" and type(talents.points) == "table" and talents.points or {}) do
        trees[#trees + 1] = string.format("%s %s", tostring(type(talents.names) == "table" and talents.names[i] or i), tostring(n))
    end
    local roles = {}
    for role in pairs(Food.Roles(c.class, c.talents)) do roles[#roles + 1] = role end
    table.sort(roles)
    local skills = {}
    for _, s in pairs(Food.SKILLS) do
        local rank = skillOf(c, s.line)
        if rank > 0 then skills[#skills + 1] = string.format("%s %d", s.name, rank) end
    end
    table.sort(skills)
    return string.format("  %s%s: %s level %s; talents %s; eats as %s%s", tostring(c.name), c.me and " (this character)" or "",
        tostring(c.class), tostring(c.level),
        talents == false and "not given by this client" or (#trees > 0 and table.concat(trees, " / ") or "none"),
        #roles > 0 and table.concat(roles, ", ") or "nothing known",
        #skills > 0 and ("; " .. table.concat(skills, ", ")) or "")
end

--- For /mw report: the switch, what this client answers, who counts, and each food in the bags.
function Food.ReportLines()
    local spec = rawget(_G, "C_SpecializationInfo")
    local lines = { string.format("food routing: feature %s, setting %s, tooltips %s, talents call %s",
        ns.Features.On(Food.FEATURE) and "on" or "off", tostring(ns.Config.Get(Food.SETTING)), tostring(Food.CanRead()),
        type(spec) == "table" and type(spec.GetSpecializationInfo) == "function" and "present" or "missing") }
    local who = Food.Who()
    for _, c in ipairs(who) do lines[#lines + 1] = describe(c) end
    local seen = {}
    for _, s in ipairs(ns.Bags and ns.Bags.Slots() or {}) do
        if not seen[s.itemID] then
            seen[s.itemID] = true
            local kind = Food.Of(s.itemID)
            if kind then
                local fact = Food.Fact(s.itemID, who)
                lines[#lines + 1] = string.format("  %s: %s, level %s: %s", tostring(s.link), Food.NAMES[kind],
                    tostring(fact and fact.level), not fact and "item data not loaded"
                        or fact.to and ("to " .. tostring(fact.to) .. " (" .. Food.ToText(fact) .. ")")
                        or (fact.keep or fact.keepLast) and ("stays: " .. Food.KeepText(fact))
                        or "nobody of yours: a binding, or its own rule")
            end
        end
    end
    return lines
end
