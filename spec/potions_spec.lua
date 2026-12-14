-- Potions bindings (a tester, 2026-12-03: "still not seeing potions binding options"; the operator's
-- picks the same day, media/potions-binding-prototype.html): 1A healing and mana potions by item ID, a
-- mana potion never for a warrior or a rogue; 2A like a profession's materials, whatever the price,
-- under the cap; 3A nothing keeps a potion for this character but the lock (replaced 2026-12-06: the best
-- potion it can use stays first, BestKeep.lua; spec/best_keep_spec.lua); 4A never a guild rule;
-- 5A the rows under the class row. One binding per kind (operator, 2026-12-04: "i want separate bindings
-- for healing and mana potions"; picks: two rows replace the one, a saved Potions binding is split in
-- two, no Mana potions row for a warrior or a rogue, "Healing potions" / "Mana potions").
local loadAddon = require("spec.support.load_addon")

local GREATER_MANA, MANA, GREATER_HEALING, LESSER_HEALING = 6149, 3827, 1710, 858
local CHOWDER, ELIXIR, HERB, ORE = 16766, 2454, 2447, 2770
local BOB, CAROL = "Bob Surname", "Carol Healer"
local HEALING_KEY, MANA_KEY = "potions:healing|bob surname", "potions:mana|bob surname"
local BANK_ALT = "Roknua Themicrulah"

