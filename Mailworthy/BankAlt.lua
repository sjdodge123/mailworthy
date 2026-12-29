-- The bank alt view (media/bank-alt-prototype.png): what each item is for,
-- recomputed with this character's own, fresh Auctionator prices.
--
--   * tags on bag slots: AH (list it), B (bank it: it sells higher later, or this character's
--     own crafting needs it, Valuation.BankForCraft), DE (disenchant it), V (vendor now);
--   * tooltip lines: today's verdict with the price and its age, and why it was
--     mailed ("Mailed for: Auction +8s 21c, Oct 14, from <main>", recorded by
--     Mailer in MailworthyDB.mailed);
--   * a summary window: stacks to list, items to disenchant, items now better
--     at a vendor (and how many of those were mailed for the auction house).
--
-- Shown on the bank alt (the character this realm + faction mails to), on a character
-- with no bank alt (it sells its own: the bank alt is optional, operator 2026-11-08), or
-- on every character with the "tags everywhere" setting. Postage doesn't count there:
-- nothing is being mailed.
--
-- The tooltip also says why an item stays (operator, 2026-11-08: Sharp Claw and Jade showed
-- nothing, read as "missing data": they were kept for a profession, and a kept item had no
-- line), and, while the Mailworthy window is open, what the window does with it.
--
-- On a main, after Send has mailed everything (operator, 2026-10-14): V tags
-- only, on what the Mailworthy window kept because a vendor pays more, for the
-- rest of the session, so the trip to the vendor is easy. Same settings as the
-- window (postage included), so the tags match what it showed.
--
-- Grey junk with a vendor price is V too, whatever the AH lists it for (vendor trash:
-- Valuation.IsVendorTrash). Without Auctionator: only that, plus the "Mailed for" line.
--
-- Taint: tags are textures and font strings on the game's bag buttons (and the bag
-- addons' buttons, BagAddons.lua), kept in our own weak table (the lock symbol's
-- technique, via Border's hooks and Border.RefreshButton); tooltip
-- lines go through TooltipDataProcessor, which runs addon callbacks insecurely
-- by design (forceinsecure behind an attribute delegate). Switches:
-- /mw feature bankAltTags off, /mw feature tooltipLines off.
local _, ns = ...

local BankAlt = {}
ns.BankAlt = BankAlt

local P = ns.Palette

--- Does this character bank here what goes "to the bank" (it is the bank alt, or has none)?
function BankAlt.BanksHere()
    return ns.Config.BanksHere()
end

