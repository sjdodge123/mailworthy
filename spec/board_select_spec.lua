-- Several items at once on the Leather board (BoardSelect.lua; operator, 2026-12-24: "can people use shift+control
-- modifiers to select groups or multiple items as well?"): picked by mouse, by a button and by holding Cross; moved
-- and locked together, with one Undo.
local loadAddon = require("spec.support.load_addon")

local BANK_ALT, BOB, ALT = "Roknua Themicrulah", "Bob Surname", "Penny Lane"
local ALCHEMY = 171
local HERB, BLOOM, ORE, WOOL, PELT, PICK = 2452, 2447, 2770, 2592, 4865, 2901

describe("Leather board, several items", function()
    local ns, B

    before_each(function()
        ns = loadAddon({ db = { features = { leatherBoard = true } } })
        WowStub.state.layout = true
        ns.Fire("PLAYER_LOGIN")
        B = ns.Board.shared
        ns.Config.SetBankAlt(BANK_ALT)
        MailworthyDB.characters[ns.Characters.Key(ALT, "Classic Beta PvP", "Alliance")] = { name = ALT,
            realm = "Classic Beta PvP", faction = "Alliance", class = "MAGE", level = 20 }
        ns.Routes.Add(BOB, 333)
        for i, e in ipairs({ { HERB, "Swiftthistle", 7, 9 }, { BLOOM, "Peacebloom", 7, 9 }, { ORE, "Copper Ore", 7, 7 },
            { WOOL, "Wool Cloth", 7, 5 } }) do
            WowStub.setBag(0, i, WowStub.item(e[1], e[2], { count = 10, sell = 5, class = e[3], subclass = e[4] }))
        end
        WowStub.setBag(0, 5, WowStub.item(PELT, "Ruined Pelt", { quality = 0, sell = 12, class = 15 }))
        WowStub.setBag(0, 6, WowStub.item(PICK, "Mining Pick", { sell = 16, class = 2 }))
        _G.C_Item.GetItemSubClassInfo = function(_, sub) return ({ [9] = "Herb", [7] = "Metal & Stone", [5] = "Cloth" })[sub] end
        _G.C_Item.GetItemClassInfo = function(class) return class == 7 and "Tradeskill" or "Miscellaneous" end
    end)
    after_each(function() _G.C_Item.GetItemSubClassInfo, _G.C_Item.GetItemClassInfo = nil, nil end)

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
        error("no card for " .. id)
    end
    local function click(id, mod)
        WowStub.state.mods = mod and { [mod] = true } or {}
        rowOf(id).button:Click()
        WowStub.state.mods = {}
    end
    local function picked()
        local ids = {}
        for _, item in ipairs(ns.Board.Selected()) do ids[#ids + 1] = item.itemID end
        table.sort(ids)
        return ids
    end
    local function to(id)
        for _, item in ipairs(ns.MailWindow.Result().mail) do
            if item.itemID == id then return item.result.to or BANK_ALT end
        end
    end
    local function person(name)
        for _, b in ipairs(B.people) do if b:IsVisible() and b.move.to == name then return b end end
    end

    it("Ctrl adds and takes away, Shift takes what is in between, a plain click lets go and locks", function()
        open()
        click(HERB, "ctrl")
        click(ORE, "ctrl")
        assert.same({ HERB, ORE }, picked())
        assert.is_true(rowOf(HERB).check:IsShown())
        assert.is_false(rowOf(BLOOM).check:IsShown())
        assert.equal("2 selected, worth 1s", (B.message:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")))
        click(ORE, "ctrl")
        assert.same({ HERB }, picked())
        local items = B.model.boards[1].items
        click(items[1].itemID, "ctrl")
        click(items[1].itemID, "ctrl")
        click(items[#items].itemID, "shift")
        assert.equal(#items - 0, #picked(), "from the last one pressed to this one")
        click(BLOOM)
        assert.is_true(ns.Locks.IsItemLocked(BLOOM), "one of several picked: all of them")
        assert.is_true(ns.Locks.IsItemLocked(HERB))
        assert.same({}, picked())
        ns.Moves.Undo()
        assert.is_false(ns.Locks.IsItemLocked(BLOOM))
        assert.is_false(ns.Locks.IsItemLocked(HERB))
        click(HERB, "ctrl")
        click(ORE)
        assert.is_true(ns.Locks.IsItemLocked(ORE))
        assert.is_false(ns.Locks.IsItemLocked(HERB), "the one pressed, and no other")
        assert.same({}, picked())
    end)

    it("what no move can take can't be picked, and says why", function()
        open()
        click(PICK, "ctrl")
        assert.same({}, picked())
        assert.truthy(B.message:GetText():find("Mining Pick stays with you", 1, true))
    end)

    it("without a modifier key: Select, then a press on each; Clear ends it", function()
        open()
        _G.MailworthyBoardSelect:Click()
        assert.equal("Press the items to move or lock together.", B.message:GetText())
        click(HERB)
        click(BLOOM)
        assert.same({ BLOOM, HERB }, picked())
        assert.is_false(ns.Locks.IsItemLocked(HERB))
        _G.MailworthyBoardClearPicked:Click()
        assert.same({}, picked())
        click(HERB)
        assert.is_true(ns.Locks.IsItemLocked(HERB), "a press locks again")
    end)

    it("a board's picture with Ctrl, or while selecting, picks all of it; pressed again, none", function()
        open()
        WowStub.state.mods = { ctrl = true }
        B.boards[1].icon:Click()
        WowStub.state.mods = {}
        assert.equal(#B.model.boards[1].items, #picked())
        assert.equal(0, #B.open, "it wasn't opened")
        WowStub.state.mods = { ctrl = true }
        B.boards[1].icon:Click()
        WowStub.state.mods = {}
        assert.same({}, picked())
    end)

    it("moved together: the covers count them, what can't go is named, one Undo", function()
        ns.Locks.ToggleItem(WOOL, "x", "spec")
        open()
        for _, id in ipairs({ HERB, BLOOM, WOOL }) do click(id, "ctrl") end
        _G.MailworthyBoardMovePicked:Click()
        assert.is_true(ns.Board.Carrying())
        assert.equal("3", tostring(B.ghost.count:GetText()))
        assert.equal("Moving 3 items. Or to:", B.message:GetText())
        assert.equal("For the vendor: 2 of 3", B.shelves.vendor.covers[1].label:GetText())
        person(BOB):Click()
        assert.equal(BOB, to(HERB))
        assert.equal(BOB, to(BLOOM))
        assert.is_nil(to(WOOL))
        assert.equal("2 items go to Bob Surname, this visit. Wool Cloth stays: locked.", B.message:GetText())
        assert.same({}, picked())
        assert.equal(1, #ns.Routes.List(), "no rule was made")
        B.undo:Click()
        assert.equal(BANK_ALT, to(HERB))
        assert.equal(BANK_ALT, to(BLOOM))
    end)

    it("Always for several: just these, or all their profession uses; one Undo", function()
        open()
        click(HERB, "ctrl")
        click(BLOOM, "ctrl")
        _G.MailworthyBoardMovePicked:Click()
        person(BOB):Click()
        assert.equal("Always...", B.always:GetText())
        B.always:Click()
        WowStub.state.now = WowStub.state.now + 1
        assert.equal("Just these 2 items", _G.MailworthyBoardNote1:GetText())
        _G.MailworthyBoardNote1:Click()
        assert.truthy(ns.Routes.Get(ns.Routes.Key("item:" .. HERB, BOB)))
        assert.truthy(ns.Routes.Get(ns.Routes.Key("item:" .. BLOOM, BOB)))
        assert.is_nil(ns.Routes.Get(ns.Routes.Key(ALCHEMY, BOB)))
        B.undo:Click()
        assert.equal(1, #ns.Routes.List())
    end)

    it("dragging one of them takes them all; dragging another takes only that one", function()
        open()
        click(HERB, "ctrl")
        click(BLOOM, "ctrl")
        ns.Board.PickUp(rowOf(BLOOM).item, "drag")
        assert.equal(2, #B.carry.items)
        ns.Board.Cancel()
        assert.same({ BLOOM, HERB }, picked(), "put back: still picked")
        ns.Board.PickUp(rowOf(ORE).item, "drag")
        assert.equal(1, #B.carry.items)
        ns.Board.Cancel()
        assert.same({}, picked())
    end)

    it("what leaves the bags isn't picked any more; closing the window lets go", function()
        open()
        click(HERB, "ctrl")
        click(ORE, "ctrl")
        WowStub.setBag(0, 3, nil)
        ns.Bags.InputsChanged("spec")
        ns.MailWindow.Refresh()
        assert.same({ HERB }, picked())
        ns.MailWindow.Frame():Hide()
        assert.is_nil(B.sel)
    end)

    it("an opened board has a button for all of it and one for each kind on it", function()
        open()
        ns.Board.Open("alt")
        local f = B.big[1]
        assert.equal("All 4", f.kinds[1]:GetText())
        assert.equal("Herb 2", f.kinds[2]:GetText())
        assert.is_false(f.kinds[3]:IsVisible(), "one of a kind needs no button")
        f.kinds[2]:Click()
        assert.same({ BLOOM, HERB }, picked())
        f.kinds[1]:Click()
        assert.equal(4, #picked())
        f.kinds[1]:Click()
        assert.same({}, picked())
    end)

    describe("with the controller", function()
        local function tick() _G.MailworthyPadWatcher.scripts.OnUpdate(_G.MailworthyPadWatcher, 0.2) end
        local cross
        local function key(down)
            WowStub.state.now = WowStub.state.now + 0.1
            cross.scripts.OnClick(cross, "LeftButton", down)
        end
        local function press(name)
            WowStub.state.now = WowStub.state.now + 1
            _G["MailworthyPad" .. name]:Click()
            tick()
        end
        before_each(function()
            open(true)
            tick()
            cross = _G.MailworthyPadCross
        end)
        after_each(function() _G.IsKeyDown = nil end)

        it("a quick Cross locks at its release; held, it picks the item, and the release does nothing", function()
            ns.Nav.Select(rowOf(HERB).button)
            key(true)
            assert.is_false(ns.Locks.IsItemLocked(HERB), "not before it is known which")
            key(false)
            assert.is_true(ns.Locks.IsItemLocked(HERB))
            WowStub.runTimers()
            assert.is_nil(B.sel, "the clock was let go with it")
            ns.Nav.Select(rowOf(ORE).button)
            key(true)
            WowStub.runTimers()
            assert.same({ ORE }, picked())
            key(false)
            assert.same({ ORE }, picked())
            assert.is_false(ns.Locks.IsItemLocked(ORE))
        end)

        it("the item under the key changes while it is down: neither pressed nor picked (Codex review)", function()
            for _, late in ipairs({ false, true }) do
                local row = B.cards[1]
                ns.Nav.Select(row.button)
                local first = row.item.itemID
                key(true)
                for slot = 1, 8 do
                    local it = WowStub.state.bags[0][slot]
                    if it and it.itemID == first then WowStub.setBag(0, slot, nil) end
                end
                ns.Bags.InputsChanged("spec")
                ns.MailWindow.Refresh()
                assert.are_not.equal(first, row.item.itemID)
                if late then WowStub.runTimers() end
                key(false)
                assert.is_false(ns.Locks.IsItemLocked(row.item.itemID))
                assert.is_nil(B.sel)
            end
        end)

        it("a client that never sends the release: the key's own state decides; moving on cancels", function()
            _G.IsKeyDown = function() return false end
            ns.Nav.Select(rowOf(HERB).button)
            key(true)
            WowStub.runTimers()
            assert.is_true(ns.Locks.IsItemLocked(HERB))
            _G.IsKeyDown = nil
            ns.Nav.Select(rowOf(ORE).button)
            key(true)
            ns.Nav.Select(rowOf(BLOOM).button)
            WowStub.runTimers()
            key(false)
            assert.is_nil(B.sel)
            assert.is_false(ns.Locks.IsItemLocked(ORE))
            assert.is_false(ns.Locks.IsItemLocked(BLOOM))
        end)

        it("Cross adds more, Square moves them all, Cross puts them there; Circle lets go first", function()
            ns.Nav.Select(rowOf(HERB).button)
            key(true)
            WowStub.runTimers()
            key(false)
            ns.Nav.Select(rowOf(BLOOM).button)
            press("Cross")
            assert.same({ BLOOM, HERB }, picked())
            press("Circle")
            assert.is_nil(B.sel)
            assert.is_true(ns.Board.Showing())
            for _, id in ipairs({ HERB, BLOOM }) do
                ns.Nav.Select(rowOf(id).button)
                ns.Board.PadHold()
            end
            press("Square")
            for _ = 1, 12 do
                if ns.Nav.Current().move.to == BOB then break end
                press("Square")
            end
            press("Cross")
            assert.equal(BOB, to(HERB))
            assert.equal(BOB, to(BLOOM))
        end)

        it("on a button Cross acts at once, as everywhere else", function()
            ns.Nav.Select(_G.MailworthyBoardSelect)
            key(true)
            assert.is_true(B.selecting)
        end)
    end)
end)
