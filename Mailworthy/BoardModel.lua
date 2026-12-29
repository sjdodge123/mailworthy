-- What the Leather board shows (Board.lua draws it; docs/BOARD-PLAN.md): a bag scan in, boards, shelves and
-- their places out. Pure but for names and tags read through the modules a scan is made with: no frame, no
-- saved state, so a page turn or a redraw never reads the bags.
--
-- A board is a place mail goes to: the bank alt first (always there, so an item can be moved to it), then each
-- other recipient. A shelf is a place on this character: Vendor (V), Bank (BH), Your bags (the rest that stays).
local _, ns = ...

local Util = ns.Util
local Model = {}
ns.BoardModel = Model

-- Sizes, in the interface's own units (the mockup's, 2026-12-24).
Model.HEIGHT = 396                              -- the boards' and the shelves' columns
Model.HEAD, Model.ROW, Model.FOOT, Model.GAP = 40, 46, 22, 14 -- a board: name, one item, its buttons; between two
Model.SHELF_HEAD, Model.SHELF_ROW, Model.SHELF_GAP, Model.SHELF_FOOT = 34, 24, 8, 8 -- foot: the art's bottom edge
Model.SHELF_WIDTH, Model.MARGIN, Model.COL_GAP, Model.SHELF_SPACE = 240, 20, 14, 18
Model.PER_COLUMN = 3                            -- boards in one column: each still shows an item
Model.KINDS = 22 -- an opened board's line of kinds
Model.CARDS = math.floor((Model.HEIGHT - Model.HEAD - Model.FOOT) / Model.ROW) -- items in a column of one board
Model.COLUMNS = 3                               -- the most columns of boards (the bank alt's and two more)
Model.WIDE, Model.NARROW, Model.LEAST = 226, 196, 160 -- a column of two, a column of three, the least it takes
Model.ROOMY = 2 * Model.MARGIN + Model.COLUMNS * Model.NARROW + (Model.COLUMNS - 1) * Model.COL_GAP + Model.SHELF_SPACE
    + Model.SHELF_WIDTH -- the screen room three columns take

Model.ALT = "alt" -- the bank alt's board
Model.AUCTION = "ah" -- on the bank alt itself, in that one's place: what it is to list at the auction house
Model.VENDOR, Model.BANK, Model.BAGS = "vendor", "bank", "bags"
Model.SHELVES = { Model.VENDOR, Model.BANK, Model.BAGS } -- at a mailbox
Model.MAIL = "mail" -- the places the board stands at: a mailbox, Model.VENDOR, Model.BANK
Model.POST = "post" -- away from a mailbox: all that goes by mail, on one shelf
Model.EVERY_SHELF = { Model.POST, Model.VENDOR, Model.BANK, Model.BAGS }
local SHELVES_AT = { [Model.VENDOR] = { Model.POST, Model.BANK, Model.BAGS }, [Model.BANK] = { Model.POST, Model.VENDOR, Model.BAGS } }
--- Pure: the shelves beside the boards at a place, in their order.
function Model.ShelvesAt(place) return SHELVES_AT[place] or Model.SHELVES end

function Model.PersonKey(name) return "p:" .. tostring(Util.NameKey(ns.Routes.Clean(name) or name)) end

--- Where a verdict puts an item: Model.ALT (and "sell" or "hold": listed there, or banked), a person's key, or a
--- shelf. `item`: for its quality and vendor price; `result`: its verdict (default: the scan's).
--- On the bank alt itself what a bank alt would be mailed is here already: to list (Model.AUCTION) or for its bank;
--- and what it holds for another character is on that one's board ("held"; "back": on its way to them).
function Model.PlaceOf(item, result)
    local r = result or item.result or {}
    if r.heldFor then return Model.PersonKey(r.heldFor[1]), "held" end
    if r.action == "mail" and r.to then return Model.PersonKey(r.to), r.sendBack and "back" or nil end
    if (r.action == "mail" or r.held) and ns.Config.IsBankAltHere() then
        return r.route == "bank" and Model.BANK or r.route == "vendor" and Model.VENDOR or Model.AUCTION
    end
    if r.action == "mail" then return Model.ALT, r.route == "bank" and "hold" or "sell" end
    local tag = ns.BankAlt.Verdict({ result = r, quality = item.quality, vendor = item.vendor })
    if tag == "v" then return Model.VENDOR end
    if tag == "here" or tag == "craft" then return Model.BANK end
    return Model.BAGS
end

--- Where a move (Moves: { kind, to }) puts `item`, as Model.PlaceOf says it.
function Model.PlaceOfMove(move, item)
    local M = ns.Moves
    if move.kind == M.PERSON then return Model.PersonKey(move.to), item and M.GoesBack(item, move.to) and "back" or nil end
    if move.kind == M.KEEP then return Model.PersonKey(move.to), "held" end
    if move.kind == M.LIST then return Model.AUCTION end
    if move.kind == M.SELL then return Model.ALT, "sell" end
    if move.kind == M.HOLD then return Model.ALT, "hold" end
    return move.kind == M.VENDOR and Model.VENDOR or move.kind == M.BANK and Model.BANK or Model.BAGS
end

local function locksFirst(list)
    local first, rest = {}, {}
    for _, item in ipairs(list) do
        local to = ns.Valuation.Is(item.result, ns.Valuation.K.locked) and first or rest
        to[#to + 1] = item
    end
    for _, item in ipairs(rest) do first[#first + 1] = item end
    return first
end

--- The boards and shelves for a scan (Bags.Evaluate). `o`: bankAlt (its name, or nil), skipped (the bank alt is,
--- this visit), bindings (Routes.List: a player skipped once keeps a board, to undo it), seller (this is the bank
--- alt: its first board is what it is to list, and those it holds things for come next, each with a board).
--- Returns { boards = { { key, name, items, mails, who, bank, seller, skipping, skipped, none, routes = { binding keys },
--- owner, holding = stacks held here for them }, ... }, shelves = { vendor = items, bank = items, bags = items } }; the
--- bank alt's board is first. `compact`: its items are rows, not cards.
--- skipping: Skip once is on for every binding of theirs. skipped: and nothing else goes to them (a food or a bag
--- for one of the account's own isn't a binding's: it still goes, as in the list, and the board says so).
function Model.Build(scan, o)
    local totals = scan.totals or {}
    local byKey, boards = {}, {}
    local function board(key, name)
        if not byKey[key] then
            byKey[key] = { key = key, name = name, items = {}, mails = 0, routes = {}, holding = 0 }
            boards[#boards + 1] = byKey[key]
        end
        return byKey[key]
    end
    local alt = board(o.seller and Model.AUCTION or Model.ALT, o.seller and "Auction house" or o.bankAlt)
    if o.seller then
        alt.seller, alt.compact = true, true
    else
        alt.bank, alt.none, alt.skipping = true, o.bankAlt == nil, o.skipped == true
    end
    for _, to in ipairs(totals.recipients or {}) do -- the order the mails go in
        local b = to == "" and alt or board(Model.PersonKey(to), to)
        b.mails = totals.byRecipient and totals.byRecipient[to] and totals.byRecipient[to].mails or 0
    end
    for _, item in ipairs(scan.mail or {}) do
        local to = item.result.to
        local b = to and board(Model.PersonKey(to), to) or alt
        b.items[#b.items + 1] = item
        if to and not b.who then -- who they are, in a word: from what they get first
            local r = item.result
            b.who = r.sendBack and "stored this here" or r.route == "return" and "sent you this" or r.route == "payback" and "you owe them"
                or r.guild and "guild" or "friend"
        end
    end
    for _, r in ipairs(o.bindings or {}) do -- first who has one skipped: their other bindings count below, in any order
        local to = (ns.Routes.Recipient(r))
        if ns.Routes.Skipped(r.key) then board(Model.PersonKey(to), to) end
    end
    for _, r in ipairs(o.bindings or {}) do
        local b = byKey[Model.PersonKey((ns.Routes.Recipient(r)))]
        if b then
            b.routes[#b.routes + 1] = r.key
            b.inForce = b.inForce or not ns.Routes.Skipped(r.key)
            b.who = b.who or (r.scope == "guild" and "guild" or "friend")
        end
    end
    local shelves = { [Model.VENDOR] = {}, [Model.BANK] = {}, [Model.BAGS] = {} }
    for _, item in ipairs(scan.keep or {}) do
        local place, how = Model.PlaceOf(item)
        local shelf = shelves[place]
        if how == "held" then
            local b = board(place, item.result.heldFor[1])
            b.items[#b.items + 1], b.holding = item, b.holding + (item.stacks or 1)
        else
            shelf = shelf or alt.items
            shelf[#shelf + 1] = item
        end
    end
    shelves[Model.BAGS] = locksFirst(shelves[Model.BAGS])
    if o.seller then
        for _, list in pairs(scan.settings and scan.settings.held or {}) do -- also who has all of theirs on its way back
            for _, h in ipairs(list.list) do
                local b = byKey[Model.PersonKey(h.to)]
                if b then b.owner = true end
            end
        end
        local owners, rest = {}, {}
        for i = 2, #boards do
            local to = boards[i].owner and owners or rest
            to[#to + 1] = boards[i]
        end
        table.sort(owners, function(a, b) return a.name < b.name end)
        for _, b in ipairs(rest) do owners[#owners + 1] = b end
        for i, b in ipairs(owners) do boards[i + 1] = b end
    end
    for _, b in ipairs(boards) do
        if not b.bank then b.skipping = #b.routes > 0 and not b.inForce end
        b.skipped = b.skipping and #b.items == 0
    end
    return { boards = boards, shelves = shelves }
end

-- Away from a mailbox ---------------------------------------------------------------------------

Model.DOCK, Model.DOCK_OPEN = 330, 760 -- the vendor's or the bank's board of one lane; the window with two opened

--- The vendor's window or the bank's (`place`: Model.VENDOR, Model.BANK), for a scan valued as the bag tags are: one
--- board, `main` = the items that window sells or banks, and the rest on the shelves: what goes by mail on one, the
--- other place's, and Your bags. `left`: { { item, text }, ... }, what the window doesn't take though its tag says so
--- (another player mailed it here, no vendor buys it): in the bags, and its row says why.
--- Returns Model.Build's, with `dock` = place, `at` = { [item] = the key it stands on }, `notes` = { [item] = text }.
function Model.Dock(scan, place, main, left)
    local board = { key = place, name = place, dock = true, items = main, mails = 0, routes = {}, holding = 0 }
    local at, notes, shelves = {}, {}, {}
    for _, key in ipairs(Model.ShelvesAt(place)) do shelves[key] = {} end
    for _, item in ipairs(main) do at[item] = place end
    local function put(item, key)
        if at[item] then return end
        at[item] = key
        table.insert(shelves[key], item)
    end
    for _, l in ipairs(left or {}) do
        notes[l.item] = l.text
        put(l.item, Model.BAGS)
    end
    for _, list in ipairs({ scan.mail or {}, scan.keep or {} }) do
        for _, item in ipairs(list) do
            local key, how = Model.PlaceOf(item)
            if how == "held" then key = Model.BANK end -- held for another character: in this one's bank until then
            put(item, key == place and Model.BAGS or shelves[key] and key or Model.POST)
        end
    end
    -- A soulbound item a vendor buys (one tagged DE here on Your bags, as one that isn't soulbound), or one the player
    -- moved: no mail takes it, these places do (Moves.OnlyBound). One no vendor buys (a Hearthstone) is on none.
    for _, item in ipairs(scan.unmailable or {}) do
        local key = Model.PlaceOf(item)
        if item.result.moved or key == Model.VENDOR or item.result.deHere then put(item, key == place and Model.BAGS or key) end
    end
    shelves[Model.BAGS] = locksFirst(shelves[Model.BAGS])
    return { boards = { board }, shelves = shelves, dock = place, at = at, notes = notes }
end

--- Pure: lanes of that board: one, and two for more than fit in it. Never fewer while the window is open.
function Model.DockLanes(items, least) return math.max(least or 1, items > Model.CARDS and 2 or 1) end

--- Pure: Model.Layout's for it.
function Model.DockLayout(board, lanes)
    return { places = { { board = board, column = 1, y = 0, height = Model.HEIGHT, rows = Model.CARDS, lanes = lanes } },
        spans = { 1 }, page = 1, pages = 1, columns = lanes }
end

--- Pure: that board's width, the window's and the shelves'. `need`: what one item's card takes (as a column of the
--- mailbox's would); `least`: the least the window is wide. Short of `room` the shelves give first, as there.
function Model.DockWidths(lanes, room, need, shelfNeed, least)
    local function across(each) return lanes * (each - 12) + (lanes - 1) * 6 + 12 end
    local fixed = 2 * Model.MARGIN + Model.SHELF_SPACE
    local col = across(math.max(lanes > 1 and Model.WIDE or Model.DOCK, need or 0))
    local shelf = math.max(Model.SHELF_WIDTH, shelfNeed or 0)
    local over = room and fixed + col + shelf - room or 0
    if over > 0 then
        shelf = math.max(Model.SHELF_WIDTH, shelf - over)
        over = fixed + col + shelf - room
    end
    if over > 0 then col = math.max(across(Model.LEAST), col - over) end
    col = math.max(col, (least or 0) - fixed - shelf)
    return col, fixed + col + shelf, shelf
end

-- The bank alt's bank, by the character each item is stored for (Stored.lua, BoardStored.lua): a column of its own between
-- the bank's board and the shelves.
Model.STORED = "stored"
Model.STORED_WIDTH = 230 -- the least it takes

--- Pure: lines in a lane of it.
function Model.StoredRows() return math.floor((Model.HEIGHT - Model.HEAD - Model.FOOT) / Model.SHELF_ROW) end

--- Pure: its lines for `groups` (Stored.Groups), `rows` to a lane (nil: all in one): { head = group }, { item = entry },
--- or false: left empty. Whose items go on in the next lane has their name over them there too, and no name stands alone
--- at a lane's foot.
function Model.StoredLines(groups, rows)
    local lines = {}
    rows = rows or 1000
    for _, g in ipairs(groups) do
        if #lines % rows == rows - 1 then lines[#lines + 1] = false end
        lines[#lines + 1] = { head = g }
        for _, item in ipairs(g.items) do
            if #lines % rows == 0 then lines[#lines + 1] = { head = g } end
            lines[#lines + 1] = { item = item }
        end
    end
    return lines
end

--- Pure: Model.DockWidths' with that column, `needs` = what each takes whole (col: the bank's board, line: it in one-line
--- rows, stored: the column, shelf): the board's width, the window's, the shelves' and the column's. Without the last: the
--- two don't fit beside each other in `room`, and stand one above the other in one column of the first.
function Model.StoredWidths(room, needs, least)
    local fixed = 2 * Model.MARGIN + Model.COL_GAP + Model.SHELF_SPACE
    local col, side = math.max(Model.LEAST, needs.col or 0), math.max(Model.STORED_WIDTH, needs.stored or 0)
    local shelf = math.max(Model.SHELF_WIDTH, needs.shelf or 0)
    if room and fixed + col + side + Model.SHELF_WIDTH > room then
        return Model.DockWidths(1, room, math.max(needs.line or 0, side), shelf, least)
    end
    shelf = math.min(shelf, room and room - fixed - col - side or shelf)
    side = math.max(side, (least or 0) - fixed - col - shelf)
    return col, fixed + col + side + shelf, shelf, side
end

--- Pure: Model.DockLayout's with that column in it, `lines` long: the place of the bank's board, and the column's { y,
--- height, rows }. `stacked`: one above the other, the board's items in one-line rows, the height shared by what each has.
function Model.StoredLayout(board, lines, stacked)
    board.compact = stacked or nil
    local lay = Model.DockLayout(board, 1)
    if not stacked then return lay, { y = 0, height = Model.HEIGHT, rows = Model.StoredRows() } end
    local room = Model.HEIGHT - 2 * (Model.HEAD + Model.FOOT) - Model.GAP
    local rows = Model.Share({ math.max(1, #board.items), lines }, math.floor(room / Model.SHELF_ROW))
    local place, top = lay.places[1], Model.HEAD + Model.FOOT + rows[1] * Model.SHELF_ROW
    place.rows, place.height = rows[1], top
    rows = math.floor((Model.HEIGHT - top - Model.GAP - Model.HEAD - Model.FOOT) / Model.SHELF_ROW)
    return lay, { y = top + Model.GAP, height = Model.HEIGHT - top - Model.GAP, rows = rows }
end

--- Pure: `room` rows shared among lists that need `needs[i]`: each one at least, then one more each in turn
--- to those that still need it. Returns the rows of each.
function Model.Share(needs, room)
    local rows, left = {}, room
    for i in ipairs(needs) do
        rows[i] = 1
        left = left - 1
    end
    local gave = true
    while left > 0 and gave do
        gave = false
        for i, need in ipairs(needs) do
            if left > 0 and rows[i] < need then
                rows[i], left, gave = rows[i] + 1, left - 1, true
            end
        end
    end
    return rows
end

--- Pure: the rows a column has for `n` boards (all of them together).
function Model.RowsFor(n)
    return math.floor((Model.HEIGHT - n * (Model.HEAD + Model.FOOT) - (n - 1) * Model.GAP) / Model.ROW)
end

--- Pure: the items one lane of `n` boards has room for, `compact` ones in rows.
function Model.Lane(n, compact)
    return compact and math.floor((Model.HEIGHT - Model.HEAD - Model.FOOT) / Model.SHELF_ROW) or Model.RowsFor(n)
end

-- The lanes `items` need in a column that has room for `rows` of them: two at the most.
local function lanesFor(items, rows) return items > rows and 2 or 1 end

-- What the boards after the first need of their columns: how many of them, the items (each at least one), and
-- whether one column is too few.
local function othersOf(boards)
    local others, need = #boards - 1, 0
    for i = 2, #boards do need = need + math.max(1, #boards[i].items) end
    return others, need, others > Model.PER_COLUMN or (others > 1 and need > Model.RowsFor(others))
end

--- Pure: how many of `columns` the players' boards stand in, beside the bank alt's.
function Model.Across(boards, columns)
    local _, _, two = othersOf(boards)
    return two and columns - 1 or 1
end
--- Pure: the page a board is on (1 for the bank alt's: it is on each), or nil.
function Model.PageOf(boards, columns, key)
    for i, b in ipairs(boards) do
        if b.key == key then return math.max(1, math.ceil((i - 1) / (Model.Across(boards, columns) * Model.PER_COLUMN))) end
    end
    return nil
end
--- Pure: who is on page `page` (after the last comes the first): their names.
function Model.NamesOn(boards, columns, page)
    local per, names = Model.Across(boards, columns) * Model.PER_COLUMN, {}
    if (page - 1) * per >= #boards - 1 then page = 1 end
    for i = (page - 1) * per + 2, math.min(#boards, page * per + 1) do names[#names + 1] = boards[i].name end
    return names
end

--- Pure: how many lanes the window is wide: two (the bank alt, and one for everyone else) until the others don't
--- fit in one, or somebody's items don't fit in theirs; then three. `roomy` false: the screen has no room for a
--- third that only saves a page. `least`: what the window has now. It never gets narrower while it is open.
function Model.Columns(boards, roomy, least)
    local others, need, two = othersOf(boards)
    local lanes = roomy == false and 1 or lanesFor(#boards[1].items, Model.Lane(1, boards[1].compact))
    if others == 1 and roomy ~= false then lanes = lanes + lanesFor(need, Model.CARDS)
    elseif others > 0 then lanes = lanes + (two and 2 or 1) end
    if two then lanes = Model.COLUMNS end
    return math.max(2, math.min(Model.COLUMNS, math.max(lanes, least or 0)))
end

--- Pure: a column's width, the window's and the shelves', for `columns` of them where the screen has `room`
--- beside the mail window (nil: not known). `need`, `shelfNeed`: what their names take to stand whole. Short of
--- room the shelves go back to their own width, then the columns narrow: never a window over the mailbox.
function Model.Widths(columns, room, need, shelfNeed)
    local fixed = 2 * Model.MARGIN + (columns - 1) * Model.COL_GAP + Model.SHELF_SPACE
    local least = columns > 2 and Model.NARROW or Model.WIDE
    local col, shelf = math.max(least, need or 0), math.max(Model.SHELF_WIDTH, shelfNeed or 0)
    local over = room and fixed + columns * col + shelf - room or 0
    if over > 0 then -- the shelves give first: what goes in the mail reads whole before what stays
        shelf = math.max(Model.SHELF_WIDTH, shelf - over)
        over = fixed + columns * col + shelf - room
    end
    if over > 0 then col = math.max(Model.LEAST, math.floor((room - fixed - shelf) / columns)) end
    return col, fixed + columns * col + shelf, shelf
end

--- Pure: how wide a column must be for the window to be `width` wide, the shelves at their own width.
function Model.ColumnFor(columns, width)
    return math.ceil((width - 2 * Model.MARGIN - (columns - 1) * Model.COL_GAP - Model.SHELF_SPACE - Model.SHELF_WIDTH) / columns)
end

--- Pure: the boards' places on one page: the bank alt's column, then the others shared over the rest in turn.
--- `page` of the others when there are more than the columns hold; `columns`: how many lanes the window is wide
--- (Model.Columns). A lane no board needs goes to the column with the most that doesn't fit, else it is shared, so
--- nothing stands empty when a board goes (operator, 2026-12-26: "the column disappeared, which is fine, but the
--- other columns should resize and fit in"). Returns { places = { { board, column (1 is the bank alt's), y, height,
--- rows, lanes }, ... }, spans = { lanes of each column }, page, pages, columns }.
function Model.Layout(boards, page, columns)
    columns = columns or Model.Columns(boards)
    local across = Model.Across(boards, columns)
    local perPage = across * Model.PER_COLUMN
    local pages = math.max(1, math.ceil((#boards - 1) / perPage))
    page = page or 1
    if page > pages then page = 1 elseif page < 1 then page = pages end
    local held = { { boards[1] } }
    for i = 1, perPage do
        local b = boards[1 + (page - 1) * perPage + i]
        if b then
            local c = 2 + (i - 1) % across
            held[c] = held[c] or {}
            held[c][#held[c] + 1] = b
        end
    end
    local spans = {}
    for c in ipairs(held) do spans[c] = 1 end
    for _ = 1, columns - #held do
        local best, most
        for c, list in ipairs(held) do
            local items = 0
            for _, b in ipairs(list) do items = items + math.max(1, #b.items) end
            local over = items - spans[c] * Model.Lane(#list, list[1].compact)
            if over > (most or 0) then best, most = c, over end
        end
        if best then spans[best] = spans[best] + 1 end
    end
    local places = {}
    for c, list in ipairs(held) do
        local n = #list
        local needs, used = {}, 0
        for i, b in ipairs(list) do needs[i] = math.max(1, math.ceil(#b.items / spans[c])) end
        local rows = Model.Share(needs, Model.Lane(n, list[1].compact))
        local tall = list[1].compact and Model.SHELF_ROW or Model.ROW
        for _, r in ipairs(rows) do used = used + r end
        -- What the rows leave is shared, so a column's boards end where the others' do.
        local spare = math.floor((Model.HEIGHT - n * (Model.HEAD + Model.FOOT) - (n - 1) * Model.GAP
            - used * tall) / n)
        local y = 0
        for i, b in ipairs(list) do
            local height = Model.HEAD + Model.FOOT + rows[i] * tall + spare
            places[#places + 1] = { board = b, column = c, y = y, height = height, rows = rows[i], lanes = spans[c] }
            y = y + height + Model.GAP
        end
    end
    return { places = places, spans = spans, page = page, pages = pages, columns = columns }
end

--- Pure: where each column of a layout stands, its lanes `col` wide: { { x, width }, ... } from the window's left
--- edge. Lanes no column took are shared among them.
function Model.Spread(lay, col)
    local used, spare = 0, lay.columns
    for _, span in ipairs(lay.spans) do used, spare = used + 1, spare - span end
    local more = spare * (col + Model.COL_GAP) / used
    local list, x = {}, Model.MARGIN
    for c, span in ipairs(lay.spans) do
        local width = math.floor(span * col + (span - 1) * Model.COL_GAP + more)
        list[c] = { x = x, width = width }
        x = x + width + Model.COL_GAP
    end
    return list
end

--- Pure: opened boards `counts` items each, side by side in `width`: { { x, width, rows, lanes, compact }, ... }.
--- Cards where they all fit, else rows; `most`: the cards there are for them; `need`: what a card must have to stand
--- whole (a second lane only where it has that).
function Model.OpenLayout(counts, width, most, need)
    local list, n = {}, #counts
    local each = math.floor((width - (n - 1) * Model.COL_GAP) / n)
    for i, count in ipairs(counts) do
        local lanes = math.max(1, math.min(math.floor((each - 6) / (math.max(Model.NARROW - 12, need or 0) + 6)),
            math.floor(most / n / Model.CARDS)))
        local compact = count > lanes * Model.OpenRows(false)
        list[i] = { x = (i - 1) * (each + Model.COL_GAP), width = each, lanes = lanes, compact = compact,
            rows = Model.OpenRows(compact) }
    end
    return list
end

--- Pure: how wide `counts` opened boards are, side by side, for a card of `need` to stand whole in each lane (two lanes
--- where one doesn't hold the board's items, and there are cards for both).
function Model.OpenWidth(counts, most, need)
    local n, each = #counts, 0
    for _, count in ipairs(counts) do
        local lanes = math.max(1, math.min(2, math.ceil(count / Model.OpenRows(false)), math.floor(most / n / Model.CARDS)))
        if count > lanes * Model.OpenRows(false) then lanes = 1 end -- one-line rows (OpenLayout)
        each = math.max(each, lanes * need + (lanes - 1) * 6 + 12)
    end
    return n * each + (n - 1) * Model.COL_GAP
end

--- Pure: the shelves' places: { { key, items, y, height, rows }, ... } down their one column. `keys`: which (Model.ShelvesAt).
function Model.ShelfLayout(shelves, keys)
    keys = keys or Model.SHELVES
    local n, needs, used = #keys, {}, 0
    for i, key in ipairs(keys) do needs[i] = math.max(1, #shelves[key]) end
    local fixed = n * (Model.SHELF_HEAD + Model.SHELF_FOOT) + (n - 1) * Model.SHELF_GAP
    local room = math.floor((Model.HEIGHT - fixed) / Model.SHELF_ROW)
    local rows = Model.Share(needs, room)
    for _, r in ipairs(rows) do used = used + r end
    local spare = math.floor((Model.HEIGHT - fixed - used * Model.SHELF_ROW) / n)
    local places, y = {}, 0
    for i, key in ipairs(keys) do
        local height = Model.SHELF_HEAD + rows[i] * Model.SHELF_ROW + Model.SHELF_FOOT + spare
        places[i] = { key = key, items = shelves[key], y = y, height = height, rows = rows[i] }
        y = y + height + Model.SHELF_GAP
    end
    return places
end
--- Pure: items in a lane of an opened board: under its name it has a line of buttons that pick a kind (BoardSelect.lua).
function Model.OpenRows(compact)
    return math.floor((Model.HEIGHT - Model.HEAD - Model.KINDS - Model.FOOT) / (compact and Model.SHELF_ROW or Model.ROW))
end
--- The most shelf rows on screen.
Model.SHELF_ROWS = math.floor((Model.HEIGHT - 3 * (Model.SHELF_HEAD + Model.SHELF_FOOT) - 2 * Model.SHELF_GAP) / Model.SHELF_ROW)

--- Pure: page `page` of `count` entries, `perPage` each, wrapping at both ends: the page, the pages, the
--- first entry's index less one.
function Model.Page(count, perPage, page)
    local pages = math.max(1, math.ceil((count or 0) / math.max(1, perPage)))
    page = page or 1
    if page > pages then page = 1 elseif page < 1 then page = pages end
    return page, pages, (page - 1) * perPage
end

--- Pure: the words of a chip without its letters: "AH long shot" -> "long shot".
local function chipWords(chip) return (tostring(chip[1]):gsub("^%u%u?%s+", "")) end

--- The bag tag's letters and colours for a mailed item, for its picture's corner (Palette), or nil.
function Model.Tag(item)
    local r = item.result or {}
    if r.to then return (r.route == "return" or r.route == "payback") and ns.Palette.R or ns.Palette.F end
    if r.route == "bank" then return ns.Palette.BA end
    return ({ ah = ns.Palette.AH, de = ns.Palette.DE, vendor = ns.Palette.V })[r.route]
end

-- What an item's card is about: its verdict, or, moved by hand to where a rule has it by now (Always was pressed),
-- that rule's.
local function verdictOf(item)
    local r, ruled = item.result or {}, item.ruled
    if not (r.moved and ruled) then return r end
    local place, how = Model.PlaceOf(item)
    local rule, ruleHow = Model.PlaceOf(item, ruled)
    return place == rule and how == ruleHow and ruled or r
end

--- What a card says under the item's name: why it goes there.
function Model.Why(item)
    local r = verdictOf(item)
    if r.heldFor then
        return r.mixed and ("with " .. tostring(r.heldFor[2]) .. "'s: split it") or r.moved and "you keep it here, this visit"
            or "held here for them"
    end
    if r.moved then return "you moved it, this visit" end
    if r.sendBack then return "goes back to them" end
    if r.to then
        if r.route == "return" then return "they mailed it to you" end
        if r.route == "payback" then return "a payback" end
        if r.handDown then return "a bigger bag" end
        if r.one then return "always" end
        if r.food then return (tostring(r.reason):gsub(":.*$", "")) end -- "Stamina food"; who eats it: in the tooltip
        return "for " .. (tostring(r.what or "them"):gsub(" materials$", "")) -- (whole in the tooltip)
    end
    local gain = ns.MailWindow.GainText(r)
    return (gain ~= "" and (gain .. " ") or "") .. chipWords(ns.MailWindow.ChipFor(r))
end

--- What a card says under the item's name, on a board or on an opened shelf; `detail`: with what it is worth.
function Model.Under(item, detail)
    local r = item.result or {}
    local mails = r.action == "mail" or r.heldFor
    local text = mails and Model.Why(item) or Model.PlaceOf(item) ~= Model.VENDOR and Model.Short(item) or ""
    text = text .. (detail and Model.Worth(item) or "")
    return (text:gsub("^ · ", ""))
end

--- What an opened board says after that: what a stack brings at the auction house and at a vendor (or only the first).
function Model.Worth(item, auctionOnly)
    local n, out = item.count or 1, ""
    local ah = type(item.price) == "table" and tonumber(item.price.ah) or nil
    if ah and not item.bound then out = " · auction " .. ns.Valuation.Money(ah * n) end
    if not auctionOnly and (tonumber(item.vendor) or 0) > 0 then out = out .. " · vendor " .. ns.Valuation.Money(item.vendor * n) end
    return out
end

--- What a row on the vendor's or the bank's shelves says: who it goes to by mail, else as at a mailbox.
function Model.DockLine(item, key, bankAlt)
    local r = item.result or {}
    local first = ns.MailWindow.shared.called
    if key == Model.POST then
        if r.to then return first(r.to) end
        if ns.Config.IsBankAltHere() then return "to list" end
        if not bankAlt then return "for a bank alt" end
        return first(bankAlt) .. (r.route == "bank" and " holds" or "")
    end
    if r.heldFor then return "for " .. first(r.heldFor[1]) end
    return Model.Short(item)
end

--- What a card on the vendor's or the bank's own board says under the item's name: what it brings there, or what it is
--- kept for. (Why: the line under the boards and the tooltip.)
function Model.DockUnder(item, key, bankAlt, detail)
    local r = item.result or {}
    local text
    if key == Model.VENDOR then
        text = ns.Valuation.Money((tonumber(item.vendor) or 0) * (item.count or 1))
            .. (item.bound and " · soulbound" or "")
    elseif key == Model.BANK then
        text = r.heldFor and ("held for " .. ns.MailWindow.shared.called(r.heldFor[1]))
            or r.neededBy and not r.moved and ("for your " .. r.neededBy) or Model.Short(item)
    else
        text = Model.DockLine(item, key, bankAlt)
    end
    return ((text .. (detail and (key == Model.VENDOR and Model.Worth(item, true) or Model.Worth(item)) or "")):gsub("^ · ", ""))
end

-- A shelf row's reason in a word or two; the whole one is in the item's tooltip.
local SHORT = { locked = "locked", questNeeds = "quest", inUse = "in use", tool = "tool", ammo = "ammo", best = "your best",
    spareBag = "a spare", food = "you eat it", deHere = "disenchant", forMe = "yours", oneForMe = "yours", priceFailed = "no price",
    noPrice = "no price", notLoaded = "loading" }

--- What a one-line row says beside the item's name, on a board or a shelf.
function Model.Line(item) return ((item.result or {}).action == "mail" and Model.Why or Model.Short)(item) end

--- What a shelf row says beside the item's name.
function Model.Short(item)
    local r = verdictOf(item)
    if r.moved then return "you moved it" end
    if r.held and Model.PlaceOf(item) == Model.AUCTION then -- on the bank alt: what listing it here brings
        local gain = ns.MailWindow.GainText(r)
        return gain ~= "" and (gain .. (r.route == "de" and " DE" or "")) or chipWords(ns.MailWindow.ChipFor(r))
    end
    if r.held then
        if not ns.Config.IsBankAltHere() then return "for the bank alt" end
        return r.neededBy and tostring(r.neededBy) or r.listRoute == "ah" and "sells later" or "to keep"
    end
    if Model.PlaceOf(item) == Model.VENDOR then
        local worth = tonumber(r.vendor) or (tonumber(item.vendor) or 0) * (item.count or 1)
        return worth > 0 and ns.Valuation.Money(worth) or "vendor"
    end
    if r.neededBy then return tostring(r.neededBy) end
    if r.pinned or r.sellPin then return "pinned" end
    return SHORT[r.kind] or ""
end
