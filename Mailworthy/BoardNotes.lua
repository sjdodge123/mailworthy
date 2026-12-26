-- The line at the top of the Leather board (Board.lua): what waits for an answer, with its own buttons (operator,
-- 2026-12-26: "why is answer in the list the only option for the first aid question"). One notice at a time, what
-- can be answered first; "1/3 >" goes through the rest. With nothing waiting it says how the board is used.
--
-- The line is always there and always as tall, so an answer never moves the boards under the mouse. What a button
-- does is the list's own (MailBanners' S.Notices, MailSuggestions, MailIdeas); nothing here decides anything.
local _, ns = ...

local W, Model, Board = ns.Widgets, ns.BoardModel, ns.Board
local S, B = ns.MailWindow.shared, ns.Board.shared

local BUTTONS = 4        -- the most one notice has (a suggestion: While grouped, Bind, Not for them, Not now)
local HEIGHT = 34        -- two lines of its text
local METER = 56
local SETTLE = 0.4       -- seconds a new notice's buttons don't take a press: a double-click answered the next one
Board.NOTES_HEIGHT = HEIGHT

-- B.notices: S.Notices of the scan on screen. B.note: which of them shows. B.noteKey, B.noteAt: which one was
-- drawn last, and when it came up.
local slots, meter = {}, {}

local function now() return tonumber((GetTime and GetTime())) or 0 end

local function press(i)
    local note = B.notices and B.notices[B.note or 1]
    local spec = note and note.buttons[i]
    if not spec or ns.Mailer.Busy() or now() - (B.noteAt or -1) < SETTLE then return end
    Board.Light(nil)
    B.said, B.offer, B.rest = nil, nil, nil
    local key = B.noteKey
    spec.press()
    if ns.Nav.Current() == slots[i].button and B.noteKey ~= key then -- answered: not onto the next one's button
        if B.noteNext:IsVisible() then ns.Nav.Select(B.noteNext) else ns.Nav.Reset() end
    end
end

local function turn(by)
    local n = #(B.notices or {})
    if n == 0 then return end
    B.note = ((B.note or 1) - 1 + by) % n + 1
    Board.Draw()
end

--- At login (Board.Create).
function Board.CreateNotes()
    B.notice = W.Label(B.frame, "GameFontHighlightSmall")
    B.notice:SetJustifyH("LEFT")
    if B.notice.SetJustifyV then B.notice:SetJustifyV("MIDDLE") end
    if B.notice.SetMaxLines then B.notice:SetMaxLines(2) end
    for i = 1, BUTTONS do
        local b = W.AutoGrow(W.Button(B.frame, "", 50, function() press(i) end, "MailworthyBoardNote" .. i))
        W.Tip(b, nil, function()
            local spec = slots[i].spec
            local tip = spec and spec.tip
            return type(tip) == "function" and tip() or tip or ""
        end)
        b:HookScript("OnEnter", function() Board.Light(slots[i].spec and slots[i].spec.items) end)
        b:HookScript("OnLeave", function() Board.Light(nil) end)
        b:Hide()
        slots[i] = { button = b }
    end
    B.noteNext = W.AutoGrow(W.Button(B.frame, "", 48, function() turn(1) end, "MailworthyBoardNoteNext"))
    B.noteBack = W.PagerBack(B.frame, B.noteNext, "MailworthyBoardNoteBack", function() turn(-1) end)
    B.noteNext:Hide()
    for i, color in ipairs({ { 0.07, 0.05, 0.08, 0.9 }, { 0.71, 0.42, 0.82, 0.95 }, { 0.56, 0.9, 0.69, 0.85 } }) do
        meter[i] = B.frame:CreateTexture(nil, "ARTWORK", nil, i - 1)
        meter[i]:SetColorTexture(unpack(color))
        meter[i]:SetHeight(8)
        meter[i]:Hide()
    end
    -- The controller's highlight on a suggestion's button lights its items too.
    ns.Nav.OnSelect(function(button)
        local lit
        for _, slot in ipairs(slots) do
            if button and slot.button == button then lit = slot.spec and slot.spec.items end
        end
        Board.Light(lit)
    end)
end

--- Light the cards of these items (a suggestion is about them), or none.
function Board.Light(items)
    local links = {}
    for _, item in ipairs(items or {}) do if item.link then links[item.link] = true end end
    if not items and not B.lit then return end
    B.lit = items ~= nil or nil
    for _, list in ipairs({ B.cards, B.rows }) do
        for _, row in ipairs(list) do
            local on = row.item ~= nil and links[row.item.link] == true
            local fn = on and row.button.LockHighlight or row.button.UnlockHighlight
            if type(fn) == "function" then pcall(fn, row.button) end
        end
    end
end

--- What the line says with nothing waiting: how the board is used.
function Board.HelpText(pad)
    if pad then return "|cffaaaaaaPress an item to lock it, move it with Square, or press the left stick to open its board.|r" end
    return "|cffaaaaaaPress an item to lock it, drag it to move it, press an icon to open its board.|r"
end

--- The line, its top at `y`, in a window `width` wide.
function Board.DrawNotes(y, width)
    local list = B.ctx.busy and {} or B.notices or {}
    B.note = math.max(1, math.min(B.note or 1, #list))
    local note = list[B.note]
    local key = note and note.key or nil
    if key ~= B.noteKey then B.noteKey, B.noteAt = key, key and now() or nil end
    local right = -Model.MARGIN
    if #list > 1 then
        B.noteNext:SetText(string.format("%d/%d  >", B.note, #list))
        S.at(B.noteNext, right, y - 4, "TOPRIGHT")
        B.noteNext:Show()
        right = right - W.WidthOf(B.noteNext, 48) - 4
        if #list > 2 then right = right - 30 else B.noteBack:Hide() end
        right = right - 6
    else
        B.noteNext:Hide()
    end
    for i = BUTTONS, 1, -1 do
        local slot, spec = slots[i], note and note.buttons[i]
        slot.spec = spec
        if spec then
            slot.button:SetText(spec.text)
            W.SetToggled(slot.button, spec.on == true)
            S.at(slot.button, right, y - 4, "TOPRIGHT")
            slot.button:Show()
            right = right - W.WidthOf(slot.button, 50) - 4
        else
            slot.button:Hide()
        end
    end
    local text = note and ("|cffffd100!|r " .. (note.new and "|cff33ff99new|r " or "") .. note.text) or Board.HelpText(B.ctx.pad)
    B.notice:SetText((text:gsub("\n", " ")))
    S.at(B.notice, Model.MARGIN + 2, y)
    local room = width + right - Model.MARGIN - 10
    local m = note and note.meter
    for _, t in ipairs(meter) do t:Hide() end
    if m and m.total > 0 then -- what's owed: how much is paid back, and what this Send adds (as in the list)
        local textWidth = math.min(room - METER - 8, (W.LabelWidth(B.notice) or 0) + 4)
        local paid = math.floor(METER * m.paid / m.total)
        local more = math.min(METER - paid, math.floor(METER * m.share / m.total))
        room = math.max(1, textWidth)
        for i, w in ipairs({ METER, paid, more }) do
            S.at(meter[i], Model.MARGIN + 2 + room + 6 + (i == 3 and paid or 0), y - HEIGHT / 2 + 4)
            meter[i]:SetWidth(math.max(1, w))
            if w > 0 then meter[i]:Show() end
        end
    end
    B.notice:SetSize(math.max(1, room), HEIGHT - 4)
end
