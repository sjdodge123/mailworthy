-- The Leather board, its other views: the bank alt's own mailbox (what it lists, what it holds for the others,
-- Send back; operator, 2026-12-26: "Build it") and a board opened large, two side by side (BoardOpen.lua; operator,
-- 2026-12-24: "i want to be able to click the icon of a column (like bank) and expand the window").
local loadAddon = require("spec.support.load_addon")

local BOB, ANN, CID = "Bob Surname", "Rok Annis", "Rok Cider"
local ALCHEMY = 171
local ORE, LINEN, LEATHER, HERB, PELT = 2770, 2589, 2318, 2452, 4865

describe("Leather board, its other views", function()
    local ns, B, prices

    local function setup(o)
        o = o or {}
        ns = loadAddon({ db = { features = { leatherBoard = true } } })
        WowStub.state.layout = true
        ns.Fire("PLAYER_LOGIN")
        B = ns.Board.shared
        prices = {}
        _G.Auctionator = { API = { v1 = {
            GetAuctionPriceByItemLink = function(_, l) return prices[l] end,
            GetAuctionAgeByItemLink = function() return 0 end } } }
        ns.Config.SetBankAlt(o.main and "Roknua Themicrulah" or ns.PlayerName())
        for _, name in ipairs({ ANN, CID }) do
            MailworthyDB.characters[ns.Characters.Key(name, "Classic Beta PvP", "Alliance")] = { name = name,
                realm = "Classic Beta PvP", faction = "Alliance", class = "MAGE", level = 20 }
        end
    end
    before_each(function() setup() end)
    after_each(function() _G.Auctionator = nil end)

    local function put(slot, id, name, count, price, o)
        o = o or {}
        o.count, o.sell, o.class, o.subclass = count, o.sell or 5, o.class or 7, o.subclass or 7
        local it = WowStub.item(id, name, o)
        WowStub.setBag(0, slot, it)
        prices[it.hyperlink] = price
    end
    local function hold(who, items)
        local me = ns.Characters.Key(ns.Characters.Current())
        MailworthyDB.held = MailworthyDB.held or {}
        MailworthyDB.held[me] = MailworthyDB.held[me] or {}
        local rec = { name = who, items = {} }
        for id, n in pairs(items) do rec.items[id] = { count = n, at = 1 } end
        MailworthyDB.held[me][ns.Util.NameKey(who)] = rec
    end
    local function held(who, id)
        local e = MailworthyDB.held[ns.Characters.Key(ns.Characters.Current())][ns.Util.NameKey(who)].items[id]
        return e and e.count or 0, e and e.out
    end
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
    --- What the frame an item's card or row stands on is called.
    local function placeOf(id)
        local row = assert(rowOf(id), "no card for " .. id)
        local x, y = row.button:GetCenter()
        for _, group in ipairs({ B.boards, B.big, B.shelves }) do
            for _, f in pairs(group) do
                if f:IsVisible() then
                    local l, b, r, t = WowStub.rect(f)
                    if x > l and x < r and y > b and y < t then return (f.name:GetText():gsub(" |.*$", ""):gsub("%s+$", "")) end
                end
            end
        end
        error("its card is on no board")
    end
    local function names()
        local out = {}
        for i, b in ipairs(B.model.boards) do out[i] = b.name end
        return out
    end
    local function frameOf(name)
        for _, group in ipairs({ B.boards, B.big }) do
            for _, f in ipairs(group) do if f:IsVisible() and f.board and f.board.name == name then return f end end
        end
    end
    local function press(name)
        WowStub.state.now = WowStub.state.now + 1
        _G["MailworthyPad" .. name]:Click()
        _G.MailworthyPadWatcher.scripts.OnUpdate(_G.MailworthyPadWatcher, 0.2)
    end
    local function mail(id)
        for _, it in ipairs(ns.MailWindow.Result().mail) do if it.itemID == id then return it.result.to or "bank alt" end end
    end

    --- What is in hand, on a player's board or button.
    local function put_on(name)
        local f = frameOf(name)
        if f then return f.covers[1]:Click() end
        for _, b in ipairs(B.people) do if b:IsVisible() and b.move.to == name then return b:Click() end end
        error(name .. " has no board and no button")
    end

    describe("on the bank alt", function()
        local function bags()
            put(1, ORE, "Copper Ore", 20, 200)
            put(2, LINEN, "Linen Cloth", 10, 300, { subclass = 5 })
            put(3, LEATHER, "Light Leather", 10, 400, { subclass = 6 })
            put(4, HERB, "Swiftthistle", 10, nil, { subclass = 9 })
            put(5, PELT, "Ruined Pelt", 1, nil, { quality = 0, sell = 12, class = 15 })
        end

        it("what is worth listing is a list of its own, first; nothing of it is mailed", function()
            bags()
            open()
            assert.same({ "Auction house" }, names())
            assert.equal("Auction house", placeOf(ORE))
            assert.equal("vendor", ns.BoardModel.PlaceOf(rowOf(PELT).item))
            assert.is_true(rowOf(ORE).why:GetText():find("^%+") ~= nil, "what it brings")
            assert.truthy(frameOf("Auction house").note:GetText():find("items · +", 1, true))
            assert.equal(0, #ns.MailWindow.Result().mail)
            assert.is_true(_G.MailworthyBoardSummary:IsVisible())
            assert.is_false(B.sendBack:IsVisible(), "nothing is held")
            assert.is_false(_G.MailworthyBoard1Options:IsVisible())
        end)

        it("what it holds is on a board for each owner, greyed; Send back lights them and mails each its own", function()
            bags()
            hold(CID, { [LINEN] = 10 })
            hold(ANN, { [ORE] = 20 })
            ns.Routes.Add(BOB, ALCHEMY)
            open()
            assert.same({ "Auction house", ANN, CID, BOB }, names())
            assert.equal(ANN, placeOf(ORE))
            assert.equal("off", frameOf(ANN).look)
            assert.equal("held here · 1 stack", frameOf(ANN).note:GetText())
            assert.is_nil(mail(ORE))
            assert.equal(BOB, mail(HERB))
            B.sendBack:Click()
            assert.equal("on", frameOf(ANN).look)
            assert.equal(ANN, mail(ORE))
            assert.equal(CID, mail(LINEN))
            assert.same({ "Auction house", ANN, CID, BOB }, names(), "no board changes place")
            assert.is_true(ns.Widgets.IsToggled(B.sendBack))
            B.sendBack:Click()
            assert.is_nil(mail(ORE))
        end)

        it("one item back without Send back: onto its owner's board; and one kept while Send back is on", function()
            bags()
            hold(ANN, { [ORE] = 20, [LINEN] = 10 })
            open()
            rowOf(ORE).mark:Click()
            local f = frameOf(ANN)
            assert.equal("Send it back to " .. ANN, f.covers[1].label:GetText())
            assert.truthy(f.covers[2].label:GetText():find("It is here", 1, true))
            f.covers[1]:Click()
            assert.equal(ANN, mail(ORE))
            assert.is_nil(mail(LINEN))
            B.undo:Click()
            assert.is_nil(mail(ORE))
            B.sendBack:Click()
            rowOf(LINEN).mark:Click()
            frameOf(ANN).covers[2]:Click()
            assert.equal(ANN, mail(ORE))
            assert.is_nil(mail(LINEN), "held here, this visit")
            assert.equal(ANN, placeOf(LINEN))
        end)

        -- (operator, 2026-12-28: "If im dragging it to a column please dont block me")
        it("to anyone else, on a shelf or the list: released for this visit, or always", function()
            bags()
            hold(ANN, { [ORE] = 20 })
            hold(CID, { [LINEN] = 10 })
            open(true)
            ns.Nav.Select(rowOf(ORE).button)
            press("Square")
            local cid = frameOf(CID).covers[1]
            assert.is_nil(cid.reason)
            assert.equal("Send it to " .. CID, cid.label:GetText(), "not back: it isn't theirs")
            cid:Click()
            assert.equal(CID, mail(ORE))
            assert.is_nil(mail(LINEN), "only what was put there")
            assert.equal(CID, placeOf(ORE))
            rowOf(ORE).mark:Click()
            assert.truthy(frameOf(CID).covers[1].isHere)
            ns.Board.Cancel()
            ns.Held.Sent({ to = CID, attached = { { itemID = ORE, count = 20, item = rowOf(ORE).item } } })
            assert.equal(0, (held(ANN, ORE)), "gone to somebody else: held for its owner no more")
            hold(ANN, { [ORE] = 20 })
            ns.Bags.InputsChanged("spec")
            ns.MailWindow.Refresh()
            rowOf(ORE).mark:Click()
            frameOf("Auction house").covers[1]:Click()
            assert.equal("Auction house", placeOf(ORE))
            assert.equal(20, (held(ANN, ORE)))
            assert.is_nil((select(2, held(ANN, ORE))), "for this visit only")
            assert.equal("Always: released", B.always:GetText())
            B.always:Click()
            assert.is_true((select(2, held(ANN, ORE))))
            assert.equal("Auction house", placeOf(ORE))
            -- And held again, from its owner's button or board.
            ns.Nav.Select(rowOf(ORE).button)
            press("Square")
            local again
            for _, b in ipairs(B.people) do if b:IsVisible() and b:GetText():find("Hold for", 1, true) then again = b end end
            assert.equal("Hold for " .. ANN, again:GetText())
            again:Click()
            assert.equal(ANN, placeOf(ORE))
            assert.is_nil((select(2, held(ANN, ORE))))
        end)

        it("a stack of two characters' items stays and says why; put on one's board it goes there whole", function()
            put(1, ORE, "Copper Ore", 20, 200)
            hold(ANN, { [ORE] = 10 })
            hold(CID, { [ORE] = 10 })
            open()
            local row = rowOf(ORE)
            assert.truthy(row.why:GetText():find("'s: split it", 1, true))
            row.mark:Click()
            ns.Board.Cancel()
            B.sendBack:Click()
            assert.is_nil(mail(ORE), "Send back leaves it")
            B.sendBack:Click()
            row = rowOf(ORE)
            row.mark:Click()
            put_on(CID)
            assert.equal(CID, mail(ORE))
            ns.Held.Sent({ to = CID, attached = { { itemID = ORE, count = 20, item = rowOf(ORE).item } } })
            assert.equal(0, (held(CID, ORE)))
            assert.equal(0, (held(ANN, ORE)))
        end)

        it("held for a character the account no longer has: nobody to mail it to", function()
            put(1, ORE, "Copper Ore", 20, 200)
            hold("Gone Away", { [ORE] = 20 })
            open()
            rowOf(ORE).mark:Click()
            assert.equal("no character of yours here any more", frameOf("Gone Away").covers[1].reason)
        end)

        -- Sent here from the "to be sold" half of this one's board (Held.lua): a binding naming the other would mail it back.
        it("what was sent here to be sold is on its list, past every binding; its own switch still sends it on", function()
            bags()
            ns.Routes.Add(ANN, 164)
            local me = ns.Characters.Key(ns.Characters.Current())
            MailworthyDB.held = { [me] = { [ns.Util.NameKey(ANN)] = { name = ANN, items = {
                [ORE] = { sale = { { count = 20, at = ns.Util.Now() } } } } } } }
            open()
            assert.equal("Auction house", placeOf(ORE))
            assert.is_nil(mail(ORE))
            rowOf(ORE).mark:Click()
            put_on(ANN)
            assert.equal(ANN, mail(ORE), "the player's own move")
        end)

        it("Return to sender still wins over a move; a hard keep and a lock stay", function()
            bags()
            hold(ANN, { [ORE] = 20, [LINEN] = 10 })
            open()
            rowOf(ORE).mark:Click()
            B.shelves.bank.covers[1]:Click()
            assert.equal("Bank", placeOf(ORE))
            ns.Returns.Set(true)
            ns.MailWindow.Refresh()
            assert.equal(ANN, mail(ORE))
            rowOf(ORE).mark:Click()
            assert.is_false(ns.Board.Carrying())
            ns.Returns.Set(false)
            ns.MailWindow.Refresh()
            rowOf(LINEN).button:Click()
            B.sendBack:Click()
            assert.is_nil(mail(LINEN), "locked")
        end)

        it("List and Board switch there too, and a press on Send mails what the boards show", function()
            bags()
            hold(ANN, { [ORE] = 20 })
            open()
            _G.MailworthyBoardList:Click()
            assert.is_true(_G.MailworthyMailSummary:IsVisible())
            _G.MailworthyMailBoard:Click()
            assert.is_true(ns.Board.Showing())
            B.sendBack:Click()
            assert.equal("Send to " .. ANN:match("^%S+"), B.send:GetText())
        end)
    end)

    describe("a board opened large", function()
        before_each(function()
            setup({ main = true })
            for i = 1, 10 do put(i, 3000 + i, "Ore " .. i, 5, 900) end
            put(11, HERB, "Swiftthistle", 10, 500, { subclass = 9 })
            put(12, PELT, "Ruined Pelt", 1, nil, { quality = 0, sell = 12, class = 15 })
            ns.Routes.Add(BOB, ALCHEMY)
        end)
        local function tile(key)
            for _, t in ipairs(B.tiles) do if t:IsVisible() and t.key == key then return t end end
        end
        local bob = "p:bob surname"

        it("a press on its picture opens it, the others stand small beside it; pressed again it goes back", function()
            open()
            local width = ns.MailWindow.Frame():GetWidth()
            B.shelves.vendor.icon:Click()
            assert.is_true(B.big[1]:IsVisible())
            assert.equal("Vendor", placeOf(PELT))
            assert.is_false(B.boards[1]:IsVisible())
            assert.is_nil(rowOf(3001), "only what is open")
            assert.is_not_nil(tile("alt"))
            assert.is_not_nil(tile(bob))
            assert.is_not_nil(tile("bank"))
            assert.is_nil(tile("vendor"))
            assert.equal("10 items", tile("alt").note:GetText())
            assert.equal(width, ns.MailWindow.Frame():GetWidth(), "the window stays as wide")
            B.big[1].icon:Click()
            assert.is_false(B.big[1]:IsVisible())
            assert.is_true(B.boards[1]:IsVisible())
        end)

        it("two side by side; a third takes the second one's place; All boards", function()
            open()
            B.boards[1].icon:Click()
            tile(bob):Click()
            assert.is_true(B.big[1]:IsVisible() and B.big[2]:IsVisible())
            assert.equal(BOB, placeOf(HERB))
            assert.equal("Roknua Themicrulah", placeOf(3001))
            tile("vendor"):Click()
            assert.equal("Vendor", placeOf(PELT))
            assert.is_not_nil(tile(bob))
            B.all:Click()
            assert.is_true(B.boards[2]:IsVisible())
        end)

        it("by controller: L3 opens the board the highlight is in and puts it back, Circle shows all, then closes", function()
            open(true)
            ns.Nav.Select(rowOf(HERB).button)
            press("Open")
            assert.equal(BOB, placeOf(HERB))
            assert.is_true(B.big[1]:IsVisible())
            assert.equal(rowOf(HERB).button, ns.Nav.Current(), "still on the item")
            ns.Nav.Select(tile("vendor"))
            press("Cross")
            assert.is_true(B.big[2]:IsVisible())
            ns.Nav.Select(rowOf(HERB).button)
            press("Open")
            assert.is_false(B.big[2]:IsVisible())
            assert.is_nil(rowOf(HERB), "Bob's is small now, the vendor's open")
            press("Circle")
            assert.is_false(B.big[1]:IsVisible())
            assert.is_true(ns.Board.Showing())
            press("Circle")
            assert.is_false(ns.Board.Showing())
        end)

        it("an item moves between two opened boards, and onto a small one", function()
            open()
            B.boards[1].icon:Click()
            tile(bob):Click()
            rowOf(3001).mark:Click()
            assert.equal("Send it to " .. BOB, B.big[2].covers[1].label:GetText())
            B.big[2].covers[1]:Click()
            assert.equal(BOB, mail(3001))
            assert.equal(BOB, placeOf(3001))
            rowOf(3002).mark:Click()
            local t = tile("vendor")
            assert.equal("Vendor", (t.covers[1].label:GetText():gsub(" |.*$", ""):gsub("%s+$", "")))
            t.covers[1]:Click()
            assert.is_nil(mail(3002))
            assert.equal("2 items", tile("vendor").note:GetText())
        end)

        it("the small bank alt's board has its two places; a small board says why not in its tooltip", function()
            open()
            B.shelves.vendor.icon:Click()
            rowOf(PELT).mark:Click()
            local t = tile("alt")
            assert.equal("To sell", t.covers[1].label:GetText():gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""))
            assert.truthy(ns.Widgets.TipText(t.covers[2]):find("Send it, to be banked", 1, true))
            t.covers[2]:Click()
            assert.equal("bank alt", mail(PELT))
        end)

        it("more than a page of cards is rows, and what an item is worth is said on a card", function()
            open()
            B.boards[1].icon:Click()
            assert.truthy(rowOf(3001).why:GetText():find("auction 45s · vendor 25c", 1, true))
        end)

        it("Send shows every board again, closing the window too, and a player's opened board goes with their last item", function()
            open()
            B.boards[2].icon:Click()
            rowOf(HERB).mark:Click()
            tile("bags").covers[1]:Click()
            assert.is_false(B.big[1]:IsVisible())
            assert.is_true(B.boards[1]:IsVisible())
            B.boards[1].icon:Click()
            B.send:Click()
            assert.is_false(B.big[1]:IsVisible())
            ns.Mailer.Stop("test")
            ns.Board.Open("alt")
            ns.MailWindow.Frame():Hide()
            open()
            assert.is_false(B.big[1]:IsVisible())
        end)
    end)
end)
