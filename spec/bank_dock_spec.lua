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
        WowStub.state.bankOpen = true
        ns.Fire("BANKFRAME_OPENED")
    end
    local function closeBank()
        BankFrame:Hide()
        WowStub.state.bankOpen = false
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

        -- operator, 2026-11-30: "i dont like the tooltips overlapping here" (a reason wrapped onto the name).
        it("a row's two lines never wrap onto each other; its tooltip has the reason whole", function()
            openBank()
            local row = ns.BankDock.RowFor(BAR)
            local tip = ns.Widgets.TipText(row)
            assert.truthy(tip:find("your Blacksmithing needs it", 1, true), tip)
            assert.truthy(tip:find("Press: keep it in your bags", 1, true), tip)
            assert.truthy(tip:find("Bank, at its right, banks just this item.", 1, true), tip)
            local item = ns.BankDock.Listed().here[1]
            assert.equal(ns.BankDock.WhyText(item, "alt", "Roknua Themicrulah") .. "\nFlip it to Here to bank it on this character.",
                ns.BankDock.RowTip(item, "alt", "Roknua Themicrulah"))
            local here, alt = ns.BankDock.RowFor(BAR, "here"), ns.BankDock.RowFor(BAR, "alt")
            local rowWidth = rawget(row, "w")
            assert.equal(580 - 32, rowWidth + rawget(alt, "points").LEFT[4] + rawget(alt, "w"),
                "the row and its switch fill the window between its borders")
            assert.equal(rawget(here, "points").LEFT[4] + rawget(here, "w"), rawget(alt, "points").LEFT[4],
                "Alt starts where Here ends")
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

        -- operator, 2026-12-03: "make the vendor and bank sell windows optional parts of the setup page, on by
        -- default"; off = "Doesn't open by itself".
        it("switched off in Quick setup: the bank opens without the window, the button still opens it", function()
            assert.is_true(ns.Config.Opens("bank"), "on by default")
            closeBank()
            ns.SetupUI.Show()
            ns.SetupUI.SetStep("controls")
            _G.MailworthySetupBank:Click()
            assert.is_false(ns.Config.Opens("bank"))
            ns.SetupUI.Frame():Hide()
            openBank()
            WowStub.runTimers()
            assert.is_false(ns.BankDock.Frame():IsShown(), "something to bank, but it doesn't open by itself")
            assert.truthy(ns.Report.Build():find("opens by itself off (Quick setup)", 1, true))
            ns.BankDock.Toggle("bank button")
            assert.is_true(ns.BankDock.Frame():IsShown(), "a press opens it")
            closeBank()
            ns.Config.SetOpens("bank", true)
            openBank()
            assert.is_true(ns.BankDock.Frame():IsShown(), "switched back on: it opens with the bank again")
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

        it("the Bank button at a row's right banks just that item", function()
            openBank()
            ns.BankDock.RowFor(LINEN, "bank"):Click()
            run()
            assert.equal(1, #WowStub.state.banked)
            assert.equal(LINEN, WowStub.state.banked[1].itemID)
            assert.same({ BAR }, names(ns.BankDock.Listed().here))
        end)

        -- Operator, 2026-12-06: "Unify the UX on the bank, vendor and mail windows"; pick "Press keeps, Sell
        -- button" ("Bank dock the same: press keeps it in the bags, a small Bank button deposits one, Here | Alt
        -- stays"). Changed on purpose: before, a press on a row banked the item.
        it("a press on a row keeps its item in the bags: locked, off the list, never banked; a press under Kept puts it back", function()
            openBank()
            ns.BankDock.RowFor(LINEN):Click()
            run()
            assert.same({}, WowStub.state.banked or {}, "a press on a row banks nothing")
            assert.is_true(ns.Locks.IsItemLocked(LINEN), "keeping is a Mailworthy lock")
            assert.same({ LINEN }, names(ns.BankDock.Listed().kept))
            assert.same({ BAR }, names(ns.BankDock.Listed().here))
            assert.is_nil(ns.BankDock.RowFor(LINEN, "bank"), "a kept row has no Bank button")
            assert.is_nil(ns.BankDock.RowFor(LINEN, "alt"), "nor a switch")
            local tip = ns.Widgets.TipText(ns.BankDock.RowFor(LINEN))
            assert.truthy(tip:find("Press: unlock it and put it back on the list.", 1, true), tip)
            _G.MailworthyBankDeposit:Click()
            run()
            for _, stack in ipairs(WowStub.state.banked) do
                assert.are_not.equal(LINEN, stack.itemID, "Deposit all never moves a kept item")
            end
            assert.truthy(WowStub.state.bags[0][4], "the linen is still in the bags")
            ns.BankDock.RowFor(LINEN):Click()
            assert.is_false(ns.Locks.IsItemLocked(LINEN))
            assert.same({}, names(ns.BankDock.Listed().kept))
            assert.same({ LINEN }, names(ns.BankDock.Listed().here))
            assert.truthy(ns.BankDock.RowFor(LINEN, "bank"), "back on the list, with its Bank button")
        end)

        it("a lock kept from the dock outlives the visit, the Kept list doesn't; unlocked elsewhere, it is back on the list", function()
            openBank()
            ns.BankDock.RowFor(LINEN):Click()
            assert.same({ LINEN }, names(ns.BankDock.Listed().kept))
            ns.Locks.ToggleItem(LINEN, WowStub.link(LINEN, "Linen Cloth"), "spec") -- Alt+click in the bags
            assert.same({}, names(ns.BankDock.Listed().kept))
            assert.same({ BAR, LINEN }, names(ns.BankDock.Listed().here))
            ns.BankDock.RowFor(LINEN):Click()
            closeBank()
            openBank()
            assert.is_true(ns.Locks.IsItemLocked(LINEN))
            assert.same({}, names(ns.BankDock.Listed().kept), "a new visit: locked elsewhere as far as the dock knows")
            assert.same({ BAR }, names(ns.BankDock.Listed().here))
        end)

        it("a row press changes nothing while a send runs", function()
            openBank()
            local busy = ns.Mailer.Busy
            ns.Mailer.Busy = function() return true end
            ns.BankDock.RowFor(LINEN):Click()
            assert.is_false(ns.Locks.IsItemLocked(LINEN))
            assert.same({}, names(ns.BankDock.Listed().kept))
            ns.Mailer.Busy = busy
        end)

        it("a row going to the bank alt: a press on it changes nothing (its switch flips it back)", function()
            openBank()
            ns.BankDock.RowFor(BAR, "alt"):Click()
            assert.same({ BAR }, names(ns.BankDock.Listed().alt))
            ns.BankDock.RowFor(BAR):Click()
            assert.is_false(ns.Locks.IsItemLocked(BAR))
            assert.same({ BAR }, names(ns.BankDock.Listed().alt))
            assert.is_nil(ns.BankDock.RowFor(BAR, "bank"), "nothing to bank on it")
        end)

        it("the bank closing mid-run stops it: the next stack is never used", function()
            openBank()
            _G.MailworthyBankDeposit:Click()
            closeBank()
            run()
            assert.equal(1, #WowStub.state.banked, "the one sent before it closed")
            assert.is_false(ns.BankDock.Frame():IsShown(), "the window goes with the bank, once the run is over")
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

    -- A bag addon that shows its own bank (operator, 2026-11-29: "is the new bank dock not compatible with
    -- bagonator's bank view?"). Baganator as its source does it: BankFrame hidden for good, a view named
    -- Baganator_<type>ViewBankViewFrame<skin> listed in UISpecialFrames, shown on the bank's event (and,
    -- away from a banker, on a bank it remembers).
    describe("with Baganator's bank window", function()
        local view
        local function anchor(widget) return (rawget(widget, "points") or {}).TOPLEFT end
        -- The stub answers no sizes: give the screen, Baganator's window and the dock the ones the placing reads.
        local function measured(widget, right, width)
            rawset(widget, "GetRight", function() return right end)
            rawset(widget, "GetWidth", function() return width end)
            rawset(widget, "GetEffectiveScale", function() return 1 end)
        end
        local function openGame() -- the game's side of a bank opening: BankFrame stays hidden
            WowStub.state.bankOpen = true
            ns.Fire("BANKFRAME_OPENED")
        end
        local function openBaganator()
            view:Show()
            openGame()
        end
        local function closeBaganator()
            view:Hide()
            WowStub.state.bankOpen = false
            ns.Fire("BANKFRAME_CLOSED")
        end
        before_each(function()
            _G.Baganator = { API = { RegisterCornerWidget = function() end } }
            view = WowStub.newWidget("Frame", "Baganator_SingleViewBankViewFramedark")
            _G[view:GetName()] = view
            view:Hide()
            table.insert(_G.UISpecialFrames, view:GetName())
            BankFrame:Hide()
            measured(UIParent, 1920, 1920)
            measured(view, 700, 500)
            measured(ns.BankDock.Frame(), nil, 580)
        end)
        after_each(function()
            for _, key in ipairs({ "GetRight", "GetWidth", "GetEffectiveScale" }) do rawset(UIParent, key, nil) end
            _G.Baganator, _G[view:GetName()] = nil, nil
            for i = #_G.UISpecialFrames, 1, -1 do
                if _G.UISpecialFrames[i] == view:GetName() then table.remove(_G.UISpecialFrames, i) end
            end
        end)

        it("Deposit all banks the listed stacks, the dock beside that window and the button under it", function()
            openBaganator()
            assert.is_false(BankFrame:IsShown(), "Baganator keeps the game's bank window hidden")
            local host, whose = ns.BankDock.Host()
            assert.equal(view, host)
            assert.equal("Baganator", whose)
            assert.is_true(ns.BankDock.Frame():IsShown(), "it opens with the bank")
            assert.equal(view, anchor(ns.BankDock.Frame())[2], "beside Baganator's bank window")
            local button = ns.BankDock.Button()
            assert.equal(view, anchor(button)[2], "the button under it")
            assert.equal(UIParent, button:GetParent(), "anchored only: nothing of ours inside Baganator's frame")
            assert.is_true(button:IsShown())
            assert.equal("Mailworthy: bank (3)", button:GetText())
            assert.equal("Deposit all (3 stacks)", _G.MailworthyBankDeposit:GetText())
            _G.MailworthyBankDeposit:Click()
            run()
            assert.equal(3, #WowStub.state.banked)
            for _, b in ipairs(WowStub.state.banked) do
                assert.equal(Enum.BankType.Character, b.bankType, "the bank type is passed explicitly")
            end
            assert.equal("Banked 3 stacks.", ns.BankDock.StatusText())
            assert.truthy(table.concat(ns.BankDock.ReportLines(), "\n"):find("window Baganator", 1, true))
            closeBaganator()
            assert.is_false(ns.BankDock.Frame():IsShown(), "it closes with the bank")
            assert.equal(BankFrame, button:GetParent(), "the button is back under BankFrame, hidden with it")
            assert.is_false(button:IsVisible())
        end)

        -- operator, 2026-11-30: "this window should dock to my bank window".
        it("docks on the bank window's left when its right has no room, and only then at the screen's edge", function()
            local function side()
                local points = rawget(ns.BankDock.Frame(), "points") or {}
                if points.TOPLEFT then return "right", points.TOPLEFT end
                return points.TOPRIGHT[2] == view and "left" or "screen", points.TOPRIGHT
            end
            openBaganator()
            assert.equal("right", (side()), "room on the right: beside it, past its tabs")
            closeBaganator()
            measured(view, 1900, 500) -- at the screen's right edge
            rawset(view, "GetLeft", function() return 1400 end)
            openBaganator()
            local where, point = side()
            assert.equal("left", where)
            assert.same({ "TOPRIGHT", view, "TOPLEFT", -ns.BankDock.LEFT_GAP, 0 }, point)
            closeBaganator()
            measured(view, 1900, 1800) -- as wide as the screen: no room on either side
            rawset(view, "GetLeft", function() return 100 end)
            openBaganator()
            assert.equal("screen", (side()))
            closeBaganator()
        end)

        it("its window alone is no bank: a remembered bank looked at away from a banker never deposits", function()
            view:Show() -- no event from the game, and the game says the bank can't be used
            WowStub.state.bankUsable = false
            ns.BankDock.Toggle("spec")
            assert.equal("Open the bank to deposit", _G.MailworthyBankDeposit:GetText())
            assert.equal("the bank isn't open", ns.BankDock.Blocker())
            assert.is_false(ns.BankDock.Deposit(ns.BankDock.Stacks(ns.BankDock.Items().here)))
            _G.MailworthyBankDeposit:Click()
            run()
            assert.equal(BankFrame, ns.BankDock.Button():GetParent(), "no button under a bank that isn't open")
            openGame() -- the event, and still unusable
            assert.equal("the bank can't be used right now", ns.BankDock.Blocker())
            assert.is_false(ns.BankDock.Deposit(ns.BankDock.Stacks(ns.BankDock.Items().here)))
            assert.same({}, WowStub.state.banked or {})
        end)

        it("follows a window that comes up after the bank's event", function()
            openGame() -- Baganator shows its view a moment later
            assert.equal(ns.BankDock.NO_WINDOW, ns.BankDock.Blocker())
            assert.equal("Bank window not found", _G.MailworthyBankDeposit:GetText())
            assert.is_false(ns.BankDock.Deposit(ns.BankDock.Stacks(ns.BankDock.Items().here)), "no window yet: nothing moves")
            view:Show()
            WowStub.runTimers()
            assert.is_nil(ns.BankDock.Blocker())
            assert.equal(view, anchor(ns.BankDock.Frame())[2], "moved beside it")
            assert.equal(view, anchor(ns.BankDock.Button())[2])
            assert.equal("Deposit all (3 stacks)", _G.MailworthyBankDeposit:GetText())
        end)

        it("the bank no longer usable mid-run stops it, its window still up (Codex review)", function()
            openBaganator()
            _G.MailworthyBankDeposit:Click()
            WowStub.state.bankUsable = false -- the banker walked off; Baganator still shows its view
            run()
            assert.is_true(view:IsVisible())
            assert.equal(1, #WowStub.state.banked, "the one sent while the bank was usable")
            assert.truthy(ns.BankDock.StatusText():find("Stopped: the bank can't be used right now", 1, true),
                ns.BankDock.StatusText())
        end)

        it("its window closing mid-run stops it, before the bank's event", function()
            openBaganator()
            _G.MailworthyBankDeposit:Click()
            view:Hide()
            run()
            assert.equal(1, #WowStub.state.banked, "the one sent before it closed")
            assert.truthy(ns.BankDock.StatusText():find("Stopped: " .. ns.BankDock.NO_WINDOW, 1, true), ns.BankDock.StatusText())
        end)

        it("the switch bagAddonBank off, or Baganator not loaded: only the game's own bank window counts", function()
            ns.HandleSlash("feature bagAddonBank off")
            openBaganator()
            assert.is_nil(ns.BankDock.Host())
            assert.equal(ns.BankDock.NO_WINDOW, ns.BankDock.Blocker())
            assert.is_false(ns.BankDock.Deposit(ns.BankDock.Stacks(ns.BankDock.Items().here)))
            ns.HandleSlash("feature bagAddonBank on")
            assert.is_nil(ns.BankDock.Blocker())
            _G.Baganator = nil -- a frame with that name, from no addon we know
            assert.is_nil(ns.BankDock.Host())
            assert.is_false(ns.BankDock.Deposit(ns.BankDock.Stacks(ns.BankDock.Items().here)))
            assert.same({}, WowStub.state.banked or {})
        end)

        it("the game's own bank window wins while it shows", function()
            BankFrame:Show()
            openBaganator()
            local host, whose = ns.BankDock.Host()
            assert.equal(BankFrame, host)
            assert.equal("Blizzard", whose)
            assert.equal(BankFrame, ns.BankDock.Button():GetParent())
        end)
    end)

    -- Bagnon, BetterBags and ArkInventory keep BankFrame shown and put it under a hidden parent (their
    -- source, 2026-11-29): Deposit worked there already; the dock and the button now follow their window.
    describe("with a bag addon that keeps BankFrame shown but out of sight", function()
        local hidden, view
        local function anchor(widget) return (rawget(widget, "points") or {}).TOPLEFT end
        local function openWith(install)
            view = WowStub.newWidget("Frame", "SpecBagAddonBank")
            install(view)
            BankFrame:SetParent(hidden)
            BankFrame:Show()
            view:Show()
            WowStub.state.bankOpen = true
            ns.Fire("BANKFRAME_OPENED")
        end
        before_each(function()
            hidden = WowStub.newWidget("Frame", "SpecHiddenParent")
            hidden:Hide()
        end)
        after_each(function()
            BankFrame:SetParent(UIParent)
            _G.Bagnon, _G.ArkInventory, _G.ARKINV_Frame3, _G.LibStub = nil, nil, nil, nil
        end)
        local function check(whose)
            assert.is_true(BankFrame:IsShown())
            assert.is_false(BankFrame:IsVisible(), "shown, under a hidden parent")
            local host, name = ns.BankDock.Host()
            assert.equal(view, host)
            assert.equal(whose, name)
            assert.equal(view, anchor(ns.BankDock.Button())[2], "the button under the window the player sees")
            assert.equal(UIParent, ns.BankDock.Button():GetParent())
            _G.MailworthyBankDeposit:Click()
            run()
            assert.equal(3, #WowStub.state.banked)
            view:Hide() -- the addon's window gone, BankFrame still shown: as before this change
            local _, fallback = ns.BankDock.Host()
            assert.equal("Blizzard, hidden", fallback)
            assert.is_nil(ns.BankDock.Blocker(), "the game's own answers still decide")
            closeBank()
            assert.equal(BankFrame, ns.BankDock.Button():GetParent())
        end

        it("Bagnon: its frame registry's bank frame, once built", function()
            local built = false
            openWith(function(v)
                rawset(v, 0, true) -- a frame, not the registry's placeholder table
                _G.Bagnon = { Frames = { Get = function(_, id) return id == "bank" and (built and v or { id = "bank" }) or nil end } }
            end)
            local _, before = ns.BankDock.Host()
            assert.equal("Blizzard, hidden", before, "not built yet: no window to follow")
            built = true
            WowStub.runTimers()
            check("Bagnon")
        end)

        it("ArkInventory: the frame of its bank location", function()
            openWith(function(v)
                _G.ArkInventory = { Const = { Location = { Bag = 1, Bank = 3 } } }
                _G.ARKINV_Frame3 = v
            end)
            check("ArkInventory")
        end)

        it("BetterBags: its bank bag's frame; with its bank bags off there is none", function()
            local bags = { Bank = nil }
            _G.LibStub = function(name)
                return name == "AceAddon-3.0" and { GetAddon = function(_, addon)
                    return addon == "BetterBags" and { Bags = bags } or nil
                end } or nil
            end
            openWith(function() end)
            local _, without = ns.BankDock.Host()
            assert.equal("Blizzard, hidden", without)
            bags.Bank = { frame = view }
            WowStub.runTimers()
            check("BetterBags")
        end)

        it("no bag addon known here: it deposits as before, the dock where it was", function()
            openWith(function() end)
            local host, name = ns.BankDock.Host()
            assert.equal(BankFrame, host)
            assert.equal("Blizzard, hidden", name)
            assert.equal(BankFrame, ns.BankDock.Button():GetParent())
            _G.MailworthyBankDeposit:Click()
            run()
            assert.equal(3, #WowStub.state.banked)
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
            assert.truthy(text:find("BankFrame yes, window Blizzard, C_Bank.CanUseBank yes", 1, true), text)
            assert.truthy(text:find("blocker nil", 1, true), text)
            assert.truthy(ns.Report.Build():find("bank dock:", 1, true), "in /mw report")
        end)
    end)
end)
