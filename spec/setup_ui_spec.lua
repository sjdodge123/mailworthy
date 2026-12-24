-- Quick setup (operator, 2026-11-29: "a quick setup button on the mail screen that provides a step by step on
-- setting up common controls and bindings"; media/bank-dock-prototype.html, view 3): four steps and a summary,
-- buttons only, every press saved at once through what Settings and Mail routing already call.
local loadAddon = require("spec.support.load_addon")

describe("quick setup", function()
    local ns
    local PENNY, VELA = "Penny Ledgerwick", "Vela Tanner"
    local REALM, FACTION = "Classic Beta PvP", "Alliance"
    local function known(name, class, level, professions)
        MailworthyDB.characters[ns.Characters.Key(name, REALM, FACTION)] = { name = name, realm = REALM, faction = FACTION,
            class = class, level = level, professions = professions }
    end
    local function lit(name) return ns.Widgets.IsToggled(_G[name]) end
    local function mailbox()
        MailFrame:Show()
        SendMailFrame:Show()
        ns.MailWindow.Show("send")
    end

    before_each(function()
        ns = loadAddon()
        ns.Fire("PLAYER_LOGIN")
        known(PENNY, "MAGE", 6)
        known(VELA, "ROGUE", 31, { { skillLine = 165, name = "Leatherworking", rank = 140, maxRank = 225 } })
        WowStub.state.professions = { { index = 1, name = "Tailoring", rank = 150, maxRank = 225, skillLine = 197 },
            { index = 2, name = "Mining", rank = 60, maxRank = 75, skillLine = 186 },
            { index = 3, name = "First Aid", rank = 5, maxRank = 75, skillLine = 129 } }
    end)
    after_each(function()
        for _, line in ipairs(ns.Log.Lines()) do assert.is_nil(line:find("error", 1, true), line) end
        assert.equal(0, WowStub.focusCalls, "SetFocus was called")
    end)

    describe("the way in", function()
        -- Codex review, 2026-11-30: tabs that grow with their text could end outside the window. The window
        -- takes the width they need, never less than its own.
        it("the step tabs sit inside the window: one after another, the window as wide as they need", function()
            assert.equal(460, ns.SetupUI.TabsWidth, "four tabs at their least, 4 apart, 24 each side")
            assert.equal(24 + 3 * 104, rawget(_G.MailworthySetupStep4, "points").TOPLEFT[4])
        end)

        it("the mail window's title bar has Setup; with nothing set up a notice points at it, once", function()
            mailbox()
            assert.is_true(_G.MailworthyMailSetup:IsShown(), "always there")
            assert.is_true(ns.SetupUI.Wanted())
            assert.is_true(_G.MailworthyMailSetupStart:IsShown(), "no bank alt, no binding: the notice")
            _G.MailworthyMailSetupNot:Click()
            assert.is_false(_G.MailworthyMailSetupStart:IsShown(), "Not now: gone")
            assert.is_true(MailworthyDB.setupDismissed)
            ns.MailWindow.Refresh()
            assert.is_false(_G.MailworthyMailSetupStart:IsShown(), "and it doesn't come back")
            assert.is_true(_G.MailworthyMailSetup:IsShown(), "the button stays")
            _G.MailworthyMailSetup:Click()
            assert.is_true(ns.SetupUI.Frame():IsShown())
            _G.MailworthyMailSetup:Click()
            assert.is_false(ns.SetupUI.Frame():IsShown(), "pressed again: closed")
        end)

        it("no notice once a bank alt or a binding is set, or setup was finished", function()
            ns.Config.SetBankAlt(PENNY)
            assert.is_false(ns.SetupUI.Wanted())
            ns.Config.ClearBankAlt()
            ns.Routes.Add(VELA, 165)
            assert.is_false(ns.SetupUI.Wanted(), "a binding: set up")
            ns.Routes.Remove(ns.Routes.Key(165, VELA))
            assert.is_true(ns.SetupUI.Wanted())
            ns.SetupUI.Show()
            ns.SetupUI.SetStep("done")
            assert.is_false(ns.SetupUI.Wanted(), "finished without setting anything: still no nagging")
        end)

        -- Codex review, 2026-11-29: as a D-pad stop the title bar's Setup became the controller's start and
        -- took the top row's Up-to-Send shortcut.
        it("with a controller the title bar's Setup is no D-pad stop; Settings > Bags and more has Quick setup...", function()
            WowStub.state.gamepadUI = true
            WowStub.state.layout = true
            ns.Config.SetBankAlt(PENNY)
            WowStub.setBag(0, 1, WowStub.item(2770, "Copper Ore", { count = 10, sell = 5 }))
            mailbox()
            for _, c in ipairs(ns.Nav.Candidates()) do
                assert.are_not.equal(_G.MailworthyMailSetup, c.button, "Setup is for the mouse")
            end
            ns.BankDock.Toggle("spec")
            for _, c in ipairs(ns.Nav.Candidates()) do assert.are_not.equal(_G.MailworthyBankSetup, c.button) end
            ns.BankDock.Frame():Hide()
            ns.SettingsUI.Show(nil, "more")
            assert.is_true(_G.MailworthySettingsSetup:IsShown())
            assert.equal("Quick setup...", _G.MailworthySettingsSetup:GetText())
            local reachable = false
            for _, c in ipairs(ns.Nav.Candidates()) do reachable = reachable or c.button == _G.MailworthySettingsSetup end
            assert.is_true(reachable, "a D-pad stop in Settings")
            _G.MailworthySettingsSetup:Click()
            assert.is_true(ns.SetupUI.Frame():IsShown())
            WowStub.state.layout = nil
        end)

        it("/mw setup, the notice's Setup and the bank dock's Setup open it", function()
            ns.HandleSlash("setup")
            assert.is_true(ns.SetupUI.Frame():IsShown())
            ns.SetupUI.Frame():Hide()
            mailbox()
            _G.MailworthyMailSetupStart:Click()
            assert.is_true(ns.SetupUI.Frame():IsShown())
            ns.SetupUI.Frame():Hide()
            ns.BankDock.Toggle("spec")
            _G.MailworthyBankSetup:Click()
            assert.is_true(ns.SetupUI.Frame():IsShown())
        end)
    end)

    describe("the steps", function()
        before_each(function() ns.SetupUI.Show() end)

        it("1 Bank alt: a character, this character, or none; Back hidden, Next moves on", function()
            assert.equal("alt", ns.SetupUI.Step())
            assert.is_true(lit("MailworthySetupStep1"))
            assert.is_false(_G.MailworthySetupBack:IsShown(), "the first step: nowhere back")
            assert.equal("Penny Ledgerwick  |cffaaaaaamage 6|r", _G.MailworthySetupChoice1:GetText())
            assert.is_true(lit("MailworthySetupNone"), "none yet")
            _G.MailworthySetupChoice1:Click()
            assert.equal(PENNY, ns.Config.BankAlt())
            assert.is_true(lit("MailworthySetupChoice1"))
            assert.is_false(lit("MailworthySetupNone"))
            _G.MailworthySetupHere:Click()
            assert.is_true(ns.Config.IsBankAltHere())
            assert.is_true(lit("MailworthySetupHere"))
            assert.is_false(lit("MailworthySetupChoice1"))
            _G.MailworthySetupNone:Click()
            assert.is_nil(ns.Config.BankAlt())
            _G.MailworthySetupChoice1:Click()
            _G.MailworthySetupNext:Click()
            assert.equal("professions", ns.SetupUI.Step())
            assert.is_true(_G.MailworthySetupBack:IsShown())
        end)

        it("2 Professions: a switch each, the barely trained one pointed out, Sell what I gather", function()
            ns.SetupUI.SetStep("professions")
            assert.is_true(_G.MailworthySetupProf1Here:IsShown())
            assert.is_true(_G.MailworthySetupProf2Off:IsShown(), "Tailoring and First Aid; Mining gathers")
            assert.is_false(_G.MailworthySetupProf3Here:IsShown())
            local firstAid = ns.Config.ProfessionSwitches()[2]
            assert.truthy(ns.SetupUI.ProfessionNote(firstAid):find("Skill 5: not leveling it here? Pick Alt or Off.", 1, true))
            assert.is_nil(ns.SetupUI.ProfessionNote(ns.Config.ProfessionSwitches()[1]):find("not leveling", 1, true),
                "Tailoring 150 is being leveled")
            _G.MailworthySetupProf2Off:Click()
            assert.equal("off", ns.Config.ProfessionMode(129))
            assert.is_true(lit("MailworthySetupProf2Off"))
            assert.truthy(ns.SetupUI.ProfessionNote(ns.Config.ProfessionSwitches()[2]):find("valued like anything else", 1, true))
            _G.MailworthySetupProf1Alt:Click()
            assert.equal("alt", ns.Config.ProfessionMode(197))
            assert.equal("Sell what I gather: off", _G.MailworthySetupGather:GetText())
            _G.MailworthySetupGather:Click()
            assert.is_true(ns.Config.Get("sellGathered"))
            WowStub.state.professions = {}
            ns.SetupUI.Refresh()
            assert.is_false(_G.MailworthySetupProf1Here:IsShown(), "no crafting profession: no switch")
            assert.is_false(_G.MailworthySetupGather:IsShown())
        end)

        it("3 Friends and guild: an alt's profession one press away, pressed again unbinds; Add a binding... opens Mail routing", function()
            ns.SetupUI.SetStep("routing")
            local list = ns.SetupUI.Suggestions()
            assert.equal(1, #list, "Vela's Leatherworking; Penny has no profession")
            assert.equal(VELA, list[1].name)
            assert.equal("Bind", _G.MailworthySetupBind1:GetText())
            assert.is_false(_G.MailworthySetupBind2:IsShown())
            _G.MailworthySetupBind1:Click()
            assert.truthy(ns.Routes.Get(ns.Routes.Key(165, VELA)), "bound, as Mail routing would")
            assert.equal("Bound", _G.MailworthySetupBind1:GetText())
            assert.is_true(lit("MailworthySetupBind1"))
            assert.equal("Your bindings: Leatherworking materials to Vela.",
                ns.SetupUI.BindingsText(ns.Routes.Personal()):gsub("leather and hides", "Leatherworking materials"))
            _G.MailworthySetupBind1:Click()
            assert.is_nil(ns.Routes.Get(ns.Routes.Key(165, VELA)), "bound here a moment ago: one press takes it back")
            assert.truthy(ns.SetupUI.BindingsText({}):find("No bindings yet", 1, true))
            assert.is_false(_G.MailworthySetupGuild:IsShown(), "no guild template: no switch")
            _G.MailworthySetupAdd:Click()
            assert.is_true(ns.RoutesUI.Frame():IsShown())
        end)

        it("3 a long list of bindings is named up to twelve, then counted", function()
            for i = 1, 40 do ns.Routes.Add("Friend Number" .. i, "MAGE") end
            local text = ns.SetupUI.BindingsText(ns.Routes.Personal())
            assert.equal(ns.SetupUI.BINDINGS_NAMED, select(2, text:gsub("Mage items to", "")))
            assert.truthy(text:find("and 28 more (Add a binding... lists them all).", 1, true))
        end)

        it("3 a Bind with no room for it says why, in chat", function()
            for i = 1, ns.Routes.MAX do ns.Routes.Add("Friend Number" .. i, "MAGE") end
            ns.SetupUI.SetStep("routing")
            _G.MailworthySetupBind1:Click()
            assert.is_nil(ns.Routes.Get(ns.Routes.Key(165, VELA)))
            assert.equal("Bind", _G.MailworthySetupBind1:GetText())
            assert.truthy(table.concat(WowStub.printed, "\n"):find("Not bound: 100 bindings is the limit", 1, true))
        end)

        -- The operator's screenshot, 2026-12-11: ten bindings, "Your bindings: ..." on four lines, drawn
        -- over the first row.
        it("3 a bindings line that wraps pushes the rows down, never under it", function()
            ns.SetupUI.SetStep("routing")
            local line = ns.SetupUI.BindingsLine()
            local before, addBefore = _G.MailworthySetupBind1.point[5], _G.MailworthySetupAdd.point[5]
            rawset(line, "GetStringHeight", function() return 22 end) -- two lines: as it was
            ns.SetupUI.Refresh()
            assert.equal(before, _G.MailworthySetupBind1.point[5])
            rawset(line, "GetStringHeight", function() return 46 end) -- four lines
            ns.SetupUI.Refresh()
            assert.equal(before - 20, _G.MailworthySetupBind1.point[5], "the first row sits under the line as drawn")
            assert.is_true(line.point[5] - 46 >= _G.MailworthySetupBind1.point[5] + 8, "a gap between them")
            assert.equal(addBefore - 20, _G.MailworthySetupAdd.point[5], "and what follows moves with it")
            rawset(line, "GetStringHeight", nil)
        end)

        -- Codex review, 2026-11-29.
        it("3 a binding made elsewhere is never removed here; one removed in Mail routing shows at once", function()
            ns.SetupUI.Frame():Hide()
            ns.Routes.Add(VELA, 165, { scope = "character", cap = 5000 })
            ns.SetupUI.Show()
            ns.SetupUI.SetStep("routing")
            assert.equal("Bound", _G.MailworthySetupBind1:GetText())
            _G.MailworthySetupBind1:Click()
            local route = ns.Routes.Get(ns.Routes.Key(165, VELA))
            assert.truthy(route, "its own cap and scope: Mail routing's to change, not one press here")
            assert.equal(5000, route.cap)
            assert.equal("character", route.scope)
            assert.truthy(ns.Widgets.TipText(_G.MailworthySetupBind1):find("Mail routing", 1, true))
            ns.Routes.Remove(ns.Routes.Key(165, VELA)) -- as Mail routing's Remove does
            assert.equal("Bind", _G.MailworthySetupBind1:GetText(), "removed elsewhere: this window follows")
            assert.is_false(lit("MailworthySetupBind1"))
            assert.truthy(ns.SetupUI.BindingsText(ns.Routes.Personal()):find("No bindings yet", 1, true))
        end)

        it("3 the guild's rules: off until switched on here", function()
            WowStub.state.guild = { clubId = 7, name = "Ashen Lanterns", members = {
                { name = "Guild Master", rank = 0, online = true }, { name = "Jold Ark", rank = 3, online = true } } }
            for _, m in ipairs(ns.Guild.Encode(WowStub.state.serverTime - 60, "Guild Master",
                { { profession = 202, to = "Jold Ark", cap = 500 } })) do
                ns.Fire("CHAT_MSG_ADDON", "Mailworthy", m, "GUILD", "Jold Ark")
            end
            ns.SetupUI.SetStep("routing")
            assert.is_true(_G.MailworthySetupGuild:IsShown())
            assert.is_false(ns.Guild.InUse(), "nothing goes to the guild until the player turns it on")
            _G.MailworthySetupGuild:Click()
            assert.is_true(ns.Guild.InUse())
            assert.is_true(lit("MailworthySetupGuild"))
            _G.MailworthySetupGuild:Click()
            assert.is_false(ns.Guild.InUse())
        end)

        -- operator, 2026-12-03: picks "Step 4, Controls" and "Open at a merchant: on / Open at the bank: on".
        it("4 Controls: the vendor window and the bank window open by themselves, on until switched off here", function()
            ns.SetupUI.SetStep("controls")
            local vendor, bank = _G.MailworthySetupVendor, _G.MailworthySetupBank
            assert.is_true(vendor:IsVisible() and bank:IsVisible())
            assert.equal("Open at a merchant: on", vendor:GetText())
            assert.equal("Open at the bank: on", bank:GetText())
            assert.is_nil(MailworthyDB.settings.vendorClosed, "nothing saved until a press: on by default")
            vendor:Click()
            assert.equal("Open at a merchant: off", vendor:GetText())
            assert.equal("Open at the bank: on", bank:GetText(), "each on its own")
            assert.is_true(MailworthyDB.settings.vendorClosed, "saved at once, for the account")
            assert.is_false(ns.Config.Opens("vendor"))
            assert.is_true(ns.Config.Opens("bank"))
            bank:Click()
            assert.equal("Open at the bank: off", bank:GetText())
            assert.is_false(ns.Config.Opens("bank"))
            vendor:Click()
            bank:Click()
            assert.is_true(ns.Config.Opens("vendor") and ns.Config.Opens("bank"))
            assert.equal("Open at a merchant: on", vendor:GetText())
            -- the explanation names the button that still opens it, and Triangle with a controller
            local tip = ns.Widgets.TipText(vendor)
            assert.truthy(tip:find('until you press "Mailworthy: sell V" under the merchant window.', 1, true), tip)
            assert.truthy(ns.SetupUI.OpensTip(ns.SetupUI.OPENS[2], true):find('"Mailworthy: bank" under the bank window or ', 1, true))
            assert.is_false(ns.Config.Opens("mail"), "only these two")
            assert.is_nil(ns.Config.SetOpens("mail", false))
        end)

        it("an older build's settings (neither key saved): both windows open by themselves", function()
            MailworthyDB.settings.vendorClosed, MailworthyDB.settings.bankClosed = nil, nil
            assert.is_true(ns.Config.Opens("vendor") and ns.Config.Opens("bank"))
        end)

        it("4 Controls: mouse or controller words, and where pins bank; then Done says what is set", function()
            ns.Config.SetBankAlt(PENNY)
            ns.SetupUI.SetStep("controls")
            assert.truthy(ns.SetupUI.ControlsText(false):find("Ctrl+Alt+click", 1, true))
            assert.is_nil(ns.SetupUI.ControlsText(true):find("click", 1, true), "the controller's words have no click")
            assert.truthy(ns.SetupUI.ControlsText(true):find("R3", 1, true))
            assert.equal(ns.SettingsUI.PinText(), _G.MailworthySetupPins:GetText())
            _G.MailworthySetupPins:Click()
            assert.equal(ns.Pins.HERE, ns.Pins.Mode())
            assert.equal("Finish", _G.MailworthySetupNext:GetText())
            _G.MailworthySetupNext:Click()
            assert.equal("done", ns.SetupUI.Step())
            assert.is_true(MailworthyDB.setupDone)
            local shown = ns.SetupUI.Summary() -- the page itself, not only the pure text
            assert.truthy(shown:find("Bank alt: |cffffffffPenny Ledgerwick|r", 1, true), shown)
            assert.truthy(shown:find("Tailoring |cffffffffhere|r, First Aid |cffffffffhere|r", 1, true), shown)
            assert.truthy(shown:find("Bindings: |cffffffff0|r", 1, true), shown)
            assert.truthy(shown:find("Pinned items: |cffffffffbanked here (BH)|r", 1, true), shown)
            local summary = ns.SetupUI.SummaryText({ bankAlt = PENNY, professions = ns.Config.ProfessionSwitches(), bindings = 1,
                guild = "off", pins = "banked here (BH)" })
            assert.truthy(summary:find("Bank alt: |cffffffffPenny Ledgerwick|r", 1, true), summary)
            assert.truthy(summary:find("Tailoring |cffffffffhere|r", 1, true), summary)
            assert.truthy(summary:find("guild rules |cffffffffoff|r", 1, true), summary)
            assert.equal("Close", _G.MailworthySetupNext:GetText())
            _G.MailworthySetupNext:Click()
            assert.is_false(ns.SetupUI.Frame():IsShown())
            ns.SetupUI.Show()
            assert.equal("alt", ns.SetupUI.Step(), "opened again after Done: from the top")
        end)

        it("the step buttons jump; it opens where it was left; the order is fixed", function()
            _G.MailworthySetupStep3:Click()
            assert.equal("routing", ns.SetupUI.Step())
            ns.SetupUI.Frame():Hide()
            ns.SetupUI.Show()
            assert.equal("routing", ns.SetupUI.Step(), "closed half way: nothing lost, same step")
            _G.MailworthySetupBack:Click()
            assert.equal("professions", ns.SetupUI.Step())
            assert.equal("alt", ns.SetupUI.NextStep("alt", -1))
            assert.equal("done", ns.SetupUI.NextStep("done", 1))
            assert.equal("controls", ns.SetupUI.NextStep("routing", 1))
        end)
    end)
end)
