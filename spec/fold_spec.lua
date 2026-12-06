-- Folding windows (Widgets.Fold). A tester, 2026-12-03: the vendor window "needs to be collapsible, all of the
-- windows should be"; the operator's picks the same day on media/collapsible-windows-prototype.html, "all As":
--   1A  a folded window shows its title bar with one line after the title;
--   2A  the control is a small "-" left of the X ("+" while folded), named Fold like the Suggested block's;
--   3A  a fold is remembered for the three windows that open by themselves (mail window, bank dock, vendor
--       dock), saved for the account; a window opened by a press always opens unfolded;
--   4A  the controller folds the window its highlight is in with R3; the "-" is for the mouse; a folded
--       window lets go of the controller;
--   5A  every window, the pin warning excepted.
-- Whatever the picks: nothing is sent, sold or deposited from a folded window, and no fold during a run.
local loadAddon = require("spec.support.load_addon")

local BANK_ALT = "Roknua Themicrulah"
local function click(name) return "CLICK " .. name .. ":LeftButton" end

describe("folding windows", function()
    local ns, W, prices

    local function put(bag, slot, it, price)
        WowStub.setBag(bag, slot, it)
        if price then prices[it.hyperlink] = price end
    end
    local function line(frame) return (select(2, W.FoldText(frame))) end
    local function bar(frame) return W.FoldBar(frame) end

    before_each(function()
        ns = loadAddon()
        ns.Fire("PLAYER_LOGIN")
        W = ns.Widgets
        ns.Config.SetBankAlt(BANK_ALT)
        prices = {}
        local item = WowStub.item
        put(0, 1, item(2770, "Copper Ore", { count = 20, sell = 5, class = 7, subclass = 7 }), 174)   -- AH
        put(0, 2, item(2589, "Linen Cloth", { count = 20, sell = 13, class = 7, subclass = 5 }), 14)  -- V
        put(0, 3, item(4865, "Ruined Pelt", { quality = 0, sell = 12, class = 15 }))                  -- V (junk)
        put(1, 1, item(2589, "Linen Cloth", { count = 7, sell = 13, class = 7, subclass = 5 }))       -- V: a second stack
        _G.Auctionator = { API = { v1 = {
            GetAuctionPriceByItemLink = function(_, l) return prices[l] end,
            GetAuctionAgeByItemLink = function() return 0 end,
        } } }
    end)
    after_each(function()
        _G.Auctionator = nil
        MerchantFrame:Hide()
        MailFrame:Hide()
        SendMailFrame:Hide()
        for _, l in ipairs(ns.Log.Lines()) do assert.is_nil(l:find("error", 1, true), l) end
    end)

    describe("every window (pick 5A)", function()
        it("has the fold but the pin warning; the '-' sits left of the X and is not a D-pad stop", function()
            local seen = 0
            for _, frame in ipairs(ns.Nav.Windows()) do
                local name = frame:GetName()
                if name == "MailworthyPinWarningFrame" then
                    assert.is_false(W.CanFold(frame), "the pin warning asks a question: nothing to fold")
                    assert.is_nil(_G[name .. "Fold"])
                else
                    seen = seen + 1
                    assert.is_true(W.CanFold(frame), name .. " folds")
                    local button = _G[name .. "Fold"]
                    assert.equal("-", button:GetText(), name)
                    assert.equal(frame, button:GetParent())
                    assert.truthy(W.TipText(button):find("Fold this window to its title bar", 1, true), name)
                    assert.equal("+", _G[name .. "Unfold"]:GetText(), name)
                    assert.is_false(bar(frame):IsShown(), name .. ": no bar until it is folded")
                end
            end
            assert.equal(12, seen, "the mail window, two docks, Settings, Mail routing, Setup, Suggested bindings, ledger, "
                .. "locks, pins, summary, report")
            ns.SettingsUI.Show()
            for _, c in ipairs(ns.Nav.Candidates()) do
                assert.are_not.equal(_G.MailworthySettingsFrameFold, c.button, "pick 4A: the '-' is the mouse's")
            end
        end)

        it("a press folds it to a bar in its place with its title and one line; '+' opens it as it was", function()
            ns.SettingsUI.Show(nil, "more")
            local frame = ns.SettingsUI.Frame()
            _G.MailworthySettingsFrameFold:Click()
            assert.is_false(frame:IsShown(), "the window is hidden: nothing on it can be pressed")
            assert.is_true(W.Folded(frame))
            assert.is_true(bar(frame):IsShown())
            assert.same({ "Mailworthy settings", "· Bags and more" }, { W.FoldText(frame) })
            local points = rawget(bar(frame), "points")
            assert.same({ "TOPLEFT", frame, "TOPLEFT", 0, 0 }, points.TOPLEFT)
            assert.same({ "TOPRIGHT", frame, "TOPRIGHT", 0, 0 }, points.TOPRIGHT)
            _G.MailworthySettingsFrameUnfold:Click()
            assert.is_true(frame:IsShown())
            assert.is_false(W.Folded(frame))
            assert.is_false(bar(frame):IsShown())
            assert.equal("more", ns.SettingsUI.Tab(), "the same view")
        end)

        it("the bar's X and Escape close it; the button that opens the window opens it unfolded", function()
            ns.SettingsUI.Show()
            local frame = ns.SettingsUI.Frame()
            assert.is_true(W.Fold(frame, "spec"))
            _G.MailworthySettingsFrameFoldedClose:Click()
            assert.is_false(W.Folded(frame), "closed")
            assert.is_false(bar(frame):IsShown())
            assert.is_false(frame:IsShown())
            ns.SettingsUI.Show()
            W.Fold(frame, "spec")
            local escapes = false
            for _, name in ipairs(UISpecialFrames) do escapes = escapes or name == "MailworthySettingsFrameFolded" end
            assert.is_true(escapes, "Escape closes the bar like any window")
            bar(frame):Hide() -- what Escape does
            assert.is_false(W.Folded(frame))
            ns.SettingsUI.Show()
            W.Fold(frame, "spec")
            ns.SettingsUI.Show() -- Settings... pressed again
            assert.is_true(frame:IsShown(), "a press that opens a window shows it")
            assert.is_false(W.Folded(frame))
            assert.is_false(bar(frame):IsShown())
        end)

        it("a window opened by a press is never remembered folded (pick 3A)", function()
            ns.SettingsUI.Show()
            W.Fold(ns.SettingsUI.Frame(), "spec")
            assert.is_false(W.FoldRemembered(ns.SettingsUI.Frame()))
            assert.same({}, MailworthyDB.folded or {})
        end)

        it("each window says something useful folded (pick 1A)", function()
            ns.Locks.ToggleItem(2770, WowStub.link(2770, "Copper Ore"), "spec")
            ns.LocksUI.Show()
            W.Fold(_G.MailworthyLocksFrame, "spec")
            assert.same({ "Locked items", "· 1 locked" }, { W.FoldText(_G.MailworthyLocksFrame) })
            ns.Locks.ToggleItem(2589, WowStub.link(2589, "Linen Cloth"), "spec")
            assert.equal("· 2 locked", line(_G.MailworthyLocksFrame), "the line follows what a scan reads")
            ns.PinsUI.Show()
            W.Fold(_G.MailworthyPinsFrame, "spec")
            assert.equal("· 0 pinned", line(_G.MailworthyPinsFrame))
            ns.SetupUI.Show()
            W.Fold(ns.SetupUI.Frame(), "spec")
            assert.equal("· step 1 of 4", line(ns.SetupUI.Frame()))
            assert.equal("step 3 of 4", ns.SetupUI.FoldLine("routing"))
            assert.equal("done", ns.SetupUI.FoldLine("done"))
            ns.RoutesUI.Show()
            W.Fold(ns.RoutesUI.Frame(), "spec")
            assert.same({ "Mail routing", "" }, { W.FoldText(ns.RoutesUI.Frame()) }, "no line: the title alone")
            assert.equal("", W.FoldLine(nil))
            assert.equal("· 3 stacks", W.FoldLine("3 stacks"))
        end)

        it("/mw report says what is folded and what is remembered", function()
            assert.truthy(ns.Report.Build():find("window fold: on; folded now: none; remembered folded: none", 1, true))
            ns.SettingsUI.Show()
            W.Fold(ns.SettingsUI.Frame(), "spec")
            assert.truthy(ns.Report.Build():find("folded now: MailworthySettingsFrame;", 1, true), ns.Report.Build())
        end)

        it("/mw feature windowFold off: no '-', no bar, nothing folds, Setup keeps its place", function()
            local ns2 = loadAddon()
            MailworthyDB.features = { windowFold = false }
            ns2.Fire("PLAYER_LOGIN")
            local frame = ns2.SettingsUI.Frame()
            assert.is_false(ns2.Widgets.CanFold(frame))
            ns2.SettingsUI.Show()
            assert.is_false(ns2.Widgets.Fold(frame, "spec"))
            assert.is_true(frame:IsShown())
            assert.equal(-40, ns2.Widgets.TitleRight(frame))
            assert.equal(-68, W.TitleRight(ns.SettingsUI.Frame()), "with the fold: Setup sits left of the '-'")
            assert.is_false(ns2.PadKey.KeyOn("settings", "PADRSTICK"), "no fold: R3 stays the game's")
            assert.is_nil(ns2.Widgets.Legend(nil, ns2.Widgets.CanFold(frame)):find("fold", 1, true))
        end)
    end)

    describe("the vendor dock (remembered: pick 3A)", function()
        local dock
        local function merchant()
            MerchantFrame:Show()
            ns.Fire("MERCHANT_SHOW")
        end
        local function leave()
            MerchantFrame:Hide()
            ns.Fire("MERCHANT_CLOSED")
        end
        before_each(function() dock = ns.Vendor.Frame() end)

        it("folded: one bar docked where the dock was, nothing can be sold from it, the line follows the bags", function()
            merchant()
            assert.is_true(dock:IsShown())
            _G.MailworthyVendorFrameFold:Click()
            assert.is_false(dock:IsShown())
            assert.same({ "Mailworthy: vendor", "· 3 stacks · 3s 63c" }, { W.FoldText(dock) })
            assert.equal(dock, rawget(bar(dock), "points").TOPLEFT[2], "anchored to the dock, which is anchored to the merchant")
            assert.is_false(_G.MailworthyVendorSell:IsVisible(), "Vendor all isn't on screen")
            assert.equal("Mailworthy: sell V (3)", _G.MailworthyVendorButton:GetText(), "the merchant button still counts")
            ns.Locks.ToggleItem(4865, WowStub.link(4865, "Ruined Pelt"), "spec")
            ns.Fire("BAG_UPDATE_DELAYED")
            assert.equal("· 2 stacks · 3s 51c", line(dock))
            WowStub.runTimers()
            assert.same({}, WowStub.state.sold or {}, "folding sells nothing")
            assert.equal("3 stacks · 3s 63c", ns.Vendor.FoldLine(3, 363))
            assert.equal("nothing to sell", ns.Vendor.FoldLine(0, 0))
        end)

        it("closes with the merchant and comes back folded at the next one, until it is opened again", function()
            merchant()
            W.Fold(dock, "spec")
            assert.is_true(MailworthyDB.folded.MailworthyVendorFrame, "saved for the account")
            leave()
            assert.is_false(bar(dock):IsShown(), "the bar goes with the merchant, as the dock does")
            assert.is_false(W.Folded(dock))
            merchant()
            assert.is_false(dock:IsShown(), "left folded: it comes up folded")
            assert.is_true(W.Folded(dock))
            assert.is_true(bar(dock):IsShown())
            assert.equal("· 3 stacks · 3s 63c", line(dock))
            _G.MailworthyVendorButton:Click() -- the merchant button (Triangle calls the same Toggle)
            assert.is_true(dock:IsShown(), "opened, not closed")
            assert.is_false(W.Folded(dock))
            assert.equal("Vendor all (3) for 3s 63c", _G.MailworthyVendorSell:GetText(), "with its list")
            assert.is_nil(MailworthyDB.folded.MailworthyVendorFrame, "opened again: no longer remembered")
            leave()
            merchant()
            assert.is_true(dock:IsShown(), "and the next merchant brings it up open")
        end)

        it("closed by its bar's X while folded: still remembered folded for the next merchant", function()
            merchant()
            W.Fold(dock, "spec")
            _G.MailworthyVendorFrameFoldedClose:Click()
            assert.is_false(bar(dock):IsShown())
            leave()
            merchant()
            assert.is_true(W.Folded(dock), "until you open it again")
            assert.is_false(dock:IsShown())
        end)

        it("a merchant window that comes up after the event: the folded bar waits for it and is docked", function()
            merchant()
            W.Fold(dock, "spec")
            leave()
            local function measured(widget, right, width, left)
                rawset(widget, "GetRight", function() return right end)
                rawset(widget, "GetWidth", function() return width end)
                rawset(widget, "GetEffectiveScale", function() return 1 end)
                rawset(widget, "GetLeft", function() return left end)
            end
            measured(UIParent, 1920, 1920, 0)
            measured(MerchantFrame, 352, 336, 16)
            measured(dock, nil, 580, nil)
            ns.Fire("MERCHANT_SHOW")
            assert.is_false(W.Folded(dock), "no window to dock to yet")
            MerchantFrame:Show()
            WowStub.runTimers(0)
            assert.is_true(W.Folded(dock))
            assert.is_false(dock:IsShown())
            assert.same({ "TOPLEFT", MerchantFrame, "TOPRIGHT", ns.Vendor.GAP, 0 }, rawget(dock, "points").TOPLEFT)
            for _, widget in ipairs({ UIParent, MerchantFrame }) do
                for _, key in ipairs({ "GetRight", "GetWidth", "GetEffectiveScale", "GetLeft" }) do rawset(widget, key, nil) end
            end
        end)

        it("no fold while Vendor all is selling: the '-' is off and the run goes on as listed", function()
            merchant()
            _G.MailworthyVendorSell:Click()
            assert.is_true(ns.Vendor.Busy())
            assert.is_false(_G.MailworthyVendorFrameFold:IsEnabled())
            assert.is_false(W.Fold(dock, "spec"))
            _G.MailworthyVendorFrameFold:Click()
            assert.is_true(dock:IsShown())
            WowStub.runTimers()
            assert.equal(3, #WowStub.state.sold)
            assert.is_true(_G.MailworthyVendorFrameFold:IsEnabled(), "on again after the run")
        end)
    end)

    describe("the bank dock (remembered: pick 3A)", function()
        local dock
        local function bank()
            BankFrame:Show()
            WowStub.state.bankOpen = true
            ns.Fire("BANKFRAME_OPENED")
        end
        local function leave()
            BankFrame:Hide()
            WowStub.state.bankOpen = false
            ns.Fire("BANKFRAME_CLOSED")
        end
        before_each(function()
            dock = ns.BankDock.Frame()
            ns.Pins.Set(2770, WowStub.link(2770, "Copper Ore"), ns.Pins.BANK, "spec")
            ns.Pins.SetMode("here", "spec")
        end)
        after_each(function() BankFrame:Hide() end)

        it("folds, closes with the bank, comes back folded, and the bank button opens it as it was", function()
            bank()
            assert.is_true(dock:IsShown(), ns.BankDock.StatusText())
            _G.MailworthyBankDockFold:Click()
            assert.same({ "Mailworthy: bank", "· 1 stack to bank here" }, { W.FoldText(dock) })
            assert.is_false(_G.MailworthyBankDeposit:IsVisible(), "Deposit all isn't on screen")
            leave()
            assert.is_false(bar(dock):IsShown())
            bank()
            assert.is_true(W.Folded(dock))
            assert.is_false(dock:IsShown())
            WowStub.runTimers()
            assert.same({}, WowStub.state.banked or {}, "nothing is deposited folded")
            _G.MailworthyBankButton:Click()
            assert.is_true(dock:IsShown())
            assert.equal("Deposit all (1 stack)", _G.MailworthyBankDeposit:GetText())
            assert.equal("nothing to bank here", ns.BankDock.FoldLine(0))
            assert.equal(-68, rawget(_G.MailworthyBankSetup, "point")[2], "Setup moved left of the '-'")
        end)
    end)

    describe("the mail window (remembered: pick 3A)", function()
        local window
        local function mailbox()
            MailFrame:Show()
            SendMailFrame:Show()
            ns.Fire("MAIL_SHOW")
        end
        before_each(function() window = ns.MailWindow.Frame() end)

        it("folded: its title and one line, no Send on screen; the Mailworthy button opens it as it was", function()
            mailbox()
            ns.MailWindow.Show("send")
            _G.MailworthyMailWindowFold:Click()
            assert.is_false(window:IsShown())
            assert.same({ "Mailworthy", "· 1 item · 1 mail · to Roknua" }, { W.FoldText(window) })
            assert.equal(SendMailFrame, bar(window):GetParent(), "on the Send tab, like the window: it goes with the tab")
            assert.is_false(_G.MailworthyMailSend:IsVisible(), "Send isn't on screen: nothing is sent from a folded window")
            assert.same({}, WowStub.state.sent or {})
            ns.MailWindow.Toggle("send")
            assert.is_true(window:IsVisible(), "opened, not closed")
            assert.is_false(W.Folded(window))
            assert.equal("Send to Roknua", _G.MailworthyMailSend:GetText())
            assert.equal("nothing to mail", ns.MailWindow.FoldLine(0, 0, "Send"))
            assert.equal("20 items · 4 mails · to Rok +3", ns.MailWindow.FoldLine(20, 4, "Send to Rok +3"))
            assert.equal(-68, rawget(_G.MailworthyMailSetup, "point")[2], "Setup moved left of the '-'")
        end)

        it("left folded, it comes up folded at the next mailbox instead of opening", function()
            mailbox()
            ns.MailWindow.AutoOpen()
            assert.is_true(window:IsVisible(), "opened by itself")
            W.Fold(window, "spec")
            MailFrame:Hide()
            SendMailFrame:Hide()
            ns.Fire("MAIL_CLOSED")
            ns.MailWindow.AutoOpen()
            mailbox()
            ns.MailWindow.AutoOpen()
            assert.is_false(window:IsShown(), "remembered folded")
            assert.is_true(W.Folded(window))
            assert.is_true(bar(window):IsVisible())
            W.Unfold(window, "spec")
            assert.is_true(window:IsVisible())
            assert.is_nil(MailworthyDB.folded.MailworthyMailWindow)
        end)

        it("no fold while a Send is going", function()
            mailbox()
            ns.MailWindow.Show("send")
            _G.MailworthyMailSend:Click()
            assert.is_true(ns.Mailer.Busy())
            assert.is_false(W.Fold(window, "spec"))
            assert.is_true(window:IsShown(), "Stop stays on screen")
            ns.Mailer.Stop("spec")
        end)
    end)

    -- Codex review of the fold, 2026-12-03: four findings, each real.
    describe("Codex review", function()
        local BAR = 2840
        local function blacksmith()
            WowStub.state.professions = { { index = 1, name = "Blacksmithing", rank = 50, maxRank = 150, skillLine = 164 } }
            put(0, 5, WowStub.item(BAR, "Copper Bar", { count = 10, sell = 10, class = 7, subclass = 7 }), 900)
        end
        local function bank()
            BankFrame:Show()
            WowStub.state.bankOpen = true
            ns.Fire("BANKFRAME_OPENED")
        end
        after_each(function()
            BankFrame:Hide()
            WowStub.state.bankOpen = false
        end)

        it("1: a folded dock sells and banks nothing, whatever presses its buttons or calls its run", function()
            MerchantFrame:Show()
            ns.Fire("MERCHANT_SHOW")
            local stacks = ns.Vendor.Stacks()
            assert.equal(3, #stacks)
            W.Fold(ns.Vendor.Frame(), "spec")
            _G.MailworthyVendorSell:Click()
            assert.is_false(ns.Vendor.Sell(stacks))
            WowStub.runTimers()
            assert.same({}, WowStub.state.sold or {}, "sold from a folded dock")
            assert.is_false(ns.Vendor.Busy())
            MerchantFrame:Hide()
            ns.Fire("MERCHANT_CLOSED")
            blacksmith()
            bank()
            local dock = ns.BankDock.Frame()
            assert.is_true(dock:IsShown())
            local here = ns.BankDock.Stacks(ns.BankDock.Listed().here)
            assert.is_true(#here > 0)
            W.Fold(dock, "spec")
            _G.MailworthyBankDeposit:Click()
            assert.is_false(ns.BankDock.Deposit(here))
            WowStub.runTimers()
            assert.same({}, WowStub.state.banked or {}, "banked from a folded dock")
            assert.same({}, WowStub.state.used or {}, "and no item was used")
            W.Unfold(dock, "spec")
            _G.MailworthyBankDeposit:Click()
            WowStub.runTimers()
            assert.is_true(#WowStub.state.banked > 0, "opened again, Deposit all works as before")
        end)

        it("2: a fold keeps the mail window's flip line (Undo); closing it folded, or the mailbox closing, drops it", function()
            blacksmith()
            MailFrame:Show()
            SendMailFrame:Show()
            ns.Fire("MAIL_SHOW")
            ns.MailWindow.Show("send")
            local window = ns.MailWindow.Frame()
            ns.MailWindow.PickFor(BAR, ns.Routes.ALT):Click()
            assert.truthy(ns.MailWindow.Flip(), "a row flipped to Alt: its line, with Undo")
            W.Fold(window, "spec")
            assert.truthy(ns.MailWindow.Flip(), "folded: kept")
            W.Unfold(window, "spec")
            assert.truthy(ns.MailWindow.Flip(), "opened again as it was")
            assert.is_true(_G.MailworthyMailFlipUndo:IsShown())
            W.Fold(window, "spec")
            _G.MailworthyMailWindowFoldedClose:Click()
            assert.is_nil(ns.MailWindow.Flip(), "closed while folded: gone, as when it closes unfolded")
            ns.MailWindow.Show("send")
            ns.MailWindow.PickFor(BAR, ns.Routes.MINE):Click()
            assert.truthy(ns.MailWindow.Flip())
            W.Fold(window, "spec")
            MailFrame:Hide()
            SendMailFrame:Hide()
            ns.Fire("MAIL_CLOSED")
            assert.is_nil(ns.MailWindow.Flip(), "the mailbox closed on a folded window: gone")
        end)

        it("4: a folded bank dock keeps its flip line through a fold, not through the bank closing", function()
            blacksmith()
            bank()
            local dock = ns.BankDock.Frame()
            ns.BankDock.RowFor(BAR, "alt"):Click()
            assert.is_true(_G.MailworthyBankFlipUndo:IsShown(), "the line after a flip")
            W.Fold(dock, "spec")
            W.Unfold(dock, "spec")
            assert.is_true(_G.MailworthyBankFlipUndo:IsShown(), "a fold keeps it")
            W.Fold(dock, "spec")
            BankFrame:Hide()
            WowStub.state.bankOpen = false
            ns.Fire("BANKFRAME_CLOSED")
            bank()
            assert.is_true(W.Folded(dock), "it comes back folded")
            _G.MailworthyBankButton:Click()
            assert.is_true(dock:IsShown())
            assert.is_false(_G.MailworthyBankFlipUndo:IsShown(), "the last visit's Undo is not offered")
        end)

        it("a folded mail window's line is a bag scan: not run while its bar is off screen, drawn again when it shows", function()
            MailFrame:Show()
            SendMailFrame:Show()
            ns.Fire("MAIL_SHOW")
            ns.MailWindow.Show("send")
            local window = ns.MailWindow.Frame()
            W.Fold(window, "spec")
            assert.equal("· 1 item · 1 mail · to Roknua", line(window))
            SendMailFrame:Hide() -- away from the mailbox: the bar went with its tab
            MailFrame:Hide()
            local scans, evaluate = 0, ns.Bags.Evaluate
            ns.Bags.Evaluate = function(...)
                scans = scans + 1
                return evaluate(...)
            end
            put(0, 6, WowStub.item(2771, "Tin Ore", { count = 20, sell = 25, class = 7, subclass = 7 }), 400)
            for _ = 1, 5 do ns.Fire("BAG_UPDATE_DELAYED") end
            ns.Bags.Evaluate = evaluate
            assert.equal("· 1 item · 1 mail · to Roknua", line(window), "not redrawn off screen")
            MailFrame:Show()
            SendMailFrame:Show()
            bar(window).scripts.OnShow(bar(window)) -- the game runs it when the tab shows the bar again
            assert.equal("· 2 items · 1 mail · to Roknua", line(window))
            assert.is_true(scans <= 5, "the mail window's line was scanned for at every bag update: " .. scans)
        end)
    end)

    describe("the controller (pick 4A)", function()
        local watcher
        local function tick() watcher.scripts.OnUpdate(watcher, 0.2) end
        before_each(function()
            ns = loadAddon()
            WowStub.state.gamepadUI = true
            ns.Fire("PLAYER_LOGIN")
            W = ns.Widgets
            ns.Config.SetBankAlt(BANK_ALT)
            watcher = _G.MailworthyPadWatcher
        end)

        it("R3 folds the window the highlight is in; folded, the controller is the game's again", function()
            ns.SettingsUI.Show()
            tick()
            local b = WowStub.state.bindings
            assert.equal(click("MailworthyPadFold"), b.PADRSTICK)
            assert.equal(click("MailworthyPadUp"), b.PADDUP)
            assert.truthy(ns.Widgets.Legend(nil, true):find(" fold", 1, true), "the legend says so")
            WowStub.state.now = WowStub.state.now + 1
            _G.MailworthyPadFold:Click()
            assert.is_true(W.Folded(ns.SettingsUI.Frame()))
            assert.is_nil(ns.PadKey.Wanted(), "no window of ours is open")
            tick()
            assert.is_nil(b.PADDUP, "the D-pad is the game's")
            assert.is_nil(b.PADRSTICK)
            assert.is_nil(ns.Nav.Root())
        end)

        it("at the mailbox: R3 folds the mail window, Triangle opens it again", function()
            MailFrame:Show()
            SendMailFrame:Show()
            WowStub.state.activeFrame = MailFrame
            tick()
            _G.MailworthyPadTriangle:Click()
            tick()
            local b = WowStub.state.bindings
            assert.equal(click("MailworthyPadFold"), b.PADRSTICK)
            WowStub.state.now = WowStub.state.now + 1
            _G.MailworthyPadFold:Click()
            assert.is_true(W.Folded(ns.MailWindow.Frame()))
            tick()
            assert.equal(click("MailworthyPadTriangle"), b.PAD4, "Triangle only, as with the window closed")
            assert.is_nil(b.PADDUP)
            WowStub.state.now = WowStub.state.now + 1
            _G.MailworthyPadTriangle:Click()
            assert.is_true(ns.MailWindow.Frame():IsVisible())
            assert.is_false(W.Folded(ns.MailWindow.Frame()))
        end)

        -- Codex review, 2026-12-03 (finding 3): beside a bag addon's bank window Triangle is the addon's, so
        -- nothing but the mouse opened a dock folded with R3, at every visit once remembered.
        it("no key to open it again, no fold: the bank dock beside a bag addon's bank window", function()
            WowStub.state.professions = { { index = 1, name = "Blacksmithing", rank = 50, maxRank = 150, skillLine = 164 } }
            WowStub.setBag(0, 5, WowStub.item(2840, "Copper Bar", { count = 10, sell = 10, class = 7, subclass = 7 }))
            _G.Baganator = { API = { RegisterCornerWidget = function() end } }
            local view = WowStub.newWidget("Frame", "Baganator_SingleViewBankViewFramedark")
            _G[view:GetName()] = view
            table.insert(_G.UISpecialFrames, view:GetName())
            local dock = ns.BankDock.Frame()
            local function open(game)
                if game then BankFrame:Show() else BankFrame:Hide() end
                if game then view:Hide() else view:Show() end
                WowStub.state.bankOpen = true
                ns.Fire("BANKFRAME_OPENED")
                WowStub.runTimers()
                tick()
            end
            local function close()
                BankFrame:Hide()
                view:Hide()
                WowStub.state.bankOpen = false
                ns.Fire("BANKFRAME_CLOSED")
            end
            open(false) -- Baganator's bank window
            assert.is_true(dock:IsShown())
            assert.is_false(_G.MailworthyBankDockFold:IsEnabled(), "the '-' is off there")
            WowStub.state.now = WowStub.state.now + 1
            _G.MailworthyPadFold:Click()
            assert.is_true(dock:IsShown(), "R3 folds nothing the controller couldn't open again")
            assert.is_false(W.Folded(dock))
            close()
            open(true) -- the game's own bank window: Triangle is ours there
            assert.is_true(_G.MailworthyBankDockFold:IsEnabled())
            WowStub.state.now = WowStub.state.now + 1
            _G.MailworthyPadFold:Click()
            assert.is_true(W.Folded(dock), "with a way back, it folds")
            assert.is_true(MailworthyDB.folded.MailworthyBankDock)
            close()
            open(false)
            assert.is_true(dock:IsShown(), "remembered folded, but no key would open it here: it opens")
            assert.is_false(W.Folded(dock))
            assert.is_true(MailworthyDB.folded.MailworthyBankDock, "what was left stays for where it can fold")
            close()
            open(true)
            assert.is_true(W.Folded(dock), "the game's own bank window again: folded, as left")
            WowStub.state.activeFrame = BankFrame
            tick()
            WowStub.state.now = WowStub.state.now + 1
            _G.MailworthyPadBank:Click()
            assert.is_true(dock:IsShown(), "Triangle opens it")
            close()
            WowStub.state.activeFrame = nil
            _G.Baganator, _G[view:GetName()] = nil, nil
            for i = #_G.UISpecialFrames, 1, -1 do
                if _G.UISpecialFrames[i] == view:GetName() then table.remove(_G.UISpecialFrames, i) end
            end
        end)

        it("the key has its own switch; in the bags R3 is still the pin's", function()
            assert.equal("padFold", ns.PadKey.FeatureFor("settings", "PADRSTICK"))
            assert.equal("padFold", ns.PadKey.FeatureFor("window", "PADRSTICK"))
            assert.equal("padPin", ns.PadKey.FeatureFor("bags", "PADRSTICK"))
            MailworthyDB.features.padFold = false
            ns.SettingsUI.Show()
            tick()
            assert.is_nil(WowStub.state.bindings.PADRSTICK, "switched off: Blizzard keeps R3")
            assert.equal(click("MailworthyPadUp"), WowStub.state.bindings.PADDUP)
            assert.is_nil(ns.Widgets.Legend(nil, true):find(" fold", 1, true))
        end)

        it("the highlight still starts top-left, and Up from the mail window's top row still lands on Send", function()
            MailFrame:Show()
            SendMailFrame:Show()
            WowStub.setBag(0, 1, WowStub.item(2770, "Copper Ore", { count = 20, sell = 5 }))
            WowStub.state.activeFrame = MailFrame
            tick()
            _G.MailworthyPadTriangle:Click()
            tick()
            assert.are_not.equal(_G.MailworthyMailWindowFold, ns.Nav.Current())
            for _, c in ipairs(ns.Nav.Candidates()) do assert.are_not.equal(_G.MailworthyMailWindowFold, c.button) end
        end)
    end)
end)
