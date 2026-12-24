-- Bindings (operator, 2026-10-26): "send my Enchanting materials to Bob". A
-- profession's materials go to a guild member, party member or own character
-- instead of being valued, until the binding is removed; a price cap sends a
-- material the market suddenly wants to the bank alt instead; Skip once drops a
-- binding for one mailbox visit; the friends window picks the player (party,
-- guild, own characters, Mailworthy users) and suggests their professions;
-- Mailworthys say hello to each other (every character's crafting professions)
-- so a binding reaches the friend's character that has the profession.
local loadAddon = require("spec.support.load_addon")

describe("bindings", function()
    local ns, prices
    local ENCHANTING, TAILORING, ALCHEMY = 333, 197, 171
    local BOB = "Bob Surname"

    local function dust(count) return WowStub.item(10940, "Strange Dust", { count = count or 20, sell = 2, class = 7, subclass = 12 }) end
    local function cloth(count) return WowStub.item(2589, "Linen Cloth", { count = count or 20, sell = 10, class = 7, subclass = 5 }) end
    local function withAuctionator()
        prices = {}
        _G.Auctionator = { API = { v1 = {
            GetAuctionPriceByItemLink = function(_, l) return prices[l] end,
            GetAuctionAgeByItemLink = function() return 0 end,
        } } }
    end
    local function log() return table.concat(ns.Log.Lines(), "\n") end

    before_each(function()
        ns = loadAddon()
        ns.Fire("PLAYER_LOGIN")
        ns.Config.SetBankAlt("Roknua Themicrulah")
        WowStub.state.addonMessages = {}
    end)
    after_each(function()
        _G.Auctionator = nil
        for _, line in ipairs(ns.Log.Lines()) do assert.is_nil(line:find("error", 1, true), line) end
        assert.equal(0, WowStub.focusCalls)
    end)

    describe("pure rules", function()
        it("cleans names like mail wants them: spaces collapsed, the realm suffix dropped", function()
            assert.equal("Bob Surname", ns.Routes.Clean("  Bob   Surname-Classic Beta PvP "))
            assert.equal("Bob Surname", ns.Routes.Clean("Bob Surname"))
            assert.is_nil(ns.Routes.Clean("  "))
            assert.is_nil(ns.Routes.Clean(nil))
        end)

        it("one binding filter (Routes.Takers) for Divert and the row's choices", function()
            local dustItem = { itemID = 10940, classID = 7, subclassID = 12, quality = 1, count = 20, stacks = 1, vendor = 2 }
            local friend = { to = BOB, profession = ENCHANTING, key = "f" }
            local mine = { to = ns.PlayerName(), profession = ENCHANTING, key = "m" }
            local tailor = { to = BOB, profession = TAILORING, key = "t" }
            local mage = { to = BOB, class = "MAGE", key = "c" }
            local verdict = { action = "mail", route = "ah" }
            local list = ns.Routes.Takers(dustItem, verdict, nil, nil, { tailor, friend, mine }, false, nil, false)
            assert.same({ "f", "m" }, { list[1].key, list[2].key })
            list = ns.Routes.Takers(dustItem, verdict, nil, nil, { tailor, friend, mine }, false, nil, true)
            assert.same({ "f" }, { list[1].key, list[2] and list[2].key }, "not this character's")
            local wand = { itemID = 5240, classID = 2, subclassID = 19, quality = 2, count = 1, stacks = 1, vendor = 100,
                classes = { MAGE = true }, myClass = "PALADIN" }
            assert.same({}, ns.Routes.Takers(wand, verdict, { ah = 500, age = 0 }, nil, { mage }, false, nil, false),
                "a class binding needs a current auction price")
            assert.equal("c", ns.Routes.Takers(wand, verdict, { ah = 500, age = 0 }, 500, { mage }, false, nil, false)[1].key)
        end)

        it("matches the trade goods the bound profession uses", function()
            local route = { to = BOB, profession = ENCHANTING }
            assert.is_true(ns.Routes.Matches(route, { classID = 7, subclassID = 12 }))
            assert.is_false(ns.Routes.Matches(route, { classID = 7, subclassID = 5 }), "cloth isn't enchanting material")
            assert.is_false(ns.Routes.Matches(route, { classID = 4, subclassID = 12 }), "only trade goods")
            assert.is_false(ns.Routes.Matches({ to = BOB, profession = 186 }, { classID = 7, subclassID = 7 }), "Mining binds nothing")
        end)

        it("a binding naming this character (saved for all characters) keeps its items here", function()
            -- rl-companion, 2026-11-14: Cooking bound to Rok Androl from an alt; at Androl's mailbox it
            -- mailed Androl his own materials, and Mailer.Blocker refused the whole send.
            local D = ns.Valuation.DEFAULTS
            local me = ns.PlayerName()
            local item = { itemID = 10940, classID = 7, subclassID = 12, quality = 1, count = 20, stacks = 1, vendor = 2 }
            local self = { to = me, profession = ENCHANTING, key = "self", scope = "account" }
            local v = ns.Routes.Divert(item, { action = "mail" }, nil, D, { self })
            assert.equal("keep", v.action)
            assert.equal("self", v.forMe)
            assert.is_nil(v.to)
            local loud = { to = me:upper() .. "-SomeRealm", profession = ENCHANTING, key = "loud" }
            assert.equal("keep", ns.Routes.Divert(item, { action = "mail" }, nil, D, { loud }).action,
                "case and a realm suffix don't hide this character")
            assert.equal(BOB, ns.Routes.Divert(item, { action = "mail" }, nil, D,
                { { to = BOB, profession = ENCHANTING, key = "bob" } }).to, "a binding to someone else still mails")
            assert.is_nil(ns.Routes.Divert(item, { action = "keep", kind = "locked", reason = "locked" }, nil, D, { self }),
                "a hard keep stays a hard keep")
        end)

        it("takes primary materials only: Linen Cloth goes to the tailor's rule, never the engineer's", function()
            -- 2026-11-07: Linen Cloth (Engineering uses it on the side) went to the guild's engineer;
            -- the operator: "only focus on the primary materials ... they can ask or acquire some minor pieces"
            local linen = { itemID = 2589, classID = 7, subclassID = 5, quality = 1, count = 22, stacks = 2, vendor = 1 }
            local ENGINEERING = 202
            assert.is_false(ns.Routes.Matches({ to = BOB, profession = ENGINEERING }, linen), "Linen is a side material")
            assert.is_true(ns.Routes.Matches({ to = BOB, profession = ENGINEERING }, { itemID = 2770, classID = 7, subclassID = 7 }),
                "Copper Ore: metal and stone")
            assert.is_true(ns.Routes.Matches({ to = BOB, profession = TAILORING }, linen))
            local D = ns.Valuation.DEFAULTS
            local engineer = { to = "Jold Ark", profession = ENGINEERING, key = "e", cap = 50000 }
            local tailor = { to = "Hiphoptobop", profession = TAILORING, key = "t", cap = 50000 }
            assert.equal("Hiphoptobop", ns.Routes.Divert(linen, { action = "mail" }, nil, D, { engineer, tailor }).to,
                "the engineer's rule comes first in the list and still doesn't take it")
            assert.is_nil(ns.Routes.Divert(linen, { action = "mail" }, nil, D, { engineer }), "the normal rule decides")
            local past = { to = "Hiphoptobop", profession = TAILORING, key = "t", cap = 50000, skill = 125 }
            local v, _, outgrown = ns.Routes.Divert(linen, { action = "mail" }, nil, D, { engineer, past })
            assert.is_nil(v, "a tailor past Linen (115) doesn't get it either: the bank alt does")
            assert.equal(past, outgrown)
        end)

        it("metal and stone with a blacksmith's and an engineer's rule: lowest skill first", function()
            -- operator, 2026-11-07: "Lowest skill first", so both crafters keep levelling
            local bar = { itemID = 2840, classID = 7, subclassID = 7, quality = 1, count = 20, stacks = 1, vendor = 1 }
            local D = ns.Valuation.DEFAULTS
            local function to(routes) local v = ns.Routes.Divert(bar, { action = "mail" }, nil, D, routes); return v and v.to end
            local function smith(skill, scope)
                return { to = "Smith", profession = 164, key = "b", skill = skill, scope = scope or "guild" }
            end
            local function engineer(skill, scope)
                return { to = "Jold Ark", profession = 202, key = "e", skill = skill, scope = scope or "guild" }
            end
            assert.equal("Jold Ark", to({ smith(150), engineer(60) }), "the engineer is lower")
            assert.equal("Smith", to({ smith(60), engineer(150) }), "the blacksmith is lower")
            assert.equal("Smith", to({ smith(90), engineer(90) }), "a tie keeps the list's order")
            assert.equal("Jold Ark", to({ smith(nil), engineer(250) }), "a known skill before an unknown one")
            assert.equal("Smith", to({ smith(nil), engineer(nil) }), "nothing known: the list's order")
            assert.equal("Jold Ark", to({ smith(200), engineer(250) }), "past Copper Bar (185) the blacksmith's rule lets go")
            assert.equal("Smith", to({ smith(150, "account"), engineer(10) }), "own bindings before the guild's")
            assert.equal("Jold Ark", to({ smith(20, "account"), engineer(150, "character") }), "this character's first")
            local capped = smith(150)
            capped.cap = 100
            local engineerCapFree = engineer(10)
            local v = ns.Routes.Divert(bar, { action = "mail" }, { ah = 500, age = 0 }, D, { capped, engineerCapFree })
            assert.equal("Jold Ark", v.to, "the lower skill's own cap decides")
            local capRoute
            engineerCapFree.cap = 100
            v, capRoute = ns.Routes.Divert(bar, { action = "mail" }, { ah = 500, age = 0 }, D, { capped, engineerCapFree })
            assert.is_nil(v, "over the chosen rule's cap: the bank alt")
            assert.equal(engineerCapFree, capRoute)
        end)

        -- operator, 2026-12-23, pick "Highest skill first": "Linen goes to the Tailoring 110 alt until it reaches
        -- 115, then to the 34 alt. Finishes one crafter first." Between this account's own characters only.
        it("your own alts with one profession: the highest skill that still needs it; friends and overlaps as before", function()
            local linen = { itemID = 2589, classID = 7, subclassID = 5, quality = 1, count = 20, stacks = 1, vendor = 1 }
            local D = ns.Valuation.DEFAULTS
            local function r(name, skill, opts)
                local route = { to = name, profession = 197, key = name, skill = skill, scope = "account", own = true }
                for k, v in pairs(opts or {}) do route[k] = v end
                return route
            end
            local friend = { own = false }
            local function order(routes, item, tiers)
                local names = {}
                for i, x in ipairs(ns.Routes.Order(routes, item or linen, tiers)) do names[i] = x.to end
                return table.concat(names, " ")
            end
            local function to(routes, item)
                local v = ns.Routes.Divert(item or linen, { action = "mail" }, nil, D, routes)
                return v and v.to
            end
            assert.equal("High", to({ r("Low", 34), r("High", 110) }))
            assert.equal("High", to({ r("High", 110), r("Low", 34) }), "whatever the list's order")
            assert.equal("Low", to({ r("Low", 34), r("High", 115) }), "done with linen at 115: the next one")
            assert.is_nil(to({ r("Low", 120), r("High", 200) }), "both done with it: the normal rule")
            assert.equal("Low", to({ r("New"), r("Low", 34) }), "an unknown skill last")
            assert.equal("Mid", to({ r("Low", 34), r("High", 116), r("Mid", 90) }))
            -- a friend between them: your own stand together at their lowest skill, so no order loops
            for _, list in ipairs({ { 1, 2, 3 }, { 1, 3, 2 }, { 2, 1, 3 }, { 2, 3, 1 }, { 3, 1, 2 }, { 3, 2, 1 } }) do
                local all, routes = { r("Low", 34), r("High", 110), r("Friend", 60, friend) }, {}
                for i, n in ipairs(list) do routes[i] = all[n] end
                assert.equal("High Low Friend", order(routes))
            end
            assert.equal("Friend High Low", order({ r("Low", 70), r("High", 110), r("Friend", 60, friend) }),
                "the friend is lower than either: lowest skill first, as before")
            -- a tie with the lowest of your own falls by the list, as before (Codex review)
            assert.equal("Friend High Low", order({ r("High", 110), r("Friend", 34, friend), r("Low", 34) }))
            assert.equal("High Low Friend", order({ r("Low", 34), r("Friend", 34, friend), r("High", 110) }))
            assert.equal("Friend Other", order({ r("Other", 110, friend), r("Friend", 60, friend) }), "two friends: the lower")
            -- another scope, another profession, a guild rule: nothing stands together
            assert.equal("Here High", order({ r("High", 110), r("Here", 34, { scope = "character" }) }))
            assert.equal("Low High", order({ r("High", 110, { scope = "guild" }), r("Low", 34, { scope = "guild" }) }))
            local bar = { itemID = 2840, classID = 7, subclassID = 7, quality = 1, count = 20, stacks = 1, vendor = 1 }
            assert.equal("Engineer Smith", order({ r("Smith", 150, { profession = 164 }), r("Engineer", 60, { profession = 202 }) }, bar),
                "Blacksmithing and Engineering: lowest first, your own too")
            -- a leather past its own recipes still goes to be converted, but first to who still levels on it
            local leather = { itemID = 2318, classID = 7, subclassID = 6, quality = 1, count = 20, stacks = 1, vendor = 1 }
            local done = ns.Tiers.Threshold(165, 2318)
            local lw = { profession = 165 }
            assert.equal("Low", to({ r("High", done + 50, lw), r("Low", 34, lw) }, leather))
            assert.equal("High", to({ r("High", done + 50, lw) }, leather), "alone, it converts it")
            assert.equal("High Low", order({ r("Low", 34), r("High", 200) }, linen, false), "tiers off: nobody is past anything")
        end)

        it("Active marks the bindings whose mail goes to one of this account's characters", function()
            MailworthyDB.characters[ns.Characters.Key("Sadie Ember", "Classic Beta PvP", "Alliance")] = {
                name = "Sadie Ember", realm = "Classic Beta PvP", faction = "Alliance",
                professions = { { skillLine = 197, rank = 110 } } }
            ns.Routes.Add("Sadie Ember", 197)
            ns.Routes.Add("Ann Other", 197)
            ns.Routes.Add(ns.PlayerName(), 165)
            local own = {}
            for _, x in ipairs(ns.Routes.Active()) do own[x.to] = x.own == true end
            assert.same({ ["Sadie Ember"] = true, ["Ann Other"] = false, [ns.PlayerName()] = true }, own)
        end)

        it("an Enchanting binding also takes green and blue weapons and armor to disenchant", function()
            local route = { to = BOB, profession = ENCHANTING }
            assert.is_true(ns.Routes.Matches(route, { classID = 4, subclassID = 2, quality = 2 }), "green armor")
            assert.is_true(ns.Routes.Matches(route, { classID = 2, subclassID = 7, quality = 3 }), "blue weapon")
            assert.is_false(ns.Routes.Matches(route, { classID = 4, subclassID = 2, quality = 1 }), "white armor doesn't disenchant")
            assert.is_false(ns.Routes.Matches(route, { classID = 4, subclassID = 2, quality = 4 }), "epics stay on the normal rule")
            assert.is_false(ns.Routes.Matches(route, { classID = 15, quality = 2 }), "a green that isn't gear")
            assert.is_false(ns.Routes.Matches({ to = BOB, profession = TAILORING }, { classID = 4, subclassID = 1, quality = 2 }),
                "only Enchanting takes gear")
            local D = ns.Valuation.DEFAULTS
            local cloak = { classID = 4, subclassID = 1, quality = 2, count = 1, stacks = 1, vendor = 120 }
            local v = ns.Routes.Divert(cloak, { action = "mail", route = "de" }, { ah = 4900, age = 0 }, D,
                { { to = BOB, profession = ENCHANTING, key = "k", cap = 50000 } })
            assert.equal(BOB, v.to)
            assert.is_nil(ns.Routes.Divert(cloak, { action = "keep", kind = "soulbound", reason = "soulbound" }, nil, D,
                { { to = BOB, profession = ENCHANTING, key = "k" } }), "soulbound gear never leaves")
            local capped
            v, capped = ns.Routes.Divert(cloak, { action = "mail", route = "ah" }, { ah = 60000, age = 0 }, D,
                { { to = BOB, profession = ENCHANTING, key = "k", cap = 50000 } })
            assert.is_nil(v, "6g on the auction house, over Bob's 5g cap: the bank alt lists it")
            assert.truthy(capped)
        end)

        it("diverts a matching item to the bound player, never a hard keep", function()
            local routes = { { to = BOB, profession = ENCHANTING, key = "333|bob surname", cap = 50000 } }
            local item = { classID = 7, subclassID = 12, count = 20, stacks = 1, vendor = 2 }
            local D = ns.Valuation.DEFAULTS
            local v = ns.Routes.Divert(item, { action = "keep", kind = "notWorth", reason = "not worth it" }, nil, D, routes)
            assert.equal("mail", v.action)
            assert.equal("friend", v.route)
            assert.equal(BOB, v.to)
            assert.equal("Enchanting materials go to Bob Surname", v.reason)
            assert.equal(40, v.vendor)
            assert.equal(30, v.postage)
            local hard = { "locked", "soulbound", "questItem", "conjured", "questNeeds", "inUse", "tool", "ammo",
                "notLoaded" }
            for _, kind in ipairs(hard) do
                assert.is_nil(ns.Routes.Divert(item, ns.Valuation.Keep(kind, {}, "x"), nil, D, routes), kind)
            end
            -- Every kind flagged hard is in that list: a new hard keep gets this check too.
            local listed = {}
            for _, kind in ipairs(hard) do listed[kind] = true end
            for kind, def in pairs(ns.Valuation.KINDS) do
                if def.hard then assert.is_true(listed[kind] == true, kind .. " is hard but not checked here") end
            end
            assert.is_nil(ns.Routes.Divert({ classID = 7, subclassID = 5 }, { action = "mail" }, nil, D, routes))
            assert.is_nil(ns.Routes.Divert(item, { action = "mail" }, nil, D, {}))
        end)

        it("a binding beats 'your profession needs it': an explicit choice over the default keep", function()
            local routes = { { to = BOB, profession = ENCHANTING, key = "k" } }
            local v = ns.Routes.Divert({ classID = 7, subclassID = 12, count = 5 },
                { action = "keep", reason = "your Enchanting needs it" }, nil, ns.Valuation.DEFAULTS, routes)
            assert.equal("mail", v.action)
        end)

        it("recipes: their profession's binding, under the cap; a failed or stale price never sneaks past it", function()
            -- operator, 2026-11-08: "recipes should go to their respective profession mappings"; Codex review, same day
            local smith = { to = BOB, profession = 164, key = "s", cap = 50000 }
            local recipe = { itemID = 7975, classID = 9, subclassID = 4, count = 1, stacks = 1, quality = 2, vendor = 450 }
            local D = ns.Valuation.DEFAULTS
            local unpriced = { action = "mail", route = "noprice" }
            local v = ns.Routes.Divert(recipe, unpriced, { ah = nil }, D, { smith })
            assert.equal(BOB, v.to)
            assert.equal("Blacksmithing recipe goes to Bob Surname", v.reason)
            assert.equal("Blacksmithing materials", v.what, "one mail with the materials")
            assert.equal(BOB, ns.Routes.Divert(recipe, { action = "mail", route = "ah" }, { ah = 49999, age = 0 }, D, { smith }).to)
            local capped
            v, capped = ns.Routes.Divert(recipe, { action = "mail", route = "ah" }, { ah = 50000, age = 0 }, D, { smith })
            assert.is_nil(v)
            assert.equal(smith, capped)
            v, capped = ns.Routes.Divert(recipe, unpriced, { ah = 90000, age = 8 }, D, { smith })
            assert.is_nil(v, "a stale 9g price still caps a recipe")
            assert.equal(smith, capped)
            assert.equal(BOB, ns.Routes.Divert(recipe, unpriced, { ah = 2000, age = 8 }, D, { smith }).to, "stale, under the cap")
            assert.is_nil(ns.Routes.Divert(recipe, { action = "keep", kind = "noPrice", reason = "no price", failed = true },
                { ah = nil, failed = true }, D, { smith }), "a failed price call mails nothing")
            assert.is_nil(ns.Routes.Divert(recipe, unpriced, { ah = nil }, D,
                { { to = BOB, profession = 197, key = "t" } }), "a Tailoring binding doesn't take Blacksmithing plans")
            assert.is_nil(ns.Routes.Divert({ classID = 9, subclassID = 0 }, unpriced, { ah = nil }, D,
                { smith }), "a book: no profession")
        end)

        it("a class binding needs a current auction price when there's a price source (Codex review)", function()
            local mage = { to = BOB, class = "MAGE", key = "m", cap = 50000 }
            local robe = { itemID = 1, classID = 4, quality = 2, count = 1, stacks = 1, vendor = 50, classes = { MAGE = true },
                myClass = "PALADIN" }
            local D = ns.Valuation.DEFAULTS
            assert.is_nil(ns.Routes.Divert(robe, { action = "mail", route = "de" }, { ah = nil, de = 5000 }, D, { mage }),
                "a disenchant value alone isn't an auction price")
            assert.is_nil(ns.Routes.Divert(robe, { action = "mail", route = "noprice" }, { ah = 900, age = 8 }, D, { mage }),
                "stale")
            assert.equal(BOB, ns.Routes.Divert(robe, { action = "mail", route = "ah" }, { ah = 900, age = 0 }, D, { mage }).to)
        end)

        it("a class binding never takes vendor trash, whatever its auction price (operator, 2026-11-20)", function()
            local warrior = { to = BOB, class = "WARRIOR", key = "w", cap = 50000 }
            local sword = { itemID = 2, classID = 2, quality = 0, count = 1, stacks = 1, vendor = 50,
                classes = { WARRIOR = true }, myClass = "MAGE" }
            local D = ns.Valuation.DEFAULTS
            local price = { ah = 900, age = 0 }
            local trash = ns.Valuation.Evaluate(sword, price, D)
            assert.is_true(ns.Valuation.Is(trash, ns.Valuation.K.trash))
            assert.is_nil(ns.Routes.Divert(sword, trash, price, D, { warrior }), "a grey sword stays for the vendor")
            sword.quality = 1
            assert.equal(BOB, ns.Routes.Divert(sword, ns.Valuation.Evaluate(sword, price, D), price, D, { warrior }).to,
                "the same sword in white goes to the warrior")
        end)

        it("the price cap: at or above it the normal rule applies; unknown or stale prices don't count", function()
            local route = { to = BOB, profession = ENCHANTING, key = "k", cap = 50000 }
            local item = { classID = 7, subclassID = 12, count = 20, stacks = 1, vendor = 2 }
            local D = ns.Valuation.DEFAULTS
            local v, capped = ns.Routes.Divert(item, { action = "mail", route = "ah" }, { ah = 50000, age = 0 }, D, { route })
            assert.is_nil(v)
            assert.equal(route, capped)
            v = ns.Routes.Divert(item, { action = "mail", route = "ah" }, { ah = 49999, age = 0 }, D, { route })
            assert.equal(BOB, v.to)
            assert.equal(49999, v.ahUnit)
            v = ns.Routes.Divert(item, { action = "keep", reason = "price too old (9 days)" }, { ah = 90000, age = 9 }, D, { route })
            assert.equal(BOB, v.to, "a stale price can't cap")
            v = ns.Routes.Divert(item, { action = "keep", kind = "noPrice", reason = "no price" }, { ah = nil }, D, { route })
            assert.equal(BOB, v.to)
            route.cap = nil
            v = ns.Routes.Divert(item, { action = "mail", route = "ah" }, { ah = 10000000, age = 0 }, D, { route })
            assert.equal(BOB, v.to, "no cap: everything goes")
        end)

        it("the cap stepper walks the steps and ends in 'no cap'", function()
            assert.equal(100000, ns.Routes.NextCap(50000, 1))
            assert.equal(20000, ns.Routes.NextCap(50000, -1))
            assert.is_nil(ns.Routes.NextCap(1000000, 1), "past the top: no cap")
            assert.equal(1000000, ns.Routes.NextCap(nil, -1))
            assert.is_nil(ns.Routes.NextCap(nil, 1))
            -- operator, 2026-11-11: the ladder starts at 50c, not 50s ("even 50s will not be used
            -- until level 30+"; "add 1s and 50c as lowest options as well")
            assert.same({ 50, 100, 500, 1000, 2500, 5000, 10000, 20000, 50000, 100000, 250000, 500000, 1000000 },
                ns.Routes.CAP_STEPS)
            assert.equal(2500, ns.Routes.NextCap(5000, -1))
            assert.equal(500, ns.Routes.NextCap(1000, -1))
            assert.equal(2500, ns.Routes.NextCap(1000, 1))
            assert.equal(50, ns.Routes.NextCap(100, -1))
            assert.equal(50, ns.Routes.NextCap(50, -1), "50c is the lowest step")
            assert.equal(100000, ns.Routes.NextCap(42000, 1), "from the nearest step (5g)")
            for _, step in ipairs(ns.Routes.CAP_STEPS) do
                assert.equal(0, step % 2, "every step is even: a guild rule's Gear switch travels as an odd cap")
            end
            assert.equal("to my alt at 5g each or more", ns.Routes.CapText({ cap = 50000 }))
            assert.equal("to my alt at 50c each or more", ns.Routes.CapText({ cap = 50 }))
            assert.equal("no price cap", ns.Routes.CapText({}))
        end)

        it("the Gear switch: a piece goes only when disenchanting pays more than the auction house and a vendor", function()
            -- a CurseForge comment, 2026-11-11: "the option to only send green/blue items if the disenchant
            -- value is greater than vendor/ah"; operator: on each Enchanting binding, and a piece without
            -- a disenchant value is "sent anyway as today"
            local D = ns.Valuation.DEFAULTS
            local all = { to = BOB, profession = ENCHANTING, key = "k" }
            local picky = { to = BOB, profession = ENCHANTING, key = "k", gear = ns.Routes.GEAR_DE }
            local gloves = { classID = 4, subclassID = 2, quality = 2, count = 1, stacks = 1, vendor = 310 }
            assert.equal("Gear: all green and blue", ns.Routes.GearText(all))
            assert.equal("Gear: only when disenchanting pays more", ns.Routes.GearText(picky))
            assert.is_nil(ns.Routes.GearText({ to = BOB, profession = TAILORING }), "only Enchanting takes gear")
            assert.is_nil(ns.Routes.GearText({ to = BOB, class = "MAGE" }))
            -- it sells for more than it disenchants for: the normal rule
            local verdict = { action = "mail", route = "ah", ahNet = 3900, vendor = 310 }
            assert.equal(BOB, ns.Routes.Divert(gloves, verdict, { ah = 4200, age = 0, de = 900 }, D, { all }).to,
                "the switch off: every piece, as before")
            local v, capped, past, beaten = ns.Routes.Divert(gloves, verdict, { ah = 4200, age = 0, de = 900 }, D, { picky })
            assert.is_nil(v)
            assert.is_nil(capped)
            assert.is_nil(past)
            assert.same({ to = BOB, de = 870, best = 3900, by = "auction" }, beaten, "9s less 30c postage, against the AH net")
            -- it disenchants for more
            assert.equal(BOB, ns.Routes.Divert(gloves, verdict, { ah = 4200, age = 0, de = 5000 }, D, { picky }).to)
            -- exactly as much is not more
            assert.is_nil((ns.Routes.Divert(gloves, verdict, { ah = 4200, age = 0, de = 3930 }, D, { picky })))
            -- a vendor pays more than either
            local belt = { ns.Routes.Divert(gloves, { action = "keep", kind = "notWorth", reason = "not worth it", ahNet = 82 },
                { ah = 150, age = 0, de = 120 }, D, { picky }) }
            assert.is_nil(belt[1])
            assert.same({ to = BOB, de = 90, best = 310, by = "vendor" }, belt[4])
            -- no current auction price: against the vendor only
            assert.equal(BOB, ns.Routes.Divert(gloves, { action = "mail", route = "noprice" }, { de = 1200 }, D, { picky }).to)
            assert.is_nil((ns.Routes.Divert(gloves, { action = "mail", route = "noprice" }, { de = 300 }, D, { picky })))
            -- no disenchant value (a material without a price; no price source at all): sent anyway
            assert.equal(BOB, ns.Routes.Divert(gloves, verdict, { ah = 4200, age = 0 }, D, { picky }).to)
            assert.equal(BOB, ns.Routes.Divert(gloves,
                { action = "keep", kind = "uncommon", reason = "uncommon or better (no price data)" },
                nil, D, { picky }).to)
            -- no price source, but a disenchant addon has a value (item.de, Bags.Evaluate): it decides
            local nosource = { action = "keep", kind = "uncommon", reason = "uncommon or better (no price data)" }
            local worth = { classID = 4, subclassID = 2, quality = 2, count = 1, stacks = 1, vendor = 310, de = 100 }
            assert.same({ to = BOB, de = 70, best = 310, by = "vendor" }, select(4, ns.Routes.Divert(worth, nosource, nil, D, { picky })))
            worth.de = 5000
            assert.equal(BOB, ns.Routes.Divert(worth, nosource, nil, D, { picky }).to)
            -- only gear: dust and recipes go whatever the switch says
            local dustItem = { classID = 7, subclassID = 12, count = 20, stacks = 1, vendor = 2 }
            assert.equal(BOB, ns.Routes.Divert(dustItem, { action = "keep", kind = "notWorth", reason = "not worth it", ahNet = 900 },
                { ah = 50, age = 0, de = 1 }, D, { picky }).to)
            local formula = { classID = 9, subclassID = 8, quality = 2, count = 1, stacks = 1, vendor = 100 }
            assert.equal(BOB, ns.Routes.Divert(formula, verdict, { ah = 500, age = 0, de = 1 }, D, { picky }).to)
            -- the cap comes first, and a hard keep before everything
            picky.cap = 1000
            local over = { ns.Routes.Divert(gloves, verdict, { ah = 4200, age = 0, de = 5000 }, D, { picky }) }
            assert.is_nil(over[1])
            assert.equal(picky, over[2], "42s each, at or above the 10s cap")
            assert.is_nil(over[4])
            assert.is_nil((ns.Routes.Divert(gloves,
                { action = "keep", kind = "locked", reason = "locked" }, { ah = 100, age = 0, de = 5000 }, D,
                { picky })))
            -- a failed price call mails nothing
            assert.is_nil((ns.Routes.Divert(gloves,
                { action = "keep", kind = "noPrice", reason = "no price" }, { failed = true, de = 5000 }, D,
                { picky })))
        end)
    end)

    describe("saved bindings", function()
        it("adds for all my characters by default, this character too; refuses unknown professions and duplicates", function()
            local r, err = ns.Routes.Add("Bob Surname-Classic Beta PvP", ENCHANTING)
            assert.truthy(r, err)
            assert.equal(BOB, r.to)
            assert.equal("account", r.scope)
            assert.equal(1000, r.cap, "10s each by default (operator, 2026-11-11; it was 5g)")
            assert.equal(1, #MailworthyDB.routes["Classic Beta PvP|Alliance"])
            -- This character (2026-11-14: a profession it plans to pick up); never its class.
            local mine = ns.Routes.Add("Rettana Quilwrit", TAILORING)
            assert.truthy(mine)
            assert.same({ nil, "a class binding to this character means nothing" }, { ns.Routes.Add("Rettana Quilwrit", "MAGE") })
            assert.is_true(ns.Routes.Remove(mine.key))
            assert.is_nil(ns.Routes.Add(BOB, 186), "Mining has no materials")
            assert.is_nil(ns.Routes.Add("BOB SURNAME", ENCHANTING), "already bound")
            assert.truthy(ns.Routes.Add(BOB, TAILORING), "the same player can get another profession's materials")
            assert.equal(2, ns.Routes.Count())
        end)

        it("the Gear switch is saved with an Enchanting binding; another binding has none", function()
            local bob = ns.Routes.Add(BOB, ENCHANTING)
            local cara = ns.Routes.Add("Cara Friend", TAILORING)
            -- operator, 2026-11-29: "Change the default" (a 25s green that disenchants for 3s went to the enchanter)
            assert.equal("de", ns.Routes.Get(bob.key).gear, "on for a new binding: gear only when disenchanting pays more")
            assert.is_nil(ns.Routes.Get(cara.key).gear, "Tailoring takes no gear: no switch")
            assert.equal("de", MailworthyDB.routes["Classic Beta PvP|Alliance"][1].gear)
            assert.equal("de", ns.Routes.Active()[1].gear, "the scan's bindings carry it")
            assert.truthy(table.concat(ns.Routes.ReportLines(), "\n"):find(
                "to my alt at 10s each or more, gear: only when disenchanting pays more, skill unknown", 1, true))
            assert.is_true(ns.Routes.ToggleGear(bob.key))
            assert.is_nil(MailworthyDB.routes["Classic Beta PvP|Alliance"][1].gear)
            assert.truthy(log():find("Enchanting materials to Bob Surname: Gear: all green and blue", 1, true))
            assert.is_nil(table.concat(ns.Routes.ReportLines(), "\n"):find("gear:", 1, true))
            assert.is_true(ns.Routes.ToggleGear(bob.key))
            assert.equal("de", MailworthyDB.routes["Classic Beta PvP|Alliance"][1].gear)
            assert.truthy(log():find("Enchanting materials to Bob Surname: Gear: only when disenchanting pays more", 1, true))
            ns.Routes.Remove(bob.key)
            assert.is_nil(ns.Routes.Get(ns.Routes.Add(BOB, ENCHANTING, { gear = false }).key).gear,
                "gear = false: every green and blue piece")
            assert.is_false(ns.Routes.ToggleGear(cara.key), "Tailoring takes no gear")
            assert.is_nil(MailworthyDB.routes["Classic Beta PvP|Alliance"][2].gear)
            assert.is_false(ns.Routes.ToggleGear("333|nobody"))
        end)

        it("this character's bindings come first, move between scopes, step their cap, and go", function()
            ns.Routes.Add(BOB, ENCHANTING)
            local mine = ns.Routes.Add("Alice Other", ENCHANTING, { scope = "character" })
            assert.equal(1, #MailworthyCharDB.routes)
            local list = ns.Routes.List()
            assert.equal("Alice Other", list[1].to)
            assert.equal("character", list[1].scope)
            assert.equal(BOB, list[2].to)
            assert.is_true(ns.Routes.ToggleScope(mine.key))
            assert.equal(0, #MailworthyCharDB.routes)
            assert.equal(2, #MailworthyDB.routes["Classic Beta PvP|Alliance"])
            assert.equal("account", ns.Routes.Get(mine.key).scope)
            ns.Routes.StepCap(mine.key, 1)
            assert.equal(2500, ns.Routes.Get(mine.key).cap, "10s, one step up: 25s")
            assert.is_true(ns.Routes.Remove(mine.key))
            assert.is_false(ns.Routes.Remove(mine.key))
            assert.equal(1, ns.Routes.Count())
            assert.truthy(log():find("unbound Enchanting materials to Alice Other", 1, true))
        end)

        it("survives a relog, per realm + faction", function()
            ns.Routes.Add(BOB, ENCHANTING)
            local saved, savedChar = MailworthyDB, MailworthyCharDB
            local ns2 = loadAddon()
            _G.MailworthyDB, _G.MailworthyCharDB = saved, savedChar
            ns2.Init()
            ns2.Fire("PLAYER_LOGIN")
            assert.equal(1, ns2.Routes.Count())
            WowStub.state.faction = "Horde"
            assert.equal(0, ns2.Routes.Count(), "another faction can't mail Bob")
        end)

        it("Skip once drops a binding until the mailbox closes", function()
            local r = ns.Routes.Add(BOB, ENCHANTING)
            ns.Routes.SkipOnce(r.key)
            assert.is_true(ns.Routes.Skipped(r.key))
            assert.equal(0, #ns.Routes.Active())
            assert.equal(1, ns.Routes.Count(), "still saved")
            ns.Routes.Unskip(r.key)
            assert.equal(1, #ns.Routes.Active())
            ns.Routes.SkipOnce(r.key)
            ns.Fire("MAIL_CLOSED")
            assert.is_false(ns.Routes.Skipped(r.key))
        end)
    end)

    describe("in the scan and the mail", function()
        before_each(function()
            withAuctionator()
            WowStub.setBag(0, 1, dust(20))
            prices[WowStub.link(10940, "Strange Dust")] = 500
            WowStub.setBag(0, 2, cloth(20))
            prices[WowStub.link(2589, "Linen Cloth")] = 174
            MailFrame:Show()
            SendMailFrame:Show()
        end)

        it("a bound profession's materials are mailed to the friend whatever they're worth", function()
            prices[WowStub.link(10940, "Strange Dust")] = 3 -- the rule would keep it
            local before = ns.Bags.Evaluate()
            assert.equal(1, #before.mail, "only the cloth")
            ns.Routes.Add(BOB, ENCHANTING)
            local result = ns.Bags.Evaluate()
            assert.equal(2, #result.mail)
            local d
            for _, item in ipairs(result.mail) do if item.itemID == 10940 then d = item end end
            assert.equal("friend", d.result.route)
            assert.equal(BOB, d.result.to)
            assert.equal(1, result.totals.routed)
            assert.equal(2, result.totals.mails, "one to the bank alt, one to Bob")
            assert.same({ "", BOB }, result.totals.recipients)
            assert.equal(before.totals.gain, result.totals.gain, "a gift isn't a gain")
            local report = ns.Bags.Report(result)
            assert.truthy(report:find("binding: Enchanting materials to Bob Surname (to my alt at 10s each or more, "
                .. "gear: only when disenchanting pays more)", 1, true), report)
            assert.truthy(report:find("MAIL FRIEND [Strange Dust] x20: Enchanting materials go to Bob Surname", 1, true), report)
            assert.truthy(report:find("1 stacks to friends", 1, true), report)
        end)

        it("several recipients: one To line each with what and how many mails; the Mailing list grouped", function()
            ns.Routes.Add(BOB, ENCHANTING)
            WowStub.setBag(0, 3, WowStub.item(2592, "Wool Cloth", { count = 10, sell = 33, class = 7, subclass = 5 }))
            prices[WowStub.link(2592, "Wool Cloth")] = 9000
            ns.MailWindow.Show("send")
            local result = ns.MailWindow.Result()
            assert.same({ "", BOB }, result.totals.recipients)
            assert.equal(1, result.totals.byRecipient[BOB].mails)
            assert.same({ "Enchanting materials" }, { result.totals.byRecipient[BOB].what[1] })
            assert.is_nil(result.mail[1].result.to, "the bank alt's items first ...")
            assert.equal(BOB, result.mail[#result.mail].result.to, "... then Bob's")
            local texts = ns.MailWindow.Texts()
            assert.equal("|cffffd100To:|r Roknua Themicrulah", texts.to[1])
            assert.equal("Bob Surname | Enchanting materials · 1 mail", texts.to[2])
            assert.equal("Send to Roknua, Bob", _G.MailworthyMailSend.text)
            local lines = ns.MailWindow.Recipients(result.totals, "Roknua Themicrulah", false)
            assert.equal("your bank alt · 1 mail", lines[1].note)
        end)

        it("one recipient: the To line as before; a friend alone is named first", function()
            local lines = ns.MailWindow.Recipients({ recipients = {} }, "Roknua Themicrulah", false)
            assert.same({ { name = "Roknua Themicrulah", note = "your bank alt", bank = true } }, lines)
            lines = ns.MailWindow.Recipients({ recipients = { BOB }, byRecipient = { [BOB] = { mails = 2,
                what = { "Tailoring materials" }, crafter = true } } }, "Roknua Themicrulah", false)
            assert.same({ { name = BOB, note = "Tailoring materials (their crafter)" } }, lines)
            local many = { recipients = { "", "A", "B", "C" }, byRecipient = {} }
            for _, k in ipairs(many.recipients) do many.byRecipient[k] = { mails = 1, what = {} } end
            assert.equal(4, #ns.MailWindow.Recipients(many, "Roknua Themicrulah", false))
            assert.truthy(ns.MailWindow.Layout({ to = 2, routes = 1, mail = 3, stay = 0 })
                > ns.MailWindow.Layout({ routes = 1, mail = 3, stay = 0 }))
        end)

        it("a locked material stays, and above the cap it goes to the bank alt", function()
            ns.Routes.Add(BOB, ENCHANTING)
            ns.Locks.ToggleItem(10940, "link", "spec")
            local result = ns.Bags.Evaluate()
            assert.equal(1, #result.mail)
            assert.equal("locked", result.keep[#result.keep].result.reason)
            ns.Locks.ToggleItem(10940, "link", "spec")
            prices[WowStub.link(10940, "Strange Dust")] = 60000
            result = ns.Bags.Evaluate()
            local d
            for _, item in ipairs(result.mail) do if item.itemID == 10940 then d = item end end
            assert.equal("bank", d.result.route, "the normal rule: enchanting materials are banked before the raids")
            assert.is_nil(d.result.to)
            assert.equal(BOB, d.result.capped.to)
            assert.truthy(ns.Bags.Report(result):find("not to Bob Surname: at or above the 10s cap", 1, true))
        end)

        it("the Gear switch in the scan: a piece that sells for more follows the normal rule, and the report says why", function()
            local gloves = WowStub.item(5001, "Sentry's Gloves", { quality = 2, level = 18, class = 4, sell = 310 })
            local cloak = WowStub.item(5002, "Bandit Cloak", { quality = 2, level = 18, class = 4, sell = 206 })
            local belt = WowStub.item(5003, "Cadet Belt", { quality = 2, level = 12, class = 4, sell = 240 })
            WowStub.setBag(0, 3, gloves)
            WowStub.setBag(0, 4, cloak)
            WowStub.setBag(0, 5, belt)
            prices[gloves.hyperlink], prices[cloak.hyperlink], prices[belt.hyperlink] = 4200, 500, 150
            local de = { [5001] = 900, [5002] = 1400, [5003] = 120 }
            _G.DisenchantValueAPI = { GetValue = function(l) return de[tonumber(tostring(l):match("item:(%d+)"))] end }
            finally(function() _G.DisenchantValueAPI = nil end)
            local bob = ns.Routes.Add(BOB, ENCHANTING, { cap = 10000, gear = false })
            local function byID(result)
                local out = {}
                for _, list in ipairs({ result.mail, result.keep }) do
                    for _, item in ipairs(list) do out[item.itemID] = item.result end
                end
                return out
            end
            local r = byID(ns.Bags.Evaluate())
            for _, id in ipairs({ 5001, 5002, 5003, 10940 }) do assert.equal(BOB, r[id].to, "the switch off: " .. id) end
            ns.Routes.ToggleGear(bob.key)
            local result = ns.Bags.Evaluate()
            r = byID(result)
            assert.equal(BOB, r[5002].to, "the cloak disenchants for more than it sells for")
            assert.equal(BOB, r[10940].to, "dust goes whatever the switch says")
            assert.equal("mail", r[5001].action)
            assert.equal("ah", r[5001].route, "the gloves sell for more: the auction house, by the normal rule")
            assert.is_nil(r[5001].to)
            assert.equal("auction", r[5001].gearBeaten.by)
            assert.equal("keep", r[5003].action, "the belt is worth more at a vendor: it stays")
            assert.equal("sells better at a vendor", ns.MailWindow.StayReason(r[5003]))
            assert.equal("vendor", r[5003].gearBeaten.by)
            local report = ns.Bags.Report(result)
            assert.truthy(report:find("not to Bob Surname: DE net 8s 70c is no more than the AH net ", 1, true), report)
            assert.truthy(report:find("not to Bob Surname: DE net 90c is no more than the vendor price 2s 40c", 1, true), report)
            assert.truthy(report:find("gear: only when disenchanting pays more", 1, true), report)
        end)

        it("the Gear switch without a price source: a disenchant addon's own value still decides (Codex review)", function()
            _G.Auctionator = nil
            local gloves = WowStub.item(5001, "Sentry's Gloves", { quality = 2, level = 18, class = 4, sell = 310 })
            local cloak = WowStub.item(5002, "Bandit Cloak", { quality = 2, level = 18, class = 4, sell = 206 })
            local belt = WowStub.item(5003, "Cadet Belt", { quality = 2, level = 12, class = 4, sell = 240 })
            WowStub.setBag(0, 3, gloves)
            WowStub.setBag(0, 4, cloak)
            WowStub.setBag(0, 5, belt)
            local de = { [5001] = 100, [5002] = 1400 } -- no value for the belt
            _G.DisenchantValueAPI = { GetValue = function(l) return de[tonumber(tostring(l):match("item:(%d+)"))] end }
            finally(function() _G.DisenchantValueAPI = nil end)
            local bob = ns.Routes.Add(BOB, ENCHANTING, { gear = false })
            local function byID()
                local out, result = {}, ns.Bags.Evaluate()
                for _, list in ipairs({ result.mail, result.keep }) do
                    for _, item in ipairs(list) do out[item.itemID] = item.result end
                end
                return out
            end
            local r = byID()
            for _, id in ipairs({ 5001, 5002, 5003 }) do assert.equal(BOB, r[id].to, "the switch off: " .. id) end
            ns.Routes.ToggleGear(bob.key)
            r = byID()
            assert.equal("keep", r[5001].action, "1s disenchanted, 3s 10c at a vendor: it stays, as without a binding")
            assert.equal("uncommon or better (no price data)", r[5001].reason)
            assert.equal("vendor", r[5001].gearBeaten.by)
            assert.equal(BOB, r[5002].to, "14s disenchanted beats the vendor's 2s 6c")
            assert.equal(BOB, r[5003].to, "no disenchant value at all: sent anyway")
        end)

        it("Send mails the bank alt's mail first, then the friend's, with its own subject; no body but the first note", function()
            ns.Routes.Add(BOB, ENCHANTING)
            local result = ns.Bags.Evaluate()
            local plan = ns.Mailer.Plan(result.mail, ns.Config.BankAlt())
            assert.equal(2, #plan)
            assert.equal("Roknua Themicrulah", plan[1].to)
            assert.is_nil(plan[1].what)
            assert.equal(BOB, plan[2].to)
            assert.equal("Enchanting materials", plan[2].what)
            assert.is_true(ns.Mailer.Start(result.mail, ns.Config.BankAlt()))
            WowStub.runTimers()
            ns.Fire("MAIL_SEND_SUCCESS")
            WowStub.runTimers()
            ns.Fire("MAIL_SEND_SUCCESS")
            WowStub.runTimers()
            local sent = WowStub.state.sent
            assert.equal(2, #sent)
            assert.equal("Roknua Themicrulah", sent[1].name)
            -- Numbered per recipient (operator, 2026-11-18): each gets one, so neither says "1/2".
            assert.equal("Mailworthy", sent[1].subject)
            assert.equal(BOB, sent[2].name)
            assert.equal("Mailworthy: Enchanting materials", sent[2].subject)
            -- No body (operator, 2026-11-11): text leaves a letter the recipient must delete. Bob's is the
            -- first mail Mailworthy sends him: it carries its note (operator, 2026-12-01; FirstMail.lua).
            assert.equal("", sent[1].body)
            assert.equal(ns.FirstMail.NOTE, sent[2].body)
            assert.equal(0, sent[2].money)
            assert.equal("Sent 2 mail(s), 2 stacks, to Roknua Themicrulah and Bob Surname.", ns.Mailer.Status())
            assert.equal(BOB, MailworthyDB.mailed[10940].to)
            assert.equal("friend", MailworthyDB.mailed[10940].route)
            assert.equal("Roknua Themicrulah", MailworthyDB.mailed[2589].to)
        end)

        it("friends' mails go without a bank alt; a binding to this character keeps its items here", function()
            MailworthyDB.bankAlts = {}
            ns.Routes.Add(BOB, ENCHANTING)
            ns.Routes.Add(BOB, TAILORING)
            local result = ns.Bags.Evaluate()
            assert.equal(2, #result.mail)
            assert.is_true(ns.Mailer.Start(result.mail, nil))
            WowStub.runTimers()
            assert.equal(BOB, WowStub.state.sent[1].name)
            ns.Fire("MAIL_SEND_SUCCESS")
            WowStub.runTimers()
            ns.Fire("MAIL_SEND_SUCCESS")
            WowStub.runTimers()
            assert.equal(2, #WowStub.state.sent)
            -- A saved binding that points at this character (made on another character for this one).
            -- It used to block every send (rl-companion, 2026-11-14: Send did nothing on the bound
            -- character); now its items stay here and nothing is addressed to this character.
            MailworthyDB.routes["Classic Beta PvP|Alliance"][1].to = "Rettana Quilwrit"
            WowStub.setBag(0, 1, dust(20))
            result = ns.Bags.Evaluate()
            for _, it in ipairs(result.mail) do
                assert.is_true(tostring(it.result.to) ~= "Rettana Quilwrit", "an item is mailed to this character")
            end
            local kept = false
            for _, it in ipairs(result.keep) do kept = kept or it.itemID == 10940 end
            assert.is_true(kept, "the bound dust stays here")
            -- The mailer's own guard still refuses a plan addressed to this character.
            assert.equal("a binding points at this character: remove it",
                ns.Mailer.Blocker("Roknua Themicrulah", { { to = "Rettana Quilwrit", what = "Enchanting materials", stacks = {} } }))
        end)

        it("names the recipients", function()
            assert.equal("nobody", ns.Mailer.Recipients({}))
            assert.equal("A", ns.Mailer.Recipients({ { to = "A" }, { to = "a" } }))
            assert.equal("A, B and C", ns.Mailer.Recipients({ { to = "A" }, { to = "B" }, { to = "C" } }))
            assert.equal("B", ns.Mailer.Recipients({ { to = "A", attached = {} }, { to = "B", attached = {}, sent = true } }, true))
        end)

        -- Rule changed on purpose (operator, 2026-11-13): the tags say what the mailbox does, so an item
        -- a binding takes is F (to a friend), not the market's AH.
        it("the bank alt's tags follow the bindings: what a binding takes is F", function()
            ns.Routes.Add(BOB, ENCHANTING)
            MailworthyDB.bankAlts["Classic Beta PvP|Alliance"] = "Rettana Quilwrit"
            local result = ns.BankAlt.Refresh()
            local friend = 0
            for _, item in ipairs(result.mail) do
                if item.result.to then
                    friend = friend + 1
                    assert.equal(BOB, item.result.to)
                    assert.equal("friend", ns.BankAlt.Verdict(item))
                    assert.equal(ns.Palette.F, ns.BankAlt.Tag("friend"))
                end
            end
            assert.truthy(friend > 0, "the binding took something")
        end)
    end)

    describe("the guild roster per scan", function()
        it("Routes.Active walks the roster once for all its bindings, and reads the same skills", function()
            WowStub.state.guild = { clubId = 3, members = {
                { name = "Bob Surname", realm = "Classic Beta PvP", level = 30, online = true,
                    professions = { ENCHANTING, TAILORING }, ranks = { 120, 80 } },
                { name = "Ann Crafter", level = 30, online = true, professions = { ALCHEMY }, ranks = { 60 } },
            } }
            assert.truthy(ns.Routes.Add(BOB, ENCHANTING))
            assert.truthy(ns.Routes.Add(BOB, TAILORING))
            assert.truthy(ns.Routes.Add("Ann Crafter", ALCHEMY))
            local walks, members = 0, C_Club.GetClubMembers
            C_Club.GetClubMembers = function(...) walks = walks + 1 return members(...) end
            local skills = {}
            for _, r in ipairs(ns.Routes.Active()) do skills[r.to .. ":" .. r.profession] = r.skill end
            C_Club.GetClubMembers = members
            assert.equal(1, walks, "one roster walk for three bindings")
            assert.same({ [BOB .. ":" .. ENCHANTING] = 120, [BOB .. ":" .. TAILORING] = 80, ["Ann Crafter:" .. ALCHEMY] = 60 },
                skills)
            assert.equal(80, ns.Routes.Skill({ to = BOB, profession = TAILORING }), "a single call reads it too")
        end)
    end)

    describe("who can be bound", function()
        it("party members, the guild (C_Club: professions, presence, realm suffix), own characters; online first", function()
            WowStub.state.group = { members = { { name = "Pal Member", level = 20, online = true, class = "Rogue" } } }
            WowStub.state.guild = { clubId = 3, members = {
                { name = "Bob Surname", realm = "Classic Beta PvP", level = 30, online = true, professions = { ENCHANTING, 186 } },
                { name = "Zed Offline", level = 60, online = false, professions = { TAILORING, ALCHEMY } },
                { name = "Rettana Quilwrit", level = 8, online = true },
            } }
            MailworthyDB.characters[ns.Characters.Key("Alt Mine", "Classic Beta PvP", "Alliance")] = {
                name = "Alt Mine", realm = "Classic Beta PvP", faction = "Alliance", class = "MAGE", level = 12,
                professions = { { name = "Tailoring", skillLine = TAILORING } },
            }
            local list = ns.Routes.Candidates()
            local names = {}
            for i, c in ipairs(list) do names[i] = c.name end
            assert.same({ "Pal Member", "Bob Surname", "Alt Mine", "Zed Offline" }, names)
            assert.is_true(list[1].sources.party)
            assert.is_true(list[2].sources.guild)
            assert.same({ ENCHANTING }, list[2].professions, "Mining isn't suggested")
            assert.equal("Bob Surname - Enchanting - online - guild", ns.Routes.CandidateText(list[2]))
            assert.equal("Alt Mine - Tailoring - my character", ns.Routes.CandidateText(list[3]))
            assert.equal("Zed Offline - Alchemy, Tailoring - guild", ns.Routes.CandidateText(list[4]))
            assert.same({ { id = ALCHEMY, name = "Alchemy" }, { id = TAILORING, name = "Tailoring" } }, ns.Routes.Suggested(list[4]))
        end)

        it("falls back to GetGuildRosterInfo when the club has no members, and asks for the roster at most every 10 s", function()
            WowStub.state.guild = { clubId = 3, club = false, members = { { name = "Old Roster", level = 40, online = true } } }
            local list = ns.Routes.Candidates()
            assert.equal(1, #list)
            assert.equal("Old Roster", list[1].name)
            assert.is_true(list[1].online)
            ns.Routes.RequestRoster()
            ns.Routes.RequestRoster()
            assert.equal(1, WowStub.state.rosterRequests)
            WowStub.state.now = WowStub.state.now + 11
            ns.Routes.RequestRoster()
            assert.equal(2, WowStub.state.rosterRequests)
        end)

        it("a raid lists everyone but this character; an empty world lists nobody", function()
            WowStub.state.group = { raid = true, members = { { name = "Rettana Quilwrit" }, { name = "Raider One", online = false } } }
            local list = ns.Routes.Candidates()
            assert.equal(1, #list)
            assert.equal("Raider One", list[1].name)
            assert.is_false(list[1].online)
            WowStub.state.group = nil
            assert.equal(0, #ns.Routes.Candidates())
        end)
    end)

    describe("hellos between Mailworthys", function()
        it("encodes this character's crafting professions and the account's crafters; decodes only what it knows", function()
            local hello = ns.Comms.Encode({ { skillLine = ENCHANTING }, { skillLine = 186 }, TAILORING }, {
                { name = "Alice Alt", professions = { { skillLine = 165 }, { skillLine = 186 } } },
                { name = "Miner Only", professions = { { skillLine = 186 } } },
                { name = "Cook Two-Realm", professions = { 185 } },
            })
            assert.equal("H2|197,333|Alice Alt=165;Cook Two=185", hello)
            assert.same({ kind = "hello", version = 2, professions = { 197, 333 },
                characters = { { name = "Alice Alt", professions = { 165 } }, { name = "Cook Two", professions = { 185 } } } },
                ns.Comms.Decode(hello))
            assert.same({ kind = "hello", version = 2, professions = {}, characters = {} }, ns.Comms.Decode("H2||"))
            assert.same({ kind = "ask", version = 2 }, ns.Comms.Decode("A2"))
            assert.is_nil(ns.Comms.Decode("hello there"))
            assert.is_nil(ns.Comms.Decode(("H2|" .. string.rep("x", 300))))
            assert.same({ 333 }, ns.Comms.Decode("H2|999,333|").professions, "unknown skill lines are dropped")
            assert.same({}, ns.Comms.Decode("H2|333|Some One=999;=165;Bad=Name").characters, "junk characters are dropped")
            assert.is_nil(ns.Comms.Decode("H2|333,abc|"), "not a number list: not a hello")
            local many = {}
            for i = 1, 20 do many[i] = { name = "Character Number" .. i, professions = { 165 } } end
            assert.is_true(#ns.Comms.Encode({}, many) <= 255, "never over the addon-message limit")
        end)

        it("says hello to the guild and group after login and when the group changes, naming the account's crafters", function()
            WowStub.state.guild = { clubId = 3, members = {} }
            WowStub.state.group = { members = { { name = "Pal Member" } } }
            WowStub.state.professions[2] = { index = 9, name = "Enchanting", rank = 1, maxRank = 75, skillLine = ENCHANTING }
            MailworthyDB.characters[ns.Characters.Key("Alt Mine", "Classic Beta PvP", "Alliance")] = {
                name = "Alt Mine", realm = "Classic Beta PvP", faction = "Alliance", class = "MAGE", level = 12,
                professions = { { name = "Leatherworking", skillLine = 165 } },
            }
            MailworthyDB.characters[ns.Characters.Key("Horde Guy", "Classic Beta PvP", "Horde")] = {
                name = "Horde Guy", realm = "Classic Beta PvP", faction = "Horde", professions = { { skillLine = 197 } },
            }
            assert.is_true(WowStub.state.prefixes.Mailworthy, "prefix registered at login")
            WowStub.runTimers(10)
            local sent = WowStub.state.addonMessages
            assert.equal(4, #sent, "a hello and the skills, on each channel")
            assert.equal("GUILD", sent[1].channel)
            assert.equal("PARTY", sent[2].channel)
            assert.equal("H2|333|Alt Mine=165", sent[1].message, "the other faction's character can't be mailed")
            assert.equal("Mailworthy", sent[1].prefix)
            assert.equal("S2|333:1|", sent[3].message, "Alt Mine's skill isn't known: left out")
            ns.Fire("GROUP_ROSTER_UPDATE") -- Pal Member is new to this roster check
            assert.equal(4, #sent, "throttled: 10 s between hellos")
            WowStub.state.now = WowStub.state.now + 11
            ns.Fire("GROUP_ROSTER_UPDATE")
            assert.equal(4, #sent, "no one new in the group: no hello (loot, leader, level changes fire it too)")
            table.insert(WowStub.state.group.members, { name = "New Friend" })
            ns.Fire("GROUP_ROSTER_UPDATE")
            assert.equal(8, #sent, "someone joined: they get a hello")
            WowStub.state.now = WowStub.state.now + 11
            WowStub.state.group.members[2].online = false
            ns.Fire("GROUP_ROSTER_UPDATE")
            assert.equal(8, #sent, "someone went offline: nothing to say")
            WowStub.state.group.members[2].online = true
            ns.Fire("GROUP_ROSTER_UPDATE")
            assert.equal(12, #sent, "back online: they missed the hellos meanwhile")
            local report = table.concat(ns.Comms.ReportLines(), "\n")
            assert.truthy(report:find("3 hello(s) sent, 2 group change(s) with no one new", 1, true), report)
            local logged = 0
            for _, line in ipairs(ns.Log.Lines()) do
                if line:find("[comms] hello (", 1, true) then logged = logged + 1 end
                assert.is_nil(line:find("H2 on GUILD", 1, true), "one line per hello, not one per message")
            end
            assert.equal(3, logged)
            assert.truthy(table.concat(ns.Log.Lines(), "\n"):find("hello (login): H2 S2 on GUILD, PARTY", 1, true))
        end)

        -- Codex review: a send the game rejects (an error code, no throw) is no hello, and a
        -- failed skills message still shows in the one log line.
        it("counts only hellos that went out, and logs a failed message in the hello's line", function()
            WowStub.state.guild = { clubId = 3, members = {} }
            local chat, real = C_ChatInfo, C_ChatInfo.SendAddonMessage
            chat.SendAddonMessage = function() return 3 end
            assert.is_false(ns.Comms.Announce("test"))
            assert.equal(0, ns.Comms.stats.hellos)
            assert.truthy(table.concat(ns.Log.Lines(), "\n"):find("hello (test): H2 on GUILD error 3", 1, true))
            chat.SendAddonMessage = function(_, message) return message:sub(1, 1) == "S" and 3 or 0 end
            WowStub.state.now = WowStub.state.now + 11
            assert.is_true(ns.Comms.Announce("again"))
            assert.equal(1, ns.Comms.stats.hellos)
            chat.SendAddonMessage = real
            assert.truthy(table.concat(ns.Log.Lines(), "\n"):find("hello (again): H2 on GUILD; S2 on GUILD error 3", 1, true),
                table.concat(ns.Log.Lines(), "\n"))
            assert.equal("H2 S2 on GUILD, PARTY", ns.Comms.ResultText({ { "H2", "GUILD, PARTY" }, { "S2", "GUILD, PARTY" } }))
            for i = #MailworthyDB.log, 1, -1 do -- the errors above were the point; after_each allows none
                if MailworthyDB.log[i]:find("error 3", 1, true) then table.remove(MailworthyDB.log, i) end
            end
        end)

        -- rl-companion's log (2026-11-08): a guildmate in our group was heard twice for each
        -- message (GUILD and PARTY), stored twice, logged twice.
        it("drops the copy of a message heard on a second channel; whispers and later repeats count", function()
            WowStub.state.guild = { clubId = 3, members = {} }
            local hello = "H2|333|"
            assert.truthy(ns.Comms.Hear(BOB, hello, "GUILD"))
            assert.is_nil(ns.Comms.Hear(BOB, hello, "PARTY"), "the PARTY copy")
            assert.is_nil(ns.Comms.Hear("Bob Surname-Classic Beta PvP", hello, "PARTY"), "with a realm suffix too")
            assert.truthy(ns.Comms.Hear("Alice Other", hello, "PARTY"), "another sender")
            assert.truthy(ns.Comms.Hear(BOB, "H2|333,197|", "PARTY"), "a different message")
            WowStub.state.now = WowStub.state.now + ns.Comms.DUPLICATE_WINDOW
            assert.truthy(ns.Comms.Hear(BOB, hello, "GUILD"), "a later hello is news (online again)")
            assert.is_false(ns.Comms.Duplicate(BOB, "M2|x", "WHISPER", WowStub.state.now))
            assert.is_false(ns.Comms.Duplicate(BOB, "M2|x", "WHISPER", WowStub.state.now), "whispers are never copies")
            local heard = 0
            for _, line in ipairs(ns.Log.Lines()) do
                if line:find("hello from Bob Surname", 1, true) then heard = heard + 1 end
            end
            assert.equal(3, heard)
            assert.equal(2, ns.Comms.stats.copies)
        end)

        it("remembers who said hello, answers an ask, drops junk, and forgets after 60 days", function()
            WowStub.state.guild = { clubId = 3, members = {} }
            ns.Fire("CHAT_MSG_ADDON", "Mailworthy", "H2|333,197|Alice Alt=165;Bob Surname=171", "GUILD", "Bob Surname-Classic Beta PvP")
            local peer = ns.Comms.Peer("bob surname")
            assert.equal(BOB, peer.name)
            assert.same({ 333, 197 }, peer.professions)
            assert.same({ { name = "Alice Alt", professions = { 165 } } }, peer.characters, "never the sender itself")
            assert.equal(1, WowStub.state.serverTime - peer.at + 1)
            ns.Fire("CHAT_MSG_ADDON", "OtherAddon", "H2|333|", "GUILD", "Someone Else")
            assert.is_nil(ns.Comms.Peer("Someone Else"))
            ns.Fire("CHAT_MSG_ADDON", "Mailworthy", "garbage", "GUILD", "Someone Else")
            assert.is_nil(ns.Comms.Peer("Someone Else"))
            ns.Fire("CHAT_MSG_ADDON", "Mailworthy", "H2|333|", "GUILD", "Rettana Quilwrit")
            assert.is_nil(ns.Comms.Peer("Rettana Quilwrit"), "not itself")
            local before = #WowStub.state.addonMessages
            WowStub.state.now = WowStub.state.now + 11
            ns.Fire("CHAT_MSG_ADDON", "Mailworthy", "A2", "GUILD", "Bob Surname")
            assert.equal(before + 2, #WowStub.state.addonMessages, "an ask gets a hello (and the skills)")
            local candidates = ns.Routes.Candidates()
            assert.equal(BOB, candidates[1].name)
            assert.equal("Bob Surname - Enchanting, Tailoring - Mailworthy", ns.Routes.CandidateText(candidates[1]))
            local report = table.concat(ns.Comms.ReportLines(), "\n")
            assert.truthy(report:find("mailworthy peer: Bob Surname (Enchanting, Tailoring; skills: not sent; "
                .. "other characters: Alice Alt = Leatherworking", 1, true), report)
            ns.Comms.Prune(WowStub.state.serverTime + 61 * 86400)
            assert.is_nil(ns.Comms.Peer(BOB))
        end)

        it("/mw feature comms off: nothing is sent or heard", function()
            MailworthyDB.features.comms = false
            WowStub.state.guild = { clubId = 3, members = {} }
            WowStub.runTimers(10)
            assert.equal(0, #WowStub.state.addonMessages)
            ns.Fire("CHAT_MSG_ADDON", "Mailworthy", "H2|333|", "GUILD", "Bob Surname")
            assert.is_nil(ns.Comms.Peer(BOB))
        end)

        it("delivery follows the profession: the friend when they have it, else their character that does", function()
            local route = { to = BOB, profession = ENCHANTING }
            assert.same({ BOB, false }, { ns.Routes.Crafter(route, nil) }, "nothing known: the friend")
            local alice = { name = "Alice Alt", professions = { 333 } }
            assert.same({ BOB, false }, { ns.Routes.Crafter(route, { professions = { 333 }, characters = { alice } }) },
                "the friend has it: the friend, whatever their alts have")
            assert.same({ "Alice Alt", true }, { ns.Routes.Crafter(route, { professions = { 197 },
                characters = { { name = "Miner Guy", professions = { 165 } }, { name = "Alice Alt", professions = { 333 } } } }) })
            local leather = { name = "Alice Alt", professions = { 165 } }
            assert.same({ BOB, false }, { ns.Routes.Crafter(route, { professions = {}, characters = { leather } }) },
                "nobody of theirs has it: the friend, never an alt for the AH")
        end)

        it("a binding's mail goes to the friend's crafter once their Mailworthy has said who that is", function()
            withAuctionator()
            WowStub.setBag(0, 1, dust(20))
            MailFrame:Show()
            SendMailFrame:Show()
            local r = ns.Routes.Add(BOB, ENCHANTING)
            assert.equal(BOB, (ns.Routes.Recipient(ns.Routes.Get(r.key))), "nothing heard: to Bob himself")
            ns.Fire("CHAT_MSG_ADDON", "Mailworthy", "H2|165|Alice Alt=333", "GUILD", BOB)
            local to, crafter = ns.Routes.Recipient(ns.Routes.Get(r.key))
            assert.equal("Alice Alt", to)
            assert.is_true(crafter)
            local result = ns.Bags.Evaluate()
            assert.equal("Alice Alt", result.mail[1].result.to)
            assert.truthy(ns.Bags.Report(result):find("delivered to their crafter Alice Alt", 1, true))
            ns.Mailer.Start(result.mail, ns.Config.BankAlt())
            WowStub.runTimers()
            assert.equal("Alice Alt", WowStub.state.sent[1].name)
            assert.truthy(table.concat(ns.Routes.ReportLines(), "\n"):find("delivered to their crafter Alice Alt", 1, true))
            ns.Fire("CHAT_MSG_ADDON", "Mailworthy", "H2|333|Alice Alt=333", "GUILD", BOB)
            assert.equal(BOB, (ns.Routes.Recipient(ns.Routes.Get(r.key))), "Bob learned Enchanting: to Bob")
        end)
    end)

    describe("the friends window", function()
        before_each(function()
            WowStub.state.guild = { clubId = 3, members = {
                { name = "Bob Surname", level = 30, online = true, professions = { ENCHANTING } },
                { name = "Zed Offline", level = 60, online = false },
            } }
        end)

        it("opens from /mw routing and the settings, on the list; Add a binding... picks a player, then a profession", function()
            ns.HandleSlash("routing")
            local f = ns.RoutesUI.Frame()
            assert.is_true(f:IsShown())
            assert.equal("list", ns.RoutesUI.View(), "it opens on the list, bindings or none (2026-11-22)")
            assert.equal(1, WowStub.state.rosterRequests)
            assert.equal("A2", WowStub.state.addonMessages[1].message, "asks other Mailworthys to say hello")
            _G.MailworthyFriendsAdd:Click()
            assert.equal("add", ns.RoutesUI.View())
            assert.truthy(_G.MailworthyFriendsPick1:GetText():find("you", 1, true), "you first: a binding to yourself")
            assert.equal("Bob Surname - Enchanting - online - guild", _G.MailworthyFriendsPick2:GetText())
            assert.is_true(_G.MailworthyFriendsPick2:IsShown())
            assert.is_false(_G.MailworthyFriendsProfession1:IsShown())
            _G.MailworthyFriendsPick2:Click()
            assert.is_false(_G.MailworthyFriendsPick1:IsShown())
            -- suggested: the green fill, no "> <" arrows (UX review U6)
            -- (the rows above the professions are Healing potions and Mana potions: operator, 2026-12-03,
            -- pick 5A; 2026-12-04, one for each kind; then Food: 2026-12-09)
            assert.equal("Enchanting (dust, essences, shards, green and blue gear, recipes)",
                _G.MailworthyFriendsProfession7:GetText())
            assert.is_true(ns.Widgets.IsToggled(_G.MailworthyFriendsProfession7))
            assert.equal("Alchemy (herbs, recipes)", _G.MailworthyFriendsProfession4:GetText())
            assert.is_false(ns.Widgets.IsToggled(_G.MailworthyFriendsProfession4))
            _G.MailworthyFriendsProfession7:Click()
            local r = ns.Routes.List()[1]
            assert.equal(BOB, r.to)
            assert.equal(ENCHANTING, r.profession)
            assert.truthy(table.concat(WowStub.printed, "\n"):find("Enchanting materials now go to Bob Surname", 1, true))
            assert.equal("list", ns.RoutesUI.View(), "a binding returns to the bindings")
            assert.is_false(_G.MailworthyFriendsPick1:IsShown())
            assert.is_true(_G.MailworthyFriendsRemove1:IsShown())
            assert.equal("10s each or more: to my bank alt", ns.RoutesUI.CapText(r))
            assert.equal("no price cap", ns.RoutesUI.CapText({}))
            f:Hide()
            ns.SettingsUI.Show()
            assert.equal("Mail routing...", _G.MailworthySettingsRouting:GetText())
            _G.MailworthySettingsRouting:Click()
            assert.is_true(f:IsShown())
            assert.equal("list", ns.RoutesUI.View())
            f:Hide()
            ns.HandleSlash("friends") -- the old names still open it
            assert.is_true(f:IsShown())
            f:Hide()
            ns.HandleSlash("bindings")
            assert.is_true(f:IsShown())
        end)

        -- A player, 2026-12-23: "Max bindings reached on Mailworthy. Why is there a max binding?" (it was 12).
        it("thirty bindings: all kept, all in force, each on a page once; a full list says the limit", function()
            for i = 1, 30 do assert.truthy(ns.Routes.Add("Friend Number" .. i, ENCHANTING)) end
            assert.equal(30, ns.Routes.Count())
            assert.equal(30, #ns.Routes.Active())
            assert.truthy(ns.Routes.Remove(ns.Routes.Key(ENCHANTING, "Friend Number30")))
            assert.truthy(ns.Routes.Add("Friend Number30", 197))
            local linen = { itemID = 2589, classID = 7, subclassID = 5, quality = 1, count = 20, vendor = 10 }
            assert.equal("Friend Number30", ns.Routes.Divert(linen, { action = "mail", route = "ah" },
                { ah = 100, age = 0 }, ns.Bags.Settings(), ns.Routes.Active()).to, "the thirtieth takes its cloth")
            ns.RoutesUI.Show()
            -- each row's cap "+" pressed once on every page: a binding shown twice or never would tell
            for _ = 1, math.ceil(30 / ns.RoutesUI.BINDING_ROWS) do
                for i = 1, ns.RoutesUI.BINDING_ROWS do
                    local up = _G["MailworthyFriendsCapUp" .. i]
                    if up:IsShown() then up:Click() end
                end
                _G.MailworthyFriendsBindPage:Click()
            end
            for _, r in ipairs(ns.Routes.Personal()) do assert.equal(2500, r.cap, r.to .. ": on one page, once") end
            for i = 31, ns.Routes.MAX do assert.truthy(ns.Routes.Add("Friend Number" .. i, ENCHANTING)) end
            assert.same({ nil, "100 bindings is the limit: remove one first" }, { ns.Routes.Add(BOB, ENCHANTING) })
            assert.truthy(ns.Routes.Add(BOB, ENCHANTING, { scope = "character" }), "a list of its own")
            ns.RoutesUI.Refresh()
            ns.RoutesUI.Frame():Hide()
            ns.RoutesUI.Show() -- this character's binding is the first row: the account's list has no room for it
            assert.equal("This character", _G.MailworthyFriendsScope1:GetText())
            _G.MailworthyFriendsScope1:Click()
            assert.equal("This character", _G.MailworthyFriendsScope1:GetText())
            assert.equal("|cffff8040Not changed: 100 bindings is the limit: remove one first.|r",
                ns.RoutesUI.HintLabel():GetText())
            ns.Routes.Remove(ns.Routes.Key(ENCHANTING, "Friend Number31"))
            _G.MailworthyFriendsScope1:Click()
            assert.equal("account", ns.Routes.Get(ns.Routes.Key(ENCHANTING, BOB)).scope)
            assert.equal("", ns.RoutesUI.HintLabel():GetText(), "it moved: the refusal goes")
        end)

        it("each binding row: cap stepper, scope, where the mail goes, and Remove", function()
            ns.RoutesUI.Show()
            _G.MailworthyFriendsAdd:Click()
            _G.MailworthyFriendsPick2:Click()
            _G.MailworthyFriendsProfession7:Click()
            assert.equal(ENCHANTING, ns.Routes.List()[1].profession)
            assert.equal("All my characters", _G.MailworthyFriendsScope1:GetText())
            assert.is_nil(_G.MailworthyFriendsVia1, "no delivery toggle: the profession decides")
            _G.MailworthyFriendsCapUp1:Click()
            _G.MailworthyFriendsCapUp1:Click()
            assert.equal(5000, ns.Routes.List()[1].cap, "10s, two steps up: 50s")
            _G.MailworthyFriendsCapDown1:Click()
            assert.equal(2500, ns.Routes.List()[1].cap)
            _G.MailworthyFriendsScope1:Click()
            assert.equal("This character", _G.MailworthyFriendsScope1:GetText())
            assert.equal(1, #MailworthyCharDB.routes)
            ns.Fire("CHAT_MSG_ADDON", "Mailworthy", "H2|165|Alice Alt=333", "GUILD", BOB)
            ns.MailWindow.Show("send")
            assert.truthy(_G.MailworthyMailSkip1:IsShown())
            local to = ns.Routes.Recipient(ns.Routes.List()[1])
            assert.equal("Alice Alt", to)
            _G.MailworthyFriendsRemove1:Click() -- two presses (UX review U7): the first asks
            assert.equal(1, ns.Routes.Count())
            assert.equal("Sure?", _G.MailworthyFriendsRemove1:GetText())
            _G.MailworthyFriendsRemove1:Click()
            assert.equal(0, ns.Routes.Count())
            assert.is_true(_G.MailworthyFriendsRemove1:IsShown() == false)
        end)

        it("an Enchanting binding's Gear switch: a third line, one press, lit while on; other bindings have none", function()
            ns.Routes.Add(BOB, ENCHANTING)
            ns.Routes.Add("Cara Friend", TAILORING)
            ns.RoutesUI.Show()
            assert.is_true(_G.MailworthyFriendsGear1:IsShown())
            assert.equal("Gear: only when disenchanting pays more", _G.MailworthyFriendsGear1:GetText(), "on for a new binding")
            assert.is_true(ns.Widgets.IsToggled(_G.MailworthyFriendsGear1))
            assert.is_false(_G.MailworthyFriendsGear2:IsShown(), "a Tailoring binding takes no gear: no switch")
            -- the Enchanting row is one line taller: the next row starts lower than a plain row would
            assert.equal(_G.MailworthyFriendsRemove1.point[5] - 76, _G.MailworthyFriendsRemove2.point[5])
            assert.equal(_G.MailworthyFriendsRemove1.point[5] - 50, _G.MailworthyFriendsGear1.point[5])
            _G.MailworthyFriendsGear1:Click()
            assert.equal("Gear: all green and blue", _G.MailworthyFriendsGear1:GetText())
            assert.is_false(ns.Widgets.IsToggled(_G.MailworthyFriendsGear1))
            assert.is_nil(ns.Routes.List()[1].gear)
            _G.MailworthyFriendsGear1:Click()
            assert.equal("Gear: only when disenchanting pays more", _G.MailworthyFriendsGear1:GetText())
            assert.is_true(ns.Widgets.IsToggled(_G.MailworthyFriendsGear1))
            assert.equal("de", ns.Routes.List()[1].gear)
            assert.equal("Other gear follows your normal rule.", ns.RoutesUI.GearHint(ns.Routes.List()[1]))
            _G.MailworthyFriendsRemove1:Click()
            _G.MailworthyFriendsRemove1:Click() -- two presses (UX review U7)
            assert.is_false(_G.MailworthyFriendsGear1:IsShown(), "the Tailoring binding moved up: no switch on its row")
            _G.MailworthyFriendsAdd:Click()
            assert.is_false(_G.MailworthyFriendsGear1:IsShown(), "not in the add view")
        end)

        it("with bindings it opens on the list; Add a binding... and Back move between the views", function()
            ns.Routes.Add(BOB, ENCHANTING)
            ns.RoutesUI.Show()
            assert.equal("list", ns.RoutesUI.View())
            assert.is_true(_G.MailworthyFriendsRemove1:IsShown())
            assert.is_true(_G.MailworthyFriendsAdd:IsShown())
            assert.is_false(_G.MailworthyFriendsPick1:IsShown(), "the player list waits behind Add a binding")
            assert.is_false(_G.MailworthyFriendsBack:IsShown())
            _G.MailworthyFriendsAdd:Click()
            assert.equal("add", ns.RoutesUI.View())
            assert.is_true(_G.MailworthyFriendsPick1:IsShown())
            assert.is_false(_G.MailworthyFriendsRemove1:IsShown())
            assert.is_false(_G.MailworthyFriendsAdd:IsShown())
            _G.MailworthyFriendsPick1:Click()
            assert.is_true(_G.MailworthyFriendsProfession1:IsShown())
            _G.MailworthyFriendsBack:Click()
            assert.is_true(_G.MailworthyFriendsPick1:IsShown(), "Back from step 2: step 1")
            _G.MailworthyFriendsBack:Click()
            assert.equal("list", ns.RoutesUI.View(), "Back from step 1: the list")
            assert.is_true(_G.MailworthyFriendsRemove1:IsShown())
        end)

        it("Back returns to the list; a second binding for the same player and profession is refused", function()
            ns.RoutesUI.Show()
            _G.MailworthyFriendsAdd:Click()
            _G.MailworthyFriendsPick2:Click()
            _G.MailworthyFriendsBack:Click()
            assert.is_true(_G.MailworthyFriendsPick1:IsShown())
            ns.Routes.Add(BOB, ENCHANTING)
            _G.MailworthyFriendsPick2:Click()
            assert.truthy(_G.MailworthyFriendsProfession7:GetText():find("Enchanting", 1, true))
            _G.MailworthyFriendsProfession7:Click()
            assert.equal(1, ns.Routes.Count())
            assert.is_false(_G.MailworthyFriendsPick1:IsShown(), "stays on the profession step after a refusal")
        end)

        it("controller: Cross on Add a binding..., D-pad reaches the player buttons, Cross picks, Circle closes", function()
            WowStub.state.gamepadUI = true
            ns.RoutesUI.Show()
            local watcher = _G.MailworthyPadWatcher
            watcher.scripts.OnUpdate(watcher, 0.2)
            assert.equal("CLICK MailworthyPadCross:LeftButton", WowStub.state.bindings.PAD1)
            ns.Nav.Select(_G.MailworthyFriendsAdd)
            WowStub.state.now = WowStub.state.now + 1
            _G.MailworthyPadCross:Click()
            assert.equal("add", ns.RoutesUI.View())
            watcher.scripts.OnUpdate(watcher, 0.2)
            local reachable = false
            for _, c in ipairs(ns.Nav.Candidates()) do
                if c.button == _G.MailworthyFriendsPick2 then reachable = true end
            end
            assert.is_true(reachable)
            ns.Nav.Select(_G.MailworthyFriendsPick2)
            WowStub.state.now = WowStub.state.now + 1
            _G.MailworthyPadCross:Click()
            assert.equal(BOB, ns.RoutesUI.Picked().name)
            WowStub.state.now = WowStub.state.now + 1
            _G.MailworthyPadCircle:Click()
            assert.is_false(ns.RoutesUI.Frame():IsShown())
        end)
    end)

    describe("the Mailworthy window", function()
        before_each(function()
            withAuctionator()
            WowStub.setBag(0, 1, dust(20))
            prices[WowStub.link(10940, "Strange Dust")] = 500
            WowStub.setBag(0, 2, cloth(20))
            prices[WowStub.link(2589, "Linen Cloth")] = 174
            MailFrame:Show()
            SendMailFrame:Show()
        end)

        it("shows each binding with Skip once and Remove, the friend on the item's chip, and every recipient on Send", function()
            ns.MailWindow.Show("send")
            assert.is_false(_G.MailworthyMailSkip1:IsShown())
            assert.equal("Send to Roknua", _G.MailworthyMailSend:GetText())
            ns.Routes.Add(BOB, ENCHANTING)
            ns.MailWindow.Refresh()
            assert.is_true(_G.MailworthyMailSkip1:IsShown())
            assert.equal("Skip once", _G.MailworthyMailSkip1:GetText())
            assert.equal("Send to Roknua, Bob", _G.MailworthyMailSend:GetText())
            local result = ns.MailWindow.Result()
            assert.equal(2, #result.mail)
            local dustTo
            for _, item in ipairs(result.mail) do if item.itemID == 10940 then dustTo = item.result.to end end
            assert.equal(BOB, dustTo)
            _G.MailworthyMailSkip1:Click()
            assert.equal("Undo skip", _G.MailworthyMailSkip1:GetText())
            assert.equal("Send to Roknua", _G.MailworthyMailSend:GetText())
            for _, item in ipairs(ns.MailWindow.Result().mail) do assert.is_nil(item.result.to) end
            _G.MailworthyMailSkip1:Click()
            assert.equal("Send to Roknua, Bob", _G.MailworthyMailSend:GetText())
            assert.is_true(_G.MailworthyMailFriends:IsShown())
            assert.equal("Mail routing...", _G.MailworthyMailFriends:GetText())
            _G.MailworthyMailFriends:Click()
            assert.is_true(ns.RoutesUI.Frame():IsShown())
            ns.RoutesUI.Frame():Hide()
            _G.MailworthyMailUnbind1:Click()
            assert.equal(1, ns.Routes.Count(), "Remove asks first (U7)")
            assert.equal("Sure?", _G.MailworthyMailUnbind1:GetText())
            _G.MailworthyMailUnbind1:Click()
            assert.equal(0, ns.Routes.Count())
            assert.is_false(_G.MailworthyMailSkip1:IsShown())
            assert.is_false(_G.MailworthyMailFriends:IsShown(), "no bindings: no bindings block (Mail routing is in Settings)")
        end)

        it("Send from the window mails the friend too, and the window re-scans afterwards", function()
            ns.Routes.Add(BOB, ENCHANTING)
            ns.MailWindow.Show("send")
            _G.MailworthyMailSend:Click()
            WowStub.runTimers()
            ns.Fire("MAIL_SEND_SUCCESS")
            WowStub.runTimers()
            ns.Fire("MAIL_SEND_SUCCESS")
            WowStub.runTimers()
            assert.equal(2, #WowStub.state.sent)
            assert.equal(BOB, WowStub.state.sent[2].name)
            ns.Fire("BAG_UPDATE_DELAYED")
            assert.equal(0, #ns.MailWindow.Result().mail)
        end)

        it("/mw report lists the bindings", function()
            ns.Routes.Add(BOB, ENCHANTING)
            local text = ns.Report.Build()
            assert.truthy(text:find("binding: Enchanting materials to Bob Surname (all my characters, "
                .. "to my alt at 10s each or more, gear: only when disenchanting pays more, skill unknown)", 1, true), text)
            assert.truthy(text:find("comms=on", 1, true))
        end)
    end)
end)

-- Operator, 2026-11-14: "Make me a profit/level my professions first, then the same to my friend rules, then
-- the same to my guild rules"; a button on each row toggles an item between those for the visit ("my click
-- wins" over the cap); an enchanting cap counts the vendor price; an enchanter disenchants its cheap greens;
-- soulbound items show V.
describe("routing priority and row picks", function()
    local ns, D
    local BOB, JOLD = "Bob Surname", "Jold Ark"
    local bar = { itemID = 2841, classID = 7, subclassID = 7, quality = 1, count = 10, stacks = 1, vendor = 50 }
    local function green(vendor) return { itemID = 1, classID = 4, subclassID = 2, quality = 2, count = 1, stacks = 1, vendor = vendor } end

    before_each(function()
        ns = loadAddon()
        ns.Fire("PLAYER_LOGIN")
        D = {}
        for k, v in pairs(ns.Valuation.DEFAULTS) do D[k] = v end
        D.disenchant, D.tiers = true, false
    end)

    it("me first: what this character's profession keeps, no binding takes", function()
        local kept = { action = "keep", reason = "your Blacksmithing needs it", neededBy = "Blacksmithing" }
        local friend = { to = BOB, profession = 164, key = "f", scope = "account" }
        local guild = { to = JOLD, profession = 202, key = "g", scope = "guild" }
        assert.is_nil(ns.Routes.Divert(bar, kept, { ah = 300, age = 0 }, D, { friend, guild }))
        assert.equal(BOB, ns.Routes.Divert(bar, { action = "mail", route = "ah" }, { ah = 300, age = 0 }, D, { friend, guild }).to,
            "without the keep: the friend's binding before the guild's rule")
        D.professions = { { skillLine = 164, rank = 50 } }
        local v = ns.Valuation.Evaluate(bar, { ah = 300, age = 0 }, D)
        assert.equal("Blacksmithing", v.neededBy)
        assert.is_nil(ns.Routes.Divert(bar, v, { ah = 300, age = 0 }, D, { friend, guild }))
    end)

    it("a gear piece's cap counts its vendor price: a 70s-vendor green with no auction price is sold, not given", function()
        local ench = { to = BOB, profession = 333, cap = 5000, key = "e", scope = "guild" }
        local _, capped = ns.Routes.Divert(green(7000), { action = "mail", route = "noprice" }, { ah = nil, de = 500 }, D, { ench })
        assert.equal(ench, capped)
        assert.equal(BOB, ns.Routes.Divert(green(800),
            { action = "keep", kind = "notWorth", reason = "not worth it" }, { ah = 900, age = 0 }, D,
            { ench }).to, "a cheap green goes to the enchanter")
        local _, unitCap = ns.Routes.Units(green(800), { ah = 400, age = 0 }, D)
        assert.equal(800, unitCap, "vendor 8s beats auction 4s")
        local _, matCap = ns.Routes.Units(bar, { ah = 30, age = 0 }, D)
        assert.equal(30, matCap, "a material's cap is its auction price alone")
    end)

    it("the row's choices: bindings that take it, friends' before the guild's, none past a hard keep, pin or failed call", function()
        local friend = { to = BOB, profession = 164, key = "f", scope = "account" }
        local mine = { to = ns.PlayerName(), profession = 164, key = "me", scope = "account" }
        local guild = { to = JOLD, profession = 202, key = "g", scope = "guild" }
        local tailor = { to = "Ann Other", profession = 197, key = "t", scope = "character" }
        local own = { action = "keep", reason = "your Blacksmithing needs it", neededBy = "Blacksmithing" }
        local list = ns.Routes.Choices(bar, own, { ah = 300, age = 0 }, D, { guild, mine, tailor, friend })
        assert.equal(2, #list, "not the tailor's, not this character's own")
        assert.equal("f", list[1].key)
        assert.equal("g", list[2].key)
        assert.same({}, ns.Routes.Choices(bar, { action = "keep", kind = "locked", reason = "locked" }, nil, D, { friend }))
        assert.same({}, ns.Routes.Choices(bar, { action = "mail", route = "bank", pinned = true }, nil, D, { friend }))
        assert.same({}, ns.Routes.Choices(bar, own, { failed = true }, D, { friend }))
        local mage = { to = BOB, class = "MAGE", key = "m", scope = "account" }
        local scroll = { itemID = 5, classID = 0, quality = 1, count = 1, classes = { MAGE = true }, myClass = "WARRIOR", vendor = 10 }
        assert.same({}, ns.Routes.Choices(scroll, { action = "mail", route = "noprice" }, { ah = nil }, D, { mage }),
            "a class binding still needs an auction price")
        assert.equal(1, #ns.Routes.Choices(scroll, { action = "mail", route = "ah" }, { ah = 100, age = 0 }, D, { mage }))
        -- nothing between two bindings: by key, whatever the order they were made in (Codex review)
        local zed, ann = { to = "Zed", profession = 164, key = "164|zed" }, { to = "Ann", profession = 164, key = "164|ann" }
        list = ns.Routes.Choices(bar, own, { ah = 300, age = 0 }, D, { zed, ann })
        assert.same({ "Ann", "Zed" }, { list[1].to, list[2].to })
    end)

    it("a pick cycles Me, then each choice, then back; Force sends past the cap", function()
        local choices = { { key = "f", scope = "account" }, { key = "g", scope = "guild" } }
        assert.equal("f", ns.Routes.NextPick(ns.Routes.MINE, choices))
        assert.equal("g", ns.Routes.NextPick("f", choices))
        assert.equal(ns.Routes.MINE, ns.Routes.NextPick("g", choices))
        assert.equal(ns.Routes.MINE, ns.Routes.NextPick("gone", choices), "a binding removed since: back to the start")
        assert.is_nil(ns.Routes.NextPick(ns.Routes.MINE, {}))
        assert.equal("Me", ns.Routes.PickLabel(ns.Routes.MINE, choices))
        assert.equal("Friend", ns.Routes.PickLabel("f", choices))
        assert.equal("Guild", ns.Routes.PickLabel("g", choices))
        local guild = { to = JOLD, profession = 202, cap = 500, key = "g", scope = "guild", guildKey = "k", rev = 1 }
        local v = ns.Routes.Force(bar, guild, 900, D)
        assert.equal(JOLD, v.to)
        assert.equal("k", v.guild.key, "a guild rule's mail is still tagged for the guild")
        ns.Routes.Pick("[Bronze Bar]", "g")
        assert.equal("g", ns.Routes.Picked("[Bronze Bar]"))
        ns.Fire("MAIL_CLOSED")
        assert.is_nil(ns.Routes.Picked("[Bronze Bar]"))
    end)

    it("an enchanter disenchants its cheap green and blue gear here (DE); profit and dear pieces still sell", function()
        D.professions = { { skillLine = 333, rank = 2 } }
        local v = ns.Valuation.Evaluate(green(800), { ah = 900, age = 0, de = 300 }, D)
        assert.equal("keep", v.action)
        assert.is_true(v.deHere)
        assert.equal("de", ns.BankAlt.Verdict({ result = v }))
        assert.is_false(ns.Valuation.BankForCraft(v), "not 'bank it here': disenchant it")
        assert.is_true(ns.Valuation.DisenchantsHere(green(800), nil, D), "no price source: the vendor price decides")
        assert.is_false(ns.Valuation.DisenchantsHere(green(7000), nil, D), "70s at a vendor: sell it")
        assert.is_false(ns.Valuation.DisenchantsHere(green(800), { ah = 5000, age = 0 }, D), "50s at auction: sell it")
        D.deHereCap = 100000
        assert.is_true(ns.Valuation.DisenchantsHere(green(7000), nil, D), "an own Enchanting binding's cap")
        D.deHereCap = nil
        local profit = ns.Valuation.Evaluate(green(300), { ah = 5000, age = 0 }, D)
        assert.equal("ah", profit.route, "profit first: the auction house pays 50s for a 3s piece")
        D.professions = { { skillLine = 164, rank = 50 } }
        assert.equal("not worth it", ns.Valuation.Evaluate(green(800), { ah = 900, age = 0, de = 300 }, D).reason,
            "not an enchanter: V")
        D.keepProfessionMats = false
        D.professions = { { skillLine = 333, rank = 2 } }
        assert.is_false(ns.Valuation.DisenchantsHere(green(800), nil, D), "'Keep my professions' materials' off")
    end)

    it("soulbound items show V when a vendor buys them, DE on an enchanter; never a quest's item or a tool", function()
        local bound = green(800)
        bound.bound = true
        local v = ns.Valuation.Evaluate(bound, nil, D)
        assert.equal("soulbound", v.reason)
        assert.equal(800, v.vendor)
        assert.equal("v", ns.BankAlt.Verdict({ result = v }))
        assert.is_true(ns.Valuation.Unmailable(v), "still never mailed")
        D.professions = { { skillLine = 333, rank = 2 } }
        assert.equal("de", ns.BankAlt.Verdict({ result = ns.Valuation.Evaluate(bound, nil, D) }))
        D.professions = nil
        local quest = { itemID = 2, classID = 12, quality = 1, count = 1, bound = true, quest = true, vendor = 50 }
        assert.is_nil(ns.BankAlt.Verdict({ result = ns.Valuation.Evaluate(quest, nil, D) }))
        local hearth = { itemID = 6948, classID = 15, quality = 1, count = 1, bound = true, vendor = 0 }
        assert.is_nil(ns.BankAlt.Verdict({ result = ns.Valuation.Evaluate(hearth, nil, D) }))
    end)

    -- Codex review, 2026-11-14: both reproduced before the fix.
    it("an enchanter's unpriced green kept to disenchant here is never picked for a class binding", function()
        D.professions = { { skillLine = 333, rank = 2 } }
        local robe = green(800)
        robe.classes, robe.myClass = { MAGE = true }, "WARRIOR"
        local v = ns.Valuation.Evaluate(robe, nil, D) -- no price source
        assert.is_true(v.deHere)
        assert.is_true(ns.Routes.PriceKeep(v), "judged by the no-price verdict it replaced")
        local mage = { to = BOB, class = "MAGE", key = "m", scope = "account" }
        assert.same({}, ns.Routes.Choices(robe, v, nil, D, { mage }))
    end)

    it("a binding naming this character keeps its items: no pick moves them, not even to Me", function()
        local mineKeep = ns.Routes.Force(bar, { to = ns.PlayerName(), profession = 164, key = "me" }, nil, D)
        assert.equal("keep", mineKeep.action)
        assert.same({}, ns.Routes.Choices(bar, mineKeep, nil, D, { { to = BOB, profession = 202, key = "e", scope = "account" } }))
        -- Through the scan: Blacksmithing saved for all characters names this one, a friend's Engineering
        -- binding also takes metal; a "Me" pick left over must not send the bars to the bank alt.
        ns.Config.SetBankAlt("Roknua Themicrulah")
        MailworthyDB.routes = { ["Classic Beta PvP|Alliance"] = { { to = ns.PlayerName(), profession = 164 },
            { to = BOB, profession = 202, cap = 100000 } } }
        local link = WowStub.link(2840, "Copper Bar")
        WowStub.setBag(0, 1, WowStub.item(2840, "Copper Bar", { count = 10, sell = 10, class = 7, subclass = 7 }))
        ns.Routes.Pick(link, ns.Routes.MINE)
        local result = ns.Bags.Evaluate()
        for _, it in ipairs(result.mail) do assert.is_true(it.itemID ~= 2840, "the bars were mailed") end
        local kept
        for _, it in ipairs(result.keep) do if it.itemID == 2840 then kept = it end end
        assert.truthy(kept and kept.result.forMe, "the bars stay for this character")
        assert.same({}, kept.choices, "and their row has no pick button")
    end)

    -- Codex review, 2026-11-14: a binding to yourself reads your own skill, so tiers you outgrew still go.
    it("a binding to yourself knows your skill in its profession", function()
        WowStub.state.professions = { { index = 1, name = "Tailoring", rank = 200, maxRank = 225, skillLine = 197 } }
        assert.equal(200, ns.Routes.Skill({ to = ns.PlayerName(), profession = 197 }))
        assert.is_nil(ns.Routes.Skill({ to = ns.PlayerName(), profession = 165 }), "a profession you don't have yet")
    end)

    it("the pick button's tooltip names every state, marks the current one and says what a press does", function()
        local item = { pickState = "f", choices = { { key = "f", scope = "account", to = BOB, profession = 164 },
            { key = "g", scope = "guild", to = JOLD, profession = 202 } } }
        local lines = ns.MailWindow.PickLines(item, false, false)
        assert.equal("Where this goes", lines[1])
        assert.equal("   Me: its own rule (keep, sell or bank)", lines[2], "it read \"Me: Me (its own rule ...)\"")
        assert.truthy(lines[3]:find("^> Friend: to Bob"))
        assert.truthy(lines[4]:find("^   Guild: to Jold"))
        assert.equal("Click a place to send it there.", lines[5])
        assert.equal("For this visit: cleared when the mailbox closes.", lines[6], "a binding is still picked for one visit")
        assert.equal("Press: Guild (to Jold).", ns.MailWindow.PickLines(item, true, false)[5])
    end)
end)
