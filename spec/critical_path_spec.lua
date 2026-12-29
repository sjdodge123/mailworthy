-- CRITICAL PATH: the shipping gate. Every build must still mail, safely, the way a
-- player does it: a mailbox visit with a realistic bag, the mouse (the Mailworthy button or
-- the Send Mail tab alone) and the controller,
-- with and without Auctionator, with TradeSkillMaster alone and with both, items with no auction
-- price yet (to the bank alt), with a binding (a profession's or a class's, recipes to their
-- profession's, a rogue's lockboxes, a mage's Comprehension scrolls and a class's reagents to their class's;
-- a shaman keeps its own Fish Oil; healing potions to a Healing potions binding's player and mana potions
-- to a Mana potions binding's, the same player or two; the best bandage and potions this character can
-- use stay first, every stack, and the row's switch sends one; a buffed food to the character of this account
-- it is best for, or kept when that is this one, and a Food binding's player after them), with a
-- guild template (its rules for food and potions too: to the player the guild named for that kind, by
-- that player's level and class in the roster, after this account's own; its mail tagged in the log and counted for the guild
-- contributions, nobody else's, never mail to the player's own characters; guildmates' shared counts
-- change nothing mailed), without a bank alt or with it skipped for the visit, with
-- Return to sender (on a main and on the bank alt itself), with a hunter's ammo (the type the equipped
-- bow fires stays, pinned or mailed by someone else), with a friend's first mail (Mailworthy's note, once; never
-- to the bank alt), with a stack something else attaches mid-run (nothing sent),
-- with what the bank alt holds for another character (Held.lua: it stays; Send back mails it to its owner), taken out
-- of its bank to go back too (Stored.lua),
-- on the Leather board (the window's other face, a beta) with one-time sends to players who have a board there,
-- with this account's own auction history (an item that keeps expiring stays), with a binding
-- made in the Suggested bindings window that opens at login (pressed by mouse and by controller; left alone,
-- nothing goes to the alt), and on SavedVariables an older build
-- left behind (an early alpha's, v0.30.0's guild template with a full mail log, and v0.52.0's one Potions
-- binding for both kinds, split in two at login). CI runs this
-- file on its own before the rest, and a tag can't publish unless it passes.
--
-- These tests check outcomes, not tuning: what was previewed is exactly what was sent,
-- to exactly the recipients shown, and the AGENTS.md safety rules hold for every mail.
-- The mail log (Ledger.lua, the record players export to show where items went) holds
-- exactly what was sent: one entry per mail, same recipient, same stacks.
-- Thresholds and prices are other specs' business. Don't loosen an assertion here to
-- make a change pass: a red test here means a player's mail would break.
local loadAddon = require("spec.support.load_addon")

local BANK_ALT = "Roknua Themicrulah"
local BOB = "Bob Surname"
local ENCHANTING = 333
local REALM_KEY = "Classic Beta PvP|Alliance"

-- Items that must never leave the bags whatever they're worth (AGENTS.md "Safety").
local HARD_KEEPS = {
    [6948] = "soulbound (Hearthstone)",
    [6125] = "soulbound green",
    [5022] = "quest item",
    [2775] = "locked by the player",
    [2901] = "profession tool",
    [4306] = "in use (locked by the game)",
    [1081] = "an active quest's objective (Crisp Spider Meat for Redridge Goulash)",
    [7976] = "locked by the player, no auction price (Plans: Locked Recipe)",
    [7977] = "soulbound, no auction price (Bound Recipe)",
    [5512] = "conjured (Minor Healthstone: white, no auction price; operator, 2026-11-10)",
    [3030] = "ammo for the equipped bow (Razor Arrow; the ammo cases equip one; operator, 2026-11-14)",
}

--- A level-20ish character's bags on a fresh realm: trade goods, a BoE green, junk,
--- a quest item, soulbound gear, a tool, a locked item, a conjured item, the reagent bag in use, and
--- enough priced stacks for two mails. Returns the Auctionator price table.
local function fillBags()
    local S, item = WowStub.state, WowStub.item
    local prices = {}
    local function put(bag, slot, it, price)
        WowStub.setBag(bag, slot, it)
        if price then prices[it.hyperlink] = price end
    end
    S.numSlots[5] = 4 -- the reagent bag (v0.5.1 ignored it)
    put(0, 1, item(6948, "Hearthstone", { bound = true, sell = 0, class = 15 }))
    put(0, 2, item(2770, "Copper Ore", { count = 20, sell = 5, class = 7, subclass = 7 }), 174)
    put(0, 3, item(5022, "Bundle of Letters", { quest = true, class = 12 }), 9000)
    put(0, 4, item(2775, "Silver Ore", { count = 5, sell = 75, class = 7, subclass = 7 }), 9000)
    put(0, 5, item(2901, "Mining Pick", { sell = 16, class = 2, subclass = 14 }), 9000)
    put(0, 6, item(6125, "Brawler's Pants", { bound = true, quality = 2, sell = 300, class = 4, level = 20 }), 9000)
    put(0, 7, item(4865, "Ruined Pelt", { quality = 0, sell = 12, class = 15 }))
    put(0, 8, item(6515, "Spellbinder Robes", { quality = 2, sell = 300, class = 4, level = 20 }), 5000)
    put(0, 9, item(2318, "Light Leather", { count = 10, sell = 3, class = 7, subclass = 6 })) -- no price yet
    -- No price. A potion this level 8 character can't drink yet (level 35), so it isn't kept as its best
    -- (BestKeep.lua; operator, 2026-12-06: it was a Lesser Healing Potion, which a level 8 now keeps; the
    -- "best bandage and potions" cases below have those).
    put(0, 10, item(3928, "Superior Healing Potion", { count = 5, sell = 5, class = 0 }))
    local inUse = item(4306, "Silk Cloth", { count = 10, sell = 38, class = 7, subclass = 5 })
    inUse.isLocked = true -- picked up / being traded: the game's own lock
    put(0, 11, inUse, 9000)
    -- A plain trade good an active quest asks for (operator, 2026-11-08): worth listing, never mailed.
    put(0, 12, item(1081, "Crisp Spider Meat", { count = 5, sell = 250, class = 7, subclass = 8 }), 9000)
    S.quests = { { title = "Redridge Goulash", objectives = { { text = "Crisp Spider Meat: 5/5", type = "item" } } } }
    -- A warlock's Healthstone (operator, 2026-11-10: it was on the list for the bank alt): conjured, never mailed.
    put(0, 15, item(5512, "Minor Healthstone", { sell = 0, class = 0 }))
    put(5, 1, item(2592, "Wool Cloth", { count = 20, sell = 33, class = 7, subclass = 5 }), 9000)
    for i = 1, 10 do -- bags 1 and 2: ten priced stacks, so the run needs a second mail
        local bag, slot = i <= 4 and 1 or 2, i <= 4 and i or i - 4
        put(bag, slot, item(3000 + i, "Ore " .. i, { count = 5, sell = 5, class = 7, subclass = 7 }), 500)
    end
    -- The game's combined bags as Forever has them (v0.22.0 errored on this at every login and
    -- mailbox visit): buttons for the slots laid out so far, a size that counts every slot.
    local combined = ContainerFrameCombinedBags
    combined.Items = { WowStub.itemButton(0, 1), WowStub.itemButton(0, 2), WowStub.itemButton(0, 4) }
    combined.size = 36
    return prices
end

local function useAuctionator(prices)
    _G.Auctionator = { API = { v1 = {
        GetAuctionPriceByItemLink = function(_, l) return prices[l] end,
        GetAuctionAgeByItemLink = function() return 0 end,
    } } }
end

