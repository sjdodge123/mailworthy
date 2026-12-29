-- The Mailworthy window at the mailbox: recipient, what goes and why, what
-- stays and why (soulbound / quest items not listed), totals, Send / Settings /
-- Close; rows lock and unlock items; works with the mouse and the controller.
local loadAddon = require("spec.support.load_addon")

describe("mail window", function()
    local ns, prices

    local function text(name) return tostring(_G[name] and _G[name].text) end
    local function rowNames(prefix, n)
        local out = {}
        for i = 1, n do
            local row = _G[prefix .. i]
            if row and row:IsShown() then out[#out + 1] = row end
        end
        return out
    end

    before_each(function()
        ns = loadAddon()
        ns.Valuation.DEFAULTS.minGain = 500 -- these fixtures were built on the old 5s default (1s since 2026-11-07)
        ns.Fire("PLAYER_LOGIN")
        ns.Config.SetBankAlt("Roknua Themicrulah")
        prices = {}
        _G.Auctionator = { API = { v1 = {
            GetAuctionPriceByItemLink = function(_, l) return prices[l] end,
            GetAuctionAgeByItemLink = function() return 0 end,
        } } }
        WowStub.setBag(0, 1, WowStub.item(2770, "Copper Ore", { count = 20, sell = 5 }))
        prices[WowStub.link(2770, "Copper Ore")] = 174
        WowStub.setBag(0, 2, WowStub.item(2589, "Linen Cloth", { count = 20, sell = 10 }))
        prices[WowStub.link(2589, "Linen Cloth")] = 40
        WowStub.setBag(0, 3, WowStub.item(6948, "Hearthstone", { bound = true, sell = 0 }))
        MailFrame:Show()
        SendMailFrame:Show()
    end)
    after_each(function()
        _G.Auctionator = nil
        assert.equal(0, WowStub.focusCalls)
    end)

    it("shows the recipient, what goes and why, what stays and why, and the total", function()
        _G.MailworthyMailButton:Click()
        assert.is_true(ns.MailWindow.Frame():IsShown())
        local result = ns.MailWindow.Result()
        assert.equal(1, #result.mail)
        assert.equal(1, #result.keep, "the Hearthstone isn't listed: it can never be mailed")
        assert.equal(1, #rowNames("MailworthyMailRow", ns.MailWindow.MAIL_ROWS))
        assert.equal(1, #rowNames("MailworthyStayRow", ns.MailWindow.STAY_ROWS))
        assert.equal("Send to Roknua", text("MailworthyMailSend"))
    end)

    -- operator, 2026-11-30: "the current price is 29s, it might be worth the risk to ah it" (Valuation.LongShot).
    it("a long shot's row says so: its chip, \"up to\" on its gain, both prices in its tooltip", function()
        local UI = ns.MailWindow
        local shot = { unit = 2900, last = 2900, chance = 0.0804, gain = 2331, cost = 174, median = 300, days = 3 }
        local r = { action = "mail", route = "ah", scans = 3, longShot = shot }
        assert.equal("AH long shot", UI.ChipFor(r)[1])
        assert.equal("|cffaaaaaaup to|r +23s 31c", UI.GainText(r))
        assert.equal("+1s", UI.GainText({ action = "mail", route = "ah", gain = 100 }))
        assert.equal("", UI.GainText({ action = "mail", route = "noprice" }))
        assert.equal("BA pinned", UI.ChipFor({ action = "mail", route = "bank", pinned = true, longShot = shot })[1])
        local where = UI.TooltipLines({ result = r }, false, false, "Roknua Themicrulah")
        assert.equal("Mailing to Roknua. A long shot, about 8% to sell: 29s each at the last scan, 3s at the 3-day median."
            .. " If it doesn't sell, the listing costs 1s 74c.", where)
        -- few listed: the chance and the gain are for a lower price than the last scan's, and the line says which
        local thin = { action = "mail", route = "ah", scans = 3, longShot = { unit = 9327, last = 290000, chance = 0.0448,
            gain = 8580, cost = 174, median = 300, days = 3, listed = 1 } }
        assert.equal("Mailing to Roknua. A long shot, about 4% to sell: 29g each at the last scan (1 listed: counted at"
            .. " 93s 27c), 3s at the 3-day median. If it doesn't sell, the listing costs 1s 74c.",
            (UI.TooltipLines({ result = thin }, false, false, "Roknua Themicrulah")))
        -- lowered by TradeSkillMaster's market value, not by a median: the line names that
        local byTSM = { action = "mail", route = "ah", scans = 1, tsmCap = { market = 300, was = 2900 }, longShot = shot }
        assert.truthy((UI.TooltipLines({ result = byTSM }, false, false, "Roknua Themicrulah"))
            :find("29s each at the last scan, 3s at TradeSkillMaster's market value.", 1, true))
        -- on the row: Linen at 6s today over a 30c median
        local rows = { { rawDay = 9, maxSeen = 600 }, { rawDay = 8, maxSeen = 30 }, { rawDay = 7, maxSeen = 28 } }
        _G.Auctionator.Database = { GetPriceHistory = function(_, key) return key == "2589" and rows or nil end }
        _G.Auctionator.Utilities = { BasicDBKeyFromLink = function(l) return l:match("item:(%d+)") end }
        prices[WowStub.link(2589, "Linen Cloth")] = 600
        _G.MailworthyMailButton:Click()
        assert.truthy(UI.RowFor(2589), "listed under Mailing")
        assert.equal(2, #rowNames("MailworthyMailRow", UI.MAIL_ROWS))
        assert.truthy(UI.Texts().total:find("1 long shot (up to +1g 11s 70c)", 1, true), UI.Texts().total)
    end)

    -- operator, 2026-11-30: "id like an open bags button on this screen".
    describe("the Bags button", function()
        local toggled
        before_each(function()
            toggled = 0
            _G.ToggleAllBags = function() toggled = toggled + 1 end
        end)
        after_each(function()
            _G.ToggleAllBags = nil
            WowStub.state.gamepadUI = false
        end)

        it("opens or closes the bags with the game's own ToggleAllBags, once a press", function()
            _G.MailworthyMailButton:Click()
            assert.is_true(_G.MailworthyMailBags:IsShown())
            assert.equal("Bags", text("MailworthyMailBags"))
            _G.MailworthyMailBags:Click()
            assert.equal(1, toggled)
            _G.MailworthyMailBags:Click()
            assert.equal(2, toggled, "pressed again: the game closes them")
            assert.is_true(ns.MailWindow.Frame():IsShown(), "the window stays")
        end)

        it("an error in the game's call is logged, never raised", function()
            _G.ToggleAllBags = function() error("boom") end
            _G.MailworthyMailButton:Click()
            assert.has_no.errors(function() _G.MailworthyMailBags:Click() end)
            assert.is_false(ns.MailWindow.ToggleBags())
        end)

        -- AGENTS: never write into Blizzard's controller UI. With it on, ToggleAllBags shows the combined
        -- bag, whose OnShow runs SmartNavigation:RefreshButtonGroups: never from addon code.
        it("with the controller UI on: no button, and the game's bags are never called", function()
            WowStub.state.gamepadUI = true
            _G.MailworthyMailButton:Click()
            assert.is_false(_G.MailworthyMailBags:IsShown())
            assert.is_false(ns.MailWindow.ToggleBags())
            _G.MailworthyMailBags:Click()
            assert.equal(0, toggled)
        end)

        -- Codex review, 2026-11-30: opened with the mouse, then a controller picked up: the button stayed,
        -- an inert D-pad stop, until the next redraw (and stayed hidden the other way round).
        it("follows a switch between mouse and controller while the window is open", function()
            _G.MailworthyMailButton:Click()
            assert.is_true(_G.MailworthyMailBags:IsShown())
            WowStub.state.gamepadUI = true
            ns.Fire("INPUT_DEVICE_INTERFACE_TRANSITION")
            assert.is_false(_G.MailworthyMailBags:IsShown(), "the controller UI: gone at once")
            for _, b in ipairs(ns.Nav.Candidates()) do
                assert.are_not.equal(_G.MailworthyMailBags, b, "and no D-pad stop")
            end
            WowStub.state.gamepadUI = false
            ns.Fire("INPUT_DEVICE_INTERFACE_TRANSITION")
            assert.is_true(_G.MailworthyMailBags:IsShown(), "back to the mouse: there again")
        end)

        it("the switch bagsButton off, or a client without ToggleAllBags: no button", function()
            ns.HandleSlash("feature bagsButton off")
            _G.MailworthyMailButton:Click()
            assert.is_false(_G.MailworthyMailBags:IsShown())
            assert.is_false(ns.MailWindow.ToggleBags())
            assert.equal(0, toggled)
            ns.HandleSlash("feature bagsButton on")
            _G.ToggleAllBags = nil
            ns.MailWindow.Refresh()
            assert.is_false(_G.MailworthyMailBags:IsShown())
            assert.is_false(ns.MailWindow.ToggleBags())
        end)
    end)

    -- operator, 2026-11-30: "i dont like the ... collapsing labels. just make the window wider".
    describe("room for its labels", function()
        local function measure(widget, perChar) -- a client that measures text: `perChar` px a character
            rawset(widget, "GetFontString", function()
                return { GetUnboundedStringWidth = function() return #tostring(widget.text) * perChar end,
                    SetWidth = function() end }
            end)
        end
        local function widthOf(widget) return rawget(widget, "w") end

        it("a row's switch segments are as wide as their labels, side by side, never over one another", function()
            WowStub.setBag(0, 4, WowStub.item(2840, "Copper Bar", { count = 10, sell = 10, class = 7, subclass = 7 }))
            prices[WowStub.link(2840, "Copper Bar")] = 900
            ns.Routes.Add("Bob Surname", 164, { cap = 100000 })
            for i = 1, ns.MailWindow.MAIL_ROWS do
                for j = 1, ns.MailWindow.SEGMENTS do
                    measure(_G["MailworthyMailPick" .. i .. (j > 1 and ("S" .. j) or "")], 12)
                end
            end
            _G.MailworthyMailButton:Click()
            local key
            for _, item in ipairs(ns.MailWindow.Result().mail) do
                if item.itemID == 2840 then key = item.choices[1].key end
            end
            local me, friend = ns.MailWindow.PickFor(2840, ns.Routes.MINE), ns.MailWindow.PickFor(2840, key)
            assert.are_not.equal(me, friend)
            assert.truthy(me)
            assert.truthy(friend)
            local row = ns.MailWindow.RowFor(2840)
            local function left(seg)
                local p = rawget(seg, "points").LEFT
                assert.equal(row, p[2])
                return p[4]
            end
            for _, seg in ipairs({ me, friend }) do
                assert.equal(#seg:GetText() * 12 + ns.Widgets.PAD, widthOf(seg), seg:GetText() .. " fits its button")
            end
            assert.equal(left(me) + widthOf(me), left(friend), "the next segment starts where the one before ends")
        end)

        -- Codex review, 2026-11-30: a four-segment switch and "PB back to <a long name>" took more than the
        -- name had; the name stopped at its least, the chip went on moving left, over the name and the icon.
        it("a wide switch and a long chip never push the chip over the item's name", function()
            local UI = ns.MailWindow
            assert.same({ 100, 240 }, { UI.ChipRoom(60, 0) }, "a short chip: its default, the name whole")
            assert.same({ 140, 200 }, { UI.ChipRoom(140, 0) }, "a long chip takes its room from the name")
            assert.same({ 140, 150 }, { UI.ChipRoom(140, 50) }, "after the switch took its share")
            local chip, name = UI.ChipRoom(400, 120)
            assert.equal(60, name, "the name keeps its least")
            assert.equal(160, chip, "the chip grows only by what was left")
            assert.same({ 100, 60 }, { UI.ChipRoom(400, 180) }, "nothing left: the chip at its default")
            -- On the row (the stub can't measure a chip: its default): the switch never starts before them.
            WowStub.setBag(0, 4, WowStub.item(2840, "Copper Bar", { count = 10, sell = 10, class = 7, subclass = 7 }))
            prices[WowStub.link(2840, "Copper Bar")] = 900
            ns.Routes.Add("Bob Surname", 164, { cap = 100000 })
            for i = 1, UI.MAIL_ROWS do
                for j = 1, UI.SEGMENTS do
                    measure(_G["MailworthyMailPick" .. i .. (j > 1 and ("S" .. j) or "")], 12)
                end
            end
            _G.MailworthyMailButton:Click()
            assert.truthy(UI.RowFor(2840))
            local left = rawget(UI.PickFor(2840, ns.Routes.MINE), "points").LEFT[4]
            assert.is_true(left >= 40 + 60 + 10 + 100 + 10, "the switch starts after the icon, the name, the chip and their gaps")
        end)

        -- UX review, 2026-11-30: the hint gave way to the pager at 520 wide, so it vanished on long lists.
        it("the Mailing hint stays when the list has more than a page", function()
            for i = 1, 12 do
                WowStub.setBag(1, i, WowStub.item(4000 + i, "Thing " .. i, { count = 5, sell = 5 }))
                prices[WowStub.link(4000 + i, "Thing " .. i)] = 500
            end
            WowStub.state.numSlots[1] = 12
            _G.MailworthyMailButton:Click()
            assert.is_true(_G.MailworthyMailPage:IsShown(), "two pages")
            assert.is_true(ns.MailWindow.HintShown())
        end)

        -- Codex review, 2026-11-30: with unpriced items and a long shot the total is wider than the window.
        -- It wraps, and the note and the buttons move down by the line it took; it is never cut.
        it("a total on two lines pushes the note and the buttons down", function()
            _G.MailworthyMailButton:Click()
            local function sendY() return rawget(_G.MailworthyMailSend, "points").TOPLEFT[5] end
            local one = sendY()
            local frame = ns.MailWindow.Frame()
            local height = rawget(frame, "h")
            assert.equal(0, ns.MailWindow.shared.TotalExtra(), "the stub can't measure: one line")
            -- a client that measures: two lines of the large font
            local shared = ns.MailWindow.shared
            rawset(shared.totalLine, "GetStringHeight", function() return 38 end)
            ns.MailWindow.Refresh()
            assert.equal(18, shared.TotalExtra())
            assert.equal(one - 18, sendY())
            assert.equal(height + 18, rawget(frame, "h"))
            rawset(shared.totalLine, "GetStringHeight", nil)
        end)

        it("the window is 640 wide and its buttons sit inside it", function()
            _G.ToggleAllBags = function() end
            _G.MailworthyMailButton:Click()
            assert.equal(640, widthOf(ns.MailWindow.Frame()))
            local right = 0
            for _, name in ipairs({ "MailworthyMailSend", "MailworthyMailSettings", "MailworthyMailReturn", "MailworthyMailBags" }) do
                local b = _G[name]
                local x = rawget(b, "points").TOPLEFT[4]
                assert.is_true(x >= right, name .. " starts after the button before it")
                right = x + widthOf(b)
            end
            assert.is_true(right <= 640 - 16, "the last one ends inside the border")
            _G.ToggleAllBags = nil
        end)
    end)

    -- UX pass, 2026-11-15 (operator: "many people only use this addon just to mail stuff to one bank alt
    -- and nothing else"): no friend, guild or return controls for a player who has none of them.
    it("a bank-alt-only player sees no pick buttons, bindings block or Return to sender", function()
        _G.MailworthyMailButton:Click()
        for i = 1, ns.MailWindow.MAIL_ROWS do
            assert.is_false(_G["MailworthyMailPick" .. i]:IsShown(), "pick button on Mailing row " .. i)
        end
        for i = 1, ns.MailWindow.STAY_ROWS do
            assert.is_false(_G["MailworthyStayPick" .. i]:IsShown(), "pick button on Staying row " .. i)
        end
        assert.is_false(_G.MailworthyMailFriends:IsShown(), "no bindings block")
        assert.is_false(_G.MailworthyMailReturn:IsShown(), "nothing in the bags was mailed here by another player")
        assert.equal("Send to Roknua", text("MailworthyMailSend"))
    end)

    it("Skip once beside the bank alt: its items move to Staying, Send has nothing for it, Undo puts them back", function()
        -- operator, 2026-11-08: "Players should be able to click skip once for their bank alt sends too"
        _G.MailworthyMailButton:Click()
        local skip = _G.MailworthyMailSkipBankAlt
        assert.is_true(skip:IsShown())
        assert.equal("Skip once", text("MailworthyMailSkipBankAlt"))
        skip:Click()
        local result = ns.MailWindow.Result()
        assert.equal(0, #result.mail)
        assert.equal("bank alt skipped", result.keep[1].result.held, "the auction item tops Staying")
        assert.equal("|cffffd100To:|r Roknua Themicrulah", ns.MailWindow.Texts().to[1])
        assert.equal("Undo skip", text("MailworthyMailSkipBankAlt"))
        assert.equal("Nothing to send", text("MailworthyMailSend"), "nothing goes to the bank alt")
        assert.is_false(_G.MailworthyMailSend:IsEnabled())
        skip:Click()
        assert.equal(1, #ns.MailWindow.Result().mail)
        assert.equal("Skip once", text("MailworthyMailSkipBankAlt"))
    end)

    it("the recipient lines: the skipped bank alt stays first, so Undo skip sits beside it", function()
        local R = ns.MailWindow.Recipients
        local friendOnly = { recipients = { "Bob Surname" }, byRecipient = { ["Bob Surname"] = { mails = 1, what = {} } } }
        local lines = R(friendOnly, "Roknua Themicrulah", false, true)
        assert.equal(2, #lines)
        assert.same({ name = "Roknua Themicrulah", note = "your bank alt · skipped this time", bank = true }, lines[1])
        assert.equal("Bob Surname", lines[2].name)
        lines = R(friendOnly, "Roknua Themicrulah", false, false)
        assert.equal("Bob Surname", lines[1].name, "not skipped and nothing for it: the friend alone")
        lines = R({ recipients = {} }, nil, false, false)
        assert.truthy(lines[1].name:find("No bank alt", 1, true))
        assert.equal("optional", lines[1].note)
    end)

    it("formats item names and reasons for people", function()
        assert.equal("|cffffffffCopper Ore|r |cffaaaaaax20|r", ns.MailWindow.ItemText(WowStub.link(2770, "Copper Ore"), 20))
        -- The client names the colour instead of spelling it (seen in game 2026-12-26: "[Bolt of Woolen Cloth]").
        assert.equal("|cnIQ1:Copper Ore|r |cffaaaaaax20|r",
            ns.MailWindow.ItemText("|cnIQ1:|Hitem:2770::::::::20:::::|h[Copper Ore]|h|r", 20))
        assert.equal("sells better at a vendor", ns.MailWindow.StayReason({ kind = "notWorth", reason = "not worth it", gain = -10 }))
        assert.equal("only 4s 10c more than a vendor (needs 5s)",
            ns.MailWindow.StayReason({ kind = "notWorth", reason = "not worth it", gain = 410, threshold = 500 }))
        assert.equal("no auction price yet", ns.MailWindow.StayReason({ kind = "noPrice", reason = "no price" }))
        assert.equal("the price lookup failed", ns.MailWindow.StayReason({ kind = "noPrice", reason = "no price", failed = true }))
        assert.equal("profession tool", ns.MailWindow.StayReason({ kind = "tool", reason = "profession tool" }))
        -- Kept for this character's own crafting: bank it (operator, 2026-11-11).
        local craft = { action = "keep", reason = "your Tailoring needs it", neededBy = "Tailoring" }
        assert.equal("bank it: your Tailoring needs it", ns.MailWindow.StayReason(craft))
        assert.equal("BH: bank it here: your Tailoring needs it.", (ns.MailWindow.TooltipLines({ result = craft }, true)))
        -- The Staying row: BH items read in BH's colour with its letters, like the bag tag (Palette).
        assert.equal(ns.Palette.Hex(ns.Palette.BH.fg) .. "BH bank it: your Tailoring needs it|r", ns.MailWindow.StayText(craft))
        assert.equal("It stays: profession tool.",
            (ns.MailWindow.TooltipLines({ result = { action = "keep", kind = "tool", reason = "profession tool" } }, true)))
    end)

    it("the total counts what goes with no price yet, and says what goes without a price source (Codex review)", function()
        local S = { cut = 0.05, duration = 3 }
        local line, note = ns.MailWindow.TotalText({ priced = true, settings = S,
            totals = { gain = 902, unpriced = 2, postage = 90, items = 3 } })
        assert.equal("+9s 2c more than vendoring, 2 with no price yet", line)
        assert.equal("after the 5% AH cut, 24h deposits and 90c postage", note)
        line = ns.MailWindow.TotalText({ priced = true, settings = S, totals = { gain = 902, unpriced = 0, postage = 0 } })
        assert.equal("+9s 2c more than vendoring", line)
        -- long shots (Valuation.LongShot) are beside the gain, never in it
        line = ns.MailWindow.TotalText({ priced = true, settings = S,
            totals = { gain = 902, unpriced = 0, postage = 0, longShots = 1, longGain = 2331 } })
        assert.equal("+9s 2c more than vendoring, 1 long shot (up to +23s 31c)", line)
        line = ns.MailWindow.TotalText({ priced = true, settings = S,
            totals = { gain = 902, unpriced = 1, postage = 0, longShots = 2, longGain = 5000 } })
        assert.equal("+9s 2c more than vendoring, 1 with no price yet, 2 long shots (up to +50s)", line)
        line, note = ns.MailWindow.TotalText({ priced = false, settings = S, totals = { items = 1, postage = 30 } })
        assert.equal("1 item to mail", line)
        assert.equal("No Auctionator: white items and staple trade goods go. Postage 30c.", note)
    end)

    it("the Staying count says how many are locked", function()
        assert.equal("18 items", ns.MailWindow.StayCountText(18, 0))
        assert.equal("|cff4da6ff3 locked|r · 18 items", ns.MailWindow.StayCountText(18, 3))
        assert.equal("1 item", ns.MailWindow.StayCountText(1, 0))
    end)

    it("pressing a row locks the item (it moves to staying); pressing it again unlocks it", function()
        _G.MailworthyMailButton:Click()
        _G.MailworthyMailRow1:Click()
        assert.is_true(ns.Locks.IsItemLocked(2770))
        assert.equal(0, #ns.MailWindow.Result().mail)
        assert.equal(2, #ns.MailWindow.Result().keep)
        -- locked items come first in Staying (one press away), then the rest by gain
        assert.equal(2770, ns.MailWindow.Result().keep[1].itemID)
        assert.equal(1, ns.MailWindow.Result().locked)
        assert.equal("locked (press to unlock)", ns.MailWindow.StayReason(ns.MailWindow.Result().keep[1].result))
        _G.MailworthyStayRow1:Click()
        assert.is_false(ns.Locks.IsItemLocked(2770), "unlocked again")
        assert.is_false(ns.Locks.IsItemLocked(2589), "nothing else locked")
        assert.equal(1, #ns.MailWindow.Result().mail)
    end)

    describe("row tooltips (operator, 2026-11-09: click to lock)", function()
        local lines, shows, hides
        before_each(function()
            lines, shows, hides = {}, 0, 0
            rawset(GameTooltip, "SetOwner", function(self, owner) rawset(self, "owner", owner); lines = {} end)
            rawset(GameTooltip, "AddLine", function(_, t) lines[#lines + 1] = t end)
            rawset(GameTooltip, "Show", function() shows = shows + 1 end)
            rawset(GameTooltip, "Hide", function() hides = hides + 1 end)
        end)
        after_each(function()
            for _, k in ipairs({ "SetOwner", "AddLine", "Show", "Hide" }) do rawset(GameTooltip, k, nil) end
        end)
        local function enter(row) row.scripts.OnEnter(row) end
        local function said(needle)
            return table.concat(lines, "\n"):find(needle, 1, true) ~= nil
        end

        it("the lines: where the item stands and what a press does, by mouse and by controller", function()
            local L = ns.MailWindow.TooltipLines
            local where, press = L({ result = { route = "ah" } }, false, false, "Roknua Themicrulah")
            assert.equal("Mailing to Roknua.", where)
            assert.equal("Click to lock: it stays in your bags and is never mailed.", press)
            where = L({ result = { route = "friend", to = "Bob Smith" } }, false, false, "Roknua")
            assert.equal("Mailing to Bob.", where, "a binding's recipient, as the row's chip says")
            where = L({ result = { route = "return", to = "Ann" } }, false, false, "Roknua")
            assert.equal("Going back to Ann.", where)
            where, press = L({ result = { kind = "locked", reason = "locked" } }, true, true)
            assert.equal("Locked in Mailworthy: it stays in your bags and is never mailed.", where)
            assert.equal("Press to unlock.", press)
            where, press = L({ result = { kind = "notWorth", reason = "not worth it", gain = 0 } }, true, false)
            assert.equal("It stays: sells better at a vendor.", where)
            assert.equal("Click to lock it, so it always stays.", press)
        end)

        it("the mouse over a Mailing row says click to lock; over the locked row, click to unlock", function()
            _G.MailworthyMailButton:Click()
            enter(_G.MailworthyMailRow1)
            assert.is_true(said("Mailing to Roknua."))
            assert.is_true(said("Click to lock"))
            _G.MailworthyMailRow1:Click() -- locked: it moved to Staying, the row is gone
            assert.is_true(hides > 0, "no tooltip left on a row that went away")
            enter(_G.MailworthyStayRow1)
            assert.is_true(said("Click to unlock."))
            assert.equal(2770, ns.MailWindow.TooltipItem())
            _G.MailworthyStayRow1.scripts.OnLeave(_G.MailworthyStayRow1)
            assert.is_nil(ns.MailWindow.TooltipItem())
        end)

        it("the tooltip follows a redraw: the row under the mouse now holds another item", function()
            _G.MailworthyMailButton:Click()
            enter(_G.MailworthyStayRow1) -- Linen Cloth: sells better at a vendor
            assert.is_true(said("Click to lock it"))
            ns.Locks.ToggleItem(2770, WowStub.link(2770, "Copper Ore"), "spec") -- the locked ore takes row 1
            assert.equal(2770, ns.MailWindow.TooltipItem())
            assert.is_true(said("Click to unlock."))
        end)

        it("controller: the highlight on a row shows the same tooltip with Press; off the rows it goes", function()
            WowStub.state.gamepadUI = true
            WowStub.state.activeFrame = MailFrame
            _G.MailworthyMailButton:Click()
            ns.Nav.Select(_G.MailworthyMailRow1)
            assert.is_true(shows > 0)
            assert.is_true(said("Press to lock: it stays in your bags and is never mailed."))
            assert.is_true(ns.PadKey.Report():find("1 row tooltip(s) shown", 1, true) ~= nil, ns.PadKey.Report())
            hides = 0
            ns.Nav.Select(_G.MailworthyMailSend)
            assert.is_true(hides > 0, "the highlight left the rows")
            assert.is_nil(ns.MailWindow.TooltipItem())
            ns.Nav.Select(_G.MailworthyMailRow1)
            ns.Nav.Press() -- Cross locks it: the row went away, the tooltip with it or on to what is there
            assert.is_true(ns.Locks.IsItemLocked(2770))
            assert.is_true(ns.MailWindow.TooltipItem() == nil or said("Press to"))
            ns.Nav.Select(_G.MailworthyStayRow1)
            assert.is_true(said("Press to unlock."))
            ns.MailWindow.Frame():Hide()
            assert.is_nil(ns.MailWindow.TooltipItem(), "closed with the window")
        end)

        -- UX review M10: controls that do nothing during a send looked live.
        it("while a send runs a binding's Skip once and a row's switch are greyed, and back after", function()
            WowStub.setBag(0, 4, WowStub.item(2840, "Copper Bar", { count = 10, sell = 10, class = 7, subclass = 7 }))
            prices[WowStub.link(2840, "Copper Bar")] = 900
            ns.Routes.Add("Bob Surname", 164, { cap = 100000 })
            _G.MailworthyMailButton:Click()
            local seg = ns.MailWindow.PickFor(2840, ns.Routes.MINE)
            assert.is_true(_G.MailworthyMailSkip1:IsEnabled())
            assert.is_true(seg:IsEnabled())
            _G.MailworthyMailSend:Click()
            assert.is_true(ns.Mailer.Busy())
            assert.is_false(_G.MailworthyMailSkip1:IsEnabled(), "Skip once does nothing mid-send: greyed")
            for i = 1, ns.MailWindow.MAIL_ROWS do
                local s = _G["MailworthyMailPick" .. i]
                if s:IsShown() then assert.is_false(s:IsEnabled(), "segment on row " .. i) end
            end
            -- The run ends (one mail to the bank alt, one to Bob): the window redraws by itself and both are
            -- live again (Codex review, 2026-11-30: the spec refreshed by hand and checked only one).
            for _ = 1, 4 do
                if not ns.Mailer.Busy() then break end
                WowStub.runTimers()
                ns.Fire("MAIL_SEND_SUCCESS")
                WowStub.runTimers()
            end
            assert.is_false(ns.Mailer.Busy())
            assert.is_true(_G.MailworthyMailSkip1:IsShown())
            assert.is_true(_G.MailworthyMailSkip1:IsEnabled(), "Skip once is live again")
            -- an item with a switch still in the bags: mail something else in, then check its segments
            WowStub.setBag(0, 5, WowStub.item(2841, "Bronze Bar", { count = 10, sell = 10, class = 7, subclass = 7 }))
            prices[WowStub.link(2841, "Bronze Bar")] = 900
            ns.Fire("BAG_UPDATE_DELAYED")
            local again = ns.MailWindow.PickFor(2841, ns.Routes.MINE)
            assert.truthy(again, "a new item with a switch")
            assert.is_true(again:IsEnabled(), "its segments are live")
        end)

        it("while a send runs a press changes nothing, and the tooltip says so (Codex review)", function()
            local _, press = ns.MailWindow.TooltipLines({ result = { route = "ah" } }, false, false, "Roknua", true)
            assert.equal(ns.MailWindow.BUSY_LINE, press)
            _G.MailworthyMailButton:Click()
            _G.MailworthyMailSend:Click()
            assert.is_true(ns.Mailer.Busy())
            enter(_G.MailworthyMailRow1)
            assert.is_true(said(ns.MailWindow.BUSY_LINE))
            assert.is_false(said("to lock"))
            _G.MailworthyMailRow1:Click()
            assert.is_false(ns.Locks.IsItemLocked(2770), "the press did nothing, as the tooltip said")
            WowStub.runTimers()
        end)

        it("the lines come back when the game rebuilds the tooltip, and only on the row's own (Codex review)", function()
            local postCalls = {}
            _G.Enum = { TooltipDataType = { Item = 0 } }
            _G.TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) table.insert(postCalls, fn) end }
            assert.is_true(ns.MailWindow.InstallTooltip())
            local function build(id)
                lines = {}
                for _, fn in ipairs(postCalls) do fn(GameTooltip, { id = id }) end
            end
            _G.MailworthyMailButton:Click()
            -- In game SetBagItem builds the tooltip, post-calls and all: the lines are there once.
            rawset(GameTooltip, "SetBagItem", function()
                for _, fn in ipairs(postCalls) do fn(GameTooltip, { id = 2770 }) end
            end)
            enter(_G.MailworthyMailRow1)
            assert.equal(3, #lines, "not added twice: the build added them")
            rawset(GameTooltip, "SetBagItem", nil)
            enter(_G.MailworthyMailRow1)
            build(2770)
            assert.is_true(said("Click to lock"))
            build(2770) -- item data arrived: the game cleared the tooltip and built it again
            assert.is_true(said("Click to lock"))
            build(2589)
            assert.is_false(said("Click to lock"), "another item's data")
            GameTooltip:SetOwner(_G.MailworthyMailSend) -- the same ore hovered somewhere else
            build(2770)
            assert.is_false(said("Click to lock"))
            assert.is_nil(ns.MailWindow.TooltipItem())
            -- Mid-send the item has left its slot: no item data, no build, and the lines still show.
            enter(_G.MailworthyStayRow1) -- no build for this one (the stub's SetBagItem does nothing)
            assert.equal(3, #lines)
            assert.is_true(said("It stays: "))
            _G.MailworthyMailSend:Click()
            WowStub.runTimers()
            assert.is_true(ns.Mailer.Busy())
            assert.is_true(_G.MailworthyMailRow1:IsShown(), "the list on screen is the one being sent")
            enter(_G.MailworthyMailRow1)
            assert.equal(3, #lines)
            assert.is_true(said(ns.MailWindow.BUSY_LINE))
            _G.Enum, _G.TooltipDataProcessor = nil, nil
            for _, line in ipairs(ns.Log.Lines()) do assert.is_nil(line:find("tooltip error", 1, true), line) end
        end)

        it("the mouse leaving a row doesn't take the controller's tooltip off another row", function()
            _G.MailworthyMailButton:Click()
            ns.Nav.Select(_G.MailworthyMailRow1)
            _G.MailworthyStayRow1.scripts.OnLeave(_G.MailworthyStayRow1)
            assert.equal(2770, ns.MailWindow.TooltipItem())
        end)

        it("/mw feature tooltipLines off: the item's own tooltip by mouse, none from the controller", function()
            MailworthyDB.features = MailworthyDB.features or {}
            MailworthyDB.features.tooltipLines = false
            _G.MailworthyMailButton:Click()
            enter(_G.MailworthyMailRow1)
            assert.equal(1, shows)
            assert.equal(0, #lines)
            assert.is_nil(ns.MailWindow.TooltipItem())
            _G.MailworthyMailRow1.scripts.OnLeave(_G.MailworthyMailRow1)
            shows = 0
            ns.Nav.Select(_G.MailworthyMailRow1)
            assert.equal(0, shows)
        end)
    end)

    describe("the send path (QoL pass, operator 2026-11-09: Stop, receipt, postage, nothing to send)", function()
        local send
        before_each(function()
            _G.MailworthyMailButton:Click()
            send = _G.MailworthyMailSend
        end)
        local function printed() return table.concat(WowStub.printed, "\n") end

        it("the Send button's text and state", function()
            local S = ns.MailWindow.SendState
            assert.same({ "Send to Roknua", true }, { S({ mails = 2, send = "Send to Roknua" }) })
            assert.same({ "Stop", true }, { S({ busy = true, mails = 2, send = "Send to Roknua" }) })
            assert.same({ "Stopping...", false }, { S({ busy = true, stopping = true, mails = 2 }) })
            assert.same({ "Nothing to send", false }, { S({ mails = 0, send = "Send" }) })
            assert.same({ "Postage: 3s 60c, keeps 5s", false }, { S({ mails = 2, need = 360, send = "Send to Roknua" }) })
            assert.same({ "Click Send Mail", false }, { S({ inbox = true, mails = 2 }) })
            assert.same({ "Send Mail tab: R1", false }, { S({ inbox = true, pad = true, mails = 0 }) })
            assert.same({ "Sending...", false }, { S({ inbox = true, busy = true, mails = 2 }) }, "no Stop on the Inbox")
        end)

        it("with nothing on the list Send is greyed out and says so", function()
            assert.equal("Send to Roknua", text("MailworthyMailSend"))
            _G.MailworthyMailRow1:Click() -- locked: nothing left to mail
            assert.equal("Nothing to send", text("MailworthyMailSend"))
            assert.is_false(send:IsEnabled())
            send:Click()
            WowStub.runTimers()
            assert.equal(0, #WowStub.state.sent)
        end)

        it("Stop before the mail leaves: what was attached goes back, nothing is sent", function()
            send:Click()
            assert.is_true(ns.Mailer.Busy())
            assert.equal("Stop", text("MailworthyMailSend"))
            assert.is_true(send:IsEnabled())
            assert.equal(1, #WowStub.state.attached)
            send:Click()
            assert.is_false(ns.Mailer.Busy())
            assert.equal(0, #WowStub.state.attached, "given back")
            WowStub.runTimers()
            assert.equal(0, #WowStub.state.sent)
            assert.equal("Stopped after 0 of 1 mail: stopped by you.\n1 item left for the vendor.", ns.MailWindow.Texts().note)
            assert.equal("Send to Roknua", text("MailworthyMailSend"), "the list is still there to send")
            assert.truthy(printed():find("Stopped after 0 of 1 mail: stopped by you.", 1, true))
            assert.equal(0, #WowStub.state.sounds, "no sound for a stopped run")
        end)

        it("a press while sending never replaces the progress with 'already sending'", function()
            send:Click()
            WowStub.runTimers() -- the mail is with the game: waiting for its answer
            assert.truthy(ns.Mailer.Status():find("Sending mail 1 of 1", 1, true))
            ns.MailWindow.Send()
            assert.truthy(ns.Mailer.Status():find("Sending mail 1 of 1", 1, true))
            assert.is_nil(printed():find("already sending", 1, true))
        end)

        it("Stop while a mail waits for the game: that mail is counted, then the run ends", function()
            WowStub.setBag(0, 4, WowStub.item(2771, "Tin Ore", { count = 20, sell = 5 }))
            prices[WowStub.link(2771, "Tin Ore")] = 300
            ns.Mailer.PER_MAIL = 1 -- two mails
            ns.MailWindow.Refresh()
            send:Click()
            WowStub.runTimers()
            assert.equal(1, #WowStub.state.sent)
            send:Click()
            assert.is_true(ns.Mailer.Busy(), "the mail on its way can't be called back")
            assert.equal("Stopping...", text("MailworthyMailSend"))
            assert.is_false(send:IsEnabled())
            ns.Fire("MAIL_SEND_SUCCESS")
            WowStub.runTimers()
            assert.is_false(ns.Mailer.Busy())
            assert.equal(1, #WowStub.state.sent, "the second mail never went")
            assert.equal(0, #WowStub.state.attached)
            local receipt = ns.Mailer.Receipt()
            assert.equal(1, receipt.sent)
            assert.equal("stopped by you", receipt.stopped)
            assert.truthy(ns.MailWindow.Texts().note:find("Stopped after 1 of 2 mails: stopped by you. Sent to Roknua", 1, true))
            assert.equal(1, #ns.MailWindow.Result().mail, "the other ore is still on the list")
            ns.Mailer.PER_MAIL = 12
        end)

        it("controller: Cross on the Send button stops the run", function()
            WowStub.state.gamepadUI = true
            WowStub.state.activeFrame = MailFrame
            local watcher = _G.MailworthyPadWatcher
            watcher.scripts.OnUpdate(watcher, 0.2)
            send:Click()
            ns.Nav.Select(send)
            WowStub.state.now = WowStub.state.now + 1
            _G.MailworthyPadCross:Click()
            assert.is_false(ns.Mailer.Busy())
            WowStub.runTimers()
            assert.equal(0, #WowStub.state.sent)
        end)

        it("after a send: the receipt in the window and in chat, one sound", function()
            WowStub.setBag(0, 4, WowStub.item(769, "Chunk of Boar Meat", { count = 3, sell = 15 }))
            prices[WowStub.link(769, "Chunk of Boar Meat")] = 16 -- not worth mailing: left for the vendor
            ns.MailWindow.Refresh()
            send:Click()
            WowStub.runTimers()
            ns.Fire("MAIL_SEND_SUCCESS")
            WowStub.runTimers()
            assert.is_false(ns.Mailer.Busy())
            local texts = ns.MailWindow.Texts()
            assert.truthy(texts.total:find("^Sent 1 mail to Roknua: %+"), texts.total)
            assert.truthy(texts.note:find("left for the vendor.", 1, true), texts.note)
            assert.truthy(printed():find("Sent 1 mail (1 stack) to Roknua Themicrulah: +", 1, true), printed())
            assert.truthy(printed():find("more than vendoring.", 1, true))
            assert.same({ 856 }, WowStub.state.sounds)
            local _, count = printed():gsub("Sent 1 mail %(1 stack%)", "")
            assert.equal(1, count, "printed once")
            _G.MailworthyStayRow1:Click() -- the player changes the list: the receipt has had its say
            assert.is_nil(ns.Mailer.Receipt())
            assert.is_nil(ns.MailWindow.Texts().total:find("^Sent"))
        end)

        it("the receipt's words", function()
            local R = ns.Mailer.ReceiptText
            local head, notes, chat = R({ sent = 3, planned = 3, stacks = 18, gain = 16679, priced = true,
                recipients = { "Penny Ledgerwick", "Bob Thornfield" },
                stayed = { { link = WowStub.link(2770, "Copper Ore"), why = "count changed" } } }, 2)
            assert.equal("Sent 3 mails to Penny and Bob: +1g 66s 79c", head)
            assert.equal("1 stack stayed: Copper Ore (count changed). Check the list.\n2 items left for the vendor.", notes)
            assert.equal("Sent 3 mails (18 stacks) to Penny Ledgerwick and Bob Thornfield: +1g 66s 79c more than vendoring."
                .. " 1 stack stayed (Copper Ore: count changed). 2 items left for the vendor.", chat)
            head, notes, chat = R({ sent = 1, planned = 1, stacks = 2, gain = 0, priced = false,
                recipients = { "Roknua Themicrulah" }, stayed = {} }, 0)
            assert.equal("Sent 1 mail to Roknua.", head)
            assert.equal("", notes)
            assert.equal("Sent 1 mail (2 stacks) to Roknua Themicrulah.", chat, "no price source: no gain")
            head = R({ sent = 1, planned = 3, stacks = 12, gain = 500, priced = true, recipients = { "Penny Ledgerwick" },
                stayed = {}, stopped = "combat" }, 0)
            assert.equal("Stopped after 1 of 3 mails: combat. Sent to Penny: +5s.", head)
            head = R({ sent = 0, planned = 2, stacks = 0, gain = 0, priced = false, recipients = {},
                stayed = { { link = "x", why = "gone" }, { link = "y", why = "gone" } } }, 0)
            assert.equal("Nothing was sent.", head)
        end)

        it("the receipt gives way when something new joins the list (Codex review)", function()
            send:Click()
            WowStub.runTimers()
            ns.Fire("MAIL_SEND_SUCCESS")
            WowStub.runTimers()
            ns.Fire("BAG_UPDATE_DELAYED") -- the sent ore leaving the bags: the receipt stays
            assert.truthy(ns.MailWindow.Texts().total:find("^Sent 1 mail"), ns.MailWindow.Texts().total)
            WowStub.setBag(0, 4, WowStub.item(2771, "Tin Ore", { count = 20, sell = 5 }))
            prices[WowStub.link(2771, "Tin Ore")] = 300
            ns.Fire("BAG_UPDATE_DELAYED")
            assert.is_nil(ns.Mailer.Receipt())
            local texts = ns.MailWindow.Texts()
            assert.truthy(texts.total:find("more than vendoring", 1, true), texts.total)
            assert.truthy(texts.note:find("postage", 1, true), texts.note)
            assert.equal("Send to Roknua", text("MailworthyMailSend"))
        end)

        it("an empty list is read again by itself, so a greyed-out Send comes back (Codex review)", function()
            _G.MailworthyMailRow1:Click() -- locked: nothing to send
            assert.equal("Nothing to send", text("MailworthyMailSend"))
            -- Something mailable turns up with no event the window listens to (item data arriving late).
            WowStub.setBag(0, 4, WowStub.item(2771, "Tin Ore", { count = 20, sell = 5 }))
            prices[WowStub.link(2771, "Tin Ore")] = 300
            local watcher = _G.MailworthyTabWatcher
            watcher.scripts.OnUpdate(watcher, 0.2)
            assert.equal("Nothing to send", text("MailworthyMailSend"), "not on every tick")
            for _ = 1, 10 do watcher.scripts.OnUpdate(watcher, 0.2) end
            assert.equal("Send to Roknua", text("MailworthyMailSend"))
            assert.is_true(send:IsEnabled())
            assert.is_false(ns.MailWindow.RecheckEmpty(5), "a list with something on it is left alone")
        end)

        it("a run stopped with a mail still with the game: its late answer is counted and logged (Codex review)", function()
            local function logged()
                local n = 0
                for _, e in ipairs(ns.Ledger.Store().log) do if e.dir == "sent" then n = n + 1 end end
                return n
            end
            send:Click()
            WowStub.runTimers()
            ns.Fire("PLAYER_REGEN_DISABLED") -- combat: the run stops, the mail is already on its way
            assert.is_false(ns.Mailer.Busy())
            assert.equal(0, ns.Mailer.Receipt().sent)
            ns.Fire("MAIL_SEND_SUCCESS")
            assert.equal(1, logged(), "in the mail log")
            assert.truthy(MailworthyDB.mailed[2770], "and remembered as mailed")
            assert.equal(1, ns.Mailer.Receipt().sent)
            assert.equal("combat", ns.Mailer.Receipt().stopped)
            assert.equal("Stopped after 1 of 1 mail(s): combat.", ns.Mailer.Status())
            ns.Fire("MAIL_SEND_SUCCESS") -- some other mail of the player's: not ours
            assert.equal(1, logged())
        end)

        it("a stopped run's mail the game then refuses is not counted", function()
            send:Click()
            WowStub.runTimers()
            ns.Fire("PLAYER_REGEN_DISABLED")
            ns.Fire("MAIL_FAILED")
            ns.Fire("MAIL_SEND_SUCCESS")
            assert.equal(0, ns.Mailer.Receipt().sent)
            for _, e in ipairs(ns.Ledger.Store().log) do assert.are_not.equal("sent", e.dir) end
        end)

        it("a mail the game refuses is never credited by a later answer (Codex review)", function()
            send:Click()
            WowStub.runTimers() -- waiting for the game's answer
            ns.Fire("MAIL_FAILED")
            assert.is_false(ns.Mailer.Busy())
            ns.Fire("MAIL_SEND_SUCCESS") -- a note the player then sends by hand
            assert.equal(0, ns.Mailer.Receipt().sent)
            assert.is_nil((MailworthyDB.mailed or {})[2770])
            for _, e in ipairs(ns.Ledger.Store().log) do assert.are_not.equal("sent", e.dir) end
        end)

        it("the receipt's baseline: an item split over rows is added up, and a closed window still takes it (Codex review)", function()
            local ore = WowStub.link(2770, "Copper Ore")
            local before = ns.MailWindow.ListCounts({ { link = ore, count = 20 }, { link = ore, count = 20 } })
            assert.same({ [ore] = 40 }, before)
            assert.is_false(ns.MailWindow.Grew(before, { { link = ore, count = 20 }, { link = ore, count = 20 } }))
            assert.is_true(ns.MailWindow.Grew(before, { { link = ore, count = 20 }, { link = ore, count = 30 } }),
                "50 in all: neither row is past 40, the item is")
            -- The window closed during the run: the list is taken when the run ends, not at the reopen.
            send:Click()
            WowStub.runTimers()
            ns.MailWindow.Frame():Hide()
            ns.Fire("MAIL_SEND_SUCCESS")
            WowStub.runTimers()
            assert.is_false(ns.Mailer.Busy())
            WowStub.setBag(0, 4, WowStub.item(2771, "Tin Ore", { count = 20, sell = 5 }))
            prices[WowStub.link(2771, "Tin Ore")] = 300
            ns.MailWindow.Show("send")
            assert.is_nil(ns.Mailer.Receipt(), "the new ore is news: the receipt gives way")
            assert.truthy(ns.MailWindow.Texts().total:find("more than vendoring", 1, true))
        end)

        it("the receipt's figures use the settings the list was scanned with (Codex review)", function()
            WowStub.setBag(0, 4, WowStub.item(2770, "Copper Ore", { count = 1, sell = 5 }))
            ns.MailWindow.Refresh()
            local ore = ns.MailWindow.Result().mail[1]
            send:Click()
            assert.equal(ns.MailWindow.Result().settings, ns.Mailer.state.settings)
            local dear = setmetatable({ postage = 100000 }, { __index = ns.Bags.CurrentSettings() })
            assert.are_not.equal(ns.Mailer.GainOf(ore, 1, 1), ns.Mailer.GainOf(ore, 1, 1, dear),
                "the settings handed in decide, not the current ones")
        end)

        it("the receipt's gain for part of an item is valued by its stacks, not by its share of units (Codex review)", function()
            WowStub.setBag(0, 4, WowStub.item(2770, "Copper Ore", { count = 1, sell = 5 }))
            ns.MailWindow.Refresh()
            local ore = ns.MailWindow.Result().mail[1]
            assert.equal(21, ore.count)
            assert.equal(2, ore.stacks)
            assert.equal(ore.result.gain, ns.Mailer.GainOf(ore, 21, 2), "all of it: the scan's own figure")
            local one = ns.Valuation.Evaluate(setmetatable({ count = 1, stacks = 1 }, { __index = ore }), ore.price,
                ns.Bags.CurrentSettings()).gain
            assert.equal(one, ns.Mailer.GainOf(ore, 1, 1))
            assert.are_not.equal(math.floor(ore.result.gain / 21 + 0.5), ns.Mailer.GainOf(ore, 1, 1) or 0,
                "one unit in its own stack pays a whole stack's postage")
            assert.is_nil(ns.Mailer.GainOf({ count = 5, stacks = 1, result = { gain = 100, to = "Bob" } }, 5, 1),
                "a binding's share isn't in the total either")
            assert.is_nil(ns.Mailer.GainOf({ count = 5, stacks = 1, result = {} }, 5, 1), "no price: no gain")
        end)

        it("short on postage: Send is greyed out with the postage, the note says what is missing; money brings it back", function()
            WowStub.state.gold = 10
            ns.MailWindow.Refresh()
            assert.equal("Postage: 30c, keeps 5s", text("MailworthyMailSend"))
            assert.is_false(send:IsEnabled())
            assert.truthy(ns.MailWindow.Texts().note:find("Postage is 30c and you have 10c; Mailworthy keeps 5s on you. "
                .. "Press an item to keep it, or come back with 5s 20c more.", 1, true), ns.MailWindow.Texts().note)
            send:Click()
            WowStub.runTimers()
            assert.equal(0, #WowStub.state.sent)
            assert.is_false(ns.Mailer.Start(ns.MailWindow.Result().mail, "Roknua Themicrulah"), "the mailer refuses too")
            assert.equal("Can't send: postage is 30c and you have 10c; Mailworthy keeps 5s on you.", ns.Mailer.Status())
            WowStub.state.gold = 5000
            ns.Fire("PLAYER_MONEY")
            assert.equal("Send to Roknua", text("MailworthyMailSend"))
            assert.is_true(send:IsEnabled())
        end)

        -- The reserve (operator, 2026-11-14: "you should always have a reserve of 5s before mailworthy
        -- will auto send"): enough for the postage isn't enough; the postage and 5s on top is.
        it("a 5s reserve: postage that would leave less than 5s is refused, before Send and mid-run", function()
            assert.equal(500, ns.Mailer.RESERVE)
            assert.is_true(ns.Mailer.Affords(30, 530))
            assert.is_false(ns.Mailer.Affords(30, 529))
            assert.is_false(ns.Mailer.Affords(0, 499), "below 5s nothing goes, whatever the postage")
            WowStub.state.gold = 529 -- the 30c postage, and 1c short of keeping 5s
            ns.MailWindow.Refresh()
            assert.equal("Postage: 30c, keeps 5s", text("MailworthyMailSend"))
            assert.is_false(send:IsEnabled())
            assert.truthy(ns.MailWindow.Texts().note:find("come back with 1c more", 1, true), ns.MailWindow.Texts().note)
            assert.is_false(ns.Mailer.Start(ns.MailWindow.Result().mail, "Roknua Themicrulah"))
            assert.equal(0, #WowStub.state.sent)
            WowStub.state.gold = 530
            ns.Fire("PLAYER_MONEY")
            assert.equal("Send to Roknua", text("MailworthyMailSend"))
            assert.is_true(send:IsEnabled())
            -- Spent down to 5s 29c while the stack sat attached: this mail's 30c would leave 4s 99c.
            send:Click()
            WowStub.state.gold = 529
            WowStub.runTimers()
            assert.is_false(ns.Mailer.Busy())
            assert.equal(0, #WowStub.state.sent)
            assert.equal(0, #WowStub.state.attached)
            assert.truthy(ns.Mailer.Status():find("postage for mail 1 is 30c and you have 5s 29c; Mailworthy keeps 5s on you",
                1, true), ns.Mailer.Status())
        end)

        -- Codex review (2026-11-14): money Mailworthy can't read is never taken as enough.
        it("money it can't read: Send is greyed out, the mailer refuses, and a run stops before SendMail", function()
            WowStub.state.gold = nil
            ns.MailWindow.Refresh()
            assert.equal("Postage: 30c, keeps 5s", text("MailworthyMailSend"))
            assert.is_false(send:IsEnabled())
            assert.truthy(ns.MailWindow.Texts().note:find("can't read your money, so nothing is sent", 1, true),
                ns.MailWindow.Texts().note)
            assert.is_false(ns.Mailer.Start(ns.MailWindow.Result().mail, "Roknua Themicrulah"))
            assert.equal("Can't send: Mailworthy can't read your money.", ns.Mailer.Status())
            -- Readable at Send, unreadable when the mail is ready to go.
            WowStub.state.gold = 5000
            ns.Fire("PLAYER_MONEY")
            send:Click()
            WowStub.state.gold = nil
            WowStub.runTimers()
            assert.is_false(ns.Mailer.Busy())
            assert.equal(0, #WowStub.state.sent)
            assert.equal(0, #WowStub.state.attached)
            assert.truthy(ns.Mailer.Status():find("can't read the postage for mail 1 or your money", 1, true),
                ns.Mailer.Status())
            -- The postage unreadable: the same.
            WowStub.state.gold = 5000
            local price = _G.GetSendMailPrice
            _G.GetSendMailPrice = function() error("no price") end
            ns.MailWindow.Refresh()
            send:Click()
            WowStub.runTimers()
            _G.GetSendMailPrice = price
            assert.equal(0, #WowStub.state.sent)
            assert.equal(0, #WowStub.state.attached)
        end)

        it("money gone mid-run: the attachments go back and nothing is sent", function()
            WowStub.state.gold = 5000
            send:Click()
            WowStub.state.gold = 5
            WowStub.runTimers()
            assert.is_false(ns.Mailer.Busy())
            assert.equal(0, #WowStub.state.sent)
            assert.equal(0, #WowStub.state.attached)
            assert.truthy(ns.Mailer.Status():find("postage for mail 1 is 30c and you have 5c", 1, true), ns.Mailer.Status())
        end)
    end)

    it("Send mails the list to the bank alt; Settings opens the settings", function()
        _G.MailworthyMailButton:Click()
        _G.MailworthyMailSend:Click()
        WowStub.runTimers()
        assert.equal(1, #WowStub.state.sent)
        assert.equal("Roknua Themicrulah", WowStub.state.sent[1].name)
        assert.equal(1, WowStub.state.sent[1].count, "only the Copper Ore: not the Linen Cloth or the Hearthstone")
        ns.Fire("MAIL_SEND_SUCCESS")
        WowStub.runTimers()
        ns.Fire("BAG_UPDATE_DELAYED")
        assert.equal(0, #ns.MailWindow.Result().mail, "re-scanned after sending")
        _G.MailworthyMailSettings:Click()
        assert.is_true(ns.SettingsUI.Frame():IsShown())
    end)

    it("updates itself after sending, even when the bags updated mid-send (v0.4.0 kept the sent item)", function()
        _G.MailworthyMailButton:Click()
        assert.is_true(_G.MailworthyMailRow1:IsShown())
        _G.MailworthyMailSend:Click()
        WowStub.runTimers()
        ns.Fire("MAIL_SEND_SUCCESS")
        ns.Fire("BAG_UPDATE_DELAYED") -- the item left the bags while the mailer was still busy
        WowStub.runTimers()           -- the mailer finishes; no further bag update comes
        assert.is_false(ns.Mailer.Busy())
        assert.equal(0, #ns.MailWindow.Result().mail)
        assert.is_false(_G.MailworthyMailRow1:IsShown())
        assert.truthy(ns.Mailer.Status():find("Sent 1 mail", 1, true))
    end)

    it("on the Inbox: Send is greyed out and says Click Send Mail; pressing it sends nothing, no tab is clicked", function()
        -- operator, 2026-11-08: "the button should be greyed out with a 'click send mail' text"
        SendMailFrame:Hide()
        InboxFrame:Show()
        _G.MailworthyInboxButton:Click()
        assert.is_true(_G.MailworthyMailSend:IsShown())
        assert.is_false(_G.MailworthyMailSend:IsEnabled())
        assert.equal("Click Send Mail", text("MailworthyMailSend"))
        assert.is_nil(_G.MailworthyOpenSendTab, "v0.16.1's secure button is gone")
        _G.MailworthyMailSend:Click()
        ns.MailWindow.Send() -- and the code path itself refuses on the Inbox
        WowStub.runTimers()
        assert.equal(0, #WowStub.state.sent)
        assert.is_false(ns.Mailer.Busy())
        assert.equal(0, WowStub.tabClicks)
        WowStub.state.gamepadUI = true
        ns.MailWindow.Refresh()
        assert.equal("Send Mail tab: R1", text("MailworthyMailSend"), "the controller's way to the tab")
    end)

    it("the Send Mail tab opens the window by itself, once per showing; the switch turns it off", function()
        -- operator, 2026-11-08: "when you click send mail mailworthy should open"
        local watcher = _G.MailworthyTabWatcher
        local function tick() watcher.scripts.OnUpdate(watcher, 0.3) end
        SendMailFrame:Hide()
        InboxFrame:Show()
        tick()
        assert.is_false(ns.MailWindow.Frame():IsShown() and ns.MailWindow.Frame():IsVisible(), "not on the Inbox")
        InboxFrame:Hide()
        SendMailFrame:Show() -- the player clicks the Send Mail tab
        tick()
        assert.is_true(ns.MailWindow.Frame():IsVisible())
        assert.is_true(_G.MailworthyMailSend:IsEnabled())
        assert.equal("Send to Roknua", text("MailworthyMailSend"))
        ns.MailWindow.Frame():Hide() -- closed with the X: stays closed on this tab
        tick()
        assert.is_false(ns.MailWindow.Frame():IsShown())
        SendMailFrame:Hide()
        InboxFrame:Show()
        tick()
        InboxFrame:Hide()
        SendMailFrame:Show()
        tick()
        assert.is_true(ns.MailWindow.Frame():IsVisible(), "the tab shown again: open again")
        ns.MailWindow.Frame():Hide()
        MailworthyDB.features = { autoOpen = false }
        SendMailFrame:Hide()
        tick()
        SendMailFrame:Show()
        tick()
        assert.is_false(ns.MailWindow.Frame():IsShown(), "/mw feature autoOpen off")
        assert.equal(0, WowStub.tabClicks)
    end)

    it("auto-open: on the bank alt only while its window mails; a mailbox reopened between ticks still opens", function()
        local watcher = _G.MailworthyTabWatcher
        local function tick() watcher.scripts.OnUpdate(watcher, 0.3) end
        ns.Config.SetBankAltHere()
        ns.HandleSlash("feature bankAltMail off") -- its button opens the summary: no window by itself (Codex review)
        SendMailFrame:Show()
        tick()
        assert.is_false(ns.MailWindow.Frame():IsShown() and ns.MailWindow.Frame():IsVisible())
        ns.HandleSlash("feature bankAltMail on") -- the default since 2026-11-08: the bank alt mails too
        SendMailFrame:Hide()
        tick()
        SendMailFrame:Show()
        tick()
        assert.is_true(ns.MailWindow.Frame():IsVisible())
        ns.MailWindow.Frame():Hide()
        ns.Config.SetBankAlt("Roknua Themicrulah")
        SendMailFrame:Hide()
        tick()
        SendMailFrame:Show()
        tick()
        assert.is_true(ns.MailWindow.Frame():IsVisible())
        ns.MailWindow.Frame():Hide()
        ns.Fire("MAIL_CLOSED") -- closed and reopened on Send Mail before the next tick
        tick()
        assert.is_true(ns.MailWindow.Frame():IsVisible(), "a new visit opens it again")
    end)

    it("on the Inbox Send stays greyed out while a send runs (Codex review)", function()
        _G.MailworthyMailButton:Click()
        _G.MailworthyMailSend:Click()
        assert.is_true(ns.Mailer.Busy())
        SendMailFrame:Hide()
        InboxFrame:Show()
        ns.MailWindow.Refresh(true)
        assert.is_false(_G.MailworthyMailSend:IsEnabled())
        assert.equal("Sending...", text("MailworthyMailSend"))
    end)

    it("opened on the Inbox, follows the player to the Send Mail tab, where Send works", function()
        SendMailFrame:Hide()
        InboxFrame:Show()
        _G.MailworthyInboxButton:Click()
        assert.is_true(ns.MailWindow.OnInbox())
        local watcher = _G.MailworthyTabWatcher
        watcher.scripts.OnUpdate(watcher, 0.3)
        assert.equal(InboxFrame, ns.MailWindow.Frame():GetParent(), "stays while the Inbox shows")
        InboxFrame:Hide() -- the player clicks the Send Mail tab
        SendMailFrame:Show()
        watcher.scripts.OnUpdate(watcher, 0.3)
        assert.equal(SendMailFrame, ns.MailWindow.Frame():GetParent())
        assert.is_true(ns.MailWindow.Frame():IsVisible())
        assert.is_false(ns.MailWindow.OnInbox())
        assert.equal("Send to Roknua", text("MailworthyMailSend"))
        _G.MailworthyMailSend:Click()
        WowStub.runTimers()
        assert.equal(1, #WowStub.state.sent)
        for _, line in ipairs(ns.Log.Lines()) do assert.is_nil(line:find("error", 1, true), line) end
    end)

    it("on the Send Mail tab the Send button shows, however the window got there (v0.20.1 hid it)", function()
        -- Opened on the Send Mail tab, the player looks at the Inbox, comes back.
        InboxFrame:Hide()
        SendMailFrame:Show()
        _G.MailworthyMailButton:Click()
        assert.is_true(_G.MailworthyMailSend:IsShown())
        SendMailFrame:Hide()
        InboxFrame:Show()
        local watcher = _G.MailworthyTabWatcher
        watcher.scripts.OnUpdate(watcher, 0.3)
        _G.MailworthyInboxButton:Click() -- hidden with the Send Mail tab, shown here, not "toggled off"
        assert.is_true(ns.MailWindow.Frame():IsVisible())
        assert.is_false(_G.MailworthyMailSend:IsEnabled())
        InboxFrame:Hide()
        SendMailFrame:Show()
        watcher.scripts.OnUpdate(watcher, 0.3)
        assert.is_true(ns.MailWindow.Frame():IsVisible())
        assert.is_true(_G.MailworthyMailSend:IsEnabled())
        assert.truthy(text("MailworthyMailSend"):find("^Send to"))
    end)

    it("a stale Inbox draw on the Send Mail tab is redrawn by the watcher", function()
        InboxFrame:Hide()
        SendMailFrame:Show()
        ns.MailWindow.Show("send")
        -- Something drew it while the Inbox showed (both frames shown at once, as a tab switch passes).
        SendMailFrame:Hide()
        InboxFrame:Show()
        ns.MailWindow.Refresh()
        InboxFrame:Hide()
        SendMailFrame:Show()
        assert.is_false(_G.MailworthyMailSend:IsEnabled())
        local watcher = _G.MailworthyTabWatcher
        watcher.scripts.OnUpdate(watcher, 0.3)
        assert.is_true(_G.MailworthyMailSend:IsEnabled())
        assert.truthy(ns.Report.Build():find("mail tabs: SendMailFrame shown true visible true", 1, true))
    end)

    it("on the bank alt itself: nothing is sent", function()
        ns.Config.SetBankAlt("Roknua Themicrulah")
        MailworthyDB.bankAlts["Classic Beta PvP|Alliance"] = "Rettana Quilwrit"
        ns.MailWindow.Show("send")
        assert.equal("Nothing to send", text("MailworthyMailSend"))
        assert.is_false(_G.MailworthyMailSend:IsEnabled())
        _G.MailworthyMailSend:Click()
        WowStub.runTimers()
        assert.equal(0, #WowStub.state.sent)
    end)

    it("pages long lists", function()
        for i = 1, 10 do
            WowStub.setBag(1, i % 4 + 1, nil)
        end
        WowStub.state.numSlots[1], WowStub.state.numSlots[2] = 20, 20
        for i = 1, 10 do
            WowStub.setBag(1, i, WowStub.item(4000 + i, "Ore " .. i, { count = 5, sell = 5 }))
            prices[WowStub.link(4000 + i, "Ore " .. i)] = 500
        end
        ns.MailWindow.Show("send")
        assert.equal(11, #ns.MailWindow.Result().mail)
        assert.is_true(_G.MailworthyMailPage:IsShown())
        assert.equal("1/2  >", text("MailworthyMailPage"))
        _G.MailworthyMailPage:Click()
        assert.equal("2/2  >", text("MailworthyMailPage"))
        assert.equal(3, #rowNames("MailworthyMailRow", ns.MailWindow.MAIL_ROWS))
    end)

    describe("the window and the controller (QoL pass B, operator 2026-11-09)", function()
        local function longList()
            WowStub.state.numSlots[1] = 20
            for i = 1, 18 do
                WowStub.setBag(1, i, WowStub.item(4000 + i, "Ore " .. i, { count = 5, sell = 5 }))
                prices[WowStub.link(4000 + i, "Ore " .. i)] = 500
            end
            ns.MailWindow.Show("send")
        end

        it("pagers go both ways: back from the first page is the last", function()
            longList()
            local back = _G.MailworthyMailPageBack
            assert.is_true(back:IsShown(), "shown with its page button")
            assert.equal("1/3  >", text("MailworthyMailPage"))
            back:Click()
            assert.equal("3/3  >", text("MailworthyMailPage"))
            back:Click()
            assert.equal("2/3  >", text("MailworthyMailPage"))
            _G.MailworthyMailPage:Click()
            _G.MailworthyMailPage:Click()
            assert.equal("1/3  >", text("MailworthyMailPage"), "and forward from the last is the first")
            _G.MailworthyMailRow1:Click() -- lock one: still several pages
            for i = 1, 18 do WowStub.setBag(1, i, nil) end
            ns.MailWindow.Refresh()
            assert.is_false(_G.MailworthyMailPage:IsShown())
            assert.is_false(back:IsShown(), "hidden with it")
        end)

        it("the ledger's and the friends window's pagers go back too", function()
            local store = ns.Ledger.Store()
            for i = 1, 12 do
                store.players["friend " .. i] = { name = "Friend " .. i, received = 1000 * i, sent = 0, inItems = {},
                    outItems = {}, at = 1 }
            end
            ns.LedgerUI.Show()
            assert.equal("1/3  >", text("MailworthyLedgerPage"))
            assert.is_true(_G.MailworthyLedgerPageBack:IsShown())
            _G.MailworthyLedgerPageBack:Click()
            assert.equal("3/3  >", text("MailworthyLedgerPage"))
            _G.MailworthyLedgerPage:Click()
            assert.equal("1/3  >", text("MailworthyLedgerPage"))
            ns.LedgerUI.Frame():Hide()
            for i, prof in ipairs({ 333, 197, 164, 165, 171, 186 }) do ns.Routes.Add("Friend Number" .. i, prof) end
            ns.RoutesUI.Show()
            assert.equal("1/2  >", text("MailworthyFriendsBindPage"))
            assert.is_true(_G.MailworthyFriendsBindPageBack:IsShown())
            _G.MailworthyFriendsBindPageBack:Click()
            assert.equal("2/2  >", text("MailworthyFriendsBindPage"))
            _G.MailworthyFriendsBindPageBack:Click()
            assert.equal("1/2  >", text("MailworthyFriendsBindPage"))
        end)

        it("controller: Up from the top row lands on Send, Down from the bottom row goes back to the top", function()
            ns.MailWindow.Show("send")
            ns.Nav.Reset()
            local top = ns.Nav.Current()
            assert.are_not.equal(_G.MailworthyMailSend, top)
            ns.Nav.Move("up")
            assert.equal(_G.MailworthyMailSend, ns.Nav.Current(), "one press to Send")
            ns.Nav.Move("down")
            assert.equal(top, ns.Nav.Current())
            ns.Nav.Select(_G.MailworthyMailSettings)
            ns.Nav.Move("down")
            assert.equal(top, ns.Nav.Current(), "from anywhere on the bottom row")
        end)

        it("Up doesn't jump to a Send that can't be pressed", function()
            ns.MailWindow.Show("send")
            _G.MailworthyMailRow1:Click() -- locked: Nothing to send
            assert.is_false(_G.MailworthyMailSend:IsEnabled())
            ns.Nav.Reset()
            local top = ns.Nav.Current()
            ns.Nav.Move("up")
            assert.equal(top, ns.Nav.Current())
        end)

        it("no bank alt: Choose bank alt... opens the picker, and picking one fills the list at once", function()
            ns.Config.ClearBankAlt()
            ns.MailWindow.Show("send")
            local choose = _G.MailworthyMailChooseAlt
            assert.is_true(choose:IsShown())
            assert.is_false(_G.MailworthyMailSkipBankAlt:IsShown())
            assert.equal(0, #ns.MailWindow.Result().mail)
            local texts = ns.MailWindow.Texts()
            assert.truthy(texts.total:find("would go to a bank alt", 1, true), texts.total)
            assert.equal("Pick one and this list is ready to send.", texts.note)
            assert.equal("Nothing to send", text("MailworthyMailSend"))
            choose:Click()
            assert.is_true(ns.SettingsUI.Frame():IsShown())
            assert.equal("pick", ns.SettingsUI.View())
            ns.SettingsUI.Choose("Roknua Themicrulah")
            assert.equal(1, #ns.MailWindow.Result().mail, "the mail window redrew without closing Settings")
            assert.is_false(choose:IsShown())
            assert.equal("Send to Roknua", text("MailworthyMailSend"))
        end)

        it("the no-bank-alt words", function()
            local W = ns.MailWindow
            assert.equal("Nothing to mail without a bank alt or a binding.", W.EmptyText(false))
            assert.equal("Nothing worth mailing in your bags right now.", W.EmptyText(true))
            local keep = { { result = { held = "no bank alt", gain = 4981 } }, { result = { held = "no bank alt", gain = 2980 } },
                { result = { kind = "locked", reason = "locked" } } }
            local head, note = W.NoAltText(keep, true)
            assert.equal("+79s 61c would go to a bank alt", head)
            assert.equal("Pick one and this list is ready to send; until then your bags carry the AH / DE / V tags.", note)
            head = W.NoAltText({ { result = { held = "no bank alt" } } }, false)
            assert.equal("1 item would go to a bank alt", head)
            assert.is_nil(W.NoAltText({ { result = { kind = "locked", reason = "locked" } } }, false))
        end)

        it("a setting changed in Settings redraws the mail list beside it", function()
            ns.MailWindow.Show("send")
            assert.equal(1, #ns.MailWindow.Result().mail)
            ns.SettingsUI.Show(ns.MailWindow.Frame())
            for _ = 1, 30 do _G.MailworthySettingsAmountUp:Click() end -- the bar goes past the ore's gain
            assert.equal(0, #ns.MailWindow.Result().mail, "Settings is still open")
            assert.is_true(ns.SettingsUI.Frame():IsShown())
            for _ = 1, 30 do _G.MailworthySettingsAmountDown:Click() end
            assert.equal(2, #ns.MailWindow.Result().mail, "the lowest bar: the cloth goes too")
        end)

        it("the Inbox's Send names the tab key of the player's own controller", function()
            assert.equal("Send Mail tab: R1", ns.MailWindow.InboxSendText(true))
            WowStub.state.labelStyle = "Letters"
            assert.equal("Send Mail tab: RB", ns.MailWindow.InboxSendText(true))
            assert.equal("Click Send Mail", ns.MailWindow.InboxSendText(false))
        end)
    end)

    describe("a crafter of your own (QoL pass F, operator 2026-11-09)", function()
        local SADIE = "Sadie Ember"
        local function character(name, professions)
            MailworthyDB.characters[ns.Characters.Key(name, "Classic Beta PvP", "Alliance")] = {
                name = name, realm = "Classic Beta PvP", faction = "Alliance", class = "MAGE", level = 30,
                professions = professions,
            }
        end
        before_each(function()
            -- Copper Ore is on the Mailing list (before_each above); here as metal, a blacksmith's material.
            WowStub.setBag(0, 1, WowStub.item(2770, "Copper Ore", { count = 20, sell = 5, class = 7, subclass = 7 }))
            character(SADIE, { { name = "Blacksmithing", skillLine = 164, rank = 40 } })
        end)

        it("the offer's words", function()
            local T = ns.MailWindow.OfferText
            assert.equal("|cffffd100Sadie Ember is your enchanter|r (skill 140). Send them the 3 items that disenchant instead?",
                T({ name = SADIE, profession = 333, skill = 140, count = 3, gearOnly = true }))
            assert.equal("|cffffd100Sadie Ember is your enchanter|r. Send them the 2 items they craft with instead?",
                T({ name = SADIE, profession = 333, count = 2, gearOnly = false }), "dust isn't disenchanted (Codex review)")
            assert.equal("|cffffd100Sadie Ember is your blacksmith|r. Send them the 1 item they craft with instead?",
                T({ name = SADIE, profession = 164, count = 1 }))
            assert.equal("|cffffd100Sadie Ember has First Aid|r (skill 75). Send them the 2 items they craft with instead?",
                T({ name = SADIE, profession = 129, skill = 75, count = 2 }))
        end)

        it("shows with Bind and Not for <name>; Bind makes an ordinary binding and the row goes to them", function()
            _G.MailworthyMailButton:Click()
            local offer = ns.MailWindow.Offer()
            assert.equal(SADIE, offer.name)
            assert.equal(164, offer.profession)
            assert.equal(1, offer.count)
            assert.is_true(_G.MailworthyMailOfferBind:IsShown())
            assert.equal("Not for Sadie", text("MailworthyMailOfferNot"))
            assert.is_nil(ns.MailWindow.Result().mail[1].result.to, "offered only: still to the bank alt")
            _G.MailworthyMailOfferBind:Click()
            assert.equal(SADIE, ns.MailWindow.Result().mail[1].result.to)
            assert.equal(1, ns.Routes.Count())
            assert.equal("account", ns.Routes.List()[1].scope)
            assert.is_false(_G.MailworthyMailOfferBind:IsShown())
            assert.equal("Send to Sadie", text("MailworthyMailSend"))
        end)

        it("Not for <name> is remembered for that character and profession", function()
            _G.MailworthyMailButton:Click()
            _G.MailworthyMailOfferNot:Click()
            assert.is_nil(ns.MailWindow.Offer())
            assert.equal(0, ns.Routes.Count())
            assert.is_true(ns.Routes.OfferDismissed(SADIE, 164))
            assert.is_false(ns.Routes.OfferDismissed(SADIE, 333), "another profession of theirs can still be offered")
            ns.MailWindow.Refresh()
            assert.is_nil(ns.MailWindow.Offer())
        end)

        it("never offers the bank alt, this character's own profession, a profession already bound, or with the switch off", function()
            local scan = function() return ns.Routes.Offer(ns.Bags.Evaluate(), ns.Config.BankAlt()) end
            assert.truthy(scan())
            character("Roknua Themicrulah", { { skillLine = 164, rank = 10 } })
            MailworthyDB.characters[ns.Characters.Key(SADIE, "Classic Beta PvP", "Alliance")] = nil
            assert.is_nil(scan(), "the bank alt sells: it isn't offered its own mail")
            character(SADIE, { { skillLine = 164, rank = 40 } })
            WowStub.state.professions[1] = { index = 5, name = "Blacksmithing", rank = 20, maxRank = 75, skillLine = 164 }
            assert.is_nil(scan(), "this character is a blacksmith: it keeps its metal")
            WowStub.state.professions[1] = nil
            assert.truthy(scan())
            ns.Routes.Add("Bob Surname", 164)
            assert.is_nil(scan(), "Blacksmithing is bound already")
            ns.Routes.Remove(ns.Routes.List()[1].key)
            MailworthyDB.features = { crafterOffer = false }
            _G.MailworthyMailButton:Click()
            assert.is_nil(ns.MailWindow.Offer())
            assert.is_false(_G.MailworthyMailOfferBind:IsShown())
        end)

        describe("counts what Bind would really do (Codex review)", function()
            local function offered() return ns.Routes.Offer(ns.Bags.Evaluate(), ns.Config.BankAlt()) end
            local function rowsTo(name)
                local n = 0
                for _, it in ipairs(ns.Bags.Evaluate().mail) do if it.result.to == name then n = n + 1 end end
                return n
            end

            it("an item staying today that the binding would take is counted, so the offer never understates", function()
                _G.Auctionator = nil -- no price source: the green robes stay, a binding still takes them
                character(SADIE, { { name = "Enchanting", skillLine = 333, rank = 140 } })
                WowStub.setBag(0, 4, WowStub.item(10940, "Strange Dust", { count = 5, sell = 5, class = 7, subclass = 12 }))
                WowStub.setBag(0, 5, WowStub.item(6515, "Spellbinder Robes", { quality = 2, sell = 300, class = 4, level = 20 }))
                local offer = offered()
                assert.equal(SADIE, offer.name)
                assert.is_false(offer.gearOnly)
                assert.truthy(ns.Routes.Add(offer.name, offer.profession))
                assert.equal(offer.count, rowsTo(SADIE), "what Bind diverts is what the offer said")
            end)

            it("a binding in force that wins the item leaves nothing to offer", function()
                local skill = ns.Routes.Skill
                ns.Routes.Skill = function(route) return route.to == SADIE and 40 or 10 end -- Bob the engineer is lower
                ns.Routes.Add("Bob Surname", 202)
                assert.is_nil(offered(), "lowest skill first: the ore is Bob's")
                ns.Routes.Skill = skill
            end)

            it("the crafter's real skill decides, not only the saved rank", function()
                local skill = ns.Routes.Skill
                assert.truthy(offered())
                ns.Routes.Skill = function() return 300 end -- the roster knows better: long past copper
                local past = offered()
                ns.Routes.Skill = skill
                assert.is_nil(past)
            end)

            it("a binding that would be redirected to another character isn't offered", function()
                local recipient = ns.Routes.Recipient
                ns.Routes.Recipient = function() return "Roknua Themicrulah", true end
                local redirected = offered()
                ns.Routes.Recipient = recipient
                assert.is_nil(redirected)
            end)

            it("a bank alt saved with its realm is still the bank alt", function()
                character("Roknua Themicrulah", { { skillLine = 164, rank = 10 } })
                MailworthyDB.characters[ns.Characters.Key(SADIE, "Classic Beta PvP", "Alliance")] = nil
                assert.is_nil(ns.Routes.Offer(ns.Bags.Evaluate(), "Roknua Themicrulah-Classic Beta PvP"))
            end)

            it("a full list of this character's own bindings doesn't stop an account one being offered", function()
                for i = 1, ns.Routes.MAX do ns.Routes.Add("Friend Number" .. i, "MAGE", { scope = "character" }) end
                assert.equal(ns.Routes.MAX, ns.Routes.Count())
                assert.truthy(offered())
            end)
        end)

        it("one at a time, the one that takes the most rows; hidden while a send runs", function()
            character("Anna Bolt", { { skillLine = 197, rank = 60 } }) -- a tailor: nothing of hers is on the list
            WowStub.setBag(0, 4, WowStub.item(2771, "Tin Ore", { count = 20, sell = 5, class = 7, subclass = 7 }))
            prices[WowStub.link(2771, "Tin Ore")] = 300
            _G.MailworthyMailButton:Click()
            local offer = ns.MailWindow.Offer()
            assert.equal(SADIE, offer.name)
            _G.MailworthyMailSend:Click()
            assert.is_true(ns.Mailer.Busy())
            assert.is_false(_G.MailworthyMailOfferBind:IsShown())
            ns.MailWindow.AcceptOffer()
            assert.equal(0, ns.Routes.Count(), "no binding is made mid-send")
            WowStub.runTimers()
        end)
    end)

    it("controller: Triangle opens it, Cross on Send sends, Circle closes it", function()
        WowStub.state.gamepadUI = true
        WowStub.state.activeFrame = MailFrame
        local watcher = _G.MailworthyPadWatcher
        watcher.scripts.OnUpdate(watcher, 0.2)
        _G.MailworthyPadTriangle:Click()
        assert.is_true(ns.MailWindow.Frame():IsShown())
        watcher.scripts.OnUpdate(watcher, 0.2)
        assert.equal("CLICK MailworthyPadCross:LeftButton", WowStub.state.bindings.PAD1)
        ns.Nav.Select(_G.MailworthyMailSend)
        WowStub.state.now = WowStub.state.now + 1
        _G.MailworthyPadCross:Click()
        WowStub.runTimers()
        assert.equal(1, #WowStub.state.sent)
        WowStub.state.now = WowStub.state.now + 1
        _G.MailworthyPadCircle:Click()
        assert.is_false(ns.MailWindow.Frame():IsShown())
    end)

    -- UX review U6 / U7 (2026-11-15): "..." on what opens a window; Remove asks first, Skip once doesn't.
    it("buttons that open a window end in ...; a binding's Remove asks Sure? first, Skip once is one press", function()
        ns.Routes.Add("Bob Surname", 333)
        ns.Routes.Add("Ann Other", 197)
        _G.MailworthyMailButton:Click()
        assert.equal("Settings...", text("MailworthyMailSettings"))
        assert.equal("Ledger...", text("MailworthyMailLedger"))
        assert.equal("Bank alt summary...", text("MailworthyMailSummary"))
        _G.MailworthyMailSkip1:Click()
        assert.equal("Undo skip", text("MailworthyMailSkip1"), "Skip once: one press")
        _G.MailworthyMailSkip1:Click()
        local remove = _G.MailworthyMailUnbind1
        remove:Click()
        assert.equal(2, ns.Routes.Count())
        assert.equal("Sure?", text("MailworthyMailUnbind1"))
        WowStub.runTimers(3) -- 3 s on: back to Remove, and the next press asks again
        assert.equal("Remove", text("MailworthyMailUnbind1"))
        remove:Click()
        WowStub.state.now = WowStub.state.now + 4
        remove:Click()
        assert.equal(2, ns.Routes.Count(), "a second press after the 3 s asks again")
        assert.equal("Sure?", text("MailworthyMailUnbind1"))
        -- The row now shows another binding: the armed Sure? is cancelled, nothing removed.
        ns.Routes.Remove(ns.Routes.List()[1].key)
        ns.MailWindow.Refresh()
        assert.equal("Remove", text("MailworthyMailUnbind1"))
        remove:Click()
        remove:Click()
        assert.equal(0, ns.Routes.Count())
    end)

    -- UX review U4 (2026-11-15): a row with a pick button was two D-pad stops (the row, then its pick).
    -- Now one: Square on the highlighted row moves its pick on; the button stays for the mouse.
    describe("row picks with the controller: one stop per row, Square picks", function()
        local BOB = "Bob Surname"
        local DUST, ORE
        local function tick() _G.MailworthyPadWatcher.scripts.OnUpdate(_G.MailworthyPadWatcher, 0.2) end
        local function square()
            WowStub.state.now = WowStub.state.now + 1
            _G.MailworthyPadSquare:Click()
            tick()
        end
        local function entry(id)
            for _, list in ipairs({ ns.MailWindow.Result().mail, ns.MailWindow.Result().keep }) do
                for _, it in ipairs(list) do if it.itemID == id then return it end end
            end
        end

        before_each(function()
            DUST, ORE = WowStub.link(10940, "Strange Dust"), WowStub.link(2770, "Copper Ore")
            WowStub.setBag(0, 4, WowStub.item(10940, "Strange Dust", { count = 10, sell = 2, class = 7, subclass = 12 }))
            ns.Routes.Add(BOB, 333)
            WowStub.state.gamepadUI = true
            WowStub.state.activeFrame = MailFrame
            ns.MailWindow.Show("send")
            tick()
        end)

        it("Square on the highlighted row moves its pick on, and the highlight stays with the item", function()
            assert.equal("CLICK MailworthyPadSquare:LeftButton", WowStub.state.bindings.PAD3)
            local pick = ns.MailWindow.PickFor(10940) -- the next place's segment: Me
            assert.equal("Friend", ns.MailWindow.PickText(10940), "the lit segment")
            assert.equal("Me", pick:GetText())
            assert.equal(BOB, entry(10940).result.to)
            for _, c in ipairs(ns.Nav.Candidates()) do
                assert.are_not.equal(pick, c.button, "a segment is not a D-pad stop of its own")
                assert.are_not.equal(ns.MailWindow.PickFor(10940, entry(10940).pickState), c.button)
            end
            ns.Nav.Select(ns.MailWindow.RowFor(10940))
            square()
            assert.equal(ns.Routes.MINE, ns.Routes.Picked(DUST))
            assert.equal("Me", ns.MailWindow.PickText(10940))
            assert.are_not.equal(BOB, entry(10940).result.to)
            assert.equal(ns.MailWindow.RowFor(10940), ns.Nav.Current(), "the highlight followed the item")
            square()
            assert.equal(BOB, entry(10940).result.to, "and back to the friend")
            pick:Click() -- the mouse still has its segments: Me
            assert.equal(ns.Routes.MINE, ns.Routes.Picked(DUST))
        end)

        it("nothing on a row without a pick, nor while a send runs", function()
            ns.Nav.Select(ns.MailWindow.RowFor(2770))
            square()
            assert.is_nil(ns.Routes.Picked(ORE))
            assert.is_false(ns.Locks.IsItemLocked(2770), "Square is not Cross")
            _G.MailworthyMailSend:Click()
            assert.is_true(ns.Mailer.Busy())
            local row = ns.MailWindow.RowFor(10940)
            if row then
                ns.Nav.Select(row)
                square()
            end
            assert.is_false(ns.MailWindow.PadPick())
            assert.is_nil(ns.Routes.Picked(DUST), "no pick mid-send")
            WowStub.runTimers()
        end)

        it("the row tooltip and the legend name Square only while a row has a pick", function()
            local dust = entry(10940)
            local _, _, line = ns.MailWindow.TooltipLines(dust, false, true, "Roknua", false)
            assert.truthy(line and line:find("Me: where it goes this visit", 1, true), tostring(line))
            assert.is_nil(select(3, ns.MailWindow.TooltipLines(dust, false, false, "Roknua", false)), "mouse: the button")
            assert.is_nil(select(3, ns.MailWindow.TooltipLines(dust, false, true, "Roknua", true)), "not mid-send")
            assert.is_nil(select(3, ns.MailWindow.TooltipLines(entry(2770), false, true, "Roknua", false)), "no pick")
            assert.truthy(ns.MailWindow.Footer():find(" pick", 1, true), ns.MailWindow.Footer())
            ns.Routes.Remove(ns.Routes.List()[1].key)
            ns.MailWindow.Refresh()
            assert.is_nil(ns.MailWindow.PickFor(10940))
            assert.is_nil(ns.MailWindow.Footer():find(" pick", 1, true), ns.MailWindow.Footer())
        end)
    end)
end)
