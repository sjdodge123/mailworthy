-- What moves on the Leather board (Board.lua; docs/BOARD-PLAN.md, stage 4): an item that changes board glides there, and
-- while a run goes each item flies to the picture of who gets it, which lights up and says how much has gone.
-- Pictures only: an item is already in its new place when its picture sets out, and nothing waits for one. At most
-- MOST at once, made at login, moved by the game's own animations (no code runs per frame). Off with
-- /mw feature boardMotion off, or on a client without animation groups: then things are simply where they are.
local _, ns = ...

local Model, Board = ns.BoardModel, ns.Board
local B = ns.Board.shared

local MOST = 12
local GLIDE, FLY, STEP = 0.24, 0.43, 0.045 -- seconds: to another board, to a picture, between two of one mail
local GLOW = "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight"

local function animation(group, kind)
    local a = group:CreateAnimation(kind)
    a:SetOrder(1)
    return a
end

--- At login (Board.Create): the pieces. None on a client that can't make one.
function Board.CreateFly()
    B.pieces = {}
    for i = 1, MOST do
        local f = CreateFrame("Frame", "MailworthyBoardPiece" .. i, B.frame)
        f.icon = f:CreateTexture(nil, "OVERLAY")
        f.icon:SetAllPoints()
        f:Hide()
        local ok, group = pcall(f.CreateAnimationGroup, f)
        if not ok or type(group) ~= "table" then
            B.pieces = nil
            return
        end
        f.group, f.move = group, animation(group, "Translation")
        f.size, f.fade = animation(group, "Scale"), animation(group, "Alpha")
        group:SetScript("OnFinished", function() f:Hide() end)
        B.pieces[i] = f
    end
    B.frame:HookScript("OnHide", Board.Land)
end

--- Do things move here?
function Board.Motion() return B.pieces ~= nil and ns.Features.On("boardMotion") end

--- Every piece gone, at once.
function Board.Land()
    for _, f in ipairs(B.pieces or {}) do
        f.group:Stop()
        f:Hide()
    end
end

