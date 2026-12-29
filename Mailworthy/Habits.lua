-- What the player keeps doing on the Leather board (operator, 2026-12-24: "can it learn over time with patterns?",
-- pick "Yes, three"): the same move of the same item, or the same profession's materials to the same player, on three
-- visits, and the line at the top of the board asks once whether it should always go there (BoardAlways.lua).
--
-- It never makes a rule by itself: the question's buttons save what Always would (Moves.AlwaysOffer), and No is
-- remembered, so it isn't asked again. Counted per visit, on each character: MailworthyCharDB.habits =
-- { moves = { [key] = { n, at, itemID / profession, kind, to } }, no = { [key] = true } }. A move counts when it was
-- carried out: mailed (Mailer's `credit`), or still where the player left it when the window closed (Moves.CountStays).
-- Nothing here is mailed, read by a scan or decides where anything goes.
local _, ns = ...

local Util = ns.Util
local Habits = {}
ns.Habits = Habits

Habits.ASK = 3            -- visits
local DAYS, MOST = 90, 300 -- forgotten after, and the most remembered (the oldest go first)

local did = {} -- key -> true: counted this visit

local function store() return Util.Store(MailworthyCharDB, "habits") end
local function counts() return Util.Store(store(), "moves") end
local function no() return Util.Store(store(), "no") end

--- Pure but for the name's cleaning: what a move is counted by: "2452>person:bob surname", "2452>vendor",
--- "p171>person:bob surname" for a profession's materials.
function Habits.Key(id, move)
    local to = move.to and Util.NameKey(ns.Routes.Clean(move.to) or move.to) or nil
    return tostring(id) .. ">" .. tostring(move.kind) .. (to and (":" .. to) or "")
end

local function add(key, what)
    if did[key] then return end
    did[key] = true
    local list = counts()
    local e = type(list[key]) == "table" and list[key] or what
    e.n, e.at = (tonumber(e.n) or 0) + 1, Util.Now()
    list[key] = e
end

-- Old ones go, and the oldest over the limit.
local function tidy()
    local list, rows = counts(), {}
    for key, e in pairs(list) do rows[#rows + 1] = { key, type(e) == "table" and tonumber(e.at) or 0 } end
    table.sort(rows, function(a, b) return a[2] > b[2] end)
    for i, row in ipairs(rows) do
        if i > MOST or row[2] < Util.Now() - DAYS * 86400 then list[row[1]] = nil end
    end
end

--- A move of an item was carried out: once a visit for the item and, to a player, once for its profession.
--- `item`: { itemID, link } or a scan's.
function Habits.Count(item, move)
    if not (ns.Moves.On() and type(item) == "table" and item.itemID and type(MailworthyCharDB) == "table") then return end
    add(Habits.Key(item.itemID, move), { itemID = item.itemID, kind = move.kind, to = move.to })
    local p = move.kind == ns.Moves.PERSON and item.classID ~= nil and ns.Moves.ProfessionOf(item) or nil
    if p then add(Habits.Key("p" .. p.id, move), { profession = p.id, kind = move.kind, to = move.to }) end
end

--- A mail the game confirmed (Mailer's `credit`: { attached = { { item = the scan's } } }): what was moved there.
function Habits.Sent(mail)
    for _, stack in ipairs(type(mail) == "table" and mail.attached or {}) do
        local item = type(stack.item) == "table" and stack.item or nil
        local r = item and item.result or {}
        if r.moved and not r.quiet and not item.heldOf then Habits.Count(item, { kind = r.moved, to = r.to }) end
    end
end

--- The visit is over: the next one counts anew.
function Habits.EndVisit()
    if next(did) == nil then return end
    did = {}
    tidy()
end

--- How often, the move the player has it on now included.
local function times(key, now)
    local e = counts()[key]
    return (type(e) == "table" and tonumber(e.n) or 0) + (now and not did[key] and 1 or 0)
end

--- What to ask about these items (a scan's), or nil: { key, n, item, move, offer } for one item, or with
--- `profession` for what a profession uses, to one player. What the player just moved comes first. `may(item, move)`:
--- may it be moved there, and isn't its own rule taking it there already (BoardAlways.lua).
function Habits.Question(items, may)
    if type(MailworthyCharDB) ~= "table" then return nil end
    local list, never = counts(), no()
    local function ask(item, move, now)
        local key = Habits.Key(item.itemID, move)
        local n = times(key, now)
        if n < Habits.ASK or never[key] or item.heldOf or not may(item, move) then return nil end
        local offer = ns.Moves.AlwaysOffer(item, move)
        return offer and { key = key, n = n, item = item, move = move, offer = offer } or nil
    end
    local byID = {}
    for _, item in ipairs(items) do
        local move = ns.Moves.For(item)
        if not (move and move.quiet) then -- (nor by what was counted before: Codex review, 2026-12-28)
            if move and not move.counted then
                local q = ask(item, move, true)
                if q then return q end
            end
            byID[item.itemID] = byID[item.itemID] or item
        end
    end
    local keys = {}
    for key, e in pairs(list) do
        if type(e) == "table" and (tonumber(e.n) or 0) >= Habits.ASK - 1 then keys[#keys + 1] = key end
    end
    table.sort(keys)
    for _, key in ipairs(keys) do
        local e = list[key]
        local item = e.itemID and byID[e.itemID]
        local q = item and ask(item, { kind = e.kind, to = e.to }, false)
        if q then return q end
    end
    for _, key in ipairs(keys) do
        local e = list[key]
        if e.profession and e.to and not never[key] then
            local move, found, now = { kind = e.kind, to = e.to }, nil, false
            for _, item in ipairs(items) do
                local on = ns.Moves.For(item)
                local here = on ~= nil and on.kind == e.kind and on.to ~= nil and Util.NameKey(on.to) == Util.NameKey(e.to)
                if (here or may(item, move)) and not (on and on.quiet) and not item.heldOf and not never[Habits.Key(item.itemID, move)] then
                    local offer = ns.Moves.AllOffer(item, e.to)
                    if offer and offer.profession.id == e.profession then
                        found, now = found or { item = item, offer = offer }, now or here
                    end
                end
            end
            local n = times(key, now)
            if found and n >= Habits.ASK then
                return { key = key, n = n, item = found.item, move = move, offer = found.offer, profession = found.offer.profession }
            end
        end
    end
    return nil
end

--- Never ask about these again (keys). Returns what takes that back.
function Habits.Never(...)
    local keys = { ... }
    local before = {}
    for _, key in ipairs(keys) do
        before[key] = no()[key] or false
        no()[key] = true
    end
    return function() for key, was in pairs(before) do no()[key] = was or nil end end
end

--- A rule was made for it: counted from nothing again. Returns what takes that back.
function Habits.Forget(key)
    local list = counts()
    local e = key and list[key] or nil
    if key then list[key] = nil end
    return function() if e then list[key] = e end end
end

--- For /mw report.
function Habits.Describe()
    local n, asked = 0, 0
    for _ in pairs(counts()) do n = n + 1 end
    for _ in pairs(no()) do asked = asked + 1 end
    return string.format("%d moves counted, %d not to ask about", n, asked)
end
