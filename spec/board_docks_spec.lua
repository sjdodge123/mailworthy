-- The Leather board at the vendor and at the bank (BoardDocks.lua; operator, 2026-12-26: "make sure the vendor and bank
-- windows are built as well"): what stands where, Sell and Bank on one item, the big button with its question and Stop,
-- a lock, moves with Always, and the lists it stands in the place of. The runs' own checks are vendor_spec's and
-- bank_dock_spec's; what is asked here is that the board's presses go through them.
local loadAddon = require("spec.support.load_addon")

local ALT, BOB = "Penny Surname", "Bob Surname"
local BAR, HERB, WOOL, PELT, FANG, PANTS, SILVER = 2840, 2447, 2592, 4865, 3300, 6125, 2775

describe("Leather board at the vendor and the bank", function()
    local ns, B, prices

    local function put(slot, id, name, count, price, o)
        o = o or {}
        o.count, o.sell, o.class, o.subclass = count, o.sell or 5, o.class or 7, o.subclass or 7
        local it = WowStub.item(id, name, o)
        WowStub.setBag(0, slot, it)
        prices[it.hyperlink] = price
    end

    before_each(function()
        ns = loadAddon({ db = { features = { leatherBoard = true } } })
        WowStub.state.layout = true
        prices = {}
        _G.Auctionator = { API = { v1 = {
            GetAuctionPriceByItemLink = function(_, l) return prices[l] end,
            GetAuctionAgeByItemLink = function() return 0 end } } }
        WowStub.state.professions = { { index = 1, name = "Blacksmithing", rank = 50, maxRank = 150, skillLine = 164 } }
        ns.Fire("PLAYER_LOGIN")
        B = ns.Board.shared
        ns.Config.SetBankAlt(ALT)
        put(1, BAR, "Copper Bar", 10, 900, { sell = 10 })                              -- BH: Blacksmithing
        put(2, WOOL, "Wool Cloth", 10, 900, { sell = 33, subclass = 5 })               -- to the bank alt, to sell
        put(3, HERB, "Peacebloom", 20, 14, { sell = 13, subclass = 9 })              -- V
        put(4, PELT, "Ruined Pelt", 1, nil, { quality = 0, sell = 12, class = 15 })    -- V
        put(5, FANG, "Rabbit's Foot", 3, nil, { quality = 0, sell = 81, class = 15 })  -- V
    end)
    after_each(function()
        _G.Auctionator = nil
        MerchantFrame:Hide()
        BankFrame:Hide()
        for _, line in ipairs(ns.Log.Lines()) do assert.is_nil(line:find("error", 1, true), line) end
        assert.same({}, WowStub.state.used, "an item was USED: the deposit call ran without a bank")
    end)

    local function merchant()
        MerchantFrame:Show()
        ns.Fire("MERCHANT_SHOW")
        WowStub.runTimers(2)
    end
    local function leave()
        MerchantFrame:Hide()
        ns.Fire("MERCHANT_CLOSED")
    end
    local function bank()
        BankFrame:Show()
        WowStub.state.bankOpen = true
        ns.Fire("BANKFRAME_OPENED")
        WowStub.runTimers(2)
    end
    local function leaveBank()
        BankFrame:Hide()
        WowStub.state.bankOpen = false
        ns.Fire("BANKFRAME_CLOSED")
    end
    local function run(dock)
        for _ = 1, 60 do
            if not dock.Busy() then return end
            WowStub.runTimers()
        end
        error("the run never finished")
    end
    local function ids(list)
        local out = {}
        for i, item in ipairs(list) do out[i] = item.itemID end
        table.sort(out)
        return out
    end
    local function on(key) return ids(ns.Board.ItemsAt(key)) end
    local function sold()
        local out = {}
        for _, s in ipairs(WowStub.state.sold or {}) do out[#out + 1] = s.itemID end
        table.sort(out)
        return out
    end
    local function banked()
        local out = {}
        for _, s in ipairs(WowStub.state.banked or {}) do out[#out + 1] = s.itemID end
        table.sort(out)
        return out
    end
    local function rowOf(id)
        for _, list in ipairs({ B.cards, B.rows }) do
            for _, row in ipairs(list) do
                if row.item and row.item.itemID == id and row.button:IsVisible() then return row end
            end
        end
    end
    local function actOf(id)
        for _, b in ipairs(B.acts) do if b:IsVisible() and b.item.itemID == id then return b end end
    end
    -- Picks an item up and puts it down on the cover that makes this move.
    local function move(id, kind)
        rowOf(id).mark:Click()
        assert.is_true(ns.Board.Carrying(), "picked up")
        for _, group in ipairs({ B.boards, B.shelves }) do
            for _, f in pairs(group) do
                for _, c in ipairs(f:IsShown() and f.covers or {}) do
                    if c:IsShown() and c.move and c.move.kind == kind then
                        local why = c.reason
                        c:Click()
                        return why
                    end
                end
            end
        end
        error("no place for that move")
    end

    describe("the vendor", function()
        it("one board with what is for the vendor, and three shelves; the list is gone", function()
            merchant()
            assert.is_true(ns.Board.Showing())
            assert.equal(ns.Vendor.Frame(), B.frame:GetParent())
            assert.same({ HERB, FANG, PELT }, on("vendor"))
            assert.same({ WOOL }, on("post"))
            assert.same({ BAR }, on("bank"))
            assert.is_false(_G.MailworthyVendorSell:IsVisible(), "the list's button")
            assert.equal("Vendor all (3) for " .. ns.Valuation.Money(20 * 13 + 12 + 3 * 81), _G.MailworthyBoardVendorAll:GetText())
            assert.equal("Penny", rowOf(WOOL).why:GetText(), "a shelf says who it goes to")
            assert.is_nil(B.model.shelves.vendor, "its own shelf isn't there twice")
        end)

        it("Sell on an item sells just that one, and says so by name", function()
            merchant()
            actOf(FANG):Click()
            run(ns.Vendor)
            assert.same({ FANG }, sold())
            assert.truthy(B.fees:GetText():find("Rabbit's Foot sold for", 1, true), B.fees:GetText())
        end)

        it("Vendor all sells what stands on the board; the same button is Stop while it goes", function()
            merchant()
            _G.MailworthyBoardVendorAll:Click()
            assert.is_true(ns.Vendor.Busy())
            assert.equal("Stop", _G.MailworthyBoardVendorAll:GetText())
            assert.truthy(B.fees:GetText():find("1 of 3 stacks sold", 1, true), B.fees:GetText())
            assert.is_nil(actOf(PELT), "no Sell on the items while it goes")
            _G.MailworthyBoardVendorAll:Click()
            run(ns.Vendor)
            assert.equal(1, #sold(), "nothing more after Stop")
            assert.truthy(B.fees:GetText():find("Stopped: you stopped it", 1, true), B.fees:GetText())
            assert.is_true(_G.MailworthyBoardVendorAll:IsEnabled())
            _G.MailworthyBoardVendorAll:Click()
            run(ns.Vendor)
            assert.same({ HERB, FANG, PELT }, sold(), "and the rest at the next press")
        end)

        it("a soulbound item is on the board, and Vendor all asks before it sells one", function()
            put(6, PANTS, "Brawler's Pants", 1, nil, { bound = true, quality = 2, sell = 300, class = 4 })
            merchant()
            assert.same({ HERB, FANG, PELT, PANTS }, on("vendor"))
            assert.truthy(rowOf(PANTS).why:GetText():find("soulbound", 1, true))
            _G.MailworthyBoardVendorAll:Click()
            assert.is_false(ns.Vendor.Busy(), "asked first")
            assert.equal("Sell 4? Press again", _G.MailworthyBoardVendorAll:GetText())
            assert.truthy(B.fees:GetText():find("1 soulbound", 1, true), B.fees:GetText())
            WowStub.state.now = WowStub.state.now + ns.Widgets.CONFIRM_SECONDS + 1
            WowStub.runTimers(ns.Widgets.CONFIRM_SECONDS + 1)
            assert.truthy(_G.MailworthyBoardVendorAll:GetText():find("Vendor all", 1, true), "the question is over")
            assert.is_nil(B.fees:GetText():find("soulbound", 1, true), "and so is its line")
            _G.MailworthyBoardVendorAll:Click()
            _G.MailworthyBoardVendorAll:Click()
            run(ns.Vendor)
            assert.same({ HERB, FANG, PELT, PANTS }, sold())
        end)

        -- (operator, 2026-12-29: "Mail being refused is fine, since they're soulbound, but I should still be able to move
        -- them from vendor to bank or my bags")
        describe("a soulbound item", function()
            local VEST = 2
            local function pants(slot, o)
                o = o or {}
                put(slot or 6, PANTS, "Brawler's Pants", 1, nil, { bound = o.bound ~= false, quality = 2, sell = o.sell or 300,
                    class = 4, quest = o.quest })
            end
            local function find(id, bound)
                for item, key in pairs(B.model.at) do
                    if item.itemID == id and (bound == nil or (item.bound == true) == bound) then return item, key end
                end
            end

            it("goes to the bank's shelf, is not sold with the rest, and is banked at the bank", function()
                pants()
                merchant()
                assert.is_nil(move(PANTS, ns.Moves.BANK), "nothing in its way")
                assert.equal("Brawler's Pants waits for your bank, this once.", B.message:GetText())
                assert.is_false(_G.MailworthyBoardAlways:IsVisible(), "a bank pin does nothing for a soulbound item")
                assert.same({ BAR, PANTS }, on("bank"))
                assert.same({ HERB, FANG, PELT }, on("vendor"))
                _G.MailworthyBoardVendorAll:Click()
                run(ns.Vendor)
                assert.same({ HERB, FANG, PELT }, sold(), "one press: nothing soulbound left to ask about")
                leave()
                bank()
                assert.same({ BAR, PANTS }, on("bank"))
                _G.MailworthyBoardBankAll:Click()
                run(ns.BankDock)
                assert.same({ BAR, PANTS }, banked())
                assert.same({}, ns.Pins.List(), "no rule was made")
            end)

            it("goes to your bags, and Undo brings it back; Always locks it", function()
                pants()
                merchant()
                assert.is_nil(move(PANTS, ns.Moves.BAGS))
                assert.same({ PANTS }, on("bags"))
                assert.same({ HERB, FANG, PELT }, on("vendor"))
                assert.equal("you moved it", rowOf(PANTS).why:GetText())
                _G.MailworthyBoardUndo:Click()
                assert.same({ HERB, FANG, PELT, PANTS }, on("vendor"))
                move(PANTS, ns.Moves.BAGS)
                assert.equal("Always: locked", _G.MailworthyBoardAlways:GetText())
                _G.MailworthyBoardAlways:Click()
                assert.is_true(ns.Locks.IsItemLocked(PANTS))
                assert.same({ PANTS }, on("bags"))
            end)

            it("the mail's places say why not, and take nothing", function()
                pants()
                merchant()
                assert.equal("it is soulbound", move(PANTS, ns.Moves.SELL))
                assert.is_true(ns.Board.Carrying(), "still in hand")
                ns.Board.Cancel()
                assert.equal("it is soulbound", move(PANTS, ns.Moves.HOLD))
                ns.Board.Cancel()
                assert.same({ HERB, FANG, PELT, PANTS }, on("vendor"))
            end)

            it("several at once, soulbound or not", function()
                pants()
                put(7, VEST, "Earth Warder's Vest", 1, nil, { bound = true, quality = 2, sell = 400, class = 4 })
                merchant()
                for _, id in ipairs({ PANTS, VEST, PELT }) do assert.is_true(ns.Board.Select((find(id)))) end
                _G.MailworthyBoardMovePicked:Click()
                for _, c in ipairs(B.shelves.bank.covers) do if c:IsShown() then c:Click() break end end
                assert.same({ VEST, BAR, PELT, PANTS }, on("bank"))
                assert.same({ HERB, FANG }, on("vendor"))
            end)

            it("the bags change with it in hand: it stays in hand", function()
                pants()
                merchant()
                rowOf(PANTS).mark:Click()
                put(7, 4867, "Broken Scorpid Leg", 1, nil, { quality = 0, sell = 16, class = 15 })
                ns.Fire("BAG_UPDATE_DELAYED")
                assert.is_true(ns.Board.Carrying())
                ns.Board.Cancel()
            end)

            it("at the bank it stands on the vendor's shelf, and goes to the bank's and back", function()
                pants()
                bank()
                assert.same({ HERB, FANG, PELT, PANTS }, on("vendor"))
                assert.is_nil(move(PANTS, ns.Moves.BANK))
                assert.same({ BAR, PANTS }, on("bank"))
                assert.is_nil(move(PANTS, ns.Moves.VENDOR))
                assert.same({ HERB, FANG, PELT, PANTS }, on("vendor"))
                assert.same({ BAR }, on("bank"))
            end)

            it("another of the same item that isn't soulbound has a place of its own", function()
                pants(6)
                pants(7, { bound = false })
                merchant()
                local _, was = find(PANTS, false)
                assert.is_true(ns.Board.PickUp((find(PANTS, true)), "arrows"))
                for _, c in ipairs(B.shelves.bank.covers) do if c:IsShown() then c:Click() break end end
                assert.equal("bank", select(2, find(PANTS, true)))
                assert.equal(was, select(2, find(PANTS, false)), "the other one is where it was")
                WowStub.setBag(0, 7, nil)
                ns.Fire("BAG_UPDATE_DELAYED")
                assert.equal("bank", select(2, find(PANTS, true)), "the other one left the bags: this one's move stands")
                WowStub.setBag(0, 6, nil)
                ns.Fire("BAG_UPDATE_DELAYED")
                pants(6)
                ns.Fire("BAG_UPDATE_DELAYED")
                assert.equal("vendor", select(2, find(PANTS, true)), "it left: a later one follows its own rule")
            end)

            -- (Codex review, 2026-12-29)
            it("the two trade slots while the vendor's run goes: the soulbound one isn't sold in the other's place", function()
                pants(6)
                pants(7, { bound = false })
                merchant()
                for _, to in ipairs({ { true, B.shelves.bank }, { false, B.boards[1] } }) do
                    assert.is_true(ns.Board.PickUp((find(PANTS, to[1])), "arrows"))
                    for _, c in ipairs(to[2].covers) do if c:IsShown() then c:Click() break end end
                end
                assert.equal("vendor", select(2, find(PANTS, false)))
                _G.MailworthyBoardVendorAll:Click()
                pants(6, { bound = false })
                pants(7)
                run(ns.Vendor)
                for _, id in ipairs(sold()) do assert.are_not.equal(PANTS, id) end
                ns.Fire("BAG_UPDATE_DELAYED")
                assert.equal("bank", select(2, find(PANTS, true)))
                assert.equal(7, find(PANTS, true).slots[1].slot, "the board has seen the swap")
                _G.MailworthyBoardVendorAll:Click()
                run(ns.Vendor)
                assert.equal(PANTS, WowStub.state.bags[0][7].itemID, "the soulbound one is still there")
                assert.is_true(WowStub.state.bags[0][7].isBound)
                assert.is_nil(WowStub.state.bags[0][6], "the other one is sold")
            end)

            it("nor banked in the other's place", function()
                pants(6)
                local stack = ns.BankDock.Stacks({ { itemID = PANTS, link = WowStub.state.bags[0][6].hyperlink, bound = false,
                    slots = { { bag = 0, slot = 6, count = 1 } } } })[1]
                assert.is_false((ns.BankDock.StillThere(stack)))
                stack.bound = true
                assert.is_true((ns.BankDock.StillThere(stack)))
            end)

            it("an enchanter's, tagged to disenchant here, is on Your bags and moves too; one no vendor buys is on none", function()
                WowStub.state.professions = { { index = 1, name = "Enchanting", rank = 50, maxRank = 150, skillLine = 333 } }
                ns.Fire("SKILL_LINES_CHANGED")
                put(6, PANTS, "Brawler's Pants", 1, nil, { bound = true, quality = 2, sell = 30, class = 4, level = 10 })
                put(7, 6948, "Hearthstone", 1, nil, { bound = true, sell = 0, class = 15 })
                merchant()
                assert.is_true(find(PANTS).result.deHere, "tagged DE")
                assert.same({ PANTS }, on("bags"))
                assert.is_nil(move(PANTS, ns.Moves.BANK))
                assert.equal("bank", select(2, find(PANTS)))
            end)

            it("the mailbox's board doesn't list it, moved or not, and mails it to nobody", function()
                pants()
                merchant()
                move(PANTS, ns.Moves.BANK)
                leave()
                ns.Fire("MAIL_SHOW")
                MailFrame:Show()
                SendMailFrame:Show()
                ns.MailWindow.Show("send")
                for _, key in ipairs({ "alt", "vendor", "bank", "bags" }) do
                    for _, id in ipairs(on(key)) do assert.are_not.equal(PANTS, id, key) end
                end
                for _, item in ipairs(ns.MailWindow.Result().mail) do assert.are_not.equal(PANTS, item.itemID) end
                MailFrame:Hide()
                ns.Fire("MAIL_CLOSED")
                merchant()
                assert.same({ BAR, PANTS }, on("bank"), "its move to the bank waits for the bank")
            end)

            it("one another player mailed here is sold only once the player put it on the vendor's", function()
                ns.Fire("MAIL_SHOW")
                WowStub.state.inbox = { { sender = BOB, subject = "for you", daysLeft = 29.9,
                    items = { { itemID = PANTS, name = "Brawler's Pants", count = 1 } } } }
                TakeInboxItem(1, 1)
                ns.Fire("MAIL_SUCCESS", PANTS)
                WowStub.state.inbox = {}
                WowStub.runTimers(2)
                ns.Fire("MAIL_CLOSED")
                WowStub.setBag(0, 5, nil)
                pants()
                merchant()
                assert.same({ PANTS }, on("bags"))
                assert.is_nil(move(PANTS, ns.Moves.VENDOR))
                assert.same({ HERB, PELT, PANTS }, on("vendor"))
                assert.equal(1, #ns.Vendor.Listed().soulbound, "Vendor all asks about it")
                actOf(PANTS):Click()
                run(ns.Vendor)
                assert.same({ PANTS }, sold())
            end)

            it("a quest's one still can't be moved at all", function()
                pants(6, { quest = true })
                local result = ns.Bags.Evaluate(ns.BankAlt.Settings())
                local item
                for _, it in ipairs(result.unmailable) do if it.itemID == PANTS then item = it end end
                for _, kind in ipairs({ ns.Moves.BANK, ns.Moves.VENDOR, ns.Moves.BAGS, ns.Moves.SELL }) do
                    assert.is_truthy(ns.Moves.Refused(item, { kind = kind }, { own = item.own }), kind)
                end
                assert.is_truthy(ns.Board.WhyFixed(item))
            end)
        end)

        it("the question is about what it named: something picked up meanwhile is asked about anew", function()
            put(6, PANTS, "Brawler's Pants", 1, nil, { bound = true, quality = 2, sell = 300, class = 4 })
            merchant()
            _G.MailworthyBoardVendorAll:Click()
            put(7, 4867, "Broken Scorpid Leg", 1, nil, { quality = 0, sell = 16, class = 15 })
            ns.Fire("BAG_UPDATE_DELAYED")
            assert.truthy(_G.MailworthyBoardVendorAll:GetText():find("Vendor all (5)", 1, true), "asked again")
            _G.MailworthyBoardVendorAll:Click()
            assert.is_false(ns.Vendor.Busy())
        end)

        it("a press keeps an item: on Your bags with its padlock, and never sold", function()
            merchant()
            rowOf(PELT).button:Click()
            assert.is_true(ns.Locks.IsItemLocked(PELT))
            assert.same({ PELT }, on("bags"))
            assert.is_true(rowOf(PELT).locked[2]:IsShown())
            _G.MailworthyBoardVendorAll:Click()
            run(ns.Vendor)
            assert.same({ HERB, FANG }, sold())
        end)

        it("moved to the vendor once: sold with the rest; moved off it: not; the rules stay as they were", function()
            merchant()
            assert.is_nil(move(BAR, ns.Moves.VENDOR))
            assert.same({ HERB, BAR, FANG, PELT }, on("vendor"))
            assert.is_nil(move(HERB, ns.Moves.BAGS))
            assert.equal("Peacebloom stays in your bags for now.", B.message:GetText())
            _G.MailworthyBoardVendorAll:Click()
            run(ns.Vendor)
            assert.same({ BAR, FANG, PELT }, sold())
            assert.same({}, ns.Pins.List(), "no rule was made")
        end)

        it("to the bank alt from here: at the next mailbox visit, to be sold or banked; Always makes the rule", function()
            merchant()
            assert.is_nil(move(HERB, ns.Moves.SELL))
            assert.equal("Peacebloom goes to Penny to be sold, at your next mailbox visit.", B.message:GetText())
            assert.same({ HERB, WOOL }, on("post"))
            assert.is_true(_G.MailworthyBoardAlways:IsVisible())
            leave()
            ns.Fire("MAIL_SHOW")
            MailFrame:Show()
            SendMailFrame:Show()
            ns.MailWindow.Show("send")
            assert.equal(ns.MailWindow.Frame(), B.frame:GetParent(), "the same board, at the mailbox now")
            assert.same({ HERB, WOOL }, on("alt"), "and it goes from there")
            MailFrame:Hide()
        end)

        it("no buttons to send it to a player from here", function()
            ns.Routes.Add(BOB, 171)
            merchant()
            rowOf(HERB).mark:Click()
            for _, b in ipairs(B.people) do assert.is_false(b:IsShown()) end
            assert.is_nil(B.message:GetText():find("Or to", 1, true))
            _G.MailworthyBoardCancel:Click()
        end)

        it("what is held for another character, put on the vendor's and sold, is held for them no more", function()
            local me = ns.Characters.Key(ns.Characters.Current())
            ns.Config.SetBankAlt((ns.PlayerName()))
            MailworthyDB.held = { [me] = { [ns.Util.NameKey(ALT)] = { name = ALT, items = { [WOOL] = { count = 10, at = 1 } } } } }
            merchant()
            assert.is_nil(move(WOOL, ns.Moves.VENDOR))
            for _, b in ipairs(B.acts) do if b:IsVisible() and b.item.itemID == WOOL then b:Click() break end end
            run(ns.Vendor)
            assert.same({ WOOL }, sold())
            local e = MailworthyDB.held[me][ns.Util.NameKey(ALT)].items[WOOL]
            assert.equal(0, e and e.count or 0)
        end)

        it("what one of the account's own characters mailed here stands on the vendor's board", function()
            local _, realm, faction = ns.Characters.Current()
            MailworthyDB.characters[ns.Characters.Key(ALT, realm, faction)] = { name = ALT, realm = realm, faction = faction,
                class = "MAGE", level = 20 }
            ns.Fire("MAIL_SHOW")
            WowStub.state.inbox = { { sender = ALT, subject = "for you", daysLeft = 29.9,
                items = { { itemID = PELT, name = "Ruined Pelt", count = 1 } } } }
            TakeInboxItem(1, 1)
            ns.Fire("MAIL_SUCCESS", PELT)
            WowStub.state.inbox = {}
            WowStub.runTimers(2)
            ns.Fire("MAIL_CLOSED")
            merchant()
            assert.same({}, on("bags"))
            assert.same({ HERB, FANG, PELT }, on("vendor"))
            _G.MailworthyBoardVendorAll:Click()
            run(ns.Vendor)
            assert.same({ HERB, FANG, PELT }, sold())
        end)

        -- (operator, 2026-12-28: "If im dragging it to a column please dont block me")
        it("what another player mailed here stays on Your bags, with their name, until the player puts it on the vendor's", function()
            ns.Fire("MAIL_SHOW")
            WowStub.state.inbox = { { sender = BOB, subject = "for you", daysLeft = 29.9,
                items = { { itemID = PELT, name = "Ruined Pelt", count = 1 } } } }
            TakeInboxItem(1, 1)
            ns.Fire("MAIL_SUCCESS", PELT)
            WowStub.state.inbox = {}
            WowStub.runTimers(2)
            ns.Fire("MAIL_CLOSED")
            merchant()
            assert.same({ PELT }, on("bags"))
            assert.equal("from Bob", rowOf(PELT).why:GetText())
            local stack = { bag = 0, itemID = PELT, count = 1 }
            for slot, it in pairs(WowStub.state.bags[0]) do if it.itemID == PELT then stack.slot, stack.link = slot, it.hyperlink end end
            stack.key = stack.link
            assert.same({ false, "another player mailed it to you" }, { ns.Vendor.StillThere(stack) })
            assert.is_nil(move(PELT, ns.Moves.VENDOR))
            assert.is_nil(B.offer, "Always: a pin doesn't sell what may go back to them (Codex review, 2026-12-28)")
            assert.same({}, on("bags"))
            assert.same({ HERB, FANG, PELT }, on("vendor"))
            assert.is_true((ns.Vendor.StillThere(stack)))
            _G.MailworthyBoardUndo:Click()
            assert.same({ PELT }, on("bags"))
            move(PELT, ns.Moves.VENDOR)
            _G.MailworthyBoardVendorAll:Click()
            run(ns.Vendor)
            assert.same({ HERB, FANG, PELT }, sold())
        end)

        it("several at once: what is picked goes to the bags together, and Undo brings it back", function()
            merchant()
            ns.Board.Select(rowOf(PELT).item)
            ns.Board.Select(rowOf(FANG).item)
            assert.is_nil(actOf(PELT), "no Sell while picking")
            _G.MailworthyBoardLockPicked:Click()
            assert.same({ FANG, PELT }, on("bags"))
            assert.same({ HERB }, on("vendor"))
            _G.MailworthyBoardUndo:Click()
            assert.same({ HERB, FANG, PELT }, on("vendor"))
            assert.is_false(ns.Locks.IsItemLocked(PELT))
        end)

        it("List and Board: one choice for the three windows, and it is kept", function()
            merchant()
            _G.MailworthyBoardList:Click()
            assert.is_false(ns.Board.Showing())
            assert.truthy(ns.Vendor.RowFor(PELT), "the list as it was")
            assert.is_true(_G.MailworthyVendorDone:IsVisible())
            assert.equal(580, ns.Vendor.Frame():GetWidth())
            leave()
            bank()
            assert.is_false(ns.Board.Showing(), "the bank's too")
            assert.truthy(ns.BankDock.RowFor(BAR))
            _G.MailworthyBankBoardSwitch:Click()
            assert.is_true(ns.Board.Showing())
            assert.equal(ns.BankDock.Frame(), B.frame:GetParent())
            assert.is_false(_G.MailworthyBankDeposit:IsVisible())
            leaveBank()
            merchant()
            assert.is_true(ns.Board.Showing())
        end)

        it("folded, nothing is sold from it; opened again it is the board", function()
            merchant()
            ns.Widgets.Fold(ns.Vendor.Frame(), "spec")
            assert.is_false(ns.Board.Showing())
            _G.MailworthyBoardVendorAll:Click()
            assert.same({}, sold())
            ns.Widgets.Unfold(ns.Vendor.Frame(), "spec")
            assert.is_true(ns.Board.Showing())
            assert.same({ HERB, FANG, PELT }, on("vendor"))
        end)

        it("a window that opens over the mailbox takes the board, and gives it back", function()
            ns.Fire("MAIL_SHOW")
            MailFrame:Show()
            SendMailFrame:Show()
            ns.MailWindow.Show("send")
            assert.equal(ns.MailWindow.Frame(), B.frame:GetParent())
            ns.Vendor.Toggle("/mw vendor")
            assert.equal(ns.Vendor.Frame(), B.frame:GetParent())
            assert.truthy(ns.MailWindow.RowFor(WOOL), "the mail window shows its list meanwhile")
            assert.is_false(_G.MailworthyBoardVendorAll:IsEnabled(), "no merchant: nothing to press")
            assert.is_false(actOf(PELT):IsEnabled())
            ns.Vendor.Frame():Hide()
            assert.equal(ns.MailWindow.Frame(), B.frame:GetParent())
            assert.is_true(ns.Board.Showing())
            assert.same({ WOOL }, on("alt"))
            MailFrame:Hide()
        end)

        it("the mailbox window opened again beside the vendor's: the board, drawn for the mailbox (Codex review)", function()
            ns.Fire("MAIL_SHOW")
            MailFrame:Show()
            SendMailFrame:Show()
            ns.MailWindow.Show("send")
            ns.Vendor.Toggle("/mw vendor")
            ns.MailWindow.Frame():Hide()
            ns.MailWindow.Show("send")
            assert.equal(ns.MailWindow.Frame(), B.frame:GetParent())
            assert.is_true(ns.Board.Showing())
            assert.same({ WOOL }, on("alt"))
            assert.is_true(_G.MailworthyBoardSend:IsVisible())
            assert.is_false(_G.MailworthyBoardVendorAll:IsVisible())
            assert.is_false(_G.MailworthyMailRow1:IsVisible(), "no list under it")
            ns.Vendor.Frame():Hide()
            MailFrame:Hide()
        end)

        it("moved to the vendor and sold on three visits: the board asks whether it always should", function()
            for visit = 1, 3 do
                put(1, BAR, "Copper Bar", 10, 900, { sell = 10 })
                ns.Fire("BAG_UPDATE_DELAYED")
                merchant()
                move(BAR, ns.Moves.VENDOR)
                assert.equal(visit == 3, #B.notices > 0 and B.notices[1].text:find("Always?", 1, true) ~= nil, "visit " .. visit)
                actOf(BAR):Click()
                run(ns.Vendor)
                ns.Fire("BAG_UPDATE_DELAYED")
                leave()
            end
            assert.equal(3, MailworthyCharDB.habits.moves[BAR .. ">vendor"].n)
        end)
    end)

    describe("the bank", function()
        before_each(function()
            put(6, SILVER, "Silver Ore", 5, 76, { sell = 75 })
            ns.Pins.Set(SILVER, WowStub.link(SILVER, "Silver Ore"), ns.Pins.HERE, "spec")
        end)

        it("one board with what is for this bank, and what else the bags hold beside it", function()
            bank()
            assert.is_true(ns.Board.Showing())
            assert.same({ SILVER, BAR }, on("bank"))
            assert.same({ WOOL }, on("post"))
            assert.same({ HERB, FANG, PELT }, on("vendor"))
            assert.equal("Deposit all (2 stacks)", _G.MailworthyBoardBankAll:GetText())
            assert.equal("2 stacks for your bank", B.total:GetText())
        end)

        it("Bank on an item banks just that one; Deposit all the rest", function()
            bank()
            actOf(BAR):Click()
            run(ns.BankDock)
            assert.same({ BAR }, banked())
            assert.equal("Copper Bar is in your bank.", (B.fees:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
            _G.MailworthyBoardBankAll:Click()
            assert.equal("Stop", _G.MailworthyBoardBankAll:GetText())
            run(ns.BankDock)
            assert.same({ SILVER, BAR }, banked())
        end)

        it("Stop ends it before the next stack", function()
            bank()
            _G.MailworthyBoardBankAll:Click()
            _G.MailworthyBoardBankAll:Click()
            run(ns.BankDock)
            assert.equal(1, #banked())
            assert.truthy(ns.BankDock.StatusText():find("you stopped it", 1, true), ns.BankDock.StatusText())
        end)

        it("one item the bank won't take goes last the next time, so it doesn't stop the others", function()
            WowStub.state.bankRefuses = { [BAR] = true }
            bank()
            _G.MailworthyBoardBankAll:Click()
            run(ns.BankDock)
            assert.same({}, banked())
            assert.truthy(ns.BankDock.StatusText():find("didn't take", 1, true), ns.BankDock.StatusText())
            _G.MailworthyBoardBankAll:Click()
            run(ns.BankDock)
            assert.same({ SILVER }, banked())
        end)

        it("moved to the bank alt: off this board, to be banked there; and back by Undo", function()
            bank()
            assert.is_nil(move(BAR, ns.Moves.HOLD))
            assert.same({ SILVER }, on("bank"))
            assert.equal("Penny holds", rowOf(BAR).why:GetText())
            _G.MailworthyBoardUndo:Click()
            assert.same({ SILVER, BAR }, on("bank"))
        end)

        it("moved here once: banked with the rest", function()
            bank()
            assert.is_nil(move(HERB, ns.Moves.BANK))
            _G.MailworthyBoardBankAll:Click()
            run(ns.BankDock)
            assert.same({ HERB, SILVER, BAR }, banked())
        end)

        it("no free slot is said, and doesn't grey the button out: a stack may still fit on one there", function()
            WowStub.state.bankFree = 0
            bank()
            assert.truthy(B.fees:GetText():find("no free slot", 1, true), B.fees:GetText())
            assert.is_true(_G.MailworthyBoardBankAll:IsEnabled())
        end)

        it("every bank opening leaves its line for the report", function()
            bank()
            assert.equal("2 stacks to bank: opened", ns.BankDock.LastVisit())
            leaveBank()
            ns.Locks.ToggleItem(BAR, WowStub.link(BAR, "Copper Bar"), "spec")
            ns.Locks.ToggleItem(SILVER, WowStub.link(SILVER, "Silver Ore"), "spec")
            bank()
            assert.equal("0 stacks to bank: nothing to bank", ns.BankDock.LastVisit())
        end)
    end)

    describe("with a controller", function()
        local watcher
        local function tick() watcher.scripts.OnUpdate(watcher, 0.2) end
        local function pad(button)
            WowStub.state.now = WowStub.state.now + 1
            _G["MailworthyPad" .. button]:Click()
        end
        before_each(function()
            WowStub.state.gamepadUI = true
            watcher = _G.MailworthyPadWatcher
        end)

        it("Triangle goes to the big button and back, Square moves, L3 opens, Circle closes; the mailbox isn't opened", function()
            merchant()
            tick()
            assert.is_true(ns.PadKey.Wanted() == "board")
            local first = ns.Nav.Current()
            assert.is_true(ns.MailWindow.shared.rowOf[first].onBoard, "it starts on an item")
            pad("Triangle")
            assert.equal(_G.MailworthyBoardVendorAll, ns.Nav.Current())
            pad("Triangle")
            assert.equal(first, ns.Nav.Current())
            pad("Square")
            assert.is_true(ns.Board.Carrying())
            pad("Circle")
            assert.is_false(ns.Board.Carrying())
            assert.is_true(ns.Vendor.Frame():IsShown(), "Circle let go of it, no more")
            pad("Open")
            assert.same({ "vendor" }, B.open)
            pad("Circle")
            assert.same({}, B.open)
            pad("Circle")
            assert.is_false(ns.Vendor.Frame():IsShown())
            assert.is_false(ns.MailWindow.Frame():IsShown())
        end)

        it("the settings opened over it have their own keys, and Triangle does nothing there", function()
            bank()
            tick()
            assert.equal("board", ns.PadKey.Wanted())
            _G.MailworthyBoardSettings:Click()
            pad("Triangle")
            assert.is_false(ns.MailWindow.Frame():IsShown())
            tick()
            assert.equal("settings", ns.PadKey.Wanted())
        end)

        it("Square takes a soulbound item to the bank's shelf or the bags, never to the mail's", function()
            put(6, PANTS, "Brawler's Pants", 1, nil, { bound = true, quality = 2, sell = 300, class = 4 })
            merchant()
            tick()
            ns.Nav.Select(rowOf(PANTS).button)
            pad("Square")
            assert.is_true(ns.Board.Carrying())
            local seen = {}
            for _ = 1, 4 do
                seen[ns.Nav.Current().move.kind] = true
                pad("Square")
            end
            assert.same({ [ns.Moves.BANK] = true, [ns.Moves.BAGS] = true }, seen)
            while ns.Nav.Current().move.kind ~= ns.Moves.BANK do pad("Square") end
            pad("Cross")
            assert.same({ BAR, PANTS }, on("bank"))
        end)

        it("Sell by Cross: the button beside the item is one D-pad press away", function()
            merchant()
            tick()
            ns.Nav.Select(rowOf(FANG).button)
            pad("Right")
            assert.equal(actOf(FANG), ns.Nav.Current())
            pad("Cross")
            run(ns.Vendor)
            assert.same({ FANG }, sold())
        end)
    end)

    -- (operator, 2026-12-29: "The tooltips make it hard to see my items. ... they cover nearly the whole window")
    describe("tooltips", function()
        local tips -- the game's two comparison tooltips
        local function compare(...) -- what the game does with them: beside the tooltip, on the side with more screen
            for i, size in ipairs({ ... }) do
                tips[i]:SetSize(size[1], size[2])
                tips[i]:ClearAllPoints()
                tips[i]:SetPoint("TOPLEFT", GameTooltip, "TOPRIGHT")
                tips[i]:Show()
            end
        end
        -- The window at `left`, `width` wide, on a screen of `screen` by 768.
        local function screen(wide, left, width)
            local window = ns.Vendor.Frame()
            rawset(UIParent, "w", wide)
            rawset(window, "GetLeft", function() return left end)
            rawset(window, "GetRight", function() return left + width end)
            rawset(window, "GetTop", function() return 700 end)
        end
        local was
        before_each(function()
            was = { _G.TooltipComparisonManager, rawget(UIParent, "w") }
            tips = { WowStub.newWidget("GameTooltip", "ShoppingTooltip1"), WowStub.newWidget("GameTooltip", "ShoppingTooltip2") }
            tips[1]:Hide()
            tips[2]:Hide()
            rawset(GameTooltip, "shoppingTooltips", tips)
            _G.TooltipComparisonManager = { tooltip = GameTooltip, AnchorShoppingTooltips = function(_, sizes)
                compare(unpack(sizes))
            end }
            assert.is_true(ns.MailWindow.InstallCompare())
            GameTooltip:SetSize(280, 300)
            merchant()
        end)
        after_each(function()
            _G.TooltipComparisonManager = was[1]
            rawset(UIParent, "w", was[2])
            rawset(GameTooltip, "shoppingTooltips", nil)
            rawset(GameTooltip, "SetBagItem", nil)
            rawset(GameTooltip, "w", nil)
            rawset(GameTooltip, "h", nil)
            GameTooltip:SetOwner(nil)
            GameTooltip:ClearAllPoints()
            GameTooltip:Hide()
        end)
        local function hover(id, sizes)
            rawset(GameTooltip, "SetBagItem", function()
                _G.TooltipComparisonManager:AnchorShoppingTooltips(sizes)
            end)
            rowOf(id).button.scripts.OnEnter(rowOf(id).button)
        end
        local function at(tip)
            local p = tip.point
            assert.equal(ns.Vendor.Frame(), p[2], "beside the window")
            return p[1], p[4], p[5]
        end

        it("the item's left of the window, its comparisons in what room is left beside it: never over it", function()
            screen(1600, 360, 640) -- 360 free on the left, 600 on the right
            hover(PELT, { { 250, 260 }, { 250, 260 } })
            assert.same({ "TOPRIGHT", -6, -30 }, { at(GameTooltip) })
            assert.same({ "TOPLEFT", 6, -30 }, { at(tips[1]) })
            assert.same({ "TOPLEFT", 262, -30 }, { at(tips[2]) })
            assert.is_true(tips[1]:IsShown() and tips[2]:IsShown())
        end)

        it("one with no room isn't shown", function()
            screen(1200, 360, 640) -- 360 and 200 free: the second fits only under the first, the third nowhere
            hover(PELT, { { 250, 260 }, { 250, 260 } })
            assert.same({ "TOPRIGHT", -6, -30 }, { at(GameTooltip) })
            assert.same({ "TOPRIGHT", -6, -336 }, { at(tips[1]) })
            assert.is_true(tips[1]:IsShown())
            assert.is_false(tips[2]:IsShown())
        end)

        it("longer once other addons have added their lines: placed again a frame later", function()
            screen(1200, 360, 640)
            hover(PELT, { { 250, 260 } })
            GameTooltip:SetSize(280, 340)
            _G.TooltipComparisonManager:AnchorShoppingTooltips({ { 250, 260 } })
            GameTooltip:SetSize(280, 390)
            WowStub.runTimers(0)
            assert.same({ "TOPRIGHT", -6, -426 }, { at(tips[1]) })
        end)

        it("a comparison's \"Equipped\" label has its room too, under another tooltip and beside the window", function()
            screen(1200, 360, 640)
            for _, tip in ipairs(tips) do
                rawset(tip, "CompareHeader", WowStub.newWidget("Frame"))
                tip.CompareHeader:SetSize(80, 22)
                tip.CompareHeader:Show()
            end
            hover(PELT, { { 250, 260 } })
            assert.same({ "TOPRIGHT", -6, -358 }, { at(tips[1]) }, "300 down, a gap and the label")
            tips[1].CompareHeader:SetWidth(290) -- wider than its tooltip: it would reach over the window
            _G.TooltipComparisonManager:AnchorShoppingTooltips({ { 250, 260 } })
            assert.same({ "TOPRIGHT", -46, -358 }, { at(tips[1]) })
        end)

        it("a tooltip that isn't a board row's is left as the game has it", function()
            screen(1600, 360, 640)
            GameTooltip:SetOwner(_G.MailworthyBoardVendorAll)
            _G.TooltipComparisonManager:AnchorShoppingTooltips({ { 250, 260 } })
            assert.equal(GameTooltip, tips[1].point[2])
        end)

        it("a client without the game's comparisons", function()
            _G.TooltipComparisonManager = nil
            assert.is_false(ns.MailWindow.InstallCompare())
        end)

        it("places: pure", function()
            local places = ns.MailWindow.TipPlaces
            local function said(room, tall, tips_)
                local out = {}
                for i, p in ipairs(places(room, tall, tips_)) do out[i] = p and (p.side .. " " .. p.x .. " " .. p.y) or "none" end
                return out
            end
            local T, C = { w = 300, h = 300 }, { w = 250, h = 200 }
            assert.same({ "left 6 0" }, said({ left = 400, right = 900 }, 700, { T }), "left when it fits there")
            assert.same({ "right 6 0" }, said({ left = 200, right = 400 }, 700, { T }), "right when only that side has the room")
            assert.same({ "left 6 0" }, said({ left = 280, right = 100 }, 700, { T }), "too wide for both: where there is more")
            assert.same({ "left 6 0", "left 312 0", "right 6 0" }, said({ left = 600, right = 300 }, 700, { T, C, C }))
            assert.same({ "left 6 0", "left 6 306", "none" }, said({ left = 320, right = 100 }, 600, { T, C, C }))
            assert.same({ "right 6 0", "left 6 0", "right 6 306" }, said({ left = 270, right = 310 }, 600, { T, C, C }),
                "the window's other side before a place under one")
        end)
    end)

    describe("without the board (its switch is off)", function()
        it("both windows are what they were: no Board button, their lists", function()
            _G.Auctionator = nil
            ns = loadAddon({ db = { features = { leatherBoard = false } } })
            ns.Fire("PLAYER_LOGIN")
            B = ns.Board.shared
            ns.Config.SetBankAlt(ALT)
            put(4, PELT, "Ruined Pelt", 1, nil, { quality = 0, sell = 12, class = 15 })
            merchant()
            assert.is_false(ns.Board.Showing())
            assert.is_nil(_G.MailworthyBoardVendorAll and _G.MailworthyBoardVendorAll:IsVisible() or nil)
            assert.truthy(ns.Vendor.RowFor(PELT))
            leave()
        end)
    end)
end)