--- One picture from a point to another ({ x, y } from the board's top left corner). `o`: size, secs, wait, scale and
--- alpha at the end, glow. False with every piece on its way.
local function send(texture, from, to, o)
    for _, f in ipairs(B.pieces) do
        if not f:IsShown() then
            f.group:Stop()
            f:SetSize(o.size, o.size)
            f:SetFrameLevel((B.frame:GetFrameLevel() or 1) + 40)
            f:ClearAllPoints()
            f:SetPoint("CENTER", B.frame, "TOPLEFT", from.x, from.y)
            f.icon:SetTexture(texture)
            f.icon:SetBlendMode(o.glow and "ADD" or "BLEND")
            f.move:SetOffset(to.x - from.x, to.y - from.y)
            f.size:SetScaleFrom(1, 1)
            f.size:SetScaleTo(o.scale or 1, o.scale or 1)
            f.fade:SetFromAlpha(1)
            f.fade:SetToAlpha(o.alpha or 1)
            for _, a in ipairs({ f.move, f.size, f.fade }) do
                a:SetDuration(o.secs)
                a:SetStartDelay(o.wait or 0)
                a:SetSmoothing(o.glow and "IN" or "OUT")
            end
            f:Show()
            f.group:Play()
            return true
        end
    end
    return false
end

-- Where an item's picture is on its card or row, and the round one of a board, a shelf or a small board.
local function iconAt(row)
    local size = row.icon:GetWidth() or 26
    return { x = row.x + 5 + size / 2, y = row.y - (row.button:GetHeight() or size) / 2, size = size }
end
local function pictureOf(key)
    for _, group in ipairs({ B.boards, B.big, B.shelves, B.tiles }) do
        for _, f in pairs(group) do
            if f:IsShown() and (f.board and f.board.key or f.key) == key then return { x = f.x + 18, y = f.y - 17 }, f end
        end
    end
    return nil
end

local function eachRow(fn)
    for _, list in ipairs({ B.cards, B.rows }) do
        for _, row in ipairs(list) do
            if row.item and row.x and row.button:IsShown() then fn(row) end
        end
    end
end

--- Where every item on screen stands, before a new scan is drawn: { [key] = { x, y, size, place, texture } }; nil when
--- nothing is to move (the window just opened, or a run is going: its items fly).
function Board.Spots()
    if not (B.drawn and Board.Motion()) or B.ctx.busy then return nil end
    local spots = {}
    eachRow(function(row)
        local at = iconAt(row)
        at.place, at.texture = Board.PlaceAt(row.item), row.item.icon
        spots[ns.Routes.PickKey(row.item)] = at
    end)
    return spots
end

--- After it is drawn: what stands on another board now glides there; to that board's picture when it is on another page
--- of it. Returns how many.
function Board.Glide(spots)
    local n = 0
    if not spots or B.ctx.busy then return n end
    local function glide(at, to)
        if send(at.texture, at, to, { size = at.size, secs = GLIDE }) then n = n + 1 end
    end
    eachRow(function(row)
        local key = ns.Routes.PickKey(row.item)
        local at = spots[key]
        spots[key] = nil
        if at and at.place ~= Board.PlaceAt(row.item) then glide(at, iconAt(row)) end
    end)
    local function hidden(place, items)
        for _, item in ipairs(items) do
            local at = spots[ns.Routes.PickKey(item)]
            local to = at and at.place ~= place and pictureOf(place)
            if to then glide(at, to) end
        end
    end
    for _, b in ipairs(B.model.boards) do hidden(b.key, b.items) end
    for place, items in pairs(B.model.shelves) do hidden(place, items) end
    return n
end

-- A run --------------------------------------------------------------------------------------
-- B.gone, while it goes: { by = { [board key] = mails or stacks gone }, items = { [item] = stacks gone } }.

--- A line's picture flies to the board or shelf `key` (what came out of the bank: BoardStored.lua).
function Board.FlyRow(row, key)
    local to = Board.Motion() and pictureOf(key) or nil
    if not to then return false end
    local from = iconAt(row)
    return send(row.item.icon, from, to, { size = from.size, secs = FLY, scale = 0.35, alpha = 0.2 })
end

--- Has all of an item gone in the run that is going? (It is drawn faint until the bags are read again.)
function Board.Gone(item)
    return B.gone ~= nil and (B.gone.items[item] or 0) >= math.max(1, #(item.slots or {}))
end

--- These stacks just left for the board `key` (one mail's, or one a vendor or the bank took). `stacks`: { { item }, ... }
--- or, from a dock, { { itemID, link }, ... }.
function Board.Went(key, stacks)
    if not (key and B.model and Board.Showing()) then return end
    B.gone = B.gone or { by = {}, items = {} }
    B.gone.by[key] = (B.gone.by[key] or 0) + 1
    local left = {}
    for _, stack in ipairs(stacks) do
        local item = stack.item
        if not item then
            for one, place in pairs(B.model.at or {}) do
                if place == key and one.itemID == stack.itemID and one.link == stack.link and not Board.Gone(one) then item = one end
            end
        end
        if item then
            left[item] = not B.gone.items[item]
            B.gone.items[item] = (B.gone.items[item] or 0) + 1
        end
    end
    local to, frame = pictureOf(key)
    local moves, n = to ~= nil and Board.Motion(), 0
    eachRow(function(row)
        if left[row.item] == nil then return end
        row.button:SetAlpha(Board.Gone(row.item) and Board.FAINT or 1)
        if moves then
            local from = iconAt(row)
            if send(row.item.icon, from, to, { size = from.size, secs = FLY, wait = n * STEP, scale = 0.35, alpha = 0.2 }) then
                n = n + 1
            end
        end
    end)
    if moves then send(GLOW, to, to, { size = 58, secs = FLY, wait = n > 0 and FLY - 0.1 or 0, scale = 1.25, alpha = 0, glow = true }) end
    local board = frame and frame.board
    if board and frame.look then frame.note:SetText(Board.NoteText(board, B.alts[ns.Util.NameKey(board.name) or ""] ~= nil)) end
end

--- The board of who a mail goes to, by name: its key.
function Board.KeyFor(to)
    local who = ns.Util.NameKey(to)
    for _, b in ipairs(B.model and B.model.boards or {}) do
        if who and b.name and ns.Util.NameKey(b.name) == who then return b.key end
    end
    return nil
end

--- While a run mails: the page with the board of who the next mail is for (Model.PageOf), so its items are seen going.
function Board.SendingPage()
    local mail = B.ctx.busy and B.place == Model.MAIL and ns.Mailer.Current()
    local key = mail and Board.KeyFor(mail.to)
    return key and Model.PageOf(B.model.boards, B.columns, key) or nil
end

ns.On("PLAYER_LOGIN", function()
    ns.Mailer.OnMail(function(mail)
        if B.frame and B.place == Model.MAIL then Board.Went(Board.KeyFor(mail.to), mail.attached or {}) end
    end)
end)
