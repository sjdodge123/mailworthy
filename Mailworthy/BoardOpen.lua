-- One board of the Leather board (Board.lua) opened large, or two side by side (operator, 2026-12-24: "i want to be
-- able to click the icon of a column (like bank) and expand the window. maybe even a side by side feature").
--
--   mouse        press a board's or a shelf's round picture: it fills the window, and the others become a rail of
--                small ones at the right; a press on one of those opens it beside the first (with two open, in the
--                second one's place); a press on an opened one's picture, or All boards, puts it back
--   controller   L3 opens the board the highlight is in, and puts it back; Cross on the rail opens one beside it;
--                Circle shows all boards
-- It is a view: what is mailed is the scan's, and an item moves here as it does there (onto an opened board, or onto
-- a small one). Send shows all boards again. Every frame is made at login.
local _, ns = ...

local W, Model, Board = ns.Widgets, ns.BoardModel, ns.Board
local S, B = ns.MailWindow.shared, ns.Board.shared

local MOST = 2                                    -- opened at once
local RAIL, WIDEST, TILE = 180, 280, 36           -- the rail's width (more for a long name), a small board's height
local TILES = math.floor(Model.HEIGHT / TILE)
local KINDS = 7                                   -- the buttons that pick all of it, or one kind, on each
local draw -- Board.lua's drawing (dress, items, title, count, icon, auction, face, name, pager)
-- B.open: the keys of the opened boards. B.big, B.tiles: their frames, and the rail's.

--- The opened boards' keys that are still there (a player's board goes with their last item).
function Board.Opened()
    local there, keep = {}, {}
    for _, b in ipairs(B.model and B.model.boards or {}) do there[b.key] = true end
    for _, key in ipairs(Board.Shelves()) do there[key] = true end
    there[Model.STORED] = B.model ~= nil and B.model.stored ~= nil
    for _, key in ipairs(B.open) do
        if there[key] then keep[#keep + 1] = key end
    end
    B.open = keep
    return keep
end

local function isOpen(key)
    for i, k in ipairs(B.open) do if k == key then return i end end
    return nil
end

--- What a press on a board's picture does.
function Board.OpenTip(key)
    if isOpen(key) then return "Puts it back beside the others." end
    return #B.open > 0 and "Opens it beside the other one."
        or "Opens this one large. Press another one's picture to have both side by side."
end

--- Open a board or shelf by its key, or put an opened one back. True when it did.
function Board.Open(key)
    if not key or Board.Busy() or B.carry or not Board.Showing() then return false end
    local now = ns.Nav.Current()
    local row = now and S.rowOf[now]
    local item = row and row.item
    Board.Close(true)
    S.hideTooltip()
    local at = isOpen(key)
    if at then table.remove(B.open, at)
    else B.open[math.min(#B.open + 1, MOST)] = key end
    ns.Log.Add("board", "opened: %s", #B.open > 0 and table.concat(B.open, ", ") or "none")
    Board.Draw()
    if now then
        if item then Board.Focus(ns.Routes.PickKey(item))
        elseif now:IsVisible() then ns.Nav.Select(now)
        else ns.Nav.Reset() end
    end
    return true
end

--- Every board again. True when one was opened.
function Board.ShowAll()
    if #B.open == 0 then return false end
    while #B.open > 0 do
        if not Board.Open(B.open[#B.open]) then return false end
    end
    return true
end

--- The board or shelf a button of the board's belongs to: its key, or nil.
function Board.KeyOf(button)
    if not button then return nil end
    local row = S.rowOf[button]
    if row and row.stored then return row.key end
    if row then return row.onBoard and row.item and Board.PlaceAt(row.item) or nil end
    if button.key then return button.key end
    local parent = button:GetParent()
    return parent ~= B.frame and parent ~= Board.Window() and (parent.board and parent.board.key or parent.key) or nil
end

--- L3: the board the highlight is in opens, and an opened one goes back. True when the board shows.
function Board.PadOpen()
    if not (Board.Showing() and ns.Nav.Root() == Board.Window()) or B.carry then return false end
    local key = Board.KeyOf(ns.Nav.Current())
    if key then Board.Open(key) end
    return true
end

--- At login (Board.Create): two large boards and the rail. `createBoard`, `tools`: Board.lua's.
function Board.CreateOpen(createBoard, tools)
    draw = tools
    B.big, B.tiles = {}, {}
    for i = 1, MOST do
        local f = createBoard(0, "MailworthyBoardBig" .. i)
        f:Hide()
        f.pick = W.Label(f, "GameFontDisableSmall")
        f.pick:SetPoint("TOPLEFT", 12, -Model.HEAD - 3)
        f.pick:SetText("Select")
        f.kinds = {}
        for k = 1, KINDS do
            local b = W.AutoGrow(W.Button(f, "", 40, function(self) Board.SelectAll(self.items or {}) end,
                "MailworthyBoardBig" .. i .. "Kind" .. k))
            b:SetHeight(18)
            b:Hide()
            f.kinds[k] = b
        end
        B.big[i] = f
    end
    for i = 1, TILES do
        local t = B.plain("MailworthyBoardRail" .. i, B.frame, 3)
        t:SetSize(RAIL, TILE - 3)
        t.bg = t:CreateTexture(nil, "BACKGROUND")
        t.bg:SetAllPoints()
        t.edge = t:CreateTexture(nil, "BORDER")
        t.edge:SetPoint("TOPLEFT")
        t.edge:SetPoint("BOTTOMLEFT")
        t.edge:SetWidth(3)
        t.face = t:CreateTexture(nil, "ARTWORK")
        t.face:SetSize(24, 24)
        t.face:SetPoint("LEFT", 8, 0)
        t.name, t.note = W.Label(t, "GameFontNormalSmall"), W.Label(t, "GameFontDisableSmall")
        t.name:SetPoint("TOPLEFT", 38, -4)
        t.note:SetPoint("TOPLEFT", 38, -18)
        for _, label in ipairs({ t.name, t.note }) do
            label:SetJustifyH("LEFT")
            if label.SetWordWrap then label:SetWordWrap(false) end
        end
        t:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        t:SetScript("OnClick", function() Board.Open(t.key) end)
        W.Tip(t, nil, function() return tostring(t.title) .. ". " .. Board.OpenTip(t.key) end)
        B.tiles[i] = t
    end
    B.all = W.Button(B.frame, "All boards", 90, function() Board.ShowAll() end, "MailworthyBoardAll")
    B.all:SetHeight(18)
    B.all:Hide()
    B.railNote = W.Label(B.frame, "GameFontDisableSmall")
    B.railPager = draw.pager(B.frame, "MailworthyBoardRailPage")
end

local function shelfItems(key) return B.model.shelves[key] or {} end
-- How many stand on a shelf, in words; of the bank alt's bank, for whom (BoardStored.lua).
local function shelfCount(key)
    return key == Model.STORED and Board.StoredNote(B.model.stored) or draw.count(#shelfItems(key))
end
local function boardOf(key)
    for _, b in ipairs(B.model.boards) do if b.key == key then return b end end
    return nil
end

-- A shelf's name and picture on a large frame, in place of a board's (Board.lua's dress).
local function dressShelf(f, key, width)
    f.board, f.key = nil, key
    f.Paint("off")
    f.face:SetTexture(draw.icon[key])
    f.face:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    f.name:SetWidth(width - 60)
    f.name:SetText(draw.title(key))
    f.note:SetWidth(width - 60)
    f.note:SetText(shelfCount(key))
    f.empty:SetWidth(width - 28)
    f.empty:SetText(#shelfItems(key) == 0 and "Nothing here." or "")
    f.cog:Hide()
    f.skip:Hide()
end

local function fillTile(t, key, x, y, width)
    local b = boardOf(key)
    local lit = b and (b.dock and #b.items or b.mails) > 0
    t.key, t.board, t.lit = key, b, lit
    if b and not b.seller and not b.dock then
        local entry = B.alts[b.none and "" or ns.Util.NameKey(b.name) or ""]
        draw.face(t.face, entry and entry.class)
        t.title = draw.name(b)
    else
        t.face:SetTexture(b and b.seller and draw.auction or draw.icon[key])
        t.face:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        t.title = b and b.seller and b.name or draw.title(key)
    end
    t.name:SetText(t.title)
    t.note:SetText(b and b.skipped and "skipped" or b and draw.count(#b.items) or shelfCount(key))
    t.bg:SetColorTexture(lit and 0.13 or 0.1, lit and 0.11 or 0.1, lit and 0.06 or 0.1, 0.92)
    t.edge:SetColorTexture(lit and 0.3 or 0.35, lit and 0.8 or 0.3, lit and 0.3 or 0.25, 1)
    t.x, t.y = x, y
    Board.At(t, x, y)
    t:SetWidth(width)
    t.name:SetWidth(width - 42)
    t.note:SetWidth(width - 42)
    t:Show()
end

-- The rail's width: as the longest name on it needs.
local function railWidth()
    local rail = RAIL
    for _, b in ipairs(B.model.boards) do
        B.railNote:SetText(draw.name(b))
        rail = math.max(rail, (W.LabelWidth(B.railNote) or 0) + 48)
    end
    return math.min(WIDEST, math.ceil(rail))
end

-- How many items stand on each opened board, and what the widest of them needs, its worth in words included.
local function openNeeds(opened)
    local counts, need = {}, 0
    for i, key in ipairs(opened) do
        local b = boardOf(key)
        local items = b and b.items or shelfItems(key)
        counts[i] = #items
        for _, item in ipairs(items) do need = math.max(need, draw.need(item, b)) end
        if key == Model.STORED then need = math.max(need, B.needs.stored - 12) end
    end
    return counts, need
end

--- How wide the window is with these boards opened: never under `width`, wider where their items need it (AGENTS
--- "Windows and labels": the window gets wider before a line is cut), up to `room`.
function Board.OpenWidth(opened, width, room)
    if #opened == 0 then return width end
    local counts, need = openNeeds(opened)
    local want = 2 * Model.MARGIN + Model.SHELF_SPACE + railWidth() + Model.OpenWidth(counts, #B.cards, need)
    return math.max(width, math.min(want, room or want))
end

-- Over an opened board's items: all of it, or one kind, picked at a press (BoardSelect.lua). As many as fit.
local function fillKinds(f, items, width)
    local kinds, x = Board.Kinds(items, KINDS), 12 + (W.LabelWidth(f.pick) or 34) + 8
    for i, b in ipairs(f.kinds) do
        local kind = x and kinds[i]
        b.items = nil
        b:Hide()
        if kind then
            b:SetText(kind.text)
            if x + W.WidthOf(b, 40) <= width - 8 then
                b.items = kind.items
                W.SetToggled(b, kind.on)
                Board.At(b, x, -Model.HEAD + 1, "TOPLEFT", f)
                b:Show()
                x = x + W.WidthOf(b, 40) + 4
            else
                x = nil
            end
        end
    end
    if #kinds > 0 then f.pick:Show() else f.pick:Hide() end
end

--- The opened boards (`opened`: Board.Opened's) and the rail, in place of the page; nothing with none open.
function Board.DrawOpen(opened, y, width)
    for _, f in ipairs(B.big) do
        f.board, f.key = nil, nil
        f:Hide()
    end
    for _, t in ipairs(B.tiles) do
        t.key, t.board = nil, nil
        t:Hide()
    end
    B.all:Hide()
    B.railPager.next:Hide()
    B.railNote:SetText("")
    if #opened == 0 then return end
    local rail = railWidth()
    local railX = width - Model.MARGIN - rail
    B.railX = railX
    local counts, need = openNeeds(opened)
    B.detail = true -- there is room to say what an item is worth
    for i, place in ipairs(Model.OpenLayout(counts, railX - Model.SHELF_SPACE - Model.MARGIN, #B.cards, need)) do
        local f, key = B.big[i], opened[i]
        local board = boardOf(key)
        f.x, f.y = Model.MARGIN + place.x, y
        Board.At(f, f.x, f.y)
        f:SetSize(place.width, Model.HEIGHT)
        if board then draw.dress(f, board, place.width) else dressShelf(f, key, place.width) end
        f:Show()
        local items = board and board.items or shelfItems(key)
        fillKinds(f, items, place.width)
        if key == Model.STORED then
            Board.FillStored(f, place.width, B.needs.stored)
        else
            draw.items(items, f.pager.Show(key, #items, place.rows * place.lanes), f.x + 6, f.y - Model.HEAD - Model.KINDS,
                place.width - 12, place.rows, place.lanes, place.compact)
        end
    end
    B.detail = nil
    -- The others, small: players first, the shelves always in sight at the end.
    local rest, shelves = {}, {}
    for _, b in ipairs(B.model.boards) do if not isOpen(b.key) then rest[#rest + 1] = b.key end end
    if B.model.stored and not isOpen(Model.STORED) then rest[#rest + 1] = Model.STORED end
    for _, key in ipairs(Board.Shelves()) do if not isOpen(key) then shelves[#shelves + 1] = key end end
    local before, paged = B.railPager.Show("rail", #rest, TILES - #shelves)
    local shown = {}
    for i = 1, math.min(TILES - #shelves, #rest - before) do shown[i] = rest[before + i] end
    for _, key in ipairs(shelves) do shown[#shown + 1] = key end
    for i, key in ipairs(shown) do fillTile(B.tiles[i], key, railX, y - (i - 1) * TILE, rail) end
    local label = y + 28 -- the line over the boards
    Board.At(B.all, Model.MARGIN, label + 1)
    B.all:Show()
    if paged then Board.At(B.railPager.next, -Model.MARGIN, label + 1, "TOPRIGHT") end
    Board.At(B.railNote, railX + 2, label - 2)
    B.railNote:SetText(paged and "" or #opened < MOST and "Press one to have both" or "Press one to swap")
end