--- TradeSkillMaster's public API (TSM_API) with the same prices as its realm AuctionDB
--- "DBMinBuyout"; raises on anything but a TSM item string, as TSM's own does.
--- Returns the list of calls made.
local function useTSM(prices)
    local byID, calls = {}, {}
    for l, v in pairs(prices) do byID["i:" .. l:match("item:(%d+)")] = v end
    _G.TSM_API = {
        ToItemString = function(l) return "i:" .. assert(l:match("item:(%d+)")) end,
        IsCustomPriceValid = function(source) return source == "DBMinBuyout" or source == "DBMarket" end,
        GetCustomPriceValue = function(source, itemString)
            assert(type(itemString) == "string" and itemString:find("^i:%d+$"), "not a TSM item string")
            calls[#calls + 1] = { source = source, id = itemString:match("^i:(%d+)$") }
            if source == "DBMinBuyout" and byID[itemString] then return byID[itemString] end
            return nil, "No value was returned by the custom price for the specified item."
        end,
    }
    return calls
end

local function mailbox()
    MailFrame:Show()
    SendMailFrame:Show()
end

--- itemID -> recipient, as the window previewed it.
local function previewed(ns)
    local out = {}
    for _, it in ipairs(ns.MailWindow.Result().mail) do out[it.itemID] = it.result.to or BANK_ALT end
    return out
end

--- Answer every mail the way the server does until the mailer is done.
local function deliver(ns)
    for _ = 1, 20 do
        WowStub.runTimers()
        if not ns.Mailer.Busy() then return end
        ns.Fire("MAIL_SEND_SUCCESS")
    end
    error("the mailer never finished")
end

--- The bank alt (this file's, or the one a test picked), or one of this account's recorded characters.
local function ownCharacter(name, bankAlt)
    if name == BANK_ALT or name == bankAlt then return true end
    for _, c in pairs(MailworthyDB.characters or {}) do
        if type(c) == "table" and tostring(c.name):lower() == tostring(name):lower() then return true end
    end
    return false
end

--- The AGENTS.md safety rules, checked on every mail that went out, and the preview
--- delivered in full: each previewed item went to its previewed recipient, nothing else went.
local function assertSafeAndComplete(ns, preview, allowed)
    local sent, carried = WowStub.state.sent, WowStub.state.sentItems
    assert.is_true(#sent > 0, "nothing was mailed")
    local got, mailedBefore = {}, {}
    for i, mail in ipairs(sent) do
        assert.is_true(allowed[mail.name] == true, "mail " .. i .. " went to " .. tostring(mail.name))
        assert.equal(0, mail.money, "mail " .. i .. " carried money")
        assert.equal(0, mail.cod, "mail " .. i .. " was COD")
        -- No text (a letter the recipient has to delete), except Mailworthy's note in the first mail
        -- it ever sends a player who isn't one of this account's (operator, 2026-12-01; FirstMail.lua).
        local first = not ownCharacter(mail.name, ns.Config.BankAlt()) and not mailedBefore[mail.name:lower()]
        local why = first and " is the first to " .. mail.name .. ": no note"
            or " has text: a letter the recipient has to delete"
        assert.equal(first and ns.FirstMail.NOTE or "", mail.body, "mail " .. i .. why)
        mailedBefore[mail.name:lower()] = true
        assert.is_true(mail.count <= 12)
        for _, it in ipairs(carried[i]) do
            assert.is_nil(HARD_KEEPS[it.itemID], "mailed a hard keep: " .. tostring(HARD_KEEPS[it.itemID]))
            assert.is_false(it.bound, "mailed a soulbound item " .. it.itemID)
            assert.is_false(it.quest, "mailed a quest item " .. it.itemID)
            assert.is_false(ns.Locks.IsItemLocked(it.itemID), "mailed a locked item " .. it.itemID)
            assert.equal(preview[it.itemID], mail.name, "item " .. it.itemID .. " went to the wrong recipient")
            got[it.itemID] = true
        end
    end
    for itemID in pairs(preview) do assert.is_true(got[itemID], "previewed but not mailed: " .. itemID) end
    local logged = {}
    for _, e in ipairs(ns.Ledger.Store().log) do
        if e.dir == "sent" then logged[#logged + 1] = e end
    end
    assert.equal(#sent, #logged, "the mail log doesn't hold one entry per mail sent")
    for i, mail in ipairs(sent) do
        assert.equal(mail.name, logged[i].other, "mail " .. i .. " is logged to the wrong recipient")
        assert.equal(#carried[i], #logged[i].items, "mail " .. i .. " is logged with the wrong stacks")
        for j, it in ipairs(carried[i]) do
            assert.equal(it.itemID, logged[i].items[j].itemID, "mail " .. i .. " stack " .. j)
            assert.equal(it.count, logged[i].items[j].count, "mail " .. i .. " stack " .. j)
        end
    end
end

--- The Settings switch of this character's profession `name` for `state` ("Here" / "Alt" / "Off").
local function professionSwitch(ns, name, state)
    for i, p in ipairs(ns.SettingsUI.Professions()) do
        if p.name == name then return _G["MailworthySettingsProf" .. i .. state] end
    end
    error("no switch for " .. name)
end

local function assertQuiet(ns)
    for _, line in ipairs(ns.Log.Lines()) do assert.is_nil(line:find("error", 1, true), line) end
    assert.same({}, MailworthyDB.blocked, "a blocked action was blamed on Mailworthy")
    assert.equal(0, WowStub.focusCalls, "SetFocus was called")
    assert.equal(0, WowStub.tabClicks, "Mailworthy switched mail tabs")
end

describe("critical path: mailing", function()
    local ns, prices

    before_each(function()
        ns = loadAddon()
        ns.Fire("PLAYER_LOGIN")
        ns.Config.SetBankAlt(BANK_ALT)
        prices = fillBags()
        useAuctionator(prices)
        ns.Locks.ToggleItem(2775, WowStub.link(2775, "Silver Ore"), "spec")
    end)
    after_each(function()
        assertQuiet(ns)
        _G.Auctionator, _G.TSM_API, _G.DisenchantValueAPI, _G.TSM_APPHELPER_LOAD_DATA = nil, nil, nil, nil
    end)

    it("the .toc loads every addon file and only files that exist", function()
        local listed = {}
        for line in io.lines("Mailworthy/Mailworthy.toc") do
            if line:match("%.lua$") then listed[line] = true end
            if line:match("^## Interface:") then assert.equal("## Interface: 16001", line) end
        end
        local pipe = assert(io.popen("ls Mailworthy"))
        for file in pipe:lines() do
            if file:match("%.lua$") then
                assert.is_true(listed[file] == true, file .. " is not in Mailworthy.toc: the game would never load it")
                listed[file] = nil
            end
        end
        pipe:close()
        assert.is_nil(next(listed), "the .toc lists a file that doesn't exist")
    end)

    it("mouse: Mailworthy button, Send, every previewed item reaches the bank alt and nothing else leaves", function()
        ns.Fire("MAIL_SHOW")
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.is_true(ns.MailWindow.Frame():IsShown())
        local preview = previewed(ns)
        assert.truthy(preview[6515], "a priced BoE green goes")
        assert.truthy(preview[2592], "the reagent bag is scanned")
        assert.truthy(preview[3010], "the last bag's items go")
        assert.is_true(_G.MailworthyMailSend:IsShown())
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assert.is_true(#WowStub.state.sent >= 2, "more than 12 stacks: the run chains a second mail")
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        assert.truthy(ns.Mailer.Status():find("^Sent %d+ mail"), ns.Mailer.Status())
        ns.Fire("BAG_UPDATE_DELAYED")
        assert.equal(0, #ns.MailWindow.Result().mail, "after sending, the window has nothing left to mail")
        ns.Fire("MAIL_CLOSED")
    end)

    -- Operator, 2026-12-06 ("Yes, tighten it"): the tab must carry exactly the stacks the mail attached.
    it("a stack something else attaches mid-run in place of one that didn't attach: nothing sent; Send again mails as previewed", function()
        ns.Fire("MAIL_SHOW")
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.is_nil(preview[2775], "the locked Silver Ore is not on the list")
        -- The first stack of the first mail never reaches the tab (the game takes the call, attaches nothing).
        local use, calls = C_Container.UseContainerItem, 0
        finally(function() C_Container.UseContainerItem = use end)
        C_Container.UseContainerItem = function(...)
            calls = calls + 1
            if calls == 1 then return end
            return use(...)
        end
        _G.MailworthyMailSend:Click()
        local planned = #WowStub.state.attached + 1
        -- Another addon's button (Alts Forever's Pack), through the cursor: a stack Mailworthy keeps.
        C_Container.PickupContainerItem(0, 4)
        ClickSendMailItemButton(planned)
        assert.equal(planned, #WowStub.state.attached, "as many stacks as the mail attached")
        WowStub.runTimers()
        assert.equal(0, #WowStub.state.sent, "nothing was sent")
        assert.equal(0, #WowStub.state.attached, "the attachments are given back")
        assert.is_false(ns.Mailer.Busy())
        assert.truthy(ns.Mailer.Status():find("Silver Ore x5 is attached and isn't one of this mail's stacks; nothing sent",
            1, true), ns.Mailer.Status())
        assert.truthy(WowStub.state.bags[0][4], "the locked Silver Ore is still in the bags")
        C_Container.UseContainerItem = use
        ns.Fire("BAG_UPDATE_DELAYED")
        assert.same(preview, previewed(ns), "the list is what it was")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        ns.Fire("MAIL_CLOSED")
    end)

    it("the Send Mail tab opens the window by itself; on the Inbox Send is greyed out and sends nothing", function()
        -- operator, 2026-11-08: "when you click send mail mailworthy should open ... greyed out with a
        -- 'click send mail' text ... flip to the standard send to button"
        local watcher = _G.MailworthyTabWatcher
        local function tick() watcher.scripts.OnUpdate(watcher, 0.3) end
        ns.Fire("MAIL_SHOW")
        MailFrame:Show()
        InboxFrame:Show()
        _G.MailworthyInboxButton:Click()
        assert.equal("Click Send Mail", _G.MailworthyMailSend:GetText())
        _G.MailworthyMailSend:Click()
        WowStub.runTimers()
        assert.equal(0, #WowStub.state.sent, "nothing goes from the Inbox")
        ns.MailWindow.Frame():Hide()
        tick()
        InboxFrame:Hide()
        SendMailFrame:Show() -- the player clicks the Send Mail tab, nothing else
        tick()
        assert.is_true(ns.MailWindow.Frame():IsVisible())
        assert.equal("Send to Roknua", _G.MailworthyMailSend:GetText())
        local preview = previewed(ns)
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("controller: Triangle opens the window, Send is a D-pad target, Cross sends", function()
        WowStub.state.gamepadUI = true
        ns.Fire("MAIL_SHOW")
        mailbox()
        WowStub.state.activeFrame = MailFrame
        local watcher = _G.MailworthyPadWatcher
        local function tick() watcher.scripts.OnUpdate(watcher, 0.2) end
        local function press(name)
            WowStub.state.now = WowStub.state.now + 1
            _G[name]:Click()
            tick()
        end
        tick()
        press("MailworthyPadTriangle")
        assert.is_true(ns.MailWindow.Frame():IsShown())
        local preview = previewed(ns)
        assert.equal("CLICK MailworthyPadCross:LeftButton", WowStub.state.bindings.PAD1, "Cross isn't bound")
        press("MailworthyPadDown")
        assert.truthy(ns.Nav.Current(), "the D-pad doesn't move the highlight")
        -- The stub has no layout, so which press lands on Send is nav_spec's job (fixed
        -- coordinates); here Send must be a controller target and Cross must press it.
        local reachable = false
        for _, c in ipairs(ns.Nav.Candidates()) do reachable = reachable or c.button == _G.MailworthyMailSend end
        assert.is_true(reachable, "Send isn't a controller target")
        ns.Nav.Select(_G.MailworthyMailSend)
        press("MailworthyPadCross")
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        for _, line in ipairs(ns.Log.Lines()) do assert.is_nil(line:find("check error", 1, true), line) end
    end)

    -- Folding windows (operator, 2026-12-03: "all As" on media/collapsible-windows-prototype.html): a folded
    -- window's list isn't on screen, so nothing leaves from it; opened again, what is previewed is what is sent.
    it("a folded window (mouse): nothing is sent from it; opened again, Send mails exactly what it shows", function()
        ns.Fire("MAIL_SHOW")
        mailbox()
        _G.MailworthyMailButton:Click()
        _G.MailworthyMailWindowFold:Click()
        assert.is_false(ns.MailWindow.Frame():IsShown(), "folded: the window is hidden")
        assert.is_false(_G.MailworthyMailSend:IsVisible(), "Send isn't on screen")
        _G.MailworthyMailSend:Click() -- whatever presses it
        WowStub.runTimers()
        assert.equal(0, #WowStub.state.sent, "nothing goes from a folded window")
        assert.is_false(ns.Mailer.Busy())
        _G.MailworthyMailWindowUnfold:Click()
        assert.is_true(ns.MailWindow.Frame():IsVisible())
        local preview = previewed(ns)
        assert.truthy(preview[6515])
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        ns.Fire("MAIL_CLOSED")
    end)

    it("a folded window (controller): R3 folds it, Triangle opens it, Cross on Send mails as previewed", function()
        WowStub.state.gamepadUI = true
        ns.Fire("MAIL_SHOW")
        mailbox()
        WowStub.state.activeFrame = MailFrame
        local watcher = _G.MailworthyPadWatcher
        local function tick() watcher.scripts.OnUpdate(watcher, 0.2) end
        local function press(name)
            WowStub.state.now = WowStub.state.now + 1
            _G[name]:Click()
            tick()
        end
        tick()
        press("MailworthyPadTriangle")
        press("MailworthyPadFold")
        assert.is_false(ns.MailWindow.Frame():IsShown(), "R3 folded it")
        assert.is_nil(WowStub.state.bindings.PAD1, "folded: Cross is the game's again")
        press("MailworthyPadCross")
        WowStub.runTimers()
        assert.equal(0, #WowStub.state.sent, "nothing goes from a folded window")
        press("MailworthyPadTriangle")
        assert.is_true(ns.MailWindow.Frame():IsVisible(), "Triangle opens it again")
        local preview = previewed(ns)
        ns.Nav.Select(_G.MailworthyMailSend)
        press("MailworthyPadCross")
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        for _, line in ipairs(ns.Log.Lines()) do assert.is_nil(line:find("check error", 1, true), line) end
    end)

    it("without Auctionator only unlocked, tradeable white items are mailed", function()
        _G.Auctionator = nil
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.is_nil(preview[6515], "a green stays without prices")
        assert.is_nil(preview[4865], "junk stays without prices")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        for i in ipairs(WowStub.state.sent) do
            for _, it in ipairs(WowStub.state.sentItems[i]) do assert.equal(1, it.quality, "item " .. it.itemID) end
        end
    end)

    it("with Auctionator an unpriced item goes to the bank alt on any launch day; junk and hard keeps stay", function()
        -- Rule changed on purpose (operator, 2026-11-08): "going to the bank alt on no data is better than
        -- holding on the main". Was: an unpriced item stays, except a white trade good in launch days 0-13.
        local function unpricedHardKeeps()
            local locked = WowStub.item(7976, "Plans: Locked Recipe", { quality = 2, sell = 450, class = 9, subclass = 4 })
            WowStub.setBag(1, 4, locked)
            ns.Locks.ToggleItem(7976, locked.hyperlink, "spec")
            WowStub.setBag(2, 5, WowStub.item(7977, "Bound Recipe", { bound = true, quality = 2, sell = 450, class = 9, subclass = 4 }))
        end
        unpricedHardKeeps()
        local launchWeek = WowStub.state.serverTime
        WowStub.state.serverTime = ns.Valuation.LAUNCH_EPOCH + 30 * 86400
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[3928], "an unpriced potion goes to the bank alt")
        assert.equal(BANK_ALT, preview[2318], "an unpriced staple trade good goes, past launch day 13 too")
        assert.is_nil(preview[4865], "unpriced grey junk stays for the vendor")
        assert.is_nil(preview[7976], "a locked unpriced recipe stays")
        assert.is_nil(preview[7977], "a soulbound unpriced recipe stays")
        assert.is_nil(preview[1081], "what a quest needs stays")
        WowStub.state.serverTime = launchWeek
        ns.MailWindow.Refresh()
        preview = previewed(ns)
        assert.equal(BANK_ALT, preview[3928], "launch week the same")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("a stale price (older than 7 days) goes to the bank alt like no price; a hard keep with one still stays", function()
        -- operator, 2026-11-08: "Stale prices go too" (rule changed on purpose; was: it stays)
        local green = WowStub.link(6515, "Spellbinder Robes")
        local stale = { [green] = true, [WowStub.link(2775, "Silver Ore")] = true, [WowStub.link(5022, "Bundle of Letters")] = true }
        Auctionator.API.v1.GetAuctionAgeByItemLink = function(_, l) return stale[l] and 9 or 0 end
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[6515], "the green with a 9-day-old price goes to the bank alt")
        assert.is_nil(preview[2775], "locked, stale: stays")
        assert.is_nil(preview[5022], "a quest item, stale: stays")
        for _, it in ipairs(ns.MailWindow.Result().mail) do
            if it.itemID == 6515 then
                assert.equal("noprice", it.result.route)
                assert.is_nil(it.result.gain, "the old price isn't used")
            end
        end
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("with Auctionator but no bank alt (or skipped): an unpriced item stays, as the rest of its share", function()
        MailworthyDB.bankAlts = {}
        WowStub.setBag(2, 6, WowStub.item(10940, "Strange Dust", { count = 20, sell = 2, class = 7, subclass = 12 }))
        prices[WowStub.link(10940, "Strange Dust")] = 3
        ns.Routes.Add(BOB, ENCHANTING)
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.is_nil(preview[3928], "no bank alt: the unpriced potion stays")
        assert.is_nil(preview[2318], "no bank alt: the unpriced staple stays")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BOB] = true })
    end)

    it("a recipe goes to the friend bound to its profession, unpriced or under the cap; at the cap to the bank alt", function()
        -- operator, 2026-11-08: "recipes should go to their respective profession mappings or default to
        -- the bank alt if no AH data is found"
        local SMITH = "Smith Anvil"
        local hammer = WowStub.item(7975, "Plans: Iridescent Hammer", { quality = 2, sell = 450, class = 9, subclass = 4 })
        local pants = WowStub.item(7978, "Plans: Pricey Pants", { quality = 3, sell = 450, class = 9, subclass = 4 })
        local tailor = WowStub.item(7979, "Pattern: Some Robe", { quality = 2, sell = 450, class = 9, subclass = 2 })
        WowStub.setBag(2, 5, hammer)    -- no auction price
        WowStub.setBag(2, 6, pants)
        prices[pants.hyperlink] = 90000  -- 9g: at or above the 10s default cap
        WowStub.setBag(1, 4, tailor)    -- no Tailoring binding, no price
        ns.Routes.Add(SMITH, 164)
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(SMITH, preview[7975], "the unpriced Blacksmithing recipe goes to the blacksmith friend")
        assert.equal(BANK_ALT, preview[7978], "at or above the cap: the normal rule, the bank alt for the AH")
        assert.equal(BANK_ALT, preview[7979], "no binding for Tailoring, no price: the bank alt")
        prices[pants.hyperlink] = 500  -- 5s: under the cap (10s for a new binding; operator, 2026-11-11)
        ns.MailWindow.Refresh()
        preview = previewed(ns)
        assert.equal(SMITH, preview[7978], "under the cap: the friend")
        -- Codex review: a failed price call mails nothing, a stale price over the cap doesn't reach the friend
        local broken = WowStub.item(7980, "Plans: Broken Lookup", { quality = 2, sell = 450, class = 9, subclass = 4 })
        local old = WowStub.item(7981, "Plans: Old Price", { quality = 3, sell = 450, class = 9, subclass = 4 })
        WowStub.setBag(2, 4, broken)
        WowStub.setBag(2, 3, old)
        prices[old.hyperlink] = 90000
        local v1 = Auctionator.API.v1
        local lookup = v1.GetAuctionPriceByItemLink
        v1.GetAuctionPriceByItemLink = function(c, l)
            if l == broken.hyperlink then error("boom") end
            return lookup(c, l)
        end
        v1.GetAuctionAgeByItemLink = function(_, l) return l == old.hyperlink and 9 or 0 end
        ns.MailWindow.Refresh()
        preview = previewed(ns)
        assert.is_nil(preview[7980], "the price call failed: it stays, binding or not")
        assert.equal(BANK_ALT, preview[7981], "a 9g price 9 days old still caps it: the bank alt, not the friend")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [SMITH] = true })
    end)

    it("a class binding never takes an unpriced item, even one worth disenchanting: it goes to the bank alt", function()
        WowStub.setBag(0, 13, WowStub.item(211234, "Scroll: VOCE WELL", { sell = 15, class = 0 }))
        WowStub.state.itemClasses[211234] = "Mage"
        -- Codex review: a disenchant value alone (route "de") isn't an auction price
        WowStub.setBag(0, 14, WowStub.item(211235, "Mage Robe", { quality = 2, sell = 100, class = 4, level = 20 }))
        WowStub.state.itemClasses[211235] = "Mage"
        _G.DisenchantValueAPI = { GetValue = function(l) return l:find("Mage Robe", 1, true) and 5000 or nil end }
        ns.Routes.Add(BOB, "MAGE")
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[211234])
        assert.equal(BANK_ALT, preview[211235], "disenchant pays, no auction price: the bank alt")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        _G.DisenchantValueAPI = nil
    end)

    it("without a price source a staple trade good goes whatever its quality; other non-white items stay", function()
        _G.Auctionator = nil
        WowStub.setBag(2, 5, WowStub.item(10938, "Lesser Magic Essence", { count = 2, quality = 2, sell = 4, class = 7, subclass = 12 }))
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[10938])
        assert.is_nil(preview[6515], "a green that isn't a staple stays without prices")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        for i in ipairs(WowStub.state.sent) do
            for _, it in ipairs(WowStub.state.sentItems[i]) do
                assert.is_true(it.quality == 1 or ns.Valuation.STAPLES[it.itemID] ~= nil, "item " .. it.itemID)
            end
        end
    end)

    it("TradeSkillMaster alone: its prices count like Auctionator's, an unpriced item stays", function()
        -- AGENTS.md Safety "with Auctionator" = with an auction price source (Prices.Source).
        _G.Auctionator = nil
        useTSM(prices)
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.truthy(preview[6515], "a priced BoE green goes")
        -- operator, 2026-11-08 (rule changed on purpose; was: an unpriced potion stays)
        assert.equal(BANK_ALT, preview[3928], "an unpriced potion goes to the bank alt")
        assert.truthy(preview[2318], "an unpriced staple trade good goes")
        assert.is_nil(preview[4865], "junk without a price stays")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("TradeSkillMaster alone: unpriced items go on any launch day; when its price call fails, they stay", function()
        -- operator, 2026-11-08 (rule changed on purpose; was: past launch day 13 an unpriced item stays)
        _G.Auctionator = nil
        useTSM(prices)
        local launchWeek = WowStub.state.serverTime
        WowStub.state.serverTime = ns.Valuation.LAUNCH_EPOCH + 30 * 86400
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.equal(BANK_ALT, previewed(ns)[2318], "past launch day 13 it goes to the bank alt")
        WowStub.state.serverTime = launchWeek
        ns.MailWindow.Refresh()
        assert.truthy(previewed(ns)[2318], "launch week the same")
        _G.TSM_API.GetCustomPriceValue = function() error("boom") end
        -- and not for a disenchant value either (Codex review, 2026-11-08)
        _G.DisenchantValueAPI = { GetValue = function(l) return l:find("Spellbinder Robes", 1, true) and 50000 or nil end }
        ns.MailWindow.Refresh()
        assert.same({}, previewed(ns), "a failing price call is never 'no price yet': nothing goes")
        _G.DisenchantValueAPI = nil
    end)

    -- operator, 2026-11-17 (rule changed on purpose; was: Auctionator's prices decide, TSM never asked):
    -- "it shouldnt be a fixed rule, it should be whichever addon has the most up to date scan data", per item.
    it("Auctionator and TradeSkillMaster both installed: each item priced by the fresher of the two", function()
        local tsmPrices = {}
        for l in pairs(prices) do tsmPrices[l] = 1 end -- TSM would call everything worthless
        local potion = WowStub.link(3928, "Superior Healing Potion")
        tsmPrices[potion] = 90000 -- and the potion, which Auctionator has no price for, a fortune
        local calls = useTSM(tsmPrices)
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.truthy(preview[6515], "Auctionator's price for the green, scanned today")
        assert.equal(BANK_ALT, preview[3928], "TSM's price for what Auctionator has none for")
        for _, it in ipairs(ns.MailWindow.Result().mail) do
            if it.itemID == 3928 then assert.equal("ah", it.result.route, "priced by TSM") end
        end
        local pricedToday = {}
        for l in pairs(prices) do pricedToday[l:match("item:(%d+)")] = true end
        assert.is_true(#calls > 0, "TSM asked for the potion")
        -- Rule changed on purpose (operator, 2026-11-30, "Every AH verdict"): TSM's other numbers (its market
        -- value, its sale rate) are asked for every item now. Its PRICE still is not, for what Auctionator
        -- priced today: this was "TSM asked for <id>, which Auctionator priced today" for any call at all.
        for _, c in ipairs(calls) do
            if pricedToday[c.id] then
                assert.are_not.equal("DBMinBuyout", c.source, "TSM asked for a price for " .. c.id .. ", which Auctionator priced today")
            end
        end
        for _, it in ipairs(ns.MailWindow.Result().mail) do
            if pricedToday[tostring(it.itemID)] then assert.equal("Auctionator", it.price.source) end
        end
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("both installed: TSM's realm data, fresher than an old Auctionator scan, prices the item; a failing TSM changes nothing", function()
        local api = _G.Auctionator.API.v1
        api.GetAuctionAgeByItemLink = function() return 12 end -- Auctionator last scanned 12 days ago
        _G.TSM_APPHELPER_LOAD_DATA = function() end
        assert.is_true(ns.Prices.WatchTSMData())
        _G.TSM_APPHELPER_LOAD_DATA(ns.Prices.TSM_REALM_TAG, GetRealmName() .. "-" .. UnitFactionGroup("player"),
            "return {downloadTime=" .. (os.time() - 86400) .. ",fields={},data={}}")
        local tsmPrices = {}
        for l, v in pairs(prices) do tsmPrices[l] = v end
        useTSM(tsmPrices)
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.truthy(preview[6515], "the green goes on TSM's day-old price")
        for _, it in ipairs(ns.MailWindow.Result().mail) do
            if it.itemID == 6515 then
                assert.equal("ah", it.result.route, "not 'auction price too old'")
                assert.equal("TSM", it.price.source)
            end
        end
        _G.TSM_API.GetCustomPriceValue = function() error("boom") end
        ns.MailWindow.Refresh()
        for _, it in ipairs(ns.MailWindow.Result().mail) do
            assert.equal("Auctionator", it.price.source, "TSM failing: Auctionator's old prices, as without TSM")
        end
        preview = previewed(ns)
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("a binding: the friend gets their profession's materials, the bank alt the rest, nobody else", function()
        WowStub.setBag(2, 6, WowStub.item(10940, "Strange Dust", { count = 20, sell = 2, class = 7, subclass = 12 }))
        prices[WowStub.link(10940, "Strange Dust")] = 3 -- the rule alone would keep it
        ns.Routes.Add(BOB, ENCHANTING)
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(BOB, preview[10940])
        assert.equal("Send to Roknua, Bob", _G.MailworthyMailSend:GetText())
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
    end)

    -- FirstMail.lua (operator, 2026-12-01): the first mail Mailworthy ever sends a player who isn't one of
    -- this account's carries its note; the bank alt's never does, nor the friend's next one. A first mail
    -- the game refused leaves the friend off the list: the next one carries the note.
    it("a first mail to a friend carries Mailworthy's note, once; the bank alt's never", function()
        WowStub.setBag(2, 6, WowStub.item(10940, "Strange Dust", { count = 20, sell = 2, class = 7, subclass = 12 }))
        prices[WowStub.link(10940, "Strange Dust")] = 3
        ns.Routes.Add(BOB, ENCHANTING)
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns) -- every visit's, for the checks on every mail so far
        _G.MailworthyMailSend:Click()
        WowStub.runTimers() -- the bank alt's mails first, then Bob's: refuse Bob's
        local function toBob() for _, m in ipairs(WowStub.state.sent) do if m.name == BOB then return m end end end
        for _ = 1, 10 do
            if toBob() then break end
            ns.Fire("MAIL_SEND_SUCCESS")
            WowStub.runTimers()
        end
        assert.equal(ns.FirstMail.NOTE, toBob().body, "the first mail to Bob carries the note")
        ns.Fire("MAIL_FAILED")
        assert.is_false(ns.FirstMail.Known(BOB), "a refused mail leaves Bob off the list")
        for _, m in ipairs(WowStub.state.sent) do
            if m.name == BANK_ALT then assert.equal("", m.body, "the bank alt's mail has text") end
        end
        -- The game refused it (gone from the stub's sent list) and gave the stack back: the next visit
        -- sends it again, note included, then never again.
        table.remove(WowStub.state.sent)
        table.remove(WowStub.state.sentItems)
        WowStub.setBag(2, 6, WowStub.item(10940, "Strange Dust", { count = 20, sell = 2, class = 7, subclass = 12 }))
        ns.Fire("MAIL_CLOSED")
        mailbox()
        ns.MailWindow.Show("send")
        for itemID, to in pairs(previewed(ns)) do preview[itemID] = to end
        assert.equal(BOB, preview[10940])
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
        assert.is_true(ns.FirstMail.Known(BOB))
        local before = #WowStub.state.sent
        WowStub.setBag(2, 6, WowStub.item(10940, "Strange Dust", { count = 20, sell = 2, class = 7, subclass = 12 }))
        ns.Fire("MAIL_CLOSED")
        mailbox()
        ns.MailWindow.Show("send")
        assert.equal(BOB, previewed(ns)[10940])
        for itemID, to in pairs(previewed(ns)) do preview[itemID] = to end
        _G.MailworthyMailSend:Click()
        deliver(ns)
        local bob = WowStub.state.sent[#WowStub.state.sent]
        assert.is_true(#WowStub.state.sent > before)
        assert.equal(BOB, bob.name)
        assert.equal("", bob.body, "Bob's second Mailworthy mail has text")
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
    end)

    -- rl-companion, 2026-11-14: Cooking bound to Rok Androl from another alt ("all my characters"), then
    -- Androl at the mailbox: the binding named Androl himself, and every press said "Can't send: a
    -- binding points at this character". On the bound character its materials stay; the rest still goes.
    it("a binding saved for all characters, at the bound character's own mailbox: its items stay, Send works", function()
        WowStub.setBag(2, 6, WowStub.item(10940, "Strange Dust", { count = 20, sell = 2, class = 7, subclass = 12 }))
        prices[WowStub.link(10940, "Strange Dust")] = 3
        local _, realm, faction = ns.Characters.Current()
        MailworthyDB.routes = { [realm .. "|" .. faction] = { { to = ns.PlayerName(), profession = ENCHANTING } } }
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.is_nil(preview[10940], "this character's own binding mailed its materials")
        local stays = false
        for _, it in ipairs(ns.MailWindow.Result().keep) do stays = stays or it.itemID == 10940 end
        assert.is_true(stays, "the bound materials are listed as staying")
        assert.truthy(next(preview), "the bank alt's share is still on the list")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("a bank pin (mouse): the pinned item goes to the bank alt, not to a binding's friend; a pinned hard keep stays", function()
        -- Pins.lua: "always bank this". Junk the rule keeps, a material a binding would take, and three
        -- hard keeps the player pinned by mistake.
        WowStub.setBag(2, 6, WowStub.item(10940, "Strange Dust", { count = 20, sell = 2, class = 7, subclass = 12 }))
        prices[WowStub.link(10940, "Strange Dust")] = 3
        ns.Routes.Add(BOB, ENCHANTING)
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.is_nil(previewed(ns)[4865], "junk stays until it is pinned")
        assert.equal(BOB, previewed(ns)[10940], "the binding takes the dust until it is pinned")
        WowStub.state.mods = { alt = true, ctrl = true }
        for _, at in ipairs({ { 0, 7 }, { 2, 6 }, { 0, 1 }, { 0, 3 }, { 0, 4 } }) do -- pelt, dust, Hearthstone, quest item, locked ore
            -- This build's own click handler: the global hook is shared by every addon load in this file.
            ns.Pins.OnModifiedItemClick("link", WowStub.itemLocation(at[1], at[2]))
        end
        WowStub.state.mods = {}
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[4865], "the pinned junk goes to the bank alt")
        assert.equal(BANK_ALT, preview[10940], "the pinned dust goes to the bank alt, not to the friend")
        assert.is_nil(preview[6948], "a pinned soulbound item stays")
        assert.is_nil(preview[5022], "a pinned quest item stays")
        assert.is_nil(preview[2775], "a pinned locked item stays")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("a bank pin (controller): R3 on the selected bag item, then Send mails it as previewed", function()
        WowStub.state.gamepadUI = true
        ns.Fire("MAIL_SHOW")
        mailbox()
        local watcher = _G.MailworthyPadWatcher
        local function tick() watcher.scripts.OnUpdate(watcher, 0.2) end
        local function press(name)
            WowStub.state.now = WowStub.state.now + 1
            _G[name]:Click()
            tick()
        end
        WowStub.state.activeFrame = ContainerFrameCombinedBags
        tick()
        assert.equal("CLICK MailworthyPadPin:LeftButton", WowStub.state.bindings.PADRSTICK, "R3 isn't bound in the bags")
        WowStub.state.navButton = WowStub.itemButton(0, 7) -- Ruined Pelt: junk, stays by the rule
        press("MailworthyPadPin")
        WowStub.state.activeFrame = MailFrame
        tick()
        press("MailworthyPadTriangle")
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[4865], "the pinned junk goes to the bank alt")
        ns.Nav.Select(_G.MailworthyMailSend)
        press("MailworthyPadCross")
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("a bank pin without Auctionator: the pinned green and junk go to the bank alt; unpinned, they stay", function()
        -- Rule changed on purpose (operator, 2026-11-13: "Pins override them"): a pin overrides the
        -- no-price-source rule (whites and staples only) and grey junk staying; never a hard keep.
        _G.Auctionator = nil
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.is_nil(previewed(ns)[6515], "a green stays without prices until it is pinned")
        assert.is_nil(previewed(ns)[4865], "junk stays without prices until it is pinned")
        for _, id in ipairs({ 6515, 4865, 6948, 2775 }) do -- the green, junk, the Hearthstone, the locked ore
            ns.Pins.Set(id, WowStub.link(id, "item " .. id), ns.Pins.BANK, "spec")
        end
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[6515], "the pinned green goes to the bank alt")
        assert.equal(BANK_ALT, preview[4865], "the pinned junk goes to the bank alt")
        assert.is_nil(preview[6948], "a pinned soulbound item stays")
        assert.is_nil(preview[2775], "a pinned locked item stays")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("bank-here pins (Settings > Pinned items, per character): pinned items stay, the rest goes; switched back, they go", function()
        -- Operator, 2026-11-13: Ctrl+Alt+click's pin either goes to the bank alt (BA) or stays to bank here (BH).
        WowStub.setBag(2, 6, WowStub.item(10940, "Strange Dust", { count = 20, sell = 2, class = 7, subclass = 12 }))
        prices[WowStub.link(10940, "Strange Dust")] = 3
        ns.Routes.Add(BOB, ENCHANTING)
        ns.Pins.Set(4865, WowStub.link(4865, "Ruined Pelt"), ns.Pins.BANK, "spec")
        ns.Pins.Set(10940, WowStub.link(10940, "Strange Dust"), ns.Pins.BANK, "spec")
        ns.SettingsUI.Show()
        _G.MailworthySettingsPins:Click() -- by mouse: bank here on this character
        assert.equal(ns.Pins.HERE, ns.Pins.Mode())
        ns.SettingsUI.Frame():Hide()
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.is_nil(preview[4865], "the pinned junk stays, to bank here")
        assert.is_nil(preview[10940], "the pinned dust stays: not to the bank alt, not to the binding's friend")
        assert.equal(BANK_ALT, preview[2770], "the rest goes as usual")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        assert.is_true(WowStub.state.bags[0][7] ~= nil, "the pelt is still in the bags")
        -- Switched back (BA): the pins go to the bank alt again.
        ns.Pins.SetMode(ns.Pins.BANK, "spec")
        mailbox()
        _G.MailworthyMailButton:Click()
        preview = previewed(ns)
        assert.equal(BANK_ALT, preview[4865], "pins go to the bank alt again (its preview; one send per case)")
        assert.equal(BANK_ALT, preview[10940])
    end)

    it("a bank pin on what this character's profession uses: the pin wins (warned once), it goes to the bank alt", function()
        -- Operator, 2026-11-13: "a bank pin is a hard decision by the user and needs to be honored".
        WowStub.state.professions = { { index = 1, name = "Enchanting", rank = 60, maxRank = 150, skillLine = ENCHANTING } }
        WowStub.setBag(2, 6, WowStub.item(10940, "Strange Dust", { count = 20, sell = 2, class = 7, subclass = 12 }))
        prices[WowStub.link(10940, "Strange Dust")] = 300
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.is_nil(previewed(ns)[10940], "kept for this character's Enchanting until it is pinned")
        ns.Pins.Set(10940, WowStub.link(10940, "Strange Dust"), ns.Pins.BANK, "spec")
        assert.is_true(ns.PinWarning.Frame():IsShown(), "the warning")
        _G.MailworthyPinWarningOK:Click()
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[10940], "the pin wins")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("a vendor pin: the pinned items never leave, priced, soulbound or wanted by a binding", function()
        -- shindo107's feat/vendor-pin: "always vendor this". A green the rule would mail for the auction
        -- house, a soulbound green, and a material a binding would take: all three stay, tagged V.
        WowStub.setBag(2, 6, WowStub.item(10940, "Strange Dust", { count = 20, sell = 2, class = 7, subclass = 12 }))
        prices[WowStub.link(10940, "Strange Dust")] = 3
        ns.Routes.Add(BOB, ENCHANTING)
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.equal(BANK_ALT, previewed(ns)[6515], "the green goes until it is pinned")
        for _, pin in ipairs({ { 6515, "Spellbinder Robes" }, { 6125, "Brawler's Pants" }, { 10940, "Strange Dust" } }) do
            ns.Pins.Set(pin[1], WowStub.link(pin[1], pin[2]), ns.Pins.VENDOR, "spec")
        end
        local preview = previewed(ns)
        assert.is_nil(preview[6515], "the vendor-pinned green stays")
        assert.is_nil(preview[6125], "the vendor-pinned soulbound green stays")
        assert.is_nil(preview[10940], "the vendor-pinned dust stays: the binding doesn't take it")
        local tagged = {}
        for _, it in ipairs(ns.MailWindow.Result().keep) do tagged[it.itemID] = ns.BankAlt.Verdict(it) end
        assert.equal("v", tagged[6515])
        assert.equal("v", tagged[6125])
        assert.equal("v", tagged[10940])
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("no bank alt: a pinned item stays in the bags like the rest of the bank alt's share", function()
        MailworthyDB.bankAlts = {}
        ns.Pins.Set(4865, WowStub.link(4865, "Ruined Pelt"), ns.Pins.BANK, "spec")
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.equal(0, #ns.MailWindow.Result().mail, "nobody to mail to")
        _G.MailworthyMailSend:Click()
        WowStub.runTimers()
        assert.equal(0, #WowStub.state.sent)
    end)

    it("a class binding: the mage friend gets the mage-only scroll, the bank alt the rest, nobody else", function()
        -- operator, 2026-11-08: "this is a mage only item, id like to be able to friend mail these types of items too"
        WowStub.setBag(0, 13, WowStub.item(211234, "Scroll: VOCE WELL", { sell = 15, class = 0 }))
        prices[WowStub.link(211234, "Scroll: VOCE WELL")] = 100
        WowStub.state.itemClasses[211234] = "Mage"
        WowStub.state.itemClasses[6515] = "Paladin" -- another class's item: not the mage's
        ns.Routes.Add(BOB, "MAGE")
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(BOB, preview[211234])
        assert.equal(BANK_ALT, preview[6515])
        assert.equal("Send to Roknua, Bob", _G.MailworthyMailSend:GetText())
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
    end)

    -- A CurseForge comment and the operator, 2026-11-20: "Lock boxes can route to rouges for training
    -- ... comprehension items to mages(class specific profession)"; "Like profession mats".
    local function classSkillItems()
        local S = WowStub.state
        WowStub.setBag(0, 13, WowStub.item(4634, "Iron Lockbox", { quality = 2, sell = 0, class = 15 })) -- no price
        S.tooltipLines[4634] = { "Locked", "Requires Lockpicking (70)" }
        WowStub.setBag(0, 14, WowStub.item(211234, "Scroll: VOCE WELL", { quality = 2, sell = 15, class = 0 })) -- no price
        S.itemClasses[211234] = "Mage"
        S.tooltipLines[211234] = { "Requires Comprehension (15)" }
        -- a lockbox the player locked, a soulbound one, and one already picked (unlocked)
        WowStub.setBag(0, 16, WowStub.item(7976, "Plans: Locked Recipe", { quality = 2, sell = 0, class = 15 }))
        S.tooltipLines[7976] = { "Locked", "Requires Lockpicking (1)" }
        ns.Locks.ToggleItem(7976, WowStub.link(7976, "Plans: Locked Recipe"), "spec")
        WowStub.setBag(0, 17, WowStub.item(7977, "Bound Recipe", { quality = 2, sell = 0, class = 15, bound = true }))
        S.tooltipLines[7977] = { "Locked", "Requires Lockpicking (1)" }
        WowStub.setBag(0, 18, WowStub.item(5758, "Mithril Lockbox", { quality = 2, sell = 0, class = 15 }))
        S.tooltipLines[5758] = { "Locked", "Requires Lockpicking (175)" }
        S.opened["0:18"] = true
    end

    it("a class binding's skill items (mouse): lockboxes to the rogue, Comprehension scrolls to the mage, unpriced too", function()
        local ROGUE, MAGE = BOB, "Sadie Ember"
        classSkillItems()
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[4634], "no binding: the normal rule, as before")
        assert.equal(BANK_ALT, preview[211234])
        ns.Routes.Add(ROGUE, "ROGUE")
        ns.Routes.Add(MAGE, "MAGE")
        ns.MailWindow.Refresh()
        preview = previewed(ns)
        assert.equal(ROGUE, preview[4634], "a locked lockbox with no auction price: the rogue")
        assert.equal(MAGE, preview[211234], "a Comprehension scroll with no auction price: the mage")
        assert.equal(BANK_ALT, preview[5758], "already unlocked: it trains nobody, the normal rule")
        assert.is_nil(preview[7976], "locked by the player: it stays")
        assert.is_nil(preview[7977], "soulbound: it stays")
        assert.equal(BANK_ALT, preview[6515], "a plain green: not a class skill's item")
        local shown = {} -- every recipient is on a "To:" line before Send (AGENTS.md Safety)
        for _, to in ipairs(ns.MailWindow.Result().totals.recipients) do shown[to == "" and BANK_ALT or to] = true end
        assert.same({ [BANK_ALT] = true, [ROGUE] = true, [MAGE] = true }, shown)
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [ROGUE] = true, [MAGE] = true })
    end)

    it("a class binding's skill items without Auctionator (controller): the green lockbox goes to the rogue, other greens stay", function()
        _G.Auctionator = nil
        classSkillItems()
        ns.Routes.Add(BOB, "ROGUE")
        WowStub.state.gamepadUI = true
        ns.Fire("MAIL_SHOW")
        mailbox()
        WowStub.state.activeFrame = MailFrame
        local watcher = _G.MailworthyPadWatcher
        local function tick() watcher.scripts.OnUpdate(watcher, 0.2) end
        local function press(name)
            WowStub.state.now = WowStub.state.now + 1
            _G[name]:Click()
            tick()
        end
        tick()
        press("MailworthyPadTriangle")
        local preview = previewed(ns)
        assert.equal(BOB, preview[4634])
        assert.is_nil(preview[211234], "no mage binding, no price source: the green scroll stays")
        assert.is_nil(preview[5758], "already unlocked: a green with no price source stays")
        assert.is_nil(preview[6515], "a green with no price source stays")
        assert.is_nil(preview[7976])
        assert.is_nil(preview[7977])
        ns.Nav.Select(_G.MailworthyMailSend)
        press("MailworthyPadCross")
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
    end)

    it("a rogue at the mailbox: its own locked lockboxes stay, a binding to another rogue or not; the rest goes", function()
        WowStub.state.class = { "Rogue", "ROGUE", 4 }
        classSkillItems()
        ns.Routes.Add(BOB, "ROGUE")
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.is_nil(preview[4634], "me first: this rogue's own lockbox stays")
        assert.equal(BANK_ALT, preview[211234], "a mage's scroll: the normal rule")
        assert.equal(BANK_ALT, preview[2770])
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    -- Rule added on purpose (operator, 2026-12-02: "i just set up shaman item routing to a player and fish oil
    -- (shaman reagent) isnt being routed", "this type of reagent routing should be applied to all classes";
    -- picks 4A, 5A, 6A on media/vendor-dock-prototype.html): a class binding takes its class's reagents like
    -- its class skill's items, and a character of that class keeps its own.
    local function reagents()
        WowStub.setBag(0, 19, WowStub.item(17058, "Fish Oil", { count = 14, sell = 7, class = 5 }))
        WowStub.setBag(0, 20, WowStub.item(17030, "Ankh", { count = 2, sell = 50, class = 5 })) -- no price
    end

    it("a class binding's reagents (mouse): Fish Oil and an unpriced Ankh to the shaman, previewed and sent", function()
        local SHAMAN = "Sham Bie"
        reagents()
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[17058], "no binding: the normal rule, as before")
        ns.Routes.Add(SHAMAN, "SHAMAN")
        ns.MailWindow.Refresh()
        preview = previewed(ns)
        assert.equal(SHAMAN, preview[17058], "Fish Oil: the shaman")
        assert.equal(SHAMAN, preview[17030], "an Ankh with no auction price: the shaman")
        assert.equal(BANK_ALT, preview[2770], "what isn't a shaman's: as before")
        local shown = {} -- every recipient is on a "To:" line before Send (AGENTS.md Safety)
        for _, to in ipairs(ns.MailWindow.Result().totals.recipients) do shown[to == "" and BANK_ALT or to] = true end
        assert.same({ [BANK_ALT] = true, [SHAMAN] = true }, shown)
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [SHAMAN] = true })
    end)

    it("a shaman at the mailbox (controller): its own reagents stay, a binding to another shaman or not", function()
        WowStub.state.class = { "Shaman", "SHAMAN", 7 }
        reagents()
        ns.Routes.Add(BOB, "SHAMAN")
        WowStub.state.gamepadUI = true
        ns.Fire("MAIL_SHOW")
        mailbox()
        WowStub.state.activeFrame = MailFrame
        local watcher = _G.MailworthyPadWatcher
        local function tick() watcher.scripts.OnUpdate(watcher, 0.2) end
        local function press(name)
            WowStub.state.now = WowStub.state.now + 1
            _G[name]:Click()
            tick()
        end
        tick()
        press("MailworthyPadTriangle")
        local preview = previewed(ns)
        assert.is_nil(preview[17058], "me first: this shaman's own Fish Oil stays")
        assert.is_nil(preview[17030], "and its Ankh")
        assert.equal(BANK_ALT, preview[2770])
        ns.Nav.Select(_G.MailworthyMailSend)
        press("MailworthyPadCross")
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    -- A tester, 2026-12-03: "still not seeing potions binding options" (Greater Mana Potion x2 and Mana
    -- Potion x2 went to the auction house, six locked Greater Healing Potions stayed). The operator's picks
    -- the same day (media/potions-binding-prototype.html, 1A to 5A): a potions binding takes Classic's
    -- healing or mana potions like a profession's materials, to the player named. One binding per kind
    -- (operator, 2026-12-04: "i want separate bindings for healing and mana potions": two rows replace
    -- the one, no Mana potions row for a warrior or a rogue): these cases make both where one was made.
    local function potions()
        local function put(slot, it, price)
            WowStub.setBag(0, slot, it)
            if price then prices[it.hyperlink] = price end
        end
        put(16, WowStub.item(6149, "Greater Mana Potion", { count = 2, sell = 120, class = 0 }), 600)
        put(17, WowStub.item(3827, "Mana Potion", { count = 2, sell = 120, class = 0 }), 550)
        put(18, WowStub.item(1710, "Greater Healing Potion", { count = 6, sell = 125, class = 0 }), 500)
        ns.Locks.ToggleItem(1710, WowStub.link(1710, "Greater Healing Potion"), "spec")
    end

    --- The friends window's step 2 row for a kind of potions ("healing" / "mana"), for the picked player.
    local function potionsRow(kind)
        for i, o in ipairs(ns.RoutesUI.Options(ns.RoutesUI.Picked())) do
            if o.potions == kind then return _G["MailworthyFriendsProfession" .. i] end
        end
    end

    it("potions bindings (mouse): made in the friends window, the potions go to the player, the locked ones stay", function()
        WowStub.state.guild = { clubId = 7, members = { { name = BOB, level = 30, online = true, classID = 2 } } }
        potions()
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[6149], "no binding: the normal rule, as before")
        assert.is_nil(preview[1710], "locked")
        ns.RoutesUI.Show()
        _G.MailworthyFriendsAdd:Click()
        _G.MailworthyFriendsPick2:Click() -- 1 is you
        local row = potionsRow("healing")
        assert.equal("Healing potions", row:GetText())
        row:Click()
        ns.MailWindow.Refresh()
        preview = previewed(ns)
        assert.equal(BOB, preview[3928], "Healing potions bound: the healing potion goes to the player")
        assert.equal(BANK_ALT, preview[6149], "and the mana potions don't: the normal rule")
        assert.equal(BANK_ALT, preview[3827])
        _G.MailworthyFriendsAdd:Click()
        _G.MailworthyFriendsPick2:Click()
        row = potionsRow("mana")
        assert.equal("Mana potions", row:GetText())
        row:Click()
        ns.RoutesUI.Frame():Hide()
        ns.MailWindow.Refresh()
        preview = previewed(ns)
        assert.equal(BOB, preview[6149], "Greater Mana Potion: the player")
        assert.equal(BOB, preview[3827], "Mana Potion: the player")
        assert.equal(BOB, preview[3928], "a healing potion with no auction price: the player")
        assert.is_nil(preview[1710], "the locked Greater Healing Potions stay")
        assert.equal(BANK_ALT, preview[2770], "what is no potion: as before")
        local shown = {} -- every recipient is on a "To:" line before Send (AGENTS.md Safety)
        for _, to in ipairs(ns.MailWindow.Result().totals.recipients) do shown[to == "" and BANK_ALT or to] = true end
        assert.same({ [BANK_ALT] = true, [BOB] = true }, shown)
        local lines = table.concat(ns.MailWindow.Texts().to, "\n") -- the lines as the window drew them
        assert.truthy(lines:find("Bob", 1, true), "Bob has no To: line: " .. lines)
        assert.truthy(lines:find("Healing potions", 1, true), "the To: line doesn't say Bob gets healing potions: " .. lines)
        assert.truthy(lines:find("Mana potions", 1, true), "the To: line doesn't say Bob gets mana potions: " .. lines)
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
    end)

    it("healing potions to one player, mana potions to another (mouse): each to its own, both shown before Send", function()
        local CAROL = "Carol Healer"
        WowStub.state.guild = { clubId = 7, members = { { name = BOB, level = 30, online = true, classID = 1 },
            { name = CAROL, level = 30, online = true, classID = 5 } } }
        potions()
        mailbox()
        _G.MailworthyMailButton:Click()
        ns.RoutesUI.Show()
        _G.MailworthyFriendsAdd:Click()
        _G.MailworthyFriendsPick2:Click() -- Bob, a warrior
        assert.equal(BOB, ns.RoutesUI.Picked().name)
        assert.is_nil(potionsRow("mana"), "a warrior is offered no Mana potions")
        potionsRow("healing"):Click()
        _G.MailworthyFriendsAdd:Click()
        _G.MailworthyFriendsPick3:Click() -- Carol, a priest
        assert.equal(CAROL, ns.RoutesUI.Picked().name)
        potionsRow("mana"):Click()
        ns.RoutesUI.Frame():Hide()
        ns.MailWindow.Refresh()
        local preview = previewed(ns)
        assert.equal(CAROL, preview[6149], "Greater Mana Potion: the Mana potions binding's player")
        assert.equal(CAROL, preview[3827])
        assert.equal(BOB, preview[3928], "the healing potion: the Healing potions binding's player")
        assert.is_nil(preview[1710], "the locked Greater Healing Potions stay")
        assert.equal(BANK_ALT, preview[2770], "what is no potion: as before")
        local shown = {}
        for _, to in ipairs(ns.MailWindow.Result().totals.recipients) do shown[to == "" and BANK_ALT or to] = true end
        assert.same({ [BANK_ALT] = true, [BOB] = true, [CAROL] = true }, shown)
        local lines = table.concat(ns.MailWindow.Texts().to, "\n")
        assert.truthy(lines:find("Bob", 1, true), "Bob has no To: line: " .. lines)
        assert.truthy(lines:find("Carol", 1, true), "Carol has no To: line: " .. lines)
        assert.truthy(lines:find("Healing potions", 1, true), "no To: line says who gets the healing potions: " .. lines)
        assert.truthy(lines:find("Mana potions", 1, true), "no To: line says who gets the mana potions: " .. lines)
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true, [CAROL] = true })
    end)

    it("potions bindings (controller): Cross on each row binds; a pinned potion and a failed price call never go", function()
        WowStub.state.guild = { clubId = 7, members = { { name = BOB, level = 30, online = true, classID = 2 } } }
        potions()
        -- A bank pin on the Mana Potion (it goes to the bank alt), and a price call that fails for the
        -- unpriced healing potion (it stays): a binding takes neither.
        ns.Pins.Set(3827, WowStub.link(3827, "Mana Potion"), ns.Pins.BANK, "spec")
        local failing = WowStub.link(3928, "Superior Healing Potion")
        Auctionator.API.v1.GetAuctionPriceByItemLink = function(_, l)
            if l == failing then error("boom") end
            return prices[l]
        end
        WowStub.state.gamepadUI = true
        ns.Fire("MAIL_SHOW")
        mailbox()
        WowStub.state.activeFrame = MailFrame
        local watcher = _G.MailworthyPadWatcher
        local function tick() watcher.scripts.OnUpdate(watcher, 0.2) end
        local function press(name)
            WowStub.state.now = WowStub.state.now + 1
            _G[name]:Click()
            tick()
        end
        tick()
        press("MailworthyPadTriangle")
        assert.equal(BANK_ALT, previewed(ns)[6149], "no binding yet")
        ns.RoutesUI.Show(ns.MailWindow.Frame())
        tick()
        for n, kind in ipairs({ "healing", "mana" }) do
            ns.Nav.Select(_G.MailworthyFriendsAdd)
            press("MailworthyPadCross")
            ns.Nav.Select(_G.MailworthyFriendsPick2)
            press("MailworthyPadCross")
            local row = assert(potionsRow(kind), "no " .. kind .. " potions row")
            local reachable = false
            for _, c in ipairs(ns.Nav.Candidates()) do reachable = reachable or c.button == row end
            assert.is_true(reachable, "the " .. kind .. " potions row isn't a controller target")
            ns.Nav.Select(row)
            press("MailworthyPadCross")
            assert.equal(kind, ns.Routes.List()[n].potions, "Cross on the row made the binding")
            assert.equal(BOB, ns.Routes.List()[n].to)
        end
        assert.equal(2, ns.Routes.Count())
        ns.Nav.Select(_G.MailworthyFriendsDone)
        press("MailworthyPadCross")
        tick()
        local preview = previewed(ns)
        assert.equal(BOB, preview[6149], "Greater Mana Potion: the player")
        assert.equal(BANK_ALT, preview[3827], "bank-pinned: the bank alt, not the binding's player")
        assert.is_nil(preview[3928], "its price call failed: it stays")
        assert.is_nil(preview[1710], "locked: it stays")
        ns.Nav.Select(_G.MailworthyMailSend)
        press("MailworthyPadCross")
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
    end)

    it("potions bindings naming this character, and one to a warrior: its potions stay, mana potions go the normal way", function()
        potions()
        local mine = assert(ns.Routes.Add(ns.PlayerName(), ns.Routes.POTIONS.healing))
        local mana = assert(ns.Routes.Add(ns.PlayerName(), ns.Routes.POTIONS.mana))
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.is_nil(preview[6149], "bound to this character: they stay")
        assert.is_nil(preview[3928])
        ns.Routes.Remove(mine.key)
        ns.Routes.Remove(mana.key)
        assert(ns.Routes.Add(BOB, ns.Routes.POTIONS.healing, { class = "WARRIOR" }))
        assert.is_nil(ns.Routes.Add(BOB, ns.Routes.POTIONS.mana, { class = "WARRIOR" }), "no Mana potions binding for a warrior")
        assert.equal(1, ns.Routes.Count())
        ns.MailWindow.Refresh()
        preview = previewed(ns)
        assert.equal(BANK_ALT, preview[6149], "a warrior has no mana: the normal rule")
        assert.equal(BANK_ALT, preview[3827])
        assert.equal(BOB, preview[3928], "the healing potion: the warrior")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
    end)

    -- Keep my best bandage and potions (BestKeep.lua; operator, 2026-12-06: "keep the highest level bandage
    -- in the inventory, but V the rest ... most people keep at least 1 stack of the highest level bandage
    -- they can use", then "the same logic should apply for health and mana potions, if the class of the
    -- player can use mana"; picks: every stack of it, me first before a potions binding, a Settings toggle).
    -- Rule changed on purpose: before, nothing kept a bandage or a potion but the lock (pick 3A,
    -- 2026-12-03), and a potions binding took every potion of its kind.
    local function best()
        local function put(slot, it, price)
            WowStub.setBag(0, slot, it)
            if price then prices[it.hyperlink] = price end
        end
        -- This level 8 paladin, with First Aid 60: it can use a Wool Bandage (50), not a Heavy Wool one
        -- (75); it can drink a Lesser Healing Potion (3) and a Minor Mana Potion (5). Each is priced far
        -- over what a vendor pays: without the keep every one would go to the bank alt to be listed (the
        -- potions under a binding's 10s cap, so a potions binding takes them).
        local S = WowStub.state
        S.professions[#S.professions + 1] = { index = 9, name = "First Aid", rank = 60, maxRank = 75, skillLine = 129 }
        put(13, WowStub.item(3530, "Wool Bandage", { count = 20, sell = 28, class = 0 }), 9000)
        put(14, WowStub.item(3530, "Wool Bandage", { count = 20, sell = 28, class = 0 }))
        put(16, WowStub.item(1251, "Linen Bandage", { count = 20, sell = 10, class = 0 }), 9000)
        put(17, WowStub.item(3531, "Heavy Wool Bandage", { count = 20, sell = 57, class = 0 }), 9000)
        put(18, WowStub.item(858, "Lesser Healing Potion", { count = 5, sell = 25, class = 0 }), 800)
        put(19, WowStub.item(118, "Minor Healing Potion", { count = 5, sell = 5, class = 0 }), 600)
        put(20, WowStub.item(2455, "Minor Mana Potion", { count = 5, sell = 5, class = 0 }), 600)
    end
    local function staying(itemID)
        for _, it in ipairs(ns.MailWindow.Result().keep) do
            if it.itemID == itemID then return it end
        end
    end
    --- Stacks of `itemID` in the mails that went, and how many of them in all.
    local function mailed(itemID)
        local stacks, count = 0, 0
        for _, items in ipairs(WowStub.state.sentItems) do
            for _, it in ipairs(items) do
                if it.itemID == itemID then stacks, count = stacks + 1, count + it.count end
            end
        end
        return stacks, count
    end

    it("the best bandage and potions stay (mouse): every stack of the best one, the lower ones go, exactly that is sent", function()
        best()
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.is_nil(preview[3530], "the best bandage it can use stays")
        assert.equal(40, staying(3530).count, "both stacks of it")
        assert.equal("best", staying(3530).result.kind, "kept as the best one it can use (not a hard keep)")
        assert.is_nil(preview[858], "the best healing potion it can drink stays")
        assert.equal("best", staying(858).result.kind)
        assert.is_nil(preview[2455], "a paladin has mana: its best mana potion stays")
        assert.equal(BANK_ALT, preview[1251], "the lower bandage: the normal rule, as before")
        assert.equal(BANK_ALT, preview[3531], "a bandage it can't use yet (First Aid 75): the normal rule")
        assert.equal(BANK_ALT, preview[118], "the lower healing potion: the normal rule")
        assert.equal(BANK_ALT, preview[3928], "a potion it can't drink yet, unpriced: the bank alt, as before")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        for _, id in ipairs({ 3530, 858, 2455 }) do assert.equal(0, (mailed(id)), id .. " left the bags") end
        assert.equal(1, (mailed(1251)))
    end)

    it("the best potions and potions bindings (mouse): me first, the player gets the lower ones; the row sends the best", function()
        best()
        assert(ns.Routes.Add(BOB, ns.Routes.POTIONS.healing, { class = "PALADIN" }))
        assert(ns.Routes.Add(BOB, ns.Routes.POTIONS.mana, { class = "PALADIN" }))
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.is_nil(preview[858], "me first: the best healing potion stays, binding or not")
        assert.is_nil(preview[2455], "and the best mana potion")
        assert.equal(BOB, preview[118], "the lower healing potion: the binding's player")
        assert.equal(BOB, preview[3928], "one it can't drink yet: the binding's player, as before")
        assert.is_nil(preview[3530], "no binding takes a bandage; the best one stays")
        -- the row's switch (this visit): Me, then the binding's player
        assert.equal("Me", ns.MailWindow.PickText(858))
        assert.truthy(ns.MailWindow.PickFor(858), "the kept potion's row has its switch")
        ns.MailWindow.PickFor(858):Click()
        preview = previewed(ns)
        assert.equal(BOB, preview[858], "my click wins: shown going to Bob before Send")
        assert.is_nil(preview[2455], "the one not clicked still stays")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
        assert.equal(0, (mailed(2455)))
        ns.Fire("MAIL_CLOSED")
        assert.is_nil(ns.Routes.Picked(WowStub.link(858, "Lesser Healing Potion")), "the click lasts one mailbox visit")
    end)

    it("the best potions (controller): they stay; Square on the row sends one to the binding's player, Cross sends as previewed", function()
        best()
        assert(ns.Routes.Add(BOB, ns.Routes.POTIONS.healing, { class = "PALADIN" }))
        WowStub.state.gamepadUI = true
        ns.Fire("MAIL_SHOW")
        mailbox()
        local watcher = _G.MailworthyPadWatcher
        local function tick() watcher.scripts.OnUpdate(watcher, 0.2) end
        local function press(name)
            WowStub.state.now = WowStub.state.now + 1
            _G[name]:Click()
            tick()
        end
        WowStub.state.activeFrame = MailFrame
        tick()
        press("MailworthyPadTriangle")
        assert.is_nil(previewed(ns)[858], "the best healing potion stays")
        assert.is_nil(previewed(ns)[3530], "the best bandage stays")
        assert.equal(BOB, previewed(ns)[118])
        local row = assert(ns.MailWindow.RowFor(858), "the kept potion's row isn't shown")
        local reachable = false
        for _, c in ipairs(ns.Nav.Candidates()) do reachable = reachable or c.button == row end
        assert.is_true(reachable, "the kept potion's row isn't a controller target")
        ns.Nav.Select(row)
        press("MailworthyPadSquare")
        local preview = previewed(ns)
        assert.equal(BOB, preview[858], "Square on the row: the binding's player")
        assert.is_nil(preview[3530])
        ns.Nav.Select(_G.MailworthyMailSend)
        press("MailworthyPadCross")
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
        assert.equal(0, (mailed(3530)))
    end)

    it("the best bandage and potions: a lock still wins; switched off in Settings, everything goes as before", function()
        best()
        assert(ns.Routes.Add(BOB, ns.Routes.POTIONS.healing, { class = "PALADIN" }))
        ns.Locks.ToggleItem(2455, WowStub.link(2455, "Minor Mana Potion"), "spec")
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.is_nil(previewed(ns)[858])
        assert.is_nil(previewed(ns)[3530])
        ns.SettingsUI.Show()
        assert.equal("Keep my best bandage and potions: on", _G.MailworthySettingsBest:GetText())
        _G.MailworthySettingsBest:Click()
        assert.equal("Keep my best bandage and potions: off", _G.MailworthySettingsBest:GetText())
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[3530], "off: the bandage to the bank alt for the auction house, as before")
        assert.equal(BOB, preview[858], "off: the binding takes every healing potion, as before")
        assert.equal(BOB, preview[118])
        assert.is_nil(preview[2455], "locked: it stays, keep or no keep")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
        assert.equal(2, (mailed(3530)), "both stacks")
        assert.equal(0, (mailed(2455)))
    end)

    it("two bindings on one material: lowest skill first, and a recipient that changes after the preview holds Send", function()
        -- operator, 2026-11-07: Blacksmithing and Engineering both take metal and stone, "Lowest skill
        -- first". Codex review: a skill heard between the preview and Send must not move mail unseen.
        local SMITH, ENGINEER = "Smith Anvil", "Jold Ark"
        WowStub.state.guild = { clubId = 7, name = "Bank Of Azeroth", members = {
            { name = SMITH, online = true, professions = { 164 }, ranks = { 60 } },
            { name = ENGINEER, online = true, professions = { 202 }, ranks = { 100 } } } }
        ns.Routes.Add(SMITH, 164)
        ns.Routes.Add(ENGINEER, 202)
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.equal(SMITH, previewed(ns)[2770], "Copper Ore: the blacksmith (60) is lower than the engineer (100)")
        WowStub.state.guild.members[1].ranks = { 110 } -- the roster updates; the window hasn't redrawn
        _G.MailworthyMailSend:Click()
        assert.is_false(ns.Mailer.Busy(), "nothing goes while a recipient differs from the list shown")
        WowStub.runTimers()
        assert.equal(0, #WowStub.state.sent)
        assert.truthy(table.concat(WowStub.printed, "\n"):find("Not sent: Copper Ore now goes to Jold instead of Smith", 1, true))
        local preview = previewed(ns)
        assert.equal(ENGINEER, preview[2770], "the list now shows the engineer")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [ENGINEER] = true })
    end)

    -- The question about a barely trained profession (operator, 2026-12-23, pick "Ask once at the mailbox"):
    -- no new recipient or send path, it sets that profession's Here | Alt | Off as Settings does.
    describe("a profession trained only for a quest", function()
        local LINEN, MEAT, ORE = 2589, 2672, 2770
        before_each(function()
            WowStub.state.professions = {
                { index = 1, name = "Blacksmithing", rank = 60, maxRank = 75, skillLine = 164 },
                { index = 2, name = "First Aid", rank = 5, maxRank = 75, skillLine = 129 } }
            local cloth = WowStub.item(LINEN, "Linen Cloth", { count = 20, sell = 13, class = 7, subclass = 5 })
            WowStub.setBag(0, 16, cloth)
            prices[cloth.hyperlink] = 9000
        end)

        it("unanswered nothing changes; Off (mouse) lets its meat go and the real profession still keeps its ore", function()
            WowStub.state.professions[2] = { index = 2, name = "Cooking", rank = 1, maxRank = 75, skillLine = 185 }
            local meat = WowStub.item(MEAT, "Stringy Wolf Meat", { count = 10, sell = 4, class = 7, subclass = 8 })
            WowStub.setBag(0, 16, meat)
            prices[meat.hyperlink] = 9000
            mailbox()
            _G.MailworthyMailButton:Click()
            local preview = previewed(ns)
            assert.is_nil(preview[MEAT], "asked, not answered: it stays as before")
            assert.is_nil(preview[ORE])
            _G.MailworthyMailAskOff:Click()
            preview = previewed(ns)
            assert.equal(BANK_ALT, preview[MEAT], "previewed before anything goes")
            assert.is_nil(preview[ORE], "Blacksmithing at 60 still uses Copper Ore")
            assert.equal(0, #WowStub.state.sent, "the answer sends nothing by itself")
            _G.MailworthyMailSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        end)

        it("Alt (controller): its cloth to the bank alt to hold, never a locked one; Here keeps it", function()
            WowStub.state.gamepadUI = true
            WowStub.state.activeFrame = MailFrame
            ns.Locks.ToggleItem(LINEN, WowStub.link(LINEN, "Linen Cloth"), "spec")
            WowStub.setBag(0, 17, WowStub.item(2592, "Wool Cloth", { count = 5, sell = 33, class = 7, subclass = 5 }))
            mailbox()
            local watcher = _G.MailworthyPadWatcher
            watcher.scripts.OnUpdate(watcher, 0.2)
            _G.MailworthyPadTriangle:Click()
            watcher.scripts.OnUpdate(watcher, 0.2)
            assert.is_nil(previewed(ns)[2592])
            ns.Nav.Select(_G.MailworthyMailAskAlt)
            WowStub.state.now = WowStub.state.now + 1
            _G.MailworthyPadCross:Click()
            assert.equal("alt", ns.Config.ProfessionMode(129))
            local preview = previewed(ns)
            assert.equal(BANK_ALT, preview[2592])
            assert.is_nil(preview[LINEN], "locked")
            ns.Nav.Select(_G.MailworthyMailSend)
            WowStub.state.now = WowStub.state.now + 1
            _G.MailworthyPadCross:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        end)
    end)

    -- Held and Send back (Held.lua; operator, 2026-12-23, pick "Held list + Send back": a player wanted to mail
    -- an alt what the bank would hold "and have the alt mail them back when I choose"). A new way to mail: only
    -- to the account's own character that stored the item here, only what it stored, only with Send back on.
    describe("held for another character", function()
        local ELI, ADA = "Eli Stored", "Ada Second"
        local ORE, WOOL = 2770, 2592
        local function record(name)
            MailworthyDB.characters[ns.Characters.Key(name, "Classic Beta PvP", "Alliance")] = { name = name,
                realm = "Classic Beta PvP", faction = "Alliance", class = "MAGE", level = 20 }
        end
        local function hold(owner, items)
            record(owner)
            local me = ns.Characters.Key(ns.Characters.Current())
            MailworthyDB.held = MailworthyDB.held or {}
            MailworthyDB.held[me] = MailworthyDB.held[me] or {}
            local list = {}
            for id, count in pairs(items) do list[id] = { count = count, at = 1 } end
            MailworthyDB.held[me][owner:lower()] = { name = owner, items = list }
        end
        local function count(itemID, name)
            local n = 0
            for i, mail in ipairs(WowStub.state.sent) do
                for _, it in ipairs(WowStub.state.sentItems[i]) do
                    if it.itemID == itemID and mail.name == name then n = n + it.count end
                end
            end
            return n
        end
        before_each(function() ns.Config.SetBankAltHere() end)

        it("stored by the main as usual (a profession on Alt), then held on the bank alt: the whole way", function()
            WowStub.state.professions = { { index = 1, name = "Blacksmithing", rank = 60, maxRank = 75, skillLine = 164 } }
            ns.Config.SetBankAlt(BANK_ALT)
            record(BANK_ALT)
            ns.Config.SetProfessionMode(164, "alt", "spec")
            mailbox()
            _G.MailworthyMailButton:Click()
            local preview = previewed(ns)
            assert.equal(BANK_ALT, preview[ORE])
            _G.MailworthyMailSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
            local main = WowStub.state.name
            local subject -- of the mail that carried the ore, as it went
            for i, mail in ipairs(WowStub.state.sent) do
                for _, it in ipairs(WowStub.state.sentItems[i]) do
                    if it.itemID == ORE then subject = mail.subject end
                end
            end
            local rec = MailworthyDB.held[ns.Characters.Key(BANK_ALT, "Classic Beta PvP", "Alliance")][main:lower()]
            assert.equal(20, rec.items[ORE].coming[1].count, "what was stored is on its way, for the main")
            assert.is_nil(rec.items[6515], "a green mailed for the auction house is the bank alt's to sell")
            -- On the bank alt: taken out of the mail, held, and back to the main on Send back.
            ns = loadAddon({ db = MailworthyDB, charDB = {} })
            WowStub.state.name = BANK_ALT
            ns.Fire("PLAYER_LOGIN")
            MailworthyDB.ledger = nil -- the sent mails above were checked: this visit's are its own
            useAuctionator(prices)
            WowStub.state.inbox = { { sender = main, subject = subject, daysLeft = 29,
                items = { { itemID = ORE, name = "Copper Ore", count = 20 } } } }
            TakeInboxItem(1, 1)
            ns.Fire("MAIL_SUCCESS", ORE)
            WowStub.state.inbox = {}
            local ore = WowStub.item(ORE, "Copper Ore", { count = 20, sell = 5, class = 7, subclass = 7 })
            WowStub.setBag(0, 1, ore)
            mailbox()
            _G.MailworthyMailButton:Click()
            assert.same({}, previewed(ns), "held")
            _G.MailworthyMailSendBack:Click()
            preview = previewed(ns)
            assert.same({ [ORE] = main }, preview)
            _G.MailworthyMailSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, { [main] = true })
            assert.equal(20, count(ORE, main))
        end)

        it("Send back (mouse): off, nothing goes; on, previewed to its owner and exactly that is sent", function()
            hold(ELI, { [ORE] = 20 })
            hold(ADA, { [WOOL] = 20 })
            mailbox()
            _G.MailworthyMailButton:Click()
            assert.same({}, previewed(ns), "held: nothing is mailed by itself")
            _G.MailworthyMailSendBack:Click()
            assert.equal(0, #WowStub.state.sent, "the toggle sends nothing")
            local preview = previewed(ns)
            assert.same({ [ORE] = ELI, [WOOL] = ADA }, preview, "each to who stored it, nothing else")
            _G.MailworthyMailSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, { [ELI] = true, [ADA] = true })
            assert.is_nil(ns.Held.Current(), "given back: held no more")
        end)

        it("Send back (controller): never a locked item, nor more than was stored", function()
            hold(ELI, { [ORE] = 20, [2775] = 5 })
            local more = WowStub.item(ORE, "Copper Ore", { count = 20, sell = 5, class = 7, subclass = 7 })
            WowStub.setBag(0, 16, more)
            WowStub.state.gamepadUI = true
            WowStub.state.activeFrame = MailFrame
            mailbox()
            local watcher = _G.MailworthyPadWatcher
            watcher.scripts.OnUpdate(watcher, 0.2)
            _G.MailworthyPadTriangle:Click()
            watcher.scripts.OnUpdate(watcher, 0.2)
            ns.Nav.Select(_G.MailworthyMailSendBack)
            WowStub.state.now = WowStub.state.now + 1
            _G.MailworthyPadCross:Click()
            assert.is_true(ns.Held.SendingBack())
            local preview = previewed(ns)
            assert.same({ [ORE] = ELI }, preview, "the Silver Ore is locked")
            ns.Nav.Select(_G.MailworthyMailSend)
            WowStub.state.now = WowStub.state.now + 1
            _G.MailworthyPadCross:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, { [ELI] = true })
            assert.equal(20, count(ORE, ELI), "20 stored: 20 back, the other 20 stay")
        end)

        it("off again when the mailbox closes; an owner that isn't this account's any more gets nothing", function()
            hold(ELI, { [ORE] = 20 })
            hold(ADA, { [WOOL] = 20 })
            MailworthyDB.characters[ns.Characters.Key(ADA, "Classic Beta PvP", "Alliance")] = nil
            mailbox()
            _G.MailworthyMailButton:Click()
            _G.MailworthyMailSendBack:Click()
            assert.same({ [ORE] = ELI }, previewed(ns))
            _G.MailworthyMailReturn:Click()
            assert.same({ [ORE] = ELI }, previewed(ns), "nor with Return to sender (Codex review)")
            ns.Fire("MAIL_CLOSED")
            assert.is_false(ns.Held.SendingBack())
            mailbox()
            ns.MailWindow.Show("send")
            assert.same({}, previewed(ns))
        end)

        it("Me on the row releases it: Send back leaves it; with the feature off nothing is held or sent back", function()
            hold(ELI, { [ORE] = 20 })
            mailbox()
            _G.MailworthyMailButton:Click()
            ns.MailWindow.PickFor(ORE, ns.Routes.MINE):Click()
            _G.MailworthyMailSendBack:Click()
            assert.same({}, previewed(ns))
            ns.MailWindow.PickFor(ORE, ns.Held.KEY):Click()
            assert.same({ [ORE] = ELI }, previewed(ns))
            ns.HandleSlash("feature held off")
            ns.MailWindow.Refresh()
            assert.same({}, previewed(ns))
        end)

        it("a stack something else swaps before Send isn't sent in its place", function()
            hold(ELI, { [ORE] = 20 })
            mailbox()
            _G.MailworthyMailButton:Click()
            _G.MailworthyMailSendBack:Click()
            WowStub.setBag(0, 2, WowStub.item(2771, "Tin Ore", { count = 20, sell = 5, class = 7, subclass = 7 }))
            _G.MailworthyMailSend:Click()
            for _ = 1, 5 do WowStub.runTimers() end
            for i in ipairs(WowStub.state.sent) do
                for _, it in ipairs(WowStub.state.sentItems[i]) do assert.are_not.equal(2771, it.itemID) end
            end
            assert.equal(0, #WowStub.state.sent)
        end)

        it("Return to sender with something held: back to its owner once", function()
            hold(ELI, { [ORE] = 20 })
            mailbox()
            _G.MailworthyMailButton:Click()
            _G.MailworthyMailReturn:Click()
            local preview = previewed(ns)
            assert.equal(ELI, preview[ORE])
            _G.MailworthyMailSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, { [ELI] = true })
            assert.equal(20, count(ORE, ELI))
            assert.is_nil(ns.Held.Current())
        end)
    end)

    -- Rule changed on purpose (operator, 2026-12-23, pick "Highest skill first": "Linen goes to the Tailoring 110
    -- alt until it reaches 115, then to the 34 alt"): between this account's own characters bound for one
    -- profession, the highest skill that still needs the material. Friends and two professions on one
    -- material stay "Lowest skill first" (the case above, unchanged).
    describe("two of your own alts with one profession", function()
        local SADIE, WREN, ANN = "Sadie Ember", "Wren Ashdown", "Ann Other"
        local TAILORING, LINEN, WOOL = 197, 2589, 2592
        local function tailor(name, rank)
            MailworthyDB.characters[ns.Characters.Key(name, "Classic Beta PvP", "Alliance")] = { name = name,
                realm = "Classic Beta PvP", faction = "Alliance", level = 20,
                professions = { { skillLine = TAILORING, rank = rank } } }
        end
        local function linen(count)
            local cloth = WowStub.item(LINEN, "Linen Cloth", { count = count or 20, sell = 13, class = 7, subclass = 5 })
            WowStub.setBag(0, 16, cloth)
            prices[cloth.hyperlink] = 100
        end
        before_each(function()
            tailor(SADIE, 110)
            tailor(WREN, 34)
            linen()
            -- dear cloth would go to the bank alt over the bindings' cap: that rule has its own cases
            prices[WowStub.link(WOOL, "Wool Cloth")] = 100
        end)

        it("bound by Bind all (mouse): the higher one gets it until it is done with it, then the other; sent as previewed", function()
            WowStub.runTimers(ns.Suggest.LOGIN_DELAY)
            _G.MailworthySuggestAll:Click()
            assert.equal(2, ns.Routes.Count(), "both tailors are bound")
            mailbox()
            _G.MailworthyMailButton:Click()
            local preview = previewed(ns)
            assert.equal(SADIE, preview[LINEN], "110: five more points of linen")
            assert.equal(SADIE, preview[WOOL])
            _G.MailworthyMailSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [SADIE] = true })
            -- Sadie reaches 115: linen goes to Wren, wool still to Sadie
            tailor(SADIE, 115)
            linen(7)
            WowStub.setBag(5, 1, WowStub.item(WOOL, "Wool Cloth", { count = 20, sell = 33, class = 7, subclass = 5 }))
            ns.Fire("BAG_UPDATE_DELAYED")
            preview = previewed(ns)
            assert.equal(WREN, preview[LINEN])
            assert.equal(SADIE, preview[WOOL])
            assert.truthy(table.concat(ns.MailWindow.Texts().to, "\n"):find(WREN, 1, true), "named on a To: line")
            local before = #WowStub.state.sent
            _G.MailworthyMailSend:Click()
            deliver(ns)
            local got = {}
            for i = before + 1, #WowStub.state.sent do
                for _, it in ipairs(WowStub.state.sentItems[i]) do got[it.itemID] = WowStub.state.sent[i].name end
            end
            assert.same(preview, got, "what was previewed is what went")
        end)

        it("a friend with the same profession: gets it only when lower than both, as before; a lock still wins", function()
            WowStub.state.guild = { clubId = 7, name = "Bank Of Azeroth", members = {
                { name = ANN, online = true, professions = { TAILORING }, ranks = { 60 } } } }
            ns.Routes.Add(ANN, TAILORING)
            ns.Routes.Add(WREN, TAILORING)
            ns.Routes.Add(SADIE, TAILORING)
            mailbox()
            _G.MailworthyMailButton:Click()
            assert.equal(SADIE, previewed(ns)[LINEN], "Wren (34) is below Ann (60), so it is your own; of those, Sadie")
            WowStub.state.guild.members[1].ranks = { 20 }
            ns.Fire("BAG_UPDATE_DELAYED")
            assert.equal(ANN, previewed(ns)[LINEN], "Ann (20) is below both")
            ns.Locks.ToggleItem(LINEN, WowStub.link(LINEN, "Linen Cloth"), "spec")
            ns.Fire("BAG_UPDATE_DELAYED")
            local preview = previewed(ns)
            assert.is_nil(preview[LINEN])
            _G.MailworthyMailSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [ANN] = true })
        end)

        it("a skill that moves the linen between the preview and Send holds Send (controller)", function()
            ns.Routes.Add(WREN, TAILORING)
            ns.Routes.Add(SADIE, TAILORING)
            WowStub.state.gamepadUI = true
            WowStub.state.activeFrame = MailFrame
            mailbox()
            local watcher = _G.MailworthyPadWatcher
            watcher.scripts.OnUpdate(watcher, 0.2)
            _G.MailworthyPadTriangle:Click()
            assert.equal(SADIE, previewed(ns)[LINEN])
            tailor(SADIE, 120) -- the list on screen hasn't redrawn
            watcher.scripts.OnUpdate(watcher, 0.2)
            ns.Nav.Select(_G.MailworthyMailSend)
            WowStub.state.now = WowStub.state.now + 1
            _G.MailworthyPadCross:Click()
            assert.is_false(ns.Mailer.Busy())
            assert.equal(0, #WowStub.state.sent, "nothing goes while a recipient differs from the list shown")
            local preview = previewed(ns)
            assert.equal(WREN, preview[LINEN])
            WowStub.state.now = WowStub.state.now + 1
            _G.MailworthyPadCross:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [WREN] = true, [SADIE] = true })
        end)
    end)

    -- Rule added on purpose (operator, 2026-11-30, on an item tagged V at a 3s 3-day median while the last
    -- scan said 29s: "the current price is 29s, it might be worth the risk to ah it"; picked "Long shot to
    -- AH"). Before, a price the median lowered under the vendor's kept the item whatever the last scan said.
    -- Not a new recipient or send path: it goes to the bank alt, shown in the preview like the rest.
    local function longShotBags()
        -- One item, 2s 50c at a vendor, 3s on the two days before, 29s at today's scan.
        local bauble = WowStub.item(4470, "Shiny Thing", { sell = 250, class = 15 })
        WowStub.setBag(0, 19, bauble)
        prices[bauble.hyperlink] = 2900
        local rows = { { rawDay = 9, maxSeen = 2900 }, { rawDay = 8, maxSeen = 300 }, { rawDay = 7, maxSeen = 300 } }
        _G.Auctionator.Database = { GetPriceHistory = function(_, key) return key == "4470" and rows or nil end }
        _G.Auctionator.Utilities = { BasicDBKeyFromLink = function(l) return l:match("item:(%d+)") end }
        return rows
    end

    -- Rule added on purpose (operator, 2026-11-30: "can we build out the tsm data integrations so that our
    -- recommendations are more accurate?", pick "Every AH verdict"): with TradeSkillMaster installed beside
    -- Auctionator, its market value caps the price and its sale rate decides how much of the deposit counts.
    -- Not a new recipient or send path: what it changes is which of the bank alt's items are worth mailing.
    it("TradeSkillMaster's market value and sale rate (mouse): what they keep stays, the rest goes as previewed", function()
        local ore, wool = WowStub.link(2770, "Copper Ore"), WowStub.link(2592, "Wool Cloth")
        local numbers = {
            -- the ore lists at 1s 74c; TSM's market value says 6c, a copper over the vendor's 5c
            ["i:2770"] = { ["DBMarket"] = 6, ["DBRegionSaleRate*1000"] = 500 },
            -- the wool is worth 90s by both, and sells nine times in ten
            ["i:2592"] = { ["DBMarket"] = 9000, ["DBRegionSaleRate*1000"] = 900 },
        }
        _G.TSM_API = {
            ToItemString = function(l) return "i:" .. assert(l:match("item:(%d+)")) end,
            IsCustomPriceValid = function() return true end,
            GetCustomPriceValue = function(source, itemString)
                local n = numbers[itemString]
                if n and n[source] then return n[source] end
                return nil, "No value was returned by the custom price for the specified item."
            end,
        }
        ns.Prices.ResetTSM()
        local age = ns.Prices.TSMAge
        ns.Prices.TSMAge = function() return 0 end
        finally(function() ns.Prices.TSMAge = age end)
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.is_nil(preview[2770], "TSM's market value says the ore's price is a leftover listing: it stays")
        assert.equal(BANK_ALT, preview[2592], "the wool still goes")
        assert.equal(BANK_ALT, preview[6515], "and what TSM says nothing about goes as before")
        for _, it in ipairs(ns.MailWindow.Result().mail) do
            assert.equal("Auctionator", it.price.source, "the prices are still Auctionator's")
        end
        assert.truthy(prices[ore] and prices[wool])
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("TradeSkillMaster's numbers (controller): a TSM that fails changes nothing, and Send mails as previewed", function()
        _G.TSM_API = {
            ToItemString = function(l) return "i:" .. assert(l:match("item:(%d+)")) end,
            IsCustomPriceValid = function() return true end,
            GetCustomPriceValue = function() error("boom") end,
        }
        ns.Prices.ResetTSM()
        WowStub.state.gamepadUI = true
        WowStub.state.activeFrame = MailFrame
        mailbox()
        local watcher = _G.MailworthyPadWatcher
        watcher.scripts.OnUpdate(watcher, 0.2)
        _G.MailworthyPadTriangle:Click()
        watcher.scripts.OnUpdate(watcher, 0.2)
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[2770], "the ore goes at Auctionator's price, as without TSM")
        for _, it in ipairs(ns.MailWindow.Result().mail) do
            assert.is_nil(it.price.tsm)
            assert.is_nil(it.result.saleRate)
        end
        ns.Nav.Select(_G.MailworthyMailSend)
        WowStub.state.now = WowStub.state.now + 1
        _G.MailworthyPadCross:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    -- Auctions.lua (operator, 2026-12-03): this account's own sold and expired auctions, counted as the
    -- auction house's mail is taken, in every auction verdict. What they keep stays; the rest goes as previewed.
    --- `times` mails from the auction house for `name`, each taken as a player takes it: an expired auction's
    --- item back, or a sale's money.
    local function auctionMails(itemID, name, times, sold)
        for i = 1, times do
            WowStub.state.inbox = { { sender = "Alliance Auction House", canReply = false, daysLeft = 29.9 - i / 1000,
                subject = (sold and "Auction successful: " or "Auction expired: ") .. name, money = sold and 3306 or 0,
                items = sold and {} or { { itemID = itemID, name = name, count = 20 } } } }
            WowStub.state.invoices = sold and { { type = "seller", item = name, buyout = 3480, deposit = 100, cut = 174,
                count = 20 } } or {}
            if sold then TakeInboxMoney(1) else TakeInboxItem(1, 1) end
            ns.Fire("MAIL_SUCCESS", not sold and itemID or nil)
        end
        WowStub.state.inbox, WowStub.state.invoices = {}, {}
    end

    it("auctions that keep expiring (mouse): the item stays for the vendor, the rest goes as previewed", function()
        mailbox()
        auctionMails(2770, "Copper Ore", 20, false)
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.is_nil(preview[2770], "the ore came back 20 times and never sold: it stays")
        assert.equal(BANK_ALT, preview[2592], "the wool, with no auctions behind it, still goes")
        assert.equal(BANK_ALT, preview[6515])
        for _, it in ipairs(ns.MailWindow.Result().keep) do
            if it.itemID == 2770 then assert.is_true(ns.Valuation.Is(it.result, ns.Valuation.K.notWorth)) end
        end
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("auctions that sell (controller), and the history switched off: the item goes, as previewed", function()
        mailbox()
        auctionMails(2770, "Copper Ore", 20, false)
        auctionMails(2770, "Copper Ore", 30, true)
        -- a locked item's auctions change nothing about it: it stays (Silver Ore is locked)
        auctionMails(2775, "Silver Ore", 9, true)
        WowStub.state.gamepadUI = true
        WowStub.state.activeFrame = MailFrame
        local watcher = _G.MailworthyPadWatcher
        watcher.scripts.OnUpdate(watcher, 0.2)
        _G.MailworthyPadTriangle:Click()
        watcher.scripts.OnUpdate(watcher, 0.2)
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[2770], "it sold more often than it came back: it goes")
        assert.is_nil(preview[2775], "locked: it stays, whatever sold")
        ns.Nav.Select(_G.MailworthyMailSend)
        WowStub.state.now = WowStub.state.now + 1
        _G.MailworthyPadCross:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        -- switched off, an item that never sold is valued as before
        ns.HandleSlash("feature auctionHistory off")
        auctionMails(2592, "Wool Cloth", 40, false)
        ns.HandleSlash("feature auctionHistory on")
        assert.is_nil(ns.Auctions.For("Wool Cloth"), "nothing was counted while it was off")
    end)

    it("a long shot (mouse): a spike worth the cost of a failed listing goes to the bank alt, as previewed", function()
        local rows = longShotBags()
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[4470], "the long shot is on the list, for the bank alt")
        assert.equal(BANK_ALT, preview[2770], "the ore still goes")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        -- No spike (3s today as on the days before): it stays for the vendor, as before the rule.
        ns.Fire("MAIL_CLOSED")
        WowStub.setBag(0, 19, WowStub.item(4470, "Shiny Thing", { sell = 250, class = 15 }))
        prices[WowStub.link(4470, "Shiny Thing")] = 300
        rows[1].maxSeen = 300
        mailbox()
        ns.MailWindow.Show("send")
        assert.is_nil(previewed(ns)[4470], "worth no more than a vendor: it stays")
    end)

    it("a long shot (controller): locked, it stays; unlocked, Cross on Send mails it as previewed", function()
        longShotBags()
        ns.Locks.ToggleItem(4470, WowStub.link(4470, "Shiny Thing"), "spec")
        WowStub.state.gamepadUI = true
        WowStub.state.activeFrame = MailFrame
        mailbox()
        local watcher = _G.MailworthyPadWatcher
        watcher.scripts.OnUpdate(watcher, 0.2)
        _G.MailworthyPadTriangle:Click()
        watcher.scripts.OnUpdate(watcher, 0.2)
        assert.is_nil(previewed(ns)[4470], "a lock comes first: never a long shot")
        ns.Locks.ToggleItem(4470, WowStub.link(4470, "Shiny Thing"), "spec")
        ns.MailWindow.Refresh()
        watcher.scripts.OnUpdate(watcher, 0.2)
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[4470])
        ns.Nav.Select(_G.MailworthyMailSend)
        WowStub.state.now = WowStub.state.now + 1
        _G.MailworthyPadCross:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("vendor trash (mouse): a grey item a vendor buys stays whatever the auction house lists it for", function()
        -- Rule added on purpose (operator, 2026-11-20): "there is a build in button on the vendor to
        -- 'sell trash' and it sells all trash. Those items shouldnt be suggested to AH even if the
        -- price is favorable. those dont sell". Before, a grey item with a current auction price was
        -- priced like any other and mailed for the auction house.
        prices[WowStub.link(4865, "Ruined Pelt")] = 9000 -- 90s at auction, 12c at a vendor
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.is_nil(preview[4865], "priced grey junk stays for the vendor")
        assert.equal(BANK_ALT, preview[2770], "the ore still goes for the auction house")
        -- The Vendor send switch never mails it either ("Grey junk stays").
        ns.SettingsUI.Show(ns.MailWindow.Frame())
        _G.MailworthySettingsSendVendor:Click()
        ns.SettingsUI.Frame():Hide()
        preview = previewed(ns)
        assert.is_nil(preview[4865], "Vendor on: priced grey junk still stays")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        for i in ipairs(WowStub.state.sent) do
            for _, it in ipairs(WowStub.state.sentItems[i]) do assert.are_not.equal(4865, it.itemID, "mailed vendor trash") end
        end
    end)

    it("vendor trash (controller): it stays off the list; bank-pinned, it goes to the bank alt", function()
        -- Operator, 2026-11-13: "Pins override them" (a bank pin mails grey junk too).
        prices[WowStub.link(4865, "Ruined Pelt")] = 9000
        WowStub.state.gamepadUI = true
        WowStub.state.activeFrame = MailFrame
        mailbox()
        local watcher = _G.MailworthyPadWatcher
        watcher.scripts.OnUpdate(watcher, 0.2)
        _G.MailworthyPadTriangle:Click()
        watcher.scripts.OnUpdate(watcher, 0.2)
        assert.is_nil(previewed(ns)[4865], "priced grey junk stays for the vendor")
        ns.Pins.Set(4865, WowStub.link(4865, "Ruined Pelt"), ns.Pins.BANK, "spec")
        ns.MailWindow.Refresh()
        watcher.scripts.OnUpdate(watcher, 0.2)
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[4865], "the pinned pelt goes to the bank alt")
        ns.Nav.Select(_G.MailworthyMailSend)
        WowStub.state.now = WowStub.state.now + 1
        _G.MailworthyPadCross:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("Send by tag (mouse): Vendor on mails what a vendor beats, never junk; Auction off keeps the auction items", function()
        -- shindo107's feat/craft-mats-to-alt: "V" on sends what the auction house prices under a vendor,
        -- so the bank alt can sell it. "Grey junk stays" and "an item whose price call failed stays"
        -- (AGENTS.md Safety) hold whatever the switch says (2026-11-13: the branch mailed junk).
        WowStub.setBag(2, 6, WowStub.item(2589, "Linen Cloth", { count = 20, sell = 13, class = 7, subclass = 5 }))
        prices[WowStub.link(2589, "Linen Cloth")] = 14 -- a vendor pays more: V
        mailbox()
        _G.MailworthyMailButton:Click()
        local before = previewed(ns)
        assert.is_nil(before[4865], "junk stays by default")
        assert.equal(BANK_ALT, before[2770], "the ore goes for the auction house by default")
        ns.SettingsUI.Show(ns.MailWindow.Frame())
        _G.MailworthySettingsSendVendor:Click()
        _G.MailworthySettingsSendAuction:Click()
        ns.SettingsUI.Frame():Hide()
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[2589], "Vendor on: the linen a vendor beats goes to the bank alt")
        assert.is_nil(preview[4865], "grey junk stays, Vendor on or not")
        assert.is_nil(preview[2770], "Auction off: the ore stays")
        assert.is_nil(preview[6515], "Auction off: the priced green stays")
        assert.equal(BANK_ALT, preview[2318], "an unpriced item has no tag: it goes as before")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("Send by tag (controller): Cross on the V switch in the settings, then Send mails as previewed", function()
        WowStub.setBag(2, 6, WowStub.item(2589, "Linen Cloth", { count = 20, sell = 13, class = 7, subclass = 5 }))
        prices[WowStub.link(2589, "Linen Cloth")] = 14
        WowStub.state.gamepadUI = true
        WowStub.state.activeFrame = MailFrame
        mailbox()
        local watcher = _G.MailworthyPadWatcher
        watcher.scripts.OnUpdate(watcher, 0.2)
        _G.MailworthyPadTriangle:Click()
        watcher.scripts.OnUpdate(watcher, 0.2)
        ns.SettingsUI.Show(ns.MailWindow.Frame())
        watcher.scripts.OnUpdate(watcher, 0.2)
        assert.is_true(_G.MailworthySettingsSendVendor:IsShown())
        ns.Nav.Select(_G.MailworthySettingsSendVendor)
        WowStub.state.now = WowStub.state.now + 1
        _G.MailworthyPadCross:Click()
        assert.equal("V: on", _G.MailworthySettingsSendVendor:GetText())
        ns.SettingsUI.Frame():Hide()
        watcher.scripts.OnUpdate(watcher, 0.2)
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[2589], "the linen goes to the bank alt")
        assert.is_nil(preview[4865], "grey junk stays")
        ns.Nav.Select(_G.MailworthyMailSend)
        WowStub.state.now = WowStub.state.now + 1
        _G.MailworthyPadCross:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("Send by tag with Vendor on but no price source: junk and non-white items still stay", function()
        _G.Auctionator = nil
        ns.Config.Set("sendVendor", true)
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.is_nil(preview[4865], "junk stays without prices, whatever the switch says")
        assert.is_nil(preview[6515], "a green stays without prices")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        for i in ipairs(WowStub.state.sent) do
            for _, it in ipairs(WowStub.state.sentItems[i]) do assert.equal(1, it.quality, "item " .. it.itemID) end
        end
    end)

    it("my professions' materials on my bank alt (mouse): previewed to the bank alt, then exactly that is sent", function()
        -- A new way to mail, behind a setting that is off by default: what this character's own
        -- crafting needs is kept here unless the player sets that profession to Alt in the settings
        -- (operator, 2026-11-29: a switch per profession replaces the one "Profession materials" button).
        WowStub.state.professions[2] = { index = 9, name = "Leatherworking", rank = 30, maxRank = 75, skillLine = 165 }
        prices[WowStub.link(2318, "Light Leather")] = 25
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.is_nil(previewed(ns)[2318], "by default the leatherworker's leather stays")
        ns.SettingsUI.Show(ns.MailWindow.Frame())
        professionSwitch(ns, "Leatherworking", "Alt"):Click()
        assert.equal("alt", ns.Config.ProfessionMode(165))
        ns.SettingsUI.Frame():Hide()
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[2318], "the leather goes to the bank alt")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("my professions' materials on my bank alt (controller): Cross on the switch, then Send mails as previewed", function()
        WowStub.state.professions[2] = { index = 9, name = "Leatherworking", rank = 30, maxRank = 75, skillLine = 165 }
        prices[WowStub.link(2318, "Light Leather")] = 25
        WowStub.state.gamepadUI = true
        WowStub.state.activeFrame = MailFrame
        mailbox()
        local watcher = _G.MailworthyPadWatcher
        watcher.scripts.OnUpdate(watcher, 0.2)
        _G.MailworthyPadTriangle:Click()
        watcher.scripts.OnUpdate(watcher, 0.2)
        ns.SettingsUI.Show(ns.MailWindow.Frame())
        watcher.scripts.OnUpdate(watcher, 0.2)
        ns.Nav.Select(professionSwitch(ns, "Leatherworking", "Alt"))
        WowStub.state.now = WowStub.state.now + 1
        _G.MailworthyPadCross:Click()
        assert.equal("alt", ns.Config.ProfessionMode(165))
        ns.SettingsUI.Frame():Hide()
        watcher.scripts.OnUpdate(watcher, 0.2)
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[2318])
        ns.Nav.Select(_G.MailworthyMailSend)
        WowStub.state.now = WowStub.state.now + 1
        _G.MailworthyPadCross:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("my professions' materials on my bank alt: the B switch off, or no bank alt, and they stay", function()
        WowStub.state.professions[2] = { index = 9, name = "Leatherworking", rank = 30, maxRank = 75, skillLine = 165 }
        prices[WowStub.link(2318, "Light Leather")] = 25
        ns.Config.Set("matsToBankAlt", true)
        ns.Config.Set("sendBank", false)
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.is_nil(preview[2318], "Send by tag B off: the banked materials stay")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        ns.Config.Set("sendBank", true)
        ns.Config.ClearBankAlt()
        ns.MailWindow.Refresh()
        assert.is_nil(previewed(ns)[2318], "no bank alt: nowhere to send them")
    end)

    it("a bank alt picked after the preview holds Send until the list shows it (Codex review)", function()
        local NEW = "Newbank Alt"
        mailbox()
        _G.MailworthyMailButton:Click()
        ns.Config.SetBankAlt(NEW) -- Settings beside the mail window; the list still names the old one
        _G.MailworthyMailSend:Click()
        assert.is_false(ns.Mailer.Busy(), "nothing goes to a bank alt the list didn't name")
        WowStub.runTimers()
        assert.equal(0, #WowStub.state.sent)
        local preview = previewed(ns)
        for id in pairs(preview) do preview[id] = preview[id] == BANK_ALT and NEW or preview[id] end
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [NEW] = true })
    end)

    it("no bank alt: the window opens, its share stays in the bags, and only the binding's friend gets mail", function()
        -- operator, 2026-11-08: "dont require a bank alt to use mailworthy"
        MailworthyDB.bankAlts = {}
        WowStub.setBag(2, 6, WowStub.item(10940, "Strange Dust", { count = 20, sell = 2, class = 7, subclass = 12 }))
        prices[WowStub.link(10940, "Strange Dust")] = 3
        prices[WowStub.link(6515, "Spellbinder Robes")] = 900 -- 9s: under the binding's 10s default cap (2026-11-11)
        ns.Routes.Add(BOB, ENCHANTING)
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.is_true(ns.MailWindow.Frame():IsShown(), "no bank alt: the window, not the settings")
        local preview = previewed(ns)
        assert.same({ [10940] = BOB, [6515] = BOB }, preview, "only the binding's (dust, and the green to disenchant)")
        assert.equal("Send to Bob", _G.MailworthyMailSend:GetText())
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BOB] = true })
    end)

    it("Skip once for the bank alt: its share stays this visit, the binding still goes", function()
        -- operator, 2026-11-08: "Players should be able to click skip once for their bank alt sends too"
        WowStub.setBag(2, 6, WowStub.item(10940, "Strange Dust", { count = 20, sell = 2, class = 7, subclass = 12 }))
        prices[WowStub.link(10940, "Strange Dust")] = 3
        prices[WowStub.link(6515, "Spellbinder Robes")] = 900 -- 9s: under the binding's 10s default cap (2026-11-11)
        ns.Routes.Add(BOB, ENCHANTING)
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.equal(BANK_ALT, previewed(ns)[2592])
        _G.MailworthyMailSkipBankAlt:Click()
        assert.equal("Undo skip", _G.MailworthyMailSkipBankAlt:GetText())
        local preview = previewed(ns)
        assert.same({ [10940] = BOB, [6515] = BOB }, preview)
        assert.equal("Send to Bob", _G.MailworthyMailSend:GetText())
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BOB] = true })
        ns.Fire("MAIL_CLOSED")
        mailbox()
        ns.MailWindow.Show("send")
        assert.equal(BANK_ALT, previewed(ns)[2592], "the next visit mails the bank alt again")
    end)

    --- The guild master's template (Guild.lua) arrives over the guild channel: Enchanting to Bob.
    local function guildTemplate()
        local gm = "Guild Master"
        WowStub.state.guild = { clubId = 7, name = "Bank Of Azeroth", members = {
            { name = gm, rank = 0, online = true }, { name = BOB, rank = 3, online = true } } }
        WowStub.setBag(2, 6, WowStub.item(10940, "Strange Dust", { count = 20, sell = 2, class = 7, subclass = 12 }))
        prices[WowStub.link(10940, "Strange Dust")] = 3 -- the rule alone would keep it
        -- passed on by a plain member: any guild member may hand on a copy (operator, 2026-11-07)
        for _, m in ipairs(ns.Guild.Encode(WowStub.state.serverTime - 60, gm, { { profession = ENCHANTING, to = BOB } })) do
            ns.Fire("CHAT_MSG_ADDON", "Mailworthy", m, "GUILD", BOB)
        end
    end

    it("a guild template: nothing goes to the guild until the player turns it on, then only the shown recipients", function()
        guildTemplate()
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.is_nil(previewed(ns)[10940], "a template the player hasn't turned on mails nothing")
        ns.SettingsUI.Show()
        -- The Guild window: Settings > Mail routing... > Guild... (2026-11-07: into the settings; 2026-11-22: under
        -- Mail routing, operator: "go with B, move them, call it Mail routing")
        _G.MailworthySettingsRouting:Click()
        _G.MailworthyFriendsGuild:Click()
        assert.is_true(_G.MailworthyFriendsGuildRules:IsShown())
        _G.MailworthyFriendsGuildRules:Click() -- "Use guild rules"
        ns.MailWindow.Refresh()
        local preview = previewed(ns)
        assert.equal(BOB, preview[10940])
        assert.equal("Send to Roknua, Bob", _G.MailworthyMailSend:GetText())
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
    end)

    --- Guild contributions (Contributions.lua, Raid Ledger ROK-2148): only a guild rule's mail is tagged
    --- in the log and counted, in stack units, for the sending character; MailworthyAPI says the same.
    local function assertGuildCounted(rulesTo)
        local units = 0 -- every stack the guild rule's mails carried (Enchanting takes green gear too)
        for i, mail in ipairs(WowStub.state.sent) do
            if rulesTo[mail.name] then
                for _, it in ipairs(WowStub.state.sentItems[i]) do units = units + it.count end
            end
        end
        assert.is_true(units > 0)
        local me = ns.PlayerName()
        local key = "Classic Beta PvP|Alliance|Bank Of Azeroth"
        for _, e in ipairs(ns.Ledger.Store().log) do
            if e.dir == "sent" and e.subject ~= "old" then
                if rulesTo[e.other] then
                    assert.equal("guild", e.scope, "a guild rule's mail to " .. e.other .. " isn't tagged")
                    assert.equal(ENCHANTING, e.guild.profession)
                    assert.equal(ns.Guild.Template().rev, e.guild.rev)
                else
                    assert.is_nil(e.scope, "mail to " .. e.other .. " is tagged as a guild rule's")
                    assert.is_nil(e.guild, "mail to " .. e.other .. " is tagged as a guild rule's")
                end
            end
        end
        local now = WowStub.state.serverTime
        local counted = MailworthyDB.guildGiven[key][me:lower()]
        assert.equal(units, counted.total)
        local export = MailworthyAPI.v1.GetGuildExport()
        -- asOf (Raid Ledger's contract delta, operator 2026-11-08 "Yes, share in hellos"): own givers carry generatedAt.
        assert.same({ { characterName = me, itemsAllTime = units, countingSince = counted.since, asOf = export.generatedAt,
            days = { { day = math.floor(now / 86400), items = units } } } }, export.givers)
        assert.equal(ns.Guild.Template().rev, export.template.rev)
    end

    it("a guild rule's mail is tagged and counted for the guild; the bank alt's and a binding's aren't", function()
        guildTemplate()
        ns.Guild.SetUse(true)
        prices[WowStub.link(2592, "Wool Cloth")] = 900 -- 9s each: under the binding's 10s default cap (2026-11-11)
        ns.Routes.Add("Cara Friend", 197) -- a personal Tailoring binding: its Wool Cloth is never counted
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(BOB, preview[10940])
        assert.equal("Cara Friend", preview[2592])
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true, ["Cara Friend"] = true })
        assertGuildCounted({ [BOB] = true })
    end)

    -- Raid Ledger can't tell which characters share an account, so Mailworthy leaves mail to the
    -- player's own characters out of the counts (operator, 2026-11-08), even when that alt is the
    -- guild's profession master. It is still mailed (the rule is on and shown) and still tagged.
    it("a guild rule naming one of the player's own characters: mailed as shown, never counted", function()
        local ALT = "Alty Alterson"
        MailworthyDB.characters["Alty Alterson|Classic Beta PvP|Alliance"] = { name = ALT,
            realm = "Classic Beta PvP", faction = "Alliance", class = "MAGE", level = 10 }
        local gm = "Guild Master"
        WowStub.state.guild = { clubId = 7, name = "Bank Of Azeroth", members = {
            { name = gm, rank = 0, online = true }, { name = ALT, rank = 3 }, { name = BOB, rank = 3, online = true } } }
        WowStub.setBag(2, 6, WowStub.item(10940, "Strange Dust", { count = 20, sell = 2, class = 7, subclass = 12 }))
        prices[WowStub.link(10940, "Strange Dust")] = 3
        for _, m in ipairs(ns.Guild.Encode(WowStub.state.serverTime - 60, gm, { { profession = ENCHANTING, to = ALT } })) do
            ns.Fire("CHAT_MSG_ADDON", "Mailworthy", m, "GUILD", BOB)
        end
        ns.Guild.SetUse(true)
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(ALT, preview[10940])
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [ALT] = true })
        local tagged = false
        for _, e in ipairs(ns.Ledger.Store().log) do
            if e.dir == "sent" and e.other == ALT then tagged = e.scope == "guild" end
        end
        assert.is_true(tagged, "the mail to the alt is still logged as a guild rule's")
        assert.is_nil(MailworthyDB.guildGiven["Classic Beta PvP|Alliance|Bank Of Azeroth"], "mail to an own alt was counted")
        local export = MailworthyAPI.v1.GetGuildExport()
        assert.is_nil(export.givers, "an own alt's mail reached the export")
        assert.same({ { professionSkillLineId = ENCHANTING, recipientName = ALT } }, export.template.rules)
    end)

    -- Shared in hellos (operator, 2026-11-08: "Yes, share in hellos"): a guildmate's counts are information
    -- only. What they say never changes what is previewed or sent; the export carries them after ours.
    it("a guildmate's shared counts change nothing mailed; the export carries them after this account's", function()
        guildTemplate()
        ns.Guild.SetUse(true)
        local now = WowStub.state.serverTime
        for _, m in ipairs(ns.Contributions.Encode({ total = 500, since = now - 86400,
            days = { [math.floor(now / 86400)] = 500 } }, now - 30)) do
            ns.Fire("CHAT_MSG_ADDON", "Mailworthy", m, "GUILD", BOB)
        end
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(BOB, preview[10940])
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
        local givers = MailworthyAPI.v1.GetGuildExport().givers
        assert.equal(2, #givers)
        assert.equal(ns.PlayerName(), givers[1].characterName)
        assert.same({ characterName = BOB, itemsAllTime = 500, countingSince = now - 86400, asOf = now - 30,
            days = { { day = math.floor(now / 86400), items = 500 } } }, givers[2])
    end)

    -- Operator, 2026-11-14: "Make me a profit/level my professions first, then the same to my friend rules,
    -- then the same to my guild rules", and a button on each row that toggles the item between those for
    -- the visit ("with 2 clicks it would actually route the copper bar to Jold for that round of sending";
    -- "my click wins" over the cap). A Copper Bar this character's Blacksmithing uses: a friend's
    -- Blacksmithing binding and the guild's Engineering rule both take metal.
    local SMITH, JOLD = "Sadie Smith", "Jold Ark"
    local function pickSetup()
        WowStub.state.professions = { { index = 1, name = "Blacksmithing", rank = 50, maxRank = 150, skillLine = 164 } }
        WowStub.setBag(2, 6, WowStub.item(2840, "Copper Bar", { count = 10, sell = 10, class = 7, subclass = 7 }))
        prices[WowStub.link(2840, "Copper Bar")] = 900 -- 9s each: over the guild rule's 5s cap
        WowStub.state.guild = { clubId = 7, name = "Bank Of Azeroth", members = {
            { name = "Guild Master", rank = 0, online = true }, { name = JOLD, rank = 3, online = true } } }
        for _, m in ipairs(ns.Guild.Encode(WowStub.state.serverTime - 60, "Guild Master",
            { { profession = 202, to = JOLD, cap = 500 } })) do
            ns.Fire("CHAT_MSG_ADDON", "Mailworthy", m, "GUILD", JOLD)
        end
        ns.Guild.SetUse(true)
        ns.Routes.Add(SMITH, 164, { cap = 100000 })
    end
    local function stays(itemID)
        for _, it in ipairs(ns.MailWindow.Result().keep) do
            if it.itemID == itemID then return true end
        end
        return false
    end

    -- Operator, 2026-11-21: a bank-here row (BH: the bar this character's Blacksmithing uses) names its own
    -- rule "Here", and Alt, after it, mails it to the bank alt this visit; then the bindings, as before.
    it("row picks (mouse): me first (Here), then a click to the bank alt, the friend, the guild, and exactly that is sent", function()
        pickSetup()
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.is_nil(previewed(ns)[2840], "this character's Blacksmithing comes first: the bar stays")
        assert.is_true(stays(2840))
        -- The switch (operator, 2026-11-29): a segment per place, the one it goes to now lit. PickFor
        -- without a state is the next place's segment, what one press of the old pick button did.
        local pick = ns.MailWindow.PickFor(2840)
        assert.truthy(pick, "the staying row has its switch")
        assert.equal("Here", ns.MailWindow.PickText(2840), "a bank-here row: its own rule is Here")
        pick:Click()
        assert.equal(BANK_ALT, previewed(ns)[2840], "one click: Alt, the bank alt")
        assert.equal("Alt", ns.MailWindow.PickText(2840))
        ns.MailWindow.PickFor(2840):Click()
        assert.equal(SMITH, previewed(ns)[2840], "two clicks: the friend's binding")
        assert.equal("Friend", ns.MailWindow.PickText(2840))
        ns.MailWindow.PickFor(2840):Click()
        assert.equal(JOLD, previewed(ns)[2840], "three clicks: the guild rule, over its 5s cap")
        assert.equal("Guild", ns.MailWindow.PickText(2840))
        -- One more place since 2026-12-10 (operator, pick 1A on media/route-override-prototype.html): a kept
        -- row's AH, last on its switch. The assertion that the cycle ends back on Here is one click later.
        ns.MailWindow.PickFor(2840):Click()
        assert.equal(BANK_ALT, previewed(ns)[2840], "four: AH, to the bank alt to be sold")
        assert.equal("AH", ns.MailWindow.PickText(2840))
        ns.MailWindow.PickFor(2840):Click()
        assert.is_nil(previewed(ns)[2840], "five: back to Here")
        assert.equal("Here", ns.MailWindow.PickText(2840))
        ns.MailWindow.PickFor(2840, "guild|" .. ns.Routes.Key(202, JOLD)):Click()
        assert.equal(JOLD, previewed(ns)[2840], "a segment clicked directly: no cycling to reach it")
        ns.MailWindow.PickFor(2840, ns.Routes.MINE):Click()
        assert.is_nil(previewed(ns)[2840])
        ns.MailWindow.PickFor(2840):Click()
        ns.MailWindow.PickFor(2840):Click()
        ns.MailWindow.PickFor(2840):Click()
        local preview = previewed(ns)
        assert.equal(JOLD, preview[2840])
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [JOLD] = true })
        ns.Fire("MAIL_CLOSED")
        assert.is_nil(ns.Routes.Picked(WowStub.link(2840, "Copper Bar")), "a pick of a friend or the guild lasts one mailbox visit")
    end)

    -- UX review U4 (2026-11-15): one D-pad stop per row. The controller picks with Square on the
    -- highlighted row (before: the D-pad reached the row's pick button and Cross pressed it).
    it("row picks (controller): Square on the highlighted row picks, then Send mails as previewed", function()
        pickSetup()
        WowStub.state.gamepadUI = true
        ns.Fire("MAIL_SHOW")
        mailbox()
        local watcher = _G.MailworthyPadWatcher
        local function tick() watcher.scripts.OnUpdate(watcher, 0.2) end
        local function press(name)
            WowStub.state.now = WowStub.state.now + 1
            _G[name]:Click()
            tick()
        end
        WowStub.state.activeFrame = MailFrame
        tick()
        press("MailworthyPadTriangle")
        assert.is_true(stays(2840))
        assert.equal("CLICK MailworthyPadSquare:LeftButton", WowStub.state.bindings.PAD3)
        local pick = ns.MailWindow.PickFor(2840)
        for _, c in ipairs(ns.Nav.Candidates()) do
            assert.are_not.equal(pick, c.button, "the row's pick button is not a D-pad stop of its own")
        end
        ns.Nav.Select(ns.MailWindow.RowFor(2840))
        press("MailworthyPadSquare")
        assert.equal(BANK_ALT, previewed(ns)[2840], "Square on the row: Alt, the bank alt (a bank-here row)")
        assert.equal(ns.MailWindow.RowFor(2840), ns.Nav.Current(), "the highlight follows the item to its row")
        press("MailworthyPadSquare")
        assert.equal(SMITH, previewed(ns)[2840], "Square again: the friend's binding")
        assert.equal(ns.MailWindow.RowFor(2840), ns.Nav.Current(), "the highlight follows the item to its row")
        press("MailworthyPadSquare")
        local preview = previewed(ns)
        assert.equal(JOLD, preview[2840])
        ns.Nav.Select(_G.MailworthyMailSend)
        press("MailworthyPadCross")
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [JOLD] = true })
    end)

    -- Operator, 2026-11-14: "i dont yet have leather working but i plan on picking it up but its defaulting
    -- to my guild rule". A binding to yourself, made in the friends window, keeps the leather here; the
    -- guild's Leatherworking rule is left out (personal wins) and nothing goes to its leatherworker.
    it("a binding to yourself (friends window): the guild's rule for it is left out and its materials stay", function()
        local SHAM = "Sham Bie"
        WowStub.state.guild = { clubId = 7, name = "Bank Of Azeroth", members = {
            { name = "Guild Master", rank = 0, online = true }, { name = SHAM, rank = 3, online = true } } }
        for _, m in ipairs(ns.Guild.Encode(WowStub.state.serverTime - 60, "Guild Master", { { profession = 165, to = SHAM } })) do
            ns.Fire("CHAT_MSG_ADDON", "Mailworthy", m, "GUILD", SHAM)
        end
        ns.Guild.SetUse(true)
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.equal(SHAM, previewed(ns)[2318], "the guild's rule takes the Light Leather")
        ns.RoutesUI.Show()
        _G.MailworthyFriendsAdd:Click() -- the window opens on its list (2026-11-22)
        assert.truthy(_G.MailworthyFriendsPick1:GetText():find("you", 1, true), "you are first in the list")
        _G.MailworthyFriendsPick1:Click()
        for i, o in ipairs(ns.RoutesUI.Options(ns.RoutesUI.Picked())) do
            if o.id == 165 then _G["MailworthyFriendsProfession" .. i]:Click() end
        end
        assert.is_true(ns.Routes.IsMe(ns.Routes.List()[1].to), "bound to this character")
        ns.RoutesUI.Frame():Hide()
        ns.MailWindow.Refresh()
        local preview = previewed(ns)
        assert.is_nil(preview[2318], "the leather stays with you")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("row picks never move a hard keep or a pin", function()
        pickSetup()
        ns.Locks.ToggleItem(2840, WowStub.link(2840, "Copper Bar"), "spec")
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.is_nil(ns.MailWindow.PickFor(2840), "a locked item has no pick button")
        assert.is_nil(ns.MailWindow.PickFor(6125), "nor does soulbound gear")
        ns.Locks.ToggleItem(2840, WowStub.link(2840, "Copper Bar"), "spec")
        ns.Pins.Set(2840, WowStub.link(2840, "Copper Bar"), ns.Pins.BANK, "spec")
        if ns.PinWarning.Frame():IsShown() then _G.MailworthyPinWarningOK:Click() end
        ns.MailWindow.Refresh()
        assert.is_nil(ns.MailWindow.PickFor(2840), "a pinned item has no pick button")
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[2840], "the pin wins")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    -- Operator, 2026-11-21: what this character banks itself (BH: its profession still uses it, or a bank-here
    -- pin) keeps its row, and the row's pick button (the same as Me / Friend / Guild) goes Here -> Alt: Alt
    -- mails it to the bank alt this visit, as a bank pin would.
    local function bankHereSetup()
        WowStub.state.professions = { { index = 1, name = "Blacksmithing", rank = 50, maxRank = 150, skillLine = 164 } }
        WowStub.setBag(2, 6, WowStub.item(2840, "Copper Bar", { count = 10, sell = 10, class = 7, subclass = 7 }))
        prices[WowStub.link(2840, "Copper Bar")] = 900
        ns.Pins.SetMode(ns.Pins.HERE, "spec")
        ns.Pins.Set(2318, WowStub.link(2318, "Light Leather"), ns.Pins.BANK, "spec") -- bank here: the setting
    end

    it("Here / Alt (mouse): a profession's material and a bank-here pin go to the bank alt on Alt, as previewed", function()
        bankHereSetup()
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.is_nil(preview[2840], "Blacksmithing keeps the bar: it stays, to bank here")
        assert.is_nil(preview[2318], "the bank-here pin stays")
        assert.is_true(stays(2840))
        assert.is_true(stays(2318))
        assert.equal("Here", ns.MailWindow.PickText(2840), "the row's own rule is Here")
        assert.equal("Here", ns.MailWindow.PickText(2318))
        ns.MailWindow.PickFor(2840, ns.Routes.ALT):Click()
        ns.MailWindow.PickFor(2318, ns.Routes.ALT):Click()
        assert.equal("Alt", ns.MailWindow.PickText(2840))
        assert.equal("Alt", ns.MailWindow.PickText(2318))
        preview = previewed(ns)
        assert.equal(BANK_ALT, preview[2840], "Alt: the bar to the bank alt")
        assert.equal(BANK_ALT, preview[2318], "Alt: the pinned leather to the bank alt")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        -- Operator, 2026-11-29 (replaces "Alt lasts one mailbox visit", 2026-11-21): Alt is remembered for
        -- that item on this character until it is flipped back. The next visit, with new bars and no
        -- click, previews them to the bank alt again and sends exactly that; Here puts them back.
        ns.Fire("MAIL_CLOSED")
        SendMailFrame:Hide()
        MailFrame:Hide()
        WowStub.setBag(2, 6, WowStub.item(2840, "Copper Bar", { count = 10, sell = 10, class = 7, subclass = 7 }))
        WowStub.setBag(0, 9, WowStub.item(2318, "Light Leather", { count = 10, sell = 3, class = 7, subclass = 6 }))
        ns.Fire("MAIL_SHOW")
        mailbox()
        ns.MailWindow.Show("send")
        assert.equal("Alt", ns.MailWindow.PickText(2840), "remembered: Alt with no click")
        ns.MailWindow.PickFor(2318, ns.Routes.MINE):Click()
        assert.is_true(stays(2318), "Here again: the pinned leather stays, and that is remembered too")
        local again = previewed(ns)
        assert.equal(BANK_ALT, again[2840])
        assert.is_nil(again[2318])
        _G.MailworthyMailSend:Click()
        deliver(ns)
        for itemID, to in pairs(again) do preview[itemID] = to end
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        assert.equal("alt", ns.BankWhere.Get(2840))
        assert.is_nil(ns.BankWhere.Get(2318))
    end)

    it("Here | Alt (mouse): the whole profession from the row in one press, Undo, and what was sent is what was shown", function()
        bankHereSetup()
        WowStub.setBag(0, 13, WowStub.item(2841, "Bronze Bar", { count = 5, sell = 50, class = 7, subclass = 7 }))
        prices[WowStub.link(2841, "Bronze Bar")] = 900
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.is_true(stays(2840))
        assert.is_true(stays(2841))
        ns.MailWindow.PickFor(2840, ns.Routes.ALT):Click()
        assert.is_true(stays(2841), "one row flipped: the other bar still stays")
        assert.truthy(_G.MailworthyMailFlipAll:IsShown(), "the line under the lists offers the whole profession")
        _G.MailworthyMailFlipAll:Click()
        assert.equal("alt", ns.Config.ProfessionMode(164), "Blacksmithing's switch is on Alt")
        assert.is_nil(ns.BankWhere.Get(2840), "the row follows its profession again")
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[2840])
        assert.equal(BANK_ALT, preview[2841], "every Blacksmithing material goes to the bank alt")
        _G.MailworthyMailFlipUndo:Click()
        assert.equal("here", ns.Config.ProfessionMode(164), "Undo: the switch as it was")
        assert.is_true(stays(2841))
        assert.equal(BANK_ALT, previewed(ns)[2840], "and the one row still saved")
        _G.MailworthyMailFlipUndo:Click()
        assert.is_true(stays(2840), "Undo again: the row as it was")
        ns.MailWindow.PickFor(2841, ns.Routes.ALT):Click()
        _G.MailworthyMailFlipAll:Click()
        ns.MailWindow.PickFor(2841, ns.Routes.MINE):Click()
        preview = previewed(ns)
        assert.equal(BANK_ALT, preview[2840], "the profession on Alt")
        assert.is_nil(preview[2841], "and one of its materials saved Here: it stays")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        assert.equal("here", ns.BankWhere.Get(2841))
    end)

    it("Here | Alt (controller): Square saves the side it stops on, not one it passes on the way to a friend", function()
        pickSetup()
        WowStub.state.gamepadUI = true
        ns.Fire("MAIL_SHOW")
        mailbox()
        local watcher = _G.MailworthyPadWatcher
        local function tick() watcher.scripts.OnUpdate(watcher, 0.2) end
        local function press(name)
            WowStub.state.now = WowStub.state.now + 1
            _G[name]:Click()
            tick()
        end
        WowStub.state.activeFrame = MailFrame
        tick()
        press("MailworthyPadTriangle")
        ns.Nav.Select(ns.MailWindow.RowFor(2840))
        press("MailworthyPadSquare")
        assert.equal("alt", ns.BankWhere.Get(2840), "Square: Alt, saved")
        press("MailworthyPadSquare")
        assert.equal(SMITH, previewed(ns)[2840], "Square again: the friend, for this visit")
        assert.is_nil(ns.BankWhere.Get(2840), "the Alt it passed on the way isn't kept")
        local preview = previewed(ns)
        ns.Nav.Select(_G.MailworthyMailSend)
        press("MailworthyPadCross")
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [SMITH] = true })
        ns.Fire("MAIL_CLOSED")
        SendMailFrame:Hide()
        MailFrame:Hide()
        tick()
        WowStub.setBag(2, 6, WowStub.item(2840, "Copper Bar", { count = 10, sell = 10, class = 7, subclass = 7 }))
        ns.Fire("MAIL_SHOW")
        mailbox()
        WowStub.state.activeFrame = MailFrame
        ns.MailWindow.Show("send")
        tick()
        assert.is_true(stays(2840), "a new visit: nothing saved, the bar stays (Here)")
        ns.Nav.Select(ns.MailWindow.RowFor(2840))
        press("MailworthyPadSquare")
        local again = previewed(ns)
        assert.equal(BANK_ALT, again[2840], "Square once: Alt")
        ns.Nav.Select(_G.MailworthyMailSend)
        press("MailworthyPadCross")
        deliver(ns)
        for itemID, to in pairs(again) do preview[itemID] = preview[itemID] or to end
        assert.equal("alt", ns.BankWhere.Get(2840), "it stopped on Alt: saved")
        assert.equal(BANK_ALT, WowStub.state.sent[#WowStub.state.sent].name, "the second visit's bar went to the bank alt")
    end)

    it("a profession switched Off (mouse, then controller): its materials follow the normal rule, as previewed", function()
        WowStub.state.professions = { { index = 1, name = "Blacksmithing", rank = 50, maxRank = 150, skillLine = 164 } }
        WowStub.setBag(2, 6, WowStub.item(2840, "Copper Bar", { count = 10, sell = 10, class = 7, subclass = 7 }))
        prices[WowStub.link(2840, "Copper Bar")] = 900
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.is_true(stays(2840), "Blacksmithing keeps the bar")
        ns.SettingsUI.Show(ns.MailWindow.Frame())
        professionSwitch(ns, "Blacksmithing", "Off"):Click()
        ns.SettingsUI.Frame():Hide()
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[2840], "Off: the bar is priced like anything else, and it sells")
        assert.is_nil(ns.MailWindow.PickFor(2840), "no Here | Alt on it: it isn't banked any more")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        -- The controller: Cross on the switch's Here puts the keep back.
        ns.Fire("MAIL_CLOSED")
        SendMailFrame:Hide()
        MailFrame:Hide()
        WowStub.setBag(2, 6, WowStub.item(2840, "Copper Bar", { count = 10, sell = 10, class = 7, subclass = 7 }))
        WowStub.state.gamepadUI = true
        ns.Fire("MAIL_SHOW")
        mailbox()
        WowStub.state.activeFrame = MailFrame
        local watcher = _G.MailworthyPadWatcher
        ns.MailWindow.Show("send")
        watcher.scripts.OnUpdate(watcher, 0.2)
        assert.equal(BANK_ALT, previewed(ns)[2840], "Off is saved for this character")
        ns.SettingsUI.Show(ns.MailWindow.Frame())
        watcher.scripts.OnUpdate(watcher, 0.2)
        ns.Nav.Select(professionSwitch(ns, "Blacksmithing", "Here"))
        WowStub.state.now = WowStub.state.now + 1
        _G.MailworthyPadCross:Click()
        ns.SettingsUI.Frame():Hide()
        watcher.scripts.OnUpdate(watcher, 0.2)
        assert.is_true(stays(2840), "Here: the bar stays again")
    end)

    it("Here / Alt (controller) without Auctionator: Square on a bank-here pin's row, then Send mails as previewed", function()
        _G.Auctionator = nil
        ns.Pins.SetMode(ns.Pins.HERE, "spec")
        ns.Pins.Set(6515, WowStub.link(6515, "Spellbinder Robes"), ns.Pins.BANK, "spec") -- a green: like a bank pin
        WowStub.state.gamepadUI = true
        ns.Fire("MAIL_SHOW")
        mailbox()
        local watcher = _G.MailworthyPadWatcher
        local function tick() watcher.scripts.OnUpdate(watcher, 0.2) end
        local function press(name)
            WowStub.state.now = WowStub.state.now + 1
            _G[name]:Click()
            tick()
        end
        WowStub.state.activeFrame = MailFrame
        tick()
        press("MailworthyPadTriangle")
        assert.is_true(stays(6515), "the pinned green stays, to bank here")
        ns.Nav.Select(ns.MailWindow.RowFor(6515))
        press("MailworthyPadSquare")
        assert.equal(BANK_ALT, previewed(ns)[6515], "Square on the row: Alt, the bank alt")
        assert.equal(ns.MailWindow.RowFor(6515), ns.Nav.Current(), "the highlight follows the item to its row")
        local preview = previewed(ns)
        assert.is_nil(preview[6125], "soulbound gear still stays")
        ns.Nav.Select(_G.MailworthyMailSend)
        press("MailworthyPadCross")
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("Here / Alt: no Alt with the bank alt skipped or on the bank alt, nor on a locked item; Alt still sends as shown", function()
        bankHereSetup()
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.truthy(ns.MailWindow.PickFor(2840))
        ns.Locks.ToggleItem(2840, WowStub.link(2840, "Copper Bar"), "spec")
        assert.is_nil(ns.MailWindow.PickFor(2840), "a locked item has no pick button")
        ns.Locks.ToggleItem(2840, WowStub.link(2840, "Copper Bar"), "spec")
        ns.MailWindow.PickFor(2840):Click()
        assert.equal(BANK_ALT, previewed(ns)[2840])
        _G.MailworthyMailSkipBankAlt:Click()
        assert.is_nil(ns.MailWindow.PickFor(2840), "the bank alt skipped: no Alt, and no binding takes it")
        assert.is_nil(previewed(ns)[2840], "the saved Alt stays in the bags with the rest of the share")
        assert.equal("alt", ns.BankWhere.Get(2840), "still saved: it waits for a visit the bank alt takes")
        ns.Locks.ToggleItem(2840, WowStub.link(2840, "Copper Bar"), "spec")
        _G.MailworthyMailSkipBankAlt:Click()
        assert.is_nil(previewed(ns)[2840], "a saved Alt never moves a locked item")
        ns.Locks.ToggleItem(2840, WowStub.link(2840, "Copper Bar"), "spec")
        _G.MailworthyMailSkipBankAlt:Click()
        _G.MailworthyMailSkipBankAlt:Click()
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[2840], "undone: Alt again")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        ns.Fire("MAIL_CLOSED")
        ns.Config.SetBankAltHere()
        mailbox()
        ns.MailWindow.Show("send")
        assert.is_nil(ns.MailWindow.PickFor(2840), "on the bank alt: Here is the bank, no Alt")
        assert.is_nil(ns.MailWindow.PickFor(2318))
        assert.is_nil(previewed(ns)[2840], "saved Alt or not: nothing is mailed to this character")
    end)

    -- Rule changed on purpose (operator, 2026-12-10: "my druid is a skinner and a leatherworker ... the price
    -- of light leather spiked ... I saw it showed BH and there wasnt an easy way to override that and send it
    -- to auction"; picks 1A, 2B, 3A on media/route-override-prototype.html). A kept row's switch has a third
    -- place, AH: to the bank alt to be sold, this visit only. And "me first" now has one exception: a material
    -- a profession keeps goes there by itself while its price is a spike (the last scan at least twice the
    -- usual price, and worth more than buying it back), until Here or Alt on its row holds it.
    local function spike(itemID, today, usual)
        local rows = { { rawDay = 9, maxSeen = today }, { rawDay = 8, maxSeen = usual }, { rawDay = 7, maxSeen = usual } }
        _G.Auctionator.Database = { GetPriceHistory = function(_, key) return key == tostring(itemID) and rows or nil end }
        _G.Auctionator.Utilities = { BasicDBKeyFromLink = function(l) return l:match("item:(%d+)") end }
    end
    local function nextVisit()
        ns.Fire("MAIL_CLOSED")
        SendMailFrame:Hide()
        MailFrame:Hide()
        WowStub.setBag(2, 6, WowStub.item(2840, "Copper Bar", { count = 10, sell = 10, class = 7, subclass = 7 }))
        ns.Fire("MAIL_SHOW")
        mailbox()
        ns.MailWindow.Show("send")
    end

    it("a kept row's AH (mouse): the bar and a bank-here pin go to the bank alt to be sold, this visit only", function()
        bankHereSetup()
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.is_true(stays(2840), "no spike: Blacksmithing keeps the bar")
        assert.equal("Here", ns.MailWindow.PickText(2840))
        ns.MailWindow.PickFor(2840, ns.Routes.AH):Click()
        ns.MailWindow.PickFor(2318, ns.Routes.AH):Click()
        assert.equal("AH", ns.MailWindow.PickText(2840))
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[2840], "AH: the bar to the bank alt")
        assert.equal(BANK_ALT, preview[2318], "AH: the pinned leather too")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        assert.is_nil(ns.BankWhere.Get(2840), "nothing is saved: AH is a pick")
        nextVisit()
        assert.is_true(stays(2840), "the next visit: the new bars stay, with no click")
        assert.equal("Here", ns.MailWindow.PickText(2840))
        assert.is_nil(previewed(ns)[2840])
    end)

    it("a price spike on a kept material (mouse): it goes to the bank alt by itself, Here holds it, AH lets it go again", function()
        bankHereSetup()
        spike(2840, 900, 100)
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[2840], "9s each where 1s is usual: previewed to the bank alt, no click")
        assert.equal("AH", ns.MailWindow.PickText(2840), "and its switch says so")
        assert.is_nil(preview[2318], "a bank-here pin is the player's own decision: a spike never moves it")
        -- Sent untouched: what the spike moved by itself is exactly what goes (Codex review, 2026-12-10: every
        -- send here followed a press on the row).
        for _, it in ipairs(ns.MailWindow.Result().mail) do
            if it.itemID == 2840 then
                assert.is_nil(it.result.picked, "no press")
                assert.truthy(it.result.spike)
            end
        end
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        nextVisit()
        assert.equal(BANK_ALT, previewed(ns)[2840], "the next visit's bars: by itself again")
        ns.MailWindow.PickFor(2840, ns.Routes.MINE):Click()
        assert.is_true(stays(2840), "Here: it stays")
        assert.is_nil(previewed(ns)[2840])
        assert.equal("here", ns.BankWhere.Get(2840), "and that is remembered through the spike")
        nextVisit()
        assert.is_true(stays(2840), "the next visit, still spiking: held, with no click")
        ns.MailWindow.PickFor(2840, ns.Routes.AH):Click()
        assert.is_nil(ns.BankWhere.Get(2840), "AH: no longer held")
        local released = previewed(ns)
        assert.equal(BANK_ALT, released[2840])
        _G.MailworthyMailSend:Click()
        deliver(ns)
        for itemID, to in pairs(released) do preview[itemID] = to end
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        nextVisit()
        local again = previewed(ns)
        assert.equal(BANK_ALT, again[2840], "and the spike moves the next bars by itself again")
        ns.MailWindow.PickFor(2840, ns.Routes.ALT):Click()
        assert.equal("alt", ns.BankWhere.Get(2840), "Alt, pressed during a spike, is remembered like Here")
        assert.equal("Alt", ns.MailWindow.PickText(2840))
        again = previewed(ns)
        assert.equal(BANK_ALT, again[2840], "to the bank alt, to bank there")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        for itemID, to in pairs(again) do preview[itemID] = to end
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("a price spike never moves a locked item, nor anything with the bank alt skipped, on the bank alt or with Send: AH off", function()
        bankHereSetup()
        spike(2840, 900, 100)
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.equal(BANK_ALT, previewed(ns)[2840])
        ns.Locks.ToggleItem(2840, WowStub.link(2840, "Copper Bar"), "spec")
        assert.is_nil(previewed(ns)[2840], "locked: it stays")
        assert.is_nil(ns.MailWindow.PickFor(2840), "and has no switch")
        ns.Locks.ToggleItem(2840, WowStub.link(2840, "Copper Bar"), "spec")
        _G.MailworthyMailSkipBankAlt:Click()
        assert.is_nil(previewed(ns)[2840], "the bank alt skipped: it stays with the rest of its share")
        _G.MailworthyMailSkipBankAlt:Click()
        ns.Config.Set("sendAuction", false)
        ns.MailWindow.Refresh()
        assert.is_nil(previewed(ns)[2840], "Send: AH off holds what the spike moved")
        ns.MailWindow.PickFor(2840, ns.Routes.MINE):Click()
        ns.MailWindow.PickFor(2840, ns.Routes.AH):Click()
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[2840], "the player's own press goes, as a row's Alt does")
        ns.Config.Set("sendAuction", true)
        ns.MailWindow.Refresh()
        preview = previewed(ns)
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        ns.Fire("MAIL_CLOSED")
        ns.Config.SetBankAltHere()
        WowStub.setBag(2, 6, WowStub.item(2840, "Copper Bar", { count = 10, sell = 10, class = 7, subclass = 7 }))
        mailbox()
        ns.MailWindow.Show("send")
        assert.is_nil(previewed(ns)[2840], "on the bank alt itself nothing is mailed, spike or not")
        assert.is_nil(ns.MailWindow.PickFor(2840))
    end)

    it("a price spike (controller): Square on the row goes Here, Alt, AH; Send mails as previewed", function()
        bankHereSetup()
        spike(2840, 900, 100)
        WowStub.state.gamepadUI = true
        ns.Fire("MAIL_SHOW")
        mailbox()
        local watcher = _G.MailworthyPadWatcher
        local function tick() watcher.scripts.OnUpdate(watcher, 0.2) end
        local function press(name)
            WowStub.state.now = WowStub.state.now + 1
            _G[name]:Click()
            tick()
        end
        WowStub.state.activeFrame = MailFrame
        tick()
        press("MailworthyPadTriangle")
        assert.equal(BANK_ALT, previewed(ns)[2840], "the spike moved it")
        assert.equal("AH", ns.MailWindow.PickText(2840))
        ns.Nav.Select(ns.MailWindow.RowFor(2840))
        press("MailworthyPadSquare")
        assert.equal("Here", ns.MailWindow.PickText(2840), "Square: Here, it stays")
        assert.is_true(stays(2840))
        ns.Nav.Select(ns.MailWindow.RowFor(2840))
        press("MailworthyPadSquare")
        assert.equal("Alt", ns.MailWindow.PickText(2840))
        ns.Nav.Select(ns.MailWindow.RowFor(2840))
        press("MailworthyPadSquare")
        assert.equal("AH", ns.MailWindow.PickText(2840), "and AH again")
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[2840])
        ns.Nav.Select(_G.MailworthyMailSend)
        press("MailworthyPadCross")
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("a guild template turned off in one press: only the bank alt gets mail", function()
        guildTemplate()
        ns.Guild.SetUse(true)
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.equal(BOB, previewed(ns)[10940])
        _G.MailworthyMailGuildRules:Click() -- "Guild rules: on" -> off
        local preview = previewed(ns)
        assert.is_nil(preview[10940])
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    --- What this character took out of the mailbox (the mail ledger records each take): MAIN mailed
    --- it the Ore 1 stack; BOB the Wool Cloth, and the locked Silver Ore and the quest's Crisp Spider
    --- Meat, which must stay whatever Return to sender says.
    local MAIN = "Mainly Mains"
    local function taken()
        local function mail(from, items)
            local list = {}
            for _, it in ipairs(items) do list[#list + 1] = { itemID = it[1], name = it[2], count = it[3] } end
            WowStub.state.inbox = { { sender = from, subject = "for you", daysLeft = 29.9, items = list } }
            for a, it in ipairs(items) do
                TakeInboxItem(1, a)
                ns.Fire("MAIL_SUCCESS", it[1])
            end
        end
        ns.Fire("MAIL_SHOW")
        mail(MAIN, { { 3001, "Ore 1", 5 } })
        mail(BOB, { { 2592, "Wool Cloth", 20 }, { 2775, "Silver Ore", 5 }, { 1081, "Crisp Spider Meat", 5 } })
        WowStub.state.inbox = {}
        WowStub.runTimers(2)
    end

    --- Every return recipient is shown before Send (operator, 2026-11-08: "any new recipient should be
    --- shown even if its a return to sender"): a "To:" line each.
    local function assertReturnsShown()
        local lines = table.concat(ns.MailWindow.Texts().to, "\n")
        for _, item in ipairs(ns.MailWindow.Result().mail) do
            if item.result.route == "return" then
                assert.truthy(lines:find(item.result.to, 1, true), item.result.to .. " has no To: line")
            end
        end
    end

    --- Every mail that went back carries the return subject (Mailer.Subject, Mailer.RETURN_WHAT).
    local function assertReturnSubjects(to)
        for _, mail in ipairs(WowStub.state.sent) do
            if to[mail.name] then
                assert.truthy(mail.subject:find("returned to you", 1, true), mail.subject)
            end
        end
    end

    it("Return to sender (mouse): what others mailed goes back to them, hard keeps stay, the bank alt gets the rest", function()
        -- operator, 2026-11-08: "a button that just allows me to 'queue up' a return to sender list ...
        -- available to everyone, not just bank alts. clicking it again returns it to normal mode"
        taken()
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.equal(BANK_ALT, previewed(ns)[2592], "off: the Wool Cloth goes the usual way")
        _G.MailworthyMailReturn:Click()
        assert.is_true(ns.Widgets.IsToggled(_G.MailworthyMailReturn), "the toggle is lit while on")
        local preview = previewed(ns)
        assert.equal(BOB, preview[2592])
        assert.equal(MAIN, preview[3001])
        assert.equal(BANK_ALT, preview[6515], "what nobody mailed still goes to the bank alt")
        assert.is_nil(preview[2775], "a locked item stays, Return to sender or not")
        assert.is_nil(preview[1081], "what a quest needs stays")
        assertReturnsShown()
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true, [MAIN] = true })
        assertReturnSubjects({ [BOB] = true, [MAIN] = true })
        ns.Fire("MAIL_CLOSED")
        assert.is_false(ns.Returns.On(), "off again at the next visit")
    end)

    it("Return to sender and a row pick: what goes back has no pick button, and goes back", function()
        taken()
        ns.Routes.Add("Ann Other", 197) -- a Tailoring binding that would take the Wool Cloth
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.truthy(ns.MailWindow.PickFor(2592), "off: the Wool Cloth's row can be picked")
        _G.MailworthyMailReturn:Click()
        local preview = previewed(ns)
        assert.equal(BOB, preview[2592], "on: it goes back to Bob")
        assert.is_nil(ns.MailWindow.PickFor(2592), "Return to sender wins: no pick button on it")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true, [MAIN] = true })
    end)

    it("Return to sender and potions bindings: Return to sender wins, the potion goes back to who mailed it", function()
        potions()
        taken()
        WowStub.state.inbox = { { sender = MAIN, subject = "for you", daysLeft = 29.9,
            items = { { itemID = 6149, name = "Greater Mana Potion", count = 2 } } } }
        TakeInboxItem(1, 1)
        ns.Fire("MAIL_SUCCESS", 6149)
        WowStub.state.inbox = {}
        WowStub.runTimers(2)
        assert(ns.Routes.Add(BOB, ns.Routes.POTIONS.healing, { class = "PALADIN" }))
        assert(ns.Routes.Add(BOB, ns.Routes.POTIONS.mana, { class = "PALADIN" }))
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.equal(BOB, previewed(ns)[6149], "off: the binding takes the potion MAIN mailed")
        local function choices() -- the row's switch for the potion (its row may be on a later page)
            for _, it in ipairs(ns.MailWindow.Result().mail) do
                if it.itemID == 6149 then return #(it.choices or {}) end
            end
        end
        assert.equal(1, choices(), "off: its row can be switched between Me and the binding")
        _G.MailworthyMailReturn:Click()
        local preview = previewed(ns)
        assert.equal(MAIN, preview[6149], "on: it goes back to who mailed it, not to the binding's player")
        assert.equal(0, choices(), "and no switch moves it")
        assert.equal(BOB, preview[3827], "a potion nobody mailed still goes to the binding's player")
        assert.is_nil(preview[1710], "the locked ones stay")
        assertReturnsShown()
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true, [MAIN] = true })
    end)

    it("Return to sender and the best bandage: Return to sender wins, the stack goes back to who mailed it; the rest stays", function()
        best()
        taken()
        WowStub.state.inbox = { { sender = MAIN, subject = "for you", daysLeft = 29.9,
            items = { { itemID = 3530, name = "Wool Bandage", count = 20 } } } }
        TakeInboxItem(1, 1)
        ns.Fire("MAIL_SUCCESS", 3530)
        WowStub.state.inbox = {}
        WowStub.runTimers(2)
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.is_nil(previewed(ns)[3530], "off: the best bandage stays, both stacks")
        _G.MailworthyMailReturn:Click()
        local preview = previewed(ns)
        assert.equal(MAIN, preview[3530], "on: what MAIN mailed goes back, shown like any return")
        assert.equal(20, staying(3530).count, "the stack nobody mailed stays")
        assertReturnsShown()
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true, [MAIN] = true })
        assert.same({ 1, 20 }, { mailed(3530) }, "one stack went back, no more")
    end)

    -- Hand down bags (HandDown.lua; operator, 2026-12-06: "lets add a feature to automatically route bags to
    -- alts when they're no longer bigger than any used locally. include bank bags"; picks: the highest-level
    -- alt that could use it, whatever its price; a spare bigger than one used here stays; until the bank has
    -- been seen a spare no bigger than a carried bag stays; a Settings toggle). A new recipient kind, so: only
    -- one of this account's other characters on this realm and faction whose bags Mailworthy recorded, only
    -- for a plain bag it could use, shown in the preview like any recipient, never past a lock or Return to
    -- sender. Rule changed on purpose: before, a bag followed the price rule like any item.
    local HEIR = "Sadie Alterson"
    local MAGEWEAVE_BAG, WOOLEN_BAG, LINEN_BAG = 10050, 4240, 4238
    local function heirKey() return ns.Characters.Key(HEIR, "Classic Beta PvP", "Alliance") end
    local function seeBank(sizes)
        WowStub.state.bankBags = sizes
        ns.Fire("BANKFRAME_OPENED")
        ns.Fire("BANKFRAME_CLOSED")
    end
    --- This character carries 14/14/12/10 and has a 10-slot bag in its bank (`bankSeen` false: never
    --- opened); Sadie, level 30, carries 6/6/6 and an empty slot. In the bags: a 12-slot bag (bigger than
    --- the carried 10), an 8-slot one worth 8g on the auction house (no bigger than any here: Sadie's empty
    --- slot) and a 6-slot one (no bigger than Sadie's once the 8 is hers: the price rule).
    local function spareBags(bankSeen)
        local S = WowStub.state
        S.numSlots[1], S.numSlots[2], S.numSlots[3], S.numSlots[4] = 14, 14, 12, 10
        if bankSeen ~= false then seeBank({ 10 }) end
        MailworthyDB.characters[heirKey()] = { name = HEIR, realm = "Classic Beta PvP", faction = "Alliance",
            class = "MAGE", level = 30 }
        MailworthyDB.bags = MailworthyDB.bags or {}
        MailworthyDB.bags[heirKey()] = { carried = { 6, 6, 6, 0 }, bank = {}, at = 1 }
        -- Never a recipient: a higher-level character of the other faction, and one whose bags aren't known.
        local horde = ns.Characters.Key("Grom Other", "Classic Beta PvP", "Horde")
        MailworthyDB.characters[horde] = { name = "Grom Other", realm = "Classic Beta PvP", faction = "Horde", level = 60 }
        MailworthyDB.bags[horde] = { carried = { 0, 0, 0, 0 }, bank = {}, at = 1 }
        MailworthyDB.characters[ns.Characters.Key("Newly Made", "Classic Beta PvP", "Alliance")] = { name = "Newly Made",
            realm = "Classic Beta PvP", faction = "Alliance", level = 60 }
        local function put(slot, id, name, slots, price)
            local it = WowStub.item(id, name, { class = 1, subclass = 0, sell = 50 })
            WowStub.setBag(0, slot, it)
            S.tooltipLines[id] = { slots .. " Slot Bag" }
            prices[it.hyperlink] = price
        end
        put(13, MAGEWEAVE_BAG, "Mageweave Bag", 12, 15000)
        put(14, WOOLEN_BAG, "Woolen Bag", 8, 80000)
        put(16, LINEN_BAG, "Linen Bag", 6, 9000)
    end
    local function mailsTo(name)
        local list = {}
        for _, mail in ipairs(WowStub.state.sent) do
            if mail.name == name then list[#list + 1] = mail end
        end
        return list
    end
    local function pageToRow(itemID) -- the bag's row may be on a later page of its list
        for _ = 1, 5 do
            if ns.MailWindow.RowFor(itemID) then return end
            _G.MailworthyMailPage:Click()
        end
    end

    it("hand down bags (mouse): the bigger one stays, the alt's is previewed to the alt, exactly that is sent", function()
        spareBags()
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.is_nil(preview[MAGEWEAVE_BAG], "bigger than a bag it carries: it stays")
        assert.equal("spareBag", staying(MAGEWEAVE_BAG).result.kind, "kept as a bag it can use (not a hard keep)")
        assert.equal(HEIR, preview[WOOLEN_BAG], "no bigger than any here: to the alt that could use it, 8g or not")
        assert.truthy(table.concat(ns.MailWindow.Texts().to, "\n"):find(HEIR, 1, true), "named on a To: line")
        assert.equal(BANK_ALT, preview[LINEN_BAG], "no alt could use it: the price rule, as before")
        local named = {}
        for _, to in pairs(preview) do named[to] = true end
        assert.same({ [BANK_ALT] = true, [HEIR] = true }, named, "nobody else is ever named")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [HEIR] = true })
        assert.equal(0, (mailed(MAGEWEAVE_BAG)), "the bag it can use left the bags")
        local mails = mailsTo(HEIR)
        assert.equal(1, #mails)
        assert.equal("Mailworthy: a bigger bag for you", mails[1].subject)
        assert.equal(1, mails[1].count, "the one bag, nothing else")
        -- On its way: the alt's slot is taken, so the next spare isn't sent for it.
        assert.equal(8, MailworthyDB.bags[heirKey()].sent[1].slots)
    end)

    -- A client in another language (a CurseForge report, 2026-12-08, v0.54.0: no bag tags any more): its
    -- CONTAINER_SLOTS has positional arguments ("%1$d Platz %2$s"), which the size reader used as a Lua
    -- pattern as it stood: an error in every scan with a spare bag in the bags, so no preview and no tags.
    it("hand down bags on a German client: the visit previews and sends as on an English one", function()
        local real = rawget(_G, "CONTAINER_SLOTS")
        _G.CONTAINER_SLOTS = "%1$d Platz %2$s"
        finally(function() _G.CONTAINER_SLOTS = real end)
        spareBags()
        for id, slots in pairs({ [MAGEWEAVE_BAG] = 12, [WOOLEN_BAG] = 8, [LINEN_BAG] = 6 }) do
            WowStub.state.tooltipLines[id] = { slots .. " Platz Tasche" }
        end
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.is_nil(preview[MAGEWEAVE_BAG], "bigger than a bag it carries: it stays")
        assert.equal("spareBag", staying(MAGEWEAVE_BAG).result.kind)
        assert.equal(HEIR, preview[WOOLEN_BAG], "to the alt that could use it")
        assert.equal(BANK_ALT, preview[LINEN_BAG], "no alt could use it: the price rule")
        assert.equal(BANK_ALT, preview[2318], "the rest of the bags is previewed as ever")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [HEIR] = true })
        assert.equal(1, #mailsTo(HEIR))
    end)

    it("hand down bags: three of one bag, one stays for the slot it beats and two go to the alt, exactly those stacks", function()
        spareBags()
        local S = WowStub.state
        S.numSlots[4] = 6 -- it carries 14/14/12/6 now: one 8-slot bag is an upgrade here
        for _, slot in ipairs({ 13, 16, 17 }) do -- three Woolen Bags (with the one in slot 14: four)
            WowStub.setBag(0, slot, WowStub.item(WOOLEN_BAG, "Woolen Bag", { class = 1, subclass = 0, sell = 50 }))
        end
        mailbox()
        _G.MailworthyMailButton:Click()
        local going, kept = 0, 0
        for _, it in ipairs(ns.MailWindow.Result().mail) do
            if it.itemID == WOOLEN_BAG then
                assert.equal(HEIR, it.result.to)
                going = going + it.stacks
            end
        end
        for _, it in ipairs(ns.MailWindow.Result().keep) do
            if it.itemID == WOOLEN_BAG then kept = kept + it.stacks end
        end
        -- Sadie carries 6/6/6 and an empty slot: the first 8 fills the empty one, the next three beat her 6s;
        -- one of the four stays here for the carried 6.
        assert.equal(1, kept, "one stays: bigger than the 6-slot bag it carries")
        assert.equal(3, going, "the rest: one per slot of the alt's they beat")
        local preview = previewed(ns)
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [HEIR] = true })
        assert.same({ 3, 3 }, { mailed(WOOLEN_BAG) }, "exactly the three previewed stacks left")
        assert.equal(3, #MailworthyDB.bags[heirKey()].sent)
        local left = 0
        for slot = 1, 20 do
            local it = WowStub.state.bags[0][slot]
            if it and it.itemID == WOOLEN_BAG then left = left + 1 end
        end
        assert.equal(1, left, "the one that stays is still in the bags")
    end)

    it("hand down bags (controller): Square on the row puts it back on its own rule, Cross sends as previewed", function()
        spareBags()
        WowStub.state.gamepadUI = true
        ns.Fire("MAIL_SHOW")
        mailbox()
        local watcher = _G.MailworthyPadWatcher
        local function tick() watcher.scripts.OnUpdate(watcher, 0.2) end
        local function press(name)
            WowStub.state.now = WowStub.state.now + 1
            _G[name]:Click()
            tick()
        end
        WowStub.state.activeFrame = MailFrame
        tick()
        press("MailworthyPadTriangle")
        assert.equal(HEIR, previewed(ns)[WOOLEN_BAG], "handed down, shown before anything is sent")
        pageToRow(WOOLEN_BAG)
        local row = assert(ns.MailWindow.RowFor(WOOLEN_BAG), "the bag's row isn't shown")
        local reachable = false
        for _, c in ipairs(ns.Nav.Candidates()) do reachable = reachable or c.button == row end
        assert.is_true(reachable, "the bag's row isn't a controller target")
        local pickKey
        for _, it in ipairs(ns.MailWindow.Result().mail) do
            if it.itemID == WOOLEN_BAG then pickKey = ns.Routes.PickKey(it) end
        end
        assert.truthy(pickKey)
        ns.Nav.Select(row)
        press("MailworthyPadSquare")
        local preview = previewed(ns)
        assert.equal(ns.Routes.MINE, ns.Routes.Picked(pickKey))
        assert.equal(BANK_ALT, preview[WOOLEN_BAG], "Square on the row: Me, its own rule (the auction house)")
        assert.is_nil(preview[MAGEWEAVE_BAG])
        ns.Nav.Select(_G.MailworthyMailSend)
        press("MailworthyPadCross")
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        assert.equal(0, #mailsTo(HEIR), "nothing went to the alt")
        ns.Fire("MAIL_CLOSED")
        assert.is_nil(ns.Routes.Picked(pickKey), "the press lasts one mailbox visit")
    end)

    -- Operator, 2026-12-26 (the rule changed on purpose: until then a spare waited for the bank to be opened once):
    -- "this should be default instead to mail them away as long as the current inventory doesnt need them".
    it("hand down bags: with the bank never seen the carried bags decide; seen, one the bank could use stays", function()
        spareBags(false)
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(HEIR, preview[WOOLEN_BAG], "no bigger than any carried bag: handed down, shown first")
        assert.is_nil(preview[MAGEWEAVE_BAG], "bigger than a carried bag: it stays, bank or no bank")
        seeBank({ 6, 6 }) -- it is opened before anything is sent: a 6-slot bag for the 12 and one for the 8
        ns.MailWindow.Show("send")
        preview = previewed(ns)
        assert.is_nil(preview[WOOLEN_BAG], "the bank could use it: it stays")
        assert.equal("spareBag", staying(WOOLEN_BAG).result.kind)
        seeBank({ 10 })
        ns.MailWindow.Show("send")
        preview = previewed(ns)
        assert.equal(HEIR, preview[WOOLEN_BAG], "no bag in the bank is smaller")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [HEIR] = true })
        assert.is_true(#mailsTo(HEIR) > 0)
    end)

    it("hand down bags: with the bank never seen, sent as previewed", function()
        spareBags(false)
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(HEIR, preview[WOOLEN_BAG])
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [HEIR] = true })
        assert.equal(1, #mailsTo(HEIR))
    end)

    it("hand down bags: a lock still wins; switched off in Settings, a bag follows the price rule as before", function()
        spareBags()
        ns.Locks.ToggleItem(WOOLEN_BAG, WowStub.link(WOOLEN_BAG, "Woolen Bag"), "spec")
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.is_nil(previewed(ns)[WOOLEN_BAG], "locked: it stays, alt or no alt")
        assert.is_nil(previewed(ns)[MAGEWEAVE_BAG])
        ns.SettingsUI.Show()
        assert.equal("Hand down bags: on", _G.MailworthySettingsHandDown:GetText())
        _G.MailworthySettingsHandDown:Click()
        assert.equal("Hand down bags: off", _G.MailworthySettingsHandDown:GetText())
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[MAGEWEAVE_BAG], "off: the 12-slot bag goes to the auction house, as before")
        assert.equal(BANK_ALT, preview[LINEN_BAG])
        assert.is_nil(preview[WOOLEN_BAG], "locked: it stays, on or off")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        assert.equal(0, #mailsTo(HEIR))
        assert.equal(1, (mailed(MAGEWEAVE_BAG)))
    end)

    it("Return to sender and hand down bags: Return to sender wins, the bag goes back to who mailed it", function()
        taken()
        WowStub.state.inbox = { { sender = MAIN, subject = "for you", daysLeft = 29.9,
            items = { { itemID = WOOLEN_BAG, name = "Woolen Bag", count = 1 } } } }
        TakeInboxItem(1, 1)
        ns.Fire("MAIL_SUCCESS", WOOLEN_BAG)
        WowStub.state.inbox = {}
        WowStub.runTimers(2)
        spareBags()
        WowStub.setBag(0, 16, nil) -- without the 6-slot bag: it would be the alt's once the 8 goes back
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.equal(HEIR, previewed(ns)[WOOLEN_BAG], "off: handed down to the alt")
        _G.MailworthyMailReturn:Click()
        local preview = previewed(ns)
        assert.equal(MAIN, preview[WOOLEN_BAG], "on: it goes back to who mailed it, not to the alt")
        assert.is_nil(preview[MAGEWEAVE_BAG], "a bag nobody mailed still stays")
        assertReturnsShown()
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true, [MAIN] = true })
        assert.equal(0, #mailsTo(HEIR))
    end)

    -- Send food to who eats it (Food.lua; operator, 2026-12-09: "add food based routing. I.e this fishing
    -- food should go to my highest level fishing alt or friend binding", "Stamina food can go to anyone, but
    -- priority on prot tanks", "I want each category of food to be routed to the optimal alt"; picks: all As
    -- on media/food-routing-prototype.html). A new recipient kind, so: only one of this account's other
    -- characters on this realm and faction that logged in with this version, never the bank alt, only for a
    -- buffed food it is the best one for, shown in the preview like any recipient, never past a lock or
    -- Return to sender; a Food binding's player only on the press that made it, after the account's own.
    -- Rule changed on purpose: before, a food followed the price rule like any item.
    local FISHER, TANK = "Finn Angler", "Tessa Shield"
    local CATFISH, BISQUE, BOAR_MEAT, ROOT_TEA = 4593, 3729, 2681, 249867
    local function wellFed(gain)
        return "Use: Restores 665 health over 24 sec.  Must remain seated while eating. If you spend at least 10 sec "
            .. "eating, you will become well fed and gain " .. gain .. " for 15 min. Additionally, experience gained "
            .. "from kills is increased by 5%."
    end
    --- This level 8 paladin (no talents: it eats Strength food) holds 10 fishing foods (worth 50s each on the
    --- auction house), 2 Stamina foods, 5 Strength foods a level 1 can eat and 5 healing teas (3s each). Finn, a level
    --- 30 mage, has this account's highest Fishing; Tessa, a level 22 warrior, is its Protection tank.
    local function foods()
        local S = WowStub.state
        local function character(name, class, level, more)
            local c = { name = name, realm = "Classic Beta PvP", faction = "Alliance", class = class, level = level,
                talents = false, professions = {} }
            for k, v in pairs(more or {}) do c[k] = v end
            MailworthyDB.characters[ns.Characters.Key(name, c.realm, c.faction)] = c
        end
        local fishing = { { name = "Fishing", rank = 225, maxRank = 300, skillLine = 356 } }
        local protection = { points = { 5, 0, 31 }, names = { "Arms", "Fury", "Protection" } }
        character(FISHER, "MAGE", 30, { professions = fishing })
        character(TANK, "WARRIOR", 22, { talents = protection })
        -- Never a recipient: the bank alt (a better fisher and tank than both), a character of the other
        -- faction, and one that hasn't logged in with this version (no talents recorded).
        character(BANK_ALT, "WARRIOR", 60, { talents = protection,
            professions = { { name = "Fishing", rank = 300, maxRank = 300, skillLine = 356 } } })
        character("Grom Other", "WARRIOR", 60, { faction = "Horde", talents = protection, professions = fishing })
        local old = ns.Characters.Key("Olden Days", "Classic Beta PvP", "Alliance")
        MailworthyDB.characters[old] = { name = "Olden Days", realm = "Classic Beta PvP", faction = "Alliance",
            class = "WARRIOR", level = 60, professions = fishing }
        local function put(slot, id, name, level, gain, count, price)
            local it = WowStub.item(id, name, { class = 0, subclass = 5, sell = 4, count = count, minLevel = level })
            WowStub.setBag(0, slot, it)
            S.tooltipLines[id] = { wellFed(gain) }
            prices[it.hyperlink] = price
        end
        put(13, CATFISH, "Bristle Whisker Catfish", 15, "8 Fishing Skill", 10, 5000)
        put(14, BISQUE, "Soothing Turtle Bisque", 15, "5 Stamina", 2, 329)
        put(16, BOAR_MEAT, "Roasted Boar Meat", 1, "1 Strength", 5, 5000)
        put(17, ROOT_TEA, "Root Tea", 15, "11 Healing Power", 5, 300) -- under a binding's 10s cap
    end
    --- Every food on its way to one of this account's characters went to Finn or Tessa, nobody else.
    local function assertFoodOnlyToThem()
        for _, it in ipairs(ns.MailWindow.Result().mail) do
            if it.result.food then
                assert.is_true(it.result.to == FISHER or it.result.to == TANK, "a food went to " .. tostring(it.result.to))
            end
        end
    end

    it("food to who eats it (mouse): the fisher's and the tank's are previewed to them, this one's stays, as sent", function()
        foods()
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(FISHER, preview[CATFISH], "to this account's highest Fishing, 50s each or not")
        assert.equal(TANK, preview[BISQUE], "to this account's Protection tank")
        assert.is_nil(preview[BOAR_MEAT], "this character is the lowest level that eats Strength food: it stays")
        assert.equal("food", staying(BOAR_MEAT).result.kind, "kept as its own food (not a hard keep)")
        assert.equal(BANK_ALT, preview[ROOT_TEA], "nobody of this account heals: the price rule, as before")
        assertFoodOnlyToThem()
        local named = {}
        for _, to in pairs(preview) do named[to] = true end
        assert.same({ [BANK_ALT] = true, [FISHER] = true, [TANK] = true }, named, "nobody else is ever named")
        local lines = table.concat(ns.MailWindow.Texts().to, "\n") -- the lines as the window drew them
        assert.truthy(lines:find("Finn", 1, true), "Finn has no To: line: " .. lines)
        assert.truthy(lines:find("Tessa", 1, true), "Tessa has no To: line: " .. lines)
        assert.truthy(lines:find("Fishing food", 1, true), "no To: line says who gets the fishing food: " .. lines)
        assert.truthy(lines:find("Stamina food", 1, true), "no To: line says who gets the Stamina food: " .. lines)
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [FISHER] = true, [TANK] = true })
        assert.equal(0, (mailed(BOAR_MEAT)), "the food it eats left the bags")
        local mails = mailsTo(FISHER)
        assert.equal(1, #mails)
        assert.equal("Mailworthy: Fishing food", mails[1].subject)
        assert.equal(1, mails[1].count, "the one stack of fishing food, nothing else")
        assert.equal("Mailworthy: Stamina food", mailsTo(TANK)[1].subject)
    end)

    it("food to who eats it (controller): Square on the row puts it back on its own rule, Cross sends as previewed", function()
        foods()
        WowStub.state.gamepadUI = true
        ns.Fire("MAIL_SHOW")
        mailbox()
        local watcher = _G.MailworthyPadWatcher
        local function tick() watcher.scripts.OnUpdate(watcher, 0.2) end
        local function press(name)
            WowStub.state.now = WowStub.state.now + 1
            _G[name]:Click()
            tick()
        end
        WowStub.state.activeFrame = MailFrame
        tick()
        press("MailworthyPadTriangle")
        assert.equal(FISHER, previewed(ns)[CATFISH], "to the fisher, shown before anything is sent")
        pageToRow(CATFISH)
        local row = assert(ns.MailWindow.RowFor(CATFISH), "the food's row isn't shown")
        local reachable = false
        for _, c in ipairs(ns.Nav.Candidates()) do reachable = reachable or c.button == row end
        assert.is_true(reachable, "the food's row isn't a controller target")
        local item
        for _, it in ipairs(ns.MailWindow.Result().mail) do
            if it.itemID == CATFISH then item = it end
        end
        assert.equal("Friend", ns.MailWindow.SegmentText(item, item.pickState), "the switch you have: Me | Friend")
        ns.Nav.Select(row)
        press("MailworthyPadSquare")
        local preview = previewed(ns)
        assert.equal(ns.Routes.MINE, ns.Routes.Picked(ns.Routes.PickKey(item)))
        assert.equal(BANK_ALT, preview[CATFISH], "Square on the row: Me, its own rule (the auction house)")
        assert.equal(TANK, preview[BISQUE], "the other food still goes to who eats it")
        ns.Nav.Select(_G.MailworthyMailSend)
        press("MailworthyPadCross")
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [TANK] = true })
        assert.equal(0, #mailsTo(FISHER), "nothing went to the fisher")
        ns.Fire("MAIL_CLOSED")
        assert.is_nil(ns.Routes.Picked(ns.Routes.PickKey(item)), "the press lasts one mailbox visit")
    end)

    --- The friends window's rows for the picked player: the Food row, then the row of a kind of eater.
    local function foodRow()
        for i, o in ipairs(ns.RoutesUI.Options(ns.RoutesUI.Picked())) do
            if o.food then return _G["MailworthyFriendsProfession" .. i] end
        end
    end
    local function eaterRow(group)
        for i, o in ipairs(ns.RoutesUI.FoodOptions(ns.RoutesUI.Picked())) do
            if o.foodGroup == group then return _G["MailworthyFriendsProfession" .. i] end
        end
    end

    it("a Food binding (mouse): made in the friends window, the friend gets what none of this account's characters eats", function()
        WowStub.state.guild = { clubId = 7, members = { { name = BOB, level = 30, online = true, classID = 5 } } }
        foods()
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.equal(BANK_ALT, previewed(ns)[ROOT_TEA], "no binding: the price rule")
        ns.RoutesUI.Show()
        for _, group in ipairs({ "healer", "tank" }) do
            _G.MailworthyFriendsAdd:Click()
            _G.MailworthyFriendsPick2:Click() -- 1 is you
            foodRow():Click()
            assert.equal(BOB, ns.RoutesUI.Picked().name, "the Food row asks what Bob eats; nothing is bound yet")
            eaterRow(group):Click()
        end
        assert.equal(2, ns.Routes.Count())
        ns.RoutesUI.Frame():Hide()
        ns.MailWindow.Refresh()
        local preview = previewed(ns)
        assert.equal(BOB, preview[ROOT_TEA], "Healer food bound: the healing tea goes to the player")
        assert.equal(TANK, preview[BISQUE], "this account's own tank comes before Bob's Tank food binding")
        assert.equal(FISHER, preview[CATFISH], "what Bob wasn't bound for goes as before")
        assert.is_nil(preview[BOAR_MEAT], "and this character's own food still stays")
        assertFoodOnlyToThem()
        local shown = {} -- every recipient is on a "To:" line before Send (AGENTS.md Safety)
        for _, to in ipairs(ns.MailWindow.Result().totals.recipients) do shown[to == "" and BANK_ALT or to] = true end
        assert.same({ [BANK_ALT] = true, [BOB] = true, [FISHER] = true, [TANK] = true }, shown)
        local lines = table.concat(ns.MailWindow.Texts().to, "\n")
        -- (four recipients: the last line names the two it folds, "+ 2 more: Tessa, Bob (see Mailing)")
        for _, who in ipairs({ "Bob", "Finn", "Tessa" }) do
            assert.truthy(lines:find(who, 1, true), who .. " is on no To: line: " .. lines)
        end
        assert.same({ "Healer food" }, { ns.MailWindow.Result().totals.byRecipient[BOB].what[1] }, "what Bob gets is named")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true, [FISHER] = true, [TANK] = true })
    end)

    it("a Food binding (controller): Cross on the Food row, then on what they eat, binds; a locked food never goes", function()
        WowStub.state.guild = { clubId = 7, members = { { name = BOB, level = 30, online = true, classID = 5 } } }
        foods()
        ns.Locks.ToggleItem(ROOT_TEA, WowStub.link(ROOT_TEA, "Root Tea"), "spec")
        local tea = WowStub.item(249868, "Triage Tea", { class = 0, subclass = 5, sell = 4, count = 5, minLevel = 25 })
        WowStub.setBag(0, 18, tea)
        WowStub.state.tooltipLines[249868] = { wellFed("22 Healing Power") }
        prices[tea.hyperlink] = 300
        WowStub.state.gamepadUI = true
        ns.Fire("MAIL_SHOW")
        mailbox()
        WowStub.state.activeFrame = MailFrame
        local watcher = _G.MailworthyPadWatcher
        local function tick() watcher.scripts.OnUpdate(watcher, 0.2) end
        local function press(name)
            WowStub.state.now = WowStub.state.now + 1
            _G[name]:Click()
            tick()
        end
        tick()
        press("MailworthyPadTriangle")
        assert.is_true(previewed(ns)[249868] ~= BOB, "no binding yet")
        ns.RoutesUI.Show(ns.MailWindow.Frame())
        tick()
        ns.Nav.Select(_G.MailworthyFriendsAdd)
        press("MailworthyPadCross")
        ns.Nav.Select(_G.MailworthyFriendsPick2)
        press("MailworthyPadCross")
        for _, row in ipairs({ assert(foodRow(), "no Food row"), false }) do
            row = row or assert(eaterRow("healer"), "no Healer food row")
            local reachable = false
            for _, c in ipairs(ns.Nav.Candidates()) do reachable = reachable or c.button == row end
            assert.is_true(reachable, "the row isn't a controller target")
            ns.Nav.Select(row)
            press("MailworthyPadCross")
        end
        assert.equal(1, ns.Routes.Count(), "Cross on the Food row, then on Healer food, made the binding")
        assert.same({ "healer", BOB }, { ns.Routes.List()[1].food, ns.Routes.List()[1].to })
        ns.Nav.Select(_G.MailworthyFriendsDone)
        press("MailworthyPadCross")
        tick()
        local preview = previewed(ns)
        assert.equal(BOB, preview[249868], "the healing tea: the player")
        assert.is_nil(preview[ROOT_TEA], "locked: it stays, binding or no binding")
        ns.Nav.Select(_G.MailworthyMailSend)
        press("MailworthyPadCross")
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true, [FISHER] = true, [TANK] = true })
    end)

    it("food to who eats it: a lock still wins; switched off in Settings, a food follows the price rule as before", function()
        foods()
        ns.Routes.Add(BOB, ns.Routes.FOOD.healer)
        ns.Locks.ToggleItem(BISQUE, WowStub.link(BISQUE, "Soothing Turtle Bisque"), "spec")
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.is_nil(previewed(ns)[BISQUE], "locked: it stays, tank or no tank")
        assert.equal(FISHER, previewed(ns)[CATFISH])
        assert.equal(BOB, previewed(ns)[ROOT_TEA])
        ns.SettingsUI.Show()
        assert.equal("Send food to who eats it: on", _G.MailworthySettingsFood:GetText())
        _G.MailworthySettingsFood:Click()
        assert.equal("Send food to who eats it: off", _G.MailworthySettingsFood:GetText())
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[CATFISH], "off: the fishing food goes to the auction house, as before")
        assert.equal(BANK_ALT, preview[BOAR_MEAT], "off: this character's food too")
        assert.equal(BANK_ALT, preview[ROOT_TEA], "off: a Food binding takes nothing")
        assert.is_nil(preview[BISQUE], "locked: it stays, on or off")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        assert.equal(0, #mailsTo(FISHER))
        assert.equal(0, #mailsTo(TANK))
    end)

    it("Return to sender and food to who eats it: Return to sender wins, the food goes back to who mailed it", function()
        taken()
        WowStub.state.inbox = { { sender = MAIN, subject = "for you", daysLeft = 29.9,
            items = { { itemID = CATFISH, name = "Bristle Whisker Catfish", count = 10 },
                { itemID = BOAR_MEAT, name = "Roasted Boar Meat", count = 5 } } } }
        TakeInboxItem(1, 1)
        ns.Fire("MAIL_SUCCESS", CATFISH)
        TakeInboxItem(1, 2)
        ns.Fire("MAIL_SUCCESS", BOAR_MEAT)
        WowStub.state.inbox = {}
        WowStub.runTimers(2)
        foods()
        WowStub.setBag(0, 14, nil) -- without the Stamina food: one recipient fewer, so each has its own To: line
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.equal(FISHER, previewed(ns)[CATFISH], "off: to the fisher")
        assert.is_nil(previewed(ns)[BOAR_MEAT], "off: this character's own food stays")
        _G.MailworthyMailReturn:Click()
        local preview = previewed(ns)
        assert.equal(MAIN, preview[CATFISH], "on: it goes back to who mailed it, not to the fisher")
        assert.equal(MAIN, preview[BOAR_MEAT], "on: the food this character eats goes back too (no hard keep)")
        assertReturnsShown()
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true, [MAIN] = true })
        assert.equal(0, #mailsTo(FISHER))
    end)

    -- Guild rules for food and potions (Guild.lua, Routes.lua; operator, 2026-12-10, on
    -- media/guild-food-prototype.html: "As but also i want to factor in the other consumes we've already
    -- mapped as binding options with this update. the health/mana pots dont have guild equivalents"; picks 1A
    -- to 7A). A new recipient kind, so: only a player the guild's template names for that kind of food or
    -- of potion, only once the player turned the guild rules on, only while that player is in this
    -- character's roster and the food or potion suits their level there, after this account's own
    -- characters, its best potions and its own bindings, a mana potion never to a warrior, shown in the
    -- preview like any recipient, never past a lock or Return to sender.
    -- Rule changed on purpose: before, a Food binding and a potions binding were never a guild rule.
    local GM, GIL, TARA, HANA, WARR = "Guild Master", "Gil Fisher", "Tara Tank", "Hana Light", "Warr Blade"
    local MINOR_HEALING, MAJOR_HEALING, MAJOR_MANA = 118, 13446, 13444
    --- This level 8 paladin's guild: Gil (30) is its fisher, Tara (22) its tank, Hana (60, a priest) gets
    --- its healer's food and its healing potions, Warr (a warrior) its Strength food and its mana potions,
    --- and a player who isn't in the roster its Caster food. The bags hold 10 fishing foods, 2 Stamina foods
    --- a level 15 eats, 5 Strength foods this paladin eats itself, 5 healing teas a level 15 drinks, and
    --- 5 Major Healing, 5 Minor Healing and 5 Major Mana potions. `use` false: this character holds
    --- the template but hasn't said whether to use it.
    local function guildConsumables(use)
        local S = WowStub.state
        S.guild = { clubId = 7, name = "Bank Of Azeroth", members = {
            { name = GM, rank = 0, online = true, level = 60, classID = 2 },
            { name = BOB, rank = 3, online = true, level = 30, classID = 8 },
            { name = GIL, rank = 3, online = true, level = 30, classID = 3 },
            { name = TARA, rank = 3, online = true, level = 22, classID = 1 },
            { name = HANA, rank = 3, online = false, level = 60, classID = 5 },
            { name = WARR, rank = 3, online = true, level = 60, classID = 1 } } }
        local function put(slot, it, price, gain)
            WowStub.setBag(0, slot, it)
            if gain then S.tooltipLines[it.itemID] = { wellFed(gain) } end
            prices[it.hyperlink] = price
        end
        local function eat(id, name, level, count) -- (a consumable of the food subclass)
            return WowStub.item(id, name, { class = 0, subclass = 5, sell = 4, count = count, minLevel = level })
        end
        put(13, eat(CATFISH, "Bristle Whisker Catfish", 15, 10), 300, "8 Fishing Skill")
        put(14, eat(BISQUE, "Soothing Turtle Bisque", 15, 2), 329, "5 Stamina")
        put(16, eat(BOAR_MEAT, "Roasted Boar Meat", 1, 5), 300, "1 Strength")
        put(17, eat(ROOT_TEA, "Root Tea", 15, 5), 300, "11 Healing Power")
        put(18, WowStub.item(MAJOR_HEALING, "Major Healing Potion", { count = 5, sell = 25, class = 0 }), 800)
        put(19, WowStub.item(MINOR_HEALING, "Minor Healing Potion", { count = 5, sell = 5, class = 0 }), 600)
        put(20, WowStub.item(MAJOR_MANA, "Major Mana Potion", { count = 5, sell = 25, class = 0 }), 800)
        local rules = {}
        for _, r in ipairs({ { "food:fishing", GIL }, { "food:tank", TARA }, { "food:strength", WARR }, { "food:healer", HANA },
            { "food:caster", "Out Sider" }, { "potions:healing", HANA }, { "potions:mana", WARR } }) do
            rules[#rules + 1] = ns.Guild.ExtraRule(r[1], r[2], 1000)
        end
        -- passed on by a plain member, as any member may; each copy names the guild master as its author
        local rev = S.serverTime - 60
        for _, m in ipairs(ns.Guild.Encode(rev, GM, {})) do ns.Fire("CHAT_MSG_ADDON", "Mailworthy", m, "GUILD", BOB) end
        for _, m in ipairs(ns.Guild.EncodeExtras(rev, GM, rules)) do ns.Fire("CHAT_MSG_ADDON", "Mailworthy", m, "GUILD", BOB) end
        if use then assert.is_true(ns.Guild.SetUse(true)) end
    end
    local GUILD_EATERS = { [GIL] = true, [TARA] = true, [HANA] = true, [WARR] = true, ["Out Sider"] = true, [GM] = true }
    --- Nothing previewed goes to a guild member (the bank alt and Bob's binding aside).
    local function assertNothingToTheGuild(preview)
        for itemID, to in pairs(preview) do
            assert.is_nil(GUILD_EATERS[to], "item " .. itemID .. " is previewed to " .. tostring(to))
        end
    end

    it("guild rules for food and potions (mouse): nothing until the player turns them on, then as previewed", function()
        guildConsumables(false)
        mailbox()
        _G.MailworthyMailButton:Click()
        assertNothingToTheGuild(previewed(ns))
        assert.equal(BANK_ALT, previewed(ns)[CATFISH], "a template the player hasn't turned on mails nothing")
        ns.SettingsUI.Show()
        _G.MailworthySettingsRouting:Click()
        _G.MailworthyFriendsGuild:Click()
        _G.MailworthyFriendsGuildRules:Click() -- "Use guild rules"
        ns.RoutesUI.Frame():Hide()
        ns.MailWindow.Refresh()
        local preview = previewed(ns)
        assert.equal(GIL, preview[CATFISH], "the fishing food: the guild's fisher")
        assert.equal(TARA, preview[BISQUE], "the Stamina food: the guild's tank, level 22")
        assert.is_nil(preview[BOAR_MEAT], "this character eats Strength food itself: it stays, guild rule or not")
        assert.equal("food", staying(BOAR_MEAT).result.kind)
        assert.equal(BANK_ALT, preview[ROOT_TEA], "a level 15 tea is nothing to the guild's level 60 healer: its own rule")
        assert.equal(HANA, preview[MAJOR_HEALING], "the healing potion this character can't use yet: the guild's")
        assert.is_nil(preview[MINOR_HEALING], "the best healing potion it can use stays first")
        assert.equal(BANK_ALT, preview[MAJOR_MANA], "the guild named a warrior for mana potions: never")
        local named = {}
        for _, to in pairs(preview) do named[to] = true end
        assert.same({ [BANK_ALT] = true, [GIL] = true, [TARA] = true, [HANA] = true }, named,
            "nobody else is named: not the warrior, not the player outside the roster")
        local shown = {} -- every recipient is on a "To:" line before Send (AGENTS.md Safety)
        for _, to in ipairs(ns.MailWindow.Result().totals.recipients) do shown[to == "" and BANK_ALT or to] = true end
        assert.same(named, shown)
        local lines = table.concat(ns.MailWindow.Texts().to, "\n")
        for _, who in ipairs({ "Gil", "Tara", "Hana" }) do
            assert.truthy(lines:find(who, 1, true), who .. " is on no To: line: " .. lines)
        end
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [GIL] = true, [TARA] = true, [HANA] = true })
        assert.equal(0, (mailed(BOAR_MEAT)))
        assert.equal(0, (mailed(MINOR_HEALING)))
        assert.equal(0, #mailsTo(WARR))
        -- counted for the guild like a profession rule's mail (pick 6A): 10 + 2 + 5 units
        local export = MailworthyAPI.v1.GetGuildExport("Bank Of Azeroth")
        assert.equal(17, export.givers[1].itemsAllTime)
    end)

    it("guild rules for food and potions (controller): Square on the row puts it back on its own rule, Cross sends", function()
        guildConsumables(true)
        WowStub.state.gamepadUI = true
        ns.Fire("MAIL_SHOW")
        mailbox()
        local watcher = _G.MailworthyPadWatcher
        local function tick() watcher.scripts.OnUpdate(watcher, 0.2) end
        local function press(name)
            WowStub.state.now = WowStub.state.now + 1
            _G[name]:Click()
            tick()
        end
        WowStub.state.activeFrame = MailFrame
        tick()
        press("MailworthyPadTriangle")
        assert.equal(GIL, previewed(ns)[CATFISH], "to the guild's fisher, shown before anything is sent")
        pageToRow(CATFISH)
        local row = assert(ns.MailWindow.RowFor(CATFISH), "the food's row isn't shown")
        local reachable = false
        for _, c in ipairs(ns.Nav.Candidates()) do reachable = reachable or c.button == row end
        assert.is_true(reachable, "the food's row isn't a controller target")
        local item
        for _, it in ipairs(ns.MailWindow.Result().mail) do
            if it.itemID == CATFISH then item = it end
        end
        assert.equal("Guild", ns.MailWindow.SegmentText(item, item.pickState), "the switch you have: Me | Guild")
        ns.Nav.Select(row)
        press("MailworthyPadSquare")
        local preview = previewed(ns)
        assert.equal(ns.Routes.MINE, ns.Routes.Picked(ns.Routes.PickKey(item)))
        assert.equal(BANK_ALT, preview[CATFISH], "Square on the row: Me, its own rule")
        assert.equal(TARA, preview[BISQUE], "the other food still follows the guild's rule")
        ns.Nav.Select(_G.MailworthyMailSend)
        press("MailworthyPadCross")
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [TARA] = true, [HANA] = true })
        assert.equal(0, #mailsTo(GIL), "nothing went to the fisher")
    end)

    it("guild rules for food and potions: a lock wins; a member the roster no longer lists or gives no level for gets nothing", function()
        guildConsumables(true)
        ns.Locks.ToggleItem(BISQUE, WowStub.link(BISQUE, "Soothing Turtle Bisque"), "spec")
        local members = WowStub.state.guild.members
        for i = #members, 1, -1 do
            if members[i].name == GIL then table.remove(members, i) end -- Gil left the guild
            if members[i] and members[i].name == HANA then members[i].level = nil end -- the roster gives no level
        end
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.is_nil(preview[BISQUE], "locked: it stays, guild rule or not")
        assert.equal(BANK_ALT, preview[CATFISH], "its player left the guild: the food's own rule")
        assert.equal(BANK_ALT, preview[MAJOR_HEALING], "no level in the roster: the potion's own rule")
        assertNothingToTheGuild(preview)
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("guild rules for food and potions: off in one press, or Send food to who eats it off, and nothing of it goes", function()
        guildConsumables(true)
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.equal(GIL, previewed(ns)[CATFISH])
        ns.SettingsUI.Show()
        _G.MailworthySettingsFood:Click() -- "Send food to who eats it: off"
        assert.equal(BANK_ALT, previewed(ns)[CATFISH], "food off: no food rule takes anything")
        assert.equal(HANA, previewed(ns)[MAJOR_HEALING], "the potions rule is no food rule")
        _G.MailworthySettingsFood:Click()
        ns.SettingsUI.Frame():Hide()
        assert.equal(GIL, previewed(ns)[CATFISH])
        _G.MailworthyMailGuildRules:Click() -- "Guild rules: on" -> off
        local preview = previewed(ns)
        assertNothingToTheGuild(preview)
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("the guild master's own rules (mouse, then controller): made in the Guild window, published, mailed as previewed", function()
        guildConsumables(false)
        WowStub.state.guild.rank = 0 -- this character is the guild master now
        MailworthyDB.guildTemplates, MailworthyDB.guildExtras = nil, nil -- and nobody published anything yet
        table.remove(WowStub.state.guild.members) -- (without Warr: the members fit one page of step 1)
        local function memberRow(name)
            local at
            for i, c in ipairs(ns.RoutesUI.Candidates()) do if c.name == name then at = i end end
            assert(at and at <= ns.RoutesUI.CANDIDATE_ROWS, name .. " isn't on the first page")
            return _G["MailworthyFriendsPick" .. at]
        end
        local function optionRow(field, value)
            for i, o in ipairs(ns.RoutesUI.Options(ns.RoutesUI.Picked(), true)) do
                if o[field] == value then return _G["MailworthyFriendsProfession" .. i] end
            end
        end
        mailbox()
        _G.MailworthyMailButton:Click()
        assertNothingToTheGuild(previewed(ns))
        -- mouse: Fishing food to Gil
        ns.RoutesUI.ShowGuild(ns.MailWindow.Frame())
        _G.MailworthyFriendsAdd:Click()
        memberRow(GIL):Click()
        assert(optionRow("food", true), "no Food row for a guild rule"):Click()
        assert(eaterRow("fishing"), "no Fishing food row"):Click()
        assert.equal(0, ns.Routes.Count(), "a draft mails nothing")
        -- controller: Healing potions to Hana
        WowStub.state.gamepadUI = true
        ns.Fire("MAIL_SHOW")
        WowStub.state.activeFrame = MailFrame
        local watcher = _G.MailworthyPadWatcher
        local function tick() watcher.scripts.OnUpdate(watcher, 0.2) end
        local function press(name)
            WowStub.state.now = WowStub.state.now + 1
            _G[name]:Click()
            tick()
        end
        tick()
        for _, button in ipairs({ _G.MailworthyFriendsAdd, memberRow, optionRow }) do
            if button == memberRow then button = memberRow(HANA) end
            if button == optionRow then button = assert(optionRow("potions", "healing"), "no Healing potions row") end
            local reachable = false
            for _, c in ipairs(ns.Nav.Candidates()) do reachable = reachable or c.button == button end
            assert.is_true(reachable, tostring(button:GetText()) .. " isn't a controller target")
            ns.Nav.Select(button)
            press("MailworthyPadCross")
        end
        assert.equal("Fishing food to Gil Fisher, Healing potions to Hana Light", ns.Guild.RulesText(ns.Guild.DraftExtras()))
        assert.equal(0, ns.Routes.Count(), "still a draft")
        ns.Nav.Select(_G.MailworthyFriendsPublish)
        press("MailworthyPadCross") -- "Sure?"
        assert.equal(0, ns.Routes.Count())
        press("MailworthyPadCross")
        assert.equal(2, ns.Routes.Count(), "published: the author's own copy is on")
        ns.Nav.Select(_G.MailworthyFriendsDone)
        press("MailworthyPadCross")
        tick()
        local preview = previewed(ns)
        assert.equal(GIL, preview[CATFISH])
        assert.equal(HANA, preview[MAJOR_HEALING])
        assert.equal(BANK_ALT, preview[BISQUE], "no rule for it: its own rule")
        ns.Nav.Select(_G.MailworthyMailSend)
        press("MailworthyPadCross")
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [GIL] = true, [HANA] = true })
    end)

    it("Return to sender and guild rules for food and potions: Return to sender wins", function()
        taken()
        WowStub.state.inbox = { { sender = MAIN, subject = "for you", daysLeft = 29.9,
            items = { { itemID = CATFISH, name = "Bristle Whisker Catfish", count = 10 },
                { itemID = MAJOR_HEALING, name = "Major Healing Potion", count = 5 } } } }
        TakeInboxItem(1, 1)
        ns.Fire("MAIL_SUCCESS", CATFISH)
        TakeInboxItem(1, 2)
        ns.Fire("MAIL_SUCCESS", MAJOR_HEALING)
        WowStub.state.inbox = {}
        WowStub.runTimers(2)
        guildConsumables(true)
        WowStub.setBag(0, 14, nil) -- without the Stamina food: one recipient fewer on the To: lines
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.equal(GIL, previewed(ns)[CATFISH], "off: to the guild's fisher")
        assert.equal(HANA, previewed(ns)[MAJOR_HEALING], "off: to the guild's healer")
        _G.MailworthyMailReturn:Click()
        local preview = previewed(ns)
        assert.equal(MAIN, preview[CATFISH], "on: it goes back to who mailed it, not to the guild")
        assert.equal(MAIN, preview[MAJOR_HEALING], "on: the potion too")
        assertReturnsShown()
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true, [MAIN] = true })
        assert.equal(0, #mailsTo(GIL))
        assert.equal(0, #mailsTo(HANA))
    end)

    it("Return to sender and a bank pin: Return to sender wins, the pinned item goes back to who mailed it", function()
        -- operator, 2026-11-13: "return to sender should win" (Codex review asked which wins).
        taken()
        ns.Pins.Set(2592, WowStub.link(2592, "Wool Cloth"), ns.Pins.BANK, "spec") -- Bob mailed it
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.equal(BANK_ALT, previewed(ns)[2592], "Return to sender off: the pin sends it to the bank alt")
        _G.MailworthyMailReturn:Click()
        local preview = previewed(ns)
        assert.equal(BOB, preview[2592], "on: back to Bob, pinned or not")
        assert.equal(MAIN, preview[3001])
        assertReturnsShown()
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true, [MAIN] = true })
        assertReturnSubjects({ [BOB] = true, [MAIN] = true })
    end)

    it("Return to sender and a bank-here pin: Return to sender still wins", function()
        -- Operator, 2026-11-13: "Return wins" for a bank-here pin too.
        taken()
        ns.Pins.Set(2592, WowStub.link(2592, "Wool Cloth"), ns.Pins.BANK, "spec") -- Bob mailed it
        ns.Pins.SetMode(ns.Pins.HERE, "spec")
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.is_nil(previewed(ns)[2592], "Return to sender off: the pin keeps it here")
        _G.MailworthyMailReturn:Click()
        local preview = previewed(ns)
        assert.equal(BOB, preview[2592], "on: back to Bob, pinned or not")
        assertReturnsShown()
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true, [MAIN] = true })
    end)

    it("Return to sender and a vendor pin: Return to sender still wins, like over every pin", function()
        taken()
        ns.Pins.Set(2592, WowStub.link(2592, "Wool Cloth"), ns.Pins.VENDOR, "spec") -- Bob mailed it
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.is_nil(previewed(ns)[2592], "Return to sender off: the vendor pin keeps it")
        _G.MailworthyMailReturn:Click()
        local preview = previewed(ns)
        assert.equal(BOB, preview[2592], "on: back to Bob, pinned or not")
        assertReturnsShown()
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true, [MAIN] = true })
    end)

    it("Return to sender pressed twice: back to normal, nothing goes back", function()
        taken()
        mailbox()
        _G.MailworthyMailButton:Click()
        _G.MailworthyMailReturn:Click()
        _G.MailworthyMailReturn:Click()
        assert.is_false(ns.Widgets.IsToggled(_G.MailworthyMailReturn))
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[2592])
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("Return to sender on the bank alt (controller): only the senders get mail, its own share stays", function()
        -- operator, 2026-11-08: "mailworthy bank alt view should still allow mail automation, it should
        -- default to returning to sender"
        taken()
        ns.Config.SetBankAltHere()
        WowStub.state.gamepadUI = true
        mailbox()
        WowStub.state.activeFrame = MailFrame
        local watcher = _G.MailworthyPadWatcher
        local function tick() watcher.scripts.OnUpdate(watcher, 0.2) end
        local function press(name)
            WowStub.state.now = WowStub.state.now + 1
            _G[name]:Click()
            tick()
        end
        tick()
        press("MailworthyPadTriangle")
        assert.is_true(ns.MailWindow.Frame():IsShown(), "the bank alt's Triangle opens the window")
        assert.is_nil(next(previewed(ns)), "nothing to mail from the bank alt until Return to sender")
        local reachable = false
        for _, c in ipairs(ns.Nav.Candidates()) do reachable = reachable or c.button == _G.MailworthyMailReturn end
        assert.is_true(reachable, "Return to sender isn't a controller target")
        ns.Nav.Select(_G.MailworthyMailReturn)
        press("MailworthyPadCross")
        local preview = previewed(ns)
        assert.same({ [2592] = BOB, [3001] = MAIN }, preview)
        assertReturnsShown()
        ns.Nav.Select(_G.MailworthyMailSend)
        press("MailworthyPadCross")
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BOB] = true, [MAIN] = true })
        assertReturnSubjects({ [BOB] = true, [MAIN] = true })
    end)

    --- A hunter with a bow: a priced stack of arrows (worth listing) and unpriced bullets in the bags.
    local function ammoBags()
        WowStub.equipRanged(WowStub.item(2504, "Worn Shortbow", { class = 2, subclass = 2 }))
        local arrows = WowStub.item(3030, "Razor Arrow", { count = 200, sell = 0, class = 6, subclass = 2 })
        WowStub.setBag(0, 16, arrows)
        prices[arrows.hyperlink] = 25 -- 50s a stack: clears the minimum gain
        WowStub.setBag(0, 17, WowStub.item(3033, "Solid Shot", { count = 200, sell = 0, class = 6, subclass = 3 }))
    end

    -- `kind`: the verdict's kind (Valuation.KINDS), not its wording (verdict_kinds_spec rewords them all).
    local function staysAs(itemID, kind)
        for _, item in ipairs(ns.MailWindow.Result().keep) do
            if item.itemID == itemID then return assert.equal(kind, item.result.kind) end
        end
        error("item " .. itemID .. " isn't on the Staying list")
    end

    it("ammo (mouse): the arrows the bow fires stay, bank-pinned and mailed by Bob too; the bullets go", function()
        -- operator, 2026-11-14: ammo is a hard keep, "Matching type only"
        ammoBags()
        ns.Fire("MAIL_SHOW")
        WowStub.state.inbox = { { sender = BOB, subject = "for you", daysLeft = 29.9,
            items = { { itemID = 3030, name = "Razor Arrow", count = 200 } } } }
        TakeInboxItem(1, 1)
        ns.Fire("MAIL_SUCCESS", 3030)
        WowStub.state.inbox = {}
        WowStub.runTimers(2)
        ns.Pins.Set(3030, WowStub.link(3030, "Razor Arrow"), ns.Pins.BANK, "spec")
        mailbox()
        _G.MailworthyMailButton:Click()
        _G.MailworthyMailReturn:Click()
        assert.is_true(ns.Returns.On())
        local preview = previewed(ns)
        assert.is_nil(preview[3030], "the bow's arrows stay: pinned, priced and mailed by Bob")
        staysAs(3030, "ammo")
        assert.equal(BANK_ALT, preview[3033], "a bow doesn't fire bullets: they go like any unpriced item")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
    end)

    it("ammo (controller) without Auctionator: Cross on Send mails the bullets, never the bow's arrows", function()
        _G.Auctionator = nil
        ammoBags()
        WowStub.state.gamepadUI = true
        ns.Fire("MAIL_SHOW")
        mailbox()
        WowStub.state.activeFrame = MailFrame
        local watcher = _G.MailworthyPadWatcher
        local function tick() watcher.scripts.OnUpdate(watcher, 0.2) end
        local function press(name)
            WowStub.state.now = WowStub.state.now + 1
            _G[name]:Click()
            tick()
        end
        tick()
        press("MailworthyPadTriangle")
        local preview = previewed(ns)
        assert.is_nil(preview[3030], "white arrows the bow fires stay without a price source")
        staysAs(3030, "ammo")
        assert.equal(BANK_ALT, preview[3033], "white bullets go, as any white item without a price source")
        ns.Nav.Select(_G.MailworthyMailSend)
        press("MailworthyPadCross")
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    --- The mails that went, checked against the preview (a run that was stopped or refused went
    --- only part of the way): what each carried was previewed for that recipient, and the log
    --- holds exactly those mails.
    local function assertSafeSoFar(preview, allowed, mails)
        assert.equal(mails, #WowStub.state.sent)
        local partial = {}
        for _, carried in ipairs(WowStub.state.sentItems) do
            for _, it in ipairs(carried) do partial[it.itemID] = preview[it.itemID] or "not previewed" end
        end
        if mails > 0 then return assertSafeAndComplete(ns, partial, allowed) end
        for _, e in ipairs(ns.Ledger.Store().log) do assert.are_not.equal("sent", e.dir, "logged a mail that never went") end
    end

    it("Stop mid-run (mouse): the mail on its way is counted, no later mail goes, the log holds exactly what went", function()
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        local send = _G.MailworthyMailSend
        send:Click()
        WowStub.runTimers()
        assert.equal(1, #WowStub.state.sent, "the first mail is with the game")
        send:Click() -- Stop
        assert.is_true(ns.Mailer.Busy(), "it waits for the game's answer for the mail it can't call back")
        ns.Fire("MAIL_SEND_SUCCESS")
        for _ = 1, 3 do
            WowStub.runTimers()
            ns.Fire("MAIL_SEND_SUCCESS")
        end
        assert.is_false(ns.Mailer.Busy())
        assert.equal(0, #WowStub.state.attached, "nothing left on the send tab")
        assertSafeSoFar(preview, { [BANK_ALT] = true }, 1)
        assert.truthy(ns.Mailer.Status():find("^Stopped after 1 of %d+ mail%(s%): stopped by you"), ns.Mailer.Status())
        assert.is_true(#ns.MailWindow.Result().mail > 0, "the rest is still on the list")
        -- A second press of Send mails the rest, as previewed.
        local rest = previewed(ns)
        send:Click()
        deliver(ns)
        for itemID, to in pairs(rest) do preview[itemID] = to end
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("combat with a mail on its way: the run stops, and the mail the game then confirms is in the log", function()
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        _G.MailworthyMailSend:Click()
        WowStub.runTimers()
        assert.equal(1, #WowStub.state.sent)
        ns.Fire("PLAYER_REGEN_DISABLED")
        assert.is_false(ns.Mailer.Busy())
        ns.Fire("MAIL_SEND_SUCCESS")
        for _ = 1, 3 do
            WowStub.runTimers()
            ns.Fire("MAIL_SEND_SUCCESS")
        end
        assertSafeSoFar(preview, { [BANK_ALT] = true }, 1)
    end)

    it("Stop before the first mail leaves (controller): everything attached goes back, nothing is mailed or logged", function()
        WowStub.state.gamepadUI = true
        WowStub.state.activeFrame = MailFrame
        mailbox()
        local watcher = _G.MailworthyPadWatcher
        watcher.scripts.OnUpdate(watcher, 0.2)
        _G.MailworthyPadTriangle:Click()
        watcher.scripts.OnUpdate(watcher, 0.2)
        local preview = previewed(ns)
        ns.Nav.Select(_G.MailworthyMailSend)
        WowStub.state.now = WowStub.state.now + 1
        _G.MailworthyPadCross:Click() -- Send
        assert.is_true(ns.Mailer.Busy())
        assert.is_true(#WowStub.state.attached > 0)
        WowStub.state.now = WowStub.state.now + 1
        _G.MailworthyPadCross:Click() -- Stop
        assert.is_false(ns.Mailer.Busy())
        assert.equal(0, #WowStub.state.attached)
        for _ = 1, 3 do
            WowStub.runTimers()
            ns.Fire("MAIL_SEND_SUCCESS")
        end
        assertSafeSoFar(preview, { [BANK_ALT] = true }, 0)
    end)

    it("short on postage: Send is greyed out and nothing is sent, by the button or by the mailer itself", function()
        WowStub.state.gold = 31 -- one stack's postage; the list needs far more
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        local send = _G.MailworthyMailSend
        assert.is_false(send:IsEnabled())
        assert.truthy(tostring(send.text):find("^Postage: "), tostring(send.text))
        send:Click()
        assert.is_false(ns.Mailer.Start(ns.MailWindow.Result().mail, BANK_ALT))
        for _ = 1, 3 do
            WowStub.runTimers()
            ns.Fire("MAIL_SEND_SUCCESS")
        end
        assertSafeSoFar(preview, { [BANK_ALT] = true }, 0)
        assert.equal(0, #WowStub.state.attached)
        -- With the money, the same list goes as previewed.
        WowStub.state.gold = 100000
        ns.Fire("PLAYER_MONEY")
        assert.is_true(send:IsEnabled())
        send:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("money that runs out mid-run: the mail being built is given back, only the mails paid for went", function()
        WowStub.state.gold = 100000
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        _G.MailworthyMailSend:Click()
        WowStub.runTimers()
        assert.equal(1, #WowStub.state.sent)
        WowStub.state.gold = 1 -- spent elsewhere while the first mail was on its way
        ns.Fire("MAIL_SEND_SUCCESS")
        for _ = 1, 3 do
            WowStub.runTimers()
            ns.Fire("MAIL_SEND_SUCCESS")
        end
        assert.is_false(ns.Mailer.Busy())
        assert.equal(0, #WowStub.state.attached)
        assertSafeSoFar(preview, { [BANK_ALT] = true }, 1)
        assert.truthy(ns.Mailer.Status():find("postage for mail 2", 1, true), ns.Mailer.Status())
    end)

    -- The money reserve (operator, 2026-11-14: "mailworthy won't spend your last money on mailing
    -- items, you should always have a reserve of 5s"): postage never leaves less than 5s.
    local function postageOf(mail)
        local need = 0
        for _, item in ipairs(mail) do need = need + item.result.postage end
        return need
    end

    it("a 5s reserve: enough for the postage alone sends nothing; postage and 5s sends what was previewed", function()
        WowStub.state.gold = 100000
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        local need = postageOf(ns.MailWindow.Result().mail)
        assert.truthy(need > 0)
        WowStub.state.gold = need + ns.Mailer.RESERVE - 1
        ns.Fire("PLAYER_MONEY")
        local send = _G.MailworthyMailSend
        assert.is_false(send:IsEnabled())
        assert.truthy(tostring(send.text):find("^Postage: "), tostring(send.text))
        send:Click()
        assert.is_false(ns.Mailer.Start(ns.MailWindow.Result().mail, BANK_ALT))
        for _ = 1, 3 do
            WowStub.runTimers()
            ns.Fire("MAIL_SEND_SUCCESS")
        end
        assertSafeSoFar(preview, { [BANK_ALT] = true }, 0)
        assert.equal(0, #WowStub.state.attached)
        WowStub.state.gold = need + ns.Mailer.RESERVE
        ns.Fire("PLAYER_MONEY")
        assert.is_true(send:IsEnabled())
        send:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("a 5s reserve mid-run: once a mail's postage would leave less than 5s, it is given back and the run stops", function()
        WowStub.state.gold = 100000
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        _G.MailworthyMailSend:Click()
        WowStub.runTimers()
        assert.equal(1, #WowStub.state.sent)
        -- Spent elsewhere while the first mail was on its way: enough for any postage, not for 5s on top.
        WowStub.state.gold = ns.Mailer.RESERVE + WowStub.state.postage - 1 -- one stack's postage, 1c short of 5s on top
        ns.Fire("MAIL_SEND_SUCCESS")
        for _ = 1, 3 do
            WowStub.runTimers()
            ns.Fire("MAIL_SEND_SUCCESS")
        end
        assert.is_false(ns.Mailer.Busy())
        assert.equal(0, #WowStub.state.attached)
        assertSafeSoFar(preview, { [BANK_ALT] = true }, 1)
        assert.truthy(ns.Mailer.Status():find("postage for mail 2", 1, true), ns.Mailer.Status())
        assert.truthy(ns.Mailer.Status():find("keeps 5s", 1, true), ns.Mailer.Status())
    end)

    -- A crafter of your own (QoL pass F, 2026-11-09): the window offers a binding to a known
    -- character of this account. A new way a recipient gets added, so: only once the player
    -- pressed Bind, only as previewed after that, and never when the offer was left or declined.
    local SADIE = "Sadie Ember"
    local function ownEnchanter()
        MailworthyDB.characters[ns.Characters.Key(SADIE, "Classic Beta PvP", "Alliance")] = {
            name = SADIE, realm = "Classic Beta PvP", faction = "Alliance", class = "MAGE", level = 30,
            professions = { { name = "Enchanting", skillLine = ENCHANTING, rank = 140 } },
        }
        -- 9s: under the 10s cap the offered binding starts with (operator, 2026-11-11; it was 5g)
        prices[WowStub.link(6515, "Spellbinder Robes")] = 900
    end
    local function sentTo(name)
        local n = 0
        for _, mail in ipairs(WowStub.state.sent) do if mail.name == name then n = n + 1 end end
        return n
    end

    it("an own-crafter offer accepted (mouse): previewed to that character, then exactly that is sent", function()
        ownEnchanter()
        mailbox()
        _G.MailworthyMailButton:Click()
        local offer = ns.MailWindow.Offer()
        assert.truthy(offer, "the green robes would go to this account's enchanter")
        assert.equal(SADIE, offer.name)
        for _, to in pairs(previewed(ns)) do assert.are_not.equal(SADIE, to, "offered, not bound: nothing goes there yet") end
        _G.MailworthyMailOfferBind:Click()
        local preview = previewed(ns)
        assert.equal(SADIE, preview[6515], "the list shows the robes going to her before anything is sent")
        for _, item in ipairs(offer.items) do assert.equal(SADIE, preview[item.itemID]) end
        local toSadie = 0
        for _, to in pairs(preview) do if to == SADIE then toSadie = toSadie + 1 end end
        assert.equal(offer.count, toSadie, "Bind took what the offer said, no more")
        assert.truthy(table.concat(ns.MailWindow.Texts().to, "\n"):find(SADIE, 1, true), "named on a To: line")
        assert.is_nil(ns.MailWindow.Offer(), "bound: no second offer for the same profession")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [SADIE] = true })
        assert.is_true(sentTo(SADIE) >= 1)
    end)

    it("an own-crafter offer accepted (controller): Cross on Bind, then Send mails as previewed", function()
        ownEnchanter()
        WowStub.state.gamepadUI = true
        WowStub.state.activeFrame = MailFrame
        mailbox()
        local watcher = _G.MailworthyPadWatcher
        watcher.scripts.OnUpdate(watcher, 0.2)
        _G.MailworthyPadTriangle:Click()
        watcher.scripts.OnUpdate(watcher, 0.2)
        assert.is_true(_G.MailworthyMailOfferBind:IsShown())
        ns.Nav.Select(_G.MailworthyMailOfferBind)
        WowStub.state.now = WowStub.state.now + 1
        _G.MailworthyPadCross:Click()
        local preview = previewed(ns)
        assert.equal(SADIE, preview[6515])
        ns.Nav.Select(_G.MailworthyMailSend)
        WowStub.state.now = WowStub.state.now + 1
        _G.MailworthyPadCross:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [SADIE] = true })
    end)

    it("an own-crafter offer left alone, or declined: nothing ever goes to that character", function()
        ownEnchanter()
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.truthy(ns.MailWindow.Offer())
        local preview = previewed(ns)
        _G.MailworthyMailSend:Click() -- the offer is on screen and was not pressed
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        assert.equal(0, sentTo(SADIE))
        assert.equal(0, ns.Routes.Count(), "no binding was made")
        -- Declined: gone for good for that character and profession, and still nothing goes there.
        WowStub.setBag(0, 8, WowStub.item(6515, "Spellbinder Robes", { quality = 2, sell = 300, class = 4, level = 20 }))
        ns.Fire("BAG_UPDATE_DELAYED")
        assert.truthy(ns.MailWindow.Offer())
        _G.MailworthyMailOfferNot:Click()
        assert.is_nil(ns.MailWindow.Offer())
        assert.is_false(_G.MailworthyMailOfferBind:IsShown())
        preview = previewed(ns)
        assert.equal(BANK_ALT, preview[6515])
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assert.equal(0, sentTo(SADIE))
        assert.equal(0, ns.Routes.Count())
    end)

    -- Bindings for your alts' professions, suggested at login (operator, 2026-12-06: "For every alt i have
    -- when i log in, i want to suggest mailworthy bindings next login"; media/alt-bindings-prototype.html):
    -- the Suggested bindings window opens by itself, with the mouse a few seconds after login, with a
    -- controller beside the Mailworthy window at the next mailbox. A new way a recipient gets added, so: only
    -- once Bind is pressed there, only as previewed after that, never past a hard keep, and never when the
    -- window was left alone or answered "Not for".
    local function loggedIn() WowStub.runTimers(ns.Suggest.LOGIN_DELAY) end

    it("an alt's binding suggested at login (mouse): nothing goes to it until Bind; then exactly what was previewed", function()
        ownEnchanter()
        loggedIn()
        assert.is_true(ns.SuggestUI.Frame():IsShown(), "the window opened by itself")
        assert.equal(0, ns.Routes.Count(), "suggested, never bound without a press")
        mailbox()
        _G.MailworthyMailButton:Click()
        for _, to in pairs(previewed(ns)) do assert.are_not.equal(SADIE, to, "suggested, not bound: nothing goes there yet") end
        _G.MailworthySuggestBind1:Click()
        local preview = previewed(ns)
        assert.equal(SADIE, preview[6515], "the list shows the robes going to her before anything is sent")
        assert.truthy(table.concat(ns.MailWindow.Texts().to, "\n"):find(SADIE, 1, true), "named on a To: line")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [SADIE] = true })
        assert.is_true(sentTo(SADIE) >= 1)
    end)

    it("an alt's binding suggested at login (controller): the window waits for the mailbox; Cross on Bind, then Send", function()
        ownEnchanter()
        WowStub.state.gamepadUI = true
        loggedIn()
        assert.is_false(ns.SuggestUI.Frame():IsShown(), "not in the open world: it would take the D-pad")
        WowStub.state.activeFrame = MailFrame
        mailbox()
        local watcher = _G.MailworthyPadWatcher
        watcher.scripts.OnUpdate(watcher, 0.2)
        _G.MailworthyPadTriangle:Click()
        watcher.scripts.OnUpdate(watcher, 0.2)
        assert.is_true(ns.SuggestUI.Frame():IsShown(), "it opened with the Mailworthy window")
        assert.equal(0, ns.Routes.Count())
        ns.Nav.Select(_G.MailworthySuggestBind1)
        WowStub.state.now = WowStub.state.now + 1
        _G.MailworthyPadCross:Click()
        assert.truthy(ns.Routes.Get(ns.Routes.Key(ENCHANTING, SADIE)), "Cross on Bind")
        WowStub.state.now = WowStub.state.now + 1
        _G.MailworthyPadCircle:Click()
        watcher.scripts.OnUpdate(watcher, 0.2)
        assert.is_false(ns.SuggestUI.Frame():IsShown(), "Circle closes it: back in the Mailworthy window")
        local preview = previewed(ns)
        assert.equal(SADIE, preview[6515])
        assert.truthy(table.concat(ns.MailWindow.Texts().to, "\n"):find(SADIE, 1, true), "named on a To: line")
        ns.Nav.Select(_G.MailworthyMailSend)
        WowStub.state.now = WowStub.state.now + 1
        _G.MailworthyPadCross:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [SADIE] = true })
        assert.is_true(sentTo(SADIE) >= 1)
    end)

    it("an alt's binding suggested at login, left alone or answered Not for: nothing ever goes to that character", function()
        ownEnchanter()
        loggedIn()
        assert.is_true(ns.SuggestUI.Frame():IsShown())
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        _G.MailworthyMailSend:Click() -- the window is open beside the list and nothing in it was pressed
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        assert.equal(0, sentTo(SADIE))
        assert.equal(0, ns.Routes.Count(), "no binding was made")
        -- Not for: gone for that character and profession, at the mailbox too, and still nothing goes there.
        _G.MailworthySuggestNot1:Click()
        _G.MailworthySuggestDone:Click()
        assert.is_false(ns.SuggestUI.Frame():IsShown())
        WowStub.setBag(0, 8, WowStub.item(6515, "Spellbinder Robes", { quality = 2, sell = 300, class = 4, level = 20 }))
        ns.Fire("BAG_UPDATE_DELAYED")
        assert.is_nil(ns.MailWindow.Offer(), "declined in the window: the mailbox doesn't offer it either")
        preview = previewed(ns)
        assert.equal(BANK_ALT, preview[6515])
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assert.equal(0, sentTo(SADIE))
        assert.equal(0, ns.Routes.Count())
        ns.Fire("PLAYER_LOGIN")
        loggedIn()
        assert.is_false(ns.SuggestUI.Frame():IsShown(), "and the next login opens nothing")
    end)

    -- Suggested bindings (operator, 2026-11-22; docs/RECOMMENDATIONS.md): a crafter in the group is offered
    -- a short-lived binding, "While grouped", an alt "This visit". A new way a recipient gets added, so:
    -- only once pressed, only as previewed after that, never past a hard keep (the Silk Cloth in use), and
    -- gone once they leave the group or the visit is over.
    local GRACE = "Grace Thorn"
    local function tailorInGroup()
        WowStub.state.guild = { clubId = 7, name = "Bank Of Azeroth", members = {
            { name = GRACE, level = 26, online = true, professions = { 197 }, ranks = { 80 } } } }
        WowStub.state.group = { members = { { name = GRACE, online = true } } }
        -- Linen under the 10s cap; the Wool Cloth (90s each) is over it and follows the normal rule.
        WowStub.setBag(0, 13, WowStub.item(2589, "Linen Cloth", { count = 20, sell = 10, class = 7, subclass = 5 }))
        prices[WowStub.link(2589, "Linen Cloth")] = 40
    end
    local function countTo(preview, name)
        local n = 0
        for _, to in pairs(preview) do if to == name then n = n + 1 end end
        return n
    end

    it("a group member's suggestion taken While grouped (mouse): previewed to them, then exactly that is sent", function()
        tailorInGroup()
        mailbox()
        _G.MailworthyMailButton:Click()
        local suggestion = ns.MailWindow.Offer()
        assert.truthy(suggestion, "the linen would go to the tailor in the group")
        assert.equal(GRACE, suggestion.name)
        assert.equal("While grouped", _G.MailworthyMailOfferVisit.text)
        assert.equal(0, countTo(previewed(ns), GRACE), "suggested, not bound: nothing goes there yet")
        _G.MailworthyMailOfferVisit:Click()
        local preview = previewed(ns)
        assert.equal(GRACE, preview[2589], "the list shows the linen going to her before anything is sent")
        assert.equal(BANK_ALT, preview[2592], "the wool is over the cap: the normal rule")
        assert.is_nil(preview[4306], "the Silk Cloth in use never goes")
        assert.equal(suggestion.count, countTo(preview, GRACE), "it took what the suggestion said, no more")
        assert.truthy(table.concat(ns.MailWindow.Texts().to, "\n"):find(GRACE, 1, true), "named on a To: line")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [GRACE] = true })
        assert.is_true(sentTo(GRACE) >= 1)
        assert.equal(0, ns.Routes.Count() - #ns.Routes.Temp(), "nothing saved: it lasts while grouped")
    end)

    it("a group member's suggestion taken While grouped (controller): Cross on it, then Send mails as previewed", function()
        tailorInGroup()
        WowStub.state.gamepadUI = true
        WowStub.state.activeFrame = MailFrame
        mailbox()
        local watcher = _G.MailworthyPadWatcher
        watcher.scripts.OnUpdate(watcher, 0.2)
        _G.MailworthyPadTriangle:Click()
        watcher.scripts.OnUpdate(watcher, 0.2)
        assert.is_true(_G.MailworthyMailOfferVisit:IsShown())
        ns.Nav.Select(_G.MailworthyMailOfferVisit)
        WowStub.state.now = WowStub.state.now + 1
        _G.MailworthyPadCross:Click()
        local preview = previewed(ns)
        assert.equal(GRACE, preview[2589])
        ns.Nav.Select(_G.MailworthyMailSend)
        WowStub.state.now = WowStub.state.now + 1
        _G.MailworthyPadCross:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [GRACE] = true })
    end)

    it("a While grouped binding ends when they leave the group: nothing goes to them after", function()
        tailorInGroup()
        mailbox()
        _G.MailworthyMailButton:Click()
        _G.MailworthyMailOfferVisit:Click()
        assert.equal(GRACE, previewed(ns)[2589])
        WowStub.state.group = nil -- she left before Send
        ns.Fire("GROUP_ROSTER_UPDATE")
        assert.equal(0, #ns.Routes.Temp())
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assert.equal(0, sentTo(GRACE), "nothing to a player no longer bound")
        ns.MailWindow.Refresh()
        assert.equal(0, countTo(previewed(ns), GRACE))
    end)

    it("a group member leaving mid-send: the run pressed finishes as previewed, then the binding ends (Codex review)", function()
        tailorInGroup()
        mailbox()
        _G.MailworthyMailButton:Click()
        _G.MailworthyMailOfferVisit:Click()
        local preview = previewed(ns)
        assert.equal(GRACE, preview[2589])
        _G.MailworthyMailSend:Click()
        assert.is_true(ns.Mailer.Busy())
        WowStub.state.group = nil
        ns.Fire("GROUP_ROSTER_UPDATE")
        assert.equal(1, #ns.Routes.Temp(), "nothing changes the list during a run")
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [GRACE] = true })
        assert.equal(0, #ns.Routes.Temp(), "ended once the run was over")
        ns.MailWindow.Refresh()
        assert.equal(0, countTo(previewed(ns), GRACE))
    end)

    it("a suggestion left alone, or Not now: nothing goes to the group member", function()
        tailorInGroup()
        mailbox()
        _G.MailworthyMailButton:Click()
        _G.MailworthyMailSuggestNotNow:Click()
        assert.is_nil(ns.MailWindow.Offer())
        local preview = previewed(ns)
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        assert.equal(0, sentTo(GRACE))
        assert.equal(0, ns.Routes.Count())
    end)

    it("an alt's suggestion taken This visit: sent as previewed, and over when the mailbox closes", function()
        ownEnchanter()
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.equal("This visit", _G.MailworthyMailOfferVisit.text)
        _G.MailworthyMailOfferVisit:Click()
        local preview = previewed(ns)
        assert.equal(SADIE, preview[6515])
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [SADIE] = true })
        ns.Fire("MAIL_CLOSED")
        assert.equal(0, ns.Routes.Count(), "this visit is over: no binding left")
    end)

    -- Paybacks (operator, 2026-11-22; Paybacks.lua): something this character made that a player it owes could
    -- use (their Mailworthy's needs note: Bob's bags hold 6, this bag holds 8). A new recipient kind, so: off
    -- until the row's pick names Bob, only as previewed, never past a hard keep, nothing to Bob when left alone.
    local function paybackSetup()
        ns.Ledger.Store().players["bob surname"] = { name = BOB, received = 17400, sent = 0, inItems = {}, outItems = {}, at = 1 }
        -- Under this character's own profession (MyCrafts reads only those): the recipe is what matters here.
        MailworthyDB.tierCheck = { [ns.Characters.Key(ns.Characters.Current())] = { [186] = { rank = 100,
            crafts = { [5763] = { recipe = "Woolen Bag", reagents = { [2997] = 3, [2320] = 1 } } } } } }
        ns.Comms.Hear(BOB, ns.Paybacks.EncodeNeeds(BOB, ns.PlayerName(), WowStub.state.serverTime,
            { level = 24, class = "HUNTER", bags = { 6, 6, 6, 6 } }), "WHISPER")
        WowStub.setBag(0, 14, WowStub.item(5763, "Woolen Bag", { class = 1, subclass = 0, sell = 50 }))
        WowStub.state.tooltipLines[5763] = { "8 Slot Bag" }
    end
    local function pageTo(itemID) -- the bag's row may be on a later page of the Mailing list
        for _ = 1, 5 do
            if ns.MailWindow.PickFor(itemID) then return end
            _G.MailworthyMailPage:Click()
        end
    end
    local function paybackSubject()
        for _, mail in ipairs(WowStub.state.sent) do
            if mail.name == BOB then return mail.subject end
        end
    end

    it("a payback picked (mouse): previewed to the player owed, sent as previewed, its subject says so", function()
        paybackSetup()
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.are_not.equal(BOB, previewed(ns)[5763], "off until picked")
        pageTo(5763)
        local pick = ns.MailWindow.PickFor(5763)
        assert.truthy(pick, "the bag's row has the pick button")
        pick:Click()
        local preview = previewed(ns)
        assert.equal(BOB, preview[5763], "picked: to Bob, in the list before anything is sent")
        assert.truthy(table.concat(ns.MailWindow.Texts().to, "\n"):find(BOB, 1, true), "named on a To: line")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
        assert.truthy(tostring(paybackSubject()):find("^Mailworthy: made for you"), tostring(paybackSubject()))
    end)

    it("a payback picked (controller): Square on the row, then Send mails as previewed", function()
        paybackSetup()
        WowStub.state.gamepadUI = true
        WowStub.state.activeFrame = MailFrame
        mailbox()
        local watcher = _G.MailworthyPadWatcher
        local function press(name)
            WowStub.state.now = WowStub.state.now + 1
            _G[name]:Click()
            watcher.scripts.OnUpdate(watcher, 0.2)
        end
        watcher.scripts.OnUpdate(watcher, 0.2)
        press("MailworthyPadTriangle")
        pageTo(5763)
        ns.Nav.Select(ns.MailWindow.RowFor(5763))
        press("MailworthyPadSquare")
        local preview = previewed(ns)
        assert.equal(BOB, preview[5763])
        ns.Nav.Select(_G.MailworthyMailSend)
        press("MailworthyPadCross")
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
    end)

    it("a payback left alone, or on a locked item: nothing goes to the player owed", function()
        paybackSetup()
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        assert.equal(0, sentTo(BOB))
        WowStub.setBag(0, 14, WowStub.item(5763, "Woolen Bag", { class = 1, subclass = 0, sell = 50 }))
        ns.Locks.ToggleItem(5763, WowStub.link(5763, "Woolen Bag"), "spec")
        ns.Fire("BAG_UPDATE_DELAYED")
        assert.is_nil(ns.MailWindow.PickFor(5763), "locked: no pick")
        assert.is_nil(previewed(ns)[5763])
    end)

    -- Pay back in kind (2026-11-22, the rest of the payback table): a player this account owes whose profession
    -- uses something in the bags is suggested for this visit. A new This visit recipient (not an own character):
    -- only once pressed, as previewed, gone when the mailbox closes.
    it("pay back in kind taken This visit: previewed to the player owed, sent as previewed, over at MAIL_CLOSED", function()
        ns.Ledger.Store().players["bob surname"] = { name = BOB, received = 50000, sent = 0, inItems = {}, outItems = {}, at = 1 }
        ns.Comms.UpdatePeer(BOB, { name = BOB, professions = { 164 } }, true)
        mailbox()
        _G.MailworthyMailButton:Click()
        local suggestion = ns.MailWindow.Offer()
        assert.truthy(suggestion and suggestion.owed, "Bob, a blacksmith you owe")
        assert.equal("This visit", _G.MailworthyMailOfferVisit.text)
        assert.equal(0, countTo(previewed(ns), BOB), "suggested, not bound")
        _G.MailworthyMailOfferVisit:Click()
        local preview = previewed(ns)
        assert.equal(BOB, preview[2770], "his Copper Ore, in the list before anything is sent")
        assert.equal(suggestion.count, countTo(preview, BOB))
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
        ns.Fire("MAIL_CLOSED")
        assert.equal(0, #ns.Routes.Temp(), "this visit is over")
    end)

    -- A binding's price cap and an Enchanting binding's Gear switch (operator, 2026-11-11). Neither adds
    -- a recipient: they only move an item from the friend back to the normal rule. So: what the
    -- preview shows after the change is exactly what is sent, and nobody else gets mail.
    it("a new binding starts with a 10s cap: what sells for 10s or more each follows the normal rule", function()
        -- operator, 2026-11-11: "i think 10s is a good default option to start" (it was 5g)
        WowStub.setBag(2, 6, WowStub.item(10940, "Strange Dust", { count = 20, sell = 2, class = 7, subclass = 12 }))
        prices[WowStub.link(10940, "Strange Dust")] = 3
        local bob = ns.Routes.Add(BOB, ENCHANTING)
        assert.equal(1000, bob.cap)
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(BOB, preview[10940], "3c each: under the cap, to the friend")
        assert.equal(BANK_ALT, preview[6515], "the green sells for 50s: at or above the cap, the bank alt for the AH")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
    end)

    --- Dust, the fixture's robes (50s at auction, 9s disenchanted: they sell for more) and a cloak
    --- (5s at auction, 40s disenchanted: worth disenchanting), with a disenchant addon's values.
    local function gearBags()
        WowStub.setBag(2, 6, WowStub.item(10940, "Strange Dust", { count = 20, sell = 2, class = 7, subclass = 12 }))
        prices[WowStub.link(10940, "Strange Dust")] = 3
        local cloak = WowStub.item(6516, "Bandit Cloak", { quality = 2, sell = 206, class = 4, level = 18 })
        WowStub.setBag(2, 5, cloak)
        prices[cloak.hyperlink] = 500
        local de = { [6515] = 900, [6516] = 4000 }
        _G.DisenchantValueAPI = { GetValue = function(l) return de[tonumber(tostring(l):match("item:(%d+)"))] end }
    end

    it("an Enchanting binding's Gear switch (mouse): gear that sells for more goes the normal way, the rest to the friend", function()
        gearBags()
        ns.Routes.Add(BOB, ENCHANTING, { cap = 10000 }) -- the switch on: a new binding's default (2026-11-29)
        mailbox()
        _G.MailworthyMailButton:Click()
        local before = previewed(ns)
        assert.equal(BANK_ALT, before[6515], "a new binding: the robes sell for more than they disenchant for")
        assert.equal(BOB, before[6516])
        ns.RoutesUI.Show()
        _G.MailworthyFriendsGear1:Click()
        local off = previewed(ns) -- the mailbox window redrew with the press
        assert.equal(BOB, off[6515], "the switch off: every green goes to the enchanter")
        assert.equal(BOB, off[6516])
        _G.MailworthyFriendsGear1:Click()
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[6515], "the robes sell for more than they disenchant for")
        assert.equal(BOB, preview[6516], "the cloak is worth disenchanting")
        assert.equal(BOB, preview[10940], "dust goes whatever the switch says")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
    end)

    it("an Enchanting binding's Gear switch (controller): Cross on the switch, then Send mails as previewed", function()
        gearBags()
        ns.Routes.Add(BOB, ENCHANTING, { cap = 10000, gear = false }) -- the switch off, to turn on by controller
        WowStub.state.gamepadUI = true
        WowStub.state.activeFrame = MailFrame
        mailbox()
        local watcher = _G.MailworthyPadWatcher
        watcher.scripts.OnUpdate(watcher, 0.2)
        _G.MailworthyPadTriangle:Click()
        watcher.scripts.OnUpdate(watcher, 0.2)
        ns.RoutesUI.Show(ns.MailWindow.Frame())
        watcher.scripts.OnUpdate(watcher, 0.2)
        assert.is_true(_G.MailworthyFriendsGear1:IsShown())
        ns.Nav.Select(_G.MailworthyFriendsGear1)
        WowStub.state.now = WowStub.state.now + 1
        _G.MailworthyPadCross:Click()
        assert.equal("Gear: only when disenchanting pays more", _G.MailworthyFriendsGear1:GetText())
        ns.RoutesUI.Frame():Hide()
        watcher.scripts.OnUpdate(watcher, 0.2)
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[6515])
        assert.equal(BOB, preview[6516])
        ns.Nav.Select(_G.MailworthyMailSend)
        WowStub.state.now = WowStub.state.now + 1
        _G.MailworthyPadCross:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
    end)

    it("a guild template whose Enchanting rule has the Gear switch on: the same, for the guild's enchanter", function()
        -- operator, 2026-11-11: "guild master sets it per rule"
        guildTemplate()
        gearBags()
        for _, m in ipairs(ns.Guild.Encode(WowStub.state.serverTime - 30, "Guild Master",
            { { profession = ENCHANTING, to = BOB, gear = "de" } })) do
            ns.Fire("CHAT_MSG_ADDON", "Mailworthy", m, "GUILD", BOB)
        end
        assert.equal("de", ns.Guild.Template().rules[1].gear)
        mailbox()
        _G.MailworthyMailButton:Click()
        for _, to in pairs(previewed(ns)) do assert.equal(BANK_ALT, to, "not turned on: nothing goes to the guild") end
        ns.Guild.SetUse(true)
        ns.MailWindow.Refresh()
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[6515], "the robes sell for more than they disenchant for")
        assert.equal(BOB, preview[6516])
        assert.equal(BOB, preview[10940])
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
        assertGuildCounted({ [BOB] = true })
    end)

    -- Another addon's author, 2026-11-20: since a client patch GetRealmName() returned "". The bank
    -- alt and the bindings are saved per realm, so a blank name must neither lose them nor let two
    -- realms share them (Characters.Realm).
    it("the game gives no realm name (mouse): the saved bank alt still gets the mail, as previewed", function()
        for _, blank in ipairs({ "", false }) do
            WowStub.state.realm = blank or nil
            assert.equal(BANK_ALT, ns.Config.BankAlt(), "the bank alt saved under the realm's name is still found")
        end
        ns.Fire("PLAYER_LOGIN") -- a login with no realm name
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[2770])
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        assert.is_nil(MailworthyDB.bankAlts["|Alliance"], "nothing saved under a blank realm")
        assert.is_nil(MailworthyDB.bankAlts["nil|Alliance"])
    end)

    it("no realm name on data an older build saved (controller): the realm comes from the account's characters", function()
        MailworthyCharDB.realm, MailworthyDB.realmIDs = nil, nil -- v0.44.1 and older saved neither
        WowStub.state.realm = ""
        WowStub.state.guid = "Player-91-0ABCDEF0"
        ns.Fire("PLAYER_LOGIN")
        WowStub.state.gamepadUI = true
        WowStub.state.activeFrame = MailFrame
        mailbox()
        local watcher = _G.MailworthyPadWatcher
        watcher.scripts.OnUpdate(watcher, 0.2)
        _G.MailworthyPadTriangle:Click()
        watcher.scripts.OnUpdate(watcher, 0.2)
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[2770], "the bank alt of the realm this character is recorded on")
        ns.Nav.Select(_G.MailworthyMailSend)
        WowStub.state.now = WowStub.state.now + 1
        _G.MailworthyPadCross:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
    end)

    it("no realm name on a character never seen: a bank alt of one realm is never used on another", function()
        -- Before, every unnamed realm shared the key "|Alliance": a bank alt picked on one was mailed
        -- to on the other, where that name may be a stranger.
        local function newCharacter(name, guid)
            MailworthyCharDB.realm = nil -- its own SavedVariables: never seen on any realm
            WowStub.state.name, WowStub.state.realm, WowStub.state.guid = name, "", guid
            ns.Fire("PLAYER_LOGIN")
        end
        newCharacter("New Here", "Player-77-0ABCDEF0") -- a server this account never saw with a name
        assert.is_nil(ns.Config.BankAlt(), "the known realm's bank alt is not this realm's")
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.same({}, previewed(ns), "no bank alt: its share stays")
        assert.is_false(_G.MailworthyMailSend:IsEnabled())
        ns.Fire("MAIL_CLOSED")
        ns.Config.SetBankAlt("Stranger Elsewhere") -- picked on the unnamed realm 77
        newCharacter("New There", "Player-78-0ABCDEF0") -- another unnamed realm
        assert.is_nil(ns.Config.BankAlt(), "realm 77's bank alt is never realm 78's")
        mailbox()
        _G.MailworthyMailButton:Click()
        assert.same({}, previewed(ns))
        _G.MailworthyMailSend:Click()
        WowStub.runTimers()
        assert.equal(0, #WowStub.state.sent, "nothing was mailed")
        -- A new character on the server the account knows by name finds that realm's bank alt.
        ns.Fire("MAIL_CLOSED")
        WowStub.state.name, WowStub.state.realm, WowStub.state.guid = "Rettana Quilwrit", "Classic Beta PvP", "Player-91-0ABCDEF0"
        ns.Fire("PLAYER_LOGIN")
        newCharacter("New Sibling", "Player-91-0ABCDEF0")
        assert.equal(BANK_ALT, ns.Config.BankAlt())
    end)

    it("no realm name, ever (mouse): a new character mails to the realm's bank alt once a recorded one has logged in", function()
        -- Operator, 2026-11-20, once build 71037 was read giving "" on their client ("Yes, fix it"):
        -- the game never names the realm there, so a recorded character vouches for its server ID's
        -- realm (Characters.Realm, 4b.). Before, a new character got a placeholder realm and no bank alt.
        MailworthyCharDB.realm, MailworthyDB.realmIDs, MailworthyDB.realmServers = nil, {}, {}
        WowStub.state.realm, WowStub.state.guid = "", "Player-6935-00C3240F"
        ns.Fire("PLAYER_LOGIN") -- the recorded character, as an older build saved it
        assert.equal(BANK_ALT, ns.Config.BankAlt())
        MailworthyCharDB.realm = nil -- the new character's own saved variables
        WowStub.state.name, WowStub.state.guid = "New Here", "Player-6935-00BBBBBB"
        ns.Fire("PLAYER_LOGIN")
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[2770], "the bank alt of the realm its server ID is on")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        -- Another server ID is another realm: nothing goes to that bank alt from there.
        ns.Fire("MAIL_CLOSED")
        MailworthyCharDB.realm = nil
        WowStub.state.name, WowStub.state.guid = "New Elsewhere", "Player-7000-00CCCCCC"
        ns.Fire("PLAYER_LOGIN")
        assert.is_nil(ns.Config.BankAlt())
    end)

    it("bags that change after the preview: Send re-reads them, and a slot that changes mid-run is skipped", function()
        local pants = function() return WowStub.item(6125, "Brawler's Pants", { bound = true, quality = 2, sell = 300, class = 4 }) end
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        WowStub.setBag(0, 8, pants()) -- before Send: the green's slot now holds a soulbound item
        preview[6515] = nil
        local plan = ns.Mailer.Plan(ns.Bags.Evaluate().mail, BANK_ALT)
        assert.is_true(#plan >= 2)
        local later = plan[#plan].stacks[1] -- a stack the last mail would carry
        _G.MailworthyMailSend:Click()
        WowStub.runTimers()
        assert.equal(1, #WowStub.state.sent)
        WowStub.setBag(later.bag, later.slot, pants()) -- mid-run: that slot changes too
        preview[later.itemID] = nil
        ns.Fire("MAIL_SEND_SUCCESS")
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        assert.equal(1, ns.Mailer.state.skipped, "only the mid-run change is a skip; Send's re-read caught the first")
    end)

    -- The Leather board (Board.lua, Moves.lua; operator, 2026-12-24: "if i wanted to send swifthistle to bob this
    -- turn why is it stopping me from doing so?", "i just want to to show as a temp 1 time send"): the mailbox
    -- window's other face, and one-time sends to anyone who has a board. A beta (switch leatherBoard).
    describe("the Leather board", function()
        local ALT, B = "Penny Lane", nil
        local ORE, WOOL, STRANGER = 2770, 2592, "Stranger Danger"
        local allowed = { [BANK_ALT] = true, [BOB] = true, [ALT] = true }

        local function start(features)
            ns = loadAddon({ db = { features = features or { leatherBoard = true } } })
            WowStub.state.layout = true
            ns.Fire("PLAYER_LOGIN")
            ns.Config.SetBankAlt(BANK_ALT)
            MailworthyDB.characters[ns.Characters.Key(ALT, "Classic Beta PvP", "Alliance")] = { name = ALT,
                realm = "Classic Beta PvP", faction = "Alliance", class = "MAGE", level = 20 }
            prices = fillBags()
            useAuctionator(prices)
            ns.Locks.ToggleItem(2775, WowStub.link(2775, "Silver Ore"), "spec")
            ns.Routes.Add(BOB, ENCHANTING) -- none of the bag's items: he has a binding, so he can be sent to
            B = ns.Board.shared
        end
        before_each(function() start() end)

        local function open()
            ns.Fire("MAIL_SHOW")
            mailbox()
            _G.MailworthyMailButton:Click()
            assert.is_true(ns.Board.Showing(), "the board is what shows")
        end
        local function close()
            ns.Fire("MAIL_CLOSED")
            ns.MailWindow.Frame():Hide() -- (in the game it goes with the mail window it stands on)
            SendMailFrame:Hide()
            MailFrame:Hide()
        end

        --- Every mailed item is on a board that names its recipient, every one that stays on a shelf: over every
        --- page, as a player would see them. Returns the preview.
        local function onBoards()
            local preview, seen, kept = previewed(ns), {}, {}
            local function turnAll(button, see)
                local n = 0
                repeat
                    see()
                    n = n + 1
                    local more = button:IsVisible()
                    local page, pages = tostring(button:GetText()):match("(%d+)/(%d+)")
                    if more then button:Click() end
                until not more or page == pages or n > 20
            end
            turnAll(_G.MailworthyBoardMore, function()
                for i, b in ipairs(B.boards) do
                    if b:IsVisible() then
                        turnAll(_G["MailworthyBoard" .. i .. "Page"], function()
                            local l, bottom, r, top = WowStub.rect(b)
                            for _, card in ipairs(B.cards) do
                                local x, y = card.button:GetCenter()
                                if card.button:IsVisible() and x > l and x < r and y > bottom and y < top then
                                    assert.truthy(b.name:GetText():find(preview[card.item.itemID], 1, true),
                                        card.item.link .. " stands on the board of " .. b.name:GetText())
                                    seen[card.item.itemID] = true
                                end
                            end
                        end)
                    end
                end
            end)
            for _, key in ipairs({ "vendor", "bank", "bags" }) do
                turnAll(_G["MailworthyShelfPage" .. key], function()
                    for _, row in ipairs(B.rows) do if row.button:IsVisible() then kept[row.item.itemID] = true end end
                end)
            end
            for id in pairs(preview) do assert.is_true(seen[id], "mailed, and on no board: " .. id) end
            for _, item in ipairs(ns.MailWindow.Result().keep) do
                assert.is_true(kept[item.itemID], "stays, and on no shelf: " .. item.itemID)
                assert.is_nil(seen[item.itemID] and not preview[item.itemID] or nil, "stays, and on a board")
            end
            return preview
        end

        local function itemOf(id)
            for _, list in ipairs({ ns.MailWindow.Result().mail, ns.MailWindow.Result().keep }) do
                for _, item in ipairs(list) do if item.itemID == id then return item end end
            end
        end
        local function person(name)
            for _ = 1, 5 do
                for _, b in ipairs(B.people) do if b:IsVisible() and b.move.to == name then return b end end
                if B.morePeople:IsVisible() then B.morePeople:Click() end
            end
        end
        --- By mouse: the item's arrows, then the player's button under the boards.
        local function sendOnce(id, name)
            assert.is_true(ns.Board.PickUp(itemOf(id), "arrows"))
            assert(person(name), name .. " can't be sent to"):Click()
        end

        --- Press the i-th answer on the line at the top.
        local function answer(i)
            WowStub.state.now = WowStub.state.now + 1
            _G["MailworthyBoardNote" .. i]:Click()
        end

        it("untouched, Send mails what the boards show, as the list would", function()
            open()
            local preview = onBoards()
            _G.MailworthyBoardList:Click()
            assert.same(preview, previewed(ns), "the list says the same")
            _G.MailworthyMailBoard:Click()
            _G.MailworthyBoardSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        end)

        it("a one-time send by mouse: shown on their board, sent as previewed, no rule made, forgotten the next visit", function()
            open()
            assert.equal(BANK_ALT, previewed(ns)[ORE])
            sendOnce(ORE, BOB)
            sendOnce(WOOL, ALT)
            local preview = onBoards()
            assert.equal(BOB, preview[ORE])
            assert.equal(ALT, preview[WOOL])
            _G.MailworthyBoardSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, allowed)
            close()
            assert.equal(1, #ns.Routes.List(), "Bob's one binding, as before")
            WowStub.setBag(0, 2, WowStub.item(ORE, "Copper Ore", { count = 20, sell = 5, class = 7, subclass = 7 }))
            ns.Bags.InputsChanged("spec")
            open()
            assert.equal(BANK_ALT, previewed(ns)[ORE], "it follows its own rule again")
        end)

        it("a one-time send by controller: Square, the D-pad, Cross; Triangle to Send, Cross", function()
            WowStub.state.gamepadUI = true
            WowStub.state.activeFrame = MailFrame
            open()
            local function tick() _G.MailworthyPadWatcher.scripts.OnUpdate(_G.MailworthyPadWatcher, 0.2) end
            local function press(name)
                WowStub.state.now = WowStub.state.now + 1
                _G["MailworthyPad" .. name]:Click()
                tick()
            end
            tick()
            local item = ns.Nav.Current() and ns.MailWindow.shared.rowOf[ns.Nav.Current()].item
            assert.truthy(item, "the highlight starts on an item")
            press("Square")
            for _ = 1, 12 do
                local now = ns.Nav.Current()
                if now.move and now.move.to == BOB then break end
                press("Square")
            end
            assert.equal(BOB, ns.Nav.Current().move.to)
            press("Cross")
            local preview = onBoards()
            assert.equal(BOB, preview[item.itemID])
            press("Triangle")
            assert.equal(_G.MailworthyBoardSend, ns.Nav.Current())
            press("Cross")
            deliver(ns)
            assertSafeAndComplete(ns, preview, allowed)
        end)

        it("without a bank alt a one-time send goes all the same, and nothing else does (Codex review)", function()
            ns.Config.ClearBankAlt()
            open()
            assert.same({}, previewed(ns))
            sendOnce(ORE, BOB)
            local preview = onBoards()
            assert.same({ [ORE] = BOB }, preview)
            _G.MailworthyBoardSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, { [BOB] = true })
        end)

        it("Skip once on an alt's board: what was put there isn't sent to them", function()
            ns.Routes.Add(ALT, ENCHANTING)
            open()
            sendOnce(ORE, ALT)
            assert.equal(ALT, onBoards()[ORE])
            for i, b in ipairs(B.boards) do
                if b:IsVisible() and b.name:GetText():find(ALT, 1, true) then _G["MailworthyBoard" .. i .. "Skip"]:Click() break end
            end
            local preview = onBoards()
            assert.equal(BANK_ALT, preview[ORE])
            _G.MailworthyBoardSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        end)

        it("Undo takes it back: nothing goes to Bob", function()
            open()
            sendOnce(ORE, BOB)
            _G.MailworthyBoardUndo:Click()
            local preview = onBoards()
            assert.equal(BANK_ALT, preview[ORE])
            _G.MailworthyBoardSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        end)

        it("every hard keep stays: none can be picked up, and a move made on one anyway mails nothing", function()
            ns.Pins.Set(3030, "x", ns.Pins.BANK, "spec")
            open()
            for id in pairs(HARD_KEEPS) do
                local item = itemOf(id)
                if item then
                    assert.is_false(ns.Board.PickUp(item, "arrows"), HARD_KEEPS[id])
                    assert.is_false(ns.Board.Carrying())
                end
            end
            local items = {}
            for _, list in ipairs({ ns.MailWindow.Result().keep, ns.MailWindow.Result().unmailable }) do
                for _, item in ipairs(list) do if HARD_KEEPS[item.itemID] then items[#items + 1] = item end end
            end
            assert.is_true(#items >= 6)
            ns.Moves.Set(items, { kind = ns.Moves.PERSON, to = BOB }, "forced")
            ns.MailWindow.Refresh()
            local preview = onBoards()
            for id in pairs(HARD_KEEPS) do assert.is_nil(preview[id], HARD_KEEPS[id]) end
            _G.MailworthyBoardSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        end)

        it("locked after it was moved: a lock wins", function()
            open()
            sendOnce(ORE, BOB)
            ns.Locks.ToggleItem(ORE, WowStub.link(ORE, "Copper Ore"), "spec")
            local preview = onBoards()
            assert.is_nil(preview[ORE])
            _G.MailworthyBoardSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        end)

        it("never to a player who has no board: not offered, and a move to one mails nothing to them", function()
            open()
            ns.Board.PickUp(itemOf(ORE), "arrows")
            assert.is_nil(person(STRANGER))
            assert.is_nil(person(ns.PlayerName()))
            _G.MailworthyBoardCancel:Click()
            ns.Moves.Set({ itemOf(ORE) }, { kind = ns.Moves.PERSON, to = STRANGER }, "forced")
            ns.MailWindow.Refresh()
            local preview = onBoards()
            assert.equal(BANK_ALT, preview[ORE])
            _G.MailworthyBoardSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        end)

        it("his binding removed between the preview and Send: nothing goes; Send again sends what the board shows now", function()
            open()
            sendOnce(ORE, BOB)
            local list = MailworthyDB.routes[REALM_KEY]
            assert.equal(1, #list)
            table.remove(list, 1) -- (behind the window's back: nothing told it to read the bags again)
            _G.MailworthyBoardSend:Click()
            WowStub.runTimers()
            assert.equal(0, #WowStub.state.sent, "what was shown isn't what would go")
            assert.truthy(B.fees:GetText():find("Not sent", 1, true), "the board says so: " .. tostring(B.fees:GetText()))
            local preview = onBoards()
            assert.equal(BANK_ALT, preview[ORE])
            _G.MailworthyBoardSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        end)

        it("Return to sender still wins over a move", function()
            taken()
            open()
            sendOnce(WOOL, ALT)
            assert.equal(ALT, previewed(ns)[WOOL])
            _G.MailworthyBoardReturn:Click()
            local preview = onBoards()
            assert.equal(BOB, preview[WOOL], "Bob mailed it")
            assert.is_false(ns.Board.PickUp(itemOf(WOOL), "arrows"), "and it can't be moved while it does")
            _G.MailworthyBoardSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true, [MAIN] = true })
        end)

        -- Operator, 2026-12-28: "why am i still getting blocked from recategorizing an item? If im dragging it to a column
        -- please dont block me". Mailworthy's own rules hold what it does by itself, not where the player puts an item.
        it("a failed price call, and a binding naming this character: they stay, until the player puts them on a board", function()
            ns.Routes.Add((ns.PlayerName()), 164) -- Blacksmithing: metal stays here
            _G.Auctionator.API.v1.GetAuctionPriceByItemLink = function(_, l)
                if l == WowStub.link(WOOL, "Wool Cloth") then error("broken") end
                return prices[l]
            end
            open()
            local preview = onBoards()
            assert.is_nil(preview[ORE])
            assert.is_nil(preview[WOOL])
            sendOnce(ORE, BOB)
            assert.is_false(_G.MailworthyBoardAlways:IsVisible(), "no rule beside that binding would do it")
            ns.Board.PickUp(itemOf(WOOL), "arrows")
            assert.is_nil(B.boards[1].covers[1].reason)
            B.boards[1].covers[1]:Click() -- to be sold
            preview = onBoards()
            assert.equal(BOB, preview[ORE])
            assert.equal(BANK_ALT, preview[WOOL])
            _G.MailworthyBoardSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, allowed)
            close()
            assert.equal(2, #ns.Routes.List(), "no rule was made")
        end)

        it("moved to the vendor, the bank or the bags: not mailed; to the bank alt: only while it takes mail", function()
            open()
            for i, shelf in ipairs({ "vendor", "bank", "bags" }) do
                ns.Board.PickUp(itemOf(3000 + i), "arrows")
                B.shelves[shelf].covers[1]:Click()
            end
            ns.Board.PickUp(itemOf(4865), "arrows") -- grey junk, which stays by its own rule
            B.boards[1].covers[2]:Click()
            local preview = onBoards()
            for i = 1, 3 do assert.is_nil(preview[3000 + i]) end
            assert.equal(BANK_ALT, preview[4865])
            _G.MailworthyBoard1Skip:Click()
            assert.is_nil(onBoards()[4865], "skipped: its share stays")
            _G.MailworthyBoard1Skip:Click()
            _G.MailworthyBoardSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        end)

        it("Always makes the binding a player could make by hand, and mails by it the next visit", function()
            open()
            sendOnce(ORE, BOB)
            _G.MailworthyBoardAlways:Click()
            answer(2) -- all its profession uses
            close()
            open()
            local preview = onBoards()
            assert.equal(BOB, preview[ORE])
            _G.MailworthyBoardSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, allowed)
        end)

        -- The same board in the vendor's window and the bank's (BoardDocks.lua; operator, 2026-12-26: "make sure the
        -- vendor and bank windows are built as well"). Nothing is mailed there; what is moved there to the bank alt
        -- goes at the next mailbox, shown before Send like anything.
        local function rowAt(id)
            for _, list in ipairs({ B.cards, B.rows }) do
                for _, row in ipairs(list) do
                    if row.item and row.item.itemID == id and row.button:IsVisible() then return row end
                end
            end
        end
        local function coverOf(kind)
            for _, group in ipairs({ B.boards, B.shelves }) do
                for _, f in pairs(group) do
                    for _, c in ipairs(f:IsShown() and f.covers or {}) do
                        if c:IsShown() and c.move and c.move.kind == kind then return c end
                    end
                end
            end
        end
        local function atVendor()
            SendMailFrame:Hide()
            MerchantFrame:Show()
            ns.Fire("MERCHANT_SHOW")
            if not ns.Vendor.Frame():IsShown() then ns.Vendor.Toggle("spec") end
            assert.is_true(ns.Board.Showing(), "the board is what shows")
        end
        local function leaveVendor()
            MerchantFrame:Hide()
            ns.Fire("MERCHANT_CLOSED")
        end

        it("moved at the vendor's board to the bank alt: mailed at the next mailbox as previewed, once", function()
            atVendor()
            rowAt(4865).mark:Click()
            coverOf(ns.Moves.SELL):Click()
            assert.equal(0, #WowStub.state.sent, "nothing is mailed from a vendor")
            _G.MailworthyBoardVendorAll:Click()
            for _ = 1, 40 do WowStub.runTimers() end
            for _, s in ipairs(WowStub.state.sold or {}) do
                assert.are_not.equal(4865, s.itemID, "it left the vendor's board")
                assert.is_nil(HARD_KEEPS[s.itemID] and s.itemID ~= 6125 and s.itemID or nil, "a hard keep was sold")
            end
            leaveVendor()
            open()
            local preview = onBoards()
            assert.equal(BANK_ALT, preview[4865], "shown on the bank alt's board")
            _G.MailworthyBoardSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
            close()
            assert.same({}, ns.Pins.List(), "no rule was made")
        end)

        it("moved at the bank's board to be banked by the bank alt; locked there, it stays", function()
            BankFrame:Show()
            WowStub.state.bankOpen = true
            ns.Fire("BANKFRAME_OPENED")
            if not ns.BankDock.Frame():IsShown() then ns.BankDock.Toggle("spec") end
            for _, id in ipairs({ 4865, 3928 }) do
                for item in pairs(B.model.at) do -- (it may be on a shelf's second page)
                    if item.itemID == id then assert.is_true(ns.Board.PickUp(item, "arrows")) break end
                end
                coverOf(ns.Moves.HOLD):Click()
            end
            ns.Locks.ToggleItem(3928, WowStub.link(3928, "Superior Healing Potion"), "spec")
            BankFrame:Hide()
            WowStub.state.bankOpen = false
            ns.Fire("BANKFRAME_CLOSED")
            open()
            local preview = onBoards()
            assert.equal(BANK_ALT, preview[4865])
            assert.is_nil(preview[3928], "locked")
            _G.MailworthyBoardSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
            assert.same({}, WowStub.state.used or {}, "nothing was used")
        end)

        -- (operator, 2026-12-29: soulbound gear moves from the vendor's board to the bank or the bags; "Mail being refused
        -- is fine, since they're soulbound")
        for _, to in ipairs({ "BANK", "BAGS" }) do
            it("soulbound gear moved off the vendor's board (" .. to .. "): not sold, and mailed to nobody", function()
                atVendor()
                for _, mail in ipairs({ ns.Moves.SELL, ns.Moves.HOLD }) do
                    rowAt(6125).mark:Click()
                    coverOf(mail):Click()
                    assert.is_true(ns.Board.Carrying(), "no mail takes it")
                    ns.Board.Cancel()
                end
                rowAt(6125).mark:Click()
                coverOf(ns.Moves[to]):Click()
                assert.is_false(ns.Board.Carrying(), "it moved")
                for _ = 1, 2 do _G.MailworthyBoardVendorAll:Click() end
                for _ = 1, 40 do WowStub.runTimers() end
                for _, s in ipairs(WowStub.state.sold or {}) do assert.are_not.equal(6125, s.itemID, "it left the board") end
                leaveVendor()
                open()
                local preview = onBoards()
                assert.is_nil(preview[6125])
                _G.MailworthyBoardSend:Click()
                deliver(ns)
                assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
                assert.same({}, ns.Pins.List(), "no rule was made")
            end)
        end

        it("the vendor's board never sells a hard keep, whatever is put on it", function()
            atVendor()
            for id in pairs(HARD_KEEPS) do
                local row = rowAt(id)
                if row and id ~= 6125 then -- (a soulbound green a vendor buys is sold there: operator, 2026-12-10)
                    row.mark:Click()
                    local cover = ns.Board.Carrying() and coverOf(ns.Moves.VENDOR)
                    if cover then cover:Click() end
                    ns.Board.Cancel()
                end
            end
            for _ = 1, 2 do _G.MailworthyBoardVendorAll:Click() end
            for _ = 1, 40 do WowStub.runTimers() end
            for _, s in ipairs(WowStub.state.sold or {}) do
                assert.is_nil(s.itemID ~= 6125 and HARD_KEEPS[s.itemID] or nil, "sold: " .. s.itemID)
            end
            leaveVendor()
        end)

        it("several at once: each goes where the boards show it, a locked one and a hard keep stay, sent as previewed", function()
            ns.Locks.ToggleItem(WOOL, "x", "spec")
            open()
            _G.MailworthyBoardSelect:Click()
            for _, list in ipairs({ ns.MailWindow.Result().mail, ns.MailWindow.Result().keep }) do
                for _, item in ipairs(list) do ns.Board.Select(item) end
            end
            for _, item in ipairs(ns.Board.Selected()) do
                assert.is_true(ns.Locks.IsItemLocked(item.itemID) or HARD_KEEPS[item.itemID] == nil,
                    "a hard keep was picked: " .. item.itemID) -- (a locked one can be, to unlock it)
            end
            assert.is_true(ns.Board.Picked(itemOf(ORE)))
            _G.MailworthyBoardMovePicked:Click()
            assert(person(BOB), "Bob can't be sent to"):Click()
            local preview = onBoards()
            assert.equal(BOB, preview[ORE])
            assert.is_nil(preview[WOOL])
            _G.MailworthyBoardSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, allowed)
        end)

        it("Always, just this item: from the next visit it goes to Bob by itself, and nothing else does", function()
            open()
            sendOnce(ORE, BOB)
            _G.MailworthyBoardAlways:Click()
            answer(1)
            close()
            open()
            local preview = onBoards()
            assert.equal(BOB, preview[ORE])
            for id, to in pairs(preview) do assert.is_true(to == BANK_ALT or id == ORE or to == BOB and id ~= WOOL) end
            _G.MailworthyBoardSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, allowed)
        end)

        it("an item bound to Bob still stays under a lock, a failed price, a pin made by hand and his Skip once", function()
            local function to() ns.Bags.InputsChanged("spec"); ns.MailWindow.Refresh(); return previewed(ns)[ORE] end
            assert.truthy(ns.Routes.AddItem(BOB, ORE, "x", "account"))
            open()
            assert.equal(BOB, to())
            ns.Locks.ToggleItem(ORE, "x", "spec")
            assert.is_nil(to())
            ns.Locks.ToggleItem(ORE, "x", "spec")
            ns.Pins.Set(ORE, "x", ns.Pins.BANK, "spec")
            assert.equal(BANK_ALT, to())
            ns.Pins.Set(ORE, "x", nil, "spec")
            ns.Routes.SkipOnce(ns.Routes.Key("item:" .. ORE, BOB))
            assert.equal(BANK_ALT, to())
            ns.Routes.Unskip(ns.Routes.Key("item:" .. ORE, BOB))
            ns.Routes.Add((ns.PlayerName()), 164) -- metal is for this character
            assert.is_nil(to(), "a binding naming this character keeps it")
            ns.Routes.Remove(ns.Routes.Key(164, (ns.PlayerName())))
            local lookup = ns.Prices.Lookup
            ns.Prices.Lookup = function() return { failed = true } end
            assert.is_nil(to(), "a failed price call")
            ns.Prices.Lookup = lookup
            assert.equal(BOB, to())
            local preview = onBoards()
            _G.MailworthyBoardSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, allowed)
        end)

        it("an item another alt bound to this character: no row switch sends it to Bob, who gets its profession's rest", function()
            WowStub.state.professions = { { index = 1, name = "Tailoring", rank = 60, maxRank = 150, skillLine = 197 } }
            ns.Fire("SKILL_LINES_CHANGED")
            ns.Routes.Add(BOB, 197)
            open()
            local routes = MailworthyDB.routes[ns.Util.RealmKey()]
            local function pick()
                ns.Bags.InputsChanged("spec")
                ns.MailWindow.Refresh()
                ns.Routes.Pick(ns.Routes.PickKey(itemOf(WOOL)), ns.Routes.Key(197, BOB))
                ns.MailWindow.Refresh()
                return previewed(ns)[WOOL]
            end
            assert.equal("Tailoring", itemOf(WOOL).own.neededBy, "its own profession keeps it")
            assert.equal(BOB, pick(), "a press of the switch sends it")
            ns.Routes.ClearPicks()
            table.insert(routes, { to = (ns.PlayerName()), item = WOOL, at = 1 })
            assert.is_nil(pick(), "but not what is bound to this character")
            local preview = onBoards()
            _G.MailworthyBoardSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, allowed)
        end)

        -- Operator, 2026-12-28: "it should work for any item i want to Bank", "I want a clean way to shift all of the BH
        -- items to BA", "one visit, and i still want to be able to drag and drop in the bottom portion of the bank alt
        -- column". What a binding naming this character keeps goes there too: held there for it, never mailed back by
        -- that binding on its own, never to be sold.
        describe("what this character banks, to the bank alt", function()
            local LINEN = 2589
            local main
            local function deposit(pad)
                start({ leatherBoard = true, held = true })
                main = ns.PlayerName()
                MailworthyDB.characters[ns.Characters.Key(BANK_ALT, "Classic Beta PvP", "Alliance")] = { name = BANK_ALT,
                    realm = "Classic Beta PvP", faction = "Alliance", class = "MAGE", level = 20 }
                WowStub.setBag(0, 13, WowStub.item(LINEN, "Linen Cloth", { count = 20, sell = 13, class = 7, subclass = 5 }))
                WowStub.state.professions = {
                    { index = 1, name = "Tailoring", rank = 1, maxRank = 75, skillLine = 197 },
                    { index = 2, name = "Blacksmithing", rank = 1, maxRank = 75, skillLine = 164 },
                }
                ns.Fire("SKILL_LINES_CHANGED")
                ns.Routes.Add(main, 197) -- cloth is this character's, by a binding too
                for link in pairs(prices) do -- under that binding's cap: not held on the bank alt, it would mail it back
                    if link:find("item:" .. WOOL .. ":", 1, true) then prices[link] = 40 end
                end
                if pad then WowStub.state.gamepadUI = true; WowStub.state.activeFrame = MailFrame end
                open()
                for _, id in ipairs({ ORE, WOOL, LINEN }) do
                    assert.equal("bank", (ns.BoardModel.PlaceOf(itemOf(id))), id .. " stands on the Bank shelf")
                end
            end
            local function sendIt(preview)
                _G.MailworthyBoardSend:Click()
                deliver(ns)
                assertSafeAndComplete(ns, preview, allowed)
            end
            --- The bank alt's own visit with what was mailed there: `ids`, taken out of the mail.
            local function onBankAlt(ids)
                local subject = WowStub.state.sent[1].subject
                ns = loadAddon({ db = MailworthyDB, charDB = {} })
                WowStub.state.name, WowStub.state.professions = BANK_ALT, {}
                WowStub.state.layout = true
                ns.Fire("PLAYER_LOGIN")
                MailworthyDB.ledger = nil
                useAuctionator(prices)
                local slot = 0
                for id, count in pairs(ids) do
                    WowStub.state.inbox = { { sender = main, subject = subject, daysLeft = 29,
                        items = { { itemID = id, name = "x", count = count } } } }
                    TakeInboxItem(1, 1)
                    ns.Fire("MAIL_SUCCESS", id)
                    slot = slot + 1
                    WowStub.setBag(0, slot, WowStub.item(id, id == WOOL and "Wool Cloth" or id == ORE and "Copper Ore" or "Linen Cloth",
                        { count = count, sell = 5, class = 7, subclass = id == ORE and 7 or 5 }))
                end
                WowStub.state.inbox = {}
                B = ns.Board.shared
                mailbox()
                _G.MailworthyMailButton:Click()
            end

            it("all of it at one press, by mouse: previewed, sent as previewed, held there, and only this visit", function()
                deposit()
                ns.Locks.ToggleItem(LINEN, "x", "spec")
                ns.MailWindow.Refresh()
                _G.MailworthyBoardShelfToAlt:Click()
                assert.equal(0, #WowStub.state.sent, "the press mails nothing")
                local preview = onBoards()
                assert.equal(BANK_ALT, preview[ORE])
                assert.equal(BANK_ALT, preview[WOOL], "a binding naming this character doesn't hold it")
                assert.is_nil(preview[LINEN], "locked: it stays")
                assert.equal("bank", itemOf(WOOL).result.route)
                _G.MailworthyBoardUndo:Click()
                assert.is_nil(onBoards()[WOOL], "Undo takes all of it back")
                _G.MailworthyBoardShelfToAlt:Click()
                close()
                open()
                assert.is_nil(onBoards()[WOOL], "one visit: closed, it stays here again")
                _G.MailworthyBoardShelfToAlt:Click()
                preview = onBoards()
                local count = { [WOOL] = itemOf(WOOL).count, [ORE] = itemOf(ORE).count }
                sendIt(preview)
                onBankAlt(count)
                assert.same({}, previewed(ns), "held there: the binding doesn't mail it straight back, nor is it listed")
                _G.MailworthyBoardSendBack:Click()
                assert.same({ [WOOL] = main, [ORE] = main }, previewed(ns), "and Send back returns it")
            end)

            it("one item put on the lower half of the bank alt's board, and the button by controller", function()
                deposit(true)
                ns.Board.PickUp(itemOf(WOOL), "drag")
                assert.is_nil(B.boards[1].covers[2].reason)
                B.boards[1].covers[2]:Click()
                local preview = onBoards()
                assert.equal(BANK_ALT, preview[WOOL])
                assert.is_nil(preview[ORE])
                local watcher = _G.MailworthyPadWatcher
                watcher.scripts.OnUpdate(watcher, 0.2)
                _G.MailworthyPadTriangle:Click()
                watcher.scripts.OnUpdate(watcher, 0.2)
                ns.Nav.Select(_G.MailworthyBoardShelfToAlt)
                WowStub.state.now = WowStub.state.now + 1
                _G.MailworthyPadCross:Click()
                preview = onBoards()
                for _, id in ipairs({ ORE, WOOL, LINEN }) do assert.equal(BANK_ALT, preview[id]) end
                sendIt(preview)
            end)

            -- Operator, 2026-12-28: "If im dragging it to a column please dont block me": to be sold too, past a binding
            -- naming this character, which on the bank alt would mail it straight back.
            for _, how in ipairs({ "mouse", "controller" }) do
                it("put on the upper half, to be sold, by " .. how .. ": sent as previewed, and for sale there, not mailed back", function()
                    deposit(how == "controller")
                    if how == "mouse" then
                        ns.Board.PickUp(itemOf(WOOL), "drag")
                        assert.is_nil(B.boards[1].covers[1].reason)
                        B.boards[1].covers[1]:Click()
                    else
                        local function press(name)
                            WowStub.state.now = WowStub.state.now + 1
                            _G["MailworthyPad" .. name]:Click()
                            _G.MailworthyPadWatcher.scripts.OnUpdate(_G.MailworthyPadWatcher, 0.2)
                        end
                        _G.MailworthyPadWatcher.scripts.OnUpdate(_G.MailworthyPadWatcher, 0.2)
                        for _, row in ipairs(B.rows) do
                            if row.button:IsVisible() and row.item.itemID == WOOL then ns.Nav.Select(row.button) end
                        end
                        press("Square")
                        for _ = 1, 12 do
                            if ns.Nav.Current().move.kind == ns.Moves.SELL then break end
                            press("Square")
                        end
                        press("Cross")
                    end
                    local preview = onBoards()
                    assert.equal(BANK_ALT, preview[WOOL])
                    assert.equal("ah", itemOf(WOOL).result.route)
                    assert.is_nil(preview[ORE], "only what was put there")
                    local count = itemOf(WOOL).count
                    sendIt(preview)
                    assert.equal(2, #ns.Routes.List(), "Bob's and this character's, as before")
                    onBankAlt({ [WOOL] = count })
                    assert.same({}, previewed(ns), "not mailed back by the binding")
                    assert.equal("ah", (ns.BoardModel.PlaceOf(itemOf(WOOL))), "on its list for the auction house")
                    _G.MailworthyBoardSendBack:Click()
                    assert.same({}, previewed(ns), "nor by Send back: it isn't held for anybody")
                end)
            end

            it("never while the bank alt is skipped or this character is it; a failed price call holds nothing", function()
                deposit()
                local lookup = ns.Prices.Lookup
                ns.Prices.Lookup = function() return { failed = true } end
                ns.Bags.InputsChanged("spec")
                ns.MailWindow.Refresh()
                assert.is_true(_G.MailworthyBoardShelfToAlt:IsVisible())
                _G.MailworthyBoardShelfToAlt:Click()
                assert.equal(BANK_ALT, onBoards()[WOOL])
                _G.MailworthyBoardUndo:Click()
                assert.is_nil(onBoards()[WOOL])
                ns.Prices.Lookup = lookup
                ns.Bags.InputsChanged("spec")
                ns.MailWindow.Refresh()
                assert.is_true(_G.MailworthyBoardShelfToAlt:IsVisible())
                _G.MailworthyBoardShelfToAlt:Click()
                _G.MailworthyBoard1Skip:Click()
                assert.same({}, previewed(ns), "skipped: it all stays")
                assert.is_false(_G.MailworthyBoardShelfToAlt:IsVisible())
                _G.MailworthyBoard1Skip:Click()
                ns.Config.SetBankAltHere()
                ns.MailWindow.Refresh()
                assert.same({}, previewed(ns))
                assert.is_false(_G.MailworthyBoardShelfToAlt:IsVisible())
            end)
        end)

        it("Always, sell it: an auction pin mails it to the bank alt, never past a lock; unpinned it follows its rule", function()
            _G.Auctionator = _G.Auctionator or { API = { v1 = { GetAuctionPriceByItemLink = function() return 1000 end,
                GetAuctionAgeByItemLink = function() return 0 end } } }
            ns.Pins.Set(ORE, "x", ns.Pins.SELL, "spec")
            open()
            assert.equal(BANK_ALT, onBoards()[ORE])
            assert.equal("ah", itemOf(ORE).result.route)
            ns.Locks.ToggleItem(ORE, "x", "spec")
            ns.MailWindow.Refresh()
            assert.is_nil(onBoards()[ORE])
            ns.Locks.ToggleItem(ORE, "x", "spec")
            ns.MailWindow.Refresh()
            local preview = onBoards()
            _G.MailworthyBoardSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, allowed)
            _G.Auctionator = nil
        end)

        it("the same send on three visits: one question; unanswered nothing changes, No is never asked again", function()
            local function visit()
                WowStub.setBag(0, 2, WowStub.item(ORE, "Copper Ore", { count = 20, sell = 5, class = 7, subclass = 7 }))
                ns.Bags.InputsChanged("spec")
                open()
                assert.equal(BANK_ALT, onBoards()[ORE], "its own rule, however often it was moved")
                sendOnce(ORE, BOB)
            end
            local function asked() return B.notices[1] ~= nil and B.notices[1].key:find("^habit") ~= nil end
            local all = {}
            for i = 1, 3 do
                visit()
                assert.equal(i == 3, asked())
                for id, to in pairs(onBoards()) do all[id] = to end
                _G.MailworthyBoardSend:Click()
                deliver(ns)
                assertSafeAndComplete(ns, all, allowed) -- (every visit's mails so far)
                close()
            end
            assert.equal(1, #ns.Routes.List(), "no rule by itself")
            visit()
            assert.is_true(asked())
            answer(3)
            assert.is_false(asked())
            assert.equal(1, #ns.Routes.List())
            close()
            visit()
            assert.is_false(asked())
        end)

        -- Out of the bank alt's bank, back to who stored it (Stored.lua, BoardStored.lua; operator, 2026-12-29: "have a
        -- button to mark to send back + extract"): the press at the bank only takes it out and marks it; it is on the
        -- next mailbox's preview, to a character of this account only, and Send mails it.
        describe("taken out of the bank alt's bank to go back", function()
            local ELI, ADA = "Eli Stored", "Ada Second"
            local back = { [ELI] = true, [ADA] = true }

            local function put(slot, id, name, count)
                WowStub.putInBank(slot, WowStub.item(id, name, { count = count, sell = 5, class = 7, subclass = 7 }))
            end
            local function count(id, name)
                local n = 0
                for i, mail in ipairs(WowStub.state.sent) do
                    for _, it in ipairs(WowStub.state.sentItems[i]) do
                        if it.itemID == id and mail.name == name then n = n + it.count end
                    end
                end
                return n
            end
            --- Eli stored 20 ore and 7 wool; Ada mailed 6 cloth to be sold; the rest of the bank is nobody's.
            before_each(function()
                ns.Config.SetBankAltHere()
                local held = {}
                MailworthyDB.held = { [ns.Characters.Key(ns.Characters.Current())] = held }
                for _, name in ipairs({ ELI, ADA }) do
                    MailworthyDB.characters[ns.Characters.Key(name, "Classic Beta PvP", "Alliance")] = { name = name,
                        realm = "Classic Beta PvP", faction = "Alliance", class = "MAGE", level = 20 }
                end
                held[ELI:lower()] = { name = ELI, items = { [ORE] = { count = 20, at = 1 }, [WOOL] = { count = 7, at = 1 } } }
                ns.Ledger.Add({ dir = "received", other = ADA, at = 1, items = { { itemID = 4338, count = 6 } } })
                for b, slots in pairs({ [0] = { 2, 9 }, [1] = { 1, 2 }, [5] = { 1 } }) do -- (room, and no ore or wool of its own)
                    for _, slot in ipairs(slots) do WowStub.setBag(b, slot, nil) end
                end
                put(1, ORE, "Copper Ore", 20)
                put(2, WOOL, "Wool Cloth", 12)
                put(3, 4338, "Mageweave Cloth", 6)
                put(4, 2771, "Tin Ore", 20)
                ns.Bags.InputsChanged("spec", true)
            end)

            local function atBank()
                BankFrame:Show()
                WowStub.state.bankOpen = true
                ns.Fire("BANKFRAME_OPENED")
                assert.is_true(B.stored:IsVisible(), "it opened by itself, with the column")
            end
            local function leave()
                BankFrame:Hide()
                WowStub.state.bankOpen = false
                ns.Fire("BANKFRAME_CLOSED")
            end
            local function comesOut()
                WowStub.runTimers()
                assert.is_false(ns.Stored.Busy())
                ns.Fire("BAG_UPDATE_DELAYED")
                assert.equal(0, #WowStub.state.sent, "the bank mails nothing")
                assert.same({}, WowStub.state.used, "and no item was used")
            end
            local function board(name)
                for _, b in ipairs(B.boards) do if b:IsVisible() and b.name:GetText():find(name, 1, true) then return b end end
            end

            it("by mouse: previewed to who stored it, sent as previewed, once", function()
                atBank()
                ns.Board.StoredHead(ELI).all:Click()
                comesOut()
                ns.Board.StoredRow(4338, ADA).act:Click()
                comesOut()
                ns.Board.StoredRow(2771).act:Click()
                comesOut()
                leave()
                open()
                local preview = previewed(ns)
                assert.same({ [ORE] = ELI, [WOOL] = ELI, [4338] = ADA }, preview, "what was only taken out is nobody's")
                assert.truthy(board(ELI))
                assert.truthy(board(ADA))
                _G.MailworthyBoardSend:Click()
                deliver(ns)
                assertSafeAndComplete(ns, preview, back)
                assert.equal(20, count(ORE, ELI))
                assert.equal(7, count(WOOL, ELI), "his 7 of the 12: the rest is still in the bank")
                assert.equal(5, WowStub.state.bags[WowStub.BANK_TAB][2].stackCount)
                assert.is_nil(ns.Held.Current(), "given back: held no more")
                close()
                open()
                assert.same({}, previewed(ns))
            end)

            it("by controller: one item, then Send", function()
                WowStub.state.gamepadUI = true
                atBank()
                local watcher = _G.MailworthyPadWatcher
                watcher.scripts.OnUpdate(watcher, 0.2)
                ns.Nav.Select(ns.Board.StoredRow(ORE, ELI).act)
                WowStub.state.now = WowStub.state.now + 1
                _G.MailworthyPadCross:Click()
                comesOut()
                leave()
                WowStub.state.activeFrame = MailFrame
                open()
                watcher.scripts.OnUpdate(watcher, 0.2)
                local preview = previewed(ns)
                assert.same({ [ORE] = ELI }, preview)
                ns.Nav.Select(_G.MailworthyBoardSend)
                WowStub.state.now = WowStub.state.now + 1
                _G.MailworthyPadCross:Click()
                deliver(ns)
                assertSafeAndComplete(ns, preview, back)
                assert.equal(20, count(ORE, ELI))
            end)

            it("a lock, a character gone, Undo and a mailbox closed without Send each keep it here", function()
                atBank()
                ns.Board.StoredHead(ELI).all:Click()
                comesOut()
                leave()
                ns.Locks.ToggleItem(ORE, "x", "spec")
                open()
                assert.same({ [WOOL] = ELI }, previewed(ns), "locked since")
                local key = ns.Characters.Key(ELI, "Classic Beta PvP", "Alliance")
                local eli = MailworthyDB.characters[key]
                MailworthyDB.characters[key] = nil
                ns.Bags.InputsChanged("spec", true)
                ns.MailWindow.Refresh()
                assert.same({}, previewed(ns), "no character of this account any more")
                MailworthyDB.characters[key] = eli
                ns.Locks.ToggleItem(ORE, "x", "spec")
                ns.Bags.InputsChanged("spec", true)
                ns.MailWindow.Refresh()
                assert.same({ [ORE] = ELI, [WOOL] = ELI }, previewed(ns))
                close()
                open()
                assert.same({}, previewed(ns), "the mark was for one visit; it is held for them")
                close()
                atBank()
                ns.Board.StoredRow(4338, ADA).act:Click()
                comesOut()
                _G.MailworthyBoardUndo:Click()
                leave()
                open()
                assert.same({}, previewed(ns))
                assert.equal(0, #WowStub.state.sent)
            end)

            it("a stack something else swaps before Send isn't sent in its place; switched off, no column", function()
                atBank()
                ns.Board.StoredRow(ORE, ELI).act:Click()
                comesOut()
                leave()
                open()
                assert.same({ [ORE] = ELI }, previewed(ns))
                for b, slots in pairs(WowStub.state.bags) do
                    for slot, it in pairs(slots) do
                        if b < WowStub.BANK_TAB and it.itemID == ORE then
                            slots[slot] = WowStub.item(2771, "Tin Ore", { count = 20, sell = 5, class = 7, subclass = 7 })
                        end
                    end
                end
                _G.MailworthyBoardSend:Click()
                for _ = 1, 5 do WowStub.runTimers() end
                assert.equal(0, #WowStub.state.sent)
                close()
                MailworthyDB.features.stored = false
                BankFrame:Show()
                WowStub.state.bankOpen = true
                ns.Fire("BANKFRAME_OPENED")
                assert.is_false(B.stored:IsVisible())
                assert.is_nil(ns.Stored.Groups())
                leave()
            end)
        end)

        it("folded, or on the Inbox, the board's Send sends nothing", function()
            open()
            ns.Widgets.Fold(ns.MailWindow.Frame(), "spec")
            _G.MailworthyBoardSend:Click()
            WowStub.runTimers()
            assert.equal(0, #WowStub.state.sent)
            ns.Widgets.Unfold(ns.MailWindow.Frame(), "spec")
            SendMailFrame:Hide()
            InboxFrame:Show()
            ns.MailWindow.Show("inbox")
            assert.is_false(_G.MailworthyBoardSend:IsEnabled())
            _G.MailworthyBoardSend.scripts.OnClick(_G.MailworthyBoardSend)
            WowStub.runTimers()
            assert.equal(0, #WowStub.state.sent)
        end)

        it("Stop during a run, from the same button", function()
            open()
            _G.MailworthyBoardSend:Click()
            assert.is_true(ns.Mailer.Busy())
            assert.equal("Stop", _G.MailworthyBoardSend:GetText())
            assert.is_false(ns.Board.PickUp(itemOf(3001), "arrows"), "nothing moves during a send")
            _G.MailworthyBoardSend:Click()
            deliver(ns)
            assert.is_true(#WowStub.state.sent <= 1)
        end)

        it("switched off: the lists, and nothing that can move an item", function()
            start({ leatherBoard = false })
            ns.Fire("MAIL_SHOW")
            mailbox()
            _G.MailworthyMailButton:Click()
            assert.is_false(ns.Board.Showing())
            assert.is_true(_G.MailworthyMailRow1:IsVisible())
            local preview = previewed(ns)
            _G.MailworthyMailSend:Click()
            deliver(ns)
            assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        end)
    end)
end)

describe("critical path: an older build's SavedVariables", function()
    -- What a player upgrading from an early alpha carries: the discovery self-test,
    -- slot locks (alpha3/alpha4), a 30-day-old mail record, and none of the tables
    -- later builds added (routes, peers, fresh, realms, tierCheck, features).
    local function oldSaved()
        return {
            db = {
                selftest = { answers = { U1 = "yes" }, log = { "old line" } },
                settings = { minGain = 500, duration = 2 },
                bankAlts = { [REALM_KEY] = BANK_ALT },
                names = { { name = BANK_ALT, realm = "Classic Beta PvP", faction = "Alliance" } },
                characters = { ["Roknua Themicrulah|Classic Beta PvP|Alliance"] = { name = BANK_ALT,
                    realm = "Classic Beta PvP", faction = "Alliance", class = "WARRIOR", level = 5 } },
                mailed = { [2770] = { at = 1700000000, route = "ah" } },
                blocked = {},
                log = {},
            },
            charDB = { lockedSlots = { ["0:4"] = true } }, -- the Silver Ore's slot
        }
    end

    it("loads, logs in, keeps the old lock, and mails", function()
        local ns = loadAddon(oldSaved())
        local prices = fillBags() -- the bags are there before login, as in game
        useAuctionator(prices)
        ns.Fire("ADDON_LOADED", "Mailworthy")
        ns.Fire("PLAYER_LOGIN")
        assert.is_true(ns.Locks.IsItemLocked(2775), "the alpha slot lock became an item lock")
        assert.is_nil(MailworthyDB.selftest, "the discovery self-test data is dropped")
        assert.equal(BANK_ALT, ns.Config.BankAlt())
        ns.Fire("MAIL_SHOW")
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.is_not_nil(next(preview))
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        assertQuiet(ns)
        local report = ns.Report.Build()
        assert.truthy(report:find(BANK_ALT, 1, true), "/mw report still builds")
        assert.is_nil(MailworthyAPI.v1.GetGuildExport(), "no guild: the export is nil, not an error")
        assert.is_nil(next(MailworthyDB.guildGiven), "nothing counted without a guild rule")
        _G.Auctionator = nil
    end)

    -- The one "Profession materials" button's saved values (before the switch per profession, 2026-11-29):
    -- a profession nobody has set since still follows them, off or on the bank alt.
    it("the old Profession materials setting, off or on my bank alt: every profession still follows it", function()
        local saved = oldSaved()
        saved.charDB.settings = { keepProfessionMats = false }
        local ns = loadAddon(saved)
        local prices = fillBags()
        WowStub.state.professions = { { index = 1, name = "Blacksmithing", rank = 50, maxRank = 150, skillLine = 164 } }
        WowStub.setBag(2, 6, WowStub.item(2840, "Copper Bar", { count = 10, sell = 10, class = 7, subclass = 7 }))
        prices[WowStub.link(2840, "Copper Bar")] = 900
        useAuctionator(prices)
        ns.Fire("ADDON_LOADED", "Mailworthy")
        ns.Fire("PLAYER_LOGIN")
        assert.equal("off", ns.Config.ProfessionMode(164), "saved off: Blacksmithing's switch reads Off")
        ns.Fire("MAIL_SHOW")
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(BANK_ALT, preview[2840], "the bar is sold, as before the update")
        MailworthyCharDB.settings.keepProfessionMats, MailworthyCharDB.settings.matsToBankAlt = true, true
        ns.MailWindow.Refresh()
        assert.equal("alt", ns.Config.ProfessionMode(164), "saved on my bank alt: the switch reads Alt")
        preview = previewed(ns)
        assert.equal(BANK_ALT, preview[2840])
        assert.equal("Alt", ns.MailWindow.PickText(2840), "and its row says Alt, with Here beside it")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true })
        assertQuiet(ns)
        _G.Auctionator = nil
    end)

    -- A binding saved before the Gear switch and the 10s default (2026-11-11): it has no `gear`
    -- field and its own cap. Nothing about it changes: it takes every green piece under its cap.
    it("a binding saved before the Gear switch keeps its 5g cap and still takes every green piece", function()
        local saved = oldSaved()
        saved.db.routes = { [REALM_KEY] = { { to = BOB, profession = ENCHANTING, cap = 50000, at = 1700000000 } } }
        local ns = loadAddon(saved)
        local prices = fillBags()
        WowStub.setBag(2, 6, WowStub.item(10940, "Strange Dust", { count = 20, sell = 2, class = 7, subclass = 12 }))
        prices[WowStub.link(10940, "Strange Dust")] = 3
        useAuctionator(prices)
        -- the robes sell for 50s and disenchant for 9s: only a binding with the switch on would leave them
        _G.DisenchantValueAPI = { GetValue = function(l) return tostring(l):find("item:6515", 1, true) and 900 or nil end }
        finally(function() _G.Auctionator, _G.DisenchantValueAPI = nil, nil end)
        ns.Fire("ADDON_LOADED", "Mailworthy")
        ns.Fire("PLAYER_LOGIN")
        local binding = ns.Routes.List()[1]
        assert.equal(50000, binding.cap, "a saved binding keeps the cap it has")
        assert.is_nil(binding.gear, "and the switch is off")
        ns.Fire("MAIL_SHOW")
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(BOB, preview[10940])
        assert.equal(BOB, preview[6515], "under its 5g cap, the switch off: to the enchanter, as before")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
        assertQuiet(ns)
    end)

    -- The one Potions binding for both kinds that v0.51.0 and v0.52.0 saved (`potions = true`). At login it
    -- becomes Healing potions and Mana potions to the same player (operator, 2026-12-04: "Split it in two"),
    -- healing only for a warrior, who got no mana potions before either: the same mail as before the update.
    it("a Potions binding saved by v0.52.0: split in two at login, the same potions to the same players", function()
        local WARRIOR = "Tank Friend"
        local saved = oldSaved()
        saved.db.routes = { [REALM_KEY] = { { to = BOB, potions = true, toClass = "PALADIN", cap = 1000, at = 1700000000 } } }
        saved.charDB.routes = { { to = WARRIOR, potions = true, toClass = "WARRIOR", cap = 1000, at = 1700000001 } }
        local ns = loadAddon(saved)
        local prices = fillBags()
        local function put(slot, it, price)
            WowStub.setBag(0, slot, it)
            if price then prices[it.hyperlink] = price end
        end
        put(16, WowStub.item(6149, "Greater Mana Potion", { count = 2, sell = 120, class = 0 }), 600)
        put(17, WowStub.item(929, "Healing Potion", { count = 3, sell = 75, class = 0 }), 300)
        put(18, WowStub.item(1710, "Greater Healing Potion", { count = 6, sell = 125, class = 0 }), 500)
        useAuctionator(prices)
        finally(function() _G.Auctionator = nil end)
        ns.Fire("ADDON_LOADED", "Mailworthy")
        ns.Fire("PLAYER_LOGIN")
        ns.Locks.ToggleItem(1710, WowStub.link(1710, "Greater Healing Potion"), "spec")
        local described = {}
        for i, r in ipairs(ns.Routes.List()) do described[i] = ns.Routes.Describe(r) end
        assert.same({ "Healing potions to Tank Friend", "Healing potions to Bob Surname", "Mana potions to Bob Surname" },
            described, "this character's first (a warrior: healing only), then the account's two")
        for _, r in ipairs(ns.Routes.List()) do assert.equal(1000, r.cap, "each keeps the cap it had") end
        ns.Fire("MAIL_SHOW")
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(WARRIOR, preview[929], "the healing potion: this character's binding, as before")
        assert.equal(WARRIOR, preview[3928], "one with no auction price too")
        assert.equal(BOB, preview[6149], "the mana potion: Bob, as before (a warrior takes none)")
        assert.is_nil(preview[1710], "locked: it stays")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true, [WARRIOR] = true })
        assertQuiet(ns)
    end)

    -- A guild template taken by a build from before the Gear switch: it stored the Enchanting rule's
    -- cap as it travelled (odd = the switch on, Guild.WireCap) with no `gear` field. After the update
    -- that copy is read as the switch on (Guild.ReadSaved; Codex review, 2026-11-11).
    it("a guild template saved by a build from before the Gear switch: its odd cap is the switch, on", function()
        local saved = oldSaved()
        local rev = 1791900000 - 3600
        saved.db.guildTemplates = { [REALM_KEY .. "|Bank Of Azeroth"] = { rev = rev, from = "Guild Master", at = rev,
            use = true, rules = { { profession = ENCHANTING, to = BOB, cap = 100001 } } } }
        local ns = loadAddon(saved)
        WowStub.state.guild = { clubId = 7, name = "Bank Of Azeroth", members = {
            { name = "Guild Master", rank = 0, online = true }, { name = BOB, rank = 3, online = true } } }
        local prices = fillBags()
        WowStub.setBag(2, 6, WowStub.item(10940, "Strange Dust", { count = 20, sell = 2, class = 7, subclass = 12 }))
        prices[WowStub.link(10940, "Strange Dust")] = 3
        useAuctionator(prices)
        -- the robes sell for 50s (under the rule's 10g cap) and disenchant for 9s
        _G.DisenchantValueAPI = { GetValue = function(l) return tostring(l):find("item:6515", 1, true) and 900 or nil end }
        finally(function() _G.Auctionator, _G.DisenchantValueAPI = nil, nil end)
        ns.Fire("ADDON_LOADED", "Mailworthy")
        ns.Fire("PLAYER_LOGIN")
        local rule = ns.Routes.List()[1]
        assert.equal("de", rule.gear)
        assert.equal(100000, rule.cap)
        ns.Fire("MAIL_SHOW")
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(BOB, preview[10940])
        assert.equal(BANK_ALT, preview[6515], "the switch is on: the robes sell for more than they disenchant for")
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
        assertQuiet(ns)
    end)

    -- v0.30.0 (before guild contributions): a guild template in use and a full mail log with no
    -- guild tags. The next guild rule's mail is tagged and counted; nothing earlier is, and the
    -- count outlives the log's pruning.
    it("v0.30.0's guild template and full mail log: the next guild rule's mail is tagged and counted", function()
        local saved = oldSaved()
        local rev = 1791900000 - 3600
        saved.db.guildTemplates = { [REALM_KEY .. "|Bank Of Azeroth"] = { rev = rev, from = "Guild Master", at = rev,
            use = true, rules = { { profession = ENCHANTING, to = BOB, cap = 50000 } } } }
        local log = {}
        for i = 1, 2000 do
            log[i] = { id = i, at = rev - i, dir = "received", char = "Rettana Quilwrit", other = "Someone Else",
                subject = "old", items = { { itemID = 10940, name = "Strange Dust", count = 1 } }, money = 0, cod = 0 }
        end
        saved.db.ledger = { [REALM_KEY] = { log = log, players = {}, expect = {}, outbox = {}, nextId = 0 } }
        local ns = loadAddon(saved)
        WowStub.state.guild = { clubId = 7, name = "Bank Of Azeroth", members = {
            { name = "Guild Master", rank = 0, online = true }, { name = BOB, rank = 3, online = true } } }
        local prices = fillBags()
        WowStub.setBag(2, 6, WowStub.item(10940, "Strange Dust", { count = 20, sell = 2, class = 7, subclass = 12 }))
        prices[WowStub.link(10940, "Strange Dust")] = 3
        useAuctionator(prices)
        ns.Fire("ADDON_LOADED", "Mailworthy")
        ns.Fire("PLAYER_LOGIN")
        assert.same({}, MailworthyDB.guildGiven, "the counters start empty: nothing before this build is counted")
        assert.same({}, MailworthyDB.guildHeard, "no guildmate's counts before this build")
        ns.Fire("MAIL_SHOW")
        mailbox()
        _G.MailworthyMailButton:Click()
        local preview = previewed(ns)
        assert.equal(BOB, preview[10940])
        _G.MailworthyMailSend:Click()
        deliver(ns)
        assertSafeAndComplete(ns, preview, { [BANK_ALT] = true, [BOB] = true })
        assert.equal(ns.Ledger.LOG_MAX, #ns.Ledger.Store().log, "the log is pruned to its cap")
        local key = REALM_KEY .. "|Bank Of Azeroth"
        local units = 0
        for i, mail in ipairs(WowStub.state.sent) do
            if mail.name == BOB then
                for _, it in ipairs(WowStub.state.sentItems[i]) do units = units + it.count end
            end
        end
        assert.is_true(units >= 20, "the Strange Dust went to Bob")
        for _, e in ipairs(ns.Ledger.Store().log) do
            if e.dir == "sent" then
                assert.equal(e.other == BOB and "guild" or nil, e.scope, "mail to " .. e.other)
                if e.other == BOB then assert.equal(rev, e.guild.rev) end
            end
        end
        assert.equal(units, MailworthyDB.guildGiven[key]["rettana quilwrit"].total)
        for i = 1, ns.Ledger.LOG_MAX do ns.Ledger.Add({ dir = "received", other = "Someone Else", subject = "new " .. i }) end
        for _, e in ipairs(ns.Ledger.Store().log) do assert.is_nil(e.guild, "the tagged mail should have been pruned") end
        assert.equal(units, MailworthyAPI.v1.GetGuildExport().givers[1].itemsAllTime, "the count outlives the log")
        assertQuiet(ns)
        _G.Auctionator = nil
    end)
end)
