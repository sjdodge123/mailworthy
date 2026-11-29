-- The bank dock (operator, 2026-11-29: "a companion dock for the banking window ... that shows the items that
-- are marked BH ... a quick toggle ... and then i want a deposit all BH items button"). What it lists, what a
-- press moves, and above all that it never uses an item: the deposit call is the one that eats the food
-- when no bank is open.
local loadAddon = require("spec.support.load_addon")

describe("bank dock", function()
    local ns, prices
    local BAR, LINEN, WOOL = 2840, 2589, 2592
    local function bar(count) return WowStub.item(BAR, "Copper Bar", { count = count or 10, sell = 10, class = 7, subclass = 7 }) end
    local function names(list)
        local out = {}
        for i, item in ipairs(list) do out[i] = item.itemID end
        return out
    end
    local function openBank()
        BankFrame:Show()
        ns.Fire("BANKFRAME_OPENED")
    end
    local function closeBank()
        BankFrame:Hide()
        ns.Fire("BANKFRAME_CLOSED")
    end
    local function run()
        for _ = 1, 60 do
            if not ns.BankDock.Busy() then return end
            WowStub.runTimers()
        end
        error("the deposit never finished")
    end

    before_each(function()
        ns = loadAddon()
        prices = {}
        _G.Auctionator = { API = { v1 = {
            GetAuctionPriceByItemLink = function(_, l) return prices[l] end,
            GetAuctionAgeByItemLink = function() return 0 end,
        } } }
        WowStub.state.professions = { { index = 1, name = "Blacksmithing", rank = 50, maxRank = 150, skillLine = 164 } }
        ns.Fire("PLAYER_LOGIN")
        ns.Config.SetBankAlt("Roknua Themicrulah")
        WowStub.setBag(0, 1, bar())
        WowStub.setBag(0, 2, bar(5))
        WowStub.setBag(0, 3, WowStub.item(WOOL, "Wool Cloth", { count = 10, sell = 33, class = 7, subclass = 5 }))
        prices[WowStub.link(WOOL, "Wool Cloth")] = 900
        WowStub.setBag(0, 4, WowStub.item(LINEN, "Linen Cloth", { count = 20, sell = 13, class = 7, subclass = 5 }))
        prices[WowStub.link(BAR, "Copper Bar")] = 900
        prices[WowStub.link(LINEN, "Linen Cloth")] = 900
        ns.Pins.SetMode(ns.Pins.HERE, "spec")
        ns.Pins.Set(LINEN, WowStub.link(LINEN, "Linen Cloth"), ns.Pins.BANK, "spec") -- a bank-here pin
    end)
    after_each(function()
        _G.Auctionator = nil
        for _, line in ipairs(ns.Log.Lines()) do assert.is_nil(line:find("error", 1, true), line) end
        assert.same({}, WowStub.state.used, "an item was USED: the deposit call ran without a bank")
    end)

    describe("what it lists", function()
        it("the BH tags: a profession's material and a bank-here pin; never a locked item or what sells", function()
            local items = ns.BankDock.Items()
            assert.same({ BAR, LINEN }, names(items.here))
            assert.same({}, items.alt)
            assert.equal(3, #ns.BankDock.Stacks(items.here), "three stacks: two of bars, one of cloth")
            ns.Locks.ToggleItem(BAR, WowStub.link(BAR, "Copper Bar"), "spec")
            assert.same({ LINEN }, names(ns.BankDock.Items().here), "a locked item stays in the bags: not listed")
        end)

        it("a row flipped to Alt leaves the deposit list for the bank alt's, and back", function()
            openBank()
            assert.is_true(ns.BankDock.Frame():IsShown(), "something to bank: the dock opens with the bank")
            assert.truthy(ns.BankDock.RowFor(BAR, "alt"), "the row's Alt segment")
            ns.BankDock.RowFor(BAR, "alt"):Click()
            assert.equal("alt", ns.BankWhere.Get(BAR), "saved for this character, as at the mailbox")
            local listed = ns.BankDock.Listed()
            assert.same({ LINEN }, names(listed.here))
            assert.same({ BAR }, names(listed.alt))
            assert.is_true(_G.MailworthyBankFlipAll:IsShown(), "the whole profession, one press")
            _G.MailworthyBankFlipAll:Click()
            assert.equal("alt", ns.Config.ProfessionMode(164))
            _G.MailworthyBankFlipUndo:Click()
            _G.MailworthyBankFlipUndo:Click()
            assert.is_nil(ns.BankWhere.Get(BAR))
            assert.same({ BAR, LINEN }, names(ns.BankDock.Listed().here), "undone twice: as it was")
            ns.BankDock.RowFor(BAR, "alt"):Click()
            ns.BankDock.RowFor(BAR, "here"):Click()
            assert.is_nil(ns.BankWhere.Get(BAR), "Here again")
        end)

        it("no Alt without a bank alt that takes mail; the rows still list and deposit", function()
            ns.Config.ClearBankAlt()
            openBank()
            assert.truthy(ns.BankDock.RowFor(BAR))
            assert.is_nil(ns.BankDock.RowFor(BAR, "alt"), "nowhere to mail it: no switch")
            assert.is_false(ns.BankDock.CanSwitch({ bankRow = "here", alt = true }, "no bank alt"))
            assert.is_true(ns.BankDock.CanSwitch({ bankRow = "here", alt = true }, nil))
            assert.is_false(ns.BankDock.CanSwitch({ alt = true }, nil), "not a banked row")
            assert.is_false(ns.BankDock.CanSwitch({ bankRow = "here" }, nil), "the scan doesn't offer Alt")
        end)

        it("no Alt where the scan doesn't offer it: a failed price call (Codex review)", function()
            _G.Auctionator.API.v1.GetAuctionPriceByItemLink = function() error("boom") end
            openBank()
            ns.BankDock.Toggle("spec")
            if not ns.BankDock.Frame():IsShown() then ns.BankDock.Toggle("spec") end
            for _, item in ipairs(ns.BankDock.Listed().here) do
                assert.is_nil(ns.BankDock.RowFor(item.itemID, "alt"), "no Alt on " .. item.itemID)
            end
            _G.Auctionator.API.v1.GetAuctionPriceByItemLink = function(_, l) return prices[l] end
        end)

        it("opens with the bank only when there is something to list; the switch bankDock turns that off", function()
            WowStub.setBag(0, 1, nil)
            WowStub.setBag(0, 2, nil)
            WowStub.setBag(0, 4, nil) -- the pinned linen too (Blacksmithing uses linen as well)
            ns.Pins.Set(LINEN, WowStub.link(LINEN, "Linen Cloth"), nil, "spec")
            openBank()
            assert.is_false(ns.BankDock.Frame():IsShown(), "nothing tagged BH: it stays closed")
            ns.BankDock.Toggle("spec")
            assert.is_true(ns.BankDock.Frame():IsShown(), "the button still opens it")
            assert.equal("Nothing to bank", _G.MailworthyBankDeposit:GetText())
            closeBank()
            assert.is_false(ns.BankDock.Frame():IsShown(), "it closes with the bank")
            WowStub.setBag(0, 1, bar())
            ns.HandleSlash("feature bankDock off")
            openBank()
            assert.is_false(ns.BankDock.Frame():IsShown())
        end)
    end)

    describe("Deposit all", function()
        it("banks every listed stack, and only those", function()
            openBank()
            assert.equal("Deposit all (3 stacks)", _G.MailworthyBankDeposit:GetText())
            _G.MailworthyBankDeposit:Click()
            assert.is_true(ns.BankDock.Busy())
            run()
            local banked = WowStub.state.banked
            assert.equal(3, #banked)
            for _, b in ipairs(banked) do
                assert.is_true(b.itemID == BAR or b.itemID == LINEN, "banked " .. b.itemID)
                assert.equal(Enum.BankType.Character, b.bankType, "the bank type is passed explicitly")
            end
            assert.truthy(WowStub.state.bags[0][3], "the wool, which sells, is still in the bags")
            assert.equal("Banked 3 stacks.", ns.BankDock.StatusText())
            assert.equal("Nothing to bank", _G.MailworthyBankDeposit:GetText())
        end)

        it("a press on a row banks just that item", function()
            openBank()
            ns.BankDock.RowFor(LINEN):Click()
            run()
            assert.equal(1, #WowStub.state.banked)
            assert.equal(LINEN, WowStub.state.banked[1].itemID)
            assert.same({ BAR }, names(ns.BankDock.Listed().here))
        end)

        it("the bank closing mid-run stops it: the next stack is never used", function()
            openBank()
            _G.MailworthyBankDeposit:Click()
            closeBank()
            run()
            assert.equal(1, #WowStub.state.banked, "the one sent before it closed")
            assert.truthy(ns.BankDock.StatusText():find("Stopped: the bank closed", 1, true), ns.BankDock.StatusText())
        end)

        it("never without the bank's event, a shown BankFrame and a usable bank, each on its own", function()
            ns.BankDock.Toggle("spec") -- away from a bank
            assert.equal("Open the bank to deposit", _G.MailworthyBankDeposit:GetText())
            assert.is_false(ns.BankDock.Deposit(ns.BankDock.Stacks(ns.BankDock.Items().here)))
            BankFrame:Show() -- the frame alone, no event
            assert.is_false(ns.BankDock.Deposit(ns.BankDock.Stacks(ns.BankDock.Items().here)))
            ns.Fire("BANKFRAME_OPENED")
            WowStub.state.bankUsable = false
            assert.equal("the bank can't be used right now", ns.BankDock.Blocker())
            assert.is_false(ns.BankDock.Deposit(ns.BankDock.Stacks(ns.BankDock.Items().here)))
            WowStub.state.bankUsable = true
            local canUse = C_Bank.CanUseBank
            C_Bank.CanUseBank = nil
            assert.equal("this client can't say whether the bank is usable", ns.BankDock.Blocker())
            assert.is_false(ns.BankDock.Deposit(ns.BankDock.Stacks(ns.BankDock.Items().here)), "a client that can't answer never deposits")
            C_Bank.CanUseBank = canUse
            BankFrame:Hide() -- the event said open, the frame is gone
            assert.is_false(ns.BankDock.Deposit(ns.BankDock.Stacks(ns.BankDock.Items().here)))
            assert.same({}, WowStub.state.banked or {})
        end)

        it("combat stops it", function()
            openBank()
            _G.MailworthyBankDeposit:Click()
            WowStub.state.inCombat = true
            run()
            WowStub.state.inCombat = false
            assert.truthy(ns.BankDock.StatusText():find("Stopped: combat", 1, true), ns.BankDock.StatusText())
            assert.equal(1, #WowStub.state.banked)
        end)

        it("a full bank: it stops and says what is still in the bags", function()
            WowStub.state.bankFree = 1
            openBank()
            _G.MailworthyBankDeposit:Click()
            run()
            assert.equal(1, #WowStub.state.banked)
            assert.equal("Banked 1 stack. Stopped: the bank is full. 2 still in your bags.", ns.BankDock.StatusText())
        end)

        -- Codex review, 2026-11-29.
        it("no free slot doesn't stop a stack that merges into one the bank already holds", function()
            WowStub.state.bankFree = 0
            WowStub.state.bankMerges = { [BAR] = true }
            openBank()
            assert.equal("Deposit all (3 stacks)", _G.MailworthyBankDeposit:GetText(), "0 free slots: still worth a press")
            ns.BankDock.Deposit(ns.BankDock.Stacks({ ns.BankDock.Listed().here[1] })) -- the bars
            run()
            assert.equal(2, #WowStub.state.banked, "both stacks of bars merged in")
            assert.equal("Banked 2 stacks.", ns.BankDock.StatusText())
        end)

        it("closing and reopening the bank mid-run doesn't resume it", function()
            openBank()
            _G.MailworthyBankDeposit:Click()
            closeBank()
            openBank()
            for _ = 1, 20 do WowStub.runTimers() end
            assert.is_false(ns.BankDock.Busy())
            assert.equal(1, #WowStub.state.banked, "only the stack sent before it closed: the rest needs a new press")
            assert.truthy(ns.BankDock.StatusText():find("Stopped: the bank closed", 1, true), ns.BankDock.StatusText())
        end)

        it("an interrupted run never counts a stack that is still in its slot", function()
            WowStub.state.bankRefuses = true -- the call does nothing
            openBank()
            _G.MailworthyBankDeposit:Click()
            closeBank()
            run()
            assert.same({}, WowStub.state.banked or {})
            assert.truthy(ns.BankDock.StatusText():find("Banked 0 stacks.", 1, true), ns.BankDock.StatusText())
            assert.truthy(ns.BankDock.StatusText():find("3 still in your bags", 1, true), ns.BankDock.StatusText())
        end)

        it("while it runs the switches and the flip line do nothing, and the button says so", function()
            openBank()
            ns.BankDock.RowFor(BAR, "alt"):Click()
            ns.BankDock.RowFor(BAR, "here"):Click() -- Here again: the line offers Undo (back to Alt)
            assert.is_true(_G.MailworthyBankFlipUndo:IsShown())
            _G.MailworthyBankDeposit:Click()
            assert.equal("Banking...", _G.MailworthyBankDeposit:GetText())
            assert.is_false(_G.MailworthyBankFlipUndo:IsShown(), "the line is off during a run")
            _G.MailworthyBankFlipUndo:Click()
            assert.is_nil(ns.BankWhere.Get(BAR), "Undo mid-run changes nothing")
            run()
            assert.equal(3, #WowStub.state.banked)
        end)

        it("a stack the bank doesn't take (free slots unknown): the run notices it is still there and stops", function()
            WowStub.state.bankFree = 0
            C_Bank.FetchPurchasedBankTabIDs = nil -- the client can't say how many slots are free
            openBank()
            assert.is_nil(ns.BankDock.FreeSlots())
            _G.MailworthyBankDeposit:Click()
            run()
            assert.same({}, WowStub.state.banked or {})
            assert.truthy(ns.BankDock.StatusText():find("Banked 0 stacks. Stopped: the bank didn't take", 1, true),
                ns.BankDock.StatusText())
        end)

        it("a slot that changed since the list was made is skipped, like Send and the vendor button", function()
            openBank()
            local stacks = ns.BankDock.Stacks(ns.BankDock.Listed().here)
            WowStub.setBag(0, 1, WowStub.item(858, "Lesser Healing Potion", { count = 5, sell = 5, class = 0 }))
            ns.BankDock.Deposit(stacks)
            run()
            assert.equal(2, #WowStub.state.banked)
            for _, b in ipairs(WowStub.state.banked) do assert.are_not.equal(858, b.itemID) end
            assert.truthy(WowStub.state.bags[0][1], "the potion that took the bar's slot is untouched")
            assert.truthy(ns.BankDock.StatusText():find("Skipped 1 that changed", 1, true), ns.BankDock.StatusText())
        end)

        it("an item locked after the list was made stays", function()
            openBank()
            local stacks = ns.BankDock.Stacks(ns.BankDock.Listed().here)
            ns.Locks.ToggleItem(LINEN, WowStub.link(LINEN, "Linen Cloth"), "spec")
            ns.BankDock.Deposit(stacks)
            run()
            for _, b in ipairs(WowStub.state.banked) do assert.are_not.equal(LINEN, b.itemID) end
        end)
    end)

    describe("texts", function()
        it("the button, the Deposit button and the line after a run", function()
            local D = ns.BankDock
            assert.equal("Mailworthy: bank (3)", D.ButtonText(3, false))
            assert.equal("Mailworthy: bank", D.ButtonText(0, false))
            assert.equal("Deposit all (1 stack)", D.DepositText(1, false, false))
            assert.equal("Banking...", D.DepositText(2, true, false))
            assert.equal("Open the bank to deposit", D.DepositText(2, false, true))
            assert.equal("Nothing to bank", D.DepositText(0, false, true))
            assert.equal("Banked 2 stacks. Skipped 1 that changed. Stopped: combat. 3 still in your bags.",
                D.RunText(2, 1, 3, "combat"))
            assert.equal("Banked 1 stack.", D.RunText(1, 0, 0, nil))
        end)

        it("the report says what the client's bank answers", function()
            openBank()
            local text = table.concat(ns.BankDock.ReportLines(), "\n")
            assert.truthy(text:find("BankFrame yes, C_Bank.CanUseBank yes", 1, true), text)
            assert.truthy(text:find("blocker nil", 1, true), text)
            assert.truthy(ns.Report.Build():find("bank dock:", 1, true), "in /mw report")
        end)
    end)
end)