--- The Palette entry (tag letters, colours, label) for a verdict (BankAlt.Verdict). "b" (bank it, not
--- listed yet) is BA on a character that mails it to the bank alt, BH where it stays: the same item,
--- told by where it gets banked (operator, 2026-11-13: "Bank here (BH) vs Bank Alt (BA)").
--- "craft" (this character's own crafting needs it, 2026-11-11) and "here" (a bank-here pin) are BH.
function BankAlt.Tag(verdict)
    if verdict == "b" then return BankAlt.BanksHere() and P.BH or P.BA end
    if verdict == "craft" or verdict == "here" then return P.BH end
    return ({ ah = P.AH, de = P.DE, v = P.V, friend = P.F, ["return"] = P.R })[verdict]
end

local money = function(c) return ns.Valuation.Money(c) end
local tags = setmetatable({}, { __mode = "k" }) -- bag button -> { bg, text }
local cache = { dirty = true, bySlot = {}, byLink = {}, byItemID = {} }
local frame, rows, header, legend

local call = ns.Util.Call

--- The character this realm + faction mails to: picked from a main on the same
--- account, or declared here ("This character is my bank alt" in the settings
--- window) when the bank alt lives on a second WoW account.
function BankAlt.IsBankAlt()
    return ns.Config.IsBankAltHere()
end

--- A main that has sent with Mailworthy shows its tags from then on, saved for the character, so a
--- /reload or a relog keeps them (operator, 2026-11-13: "not just V tags, but all tags"; before,
--- only V, and only until the session ended).
local function sentHere() return type(MailworthyCharDB) == "table" and MailworthyCharDB.tagsAfterSend == true end

--- "bankalt", "everywhere" (the setting), "self" (no bank alt on this realm and faction: this
--- character sells its own), "sent" (a main that has sent: the window's settings), or nil (a main
--- that never sent: only pinned items are tagged).
function BankAlt.Mode()
    if BankAlt.IsBankAlt() then return "bankalt" end
    if ns.Config.Flag("tagsEverywhere") then return "everywhere" end
    if not ns.Config.BankAlt() then return "self" end
    if sentHere() then return "sent" end
    return nil
end

function BankAlt.Active()
    return BankAlt.Mode() ~= nil
end

--- Is there anything to draw at all? Every mode tags; a main that never sent tags its pinned items
--- (a pin always shows its BA / BH tag) and the items whose Here | Alt it saved (BankWhere.lua: the
--- player's own choice, like a pin).
function BankAlt.Wanted()
    return ns.Features.On("bankAltTags") and (BankAlt.Active() or ns.Pins.Any() or ns.BankWhere.Any() or ns.Held.Any())
end

--- Mailer: a send finished. Tag this main's bags from now on.
function BankAlt.AfterSend()
    if sentHere() or BankAlt.IsBankAlt() then return end
    MailworthyCharDB.tagsAfterSend = true
    ns.Log.Add("bankalt", "tags on after sending (saved)")
    BankAlt.Redraw()
end

--- The tag for a valued item here (Valuation.Verdict, with where this character banks).
function BankAlt.Verdict(item)
    return ns.Valuation.Verdict(item, BankAlt.BanksHere())
end

--- Settings for the verdicts: on the bank alt (and with "tags everywhere") no postage,
--- since nothing is mailed from there; after a send on a main, the window's own settings. The
--- bindings count (an item a friend's binding takes is F, not AH), and so does Return to sender
--- while it is on at the mailbox (R): the tags say what the mailbox does (operator, 2026-11-13).
function BankAlt.Settings()
    return ns.Bags.Settings({ forTags = true, noPostage = BankAlt.Mode() ~= "sent" })
end

function BankAlt.Invalidate()
    cache.dirty = true
end

function BankAlt.Refresh()
    cache.dirty = false
    cache.stamp = (cache.stamp or 0) + 1
    cache.bySlot, cache.byLink, cache.byItemID = {}, {}, {}
    local keys = {}
    cache.result = ns.Bags.Evaluate(BankAlt.Settings())
    local mode = BankAlt.Mode()
    -- Soulbound items (the scan's unmailable list) are tagged too: V or an enchanter's DE.
    for _, list in ipairs({ cache.result.mail, cache.result.keep, cache.result.unmailable or {} }) do
        for _, item in ipairs(list) do
            item.advice = BankAlt.Verdict(item) -- the tooltip's
            item.verdict = item.advice -- the bag tag's
            -- A main that never sent: its pinned items only (a pin always shows its tag).
            -- An Alt picked at the mailbox (Routes.ToBankAlt) keeps its tag too: the player chose it (Codex review).
            -- So does a side saved on its row (BankWhere.lua): Alt, or Here on a material its profession mails.
            if mode == nil and not (item.result and (item.result.pinned or item.result.sellPin or item.result.altPick
                    or item.result.remembered or item.result.heldFor)) then -- (or what it holds: Held.lua)
                item.advice, item.verdict = nil, nil
            end
            local tag = item.verdict and BankAlt.Tag(item.verdict)
            if tag then keys[tag.key] = true end
            cache.byLink[item.link] = item
            cache.byItemID[item.itemID] = cache.byItemID[item.itemID] or item
            for _, s in ipairs(item.slots) do cache.bySlot[s.bag .. ":" .. s.slot] = item end
        end
    end
    cache.keys = keys
    -- The legend lists what the bags now show (it doesn't rescan on its own: LegendText).
    if legend then legend:SetText(BankAlt.LegendText()) end
    return cache.result
end

local function current()
    if cache.dirty then BankAlt.Refresh() end
    return cache
end

-- Tags on bag buttons --------------------------------------------------------------

local function tagFor(button)
    local t = tags[button]
    if t then return t end
    t = {}
    t.bg = button:CreateTexture(nil, "OVERLAY", nil, 6)
    t.bg:SetSize(18, 11)
    t.bg:SetPoint("TOPLEFT", 2, -2)
    t.text = button:CreateFontString(nil, "OVERLAY", "SystemFont_Tiny")
    t.text:SetPoint("CENTER", t.bg, "CENTER", 0, 0)
    t.text:SetTextColor(1, 1, 1)
    -- A bag skin that fades the button's other regions (EllesmereUI; issue #89) leaves the tag alone.
    ns.Border.HoldAlpha(t.bg)
    ns.Border.HoldAlpha(t.text)
    tags[button] = t
    return t
end

--- Border decorator: show the item's tag, or hide ours if there's none. The item is the one in
--- bag / slot; a view without bag slots (Auctionator's) passes nil for them and its item's link,
--- else its item ID (Border.RefreshButton).
function BankAlt.Decorate(button, bag, slot, itemID, link)
    local want = BankAlt.Wanted()
    local item
    if want then
        local c = current()
        if bag ~= nil then
            item = c.bySlot[bag .. ":" .. tostring(slot)]
        else
            item = (link and c.byLink[link]) or (itemID and c.byItemID[itemID]) or nil
        end
    end
    local tag = item and item.verdict and BankAlt.Tag(item.verdict)
    if not tag then
        local t = tags[button]
        if t then t.bg:Hide() t.text:Hide() end
        return
    end
    local t = tagFor(button)
    t.bg:SetColorTexture(tag.bg[1], tag.bg[2], tag.bg[3], 0.95)
    t.text:SetText(tag.text)
    t.bg:Show()
    t.text:Show()
end

--- The valued bag item with this item ID (the tags' scan), or nil; for the glow's tooltip.
function BankAlt.ItemFor(itemID)
    if itemID == nil or not BankAlt.Wanted() then return nil end
    return current().byItemID[itemID]
end

--- A number that changes with every new scan of the tags (scanned now if something it reads changed); 0 while
--- nothing is tagged. For a bag addon that redraws every tile on each step (ControllerForever): the same
--- number and the same tile need no new tag.
function BankAlt.Stamp()
    return BankAlt.Wanted() and current().stamp or 0
end

--- Does this button show one of our tags right now? (Baganator: our corner widget holds its corner
--- while it does.)
function BankAlt.TagShown(button)
    local t = tags[button]
    return t ~= nil and t.bg:IsShown() == true
end

--- Place a button's tag on `region` (Baganator: our corner widget, wherever the player put it), or
--- back in the top-left corner with nil.
function BankAlt.AnchorTag(button, region)
    local t = tags[button]
    if not t then return end
    t.bg:ClearAllPoints()
    if region then t.bg:SetAllPoints(region) else t.bg:SetPoint("TOPLEFT", 2, -2) end
end

--- Pure: the legend for the tags in `keys` (a set of Palette keys), in Palette.ORDER; "" for none.
function BankAlt.LegendFor(keys)
    local parts = {}
    for _, key in ipairs(P.ORDER) do
        if keys[key] then parts[#parts + 1] = P.Letters(P[key]) .. " " .. P.LEGEND[key] end
    end
    return #parts > 0 and ("Mailworthy: " .. table.concat(parts, "   ")) or ""
end

--- The legend under the bags: the tags the last scan put on the bags ("" for none), shared by
--- Blizzard's bags and the bag addons. Never a scan of its own: the tags' scan sets it.
function BankAlt.LegendText()
    if not BankAlt.Wanted() then return "" end
    return BankAlt.LegendFor(cache.keys or {})
end

local function redraw()
    BankAlt.Invalidate()
    ns.Border.RefreshAll()
    if legend then legend:SetText(BankAlt.LegendText()) end
    if frame and frame:IsShown() then BankAlt.RefreshWindow() end
end
BankAlt.Redraw = redraw

-- Tooltip --------------------------------------------------------------------------

local function ageText(age)
    if age == nil then return "" end
    if age <= 0 then return " (scanned today)" end
    return string.format(" (scanned %d day%s ago)", age, age == 1 and "" or "s")
end

-- Kept for a reason the tooltip doesn't repeat: the game's own lines (soulbound, quest item,
-- conjured item), the lock symbol's line (Border), or nothing to say yet: the kinds flagged `quiet`
-- in Valuation.KINDS.

--- Pure: the label and the line for an item with no verdict tag: where the Mailworthy window
--- mails it, or why it stays in the bags. nil when there's nothing to add. `noBankAlt`: the bank
--- alt's share stays (true = none is set, or Bags.HoldReason's text: "this is your bank alt",
--- "bank alt skipped"), so nothing goes to one (Codex review).
function BankAlt.OtherLine(item, noBankAlt)
    local r = item and item.result
    if type(r) ~= "table" then return nil end
    if r.action == "mail" then
        if r.to then
            return "Mail", string.format("Goes to %s at the mailbox: %s.", tostring(r.to),
                r.once and "you moved it there, this visit" or r.one and "your binding for this item"
                or r.what and (tostring(r.what) .. " binding") or "a binding")
        end
        if noBankAlt then
            return "Keep", string.format("Stays in your bags: %s (%s).", type(noBankAlt) == "string" and noBankAlt
                or "no bank alt", tostring(r.reason))
        end
        return "Mail", "Goes to your bank alt at the mailbox: " .. tostring(r.reason) .. "."
    end
    if r.action ~= "keep" or ns.Valuation.Flag(r, "quiet") then return nil end
    return "Keep", "Stays in your bags: " .. ns.MailWindow.StayReason(r) .. "."
end

-- A warning inside a tooltip: something that breaks the usual pattern (operator, 2026-11-13:
-- "anything breaking that consistency is explained in the tooltip or with an explicit warning").
BankAlt.WARN = { 1, 0.5, 0.25 }

--- Pure: why this character banks its pins here (Pins.HereBecause), in words for the tooltip.
local HERE_BECAUSE = {
    setting = "this character banks its pins here (Settings: Pinned items)",
    ["no bank alt"] = "no bank alt is set, so it stays to bank here. Pick a bank alt to have pins mailed to it",
    ["bank alt"] = "this is your bank alt, where pins are banked",
}

--- Pure: the line that says what the tag means, for a tagged item.
local function tagText(verdict, item, settings)
    local r, p = item.result, item.price or {}
    local unit = r.ahUnit or p.ah
    -- The median, and the last scan it lowered: Auctionator's own tooltip line shows that one, so the two
    -- can be told apart (operator, 2026-11-30: "3s each (3-day median)" under Auctionator's 29s).
    local basis = (r.scans or 1) > 1 and string.format(" (%d-day median%s)", r.scans,
        (p.ah and unit and p.ah > unit) and ("; the last scan says " .. money(p.ah)) or "") or ""
    -- TradeSkillMaster's market value lowered the price (Valuation.TSM), as the median does.
    if r.tsmCap then
        basis = string.format(" (TradeSkillMaster's market value%s)", p.ah and unit and p.ah > unit
            and ("; the last scan says " .. money(p.ah)) or "")
    end
    -- A trade good counted by its depth (Valuation.DepthPrice, pick 4D): between its usual price and the last
    -- scan, by the units listed.
    if r.depth then
        basis = string.format(" (the last scan says %s with %d listed; usually %s)", money(r.depth.last), r.depth.listed,
            money(r.depth.usual))
    end
    -- ... and its sale rate decided how much of the deposit to count: said after the verdict's sentence.
    local sells = r.saleRate and string.format(" TradeSkillMaster: about %d%% of postings sell.",
        math.max(1, math.floor(r.saleRate * 100 + 0.5))) or ""
    -- This account's own auctions of it (Auctions.lua; operator, 2026-12-03: "Your auctions: 0 sold, 3
    -- expired (30 days)."), on every auction-house sentence, counted in the verdict or not yet.
    local mine = ns.Auctions.Text(item.auctions)
    if mine ~= "" then sells = sells .. " " .. mine end
    local unpin = " " .. ns.Pins.PressText() .. " it again to unpin."
    if verdict == "ah" and r.longShot then
        -- Both prices and both outcomes (operator, 2026-11-30: the V tag's line named only the median,
        -- under Auctionator's own line saying 29s).
        local shot = r.longShot
        return string.format("A long shot, %s to sell: the last scan says %s each%s, %s %s%s. If it sells:"
            .. " %s more than a vendor. If it doesn't, the listing costs %s (the %dh deposit%s).",
            ns.Valuation.ChanceText(shot.chance), money(shot.last), ageText(p.age), ns.Valuation.UsualLabel(r),
            money(shot.median),
            shot.unit ~= shot.last and string.format("; with %d listed it is counted at %s", shot.listed or 0, money(shot.unit))
                or "", money(shot.gain), money(shot.cost),
            ns.Valuation.DURATION_HOURS[settings.duration], (r.postage or 0) > 0 and " and postage" or "")
            .. (shot.moved and " TradeSkillMaster's market value is up there too: the market moved." or "") .. sells
    elseif verdict == "ah" and r.sellPin then
        return (BankAlt.BanksHere() and "List it at the auction house" or "It goes to your bank alt to be sold")
            .. ": you pinned it for that (Settings > Pinned items lists them)." .. sells .. unpin
    elseif verdict == "ah" and r.forSale then
        return "You sent it here to be sold: list it at the auction house. No binding mails it on by itself." .. sells
    elseif verdict == "ah" and r.sell then
        -- A kept material on its way to the auction house (Routes.ToAuction; 2026-12-10): a price spike
        -- moved it, or its mailbox row's AH was pressed.
        if r.spike then
            return string.format("%s: %s%s. Sold now, that is %s more than buying it back later at the usual price."
                .. " Here on its mailbox row keeps it.", r.picked and "You picked AH" or "A price spike",
                ns.Valuation.SpikeText(r.spike), ageText(p.age), money(r.spike.over)) .. sells
        end
        return "You picked AH on its mailbox row: it goes to your bank alt to be sold, this visit only." .. sells
    elseif verdict == "ah" then
        return string.format("Auction price today: %s each%s%s. After the %d%% cut and the %dh deposit: %s more than a vendor.",
            money(unit), basis, ageText(p.age), math.floor(settings.cut * 100 + 0.5),
            ns.Valuation.DURATION_HOURS[settings.duration], money(r.gain)) .. sells
    elseif r.moved and not r.heldFor and (verdict == "v" or verdict == "here") then -- a one-time move (Moves.lua), no pin
        return verdict == "v" and string.format("Vendor it (%s): you moved it there, this once.", money(r.vendor))
            or "Bank it here: you moved it there, this once."
    elseif verdict == "v" and r.vendorPin then
        return string.format("Vendor it (%s): you pinned it for the vendor (Settings > Pinned items lists them).%s", money(r.vendor),
            r.bound and " Soulbound, so it can't be mailed, but a vendor buys it." or "") .. unpin
    elseif verdict == "here" and r.heldFor then
        return string.format("Held for %s: they stored it here, so it is never sold or mailed on. Send back at the mailbox "
            .. "mails it to them; Me on its row there puts it on this character's own rule.", ns.Util.ListText(r.heldFor, "nobody"))
            .. (r.mixed and " One stack of several characters' items: split it to send it back." or "")
    elseif verdict == "here" then
        return "Bank it here: you pinned it, and " .. (HERE_BECAUSE[ns.Pins.HereBecause()]
            or ns.Pins.HereFor(item.itemID) and "you chose this character's bank for it" or HERE_BECAUSE.setting) .. "."
            .. unpin
    elseif verdict == "b" and r.pinned then
        return "Bank it on your bank alt: you pinned it, so Send mails it there (Settings > Pinned items lists them)." .. unpin
    elseif verdict == "b" and r.altPick and r.remembered then
        return "Bank it on your bank alt: you set it to Alt on this character, so Send mails it there. "
            .. "Its row at the mailbox or the bank switches it back to Here."
    elseif verdict == "b" and r.altPick then
        return "Bank it on your bank alt: you picked Alt at the mailbox, so Send mails it there this visit."
    elseif verdict == "b" then
        local why = tostring(r.reason):gsub("^bank: ", "")
        return (BankAlt.BanksHere() and "Bank it here, don't list it yet: " or "Bank it on your bank alt, don't list it yet: ")
            .. why .. ". " .. (r.gain
            and string.format("Listed today it would bring %s%s more than a vendor.", unit and (money(unit) .. " each, ") or "",
                money(r.gain))
            or "No auction price yet, so the gain is unknown.")
    elseif verdict == "craft" then
        return "Bank it here: " .. ns.MailWindow.WhyKept(r) .. ". It waits in your bank, not your bags, until you craft."
            .. " (Settings > Mailing > Profession materials: Here, Alt or Off for each, per character.)"
    elseif verdict == "friend" and r.handDown then
        -- A spare bag handed down to an alt (HandDown.lua) shares the F tag: no binding sends it.
        return string.format("Goes to %s, your alt, at the mailbox: %s (Settings > Hand down bags).", tostring(r.to),
            ns.HandDown.ToText({ to = r.to, beats = r.handDown.beats, where = r.handDown.where }))
    elseif verdict == "friend" and r.food then
        -- A food going to the character of this account it is best for (Food.lua) shares the F tag.
        return string.format("Goes to %s, your character, at the mailbox: %s (Settings > Send food to who eats it).",
            tostring(r.to), tostring(r.reason))
    elseif verdict == "friend" then
        return string.format("Goes to %s at the mailbox: %s.", tostring(r.to),
            r.once and "you moved it there, this visit" or r.one and "your binding for this item"
                or r.what and (tostring(r.what) .. " binding") or "a binding")
    elseif verdict == "return" and r.route == "payback" then
        -- A payback (Paybacks.lua) shares the R tag: it is something this character made, not something
        -- they mailed, and Return to sender needn't be on.
        return string.format("Goes back to %s at the mailbox: a payback you picked for them; it counts off what you owe.",
            tostring(r.to))
    elseif verdict == "return" and r.sendBack then
        return string.format("Goes back to %s at the mailbox: held here for them, and Send back is on.", tostring(r.to))
    elseif verdict == "return" then
        return string.format("Goes back to %s at the mailbox: they mailed it to you, and Return to sender is on.",
            tostring(r.to))
    elseif verdict == "de" and r.deHere then
        -- An enchanter's cheap piece (Valuation.DisenchantsHere): kept to level Enchanting, not for its price.
        return "Disenchant it here: your Enchanting levels on it." .. (p.de
            and string.format(" Disenchanting today: %s.", money(p.de)) or "")
    elseif verdict == "de" then
        -- The auction price it beat, so the line can be checked against the auction tooltip (operator,
        -- 2026-11-16: "explain this math to me. i AH this one for 24s, DE for 15s").
        local text = string.format("Disenchanting today: %s, %s more than a vendor.", money(p.de), money(r.gain))
        if not r.ahNet then return text .. " No current auction price to compare." end
        local ahGain = r.ahNet - (r.vendor or 0)
        return text .. string.format(" The auction house brings less: %s each%s%s, %s after the %d%% cut and the "
            .. "%dh deposit.", money(unit), basis, ageText(p.age),
            ahGain > 0 and (money(ahGain) .. " more than a vendor") or "no more than a vendor",
            math.floor(settings.cut * 100 + 0.5), ns.Valuation.DURATION_HOURS[settings.duration])
    elseif ns.Valuation.Is(r, ns.Valuation.K.trash) then
        -- Vendor trash (Valuation.IsVendorTrash): its auction price is beside the point.
        return string.format("Vendor trash: sell it to a vendor (%s). Grey items don't sell at the auction house, "
            .. "whatever they are listed for there.", money(r.vendor))
    elseif p.ah then
        return string.format("Auction price today: %s each%s%s. After the %d%% cut and the deposit that's %s, "
            .. "so sell it to a vendor (%s).", money(unit), basis, ageText(p.age), math.floor(settings.cut * 100 + 0.5),
            (r.gain or 0) > 0 and ("under your " .. money(r.threshold) .. " minimum gain") or "less than a vendor pays",
            money(r.vendor)) .. sells
    end
    return string.format("Worth no more than a vendor today: sell it (%s).", money(r.vendor))
end

--- Pure: the tooltip lines for one item: { { text, r, g, b }, ... }. Every tagged line is in its
--- tag's colour (Palette), like the tag, the glow and the window's chip.
--- `item` is the valued bag item (or nil when it isn't in the bags), `record` the
--- MailworthyDB.mailed entry (or nil). `mode` (Config.Tooltips): "short" keeps the first line (the
--- tag) and the warnings only, and says nothing without a tag; "off" says nothing; else everything.
function BankAlt.TooltipLines(item, record, settings, mode)
    local lines = {}
    if mode == "off" then return lines end
    local short = mode == "short"
    local verdict = item and (item.advice or item.verdict)
    local tag = verdict and BankAlt.Tag(verdict)
    local r = item and item.result or {}
    local otherLabel, otherText
    if not tag then otherLabel, otherText = BankAlt.OtherLine(item, ns.Bags.HoldReason() or false) end
    local label = tag and (tag.text .. ": " .. tag.label .. (r.pinned and ", pinned" or "")) or otherLabel
    if not label and (short or not record) then return lines end
    lines[1] = { "Mailworthy" .. (label and ("  |cffffffff[" .. label .. "]|r") or ""), 1, 0.82, 0 }
    if otherText and not short then lines[#lines + 1] = { otherText, 1, 1, 1 } end
    if tag then
        if not short then lines[#lines + 1] = { tagText(verdict, item, settings), tag.fg[1], tag.fg[2], tag.fg[3] } end
        -- A BA pin beats this character's own profession (operator, 2026-11-13): said every time.
        if r.pinConflict then
            lines[#lines + 1] = { string.format("Your %s uses it, but the pin wins. To keep it here: Settings > Pinned"
                .. " items: Bank here (BH), or unpin it.", tostring(r.pinConflict)), BankAlt.WARN[1], BankAlt.WARN[2],
                BankAlt.WARN[3] }
        end
        -- Pinned to the bank alt, but the bank alt is skipped this visit: it waits for the next one.
        if verdict == "b" and r.pinned and ns.Bags.BankAltSkipped() then
            lines[#lines + 1] = { "Bank alt skipped this visit: it stays, and goes next time.", BankAlt.WARN[1],
                BankAlt.WARN[2], BankAlt.WARN[3] }
        end
    end
    if record and not short then
        local was = (record.route == "bank" and "Bank") or (record.route == "common" and "Common item")
            or (record.route == ns.Valuation.VENDOR and "Vendor")
            or (record.route == ns.Valuation.NO_PRICE and "No auction price yet")
            or (BankAlt.Tag(record.route) and BankAlt.Tag(record.route).label) or tostring(record.reason)
        lines[#lines + 1] = { string.format("Mailed for: %s%s, %s, from %s", was,
            record.gain and (" +" .. money(record.gain)) or "", date("%b %d", record.at or 0), tostring(record.from)),
            0.55, 0.75, 1 }
    end
    return lines
end

--- While the Mailworthy window shows, the item as the window has it (its settings: postage and
--- bindings), so the tooltip says what the window does; nil otherwise.
local function windowItem(link, itemID, slot)
    local window = ns.MailWindow.Frame()
    local result = window and window:IsVisible() and ns.MailWindow.Result()
    if not result then return nil end
    local byLink, byID
    for _, list in ipairs({ result.mail, result.keep }) do
        for _, it in ipairs(list) do
            if link and it.link == link then
                -- The row that holds this bag slot: stacks of one item may go different ways (a spare bag
                -- that stays beside one for an alt, Return to sender's share).
                for _, s in ipairs(slot and it.slots or {}) do
                    if s.bag .. ":" .. s.slot == slot then return it, result end
                end
                byLink = byLink or it
            end
            if itemID and it.itemID == itemID then byID = byID or it end
        end
    end
    local found = byLink or byID
    return found, found and result or nil
end

--- The bag slot a tooltip is shown for, "bag:slot", when its owner is a bag item button (its GetBagID /
--- GetID, read only, as Border reads them); nil for any other owner.
local function ownerSlot(tooltip)
    local owner = call(tooltip.GetOwner, tooltip)
    if type(owner) ~= "table" then return nil end
    local bag, slot = call(owner.GetBagID, owner), call(owner.GetID, owner)
    if type(bag) ~= "number" or type(slot) ~= "number" then return nil end
    return bag .. ":" .. slot
end

local function onTooltip(tooltip, data)
    if not ns.Features.On("tooltipLines") then return end
    if tooltip ~= rawget(_G, "GameTooltip") then return end
    local size = ns.Config.Tooltips()
    if size == "off" then return end
    local link = select(2, call(rawget(_G, "TooltipUtil") and TooltipUtil.GetDisplayedItem, tooltip))
    local itemID = type(data) == "table" and tonumber(data.id) or nil
    -- The slot hovered, when the tooltip is a bag button's: identical stacks can have different places
    -- (Codex review, 2026-12-06: of two bags, one staying and one for an alt, both tooltips said the same).
    local slot = ownerSlot(tooltip)
    local shown, shownResult = windowItem(link, itemID, slot)
    if not shown and not BankAlt.Active() and not ns.Pins.Any() and not ns.Held.Any() then return end
    local c = shown and { result = shownResult } or current()
    local inSlot = not shown and slot and c.bySlot[slot] or nil
    if inSlot and link and inSlot.link ~= link then inSlot = nil end
    -- (`auctions`: Codex review, 2026-12-03: left out here, the count was missing from the tooltip exactly
    -- while the Mailworthy window was open)
    local item = shown and { result = shown.result, price = shown.price, auctions = shown.auctions,
            advice = BankAlt.Verdict(shown) }
        or inSlot or (link and c.byLink[link]) or (itemID and c.byItemID[itemID]) or nil
    local mode = BankAlt.Mode()
    -- A main that never sent says something only about its pinned items (their tag shows).
    if not shown and mode == nil and not (item and item.verdict) then return end
    itemID = itemID or (shown and shown.itemID) or (item and item.itemID)
    -- On a main, no "Mailed for": that belongs on the bank alt.
    local record = mode and mode ~= "sent" and itemID and type(MailworthyDB.mailed) == "table"
        and MailworthyDB.mailed[itemID] or nil
    if type(record) ~= "table" then record = nil end
    local lines = BankAlt.TooltipLines(item, record, c.result and c.result.settings or BankAlt.Settings(), size)
    if #lines == 0 then return end
    if size ~= "short" then tooltip:AddLine(" ") end -- short: no spacer, one line where it can
    for _, l in ipairs(lines) do tooltip:AddLine(l[1], l[2], l[3], l[4], true) end
end

function BankAlt.InstallTooltip()
    if not ns.Features.On("tooltipLines") then
        ns.Log.Add("bankalt", "tooltip lines off (/mw feature tooltipLines on, then /reload)")
        return false
    end
    local processor, enum = rawget(_G, "TooltipDataProcessor"), rawget(_G, "Enum")
    local itemType = type(enum) == "table" and type(enum.TooltipDataType) == "table" and enum.TooltipDataType.Item
    if type(processor) ~= "table" or type(processor.AddTooltipPostCall) ~= "function" or itemType == nil then
        ns.Log.Add("bankalt", "TooltipDataProcessor missing: no tooltip lines")
        return false
    end
    local ok, err = pcall(processor.AddTooltipPostCall, itemType, function(tooltip, data)
        local okLines, errLines = pcall(onTooltip, tooltip, data)
        if not okLines then ns.Log.Caught("bankalt", "tooltip error: %s", tostring(errLines)) end
    end)
    ns.Log.Add("bankalt", "tooltip lines %s", ok and "installed" or ("failed: " .. tostring(err)))
    return ok
end

-- Summary --------------------------------------------------------------------------

--- Pure: totals per verdict for the summary window.
function BankAlt.Summary(result)
    local s = { ah = { stacks = 0, items = 0, gain = 0 }, b = { stacks = 0, items = 0, gain = 0 },
        de = { stacks = 0, items = 0, gain = 0 }, v = { stacks = 0, items = 0, vendor = 0, wasAuction = 0 },
        pin = { stacks = 0, items = 0, gain = 0 } }
    local mailed = type(MailworthyDB.mailed) == "table" and MailworthyDB.mailed or {}
    for _, list in ipairs({ result.mail, result.keep }) do
        for _, item in ipairs(list) do
            local v = item.verdict
            -- Pinned items have their own row (operator, 2026-11-13), not "for a later phase".
            if (v == "b" or v == "here") and item.result and item.result.pinned then v = "pin" end
            local t = v and s[v]
            if t then
                t.stacks, t.items = t.stacks + item.stacks, t.items + item.count
                if v == "v" then
                    t.vendor = t.vendor + (item.result.vendor or 0)
                    local record = mailed[item.itemID]
                    if type(record) == "table" and (record.route == "ah" or record.listRoute == "ah") then
                        t.wasAuction = t.wasAuction + 1
                    end
                else
                    t.gain = t.gain + (item.result.gain or 0)
                end
            end
        end
    end
    return s
end

local ROW_TEXT = {
    ah = function(t) return string.format("%d stack%s to list", t.stacks, t.stacks == 1 and "" or "s"), "+" .. money(t.gain) end,
    b = function(t)
        return string.format("%d stack%s to bank for a later phase", t.stacks, t.stacks == 1 and "" or "s"), "+" .. money(t.gain)
    end,
    de = function(t) return string.format("%d item%s to disenchant", t.items, t.items == 1 and "" or "s"), "+" .. money(t.gain) end,
    pin = function(t) return string.format("%d pinned stack%s to bank", t.stacks, t.stacks == 1 and "" or "s"), "" end,
    v = function(t)
        return string.format("%d stack%s to sell to a vendor%s", t.stacks, t.stacks == 1 and "" or "s",
            t.wasAuction > 0 and string.format(" (%d mailed for the auction house)", t.wasAuction) or ""), money(t.vendor)
    end,
}

local summaryWin
local SUMMARY_BOTTOM = -74 - 5 * 28 - 12 -- the row of buttons under the five rows

function BankAlt.CreateWindow()
    if frame then return frame end
    local W = ns.Widgets
    -- One name for it everywhere: "Bank alt summary" (UX review U6; it was "Mailworthy: what to sell").
    -- On the Shell's own strata (it was DIALOG: laid over Settings where there is no room beside it, it
    -- opened behind it, with the controller's highlight on it).
    summaryWin = W.Shell({ name = "MailworthySummaryFrame", width = 440, height = 286, title = "Bank alt summary",
        refresh = function() BankAlt.RefreshWindow() end })
    frame = summaryWin.frame
    header = W.Label(frame, "GameFontNormal")
    header:SetPoint("TOPLEFT", 24, -50)
    rows = {}
    for i, key in ipairs({ "ah", "b", "pin", "de", "v" }) do
        local row = {}
        local y = -74 - (i - 1) * 28
        row.chipBg = frame:CreateTexture(nil, "BORDER")
        row.chipBg:SetSize(84, 16)
        row.chipBg:SetPoint("TOPLEFT", 26, y)
        row.chip = W.Label(frame, "GameFontHighlightSmall")
        row.chip:SetPoint("CENTER", row.chipBg, "CENTER")
        row.text = W.Label(frame, "GameFontHighlight")
        row.text:SetPoint("TOPLEFT", 120, y - 1)
        -- Up to the value on its right (RefreshWindow gives it what the value leaves), on two lines when it
        -- must: "12 stacks to sell to a vendor (3 mailed for the auction house)" ran through the value
        -- and out of the window. Never cut: nothing else on this window says it (Codex review, 2026-11-30).
        row.text:SetJustifyH("LEFT")
        if row.text.SetMaxLines then row.text:SetMaxLines(2) end
        row.value = W.Label(frame, "GameFontHighlight")
        row.value:SetPoint("TOPRIGHT", -26, y - 1)
        rows[key] = row
    end
    summaryWin.at(summaryWin.Done("MailworthySummaryDone"), -24, SUMMARY_BOTTOM, "TOPRIGHT") -- "Done", like every window
    summaryWin.at(W.Button(frame, "Scan details", 120, function() ns.Bags.Scan(frame) end, "MailworthySummaryScan"),
        24, SUMMARY_BOTTOM)
    return frame
end

function BankAlt.RefreshWindow()
    if not frame then return end
    local c = current()
    local summary = BankAlt.Summary(c.result)
    header:SetText(c.result.priced and "With today's prices" or "No auction prices here: install Auctionator or TSM")
    for key, row in pairs(rows) do
        -- The chip as the bag tag reads (BA / BH follow where this character banks).
        -- Pins follow this character's pin mode (BH by the setting too: Codex review, 2026-11-13).
        local tag = BankAlt.Tag(key == "pin" and (ns.Pins.HereBecause() and "here" or "b") or key)
        row.chipBg:SetColorTexture(tag.bg[1], tag.bg[2], tag.bg[3], 0.9)
        row.chip:SetText(tag.text .. " " .. (key == "pin" and "pinned" or tag.label:lower()))
        local text, value = ROW_TEXT[key](summary[key])
        row.text:SetText(text)
        row.value:SetText(value)
        row.text:SetWidth(440 - 120 - 26 - 8 - (ns.Widgets.LabelWidth(row.value) or 0))
    end
    summaryWin.Finish(SUMMARY_BOTTOM, false)
end

--- `opener`: the Mailworthy window whose button opened it (placed beside that), or nil (centred).
function BankAlt.ShowWindow(opener)
    if not frame then BankAlt.CreateWindow() end
    -- Through the Shell's Show: pressed again while open, the controller's highlight still moves to it.
    summaryWin.Show(opener, function() BankAlt.Invalidate() end)
    ns.Log.Add("bankalt", "summary shown")
end

function BankAlt.Frame() return frame end

ns.Border.AddDecorator(BankAlt.Decorate)

ns.On("PLAYER_LOGIN", function()
    BankAlt.CreateWindow()
    BankAlt.InstallTooltip()
    -- Legend under the combined bags (a font string: not seen by smart navigation).
    local bags = rawget(_G, "ContainerFrameCombinedBags")
    if type(bags) == "table" and ns.Features.On("bankAltTags") then
        legend = bags:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        legend:SetPoint("TOPRIGHT", bags, "BOTTOMRIGHT", -10, -4)
    end
    -- Anything a scan reads (Bags.OnInputsChanged: locks, pins, bindings, picks, returns, quests...).
    ns.Bags.OnInputsChanged(function(_, lazy)
        if lazy then BankAlt.Invalidate() else BankAlt.Redraw() end
    end)
    ns.Mailer.OnSent(function() BankAlt.AfterSend() end)
    local settings = ns.SettingsUI.Frame()
    if settings then settings:HookScript("OnHide", redraw) end
    local api = ns.Prices.Auctionator()
    if api and type(api.RegisterForDBUpdate) == "function" then
        pcall(api.RegisterForDBUpdate, ns.Prices.CALLER, redraw)
    end
    -- RegisterForDBUpdate misses the Selling tab's price for the item being posted (Prices.WatchWrites).
    ns.Prices.OnWrite(redraw)
    redraw()
end)
--- Did the last valuation leave something to read again: an item whose data wasn't loaded yet
--- (its vendor price unknown, soulbound ones too: Codex review), or whose price call failed? A bag
--- update then redraws the tags even if the bags look the same.
function BankAlt.Waiting()
    local result = cache.result
    if cache.dirty or type(result) ~= "table" then return false end
    for _, list in ipairs({ result.mail or {}, result.keep or {}, result.unmailable or {} }) do
        for _, item in ipairs(list) do
            local r = item.result
            if item.vendor == nil or (type(r) == "table" and (ns.Valuation.Is(r, ns.Valuation.K.notLoaded) or r.failed)) then
                return true
            end
        end
    end
    return false
end

-- Each shot of a bow or gun takes an arrow or a bullet: a bag update that changes nothing but an ammo
-- stack's size (Bags.Fingerprint) only marks the tags stale, read again at the next hover or bag draw,
-- instead of redrawing every button (a CurseForge report, 2026-11-14: stutter while shooting, with
-- Baganator, whose buttons are redrawn even with the bags closed). Lazily, so the ammo's own count, a
-- friend's new skill (Comms) or anything else a bag update used to pick up still arrives (Codex review).
local lastBags
local bagUpdates = { seen = 0, redrawn = 0 }
ns.On("BAG_UPDATE_DELAYED", function()
    bagUpdates.seen = bagUpdates.seen + 1
    local key = ns.Bags.Fingerprint()
    if key == lastBags and not BankAlt.Waiting() then
        BankAlt.Invalidate()
        return
    end
    lastBags = key
    bagUpdates.redrawn = bagUpdates.redrawn + 1
    redraw()
end)

--- /mw report: how many bag updates came, and how many of them redrew the tags (shooting a bow or
--- gun should add to the first only).
function BankAlt.ReportLines()
    return { string.format("bag tags: %d bag update(s) this session, %d redrew the tags", bagUpdates.seen,
        bagUpdates.redrawn) }
end
