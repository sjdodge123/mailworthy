-- The Leather board (a beta: switch leatherBoard; docs/BOARD-PLAN.md): the mail window's other face, in place of
-- its two lists. Each place mail goes to is a board with its items on it, the bank alt's first; what stays is
-- on three shelves at the right: Vendor, Bank, Your bags. A press on an item locks or unlocks it, as a list row's
-- does; moving one is BoardCarry.lua's.
--
-- It is a view, not a second window (MailWindow.lua's UI.Refresh draws one or the other): the scan, Send with its
-- "what was previewed is what is sent" check (UI.Send), the total, the fees, the receipt and the notices are the
-- list's own. "List" here and "Board" there switch, with the mouse and with a controller; the choice is kept
-- (MailworthyDB.mailView). The line at the top is BoardNotes.lua's, the cog's panel BoardPop.lua's.
--
-- Every frame is made at login (Board.Create, from UI.Create) and used again: a page turn or picking an item up
-- draws from the scan on screen and never reads the bags. The art is Forever's own (atlases read from its
-- files); a client without one gets a plain dark board. Nothing is written into Blizzard's frames.
local _, ns = ...

local UI, W, P, Model = ns.MailWindow, ns.Widgets, ns.Palette, ns.BoardModel
local S = UI.shared
local Board = {}
ns.Board = Board
Board.stats = { draws = 0, last = 0, worst = 0, scan = 0, worstScan = 0 } -- /mw report (milliseconds)

-- The board's state and widgets, shared with BoardCarry.lua (not for other modules): frame, result, ctx,
-- model (Model.Build), page, pages (board or shelf key -> its page), boards, cards, shelves, rows.
local B = { page = 1, pages = {}, boards = {}, cards = {}, shelves = {}, rows = {}, open = {},
    next = { card = 1, row = 1, act = 1 } }
Board.shared = B

local BOARDS = 1 + (Model.COLUMNS - 1) * Model.PER_COLUMN
local CARDS = 4 * Model.CARDS -- cards made: three lanes of a page, or two opened boards of two lanes
local ROWS = 4 * Model.Lane(1, true) + Model.SHELF_ROWS -- rows made: four lanes of them, and the shelves'
local BUTTON = 18 -- the height of the small buttons on a board
local SHELF_TITLE = { post = "By mail", vendor = "Vendor", bank = "Bank", bags = "Your bags", stored = "In this bank" }
local SHELF_TAG = { vendor = P.V, bank = P.BH }
local HEADINGS = { mail = { "At this mailbox", "Not in this mail" }, vendor = { "At this vendor", "Not for this vendor" },
    bank = { "At this bank", "Not for this bank" } }
local SHELF_ICON = { post = "Interface\\Icons\\INV_Letter_15", vendor = "Interface\\Icons\\INV_Misc_Coin_01",
    bank = "Interface\\Icons\\INV_Misc_Key_03", bags = "Interface\\Icons\\INV_Misc_Bag_08",
    stored = "Interface\\Icons\\INV_Box_02" }
local LETTER = "Interface\\Icons\\INV_Letter_15"
local AUCTION_ICON = "Interface\\Icons\\INV_Hammer_15"

--- Milliseconds, for the report (0 where the client has no such clock).
local function clock()
    local ok, ms = pcall(rawget(_G, "debugprofilestop") or function() return 0 end)
    return ok and tonumber(ms) or 0
end