describe("potions bindings", function()
    local ns, prices
    local GM_LINK = WowStub.link(GREATER_MANA, "Greater Mana Potion")
    local GH_LINK = WowStub.link(GREATER_HEALING, "Greater Healing Potion")

    local function find(list, itemID)
        for _, it in ipairs(list) do if it.itemID == itemID then return it end end
    end
    local function to(itemID)
        local it = find(ns.Bags.Evaluate().mail, itemID)
        return it and (it.result.to or BANK_ALT) or nil
    end
    --- Both kinds to Bob (Mana potions only for a class with mana): the healing binding, the mana one.
    local function bind(class, opts)
        opts = opts or {}
        opts.class = class
        local healing = assert(ns.Routes.Add(BOB, ns.Routes.POTIONS.healing, opts))
        local mana = ns.Potions.Offered("mana", ns.Classes.Token(class))
            and assert(ns.Routes.Add(BOB, ns.Routes.POTIONS.mana, opts)) or nil
        return healing, mana
    end
    local function unbind()
        ns.Routes.Remove(HEALING_KEY)
        ns.Routes.Remove(MANA_KEY)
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
        -- A level 2 character: none of these is a potion it can drink yet, so none is kept as its best
        -- (BestKeep.lua; operator, 2026-12-06) and each case here is the binding's own rule. Two cases
        -- further down have a character that can drink them; spec/best_keep_spec.lua has the rest.
        WowStub.state.level = 2
        -- The tester's potions (the screenshot): two mana potions the auction house takes, six healing
        -- potions to lock; then a healing potion with no price, food, an elixir, a herb and ore.
        WowStub.setBag(0, 1, WowStub.item(GREATER_MANA, "Greater Mana Potion", { count = 2, sell = 120, class = 0 }))
        prices[GM_LINK] = 600
        WowStub.setBag(0, 2, WowStub.item(MANA, "Mana Potion", { count = 2, sell = 120, class = 0 }))
        prices[WowStub.link(MANA, "Mana Potion")] = 550
        WowStub.setBag(0, 3, WowStub.item(GREATER_HEALING, "Greater Healing Potion", { count = 6, sell = 125, class = 0 }))
        prices[GH_LINK] = 500
        WowStub.setBag(0, 4, WowStub.item(LESSER_HEALING, "Lesser Healing Potion", { count = 5, sell = 25, class = 0 })) -- no price
        WowStub.setBag(0, 5, WowStub.item(CHOWDER, "Undermine Clam Chowder", { count = 5, sell = 50, class = 0 }))
        prices[WowStub.link(CHOWDER, "Undermine Clam Chowder")] = 300
        WowStub.setBag(0, 6, WowStub.item(ELIXIR, "Elixir of Lion's Strength", { count = 3, sell = 5, class = 0 }))
        prices[WowStub.link(ELIXIR, "Elixir of Lion's Strength")] = 300
        WowStub.setBag(0, 7, WowStub.item(HERB, "Peacebloom", { count = 20, sell = 10, class = 7, subclass = 9 }))
        prices[WowStub.link(HERB, "Peacebloom")] = 200
        WowStub.setBag(0, 8, WowStub.item(ORE, "Copper Ore", { count = 20, sell = 5, class = 7, subclass = 7 }))
        prices[WowStub.link(ORE, "Copper Ore")] = 174
    end)
    after_each(function()
        _G.Auctionator = nil
        for _, line in ipairs(ns.Log.Lines()) do assert.is_nil(line:find("error", 1, true), line) end
    end)

    it("knows Classic's healing and mana potions by item ID; payback ideas read the same tables", function()
        local healing = { [118] = "Minor Healing Potion", [858] = "Lesser Healing Potion", [929] = "Healing Potion",
            [1710] = "Greater Healing Potion", [3928] = "Superior Healing Potion", [13446] = "Major Healing Potion" }
        local mana = { [2455] = "Minor Mana Potion", [3385] = "Lesser Mana Potion", [3827] = "Mana Potion",
            [6149] = "Greater Mana Potion", [13443] = "Superior Mana Potion", [13444] = "Major Mana Potion" }
        assert.same(healing, ns.Potions.HEALING_NAMES)
        assert.same(mana, ns.Potions.MANA_NAMES)
        for id in pairs(healing) do
            assert.equal("healing", ns.Potions.Kind(id))
            assert.is_true(ns.Potions.Takes(id, "healing", "WARRIOR"), "anyone drinks a healing potion")
            assert.is_false(ns.Potions.Takes(id, "mana", "PALADIN"), "a Mana potions binding takes no healing potion")
        end
        for id in pairs(mana) do
            assert.equal("mana", ns.Potions.Kind(id))
            assert.is_true(ns.Potions.Takes(id, "mana", nil), "class unknown: it goes")
            assert.is_true(ns.Potions.Takes(id, "mana", "PALADIN"))
            assert.is_false(ns.Potions.Takes(id, "mana", "WARRIOR"))
            assert.is_false(ns.Potions.Takes(id, "mana", "ROGUE"))
            assert.is_false(ns.Potions.Takes(id, "healing", "PALADIN"), "a Healing potions binding takes no mana potion")
            assert.is_false(ns.Potions.Takes(id, nil, "PALADIN"), "no kind: nothing")
            assert.is_false(ns.Potions.Takes(id, true, "PALADIN"), "the old both-kinds value is no kind")
        end
        assert.is_nil(ns.Potions.Kind(ELIXIR), "an elixir is no potion here (pick 1A)")
        assert.is_nil(ns.Potions.Kind(CHOWDER))
        assert.is_false(ns.Potions.Takes(nil, "healing"))
        assert.is_false(ns.Potions.Takes(ELIXIR, "healing"))
        assert.same({ "healing", "mana" }, ns.Potions.KINDS)
        assert.same({ healing = "Healing potions", mana = "Mana potions" }, ns.Potions.NAMES)
        assert.is_true(ns.Potions.Offered("healing", "WARRIOR"))
        assert.is_false(ns.Potions.Offered("mana", "WARRIOR"))
        assert.is_false(ns.Potions.Offered("mana", "ROGUE"))
        assert.is_true(ns.Potions.Offered("mana", nil))
        assert.is_false(ns.Potions.Offered("elixirs", "PALADIN"))
        assert.equal(ns.Potions.HEALING, ns.Paybacks.HEALING)
        assert.equal(ns.Potions.MANA, ns.Paybacks.MANA)
        assert.equal(ns.Potions.NO_MANA, ns.Paybacks.NO_MANA)
    end)

    it("without a binding nothing changes: the priced potions to the auction house, the unpriced one waits on the bank alt", function()
        local result = ns.Bags.Evaluate()
        local gm = find(result.mail, GREATER_MANA).result
        assert.is_nil(gm.to)
        assert.equal("ah", gm.route)
        assert.equal("noprice", find(result.mail, LESSER_HEALING).result.route)
    end)

    it("each takes its own kind like a profession's materials: whatever the price, under its cap (2A)", function()
        local healing, route = bind("PALADIN")
        assert.equal(HEALING_KEY, healing.key)
        assert.equal(MANA_KEY, route.key)
        assert.equal("healing", healing.potions)
        assert.equal("mana", route.potions)
        assert.equal("PALADIN", route.toClass)
        assert.equal(ns.Routes.DEFAULT_CAP, route.cap)
        assert.equal("Healing potions to Bob Surname", ns.Routes.Describe(healing))
        assert.equal("Mana potions to Bob Surname", ns.Routes.Describe(route))
        assert.equal(2, ns.Routes.Count(), "two bindings")
        local result = ns.Bags.Evaluate()
        local gm = find(result.mail, GREATER_MANA).result
        assert.equal(BOB, gm.to, "the case that raised it: Greater Mana Potion x2 at 6s each")
        assert.equal("Mana potions go to Bob Surname", gm.reason)
        assert.equal("friend", gm.route)
        assert.equal(route.key, gm.key)
        assert.equal("Mana potions", gm.what)
        assert.is_nil(gm.guild, "never counted for a guild")
        assert.equal(BOB, find(result.mail, MANA).result.to)
        local gh = find(result.mail, GREATER_HEALING).result
        assert.equal(BOB, gh.to, "unlocked, it goes too")
        assert.equal(healing.key, gh.key)
        assert.equal("Healing potions", gh.what)
        assert.equal("Healing potions go to Bob Surname", gh.reason)
        assert.equal(BOB, find(result.mail, LESSER_HEALING).result.to, "no auction price: still the player's")
        -- nothing else: food, an elixir, a herb (an Alchemy binding's), ore
        for _, id in ipairs({ CHOWDER, ELIXIR, HERB, ORE }) do
            assert.is_nil(find(result.mail, id).result.to, "item " .. id .. " is no potion")
        end
        -- a stale price: still to the player
        Auctionator.API.v1.GetAuctionAgeByItemLink = function() return 30 end
        assert.equal(BOB, to(GREATER_MANA))
        Auctionator.API.v1.GetAuctionAgeByItemLink = function() return 0 end
        -- one a vendor beats: still to the player (a binding's materials aren't priced first)
        prices[GM_LINK] = 121
        assert.equal(BOB, to(GREATER_MANA))
        -- at the cap the normal rule applies
        prices[GM_LINK] = 1000
        local capped = find(ns.Bags.Evaluate().mail, GREATER_MANA).result
        assert.is_nil(capped.to)
        assert.equal(route.key, capped.capped.key)
        -- and the cap steps like any binding's
        ns.Routes.StepCap(route.key, 1)
        assert.equal(BOB, to(GREATER_MANA), "under 25s now")
        -- without a price source: the white potions still go to the player
        _G.Auctionator = nil
        assert.equal(BOB, to(GREATER_MANA))
        assert.equal(BOB, to(LESSER_HEALING))
        assert.equal(BANK_ALT, to(ORE))
    end)

    it("healing potions to one player, mana potions to another (operator, 2026-12-04)", function()
        assert(ns.Routes.Add(BOB, ns.Routes.POTIONS.healing, { class = "WARRIOR" }))
        local result = ns.Bags.Evaluate()
        assert.equal(BOB, find(result.mail, GREATER_HEALING).result.to)
        assert.equal(BOB, find(result.mail, LESSER_HEALING).result.to)
        assert.is_nil(find(result.mail, GREATER_MANA).result.to, "a Healing potions binding leaves the mana potions alone")
        assert.equal("ah", find(result.mail, GREATER_MANA).result.route)
        assert.same({}, find(result.mail, GREATER_MANA).choices or {}, "and no pick sends one to Bob")
        local mana = assert(ns.Routes.Add(CAROL, ns.Routes.POTIONS.mana, { class = "PRIEST" }))
        assert.equal("potions:mana|carol healer", mana.key)
        result = ns.Bags.Evaluate()
        assert.equal(CAROL, find(result.mail, GREATER_MANA).result.to)
        assert.equal(CAROL, find(result.mail, MANA).result.to)
        assert.equal(BOB, find(result.mail, GREATER_HEALING).result.to, "the healing potions still go to Bob")
        assert.equal(1, #find(result.mail, GREATER_MANA).choices, "a mana potion's row offers Carol only")
        assert.equal(mana.key, find(result.mail, GREATER_MANA).choices[1].key)
        assert.equal(HEALING_KEY, find(result.mail, GREATER_HEALING).choices[1].key)
        ns.Routes.Pick(GM_LINK, HEALING_KEY)
        assert.equal(CAROL, to(GREATER_MANA), "a stale pick of the healing binding moves no mana potion")
        ns.Routes.ClearPicks()
        -- each has its own cap and its own Remove
        prices[GM_LINK] = 1500
        ns.Routes.StepCap(HEALING_KEY, 1)
        assert.is_nil(find(ns.Bags.Evaluate().mail, GREATER_MANA).result.to, "over the mana binding's cap: the normal rule")
        prices[GM_LINK] = 600
        assert.is_true(ns.Routes.Remove(mana.key))
        assert.equal(BANK_ALT, to(GREATER_MANA))
        assert.equal(BOB, to(GREATER_HEALING), "removing one leaves the other")
        -- the same kind twice for one player isn't made; the other kind is
        assert.same({ nil, "already bound" }, { ns.Routes.Add(BOB, ns.Routes.POTIONS.healing) })
        assert(ns.Routes.Add(BOB, ns.Routes.POTIONS.mana))
    end)

    it("a warrior or a rogue gets no mana potions: no binding is made, those follow the normal rule (1A)", function()
        bind("WARRIOR")
        assert.same({ nil, "a warrior has no mana" }, { ns.Routes.Add(BOB, ns.Routes.POTIONS.mana, { class = "WARRIOR" }) })
        assert.same({ nil, "a rogue has no mana" }, { ns.Routes.Add(BOB, ns.Routes.POTIONS.mana, { class = "Rogue" }) })
        assert.equal(1, ns.Routes.Count())
        local result = ns.Bags.Evaluate()
        assert.is_nil(find(result.mail, GREATER_MANA).result.to, "a warrior has no mana")
        assert.equal("ah", find(result.mail, GREATER_MANA).result.route)
        assert.is_nil(find(result.mail, MANA).result.to)
        assert.equal(BOB, find(result.mail, GREATER_HEALING).result.to)
        assert.same({}, find(result.mail, GREATER_MANA).choices or {}, "and no pick sends one")
        unbind()
        bind("ROGUE")
        assert.equal(BANK_ALT, to(MANA))
        assert.equal(BOB, to(LESSER_HEALING))
        -- a Mana potions record saved for a warrior anyway (a hand-edited file): it takes nothing
        local list = ns.Util.Store(MailworthyDB, "routes", (ns.Util.RealmKey()))
        list[#list + 1] = { to = BOB, potions = "mana", toClass = "WARRIOR", cap = 1000, at = 1 }
        assert.equal(2, ns.Routes.Count())
        assert.equal(BANK_ALT, to(MANA))
        assert.same({}, find(ns.Bags.Evaluate().mail, MANA).choices or {})
        table.remove(list)
        unbind()
        bind(nil)
        assert.equal(BOB, to(MANA), "a class not known when bound: every potion goes")
        unbind()
        assert(ns.Routes.Add(BOB, ns.Routes.POTIONS.healing, { class = "Warrior" }))
        assert.equal("WARRIOR", ns.Routes.Get(HEALING_KEY).toClass, "the class's name is read too")
    end)

    it("never past a hard keep, a failed price call or a bank pin", function()
        bind("PALADIN")
        ns.Locks.ToggleItem(GREATER_HEALING, GH_LINK, "spec") -- the tester's six: locked
        local locked = find(ns.Bags.Evaluate().keep, GREATER_HEALING)
        assert.equal("locked", locked.result.reason)
        assert.same({}, locked.choices or {}, "no pick moves a locked potion")
        ns.Routes.Pick(GH_LINK, HEALING_KEY)
        assert.is_nil(find(ns.Bags.Evaluate().mail, GREATER_HEALING), "a stale pick neither")
        ns.Routes.ClearPicks()
        ns.Locks.ToggleItem(GREATER_HEALING, GH_LINK, "spec")
        ns.Pins.Set(GREATER_MANA, GM_LINK, ns.Pins.BANK, "spec")
        local pinned = find(ns.Bags.Evaluate().mail, GREATER_MANA).result
        assert.is_nil(pinned.to, "pinned: the bank alt, not the player")
        assert.is_true(pinned.pinned)
        ns.Pins.Set(GREATER_MANA, GM_LINK, nil, "spec")
        Auctionator.API.v1.GetAuctionPriceByItemLink = function(_, l)
            if l == GM_LINK then error("boom") end
            return prices[l]
        end
        local failed = find(ns.Bags.Evaluate().keep, GREATER_MANA)
        assert.is_true(failed.result.failed)
        assert.same({}, failed.choices or {})
        -- soulbound, in use, a quest's: the game's own keeps
        Auctionator.API.v1.GetAuctionPriceByItemLink = function(_, l) return prices[l] end
        WowStub.state.bags[0][2].isBound = true
        assert.equal("soulbound", find(ns.Bags.Evaluate().unmailable, MANA).result.reason)
        WowStub.state.bags[0][2].isBound = false
        WowStub.state.bags[0][2].isLocked = true
        assert.equal("in use", find(ns.Bags.Evaluate().keep, MANA).result.reason)
        WowStub.state.bags[0][2].isLocked = false
        assert.equal(BOB, to(MANA), "back to the binding once the game lets go of it")
        WowStub.state.quests = { { title = "Thirsty Work", objectives = { { text = "Mana Potion: 2/2", type = "item" } } } }
        ns.Fire("QUEST_LOG_UPDATE")
        local quest = find(ns.Bags.Evaluate().keep, MANA)
        assert.equal("a quest needs it", quest.result.reason)
        assert.same({}, quest.choices or {})
    end)

    it("a record is a potions binding only with `potions` a kind and no profession or class (Codex review)", function()
        local list = ns.Util.Store(MailworthyDB, "routes", (ns.Util.RealmKey()))
        -- an Alchemy binding with a stray field: still Alchemy's, and takes no potion
        list[#list + 1] = { to = BOB, profession = 171, potions = "yes", cap = 1000, at = 1 }
        list[#list + 1] = { to = "Ann Other", profession = 171, potions = "healing", cap = 1000, at = 1 }
        list[#list + 1] = { to = "Mage Friend", class = "MAGE", potions = "mana", cap = 1000, at = 1 }
        list[#list + 1] = { to = "No Kind", potions = "elixirs", cap = 1000, at = 1 } -- no such kind: no binding
        list[#list + 1] = { to = "Old Both", potions = true, cap = 1000, at = 1 } -- after login: no binding (the split is at login)
        assert.equal(3, ns.Routes.Count())
        for _, r in ipairs(ns.Routes.List()) do
            assert.is_false(ns.Routes.IsPotions(r), r.key)
            assert.is_nil(ns.Routes.PotionsKind(r), r.key)
            assert.is_nil(ns.Routes.What(r):find("otions", 1, true), ns.Routes.What(r))
        end
        assert.same({ "171|bob surname", "171|ann other", "class:MAGE|mage friend" },
            { ns.Routes.List()[1].key, ns.Routes.List()[2].key, ns.Routes.List()[3].key })
        local result = ns.Bags.Evaluate()
        assert.is_nil(find(result.mail, GREATER_MANA).result.to, "no potion goes on a malformed record")
        assert.is_nil(find(result.mail, LESSER_HEALING).result.to)
        assert.equal(BOB, find(result.mail, HERB).result.to, "the Alchemy binding still takes its herb")
        assert.is_false(ns.Routes.IsPotions(nil))
        assert.is_false(ns.Routes.IsPotions({ to = BOB, potions = 1 }))
        assert.is_false(ns.Routes.IsPotions({ to = BOB, potions = true }), "the old both-kinds record")
        assert.is_true(ns.Routes.IsPotions({ to = BOB, potions = "healing" }))
        assert.equal("mana", ns.Routes.PotionsKind({ to = BOB, potions = "mana" }))
        assert.equal("healing", ns.Routes.PotionsWhat(ns.Routes.POTIONS.healing))
        assert.equal("mana", ns.Routes.PotionsWhat("potions:mana"))
        assert.is_nil(ns.Routes.PotionsWhat("potions"), "the old name makes nothing")
        assert.same({ nil, "not a crafting profession or a class" }, { ns.Routes.Add(BOB, "potions") })
    end)

    it("a Potions binding saved by 0.51 or 0.52 becomes the two at login (operator, 2026-12-04: split it in two)", function()
        local account = ns.Util.Store(MailworthyDB, "routes", (ns.Util.RealmKey()))
        account[1] = { to = "Herb Friend", profession = 171, cap = 1000, at = 1 }
        account[2] = { to = BOB, potions = true, toClass = "PALADIN", cap = 2500, at = 7 }
        account[3] = { to = "War Friend", potions = true, toClass = "WARRIOR", cap = 500, at = 8 }
        account[4] = { to = "Ore Friend", profession = 164, cap = 1000, at = 2 }
        MailworthyDB.routes["Other Realm|Horde"] = { { to = "Far Away", potions = true, at = 3 } } -- no class, no cap
        MailworthyCharDB.routes = { { to = CAROL, potions = true, toClass = "PRIEST", cap = 1000, at = 9 } }
        assert.equal(2, ns.Routes.Count(), "before login: the old records are no bindings")
        assert.equal(4, ns.Routes.MigratePotions())
        local keys = {}
        for i, r in ipairs(account) do keys[i] = ns.Routes.KeyOf(r) end
        assert.same({ "171|herb friend", HEALING_KEY, MANA_KEY, "potions:healing|war friend", "164|ore friend" }, keys,
            "where it was in the list; a warrior's: healing only")
        assert.same({ to = BOB, potions = "healing", toClass = "PALADIN", cap = 2500, at = 7 }, account[2])
        assert.same({ to = BOB, potions = "mana", toClass = "PALADIN", cap = 2500, at = 7 }, account[3])
        assert.same({ { to = "Far Away", potions = "healing", at = 3 }, { to = "Far Away", potions = "mana", at = 3 } },
            MailworthyDB.routes["Other Realm|Horde"], "every realm's list; no cap stays no cap")
        assert.same({ { to = CAROL, potions = "healing", toClass = "PRIEST", cap = 1000, at = 9 },
            { to = CAROL, potions = "mana", toClass = "PRIEST", cap = 1000, at = 9 } }, MailworthyCharDB.routes)
        assert.equal(0, ns.Routes.MigratePotions(), "once")
        -- the same potions to the same players as before: this character's binding first
        local result = ns.Bags.Evaluate()
        assert.equal(CAROL, find(result.mail, GREATER_MANA).result.to)
        assert.equal(CAROL, find(result.mail, GREATER_HEALING).result.to)
        assert.equal("Healing potions to Carol Healer", ns.Routes.Describe(ns.Routes.List()[1]))
        assert.equal("Mana potions to Carol Healer", ns.Routes.Describe(ns.Routes.List()[2]))
        ns.Routes.Remove("potions:mana|carol healer")
        assert.equal(BOB, to(GREATER_MANA), "then the account's, each removable on its own")
        assert.equal(CAROL, to(GREATER_HEALING))
        -- at login, by itself
        account[#account + 1] = { to = "Late Friend", potions = true, toClass = "ROGUE", cap = 1000, at = 4 }
        ns.Fire("PLAYER_LOGIN")
        assert.equal("healing", account[#account].potions)
        assert.equal("Late Friend", account[#account].to)
    end)

    it("the split never makes a binding twice, drops nothing over the limit and leaves other records alone", function()
        local list = {
            { to = BOB, potions = "healing", toClass = "PALADIN", cap = 5000, at = 1 }, -- made by this build already
            { to = BOB, potions = true, toClass = "PALADIN", cap = 1000, at = 2 },
            { to = BOB, potions = true, toClass = "PALADIN", cap = 1000, at = 3 }, -- the same binding twice
            { to = "Ann Other", profession = 171, potions = true, cap = 1000, at = 4 }, -- Alchemy's, as before
            { potions = true }, -- no player: nothing
            "junk",
        }
        assert.equal(2, ns.Routes.SplitPotions(list))
        assert.same({
            { to = BOB, potions = "healing", toClass = "PALADIN", cap = 5000, at = 1 },
            { to = BOB, potions = "mana", toClass = "PALADIN", cap = 1000, at = 2 },
            { to = "Ann Other", profession = 171, potions = true, cap = 1000, at = 4 },
            { potions = true },
            "junk",
        }, list)
        assert.equal(0, ns.Routes.SplitPotions(nil))
        -- a full list of twelve Potions bindings: twenty-four after, none lost, and no more can be added
        local full = ns.Util.Store(MailworthyDB, "routes", (ns.Util.RealmKey()))
        for i = 1, ns.Routes.MAX do full[i] = { to = "Friend " .. string.char(64 + i), potions = true, cap = 1000, at = i } end
        assert.equal(ns.Routes.MAX, ns.Routes.MigratePotions())
        assert.equal(2 * ns.Routes.MAX, ns.Routes.Count())
        assert.same({ nil, "too many bindings" }, { ns.Routes.Add("One More", 171) })
        assert.equal("Friend A", to(GREATER_MANA), "the first still gets them")
    end)

    it("two Mana potions bindings, one naming this character: the bindings' usual order decides (Codex review)", function()
        -- for all my characters: mana potions to this one; made first, it applies here: they stay
        assert(ns.Routes.Add(ns.PlayerName(), ns.Routes.POTIONS.mana))
        bind("PALADIN")
        local result = ns.Bags.Evaluate()
        local kept = find(result.keep, GREATER_MANA)
        assert.equal("Mana potions are for this character", kept.result.reason)
        assert.same({}, kept.choices or {}, "and no pick sends them to Bob")
        assert.equal(BOB, find(result.mail, GREATER_HEALING).result.to, "the healing potions aren't this character's: Bob")
        ns.Routes.Pick(GM_LINK, MANA_KEY)
        assert.is_nil(find(ns.Bags.Evaluate().mail, GREATER_MANA), "a stale pick neither")
        ns.Routes.ClearPicks()
        -- this character's own binding comes first, as for any binding: Bob's, set to This character
        assert.is_true(ns.Routes.SetScope(MANA_KEY, "character"))
        local sent = find(ns.Bags.Evaluate().mail, GREATER_MANA).result
        assert.equal(BOB, sent.to, "this character's own binding wins, and Bob is who the preview shows")
        assert.equal(MANA_KEY, sent.key)
    end)

    -- Rule changed on purpose (operator, 2026-12-06: "the same logic should apply for health and mana potions",
    -- pick "Me first"; it replaces pick 3A, "nothing keeps a potion for this character but the lock"): the
    -- best potion of each kind this character can use stays before a binding; the lower ones go as before.
    it("me first: the best potion this character can use stays before a binding; the row's switch still sends it", function()
        WowStub.state.class = { "Mage", "MAGE", 8 }
        WowStub.state.level = 35
        WowStub.state.professions = { { index = 1, name = "Alchemy", rank = 200, maxRank = 225, skillLine = 171 } }
        local healing, route = bind("PALADIN")
        local result = ns.Bags.Evaluate()
        local gm = find(result.keep, GREATER_MANA)
        assert.equal("the best mana potion you can use (level 35)", gm.result.reason)
        assert.equal("the best healing potion you can use (level 35)", find(result.keep, GREATER_HEALING).result.reason)
        assert.equal(BOB, find(result.mail, MANA).result.to, "the lower mana potion: the binding's player, as before")
        assert.equal(BOB, find(result.mail, LESSER_HEALING).result.to, "the lower healing potion, unpriced: the same")
        -- the row's switch sends the best one for the visit ("my click wins")
        assert.equal(route.key, gm.choices[1].key)
        assert.equal("Friend", ns.Routes.PickLabel(route.key, gm.choices))
        ns.Routes.Pick(gm.link, route.key)
        assert.equal(BOB, to(GREATER_MANA))
        ns.Fire("MAIL_CLOSED")
        assert.is_nil(to(GREATER_MANA), "the next visit: it stays again")
        assert.equal(healing.key, find(ns.Bags.Evaluate().keep, GREATER_HEALING).choices[1].key)
    end)

    it("with the keep switched off nothing keeps a potion but the lock; the row's Me puts one back on its own rule (3A)", function()
        WowStub.state.class = { "Mage", "MAGE", 8 }
        WowStub.state.level = 35
        WowStub.state.professions = { { index = 1, name = "Alchemy", rank = 200, maxRank = 225, skillLine = 171 } }
        ns.Config.Set("keepBest", false)
        local _, route = bind("PALADIN")
        local gm = find(ns.Bags.Evaluate().mail, GREATER_MANA)
        assert.equal(BOB, gm.result.to, "a mage of its level, an alchemist: it still goes")
        assert.equal(route.key, gm.choices[1].key)
        assert.equal("Friend", ns.Routes.PickLabel(route.key, gm.choices))
        ns.Routes.Pick(gm.link, ns.Routes.MINE)
        local mine = find(ns.Bags.Evaluate().mail, GREATER_MANA).result
        assert.is_nil(mine.to, "Me: its own rule this visit")
        assert.equal("ah", mine.route)
        ns.Fire("MAIL_CLOSED")
        assert.equal(BOB, to(GREATER_MANA), "the next visit: the binding again")
        -- a pick sends one past the cap ("my click wins")
        prices[GM_LINK] = 5000
        gm = find(ns.Bags.Evaluate().mail, GREATER_MANA)
        assert.is_nil(gm.result.to)
        ns.Routes.Pick(gm.link, route.key)
        assert.equal(BOB, to(GREATER_MANA))
    end)

    it("the mail goes to the player named, never to another of their characters; Skip once and Remove work", function()
        local healing, route = bind("PALADIN")
        -- Bob's Mailworthy says his alt is the alchemist: a profession binding would follow it there
        ns.Fire("CHAT_MSG_ADDON", "Mailworthy", "H2|165|Alice Alt=171", "GUILD", BOB)
        assert.same({ BOB, false }, { ns.Routes.Recipient(route) })
        assert.same({ BOB, false }, { ns.Routes.Recipient(healing) })
        assert.is_nil(ns.Routes.Skill(route))
        assert.is_nil(ns.Routes.Skill(healing))
        assert.equal(BOB, to(GREATER_MANA))
        ns.Routes.SkipOnce(route.key)
        assert.equal(BANK_ALT, to(GREATER_MANA), "skipped this visit: the normal rule")
        assert.equal(BOB, to(GREATER_HEALING), "skipping one leaves the other")
        ns.Fire("MAIL_CLOSED")
        assert.equal(BOB, to(GREATER_MANA))
        assert.same({ nil, "already bound" }, { ns.Routes.Add(BOB, ns.Routes.POTIONS.mana) })
        assert.is_true(ns.Routes.SetScope(route.key, "character"))
        assert.equal("mana", MailworthyCharDB.routes[1].potions)
        assert.equal(BOB, to(GREATER_MANA))
        local report = table.concat(ns.Routes.ReportLines(), "\n")
        assert.truthy(report:find("binding: Mana potions to Bob Surname (this character, to my alt at 10s each or more", 1, true), report)
        assert.truthy(report:find("binding: Healing potions to Bob Surname (all my characters", 1, true), report)
        assert.is_true(ns.Routes.Remove(route.key))
        assert.equal(BANK_ALT, to(GREATER_MANA))
    end)

    it("two bindings: this character's wins, and an Alchemy binding still gets only its herbs", function()
        bind("PALADIN")
        assert(ns.Routes.Add("Ann Other", ns.Routes.POTIONS.mana, { scope = "character" }))
        assert(ns.Routes.Add("Herb Friend", 171))
        local result = ns.Bags.Evaluate()
        assert.equal("Ann Other", find(result.mail, GREATER_MANA).result.to)
        assert.equal("Herb Friend", find(result.mail, HERB).result.to)
        assert.equal(2, #find(result.mail, GREATER_MANA).choices, "the row can pick either player")
        assert.equal(BOB, find(result.mail, GREATER_HEALING).result.to, "Ann has no Healing potions binding")
        assert.equal(1, #find(result.mail, GREATER_HEALING).choices)
    end)

    it("a binding naming this character: its potions stay, no pick moves them; its other characters mail them here", function()
        WowStub.state.class = { "Warrior", "WARRIOR", 1 }
        local route = assert(ns.Routes.Add(ns.PlayerName(), ns.Routes.POTIONS.healing))
        assert.equal("WARRIOR", route.toClass, "this character's own class")
        assert.same({ nil, "a warrior has no mana" }, { ns.Routes.Add(ns.PlayerName(), ns.Routes.POTIONS.mana) },
            "this warrior: no Mana potions binding to itself")
        assert(ns.Routes.Add(BOB, ns.Routes.POTIONS.healing, { class = "PALADIN", scope = "character" }))
        ns.Routes.Remove(HEALING_KEY)
        local result = ns.Bags.Evaluate()
        local gh = find(result.keep, GREATER_HEALING)
        assert.equal("Healing potions are for this character", gh.result.reason)
        assert.same({}, gh.choices or {})
        assert.equal("ah", find(result.mail, GREATER_MANA).result.route, "a Healing potions binding leaves the mana potions alone")
        -- one saved on another character for this one
        ns.Routes.Remove(route.key)
        local list = ns.Util.Store(MailworthyDB, "routes", (ns.Util.RealmKey()))
        list[#list + 1] = { to = ns.PlayerName(), potions = "mana", cap = 1000, at = 1 }
        list[#list + 1] = { to = BOB, potions = "yes", cap = 1000, at = 1 } -- not a binding: `potions` must be a kind
        assert.equal(1, ns.Routes.Count())
        result = ns.Bags.Evaluate()
        assert.equal("Mana potions are for this character", find(result.keep, GREATER_MANA).result.reason)
        assert.is_nil(find(result.mail, GREATER_HEALING).result.to, "and the healing potions follow the normal rule")
    end)

    -- Rule changed on purpose (operator, 2026-12-10: "the health/mana pots dont have guild equivalents"):
    -- before, "never a guild rule" (4A): the guild editor had no potions row and no member could draft one.
    -- A guild's potions rule travels in its own message (spec/guild_consumables_spec.lua), never in the
    -- template's, and still only a guild master or an officer makes one.
    it("never a suggested binding (4A); a guild rule only in its own message, only by the guild master or an officer", function()
        for _, what in pairs(ns.Routes.POTIONS) do
            assert.same({ nil, "not a crafting profession" }, { ns.Routes.AddTemp(BOB, what, "visit") })
            assert.is_nil(ns.Guild.DraftAdd(BOB, what), "not in a guild")
        end
        assert.is_nil(ns.Guild.DecodePart("100|Guild Master|1/1|potions:mana=Bob Surname:1000"), "no such rule in the template's message")
        assert.is_nil(ns.Guild.DecodePart("100|Guild Master|1/1|potions=Bob Surname:1000"), "no such rule in the template's message")
        WowStub.state.guild = { clubId = 7, name = "Bank Of Azeroth", members = {
            { name = "Guild Master", rank = 0, online = true }, { name = BOB, rank = 3, online = true } } }
        for _, what in pairs(ns.Routes.POTIONS) do assert.is_nil(ns.Guild.DraftAdd(BOB, what), "a plain member can't") end
        local kinds = {}
        for _, o in ipairs(ns.RoutesUI.Options({ name = BOB, class = "PALADIN", professions = {} }, true)) do
            if o.potions then kinds[#kinds + 1] = o.potions end
        end
        assert.same({ "healing", "mana" }, kinds, "the guild editor has a row for each kind")
        for _, o in ipairs(ns.RoutesUI.Options({ name = BOB, class = "ROGUE", professions = {} }, true)) do
            assert.is_true(o.potions ~= "mana", "no Mana potions row for a rogue, in the guild editor neither")
        end
        -- a personal potions binding leaves every guild rule in force
        for _, m in ipairs(ns.Guild.Encode(WowStub.state.serverTime - 60, "Guild Master", { { profession = 171, to = BOB } })) do
            ns.Fire("CHAT_MSG_ADDON", "Mailworthy", m, "GUILD", BOB)
        end
        ns.Guild.SetUse(true)
        assert(ns.Routes.Add("Ann Other", ns.Routes.POTIONS.mana))
        local result = ns.Bags.Evaluate()
        assert.equal(BOB, find(result.mail, HERB).result.to, "the guild's Alchemy rule still takes the herb")
        assert.equal("Ann Other", find(result.mail, GREATER_MANA).result.to)
        assert.same({}, ns.Routes.Suggestions(result, BANK_ALT), "and potions are never suggested")
    end)

    it("the friends window: a row for each kind under the class row; no Mana potions row for a warrior (5A, 2026-12-04)", function()
        local options = ns.RoutesUI.Options({ name = BOB, class = "PALADIN", professions = {} })
        assert.equal("Paladin items (reagents, and what only a paladin can use)", options[1].text)
        assert.equal("Healing potions", options[2].text)
        assert.equal("healing", options[2].potions)
        assert.equal("Mana potions", options[3].text)
        assert.equal("mana", options[3].potions)
        assert.is_true(options[4].food, "then the Food row (Food.lua, 2026-12-09)")
        assert.equal("Alchemy (herbs, recipes)", options[5].text)
        assert.equal(12, #options)
        assert.equal(ns.RoutesUI.PROFESSION_ROWS, #options, "a row for each")
        options = ns.RoutesUI.Options({ name = BOB, class = "WARRIOR", professions = {} })
        assert.equal("Healing potions", options[2].text)
        assert.is_true(options[3].food, "a warrior: no Mana potions row")
        assert.equal("Alchemy (herbs, recipes)", options[4].text)
        assert.equal(11, #options)
        options = ns.RoutesUI.Options({ name = BOB, class = "ROGUE", professions = {} })
        assert.is_true(options[3].food, "a rogue neither")
        options = ns.RoutesUI.Options({ name = BOB, professions = {} })
        assert.equal("Healing potions", options[1].text, "class unknown: first, and both")
        assert.equal("Mana potions", options[2].text)
        for _, o in ipairs(options) do
            assert.is_nil(o.text:find("Potions (", 1, true), "the one row for both is gone")
        end
        WowStub.state.guild = { clubId = 3, members = {
            { name = BOB, level = 30, online = true, classID = 1, professions = { 333 } },
            { name = CAROL, level = 30, online = true, classID = 5, professions = {} } } }
        ns.RoutesUI.Show()
        _G.MailworthyFriendsAdd:Click()
        _G.MailworthyFriendsPick2:Click() -- 1 is you
        assert.equal(BOB, ns.RoutesUI.Picked().name)
        assert.equal("Healing potions", _G.MailworthyFriendsProfession2:GetText())
        assert.equal("Alchemy (herbs, recipes)", _G.MailworthyFriendsProfession4:GetText(),
            "Bob is a warrior: no Mana potions row (the Food row is the third, 2026-12-09)")
        assert.is_false(_G.MailworthyFriendsProfession12:IsShown())
        assert.is_false(ns.Widgets.IsToggled(_G.MailworthyFriendsProfession2), "not a suggestion: no green fill")
        _G.MailworthyFriendsProfession2:Click()
        local r = ns.Routes.List()[1]
        assert.equal("healing", r.potions)
        assert.equal(BOB, r.to)
        assert.equal("WARRIOR", r.toClass)
        assert.equal("list", ns.RoutesUI.View())
        assert.truthy(table.concat(WowStub.printed, "\n"):find(
            "Healing potions now go to Bob Surname. Remove it any time", 1, true),
            table.concat(WowStub.printed, "\n"))
        assert.truthy(_G.MailworthyFriendsRemove1:IsShown())
        assert.is_false(_G.MailworthyFriendsGear1:IsShown(), "no Gear switch")
        -- the priest: both rows, each its own binding
        _G.MailworthyFriendsAdd:Click()
        _G.MailworthyFriendsPick3:Click()
        assert.equal(CAROL, ns.RoutesUI.Picked().name)
        assert.equal("Healing potions", _G.MailworthyFriendsProfession2:GetText())
        assert.equal("Mana potions", _G.MailworthyFriendsProfession3:GetText())
        assert.is_true(_G.MailworthyFriendsProfession12:IsShown(), "twelve rows: class, two potions, Food, eight professions")
        _G.MailworthyFriendsProfession3:Click()
        assert.truthy(table.concat(WowStub.printed, "\n"):find("Mana potions now go to Carol Healer. Remove it any time", 1, true))
        assert.equal(2, ns.Routes.Count())
        assert.equal(CAROL, to(GREATER_MANA))
        assert.equal(BOB, to(GREATER_HEALING))
        -- the same row again: it says Bound, and one press neither binds nor removes (operator, 2026-12-11,
        -- pick "Bound, remove there"; before: "Not bound: already bound.", a dead end)
        _G.MailworthyFriendsAdd:Click()
        _G.MailworthyFriendsPick3:Click()
        assert.equal("Mana potions: Bound", _G.MailworthyFriendsProfession3:GetText())
        _G.MailworthyFriendsProfession3:Click()
        assert.equal("Sure?", _G.MailworthyFriendsProfession3:GetText())
        assert.is_nil(ns.RoutesUI.HintLabel():GetText():find("Not bound", 1, true))
        assert.equal(2, ns.Routes.Count())
        _G.MailworthyFriendsBack:Click()
        _G.MailworthyFriendsBack:Click()
        -- you first: a binding to yourself, your other characters mail them here
        _G.MailworthyFriendsAdd:Click()
        _G.MailworthyFriendsPick1:Click()
        assert.equal("Healing potions", _G.MailworthyFriendsProfession1:GetText(), "this paladin")
        assert.equal("Mana potions", _G.MailworthyFriendsProfession2:GetText())
        _G.MailworthyFriendsProfession2:Click()
        assert.truthy(table.concat(WowStub.printed, "\n"):find(
            "Mana potions now stay with you: your other characters mail them here", 1, true))
    end)

    -- The operator's screenshot, 2026-12-11: Healing and Mana potions bound to a paladin in an earlier build;
    -- step 2 showed both rows like any other, and a press said "Not bound: already bound." Pick: "Bound,
    -- remove there".
    describe("a row already bound, on step 2", function()
        local PALADIN = "Bambolina Bunny"
        local HKEY, MKEY = "potions:healing|bambolina bunny", "potions:mana|bambolina bunny"
        local function step2()
            ns.RoutesUI.Show()
            _G.MailworthyFriendsAdd:Click()
            _G.MailworthyFriendsPick2:Click() -- 1 is you
            assert.equal(PALADIN, ns.RoutesUI.Picked().name)
        end
        local function lit(name) return ns.Widgets.IsToggled(_G[name]) end

        before_each(function()
            WowStub.state.guild = { clubId = 3, members = {
                { name = PALADIN, level = 30, online = true, classID = 2, professions = { 171 } } } }
            -- as the earlier build saved them, among others
            assert(ns.Routes.Add("Rok Androot", 165))
            assert(ns.Routes.Add(PALADIN, ns.Routes.POTIONS.healing, { class = "PALADIN" }))
            assert(ns.Routes.Add(PALADIN, ns.Routes.POTIONS.mana, { class = "PALADIN" }))
        end)

        it("reads Bound, lit; two presses remove it there, and the row binds again", function()
            step2()
            assert.truthy(_G.MailworthyFriendsProfession1:GetText():find("^Paladin items %("), "not bound: as before")
            assert.equal("Healing potions: Bound", _G.MailworthyFriendsProfession2:GetText())
            assert.equal("Mana potions: Bound", _G.MailworthyFriendsProfession3:GetText())
            assert.is_true(lit("MailworthyFriendsProfession2"))
            assert.is_true(lit("MailworthyFriendsProfession3"))
            assert.is_true(lit("MailworthyFriendsProfession5"), "Alchemy, theirs: lit as before")
            assert.equal("Alchemy (herbs, recipes)", _G.MailworthyFriendsProfession5:GetText())
            assert.is_false(lit("MailworthyFriendsProfession6"))
            _G.MailworthyFriendsProfession2:Click()
            assert.equal("Sure?", _G.MailworthyFriendsProfession2:GetText())
            assert.equal("Press again to remove this binding.", ns.RoutesUI.HintLabel():GetText())
            assert.truthy(ns.Routes.Get(HKEY), "one press removes nothing")
            _G.MailworthyFriendsProfession2:Click()
            assert.is_nil(ns.Routes.Get(HKEY))
            assert.truthy(ns.Routes.Get(MKEY), "only the one pressed")
            assert.equal(2, ns.Routes.Count())
            assert.equal("Binding removed.", ns.RoutesUI.HintLabel():GetText())
            assert.equal("add", ns.RoutesUI.View(), "still on step 2")
            assert.equal(PALADIN, ns.RoutesUI.Picked().name)
            assert.equal("Healing potions", _G.MailworthyFriendsProfession2:GetText())
            assert.is_false(lit("MailworthyFriendsProfession2"))
            assert.equal("Mana potions: Bound", _G.MailworthyFriendsProfession3:GetText())
            _G.MailworthyFriendsProfession2:Click() -- one press binds, as before
            assert.truthy(ns.Routes.Get(HKEY))
            assert.equal("list", ns.RoutesUI.View())
        end)

        it("a profession, a class and a kind of eater say Bound too; a guild rule's rows never do", function()
            assert(ns.Routes.Add(PALADIN, 171))
            assert(ns.Routes.Add(PALADIN, "PALADIN"))
            assert(ns.Routes.Add(PALADIN, ns.Routes.FOOD.tank, { class = "PALADIN" }))
            step2()
            assert.equal("Paladin items: Bound", _G.MailworthyFriendsProfession1:GetText())
            assert.equal("Alchemy materials: Bound", _G.MailworthyFriendsProfession5:GetText())
            assert.equal("Food (the buffed food they eat: pick which next)", _G.MailworthyFriendsProfession4:GetText())
            _G.MailworthyFriendsProfession4:Click()
            assert.equal("Tank food: Bound", _G.MailworthyFriendsProfession1:GetText())
            assert.is_true(lit("MailworthyFriendsProfession1"))
            _G.MailworthyFriendsProfession1:Click()
            _G.MailworthyFriendsProfession1:Click()
            assert.is_nil(ns.Routes.Get(ns.Routes.Key(ns.Routes.FOOD.tank, PALADIN)))
            assert.equal("Tank food (Stamina and Armor food)", _G.MailworthyFriendsProfession1:GetText())
            for _, o in ipairs(ns.RoutesUI.Options({ name = PALADIN, class = "PALADIN", professions = {} }, true)) do
                assert.is_nil(o.bound, "a guild rule is the draft's, not the player's binding")
                assert.is_nil(o.text:find("Bound", 1, true))
            end
            for _, o in ipairs(ns.RoutesUI.FoodOptions({ name = PALADIN, class = "PALADIN" }, true)) do assert.is_nil(o.bound) end
        end)

        it("a short-lived binding isn't Bound: a press on its row saves it, as before", function()
            local temp = ns.Routes.AddTemp(PALADIN, 171, "visit")
            assert.truthy(temp)
            step2()
            assert.equal("Alchemy (herbs, recipes)", _G.MailworthyFriendsProfession5:GetText())
            _G.MailworthyFriendsProfession5:Click()
            assert.equal("account", ns.Routes.Get(ns.Routes.Key(171, PALADIN)).scope)
        end)

        it("Sure? never binds and a first press never removes: a row is pressed for what it shows", function()
            step2()
            _G.MailworthyFriendsProfession2:Click() -- Sure?
            ns.Routes.Remove(HKEY) -- as the mail window's Remove does, the picker still open
            _G.MailworthyFriendsProfession2:Click()
            assert.is_nil(ns.Routes.Get(HKEY), "removed elsewhere: the second press doesn't bind it again")
            assert.equal("Healing potions", _G.MailworthyFriendsProfession2:GetText(), "redrawn as it is now")
            assert.equal("add", ns.RoutesUI.View())
            -- and the other way: bound elsewhere while the row said it wasn't
            assert(ns.Routes.Add(PALADIN, ns.Routes.POTIONS.healing, { class = "PALADIN" }))
            _G.MailworthyFriendsProfession2:Click()
            assert.truthy(ns.Routes.Get(HKEY), "one press on a row that didn't say Bound removes nothing")
            assert.equal("Healing potions: Bound", _G.MailworthyFriendsProfession2:GetText())
            assert.is_false(ns.Widgets.Armed(_G.MailworthyFriendsProfession2), "and it isn't waiting for a second")
            assert.is_nil(ns.RoutesUI.HintLabel():GetText():find("Not bound", 1, true))
        end)

        -- Codex review, 2026-12-13: the rows can move under a press (the player's class read anew, a
        -- feature switched): row 2 is Healing potions as drawn, Mana potions once the class row is gone.
        it("rows that moved since they were drawn: a press only redraws, armed or not", function()
            step2()
            _G.MailworthyFriendsProfession2:Click() -- Healing potions: Sure?
            ns.RoutesUI.Picked().class = nil -- no class row now: every row is one up
            _G.MailworthyFriendsProfession2:Click()
            assert.truthy(ns.Routes.Get(HKEY), "the row armed was Healing potions")
            assert.truthy(ns.Routes.Get(MKEY), "what is under it now is never removed for it")
            assert.equal("Mana potions: Bound", _G.MailworthyFriendsProfession2:GetText(), "redrawn")
            assert.is_false(ns.Widgets.Armed(_G.MailworthyFriendsProfession2))
            -- armed, then redrawn before the second press: the Sure? is gone with the row it was for
            _G.MailworthyFriendsProfession1:Click() -- Healing potions: Sure?
            assert.is_true(ns.Widgets.Armed(_G.MailworthyFriendsProfession1))
            ns.RoutesUI.Picked().class = "PALADIN"
            ns.RoutesUI.Refresh()
            assert.is_false(ns.Widgets.Armed(_G.MailworthyFriendsProfession1))
            assert.truthy(_G.MailworthyFriendsProfession1:GetText():find("^Paladin items %("))
            assert.equal(3, ns.Routes.Count(), "nothing removed")
            -- a row drawn as not bound, a bound one under it now: one press removes nothing, binds nothing
            ns.RoutesUI.Picked().class = nil
            _G.MailworthyFriendsProfession1:Click() -- drawn as Paladin items; Healing potions (bound) is there now
            assert.is_nil(ns.Routes.Get(ns.Routes.Key("class:PALADIN", PALADIN)))
            assert.equal(3, ns.Routes.Count(), "nothing bound, nothing removed")
            assert.equal("Healing potions: Bound", _G.MailworthyFriendsProfession1:GetText())
        end)

        it("a redraw keeps the Sure? of the same binding; three seconds end it", function()
            step2()
            local row = _G.MailworthyFriendsProfession2
            row:Click()
            ns.RoutesUI.Refresh() -- as a Mailworthy mark arriving redraws the window (Comms.OnMarksChanged)
            assert.is_true(ns.Widgets.Armed(row))
            assert.equal("Sure?", row:GetText())
            WowStub.runTimers(3)
            assert.is_false(ns.Widgets.Armed(row))
            assert.equal("Healing potions: Bound", row:GetText())
            assert.truthy(ns.Routes.Get(HKEY))
            row:Click()
            assert.truthy(ns.Routes.Get(HKEY), "a first press again")
        end)

        it("controller: the D-pad leaving a row that asks Sure? takes the question back", function()
            WowStub.state.gamepadUI = true
            WowStub.state.layout = true -- real positions: the D-pad's direction search runs over them
            step2()
            local row = _G.MailworthyFriendsProfession3
            ns.Nav.Select(row)
            ns.Nav.Press()
            assert.is_true(ns.Widgets.Armed(row))
            ns.Nav.Move("up")
            assert.are_not.equal(row, ns.Nav.Current())
            assert.is_false(ns.Widgets.Armed(row))
            assert.equal("Mana potions: Bound", row:GetText())
            ns.Nav.Move("down")
            assert.equal(row, ns.Nav.Current())
            ns.Nav.Press()
            assert.truthy(ns.Routes.Get(MKEY), "back on it: Cross asks again, removes nothing")
            assert.equal("Sure?", row:GetText())
        end)

        it("Sure? is forgotten when step 2 is left: after Back the row asks again", function()
            step2()
            _G.MailworthyFriendsProfession2:Click()
            assert.is_true(ns.Widgets.Armed(_G.MailworthyFriendsProfession2))
            _G.MailworthyFriendsBack:Click() -- step 1
            assert.is_false(ns.Widgets.Armed(_G.MailworthyFriendsProfession2))
            _G.MailworthyFriendsPick2:Click()
            assert.equal("Healing potions: Bound", _G.MailworthyFriendsProfession2:GetText())
            _G.MailworthyFriendsProfession2:Click()
            assert.truthy(ns.Routes.Get(HKEY), "a first press again")
            assert.is_true(ns.Widgets.Armed(_G.MailworthyFriendsProfession2))
        end)

        it("controller: Cross on a Bound row asks, Cross again removes it", function()
            WowStub.state.gamepadUI = true
            step2()
            local row = _G.MailworthyFriendsProfession3
            local reachable = false
            for _, c in ipairs(ns.Nav.Candidates()) do reachable = reachable or c.button == row end
            assert.is_true(reachable, "the Bound row isn't a controller target")
            ns.Nav.Select(row)
            ns.Nav.Press()
            assert.equal("Sure?", row:GetText())
            assert.truthy(ns.Routes.Get(MKEY))
            assert.equal(row, ns.Nav.Current(), "the highlight stays on it")
            ns.Nav.Press()
            assert.is_nil(ns.Routes.Get(MKEY))
            assert.equal("Mana potions", row:GetText())
            assert.equal(row, ns.Nav.Current(), "and on the row after: it binds again from there")
        end)
    end)

    it("a hint that wraps onto a third line pushes Back and Done down, never under it (Codex review)", function()
        WowStub.state.guild = { clubId = 3, members = {
            { name = BOB, level = 30, online = true, classID = 1, professions = { 333 } } } }
        ns.RoutesUI.Show()
        _G.MailworthyFriendsAdd:Click()
        _G.MailworthyFriendsPick2:Click()
        _G.MailworthyFriendsProfession2:Click() -- Healing potions
        local hint = ns.RoutesUI.HintLabel()
        assert.truthy(hint:GetText():find("Healing potions now go to Bob Surname", 1, true))
        local before = _G.MailworthyFriendsDone.point[5]
        rawset(hint, "GetStringHeight", function() return 30 end) -- two lines: as it was
        ns.RoutesUI.Refresh()
        assert.equal(before, _G.MailworthyFriendsDone.point[5])
        rawset(hint, "GetStringHeight", function() return 48 end) -- three lines in a wide font
        ns.RoutesUI.Refresh()
        assert.equal(before - 18, _G.MailworthyFriendsDone.point[5], "Done sits under the hint as drawn")
        assert.is_true(hint.point[5] - 48 >= _G.MailworthyFriendsDone.point[5] + 8, "a gap between them")
        rawset(hint, "GetStringHeight", nil)
    end)
end)
