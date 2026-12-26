-- What moves on the Leather board (BoardFly.lua), and the last pieces of its design (docs/BOARD-PLAN.md, stage 4): an
-- item glides to its new board, a run's items fly to who gets them, pages that name who is next, the mouse wheel,
-- Send's tooltip, and the board with nothing to do.
local loadAddon = require("spec.support.load_addon")

local BANK_ALT, BOB = "Roknua Themicrulah", "Bob Surname"
local ALCHEMY = 171
local HERB, ORE, PELT = 2452, 2770, 4865

describe("Leather board, what moves", function()
    local ns, B

    local function setup(features)
        features = features or {}
        features.leatherBoard = true
        ns = loadAddon({ db = { features = features } })
        WowStub.state.layout = true
        ns.Fire("PLAYER_LOGIN")
        B = ns.Board.shared
        ns.Config.SetBankAlt(BANK_ALT)
        ns.Routes.Add(BOB, ALCHEMY)
        WowStub.setBag(0, 1, WowStub.item(HERB, "Swiftthistle", { count = 10, sell = 5, class = 7, subclass = 9 }))
        WowStub.setBag(0, 2, WowStub.item(ORE, "Copper Ore", { count = 20, sell = 5, class = 7, subclass = 7 }))
        WowStub.setBag(0, 3, WowStub.item(PELT, "Ruined Pelt", { quality = 0, sell = 12, class = 15 }))
    end
    before_each(function() setup() end)
    after_each(function()
        MerchantFrame:Hide()
        for _, line in ipairs(ns.Log.Lines()) do assert.is_nil(line:find("error", 1, true), line) end
    end)

    local function open()
        ns.Fire("MAIL_SHOW")
        MailFrame:Show()
        SendMailFrame:Show()
        WowStub.state.activeFrame = MailFrame
        ns.MailWindow.Show("send")
    end
    local function rowOf(id)
        for _, list in ipairs({ B.cards, B.rows }) do
            for _, row in ipairs(list) do
                if row.button:IsVisible() and row.item and row.item.itemID == id then return row end
            end
        end
    end
    --- The pieces on their way: { { frame, x, y (how far it goes) }, ... }.
    local function flying()
        local list = {}
        for group, frame in pairs(WowStub.playing) do
            assert.is_true(frame:IsShown())
            local offset = group.animations[1].offset
            list[#list + 1] = { frame = frame, x = offset[1], y = offset[2] }
        end
        return list
    end

    it("nothing moves when the window opens, or when a page or a picked item redraws it", function()
        open()
        assert.same({}, flying())
        ns.Board.Draw()
        ns.Board.Select(rowOf(ORE).item)
        assert.same({}, flying())
    end)

    it("a locked item glides from its board to Your bags, and back; it is already there when it sets out", function()
        open()
        local from = { rowOf(ORE).x, rowOf(ORE).y }
        rowOf(ORE).button:Click()
        local pieces = flying()
        assert.equal(1, #pieces)
        local row = rowOf(ORE)
        assert.are_not.equal(from[1], row.x)
        assert.is_true(pieces[1].x > 0, "to the shelves, at the right")
        WowStub.landed()
        assert.is_false(pieces[1].frame:IsShown())
        row.button:Click()
        assert.is_true(flying()[1].x < 0, "and back")
    end)

    it("closing the window ends them", function()
        open()
        rowOf(ORE).button:Click()
        assert.equal(1, #flying())
        ns.MailWindow.Frame():Hide()
        assert.same({}, flying())
        ns.MailWindow.Show("send")
        assert.same({}, flying(), "and nothing glides in when it opens again")
    end)

    it("never more than twelve at once", function()
        WowStub.state.numSlots[1] = 16
        for i = 1, 16 do
            WowStub.setBag(1, i, WowStub.item(5000 + i, "Broken Thing " .. i, { quality = 0, sell = 9, class = 15 }))
        end
        WowStub.setBag(0, 4, nil)
        open()
        ns.Board.Open("vendor")
        for i = 1, 14 do
            local row = rowOf(5000 + i)
            if row then ns.Board.Select(row.item) end
        end
        assert.is_true(#ns.Board.Selected() >= 13)
        ns.Board.LockSelected()
        assert.equal(12, #flying())
    end)

    it("while a run mails, each mail's items fly to who gets it; the board says how many went, what went is faint", function()
        open()
        _G.MailworthyBoardSend:Click()
        WowStub.runTimers()
        assert.same({}, flying(), "nothing went yet")
        ns.Fire("MAIL_SEND_SUCCESS")
        assert.equal(2, #flying(), "the ore, and the light on the bank alt's picture")
        assert.equal("1 of 1 mail sent", B.boards[1].note:GetText())
        assert.is_true(ns.Board.Gone(rowOf(ORE).item))
        assert.is_false(ns.Board.Gone(rowOf(HERB).item))
        WowStub.landed()
        WowStub.runTimers()
        ns.Fire("MAIL_SEND_SUCCESS")
        assert.equal(2, #WowStub.state.sent)
        WowStub.runTimers()
        assert.is_nil(B.gone, "the run is over")
    end)

    it("a sold stack flies to the vendor's picture", function()
        MerchantFrame:Show()
        ns.Fire("MERCHANT_SHOW")
        assert.is_true(ns.Board.Showing())
        _G.MailworthyBoardVendorAll:Click()
        assert.equal(2, #flying())
    end)

    it("off (/mw feature boardMotion off), or on a client without animations: nothing moves, everything works", function()
        setup({ boardMotion = false })
        open()
        rowOf(ORE).button:Click()
        assert.same({}, flying())
        assert.equal("bags", (ns.Board.PlaceAt(rowOf(ORE).item)))
        MailworthyDB.features.boardMotion = true
        B.pieces = nil
        rowOf(ORE).button:Click()
        assert.same({}, flying())
        _G.MailworthyBoardSend:Click()
        WowStub.runTimers()
        ns.Fire("MAIL_SEND_SUCCESS")
        assert.equal("1 of 1 mail sent", B.boards[1].note:GetText())
    end)

    describe("more boards than fit", function()
        local FRIENDS = { "Ann Other", "Cora Baker", "Dov Miller", "Eli Cooper", "Fay Tanner", "Gus Weaver", "Hal Smith" }
        local SKILLS = { 164, 165, 197, 202, 333, 185, 186 }
        before_each(function()
            for i, name in ipairs(FRIENDS) do ns.Routes.Add(name, SKILLS[i]) end
            local ids = { { 2840, "Copper Bar", 7 }, { 2318, "Light Leather", 6 }, { 2589, "Linen Cloth", 5 },
                { 4359, "Handful of Copper Bolts", 1 },
                { 10940, "Strange Dust", 12 }, { 2672, "Stringy Wolf Meat", 8 }, { 2835, "Rough Stone", 7 } }
            for i, it in ipairs(ids) do
                WowStub.setBag(0, 3 + i, WowStub.item(it[1], it[2], { count = 5, sell = 5, class = 7, subclass = it[3] }))
            end
            open()
        end)

        it("the page button names who is on the next one, all of them in its tooltip", function()
            assert.is_true(B.more:IsVisible())
            local names = ns.BoardModel.NamesOn(B.model.boards, B.columns, 2)
            assert.is_true(#names >= 1)
            assert.truthy(B.more:GetText():find("^1/2  "), B.more:GetText())
            assert.truthy(B.more:GetText():find(names[1]:match("^%S+"), 1, true), B.more:GetText())
            local tip = ns.Widgets.TipText(B.more)
            for _, name in ipairs(names) do assert.truthy(tip:find(name, 1, true), tip) end
            B.more:Click()
            assert.truthy(B.more:GetText():find("^2/2  "), "and the first page's after the last")
            assert.equal(names[1], B.boards[2].board.name)
        end)

        it("an item held over it turns the page, once each time it has been there long enough", function()
            rowOf(HERB).button.scripts.OnDragStart(rowOf(HERB).button)
            assert.is_true(ns.Board.Carrying())
            rawset(B.more, "IsMouseOver", function() return true end)
            local first = B.boards[2].board.name
            for _ = 1, 2 do B.ghost.scripts.OnUpdate(B.ghost, 0.3) end
            assert.equal(first, B.boards[2].board.name)
            B.ghost.scripts.OnUpdate(B.ghost, 0.4)
            assert.are_not.equal(first, B.boards[2].board.name)
            B.ghost.scripts.OnUpdate(B.ghost, 0.3)
            assert.are_not.equal(first, B.boards[2].board.name)
        end)

        it("a run shows the page of who the mail on its way is for", function()
            local last = B.model.boards[#B.model.boards].name
            _G.MailworthyBoardSend:Click()
            for _ = 1, 12 do
                WowStub.runTimers()
                local mail = ns.Mailer.Current()
                if not mail then break end
                local there = false
                for _, b in ipairs(B.boards) do there = there or b:IsVisible() and b.board.name == mail.to end
                assert.is_true(there, mail.to .. "'s board is on screen")
                if mail.to == last then last = nil end
                ns.Fire("MAIL_SEND_SUCCESS")
            end
            assert.is_nil(last, "up to the last one")
        end)
    end)

    it("the mouse wheel turns a board's pages and stops at both ends", function()
        WowStub.state.numSlots[1] = 16
        for i = 1, 16 do
            WowStub.setBag(1, i, WowStub.item(5000 + i, "Broken Thing " .. i, { quality = 0, sell = 9, class = 15 }))
        end
        open()
        local shelf = B.shelves.vendor
        local function wheel(by) shelf.scripts.OnMouseWheel(shelf, by) end
        local function page() return (tonumber(shelf.pager.next:GetText():match("^(%d+)"))) end
        assert.equal(1, page())
        wheel(1)
        assert.equal(1, page())
        wheel(-1)
        assert.equal(2, page())
        for _ = 1, 9 do wheel(-1) end
        assert.equal(tonumber(shelf.pager.next:GetText():match("/(%d+)")), page())
    end)

    it("Send's tooltip names everyone by their whole name and says what the total leaves out", function()
        open()
        local tip = ns.Widgets.TipText(_G.MailworthyBoardSend)
        assert.truthy(tip:find("To " .. BANK_ALT .. " and " .. BOB .. ".", 1, true), tip)
        assert.truthy(tip:find("ostage", 1, true), tip)
        assert.equal(tip, ns.Widgets.TipText(_G.MailworthyMailSend), "the list's Send says the same")
        assert.equal("To Ann Other.\nAfter the 5% AH cut.\n2 long shots: listed high, and may well not sell.",
            ns.MailWindow.SendTipText({ items = 1, recipients = { "Ann Other" }, fees = "after the 5% AH cut", longShots = 2 }))
        assert.equal(ns.MailWindow.EmptyText(true), ns.MailWindow.SendTipText({ items = 0, bankAlt = BANK_ALT }))
        assert.truthy(ns.MailWindow.SendTipText({ busy = true }):find("Stops", 1, true))
    end)

    it("nothing to do says so, with what waits elsewhere", function()
        WowStub.setBag(0, 1, nil)
        WowStub.setBag(0, 2, nil)
        open()
        assert.is_true(B.calm:IsVisible())
        assert.equal("Nothing to send", B.calm.head:GetText())
        assert.equal("", B.total:GetText(), "no +0c")
        assert.equal("1 stack for a vendor", B.calm.line:GetText())
        assert.equal("", B.boards[1].empty:GetText())
        WowStub.setBag(0, 2, WowStub.item(ORE, "Copper Ore", { count = 20, sell = 5, class = 7, subclass = 7 }))
        ns.Fire("BAG_UPDATE_DELAYED")
        assert.is_false(B.calm:IsVisible())
        local _, line = ns.Board.CalmText("mail", {})
        assert.equal("Everything here stays in your bags", line)
        assert.equal("Nothing to sell", (ns.Board.CalmText("vendor", {})))
        _, line = ns.Board.CalmText("bank", { post = 2, vendor = 1 })
        assert.equal("2 stacks to mail, 1 stack for a vendor", line)
    end)
end)
