-- A Potions binding (a tester, 2026-12-03: "still not seeing potions binding options"; the operator's
-- picks the same day, media/potions-binding-prototype.html): 1A healing and mana potions by item ID, a
-- mana potion never for a warrior or a rogue; 2A like a profession's materials, whatever the price,
-- under the cap; 3A nothing keeps a potion for this character but the lock; 4A never a guild rule;
-- 5A the row "Potions (healing and mana potions)" under the class row.
local loadAddon = require("spec.support.load_addon")

local GREATER_MANA, MANA, GREATER_HEALING, LESSER_HEALING = 6149, 3827, 1710, 858
local CHOWDER, ELIXIR, HERB, ORE = 16766, 2454, 2447, 2770
local BOB = "Bob Surname"
local BANK_ALT = "Roknua Themicrulah"

describe("a Potions binding", function()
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
    local function bind(class, opts)
        opts = opts or {}
        opts.class = class
        return assert(ns.Routes.Add(BOB, ns.Routes.POTIONS, opts))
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
            assert.is_true(ns.Potions.Takes(id, "WARRIOR"), "anyone drinks a healing potion")
        end
        for id in pairs(mana) do
            assert.equal("mana", ns.Potions.Kind(id))
            assert.is_true(ns.Potions.Takes(id, nil), "class unknown: it goes")
            assert.is_true(ns.Potions.Takes(id, "PALADIN"))
            assert.is_false(ns.Potions.Takes(id, "WARRIOR"))
            assert.is_false(ns.Potions.Takes(id, "ROGUE"))
        end
        assert.is_nil(ns.Potions.Kind(ELIXIR), "an elixir is no potion here (pick 1A)")
        assert.is_nil(ns.Potions.Kind(CHOWDER))
        assert.is_false(ns.Potions.Takes(nil))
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

    it("takes healing and mana potions like a profession's materials: whatever the price, under its cap (2A)", function()
        local route = bind("PALADIN")
        assert.equal("potions|bob surname", route.key)
        assert.is_true(route.potions)
        assert.equal("PALADIN", route.toClass)
        assert.equal(ns.Routes.DEFAULT_CAP, route.cap)
        assert.equal("Potions to Bob Surname", ns.Routes.Describe(route))
        local result = ns.Bags.Evaluate()
        local gm = find(result.mail, GREATER_MANA).result
        assert.equal(BOB, gm.to, "the case that raised it: Greater Mana Potion x2 at 6s each")
        assert.equal("Potions go to Bob Surname", gm.reason)
        assert.equal("friend", gm.route)
        assert.equal(route.key, gm.key)
        assert.equal("Potions", gm.what)
        assert.is_nil(gm.guild, "never counted for a guild")
        assert.equal(BOB, find(result.mail, MANA).result.to)
        assert.equal(BOB, find(result.mail, GREATER_HEALING).result.to, "unlocked, it goes too")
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

    it("a warrior or a rogue gets no mana potions: those follow the normal rule (1A)", function()
        bind("WARRIOR")
        local result = ns.Bags.Evaluate()
        assert.is_nil(find(result.mail, GREATER_MANA).result.to, "a warrior has no mana")
        assert.equal("ah", find(result.mail, GREATER_MANA).result.route)
        assert.is_nil(find(result.mail, MANA).result.to)
        assert.equal(BOB, find(result.mail, GREATER_HEALING).result.to)
        assert.same({}, find(result.mail, GREATER_MANA).choices or {}, "and no pick sends one")
        ns.Routes.Remove("potions|bob surname")
        bind("ROGUE")
        assert.equal(BANK_ALT, to(MANA))
        assert.equal(BOB, to(LESSER_HEALING))
        ns.Routes.Remove("potions|bob surname")
        bind(nil)
        assert.equal(BOB, to(MANA), "a class not known when bound: every potion goes")
        ns.Routes.Remove("potions|bob surname")
        assert(ns.Routes.Add(BOB, ns.Routes.POTIONS, { class = "Warrior" }))
        assert.equal("WARRIOR", ns.Routes.Get("potions|bob surname").toClass, "the class's name is read too")
    end)

    it("never past a hard keep, a failed price call or a bank pin", function()
        bind("PALADIN")
        ns.Locks.ToggleItem(GREATER_HEALING, GH_LINK, "spec") -- the tester's six: locked
        local locked = find(ns.Bags.Evaluate().keep, GREATER_HEALING)
        assert.equal("locked", locked.result.reason)
        assert.same({}, locked.choices or {}, "no pick moves a locked potion")
        ns.Routes.Pick(GH_LINK, "potions|bob surname")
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

    it("a record is a Potions binding only with `potions = true` and no profession or class (Codex review)", function()
        local list = ns.Util.Store(MailworthyDB, "routes", (ns.Util.RealmKey()))
        -- an Alchemy binding with a stray field: still Alchemy's, and takes no potion
        list[#list + 1] = { to = BOB, profession = 171, potions = "yes", cap = 1000, at = 1 }
        list[#list + 1] = { to = "Ann Other", profession = 171, potions = true, cap = 1000, at = 1 }
        list[#list + 1] = { to = "Mage Friend", class = "MAGE", potions = true, cap = 1000, at = 1 }
        for _, r in ipairs(ns.Routes.List()) do
            assert.is_false(ns.Routes.IsPotions(r), r.key)
            assert.are_not.equal("Potions", ns.Routes.What(r))
        end
        assert.same({ "171|bob surname", "171|ann other", "class:MAGE|mage friend" },
            { ns.Routes.List()[1].key, ns.Routes.List()[2].key, ns.Routes.List()[3].key })
        local result = ns.Bags.Evaluate()
        assert.is_nil(find(result.mail, GREATER_MANA).result.to, "no potion goes on a malformed record")
        assert.is_nil(find(result.mail, LESSER_HEALING).result.to)
        assert.equal(BOB, find(result.mail, HERB).result.to, "the Alchemy binding still takes its herb")
        assert.is_false(ns.Routes.IsPotions(nil))
        assert.is_false(ns.Routes.IsPotions({ to = BOB, potions = 1 }))
        assert.is_true(ns.Routes.IsPotions({ to = BOB, potions = true }))
    end)

    it("two Potions bindings, one naming this character: the bindings' usual order decides (Codex review)", function()
        -- for all my characters: potions to this one; made first, it applies here: they stay
        assert(ns.Routes.Add(ns.PlayerName(), ns.Routes.POTIONS))
        assert(ns.Routes.Add(BOB, ns.Routes.POTIONS, { class = "PALADIN" }))
        local kept = find(ns.Bags.Evaluate().keep, GREATER_MANA)
        assert.equal("Potions are for this character", kept.result.reason)
        assert.same({}, kept.choices or {}, "and no pick sends them to Bob")
        ns.Routes.Pick(GM_LINK, "potions|bob surname")
        assert.is_nil(find(ns.Bags.Evaluate().mail, GREATER_MANA), "a stale pick neither")
        ns.Routes.ClearPicks()
        -- this character's own binding comes first, as for any binding: Bob's, set to This character
        assert.is_true(ns.Routes.SetScope("potions|bob surname", "character"))
        local sent = find(ns.Bags.Evaluate().mail, GREATER_MANA).result
        assert.equal(BOB, sent.to, "this character's own binding wins, and Bob is who the preview shows")
        assert.equal("potions|bob surname", sent.key)
    end)

    it("nothing keeps a potion for this character but the lock; the row's Me puts one back on its own rule (3A)", function()
        WowStub.state.class = { "Mage", "MAGE", 8 }
        WowStub.state.level = 35
        WowStub.state.professions = { { index = 1, name = "Alchemy", rank = 200, maxRank = 225, skillLine = 171 } }
        local route = bind("PALADIN")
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
        local route = bind("PALADIN")
        -- Bob's Mailworthy says his alt is the alchemist: a profession binding would follow it there
        ns.Fire("CHAT_MSG_ADDON", "Mailworthy", "H2|165|Alice Alt=171", "GUILD", BOB)
        assert.same({ BOB, false }, { ns.Routes.Recipient(route) })
        assert.is_nil(ns.Routes.Skill(route))
        assert.equal(BOB, to(GREATER_MANA))
        ns.Routes.SkipOnce(route.key)
        assert.equal(BANK_ALT, to(GREATER_MANA), "skipped this visit: the normal rule")
        ns.Fire("MAIL_CLOSED")
        assert.equal(BOB, to(GREATER_MANA))
        assert.same({ nil, "already bound" }, { ns.Routes.Add(BOB, ns.Routes.POTIONS) })
        assert.is_true(ns.Routes.SetScope(route.key, "character"))
        assert.is_true(MailworthyCharDB.routes[1].potions)
        assert.equal(BOB, to(GREATER_MANA))
        local report = table.concat(ns.Routes.ReportLines(), "\n")
        assert.truthy(report:find("binding: Potions to Bob Surname (this character, to my alt at 10s each or more", 1, true), report)
        assert.is_true(ns.Routes.Remove(route.key))
        assert.equal(BANK_ALT, to(GREATER_MANA))
    end)

    it("two bindings: this character's wins, and an Alchemy binding still gets only its herbs", function()
        bind("PALADIN")
        assert(ns.Routes.Add("Ann Other", ns.Routes.POTIONS, { scope = "character" }))
        assert(ns.Routes.Add("Herb Friend", 171))
        local result = ns.Bags.Evaluate()
        assert.equal("Ann Other", find(result.mail, GREATER_MANA).result.to)
        assert.equal("Herb Friend", find(result.mail, HERB).result.to)
        assert.equal(2, #find(result.mail, GREATER_MANA).choices, "the row can pick either player")
    end)

    it("a binding naming this character: its potions stay, no pick moves them; its other characters mail them here", function()
        WowStub.state.class = { "Warrior", "WARRIOR", 1 }
        local route = assert(ns.Routes.Add(ns.PlayerName(), ns.Routes.POTIONS))
        assert.equal("WARRIOR", route.toClass, "this character's own class")
        assert(ns.Routes.Add(BOB, ns.Routes.POTIONS, { class = "PALADIN", scope = "character" }))
        ns.Routes.Remove("potions|bob surname")
        local result = ns.Bags.Evaluate()
        local gh = find(result.keep, GREATER_HEALING)
        assert.equal("Potions are for this character", gh.result.reason)
        assert.same({}, gh.choices or {})
        assert.equal("ah", find(result.mail, GREATER_MANA).result.route, "a warrior's binding leaves the mana potions alone")
        -- one saved on another character for this one
        ns.Routes.Remove(route.key)
        local list = ns.Util.Store(MailworthyDB, "routes", (ns.Util.RealmKey()))
        list[#list + 1] = { to = ns.PlayerName(), potions = true, cap = 1000, at = 1 }
        list[#list + 1] = { to = BOB, potions = "yes", cap = 1000, at = 1 } -- not a binding: `potions` must be true
        assert.equal(1, ns.Routes.Count())
        assert.equal("Potions are for this character", find(ns.Bags.Evaluate().keep, GREATER_MANA).result.reason)
    end)

    it("never a guild rule, never a suggested binding (4A)", function()
        assert.same({ nil, "not a crafting profession" }, { ns.Routes.AddTemp(BOB, ns.Routes.POTIONS, "visit") })
        assert.is_nil(ns.Guild.DecodePart("100|Guild Master|1/1|potions=Bob Surname:1000"), "no such rule on the wire")
        WowStub.state.guild = { clubId = 7, name = "Bank Of Azeroth", members = {
            { name = "Guild Master", rank = 0, online = true }, { name = BOB, rank = 3, online = true } } }
        WowStub.state.guildRank = 0
        local rule = ns.Guild.DraftAdd(BOB, ns.Routes.POTIONS)
        assert.is_nil(rule)
        for _, o in ipairs(ns.RoutesUI.Options({ name = BOB, class = "PALADIN", professions = {} }, true)) do
            assert.is_nil(o.potions, "the guild editor has no Potions row")
        end
        -- a personal Potions binding leaves every guild rule in force
        for _, m in ipairs(ns.Guild.Encode(WowStub.state.serverTime - 60, "Guild Master", { { profession = 171, to = BOB } })) do
            ns.Fire("CHAT_MSG_ADDON", "Mailworthy", m, "GUILD", BOB)
        end
        ns.Guild.SetUse(true)
        assert(ns.Routes.Add("Ann Other", ns.Routes.POTIONS))
        local result = ns.Bags.Evaluate()
        assert.equal(BOB, find(result.mail, HERB).result.to, "the guild's Alchemy rule still takes the herb")
        assert.equal("Ann Other", find(result.mail, GREATER_MANA).result.to)
        assert.same({}, ns.Routes.Suggestions(result, BANK_ALT), "and potions are never suggested")
    end)

    it("the friends window: the Potions row under the class row, saying what the player gets (5A)", function()
        local options = ns.RoutesUI.Options({ name = BOB, class = "PALADIN", professions = {} })
        assert.equal("Paladin items (reagents, and what only a paladin can use)", options[1].text)
        assert.equal("Potions (healing and mana potions)", options[2].text)
        assert.is_true(options[2].potions)
        assert.equal("Alchemy (herbs, recipes)", options[3].text)
        assert.equal(10, #options)
        assert.equal(ns.RoutesUI.PROFESSION_ROWS, #options, "a row for each")
        options = ns.RoutesUI.Options({ name = BOB, class = "WARRIOR", professions = {} })
        assert.equal("Potions (healing potions)", options[2].text, "a warrior: what the binding takes for them")
        options = ns.RoutesUI.Options({ name = BOB, professions = {} })
        assert.equal("Potions (healing and mana potions)", options[1].text, "class unknown: first")
        WowStub.state.guild = { clubId = 3, members = {
            { name = BOB, level = 30, online = true, classID = 1, professions = { 333 } } } }
        ns.RoutesUI.Show()
        _G.MailworthyFriendsAdd:Click()
        _G.MailworthyFriendsPick2:Click() -- 1 is you
        assert.equal("Potions (healing potions)", _G.MailworthyFriendsProfession2:GetText())
        assert.is_false(ns.Widgets.IsToggled(_G.MailworthyFriendsProfession2), "not a suggestion: no green fill")
        _G.MailworthyFriendsProfession2:Click()
        local r = ns.Routes.List()[1]
        assert.is_true(r.potions)
        assert.equal(BOB, r.to)
        assert.equal("WARRIOR", r.toClass)
        assert.equal("list", ns.RoutesUI.View())
        assert.truthy(table.concat(WowStub.printed, "\n"):find(
            "Potions now go to Bob Surname (healing potions only: a warrior has no mana). Remove it any time", 1, true),
            table.concat(WowStub.printed, "\n"))
        assert.truthy(_G.MailworthyFriendsRemove1:IsShown())
        assert.is_false(_G.MailworthyFriendsGear1:IsShown(), "no Gear switch")
        -- you first: a binding to yourself, your other characters mail them here
        _G.MailworthyFriendsAdd:Click()
        _G.MailworthyFriendsPick1:Click()
        assert.equal("Potions (healing and mana potions)", _G.MailworthyFriendsProfession1:GetText(), "this paladin")
        _G.MailworthyFriendsProfession1:Click()
        assert.truthy(table.concat(WowStub.printed, "\n"):find(
            "Potions now stay with you: your other characters mail them here", 1, true))
        assert.equal("", ns.RoutesUI.PotionsNote(ns.Routes.Get(ns.Routes.Key(333, BOB)) or {}))
    end)

    it("a hint that wraps onto a third line pushes Back and Done down, never under it (Codex review)", function()
        WowStub.state.guild = { clubId = 3, members = {
            { name = BOB, level = 30, online = true, classID = 1, professions = { 333 } } } }
        ns.RoutesUI.Show()
        _G.MailworthyFriendsAdd:Click()
        _G.MailworthyFriendsPick2:Click()
        _G.MailworthyFriendsProfession2:Click() -- Potions, to a warrior: the longest hint
        local hint = ns.RoutesUI.HintLabel()
        assert.truthy(hint:GetText():find("a warrior has no mana", 1, true))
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
