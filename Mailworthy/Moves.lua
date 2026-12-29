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
-- (Moves.Apply). Where Mailworthy's own rules would have the item doesn't hold it (operator, 2026-12-28: "why am i still
-- getting blocked from recategorizing an item? If im dragging it to a column please dont block me"): not a binding
-- naming this character, a failed price call, no price source, another player having mailed it here, nor that it is
-- held here for somebody else. It does go past a pin, for the visit; the pin stays. What is left (Moves.Refused):
--   never a hard keep or item data not loaded, and Return to sender still wins while it is on (Bags splits its share
--   off first); these can't be picked up at all (Board.WhyFixed);
--   a soulbound item goes by no mail and to no auction house, but to the vendor, this character's bank and its bags as
--   any item does (Moves.OnlyBound; operator, 2026-12-29: "Mail being refused is fine, since they're soulbound, but I
--   should still be able to move them from vendor to bank or my bags");
--   a person is one of Moves.People and nobody else, asked again at every scan: a name that has left that list, or
--   whose board the player skipped this visit, gets nothing. To the bank alt only while it takes this visit's mail;
--   to the vendor only what a vendor buys.
-- What goes to the bank alt stays there for what it was put down as (Held.lua): banked, held for this character; to be
-- sold, for sale. Without that a binding naming this character would have mailed it straight back.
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

--- Pure: is this item soulbound and held by nothing else (no quest, no lock, no tool...), pinned for the vendor or
--- not? `own`: its own verdict (default: the scan's).
function Moves.OnlyBound(item, own)
    own = own or item.own or item.result or {}
    return item.bound == true and (own.onlyBound == true or own.vendorPin == true)
end
local STAYS = { [Moves.VENDOR] = true, [Moves.BANK] = true, [Moves.BAGS] = true } -- the places no mail is needed for

--- Pure but for the bindings' recipients: why this item can't be moved to `move` ({ kind, to }), in the
--- player's words, or nil when it can. `c`: own (the item's own verdict), price, settings, routes,
--- people (Moves.People), hold (why the bank alt takes nothing: Bags.HoldReason). Only what the game doesn't do, what
--- the player set themselves (a lock, Skip once), and nobody to mail it to.
function Moves.Refused(item, move, c)
    local V = ns.Valuation
    if Moves.OnlyBound(item, c.own) then
        if not STAYS[move.kind] then return "it is soulbound" end
    elseif V.HardKeep(c.own) or V.Unmailable(c.own) or item.bound then
        return tostring(c.own and c.own.reason or "it stays")
    end
    if move.kind == Moves.BAGS then return nil end
    -- What this character holds for another one (Bags' takeHeld: item.heldOf): put anywhere but with who stored it, it
    -- is released for this visit.
    if move.kind == Moves.KEEP then
        for _, name in ipairs(item.heldOf or item.releasedOf or {}) do
            if Util.NameKey(name) == Util.NameKey(move.to) then return nil end
        end
        return "they didn't store it here"
    end
    if move.kind == Moves.PERSON and Moves.GoesBack(item, move.to) then
        return not item.heldKnown and "no character of yours here any more" or nil
    end
    if move.kind == Moves.LIST and not ns.Config.IsBankAltHere() then return "only your bank alt lists here" end
    if item.vendor == nil then return "its details aren't loaded yet" end
    if move.kind == Moves.VENDOR then
        return item.vendor <= 0 and "no vendor buys it" or nil
    elseif move.kind == Moves.BANK or move.kind == Moves.LIST then
        return nil
    end
    if move.kind == Moves.PERSON then
        return not Moves.Person(c.people, move.to) and "they have no board any more" or nil
    end
    return c.hold and tostring(c.hold) or nil -- to the bank alt
end

--- Pure: is a move of this item to `to` what Send back does: held here for them, and for nobody else in one stack?
function Moves.GoesBack(item, to)
    return item.heldOf ~= nil and not item.heldMixed and Util.NameKey(item.heldOf[1]) == Util.NameKey(to)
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
    if pin == ns.Pins.HERE then copy.bound = nil end -- (a pin made by hand doesn't bank a soulbound item; this move does)
    return ns.Valuation.Evaluate(copy, c.price, c.settings)
end

--- The verdict of the player's move for this item in this scan, or nil when it isn't allowed (any more): the
--- item then follows the rules it had. `c` as Moves.Refused's, and choices (the row's: Routes.Choices, a
--- payback, a food's or a bag's character) with resultOf(choice): a person one of them already mails to
--- gets it that way, so a guild rule's mail still counts for the guild and a payback still pays back.
function Moves.Apply(item, move, c)
    move.held = Moves.Refused(item, move, c) -- (Moves.CountStays)
    if move.held then return nil end
    local r
    if move.kind == Moves.PERSON and Moves.GoesBack(item, move.to) then -- as Send back mails it (Held.Result), this item only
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
    r.moved, r.picked, r.quiet = move.kind, true, move.quiet
    return r
end

local function set(key, move)
    moves[key] = move
    ns.Bags.InputsChanged("move")
end

-- `move` for an item: the same for all, or what a function says of each.
local function moveFor(move, item)
    if type(move) == "function" then return move(item) end
    return move
end

-- What a move was made on, to tell when it has left the bags (`gone`): its link, and for a share of a spare
-- bag's stacks (item.pickKey: the same link has more than one row) how many slots that link fills. A soulbound item is
-- counted apart from another of its link that isn't (`at`, Bags.Links).
local function seen(item)
    local at = item.bound and item.pickKey or nil
    return { itemID = item.itemID, link = item.link, at = at,
        slots = item.pickKey and not at and (ns.Bags.Links()[item.link] or 0) or nil }
end

--- Put valued items somewhere for this visit: `move` = { kind, to, quiet (Habits doesn't count it) }, or nil for
--- back on their own rule. Not while a send runs. `move` may be a function that says it for each item. Returns how many were set; the last
--- one can be taken back (Moves.Undo), with the one before it when this goes `on` with that one (the rest of a kind).
function Moves.Set(items, move, text, goesOn)
    if ns.Mailer.Busy() then return 0 end
    local last = goesOn and undo or nil
    local before, on, n = {}, {}, 0
    for _, item in ipairs(items) do
        local key = ns.Routes.PickKey(item)
        if key then
            local it, to = seen(item), moveFor(move, item)
            before[#before + 1], on[#on + 1] = { key, moves[key] }, it
            moves[key] = to and { kind = to.kind, to = to.to, quiet = to.quiet, item = it } or nil
            n = n + 1
            ns.Log.Add("moves", "%s: %s%s, this visit", tostring(item.link), to and to.kind or "its own rule",
                to and to.to and (" " .. to.to) or "")
        end
    end
    if n == 0 then return 0 end
    for _, it in ipairs(last and last.items or {}) do on[#on + 1] = it end
    undo = { text = text, back = function()
        for _, b in ipairs(before) do moves[b[1]] = b[2] end
        if last then last.back() end
    end, items = on }
    ns.Bags.InputsChanged("move")
    return n
end

--- Taken out of this character's bank to go back to who stored it (Stored.lua): each is mailed to them at the next
--- mailbox, as Send back mails it, once. `list`: { { itemID, link, to }, ... }; `more`: undone with it. Returns how many.
function Moves.Returning(list, text, more)
    local items = {}
    for i, one in ipairs(list) do
        items[i] = { itemID = one.itemID, link = one.link, to = one.to, pickKey = ns.Held.RowKey(one.link, { one.to }) }
    end
    local n = Moves.Set(items, function(item) return { kind = Moves.PERSON, to = item.to, quiet = true } end, text)
    if n > 0 and more then
        local back = undo.back
        undo.back = function() back(); more() end
    end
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

-- One item, one rule: what was saved for this item before (a pin, a side on this character, a binding of its own) goes
-- with the new one, and Undo brings it back; a pin or a side the player set since is theirs, and stays (Codex review,
-- 2026-12-26). `save` as an offer's.
local function pinOf(id) return type(MailworthyDB.pins) == "table" and MailworthyDB.pins[id] or nil end
local function instead(item, save)
    return function()
        local id, link = item.itemID, item.link
        local pin, where, routes = ns.Pins.Kind(id), ns.BankWhere.Entry(id), ns.Routes.DropItem(id)
        local back = save()
        if not back then
            if routes then routes() end
            return nil
        end
        local newPin, newWhere = pinOf(id), ns.BankWhere.Entry(id)
        return function()
            local pinned, sided = pinOf(id) == newPin, ns.BankWhere.Entry(id) == newWhere
            back()
            if routes then routes() end
            if pinned and ns.Pins.Kind(id) ~= pin then ns.Pins.Set(id, link, pin, "Leather board (undo)") end
            if sided and ns.BankWhere.Entry(id) ~= where then ns.BankWhere.Restore(id, where) end
        end
    end
end

--- Does a binding naming this character take this item? It keeps its kind here before any binding to somebody else
--- (Routes.Takers), so one saved beside it would do nothing: Always isn't offered for a player then. The move itself goes.
function Moves.BoundHere(item)
    for _, r in ipairs(ns.Routes.List()) do
        if ns.Routes.IsMe((ns.Routes.Recipient(r))) and ns.Routes.Matches(r, item, false) then return true end
    end
    return false
end

--- "All Alchemy materials to Bob", as an offer (Moves.AlwaysOffer), or nil: for no profession's material, a binding
--- that is there already, or an item that binding wouldn't take from here (this character's own use, a pin, a binding
--- to somebody else).
function Moves.AllOffer(item, to)
    local p = Moves.ProfessionOf(item)
    if not p or ns.Routes.Get(ns.Routes.Key(p.id, to)) then return nil end
    local own, rule = item.own or item.result or {}, item.ruled or item.result or {}
    if own.neededBy or own.best or own.food or own.spareBag or own.pinned or own.sellPin or Moves.BoundHere(item) then return nil end
    if rule.to and not rule.once then return nil end
    local what = ns.Routes.What({ profession = p.id })
    return { text = "all " .. what, short = what, profession = p, habit = ns.Habits.Key("p" .. p.id, { kind = Moves.PERSON, to = to }),
        saved = string.format("From now on %s gets your %s.", tostring(to), what),
        tip = string.format("A binding: %s gets your %s from now on, as one made under Mail routing.", tostring(to), what),
        save = function()
            local route = ns.Routes.Add(to, p.id)
            return route and function() ns.Routes.Remove(route.key) end or nil
        end }
end

-- "Just this item, always to Bob": a binding for the item (Routes.AddItem). For all the account's characters, except
-- one this character would keep for itself: that one is this character's only (Routes.Divert).
local function itemOffer(item, to)
    local own = item.own or item.result or {}
    local scope = (own.neededBy or own.best or own.food or own.spareBag) and "character" or "account"
    local id, name = item.itemID, ns.Locks.NameOf(item.itemID, item.link)
    local key = ns.Routes.Key("item:" .. tostring(id), to)
    if ns.Routes.Get(key) then return nil end
    return { text = "this item", saved = string.format("From now on %s gets your %s.", tostring(to), name),
        tip = string.format("A binding for one item: %s goes to %s from now on, whatever its price, %s.", name, tostring(to),
            scope == "character" and "from this character" or "from every character of yours"),
        save = instead(item, function()
            local route = ns.Routes.AddItem(to, id, item.link, scope)
            if not route then return nil end
            if ns.Pins.Kind(id) then ns.Pins.Set(id, item.link, nil, "Leather board") end
            if ns.BankWhere.Entry(id) then ns.BankWhere.Set(id, nil, item.link, nil, "Leather board") end
            return function() ns.Routes.Remove(route.key) end
        end) }
end

--- What Always would save for an item where the move put it: { text, saved (what the line says then), tip, habit (what
--- to stop counting, Habits.lua), save = fn() -> undo fn or nil }, or nil when there is nothing to save. To a player
--- there can be two, to choose from: ask = { to, just = (this item), all = (all its profession uses) }.
--- Every rule is one the player can see and take off elsewhere: a binding (Mail routing), a pin (Pinned items), the
--- lock, Here / Alt on what a profession keeps.
function Moves.AlwaysOffer(item, move)
    if not item or not move or not item.itemID then return nil end
    local offer = Moves.OfferFor(item, move)
    if offer then offer.habit = offer.habit or ns.Habits.Key(item.itemID, move) end
    return offer
end

function Moves.OfferFor(item, move)
    local id, link = item.itemID, item.link
    local name = ns.Locks.NameOf(id, link)
    local function pin(kind, side)
        return instead(item, function()
            ns.Pins.Set(id, link, kind, "Leather board")
            local entry = ns.BankWhere.Entry(id)
            if (entry and entry.where) ~= side then ns.BankWhere.Set(id, side, link, nil, "Leather board") end
            return function() end -- (instead: puts back what was there)
        end)
    end
    -- Held for another character: released (saved), when that leads its own rule to where it was put.
    if item.heldOf and (move.kind == Moves.BANK or move.kind == Moves.LIST) then
        local Model = ns.BoardModel
        if Model.PlaceOf(item, item.own) ~= Model.PlaceOfMove(move) then return nil end
        return { text = "released", saved = name .. " is this character's own now.", save = function()
            return ns.Held.Release(id, true) and function() ns.Held.Release(id, false) end or nil
        end }
    end
    if item.heldOf or move.kind == Moves.KEEP then return nil end
    local function where(side)
        return instead(item, function()
            local own = not item.spike and item.bankRow or nil
            local ok = ns.BankWhere.Set(id, side ~= own and side or nil, link, item.bankFor and item.bankFor.id, "Leather board")
            return ok and function() end or nil
        end)
    end
    if move.kind == Moves.VENDOR then
        -- A pin doesn't sell what another player mailed here (Vendor.Items), only this move does (Codex review, 2026-12-28).
        if ns.Vendor.OwedNames()[id] then return nil end
        return { text = "to the vendor", saved = name .. " is for the vendor from now on.", save = pin(ns.Pins.VENDOR),
            tip = "A vendor pin: it stays for the vendor (V), on every character." }
    end
    if move.kind == Moves.SELL or move.kind == Moves.LIST then
        if type(item.price) ~= "table" then return nil end -- no price source: that pin would do nothing (Valuation)
        return { text = "sell it", saved = name .. " is for the auction house from now on.", save = pin(ns.Pins.SELL),
            tip = "An auction pin: it goes to your bank alt to be sold (AH), from every character." }
    end
    if move.kind == Moves.BAGS then
        return { text = "locked", saved = name .. " is locked: it stays in your bags.", save = function()
            if ns.Locks.IsItemLocked(id) then return nil end
            return ns.Locks.SetItems({ { itemID = id, link = link } }, true, "Leather board")
        end, tip = "Locks it: it is never mailed, sold or banked until you unlock it." }
    end
    -- What a profession keeps is remembered on this character (BankWhere); anything else is a bank pin, and which bank
    -- this character uses for it is remembered with it where its own setting says the other (Pins.HereFor, Bags' `alt`).
    local crafted = item.bankRow and item.bankFor
    if move.kind == Moves.BANK and item.bound then return nil end -- a bank pin does nothing for a soulbound item (Valuation)
    if move.kind == Moves.BANK then
        return { text = "banked here", saved = name .. " goes in this character's bank from now on.",
            save = crafted and where(ns.Routes.HERE)
                or pin(ns.Pins.BANK, not ns.Pins.HereBecause() and ns.BankWhere.HERE or nil),
            tip = crafted and "Remembered for this item, on this character." or "A bank pin: it goes in this character's bank (BH)." }
    end
    if move.kind == Moves.HOLD then
        return { text = "banked there", saved = name .. " goes to your bank alt to be banked from now on.",
            save = crafted and where(ns.Routes.ALT)
                or pin(ns.Pins.BANK, ns.Pins.HereBecause() == "setting" and ns.BankWhere.ALT or nil),
            tip = crafted and "Remembered for this item, on this character." or "A bank pin: your bank alt keeps it (BA)." }
    end
    if move.kind ~= Moves.PERSON or Moves.BoundHere(item) then return nil end
    local just, all = itemOffer(item, move.to), Moves.AllOffer(item, move.to)
    if just and all then return { text = "...", ask = { to = move.to, just = just, all = all } } end
    return just or all
end

--- The same for several items that went to one place: one rule each, or all their profession uses; what a profession
--- keeps, moved to a bank as a whole (`whole`: every one of them in the bags), sets that profession's switch.
function Moves.AlwaysMany(items, move, whole)
    if #items == 1 then return Moves.AlwaysOffer(items[1], move) end
    local craft, sameCraft, sameKind = items[1].bankFor, true, true
    local all = move.kind == Moves.PERSON and Moves.AllOffer(items[1], move.to) or nil
    local kind = all and all.profession.id
    local offers = {}
    for _, item in ipairs(items) do
        sameCraft = sameCraft and craft ~= nil and item.bankFor ~= nil and item.bankFor.id == craft.id
        if kind then
            local p = Moves.ProfessionOf(item)
            sameKind = sameKind and p ~= nil and p.id == kind
        end
        local offer = Moves.AlwaysOffer(item, move)
        if offer then offers[#offers + 1] = offer.ask and offer.ask.just or offer end
    end
    if whole and sameCraft and (move.kind == Moves.BANK or move.kind == Moves.HOLD) then
        local mode = move.kind == Moves.BANK and "here" or "alt"
        return { text = "all " .. tostring(craft.name), saved = string.format("All %s: %s on this character, new items too.",
            tostring(craft.name), mode == "here" and "Here" or "Alt"),
            tip = string.format("Sets %s to %s in Settings, so what you loot later follows it.", tostring(craft.name),
                mode == "here" and "Here" or "Alt"),
            save = function()
                local undone = ns.Config.SetProfessionMode(craft.id, mode, "Leather board")
                return undone and function() ns.Config.RestoreProfessionMode(undone) end or nil
            end }
    end
    if #offers == 0 then return sameKind and all or nil end
    local each = { text = string.format("%d items", #offers), saved = string.format("%d items go there from now on.", #offers),
        tip = "One rule for each of them. " .. tostring(offers[1].tip or ""), save = function()
            local backs = {}
            for _, offer in ipairs(offers) do backs[#backs + 1] = offer.save() end
            if #backs == 0 then return nil end
            return function() for i = #backs, 1, -1 do backs[i]() end end
        end }
    if all and sameKind then return { text = "...", ask = { to = move.to, just = each, all = all, many = true } } end
    return each
end

--- Press Always: save it. Returns true when a rule was made; Undo takes that rule back (the move stays).
function Moves.Always(offer)
    if not offer or offer.ask or ns.Mailer.Busy() then return false end
    local back = offer.save()
    if not back then return false end
    local count = ns.Habits.Forget(offer.habit)
    ns.Log.Add("moves", "always: %s", offer.text)
    undo = { text = offer.saved or ("Saved: " .. offer.text .. "."), back = function() back(); count() end, always = true }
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
    local now = links[it.at or it.link] or 0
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

--- The visit is over (the mailbox, the vendor's window or the bank's closed): where the player left what stays counts
--- as one visit's move of it (Habits.lua); what was mailed was counted when it went.
function Moves.CountStays()
    for _, move in pairs(moves) do
        -- Not one a lock or anything else held where it was (Codex review, 2026-12-26).
        local went = not move.held and not ns.Locks.IsItemLocked(move.item.itemID)
        if went and (LASTS[move.kind] or move.kind == Moves.BAGS) and not move.counted then
            move.counted = true
            ns.Habits.Count(move.item, move)
        end
    end
    ns.Habits.EndVisit()
end

--- A stack is about to be sold or banked: returns what counts the move that put it there, if one did (its habit,
--- Habits.lua). Asked before, since the move is over as soon as the item has left the bags; called once it went.
function Moves.Doing(kind, itemID)
    local on
    for _, move in pairs(moves) do
        if move.kind == kind and move.item.itemID == itemID then on = move end
    end
    return function()
        if not on or on.counted then return end
        on.counted = true
        ns.Habits.Count(on.item, on)
    end
end

--- The mailbox closed: moves by mail and to the bags are over; the vendor's and the bank's wait for them.
function Moves.EndVisit()
    Moves.CountStays()
    for key, move in pairs(moves) do
        if not LASTS[move.kind] then moves[key] = nil end
    end
    undo = nil
end
ns.On("MAIL_CLOSED", Moves.EndVisit)
