-- The Leather board at the vendor and at the bank (operator, 2026-12-26: "make sure the vendor and bank windows are
-- built as well"): the same board as at a mailbox (Board.lua), in the vendor dock's window and the bank dock's, in
-- place of their lists. What the window sells or banks is its one board, an item each with its own Sell or Bank; the
-- rest of the bags stands on the shelves: By mail, the other place's, and Your bags. A press locks, a move counts once,
-- Always makes it last, as at a mailbox; the big button is Vendor all, or Deposit all.
--
-- It is a view here too: what is sold or banked, every check before it and every stop is Vendor.lua's and
-- BankDock.lua's. List and Board are one choice for the three windows (MailworthyDB.mailView).
local _, ns = ...

local W, Model, Board = ns.Widgets, ns.BoardModel, ns.Board
local S, B = ns.MailWindow.shared, ns.Board.shared

--- The frame a dock's list goes in, so the board can stand in its place; without the board, the window itself.
function Board.ListFrame(frame, name)
    if not Board.Available() then return frame end
    local list = CreateFrame("Frame", name, frame)
    list:SetAllPoints(frame)
    return list
end

--- Pure: how wide a window may be beside another one: `left`, `right` = that one's edges, `gapLeft`, `gapRight` = the
--- space kept to it, all in the window's own units; nil where one isn't known.
function Board.RoomBeside(left, right, screen, gapLeft, gapRight)
    if not (left and right and screen) then return nil end
    return math.max(screen - right - gapRight, left - gapLeft)
end

--- At login, from a dock's Create: its window becomes one the board can stand in. `place`: Model.VENDOR or Model.BANK;
--- `o`: Board.AddHost's fields but these, and
---   win, body      its Widgets.Shell, and Board.ListFrame's
---   extra          a button of its title bar's, or nil
---   beside()       the window it is docked to, or nil;  gaps = { left, right }
---   resized()      puts it beside that one again
---   createMain(parent, width, name)  makes its big button on the board
---   one(item)      sells or banks one item;  act, actTip: that button's words;  canAct(): can it now
---   verb           what Triangle goes to, in a word or two
--- Returns the list's Board button (its Refresh places it), or nil without the board.
function Board.AddDock(place, o)
    if not Board.Available() then return nil end
    local frame, name = o.win.frame, place == Model.VENDOR and "Vendor" or "Bank"
    o.frame = frame
    o.list = { o.body, o.win.title, o.win.sub, o.win.legend, o.win.done }
    o.buttons = Board.TitleButtons(frame, o.extra)
    o.main = o.createMain(B.frame, 236, "MailworthyBoard" .. name .. "All")
    o.main:SetHeight(32)
    o.main:Hide()
    o.room = function()
        local host = o.beside()
        if not host or type(host.GetLeft) ~= "function" then return nil end
        local k = (host:GetEffectiveScale() or 1) / (frame:GetEffectiveScale() or 1)
        local left, right, screen = host:GetLeft(), host:GetRight(), tonumber((UIParent:GetWidth()))
        return Board.RoomBeside(left and left * k, right and right * k, screen and screen > 0 and
            screen * (UIParent:GetEffectiveScale() or 1) / (frame:GetEffectiveScale() or 1) or nil, o.gaps[1] + 8, o.gaps[2] + 8)
    end
    local back = W.Button(o.body, "Board", 66, function() Board.Choose(true, place) end, "Mailworthy" .. name .. "BoardSwitch")
    W.Tip(back, "Board", "Shows the same items as boards. One choice for the mailbox, the vendor and the bank.")
    Board.AddHost(place, o)
    -- Up from the top row lands on the big button, as at a mailbox.
    ns.Nav.SetWrap(frame, function(dir)
        if dir == "up" and B.place == place and Board.Showing() and o.main:IsEnabled() and ns.Nav.AtEdge("up") then
            return o.main
        end
        return ns.Nav.DefaultWrap(dir)
    end)
    return back
end

--- A dock's Refresh: draws the board for its scan when that is what the player sees, else shows its list. `d`:
--- { items = what the window sells or banks, left = { { item, text }, ... } (Model.Dock), note = the line under its
--- name }. True when the board was drawn: the list needs nothing then.
function Board.DrawDock(place, result, d)
    local on = result ~= nil and Board.Wanted(place)
    Board.View(on, place)
    if not on then return false end
    local host = B.hosts[place]
    Board.Fill(result, { pad = ns.MailButton.GamepadUI(), bankAlt = ns.Config.BankAlt(), skipped = ns.Bags.BankAltSkipped(),
        busy = Board.Busy(), dock = d })
    W.FoldSync(host.frame)
    ns.Nav.Revalidate()
    S.refreshTooltip()
    return true
end

--- The big button is about to run, or to ask: nothing stays in hand or picked, and every board shows, so what goes is
--- seen going.
function Board.Ready()
    Board.Cancel(true)
    Board.Close(true)
    Board.Unselect(true)
    B.open = {}
end

--- A run in this window went one stack on (`stack`: the one that went, { itemID, link }): it flies to the board's
--- picture, and the lines beside the big button say how far the run is. No scan, no redraw.
function Board.RunMoved(place, stack)
    if B.place ~= place or not Board.Showing() then return end
    if stack then Board.Went(place, { stack }) end
    Board.Texts()
end

--- Does the controller drive the board in the vendor's window or the bank's (PadKey's "board" set)?
function Board.PadDocked()
    return Board.Docked() and Board.Showing() and ns.Nav.Root() == Board.Window()
end
