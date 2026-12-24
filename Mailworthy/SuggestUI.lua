-- The Suggested bindings window (operator, 2026-12-06: "For every alt i have when i log in, i want to suggest
-- mailworthy bindings next login. so that my mail can automatically go to the right alt based on their
-- profession"; media/alt-bindings-prototype.html, picks 1A, 2A, 3A, 4A, 5A, 6A): this account's other
-- characters here and their crafting professions (Routes.AltCrafters), one row each:
--   Bind            an ordinary binding for all your characters (Routes.Add: the one Quick setup's Bind and the
--                   mailbox suggestion's Bind make). It turns to a lit "Bound"; pressed again it takes back a
--                   binding made in this window since it opened (one made elsewhere is Mail routing's).
--   Not for <name>  never suggest that character for that profession again (Routes.DismissOffer, the mailbox
--                   suggestion's store). The row stays, lit, until the window closes: a second press takes it back.
--   Bind all (N)    every row still open; alts that share a profession are all bound (Routes.Order shares out).
--   Mail routing... the bindings themselves (cap, scope, Remove).
--   Not now / Done  closes it.
-- It opens by itself a few seconds after a login that has a pair not shown before (Suggest.LoginCheck; with
-- the controller UI on, with the Mailworthy window at the next mailbox: Suggest.MailboxOpened), and from Mail
-- routing's Suggested (N)... button. Nothing is bound without a press and nothing here mails: at the mailbox a
-- binding's rows read "to <name>" with a "To:" line before Send, like any binding's. No press changes a
-- binding while a mail run is going.
-- Our own window (Widgets.ListWindow, created at login): every control is a button, the D-pad reaches them
-- (Nav, PadKey "settings" set), it folds like the others.
local _, ns = ...

local UI = {}
ns.SuggestUI = UI

UI.ROWS = 5
UI.TITLE = "Suggested bindings"
local WIDTH, ROW, TOP = 540, 28, -92
local MAX_WIDTH = 820 -- a line that needs more than this is cut on one line, whole in the row's tooltips
local BIND_WIDTH, NOT_WIDTH = 72, 110

local W = ns.Widgets
local win, hint, bindAll, routingButton
local boundHere = {}    -- Routes key -> the binding as made in this window since it opened (scope, cap, gear, at)
local openedBy          -- "login", "mailbox" or "button": what showed the window last
local declinedHere = {} -- Routes key -> the row: "Not for" pressed here since it opened
local fresh = {}        -- Routes key -> true: not looked at before this opening (tagged "new")
local note              -- what the last press did, or why it did nothing

function UI.Frame() return win and win.frame end
--- The rows as listed (every page), for specs.
function UI.List() return win and win.entries or {} end
function UI.Hint() return hint and hint:GetText() end
--- A row's line as drawn (nil when the row is hidden), for specs.
function UI.RowLine(i)
    local row = win and win.rows[i]
    return row and row.text:IsShown() and row.text:GetText() or nil
end

--- A row's label, for specs.
function UI.RowLabel(i) return win and win.rows[i] and win.rows[i].text end

local function firstName(name) return tostring(name):match("^(%S+)") or tostring(name) end

--- Pure: a row's line: "Sadie Ember  Enchanting (skill 140)  new".
function UI.RowText(s, isNew)
    return string.format("|cffffd100%s|r  %s%s%s", tostring(s.name), tostring(s.professionName),
        s.skill and string.format(" |cffaaaaaa(skill %d)|r", s.skill) or "", isNew and "  |cff33ff99new|r" or "")
end

--- Pure: a row's line without colours, for the row's tooltips (the whole of it, when the line is cut).
function UI.RowTitle(s)
    if not s then return "" end
    return string.format("%s: %s%s", tostring(s.name), tostring(s.professionName),
        s.skill and string.format(" (skill %d)", s.skill) or "")
end

--- Pure: Mail routing's button: "Suggested (2)...".
function UI.ButtonText(n) return string.format("Suggested (%d)...", n or 0) end

--- Pure: what a row's Bind button explains.
function UI.BindTip(s, boundInWindow)
    if not s then return "" end
    if s.bound then
        return string.format("Bound: your %s materials go to %s. ", s.professionName, s.name)
            .. (boundInWindow and "Press to take it back." or "Change or remove it in Mail routing.")
    end
    return string.format("Mail your %s materials to %s from all your characters, instead of the bank alt. "
        .. "On %s they stay.", s.professionName, s.name, firstName(s.name))
end

-- What this window remembers it did is checked against what is saved now (Codex review, 2026-12-06): a
-- binding made here and then removed, or changed in Mail routing (its cap, scope or Gear switch), is no
-- longer this window's to take back, even when one with the same key exists again; a "Not for" taken back
-- elsewhere is no longer declined. Run at every change of a binding, shown or folded, and before every list.
local function prune()
    for key, made in pairs(boundHere) do
        local r = ns.Routes.Get(key)
        if not r or r.scope ~= made.scope or r.cap ~= made.cap or r.gear ~= made.gear or r.at ~= made.at then
            boundHere[key] = nil
        end
    end
    for key, s in pairs(declinedHere) do
        if not ns.Routes.OfferDismissed(s.name, s.profession) then declinedHere[key] = nil end
    end
end

--- The rows: what is still suggested, what was bound here, what was declined here; by name, then profession.
local function rows()
    prune()
    local list, have = {}, {}
    for _, s in ipairs(ns.Suggest.Alts()) do
        if not s.bound or boundHere[s.key] then
            list[#list + 1] = s
            have[s.key] = true
        end
    end
    for key, s in pairs(declinedHere) do
        if not have[key] then list[#list + 1] = s end
    end
    table.sort(list, function(a, b)
        if a.name ~= b.name then return a.name < b.name end
        return a.professionName < b.professionName
    end)
    return list
end

--- The rows Bind all would bind right now.
function UI.ToBind()
    local open = {}
    for _, s in ipairs(rows()) do
        if not s.bound and not s.declined then open[#open + 1] = s end
    end
    return open
end

-- A binding changed here: the other windows that show bindings follow (the mail window's list first).
local function changed()
    UI.Refresh()
    if ns.MailWindow then ns.MailWindow.RefreshIfShown() end
    if ns.RoutesUI then ns.RoutesUI.RefreshIfShown() end
    if ns.SetupUI then ns.SetupUI.RefreshIfShown() end
end

local function busy()
    if not ns.Mailer.Busy() then return false end
    note = "Sending: bindings can't change until it's done."
    UI.Refresh()
    return true
end

-- The row's entry as it is now (Codex review, 2026-12-06: "Not for" pressed in the mailbox block left the
-- row on screen here, and its Bind saved the pair just declined): nil when it is no longer listed.
local function current(row)
    local key = row.entry and row.entry.key
    if not key then return nil end
    for _, s in ipairs(rows()) do
        if s.key == key then return s end
    end
    return nil
end

local function bind(s)
    local route, why = ns.Routes.Add(s.name, s.profession)
    if route then
        boundHere[s.key] = { scope = route.scope, cap = route.cap, gear = route.gear, at = route.at }
        ns.Log.Add("ui", "suggested bindings: bound %s to %s", tostring(s.professionName), tostring(s.name))
        return true
    end
    note = string.format("Not bound: %s to %s (%s).", tostring(s.professionName), tostring(s.name), tostring(why))
    return false
end

local function pressBind(row)
    if not row.entry or busy() then return end
    local s = current(row)
    if not s or s.declined then return UI.Refresh() end
    note = nil
    ns.lastCommand = "Mailworthy suggested bindings Bind"
    if not s.bound then
        if bind(s) then note = string.format("Bound: %s to %s, from all your characters.", s.professionName, s.name) end
    elseif boundHere[s.key] then
        ns.Routes.Remove(s.key)
        boundHere[s.key] = nil
        note = string.format("Taken back: %s to %s.", s.professionName, s.name)
    end
    changed()
end

local function pressNot(row)
    if not row.entry or busy() then return end
    local s = current(row)
    if not s or s.bound then return UI.Refresh() end
    note = nil
    if s.declined then
        ns.Routes.RestoreOffer(s.name, s.profession)
        declinedHere[s.key] = nil
    else
        ns.Routes.DismissOffer(s.name, s.profession)
        local kept = {}
        for k, v in pairs(s) do kept[k] = v end
        kept.declined = true
        declinedHere[s.key] = kept
        ns.Log.Add("ui", "suggested bindings: not for %s (%s)", tostring(s.name), tostring(s.professionName))
    end
    changed()
end

local function pressAll()
    if busy() then return end
    note = nil
    ns.lastCommand = "Mailworthy suggested bindings Bind all"
    local done = 0
    for _, s in ipairs(UI.ToBind()) do
        if bind(s) then done = done + 1 else break end
    end
    if done > 0 and not note then
        note = string.format("Bound %d: check them under Mail routing.", done)
    end
    changed()
end

function UI.Create()
    if win then return win.frame end
    win = W.ListWindow({
        name = "MailworthySuggestFrame", width = WIDTH, title = UI.TITLE, log = "suggested bindings window",
        summary = function() return string.format("%d to bind", #ns.Suggest.Open(ns.Suggest.Alts())) end,
        sub = "Your other characters here could take your materials. A binding mails a profession's materials "
            .. "to them from all your characters, instead of the bank alt.",
        rows = UI.ROWS, rowHeight = ROW, top = TOP,
        emptyText = "Nothing to suggest: none of your other characters here has a crafting profession "
            .. "that isn't bound already.",
        pagerName = "MailworthySuggestPage", doneName = "MailworthySuggestDone",
        makeRow = function(w, i)
            local row = {}
            row.text = W.Label(w.frame, "GameFontHighlight")
            row.text:SetJustifyH("LEFT")
            if type(row.text.SetWordWrap) == "function" then pcall(row.text.SetWordWrap, row.text, false) end
            row.bind = W.Button(w.frame, "Bind", BIND_WIDTH, function() pressBind(row) end, "MailworthySuggestBind" .. i)
            W.Tip(row.bind, function() return UI.RowTitle(row.entry) end,
                function() return UI.BindTip(row.entry, row.entry and boundHere[row.entry.key] ~= nil) end)
            -- "Not for <name>" names a player: it grows with the name, and the line takes what is left.
            row.notFor = W.AutoGrow(W.Button(w.frame, "Not for them", NOT_WIDTH, function() pressNot(row) end,
                "MailworthySuggestNot" .. i), NOT_WIDTH)
            W.Tip(row.notFor, function() return UI.RowTitle(row.entry) end, function()
                local s = row.entry
                if not s then return "" end
                if s.declined then
                    return string.format("%s isn't suggested for %s any more. Press to take that back.", s.name, s.professionName)
                end
                return string.format("Never suggest %s for %s again.", s.name, s.professionName)
            end)
            row.widgets = { row.text } -- the buttons show by the row's state (fillRow); `before` hides them
            row.bind:Hide()
            row.notFor:Hide()
            return row
        end,
        before = function(w)
            for _, row in ipairs(w.rows or {}) do
                row.bind:Hide()
                row.notFor:Hide()
            end
        end,
        list = rows,
        fillRow = function(row, s, y)
            -- The buttons from the right edge, each at the width it took; the line gets the rest (`below`
            -- sets it, once the window's width is known).
            local right = 24
            if not s.bound then
                row.notFor:SetText("Not for " .. firstName(s.name))
                W.SetToggled(row.notFor, s.declined == true)
                win.at(row.notFor, -right, y, "TOPRIGHT")
                row.notFor:Show()
                right = right + W.WidthOf(row.notFor, NOT_WIDTH) + 6
            end
            if not s.declined then
                row.bind:SetText(s.bound and "Bound" or "Bind")
                W.SetToggled(row.bind, s.bound == true)
                win.at(row.bind, -right, y, "TOPRIGHT")
                row.bind:Show()
                right = right + BIND_WIDTH + 6
            end
            row.text:SetText(UI.RowText(s, fresh[s.key] == true and not s.bound and not s.declined))
            win.at(row.text, 28, y - 5)
            row.right = right + 4
            row.need = 28 + (W.LabelWidth(row.text) or 0) + row.right
        end,
        below = function(w, y)
            -- A line that doesn't fit makes the window wider before it is cut (AGENTS.md "Windows and labels";
            -- Codex review, 2026-12-06: a wide font, or a long name growing "Not for <name>", cut the skill off
            -- the line). Past MAX_WIDTH it is cut on one line; the row's tooltips carry all of it (UI.RowTitle).
            local width = WIDTH
            for _, row in ipairs(w.rows) do
                if row.entry and row.need and row.need > width then width = row.need end
            end
            width = math.min(MAX_WIDTH, math.ceil(width))
            w.frame:SetWidth(width)
            w.width = width
            for _, row in ipairs(w.rows) do
                if row.entry then row.text:SetWidth(math.max(60, width - 28 - (row.right or 24))) end
            end
            hint:SetWidth(width - 56)
            if w.sub then w.sub:SetWidth(width - 56) end
            w.empty:SetWidth(width - 56)
            local toBind = UI.ToBind()
            hint:SetText(note or "A binding is for all your characters: its cap, its scope and Remove are under Mail routing.")
            w.at(hint, 28, y - 6)
            local bottom = W.Under(hint, y - 6, 24, 10)
            local x = 24
            if #toBind > 1 then
                bindAll:SetText(string.format("Bind all (%d)", #toBind))
                w.at(bindAll, x, bottom)
                bindAll:Show()
                x = x + W.WidthOf(bindAll, 110) + 8
            else
                bindAll:Hide()
            end
            w.at(routingButton, x, bottom)
            w.done:SetText(#toBind > 0 and "Not now" or "Done")
            return bottom
        end,
    })
    hint = W.Label(win.frame, "GameFontHighlightSmall")
    hint:SetWidth(WIDTH - 56)
    hint:SetJustifyH("LEFT")
    bindAll = W.AutoGrow(W.Button(win.frame, "Bind all", 110, pressAll, "MailworthySuggestAll"), 110)
    W.Tip(bindAll, nil, "Bind every row still open. Characters who share a profession: the highest skill gets each "
        .. "material until it is done with it, then the next.")
    bindAll:Hide()
    routingButton = W.Button(win.frame, "Mail routing...", 120, function() ns.RoutesUI.Show(win.frame) end,
        "MailworthySuggestRouting")
    W.Tip(routingButton, nil, "Your bindings: each one's cap, its scope and Remove.")
    return win.frame
end

function UI.Refresh()
    if win then win.Refresh() end
end

function UI.RefreshIfShown()
    if win then win.RefreshIfShown() end
end

--- `opener`: the Mailworthy window whose button opened it (placed beside it), or nil (centred: at login).
--- `how`: "login", "mailbox" or "button" (the log). Opening it is looking at its rows (Suggest.MarkSeen):
--- they open nothing by themselves again. A folded window opens as it was: its page, what was bound and
--- declined in it (Codex review, 2026-12-06: the rows kept for a second press went with a fold).
function UI.Show(opener, how)
    if not win then UI.Create() end
    local folded = W.Folded(win.frame)
    win.Show(opener, function(wasShown)
        if wasShown or folded then return end
        openedBy = how or "button"
        win.pager.page, boundHere, declinedHere, fresh, note = 1, {}, {}, {}, nil
        local open = ns.Suggest.Open(ns.Suggest.Alts())
        for _, s in ipairs(open) do
            if not ns.Suggest.Seen(s) then fresh[s.key] = true end
        end
        ns.Suggest.MarkSeen(open)
        ns.Log.Add("suggest", "suggested bindings window opened (%s): %d open", tostring(how or "button"), #open)
    end)
end

--- What showed the window last ("login", "mailbox", "button"), for specs.
function UI.OpenedBy() return openedBy end

-- The window that came up beside the Mailworthy window (the controller's path) goes with the mailbox, folded
-- or not (Codex review, 2026-12-06: left open, it kept the D-pad in the open world, which waiting for the
-- mailbox was there to avoid). Its rows were looked at; what is left is under Mail routing > Suggested (N)....
-- One opened at login or by a button stays, like Settings and Mail routing do.
ns.On("MAIL_CLOSED", function()
    if win and openedBy == "mailbox" then
        W.Close(win.frame)
        openedBy = nil
    end
end)

ns.On("PLAYER_LOGIN", function()
    UI.Create()
    -- A binding made or removed in another window, a new bank alt: the rows follow, and what this window
    -- remembers it did is checked again, shown or folded. A send that ended: the "can't change" line goes at once.
    ns.Bags.OnInputsChanged(function()
        prune()
        UI.RefreshIfShown()
    end)
    ns.Mailer.OnChanged(function()
        if note and not ns.Mailer.Busy() and win and win.frame:IsShown() then
            note = nil
            UI.Refresh()
        end
    end)
end)
