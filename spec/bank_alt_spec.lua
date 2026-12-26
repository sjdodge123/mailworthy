-- The bank alt view: AH / DE / V tags on bag slots recomputed with this
-- character's own prices (no postage: nothing is mailed from here), tooltip
-- lines with today's verdict and why it was mailed, and the summary window.
-- Tags are textures / font strings only: the stub errors on any field written
-- on Blizzard's bag buttons.
local loadAddon = require("spec.support.load_addon")

describe("bank alt view", function()
    local ns, combined, prices, postCalls, tooltipLines, displayed

    local function tagOf(button)
        for _, f in ipairs(button.fontStrings) do
            if f:IsShown() then return f.text end
        end
        return nil
    end

    local function hover(link, itemID)
        tooltipLines, displayed = {}, link
        postCalls[0](GameTooltip, { id = itemID })
        return table.concat(tooltipLines, "\n")
    end

    before_each(function()
        ns = loadAddon()
        ns.Valuation.DEFAULTS.minGain = 500 -- these fixtures were built on the old 5s default (1s since 2026-11-07)
        prices, postCalls, tooltipLines = {}, {}, {}
        _G.Auctionator = { API = { v1 = {
            GetAuctionPriceByItemLink = function(_, l) return prices[l] and prices[l].ah end,
            GetAuctionAgeByItemLink = function() return 0 end,
            IsAuctionDataExactByItemLink = function() return true end,
            GetDisenchantPriceByItemLink = function(_, l) return prices[l] and prices[l].de end,
        } } }
        _G.DisenchantryDB = {}
        _G.Enum = { TooltipDataType = { Item = 0 } }
        _G.TooltipDataProcessor = { AddTooltipPostCall = function(t, fn) postCalls[t] = fn end }
        _G.TooltipUtil = { GetDisplayedItem = function() return "name", displayed end }
        rawset(GameTooltip, "AddLine", function(_, text) table.insert(tooltipLines, text) end)

        WowStub.setBag(0, 1, WowStub.item(2770, "Copper Ore", { count = 5, sell = 5 }))
        prices[WowStub.link(2770, "Copper Ore")] = { ah = 174 }
        WowStub.setBag(0, 2, WowStub.item(2589, "Linen Cloth", { count = 20, sell = 10 }))
        prices[WowStub.link(2589, "Linen Cloth")] = { ah = 38 } -- 722 - 60 (half deposit) - 200 = 4s 62c: under 5s
        WowStub.setBag(0, 3, WowStub.item(6360, "Green Ring", { quality = 2, class = 4, sell = 50 }))
        prices[WowStub.link(6360, "Green Ring")] = { de = 1000 }
        WowStub.setBag(0, 4, WowStub.item(6948, "Hearthstone", { bound = true, sell = 0 }))
        combined = ContainerFrameCombinedBags
        combined.Items = { WowStub.itemButton(0, 1), WowStub.itemButton(0, 2), WowStub.itemButton(0, 3),
            WowStub.itemButton(0, 4) }
        ns.Fire("PLAYER_LOGIN")
        ns.Config.SetBankAlt("Rettana Quilwrit") -- this character is the bank alt
        MailworthyDB.bankAlts["Classic Beta PvP|Alliance"] = "Rettana Quilwrit"
        ns.BankAlt.Redraw()
    end)

    after_each(function()
        _G.Auctionator, _G.DisenchantryDB, _G.Enum, _G.TooltipDataProcessor, _G.TooltipUtil = nil, nil, nil, nil, nil
        rawset(GameTooltip, "AddLine", nil)
        for _, line in ipairs(ns.Log.Lines()) do assert.is_nil(line:find("error", 1, true), line) end
    end)

    it("tags each slot with today's verdict: AH, DE, V; nothing on soulbound items", function()
        combined:UpdateItems()
        assert.equal("AH", tagOf(combined.Items[1]), "Copper Ore: 826 - 6 (half the 12c deposit), no postage, vs 25c")
        assert.equal("V", tagOf(combined.Items[2]), "Linen Cloth: gain 4s 62c, under 5s")
        assert.equal("DE", tagOf(combined.Items[3]))
        assert.is_nil(tagOf(combined.Items[4]))
    end)

    -- A CurseForge report, 2026-12-08 (v0.54.0): "Cant see the Tags AH, DE or V anymore on the item in the
    -- bags". Hand down bags reads a spare bag's size from its tooltip line in every scan; on a client whose
    -- CONTAINER_SLOTS has positional arguments (deDE, frFR, esES, esMX, ptBR, ruRU) that read errored, the
    -- scan with it, and no slot got a tag.
    it("a spare bag on a German client: the tags are still drawn, and the bag's size is read", function()
        local real = rawget(_G, "CONTAINER_SLOTS")
        _G.CONTAINER_SLOTS = "%1$d Platz %2$s"
        WowStub.setBag(0, 5, WowStub.item(4245, "Kleiner Seidenpack", { class = 1, subclass = 0, sell = 50 }))
        WowStub.state.tooltipLines[4245] = { "10 Platz Tasche" }
        ns.Fire("BAG_UPDATE_DELAYED")
        ns.BankAlt.Redraw()
        _G.CONTAINER_SLOTS = real
        assert.equal("AH", tagOf(combined.Items[1]))
        assert.equal("V", tagOf(combined.Items[2]))
        assert.equal("DE", tagOf(combined.Items[3]))
        assert.equal(10, ns.HandDown.BagSlots(4245))
    end)

    it("a skin that fades the button's textures (EllesmereUI, issue #89) leaves the tag's background", function()
        combined:UpdateItems()
        local button = combined.Items[1]
        assert.equal("AH", tagOf(button))
        -- EllesmereUI's ApplyButton / Restrip: SetAlpha(0) on every texture region it doesn't keep.
        for _, region in ipairs(button.textures) do region:SetAlpha(0) end
        combined:UpdateItems()
        for _, region in ipairs(button.textures) do region:SetAlpha(0) end -- a restrip without a redraw
        assert.equal(1, #button.textures, "the tag background")
        assert.equal(1, button.textures[1]:GetAlpha())
        assert.is_true(button.textures[1]:IsShown())
        assert.equal("AH", tagOf(button))
        -- A skin that fades font strings too leaves the letters.
        for _, region in ipairs(button.fontStrings) do region:SetAlpha(0) end
        assert.equal(1, button.fontStrings[1]:GetAlpha())
    end)

    -- Operator, 2026-11-13: one colour per destination (Palette); the bank alt banks its pins here.
    it("a pinned item on the bank alt is BH, in BH's colour, like its glow", function()
        ns.Pins.Set(2589, WowStub.link(2589, "Linen Cloth"), ns.Pins.BANK, "spec") -- V by the market
        combined:UpdateItems()
        assert.equal("BH", tagOf(combined.Items[2]))
        local colours = {}
        for _, tex in ipairs(combined.Items[2].textures) do colours[#colours + 1] = tex.color end
        assert.truthy(#colours > 0)
        local function has(c) for _, got in ipairs(colours) do if got and got[1] == c[1] and got[2] == c[2] then return true end end end
        assert.is_true(has(ns.Palette.BH.bg), "the tag")
        assert.equal("AH", tagOf(combined.Items[1]))
    end)

    it("counts no postage on the bank alt", function()
        local item
        for _, i in ipairs(ns.BankAlt.Refresh().mail) do if i.itemID == 2770 then item = i end end
        assert.equal(0, item.result.postage)
        assert.equal(826 - 6 - 25, item.result.gain, "half of the 12c deposit: floor(25 x 5%) x 12")
    end)

    it("B: bank it for a later phase, with the tooltip and a summary row", function()
        WowStub.setBag(0, 5, WowStub.item(10940, "Strange Dust", { count = 10, sell = 2, subclass = 12 }))
        prices[WowStub.link(10940, "Strange Dust")] = { ah = 100 }
        combined.Items[5] = WowStub.itemButton(0, 5)
        ns.BankAlt.Redraw()
        combined:UpdateItems()
        assert.equal("BH", tagOf(combined.Items[5]), "on the bank alt: bank it here")
        local text = hover(WowStub.link(10940, "Strange Dust"), 10940)
        assert.truthy(text:find("Mailworthy  |cffffffff[BH: Bank here]|r", 1, true), text)
        -- no postage here: 950 - 6 (half the 12c deposit) - 20 vendor = 9s 24c
        assert.truthy(text:find("Bank it here, don't list it yet: enchanting materials sell once raids open (launch day 35). "
            .. "Listed today it would bring 1s each, 9s 24c more than a vendor.", 1, true), text)
        assert.same({ stacks = 1, items = 10, gain = 924 }, ns.BankAlt.Summary(ns.BankAlt.Refresh()).b)
        ns.HandleSlash("summary")
        assert.is_true(MailworthySummaryFrame:IsShown())
    end)

    it("B without Auctionator: the tag stays, the tooltip says the gain is unknown", function()
        _G.Auctionator = nil
        WowStub.setBag(0, 5, WowStub.item(10940, "Strange Dust", { count = 10, sell = 2, subclass = 12 }))
        combined.Items[5] = WowStub.itemButton(0, 5)
        ns.BankAlt.Redraw()
        combined:UpdateItems()
        assert.equal("BH", tagOf(combined.Items[5]))
        local text = hover(WowStub.link(10940, "Strange Dust"), 10940)
        assert.truthy(text:find("Bank it here, don't list it yet: enchanting materials sell once raids open (launch day 35). "
            .. "No auction price yet, so the gain is unknown.", 1, true), text)
        assert.same({ stacks = 1, items = 10, gain = 0 }, ns.BankAlt.Summary(ns.BankAlt.Refresh()).b)
    end)

    it("follows a lock at once (a locked item has no tag)", function()
        ns.Locks.ToggleItem(2770, "link", "spec")
        assert.is_nil(tagOf(combined.Items[1]))
    end)

    it("not on other characters unless the setting says every character", function()
        MailworthyDB.bankAlts["Classic Beta PvP|Alliance"] = "Roknua Themicrulah"
        ns.BankAlt.Redraw()
        assert.is_nil(tagOf(combined.Items[1]))
        assert.equal("", hover(WowStub.link(2770, "Copper Ore"), 2770))
        ns.Config.Set("tagsEverywhere", true)
        ns.BankAlt.Redraw()
        assert.equal("AH", tagOf(combined.Items[1]))
    end)

    it("tooltip: today's verdict with the numbers, and why it was mailed", function()
        MailworthyDB.mailed = { [2589] = { route = "ah", gain = 821, at = WowStub.state.serverTime,
            from = "Tilda Quickfoot", to = "Rettana Quilwrit" } }
        local text = hover(WowStub.link(2589, "Linen Cloth"), 2589)
        assert.truthy(text:find("Mailworthy  |cffffffff[V: Vendor]|r", 1, true), text)
        assert.truthy(text:find("Auction price today: 38c each (scanned today). After the 5% cut and the deposit "
            .. "that's under your 5s minimum gain, so sell it to a vendor (2s).", 1, true), text)
        assert.truthy(text:find("Mailed for: Auction +8s 21c, " .. date("%b %d", WowStub.state.serverTime)
            .. ", from Tilda Quickfoot", 1, true), text)
        text = hover(WowStub.link(2770, "Copper Ore"), 2770)
        assert.truthy(text:find("Auction price today: 1s 74c each (scanned today). After the 5% cut and the 24h deposit: "
            .. "7s 95c more than a vendor.", 1, true), text)
        assert.is_nil(text:find("Mailed for", 1, true), "never mailed: no such line")
    end)

    -- operator, 2026-11-30: a V tag saying "3s each (3-day median)" under Auctionator's own 29s line.
    it("tooltip: the median names the last scan it lowered; a long shot says both prices and both outcomes", function()
        local linen = WowStub.link(2589, "Linen Cloth")
        local rows = { { rawDay = 9, maxSeen = 45 }, { rawDay = 8, maxSeen = 30 }, { rawDay = 7, maxSeen = 28 } }
        _G.Auctionator.Database = { GetPriceHistory = function(_, key) return key == "2589" and rows or nil end }
        _G.Auctionator.Utilities = { BasicDBKeyFromLink = function(l) return l:match("item:(%d+)") end }
        prices[linen] = { ah = 45 }
        ns.BankAlt.Redraw()
        local text = hover(linen, 2589)
        assert.truthy(text:find("[V: Vendor]", 1, true), text)
        assert.truthy(text:find("Auction price today: 30c each (3-day median; the last scan says 45c) (scanned today).", 1, true), text)
        -- 6s today: 20 x 6s x 0.95 = 1g 14s, less the 1s 20c deposit (no postage on the bank alt) and 2s
        rows[1].maxSeen = 600
        prices[linen] = { ah = 600 }
        ns.BankAlt.Redraw()
        combined:UpdateItems()
        assert.equal("AH", tagOf(combined.Items[2]))
        text = hover(linen, 2589)
        assert.truthy(text:find("A long shot, about 6% to sell: the last scan says 6s each (scanned today), the 3-day median "
            .. "30c. If it sells: 1g 12s more than a vendor. If it doesn't, the listing costs 1s 20c (the 24h deposit).",
            1, true), text)
        -- one listed against our twenty: the last scan counts for little (30c x 20 ^ (1 / 21) = 35c): V again
        rows[1].available = 1
        ns.BankAlt.Redraw()
        text = hover(linen, 2589)
        assert.truthy(text:find("[V: Vendor]", 1, true), text)
    end)

    -- operator, 2026-11-30 ("Every AH verdict"): the tooltip says when TradeSkillMaster's numbers decided.
    it("tooltip: TradeSkillMaster's market value named when it lowered the price, and its sale rate", function()
        local function line(result, price)
            local lines = ns.BankAlt.TooltipLines({ verdict = "ah", result = result, price = price }, nil, ns.Valuation.Settings(), "full")
            local out = {}
            for _, l in ipairs(lines) do out[#out + 1] = l[1] end
            return table.concat(out, "\n")
        end
        local text = line({ action = "mail", route = "ah", ahUnit = 150, scans = 1, gain = 751, saleRate = 0.125,
            tsmCap = { market = 150, was = 174 } }, { ah = 174, age = 0 })
        assert.truthy(text:find("Auction price today: 1s 50c each (TradeSkillMaster's market value; the last scan says 1s 74c) "
            .. "(scanned today).", 1, true), text)
        assert.truthy(text:find("more than a vendor. TradeSkillMaster: about 13% of postings sell.", 1, true), text)
        text = line({ action = "mail", route = "ah", ahUnit = 174, scans = 1, gain = 751 }, { ah = 174, age = 0 })
        assert.is_nil(text:find("TradeSkillMaster", 1, true), "without its numbers: as before")
    end)

    -- UX review, 2026-11-30: a payback shares the R tag, and its tooltip claimed "they mailed it to you, and
    -- Return to sender is on" for something this character made, with Return to sender off.
    it("tooltip: a payback says it is a payback, a return that it goes back", function()
        local function line(result)
            local lines = ns.BankAlt.TooltipLines({ verdict = "return", result = result, price = {} }, nil, ns.Valuation.Settings(), "full")
            local out = {}
            for _, l in ipairs(lines) do out[#out + 1] = l[1] end
            return table.concat(out, "\n")
        end
        local payback = line({ action = "mail", route = "payback", to = "Bob Surname" })
        assert.truthy(payback:find("Goes back to Bob Surname at the mailbox: a payback you picked for them; it counts off what you owe.",
            1, true), payback)
        assert.is_nil(payback:find("Return to sender is on", 1, true))
        local back = line({ action = "mail", route = "return", to = "Bob Surname" })
        assert.truthy(back:find("they mailed it to you, and Return to sender is on.", 1, true), back)
    end)

    -- Operator, 2026-11-16: a green tagged DE at a 24s auction price. Auctionator's Selling tab saves the
    -- price of the item being posted without a RegisterForDBUpdate callback (Prices.WatchWrites).
    it("a price Auctionator saves quietly redraws the tags; DE says the auction price it beat", function()
        local ring = WowStub.link(6360, "Green Ring")
        _G.Auctionator.Database = { SetPrice = function(_, _, price) prices[ring].ah = price end }
        assert.is_true(ns.Prices.WatchWrites())
        combined:UpdateItems()
        assert.equal("DE", tagOf(combined.Items[3]))
        assert.truthy(hover(ring, 6360):find("Disenchanting today: 10s, 9s 50c more than a vendor. "
            .. "No current auction price to compare.", 1, true))
        -- 9s listed: 855 - 12 (half the 24c deposit) = 8s 43c, under the 10s disenchant.
        _G.Auctionator.Database:SetPrice("6360", 900)
        combined:UpdateItems()
        assert.truthy(hover(ring, 6360):find("No current auction price", 1, true), "not before the delay")
        WowStub.runTimers()
        combined:UpdateItems()
        assert.equal("DE", tagOf(combined.Items[3]))
        local text = hover(ring, 6360)
        assert.truthy(text:find("Disenchanting today: 10s, 9s 50c more than a vendor. The auction house brings less: "
            .. "9s each (scanned today), 7s 93c more than a vendor after the 5% cut and the 24h deposit.", 1, true), text)
        -- 24s listed: the auction house wins.
        _G.Auctionator.Database:SetPrice("6360", 2400)
        WowStub.runTimers()
        combined:UpdateItems()
        assert.equal("AH", tagOf(combined.Items[3]))
    end)

    -- Operator, 2026-11-20: grey items the vendor's sell-trash button takes were tagged AH.
    it("vendor trash says to vendor it, not what the auction house lists it for", function()
        local item = { advice = "v", quality = 0, vendor = 12, price = { ah = 9000, age = 0 },
            result = ns.Valuation.Evaluate({ quality = 0, vendor = 12, count = 5, stacks = 1 }, { ah = 9000, age = 0 },
                ns.BankAlt.Settings()) }
        local lines = ns.BankAlt.TooltipLines(item, nil, ns.BankAlt.Settings(), "full")
        assert.equal("Mailworthy  |cffffffff[V: Vendor]|r", lines[1][1])
        assert.equal("Vendor trash: sell it to a vendor (60c). Grey items don't sell at the auction house, whatever "
            .. "they are listed for there.", lines[2][1])
    end)

    it("an enchanter's disenchant-here piece says why, not a price race", function()
        local item = { advice = "de", price = { de = 400 }, result = { action = "keep", deHere = true, vendor = 50 } }
        local lines = ns.BankAlt.TooltipLines(item, nil, ns.BankAlt.Settings(), "full")
        assert.equal("Disenchant it here: your Enchanting levels on it. Disenchanting today: 4s.", lines[2][1])
        item.price = {}
        lines = ns.BankAlt.TooltipLines(item, nil, ns.BankAlt.Settings(), "full")
        assert.equal("Disenchant it here: your Enchanting levels on it.", lines[2][1])
    end)

    -- A CurseForge request, 2026-11-14: "make the item tooltip text either reduced or hidden".
    it("Settings' Item tooltips: short is the tag in one line, off is nothing, full is everything", function()
        MailworthyDB.mailed = { [2589] = { route = "ah", gain = 821, at = WowStub.state.serverTime,
            from = "Tilda Quickfoot", to = "Rettana Quilwrit" } }
        local linen = WowStub.link(2589, "Linen Cloth")
        assert.equal("full", ns.Config.Tooltips(), "the default")
        ns.Config.Set("tooltips", "short")
        assert.equal("Mailworthy  |cffffffff[V: Vendor]|r", hover(linen, 2589), "no spacer, no numbers, no Mailed for")
        ns.Config.Set("tooltips", "off")
        assert.equal("", hover(linen, 2589))
        ns.Config.Set("tooltips", "full")
        local text = hover(linen, 2589)
        assert.truthy(text:find("Auction price today", 1, true), text)
        assert.truthy(text:find("Mailed for", 1, true), text)
    end)

    it("short tooltips keep a warning (operator: anything breaking the pattern is explained)", function()
        local item = { advice = "b", result = { action = "mail", route = "bank", pinned = true, pinConflict = "Tailoring" } }
        local lines = ns.BankAlt.TooltipLines(item, nil, ns.BankAlt.Settings(), "short")
        assert.equal(2, #lines)
        assert.truthy(lines[1][1]:find("pinned", 1, true), lines[1][1])
        assert.truthy(lines[2][1]:find("the pin wins", 1, true), lines[2][1])
        assert.same({}, ns.BankAlt.TooltipLines(item, nil, ns.BankAlt.Settings(), "off"))
        -- Short says nothing for an item with no tag, even with a Mailed for record.
        assert.same({}, ns.BankAlt.TooltipLines(nil, { route = "ah", at = 0, from = "Bob" }, ns.BankAlt.Settings(), "short"))
    end)

    -- A CurseForge report, 2026-11-14: "stutter consistently everytime I am shooting a gun" with Baganator.
    it("a shot (the ammo stack one smaller) values and redraws nothing; any other bag change does", function()
        WowStub.setBag(0, 5, WowStub.item(2516, "Light Shot", { count = 200, sell = 0, class = 6 }))
        ns.Fire("BAG_UPDATE_DELAYED") -- the bullets arrive: a real change
        combined:UpdateItems()
        local evaluate, evaluated = ns.Bags.Evaluate, 0
        ns.Bags.Evaluate = function(...)
            evaluated = evaluated + 1
            return evaluate(...)
        end
        local refreshes, refreshAll = 0, ns.Border.RefreshAll
        ns.Border.RefreshAll = function(...)
            refreshes = refreshes + 1
            return refreshAll(...)
        end
        WowStub.setBag(0, 5, WowStub.item(2516, "Light Shot", { count = 199, sell = 0, class = 6 }))
        ns.Fire("BAG_UPDATE_DELAYED")
        assert.equal(0, evaluated, "a shot: nothing valued")
        assert.equal(0, refreshes, "and no button redrawn")
        combined:UpdateItems() -- the bag draws again (open bags do): read again, lazily (Codex review)
        assert.equal(1, evaluated)
        assert.equal("AH", tagOf(combined.Items[1]), "the tags stay")
        WowStub.setBag(0, 1, WowStub.item(2770, "Copper Ore", { count = 4, sell = 5 }))
        ns.Fire("BAG_UPDATE_DELAYED")
        ns.Border.RefreshAll = refreshAll
        assert.equal(1, refreshes, "the ore stack shrank: every button redrawn")
        combined:UpdateItems()
        assert.equal(2, evaluated)
        -- Something was waiting for its item data: the next bag update reads again, shot or not.
        local waiting = ns.BankAlt.Waiting
        ns.BankAlt.Waiting = function() return true end
        WowStub.setBag(0, 5, WowStub.item(2516, "Light Shot", { count = 198, sell = 0, class = 6 }))
        ns.Fire("BAG_UPDATE_DELAYED")
        combined:UpdateItems()
        ns.BankAlt.Waiting, ns.Bags.Evaluate = waiting, evaluate
        assert.equal(3, evaluated)
        assert.equal("bag tags: 4 bag update(s) this session, 3 redrew the tags", ns.BankAlt.ReportLines()[1])
    end)

    it("waits for an item's data on every list: a soulbound ring with no vendor price yet (Codex review)", function()
        combined:UpdateItems()
        assert.is_false(ns.BankAlt.Waiting())
        local vendor = ns.Prices.Vendor
        ns.Prices.Vendor = function(link) if link == WowStub.link(6948, "Hearthstone") then return nil end return vendor(link) end
        ns.BankAlt.Redraw()
        combined:UpdateItems()
        ns.Prices.Vendor = vendor
        assert.is_true(ns.BankAlt.Waiting(), "the Hearthstone (soulbound, unmailable) has no vendor price yet")
    end)

    -- Operator, 2026-11-08: Sharp Claw and Jade said nothing; 2026-11-11: "if the recommendation is to
    -- keep in my bag because some profession needs it, it should recommend Banking", with a tag and an
    -- explanation like the AH's and the vendor's.
    it("a profession keep: BH on the bag slot, [BH: Bank here] in the tooltip, not in the summary", function()
        WowStub.state.professions = { { index = 1, name = "Blacksmithing", rank = 60, maxRank = 150, skillLine = 164 } }
        WowStub.setBag(0, 5, WowStub.item(5635, "Sharp Claw", { count = 4, sell = 45, class = 7, subclass = 6 }))
        prices[WowStub.link(5635, "Sharp Claw")] = { ah = 900 }
        WowStub.setBag(0, 6, WowStub.item(1529, "Jade", { quality = 2, count = 2, sell = 700, class = 7, subclass = 7 }))
        prices[WowStub.link(1529, "Jade")] = { ah = 2150 }
        combined.Items[5], combined.Items[6] = WowStub.itemButton(0, 5), WowStub.itemButton(0, 6)
        ns.BankAlt.Redraw()
        combined:UpdateItems()
        assert.equal("BH", tagOf(combined.Items[5]))
        assert.equal("BH", tagOf(combined.Items[6]))
        local text = hover(WowStub.link(5635, "Sharp Claw"), 5635)
        assert.truthy(text:find("Mailworthy  |cffffffff[BH: Bank here]|r", 1, true), text)
        assert.truthy(text:find("Bank it here: your Blacksmithing needs it (until skill 200, you're at 60). It waits in your bank, "
            .. "not your bags, until you craft.", 1, true), text)
        assert.is_nil(text:find("Stays in your bags", 1, true), text)
        text = hover(WowStub.link(1529, "Jade"), 1529)
        assert.truthy(text:find("Bank it here: your Blacksmithing needs it (until skill 290, you're at 60).", 1, true), text)
        assert.equal("", hover(WowStub.link(6948, "Hearthstone"), 6948), "soulbound: the game already says so")
        local s = ns.BankAlt.Summary(ns.BankAlt.Refresh())
        assert.same({ stacks = 0, items = 0, gain = 0 }, s.b, "the summary is what to sell: not these")
        assert.truthy(ns.BankAlt.LegendText():find("BH|r bank here", 1, true), ns.BankAlt.LegendText())
        assert.is_nil(ns.BankAlt.LegendText():find("BA|r", 1, true), "the legend lists only the tags shown")
    end)

    it("tooltip lines are pure: where the window mails it, or why it stays", function()
        local other = ns.BankAlt.OtherLine
        assert.same({ "Mail", "Goes to Bob Surname at the mailbox: Enchanting materials binding." },
            { other({ result = { action = "mail", route = "friend", to = "Bob Surname", what = "Enchanting materials" } }) })
        assert.same({ "Mail", "Goes to your bank alt at the mailbox: common item (no price data)." },
            { other({ result = { action = "mail", route = "common", reason = "common item (no price data)" } }) })
        assert.same({ "Keep", "Stays in your bags: AH auction +5s: bank alt skipped." },
            { other({ result = { action = "keep", route = "ah", gain = 500, held = "bank alt skipped" } }) })
        assert.same({ "Keep", "Stays in your bags: no auction price yet." },
            { other({ result = { action = "keep", kind = "noPrice", reason = "no price" } }) })
        -- The screenshot's Plans: Iridescent Hammer said "[Keep] Stays in your bags: no auction price yet." (operator,
        -- 2026-11-08: "going to the bank alt on no data is better than holding on the main")
        assert.same({ "Mail", "Goes to your bank alt at the mailbox: no auction price yet." },
            { other({ result = { action = "mail", route = "noprice", reason = "no auction price yet" } }) })
        assert.same({ "Keep", "Stays in your bags: the price lookup failed." },
            { other({ result = { action = "keep", kind = "priceFailed", reason = "no price", failed = true } }) })
        for kind, def in pairs(ns.Valuation.KINDS) do
            if def.quiet then assert.is_nil(other({ result = ns.Valuation.Keep(kind, {}, "x") }), kind) end
        end
        assert.is_nil(other(nil))
        -- No bank alt: nothing goes to one, so the tooltip never says it does (Codex review).
        assert.same({ "Keep", "Stays in your bags: no bank alt (common item (no price data))." },
            { other({ result = { action = "mail", route = "common", reason = "common item (no price data)" } }, true) })
        -- On the bank alt itself (or skipped): never "goes to your bank alt" (Codex review, 2026-11-08).
        assert.same({ "Keep", "Stays in your bags: this is your bank alt (no auction price yet)." },
            { other({ result = { action = "mail", route = "noprice", reason = "no auction price yet" } }, "this is your bank alt") })
    end)

    it("without Auctionator: no tags, only why it was mailed", function()
        _G.Auctionator = nil
        MailworthyDB.mailed = { [2589] = { route = "common", at = WowStub.state.serverTime, from = "Tilda Quickfoot" } }
        ns.BankAlt.Redraw()
        assert.is_nil(tagOf(combined.Items[2]))
        local text = hover(WowStub.link(2589, "Linen Cloth"), 2589)
        assert.truthy(text:find("Mailed for: Common item, ", 1, true), text)
        assert.is_nil(text:find("price today", 1, true))
    end)

    it("summary: stacks to list, items to disenchant, what's now better at a vendor", function()
        MailworthyDB.mailed = { [2589] = { route = "ah", at = WowStub.state.serverTime } }
        local s = ns.BankAlt.Summary(ns.BankAlt.Refresh())
        assert.same({ stacks = 1, items = 5, gain = 795 }, s.ah)
        assert.same({ stacks = 1, items = 1, gain = 950 }, s.de)
        assert.same({ stacks = 1, items = 20, vendor = 200, wasAuction = 1 }, s.v)
        MailworthyDB.mailed = { [2589] = { route = "bank", listRoute = "ah", at = WowStub.state.serverTime } }
        assert.equal(1, ns.BankAlt.Summary(ns.BankAlt.Refresh()).v.wasAuction, "banked for the auction house counts too")
        ns.HandleSlash("summary")
        assert.is_true(MailworthySummaryFrame:IsShown())
    end)

    it("the Mailworthy button on the bank alt opens the window, its Summary the summary; the controller drives it", function()
        -- operator, 2026-11-08: "mailworthy bank alt view should still allow mail automation"
        MailFrame:Show()
        SendMailFrame:Show()
        _G.MailworthyMailButton:Click()
        assert.is_true(ns.MailWindow.Frame():IsShown())
        assert.is_false(MailworthySummaryFrame:IsShown())
        assert.truthy(ns.MailWindow.Texts().to[1]:find("This is your bank alt", 1, true))
        assert.is_true(_G.MailworthyMailSummary:IsShown())
        assert.is_false(_G.MailworthyMailSkipBankAlt:IsShown(), "no Skip once on the bank alt itself")
        for _, item in ipairs(ns.MailWindow.Result().mail) do
            assert.truthy(item.result.to, "nothing goes to the bank alt from the bank alt")
        end
        _G.MailworthyMailSummary:Click()
        assert.is_true(MailworthySummaryFrame:IsShown())
        ns.MailWindow.Frame():Hide()
        WowStub.state.gamepadUI = true
        WowStub.state.activeFrame = nil
        MailworthyPadWatcher.scripts.OnUpdate(MailworthyPadWatcher, 0.2)
        assert.equal("CLICK MailworthyPadCircle:LeftButton", WowStub.state.bindings.PAD2)
        _G.MailworthyPadCircle:Click()
        assert.is_false(MailworthySummaryFrame:IsShown())
    end)

    it("bankAltMail off: the Mailworthy button on the bank alt opens only the summary, as before", function()
        ns.HandleSlash("feature bankAltMail off")
        MailFrame:Show()
        SendMailFrame:Show()
        _G.MailworthyMailButton:Click()
        assert.is_true(MailworthySummaryFrame:IsShown())
        assert.is_false(ns.MailWindow.Frame():IsShown())
    end)

    it("switches: no tags and no tooltip hook when off", function()
        local ns2 = loadAddon() -- a fresh client: new bags and bag frames
        ns2.Valuation.DEFAULTS.minGain = 500
        WowStub.setBag(0, 1, WowStub.item(2770, "Copper Ore", { count = 5, sell = 5 }))
        local button = WowStub.itemButton(0, 1)
        ContainerFrameCombinedBags.Items = { button }
        ns2.HandleSlash("feature bankAltTags off")
        ns2.HandleSlash("feature tooltipLines off")
        postCalls = {}
        ns2.Fire("PLAYER_LOGIN")
        ns2.Config.SetBankAlt("Rettana Quilwrit")
        ns2.BankAlt.Redraw()
        ContainerFrameCombinedBags:UpdateItems()
        assert.is_nil(tagOf(button))
        -- The only item-tooltip hook left is the lock symbol's (its own switch, slotBorder: border_spec),
        -- and it adds nothing for an unlocked item.
        if postCalls[0] then assert.equal("", hover(WowStub.link(2770, "Copper Ore"), 2770)) end
        ns = ns2 -- after_each reads this one's log
    end)
end)

describe("vendor tags on a main after sending", function()
    local ns, combined, prices

    local function tagOf(button)
        for _, f in ipairs(button.fontStrings) do
            if f:IsShown() then return f.text end
        end
        return nil
    end

    before_each(function()
        ns = loadAddon()
        ns.Valuation.DEFAULTS.minGain = 500 -- these fixtures were built on the old 5s default (1s since 2026-11-07)
        prices = {}
        _G.Auctionator = { API = { v1 = {
            GetAuctionPriceByItemLink = function(_, l) return prices[l] end,
            GetAuctionAgeByItemLink = function() return 0 end,
        } } }
        WowStub.setBag(0, 1, WowStub.item(2770, "Copper Ore", { count = 5, sell = 5 }))
        prices[WowStub.link(2770, "Copper Ore")] = 174
        WowStub.setBag(0, 2, WowStub.item(2589, "Linen Cloth", { count = 20, sell = 10 }))
        prices[WowStub.link(2589, "Linen Cloth")] = 40
        WowStub.setBag(0, 3, WowStub.item(4865, "Ruined Pelt", { quality = 0, count = 2, sell = 5 }))
        WowStub.setBag(0, 4, WowStub.item(6948, "Hearthstone", { bound = true, sell = 0 }))
        combined = ContainerFrameCombinedBags
        combined.Items = { WowStub.itemButton(0, 1), WowStub.itemButton(0, 2), WowStub.itemButton(0, 3),
            WowStub.itemButton(0, 4) }
        ns.Fire("PLAYER_LOGIN")
        ns.Config.SetBankAlt("Roknua Themicrulah") -- this character is a main
        MailFrame:Show()
        SendMailFrame:Show()
    end)

    after_each(function() _G.Auctionator = nil end)

    local function send()
        _G.MailworthyMailButton:Click()
        _G.MailworthyMailSend:Click()
        WowStub.runTimers()
        ns.Fire("MAIL_SEND_SUCCESS")
        WowStub.runTimers()
        combined:UpdateItems()
    end

    it("no tags before sending", function()
        combined:UpdateItems()
        for _, b in ipairs(combined.Items) do assert.is_nil(tagOf(b)) end
    end)

    -- Operator, 2026-11-13: "not just V tags, but all tags", and they survive a /reload.
    it("after Send: every tag, V on what a vendor pays more for, grey junk included", function()
        send()
        assert.equal(1, #WowStub.state.sent, "the Copper Ore went")
        assert.is_nil(tagOf(combined.Items[1]), "its slot is empty now")
        assert.equal("V", tagOf(combined.Items[2]), "Linen Cloth: the window kept it for the vendor")
        assert.equal("V", tagOf(combined.Items[3]), "grey junk: no auction price, a vendor buys it")
        assert.is_nil(tagOf(combined.Items[4]), "soulbound: nothing to say")
        -- Vendor trash (operator, 2026-11-20): an auction price, however good, doesn't make it AH.
        prices[WowStub.link(4865, "Ruined Pelt")] = 9000
        ns.BankAlt.Redraw()
        combined:UpdateItems()
        assert.equal("V", tagOf(combined.Items[3]), "grey junk the auction house lists at 90s: still V")
        assert.equal("sent", ns.BankAlt.Mode())
        assert.is_true(MailworthyCharDB.tagsAfterSend, "saved for this character")
    end)

    -- Operator, 2026-11-14: "Soulbound items weren't being tagged as vendor".
    it("after Send: soulbound gear a vendor buys shows V; the Hearthstone still shows nothing", function()
        WowStub.setBag(0, 5, WowStub.item(6125, "Brawler's Pants", { bound = true, quality = 2, sell = 300, class = 4 }))
        combined.Items[5] = WowStub.itemButton(0, 5)
        send()
        assert.equal("V", tagOf(combined.Items[5]))
        assert.is_nil(tagOf(combined.Items[4]))
        -- Since 2026-12-10 (operator, pick 5C: "if its marked as V it should appear") the vendor window lists
        -- it, under its own heading; before, only once vendor-pinned.
        local apart = ns.Vendor.Items().soulbound
        assert.equal(1, #apart)
        assert.equal(6125, apart[1].itemID)
    end)

    it("the tags after a send survive a /reload", function()
        send()
        local saved = { db = MailworthyDB, charDB = MailworthyCharDB }
        ns = loadAddon(saved)
        ns.Fire("PLAYER_LOGIN")
        assert.equal("sent", ns.BankAlt.Mode())
    end)

    it("uses the window's settings (postage included), so the tags match what it showed", function()
        send()
        local linen = ns.BankAlt.Refresh().keep[1]
        for _, item in ipairs(ns.BankAlt.Refresh().keep) do if item.itemID == 2589 then linen = item end end
        assert.equal(30, linen.result.postage)
    end)

    it("locking an item after the send removes its V at once; unlocking brings it back", function()
        send()
        assert.equal("V", tagOf(combined.Items[2]))
        ns.Locks.ToggleItem(2589, "[Linen Cloth]", "Alt+click") -- "wait, I want to keep that"
        assert.is_nil(tagOf(combined.Items[2]), "no bag update needed")
        ns.Locks.ToggleItem(2589, "[Linen Cloth]", "Alt+click")
        assert.equal("V", tagOf(combined.Items[2]))
        WowStub.state.navButton = WowStub.itemButton(0, 3)
        ns.Locks.ToggleSelectedBagSlot() -- L3 on the grey junk
        assert.is_nil(tagOf(combined.Items[3]))
    end)

    it("a send that fails turns nothing on", function()
        _G.MailworthyMailButton:Click()
        _G.MailworthyMailSend:Click()
        WowStub.runTimers()
        ns.Fire("MAIL_FAILED")
        combined:UpdateItems()
        assert.is_nil(tagOf(combined.Items[2]))
        assert.is_nil(ns.BankAlt.Mode())
    end)

    it("while the Mailworthy window is open, the tooltip says what the window does with the item", function()
        -- operator, 2026-11-08: Sharp Claw hovered at the mailbox, before sending, said nothing.
        local postCall, lines, displayed = nil, {}, nil
        _G.Enum = { TooltipDataType = { Item = 0 } }
        _G.TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) postCall = fn end }
        _G.TooltipUtil = { GetDisplayedItem = function() return "name", displayed end }
        ns.BankAlt.InstallTooltip()
        rawset(GameTooltip, "AddLine", function(_, text) table.insert(lines, text) end)
        local function hover(id, name)
            lines, displayed = {}, WowStub.link(id, name)
            postCall(GameTooltip, { id = id })
            return table.concat(lines, "\n")
        end
        assert.equal("", hover(2770, "Copper Ore"), "window closed, no tags here: nothing")
        _G.MailworthyMailButton:Click()
        MailworthyDB.mailed = { [2770] = { route = "ah", at = WowStub.state.serverTime, from = "Tilda Quickfoot" } }
        local text = hover(2770, "Copper Ore")
        assert.truthy(text:find("[AH: Auction]", 1, true), text)
        assert.is_nil(text:find("Mailed for", 1, true), "'Mailed for' is the bank alt's line")
        assert.truthy(hover(2589, "Linen Cloth"):find("[V: Vendor]", 1, true))
        rawset(GameTooltip, "AddLine", nil)
        _G.Enum, _G.TooltipDataProcessor, _G.TooltipUtil = nil, nil, nil
    end)

    it("the tooltip says to vendor it, without 'Mailed for' (that's for the bank alt)", function()
        local postCall, lines = nil, {}
        _G.Enum = { TooltipDataType = { Item = 0 } }
        _G.TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) postCall = fn end }
        _G.TooltipUtil = { GetDisplayedItem = function() return "name", WowStub.link(2589, "Linen Cloth") end }
        ns.BankAlt.InstallTooltip()
        rawset(GameTooltip, "AddLine", function(_, text) table.insert(lines, text) end)
        send()
        MailworthyDB.mailed[2589] = { route = "ah", at = WowStub.state.serverTime, from = "Rettana Quilwrit" }
        postCall(GameTooltip, { id = 2589 })
        local text = table.concat(lines, "\n")
        assert.truthy(text:find("[V: Vendor]", 1, true), text)
        assert.is_nil(text:find("Mailed for", 1, true))
        rawset(GameTooltip, "AddLine", nil)
        _G.Enum, _G.TooltipDataProcessor, _G.TooltipUtil = nil, nil, nil
    end)
end)

-- A bank alt on a second WoW account: its SavedVariables never saw the main's
-- pick or a single send, so it declares itself the bank alt in the settings window
-- and MailworthyDB.mailed is nil there.
describe("bank alt on a second account (never sent, no pick from a main)", function()
    local ns, combined, prices, postCalls, tooltipLines, displayed

    local function tagOf(button)
        for _, f in ipairs(button.fontStrings) do
            if f:IsShown() then return f.text end
        end
        return nil
    end

    local function hover(link, itemID)
        tooltipLines, displayed = {}, link
        postCalls[0](GameTooltip, { id = itemID })
        return table.concat(tooltipLines, "\n")
    end

    before_each(function()
        ns = loadAddon()
        ns.Valuation.DEFAULTS.minGain = 500 -- these fixtures were built on the old 5s default (1s since 2026-11-07)
        prices, postCalls, tooltipLines = {}, {}, {}
        _G.Auctionator = { API = { v1 = {
            GetAuctionPriceByItemLink = function(_, l) return prices[l] and prices[l].ah end,
            GetAuctionAgeByItemLink = function() return 0 end,
            IsAuctionDataExactByItemLink = function() return true end,
        } } }
        _G.Enum = { TooltipDataType = { Item = 0 } }
        _G.TooltipDataProcessor = { AddTooltipPostCall = function(t, fn) postCalls[t] = fn end }
        _G.TooltipUtil = { GetDisplayedItem = function() return "name", displayed end }
        rawset(GameTooltip, "AddLine", function(_, text) table.insert(tooltipLines, text) end)
        WowStub.setBag(0, 1, WowStub.item(2770, "Copper Ore", { count = 5, sell = 5 }))
        prices[WowStub.link(2770, "Copper Ore")] = { ah = 174 }
        WowStub.setBag(0, 2, WowStub.item(2589, "Linen Cloth", { count = 20, sell = 10 }))
        prices[WowStub.link(2589, "Linen Cloth")] = { ah = 38 }
        combined = ContainerFrameCombinedBags
        combined.Items = { WowStub.itemButton(0, 1), WowStub.itemButton(0, 2) }
        ns.Fire("PLAYER_LOGIN")
        assert.is_nil(MailworthyDB.mailed, "nothing was ever sent from this account")
        assert.equal(0, #ns.Characters.Mailable(), "the main is on the other account: unknown here")
    end)

    after_each(function()
        _G.Auctionator, _G.Enum, _G.TooltipDataProcessor, _G.TooltipUtil = nil, nil, nil, nil
        rawset(GameTooltip, "AddLine", nil)
        for _, line in ipairs(ns.Log.Lines()) do assert.is_nil(line:find("error", 1, true), line) end
    end)

    it("is not the bank alt until it says so; then the tags come on without 'tags everywhere'", function()
        combined:UpdateItems()
        assert.is_false(ns.BankAlt.IsBankAlt())
        -- No bank alt on this realm and faction: this character sells its own, so its tags show
        -- (the bank alt is optional, operator 2026-11-08).
        assert.equal("self", ns.BankAlt.Mode())
        assert.equal("AH", tagOf(combined.Items[1]))
        ns.SettingsUI.Show()
        _G.MailworthySettingsHere:Click()
        assert.is_true(ns.BankAlt.IsBankAlt())
        assert.equal("bankalt", ns.BankAlt.Mode())
        assert.is_false(ns.Config.Flag("tagsEverywhere"))
        combined:UpdateItems()
        assert.equal("AH", tagOf(combined.Items[1]))
        assert.equal("V", tagOf(combined.Items[2]))
    end)

    it("tooltips and the summary work with no mailed-for history at all", function()
        ns.SettingsUI.Show()
        _G.MailworthySettingsHere:Click()
        local text = hover(WowStub.link(2770, "Copper Ore"), 2770)
        assert.truthy(text:find("Mailworthy  |cffffffff[AH: Auction]|r", 1, true), text)
        assert.truthy(text:find("7s 95c more than a vendor.", 1, true), text)
        assert.is_nil(text:find("Mailed for", 1, true), "no record: no such line")
        assert.is_nil(MailworthyDB.mailed, "hovering writes nothing")
        local s = ns.BankAlt.Summary(ns.BankAlt.Refresh())
        assert.same({ stacks = 1, items = 5, gain = 795 }, s.ah)
        assert.same({ stacks = 1, items = 20, vendor = 200, wasAuction = 0 }, s.v)
        ns.HandleSlash("summary")
        assert.is_true(MailworthySummaryFrame:IsShown())
    end)

    it("a damaged or partial mailed record never errors", function()
        ns.SettingsUI.Show()
        _G.MailworthySettingsHere:Click()
        MailworthyDB.mailed = { [2770] = true, [2589] = {} }
        local text = hover(WowStub.link(2770, "Copper Ore"), 2770)
        assert.is_nil(text:find("Mailed for", 1, true), text)
        text = hover(WowStub.link(2589, "Linen Cloth"), 2589)
        assert.truthy(text:find("Mailed for: nil, ", 1, true), text)
        assert.equal(0, ns.BankAlt.Summary(ns.BankAlt.Refresh()).v.wasAuction)
    end)

    it("at a mailbox the Mailworthy button opens the window, its share stays, and sending to itself is refused", function()
        ns.SettingsUI.Show()
        _G.MailworthySettingsHere:Click()
        MailworthySettingsFrame:Hide()
        MailFrame:Show()
        SendMailFrame:Show()
        _G.MailworthyMailButton:Click()
        assert.is_true(ns.MailWindow.Frame():IsShown())
        assert.equal(0, #ns.MailWindow.Result().mail, "no binding, no returns: nothing to mail")
        assert.equal("this is your bank alt", ns.MailWindow.Result().keep[1].result.held)
        assert.equal("this character is the bank alt", ns.Mailer.Blocker(ns.Config.BankAlt(), { {} }))
        ns.MailWindow.Show("send")
        ns.MailWindow.Send()
        assert.equal(0, #WowStub.state.sent, "nothing sent")
    end)
end)
