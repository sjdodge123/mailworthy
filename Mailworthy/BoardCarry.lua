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

local PEOPLE = 4 -- players without a board on screen, a button each at a time
-- B.carry: the item in hand: { item, key (Routes.PickKey), place, how (its place now), people, page, drag }
-- B.offer: what Always would save for the last move (Moves.AlwaysOffer), or nil
-- B.said: a line for a press that did nothing (why this item can't be moved)

local function itemName(item) return ns.Util.LinkName(item.link) or "this item" end

--- Where each place on a board or shelf stands for: the move a press there makes.
local function movesFor(key, name)
    local M = ns.Moves
    if key == Model.ALT then return { { kind = M.SELL }, { kind = M.HOLD } } end
    if key == Model.VENDOR then return { { kind = M.VENDOR } } end
    if key == Model.BANK then return { { kind = M.BANK } } end
    if key == Model.BAGS then return { { kind = M.BAGS } } end
    return { { kind = M.PERSON, to = name } }
end

--- Pure: a cover's words for a move the item can make. A player's whole name: two may share the first one.
function Board.MoveText(move)
    local M = ns.Moves
    if move.kind == M.PERSON then return "Send it to " .. tostring(move.to) end
    return ({ [M.SELL] = "Send it, to be sold", [M.HOLD] = "Send it, to be banked", [M.VENDOR] = "For the vendor",
        [M.BANK] = "For the bank", [M.BAGS] = "Keep it in the bags" })[move.kind]
end

--- Pure: the line after a move.
function Board.MovedText(name, move, firstName, bankAlt)
    local M = ns.Moves
    if not move then return name .. " follows its own rule again." end
    if move.kind == M.PERSON then return string.format("%s goes to %s, this visit.", name, tostring(move.to)) end
    if move.kind == M.SELL then return string.format("%s goes to %s to be sold, this visit.", name, firstName(bankAlt)) end
    if move.kind == M.HOLD then return string.format("%s goes to %s to be banked, this visit.", name, firstName(bankAlt)) end
    if move.kind == M.VENDOR then return name .. " waits for the vendor, this once." end
    if move.kind == M.BANK then return name .. " waits for your bank, this once." end
    return name .. " stays in your bags, this visit."
end

-- Why the item in hand can't go there, or nil; and whether that is where it already is.
local function refusal(move, skipped)
    local c = B.carry
    local place, how = Model.PlaceOfMove(move)
    if place == c.place and how == c.how then return nil, true end
    if skipped and move.kind == ns.Moves.PERSON then return "skipped this time" end
    local item = c.item
    return ns.Moves.Refused(item, move, { own = item.own or item.result, price = item.price, settings = B.result.settings,
        routes = B.result.routes, people = c.people, hold = B.result.settings.hold }), false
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
    return b
end

local function fillCover(b, move, skipped)
    b.move = move
    b.reason, b.isHere = refusal(move, skipped)
    if b.reason then
        b.shade:SetColorTexture(0.12, 0.03, 0.03, 0.94)
        b.edge:SetColorTexture(0.6, 0.15, 0.1, 1)
        b.label:SetText("|cffc08070Not here: " .. b.reason .. "|r")
    elseif b.isHere then
        b.shade:SetColorTexture(0.05, 0.05, 0.05, 0.93)
        b.edge:SetColorTexture(0.5, 0.5, 0.5, 1)
        b.label:SetText("|cffaaaaaaIt is here: press to leave it|r")
    else
        b.shade:SetColorTexture(0.04, 0.1, 0.03, 0.93)
        b.edge:SetColorTexture(0.3, 0.8, 0.3, 1)
        b.label:SetText(Board.MoveText(move))
    end
    b:Show()
end

--- At login (Board.Create): the covers, the buttons for players without a board, the line's buttons and the
--- picture that follows the mouse.
function Board.CreateCarry()
    for i, b in ipairs(B.boards) do
        b.covers = { createCover(b, "MailworthyBoardPlace" .. i) }
        if i == 1 then b.covers[2] = createCover(b, "MailworthyBoardPlace1Hold") end -- the bank alt: to sell, to bank
    end
    for _, key in ipairs(Model.SHELVES) do
        B.shelves[key].covers = { createCover(B.shelves[key], "MailworthyShelfPlace" .. key) }
    end
    B.people = {}
    for i = 1, PEOPLE do
        local b = W.AutoGrow(W.Button(B.frame, "", 80, function(self) Board.Drop(self) end, "MailworthyBoardPerson" .. i))
        W.Tip(b, nil, function(self) return self.move and ("Send it to " .. self.move.to .. ", this visit.") or "" end)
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
    W.Tip(B.always, "Always", "Saves a rule for this, so it goes there by itself from now on. Without it, the move is for this visit only.")
    for _, b in ipairs({ B.morePeople, B.cancel, B.undo, B.always }) do b:Hide() end

    local ghost = CreateFrame("Frame", "MailworthyBoardGhost", UIParent)
    ghost:SetSize(34, 34)
    ghost:SetFrameStrata("TOOLTIP")
    ghost.icon = ghost:CreateTexture(nil, "ARTWORK")
    ghost.icon:SetAllPoints()
    ghost.icon:SetAlpha(0.85)
    ghost:SetScript("OnUpdate", function(self) -- only while it shows
        local ok, x, y = pcall(rawget(_G, "GetCursorPosition") or function() return nil end)
        local scale = ok and x and tonumber((UIParent:GetEffectiveScale())) or nil
        if not scale or scale <= 0 then return end
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale + 10, y / scale - 6)
    end)
    ghost:Hide()
    B.ghost = ghost
