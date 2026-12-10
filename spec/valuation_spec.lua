-- The decision rule (docs/PLAN.md): AH net (cut, 24h deposit, postage) or
-- disenchant vs vendor, minimum gain 5s and 25%; the no-Auctionator rule; and
-- every reason an item stays in the bags.
local loadAddon = require("spec.support.load_addon")

describe("valuation", function()
    local V, S

    -- 20 Linen Cloth at 10c vendor each, unless overridden.
    local function item(o)
        local t = { link = "[Linen Cloth]", itemID = 2589, count = 20, stacks = 1, quality = 1, classID = 7, vendor = 10 }
        for k, v in pairs(o or {}) do t[k] = v end
        return t
    end

    before_each(function()
        V = loadAddon().Valuation
        V.DEFAULTS.minGain = 500 -- these fixtures were built on the old 5s default (1s since 2026-11-07)
        S = V.Settings(nil, false)
    end)

    it("defaults to a 1s minimum gain (operator, 2026-11-07; was 5s)", function()
        assert.equal(100, loadAddon().Valuation.Settings(nil, false).minGain)
    end)

    describe("deposit", function()
        it("is floor(vendor value x 5%) x 1 / 4 / 12 for 2h / 8h / 24h (measured on the beta, 2026-10-13)", function()
            assert.equal(250, V.Deposit(250, 20, 1))
            assert.equal(1000, V.Deposit(250, 20, 2))
            assert.equal(3000, V.Deposit(250, 20, 3))
        end)

        it("rounds down before multiplying", function()
            assert.equal(1236, V.Deposit(103, 20, 3), "floor(103) x 12")
            assert.equal(1200, V.Deposit(100, 20, 3))
        end)

        -- Blizzard's hotfix notes of 2026-11-10, live with the maintenance of 11-17: "Adjusted the minimum
        -- deposit amount to 1 copper (was 1 silver)". Until 2026-12-09 this counted the 1s.
        it("is at least 1c per listing (Forever's minimum; 1s until 2026-11-17), so a cheap item pays its own 5%", function()
            assert.equal(1, V.MIN_DEPOSIT)
            assert.equal(10, V.Deposit(10, 20, 1), "Linen Bandage x20 on 2h: 10c, as measured on the beta")
            assert.equal(40, V.Deposit(10, 20, 2), "8h")
            assert.equal(120, V.Deposit(10, 20, 3), "24h")
            assert.equal(1, V.Deposit(0, 20, 3), "no vendor value: the minimum")
            assert.equal(1, V.Deposit(4, 1, 3), "floor(4c x 5%) = 0: the minimum, whatever the duration")
            assert.equal(3, V.Deposit(1, 3, 3, 3), "three stacks, three listings")
            assert.equal(1, V.Deposit(1, 3, 3, 0))
        end)

        -- the lot that raised it (operator's screenshot, 2026-12-09): 10 of a food a vendor buys for 4c, 22c
        -- each at auction. 209 after the cut, postage 30c, vendor 40c: with the 1s minimum (50c counted)
        -- +89c, under the 1s minimum gain; with its own deposit (24c, 12c counted) +1s 27c.
        it("a cheap lot the 1s minimum kept for the vendor now goes to the auction house", function()
            local L = V.Settings(nil, false)
            L.minGain = 100
            local food = item({ link = "[Fishing Food]", itemID = 900001, count = 10, vendor = 4, classID = 0 })
            local r = V.Evaluate(food, { ah = 22, age = 0 }, L)
            assert.equal(24, r.deposit)
            assert.equal(12, r.depositCounted)
            assert.equal(209 - 12 - 30 - 40, r.gain)
            assert.equal("mail", r.action)
            assert.equal("ah", r.route)
            V.MIN_DEPOSIT = 100
            r = V.Evaluate(food, { ah = 22, age = 0 }, L)
            assert.equal(209 - 50 - 30 - 40, r.gain, "as it was counted until 2026-12-09")
            assert.equal("keep", r.action)
        end)

        it("the listing length counts again for a cheap lot: 2h, 8h and 24h differ", function()
            S.duration = 1
            assert.equal(10, V.Evaluate(item(), { ah = 40, age = 0 }, S).deposit)
            S.duration = 2
            assert.equal(40, V.Evaluate(item(), { ah = 40, age = 0 }, S).deposit)
            S.duration = 3
            assert.equal(120, V.Evaluate(item(), { ah = 40, age = 0 }, S).deposit)
        end)

        it("defaults to the 24h listing", function()
            assert.equal(3, S.duration)
            assert.equal(3000, V.Deposit(250, 20, nil))
        end)
    end)

    describe("auction house", function()
        it("PLAN's example: gain 4s 70c is under the 5s minimum, so it stays", function()
            local r = V.Evaluate(item(), { ah = 40, age = 0 }, S)
            assert.equal("keep", r.action)
            assert.equal("not worth it", r.reason)
            assert.equal(200, r.vendor)
            assert.equal(120, r.deposit)
            assert.equal(60, r.depositCounted, "half: the game refunds it on a sale")
            assert.equal(30, r.postage)
            assert.equal(760 - 60 - 30, r.ahNet)
            assert.equal(470, r.gain)
            assert.equal(500, r.threshold)
        end)

        it("mails when the gain reaches 5s", function()
            local r = V.Evaluate(item(), { ah = 60, age = 0 }, S)
            assert.equal("mail", r.action)
            assert.equal("ah", r.route)
            assert.equal(1140 - 60 - 30 - 200, r.gain)
        end)

        it("the deposit counts in full with a relist factor of 1 (the old default)", function()
            local full = V.Settings({ relistFactor = 1 }, false)
            local r = V.Evaluate(item(), { ah = 40, age = 0 }, full)
            assert.equal(120, r.depositCounted)
            assert.equal(760 - 120 - 30, r.ahNet)
        end)

        it("needs 25% of the vendor value too, when that's more than 5s", function()
            local sword = item({ count = 1, vendor = 10000 })
            assert.equal(2500, V.Threshold(10000, S))
            -- 1g 50s: 14250 - 3000 (half of the 6000 deposit) - 30 postage = 11220, gain 12s 20c < 25s
            assert.equal("keep", V.Evaluate(sword, { ah = 15000 }, S).action)
            -- 1g 65s: 15675 - 3000 - 30 = 12645, gain 26s 45c
            assert.equal("mail", V.Evaluate(sword, { ah = 16500 }, S).action)
        end)

        it("the 24h deposit (x12) can decide it: the same item mails with a 2h listing", function()
            local sword = item({ count = 1, vendor = 10000 })
            assert.equal("keep", V.Evaluate(sword, { ah = 15000 }, S).action)
            local short = V.Settings({ duration = 1 }, false)
            local r = V.Evaluate(sword, { ah = 15000 }, short)
            assert.equal("mail", r.action)
            assert.equal(500, r.deposit)
        end)

        it("postage is 30c per stack", function()
            assert.equal(90, V.Evaluate(item({ stacks = 3 }), { ah = 60 }, S).postage)
        end)

        it("items without a vendor value mail on their AH price alone", function()
            local r = V.Evaluate(item({ count = 1, vendor = 0 }), { ah = 700 }, S)
            assert.equal(1, r.deposit, "Forever's 1c minimum")
            assert.equal(665 - 0 - 30, r.gain, "half of 1c rounds down to nothing")
            assert.equal("mail", r.action)
        end)

        it("ignores prices older than 7 days (then it goes as unpriced, 2026-11-08); an unknown age counts", function()
            local r = V.Evaluate(item(), { ah = 60, age = 8 }, S)
            assert.equal("mail", r.action)
            assert.equal("common", r.route, "Linen Cloth is a staple: mailed as a common item, not for its old price")
            assert.equal("staple trade good (price 8 days old)", r.reason)
            assert.is_nil(r.ahNet)
            assert.equal("ah", V.Evaluate(item(), { ah = 60, age = 7 }, S).route)
            assert.equal("ah", V.Evaluate(item(), { ah = 60 }, S).route)
        end)

        it("an item Auctionator has no price for goes to the bank alt (operator, 2026-11-08)", function()
            local r = V.Evaluate(item({ itemID = 858, link = "[Lesser Healing Potion]", classID = 0 }), { ah = nil }, S)
            assert.equal("mail", r.action)
            assert.equal(V.NO_PRICE, r.route)
            assert.equal("no auction price yet", r.reason)
        end)
    end)

    -- Operator, 2026-11-20: "there is a build in button on the vendor to 'sell trash' and it sells all
    -- trash. Those items shouldnt be suggested to AH even if the price is favorable. those dont sell".
    describe("vendor trash: a grey item a vendor buys (what the merchant's Sell All Junk button sells)", function()
        local function pelt(o)
            local t = item({ link = "[Ruined Pelt]", itemID = 4865, count = 5, quality = 0, classID = 15, vendor = 12 })
            for k, v in pairs(o or {}) do t[k] = v end
            return t
        end

        it("stays for the vendor whatever the auction house lists it for, and is tagged V", function()
            assert.equal("ah", V.Evaluate(pelt({ quality = 1 }), { ah = 9000, age = 0 }, S).route, "a white one would go")
            local r = V.Evaluate(pelt(), { ah = 9000, age = 0 }, S)
            assert.equal("keep", r.action)
            assert.is_true(V.Is(r, V.K.trash))
            assert.equal("vendor trash", r.reason)
            assert.equal(60, r.vendor)
            assert.is_nil(r.gain, "no auction gain is worked out for it")
            assert.equal("v", V.Verdict({ result = r, quality = 0, vendor = 12 }, false))
            assert.is_true(V.IsVendorTrash(pelt()))
        end)

        it("a disenchant price doesn't move it either, nor a bank-it-for-later rule", function()
            local r = V.Evaluate(pelt({ classID = 4 }), { ah = 9000, de = 9000, age = 0 }, S)
            assert.is_true(V.Is(r, V.K.trash))
        end)

        it("only what that button sells: a grey no vendor buys is priced like anything else", function()
            assert.is_false(V.IsVendorTrash(pelt({ vendor = 0 })))
            assert.is_false(V.IsVendorTrash(pelt({ vendor = false })))
            assert.is_false(V.IsVendorTrash(pelt({ quality = 1 })))
            assert.is_false(V.IsVendorTrash(nil))
            assert.equal("ah", V.Evaluate(pelt({ vendor = 0 }), { ah = 9000, age = 0 }, S).route)
            assert.is_true(V.Is(V.Evaluate(pelt({ vendor = 0 }), { ah = nil }, S), V.K.junk), "unpriced: junk, as before")
        end)

        it("the hard keeps, a failed price call, item data and the pins still come first", function()
            assert.is_true(V.Is(V.Evaluate(pelt({ locked = true }), { ah = 9000 }, S), V.K.locked))
            assert.is_true(V.Is(V.Evaluate(pelt({ questFor = "A Quest" }), { ah = 9000 }, S), V.K.questNeeds))
            local failed = V.Evaluate(pelt(), { failed = true }, S)
            assert.is_true(V.Is(failed, V.K.priceFailed))
            assert.is_true(failed.failed)
            local unloaded = pelt()
            unloaded.vendor = nil
            assert.is_true(V.Is(V.Evaluate(unloaded, { ah = 9000 }, S), V.K.notLoaded))
            local pinned = V.Evaluate(pelt({ pin = V.PIN_BANK }), { ah = 9000, age = 0 }, S)
            assert.equal("mail", pinned.action, "a bank pin still mails it (operator, 2026-11-13: \"Pins override them\")")
            assert.equal("bank", pinned.route)
            assert.is_true(V.Is(V.Evaluate(pelt({ pin = V.PIN_HERE }), { ah = 9000 }, S), V.K.pinHere))
        end)

        it("is a price keep: a class binding never takes it (Routes.PriceKeep)", function()
            assert.is_true(V.Flag(V.Evaluate(pelt(), { ah = 9000, age = 0 }, S), "priceKeep"))
            assert.is_false(V.HardKeep(V.Evaluate(pelt(), { ah = 9000, age = 0 }, S)), "Return to sender still takes it")
        end)
    end)

    describe("smoothed price (ALGORITHM-RESEARCH 4.1 / 4.7)", function()
        -- Prices.History rows: newest first, maxSeen = the day's highest minimum buyout.
        local function hist(...)
            local rows, day = {}, 100
            for _, v in ipairs({ ... }) do
                rows[#rows + 1] = { day = day, minSeen = v, maxSeen = v, available = 500 }
                day = day - 1
            end
            return rows
        end

        it("is the last scan's price without history, or with a single day", function()
            assert.same({ 60, 1 }, { V.SmoothedPrice({ ah = 60 }) })
            assert.same({ 60, 1 }, { V.SmoothedPrice({ ah = 60, history = hist(55) }) })
            assert.same({ nil, 0 }, { V.SmoothedPrice({ ah = nil, history = hist(55, 56) }) })
            assert.same({ nil, 0 }, { V.SmoothedPrice(nil) })
        end)

        it("is the median of the last three scanned days when the last scan is above it (two days: their mean)", function()
            assert.same({ 65, 3 }, { V.SmoothedPrice({ ah = 70, history = hist(70, 60, 65) }) })
            assert.same({ 65, 3 }, { V.SmoothedPrice({ ah = 70, history = hist(70, 60, 65, 5, 5) }) }, "older days don't count")
            assert.same({ 65, 2 }, { V.SmoothedPrice({ ah = 70, history = hist(70, 61) }) })
            assert.same({ 60, 3 }, { V.SmoothedPrice({ ah = 60, history = hist(60, 60, 65) }) }, "equal: the median")
        end)

        it("is the last scan when that is under the median, and names the median it beat", function()
            assert.same({ 40, 1, 60, 3 }, { V.SmoothedPrice({ ah = 40, history = hist(40, 60, 65) }) })
            assert.same({ 40, 1, 50, 2 }, { V.SmoothedPrice({ ah = 40, history = hist(40, 61) }) })
        end)

        it("skips days without a price and tolerates odd rows", function()
            local rows = hist(70, 60, 65)
            rows[2].maxSeen = nil
            assert.same({ 67, 2 }, { V.SmoothedPrice({ ah = 70, history = rows }) })
            assert.same({ 40, 1 }, { V.SmoothedPrice({ ah = 40, history = "junk" }) })
        end)

        it("takes 10% off an inexact price; an unknown exactness is left alone", function()
            assert.same({ 54, 1 }, { V.SmoothedPrice({ ah = 60, exact = false }) })
            assert.same({ 60, 1 }, { V.SmoothedPrice({ ah = 60, exact = true }) })
            assert.same({ 60, 1 }, { V.SmoothedPrice({ ah = 60 }) })
            assert.same({ 58, 3 }, { V.SmoothedPrice({ ah = 70, exact = false, history = hist(70, 60, 65) }) })
            assert.same({ 36, 1, 60, 3 }, { V.SmoothedPrice({ ah = 40, exact = false, history = hist(40, 60, 65) }) })
        end)

        it("one spike in the latest scan doesn't make a dud mailworthy; a drop is believed", function()
            -- 20 Linen Cloth: 40c each is "not worth it" (PLAN's example), 60c mails.
            assert.equal("keep", V.Evaluate(item(), { ah = 40, age = 0 }, S).action)
            -- 60c today over a 40c median: valued at 40c (a long shot is its own rule, below)
            local spike = V.Evaluate(item(), { ah = 60, age = 0, history = hist(60, 40, 40) }, S)
            assert.equal("keep", spike.action)
            assert.equal(40, spike.ahUnit)
            local r = V.Evaluate(item(), { ah = 70, age = 0, history = hist(70, 60, 65) }, S)
            assert.equal("mail", r.action)
            assert.equal(65, r.ahUnit)
            assert.equal(3, r.scans)
            assert.equal(1235 - 60 - 30, r.ahNet)
            -- the market fell to 40c: the item stays, whatever the last days' highs were
            r = V.Evaluate(item(), { ah = 40, age = 0, history = hist(40, 60, 65) }, S)
            assert.equal("keep", r.action)
            assert.equal(40, r.ahUnit)
            assert.equal(1, r.scans)
            assert.equal(60, r.median)
        end)

        it("a fresh scan under the median wins: Silk Cloth at 2s 70c, not 5s 30c (vdb1, CurseForge)", function()
            -- "AH data seems off from auctionator ... says silk cloth 5s30 while its 2s70": Auctionator's
            -- last scan (its tooltip, API.v1) says 2s 70c; its daily highs of the minimum buyout over the
            -- last three days were 5s 30c (an earlier scan today), 6s and 5s, median 5s 30c.
            local unit, scans, median, days = V.SmoothedPrice({ ah = 270, age = 0, history = hist(530, 600, 500) })
            assert.same({ 270, 1, 530, 3 }, { unit, scans, median, days })
            local r = V.Evaluate(item({ link = "[Silk Cloth]", itemID = 4306, vendor = 150 }),
                { ah = 270, age = 0, history = hist(530, 600, 500) }, S)
            assert.equal(270, r.ahUnit)
            assert.equal(530, r.median)
        end)

        -- operator, 2026-11-30, on an item tagged V at a 3s median while Auctionator's last scan said 29s:
        -- "the current price is 29s, it might be worth the risk to ah it"; picked "Long shot to AH".
        describe("a long shot (Valuation.LongShot)", function()
            -- The operator's item: one of it, vendor 2s 50c; 29s today, 3s on the two days before.
            local function trinket(o)
                local t = item({ link = "[Trinket]", itemID = 9999, count = 1, vendor = 250, classID = 15 })
                for k, v in pairs(o or {}) do t[k] = v end
                return t
            end
            local function spike(o)
                local p = { ah = 2900, age = 0, history = hist(2900, 300, 300) }
                for k, v in pairs(o or {}) do p[k] = v end
                return p
            end
            -- `earlier` scanned days before today's 29s: two at 3s (so the median is 3s), then `reached` days
            -- at 29s, the rest at 3s.
            local function past(earlier, reached)
                local days = { 2900, 300, 300 }
                for i = 3, earlier do days[#days + 1] = i - 2 <= (reached or 0) and 2900 or 300 end
                return hist(unpack(days))
            end
            local L -- the settings a player has: a 1s minimum gain (the fixtures above use the old 5s)
            before_each(function()
                L = V.Settings(nil, false)
                L.minGain = 100
            end)
            local function near(want, got) assert.is_true(math.abs(want - got) < 0.0005, want .. " ~ " .. tostring(got)) end

            it("goes to the auction house when what it is expected to bring clears the threshold", function()
                local r = V.Evaluate(trinket(), spike(), L)
                assert.equal("mail", r.action)
                assert.equal("ah", r.route)
                assert.equal("auction house: a long shot", r.reason)
                assert.is_nil(r.to)
                assert.equal(300, r.ahUnit, "still valued at the median")
                assert.is_nil(r.gain, "no gain the rule stands behind: the totals don't count it")
                local shot = r.longShot
                -- a spike of 9.67x: the guess is 0.5 / sqrt(9.67) = 0.161; two earlier days, neither reached it:
                -- (0 + 2 x 0.161) / (2 + 2) = 0.080
                near(0.0804, shot.chance)
                assert.same({ 0, 2 }, { shot.seen, shot.of })
                -- sold: 2900 x 0.95 = 2755, less the vendor's 250 = 2505; deposit floor(250 x 5%) x 12 = 1s 44c
                assert.equal(2505 - 30, shot.gain, "if it sells: postage paid, the deposit back")
                assert.equal(144 + 30, shot.cost, "if it doesn't")
                assert.equal(math.floor(shot.chance * (2505 - 144)) - 30, shot.expected)
                assert.equal(159, shot.expected)
                assert.same({ 2900, 2900, 300, 3, -67 }, { shot.unit, shot.last, shot.median, shot.days, shot.atMedian })
                assert.equal("ah", V.Verdict({ result = r, quality = 1, vendor = 250 }, false))
                assert.equal("about 8%", V.ChanceText(shot.chance))
                assert.equal("about 1%", V.ChanceText(0.001))
            end)

            it("1. a taller spike sells less often", function()
                local function chance(last) -- whatever it is then expected to bring
                    local p = spike({ ah = last, history = hist(last, 300, 300) })
                    local r = V.Evaluate(trinket(), p, L)
                    r.threshold = -math.huge
                    return V.LongShot(trinket(), p, r, L).chance
                end
                near(0.5 / math.sqrt(4) * 2 / 4, chance(1200))   -- 4x the median: 0.125
                near(0.5 / math.sqrt(16) * 2 / 4, chance(4800))  -- 16x: 0.0625
                -- 4s 50c over 3s: likelier (0.204), but 1s 77c over the vendor is not worth 30c of postage
                local r = V.Evaluate(trinket(), spike({ ah = 450, history = hist(450, 300, 300) }), L)
                assert.equal("keep", r.action)
                assert.is_true(V.Is(r, V.K.notWorth))
                assert.is_nil(r.longShot)
            end)

            it("2. has the price been here before: never in twenty days, no; three days in ten, yes", function()
                local r = V.Evaluate(trinket(), spike({ history = past(20) }), L)
                assert.equal("keep", r.action, "(0 + 0.32) / 22 = 1.5%: 34c expected, less than the postage")
                r = V.Evaluate(trinket(), spike({ history = past(6) }), L)
                assert.equal("keep", r.action, "never in six days: 4%, 64c expected, under the 1s threshold")
                r = V.Evaluate(trinket(), spike({ history = past(10, 3) }), L)
                assert.equal("mail", r.action)
                assert.same({ 3, 10 }, { r.longShot.seen, r.longShot.of })
                near((3 + 2 * 0.5 / math.sqrt(2900 / 300)) / 12, r.longShot.chance)
                -- a day that came within 10% of it counts as reaching it
                r = V.Evaluate(trinket(), spike({ history = hist(2900, 300, 300, 2650, 300, 300, 300) }), L)
                assert.equal(1, r.longShot.seen)
            end)

            it("3. the postage is spent for sure, the deposit as often as it sells; none of either without them", function()
                local r = V.Evaluate(trinket(), spike(), L)
                local shot = r.longShot
                assert.equal(math.floor(shot.chance * (shot.gain + 30 - 144)) - 30, shot.expected)
                -- the bank alt's own view: nothing is mailed from there
                local alt = V.Settings(nil, false)
                alt.minGain, alt.postage = 100, 0
                local there = V.Evaluate(trinket(), spike(), alt)
                assert.equal("mail", there.action, "what the mailbox mailed, the bank alt still lists")
                assert.equal(shot.expected + 30, there.longShot.expected)
                assert.equal(144, there.longShot.cost)
                -- a deposit bigger than what a sale would gain: never, whatever the chance
                local dear = V.Evaluate(trinket({ vendor = 100000 }), spike({ ah = 120000, history = hist(120000, 105000, 105000) }), L)
                assert.equal("keep", dear.action, "12g over a 10g vendor price gains 1g 40s; the deposit is 6g")
            end)

            it("4. a thin market says less: one unit listed against ours halves the spike's weight", function()
                -- one listed, one of ours: 300 x (2900 / 300) ^ 0.5 = 9s 33c: 8.6% of 4s 92c doesn't pay
                local thin = V.Evaluate(trinket(), spike({ available = 1 }), L)
                assert.equal("keep", thin.action)
                -- twenty listed: ^ (20 / 21), 26s 3c
                local deep = V.Evaluate(trinket(), spike({ available = 20 }), L)
                assert.equal("mail", deep.action)
                assert.equal(math.floor(300 * (2900 / 300) ^ (20 / 21) + 0.5), deep.longShot.unit)
                assert.equal(2900, deep.longShot.last)
                assert.equal(20, deep.longShot.listed)
                -- Auctionator's quantity is the day's highest: a ceiling on what the last scan listed. One at
                -- most all day is thin whatever else that day saw (Codex review, 2026-11-30)
                local rows = hist(2900, 300, 300)
                rows[1].minSeen = 300
                assert.equal("keep", V.Evaluate(trinket(), spike({ available = 1, history = rows }), L).action)
                -- a large one may be stock bought out since: nothing is taken off
                local many = V.Evaluate(trinket(), spike({ available = 400, history = rows }), L)
                assert.equal("mail", many.action)
                assert.is_true(many.longShot.unit > 2880)
                assert.is_nil(V.Evaluate(trinket(), spike({ available = 0 }), L).longShot.listed, "none listed: unknown")
            end)

            it("only on a scan from today or yesterday, with an age", function()
                assert.equal("mail", V.Evaluate(trinket(), spike({ age = 1 }), L).action)
                assert.equal("keep", V.Evaluate(trinket(), spike({ age = 2 }), L).action)
                local r = V.Evaluate(trinket(), spike(), L)
                assert.is_nil(V.LongShot(trinket(), { ah = 2900, history = hist(2900, 300, 300) }, r, L), "no age: unknown")
            end)

            it("an inexact last scan loses 10% first; a failed price call is never one", function()
                local r = V.Evaluate(trinket(), spike({ exact = false }), L)
                assert.equal(2610, r.longShot.unit)
                assert.equal(270, r.longShot.median)
                assert.equal("keep", V.Evaluate(trinket(), spike({ failed = true }), L).action)
            end)

            it("never past a keep that comes first: a lock, a quest, vendor trash, soulbound", function()
                assert.is_true(V.Is(V.Evaluate(trinket({ locked = true }), spike(), L), V.K.locked))
                assert.is_true(V.Is(V.Evaluate(trinket({ questFor = "A Quest" }), spike(), L), V.K.questNeeds))
                assert.is_true(V.Is(V.Evaluate(trinket({ quality = 0 }), spike(), L), V.K.trash))
                assert.is_true(V.Is(V.Evaluate(trinket({ bound = true }), spike(), L), V.K.soulbound))
            end)

            it("not in a glut, and never without the median lowering the price", function()
                local r = V.Evaluate(trinket(), spike(), L)
                assert.is_nil(V.LongShot(trinket(), spike(), { scans = 1, ahUnit = 2900, deposit = 144, postage = 30, vendor = 250 }, L),
                    "the last scan is the price: the normal rule already decided")
                r.liquidity = { glut = true }
                assert.is_nil(V.LongShot(trinket(), spike(), r, L), "a flooded market")
                assert.is_nil(V.LongShot(trinket(), nil, r, L))
                assert.is_nil(V.LongShot(trinket(), spike({ ah = 300 }), r, L), "not above the median")
            end)

            it("is listed now, never banked for a later phase", function()
                local dust = item({ link = "[Strange Dust]", itemID = 10940, subclassID = 12, count = 1, vendor = 250 })
                L.serverDay = 5
                local r = V.Evaluate(dust, spike(), L)
                assert.equal("mail", r.action)
                assert.equal("ah", r.route, "the spike is today's")
                assert.is_nil(r.listRoute)
            end)

            it("twenty Linen at 60c over a 40c median: 1s 37c expected, not enough for a 5s minimum", function()
                -- 1.5x the median: (2 x 0.408) / 4 = 0.204 of (9s 40c - 1s 20c), less 30c = 1s 37c
                local p = { ah = 60, age = 0, history = hist(60, 40, 40) }
                local r = V.Evaluate(item(), p, S)
                assert.equal("keep", r.action)
                r.threshold = 0
                assert.equal(137, V.LongShot(item(), p, r, S).expected)
                -- with the 1s minimum the median's own 4s 70c already mails it: no long shot needed
                local plain = V.Evaluate(item(), p, L)
                assert.equal("mail", plain.action)
                assert.is_nil(plain.longShot)
                assert.equal(470, plain.gain)
            end)

            -- Codex review, 2026-11-30: me first. An enchanter's cheap green is disenchanted here, spike or not.
            it("never past an enchanter's own keep: a cheap green stays to be disenchanted here", function()
                local green = trinket({ quality = 2, classID = 4 })
                assert.equal("mail", V.Evaluate(green, spike(), L).action, "no Enchanting here: the long shot goes")
                L.professions = { { skillLine = V.ENCHANTING, rank = 50 } }
                local r = V.Evaluate(green, spike(), L)
                assert.equal("keep", r.action)
                assert.is_true(V.Is(r, V.K.deHere))
                assert.equal("Enchanting", r.neededBy)
                assert.equal(-67, r.gain, "the median's gain, as before the rule")
                assert.equal("ah", r.was.route)
                L.professionModes = { [V.ENCHANTING] = "off" }
                assert.equal("mail", V.Evaluate(green, spike(), L).action, "Enchanting switched Off: like anyone's")
            end)
        end)

        -- operator, 2026-11-30: "can we build out the tsm data integrations so that our recommendations are more
        -- accurate?"; pick: "Every AH verdict". Prices.TSMSignals fills `price.tsm`.
        describe("TradeSkillMaster's numbers (Valuation.TSM)", function()
            local function tsm(o)
                local t = { current = true }
                for k, v in pairs(o or {}) do t[k] = v end
                return t
            end

            it("its market value only while its data is current, its sale rate between 0 and 1, nothing after a failed call", function()
                assert.same({ market = 50, saleRate = 0.3 }, V.TSM({ ah = 70, tsm = tsm({ market = 50, saleRate = 0.3 }) }))
                assert.same({ saleRate = 0.3 }, V.TSM({ ah = 70, tsm = { market = 50, saleRate = 0.3, current = false } }),
                    "old realm data: its market value doesn't count; the region's sale rate does")
                assert.same({ saleRate = 1 }, V.TSM({ ah = 70, tsm = tsm({ saleRate = 1.4 }) }))
                assert.is_nil(V.TSM({ ah = 70, tsm = tsm({ saleRate = 0 }) }))
                assert.is_nil(V.TSM({ ah = 70, tsm = tsm({ market = 0 }) }))
                assert.is_nil(V.TSM({ ah = 70, failed = true, tsm = tsm({ market = 50 }) }))
                assert.is_nil(V.TSM({ ah = 70 }))
                assert.is_nil(V.TSM({ ah = 70, tsm = "junk" }))
                assert.is_nil(V.TSM(nil))
            end)

            it("its market value caps the price like the median does, and only ever lowers it", function()
                local r = V.Evaluate(item(), { ah = 70, age = 0, tsm = tsm({ market = 50 }) }, S)
                assert.equal(50, r.ahUnit)
                assert.same({ market = 50, was = 70 }, r.tsmCap)
                assert.equal(950 - 60 - 30, r.ahNet)
                r = V.Evaluate(item(), { ah = 70, age = 0, tsm = tsm({ market = 90 }) }, S)
                assert.equal(70, r.ahUnit, "a market value above the last scan changes nothing")
                assert.is_nil(r.tsmCap)
                r = V.Evaluate(item(), { ah = 70, age = 0, tsm = { market = 50, current = false } }, S)
                assert.equal(70, r.ahUnit, "TSM's data past the age limit: not used")
                -- under the median too: the lowest of the three
                r = V.Evaluate(item(), { ah = 70, age = 0, history = hist(70, 60, 65), tsm = tsm({ market = 62 }) }, S)
                assert.equal(62, r.ahUnit)
                assert.equal(65, r.tsmCap.was)
                -- a verdict it flips: 20 Linen at 70c mails (10s 40c net of the half deposit), at TSM's 40c it stays
                assert.equal("mail", V.Evaluate(item(), { ah = 70, age = 0 }, S).action)
                assert.equal("keep", V.Evaluate(item(), { ah = 70, age = 0, tsm = tsm({ market = 40, saleRate = 0.5 }) }, S).action)
            end)

            -- Codex review, 2026-11-30: the verdict used TSM's capped price while a binding's cap and its Gear
            -- switch read the uncapped one. One price for an item, wherever a rule reads it.
            it("a binding's cap and the disenchant-here rule read the same capped price as the verdict", function()
                local ns = loadAddon()
                local R, Val = ns.Routes, ns.Valuation
                local price = { ah = 900, age = 0, tsm = tsm({ market = 200 }) }
                local green = { link = "[Green Ring]", itemID = 6360, count = 1, stacks = 1, quality = 2, classID = 4, vendor = 100 }
                local unit, capUnit = R.Units(green, price, Val.Settings(nil, false))
                assert.same({ 200, 200 }, { unit, capUnit })
                price.tsm = nil
                assert.same({ 900, 900 }, { R.Units(green, price, Val.Settings(nil, false)) })
                -- an enchanter's own keep: under the 10s cap at TSM's 2s, over it at the last scan's 12s
                local own = Val.Settings(nil, false)
                own.professions = { { skillLine = Val.ENCHANTING, rank = 50 } }
                assert.is_false(Val.DisenchantsHere(green, { ah = 1200, age = 0 }, own))
                assert.is_true(Val.DisenchantsHere(green, { ah = 1200, age = 0, tsm = tsm({ market = 200 }) }, own))
            end)

            it("its sale rate says how much of the deposit to count, in place of the flat half", function()
                assert.equal(0.5, V.DepositShare(nil, false, S))
                assert.equal(1 - 0.8, V.DepositShare(0.8, false, S))
                assert.equal(1, V.DepositShare(0.8, true, S), "a glut counts it whole, as before")
                -- 20 Linen: deposit floor(200 x 5%) x 12 = 1s 20c
                local often = V.Evaluate(item(), { ah = 44, age = 0, tsm = tsm({ saleRate = 0.9 }) }, S)
                assert.equal(120, often.deposit)
                assert.equal(12, often.depositCounted)
                assert.equal(0.9, often.saleRate)
                assert.equal("mail", often.action)
                local seldom = V.Evaluate(item(), { ah = 44, age = 0, tsm = tsm({ saleRate = 0.1 }) }, S)
                assert.equal(108, seldom.depositCounted)
                assert.equal("keep", seldom.action, "836 - 108 - 30 - 200 = 4s 98c: under the 5s it needs")
                local half = V.Evaluate(item(), { ah = 44, age = 0 }, S)
                assert.equal(60, half.depositCounted)
                assert.equal("mail", half.action, "without TSM: as before")
                assert.is_nil(half.saleRate)
            end)

            it("a long shot: the sale rate is the chance at the usual price, and the deposit is lost that much more often", function()
                local L = V.Settings(nil, false)
                L.minGain = 100
                local trinket = item({ link = "[Trinket]", itemID = 9999, count = 1, vendor = 250, classID = 15 })
                local function spike(t) return { ah = 2900, age = 0, history = hist(2900, 300, 300), tsm = t } end
                -- sells nine times in ten at the usual price: (2 x 0.9 / sqrt(9.67)) / 4 = 14.5%
                local r = V.Evaluate(trinket, spike(tsm({ saleRate = 0.9 })), L)
                assert.equal("mail", r.action)
                assert.equal(0.9, r.longShot.sells)
                assert.is_true(math.abs(r.longShot.chance - 0.1447) < 0.0005)
                assert.equal(math.floor(r.longShot.chance * (2505 - 144 * 0.1 / 0.9)) - 30, r.longShot.expected)
                -- sells one time in twenty: the deposit is lost nineteen times for every sale
                r = V.Evaluate(trinket, spike(tsm({ saleRate = 0.05 })), L)
                assert.equal("keep", r.action)
                assert.is_nil(r.longShot)
                -- never divides by nothing
                r = V.Evaluate(trinket, spike(tsm({ saleRate = 0.0001 })), L)
                assert.equal("keep", r.action)
            end)

            it("a long shot: TSM's market value up at the price means the market moved, not a leftover listing", function()
                local L = V.Settings(nil, false)
                L.minGain = 100
                local trinket = item({ link = "[Trinket]", itemID = 9999, count = 1, vendor = 250, classID = 15 })
                -- twenty flat days say no (1.5%); TSM's market value at 28s says the price is real
                local days = { 2900 }
                for _ = 1, 20 do days[#days + 1] = 300 end
                local flat = { ah = 2900, age = 0, history = hist(unpack(days)) }
                assert.equal("keep", V.Evaluate(trinket, flat, L).action)
                flat.tsm = tsm({ market = 2800 })
                local r = V.Evaluate(trinket, flat, L)
                assert.equal("mail", r.action)
                assert.is_true(r.longShot.moved)
                assert.equal(0.5, r.longShot.chance)
                assert.equal(300, r.ahUnit, "still valued at the median")
                assert.is_nil(r.tsmCap)
                -- TSM's market value down at the median: it agrees with the twenty days
                flat.tsm = tsm({ market = 310 })
                assert.equal("keep", V.Evaluate(trinket, flat, L).action)
                -- and it settles a short history: two days alone mail it (8%), with TSM's 3s 20c beside them
                -- (seven days against, 3.6%) it stays
                local short = { ah = 2900, age = 0, history = hist(2900, 300, 300) }
                assert.equal("mail", V.Evaluate(trinket, short, L).action)
                short.tsm = tsm({ market = 320 })
                assert.equal("keep", V.Evaluate(trinket, short, L).action)
            end)

            it("a long shot when TSM's market value is what lowered the price (no history from Auctionator)", function()
                local L = V.Settings(nil, false)
                L.minGain = 100
                local trinket = item({ link = "[Trinket]", itemID = 9999, count = 1, vendor = 250, classID = 15 })
                -- 29s at the last scan, 3s by TSM's market value: a leftover listing. TSM's value counts as
                -- five days that never reached it: (2 x 0.161) / 7 = 4.6%, 78c expected: it stays
                local r = V.Evaluate(trinket, { ah = 2900, age = 0, tsm = tsm({ market = 300 }) }, L)
                assert.equal("keep", r.action)
                assert.equal(300, r.ahUnit)
                assert.same({ market = 300, was = 2900 }, r.tsmCap)
                -- 10g at the last scan over TSM's 3s: under 1%, but of 9g 47s: worth a 30c stamp
                r = V.Evaluate(trinket, { ah = 100000, age = 0, tsm = tsm({ market = 300 }) }, L)
                assert.equal("mail", r.action)
                assert.same({ 0, 0 }, { r.longShot.seen, r.longShot.of }, "no days of Auctionator's own")
                assert.equal(V.LONG_SHOT_TSM_DAYS, r.longShot.tsmDays, "TSM's weight is counted apart, never as observed days")
                assert.is_true(math.abs(r.longShot.chance - 2 * 0.5 / math.sqrt(100000 / 300) / 7) < 0.0005)
                assert.equal("TradeSkillMaster's market value", V.UsualLabel(r))
                -- Codex review, 2026-11-30: one price for an item wherever a rule reads one
                assert.same({ 300, 1, nil, nil, { market = 300, was = 100000 } },
                    { V.UnitPrice({ ah = 100000, age = 0, tsm = tsm({ market = 300 }) }) })
                assert.same({ 100000, 1 }, { V.UnitPrice({ ah = 100000, age = 0 }) })
                assert.same({ nil, 0 }, { V.UnitPrice({ tsm = tsm({ market = 300 }) }) }, "no auction price: nothing to cap")
                assert.equal("the 3-day median", V.UsualLabel({ scans = 3 }))
                assert.equal("the 1-day median", V.UsualLabel(nil))
            end)
        end)

        it("the age gate still uses the last scan's age", function()
            assert.equal("staple trade good (price 8 days old)",
                V.Evaluate(item(), { ah = 40, age = 8, history = hist(40, 60, 65) }, S).reason)
        end)
    end)

    describe("server day", function()
        local LAUNCH = V.LAUNCH_EPOCH

        it("counts days since Forever's launch, 0 before it", function()
            assert.equal(1793833200, LAUNCH, "2026-11-04 15:00 PST")
            assert.equal(0, V.ServerDay(LAUNCH - 15 * 86400))
            assert.equal(0, V.ServerDay(LAUNCH))
            assert.equal(0, V.ServerDay(LAUNCH + 86399))
            assert.equal(1, V.ServerDay(LAUNCH + 86400))
            assert.equal(35, V.ServerDay(LAUNCH + 35 * 86400 + 100), "Dec 9, first raids")
            assert.is_nil(V.ServerDay(nil))
        end)

        it("a realm first seen before the launch date counts from when it was first seen", function()
            assert.equal(10, V.ServerDay(LAUNCH, LAUNCH - 10 * 86400))
            assert.equal(2, V.ServerDay(LAUNCH + 2 * 86400, LAUNCH + 86400), "a later first sight changes nothing")
            assert.equal(2, V.ServerDay(LAUNCH + 2 * 86400, "junk"))
        end)
    end)

    describe("liquidity (ALGORITHM-RESEARCH 4.3)", function()
        -- rows newest first: { maxSeen, minSeen }
        local function rows(...)
            local list, day = {}, 100
            for _, pair in ipairs({ ... }) do
                list[#list + 1] = { day = day, maxSeen = pair[1], minSeen = pair[2] or pair[1], available = 1 }
                day = day - 1
            end
            return list
        end

        it("needs two recent and two older scanned days for a trend", function()
            local L = V.Liquidity({ available = 500, history = rows({ 40 }, { 40 }, { 40 }) }, 20)
            assert.same({ available = 500, glut = false }, L)
            L = V.Liquidity({ available = 500, history = rows({ 40 }, { 40 }, { 40 }, { 60 }) }, 20)
            assert.is_nil(L.trend, "one older day isn't enough")
            L = V.Liquidity({ available = 500, history = rows({ 45 }, { 40 }, { 44 }, { 60 }, { 62 }, { 58 }) }, 20)
            assert.equal(44, L.recent)
            assert.equal(60, L.older)
            assert.is_true(math.abs(L.trend - (44 / 60 - 1)) < 1e-9)
            assert.same({ available = nil, glut = false }, V.Liquidity(nil, 20))
        end)

        it("a glut is 10x our count listed and the recent median down 25% or more", function()
            local falling = rows({ 45 }, { 40 }, { 44 }, { 60 }, { 62 }, { 58 }) -- -26.7%
            assert.is_true(V.Liquidity({ available = 200, history = falling }, 20).glut)
            assert.is_false(V.Liquidity({ available = 199, history = falling }, 20).glut, "not enough listed")
            assert.is_false(V.Liquidity({ available = 200, history = falling }, 21).glut)
            assert.is_false(V.Liquidity({ history = falling }, 20).glut, "no quantity known")
            local flat = rows({ 60 }, { 58 }, { 62 }, { 60 }, { 60 })
            assert.is_false(V.Liquidity({ available = 9999, history = flat }, 20).glut, "busy but stable: liquid")
            local gentle = rows({ 50 }, { 50 }, { 50 }, { 60 }, { 60 }) -- -16.7%
            assert.is_false(V.Liquidity({ available = 9999, history = gentle }, 20).glut)
        end)

        it("a glut is valued at the floor of the market with the deposit counted lost", function()
            local history = rows({ 44, 30 }, { 40, 30 }, { 45, 30 }, { 60 }, { 62 }, { 58 })
            -- liquid: 20 x 44c median = 8s 80c x 0.95 = 8s 36c - 60c (half deposit) - 30c = 7s 46c, gain 5s 46c
            local r = V.Evaluate(item(), { ah = 44, available = 100, history = history }, S)
            assert.equal("mail", r.action)
            assert.equal(44, r.ahUnit)
            assert.equal(60, r.depositCounted)
            assert.equal(546, r.gain)
            -- glut: the 30c floor, 6s x 0.95 = 5s 70c - 1s 20c - 30c = 4s 20c, gain 2s 20c: stays
            r = V.Evaluate(item(), { ah = 44, available = 500, history = history }, S)
            assert.equal("keep", r.action)
            assert.is_true(r.liquidity.glut)
            assert.equal(30, r.ahUnit)
            assert.equal(120, r.depositCounted)
            assert.equal(220, r.gain)
        end)
    end)

    describe("no auction price yet (operator, 2026-11-08)", function()
        -- "going to the bank alt on no data is better than holding on the main"
        local potion = function(o)
            local t = item({ itemID = 858, link = "[Lesser Healing Potion]", classID = 0, count = 5, vendor = 5 })
            for k, v in pairs(o or {}) do t[k] = v end
            return t
        end
        local recipe = item({ itemID = 7975, link = "[Plans: Iridescent Hammer]", count = 1, quality = 2, classID = 9,
            subclassID = 4, vendor = 450 })

        it("goes to the bank alt on any launch day, with no gain made up", function()
            for _, day in ipairs({ 0, 13, 14, 90 }) do
                S.serverDay = day
                local r = V.Evaluate(potion(), { ah = nil }, S)
                assert.equal("mail", r.action)
                assert.equal(V.NO_PRICE, r.route)
                assert.is_nil(r.gain)
                assert.is_nil(r.listRoute, "never turned into Bank: it goes to the bank alt as it is")
                assert.equal(25, r.vendor)
                assert.equal(30, r.postage)
            end
            S.serverDay = nil
            assert.equal(V.NO_PRICE, V.Evaluate(potion(), { ah = nil }, S).route, "unknown server day too")
        end)

        it("recipes and green or blue gear too; grey junk stays for the vendor", function()
            assert.equal(V.NO_PRICE, V.Evaluate(recipe, { ah = nil }, S).route, "the screenshot's Plans: Iridescent Hammer")
            assert.equal(V.NO_PRICE, V.Evaluate(potion({ quality = 2, classID = 4 }), { ah = nil }, S).route, "green armor")
            assert.equal(V.NO_PRICE, V.Evaluate(potion({ quality = 3, classID = 2 }), { ah = nil }, S).route, "blue weapon")
            assert.equal(V.NO_PRICE, V.Evaluate(potion({ classID = 4 }), { ah = nil }, S).route, "white armor")
            local junk = V.Evaluate(potion({ quality = 0, classID = 15 }), { ah = nil }, S)
            assert.equal("keep", junk.action)
            assert.equal("junk (no price data)", junk.reason)
            V.UNPRICED_GEAR = false
            assert.equal("no price", V.Evaluate(potion({ quality = 2, classID = 4 }), { ah = nil }, S).reason,
                "the switch keeps unpriced gear")
            assert.equal(V.NO_PRICE, V.Evaluate(recipe, { ah = nil }, S).route, "recipes aren't gear")
            V.UNPRICED_GEAR = true
        end)

        it("never when the price call failed or over a current price; a stale price goes too (operator, 2026-11-08)", function()
            local failed = V.Evaluate(potion(), { ah = nil, failed = true }, S)
            assert.equal("keep", failed.action)
            assert.equal("no price", failed.reason)
            assert.is_true(failed.failed)
            assert.equal("keep", V.Evaluate(item(), { ah = nil, failed = true }, S).action, "a staple neither (AGENTS safety)")
            local deOn = V.Settings(nil, true)
            local robe = potion({ count = 1, quality = 2, classID = 4, vendor = 300 })
            assert.equal("de", V.Evaluate(robe, { ah = nil, de = 5000 }, deOn).route)
            local failedDE = V.Evaluate(robe, { ah = nil, failed = true, de = 5000 }, deOn)
            assert.equal("keep", failedDE.action, "a failed auction call keeps it even when disenchanting pays (Codex review)")
            assert.is_true(failedDE.failed)
            local stale = V.Evaluate(potion(), { ah = 40, age = 8 }, S)
            assert.equal(V.NO_PRICE, stale.route, "\"Stale prices go too\"")
            assert.equal("auction price too old (8 days)", stale.reason)
            assert.is_nil(stale.gain, "the old price isn't used")
            assert.equal("ah", V.Evaluate(potion(), { ah = 4000, age = 7 }, S).route, "7 days still counts")
            assert.equal("keep", V.Evaluate(potion({ quality = 0, classID = 15 }), { ah = 40, age = 8 }, S).action,
                "stale junk stays for the vendor")
            S = V.Settings(nil, true)
            local green = potion({ count = 1, quality = 2, classID = 4, vendor = 500 })
            assert.equal(V.NO_PRICE, V.Evaluate(green, { ah = 90000, age = 8, de = 100 }, S).route,
                "stale AH, disenchanting doesn't pay: to the bank alt")
            assert.equal("not worth it", V.Evaluate(item(), { ah = 40 }, S).reason, "priced: the numbers decide")
        end)

        it("the hard keeps and the profession keep come first", function()
            for _, o in ipairs({ { locked = true }, { bound = true }, { quest = true }, { questFor = "Goulash" },
                { inUse = true }, { conjured = true }, { itemID = 5512 } }) do
                assert.equal("keep", V.Evaluate(potion(o), { ah = nil }, S).action)
            end
            assert.equal("profession tool", V.Evaluate(potion({ itemID = 2901 }), { ah = nil }, S).reason)
            S.professions = { 197 }
            assert.equal("your Tailoring needs it", V.Evaluate(item({ subclassID = 5 }), { ah = nil }, S).reason)
        end)

        it("disenchanting that doesn't pay leaves the auction house open: to the bank alt", function()
            S = V.Settings(nil, true)
            local green = potion({ count = 1, quality = 2, classID = 4, vendor = 500 })
            local r = V.Evaluate(green, { ah = nil, de = 100 }, S)
            assert.equal(V.NO_PRICE, r.route)
            assert.is_nil(r.gain, "the loss on disenchanting isn't counted as its gain")
            assert.equal("de", V.Evaluate(green, { ah = nil, de = 5000 }, S).route, "disenchanting that pays still wins")
            assert.equal("not worth it", V.Evaluate(green, { ah = 400, de = 100 }, S).reason, "priced: the numbers decide")
        end)

        it("a staple trade good is mailed as a common item, whatever the launch day or quality", function()
            for _, day in ipairs({ 0, 13, 14, 90 }) do
                S.serverDay = day
                local r = V.Evaluate(item({ itemID = 2835, link = "[Rough Stone]", count = 10, vendor = 2 }), { ah = nil }, S)
                assert.equal("common", r.route)
                assert.equal("staple trade good (no price yet)", r.reason)
            end
            local essence = item({ itemID = 10938, link = "[Lesser Magic Essence]", quality = 2, subclassID = 12, count = 2 })
            S.serverDay = 40
            assert.equal("common", V.Evaluate(essence, { ah = nil }, S).route)
            S.serverDay = 10
            assert.equal("bank", V.Evaluate(essence, { ah = nil }, S).route, "late demand before the raids: Bank on top")
        end)
    end)

    describe("staple trade goods (the flat rules, operator, 2026-11-08)", function()
        it("is one table of item IDs to names: cloth, leather, ore, bars, stone, herbs, elemental, enchanting", function()
            local n = 0
            for id, name in pairs(V.STAPLES) do
                n = n + 1
                assert.equal("number", type(id))
                assert.equal("string", type(name))
            end
            assert.is_true(n >= 100, "the list in the PR")
            for _, id in ipairs({ 2589, 14047, 2318, 2770, 3860, 2835, 2447, 13468, 7068, 10940, 14344 }) do
                assert.truthy(V.STAPLES[id], id)
            end
            assert.is_true(V.IsStaple({ itemID = 4306 }))
            assert.is_false(V.IsStaple({ itemID = 858 }))
            assert.is_false(V.IsStaple({}))
        end)

        it("agrees with the names the addon's other tables give the same IDs", function()
            local ns = loadAddon()
            local others = {}
            for _, list in pairs(ns.Tiers.DONE) do
                for _, row in ipairs(list) do others[row[1]] = row[3] end
            end
            for id, name in pairs(V.LATE_METALS) do others[id] = name end
            for id, name in pairs(V.STARTER_HERBS) do others[id] = name end
            local checked = 0
            for id, name in pairs(V.STAPLES) do
                if others[id] then
                    assert.equal(others[id], name, "item " .. id)
                    checked = checked + 1
                end
            end
            assert.is_true(checked >= 40, "cross-checked " .. checked)
        end)

        it("without any price source, a non-white staple is mailed too; other greens stay", function()
            local essence = item({ itemID = 10938, link = "[Lesser Magic Essence]", quality = 2, subclassID = 12, count = 2 })
            local r = V.Evaluate(essence, nil, S)
            assert.equal("mail", r.action)
            assert.equal("staple trade good (no price data)", r.reason)
            assert.equal("uncommon or better (no price data)",
                V.Evaluate(item({ itemID = 5000, quality = 2, classID = 4 }), nil, S).reason)
            assert.equal("junk (no price data)", V.Evaluate(item({ quality = 0 }), nil, S).reason, "a grey never")
        end)
    end)

    describe("recipes (operator, 2026-11-08)", function()
        it("knows each recipe's crafting profession from its subclass (Enum.ItemRecipeSubclass)", function()
            local function of(sub) return V.RecipeProfession({ classID = 9, subclassID = sub }) end
            assert.equal(165, of(1), "Leatherworking")
            assert.equal(197, of(2), "Tailoring")
            assert.equal(202, of(3), "Engineering")
            assert.equal(164, of(4), "Blacksmithing")
            assert.equal(185, of(5), "Cooking")
            assert.equal(171, of(6), "Alchemy")
            assert.equal(129, of(7), "First Aid")
            assert.equal(333, of(8), "Enchanting")
            assert.is_nil(of(0), "a book")
            assert.is_nil(of(9), "Fishing: not a crafting profession")
            assert.is_nil(V.RecipeProfession({ classID = 7, subclassID = 4 }), "not a recipe")
            for _, id in pairs(V.RECIPE_PROFESSION) do assert.truthy(V.PROFESSION_MATS[id], "bindable: " .. id) end
        end)
    end)

    describe("bank (ALGORITHM-RESEARCH 4.4)", function()
        local function dust(o)
            local t = item({ itemID = 10940, link = "[Strange Dust]", subclassID = 12, count = 10, vendor = 2 })
            for k, v in pairs(o or {}) do t[k] = v end
            return t
        end

        it("knows which trade goods sell later: enchanting, herbs past the starters, elementals, high metals", function()
            assert.equal("enchanting materials", V.LateDemand(dust()))
            assert.equal("herbs", V.LateDemand(item({ itemID = 2453, subclassID = 9 })), "Bruiseweed")
            assert.is_nil(V.LateDemand(item({ itemID = 2447, subclassID = 9 })), "Peacebloom sells now")
            assert.equal("elemental materials", V.LateDemand(item({ itemID = 7067, subclassID = 10 })))
            assert.equal("high-level metal", V.LateDemand(item({ itemID = 3858, subclassID = 7 })), "Mithril Ore")
            assert.is_nil(V.LateDemand(item({ itemID = 2770, subclassID = 7 })), "Copper Ore")
            assert.is_nil(V.LateDemand(item({ subclassID = 5 })), "cloth")
            assert.is_nil(V.LateDemand(item({ classID = 4, subclassID = 12 })), "armor")
        end)

        it("banks a late-demand item that would be mailed for the auction house, until the raids open", function()
            S.serverDay = 10
            local r = V.Evaluate(dust(), { ah = 100 }, S)
            assert.equal("mail", r.action)
            assert.equal("bank", r.route)
            assert.equal("ah", r.listRoute)
            assert.equal("bank: enchanting materials sell once raids open (launch day 35)", r.reason)
            assert.equal(950 - 6 - 30 - 20, r.gain, "the gain it would bring listed today (half of the 12c deposit)")
            S.serverDay = 34
            assert.equal("bank", V.Evaluate(dust(), { ah = 100 }, S).route)
            S.serverDay = 35
            assert.equal("ah", V.Evaluate(dust(), { ah = 100 }, S).route)
            S.serverDay = nil
            assert.equal("ah", V.Evaluate(dust(), { ah = 100 }, S).route, "unknown server day: never")
        end)

        it("only what would be mailed anyway: a dud stays, disenchanting is never banked", function()
            S.serverDay = 10
            assert.equal("not worth it", V.Evaluate(dust(), { ah = 5 }, S).reason)
            assert.equal("locked", V.Evaluate(dust({ locked = true }), { ah = 100 }, S).reason)
            S = V.Settings(nil, true)
            S.serverDay = 10
            local green = item({ count = 1, quality = 2, classID = 4, subclassID = 12, vendor = 50 })
            assert.equal("de", V.Evaluate(green, { ah = 100, de = 1000 }, S).route)
        end)

        it("banks common items too (no Auctionator, or an unpriced staple)", function()
            S.serverDay = 10
            local r = V.Evaluate(dust(), nil, S)
            assert.equal("bank", r.route)
            assert.equal("common", r.listRoute)
            assert.equal("bank", V.Evaluate(dust(), { ah = nil }, S).route, "a staple, no price yet")
            S.serverDay = 40
            assert.equal("common", V.Evaluate(dust(), nil, S).route)
            assert.equal("staple trade good (no price yet)", V.Evaluate(dust(), { ah = nil }, S).reason)
        end)

        it("banks a flooded market that was worth 1.5x more last week, until launch day 60", function()
            local function rows(...)
                local list, day = {}, 100
                for _, pair in ipairs({ ... }) do
                    list[#list + 1] = { day = day, maxSeen = pair[1], minSeen = pair[2] or pair[1] }
                    day = day - 1
                end
                return list
            end
            local history = rows({ 88, 60 }, { 80, 60 }, { 90, 60 }, { 120 }, { 124 }, { 116 })
            S.serverDay = 20
            -- glut: floor 60c x 20 = 12s x 0.95 = 11s 40c - 1s 20c - 30c = 9s 90c, gain 7s 90c: mails; 120c >= 1.5 x 60c
            local r = V.Evaluate(item(), { ah = 88, available = 1000, history = history }, S)
            assert.equal("bank", r.route)
            assert.equal("bank: the market is flooded (1000 listed, -27% vs last week)", r.reason)
            assert.equal(790, r.gain)
            S.serverDay = 60
            assert.equal("ah", V.Evaluate(item(), { ah = 88, available = 1000, history = history }, S).route)
            S.serverDay = 20
            assert.equal("ah", V.Evaluate(item(), { ah = 88, available = 100, history = history }, S).route, "no glut")
            local shallow = rows({ 88, 85 }, { 80, 85 }, { 90, 85 }, { 120 }, { 124 }, { 116 }) -- 120 < 1.5 x 85
            assert.equal("ah", V.Evaluate(item(), { ah = 88, available = 1000, history = shallow }, S).route)
            local sword = item({ classID = 2, subclassID = 7, quality = 1, count = 1, vendor = 0 })
            local price = { ah = 8800, available = 50, history = rows({ 8800, 6000 }, { 8000, 6000 }, { 9000, 6000 },
                { 12000 }, { 12400 }, { 11600 }) }
            assert.equal("ah", V.Evaluate(sword, price, S).route, "a glut of gear is listed, never banked (trade goods only)")
            assert.is_true(V.Evaluate(sword, price, S).liquidity.glut)
        end)
    end)

    describe("minimum gain over the server's life (ALGORITHM-RESEARCH 4.5)", function()
        it("is the setting until the raids open, then grows by 1/180 a day, at most to twice", function()
            assert.equal(500, V.MinGain(S))
            S.serverDay = 34
            assert.equal(500, V.MinGain(S))
            S.serverDay = 35
            assert.equal(500, V.MinGain(S))
            S.serverDay = 90
            assert.equal(652, V.MinGain(S), "500 x (1 + 55 / 180)")
            assert.equal(652, V.Threshold(200, S))
            assert.equal(2500, V.Threshold(10000, S), "the percentage still wins when it's more")
            S.serverDay = 1000
            assert.equal(1000, V.MinGain(S))
            S.minGain = 0
            assert.equal(0, V.MinGain(S))
            S.minGain, S.serverDay = 100, 62
            assert.equal(115, V.MinGain(S), "integer arithmetic: 100 + floor(100 x 27 / 180), not floor(114.99...)")
        end)

        it("changes the verdict: 20 Linen at 49c mails at launch, not at launch day 90", function()
            -- 980 x 0.95 = 931 - 60 - 30 - 200 = 6s 41c
            assert.equal("mail", V.Evaluate(item(), { ah = 49 }, S).action)
            S.serverDay = 90
            local r = V.Evaluate(item(), { ah = 49 }, S)
            assert.equal("keep", r.action)
            assert.equal(641, r.gain)
            assert.equal(652, r.threshold)
            assert.equal("mail", V.Evaluate(item(), { ah = 60 }, S).action, "8s 50c still clears it")
        end)
    end)

    describe("disenchant", function()
        local green
        before_each(function()
            green = item({ itemID = 5000, link = "[Green Gloves]", count = 1, quality = 2, classID = 4, vendor = 50 })
            S = V.Settings(nil, true)
        end)

        it("is compared only when on, for uncommon+ armor and weapons", function()
            assert.is_true(V.CanDisenchant(green))
            assert.is_true(V.CanDisenchant(item({ quality = 3, classID = 2 })))
            assert.is_false(V.CanDisenchant(item({ quality = 1, classID = 4 })), "white gear")
            assert.is_false(V.CanDisenchant(item({ quality = 2, classID = 7 })), "trade goods")
            local r = V.Evaluate(green, { de = 1000 }, S)
            assert.equal("mail", r.action)
            assert.equal("de", r.route)
            assert.equal(1000 - 30, r.deNet)
            assert.equal(920, r.gain)
            S.disenchant = false
            assert.equal(V.NO_PRICE, V.Evaluate(green, { de = 1000 }, S).route, "no auction price: to the bank alt")
        end)

        it("the better of AH and disenchant wins", function()
            -- AH: 950 - floor(2.5) x 12 - 30 = 896; DE: 1970
            assert.equal("de", V.Evaluate(green, { ah = 1000, de = 2000 }, S).route)
            -- AH: 2850 - 24 - 30 = 2796; DE: 970
            assert.equal("ah", V.Evaluate(green, { ah = 3000, de = 1000 }, S).route)
        end)
    end)

    describe("without Auctionator", function()
        it("mails plain white items and keeps grey junk and uncommon or better", function()
            local r = V.Evaluate(item(), nil, S)
            assert.equal("mail", r.action)
            assert.equal("common", r.route)
            assert.equal("junk (no price data)", V.Evaluate(item({ quality = 0 }), nil, S).reason)
            assert.equal("uncommon or better (no price data)", V.Evaluate(item({ itemID = 5000, quality = 2 }), nil, S).reason)
        end)
    end)

    it("keeps locked, soulbound, quest, in-use and not-yet-loaded items before looking at prices", function()
        local rich = { ah = 100000 }
        assert.equal("locked", V.Evaluate(item({ locked = true, bound = true }), rich, S).reason)
        assert.equal("soulbound", V.Evaluate(item({ bound = true }), rich, S).reason)
        assert.equal("quest item", V.Evaluate(item({ quest = true }), rich, S).reason)
        assert.equal("in use", V.Evaluate(item({ inUse = true }), rich, S).reason)
        local unloaded = item()
        unloaded.vendor = nil
        assert.equal("item info not loaded yet", V.Evaluate(unloaded, rich, S).reason)
        assert.equal("locked", V.Evaluate(item({ locked = true }), nil, S).reason, "also without Auctionator")
    end)

    describe("profession materials", function()
        local cloth = { link = "[Linen Cloth]", itemID = 2589, count = 20, stacks = 1, quality = 1, classID = 7,
            subclassID = 5, vendor = 10 }

        it("knows the crafting professions by skill line, and ignores gathering ones", function()
            local list = V.CraftingProfessions({ 186, { skillLine = 197 }, 333, 999, "junk" })
            assert.equal(2, #list)
            assert.equal("Tailoring", list[1].name)
            assert.equal("cloth", list[1].mats)
            assert.equal("Enchanting", list[2].name)
            assert.same({}, V.CraftingProfessions(nil))
        end)

        it("names the profession that needs a trade good, by its subclass", function()
            assert.equal("Tailoring", V.NeededBy(cloth, { 197 }))
            assert.equal("First Aid", V.NeededBy(cloth, { 129 }))
            assert.is_nil(V.NeededBy({ itemID = 4306, classID = 7, subclassID = 5 }, { 164, 186 }),
                "a blacksmith miner doesn't need Silk Cloth (Linen it levels with, to 105)")
            assert.equal("Blacksmithing", V.NeededBy({ classID = 7, subclassID = 7 }, { 164 }))
            assert.equal("Engineering", V.NeededBy({ classID = 7, subclassID = 1 }, { 202 }))
            assert.equal("Enchanting", V.NeededBy({ classID = 7, subclassID = 12 }, { 333 }))
            assert.equal("Alchemy", V.NeededBy({ classID = 7, subclassID = 9 }, { 171 }))
            assert.is_nil(V.NeededBy({ classID = 7, subclassID = 10 }, { 164, 171, 202 }), "elementals stay mailable")
            assert.is_nil(V.NeededBy({ classID = 4, subclassID = 5 }, { 197 }), "cloth armour isn't a material")
            assert.is_nil(V.NeededBy(cloth, nil))
        end)

        it("on my bank alt: the materials are mailed to be banked, behind every hard keep and the no-price rule", function()
            S.professions = { 197 }
            S.matsToBankAlt = true
            local rich = { ah = 1000, exact = true, age = 0 }
            local white = { classID = 7, subclassID = 5, quality = 1, vendor = 13, count = 20, stacks = 1 }
            local r = V.Evaluate(white, rich, S)
            assert.same({ "mail", "bank", "bank: your Tailoring needs it", "Tailoring", true, 260, 30 },
                { r.action, r.route, r.reason, r.neededBy, r.craftBank, r.vendor, r.postage })
            assert.equal("mail", V.Evaluate(white, nil, S).action, "no price source: a white item still goes")
            local green = { classID = 7, subclassID = 5, quality = 2, vendor = 13, count = 1, stacks = 1 }
            assert.equal("keep", V.Evaluate(green, nil, S).action, "no price source: only white items and staples go")
            assert.equal("your Tailoring needs it", V.Evaluate(green, nil, S).reason)
            assert.equal("keep", V.Evaluate(white, { failed = true }, S).action, "a failed price call mails nothing")
            local unloaded = { classID = 7, subclassID = 5, quality = 1, count = 1, stacks = 1 }
            assert.equal("keep", V.Evaluate(unloaded, rich, S).action, "item data not loaded: stays")
            for _, hard in ipairs({ "locked", "bound", "quest", "inUse" }) do
                local it = { classID = 7, subclassID = 5, quality = 1, vendor = 13, count = 1, stacks = 1, [hard] = true }
                assert.equal("keep", V.Evaluate(it, rich, S).action, hard)
            end
            S.keepProfessionMats = false
            assert.is_nil(V.Evaluate(white, rich, S).craftBank, "keep off: valued like anything else")
            S.keepProfessionMats, S.matsToBankAlt = true, false
        end)

        it("keeps the materials before any pricing, unless the setting is off", function()
            S.professions = { 197 }
            local rich = { ah = 1000, exact = true, age = 0 }
            local r = V.Evaluate(cloth, rich, S)
            assert.equal("keep", r.action)
            assert.equal("your Tailoring needs it", r.reason)
            S.keepProfessionMats = false
            assert.equal("mail", V.Evaluate(cloth, rich, S).action)
            S.keepProfessionMats = true
            S.professions = { 186 }
            assert.equal("mail", V.Evaluate(cloth, rich, S).action, "a miner mails cloth")
            assert.equal("locked", V.Evaluate({ locked = true, classID = 7, subclassID = 5 }, rich, S).reason,
                "a lock is still the first reason")
        end)

        it("knows the gathering professions and what they bring in", function()
            local list = V.GatheringProfessions({ 186, { skillLine = 182 }, 197, 393, 356, "junk" })
            assert.equal(4, #list)
            assert.same({ "Mining", "Herbalism", "Skinning", "Fishing" },
                { list[1].name, list[2].name, list[3].name, list[4].name })
            assert.equal("Mining", V.GatheredBy({ classID = 7, subclassID = 7 }, { 164, 186 }))
            assert.equal("Herbalism", V.GatheredBy({ classID = 7, subclassID = 9 }, { 182 }))
            assert.equal("Skinning", V.GatheredBy({ classID = 7, subclassID = 6 }, { 393 }))
            assert.equal("Fishing", V.GatheredBy({ classID = 7, subclassID = 8 }, { 356 }))
            assert.is_nil(V.GatheredBy(cloth, { 186, 182, 393, 356 }), "nobody gathers cloth")
            assert.is_nil(V.GatheredBy({ classID = 4, subclassID = 7 }, { 186 }), "trade goods only")
        end)

        it("'Sell what I gather' (off by default): a gatherer-crafter mails what they gather", function()
            local ore = { classID = 7, subclassID = 7, quality = 1, vendor = 5, count = 20 }
            local herb = { classID = 7, subclassID = 9, quality = 1, vendor = 5, count = 20 }
            local rich = { ah = 1000, exact = true, age = 0 }
            S.professions = { 164, 186 } -- Blacksmithing and Mining
            assert.is_false(S.sellGathered)
            assert.equal("your Blacksmithing needs it", V.Evaluate(ore, rich, S).reason, "off: kept for the craft")
            S.sellGathered = true
            assert.equal("mail", V.Evaluate(ore, rich, S).action, "on: the ore goes to the bank alt to be sold")
            S.professions = { 164, 171, 186 } -- Blacksmithing, Alchemy, Mining: herbs aren't gathered here
            assert.equal("your Alchemy needs it", V.Evaluate(herb, rich, S).reason)
            S.professions = { 197 }
            assert.equal("your Tailoring needs it", V.Evaluate(cloth, rich, S).reason, "no gathering profession: no change")
            assert.equal("locked", V.Evaluate({ locked = true, classID = 7, subclassID = 7 }, rich, S).reason)
            S.sellGathered = false
        end)
    end)

    describe("settings", function()
        it("defaults: 24h, 5% cut, 30c postage, 5s and 25%, 7 days", function()
            assert.same({ duration = 3, relistFactor = 0.5, cut = 0.05, postage = 30, minGain = 500, minGainPct = 0.25,
                maxAgeDays = 7, disenchant = false, keepProfessionMats = true, matsToBankAlt = false, sellGathered = false,
                sendAuction = true, sendDisenchant = true, sendBank = true, sendVendor = false, keepBest = true,
                handDownBags = true, sendFood = true }, S)
        end)

        it("disenchant follows Disenchantry until the player sets it", function()
            assert.is_true(V.Settings(nil, true).disenchant)
            assert.is_false(V.Settings({ disenchant = false }, true).disenchant)
            assert.is_true(V.Settings({ disenchant = true }, false).disenchant)
        end)

        it("ignores unknown keys, wrong types and durations that don't exist", function()
            local s = V.Settings({ duration = 9, minGain = "lots", other = 1 }, false)
            assert.equal(3, s.duration)
            assert.equal(500, s.minGain)
            assert.is_nil(s.other)
        end)
    end)

    it("formats money", function()
        assert.equal("0c", V.Money(0))
        assert.equal("45c", V.Money(45))
        assert.equal("4s 10c", V.Money(410))
        assert.equal("1g 5c", V.Money(10005))
        assert.equal("-1s 20c", V.Money(-120))
        assert.equal("3g 20s", V.Money(32000))
    end)

    describe("Verdict (the bag tag; was BankAlt.Verdict)", function()
        it("a pin valued for the bank alt is a bank-here pin only where pins bank here", function()
            local it = { result = { action = "mail", route = "bank", pinned = true } }
            assert.equal("b", V.Verdict(it, false))
            assert.equal("here", V.Verdict(it, true))
        end)

        it("reads routes, bindings and returns, not the reason text", function()
            assert.equal("ah", V.Verdict({ result = { action = "mail", route = "ah", reason = "x" } }, false))
            assert.equal("friend", V.Verdict({ result = { action = "mail", route = "friend", to = "Bob" } }, false))
            assert.equal("return", V.Verdict({ result = { action = "mail", route = "return", to = "Bob" } }, false))
            assert.is_nil(V.Verdict({}, false))
            local junk = V.Evaluate(item({ quality = 0 }), { failed = true }, S)
            assert.equal("v", V.Verdict({ result = junk, quality = 0, vendor = 10 }, false))
        end)

        it("the default cap lives here, and the bindings' default is the same", function()
            local ns = loadAddon()
            assert.equal(1000, ns.Valuation.DEFAULT_CAP)
            assert.equal(ns.Valuation.DEFAULT_CAP, ns.Routes.DEFAULT_CAP)
        end)
    end)
end)
