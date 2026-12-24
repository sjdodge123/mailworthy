-- Hand down bags (operator, 2026-12-06: "lets add a feature to automatically route bags to alts when
-- they're no longer bigger than any used locally. include bank bags").
--
-- A spare bag (a plain bag sitting in the bags, not a quiver, soul, herb or enchanting bag) that is
-- bigger than a bag this character uses stays, to be put on; one that is no bigger than any of them is
-- mailed to one of this account's other characters that could use it; one nobody could use follows the
-- normal rule, as before. "Uses": the four bag slots it carries and the bag slots it bought in its bank
-- (an empty slot counts as 0; a quiver or a profession bag in a slot is never compared).
--
-- The operator's picks (2026-12-06; docs/ALGORITHM-RESEARCH.md section 12):
--   "Highest level first": of the alts that could use it at all, the highest level gets it, however
--       small the gain (a spare 8-slot bag; Bob, 40, carries 8/6/6/empty; Cid, 52, carries 10/10/8/8 with
--       a 6-slot bag in the bank: Cid);
--   "To the alt, any price": an alt's upgrade beats the auction house, like a profession binding's
--       materials with no cap (a 14-slot bag at 1g 50s and a 16-slot at 8g both go to the alt); the
--       row's switch still puts one back on its own rule for the visit;
--   "It stays": a spare bigger than one this character uses stays in the bags ("bigger than your
--       10-slot bag"), no bag tag, one spare per slot it beats (of two spare 12s over 14/14/12/10, one
--       stays and the other is handed down); no hard keep: the row's switch, a pin and Return to sender
--       still move it;
--   "It stays until seen": bank bags can only be read at the bank, so until this character's bank has
--       been opened once with this version, a spare no bigger than a carried bag stays ("open your bank
--       once so Mailworthy knows its bags"): never mailed away while the bank might use it;
--   "Hand down bags": the Settings toggle's name, for each character, on by default.
--
-- An alt can be handed a bag only once it has logged in with this version (its bag sizes are recorded
-- then, MailworthyDB.bags); its bank bags count once it has opened its bank. What is already on its way
-- to an alt (any plain bag this account mailed it, until it takes it out of the mail), and the spare bags
-- it holds, count as the alt's: two spares never go for one slot.
--
-- Read in Blizzard's Forever source (Ketho/wow-ui-source-forever, 2026-12-06), not seen in game (README
-- "Beta unknowns"): `Blizzard_UIPanels_Game/Camelot/BankFrame.lua`: the character bank is tabs
-- (`C_Bank.FetchPurchasedBankTabData(Enum.BankType.Character)`, each with `.ID`, a bag ID); with
-- `C_Bank.ShouldUsePlayerBagsInBank()` the tabs after the first hold a player's bag each
-- (`BankItemButtonBagTemplate`, "We skip the first bag as we start with the first bag purchased"), and
-- `C_Container.GetContainerNumSlots(tabData.ID)` is that tab's size.
local _, ns = ...

local HandDown = {}
ns.HandDown = HandDown

local Util = ns.Util
local call = Util.Call

HandDown.FEATURE = "handDown"
HandDown.SETTING = "handDownBags"
HandDown.SCOPE = "handdown"        -- a hand-down's choice on the row's switch (its key: "handdown|<name>")
HandDown.WHAT = "a bigger bag for you" -- the mail's subject and the "To:" line, as a payback's "made for you"
HandDown.CONTAINER, HandDown.BAG = 1, 0 -- Enum.ItemClass.Container, its subclass for a plain bag
HandDown.SENT_DAYS = 30            -- a bag on its way counts this long (the game returns a mail after 30 days)
HandDown.BAGS, HandDown.BANK = "bags", "bank"
HandDown.BIGGER, HandDown.UNSEEN, HandDown.UNKNOWN = "bigger", "unseen", "unknown"

-- The rule (pure) --------------------------------------------------------------------------------------

--- Pure: the bag slots of `sizes` a spare could go into, added to `into` as { size, where }: 0 for an
--- empty slot, a plain bag's slot count; a quiver or a profession bag (a negative size) is left out.
local function slotsOf(sizes, where, into)
    for _, n in ipairs(type(sizes) == "table" and sizes or {}) do
        n = tonumber(n)
        if n and n >= 0 then into[#into + 1] = { size = math.floor(n), where = where } end
    end
    return into
end

--- Pure: the smallest of `list`, the first of several (the carried bags come before the bank's).
local function smallest(list)
    local at
    for i, e in ipairs(list) do
        if not at or e.size < list[at].size then at = i end
    end
    return at
end

--- Pure: what a bag of `slots` would beat in `list`: the size it replaces and where, or nil when it is
--- no bigger than any. With `use`, it takes that slot (the next spare is compared with it).
local function beats(list, slots, use)
    local at = smallest(list)
    if not at or slots <= list[at].size then return nil end
    local size, where = list[at].size, list[at].where
    if use then list[at].size = slots end
    return size, where
end

--- Pure: an alt's bag slots as the next spare finds them: what it carries and its bank's bags (once seen),
--- with the spare bags it already holds and the ones on their way to it put on, biggest first.
local function altSlots(alt)
    local list = slotsOf(alt.bank, HandDown.BANK, slotsOf(alt.carried, HandDown.BAGS, {}))
    local coming = {}
    for _, field in ipairs({ "spare", "sent" }) do
        for _, n in ipairs(type(alt[field]) == "table" and alt[field] or {}) do
            if tonumber(n) and tonumber(n) > 0 then coming[#coming + 1] = tonumber(n) end
        end
    end
    table.sort(coming, function(a, b) return a > b end)
    for _, n in ipairs(coming) do beats(list, n, true) end
    return list
end

--- Pure: where each spare bag goes. `spares`: { { slots = n }, ... } (one per bag in the bags); `me`:
--- { carried = { sizes of bag slots 1-4 }, bank = { sizes of the bank's bag slots } or nil (not seen
--- yet) }; `alts`: { { name, level, carried, bank or nil, spare, sent }, ... } (this account's other
--- characters whose bags are known). A size: 0 for an empty slot, the slots of a plain bag, negative for
--- a quiver or a profession bag (never compared).
--- Returns a list as long as `spares`, for each one of:
---   { keep = "bigger", slots, beats, where, alt }: it stays, bigger than a bag this character uses
---       (`beats` its size, 0 for an empty slot; `where` "bags" or "bank"); one spare per slot it beats;
---   { keep = "unseen", slots, alt }: no bigger than a carried bag, and the bank hasn't been seen;
---   { to = name, slots, beats, where }: handed down to that alt: the highest level that could use it;
---   false: nobody could use it (the normal rule).
--- `alt` on a kept one: who the row's switch would hand it to ({ to, beats, where }), or nil: an alt's
--- slot that no handed-down bag and no other kept bag's offer has taken.
--- The biggest spares are placed first.
function HandDown.Plan(spares, me, alts)
    me = type(me) == "table" and me or {}
    local mine = slotsOf(me.bank, HandDown.BANK, slotsOf(me.carried, HandDown.BAGS, {}))
    local others = {}
    for _, alt in ipairs(alts or {}) do
        if type(alt) == "table" and alt.name then
            others[#others + 1] = { name = alt.name, level = tonumber(alt.level) or 0, list = altSlots(alt) }
        end
    end
    table.sort(others, function(a, b)
        if a.level ~= b.level then return a.level > b.level end
        return tostring(a.name) < tostring(b.name)
    end)
    local function altFor(slots, use)
        for _, alt in ipairs(others) do
            local size, where = beats(alt.list, slots, use)
            if size then return { to = alt.name, slots = slots, beats = size, where = where } end
        end
        return nil
    end
    local order = {}
    for i in ipairs(spares or {}) do order[i] = i end
    table.sort(order, function(a, b)
        local sa, sb = tonumber(spares[a].slots) or 0, tonumber(spares[b].slots) or 0
        if sa ~= sb then return sa > sb end
        return a < b
    end)
    local out, kept = {}, {}
    for _, i in ipairs(order) do
        local slots = tonumber(spares[i].slots) or 0
        local size, where = beats(mine, slots, true)
        if size then
            out[i] = { keep = HandDown.BIGGER, slots = slots, beats = size, where = where }
            kept[#kept + 1] = i
        elseif me.bank == nil then
            out[i] = { keep = HandDown.UNSEEN, slots = slots }
            kept[#kept + 1] = i
        else
            out[i] = altFor(slots, true) or false
        end
    end
    -- The alt a kept one's switch offers: from the slots the hand-downs left, and each offer takes its
    -- slot too, so the switches of two kept bags never send both for one slot (Codex review, 2026-12-06).
    for _, i in ipairs(kept) do out[i].alt = altFor(out[i].slots, true) end
    return out
end

local function firstName(name) return tostring(name):match("^(%S+)") or tostring(name) end

--- Pure: why a spare bag stays: "bigger than your 10-slot bag", "you have an empty bag slot", the bank's
--- the same, or what the bank needs first.
function HandDown.KeepText(fact)
    if type(fact) ~= "table" then return "" end
    if fact.keep == HandDown.UNSEEN then return "open your bank once so Mailworthy knows its bags" end
    local n = tonumber(fact.beats) or 0
    if fact.where == HandDown.BANK then
        return n == 0 and "your bank has an empty bag slot" or string.format("bigger than a %d-slot bag in your bank", n)
    end
    return n == 0 and "you have an empty bag slot" or string.format("bigger than your %d-slot bag", n)
end

--- Pure: why a spare bag goes to an alt: "Bob has an empty bag slot", "bigger than Bob's 6-slot bag",
--- the same for a bag in their bank.
function HandDown.ToText(fact)
    if type(fact) ~= "table" then return "" end
    local who, n = firstName(fact.to), tonumber(fact.beats) or 0
    if fact.where == HandDown.BANK then
        return n == 0 and (who .. "'s bank has an empty bag slot")
            or string.format("bigger than a %d-slot bag in %s's bank", n, who)
    end
    return n == 0 and (who .. " has an empty bag slot") or string.format("bigger than %s's %d-slot bag", who, n)
end

--- Pure: the key of an alt's choice on a row's switch. Bindings' keys are "<profession>|<name>"
--- (Routes.Key), a payback's "payback|<name>": never this.
function HandDown.Key(name)
    return HandDown.SCOPE .. "|" .. tostring(name):lower()
end

--- Pure: the row's choice for a hand-down ({ to, slots, beats, where }): what Routes.PickStates and the
--- switch read of a binding (key, to, scope), with `handDown` and the alt's first name as its label.
function HandDown.Choice(fact)
    if type(fact) ~= "table" or not fact.to then return nil end
    return { key = HandDown.Key(fact.to), to = fact.to, handDown = true, scope = HandDown.SCOPE,
        label = firstName(fact.to), slots = fact.slots, beats = fact.beats, where = fact.where }
end

--- Pure: the verdict that mails a spare bag to an alt (`fact`: the plan's, or the row's choice).
function HandDown.Result(item, fact, settings)
    local n = item.count or 1
    return {
        action = "mail", route = ns.Routes.ROUTE, to = fact.to, key = HandDown.Key(fact.to), what = HandDown.WHAT,
        handDown = { slots = fact.slots, beats = fact.beats, where = fact.where },
        reason = "hand down: " .. HandDown.ToText(fact),
        vendor = (item.vendor or 0) * n, postage = (settings and settings.postage or 30) * (item.stacks or 1),
    }
end

-- This client ------------------------------------------------------------------------------------------

--- Can this client say how big a bag is (a carried one, and one lying in the bags)? Without both, the
--- feature does nothing: bags follow the normal rule, as before.
function HandDown.CanRead()
    local container, tips = rawget(_G, "C_Container"), rawget(_G, "C_TooltipInfo")
    return type(container) == "table" and type(container.GetContainerNumSlots) == "function"
        and type(tips) == "table" and type(tips.GetItemByID) == "function"
end

--- Is it on for a scan with these settings? The feature switch, the character's own setting (Settings:
--- "Hand down bags"; settings that don't say leave it on) and a client that can read bag sizes.
function HandDown.On(settings)
    if not ns.Features.On(HandDown.FEATURE) or not HandDown.CanRead() then return false end
    return type(settings) ~= "table" or settings[HandDown.SETTING] ~= false
end

--- Pure: is this a plain bag by its item class (Prices.ClassID: Container, subclass Bag)?
function HandDown.IsBag(classID, subclassID)
    return tonumber(classID) == HandDown.CONTAINER and tonumber(subclassID) == HandDown.BAG
end

--- A bag item's slot count: nil for anything but a plain bag, false while the client hasn't loaded it
--- (Paybacks.Facts reads the tooltip's "10 Slot Bag" line), else the count.
function HandDown.Slots(item)
    if type(item) ~= "table" or not item.link then return nil end
    local classID, subclassID = ns.Prices.ClassID(item.link)
    if not HandDown.IsBag(classID, subclassID) then return nil end
    local facts = ns.Paybacks and ns.Paybacks.Facts(item.itemID) or nil
    local slots = facts and tonumber(facts.slots) or nil
    return slots and slots > 0 and slots or false
end

--- The size of the bag in a container (a bag slot, a bank tab): 0 for none, its slots for a plain bag,
--- negative for a quiver or a profession bag (its bag family isn't 0); nil when the client can't say.
local function sizeOf(bagID)
    local container = rawget(_G, "C_Container")
    if type(container) ~= "table" then return nil end
    local n = tonumber((call(container.GetContainerNumSlots, bagID)))
    if not n then return nil end
    n = math.max(0, math.floor(n))
    local _, family = call(container.GetContainerNumFreeSlots, bagID)
    if n > 0 and tonumber(family) and tonumber(family) ~= 0 then return -n end
    return n
end

--- The bags this character carries, slots 1 to NUM_BAG_SLOTS (never the backpack or the reagent bag):
--- { size, ... } as HandDown.Plan reads them, or nil when the client can't say.
function HandDown.Carried()
    local out = {}
    for bag = 1, tonumber(rawget(_G, "NUM_BAG_SLOTS")) or 4 do
        local n = sizeOf(bag)
        if n == nil then return nil end
        out[bag] = n
    end
    return out
end

--- The bags in this character's bank, readable while the bank is open: { size, ... } for each bag slot it
--- bought, {} for a bank without bag slots (`C_Bank.ShouldUsePlayerBagsInBank` says no, or the client has
--- no such call: nothing to compare), nil when the client can't say or its tab data hasn't arrived.
function HandDown.BankBags()
    local bank, enum = rawget(_G, "C_Bank"), rawget(_G, "Enum")
    local kind = type(enum) == "table" and type(enum.BankType) == "table" and enum.BankType.Character or nil
    if type(bank) ~= "table" or kind == nil then return nil end
    if type(bank.ShouldUsePlayerBagsInBank) ~= "function" or type(bank.FetchPurchasedBankTabData) ~= "function" then
        return {}
    end
    local okBags, bags = pcall(bank.ShouldUsePlayerBagsInBank)
    if not okBags then return nil end
    if not bags then return {} end
    local okTabs, tabs = pcall(bank.FetchPurchasedBankTabData, kind)
    if not okTabs or type(tabs) ~= "table" then return nil end
    -- The bank's data may arrive a moment after it opens: a list with no tab at all (the first is the bank's
    -- own slots, bought for nothing as it opens), or shorter than the count the game gives, is not an answer
    -- yet. Saved as "seen, no bag slots" it would hand down a bag the bank could use (Codex review, 2026-12-06).
    if #tabs == 0 then return nil end
    if type(bank.FetchNumPurchasedBankTabs) == "function" then
        local okCount, count = pcall(bank.FetchNumPurchasedBankTabs, kind)
        if okCount and tonumber(count) and tonumber(count) ~= #tabs then return nil end
    end
    local out = {}
    for i = 2, #tabs do -- the first tab is the bank's own slots
        local n = type(tabs[i]) == "table" and sizeOf(tabs[i].ID) or nil
        if n == nil then return nil end
        out[#out + 1] = n
    end
    return out
end

-- What is recorded -------------------------------------------------------------------------------------
-- MailworthyDB.bags[<Characters.Key>] = { carried = { sizes }, bank = { sizes } or nil (not seen yet),
--   spare = { the slots of each plain bag lying in its bags }, at, bankAt (when each was read),
--   sent = { { slots, at }, ... } (plain bags this account's characters mailed it that it hasn't taken out
--   of the mail yet; 30 days at most) }.
-- Account-wide, so each character knows the others' bags; nothing else reads it.

local function store()
    if type(MailworthyDB) ~= "table" then return {} end
    return Util.Store(MailworthyDB, "bags")
end

local function myKey()
    local name, realm, faction = ns.Characters.Current()
    if not name or not realm or not faction then return nil end
    return ns.Characters.Key(name, realm, faction)
end

local function same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" or #a ~= #b then return false end
    for i = 1, #a do if a[i] ~= b[i] then return false end end
    return true
end

--- The slots of each plain bag lying in the bags (as many entries as bags), for this character's record.
local function spareBags()
    local out = {}
    for _, slot in ipairs(ns.Bags and ns.Bags.Slots() or {}) do
        local slots = HandDown.Slots(slot)
        if slots then out[#out + 1] = slots end
    end
    table.sort(out, function(a, b) return a > b end)
    return out
end

local bankOpen = false -- BANKFRAME_OPENED .. BANKFRAME_CLOSED: the bank's bags can be read

--- Record this character's bags: what it carries and the spare bags it holds; its bank's bags while the
--- bank is open. A change marks the scans stale (the keep reads them). Returns its record, or nil.
function HandDown.Record()
    local key = myKey()
    if not key or type(MailworthyDB) ~= "table" or not HandDown.CanRead() then return nil end
    local carried = HandDown.Carried()
    if not carried then return nil end
    local rec = Util.Store(MailworthyDB, "bags", key)
    local changed = not same(rec.carried, carried)
    rec.carried, rec.at = carried, Util.Now()
    local okSpare, spare = pcall(spareBags)
    if okSpare then rec.spare = spare end
    if bankOpen then
        local bank = HandDown.BankBags()
        if bank then
            changed = changed or not same(rec.bank, bank)
            rec.bank, rec.bankAt = bank, Util.Now()
        end
    end
    if changed then
        ns.Log.Add("handdown", "bags %s; bank %s", table.concat(carried, "/"),
            rec.bank and (#rec.bank > 0 and table.concat(rec.bank, "/") or "no bag slots") or "not seen")
        if ns.Bags then ns.Bags.InputsChanged("bag sizes", true) end
    end
    return rec
end

--- This character for HandDown.Plan: what it carries now, and its bank's bags as last seen (nil: never).
function HandDown.Me()
    local key = myKey()
    local rec = key and store()[key] or nil
    local bank = bankOpen and HandDown.BankBags() or nil
    if bank == nil and type(rec) == "table" and type(rec.bank) == "table" then bank = rec.bank end
    return { carried = HandDown.Carried(), bank = bank }
end

--- Pure: the slots of the bags on their way in `sent` ({ { slots, at }, ... }) that still count at `now`.
function HandDown.Coming(sent, now)
    local out = {}
    for _, e in ipairs(type(sent) == "table" and sent or {}) do
        if type(e) == "table" and tonumber(e.slots) and (tonumber(now) or 0) - (tonumber(e.at) or 0) < HandDown.SENT_DAYS * 86400 then
            out[#out + 1] = tonumber(e.slots)
        end
    end
    return out
end

--- This account's other characters a bag could be mailed to (same realm and faction: Characters.Mailable)
--- whose bags are recorded, for HandDown.Plan: { name, level, carried, bank, spare, sent }.
function HandDown.Alts()
    local out, bags, now = {}, store(), Util.Now()
    for _, c in ipairs(ns.Characters.Mailable()) do
        local rec = bags[ns.Characters.Key(c.name, c.realm, c.faction)]
        if type(rec) == "table" and type(rec.carried) == "table" then
            out[#out + 1] = { name = c.name, level = tonumber(c.level) or 0, carried = rec.carried,
                bank = type(rec.bank) == "table" and rec.bank or nil, spare = rec.spare,
                sent = HandDown.Coming(rec.sent, now) }
        end
    end
    return out
end

--- A plain bag's slot count by its item ID, once the client has loaded it (Paybacks.Facts: it holds what a
--- scan read, so a bag that has just left the bags is still known), or nil.
function HandDown.BagSlots(itemID)
    local facts = ns.Paybacks and ns.Paybacks.Facts(itemID) or nil
    if not facts or not HandDown.IsBag(facts.classID, facts.subclassID) then return nil end
    local slots = tonumber(facts.slots)
    return slots and slots > 0 and slots or nil
end

--- A mail the game confirmed (Mailer's credit): each plain bag in it, mailed to one of this account's
--- characters whose bags are recorded, is on its way to it, so the next spare isn't sent for the same
--- slot. Whatever sent it (Codex review, 2026-12-06: a bank-pinned bag to the bank alt went uncounted, and
--- the next one was handed down for the slot it would fill). Returns how many were counted.
function HandDown.Sent(mail)
    if type(mail) ~= "table" or not mail.to or type(MailworthyDB) ~= "table" then return 0 end
    local key, n, now = nil, 0, Util.Now()
    for _, c in ipairs(ns.Characters.Mailable()) do
        if Util.NameKey(c.name) == Util.NameKey(mail.to) then key = ns.Characters.Key(c.name, c.realm, c.faction) end
    end
    local rec = key and store()[key] or nil
    if type(rec) ~= "table" or type(rec.carried) ~= "table" then return 0 end
    for _, stack in ipairs(mail.attached or {}) do
        local r = type(stack.item) == "table" and stack.item.result or nil
        local hand = type(r) == "table" and r.handDown or nil
        local slots = HandDown.BagSlots(stack.itemID) or (hand and tonumber(hand.slots)) or nil
        if slots then
            rec.sent = HandDown.KeepComing(rec.sent, now)
            rec.sent[#rec.sent + 1] = { slots = slots, at = now }
            n = n + 1
        end
    end
    if n > 0 and ns.Bags then ns.Bags.InputsChanged("bag sent", true) end
    return n
end

--- This character took an item out of a mail (LedgerHooks' confirmed take): a plain bag that was on its way
--- to it has arrived, and is one of the spare bags it holds from here on (HandDown.Record). The oldest one
--- of that size; a bag nobody recorded as sent changes nothing. Returns true when one was struck off.
function HandDown.Took(itemID)
    local key = myKey()
    local rec = key and store()[key] or nil
    local slots = HandDown.BagSlots(itemID)
    if not slots or type(rec) ~= "table" or type(rec.sent) ~= "table" then return false end
    for i, e in ipairs(rec.sent) do
        if type(e) == "table" and tonumber(e.slots) == slots then
            table.remove(rec.sent, i)
            if #rec.sent == 0 then rec.sent = nil end
            return true
        end
    end
    return false
end

--- Are the mail take hooks in (LedgerHooks: for the mail ledger, the auction history or Held)? Without them a
--- take is never seen, so a mailbox visit has to stand for it.
function HandDown.SeesTakes()
    return (ns.Ledger ~= nil and ns.Ledger.On()) or (ns.Auctions ~= nil and ns.Auctions.On())
        or (ns.Held ~= nil and ns.Held.On()) or false
end

--- Pure: `sent` without the entries too old to count (HandDown.SENT_DAYS).
function HandDown.KeepComing(sent, now)
    local out = {}
    for _, e in ipairs(type(sent) == "table" and sent or {}) do
        if type(e) == "table" and (tonumber(now) or 0) - (tonumber(e.at) or 0) < HandDown.SENT_DAYS * 86400 then
            out[#out + 1] = e
        end
    end
    return out
end

-- Events -----------------------------------------------------------------------------------------------
-- The bag slots change with BAG_CONTAINER_UPDATE (a bag put on or taken off) and the spare bags with any
-- bag update; the bank's bags can be read only between BANKFRAME_OPENED and BANKFRAME_CLOSED, and its
-- tab data may arrive a moment after it opens (the later events, and a second read, catch it).

local function record()
    local ok, err = pcall(HandDown.Record)
    if not ok then ns.Log.Caught("handdown", "record error: %s", tostring(err)) end
end

ns.On("PLAYER_LOGIN", record)
ns.On("BAG_UPDATE_DELAYED", record)
ns.On("BAG_CONTAINER_UPDATE", record)
ns.On("BANKFRAME_OPENED", function()
    bankOpen = true
    record()
    Util.After(0.5, function() if bankOpen then record() end end)
end)
ns.On("PLAYERBANKSLOTS_CHANGED", function() if bankOpen then record() end end)
ns.On("BANK_TABS_CHANGED", function() if bankOpen then record() end end)
ns.On("BANKFRAME_CLOSED", function()
    if bankOpen then record() end
    bankOpen = false
end)
-- A bag on its way is struck off when it is taken out of its mail (HandDown.Took), not when the mailbox
-- closes: a visit that left it in the inbox, or came before it arrived, had it forgotten and the next spare
-- sent for the same slot (Codex review, 2026-12-06). Only where no take is ever seen (the mail ledger and
-- the auction history both switched off: no take hooks) does a mailbox visit stand for it.
ns.On("MAIL_CLOSED", function()
    if HandDown.SeesTakes() then return end
    local key = myKey()
    local rec = key and store()[key] or nil
    if type(rec) == "table" and rec.sent ~= nil then
        rec.sent = nil
        if ns.Bags then ns.Bags.InputsChanged("bag sent", true) end
    end
end)

--- For specs: the bank is open / closed without its events.
function HandDown.SetBankOpen(on) bankOpen = on == true end

-- Report -----------------------------------------------------------------------------------------------

local function sizes(list)
    if type(list) ~= "table" then return "not seen" end
    if #list == 0 then return "none" end
    local parts = {}
    for i, n in ipairs(list) do
        n = tonumber(n) or 0
        parts[i] = n < 0 and (tostring(-n) .. " (profession)") or n == 0 and "empty" or tostring(n)
    end
    return table.concat(parts, "/")
end

--- For /mw report: the switch, what this client answers, this character's bags and each alt's as recorded.
function HandDown.ReportLines()
    local bank = rawget(_G, "C_Bank")
    local okBags, bags = pcall(function() return bank.ShouldUsePlayerBagsInBank() end)
    local me = HandDown.Me()
    local lines = { string.format("hand down bags: feature %s, setting %s, can read sizes %s, bank bags (%s): %s",
        ns.Features.On(HandDown.FEATURE) and "on" or "off", tostring(ns.Config.Get(HandDown.SETTING)),
        tostring(HandDown.CanRead()), okBags and tostring(bags) or "no ShouldUsePlayerBagsInBank",
        bankOpen and "bank open" or "bank closed"),
        string.format("  this character: bags %s; bank bags %s", sizes(me.carried), sizes(me.bank)) }
    for _, alt in ipairs(HandDown.Alts()) do
        lines[#lines + 1] = string.format("  %s (level %s): bags %s; bank bags %s; spare %s; on their way %s",
            tostring(alt.name), tostring(alt.level), sizes(alt.carried), sizes(alt.bank),
            #(alt.spare or {}) > 0 and table.concat(alt.spare, "/") or "none",
            #alt.sent > 0 and table.concat(alt.sent, "/") or "none")
    end
    return lines
end
