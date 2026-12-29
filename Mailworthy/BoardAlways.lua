-- After a move on the Leather board (BoardCarry.lua): Always, the rest of its kind, and the question after three
-- visits (operator, 2026-12-24: "possible allow a new binding to form based on the input. can it learn over time with
-- patterns?", "Yes, three").
--
--   "All Alchemy (4)"  puts the rest of that kind, from where this one was, in the same place;
--   "Always"           saves a rule for what was moved (Moves.AlwaysOffer). To a player it asks which on the line at
--                      the top: just this item, or all its profession uses;
--   the question       the same move on three visits (Habits.lua), once; No is remembered.
--   "All 5 to Rok"     on the Bank shelf: everything there to the bank alt, to be banked there, this visit.
-- Every one of them is a press of the player's, and Undo takes it back.
local _, ns = ...

local UI, Model, Board = ns.MailWindow, ns.BoardModel, ns.Board
local S, B = UI.shared, ns.Board.shared

-- B.offer: what Always would save for the last move, or nil. B.want: the same once Always was pressed and there are
-- two to choose from: { offer, key = the moved item's }. B.rest: { name, items, move, first = the item moved }.

local function itemName(item) return ns.Util.LinkName(item.link) or "this item" end

-- Which move for each of several items: none at all to where its own rule has it (a rule that changes later is followed).
local function unlessRuled(move)
    return function(item)
        if item.ruled then
            local place, how = Model.PlaceOf(item, item.ruled)
            local to, toHow = Model.PlaceOfMove(move, item)
            if place == to and how == toHow then return nil end
        end
        return move
    end
end
Board.UnlessRuled = unlessRuled

--- Pure: "3 items go to Bob Surname, this visit.": the line after several were moved.
function Board.MovedMany(n, label, move, bankAlt, away)
    local M = ns.Moves
    local when = away and "at your next mailbox visit" or "this visit"
    local one = n == 1
    local words = ({
        [M.PERSON] = (one and "goes to " or "go to ") .. tostring(move.to) .. ", this visit",
        [M.SELL] = (one and "goes to " or "go to ") .. tostring(bankAlt) .. " to be sold, " .. when,
        [M.HOLD] = (one and "goes to " or "go to ") .. tostring(bankAlt) .. " to be banked, " .. when,
        [M.VENDOR] = (one and "waits" or "wait") .. " for the vendor, this once",
        [M.BANK] = (one and "waits" or "wait") .. " for your bank, this once",
        [M.LIST] = (one and "waits" or "wait") .. " to be listed, this once",
        [M.BAGS] = (one and "stays" or "stay") .. " in your bags" .. (away and " for now" or ", this visit"),
        [M.KEEP] = (one and "is" or "are") .. " held here for " .. tostring(move.to),
    })[move.kind]
    return string.format("%d %s %s.", n, label, words)
end

-- The rest of its kind -----------------------------------------------------------------------

--- What else of the moved item's kind stands on the board or shelf it stood on (`from`) and can go where it went:
--- what the same profession keeps, or what the same profession's binding would take.
local function restOf(item, move, from)
    if item.bound then return nil end -- soulbound: no profession's material
    local craft = item.bankFor
    local kind = not craft and ns.Moves.ProfessionOf(item) or nil
    if not (craft or kind) then return nil end
    local people, key, list = ns.Moves.People(B.result.routes), ns.Routes.PickKey(item), {}
    for _, group in ipairs({ B.result.mail, B.result.keep }) do
        for _, other in ipairs(group) do
            if Model.PlaceOf(other) == from and ns.Routes.PickKey(other) ~= key and not ns.Valuation.HardKeep(other.result) then
                local like
                if craft then
                    like = other.bankFor ~= nil and other.bankFor.id == craft.id
                else
                    local p = other.bankFor == nil and ns.Moves.ProfessionOf(other) or nil
                    like = p ~= nil and p.id == kind.id
                end
                if like and not Board.Refusal(other, move, people) then list[#list + 1] = other end
            end
        end
    end
    if #list == 0 then return nil end
    return { name = tostring((craft or kind).name), items = list, move = move, first = item }
end

--- After one item was moved and the bags were read again: what the line under the boards offers.
function Board.Offer(item, move, from)
    B.offer = move and ns.Moves.AlwaysOffer(item, move) or nil
    B.rest = move and restOf(item, move, from) or nil
end

--- "All Alchemy (4)" pressed. Undo takes the first one back with them.
function Board.MoveRest()
    local rest = B.rest
    if not rest or Board.Busy() then return false end
    local items = { rest.first }
    for _, item in ipairs(rest.items) do items[#items + 1] = item end
    Board.Dismiss()
    local n = ns.Moves.Set(rest.items, unlessRuled(rest.move), Board.MovedMany(#items, rest.name .. " materials", rest.move,
        ns.Config.BankAlt(), Board.Docked()), true)
    B.rest = nil
    B.offer = n > 0 and ns.Moves.AlwaysMany(items, rest.move, true) or nil
    Board.Refresh()
    Board.Focus(ns.Routes.PickKey(rest.first))
    return n > 0
end

-- The whole Bank shelf ------------------------------------------------------------------------
--
-- Everything this character would bank itself (BH), sent to the bank alt to be banked there (BA), at one press
-- (operator, 2026-12-28: "I want a clean way to shift all of the BH items to BA", "one visit"). Moves like any other,
-- each under its own checks, with one Undo; they don't count for the question after three visits (`quiet`), which
-- would come once for every item on the shelf.

--- What of the Bank shelf can go, and what stays: items, { { item, why }, ... }.
function Board.Bankable()
    local go, stay = {}, {}
    for _, item in ipairs(B.model.shelves[Model.BANK] or {}) do
        local why = Board.Refusal(item, { kind = ns.Moves.HOLD })
        if why then stay[#stay + 1] = { item = item, why = why } else go[#go + 1] = item end
    end
    return go, stay
end

--- The button pressed.
function Board.AllToAlt()
    if Board.Busy() or Board.Docked() or not B.model then return false end
    local go, stay = Board.Bankable()
    return #go > 0 and Board.MoveMany(go, stay, { kind = ns.Moves.HOLD, quiet = true })
end

--- Pure: its words: "All 5 to Rok", or "5 of 6 to Rok" when something there can't go. `tag`: away from the shelf.
function Board.AllToAltText(go, stay, name, tag)
    local what = stay == 0 and ("All " .. go) or string.format("%d of %d", go, go + stay)
    return what .. (tag and " BH" or "") .. " to " .. name
end

--- Its tooltip.
function Board.AllToAltTip()
    local go, stay = Board.Bankable()
    local one = #go == 1
    local text = string.format("Sends %s to %s to be banked there, this visit. Undo takes %s back, and nothing is mailed before Send.",
        one and "this item" or string.format("these %d items", #go), tostring(ns.Config.BankAlt()), one and "it" or "them")
    if #stay > 0 then text = text .. string.format(" %d can't go: %s.", #stay, stay[1].why) end
    return text
end

-- Always --------------------------------------------------------------------------------------

local function save(offer, key)
    B.offer, B.want, B.rest = nil, nil, nil
    if not ns.Moves.Always(offer) then
        ns.Moves.ForgetUndo()
        B.said = "Not saved: " .. ns.Routes.FULL .. "."
    end
    Board.Refresh()
    Board.Focus(key)
    ns.Nav.Revalidate()
end

--- Always pressed: saved at once, or, with two to choose from, asked on the line at the top.
function Board.Always()
    local offer = B.offer
    if not offer or Board.Busy() then return false end
    if not offer.ask then
        save(offer, B.offerKey)
        return true
    end
    B.want, B.offer, B.rest, B.note = { offer = offer, key = B.offerKey }, nil, nil, 1
    Board.Refresh()
    if ns.Nav.Current() then ns.Nav.Select(_G.MailworthyBoardNote1) end
    return true
end

--- What the button under the boards says.
function Board.AlwaysText(offer) return offer.ask and "Always..." or "Always: " .. offer.text end

local WHERE = { vendor = "to the vendor", bank = "to your bank", bags = "back to your bags", list = "to the auction house" }
local function whereTo(move)
    local alt = S.called(ns.Config.BankAlt() or "your bank alt")
    if move.kind == ns.Moves.SELL then return "to " .. alt .. " to be sold" end
    if move.kind == ns.Moves.HOLD then return "to " .. alt .. " to be banked" end
    return WHERE[move.kind] or ("to " .. S.called(move.to))
end

local function capital(text) return (text:sub(1, 1):upper() .. text:sub(2)) end

--- What the line at the top asks because of a move: which rule Always should save, or the question after three
--- visits. As S.Notices' entries; first in its list.
function Board.Questions()
    if Board.Busy() then return {} end
    local want = B.want
    if want then
        local ask, key = want.offer.ask, want.key
        return { { key = "want:" .. tostring(key), text = "Always send " .. S.called(ask.to) .. ":", buttons = {
            { text = ask.many and ("Just these " .. ask.just.text) or "Just this item", tip = ask.just.tip,
                press = function() save(ask.just, key) end },
            { text = capital(ask.all.short), tip = ask.all.tip, press = function() save(ask.all, key) end },
            { text = "Cancel", press = function() B.want = nil; Board.Refresh(); Board.Focus(key) end },
        } } }
    end
    local items = {}
    -- (what can't be mailed stands on no mailbox's board; at the vendor and the bank a soulbound item does)
    for _, group in ipairs({ B.result.mail, B.result.keep, Board.Docked() and B.result.unmailable or nil }) do
        for _, item in ipairs(group) do items[#items + 1] = item end
    end
    local people
    local q = ns.Habits.Question(items, function(item, move)
        people = people or ns.Moves.People(B.result.routes)
        local place, how = Model.PlaceOf(item, item.ruled or item.result)
        local to, toHow = Model.PlaceOfMove(move, item)
        return not (place == to and how == toHow) and not Board.Refusal(item, move, people)
    end)
    if not q then return {} end
    local key, offer = ns.Routes.PickKey(q.item), q.offer
    local buttons, text = {}
    local no = { q.key }
    if q.profession then
        text = string.format("You've sent %s %s %d times. Always?", S.called(q.move.to), offer.short, q.n)
        buttons[1] = { text = capital(offer.short), tip = offer.tip, press = function() save(offer, key) end }
    else
        text = string.format("You've moved %s %s %d times. Always?", itemName(q.item), whereTo(q.move), q.n)
        local ask = offer.ask
        buttons[1] = { text = ask and "Just this item" or "Always", tip = (ask and ask.just or offer).tip,
            press = function() save(ask and ask.just or offer, key) end }
        if ask then
            buttons[2] = { text = capital(ask.all.short), tip = ask.all.tip, press = function() save(ask.all, key) end }
            no[2] = ask.all.habit
        end
    end
    buttons[#buttons + 1] = { text = "No", tip = "You won't be asked about this again.", press = function()
        ns.Moves.Did("You won't be asked about that again.", ns.Habits.Never(unpack(no)))
        B.offer, B.rest = nil, nil
        Board.Refresh()
    end }
    return { { key = "habit:" .. q.key, text = text, buttons = buttons } }
end