-- Where the board stands -----------------------------------------------------------------
--
-- One board, in the mail window, the vendor's or the bank's (operator, 2026-12-26: "make sure the vendor and bank
-- windows are built as well"): never two at once, since the game has one of those windows open at a time. Each is
-- a host: what the board needs of the window around it, so nothing else here asks which one it is.
--   frame    the window;  list = the widgets of its list, hidden while the board shows
--   refresh  reads the bags again and draws;  busy, dismiss = its run is going; forget the last run's line
--   main     its big button;  texts(total, fees) fills the two lines beside it
--   room     how wide the window may get where it stands, or nil: not known
--   lock     (optional) told of an item locked or unlocked here
--   act, one, canAct, verb, resized  a dock's (BoardDocks.lua)
-- The board's frame is ours and goes from one to the other (SetParent); nothing is made again.
B.hosts, B.place = {}, Model.MAIL

function Board.Host() return B.hosts[B.place] end
function Board.Window() return B.hosts[B.place].frame end
function Board.Place() return B.place end
--- Away from a mailbox: the vendor's window or the bank's.
function Board.Docked() return B.place ~= Model.MAIL end
function Board.Busy() return ns.Mailer.Busy() or B.hosts[B.place].busy() end
function Board.Dismiss() return B.hosts[B.place].dismiss() end
function Board.Refresh() return B.hosts[B.place].refresh() end
function Board.Shelves() return Model.ShelvesAt(B.place) end
--- Put a widget at `x`, `y` in the board (or in `to`).
function Board.At(widget, x, y, point, to) S.at(widget, x, y, point, to or B.frame) end

-- What a closed window forgets: the item in hand, the picked ones, what was opened, how wide it was.
local function reset()
    Board.Cancel(true)
    Board.Close(true)
    Board.Unselect(true)
    B.over, B.note, B.want, B.offer, B.rest = nil, nil, nil, nil, nil
    B.open = {}
    B.drawn, B.gone = nil, nil
    if B.pieces then Board.Land() end
    B.needs, B.measured, B.columns = nil, nil, nil -- the next visit's names and boards decide its width
end

-- The window's own buttons stay over the board's art.
local function raiseButtons(host)
    for _, b in ipairs(host.buttons or {}) do
        if b.SetFrameLevel then b:SetFrameLevel(B.frame:GetFrameLevel() + 12) end
    end
end

local function take(place)
    if B.place == place then return end
    local old, host = B.hosts[B.place], B.hosts[place]
    reset()
    B.model, B.moved = nil, nil
    B.place = place
    B.frame:SetParent(host.frame)
    B.frame:ClearAllPoints()
    B.frame:SetAllPoints(host.frame)
    B.frame:SetFrameLevel(host.frame:GetFrameLevel() + 1)
    raiseButtons(host)
    B.title:SetText(host.title)
    ns.Log.Add("board", "in the %s window", place)
    if old.frame:IsVisible() then old.refresh() end -- its list, where the board was
end

--- At login: a window the board can stand in (above).
function Board.AddHost(place, host)
    B.hosts[place] = host
    local frame = host.frame
    -- Opened while the board stood in another window: it moves here, and is drawn for this one (the window's own refresh
    -- came before it showed, and drew its list; Codex review, 2026-12-26).
    frame:HookScript("OnShow", function()
        if not Board.Chosen() or B.place == place then return end
        take(place)
        host.refresh()
    end)
    frame:HookScript("OnHide", function()
        if B.place ~= place then return end
        reset()
        for key, other in pairs(B.hosts) do -- a window that showed its list because the board stood here
            if key ~= place and Board.Chosen() and other.frame:IsVisible() then
                take(key)
                return other.refresh()
            end
        end
    end)
    ns.Nav.SetFilter(frame, function(button) return B.place ~= place or Board.Reaches(button) end)
    ns.Nav.SetStart(frame, function()
        if B.place ~= place or not Board.Showing() then return nil end
        local first = B.model and B.model.boards[1].compact and B.rows[1] or B.cards[1]
        return first.button:IsShown() and first.button or nil
    end)
end

-- Which face shows -----------------------------------------------------------------------

--- Can the board show: its switch is on and it was made at login.
function Board.Available() return B.frame ~= nil end
--- Does the player see the board rather than the lists? One choice for the three windows.
function Board.Chosen() return Board.Available() and MailworthyDB.mailView ~= "list" end
--- Does this window draw as the board? Not while the board stands in another one on screen (/mw vendor at a mailbox).
function Board.Wanted(place)
    if not Board.Chosen() then return false end
    return B.place == place or not B.hosts[B.place].frame:IsVisible()
end
--- Is the board on screen?
function Board.Showing() return B.frame ~= nil and B.frame:IsVisible() == true end
function Board.Frame() return B.frame end
function Board.SendButton() return Board.Host().main end

--- Switch a window to the board, or to its lists; remembered, for all three. Not while a send runs: its Stop
--- stays where it was pressed.
function Board.Choose(on, place)
    if not Board.Available() or Board.Busy() then return end
    MailworthyDB.mailView = not on and "list" or nil
    ns.Log.Add("board", "shown as %s", on and "the board" or "the list")
    if on then take(place or Model.MAIL) end
    Board.Cancel(true)
    Board.Refresh()
    ns.Nav.Revalidate()
end

--- Show the face a window's refresh draws: its lists, or the board.
function Board.View(on, place)
    if not B.frame then return end
    if on then take(place) end
    local host = B.hosts[place]
    for _, widget in ipairs(host.list) do if on then widget:Hide() else widget:Show() end end
    if on then
        for key, other in pairs(B.hosts) do if key == place then other.main:Show() else other.main:Hide() end end
        B.frame:Show()
    elseif B.place == place then
        B.frame:Hide()
    end
    -- The board has a frame of its own art: the dialog's border would stand around it twice.
    if host.frame.SetBackdropBorderColor then host.frame:SetBackdropBorderColor(1, 1, 1, on and B.metal and 0 or 1) end
end

-- Art ------------------------------------------------------------------------------------

local atlas = ns.Util.Atlas
Board.Atlas = atlas

-- The window's metal frame: the pieces and offsets of Blizzard's PortraitFrameTemplate (NineSliceLayouts.lua),
-- as textures of our own frame. True when the client has every piece.
local function metalFrame(frame)
    local function corner(point, name, x, y)
        local t = frame:CreateTexture(nil, "OVERLAY")
        t:SetPoint(point, frame, point, x, y)
        return t, atlas(t, name, true)
    end
    local tl, a = corner("TOPLEFT", "UI-Frame-PortraitMetal-CornerTopLeft", -13, 16)
    local tr, b = corner("TOPRIGHT", "UI-Frame-Metal-CornerTopRight", 4, 16)
    local bl, c = corner("BOTTOMLEFT", "UI-Frame-Metal-CornerBottomLeft", -13, -3)
    local br, d = corner("BOTTOMRIGHT", "UI-Frame-Metal-CornerBottomRight", 4, -3)
    local all = a and b and c and d
    for _, e in ipairs({ { "_UI-Frame-Metal-EdgeTop", tl, "TOPRIGHT", "TOPLEFT", tr },
        { "_UI-Frame-Metal-EdgeBottom", bl, "BOTTOMRIGHT", "BOTTOMLEFT", br },
        { "!UI-Frame-Metal-EdgeLeft", tl, "BOTTOMLEFT", "TOPLEFT", bl },
        { "!UI-Frame-Metal-EdgeRight", tr, "BOTTOMRIGHT", "TOPRIGHT", br } }) do
        local t = frame:CreateTexture(nil, "OVERLAY")
        t:SetPoint(e[4], e[2], e[3])
        t:SetPoint(e[3], e[5], e[4])
        all = atlas(t, e[1], true) and all
    end
    return all
end

-- A leather card behind a board or a shelf: its own frame, drawn at a scale that gives the art's 26 px border
-- the 16 px the mockup had. `Paint(look)`: "on" (mail goes out from here), "off" (skipped, or a shelf).
local SLICE, SCALE = 26, 16 / 26
local LOOKS = { on = "Legacy-Rewards-Tracker-Cards-Green", off = "Legacy-Rewards-Tracker-Cards-Disable" }
local function leather(parent, name)
    local f = CreateFrame("Frame", name, parent)
    local art = CreateFrame("Frame", nil, f)
    art:SetScale(SCALE)
    art:SetAllPoints(f)
    art:SetFrameLevel(f:GetFrameLevel())
    local bg = art:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(art)
    function f.Paint(look)
        if f.look == look then return end
        f.look = look
        if atlas(bg, LOOKS[look]) then
            if bg.SetTextureSliceMargins then pcall(bg.SetTextureSliceMargins, bg, SLICE, SLICE, SLICE, SLICE) end
        elseif look == "on" then
            bg:SetColorTexture(0.13, 0.11, 0.06, 0.95)
        else
            bg:SetColorTexture(0.1, 0.1, 0.1, 0.95)
        end
    end
    -- The round picture on its top left corner, in its ring.
    f.face = f:CreateTexture(nil, "ARTWORK")
    f.face:SetSize(26, 26)
    f.face:SetPoint("CENTER", f, "TOPLEFT", 18, -17)
    f.ring = f:CreateTexture(nil, "OVERLAY")
    f.ring:SetSize(40, 40)
    f.ring:SetPoint("CENTER", f.face, "CENTER")
    atlas(f.ring, "Legacy-Tree-Frame-Card-Ring")
    f.name = W.Label(f, "GameFontNormal")
    f.name:SetPoint("TOPLEFT", 40, -7)
    f.name:SetJustifyH("LEFT")
    f.note = W.Label(f, "GameFontDisableSmall")
    f.note:SetPoint("TOPLEFT", 40, -23)
    f.note:SetJustifyH("LEFT")
    for _, label in ipairs({ f.name, f.note }) do
        if label.SetWordWrap then label:SetWordWrap(false) end
    end
    return f
end

--- A player's class picture (the game's round ones), else a letter.
local function face(tex, class)
    local coords = rawget(_G, "CLASS_ICON_TCOORDS")
    local c = type(coords) == "table" and class and coords[class] or nil
    if type(c) == "table" then
        tex:SetTexture("Interface\\TargetingFrame\\UI-Classes-Circles")
        tex:SetTexCoord(c[1], c[2], c[3], c[4])
    else
        tex:SetTexture(LETTER)
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    end
end

-- Items ----------------------------------------------------------------------------------

--- An item is about to be locked or unlocked here: the window's list keeps what was kept from it apart.
function Board.Locking(item, on)
    local host = Board.Host()
    if host.lock then host.lock(item, on) end
end

