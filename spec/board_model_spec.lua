-- The Leather board's layout (BoardModel.lua): what goes on which board or shelf, and where they stand.
local loadAddon = require("spec.support.load_addon")

describe("Leather board model", function()
    local ns, M
    before_each(function()
        ns = loadAddon({ db = { features = { leatherBoard = true } } })
        ns.Fire("PLAYER_LOGIN")
        M = ns.BoardModel
    end)

    local function boards(...)
        local list = {}
        for i, n in ipairs({ ... }) do
            list[i] = { key = "b" .. i, items = {}, routes = {}, mails = 0 }
            for j = 1, n do list[i].items[j] = { itemID = j } end
        end
        return list
    end

    it("shares rows: each list one, then one more each in turn to those that need it", function()
        assert.same({ 7 }, M.Share({ 20 }, 7))
        assert.same({ 3, 2 }, M.Share({ 9, 9 }, 5))
        assert.same({ 1, 4 }, M.Share({ 1, 9 }, 5))
        assert.same({ 1, 1, 1 }, M.Share({ 5, 5, 5 }, 3))
        assert.same({ 2, 1 }, M.Share({ 2, 1 }, 9), "no more than it needs")
    end)

    it("the bank alt has the first column; the others share one, or two when they don't fit", function()
        assert.equal(2, M.Columns(boards(5)))
        assert.equal(2, M.Columns(boards(5, 2, 2)))
        assert.equal(3, M.Columns(boards(5, 4, 4)), "their items don't fit in one column")
        assert.equal(3, M.Columns(boards(1, 1, 1, 1, 1)), "four players")
        assert.equal(3, M.Columns(boards(1, 30)), "one long board gets a second lane before it pages")
        assert.equal(2, M.Columns(boards(1, 30), false), "not where the screen has no room for it")
        assert.equal(3, M.Columns(boards(1, 4, 4), false), "two players' boards still get theirs")
        assert.equal(3, M.Columns(boards(1), true, 3), "never narrower while the window is open")
        local lay = M.Layout(boards(3, 1, 1, 1, 1))
        assert.equal(1, lay.places[1].column)
        local cols = {}
        for _, p in ipairs(lay.places) do cols[p.column] = (cols[p.column] or 0) + 1 end
        assert.same({ 1, 2, 2 }, cols)
    end)

    it("no column is ever taller than the board, no two boards share space, and every board shows an item", function()
        for a = 0, 12, 4 do
            for others = 0, 14 do
                for each = 1, 9, 4 do
                    local counts = { a }
                    for i = 1, others do counts[i + 1] = each end
                    local list = boards(unpack(counts))
                    local seen, pages = { b1 = true }, M.Layout(list, 1).pages
                    for page = 1, pages do
                        local lay, bottom, cards = M.Layout(list, page), {}, 0
                        assert.is_true(#lay.places <= 1 + (M.COLUMNS - 1) * M.PER_COLUMN)
                        for _, p in ipairs(lay.places) do
                            assert.is_true(p.rows >= 1)
                            assert.is_true(p.y >= (bottom[p.column] or 0), "boards overlap")
                            assert.is_true(M.HEAD + M.FOOT + p.rows * M.ROW <= p.height, "items run out of their board")
                            bottom[p.column] = p.y + p.height + M.GAP
                            assert.is_true(p.y + p.height <= M.HEIGHT, "taller than the window's boards")
                            cards = cards + p.rows * p.lanes
                            seen[p.board.key] = true
                        end
                        assert.is_true(cards <= M.COLUMNS * M.CARDS, "more items than there are cards")
                    end
                    for _, b in ipairs(list) do assert.is_true(seen[b.key], "a board no page shows: " .. b.key) end
                end
            end
        end
    end)

    it("the columns in use share the whole width: no lane stands empty", function()
        for columns = 2, M.COLUMNS do
            for _, list in ipairs({ boards(1), boards(20), boards(9, 1), boards(1, 20), boards(20, 20), boards(2, 1, 1),
                boards(3, 9, 9), boards(1, 1, 1, 1, 1) }) do
                local lay = M.Layout(list, 1, math.max(columns, M.Columns(list)))
                local at, _, width = M.Spread(lay, 200), M.Widths(lay.columns)
                assert.is_true(width > 0)
                local right = M.MARGIN
                for c, place in ipairs(at) do
                    assert.is_true(place.x >= right, "columns overlap")
                    assert.is_true(place.width >= lay.spans[c] * 200)
                    right = place.x + place.width + M.COL_GAP
                end
                local whole = M.MARGIN + lay.columns * 200 + (lay.columns - 1) * M.COL_GAP
                assert.is_true(math.abs(right - M.COL_GAP - whole) <= #at, "a gap where a board could stand")
            end
        end
        -- Which one gets a lane nobody needs: the one whose items don't fit, else all of them alike.
        assert.same({ 2, 1 }, M.Layout(boards(20, 1), 1, 3).spans)
        assert.same({ 1, 2 }, M.Layout(boards(1, 20), 1, 3).spans)
        assert.same({ 1, 1 }, M.Layout(boards(1, 1), 1, 3).spans)
    end)

    it("the shelves fit their column whatever is in them", function()
        for v = 0, 30, 6 do
            for b = 0, 30, 10 do
                for c = 0, 30, 10 do
                    local s = { vendor = {}, bank = {}, bags = {} }
                    for i = 1, v do s.vendor[i] = {} end
                    for i = 1, b do s.bank[i] = {} end
                    for i = 1, c do s.bags[i] = {} end
                    local places, rows, last = M.ShelfLayout(s), 0, 0
                    assert.equal(3, #places)
                    for _, p in ipairs(places) do
                        assert.is_true(p.y >= last)
                        last = p.y + p.height
                        rows = rows + p.rows
                        assert.is_true(M.SHELF_HEAD + p.rows * M.SHELF_ROW <= p.height)
                    end
                    assert.is_true(last <= M.HEIGHT)
                    assert.is_true(rows <= M.SHELF_ROWS)
                end
            end
        end
    end)

    it("the window: two columns, three, and narrower ones on a small screen (a Steam Deck's)", function()
        assert.same({ 226, 764, 240 }, { M.Widths(2) })
        assert.same({ 196, 914, 240 }, { M.Widths(3) })
        assert.same({ 196, 914, 240 }, { M.Widths(3, 965) }, "a 16:9 screen has the room")
        local col, width = M.Widths(3, 843)
        assert.is_true(col >= M.LEAST and width <= 843)
        col = M.Widths(3, 500)
        assert.equal(M.LEAST, col, "never narrower than an item needs")
    end)

    it("the window: wider for the names in it, up to the screen's room; the shelves give theirs back first", function()
        assert.same({ 300, 912, 240 }, { M.Widths(2, nil, 300) })
        assert.same({ 300, 992, 320 }, { M.Widths(2, 2000, 300, 320) })
        assert.same({ 300, 965, 293 }, { M.Widths(2, 965, 300, 320) })
        assert.same({ 300, 912, 240 }, { M.Widths(2, 912, 300, 320) })
        assert.same({ 270, 852, 240 }, { M.Widths(2, 853, 300, 320) })
        assert.same({ 226, 764, 240 }, { M.Widths(2, nil, 10, 10) }, "never less than without them")
    end)

    it("pages wrap at both ends", function()
        assert.same({ 1, 3, 0 }, { M.Page(7, 3, 4) })
        assert.same({ 3, 3, 6 }, { M.Page(7, 3, 0) })
        assert.same({ 1, 1, 0 }, { M.Page(0, 3, 1) })
    end)

    it("a verdict's place: the bank alt (to sell or to bank), a player, a shelf", function()
        local K = ns.Valuation.K
        assert.same({ "alt", "sell" }, { M.PlaceOf({}, { action = "mail", route = "ah" }) })
        assert.same({ "alt", "hold" }, { M.PlaceOf({}, { action = "mail", route = "bank" }) })
        assert.equal(M.PersonKey("Bob Surname"), M.PlaceOf({}, { action = "mail", route = "friend", to = "bob surname" }))
        assert.equal("vendor", M.PlaceOf({ quality = 1 }, { action = "keep", kind = K.notWorth, vendor = 5 }))
        assert.equal("bags", M.PlaceOf({ quality = 1 }, { action = "keep", kind = K.locked }))
        assert.equal("bank", M.PlaceOf({ quality = 1 }, { action = "keep", kind = K.pinHere, pinned = true }))
    end)

    it("every kind of thing that stays has a short word or none, never an error", function()
        for id in pairs(ns.Valuation.KINDS) do
            assert.equal("string", type(M.Short({ link = "x", count = 1, vendor = 3, quality = 1,
                result = { action = "keep", kind = id, reason = "r" } })))
        end
    end)
end)
