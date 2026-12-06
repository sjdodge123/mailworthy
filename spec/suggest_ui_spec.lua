-- Bindings for your alts' professions, suggested at login (operator, 2026-12-06: "For every alt i have when
-- i log in, i want to suggest mailworthy bindings next login"; media/alt-bindings-prototype.html, picks 1A
-- window and chat line, 2A the controller waits for the mailbox, 3A nothing bound without a press, 4A all
-- eight professions, 5A once per alt and profession, 6A "Suggested bindings"): who is listed
-- (Routes.AltCrafters), the login check and its chat line (Suggest.lua), the window (SuggestUI.lua), Mail
-- routing's Suggested (N)... button and Quick setup's rows.
local loadAddon = require("spec.support.load_addon")

describe("suggested bindings for your alts", function()
    local ns
    local SADIE, BRANN, WREN, VELA = "Sadie Ember", "Brann Holt", "Wren Tallow", "Vela Marsh"
    local ENCH, TAIL, BS, ENG, COOK, FIRST_AID, ALCH = 333, 197, 164, 202, 185, 129, 171
    local NAMES = { [ENCH] = "Enchanting", [TAIL] = "Tailoring", [BS] = "Blacksmithing", [ENG] = "Engineering",
        [COOK] = "Cooking", [FIRST_AID] = "First Aid", [ALCH] = "Alchemy", [182] = "Herbalism" }
    local function prof(id, rank) return { name = NAMES[id], skillLine = id, rank = rank, maxRank = 300 } end
    local function character(name, professions)
        MailworthyDB.characters[ns.Characters.Key(name, "Classic Beta PvP", "Alliance")] = {
            name = name, realm = "Classic Beta PvP", faction = "Alliance", class = "MAGE", level = 30,
            professions = professions,
        }
    end
    -- The sheet's account: this character mines; Vela is the bank alt.
    local function account()
        character(SADIE, { prof(ENCH, 140), prof(TAIL, 150) })
        character(BRANN, { prof(BS, 95), prof(ENG, 60) })
        character(WREN, { prof(TAIL, 40), prof(182, 50), prof(COOK, 30) })
        character(VELA, { prof(ALCH, 210), prof(COOK, 80) })
        ns.Config.SetBankAlt(VELA)
    end
    local function rows(list)
        local out = {}
        for _, s in ipairs(list) do
            out[#out + 1] = s.name:match("^%S+") .. " " .. s.professionName .. (s.bound and " (bound)" or "")
                .. (s.declined and " (declined)" or "")
        end
        return out
    end
    local function crafters() return rows(ns.Routes.AltCrafters(ns.Config.BankAlt())) end
    local function login() WowStub.runTimers(ns.Suggest.LOGIN_DELAY) end
    local function frame() return ns.SuggestUI.Frame() end
    local function said(text)
        local n = 0
        for _, line in ipairs(WowStub.printed) do
            if line:find(text, 1, true) then n = n + 1 end
        end
        return n
    end
    local function bindingTo(name)
        local out = {}
        for _, r in ipairs(ns.Routes.Personal()) do
            if r.to == name then out[#out + 1] = NAMES[r.profession] end
        end
        table.sort(out)
        return out
    end

    before_each(function()
        ns = loadAddon()
        ns.Fire("PLAYER_LOGIN")
    end)
    after_each(function()
        MailFrame:Hide()
        SendMailFrame:Hide()
        for _, line in ipairs(ns.Log.Lines()) do assert.is_nil(line:find("error", 1, true), line) end
        assert.equal(0, WowStub.focusCalls, "SetFocus was called")
    end)

    describe("who is listed (Routes.AltCrafters)", function()
        it("every crafting profession of every other character here, by name; never a gathering one or the bank alt", function()
            account()
            assert.same({ "Brann Blacksmithing", "Brann Engineering", "Sadie Enchanting", "Sadie Tailoring",
                "Wren Cooking", "Wren Tailoring" }, crafters())
            local sadie = ns.Routes.AltCrafters(VELA)[3]
            assert.equal(140, sadie.skill, "the skill saved at her last login")
            assert.equal(ns.Routes.Key(ENCH, SADIE), sadie.key)
        end)

        it("pick 4A: First Aid is suggested too", function()
            character(SADIE, { prof(FIRST_AID, 120) })
            assert.same({ "Sadie First Aid" }, crafters())
        end)

        it("never a profession this character has itself, a pair declined, or another realm's or faction's character", function()
            account()
            WowStub.state.professions = { { index = 1, name = "Tailoring", rank = 20, maxRank = 75, skillLine = TAIL } }
            assert.same({ "Brann Blacksmithing", "Brann Engineering", "Sadie Enchanting", "Wren Cooking" }, crafters(),
                "a tailor keeps its cloth: me first")
            WowStub.state.professions = {}
            ns.Routes.DismissOffer(BRANN, ENG)
            MailworthyDB.characters[ns.Characters.Key("Far Away", "Other Realm", "Alliance")] = { name = "Far Away",
                realm = "Other Realm", faction = "Alliance", professions = { prof(ALCH, 10) } }
            MailworthyDB.characters[ns.Characters.Key("Red Side", "Classic Beta PvP", "Horde")] = { name = "Red Side",
                realm = "Classic Beta PvP", faction = "Horde", professions = { prof(ALCH, 10) } }
            assert.same({ "Brann Blacksmithing", "Sadie Enchanting", "Sadie Tailoring", "Wren Cooking", "Wren Tailoring" },
                crafters())
            ns.Routes.RestoreOffer(BRANN, ENG)
            assert.equal("Brann Engineering", crafters()[2], "taken back")
        end)

        it("a profession one of the player's bindings names: only that very binding's row, marked bound", function()
            account()
            ns.Routes.Add(SADIE, TAIL)
            assert.same({ "Brann Blacksmithing", "Brann Engineering", "Sadie Enchanting", "Sadie Tailoring (bound)",
                "Wren Cooking" }, crafters(), "Wren's Tailoring drops off")
            ns.Routes.Add("Bob Surname", BS)
            assert.same({ "Brann Engineering", "Sadie Enchanting", "Sadie Tailoring (bound)", "Wren Cooking" }, crafters(),
                "Blacksmithing goes to a friend already")
            ns.Config.SetBankAlt(SADIE)
            assert.same({ "Brann Engineering", "Sadie Tailoring (bound)", "Vela Alchemy", "Vela Cooking", "Wren Cooking" },
                crafters(), "the bank alt isn't suggested (Sadie's Enchanting), but a binding to it still shows as bound")
        end)

        it("damaged records list nothing and raise no error", function()
            character(SADIE, "none")
            character(BRANN, { "Blacksmithing", { skillLine = "x" }, { skillLine = 99999 } })
            assert.same({}, crafters())
        end)

        -- Codex review, 2026-12-06: Routes.Skill read the raw list again and errored on the number, and the
        -- error took every character's suggestions with it.
        it("one damaged entry in a professions list costs that entry only", function()
            character(SADIE, { 42, prof(ENCH, 140) })
            character(BRANN, { prof(BS, 95) })
            assert.same({ "Brann Blacksmithing", "Sadie Enchanting" }, crafters())
            assert.same({ "Brann Blacksmithing", "Sadie Enchanting" }, rows(ns.Suggest.Alts()))
            ns.Routes.Add(SADIE, ENCH)
            assert.equal(140, ns.Routes.Active()[1].skill, "and a binding to her still reads her skill")
        end)

        it("Bind all's choice (BestCrafters): one per profession, the higher skill; a known skill before an unknown", function()
            local list = {
                { name = "A", profession = TAIL, skill = 40 }, { name = "B", profession = TAIL, skill = 150 },
                { name = "C", profession = TAIL }, { name = "D", profession = ENCH }, { name = "E", profession = ENCH },
                { name = "F", profession = BS, skill = 300, bound = true }, { name = "G", profession = BS, skill = 1 },
            }
            local out = {}
            for _, s in ipairs(ns.Routes.BestCrafters(list)) do out[#out + 1] = s.name end
            assert.same({ "B", "D", "G" }, out)
            assert.same({}, ns.Routes.BestCrafters(nil))
        end)
    end)

    describe("at login (Suggest.LoginCheck)", function()
        it("a few seconds in: one chat line and the window, rows tagged new; nothing is bound", function()
            account()
            assert.is_false(frame():IsShown(), "not before the delay")
            WowStub.runTimers(1)
            assert.is_false(frame():IsShown())
            login()
            assert.is_true(frame():IsShown())
            assert.equal("Suggested bindings", ns.SuggestUI.TITLE)
            assert.equal(1, said("Brann Holt (Blacksmithing, Engineering), Sadie Ember (Enchanting, Tailoring) and "
                .. "Wren Tallow (Cooking, Tailoring) could take your materials."))
            assert.equal(1, said("Bind them in the Suggested bindings window"))
            assert.same({ "Brann Blacksmithing", "Brann Engineering", "Sadie Enchanting", "Sadie Tailoring", "Wren Cooking",
                "Wren Tailoring" }, rows(ns.SuggestUI.List()))
            assert.truthy(ns.SuggestUI.RowLine(1):find("Brann Holt", 1, true))
            assert.truthy(ns.SuggestUI.RowLine(1):find("(skill 95)", 1, true))
            assert.truthy(ns.SuggestUI.RowLine(1):find("new", 1, true))
            assert.equal(0, #ns.Routes.Personal(), "pick 3A: suggested, never bound without a press")
            assert.equal("Not now", _G.MailworthySuggestDone:GetText())
            assert.is_true(_G.MailworthySuggestPage:IsShown(), "six rows: a second page")
        end)

        it("pick 5A: once per alt and profession; a new alt or a newly learned profession opens it again", function()
            account()
            login()
            _G.MailworthySuggestDone:Click()
            assert.is_false(frame():IsShown(), "Not now")
            ns.Fire("PLAYER_LOGIN")
            login()
            assert.is_false(frame():IsShown(), "all of them were shown: nothing opens")
            assert.equal(1, said("could take your materials"), "and nothing is said")
            character(SADIE, { prof(ENCH, 140), prof(TAIL, 150), prof(ALCH, 1) })
            ns.Fire("PLAYER_LOGIN")
            login()
            assert.is_true(frame():IsShown(), "Sadie learned Alchemy")
            assert.equal(1, said("Sadie Ember (Alchemy) could take your materials."))
            local line
            for i = 1, 5 do
                local l = ns.SuggestUI.RowLine(i)
                if l and l:find("Alchemy", 1, true) then line = l end
            end
            assert.truthy(line and line:find("new", 1, true), "the new row is tagged")
            assert.is_nil(ns.SuggestUI.RowLine(1):find("new", 1, true), "the others were seen")
        end)

        it("nothing to suggest, everything bound, or looked at in the mailbox block: no window, no line", function()
            login()
            assert.is_false(frame():IsShown(), "no other character")
            character(SADIE, { prof(ENCH, 140) })
            ns.Routes.Add(SADIE, ENCH)
            ns.Fire("PLAYER_LOGIN")
            login()
            assert.is_false(frame():IsShown(), "bound already")
            ns.Routes.Remove(ns.Routes.Key(ENCH, SADIE))
            ns.Suggest.MarkSeen({ { name = SADIE, profession = ENCH } })
            ns.Fire("PLAYER_LOGIN")
            login()
            assert.is_false(frame():IsShown(), "seen at the mailbox: the same store")
            assert.equal(0, said("could take your materials"))
        end)

        it("off with Settings > Suggestions or /mw feature altBindings: no line, no window, no button", function()
            account()
            ns.Config.Set("hideSuggestions", true)
            login()
            assert.is_false(frame():IsShown())
            ns.Config.Set("hideSuggestions", false)
            MailworthyDB.features.altBindings = false -- /mw feature altBindings off
            ns.Fire("PLAYER_LOGIN")
            login()
            assert.is_false(frame():IsShown())
            assert.equal(0, said("could take your materials"))
            ns.RoutesUI.Show()
            assert.is_false(_G.MailworthyFriendsSuggested:IsShown())
            MailworthyDB.features.altBindings = nil
            ns.RoutesUI.Refresh()
            assert.is_true(_G.MailworthyFriendsSuggested:IsShown())
        end)

        it("in combat at login: the line is said, the window waits for the end of the fight", function()
            account()
            WowStub.state.inCombat = true
            login()
            assert.is_false(frame():IsShown())
            assert.equal("combat", ns.Suggest.Waiting())
            assert.equal(1, said("could take your materials"))
            WowStub.state.inCombat = false
            ns.Fire("PLAYER_REGEN_ENABLED")
            assert.is_true(frame():IsShown())
            assert.equal(1, said("could take your materials"), "said once a session")
            assert.is_nil(ns.Suggest.Waiting())
        end)

        it("pick 2A, the controller UI on: only the line at login; the window opens with the Mailworthy window", function()
            account()
            WowStub.state.gamepadUI = true
            login()
            assert.is_false(frame():IsShown(), "a window of ours would take the D-pad in the open world")
            assert.equal("mailbox", ns.Suggest.Waiting())
            assert.equal(1, said("The Suggested bindings window opens at your next mailbox"))
            MailFrame:Show()
            SendMailFrame:Show()
            ns.MailWindow.Show("send")
            assert.is_true(frame():IsShown())
            assert.equal(frame(), ns.Nav.Root(), "the controller is in it; Circle goes back to the mail window")
            assert.truthy(ns.SuggestUI.RowLine(1):find("new", 1, true))
            frame():Hide()
            ns.MailWindow.Frame():Hide()
            ns.MailWindow.Show("send")
            assert.is_false(frame():IsShown(), "once")
        end)

        -- Codex review, 2026-12-06.
        it("the controller: the window that opened beside the Mailworthy window goes with the mailbox", function()
            account()
            WowStub.state.gamepadUI = true
            login()
            MailFrame:Show()
            SendMailFrame:Show()
            ns.MailWindow.Show("send")
            assert.is_true(frame():IsShown())
            assert.equal("mailbox", ns.SuggestUI.OpenedBy())
            ns.Fire("MAIL_CLOSED")
            assert.is_false(frame():IsShown(), "left open it would keep the D-pad in the open world")
            assert.is_nil(ns.PadKey.Wanted(), "the controller is the game's again")
            -- Folded at the mailbox: its bar goes too.
            ns.Fire("PLAYER_LOGIN")
            character("Edda Moss", { prof(ALCH, 20) })
            login()
            ns.MailWindow.Frame():Hide()
            ns.MailWindow.Show("send")
            assert.is_true(frame():IsShown(), "a new alt: once more")
            ns.Widgets.Fold(frame(), "spec")
            ns.Fire("MAIL_CLOSED")
            assert.is_false(ns.Widgets.Folded(frame()))
            assert.is_false(ns.Widgets.FoldBar(frame()):IsShown())
        end)

        it("the mouse: the window that opened at login stays through a mailbox visit", function()
            account()
            login()
            assert.equal("login", ns.SuggestUI.OpenedBy())
            ns.Fire("MAIL_SHOW")
            ns.Fire("MAIL_CLOSED")
            assert.is_true(frame():IsShown(), "like Settings and Mail routing")
        end)

        -- Codex review, 2026-12-06: it opened in a fight (where the controller can't drive it) and its rows
        -- counted as looked at.
        it("the controller, in combat at the mailbox: it waits for the next time the Mailworthy window opens", function()
            account()
            WowStub.state.gamepadUI = true
            login()
            WowStub.state.inCombat = true
            MailFrame:Show()
            SendMailFrame:Show()
            ns.MailWindow.Show("send")
            assert.is_false(frame():IsShown())
            assert.equal("mailbox", ns.Suggest.Waiting())
            assert.equal(6, #ns.Suggest.Fresh(ns.Suggest.Alts()), "nothing was marked seen")
            WowStub.state.inCombat = false
            ns.MailWindow.Frame():Hide()
            ns.MailWindow.Show("send")
            assert.is_true(frame():IsShown())
            assert.truthy(ns.SuggestUI.RowLine(1):find("new", 1, true))
        end)

        it("the controller: bound or declined before the mailbox, or mid-send: it doesn't open there", function()
            character(SADIE, { prof(ENCH, 140) })
            WowStub.state.gamepadUI = true
            login()
            ns.Routes.Add(SADIE, ENCH)
            MailFrame:Show()
            SendMailFrame:Show()
            ns.MailWindow.Show("send")
            assert.is_false(frame():IsShown(), "nothing left to suggest")
        end)

        it("LoginText (pure): the first three characters, then how many more", function()
            local fresh = {}
            for i, name in ipairs({ "A", "B", "C", "D", "E" }) do fresh[i] = { name = name, profession = ENCH } end
            fresh[#fresh + 1] = { name = "A", profession = TAIL }
            assert.equal("A (Enchanting, Tailoring), B (Enchanting), C (Enchanting) and 2 more could take your materials. "
                .. "Bind them in the Suggested bindings window, or later under Mail routing... > Suggested.",
                ns.Suggest.LoginText(fresh, false))
        end)
    end)

    describe("the window", function()
        before_each(function()
            account()
            login()
        end)

        it("Bind makes the ordinary binding for all characters and turns to a lit Bound; pressed again takes it back", function()
            assert.equal("Bind", _G.MailworthySuggestBind1:GetText())
            assert.truthy(ns.Widgets.TipText(_G.MailworthySuggestBind1):find(
                "Mail your Blacksmithing materials to Brann Holt from all your characters", 1, true))
            _G.MailworthySuggestBind1:Click()
            local route = ns.Routes.Get(ns.Routes.Key(BS, BRANN))
            assert.truthy(route, "as Mail routing would")
            assert.equal("account", route.scope)
            assert.equal(ns.Routes.DEFAULT_CAP, route.cap)
            assert.equal("Bound", _G.MailworthySuggestBind1:GetText())
            assert.is_true(ns.Widgets.IsToggled(_G.MailworthySuggestBind1))
            assert.is_false(_G.MailworthySuggestNot1:IsShown(), "nothing to decline on a bound row")
            assert.truthy(ns.SuggestUI.Hint():find("Bound: Blacksmithing to Brann Holt", 1, true))
            assert.truthy(ns.Widgets.TipText(_G.MailworthySuggestBind1):find("Press to take it back", 1, true))
            _G.MailworthySuggestBind1:Click()
            assert.is_nil(ns.Routes.Get(ns.Routes.Key(BS, BRANN)))
            assert.equal("Bind", _G.MailworthySuggestBind1:GetText())
            assert.is_true(_G.MailworthySuggestNot1:IsShown())
        end)

        -- Codex review, 2026-12-06: bound here, removed in Mail routing and made again there with its own cap
        -- and scope, the window still offered "Bound" and removed the replacement.
        it("Bound takes back only the binding this window made: not one made again or changed elsewhere", function()
            local key = ns.Routes.Key(BS, BRANN)
            _G.MailworthySuggestBind1:Click()
            ns.Routes.Remove(key) -- Mail routing's Remove
            ns.Routes.Add(BRANN, BS, { scope = "character", cap = 5000 })
            assert.equal("Brann Engineering", rows(ns.SuggestUI.List())[1], "bound elsewhere: no row here")
            assert.equal(5000, ns.Routes.Get(key).cap)
            ns.Routes.Remove(key)
            -- Folded while it happens: nothing redraws, the memory is still checked.
            _G.MailworthySuggestBind1:Click()
            assert.equal("Bound", _G.MailworthySuggestBind1:GetText())
            ns.Widgets.Fold(frame(), "spec")
            ns.Routes.StepCap(key, 1) -- its cap changed in Mail routing: that window's binding now
            ns.SuggestUI.Show()
            assert.equal("Brann Engineering", rows(ns.SuggestUI.List())[1])
            assert.truthy(ns.Routes.Get(key), "still bound")
        end)

        -- Codex review, 2026-12-06: "Not for" in the mailbox block fires no scan signal, so the row stayed here
        -- and its Bind saved the pair just declined.
        it("a pair declined elsewhere while it is open: Bind on the stale row binds nothing, and the row goes", function()
            assert.truthy(ns.SuggestUI.RowLine(1):find("Blacksmithing", 1, true))
            ns.Routes.DismissOffer(BRANN, BS) -- as the mailbox block's Not for does
            _G.MailworthySuggestBind1:Click()
            assert.is_nil(ns.Routes.Get(ns.Routes.Key(BS, BRANN)))
            assert.equal("Brann Engineering", rows(ns.SuggestUI.List())[1])
            -- And one bound elsewhere under a stale Not for: nothing is dismissed.
            ns.Routes.Add(BRANN, ENG, { scope = "character" })
            assert.is_false(ns.Routes.OfferDismissed(BRANN, ENG))
        end)

        it("the mailbox block's Not for takes the row off this window at once", function()
            local link = WowStub.link(2589, "Linen Cloth")
            _G.Auctionator = { API = { v1 = {
                GetAuctionPriceByItemLink = function(_, l) return l == link and 40 or nil end,
                GetAuctionAgeByItemLink = function() return 0 end,
            } } }
            finally(function() _G.Auctionator = nil end)
            WowStub.setBag(0, 1, WowStub.item(2589, "Linen Cloth", { count = 20, sell = 10, class = 7, subclass = 5 }))
            ns.Routes.DismissOffer(SADIE, TAIL) -- one tailor left to offer: Wren, who still uses linen at 40
            MailFrame:Show()
            SendMailFrame:Show()
            ns.MailWindow.Show("send")
            local offer = ns.MailWindow.Offer()
            assert.truthy(offer, "the cloth would go to this account's tailor")
            assert.equal(WREN, offer.name)
            ns.SuggestUI.Refresh()
            assert.same({ "Brann Blacksmithing", "Brann Engineering", "Sadie Enchanting", "Wren Cooking", "Wren Tailoring" },
                rows(ns.SuggestUI.List()))
            _G.MailworthyMailOfferNot:Click()
            assert.same({ "Brann Blacksmithing", "Brann Engineering", "Sadie Enchanting", "Wren Cooking" },
                rows(ns.SuggestUI.List()))
        end)

        -- Codex review, 2026-12-06: a fold hides the window, so opening it again started it afresh.
        it("folded and opened again from Mail routing: as it was, the bound and the declined row still to take back", function()
            _G.MailworthySuggestNot1:Click()
            _G.MailworthySuggestBind3:Click()
            _G.MailworthySuggestPage:Click()
            ns.Widgets.Fold(frame(), "spec")
            ns.RoutesUI.Show()
            _G.MailworthyFriendsSuggested:Click()
            assert.is_true(frame():IsShown())
            assert.is_false(ns.Widgets.Folded(frame()))
            assert.same({ "Brann Blacksmithing (declined)", "Brann Engineering", "Sadie Enchanting (bound)", "Sadie Tailoring",
                "Wren Cooking", "Wren Tailoring" }, rows(ns.SuggestUI.List()))
            assert.equal("2/2  >", _G.MailworthySuggestPage:GetText(), "on the page it was on")
            _G.MailworthySuggestPage:Click()
            _G.MailworthySuggestBind3:Click()
            assert.is_nil(ns.Routes.Get(ns.Routes.Key(ENCH, SADIE)), "still this window's to take back")
            frame():Hide()
            ns.SuggestUI.Show()
            assert.equal("Brann Engineering", rows(ns.SuggestUI.List())[1], "closed and opened: afresh")
        end)

        it("an Enchanting binding made here starts with its Gear switch on, like any new one", function()
            _G.MailworthySuggestBind3:Click()
            local route = ns.Routes.Get(ns.Routes.Key(ENCH, SADIE))
            assert.equal(ns.Routes.GEAR_DE, route.gear)
        end)

        it("a binding made elsewhere while it is open leaves the list; it is never removed from here", function()
            ns.Routes.Add(BRANN, BS, { scope = "character", cap = 5000 })
            assert.same({ "Brann Engineering", "Sadie Enchanting", "Sadie Tailoring", "Wren Cooking", "Wren Tailoring" },
                rows(ns.SuggestUI.List()), "the window follows (Bags.OnInputsChanged)")
            assert.equal(5000, ns.Routes.Get(ns.Routes.Key(BS, BRANN)).cap)
        end)

        it("two alts with one profession: binding one drops the other's row; taken back, it returns", function()
            _G.MailworthySuggestBind4:Click()
            assert.same({ "Brann Blacksmithing", "Brann Engineering", "Sadie Enchanting", "Sadie Tailoring (bound)",
                "Wren Cooking" }, rows(ns.SuggestUI.List()))
            _G.MailworthySuggestBind4:Click()
            assert.equal(6, #ns.SuggestUI.List())
        end)

        it("Not for <name>: never suggested again, here, at the next login or at the mailbox; a second press takes it back", function()
            assert.equal("Not for Brann", _G.MailworthySuggestNot1:GetText())
            _G.MailworthySuggestNot1:Click()
            assert.is_true(ns.Routes.OfferDismissed(BRANN, BS))
            assert.equal("Brann Blacksmithing (declined)", rows(ns.SuggestUI.List())[1], "the row stays, to undo a wrong press")
            assert.is_true(ns.Widgets.IsToggled(_G.MailworthySuggestNot1))
            assert.is_false(_G.MailworthySuggestBind1:IsShown(), "no Bind on a declined row")
            assert.same({}, bindingTo(BRANN))
            _G.MailworthySuggestNot1:Click()
            assert.is_false(ns.Routes.OfferDismissed(BRANN, BS), "taken back")
            assert.is_true(_G.MailworthySuggestBind1:IsShown())
            _G.MailworthySuggestNot1:Click()
            _G.MailworthySuggestDone:Click()
            ns.SuggestUI.Show()
            assert.equal("Brann Engineering", rows(ns.SuggestUI.List())[1], "opened again: the declined row is gone")
        end)

        it("Bind all: every open row, the higher skill for a shared profession, declined rows left alone", function()
            _G.MailworthySuggestNot2:Click() -- not Engineering for Brann
            assert.equal("Bind all (4)", _G.MailworthySuggestAll:GetText())
            _G.MailworthySuggestAll:Click()
            assert.same({ "Blacksmithing" }, bindingTo(BRANN))
            assert.same({ "Enchanting", "Tailoring" }, bindingTo(SADIE), "Tailoring to the tailor at 150, not the one at 40")
            assert.same({ "Cooking" }, bindingTo(WREN))
            assert.same({}, bindingTo(VELA), "never the bank alt")
            assert.is_false(_G.MailworthySuggestAll:IsShown(), "nothing left")
            assert.equal("Done", _G.MailworthySuggestDone:GetText())
            assert.truthy(ns.SuggestUI.Hint():find("Bound 4", 1, true))
        end)

        it("Bind all stops at the bindings limit and says why", function()
            for i = 1, ns.Routes.MAX - 1 do ns.Routes.Add("Friend " .. string.char(64 + i), "MAGE") end
            _G.MailworthySuggestAll:Click()
            assert.equal(ns.Routes.MAX, #ns.Routes.Personal(), "one more fitted, then the list was full")
            assert.truthy(ns.SuggestUI.Hint():find("too many bindings", 1, true))
        end)

        it("while a mail run is going no press changes a binding or a dismissal", function()
            local busy = ns.Mailer.Busy
            ns.Mailer.Busy = function() return true end
            _G.MailworthySuggestBind1:Click()
            _G.MailworthySuggestNot1:Click()
            _G.MailworthySuggestAll:Click()
            ns.Mailer.Busy = busy
            assert.equal(0, #ns.Routes.Personal())
            assert.is_false(ns.Routes.OfferDismissed(BRANN, BS))
            assert.equal("Sending: bindings can't change until it's done.", ns.SuggestUI.Hint())
        end)

        it("folds like the other windows; its bar says how many are left", function()
            assert.is_true(ns.Widgets.Fold(frame(), "spec"))
            assert.same({ "Suggested bindings", "· 6 to bind" }, { ns.Widgets.FoldText(frame()) })
            ns.Widgets.Unfold(frame(), "spec")
            assert.is_true(frame():IsShown())
        end)

        -- Codex review, 2026-12-06: the line had a fixed 290 px, less when "Not for <name>" grew, with nothing
        -- carrying the cut part; and the spec for it asserted nothing where the stub can't measure.
        it("a line that doesn't fit: the window gets wider, Bind sits left of a grown Not for, the tooltips carry all of it", function()
            local W = ns.Widgets
            local labelWidth, widthOf = W.LabelWidth, W.WidthOf
            finally(function() W.LabelWidth, W.WidthOf = labelWidth, widthOf end)
            local function point(widget) local _, _, _, x = widget:GetPoint() return x end
            local function width(widget) return rawget(widget, "w") end -- as last set (the stub measures nothing)
            assert.equal(540, width(frame()))
            assert.equal(-24, point(_G.MailworthySuggestNot1))
            assert.equal(-(24 + 110 + 6), point(_G.MailworthySuggestBind1), "left of Not for, 6 apart")
            -- A wide font: the line needs 400 px, and "Not for Brann" grew to 200.
            W.LabelWidth = function(fs) return fs == ns.SuggestUI.RowLabel(1) and 400 or labelWidth(fs) end
            W.WidthOf = function(b, default) return b == _G.MailworthySuggestNot1 and 200 or widthOf(b, default) end
            ns.SuggestUI.Refresh()
            assert.equal(-(24 + 200 + 6), point(_G.MailworthySuggestBind1), "placed from the width Not for took")
            local need = 28 + 400 + 24 + 200 + 6 + 72 + 6 + 4
            assert.equal(need, width(frame()), "wider, by what the line needs")
            assert.equal(400, width(ns.SuggestUI.RowLabel(1)), "the whole line")
            -- Past the widest the window gets, it is cut on one line; both buttons' tooltips say all of it.
            W.LabelWidth = function(fs) return fs == ns.SuggestUI.RowLabel(1) and 2000 or labelWidth(fs) end
            ns.SuggestUI.Refresh()
            assert.equal(820, width(frame()))
            assert.equal("Brann Holt: Blacksmithing (skill 95)", ns.SuggestUI.RowTitle(ns.SuggestUI.List()[1]))
            assert.equal("Brann Holt: Blacksmithing (skill 95)", W.TipTitle(_G.MailworthySuggestBind1))
            assert.equal("Brann Holt: Blacksmithing (skill 95)", W.TipTitle(_G.MailworthySuggestNot1))
            -- Back at the default font it is its own width again.
            W.LabelWidth = labelWidth
            W.WidthOf = widthOf
            ns.SuggestUI.Refresh()
            assert.equal(540, width(frame()))
        end)
    end)

    describe("the other ways in", function()
        it("Mail routing: Suggested (N)... beside Add a binding..., with the open rows' count; gone at none", function()
            account()
            ns.RoutesUI.Show()
            local button = _G.MailworthyFriendsSuggested
            assert.is_true(button:IsShown())
            assert.equal("Suggested (6)...", button:GetText())
            button:Click()
            assert.is_true(frame():IsShown())
            _G.MailworthySuggestAll:Click()
            assert.is_false(button:IsShown(), "all bound: Mail routing lists them itself")
            assert.equal(5, #ns.Routes.Personal(), "one per profession: Tailoring to Sadie only")
            frame():Hide()
            ns.Fire("PLAYER_LOGIN")
            login()
            assert.is_false(frame():IsShown(), "opened from the button: looked at, nothing opens at the next login")
        end)

        it("its Mail routing... button opens that window", function()
            account()
            login()
            ns.RoutesUI.Frame():Hide()
            _G.MailworthySuggestRouting:Click()
            assert.is_true(ns.RoutesUI.Frame():IsShown())
        end)

        it("Quick setup's step 3 lists the same rows (its first three), the bank alt's never", function()
            account()
            ns.SetupUI.Show()
            ns.SetupUI.SetStep("routing")
            assert.same({ "Brann Blacksmithing", "Brann Engineering", "Sadie Enchanting" }, rows(ns.SetupUI.Suggestions()))
            _G.MailworthySetupBind1:Click()
            assert.truthy(ns.Routes.Get(ns.Routes.Key(BS, BRANN)))
            assert.equal("Bound", _G.MailworthySetupBind1:GetText())
        end)
    end)
end)
