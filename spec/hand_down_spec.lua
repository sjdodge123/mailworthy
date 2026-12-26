-- Hand down bags (HandDown.lua; operator, 2026-12-06: "lets add a feature to automatically route bags to
-- alts when they're no longer bigger than any used locally. include bank bags"). The picks: the
-- highest-level alt that could use it; to the alt whatever its price; a spare bigger than one this
-- character uses stays; until the bank has been seen, only the carried bags count (operator, 2026-12-26); the
-- Settings toggle is "Hand down bags".
local loadAddon = require("spec.support.load_addon")

local LINEN, WOOLEN, SILK, MAGEWEAVE, RUNECLOTH, MOONCLOTH = 4238, 4240, 4245, 10050, 14046, 14155
local SLOTS = { [LINEN] = 6, [WOOLEN] = 8, [SILK] = 10, [MAGEWEAVE] = 12, [RUNECLOTH] = 14, [MOONCLOTH] = 16 }
local NAMES = { [LINEN] = "Linen Bag", [WOOLEN] = "Woolen Bag", [SILK] = "Small Silk Pack", [MAGEWEAVE] = "Mageweave Bag",
    [RUNECLOTH] = "Runecloth Bag", [MOONCLOTH] = "Mooncloth Bag" }
local QUIVER = 2101
local BOB, CID = "Bob Alt", "Cid Alt"
local BANK_ALT = "Roknua Themicrulah"
local REALM, FACTION = "Classic Beta PvP", "Alliance"

describe("hand down bags", function()
    local ns, prices

    --- Every row of an item in a fresh scan: { where = "mail" / "keep", to, count, reason, item }.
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
    local function bag(slot, itemID, o)
        o = o or {}
        local it = WowStub.item(itemID, NAMES[itemID], { class = 1, subclass = 0, sell = o.sell or 50, bound = o.bound })
        WowStub.setBag(0, slot, it)
        WowStub.state.tooltipLines[itemID] = { SLOTS[itemID] .. " Slot Bag" }
        if o.price then prices[it.hyperlink] = o.price end
        return it
    end
    local function carry(a, b, c, d)
        local n = WowStub.state.numSlots
        n[1], n[2], n[3], n[4] = a, b, c, d
    end
    --- This character's bank, seen: its bag slots' sizes ({}: none bought, nil: a bank without bag slots).
    local function bank(sizes)
        WowStub.state.bankBags = sizes
        ns.Fire("BANKFRAME_OPENED")
        ns.Fire("BANKFRAME_CLOSED")
    end
    local function alt(name, level, carried, bankBags, more)
        local key = ns.Characters.Key(name, REALM, FACTION)
        MailworthyDB.characters[key] = { name = name, realm = REALM, faction = FACTION, class = "MAGE", level = level,
            professions = {} }
        MailworthyDB.bags = MailworthyDB.bags or {}
        MailworthyDB.bags[key] = { carried = carried, bank = bankBags, at = 1 }
        for k, v in pairs(more or {}) do MailworthyDB.bags[key][k] = v end
        return MailworthyDB.bags[key]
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
        carry(14, 14, 12, 10)
    end)

    describe("the rule (pure)", function()
        local Plan
        before_each(function() Plan = ns.HandDown.Plan end)

        it("the operator's case: a spare 8 no bigger than any here goes to the highest-level alt that could use it", function()
            local me = { carried = { 14, 14, 12, 10 }, bank = { 10, 8 } }
            local alts = { { name = BOB, level = 40, carried = { 8, 6, 6, 0 } },
                { name = CID, level = 52, carried = { 10, 10, 8, 8 }, bank = { 6 } } }
            assert.same({ { to = CID, slots = 8, beats = 6, where = "bank" } }, Plan({ { slots = 8 } }, me, alts))
            -- Bob, were he the higher level
            alts[1].level = 60
            assert.same({ { to = BOB, slots = 8, beats = 0, where = "bags" } }, Plan({ { slots = 8 } }, me, alts))
        end)

        it("a spare bigger than one this character uses stays; one per slot it beats", function()
            local me = { carried = { 14, 14, 12, 10 }, bank = {} }
            local plan = Plan({ { slots = 12 }, { slots = 12 } }, me, {})
            assert.same({ keep = "bigger", slots = 12, beats = 10, where = "bags" }, plan[1])
            assert.is_false(plan[2], "the second 12 beats nothing now: the normal rule (no alt)")
            -- an empty slot counts as 0, in the bags and in the bank
            assert.same({ keep = "bigger", slots = 6, beats = 0, where = "bags" },
                Plan({ { slots = 6 } }, { carried = { 14, 14, 12, 0 }, bank = {} }, {})[1])
            assert.same({ keep = "bigger", slots = 6, beats = 0, where = "bank" },
                Plan({ { slots = 6 } }, { carried = { 14, 14, 12, 10 }, bank = { 12, 0 } }, {})[1])
            -- bigger than a bank bag only
            assert.same({ keep = "bigger", slots = 10, beats = 8, where = "bank" },
                Plan({ { slots = 10 } }, { carried = { 14, 14, 12, 10 }, bank = { 8 } }, {})[1])
        end)

        it("the same size is no bigger: it is handed down", function()
            local me = { carried = { 10, 10, 10, 10 }, bank = { 10 } }
            assert.same({ { to = BOB, slots = 10, beats = 8, where = "bags" } },
                Plan({ { slots = 10 } }, me, { { name = BOB, level = 20, carried = { 8, 10, 10, 10 } } }))
            assert.same({ false }, Plan({ { slots = 10 } }, me, { { name = BOB, level = 20, carried = { 10, 10, 10, 10 } } }))
        end)

        -- Operator, 2026-12-26: "this should be default instead to mail them away as long as the current inventory
        -- doesnt need them. if the bank is opened later and bags are needed we can mail them back".
        it("the bank not seen: the carried bags decide; the alt hands it back once the bank needs it", function()
            local me = { carried = { 14, 14, 12, 10 } } -- bank = nil
            local alts = { { name = BOB, level = 40, carried = { 6, 6, 6, 6 } } }
            local plan = Plan({ { slots = 8 }, { slots = 12 } }, me, alts)
            assert.same({ to = BOB, slots = 8, beats = 6, where = "bags" }, plan[1], "handed down, not kept waiting")
            assert.equal("bigger", plan[2].keep, "bigger than a carried one: it stays whatever the bank holds")
            assert.equal(10, plan[2].beats)
            assert.same({ false }, Plan({ { slots = 8 } }, me, {}), "nobody could use it: the normal rule")
            -- Later, on the alt: the bag still spare (it carries bigger ones by now), and this one's bank seen.
            local bob = { carried = { 10, 10, 10, 10 } }
            local main = { name = CID, level = 60, carried = me.carried, bank = { 6 } }
            assert.same({ { to = CID, slots = 8, beats = 6, where = "bank" } }, Plan({ { slots = 8 } }, bob, { main }))
        end)

        it("a quiver or a profession bag in a slot is never compared", function()
            local me = { carried = { 16, 16, 16, -10 }, bank = { -12 } }
            assert.same({ false }, Plan({ { slots = 14 } }, me, {}))
            assert.same({ false }, Plan({ { slots = 14 } }, { carried = { 14, 14, 14, 14 }, bank = {} },
                { { name = BOB, level = 40, carried = { -8, 16, 16, 16 } } }))
        end)

        it("the biggest spares are placed first, each in the list's own order", function()
            local me = { carried = { 10, 10, 10, 10 }, bank = {} }
            local alts = { { name = BOB, level = 40, carried = { 6, 6, 6, 6 } } }
            local plan = Plan({ { slots = 8 }, { slots = 12 }, { slots = 8 } }, me, alts)
            assert.equal(BOB, plan[1].to)
            assert.equal("bigger", plan[2].keep)
            assert.equal(BOB, plan[3].to)
        end)

        it("an alt is handed one bag per slot it could use: its spares and what is on its way count", function()
            local me = { carried = { 10, 10, 10, 10 }, bank = {} }
            local alts = { { name = BOB, level = 40, carried = { 10, 10, 10, 6 } } }
            local plan = Plan({ { slots = 10 }, { slots = 10 } }, me, alts)
            assert.equal(BOB, plan[1].to)
            assert.is_false(plan[2], "Bob has one slot under 10")
            alts[1].spare = { 10 }
            assert.same({ false }, Plan({ { slots = 10 } }, me, alts), "the spare 10 Bob holds is his")
            alts[1].spare, alts[1].sent = nil, { 10 }
            assert.same({ false }, Plan({ { slots = 10 } }, me, alts), "the 10 already mailed to Bob is his")
            alts[1].sent = { 8 }
            assert.same({ { to = BOB, slots = 10, beats = 8, where = "bags" } }, Plan({ { slots = 10 } }, me, alts))
        end)

        it("two bags that stay are never both offered one slot of an alt's (Codex review)", function()
            -- It carries 14/14/6/6: the spare 10 and the spare 8 both stay. Bob has one slot under 10.
            local me = { carried = { 14, 14, 6, 6 }, bank = {} }
            local alts = { { name = BOB, level = 40, carried = { 14, 14, 14, 6 } } }
            local plan = Plan({ { slots = 10 }, { slots = 8 } }, me, alts)
            assert.equal("bigger", plan[1].keep)
            assert.equal("bigger", plan[2].keep)
            assert.same({ to = BOB, slots = 10, beats = 6, where = "bags" }, plan[1].alt)
            assert.is_nil(plan[2].alt, "Bob's one slot is the 10's: the 8 would improve nothing after it")
            -- and never a slot a handed-down bag already took
            plan = Plan({ { slots = 10 }, { slots = 10 } }, { carried = { 14, 14, 14, 8 }, bank = {} }, alts)
            assert.equal("bigger", plan[1].keep)
            assert.equal(BOB, plan[2].to)
            assert.is_nil(plan[1].alt, "the 10 handed down took Bob's slot")
        end)

        it("the next alt by level takes what the first can't use; the name breaks a tie", function()
            local me = { carried = { 16, 16, 16, 16 }, bank = {} }
            local alts = { { name = CID, level = 30, carried = { 6, 6, 6, 6 } },
                { name = BOB, level = 30, carried = { 8, 8, 8, 8 } } }
            assert.equal(BOB, Plan({ { slots = 10 } }, me, alts)[1].to)
            assert.equal(CID, Plan({ { slots = 8 } }, me, alts)[1].to, "Bob's are 8 already")
            assert.same({ false }, Plan({ { slots = 6 } }, me, alts))
        end)

        it("in words", function()
            local H = ns.HandDown
            assert.equal("bigger than your 10-slot bag", H.KeepText({ keep = "bigger", beats = 10, where = "bags" }))
            assert.equal("you have an empty bag slot", H.KeepText({ keep = "bigger", beats = 0, where = "bags" }))
            assert.equal("bigger than a 8-slot bag in your bank", H.KeepText({ keep = "bigger", beats = 8, where = "bank" }))
            assert.equal("your bank has an empty bag slot", H.KeepText({ keep = "bigger", beats = 0, where = "bank" }))
            assert.equal("bigger than Bob's 6-slot bag", H.ToText({ to = BOB, beats = 6, where = "bags" }))
            assert.equal("Bob has an empty bag slot", H.ToText({ to = BOB, beats = 0, where = "bags" }))
            assert.equal("bigger than a 6-slot bag in Bob's bank", H.ToText({ to = BOB, beats = 6, where = "bank" }))
            assert.equal("Bob's bank has an empty bag slot", H.ToText({ to = BOB, beats = 0, where = "bank" }))
            assert.equal("handdown|bob alt", H.Key(BOB))
        end)

        it("what is on its way stops counting after 30 days", function()
            local H = ns.HandDown
            local now = 100 * 86400
            assert.same({ 10 }, H.Coming({ { slots = 10, at = now - 86400 }, { slots = 12, at = now - 31 * 86400 } }, now))
            assert.same({ { slots = 10, at = now - 86400 } },
                H.KeepComing({ { slots = 10, at = now - 86400 }, { slots = 12, at = now - 31 * 86400 } }, now))
        end)
    end)

    describe("what is recorded", function()
        it("the bags this character carries, read from the game; a quiver is marked, never a size", function()
            assert.same({ 14, 14, 12, 10 }, ns.HandDown.Carried())
            WowStub.state.bagFamily = { [4] = 1 } -- a quiver
            assert.same({ 14, 14, 12, -10 }, ns.HandDown.Carried())
            carry(14, 0, 0, 0)
            WowStub.state.bagFamily = nil
            assert.same({ 14, 0, 0, 0 }, ns.HandDown.Carried())
        end)

        it("at login and at every bag update, for the account: the other characters read it", function()
            ns.Fire("BAG_UPDATE_DELAYED")
            local key = ns.Characters.Key(ns.Characters.Current())
            local rec = MailworthyDB.bags[key]
            assert.same({ 14, 14, 12, 10 }, rec.carried)
            assert.is_nil(rec.bank, "the bank hasn't been seen")
            carry(16, 14, 12, 10)
            bag(1, SILK)
            ns.Fire("BAG_CONTAINER_UPDATE")
            assert.same({ 16, 14, 12, 10 }, MailworthyDB.bags[key].carried)
            assert.same({ 10 }, MailworthyDB.bags[key].spare, "the spare bags it holds")
        end)

        it("the bank's bags only while the bank is open, kept after it closes", function()
            local key = ns.Characters.Key(ns.Characters.Current())
            WowStub.state.bankBags = { 10, 0 }
            ns.Fire("BAG_UPDATE_DELAYED")
            assert.is_nil(MailworthyDB.bags[key].bank, "not at the bank: not read")
            assert.is_nil(ns.HandDown.Me().bank)
            ns.Fire("BANKFRAME_OPENED")
            assert.same({ 10, 0 }, MailworthyDB.bags[key].bank)
            WowStub.state.bankBags = { 10, 12 } -- a bag put in the second slot
            ns.Fire("PLAYERBANKSLOTS_CHANGED")
            assert.same({ 10, 12 }, MailworthyDB.bags[key].bank)
            ns.Fire("BANKFRAME_CLOSED")
            WowStub.state.bankBags = { 0, 0 } -- whatever the game answers away from the bank
            ns.Fire("BAG_UPDATE_DELAYED")
            assert.same({ 10, 12 }, MailworthyDB.bags[key].bank, "as last seen")
            assert.same({ 10, 12 }, ns.HandDown.Me().bank)
        end)

        it("a profession bag in the bank is marked; a bank without bag slots is seen, with none", function()
            WowStub.state.bankBags, WowStub.state.bankFamily = { 12, 8 }, { [2] = 8 }
            ns.HandDown.SetBankOpen(true)
            assert.same({ 12, -8 }, ns.HandDown.BankBags())
            WowStub.state.bankBags = nil -- ShouldUsePlayerBagsInBank: false
            assert.same({}, ns.HandDown.BankBags())
            _G.C_Bank.ShouldUsePlayerBagsInBank = nil -- a client without the call: nothing to compare
            assert.same({}, ns.HandDown.BankBags())
            _G.C_Bank.ShouldUsePlayerBagsInBank = function() error("boom") end
            _G.C_Bank.FetchPurchasedBankTabData = function() return {} end
            assert.is_nil(ns.HandDown.BankBags(), "a call that fails: not known")
        end)

        it("bank data that hasn't arrived is no answer: never saved as a bank without bag slots (Codex review)", function()
            local key = ns.Characters.Key(ns.Characters.Current())
            WowStub.state.bankBags = { 6 }
            local real = _G.C_Bank.FetchPurchasedBankTabData
            _G.C_Bank.FetchPurchasedBankTabData = function() return {} end -- still loading: not even the first tab
            ns.Fire("BANKFRAME_OPENED")
            assert.is_nil(MailworthyDB.bags[key].bank, "an empty list while loading: not seen yet")
            -- the first tab alone, while the game says two are bought: not all of it yet
            _G.C_Bank.FetchPurchasedBankTabData = function() return { { ID = WowStub.BANK_TAB } } end
            _G.C_Bank.FetchNumPurchasedBankTabs = function() return 2 end
            ns.Fire("PLAYERBANKSLOTS_CHANGED")
            assert.is_nil(MailworthyDB.bags[key].bank)
            alt(BOB, 40, { 0, 0, 0, 0 }, {})
            bag(1, WOOLEN)
            assert.equal(BOB, row(WOOLEN).to, "nothing known of the bank: the carried bags decide")
            _G.C_Bank.FetchPurchasedBankTabData = real -- the data arrives
            ns.Fire("BANK_TABS_CHANGED")
            assert.same({ 6 }, MailworthyDB.bags[key].bank)
            ns.Fire("BANKFRAME_CLOSED")
            assert.equal("bigger than a 6-slot bag in your bank", row(WOOLEN).reason)
        end)

        it("the alts a bag could go to: same realm and faction, their bags recorded", function()
            alt(BOB, 40, { 8, 6, 6, 0 }, { 6 })
            alt(CID, 52, { 10, 10, 8, 8 }) -- bank not seen
            MailworthyDB.characters[ns.Characters.Key("Dan Alt", REALM, FACTION)] = { name = "Dan Alt", realm = REALM,
                faction = FACTION, level = 60 } -- hasn't logged in with this version: no bags known
            local horde = ns.Characters.Key("Eve Alt", REALM, "Horde")
            MailworthyDB.characters[horde] = { name = "Eve Alt", realm = REALM, faction = "Horde", level = 60 }
            MailworthyDB.bags[horde] = { carried = { 0, 0, 0, 0 } }
            local list = ns.HandDown.Alts()
            assert.equal(2, #list)
            assert.same({ name = BOB, level = 40, carried = { 8, 6, 6, 0 }, bank = { 6 }, sent = {} }, list[1])
            assert.equal(CID, list[2].name)
            assert.is_nil(list[2].bank)
        end)
    end)

    describe("at the mailbox", function()
        it("a spare bigger than a carried bag stays, with why, no tag, before the price rule", function()
            bank({})
            bag(1, MAGEWEAVE, { price = 15000 }) -- 12 slots, 1g 50s on the auction house
            local r = row(MAGEWEAVE)
            assert.equal("keep", r.where)
            assert.equal("bigger than your 10-slot bag", r.reason)
            assert.is_true(ns.Valuation.Is(r.item.result, ns.Valuation.K.spareBag))
            assert.is_false(ns.Valuation.HardKeep(r.item.result))
            assert.is_nil(ns.Valuation.Verdict(r.item, false), "no bag tag: it is put on from the bags")
        end)

        it("an empty bag slot counts; the bank's bags too", function()
            carry(14, 14, 12, 0)
            bank({})
            bag(1, LINEN)
            assert.equal("you have an empty bag slot", row(LINEN).reason)
            carry(14, 14, 12, 10)
            bank({ 6 })
            bag(1, WOOLEN)
            WowStub.setBag(0, 1, nil)
            bag(2, WOOLEN)
            assert.equal("bigger than a 6-slot bag in your bank", row(WOOLEN).reason)
        end)

        it("the bank not seen: a spare no bigger than a carried bag goes; seen, one the bank could use stays", function()
            alt(BOB, 40, { 6, 6, 6, 6 })
            bag(1, WOOLEN, { price = 9000 })
            local r = row(WOOLEN)
            assert.equal("mail", r.where)
            assert.equal(BOB, r.to)
            bank({ 6 }) -- seen: its 6-slot bag is smaller
            r = row(WOOLEN)
            assert.equal("keep", r.where)
            assert.equal("bigger than a 6-slot bag in your bank", r.reason)
        end)

        it("no bigger than any here: to the highest-level alt that could use it, whatever its price", function()
            bank({ 10, 8 })
            alt(BOB, 40, { 8, 6, 6, 0 })
            alt(CID, 52, { 10, 10, 8, 8 }, { 6 })
            bag(1, WOOLEN, { price = 80000 }) -- 8g: the auction house would take it
            local r = row(WOOLEN)
            assert.equal("mail", r.where)
            assert.equal(CID, r.to)
            local res = r.item.result
            assert.equal("friend", res.route)
            assert.equal("a bigger bag for you", res.what)
            assert.equal("hand down: bigger than a 6-slot bag in Cid's bank", res.reason)
            assert.same({ slots = 8, beats = 6, where = "bank" }, res.handDown)
            assert.equal("friend", ns.Valuation.Verdict(r.item, false), "tagged like any mail to a player")
            -- with a cheap one too, and with no price source at all
            prices = {}
            assert.equal(CID, row(WOOLEN).to)
            _G.Auctionator = nil
            assert.equal(CID, row(WOOLEN).to)
        end)

        it("no alt could use it: the normal rule, as before", function()
            bank({})
            alt(BOB, 40, { 16, 16, 16, 16 }, {})
            bag(1, WOOLEN, { price = 9000 })
            local with = row(WOOLEN)
            ns.Config.Set("handDownBags", false)
            local without = row(WOOLEN)
            assert.equal(without.where, with.where)
            assert.equal(without.reason, with.reason)
            assert.equal(BANK_ALT, with.to)
            assert.equal("ah", with.item.result.route)
        end)

        it("two of one bag: one stays for the slot it beats, the other goes to the alt", function()
            carry(14, 14, 12, 8)
            bank({})
            alt(BOB, 40, { 6, 6, 6, 6 }, {})
            bag(1, SILK)
            bag(2, SILK)
            bag(3, SILK)
            local list, result = rows(SILK)
            assert.equal(2, #list)
            assert.equal("mail", list[1].where)
            assert.equal(BOB, list[1].to)
            assert.equal(2, list[1].count)
            assert.equal("keep", list[2].where)
            assert.equal(1, list[2].count)
            assert.equal("bigger than your 8-slot bag", list[2].reason)
            assert.equal(2, result.totals.byRecipient[BOB].stacks)
            assert.same({ "a bigger bag for you" }, { result.totals.byRecipient[BOB].what[1] })
        end)

        it("a bag whose size the client hasn't loaded stays until it has (item data not loaded)", function()
            bank({})
            alt(BOB, 40, { 6, 6, 6, 6 }, {})
            bag(1, WOOLEN, { price = 9000 })
            WowStub.state.tooltipLines[WOOLEN] = nil
            local r = row(WOOLEN)
            assert.equal("keep", r.where)
            assert.is_true(ns.Valuation.Is(r.item.result, ns.Valuation.K.notLoaded))
            assert.equal(0, #r.item.choices, "no switch moves it")
        end)

        it("a damaged character record is skipped: the scan and the hand-down go on (Codex review)", function()
            alt(BOB, 40, { 8, 6, 6, 0 }, {})
            bank({})
            MailworthyDB.characters.bad = true
            MailworthyDB.characters.worse = "Bob"
            bag(1, WOOLEN)
            local r = row(WOOLEN)
            assert.equal("mail", r.where)
            assert.equal(BOB, r.to)
        end)

        it("only plain bags: a quiver follows its own rule", function()
            bank({})
            alt(BOB, 40, { 0, 0, 0, 0 }, {})
            local quiver = WowStub.item(QUIVER, "Light Quiver", { class = 11, subclass = 2, sell = 50 })
            WowStub.setBag(0, 1, quiver)
            WowStub.state.tooltipLines[QUIVER] = { "6 Slot Quiver" }
            prices[quiver.hyperlink] = 9000
            local r = row(QUIVER)
            assert.equal(BANK_ALT, r.to)
            assert.is_nil(r.item.handDown)
        end)
    end)

    describe("what comes first", function()
        before_each(function()
            bank({})
            alt(BOB, 40, { 6, 6, 6, 6 }, {})
        end)

        it("a lock, a soulbound bag and a pin keep their own rule", function()
            local it = bag(1, WOOLEN, { price = 9000 })
            ns.Locks.ToggleItem(WOOLEN, it.hyperlink, "spec")
            assert.is_true(ns.Valuation.Is(row(WOOLEN).item.result, ns.Valuation.K.locked))
            ns.Locks.ToggleItem(WOOLEN, it.hyperlink, "spec")
            assert.equal(BOB, row(WOOLEN).to)
            ns.Pins.Set(WOOLEN, it.hyperlink, "bank", "spec")
            local pinned = row(WOOLEN)
            assert.equal(BANK_ALT, pinned.to, "a bank pin: to the bank alt")
            assert.is_true(pinned.item.result.pinned)
            ns.Pins.Set(WOOLEN, it.hyperlink, "vendor", "spec")
            assert.is_true(row(WOOLEN).item.result.vendorPin)
            ns.Pins.Set(WOOLEN, it.hyperlink, nil, "spec")
            assert.equal(BOB, row(WOOLEN).to)
            bag(1, WOOLEN, { bound = true })
            local _, result = rows(WOOLEN)
            assert.equal(WOOLEN, result.unmailable[1].itemID)
        end)

        it("a failed price call: it stays, as any item", function()
            bag(1, WOOLEN)
            _G.Auctionator.API.v1.GetAuctionPriceByItemLink = function() error("boom") end
            local r = row(WOOLEN)
            assert.equal("keep", r.where)
            assert.is_true(r.item.result.failed)
        end)

        it("Return to sender: a bag another player mailed goes back, not to an alt", function()
            bag(1, WOOLEN)
            local settings = ns.Bags.CurrentSettings()
            settings.returns = { [WOOLEN] = { { to = "Zed Friend", count = 1, at = 100 } } }
            local r = row(WOOLEN, settings)
            assert.equal("Zed Friend", r.to)
            assert.equal("return", r.item.result.route)
        end)

        it("no bank alt, or the bank alt skipped: the alt's bag still goes", function()
            bag(1, WOOLEN)
            ns.Bags.SkipBankAlt(true)
            assert.equal(BOB, row(WOOLEN).to)
            ns.Bags.SkipBankAlt(false)
        end)
    end)

    describe("the row's switch", function()
        before_each(function()
            bank({})
            alt(BOB, 40, { 6, 6, 6, 6 }, {})
        end)

        it("Me puts a handed-down bag back on its own rule for the visit", function()
            bag(1, WOOLEN, { price = 9000 })
            local r = row(WOOLEN)
            assert.equal(1, #r.item.choices)
            assert.equal("handdown|bob alt", r.item.pickState)
            assert.same({ "mine", "handdown|bob alt" }, ns.Routes.PickStates(r.item.choices, r.item.alt))
            assert.equal("Bob", ns.Routes.PickLabel("handdown|bob alt", r.item.choices))
            ns.Routes.Choose(r.item, ns.Routes.MINE)
            r = row(WOOLEN)
            assert.equal(BANK_ALT, r.to)
            assert.equal("ah", r.item.result.route)
            assert.equal("mine", r.item.pickState)
            ns.Fire("MAIL_CLOSED")
            assert.equal(BOB, row(WOOLEN).to, "the pick was for the visit")
        end)

        it("a bag that stays can be sent to the alt that could use it", function()
            carry(14, 14, 12, 6)
            bag(1, WOOLEN)
            local r = row(WOOLEN)
            assert.equal("keep", r.where)
            assert.equal("mine", r.item.pickState)
            assert.equal(1, #r.item.choices)
            ns.Routes.Choose(r.item, "handdown|bob alt")
            r = row(WOOLEN)
            assert.equal(BOB, r.to)
            assert.is_true(r.item.result.picked)
        end)

        it("two of one bag for two alts: each row has its own switch (Codex review)", function()
            carry(14, 14, 14, 14)
            MailworthyDB.bags[ns.Characters.Key(BOB, REALM, FACTION)].carried = { 14, 14, 14, 6 }
            alt(CID, 30, { 14, 14, 14, 6 }, {})
            bag(1, SILK, { price = 9000 })
            bag(2, SILK, { price = 9000 })
            local function byTo()
                local out = {}
                for _, r in ipairs(rows(SILK)) do out[r.to] = r end
                return out
            end
            local to = byTo()
            assert.truthy(to[BOB] and to[CID], "one each: Bob (40) first, then Cid (30)")
            assert.are_not.equal(ns.Routes.PickKey(to[BOB].item), ns.Routes.PickKey(to[CID].item))
            ns.Routes.Choose(to[BOB].item, ns.Routes.MINE) -- Me on Bob's row
            to = byTo()
            assert.is_nil(to[BOB], "Bob's bag is back on its own rule")
            assert.equal(1, to[BANK_ALT].count)
            assert.equal("ah", to[BANK_ALT].item.result.route)
            assert.truthy(to[CID], "Cid's row is untouched")
            assert.equal(1, to[CID].count)
            assert.equal("handdown|cid alt", to[CID].item.pickState)
        end)

        it("two bags that stay: sending both to the alt is offered for one only (Codex review)", function()
            carry(14, 14, 6, 6)
            MailworthyDB.bags[ns.Characters.Key(BOB, REALM, FACTION)].carried = { 14, 14, 14, 6 }
            bag(1, SILK)
            bag(2, WOOLEN)
            assert.equal("keep", row(SILK).where)
            assert.equal("keep", row(WOOLEN).where)
            assert.equal(1, #row(SILK).item.choices, "the 10 can go to Bob's one slot under 10")
            assert.equal(0, #row(WOOLEN).item.choices, "the 8 can't: nothing of Bob's would be left for it")
        end)

        it("its tooltip names the alt and why", function()
            bag(1, WOOLEN)
            local lines = ns.MailWindow.PickLines(row(WOOLEN).item)
            assert.truthy(table.concat(lines, "\n"):find("Bob: to Bob, your alt (bigger than Bob's 6-slot bag)", 1, true))
        end)
    end)

    describe("what was sent counts", function()
        it("a bag mailed to an alt is the alt's own until it takes it out of the mail", function()
            bank({})
            local rec = alt(BOB, 40, { 10, 10, 10, 6 }, {})
            bag(1, SILK)
            local r = row(SILK)
            assert.equal(BOB, r.to)
            assert.equal(1, ns.HandDown.Sent({ to = BOB, attached = { { itemID = SILK, item = r.item } } }))
            assert.equal(10, rec.sent[1].slots)
            assert.equal(BANK_ALT, row(SILK).to, "Bob's one slot under 10 is taken: the normal rule (no price: the bank alt)")
            assert.equal(0, #row(SILK).item.choices)
            -- a mail that carried no plain bag counts nothing, nor one to a player whose bags aren't known
            assert.equal(0, ns.HandDown.Sent({ to = BOB, attached = { { itemID = 2770, item = { result = { to = BOB } } } } }))
            assert.equal(0, ns.HandDown.Sent({ to = "Nobody Known", attached = { { itemID = SILK, item = r.item } } }))
        end)

        it("a plain bag mailed to one of this account's characters by any route counts (Codex review)", function()
            -- A bank-pinned 10-slot bag mailed to the bank alt, who has one slot under 10: the next spare 10
            -- isn't handed down for the slot the first will fill.
            bank({})
            ns.Config.SetBankAlt(BOB)
            local rec = alt(BOB, 40, { 14, 14, 14, 6 }, {})
            local it = bag(1, SILK)
            ns.Pins.Set(SILK, it.hyperlink, "bank", "spec")
            local r = row(SILK)
            assert.is_true(r.item.result.pinned)
            assert.is_nil(r.item.result.handDown, "the pin's mail, not a hand-down")
            assert.equal(1, ns.HandDown.Sent({ to = BOB, attached = { { itemID = SILK, item = r.item } } }))
            assert.equal(10, rec.sent[1].slots)
            ns.Pins.Set(SILK, it.hyperlink, nil, "spec")
            r = row(SILK)
            assert.is_nil(r.item.result.handDown, "not handed down for the same slot")
            assert.is_nil(r.item.result.to)
        end)

        it("it is struck off when the bag is taken out of the mail, not when a mailbox closes (Codex review)", function()
            local key = ns.Characters.Key(ns.Characters.Current())
            ns.Fire("BAG_UPDATE_DELAYED")
            MailworthyDB.bags[key].sent = { { slots = 10, at = WowStub.state.serverTime }, { slots = 8, at = WowStub.state.serverTime } }
            ns.Fire("MAIL_SHOW")
            ns.Fire("MAIL_CLOSED") -- a visit that took nothing (the mail hadn't arrived, or was left in the inbox)
            assert.equal(2, #MailworthyDB.bags[key].sent, "still on their way")
            -- the 10-slot bag is taken: the game confirms the take
            bag(1, SILK)
            row(SILK) -- (the client has its data now)
            WowStub.state.inbox = { { sender = BOB, subject = "Mailworthy: a bigger bag for you", daysLeft = 29.9,
                items = { { itemID = SILK, name = "Small Silk Pack", count = 1 } } } }
            ns.Fire("MAIL_SHOW")
            TakeInboxItem(1, 1)
            ns.Fire("MAIL_SUCCESS", SILK)
            assert.same({ { slots = 8, at = WowStub.state.serverTime } }, MailworthyDB.bags[key].sent, "the 10 has arrived")
            assert.is_false(ns.HandDown.Took(SILK), "a second one nobody recorded changes nothing")
            assert.is_false(ns.HandDown.Took(2770), "nor anything that isn't a bag")
        end)

        it("with no take ever seen (mail ledger, auction history and Held all off), a mailbox visit stands for it", function()
            local key = ns.Characters.Key(ns.Characters.Current())
            ns.Fire("BAG_UPDATE_DELAYED")
            ns.HandleSlash("feature ledger off")
            ns.HandleSlash("feature auctionHistory off")
            assert.is_true(ns.HandDown.SeesTakes(), "the take hooks are in for Held (Held.lua) alone too")
            ns.HandleSlash("feature held off")
            assert.is_false(ns.HandDown.SeesTakes())
            MailworthyDB.bags[key].sent = { { slots = 10, at = WowStub.state.serverTime } }
            ns.Fire("MAIL_CLOSED")
            assert.is_nil(MailworthyDB.bags[key].sent)
        end)
    end)

    describe("the bag tooltip", function()
        it("two of one bag, one staying and one for the alt: each slot's tooltip says its own (Codex review)", function()
            carry(14, 14, 12, 8)
            bank({})
            alt(BOB, 40, { 6, 6, 6, 6 }, {})
            bag(1, SILK)
            bag(2, SILK)
            ns.Config.Set("tagsEverywhere", true)
            local postCall, lines = nil, {}
            _G.Enum.TooltipDataType = { Item = 0 }
            _G.TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) postCall = fn end }
            _G.TooltipUtil = { GetDisplayedItem = function() return "name", WowStub.link(SILK, NAMES[SILK]) end }
            ns.BankAlt.InstallTooltip()
            rawset(GameTooltip, "AddLine", function(_, text) table.insert(lines, text) end)
            local function hover(slot)
                lines = {}
                GameTooltip:SetOwner(WowStub.itemButton(0, slot))
                postCall(GameTooltip, { id = SILK })
                return table.concat(lines, "\n")
            end
            local where = {}
            for _, r in ipairs(rows(SILK)) do
                for _, slot in ipairs(r.item.slots) do where[slot.slot] = r.where end
            end
            local going = where[1] == "mail" and 1 or 2
            local staying = going == 1 and 2 or 1
            assert.equal("keep", where[staying])
            assert.truthy(hover(going):find("Goes to Bob Alt, your alt", 1, true), hover(going))
            assert.is_nil(hover(staying):find("Goes to", 1, true), "the one that stays doesn't say it goes: " .. hover(staying))
            -- and with the Mailworthy window open (it answers from its own list)
            MailFrame:Show()
            SendMailFrame:Show()
            ns.MailWindow.Show("send")
            assert.truthy(hover(going):find("Goes to Bob Alt, your alt", 1, true), hover(going))
            assert.is_nil(hover(staying):find("Goes to", 1, true), hover(staying))
            rawset(GameTooltip, "AddLine", nil)
            _G.Enum.TooltipDataType, _G.TooltipDataProcessor, _G.TooltipUtil = nil, nil, nil
        end)
    end)

    describe("the switch (pick \"Hand down bags\")", function()
        it("each character's own, on by default, the bank alt too; off: bags as before", function()
            bank({})
            alt(BOB, 40, { 6, 6, 6, 6 }, {})
            bag(1, WOOLEN, { price = 9000 })
            bag(2, MOONCLOTH, { price = 200000 })
            assert.is_true(ns.Config.Get("handDownBags"))
            assert.is_true(ns.HandDown.On(ns.Config.Values()))
            assert.equal(BOB, row(WOOLEN).to)
            assert.equal("keep", row(MOONCLOTH).where)
            assert.truthy(ns.Bags.SettingsLine(ns.Bags.Evaluate().settings):find("hand down bags on", 1, true))
            ns.Config.Set("handDownBags", false)
            assert.is_false(MailworthyCharDB.settings.handDownBags, "this character's own")
            assert.is_nil(MailworthyDB.settings.handDownBags)
            assert.equal(BANK_ALT, row(WOOLEN).to)
            assert.equal(BANK_ALT, row(MOONCLOTH).to)
            assert.equal(0, #row(WOOLEN).item.choices)
            assert.truthy(ns.Bags.SettingsLine(ns.Bags.Evaluate().settings):find("hand down bags off", 1, true))
            ns.Config.Set("handDownBags", true)
            ns.Config.SetBankAltHere()
            assert.is_true(ns.Config.Get("handDownBags"), "on on the bank alt too")
            assert.equal(BOB, row(WOOLEN).to, "the bank alt hands down too")
        end)

        it("/mw feature handDown off switches it off for the account", function()
            bank({})
            alt(BOB, 40, { 6, 6, 6, 6 }, {})
            bag(1, WOOLEN, { price = 9000 })
            assert.truthy(ns.Features.Names():find("handDown", 1, true))
            ns.HandleSlash("feature handDown off")
            assert.is_false(ns.HandDown.On(ns.Config.Values()))
            assert.equal(BANK_ALT, row(WOOLEN).to)
            ns.HandleSlash("feature handDown on")
            assert.equal(BOB, row(WOOLEN).to)
        end)

        it("a client that can't read a bag's size: off, bags as before", function()
            bank({})
            alt(BOB, 40, { 6, 6, 6, 6 }, {})
            bag(1, WOOLEN, { price = 9000 })
            local tips = _G.C_TooltipInfo
            _G.C_TooltipInfo = nil
            assert.is_false(ns.HandDown.On(ns.Config.Values()))
            assert.equal(BANK_ALT, row(WOOLEN).to)
            _G.C_TooltipInfo = tips
        end)

        it("the Settings toggle: Hand down bags, lit while on, explained", function()
            ns.SettingsUI.Show()
            local b = _G.MailworthySettingsHandDown
            assert.equal("Hand down bags: on", b.text)
            b:Click()
            assert.is_false(ns.Config.Get("handDownBags"))
            assert.equal("Hand down bags: off", b.text)
            b:Click()
            assert.is_true(ns.Config.Get("handDownBags"))
            assert.truthy(ns.SettingsUI.HandDownTip(true):find("highest-level alt", 1, true))
        end)

        it("/mw report says what the client answers and each alt's bags", function()
            bank({ 10 })
            alt(BOB, 40, { 8, 6, 6, 0 }, { 6 }, { spare = { 8 } })
            local text = table.concat(ns.HandDown.ReportLines(), "\n")
            assert.truthy(text:find("this character: bags 14/14/12/10; bank bags 10", 1, true), text)
            assert.truthy(text:find("Bob Alt (level 40): bags 8/6/6/empty; bank bags 6; spare 8; on their way none", 1, true), text)
        end)
    end)
end)
