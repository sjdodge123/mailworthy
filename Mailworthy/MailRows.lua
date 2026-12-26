-- The mail window's two lists (MailWindow.lua): Mailing (icon, item, chip, gain) and Staying in your
-- bags (item, why), a pager each, and on a row with somewhere else to go, its switch.
--
-- A row is one button: a press locks the item (it stays in the bags) or unlocks it. The switch
-- (operator, 2026-11-29, media/bank-dock-prototype.html: "a quick toggle ... to flip each item on Bank here
-- or bank alt"; before, one button that cycled, 2026-11-14 and 2026-11-21) shows every place the item can
-- go as a segment, the one it goes to now lit: Me (its own verdict; "Here" on a banked row), Alt (a banked
-- row: the bank alt), each friend binding that takes it, each guild rule that takes it. Here and Alt are
-- saved for this character (Routes.Choose, BankWhere.lua); a binding is picked for this visit (Routes.Pick).
-- Mouse: click a segment. Controller: one D-pad stop per row (UX review U4): Square on the highlighted
-- row moves the switch to the next segment (UI.PadPick, PadKey "window" set); the segments are not D-pad
-- stops of their own (Nav.Skip).
local _, ns = ...

local UI = ns.MailWindow
local S = UI.shared
local W = ns.Widgets
local P = ns.Palette

-- The chips on the Mailing rows: { text, r, g, b }, each in its bag tag's colour with its letters
-- (Palette.lua: the tag, the glow, the chip and the tooltip agree; operator, 2026-11-13).
-- Each tag's own chip comes from Palette (its words beside its letters and colour); the ones below it
-- are this window's variations on a tag.
UI.CHIPS = {
    ah = P.Chip(P.AH),
    longshot = P.Chip(P.AH, "AH long shot"), -- the last scan far over the median (Valuation.LongShot)
    spike = P.Chip(P.AH, "AH spike"), -- a kept material at a spiking price (Valuation.Spike; 2026-12-10)
    de = P.Chip(P.DE),
    common = P.Chip(P.COMMON),
    bank = P.Chip(P.BA), -- mailed to the bank alt to bank there
    noprice = P.Chip(P.NOPRICE), -- no auction price yet: the bank alt holds it (2026-11-08)
    vendor = P.Chip(P.V), -- a V item mailed because "Send: V" is on
    friend = P.Chip(P.F), -- the chip says "to <first name>", in F's colour
    ["return"] = P.Chip(P.R), -- the chip says "back to <first name>", in R's colour
    payback = P.Chip(P.R, "PB payback"), -- a payback (Paybacks.lua): "PB back to <first name>", in R's colour
    pinned = P.Chip(P.BA, "BA pinned"), -- a bank pin (Pins.lua) to the bank alt: its tag and glow's colour
    sellpin = P.Chip(P.AH, "AH pinned"), -- an auction pin: to the bank alt, to be sold
}

--- The chip for a result: a pinned item's own, else its route's.
function UI.ChipFor(r)
    return (r.pinned and UI.CHIPS.pinned) or (r.sellPin and UI.CHIPS.sellpin) or (r.longShot and r.route == "ah" and UI.CHIPS.longshot)
        or (r.spike and r.route == "ah" and not r.to and UI.CHIPS.spike)
        or UI.CHIPS[r.route] or UI.CHIPS.common
end

--- Pure: a Mailing row's gain: "+94s 46c"; a long shot's is what it gains if it sells at the last scan's
--- price, so it says "up to" (greyed: the total doesn't count it); nothing without a gain.
function UI.GainText(r)
    if r.longShot and not r.to then return "|cffaaaaaaup to|r +" .. S.money(r.longShot.gain) end
    return r.gain and ("+" .. S.money(r.gain)) or ""
end

--- Pure: a row's item has a pick button: a binding could take it (`item.choices`), or it is banked here
--- and the bank alt could (`item.alt`: Routes.AltOffered; operator, 2026-11-21: Here / Alt).
function UI.HasPick(item)
    return type(item) == "table" and (#(item.choices or {}) > 0 or item.alt == true)
end

--- Pure: a bank-here pin's keep (not a BA pin held this visit).
function UI.PinnedHere(r)
    return r.pinned == true and ns.Valuation.Is(r, ns.Valuation.K.pinHere)
end

--- Pure: the Staying row's reason in the colour of the tag the bags show for it: BH (bank it here:
--- a bank-here pin, this character's crafting) in BH's teal, "BH " in front; the rest as it is.
function UI.StayText(r)
    local text = UI.StayReason(r)
    if r.vendorPin then return P.Hex(P.V.fg) .. "V " .. text .. "|r" end
    if UI.PinnedHere(r) or ns.Valuation.BankForCraft(r) or ns.Valuation.Is(r, ns.Valuation.K.heldFor) then
        return P.Hex(P.BH.fg) .. "BH " .. text .. "|r"
    end
    return text
end

--- Pure: an item link's color + its name (no brackets), or the link as is. The client writes the color as
--- "|cffRRGGBB" or by its name, "|cnIQ2:" (seen in game 2026-12-26: those names kept their brackets).
function UI.ItemText(link, count, stacks)
    local whole = tostring(link)
    local color, name = whole:match("(|c%x%x%x%x%x%x%x%x).-%[(.-)%]")
    if not name then color, name = whole:match("(|cn[^:|]+:).-%[(.-)%]") end
    local text = name and (color .. name .. "|r") or whole
    if count and count > 1 then text = text .. " |cffaaaaaax" .. count .. "|r" end
    if stacks and stacks > 1 then text = text .. " |cff888888(" .. stacks .. " stacks)|r" end
    return text
end

UI.LOCKED_COLOR = "|cff4da6ff" -- the bags' lock-glow blue

--- Pure: the Staying header's count, with how many of them are locked (listed first).
function UI.StayCountText(items, locked)
    local text = string.format("%d item%s", items, items == 1 and "" or "s")
    if locked > 0 then text = string.format("%s%d locked|r · %s", UI.LOCKED_COLOR, locked, text) end
    return text
end

--- Pure: a player-facing reason for an item that stays, without the advice (UI.StayReason).
function UI.WhyKept(r)
    local money = S.money
    if r.held then -- the bank alt's share, held (none set, or skipped this visit): Bags.HoldReason
        local chip = UI.ChipFor(r)
        return string.format("%s%s: %s", chip[1], r.gain and (" +" .. money(r.gain)) or "", r.held)
    end
    if r.quest then return r.quest .. " needs it" end
    local V, K = ns.Valuation, ns.Valuation.K
    if V.Is(r, K.notWorth) then
        if (r.gain or 0) <= 0 then return "sells better at a vendor" end
        return string.format("only %s more than a vendor (needs %s)", money(r.gain), money(r.threshold))
    end
    if V.Is(r, K.priceFailed) then return "the price lookup failed" end
    if V.Is(r, K.noPrice) then return r.failed and "the price lookup failed" or "no auction price yet" end
    if V.Is(r, K.locked) then return "locked (press to unlock)" end
    if V.Is(r, K.ammo) then return "ammo for your ranged weapon" end
    if V.Is(r, K.junk) then return "junk: sell it at a vendor" end
    if V.Is(r, K.trash) then return "vendor trash: sell it at a vendor" end
    if V.Is(r, K.uncommon) then return "uncommon: needs auction prices" end
    -- With the skill now (2026-11-23: a First Aid at 210 read Blacksmithing's "until skill 210" as its own).
    if r.untilSkill then
        return r.reason .. " (until skill " .. r.untilSkill
            .. (r.skillNow and (", you're at " .. r.skillNow) or "") .. ")"
    end
    if r.window then
        return string.format("%s (%s still %s)", r.reason, tostring(r.window.recipe),
            ns.TierCheck.COLORS[r.window.difficulty] or "in use")
    end
    if r.convert then return string.format("convert it: %d make a %s (pays more)", r.convert.count, r.convert.name) end
    return r.reason
end

--- Pure: a player-facing reason for an item that stays; one kept for this character's own crafting
--- says to bank it (operator, 2026-11-11), as the bag tag's B does. A price spike that a saved Here
--- holds back is said after it (Bags' `spikeHeld`): its AH is one press away.
function UI.StayReason(r)
    local text = UI.WhyKept(r)
    if ns.Valuation.BankForCraft(r) then text = "bank it: " .. text end
    if r.spikeHeld then text = text .. "; AH " .. ns.Valuation.SpikeText(r.spikeHeld) end
    return text
end

local function toggleLock(row)
    if row.item and not ns.Mailer.Busy() then
        -- A fresh lock goes to the top of Staying (locked items first): show that page.
        if not ns.Locks.IsItemLocked(row.item.itemID) then S.pages.stay = 1 end
        ns.Mailer.Dismiss() -- the list changes: the last run's receipt no longer describes it
        ns.Locks.ToggleItem(row.item.itemID, row.item.link, "Mailworthy window")
    end
end

local function rowButton(name, parent, height)
    local b = CreateFrame("Button", name, parent)
    b:SetHeight(height)
    b:SetPoint("LEFT", 16, 0)
    b:SetPoint("RIGHT", -16, 0)
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    return b, bg
end

-- A suggestion's rows, lit while its button has the mouse or the controller's highlight
-- (MailSuggestions.lua): a gold wash over the row, on the row's own texture.
local litLinks = nil -- link -> true, or nil

local function litTexture(b)
    local t = b:CreateTexture(nil, "BACKGROUND", nil, 1)
    t:SetAllPoints()
    t:SetColorTexture(1, 0.82, 0, 0.18)
    t:Hide()
    return t
end

local function applyLit(row)
    if not row.lit then return end
    if litLinks and row.item and litLinks[row.item.link] then row.lit:Show() else row.lit:Hide() end
end

--- Light the list rows holding `items` (each { link }), or none (nil).
function S.LightRows(items)
    if items and #items > 0 then
        litLinks = {}
        for _, item in ipairs(items) do
            if item.link then litLinks[item.link] = true end
        end
    else
        litLinks = nil
    end
    for _, row in ipairs(S.mailRows) do applyLit(row) end
    for _, row in ipairs(S.stayRows) do applyLit(row) end
end

--- Is the row with this item ID lit (specs)?
function UI.RowLit(itemID)
    for _, rowsOf in ipairs({ S.mailRows, S.stayRows }) do
        for _, row in ipairs(rowsOf) do
            if row.button:IsShown() and row.item and row.item.itemID == itemID then
                return row.lit ~= nil and row.lit:IsShown()
            end
        end
    end
    return false
end

-- The switch: one segment per state, at most UI.SEGMENTS; with more states the last segment stands for
-- the rest (the lit one of them, else the first), and pressing it while lit moves on among them.
-- Five since 2026-12-10: Here, Alt, a friend's binding, a guild rule and a kept row's AH each have their own.
UI.SEGMENTS = 5
-- A segment is as wide as its label needs (W.Grow; operator, 2026-11-30: "i dont like the ... collapsing
-- labels"): these are the least it takes, and its width where the client can't measure text.
local SEG_WIDTH = { Here = 44, Held = 44, Alt = 36, AH = 34, Me = 34, Friend = 52, Guild = 48 }
local SEG_OTHER = 52 -- a payback's first name
local SWITCH_ROOM = 110 -- a Mailing row's room for its switch, left of the gain: a wider one takes it from the name
local NAME_WIDTH, CHIP_WIDTH = 240, 100 -- a Mailing row's item name and its chip
local NAME_MIN = 60 -- the least the name keeps when a wide switch and a long chip take its room
local GAIN_WIDTH = 90 -- the room a Mailing row's gain has right of the switch ("+1g 84s 24c")
local STAY_NAME, STAY_REASON = 220, 236 -- a Staying row's item name, and where its reason starts

--- Pure: a Mailing row's chip and name widths: the chip as wide as its text needs (`wanted`), never under
--- CHIP_WIDTH, taking the room from the name, which gives `switchExtra` to the switch first and never
--- goes under NAME_MIN. Returns chipWidth, nameWidth.
function UI.ChipRoom(wanted, switchExtra)
    local spare = math.max(0, NAME_WIDTH - NAME_MIN - (switchExtra or 0))
    local chipExtra = math.min(spare, math.max(0, (wanted or 0) - CHIP_WIDTH))
    return CHIP_WIDTH + chipExtra, NAME_WIDTH - (switchExtra or 0) - chipExtra
end

--- Pure: the states a row's switch shows, a segment each (none: no switch), and whether the last one
--- stands for more than one state.
function UI.SegmentStates(item)
    local states = ns.Routes.PickStates(item.choices, item.alt)
    if #states < 2 then return {}, false end
    if #states <= UI.SEGMENTS then return states, false end
    local shown = {}
    for i = 1, UI.SEGMENTS - 1 do shown[i] = states[i] end
    shown[UI.SEGMENTS] = states[UI.SEGMENTS]
    for i = UI.SEGMENTS, #states do
        if states[i] == item.pickState then shown[UI.SEGMENTS] = states[i] end
    end
    return shown, true
end

--- Pure: a state's name on its segment: "Here" / "Me", "Alt", "Friend", "Guild", a payback's name.
function UI.SegmentText(item, state)
    return ns.Routes.PickLabel(state, item.choices, item.bankRow ~= nil or item.bankHere == true)
end

-- An item's switch is set to `state` (a segment by mouse, Square on the row by controller): Here and Alt
-- on a banked row are saved for this character, anything else is this visit's pick (Routes.Choose).
-- `item` is the row's as it was pressed: saving redraws the lists, and the row may hold another by then.
-- Never during a send.
local function choose(item, state)
    if not item or ns.Mailer.Busy() or not UI.HasPick(item) or state == nil then return false end
    if state == (item.pickState or ns.Routes.MINE) then return false end
    ns.lastCommand = "Mailworthy pick"
    ns.Mailer.Dismiss() -- the list changes: the last run's receipt no longer describes it
    local saved = ns.Routes.Choose(item, state, "Mailworthy window")
    S.SetFlip(saved) -- the line under the lists: what was saved, the whole profession, Undo (MailFlip.lua)
    ns.Log.Add("routes", "%s %s for %s", saved and "saved" or "picked", UI.SegmentText(item, state), tostring(item.link))
    UI.Refresh()
    return true
end

-- The switch moves on to the next state (Square on the row). On a banked row the cycle passes Alt on
-- its way to a friend or the guild: only the side it stops on stays saved, so the side it saved on the
-- press before is put back as it was once it moves on to a binding.
local passed -- { link, itemID, before }: what the last Square saved, and the entry it replaced
-- Only within one stay at the window: a side saved on an earlier visit, or before a click, is the
-- player's and is never put back (Codex review, 2026-11-29: it outlived the mailbox closing, so Square
-- on the next visit dropped the Alt saved the visit before).
function S.ForgetCycle() passed = nil end
ns.On("MAIL_CLOSED", function() passed = nil end)
local function cyclePick(item)
    if not item or ns.Mailer.Busy() or not UI.HasPick(item) then return false end
    local nextState = ns.Routes.NextPick(item.pickState or ns.Routes.MINE, item.choices, item.alt)
    local banked = nextState == ns.Routes.MINE or nextState == ns.Routes.ALT
    local was = passed
    passed = nil
    if was and was.link == item.link and item.bankRow and not banked then
        ns.BankWhere.Restore(was.itemID, was.before)
    end
    local before = ns.BankWhere.Entry(item.itemID)
    if not choose(item, nextState) then return false end
    -- A second saved side in a row (Here, then Alt: both are saved while a price spike is on, Routes.Choose)
    -- replaces the first press's save, so what is put back later is what was there before the first
    -- (Codex review, 2026-12-10: AH, Here, Alt, AH left the Here it had only passed through saved).
    if item.bankRow and banked then
        if was and was.link == item.link then before = was.before end
        passed = { link = item.link, itemID = item.itemID, before = before }
    end
    return true
end

-- A segment pressed: its state; the last segment of a long switch, pressed while lit, moves on among
-- the states it stands for.
local function pressSegment(row, seg)
    local item = row.item
    if not item or not seg.state then return false end
    passed = nil -- a click is a choice of its own: nothing Square saved before it is put back
    if seg.more and seg.state == item.pickState then
        local states = ns.Routes.PickStates(item.choices, item.alt)
        for i = UI.SEGMENTS, #states do
            if states[i] == seg.state then
                return choose(item, states[i < #states and i + 1 or UI.SEGMENTS])
            end
        end
    end
    return choose(item, seg.state)
end

--- The shown segment of the row holding `itemID` (either list) for `state`; without `state`, the one a
--- press moves the switch on to (the next state: what the single pick button did). Nil when there is none.
function UI.PickFor(itemID, state)
    for _, rows in ipairs({ S.mailRows, S.stayRows }) do
        for _, row in ipairs(rows) do
            local item = row.item
            if row.button:IsShown() and item and item.itemID == itemID and UI.HasPick(item) then
                local want = state or ns.Routes.NextPick(item.pickState or ns.Routes.MINE, item.choices, item.alt)
                local last
                for _, seg in ipairs(row.segs or {}) do
                    if seg.button:IsShown() then
                        if seg.state == want then return seg.button end
                        last = seg
                    end
                end
                if last and last.more then return last.button end
            end
        end
    end
    return nil
end

--- The lit segment's text on the row holding `itemID` ("Here", "Alt", "Guild"), or nil (specs, the report).
function UI.PickText(itemID)
    for _, rows in ipairs({ S.mailRows, S.stayRows }) do
        for _, row in ipairs(rows) do
            if row.button:IsShown() and row.item and row.item.itemID == itemID then
                for _, seg in ipairs(row.segs or {}) do
                    if seg.button:IsShown() and W.IsToggled(seg.button) then return seg.button:GetText() end
                end
            end
        end
    end
    return nil
end

--- The shown row button holding `itemID` (either list), or nil.
function UI.RowFor(itemID)
    for _, rows in ipairs({ S.mailRows, S.stayRows }) do
        for _, row in ipairs(rows) do
            if row.button:IsShown() and row.item and row.item.itemID == itemID then return row.button end
        end
    end
    return nil
end

--- Is a pick button showing on any row (the controller legend then says what Square does)?
function S.AnyPick()
    for button, row in pairs(S.pickOf) do
        if button:IsShown() and row.button:IsShown() then return true end
    end
    return false
end

-- The row now showing the item with `link`, its list turned to the page that holds it (a pick
-- can move an item from Staying to Mailing), or nil.
local function rowShowing(link)
    local lists = { { page = "mail", items = "mail", rows = S.mailRows }, { page = "stay", items = "keep", rows = S.stayRows } }
    -- The row with the pick first: what goes back to its sender (Return to sender) shares the link and
    -- has none (Codex review, 2026-11-21: Square then landed on it and did nothing).
    for _, wantPick in ipairs({ true, false }) do
        for _, list in ipairs(lists) do
            for _, row in ipairs(list.rows) do
                if row.button:IsShown() and row.item and row.item.link == link
                    and (not wantPick or UI.HasPick(row.item)) then
                    return row.button
                end
            end
        end
    end
    for _, wantPick in ipairs({ true, false }) do
        for _, list in ipairs(lists) do
            for i, item in ipairs(S.result and S.result[list.items] or {}) do
                if item.link == link and (not wantPick or UI.HasPick(item)) then
                    S.pages[list.page] = math.floor((i - 1) / #list.rows) + 1
                    UI.Refresh(true)
                    return list.rows[(i - 1) % #list.rows + 1].button
                end
            end
        end
    end
    return nil
end

--- Square on the controller's highlighted row (PadKey "window" set, switch padPick): its pick moves
--- on, as a click on the row's pick button does, and the highlight follows the item to its row.
--- Nothing on a row without a pick, nor while a send runs. Returns true when it picked.
function UI.PadPick()
    if ns.Board.Showing() then return ns.Board.PadSquare() end -- the Leather board: Square moves the item
    local row = S.rowOf[ns.Nav.Current()]
    if not (row and row.item and S.frame and S.frame:IsVisible()) then return false end
    local link = row.item.link
    if not cyclePick(row.item) then return false end
    local now = rowShowing(link)
    if now and now:IsVisible() then ns.Nav.Select(now) end
    return true
end

-- A row's segments, created at login (hidden): `name`, then `name` .. "S2" to "S5".
local function createSwitch(row, parent, name, height)
    row.segs = {}
    for j = 1, UI.SEGMENTS do
        local seg = {}
        seg.button = W.Button(parent, "Me", SEG_WIDTH.Me, function() pressSegment(row, seg) end, name .. (j > 1 and ("S" .. j) or ""))
        seg.button:SetHeight(height)
        seg.button:SetScript("OnEnter", function() S.showPickTip(row, seg.button) end)
        seg.button:SetScript("OnLeave", function()
            if type(GameTooltip) == "table" and GameTooltip:GetOwner() == seg.button then GameTooltip:Hide() end
        end)
        seg.button:Hide()
        -- One D-pad stop per row: Square moves the switch (switch padPick; off, each segment is a stop).
        if ns.Features.On("padPick") then ns.Nav.Skip(seg.button) end
        S.pickOf[seg.button] = row
        row.segs[j] = seg
    end
end

--- A row's switch for its item: a segment per place it can go (a binding that could take it; the bank
--- alt, a banked row), the one it goes to now lit, each as wide as its label. Returns the switch's width
--- (0: no switch); placeSwitch puts it on the row.
local function fillSwitch(row, item)
    local states, more = UI.SegmentStates(item)
    local total = 0
    for j, seg in ipairs(row.segs or {}) do
        local state = states[j]
        seg.state, seg.more = state, state ~= nil and more and j == UI.SEGMENTS or nil
        if state then
            local text = UI.SegmentText(item, state)
            seg.button:SetText(text .. (seg.more and "+" or ""))
            seg.width = W.Grow(seg.button, SEG_WIDTH[text] or SEG_OTHER)
            W.SetToggled(seg.button, state == (item.pickState or ns.Routes.MINE))
            seg.button:Show()
            -- While a send runs a press does nothing (choose): greyed, not live-looking (UX review M10).
            if ns.Mailer.Busy() then seg.button:Disable() else seg.button:Enable() end
            total = total + seg.width
        else
            seg.width = nil
            seg.button:Hide()
        end
    end
    return total
end

-- The shown segments side by side, the first one's left edge `x` from the row's `point` edge.
local function placeSwitch(row, point, x)
    local list = {}
    for _, seg in ipairs(row.segs or {}) do
        if seg.width then list[#list + 1] = { seg.button, seg.width } end
    end
    W.PlaceSegments(list, row.button, point, x)
end

local function createMailRows()
    for i = 1, UI.MAIL_ROWS do
        local row = {}
        local b, bg = rowButton("MailworthyMailRow" .. i, S.frame, S.MAIL_ROW - 2)
        bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.03 or 0.06)
        row.button = b
        row.lit = litTexture(b)
        row.icon = b:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(22, 22)
        row.icon:SetPoint("LEFT", 8, 0)
        row.name = W.Label(b, "GameFontHighlight")
        row.name:SetPoint("LEFT", 40, 0)
        row.name:SetWidth(NAME_WIDTH)
        row.name:SetJustifyH("LEFT")
        if row.name.SetMaxLines then row.name:SetMaxLines(2) end -- a 28 px row holds two lines, not three
        row.chipBg = b:CreateTexture(nil, "BORDER")
        row.chipBg:SetSize(CHIP_WIDTH, 16)
        row.chipBg:SetPoint("LEFT", 40 + NAME_WIDTH + 10, 0)
        row.chip = W.Label(b, "GameFontHighlightSmall")
        row.chip:SetPoint("CENTER", row.chipBg, "CENTER")
        row.gain = W.Label(b, "GameFontHighlight")
        row.gain:SetPoint("RIGHT", -8, 0)
        b:SetScript("OnClick", function() toggleLock(row) end)
        b:SetScript("OnEnter", function() S.showTooltip(row) end)
        b:SetScript("OnLeave", function() S.leaveRow(row) end)
        createSwitch(row, b, "MailworthyMailPick" .. i, 18)
        b:Hide()
        S.rowOf[b] = row
        S.mailRows[i] = row
    end
end

local function createStayRows()
    for i = 1, UI.STAY_ROWS do
        local row = {}
        local b, bg = rowButton("MailworthyStayRow" .. i, S.frame, S.STAY_ROW - 1)
        bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.02 or 0.05)
        row.button = b
        row.lit = litTexture(b)
        row.name = W.Label(b, "GameFontHighlightSmall")
        row.name:SetPoint("LEFT", 8, 0)
        row.name:SetWidth(STAY_NAME)
        row.name:SetJustifyH("LEFT")
        row.reason = W.Label(b, "GameFontHighlightSmall")
        row.reason:SetPoint("LEFT", STAY_REASON, 0)
        row.reason:SetWidth(S.WIDTH - 32 - STAY_REASON - 8)
        row.reason:SetJustifyH("LEFT")
        row.reason:SetTextColor(0.55, 0.75, 1)
        -- One line each in a 19 px row (AGENTS.md "Windows and labels": two texts never share space): a
        -- long reason is cut at the row's edge, never wrapped onto the rows above and below; the row's
        -- tooltip has it whole, for the mouse and the controller's highlight (MailTooltip).
        for _, label in ipairs({ row.name, row.reason }) do
            if label.SetWordWrap then label:SetWordWrap(false) end
        end
        b:SetScript("OnClick", function() toggleLock(row) end)
        b:SetScript("OnEnter", function() S.showTooltip(row) end)
        b:SetScript("OnLeave", function() S.leaveRow(row) end)
        createSwitch(row, b, "MailworthyStayPick" .. i, 16)
        b:Hide()
        row.staying = true
        S.rowOf[b] = row
        S.stayRows[i] = row
    end
end

-- A list's pager: "<" and "2/5  >", each a button (QoL pass, 2026-11-09: two-way; forward-only
-- before). Past the last page comes the first, before the first the last.
-- Widgets.Pager, as every other list (UX review M3: this window kept a copy of it). S.pages stays the
-- page each list is on (a lock, a pick and a fresh open set it); the pager turns it and draws it.
local pagers = {}
local function pageButton(name, list)
    local p
    p = W.Pager(S.frame, name, function()
        local items = S.result and S.result[list == "mail" and "mail" or "keep"] or {}
        S.pages[list] = p.Clamp(#items, list == "mail" and UI.MAIL_ROWS or UI.STAY_ROWS)
        UI.Refresh(true)
    end)
    p.next:Hide()
    pagers[list] = p
    return p.next
end

--- At login: both lists, their headings and pagers.
function S.CreateLists()
    local frame = S.frame
    S.mailHead = W.Label(frame, "GameFontNormal")
    S.mailHead:SetText("Mailing")
    S.mailHint = W.Label(frame, "GameFontDisableSmall")
    S.mailHint:SetText("press an item to keep it in your bags")
    S.mailCount = W.Label(frame, "GameFontHighlightSmall")
    S.mailPage = pageButton("MailworthyMailPage", "mail")
    S.mailEmpty = W.Label(frame, "GameFontDisableSmall")
    S.mailEmpty:SetText("Nothing worth mailing in your bags right now.")
    createMailRows()

    S.stayHead = W.Label(frame, "GameFontNormal")
    S.stayHead:SetText("Staying in your bags")
    S.stayCount = W.Label(frame, "GameFontHighlightSmall")
    S.stayPage = pageButton("MailworthyStayPage", "stay")
    createStayRows()
end

--- Fill the shown rows of a list from its page; returns how many show.
local function fillList(rows, items, page, perPage, fill)
    local first = (page - 1) * perPage
    local shown = 0
    for i, row in ipairs(rows) do
        local item = items[first + i]
        row.item = item
        applyLit(row)
        if item then
            fill(row, item)
            row.button:Show()
            shown = shown + 1
        else
            row.button:Hide()
        end
    end
    return shown
end

local function fillMailRow(row, item)
    local chip = UI.ChipFor(item.result)
    row.icon:SetTexture(item.icon)
    row.name:SetText(UI.ItemText(item.link, item.count, item.stacks))
    local to = item.result.to and S.firstName(item.result.to)
    local route = item.result.route
    row.chip:SetText(to and ((route == "payback" and "PB back to " or route == "return" and "back to " or "to ") .. to) or chip[1])
    row.chipBg:SetColorTexture(chip[2], chip[3], chip[4], 0.9)
    row.gain:SetText(UI.GainText(item.result))
    -- The switch sits left of the gain; what a wide one needs past its room comes off the item's name,
    -- and so does what the chip's text needs past its own ("PB back to <name>" ran past it). The name
    -- keeps NAME_MIN: the chip grows only by what is left of the name's room, and starts where the name
    -- ends (Codex review, 2026-11-30: a wide switch and a long chip slid the chip over the name and icon).
    local total = fillSwitch(row, item)
    local spare = NAME_WIDTH - NAME_MIN
    -- A gain wider than the usual ("up to +23s 25c", a long shot's) leaves the switch that much less room.
    local room = SWITCH_ROOM - math.max(0, (W.LabelWidth(row.gain) or 0) - GAIN_WIDTH)
    local switchExtra = total > 0 and math.min(spare, math.max(0, total - room)) or 0
    local chipWidth, nameWidth = UI.ChipRoom((W.LabelWidth(row.chip) or 0) + 12, switchExtra)
    row.chipBg:SetWidth(chipWidth)
    row.name:SetWidth(nameWidth)
    local chipX = 40 + nameWidth + 10
    row.chipBg:SetPoint("LEFT", chipX, 0)
    placeSwitch(row, "LEFT", chipX + chipWidth + 10)
end

local function fillStayRow(row, item)
    row.name:SetText(UI.ItemText(item.link, item.count))
    local reason = UI.StayText(item.result)
    if ns.Valuation.Is(item.result, ns.Valuation.K.locked) then reason = UI.LOCKED_COLOR .. reason .. "|r" end
    row.reason:SetText(reason)
    -- The switch at the row's right edge; the reason has the rest of the row.
    local total = fillSwitch(row, item)
    row.reason:SetWidth(S.WIDTH - 32 - STAY_REASON - 8 - (total > 0 and total + 6 or 0))
    placeSwitch(row, "RIGHT", -4 - total)
end

local function pageLabel(button, list, rows)
    local key = button == S.mailPage and "mail" or "stay"
    local p = pagers[key]
    p.page = S.pages[key]
    S.pages[key] = p.Clamp(#list, rows)
    p.Update()
end

--- Is the "press an item to keep it in your bags" hint showing (specs)?
function UI.HintShown() return S.mailHint ~= nil and S.mailHint:IsShown() == true end

--- Both lists from the scan: headings, rows, pagers, the hint and the empty line. Returns how many
--- Mailing and Staying rows show.
function S.FillLists(result, ctx)
    local t = result.totals
    for list, n in pairs({ mail = UI.MAIL_ROWS, stay = UI.STAY_ROWS }) do
        local items = result[list == "mail" and "mail" or "keep"]
        if S.pages[list] > math.max(1, math.ceil(#items / n)) then S.pages[list] = 1 end
    end
    S.mailCount:SetText(string.format("%d item%s · %d mail%s", t.items, t.items == 1 and "" or "s",
        t.mails, t.mails == 1 and "" or "s"))
    S.stayCount:SetText(UI.StayCountText(#result.keep, result.locked or 0))
    local mail = fillList(S.mailRows, result.mail, S.pages.mail, UI.MAIL_ROWS, fillMailRow)
    local stay = fillList(S.stayRows, result.keep, S.pages.stay, UI.STAY_ROWS, fillStayRow)
    pageLabel(S.mailPage, result.mail, UI.MAIL_ROWS)
    pageLabel(S.stayPage, result.keep, UI.STAY_ROWS)
    -- The hint and the pager share the heading line: at 640 wide there is room for both (at 520 the hint
    -- gave way, so it vanished exactly on long lists).
    if mail > 0 then S.mailHint:Show() else S.mailHint:Hide() end
    S.mailEmpty:SetText(UI.EmptyText(ctx.bankAlt ~= nil or ctx.isBankAlt))
    if mail > 0 then S.mailEmpty:Hide() else S.mailEmpty:Show() end
    for _, w in ipairs({ S.stayHead, S.stayCount }) do
        if stay > 0 then w:Show() else w:Hide() end
    end
    return mail, stay
end
