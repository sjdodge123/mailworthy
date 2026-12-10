-- A kept row's AH and a price spike on a kept material (operator, 2026-12-10: "my druid is a skinner and a
-- leatherworker, so the addon correctly identifies items related to leatherworking as BH (bank here), but
-- recently the price of light leather spiked on the AH and was selling for 20s a stack, i would like
-- mailworthy to pick up on that spike and recommend selling at those prices ... give me more agency of the
-- routing in those scenarios. I saw it showed BH and there wasnt an easy way to override that and send it to
-- auction"; picks 1A, 2B, 3A on media/route-override-prototype.html). The rule, the labels and the texts;
-- the outcomes at the mailbox are in critical_path_spec.
local loadAddon = require("spec.support.load_addon")

describe("a kept material and the auction house", function()
    local ns, V
    local LEATHER = 2318
    local function find(list, itemID)
        for _, it in ipairs(list) do
            if it.itemID == itemID then return it end
        end
        return nil
    end
    local function hist(...)
        local h = {}
        for _, v in ipairs({ ... }) do h[#h + 1] = { maxSeen = v, minSeen = v } end
        return h
    end
    -- The case that raised it: 20 Light Leather, 15c each at a vendor, about 22c at auction.
    local function leather(o)
        local t = { link = "[Light Leather]", itemID = LEATHER, count = 20, stacks = 1, quality = 1, classID = 7,
            subclassID = 6, vendor = 15 }
        for k, v in pairs(o or {}) do t[k] = v end
        return t
    end
    local function at(price, o)
        local p = { ah = price, age = 0, history = hist(price, 22, 20, 22, 23), available = 40 }
        for k, v in pairs(o or {}) do p[k] = v end
        return p
    end

    before_each(function()
        ns = loadAddon()
        V = ns.Valuation
        ns.Fire("PLAYER_LOGIN")
    end)

    describe("the spike (Valuation.Spike, pick 3A)", function()
        it("the operator's case: 1s each where 22c is usual is 13s 40c over buying it back", function()
            local s = V.Spike(leather(), at(100), V.Settings(nil, false))
            assert.equal(100, s.unit)
            assert.equal(22, s.usual)
            assert.equal(1900, s.sale, "after the 5% cut")
            assert.equal(180, s.deposit)
            assert.equal(90, s.depositCounted, "half: the game refunds it on a sale")
            assert.equal(30, s.postage)
            assert.equal(440, s.back, "the same 20 bought back at the usual price")
            assert.equal(1340, s.over)
            assert.equal(1480, s.gain, "over the vendor, as every other verdict counts it")
            assert.equal("1s each today, usually 22c", V.SpikeText(s))
        end)

        it("the bar: at least twice the usual price, and the gain over buying back clears the minimum", function()
            local S = V.Settings(nil, false)
            assert.is_nil(V.Spike(leather(), at(35), S), "1.6 times: day-to-day movement")
            assert.is_nil(V.Spike(leather(), at(43), S), "just under twice")
            assert.equal(276, V.Spike(leather(), at(44), S).over, "twice: +2s 76c")
            assert.is_nil(V.Spike(leather({ count = 1 }), at(100), S), "one piece: 4.5 times, and not worth the postage")
            assert.equal(V.SPIKE_TIMES, 2)
        end)

        it("never on a scan older than yesterday, with one scanned day alone, in a glut or after a failed price call", function()
            local S = V.Settings(nil, false)
            assert.truthy(V.Spike(leather(), at(100, { age = 1 }), S), "yesterday's scan counts")
            assert.is_nil(V.Spike(leather(), at(100, { age = 2 }), S))
            assert.is_nil(V.Spike(leather(), at(100, { age = false }), S), "an age the source doesn't give")
            assert.is_nil(V.Spike(leather(), { ah = 100, age = 0, history = hist(100) }, S), "nothing to call usual")
            assert.is_nil(V.Spike(leather(), { ah = 100, age = 0 }, S))
            assert.is_nil(V.Spike(leather(), { failed = true }, S))
            assert.is_nil(V.Spike(leather(), nil, S), "no price source")
            assert.is_nil(V.Spike({ itemID = LEATHER, count = 20 }, at(100), S), "item data not loaded")
        end)

        -- Codex review, 2026-12-10: AGENTS "Safety" has this account's own auctions in every auction verdict.
        it("this account's own auctions lower it: one that keeps expiring is no spike, one that sells changes nothing", function()
            local S = V.Settings(nil, false)
            assert.is_nil(V.Spike(leather({ auctions = { sold = 0, expired = 30 } }), at(100), S),
                "0 of 30 sold: about 1 in 32 to sell, far under the deposit and the postage")
            local half = V.Spike(leather({ auctions = { sold = 1, expired = 3 } }), at(100), S)
            assert.truthy(half, "2 in 6: lowered, still over the bar")
            assert.is_true(half.over < 1340)
            assert.is_true(half.gain < 1480)
            assert.truthy(half.own)
            local good = V.Spike(leather({ auctions = { sold = 5, expired = 1 } }), at(100), S)
            assert.equal(1340, good.over, "sold at least as often as the starting guess: the rule's own figure")
            assert.is_nil(good.own)
            assert.equal(1340, V.Spike(leather({ auctions = { sold = 1, expired = 1 } }), at(100), S).over, "under 3 finished: not read")
        end)

        it("TradeSkillMaster's market value is the usual price when it is lower, and its sale rate counts the deposit", function()
            local S = V.Settings(nil, false)
            local s = V.Spike(leather(), { ah = 100, age = 0, tsm = { market = 30, current = true, saleRate = 0.9 } }, S)
            assert.equal(30, s.usual)
            assert.truthy(s.tsmCap)
            assert.equal(18, s.depositCounted, "one posting in ten fails")
        end)
    end)

    describe("the AH place (Routes, pick 1A)", function()
        local craft = { action = "keep", kind = "profession", reason = "your Leatherworking needs it", neededBy = "Leatherworking",
            neededID = 165 }

        it("is offered on a banked row with a price source, never past what Alt isn't", function()
            local R = ns.Routes
            assert.is_true(R.SellOffered(leather(), craft, at(22), {}))
            assert.is_true(R.SellOffered(leather(), { action = "mail", route = "bank", craftBank = true, neededBy = "Leatherworking" },
                at(22), {}), "a material its profession's switch mails")
            assert.is_true(R.SellOffered(leather(), V.Keep(V.K.pinHere, { pinned = true }), at(22), {}), "a bank-here pin's row")
            assert.is_false(R.SellOffered(leather(), craft, nil, {}), "no price source: nothing says what it would sell for")
            assert.is_false(R.SellOffered(leather(), craft, { failed = true }, {}))
            for _, hold in ipairs({ "bank alt skipped", "no bank alt", "this is your bank alt" }) do
                assert.is_false(R.SellOffered(leather(), craft, at(22), { hold = hold }), hold)
            end
            assert.is_false(R.SellOffered({ itemID = LEATHER, count = 1, stacks = 1 }, craft, at(22), {}), "item data first")
            for _, kind in ipairs({ "locked", "questItem", "conjured", "ammo", "soulbound", "tool", "inUse", "notLoaded" }) do
                assert.is_false(R.SellOffered(leather(), V.Keep(V.K[kind]), at(22), {}), kind)
            end
            assert.is_false(R.SellOffered(leather(), V.Keep(V.K.notWorth), at(22), {}), "not a banked row")
            assert.is_false(R.SellOffered(leather(), { action = "keep", neededBy = "Lockpicking", ownSkill = true }, at(22), {}))
        end)

        it("its choice carries the spike for a profession's material, never for a bank-here pin", function()
            local R, S = ns.Routes, V.Settings(nil, false)
            local c = R.SellChoice(leather(), craft, at(100), S)
            assert.equal(R.AH, c.key)
            assert.equal("AH", R.PickLabel(R.AH, { c }, true))
            assert.equal(1340, c.spike.over)
            assert.is_nil(R.SellChoice(leather(), craft, at(22), S).spike, "no spike: the place is there, nothing moves")
            assert.is_nil(R.SellChoice(leather(), V.Keep(V.K.pinHere, { pinned = true }), at(100), S).spike,
                "a pin is the player's own decision")
            assert.is_nil(R.SellChoice(leather(), craft, nil, S))
            assert.same({ R.MINE, R.ALT, R.AH }, R.PickStates({ c }, true), "Here | Alt | AH")
        end)

        it("its verdict mails to the bank alt for the auction house, with the spike's figures or the rule's own", function()
            local R, S = ns.Routes, V.Settings(nil, false)
            local spike = V.Spike(leather(), at(100), S)
            local v = R.ToAuction(leather({ stacks = 2 }), S, at(100), spike)
            assert.equal("mail", v.action)
            assert.equal("ah", v.route)
            assert.is_nil(v.to, "the bank alt, not a binding")
            assert.is_true(v.sell)
            assert.equal(60, v.postage, "per stack")
            assert.equal(1480, v.gain)
            assert.equal(100, v.ahUnit)
            assert.equal("ah", V.Verdict({ result = v }, false), "the bag tag says AH")
            local settled = R.ToAuction(leather(), S, { ah = 100, age = 0, history = hist(100, 100, 98) })
            assert.equal(1480, settled.gain, "a price the rule already stands behind")
            local dud = R.ToAuction(leather(), S, { ah = 20, age = 0, history = hist(20, 22, 20) })
            assert.equal("ah", dud.route, "the player's press goes")
            assert.is_nil(dud.gain, "with no gain claimed for it")
            local pinned = R.ToAuction(leather({ pin = V.PIN_HERE }), S, at(100), spike)
            assert.equal("ah", pinned.route, "past the bank-here pin, as Alt is")
        end)
    end)

    describe("in the scan and on the row", function()
        local link
        local function bagTip(item)
            local out = {}
            for _, l in ipairs(ns.BankAlt.TooltipLines({ verdict = "ah", result = item.result, price = item.price }, nil,
                ns.BankAlt.Settings(), "full")) do
                out[#out + 1] = l[1]
            end
            return table.concat(out, "\n")
        end
        local function prices(today, usual)
            link = WowStub.link(LEATHER, "Light Leather")
            local rows = { { rawDay = 9, maxSeen = today }, { rawDay = 8, maxSeen = usual }, { rawDay = 7, maxSeen = usual } }
            _G.Auctionator = { API = { v1 = {
                GetAuctionPriceByItemLink = function(_, l) return l == link and today or nil end,
                GetAuctionAgeByItemLink = function() return 0 end,
            } }, Database = { GetPriceHistory = function(_, key) return key == tostring(LEATHER) and rows or nil end },
                Utilities = { BasicDBKeyFromLink = function(l) return l:match("item:(%d+)") end } }
        end
        before_each(function()
            WowStub.state.professions = { { index = 1, name = "Leatherworking", rank = 90, maxRank = 150, skillLine = 165 },
                { index = 2, name = "Skinning", rank = 120, maxRank = 150, skillLine = 393 } }
            WowStub.setBag(0, 1, WowStub.item(LEATHER, "Light Leather", { count = 20, sell = 15, class = 7, subclass = 6 }))
            ns.Config.SetBankAlt("Roknua Themicrulah")
        end)
        after_each(function() _G.Auctionator = nil end)

        it("no spike: the leather stays, BH, with AH on its switch", function()
            prices(22, 22)
            local item = find(ns.Bags.Evaluate().keep, LEATHER)
            assert.equal("craft", V.Verdict(item, false))
            assert.same({ ns.Routes.MINE, ns.Routes.ALT, ns.Routes.AH }, ns.MailWindow.SegmentStates(item))
            assert.is_nil(item.spike)
            assert.is_nil(item.result.spikeHeld)
        end)

        it("a spike: it goes to the auction house by itself, tagged AH, and says why", function()
            prices(100, 22)
            local item = find(ns.Bags.Evaluate().mail, LEATHER)
            assert.equal("ah", item.result.route)
            assert.equal("auction house: a price spike", item.result.reason)
            assert.is_nil(item.result.picked, "no press")
            assert.equal(ns.Routes.AH, item.pickState, "AH is lit")
            assert.equal("ah", V.Verdict(item, false))
            assert.equal("ah", V.Verdict(find(ns.Bags.Evaluate(ns.BankAlt.Settings()).mail, LEATHER), false), "the bag tag too")
            assert.equal("AH spike", ns.MailWindow.ChipFor(item.result)[1])
            assert.equal("+14s 80c", ns.MailWindow.GainText(item.result))
            local where = ns.MailWindow.TooltipLines(item, false, false, "Roknua Themicrulah", false)
            assert.truthy(where:find("A price spike: 1s each today, usually 22c. Sold now, that is 13s 40c more than buying it back"
                .. " later at the usual price. Here on its switch keeps it.", 1, true), where)
            local tip = bagTip(item)
            assert.truthy(tip:find("A price spike: 1s each today, usually 22c (scanned today). Sold now, that is 13s 40c more than"
                .. " buying it back later at the usual price. Here on its mailbox row keeps it.", 1, true), tip)
        end)

        it("Here holds it through the spike, and the row says what the auction house pays; AH lets it go", function()
            prices(100, 22)
            local item = find(ns.Bags.Evaluate().mail, LEATHER)
            local saved = ns.Routes.Choose(item, ns.Routes.MINE, "spec")
            assert.equal("here", saved.where)
            assert.equal("here", ns.BankWhere.Get(LEATHER), "saved, though Here is its own side: the spike isn't")
            item = find(ns.Bags.Evaluate().keep, LEATHER)
            assert.equal("craft", V.Verdict(item, false), "BH again")
            assert.equal(ns.Routes.MINE, item.pickState)
            assert.equal("bank it: your Leatherworking needs it (until skill 135, you're at 90); AH 1s each today, usually 22c",
                ns.MailWindow.StayReason(item.result))
            assert.is_nil(ns.Routes.Choose(item, ns.Routes.AH, "spec"), "AH is a pick, nothing saved")
            assert.is_nil(ns.BankWhere.Get(LEATHER), "and the saved Here is forgotten with it")
            assert.equal("ah", find(ns.Bags.Evaluate().mail, LEATHER).result.route)
            ns.Routes.ClearPicks() -- the mailbox closed
            assert.equal("ah", find(ns.Bags.Evaluate().mail, LEATHER).result.route, "still spiking: by itself again")
        end)

        it("Alt, pressed during a spike, is saved too; with no spike Here forgets what was saved", function()
            prices(100, 22)
            local item = find(ns.Bags.Evaluate().mail, LEATHER)
            assert.equal("alt", ns.Routes.Choose(item, ns.Routes.ALT, "spec").where)
            item = find(ns.Bags.Evaluate().mail, LEATHER)
            assert.equal("bank", item.result.route, "to the bank alt, to bank there")
            assert.equal(ns.Routes.ALT, item.pickState)
            prices(22, 22)
            item = find(ns.Bags.Evaluate().mail, LEATHER)
            ns.Routes.Choose(item, ns.Routes.MINE, "spec")
            assert.is_nil(ns.BankWhere.Get(LEATHER), "Here is its own rule again: nothing to save")
        end)

        it("a profession on Alt: a spike turns its BA into AH; off, the normal rule already reads the price", function()
            prices(100, 22)
            ns.Config.SetProfessionMode(165, "alt", "spec")
            local item = find(ns.Bags.Evaluate().mail, LEATHER)
            assert.equal("ah", item.result.route)
            assert.equal(ns.Routes.ALT, item.bankRow)
            ns.Config.SetProfessionMode(165, "off", "spec")
            item = find(ns.Bags.Evaluate().keep, LEATHER) or find(ns.Bags.Evaluate().mail, LEATHER)
            assert.is_nil(item.spike, "no banked row: no AH place, the rule values it like anything else")
            assert.is_nil(item.bankRow)
        end)

        -- Codex review, 2026-12-10: a tag's scan has no `hold`, so the tag said AH where the mailbox kept it BH
        -- (no bank alt, or on the bank alt itself), and the bank dock dropped the material.
        it("with no bank alt, or on the bank alt itself, a spike moves nothing: the tag stays BH and the bank dock lists it", function()
            prices(100, 22)
            assert.equal("ah", V.Verdict(find(ns.Bags.Evaluate(ns.BankAlt.Settings()).mail, LEATHER), false), "with a bank alt: AH")
            ns.Config.SetBankAltHere()
            assert.truthy(find(ns.Bags.Evaluate().keep, LEATHER), "the mailbox keeps it")
            local tagged = find(ns.Bags.Evaluate(ns.BankAlt.Settings()).keep, LEATHER)
            assert.truthy(tagged, "and so does the tag's scan")
            assert.equal("craft", V.Verdict(tagged, true))
            assert.is_nil(tagged.result.spikeHeld)
            assert.truthy(find(ns.BankDock.Items().here, LEATHER), "the bank dock still lists it to deposit")
        end)

        -- Codex review, 2026-12-10: Square went AH, Here, Alt, AH and left the Here it only passed through saved.
        it("the controller's cycle through Here and Alt during a spike leaves nothing saved when it ends on AH", function()
            prices(100, 22)
            ns.Config.SetProfessionMode(165, "alt", "spec")
            MailFrame:Show()
            SendMailFrame:Show()
            ns.MailWindow.Show("send")
            local function square()
                ns.Nav.Select(ns.MailWindow.RowFor(LEATHER))
                assert.is_true(ns.MailWindow.PadPick())
            end
            assert.equal("AH", ns.MailWindow.PickText(LEATHER))
            square()
            assert.equal("Here", ns.MailWindow.PickText(LEATHER))
            assert.equal("here", ns.BankWhere.Get(LEATHER))
            square()
            assert.equal("Alt", ns.MailWindow.PickText(LEATHER))
            assert.equal("alt", ns.BankWhere.Get(LEATHER))
            square()
            assert.equal("AH", ns.MailWindow.PickText(LEATHER))
            assert.is_nil(ns.BankWhere.Get(LEATHER), "neither side it passed stays saved")
            ns.Fire("MAIL_CLOSED")
            assert.equal("ah", find(ns.Bags.Evaluate().mail, LEATHER).result.route, "the next visit: the spike moves it, as before")
            SendMailFrame:Hide()
            MailFrame:Hide()
        end)

        -- Codex review, 2026-12-10.
        it("a stack skipped mid-send: what went still has its gain; a priced AH pick isn't counted as having no price", function()
            WowStub.setBag(0, 2, WowStub.item(LEATHER, "Light Leather", { count = 20, sell = 15, class = 7, subclass = 6 }))
            prices(100, 22)
            local scan = ns.Bags.Evaluate()
            local item = find(scan.mail, LEATHER)
            assert.equal(40, item.count)
            assert.equal(item.result.gain, ns.Mailer.GainOf(item, 40, 2, scan.settings), "all of it: the scan's figure")
            assert.equal(1480, ns.Mailer.GainOf(item, 20, 1, scan.settings), "one stack of the two: valued again, as a spike")
            assert.equal(0, scan.totals.unpriced)
            prices(22, 22)
            item = find(ns.Bags.Evaluate().keep, LEATHER)
            ns.Routes.Choose(item, ns.Routes.AH, "spec")
            scan = ns.Bags.Evaluate()
            assert.is_nil(find(scan.mail, LEATHER).result.gain)
            assert.equal(0, scan.totals.unpriced, "it has a price: the total doesn't say 'no price yet'")
            assert.is_nil(ns.Mailer.GainOf(find(scan.mail, LEATHER), 20, 1, scan.settings), "and no gain is claimed for a part of it")
        end)

        it("the AH place on a row with no spike: a press mails it, with no gain claimed when the rule has none", function()
            prices(22, 22)
            local item = find(ns.Bags.Evaluate().keep, LEATHER)
            ns.Routes.Choose(item, ns.Routes.AH, "spec")
            item = find(ns.Bags.Evaluate().mail, LEATHER)
            assert.equal("ah", item.result.route)
            assert.is_true(item.result.picked)
            assert.equal("auction house: you picked AH", item.result.reason)
            assert.equal("", ns.MailWindow.GainText(item.result))
            assert.equal("AH", ns.MailWindow.ChipFor(item.result)[1]:sub(1, 2))
            local where = ns.MailWindow.TooltipLines(item, false, false, "Roknua Themicrulah", false)
            assert.truthy(where:find("You picked AH: to be sold, this visit only.", 1, true), where)
            local tip = bagTip(item)
            assert.truthy(tip:find("You picked AH on its mailbox row", 1, true), tip)
        end)
    end)
end)
