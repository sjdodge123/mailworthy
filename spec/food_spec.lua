-- Send food to who eats it (Food.lua; operator, 2026-12-09: "I want each category of food to be routed to
-- the optimal alt", "do some research and find key words"; picks "All As" on
-- media/food-routing-prototype.html). The tooltip texts below are Forever's own, as Wowhead's tooltip data
-- gave them that day.
local loadAddon = require("spec.support.load_addon")

local BANK_ALT = "Roknua Themicrulah"
local REALM, FACTION = "Classic Beta PvP", "Alliance"
local FISHER, TANK, HEALER, BOB = "Fisher Alt", "Tanky Alt", "Healy Alt", "Bob Surname"
local FISHING = 356

local function use(gain, drink)
    return "Use: Restores 665 health over 24 sec.  Must remain seated while " .. (drink and "drinking" or "eating")
        .. ". If you spend at least 10 sec eating, you will become well fed and gain " .. gain
        .. " for 15 min. Additionally, experience gained from kills is increased by 5%."
end

-- itemID -> { name, the level eating it needs, its "Use:" line }
local FOODS = {
    [4593] = { "Bristle Whisker Catfish", 15, use("8 Fishing Skill") },
    [3729] = { "Soothing Turtle Bisque", 15, use("5 Stamina") },
    [2681] = { "Roasted Boar Meat", 1, use("1 Strength") },
    [12209] = { "Lean Wolf Steak", 15, use("5 Agility") },
    [12210] = { "Roast Raptor", 15, use("5 Intellect") },
    [13935] = { "Baked Salmon", 45, use("28 Spell Damage") },
    [249867] = { "Root Tea", 15, use("11 Healing Power", true) },
    [286152] = { "Plated Armorfish", 35, use("150 Armor") },
    [10841] = { "Goldthorn Tea", 25, use("15 Herbalism skill", true) },
    [4599] = { "Cured Ham Steak", 35, "Use: Restores 1673 health over 30 sec.  Must remain seated while eating." },
}
local CATFISH, BISQUE, BOAR, WOLF, RAPTOR, SALMON, ROOT_TEA, HAM = 4593, 3729, 2681, 12209, 12210, 13935, 249867, 4599

local PROT = { points = { 5, 0, 31 }, names = { "Arms", "Fury", "Protection" } }
local HOLY = { points = { 0, 30, 0 }, names = { "Discipline", "Holy", "Shadow" } }
local NONE = { points = { 0, 0, 0 }, names = { "Arcane", "Fire", "Frost" } }

