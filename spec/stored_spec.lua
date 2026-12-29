-- What is in the bank alt's bank, by the character it is stored for (Stored.lua, BoardStored.lua; operator, 2026-12-29: "I
-- want a Bank Alt column on the bank screen for my alt looking at the bank. So i can see what is currently stored in my bank
-- for each character and have a button to mark to send back + extract"): whose each stack is, taking it out, the mark for
-- the next mailbox, and the column. What is then mailed, and to whom, is in critical_path_spec.
local loadAddon = require("spec.support.load_addon")

local ALT, MAIN, CID = "Roknua Themicrulah", "Rettana Quilwrit", "Cid Other"
local ORE, WOOL, CLOTH, VEST, SILK = 2770, 2592, 14256, 9301, 4306
local BANK = WowStub.BANK_TAB

describe("the bank alt's bank", function()
    local ns, S, B, prices

    local function item(id, name, count, o)
        o = o or {}
        local it = WowStub.item(id, name, { count = count, sell = 5, class = o.class or 7, subclass = 5, bound = o.bound,
            quality = o.quality, quest = o.quest })
        prices[it.hyperlink] = 9000
        return it
    end
    local function bank(slot, id, name, count, o) WowStub.putInBank(slot, item(id, name, count, o)) end
    local function bag(slot, id, name, count, o) WowStub.setBag(0, slot, item(id, name, count, o)) end
    local function key(name) return ns.Characters.Key(name, "Classic Beta PvP", "Alliance") end
    local function held(name, id, count, o)
        local by = ns.Util.Store(ns.Util.Store(MailworthyDB, "held", key(ALT)), ns.Util.NameKey(name))
        by.name, by.items = name, by.items or {}
        by.items[id] = { count = count, at = o and o.at or 100, out = o and o.out }
        ns.Bags.InputsChanged("spec", true)
    end
    --- What the mail ledger logged: `char` did `dir` ("sent" / "received") with `other`.
    local function log(char, dir, other, id, count, o)
        o = o or {}
        table.insert(ns.Ledger.Store().log, { at = o.at or 100, dir = dir, char = char, other = other, own = true,
            items = { { itemID = id, count = count } }, cod = o.cod, returned = o.returned, system = o.system })
    end
    local function open()
        BankFrame:Show()
        S.bankOpen = true
        ns.Fire("BANKFRAME_OPENED")
        WowStub.runTimers(0)
    end
    local function close()
        BankFrame:Hide()
        S.bankOpen = false
        ns.Fire("BANKFRAME_CLOSED")
    end
    --- The run's next step, one at a time.
    local function tick()
        for i, t in ipairs(WowStub.timers) do
            if t.delay == ns.Stored.INTERVAL then
                table.remove(WowStub.timers, i)
                t.fn()
                return true
            end
        end
        return false
    end
    local function run()
        for _ = 1, 200 do if not tick() then break end end
        assert.is_false(ns.Stored.Busy(), "the run never finished")
        ns.Fire("BAG_UPDATE_DELAYED")
    end
    --- { ["Rettana Quilwrit"] = { [id] = count }, [""] = nobody's }.
    local function who()
        local out = {}
        for _, g in ipairs(ns.Stored.Groups()) do
            local by = {}
            for _, e in ipairs(g.items) do by[e.itemID] = (by[e.itemID] or 0) + e.count end
            out[g.name or ""] = by
        end
        return out
    end
    local function row(id, to) return assert(ns.Board.StoredRow(id, to), "not in the column: " .. id) end
    local function at(b, slot)
        local it = S.bags[b] and S.bags[b][slot]
        return it and { it.itemID, it.stackCount } or nil
    end
    --- What the scan does with an item: "mail to" name, or its action.
    local function verdict(id)
        local out = {}
        local scan = ns.Bags.Evaluate(ns.BankAlt.Settings())
        for _, list in ipairs({ scan.mail, scan.keep, scan.unmailable }) do
            for _, it in ipairs(list) do
                if it.itemID == id then
                    out[#out + 1] = (it.result.action == "mail" and "mail " .. tostring(it.result.to) or "stays") .. " " .. it.count
                end
            end
        end
        table.sort(out)
        return table.concat(out, ", ")
    end

    before_each(function()
        prices = {}
        _G.Auctionator = { API = { v1 = {
            GetAuctionPriceByItemLink = function(_, l) return prices[l] end,
            GetAuctionAgeByItemLink = function() return 0 end } } }
        ns = loadAddon({ db = { features = { leatherBoard = true } } })
        S = WowStub.state
        S.layout, S.name = true, ALT
        ns.Fire("PLAYER_LOGIN")
        ns.Config.SetBankAlt(ALT)
        B = ns.Board.shared
        for name, class in pairs({ [MAIN] = "WARRIOR", [CID] = "MAGE" }) do
            MailworthyDB.characters[key(name)] = { name = name, realm = "Classic Beta PvP", faction = "Alliance", class = class,
                level = 30 }
        end
    end)
    after_each(function()
        _G.Auctionator = nil
        BankFrame:Hide()
        assert.same({}, S.used, "an item was USED")
        assert.is_nil(S.banked, "nothing went into the bank")
        assert.is_nil(S.cursor, "nothing left on the cursor")
    end)

    describe("whose it is", function()
        it("what is held for a character, by the count; the rest is nobody's", function()
            bank(1, ORE, "Copper Ore", 20)
            bank(2, ORE, "Copper Ore", 20)
            bank(3, WOOL, "Wool Cloth", 7)
            held(MAIN, ORE, 20)
            held(CID, WOOL, 7)
            open()
            assert.same({ [MAIN] = { [ORE] = 20 }, [CID] = { [WOOL] = 7 }, [""] = { [ORE] = 20 } }, who())
            local groups = ns.Stored.Groups()
            assert.equal(CID, groups[1].name, "by name")
            assert.equal("MAGE", groups[1].class)
            assert.is_nil(groups[3].name, "nobody's last")
        end)

        it("what of it is in the bags isn't looked for in the bank", function()
            bank(1, ORE, "Copper Ore", 20)
            bag(1, ORE, "Copper Ore", 20)
            held(MAIN, ORE, 20)
            open()
            assert.same({ [""] = { [ORE] = 20 } }, who())
        end)

        it("a stack that is partly theirs is theirs by that part", function()
            bank(1, ORE, "Copper Ore", 14)
            held(MAIN, ORE, 10)
            open()
            assert.same({ [MAIN] = { [ORE] = 10 }, [""] = { [ORE] = 4 } }, who())
        end)

        it("mailed here but not to be held: theirs by the mail ledger, whichever end wrote it down", function()
            bank(1, ORE, "Copper Ore", 20)
            bank(2, WOOL, "Wool Cloth", 5)
            bank(3, CLOTH, "Felcloth", 8)
            log(ALT, "received", MAIN, ORE, 20)
            log(MAIN, "sent", ALT, ORE, 20) -- the same mail
            log(MAIN, "sent", ALT, WOOL, 5) -- never seen taken out
            log("Bob Surname", "received", ALT, CLOTH, 8)
            log(ALT, "received", "Bob Surname", CLOTH, 8)
            open()
            assert.same({ [MAIN] = { [ORE] = 20, [WOOL] = 5 }, [""] = { [CLOTH] = 8 } }, who(), "a friend's is nobody's of mine")
            assert.is_true(ns.Stored.Groups()[1].items[1].mailed)
        end)

        it("less what was mailed back; a mail that came back unopened never went", function()
            local own = function(name) return name == MAIN and MAIN or nil end
            local function count(entries)
                local l = {}
                for i, e in ipairs(entries) do
                    l[i] = { at = i, dir = e[2], char = e[1], other = e[1] == ALT and MAIN or ALT, returned = e[4], cod = e[5],
                        items = { { itemID = ORE, count = e[3] } } }
                end
                local by = ns.Stored.Mailed(l, ALT, own)[ORE]
                return by and by[MAIN:lower()].count or 0
            end
            assert.equal(20, count({ { ALT, "received", 20 } }))
            assert.equal(5, count({ { ALT, "received", 20 }, { ALT, "sent", 15 } }))
            assert.equal(20, count({ { ALT, "received", 20 }, { ALT, "sent", 15 }, { ALT, "received", 15, true } }), "back again")
            assert.equal(0, count({ { MAIN, "sent", 20 }, { MAIN, "received", 20, true } }), "theirs came back to them")
            assert.equal(0, count({ { ALT, "sent", 5 } }), "never below nothing")
            assert.equal(9, count({ { ALT, "sent", 5 }, { ALT, "received", 9 } }), "what went before counts for nothing")
            assert.equal(5, count({ { MAIN, "sent", 20 }, { ALT, "sent", 15 }, { MAIN, "received", 15 } }), "off once, not twice")
            -- Codex review, 2026-12-29: this character's own stock, mailed to them and returned unopened, was counted as theirs.
            assert.equal(0, count({ { ALT, "sent", 20 }, { ALT, "received", 20, true } }), "none of it was theirs")
            assert.equal(5, count({ { ALT, "received", 5 }, { ALT, "sent", 20 }, { ALT, "received", 20, true } }), "five of it was")
            assert.equal(20, count({ { ALT, "received", 20 }, { ALT, "sent", 20 }, { ALT, "sent", 15 },
                { ALT, "received", 20, true } }), "the one of that many units")
            assert.equal(15, count({ { ALT, "received", 20 }, { ALT, "sent", 20 }, { ALT, "received", 15, true } }), "one stack of two")
            assert.equal(0, count({ { ALT, "received", 5 }, { ALT, "sent", 20 }, { ALT, "received", 15, true } }),
                "a part of it: maybe none of the five")
            assert.equal(0, count({ { ALT, "received", 20, true } }), "sent before the log began: not known, so not theirs")
            assert.equal(0, count({ { ALT, "received", 20, nil, 100 } }), "paid for")
        end)

        it("who mailed it last comes first; what is held comes before what was only mailed", function()
            bank(1, ORE, "Copper Ore", 20)
            log(ALT, "received", MAIN, ORE, 20, { at = 100 })
            log(ALT, "received", CID, ORE, 20, { at = 200 })
            open()
            assert.same({ [CID] = { [ORE] = 20 } }, who())
            close()
            held(MAIN, ORE, 20)
            open()
            assert.same({ [MAIN] = { [ORE] = 20 } }, who())
        end)

        it("a soulbound item is nobody's, released is the bank alt's own, a character gone is still named", function()
            bank(1, VEST, "Earth Warder's Vest", 1, { bound = true, quality = 2, class = 4 })
            bank(2, ORE, "Copper Ore", 20)
            bank(3, WOOL, "Wool Cloth", 5)
            log(ALT, "received", MAIN, VEST, 1)
            log(ALT, "received", MAIN, ORE, 20) -- (the log still has it: Codex review, 2026-12-29)
            held(MAIN, ORE, 20, { out = true })
            held("Gone Away", WOOL, 5)
            open()
            assert.same({ ["Gone Away"] = { [WOOL] = 5 }, [""] = { [VEST] = 1, [ORE] = 20 } }, who())
            assert.is_false(row(WOOL, "Gone Away").act:GetText() == "Send back", "it can't go back: Take out")
            assert.is_false(ns.Board.StoredHead("Gone Away").all:IsShown())
        end)

        it("whole stacks first, then a part of the smallest that is bigger", function()
            local function stacks(...)
                local out = {}
                for i, n in ipairs({ ... }) do out[i] = { bag = BANK, slot = i, count = n } end
                return out
            end
            local function pieces(slots, claims)
                local out = {}
                for _, p in ipairs(ns.Stored.Assign(slots, claims)) do out[#out + 1] = p.slot.slot .. ":" .. p.count .. (p.to or "") end
                return table.concat(out, " ")
            end
            assert.equal("1:20a 3:5a 2:12", pieces(stacks(20, 12, 5), { { to = "a", count = 25 } }))
            assert.equal("1:20a 3:3a 2:12 3:2", pieces(stacks(20, 12, 5), { { to = "a", count = 23 } }))
            assert.equal("3:5a 2:12b 1:20", pieces(stacks(20, 12, 5), { { to = "a", count = 5 }, { to = "b", count = 12 } }))
            assert.equal("1:20a", pieces(stacks(20), { { to = "a", count = 99 } }), "more than there is")
            assert.equal("1:20", pieces(stacks(20), nil))
        end)
    end)

    describe("out of the bank", function()
        before_each(function()
            bank(1, ORE, "Copper Ore", 20)
            bank(4, ORE, "Copper Ore", 14)
            bank(5, WOOL, "Wool Cloth", 5)
            held(MAIN, ORE, 25)
        end)

        it("Send back: every stack of it, whole or a part, into empty slots, marked for the next mailbox", function()
            bag(1, ORE, "Copper Ore", 3)
            open()
            assert.equal("Send back", row(ORE, MAIN).act:GetText())
            row(ORE, MAIN).act:Click()
            assert.is_true(ns.BankDock.Busy())
            run()
            assert.same({ ORE, 20 }, at(0, 2))
            assert.same({ ORE, 2 }, at(0, 3), "25 held, 3 of them in the bags already")
            assert.same({ ORE, 3 }, at(0, 1), "never merged onto what was there")
            assert.is_nil(at(BANK, 1))
            assert.same({ ORE, 12 }, at(BANK, 4))
            assert.equal("mail " .. MAIN .. " 25", verdict(ORE))
            assert.equal("Copper Ore goes back to Rettana at your next mailbox: press Send there.", B.message:GetText())
        end)

        it("what isn't theirs stays in the bank, or comes out as this character's own", function()
            open()
            row(ORE).act:Click()
            run()
            assert.same({ ORE, 9 }, at(0, 1))
            assert.same({ ORE, 5 }, at(BANK, 4), "the rest of that stack is held")
            assert.equal("stays 9", verdict(ORE))
            assert.is_nil(ns.Moves.UndoText(), "nothing marked")
            assert.truthy(B.fees:GetText():find("Copper Ore is in your bags.", 1, true), B.fees:GetText())
        end)

        it("Send all back: everything of one character's, the others' untouched", function()
            bank(6, SILK, "Silk Cloth", 6)
            held(MAIN, SILK, 6)
            held(CID, WOOL, 5)
            open()
            ns.Board.StoredHead(MAIN).all:Click()
            run()
            assert.same({ [CID] = { [WOOL] = 5 }, [""] = { [ORE] = 9 } }, who())
            assert.equal("mail " .. MAIN .. " 25", verdict(ORE))
            assert.equal("mail " .. MAIN .. " 6", verdict(SILK))
            assert.equal("2 items go back to Rettana at your next mailbox: press Send there.", B.message:GetText())
        end)

        it("Undo takes the mark back: it is held for them in the bags, to be banked again", function()
            open()
            row(ORE, MAIN).act:Click()
            run()
            _G.MailworthyBoardUndo:Click()
            assert.equal("stays 25", verdict(ORE))
            assert.equal(25, ns.Held.Current()[ORE].list[1].count)
            assert.equal(ORE, ns.Board.ItemsAt("bank")[1].itemID)
        end)

        it("the mark is over when the next mailbox closes; it is still held for them", function()
            open()
            row(ORE, MAIN).act:Click()
            run()
            close()
            ns.Fire("MAIL_SHOW")
            assert.equal("mail " .. MAIN .. " 25", verdict(ORE))
            ns.Fire("MAIL_CLOSED")
            assert.equal("stays 25", verdict(ORE))
            assert.equal(25, ns.Held.Current()[ORE].list[1].count)
        end)

        it("what they only mailed here is held for them from then on; Undo lets it go", function()
            log(ALT, "received", CID, WOOL, 5)
            open()
            row(WOOL, CID).act:Click()
            run()
            assert.equal("mail " .. CID .. " 5", verdict(WOOL))
            assert.equal(5, ns.Held.Current()[WOOL].list[1].count)
            _G.MailworthyBoardUndo:Click()
            assert.is_nil(ns.Held.Current()[WOOL])
            assert.is_nil(verdict(WOOL):find(CID, 1, true))
        end)

        it("a claim and what is held already add up, and only the claim is taken back", function()
            held(CID, WOOL, 2)
            local back = ns.Held.Claim(WOOL, CID, 3)
            assert.equal(5, ns.Held.Current()[WOOL].list[1].count)
            back()
            assert.equal(2, ns.Held.Current()[WOOL].list[1].count)
            held(CID, WOOL, 4, { out = true })
            back = ns.Held.Claim(WOOL, CID, 3)
            assert.equal(3, ns.Held.Current()[WOOL].list[1].count, "what was released is the bank alt's own")
            back()
            assert.is_nil(ns.Held.Current()[WOOL] and ns.Held.Current()[WOOL].list[1])
            assert.is_nil(ns.Held.Claim(WOOL, "Someone Else", 3), "not a character of this account")
        end)

        it("Stop: the big button, before the next stack", function()
            open()
            row(ORE, MAIN).act:Click()
            assert.equal("Stop", _G.MailworthyBoardBankAll:GetText())
            assert.is_false(row(WOOL).act:IsEnabled())
            assert.is_true(_G.MailworthyBoardBankAll:IsEnabled())
            _G.MailworthyBoardBankAll:Click()
            run()
            assert.same({ ORE, 20 }, at(0, 1))
            assert.same({ ORE, 14 }, at(BANK, 4))
            assert.truthy(B.fees:GetText():find("Stopped: you stopped it. 1 stack still in the bank.", 1, true), B.fees:GetText())
            assert.equal("mail " .. MAIN .. " 20", verdict(ORE), "what came out is marked")
        end)

        it("the bank closes: nothing more moves, though it opens again; what came out is marked", function()
            open()
            row(ORE, MAIN).act:Click()
            close()
            open()
            run()
            assert.same({ ORE, 14 }, at(BANK, 4))
            assert.equal("mail " .. MAIN .. " 20", verdict(ORE))
        end)

        it("a stack still on its way when the bank closes is waited for, and marked", function()
            S.bankSlow = true
            open()
            row(ORE, MAIN).act:Click()
            close()
            assert.is_true(tick())
            assert.is_true(ns.Stored.Busy())
            assert.is_nil(at(0, 1))
            WowStub.land()
            run()
            assert.same({ ORE, 20 }, at(0, 1))
            assert.equal("mail " .. MAIN .. " 20", verdict(ORE))
        end)

        it("combat and full bags stop it", function()
            local function said(why, before)
                bank(1, ORE, "Copper Ore", 20)
                bank(4, ORE, "Copper Ore", 14)
                S.bags[0] = {}
                open()
                row(ORE, MAIN).act:Click()
                before()
                run()
                assert.truthy(B.fees:GetText():find(why, 1, true), B.fees:GetText())
                assert.same({ ORE, 14 }, at(BANK, 4), why)
                S.inCombat = false
                ClearCursor()
                ns.Moves.Undo()
                close()
            end
            said("Stopped: combat.", function() S.inCombat = true end)
            said("Stopped: your bags are full.", function()
                for b = 0, 2 do for i = 1, S.numSlots[b] do S.bags[b][i] = S.bags[b][i] or item(5000 + i, "Junk", 1) end end
            end)
        end)

        it("a slot that holds something else, or less, by then is left alone", function()
            open()
            local entry = row(ORE, MAIN).item
            S.bags[BANK][1] = item(WOOL, "Wool Cloth", 20)
            row(ORE, MAIN).act:Click()
            run()
            assert.is_nil(at(0, 1))
            assert.truthy(B.fees:GetText():find("Nothing taken out. Stopped: Copper Ore changed in the bank.", 1, true), B.fees:GetText())
            S.bags[BANK][1] = item(ORE, "Copper Ore", 19)
            ns.Stored.Take({ entry }, true, function() end)
            run()
            assert.is_nil(at(0, 1))
        end)

        it("something on the cursor is never put down anywhere", function()
            open()
            bag(9, WOOL, "Wool Cloth", 3)
            C_Container.PickupContainerItem(0, 9)
            row(ORE, MAIN).act:Click()
            run()
            assert.truthy(B.fees:GetText():find("something is on your cursor", 1, true), B.fees:GetText())
            assert.is_true(CursorHasItem())
            assert.same({ WOOL, 3 }, at(0, 9))
            ClearCursor()
        end)

        it("a bank that won't let go of it: said, and nothing marked", function()
            S.bankKeeps = { [ORE] = true }
            open()
            row(ORE, MAIN).act:Click()
            run()
            assert.truthy(B.fees:GetText():find("Nothing taken out. Stopped: the bank didn't give Copper Ore.", 1, true), B.fees:GetText())
            assert.is_nil(ns.Moves.UndoText())
        end)

        it("only into a normal bag's empty slot", function()
            S.numSlots[0], S.numSlots[1], S.numSlots[2] = 1, 4, 6
            S.bagFamily = { [1] = 32 }
            bag(1, WOOL, "Wool Cloth", 1)
            open()
            assert.same({ bag = 2, slot = 1 }, ns.Stored.FreeSlot())
        end)

        it("the bag slot filled between picking up and putting down: the stack goes back, nothing is merged", function()
            open()
            local pick, held20 = C_Container.PickupContainerItem, nil
            C_Container.PickupContainerItem = function(b, slot) -- another addon's hook on it
                pick(b, slot)
                if b == BANK and not held20 then
                    held20 = true
                    bag(1, ORE, "Copper Ore", 1)
                end
            end
            row(ORE, MAIN).act:Click()
            run()
            C_Container.PickupContainerItem = pick
            assert.same({ ORE, 1 }, at(0, 1))
            assert.same({ ORE, 20 }, at(BANK, 1))
            assert.truthy(B.fees:GetText():find("your bags changed meanwhile", 1, true), B.fees:GetText())
        end)

        it("the bank closed during the run: the window goes when it is over", function()
            open()
            assert.is_true(ns.BankDock.Frame():IsShown())
            row(ORE, MAIN).act:Click()
            close()
            run()
            assert.is_false(ns.BankDock.Frame():IsShown())
            assert.is_false(B.frame:IsVisible())
        end)

        it("a slow server: waited for ten seconds", function()
            S.bankSlow = true
            open()
            row(ORE, MAIN).act:Click()
            for _ = 1, 35 do assert.is_true(tick()) end
            assert.is_true(ns.Stored.Busy())
            WowStub.land()
            run()
            assert.equal("mail " .. MAIN .. " 20", verdict(ORE))
        end)

        it("pinned for the vendor: Send back is off, and says why", function()
            ns.Pins.Set(ORE, WowStub.link(ORE, "Copper Ore"), ns.Pins.VENDOR, "spec")
            open()
            assert.is_false(row(ORE, MAIN).act:IsEnabled())
            local _, line = ns.MailWindow.TooltipLines(row(ORE, MAIN).item)
            assert.equal("It can't go back: you pinned it for the vendor.", line)
        end)

        it("locked: Send back is off, and says why; not in Send all back either", function()
            bank(6, SILK, "Silk Cloth", 6)
            held(MAIN, SILK, 6)
            ns.Locks.ToggleItem(ORE, WowStub.link(ORE, "Copper Ore"), "spec")
            open()
            assert.is_false(row(ORE, MAIN).act:IsEnabled())
            local _, line = ns.MailWindow.TooltipLines(row(ORE, MAIN).item)
            assert.equal("It can't go back: it is locked: unlock it first.", line)
            ns.Board.StoredHead(MAIN).all:Click()
            run()
            assert.same({ ORE, 20 }, at(BANK, 1))
            assert.equal("mail " .. MAIN .. " 6", verdict(SILK))
        end)

        it("one that would stay after all is said: a quest took it on", function()
            S.quests = { { title = "Ore for the forge", objectives = { { text = "Copper Ore: 0/40", type = "item" } } } }
            ns.Fire("QUEST_LOG_UPDATE")
            open()
            row(ORE, MAIN).act:Click()
            run()
            assert.truthy(B.fees:GetText():find("Copper Ore stays: ", 1, true), B.fees:GetText())
        end)
    end)

    describe("the column", function()
        it("is on the bank alt's board at the bank, and nowhere else", function()
            bank(1, ORE, "Copper Ore", 20)
            held(MAIN, ORE, 20)
            open()
            assert.is_true(B.stored:IsVisible())
            assert.equal("In this bank", B.stored.name:GetText())
            assert.equal("1 item for 1 character", B.stored.note:GetText())
            close()
            MerchantFrame:Show()
            ns.Fire("MERCHANT_SHOW")
            assert.is_false(B.stored:IsVisible())
            MerchantFrame:Hide()
            ns.Fire("MERCHANT_CLOSED")
            MailworthyDB.features.stored = false
            open()
            ns.BankDock.Toggle("spec")
            assert.is_nil(B.model.stored)
            assert.is_false(B.stored:IsVisible())
        end)

        it("not on a character that is no bank alt and holds nothing", function()
            ns.Config.SetBankAlt("Penny Surname")
            bank(1, ORE, "Copper Ore", 20)
            open()
            assert.is_nil(ns.Stored.Groups())
            held(MAIN, ORE, 20)
            assert.is_table(ns.Stored.Groups(), "one that holds something for another does")
        end)

        it("the window opens by itself for what is stored, though there is nothing to bank, and says so", function()
            bank(1, ORE, "Copper Ore", 20)
            open()
            assert.is_false(ns.BankDock.Frame():IsShown(), "nobody's alone doesn't open it")
            close()
            held(MAIN, ORE, 20)
            open()
            assert.is_true(ns.BankDock.Frame():IsShown())
            assert.equal("0 stacks to bank, 1 item in it for your characters: opened", ns.BankDock.LastVisit())
            assert.truthy(table.concat(ns.BankDock.ReportLines(), "\n"):find("1 item(s) for 1 character(s), 0 other(s)", 1, true))
        end)

        it("an empty bank says so; a client that can't list the bank has no column", function()
            WowStub.putInBank(1, nil)
            open()
            ns.BankDock.Toggle("spec")
            assert.is_true(B.stored:IsVisible())
            assert.equal("This bank is empty.", B.stored.empty:GetText())
            assert.equal("nothing for your characters", B.stored.note:GetText())
            C_Bank.FetchPurchasedBankTabData = nil
            ns.BankDock.Refresh()
            assert.is_false(B.stored:IsVisible())
        end)

        it("its picture opens it large, beside another too; what is pressed there comes out as well", function()
            bank(1, ORE, "Copper Ore", 20)
            held(MAIN, ORE, 20)
            open()
            _G.MailworthyBoardStoredIcon:Click()
            assert.same({ "stored" }, ns.Board.Opened())
            assert.is_false(B.stored:IsVisible())
            assert.equal(ORE, row(ORE, MAIN).item.itemID)
            ns.Board.Open("bank")
            assert.same({ "stored", "bank" }, ns.Board.Opened())
            row(ORE, MAIN).act:Click()
            run()
            assert.equal("mail " .. MAIN .. " 20", verdict(ORE))
        end)

        it("more than fits goes on another page, with whose it is over it again", function()
            for i = 1, 20 do
                bank(i, 7000 + i, string.format("Thing %02d", i), 1)
                held(MAIN, 7000 + i, 1)
            end
            open()
            local rows = ns.BoardModel.StoredRows()
            assert.is_not_nil(ns.Board.StoredRow(7001, MAIN))
            assert.is_nil(ns.Board.StoredRow(7000 + rows, MAIN))
            B.stored.pager.next:Click()
            assert.is_not_nil(ns.Board.StoredRow(7000 + rows, MAIN))
            assert.is_not_nil(ns.Board.StoredHead(MAIN))
            assert.is_nil(ns.Board.StoredRow(7001, MAIN))
        end)

        it("its lines lock nothing, and can't be picked up or picked with others", function()
            bank(1, ORE, "Copper Ore", 20)
            held(MAIN, ORE, 20)
            open()
            local r = row(ORE, MAIN)
            r.button:Click()
            assert.is_false(ns.Locks.IsItemLocked(ORE))
            assert.is_false(ns.Board.Carrying())
            assert.is_nil(B.sel)
        end)

        it("the tooltip says whose it is and what the button does", function()
            bank(1, ORE, "Copper Ore", 20)
            bank(2, WOOL, "Wool Cloth", 5)
            bank(3, VEST, "Earth Warder's Vest", 1, { bound = true, class = 4 })
            bank(4, SILK, "Silk Cloth", 5)
            held(MAIN, ORE, 20)
            log(ALT, "received", CID, WOOL, 5)
            open()
            local function tip(id, to, pad) return { ns.MailWindow.TooltipLines(row(id, to).item, false, pad) } end
            assert.same({ "Held in this bank for " .. MAIN .. ".", "Click Send back: it comes out into your bags, and is mailed to"
                .. " Rettana at your next mailbox, when you press Send there." }, tip(ORE, MAIN))
            assert.equal(CID .. " mailed it here.", tip(WOOL, CID)[1])
            assert.same({ "None of your characters mailed it here, as far as Mailworthy knows.",
                "Press Take out: it comes out into your bags." }, tip(SILK, nil, true))
            assert.equal("It is soulbound: it goes to nobody by mail.", tip(VEST)[1])
        end)

        it("short of room the shelves give first; then the two stand one above the other, never narrower than their names", function()
            local M, widths = ns.BoardModel, ns.BoardModel.StoredWidths
            local fixed = 2 * M.MARGIN + M.COL_GAP + M.SHELF_SPACE
            local needs = { col = 250, line = 310, stored = 300, shelf = 260 }
            assert.same({ 250, fixed + 250 + 300 + 260, 260, 300 }, { widths(nil, needs) })
            local all = fixed + 250 + 260 + 300
            assert.same({ 250, all - 20, 240, 300 }, { widths(all - 20, needs) })
            local col, width, shelf, side = widths(all - 21, needs)
            assert.is_nil(side, "one above the other")
            assert.is_true(col >= 310 and shelf >= 240 and width <= all - 21)
            assert.equal(M.LEAST, (widths(nil, { col = 90 })), "nothing on the bank's board: as wide as its words")
            assert.equal(900, select(2, widths(nil, needs, 900)), "the least the window is wide")
        end)

        it("one above the other: the height by what each has, items in rows, and it is all still there", function()
            local M = ns.BoardModel
            for _, case in ipairs({ { 0, 4 }, { 1, 30 }, { 4, 9 }, { 30, 1 }, { 30, 30 } }) do
                local board = { items = {} }
                for i = 1, case[1] do board.items[i] = i end
                local lay, under = M.StoredLayout(board, case[2], true)
                local place = lay.places[1]
                assert.is_true(board.compact)
                assert.is_true(place.rows >= 1 and under.rows >= 1)
                assert.is_true(place.height >= M.HEAD + M.FOOT + place.rows * M.SHELF_ROW)
                assert.is_true(under.height >= M.HEAD + M.FOOT + under.rows * M.SHELF_ROW)
                assert.equal(M.HEIGHT, under.y + under.height)
                assert.equal(place.height + M.GAP, under.y)
            end
            ns.Pins.SetMode(ns.Pins.HERE, "spec")
            for i = 1, 4 do
                bag(i, 5000 + i, "Bar " .. i, 1)
                ns.Pins.Set(5000 + i, "x", ns.Pins.BANK, "spec")
            end
            for i = 1, 9 do
                bank(i, 7000 + i, "A Thing With Quite a Long Name " .. i, 1)
                held(MAIN, 7000 + i, 1)
            end
            open()
            ns.Board.Host().room = function() return 700 end
            ns.BankDock.Refresh()
            local l, bottom, r = WowStub.rect(B.boards[1])
            local l2, _, r2, top2 = WowStub.rect(B.stored)
            assert.same({ l, r }, { l2, r2 }, "as wide")
            assert.is_true(top2 < bottom, "under it")
            assert.equal(4, #ns.Board.ItemsAt("bank"))
            assert.is_true(B.rows[1].button:IsVisible() and B.acts[1]:IsVisible())
            row(7001, MAIN).act:Click()
            run()
            assert.equal("mail " .. MAIN .. " 1", verdict(7001))
        end)

        it("a name never stands alone at the foot of a lane", function()
            local g = { { items = { 1, 2 } }, { items = { 3 } } }
            local lines = ns.BoardModel.StoredLines(g, 4)
            assert.same({ { head = g[1] }, { item = 1 }, { item = 2 }, false, { head = g[2] }, { item = 3 } }, lines)
            lines = ns.BoardModel.StoredLines({ g[1] }, 2)
            assert.same({ { head = g[1] }, { item = 1 }, { head = g[1] }, { item = 2 } }, lines)
        end)
    end)
end)
