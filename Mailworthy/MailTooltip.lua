-- The mail window's row tooltips (MailWindow.lua): the item's own tooltip plus where it stands and
-- what a press does, for the mouse over a row and for the controller's highlight on it (Nav.OnSelect,
-- with "Press" for "Click" and, on a row with a pick, what Square does); and the pick button's
-- lines. Our own rows and GameTooltip only.
local _, ns = ...

local UI = ns.MailWindow
local S = UI.shared
local P = ns.Palette

S.rowOf = {} -- item row button -> row
S.pickOf = {} -- a row's pick button -> row

--- Pure: what a press does after the pick on a row's item (`item.choices`, `item.pickState`):
--- "Guild (to Jold)", "Alt (to Penny)", "Me", "Here"; then whether that side is saved for this
--- character (Here or Alt on a banked row) rather than picked for the visit.
local function nextPickText(item)
    local choices = item.choices or {}
    local nextState = ns.Routes.NextPick(item.pickState or ns.Routes.MINE, choices, item.alt)
    local text = ns.Routes.PickLabel(nextState, choices, item.bankRow ~= nil or item.bankHere == true)
    if nextState == ns.Routes.ALT then text = text .. " (to " .. S.firstName(ns.Config.BankAlt()) .. ")" end
    for _, r in ipairs(choices) do
        if r.key == nextState and not r.held then
            -- (a kept row's AH has no player of its own: it goes to the bank alt, to be sold)
            local to = r.ah and ns.Config.BankAlt() or ns.Routes.Recipient(r)
            text = text .. " (to " .. S.firstName(to) .. (r.ah and ", to sell" or "") .. ")"
        end
    end
    -- Releasing what is held for another character, or holding it again (Held.lua), is saved too.
    if nextState == ns.Held.KEY or item.pickState == ns.Held.KEY then return text, true, true end
    return text, item.bankRow ~= nil and (nextState == ns.Routes.MINE or nextState == ns.Routes.ALT)
end

--- Pure: the controller's line for Square on a row with a switch.
local function squareLine(item)
    local text, saved, held = nextPickText(item)
    return ns.Gamepad.Glyph(ns.Gamepad.FACE_LEFT) .. " " .. text
        .. (held and ": remembered on this character." or saved and ": where it banks, remembered." or ": where it goes this visit.")
end

--- What a row's tooltip adds under the item's own (operator, 2026-11-09: "add a click to
--- lock tooltip to the rows of items being mailed"): where the item stands, then what a press
--- does. `item` is a row's item (a scan entry), `staying` its list, `pad` the controller ("Press"
--- for "Click"), `bankAlt` the saved bank alt. Returns the two lines, and with the controller on a
--- row with a pick a third: what Square does (UX review U4). `busy`: a send is running,
--- when a press changes nothing (toggleLock), so the second line says that instead of promising
--- a lock on an item already on its way (Codex review, 2026-11-09).
UI.BUSY_LINE = "Sending: locks can't change until it's done."
function UI.TooltipLines(item, staying, pad, bankAlt, busy)
    if item.stored then return ns.Board.StoredTip(item, pad) end -- in the bank, not in the bags (BoardStored.lua)
    local r = item.result or {}
    local verb = pad and "Press" or "Click"
    local pick = pad and not busy and UI.HasPick(item) and ns.Features.On("padPick") and squareLine(item) or nil
    if ns.Board.Showing() then -- on the Leather board every item moves, and Square moves it
        pick = not busy and (not pad or ns.Features.On("padPick")) and ns.Board.MoveLine(pad) or nil
    end
    if staying then
        if ns.Valuation.Is(r, ns.Valuation.K.locked) then
            return "Locked in Mailworthy: it stays in your bags and is never mailed.",
                busy and UI.BUSY_LINE or (verb .. " to unlock."), pick
        end
        local where = (not r.moved and UI.PinnedHere(r) and "BH: it stays, to bank here: you pinned it, and "
                .. (ns.Pins.HereFor(item.itemID) and "you chose this character's bank for it" or tostring(ns.Pins.ModeText())) .. ".")
            or (r.heldFor and ("BH: held for " .. ns.Util.ListText(r.heldFor, "nobody") .. ": Send back mails it to them."))
            or (ns.Valuation.BankForCraft(r) and ("BH: bank it here: " .. UI.WhyKept(r) .. "."))
            or ("It stays: " .. UI.StayReason(r) .. ".")
        return where, busy and UI.BUSY_LINE or (verb .. " to lock it, so it always stays."), pick
    end
    local to = r.to or bankAlt
    -- On the board, their whole name: its heading is cut where the screen has no room for a long one.
    local name = to and (ns.Board.Showing() and tostring(to) or S.firstName(to))
    local where = to and ((r.route == "return" and "Going back to " or "Mailing to ") .. name
        .. (r.pinned and not r.moved and ": you pinned it for your bank alt (BA)." or ".")) or "Mailing."
    if r.moved then where = where .. " You moved it here, for this visit." end
    if r.one then where = where .. " Your binding for this item." end
    -- The pin beats this character's own profession (operator, 2026-11-13): said on the row too.
    if r.pinConflict then
        where = where .. string.format(" Your %s uses it, but the pin wins (Settings > Pinned items: Bank here keeps it).",
            tostring(r.pinConflict))
    end
    -- A spare bag handed down to an alt (HandDown.lua): why that alt.
    if r.handDown and r.to then
        where = where .. " Hand down bags: " .. ns.HandDown.ToText({ to = r.to, beats = r.handDown.beats,
            where = r.handDown.where }) .. "."
    end
    -- A food going to the character of this account it is best for (Food.lua): why that one.
    if r.food and r.to then
        where = where .. " " .. tostring(r.reason) .. "."
    end
    -- A kept material on its way to the auction house (Routes.ToAuction): a price spike moved it, or the
    -- row's AH was pressed; with a spike, both prices and what it is worth over buying it back later.
    if r.sellPin then
        where = where .. " You pinned it for the auction house (AH)."
    elseif r.sell and not r.to and not r.moved then
        if r.spike then
            where = where .. string.format(" %s: %s. Sold now, that is %s more than buying it back later at the usual price.%s",
                r.picked and "You picked AH" or "A price spike", ns.Valuation.SpikeText(r.spike), S.money(r.spike.over),
                r.picked and "" or " Here on its switch keeps it.")
        else
            where = where .. " You picked AH: to be sold, this visit only."
        end
    end
    -- A long shot (Valuation.LongShot): both prices, and what it costs if it doesn't sell.
    if r.longShot and not r.to then
        local shot = r.longShot
        -- With few listed the chance and the gain are for a lower price than the last scan's: say which.
        where = where .. string.format(" A long shot, %s to sell: %s each at the last scan%s, %s at %s."
            .. " If it doesn't sell, the listing costs %s.", ns.Valuation.ChanceText(shot.chance), S.money(shot.last),
            shot.unit ~= shot.last and string.format(" (%d listed: counted at %s)", shot.listed or 0, S.money(shot.unit)) or "",
            S.money(shot.median), ns.Valuation.UsualLabel(r), S.money(shot.cost))
    end
    return where, busy and UI.BUSY_LINE or (verb .. " to lock: it stays in your bags and is never mailed."), pick
end

-- The row whose tooltip shows (the mouse over it, or the controller's highlight on it), and
-- whether the controller put it there.
local tipRow, tipPad

-- Through TooltipDataProcessor (installed at login, as Border's line is) the lines are added each
-- time the game builds the tooltip, so a rebuild (item data arriving) keeps them. A build that
-- didn't come (no processor; the item already left its slot mid-send, so there is no item data:
-- Codex review, 2026-11-09) leaves them to showTooltip, which adds them once. `tipAdded`: this
-- showing's tooltip has them.
local tipAdded = false

--- The item whose row tooltip `tooltip` is, with Mailworthy's own lines on it, or nil: Border
--- leaves its "Alt+click to unlock" line off that tooltip (here a plain press does it). The
--- tooltip must still be the row's: the same item hovered in the bags after the controller's
--- highlight reached its row keeps Border's line (Codex review, 2026-11-09).
function UI.TooltipItem(tooltip)
    if not (tipRow and tipRow.item and ns.Features.On("tooltipLines")) then return nil end
    tooltip = tooltip or rawget(_G, "GameTooltip")
    if type(tooltip) ~= "table" or tooltip:GetOwner() ~= tipRow.button then return nil end
    return tipRow.item.itemID
end

local function addLines(tooltip)
    local where, press, pick = UI.TooltipLines(tipRow.item, tipRow.staying, tipPad, ns.Config.BankAlt(),
        ns.Mailer.Busy())
    local r = tipRow.item.result or {}
    -- A pin's line in its destination's colour (BA when mailed, BH when it stays), like its glow and tag.
    local c = r.vendorPin and P.V.fg or UI.PinnedHere(r) and P.BH.fg or r.pinned and P.BA.fg or ns.Border.COLOR
    tipAdded = true
    tooltip:AddLine(" ")
    tooltip:AddLine(where, c[1], c[2], c[3], true)
    tooltip:AddLine(press, 1, 0.82, 0, true)
    if pick then tooltip:AddLine(pick, 1, 0.82, 0, true) end
end

local function onTooltipData(tooltip, data)
    if tooltip ~= rawget(_G, "GameTooltip") then return end
    local id = UI.TooltipItem(tooltip)
    if id and type(data) == "table" and tonumber(data.id) == id then addLines(tooltip) end
end

--- At login: the row tooltip's lines join every build of the tooltip. False without the processor.
function UI.InstallTooltip()
    local processor, enum = rawget(_G, "TooltipDataProcessor"), rawget(_G, "Enum")
    local itemType = type(enum) == "table" and type(enum.TooltipDataType) == "table" and enum.TooltipDataType.Item
    if type(processor) ~= "table" or type(processor.AddTooltipPostCall) ~= "function" or itemType == nil then
        ns.Log.Add("ui", "TooltipDataProcessor missing: row tooltip lines added once, at show")
        return false
    end
    local ok, err = pcall(processor.AddTooltipPostCall, itemType, function(tooltip, data)
        local okLine, errLine = pcall(onTooltipData, tooltip, data)
        if not okLine then ns.Log.Caught("ui", "row tooltip error: %s", tostring(errLine)) end
    end)
    ns.Log.Add("ui", "row tooltip lines %s", ok and "installed" or ("failed: " .. tostring(err)))
    return ok == true
end

function S.hideTooltip()
    if not tipRow then return end
    tipRow = nil
    if type(GameTooltip) == "table" then GameTooltip:Hide() end
end

-- The Leather board's tooltips (operator, 2026-12-29: "The tooltips make it hard to see my items"): the item's own and
-- the game's "Equipped" comparisons beside it, all of them outside the window. The game puts the comparisons on the
-- side of the tooltip with more screen, which with the tooltip left of the window is over the board. Only where our own
-- rows' tooltips stand is changed: how wide and tall they are is the game's and other addons'.
local TIP_ROOM = 260 -- what an item's tooltip is wide, about: until it is built and says so
local TIP_GAP, TIP_TOP = 6, 30 -- between two of them (and the window); under the window's top edge
local OTHER = { left = "right", right = "left" }

-- The tooltips' places with the first one on side `first`: a column of their own on that side, then on the other, then
-- under one that stands already; false for one with no room at all. And how many have a place.
-- `head`: what stands over a comparison's top edge (its "Equipped" label), so one under another is that much lower.
local function arrange(first, room, tall, tips)
    local used, cols = { left = 0, right = 0 }, { left = {}, right = {} }
    local function column(side, t, force)
        if not force and used[side] + TIP_GAP + t.w > room[side] then return nil end
        local col = { x = used[side] + TIP_GAP, w = t.w, h = t.h }
        table.insert(cols[side], col)
        used[side] = col.x + t.w
        return { side = side, x = col.x, y = 0 }
    end
    local function under(side, t)
        local gap = TIP_GAP + (t.head or 0)
        for i, col in ipairs(cols[side]) do
            local last = i == #cols[side]
            if t.w <= (last and room[side] - col.x or col.w) and col.h + gap + t.h <= tall then
                local at = { side = side, x = col.x, y = col.h + gap }
                col.h, col.w = at.y + t.h, math.max(col.w, t.w)
                if last then used[side] = col.x + col.w end
                return at
            end
        end
        return nil
    end
    local places, n = {}, 0
    for i, t in ipairs(tips) do
        places[i] = i == 1 and column(first, t, true)
            or i > 1 and (column(first, t) or column(OTHER[first], t) or under(first, t) or under(OTHER[first], t)) or false
        if places[i] then n = n + 1 end
    end
    return places, n
end

--- Pure: where a board row's tooltips stand beside the window: `room` = { left, right }, the free width on its sides;
--- `tall`, the height from their top to the screen's bottom; `tips` = { { w, h, head }, ... }, the item's own first. Returns
--- { { side, x = from the window's edge, y = down from the first one's top } or false (no room for it), ... }. Left, over
--- the game's own window, unless the right has a place for more of them.
function UI.TipPlaces(room, tall, tips)
    local fits = { left = tips[1].w + TIP_GAP <= room.left, right = tips[1].w + TIP_GAP <= room.right }
    local left, nLeft = arrange("left", room, tall, tips)
    local right, nRight = arrange("right", room, tall, tips)
    if fits.left ~= fits.right then return fits.left and left or right end
    if not fits.left then return room.right > room.left and right or left end
    return nRight > nLeft and right or left
end

-- Puts the tooltip of the board's row, and the comparisons on screen with it, in those places. Nothing when the client
-- doesn't say how large they are.
local function placeTips()
    local tip, window = GameTooltip, ns.Board.Window()
    local function pixels(f, v) return v and v * (tonumber((f:GetEffectiveScale())) or 1) or nil end
    local left, right, top = pixels(window, tonumber((window:GetLeft()))), pixels(window, tonumber((window:GetRight()))),
        pixels(window, tonumber((window:GetTop())))
    local screen = pixels(UIParent, tonumber((UIParent:GetWidth())))
    if not (left and right and top and screen and screen > 0) then return end
    local frames, tips = {}, {}
    local function add(f)
        local w, h = pixels(f, tonumber((f:GetWidth()))), pixels(f, tonumber((f:GetHeight())))
        if not (w and h and w > 0 and h > 0) then return false end
        -- A comparison's "Equipped" label (ShoppingTooltipTemplate's CompareHeader) stands on its top left corner, over
        -- its own height, and can be wider than it.
        local label, head, over = rawget(f, "CompareHeader"), 0, 0
        if type(label) == "table" and label:IsShown() then
            head = pixels(label, tonumber((label:GetHeight()))) or 0
            over = math.max(0, (pixels(label, tonumber((label:GetWidth()))) or 0) - w)
        end
        frames[#frames + 1], tips[#tips + 1] = f, { w = w + over, h = h, head = head, over = over }
        return true
    end
    if not add(tip) then return end
    for _, f in ipairs(type(tip.shoppingTooltips) == "table" and tip.shoppingTooltips or {}) do
        if f:IsShown() then add(f) end
    end
    for i, at in ipairs(UI.TipPlaces({ left = left, right = screen - right }, top - TIP_TOP, tips)) do
        local f = frames[i]
        if at then
            local scale = tonumber((f:GetEffectiveScale())) or 1
            local x, y = (at.x + (at.side == "left" and tips[i].over or 0)) / scale, -(TIP_TOP + at.y) / scale
            f:ClearAllPoints()
            if at.side == "left" then
                f:SetPoint("TOPRIGHT", window, "TOPLEFT", -x, y)
            else
                f:SetPoint("TOPLEFT", window, "TOPRIGHT", x, y)
            end
        else
            f:Hide()
        end
    end
end

-- Is `tooltip` the one of a row on the board?
local function onBoard(tooltip)
    return tipRow ~= nil and (tipRow.onBoard or tipRow.stored) == true and tooltip ~= nil and tooltip == rawget(_G, "GameTooltip")
        and tooltip:GetOwner() == tipRow.button
end

local function placeBoardTips()
    if not onBoard(rawget(_G, "GameTooltip")) then return end
    local ok, err = pcall(placeTips)
    if not ok then ns.Log.Caught("ui", "board tooltip error: %s", tostring(err)) end
end

--- At login: each time the game has put its comparisons beside a tooltip (at show, and again when it is rebuilt), a
--- board row's go to their places; once more a frame later, since other addons add their lines after the comparisons
--- are up. False where the client has no such function.
function UI.InstallCompare()
    local manager = rawget(_G, "TooltipComparisonManager")
    if type(manager) ~= "table" or type(manager.AnchorShoppingTooltips) ~= "function" then
        ns.Log.Add("ui", "TooltipComparisonManager missing: comparisons on the board stand where the game puts them")
        return false
    end
    local again = false
    local ok, why = pcall(hooksecurefunc, manager, "AnchorShoppingTooltips", function(self)
        if not onBoard(self.tooltip) then return end
        placeBoardTips()
        if again then return end
        again = true
        C_Timer.After(0, function()
            again = false
            placeBoardTips()
        end)
    end)
    ns.Log.Add("ui", "board comparisons %s", ok and "installed" or ("not placed: " .. tostring(why)))
    return ok == true
end

function S.showTooltip(row, pad)
    if not row.item or type(GameTooltip) ~= "table" then return S.hideTooltip() end
    tipRow, tipPad = row, pad or false
    local slot = row.item.slots and row.item.slots[1]
    -- The Leather board's boards stand side by side: beside an item, its tooltip would cover the next one. There
    -- it opens left of the window, over the game's own; right of one that stands at the screen's left edge. Once it is
    -- built, placeTips knows how large it and its comparisons are.
    local board = row.onBoard or row.stored
    GameTooltip:SetOwner(row.button, board and "ANCHOR_NONE" or "ANCHOR_RIGHT")
    if board then
        GameTooltip:ClearAllPoints()
        local window = ns.Board.Window()
        if (tonumber((window:GetLeft())) or TIP_ROOM) < TIP_ROOM then
            GameTooltip:SetPoint("TOPLEFT", window, "TOPRIGHT", 6, -30)
        else
            GameTooltip:SetPoint("TOPRIGHT", window, "TOPLEFT", -6, -30)
        end
    end
    tipAdded = false
    if slot then pcall(GameTooltip.SetBagItem, GameTooltip, slot.bag, slot.slot) end
    -- Nothing in the slot any more (sent a moment ago): the item by its link, so the lines below
    -- still have a name over them.
    local built = GameTooltip:NumLines()
    if (tonumber(built) or 0) == 0 and row.item.link then
        pcall(GameTooltip.SetHyperlink, GameTooltip, row.item.link)
    end
    if ns.Features.On("tooltipLines") and not tipAdded then addLines(GameTooltip) end
    GameTooltip:Show()
    placeBoardTips()
end

function S.leaveRow(row)
    if tipRow == row then S.hideTooltip() end
end

-- After a redraw the row under the mouse or the highlight may hold another item, or none.
function S.refreshTooltip()
    if not tipRow then return end
    if tipRow.item and tipRow.button:IsVisible() then S.showTooltip(tipRow, tipPad) else S.hideTooltip() end
end

-- The controller's highlight (Nav) on an item row shows the tooltip the mouse gets there, with
-- "Press" for "Click"; anywhere else it goes away. A row's pick button is not a D-pad stop (Square
-- picks on the row): its mouse tooltip goes away too.
function S.OnNavSelect(button)
    local row = button and S.rowOf[button]
    if type(GameTooltip) == "table" and S.pickOf[GameTooltip:GetOwner()] then GameTooltip:Hide() end
    if row and row.item and ns.Features.On("tooltipLines") then
        UI.stats.padTips = UI.stats.padTips + 1
        S.showTooltip(row, true)
    elseif tipRow and (tipPad or not button) then
        S.hideTooltip()
    end
end

--- Pure: the switch's tooltip lines for a row's item: a title, one line per state (the current one
--- marked), what a press does and how long it lasts: Here and Alt on a banked row are saved for this
--- character, a binding is for this visit. `pad`: the controller ("Press" for "Click").
function UI.PickLines(item, pad, busy)
    local choices = item.choices or {}
    local current = item.pickState or ns.Routes.MINE
    local lines = { "Where this goes" }
    local function line(state, text)
        lines[#lines + 1] = (state == current and "> " or "   ") .. text
    end
    if item.bankRow or item.bankHere then
        line(ns.Routes.MINE, "Here: it stays, to bank on this character")
    else
        line(ns.Routes.MINE, ns.Routes.PickLabel(ns.Routes.MINE) .. ": its own rule (keep, sell or bank)")
    end
    if item.alt then
        line(ns.Routes.ALT, "Alt: to " .. S.firstName(ns.Config.BankAlt()) .. " (your bank alt)")
    end
    for _, r in ipairs(choices) do
        if r.payback then -- Paybacks.lua: something this character made for a player it owes
            line(r.key, string.format("%s: back to %s, a payback (made for them; it counts off what you owe)",
                ns.Routes.PickLabel(r.key, choices), S.firstName(r.to)))
        elseif r.handDown then -- HandDown.lua: a spare bag an alt could use
            line(r.key, string.format("%s: to %s, your alt (%s)", ns.Routes.PickLabel(r.key, choices), S.firstName(r.to),
                ns.HandDown.ToText(r)))
        elseif r.foodTo then -- Food.lua: the character of this account the food is best for
            line(r.key, string.format("%s: to %s, your character (%s)", ns.Routes.PickLabel(r.key, choices),
                S.firstName(r.to), ns.Food.ToText(r)))
        elseif r.held then -- Held.lua: stored here by another character of the account
            line(r.key, "Held: it stays for " .. ns.Util.ListText(r.names or {}, "nobody") .. " until Send back")
        elseif r.ah then -- a kept row's way to the auction house (Routes.SellChoice): this visit only
            line(r.key, string.format("AH: to %s (your bank alt), to sell; this visit only%s",
                S.firstName(ns.Config.BankAlt()), r.spike and (": " .. ns.Valuation.SpikeText(r.spike)) or ""))
        else
            line(r.key, string.format("%s: to %s (%s)", ns.Routes.PickLabel(r.key, choices), S.firstName(ns.Routes.Recipient(r)),
                ns.Routes.Describe(r)))
        end
    end
    if busy then
        lines[#lines + 1] = UI.BUSY_LINE
    elseif pad then
        lines[#lines + 1] = string.format("Press: %s.", (nextPickText(item)))
    else
        lines[#lines + 1] = "Click a place to send it there."
    end
    if not busy then
        -- What a visit's pick is, by name: a kept row's AH, a binding, or both.
        local sell, bound, held = false, false, false
        for _, r in ipairs(choices) do
            if r.held then held = true elseif r.ah then sell = true else bound = true end
        end
        local banked = item.bankRow ~= nil
        local visit = (sell and bound and "AH, a friend or the guild is") or (sell and "AH is")
            or (bound and "a friend or the guild is") or nil
        lines[#lines + 1] = (held and not visit and "Remembered on this character until more of it is stored here.")
            or (banked and visit and ("Here and Alt are remembered on this character; " .. visit .. " for this visit."))
            or (banked and "Remembered on this character until you change it.")
            or "For this visit: cleared when the mailbox closes."
    end
    return lines
end

--- The switch's tooltip (the mouse over one of its segments, `button`).
function S.showPickTip(row, button)
    if not row.item or not button or type(GameTooltip) ~= "table" then return end
    S.hideTooltip()
    GameTooltip:SetOwner(button, "ANCHOR_RIGHT")
    for i, text in ipairs(UI.PickLines(row.item, false, ns.Mailer.Busy())) do
        if i == 1 then GameTooltip:SetText(text) else GameTooltip:AddLine(text, 1, 1, 1, true) end
    end
    GameTooltip:Show()
end
