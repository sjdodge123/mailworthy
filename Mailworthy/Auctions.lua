-- This account's own auctions: how often each item sold, how often it came back expired (operator,
-- 2026-12-03: "when an auction expires we get a message back from the ah saying it expired, can we keep a
-- tracker of how many times we posted an item and had it expire and then change our recommendation of ah
-- vs V based on that data?"; docs/ALGORITHM-RESEARCH.md 9).
--
-- What is counted, and when: a finished auction is one mail from the auction house, counted once, when
-- its money or its item is taken (the mail ledger's take hooks, LedgerHooks.lua: confirmed by
-- MAIL_SUCCESS, never on MAIL_FAILED), so a mail left in the inbox over several visits is never counted
-- twice:
--   sold     a sale invoice (GetInboxInvoiceInfo's type "seller"; Blizzard's MailFrame.lua) whose money
--            was taken. Never the pending one ("seller_temp_invoice": no money yet), never a purchase;
--   expired  a system mail without an invoice whose subject is the game's own AUCTION_EXPIRED_MAIL_SUBJECT
--            ("Auction expired: %s") and whose item was taken. A cancelled auction has another subject and
--            isn't counted: the player took it down, the market didn't.
-- "Posted" is sold + expired: nothing is hooked at the auction house.
--
-- The store (MailworthyDB.auctions, account-wide: the bank alt takes the mail, every character's
-- verdicts read it): [realm|faction][item name, lower case] = { name, id (the item ID an expiry showed),
-- days = { [day] = { s, e (mails), su, eu (units) } } }. By name, because a sale invoice names its item
-- and nothing else. An outcome is remembered DAYS days (operator's pick: "30 days").
--
-- It decides nothing itself: Bags hands an item's counts to Valuation (`item.auctions`, Valuation.Own).
-- The expiry subject is a game string Blizzard's Forever source doesn't list (README "Beta unknowns"):
-- without it no expiry can be told, sales alone would make every item look like it always sells, and so
-- nothing is handed to the verdicts at all (Auctions.Tracking). Switch: /mw feature auctionHistory.
local _, ns = ...

local Auctions = {}
ns.Auctions = Auctions

local Util = ns.Util

Auctions.DAYS = 30
Auctions.SUBJECT = "AUCTION_EXPIRED_MAIL_SUBJECT" -- the global string's name
Auctions.SOLD, Auctions.EXPIRED = "sold", "expired"

function Auctions.On() return ns.Features.On("auctionHistory") end

--- Pure: the day number of a unix time (whole days).
function Auctions.Day(at)
    return math.floor((tonumber(at) or 0) / 86400)
end

--- Pure: the key an item's name is stored under (trimmed, lower case), or nil.
function Auctions.Key(name)
    if type(name) ~= "string" then return nil end
    local key = name:gsub("^%s+", ""):gsub("%s+$", ""):lower()
    return key ~= "" and key or nil
end

--- Pure: the item named by a mail subject built from `format` ("Auction expired: %s", or a locale's
--- "%1$s"), or nil when the subject isn't one. No format (the client has no such string): nil.
function Auctions.ItemInSubject(subject, format)
    if type(subject) ~= "string" or type(format) ~= "string" or format == "" then return nil end
    local marked, slots = format:gsub("%%%d?%$?s", "\1")
    if slots ~= 1 then return nil end
    local pattern = marked:gsub("[%(%)%.%%%+%-%*%?%[%]%^%$]", "%%%0"):gsub("\1", "(.+)")
    return subject:match("^" .. pattern .. "$")
end

--- The game's subject format for an expired auction, or nil.
function Auctions.SubjectFormat()
    local format = rawget(_G, Auctions.SUBJECT)
    return type(format) == "string" and format ~= "" and format or nil
end

--- Can an expiry be told from any other mail on this client? Only then is anything counted or read.
function Auctions.Tracking()
    return Auctions.On() and Auctions.SubjectFormat() ~= nil
end

--- Pure: what a taken mail says about an auction: SOLD (the money of a sale invoice), EXPIRED (the item
--- of an expiry mail), or nil. `h`: { subject, system, returned, cod, invoice (GetInboxInvoiceInfo's
--- type) }; `take`: { money } or { item }.
function Auctions.Kind(h, take, format)
    if type(h) ~= "table" or type(take) ~= "table" then return nil end
    if h.returned or (tonumber(h.cod) or 0) > 0 then return nil end
    if take.money ~= nil then
        return h.invoice == "seller" and (tonumber(take.money) or 0) > 0 and Auctions.SOLD or nil
    end
    if take.item and h.invoice == nil and h.system and Auctions.ItemInSubject(h.subject, format) then
        return Auctions.EXPIRED
    end
    return nil
end

--- This realm and faction's store (created on first use).
function Auctions.Store()
    return Util.Store(Util.Store(MailworthyDB, "auctions"), (Util.RealmKey()))
end

local changed = Util.Signal("auction history")
--- Listen: fn(kind, name, units) after an outcome was counted.
Auctions.OnChanged = changed.Add

--- Count one finished auction of `name`: `kind` SOLD or EXPIRED, `count` units, `itemID` when known.
--- `more`: more units of an auction already counted (another stack of the same mail): no new auction.
--- Returns the item's entry, or nil (nothing counted: the switch off, no name, no such kind).
function Auctions.Record(kind, name, count, itemID, at, more)
    local key = Auctions.Key(name)
    if not Auctions.Tracking() or not key or (kind ~= Auctions.SOLD and kind ~= Auctions.EXPIRED) then return nil end
    local entry = Util.Store(Auctions.Store(), key)
    entry.name = name
    entry.id = tonumber(itemID) or entry.id
    local day = Util.Store(Util.Store(entry, "days"), Auctions.Day(at or Util.Now()))
    local units = math.max(1, math.floor(tonumber(count) or 1))
    local mails = more and 0 or 1
    if kind == Auctions.SOLD then
        day.s, day.su = (tonumber(day.s) or 0) + mails, (tonumber(day.su) or 0) + units
    else
        day.e, day.eu = (tonumber(day.e) or 0) + mails, (tonumber(day.eu) or 0) + units
    end
    ns.Log.Add("auctions", "%s%s: %s x%d", kind, more and " (same mail)" or "", tostring(name), units)
    changed.Fire(kind, name, units)
    -- A scan reads it (Bags `value`): the bag tags are read again at their next use.
    if ns.Bags and ns.Bags.InputsChanged then ns.Bags.InputsChanged("auctions", true) end
    return entry
end

-- One expired auction, several stacks: a commodity comes back as one mail with a stack per attachment
-- (Codex review, 2026-12-03: each attachment counted an expiry). The mail being emptied, per sender,
-- subject and item: the attachment slots taken so far. A slot not yet taken is another stack of the
-- same mail; a slot taken before is the next mail with that subject (its twin, posted with it). Per
-- mailbox visit: a mail emptied over two visits counts twice.
local emptying = {}

--- Is this take another stack of a mail whose expiry was already counted this visit? Marks the slot.
local function sameMail(h, take, key)
    local id = table.concat({ tostring(h.sender), tostring(h.subject), key }, "|")
    local slot = tonumber(take.slot) or 1
    local slots = emptying[id]
    if slots and not slots[slot] then
        slots[slot] = true
        return true
    end
    emptying[id] = { [slot] = true }
    return false
end

--- A mail's money or item was taken (LedgerHooks' commit, once per take the game confirmed): count it
--- when it is an auction's outcome. Returns the kind counted, or nil.
function Auctions.Took(h, take)
    if not Auctions.Tracking() then return nil end
    local kind = Auctions.Kind(h, take, Auctions.SubjectFormat())
    if kind == Auctions.SOLD then
        if not Auctions.Record(kind, h.invoiceItem, h.invoiceCount) then return nil end
    elseif kind == Auctions.EXPIRED then
        local name = take.item.name or Util.LinkName(take.item.link)
            or Auctions.ItemInSubject(h.subject, Auctions.SubjectFormat())
        local key = Auctions.Key(name)
        if not key then return nil end
        if not Auctions.Record(kind, name, take.item.count, take.item.itemID, nil, sameMail(h, take, key)) then return nil end
    end
    return kind
