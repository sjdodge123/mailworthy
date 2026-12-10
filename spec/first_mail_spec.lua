-- FirstMail.lua (operator, 2026-12-01): the list of players Mailworthy has mailed, and its note in the
-- first mail to each one who isn't one of this account's characters.
local loadAddon = require("spec.support.load_addon")

local BANK_ALT = "Roknua Themicrulah"
local BOB = "Bob Surname"

describe("first mail note", function()
    local ns, F

    before_each(function()
        ns = loadAddon()
        ns.Fire("PLAYER_LOGIN")
        ns.Config.SetBankAlt(BANK_ALT)
        F = ns.FirstMail
    end)

    it("a player never mailed gets the note, once they're on the list none", function()
        assert.equal(F.NOTE, F.Body(BOB))
        assert.truthy(F.NOTE:find("Mailworthy", 1, true))
        assert.truthy(F.NOTE:find("CurseForge", 1, true))
        assert.is_true(F.Remember(BOB, 100))
        assert.is_false(F.Remember(BOB, 200), "already on the list")
        assert.equal("", F.Body(BOB))
        assert.equal(1, F.Count())
        local _, entry = next(MailworthyDB.firstMail)
        assert.same({ name = BOB, realm = (ns.Characters.Realm()), at = 100 }, entry)
    end)

    it("one player however the name is written: case, spaces, a realm suffix", function()
        F.Remember("bob  surname-Classic Beta PvP")
        assert.is_true(F.Known(BOB))
        assert.equal("", F.Body("BOB SURNAME"))
    end)

    it("the bank alt and this account's characters never get the note and are never listed", function()
        local _, realm, faction = ns.Characters.Current()
        MailworthyDB.characters[ns.Characters.Key("Alty Alterson", realm, faction)] =
            { name = "Alty Alterson", realm = realm, faction = faction }
        for _, own in ipairs({ BANK_ALT, "Alty Alterson" }) do
            assert.equal("", F.Body(own), own)
            assert.is_false(F.Remember(own), own)
        end
        assert.equal(0, F.Count())
    end)

    it("kept per realm: a namesake on another realm is someone else", function()
        assert.equal("Classic Beta PvP|bob surname", F.Key(BOB, "Classic Beta PvP"))
        assert.are_not.equal(F.Key(BOB, "Classic Beta PvP"), F.Key(BOB, "Other Realm"))
        assert.is_nil(F.Key(nil, "Classic Beta PvP"))
        assert.equal("", F.Body(nil))
    end)

    it("switched off (/mw feature firstMailNote off): no note, the list still kept", function()
        MailworthyDB.features.firstMailNote = false
        assert.equal("", F.Body(BOB))
        assert.is_true(F.Remember(BOB))
    end)

    it("a mail the player sends by hand is not counted", function()
        SendMail(BOB, "for you", "")
        ns.Fire("MAIL_SEND_SUCCESS")
        assert.is_false(F.Known(BOB))
        assert.equal(F.NOTE, F.Body(BOB))
    end)

    it("an error in the note never stops the mail: it goes with no text", function()
        WowStub.expectErrors = true
        WowStub.setBag(0, 1, WowStub.item(3001, "Ore 1", { count = 5, sell = 5 }))
        _G.Auctionator = { API = { v1 = {
            GetAuctionPriceByItemLink = function() return 500 end,
            GetAuctionAgeByItemLink = function() return 0 end,
        } } }
        MailFrame:Show()
        SendMailFrame:Show()
        local body = F.Body
        F.Body = function() error("boom") end
        assert.is_true(ns.Mailer.Start(ns.Bags.Evaluate().mail, BANK_ALT))
        WowStub.runTimers()
        F.Body = body
        _G.Auctionator = nil
        assert.equal(1, #WowStub.state.sent)
        assert.equal("", WowStub.state.sent[1].body)
        ns.Fire("MAIL_SEND_SUCCESS")
        WowStub.runTimers()
        assert.is_false(ns.Mailer.Busy())
    end)

    it("/mw report says whether it is on and how many players are listed", function()
        F.Remember(BOB)
        assert.truthy(ns.Report.Build():find("\nfirst mail note: on; players mailed (every realm): 1\n", 1, true))
    end)
end)
