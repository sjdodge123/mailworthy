-- The vendor dock (operator, 2026-12-02: "similar to the bank dock i want a vendor dock that has a vendor
-- all button"; media/vendor-dock-prototype.html, "all A"). It replaces the "Sell to this vendor" window. The
-- bank alt view tags what a vendor pays more for with V (Valuation.Verdict: "not worth it" items and grey
-- junk, priced or not), and a main gets the same tags after a Send, "so the trip to the vendor is easy". This
-- is the last step of that trip: a window of Mailworthy's own beside the merchant listing the V items in the
-- bags, each with what the vendor pays and why it is V, and Vendor all. A press on a row keeps the item, as a
-- press on a mail row does, and the Sell button at its right sells just that one (operator, 2026-12-06: "Unify
-- the UX on the bank, vendor and mail windows. On the mail window he can click a row to keep it. On the vendor
-- window there is a Sell/Keep toggle instead"; pick "Press keeps, Sell button": it replaces the Sell | Keep
-- switch of pick 3A and "a press on a row sells just that item"; nothing was removed: keep, put back, sell one
-- and Vendor all are all still there).
--
-- Safety, in the order a player would worry about it:
--   * nothing is sold without a press, and only what the dock lists;
--   * only V verdicts are listed, valued as the tags are (BankAlt.Settings), so what is sold is what is
--     tagged: never a locked item, a quest item, a tool, an item a quest or a profession of
--     this character needs, or one the auction house or disenchanting pays more for (none of those has a V
--     verdict); an item a friend's binding takes is F, not V, so it is never listed;
--   * an item another player mailed this character (the mail ledger, Returns.Current) is never sold,
--     whatever its tag: it may go back to them (Return to sender), and the dock says how many stayed for
--     that reason (2026-11-13). One of this account's own characters is no other player: what a main mailed the
--     bank alt is listed as its tag says (operator, 2026-12-29: "i see items that are clearly marked for V for
--     vendor but down show up in my vendor page");
--   * keeping (a press on a row) is a Mailworthy lock, the same as Alt+click / L3: saved, the item stays in
--     the bags and is never mailed or sold until it is unlocked; the dock lists what was kept this visit under
--     Kept, where a press on its row puts it back;
--   * an item tagged V that the dock doesn't list is named with the reason (Vendor.Unlisted; operator,
--     2026-12-06: "Why are items showing as V (vendor) in his bags but not showing in the vendor window's
--     list?"). Since 2026-12-10 (pick 5C) a soulbound item a vendor buys, tagged V, is listed too: under
--     its own heading, Soulbound, sold by its row's Sell or by Vendor all, which asks first when its run
--     has one (before: listed only once vendor-pinned);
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
-- Mailworthy's own (Nav + PadKey "settings" set): every control is a button, and a row's Sell button is a
-- D-pad stop beside it.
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
local SELL_MIN = 44        -- a row's Sell button: the least it takes, and its width where the client can't measure
local SEG_GAP = 6          -- between a row and its Sell button
local PRICE_LEAST = 90     -- the price column: the least it takes (it grows with the widest price shown)
local NAME_LEAST = 220     -- the item's name and reason: the least they keep; past it the dock gets wider
local rowWidth             -- a row's width at WIDTH (the Sell button's room taken off)
local button, win, frame, pager
local body              -- the list's widgets: the Leather board stands in their place (BoardDocks.lua)
local boardAll, boardSwitch -- the board's Vendor all, and the list's way to the board
local docker            -- Widgets.Docker: keeps the dock beside the merchant window
local wanted = false    -- the merchant opened with something to list and its window isn't up yet: the dock
                        -- opens once it is (or after SETTLE without it)
local visits = 0        -- counts merchant openings: a timer from an earlier one does nothing
local rows = {}
local sellHead, boundHead, keptHead, emptyLabel, heldLabel, unlistedLabel, totalLabel, statusLabel, sellButton, doneButton
local open = false      -- a merchant window is open (MERCHANT_SHOW .. MERCHANT_CLOSED)
local selling = false
local run               -- the run going: { of = stacks, sold, total = money so far, stop = Stop was pressed }
local runs = 0          -- counts runs and merchant closings: a step of an older run never sells anything
-- the items the dock lists: what Vendor all sells, what was kept, and what is tagged V but not listed
-- (`result`: the scan they are from, for the board)
local listed = { sell = {}, soulbound = {}, kept = {}, unlisted = {} }
local kept = {}         -- itemID -> true: kept (locked) from this dock since the merchant opened
local status            -- { text, warn }: the line after a run
local heldForReturn = 0 -- V stacks left off the list: another player mailed them here
local asked             -- the stacks Vendor all's question named (Codex review, 2026-12-02: a refresh while it
                        -- asked changed the list, and the second press sold more than the question said)
local lastVisit         -- what the dock did at the last merchant opening and why (Vendor.OpenDecision), for
                        -- /mw report
