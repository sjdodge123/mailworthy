-- Sending: one press mails everything to the saved bank alt in mails of 12
-- stacks, each slot re-checked right before attaching, money and COD zeroed,
-- the next mail chained on MAIL_SEND_SUCCESS; stops on failure, close, combat.
local loadAddon = require("spec.support.load_addon")

describe("mailer", function()
    local ns

    -- n different items, one stack each, priced well above vendor.
    local function fillBags(n)
        local prices = {}
        for i = 1, n do
            local bag, slot = math.floor((i - 1) / 20), (i - 1) % 20 + 1
            WowStub.state.numSlots[bag] = 20
            WowStub.setBag(bag, slot, WowStub.item(3000 + i, "Ore " .. i, { count = 5, sell = 5 }))
            prices[WowStub.link(3000 + i, "Ore " .. i)] = 500
        end
        _G.Auctionator = { API = { v1 = {
            GetAuctionPriceByItemLink = function(_, l) return prices[l] end,
            GetAuctionAgeByItemLink = function() return 0 end,
        } } }
    end

    local function items() return ns.Bags.Evaluate().mail end

    before_each(function()
        ns = loadAddon()
        ns.Fire("PLAYER_LOGIN")
        ns.Config.SetBankAlt("Roknua Themicrulah")
        MailFrame:Show()
        SendMailFrame:Show()
    end)
    after_each(function() _G.Auctionator = nil end)

    -- UX review, 2026-11-30: "Can't send: not in combat." read as the opposite.
    it("in combat it says so", function()
        fillBags(2)
        WowStub.state.inCombat = true
        assert.equal("you are in combat", ns.Mailer.Blocker("Roknua Themicrulah", ns.Mailer.Plan(items(), "Roknua Themicrulah")))
        assert.is_false(ns.Mailer.Start(items(), "Roknua Themicrulah"))
        assert.equal("Can't send: you are in combat.", ns.Mailer.Status())
        WowStub.state.inCombat = false
    end)

    it("plans 12 stacks per mail", function()
        fillBags(14)
        local plan = ns.Mailer.Plan(items())
        assert.equal(2, #plan)
        assert.equal(12, #plan[1].stacks)
        assert.equal(2, #plan[2].stacks)
    end)

    it("numbers each subject among the mails to the same recipient only (operator, 2026-11-18)", function()
        local mails = {
            { to = "Roknua Themicrulah" },
            { to = "Bob Surname", what = "Enchanting materials" },
            { to = "Ann Herbal", what = "Herbalism materials" },
            { to = "Bob Surname", returning = true },
            { to = "Ann Herbal", what = "Herbalism materials" },
            { to = "ann herbal", returning = true },
            { to = "Cid Smith-Classic Beta PvP" },
            { to = "Cid Smith", what = "Blacksmithing materials" },
        }
        local subjects = {}
        for i = 1, #mails do subjects[i] = ns.Mailer.Subject(mails, i) end
        assert.same({
            "Mailworthy",
            "Mailworthy 1/2: Enchanting materials",
            "Mailworthy 1/3: Herbalism materials",
            "Mailworthy 2/2: returned to you",
            "Mailworthy 2/3: Herbalism materials",
            "Mailworthy 3/3: returned to you",
            "Mailworthy 1/2",                                -- a realm suffix is the same player
            "Mailworthy 2/2: Blacksmithing materials",
        }, subjects)
    end)

    it("one press sends every mail to the bank alt, chained on MAIL_SEND_SUCCESS, with no money", function()
        fillBags(14)
        WowStub.state.money = 12345 -- e.g. typed into the mail window earlier
        assert.is_true(ns.Mailer.Start(items(), ns.Config.BankAlt()))
        WowStub.runTimers()
        local sent = WowStub.state.sent
        assert.equal(1, #sent)
        assert.same({ name = "Roknua Themicrulah", subject = "Mailworthy 1/2", body = "", count = 12, money = 0, cod = 0 },
            sent[1])
        assert.same({ "cod 0", "money 0", "send" }, WowStub.state.moneyCalls)
        ns.Fire("MAIL_SEND_SUCCESS")
        WowStub.runTimers()
        assert.equal(2, #sent)
        assert.equal("Mailworthy 2/2", sent[2].subject)
        assert.equal(2, sent[2].count)
        ns.Fire("MAIL_SEND_SUCCESS")
        WowStub.runTimers()
        assert.is_false(ns.Mailer.Busy())
        assert.equal("Sent 2 mail(s), 14 stacks, to Roknua Themicrulah.", ns.Mailer.Status())
        local record = MailworthyDB.mailed[3001]
        assert.equal("ah", record.route)
        assert.is_nil(record.listRoute)
        assert.equal("Rettana Quilwrit", record.from)
        assert.equal("Roknua Themicrulah", record.to)
    end)

    it("a banked item's record keeps the route it would have been listed for", function()
        fillBags(1)
        local plan = items()
        plan[1].result.route, plan[1].result.listRoute = "bank", "ah"
        assert.is_true(ns.Mailer.Start(plan, ns.Config.BankAlt()))
        WowStub.runTimers()
        ns.Fire("MAIL_SEND_SUCCESS")
        WowStub.runTimers()
        local record = MailworthyDB.mailed[plan[1].itemID]
        assert.equal("bank", record.route)
        assert.equal("ah", record.listRoute)
    end)

    it("re-checks each slot right before attaching and skips anything that changed", function()
        fillBags(4)
        local plan = items()
        WowStub.state.bags[0][1].stackCount = 3                                  -- count changed
        WowStub.setBag(0, 2, WowStub.item(9999, "Something Else", { count = 5 })) -- a different item
        WowStub.state.bags[0][3].isBound = true                                   -- now bound
        ns.Locks.ToggleItem(3004, "link", "spec")                                 -- locked meanwhile
        ns.Mailer.Start(plan, ns.Config.BankAlt())
        WowStub.runTimers()
        assert.equal(0, #WowStub.state.sent, "nothing left to attach: nothing sent")
        assert.equal(4, ns.Mailer.state.skipped)
        assert.is_false(ns.Mailer.Busy())
    end)

    -- Operator, 2026-12-06 ("Yes, tighten it"): right before SendMail the tab must carry exactly the stacks
    -- this mail attached, item and count; before, only their number was compared.
    describe("what is attached is what the mail attached", function()
        local useItem, hasItem, linkOf

        before_each(function()
            useItem, hasItem, linkOf = C_Container.UseContainerItem, _G.HasSendMailItem, _G.GetSendMailItemLink
        end)
        after_each(function()
            C_Container.UseContainerItem, _G.HasSendMailItem, _G.GetSendMailItemLink = useItem, hasItem, linkOf
        end)

        -- The game takes the call and attaches nothing (no error): this stack never reaches the tab.
        local function neverAttaches(bag, slot)
            C_Container.UseContainerItem = function(b, s, ...)
                if b == bag and s == slot then return end
                return useItem(b, s, ...)
            end
        end

        -- As another addon's button does it (Alts Forever's Pack): through the cursor, into a free slot.
        local function attachByHand(bag, slot, item)
            WowStub.setBag(bag, slot, item)
            C_Container.PickupContainerItem(bag, slot)
            ClickSendMailItemButton(#WowStub.state.attached + 1)
        end

        local function assertNothingSent(words)
            assert.equal(0, #WowStub.state.sent, "nothing sent")
            assert.equal(0, #WowStub.state.attached, "the attachments are given back")
            assert.is_false(ns.Mailer.Busy())
            assert.truthy(ns.Mailer.Status():find(words, 1, true), ns.Mailer.Status())
            assert.truthy(ns.Mailer.Status():find("nothing sent", 1, true), ns.Mailer.Status())
        end

        it("another item in place of a stack that didn't attach: nothing sent", function()
            fillBags(3)
            local plan = items()
            neverAttaches(0, 2)
            assert.is_true(ns.Mailer.Start(plan, ns.Config.BankAlt()))
            attachByHand(1, 1, WowStub.item(9999, "Strange Ore", { count = 5, sell = 5 }))
            assert.equal(3, #WowStub.state.attached, "the same number of stacks as the mail attached")
            WowStub.runTimers()
            assertNothingSent("mail 1: Strange Ore x5 is attached and isn't one of this mail's stacks")
        end)

        it("another stack of a previewed item, with a different count: nothing sent", function()
            fillBags(3)
            local plan = items()
            neverAttaches(0, 2)
            ns.Mailer.Start(plan, ns.Config.BankAlt())
            attachByHand(1, 1, WowStub.item(3002, "Ore 2", { count = 3, sell = 5 }))
            WowStub.runTimers()
            assertNothingSent("mail 1: Ore 2 x3 is attached and isn't one of this mail's stacks")
        end)

        it("a stack attached on top of the mail's own: nothing sent", function()
            fillBags(3)
            ns.Mailer.Start(items(), ns.Config.BankAlt())
            attachByHand(1, 1, WowStub.item(9999, "Strange Ore", { count = 5, sell = 5 }))
            WowStub.runTimers()
            assertNothingSent("mail 1: 4 attached, expected 3")
        end)

        it("a slot the game doesn't describe: nothing goes on what can't be checked", function()
            fillBags(3)
            ns.Mailer.Start(items(), ns.Config.BankAlt())
            WowStub.state.sendUnread = { [2] = true }
            WowStub.runTimers()
            assertNothingSent("mail 1: Mailworthy can't read what is attached in slot 2")
        end)

        it("names the game hasn't loaded yet don't hold a mail", function()
            fillBags(3)
            WowStub.state.sendNames = false
            assert.is_true(ns.Mailer.Start(items(), ns.Config.BankAlt()))
            WowStub.runTimers()
            assert.equal(1, #WowStub.state.sent)
            assert.equal(3, WowStub.state.sent[1].count)
        end)

        -- Codex review, 2026-12-06: a random-suffix green shares its item ID with the one the list kept.
        it("another variant of a previewed item (same item ID and count, another suffix): nothing sent", function()
            fillBags(3)
            local bear = "|cff1eff00|Hitem:3002:0:0:0:0:0:1200:77|h[Ore 2 of the Bear]|h|r"
            local eagle = "|cff1eff00|Hitem:3002:0:0:0:0:0:850:78|h[Ore 2 of the Eagle]|h|r"
            WowStub.state.bags[0][2].hyperlink = bear
            local api = Auctionator.API.v1
            local price = api.GetAuctionPriceByItemLink
            api.GetAuctionPriceByItemLink = function(a, l) return l == bear and 500 or price(a, l) end
            local plan = items()
            assert.equal(3, #plan, "the Bear variant is on the list")
            neverAttaches(0, 2)
            ns.Mailer.Start(plan, ns.Config.BankAlt())
            local other = WowStub.item(3002, "Ore 2", { count = 5, sell = 5 })
            other.hyperlink = eagle
            attachByHand(1, 1, other)
            WowStub.runTimers()
            assertNothingSent("mail 1: Ore 2 of the Eagle x5 is attached and isn't one of this mail's stacks")
        end)

        it("a client without GetSendMailItemLink: the item ID and the count decide, and the mail goes", function()
            _G.GetSendMailItemLink = nil
            fillBags(3)
            assert.is_true(ns.Mailer.Start(items(), ns.Config.BankAlt()))
            WowStub.runTimers()
            assert.equal(1, #WowStub.state.sent)
            assert.equal(3, WowStub.state.sent[1].count)
        end)

        -- Codex review, 2026-12-06: without the game's word on which slots are used, a used slot it
        -- describes no other way went unseen, and the mail went with it.
        it("a client without HasSendMailItem: Send is refused, nothing is attached", function()
            _G.HasSendMailItem = nil
            fillBags(3)
            assert.equal("this game client doesn't say what a mail carries",
                ns.Mailer.Blocker(ns.Config.BankAlt(), ns.Mailer.Plan(items(), ns.Config.BankAlt())))
            assert.is_false(ns.Mailer.Start(items(), ns.Config.BankAlt()))
            assert.equal(0, #WowStub.state.attached)
            WowStub.runTimers()
            assert.equal(0, #WowStub.state.sent)
        end)

        it("HasSendMailItem raising mid-run, with a stack it alone would have shown: nothing sent", function()
            fillBags(3)
            ns.Mailer.Start(items(), ns.Config.BankAlt())
            attachByHand(1, 1, WowStub.item(9999, "Strange Ore", { count = 5, sell = 5 }))
            WowStub.state.sendUnread = { [4] = true } -- GetSendMailItem says nothing about the extra stack
            _G.HasSendMailItem = function() error("gone") end
            WowStub.runTimers()
            assertNothingSent("mail 1: Mailworthy can't read the Send Mail tab")
        end)

        -- Codex review, 2026-12-06: an emptied tab was "nothing attached, skipped", and the next mail went.
        it("the mail's stacks taken off the tab before it goes: the run stops, the next mail isn't sent", function()
            fillBags(13)
            ns.Mailer.Start(items(), ns.Config.BankAlt())
            assert.equal(12, #WowStub.state.attached)
            ClearSendMail()
            WowStub.runTimers()
            assertNothingSent("mail 1: 0 attached, expected 12")
            WowStub.runTimers()
            assert.equal(0, #WowStub.state.sent, "no second mail")
        end)

        it("Mismatch (pure): each planned stack once, an item that doesn't stack is one of it", function()
            local planned = { { itemID = 3001, count = 5 }, { itemID = 3001, count = 5 }, { itemID = 2901, count = 1 } }
            local function now(...)
                local list = {}
                for i, pair in ipairs({ ... }) do list[i] = { slot = i, itemID = pair[1], count = pair[2], name = pair[3] } end
                return list
            end
            assert.is_nil(ns.Mailer.Mismatch(planned, now({ 2901, 0 }, { 3001, 5 }, { 3001, 5 })), "any order; 0 reads as one")
            assert.equal("Ore 1 x5 is attached and isn't one of this mail's stacks",
                ns.Mailer.Mismatch({ planned[1], planned[3], { itemID = 3002, count = 5 } },
                    now({ 3001, 5, "Ore 1" }, { 3001, 5, "Ore 1" }, { 2901, 1 })), "a planned stack counts once")
            assert.equal("item 3001 x4 is attached and isn't one of this mail's stacks",
                ns.Mailer.Mismatch(planned, now({ 3001, 5 }, { 3001, 4 }, { 2901, 1 })), "no name: the item ID")
            assert.equal("Mailworthy can't read what is attached in slot 2",
                ns.Mailer.Mismatch(planned, now({ 3001, 5 }, { 3001, nil }, { 2901, 1 })), "no count")
            assert.equal("2 attached, expected 3", ns.Mailer.Mismatch(planned, now({ 3001, 5 }, { 3001, 5 })))
            assert.equal("Mailworthy can't read the Send Mail tab", ns.Mailer.Mismatch(planned, nil))
        end)

        it("Mismatch and Variant (pure): the slot's link, when the game gives one, must be the planned variant", function()
            local function link(suffix, unique)
                return "|cff1eff00|Hitem:15248:0:0:0:0:0:" .. suffix .. ":" .. unique .. ":8|h[Claymore]|h|r"
            end
            assert.equal("15248:0:0:0:0:0:1200", ns.Mailer.Variant(link(1200, 77)))
            assert.equal(ns.Mailer.Variant(link(1200, 77)), ns.Mailer.Variant(link(1200, 99)), "the fields after the suffix don't count")
            assert.equal("3001:0:0:0:0:0:0", ns.Mailer.Variant("|cffffffff|Hitem:3001::::::::8:::::|h[Ore 1]|h|r"), "empty fields are 0")
            assert.is_nil(ns.Mailer.Variant(nil))
            assert.is_nil(ns.Mailer.Variant("Ore 1"))
            local bear, eagle = { itemID = 15248, count = 1, link = link(1200, 77) }, { itemID = 15248, count = 1, link = link(850, 78) }
            local function slot(i, l) return { slot = i, itemID = 15248, count = 1, name = "Claymore", link = l } end
            assert.is_nil(ns.Mailer.Mismatch({ bear }, { slot(1, link(1200, 5)) }))
            assert.equal("Claymore x1 is attached and isn't one of this mail's stacks",
                ns.Mailer.Mismatch({ bear }, { slot(1, eagle.link) }))
            assert.is_nil(ns.Mailer.Mismatch({ bear }, { slot(1, nil) }), "no link for the slot: the item ID and count decide")
            assert.is_nil(ns.Mailer.Mismatch({ bear, eagle }, { slot(1, nil), slot(2, bear.link) }),
                "a slot without a link takes what the slots with one left")
            assert.equal("Claymore x1 is attached and isn't one of this mail's stacks",
                ns.Mailer.Mismatch({ bear, eagle }, { slot(1, bear.link), slot(2, bear.link) }), "each planned stack once")
            -- Codex review, 2026-12-06: a slot without a link took the only stack the Eagle could be.
            local plain = { itemID = 15248, count = 1 }
            assert.is_nil(ns.Mailer.Mismatch({ plain, bear }, { slot(1, nil), slot(2, eagle.link) }),
                "the slot with a link first: the Eagle is the stack without one, the other slot the Bear")
            assert.is_nil(ns.Mailer.Mismatch({ plain, bear }, { slot(1, eagle.link), slot(2, nil) }), "in either order")
            assert.equal("Claymore x1 is attached and isn't one of this mail's stacks",
                ns.Mailer.Mismatch({ bear, bear }, { slot(1, nil), slot(2, eagle.link) }), "no stack the Eagle can be")
        end)
    end)

    it("won't start without a bank alt, on the bank alt, off the Send Mail tab, in combat or with nothing to mail", function()
        fillBags(2)
        local list = items()
        assert.is_false(ns.Mailer.Start(list, nil))
        assert.truthy(ns.Mailer.Status():find("no bank alt", 1, true))
        assert.is_false(ns.Mailer.Start(list, "rettana quilwrit"))
        assert.truthy(ns.Mailer.Status():find("this character is the bank alt", 1, true))
        SendMailFrame:Hide()
        assert.is_false(ns.Mailer.Start(list, "Roknua Themicrulah"))
        assert.truthy(ns.Mailer.Status():find("Send Mail tab", 1, true))
        SendMailFrame:Show()
        WowStub.state.inCombat = true
        assert.is_false(ns.Mailer.Start(list, "Roknua Themicrulah"))
        WowStub.state.inCombat = false
        assert.is_false(ns.Mailer.Start({}, "Roknua Themicrulah"))
        assert.equal(0, #WowStub.state.sent)
    end)

    it("stops on MAIL_FAILED and gives the attachments back", function()
        fillBags(14)
        ns.Mailer.Start(items(), ns.Config.BankAlt())
        WowStub.runTimers()
        ns.Fire("MAIL_FAILED")
        assert.is_false(ns.Mailer.Busy())
        assert.truthy(ns.Mailer.Status():find("MAIL_FAILED", 1, true))
        ns.Fire("MAIL_SEND_SUCCESS")
        WowStub.runTimers()
        assert.equal(1, #WowStub.state.sent, "no second mail after a failure")
    end)

    it("stops when the mailbox closes, at combat, or with no answer in 10 s", function()
        fillBags(14)
        ns.Mailer.Start(items(), ns.Config.BankAlt())
        WowStub.runTimers()
        ns.Fire("MAIL_CLOSED")
        assert.is_false(ns.Mailer.Busy())

        ns.Mailer.Start(items(), ns.Config.BankAlt())
        ns.Fire("PLAYER_REGEN_DISABLED")
        assert.is_false(ns.Mailer.Busy())

        WowStub.runTimers()
        assert.equal(1, #WowStub.state.sent, "a stopped run's pending timer sends nothing")
        assert.equal(0, #WowStub.state.attached, "stopping gives the attachments back")

        ns.Mailer.Start(items(), ns.Config.BankAlt())
        WowStub.runTimers(10)
        assert.is_false(ns.Mailer.Busy())
        assert.truthy(ns.Mailer.Status():find("no answer", 1, true))
    end)

    -- Codex review of the realm fallback, 2026-11-20: a realm name the game supplies after Send must
    -- not move the mail's ledger entry to another realm's ledger, even for a mail confirmed after the
    -- run was stopped (the handler clears "pending" before it writes the ledger).
    it("a mail confirmed after the mailbox closed is logged under the visit's realm", function()
        MailworthyCharDB.realm, MailworthyDB.characters, MailworthyDB.realmIDs = nil, {}, {}
        WowStub.state.realm, WowStub.state.guid = "", "Player-91-0ABCDEF0"
        ns.Fire("PLAYER_LOGIN")
        ns.Config.SetBankAlt("Roknua Themicrulah") -- this unnamed realm's bank alt
        ns.Fire("MAIL_SHOW")
        assert.equal("#91|Alliance", (ns.Util.RealmKey()))
        fillBags(3)
        ns.Mailer.Start(items(), ns.Config.BankAlt())
        WowStub.runTimers()
        assert.equal(1, #WowStub.state.sent, "the mail is with the game")
        WowStub.state.realm = "Classic Beta PvP" -- the game names the realm now
        ns.Fire("MAIL_CLOSED")
        WowStub.runTimers()
        assert.is_false(ns.Mailer.Busy())
        ns.Fire("MAIL_SEND_SUCCESS") -- the game's answer, after the stop
        local function sentIn(key)
            local n = 0
            for _, e in ipairs(((MailworthyDB.ledger or {})[key] or {}).log or {}) do
                if e.dir == "sent" then n = n + 1 end
            end
            return n
        end
        assert.equal(1, sentIn("#91|Alliance"), "logged where the visit's other entries are")
        assert.equal(0, sentIn("Classic Beta PvP|Alliance"))
        assert.equal("Classic Beta PvP|Alliance", (ns.Util.RealmKey()), "and the realm is asked again afterwards")
    end)

    it("forgets mail records after 30 days", function()
        MailworthyDB.mailed = { [1] = { at = 1000 }, [2] = { at = WowStub.state.serverTime } }
        ns.Mailer.Prune(WowStub.state.serverTime)
        assert.is_nil(MailworthyDB.mailed[1])
        assert.truthy(MailworthyDB.mailed[2])
    end)
end)
