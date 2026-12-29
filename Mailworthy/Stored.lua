-- What is in the bank alt's bank, by the character it is stored for, and the way back out (operator, 2026-12-29: "I want
-- a Bank Alt column on the bank screen for my alt looking at the bank. So i can see what is currently stored in my bank
-- for each character and have a button to mark to send back + extract"). BoardStored.lua draws it, in the bank's window.
--
-- Whose a stack is, by units of the item, in this order (Stored.Claims):
--   * what a character stored here to be held for it (Held.lua's record), less what of it is in the bags already;
--   * what else one of the account's characters mailed here (to be sold, to wait for a price, by hand), by the mail
--     ledger: what it mailed less what this character mailed back;
--   * the rest is nobody's: this character's own, a friend's, looted, bought, or mailed before the ledger kept count.
-- A count, not the stacks themselves, as Held's: a stack that is partly theirs is split when it is taken out.
--
-- Send back takes it out of the bank into the bags and marks it (Moves.Returning): at the next mailbox it is on the
-- Mailing list to who stored it, shown there like any recipient, and only Send mails it. The mark is a one-time move:
-- gone when that mailbox closes, or at a logout; the item is then held for them as anything stored here (what was not
-- held before is from now on: Held.Claim). Take out, on what is nobody's, only takes it out.
--
-- Nothing here mails, sells or uses an item. Each stack moves on a press only, by the calls Blizzard's own bank makes
-- when a player drags or splits a stack (C_Container.PickupContainerItem, SplitContainerItem), and before every one:
-- the bank is open and usable (BankDock.Blocker), no combat, the bank slot still has that item, nothing is on the
-- cursor, and an empty slot of a normal bag to put it in. Always an empty one: merged onto a stack of this character's
-- own, whose it is could not be told any more.
-- Switch: /mw feature stored (with held: what is sent back is on that record).
local _, ns = ...

local Stored = {}
ns.Stored = Stored

local Util = ns.Util
local call = Util.Call

Stored.FEATURE = "stored"
Stored.INTERVAL = 0.25 -- seconds between two stacks
Stored.WAITS = 40      -- intervals to wait for a stack that is on its way (10 s: one that comes later isn't marked)

--- Is there a column here: on the bank alt, or on a character that holds something for another one.
function Stored.On()
    return ns.Features.On(Stored.FEATURE) and ns.Held.On() and (ns.Config.IsBankAltHere() or ns.Held.Any())
end

-- Whose it is ------------------------------------------------------------------------------------------

--- One entry per filled slot of this character's bank, its tabs in order; nil where the client doesn't say which bags
--- they are. Readable while the bank is open.
function Stored.Slots()
    local tabs, container = ns.BankDock.Tabs(), rawget(_G, "C_Container")
    if not tabs or type(container) ~= "table" then return nil end
    local slots = {}
    for _, bag in ipairs(tabs) do
        for slot = 1, tonumber((call(container.GetContainerNumSlots, bag))) or 0 do
            local info = call(container.GetContainerItemInfo, bag, slot)
            if type(info) == "table" and info.hyperlink and info.itemID then
                slots[#slots + 1] = { bag = bag, slot = slot, itemID = info.itemID, link = info.hyperlink,
                    count = tonumber(info.stackCount) or 1, bound = info.isBound == true, icon = info.iconFileID }
            end
        end
    end
    return slots
end

-- `n` units that were mailed back came back unopened: how many of them had been counted off (`took`, `sent`). Which mail it
-- was isn't said: one of that many units, else a bigger one, and of several the one that gives the least.
local function cameBack(back, n)
    local best, at, took, sent
    for i, b in ipairs(back) do
        local spare = b.n - n -- (of a bigger one, the rest may have been theirs)
        if spare >= 0 then
            local t, s = math.max(0, b.took - spare), math.max(0, b.sent - spare)
            local same = best and (best.n == n) == (spare == 0)
            if not best or same and t + s < took + sent or not same and spare == 0 then best, at, took, sent = b, i, t, s end
        end
    end
    if not best then return 0, 0 end
    best.n, best.took, best.sent = best.n - n, best.took - took, best.sent - sent
    if best.n == 0 then table.remove(back, at) end
    return took, sent
end

--- Pure: what each of the account's characters mailed `me` and wasn't mailed back, from the ledger's log (oldest
--- first): itemID -> { [name key] = { to = name, count, at } }. `ownOf(name)`: that character's name, or nil. Both ends
--- write the log (`sent`: who mailed it; `took`: `me` taking it out), and either can be missing, played on another
--- computer: the larger of the two counts. What `me` mailed them counts off what was theirs, never below nothing, and one
--- of those that comes back unopened gives back only what it had counted off: `me`'s own stock, mailed to them and
--- returned, was never theirs (Codex review, 2026-12-29).
function Stored.Mailed(log, me, ownOf)
    local mine, out = Util.NameKey(me), {}
    for _, e in ipairs(type(log) == "table" and log or {}) do
        local char, other = type(e) == "table" and Util.NameKey(e.char), type(e) == "table" and Util.NameKey(e.other)
        local how -- what this entry is: "back" (mailed back), "again" (and came back unopened), "took", "sent", "never"
        if char and other and char ~= other and not e.system and (tonumber(e.cod) or 0) == 0 then
            if char == mine then
                how = e.dir == "sent" and "back" or e.returned and "again" or "took"
            elseif other == mine then
                how = e.dir == "sent" and "sent" or e.returned and "never" or nil -- (what they took of mine: my own entry has it)
            end
        end
        local who = how and ownOf(char == mine and e.other or e.char) or nil
        for _, it in ipairs(who and type(e.items) == "table" and e.items or {}) do
            local id, n = tonumber(it.itemID), tonumber(it.count) or 1
            if id then
                out[id] = out[id] or {}
                local key = Util.NameKey(who)
                local o = out[id][key] or { to = who, took = 0, sent = 0, at = 0, back = {} }
                out[id][key] = o
                if how == "back" then
                    local b = { n = n, took = math.min(n, o.took), sent = math.min(n, o.sent) }
                    o.took, o.sent = o.took - b.took, o.sent - b.sent
                    table.insert(o.back, b)
                elseif how == "again" then
                    local took, sent = cameBack(o.back, n)
                    o.took, o.sent = o.took + took, o.sent + sent
                elseif how == "never" then
                    o.sent = math.max(0, o.sent - n)
                else
                    o[how] = o[how] + n
                    o.at = math.max(o.at, tonumber(e.at) or 0)
                end
            end
        end
    end
    for _, by in pairs(out) do
        for _, o in pairs(by) do o.count = math.max(o.took, o.sent) end
    end
    return out
end

-- This account's other characters here: name key -> their record (Characters.Mailable).
local function ownCharacters()
    local own = {}
    for _, c in ipairs(ns.Characters.Mailable()) do own[Util.NameKey(ns.Routes.Clean(c.name) or c.name) or ""] = c end
    return own
end

local mailed -- Stored.Mailed's answer, for as long as the bank is open: nothing is mailed meanwhile

--- Who has a claim on the bank's items, first come first: itemID -> { { to, count, at, how = "held" | "mailed" }, ... }.
function Stored.Claims(own)
    local claims, held = {}, ns.Held.Current() or {}
    local theirs = {} -- itemID -> name key -> what is held for them, in the bags or in the bank, or was released
    for id, h in pairs(held) do
        claims[id], theirs[id] = {}, {}
        for _, o in ipairs(h.list) do theirs[id][Util.NameKey(o.to) or ""] = o.count end
        -- What Me released is this character's own: the mail log doesn't give it back to them (Codex review, 2026-12-29).
        for key, n in pairs(h.freed or {}) do theirs[id][key] = n end
    end
    -- What of it is in the bags: the scan's own way to tell (whole stacks), which uses the counts up.
    local bags = {}
    for _, s in ipairs(ns.Bags.Slots()) do
        if held[s.itemID] and not s.bound then
            bags[s.itemID] = bags[s.itemID] or {}
            table.insert(bags[s.itemID], s)
        end
    end
    for id, slots in pairs(bags) do ns.Held.Split(slots, held[id].list) end
    for id, h in pairs(held) do
        for _, o in ipairs(h.list) do
            if o.count > 0 then table.insert(claims[id], { to = o.to, count = o.count, at = o.at, how = "held" }) end
        end
    end
    mailed = mailed or ns.Ledger.On() and Stored.Mailed(ns.Ledger.Store().log, ns.PlayerName(), function(name)
        local c = own[Util.NameKey(ns.Routes.Clean(name) or name) or ""]
        return c and c.name or nil
    end) or {}
    for id, by in pairs(mailed) do
        local list = {}
        for key, o in pairs(by) do
            local n = o.count - (theirs[id] and theirs[id][key] or 0)
            if n > 0 then list[#list + 1] = { to = o.to, count = n, at = o.at, how = "mailed" } end
        end
        table.sort(list, function(a, b)
            if a.at ~= b.at then return a.at > b.at end
            return a.to < b.to
        end)
        claims[id] = claims[id] or {}
        for _, c in ipairs(list) do table.insert(claims[id], c) end
    end
    return claims
end

--- Pure: whose each stack of one item is. `slots`: the bank's of it; `claims`: Stored.Claims' of it. For each claim in
--- its turn whole stacks first, the biggest that fit, then a part of the smallest that is bigger. Returns { { slot,
--- count, to, how }, ... }; without `to`: nobody's.
function Stored.Assign(slots, claims)
    local left, pieces = {}, {}
    for i, s in ipairs(slots) do left[i] = { slot = s, count = s.count } end
    table.sort(left, function(a, b)
        if a.count ~= b.count then return a.count > b.count end
        if a.slot.bag ~= b.slot.bag then return a.slot.bag < b.slot.bag end
        return a.slot.slot < b.slot.slot
    end)
    local function take(l, n, c)
        pieces[#pieces + 1] = { slot = l.slot, count = n, to = c and c.to, how = c and c.how }
        l.count = l.count - n
    end
    for _, c in ipairs(claims or {}) do
        local want, part = c.count, nil
        for _, l in ipairs(left) do
            if l.count > 0 and l.count <= want then
                want = want - l.count
                take(l, l.count, c)
            end
        end
        for _, l in ipairs(left) do
            if l.count > want and (not part or l.count < part.count) then part = l end
        end
        if want > 0 and part then take(part, want, c) end
    end
    for _, l in ipairs(left) do if l.count > 0 then take(l, l.count) end end
    return pieces
end

local function nameOf(e) return (Util.LinkName(e.link) or tostring(e.link)):lower() end

--- The bank by who it is stored for: { { key, name, class, known, items = { entry, ... } }, ..., { key, items } (nobody's,
--- last) }, the characters by name; nil where there is no column. An entry is one item of theirs: { itemID, link, icon,
--- count, bound, stored = true, to, known (a character it can be mailed to), mailed (true: none of it was held), slots,
--- pieces }.
function Stored.Groups()
    local slots = Stored.On() and Stored.Slots() or nil
    if not slots then return nil end
    local own = ownCharacters()
    local claims, byID, order = Stored.Claims(own), {}, {}
    for _, s in ipairs(slots) do
        local id = s.itemID .. (s.bound and "b" or "") -- (a soulbound one goes back to nobody)
        if not byID[id] then
            byID[id] = {}
            order[#order + 1] = id
        end
        table.insert(byID[id], s)
    end
    local groups, byKey = {}, {}
    local function group(to)
        local key = to and Util.NameKey(ns.Routes.Clean(to) or to) or ""
        if not byKey[key] then
            local c = own[key]
            byKey[key] = { key = key, name = to and (c and c.name or to) or nil, class = c and c.class, known = c ~= nil,
                items = {}, by = {} }
            groups[#groups + 1] = byKey[key]
        end
        return byKey[key]
    end
    for _, id in ipairs(order) do
        for _, p in ipairs(Stored.Assign(byID[id], not byID[id][1].bound and claims[byID[id][1].itemID] or nil)) do
            local g, s = group(p.to), p.slot
            local at = s.link .. (s.bound and "b" or "")
            local e = g.by[at]
            if not e then
                e = { itemID = s.itemID, link = s.link, icon = s.icon, bound = s.bound, stored = true, to = g.name, known = g.known,
                    mailed = true, count = 0, slots = {}, pieces = {}, result = {} }
                g.by[at] = e
                g.items[#g.items + 1] = e
            end
            e.count, e.mailed = e.count + p.count, e.mailed and p.how == "mailed"
            e.slots[#e.slots + 1] = { bag = s.bag, slot = s.slot, count = p.count }
            e.pieces[#e.pieces + 1] = { bag = s.bag, slot = s.slot, itemID = s.itemID, link = s.link, count = p.count, to = g.name,
                how = p.how, entry = e }
        end
    end
    for _, g in ipairs(groups) do
        g.by = nil
        table.sort(g.items, function(a, b)
            if nameOf(a) ~= nameOf(b) then return nameOf(a) < nameOf(b) end
            return a.link < b.link
        end)
    end
    table.sort(groups, function(a, b)
        if (a.name == nil) ~= (b.name == nil) then return b.name == nil end
        return tostring(a.name) < tostring(b.name)
    end)
    return groups
end

--- Pure: how many items are stored for a character, for how many of them, and how many are nobody's.
function Stored.Count(groups)
    local items, characters, others = 0, 0, 0
    for _, g in ipairs(groups or {}) do
        if g.name then items, characters = items + #g.items, characters + 1 else others = others + #g.items end
    end
    return items, characters, others
end

--- Why an item can't be marked to go back, in the player's words, or nil when it can: what a mailbox would refuse is
--- said before it leaves the bank.
function Stored.Refused(e)
    if not e.to then return "none of your characters mailed it here" end
    if not e.known then return "no character of yours here any more" end
    if ns.Locks.IsItemLocked(e.itemID) then return "it is locked: unlock it first" end
    if ns.Pins.Kind(e.itemID) == ns.Pins.VENDOR then return "you pinned it for the vendor" end
    return nil
end

-- Out of the bank --------------------------------------------------------------------------------------

local run          -- the run going: { of = stacks, done, stop, gone = { [entry] = stacks out } }
local runs = 0     -- counts runs and bank closings: a step of an older run never moves anything
local last = "none this session"

function Stored.Busy() return run ~= nil end
--- The run going ({ of, done, gone }), or nil.
function Stored.Run() return run end
--- Stop pressed: the run ends before its next stack.
function Stored.Stop()
    if not run then return false end
    run.stop = true
    return true
end

--- An empty slot of a normal bag this character carries: { bag, slot }, or nil. Never the reagent bag or a profession's.
function Stored.FreeSlot()
    local container = rawget(_G, "C_Container")
    for bag = 0, tonumber(rawget(_G, "NUM_BAG_SLOTS")) or 4 do
        local ok, free, family = pcall(container.GetContainerNumFreeSlots, bag)
        if ok and (tonumber(free) or 0) > 0 and (tonumber(family) or 0) == 0 then
            for slot = 1, tonumber((call(container.GetContainerNumSlots, bag))) or 0 do
                local read, info = pcall(container.GetContainerItemInfo, bag, slot)
                if read and info == nil then return { bag = bag, slot = slot } end
            end
        end
    end
    return nil
end

--- Why nothing can be taken out right now, or nil.
function Stored.Blocker()
    local why = ns.BankDock.Blocker()
    if why then return why end
    if InCombatLockdown() then return "combat" end
    local container = rawget(_G, "C_Container")
    if type(container.PickupContainerItem) ~= "function" or type(container.SplitContainerItem) ~= "function"
        or type(container.GetContainerNumFreeSlots) ~= "function" or type(rawget(_G, "CursorHasItem")) ~= "function"
        or type(rawget(_G, "ClearCursor")) ~= "function" then
        return "this client can't move items out of the bank"
    end
    return nil
end

-- The bank slot right before it moves: is what was listed still there (its count may be lower: a part of it went a
-- moment ago)? "moving": the game is still busy with it.
local function there(p)
    local info = ns.Locks.ItemAt(p.bag, p.slot)
    if type(info) ~= "table" or info.itemID ~= p.itemID or info.hyperlink ~= p.link then return false end
    if (tonumber(info.stackCount) or 1) < p.count then return false end
    return info.isLocked and "moving" or true, tonumber(info.stackCount) or 1
end

-- Has the stack arrived in the bag slot it was put in? "moving": on its way.
local function arrived(p, at)
    local info = ns.Locks.ItemAt(at.bag, at.slot)
    if type(info) ~= "table" then return "moving" end
    if info.itemID ~= p.itemID or info.hyperlink ~= p.link or (tonumber(info.stackCount) or 1) ~= p.count then return false end
    return info.isLocked and "moving" or true
end

--- Pure: "Copper Ore", or "3 items": what a line calls them.
function Stored.What(entries)
    return #entries == 1 and (Util.LinkName(entries[1].link) or tostring(entries[1].link)) or string.format("%d items", #entries)
end

--- Pure: the line after a run. `r`: { out = stacks out, left = stacks still in the bank, why = what stopped it or nil,
--- to = names they are marked for, or {}, stay = { "Copper Ore stays: a quest needs it", ... } }.
function Stored.RunText(what, r)
    local one = what:find("^%d+ items$") == nil
    local text
    if r.out == 0 then
        text = "Nothing taken out."
    elseif #r.to > 0 then
        text = string.format("%s %s out of the bank, and %s back to %s at your next mailbox: press Send there.", what,
            one and "is" or "are", one and "goes" or "go", Util.ListText(r.to, "nobody"))
    else
        text = string.format("%s %s in your bags.", what, one and "is" or "are")
    end
    if r.why then text = text .. " Stopped: " .. r.why .. "." end
    if r.left > 0 then text = text .. string.format(" %d stack%s still in the bank.", r.left, r.left == 1 and "" or "s") end
    for _, line in ipairs(r.stay or {}) do text = text .. " " .. line .. "." end
    return text
end

-- What came out goes back to who stored it: recorded as held for them where it wasn't, and marked (Moves). Returns who
-- gets something, by first name.
local function mark(done, what)
    local undo, list, seen, names, named = {}, {}, {}, {}, {}
    for _, p in ipairs(done) do
        if p.how == "mailed" then undo[#undo + 1] = ns.Held.Claim(p.itemID, p.to, p.count) end
        local key = ns.Held.RowKey(p.link, { p.to })
        if not seen[key] then
            seen[key] = true
            list[#list + 1] = p
        end
        if not named[p.to] then
            named[p.to] = true
            names[#names + 1] = ns.MailWindow.shared.called(p.to)
        end
    end
    if #list == 0 then return names end
    ns.Moves.Returning(list, string.format("%s %s back to %s at your next mailbox: press Send there.", what,
        what:find("^%d+ items$") and "go" or "goes",
        Util.ListText(names, "nobody")), function() for i = #undo, 1, -1 do undo[i]() end end)
    return names
end

-- What is marked but wouldn't be mailed after all (a quest took it on, it is in use...): "Copper Ore stays: ...".
local function staying(done)
    local out, at, scan = {}, {}, ns.Bags.Evaluate(ns.BankAlt.Settings())
    for _, list in ipairs({ scan.mail, scan.keep, scan.unmailable }) do
        for _, item in ipairs(list) do at[ns.Routes.PickKey(item) or ""] = item end
    end
    local seen = {}
    for _, p in ipairs(done) do
        local key = ns.Held.RowKey(p.link, { p.to })
        local item = at[key]
        if not seen[key] and not (item and item.result.action == "mail") then
            item = item or at[p.link]
            out[#out + 1] = string.format("%s stays: %s", Util.LinkName(p.link) or tostring(p.link),
                tostring(item and item.result.reason or "its own rule keeps it"))
        end
        seen[key] = true
    end
    return out
end

--- Take these out of the bank (`entries`: Stored.Groups' items), one stack every INTERVAL seconds, each through every
--- check above; `back`: marked to go back to who stored them. Stops when the bank closes (for good), combat starts, the
--- bags are full or a stack doesn't come. `after(status)`: { text, warn, undo (the line with Undo says it: marked) },
--- when it is over.
function Stored.Take(entries, back, after)
    if run or #entries == 0 or ns.BankDock.Busy() then return false end
    local why = Stored.Blocker()
    if why then
        after({ text = "Nothing taken out: " .. why .. ".", warn = true })
        return false
    end
    local queue, done, what = {}, {}, Stored.What(entries)
    for _, e in ipairs(entries) do
        if not back or Stored.Refused(e) == nil then
            for _, p in ipairs(e.pieces) do queue[#queue + 1] = p end
        end
    end
    if #queue == 0 then return false end
    runs = runs + 1
    local mine = runs
    run = { of = #queue, done = 0, gone = {} }
    local i, waits, target = 1, 0, nil
    local function finish(stopped)
        run = nil
        local names, stay = {}, {}
        if back and #done > 0 then
            names = mark(done, what)
            stay = staying(done)
        end
        local text = Stored.RunText(what, { out = #done, left = #queue - #done, why = stopped, to = names, stay = stay })
        last = text
        ns.Log.Add("bank", "%s", text)
        after({ text = text, warn = stopped ~= nil or #stay > 0, undo = #names > 0 })
    end
    local step
    local function later() C_Timer.After(Stored.INTERVAL, step) end
    local function wait()
        waits = waits + 1
        if waits > Stored.WAITS then return false end
        later()
        return true
    end
    function step()
        local p = queue[i]
        local stop = mine ~= runs and "the bank closed" or Stored.Blocker()
        -- First the one before: in its bag slot, still on its way (waited for though the bank closed meanwhile: it is
        -- asked for already, and must be marked when it comes), or the game didn't move it.
        if target then
            local is = arrived(p, target)
            if is == "moving" and wait() then return end
            if is ~= true then return finish(stop or ("the bank didn't give " .. tostring(Util.LinkName(p.link) or p.link))) end
            done[#done + 1], run.done, run.gone[p.entry] = p, #done + 1, (run.gone[p.entry] or 0) + 1
            target, waits, i = nil, 0, i + 1
            ns.Board.StoredMoved(p.entry, back)
            p = queue[i]
        end
        if not p then return finish() end
        if stop then return finish(stop) end
        if run.stop then return finish("you stopped it") end
        local is, count = there(p)
        if is == "moving" and not stop and wait() then return end
        if is ~= true then return finish(tostring(Util.LinkName(p.link) or p.link) .. " changed in the bank") end
        waits = 0
        if CursorHasItem() then return finish("something is on your cursor") end
        local to = Stored.FreeSlot()
        if not to then return finish("your bags are full") end
        local container, filled = C_Container, false
        local ok, err = pcall(function()
            if count == p.count then
                container.PickupContainerItem(p.bag, p.slot)
            else
                container.SplitContainerItem(p.bag, p.slot, p.count)
            end
            -- Put down only what is in hand, and only in that slot while it is empty (another addon's hook on the pick up
            -- could have filled it: Codex review, 2026-12-29).
            filled = ns.Locks.ItemAt(to.bag, to.slot) ~= nil
            if CursorHasItem() and not filled then container.PickupContainerItem(to.bag, to.slot) end
            if CursorHasItem() then ClearCursor() end -- not taken: back where it was
        end)
        if not ok then
            pcall(ClearCursor)
            return finish("the game refused it: " .. tostring(err))
        end
        if filled then return finish("your bags changed meanwhile") end
        target = to
        later()
    end
    ns.Log.Add("bank", "taking %d stack(s) out of the bank%s", #queue, back and ", to go back" or "")
    step()
    return true
end

--- For /mw report.
function Stored.Describe(open)
    if not ns.Features.On(Stored.FEATURE) then return "off" end
    if not Stored.On() then return "no column on this character" end
    local groups = open and Stored.Groups() or nil
    local items, characters, others = Stored.Count(groups)
    return (groups and string.format("%d item(s) for %d character(s), %d other(s)", items, characters, others)
        or "the bank is closed") .. "; last taken out: " .. last
end

ns.On("BANKFRAME_OPENED", function() mailed = nil end)
ns.On("BANKFRAME_CLOSED", function()
    mailed = nil
    runs = runs + 1
end)
