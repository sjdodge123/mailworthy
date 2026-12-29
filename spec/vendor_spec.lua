-- Selling the V items at a vendor (Vendor.lua): the vendor dock beside the merchant (operator, 2026-12-02:
-- "similar to the bank dock i want a vendor dock that has a vendor all button"; picks 1A, 2A, 3A on
-- media/vendor-dock-prototype.html) lists what the bag tags call V, and Vendor all sells exactly that list
-- after re-reading each slot, asking once when the run would push stacks out of the Buyback tab (12).
-- Nothing else is ever sold: no hard keep, nothing the auction house or disenchanting pays more for,
-- nothing without a V verdict, nothing kept.
local loadAddon = require("spec.support.load_addon")

local BANK_ALT = "Roknua Themicrulah"

describe("selling V items at a vendor", function()
    local ns, prices

    local function put(bag, slot, it, price)
        WowStub.setBag(bag, slot, it)
        if price then prices[it.hyperlink] = price end
    end

    local function soldIDs()
        local ids = {}
        for _, s in ipairs(WowStub.state.sold or {}) do ids[#ids + 1] = s.itemID end
        table.sort(ids)
        return ids
    end

    local function merchant()
        MerchantFrame:Show()
        ns.Fire("MERCHANT_SHOW")
    end

    --- A soulbound green a vendor pays 3s for, in bag 0 slot 5.
    local function pants()
        put(0, 5, WowStub.item(6125, "Brawler's Pants", { bound = true, quality = 2, sell = 300, class = 4 }))
    end

    before_each(function()
        ns = loadAddon()
        ns.Fire("PLAYER_LOGIN")
        ns.Config.SetBankAlt(BANK_ALT)
        prices = {}
        local item = WowStub.item
        put(0, 1, item(6948, "Hearthstone", { bound = true, sell = 0, class = 15 }))
        put(0, 2, item(2770, "Copper Ore", { count = 20, sell = 5, class = 7, subclass = 7 }), 174)      -- AH
        put(0, 3, item(2589, "Linen Cloth", { count = 20, sell = 13, class = 7, subclass = 5 }), 14)      -- V
        put(0, 4, item(4865, "Ruined Pelt", { quality = 0, sell = 12, class = 15 }))                      -- V (junk)
        -- (0, 5): free. A soulbound item a vendor buys is put there by the specs about it (`pants`): since
        -- 2026-12-10 it is listed and Vendor all asks before a run with one, which the rest don't test.
        put(0, 6, item(5022, "Bundle of Letters", { quest = true, class = 12 }))                          -- quest
        put(0, 7, item(2775, "Silver Ore", { count = 5, sell = 75, class = 7, subclass = 7 }), 76)        -- V, but locked
        put(0, 8, item(2901, "Mining Pick", { sell = 16, class = 2, subclass = 14 }), 17)                 -- tool
        put(0, 9, item(858, "Lesser Healing Potion", { count = 5, sell = 5, class = 0 }))                 -- no price
        put(1, 1, item(2589, "Linen Cloth", { count = 7, sell = 13, class = 7, subclass = 5 }))           -- V: a second stack
        ns.Locks.ToggleItem(2775, WowStub.link(2775, "Silver Ore"), "spec")
        _G.Auctionator = { API = { v1 = {
            GetAuctionPriceByItemLink = function(_, l) return prices[l] end,
            GetAuctionAgeByItemLink = function() return 0 end,
        } } }
    end)
    after_each(function()
        _G.Auctionator = nil
        MerchantFrame:Hide()
        for _, line in ipairs(ns.Log.Lines()) do assert.is_nil(line:find("error", 1, true), line) end
    end)

    it("never lists what another player mailed this character: it may go back to them (2026-11-13)", function()
        ns.Fire("MAIL_SHOW")
        WowStub.state.inbox = { { sender = "Bob Surname", subject = "for you", daysLeft = 29.9,
            items = { { itemID = 2589, name = "Linen Cloth", count = 20 } } } }
        TakeInboxItem(1, 1)
        ns.Fire("MAIL_SUCCESS", 2589)
        WowStub.state.inbox = {}
        WowStub.runTimers(2)
        ns.Fire("MAIL_CLOSED")
        for _, s in ipairs(ns.Vendor.Stacks()) do assert.are_not.equal(2589, s.itemID, "Bob's Linen Cloth is listed") end
        merchant()
        if not ns.Vendor.Frame():IsShown() then ns.Vendor.Toggle("spec") end
        assert.truthy(ns.Vendor.Text():find("2 V stacks left off: another player mailed them to you", 1, true),
            ns.Vendor.Text())
    end)

    -- Operator, 2026-12-29: "i see items that are clearly marked for V for vendor but down show up in my vendor page": the
    -- bank alt's junk came from the player's own mains, and they counted as "another player".
    describe("what one of this account's own characters mailed here", function()
        local MAIN = "Rok Androl"
        local function mailed(from, id, name, count)
            ns.Fire("MAIL_SHOW")
            WowStub.state.inbox = { { sender = from, subject = "for you", daysLeft = 29.9,
                items = { { itemID = id, name = name, count = count } } } }
            TakeInboxItem(1, 1)
            ns.Fire("MAIL_SUCCESS", id)
            WowStub.state.inbox = {}
            WowStub.runTimers(2)
            ns.Fire("MAIL_CLOSED")
        end

        before_each(function()
            local _, realm, faction = ns.Characters.Current()
            MailworthyDB.characters[ns.Characters.Key(MAIN, realm, faction)] = { name = MAIN, realm = realm, faction = faction,
                class = "MAGE", level = 52 }
        end)

        it("is listed as its tag says, counted and sold", function()
            mailed(MAIN, 2589, "Linen Cloth", 27)
            assert.equal(MAIN, ns.Returns.Current()[2589][1].to, "the mail log has it")
            merchant()
            assert.is_true(ns.Vendor.Frame():IsShown())
            assert.equal("Mailworthy: sell V (3)", _G.MailworthyVendorButton:GetText())
            assert.is_nil(ns.Vendor.Text():find("left off", 1, true), ns.Vendor.Text())
            assert.same({}, ns.Vendor.OwedNames())
            _G.MailworthyVendorSell:Click()
            WowStub.runTimers()
            assert.same({ 2589, 2589, 4865 }, soldIDs())
        end)

        it("stays off the list while another player mailed some of the same item too, with that player's name", function()
            mailed("Bob Surname", 2589, "Linen Cloth", 7)
            mailed(MAIN, 2589, "Linen Cloth", 20)
            for _, s in ipairs(ns.Vendor.Stacks()) do assert.are_not.equal(2589, s.itemID) end
            assert.same({ [2589] = "Bob Surname" }, ns.Vendor.OwedNames())
        end)

        it("a character that is no longer this account's is another player", function()
            mailed(MAIN, 2589, "Linen Cloth", 27)
            local _, realm, faction = ns.Characters.Current()
            MailworthyDB.characters[ns.Characters.Key(MAIN, realm, faction)] = nil
            assert.same({ [2589] = MAIN }, ns.Vendor.OwedNames())
        end)

        -- Codex review, 2026-12-29: a bank alt's name can be typed by hand, and be somebody else's character.
        it("a name only set as the bank alt is another player: listed and sold only once it is this account's", function()
            ns.Config.SetBankAlt("Bob Surname")
            mailed("Bob Surname", 2589, "Linen Cloth", 27)
            for _, s in ipairs(ns.Vendor.Stacks()) do assert.are_not.equal(2589, s.itemID) end
            assert.same({ [2589] = "Bob Surname" }, ns.Vendor.OwedNames())
            local stack = { bag = 0, slot = 3, itemID = 2589, link = WowStub.link(2589, "Linen Cloth"), count = 20 }
            assert.same({ false, "another player mailed it to you" }, { ns.Vendor.StillThere(stack) })
        end)

        it("what is held for that character is still no V: it isn't listed", function()
            mailed(MAIN, 2589, "Linen Cloth", 27)
            ns.Config.SetBankAltHere()
            ns.Held.Claim(2589, MAIN, 27)
            ns.Bags.InputsChanged("spec", true)
            for _, s in ipairs(ns.Vendor.Stacks()) do assert.are_not.equal(2589, s.itemID, "held for " .. MAIN) end
        end)
    end)

    it("re-checks each slot right before it sells: a quest need, a different variant (Codex review)", function()
        local stack = { bag = 0, slot = 3, itemID = 2589, link = WowStub.link(2589, "Linen Cloth"), count = 20 }
        assert.is_true(ns.Vendor.StillThere(stack))
        local other = WowStub.item(2589, "Linen Cloth of the Bear", { count = 20, sell = 13, class = 7, subclass = 5 })
        WowStub.setBag(0, 3, other)
        local ok, why = ns.Vendor.StillThere(stack)
        assert.is_false(ok, "the same item ID, another item")
        assert.equal("a different item is there now", why)
        put(0, 3, WowStub.item(2589, "Linen Cloth", { count = 20, sell = 13, class = 7, subclass = 5 }), 14)
        WowStub.state.quests = { { title = "Bandages", objectives = { { text = "Linen Cloth: 0/20", type = "item" } } } }
        ns.Fire("QUEST_LOG_UPDATE")
        ok, why = ns.Vendor.StillThere(stack)
        assert.is_false(ok)
        assert.equal("a quest needs it", why)
    end)

    it("a bow equipped mid-sale keeps its vendor-pinned arrows: re-checked right before each sale (Codex review)", function()
        put(1, 2, WowStub.item(3030, "Razor Arrow", { count = 200, sell = 1, class = 6, subclass = 2 }))
        ns.Pins.Set(3030, WowStub.link(3030, "Razor Arrow"), ns.Pins.VENDOR, "spec")
        merchant()
        local listed = false
        for _, s in ipairs(ns.Vendor.Stacks()) do listed = listed or s.itemID == 3030 end
        assert.is_true(listed, "no bow yet: the pinned arrows are V")
        _G.MailworthyVendorSell:Click()
        WowStub.equipRanged(WowStub.item(2504, "Worn Shortbow", { class = 2, subclass = 2 }))
        WowStub.runTimers()
        for _, id in ipairs(soldIDs()) do assert.are_not.equal(3030, id, "sold the bow's arrows") end
        assert.truthy(WowStub.printed[#WowStub.printed]:find("Skipped 1 that changed", 1, true), WowStub.printed[#WowStub.printed])
    end)

    it("what another player mailed stays off the list with Return to sender switched off too (Codex review)", function()
        ns.Fire("MAIL_SHOW")
        WowStub.state.inbox = { { sender = "Bob Surname", subject = "for you", daysLeft = 29.9,
            items = { { itemID = 2589, name = "Linen Cloth", count = 20 } } } }
        TakeInboxItem(1, 1)
        ns.Fire("MAIL_SUCCESS", 2589)
        WowStub.state.inbox = {}
        WowStub.runTimers(2)
        ns.Fire("MAIL_CLOSED")
        MailworthyDB.features.returnToSender = false
        for _, s in ipairs(ns.Vendor.Stacks()) do assert.are_not.equal(2589, s.itemID) end
    end)

    it("lists exactly the V stacks, in bag order, with what the vendor pays", function()
        local stacks = ns.Vendor.Stacks()
        local got = {}
        for i, s in ipairs(stacks) do got[i] = { s.bag, s.slot, s.itemID, s.count, s.price } end
        assert.same({ { 0, 3, 2589, 20, 260 }, { 0, 4, 4865, 1, 12 }, { 1, 1, 2589, 7, 91 } }, got)
    end)

    it("the dock opens beside the merchant with V items; the button counts them and toggles it; nothing is sold yet", function()
        merchant()
        assert.is_true(ns.Vendor.Frame():IsShown(), "opened by the merchant (pick 1A)")
        assert.equal("Mailworthy: sell V (3)", _G.MailworthyVendorButton:GetText())
        assert.equal("Vendor all (3) for 3s 63c", _G.MailworthyVendorSell:GetText())
        assert.truthy(ns.Vendor.Text():find("The vendor pays 3s 63c for 3 stacks.", 1, true), ns.Vendor.Text())
        local names = {}
        for _, item in ipairs(ns.Vendor.Listed().sell) do names[#names + 1] = item.itemID end
        assert.same({ 2589, 4865 }, names, "by name: Linen Cloth (two stacks), Ruined Pelt")
        assert.truthy(ns.Vendor.RowFor(2589), "a row per item")
        assert.truthy(ns.Vendor.RowFor(2589, "sell"), "with its Sell button")
        _G.MailworthyVendorButton:Click()
        assert.is_false(ns.Vendor.Frame():IsShown(), "the button closes it")
        _G.MailworthyVendorButton:Click()
        assert.is_true(ns.Vendor.Frame():IsShown(), "and opens it")
        WowStub.runTimers()
        assert.same({}, soldIDs())
    end)

    -- operator, 2026-12-03: "make the vendor and bank sell windows optional parts of the setup page, on by
    -- default"; off = "Doesn't open by itself".
    it("switched off in Quick setup: the merchant opens without the window, the button still counts and opens it", function()
        assert.is_true(ns.Config.Opens("vendor"), "on by default")
        ns.SetupUI.Show()
        ns.SetupUI.SetStep("controls")
        _G.MailworthySetupVendor:Click()
        assert.is_false(ns.Config.Opens("vendor"))
        ns.SetupUI.Frame():Hide()
        merchant()
        WowStub.runTimers()
        assert.is_false(ns.Vendor.Frame():IsShown(), "it doesn't open by itself, at the event or once the window is up")
        assert.equal("Mailworthy: sell V (3)", _G.MailworthyVendorButton:GetText())
        assert.truthy(ns.Report.Build():find("opens by itself off (Quick setup)", 1, true))
        _G.MailworthyVendorButton:Click()
        assert.is_true(ns.Vendor.Frame():IsShown(), "a press opens it")
        assert.equal("Vendor all (3) for 3s 63c", _G.MailworthyVendorSell:GetText())
        MerchantFrame:Hide()
        ns.Fire("MERCHANT_CLOSED")
        -- the merchant window coming up after the event (the path that waits for it): still closed
        ns.Fire("MERCHANT_SHOW")
        MerchantFrame:Show()
        WowStub.runTimers()
        assert.is_false(ns.Vendor.Frame():IsShown())
        MerchantFrame:Hide()
        ns.Fire("MERCHANT_CLOSED")
        -- switched back on: it opens with the merchant again
        ns.Config.SetOpens("vendor", true)
        merchant()
        assert.is_true(ns.Vendor.Frame():IsShown())
        assert.same({}, soldIDs(), "none of it sells anything")
    end)

    -- Codex review, 2026-12-03: the event came before the merchant window, the dock waited for it, and a
    -- switch turned off in that moment was not looked at again.
    it("switched off while the window waits for the merchant window to come up: it doesn't open after all", function()
        ns.Fire("MERCHANT_SHOW") -- the event first; no merchant window yet
        assert.is_false(ns.Vendor.Frame():IsShown(), "waiting")
        ns.Config.SetOpens("vendor", false)
        MerchantFrame:Show()
        WowStub.runTimers()
        assert.is_false(ns.Vendor.Frame():IsShown())
        _G.MailworthyVendorButton:Click()
        assert.is_true(ns.Vendor.Frame():IsShown(), "a press still opens it")
    end)

    -- Operator, 2026-12-10: "sometimes when i visit a vendor the vendor popup doesnt come up". Every merchant
    -- opening leaves one line saying what there was to sell and what the dock did (the log, /mw report).
    describe("why it opened by itself, or didn't", function()
        local function visit() return ns.Vendor.LastVisit() end
        local function logged(text)
            for _, line in ipairs(ns.Log.Lines()) do
                if line:find(text, 1, true) then return true end
            end
            return false
        end

        it("OpenDecision: each condition that holds it has its words, in the order they are checked", function()
            local V = ns.Vendor
            local all = { feature = true, opens = true, shown = false, sell = 2, host = true }
            local function with(o)
                local s = {}
                for k, v in pairs(all) do s[k] = v end
                for k, v in pairs(o) do s[k] = v end
                return V.OpenDecision(s)
            end
            assert.same({ true, "opened" }, { with({}) })
            assert.same({ true, "waiting for the merchant window" }, { with({ host = false }) })
            assert.same({ false, "nothing to sell" }, { with({ sell = 0 }) })
            assert.same({ false, "it was open already" }, { with({ shown = true, sell = 0 }) })
            assert.same({ false, "\"Open at a merchant\" is off (Quick setup)" }, { with({ opens = false, shown = true }) })
            assert.same({ false, "switched off (/mw feature vendorDock on)" }, { with({ feature = false, opens = false }) })
        end)

        it("VisitText: what the bags held, then what it did", function()
            local V = ns.Vendor
            local two, one = { slots = { 1, 2 } }, { slots = { 1 } }
            assert.equal("3 stacks to sell: opened", V.VisitText({ sell = { two, one }, unlisted = {}, notLoaded = 0 }, "opened"))
            assert.equal("1 stack to sell: opened", V.VisitText({ sell = { one } }, "opened"))
            assert.equal("0 stacks to sell, 2 tagged V not listed, 1 not loaded yet: nothing to sell",
                V.VisitText({ sell = {}, unlisted = { 1, 2 }, notLoaded = 1 }, "nothing to sell"))
        end)

        it("a visit that opens it, one with nothing to sell, and one with only a soulbound V: each says so", function()
            assert.is_nil(visit())
            assert.truthy(ns.Report.Build():find("last merchant visit: none this session", 1, true))
            merchant()
            assert.is_true(ns.Vendor.Frame():IsShown())
            assert.equal("3 stacks to sell: opened", visit())
            assert.is_true(logged("[vendor] merchant visit 1: 3 stacks to sell: opened"))
            MerchantFrame:Hide()
            ns.Fire("MERCHANT_CLOSED")
            ns.Locks.ToggleItem(2589, WowStub.link(2589, "Linen Cloth"), "spec")
            ns.Locks.ToggleItem(4865, WowStub.link(4865, "Ruined Pelt"), "spec")
            merchant()
            assert.is_false(ns.Vendor.Frame():IsShown())
            assert.equal("0 stacks to sell: nothing to sell", visit())
            assert.truthy(ns.Report.Build():find("last merchant visit: 0 stacks to sell: nothing to sell", 1, true))
            MerchantFrame:Hide()
            ns.Fire("MERCHANT_CLOSED")
            -- Since 2026-12-10 (pick 5C) a soulbound item a vendor buys is listed: it opens for that one too.
            pants()
            merchant()
            assert.is_true(ns.Vendor.Frame():IsShown(), "the soulbound pants are tagged V, and listed")
            assert.equal("1 stack to sell (1 soulbound): opened", visit())
        end)

        it("switched off, left folded, and a merchant window that comes up late or not at all", function()
            ns.Config.SetOpens("vendor", false)
            merchant()
            assert.equal("3 stacks to sell: \"Open at a merchant\" is off (Quick setup)", visit())
            MerchantFrame:Hide()
            ns.Fire("MERCHANT_CLOSED")
            ns.Config.SetOpens("vendor", true)
            MailworthyDB.features.vendorDock = false
            merchant()
            assert.equal("3 stacks to sell: switched off (/mw feature vendorDock on)", visit())
            MerchantFrame:Hide()
            ns.Fire("MERCHANT_CLOSED")
            MailworthyDB.features.vendorDock = nil
            -- left folded: its bar comes up, and the line says so
            merchant()
            assert.is_true(ns.Widgets.Fold(ns.Vendor.Frame(), "spec"))
            MerchantFrame:Hide()
            ns.Fire("MERCHANT_CLOSED")
            merchant()
            assert.is_false(ns.Vendor.Frame():IsShown())
            assert.is_true(ns.Widgets.Folded(ns.Vendor.Frame()))
            assert.equal("3 stacks to sell: opened folded, as you left it", visit())
            ns.Widgets.Unfold(ns.Vendor.Frame(), "spec")
            MerchantFrame:Hide()
            ns.Fire("MERCHANT_CLOSED")
            -- the event before the window
            ns.Fire("MERCHANT_SHOW")
            assert.equal("3 stacks to sell: waiting for the merchant window", visit())
            MerchantFrame:Show()
            WowStub.runTimers(0)
            assert.equal("3 stacks to sell: opened once the merchant window was up", visit(),
                "the counts stay (Codex review, 2026-12-10)")
            MerchantFrame:Hide()
            ns.Fire("MERCHANT_CLOSED")
            -- no merchant window at all
            ns.Fire("MERCHANT_SHOW")
            WowStub.runTimers()
            assert.equal("3 stacks to sell: opened without a merchant window (none came up)", visit())
            MerchantFrame:Hide()
            ns.Fire("MERCHANT_CLOSED")
            -- switched off while it waited for the window
            ns.Fire("MERCHANT_SHOW")
            ns.Config.SetOpens("vendor", false)
            WowStub.runTimers(0)
            assert.equal("3 stacks to sell: \"Open at a merchant\" was switched off while it waited"
                .. " for the merchant window", visit())
        end)

        -- Codex review, 2026-12-10: the line said the bag scan didn't finish whatever threw.
        it("a scan that throws, and an opening that throws after the scan: the line says which", function()
            WowStub.expectErrors = true
            local items = ns.Vendor.Items
            ns.Vendor.Items = function() error("scan broke") end
            merchant()
            ns.Vendor.Items = items
            assert.equal("the bag scan didn't finish: see the log's error line", visit())
            assert.is_true(logged("MERCHANT_SHOW handler:"))
            MerchantFrame:Hide()
            ns.Fire("MERCHANT_CLOSED")
            local frame = ns.Vendor.Frame()
            local raise = frame.Raise
            frame.Raise = function() error("raise broke") end
            merchant()
            frame.Raise = raise
            assert.equal("3 stacks to sell: opening it didn't finish: see the log's error line", visit())
            assert.same({}, soldIDs())
            -- (both were on purpose: after_each reads the log for any other)
            for i = #MailworthyDB.log, 1, -1 do
                if MailworthyDB.log[i]:find("[error]", 1, true) then table.remove(MailworthyDB.log, i) end
            end
        end)

        it("an item whose data isn't loaded yet is counted: it may be a V once it is", function()
            local getInfo = GetItemInfo
            _G.GetItemInfo = function(link, ...)
                if tostring(link):find("Linen Cloth", 1, true) then return nil end
                return getInfo(link, ...)
            end
            merchant()
            _G.GetItemInfo = getInfo
            assert.equal("1 stack to sell, 1 not loaded yet: opened", visit())
        end)

        it("MERCHANT_CLOSED with the merchant window still up a frame later is said, and reopens nothing", function()
            merchant()
            assert.is_true(ns.Vendor.Frame():IsShown())
            ns.Fire("MERCHANT_CLOSED") -- the window stays: the game hides it from another event
            assert.is_false(ns.Vendor.Frame():IsShown(), "the dock closes with the event, as before")
            WowStub.runTimers(0)
            assert.equal("3 stacks to sell: opened; then MERCHANT_CLOSED came with the merchant window still up",
                visit())
            assert.is_true(logged("MERCHANT_CLOSED, and the merchant window is still up a frame later"))
            assert.is_false(ns.Vendor.AtMerchant(), "no merchant by the event: nothing may be sold")
            assert.is_false(ns.Vendor.Frame():IsShown())
            -- the usual closing (the window gone by the next frame) says nothing; nor does the event's second firing
            MerchantFrame:Hide()
            merchant()
            MerchantFrame:Hide()
            ns.Fire("MERCHANT_CLOSED")
            ns.Fire("MERCHANT_CLOSED")
            WowStub.runTimers(0)
            assert.equal("3 stacks to sell: opened", visit())
            assert.same({}, soldIDs())
        end)
    end)

    it("nothing tagged V: the merchant opens without the dock; /mw feature vendorDock off: only the button opens it", function()
        ns.Locks.ToggleItem(2589, WowStub.link(2589, "Linen Cloth"), "spec")
        ns.Locks.ToggleItem(4865, WowStub.link(4865, "Ruined Pelt"), "spec")
        merchant()
        assert.is_false(ns.Vendor.Frame():IsShown())
        assert.equal("Mailworthy: no V items", _G.MailworthyVendorButton:GetText())
        MerchantFrame:Hide()
        ns.Fire("MERCHANT_CLOSED")
        ns.Locks.ToggleItem(2589, WowStub.link(2589, "Linen Cloth"), "spec")
        MailworthyDB.features.vendorDock = false
        merchant()
        assert.is_false(ns.Vendor.Frame():IsShown(), "switched off: it doesn't open by itself")
        _G.MailworthyVendorButton:Click()
        assert.is_true(ns.Vendor.Frame():IsShown())
    end)

    it("Sell sells what was listed and nothing else: no hard keep, nothing worth more elsewhere", function()
        merchant()
        local listed = {}
        for _, s in ipairs(ns.Vendor.StacksOf(ns.Vendor.Listed().sell)) do listed[#listed + 1] = s.itemID end
        table.sort(listed)
        _G.MailworthyVendorSell:Click()
        WowStub.runTimers()
        assert.same(listed, soldIDs(), "sold exactly the list")
        assert.same({ 2589, 2589, 4865 }, soldIDs())
        for _, s in ipairs(WowStub.state.sold) do
            assert.is_false(s.bound, "sold a soulbound item")
            assert.is_false(s.quest, "sold a quest item")
            assert.is_false(ns.Locks.IsItemLocked(s.itemID), "sold a locked item")
        end
        for _, at in ipairs({ { 0, 1 }, { 0, 2 }, { 0, 6 }, { 0, 7 }, { 0, 8 }, { 0, 9 } }) do
            assert.truthy(WowStub.state.bags[at[1]][at[2]], "bag " .. at[1] .. " slot " .. at[2] .. " is still there")
        end
        assert.truthy(WowStub.printed[#WowStub.printed]:find("Sold 3 stacks for 3s 63c", 1, true))
        assert.is_false(ns.Vendor.Busy())
    end)

    -- Operator, 2026-11-20: grey items the merchant's own sell-trash button takes are V, never AH.
    it("vendor trash is on the list whatever the auction house lists it for", function()
        prices[WowStub.link(4865, "Ruined Pelt")] = 9000
        merchant()
        local listed = false
        for _, s in ipairs(ns.Vendor.Stacks()) do listed = listed or s.itemID == 4865 end
        assert.is_true(listed, "the priced grey pelt is a V stack")
    end)

    it("Vendor all sells every stack; past the Buyback tab's 12 it asks once first, then says what can't come back", function()
        WowStub.state.numSlots[2] = 16
        for i = 1, 15 do put(2, i, WowStub.item(5000 + i, "Junk " .. i, { quality = 0, sell = 10, class = 15 })) end
        merchant()
        assert.equal(18, #ns.Vendor.StacksOf(ns.Vendor.Listed().sell), "every stack, no page of 12")
        _G.MailworthyVendorSell:Click()
        WowStub.runTimers(1)
        assert.equal(0, #(WowStub.state.sold or {}), "the first press asks (pick 2A)")
        assert.equal("Sell 18? Buyback keeps the last 12", _G.MailworthyVendorSell:GetText())
        _G.MailworthyVendorSell:Click()
        WowStub.runTimers()
        assert.equal(18, #WowStub.state.sold)
        assert.truthy(ns.Vendor.StatusText():find("the first 6 can't be bought back", 1, true), ns.Vendor.StatusText())
    end)

    it("Vendor all within the Buyback tab sells on one press; a tab already holding some counts too", function()
        merchant()
        _G.MailworthyVendorSell:Click()
        WowStub.runTimers()
        assert.equal(3, #WowStub.state.sold, "3 stacks, an empty Buyback tab: no question")
        assert.truthy(ns.Vendor.StatusText():find("Buyback tab has them", 1, true))
        put(0, 4, WowStub.item(4865, "Ruined Pelt", { quality = 0, sell = 12, class = 15 }))
        _G.GetNumBuybackItems = function() return 12 end
        ns.Fire("BAG_UPDATE_DELAYED")
        _G.MailworthyVendorSell:Click()
        WowStub.runTimers(1)
        assert.equal(3, #WowStub.state.sold, "a full Buyback tab: it asks first")
        assert.equal("Sell 1? Buyback keeps the last 12", _G.MailworthyVendorSell:GetText())
        _G.GetNumBuybackItems = nil
    end)

    -- Operator, 2026-12-06: "Unify the UX on the bank, vendor and mail windows. On the mail window he can
    -- click a row to keep it. On the vendor window there is a Sell/Keep toggle instead"; pick "Press keeps,
    -- Sell button". Changed on purpose: before, Keep was a segment of a Sell | Keep switch (pick 3A) and a
    -- press on the row sold the item.
    it("a press on a row keeps its item: locked, off the list, never sold; a press under Kept puts it back", function()
        merchant()
        ns.Vendor.RowFor(2589):Click()
        assert.same({}, soldIDs(), "a press on a row sells nothing")
        assert.is_true(ns.Locks.IsItemLocked(2589), "keeping is a Mailworthy lock")
        local kept = ns.Vendor.Listed().kept
        assert.equal(1, #kept)
        assert.equal(2589, kept[1].itemID)
        assert.truthy(ns.Vendor.Text():find("Kept", 1, true))
        assert.is_nil(ns.Vendor.RowFor(2589, "sell"), "a kept row has no Sell button")
        assert.is_nil(_G.MailworthyVendorRow1Keep, "the Sell | Keep switch is gone")
        _G.MailworthyVendorSell:Click()
        WowStub.runTimers()
        assert.same({ 4865 }, soldIDs(), "the kept cloth stays")
        ns.Vendor.RowFor(2589):Click()
        assert.is_false(ns.Locks.IsItemLocked(2589))
        assert.equal(0, #ns.Vendor.Listed().kept)
        assert.equal(2589, ns.Vendor.Listed().sell[1].itemID)
        assert.truthy(ns.Vendor.RowFor(2589, "sell"), "back on the list, with its Sell button")
        -- a lock kept from the dock outlives the visit; the Kept list doesn't
        ns.Vendor.RowFor(2589):Click()
        MerchantFrame:Hide()
        ns.Fire("MERCHANT_CLOSED")
        merchant()
        assert.is_true(ns.Locks.IsItemLocked(2589))
        assert.equal(0, #ns.Vendor.Listed().kept)
    end)

    it("the window says what a press does: the row keeps, Sell sells one", function()
        merchant()
        local linen
        for _, item in ipairs(ns.Vendor.Listed().sell) do if item.itemID == 2589 then linen = item end end
        assert.truthy(ns.Vendor.RowTip(linen, "sell"):find("Press: keep it", 1, true))
        assert.truthy(ns.Vendor.RowTip(linen, "kept"):find("Press: unlock it and put it back on the list.", 1, true))
        assert.equal("kept: locked, it stays in your bags. Press it to put it back on the list.",
            ns.Vendor.WhyText(linen, "kept"))
    end)

    -- Operator, 2026-12-06: "Why are items showing as V (vendor) in his bags but not showing in the vendor
    -- window's list?" (the window said "Nothing in your bags is tagged V." beside two V tags).
    -- Rule changed on purpose (operator, 2026-12-10, pick 5C on media/route-override-prototype.html: "why does a
    -- soulbound V item not appear? if its marked as V it should appear no?"; "5C: listed apart"; "but i want
    -- them to still function off the same button"). Before: tagged V, named under the list as not listed, and
    -- sold only once vendor-pinned.
    describe("a soulbound item a vendor buys", function()
        before_each(pants)

        it("is listed under its own heading, counted by the button and the total", function()
            merchant()
            local listed = ns.Vendor.Listed()
            assert.equal(1, #listed.soulbound)
            assert.equal(6125, listed.soulbound[1].itemID)
            assert.equal(0, #listed.unlisted, "no longer named as not listed")
            for _, it in ipairs(listed.sell) do assert.are_not.equal(6125, it.itemID, "apart: not under To sell") end
            local text = ns.Vendor.Text()
            assert.truthy(text:find("Soulbound  |cffaaaaaaonly a vendor buys it; 1 stack|r", 1, true), text)
            assert.is_nil(text:find("not listed", 1, true), text)
            assert.truthy(text:find("The vendor pays 6s 63c for 4 stacks.", 1, true), text)
            assert.equal("Mailworthy: sell V (4)", _G.MailworthyVendorButton:GetText())
            assert.equal("Vendor all (4) for 6s 63c", _G.MailworthyVendorSell:GetText())
            assert.is_true(ns.Vendor.RowFor(6125):IsShown())
            assert.truthy(ns.Widgets.TipText(ns.Vendor.RowFor(6125)):find("soulbound: it can't be mailed, only a vendor buys it", 1, true))
            local report = table.concat(ns.Vendor.ReportLines(), "\n")
            assert.truthy(report:find("tagged V: 2 listed to sell, 1 soulbound listed apart, 0 not listed", 1, true), report)
            assert.same({}, soldIDs(), "listing sells nothing")
        end)

        it("Vendor all asks first, then sells it with the rest; within the Buyback tab too", function()
            merchant()
            _G.MailworthyVendorSell:Click()
            assert.equal("Sell 4 (1 soulbound)?", _G.MailworthyVendorSell:GetText(), "one press asks")
            WowStub.runTimers(0)
            assert.same({}, soldIDs(), "nothing sold on the first press")
            _G.MailworthyVendorSell:Click()
            WowStub.runTimers()
            assert.same({ 2589, 2589, 4865, 6125 }, soldIDs(), "the second press sells every listed stack")
            assert.truthy(WowStub.printed[#WowStub.printed]:find("Sold 4 stacks for 6s 63c", 1, true))
        end)

        it("past the Buyback tab the question says both", function()
            assert.equal("Sell 14 (1 soulbound)? Buyback keeps the last 12", ns.Vendor.ConfirmText(14, 1, 2))
            assert.equal("Sell 4 (1 soulbound)?", ns.Vendor.ConfirmText(4, 1, 0))
            assert.equal("Sell 13? Buyback keeps the last 12", ns.Vendor.ConfirmText(13, 0, 1))
            assert.equal("Sell 13? Buyback keeps the last 12", ns.Vendor.ConfirmText(13))
        end)

        it("its row's Sell sells just that one, with no question; a press on its row keeps it, out of Vendor all", function()
            merchant()
            ns.Vendor.RowFor(6125, "sell"):Click()
            WowStub.runTimers()
            assert.same({ 6125 }, soldIDs())
            WowStub.state.sold = {}
            pants()
            ns.Fire("BAG_UPDATE_DELAYED")
            ns.Vendor.RowFor(6125):Click()
            assert.is_true(ns.Locks.IsItemLocked(6125), "kept: a Mailworthy lock")
            assert.equal(0, #ns.Vendor.Listed().soulbound)
            assert.equal(6125, ns.Vendor.Listed().kept[1].itemID)
            _G.MailworthyVendorSell:Click()
            WowStub.runTimers()
            assert.same({ 2589, 2589, 4865 }, soldIDs(), "no soulbound item in the run: one press, and the pants stay")
            ns.Vendor.RowFor(6125):Click()
            assert.is_false(ns.Locks.IsItemLocked(6125))
            assert.equal(1, #ns.Vendor.Listed().soulbound, "put back: listed again")
        end)

        it("never one a quest needs or with no vendor price; a bank pin changes nothing; a vendor pin: under To sell", function()
            put(0, 10, WowStub.item(6948, "Hearthstone", { bound = true, sell = 0, class = 15 }))
            put(0, 11, WowStub.item(5022, "Bundle of Letters", { bound = true, quest = true, sell = 40, class = 12 }))
            ns.Pins.Set(6125, WowStub.link(6125, "Brawler's Pants"), ns.Pins.BANK, "spec")
            merchant()
            local listed = ns.Vendor.Listed()
            assert.equal(1, #listed.soulbound, "only the pants")
            assert.equal(6125, listed.soulbound[1].itemID)
            ns.Pins.Set(6125, WowStub.link(6125, "Brawler's Pants"), ns.Pins.VENDOR, "spec")
            ns.Vendor.Refresh()
            listed = ns.Vendor.Listed()
            assert.equal(0, #listed.soulbound)
            local found = false
            for _, it in ipairs(listed.sell) do found = found or it.itemID == 6125 end
            assert.is_true(found, "vendor-pinned: under To sell, as before")
            _G.MailworthyVendorSell:Click()
            WowStub.runTimers()
            assert.same({ 2589, 2589, 4865, 6125 }, soldIDs(), "a vendor pin is the player's own word: no question")
        end)

        -- Codex review, 2026-12-10: gear another player mailed, equipped and taken off again (soulbound now,
        -- still owed in the mail ledger) was listed and counted; only the sale's own re-check refused it.
        it("one another player mailed here is never listed or counted: it is named as left off", function()
            local owed = ns.Returns.Current
            ns.Returns.Current = function() return { [6125] = { { from = "Bob Surname", count = 1 } } } end
            merchant()
            local listed = ns.Vendor.Listed()
            assert.equal(0, #listed.soulbound)
            assert.equal(1, #listed.unlisted)
            assert.equal(ns.Vendor.OWED, listed.unlisted[1].why)
            assert.equal("Mailworthy: sell V (3)", _G.MailworthyVendorButton:GetText(), "not counted")
            assert.equal("Vendor all (3) for 3s 63c", _G.MailworthyVendorSell:GetText())
            assert.truthy(ns.Vendor.Text():find("1 V stack left off: another player mailed it to you", 1, true), ns.Vendor.Text())
            _G.MailworthyVendorSell:Click()
            WowStub.runTimers()
            assert.same({ 2589, 2589, 4865 }, soldIDs(), "one press (no soulbound item in the run), and the pants stay")
            ns.Returns.Current = owed
        end)

        it("nothing else to sell: the window lists it and doesn't say nothing is listed", function()
            ns.Locks.ToggleItem(2589, WowStub.link(2589, "Linen Cloth"), "spec")
            ns.Locks.ToggleItem(4865, WowStub.link(4865, "Ruined Pelt"), "spec")
            merchant()
            assert.is_true(ns.Vendor.Frame():IsShown(), "it opens for a soulbound V alone")
            local text = ns.Vendor.Text()
            assert.is_nil(text:find("Nothing listed to sell.", 1, true), text)
            assert.is_nil(text:find("Nothing in your bags is tagged V.", 1, true), text)
            assert.equal("Vendor all (1) for 3s", _G.MailworthyVendorSell:GetText())
        end)
    end)

    -- Codex review, 2026-12-06: a row press locked an item while the mailer was sending it.
    it("a row press changes nothing while a send runs", function()
        merchant()
        local busy = ns.Mailer.Busy
        ns.Mailer.Busy = function() return true end
        ns.Vendor.RowFor(2589):Click()
        assert.is_false(ns.Locks.IsItemLocked(2589), "no lock is set during a send")
        assert.equal(0, #ns.Vendor.Listed().kept)
        ns.Mailer.Busy = busy
        ns.Vendor.RowFor(2589):Click()
        assert.is_true(ns.Locks.IsItemLocked(2589))
    end)

    it("with nothing tagged V at all, the window still says so", function()
        for slot = 3, 5 do WowStub.setBag(0, slot, nil) end
        WowStub.setBag(1, 1, nil)
        merchant()
        ns.Vendor.Toggle("spec")
        assert.truthy(ns.Vendor.Text():find("Nothing in your bags is tagged V.", 1, true), ns.Vendor.Text())
    end)

    it("the unlisted line (pure): up to three names, then how many more; what was mailed here has its own line", function()
        local function u(name, why) return { item = { link = WowStub.link(1, name) }, why = why } end
        assert.is_nil(ns.Vendor.UnlistedText({}))
        assert.is_nil(ns.Vendor.UnlistedText({ u("Cloth", "owed") }))
        assert.equal("Tagged V, not listed: A (no vendor buys it), B (not known), C (not known), +1 more.",
            ns.Vendor.UnlistedText({ u("A", "noPrice"), u("B", "other"), u("C", "other"), u("D", "other") }))
        assert.equal("Tagged V, not listed: A (not known).", ns.Vendor.UnlistedText({ u("A", "other") }))
    end)

    it("Vendor all's second press sells what its question named; a list that changed takes the question back (Codex review)", function()
        WowStub.state.numSlots[2] = 16
        for i = 1, 10 do put(2, i, WowStub.item(5000 + i, "Junk " .. i, { quality = 0, sell = 10, class = 15 })) end
        merchant()
        _G.MailworthyVendorSell:Click()
        assert.equal("Sell 13? Buyback keeps the last 12", _G.MailworthyVendorSell:GetText())
        for i = 11, 16 do put(2, i, WowStub.item(5000 + i, "Junk " .. i, { quality = 0, sell = 10, class = 15 })) end
        ns.Fire("BAG_UPDATE_DELAYED")
        assert.is_false(ns.Widgets.Armed(_G.MailworthyVendorSell), "more to sell than it asked about: asked again")
        _G.MailworthyVendorSell:Click()
        assert.equal("Sell 19? Buyback keeps the last 12", _G.MailworthyVendorSell:GetText())
        _G.MailworthyVendorSell:Click()
        WowStub.runTimers()
        assert.equal(19, #WowStub.state.sold)
    end)

    it("an item kept here and unlocked elsewhere (Alt+click, L3) goes back on the list (Codex review)", function()
        merchant()
        ns.Vendor.RowFor(2589):Click()
        assert.equal(1, #ns.Vendor.Listed().kept)
        ns.Locks.ToggleItem(2589, WowStub.link(2589, "Linen Cloth"), "spec")
        assert.equal(0, #ns.Vendor.Listed().kept)
        assert.equal(2589, ns.Vendor.Listed().sell[1].itemID)
        ns.Locks.ToggleItem(2589, WowStub.link(2589, "Linen Cloth"), "spec")
        assert.equal(0, #ns.Vendor.Listed().kept, "locked elsewhere: off the list, not under Kept")
        assert.equal(4865, ns.Vendor.Listed().sell[1].itemID)
    end)

    it("a wide price takes its room from the name; past the name's least the dock gets wider (Codex review)", function()
        local price, extra = ns.Vendor.Columns(400, 60)
        assert.same({ 90, 0 }, { price, extra }, "a short price: the least column")
        price, extra = ns.Vendor.Columns(400, 150)
        assert.same({ 158, 22 }, { price, extra }, "a wide one: the column grows, and the dock with it")
        assert.same({ 90, 0 }, { ns.Vendor.Columns(400, nil) }, "not measured: the least")
    end)

    it("the Sell button at a row's right sells just that item", function()
        merchant()
        ns.Vendor.RowFor(4865, "sell"):Click()
        WowStub.runTimers()
        assert.same({ 4865 }, soldIDs())
        assert.is_false(ns.Locks.IsItemLocked(4865))
    end)

    it("re-reads each slot right before selling it: a slot that changed is skipped", function()
        merchant()
        WowStub.setBag(0, 4, WowStub.item(6515, "Spellbinder Robes", { quality = 2, sell = 300, class = 4 })) -- swapped in
        WowStub.state.bags[1][1].stackCount = 6 -- one cloth used
        _G.MailworthyVendorSell:Click()
        WowStub.runTimers()
        assert.same({ 2589 }, soldIDs(), "only the stack that is still what was listed")
        assert.truthy(WowStub.printed[#WowStub.printed]:find("Skipped 2 that changed", 1, true))
    end)

    it("stops when the merchant closes, and at combat", function()
        merchant()
        _G.MailworthyVendorSell:Click() -- the first stack goes at once
        MerchantFrame:Hide()
        ns.Fire("MERCHANT_CLOSED")
        WowStub.runTimers()
        assert.equal(1, #WowStub.state.sold)
        assert.truthy(WowStub.printed[#WowStub.printed]:find("Stopped: the merchant closed", 1, true))

        merchant()
        ns.Vendor.Toggle("spec")
        if not ns.Vendor.Frame():IsShown() then ns.Vendor.Toggle("spec") end
        WowStub.state.inCombat = true
        _G.MailworthyVendorSell:Click()
        WowStub.runTimers()
        assert.equal(1, #WowStub.state.sold, "nothing more in combat")
        WowStub.state.inCombat = false
    end)

    it("away from a merchant nothing is sold, by the window or by Sell itself", function()
        ns.HandleSlash("vendor")
        assert.is_true(ns.Vendor.Frame():IsShown())
        assert.equal("Open a merchant to sell", _G.MailworthyVendorSell:GetText())
        _G.MailworthyVendorSell:Click()
        ns.Vendor.Sell(ns.Vendor.Stacks())
        WowStub.runTimers()
        assert.same({}, soldIDs())
        assert.same({}, WowStub.state.used, "no item was used either")
    end)

    it("a lock takes an item off the list", function()
        merchant()
        ns.Locks.ToggleItem(2589, WowStub.link(2589, "Linen Cloth"), "spec")
        ns.Fire("BAG_UPDATE_DELAYED")
        _G.MailworthyVendorSell:Click()
        WowStub.runTimers()
        assert.same({ 4865 }, soldIDs())
    end)

    it("/mw feature vendorButton off: no button under the merchant window", function()
        local ns2 = loadAddon()
        MailworthyDB.features = { vendorButton = false }
        ns2.Fire("PLAYER_LOGIN")
        assert.is_nil(ns2.Vendor.Button())
    end)

    -- Tester, 2026-12-03: "mailworthy vendor menu needs to dock to the merchant window". The game shows
    -- MerchantFrame from PLAYER_INTERACTION_MANAGER_FRAME_SHOW (its interaction manager), not from
    -- MERCHANT_SHOW: the dock was placed once, at that event, and with the window not up yet it stayed in
    -- the middle of the screen. AGENTS "Windows and labels": anchored to the window it belongs to.
    describe("docked to the merchant window", function()
        -- The stub answers no sizes: give the screen, the merchant window and the dock the ones the placing reads.
        local function measured(widget, right, width, left)
            rawset(widget, "GetRight", function() return right end)
            rawset(widget, "GetWidth", function() return width end)
            rawset(widget, "GetEffectiveScale", function() return 1 end)
            rawset(widget, "GetLeft", left and function() return left end or nil)
        end
        local function side()
            local points = rawget(ns.Vendor.Frame(), "points") or {}
            if points.CENTER then return "center", points.CENTER end
            if points.TOPLEFT then return points.TOPLEFT[2] == MerchantFrame and "right" or "?", points.TOPLEFT end
            if not points.TOPRIGHT then return "none" end
            return points.TOPRIGHT[2] == MerchantFrame and "left" or "screen", points.TOPRIGHT
        end
        local function close()
            MerchantFrame:Hide()
            ns.Fire("MERCHANT_CLOSED")
        end
        before_each(function()
            measured(UIParent, 1920, 1920)
            measured(MerchantFrame, 352, 336, 16)
            measured(ns.Vendor.Frame(), nil, 580)
        end)
        after_each(function()
            for _, widget in ipairs({ UIParent, MerchantFrame }) do
                for _, key in ipairs({ "GetRight", "GetWidth", "GetEffectiveScale", "GetLeft" }) do rawset(widget, key, nil) end
            end
        end)

        it("on its right; with no room there on its left; with room on neither side at the screen's edge", function()
            merchant()
            local where, point = side()
            assert.equal("right", where)
            assert.same({ "TOPLEFT", MerchantFrame, "TOPRIGHT", ns.Vendor.GAP, 0 }, point)
            assert.equal(UIParent, ns.Vendor.Frame():GetParent(), "anchored only: nothing of ours inside the merchant window")
            close()
            measured(MerchantFrame, 1900, 336, 1564) -- dragged to the screen's right edge
            merchant()
            where, point = side()
            assert.equal("left", where)
            assert.same({ "TOPRIGHT", MerchantFrame, "TOPLEFT", -ns.Vendor.GAP, 0 }, point)
            close()
            measured(MerchantFrame, 1900, 1800, 100) -- as wide as the screen: no room on either side
            merchant()
            assert.equal("screen", (side()))
        end)

        it("waits for a merchant window that comes up after the event, and opens beside it: never in the middle", function()
            ns.Fire("MERCHANT_SHOW") -- the game's event first; its own code shows MerchantFrame after it
            assert.is_false(ns.Vendor.Frame():IsShown(), "no window to dock to yet: it waits")
            MerchantFrame:Show()
            WowStub.runTimers(0) -- the next frame
            assert.is_true(ns.Vendor.Frame():IsShown(), "opened once the merchant window is up")
            assert.equal("right", (side()))
            assert.equal("Vendor all (3) for 3s 63c", _G.MailworthyVendorSell:GetText())
            WowStub.runTimers()
            assert.equal("right", (side()), "the later look leaves it there")
            assert.same({}, soldIDs(), "opening sells nothing")
        end)

        it("a dock opened before the merchant window is put beside it at the next refresh", function()
            ns.Fire("MERCHANT_SHOW")
            ns.Vendor.Toggle("spec") -- /mw vendor, or Triangle, before the window is up
            assert.equal("center", (side()))
            MerchantFrame:Show()
            ns.Fire("BAG_UPDATE_DELAYED")
            assert.equal("right", (side()), "it follows the window, as the bank dock does")
        end)

        it("no merchant window at all (an addon shows its own in its place): it still opens, a moment later", function()
            ns.Fire("MERCHANT_SHOW")
            WowStub.runTimers(0)
            assert.is_false(ns.Vendor.Frame():IsShown(), "still waiting for the window")
            WowStub.runTimers()
            assert.is_true(ns.Vendor.Frame():IsShown(), "opened without it, as it did before")
            assert.equal("center", (side()))
            assert.truthy(ns.Report.Build():find("vendor dock: MerchantFrame hidden, open true, last placed center", 1, true),
                "in /mw report")
        end)

        it("closed by the player while it waited, or a merchant closed and reopened: an old timer opens nothing", function()
            ns.Fire("MERCHANT_SHOW")
            ns.Vendor.Toggle("spec")
            ns.Vendor.Toggle("spec") -- opened and closed by hand before the window came up
            MerchantFrame:Show()
            WowStub.runTimers()
            assert.is_false(ns.Vendor.Frame():IsShown(), "the player's own press decided")
            close()
            ns.Fire("MERCHANT_SHOW") -- a visit that ends before its window comes up
            ns.Fire("MERCHANT_CLOSED")
            MerchantFrame:Show()
            WowStub.runTimers()
            assert.is_false(ns.Vendor.Frame():IsShown(), "no merchant open: nothing opens")
            assert.same({}, soldIDs())
        end)

        -- Codex review, 2026-12-03: the spec above never reopened the merchant, so it passed without the
        -- visit counter. Here the first visit's timers run during the second visit.
        it("a merchant closed and reopened: the first visit's timers don't open the second visit's dock early", function()
            ns.Fire("MERCHANT_SHOW") -- visit 1: its window never comes up
            ns.Fire("MERCHANT_CLOSED")
            local first = #WowStub.timers
            ns.Fire("MERCHANT_SHOW") -- visit 2: waiting for its window
            for _ = #WowStub.timers, first + 1, -1 do table.remove(WowStub.timers) end -- visit 2's own are still to come
            WowStub.runTimers() -- visit 1's next-frame look and its fallback, a visit late
            assert.is_false(ns.Vendor.Frame():IsShown(), "visit 1's fallback opened visit 2's dock before its window")
            MerchantFrame:Show()
            ns.Fire("BAG_UPDATE_DELAYED")
            assert.is_false(ns.Vendor.Frame():IsShown(), "a refresh opens nothing by itself")
            ns.Vendor.Toggle("spec")
            assert.equal("right", (side()), "opened by hand: beside the window")
        end)

        it("/mw report says where the dock was put", function()
            assert.truthy(ns.Report.Build():find("vendor dock: MerchantFrame hidden, open false, last placed never", 1, true))
            merchant()
            assert.truthy(ns.Report.Build():find("vendor dock: MerchantFrame on screen, open true, last placed right", 1, true),
                ns.Report.Build())
        end)
    end)
end)