end

ns.On("MAIL_SHOW", function() emptying = {} end)

--- Pure: an entry's outcomes of the last `days` days up to `today`: { sold, expired (mails), soldUnits,
--- expiredUnits }, or nil when there are none.
function Auctions.Sum(entry, today, days)
    if type(entry) ~= "table" or type(entry.days) ~= "table" then return nil end
    local out = { sold = 0, expired = 0, soldUnits = 0, expiredUnits = 0 }
    for day, d in pairs(entry.days) do
        day = tonumber(day)
        if day and type(d) == "table" and day > today - days and day <= today then
            out.sold, out.expired = out.sold + (tonumber(d.s) or 0), out.expired + (tonumber(d.e) or 0)
            out.soldUnits, out.expiredUnits = out.soldUnits + (tonumber(d.su) or 0), out.expiredUnits + (tonumber(d.eu) or 0)
        end
    end
    if out.sold + out.expired <= 0 then return nil end
    return out
end

--- This account's finished auctions of an item (a link or a name) on this realm and faction, the last
--- DAYS days: { sold, expired, soldUnits, expiredUnits, days }, or nil (none, the switch off, or a client
--- on which an expiry can't be told).
function Auctions.For(item)
    if not Auctions.Tracking() or type(item) ~= "string" then return nil end
    local key = Auctions.Key(Util.LinkName(item) or item)
    local store = key and Util.Table(Util.Table(Util.Table(MailworthyDB and MailworthyDB.auctions)[(Util.RealmKey())])[key])
    local sum = store and Auctions.Sum(store, Auctions.Day(Util.Now()), Auctions.DAYS)
    if sum then sum.days = Auctions.DAYS end
    return sum
end

--- Pure: "0 of your 3 auctions sold", for a verdict's reason.
function Auctions.OfText(sold, expired)
    local n = (tonumber(sold) or 0) + (tonumber(expired) or 0)
    return string.format("%d of your %d auction%s sold", tonumber(sold) or 0, n, n == 1 and "" or "s")
end

--- Pure: "Your auctions: 0 sold, 3 expired (30 days).", for a tooltip; "" without any.
function Auctions.Text(a)
    if type(a) ~= "table" or (tonumber(a.sold) or 0) + (tonumber(a.expired) or 0) <= 0 then return "" end
    return string.format("Your auctions: %d sold, %d expired (%d days).", tonumber(a.sold) or 0,
        tonumber(a.expired) or 0, tonumber(a.days) or Auctions.DAYS)
end

--- Drop what is older than DAYS (every realm), and the items left with nothing. Returns the days dropped.
function Auctions.Prune(today)
    today = today or Auctions.Day(Util.Now())
    local dropped = 0
    for realm, items in pairs(Util.Table(MailworthyDB and MailworthyDB.auctions)) do
        if type(items) ~= "table" then
            MailworthyDB.auctions[realm] = nil
        else
            for key, entry in pairs(items) do
                local days = type(entry) == "table" and type(entry.days) == "table" and entry.days or {}
                for day in pairs(days) do
                    if not tonumber(day) or tonumber(day) <= today - Auctions.DAYS then
                        days[day] = nil
                        dropped = dropped + 1
                    end
                end
                if next(days) == nil then items[key] = nil end
            end
        end
    end
    return dropped
end

--- /mw report: is it on, can an expiry be told, and what this realm holds.
function Auctions.ReportLines()
    local format = Auctions.SubjectFormat()
    local items, sold, expired = 0, 0, 0
    local today = Auctions.Day(Util.Now())
    for _, entry in pairs(Util.Table(Util.Table(MailworthyDB and MailworthyDB.auctions)[(Util.RealmKey())])) do
        local sum = Auctions.Sum(entry, today, Auctions.DAYS)
        if sum then items, sold, expired = items + 1, sold + sum.sold, expired + sum.expired end
    end
    return { string.format("auction history: %s; expiry subject %s; %d item(s), %d sold, %d expired in %d days",
        Auctions.On() and "on" or "off", format and string.format("%q", format) or "NOT FOUND (" .. Auctions.SUBJECT
            .. ": nothing is counted or used)", items, sold, expired, Auctions.DAYS) }
end

ns.On("PLAYER_LOGIN", function()
    if Auctions.On() then Auctions.Prune() end
end)
