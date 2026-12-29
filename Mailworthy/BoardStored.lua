-- The column of the bank window's Leather board that shows what is in the bank alt's bank, by the character it is stored
-- for (operator, 2026-12-29: "I want a Bank Alt column on the bank screen for my alt looking at the bank. So i can see
-- what is currently stored in my bank for each character and have a button to mark to send back + extract"): each
-- character's name with Send all back, and under it their items, one line each with Send back; last what is nobody's,
-- with Take out. Whose an item is, what a press does and every check before it are Stored.lua's.
--
-- Its lines are no bag items: a press on one locks nothing and it isn't dragged or picked with others; the button at its
-- right is its one press (and its one D-pad stop: the item's tooltip shows with the highlight there). Its picture opens
-- it large, as any board's does. Every frame is made at login.
local _, ns = ...

local W, Model, Board = ns.Widgets, ns.BoardModel, ns.Board
local S, B = ns.MailWindow.shared, ns.Board.shared

local LANES = 3                          -- the most lanes of it, opened large
local LINES = Model.StoredRows()         -- lines in a lane
local HEADS = 24                         -- names on screen at the most
local ICON, EDGE = 19, 5
local BUTTON = 18
local BACK, OUT, ALL = "Send back", "Take out", "Send all back"
local NOBODY = "Not from your characters"
local column                             -- its card (Board.lua's leather)
local rows, heads = {}, {}
local least = { [BACK] = 0, [OUT] = 0, [ALL] = 0 } -- what each of the buttons takes

local function busy() return Board.Busy() or B.carry ~= nil end

-- A press: these entries out of the bank, back to who stored them (`back`) or only out.
local function take(entries, back)
    if #entries == 0 or busy() then return end
    ns.lastCommand = back and "Mailworthy bank send back" or "Mailworthy bank take out"
    Board.Close(true)
    B.said, B.offer, B.want, B.rest = nil, nil, nil, nil
    ns.Moves.ForgetUndo()
    Board.Host().out(entries, back)
end

--- Does this item's button send it back (else it only takes it out)?
local function goesBack(e) return e.to ~= nil and e.known end

--- Those of a character's items that can go back.
local function returnable(group)
    local list = {}
    for _, e in ipairs(group.items) do if ns.Stored.Refused(e) == nil then list[#list + 1] = e end end
    return list
end

--- Pure but for a lock: what an item's tooltip says here (MailTooltip): whose it is, then what the button does.
function Board.StoredTip(e, pad)
    local verb, bank = pad and "Press" or "Click", ns.Stored.Refused(e)
    local whose
    if not e.to then
        whose = e.bound and "It is soulbound: it goes to nobody by mail."
            or "None of your characters mailed it here, as far as Mailworthy knows."
    elseif e.mailed then
        whose = e.to .. " mailed it here."
    else
        whose = "Held in this bank for " .. e.to .. "."
    end
    if not goesBack(e) then
        return whose, verb .. " " .. OUT .. ": it comes out into your bags."
    elseif bank then
        return whose, "It can't go back: " .. bank .. "."
    end
    return whose, string.format("%s %s: it comes out into your bags, and is mailed to %s at your next mailbox, when you press"
        .. " Send there.", verb, BACK, S.called(e.to))
end

local function createRow(i)
    local name = "MailworthyStoredRow" .. i
    local row = { stored = true, key = Model.STORED }
    local b = B.plain(name, B.frame, 4)
    b:SetHeight(Model.SHELF_ROW - 1)
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    ns.Nav.Skip(b)
    row.button = b
    row.icon = b:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(ICON, ICON)
    row.icon:SetPoint("LEFT", EDGE, 0)
    row.name = W.Label(b, "GameFontHighlightSmall")
    row.name:SetPoint("LEFT", EDGE + ICON + 6, 0)
    row.name:SetJustifyH("LEFT")
    if row.name.SetWordWrap then row.name:SetWordWrap(false) end
    row.act = W.Button(B.frame, BACK, 60, function()
        if row.item then take({ row.item }, goesBack(row.item)) end
    end, name .. "Act")
    row.act:SetHeight(BUTTON)
    row.act:SetFrameLevel(B.frame:GetFrameLevel() + 8)
    row.act:Hide()
    for _, text in ipairs({ BACK, OUT }) do
        row.act:SetText(text)
        least[text] = math.max(least[text], W.Grow(row.act, 60))
    end
    S.rowOf[row.act] = row -- the controller's highlight on it shows the item's tooltip
    for _, f in ipairs({ b, row.act }) do
        f:HookScript("OnEnter", function() S.showTooltip(row) end)
        f:HookScript("OnLeave", function() S.leaveRow(row) end)
    end
    rows[i] = row
end

local function createHead(i)
    local name = "MailworthyStoredHead" .. i
    local h = CreateFrame("Frame", name, B.frame)
    h:SetFrameLevel(B.frame:GetFrameLevel() + 4)
    h:SetHeight(Model.SHELF_ROW - 1)
    h.line = h:CreateTexture(nil, "BACKGROUND")
    h.line:SetPoint("BOTTOMLEFT", 2, 0)
    h.line:SetPoint("BOTTOMRIGHT", -2, 0)
    h.line:SetHeight(1)
    h.line:SetColorTexture(1, 0.82, 0, 0.35)
    h.face = h:CreateTexture(nil, "ARTWORK")
    h.face:SetSize(16, 16)
    h.face:SetPoint("LEFT", EDGE, 0)
    h.name = W.Label(h, "GameFontNormalSmall")
    h.name:SetJustifyH("LEFT")
    if h.name.SetWordWrap then h.name:SetWordWrap(false) end
    h.all = W.Button(B.frame, ALL, 80, function()
        if h.group then take(returnable(h.group), true) end
    end, name .. "All")
    h.all:SetHeight(BUTTON)
    h.all:SetFrameLevel(B.frame:GetFrameLevel() + 8)
    least[ALL] = math.max(least[ALL], W.Grow(h.all, 80))
    W.Tip(h.all, ALL, function()
        return h.group and string.format("Everything this bank holds for %s comes out into your bags, and is mailed to them at your"
            .. " next mailbox, when you press Send there.", tostring(h.group.name)) or ""
    end)
    h:Hide()
    h.all:Hide()
    heads[i] = h
end

--- At login, once the board and the bank's window are there. `tools`: Board.lua's (leather, openIcon, pager, face, icon).
function Board.CreateStored(tools)
    column = tools.leather(B.frame, "MailworthyBoardStored")
    column.key = Model.STORED
    column.face:SetTexture(tools.icon[Model.STORED])
    column.face:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    column.Paint("off")
    tools.openIcon(column, "MailworthyBoardStored")
    column.pager = tools.pager(column, "MailworthyBoardStoredPage")
    column.pager.next:SetPoint("BOTTOMLEFT", 36, 5)
    column.empty = W.Label(column, "GameFontDisableSmall")
    column.empty:SetPoint("TOPLEFT", 14, -Model.HEAD - 4)
    column.empty:SetJustifyH("LEFT")
    column:Hide()
    column.draw = tools
    B.stored = column
    for i = 1, LANES * LINES do createRow(i) end
    for i = 1, HEADS do createHead(i) end
end

--- Pure: the line under its name.
function Board.StoredNote(groups)
    local items, characters = ns.Stored.Count(groups)
    if items == 0 then return "nothing for your characters" end
    return string.format("%d item%s for %d character%s", items, items == 1 and "" or "s", characters, characters == 1 and "" or "s")
end

--- The width its widest line needs, whole (Board.lua's measure): in the column, and in one lane of it opened.
function Board.StoredNeed()
    local groups = B.model and B.model.stored
    if not (column and groups) then return 0 end
    local need = 0
    local label, title = rows[1].name, heads[1].name
    for _, g in ipairs(groups) do
        title:SetText(g.name or NOBODY)
        need = math.max(need, EDGE + 22 + (W.LabelWidth(title) or 0) + (g.known and 8 + least[ALL] or 0) + 4)
        for _, e in ipairs(g.items) do
            label:SetText(ns.MailWindow.ItemText(e.link, e.count))
            need = math.max(need, EDGE + ICON + 6 + (W.LabelWidth(label) or 0) + 8 + least[goesBack(e) and BACK or OUT] + 4)
        end
    end
    return need + 12
end

local function fillRow(row, e, x, y, width)
    local text = goesBack(e) and BACK or OUT
    local gone = ns.Stored.Run() and (ns.Stored.Run().gone[e] or 0) >= #e.pieces
    row.item, row.x, row.y = e, x, y
    Board.At(row.button, x, y)
    row.button:SetWidth(width - least[text] - 6)
    row.button:SetAlpha(gone and Board.FAINT or 1)
    row.icon:SetTexture(e.icon)
    row.name:SetText(ns.MailWindow.ItemText(e.link, e.count))
    row.name:SetWidth(math.max(1, width - least[text] - 6 - EDGE - ICON - 6 - 2))
    row.button:Show()
    if B.carry or B.sel or B.selecting then return row.act:Hide() end -- (as the Bank buttons beside it)
    row.act:SetText(text)
    row.act:SetWidth(least[text])
    Board.At(row.act, x + width - least[text] - 3, y - math.floor((Model.SHELF_ROW - 1 - BUTTON) / 2))
    if Board.Busy() or not Board.Host().canAct() or goesBack(e) and ns.Stored.Refused(e) then row.act:Disable() else row.act:Enable() end
    row.act:Show()
end

local function fillHead(h, group, x, y, width)
    h.group = group
    Board.At(h, x, y)
    h:SetWidth(width)
    local left = EDGE
    if group.name then
        column.draw.face(h.face, group.class)
        h.face:Show()
        left = EDGE + 22
    else
        h.face:Hide()
    end
    h.name:ClearAllPoints()
    h.name:SetPoint("LEFT", left, 0)
    h.name:SetText(group.name or NOBODY)
    local all = group.known and not (B.carry or B.sel or B.selecting)
    h.name:SetWidth(math.max(1, width - left - (group.known and least[ALL] + 8 or 4)))
    h:Show()
    if not all then return h.all:Hide() end
    Board.At(h.all, x + width - least[ALL] - 3, y - math.floor((Model.SHELF_ROW - 1 - BUTTON) / 2))
    h.all:SetWidth(least[ALL])
    if Board.Busy() or not Board.Host().canAct() or #returnable(group) == 0 then h.all:Disable() else h.all:Enable() end
    h.all:Show()
end

--- Nothing of it on screen (Board.Draw, before it draws again).
function Board.ClearStored()
    if not column then return end
    column:Hide()
    for _, row in ipairs(rows) do
        row.item = nil
        row.button:Hide()
        row.act:Hide()
    end
    for _, h in ipairs(heads) do
        h.group = nil
        h:Hide()
        h.all:Hide()
    end
end

--- Its lines on the card `f` (its own, or an opened board's), `width` wide in as many lanes as `need` fits in, `rows` to
--- a lane (nil: as many as a whole board has).
function Board.FillStored(f, width, need, rowsHere)
    local groups = B.model.stored
    local lanes = math.max(1, math.min(LANES, math.floor((width - 6) / math.max(1, need - 12 + 6))))
    local tall = rowsHere or LINES
    local lines = Model.StoredLines(groups, tall)
    local each = math.floor((width - 12 - (lanes - 1) * 6) / lanes)
    local before = f.pager.Show(Model.STORED, #lines, tall * lanes)
    local r, h = 0, 0
    for i = 1, math.min(tall * lanes, #lines - before) do
        local line, lane = lines[before + i], math.floor((i - 1) / tall)
        local x, y = f.x + 6 + lane * (each + 6), f.y - Model.HEAD - ((i - 1) % tall) * Model.SHELF_ROW
        if line and line.item then
            r = r + 1
            fillRow(rows[r], line.item, x, y, each)
        elseif line and heads[h + 1] then
            h = h + 1
            fillHead(heads[h], line.head, x, y, each)
        end
    end
    f.empty:SetWidth(width - 28)
    f.empty:SetText(#groups == 0 and "This bank is empty." or "")
end

--- The column in its place on the board. `at`: its height and its lines there (Model.StoredLayout).
function Board.DrawStored(x, y, width, at)
    column.x, column.y = x, y
    Board.At(column, x, y)
    column:SetSize(width, at.height)
    column.name:SetWidth(width - 46)
    column.name:SetText(column.draw.title(Model.STORED))
    column.note:SetWidth(width - 46)
    column.note:SetText(Board.StoredNote(B.model.stored))
    column:Show()
    Board.FillStored(column, width, B.needs.stored, at.rows)
end

--- A stack of this item came out of the bank (Stored.lua's run): its picture flies to where it goes, and the lines beside
--- the big button say how far the run is. No scan, no redraw.
function Board.StoredMoved(entry, back)
    if not (column and B.place == Model.BANK and Board.Showing()) then return end
    for _, row in ipairs(rows) do
        if row.item == entry and row.button:IsShown() then
            Board.FlyRow(row, back and goesBack(entry) and Model.POST or Model.BAGS)
            local run = ns.Stored.Run()
            if run and (run.gone[entry] or 0) >= #entry.pieces then row.button:SetAlpha(Board.FAINT) end
        end
    end
    Board.Texts()
end

--- The shown line of an item in this column, by item ID and who it is stored for (nil: nobody), or nil (specs).
function Board.StoredRow(itemID, to)
    for _, row in ipairs(rows) do
        if row.item and row.button:IsVisible() and row.item.itemID == itemID and row.item.to == to then return row end
    end
    return nil
end
--- The same for a character's name over their items.
function Board.StoredHead(name)
    for _, h in ipairs(heads) do
        if h.group and h:IsVisible() and h.group.name == name then return h end
    end
    return nil
end
