-- The mailbox asks once about a barely trained profession (operator, 2026-12-23, pick "Ask once at the
-- mailbox": "First Aid is at 5. Leveling it here?" Here / Alt / Off, then never again; nothing changes until
-- answered). A player trained Cooking and First Aid only for quests, and everything they use was banked.
-- MailBanners.lua: UI.AskProfession, AskText, AnswerProfession. What it mails is in critical_path_spec.
local loadAddon = require("spec.support.load_addon")

describe("the mailbox asks about a barely trained profession", function()
    local ns, S
    local HERE, ALT, OFF = "MailworthyMailAskHere", "MailworthyMailAskAlt", "MailworthyMailAskOff"

    local function shown() return _G[HERE]:IsShown() and _G[ALT]:IsShown() and _G[OFF]:IsShown() end
    local function profession(name, skillLine, rank)
        S.professions[#S.professions + 1] = { index = #S.professions + 1, name = name, rank = rank, maxRank = 75,
            skillLine = skillLine }
    end
    local function question() return ns.MailWindow.AskText(ns.MailWindow.AskProfession(ns.MailWindow.Result())) end
    local function said() return table.concat(WowStub.printed, "\n") end

    before_each(function()
        ns = loadAddon()
        S = WowStub.state
        S.professions = {}
        ns.Fire("PLAYER_LOGIN")
        ns.Config.SetBankAlt("Roknua Themicrulah")
        WowStub.setBag(0, 1, WowStub.item(2589, "Linen Cloth", { count = 20, sell = 13, class = 7, subclass = 5 }))
        WowStub.setBag(0, 2, WowStub.item(2672, "Stringy Wolf Meat", { count = 5, sell = 4, class = 7, subclass = 8 }))
        MailFrame:Show()
        SendMailFrame:Show()
    end)
    after_each(function()
        for _, line in ipairs(ns.Log.Lines()) do assert.is_nil(line:find("error", 1, true), line) end
        assert.equal(0, WowStub.focusCalls)
    end)

    it("asks with the profession's own switch, Here lit; Off is saved, said and never asked again", function()
        profession("First Aid", 129, 5)
        _G.MailworthyMailButton:Click()
        assert.is_true(shown())
        assert.equal("First Aid is at 5. Leveling it here?", question())
        assert.is_true(ns.Widgets.IsToggled(_G[HERE]), "what it does now")
        assert.is_false(ns.Widgets.IsToggled(_G[OFF]))
        assert.is_nil(MailworthyCharDB.professionModes and MailworthyCharDB.professionModes[129], "asked: nothing saved")
        _G[OFF]:Click()
        assert.equal("off", MailworthyCharDB.professionModes[129])
        assert.truthy(said():find("First Aid: Off on this character. Settings changes it.", 1, true))
        assert.is_false(shown())
        for _, item in ipairs(ns.MailWindow.Result().keep) do
            assert.are_not.equal("First Aid", item.result.neededBy, "the list follows at once")
        end
        ns.Config.SetProfessionMode(129, "here", "spec")
        ns.MailWindow.Refresh()
        assert.is_false(shown(), "Here saved: an answer too")
    end)

    it("one at a time: the next profession once the first is answered; Here and Alt are answers", function()
        profession("First Aid", 129, 5)
        profession("Cooking", 185, 1)
        _G.MailworthyMailButton:Click()
        assert.equal("First Aid is at 5. Leveling it here?", question())
        _G[HERE]:Click()
        assert.equal("here", ns.Config.ProfessionMode(129))
        assert.equal("Cooking is at 1. Leveling it here?", question())
        assert.is_true(shown())
        _G[ALT]:Click()
        assert.equal("alt", ns.Config.ProfessionMode(185))
        assert.is_false(shown())
    end)

    it("only at skill 25 or below, only while it keeps something in the bags, and not with its switch off", function()
        profession("First Aid", 129, 26)
        _G.MailworthyMailButton:Click()
        assert.is_false(shown(), "26: being leveled")
        S.professions[1].rank = 25
        ns.MailWindow.Refresh()
        assert.is_true(shown(), "25")
        ns.HandleSlash("feature askProfession off")
        ns.MailWindow.Refresh()
        assert.is_false(shown())
        ns.HandleSlash("feature askProfession on")
        WowStub.setBag(0, 1, nil)
        ns.Fire("BAG_UPDATE_DELAYED")
        assert.is_false(shown(), "nothing of First Aid's in the bags")
    end)

    it("one the row's flip, Settings or Quick setup already answered isn't asked about", function()
        profession("First Aid", 129, 5)
        ns.Config.SetProfessionMode(129, "alt", "spec")
        _G.MailworthyMailButton:Click()
        assert.is_false(shown())
    end)

    it("two that use the same cloth are both asked about (Codex review)", function()
        profession("Tailoring", 197, 5)
        profession("First Aid", 129, 5)
        WowStub.setBag(0, 2, nil)
        _G.MailworthyMailButton:Click()
        local first = question()
        _G[HERE]:Click()
        assert.is_true(shown(), "the other one keeps the linen too")
        assert.are_not.equal(first, question())
        _G[OFF]:Click()
        assert.is_false(shown())
    end)

    it("a profession unlearned since the question was drawn: the press saves nothing (Codex review)", function()
        profession("First Aid", 129, 5)
        _G.MailworthyMailButton:Click()
        assert.is_true(shown())
        S.professions = {}
        _G[OFF]:Click()
        assert.is_nil(MailworthyCharDB.professionModes and MailworthyCharDB.professionModes[129])
        assert.is_false(shown())
    end)

    it("Alt's tooltip says so when there is no bank alt, or this is it (Codex review)", function()
        profession("First Aid", 129, 5)
        local p = ns.Config.ProfessionSwitches()[1]
        assert.is_nil(ns.SettingsUI.ProfessionTip(p, "alt"):find("they stay", 1, true))
        ns.Config.ClearBankAlt()
        assert.truthy(ns.SettingsUI.ProfessionTip(p, "alt"):find("no bank alt yet, so they stay", 1, true))
        ns.Config.SetBankAltHere()
        assert.truthy(ns.SettingsUI.ProfessionTip(p, "alt"):find("This is your bank alt, so they stay here", 1, true))
    end)

    it("goes while a send runs, and answers nothing then", function()
        profession("First Aid", 129, 5)
        _G.MailworthyMailButton:Click()
        local busy = ns.Mailer.Busy
        ns.Mailer.Busy = function() return true end
        _G[OFF]:Click()
        ns.MailWindow.Refresh(true)
        local during = shown()
        ns.Mailer.Busy = busy
        assert.is_false(during)
        assert.equal("here", ns.Config.ProfessionMode(129))
    end)
end)
