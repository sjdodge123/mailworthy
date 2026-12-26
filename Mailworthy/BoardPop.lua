-- The Leather board's one small panel over the boards (Board.lua): what a player gets, behind the cog on their
-- board (each binding with Skip and Remove, the guild rules' switch), and what this character makes that a player
-- it owes could use, behind Ideas on the line at the top. Nothing here is new: every button does what the same one
-- in the list does (MailBindings.lua, MailIdeas.lua), on the screen where the player is.
--
-- Made once, at login. While it shows, the D-pad stays in it; a press beside it, Circle or its board going away
-- closes it.
local _, ns = ...

local UI, W, Model, Board = ns.MailWindow, ns.Widgets, ns.BoardModel, ns.Board
local S, B = UI.shared, ns.Board.shared

local ROWS, FEET = 6, 3
local WIDTH, LINE = 400, 26
local pop, shade
local rows, feet = {}, {}
-- B.pop: { kind = "who" | "ideas", key = the board's, from = the button that opened it }

-- What it says ----------------------------------------------------------------------------

local function boardByKey(key)
    for _, b in ipairs(B.model and B.model.boards or {}) do if b.key == key then return b end end
    return nil
end

--- What a board's player gets: a line for each binding, then what no binding is behind (a food, a spare bag, what
--- was moved there).
local function whoPop(board)
    local out = { title = "What " .. (board.none and "a bank alt" or tostring(board.name)) .. " gets", rows = {}, feet = {} }
    local mine, guild = {}, false
    for _, key in ipairs(board.routes) do mine[key] = true end
    local bindings = {}
    for _, r in ipairs(ns.Routes.List()) do
        if mine[r.key] then bindings[#bindings + 1] = r end
    end
    local said = {}
    for _, r in ipairs(bindings) do
        local off, what = ns.Routes.Skipped(r.key), ns.Routes.What(r)
        guild, said[what:lower()] = guild or r.scope == "guild", true
        local skill = ns.Routes.Skill(r)
        out.rows[#out.rows + 1] = {
            text = (off and "|cff888888" or "") .. what .. (skill and string.format(" (skill %d)", skill) or "")
                .. (r.scope == "guild" and ", a guild rule" or ns.Routes.TEMP[r.scope] and (", " .. ns.Routes.TEMP[r.scope]) or "")
                .. (off and ", skipped|r" or ""),
            act = #bindings > 1 and { text = off and "Undo skip" or "Skip", on = off, press = function()
                if off then ns.Routes.Unskip(r.key) else ns.Routes.SkipOnce(r.key) end
            end } or nil,
            remove = r.scope ~= "guild" and function() ns.Routes.Remove(r.key) end or nil,
        }
    end
    local each = B.result.totals.byRecipient and B.result.totals.byRecipient[board.bank and "" or board.name]
    for _, what in ipairs(each and each.what or {}) do
        if not said[what:lower()] then out.rows[#out.rows + 1] = { text = what } end
    end
    if each and each.once then out.rows[#out.rows + 1] = { text = "What you moved there, this visit" } end
    if ns.OneItem then
        for _, rule in ipairs(ns.OneItem.For(board.bank and ns.OneItem.SELL or board.name)) do
            out.rows[#out.rows + 1] = { text = rule.text, remove = function() ns.OneItem.Remove(rule.itemID) end }
        end
    end
    if board.owner then
        out.rows[#out.rows + 1] = { text = "Back what they stored here, with Send back",
            act = { text = ns.Held.SendingBack() and "Send back: on" or "Send back", on = ns.Held.SendingBack(),
                press = function() UI.ToggleSendBack() end } }
    end
    if #out.rows == 0 then
        out.rows[1] = { text = board.bank and "What's worth selling, and what waits for a price." or "Nothing by itself." }
    end
    if board.bank or #board.routes > 0 then
        out.feet[#out.feet + 1] = { text = board.skipping and "Undo skip" or #bindings > 1 and "Skip all once" or "Skip once",
            on = board.skipping, press = function() Board.Skip(board) end }
    end
    if guild then
        out.feet[#out.feet + 1] = { text = "Guild rules: on", on = true, press = function()
            if ns.Guild.SetUse(false) then
                ns.Moves.Did("Guild rules are off.", function() ns.Guild.SetUse(true) end)
                ns.Bags.InputsChanged("guild")
            end
        end }
    end
    out.feet[#out.feet + 1] = board.bank
        and { text = "Settings...", away = true, press = function() ns.SettingsUI.Show(S.frame, "pick") end }
        or { text = "Mail routing...", away = true, press = function() ns.RoutesUI.Show(S.frame) end }
    if S.withMark(board.name, "") ~= "" and not board.none then out.note = ns.Comms.MARK_KEY end
    return out
end

--- The payback ideas for the player owed (MailIdeas): each with what it needs, a way to send one that is made, and
--- "Not for <name>".
local function ideasPop()
    local ideas, name = UI.Ideas()
    if not name or #ideas == 0 then return nil end
    local first = S.called(name)
    local out = { title = "What you make that " .. first .. " could use", rows = {}, feet = {} }
    for _, idea in ipairs(ideas) do
        local have
        for _, list in ipairs({ B.result.keep, B.result.mail }) do
            for _, item in ipairs(list) do
                if item.itemID == idea.itemID and not ns.Valuation.HardKeep(item.result) and item.result.to ~= name then have = item end
            end
        end
        out.rows[#out.rows + 1] = {
            text = UI.IdeaText(idea), tall = true,
            act = { text = "Not for " .. first, press = function() ns.Paybacks.Decline(name, idea.itemID) end },
            give = have and { text = "Send it once", press = function()
                Board.Close()
                Board.MoveTo(have, { kind = ns.Moves.PERSON, to = name })
            end } or nil,
        }
    end
    return out
end

-- Opening and closing ------------------------------------------------------------------------

--- Is the panel open? The key of the board it is about, or true.
function Board.Popped() return B.pop and (B.pop.key or true) or nil end

--- Open it: `kind` "who" with a board's key, or "ideas". `from`: the button pressed, where the highlight goes back.
function Board.Pop(kind, key, from)
    if ns.Mailer.Busy() or B.carry or not Board.Showing() then return false end
    B.pop = { kind = kind, key = key, from = from }
    Board.Draw()
    if not B.pop then return false end
    if ns.Nav.Current() then
        ns.Nav.Select((feet[1].button:IsShown() and feet[1].button) or rows[1].act:IsShown() and rows[1].act or nil)
        ns.Nav.Revalidate()
    end
    return true
end

--- Close it. `quiet`: no redraw. True when it was open.
function Board.Close(quiet)
    if not B.pop then return false end
    local from = B.pop.from
    B.pop = nil
    pop:Hide()
    shade:Hide()
    if not quiet then
        Board.Draw()
        if ns.Nav.Current() then
            if from and from:IsVisible() then ns.Nav.Select(from) else ns.Nav.Reset() end
        end
    end
    return true
end

--- Is this button on the panel (the D-pad stays in it while it shows)?
function Board.OnPop(button) return button:GetParent() == pop end

-- The widgets ----------------------------------------------------------------------------

local function run(spec)
    if not spec or ns.Mailer.Busy() then return end
    if spec.away then Board.Close() end
    B.said, B.offer = nil, nil
    ns.Mailer.Dismiss()
    spec.press()
    UI.Refresh()
end

--- At login (Board.Create).
function Board.CreatePop()
    shade = B.plain("MailworthyBoardPopShade", B.frame, 24)
    shade:SetAllPoints(B.frame)
    local dark = shade:CreateTexture(nil, "BACKGROUND")
    dark:SetPoint("TOPLEFT", 2, -18)
    dark:SetPoint("BOTTOMRIGHT", -2, 3)
    dark:SetColorTexture(0, 0, 0, 0.45)
    shade:SetScript("OnClick", function() Board.Close() end)
    ns.Nav.Skip(shade)
    pop = CreateFrame("Frame", "MailworthyBoardPop", B.frame)
    pop:SetFrameLevel(B.frame:GetFrameLevel() + 28)
    pop:EnableMouse(true)
    pop:Hide()
    local edge = pop:CreateTexture(nil, "BACKGROUND")
    edge:SetAllPoints()
    edge:SetColorTexture(0.62, 0.48, 0.24, 1)
    local bg = pop:CreateTexture(nil, "BORDER")
    bg:SetPoint("TOPLEFT", 1, -1)
    bg:SetPoint("BOTTOMRIGHT", -1, 1)
    bg:SetColorTexture(0.08, 0.06, 0.045, 1)
    pop.title = W.Label(pop, "GameFontNormal")
    pop.title:SetPoint("TOPLEFT", 12, -10)
    pop.note = W.Label(pop, "GameFontHighlightSmall")
    for i = 1, ROWS do
        local row = {}
        row.label = W.Label(pop, "GameFontHighlightSmall")
        row.label:SetJustifyH("LEFT")
        row.act = W.AutoGrow(W.Button(pop, "", 50, function() run(row.spec and row.spec.act) end, "MailworthyBoardPopAct" .. i))
        row.give = W.AutoGrow(W.Button(pop, "", 50, function() if row.spec and row.spec.give then row.spec.give.press() end end,
            "MailworthyBoardPopGive" .. i))
        row.remove = W.ConfirmButton(pop, "Remove", "Sure?", 70, function()
            if row.spec and row.spec.remove then run({ press = row.spec.remove }) end
        end, "MailworthyBoardPopRemove" .. i)
        rows[i] = row
    end
    for i = 1, FEET do
        local foot = {}
        foot.button = W.AutoGrow(W.Button(pop, "", 70, function() run(foot.spec) end, "MailworthyBoardPopFoot" .. i))
        feet[i] = foot
    end
end

-- A button at the right, ending at `right`: where the next one ends.
local function place(b, spec, right, y)
    if not spec then
        b:Hide()
        return right
    end
    if type(spec) == "table" then
        b:SetText(spec.text)
        W.SetToggled(b, spec.on == true)
    end
    S.at(b, right, y, "TOPRIGHT", pop)
    b:Show()
    return right - W.WidthOf(b, 70) - 4
end

--- The panel for the scan on screen (Board.Draw); closed when what it was about is gone.
function Board.DrawPop(width, height)
    local open = B.pop
    local board = open and open.kind == "who" and boardByKey(open.key) or nil
    local say = open and (board and whoPop(board) or open.kind == "ideas" and ideasPop()) or nil
    if not say or B.ctx.busy then
        B.pop = nil
        pop:Hide()
        shade:Hide()
        return
    end
    local wide = math.min(WIDTH, width - 2 * Model.MARGIN)
    pop:SetWidth(wide)
    pop.title:SetText(say.title)
    local y = -32
    if #say.rows > ROWS then
        local more = #say.rows - ROWS + 1
        for i = #say.rows, ROWS, -1 do say.rows[i] = nil end
        say.rows[ROWS] = { text = string.format("|cffaaaaaa%d more in Mail routing...|r", more) }
    end
    for i, row in ipairs(rows) do
        local spec = say.rows[i]
        W.Disarm(row.remove)
        row.spec = spec
        if spec then
            row.label:SetText(spec.text)
            -- A long text (an idea) has its buttons under it; a short one beside it.
            local by, right = y, -10
            if spec.tall then
                row.label:SetWidth(wide - 24)
                by = W.Under(row.label, y, 16, 4)
            end
            right = place(row.remove, spec.remove and true, right, by + 3)
            right = place(row.act, spec.act, right, by + 3)
            right = place(row.give, spec.give, right, by + 3)
            if not spec.tall then row.label:SetWidth(math.max(60, wide + right - 16)) end
            S.at(row.label, 12, y, nil, pop)
            row.label:Show()
            y = spec.tall and by - LINE or W.Under(row.label, y, LINE, 8)
        else
            for _, w in ipairs({ row.label, row.act, row.give, row.remove }) do w:Hide() end
        end
    end
    local x = 10
    for i, foot in ipairs(feet) do
        local spec = say.feet[i]
        foot.spec = spec
        if spec then
            foot.button:SetText(spec.text)
            W.SetToggled(foot.button, spec.on == true)
            S.at(foot.button, x, y - 4, nil, pop)
            foot.button:Show()
            x = x + W.WidthOf(foot.button, 70) + 4
        else
            foot.button:Hide()
        end
    end
    if #say.feet > 0 then y = y - 32 end
    pop.note:SetText(say.note or "")
    if say.note then
        S.at(pop.note, 12, y - 2, nil, pop)
        y = y - 18
    end
    local tall = -y + 6
    pop:SetHeight(tall)
    -- Over what it is about, inside the window.
    local px, py = Model.MARGIN + 24, -106
    for _, group in ipairs({ B.boards, B.big }) do
        for _, f in ipairs(group) do
            if board and f.board == board then px, py = f.x + 14, f.y - Model.HEAD + 4 end
        end
    end
    px = math.max(Model.MARGIN, math.min(px, width - wide - Model.MARGIN))
    py = math.min(-24, math.max(py, -(height - tall - 12)))
    S.at(pop, px, py)
    shade:Show()
    pop:Show()
end
