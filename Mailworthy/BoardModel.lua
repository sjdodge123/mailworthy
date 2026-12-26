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
Model.CARDS = math.floor((Model.HEIGHT - Model.HEAD - Model.FOOT) / Model.ROW) -- items in a column of one board
Model.COLUMNS = 3                               -- the most columns of boards (the bank alt's and two more)
Model.WIDE, Model.NARROW, Model.LEAST = 226, 196, 160 -- a column of two, a column of three, the least it takes
Model.ROOMY = 2 * Model.MARGIN + Model.COLUMNS * Model.NARROW + (Model.COLUMNS - 1) * Model.COL_GAP + Model.SHELF_SPACE
    + Model.SHELF_WIDTH -- the screen room three columns take

Model.ALT = "alt" -- the bank alt's board
Model.VENDOR, Model.BANK, Model.BAGS = "vendor", "bank", "bags"
Model.SHELVES = { Model.VENDOR, Model.BANK, Model.BAGS }

function Model.PersonKey(name) return "p:" .. tostring(Util.NameKey(ns.Routes.Clean(name) or name)) end

--- Where a verdict puts an item: Model.ALT (and "sell" or "hold": listed there, or banked), a person's key, or a
--- shelf. `item`: for its quality and vendor price; `result`: its verdict (default: the scan's).
function Model.PlaceOf(item, result)
    local r = result or item.result or {}
    if r.action == "mail" then
        if r.to then return Model.PersonKey(r.to) end
        return Model.ALT, r.route == "bank" and "hold" or "sell"
    end
    local tag = ns.BankAlt.Verdict({ result = r, quality = item.quality, vendor = item.vendor })
    if tag == "v" then return Model.VENDOR end
    if tag == "here" or tag == "craft" then return Model.BANK end
    return Model.BAGS
end

--- Where a move (Moves: { kind, to }) puts an item, as Model.PlaceOf says it.
function Model.PlaceOfMove(move)
    local M = ns.Moves
    if move.kind == M.PERSON then return Model.PersonKey(move.to) end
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
--- this visit), bindings (Routes.List: a player skipped once keeps a board, to undo it).
--- Returns { boards = { { key, name, items, mails, who, bank, skipping, skipped, none, routes = { binding keys } }, ... },
--- shelves = { vendor = items, bank = items, bags = items } }; the bank alt's board is first.
--- skipping: Skip once is on for every binding of theirs. skipped: and nothing else goes to them (a food or a bag
--- for one of the account's own isn't a binding's: it still goes, as in the list, and the board says so).
function Model.Build(scan, o)
    local totals = scan.totals or {}
    local byKey, boards = {}, {}
    local function board(key, name)
        if not byKey[key] then
            byKey[key] = { key = key, name = name, items = {}, mails = 0, routes = {} }
            boards[#boards + 1] = byKey[key]
        end
        return byKey[key]
    end
    local alt = board(Model.ALT, o.bankAlt)
    alt.bank, alt.none, alt.skipping = true, o.bankAlt == nil, o.skipped == true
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
            b.who = r.route == "return" and "sent you this" or r.route == "payback" and "you owe them"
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
    for _, b in ipairs(boards) do
        if not b.bank then b.skipping = #b.routes > 0 and not b.inForce end
        b.skipped = b.skipping and #b.items == 0
    end
    local shelves = { [Model.VENDOR] = {}, [Model.BANK] = {}, [Model.BAGS] = {} }
    for _, item in ipairs(scan.keep or {}) do
        local shelf = shelves[(Model.PlaceOf(item))]
        shelf[#shelf + 1] = item
    end
    shelves[Model.BAGS] = locksFirst(shelves[Model.BAGS])
    return { boards = boards, shelves = shelves }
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

-- The lanes `items` need in a column that has room for `rows` of them: two at the most.
local function lanesFor(items, rows) return items > rows and 2 or 1 end

-- What the boards after the first need of their columns: how many of them, the items (each at least one), and
-- whether one column is too few.
local function othersOf(boards)
    local others, need = #boards - 1, 0
    for i = 2, #boards do need = need + math.max(1, #boards[i].items) end
    return others, need, others > Model.PER_COLUMN or (others > 1 and need > Model.RowsFor(others))
end

--- Pure: how many lanes the window is wide: two (the bank alt, and one for everyone else) until the others don't
--- fit in one, or somebody's items don't fit in theirs; then three. `roomy` false: the screen has no room for a
--- third that only saves a page. `least`: what the window has now. It never gets narrower while it is open.
function Model.Columns(boards, roomy, least)
    local others, need, two = othersOf(boards)
    local lanes = roomy == false and 1 or lanesFor(#boards[1].items, Model.CARDS)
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

--- Pure: the boards' places on one page: the bank alt's column, then the others shared over the rest in turn.
--- `page` of the others when there are more than the columns hold; `columns`: how many lanes the window is wide
--- (Model.Columns). A lane no board needs goes to the column with the most that doesn't fit, else it is shared, so
--- nothing stands empty when a board goes (operator, 2026-12-26: "the column disappeared, which is fine, but the
--- other columns should resize and fit in"). Returns { places = { { board, column (1 is the bank alt's), y, height,
--- rows, lanes }, ... }, spans = { lanes of each column }, page, pages, columns }.
function Model.Layout(boards, page, columns)
    columns = columns or Model.Columns(boards)
    local _, _, two = othersOf(boards)
    local across = two and columns - 1 or 1 -- the others' columns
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
            local over = items - spans[c] * Model.RowsFor(#list)
            if over > (most or 0) then best, most = c, over end
        end
        if best then spans[best] = spans[best] + 1 end
    end
    local places = {}
    for c, list in ipairs(held) do
        local n = #list
        local needs, used = {}, 0
        for i, b in ipairs(list) do needs[i] = math.max(1, math.ceil(#b.items / spans[c])) end
        local rows = Model.Share(needs, Model.RowsFor(n))
        for _, r in ipairs(rows) do used = used + r end
        -- What the rows leave is shared, so a column's boards end where the others' do.
        local spare = math.floor((Model.HEIGHT - n * (Model.HEAD + Model.FOOT) - (n - 1) * Model.GAP
            - used * Model.ROW) / n)
        local y = 0
        for i, b in ipairs(list) do
            local height = Model.HEAD + Model.FOOT + rows[i] * Model.ROW + spare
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

--- Pure: the shelves' places: { { key, items, y, height, rows }, ... } down their one column.
function Model.ShelfLayout(shelves)
    local n, needs, used = #Model.SHELVES, {}, 0
    for i, key in ipairs(Model.SHELVES) do needs[i] = math.max(1, #shelves[key]) end
    local fixed = n * (Model.SHELF_HEAD + Model.SHELF_FOOT) + (n - 1) * Model.SHELF_GAP
    local room = math.floor((Model.HEIGHT - fixed) / Model.SHELF_ROW)
    local rows = Model.Share(needs, room)
    for _, r in ipairs(rows) do used = used + r end
    local spare = math.floor((Model.HEIGHT - fixed - used * Model.SHELF_ROW) / n)
    local places, y = {}, 0
    for i, key in ipairs(Model.SHELVES) do
        local height = Model.SHELF_HEAD + rows[i] * Model.SHELF_ROW + Model.SHELF_FOOT + spare
        places[i] = { key = key, items = shelves[key], y = y, height = height, rows = rows[i] }
        y = y + height + Model.SHELF_GAP
    end
    return places
end
--- The most shelf rows on screen (Board makes that many).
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

--- What a card says under the item's name: why it goes there.
function Model.Why(item)
    local r = item.result or {}
    if r.moved then return "you moved it, this visit" end
    if r.to then
        if r.route == "return" then return "they mailed it to you" end
        if r.route == "payback" then return "a payback" end
        if r.handDown then return "a bigger bag" end
        if r.food then return (tostring(r.reason):gsub(":.*$", "")) end -- "Stamina food"; who eats it: in the tooltip
        return "for " .. (tostring(r.what or "them"):gsub(" materials$", "")) -- (whole in the tooltip)
    end
    local gain = ns.MailWindow.GainText(r)
    return (gain ~= "" and (gain .. " ") or "") .. chipWords(ns.MailWindow.ChipFor(r))
end

-- A shelf row's reason in a word or two; the whole one is in the item's tooltip.
local SHORT = { locked = "locked", questNeeds = "quest", inUse = "in use", tool = "tool", ammo = "ammo", best = "your best",
    spareBag = "a spare", food = "you eat it", deHere = "disenchant", forMe = "yours", priceFailed = "no price",
    noPrice = "no price", notLoaded = "loading" }

--- What a shelf row says beside the item's name.
function Model.Short(item)
    local r = item.result or {}
    if r.moved then return "you moved it" end
    if r.held then return "for the bank alt" end
    if Model.PlaceOf(item) == Model.VENDOR then
        local worth = tonumber(r.vendor) or (tonumber(item.vendor) or 0) * (item.count or 1)
        return worth > 0 and ns.Valuation.Money(worth) or "vendor"
    end
    if r.neededBy then return tostring(r.neededBy) end
    if r.pinned then return "pinned" end
    return SHORT[r.kind] or ""
end