-- A press on an item: locked, or unlocked (a list row's press: every stack, on this character).
local function toggleLock(row)
    if not row.item or Board.Busy() then return end
    if Board.PressItem(row.item) then return end -- several at once (BoardSelect.lua)
    Board.Dismiss() -- what shows changes: the last run's receipt no longer describes it
    Board.Locking(row.item, not ns.Locks.IsItemLocked(row.item.itemID))
    ns.Moves.ForgetUndo()
    B.offer, B.want, B.rest = nil, nil, nil
    ns.Locks.ToggleItem(row.item.itemID, row.item.link, "Leather board")
end

-- The one plain button this file builds: an item's card or row (all of it is the press), the move mark on it and
-- a place's cover while an item is being moved. The rest are Widgets'.
local function plain(name, parent, level)
    local b = CreateFrame("Button", name, parent)
    b:SetFrameLevel(parent:GetFrameLevel() + level)
    b:Hide()
    return b
end
B.plain = plain

-- An item's button: its icon, name and why; its move mark at the right, for the mouse (the controller moves
-- with Square, so the mark is no D-pad stop). `size`: the icon's.
-- The move mark is on one row at a time (operator, 2026-12-26: "the move icon should only appear on the row im
-- highlighting over, same for controller"): the one under the mouse, or the controller's highlight.
local function markRow()
    local now, row = ns.Nav.Current(), B.over
    if now then row = S.rowOf[now] end
    if not (row and row.onBoard and row.item) or Board.Busy() or B.carry then row = nil end
    if B.marked and B.marked ~= row then B.marked.mark:Hide() end
    B.marked = row
    if row then row.mark:Show() end
    -- With nothing else to say, the line under the boards says why the item pointed at is where it is.
    if B.model and not (B.carry or B.said or B.sel or B.selecting or ns.Moves.UndoText()) then
        B.message:SetText(row and Board.WhyLine(row.item) or "")
    end
end
Board.MarkRow = markRow

-- The mouse went off a row, or only onto its own mark (which stands on it: the row's OnLeave comes for that too).
local function left(row)
    local ok, over = pcall(row.button.IsMouseOver, row.button)
    if B.over == row and not (ok and over) then B.over = nil end
    markRow()
end

local function itemButton(name, size)
    local row = {}
    local b = plain(name, B.frame, 4)
    row.button, row.onBoard = b, true
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.picked = b:CreateTexture(nil, "BACKGROUND") -- picked, with others (BoardSelect.lua): gold behind it, a check
    row.picked:SetAllPoints()
    row.picked:SetColorTexture(1, 0.82, 0, 0.2)
    row.check = b:CreateTexture(nil, "OVERLAY")
    row.check:SetSize(18, 18)
    row.check:SetPoint("TOPLEFT", -2, 3)
    row.check:SetTexture("Interface\\Buttons\\UI-CheckBox-Check")
    row.icon = b:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(size, size)
    row.icon:SetPoint("LEFT", 5, 0)
    row.locked = ns.Border.LockMark(b, row.icon) -- as on a locked item in the bags
    row.name = W.Label(b, size > 24 and "GameFontHighlight" or "GameFontHighlightSmall")
    row.name:SetJustifyH("LEFT")
    row.why = W.Label(b, "GameFontHighlightSmall")
    row.why:SetTextColor(0.75, 0.7, 0.6)
    -- One line each: two texts never share space. What a narrow column cuts is whole in the item's tooltip.
    for _, label in ipairs({ row.name, row.why }) do
        if label.SetWordWrap then label:SetWordWrap(false) end
    end
    local mark = plain(name .. "Move", b, 1)
    mark:SetSize(20, 20)
    mark:SetPoint("RIGHT", -3, 0)
    local tex = mark:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints()
    if not atlas(tex, "cursor_ui-cursor-move_64") then tex:SetTexture("Interface\\CURSOR\\UI-Cursor-Move") end
    mark:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    mark:SetScript("OnClick", function() Board.PickUp(row.item, "arrows") end)
    W.Tip(mark, "Move it", function() return "Press, then press where it goes. Or drag the item there." end)
    mark:HookScript("OnLeave", function() left(row) end)
    ns.Nav.Skip(mark)
    row.mark = mark
    b:SetScript("OnClick", function() toggleLock(row) end)
    b:SetScript("OnEnter", function()
        B.over = row
        markRow()
        S.showTooltip(row)
    end)
    b:SetScript("OnLeave", function()
        S.leaveRow(row)
        left(row)
    end)
    b:RegisterForDrag("LeftButton")
    b:SetScript("OnDragStart", function() Board.PickUp(row.item, "drag") end)
    b:SetScript("OnDragStop", function() Board.DropUnderMouse() end)
    S.rowOf[b] = row
    return row
end

--- "Copper Ore x20: auction house: worth 3s more than vendoring": an item, and the reason for where it is.
function Board.WhyLine(item)
    local why = item.result and item.result.reason
    return UI.ItemText(item.link, item.count) .. (why and ("|cffaaaaaa: " .. tostring(why) .. "|r") or "")
end

--- What a one-line row says beside its item's name.
function Board.RowText(item)
    return B.model.notes and B.model.notes[item] or B.model.dock and Model.DockLine(item, B.model.at[item], B.ctx.bankAlt)
        or Model.Line(item)
end
--- The board or shelf an item stands on, on screen.
function Board.PlaceAt(item) return B.model and B.model.at and B.model.at[item] or (Model.PlaceOf(item)) end

Board.FAINT = 0.35 -- an item that has gone in the run that is going
local function fillItem(row, item, staying)
    row.item, row.staying = item, staying
    row.button:SetAlpha(Board.Gone(item) and Board.FAINT or 1)
    row.icon:SetTexture(item.icon)
    ns.Border.ShowMark(row.locked, ns.Valuation.Is(item.result, ns.Valuation.K.locked))
    row.name:SetText(UI.ItemText(item.link, item.count))
    local on = Board.Picked(item)
    for _, t in ipairs({ row.picked, row.check }) do if on then t:Show() else t:Hide() end end
    row.button:Show()
end

local function clearFrom(list, i)
    for j = i, #list do
        list[j].item = nil
        list[j].button:Hide()
        if B.over == list[j] then B.over = nil end
    end
end

-- An item as a card (its icon, name, why and tag), or as a one-line row, `width` wide. From the pools: B.next says
-- which card and row are free (Board.Draw starts it over).
local ITEM, SHELF_ITEM = 12 + 48 + 24, 12 + 30 + 26 -- what the name has beside it: icon, move mark, edges
-- A label's own width, and a little for the client's rounding.
local function ownWidth(label) return (W.LabelWidth(label) or 0) + 2 end

-- "Sell" or "Bank" at the right of an item on the vendor's or the bank's own board: just this one, now. What it takes
-- of the row's width; not while several are picked or in hand, or a run is going.
local function placeAct(row, item, x, y, width, height)
    local host = Board.Host()
    local took = 0
    if host.act and Board.PlaceAt(item) == B.place then
        took = B.actWidth + 6
        local b = B.acts[B.next.act]
        if b and not (B.sel or B.selecting or B.carry or B.ctx.busy) then
            B.next.act = B.next.act + 1
            b.item, b.key = item, B.place
            b:SetText(host.act)
            Board.At(b, x + width - B.actWidth - 3, y - math.floor((height - BUTTON) / 2))
            if host.canAct() then b:Enable() else b:Disable() end
            b:Show()
        end
    end
    row.button:SetSize(width - took, height) -- the item's own press ends where the button starts
    return took
end

-- The line under an item's name on a card (`detail`: on an opened board, what it is worth too).
local function underText(item, detail)
    return B.model.dock and Model.DockUnder(item, B.model.at[item], B.ctx.bankAlt, detail) or Model.Under(item, detail)
end

local function placeCard(item, x, y, width)
    local row = B.cards[B.next.card]
    if not row then return end
    B.next.card = B.next.card + 1
    row.x, row.y = x, y
    Board.At(row.button, x, y)
    local took = placeAct(row, item, x, y, width, Model.ROW - 3)
    row.name:SetWidth(width + 12 - ITEM - took)
    row.why:SetWidth(width + 12 - ITEM - took)
    fillItem(row, item, item.result.action ~= "mail")
    row.why:SetText(underText(item, B.detail))
    local tag = Model.Tag(item)
    row.tag:SetText(tag and tag.text or "")
    if tag then
        row.tagBg:SetColorTexture(tag.bg[1], tag.bg[2], tag.bg[3], 0.95)
        row.tagBg:Show()
    else
        row.tagBg:Hide()
    end
end

local function placeRow(item, x, y, width)
    local row = B.rows[B.next.row]
    if not row then return end
    B.next.row = B.next.row + 1
    row.x, row.y = x, y
    Board.At(row.button, x, y)
    fillItem(row, item, item.result.action ~= "mail")
    row.why:SetText(Board.RowText(item))
    -- The reason at its own width, the name in the rest (never under 60 px).
    local took = placeAct(row, item, x, y, width, Model.SHELF_ROW - 1)
    row.why:ClearAllPoints()
    row.why:SetPoint("RIGHT", -26, 0)
    local room = width + 12 - SHELF_ITEM - took
    local why = math.min(W.LabelWidth(row.why) and ownWidth(row.why) or 70, room - 60)
    row.why:SetWidth(why)
    row.name:SetWidth(room - why - 6)
end

-- Items `before` + 1 on, in lanes of `rows` across `width`: the first lane is filled before the next.
local function placeItems(items, before, x, y, width, rows, lanes, compact)
    local here = math.min(#items - before, rows * lanes)
    lanes = math.max(1, math.ceil(here / rows))
    local each = math.floor((width - (lanes - 1) * 6) / lanes)
    for i = 1, here do
        local lane = math.floor((i - 1) / rows);
        (compact and placeRow or placeCard)(items[before + i], x + lane * (each + 6),
            y - ((i - 1) % rows) * (compact and Model.SHELF_ROW or Model.ROW), each)
    end
end

-- Boards ---------------------------------------------------------------------------------

local function turn(key, by)
    B.pages[key] = (B.pages[key] or 1) + by
    Board.Draw()
end

-- "2/3 >" with its "<", on a board or a shelf: turns that one's items.
local function pager(parent, name)
    local p = {}
    p.next = W.Button(parent, "", 48, function() turn(p.key, 1) end, name)
    p.back = W.PagerBack(parent, p.next, name .. "Back", function() turn(p.key, -1) end)
    p.next:SetHeight(BUTTON)
    p.back:SetHeight(BUTTON)
    p.next:Hide()
    -- The mouse wheel over it turns them too, and stops at both ends.
    parent:EnableMouseWheel(true)
    parent:SetScript("OnMouseWheel", function(_, delta)
        local to = (p.page or 1) + (delta < 0 and 1 or -1)
        if p.next:IsShown() and to >= 1 and to <= p.pages then turn(p.key, to - p.page) end
    end)
    function p.Show(key, count, perPage)
        p.key = key
        local page, pages, before = Model.Page(count, perPage, B.pages[key])
        p.page, p.pages = page, pages
        B.pages[key] = page
        if pages > 1 then
            p.next:SetText(string.format("%d/%d  >", page, pages))
            p.next:Show()
        else
            p.next:Hide()
        end
        return before, pages > 1
    end
    return p
end

--- Skip once on a board (Model.Build's), or its Undo: every binding of theirs, or the bank alt.
function Board.Skip(board)
    if Board.Busy() or not Board.CanSkip(board) then return false end
    Board.Dismiss()
    if board.bank then
        ns.Bags.SkipBankAlt(not ns.Bags.BankAltSkipped())
    else
        for _, key in ipairs(board.routes) do
            if board.skipping then ns.Routes.Unskip(key) else ns.Routes.SkipOnce(key) end
        end
    end
    Board.Refresh()
    return true
end
--- Is there something to skip on it (a food or a spare bag for one of the account's own isn't a binding's)?
function Board.CanSkip(board)
    return board ~= nil and not B.ctx.busy and not board.none and (board.bank == true or #board.routes > 0)
end

-- The round picture on a board or a shelf: a press opens that one large (BoardOpen.lua). For the mouse; the
-- controller has L3 on anything of the board's.
local function openIcon(f, name)
    local icon = plain(name .. "Icon", f, 3)
    icon:SetSize(34, 34)
    icon:SetPoint("CENTER", f.face, "CENTER")
    icon:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    icon:SetScript("OnClick", function()
        local key = f.board and f.board.key or f.key
        if not Board.PressPicture(key) then Board.Open(key) end
    end)
    W.Tip(icon, nil, function() return Board.OpenTip(f.board and f.board.key or f.key) end)
    ns.Nav.Skip(icon)
    icon:Show()
    f.icon = icon
end

local function createBoard(i, name)
    local b = leather(B.frame, name)
    openIcon(b, name)
    b.pager = pager(b, name .. "Page")
    b.pager.next:SetPoint("BOTTOMLEFT", 36, 5)
    b.skip = W.AutoGrow(W.Button(b, "Skip once", 76, function() Board.Skip(b.board) end, name .. "Skip"))
    W.Tip(b.skip, nil, function()
        local board = b.board or {}
        local who = tostring(board.name)
        if board.skipping then return "Mail to " .. who .. " again, this visit." end
        return board.bank and ("Mail nothing to " .. who .. " this visit: it stays in your bags.")
            or ("What your bindings send to " .. who .. ", and what you put here, isn't mailed to them this visit.")
    end)
    b.skip:SetHeight(BUTTON)
    b.skip:SetPoint("BOTTOMRIGHT", -6, 5)
    -- The cog: what they get, each binding with its Skip and Remove (BoardPop.lua).
    b.cog = plain(name .. "Options", b, 3)
    b.cog:SetSize(18, 18)
    b.cog:SetPoint("TOPRIGHT", -8, -8)
    local gear = b.cog:CreateTexture(nil, "ARTWORK")
    gear:SetAllPoints()
    if not atlas(gear, "questlog-icon-setting") then gear:SetTexture("Interface\\Buttons\\UI-OptionsButton") end
    b.cog:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    b.cog:SetScript("OnClick", function() Board.Pop("who", b.board and b.board.key, b.cog) end)
    W.Tip(b.cog, "Options", function() return "What " .. tostring(b.board and b.board.name or "they") .. " gets, and why." end)
    b.empty = W.Label(b, "GameFontDisableSmall")
    b.empty:SetPoint("TOPLEFT", 14, -Model.HEAD - 4)
    b.empty:SetJustifyH("LEFT")
    if i == 1 then -- without a bank alt: the way to pick one, on its board
        b.choose = W.Button(b, "Choose bank alt...", 150, function() ns.SettingsUI.Show(Board.Window(), "pick") end, name .. "Choose")
        b.choose:SetPoint("BOTTOMLEFT", 10, 6)
        b.choose:Hide()
    end
    b:Hide()
    return b
end

local function emptyText(board)
    if board.dock then return "Nothing in your bags is for " .. (board.key == Model.VENDOR and "the vendor." or "your bank.") end
    if board.seller then return "Nothing in your bags is worth listing." end
    if board.none then return "No bank alt: what's worth selling stays in your bags." end
    if board.skipped then return "Skipped this time: what goes here stays in your bags." end
    return "Nothing for them right now."
end

-- A board's name, and what its picture and edge take of the board's width.
local NAME, COG = 46, 22
local PORTRAIT = 60 -- the window's own picture, left of the top row
local shelfTitle
local function nameOf(board)
    if board.dock then return shelfTitle(board.key) end
    return board.none and "Bank alt" or S.withMark(board.name, board.name)
end

-- How many of the Bank shelf's items can go to the bank alt at one press, and can't (Board.AllToAlt): at a mailbox.
local function bankable()
    if B.model.dock then return 0, 0 end
    local go, stay = Board.Bankable()
    return #go, #stay
end
local PAGER = 48 + 4 + 26 + 8 -- a shelf's page buttons and their edge
-- Where that button starts on its shelf: after the shelf's name.
local function toAltAt()
    local f = B.shelves[Model.BANK]
    f.name:SetText(shelfTitle(Model.BANK))
    return 40 + ownWidth(f.name) + 8
end

local function itemsText(n) return n == 0 and "nothing" or string.format("%d item%s", n, n == 1 and "" or "s") end

-- The width a column and the shelves need for every name to stand whole, whatever the font (AGENTS "Windows and
-- labels": the window gets wider before a name is cut; one the screen has no room for is whole in its tooltip).
-- Once per scan, over every page, and never less while the window is open: nothing moves under the mouse
-- because a page was turned or an item moved (B.needs, forgotten when the window closes).
local function measure()
    if B.measured == B.model then return end
    B.measured = B.model
    local needs = B.needs or { col = 0, shelf = 0 }
    B.needs = needs
    local head, card, row = B.boards[1].name, B.cards[1].name, B.rows[1]
    local function line(item)
        row.name:SetText(UI.ItemText(item.link, item.count))
        row.why:SetText(Board.RowText(item))
        return ownWidth(row.name) + ownWidth(row.why) + 6 + SHELF_ITEM
    end
    for _, board in ipairs(B.model.boards) do
        head:SetText(nameOf(board))
        needs.col = math.max(needs.col, ownWidth(head) + NAME + COG)
        if B.model.stored then -- the narrow one beside the bank alt's bank (Model.StoredWidths): whole there too
            local note, why = B.boards[1].note, B.cards[1].why
            note:SetText(board.note or "")
            needs.col = math.max(needs.col, ownWidth(note) + NAME)
            for _, item in ipairs(board.items) do
                why:SetText(underText(item))
                needs.col = math.max(needs.col, ownWidth(why) + ITEM + B.actWidth + 6)
                needs.line = math.max(needs.line or 0, line(item) + B.actWidth + 6)
            end
        end
        for _, item in ipairs(board.items) do
            if board.compact and not B.model.stored then
                needs.col = math.max(needs.col, line(item))
            else
                card:SetText(UI.ItemText(item.link, item.count))
                needs.col = math.max(needs.col, ownWidth(card) + ITEM + (board.dock and B.actWidth + 6 or 0))
            end
        end
    end
    for key, items in pairs(B.model.shelves) do
        local f = B.shelves[key]
        f.name:SetText(shelfTitle(key))
        f.note:SetText(itemsText(#items))
        needs.shelf = math.max(needs.shelf, 40 + ownWidth(f.name) + 8 + ownWidth(f.note) + 10) -- its name, and how many
        for _, item in ipairs(items) do needs.shelf = math.max(needs.shelf, line(item)) end
    end
    needs.stored = math.max(needs.stored or 0, Board.StoredNeed())
    -- "All 5 to Rok" beside the Bank shelf's name, and that shelf's page buttons after it.
    local go, stay = bankable()
    if go > 0 then
        B.toAlt:SetText(Board.AllToAltText(go, stay, S.called(ns.Config.BankAlt())))
        for _, place in ipairs(Model.ShelfLayout(B.model.shelves, Board.Shelves())) do
            if place.key == Model.BANK then
                needs.shelf = math.max(needs.shelf, toAltAt() + W.WidthOf(B.toAlt, 60) + 8 + (#place.items > place.rows and PAGER or 0))
            end
        end
    end
end

-- That button for this redraw: on the shelf, after its name; opened large, at its foot; where its page buttons leave
-- no room (a small screen), on the line over the boards (`top`: its y), in place of the shelves' heading or after
-- Select. It never reaches the button beside it: with no room for the bank alt's name there either it says BA, the
-- tag those items get, and its tooltip the name (Codex review, 2026-12-28).
local function placeToAlt(shelfX, top, opened)
    local b = B.toAlt
    b:Hide()
    local go, stay = bankable()
    if go == 0 or B.ctx.busy or B.carry or B.sel or B.selecting then return end
    local name = S.called(ns.Config.BankAlt())
    b:SetText(Board.AllToAltText(go, stay, name))
    local function above(x, room)
        b:SetText(Board.AllToAltText(go, stay, name, true))
        if W.WidthOf(b, 60) > room then b:SetText(Board.AllToAltText(go, stay, "BA", true)) end
        Board.At(b, x, top)
    end
    if #opened > 0 then
        for _, f in ipairs(B.big) do
            if f:IsShown() and f.key == Model.BANK then
                local pages = f.pager.next
                if W.WidthOf(b, 60) + 6 + 8 + (pages:IsShown() and 36 + W.WidthOf(pages, 48) or 0) <= f:GetWidth() then
                    Board.At(b, -6, 5, "BOTTOMRIGHT", f)
                else
                    local from = Model.MARGIN + 96 + W.WidthOf(B.select, 60) + 8
                    above(from, B.railX - 8 - from)
                end
                b:Show()
            end
        end
        return
    end
    local f = B.shelves[Model.BANK]
    local x = toAltAt()
    if x + W.WidthOf(b, 60) + 8 + (f.pager.next:IsShown() and PAGER or 0) <= B.shelf then
        Board.At(b, f.x + x, f.y - 8)
        f.note:SetText("") -- the button says how many
    else
        B.stays:SetText("")
        above(shelfX, B.shelf - W.WidthOf(B.select, 60) - 8)
    end
    b:Show()
end

-- What an item's card on an opened board takes, its worth in words included (`board`: nil on a shelf).
local function cardNeed(item, board)
    local card = B.cards[1]
    card.name:SetText(UI.ItemText(item.link, item.count))
    card.why:SetText(underText(item, true))
    return math.max(ownWidth(card.name), ownWidth(card.why)) + ITEM - 12 + (board and board.dock and B.actWidth + 6 or 0)
end

-- A board's name, picture and buttons, for the frame `b` (one of the page's, or an opened one).
local function dress(b, board, width)
    b.board, b.key = board, board.key
    local goes = board.dock and #board.items or board.mails
    b.Paint((board.skipped or board.none or goes == 0) and "off" or "on")
    local entry = B.alts[(board.none or board.dock) and "" or ns.Util.NameKey(board.name) or ""]
    if board.seller or board.dock then
        b.face:SetTexture(board.dock and SHELF_ICON[board.key] or AUCTION_ICON)
        b.face:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    else
        face(b.face, entry and entry.class)
    end
    b.name:SetWidth(width - NAME - COG)
    b.note:SetWidth(width - NAME)
    b.name:SetText(nameOf(board))
    b.note:SetText(Board.NoteText(board, entry ~= nil))
    if board.none or board.seller or board.dock or B.ctx.busy then b.cog:Hide() else b.cog:Show() end
    b.skip:SetText(board.skipping and "Undo skip" or "Skip once")
    W.SetToggled(b.skip, board.skipping)
    if Board.CanSkip(board) then b.skip:Show() else b.skip:Hide() end
    if b.choose then
        if board.none and not B.ctx.busy then b.choose:Show() else b.choose:Hide() end
    end
    b.empty:SetWidth(width - 28)
    b.empty:SetText(#board.items == 0 and not Board.Calm(board) and emptyText(board) or "")
    if board == B.model.boards[1] then Board.FillCalm(board, b) end
end

--- Is there nothing to do here at all: only the one board, and nothing on it? Then it says so, with a picture (B.calm).
function Board.Calm(board)
    return #B.model.boards == 1 and #board.items == 0 and not (board.none or board.skipped or board.seller or board.compact)
end
--- Pure: its two lines, from what stands on the shelves: { [key] = stacks }.
function Board.CalmText(place, stacks)
    local head = place == Model.VENDOR and "Nothing to sell" or place == Model.BANK and "Nothing to bank" or "Nothing to send"
    local parts = {}
    for _, p in ipairs({ { Model.POST, "to mail" }, { Model.VENDOR, "for a vendor" }, { Model.BANK, "for your bank" } }) do
        local n = stacks[p[1]] or 0
        if n > 0 then parts[#parts + 1] = string.format("%d stack%s %s", n, n == 1 and "" or "s", p[2]) end
    end
    return head, #parts > 0 and table.concat(parts, ", ") or "Everything here stays in your bags"
end
--- That picture and its lines, on the board's frame `b`.
function Board.FillCalm(board, b)
    if not Board.Calm(board) then return B.calm:Hide() end
    local stacks = {}
    for key, items in pairs(B.model.shelves) do
        for _, item in ipairs(items) do stacks[key] = (stacks[key] or 0) + #(item.slots or {}) end
    end
    local head, line = Board.CalmText(B.place, stacks)
    B.calm:SetParent(b)
    B.calm:ClearAllPoints()
    B.calm:SetAllPoints(b)
    B.calm.head:SetText(head)
    B.calm.line:SetWidth((b:GetWidth() or 300) - 28)
    B.calm.line:SetText(line)
    B.calm:Show()
end

-- A board in its place on the page. `at`: its column's { x, width } (Model.Spread).
local function fillBoard(b, place, top, at)
    local board = place.board
    b.x, b.y = at.x, top - place.y
    Board.At(b, b.x, b.y)
    b:SetSize(at.width, place.height)
    dress(b, board, at.width)
    b:Show()
    placeItems(board.items, b.pager.Show(board.key, #board.items, place.rows * place.lanes), b.x + 6, b.y - Model.HEAD,
        at.width - 12, place.rows, place.lanes, board.compact)
end

--- Pure: the line under a board's name: who they are, and how many mails go.
function Board.NoteText(board, mine)
    local gone = B.gone and B.gone.by[board.key]
    if gone and not board.dock then -- a run is mailing (BoardFly.lua)
        return string.format("%d of %d mail%s sent", gone, math.max(gone, board.mails), board.mails == 1 and "" or "s")
    end
    if board.dock then return board.note or "" end
    if board.none then return "optional" end
    if board.seller then -- on the bank alt: what listing it all brings over the vendor
        local gain = 0
        for _, item in ipairs(board.items) do gain = gain + (item.result.gain or 0) end
        return itemsText(#board.items) .. (gain > 0 and (" · +" .. S.money(gain)) or "")
    end
    if board.holding > 0 then
        return string.format("held here · %d stack%s", board.holding, board.holding == 1 and "" or "s")
            .. (board.mails > 0 and string.format(", %d mail%s", board.mails, board.mails == 1 and "" or "s") or "")
    end
    local who = board.bank and "your bank alt" or mine and "your alt" or board.who or "friend"
    if board.skipped then return who .. " · skipped" end
    return board.mails > 0 and string.format("%s · %d mail%s", who, board.mails, board.mails == 1 and "" or "s") or who
end

function shelfTitle(key)
    local tag = SHELF_TAG[key]
    if key == Model.POST and ns.Config.IsBankAltHere() then return "To list, or by mail" end
    return SHELF_TITLE[key] .. (tag and ("  " .. P.Hex(tag.fg) .. tag.text .. "|r") or "")
end
local function createShelf(key)
    local f = leather(B.frame, "MailworthyShelf" .. SHELF_TITLE[key]:gsub("%s", ""))
    f.key = key
    f.Paint("off")
    f.face:SetTexture(SHELF_ICON[key])
    f.face:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    openIcon(f, "MailworthyShelf" .. key)
    f.name:SetPoint("TOPLEFT", 40, -10)
    f.name:SetText(shelfTitle(key))
    f.note:ClearAllPoints()
    f.note:SetPoint("TOPRIGHT", -10, -11)
    f.pager = pager(f, "MailworthyShelfPage" .. key)
    f.pager.next:SetPoint("TOPRIGHT", -8, -8)
    B.shelves[key] = f
end

local function fillShelf(place, top, x)
    local f = B.shelves[place.key]
    f.x, f.y = x, top - place.y
    Board.At(f, f.x, f.y)
    f:SetSize(B.shelf, place.height)
    f.name:SetText(shelfTitle(place.key))
    local before, paged = f.pager.Show(place.key, #place.items, place.rows)
    f.note:SetText(paged and "" or itemsText(#place.items))
    f:Show()
    placeItems(place.items, before, x + 6, f.y - Model.SHELF_HEAD, B.shelf - 12, place.rows, 1, true)
end

-- The window ------------------------------------------------------------------------------

-- The room for the window right of the mail window, or nil when the client doesn't say.
local function room()
    local mail = rawget(_G, "MailFrame")
    local right = type(mail) == "table" and type(mail.GetRight) == "function" and tonumber((mail:GetRight())) or nil
    local screen = tonumber((UIParent:GetWidth()))
    return right and screen and screen > 0 and (screen - right - 12) or nil
end

-- At a mailbox: what the list says (S.FillTotals, S.FillSend).
local function mailTexts(total, fees)
    local text, note = S.totalLine:GetText() or "", S.totalNote:GetText() or ""
    -- Nothing to send: no "+0c more than vendoring" under a board that says so (a receipt or a notice still shows).
    if S.result and #S.result.mail == 0 and text == UI.TotalText(S.result) then text, note = "", "" end
    total:SetText(text)
    fees:SetText(note)
    B.send:SetText(S.sendButton:GetText() or "Send")
    if S.sendButton:IsEnabled() then B.send:Enable() else B.send:Disable() end
end

--- At login, inside the mail window (`frame`): everything the board ever shows.
function Board.Create(frame)
    if B.frame then return B.frame end
    local f = CreateFrame("Frame", "MailworthyBoardView", frame)
    B.frame = f
    f:SetAllPoints(frame)
    f:SetFrameLevel(frame:GetFrameLevel() + 1)
    f:Hide()
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetPoint("TOPLEFT", 2, -18)
    bg:SetPoint("BOTTOMRIGHT", -2, 3)
    if not atlas(bg, "Legacy-Rewards-Tracker-background") then bg:SetColorTexture(0.09, 0.07, 0.05, 0.98) end
    B.metal = metalFrame(f)
    local seal = f:CreateTexture(nil, "ARTWORK")
    seal:SetSize(56, 56)
    seal:SetPoint("TOPLEFT", -5, 7)
    seal:SetTexture(LETTER)
    if not B.metal then seal:Hide() end
    local title = W.Label(f, "GameFontNormal")
    title:SetPoint("TOP", 0, -5)
    title:SetText("Mailworthy")
    B.title = title

    -- The top row: what the list has under its rows, and the way to the list.
    B.settings = W.Button(f, "Settings...", 84, function() ns.SettingsUI.Show(Board.Window()) end, "MailworthyBoardSettings")
    B.bags = W.Button(f, "Bags", 56, function() UI.ToggleBags() end, "MailworthyBoardBags")
    W.Tip(B.bags, "Bags", "Opens or closes your bags.")
    B.routing = W.Button(f, "Mail routing...", 110, function() ns.RoutesUI.Show(frame) end, "MailworthyBoardRouting")
    B.returns = W.AutoGrow(W.Button(f, "Return to sender", 130, function() UI.ToggleReturns() end, "MailworthyBoardReturn"))
    B.list = W.Button(f, "List", 50, function() Board.Choose(false) end, "MailworthyBoardList")
    W.Tip(B.list, "List", function()
        return (Board.Docked() and "Shows the same items as a list." or "Shows the same mail as a list, with every switch and notice.")
            .. " Board there comes back. One choice for the mailbox, the vendor and the bank."
    end)
    B.summary = W.Button(f, "Bank alt summary...", 140, function() ns.BankAlt.ShowWindow(frame) end, "MailworthyBoardSummary")
    B.sendBack = W.AutoGrow(W.Button(f, "Send back", 80, function() UI.ToggleSendBack() end, "MailworthyBoardSendBack"))
    B.sendBack:SetHeight(BUTTON)
    W.Tip(B.sendBack, "Send back", function() return UI.SEND_BACK_TIP end)
    Board.CreateNotes()
    B.here, B.stays, B.sells = W.Label(f, "GameFontNormalSmall"), W.Label(f, "GameFontDisableSmall"),
        W.Label(f, "GameFontNormalSmall")
    B.sells:SetText("To sell here")
    B.here:SetText("At this mailbox")
    B.stays:SetText("Not in this mail")
    B.more = W.AutoGrow(W.Button(f, "", 60, function() Board.TurnBoards(1) end, "MailworthyBoardMore"))
    W.Tip(B.more, "More boards", function() return "Next: " .. ns.Util.ListText(B.nextUp or {}, "the first ones") .. "." end)
    B.moreBack = W.PagerBack(f, B.more, "MailworthyBoardMoreBack", function() Board.TurnBoards(-1) end)
    B.calm = CreateFrame("Frame", nil, f) -- the one board when there is nothing to do (Board.FillCalm)
    local letter = B.calm:CreateTexture(nil, "ARTWORK")
    letter:SetSize(64, 64)
    letter:SetPoint("CENTER", 0, 60)
    letter:SetTexture(LETTER)
    letter:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    B.calm.head = W.Label(B.calm, "GameFontNormalLarge")
    B.calm.head:SetPoint("TOP", letter, "BOTTOM", 0, -14)
    B.calm.line = W.Label(B.calm, "GameFontHighlightSmall")
    B.calm.line:SetPoint("TOP", letter, "BOTTOM", 0, -42)
    B.calm.head:SetJustifyH("CENTER")
    B.calm.line:SetJustifyH("CENTER")
    B.calm:Hide()
    B.toAlt = W.AutoGrow(W.Button(f, "", 60, function() Board.AllToAlt() end, "MailworthyBoardShelfToAlt"))
    B.toAlt:SetHeight(BUTTON)
    B.toAlt:SetFrameLevel(f:GetFrameLevel() + 8)
    B.toAlt:Hide()
    W.Tip(B.toAlt, nil, function() return B.model and Board.AllToAltTip() or "" end)
    B.more:SetHeight(BUTTON)
    B.moreBack:SetHeight(BUTTON)

    for i = 1, BOARDS do B.boards[i] = createBoard(i, "MailworthyBoard" .. i) end
    for _, key in ipairs(Model.EVERY_SHELF) do createShelf(key) end
    for i = 1, CARDS do
        local row = itemButton("MailworthyBoardCard" .. i, 34)
        row.name:SetPoint("TOPLEFT", 46, -6)
        row.why:SetPoint("TOPLEFT", 46, -22)
        row.why:SetJustifyH("LEFT")
        row.tagBg = row.button:CreateTexture(nil, "OVERLAY")
        row.tagBg:SetSize(19, 12)
        row.tagBg:SetPoint("TOPLEFT", row.icon, "TOPLEFT", -2, 2)
        row.tag = W.Label(row.button, "GameFontHighlightSmall")
        row.tag:SetPoint("CENTER", row.tagBg, "CENTER")
        B.cards[i] = row
    end
    for i = 1, ROWS do
        local row = itemButton("MailworthyShelfRow" .. i, 19)
        row.name:SetPoint("LEFT", 30, 0)
        row.why:SetPoint("RIGHT", -26, 0)
        row.why:SetJustifyH("RIGHT")
        B.rows[i] = row
    end
    B.acts = {}
    for i = 1, CARDS do
        local b = W.Button(f, "Sell", 44, function(self)
            if self.item and not Board.Busy() then
                Board.Close(true)
                Board.Host().one(self.item)
            end
        end, "MailworthyBoardAct" .. i)
        b:SetHeight(BUTTON)
        b:SetFrameLevel(f:GetFrameLevel() + 8)
        B.actWidth = math.max(B.actWidth or 0, W.Grow(b, 44))
        b:SetText("Bank")
        B.actWidth = math.max(B.actWidth, W.Grow(b, 44))
        b:Hide()
        W.Tip(b, nil, function() return b.item and Board.Host().actTip or "" end)
        B.acts[i] = b
    end

    -- The bottom: the last move and what can be done about it (BoardCarry), the total, the fees, Send.
    B.message = W.Label(f, "GameFontHighlightSmall")
    B.message:SetJustifyH("LEFT")
    if B.message.SetWordWrap then B.message:SetWordWrap(false) end
    B.total = W.Label(f, "GameFontNormal")
    B.total:SetTextColor(0.6, 1, 0.5)
    B.total:SetJustifyH("LEFT")
    B.fees = W.Label(f, "GameFontHighlightSmall")
    B.fees:SetJustifyH("LEFT")
    B.send = W.Button(f, "Send", 236, function()
        Board.Cancel(true)
        Board.Unselect(true)
        if ns.Mailer.Busy() then
            UI.Stop()
        else
            B.open = {} -- every board, so what goes to whom is seen going; the mail is the scan's either way
            UI.Send()
        end
        Board.Texts() -- UI.Send says why nothing went in the list's own line, after the redraw
    end, "MailworthyBoardSend")
    B.send:SetHeight(32)
    W.Tip(B.send, "Send", function() return UI.SendTip() end)
    B.legend = W.Label(f, "GameFontHighlightSmall")
    B.legend:SetJustifyH("RIGHT")
    Board.CreateOpen(createBoard, { dress = dress, items = placeItems, title = shelfTitle, count = itemsText, icon = SHELF_ICON,
        auction = AUCTION_ICON, face = face, name = nameOf, pager = pager, need = cardNeed })
    Board.CreateStored({ leather = leather, openIcon = openIcon, pager = pager, face = face, icon = SHELF_ICON, title = shelfTitle })
    Board.CreateCarry()
    Board.CreateFly()
    B.select = W.Button(f, "Select", 60, function() Board.ToggleSelecting() end, "MailworthyBoardSelect")
    B.select:SetHeight(BUTTON)
    W.Tip(B.select, "Select", "Press the items, then move or lock them together. Ctrl+click picks one more without this, "
        .. "Shift+click everything in between, and Ctrl+click on a board's picture all of it.")
    Board.CreatePop()

    -- The way back, on the list: with the mouse in its title bar; with a controller on its button row, where the
    -- D-pad reaches it (Bags' place, which the controller UI doesn't have).
    S.boardButton = W.Button(S.body, "Board", 66, function() Board.Choose(true) end, "MailworthyMailBoard")
    W.Tip(S.boardButton, "Board", "Shows the same mail as boards, one for each place it goes.")
    ns.Nav.OnSelect(markRow)
    Board.AddHost(Model.MAIL, { frame = frame, title = "Mailworthy", list = { S.body, S.title }, main = B.send, room = room,
        buttons = Board.TitleButtons(frame, S.setupButton), busy = ns.Mailer.Busy, dismiss = ns.Mailer.Dismiss,
        refresh = function() UI.Refresh() end, texts = mailTexts })
    raiseButtons(Board.Host())
    ns.Log.Add("board", "created: %d boards, %d cards, %d rows; %s", BOARDS, #B.cards, #B.rows,
        B.metal and "Forever's art" or "no art on this client: plain")
    return f
end

--- A window's own title-bar buttons, over the board's art: X, "-" and what else it has.
function Board.TitleButtons(frame, more)
    local list = { frame.CloseButton }
    list[#list + 1] = W.FoldButton(frame)
    list[#list + 1] = more
    return list
end

--- The list's Board button for a scan (UI.Layout gives the button row's `y`): there only when the board can show.
function Board.PlaceSwitch(y, pad)
    local b = S.boardButton
    if not b then return end
    if not Board.Available() then return b:Hide() end
    b:ClearAllPoints()
    if pad then
        S.at(b, 550, y)
    else
        b:SetPoint("RIGHT", S.setupButton, "LEFT", -6, 0)
    end
    if ns.Mailer.Busy() then b:Disable() else b:Enable() end
    b:Show()
end

--- The total, the fees or the run's progress, and the window's big button.
function Board.Texts()
    if B.frame then Board.Host().texts(B.total, B.fees) end
end

local function legendText()
    local G, lines = ns.Gamepad, {}
    local notice = ns.Version.Text()
    if notice then lines[#lines + 1] = notice end
    if S.marked then lines[#lines + 1] = ns.Comms.MARK_KEY end
    if B.ctx.pad then
        local n = B.sel and #Board.Selected() or 0
        local keys = B.carry and { { G.FACE_BOTTOM, "put it there" }, { G.FACE_LEFT, "next place" }, { G.FACE_RIGHT, "keep it" } }
            or n > 0 and { { G.FACE_BOTTOM, "add, or take off" }, ns.Features.On("padPick") and { G.FACE_LEFT, "move " .. n } or false,
                { G.FACE_RIGHT, "let go" } }
            or { { G.FACE_BOTTOM, "lock (hold: select)" }, ns.Features.On("padPick") and { G.FACE_LEFT, "move" } or false,
                { G.FACE_TOP, Board.Host().verb or "Send" }, { G.FACE_RIGHT, #B.open > 0 and "all boards" or "close" },
                { G.STICK_LEFT_PRESS, #B.open > 0 and "put back" or "open" },
                ns.Features.On("padFold") and W.CanFold(Board.Window()) and { G.STICK_RIGHT_PRESS, "fold" } or false }
        local words = {}
        for _, k in ipairs(keys) do
            if k then words[#words + 1] = G.Glyph(k[1]) .. " " .. k[2] end
        end
        lines[#lines + 1] = table.concat(words, "    ")
    end
    return table.concat(lines, "\n"), #lines
end

--- The board for a scan (UI.Refresh): `shown` (what notices the list has), `ctx` its context.
function Board.Fill(result, ctx, shown)
    local started = clock()
    local spots = Board.Spots()
    B.result, B.ctx = result, ctx
    if not ctx.busy then B.gone = nil end
    B.alts = {}
    for _, c in ipairs(ns.Characters.Mailable()) do B.alts[ns.Util.NameKey(ns.Routes.Clean(c.name) or c.name) or ""] = c end
    if ctx.dock then -- the vendor's window or the bank's (BoardDocks.lua)
        B.model = Model.Dock(result, B.place, ctx.dock.items, ctx.dock.left)
        B.model.boards[1].note = ctx.dock.note
        B.model.stored = ctx.dock.stored -- (Stored.Groups: at the bank alt's bank)
    else
        B.model = Model.Build(result, { bankAlt = ctx.bankAlt, skipped = ctx.skipped, bindings = ns.Routes.List(),
            seller = ns.Config.IsBankAltHere() })
    end
    local m = B.moved
    B.moved = nil
    if m and m.many then B.offer = ns.Moves.AlwaysMany(m.many, m.move) elseif m then Board.Offer(m.item, m.move, m.from) end
    Board.KeepSelected()
    B.notices = ctx.dock and {} or S.Notices(shown)
    for i, note in ipairs(Board.Questions()) do table.insert(B.notices, i, note) end -- what a move asks comes first
    Board.Follow(result) -- an item being moved, in the new scan
    Board.Draw()
    Board.Glide(spots)
    B.drawn = true
    Board.stats.last = clock() - started
    Board.stats.worst = math.max(Board.stats.worst, Board.stats.last)
end

--- The page button of the boards, and its "<": also held over with an item in hand (BoardCarry.lua).
function Board.TurnBoards(by)
    B.page = (B.page or 1) + by
    Board.Draw()
end

--- Pure: that button's words: the page, and who is on the next one, as many as `most` names: "1/2  Bob, Orrin +1  >".
function Board.MoreText(page, pages, names, most)
    local shown = {}
    for i = 1, math.min(most, #names) do shown[i] = names[i] end
    local rest = #names - #shown
    return string.format("%d/%d  %s%s>", page, pages, table.concat(shown, ", "),
        #shown == 0 and "" or rest > 0 and string.format(" +%d  ", rest) or "  ")
end
-- As many names as a button `most` wide holds; the tooltip has them all.
local function nameMore(lay, most)
    B.nextUp = Model.NamesOn(B.model.boards, B.columns, lay.page + 1)
    local first = {}
    for i, name in ipairs(B.nextUp) do first[i] = S.called(name) end
    for n = #first, 0, -1 do
        B.more:SetText(Board.MoreText(lay.page, lay.pages, first, n))
        if W.WidthOf(B.more, 60) <= most then return end
    end
end

--- Draw what Board.Fill was given: a page turn or an item picked up draws again without reading the bags.
function Board.Draw()
    if not (B.frame and B.model) then return end
    Board.stats.draws = Board.stats.draws + 1
    local at, pad, busy = Board.At, B.ctx.pad, B.ctx.busy
    local space, seller, dock = Board.Host().room(), B.model.boards[1].seller == true, B.model.dock
    local lay
    local stored = B.model.stored
    if dock then
        B.columns = Model.DockLanes(#B.model.boards[1].items, B.columns)
        lay = Model.DockLayout(B.model.boards[1], B.columns)
    else
        B.columns = Model.Columns(B.model.boards, not space or space >= Model.ROOMY, B.columns)
        lay = Model.Layout(B.model.boards, Board.SendingPage() or B.page, B.columns)
    end
    B.page, B.places = lay.page, lay.places
    measure()
    -- The top row, from the right, under the title bar's own buttons (Setup, "-", X). The window is wide enough for it.
    B.returns:SetText(ns.Returns.On() and "Return to sender: on" or "Return to sender")
    W.SetToggled(B.returns, ns.Returns.On())
    if not dock and S.returnButton:IsShown() then B.returns:Show() else B.returns:Hide() end
    if UI.CanToggleBags(pad) then B.bags:Show() else B.bags:Hide() end
    if seller then B.summary:Show() else B.summary:Hide() end
    for _, b in ipairs({ B.returns, B.list }) do
        if busy then b:Disable() else b:Enable() end
    end
    B.settings:Show()
    B.list:Show()
    if dock then B.routing:Hide() else B.routing:Show() end
    local x = -Model.MARGIN
    for _, b in ipairs({ B.settings, B.bags, B.routing, B.returns, B.summary, B.list }) do
        if b:IsShown() then
            at(b, x, -38, "TOPRIGHT")
            x = x - W.WidthOf(b, 100) - 6
        end
    end
    local opened = Board.Opened()
    local col, width, shelf, spread, side, storedAt
    if stored then
        col, width, shelf, side = Model.StoredWidths(space, B.needs, math.max(PORTRAIT - x, #opened > 1 and Model.DOCK_OPEN or 0))
        lay, storedAt = Model.StoredLayout(B.model.boards[1], #Model.StoredLines(stored), side == nil and #opened == 0)
        B.places = lay.places
        spread = { { x = Model.MARGIN, width = col } }
    elseif dock then
        col, width, shelf = Model.DockWidths(lay.columns, space, B.needs.col, B.needs.shelf, math.max(PORTRAIT - x,
            #opened > 1 and Model.DOCK_OPEN or 0))
        spread = { { x = Model.MARGIN, width = col } }
    else
        B.needs.col = math.max(B.needs.col, Model.ColumnFor(lay.columns, PORTRAIT - x))
        col, width, shelf = Model.Widths(lay.columns, space, B.needs.col, B.needs.shelf)
        spread = Model.Spread(lay, col)
    end
    B.shelf = shelf
    width = Board.OpenWidth(opened, width, space)
    local window = Board.Window()
    local was = window:GetWidth()
    window:SetWidth(width)

    local y = -68
    Board.DrawNotes(y, width)
    y = y - Board.NOTES_HEIGHT
    local shelfX = width - Model.MARGIN - shelf
    B.next = { card = 1, row = 1, act = 1 }
    local others = spread[2] and spread[2].x or Model.MARGIN -- where the mail starts: after the bank alt's own list
    at(B.sells, Model.MARGIN + 2, y - 2)
    at(B.here, (seller and others or Model.MARGIN) + 2, y - 2)
    at(B.stays, shelfX + 2, y - 2)
    B.sells:SetText(seller and #opened == 0 and "To sell here" or "")
    B.here:SetText(#opened == 0 and (not seller or spread[2]) and HEADINGS[B.place][1] or "")
    B.stays:SetText(#opened == 0 and HEADINGS[B.place][2] or "")
    local owned = false
    for _, board in ipairs(B.model.boards) do owned = owned or board.owner == true end
    if owned and #opened == 0 then
        local on = ns.Held.SendingBack()
        B.sendBack:SetText(on and "Send back: on" or "Send back")
        W.SetToggled(B.sendBack, on)
        at(B.sendBack, others + 2 + ownWidth(B.here) + 8, y + 1)
        if busy then B.sendBack:Disable() else B.sendBack:Enable() end
        B.sendBack:Show()
    else
        B.sendBack:Hide()
    end
    -- Select: over the shelves at the right, or beside All boards. (Not while there is something else to press.)
    W.SetToggled(B.select, B.selecting == true)
    if busy or B.carry then
        B.select:Hide()
    else
        if #opened == 0 then at(B.select, -Model.MARGIN, y + 1, "TOPRIGHT") else at(B.select, Model.MARGIN + 96, y + 1) end
        B.select:Show()
    end
    if lay.pages > 1 and #opened == 0 then
        local from = (seller and others or Model.MARGIN) + 2 + ownWidth(B.here) + 8
            + (B.sendBack:IsShown() and W.WidthOf(B.sendBack, 80) + 8 or 0)
        nameMore(lay, shelfX - Model.SHELF_SPACE - from - 34)
        at(B.more, -Model.MARGIN - shelf - Model.SHELF_SPACE, y + 1, "TOPRIGHT")
        B.more:Show()
    else
        B.more:Hide()
    end
    y = y - 28 -- the pictures stand a little over their boards

    for i, b in ipairs(B.boards) do
        local place = #opened == 0 and lay.places[i]
        if place then
            fillBoard(b, place, y, spread[place.column])
        else
            b.board = nil
            b:Hide()
        end
    end
    for _, f in pairs(B.shelves) do f:Hide() end
    for _, place in ipairs(#opened == 0 and Model.ShelfLayout(B.model.shelves, Board.Shelves()) or {}) do
        fillShelf(place, y, shelfX)
    end
    Board.ClearStored()
    if stored and #opened == 0 then
        Board.DrawStored(Model.MARGIN + (side and col + Model.COL_GAP or 0), y - storedAt.y, side or col, storedAt)
    end
    Board.DrawOpen(opened, y, width)
    placeToAlt(shelfX, y + 29, opened)
    for i = B.next.act, #B.acts do
        B.acts[i].item, B.acts[i].key = nil, nil
        B.acts[i]:Hide()
    end
    clearFrom(B.cards, B.next.card)
    clearFrom(B.rows, B.next.row)
    y = y - Model.HEIGHT - 8
    Board.DrawCarry(y, width) -- the line under the boards, and the places an item in hand can go
    y = y - 30

    Board.Texts()
    at(B.total, Model.MARGIN + 2, y)
    B.total:SetWidth(width - 2 * Model.MARGIN - 256)
    B.fees:SetWidth(width - 2 * Model.MARGIN - 256)
    local under = W.Under(B.total, y, 18, 3)
    at(B.fees, Model.MARGIN + 2, under)
    at(Board.SendButton(), -Model.MARGIN, y, "TOPRIGHT")
    y = math.min(y - 38, W.Under(B.fees, under, 16, 4))
    local legend, lines = legendText()
    B.legend:SetText(legend)
    B.legend:SetWidth(width - 2 * Model.MARGIN - 4)
    at(B.legend, -Model.MARGIN - 2, y - 2, "TOPRIGHT")
    if lines > 0 then y = W.Under(B.legend, y, 14 * lines + 4, 6) end
    window:SetHeight(-y + 10)
    if Board.Host().resized and math.abs((was or 0) - width) > 1 then Board.Host().resized() end
    Board.DrawPop(width, -y + 10)
    markRow()
end

--- What the report says of the board: is it on, and how long a scan and a redraw took on this machine.
function Board.ReportLines()
    local s = Board.stats
    return { string.format("leather board: %s, shown as %s, last in the %s window; drawn %d times, last %.1f ms, slowest "
        .. "%.1f ms; bags read in %.1f ms, slowest %.1f ms; %s", B.frame and "on" or "off", Board.Chosen() and "the board"
        or "the list", B.place, s.draws, s.last, s.worst, s.scan, s.worstScan, B.metal and "Forever's art" or "plain"),
        "  what it learned: " .. ns.Habits.Describe() }
end

--- A bag read for the mail window, timed (UI.Refresh).
function Board.Timed(fn)
    if not B.frame then return fn() end
    local started = clock()
    local result = fn()
    Board.stats.scan = clock() - started
    Board.stats.worstScan = math.max(Board.stats.worstScan, Board.stats.scan)
    return result
end
