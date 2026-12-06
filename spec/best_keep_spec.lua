-- Keep my best bandage and potions (BestKeep.lua; operator, 2026-12-06: "can you add a check for the
-- inventory to keep the highest level bandage in the inventory, but V the rest. right now mailworthy marks
-- all of them for vendor, but most people keep at least 1 stack of the highest level bandage they can
-- use"; then: "the same logic should apply for health and mana potions, if the class of the player can
-- use mana"). The picks: every stack of the best one; me first, before a potions binding; a Settings
-- toggle, off by default on the bank alt; "the best bandage you can use (First Aid 225)".
local loadAddon = require("spec.support.load_addon")

local HEAVY_RUNECLOTH, RUNECLOTH, HEAVY_MAGEWEAVE, LINEN = 14530, 14529, 8545, 1251
local MINOR_HEALING, LESSER_HEALING, HEALING, GREATER_HEALING, SUPERIOR_HEALING = 118, 858, 929, 1710, 3928
local MANA, GREATER_MANA = 3827, 6149
local ORE = 2770
local BOB, CAROL = "Bob Surname", "Carol Healer"
local BANK_ALT = "Roknua Themicrulah"

describe("keep my best bandage and potions", function()
    local ns, prices

    local function find(list, itemID)
        for _, it in ipairs(list) do if it.itemID == itemID then return it end end
    end
    --- The item's row in a fresh scan and where it is: "mail" / "keep".
    local function row(itemID, settings)
        local result = ns.Bags.Evaluate(settings)
        local it = find(result.mail, itemID)
        if it then return it, "mail" end
        return find(result.keep, itemID), "keep"
    end
    local function reason(itemID) return (row(itemID)).result.reason end
    local function tag(itemID) return ns.Valuation.Verdict((row(itemID)), ns.Config.BanksHere()) end
    local function to(itemID)
        local it, where = row(itemID)
        return where == "mail" and (it.result.to or BANK_ALT) or nil
    end
    local function put(slot, id, name, count, sell, price)
        local it = WowStub.item(id, name, { count = count, sell = sell, class = 0 })
        WowStub.setBag(0, slot, it)
        if price then prices[it.hyperlink] = price end
        return it
    end
    local function be(class, level, firstAid)
        WowStub.state.class = { class:sub(1, 1) .. class:sub(2):lower(), class, 1 }
        WowStub.state.level = level
        WowStub.state.professions = firstAid and { { index = 9, name = "First Aid", rank = firstAid, maxRank = 300,
            skillLine = 129 } } or {}
    end
    --- The case that raised it: 3 stacks of Heavy Runecloth Bandage and one of Runecloth, a vendor paying
    --- more for both than the auction house would bring.
    local function bandages()
        put(1, HEAVY_RUNECLOTH, "Heavy Runecloth Bandage", 20, 100, 110)
        put(2, HEAVY_RUNECLOTH, "Heavy Runecloth Bandage", 20, 100)
        put(3, HEAVY_RUNECLOTH, "Heavy Runecloth Bandage", 20, 100)
        put(4, RUNECLOTH, "Runecloth Bandage", 20, 80, 85)
    end
    local function potions()
        put(5, GREATER_HEALING, "Greater Healing Potion", 5, 125, 500)
        put(6, HEALING, "Healing Potion", 5, 75, 300)
        put(7, SUPERIOR_HEALING, "Superior Healing Potion", 5, 250, 900)
        put(8, MANA, "Mana Potion", 5, 120, 550)
        put(9, GREATER_MANA, "Greater Mana Potion", 5, 120, 600)
        put(10, LESSER_HEALING, "Lesser Healing Potion", 5, 25) -- no price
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
        be("PALADIN", 30, 300)
        put(12, ORE, "Copper Ore", 20, 5, 174)
    end)
    after_each(function()
        _G.Auctionator = nil
        for _, line in ipairs(ns.Log.Lines()) do assert.is_nil(line:find("error", 1, true), line) end
    end)

    describe("the tables (pure)", function()
        it("knows Classic's bandages and what each needs, and the 12 potions' levels", function()
            local B = ns.BestKeep
            assert.same({ [1251] = 1, [2581] = 20, [3530] = 50, [3531] = 75, [6450] = 100, [6451] = 125, [8544] = 150,
                [8545] = 175, [14529] = 200, [14530] = 225 }, B.BANDAGES)
            assert.same({ [118] = 1, [858] = 3, [929] = 12, [1710] = 21, [3928] = 35, [13446] = 45,
                [2455] = 5, [3385] = 14, [3827] = 22, [6149] = 31, [13443] = 41, [13444] = 49 }, B.LEVELS)
            for id in pairs(ns.Potions.HEALING) do
                assert.equal("healing", B.Kind(id))
                assert.truthy(B.LEVELS[id], id .. ": a healing potion with no level")
            end
            for id in pairs(ns.Potions.MANA) do
                assert.equal("mana", B.Kind(id))
                assert.truthy(B.LEVELS[id], id .. ": a mana potion with no level")
            end
            for id in pairs(B.LEVELS) do assert.truthy(ns.Potions.Kind(id), id .. ": a level for what is no potion") end
            for id, skill in pairs(B.BANDAGES) do
                assert.equal("bandage", B.Kind(id))
                assert.equal(skill, B.Needs(id))
            end
            assert.equal("bandage", B.Kind("14530"), "an ID as a string too")
            assert.is_nil(B.Kind(ORE))
            assert.is_nil(B.Kind(nil))
            assert.is_nil(B.Needs(ORE))
            assert.equal(45, B.Needs(13446))
            assert.same({ "bandage", "healing", "mana" }, B.KINDS)
        end)

        it("can use: a bandage by First Aid skill, a potion by level, a mana potion only with mana", function()
            local B = ns.BestKeep
            assert.is_true(B.Usable(HEAVY_RUNECLOTH, { firstAid = 225 }))
            assert.is_false(B.Usable(HEAVY_RUNECLOTH, { firstAid = 224 }))
            assert.is_false(B.Usable(LINEN, { level = 60 }), "no First Aid: no bandage")
            assert.is_true(B.Usable(LINEN, { firstAid = 1 }))
            assert.is_true(B.Usable(GREATER_HEALING, { level = 21 }))
            assert.is_false(B.Usable(GREATER_HEALING, { level = 20 }))
            assert.is_true(B.Usable(MINOR_HEALING, { level = 1 }))
            assert.is_false(B.Usable(MINOR_HEALING, {}), "level unknown: nothing is usable")
            assert.is_true(B.Usable(MANA, { level = 22, class = "PRIEST" }))
            assert.is_true(B.Usable(MANA, { level = 22 }), "class unknown: it may have mana")
            assert.is_false(B.Usable(MANA, { level = 60, class = "WARRIOR" }))
            assert.is_false(B.Usable(MANA, { level = 60, class = "ROGUE" }))
            assert.is_true(B.Usable(GREATER_HEALING, { level = 60, class = "WARRIOR" }), "anyone drinks a healing potion")
            assert.is_false(B.Usable(ORE, { level = 60, firstAid = 300 }))
            assert.is_false(B.Usable(LINEN, nil))
        end)

        it("picks the best of each kind that can be used, never one that can't", function()
            local B = ns.BestKeep
            local ids = { HEALING, SUPERIOR_HEALING, GREATER_HEALING, MANA, GREATER_MANA, RUNECLOTH, HEAVY_MAGEWEAVE,
                HEAVY_RUNECLOTH, ORE }
            assert.same({ healing = GREATER_HEALING, mana = MANA, bandage = HEAVY_MAGEWEAVE },
                B.Pick(ids, { level = 30, class = "PALADIN", firstAid = 180 }))
            assert.same({ healing = SUPERIOR_HEALING, mana = GREATER_MANA, bandage = HEAVY_RUNECLOTH },
                B.Pick(ids, { level = 60, class = "MAGE", firstAid = 300 }))
            assert.same({ healing = SUPERIOR_HEALING }, B.Pick(ids, { level = 60, class = "WARRIOR" }))
            assert.same({}, B.Pick(ids, { level = 5, class = "MAGE", firstAid = 100 }))
            assert.same({}, B.Pick(nil, { level = 60 }))
            assert.equal("bandage you can use (First Aid 225)", B.Text("bandage", { firstAid = 225 }))
            assert.equal("healing potion you can use (level 45)", B.Text("healing", { level = 45 }))
            assert.equal("mana potion you can use (level 45)", B.Text("mana", { level = 45 }))
        end)
    end)

    it("the case that raised it: every stack of the best bandage stays, the lower one is still V", function()
        bandages()
        local heavy, where = row(HEAVY_RUNECLOTH)
        assert.equal("keep", where)
        assert.equal("the best bandage you can use (First Aid 300)", heavy.result.reason)
        assert.equal(60, heavy.count, "every stack of it (the operator's pick), not one")
        assert.equal(3, heavy.stacks)
        assert.equal("best", heavy.result.kind)
        assert.is_false(ns.Valuation.HardKeep(heavy.result), "no hard keep: a pick, a pin and Return to sender move it")
        assert.is_nil(tag(HEAVY_RUNECLOTH), "no V, and no BH: it is used from the bags")
        assert.is_false(ns.Routes.BankHere(heavy.result))
        assert.equal("not worth it", reason(RUNECLOTH))
        assert.equal("v", tag(RUNECLOTH), "the rest: V, as before")
        -- the vendor window sells the lower one only
        local sell = ns.Vendor.Items().sell
        assert.is_nil(find(sell, HEAVY_RUNECLOTH), "the vendor window never lists the best one")
        assert.truthy(find(sell, RUNECLOTH))
        -- the bag tooltip says why it stays
        local label, line = ns.BankAlt.OtherLine(heavy)
        assert.equal("Keep", label)
        assert.equal("Stays in your bags: the best bandage you can use (First Aid 300).", line)
        -- and before the change (the keep off): both for the vendor
        ns.Config.Set("keepBest", false)
        assert.equal("v", tag(HEAVY_RUNECLOTH))
        assert.equal("v", tag(RUNECLOTH))
    end)

    it("a bandage this character can't use yet is never the best: it follows the normal rule", function()
        bandages()
        put(5, HEAVY_MAGEWEAVE, "Heavy Mageweave Bandage", 20, 60, 65)
        be("PALADIN", 30, 180)
        assert.equal("the best bandage you can use (First Aid 180)", reason(HEAVY_MAGEWEAVE))
        assert.equal("v", tag(HEAVY_RUNECLOTH), "needs First Aid 225")
        assert.equal("v", tag(RUNECLOTH), "needs First Aid 200")
        be("PALADIN", 30, nil)
        for _, id in ipairs({ HEAVY_MAGEWEAVE, RUNECLOTH, HEAVY_RUNECLOTH }) do
            assert.equal("v", tag(id), "no First Aid: no bandage is kept")
        end
        -- worth listing: the auction house, as before
        prices[WowStub.link(HEAVY_RUNECLOTH, "Heavy Runecloth Bandage")] = 5000
        assert.equal(BANK_ALT, to(HEAVY_RUNECLOTH))
        be("PALADIN", 30, 300)
        assert.is_nil(to(HEAVY_RUNECLOTH), "the best one stays whatever it would sell for")
    end)

    it("potions: the best healing and the best mana potion for the level stay, the others go as before", function()
        potions()
        assert.equal("the best healing potion you can use (level 30)", reason(GREATER_HEALING))
        assert.equal("the best mana potion you can use (level 30)", reason(MANA))
        assert.equal(BANK_ALT, to(HEALING), "a lower one: the auction house")
        assert.equal(BANK_ALT, to(SUPERIOR_HEALING), "level 35: not yet")
        assert.equal(BANK_ALT, to(GREATER_MANA), "level 31: not yet")
        assert.equal("noprice", (row(LESSER_HEALING)).result.route, "a lower one with no price: the bank alt, as before")
        -- a level later the better mana potion is the one
        be("PALADIN", 31, 300)
        assert.equal("the best mana potion you can use (level 31)", reason(GREATER_MANA))
        assert.equal(BANK_ALT, to(MANA))
        -- the only one in the bags is the best one
        for slot = 5, 9 do WowStub.setBag(0, slot, nil) end
        assert.equal("the best healing potion you can use (level 31)", reason(LESSER_HEALING))
    end)

    it("a warrior and a rogue keep no mana potion; any class with mana does", function()
        potions()
        for _, class in ipairs({ "WARRIOR", "ROGUE" }) do
            be(class, 60, nil)
            assert.equal(BANK_ALT, to(GREATER_MANA), class .. ": no mana")
            assert.equal(BANK_ALT, to(MANA), class)
            assert.equal("the best healing potion you can use (level 60)", reason(SUPERIOR_HEALING), class)
        end
        for _, class in ipairs({ "MAGE", "PRIEST", "WARLOCK", "DRUID", "SHAMAN", "HUNTER", "PALADIN" }) do
            be(class, 60, nil)
            assert.equal("the best mana potion you can use (level 60)", reason(GREATER_MANA), class)
        end
    end)

    it("without a price source the best ones stay too; the white ones under them go as common items", function()
        _G.Auctionator = nil
        bandages()
        potions()
        assert.equal("the best bandage you can use (First Aid 300)", reason(HEAVY_RUNECLOTH))
        assert.equal("the best healing potion you can use (level 30)", reason(GREATER_HEALING))
        assert.equal("common", (row(RUNECLOTH)).result.route)
    end)

    describe("me first: before a binding (pick \"Me first\"; replaces pick 3A of 2026-12-03)", function()
        it("a Healing potions and a Mana potions binding get the lower ones; the row's switch sends the best", function()
            potions()
            local healing = assert(ns.Routes.Add(BOB, ns.Routes.POTIONS.healing, { class = "WARRIOR" }))
            local mana = assert(ns.Routes.Add(CAROL, ns.Routes.POTIONS.mana, { class = "PRIEST" }))
            assert.is_nil(to(GREATER_HEALING), "the best healing potion stays")
            assert.is_nil(to(MANA), "the best mana potion stays")
            assert.equal(BOB, to(HEALING))
            assert.equal(BOB, to(LESSER_HEALING), "no price: whatever its price")
            assert.equal(BOB, to(SUPERIOR_HEALING), "one it can't drink yet: the binding takes it")
            assert.equal(CAROL, to(GREATER_MANA))
            -- the row's switch: Me (it stays), then the binding's player
            local best = row(GREATER_HEALING)
            assert.equal(1, #best.choices)
            assert.equal(healing.key, best.choices[1].key)
            assert.equal(ns.Routes.MINE, best.pickState)
            ns.Routes.Pick(best.link, healing.key)
            assert.equal(BOB, to(GREATER_HEALING), "my click wins")
            ns.Fire("MAIL_CLOSED")
            assert.is_nil(to(GREATER_HEALING), "the next visit: it stays again")
            assert.equal(mana.key, (row(MANA)).choices[1].key)
            -- switched off: every potion to its binding's player, as before
            ns.Config.Set("keepBest", false)
            assert.equal(BOB, to(GREATER_HEALING))
            assert.equal(CAROL, to(MANA))
        end)

        it("Routes.Divert never takes the best one for another player; a binding naming this character makes it its own", function()
            potions()
            local route = assert(ns.Routes.Add(BOB, ns.Routes.POTIONS.healing))
            local best = row(GREATER_HEALING)
            assert.is_nil(ns.Routes.Divert(best, { action = "keep", kind = "best", best = "healing" }, best.price,
                ns.Bags.CurrentSettings(), ns.Routes.Active()))
            ns.Routes.Remove(route.key)
            local mine = assert(ns.Routes.Add(ns.PlayerName(), ns.Routes.POTIONS.healing))
            assert(ns.Routes.Add(BOB, ns.Routes.POTIONS.healing))
            best = row(GREATER_HEALING)
            assert.equal(mine.key, best.result.forMe, "bound to this character: its own")
            assert.same({}, best.choices, "and no pick moves it")
            assert.is_nil(to(HEALING), "the lower ones are this character's too, as before")
        end)

        it("a suggested binding's count leaves the best one out", function()
            potions()
            local best = row(GREATER_HEALING)
            local route = { to = BOB, potions = "healing", key = "potions:healing|bob surname", scope = "account" }
            assert.is_nil(ns.Routes.Divert(best, ns.Valuation.Evaluate(best, best.price, ns.Bags.CurrentSettings()),
                best.price, ns.Bags.CurrentSettings(), { route }))
            local lower = row(HEALING)
            assert.equal(BOB, ns.Routes.Divert(lower, ns.Valuation.Evaluate(lower, lower.price, ns.Bags.CurrentSettings()),
                lower.price, ns.Bags.CurrentSettings(), { route }).to)
        end)
    end)

    describe("what still wins over it", function()
        it("a lock, a bank pin, a vendor pin, item data not loaded", function()
            bandages()
            local link = WowStub.link(HEAVY_RUNECLOTH, "Heavy Runecloth Bandage")
            ns.Locks.ToggleItem(HEAVY_RUNECLOTH, link, "spec")
            assert.equal("locked", reason(HEAVY_RUNECLOTH))
            assert.equal("v", tag(RUNECLOTH), "the locked best one is still the best: the lower one isn't kept in its place")
            ns.Locks.ToggleItem(HEAVY_RUNECLOTH, link, "spec")
            ns.Pins.Set(HEAVY_RUNECLOTH, link, ns.Pins.BANK, "spec")
            assert.equal(BANK_ALT, to(HEAVY_RUNECLOTH), "a bank pin: the bank alt")
            ns.Pins.Set(HEAVY_RUNECLOTH, link, ns.Pins.VENDOR, "spec")
            assert.equal("v", tag(HEAVY_RUNECLOTH), "a vendor pin: V")
            ns.Pins.Set(HEAVY_RUNECLOTH, link, nil, "spec")
            assert.equal("the best bandage you can use (First Aid 300)", reason(HEAVY_RUNECLOTH))
            -- item data not loaded yet: a hard keep, whatever else
            local V = ns.Valuation
            local r = V.Evaluate({ itemID = HEAVY_RUNECLOTH, link = link, count = 20, stacks = 1, quality = 1,
                best = { kind = "bandage", text = "bandage you can use (First Aid 300)" } }, { ah = 5000, age = 0 })
            assert.is_true(V.Is(r, V.K.notLoaded))
            assert.is_true(V.HardKeep(r))
        end)

        it("Return to sender: what another player mailed goes back, the best one too", function()
            bandages()
            local settings = ns.Bags.CurrentSettings()
            settings.returns = { [HEAVY_RUNECLOTH] = { { to = BOB, count = 20, at = 100 } } }
            local result = ns.Bags.Evaluate(settings)
            local back, stays
            for _, it in ipairs(result.mail) do if it.itemID == HEAVY_RUNECLOTH then back = it end end
            for _, it in ipairs(result.keep) do if it.itemID == HEAVY_RUNECLOTH then stays = it end end
            assert.equal(BOB, back.result.to)
            assert.equal("return", back.result.route)
            assert.equal(20, back.count, "the stack Bob mailed")
            assert.equal(40, stays.count, "the rest stays")
            assert.equal("the best bandage you can use (First Aid 300)", stays.result.reason)
        end)

        it("the hard keeps come first (pure): a lock and a quest item keep their own reason", function()
            local V = ns.Valuation
            local item = { itemID = MINOR_HEALING, link = WowStub.link(MINOR_HEALING, "Minor Healing Potion"), count = 5,
                stacks = 1, quality = 1, classID = 0, vendor = 5,
                best = { kind = "healing", text = "healing potion you can use (level 30)" } }
            local s = V.Settings()
            assert.equal("the best healing potion you can use (level 30)", V.Evaluate(item, { ah = 50, age = 0 }, s).reason)
            item.locked = true
            assert.equal("locked", V.Evaluate(item, { ah = 50, age = 0 }, s).reason)
            item.locked, item.quest = nil, true
            assert.is_true(V.Is(V.Evaluate(item, { ah = 50, age = 0 }, s), V.K.questItem))
        end)
    end)

    -- Codex review, 2026-12-06: what can be used changes with a level or a skill gained, and nothing in the
    -- bags changes with it: the bag tags' cached scan kept saying V.
    describe("a level or a skill gained", function()
        before_each(function() ns.Config.Set("tagsEverywhere", true) end)

        it("a level: the cached scan is read again, and the potion it can now drink is the best one", function()
            be("PALADIN", 2, nil)
            put(1, LESSER_HEALING, "Lesser Healing Potion", 5, 25, 28)
            assert.equal("v", ns.BankAlt.ItemFor(LESSER_HEALING).advice, "level 2: it can't drink it yet")
            WowStub.state.level = 3
            assert.equal("v", ns.BankAlt.ItemFor(LESSER_HEALING).advice, "nothing said so yet: still the cached scan")
            ns.Fire("PLAYER_LEVEL_UP", 3)
            local potion = ns.BankAlt.ItemFor(LESSER_HEALING)
            assert.is_nil(potion.advice, "no V any more")
            assert.equal("best", potion.result.kind)
        end)

        it("the event's own level counts while the game still gives the old one", function()
            be("PALADIN", 2, nil)
            put(1, LESSER_HEALING, "Lesser Healing Potion", 5, 25, 28)
            assert.equal(2, ns.BestKeep.Me().level)
            ns.Fire("PLAYER_LEVEL_UP", 3) -- UnitLevel still says 2
            assert.equal(3, ns.BestKeep.Me().level)
            assert.equal("best", ns.BankAlt.ItemFor(LESSER_HEALING).result.kind)
            WowStub.state.level = 4
            assert.equal(4, ns.BestKeep.Me().level, "the game's answer once it is the higher one")
        end)

        it("First Aid's skill: the cached scan is read again at its next use", function()
            be("PALADIN", 30, 40)
            put(1, 3530, "Wool Bandage", 20, 28, 30)
            assert.equal("v", ns.BankAlt.ItemFor(3530).advice, "First Aid 40: a Wool Bandage needs 50")
            WowStub.state.professions[1].rank = 50
            ns.Fire("SKILL_LINES_CHANGED")
            assert.equal("best", ns.BankAlt.ItemFor(3530).result.kind)
        end)
    end)

    describe("the switch (pick \"Settings toggle\")", function()
        it("each character's own, on by default; off: as before; the settings line says which", function()
            bandages()
            assert.is_true(ns.Config.Get("keepBest"))
            assert.is_true(ns.BestKeep.On(ns.Config.Values()))
            assert.truthy(ns.Bags.SettingsLine(ns.Bags.Evaluate().settings):find("best bandage and potions kept", 1, true))
            ns.Config.Set("keepBest", false)
            assert.is_false(MailworthyCharDB.settings.keepBest, "this character's own")
            assert.is_nil(MailworthyDB.settings.keepBest, "the account's value is left alone")
            assert.is_false(ns.BestKeep.On(ns.Config.Values()))
            assert.equal("not worth it", reason(HEAVY_RUNECLOTH))
            assert.truthy(ns.Bags.SettingsLine(ns.Bags.Evaluate().settings):find("best bandage and potions not kept", 1, true))
            ns.Config.Set("keepBest", true)
            assert.equal("the best bandage you can use (First Aid 300)", reason(HEAVY_RUNECLOTH))
            -- settings that don't say (a caller's own) leave it on
            assert.is_true(ns.BestKeep.On(nil))
            assert.is_true(ns.BestKeep.On({}))
        end)

        it("off by default on the bank alt, which holds them to sell, until it is set there", function()
            bandages()
            ns.Config.SetBankAltHere()
            assert.is_true(ns.Config.IsBankAltHere())
            assert.is_false(ns.Config.Get("keepBest"))
            assert.equal("v", tag(HEAVY_RUNECLOTH), "the bank alt's tags: as before")
            ns.Config.Set("keepBest", true)
            assert.is_true(ns.Config.Get("keepBest"))
            assert.equal("the best bandage you can use (First Aid 300)", reason(HEAVY_RUNECLOTH))
            assert.is_nil(tag(HEAVY_RUNECLOTH))
            -- and a character that set it off keeps that when it stops being the bank alt
            ns.Config.Set("keepBest", false)
            ns.Config.SetBankAlt(BANK_ALT)
            assert.is_false(ns.Config.Get("keepBest"))
        end)

        it("/mw feature keepBest off switches it off for the account", function()
            bandages()
            assert.truthy(ns.Features.Names():find("keepBest", 1, true))
            ns.HandleSlash("feature keepBest off")
            assert.is_false(ns.BestKeep.On(ns.Config.Values()))
            assert.is_nil(ns.BestKeep.InBags({ { itemID = HEAVY_RUNECLOTH } }, ns.Config.Values()))
            assert.equal("v", tag(HEAVY_RUNECLOTH))
            ns.HandleSlash("feature keepBest on")
            assert.is_nil(tag(HEAVY_RUNECLOTH))
        end)
    end)
end)
