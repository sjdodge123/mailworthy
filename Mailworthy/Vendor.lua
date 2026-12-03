-- The vendor dock (operator, 2026-12-02: "similar to the bank dock i want a vendor dock that has a vendor
-- all button"; media/vendor-dock-prototype.html, "all A"). It replaces the "Sell to this vendor" window. The
-- bank alt view tags what a vendor pays more for with V (Valuation.Verdict: "not worth it" items and grey
-- junk, priced or not), and a main gets the same tags after a Send, "so the trip to the vendor is easy". This
-- is the last step of that trip: a window of Mailworthy's own beside the merchant listing the V items in the
-- bags, each with what the vendor pays and why it is V, a Sell | Keep switch on each row, and Vendor all. A
-- press on a row sells just that item.
--
-- Safety, in the order a player would worry about it:
--   * nothing is sold without a press, and only what the dock lists;
--   * only V verdicts are listed, valued as the tags are (BankAlt.Settings), so what is sold is what is
--     tagged: never a locked item, a soulbound or quest item, a tool, an item a quest or a profession of
--     this character needs, or one the auction house or disenchanting pays more for (none of those has a V
--     verdict); an item a friend's binding takes is F, not V, so it is never listed;
--   * an item another player mailed this character (the mail ledger, Returns.Current) is never sold,
--     whatever its tag: it may go back to them (Return to sender), and the dock says how many stayed for
--     that reason (2026-11-13);
--   * Keep (pick 3A) is a Mailworthy lock, the same as Alt+click / L3: saved, the item stays in the bags and
--     is never mailed or sold until it is unlocked; the dock lists what was kept this visit under Kept, so it
--     can be flipped back;
--   * the merchant's Buyback tab holds the last BUYBACK (12) stacks. Vendor all sells every listed stack in
--     one run; when the run would push a stack out of the Buyback tab (what it holds now, GetNumBuybackItems,
--     plus the run's stacks, past 12) it asks once first (pick 2A: a Widgets.ConfirmButton armed only then),
--     and the line after the run says how many can't be bought back;
--   * each slot is re-read right before it is sold (same item, same count, not locked by the game, still
--     sold by a vendor, not owed back); anything that changed is skipped;
--   * before every stack: the merchant's event says it is open and its window is shown, and combat hasn't
--     started; selling stops when the merchant closes (for good: reopening it doesn't resume the run) or
--     combat starts. Selling is C_Container.UseContainerItem on a bag slot with a merchant open, what a
--     right-click does; with no merchant open the same call uses the item, so the check comes first.
--
-- The way in: it opens beside the merchant when the merchant opens with something to list (pick 1A, switch
-- vendorDock); the "Mailworthy: sell V (n)" button under the merchant window (created at login on UIParent,
-- then parented, like the mail and bank buttons; switch vendorButton), Triangle with a controller while the
-- merchant window has focus (PadKey "merchant" set, switch padVendor), and /mw vendor. The window is one of
-- Mailworthy's own (Nav + PadKey "settings" set): every control is a button, and a row's two segments are
-- D-pad stops beside it.
local _, ns = ...

local Vendor = {}
ns.Vendor = Vendor

Vendor.BUYBACK = 12     -- stacks the merchant's Buyback tab holds
Vendor.INTERVAL = 0.25  -- seconds between two sales
Vendor.ROWS = 8         -- item rows a page (both lists share them)
Vendor.GAP = 8          -- between the merchant window and the dock
Vendor.SETTLE = 0.3     -- seconds after the merchant opens to look again for its window

local W = ns.Widgets
local P = ns.Palette
-- As wide as the bank dock: a row's two lines each stay on one line, its switch as wide as its labels need.
local WIDTH, ROW = 580, 30
local SEG_MIN = { 44, 44 } -- Sell, Keep: the least each takes, and its width where the client can't measure
local SEG_GAP = 6          -- between a row and its switch
local PRICE_LEAST = 90     -- the price column: the least it takes (it grows with the widest price shown)
local NAME_LEAST = 220     -- the item's name and reason: the least they keep; past it the dock gets wider
local rowWidth             -- a row's width at WIDTH (the switch's room taken off)
local button, win, frame, pager
local docker            -- Widgets.Docker: keeps the dock beside the merchant window
local wanted = false    -- the merchant opened with something to list and its window isn't up yet: the dock
                        -- opens once it is (or after SETTLE without it)
local visits = 0        -- counts merchant openings: a timer from an earlier one does nothing
local rows = {}
local sellHead, keptHead, emptyLabel, heldLabel, totalLabel, statusLabel, sellButton, doneButton
local open = false      -- a merchant window is open (MERCHANT_SHOW .. MERCHANT_CLOSED)
local selling = false
local runs = 0          -- counts runs and merchant closings: a step of an older run never sells anything
local listed = { sell = {}, kept = {} } -- the items the dock lists: what Vendor all sells, and what was kept
local kept = {}         -- itemID -> true: kept (locked) from this dock since the merchant opened
local status            -- { text, warn }: the line after a run
local heldForReturn = 0 -- V stacks left off the list: another player mailed them here
local asked             -- the stacks Vendor all's question named (Codex review, 2026-12-02: a refresh while it
                        -- asked changed the list, and the second press sold more than the question said)

local function money(c) return ns.Valuation.Money(c) end

function Vendor.Frame() return frame end
function Vendor.Button() return button end
function Vendor.Busy() return selling end
--- The items the dock lists (`sell`: Vendor all sells them; `kept`: kept this visit), for specs.
function Vendor.Listed() return listed end
function Vendor.StatusText() return status and status.text or nil end
--- The dock's shown lines (headings, the empty line, what stayed for Return to sender, the total, the line
--- after a run), for specs.
function Vendor.Text()
    local lines = {}
    for _, label in ipairs({ sellHead, emptyLabel, keptHead, heldLabel, totalLabel, statusLabel }) do
        if label and label:IsShown() and label:GetText() then lines[#lines + 1] = label:GetText() end
    end
    return table.concat(lines, "\n")
end

--- The merchant window on screen, to dock to: the game's MerchantFrame while it is visible, else nil (not
--- up yet, or an addon shows its own window in its place and keeps MerchantFrame shown out of sight:
--- BetterBags Next's vendor panel does, 2026-12-03). A window, not proof of a merchant: Vendor.AtMerchant
--- decides what may be sold.
function Vendor.Host()
    local merchant = rawget(_G, "MerchantFrame")
    if type(merchant) ~= "table" or type(merchant.IsVisible) ~= "function" then return nil end
    return merchant:IsVisible() == true and merchant or nil
end

--- True while a merchant window is open (the event pair, and the frame when the game has one).
function Vendor.AtMerchant()
    if not open then return false end
    local merchant = rawget(_G, "MerchantFrame")
    return type(merchant) ~= "table" or type(merchant.IsShown) ~= "function" or merchant:IsShown() == true
end

--- How many stacks the merchant's Buyback tab holds now (GetNumBuybackItems, Forever's
--- Blizzard_UIPanels_Game/Vanilla/MerchantFrame.lua), or 0 when the client can't say.
function Vendor.Buyback()
    local n = ns.Util.Call(rawget(_G, "GetNumBuybackItems"))
    return type(n) == "number" and n or 0
