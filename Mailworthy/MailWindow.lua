-- The Mailworthy window at the mailbox (media/ux-pass-prototype.png): who the mail
-- goes to, the bindings in force (only when there are any: a profession's materials
-- to a friend, with Skip once and Remove), what goes and why, what stays and why,
-- the total gain, and Send / Settings... One press of Send mails everything (Mailer).
-- The window grows and shrinks to the rows it shows (UI.Layout); the X, Escape and
-- the controller's Circle close it.
--
-- It opens by itself when the Send Mail tab shows (operator, 2026-11-08: "when you click send
-- mail mailworthy should open"; the tab watcher sees the tab, switch autoOpen). Opened on the
-- Inbox, Send is greyed out and says "Click Send Mail"; on Send Mail it is "Send to ...".
--
-- Mouse: click. Controller: Triangle at the mail window opens it, then the D-pad
-- moves Mailworthy's own highlight, Cross presses, Square moves a row's pick on, Circle closes
-- (PadKey "window" set, Nav). Every row is a button: pressing an item locks it (it stays in the
-- bags) or unlocks it, so the controller can change the list without a menu.
-- A row's tooltip (the mouse over it, or the controller's highlight on it) is the item's own plus
-- where it stands and what a press does ("Click to lock ...", "Press to unlock."; switch
-- tooltipLines). Everything it says is also on the row itself.
--
-- Return to sender (operator, 2026-11-08; Returns.lua): a toggle beside Settings..., on every
-- character. While it is on (lit green, like every toggle that is on), what other characters
-- mailed this one joins the Mailing list, to go back to them; pressed again, the list is back to
-- normal. On the bank alt the window works too ("bank alt view should still allow mail
-- automation"): its own share stays (it sells it), bindings and returns mail, and a Bank alt
-- summary... button opens the old summary (switch bankAltMail off: the button opens only the summary).
--
-- The window is split over several files (loaded in .toc order, all on this one ns.MailWindow
-- table; UX review A5):
--   MailWindow.lua      this file: the frame, Create, Layout, Refresh (one call per block), Show
--   MailTooltip.lua     the row tooltips (mouse and the controller's highlight), the pick's lines
--   MailRows.lua        the Mailing / Staying rows, their pick buttons (and Square), the pagers
--   MailRecipients.lua  "To:" and its lines, Skip once / Choose bank alt..., Return to sender
--   MailBanners.lua     the notices over the bindings: stale prices, pay back
--   MailSuggestions.lua the suggested bindings: crafters in the group, your own characters
--   MailBindings.lua    the bindings block (Skip once, Remove asks "Sure?")
--   MailTotals.lua      the total box: gain, fees, postage, the last run's receipt
--   MailSend.lua        Send / Stop and "what was previewed is what is sent" (UI.Changed); the Bags button
--   MailTabs.lua        the tab watcher: Inbox or Send Mail, opening by itself, re-reading
--   Board.lua           the Leather board (a beta, switch leatherBoard): this window's other face, one board for
--                       each place mail goes (BoardModel.lua lays it out, BoardCarry.lua moves items)
--
-- Created at login (never while a gamepad panel is open), parented to the
-- showing mail tab; nothing is written into Blizzard's frames or tables.
local _, ns = ...

local UI = {}
ns.MailWindow = UI

UI.MAIL_ROWS, UI.STAY_ROWS, UI.ROUTE_ROWS = 8, 5, 3
UI.TO_LINES = 2 -- recipient lines under "To:" (the last says "+N more" when there are more)
UI.stats = { padTips = 0 } -- /mw report: tooltips the controller's highlight showed

-- The window's state and widgets, shared by its files (not for other modules).
local S = {
    -- 640 wide (operator, 2026-11-30: "i dont like the ... collapsing labels. just make the window wider";
    -- 520 before): the rows' names, chips and switches, the owed line and the bindings have the room.
    WIDTH = 640, MAIL_ROW = 30, STAY_ROW = 20, ROUTE_ROW = 24,
    pages = { mail = 1, stay = 1 },
    mailRows = {}, stayRows = {}, routeRows = {}, toLines = {},
    -- frame, title, legend; result (the scan on screen); shownAlt (the bank alt the list on screen
    -- was drawn for: UI.Send compares against it); marked (a name on screen carries the Mailworthy
    -- mark: the footer says what it means); and each file's widgets.
}
UI.shared = S

local W = ns.Widgets

function S.money(c) return ns.Valuation.Money(c) end
function S.firstName(name) return tostring(name):match("^(%S+)") or tostring(name) end
--- What to call a player in a few words: the first name, or the whole one when another of this account's characters
--- here (this one, the bank alt) has the same first name, so it says which.
function S.called(name)
    local first, whole = S.firstName(name), ns.Util.NameKey(name)
    local others = { ns.PlayerName(), ns.Config.BankAlt() }
    for _, c in ipairs(ns.Characters.Mailable()) do others[#others + 1] = c.name end
    for _, other in pairs(others) do
        if S.firstName(other) == first and ns.Util.NameKey(other) ~= whole then return tostring(name) end
    end
    return first
end

-- `text` (default: the name) with the Mailworthy mark when `name` runs Mailworthy (Comms.Mark).
function S.withMark(name, text)
    local out, m = ns.Comms.Mark(name, text)
    S.marked = S.marked or m
    return out
end

function S.at(widget, x, y, point, to)
    widget:ClearAllPoints()
    widget:SetPoint(point or "TOPLEFT", to or S.frame, point or "TOPLEFT", x, y)
end

function UI.Frame() return S.frame end
function UI.Result() return S.result end
--- The footer (the Mailworthy mark's key, the controller legend), for specs.
function UI.Footer() return S.legend and S.legend:GetText() end
--- The texts at the top ("To:" and the recipient lines) and the fees / status line, for specs and the report.
function UI.Texts()
    local to = { S.toName and S.toName:GetText() }
    for _, line in ipairs(S.toLines) do
        if line.name:IsShown() then to[#to + 1] = line.name:GetText() .. " | " .. line.note:GetText() end
    end
    return { to = to, note = S.totalNote and S.totalNote:GetText(), total = S.totalLine and S.totalLine:GetText() }
end

function UI.Create()
    if S.frame then return S.frame end
    local send = rawget(_G, "SendMailFrame")
    local frame = W.Window("MailworthyMailWindow", S.WIDTH, 400, type(send) == "table" and send or nil)
    S.frame = frame
    S.title = W.Label(frame, "GameFontNormalLarge")
    S.title:SetPoint("TOPLEFT", 22, -18)
    -- Quick setup (SetupUI.lua; operator, 2026-11-29: "a quick setup button on the mail screen"): in the
    -- title bar, out of the way of Send.
    S.setupButton = W.Button(frame, "Setup", 64, function() ns.SetupUI.Toggle(frame) end, "MailworthyMailSetup")
    S.setupButton:SetPoint("TOPRIGHT", W.TitleRight(frame), -14) -- left of the window's "-" (Widgets.Fold)
    -- For the mouse: above every other button, as a D-pad stop it took the controller's top-left start
    -- and the top row's Up-to-Send shortcut (Codex review, 2026-11-29). The controller opens it from
    -- Settings > Bags and more > Quick setup..., or the first-time notice.
    ns.Nav.Skip(S.setupButton)
    W.Tip(S.setupButton, "Quick setup", function() return ns.SetupUI.TIP end)
    -- With the Leather board (Board.lua) the lists are one face of this window: their widgets go in a frame of
    -- their own that the board hides. Without it they are the window's, as they were.
    if ns.Features.On("leatherBoard") then
        S.body = CreateFrame("Frame", "MailworthyMailLists", frame)
        S.body:SetAllPoints(frame)
        S.body:Show()
        S.frame = S.body
    end
    S.CreateTo()
    S.CreateBanners()
    S.CreateBindingsHead()
    S.CreateToButtons()
    S.CreateBindingRows()
    S.CreateLists()
    S.CreateFlip()
    S.CreateTotals()
    S.CreateButtons()
    S.legend = W.Label(S.frame, "GameFontHighlightSmall")
    S.legend:SetJustifyH("RIGHT")
    S.frame = frame

    frame:SetScript("OnHide", function(self)
        if type(send) == "table" and self:GetParent() ~= send then self:SetParent(send) end
    end)
    -- The lock symbol shows only while this window is open (Border.Wanted): redraw it on both.
    local function glow()
        local ok, err = pcall(ns.Border.RefreshAll)
        if not ok then ns.Log.Caught("border", "refresh error: %s", tostring(err)) end
    end
    frame:HookScript("OnShow", glow)
    frame:HookScript("OnHide", glow)
    frame:HookScript("OnHide", S.hideTooltip)
    ns.Nav.Attach(frame)
    -- Folded (Widgets.Fold): "Mailworthy · 20 items · 4 mails · to Rok +3". It opens by itself, so a fold is
    -- remembered (pick 3A); no fold while a Send is going (Stop stays on screen); opened again on the tab
    -- that shows, on the page it was on.
    W.FoldOptions(frame, { title = function() return "Mailworthy" end, summary = UI.FoldText, busy = ns.Mailer.Busy,
        remember = true, log = "mail window", show = function() UI.Show(UI.OnInbox() and "inbox" or "send", true) end,
        closed = function() S.FlipClosed() end,
        -- With a controller, Triangle on the mail window opens it again (PadKey "mail" set).
        padBack = function()
            local mail = rawget(_G, "MailFrame")
            return type(mail) == "table" and mail:IsShown() == true and ns.Features.On("padTriangle")
        end })
    ns.Nav.OnSelect(S.OnNavSelect)
    -- The controller's shortcut to Send: Up from the top row lands on it (operator, 2026-11-09:
    -- "B: Up jumps"), and Down from the bottom row goes back to the top.
    -- Only from the window's own top and bottom rows (Nav.AtEdge): a button in the middle with
    -- nothing straight above it stays where it is, so a stray Up never lands on Send or Stop.
    ns.Nav.SetWrap(frame, function(dir)
        if not ns.Nav.AtEdge(dir) then return nil end
        local button = ns.Board.Showing() and ns.Board.SendButton() or S.sendButton
        if dir == "up" and button:IsShown() and button:IsEnabled() then return button end
        if dir == "down" then return true end
        return nil
    end)
    if S.body then
        -- The lists are hidden with their own frame too, so what a closed window clears is asked of the window.
        frame:HookScript("OnHide", function() if not W.Folded(frame) then S.FlipClosed() end end)
        ns.Board.Create(frame)
    end
    ns.Log.Add("ui", "mail window created%s", type(send) == "table" and " under SendMailFrame" or "")
    return frame
end

--- Place everything top to bottom for the rows that show; returns the window height.
--- `n` = { routes = , mail = , stay = } shown row counts; `n.stale`, `n.owed` = that notice
--- shows; `n.flip` = the saved Here | Alt line (MailFlip);
--- `n.suggest` = the suggestions block (MailSuggestions); `n.to` = recipient lines under
--- "To:" (more than one recipient); `n.toRows` = extra rows the folded last line wraps onto
--- (UI.MoreRecipientsText).
function UI.Layout(n)
    local at = S.at
    local y = -76
    for i, line in ipairs(S.toLines) do
        if i <= (n.to or 0) then
            at(line.name, 50, y + 4)
            at(line.note, -26, y + 2, "TOPRIGHT")
            -- What the name leaves, so a long note ("Tailoring materials, Leatherworking materials, ...")
            -- never runs back over it.
            line.note:SetWidth(math.max(1, S.WIDTH - 50 - 26 - 12 - (W.LabelWidth(line.name) or 200)))
            y = y - 20
        end
    end
    y = y - 14 * (n.toRows or 0)
    if (n.to or 0) > 0 then y = y - 6 end
    y = S.LayoutBanners(y, n)
    if n.routes > 0 then
        at(S.routesHead, 24, y)
        at(S.friendsButton, -24, y + 4, "TOPRIGHT")
        at(S.guildButton, -24 - W.WidthOf(S.friendsButton, 110) - 6, y + 4, "TOPRIGHT")
        y = y - 22
        for i, row in ipairs(S.routeRows) do
            if i <= n.routes then
                at(row.text, 28, y - 5)
                at(row.skip, -106, y, "TOPRIGHT")
                at(row.remove, -24, y, "TOPRIGHT")
                y = y - S.ROUTE_ROW
            end
        end
        y = y - 10
    end

    at(S.mailHead, 22, y)
    at(S.mailHint, 90, y - 2)
    at(S.mailCount, -24, y - 2, "TOPRIGHT")
    at(S.mailPage, -150, y + 4, "TOPRIGHT")
    y = y - 18
    for i, row in ipairs(S.mailRows) do
        row.button:SetPoint("TOP", S.frame, "TOP", 0, y - (i - 1) * S.MAIL_ROW)
    end
    if n.mail == 0 then
        at(S.mailEmpty, 28, y - 4)
        y = y - 22
    end
    y = y - n.mail * S.MAIL_ROW - 8

    if n.stay > 0 then
        at(S.stayHead, 22, y)
        at(S.stayCount, -24, y - 2, "TOPRIGHT")
        at(S.stayPage, -150, y + 4, "TOPRIGHT")
        y = y - 18
        for i, row in ipairs(S.stayRows) do
            row.button:SetPoint("TOP", S.frame, "TOP", 0, y - (i - 1) * S.STAY_ROW)
        end
        y = y - n.stay * S.STAY_ROW - 8
    end
    y = S.LayoutFlip(y, n) -- a row's Here | Alt was saved: what, the whole profession, Undo

    at(S.totalLine, 24, y - 2)
    local extra = S.TotalExtra() -- the total on two lines: the note and the buttons move down with it
    at(S.totalNote, 24, y - 24 - extra)
    y = y - 50 - extra
    at(S.sendButton, 24, y) -- from 24 to 616: the margins the rest of the window keeps
    at(S.settingsButton, 268, y)
    at(S.returnButton, 386, y)
    ns.Board.PlaceSwitch(y, n.pad)
    at(S.bagsButton, 550, y) -- last on the row: hidden (the controller UI, its switch off), it leaves no gap
    if (n.legend or 0) > 0 then -- the footer under the buttons (Return to sender sits where it was)
        at(S.legend, -24, y - 28, "TOPRIGHT")
        y = y - 14 * n.legend - 10
    end
    return -(y - 22) + 18
end

--- The footer under the buttons: a newer Mailworthy, the Mailworthy mark's key, the controller
--- legend (with "Square pick" while a row has a pick); returns how many lines it takes.
local function fillFooter(ctx)
    local footer = W.Footer(ctx.pad, S.marked, "\n", W.CanFold(S.frame))
    local notice = ns.Version.Text() -- a newer Mailworthy is out
    if ctx.pad and not ctx.busy and ns.Features.On("padPick") and S.AnyPick() then
        footer = footer .. "    " .. ns.Gamepad.Glyph(ns.Gamepad.FACE_LEFT) .. " pick"
    end
    if notice then footer = footer ~= "" and (notice .. "\n" .. footer) or notice end
    S.legend:SetText(footer)
    return (S.marked and 1 or 0) + (ctx.pad and 1 or 0) + (notice and 1 or 0)
end

--- Re-scan the bags (unless only paging) and redraw.
function UI.Refresh(keepScan)
    if not S.frame then return end
    if not keepScan or not S.result then
        if not ns.Mailer.Busy() then S.result = ns.Board.Timed(ns.Bags.Evaluate) end
    end
    local result = S.result
    if not result then return end
    local ctx = {
        pad = ns.MailButton.GamepadUI(),
        bankAlt = ns.Config.BankAlt(),
        isBankAlt = ns.Config.IsBankAltHere(),
        skipped = ns.Bags.BankAltSkipped(),
        busy = ns.Mailer.Busy(),
    }
    S.title:SetText("Mailworthy  " .. (ctx.pad and ns.Gamepad.Glyph(ns.Gamepad.FACE_TOP) or ""))
    S.shownAlt = ctx.bankAlt
    S.marked = false
    local shown = S.FillTo(result, ctx) -- { to = , toRows = }
    S.FillBanners(result, ctx, shown) -- stale, owed, suggestions
    shown.routes = S.FillBindings()
    shown.mail, shown.stay = S.FillLists(result, ctx)
    shown.flip = S.FillFlip(ctx)
    local need = S.FillTotals(result, ctx)
    S.FillSend(result, ctx, need)
    S.FillReturn(result, ctx)
    S.FillBags(ctx)
    local board = ns.Board.Wanted("mail")
    ns.Board.View(board, "mail")
    if board then
        ns.Board.Fill(result, ctx, shown) -- the same scan, total and Send as boards (Board.lua)
    else
        shown.legend = fillFooter(ctx)
        shown.pad = ctx.pad
        S.frame:SetWidth(S.WIDTH)
        S.frame:SetHeight(UI.Layout(shown))
    end
    W.FoldSync(S.frame)
    ns.Nav.Revalidate()
    S.refreshTooltip()
end

--- Pure: a folded mail window's line: "20 items · 4 mails · to Rok +3". `send`: UI.SendText's "Send to ...".
function UI.FoldLine(items, mails, send)
    if (items or 0) == 0 then return "nothing to mail" end
    local to = tostring(send or ""):match("^Send (to .+)$")
    return string.format("%d item%s · %d mail%s%s", items, items == 1 and "" or "s", mails, mails == 1 and "" or "s",
        to and (" · " .. to) or "")
end

--- The folded window's line, from the bags as they are now (the window isn't on screen: nothing is sent
--- from here; opening it scans again).
function UI.FoldText()
    if ns.Mailer.Busy() then return "sending" end
    local result = ns.Bags.Evaluate()
    return UI.FoldLine(#result.mail, result.totals.mails, UI.SendText(result.totals.recipients, ns.Config.BankAlt(),
        ns.Config.IsBankAltHere(), ns.Bags.BankAltSkipped()))
end

--- Beside the mail window, as a child of the showing tab; away from a mailbox, centred. `keep`: on the pages
--- it was on (a folded window opened again). `auto`: it opened by itself: left folded before (pick 3A:
--- Widgets.FoldRemembered), it comes up folded.
function UI.Show(tab, keep, auto)
    if not S.frame then UI.Create() end
    local frame = S.frame
    local send, inbox, mail = rawget(_G, "SendMailFrame"), rawget(_G, "InboxFrame"), rawget(_G, "MailFrame")
    local parent = (tab == "inbox") and inbox or send
    frame:ClearAllPoints()
    if type(parent) == "table" and type(mail) == "table" then
        if frame:GetParent() ~= parent then frame:SetParent(parent) end
        frame:SetPoint("TOPLEFT", mail, "TOPRIGHT", 8, 0)
    else
        frame:SetParent(UIParent)
        frame:SetPoint("CENTER")
    end
    if not keep then S.pages.mail, S.pages.stay = 1, 1 end
    UI.Refresh()
    if auto and W.FoldRemembered(frame) then
        W.ShowFolded(frame)
        return
    end
    frame:Show()
    ns.Log.Add("ui", "mail window shown (%s tab): %d to mail, %d staying", tostring(tab), #S.result.mail, #S.result.keep)
    -- With a controller, the Suggested bindings window that waited at login opens beside this one (Suggest.lua).
    ns.Suggest.MailboxOpened(frame)
end

function UI.Toggle(tab)
    -- IsVisible, not IsShown: opened on one tab and hidden with it, the window keeps its shown
    -- flag, and a press on the other tab's button must show it there, not "hide" it.
    if S.frame and W.Folded(S.frame) then
        W.Unfold(S.frame, "the Mailworthy button") -- folded: the button, or Triangle, opens it as it was
    elseif S.frame and S.frame:IsVisible() then
        S.frame:Hide()
    else
        UI.Show(tab)
    end
end

local function refreshIfShown()
    if S.frame and S.frame:IsShown() then UI.Refresh() end
end
UI.RefreshIfShown = refreshIfShown

-- Redraw what shows from the scan on screen (no new scan, so the list the player sees doesn't
-- change under them).
local function redrawIfShown()
    if S.frame and S.frame:IsShown() and not ns.Mailer.Busy() then UI.Refresh(true) end
end

ns.On("PLAYER_LOGIN", function()
    UI.Create()
    if ns.Features.On("tooltipLines") then UI.InstallTooltip() end
    if ns.Board.Available() then UI.InstallCompare() end
    ns.Locks.OnChanged(refreshIfShown)
    ns.Pins.OnChanged(refreshIfShown)
    ns.BankWhere.OnChanged(refreshIfShown)
    -- While sending, redraw the status only; once it's done or stopped, re-scan: the bag
    -- update for the sent items may have come mid-send, when it was skipped (v0.4.0).
    ns.Mailer.OnChanged(function()
        if S.frame and S.frame:IsShown() then UI.Refresh(ns.Mailer.Busy()) end
        local ok, err = pcall(S.PrintReceipt)
        if not ok then ns.Log.Caught("ui", "receipt error: %s", tostring(err)) end
    end)
    local settings = ns.SettingsUI.Frame()
    if settings then settings:HookScript("OnHide", refreshIfShown) end
    local friends = ns.RoutesUI.Frame()
    if friends then friends:HookScript("OnHide", refreshIfShown) end
end)
-- A new Mailworthy user can be a name on screen (Comms.Mark).
ns.Comms.OnMarksChanged(redrawIfShown)
-- What is owed changed (Mark paid or Part paid in the ledger window, which is where they live now): the
-- owed line follows at once (Codex review, 2026-11-29: it kept the old debt until the next bag update).
ns.Ledger.OnChanged(redrawIfShown)
-- A newer Mailworthy heard of: its line in the footer.
ns.Version.OnChanged(redrawIfShown)
ns.On("BAG_UPDATE_DELAYED", function()
    if not ns.Mailer.Busy() then refreshIfShown() end
end)
-- Money came or went: the postage check follows (from the scan on screen).
ns.On("PLAYER_MONEY", redrawIfShown)