local visitItems        -- what the bags held for the dock at that opening (Vendor.Items'): every later line of
                        -- the visit keeps its counts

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
    for _, label in ipairs({ sellHead, emptyLabel, boundHead, keptHead, heldLabel, unlistedLabel, totalLabel, statusLabel }) do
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
--- doesn't make another player's item ours to sell (Codex review, 2026-11-13). Not what this account's own
--- characters mailed (the ones it has recorded on this realm and faction, never a name only set as the bank alt: that
--- may be somebody else's; Codex review, 2026-12-29): that is the player's to sell.
local function owedBack()
    if not ns.Ledger then return {} end
    local ok, owed = pcall(ns.Returns.Current)
    if not ok or type(owed) ~= "table" then return {} end
    if next(owed) == nil then return owed end
    local others, own = {}, {}
    for _, c in ipairs(ns.Characters.Mailable()) do own[ns.Util.NameKey(c.name) or ""] = true end
    for id, list in pairs(owed) do
        for _, o in ipairs(type(list) == "table" and list or {}) do
            if not own[ns.Util.NameKey(o.to) or false] then
                others[id] = others[id] or {}
                table.insert(others[id], o)
            end
        end
    end
    return others
end

--- Who mailed this character what it hasn't mailed back: item ID -> a player's name (owedBack; the board says it).
function Vendor.OwedNames()
    local names = {}
    for id, list in pairs(owedBack()) do names[id] = type(list) == "table" and list[1] and list[1].to or nil end
    return names
end

local function name(item) return (tostring(item.link):match("%[(.-)%]") or tostring(item.link)):lower() end
local function byName(a, b)
    if name(a) ~= name(b) then return name(a) < name(b) end
    return tostring(a.itemID) < tostring(b.itemID)
end

-- Why an item tagged V isn't on the list (Vendor.Unlisted), in words.
Vendor.SOULBOUND, Vendor.OWED, Vendor.NO_PRICE, Vendor.OTHER = "soulbound", "owed", "noPrice", "other"
Vendor.UNLISTED_WORDS = { soulbound = "soulbound", owed = "another player mailed it to you",
    noPrice = "no vendor buys it", other = "not known" }

--- What the bags hold for the dock, valued as the bag tags are (BankAlt.Settings): { sell = {items with a V
--- verdict a vendor pays for}, soulbound = {soulbound items a vendor buys: tagged V, listed under their own
--- heading}, kept = {items kept from the dock this visit, locked}, unlisted = { { item, why } }
--- (tagged V, not on the list: Vendor.OWED, NO_PRICE, OTHER), notLoaded = how many items have no
--- verdict yet (their data isn't loaded), result = the scan }, each list by name.
--- Never an item another player mailed this character (owedBack): those may go back to them. What one of this account's
--- own characters mailed is listed like any (operator, 2026-12-29). Unless the player put it
--- there on the Leather board (Moves.lua; operator, 2026-12-28: "If im dragging it to a column please dont block me").
function Vendor.Items()
    local out = { sell = {}, soulbound = {}, kept = {}, unlisted = {}, notLoaded = 0 }
    local result = ns.Bags.Evaluate(ns.BankAlt.Settings())
    out.result = result
    local owed = owedBack()
    local banksHere = ns.Config.BanksHere()
    heldForReturn = 0
    for _, list in ipairs({ result.keep, result.mail }) do
        for _, item in ipairs(list) do
            local isV = ns.Valuation.Verdict(item, banksHere) == "v"
            local why
            -- An item whose data the client hasn't loaded has no verdict yet: it may be a V once it has.
            if ns.Valuation.Is(item.result, ns.Valuation.K.notLoaded) then out.notLoaded = out.notLoaded + 1 end
            if isV and owed[item.itemID] and #owed[item.itemID] > 0 and item.result.moved ~= ns.Moves.VENDOR then
                heldForReturn = heldForReturn + #item.slots
                isV, why = false, Vendor.OWED
            end
            if isV and not item.locked and not item.noValue and (item.vendor or 0) > 0 then
                out.sell[#out.sell + 1] = item
            elseif item.locked and kept[item.itemID] then
                out.kept[#out.kept + 1] = item
            elseif isV or why then
                -- Tagged V and not listed: said, never silent.
                why = why or ((item.noValue or (item.vendor or 0) <= 0) and Vendor.NO_PRICE) or Vendor.OTHER
                out.unlisted[#out.unlisted + 1] = { item = item, why = why }
            end
        end
    end
    for _, item in ipairs(result.unmailable or {}) do
        if ns.Valuation.Verdict(item, banksHere) == "v" then
            -- A soulbound item a vendor buys (operator, 2026-12-10, pick 5C on
            -- media/route-override-prototype.html: "mailworthy is still marking this item as V but just not
            -- surfacing it in the vendor window. so it feels wrong"; "listed apart"; "but i want them to
            -- still function off the same button"): listed under its own heading, sold by Vendor all with
            -- the rest (it asks first: Vendor.Create). Before, only once vendor-pinned.
            -- Never one another player mailed this character, as on the list above (Codex review,
            -- 2026-12-10: gear mailed here, equipped and taken off again was listed and counted; the sale's
            -- own re-check refused it, so the count, the total and the question were wrong, never a sale).
            -- (but for one the player put there on the board, as above)
            local put = item.result.moved == ns.Moves.VENDOR
            if owed[item.itemID] and #owed[item.itemID] > 0 and not put then
                heldForReturn = heldForReturn + #item.slots
                out.unlisted[#out.unlisted + 1] = { item = item, why = Vendor.OWED }
            elseif (put or ns.Valuation.Is(item.result, ns.Valuation.K.soulbound)) and not item.locked and not item.noValue
                and (item.vendor or 0) > 0 then
                out.soulbound[#out.soulbound + 1] = item
            else
                out.unlisted[#out.unlisted + 1] = { item = item,
                    why = ns.Valuation.Is(item.result, ns.Valuation.K.soulbound) and Vendor.SOULBOUND or Vendor.OTHER }
            end
        end
    end
    table.sort(out.sell, byName)
    table.sort(out.soulbound, byName)
    table.sort(out.kept, byName)
    table.sort(out.unlisted, function(a, b) return byName(a.item, b.item) end)
    return out
end

--- Pure: the line under the lists for what is tagged V and not listed, or nil when there is nothing to say.
--- `unlisted`: Vendor.Items' ({ item, why }); what another player mailed has its own line (the held one), so
--- it is left out here. Up to three names, then "+N more". (A soulbound item is listed since 2026-12-10,
--- under its own heading: the advice to vendor-pin one went with that rule.)
function Vendor.UnlistedText(unlisted)
    local names, more = {}, 0
    for _, u in ipairs(unlisted or {}) do
        if u.why ~= Vendor.OWED then
            if #names < 3 then
                names[#names + 1] = string.format("%s (%s)", ns.Util.LinkName(u.item.link) or tostring(u.item.link),
                    Vendor.UNLISTED_WORDS[u.why] or Vendor.UNLISTED_WORDS.other)
            else
                more = more + 1
            end
        end
    end
    if #names == 0 then return nil end
    local text = "Tagged V, not listed: " .. table.concat(names, ", ") .. (more > 0 and string.format(", +%d more", more) or "") .. "."
    return text
end

--- Pure: the bag stacks of `items`, in bag order: { bag, slot, itemID, link, count, price } (price = what
--- the vendor pays for the stack), `key`, what a move of it is kept by, and what Held.Vendored asks.
function Vendor.StacksOf(items)
    local stacks = {}
    for _, item in ipairs(items or {}) do
        for _, s in ipairs(item.slots or {}) do
            stacks[#stacks + 1] = { bag = s.bag, slot = s.slot, itemID = item.itemID, link = item.link,
                count = s.count, bound = item.bound == true, price = (item.vendor or 0) * s.count,
                key = ns.Routes.PickKey(item),
                heldOf = item.heldOf, forSale = item.forSale, vendorPin = item.result and item.result.vendorPin }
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

--- Pure: every item Vendor all sells: the list To sell, then the soulbound ones under their own heading.
function Vendor.All(items)
    local all = {}
    for _, item in ipairs(items.sell or {}) do all[#all + 1] = item end
    for _, item in ipairs(items.soulbound or {}) do all[#all + 1] = item end
    return all
end

--- Every bag stack the dock would sell, in bag order (Vendor.StacksOf of Vendor.All).
function Vendor.Stacks()
    return Vendor.StacksOf(Vendor.All(Vendor.Items()))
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
    -- Another player mailed it here since the list was made: never sold (Vendor.Items leaves those off), but for what the
    -- player put on the vendor's board.
    owed = function(itemID, stack)
        local list = owedBack()[itemID]
        if type(list) ~= "table" or #list == 0 then return false end
        local move = stack.key and ns.Moves.On() and ns.Moves.For({ link = stack.key }) or nil
        return not (move and move.kind == ns.Moves.VENDOR)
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

--- Pure: the line after a run. `lost`: stacks the Buyback tab no longer holds; `what`: the one item it was about.
function Vendor.RunText(sold, total, skipped, why, lost, what)
    local text = what and sold > 0 and string.format("%s sold for %s.", what, money(total))
        or string.format("Sold %d stack%s for %s.", sold, sold == 1 and "" or "s", money(total))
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

--- Stop pressed (the board's Vendor all, while it sells): the run ends before its next stack.
function Vendor.Stop()
    if not run then return false end
    run.stop = true
    return true
end
--- The run going, for the board's lines ({ of, sold, total }), or nil.
function Vendor.Run() return run end

--- Sell these stacks, one every INTERVAL seconds. Stops when the merchant closes or combat starts. `what`: the one
--- item they are, for the line after it.
function Vendor.Sell(stacks, what)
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
    local mine = runs
    run = { of = #stacks, sold = 0, total = 0 }
    local held = Vendor.Buyback()
    local i, sold, total, skipped = 0, 0, 0, 0
    local function finish(why)
        selling, run = false, nil
        local text = Vendor.RunText(sold, total, skipped, why, Vendor.PastBuyback(sold, held), what)
        status = { text = text, warn = why ~= nil or Vendor.PastBuyback(sold, held) > 0 }
        ns.Log.Add("vendor", "%s", text)
        ns.Print(text)
        Vendor.Refresh()
    end
    local function step()
        if mine ~= runs or not Vendor.AtMerchant() then return finish("the merchant closed") end
        if InCombatLockdown() then return finish("combat") end
        if run.stop and i < #stacks then return finish("you stopped it") end
        i = i + 1
        local stack = stacks[i]
        if not stack then return finish() end
        local ok, why = Vendor.StillThere(stack)
        local went
        if ok then
            local count = ns.Moves.Doing(ns.Moves.VENDOR, stack.itemID)
            local okUse, err = pcall(C_Container.UseContainerItem, stack.bag, stack.slot)
            if okUse then
                sold, total = sold + 1, total + stack.price
                run.sold, run.total, went = sold, total, stack
                count()
                ns.Held.Vendored(stack)
            else
                skipped = skipped + 1
                ns.Log.Add("vendor", "selling %s failed: %s", tostring(stack.link), tostring(err))
            end
        else
            skipped = skipped + 1
            ns.Log.Add("vendor", "skipped %s (bag %d slot %d): %s", tostring(stack.link), stack.bag, stack.slot, why)
        end
        ns.Board.RunMoved("vendor", went)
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
    if kind == "kept" then return "kept: locked, it stays in your bags. Press it to put it back on the list." end
    if kind == "bound" then return "soulbound: it can't be mailed, only a vendor buys it" end
    local r = item.result or {}
    if r.vendorPin then return "you pinned it for the vendor" end
    return tostring(r.reason or "a vendor pays more for it"):gsub("^bank: ", "")
end

--- Pure: a row's tooltip: its reason in full (the row cuts a long one at its edge), then what a press does.
function Vendor.RowTip(item, kind)
    return Vendor.WhyText(item, kind) .. "\n"
        .. (kind ~= "kept" and "Press: keep it (locked: it stays in your bags, never mailed or sold). Sell, at"
            .. " its right, sells just this item."
            or "Press: unlock it and put it back on the list.")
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

--- Pure: Vendor all's question before a run that would push stacks out of the Buyback tab (`past`), or that
--- sells soulbound items (`bound` of its stacks: sold past the Buyback tab, one is gone for good).
function Vendor.ConfirmText(stacks, bound, past)
    local text = (bound or 0) > 0 and string.format("Sell %d (%d soulbound)?", stacks, bound) or string.format("Sell %d?", stacks)
    if past == nil or past > 0 then text = text .. string.format(" Buyback keeps the last %d", Vendor.BUYBACK) end
    return text
end

--- Pure: the same question on the board, under its button's "Sell 14? Press again": what can't be had back.
function Vendor.AskText(bound, past)
    local parts = {}
    if (bound or 0) > 0 then parts[1] = string.format("%d soulbound.", bound) end
    if (past or 0) > 0 then
        parts[#parts + 1] = string.format("The Buyback tab keeps the last %d: %d can't be bought back.", Vendor.BUYBACK, past)
    else
        parts[#parts + 1] = "The merchant's Buyback tab has them if you change your mind."
    end
    return table.concat(parts, " ")
end

--- Pure: the board's line while nothing was sold yet: what the Buyback tab does.
function Vendor.BuybackText(held)
    return string.format("The merchant's Buyback tab keeps the last %d stacks%s.", Vendor.BUYBACK,
        (held or 0) > 0 and string.format(", and holds %d now", held) or "")
end

local function stackCount(items)
    local n = 0
    for _, item in ipairs(items) do n = n + #(item.slots or {}) end
    return n
end

--- A folded dock's line, from the bags as they are now.
function Vendor.FoldText()
    if selling then return "selling" end
    local items = Vendor.All(Vendor.Items())
    return Vendor.FoldLine(stackCount(items), Vendor.Total(items))
end

-- A row pressed: a listed item is kept (`keep`: locked; Locks: saved, never mailed or sold), a kept one is
-- unlocked and goes back on the list.
local function choose(item, keep)
    if not item or selling then return false end
    -- Not while a send runs: what is on its way was previewed, and a lock set now would lie about an item
    -- already attached (Codex review, 2026-12-06; the bank dock's row has the same guard).
    if ns.Mailer and ns.Mailer.Busy() then return false end
    local locked = ns.Locks.IsItemLocked(item.itemID)
    if keep == locked then return false end
    ns.lastCommand = "Mailworthy vendor dock row"
    ns.Locks.ToggleItem(item.itemID, item.link, "vendor dock")
    kept[item.itemID] = keep or nil
    status = nil
    Vendor.Refresh()
    return true
end

local function createRow(i)
    local row = {}
    local b = CreateFrame("Button", "MailworthyVendorRow" .. i, body)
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
    -- A press keeps the item, as a press on a mail row does (pick "Press keeps, Sell button", 2026-12-06);
    -- on a kept row it puts it back on the list.
    b:SetScript("OnClick", function()
        if row.item and not selling then choose(row.item, row.kind ~= "kept") end
    end)
    W.Tip(b, function() return row.item and (tostring(row.item.link):match("%[(.-)%]") or "") or "" end, function()
        if not row.item then return "" end
        return Vendor.RowTip(row.item, row.kind)
    end)
    -- Sell, at the row's right: just this item, now (what a press on the row did before 2026-12-06).
    row.sell = W.Button(body, "Sell", SELL_MIN, function()
        if row.item and row.kind ~= "kept" and not selling then Vendor.Sell(Vendor.StacksOf({ row.item })) end
    end, "MailworthyVendorRow" .. i .. "Sell")
    row.sell:SetHeight(20)
    local sellWidth = W.Grow(row.sell, SELL_MIN)
    row.sell:Hide()
    W.Tip(row.sell, nil, "Sell: sells just this item now. Vendor all sells every stack listed. To keep an item,"
        .. " press its row.")
    -- The row takes what the button leaves: 16 px each side of the window, the button at the right edge.
    local x = W.PlaceSegments({ { row.sell, sellWidth } }, b, "RIGHT", SEG_GAP)
    rowWidth = WIDTH - 32 - x
    b:SetWidth(rowWidth)
    row.name:SetWidth(rowWidth - 44 - PRICE_LEAST)
    row.why:SetWidth(rowWidth - 44 - PRICE_LEAST)
    b:Hide()
    rows[i] = row
end

-- Vendor all (pick 2A): one press sells every listed stack; a run that would push stacks out of the Buyback tab asks
-- once first. The second press sells what the question named (`asked`), never a list that changed since; a refresh that
-- changes the list takes the question back (disarm). It also asks before a run that sells a soulbound item (pick 5C,
-- 2026-12-10: they sell "off the same button"; one sold past the Buyback tab can't be had again, so the one press is
-- two). The list has one and the board has one (`onBoard`), which is Stop while it sells.
local function createAll(parent, width, itsName, onBoard)
    local b = W.ConfirmButton(parent, "", nil, width, function()
        if selling then return onBoard and Vendor.Stop() end
        local stacks = asked or Vendor.StacksOf(Vendor.All(listed))
        asked = nil
        if #stacks > 0 then Vendor.Sell(stacks) end
    end, itsName, function(self)
        asked = Vendor.StacksOf(Vendor.All(listed))
        local past = Vendor.PastBuyback(#asked, Vendor.Buyback())
        self:SetText(onBoard and string.format("Sell %d? Press again", #asked)
            or Vendor.ConfirmText(#asked, stackCount(listed.soulbound), past))
        if onBoard then ns.Board.Draw() end -- (what was picked or in hand is let go, and the line says what it asks)
    end, function()
        asked = nil
        if selling then return false end
        if onBoard then ns.Board.Ready() end
        return #listed.soulbound > 0 or Vendor.PastBuyback(stackCount(Vendor.All(listed)), Vendor.Buyback()) > 0
    end)
    if onBoard then W.OnDisarm(b, function() ns.Board.RunMoved("vendor") end) end
    W.Tip(b, "Vendor all", "Sells every stack listed under To sell and under Soulbound, one after another."
        .. " Each is checked again right before it sells; it stops when the merchant closes or combat starts. The"
        .. " merchant's Buyback tab holds the last " .. Vendor.BUYBACK .. ": past that, and before it sells a"
        .. " soulbound item, it asks first.")
    return b
end

-- The list changed while Vendor all asked (a stack looted, sold, kept): the question is taken back.
local function disarm()
    if not asked or Vendor.Signature(asked) == Vendor.Signature(Vendor.StacksOf(Vendor.All(listed))) then return end
    for _, b in ipairs({ sellButton, boardAll }) do
        if W.Armed(b) then
            W.Disarm(b)
            asked = nil
        end
    end
end

-- The lines beside the board's Vendor all, and its words (Board.Texts).
local function boardTexts(total, fees)
    local n, sum = stackCount(Vendor.All(listed)), Vendor.Total(Vendor.All(listed))
    if run then
        total:SetText(money(run.total) .. " earned")
        fees:SetText(string.format("%d of %d stack%s sold.", run.sold, run.of, run.of == 1 and "" or "s"))
    else
        total:SetText(n > 0 and (money(sum) .. " from this vendor") or "")
        if asked and W.Armed(boardAll) then
            fees:SetText("|cffffb060" .. Vendor.AskText(stackCount(listed.soulbound), Vendor.PastBuyback(#asked, Vendor.Buyback()))
                .. "|r")
        elseif status then
            fees:SetText((status.warn and "|cffffb060" or "|cffb6ff9a") .. status.text .. "|r")
        else
            fees:SetText(Vendor.AtMerchant() and Vendor.BuybackText(Vendor.Buyback()) or "Open a merchant window to sell.")
        end
    end
    W.SetConfirmText(boardAll, run and (run.stop and "Stopping..." or "Stop") or Vendor.AllText(n, sum, false, Vendor.AtMerchant()))
    if run and not run.stop or not run and n > 0 and Vendor.AtMerchant() then boardAll:Enable() else boardAll:Disable() end
end

function Vendor.Create()
    if frame then return frame end
    -- Folded (Widgets.Fold): "Mailworthy: vendor · 3 stacks · 3s 63c". It opens by itself, so a fold is
    -- remembered (pick 3A); no fold while Vendor all is selling.
    win = W.Shell({ name = "MailworthyVendorFrame", width = WIDTH, height = 200, title = "Mailworthy: vendor",
        log = "vendor dock", summary = Vendor.FoldText, busy = Vendor.Busy, remember = true,
        refresh = function() Vendor.Refresh() end,
        sub = "What your bags hold that is tagged V: a vendor pays more than the auction house or disenchanting"
            .. " would bring. Press a row to keep it." })
    frame = win.frame
    body = ns.Board.ListFrame(frame, "MailworthyVendorList")
    docker = W.Docker(frame, Vendor.GAP, Vendor.GAP)
    -- With a controller, Triangle on the merchant window opens a folded dock: no merchant window of the
    -- game's on screen, or that key switched off, and it doesn't fold (Widgets `stuck`).
    W.FoldOptions(frame, { padBack = function()
        return Vendor.Host() ~= nil and ns.Features.On("padVendor") and ns.Features.On("vendorButton")
    end })
    sellHead = W.Label(body, "GameFontNormal")
    boundHead = W.Label(body, "GameFontNormal")
    keptHead = W.Label(body, "GameFontNormal")
    keptHead:SetText("Kept  |cffaaaaaalocked: it stays in your bags; press a row to put it back|r")
    emptyLabel = W.Label(body, "GameFontDisableSmall")
    heldLabel = W.Label(body, "GameFontDisableSmall")
    heldLabel:SetWidth(WIDTH - 56)
    heldLabel:SetJustifyH("LEFT")
    unlistedLabel = W.Label(body, "GameFontDisableSmall")
    unlistedLabel:SetWidth(WIDTH - 56)
    unlistedLabel:SetJustifyH("LEFT")
    totalLabel = W.Label(body, "GameFontHighlight")
    statusLabel = W.Label(body, "GameFontHighlightSmall")
    statusLabel:SetWidth(WIDTH - 56)
    statusLabel:SetJustifyH("LEFT")
    for i = 1, Vendor.ROWS do createRow(i) end
    pager = W.Pager(body, "MailworthyVendorPage", function() Vendor.Refresh() end)
    sellButton = createAll(body, 260, "MailworthyVendorSell", false)
    doneButton = win.Done("MailworthyVendorDone") -- "Done", like every window (UX review U6)
    boardSwitch = ns.Board.AddDock("vendor", { win = win, body = body, title = "Mailworthy: vendor", verb = "Vendor all",
        beside = Vendor.Host, gaps = { Vendor.GAP, Vendor.GAP }, resized = function() docker.Place(Vendor.Host()) end,
        busy = Vendor.Busy, dismiss = function() status = nil end, refresh = function() Vendor.Refresh() end,
        lock = function(item, on) kept[item.itemID], status = on or nil, nil end, texts = boardTexts,
        act = "Sell", actTip = "Sells just this item now. Vendor all sells all of them. Press the item to keep it.",
        canAct = Vendor.AtMerchant, one = function(item)
            Vendor.Sell(Vendor.StacksOf({ item }), ns.Util.LinkName(item.link) or tostring(item.link))
        end, createMain = function(parent, width, mainName)
            boardAll = createAll(parent, width, mainName, true)
            return boardAll
        end })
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
    if kind ~= "kept" then
        row.sell:Show()
        if selling then row.sell:Disable() else row.sell:Enable() end
    else
        row.sell:Hide() -- a kept row: a press on it puts it back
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

-- What the board shows of the list (Board.DrawDock).
local function forBoard()
    local items, left, owed = Vendor.All(listed), {}, nil
    for _, u in ipairs(listed.unlisted or {}) do
        if u.why == Vendor.OWED then owed = owed or Vendor.OwedNames() end
        left[#left + 1] = { item = u.item, text = u.why == Vendor.OWED and owed[u.item.itemID]
            and ("from " .. ns.MailWindow.shared.called(owed[u.item.itemID])) or Vendor.UNLISTED_WORDS[u.why] or "" }
    end
    return { items = items, left = left, note = Vendor.FoldLine(stackCount(items), Vendor.Total(items)) }
end

function Vendor.Refresh()
    follow()
    local shown = frame ~= nil and frame:IsShown()
    -- One scan a refresh: for the button's count (while a merchant is open) and for the dock.
    local items = not selling and ((button and open) or shown) and Vendor.Items() or nil
    if button then
        button:SetText(Vendor.ButtonText(open and stackCount(Vendor.All(items or listed)) or 0, ns.MailButton.GamepadUI()))
    end
    if not shown then return end
    if items then listed = items end
    disarm()
    local width = frame:GetWidth() or WIDTH
    if ns.Board.DrawDock("vendor", listed.result, forBoard()) then return end
    local all = {}
    for _, item in ipairs(listed.sell) do all[#all + 1] = { item = item, kind = "sell" } end
    for _, item in ipairs(listed.soulbound) do all[#all + 1] = { item = item, kind = "bound" } end
    for _, item in ipairs(listed.kept) do all[#all + 1] = { item = item, kind = "kept" } end
    local _, _, first = pager.Clamp(#all, Vendor.ROWS)
    local nStacks, nBound = stackCount(listed.sell), stackCount(listed.soulbound)
    -- Short: a heading is one line, never past the window's edge in a wide font (Codex review, 2026-12-06);
    -- what Sell does is on the button and in the row's tooltip.
    sellHead:SetText(string.format("To sell  |cffaaaaaapress a row to keep it; %d stack%s|r", nStacks,
        nStacks == 1 and "" or "s"))
    win.at(sellHead, 22, -78)
    local y = -98
    keptHead:Hide()
    boundHead:Hide()
    if #listed.sell == 0 and #listed.soulbound == 0 and first == 0 then
        -- "Nothing ... is tagged V" only when that is so (operator, 2026-12-06: it said so beside two V tags).
        emptyLabel:SetText(not Vendor.AtMerchant() and "Open a merchant window to sell."
            or #(listed.unlisted or {}) > 0 and "Nothing listed to sell." or "Nothing in your bags is tagged V.")
        win.at(emptyLabel, 28, y)
        emptyLabel:Show()
        y = y - 20
    else
        emptyLabel:Hide()
    end
    local keptShown, boundShown, widest = false, false, 0
    for i, row in ipairs(rows) do
        local entry = all[first + i]
        if entry then
            -- Soulbound, apart (pick 5C): one line, as the other headings; what a press and Vendor all do
            -- is in the rows' and the button's tooltips.
            if entry.kind == "bound" and not boundShown then
                boundShown = true
                y = y - 6
                boundHead:SetText(string.format("Soulbound  |cffaaaaaaonly a vendor buys it; %d stack%s|r", nBound,
                    nBound == 1 and "" or "s"))
                win.at(boundHead, 22, y)
                boundHead:Show()
                y = y - 20
            end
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
            row.sell:Hide()
        end
    end
    fitColumns(widest)
    if math.abs(width - (frame:GetWidth() or width)) > 1 then docker.Place(Vendor.Host()) end -- (it was the board's)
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
    -- What is tagged V and not on the list, by name, with why.
    local unlisted = Vendor.UnlistedText(listed.unlisted)
    if unlisted then
        unlistedLabel:SetText(unlisted)
        win.at(unlistedLabel, 28, y)
        unlistedLabel:Show()
        y = W.Under(unlistedLabel, y, 16, 4)
    else
        unlistedLabel:Hide()
    end
    local total = Vendor.Total(Vendor.All(listed))
    nStacks = nStacks + nBound -- from here on: everything Vendor all sells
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
    W.SetConfirmText(sellButton, Vendor.AllText(nStacks, total, selling, Vendor.AtMerchant()))
    win.at(sellButton, 24, y)
    win.at(doneButton, -24, y, "TOPRIGHT")
    if boardSwitch then
        win.at(boardSwitch, -24 - W.WidthOf(doneButton, 100) - 6, y, "TOPRIGHT")
        if selling then boardSwitch:Disable() else boardSwitch:Enable() end
    end
    win.Finish(y, false)
end

--- The shown row button holding `itemID`; with `side` ("sell"), its Sell button; or nil (specs).
function Vendor.RowFor(itemID, side)
    for _, row in ipairs(rows) do
        if row.button:IsShown() and row.item and row.item.itemID == itemID then
            if not side then return row.button end
            return row.sell:IsShown() and row.sell or nil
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
        return "folded"
    end
    frame:Show()
    frame:Raise()
    Vendor.Refresh()
    ns.Log.Add("ui", "vendor dock shown by %s (%s; %d to sell, %d soulbound, %d kept)", tostring(source), side,
        #listed.sell, #listed.soulbound, #listed.kept)
    return side
end

-- Why it opened by itself, or didn't --------------------------------------------------------------
-- Operator, 2026-12-10: "sometimes when i visit a vendor the vendor popup doesnt come up". Nothing said
-- which of its conditions held it, so every merchant opening now leaves one line (the log, and the last
-- one in /mw report): what there was to sell and what the dock did. Words only: it decides nothing new.

--- Pure: does the dock open by itself at a merchant, and the reason in words. `s` = { feature (switch
--- vendorDock), opens (Config.Opens: Quick setup's "Open at a merchant"), shown (it is open already), sell
--- (items listed to sell), host (the merchant window is on screen) }. Returns opens, why; with `opens`
--- and no merchant window yet, it waits for it (the handler's `wanted`).
function Vendor.OpenDecision(s)
    if not s.feature then return false, "switched off (/mw feature vendorDock on)" end
    if not s.opens then return false, "\"Open at a merchant\" is off (Quick setup)" end
    if s.shown then return false, "it was open already" end
    if (s.sell or 0) <= 0 then return false, "nothing to sell" end
    return true, s.host and "opened" or "waiting for the merchant window"
end

--- Pure: the line a merchant opening leaves: what the bags held for the dock (stacks, as the merchant
--- button counts them), then what it did. `items`: Vendor.Items'; `did`: Vendor.OpenDecision's words, or
--- how it opened.
function Vendor.VisitText(items, did)
    local unlisted, loading = #(items.unlisted or {}), items.notLoaded or 0
    local stacks, bound = stackCount(Vendor.All(items)), stackCount(items.soulbound or {})
    return string.format("%d stack%s to sell%s%s%s: %s", stacks, stacks == 1 and "" or "s",
        bound > 0 and string.format(" (%d soulbound)", bound) or "",
        unlisted > 0 and string.format(", %d tagged V not listed", unlisted) or "",
        loading > 0 and string.format(", %d not loaded yet", loading) or "", tostring(did))
end

-- The visit's line: what the bags held when the merchant opened, then `did`. A later line of the same
-- visit (the window came up, the switch went off while it waited) keeps those counts (Codex review,
-- 2026-12-10: it replaced the whole line, and the report lost what there was to sell).
local function note(did)
    lastVisit = Vendor.VisitText(visitItems or {}, did)
    ns.Log.Add("vendor", "merchant visit %d: %s", visits, lastVisit)
end
--- What the dock did at the last merchant opening (specs, /mw report), or nil before the first.
function Vendor.LastVisit() return lastVisit end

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

--- /mw report: the merchant window as the dock sees it, where the dock was last put, and every item the
--- bags tag V with whether the dock lists it and, when it doesn't, why (what the scan says of it).
function Vendor.ReportLines()
    local merchant = rawget(_G, "MerchantFrame")
    local isFrame = type(merchant) == "table" and type(merchant.IsShown) == "function"
    local lines = { string.format("vendor dock: MerchantFrame %s, open %s, last placed %s, button %s, opens by itself %s",
        not isFrame and "no" or (Vendor.Host() and "on screen")
            or (merchant:IsShown() == true and "shown, out of sight") or "hidden",
        tostring(open), docker and docker.Side() or "never", button and "yes" or "no",
        ns.Config.Opens("vendor") and "on" or "off (Quick setup)") }
    lines[#lines + 1] = "  last merchant visit: " .. (lastVisit or "none this session")
    local ok, items = pcall(Vendor.Items)
    if not ok then
        lines[#lines + 1] = "  vendor dock: scan error: " .. tostring(items)
        return lines
    end
    lines[#lines + 1] = string.format("  tagged V: %d listed to sell, %d soulbound listed apart, %d not listed", #items.sell,
        #items.soulbound, #items.unlisted)
    for _, u in ipairs(items.unlisted) do
        local item, r = u.item, u.item.result or {}
        lines[#lines + 1] = string.format("  not listed: %s x%d: %s (kind %s, bound %s, locked %s, vendor %s each, no value %s)",
            ns.Util.LinkName(item.link) or tostring(item.link), item.count or 1,
            Vendor.UNLISTED_WORDS[u.why] or tostring(u.why), tostring(r.kind), tostring(item.bound == true),
            tostring(item.locked == true), tostring(item.vendor), tostring(item.noValue == true))
    end
    return lines
end

ns.On("PLAYER_LOGIN", function()
    Vendor.Create()
    -- A lock toggled anywhere (Alt+click, L3, the Locks window): an item kept here and unlocked elsewhere
    -- goes back on the list, one locked elsewhere leaves it (Codex review, 2026-12-02).
    ns.Locks.OnChanged(function(itemID, locked)
        for id in pairs(kept) do -- (without an item ID: several at once)
            if not locked and (itemID == nil or itemID == id) and not ns.Locks.IsItemLocked(id) then kept[id] = nil end
        end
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
    -- (Until the scan is through: a scan that throws leaves this as the visit's line, and its error in the log.)
    visitItems = nil
    lastVisit = "the bag scan didn't finish: see the log's error line"
    local items = Vendor.Items()
    visitItems = items
    -- (The scan is through: what stops the opening from here on isn't the scan's; Codex review, 2026-12-10.)
    lastVisit = Vendor.VisitText(items, "opening it didn't finish: see the log's error line")
    local opens, did = Vendor.OpenDecision({ feature = ns.Features.On("vendorDock"), opens = ns.Config.Opens("vendor"),
        shown = frame:IsShown(), sell = #items.sell + #items.soulbound, host = Vendor.Host() ~= nil })
    if opens then
        if Vendor.Host() then
            did = show("the merchant opening", true) == "folded" and "opened folded, as you left it" or did
        else
            wanted = true
        end
    end
    note(did)
    Vendor.Refresh()
    -- The merchant window comes up after this event: look again on the next frame and a moment later. With
    -- no window by then (an addon shows its own in its place) the dock opens anyway, as it did before.
    local visit = visits
    local function again(last)
        if not open or visit ~= visits then return end
        -- Switched off in Quick setup while it waited for the merchant window: it no longer opens by itself
        -- (Codex review, 2026-12-03: the wait opened it all the same).
        if wanted and not ns.Config.Opens("vendor") then
            wanted = false
            note("\"Open at a merchant\" was switched off while it waited for the merchant window")
        end
        if wanted and not frame:IsShown() and (last or Vendor.Host()) then
            local host = Vendor.Host() ~= nil
            -- (as at the event: what stops the opening from here on is said; Codex review, 2026-12-10)
            lastVisit = Vendor.VisitText(visitItems or {}, "opening it didn't finish: see the log's error line")
            local how = show("the merchant opening", true)
            note(string.format("%s %s", how == "folded" and "opened folded, as you left it" or "opened",
                host and "once the merchant window was up" or "without a merchant window (none came up)"))
        elseif follow() then
            Vendor.Refresh()
        end
        if last then wanted = false end
    end
    C_Timer.After(0, function() again(false) end)
    C_Timer.After(Vendor.SETTLE, function() again(true) end)
end)
ns.On("MERCHANT_CLOSED", function()
    local was = open
    open = false
    wanted = false
    runs = runs + 1 -- a run in progress is over, whatever opens next
    kept = {}
    ns.Moves.CountStays()
    if not selling then listed = { sell = {}, soulbound = {}, kept = {}, unlisted = {} } end
    if frame and not selling then W.Close(frame) end -- the window, or its folded bar
    Vendor.Refresh()
    -- The game hides its merchant window from another event than this one (Vendor.Host): one still up a
    -- frame after a closing that no new opening followed means the dock closed on an event the window
    -- outlived. Said in the log and the visit's line, so a report shows it; nothing is reopened on it
    -- (Vendor.AtMerchant decides what may be sold, from this event).
    if was then
        local visit = visits
        C_Timer.After(0, function()
            if visit ~= visits or open or not Vendor.Host() then return end
            lastVisit = (lastVisit or "") .. "; then MERCHANT_CLOSED came with the merchant window still up"
            ns.Log.Add("vendor", "merchant visit %d: MERCHANT_CLOSED, and the merchant window is still up a frame later",
                visits)
        end)
    end
end)
ns.On("BAG_UPDATE_DELAYED", function()
    if open and not selling then Vendor.Refresh() end
end)
ns.On("INPUT_DEVICE_INTERFACE_TRANSITION", function() Vendor.Refresh() end)
