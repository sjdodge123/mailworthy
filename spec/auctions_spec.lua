-- Auctions.lua and Valuation.Own (operator, 2026-12-03: "can we keep a tracker of how many times we
-- posted an item and had it expire and then change our recommendation of ah vs V based on that data?";
-- picks: "Expected gain", "3" finished auctions, "30 days", "not worth it: 0 of your 3 auctions sold").
local loadAddon = require("spec.support.load_addon")

local AH = "Alliance Auction House"
local EXPIRED = "Auction expired: %s"
local LINEN = { id = 2589, name = "Linen Cloth" }
local ROBES = { id = 6515, name = "Spellbinder Robes" }
local DAY = 86400

describe("auction history", function()
    local ns, A

    before_each(function()
        ns = loadAddon()
        ns.Fire("PLAYER_LOGIN")
        A = ns.Auctions
    end)

    --- An expired auction's mail at inbox index 1: the item back, no invoice, no reply.
    local function expiryMail(it, count, o)
        o = o or {}
        WowStub.state.invoices = {}
        WowStub.state.inbox = { { sender = o.sender or AH, subject = o.subject or EXPIRED:format(it.name),
            canReply = o.canReply == true, returned = o.returned, cod = o.cod, daysLeft = o.daysLeft or 29.9,
            items = { { itemID = it.id, name = it.name, count = count or 1 } } } }
    end

    --- A sale's mail at inbox index 1: money and an invoice, no item.
    local function saleMail(it, count, o)
        o = o or {}
        WowStub.state.inbox = { { sender = AH, subject = "Auction successful: " .. it.name, canReply = false,
            money = o.money or 760, daysLeft = o.daysLeft or 29.9, items = {} } }
        WowStub.state.invoices = { { type = o.type or "seller", item = it.name, player = "Buyer", bid = 800, buyout = 800,
            deposit = 144, cut = 40, count = count or 1 } }
    end

    local function takeItem(it)
        TakeInboxItem(1, 1)
        ns.Fire("MAIL_SUCCESS", it.id)
    end

    local function takeMoney()
        TakeInboxMoney(1)
        ns.Fire("MAIL_SUCCESS")
    end

    local function expire(it, times, count)
        for i = 1, times do
            expiryMail(it, count, { daysLeft = 29.9 - i / 1000 })
            takeItem(it)
        end
    end

    local function sell(it, times, count)
        for i = 1, times do
            saleMail(it, count, { daysLeft = 29.9 - i / 1000 })
            takeMoney()
        end
    end

    describe("the subject of an expired auction's mail (pure)", function()
        it("names its item, whatever the locale's word order; nothing else is one", function()
            assert.equal("Linen Cloth", A.ItemInSubject("Auction expired: Linen Cloth", EXPIRED))
            assert.equal("Linen Cloth", A.ItemInSubject("Auktion abgelaufen: Linen Cloth", "Auktion abgelaufen: %s"))
            assert.equal("Linen Cloth", A.ItemInSubject("Linen Cloth (expired)", "%1$s (expired)"))
            assert.equal("Plans: Golden Scale (x2) 100%", A.ItemInSubject("Auction expired: Plans: Golden Scale (x2) 100%", EXPIRED))
            assert.is_nil(A.ItemInSubject("Auction cancelled: Linen Cloth", EXPIRED))
            assert.is_nil(A.ItemInSubject("Auction successful: Linen Cloth", EXPIRED))
            assert.is_nil(A.ItemInSubject("re: Auction expired: Linen Cloth", EXPIRED))
            assert.is_nil(A.ItemInSubject("Auction expired: ", EXPIRED))
        end)

        it("no format (the client has no such string), or one that names no item: never a match", function()
            assert.is_nil(A.ItemInSubject("Auction expired: Linen Cloth", nil))
            assert.is_nil(A.ItemInSubject("Auction expired: Linen Cloth", ""))
            assert.is_nil(A.ItemInSubject("Auction expired", "Auction expired"))
            assert.is_nil(A.ItemInSubject(nil, EXPIRED))
        end)
    end)

    describe("what a taken mail says (pure)", function()
        local expiry = { subject = "Auction expired: Linen Cloth", system = true, cod = 0 }

        it("a sale invoice's money is a sale; a pending one, a purchase, or no money isn't", function()
            assert.equal("sold", A.Kind({ invoice = "seller", system = true, cod = 0 }, { money = 760 }, EXPIRED))
            assert.is_nil(A.Kind({ invoice = "seller_temp_invoice", system = true }, { money = 760 }, EXPIRED))
            assert.is_nil(A.Kind({ invoice = "buyer", system = true }, { money = 12 }, EXPIRED))
            assert.is_nil(A.Kind({ invoice = "seller", system = true }, { money = 0 }, EXPIRED))
            assert.is_nil(A.Kind({ system = true, subject = "Outbid on Linen Cloth" }, { money = 500 }, EXPIRED))
        end)

        it("the item of an expiry mail is an expiry; a player's mail with that subject, a returned or COD one isn't", function()
            assert.equal("expired", A.Kind(expiry, { item = { itemID = 2589 } }, EXPIRED))
            assert.is_nil(A.Kind({ subject = expiry.subject, system = false }, { item = { itemID = 2589 } }, EXPIRED),
                "a player can write that subject")
            assert.is_nil(A.Kind({ subject = expiry.subject, system = true, returned = true }, { item = {} }, EXPIRED))
            assert.is_nil(A.Kind({ subject = expiry.subject, system = true, cod = 5 }, { item = {} }, EXPIRED))
            assert.is_nil(A.Kind({ subject = "Auction cancelled: Linen Cloth", system = true }, { item = {} }, EXPIRED),
                "a cancelled auction: the player took it down")
            assert.is_nil(A.Kind({ subject = "Auction won: Linen Cloth", system = true, invoice = "buyer" }, { item = {} }, EXPIRED))
            assert.is_nil(A.Kind(expiry, { item = {} }, nil), "no subject format on this client")
        end)
    end)

    describe("counting, as the mail is taken", function()
        it("an expired auction is counted once its item is taken, and only once", function()
            expiryMail(LINEN, 20)
            assert.is_nil(A.For(LINEN.name), "in the inbox, not taken: nothing yet")
            TakeInboxItem(1, 1)
            TakeInboxItem(1, 1) -- a second click before the server answers
            assert.is_nil(A.For(LINEN.name), "not before the game confirms the take")
            ns.Fire("MAIL_SUCCESS", LINEN.id)
            assert.same({ sold = 0, expired = 1, soldUnits = 0, expiredUnits = 20, days = 30 }, A.For(LINEN.name))
            assert.same(A.For(LINEN.name), A.For(WowStub.link(LINEN.id, LINEN.name)), "by link, as the scan asks")
            assert.equal(LINEN.id, A.Store()["linen cloth"].id)
        end)

        it("a take the game refused is not counted", function()
            expiryMail(LINEN, 20)
            TakeInboxItem(1, 1)
            ns.Fire("MAIL_FAILED", LINEN.id)
            assert.is_nil(A.For(LINEN.name))
        end)

        -- Codex review, 2026-12-03: MAIL_FAILED may carry no item ID; the refused take stayed waiting and the
        -- mailbox closing counted it.
        it("a take the game refused without naming the item is not counted, at the close neither", function()
            expiryMail(LINEN, 20)
            TakeInboxItem(1, 1)
            ns.Fire("MAIL_FAILED")
            assert.equal(0, (ns.Ledger.Pending()))
            ns.Fire("MAIL_CLOSED")
            assert.is_nil(A.For(LINEN.name))
            assert.equal(0, #ns.Ledger.Store().log, "the ledger doesn't log it as taken either")
        end)

        -- Codex review, 2026-12-03: a commodity comes back as one mail with a stack per attachment.
        it("an expired auction that comes back as several stacks in one mail is one expiry", function()
            local function twoStacks()
                expiryMail(LINEN, 20)
                table.insert(WowStub.state.inbox[1].items, { itemID = LINEN.id, name = LINEN.name, count = 20 })
            end
            twoStacks()
            AutoLootMailItem(1) -- Open All
            ns.Fire("MAIL_SUCCESS", LINEN.id)
            ns.Fire("MAIL_SUCCESS", LINEN.id)
            assert.same({ sold = 0, expired = 1, soldUnits = 0, expiredUnits = 40, days = 30 }, A.For(LINEN.name))
            twoStacks() -- its twin, posted with it: stack by stack, by hand
            TakeInboxItem(1, 1)
            ns.Fire("MAIL_SUCCESS", LINEN.id)
            TakeInboxItem(1, 2)
            ns.Fire("MAIL_SUCCESS", LINEN.id)
            assert.same({ 2, 80 }, { A.For(LINEN.name).expired, A.For(LINEN.name).expiredUnits })
        end)

        it("two expired auctions of one item, a stack each, are two expiries", function()
            expire(LINEN, 2, 20)
            assert.same({ 2, 40 }, { A.For(LINEN.name).expired, A.For(LINEN.name).expiredUnits })
        end)

        it("Open All (AutoLootMailItem): one expiry, one sale, each once", function()
            expiryMail(LINEN, 20)
            AutoLootMailItem(1)
            ns.Fire("MAIL_SUCCESS", LINEN.id)
            saleMail(LINEN, 5)
            AutoLootMailItem(1)
            ns.Fire("MAIL_SUCCESS")
            assert.same({ sold = 1, expired = 1, soldUnits = 5, expiredUnits = 20, days = 30 }, A.For(LINEN.name))
        end)

        it("a sale is counted when its money is taken; a pending invoice and a purchase never", function()
            saleMail(LINEN, 20)
            takeMoney()
            assert.same({ sold = 1, expired = 0, soldUnits = 20, expiredUnits = 0, days = 30 }, A.For(LINEN.name))
            saleMail(LINEN, 20, { type = "seller_temp_invoice" })
            takeMoney()
            saleMail(LINEN, 20, { type = "buyer" })
            takeMoney()
            assert.equal(1, A.For(LINEN.name).sold)
        end)

        it("a mail unanswered when the mailbox closes did happen (as the ledger counts it)", function()
            expiryMail(LINEN, 20)
            TakeInboxItem(1, 1)
            ns.Fire("MAIL_CLOSED")
            assert.equal(1, A.For(LINEN.name).expired)
        end)

        it("a player's mail with the same subject, a cancelled auction and a friend's mail count nothing", function()
            expiryMail(LINEN, 20, { sender = "Bob Surname", canReply = true })
            takeItem(LINEN)
            expiryMail(LINEN, 20, { subject = "Auction cancelled: Linen Cloth" })
            takeItem(LINEN)
            expiryMail(LINEN, 20, { subject = "mats", sender = "Bob Surname", canReply = true })
            takeItem(LINEN)
            assert.is_nil(A.For(LINEN.name))
            assert.is_nil(MailworthyDB.auctions)
        end)

        it("the ledger still logs the mail as system mail, and owes nobody for it", function()
            expire(LINEN, 1, 20)
            local log = ns.Ledger.Store().log
            assert.equal(1, #log)
            assert.is_true(log[1].system)
            assert.same({}, ns.Ledger.Debts())
        end)

        it("with the mail ledger switched off, the auctions are still counted and the ledger logs nothing", function()
            MailworthyDB.features = { ledger = false }
            ns = loadAddon({ db = MailworthyDB, charDB = MailworthyCharDB })
            ns.Fire("PLAYER_LOGIN")
            A = ns.Auctions
            expire(LINEN, 2, 20)
            sell(LINEN, 1, 20)
            assert.equal(2, A.For(LINEN.name).expired)
            assert.equal(1, A.For(LINEN.name).sold)
            assert.equal(0, #ns.Util.Table(ns.Ledger.Store().log))
        end)

        it("switched off (/mw feature auctionHistory off): nothing counted, nothing read", function()
            expire(LINEN, 3, 20)
            ns.HandleSlash("feature auctionHistory off")
            assert.is_nil(A.For(LINEN.name), "what was counted isn't read")
            expire(LINEN, 1, 20)
            ns.HandleSlash("feature auctionHistory on")
            assert.equal(3, A.For(LINEN.name).expired, "and nothing was counted meanwhile")
        end)

        it("a client without the expiry subject: nothing is counted or read, sales neither (they'd look like 100%)", function()
            local format = _G.AUCTION_EXPIRED_MAIL_SUBJECT
            finally(function() _G.AUCTION_EXPIRED_MAIL_SUBJECT = format end)
            _G.AUCTION_EXPIRED_MAIL_SUBJECT = nil
            assert.is_false(A.Tracking())
            expire(LINEN, 1, 20)
            sell(LINEN, 3, 20)
            assert.is_nil(A.For(LINEN.name))
            assert.is_nil(MailworthyDB.auctions)
            assert.truthy(A.ReportLines()[1]:find("expiry subject NOT FOUND", 1, true))
        end)
    end)

    describe("the store", function()
        it("is the account's, per realm and faction: another character there reads it, another realm doesn't", function()
            expire(LINEN, 3, 20)
            assert.truthy(MailworthyDB.auctions["Classic Beta PvP|Alliance"]["linen cloth"])
            WowStub.state.player = "Other Alt"
            assert.equal(3, A.For(LINEN.name).expired)
            local realm = WowStub.state.realm
            finally(function() WowStub.state.realm = realm end)
            WowStub.state.realm = "Another Realm"
            ns.Characters.ReleaseRealm()
            assert.is_nil(A.For(LINEN.name))
        end)

        it("remembers an outcome 30 days, then forgets it; the login prune drops it", function()
            expire(LINEN, 2, 20)
            WowStub.state.serverTime = WowStub.state.serverTime + 20 * DAY
            sell(LINEN, 1, 20)
            assert.same({ 1, 2 }, { A.For(LINEN.name).sold, A.For(LINEN.name).expired })
            WowStub.state.serverTime = WowStub.state.serverTime + 10 * DAY
            assert.same({ 1, 0 }, { A.For(LINEN.name).sold, A.For(LINEN.name).expired }, "the expiries are 30 days old")
            assert.is_true(A.Prune() >= 1)
            local days = 0
            for _ in pairs(A.Store()["linen cloth"].days) do days = days + 1 end
            assert.equal(1, days)
            WowStub.state.serverTime = WowStub.state.serverTime + 20 * DAY
            assert.is_nil(A.For(LINEN.name))
            A.Prune()
            assert.is_nil(A.Store()["linen cloth"], "an item with nothing left is dropped")
        end)

        it("/mw report says whether it is on, the subject it reads and what it holds", function()
            expire(LINEN, 2, 20)
            sell(ROBES, 1)
            assert.equal('auction history: on; expiry subject "Auction expired: %s"; 2 item(s), 1 sold, 2 expired in 30 days',
                A.ReportLines()[1])
            assert.truthy(ns.Report.Build():find("auction history: on", 1, true))
        end)

        it("the texts: a reason's count and a tooltip's sentence", function()
            assert.equal("0 of your 3 auctions sold", A.OfText(0, 3))
            assert.equal("1 of your 1 auction sold", A.OfText(1, 0))
            assert.equal("Your auctions: 0 sold, 3 expired (30 days).", A.Text({ sold = 0, expired = 3, days = 30 }))
            assert.equal("", A.Text(nil))
            assert.equal("", A.Text({ sold = 0, expired = 0 }))
        end)
    end)

    -- The numbers put to the operator (2026-12-03): a green, vendor 2s 50c, auction price 8s, the 24h
    -- deposit 1s 44c, postage 30c; today +4s 8c, always AH.
    describe("in the verdict (Valuation.Own; the operator's table)", function()
        local V, S

        local function green(sold, expired, o)
            local t = { link = "[Green]", itemID = 6515, count = 1, stacks = 1, quality = 2, classID = 4, vendor = 250,
                auctions = (sold or expired) and { sold = sold or 0, expired = expired or 0 } or nil }
            for k, v in pairs(o or {}) do t[k] = v end
            return t
        end

        before_each(function()
            V = ns.Valuation
            S = V.Settings(nil, false)
        end)

        it("no history, or fewer than 3 finished auctions: today's rule, +4s 8c", function()
            for _, item in ipairs({ green(), green(0, 2), green(1, 1), green(2, 0) }) do
                local r = V.Evaluate(item, { ah = 800, age = 0 }, S)
                assert.equal("mail", r.action)
                assert.equal(408, r.gain)
                assert.equal(72, r.depositCounted)
                assert.is_nil(r.own)
            end
            assert.is_nil(V.Own(green(0, 2), { ah = 800 }))
            assert.equal(3, V.OWN_MIN)
        end)

        it("the chance is (sold + 1) / (sold + expired + 2)", function()
            assert.equal(0.2, V.Own(green(0, 3), { ah = 800 }).chance)
            assert.equal(0.4, V.Own(green(1, 2), { ah = 800 }).chance)
            assert.equal(0.6, V.Own(green(2, 1), { ah = 800 }).chance)
            assert.equal(0.8, V.Own(green(3, 0), { ah = 800 }).chance)
            assert.is_nil(V.Own(green(0, 3), nil), "no price source")
            assert.is_nil(V.Own(green(0, 3), { failed = true }), "a failed price call")
        end)

        it("sold 0, expired 3 (20%): -43c, it stays for the vendor and says why", function()
            local r = V.Evaluate(green(0, 3), { ah = 800, age = 0 }, S)
            assert.equal("keep", r.action)
            assert.is_true(V.Is(r, V.K.notWorth))
            assert.equal(-43, r.gain)
            assert.equal("not worth it: 0 of your 3 auctions sold", r.reason)
            assert.is_true(r.own.turned)
            assert.equal("v", V.Verdict({ result = r }))
        end)

        it("sold 1, expired 2 (40%): +88c, under the 1s minimum, it stays", function()
            local r = V.Evaluate(green(1, 2), { ah = 800, age = 0 }, S)
            assert.equal("keep", r.action)
            assert.equal(88, r.gain)
            assert.equal("not worth it: 1 of your 3 auctions sold", r.reason)
        end)

        -- (the table put to the operator said +2s 18c and +3s 49c: it rounded the counted deposit up, the
        -- code rounds it down as it always has, a copper more)
        it("sold 2, expired 1 (60%): +2s 19c; sold 3, expired 0 (80%): +3s 50c; both still AH", function()
            local r = V.Evaluate(green(2, 1), { ah = 800, age = 0 }, S)
            assert.same({ "mail", "ah", 219 }, { r.action, r.route, r.gain })
            assert.is_nil(r.own.turned)
            r = V.Evaluate(green(3, 0), { ah = 800, age = 0 }, S)
            assert.same({ "mail", "ah", 350 }, { r.action, r.route, r.gain })
            assert.equal("auction house", r.reason)
        end)

        it("a 50s item with the same record keeps being tried: +7s 55c at 0 of 3, V only after 15 expiries", function()
            local r = V.Evaluate(green(0, 3), { ah = 5000, age = 0 }, S)
            assert.same({ "mail", "ah", 755 }, { r.action, r.route, r.gain })
            assert.equal("mail", V.Evaluate(green(0, 14), { ah = 5000, age = 0 }, S).action)
            r = V.Evaluate(green(0, 15), { ah = 5000, age = 0 }, S)
            assert.equal("keep", r.action)
            assert.equal("not worth it: 0 of your 15 auctions sold", r.reason)
        end)

        it("what was not worth it without the history stays 'not worth it', with no count", function()
            local r = V.Evaluate(green(0, 3), { ah = 400, age = 0 }, S)
            assert.equal("keep", r.action)
            assert.equal("not worth it", r.reason)
            assert.is_nil(r.own.turned)
        end)

        it("the guard: an item that sold at least half the time is never turned; under half, it is", function()
            -- 4s 76c: the plain rule's gain is exactly the 1s minimum
            local r = V.Evaluate(green(), { ah = 476, age = 0 }, S)
            assert.same({ "mail", 100 }, { r.action, r.gain })
            -- sold 3 of 4: the formula says 56c, but it sells more often than the guess: the rule's own verdict
            r = V.Evaluate(green(3, 1), { ah = 476, age = 0 }, S)
            assert.same({ "mail", "ah", 100, 72 }, { r.action, r.route, r.gain, r.depositCounted })
            assert.is_true(r.own.spared)
            assert.is_nil(r.own.turned)
            -- sold 2 of 4 (one in two, the guess itself): spared too
            assert.equal("mail", V.Evaluate(green(2, 2), { ah = 476, age = 0 }, S).action)
            -- sold 1 of 4: evidence against it
            r = V.Evaluate(green(1, 3), { ah = 476, age = 0 }, S)
            assert.equal("keep", r.action)
            assert.equal("not worth it: 1 of your 4 auctions sold", r.reason)
        end)

        -- Codex review, 2026-12-03: 20 sold, 0 expired counted so little of the deposit that the item the
        -- rule keeps at +75c was mailed at +1s 32c; and 3 sold, 0 expired made a long shot of a spike it keeps.
        it("it only ever lowers: a spotless record never mails what the rule keeps, by the price or as a long shot", function()
            local plain = V.Evaluate(green(), { ah = 450, age = 0 }, S)
            assert.same({ "keep", 75 }, { plain.action, plain.gain })
            local r = V.Evaluate(green(20, 0), { ah = 450, age = 0 }, S)
            assert.same({ "keep", 75, 72 }, { r.action, r.gain, r.depositCounted })
            assert.equal("not worth it", r.reason)
            assert.is_nil(r.own.used)
            local function spike()
                return { ah = 892, age = 0, history = { { day = 0, maxSeen = 892 }, { day = 1, maxSeen = 300 },
                    { day = 2, maxSeen = 300 } } }
            end
            assert.equal("keep", V.Evaluate(green(), spike(), S).action)
            assert.equal("keep", V.Evaluate(green(3, 0), spike(), S).action)
            assert.equal("keep", V.Evaluate(green(30, 0), spike(), S).action)
            -- and at every record the gain with history is never over the gain without
            for sold = 0, 6 do
                for expired = 0, 6 do
                    for _, price in ipairs({ 450, 800, 5000 }) do
                        local with = V.Evaluate(green(sold, expired), { ah = price, age = 0 }, S)
                        local without = V.Evaluate(green(), { ah = price, age = 0 }, S)
                        assert.is_true(with.gain <= without.gain, sold .. " sold, " .. expired .. " expired at " .. price)
                        assert.is_false(with.action == "mail" and without.action == "keep")
                    end
                end
            end
        end)

        -- Codex review, 2026-12-03: 1 sold in 5 at TSM's one in five came out 0.19999999999999998, "under" it.
        it("a record that is exactly the starting guess is not evidence against the item", function()
            local price = { ah = 522, age = 0, tsm = { saleRate = 0.2, current = true } }
            local plain = V.Evaluate(green(), price, S)
            assert.equal("mail", plain.action)
            local r = V.Evaluate(green(1, 4), price, S)
            assert.same({ "mail", plain.gain }, { r.action, r.gain })
            assert.is_true(r.own.spared)
            assert.equal(0.2, r.saleRate, "the rule's own figures: TSM's rate counts the deposit again")
        end)

        it("with TradeSkillMaster's region sale rate, that rate is the starting guess", function()
            local price = { ah = 800, age = 0, tsm = { saleRate = 0.9, current = true } }
            local own = V.Own(green(0, 3), price)
            assert.equal(0.9, own.prior)
            assert.equal((0 + 2 * 0.9) / 5, own.chance)
            local r = V.Evaluate(green(0, 3), price, S)
            assert.is_nil(r.saleRate, "the deposit is counted by the own chance, not TSM's")
            assert.equal(V.Own(green(0, 3), price).chance, r.own.chance)
            -- without history TSM's rate decides the deposit, as before
            r = V.Evaluate(green(), price, S)
            assert.equal(0.9, r.saleRate)
            assert.is_nil(r.own)
        end)

        it("disenchanting can take over when the auction house no longer pays", function()
            local T = V.Settings({ disenchant = true }, true)
            local r = V.Evaluate(green(0, 3), { ah = 800, age = 0, de = 500 }, T)
            assert.same({ "mail", "de" }, { r.action, r.route })
            assert.is_nil(r.own.turned)
        end)

        it("a hard keep, a pin and a failed price call come first, history or not", function()
            assert.is_true(V.HardKeep(V.Evaluate(green(3, 0, { locked = true }), { ah = 800, age = 0 }, S)))
            assert.equal("bank", V.Evaluate(green(0, 9, { pin = V.PIN_BANK }), { ah = 800, age = 0 }, S).route)
            local r = V.Evaluate(green(0, 9), { failed = true }, S)
            assert.is_true(V.Is(r, V.K.priceFailed))
        end)

        it("a long shot counts the own chance at the usual price: a spike on an item that never sells stays", function()
            local spike = { ah = 2900, age = 0, history = { { day = 0, maxSeen = 2900 }, { day = 1, maxSeen = 300 },
                { day = 2, maxSeen = 300 } } }
            local r = V.Evaluate(green(), spike, S)
            assert.is_table(r.longShot, "without history: a long shot")
            r = V.Evaluate(green(0, 20), spike, S)
            assert.equal("keep", r.action)
            assert.is_nil(r.longShot)
        end)
    end)

    describe("in a scan", function()
        local ROBE_LINK = WowStub.link(ROBES.id, ROBES.name)

        before_each(function()
            WowStub.setBag(0, 1, WowStub.item(ROBES.id, ROBES.name, { quality = 2, sell = 250, class = 4, level = 20 }))
            _G.Auctionator = { API = { v1 = {
                GetAuctionPriceByItemLink = function(_, l) return l == ROBE_LINK and 800 or nil end,
                GetAuctionAgeByItemLink = function() return 0 end,
            } } }
            ns.Config.SetBankAlt("Roknua Themicrulah")
        end)
        after_each(function() _G.Auctionator = nil end)

        local function robes()
            local result = ns.Bags.Evaluate()
            for _, list in ipairs({ result.mail, result.keep }) do
                for _, it in ipairs(list) do
                    if it.itemID == ROBES.id then return it, result end
                end
            end
        end

        it("the item is mailed until its auctions say otherwise; then it stays, tagged V, and the workings say why", function()
            local it = robes()
            assert.equal("mail", it.result.action)
            assert.is_nil(it.auctions)
            expire(ROBES, 2)
            it = robes()
            assert.equal("mail", it.result.action, "two expiries: not counted yet")
            assert.same({ 0, 2 }, { it.auctions.sold, it.auctions.expired })
            local _, result = robes()
            assert.truthy(ns.Bags.Report(result):find("your auctions: 0 sold, 2 expired in 30 days (counted from 3)", 1, true))
            expire(ROBES, 1)
            it, result = robes()
            assert.equal("keep", it.result.action)
            assert.equal("not worth it: 0 of your 3 auctions sold", it.result.reason)
            assert.equal("v", ns.Valuation.Verdict(it))
            local report = ns.Bags.Report(result)
            assert.truthy(report:find("your auctions: 0 sold, 3 expired in 30 days (20% to sell: the sale and the deposit are "
                .. "counted by it; without them the gain would be 4s 8c)", 1, true), report)
            assert.truthy(report:find("deposit 1s 44c counted 1s 15c (by your own auctions)", 1, true), report)
        end)

        it("the bag tooltip adds the count to the vendor's sentence", function()
            expire(ROBES, 3)
            local it = robes()
            it.verdict = ns.Valuation.Verdict(it)
            local lines = ns.BankAlt.TooltipLines(it, nil, ns.BankAlt.Settings(), "full")
            local text = {}
            for _, l in ipairs(lines) do text[#text + 1] = l[1] end
            text = table.concat(text, "\n")
            assert.truthy(text:find("so sell it to a vendor (2s 50c). Your auctions: 0 sold, 3 expired (30 days).", 1, true), text)
        end)

        -- Codex review, 2026-12-03: the window's own tooltip item was rebuilt without the counts.
        it("the tooltip has the count while the Mailworthy window is open too", function()
            expire(ROBES, 3)
            local postCall, lines = nil, {}
            _G.Enum = { TooltipDataType = { Item = 0 } }
            _G.TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) postCall = fn end }
            _G.TooltipUtil = { GetDisplayedItem = function() return "name", ROBE_LINK end }
            finally(function()
                rawset(GameTooltip, "AddLine", nil)
                _G.Enum, _G.TooltipDataProcessor, _G.TooltipUtil = nil, nil, nil
            end)
            ns.BankAlt.InstallTooltip()
            rawset(GameTooltip, "AddLine", function(_, text) table.insert(lines, text) end)
            MailFrame:Show()
            SendMailFrame:Show()
            _G.MailworthyMailButton:Click()
            postCall(GameTooltip, { id = ROBES.id })
            local text = table.concat(lines, "\n")
            assert.truthy(text:find("Your auctions: 0 sold, 3 expired (30 days).", 1, true), text)
        end)

        it("sales bring it back: sold 2 and expired 3 clears the minimum again", function()
            expire(ROBES, 3)
            sell(ROBES, 2)
            local it = robes()
            assert.same({ "mail", 106 }, { it.result.action, it.result.gain }, "3 in 7 to sell: +1s 6c, over the minimum")
            sell(ROBES, 1)
            it = robes()
            assert.same({ "mail", 153 }, { it.result.action, it.result.gain }, "one in two: +1s 53c")
        end)

        it("a bag tag cache is told (the scan's inputs changed)", function()
            local heard
            ns.Bags.OnInputsChanged(function(why, lazy) heard = { why, lazy } end)
            expire(ROBES, 1)
            assert.same({ "auctions", true }, heard)
        end)
    end)
end)
