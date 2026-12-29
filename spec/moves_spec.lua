-- One-time moves (Moves.lua): where the player put an item on the Leather board, and what a move never does.
local loadAddon = require("spec.support.load_addon")

local BANK_ALT, BOB, ALT = "Roknua Themicrulah", "Bob Surname", "Penny Lane"
local ENCHANTING, ALCHEMY = 333, 171

describe("Moves", function()
    local ns, M, prices
    local HERB = WowStub.link(2452, "Swiftthistle")

    local function setup(on)
        ns = loadAddon({ db = { features = { leatherBoard = on ~= false } } })
        ns.Fire("PLAYER_LOGIN")
        M = ns.Moves
        ns.Config.SetBankAlt(BANK_ALT)
        MailworthyDB.characters[ns.Characters.Key(ALT, "Classic Beta PvP", "Alliance")] = { name = ALT,
            realm = "Classic Beta PvP", faction = "Alliance", class = "MAGE", level = 20 }
        ns.Routes.Add(BOB, ENCHANTING)
        WowStub.setBag(0, 1, WowStub.item(2452, "Swiftthistle", { count = 10, sell = 5, class = 7, subclass = 9 }))
        WowStub.setBag(0, 2, WowStub.item(2770, "Copper Ore", { count = 20, sell = 5, class = 7, subclass = 7 }))
        prices = { [HERB] = 500 }
        _G.Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function(_, l)
            if prices[l] == "fail" then error("no") end
            return prices[l]
        end, GetAuctionAgeByItemLink = function() return 0 end } } }
    end
    before_each(function() setup() end)
    after_each(function() _G.Auctionator = nil end)

    local function find(id)
        local scan = ns.Bags.Evaluate()
        for _, list in ipairs({ scan.mail, scan.keep }) do
            for _, item in ipairs(list) do if item.itemID == id then return item, scan end end
        end
        return nil, scan
    end
    local function move(kind, to) return M.Set({ (find(2452)) }, { kind = kind, to = to }, "moved") end

    it("everyone with a board, once each: my characters, who a binding mails, never me or the bank alt", function()
        ns.Routes.Add(ALT, ALCHEMY)
        ns.Routes.Add(BANK_ALT, 197)
        local people = M.People(ns.Routes.Active())
        assert.equal(2, #people)
        assert.equal(ALT, people[1].name)
        assert.equal("alt", people[1].kind)
        assert.equal(BOB, people[2].name)
        assert.equal("friend", people[2].kind)
        assert.is_nil(M.Person(people, BANK_ALT))
        assert.is_nil(M.Person(people, (ns.PlayerName())))
    end)

    it("an item goes once to a player whose binding doesn't take it; the next visit it follows its rule", function()
        assert.equal(1, move(M.PERSON, BOB))
        local item = find(2452)
        assert.equal("mail", item.result.action)
        assert.equal(BOB, item.result.to)
        assert.is_true(item.result.once)
        assert.equal(1, #ns.Routes.List(), "no binding was made")
        ns.Fire("MAIL_CLOSED")
        assert.is_nil(find(2452).result.to)
    end)

    it("a player one of the item's own choices mails to gets it that way", function()
        ns.Routes.Add(BOB, ALCHEMY)
        ns.Routes.Pick(HERB, ns.Routes.MINE)
        assert.is_nil(find(2452).result.to, "kept off the binding for the visit")
        move(M.PERSON, BOB)
        local r = find(2452).result
        assert.equal(BOB, r.to)
        assert.is_nil(r.once)
        assert.equal(ns.Routes.Key(ALCHEMY, BOB), r.key, "as the binding's own mail")
    end)

    it("never to a player without a board, a skipped one, or one whose binding is gone", function()
        move(M.PERSON, "Stranger Danger")
        assert.is_nil(find(2452).result.to)
        move(M.PERSON, BOB)
        assert.equal(BOB, find(2452).result.to)
        ns.Routes.SkipOnce(ns.Routes.Key(ENCHANTING, BOB))
        assert.is_nil(find(2452).result.to, "skipped this visit")
        ns.Routes.Unskip(ns.Routes.Key(ENCHANTING, BOB))
        assert.equal(BOB, find(2452).result.to)
        ns.Routes.Remove(ns.Routes.Key(ENCHANTING, BOB))
        assert.is_nil(find(2452).result.to, "no board any more")
    end)

    it("a lock and a quest win; a failed price call doesn't hold what the player put there", function()
        move(M.PERSON, BOB)
        ns.Locks.ToggleItem(2452, HERB, "spec")
        assert.equal("keep", find(2452).result.action)
        ns.Locks.ToggleItem(2452, HERB, "spec")
        assert.equal(BOB, find(2452).result.to, "unlocked: where it was put")
        prices[HERB] = "fail"
        assert.is_true(find(2452).own.failed)
        for _, to in ipairs({ { M.PERSON, BOB }, { M.SELL }, { M.HOLD } }) do
            move(to[1], to[2])
            local r = find(2452).result
            assert.equal("mail", r.action)
            assert.equal(to[2], r.to)
        end
        M.Set({ (find(2452)) }, nil, "back")
        assert.equal("keep", find(2452).result.action, "by its own rule it stays, as before")
        move(M.PERSON, BOB)
        prices[HERB] = 500
        WowStub.state.quests = { { title = "Herbs", objectives = { { text = "Swiftthistle: 10/10", type = "item" } } } }
        ns.Fire("QUEST_LOG_UPDATE")
        assert.equal("keep", find(2452).result.action)
    end)

    -- Operator, 2026-12-28: "why am i still getting blocked from recategorizing an item? If im dragging it to a column
    -- please dont block me".
    it("a binding naming this character keeps its kind here, and a move goes past it, this visit", function()
        ns.Routes.Add((ns.PlayerName()), ALCHEMY)
        assert.equal("keep", find(2452).result.action)
        move(M.PERSON, BOB)
        local item = find(2452)
        assert.equal(BOB, item.result.to)
        assert.is_nil(M.AlwaysOffer(item, { kind = M.PERSON, to = BOB }), "no rule beside that binding would do it")
        assert.is_nil(M.AllOffer(item, BOB))
        ns.Fire("MAIL_CLOSED")
        assert.equal("keep", find(2452).result.action)
        assert.is_true(M.Always(M.AlwaysOffer((find(2452)), { kind = M.SELL })), "to be sold: a pin does")
        assert.equal("mail|ah", find(2452).result.action .. "|" .. find(2452).result.route)
    end)

    it("with no price source a move to be sold goes all the same", function()
        _G.Auctionator = nil
        move(M.SELL)
        local r = find(2452).result
        assert.equal("mail|ah", r.action .. "|" .. r.route)
        assert.is_nil(r.gain)
        assert.is_nil(M.AlwaysOffer(find(2452), { kind = M.SELL }), "an auction pin does nothing without prices")
    end)

    -- Operator, 2026-12-28: "it should work for any item i want to Bank".
    it("to the bank alt, to be sold or banked there, whether or not a profession keeps it", function()
        ns.Routes.Add((ns.PlayerName()), ALCHEMY)
        for _, professions in ipairs({ {}, { { index = 1, name = "Alchemy", rank = 1, maxRank = 75, skillLine = ALCHEMY } } }) do
            WowStub.state.professions = professions
            ns.Fire("SKILL_LINES_CHANGED")
            local own = find(2452).own
            assert.equal(#professions == 0, own.forMe ~= nil)
            assert.equal(#professions == 1, own.neededBy ~= nil)
            move(M.SELL)
            assert.equal("ah", find(2452).result.route)
            assert.is_true(ns.Held.Sells(find(2452).result), "for sale there")
            assert.is_false(ns.Held.Stores(find(2452).result))
            move(M.HOLD)
            local r = find(2452).result
            assert.equal("mail", r.action)
            assert.equal("bank", r.route)
            assert.is_nil(r.to)
            assert.is_true(ns.Held.Stores(r), "held there for this character")
            ns.Locks.ToggleItem(2452, HERB, "spec")
            assert.equal("keep", find(2452).result.action, "never a locked one")
            ns.Locks.ToggleItem(2452, HERB, "spec")
            ns.Fire("MAIL_CLOSED")
            assert.equal("keep", find(2452).result.action, "this visit only")
        end
    end)

    it("the vendor and the bank: it stays, tagged V or BH, through the mailbox closing, until it leaves the bags", function()
        move(M.VENDOR)
        local item = find(2452)
        assert.equal("keep", item.result.action)
        assert.equal("v", ns.BankAlt.Verdict(item))
        assert.is_nil(ns.Pins.Kind(2452), "no pin was made")
        ns.Fire("MAIL_CLOSED")
        assert.equal("v", ns.BankAlt.Verdict((find(2452))))
        move(M.BANK)
        assert.equal("here", ns.BankAlt.Verdict((find(2452))))
        local herbs = WowStub.state.bags[0][1]
        WowStub.setBag(0, 1, nil)
        find(2452)
        WowStub.setBag(0, 1, herbs)
        assert.equal("mail", find(2452).result.action, "a later stack follows its rule")
    end)

    it("the vendor's and the bank's move ends when the item leaves the bags, though no scan sees them without it (Codex review)", function()
        for _, kind in ipairs({ M.VENDOR, M.BANK }) do
            local herbs = WowStub.state.bags[0][1]
            move(kind)
            ns.Fire("MAIL_CLOSED")
            local real, scans = ns.Bags.Evaluate, 0
            ns.Bags.Evaluate = function(...) scans = scans + 1 return real(...) end
            ns.Fire("BAG_UPDATE_DELAYED")
            assert.is_true(M.Any(), "still in the bags: still there")
            WowStub.setBag(0, 1, nil)
            ns.Fire("BAG_UPDATE_DELAYED")
            assert.is_false(M.Any())
            ns.Bags.Evaluate = real
            WowStub.setBag(0, 1, herbs)
            assert.equal("mail", find(2452).result.action)
        end
    end)

    it("two spare bags alike in two rows: the move of one ends when either leaves, never handed to the next (Codex review)", function()
        local bag = find(2452) -- (a share as Bags' planBags makes it: the same link, a key of its own)
        local function fill(...)
            for i = 1, 3 do
                WowStub.setBag(1, i, select(i, ...) and WowStub.item(2452, "Swiftthistle", { count = 1, sell = 5 }) or nil)
            end
            ns.Fire("BAG_UPDATE_DELAYED")
        end
        WowStub.setBag(0, 1, nil)
        fill(true, true)
        M.Set({ { link = bag.link, pickKey = bag.link .. "#x" } }, { kind = M.BANK }, "moved")
        ns.Fire("MAIL_CLOSED")
        fill(true, true, true)
        assert.is_true(M.Any(), "one more: nothing left")
        fill(true, true)
        assert.is_false(M.Any())
    end)

    it("Undo never gives a new stack the move of one that has left; a saved rule's Undo stays (Codex review)", function()
        local herbs = WowStub.state.bags[0][1]
        move(M.BANK)
        M.Set({ (find(2452)) }, nil, "back on its own rule")
        ns.Fire("BAG_UPDATE_DELAYED")
        assert.truthy(M.UndoText(), "still in the bags: Undo stays")
        WowStub.setBag(0, 1, nil)
        ns.Fire("BAG_UPDATE_DELAYED")
        assert.is_nil(M.UndoText())
        WowStub.setBag(0, 1, herbs)
        assert.is_false(M.Undo())
        assert.is_false(M.Any())
        move(M.BAGS)
        assert.is_true(M.Always({ text = "locked", save = function() return function() end end }))
        WowStub.setBag(0, 1, nil)
        ns.Fire("BAG_UPDATE_DELAYED")
        assert.is_true(M.Saved())
    end)

    it("the vendor and the bank take what a pin made by hand takes: a failed price or a binding here holds mail, not these", function()
        ns.Routes.Add((ns.PlayerName()), ALCHEMY)
        prices[HERB] = "fail"
        for _, how in ipairs({ { M.VENDOR, ns.Pins.VENDOR, "v" }, { M.BANK, nil, "here" } }) do
            move(how[1])
            assert.equal(how[3], ns.BankAlt.Verdict((find(2452))))
            assert.equal("keep", find(2452).result.action)
            move(nil)
            M.Set({ (find(2452)) }, nil, "x")
            if how[2] then
                ns.Pins.Set(2452, HERB, how[2], "spec")
                assert.equal(how[3], ns.BankAlt.Verdict((find(2452))), "as the pin does")
                ns.Pins.Set(2452, HERB, nil, "spec")
            end
        end
    end)

    it("a player this account owes can be sent to with no payback idea for them (Codex review)", function()
        local real = ns.Ledger.Debts
        ns.Ledger.Debts = function() return { { name = "Wool Giver", net = 500 }, { name = BOB, net = 20 } } end
        finally(function() ns.Ledger.Debts = real end)
        local people = M.People(ns.Routes.Active())
        assert.equal("owed", M.Person(people, "Wool Giver").kind)
        assert.equal("friend", M.Person(people, BOB).kind, "the first kind")
        move(M.PERSON, "Wool Giver")
        assert.equal("Wool Giver", find(2452).result.to)
        ns.Ledger.Debts = function() return {} end
        ns.Bags.InputsChanged("spec")
        assert.is_nil(find(2452).result.to, "paid back: no board any more")
    end)

    it("the bag tooltip and the list's To: line say it was moved, not a binding", function()
        move(M.PERSON, BOB)
        local item, scan = find(2452)
        local _, line = ns.BankAlt.OtherLine(item)
        assert.equal("Goes to Bob Surname at the mailbox: you moved it there, this visit.", line)
        local lines = ns.MailWindow.Recipients(scan.totals, BANK_ALT, false, false)
        local note
        for _, l in ipairs(lines) do if l.name == BOB then note = l.note end end
        assert.truthy(note:find("what you moved there", 1, true))
    end)

    it("the bank alt: to sell or to bank there, only while it takes this visit's mail", function()
        ns.Pins.Set(2452, HERB, ns.Pins.VENDOR, "spec")
        assert.equal("keep", find(2452).result.action)
        move(M.HOLD)
        assert.equal("bank", find(2452).result.route, "past the pin, this visit")
        assert.is_nil(find(2452).result.to)
        move(M.SELL)
        assert.equal("ah", find(2452).result.route)
        assert.equal(ns.Pins.VENDOR, ns.Pins.Kind(2452), "the pin stays")
        ns.Bags.SkipBankAlt(true)
        assert.equal("keep", find(2452).result.action)
        assert.equal("v", ns.BankAlt.Verdict((find(2452))), "back on the pin")
    end)

    it("a move holds an item on a switched-off destination too: it is the player's own press", function()
        move(M.BAGS)
        assert.equal("keep", find(2452).result.action)
        assert.equal("you moved it to your bags", find(2452).result.reason)
    end)

    it("Undo takes the last move back, to the move before it; nothing moves during a send", function()
        move(M.PERSON, BOB)
        move(M.BAGS)
        assert.equal("moved", M.UndoText())
        assert.is_true(M.Undo())
        assert.equal(BOB, find(2452).result.to)
        assert.is_false(M.Undo(), "one step")
        local busy = ns.Mailer.Busy
        ns.Mailer.Busy = function() return true end
        assert.equal(0, move(M.BAGS))
        ns.Mailer.Busy = busy
    end)

    it("the list's switch, pressed after a move, is the later word", function()
        ns.Routes.Add(BOB, ALCHEMY)
        move(M.BAGS)
        local item = find(2452)
        ns.Routes.Choose(item, ns.Routes.Key(ALCHEMY, BOB), "spec")
        assert.equal(BOB, find(2452).result.to)
    end)

    describe("Always", function()
        local function offer(kind, to)
            local item = find(2452)
            return M.AlwaysOffer(item, { kind = kind, to = to })
        end

        it("a player: that profession's binding, and Undo takes it away again", function()
            local o = offer(M.PERSON, BOB)
            assert.is_false(M.Always(o), "two to choose from: nothing is saved by itself")
            assert.equal("all Alchemy materials", o.ask.all.text)
            assert.is_true(M.Always(o.ask.all))
            assert.truthy(ns.Routes.Get(ns.Routes.Key(ALCHEMY, BOB)))
            assert.equal("this item", offer(M.PERSON, BOB).text, "the profession's is there already")
            assert.is_true(M.Undo())
            assert.is_nil(ns.Routes.Get(ns.Routes.Key(ALCHEMY, BOB)))
        end)

        it("the vendor: its pin; the bags: the lock; Undo puts back what was there", function()
            M.Always(offer(M.VENDOR))
            assert.equal(ns.Pins.VENDOR, ns.Pins.Kind(2452))
            M.Undo()
            assert.is_nil(ns.Pins.Kind(2452))
            M.Always(offer(M.BAGS))
            assert.is_true(ns.Locks.IsItemLocked(2452))
            M.Undo()
            assert.is_false(ns.Locks.IsItemLocked(2452))
        end)

        it("banked on the alt or here: that is where it goes, whatever this character's pins do otherwise", function()
            local function banked(kind) return M.Always(offer(kind)) and find(2452).result end
            for _, mode in ipairs({ ns.Pins.BANK, ns.Pins.HERE }) do
                ns.Pins.SetMode(mode, "spec")
                local r = banked(M.HOLD)
                assert.equal("mail|bank", r.action .. "|" .. tostring(r.route))
                r = banked(M.BANK)
                assert.equal("here", ns.Valuation.Verdict({ result = r }))
                assert.is_true(M.Undo())
                assert.equal("mail", find(2452).result.action, "back on the pin before it")
                ns.Pins.Set(2452, "x", nil, "spec")
                assert.is_nil(ns.BankWhere.Get(2452), "nothing is left behind an unpinned item")
                ns.BankWhere.Set(2452, nil)
            end
        end)

        it("always sell this: an auction pin; one item has one rule", function()
            _G.Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function() return 400 end,
                GetAuctionAgeByItemLink = function() return 0 end } } }
            assert.is_true(M.Always(offer(M.PERSON, BOB).ask.just))
            assert.equal(BOB, find(2452).result.to)
            assert.is_true(M.Always(offer(M.SELL)))
            assert.equal(ns.Pins.SELL, ns.Pins.Kind(2452))
            local r = find(2452).result
            assert.equal("mail|ah", r.action .. "|" .. r.route)
            assert.is_nil(r.to)
            assert.is_nil(ns.Routes.Get(ns.Routes.Key("item:2452", BOB)), "its binding made way")
            assert.is_true(M.Undo())
            assert.is_nil(ns.Pins.Kind(2452))
            assert.equal(BOB, find(2452).result.to, "and is back")
            _G.Auctionator = nil
        end)
    end)

    it("with the switch off nothing moves by itself and items carry nothing more", function()
        setup(false)
        local item = find(2452)
        assert.is_nil(item.own)
        assert.is_false(M.Any())
    end)
end)
