-- Moving an item on the Leather board (Board.lua): pick it up, then put it on a board or a shelf. It counts for
-- this visit and changes no rule (Moves.lua: what it may do, and what it never does); Always, on the line under
-- the boards, makes it last where a rule for that exists, and Undo takes the last one back.
--
-- Three ways to the same thing (AGENTS "Input": nothing is drag-only):
--   mouse        press the item's arrows, then the place; or drag it there
--   controller   Square picks the highlighted item up; the D-pad (or Square again) moves between the places,
--                Cross puts it there, Circle keeps it where it was
-- While an item is in hand each place has a cover that says what a press does there, or why it can't go there,
-- and players with no board on screen have a button under the boards. The covers are ours, over our own boards;
-- the game's own cursor item is never used, so nothing in the bags is touched by a drag.
local _, ns = ...

local UI, W, Model, Board = ns.MailWindow, ns.Widgets, ns.BoardModel, ns.Board
local S, B = UI.shared, ns.Board.shared

local TURN = 0.6 -- seconds an item is held over the boards' page button before they turn
local PEOPLE = 4 -- players without a board on screen, a button each at a time
-- B.carry: what is in hand: { items (one, or the picked ones: BoardSelect.lua), item (the first), key (its
-- Routes.PickKey), people, from, drag }
-- B.said: a line for a press that did nothing (why this item can't be moved)

local function itemName(item) return ns.Util.LinkName(item.link) or "this item" end

--- Where each place on a board or shelf stands for: the moves a press there makes with `item`. The bank alt's board
--- has two, to sell and to bank; so has the board of a character this one holds the item for: back to them, or here.
--- The one shelf for all mail, away from a mailbox: the bank alt's two, and back to the player whose rule takes it.
local function movesFor(key, name, items)
    local M = ns.Moves
    if key == Model.POST then
        local list, to = {}, nil
        for i, item in ipairs(items) do
            local ruled = (item.ruled or item.result or {}).to
            to = (i == 1 or ruled == to) and ruled or nil
            if not to then break end
        end
        if to then list[1] = { kind = M.PERSON, to = to } end
        if ns.Config.IsBankAltHere() then
            list[#list + 1] = { kind = M.LIST }
        else
            list[#list + 1], list[#list + 2] = { kind = M.SELL }, { kind = M.HOLD }
        end
        return list
    end
    if key == Model.AUCTION then return { { kind = M.LIST } } end
    if key == Model.ALT then return { { kind = M.SELL }, { kind = M.HOLD } } end
    if key == Model.VENDOR then return { { kind = M.VENDOR } } end
    if key == Model.BANK then return { { kind = M.BANK } } end
    if key == Model.BAGS then return { { kind = M.BAGS } } end
    for _, item in ipairs(items) do
        for _, owner in ipairs(item.heldOf or item.releasedOf or {}) do
            if Model.PersonKey(owner) == key then return { { kind = M.PERSON, to = name }, { kind = M.KEEP, to = name } } end
        end
    end
    return { { kind = M.PERSON, to = name } }
end

--- Pure: a cover's words for a move the item can make, or `them` (several). A player's whole name: two may share the
--- first one.
function Board.MoveText(move, item, them)
    local M, it = ns.Moves, them and "them" or "it"
    if move.kind == M.PERSON then
        return "Send " .. it .. (item and item.heldOf and " back to " or " to ") .. tostring(move.to)
    end
    if move.kind == M.KEEP then return "Hold " .. it .. " here for " .. tostring(move.to) end
    if move.kind == M.LIST then return "For the auction house" end
    return ({ [M.SELL] = "Send " .. it .. ", to be sold", [M.HOLD] = "Send " .. it .. ", to be banked",
        [M.VENDOR] = "For the vendor", [M.BANK] = "For the bank", [M.BAGS] = "Keep " .. it .. " in the bags" })[move.kind]
end

-- What a cover or a button does with what is in hand, in words: with several, how many of them.
local function wordsFor(b)
    local c = B.carry
    if #c.items == 1 then return Board.MoveText(b.move, c.item) end
    local n = #b.go
    return Board.MoveText(b.move, c.item, true) .. (n == #c.items and ": all " .. n or string.format(": %d of %d", n, #c.items))
end

-- The same on a small board of the rail: its name, or which of its two places; the whole of it is in its tooltip.
local function shortText(b)
    local M, move = ns.Moves, b.move
    if not b.two then return tostring(b:GetParent().title) end
    if move.kind == M.PERSON and Board.Docked() then return S.firstName(move.to) end
    return ({ [M.SELL] = "To sell", [M.HOLD] = "To bank", [M.KEEP] = "Hold it", [M.PERSON] = "Send back" })[move.kind]
end

--- Pure: the line after a move. `away`: not at a mailbox, so what goes by mail goes at the next one.
function Board.MovedText(name, move, firstName, bankAlt, away)
    local M = ns.Moves
    local when = away and "at your next mailbox visit" or "this visit"
    if move and move.kind == M.LIST then return name .. " waits to be listed, this once." end
    if move and move.kind == M.KEEP then return string.format("%s is held here for %s.", name, tostring(move.to)) end
    if not move then return name .. " follows its own rule again." end
    if move.kind == M.PERSON then return string.format("%s goes to %s, this visit.", name, tostring(move.to)) end
    if move.kind == M.SELL then return string.format("%s goes to %s to be sold, %s.", name, firstName(bankAlt), when) end
    if move.kind == M.HOLD then return string.format("%s goes to %s to be banked, %s.", name, firstName(bankAlt), when) end
    if move.kind == M.VENDOR then return name .. " waits for the vendor, this once." end
    if move.kind == M.BANK then return name .. " waits for your bank, this once." end
    return name .. (away and " stays in your bags for now." or " stays in your bags, this visit.")
end

--- Why this item can't be moved there, in the scan on screen, or nil when it can. `people`: Moves.People.
function Board.Refusal(item, move, people)
    local settings = B.result.settings
    if move.kind == ns.Moves.VENDOR then -- never sold: it may go back to them (Vendor.lua)
        if B.owedIn ~= B.result then B.owed, B.owedIn = ns.Vendor.OwedNames(), B.result end -- once a scan
        local from = B.owed[item.itemID]
        if from then return tostring(from) .. " mailed it to you" end
    end
    return ns.Moves.Refused(item, move, { own = item.own or item.result, price = item.price, settings = settings,
        routes = B.result.routes, people = people, hold = settings.hold or (settings.forTags and ns.Bags.HoldReason()) or nil })
end

-- What a move would do with what is in hand: `go` = the items it takes, `stay` = { item, why } it leaves, and how many
-- are there already.
local function tally(move, skipped)
    local go, stay, here = {}, {}, 0
    for _, item in ipairs(B.carry.items) do
        local place, how = Model.PlaceOf(item)
        if B.model.notes and B.model.notes[item] then place = Model.BAGS end -- tagged V, and no vendor gets it (Model.Dock)
        local to, toHow = Model.PlaceOfMove(move, item)
        if place == to and how == toHow then
            here = here + 1
        else
            local why = skipped and move.kind == ns.Moves.PERSON and "skipped this time"
                -- (what was released goes back to being held by itself: Held.lua's own press)
                or move.kind == ns.Moves.KEEP and #B.carry.items > 1 and not item.heldOf and "hold it again on its own"
                or Board.Refusal(item, move, B.carry.people)
            if why then stay[#stay + 1] = { item = item, why = why } else go[#go + 1] = item end
        end
    end
    return go, stay, here
end

-- A cover over a place: a press puts the item there.
local function createCover(parent, name)
    local b = B.plain(name, parent, 9)
    b.shade = b:CreateTexture(nil, "BACKGROUND")
    b.shade:SetAllPoints()
    b.edge = b:CreateTexture(nil, "BORDER")
    b.edge:SetPoint("BOTTOMLEFT", 6, 4)
    b.edge:SetPoint("BOTTOMRIGHT", -6, 4)
    b.edge:SetHeight(2)
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    b.label = W.Label(b, "GameFontNormal")
    b.label:SetPoint("LEFT", 10, 0)
    b.label:SetPoint("RIGHT", -10, 0)
    b:SetScript("OnClick", function() Board.Drop(b) end)
    W.Tip(b, nil, function()
        if not (b.short and b.move and B.carry) then return "" end
        return b.reason and ("Not here: " .. b.reason .. ".") or b.isHere and "It is here." or (wordsFor(b) .. ".")
    end)
    return b
end

local function fillCover(b, move, skipped, short, two)
    b.move, b.short, b.two = move, short, two
    local here
    b.go, b.stay, here = tally(move, skipped)
    b.isHere = #b.go == 0 and here > 0
    b.reason = #b.go == 0 and here == 0 and b.stay[1].why or nil
    if b.reason then
        b.shade:SetColorTexture(0.12, 0.03, 0.03, 0.94)
        b.edge:SetColorTexture(0.6, 0.15, 0.1, 1)
        b.label:SetText("|cffc08070" .. (short and shortText(b) or "Not here: " .. b.reason) .. "|r")
    elseif b.isHere then
        b.shade:SetColorTexture(0.05, 0.05, 0.05, 0.93)
        b.edge:SetColorTexture(0.5, 0.5, 0.5, 1)
        b.label:SetText("|cffaaaaaa" .. (short and shortText(b) or #B.carry.items > 1 and "They are here: press to leave them"
            or "It is here: press to leave it") .. "|r")
    else
        b.shade:SetColorTexture(0.04, 0.1, 0.03, 0.93)
        b.edge:SetColorTexture(0.3, 0.8, 0.3, 1)
        b.label:SetText(short and (shortText(b) .. (#b.stay > 0 and string.format(" %d/%d", #b.go, #B.carry.items) or ""))
            or wordsFor(b))
    end
    b:Show()
end

--- At login (Board.Create): the covers, the buttons for players without a board, the line's buttons and the
--- picture that follows the mouse.
function Board.CreateCarry()
    -- Two each: the bank alt's board (to sell, to bank), and who this character holds the item for (back, or here).
    for name, list in pairs({ MailworthyBoardPlace = B.boards, MailworthyBoardBigPlace = B.big, MailworthyBoardRailPlace = B.tiles }) do
        for i, b in ipairs(list) do
            b.covers = { createCover(b, name .. i), createCover(b, name .. i .. "Hold"), createCover(b, name .. i .. "Third") }
        end
    end
    for _, key in ipairs(Model.EVERY_SHELF) do
        local shelf, name = B.shelves[key], "MailworthyShelfPlace" .. key
        shelf.covers = { createCover(shelf, name) }
        if key == Model.POST then
            shelf.covers[2], shelf.covers[3] = createCover(shelf, name .. "Hold"), createCover(shelf, name .. "Third")
        end
    end
    B.people = {}
    for i = 1, PEOPLE do
        local b = W.AutoGrow(W.Button(B.frame, "", 80, function(self) Board.Drop(self) end, "MailworthyBoardPerson" .. i))
        W.Tip(b, nil, function()
            return b.move and B.carry and (wordsFor(b) .. (b.move.kind == ns.Moves.PERSON and ", this visit." or ".")) or ""
        end)
        b:Hide()
        B.people[i] = b
    end
    B.morePeople = W.Button(B.frame, "More", 56, function()
        if B.carry then
            B.carry.from = B.carry.next
            Board.Draw()
            ns.Nav.Revalidate()
        end
    end, "MailworthyBoardMorePeople")
    B.cancel = W.Button(B.frame, "Cancel", 64, function() Board.Cancel() end, "MailworthyBoardCancel")
    B.undo = W.Button(B.frame, "Undo", 56, function() Board.Undo() end, "MailworthyBoardUndo")
    B.always = W.AutoGrow(W.Button(B.frame, "Always", 110, function() Board.Always() end, "MailworthyBoardAlways"))
    W.Tip(B.always, "Always", function()
        return (B.offer and B.offer.tip or "Saves a rule for this, so it goes there by itself from now on.")
            .. " Without it, the move is for this visit only."
    end)
    B.allKind = W.AutoGrow(W.Button(B.frame, "All", 90, function() Board.MoveRest() end, "MailworthyBoardRest"))
    W.Tip(B.allKind, nil, function()
        return B.rest and string.format("Moves the other %d there too.", #B.rest.items) or ""
    end)
    -- With several picked (BoardSelect.lua): what to do with them.
    B.moveAll = W.Button(B.frame, "Move", 56, function() Board.MoveSelected() end, "MailworthyBoardMovePicked")
    W.Tip(B.moveAll, "Move", "Then press the place they go. What can't go there stays where it is.")
    B.lockAll = W.Button(B.frame, "Lock", 62, function() Board.LockSelected() end, "MailworthyBoardLockPicked")
    B.clear = W.Button(B.frame, "Clear", 56, function() Board.Unselect(); ns.Nav.Revalidate() end, "MailworthyBoardClearPicked")
    for _, b in ipairs({ B.morePeople, B.cancel, B.undo, B.always, B.allKind, B.moveAll, B.lockAll, B.clear }) do b:Hide() end

    local ghost = CreateFrame("Frame", "MailworthyBoardGhost", UIParent)
    ghost:SetSize(34, 34)
    ghost:SetFrameStrata("TOOLTIP")
    ghost.icon = ghost:CreateTexture(nil, "ARTWORK")
    ghost.icon:SetAllPoints()
    ghost.icon:SetAlpha(0.85)
    ghost.count = W.Label(ghost, "NumberFontNormal")
    ghost.count:SetPoint("BOTTOMRIGHT", -2, 2)
    local over, held = nil, 0
    ghost:SetScript("OnUpdate", function(self, dt) -- only while it shows
        -- Held over the page button of the boards, they turn: a player on another page can be dropped on too.
        local by = B.more:IsVisible() and B.more:IsMouseOver() and 1 or B.moreBack:IsVisible() and B.moreBack:IsMouseOver() and -1 or nil
        held = by and by == over and held + (tonumber(dt) or 0) or 0
        over = by
        if held > TURN then
            held = 0
            Board.TurnBoards(by)
        end
        local ok, x, y = pcall(rawget(_G, "GetCursorPosition") or function() return nil end)
        local scale = ok and x and tonumber((UIParent:GetEffectiveScale())) or nil
        if not scale or scale <= 0 then return end
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale + 10, y / scale - 6)
    end)
    ghost:Hide()
    B.ghost = ghost
end

-- The frames that stand for a place now, in reading order: the page's boards and shelves, or the opened ones and the
-- rail's: { { frame, key, board (Model.Build's; nil on a shelf), small }, ... }.
local function frames()
    local list = {}
    local function add(f, key, board, small)
        if key and f:IsShown() then list[#list + 1] = { frame = f, key = key, board = board, small = small } end
    end
    for _, group in ipairs({ B.boards, B.big }) do
        for _, f in ipairs(group) do add(f, f.board and f.board.key or f.key, f.board) end
    end
    for _, key in ipairs(Board.Shelves()) do add(B.shelves[key], key) end
    for _, f in ipairs(B.tiles) do add(f, f.key, f.board, true) end
    return list
end

--- The covers and people a press can put the item on, in reading order: { button, ... }.
local function places()
    local list = {}
    local function add(b) if b:IsShown() and b.move then list[#list + 1] = b end end
    for _, place in ipairs(frames()) do
        for _, c in ipairs(place.frame.covers) do add(c) end
    end
    for _, b in ipairs(B.people) do add(b) end
    return list
end

--- Is an item in hand?
function Board.Carrying() return B.carry ~= nil end

--- Which of the window's buttons the D-pad reaches: with an item in hand, only the places it can be put,
--- the next players and Cancel.
function Board.Reaches(button)
    if B.pop and Board.Showing() then return Board.OnPop(button) end
    if not (B.carry and Board.Showing()) then return true end
    return button.move ~= nil or button == B.cancel or button == B.morePeople
end

--- Pick an item up (`how`: "arrows", "drag" or "Square"), with the others when it is one of several picked. False, with
--- the reason on the line under the boards, when it can't be moved at all.
function Board.PickUp(item, how)
    if not item or Board.Busy() or not Board.Showing() then return false end
    S.hideTooltip()
    Board.Close(true)
    B.offer, B.want, B.rest, B.said = nil, nil, nil, nil
    ns.Moves.ForgetUndo()
    local items = Board.Picked(item) and Board.Selected() or { item }
    local free
    for _, one in ipairs(items) do free = free or not Board.WhyFixed(one) end
    if not free then
        B.said = #items > 1 and "None of these can move: unlock them first." or Board.WhyFixed(items[1])
        Board.Draw()
        return false
    end
    if #items == 1 then Board.Unselect(true) end
    B.carry = { item = item, items = items, key = ns.Routes.PickKey(item), from = 1,
        people = ns.Moves.People(B.result.routes), drag = how == "drag" }
    ns.Log.Add("board", "picked up %s (%s)", tostring(item.link), tostring(how))
    if how ~= "Square" then
        B.ghost.icon:SetTexture(item.icon)
        B.ghost.count:SetText(#items > 1 and #items or "")
        B.ghost:Show()
    end
    Board.Draw()
    if how == "Square" then Board.NextPlace() end
    return true
end

--- Leave the item where it was. `quiet`: no redraw (the window is closing or about to draw).
function Board.Cancel(quiet)
    B.said = nil
    if not B.carry then return false end
    local key = B.carry.key
    B.carry = nil
    B.ghost:Hide()
    if not quiet then
        Board.Draw()
        Board.Focus(key)
    end
    return true
end

--- Move what is picked: the button's press, or Square with something picked.
function Board.MoveSelected()
    local items = Board.Selected()
    local now = ns.Nav.Current()
    local row = now and S.rowOf[now]
    return #items > 0 and Board.PickUp(row and row.item and Board.Picked(row.item) and row.item or items[1], now and "Square" or "arrows")
end

--- The bags changed with something in hand: the same items in the new scan, without those that are gone.
function Board.Follow(result)
    local c = B.carry
    if not c then return end
    local now, items = {}, {}
    for _, list in ipairs({ result.mail, result.keep }) do
        for _, item in ipairs(list) do now[ns.Routes.PickKey(item)] = item end
    end
    for _, item in ipairs(c.items) do
        local same = now[ns.Routes.PickKey(item)]
        if same and (#c.items > 1 or not ns.Valuation.HardKeep(same.result)) then items[#items + 1] = same end
    end
    if #items == 0 then return Board.Cancel(true) end
    c.items, c.item = items, now[c.key] or items[1]
end

--- The controller's highlight back on an item after the board was drawn again, wherever it is now.
function Board.Focus(key)
    if not ns.Nav.Current() then return end
    for _, list in ipairs({ B.cards, B.rows }) do
        for _, row in ipairs(list) do
            if row.item and row.button:IsVisible() and ns.Routes.PickKey(row.item) == key then
                return ns.Nav.Select(row.button)
            end
        end
    end
    ns.Nav.Revalidate()
end

--- Put the item in hand on a place (its cover, or a player's button). True when it moved.
function Board.Drop(cover)
    local c = B.carry
    if not c or not cover or not cover.move then return false end
    if cover.reason then return false end
    if cover.isHere then
        Board.Cancel()
        return false
    end
    local item, move = c.item, cover.move
    if #c.items > 1 then
        B.carry = nil
        B.ghost:Hide()
        return Board.MoveMany(cover.go, cover.stay, move)
    end
    if move.kind == ns.Moves.KEEP and not item.heldOf then -- released before: held again, as the list's Held does
        B.carry = nil
        B.ghost:Hide()
        Board.Dismiss()
        ns.Moves.HoldAgain(item, Board.MovedText(itemName(item), move))
        Board.Refresh()
        return true
    end
    -- Back to where its own rule has it: no move at all, so a rule that changes later is followed.
    move = Board.UnlessRuled(move)(item)
    B.carry = nil
    B.ghost:Hide()
    return Board.MoveTo(item, move)
end

--- Put an item somewhere (`move`; nil: back on its own rule), say so and offer Undo and Always. True when it moved.
function Board.MoveTo(item, move)
    ns.lastCommand = "Mailworthy board move"
    Board.Dismiss() -- what shows changes: the last run's receipt no longer describes it
    B.said, B.offer, B.want, B.rest = nil, nil, nil, nil
    local from = Model.PlaceOf(item)
    local n = ns.Moves.Set({ item }, move, Board.MovedText(itemName(item), move, S.called, ns.Config.BankAlt(),
        Board.Docked()))
    B.offerKey = ns.Routes.PickKey(item)
    if n > 0 and move then B.moved = { item = item, move = move, from = from } end -- (Board.Fill: Board.Offer)
    B.note = 1 -- the question after three visits comes up on the line at the top
    Board.Refresh()
    Board.Focus(B.offerKey)
    return n > 0
end

--- Put several items somewhere, each by its own rules: `stay` = { { item, why }, ... } are left where they are and named.
function Board.MoveMany(items, stay, move)
    ns.lastCommand = "Mailworthy board move"
    Board.Dismiss()
    B.said, B.offer, B.want, B.rest = nil, nil, nil, nil
    local alt = ns.Config.BankAlt()
    local text = #items == 1 and Board.MovedText(itemName(items[1]), move, S.called, alt, Board.Docked())
        or Board.MovedMany(#items, "items", move, alt, Board.Docked())
    if #stay > 0 then
        text = text .. string.format(" %s: %s.", #stay == 1 and (itemName(stay[1].item) .. " stays") or (#stay .. " stay"), stay[1].why)
    end
    Board.Unselect(true)
    local n = ns.Moves.Set(items, Board.UnlessRuled(move), text)
    B.offerKey = ns.Routes.PickKey(items[1])
    if n > 0 then B.moved = { many = items, move = move } end -- (Board.Fill: Moves.AlwaysMany)
    B.note = 1
    Board.Refresh()
    Board.Focus(B.offerKey)
    return n > 0
end

--- A drag ended: on the place under the mouse, or back where it was.
function Board.DropUnderMouse()
    if not (B.carry and B.carry.drag) then return false end
    for _, b in ipairs(places()) do
        local ok, over = pcall(b.IsMouseOver, b)
        if ok and over then
            local moved = Board.Drop(b)
            if B.carry then Board.Cancel() end -- a place that doesn't take it: back where it was
            return moved
        end
    end
    Board.Cancel()
    return false
end

--- The next place the item in hand can go (Square again): the highlight goes there.
function Board.NextPlace()
    local open, at = {}, 0
    for _, b in ipairs(places()) do
        if not b.reason and not b.isHere then
            open[#open + 1] = b
            if b == ns.Nav.Current() then at = #open end
        end
    end
    if #open == 0 then return ns.Nav.Revalidate() end
    ns.Nav.Select(open[at % #open + 1])
end

--- Square on the board: picks the highlighted item up, or goes to the next place for the one in hand.
function Board.PadSquare()
    if B.carry then
        Board.NextPlace()
        return true
    end
    if B.sel then return Board.MoveSelected() end
    for _, place in ipairs(frames()) do -- on a board's cog: Skip once, or its Undo
        if place.board and place.frame.cog == ns.Nav.Current() then return Board.Skip(place.board) end
    end
    local row = S.rowOf[ns.Nav.Current()]
    return row ~= nil and row.onBoard == true and row.item ~= nil and Board.PickUp(row.item, "Square")
end

--- Triangle on the board (operator, 2026-12-24: "Yes, use Triangle"): to Send, and from there back to where the
--- highlight was. False when the board isn't what shows: Triangle does what it did.
function Board.PadTriangle()
    if not (Board.Showing() and ns.Nav.Root() == Board.Window()) then return false end
    if B.carry then return true end
    Board.Close(true)
    local now = ns.Nav.Current()
    local send = Board.SendButton()
    if now == send then
        local back = B.before
        B.before = nil
        if back and back:IsVisible() then ns.Nav.Select(back) else ns.Nav.Reset() end
    else
        B.before = now
        ns.Nav.Select(send)
    end
    return true
end

--- Circle goes one step back before it closes the window: an item in hand stays where it was, the panel closes, the
--- picked items are let go, all boards show again.
--- True when it did.
function Board.PadCircle()
    if not (Board.Showing() and ns.Nav.Root() == Board.Window()) then return false end
    return Board.Cancel() or Board.Close() or Board.Unselect() or Board.ShowAll()
end

function Board.Undo()
    if Board.Busy() or not ns.Moves.Undo() then return false end
    B.offer, B.want, B.rest = nil, nil, nil
    Board.Dismiss()
    Board.Refresh()
    ns.Nav.Revalidate()
    return true
end

--- What a row's tooltip says about moving its item (MailTooltip), for the mouse or the controller.
function Board.MoveLine(pad)
    if pad then
        return ns.Gamepad.Glyph(ns.Gamepad.FACE_LEFT) .. " to move it: another board, a shelf, or a player. Hold "
            .. ns.Gamepad.Glyph(ns.Gamepad.FACE_BOTTOM) .. " to pick several."
    end
    return "Drag it, or press its arrows, to move it. Ctrl+click picks several."
end

-- The people buttons for an item in hand: everyone it can be sent to who has no board on screen.
local function withoutBoard()
    local onScreen, rest = {}, {}
    if Board.Docked() then return rest end -- one-time sends to a player are made at a mailbox
    for _, place in ipairs(frames()) do onScreen[place.key] = true end
    for _, p in ipairs(B.carry.people) do
        local move = { kind = ns.Moves.PERSON, to = p.name }
        if not onScreen[Model.PersonKey(p.name)] and #tally(move) > 0 then rest[#rest + 1] = move end
    end
    -- What was released can be held for who stored it again.
    for _, name in ipairs(#B.carry.items == 1 and B.carry.item.releasedOf or {}) do
        if not onScreen[Model.PersonKey(name)] then rest[#rest + 1] = { kind = ns.Moves.KEEP, to = name } end
    end
    return rest
end

local function fillPeople(rest, x, y, room)
    -- First name -> how many have it, of everyone with a board or a button: two Bobs, and Bob's button says which.
    local share, counted = {}, {}
    local function count(name)
        local key = name and Model.PersonKey(name)
        if not key or counted[key] then return end
        counted[key] = true
        local first = S.firstName(name)
        share[first] = (share[first] or 0) + 1
    end
    for _, board in ipairs(B.model.boards) do count(board.name) end
    for _, p in ipairs(B.carry.people) do count(p.name) end
    -- As many as fit from the first of this page on, at least one; More goes on with the next, round to the first.
    if (B.carry.from or 1) > #rest then B.carry.from = 1 end
    local from, shown = B.carry.from or 1, 0
    for i, b in ipairs(B.people) do
        local move = rest[from + i - 1]
        b.move, b.reason, b.isHere = nil, nil, nil
        b:Hide()
        if move and shown == i - 1 then
            local first = S.firstName(move.to)
            local called = (share[first] or 1) > 1 and move.to or first
            b:SetText(move.kind == ns.Moves.KEEP and ("Hold for " .. called) or S.withMark(move.to, called))
            if i == 1 or x + W.WidthOf(b, 80) <= room then
                b.move, shown = move, i
                b.go, b.stay = tally(move)
                Board.At(b, x, y)
                b:Show()
                x = x + W.WidthOf(b, 80) + 4
            end
        end
    end
    B.carry.next = from + shown
    if shown < #rest then
        Board.At(B.morePeople, x, y)
        B.morePeople:Show()
    end
end

--- The line under the boards (its top at `y`), and with an item in hand the covers (Board.Draw).
function Board.DrawCarry(y, width)
    for _, group in ipairs({ B.boards, B.shelves, B.big, B.tiles }) do
        for _, f in pairs(group) do for _, c in ipairs(f.covers) do c.move = nil; c:Hide() end end
    end
    for _, b in ipairs(B.people) do b.move = nil; b:Hide() end
    for _, b in ipairs({ B.morePeople, B.cancel, B.undo, B.always, B.allKind, B.moveAll, B.lockAll, B.clear }) do b:Hide() end
    local left = Model.MARGIN + 2
    Board.At(B.message, left, y - 5)
    if B.carry then
        local item = B.carry.item
        for _, place in ipairs(frames()) do
            local f, small = place.frame, place.small
            local moves = movesFor(place.key, place.board and place.board.name, B.carry.items)
            local edge = small and 1 or 4
            local wide, tall = math.max(1, (f:GetWidth() or 0) - 2 * edge), math.max(1, (f:GetHeight() or 0) - 2 * edge)
            for i, c in ipairs(f.covers) do
                if moves[i] then
                    -- A board's two share it, edge to edge: nothing shows through between them.
                    local each = (small and wide or tall) / #moves
                    c:ClearAllPoints()
                    c:SetPoint("TOPLEFT", f, "TOPLEFT", edge + (small and (i - 1) * each or 0), -edge - (small and 0 or (i - 1) * each))
                    c:SetSize(small and each or wide, small and tall or each)
                    fillCover(c, moves[i], place.board and place.board.skipping, small, #moves > 1)
                end
            end
        end
        local rest = withoutBoard()
        local what = #B.carry.items > 1 and (#B.carry.items .. " items") or UI.ItemText(item.link, item.count)
        B.message:SetText("Moving " .. what .. (#rest > 0 and ". Or to:" or "."))
        local textWidth = math.min(W.LabelWidth(B.message) or 240, 300)
        B.message:SetWidth(textWidth)
        Board.At(B.cancel, -Model.MARGIN, y, "TOPRIGHT")
        B.cancel:Show()
        fillPeople(rest, left + textWidth + 8, y, width - Model.MARGIN - 64 - 8 - 60)
        return
    end
    if (B.sel or B.selecting) and not B.said and not B.ctx.busy then
        local picked, x = Board.Selected(), -Model.MARGIN
        local all = true
        for _, one in ipairs(picked) do all = all and ns.Valuation.Is(one.result, ns.Valuation.K.locked) end
        B.lockAll:SetText(all and "Unlock" or "Lock")
        B.message:SetText(Board.SelectedText(picked))
        for _, b in ipairs(#picked > 0 and { B.clear, B.lockAll, B.moveAll } or {}) do
            Board.At(b, x, y, "TOPRIGHT")
            b:Show()
            x = x - W.WidthOf(b, 56) - 6
        end
        B.message:SetWidth(width - 2 * Model.MARGIN + x + Model.MARGIN - 10)
        return
    end
    local text = B.said or ns.Moves.UndoText()
    B.message:SetText(text or "") -- (nothing: Board.MarkRow says it of the item pointed at)
    local taken = 0
    if not B.said and ns.Moves.UndoText() and not B.ctx.busy then
        Board.At(B.undo, -Model.MARGIN, y, "TOPRIGHT")
        B.undo:Show()
        taken = 62
        if B.offer then
            B.always:SetText(Board.AlwaysText(B.offer))
            Board.At(B.always, -Model.MARGIN - taken, y, "TOPRIGHT")
            B.always:Show()
            taken = taken + W.WidthOf(B.always, 110) + 6
        end
        if B.rest then
            B.allKind:SetText(string.format("All %s (%d)", B.rest.name, #B.rest.items + 1))
            Board.At(B.allKind, -Model.MARGIN - taken, y, "TOPRIGHT")
            B.allKind:Show()
            taken = taken + W.WidthOf(B.allKind, 90) + 6
        end
    end
    B.message:SetWidth(width - 2 * Model.MARGIN - taken - 10)
end
