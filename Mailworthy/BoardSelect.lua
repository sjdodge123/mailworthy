-- Several items at once on the Leather board (operator, 2026-12-24: "can people use shift+control modifiers to select
-- groups or multiple items as well?"): pick them, then move or lock them together; one Undo takes it all back.
--
--   mouse        Ctrl+click adds or takes away one, Shift+click everything in between, Ctrl+click on a board's
--                picture all of it. Without a modifier key: Select, then press them
--   controller   hold Cross on an item, then Cross adds more (PadKey.lua); Square moves them, Circle lets go
--   both         on a board opened large, a button for all of it and one for each kind on it (BoardOpen.lua)
--
-- What is picked is only which items the next press is about: nothing is mailed or kept by it. An item no move can
-- take (a hard keep, one going back to its sender) can't be picked; a locked one can, to unlock it.
local _, ns = ...

local UI, Board = ns.MailWindow, ns.Board
local S, B = UI.shared, ns.Board.shared

-- B.sel: { [Routes.PickKey] = true }, or nil with none; B.anchor: the item a Shift+click counts from; B.selecting:
-- the Select button is on, so a press on an item picks it.

local function keyOf(item) return ns.Routes.PickKey(item) end
local function itemName(item) return ns.Util.LinkName(item.link) or "this item" end
local function held(name)
    local fn = rawget(_G, name)
    local ok, on = pcall(type(fn) == "function" and fn or function() return false end)
    return ok and on == true
end
local function adding() return held("IsControlKeyDown") or held("IsMetaKeyDown") end

--- Why an item can't be moved at all, for the line under the boards, or nil when it can.
function Board.WhyFixed(item)
    local r = item.result or {}
    if r.route == "return" and not r.sendBack then
        return itemName(item) .. " goes back to who mailed it while Return to sender is on."
    elseif ns.Moves.OnlyBound(item) then
        return nil -- not by mail (Moves.Refused says so on those places), but to the vendor, the bank and the bags
    elseif ns.Valuation.HardKeep(r) then
        return ns.Valuation.Is(r, ns.Valuation.K.locked) and (itemName(item) .. " is locked: press it to unlock it first.")
            or string.format("%s stays with you: %s.", itemName(item), UI.WhyKept(r))
    end
    return nil
end
local function locked(item) return ns.Valuation.Is(item.result, ns.Valuation.K.locked) end
local function pickable(item) return locked(item) or Board.WhyFixed(item) == nil end

--- What stands on a board or a shelf, in its order.
function Board.ItemsAt(key)
    for _, b in ipairs(B.model.boards) do if b.key == key then return b.items end end
    return B.model.shelves[key] or {}
end

--- The picked items of the scan on screen, in the boards' order.
function Board.Selected()
    local list = {}
    if not (B.sel and B.model) then return list end
    local function add(items)
        for _, item in ipairs(items) do if B.sel[keyOf(item)] then list[#list + 1] = item end end
    end
    for _, b in ipairs(B.model.boards) do add(b.items) end
    for _, key in ipairs(Board.Shelves()) do add(B.model.shelves[key]) end
    return list
end
function Board.Picked(item) return B.sel ~= nil and item ~= nil and B.sel[keyOf(item)] == true end

--- Let go of them. `quiet`: no redraw. True when there was something to let go.
function Board.Unselect(quiet)
    local had = B.sel ~= nil or B.selecting
    B.sel, B.anchor, B.selecting = nil, nil, nil
    if had and not quiet then Board.Draw() end
    return had == true
end

--- The bags were read again: what left them, or can't be picked any more, isn't picked.
function Board.KeepSelected()
    if not B.sel then return end
    local still
    for _, item in ipairs(Board.Selected()) do
        if pickable(item) then
            still = still or {}
            still[keyOf(item)] = true
        end
    end
    B.sel = still
end

-- Something is picked or let go: the last move's line makes way for the picked ones'.
local function begin()
    if Board.Busy() or B.carry or not Board.Showing() then return false end
    Board.Close(true)
    ns.Moves.ForgetUndo()
    B.said, B.offer, B.want, B.rest = nil, nil, nil, nil
    return true
end

--- Add an item, or take it away. False, with the reason on the line, when it can't be picked.
function Board.Select(item)
    if not item or not begin() then return false end
    local key, ok = keyOf(item), pickable(item)
    if ok then
        B.sel = B.sel or {}
        B.sel[key] = not B.sel[key] or nil
        if next(B.sel) == nil then B.sel = nil end
        B.anchor = key
    else
        B.said = Board.WhyFixed(item)
    end
    Board.Draw()
    return ok
end

--- Everything from the last one pressed to this one, on the same board; else this one.
function Board.SelectTo(item)
    if not item or not begin() then return false end
    local items, from, to = Board.ItemsAt(Board.PlaceAt(item)), nil, nil
    for i, other in ipairs(items) do
        local key = keyOf(other)
        if key == B.anchor then from = i end
        if key == keyOf(item) then to = i end
    end
    if not from or not to then
        B.sel = nil
        return Board.Select(item)
    end
    local sel
    for i = math.min(from, to), math.max(from, to) do
        if pickable(items[i]) then
            sel = sel or {}
            sel[keyOf(items[i])] = true
        end
    end
    B.sel = sel
    Board.Draw()
    return true
end

--- Those of `items` that can be picked: all of them, or none when they all were.
function Board.SelectAll(items)
    if not begin() then return false end
    local can, all = {}, true
    for _, item in ipairs(items) do
        if pickable(item) then
            can[#can + 1] = keyOf(item)
            all = all and B.sel ~= nil and B.sel[keyOf(item)] == true
        end
    end
    if #can == 0 then return false end
    local sel = B.sel or {}
    for _, key in ipairs(can) do sel[key] = not all or nil end
    B.sel = next(sel) ~= nil and sel or nil
    Board.Draw()
    return true
end

--- The Select button: on, a press on an item picks it.
function Board.ToggleSelecting()
    if B.selecting then return Board.Unselect() end
    if not begin() then return false end
    B.selecting = true
    Board.Draw()
    return true
end

--- A press on a board's picture, with Ctrl or while selecting: all of it is picked. False: it opens the board.
function Board.PressPicture(key)
    if not (adding() or B.selecting) then return false end
    Board.SelectAll(Board.ItemsAt(key))
    return true
end

--- A press on an item: true when it was about picking (else Board.lua locks or unlocks it).
function Board.PressItem(item)
    if held("IsShiftKeyDown") then
        Board.SelectTo(item)
    elseif adding() or B.selecting or (B.sel and B.ctx.pad) then
        Board.Select(item)
    elseif Board.Picked(item) and #Board.Selected() > 1 then
        Board.LockSelected()
    else
        Board.Unselect(true)
        B.anchor = keyOf(item)
        return false
    end
    return true
end

--- Pure: "3 items are locked: they stay in your bags."
function Board.LockedText(n, on)
    local one = n == 1
    if on then
        return string.format("%d item%s locked: %s in your bags.", n, one and " is" or "s are", one and "it stays" or "they stay")
    end
    return string.format("%d item%s unlocked.", n, one and " is" or "s are")
end

--- Lock the picked items, or unlock them when all of them are.
function Board.LockSelected()
    local items = Board.Selected()
    if #items == 0 or Board.Busy() then return false end
    local on, list = false, {}
    for _, item in ipairs(items) do on = on or not locked(item) end
    for _, item in ipairs(items) do
        if locked(item) ~= on then list[#list + 1] = item end
    end
    Board.Dismiss()
    Board.Unselect(true)
    for _, item in ipairs(list) do Board.Locking(item, on) end
    ns.Moves.Did(Board.LockedText(#items, on), ns.Locks.SetItems(list, on, "Leather board"))
    Board.Refresh()
    Board.Focus(keyOf(items[1]))
    return true
end

--- What the picked items are worth: what each brings at the auction house, else at a vendor.
function Board.WorthOf(items)
    local sum = 0
    for _, item in ipairs(items) do
        local ah = type(item.price) == "table" and not item.bound and tonumber(item.price.ah) or nil
        sum = sum + (ah or tonumber(item.vendor) or 0) * (item.count or 1)
    end
    return sum
end

--- "4 selected, worth 2g 10s": the line under the boards.
function Board.SelectedText(items)
    local worth = Board.WorthOf(items)
    if #items == 0 then return "Press the items to move or lock together." end
    return string.format("%d selected%s", #items, worth > 0 and (", worth " .. S.money(worth)) or "")
end

-- Kinds ---------------------------------------------------------------------------------------

local TRADE, WEAPON, ARMOR = 7, 2, 4
local function named(fn, ...)
    local api = rawget(_G, "C_Item")
    local ok, name = pcall(type(api) == "table" and api[fn] or function() return nil end, ...)
    return ok and type(name) == "string" and name ~= "" and name or nil
end

--- An item's kind, in the game's own words: "Herb", "Cloth", "Armor", "Junk"; nil when the client doesn't say.
function Board.KindOf(item)
    if item.quality == 0 then return "Junk" end
    local class, sub = tonumber(item.classID), tonumber(item.subclassID)
    if not class then return nil end
    if class == WEAPON or class == ARMOR or not sub then return named("GetItemClassInfo", class) end
    return class == TRADE and named("GetItemSubClassInfo", class, sub) or named("GetItemClassInfo", class)
end

--- The buttons over an opened board's items: all of it, then each kind there are two or more of (not all of it), the
--- most first: { { text, items, on }, ... }; none with fewer than two items to pick.
function Board.Kinds(items, most)
    local all, kinds, list = {}, {}, {}
    for _, item in ipairs(items) do if pickable(item) then all[#all + 1] = item end end
    if #all < 2 or B.ctx.busy or B.carry then return list end
    for _, item in ipairs(#all > 3 and all or {}) do
        local kind = Board.KindOf(item)
        if kind then
            if not kinds[kind] then
                kinds[kind] = { name = kind, items = {} }
                kinds[#kinds + 1] = kinds[kind]
            end
            table.insert(kinds[kind].items, item)
        end
    end
    table.sort(kinds, function(a, b)
        if #a.items ~= #b.items then return #a.items > #b.items end
        return a.name < b.name
    end)
    local function add(name, those)
        local on = true
        for _, item in ipairs(those) do on = on and Board.Picked(item) end
        list[#list + 1] = { text = string.format("%s %d", name, #those), items = those, on = on }
    end
    add("All", all)
    for _, kind in ipairs(kinds) do
        if #kind.items > 1 and #kind.items < #all and #list < most then add(kind.name, kind.items) end
    end
    return list
end

-- The controller ------------------------------------------------------------------------------

--- Can Cross be held where the highlight is: on an item of the board, with none in hand? Which item it is, or nil: a
--- redraw while the key is down can put another one on the same card.
function Board.CanHold()
    if not Board.Showing() or B.carry or B.pop or Board.Busy() or ns.Nav.Root() ~= Board.Window() then return nil end
    local row = S.rowOf[ns.Nav.Current()]
    return row and row.onBoard and row.item and ns.Routes.PickKey(row.item) or nil
end

--- Cross was held on an item: it is picked, and the next Cross adds one.
function Board.PadHold()
    local row = S.rowOf[ns.Nav.Current()]
    if row and row.item then return Board.Select(row.item) end
    return false
end