end

--- What another player mailed this character and it hasn't mailed back (item ID -> list), or {}.
--- Read from the mail ledger whatever the Return to sender switch says: turning that button off
--- doesn't make another player's item ours to sell (Codex review, 2026-11-13).
local function owedBack()
    if not ns.Ledger then return {} end
    local ok, owed = pcall(ns.Returns.Current)
    return ok and type(owed) == "table" and owed or {}
end

local function name(item) return (tostring(item.link):match("%[(.-)%]") or tostring(item.link)):lower() end
local function byName(a, b)
    if name(a) ~= name(b) then return name(a) < name(b) end
    return tostring(a.itemID) < tostring(b.itemID)
end

--- What the bags hold for the dock, valued as the bag tags are (BankAlt.Settings): { sell = {items with a V
--- verdict a vendor pays for}, kept = {items kept from the dock this visit, locked} }, each list by name.
--- Never an item another player mailed this character (owedBack): those may go back to them.
function Vendor.Items()
    local out = { sell = {}, kept = {} }
    local result = ns.Bags.Evaluate(ns.BankAlt.Settings())
    local owed = owedBack()
    heldForReturn = 0
    for _, list in ipairs({ result.keep, result.mail }) do
        for _, item in ipairs(list) do
            local isV = ns.Valuation.Verdict(item, ns.Config.BanksHere()) == "v"
            if isV and owed[item.itemID] and #owed[item.itemID] > 0 then
                heldForReturn = heldForReturn + #item.slots
                isV = false
            end
            if isV and not item.locked and not item.noValue and (item.vendor or 0) > 0 then
                out.sell[#out.sell + 1] = item
            elseif item.locked and kept[item.itemID] then
                out.kept[#out.kept + 1] = item
            end
        end
    end
    table.sort(out.sell, byName)
    table.sort(out.kept, byName)
    return out
end

--- Pure: the bag stacks of `items`, in bag order: { bag, slot, itemID, link, count, price } (price = what
--- the vendor pays for the stack).
function Vendor.StacksOf(items)
    local stacks = {}
    for _, item in ipairs(items or {}) do
        for _, s in ipairs(item.slots or {}) do
            stacks[#stacks + 1] = { bag = s.bag, slot = s.slot, itemID = item.itemID, link = item.link,
                count = s.count, price = (item.vendor or 0) * s.count }
        end
    end
    table.sort(stacks, function(a, b)
        if a.bag ~= b.bag then return a.bag < b.bag end
        return a.slot < b.slot
    end)
    return stacks
end

--- Pure: a list of stacks as one string (bag, slot, item, count each): two lists sell the same only when equal.
function Vendor.Signature(stacks)
    local parts = {}
    for i, st in ipairs(stacks or {}) do parts[i] = table.concat({ st.bag, st.slot, st.itemID, st.count }, ":") end
    return table.concat(parts, ",")
end

--- Every bag stack the dock would sell, in bag order (Vendor.StacksOf of Vendor.Items' `sell`).
function Vendor.Stacks()
    return Vendor.StacksOf(Vendor.Items().sell)
end

--- Pure: what the vendor pays for `items` (copper).
function Vendor.Total(items)
    local total = 0
    for _, s in ipairs(Vendor.StacksOf(items)) do total = total + s.price end
    return total
end

-- The dock's words for Bags.StillThere's checks (the log shows them).
local RECHECK = {
    looseLink = true,
    noValue = true,
    -- Another player mailed it here since the list was made: never sold (Vendor.Items leaves those off).
    owed = function(itemID)
        local list = owedBack()[itemID]
        return type(list) == "table" and #list > 0
    end,
    words = { noValue = "no vendor buys it", owed = "another player mailed it to you" },
}
for check, text in pairs(ns.Bags.RECHECK_WORDS) do RECHECK.words[check] = text end -- the shared ones

--- Is this stack still what was listed? (the bag slot re-read right before the sale; Bags.StillThere:
--- the shared re-check.)
function Vendor.StillThere(stack)
    return ns.Bags.StillThere(stack, RECHECK)
end

--- Pure: how many of a run's `n` stacks would fall out of a Buyback tab already holding `held`.
function Vendor.PastBuyback(n, held)
    return math.max(0, (held or 0) + (n or 0) - Vendor.BUYBACK)
end

--- Pure: the line after a run. `lost`: stacks the Buyback tab no longer holds.
function Vendor.RunText(sold, total, skipped, why, lost)
    local text = string.format("Sold %d stack%s for %s.", sold, sold == 1 and "" or "s", money(total))
    if skipped > 0 then text = text .. string.format(" Skipped %d that changed.", skipped) end
    if why then text = text .. " Stopped: " .. why .. "." end
    if sold > 0 then
        if (lost or 0) > 0 then
            text = text .. string.format(" The Buyback tab holds the last %d; the first %d can't be bought back.",
                Vendor.BUYBACK, lost)
        else
            text = text .. " The merchant's Buyback tab has them if you change your mind."
        end
    end
    return text
end

--- Sell these stacks, one every INTERVAL seconds. Stops when the merchant closes or combat starts.
function Vendor.Sell(stacks)
    if selling or #stacks == 0 then return false end
    -- Folded (Widgets.Fold): the list isn't on screen, so nothing is sold, whatever asked (Codex review, 2026-12-03).
    if W.Folded(frame) then return false end
    if not Vendor.AtMerchant() then
        status = { text = "Nothing sold: open a merchant window to sell.", warn = true }
        Vendor.Refresh()
        return false
    end
    selling = true
    runs = runs + 1
    local run = runs
    local held = Vendor.Buyback()
    local i, sold, total, skipped = 0, 0, 0, 0
    local function finish(why)
        selling = false
        local text = Vendor.RunText(sold, total, skipped, why, Vendor.PastBuyback(sold, held))
        status = { text = text, warn = why ~= nil or Vendor.PastBuyback(sold, held) > 0 }
        ns.Log.Add("vendor", "%s", text)
        ns.Print(text)
        Vendor.Refresh()
    end
    local function step()
        if run ~= runs or not Vendor.AtMerchant() then return finish("the merchant closed") end
        if InCombatLockdown() then return finish("combat") end
        i = i + 1
        local stack = stacks[i]
        if not stack then return finish() end
        local ok, why = Vendor.StillThere(stack)
        if ok then
            local okUse, err = pcall(C_Container.UseContainerItem, stack.bag, stack.slot)
            if okUse then
                sold, total = sold + 1, total + stack.price
            else
                skipped = skipped + 1
                ns.Log.Add("vendor", "selling %s failed: %s", tostring(stack.link), tostring(err))
            end
        else
            skipped = skipped + 1
            ns.Log.Add("vendor", "skipped %s (bag %d slot %d): %s", tostring(stack.link), stack.bag, stack.slot, why)
        end
        C_Timer.After(Vendor.INTERVAL, step)
    end
    ns.Log.Add("vendor", "selling %d stack(s)", #stacks)
    Vendor.Refresh() -- "Selling...": the switches are off until it is done
    step()
    return true
end

-- The window ----------------------------------------------------------------------------------

--- Pure: the merchant button's text.
function Vendor.ButtonText(n, pad)
    local text = n > 0 and string.format("Mailworthy: sell V (%d)", n) or "Mailworthy: no V items"
    return pad and (text .. " " .. ns.Gamepad.Glyph(ns.Gamepad.FACE_TOP, 14)) or text
end

--- Pure: a row's reason: why the item is V, or that it was kept.
function Vendor.WhyText(item, kind)
    if kind == "kept" then return "kept: locked, it stays in your bags. Flip it to Sell to sell it." end
    local r = item.result or {}
    if r.vendorPin then return "you pinned it for the vendor" end
    return tostring(r.reason or "a vendor pays more for it"):gsub("^bank: ", "")
end

--- Pure: a row's tooltip: its reason in full (the row cuts a long one at its edge), then what a press does.
function Vendor.RowTip(item, kind)
    return Vendor.WhyText(item, kind) .. "\n"
        .. (kind == "sell" and "Press: sell just this item." or "Flip it to Sell to unlock it and sell it.")
end

--- Pure: Vendor all's text. `stacks`: how many it would sell; `total`: for how much.
function Vendor.AllText(stacks, total, busy, atMerchant)
    if busy then return "Selling..." end
    if stacks == 0 then return "Nothing to sell" end
    if not atMerchant then return "Open a merchant to sell" end
    return string.format("Vendor all (%d) for %s", stacks, money(total))
end

--- Pure: a folded dock's line: "3 stacks · 3s 63c".
function Vendor.FoldLine(stacks, total)
    if (stacks or 0) == 0 then return "nothing to sell" end
    return string.format("%d stack%s · %s", stacks, stacks == 1 and "" or "s", money(total))
end

--- Pure: Vendor all's question before a run that would push stacks out of the Buyback tab.
function Vendor.ConfirmText(stacks)
    return string.format("Sell %d? Buyback keeps the last %d", stacks, Vendor.BUYBACK)
end

local function stackCount(items)
    local n = 0
    for _, item in ipairs(items) do n = n + #(item.slots or {}) end
    return n
end

--- A folded dock's line, from the bags as they are now.
function Vendor.FoldText()
    if selling then return "selling" end
    local items = Vendor.Items().sell
    return Vendor.FoldLine(stackCount(items), Vendor.Total(items))
end

-- A row's Sell | Keep: one of its two segments pressed. Keep locks the item (Locks: saved, never mailed or
-- sold); Sell unlocks one kept here.
local function choose(item, keep)
    if not item or selling then return false end
    local locked = ns.Locks.IsItemLocked(item.itemID)
    if keep == locked then return false end
    ns.lastCommand = "Mailworthy vendor dock switch"
    ns.Locks.ToggleItem(item.itemID, item.link, "vendor dock")
    kept[item.itemID] = keep or nil
    status = nil
    Vendor.Refresh()
    return true
end

local function createRow(i)
    local row = { segs = {} }
    local b = CreateFrame("Button", "MailworthyVendorRow" .. i, frame)
    b:SetHeight(ROW - 2)
    b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.03 or 0.06)
    row.button = b
    row.icon = b:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(22, 22)
    row.icon:SetPoint("LEFT", 8, 0)
    row.name = W.Label(b, "GameFontHighlight")
    row.name:SetPoint("TOPLEFT", 40, -2)
    row.name:SetJustifyH("LEFT")
    row.why = W.Label(b, "GameFontHighlightSmall")
    row.why:SetPoint("BOTTOMLEFT", 40, 2)
    row.why:SetJustifyH("LEFT")
    row.price = W.Label(b, "GameFontHighlightSmall")
    row.price:SetPoint("RIGHT", -8, 0)
    row.price:SetJustifyH("RIGHT")
    -- One line each: a long reason is cut at the row's edge, never wrapped onto the name above it; the row's
    -- tooltip has it whole.
    for _, label in ipairs({ row.name, row.why, row.price }) do
        if label.SetWordWrap then label:SetWordWrap(false) end
    end
    b:SetScript("OnClick", function()
        if row.item and row.kind == "sell" and not selling then Vendor.Sell(Vendor.StacksOf({ row.item })) end
    end)
    W.Tip(b, function() return row.item and (tostring(row.item.link):match("%[(.-)%]") or "") or "" end, function()
        if not row.item then return "" end
        return Vendor.RowTip(row.item, row.kind)
    end)
    local placed = {}
    for j, keep in ipairs({ false, true }) do
        local label = keep and "Keep" or "Sell"
        local seg = W.Button(frame, label, SEG_MIN[j], function() choose(row.item, keep) end,
            "MailworthyVendorRow" .. i .. label)
        seg:SetHeight(20)
        placed[j] = { seg, W.Grow(seg, SEG_MIN[j]) }
        seg:Hide()
        W.Tip(seg, nil, keep and ("Keep: lock it (the same as Alt+click, or "
            .. ns.Gamepad.Name(ns.Gamepad.STICK_LEFT_PRESS) .. " on a controller). It stays in your bags and is"
            .. " never mailed or sold until you unlock it.")
            or "Sell: on the list, for Vendor all or a press on the row. A kept item is unlocked.")
        row.segs[j] = seg
    end
    -- The row takes what the switch leaves: 16 px each side of the window, the switch at the right edge.
    local x = W.PlaceSegments(placed, b, "RIGHT", SEG_GAP)
    rowWidth = WIDTH - 32 - x
    b:SetWidth(rowWidth)
    row.name:SetWidth(rowWidth - 44 - PRICE_LEAST)
    row.why:SetWidth(rowWidth - 44 - PRICE_LEAST)
    b:Hide()
    rows[i] = row
end

function Vendor.Create()
    if frame then return frame end
    -- Folded (Widgets.Fold): "Mailworthy: vendor · 3 stacks · 3s 63c". It opens by itself, so a fold is
    -- remembered (pick 3A); no fold while Vendor all is selling.
    win = W.Shell({ name = "MailworthyVendorFrame", width = WIDTH, height = 200, title = "Mailworthy: vendor",
        log = "vendor dock", summary = Vendor.FoldText, busy = Vendor.Busy, remember = true,
        refresh = function() Vendor.Refresh() end,
        sub = "What your bags hold that is tagged V: a vendor pays more than the auction house or disenchanting"
            .. " would bring. Flip a row to Keep to lock it." })
    frame = win.frame
    docker = W.Docker(frame, Vendor.GAP, Vendor.GAP)
    -- With a controller, Triangle on the merchant window opens a folded dock: no merchant window of the
    -- game's on screen, or that key switched off, and it doesn't fold (Widgets `stuck`).
    W.FoldOptions(frame, { padBack = function()
        return Vendor.Host() ~= nil and ns.Features.On("padVendor") and ns.Features.On("vendorButton")
    end })
    sellHead = W.Label(frame, "GameFontNormal")
    keptHead = W.Label(frame, "GameFontNormal")
    keptHead:SetText("Kept  |cffaaaaaalocked: it stays in your bags; flip it back to sell it|r")
    emptyLabel = W.Label(frame, "GameFontDisableSmall")
    heldLabel = W.Label(frame, "GameFontDisableSmall")
    heldLabel:SetWidth(WIDTH - 56)
    heldLabel:SetJustifyH("LEFT")
    totalLabel = W.Label(frame, "GameFontHighlight")
    statusLabel = W.Label(frame, "GameFontHighlightSmall")
    statusLabel:SetWidth(WIDTH - 56)
    statusLabel:SetJustifyH("LEFT")
    for i = 1, Vendor.ROWS do createRow(i) end
    pager = W.Pager(frame, "MailworthyVendorPage", function() Vendor.Refresh() end)
    -- Vendor all (pick 2A): one press sells every listed stack; a run that would push stacks out of the
    -- Buyback tab asks once first.
    -- The second press sells what the question named (`asked`), never a list that changed since; a
    -- refresh that changes the list takes the question back (Vendor.Refresh).
    sellButton = W.ConfirmButton(frame, "", nil, 260, function()
        local stacks = asked or Vendor.StacksOf(listed.sell)
        asked = nil
        if #stacks > 0 then Vendor.Sell(stacks) end
    end, "MailworthyVendorSell", function(self)
        asked = Vendor.StacksOf(listed.sell)
        self:SetText(Vendor.ConfirmText(#asked))
    end, function()
        asked = nil
        return Vendor.PastBuyback(stackCount(listed.sell), Vendor.Buyback()) > 0
    end)
    W.Tip(sellButton, "Vendor all", "Sells every stack listed under To sell, one after another. Each is checked"
        .. " again right before it sells; it stops when the merchant closes or combat starts. The merchant's"
        .. " Buyback tab holds the last " .. Vendor.BUYBACK .. ": past that it asks first.")
    doneButton = win.Done("MailworthyVendorDone") -- "Done", like every window (UX review U6)
    -- The way in at the merchant: created on UIParent, then parented (MailButton's reason).
    local merchant = rawget(_G, "MerchantFrame")
    if type(merchant) == "table" and ns.Features.On("vendorButton") and not InCombatLockdown() then
        button = CreateFrame("Button", "MailworthyVendorButton", UIParent, "UIPanelButtonTemplate")
        button:SetParent(merchant)
        button:SetSize(190, 22)
        W.FitHost(button, 190)
        -- Under the merchant window on the right: its own tabs hang from the bottom-left corner.
        button:SetPoint("TOPRIGHT", merchant, "BOTTOMRIGHT", -6, -3)
        button:SetScript("OnClick", function() Vendor.Toggle("vendor button") end)
        ns.Log.Add("vendor", "button created under MerchantFrame")
    else
        ns.Log.Add("vendor", "no merchant button (%s)", ns.Features.On("vendorButton") and "no MerchantFrame, or combat"
            or "/mw feature vendorButton on, then /reload")
    end
    ns.Log.Add("ui", "vendor dock created")
    return frame
end

-- Docked to the merchant window (tester, 2026-12-03: "mailworthy vendor menu needs to dock to the merchant
-- window"): on its right; with no room there, on its left; with room on neither side, at the screen's right
-- edge. Anchored to the merchant window, so it moves with it (Widgets.Docker: the bank dock's placer and
-- follower).
--
-- Follow the merchant window. The game shows MerchantFrame from PLAYER_INTERACTION_MANAGER_FRAME_SHOW
-- (Blizzard_UIPanels_Game: Shared/PlayerInteractionFrameManager.lua, MerchantFrame_MerchantShow), not from
-- MERCHANT_SHOW, which is all Mailworthy hears: at that event the window may not be up yet, and the dock,
-- placed once, stayed in the middle of the screen. So this runs at every refresh and twice after the
-- merchant opens, as the bank dock's does. True when the window changed.
local function follow()
    return docker ~= nil and docker.Follow(open and Vendor.Host() or nil)
end

local function fillRow(row, item, kind)
    row.item, row.kind = item, kind
    row.icon:SetTexture(item.icon)
    row.name:SetText(ns.MailWindow.ItemText(item.link, item.count, item.stacks))
    row.why:SetText(P.Hex(kind == "kept" and { 0.6, 0.6, 0.6 } or P.V.fg) .. Vendor.WhyText(item, kind) .. "|r")
    row.price:SetText(money((item.vendor or 0) * (item.count or 1)))
    local priceWidth = W.LabelWidth(row.price)
    for j, seg in ipairs(row.segs) do
        W.SetToggled(seg, (j == 2) == (kind == "kept"))
        seg:Show()
        if selling then seg:Disable() else seg:Enable() end
    end
    row.button:Show()
    return priceWidth
end

-- The price column as wide as the widest price shown, the name and reason the rest of the row; when they
-- would keep less than NAME_LEAST, the dock gets wider (AGENTS "Windows and labels": a price never runs into
-- the name; Codex review, 2026-12-02).
--- Pure: the price column's width for the widest price shown (`priceWidth`, nil where the client can't
--- measure), and how much wider than WIDTH the dock gets so the name and reason keep NAME_LEAST, for rows of
--- `width` at WIDTH.
function Vendor.Columns(width, priceWidth)
    local price = math.max(PRICE_LEAST, (priceWidth or 0) + 8)
    return price, math.max(0, NAME_LEAST - (width - 44 - price))
end

local function fitColumns(priceWidth)
    local price, extra = Vendor.Columns(rowWidth, priceWidth)
    frame:SetWidth(WIDTH + extra)
    for _, row in ipairs(rows) do
        row.button:SetWidth(rowWidth + extra)
        row.name:SetWidth(rowWidth + extra - 44 - price)
        row.why:SetWidth(rowWidth + extra - 44 - price)
    end
    return extra
end

function Vendor.Refresh()
    follow()
    local shown = frame ~= nil and frame:IsShown()
    -- One scan a refresh: for the button's count (while a merchant is open) and for the dock.
    local items = not selling and ((button and open) or shown) and Vendor.Items() or nil
    if button then
        button:SetText(Vendor.ButtonText(open and stackCount((items or listed).sell) or 0, ns.MailButton.GamepadUI()))
    end
    if not shown then return end
    if items then listed = items end
    local all = {}
    for _, item in ipairs(listed.sell) do all[#all + 1] = { item = item, kind = "sell" } end
    for _, item in ipairs(listed.kept) do all[#all + 1] = { item = item, kind = "kept" } end
    local _, _, first = pager.Clamp(#all, Vendor.ROWS)
    local nStacks = stackCount(listed.sell)
    sellHead:SetText(string.format("To sell  |cffaaaaaapress a row to sell just that one; %d stack%s|r", nStacks,
        nStacks == 1 and "" or "s"))
    win.at(sellHead, 22, -78)
    local y = -98
    keptHead:Hide()
    if #listed.sell == 0 and first == 0 then
        emptyLabel:SetText(Vendor.AtMerchant() and "Nothing in your bags is tagged V." or "Open a merchant window to sell.")
        win.at(emptyLabel, 28, y)
        emptyLabel:Show()
        y = y - 20
    else
        emptyLabel:Hide()
    end
    local keptShown, widest = false, 0
    for i, row in ipairs(rows) do
        local entry = all[first + i]
        if entry then
            if entry.kind == "kept" and not keptShown then
                keptShown = true
                y = y - 6
                win.at(keptHead, 22, y)
                keptHead:Show()
                y = y - 20
            end
            widest = math.max(widest, fillRow(row, entry.item, entry.kind) or 0)
            win.at(row.button, 16, y)
            y = y - ROW
        else
            row.item, row.kind = nil, nil
            row.button:Hide()
            for _, seg in ipairs(row.segs) do seg:Hide() end
        end
    end
    fitColumns(widest)
    y = y - 6
    if pager.Update() then
        win.at(pager.next, -24, y, "TOPRIGHT")
        y = y - 28
    end
    if heldForReturn > 0 then
        heldLabel:SetText(string.format("%d V stack%s left off: another player mailed %s to you"
            .. " (Return to sender at a mailbox).", heldForReturn, heldForReturn == 1 and "" or "s",
            heldForReturn == 1 and "it" or "them"))
        win.at(heldLabel, 28, y)
        heldLabel:Show()
        y = W.Under(heldLabel, y, 16, 4)
    else
        heldLabel:Hide()
    end
    local total = Vendor.Total(listed.sell)
    if nStacks > 0 then
        totalLabel:SetText(string.format("The vendor pays %s for %d stack%s.", money(total), nStacks,
            nStacks == 1 and "" or "s"))
        win.at(totalLabel, 28, y)
        totalLabel:Show()
        y = y - 22
    else
        totalLabel:Hide()
    end
    if status then
        statusLabel:SetText((status.warn and "|cffffb060" or "|cffb6ff9a") .. status.text .. "|r")
        win.at(statusLabel, 28, y)
        statusLabel:Show()
        y = W.Under(statusLabel, y, 16, 6)
    else
        statusLabel:Hide()
    end
    -- The list changed while Vendor all asked (a stack looted, sold, kept): the question is taken back.
    if asked and W.Armed(sellButton) and Vendor.Signature(asked) ~= Vendor.Signature(Vendor.StacksOf(listed.sell)) then
        W.Disarm(sellButton)
        asked = nil
    end
    W.SetConfirmText(sellButton, Vendor.AllText(nStacks, total, selling, Vendor.AtMerchant()))
    win.at(sellButton, 24, y)
    win.at(doneButton, -24, y, "TOPRIGHT")
    win.Finish(y, false)
end

--- The shown row button holding `itemID`, its segment for "sell" / "keep", or nil (specs).
function Vendor.RowFor(itemID, side)
    for _, row in ipairs(rows) do
        if row.button:IsShown() and row.item and row.item.itemID == itemID then
            if not side then return row.button end
            local seg = row.segs[side == "keep" and 2 or 1]
            return seg:IsShown() and seg or nil
        end
    end
    return nil
end

-- `auto`: it opened by itself. Left folded before (pick 3A: Widgets.FoldRemembered), its bar comes up
-- instead, docked where the window would be.
local function show(source, auto)
    wanted = false
    status = nil
    pager.page = 1
    local side = docker.Place(Vendor.Host())
    if auto and W.FoldRemembered(frame) then
        W.ShowFolded(frame)
        Vendor.Refresh()
        return
    end
    frame:Show()
    frame:Raise()
    Vendor.Refresh()
    ns.Log.Add("ui", "vendor dock shown by %s (%s; %d to sell, %d kept)", tostring(source), side, #listed.sell,
        #listed.kept)
end

--- The merchant button, Triangle at the merchant, or /mw vendor: open or close the dock.
function Vendor.Toggle(source)
    ns.lastCommand = tostring(source)
    if not frame then Vendor.Create() end
    wanted = false -- the player's own press decides from here on
    if W.Unfold(frame, source) then return end -- folded: the button, or Triangle, opens it as it was
    if frame:IsShown() then
        frame:Hide()
        return
    end
    show(source)
end

--- /mw report: the merchant window as the dock sees it, and where the dock was last put.
function Vendor.ReportLines()
    local merchant = rawget(_G, "MerchantFrame")
    local isFrame = type(merchant) == "table" and type(merchant.IsShown) == "function"
    return { string.format("vendor dock: MerchantFrame %s, open %s, last placed %s, button %s, opens by itself %s",
        not isFrame and "no" or (Vendor.Host() and "on screen")
            or (merchant:IsShown() == true and "shown, out of sight") or "hidden",
        tostring(open), docker and docker.Side() or "never", button and "yes" or "no",
        ns.Config.Opens("vendor") and "on" or "off (Quick setup)") }
end

ns.On("PLAYER_LOGIN", function()
    Vendor.Create()
    -- A lock toggled anywhere (Alt+click, L3, the Locks window): an item kept here and unlocked elsewhere
    -- goes back on the list, one locked elsewhere leaves it (Codex review, 2026-12-02).
    ns.Locks.OnChanged(function(itemID, locked)
        if not locked and itemID then kept[itemID] = nil end
        if frame and frame:IsShown() and not selling then Vendor.Refresh() end
    end)
end)
ns.On("MERCHANT_SHOW", function()
    open = true
    kept = {}
    visits = visits + 1
    wanted = false
    if not frame then return end
    -- Beside the merchant when there is something to list (pick 1A, switch vendorDock); the button is always
    -- there. With the merchant window not up yet the dock waits for it, so it opens docked and never jumps
    -- there from the middle of the screen.
    -- Unless Quick setup switched that off (Config.Opens; operator, 2026-12-03): then only a press opens it.
    if ns.Features.On("vendorDock") and ns.Config.Opens("vendor") and not frame:IsShown() and #Vendor.Items().sell > 0 then
        if Vendor.Host() then show("the merchant opening", true) else wanted = true end
    end
    Vendor.Refresh()
    -- The merchant window comes up after this event: look again on the next frame and a moment later. With
    -- no window by then (an addon shows its own in its place) the dock opens anyway, as it did before.
    local visit = visits
    local function again(last)
        if not open or visit ~= visits then return end
        -- Switched off in Quick setup while it waited for the merchant window: it no longer opens by itself
        -- (Codex review, 2026-12-03: the wait opened it all the same).
        if wanted and not ns.Config.Opens("vendor") then wanted = false end
        if wanted and not frame:IsShown() and (last or Vendor.Host()) then
            show("the merchant opening", true)
        elseif follow() then
            Vendor.Refresh()
        end
        if last then wanted = false end
    end
    C_Timer.After(0, function() again(false) end)
    C_Timer.After(Vendor.SETTLE, function() again(true) end)
end)
ns.On("MERCHANT_CLOSED", function()
    open = false
    wanted = false
    runs = runs + 1 -- a run in progress is over, whatever opens next
    kept = {}
    if not selling then listed = { sell = {}, kept = {} } end
    if frame and not selling then W.Close(frame) end -- the window, or its folded bar
    Vendor.Refresh()
end)
ns.On("BAG_UPDATE_DELAYED", function()
    if open and not selling then Vendor.Refresh() end
end)
ns.On("INPUT_DEVICE_INTERFACE_TRANSITION", function() Vendor.Refresh() end)
