-- The Leather board's window (Board.lua, BoardCarry.lua): what shows, moving an item by mouse and by controller,
-- the switch to the list and back.
local loadAddon = require("spec.support.load_addon")

local BANK_ALT, BOB, ALT = "Roknua Themicrulah", "Bob Surname", "Penny Lane"
local ENCHANTING, ALCHEMY, TAILORING = 333, 171, 197

describe("Leather board window", function()
    local ns, B

    local function setup(saved)
        ns = loadAddon({ db = saved or { features = { leatherBoard = true } } })
        WowStub.state.layout = true
        ns.Fire("PLAYER_LOGIN")
        B = ns.Board.shared
        ns.Config.SetBankAlt(BANK_ALT)
        MailworthyDB.characters[ns.Characters.Key(ALT, "Classic Beta PvP", "Alliance")] = { name = ALT,
            realm = "Classic Beta PvP", faction = "Alliance", class = "MAGE", level = 20 }
        WowStub.setBag(0, 1, WowStub.item(2452, "Swiftthistle", { count = 10, sell = 5, class = 7, subclass = 9 }))
        WowStub.setBag(0, 2, WowStub.item(2770, "Copper Ore", { count = 20, sell = 5, class = 7, subclass = 7 }))
        WowStub.setBag(0, 3, WowStub.item(4865, "Ruined Pelt", { quality = 0, sell = 12, class = 15 }))
    end
    before_each(function() setup() end)

    local function open(pad)
        WowStub.state.gamepadUI = pad or nil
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
    --- The name of the board or shelf an item's card stands on.
    local function placeOf(id)
        local row = assert(rowOf(id), "no card for " .. id)
        local x, y = row.button:GetCenter()
        local function holds(f)
            if not f:IsShown() then return false end
            local l, b, r, t = WowStub.rect(f)
            return x > l and x < r and y > b and y < t
        end
        for _, b in ipairs(B.boards) do if holds(b) then return (b.name:GetText():gsub(" |T.*$", "")) end end
        for key, f in pairs(B.shelves) do if holds(f) then return key end end
        error("its card is on no board")
    end
    local function button(text)
        for _, b in ipairs(B.people) do if b:IsVisible() and b:GetText():match("^%S+") == text then return b end end
    end
    local function cover(f, i) return f.covers[i or 1] end
    local function press(name)
        WowStub.state.now = WowStub.state.now + 1
        _G["MailworthyPad" .. name]:Click()
        _G.MailworthyPadWatcher.scripts.OnUpdate(_G.MailworthyPadWatcher, 0.2)
    end

    it("off, there is no board and no button to one: the window is the list's", function()
        setup({ features = { leatherBoard = false } })
        open()
        assert.is_nil(ns.Board.Frame())
        assert.is_nil(ns.MailWindow.shared.body)
        assert.is_nil(ns.MailWindow.shared.boardButton)
        assert.is_true(_G.MailworthyMailRow1:IsVisible())
    end)

    it("off by default in a release and on in an alpha or beta build", function()
        local function default(version)
            local file = assert(io.open("Mailworthy/Core.lua"))
            local line = assert(file:read("*a"):match("leatherBoard = ([^\n]+),\n"))
            file:close()
            return assert(loadstring("local ns = ... return " .. line))({ VERSION = version })
        end
        assert.is_false(default("v0.57.0"))
        assert.is_false(default("dev"))
        assert.is_true(default("v0.57.0-beta1"))
        assert.is_true(default("v0.57.0-alpha2"))
    end)

    it("each place mail goes to is a board, what stays is on a shelf, and every card stands on its own", function()
        ns.Routes.Add(BOB, ALCHEMY)
        open()
        assert.is_true(ns.Board.Showing())
        assert.is_false(_G.MailworthyMailRow1:IsVisible(), "the lists are hidden")
        assert.equal(BOB, placeOf(2452))
        assert.equal(BANK_ALT, placeOf(2770))
        assert.equal("vendor", placeOf(4865))
        assert.equal("your bank alt · 1 mail", B.boards[1].note:GetText())
        assert.equal("friend · 1 mail", B.boards[2].note:GetText())
        assert.equal("for Alchemy", rowOf(2452).why:GetText())
        assert.equal(_G.MailworthyMailSend:GetText(), B.send:GetText())
        assert.is_true(B.send:IsEnabled())
    end)

    it("a press locks an item, which goes to Your bags first, and another unlocks it", function()
        open()
        rowOf(2770).button:Click()
        assert.is_true(ns.Locks.IsItemLocked(2770))
        assert.equal("bags", placeOf(2770))
        assert.equal("locked", rowOf(2770).why:GetText())
        assert.is_true(rowOf(2770).locked[1]:IsShown() and rowOf(2770).locked[2]:IsShown(), "the lock over its icon")
        assert.is_false(rowOf(2452).locked[2]:IsShown(), "and on no other")
        rowOf(2770).button:Click()
        assert.equal(BANK_ALT, placeOf(2770))
    end)

    it("a board that goes away leaves no gap: the others take its room, in the same window", function()
        ns.Routes.Add(BOB, ALCHEMY)
        open()
        local width, before = ns.MailWindow.shared.frame:GetWidth(), B.boards[1]:GetWidth()
        assert.is_true(B.boards[2]:IsShown())
        rowOf(2452).button:Click() -- the only thing for Bob: locked
        assert.is_false(B.boards[2]:IsShown())
        assert.equal(width, ns.MailWindow.shared.frame:GetWidth())
        assert.is_true(B.boards[1]:GetWidth() > 1.9 * before)
        local _, _, right = WowStub.rect(B.boards[1])
        local left = WowStub.rect(B.shelves.vendor)
        assert.is_true(left - right <= ns.BoardModel.SHELF_SPACE + 2, "it ends where the shelves begin")
    end)

    it("the arrows are on one item at a time: under the mouse, or the controller's highlight", function()
        local function marked()
            local list = {}
            for _, rows in ipairs({ B.cards, B.rows }) do
                for _, row in ipairs(rows) do
                    if row.mark:IsVisible() then list[#list + 1] = row.item.itemID end
                end
            end
            return list
        end
        local function mouse(row, script) row.button.scripts[script](row.button) end
        open()
        assert.same({}, marked())
        mouse(rowOf(2770), "OnEnter")
        assert.same({ 2770 }, marked())
        mouse(rowOf(4865), "OnEnter")
        assert.same({ 4865 }, marked(), "a shelf's items have them too, and only one shows")
        mouse(rowOf(4865), "OnLeave")
        assert.same({}, marked())
        setup()
        open(true)
        assert.is_true(ns.Nav.Select(rowOf(2770).button) ~= false)
        assert.same({ 2770 }, marked())
        ns.Nav.Select(rowOf(4865).button)
        assert.same({ 4865 }, marked())
        ns.Nav.Select(B.send)
        assert.same({}, marked())
        ns.Nav.Select(rowOf(4865).button)
        press("Square")
        assert.same({}, marked(), "not with an item in hand")
    end)

    it("Send tells two players with one first name apart", function()
        local text = ns.MailWindow.SendText
        assert.equal("Send to Roknua, Bob", text({ "", BOB }, BANK_ALT, false))
        assert.equal("Send to Rok Nstone, Rok Androot", text({ "", "Rok Androot" }, "Rok Nstone", false))
        assert.equal("Send to Rok Nstoneandlonger +1", text({ "", "Rok Androotwithmore" }, "Rok Nstoneandlonger", false))
    end)

    describe("moving with the mouse", function()
        it("the arrows, then a player's button: this visit only, with Undo and Always", function()
            ns.Routes.Add(BOB, ENCHANTING)
            open()
            rowOf(2452).mark:Click()
            assert.is_true(ns.Board.Carrying())
            assert.is_true(B.ghost:IsShown())
            assert.truthy(button("Penny"), "an alt can be sent to")
            button("Bob"):Click()
            assert.is_false(ns.Board.Carrying())
            assert.is_false(B.ghost:IsShown())
            assert.equal(BOB, placeOf(2452))
            assert.equal("you moved it, this visit", rowOf(2452).why:GetText())
            assert.equal("Swiftthistle goes to Bob Surname, this visit.", B.message:GetText())
            assert.equal("Always...", B.always:GetText())
            assert.equal(1, #ns.Routes.List())
            B.undo:Click()
            assert.equal(BANK_ALT, placeOf(2452))
            assert.is_false(B.undo:IsShown())
        end)

        it("Always makes the rule, and Undo takes it away", function()
            ns.Routes.Add(BOB, ENCHANTING)
            open()
            rowOf(2452).mark:Click()
            button("Bob"):Click()
            B.always:Click()
            assert.equal(1, #ns.Routes.List(), "it asks which first")
            assert.equal("! Always send Bob:", (B.notice:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
            assert.equal("Just this item", _G.MailworthyBoardNote1:GetText())
            assert.equal("Alchemy materials", _G.MailworthyBoardNote2:GetText())
            WowStub.state.now = WowStub.state.now + 1
            _G.MailworthyBoardNote2:Click()
            assert.truthy(ns.Routes.Get(ns.Routes.Key(ALCHEMY, BOB)))
            assert.equal("From now on Bob Surname gets your Alchemy materials.", B.message:GetText())
            assert.is_false(B.always:IsShown())
            B.undo:Click()
            assert.is_nil(ns.Routes.Get(ns.Routes.Key(ALCHEMY, BOB)))
        end)

        it("Always, just this item: a binding for it alone, seen and removed under Mail routing", function()
            ns.Routes.Add(BOB, ENCHANTING)
            open()
            rowOf(2452).mark:Click()
            button("Bob"):Click()
            B.always:Click()
            WowStub.state.now = WowStub.state.now + 1
            _G.MailworthyBoardNote1:Click()
            local key = ns.Routes.Key("item:2452", BOB)
            assert.equal("Swiftthistle", ns.Routes.What(ns.Routes.Get(key)))
            assert.equal("From now on Bob Surname gets your Swiftthistle.", B.message:GetText())
            assert.equal("always", rowOf(2452).why:GetText(), "a rule now, not this visit's move")
            ns.Fire("MAIL_CLOSED")
            ns.MailWindow.Refresh()
            assert.equal(BOB, placeOf(2452))
            ns.RoutesUI.Show(ns.MailWindow.Frame())
            assert.is_true(_G.MailworthyFriendsRemove2:IsVisible(), "a row of its own there")
            ns.Routes.Remove(key)
            ns.MailWindow.Refresh()
            assert.equal(BANK_ALT, placeOf(2452))
        end)

        it("Always asks nothing where there is one answer; Cancel leaves the move for this visit", function()
            ns.Routes.Add(BOB, ALCHEMY)
            open()
            rowOf(2452).mark:Click()
            button("Penny"):Click()
            assert.equal("Always: this item", B.always:GetText(), "Bob's binding has the others")
            ns.Moves.Undo()
            ns.Routes.Remove(ns.Routes.Key(ALCHEMY, BOB))
            ns.Routes.Add(BOB, ENCHANTING)
            ns.MailWindow.Refresh()
            rowOf(2452).mark:Click()
            button("Bob"):Click()
            B.always:Click()
            WowStub.state.now = WowStub.state.now + 1
            _G.MailworthyBoardNote3:Click()
            assert.equal(1, #ns.Routes.List())
            assert.equal(BOB, placeOf(2452))
        end)

        it("the rest of its kind goes there too, with one Undo for all of them", function()
            WowStub.setBag(0, 5, WowStub.item(2447, "Peacebloom", { count = 5, sell = 5, class = 7, subclass = 9 }))
            WowStub.setBag(0, 6, WowStub.item(765, "Silverleaf", { count = 5, sell = 5, class = 7, subclass = 9 }))
            ns.Locks.ToggleItem(765, "x", "spec")
            ns.Routes.Add(BOB, ENCHANTING)
            open()
            rowOf(2452).mark:Click()
            button("Bob"):Click()
            assert.equal("All Alchemy (2)", B.allKind:GetText(), "a locked one stays")
            B.allKind:Click()
            assert.equal(BOB, placeOf(2447))
            assert.equal("bags", placeOf(765))
            assert.equal("2 Alchemy materials go to Bob Surname, this visit.", B.message:GetText())
            B.undo:Click()
            assert.equal(BANK_ALT, placeOf(2447))
            assert.equal(BANK_ALT, placeOf(2452))
        end)

        it("onto a board or a shelf; the bank alt's board has two places; where it is leaves it", function()
            ns.Routes.Add(BOB, ALCHEMY)
            open()
            rowOf(2770).mark:Click()
            assert.equal("Send it to Bob Surname", cover(B.boards[2]).label:GetText())
            assert.is_true(cover(B.boards[1], 1).isHere, "it is on its way there")
            assert.truthy(cover(B.boards[2]).move)
            cover(B.boards[2]):Click()
            assert.equal(BOB, placeOf(2770))
            rowOf(2770).mark:Click()
            assert.is_true(cover(B.boards[2]).isHere)
            cover(B.boards[2]):Click()
            assert.is_false(ns.Board.Carrying())
            assert.equal(BOB, placeOf(2770), "it was there: left there")
            rowOf(2770).mark:Click()
            cover(B.boards[1], 2):Click()
            assert.equal(BANK_ALT, placeOf(2770))
            assert.equal("bank", rowOf(2770).item.result.route)
            rowOf(2770).mark:Click()
            cover(B.shelves.vendor):Click()
            assert.equal("vendor", placeOf(2770))
            rowOf(2770).mark:Click()
            assert.is_nil(cover(B.boards[1], 1).reason, "no price source: to be sold all the same")
            cover(B.boards[1], 1):Click()
            assert.equal(BANK_ALT, placeOf(2770))
            assert.are_not.equal("bank", rowOf(2770).item.result.route)
            ns.Bags.SkipBankAlt(true)
            ns.MailWindow.Refresh()
            rowOf(2770).mark:Click()
            assert.equal("bank alt skipped", cover(B.boards[1], 1).reason)
            cover(B.boards[1], 1):Click()
            assert.is_true(ns.Board.Carrying(), "a place that doesn't take it does nothing")
            ns.Bags.SkipBankAlt(false)
            cover(B.shelves.bank):Click()
            assert.equal("bank", placeOf(2770))
            rowOf(2770).mark:Click()
            cover(B.shelves.bags):Click()
            assert.equal("bags", placeOf(2770))
        end)

        it("moved back to where its rule has it, it has no move left", function()
            ns.Routes.Add(BOB, ALCHEMY)
            open()
            rowOf(2452).mark:Click()
            cover(B.shelves.bags):Click()
            assert.is_true(ns.Moves.Any())
            rowOf(2452).mark:Click()
            button("Bob"):Click() -- (his board went with his only item)
            assert.equal(BOB, placeOf(2452))
            assert.is_false(ns.Moves.Any())
            assert.equal("Swiftthistle follows its own rule again.", B.message:GetText())
        end)

        it("a drag: dropped on the place under the mouse; let go anywhere else, it stays", function()
            ns.Routes.Add(BOB, ALCHEMY)
            open()
            local row = rowOf(2770)
            row.button.scripts.OnDragStart(row.button)
            assert.is_true(ns.Board.Carrying())
            row.button.scripts.OnDragStop(row.button)
            assert.is_false(ns.Board.Carrying())
            assert.equal(BANK_ALT, placeOf(2770))
            row.button.scripts.OnDragStart(row.button)
            rawset(cover(B.boards[2]), "IsMouseOver", function() return true end)
            row.button.scripts.OnDragStop(row.button)
            assert.equal(BOB, placeOf(2770))
        end)

        it("players without a board: every one can be reached by More, however few buttons fit", function()
            local names = {}
            for i = 1, 11 do
                names[i] = "Friend" .. string.char(64 + i)
                ns.Routes.Add(names[i] .. " Surname", ENCHANTING)
            end
            open()
            for _, wide in ipairs({ false, true }) do
                for _, b in ipairs(B.people) do -- (a wide font: two fit)
                    rawset(b, "GetWidth", wide and function() return 150 end or nil)
                end
                rowOf(2770).mark:Click()
                assert.truthy(B.message:GetText():find("Or to:", 1, true))
                local seen, pages = {}, 0
                repeat
                    pages = pages + 1
                    for _, b in ipairs(B.people) do if b:IsVisible() then seen[b:GetText():match("^%S+")] = true end end
                    B.morePeople:Click()
                until not B.morePeople:IsVisible() or pages > 14
                for _, name in ipairs(names) do assert.is_true(seen[name], name .. (wide and ", wide" or "")) end
                assert.is_true(seen.Penny)
                B.cancel:Click()
            end
        end)

        it("nobody left without a board: nothing asks who else", function()
            MailworthyDB.characters[ns.Characters.Key(ALT, "Classic Beta PvP", "Alliance")] = nil
            open()
            rowOf(2770).mark:Click()
            assert.is_nil(B.message:GetText():find("Or to:", 1, true))
        end)

        it("what can't be moved says why, and nothing is picked up", function()
            open()
            rowOf(2770).button:Click()
            rowOf(2770).mark:Click()
            assert.is_false(ns.Board.Carrying())
            assert.equal("Copper Ore is locked: press it to unlock it first.", B.message:GetText())
        end)

        it("Cancel, closing the window and folding it each leave the item where it was", function()
            open()
            rowOf(2770).mark:Click()
            B.cancel:Click()
            assert.is_false(ns.Board.Carrying())
            rowOf(2770).mark:Click()
            ns.MailWindow.Frame():Hide()
            assert.is_false(ns.Board.Carrying())
            assert.is_false(B.ghost:IsShown())
            assert.is_false(ns.Moves.Any())
        end)

        it("the bags change with an item in hand: it stays in hand, or is gone with the item", function()
            open()
            rowOf(2770).mark:Click()
            WowStub.setBag(0, 5, WowStub.item(2835, "Rough Stone", { count = 5, sell = 5, class = 7, subclass = 7 }))
            ns.Fire("BAG_UPDATE_DELAYED")
            assert.is_true(ns.Board.Carrying())
            WowStub.setBag(0, 2, nil)
            ns.Fire("BAG_UPDATE_DELAYED")
            assert.is_false(ns.Board.Carrying())
            assert.is_false(B.ghost:IsShown())
        end)
    end)

    describe("with a controller", function()
        before_each(function()
            ns.Routes.Add(BOB, ALCHEMY)
            open(true)
            _G.MailworthyPadWatcher.scripts.OnUpdate(_G.MailworthyPadWatcher, 0.2)
        end)

        it("starts on the first item; Cross locks it", function()
            assert.equal(B.cards[1].button, ns.Nav.Current())
            local id = B.cards[1].item.itemID
            press("Cross")
            assert.is_true(ns.Locks.IsItemLocked(id))
        end)

        it("Square picks it up and goes from place to place, only those that take it; Cross puts it there", function()
            ns.Nav.Select(rowOf(2770).button)
            press("Square")
            assert.is_true(ns.Board.Carrying())
            assert.is_false(B.ghost:IsShown(), "nothing follows a mouse that isn't used")
            for _, c in ipairs(ns.Nav.Candidates()) do assert.is_true(ns.Board.Reaches(c.button)) end
            local seen, first = {}, ns.Nav.Current()
            repeat
                local now = ns.Nav.Current()
                assert.is_nil(now.reason)
                assert.is_nil(now.isHere or nil)
                seen[#seen + 1] = now
                press("Square")
            until ns.Nav.Current() == first or #seen > 12
            assert.is_true(#seen >= 4, "the bank alt, Bob, the vendor, the bank, the bags, Penny")
            ns.Nav.Select(cover(B.boards[2]))
            press("Cross")
            assert.equal(BOB, placeOf(2770))
            assert.equal(rowOf(2770).button, ns.Nav.Current(), "the highlight goes with the item")
        end)

        it("Circle keeps an item in hand where it was; with none it closes the window", function()
            ns.Nav.Select(rowOf(2770).button)
            press("Square")
            press("Circle")
            assert.is_false(ns.Board.Carrying())
            assert.is_true(ns.Board.Showing())
            assert.equal(rowOf(2770).button, ns.Nav.Current())
            press("Circle")
            assert.is_false(ns.Board.Showing())
        end)

        it("Triangle goes to Send and back; closed, it opens the window", function()
            ns.Nav.Select(rowOf(2770).button)
            press("Triangle")
            assert.equal(B.send, ns.Nav.Current())
            press("Triangle")
            assert.equal(rowOf(2770).button, ns.Nav.Current())
            press("Circle")
            press("Triangle")
            assert.is_true(ns.Board.Showing())
        end)

        it("the highlighted item's tooltip says what Square does", function()
            local _, _, line = ns.MailWindow.TooltipLines(rowOf(2770).item, false, true, BANK_ALT, false)
            assert.truthy(line:find("to move it", 1, true))
        end)
    end)

    --- Every visible button of the window, but the ones that stand on another on purpose: an item's move mark on
    --- its card, the covers of an item in hand.
    local function assertNoButtonsOverlap(what)
        local list = {}
        local function walk(f)
            if not f:IsVisible() then return end
            local name = tostring(f:GetName())
            if f.kind == "Button" and not name:find("Move$") and not name:find("Place") and not name:find("Ghost") then
                list[#list + 1] = { name, WowStub.rect(f) }
            end
            for _, c in ipairs(f.children or {}) do walk(c) end
        end
        walk(ns.MailWindow.Frame())
        assert.is_true(#list > 5, what)
        for i, a in ipairs(list) do
            for j = i + 1, #list do
                local b = list[j]
                local w = math.min(a[4], b[4]) - math.max(a[2], b[2])
                local h = math.min(a[5], b[5]) - math.max(a[3], b[3])
                assert.is_false(w > 0.5 and h > 0.5, string.format("%s: %s and %s share %.0f x %.0f", what, a[1], b[1], w, h))
            end
        end
    end

    it("no two buttons share space, the title bar's included: one player, five, a notice, after a move, on every page", function()
        for _, players in ipairs({ 0, 1, 5, 9 }) do
            for _, pad in ipairs({ false, true }) do
                setup()
                for i = 1, 14 do
                    WowStub.setBag(1, i, WowStub.item(3000 + i, "Ore " .. i, { count = 5, sell = 5, class = 7, subclass = 7 }))
                end
                WowStub.state.numSlots[1] = 14
                for i = 1, players do ns.Routes.Add("Friend" .. string.char(64 + i) .. " Surname", ENCHANTING) end
                open(pad)
                for i = 1, players do
                    ns.Moves.Set({ rowOf(3000 + i) and rowOf(3000 + i).item or ns.MailWindow.Result().mail[i] },
                        { kind = ns.Moves.PERSON, to = "Friend" .. string.char(64 + i) .. " Surname" }, "x")
                end
                ns.MailWindow.Refresh()
                local what = players .. " players" .. (pad and ", controller" or "")
                assertNoButtonsOverlap(what)
                local function none() end
                ns.MailWindow.shared.Notices = function()
                    return { { key = "a", text = "Dana (party, leatherworker, skill 130): send Light Leather x40 and 2 more?",
                        buttons = { { text = "While grouped", press = none }, { text = "Bind", press = none },
                            { text = "Not for Bartholomeus", press = none }, { text = "Not now", press = none } } },
                        { key = "b", text = "Prices are old.", buttons = {} }, { key = "c", text = "And more.", buttons = {} } }
                end
                ns.MailWindow.Refresh()
                assert.is_true(_G.MailworthyBoardNote4:IsVisible())
                assert.is_true(_G.MailworthyBoardNoteBack:IsVisible())
                assertNoButtonsOverlap(what .. ", a notice")
                if B.more:IsVisible() then
                    B.more:Click()
                    assertNoButtonsOverlap(what .. ", the next page")
                end
                assert.is_true(ns.Board.PickUp(B.cards[1].item, "arrows"))
                assertNoButtonsOverlap(what .. ", an item in hand")
                B.shelves.vendor.covers[1]:Click()
                assert.is_true(B.undo:IsVisible())
                assertNoButtonsOverlap(what .. ", after a move")
            end
        end
    end)

    it("the covers of an item in hand hide their whole board: the bank alt's two stand edge to edge", function()
        ns.Routes.Add(BOB, ALCHEMY)
        open()
        rowOf(2452).mark:Click()
        local _, bottom, _, top = WowStub.rect(B.boards[1])
        local _, b1, _, t1 = WowStub.rect(cover(B.boards[1], 1))
        local _, b2, _, t2 = WowStub.rect(cover(B.boards[1], 2))
        assert.near(top - 4, t1, 0.5)
        assert.near(b1, t2, 0.5)
        assert.near(bottom + 4, b2, 0.5)
    end)

    it("List and Board switch and are remembered; nothing about the mail changes", function()
        ns.Routes.Add(BOB, ALCHEMY)
        open()
        local function mail()
            local out = {}
            for _, it in ipairs(ns.MailWindow.Result().mail) do out[it.itemID] = it.result.to or BANK_ALT end
            return out
        end
        local before = mail()
        _G.MailworthyBoardList:Click()
        assert.is_false(ns.Board.Showing())
        assert.is_true(_G.MailworthyMailRow1:IsVisible())
        assert.equal("list", MailworthyDB.mailView)
        assert.equal(640, ns.MailWindow.Frame():GetWidth())
        assert.same(before, mail())
        _G.MailworthyMailBoard:Click()
        assert.is_true(ns.Board.Showing())
        assert.is_nil(MailworthyDB.mailView)
        assert.same(before, mail())
    end)

    it("no bank alt: its board says so and picks one", function()
        ns.Config.ClearBankAlt()
        open()
        assert.equal("Bank alt", B.boards[1].name:GetText())
        assert.truthy(B.boards[1].empty:GetText():find("No bank alt", 1, true))
        assert.is_true(_G.MailworthyBoard1Choose:IsVisible())
        _G.MailworthyBoard1Choose:Click()
        assert.is_true(ns.SettingsUI.Frame():IsVisible())
    end)

    it("Skip once on a board, a player's or the bank alt's: it stays, greyed, to undo it", function()
        ns.Routes.Add(BOB, ALCHEMY)
        open()
        _G.MailworthyBoard2Skip:Click()
        assert.equal(BANK_ALT, placeOf(2452))
        assert.equal("friend · skipped", B.boards[2].note:GetText())
        assert.equal("Undo skip", _G.MailworthyBoard2Skip:GetText())
        _G.MailworthyBoard2Skip:Click()
        assert.equal(BOB, placeOf(2452))
        _G.MailworthyBoard1Skip:Click()
        assert.is_true(ns.Bags.BankAltSkipped())
        assert.equal("bags", placeOf(2770))
        assert.equal("for the bank alt", rowOf(2770).why:GetText())
    end)

    it("Skip once on an alt's board holds a one-time send too; Undo skip brings it back (Codex review)", function()
        ns.Routes.Add(ALT, ENCHANTING)
        open()
        rowOf(2770).mark:Click()
        button("Penny"):Click()
        assert.equal(ALT, placeOf(2770))
        _G.MailworthyBoard2Skip:Click()
        assert.equal(BANK_ALT, placeOf(2770))
        assert.equal("your alt · skipped", B.boards[2].note:GetText())
        rowOf(2452).mark:Click()
        assert.equal("skipped this time", cover(B.boards[2]).reason)
        B.cancel:Click()
        _G.MailworthyBoard2Skip:Click()
        assert.equal(ALT, placeOf(2770))
    end)

    it("a player skipped, but mailed something no binding sends: the board says how many mails, never skipped", function()
        local M = ns.BoardModel
        ns.Routes.Add(ALT, ENCHANTING)
        ns.Routes.SkipOnce(ns.Routes.Key(ENCHANTING, ALT))
        local food = { itemID = 1, link = "x", result = { action = "mail", route = "friend", to = ALT, food = true } }
        local function build(mail)
            return M.Build({ mail = mail, keep = {}, totals = { recipients = #mail > 0 and { ALT } or {},
                byRecipient = { [ALT] = { mails = 1 } } } }, { bankAlt = BANK_ALT, bindings = ns.Routes.List() }).boards[2]
        end
        local b = build({ food })
        assert.is_true(b.skipping)
        assert.is_false(b.skipped)
        assert.equal("your alt · 1 mail", ns.Board.NoteText(b, true))
        assert.is_true(build({}).skipped)
    end)

    it("one of a player's two bindings skipped in the list: their board isn't skipped", function()
        ns.Routes.Add(BOB, ENCHANTING)
        ns.Routes.Add(BOB, ALCHEMY)
        ns.Routes.SkipOnce(ns.Routes.Key(ENCHANTING, BOB))
        open()
        assert.equal(BOB, placeOf(2452))
        assert.equal("friend · 1 mail", B.boards[2].note:GetText())
        assert.equal("Skip once", _G.MailworthyBoard2Skip:GetText())
    end)

    it("the same with nothing for them, whichever of the two is skipped: they can still be sent something (Codex review)", function()
        ns.Routes.Add(BOB, ENCHANTING)
        ns.Routes.Add(BOB, TAILORING)
        for _, skip in ipairs({ ENCHANTING, TAILORING }) do
            ns.Routes.ClearSkips()
            ns.Routes.SkipOnce(ns.Routes.Key(skip, BOB))
            local b = ns.BoardModel.Build({ mail = {}, keep = {}, totals = {} },
                { bankAlt = BANK_ALT, bindings = ns.Routes.List() }).boards[2]
            assert.equal(2, #b.routes)
            assert.is_false(b.skipping)
            assert.is_false(b.skipped)
        end
        open()
        rowOf(2770).mark:Click()
        assert.is_nil(cover(B.boards[2]).reason)
        cover(B.boards[2]):Click()
        assert.equal(BOB, placeOf(2770))
    end)

    it("a long name makes its columns, and the window, wider; where the screen has no room Skip once says it whole", function()
        local long = "Bartholomeus Longbottomshire"
        ns.Routes.Add(long, ALCHEMY)
        open()
        local before = ns.MailWindow.Frame():GetWidth()
        for _, b in ipairs(B.boards) do rawset(b.name, "GetUnboundedStringWidth", function(f) return #tostring(f:GetText()) * 9 end) end
        ns.MailWindow.Refresh()
        local needs = #long * 9
        assert.is_true(needs > 226 - 46, "the case: it doesn't fit as it is")
        assert.is_true(B.boards[2].name:GetWidth() >= needs)
        assert.is_true(ns.MailWindow.Frame():GetWidth() > before)
        assert.truthy(ns.Widgets.TipText(_G.MailworthyBoard2Skip):find(long, 1, true))
    end)

    -- Operator, 2026-12-28: "I want a clean way to shift all of the BH items to BA".
    describe("all of the Bank shelf to the bank alt", function()
        local function smith(count)
            WowStub.state.professions = { { index = 1, name = "Blacksmithing", rank = 1, maxRank = 75, skillLine = 164 } }
            ns.Fire("SKILL_LINES_CHANGED")
            WowStub.state.numSlots[1] = 16
            for i = 1, count or 0 do
                WowStub.setBag(1, i, WowStub.item(3000 + i, "Ore " .. i, { count = 5, sell = 5, class = 7, subclass = 7 }))
            end
        end
        local function inside(b, f)
            local l, bottom, r, top = WowStub.rect(b)
            local fl, fb, fr, ft = WowStub.rect(f)
            return l >= fl and r <= fr and bottom >= fb and top <= ft
        end

        it("a button beside the shelf's name says how many and to whom; one press, one Undo; gone with nothing to send", function()
            smith(2)
            open()
            local b = B.toAlt
            assert.equal("All 3 to Roknua", b:GetText())
            assert.is_true(inside(b, B.shelves.bank))
            assert.truthy(ns.Widgets.TipText(b):find("these 3 items to " .. BANK_ALT, 1, true))
            assert.equal("", B.shelves.bank.note:GetText(), "the button says how many")
            b:Click()
            for _, id in ipairs({ 2770, 3001, 3002 }) do assert.equal(BANK_ALT, placeOf(id)) end
            assert.equal("3 items go to " .. BANK_ALT .. " to be banked, this visit.", ns.Moves.UndoText())
            assert.is_false(b:IsVisible())
            assert.equal("nothing", B.shelves.bank.note:GetText())
            _G.MailworthyBoardUndo:Click()
            assert.equal("bank", placeOf(2770))
            assert.is_true(b:IsVisible())
        end)

        it("not while items are picked or in hand, nor without a bank alt that takes mail", function()
            smith(2)
            open()
            _G.MailworthyBoardSelect:Click()
            assert.is_false(B.toAlt:IsVisible())
            _G.MailworthyBoardSelect:Click()
            assert.is_true(B.toAlt:IsVisible())
            ns.Board.PickUp(rowOf(2770).item, "arrows")
            assert.is_false(B.toAlt:IsVisible())
            ns.Board.Cancel()
            ns.Bags.SkipBankAlt(true)
            ns.MailWindow.Refresh()
            assert.is_false(B.toAlt:IsVisible())
            ns.Bags.SkipBankAlt(false)
            ns.Config.ClearBankAlt()
            ns.MailWindow.Refresh()
            assert.is_false(B.toAlt:IsVisible())
        end)

        it("one of them can't go: the button counts the others, and the line and the tooltip say why", function()
            smith(2)
            open()
            local refused = ns.Moves.Refused
            ns.Moves.Refused = function(item, ...)
                if item.itemID == 3001 then return "the spec says so" end
                return refused(item, ...)
            end
            ns.Bags.InputsChanged("spec")
            ns.MailWindow.Refresh()
            assert.equal("2 of 3 to Roknua", B.toAlt:GetText())
            assert.truthy(ns.Widgets.TipText(B.toAlt):find("1 can't go: the spec says so", 1, true))
            B.toAlt:Click()
            assert.equal(BANK_ALT, placeOf(2770))
            assert.equal("bank", placeOf(3001))
            assert.is_false(B.toAlt:IsVisible(), "nothing left that can go")
        end)

        -- Drawn as wide as its words are, `each` a letter (Codex review, 2026-12-28: the test had measured the button as
        -- 60 wide whatever it said).
        local function letters(b, each)
            local function wide() return #tostring(b:GetText() or "") * each end
            rawset(b, "GetFontString", function()
                return { GetStringWidth = wide, GetUnboundedStringWidth = wide, SetWidth = function() end }
            end)
            b:SetText(b:GetText() or "")
        end
        local function apart(b, f)
            local l, bottom, r, top = WowStub.rect(b)
            local fl, fb, fr, ft = WowStub.rect(f)
            return r <= fl or l >= fr or top <= fb or bottom >= ft
        end
        local function small(run) -- a screen with no room to widen
            local frame, real = ns.MailWindow.Frame(), UIParent.GetWidth
            frame:Hide() -- (what the shelves need is measured anew)
            rawset(UIParent, "GetWidth", function() return ns.BoardModel.LEAST * 2 + 330 end)
            rawset(MailFrame, "GetRight", function() return 0 end)
            open()
            run()
            rawset(UIParent, "GetWidth", real)
            rawset(MailFrame, "GetRight", nil)
        end

        it("a full shelf has its page buttons after it, and the shelves widen; with no room it stands over them", function()
            smith(16)
            open()
            letters(B.toAlt, 8)
            ns.MailWindow.Frame():Hide()
            open()
            local shelf, pager = B.shelves.bank, B.shelves.bank.pager
            assert.equal("All 17 to Roknua", B.toAlt:GetText())
            assert.is_true(B.toAlt:GetWidth() >= 16 * 8, "the case: it grew")
            assert.is_true(pager.next:IsVisible())
            assert.is_true(inside(B.toAlt, shelf))
            assert.is_true(apart(B.toAlt, pager.back) and apart(B.toAlt, pager.next))
            small(function()
                assert.is_true(B.toAlt:IsVisible())
                assert.is_true(apart(B.toAlt, shelf))
                assert.equal("", B.stays:GetText())
                assert.is_true(apart(B.toAlt, B.select))
                letters(B.toAlt, 12)
                ns.MailWindow.Refresh()
                assert.equal("All 17 BH to BA", B.toAlt:GetText(), "no room for the name: its tooltip has it")
                assert.truthy(ns.Widgets.TipText(B.toAlt):find(BANK_ALT, 1, true))
            end)
        end)

        it("the shelf opened beside another on a small screen: at its foot or on the line over it, clear of every button", function()
            smith(16)
            open()
            for _, each in ipairs({ 6, 8, 10 }) do
                small(function()
                    letters(B.toAlt, each)
                    ns.Board.Open("bank")
                    ns.Board.Open("vendor")
                    ns.MailWindow.Refresh()
                    local big
                    for _, f in ipairs(B.big) do if f:IsShown() and f.key == "bank" then big = f end end
                    assert.is_true(big.pager.next:IsVisible(), "the case")
                    assert.is_true(big:GetWidth() < 300, "and a narrow one")
                    assert.is_true(inside(B.toAlt, ns.MailWindow.Frame()))
                    for _, other in ipairs({ big.pager.next, big.pager.back, B.all, B.select, B.railNote, B.tiles[1] }) do
                        assert.is_true(apart(B.toAlt, other), B.toAlt:GetText() .. " at " .. each)
                    end
                    assert.is_true(inside(B.toAlt, big) or apart(B.toAlt, big))
                    ns.Board.ShowAll()
                end)
            end
        end)
    end)

    it("a long item name widens its column, and a shelf's the shelves; turning a page or moving it never narrows them", function()
        open()
        local frame = ns.MailWindow.Frame()
        local before, shelf = frame:GetWidth(), B.shelf
        rawset(B.cards[1].name, "GetUnboundedStringWidth", function(f)
            return tostring(f:GetText()):find("Copper Ore", 1, true) and 260 or 40
        end)
        ns.MailWindow.Refresh()
        assert.is_true(rowOf(2770).name:GetWidth() >= 260, "whole")
        local wide = frame:GetWidth()
        assert.is_true(wide > before)
        rawset(B.cards[1].name, "GetUnboundedStringWidth", function() return 40 end)
        ns.MailWindow.Refresh()
        assert.equal(wide, frame:GetWidth())
        rawset(B.rows[1].name, "GetUnboundedStringWidth", function() return 300 end)
        ns.MailWindow.Refresh()
        assert.is_true(B.shelf > shelf)
        assert.is_true(B.shelves.bags:GetWidth() == B.shelf)
        frame:Hide()
        rawset(B.rows[1].name, "GetUnboundedStringWidth", function() return 40 end)
        open()
        assert.equal(before, frame:GetWidth(), "the next visit starts again")
    end)

    it("two players with the same first name: their buttons and covers give the whole one", function()
        ns.Routes.Add(BOB, ENCHANTING)
        ns.Routes.Add("Bob Another", ENCHANTING)
        open()
        rowOf(2770).mark:Click()
        local texts = {}
        for _, b in ipairs(B.people) do if b:IsVisible() then texts[b:GetText()] = true end end
        assert.is_true(texts[BOB])
        assert.is_true(texts["Bob Another"])
    end)

    it("the same when one of them has a board already; an item's tooltip gives its player's whole name (Codex review)", function()
        ns.Routes.Add(BOB, ALCHEMY)
        ns.Routes.Add("Bob Another", ENCHANTING)
        open()
        assert.equal(BOB, placeOf(2452))
        assert.truthy((ns.MailWindow.TooltipLines(rowOf(2452).item, false, false, BANK_ALT, false)):find("Mailing to " .. BOB, 1, true))
        rowOf(2770).mark:Click()
        local texts = {}
        for _, b in ipairs(B.people) do if b:IsVisible() then texts[b:GetText()] = true end end
        assert.is_true(texts["Bob Another"])
        assert.is_nil(texts.Bob)
    end)

    describe("what waits for an answer is answered on the board", function()
        local function firstAid()
            WowStub.state.professions = { { index = 1, name = "First Aid", rank = 5, maxRank = 75, skillLine = 129 } }
            WowStub.setBag(0, 4, WowStub.item(2589, "Linen Cloth", { count = 10, sell = 5, class = 7, subclass = 5 }))
        end
        local function later() WowStub.state.now = WowStub.state.now + 1 end
        local function note() return B.notice:GetText() end

        it("the First Aid question by mouse: Here, Alt and Off on its line, and Undo", function()
            firstAid()
            open()
            assert.truthy(note():find("First Aid is at 5. Leveling it here?", 1, true))
            assert.equal("bank", placeOf(2589))
            assert.same({ "Here", "Alt", "Off" }, { _G.MailworthyBoardNote1:GetText(), _G.MailworthyBoardNote2:GetText(),
                _G.MailworthyBoardNote3:GetText() })
            assert.is_true(ns.Widgets.IsToggled(_G.MailworthyBoardNote1), "how it is now")
            assert.is_false(_G.MailworthyBoardNote4:IsVisible())
            later()
            _G.MailworthyBoardNote3:Click()
            assert.equal("off", ns.Config.Values().professionModes and ns.Config.Values().professionModes[129]
                or MailworthyCharDB.professionModes[129])
            assert.equal(BANK_ALT, placeOf(2589), "it follows the normal rule now")
            assert.is_nil(note():find("First Aid", 1, true))
            assert.truthy(B.message:GetText():find("First Aid: Off on this character", 1, true))
            B.undo:Click()
            assert.truthy(note():find("First Aid is at 5", 1, true), "asked again")
            assert.equal("bank", placeOf(2589))
        end)

        it("and by controller; the highlight doesn't land on the next question's button", function()
            firstAid()
            open(true)
            later()
            ns.Nav.Select(_G.MailworthyBoardNote2)
            press("Cross")
            assert.equal(BANK_ALT, placeOf(2589), "Alt: mailed to the bank alt to hold")
            assert.are_not.equal(_G.MailworthyBoardNote2, ns.Nav.Current())
            assert.is_true(ns.Nav.Current():IsVisible())
        end)

        it("one at a time, with a way through them; a double-click never answers the next one", function()
            local pressed = {}
            local function entry(key) return { key = key, text = key, buttons = { { text = "Do", press = function()
                pressed[#pressed + 1] = key end } } } end
            local list = { entry("one"), entry("two"), entry("three") }
            ns.MailWindow.shared.Notices = function() return list end
            open()
            assert.truthy(note():find("one", 1, true))
            assert.equal("1/3  >", _G.MailworthyBoardNoteNext:GetText())
            _G.MailworthyBoardNoteNext:Click()
            assert.truthy(note():find("two", 1, true))
            _G.MailworthyBoardNote1:Click()
            assert.same({}, pressed, "too soon after it came up")
            later()
            _G.MailworthyBoardNote1:Click()
            assert.same({ "two" }, pressed)
            _G.MailworthyBoardNoteBack:Click()
            _G.MailworthyBoardNoteBack:Click()
            assert.truthy(note():find("three", 1, true), "round to the last")
            ns.MailWindow.shared.Notices = function() return {} end
            local height = ns.MailWindow.Frame():GetHeight()
            ns.MailWindow.Refresh()
            assert.truthy(note():find("Press an item to lock it", 1, true))
            assert.equal(height, ns.MailWindow.Frame():GetHeight(), "the boards don't move when the last one is answered")
        end)
    end)

    describe("the cog on a player's board", function()
        local function pop() return _G.MailworthyBoardPop end
        local function rowText(i) return _G["MailworthyBoardPopRemove" .. i]:IsVisible() end
        it("says what they get, each binding with Skip and Remove, and Skip all once", function()
            ns.Routes.Add(BOB, ALCHEMY)
            ns.Routes.Add(BOB, TAILORING)
            open()
            _G.MailworthyBoard2Options:Click()
            assert.is_true(pop():IsVisible())
            assert.equal("What " .. BOB .. " gets", pop().title:GetText())
            assert.is_true(rowText(1))
            assert.is_true(rowText(2))
            assert.equal("Skip all once", _G.MailworthyBoardPopFoot1:GetText())
            _G.MailworthyBoardPopAct1:Click() -- one binding skipped, the other still in force
            assert.is_true(ns.Routes.Skipped(ns.Routes.Key(ALCHEMY, BOB)) or ns.Routes.Skipped(ns.Routes.Key(TAILORING, BOB)))
            assert.is_true(pop():IsVisible(), "it stays open")
            _G.MailworthyBoardPopRemove1:Click()
            assert.equal(2, #ns.Routes.Personal(), "the first press asks")
            _G.MailworthyBoardPopRemove1:Click()
            assert.equal(1, #ns.Routes.Personal())
            _G.MailworthyBoardPopShade:Click()
            assert.is_false(pop():IsVisible())
        end)
        it("by controller: Cross opens it, the D-pad stays in it, Circle closes it and the window stays", function()
            ns.Routes.Add(BOB, ALCHEMY)
            open(true)
            ns.Nav.Select(_G.MailworthyBoard2Options)
            press("Cross")
            assert.is_true(pop():IsVisible())
            assert.equal(_G.MailworthyBoardPopFoot1, ns.Nav.Current())
            for _, c in ipairs(ns.Nav.Candidates()) do assert.equal(pop(), c.button:GetParent()) end
            press("Circle")
            assert.is_false(pop():IsVisible())
            assert.is_true(ns.Board.Showing())
            assert.equal(_G.MailworthyBoard2Options, ns.Nav.Current())
            press("Square") -- on the cog: Skip once
            assert.equal(BANK_ALT, placeOf(2452))
            press("Square")
            assert.equal(BOB, placeOf(2452))
        end)
        it("goes away with its board", function()
            ns.Routes.Add(BOB, ALCHEMY)
            open()
            _G.MailworthyBoard2Options:Click()
            _G.MailworthyBoardPopRemove1:Click()
            _G.MailworthyBoardPopRemove1:Click()
            assert.is_false(pop():IsVisible())
            assert.is_false(_G.MailworthyBoardPopShade:IsVisible())
        end)
    end)

    it("a page turn, picking up and the highlight never read the bags", function()
        for i = 1, 24 do
            WowStub.setBag(1, i, WowStub.item(3000 + i, "Ore " .. i, { count = 5, sell = 5, class = 7, subclass = 7 }))
        end
        WowStub.state.numSlots[1] = 24
        open()
        local reads, real = 0, ns.Bags.Evaluate
        ns.Bags.Evaluate = function(...) reads = reads + 1 return real(...) end
        assert.is_true(_G.MailworthyBoard1Page:IsVisible())
        local first = B.cards[1].item.itemID
        _G.MailworthyBoard1Page:Click()
        assert.are_not.equal(first, B.cards[1].item.itemID)
        _G.MailworthyBoard1PageBack:Click()
        assert.equal(first, B.cards[1].item.itemID)
        B.cards[1].mark:Click()
        B.cancel:Click()
        assert.equal(0, reads)
        rowOf(first).button:Click()
        assert.is_true(reads <= 1, "a press reads them once")
        ns.Bags.Evaluate = real
        assert.truthy(ns.Board.ReportLines()[1]:find("leather board: on, shown as the board", 1, true))
    end)

    it("with Forever's art the pieces are asked for by the names its files have", function()
        local asked = {}
        _G.C_Texture = { GetAtlasInfo = function(name)
            asked[name] = true
            return { width = 10, height = 10 }
        end }
        finally(function() _G.C_Texture = nil end)
        setup()
        open()
        assert.is_true(B.metal)
        for _, name in ipairs({ "UI-Frame-PortraitMetal-CornerTopLeft", "_UI-Frame-Metal-EdgeTop", "!UI-Frame-Metal-EdgeLeft",
            "Legacy-Rewards-Tracker-background", "Legacy-Rewards-Tracker-Cards-Green", "Legacy-Rewards-Tracker-Cards-Disable",
            "Legacy-Tree-Frame-Card-Ring", "cursor_ui-cursor-move_64" }) do
            assert.is_true(asked[name], name)
        end
    end)
end)
