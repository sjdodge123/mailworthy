-- Regression guard (alpha1 + alpha2, 2026-10-13): writing into Blizzard's
-- controller UI (prompted-binding footers, FrameControlsManager registration,
-- the gamepad More menu) tainted gamepad input. Mailworthy may only READ
-- FrameControlsManager:GetActiveFrame() and SmartNavigation:GetCurrentButton().
local loadAddon = require("spec.support.load_addon")

describe("no mail tab switching from Mailworthy's code", function()
    it("never calls MailFrameTab_OnClick or clicks a mail tab (the Inbox button is a secure click)", function()
        for _, file in ipairs({ "MailWindow", "MailTooltip", "MailRows", "MailRecipients", "MailBanners", "MailBindings",
            "MailTotals", "MailSend", "MailTabs", "MailButton", "Mailer", "Nav", "PadKey", "Core", "SettingsUI", "RoutesUI" }) do
            local source = assert(io.open("Mailworthy/" .. file .. ".lua")):read("*a")
            local code = source:gsub("%-%-[^\n]*", "") -- comments may name it
            assert.is_nil(code:find("MailFrameTab_OnClick", 1, true), file)
            assert.is_nil(code:find("MailFrameTab%d*[:.]Click"), file)
            assert.is_nil(code:find("PanelTemplates_SetTab", 1, true), file)
        end
    end)
end)

-- The mail window's Bags button (operator, 2026-11-30). With the controller UI on, the game's bag calls
-- show the combined bag, whose OnShow and search box run SmartNavigation:RefreshButtonGroups: from addon
-- code that is a write into the controller UI. So one call only, ToggleAllBags, in MailSend.lua, behind
-- MailWindow.CanToggleBags (never with the controller UI on; mail_window_spec presses it there).
describe("the game's bags are opened from one place only", function()
    it("no file calls a bag-opening global but MailSend's ToggleAllBags, behind CanToggleBags", function()
        local toc = assert(io.open("Mailworthy/Mailworthy.toc")):read("*a")
        local seen = 0
        for file in toc:gmatch("([%w_]+)%.lua") do
            local source = assert(io.open("Mailworthy/" .. file .. ".lua")):read("*a")
            local code = source:gsub("%-%-[^\n]*", "") -- comments may name them
            for _, banned in ipairs({ "OpenAllBags", "OpenBackpack", "ToggleBackpack", "OpenBag", "ToggleBag",
                "CloseAllBags", "CloseBackpack" }) do
                assert.is_nil(code:find(banned .. "%f[%W]"), file .. " calls " .. banned)
            end
            if code:find("ToggleAllBags", 1, true) then
                assert.equal("MailSend", file)
                seen = seen + 1
            end
        end
        assert.equal(1, seen)
        local send = assert(io.open("Mailworthy/MailSend.lua")):read("*a")
        local body = send:match("function UI%.ToggleBags%(%)(.-)\nend")
        assert.truthy(body:find("if not UI.CanToggleBags() then return false end", 1, true), "the check comes first")
        assert.truthy(send:match("function UI%.CanToggleBags%(pad%)(.-)\nend"):find("return not pad and", 1, true))
    end)
end)

describe("bag addons draw without frames or controller UI (BagAddons.lua)", function()
    it("creates no frame, never touches focus, menus or smart navigation", function()
        local source = assert(io.open("Mailworthy/BagAddons.lua")):read("*a")
        local code = source:gsub("%-%-[^\n]*", "") -- comments may name them
        for _, banned in ipairs({ "CreateFrame", "SetFocus", "ModifyMenu", "SmartNavigation", "FrameControlsManager",
            "GamepadSharedUtility", "ShowUIPanel", "smartNavigation", "OnSmartNav", "buttonContext" }) do
            assert.is_nil(code:find(banned, 1, true), banned)
        end
    end)
end)

