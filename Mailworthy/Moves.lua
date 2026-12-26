-- One-time moves: where the player put an item on the Leather board (Board.lua; docs/BOARD-PLAN.md).
--
-- A move counts for this visit and changes no rule (operator, 2026-12-24: "why by default does it change my
-- routing rules. i think this conflicts with the design of 'do once'"); Always (Moves.AlwaysOffer) makes it
-- last, with a rule the player can already make by hand. An item can be sent once to anyone who has a board
-- (the same day: "if i wanted to send swifthistle to bob this turn why is it stopping me from doing so?"),
-- whether or not a binding of theirs takes it.
--
-- AGENTS Safety. A move is made only by the player and applied by the bag scan (Bags' `decide`) after a row's
-- pick, so it is previewed like anything mailed and the scan Send makes checks it all over again
-- (Moves.Apply). It never goes past a hard keep, item data not loaded, a failed price call or a binding
-- naming this character, and Return to sender still wins (Bags splits its share off first). A person is one
-- of Moves.People and nobody else, asked again at every scan: a name that has left that list gets nothing. To
-- the bank alt only while it takes this visit's mail. It does go past a pin, for the visit; the pin stays.
--
-- Kept in memory only. To a person, the bank alt or the bags: until the mailbox closes. To the vendor or the
-- bank: until the item has left the bags (Moves.Prune), since those places come after the mailbox.
local _, ns = ...

local Util = ns.Util
local Moves = {}
ns.Moves = Moves

Moves.SELL = "sell"       -- mailed to the bank alt, to be sold (as a banked row's AH)
Moves.HOLD = "hold"       -- mailed to the bank alt, to be banked there (as a banked row's Alt)
Moves.VENDOR = "vendor"   -- stays, for the vendor (as a vendor pin)
Moves.BANK = "bank"       -- stays, for this character's bank (as a pin banked here)
Moves.BAGS = "bags"       -- stays in the bags
Moves.PERSON = "person"   -- mailed to `to`
-- On the bank alt only (its own mailbox; operator, 2026-12-26: "Build it"):
Moves.LIST = "list"       -- stays, to be listed at the auction house by this character
Moves.KEEP = "keep"       -- stays, held for `to`, who stored it here (Held.lua), also while Send back is on
-- Until the item leaves the bags, not the mailbox: those places come after it.
local LASTS = { [Moves.VENDOR] = true, [Moves.BANK] = true, [Moves.LIST] = true }

local moves = {}  -- Routes.PickKey(item) -> { kind =, to =, item = what it was made on (seen) }
local undo = nil  -- what the last move or Always changed: { text =, back = fn, items = what a move was made on }

function Moves.On() return ns.Features.On("leatherBoard") end

--- The move made on a valued item, or nil.
function Moves.For(item)
    return moves[ns.Routes.PickKey(item) or false]
end

--- Is anything moved (the scan asks before it reads who has a board)?
function Moves.Any() return next(moves) ~= nil end

--- Everyone the board may send an item to once, this character and the bank alt left out: this account's
--- characters here, then who a binding or a guild rule in force mails to, then the players this account owes
--- (Ledger.Debts), most owed first. { { name, kind = "alt" | "friend" | "guild" | "owed" }, ... }, each player
--- once, the first kind named. `routes`: the scan's bindings in force (Routes.Active: one skipped for the visit
--- isn't). A player whose every binding is skipped this visit gets nothing by a move either: Skip once on
--- their board holds all the player put on it (Codex review, 2026-12-24: an alt's one-time send still went).
function Moves.People(routes)
    local list, seen, skipped = {}, {}, {}
    local bankAlt = Util.NameKey(ns.Config.BankAlt() or "")
    local function keyOf(name) return type(name) == "string" and Util.NameKey(ns.Routes.Clean(name) or name) or nil end
    for _, r in ipairs(ns.Routes.List()) do
        if ns.Routes.Skipped(r.key) then skipped[keyOf((ns.Routes.Recipient(r))) or ""] = true end
    end
    for _, r in ipairs(routes or {}) do skipped[keyOf((ns.Routes.Recipient(r))) or ""] = nil end
    local function add(name, kind)
        local key = keyOf(name)
        if not key or key == "" or key == bankAlt or seen[key] or skipped[key] or ns.Routes.IsMe(name) then return end
        seen[key] = true
        list[#list + 1] = { name = name, kind = kind, key = key }
    end
    for _, c in ipairs(ns.Characters.Mailable()) do add(c.name, "alt") end
    for _, guild in ipairs({ false, true }) do
        for _, r in ipairs(routes or {}) do
            if (r.scope == "guild") == guild then add((ns.Routes.Recipient(r)), guild and "guild" or "friend") end
        end
    end
    if ns.Ledger and ns.Ledger.On() then
        for _, d in ipairs(ns.Ledger.Debts()) do add(d.name, "owed") end
    end
    return list
end

--- One of Moves.People by name, or nil.
function Moves.Person(people, name)
    local key = name and Util.NameKey(ns.Routes.Clean(name) or name) or nil
    for _, p in ipairs(people or {}) do
        if p.key == key then return p end
    end
    return nil
end

--- Pure but for the bindings' recipients: why this item can't be moved to `move` ({ kind, to }), in the
--- player's words, or nil when it can. `c`: own (the item's own verdict), price, settings, routes,
--- people (Moves.People), hold (why the bank alt takes nothing: Bags.HoldReason).
function Moves.Refused(item, move, c)
    local V = ns.Valuation
    if V.HardKeep(c.own) or V.Unmailable(c.own) or item.bound then
        return tostring(c.own and c.own.reason or "it stays")
    end
    if move.kind == Moves.BAGS then return nil end
    -- What this character holds for another one (Bags' takeHeld: item.heldOf): back to who stored it, and to nobody
    -- else until it is released; on a shelf or the auction house's list it is released for this visit.
    if move.kind == Moves.KEEP then
        for _, name in ipairs(item.heldOf or item.releasedOf or {}) do
            if Util.NameKey(name) == Util.NameKey(move.to) then return nil end
        end
        return "they didn't store it here"
    end
    if move.kind == Moves.PERSON and item.heldOf then
        if item.heldMixed then return "several characters' items in one stack: split it first" end
        if Util.NameKey(item.heldOf[1]) ~= Util.NameKey(move.to) then
            return "held for " .. Util.ListText(item.heldOf, "nobody") .. ": release it first"
        end
        return not item.heldKnown and "no character of yours here any more" or nil
    end
    if move.kind == Moves.LIST and not ns.Config.IsBankAltHere() then return "only your bank alt lists here" end
    -- To the vendor or the bank: what a pin made by hand does today, for this once. So, as over a pin, a failed
    -- price call or a binding naming this character doesn't hold it: those two say what may be mailed.
    if item.vendor == nil then return "its details aren't loaded yet" end
    if move.kind == Moves.VENDOR then
        return item.vendor <= 0 and "no vendor buys it" or nil
    elseif move.kind == Moves.BANK or move.kind == Moves.LIST then
        return nil
    end
    -- By mail from here on.
    if c.own.failed or (type(c.price) == "table" and c.price.failed) then return "the price lookup failed" end
    if c.own.forMe then return tostring(c.own.reason) end
    for _, r in ipairs(c.routes or {}) do
        if ns.Routes.IsMe((ns.Routes.Recipient(r))) and ns.Routes.Matches(r, item, false) then
            return ns.Routes.What(r) .. " are for this character"
        end
    end
    if move.kind == Moves.PERSON then
        return not Moves.Person(c.people, move.to) and "they have no board any more" or nil
    end
    if c.hold then return tostring(c.hold) end
    if move.kind == Moves.SELL and type(c.price) ~= "table" then return "no auction prices to sell it by" end
    return nil
end

--- The verdict that mails an item once to a person no binding of theirs takes it for: as a picked binding's
--- (Routes.Force), with no binding behind it (`once`).
function Moves.OnceResult(item, to, settings)
    return { action = "mail", route = ns.Routes.ROUTE, to = to, once = true, picked = true, reason = "you moved it here",
        vendor = (item.vendor or 0) * (item.count or 1), postage = (settings and settings.postage or 0) * (item.stacks or 1) }
end

-- The verdict an item has with this pin (Pins): how the vendor and the bank windows already read "the
-- player put it here", so a move to either needs no rule of its own there.
local function asPinned(item, pin, c)
    local copy = {}
    for k, v in pairs(item) do copy[k] = v end
    copy.pin = pin
    return ns.Valuation.Evaluate(copy, c.price, c.settings)
end

--- The verdict of the player's move for this item in this scan, or nil when it isn't allowed (any more): the
--- item then follows the rules it had. `c` as Moves.Refused's, and choices (the row's: Routes.Choices, a
--- payback, a food's or a bag's character) with resultOf(choice): a person one of them already mails to
--- gets it that way, so a guild rule's mail still counts for the guild and a payback still pays back.
function Moves.Apply(item, move, c)
    if Moves.Refused(item, move, c) then return nil end
    local r
    if move.kind == Moves.PERSON and item.heldOf then -- as Send back mails it (Held.Result), this item only
        r = ns.Held.Result(item.heldOf[1], item.stacks or 1, c.settings)
    elseif move.kind == Moves.KEEP then
        r = ns.Held.Keep(item, item.heldOf or item.releasedOf, item.heldMixed)
    elseif move.kind == Moves.LIST then
        -- As what is worth selling is shown on the bank alt: it stays (Bags' holdShare), its route says for what.
        r = type(c.price) == "table" and not c.price.failed and ns.Routes.ToAuction(item, c.settings, c.price)
            or { route = "ah", vendor = (item.vendor or 0) * (item.count or 1) }
        r.action, r.held, r.sell = "keep", c.hold or "this is your bank alt", nil
        r.reason = "auction house: you moved it here"
    elseif move.kind == Moves.PERSON then
        for _, choice in ipairs(c.choices or {}) do
            local by = not choice.ah and not choice.held and c.resultOf(choice) or nil
            if by and by.to and by.action == "mail" and Util.NameKey(by.to) == Util.NameKey(move.to) then
                r = by
                break
            end
        end
        r = r or Moves.OnceResult(item, Moves.Person(c.people, move.to).name, c.settings)
    elseif move.kind == Moves.SELL then
        r = ns.Routes.ToAuction(item, c.settings, c.price)
        r.reason = "auction house: you moved it here"
    elseif move.kind == Moves.HOLD then
        r = ns.Routes.ToBankAlt(item, c.settings, c.price)
        r.reason = "bank: you moved it here"
    elseif move.kind == Moves.VENDOR then
        r = asPinned(item, ns.Pins.VENDOR, c)
        r.reason = "vendor: you moved it here"
    elseif move.kind == Moves.BANK then
        r = asPinned(item, ns.Pins.HERE, c)
        r.reason = "bank here: you moved it here"
    else
        r = ns.Valuation.Keep(ns.Valuation.K.moved, { vendor = (item.vendor or 0) * (item.count or 1) })
    end
    r.moved, r.picked = move.kind, true
    return r
end

local function set(key, move)
    moves[key] = move
    ns.Bags.InputsChanged("move")
end

-- What a move was made on, to tell when it has left the bags (`gone`): its link, and for a share of a spare
-- bag's stacks (item.pickKey: the same link has more than one row) how many slots that link fills.
local function seen(item)
    return { link = item.link, slots = item.pickKey and (ns.Bags.Links()[item.link] or 0) or nil }
end

--- Put valued items somewhere for this visit: `move` = { kind, to }, or nil for back on their own rule. Not
--- while a send runs. Returns how many were set; the last one can be taken back (Moves.Undo).
function Moves.Set(items, move, text)
    if ns.Mailer.Busy() then return 0 end
    local before, on, n = {}, {}, 0
    for _, item in ipairs(items) do
        local key = ns.Routes.PickKey(item)
        if key then
            local it = seen(item)
            before[#before + 1], on[#on + 1] = { key, moves[key] }, it
            moves[key] = move and { kind = move.kind, to = move.to, item = it } or nil
            n = n + 1
            ns.Log.Add("moves", "%s: %s%s, this visit", tostring(item.link), move and move.kind or "its own rule",
                move and move.to and (" " .. move.to) or "")
        end
    end
    if n == 0 then return 0 end
    undo = { text = text, back = function()
        for _, b in ipairs(before) do moves[b[1]] = b[2] end
    end, items = on }
    ns.Bags.InputsChanged("move")
    return n
end

--- An item released before (Held.Release) is held for who stored it again: saved, as the list's Held is.
function Moves.HoldAgain(item, text)
    if ns.Mailer.Busy() or not ns.Held.Release(item.itemID, false) then return false end
    Moves.Drop(ns.Routes.PickKey(item))
    undo = { text = text, back = function() ns.Held.Release(item.itemID, true) end }
    return true
end

--- Drop an item's move: its row's switch was pressed in the list (Routes.Choose), the later word.
function Moves.Drop(key)
    if key and moves[key] then set(key, nil) end
end

--- Something else the board did that can be taken back (an answer on its line, the guild rules off): `text` for
--- the line under the boards, `back` undoes it.
function Moves.Did(text, back) undo = { text = text, back = back } end

--- The last thing done that can be taken back: its text, or nil.
function Moves.UndoText() return undo and undo.text or nil end
--- Take it back. Returns true when there was something.
function Moves.Undo()
    if not undo or ns.Mailer.Busy() then return false end
    local back = undo.back
    undo = nil
    back()
    ns.Bags.InputsChanged("move")
    return true
end
function Moves.ForgetUndo() undo = nil end

-- Always ------------------------------------------------------------------------------

--- Pure: the crafting profession whose materials (or recipes, or gear) this item is, for a binding: the first
--- of Routes.Professions one of whose bindings would take it, tier table aside, or nil.
function Moves.ProfessionOf(item)
    for _, p in ipairs(ns.Routes.Professions()) do
        if ns.Routes.Matches({ profession = p.id, gear = ns.Routes.NewGear(p.id) }, item, false) then return p end
    end
    return nil
end

--- What Always would save for an item where the move put it: { text, save = fn() -> undo fn or nil }, or nil when
--- there is no rule for that yet (one item to one player, always sell this: docs/BOARD-PLAN.md stage 3).
--- Only rules the player can make elsewhere: a pin, the lock, Here / Alt on what a profession keeps, a binding.
function Moves.AlwaysOffer(item, move)
    if not item or not move or not item.itemID then return nil end
    local id, link = item.itemID, item.link
    local function pin(kind)
        return function()
            local before = ns.Pins.Kind(id)
            ns.Pins.Set(id, link, kind, "Leather board")
            return function() ns.Pins.Set(id, link, before, "Leather board (undo)") end
        end
    end
    -- Held for another character: released (saved), when that leads its own rule to where it was put.
    if item.heldOf and (move.kind == Moves.BANK or move.kind == Moves.LIST) then
        local Model = ns.BoardModel
        if Model.PlaceOf(item, item.own) ~= Model.PlaceOfMove(move) then return nil end
        return { text = "released", save = function()
            return ns.Held.Release(id, true) and function() ns.Held.Release(id, false) end or nil
        end }
    end
    if item.heldOf and (move.kind == Moves.PERSON or move.kind == Moves.KEEP) then return nil end
    local function where(side)
        return function()
            local own = not item.spike and item.bankRow or nil
            local ok, before = ns.BankWhere.Set(id, side ~= own and side or nil, link, item.bankFor and item.bankFor.id,
                "Leather board")
            return ok and function() ns.BankWhere.Restore(id, before) end or nil
        end
    end
    if move.kind == Moves.VENDOR then return { text = "to the vendor", save = pin(ns.Pins.VENDOR) } end
    if move.kind == Moves.BAGS then
        return { text = "locked", save = function()
            if ns.Locks.IsItemLocked(id) then return nil end
            ns.Locks.ToggleItem(id, link, "Leather board")
            return function() if ns.Locks.IsItemLocked(id) then ns.Locks.ToggleItem(id, link, "Leather board (undo)") end end
        end }
    end
    -- What a profession keeps is remembered on this character (BankWhere); anything else is a pin, which banks
    -- where this character's pins go (Pins.HereBecause): offered only where that is where the item was put.
    if move.kind == Moves.BANK then
        if item.bankRow and item.bankFor then return { text = "banked here", save = where(ns.Routes.HERE) } end
        return ns.Pins.HereBecause() and { text = "banked here", save = pin(ns.Pins.BANK) } or nil
    end
    if move.kind == Moves.HOLD then
        if item.bankRow and item.bankFor then return { text = "banked there", save = where(ns.Routes.ALT) } end
        return not ns.Pins.HereBecause() and { text = "banked there", save = pin(ns.Pins.BANK) } or nil
    end
    if move.kind == Moves.PERSON then
        local p = Moves.ProfessionOf(item)
        if not p or ns.Routes.Get(ns.Routes.Key(p.id, move.to)) then return nil end
        return { text = "all " .. ns.Routes.What({ profession = p.id }), save = function()
            local route = ns.Routes.Add(move.to, p.id)
            return route and function() ns.Routes.Remove(route.key) end or nil
        end }
    end
    return nil
end

--- Press Always: save it. Returns true when a rule was made; Undo takes that rule back (the move stays).
function Moves.Always(offer)
    if not offer or ns.Mailer.Busy() then return false end
    local back = offer.save()
    if not back then return false end
    ns.Log.Add("moves", "always: %s", offer.text)
    undo = { text = "Saved: " .. offer.text .. ".", back = back, always = true }
    ns.Bags.InputsChanged("move")
    return true
end
--- Was the last thing done an Always (the board says "Saved", and offers no second one)?
function Moves.Saved() return undo ~= nil and undo.always == true end

-- The end of a move -------------------------------------------------------------------

--- A scan of the bags is done: a vendor or bank move whose item is gone from them is over (sold, banked), so a
--- later one of the same item follows its rule. `there`: Routes.PickKey -> true for every item in the bags.
function Moves.Prune(there)
    for key, move in pairs(moves) do
        if LASTS[move.kind] and not there[key] then moves[key], undo = nil, nil end
    end
end

-- Has it left the bags? Of a share's link any slot fewer counts: which of two alike went can't be told, and a
-- move that ends too soon only puts the bag back on its own rule.
local function gone(links, it)
    local now = links[it.link] or 0
    if it.slots and now > it.slots then it.slots = now end
    return now < (it.slots or 1)
end

-- The bags changed: a scan isn't always made (no window, no tags to draw), and a stack that comes later mustn't
-- find the move of one that has left, nor get it back by Undo (Codex reviews, 2026-12-24).
local function bagsChanged()
    local waiting = undo ~= nil and undo.items ~= nil
    for _, move in pairs(moves) do waiting = waiting or LASTS[move.kind] == true end
    if not waiting then return end
    local links = ns.Bags.Links()
    for key, move in pairs(moves) do
        if LASTS[move.kind] and gone(links, move.item) then
            ns.Log.Add("moves", "%s has left the bags: its move to the %s is over", tostring(move.item.link), move.kind)
            moves[key] = nil
        end
    end
    for _, it in ipairs(undo and undo.items or {}) do
        if gone(links, it) then
            undo = nil
            break
        end
    end
end
ns.On("BAG_UPDATE_DELAYED", bagsChanged)

--- The mailbox closed: moves by mail and to the bags are over; the vendor's and the bank's wait for them.
function Moves.EndVisit()
    for key, move in pairs(moves) do
        if not LASTS[move.kind] then moves[key] = nil end
    end
    undo = nil
end
ns.On("MAIL_CLOSED", Moves.EndVisit)
