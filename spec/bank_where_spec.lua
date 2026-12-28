-- A switch per profession, and Here | Alt remembered on a row (operator, 2026-11-29: "i'll have first aid
-- level 5 with no intention of actually leveling first aid on that character but it keeps telling me to
-- bank here. so i have to manually still mail those items"; media/bank-dock-prototype.html, picks 1A-3A).
-- The rules and the texts; the outcomes at the mailbox are in critical_path_spec.
local loadAddon = require("spec.support.load_addon")

describe("profession switches and the saved Here | Alt", function()
    local ns
    local LINEN, BAR = 2589, 2840
    local function find(list, itemID)
        for _, it in ipairs(list) do
            if it.itemID == itemID then return it end
        end
        return nil
    end

    before_each(function()
        ns = loadAddon()
        ns.Fire("PLAYER_LOGIN")
    end)

    describe("a profession's switch (Valuation.ProfessionMode)", function()
        it("is what was saved for it; unset, it follows the old Profession materials setting", function()
            local V = ns.Valuation
            assert.equal("here", V.ProfessionMode({ keepProfessionMats = true }, 129))
            assert.equal("alt", V.ProfessionMode({ keepProfessionMats = true, matsToBankAlt = true }, 129))
            assert.equal("off", V.ProfessionMode({ keepProfessionMats = false, matsToBankAlt = true }, 129))
            local s = { keepProfessionMats = true, professionModes = { [129] = "off", [197] = "alt", lockpicking = "off" } }
            assert.equal("off", V.ProfessionMode(s, 129))
            assert.equal("off", V.ProfessionMode(s, "129"), "a key read back as text")
            assert.equal("alt", V.ProfessionMode(s, 197))
            assert.equal("here", V.ProfessionMode(s, 164), "one nobody set")
            assert.equal("off", V.ProfessionMode(s, "lockpicking"), "a class skill has one too")
            assert.equal("here", V.ProfessionMode({ keepProfessionMats = true, professionModes = { [129] = "sideways" } }, 129),
                "an unknown value is no value")
            assert.equal("off", V.ProfessionMode(nil, 129))
        end)

        it("Off: its materials are valued like anything else; Alt: mailed to hold; Here: kept", function()
            local linen = { itemID = LINEN, link = "linen", classID = 7, subclassID = 5, quality = 1, count = 20, stacks = 1, vendor = 13 }
            local function verdict(modes)
                local s = ns.Valuation.Settings({}, false)
                s.professions = { { skillLine = 129, rank = 5 } }
                s.professionModes = modes
                return ns.Valuation.Evaluate(linen, { ah = 200, age = 0 }, s)
            end
            local here = verdict({})
            assert.equal("keep", here.action)
            assert.equal("First Aid", here.neededBy)
            assert.equal(129, here.neededID, "the keep names its profession's skill line")
            local alt = verdict({ [129] = "alt" })
            assert.equal("mail", alt.action)
            assert.is_true(alt.craftBank)
            assert.equal(129, alt.neededID)
            local off = verdict({ [129] = "off" })
            assert.is_nil(off.neededBy, "First Aid 5 with no wish to level it: not its material any more")
            assert.is_nil(off.craftBank)
            assert.equal("ah", off.route, "it sells: mailed to be listed")
        end)

        it("two professions on one material: it stays while the one kept here needs it, whatever the other's switch", function()
            local linen = { itemID = LINEN, link = "linen", classID = 7, subclassID = 5, quality = 1, count = 20, stacks = 1, vendor = 13 }
            local s = ns.Valuation.Settings({}, false)
            s.professions = { { skillLine = 129, rank = 5 }, { skillLine = 197, rank = 5 } }
            s.professionModes = { [129] = "off" }
            local v = ns.Valuation.Evaluate(linen, { ah = 200, age = 0 }, s)
            assert.equal("Tailoring", v.neededBy, "First Aid off, Tailoring still keeps it")
            s.professionModes = { [129] = "alt" }
            assert.equal("keep", ns.Valuation.Evaluate(linen, { ah = 200, age = 0 }, s).action, "kept here first")
            s.professionModes = { [129] = "alt", [197] = "alt" }
            assert.is_true(ns.Valuation.Evaluate(linen, { ah = 200, age = 0 }, s).craftBank)
            s.professionModes = { [129] = "off", [197] = "off" }
            assert.is_nil(ns.Valuation.Evaluate(linen, { ah = 200, age = 0 }, s).neededBy)
        end)

        it("Enchanting off: no disenchant-here keep either; a class skill off: the lockbox isn't kept for it", function()
            local s = ns.Valuation.Settings({}, false)
            s.professions = { { skillLine = 333, rank = 50 } }
            local green = { itemID = 1, link = "g", classID = 4, subclassID = 1, quality = 2, count = 1, stacks = 1, vendor = 100,
                level = 20 }
            local was = ns.Valuation.DisenchantsHere(green, nil, s)
            s.professionModes = { [333] = "off" }
            assert.is_false(ns.Valuation.DisenchantsHere(green, nil, s))
            s.professionModes = { [333] = "alt" }
            assert.equal(was, ns.Valuation.DisenchantsHere(green, nil, s), "Alt or Here: as before")
            local box = { itemID = 4632, link = "box", quality = 2, count = 1, stacks = 1, vendor = 50, ownSkill = "Lockpicking",
                ownSkillKey = "lockpicking" }
            local kept = ns.Valuation.Settings({}, false)
            assert.equal("Lockpicking", ns.Valuation.Evaluate(box, nil, kept).neededBy)
            kept.professionModes = { lockpicking = "off" }
            assert.is_nil(ns.Valuation.Evaluate(box, nil, kept).neededBy)
        end)

        it("is saved per character, lists this character's professions, and undoes", function()
            WowStub.state.professions = { { index = 1, name = "Tailoring", rank = 150, maxRank = 225, skillLine = 197 },
                { index = 2, name = "Mining", rank = 60, maxRank = 75, skillLine = 186 },
                { index = 3, name = "First Aid", rank = 5, maxRank = 75, skillLine = 129 } }
            local list = ns.Config.ProfessionSwitches()
            assert.equal(2, #list, "the crafting ones: a gathering profession keeps nothing")
            assert.equal("Tailoring", list[1].name)
            assert.equal(150, list[1].rank)
            assert.equal("here", list[2].mode)
            local undo = ns.Config.SetProfessionMode(129, "off", "spec")
            assert.equal("off", ns.Config.ProfessionMode(129))
            assert.equal("off", MailworthyCharDB.professionModes[129])
            assert.is_nil(MailworthyDB.settings.professionModes, "nothing on the account")
            assert.equal("here", ns.Config.ProfessionMode(197), "the other one is left alone")
            assert.is_nil(ns.Config.SetProfessionMode(129, "sideways", "spec"))
            assert.is_true(ns.Config.RestoreProfessionMode(undo))
            assert.equal("here", ns.Config.ProfessionMode(129))
            assert.is_nil(MailworthyCharDB.professionModes[129], "as it was: never set")
            assert.equal("Tailoring 150 here, First Aid 5 here", ns.Report.ProfessionsText(ns.Config.ProfessionSwitches()))
        end)

        it("the report's words for mixed switches", function()
            local s = ns.Valuation.Settings({}, false)
            s.professions = { { skillLine = 197, rank = 150 }, { skillLine = 333, rank = 90 }, { skillLine = 129, rank = 5 } }
            s.tiers = false
            assert.equal("kept for Tailoring 150, Enchanting 90, First Aid 5", ns.Bags.ProfessionMatsText(s))
            s.professionModes = { [333] = "alt", [129] = "off" }
            assert.equal("kept for Tailoring 150; banked on your bank alt for Enchanting 90; First Aid 5 off (mailed)",
                ns.Bags.ProfessionMatsText(s))
            s.professionModes = { [197] = "off", [333] = "off", [129] = "off" }
            assert.equal("mailed", ns.Bags.ProfessionMatsText(s))
        end)
    end)

    describe("the saved side (BankWhere)", function()
        it("saves, forgets and restores per item; a profession's rows are cleared together", function()
            local W = ns.BankWhere
            assert.is_nil(W.Get(BAR))
            local ok, before = W.Set(BAR, "alt", WowStub.link(BAR, "Copper Bar"), 164, "spec")
            assert.is_true(ok)
            assert.is_nil(before)
            assert.equal("alt", W.Get(BAR))
            assert.equal("alt", MailworthyCharDB.bankWhere[BAR].where, "per character")
            assert.is_false(W.Set(BAR, "sideways"))
            W.Set(LINEN, "alt", WowStub.link(LINEN, "Linen Cloth"), 129, "spec")
            W.Set(4306, "here", WowStub.link(4306, "Silk Cloth"), 197, "spec")
            assert.equal("2840 alt Copper Bar, 2589 alt Linen Cloth, 4306 here Silk Cloth", W.Describe())
            local removed = W.ClearProfession(129)
            assert.is_nil(W.Get(LINEN))
            assert.equal("alt", W.Get(BAR), "another profession's row stays")
            assert.is_true(W.Restore(LINEN, removed[LINEN]))
            assert.equal("alt", W.Get(LINEN))
            local _, was = W.Set(BAR, nil, nil, nil, "spec")
            assert.equal("alt", was.where)
            assert.is_nil(W.Get(BAR))
            assert.same({}, W.ClearProfession(nil))
        end)

        it("a profession's switch set: the rows saved against it follow the profession again", function()
            ns.BankWhere.Set(LINEN, "alt", WowStub.link(LINEN, "Linen Cloth"), 129, "spec")
            ns.BankWhere.Set(BAR, "alt", WowStub.link(BAR, "Copper Bar"), 164, "spec")
            local undo = ns.Config.SetProfessionMode(129, "alt", "spec")
            assert.is_nil(ns.BankWhere.Get(LINEN))
            assert.equal("alt", ns.BankWhere.Get(BAR))
            ns.Config.RestoreProfessionMode(undo)
            assert.equal("alt", ns.BankWhere.Get(LINEN), "Undo puts the row back too")
        end)
    end)

    describe("in the scan", function()
        local prices
        before_each(function()
            prices = {}
            _G.Auctionator = { API = { v1 = {
                GetAuctionPriceByItemLink = function(_, l) return prices[l] end,
                GetAuctionAgeByItemLink = function() return 0 end,
            } } }
            WowStub.state.professions = { { index = 1, name = "Blacksmithing", rank = 50, maxRank = 150, skillLine = 164 } }
            WowStub.setBag(0, 1, WowStub.item(BAR, "Copper Bar", { count = 10, sell = 10, class = 7, subclass = 7 }))
            prices[WowStub.link(BAR, "Copper Bar")] = 900
            ns.Config.SetBankAlt("Roknua Themicrulah")
        end)
        after_each(function() _G.Auctionator = nil end)

        it("a saved Alt on a bank-here row mails it to the bank alt, visit after visit, like the row's Alt", function()
            local item = find(ns.Bags.Evaluate().keep, BAR)
            assert.equal("here", item.bankRow)
            assert.same({ id = 164, name = "Blacksmithing" }, item.bankFor)
            local saved = ns.Routes.Choose(item, ns.Routes.ALT, "spec")
            assert.equal("alt", saved.where)
            assert.equal(164, saved.profession.id)
            assert.equal("alt", ns.BankWhere.Get(BAR))
            assert.is_nil(ns.Routes.Picked(item.link), "saved, not picked for the visit")
            ns.Fire("MAIL_CLOSED")
            item = find(ns.Bags.Evaluate().mail, BAR)
            assert.truthy(item, "the mailbox closed and opened: still to the bank alt")
            assert.is_nil(item.result.to)
            assert.is_true(item.result.altPick)
            assert.is_true(item.result.remembered)
            assert.equal(ns.Routes.ALT, item.pickState)
            assert.equal("here", item.bankRow, "its own rule is still Here: the switch shows both")
            local back = ns.Routes.Choose(item, ns.Routes.MINE, "spec")
            assert.equal("here", back.where)
            assert.is_nil(ns.BankWhere.Get(BAR), "Here is its own rule: nothing left to remember")
            assert.truthy(find(ns.Bags.Evaluate().keep, BAR))
        end)

        it("a saved Alt goes through Alt's own checks: none while the bank alt is skipped, locked, or the price call fails", function()
            ns.BankWhere.Set(BAR, "alt", WowStub.link(BAR, "Copper Bar"), 164, "spec")
            assert.truthy(find(ns.Bags.Evaluate().mail, BAR))
            ns.Bags.SkipBankAlt(true)
            local item = find(ns.Bags.Evaluate().keep, BAR)
            assert.truthy(item, "the bank alt skipped: it stays")
            assert.is_nil(item.result.remembered)
            ns.Bags.SkipBankAlt(false)
            ns.Locks.ToggleItem(BAR, WowStub.link(BAR, "Copper Bar"), "spec")
            assert.truthy(find(ns.Bags.Evaluate().keep, BAR), "a lock wins")
            ns.Locks.ToggleItem(BAR, WowStub.link(BAR, "Copper Bar"), "spec")
            _G.Auctionator.API.v1.GetAuctionPriceByItemLink = function() error("boom") end
            assert.is_nil(find(ns.Bags.Evaluate().mail, BAR), "a failed price call: it stays")
            _G.Auctionator.API.v1.GetAuctionPriceByItemLink = function(_, l) return prices[l] end
            ns.Routes.Add(ns.PlayerName(), 164)
            -- Operator, 2026-12-28: "it should work for any item i want to Bank" (it stayed before: the bank alt would
            -- have mailed it straight back; it now holds it there for this character, Held.lua).
            local mine = find(ns.Bags.Evaluate().mail, BAR)
            assert.truthy(mine, "bound to this character: still the player's Alt")
            assert.is_nil(mine.result.to)
            assert.is_true(mine.result.altPick)
            assert.equal("alt", ns.BankWhere.Get(BAR), "never dropped by a scan")
        end)

        it("the visit's pick comes first: a friend picked this visit, the saved Alt again the next", function()
            ns.Routes.Add("Bob Surname", 164, { cap = 100000 })
            ns.BankWhere.Set(BAR, "alt", WowStub.link(BAR, "Copper Bar"), 164, "spec")
            local item = find(ns.Bags.Evaluate().mail, BAR)
            assert.is_nil(item.result.to, "the saved Alt")
            ns.Routes.Choose(item, item.choices[1].key, "spec")
            assert.equal("Bob Surname", find(ns.Bags.Evaluate().mail, BAR).result.to)
            assert.equal("alt", ns.BankWhere.Get(BAR), "a friend for one visit leaves the saved side alone")
            ns.Fire("MAIL_CLOSED")
            assert.is_nil(find(ns.Bags.Evaluate().mail, BAR).result.to, "back to the bank alt")
        end)

        -- Codex review, 2026-11-29: three ways the saved side or the visit's pick was lost.
        it("a pick of a binding that was removed doesn't hold back the saved Alt", function()
            ns.Routes.Add("Bob Surname", 164, { cap = 100000 })
            ns.BankWhere.Set(BAR, "alt", WowStub.link(BAR, "Copper Bar"), 164, "spec")
            local item = find(ns.Bags.Evaluate().mail, BAR)
            ns.Routes.Choose(item, item.choices[1].key, "spec")
            assert.equal("Bob Surname", find(ns.Bags.Evaluate().mail, BAR).result.to)
            ns.Routes.Remove(ns.Routes.List()[1].key)
            item = find(ns.Bags.Evaluate().mail, BAR)
            assert.truthy(item, "the binding is gone, its pick with it: the saved Alt again, not Here")
            assert.is_nil(item.result.to)
            assert.is_true(item.result.remembered)
        end)

        it("Undo after a flip puts back the friend picked for this visit too", function()
            ns.Routes.Add("Bob Surname", 164, { cap = 100000 })
            MailFrame:Show()
            SendMailFrame:Show()
            ns.MailWindow.Show("send")
            local friend = find(ns.Bags.Evaluate().keep, BAR).choices[1].key
            ns.MailWindow.PickFor(BAR, friend):Click()
            assert.equal("Bob Surname", find(ns.MailWindow.Result().mail, BAR).result.to)
            ns.MailWindow.PickFor(BAR, ns.Routes.MINE):Click()
            assert.truthy(find(ns.MailWindow.Result().keep, BAR), "Here")
            assert.equal(friend, ns.MailWindow.Flip().pick, "the flip remembers the pick it dropped")
            _G.MailworthyMailFlipUndo:Click()
            assert.equal("Bob Surname", find(ns.MailWindow.Result().mail, BAR).result.to, "Undo: to the friend again")
            assert.is_nil(ns.MailWindow.Flip())
        end)

        it("Square never puts back a side saved on an earlier visit, or before a click", function()
            ns.Routes.Add("Bob Surname", 164, { cap = 100000 })
            MailFrame:Show()
            SendMailFrame:Show()
            ns.MailWindow.Show("send")
            local function square()
                ns.Nav.Select(ns.MailWindow.RowFor(BAR))
                assert.is_true(ns.MailWindow.PadPick())
            end
            square()
            assert.equal("alt", ns.BankWhere.Get(BAR), "Square: Alt, saved")
            ns.Fire("MAIL_CLOSED")
            SendMailFrame:Hide()
            MailFrame:Hide()
            MailFrame:Show()
            SendMailFrame:Show()
            ns.MailWindow.Show("send")
            square()
            assert.equal("Bob Surname", find(ns.MailWindow.Result().mail, BAR).result.to, "the next visit: on to the friend")
            assert.equal("alt", ns.BankWhere.Get(BAR), "the Alt saved the visit before stays saved")
            square() -- AH (2026-12-10: after the bindings), a pick for the visit
            assert.equal("alt", ns.BankWhere.Get(BAR), "and the saved Alt still stays under it")
            square() -- Here: the cycle stops there, saved
            assert.is_nil(ns.BankWhere.Get(BAR))
            square() -- Alt, by Square ...
            ns.MailWindow.PickFor(BAR, ns.Routes.ALT) -- (already lit)
            ns.MailWindow.PickFor(BAR, ns.Routes.MINE):Click() -- ... then a click: a choice of its own
            ns.MailWindow.PickFor(BAR, ns.Routes.ALT):Click()
            square()
            assert.equal("Bob Surname", find(ns.MailWindow.Result().mail, BAR).result.to)
            assert.equal("alt", ns.BankWhere.Get(BAR), "the Alt clicked stays saved under the visit's friend")
        end)

        it("a profession on Alt: its row says Alt with Here beside it; a saved Here keeps that one item, and bindings leave it", function()
            ns.Config.SetProfessionMode(164, "alt", "spec")
            local item = find(ns.Bags.Evaluate().mail, BAR)
            assert.is_true(item.result.craftBank)
            assert.equal(ns.Routes.ALT, item.bankRow)
            assert.equal(ns.Routes.ALT, item.pickState, "Alt is lit")
            assert.is_true(item.alt)
            assert.same({ ns.Routes.MINE, ns.Routes.ALT, ns.Routes.AH }, ns.MailWindow.SegmentStates(item),
                "Here | Alt | AH since 2026-12-10")
            assert.equal("Here", ns.MailWindow.SegmentText(item, ns.Routes.MINE))
            assert.equal("AH", ns.MailWindow.SegmentText(item, ns.Routes.AH))
            local saved = ns.Routes.Choose(item, ns.Routes.MINE, "spec")
            assert.equal("here", saved.where)
            assert.equal("here", ns.BankWhere.Get(BAR))
            ns.Routes.Add("Bob Surname", 164, { cap = 100000 })
            item = find(ns.Bags.Evaluate().keep, BAR)
            assert.truthy(item, "saved Here: it stays, and the friend's binding doesn't take it (me first)")
            assert.is_true(item.result.remembered)
            assert.is_true(ns.Valuation.BankForCraft(item.result), "a bank-here row like any other")
            assert.equal(ns.Routes.MINE, item.pickState)
            assert.equal(ns.Routes.ALT, item.bankRow, "its own rule is still Alt")
            ns.Routes.Choose(item, ns.Routes.ALT, "spec")
            assert.is_nil(ns.BankWhere.Get(BAR), "Alt is its own rule: nothing left to remember")
            assert.truthy(find(ns.Bags.Evaluate().mail, BAR))
        end)

        it("a profession on Off: no banked row; a saved side for it does nothing", function()
            ns.BankWhere.Set(BAR, "alt", WowStub.link(BAR, "Copper Bar"), nil, "spec")
            ns.Config.SetProfessionMode(164, "off", "spec")
            local item = find(ns.Bags.Evaluate().mail, BAR)
            assert.truthy(item, "priced like anything else: it sells")
            assert.is_nil(item.bankRow)
            assert.is_nil(item.result.altPick)
            assert.equal("ah", item.result.route)
            assert.same({}, (ns.MailWindow.SegmentStates(item)))
        end)

        it("Return to sender still wins over a saved Alt; the rest of the item follows it", function()
            ns.BankWhere.Set(BAR, "alt", WowStub.link(BAR, "Copper Bar"), 164, "spec")
            local s = ns.Bags.Settings()
            s.returns = { [BAR] = { { to = "Bob Surname", count = 10, at = 1 } } }
            local scan = ns.Bags.Evaluate(s)
            local item = find(scan.mail, BAR)
            assert.equal("Bob Surname", item.result.to)
            assert.is_nil(item.bankRow, "what goes back has no switch")
        end)

        it("the bag tag follows the saved side: BH, then BA", function()
            local scan = ns.Bags.Evaluate(ns.Bags.Settings({ forTags = true }))
            assert.equal("craft", ns.Valuation.Verdict(find(scan.keep, BAR), false))
            ns.BankWhere.Set(BAR, "alt", WowStub.link(BAR, "Copper Bar"), 164, "spec")
            scan = ns.Bags.Evaluate(ns.Bags.Settings({ forTags = true }))
            assert.equal("b", ns.Valuation.Verdict(find(scan.mail, BAR), false))
            ns.BankAlt.Invalidate()
            local text = {}
            for _, line in ipairs(ns.BankAlt.TooltipLines(ns.BankAlt.ItemFor(BAR), nil, ns.BankAlt.Settings(), "full")) do
                text[#text + 1] = tostring(line[1])
            end
            assert.truthy(table.concat(text, "\n"):find("you set it to Alt on this character", 1, true), table.concat(text, "\n"))
        end)
    end)

    describe("the switch and its line (mail window)", function()
        it("a segment per state; more states than segments: the last one stands for the rest", function()
            local UI = ns.MailWindow
            local item = { choices = {}, alt = true, bankRow = "here", pickState = ns.Routes.MINE }
            assert.same({ ns.Routes.MINE, ns.Routes.ALT }, (UI.SegmentStates(item)))
            assert.same({}, (UI.SegmentStates({ choices = {}, alt = false })), "one state: no switch")
            -- Five segments since 2026-12-10 (Here, Alt, a friend, the guild, AH each have their own).
            assert.equal(5, UI.SEGMENTS)
            item.choices = { { key = "a", scope = "account" }, { key = "b", scope = "guild" }, { key = "c", scope = "guild" } }
            assert.same({ ns.Routes.MINE, ns.Routes.ALT, "a", "b", "c" }, (UI.SegmentStates(item)), "five states: one each")
            item.choices[4] = { key = "d", scope = "guild" }
            local shown, more = UI.SegmentStates(item)
            assert.same({ ns.Routes.MINE, ns.Routes.ALT, "a", "b", "c" }, shown)
            assert.is_true(more)
            item.pickState = "d"
            assert.equal("d", (UI.SegmentStates(item))[5], "the lit one of the rest shows")
            assert.equal("Me", UI.SegmentText({ choices = {} }, ns.Routes.MINE))
        end)

        it("the line says what was saved and offers the whole profession once", function()
            local UI = ns.MailWindow
            local link = WowStub.link(LINEN, "Linen Cloth")
            local f = { itemID = LINEN, link = link, where = "alt", profession = { id = 129, name = "First Aid" } }
            assert.equal("Linen Cloth: to Penny (BA) from now on, on this character.", UI.FlipText(f, "Penny Ledgerwick"))
            assert.equal("All First Aid: Alt", UI.FlipAllText(f, "here"))
            assert.is_nil(UI.FlipAllText(f, "alt"), "the profession is already there")
            f.where = "here"
            assert.equal("Linen Cloth: banked here (BH) from now on, on this character.", UI.FlipText(f, "Penny Ledgerwick"))
            assert.equal("All First Aid: Here", UI.FlipAllText(f, "alt"))
            f.all = {}
            assert.equal("First Aid materials: banked here (BH) from now on, on this character. Settings changes it.",
                UI.FlipText(f, "Penny Ledgerwick"))
            assert.is_nil(UI.FlipAllText(f, "alt"), "pressed already")
            assert.is_nil(UI.FlipAllText({ itemID = 1, link = link, where = "alt" }, "here"), "a pin: no profession")
            assert.is_nil(UI.FlipText(nil))
        end)
    end)
end)
