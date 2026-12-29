-- Held for a character, and Send back (operator, 2026-12-23, pick "Held list + Send back"; a player: "a bank
-- here mail option", to mail an alt what the bank would hold "for temporary storage and have the alt mail
-- them back when I choose").
--
-- What Mailworthy mails the bank alt to be banked there (BA: a profession whose switch is on Alt, a row's
-- Alt, a bank pin) is remembered with the character it came from. Once the bank alt has taken it out of the
-- mail, that many of the item, in whole stacks, stay in its bags: "held for <name>", tagged BH, before its own
-- price rules, professions, pins to bank here and bindings, so storage is never listed, sold or mailed on.
--   * The row's switch, Me | Held: Me releases the item to its normal rule on this character (saved until it
--     is pressed back, or until more of it arrives to be held).
--   * Send back, a toggle at the mailbox for this visit (off again at MAIL_CLOSED, like Return to sender):
--     while it is on, the held stacks are on the Mailing list to the character they are held for ("To:"
--     line, "back to <name>" chip); only Send mails them.
-- Never past a hard keep, a vendor pin or item data not loaded; never more than was recorded; never a split
-- stack. A stack the game merged from two characters' items is held for both and can't be sent back until it
-- is split. Return to sender, while on, takes the held stacks back too, and both ways count off the same
-- record, whatever sent the mail (Mailer's credit, or Blizzard's Send button: LedgerHooks), so nothing is
-- owed twice.
--
-- For sale (operator, 2026-12-28: "If im dragging it to a column please dont block me"): what the player put on the
-- "to be sold" half of the bank alt's board (Moves.SELL) is remembered the same way, and that many stay for the auction
-- house there, before its own professions, pins to bank here and bindings: a binding naming the character it came from
-- would mail it straight back. The row's switch still sends it to a binding, a vendor pin and Return to sender still win.
-- Counted off when it is mailed on, sold to a vendor or by an auction (Auctions.lua), and forgotten after SALE_DAYS.
--
-- Limits: a count, not the stacks themselves: while its auction runs, that many of the same item bought or looted since
-- stay for sale in its place (the row's switch sends them). What is in the bags (what is in the bank alt's bank: Stored.lua
-- shows it at the bank and takes it out to go back), what was
-- mailed since this version, and characters of this account on this realm and faction (another WoW account's saved
-- variables can't be read). A take is seen by LedgerHooks' post-hooks on the mailbox.
--
-- MailworthyDB.held[<holder: Characters.Key>][<owner: Util.NameKey>] = { name, items = { [itemID] = {
--   count, at (held here), out (released),
--   coming = { { count, at, sell, name }, ... } (mailed here, not taken out of the mail yet; `sell`: to be sold),
--   sale = { { count, at, name }, ... } (here, to be sold; `name`: the item's, as an auction's mail says it),
--   away = { { count, at }, ... } (given back, not taken out of the mail there: held again if it returns) } } }
-- A field of its own: the mail ledger's log is pruned. Switch: /mw feature held.
local _, ns = ...

local Held = {}
ns.Held = Held

local Util = ns.Util

Held.FEATURE = "held"
Held.KEY = "held"             -- the row's switch: this place's key (never a binding's: "<profession>|<name>")
Held.LABEL = "Held"
Held.WHAT = "Held items"      -- the "To:" line's note and the mail run's group
Held.REASON = "held here for them"
Held.AWAY_DAYS = 62           -- 30 days with who got it, then 30 more in our own mailbox after it came back
Held.MAIL_DAYS = 30           -- how long the game keeps a mail with an item before it goes back
Held.COMING_DAYS = 31         -- the game returns a mail after 30 days: what is still on its way then isn't
Held.SALE_DAYS = 30           -- as long as an auction's outcome counts (Auctions.DAYS): not sold by then, its own rule again

local back = false -- Send back, this mailbox visit

function Held.On() return ns.Features.On(Held.FEATURE) end

-- The record --------------------------------------------------------------------------------------------

local function store()
    if type(MailworthyDB) ~= "table" then return {} end
    return Util.Store(MailworthyDB, "held")
end

local function myKey()
    local name, realm, faction = ns.Characters.Current()
    if not name or not realm or not faction then return nil end
    return ns.Characters.Key(name, realm, faction)
end

--- This account's other character called `name` on this realm and faction (Characters.Mailable), or nil.
local function ownCharacter(name)
    local key = Util.NameKey(name)
    for _, c in ipairs(key and ns.Characters.Mailable() or {}) do
        if Util.NameKey(c.name) == key then return c end
    end
    return nil
end

--- The items `holder` (a Characters.Key) has for `owner` (a name), or nil; `make`: created when missing.
--- A saved record is data: anything that isn't a table counts as missing.
local function itemsOf(holder, owner, make)
    local who = Util.NameKey(owner)
    if not holder or not who then return nil end
    if make then
        local rec = Util.Store(Util.Store(MailworthyDB, "held", holder), who)
        rec.name = ns.Characters.Clean(owner)
        return Util.Store(rec, "items")
    end
    local owners = store()[holder]
    local rec = type(owners) == "table" and owners[who] or nil
    return type(rec) == "table" and type(rec.items) == "table" and rec.items or nil
end

local function whole(n) return math.max(0, math.floor(tonumber(n) or 0)) end

-- What is in the mail: `coming` (stored) and `away` (given back), a list of { count, at } each, one per stack
-- mailed: a sum with one date let a new mail give an old one its date (Codex review, 2026-12-24). What is too old
-- to be in any mailbox is dropped. And `sale`, here to be sold: the same list, dropped when it is old.
local LASTS = { coming = Held.COMING_DAYS, away = Held.AWAY_DAYS, sale = Held.SALE_DAYS }
local function age(m) return Util.Now() - (tonumber(m.at) or 0) end
local function inMail(e, field)
    local kept, total = {}, 0
    for _, m in ipairs(type(e[field]) == "table" and e[field] or {}) do
        if type(m) == "table" and whole(m.count) > 0 and age(m) <= LASTS[field] * 86400 then
            kept[#kept + 1] = m
            total = total + whole(m.count)
        end
    end
    e[field] = total > 0 and kept or nil
    return total, kept
end
local function mailOut(e, field, n, sell, name)
    local _, kept = inMail(e, field)
    kept[#kept + 1] = { count = n, at = Util.Now(), sell = sell or nil, name = name }
    e[field] = kept
end
-- Up to `n` units off it, the oldest first. `byThem`: the one it was mailed to took it, so it is no older than a
-- mail can wait before the game returns it. `sentAt` (nil: not known): when the mail taken was sent, the entry
-- nearest to it first (a newer mail can be taken before an older one; Codex review, 2026-12-24). Second return: how
-- many of them were to be sold; third: what those were called.
local function takeOff(e, field, n, byThem, sentAt)
    if type(e) ~= "table" then return 0, 0 end
    local used, sell, name = 0, 0, nil
    local _, kept = inMail(e, field)
    local order = {}
    for i, m in ipairs(kept) do
        order[i] = { m = m, i = i, off = sentAt and math.abs((tonumber(m.at) or 0) - sentAt) or 0 }
    end
    table.sort(order, function(a, b)
        if a.off ~= b.off then return a.off < b.off end
        return a.i < b.i
    end)
    for _, o in ipairs(order) do
        local m = o.m
        if not byThem or age(m) <= Held.COMING_DAYS * 86400 then
            local use = math.min(n - used, whole(m.count))
            m.count, used = whole(m.count) - use, used + use
            if m.sell then sell, name = sell + use, m.name or name end
        end
    end
    inMail(e, field)
    return used, sell, name
end

-- An entry with nothing left to say is dropped.
local function tidy(items, itemID)
    local e = items[itemID]
    if type(e) == "table" and whole(e.count) == 0 and inMail(e, "coming") == 0 and inMail(e, "away") == 0
        and inMail(e, "sale") == 0 then
        items[itemID] = nil
    end
end

--- Pure: is a mail with this subject one that stores (Mailer.Subject's for the bank alt: "Mailworthy",
--- "Mailworthy 1/2")? Everything else to a character of this account can only give back: a Mailworthy mail for
--- something ("Mailworthy: Held items"), or one sent by hand. nil: no subject to tell by.
function Held.IsDeposit(subject)
    if type(subject) ~= "string" then return nil end
    return subject:find(ns.Mailer.SUBJECT .. "$") ~= nil or subject:find(ns.Mailer.SUBJECT .. " %d+/%d+$") ~= nil
end

--- Pure: is this verdict one that stores the item on the bank alt (BA by the player's own choice): a bank
--- pin, a row's Alt (saved or not), or a profession whose switch is on Alt. Never what the bank alt gets to
--- sell or to wait for a price or a later phase.
function Held.Stores(r)
    return type(r) == "table" and r.action == "mail" and r.route == "bank" and not r.to
        and (r.pinned == true or r.altPick == true or r.craftBank == true)
end

--- Pure: is this verdict one the player put on the bank alt's board to be sold (Moves.SELL)?
function Held.Sells(r)
    return type(r) == "table" and r.action == "mail" and r.route == "ah" and not r.to and r.moved == ns.Moves.SELL
end

--- Every owner this character has something for: fn(items, name).
local function eachOwner(fn)
    for _, rec in pairs(Util.Table(store()[myKey() or ""])) do
        if type(rec) == "table" and type(rec.items) == "table" then fn(rec.items, rec.name) end
    end
end

-- `n` units of what is for sale here are gone (mailed on, or sold).
local function sold(id, n)
    eachOwner(function(items)
        n = n - takeOff(items[id], "sale", n)
        tidy(items, id)
    end)
end

local function among(names, name)
    for _, one in ipairs(names) do if Util.NameKey(one) == Util.NameKey(name) then return true end end
    return false
end

-- What was held here for `names` went to somebody else (`to`; nil: a vendor), by the player's own move (Moves.lua):
-- held for them no more.
local function movedOn(id, n, names, to)
    for _, name in ipairs(names) do
        local items = not (to and among({ to }, name)) and itemsOf(myKey(), name) or nil
        local e = items and items[id]
        if type(e) == "table" then
            local use = math.min(n, whole(e.count))
            e.count, n = whole(e.count) - use, n - use
            tidy(items, id)
        end
    end
end

--- A vendor bought this stack (Vendor.lua: { itemID, count, heldOf, forSale, vendorPin }): held for nobody any more, and
--- not for sale here (Codex review, 2026-12-28: the next ones looted were still held for who had stored it).
function Held.Vendored(stack)
    local id, n = tonumber(stack.itemID), math.max(1, whole(stack.count))
    if not id then return end
    if stack.heldOf then movedOn(id, n, stack.heldOf) elseif stack.forSale or stack.vendorPin then sold(id, n) end
end

--- A mail the game confirmed. `mail`: { to, attached = { { itemID, count, item } } }: Mailer's own (`item`: the
--- scan's, with its verdict), or one sent with Blizzard's button (no verdict: it stores nothing). What it
--- stores on another of this account's characters is on its way there; what this character held for the
--- recipient is held no more. Returns how many units it recorded and how many it gave back.
function Held.Sent(mail)
    if type(mail) ~= "table" or not mail.to or type(MailworthyDB) ~= "table" then return 0, 0 end
    local stored, given = 0, 0
    local mine = itemsOf(myKey(), mail.to)
    local alt = Held.On() and ownCharacter(mail.to) or nil
    for _, stack in ipairs(mail.attached or {}) do
        local id, count = tonumber(stack.itemID), math.max(1, whole(stack.count))
        local item = type(stack.item) == "table" and stack.item or nil
        local sells = id and alt and Held.Sells(item and item.result)
        local stores = sells or id and alt and Held.Stores(item and item.result)
        -- Another one's stack, put on this one's board, is none of what is held for this one (Codex review, 2026-12-28).
        local theirs = not (item and item.heldOf) or among(item.heldOf, mail.to)
        local e = id and mine and theirs and mine[id]
        local left = count -- not counted off a record yet
        -- What this character stores there is its own: it gives nothing back, and what it had released of the
        -- other one's is used up by it (Codex review, 2026-12-24).
        if type(e) == "table" and whole(e.count) > 0 and (not stores or e.out) and not (item and item.forSale) then
            local n = math.min(count, whole(e.count))
            e.count, left = whole(e.count) - n, count - n
            if e.count == 0 then e.out = nil end
            if not stores then
                given = given + n
                mailOut(e, "away", n)
            end
            tidy(mine, id)
        end
        if id and item and item.heldOf then movedOn(id, left, item.heldOf, mail.to) end
        -- With the feature off a scan doesn't say which stacks were for sale: what is mailed is counted as those.
        if id and (item == nil or item.forSale or not Held.On()) then
            sold(id, left)
        elseif type(e) == "table" and Util.Table(item.result).route == "return" then -- Return to sender took it back
            takeOff(e, "sale", left)
            tidy(mine, id)
        end
        if stores then
            local there = itemsOf(ns.Characters.Key(alt.name, alt.realm, alt.faction), ns.PlayerName(), true)
            local to = Util.Store(there, id)
            mailOut(to, "coming", count, sells, sells and Util.LinkName(item.link) or nil)
            stored = stored + count
        end
    end
    if stored > 0 or given > 0 then
        ns.Log.Add("held", "mail to %s: %d stored there, %d of theirs given back", tostring(mail.to), stored, given)
    end
    if given > 0 then ns.Bags.InputsChanged("held", true) end
    return stored, given
end

--- This character took an item out of a mail (LedgerHooks' confirmed take). `header`: { sender, returned,
--- system, subject, expires (minutes: when it leaves the mailbox) }, `item`: { itemID, count, link, name }. From a
--- character that stored it here: held (or for sale) from now on, up to what that one recorded; what it had released is held
--- again (what was released before is this character's own now). From the bank alt giving it back: it has
--- arrived. This character's own mail coming back: what it stored is no longer on its way, what it gave back is
--- held again (Codex review, 2026-12-24). Returns how many units are held from now on, or no longer on their
--- way.
function Held.Took(header, item)
    if type(header) ~= "table" or type(item) ~= "table" then return 0 end
    if header.system and not header.returned then return 0 end
    local id, count = tonumber(item.itemID), math.max(1, whole(item.count))
    if not id then return 0 end
    local here = itemsOf(myKey(), header.sender) -- what this character has for the other one
    local other = ownCharacter(header.sender)
    local there = other and itemsOf(ns.Characters.Key(other.name, other.realm, other.faction), ns.PlayerName()) or nil
    local e = here and here[id]
    -- Two characters can store on each other, so which of the two this mail was is told by its subject.
    local deposit = Held.IsDeposit(header.subject)
    -- A mail with an item waits 30 days, so when it leaves the mailbox says when it was sent.
    local expires = tonumber(header.expires)
    local sentAt = expires and expires * 60 - Held.MAIL_DAYS * 86400 or nil
    local n, held, sell, name = 0, 0, 0, nil
    if header.returned then
        if deposit ~= false then n = takeOff(there and there[id], "coming", count) end
        if not deposit then held = takeOff(e, "away", count - n) end
    else
        if deposit ~= false then held, sell, name = takeOff(e, "coming", count, true, sentAt) end
        if not deposit then takeOff(there and there[id], "away", count - held, true, sentAt) end
    end
    if sell > 0 then mailOut(e, "sale", sell, nil, Util.LinkName(item.link) or name or item.name) end
    if held > sell then
        e.count, e.out, e.at = (e.out and 0 or whole(e.count)) + held - sell, nil, Util.Now()
    end
    n = n + held
    if here then tidy(here, id) end
    if there then tidy(there, id) end
    if n > 0 then
        ns.Log.Add("held", "%d of item %s from %s's mail%s", n, tostring(id), tostring(header.sender),
            header.returned and " (came back)" or sell > 0 and ": to be sold here" or ": held for them")
        ns.Bags.InputsChanged("held", true)
    end
    return n
end

--- An auction of this character's sold (Auctions.lua): that many of what was here to be sold are gone. By name, all a
--- sale's mail gives: the one it had when it was mailed or taken (the client may not have the item's data now; Codex
--- review, 2026-12-28).
function Held.Sold(name, units)
    local key, left = ns.Auctions.Key(name), units
    if not key then return end
    eachOwner(function(items)
        for id, e in pairs(items) do
            for _, m in ipairs(type(e) == "table" and select(2, inMail(e, "sale")) or {}) do
                if ns.Auctions.Key(m.name) == key then
                    local use = math.min(left, whole(m.count))
                    m.count, left = whole(m.count) - use, left - use
                end
            end
            tidy(items, id)
        end
    end)
end
ns.On("PLAYER_LOGIN", function()
    ns.Auctions.OnChanged(function(kind, name, units)
        if kind == ns.Auctions.SOLD then Held.Sold(name, whole(units)) end
    end)
end)

--- What this character holds: itemID -> { list = { { to, count, at, known }, ... } (the latest first; `known`:
--- a character of this account it can be mailed back to), released = the names of those whose share the row's
--- Me released (theirs is not in `list`), or nil, freed = { [name key] = how many of theirs }, sale = how many are here to
--- be sold, or nil }; nil when it holds nothing or the feature is off. A copy: a scan uses the counts up.
function Held.Current()
    local owners = Held.On() and store()[myKey() or ""] or nil
    if type(owners) ~= "table" then return nil end
    local out
    for _, rec in pairs(owners) do
        local named = type(rec) == "table" and type(rec.name) == "string" and type(rec.items) == "table"
        for id, e in pairs(named and rec.items or {}) do
            local sale = type(e) == "table" and e.sale and inMail(e, "sale") or 0
            if sale > 0 then
                out = out or {}
                out[id] = out[id] or { list = {} }
                out[id].sale = (out[id].sale or 0) + sale
            end
            if type(e) == "table" and whole(e.count) > 0 then
                out = out or {}
                out[id] = out[id] or { list = {} }
                if e.out then
                    out[id].released = out[id].released or {}
                    table.insert(out[id].released, rec.name)
                    out[id].freed = out[id].freed or {}
                    out[id].freed[Util.NameKey(rec.name) or ""] = whole(e.count)
                else
                    table.insert(out[id].list, { to = rec.name, count = whole(e.count), at = tonumber(e.at) or 0,
                        known = ownCharacter(rec.name) ~= nil })
                end
            end
        end
    end
    for _, h in pairs(out or {}) do
        if h.released then table.sort(h.released) end
        table.sort(h.list, function(a, b)
            if a.at ~= b.at then return a.at > b.at end
            return a.to < b.to
        end)
    end
    return out
end

--- Does this character hold anything (the bag tags then draw on a main that never sent too)? Asked for
--- every bag button drawn: it builds nothing.
function Held.Any()
    if not Held.On() then return false end
    for _, rec in pairs(Util.Table(store()[myKey() or ""])) do
        for _, e in pairs(type(rec) == "table" and type(rec.items) == "table" and rec.items or {}) do
            if type(e) == "table" and whole(e.count) > 0 then return true end
        end
    end
    return false
end

--- For /mw report: how many items are held and are on their way here, and for how many characters.
function Held.Describe()
    if not Held.On() then return "off" end
    local owners, items, coming, sale = 0, 0, 0, 0
    for _, rec in pairs(Util.Table(store()[myKey() or ""])) do
        local any = false
        for _, e in pairs(type(rec) == "table" and type(rec.items) == "table" and rec.items or {}) do
            if type(e) == "table" then
                if whole(e.count) > 0 then items, any = items + 1, true end
                if inMail(e, "coming") > 0 then coming, any = coming + 1, true end
                if inMail(e, "sale") > 0 then sale, any = sale + 1, true end
            end
        end
        if any then owners = owners + 1 end
    end
    return string.format("%d item(s) held, %d on the way, for %d character(s), send back %s%s", items, coming, owners,
        Held.SendingBack() and "on" or "off", sale > 0 and string.format(", %d to be sold here", sale) or "")
end

--- The row's switch: Me (`out`: released, its normal rule) or Held. Not while a send runs (what is on its way
--- was previewed). Returns true when it was saved.
function Held.Release(itemID, out)
    if ns.Mailer.Busy() then return false end
    local any = false
    for _, rec in pairs(Util.Table(store()[myKey() or ""])) do
        local e = type(rec) == "table" and type(rec.items) == "table" and rec.items[itemID] or nil
        if type(e) == "table" and whole(e.count) > 0 then
            e.out, any = out and true or nil, true
        end
    end
    if any then
        ns.Log.Add("held", "item %s %s", tostring(itemID), out and "released to its normal rule" or "held again")
        ns.Bags.InputsChanged("held")
    end
    return any
end

--- What `name` mailed here some other way than to be held (to be sold, by hand: the mail ledger says so) is held for them
--- from now on, `n` of it: the player took it out of this bank to send it back (Stored.lua). What was released before is
--- this character's own, as when more is stored (Held.Took); what of theirs was here to be sold is to go back instead, so
--- that many are for sale no more (Codex review, 2026-12-29: the next ones bought stood on the auction house's board).
--- Returns what takes all of that back, or nil: nobody to hold it for.
function Held.Claim(itemID, name, n)
    local items = Held.On() and whole(n) > 0 and ownCharacter(name) and itemsOf(myKey(), name, true) or nil
    if not items then return nil end
    local e = Util.Store(items, itemID)
    local count, out, at, now = whole(e.count), e.out, e.at, Util.Now()
    local sale = {} -- what comes off it, by the entries it comes off
    for i, m in ipairs(select(2, inMail(e, "sale"))) do sale[i] = { m = m, count = whole(m.count) } end
    takeOff(e, "sale", whole(n))
    e.count, e.out, e.at = (out and 0 or count) + whole(n), nil, now
    ns.Log.Add("held", "%d of item %s: held for %s, taken out of the bank to go back", whole(n), tostring(itemID), tostring(name))
    ns.Bags.InputsChanged("held", true)
    return function()
        if items[itemID] ~= e then return end -- all of it was mailed back meanwhile
        local left = math.min(whole(n), whole(e.count)) -- of these, still here
        e.count = whole(e.count) - left
        if out and e.count == 0 then e.count, e.out = count, true end
        if e.at == now then e.at = at end -- who stored it last comes first, as before (Codex review, 2026-12-29)
        local _, kept = inMail(e, "sale")
        for _, s in ipairs(sale) do
            local use = math.min(left, s.count - whole(s.m.count))
            if use > 0 then
                kept[#kept + 1], left = { count = use, at = s.m.at, name = s.m.name }, left - use
            end
        end
        table.sort(kept, function(a, b) return (tonumber(a.at) or 0) < (tonumber(b.at) or 0) end)
        e.sale = #kept > 0 and kept or nil
        tidy(items, itemID)
        ns.Bags.InputsChanged("held", true)
    end
end

--- The key of a row of stacks held for `names` (Routes.PickKey), of its own beside the rest of that item.
function Held.RowKey(link, names)
    return tostring(link) .. "#held:" .. (#names > 1 and "" or tostring(Util.NameKey(names[1])))
end

-- Send back ---------------------------------------------------------------------------------------------

function Held.SendingBack() return back and Held.On() end

function Held.SetBack(value)
    back = value == true
    ns.Log.Add("held", "send back %s", back and "on" or "off")
    ns.Bags.InputsChanged("send back")
end

ns.On("MAIL_CLOSED", function()
    if back then Held.SetBack(false) end
end)

-- The scan (Bags.Evaluate) --------------------------------------------------------------------------------

--- Which of `slots` ({ bag, slot, count }) are held, from `list` (Held.Current's, used up in place as
--- Returns.Split does): whole stacks, the biggest first, never past what was recorded. Returns the parts
--- ({ to, known, slots, count }), the stacks merged from several characters' items ({ names, slots, count })
--- or nil, and the slots left over.
function Held.Split(slots, list)
    local known = {}
    for _, o in ipairs(list) do known[o.to] = o.known end
    local parts, left = ns.Returns.Split(slots, list)
    for _, p in ipairs(parts) do p.known = known[p.to] end
    local total, names = 0, {}
    for _, o in ipairs(list) do
        if o.count > 0 then
            total = total + o.count
            names[#names + 1] = o.to
        end
    end
    if #names < 2 then return parts, nil, left end
    -- Fits no one character's count, but all of theirs together: a merged stack.
    local mixed, rest = { names = names, slots = {}, count = 0 }, {}
    local bySize = {}
    for _, s in ipairs(left) do bySize[#bySize + 1] = s end
    table.sort(bySize, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
    local taken = {}
    for _, s in ipairs(bySize) do
        if s.count <= total then
            taken[s], total, mixed.count = true, total - s.count, mixed.count + s.count
            local n = s.count
            for _, o in ipairs(list) do
                local use = math.min(n, o.count)
                o.count, n = o.count - use, n - use
            end
        end
    end
    for _, s in ipairs(left) do table.insert(taken[s] and mixed.slots or rest, s) end
    return parts, #mixed.slots > 0 and mixed or nil, rest
end

local function firstName(name) return tostring(name):match("^(%S+)") or tostring(name) end

--- Pure: "Ann", "Ann and Bob": who a row is held for, in its reason.
function Held.Names(names)
    local out = {}
    for i, name in ipairs(names) do out[i] = firstName(name) end
    return Util.ListText(out, "nobody")
end

--- Pure: the verdict that keeps stacks held for `names`; `mixed`: one stack of several characters' items.
function Held.Keep(item, names, mixed)
    return ns.Valuation.Keep(ns.Valuation.K.heldFor, { heldFor = names, mixed = mixed or nil,
        vendor = (tonumber(item.vendor) or 0) * (item.count or 1) },
        Held.Names(names) .. (mixed and " (a merged stack: split it to send it back)" or ""))
end

--- The stacks of `slots` that are here to be sold, of `left` units (Held.Current's `sale`), whole stacks, never more:
--- { slots } or nil, the slots left over, and the units left.
function Held.SplitSale(slots, left)
    local list = { { to = "", count = left or 0 } }
    local parts, rest = ns.Returns.Split(slots, list)
    return parts[1] and parts[1].slots or nil, rest, list[1].count
end

--- The verdict of what is here to be sold: for the auction house, as what is worth listing on the bank alt.
function Held.Sale(item, settings, price)
    local r = ns.Routes.ToAuction(item, settings, price)
    r.forSale, r.sell, r.reason = true, nil, "auction house: you sent it here to be sold"
    return r
end

--- Pure: the verdict that mails held stacks back to `to`: a return (its chip, tag and subject), its own group.
function Held.Result(to, stacks, settings)
    return { action = "mail", route = "return", to = to, sendBack = true, what = Held.WHAT, reason = Held.REASON,
        postage = (settings and settings.postage or 0) * stacks }
end

--- Pure: the Held place on a row's switch, beside the item's own rule (Me); `names`: who it is held for.
function Held.Choice(names)
    return { key = Held.KEY, held = true, scope = "held", label = Held.LABEL, names = names }
end