describe("food to who eats it", function()
    local ns, prices

    local function rows(itemID, settings)
        local result = ns.Bags.Evaluate(settings)
        local out = {}
        for _, where in ipairs({ "mail", "keep" }) do
            for _, it in ipairs(result[where]) do
                if it.itemID == itemID then
                    out[#out + 1] = { where = where, to = where == "mail" and (it.result.to or BANK_ALT) or nil,
                        count = it.stacks, reason = it.result.reason, item = it }
                end
            end
        end
        return out, result
    end
    local function row(itemID, settings) return rows(itemID, settings)[1] end
    --- A food in the bags: `o.price` its auction price each (none: no price yet), `o.count`.
    local function food(slot, itemID, o)
        o = o or {}
        local f = FOODS[itemID]
        local it = WowStub.item(itemID, f[1], { class = 0, subclass = 5, sell = o.sell or 4, count = o.count or 5,
            minLevel = f[2], bound = o.bound })
        WowStub.setBag(0, slot, it)
        WowStub.state.tooltipLines[itemID] = { f[3] }
        if o.price then prices[it.hyperlink] = o.price end
        return it
    end
    --- One of this account's other characters, as its last login recorded it.
    local function alt(name, class, level, o)
        o = o or {}
        local talents = o.talents
        if talents == nil and not o.oldVersion then talents = false end
        MailworthyDB.characters[ns.Characters.Key(name, o.realm or REALM, o.faction or FACTION)] = { name = name,
            realm = o.realm or REALM, faction = o.faction or FACTION, class = class, level = level, talents = talents,
            professions = o.fishing and { { name = "Fishing", rank = o.fishing, maxRank = 300, skillLine = FISHING } } or {} }
    end
    local function me(class, level, talents, fishing)
        local S = WowStub.state
        S.class, S.level = { class:sub(1, 1) .. class:sub(2):lower(), class, 1 }, level
        S.talents = talents and (function()
            local list = {}
            for i, n in ipairs(talents.points) do list[i] = { name = talents.names[i], points = n } end
            return list
        end)() or nil
        if fishing then
            S.professions[#S.professions + 1] = { index = 8, name = "Fishing", rank = fishing, maxRank = 300, skillLine = FISHING }
        end
    end

    before_each(function()
        ns = loadAddon()
        WowStub.state.serverTime = ns.Valuation.LAUNCH_EPOCH + 20 * 86400
        prices = {}
        _G.Auctionator = { API = { v1 = {
            GetAuctionPriceByItemLink = function(_, l) return prices[l] end,
            GetAuctionAgeByItemLink = function() return 0 end,
        } } }
        ns.Fire("PLAYER_LOGIN")
        ns.Config.SetBankAlt(BANK_ALT)
    end)
    after_each(function() _G.Auctionator = nil end)

    describe("the key words (pure)", function()
        it("each kind, from Forever's own sentence", function()
            for gain, kind in pairs({ ["8 Fishing Skill"] = "fishing", ["15 Herbalism skill"] = "herbalism",
                ["5 Stamina"] = "stamina", ["150 Armor"] = "armor", ["20 Strength"] = "strength", ["1 Agility"] = "agility",
                ["40 Attack Power"] = "attack", ["1% Critical Strike chance"] = "crit", ["28 Spell Damage"] = "spell",
                ["20 Intellect"] = "intellect", ["20 Spirit"] = "spirit", ["44 Healing Power"] = "healing",
                ["22 Healing done"] = "healing" }) do
                assert.equal(kind, ns.Food.KindOf(use(gain)), gain)
            end
            -- Classic's older wording ("10 seconds eating you will become well fed")
            assert.equal("stamina", ns.Food.KindOf("Use: Restores 3063 health over 30 sec.  Must remain seated while "
                .. "eating.  If you spend at least 10 seconds eating you will become well fed and gain 25 Stamina for 15 min."))
        end)

        it("every kind has a name, and every word list names only kinds", function()
            for _, kind in ipairs(ns.Food.KINDS) do
                assert.is_string(ns.Food.NAMES[kind])
                assert.truthy(ns.Food.SKILLS[kind] or ns.Food.FITS[kind], kind .. " has nobody it is best for")
            end
            for _, lang in ipairs(ns.Food.WORDS) do
                local seen = {}
                for _, w in ipairs(lang.words) do
                    assert.truthy(w[2] == false or ns.Food.NAMES[w[2]], lang.locale .. ": " .. tostring(w[2]))
                    seen[w[2]] = true
                end
                for _, kind in ipairs(ns.Food.KINDS) do assert.is_true(seen[kind], lang.locale .. " has no word for " .. kind) end
            end
        end)

        it("no food Mailworthy routes: plain food, water, a zone's speed, a feast, anything else", function()
            assert.is_nil(ns.Food.KindOf(FOODS[HAM][3]))
            assert.is_nil(ns.Food.KindOf("Use: Restores 546 mana over 21 sec.  Must remain seated while drinking."))
            assert.is_nil(ns.Food.KindOf(use("15% movement speed while in Westfall")))
            assert.is_nil(ns.Food.KindOf(use("20 Attack Power, 23 Spell Damage, 44 Healing Power, and 10 Stamina")),
                "a feast: an attack and a spell bonus in one")
            assert.is_nil(ns.Food.KindOf("Strength and Stamina for everyone"), "not the well fed sentence")
            assert.is_nil(ns.Food.KindOf(nil))
            assert.is_nil(ns.Food.KindOf(42))
        end)

        it("several stats: the first one named", function()
            assert.equal("strength", ns.Food.KindOf(use("25 Strength and 10 Stamina")))
            assert.equal("stamina", ns.Food.KindOf(use("2 Stamina and Spirit")))
            assert.equal("spell", ns.Food.KindOf(use("25 Spell Damage, 55 Healing Power, and 10 Stamina")))
        end)

        it("colour codes around the line don't count", function()
            assert.equal("fishing", ns.Food.KindOf("|cff00ff00" .. use("8 Fishing Skill") .. "|r"))
        end)

        it("German, French, Spanish, Portuguese and Russian clients: their own words", function()
            local function de(gain)
                return "Benutzen: Stellt im Verlauf von 24 Sek. 665 Gesundheit wieder her. Ihr müsst beim Essen sitzen "
                    .. "bleiben. Wenn Ihr mindestens 10 Sek. mit Essen verbringt, werdet Ihr satt und erhaltet 15 Min. lang "
                    .. gain .. ". Außerdem wird die durch Siege erhaltene Erfahrung um 5% erhöht."
            end
            assert.equal("fishing", ns.Food.KindOf(de("8 Angelfertigkeit")))
            assert.equal("herbalism", ns.Food.KindOf(de("15 Kräuterkundefertigkeit")))
            assert.equal("stamina", ns.Food.KindOf(de("5 Ausdauer")))
            assert.equal("armor", ns.Food.KindOf(de("150 Rüstung")))
            assert.equal("strength", ns.Food.KindOf(de("20 Stärke")))
            assert.equal("agility", ns.Food.KindOf(de("20 Beweglichkeit")))
            assert.equal("intellect", ns.Food.KindOf(de("20 Intelligenz")))
            assert.equal("spirit", ns.Food.KindOf(de("20 Willenskraft")))
            assert.equal("attack", ns.Food.KindOf(de("40 Angriffskraft")))
            assert.equal("spell", ns.Food.KindOf(de("28 Zauberschaden")))
            assert.equal("healing", ns.Food.KindOf(de("44 Heilkraft")))
            assert.equal("crit", ns.Food.KindOf(de("1% kritische Trefferchance")))
            assert.is_nil(ns.Food.KindOf(de("15% Bewegungsgeschwindigkeit, während Ihr Euch in Westfall befindet")))
            -- French: a typographic apostrophe and no-break spaces, as the client writes them
            local function fr(bonus)
                return "Si vous passez au moins 10 secondes à manger, vous obtiendrez l\226\128\153effet Bien nourri et "
                    .. "bénéficierez d\226\128\153un bonus de " .. bonus .. " pendant 15 min. L\226\128\153expérience que vous "
                    .. "gagnez en éliminant des adversaires est également augmentée de 5\194\160%."
            end
            assert.equal("fishing", ns.Food.KindOf(fr("8 à la compétence en pêche")))
            assert.equal("stamina", ns.Food.KindOf(fr("5 à l\226\128\153Endurance")))
            assert.equal("strength", ns.Food.KindOf(fr("20 à la Force")))
            assert.equal("agility", ns.Food.KindOf(fr("20 à l\226\128\153Agilité")))
            assert.equal("intellect", ns.Food.KindOf(fr("20 à l\226\128\153Intelligence")))
            assert.equal("spirit", ns.Food.KindOf(fr("20 à l\226\128\153Esprit")))
            assert.equal("armor", ns.Food.KindOf(fr("150 à l\226\128\153Armure")))
            assert.equal("attack", ns.Food.KindOf(fr("40 à la puissance d\226\128\153attaque")))
            assert.equal("spell", ns.Food.KindOf(fr("28 aux dégâts des sorts")))
            assert.equal("healing", ns.Food.KindOf(fr("44 à la puissance des soins")))
            assert.equal("crit", ns.Food.KindOf(fr("1\194\160% aux chances de coup critique")))
            assert.is_nil(ns.Food.KindOf(fr("15 % à la vitesse de déplacement dans la marche de l\226\128\153Ouest")))
            local function es(gain)
                return "Si pasas al menos 10 s comiendo, quedarás bien alimentado y recibirás " .. gain
                    .. " durante 15 min. Además, la experiencia obtenida al matar enemigos aumenta un 5%."
            end
            assert.equal("fishing", ns.Food.KindOf(es("8 p. de habilidad en pesca")))
            assert.equal("stamina", ns.Food.KindOf(es("5 p. de aguante")))
            assert.equal("strength", ns.Food.KindOf(es("20 p. de fuerza")))
            assert.equal("attack", ns.Food.KindOf(es("40 p. de poder de ataque")))
            assert.equal("spell", ns.Food.KindOf(es("28 p. de daño con hechizos")))
            assert.equal("healing", ns.Food.KindOf(es("44 p. de poder de sanación")))
            assert.equal("crit", ns.Food.KindOf(es("un 1% de probabilidad de golpe crítico")))
            assert.equal("spirit", ns.Food.KindOf(es("20 p. de espíritu")))
            local function pt(gain)
                return "Se você passar pelo menos 10 s comendo, ficará bem alimentado e obterá " .. gain
                    .. " por 15 min. Além disso, a experiência obtida com os abates é aumentada em 5%."
            end
            assert.equal("fishing", ns.Food.KindOf(pt("8 de perícia em Pesca")))
            assert.equal("stamina", ns.Food.KindOf(pt("5 de Vigor")))
            assert.equal("strength", ns.Food.KindOf(pt("20 de Força")))
            assert.equal("spell", ns.Food.KindOf(pt("28 de dano mágico")))
            assert.equal("healing", ns.Food.KindOf(pt("44 de Poder de Cura")))
            assert.equal("armor", ns.Food.KindOf(pt("150 de Armadura")))
            local function ru(what)
                return "По истечении 10 секунд персонаж насыщается, и его " .. what .. " на 15 мин. Кроме того, количество "
                    .. "опыта, получаемого за убийство противников, увеличивается на 5%."
            end
            assert.equal("fishing", ns.Food.KindOf(ru("навык рыбной ловли повышается на 8")))
            assert.equal("stamina", ns.Food.KindOf(ru("выносливость повышается на 5")))
            assert.equal("strength", ns.Food.KindOf(ru("сила повышается на 20")))
            assert.equal("attack", ns.Food.KindOf(ru("сила атаки увеличивается на 40")), "not Strength: the longer words first")
            assert.equal("healing", ns.Food.KindOf(ru("сила исцеления увеличивается на 44")))
            assert.equal("spell", ns.Food.KindOf(ru("урон от заклинаний увеличивается на 28")))
            assert.equal("spirit", ns.Food.KindOf(ru("дух повышается на 20")))
            assert.equal("armor", ns.Food.KindOf(ru("броня укрепляется на 150")))
        end)
    end)

    describe("who eats what (pure)", function()
        it("the tree with the most points, the first of two with as many; none with no point spent", function()
            assert.same({ 3, "Protection" }, { ns.Food.Tree(PROT) })
            assert.same({ 1, "Arms" }, { ns.Food.Tree({ points = { 20, 0, 20 }, names = { "Arms", "Fury", "Protection" } }) })
            assert.is_nil(ns.Food.Tree(NONE))
            assert.is_nil(ns.Food.Tree(false))
            assert.is_nil(ns.Food.Tree(nil))
            assert.same({ 2 }, { ns.Food.Tree({ points = { 0, 3 } }) }, "no names: the index alone")
        end)

        it("a class's roles, then its talents'", function()
            local function roles(class, points)
                local list = {}
                for role in pairs(ns.Food.Roles(class, points and { points = points } or false)) do list[#list + 1] = role end
                table.sort(list)
                return table.concat(list, ",")
            end
            assert.equal("strength", roles("WARRIOR"))
            assert.equal("strength", roles("WARRIOR", { 31, 20, 0 }))
            assert.equal("strength,tank", roles("WARRIOR", { 5, 0, 31 }))
            assert.equal("healer", roles("PALADIN", { 31, 0, 0 }))
            assert.equal("strength,tank", roles("PALADIN", { 0, 31, 0 }))
            assert.equal("strength", roles("PALADIN", { 0, 0, 31 }))
            assert.equal("agility", roles("ROGUE", { 0, 31, 0 }))
            assert.equal("agility", roles("HUNTER"))
            assert.equal("healer", roles("PRIEST"))
            assert.equal("healer", roles("PRIEST", { 31, 0, 0 }))
            assert.equal("caster", roles("PRIEST", { 0, 0, 31 }))
            assert.equal("caster", roles("SHAMAN", { 31, 0, 0 }))
            assert.equal("strength", roles("SHAMAN", { 0, 31, 0 }))
            assert.equal("healer", roles("SHAMAN", { 0, 0, 31 }))
            assert.equal("caster", roles("MAGE", { 0, 0, 31 }))
            assert.equal("caster", roles("WARLOCK"))
            assert.equal("caster", roles("DRUID", { 31, 0, 0 }))
            assert.equal("agility,offtank", roles("DRUID", { 0, 31, 0 }))
            assert.equal("agility,offtank", roles("DRUID"))
            assert.equal("healer", roles("DRUID", { 0, 0, 31 }))
            assert.equal("", roles("DEATHKNIGHT"))
            assert.equal("", roles(nil))
        end)

        local function who(list)
            local out = {}
            for i, c in ipairs(list) do
                out[i] = { name = c[1], class = c[2], level = c[3], talents = c[4] or false, me = c.me,
                    professions = c.fishing and { { skillLine = FISHING, rank = c.fishing } } or {} }
            end
            return out
        end

        it("a skill food: the highest skill that can eat it", function()
            local plan = ns.Food.Plan({ kind = "fishing", level = 15 }, who({
                { "Me Here", "MAGE", 30, me = true, fishing = 80 }, { FISHER, "ROGUE", 20, fishing = 225 },
                { "Too Young", "MAGE", 10, fishing = 300 }, { "No Rod", "WARRIOR", 60 } }))
            assert.equal(FISHER, plan.name)
            assert.same({ "skill", 225, "Fishing", false }, { plan.why, plan.skill, plan.profession, plan.me })
            assert.is_nil(ns.Food.Plan({ kind = "fishing", level = 15 }, who({ { "No Rod", "WARRIOR", 60 } })),
                "nobody fishes: nobody")
            plan = ns.Food.Plan({ kind = "fishing", level = 15 }, who({
                { FISHER, "ROGUE", 20, fishing = 150 }, { "Me Here", "MAGE", 30, me = true, fishing = 150 } }))
            assert.is_true(plan.me, "as good as another: this character")
        end)

        it("a stat food: the first group of roles anyone has, then the lowest level that can eat it", function()
            local chars = who({ { "Me Here", "MAGE", 60, NONE, me = true }, { "Big Tank", "WARRIOR", 48, PROT },
                { TANK, "WARRIOR", 22, PROT }, { "Small Tank", "WARRIOR", 12, PROT }, { "Fury Guy", "WARRIOR", 16 } })
            local plan = ns.Food.Plan({ kind = "stamina", level = 15 }, chars)
            assert.same({ TANK, "role", "protection warrior" }, { plan.name, plan.why, plan.role:lower() })
            assert.equal("Fury Guy", ns.Food.Plan({ kind = "strength", level = 15 }, chars).name,
                "Strength: every warrior, the lowest level that can eat it")
            assert.equal("Small Tank", ns.Food.Plan({ kind = "strength", level = 1 }, chars).name)
            assert.is_true(ns.Food.Plan({ kind = "spell", level = 45 }, chars).me)
            assert.is_nil(ns.Food.Plan({ kind = "healing", level = 15 }, chars), "nobody heals")
            assert.is_nil(ns.Food.Plan({ kind = "agility", level = 15 }, chars))
        end)

        it("Intellect: a caster before a healer; Spirit: a healer before a caster", function()
            local chars = who({ { "Mage One", "MAGE", 40 }, { HEALER, "PRIEST", 20, HOLY } })
            assert.equal("Mage One", ns.Food.Plan({ kind = "intellect", level = 15 }, chars).name)
            assert.equal(HEALER, ns.Food.Plan({ kind = "spirit", level = 15 }, chars).name)
            assert.equal(HEALER, ns.Food.Plan({ kind = "intellect", level = 15 }, who({ { HEALER, "PRIEST", 20, HOLY } })).name,
                "no caster: the healer")
        end)

        it("Stamina with no tank: a Feral druid, then anyone, the lowest level; no such thing for other stats", function()
            local plan = ns.Food.Plan({ kind = "stamina", level = 15 }, who({ { "Mage One", "MAGE", 17 },
                { "Bear", "DRUID", 40, { points = { 0, 30, 0 }, names = { "Balance", "Feral Combat", "Restoration" } } } }))
            assert.same({ "Bear", "role" }, { plan.name, plan.why })
            plan = ns.Food.Plan({ kind = "stamina", level = 15 }, who({ { "Mage One", "MAGE", 40 }, { "Mage Two", "MAGE", 17 } }))
            assert.same({ "Mage Two", "anyone" }, { plan.name, plan.why })
            assert.equal("anyone", ns.Food.Plan({ kind = "armor", level = 35 }, who({ { "Mage One", "MAGE", 40 } })).why)
            assert.is_nil(ns.Food.Plan({ kind = "strength", level = 15 }, who({ { "Mage One", "MAGE", 40 } })))
            assert.is_nil(ns.Food.Plan({ kind = "stamina", level = 15 }, who({ { "Mage One", "MAGE", 10 } })), "too young")
            assert.is_nil(ns.Food.Plan({ kind = "stamina", level = 15 }, {}))
            assert.is_nil(ns.Food.Plan({ kind = "gold", level = 1 }, who({ { "Mage One", "MAGE", 40 } })))
        end)

        it("the row's reasons (pick 8A)", function()
            assert.equal("Fisher has your highest Fishing (225)",
                ns.Food.ToText({ to = FISHER, why = "skill", skill = 225, profession = "Fishing" }))
            assert.equal("Tanky is your Protection warrior", ns.Food.ToText({ to = TANK, why = "role", role = "Protection warrior" }))
            assert.equal("Tanky can eat it, and you have no tank", ns.Food.ToText({ to = TANK, why = "anyone" }))
            assert.equal("your Protection warrior eats it", ns.Food.KeepText({ why = "role", role = "Protection warrior" }))
            assert.equal("you have your highest Fishing (225)", ns.Food.KeepText({ why = "skill", skill = 225, profession = "Fishing" }))
            assert.equal("you can eat it, and you have no tank", ns.Food.KeepText({ why = "anyone" }))
        end)

        it("a binding's kind of eater: what it takes, and how well it fits", function()
            assert.equal(1, ns.Food.TierFor("stamina", "tank"))
            assert.equal(1, ns.Food.TierFor("armor", "tank"))
            assert.is_nil(ns.Food.TierFor("stamina", "strength"))
            assert.equal(1, ns.Food.TierFor("attack", "strength"))
            assert.equal(1, ns.Food.TierFor("crit", "agility"))
            assert.equal(1, ns.Food.TierFor("intellect", "caster"))
            assert.equal(2, ns.Food.TierFor("intellect", "healer"))
            assert.equal(2, ns.Food.TierFor("spirit", "caster"))
            assert.equal(1, ns.Food.TierFor("fishing", "fishing"))
            assert.is_nil(ns.Food.TierFor("fishing", "herbalism"))
            assert.is_nil(ns.Food.TierFor("healing", "caster"))
            assert.is_nil(ns.Food.TierFor("stamina", "offtank"), "no such binding")
            assert.is_nil(ns.Food.TierFor("stamina", nil))
            assert.equal("strength", ns.Food.GroupFor("WARRIOR"))
            assert.equal("healer", ns.Food.GroupFor("PRIEST"))
            assert.equal("caster", ns.Food.GroupFor("MAGE"))
            assert.is_nil(ns.Food.GroupFor(nil))
            for _, group in ipairs(ns.Food.GROUPS) do
                assert.is_string(ns.Food.GROUP_NAMES[group])
                assert.is_string(ns.Food.GROUP_MATS[group])
                assert.equal("food:" .. group, ns.Routes.FOOD[group])
            end
        end)
    end)

    describe("what is recorded", function()
        it("a login records this character's talent trees; a point spent updates them", function()
            me("WARRIOR", 30, PROT)
            ns.Fire("PLAYER_LOGIN")
            local entry = MailworthyDB.characters[ns.Characters.Key("Rettana Quilwrit", REALM, FACTION)]
            assert.same({ points = { 5, 0, 31 }, names = { "Arms", "Fury", "Protection" } }, entry.talents)
            WowStub.state.talents[1].points, WowStub.state.level = 6, 31
            ns.Fire("CHARACTER_POINTS_CHANGED")
            assert.equal(6, entry.talents.points[1])
            assert.equal(31, entry.level)
        end)

        it("a client that gives no talents: false, and the class alone decides", function()
            assert.is_false(ns.Characters.Talents(), "the stub's call names no tree")
            local real = _G.C_SpecializationInfo
            _G.C_SpecializationInfo = nil
            finally(function() _G.C_SpecializationInfo = real end)
            assert.is_false(ns.Characters.Talents())
            _G.C_SpecializationInfo = { GetSpecializationInfo = function() error("no such call") end }
            assert.is_false(ns.Characters.Talents())
            -- a call that raises past the last tree keeps the trees it gave
            _G.C_SpecializationInfo = { GetSpecializationInfo = function(i)
                if i > 3 then error("no such tree") end
                return i, "Tree " .. i, "", 0, nil, nil, i * 5
            end }
            assert.same({ points = { 5, 10, 15 }, names = { "Tree 1", "Tree 2", "Tree 3" } }, ns.Characters.Talents())
        end)
    end)

    describe("at the mailbox", function()
        it("your fishing food goes to your highest Fishing, whatever its price", function()
            alt(FISHER, "MAGE", 30, { fishing = 225 })
            alt("Other Rod", "WARRIOR", 40, { fishing = 100 })
            food(1, CATFISH, { count = 10, price = 9000 }) -- 90s each: the auction house would take it
            local r = row(CATFISH)
            assert.equal("mail", r.where)
            assert.equal(FISHER, r.to)
            local res = r.item.result
            assert.equal("friend", res.route)
            assert.equal("Fishing food", res.what)
            assert.equal("Fishing food: Fisher has your highest Fishing (225)", res.reason)
            assert.equal("friend", ns.Valuation.Verdict(r.item, false), "tagged like any mail to a player")
            prices = {}
            assert.equal(FISHER, row(CATFISH).to, "with no price yet")
            _G.Auctionator = nil
            assert.equal(FISHER, row(CATFISH).to, "and with no price source at all")
        end)

        it("this character is the one: it stays, before any binding, and is no hard keep", function()
            me("WARRIOR", 20, nil, 240)
            alt(FISHER, "MAGE", 30, { fishing = 225 })
            ns.Routes.Add(BOB, ns.Routes.FOOD.fishing)
            food(1, CATFISH, { price = 9000 })
            local r = row(CATFISH)
            assert.equal("keep", r.where)
            assert.equal("food", r.item.result.kind)
            assert.equal("you have your highest Fishing (240)", r.reason)
            assert.is_false(ns.Valuation.HardKeep(r.item.result))
            assert.is_nil(ns.Valuation.Verdict(r.item, false), "no bag tag: it is eaten from the bags")
            assert.same({ ns.Routes.Key(ns.Routes.FOOD.fishing, BOB) }, { r.item.choices[1].key }, "the row can still send it to Bob")
        end)

        it("too young to eat it doesn't count; with nobody of yours it follows its own rule, as before", function()
            alt(FISHER, "MAGE", 12, { fishing = 225 })
            food(1, CATFISH, { price = 9000 })
            local with = row(CATFISH)
            ns.Config.Set("sendFood", false)
            local without = row(CATFISH)
            assert.equal(BANK_ALT, with.to)
            assert.same({ without.where, without.reason }, { with.where, with.reason })
        end)

        it("Stamina food: your Protection tank, the lowest level that can eat it", function()
            alt("Big Tank", "WARRIOR", 48, { talents = PROT })
            alt(TANK, "WARRIOR", 22, { talents = PROT })
            alt("Fury Guy", "WARRIOR", 16)
            food(1, BISQUE, { sell = 300, price = 329 })
            local r = row(BISQUE)
            assert.equal(TANK, r.to)
            assert.equal("Stamina food: Tanky is your Protection warrior", r.reason)
            assert.equal("Stamina food", r.item.result.what)
        end)

        it("this character is the tank: \"your Protection warrior eats it\"", function()
            me("WARRIOR", 20, PROT)
            alt("Big Tank", "WARRIOR", 48, { talents = PROT })
            food(1, BISQUE)
            local r = row(BISQUE)
            assert.equal("keep", r.where)
            assert.equal("your Protection warrior eats it", r.reason)
        end)

        it("no tank: a Tank food binding's player first, then anyone of yours; this character stays last", function()
            me("MAGE", 20)
            alt("Mage Two", "MAGE", 17)
            food(1, BISQUE)
            assert.equal("Mage Two", row(BISQUE).to)
            assert.equal("Stamina food: Mage can eat it, and you have no tank", row(BISQUE).reason)
            ns.Routes.Add(BOB, ns.Routes.FOOD.tank)
            local r = row(BISQUE)
            assert.equal(BOB, r.to, "the binding you made comes before anyone")
            assert.equal("Tank food", r.item.result.what)
            -- and when the anyone is this character
            me("MAGE", 16)
            assert.equal(BOB, row(BISQUE).to)
            ns.Routes.Remove(ns.Routes.Key(ns.Routes.FOOD.tank, BOB))
            r = row(BISQUE)
            assert.equal("keep", r.where)
            assert.equal("you can eat it, and you have no tank", r.reason)
            assert.equal("food", r.item.result.kind)
        end)

        it("your own characters come before a friend's binding; the binding when none of yours eats it", function()
            me("MAGE", 30)
            alt(HEALER, "PRIEST", 20, { talents = HOLY })
            ns.Routes.Add(BOB, ns.Routes.FOOD.healer)
            ns.Routes.Add(BOB, ns.Routes.FOOD.strength)
            food(1, ROOT_TEA)
            food(2, BOAR)
            assert.equal(HEALER, row(ROOT_TEA).to, "yours first")
            local r = row(BOAR)
            assert.equal(BOB, r.to, "no Strength character of yours: Bob's binding")
            assert.equal("Strength food go to Bob Surname", r.reason)
            local choices = row(ROOT_TEA).item.choices
            assert.same({ ns.Food.Key(HEALER), ns.Routes.Key(ns.Routes.FOOD.healer, BOB) }, { choices[1].key, choices[2].key })
            assert.equal("Friend", ns.Routes.PickLabel(choices[1].key, choices), "one of your characters reads Friend")
            assert.equal("Friend", ns.Routes.PickLabel(choices[2].key, choices))
        end)

        it("a binding's cap: at or above it, the normal rule; under it, the friend", function()
            ns.Routes.Add(BOB, ns.Routes.FOOD.agility) -- 10s each
            food(1, WOLF, { price = 900 })
            assert.equal(BOB, row(WOLF).to)
            prices = {}
            food(1, WOLF, { price = 1500 })
            local r = row(WOLF)
            assert.equal(BANK_ALT, r.to)
            assert.equal("ah", r.item.result.route)
        end)

        it("two bindings: the one the food fits best", function()
            ns.Routes.Add(BOB, ns.Routes.FOOD.healer)
            ns.Routes.Add("Carol Caster", ns.Routes.FOOD.caster)
            food(1, RAPTOR)
            assert.equal("Carol Caster", row(RAPTOR).to, "Intellect: a caster before a healer")
            ns.Routes.Remove(ns.Routes.Key(ns.Routes.FOOD.caster, "Carol Caster"))
            assert.equal(BOB, row(RAPTOR).to, "no caster bound: the healer")
        end)

        it("a binding naming this character keeps its kind here, whoever else fits", function()
            me("MAGE", 30)
            alt(TANK, "WARRIOR", 22, { talents = PROT })
            ns.Routes.Add("Rettana Quilwrit", ns.Routes.FOOD.tank)
            food(1, BISQUE)
            local r = row(BISQUE)
            assert.equal("keep", r.where)
            assert.equal("forMe", r.item.result.kind)
            assert.same({}, r.item.choices, "no pick moves it")
        end)

        it("a binding naming this character beside a friend's: it is this character's, no pick moves it (Codex)", function()
            me("MAGE", 30)
            ns.Routes.Add("Rettana Quilwrit", ns.Routes.FOOD.caster)
            ns.Routes.Add(BOB, ns.Routes.FOOD.caster)
            food(1, RAPTOR)
            local r = row(RAPTOR)
            assert.equal("keep", r.where)
            assert.equal("forMe", r.item.result.kind, "bound to this character, not only its own food")
            assert.same({}, r.item.choices, "Bob's binding isn't on the row's switch")
            -- without the one naming this character: its own food, and the switch can send it to Bob
            ns.Routes.Remove(ns.Routes.Key(ns.Routes.FOOD.caster, "Rettana Quilwrit"))
            r = row(RAPTOR)
            assert.equal("food", r.item.result.kind)
            assert.equal(1, #r.item.choices)
        end)

        it("a damaged saved record is never a food's recipient, and the scan goes on (Codex review)", function()
            me("MAGE", 60)
            MailworthyDB.characters["broken"] = { name = {}, realm = REALM, faction = FACTION, class = "MAGE", level = 20,
                talents = false, professions = "none" }
            MailworthyDB.characters["nameless"] = { name = "", realm = REALM, faction = FACTION, class = "MAGE", level = 20,
                talents = false }
            MailworthyDB.characters["odd"] = { name = "Odd One", realm = REALM, faction = FACTION, class = 7, level = "x",
                talents = "yes", professions = { "Fishing" } }
            food(1, RAPTOR)
            local r = row(RAPTOR)
            assert.equal("keep", r.where)
            assert.equal("your mage eats it", r.reason)
            for _, c in ipairs(ns.Food.Who()) do assert.is_string(c.name) end
            assert.has_no.errors(function() ns.Food.ReportLines() end)
        end)

        it("on the bank alt with the switch turned on: it passes food on, never keeps it as its own (Codex)", function()
            me("MAGE", 30)
            ns.Config.SetBankAlt("Rettana Quilwrit")
            ns.Config.Set("sendFood", true)
            alt("Mage Two", "MAGE", 40)
            food(1, RAPTOR)
            local r = row(RAPTOR)
            assert.equal("mail", r.where)
            assert.equal("Mage Two", r.to, "the bank alt is no eater: the other mage")
            WowStub.setBag(0, 1, nil)
            food(2, BOAR)
            assert.is_true(row(BOAR) == nil or row(BOAR).item.result.kind ~= "food",
                "nobody of the account: never kept as the bank alt's food")
        end)

        it("never the bank alt, another faction, another realm, or a character that hasn't logged in with this version", function()
            alt(BANK_ALT, "WARRIOR", 60, { talents = PROT, fishing = 300 })
            alt("Grom Other", "WARRIOR", 60, { talents = PROT, fishing = 300, faction = "Horde" })
            alt("Far Away", "WARRIOR", 60, { talents = PROT, fishing = 300, realm = "Elsewhere" })
            alt("Old Version", "WARRIOR", 60, { oldVersion = true, fishing = 300 })
            food(1, CATFISH, { price = 9000 })
            food(2, BISQUE, { sell = 300, price = 9000 })
            local r = row(CATFISH)
            assert.equal(BANK_ALT, r.to)
            assert.equal("ah", r.item.result.route, "to the bank alt for the auction house, as before: not as its food")
            assert.equal("ah", row(BISQUE).item.result.route)
        end)

        it("never past a lock, a pin, a failed price call, a soulbound or a conjured food", function()
            alt(FISHER, "MAGE", 30, { fishing = 225 })
            local it = food(1, CATFISH, { price = 300 })
            ns.Locks.ToggleItem(CATFISH, it.hyperlink, "spec")
            assert.equal("keep", row(CATFISH).where)
            assert.equal("locked", row(CATFISH).item.result.kind)
            ns.Locks.ToggleItem(CATFISH, it.hyperlink, "spec")
            assert.equal(FISHER, row(CATFISH).to)
            ns.Pins.Set(CATFISH, it.hyperlink, "bank", "spec")
            assert.equal(BANK_ALT, row(CATFISH).to, "a bank pin: to the bank alt")
            ns.Pins.Set(CATFISH, it.hyperlink, nil, "spec")
            assert.equal(FISHER, row(CATFISH).to)
            _G.Auctionator.API.v1.GetAuctionPriceByItemLink = function() error("boom") end
            assert.equal("keep", row(CATFISH).where, "a failed price call: it stays")
            _G.Auctionator.API.v1.GetAuctionPriceByItemLink = function(_, l) return prices[l] end
            WowStub.state.conjured[CATFISH] = true
            ns.Conjured.Forget(true)
            assert.is_nil(row(CATFISH), "conjured: never listed")
            WowStub.state.conjured[CATFISH] = nil
            ns.Conjured.Forget(true)
            food(1, CATFISH, { bound = true })
            assert.is_nil(row(CATFISH), "soulbound: never listed")
        end)

        it("plain food, and a food whose data hasn't loaded, follow their own rule", function()
            alt(TANK, "WARRIOR", 40, { talents = PROT })
            food(1, HAM, { price = 9000 })
            assert.equal(BANK_ALT, row(HAM).to)
            food(2, BISQUE, { price = 9000, sell = 300 })
            WowStub.state.uncached[BISQUE] = true
            local r = row(BISQUE)
            assert.is_true(r.to ~= TANK, "its tooltip isn't there yet: not routed")
            WowStub.state.uncached[BISQUE] = nil
            assert.equal(TANK, row(BISQUE).to, "asked again once it is")
        end)

        it("only a consumable's tooltip is read, and a food's kind is remembered", function()
            alt(TANK, "WARRIOR", 40, { talents = PROT })
            WowStub.setBag(0, 1, WowStub.item(2589, "Linen Cloth", { count = 20, class = 7, subclass = 5 }))
            WowStub.state.tooltipLines[2589] = { FOODS[BISQUE][3] }
            assert.is_true(row(2589).to ~= TANK, "a trade good, whatever its tooltip says")
            food(2, BISQUE)
            assert.equal("stamina", ns.Food.Of(BISQUE))
            local reads = WowStub.state.tooltipReads
            assert.equal("stamina", ns.Food.Of(BISQUE))
            assert.is_nil(ns.Food.Of(HAM))
            assert.equal(reads, WowStub.state.tooltipReads - 1, "a kind is remembered; an unknown item is asked")
        end)
    end)

    describe("the row's switch", function()
        it("Me puts a food back on its own rule for the visit; the tooltip names who it goes to and why", function()
            alt(FISHER, "MAGE", 30, { fishing = 225 })
            food(1, CATFISH, { count = 10, price = 9000 })
            local r = row(CATFISH)
            assert.equal(ns.Food.Key(FISHER), r.item.pickState)
            assert.equal("Friend", ns.Routes.PickLabel(r.item.pickState, r.item.choices))
            assert.same({ "Me", "Friend" }, { ns.MailWindow.SegmentText(r.item, ns.Routes.MINE),
                ns.MailWindow.SegmentText(r.item, r.item.pickState) })
            ns.Routes.Pick(ns.Routes.PickKey(r.item), ns.Routes.MINE)
            r = row(CATFISH)
            assert.equal(BANK_ALT, r.to)
            assert.equal("ah", r.item.result.route)
            assert.is_true(r.item.result.picked)
            assert.equal(1, #r.item.choices, "and the switch can send it to the fisher again")
            ns.Routes.Pick(ns.Routes.PickKey(r.item), ns.Food.Key(FISHER))
            assert.equal(FISHER, row(CATFISH).to)
            ns.Fire("MAIL_CLOSED")
            assert.equal(FISHER, row(CATFISH).to, "the pick lasted one visit; its own route again")
        end)

        it("a kept food: the switch sends it to a friend's binding", function()
            me("WARRIOR", 20, PROT)
            ns.Routes.Add(BOB, ns.Routes.FOOD.tank)
            food(1, BISQUE)
            local r = row(BISQUE)
            assert.equal("keep", r.where)
            ns.Routes.Pick(ns.Routes.PickKey(r.item), r.item.choices[1].key)
            r = row(BISQUE)
            assert.equal(BOB, r.to)
            assert.is_true(r.item.result.picked)
        end)
    end)

    describe("a Food binding", function()
        it("Routes.Add makes one per kind of eater, to the player named, with the default cap", function()
            local r = assert(ns.Routes.Add(BOB, ns.Routes.FOOD.tank, { class = "WARRIOR" }))
            assert.equal("tank", r.food)
            assert.equal("WARRIOR", r.toClass)
            assert.equal(ns.Routes.DEFAULT_CAP, r.cap)
            assert.equal("food:tank|bob surname", r.key)
            assert.equal("Tank food", ns.Routes.What(r))
            assert.equal("Tank food to Bob Surname", ns.Routes.Describe(r))
            assert.same({ BOB, false }, { ns.Routes.Recipient(r) })
            assert.is_nil(ns.Routes.Skill(r))
            assert.is_nil(ns.Routes.Add(BOB, ns.Routes.FOOD.tank), "already bound")
            assert.truthy(ns.Routes.Add(BOB, ns.Routes.FOOD.fishing), "another kind is another binding")
            assert.equal(2, ns.Routes.Count())
            assert.is_nil(ns.Routes.Add(BOB, "food:cake"), "no such kind")
            assert.is_true(ns.Routes.Remove(r.key))
            assert.equal(1, ns.Routes.Count())
        end)

        it("a record with a profession and a stray food field is its profession's binding", function()
            assert.is_nil(ns.Routes.FoodGroup({ to = BOB, profession = 333, food = "tank" }))
            assert.is_nil(ns.Routes.FoodGroup({ to = BOB, class = "MAGE", food = "tank" }))
            assert.is_nil(ns.Routes.FoodGroup({ to = BOB, potions = "healing", food = "tank" }))
            assert.is_nil(ns.Routes.FoodGroup({ to = BOB, food = true }))
            assert.equal("tank", ns.Routes.FoodGroup({ to = BOB, food = "tank" }))
        end)

        it("takes only food, and only its kind: no potion, no cloth, no other stat", function()
            ns.Routes.Add(BOB, ns.Routes.FOOD.tank)
            food(1, BISQUE)
            food(2, WOLF, { price = 300 })
            food(3, HAM, { price = 300 })
            WowStub.setBag(0, 4, WowStub.item(858, "Lesser Healing Potion", { count = 5, sell = 25, class = 0 }))
            assert.equal(BOB, row(BISQUE).to)
            assert.is_true(row(WOLF).to ~= BOB)
            assert.is_true(row(HAM).to ~= BOB)
            assert.is_true(row(858).to ~= BOB)
        end)

        it("switched off for this character, a Food binding takes nothing either", function()
            ns.Routes.Add(BOB, ns.Routes.FOOD.tank)
            food(1, BISQUE)
            assert.equal(BOB, row(BISQUE).to)
            ns.Config.Set("sendFood", false)
            assert.is_true(row(BISQUE).to ~= BOB)
        end)

        it("Mail routing: the Food row, then what they eat, lit from their class; Back returns", function()
            WowStub.state.guild = { clubId = 3, members = {
                { name = BOB, level = 30, online = true, classID = 1, professions = {} } } }
            ns.RoutesUI.Show()
            _G.MailworthyFriendsAdd:Click()
            _G.MailworthyFriendsPick2:Click() -- 1 is you
            assert.equal("Food (the buffed food they eat: pick which next)", _G.MailworthyFriendsProfession3:GetText(),
                "Bob is a warrior: the class row, Healing potions, Food")
            _G.MailworthyFriendsProfession3:Click()
            assert.equal(0, ns.Routes.Count(), "nothing bound yet")
            assert.equal("Tank food (Stamina and Armor food)", _G.MailworthyFriendsProfession1:GetText())
            assert.equal("Strength food (Strength, attack power and critical strike food)", _G.MailworthyFriendsProfession2:GetText())
            assert.is_true(ns.Widgets.IsToggled(_G.MailworthyFriendsProfession2), "a warrior: Strength food is lit")
            assert.is_false(ns.Widgets.IsToggled(_G.MailworthyFriendsProfession1))
            assert.equal("Herbalism food (food that raises Herbalism skill)", _G.MailworthyFriendsProfession7:GetText())
            assert.is_false(_G.MailworthyFriendsProfession8:IsShown())
            _G.MailworthyFriendsBack:Click()
            assert.equal("Healing potions", _G.MailworthyFriendsProfession2:GetText(), "Back: what Bob can get")
            _G.MailworthyFriendsProfession3:Click()
            _G.MailworthyFriendsProfession1:Click()
            local r = ns.Routes.List()[1]
            assert.same({ "tank", BOB, "WARRIOR" }, { r.food, r.to, r.toClass })
            assert.equal("list", ns.RoutesUI.View())
            assert.truthy(table.concat(WowStub.printed, "\n"):find("Tank food now go to Bob Surname. Remove it any time", 1, true))
            assert.truthy(_G.MailworthyFriendsRemove1:IsShown())
            -- the next Add starts on what a player can get, not on the kinds of eater
            _G.MailworthyFriendsAdd:Click()
            _G.MailworthyFriendsPick2:Click()
            assert.equal("Healing potions", _G.MailworthyFriendsProfession2:GetText())
        end)

        -- Rule changed on purpose (operator, 2026-12-10, media/guild-food-prototype.html): before, "never a
        -- guild rule: the guild's step 2 has no Food row" (pick 6A). spec/guild_consumables_spec.lua has the rest.
        it("a guild rule too: the guild's step 2 has the Food row, after the potions rows, and no class row", function()
            local options = ns.RoutesUI.Options({ name = BOB, class = "WARRIOR", professions = {} }, true)
            assert.equal("healing", options[1].potions)
            assert.is_true(options[2].food, "a warrior: no Mana potions row, then Food")
            for _, o in ipairs(options) do assert.is_nil(o.class) end
        end)
    end)

    describe("the switch (pick 8A)", function()
        it("Settings: \"Send food to who eats it\", on; pressed, food follows its own rule", function()
            alt(FISHER, "MAGE", 30, { fishing = 225 })
            food(1, CATFISH, { price = 9000 })
            ns.SettingsUI.Show()
            assert.equal("Send food to who eats it: on", _G.MailworthySettingsFood:GetText())
            assert.is_true(ns.Widgets.IsToggled(_G.MailworthySettingsFood))
            assert.equal(FISHER, row(CATFISH).to)
            _G.MailworthySettingsFood:Click()
            assert.equal("Send food to who eats it: off", _G.MailworthySettingsFood:GetText())
            assert.equal(BANK_ALT, row(CATFISH).to)
            assert.is_false(MailworthyCharDB.settings.sendFood, "this character's own")
        end)

        it("on the bank alt it starts off, until it is set there", function()
            ns.Config.SetBankAlt("Rettana Quilwrit")
            assert.is_false(ns.Config.Values().sendFood)
            assert.truthy(ns.SettingsUI.FoodTip(false, true):find("starts off on your bank alt", 1, true))
            ns.Config.Set("sendFood", true)
            assert.is_true(ns.Config.Values().sendFood)
        end)

        it("/mw feature food off: nothing is read, nothing is routed", function()
            alt(FISHER, "MAGE", 30, { fishing = 225 })
            food(1, CATFISH, { price = 9000 })
            MailworthyDB.features = MailworthyDB.features or {}
            MailworthyDB.features.food = false
            assert.is_false(ns.Food.On())
            assert.equal(BANK_ALT, row(CATFISH).to)
        end)

        it("a client without item tooltips: off", function()
            local real = _G.C_TooltipInfo
            _G.C_TooltipInfo = nil
            finally(function() _G.C_TooltipInfo = real end)
            assert.is_false(ns.Food.On())
        end)
    end)

    describe("the report", function()
        it("says who counts as what, and where each food in the bags goes", function()
            me("WARRIOR", 20, PROT)
            alt(FISHER, "MAGE", 30, { fishing = 225 })
            food(1, CATFISH)
            food(2, BISQUE)
            food(3, SALMON)
            local text = table.concat(ns.Food.ReportLines(), "\n")
            assert.truthy(text:find("food routing: feature on, setting true, tooltips true, talents call present", 1, true), text)
            assert.truthy(text:find("Rettana Quilwrit (this character): WARRIOR level 20; talents Arms 5 / Fury 0 / Protection 31; "
                .. "eats as strength, tank", 1, true), text)
            assert.truthy(text:find("Fisher Alt: MAGE level 30; talents not given by this client; eats as caster; Fishing 225",
                1, true), text)
            assert.truthy(text:find("Fishing food, level 15: to Fisher Alt (Fisher has your highest Fishing (225))", 1, true), text)
            assert.truthy(text:find("Stamina food, level 15: stays: your Protection warrior eats it", 1, true), text)
            assert.truthy(text:find("Spell damage food, level 45: nobody of yours: a binding, or its own rule", 1, true), text)
            assert.truthy(ns.Report.Build():find("food routing: feature on", 1, true))
        end)
    end)
end)
