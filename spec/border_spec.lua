-- The lock on locked items (the game's padlock over a dimmed icon; operator, 2026-12-26: it replaces a blue
-- border) and the glow on pinned ones (the quest-item border, tinted): textures on the
-- game's bag buttons, refreshed after UpdateItems, on lock changes and when the
-- Mailworthy window shows or hides; shown only while that window is open at the
-- mailbox (operator, 2026-11-07) unless the "glow everywhere" setting is on; a
-- tooltip line says why an item glows; no field is written on Blizzard's buttons
-- (the stub errors if one is).
local loadAddon = require("spec.support.load_addon")

--- At the mailbox with the Mailworthy window open.
local function openWindow(ns)
    MailFrame:Show()
    SendMailFrame:Show()
    ns.Fire("MAIL_SHOW")
    ns.MailWindow.Show("send")
end

--- The mailbox closes (the game hides the window with the mail frame it lives under).
local function closeMailbox(ns)
    ns.MailWindow.Frame():Hide()
    MailFrame:Hide()
    SendMailFrame:Hide()
    ns.Fire("MAIL_CLOSED")
end

local function shown(button)
    if #button.textures == 0 then return false end
    for _, t in ipairs(button.textures) do if not t:IsShown() then return false end end
    return true
end

describe("the lock on locked items", function()
    local ns, combined
    before_each(function()
        ns = loadAddon()
        WowStub.setBag(0, 1, WowStub.item(2589, "Linen Cloth", { count = 6 }))
        WowStub.setBag(0, 2, WowStub.item(2770, "Copper Ore", { count = 5 }))
        WowStub.setBag(1, 1, WowStub.item(2770, "Copper Ore", { count = 9 }))
        combined = ContainerFrameCombinedBags
        combined.Items = { WowStub.itemButton(0, 1), WowStub.itemButton(0, 2), WowStub.itemButton(1, 1) }
        ns.Fire("PLAYER_LOGIN")
        openWindow(ns) -- most of these run with the Mailworthy window open at the mailbox
    end)

    it("shows only while the Mailworthy window is open", function()
        MailworthyCharDB.lockedItems[2770] = { link = "Copper Ore" }
        closeMailbox(ns)
        combined:UpdateItems()
        assert.is_false(shown(combined.Items[2]), "away from the mailbox: no glow")
        ns.Locks.Toggle(0, 1, "test")
        assert.is_true(ns.Locks.IsItemLocked(2589))
        WowStub.state.now = WowStub.state.now + ns.Border.FLASH
        WowStub.runTimers(ns.Border.FLASH)
        assert.is_false(shown(combined.Items[1]), "after its flash a lock away from the mailbox draws nothing")
        openWindow(ns)
        assert.is_true(shown(combined.Items[1]), "opening the window refreshes the open bags")
        assert.is_true(shown(combined.Items[2]))
        ns.MailWindow.Frame():Hide()
        assert.is_true(MailFrame:IsShown(), "the mailbox is still open")
        assert.is_false(shown(combined.Items[1]), "closing the window clears them")
        ns.MailWindow.Show("send")
        assert.is_true(shown(combined.Items[1]))
        closeMailbox(ns)
        assert.is_false(shown(combined.Items[1]), "closing the mailbox clears them")
        assert.is_false(shown(combined.Items[3]))
    end)

    it("a fresh lock away from the mailbox flashes for a moment, so the player sees it worked", function()
        closeMailbox(ns)
        ns.Locks.Toggle(0, 2, "Alt+click") -- Copper Ore (the Alt+click hook itself: locks_spec)
        assert.is_true(shown(combined.Items[2]))
        assert.is_true(shown(combined.Items[3]), "every stack of the item")
        assert.is_false(shown(combined.Items[1]))
        combined:UpdateItems()
        assert.is_true(shown(combined.Items[2]), "a bag refresh during the flash keeps it")
        WowStub.state.now = WowStub.state.now + ns.Border.FLASH
        WowStub.runTimers(ns.Border.FLASH)
        assert.is_false(shown(combined.Items[2]), "gone after the flash")
        assert.is_true(ns.Locks.IsItemLocked(2770), "the lock stays")
        -- Unlocking shows nothing
        ns.Locks.Toggle(0, 2, "Alt+click")
        assert.is_false(shown(combined.Items[2]))
        assert.is_false(ns.Locks.IsItemLocked(2770))
    end)

    it("an unlock during the flash ends it; the window opening keeps a flashed item lit", function()
        closeMailbox(ns)
        ns.Locks.Toggle(0, 1, "L3")
        assert.is_true(shown(combined.Items[1]))
        ns.Locks.Toggle(0, 1, "L3")
        assert.is_false(shown(combined.Items[1]))
        ns.Locks.Toggle(0, 1, "L3")
        openWindow(ns)
        WowStub.state.now = WowStub.state.now + ns.Border.FLASH
        WowStub.runTimers(ns.Border.FLASH)
        assert.is_true(shown(combined.Items[1]), "at the mailbox the glow is the normal one")
    end)

    it("the glow everywhere setting keeps it on away from the mailbox", function()
        MailworthyCharDB.lockedItems[2770] = { link = "Copper Ore" }
        closeMailbox(ns)
        ns.Config.Set("glowEverywhere", true)
        combined:UpdateItems()
        assert.is_true(shown(combined.Items[2]))
        _G.MailworthySettingsGlow:Click()
        assert.is_false(ns.Config.Flag("glowEverywhere"))
        assert.is_false(shown(combined.Items[2]), "the settings button refreshes the bags at once")
        assert.equal("Lock symbol: in Mailworthy", _G.MailworthySettingsGlow:GetText())
    end)

    -- Operator, 2026-11-07: "i dont want the bag to always show the blue slots, only when looking
    -- at the mailbox with the addon open". Before, any open mailbox lit the bags.
    it("an open mailbox alone doesn't light the bags: only the Mailworthy window does", function()
        MailworthyCharDB.lockedItems[2770] = { link = "Copper Ore" }
        ns.MailWindow.Frame():Hide()
        assert.is_true(MailFrame:IsShown())
        ns.Fire("MAIL_SHOW")
        combined:UpdateItems()
        assert.is_false(shown(combined.Items[2]))
    end)

    it("glows every stack of a locked item after the bags update", function()
        MailworthyCharDB.lockedItems[2770] = { link = "Copper Ore" }
        combined:UpdateItems()
        assert.is_false(shown(combined.Items[1]))
        assert.is_true(shown(combined.Items[2]))
        assert.is_true(shown(combined.Items[3]))
        assert.equal(2, #combined.Items[2].textures, "the shade and the padlock, no border")
        assert.is_true(ns.Border.LockShown(combined.Items[2]))
        assert.equal(ns.Border.LOCK_TEXTURE, combined.Items[2].textures[2].texture, "a client without the atlas")
    end)

    -- Operator, 2026-12-26: "replace the blue highlight around the border with the lock symbol from our demo".
    it("draws the game's own padlock over the dimmed icon, not a blue border", function()
        _G.C_Texture = { GetAtlasInfo = function(name) return name == "bankslot-icon-lock" and {} or nil end }
        MailworthyCharDB.lockedItems[2770] = { link = "Copper Ore" }
        combined:UpdateItems()
        _G.C_Texture = nil
        local shade, lock = combined.Items[2].textures[1], combined.Items[2].textures[2]
        assert.equal("bankslot-icon-lock", lock.atlas)
        assert.is_true(shade:IsShown() and lock:IsShown())
        for _, t in ipairs(combined.Items[2].textures) do assert.are_not.equal(ns.Border.TEXTURE, t.texture) end
    end)

    -- Operator, 2026-12-28: "needs to be a bit smaller and not take up the entire in-game icon".
    it("the padlock leaves most of the icon free, whatever the button's size, and no smaller than can be seen", function()
        assert.equal(22, ns.Border.LockSize(37))
        assert.equal(14, ns.Border.LockSize(19), "a shelf's small icon")
        assert.is_true(ns.Border.LOCK_SHADE < 0.3)
        MailworthyCharDB.lockedItems[2770] = { link = "Copper Ore" }
        combined:UpdateItems()
        assert.equal(22, combined.Items[2].textures[2].w)
    end)

    it("a bank pin glows in its destination's colour under the lock's rules; a lock wins on an item that is both", function()
        ns.Config.SetBankAlt("Roknua Themicrulah") -- pins go to the bank alt (BA)
        ns.Pins.Set(2770, "Copper Ore", ns.Pins.BANK, "spec")
        combined:UpdateItems()
        assert.is_true(shown(combined.Items[2]))
        assert.is_true(shown(combined.Items[3]), "every stack of the item")
        assert.same(ns.Pins.COLOR, combined.Items[2].textures[1].color)
        assert.is_false(shown(combined.Items[1]), "Linen Cloth: no pin, no glow")
        MailworthyCharDB.lockedItems[2770] = { link = "Copper Ore" }
        combined:UpdateItems()
        assert.is_true(ns.Border.LockShown(combined.Items[2]), "locked and pinned: the lock")
        assert.is_false(combined.Items[2].textures[1]:IsShown(), "and no pin's glow under it")
        MailworthyCharDB.lockedItems[2770] = nil
        closeMailbox(ns)
        combined:UpdateItems()
        assert.is_false(shown(combined.Items[2]), "away from the mailbox: no glow")
        ns.Pins.Set(2589, "Linen Cloth", ns.Pins.BANK, "Ctrl+Alt+click")
        assert.is_true(shown(combined.Items[1]), "a fresh pin flashes, like a fresh lock")
        assert.same(ns.Pins.COLOR, combined.Items[1].textures[1].color)
        WowStub.state.now = WowStub.state.now + ns.Border.FLASH
        WowStub.runTimers(ns.Border.FLASH)
        assert.is_false(shown(combined.Items[1]), "gone after the flash")
        ns.Pins.Set(2589, "Linen Cloth", nil, "Ctrl+Alt+click")
        assert.is_false(shown(combined.Items[1]), "unpinning shows nothing")
    end)

    it("a lock's flash and a pin's flash are their own: unpinning doesn't end a fresh lock's (Codex review)", function()
        ns.Pins.Set(2770, "Copper Ore", ns.Pins.BANK, "spec")
        closeMailbox(ns)
        ns.Locks.Toggle(0, 2, "Alt+click")
        assert.is_true(ns.Border.LockShown(combined.Items[2]), "the lock's flash")
        ns.Pins.Set(2770, "Copper Ore", nil, "Ctrl+Alt+click")
        assert.is_true(ns.Border.LockShown(combined.Items[2]), "still there")
    end)

    it("a skin that fades the button's textures (EllesmereUI, issue #89) leaves the lock and the glow", function()
        MailworthyCharDB.lockedItems[2770] = { link = "Copper Ore" }
        ns.Pins.Set(2589, "Linen Cloth", ns.Pins.VENDOR, "spec")
        combined:UpdateItems()
        local lock, pin = combined.Items[2].textures, combined.Items[1].textures
        for _, list in ipairs({ lock, pin }) do
            for _, region in ipairs(list) do region:SetAlpha(0) end
        end
        assert.equal(1, lock[1]:GetAlpha(), "the shade")
        assert.equal(1, lock[2]:GetAlpha(), "the padlock")
        assert.equal(1, pin[1]:GetAlpha(), "a pin's border")
        assert.equal(ns.Border.GLOW_ALPHA, pin[2]:GetAlpha(), "its additive glow")
    end)

    it("follows a lock change at once, and recomputes pooled buttons", function()
        ns.Locks.Toggle(0, 1, "test")
        assert.is_true(shown(combined.Items[1]))
        combined.Items[1].slot = 2 -- the pool reused the button for another slot (Copper Ore)
        combined:UpdateItems()
        assert.is_false(shown(combined.Items[1]))
    end)

    -- v0.22.0 on Forever 1.60.1 (2026-11-07): "Border.lua:113: attempt to index local 'button'
    -- (a nil value)" at every login, bag update and mailbox visit. The combined bags' size counts
    -- every bag's slots while Items holds only the buttons laid out so far, so Blizzard's
    -- iterator yields nil buttons, and the error stopped the bank alt tags' redraw with it.
    it("skips the missing buttons Forever's iterator yields, and still draws the rest", function()
        MailworthyCharDB.lockedItems[2770] = { link = "Copper Ore" }
        combined.Items = { WowStub.itemButton(0, 1), nil, WowStub.itemButton(1, 1) }
        combined.size = 20
        ns.Fire("BAG_UPDATE_DELAYED")
        ns.Fire("MAIL_SHOW")
        ns.Border.RefreshAll()
        combined:UpdateItems()
        for _, line in ipairs(MailworthyDB.log or {}) do
            assert.is_nil(line:find("%[error%]"), line)
            assert.is_nil(line:find("refresh error"), line)
        end
        assert.is_false(shown(combined.Items[1]))
        assert.is_true(shown(combined.Items[3]), "a button after the hole still glows")
    end)

    -- rl-companion's BugGrabber data (2026-11-07): RefreshAll ran 37 times in one session from
    -- Auctionator's scan alone, bags open or not. A closed frame is redrawn when it opens
    -- (Forever: GenerateFrame -> Update -> UpdateItems, which the hook follows).
    it("skips closed bag frames, and draws them when they open", function()
        MailworthyCharDB.lockedItems[2770] = { link = "Copper Ore" }
        local reads = 0
        combined.IsShown = function() return false end
        for _, b in ipairs(combined.Items) do
            local getID = b.GetID
            rawset(b, "GetID", function(self) reads = reads + 1 return getID(self) end)
        end
        ns.Border.RefreshAll()
        assert.equal(0, reads, "a closed frame's slots aren't read")
        assert.is_false(shown(combined.Items[2]))
        combined.IsShown = function() return true end
        combined:UpdateItems() -- the game opens the bags
        assert.is_true(shown(combined.Items[2]), "drawn once it opens")
        assert.is_true(reads > 0)
    end)

    it("covers the individual bag frames too", function()
        local bag = ContainerFrameContainer.ContainerFrames[1]
        bag.Items = { WowStub.itemButton(1, 1) }
        MailworthyCharDB.lockedItems[2770] = { link = "Copper Ore" }
        bag:UpdateItems()
        assert.is_true(shown(bag.Items[1]))
    end)
end)

-- The bag addons (Baganator, Bagnon, ArkInventory) draw through the same Border.RefreshButton:
-- spec/bag_addons_spec.lua.

-- Hovering a glowing item says why it is blue (operator, 2026-11-07: "give a hover tooltip
-- indicating why they are blue"): one line through TooltipDataProcessor, only while it glows.
describe("why a locked item glows: the tooltip line", function()
    local ns, postCalls, lines
    local function hover(itemID)
        lines = {}
        for _, fn in ipairs(postCalls) do fn(GameTooltip, { id = itemID }) end
        return lines
    end
    before_each(function()
        ns = loadAddon()
        postCalls = {}
        _G.Enum = { TooltipDataType = { Item = 0 } }
        _G.TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) table.insert(postCalls, fn) end }
        rawset(GameTooltip, "AddLine", function(_, text, r, g, b) table.insert(lines, { text, r, g, b }) end)
        WowStub.setBag(0, 1, WowStub.item(2589, "Linen Cloth", { count = 6 }))
        WowStub.setBag(0, 2, WowStub.item(2770, "Copper Ore", { count = 5 }))
        ns.Fire("PLAYER_LOGIN")
        MailworthyCharDB.lockedItems[2770] = { link = "Copper Ore" }
    end)
    after_each(function()
        _G.Enum, _G.TooltipDataProcessor = nil, nil
        rawset(GameTooltip, "AddLine", nil)
        for _, line in ipairs(ns.Log.Lines()) do assert.is_nil(line:find("error", 1, true), line) end
    end)

    it("stays off a Mailworthy window row's tooltip, which says press to unlock itself", function()
        MailFrame:Show()
        SendMailFrame:Show()
        ns.MailWindow.Show("send")
        local row = _G.MailworthyStayRow1
        lines = {}
        row.scripts.OnEnter(row)
        assert.equal(2770, ns.MailWindow.TooltipItem())
        local rowLines = hover(2770) -- the row's own lines (MailWindow's post-call), not Border's
        assert.equal(3, #rowLines)
        assert.equal("Click to unlock.", rowLines[3][1])
        for _, line in ipairs(rowLines) do assert.are_not.equal(ns.Border.Tooltip(), line[1]) end
        -- The controller's highlight is still on the row, and the mouse hovers the ore in a bag: the
        -- tooltip is the bag button's now (Codex review).
        GameTooltip:SetOwner(_G.MailworthyMailSend)
        assert.equal(ns.Border.Tooltip(), hover(2770)[1][1], "in the bags it still says why it glows")
        assert.equal(1, #lines)
        GameTooltip:SetOwner(row)
        row.scripts.OnLeave(row)
        assert.equal(1, #hover(2770), "and after the row's tooltip went")
    end)

    it("explains the glow on a locked item while the window is open, in the glow's blue", function()
        openWindow(ns)
        local got = hover(2770)
        assert.equal(1, #got)
        assert.equal(ns.Border.Tooltip(), got[1][1])
        assert.matches("never mailed", got[1][1])
        assert.matches("Alt%+click", got[1][1])
        assert.matches("%[L3%] on a controller", got[1][1])
        assert.same(ns.Border.COLOR, { got[1][2], got[1][3], got[1][4] })
        for _, line in ipairs(hover(2589)) do
            assert.is_not.equal(ns.Border.Tooltip(), line[1], "an unlocked item: no glow line")
        end
    end)

    it("says nothing where the item doesn't glow, and follows the flash and the setting", function()
        assert.equal(0, #hover(2770), "window closed: no glow, no line")
        ns.Locks.Toggle(0, 1, "Alt+click") -- Linen Cloth: a fresh lock flashes
        assert.equal(1, #hover(2589), "during the flash it glows, so it says why")
        WowStub.state.now = WowStub.state.now + ns.Border.FLASH
        WowStub.runTimers(ns.Border.FLASH)
        assert.equal(0, #hover(2589))
        ns.Config.Set("glowEverywhere", true)
        assert.equal(1, #hover(2770), "glow everywhere: the line everywhere")
    end)

    it("a pinned item says why it glows, in its destination's colour; a lock's line wins and says it is pinned too", function()
        openWindow(ns)
        ns.Config.SetBankAlt("Roknua Themicrulah")
        ns.Pins.Set(2589, "Linen Cloth", ns.Pins.BANK, "spec")
        local got = hover(2589) -- then the bag tooltip's own lines (BankAlt)
        assert.equal(ns.Border.PinTooltip(ns.Pins.BANK), got[1][1])
        assert.truthy(got[1][1]:find("(BA)", 1, true))
        assert.truthy(got[1][1]:find("Ctrl+Alt+click it", 1, true))
        assert.same(ns.Palette.BA.fg, { got[1][2], got[1][3], got[1][4] })
        -- Bank here on this character (Settings: Pinned items): BH, in BH's colour.
        ns.Pins.SetMode(ns.Pins.HERE, "spec")
        got = hover(2589)
        assert.truthy(got[1][1]:find("(BH)", 1, true), got[1][1])
        assert.same(ns.Palette.BH.fg, { got[1][2], got[1][3], got[1][4] })
        ns.Pins.Set(2770, "Copper Ore", ns.Pins.BANK, "spec") -- locked in this block's setup
        assert.equal(ns.Border.Tooltip() .. " It is pinned too: the lock wins while it lasts.", hover(2770)[1][1])
    end)

    it("Settings' Item tooltips: short is one sentence, off is none", function()
        openWindow(ns)
        ns.Config.Set("tooltips", "short")
        assert.equal("Locked in Mailworthy.", hover(2770)[1][1])
        ns.Config.SetBankAlt("Roknua Themicrulah")
        ns.Pins.Set(2589, "Linen Cloth", ns.Pins.BANK, "spec")
        assert.equal("Pinned in Mailworthy (BA).", hover(2589)[1][1])
        ns.Pins.SetMode(ns.Pins.HERE, "spec")
        assert.equal("Pinned in Mailworthy (BH).", hover(2589)[1][1])
        ns.Config.Set("tooltips", "off")
        assert.equal(0, #hover(2770))
        assert.equal(0, #hover(2589), "nor the bag tooltip's own lines")
    end)

    it("the slotBorder switch turns the line off with the glow", function()
        MailworthyDB.features = { slotBorder = false }
        openWindow(ns)
        assert.equal(0, #hover(2770))
    end)
end)