end

--- The covers and people a press can put the item on, in reading order: { button, ... }.
local function places()
    local list = {}
    local function add(b) if b:IsShown() and b.move then list[#list + 1] = b end end
    for _, b in ipairs(B.boards) do
        if b:IsShown() then for _, c in ipairs(b.covers) do add(c) end end
    end
    for _, key in ipairs(Model.SHELVES) do
        for _, c in ipairs(B.shelves[key].covers) do add(c) end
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

--- Pick an item up (`how`: "arrows", "drag" or "Square"). False, with the reason on the line under the boards,
--- when it can't be moved at all.
function Board.PickUp(item, how)
    if not item or ns.Mailer.Busy() or not Board.Showing() then return false end
    local r = item.result or {}
    S.hideTooltip()
    Board.Close(true)
    B.offer, B.said = nil, nil
    ns.Moves.ForgetUndo()
    if r.route == "return" then
        B.said = itemName(item) .. " goes back to who mailed it while Return to sender is on."
    elseif ns.Valuation.HardKeep(r) then
        B.said = ns.Valuation.Is(r, ns.Valuation.K.locked) and (itemName(item) .. " is locked: press it to unlock it first.")
            or string.format("%s stays with you: %s.", itemName(item), UI.WhyKept(r))
    end
    if B.said then
        Board.Draw()
        return false
    end
    local place, sub = Model.PlaceOf(item)
    B.carry = { item = item, key = ns.Routes.PickKey(item), place = place, how = sub, from = 1,
        people = ns.Moves.People(B.result.routes), drag = how == "drag" }
    ns.Log.Add("board", "picked up %s (%s)", tostring(item.link), tostring(how))
    if how ~= "Square" then
        B.ghost.icon:SetTexture(item.icon)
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

--- The bags changed with an item in hand: it is the same item in the new scan, or it is gone.
function Board.Follow(result)
    if not B.carry then return end
    for _, list in ipairs({ result.mail, result.keep }) do
        for _, item in ipairs(list) do
            if ns.Routes.PickKey(item) == B.carry.key and not ns.Valuation.HardKeep(item.result) then
                B.carry.item = item
                B.carry.place, B.carry.how = Model.PlaceOf(item)
                return
            end
        end
    end
    Board.Cancel(true)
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
    -- Back to where its own rule has it: no move at all, so a rule that changes later is followed.
    if item.ruled then
        local place, how = Model.PlaceOf(item, item.ruled)
        local to, toHow = Model.PlaceOfMove(move)
        if place == to and how == toHow then move = nil end
    end
    B.carry = nil
    B.ghost:Hide()
    return Board.MoveTo(item, move)
end

--- Put an item somewhere (`move`; nil: back on its own rule), say so and offer Undo and Always. True when it moved.
function Board.MoveTo(item, move)
    ns.lastCommand = "Mailworthy board move"
    ns.Mailer.Dismiss() -- what shows changes: the last run's receipt no longer describes it
    B.said = nil
    local n = ns.Moves.Set({ item }, move, Board.MovedText(itemName(item), move, S.firstName, ns.Config.BankAlt()))
    B.offer = n > 0 and move and ns.Moves.AlwaysOffer(item, move) or nil
    UI.Refresh()
    Board.Focus(ns.Routes.PickKey(item))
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
    for _, b in ipairs(B.boards) do
        if b.cog == ns.Nav.Current() then return Board.Skip(b.board) end -- on a board's cog: Skip once, or its Undo
    end
    local row = S.rowOf[ns.Nav.Current()]
    return row ~= nil and row.onBoard == true and row.item ~= nil and Board.PickUp(row.item, "Square")
end

--- Triangle on the board (operator, 2026-12-24: "Yes, use Triangle"): to Send, and from there back to where the
--- highlight was. False when the board isn't what shows: Triangle does what it did.
function Board.PadTriangle()
    if not (Board.Showing() and ns.Nav.Root() == S.frame) then return false end
    if B.carry then return true end
    Board.Close(true)
    local now = ns.Nav.Current()
    if now == B.send then
        local back = B.before
        B.before = nil
        if back and back:IsVisible() then ns.Nav.Select(back) else ns.Nav.Reset() end
    else
        B.before = now
        ns.Nav.Select(B.send)
    end
    return true
end

--- Circle goes one step back before it closes the window: an item in hand stays where it was, the panel closes.
--- True when it did.
function Board.PadCircle()
    if not (Board.Showing() and ns.Nav.Root() == S.frame) then return false end
    return Board.Cancel() or Board.Close()
end

function Board.Undo()
    if ns.Mailer.Busy() or not ns.Moves.Undo() then return false end
    B.offer = nil
    ns.Mailer.Dismiss()
    UI.Refresh()
    ns.Nav.Revalidate()
    return true
end

function Board.Always()
    local offer = B.offer
    if not offer or not ns.Moves.Always(offer) then return false end
    B.offer = nil
    UI.Refresh()
    ns.Nav.Revalidate()
    return true
end

--- What a row's tooltip says about moving its item (MailTooltip), for the mouse or the controller.
function Board.MoveLine(pad)
    if pad then return ns.Gamepad.Glyph(ns.Gamepad.FACE_LEFT) .. " to move it: another board, a shelf, or a player." end
    return "Drag it, or press its arrows, to move it."
end

-- The people buttons for an item in hand: everyone it can be sent to who has no board on screen.
local function withoutBoard()
    local onScreen, rest = {}, {}
    for _, place in ipairs(B.places) do onScreen[place.board.key] = true end
    for _, p in ipairs(B.carry.people) do
        local move = { kind = ns.Moves.PERSON, to = p.name }
        if not onScreen[Model.PersonKey(p.name)] and not refusal(move) then rest[#rest + 1] = move end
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
            b:SetText(S.withMark(move.to, share[first] > 1 and move.to or first))
            if i == 1 or x + W.WidthOf(b, 80) <= room then
                b.move, shown = move, i
                S.at(b, x, y)
                b:Show()
                x = x + W.WidthOf(b, 80) + 4
            end
        end
    end
    B.carry.next = from + shown
    if shown < #rest then
        S.at(B.morePeople, x, y)
        B.morePeople:Show()
    end
end

--- The line under the boards (its top at `y`), and with an item in hand the covers (Board.Draw).
function Board.DrawCarry(y, width)
    for _, b in ipairs(B.boards) do for _, c in ipairs(b.covers) do c.move = nil; c:Hide() end end
    for _, f in pairs(B.shelves) do for _, c in ipairs(f.covers) do c.move = nil; c:Hide() end end
    for _, b in ipairs(B.people) do b.move = nil; b:Hide() end
    for _, b in ipairs({ B.morePeople, B.cancel, B.undo, B.always }) do b:Hide() end
    local left = Model.MARGIN + 2
    S.at(B.message, left, y - 5)
    if B.carry then
        for _, b in ipairs(B.boards) do
            if b.board then
                local moves = movesFor(b.board.key, b.board.name)
                for i, c in ipairs(b.covers) do
                    if moves[i] then
                        -- The bank alt's two share its board, edge to edge: nothing shows through between them.
                        local each = math.max(1, ((b:GetHeight() or 0) - 8) / #moves)
                        c:ClearAllPoints()
                        c:SetPoint("TOPLEFT", b, "TOPLEFT", 4, -4 - (i - 1) * each)
                        c:SetSize(math.max(1, (b:GetWidth() or 0) - 8), each)
                        fillCover(c, moves[i], b.board.skipping)
                    end
                end
            end
        end
        for key, f in pairs(B.shelves) do
            local c = f.covers[1]
            c:ClearAllPoints()
            c:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -4)
            c:SetSize(B.shelf - 8, math.max(1, (f:GetHeight() or 0) - 8))
            fillCover(c, movesFor(key)[1])
        end
        local item = B.carry.item
        local rest = withoutBoard()
        B.message:SetText("Moving " .. UI.ItemText(item.link, item.count) .. (#rest > 0 and ". Or to:" or "."))
        local textWidth = math.min(W.LabelWidth(B.message) or 240, 300)
        B.message:SetWidth(textWidth)
        S.at(B.cancel, -Model.MARGIN, y, "TOPRIGHT")
        B.cancel:Show()
        fillPeople(rest, left + textWidth + 8, y, width - Model.MARGIN - 64 - 8 - 60)
        return
    end
    local text = B.said or ns.Moves.UndoText()
    B.message:SetText(text or "") -- (nothing: Board.MarkRow says it of the item pointed at)
    local taken = 0
    if not B.said and ns.Moves.UndoText() and not B.ctx.busy then
        S.at(B.undo, -Model.MARGIN, y, "TOPRIGHT")
        B.undo:Show()
        taken = 62
        if B.offer then
            B.always:SetText("Always: " .. B.offer.text)
            S.at(B.always, -Model.MARGIN - taken, y, "TOPRIGHT")
            B.always:Show()
            taken = taken + W.WidthOf(B.always, 110) + 6
        end
    end
    B.message:SetWidth(width - 2 * Model.MARGIN - taken - 10)
end