describe("no writes into the controller UI", function()
    local saved
    before_each(function()
        saved = { util = GamepadSharedUtility, mode = GamepadMode, menu = Menu, nav = SmartNavigation }
        local function forbidden(name) return function() error("Mailworthy called " .. name) end end
        _G.GamepadSharedUtility = setmetatable({}, { __index = function(_, k) return forbidden("GamepadSharedUtility." .. k) end })
        _G.GamepadMode = { FrameControlsManager = setmetatable({ GetActiveFrame = function() return MailFrame end },
            { __index = function(_, k) return forbidden("FrameControlsManager:" .. k) end }) }
        _G.Menu = setmetatable({}, { __index = function(_, k) return forbidden("Menu." .. k) end })
        _G.SmartNavigation = setmetatable({ GetCurrentButton = function() return nil end },
            { __index = function(_, k) return forbidden("SmartNavigation:" .. k) end })
    end)
    after_each(function()
        _G.GamepadSharedUtility, _G.GamepadMode, _G.Menu, _G.SmartNavigation = saved.util, saved.mode, saved.menu, saved.nav
    end)

    it("logs in, opens the mailbox, binds Triangle, opens the window, report and settings without touching them", function()
        local ns = loadAddon()
        InboxFrame.gamepadFooter = WowStub.footer()
        ns.Fire("PLAYER_LOGIN")
        ns.Config.SetBankAlt("Roknua Themicrulah")
        WowStub.setBag(0, 1, WowStub.item(2770, "Copper Ore", { count = 20, sell = 5 }))
        MailFrame:Show()
        SendMailFrame:Show()
        ns.Fire("MAIL_SHOW")
        WowStub.state.gamepadUI = true
        MailworthyPadWatcher.scripts.OnUpdate(MailworthyPadWatcher, 0.2)
        _G.MailworthyPadTriangle:Click()
        MailworthyPadWatcher.scripts.OnUpdate(MailworthyPadWatcher, 0.2)
        _G.MailworthyPadRight:Click()
        assert.is_true(ns.MailWindow.Frame():IsShown())
        _G.MailworthyMailSend:Click() -- no Auctionator: the white Copper Ore goes
        WowStub.runTimers()
        assert.equal(1, #WowStub.state.sent)
        ns.Locks.ToggleSelectedBagSlot()
        ns.HandleSlash("report")
        -- the friends window (guild roster read through C_Club, a binding made with the controller)
        WowStub.state.guild = { clubId = 7, members = { { name = "Bob Surname", level = 30, online = true, professions = { 333 } } } }
        ns.HandleSlash("friends")
        MailworthyPadWatcher.scripts.OnUpdate(MailworthyPadWatcher, 0.2)
        _G.MailworthyFriendsPick1:Click()
        -- Enchanting (Healing potions, Mana potions, Food, then alphabetical: Alchemy, Blacksmithing, Cooking, Enchanting)
        _G.MailworthyFriendsProfession7:Click()
        assert.equal(333, ns.Routes.List()[1].profession)
        assert.equal(1, ns.Routes.Count())
        _G.MailworthyFriendsDone:Click()
        -- settings over the window, driven by the controller; then away from the mailbox
        _G.MailworthyMailSettings:Click()
        MailworthyPadWatcher.scripts.OnUpdate(MailworthyPadWatcher, 0.2)
        _G.MailworthyPadDown:Click()
        _G.MailworthySettingsDuration2:Click()
        WowStub.state.activeFrame = nil
        MailworthyPadWatcher.scripts.OnUpdate(MailworthyPadWatcher, 0.2)
        -- the mail ledger: a mail taken from the inbox (post-hooks only), the window, the export
        WowStub.state.inbox = { { sender = "Bob Surname", subject = "mats",
            items = { { itemID = 2589, name = "Linen Cloth", count = 20 } } } }
        _G.TakeInboxItem(1, 1)
        ns.Fire("MAIL_SUCCESS", 2589)
        _G.MailworthySettingsRouting:Click() -- Mail routing, then its Mail ledger... (2026-11-22)
        _G.MailworthyFriendsLedger:Click()
        assert.equal("settings", ns.PadKey.Wanted(), "the ledger window takes the controller like the others")
        _G.MailworthyLedgerExport:Click()
        assert.equal(0, #InboxFrame.gamepadFooter.calls)
        assert.falsy(table.concat(MailworthyDB.log, "\n"):find("Mailworthy called", 1, true))
    end)

    it("tags Auctionator's Selling tab buttons without touching them (AuctionatorTags.lua)", function()
        local ns = loadAddon()
        _G.Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function() return 174 end } } }
        _G.AuctionatorGroupsViewItemMixin = { SetItemInfo = function() end }
        ns.Fire("PLAYER_LOGIN")
        ns.Config.SetBankAltHere() -- tags show on the bank alt
        WowStub.setBag(0, 1, WowStub.item(2770, "Copper Ore", { count = 20, sell = 5 }))
        ns.Fire("BAG_UPDATE_DELAYED")
        -- an Auctionator item button (no Lua field may be written on it), created after login
        local button = WowStub.itemButton(nil, nil)
        WowStub.state.gamepadUI = true
        _G.AuctionatorGroupsViewItemMixin.SetItemInfo(button, { itemLink = WowStub.link(2770, "Copper Ore"), itemCount = 20,
            locations = { { GetBagAndSlot = function() return 0, 1 end } } })
        assert.equal("AH", button.fontStrings[1] and button.fontStrings[1].text)
        _G.Auctionator, _G.AuctionatorGroupsViewItemMixin = nil, nil
        assert.falsy(table.concat(MailworthyDB.log, "\n"):find("Mailworthy called", 1, true))
        assert.falsy(table.concat(MailworthyDB.log, "\n"):find("error", 1, true))
    end)
end)
