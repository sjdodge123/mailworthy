-- Held for a character, and Send back (operator, 2026-12-23, pick "Held list + Send back"; Held.lua): what
-- Mailworthy mails the bank alt to be banked there is remembered with whose it is, stays there, and goes
-- back when the player asks. What is mailed, and to whom, is in critical_path_spec.
local loadAddon = require("spec.support.load_addon")

local MAIN = "Rettana Quilwrit"
local ALT = "Roknua Themicrulah"
local CID = "Cid Other"
local ORE, WOOL = 2770, 2592
local BACK = "Mailworthy: Held items"

--- Units of a record's `coming` or `away` (a list, one entry per stack mailed).
local function units(list)
    local n = 0
    for _, m in ipairs(list or {}) do n = n + m.count end
    return n
end

describe("held for another character", function()
    local ns, S, prices

    local function record(name)
        MailworthyDB.characters[ns.Characters.Key(name, "Classic Beta PvP", "Alliance")] = { name = name,
            realm = "Classic Beta PvP", faction = "Alliance", class = "MAGE", level = 20 }
    end
    local function key(name) return ns.Characters.Key(name, "Classic Beta PvP", "Alliance") end
    local function auctionator()
        prices = {}
        _G.Auctionator = { API = { v1 = {
            GetAuctionPriceByItemLink = function(_, l) return prices[l] end,
            GetAuctionAgeByItemLink = function() return 0 end } } }
    end
    --- Log in as `name`, with what the account saved so far.
    local function login(name)
        local db = _G.MailworthyDB
        ns = loadAddon(db and { db = db, charDB = {} } or nil)
        S = WowStub.state
        S.name = name
        auctionator()
        ns.Fire("PLAYER_LOGIN")
        record(MAIN)
        record(ALT)
        ns.Config.SetBankAlt(ALT)
    end
    local function put(slot, id, name, count, price)
        local it = WowStub.item(id, name, { count = count, sell = 5, class = 7, subclass = id == ORE and 7 or 5 })
        WowStub.setBag(0, slot, it)
        prices[it.hyperlink] = price or 9000
        return it
    end
    local function stored(id, count, o)
        o = o or {}
        return { itemID = id, count = count, item = { result = { action = "mail", route = "bank",
            craftBank = o.how == nil or nil, altPick = o.how == "alt" or nil, pinned = o.how == "pin" or nil } } }
    end
    local function take(from, id, count, o)
        o = o or {}
        S.inbox = { { sender = from, subject = o.subject or "Mailworthy", daysLeft = o.daysLeft or 29, returned = o.returned,
            items = { { itemID = id, name = o.name or "x", count = count } } } }
        TakeInboxItem(1, 1)
        ns.Fire("MAIL_SUCCESS", id)
        S.inbox = {}
    end
    --- MAIN stored `count` of `id` on ALT, who took it out of the mail; logged in as ALT.
    local function hold(id, count, from)
        login(from or MAIN)
        ns.Held.Sent({ to = ALT, attached = { stored(id, count) } })
        login(ALT)
        take(from or MAIN, id, count)
    end
    local function rows(list, id)
        local out = {}
        for _, item in ipairs(ns.Bags.Evaluate()[list]) do
            if item.itemID == id then out[#out + 1] = item end
        end
        return out
    end

    before_each(function()
        _G.MailworthyDB = nil
        auctionator()
        login(MAIN)
    end)
    after_each(function() _G.Auctionator = nil end)

    describe("the record", function()
        it("a profession on Alt, a row's Alt and a bank pin are stored; nothing else is", function()
            local stores = ns.Held.Stores
            assert.is_true(stores(stored(ORE, 1).item.result))
            assert.is_true(stores(stored(ORE, 1, { how = "alt" }).item.result))
            assert.is_true(stores(stored(ORE, 1, { how = "pin" }).item.result))
            assert.is_false(stores({ action = "mail", route = "bank" }), "a later phase's: the bank alt's to sell")
            assert.is_false(stores({ action = "mail", route = "ah", sell = true }))
            assert.is_false(stores({ action = "mail", route = "noprice" }))
            assert.is_false(stores({ action = "mail", route = "bank", pinned = true, to = "Bob Surname" }))
            assert.is_false(stores(nil))
        end)

        it("on its way until the bank alt takes it out of the mail, then held, never more than was stored", function()
            ns.Held.Sent({ to = ALT, attached = { stored(ORE, 20) } })
            assert.equal(20, units(MailworthyDB.held[key(ALT)][MAIN:lower()].items[ORE].coming))
            login(ALT)
            assert.is_nil(ns.Held.Current(), "still in the mail")
            assert.equal("0 item(s) held, 1 on the way, for 1 character(s), send back off", ns.Held.Describe())
            assert.is_false(ns.Held.Any())
            take(MAIN, ORE, 20)
            assert.same({ { to = MAIN, count = 20, known = true, at = S.serverTime } }, ns.Held.Current()[ORE].list)
            assert.is_true(ns.Held.Any())
            take(MAIN, ORE, 20)
            assert.equal(20, ns.Held.Current()[ORE].list[1].count, "mailed for something else: not held")
            take(CID, ORE, 20)
            assert.equal(1, #ns.Held.Current()[ORE].list, "nor what anyone else mails")
        end)

        it("a recipient that isn't one of this account's characters stores nothing", function()
            assert.equal(0, (ns.Held.Sent({ to = "Someone Else", attached = { stored(ORE, 20) } })))
            assert.is_nil(next(MailworthyDB.held or {}))
        end)

        it("a mail that came back unopened, or that the game must have returned by now, isn't on its way", function()
            ns.Held.Sent({ to = ALT, attached = { stored(ORE, 20) } })
            take(ALT, ORE, 20, { returned = true })
            assert.is_nil(MailworthyDB.held[key(ALT)][MAIN:lower()].items[ORE])
            ns.Held.Sent({ to = ALT, attached = { stored(ORE, 20) } })
            login(ALT)
            S.serverTime = S.serverTime + 40 * 86400
            take(MAIN, ORE, 20)
            assert.is_nil(ns.Held.Current())
        end)

        it("given back in a mail that returns unopened: held again; one its owner took is gone (Codex review)", function()
            hold(ORE, 20)
            ns.Held.Sent({ to = MAIN, attached = { { itemID = ORE, count = 20 } } })
            assert.is_nil(ns.Held.Current())
            take(MAIN, ORE, 20, { returned = true, subject = BACK })
            assert.equal(20, ns.Held.Current()[ORE].list[1].count)
            ns.Held.Sent({ to = MAIN, attached = { { itemID = ORE, count = 20 } } })
            login(MAIN)
            take(ALT, ORE, 20, { subject = "by hand" })
            assert.is_nil(MailworthyDB.held[key(ALT)][MAIN:lower()].items[ORE], "arrived: nothing left to come back")
        end)

        it("two characters storing on each other: a mail is told by its subject (Codex review)", function()
            hold(ORE, 20) -- MAIN's, on ALT
            ns.Held.Sent({ to = MAIN, attached = { { itemID = ORE, count = 20 } } }) -- given back
            ns.Held.Sent({ to = MAIN, attached = { stored(ORE, 20) } })              -- ALT's own, stored on MAIN
            take(MAIN, ORE, 20, { returned = true, subject = BACK })
            assert.equal(20, ns.Held.Current()[ORE].list[1].count, "the give-back returned: held again")
            assert.equal(20, units(MailworthyDB.held[key(MAIN)][ALT:lower()].items[ORE].coming), "ALT's is still on its way")
            login(MAIN)
            take(ALT, ORE, 20)
            assert.equal(ALT, ns.Held.Current()[ORE].list[1].to)
            assert.equal(20, MailworthyDB.held[key(ALT)][MAIN:lower()].items[ORE].count, "and MAIN's still held there")
        end)

        it("what comes back is held again, though the rest was released meanwhile (Codex review)", function()
            hold(ORE, 40)
            ns.Held.Sent({ to = MAIN, attached = { { itemID = ORE, count = 20 } } })
            ns.Held.Release(ORE, true)
            take(MAIN, ORE, 20, { returned = true, subject = BACK })
            local h = ns.Held.Current()[ORE]
            assert.is_nil(h.released)
            assert.equal(20, h.list[1].count, "what was released before is this character's own")
        end)

        it("a mail too old to come back isn't given a new date by the next one (Codex review)", function()
            hold(ORE, 40)
            ns.Held.Sent({ to = MAIN, attached = { { itemID = ORE, count = 20 } } })
            S.serverTime = S.serverTime + 70 * 86400
            ns.Held.Sent({ to = MAIN, attached = { { itemID = ORE, count = 20 } } })
            assert.equal(20, units(MailworthyDB.held[key(ALT)][MAIN:lower()].items[ORE].away))
            login(MAIN)
            ns.Held.Sent({ to = ALT, attached = { stored(WOOL, 20) } })
            S.serverTime = S.serverTime + 70 * 86400
            ns.Held.Sent({ to = ALT, attached = { stored(WOOL, 5) } })
            assert.equal(5, units(MailworthyDB.held[key(ALT)][MAIN:lower()].items[WOOL].coming))
        end)

        it("each mail has its own date: the older one is gone when its time is up, not later (Codex review)", function()
            hold(ORE, 40)
            local function away() return units(MailworthyDB.held[key(ALT)][MAIN:lower()].items[ORE].away) end
            ns.Held.Sent({ to = MAIN, attached = { { itemID = ORE, count = 20 } } })
            S.serverTime = S.serverTime + 40 * 86400
            ns.Held.Sent({ to = MAIN, attached = { { itemID = ORE, count = 20 } } })
            assert.equal(40, away())
            local t = S.serverTime
            login(MAIN)
            S.serverTime = t + 5 * 86400
            take(ALT, ORE, 20, { subject = BACK }) -- the newer one: the game returned the other 15 days ago
            assert.equal(20, away())
            login(ALT)
            S.serverTime = t + 25 * 86400
            take(MAIN, ORE, 20, { returned = true, subject = "a gift" })
            assert.is_nil(ns.Held.Current(), "the older one is past its time: nothing comes back")
        end)

        it("the newer mail taken first: the older one is still the one on its way (Codex review)", function()
            hold(ORE, 40)
            local function away() return MailworthyDB.held[key(ALT)][MAIN:lower()].items[ORE].away end
            local t = S.serverTime
            ns.Held.Sent({ to = MAIN, attached = { { itemID = ORE, count = 20 } } })
            S.serverTime = t + 20 * 86400
            ns.Held.Sent({ to = MAIN, attached = { { itemID = ORE, count = 20 } } })
            login(MAIN)
            S.serverTime = t + 21 * 86400
            take(ALT, ORE, 20, { subject = BACK, daysLeft = 29 }) -- sent yesterday
            assert.equal(1, #away())
            assert.equal(t, away()[1].at, "the 21 days old one is what is left")
            login(ALT)
            S.serverTime = t + 65 * 86400
            take(MAIN, ORE, 20, { returned = true, subject = "a gift" })
            assert.is_nil(ns.Held.Current(), "and it is past its time: nothing comes back")
        end)

        it("storing on a character this one holds for: gives nothing back, and uses up what was released (Codex review)", function()
            hold(ORE, 20)
            record(MAIN)
            ns.Held.Sent({ to = MAIN, attached = { stored(ORE, 15) } }) -- ALT's own ore, beside what it holds
            assert.equal(20, ns.Held.Current()[ORE].list[1].count, "MAIN's stay MAIN's")
            ns.Held.Release(ORE, true)
            ns.Held.Sent({ to = MAIN, attached = { stored(ORE, 20) } })
            assert.is_nil(ns.Held.Current())
            assert.is_nil(MailworthyDB.held[key(ALT)][MAIN:lower()].items[ORE], "no claim left behind")
            assert.equal(35, units(MailworthyDB.held[key(MAIN)][ALT:lower()].items[ORE].coming))
        end)

        it("which mails store: the bank alt's own subject, numbered or not (pure)", function()
            for _, s in ipairs({ "Mailworthy", "Mailworthy 2/3" }) do assert.is_true(ns.Held.IsDeposit(s), s) end
            for _, s in ipairs({ BACK, "Mailworthy 1/2: Held items", "Mailworthy: returned to you", "ore", "" }) do
                assert.is_false(ns.Held.IsDeposit(s), s)
            end
            assert.is_nil(ns.Held.IsDeposit(nil))
            assert.is_true(ns.Held.IsDeposit(ns.Mailer.Subject({ { attached = {} } }, 1)))
        end)

        it("a character's release is its own: what another stores after it is held (Codex review)", function()
            record(CID)
            hold(ORE, 20)
            hold(ORE, 12, CID)
            ns.Held.Release(ORE, true)
            login(MAIN)
            ns.Held.Sent({ to = ALT, attached = { stored(ORE, 5) } })
            login(ALT)
            take(MAIN, ORE, 5)
            local h = ns.Held.Current()[ORE]
            assert.same({ CID }, h.released)
            assert.equal(1, #h.list)
            assert.equal(5, h.list[1].count)
            put(1, ORE, "Copper Ore", 5)
            put(2, ORE, "Copper Ore", 12)
            local held = 0
            for _, item in ipairs(rows("keep", ORE)) do
                if item.result.heldFor then held = held + item.count end
            end
            assert.equal(5, held)
        end)

        it("given back by any mail to its owner, Blizzard's Send button too, with the ledger off", function()
            hold(ORE, 20)
            ns.HandleSlash("feature ledger off")
            put(1, ORE, "Copper Ore", 12)
            SendMailFrame:Show()
            C_Container.UseContainerItem(0, 1)
            ns.Fire("MAIL_SEND_INFO_UPDATE")
            SendMail(MAIN, "yours", "")
            ns.Fire("MAIL_SEND_SUCCESS")
            assert.equal(8, ns.Held.Current()[ORE].list[1].count)
        end)

        it("damaged saved variables hold nothing and break nothing", function()
            for _, bad in ipairs({ 5, { [key(MAIN)] = 5 }, { [key(MAIN)] = { x = 5 } }, { [key(MAIN)] = { x = { name = "X", items = 5 } } },
                { [key(MAIN)] = { x = { name = "X", items = { [ORE] = 5 } } } },
                { [key(MAIN)] = { x = { items = { [ORE] = { count = 5 } } } } },
                { [key(MAIN)] = { x = { name = {}, items = { [ORE] = { count = 5 } } } } } }) do
                MailworthyDB.held = bad
                put(1, ORE, "Copper Ore", 20)
                assert.is_nil(ns.Held.Current())
                assert.is_true(#ns.Bags.Evaluate().keep + #ns.Bags.Evaluate().mail > 0)
                ns.Held.Took({ sender = "X" }, { itemID = ORE, count = 1 })
                ns.Held.Release(ORE, true)
            end
        end)
    end)

    describe("on the bank alt", function()
        it("stays held for its owner, tagged BH: never AH, a vendor's, or the bank alt's own profession's", function()
            hold(ORE, 20)
            put(1, ORE, "Copper Ore", 20)
            S.professions = { { index = 1, name = "Blacksmithing", rank = 1, maxRank = 75, skillLine = 164 } }
            local item = rows("keep", ORE)[1]
            assert.is_true(ns.Valuation.Is(item.result, ns.Valuation.K.heldFor))
            assert.equal("held for Rettana", item.result.reason)
            assert.equal("here", ns.BankAlt.Verdict(item))
            local text = {}
            for _, l in ipairs(ns.BankAlt.TooltipLines({ result = item.result, advice = "here" }, nil, ns.Config.Values())) do
                text[#text + 1] = l[1]
            end
            assert.truthy(table.concat(text, "\n"):find("Held for Rettana Quilwrit", 1, true))
        end)

        it("more in the bags than was stored: whole stacks up to it are held, the rest follows the normal rule", function()
            hold(ORE, 20)
            put(1, ORE, "Copper Ore", 20)
            put(2, ORE, "Copper Ore", 15)
            local kept = rows("keep", ORE)
            table.sort(kept, function(a) return a.result.heldFor ~= nil end)
            assert.equal(2, #kept)
            local held = kept[1].result.heldFor and kept[1] or kept[2]
            local rest = held == kept[1] and kept[2] or kept[1]
            assert.equal(20, held.count)
            assert.equal(15, rest.count)
            assert.equal("ah", rest.result.route, "the bank alt's own: to sell here")
        end)

        it("two characters' items: each has its own; a stack merged of both is held for both", function()
            hold(ORE, 12)
            record(CID)
            hold(ORE, 8, CID)
            put(1, ORE, "Copper Ore", 12)
            put(2, ORE, "Copper Ore", 8)
            local kept = rows("keep", ORE)
            assert.equal(2, #kept)
            assert.are_not.same(kept[1].result.heldFor, kept[2].result.heldFor)
            WowStub.setBag(0, 2, nil)
            put(1, ORE, "Copper Ore", 20)
            kept = rows("keep", ORE)
            assert.equal(1, #kept)
            assert.is_true(kept[1].result.mixed)
            assert.equal(2, #kept[1].result.heldFor)
            ns.Held.SetBack(true)
            assert.equal(0, #rows("mail", ORE), "never more to one than was theirs")
            assert.equal(1, #rows("keep", ORE))
        end)

        it("a vendor pin made since is the player's later word", function()
            hold(ORE, 20)
            put(1, ORE, "Copper Ore", 20)
            local effective = ns.Pins.Effective
            ns.Pins.Effective = function(id) return id == ORE and "vendor" or effective(id) end
            assert.is_nil(rows("keep", ORE)[1].result.heldFor)
            ns.Pins.Effective = effective
        end)

        it("suggests no binding and isn't sold by the vendor window", function()
            hold(ORE, 20)
            put(1, ORE, "Copper Ore", 20, 1)
            assert.equal(0, #ns.Vendor.Items().sell)
            MailworthyDB.characters[key(CID)] = { name = CID, realm = "Classic Beta PvP", faction = "Alliance", class = "ROGUE",
                level = 20, professions = { { name = "Blacksmithing", skillLine = 164, rank = 5 } } }
            for _, s in ipairs(ns.Routes.Suggestions(ns.Bags.Evaluate(), ALT)) do assert.are_not.equal(CID, s.name) end
        end)
    end)

    describe("the window", function()
        local function open()
            MailFrame:Show()
            SendMailFrame:Show()
            ns.MailWindow.Show("send")
        end

        it("the row's switch: Me puts it on its own rule until Held is pressed, or more is stored here", function()
            hold(ORE, 20)
            put(1, ORE, "Copper Ore", 20)
            open()
            assert.equal("Held", ns.MailWindow.PickText(ORE))
            ns.MailWindow.PickFor(ORE, ns.Routes.MINE):Click()
            assert.equal("Me", ns.MailWindow.PickText(ORE))
            assert.equal("ah", rows("keep", ORE)[1].result.route)
            ns.Fire("MAIL_CLOSED")
            assert.is_nil(rows("keep", ORE)[1].result.heldFor, "remembered past the visit: it is sold after it")
            open()
            ns.MailWindow.PickFor(ORE, ns.Held.KEY):Click()
            assert.equal("Held", ns.MailWindow.PickText(ORE))
            ns.MailWindow.PickFor(ORE, ns.Routes.MINE):Click()
            login(MAIN)
            ns.Held.Sent({ to = ALT, attached = { stored(ORE, 5) } })
            login(ALT)
            take(MAIN, ORE, 5)
            assert.is_nil(ns.Held.Current()[ORE].released)
            assert.equal(5, ns.Held.Current()[ORE].list[1].count, "what was released is this character's own")
        end)

        it("says what it holds and for whom; Send back is off at every visit", function()
            hold(ORE, 20)
            put(1, ORE, "Copper Ore", 20)
            open()
            local UI = ns.MailWindow
            assert.equal("Holding 1 stack for Rettana", UI.HeldText(UI.HeldCounts(UI.Result())))
            assert.is_true(_G.MailworthyMailSendBack:IsShown())
            _G.MailworthyMailSendBack:Click()
            assert.equal("Going back: 1 stack to Rettana", UI.HeldText(UI.HeldCounts(UI.Result())))
            assert.equal(MAIN, rows("mail", ORE)[1].result.to)
            ns.Fire("MAIL_CLOSED")
            assert.is_false(ns.Held.SendingBack())
            assert.equal(0, #rows("mail", ORE))
        end)

        it("no notice when nothing is held, or with the feature off", function()
            hold(ORE, 20)
            open()
            assert.is_false(_G.MailworthyMailSendBack:IsShown(), "not in the bags")
            put(1, ORE, "Copper Ore", 20)
            ns.HandleSlash("feature held off")
            ns.MailWindow.Refresh()
            assert.is_false(_G.MailworthyMailSendBack:IsShown())
            assert.is_nil(rows("keep", ORE)[1].result.heldFor)
        end)

        it("the tooltips: what Held means, that it is remembered, and Square's line", function()
            hold(ORE, 20)
            put(1, ORE, "Copper Ore", 20)
            local item = rows("keep", ORE)[1]
            local lines = table.concat(ns.MailWindow.PickLines(item, false, false), "\n")
            assert.truthy(lines:find("> Held: it stays for Rettana Quilwrit until Send back", 1, true), lines)
            assert.truthy(lines:find("Remembered on this character", 1, true), lines)
            local where, _, square = ns.MailWindow.TooltipLines(item, true, true, ALT, false)
            assert.truthy(where:find("held for Rettana Quilwrit", 1, true))
            assert.truthy(square:find("Me: remembered on this character.", 1, true), square)
        end)

        it("four owners: two names and how many more, on one line", function()
            local n = { stay = 5, back = 0, mixed = 0, names = { "Ann", "Bob", "Cid", "Dee" } }
            assert.equal("Holding 5 stacks for Ann and Bob +2", ns.MailWindow.HeldText(n))
        end)
    end)

    -- Operator, 2026-12-28: "If im dragging it to a column please dont block me": what is put on the "to be sold" half
    -- of the bank alt's board past a binding naming this character isn't mailed straight back by it.
    describe("sent here to be sold", function()
        local function forSale(id, count)
            login(MAIN)
            ns.Held.Sent({ to = ALT, attached = { { itemID = id, count = count,
                item = { link = WowStub.link(id, "Copper Ore"),
                    result = { action = "mail", route = "ah", moved = ns.Moves.SELL } } } } })
            login(ALT)
            ns.Routes.Add(MAIN, 164)
            take(MAIN, id, count, { name = "Copper Ore" })
        end
        local function sale(id)
            local h = ns.Held.Current()
            return h and h[id] and h[id].sale or 0
        end

        it("only what the player put there is", function()
            local sells = ns.Held.Sells
            assert.is_true(sells({ action = "mail", route = "ah", moved = "sell" }))
            assert.is_false(sells({ action = "mail", route = "ah" }), "its own rule")
            assert.is_false(sells({ action = "mail", route = "ah", sell = true, picked = true }), "the list's AH")
            assert.is_false(sells({ action = "mail", route = "bank", moved = "hold" }))
            assert.is_false(sells({ action = "mail", route = "friend", moved = "person", to = MAIN }))
            assert.is_false(sells(nil))
        end)

        it("stays for the auction house, whole stacks and no more than was sent; the rest follows its binding", function()
            forSale(ORE, 20)
            assert.equal(20, sale(ORE))
            assert.same({}, ns.Held.Current()[ORE].list, "not held for anybody")
            put(1, ORE, "Copper Ore", 20, 40)
            put(2, ORE, "Copper Ore", 15, 40)
            local mail, keep = rows("mail", ORE), rows("keep", ORE)
            assert.equal(1, #mail)
            assert.equal(15, mail[1].count)
            assert.equal(MAIN, mail[1].result.to)
            assert.equal(1, #keep)
            assert.equal(20, keep[1].count)
            assert.equal("ah", keep[1].result.route)
            assert.truthy(ns.Held.Describe():find("1 to be sold here", 1, true))
        end)

        it("its tag and tooltip say so; its row's switch sends it on, which counts it off", function()
            forSale(ORE, 20)
            put(1, ORE, "Copper Ore", 20, 40)
            local tagged = ns.Bags.Evaluate(ns.BankAlt.Settings())
            local item
            for _, it in ipairs(tagged.mail) do if it.itemID == ORE then item = it end end
            assert.equal("ah", ns.BankAlt.Verdict(item))
            item.advice = "ah"
            local text = {}
            for i, line in ipairs(ns.BankAlt.TooltipLines(item, nil, tagged.settings)) do text[i] = tostring(line[1]) end
            assert.truthy(table.concat(text, "|"):find("You sent it here to be sold", 1, true), table.concat(text, "|"))
            local row = rows("keep", ORE)[1]
            assert.equal(ns.Routes.MINE, row.pickState)
            ns.Routes.Choose(row, ns.Routes.Key(164, MAIN), "spec")
            row = rows("mail", ORE)[1]
            assert.equal(MAIN, row.result.to)
            ns.Held.Sent({ to = MAIN, attached = { { itemID = ORE, count = 20, item = row } } })
            assert.equal(0, sale(ORE))
        end)

        it("held and for sale at once: each its own stacks, and a mail of one doesn't count off the other", function()
            forSale(ORE, 20)
            login(MAIN)
            ns.Held.Sent({ to = ALT, attached = { stored(ORE, 15) } })
            login(ALT)
            take(MAIN, ORE, 15)
            assert.equal(20, sale(ORE))
            assert.equal(15, ns.Held.Current()[ORE].list[1].count)
            put(1, ORE, "Copper Ore", 20, 40)
            put(2, ORE, "Copper Ore", 15, 40)
            local held, sell
            for _, r in ipairs(rows("keep", ORE)) do if r.forSale then sell = r else held = r end end
            assert.equal(15, held.count)
            assert.same({ MAIN }, held.result.heldFor)
            ns.Held.Sent({ to = MAIN, attached = { { itemID = ORE, count = 20, item = sell } } })
            assert.equal(0, sale(ORE))
            assert.equal(15, ns.Held.Current()[ORE].list[1].count)
        end)

        it("a lock and a vendor pin win; so does Return to sender", function()
            forSale(ORE, 20)
            put(1, ORE, "Copper Ore", 20, 40)
            ns.Locks.ToggleItem(ORE, "x", "spec")
            assert.equal("locked", rows("keep", ORE)[1].result.kind)
            ns.Locks.ToggleItem(ORE, "x", "spec")
            ns.Pins.Set(ORE, "x", ns.Pins.VENDOR, "spec")
            assert.is_true(rows("keep", ORE)[1].result.vendorPin)
            ns.Pins.Set(ORE, "x", ns.Pins.BANK, "spec")
            assert.equal("ah", rows("keep", ORE)[1].result.route, "the later word than a pin to bank")
            ns.Returns.Set(true)
            local row = rows("mail", ORE)[1]
            assert.equal(MAIN, row.result.to)
            ns.Held.Sent({ to = MAIN, attached = { { itemID = ORE, count = 20, item = row } } })
            assert.equal(0, sale(ORE), "and what went back is for sale here no more")
        end)

        it("an auction of it sold counts it off; after 30 days what is left follows its own rule", function()
            forSale(ORE, 20)
            _G.AUCTION_EXPIRED_MAIL_SUBJECT = "Auction expired: %s"
            put(1, ORE, "Copper Ore", 20, 40)
            local info = _G.GetItemInfo
            _G.GetItemInfo = function() end -- the client may not have its data: the name was kept (Codex review)
            finally(function() _G.GetItemInfo, _G.AUCTION_EXPIRED_MAIL_SUBJECT = info, nil end)
            ns.Auctions.Record(ns.Auctions.EXPIRED, "Copper Ore", 5)
            ns.Auctions.Record(ns.Auctions.SOLD, "Tin Ore", 5)
            assert.equal(20, sale(ORE))
            ns.Auctions.Record(ns.Auctions.SOLD, "Copper Ore", 5)
            assert.equal(15, sale(ORE))
            _G.GetItemInfo = info
            S.serverTime = S.serverTime + 31 * 86400
            assert.equal(0, sale(ORE))
            assert.equal(MAIN, rows("mail", ORE)[1].result.to)
        end)

        it("with the feature off nothing is kept for sale", function()
            forSale(ORE, 20)
            put(1, ORE, "Copper Ore", 20, 40)
            ns.HandleSlash("feature held off")
            local row = rows("mail", ORE)[1]
            assert.equal(MAIN, row.result.to)
            -- What went while it was off is for sale no more once it is on again (Codex review, 2026-12-28).
            ns.Held.Sent({ to = MAIN, attached = { { itemID = ORE, count = 20, item = row } } })
            ns.HandleSlash("feature held on")
            assert.equal(0, sale(ORE))
        end)
    end)

    -- Codex review, 2026-12-28.
    describe("another character's stack", function()
        local function count(name, id)
            local e = MailworthyDB.held[key(ALT)][ns.Util.NameKey(name)].items[id]
            return e and e.count or 0
        end
        before_each(function()
            hold(ORE, 20)
            login(CID)
            ns.Held.Sent({ to = ALT, attached = { stored(ORE, 20) } })
            login(ALT)
            record(CID)
            take(CID, ORE, 20)
        end)

        it("put on somebody else's board is counted off its owner, not off who gets it", function()
            assert.same({ 20, 20 }, { count(MAIN, ORE), count(CID, ORE) })
            ns.Held.Sent({ to = CID, attached = { { itemID = ORE, count = 20,
                item = { heldOf = { MAIN }, result = { action = "mail", route = "friend", to = CID, moved = "person" } } } } })
            assert.same({ 0, 20 }, { count(MAIN, ORE), count(CID, ORE) })
        end)

        it("of the two in one stack: first what is held for who gets it, the rest off the other", function()
            ns.Held.Sent({ to = CID, attached = { { itemID = ORE, count = 30,
                item = { heldOf = { MAIN, CID }, result = { action = "mail", route = "friend", to = CID, moved = "person" } } } } })
            assert.same({ 10, 0 }, { count(MAIN, ORE), count(CID, ORE) })
        end)

        it("sold to a vendor is held for its owner no more", function()
            ns.Held.Vendored({ itemID = ORE, count = 20, heldOf = { MAIN } })
            assert.same({ 0, 20 }, { count(MAIN, ORE), count(CID, ORE) })
            ns.Held.Vendored({ itemID = ORE, count = 20 })
            assert.equal(20, count(CID, ORE), "one that was nobody's")
        end)
    end)

    -- Codex review, 2026-12-29 (Held.Claim: taken out of this bank to go back to who mailed it).
    describe("claimed for who mailed it", function()
        local function entry(name, id)
            local rec = MailworthyDB.held[key(ALT)][ns.Util.NameKey(name)]
            return rec and rec.items[id]
        end
        local function sale(name, id)
            local out = {}
            for i, m in ipairs(entry(name, id) and entry(name, id).sale or {}) do out[i] = m.count .. "@" .. m.at .. (m.name or "") end
            return table.concat(out, " ")
        end
        local function give(name, id, n)
            ns.Held.Sent({ to = name, attached = { { itemID = id, count = n,
                item = { heldOf = { name }, result = { action = "mail", route = "held", to = name } } } } })
        end
        before_each(function()
            login(ALT)
            record(CID)
            local by = ns.Util.Store(ns.Util.Store(MailworthyDB, "held", key(ALT)), ns.Util.NameKey(MAIN))
            local now = ns.Util.Now()
            by.name = MAIN
            by.items = { [ORE] = { count = 0, sale = { { count = 2, at = now - 50, name = "Copper Ore" },
                { count = 5, at = now - 20, name = "Copper Ore" } } } }
        end)

        it("what was here to be sold is to be sold no more, and once mailed back nothing is", function()
            ns.Held.Claim(ORE, MAIN, 7)
            assert.equal(7, entry(MAIN, ORE).count)
            assert.equal("", sale(MAIN, ORE))
            give(MAIN, ORE, 7)
            assert.is_nil(ns.Held.Current(), "the next ones bought are neither held nor for sale here")
        end)

        it("part of it, and Undo: for sale as before, the oldest first", function()
            local before = sale(MAIN, ORE)
            local back = ns.Held.Claim(ORE, MAIN, 4)
            assert.equal(3, units(entry(MAIN, ORE).sale))
            back()
            assert.equal(0, entry(MAIN, ORE).count)
            assert.equal(7, units(entry(MAIN, ORE).sale))
            assert.equal(before:match("^2@(%d+)"), sale(MAIN, ORE):match("^2@(%d+)"))
        end)

        it("Undo after a part of it was mailed back gives only the rest back", function()
            local back = ns.Held.Claim(ORE, MAIN, 7)
            give(MAIN, ORE, 5)
            back()
            assert.equal(0, entry(MAIN, ORE).count)
            assert.equal(2, units(entry(MAIN, ORE).sale))
        end)

        it("Undo puts back who stored it last, too", function()
            local now = ns.Util.Now()
            local function set(name, at)
                local by = ns.Util.Store(ns.Util.Store(MailworthyDB, "held", key(ALT)), ns.Util.NameKey(name))
                by.name, by.items = name, { [ORE] = { count = 5, at = at } }
            end
            set(MAIN, now - 90)
            set(CID, now - 10)
            assert.equal(CID, ns.Held.Current()[ORE].list[1].to)
            local back = ns.Held.Claim(ORE, MAIN, 3)
            assert.equal(MAIN, ns.Held.Current()[ORE].list[1].to)
            back()
            assert.equal(CID, ns.Held.Current()[ORE].list[1].to)
            assert.same({ count = 5, at = now - 90 }, entry(MAIN, ORE))
        end)
    end)

    it("Return to sender takes held stacks back too, and nothing is owed twice", function()
        hold(ORE, 20)
        put(1, ORE, "Copper Ore", 20)
        put(2, ORE, "Copper Ore", 20)
        put(3, WOOL, "Wool Cloth", 5)
        ns.Returns.Set(true)
        local back = rows("mail", ORE)
        assert.equal(1, #back, "20 were mailed here: 20 go back, not 40")
        assert.equal(20, back[1].count)
        assert.equal(MAIN, back[1].result.to)
        ns.Held.Sent({ to = MAIN, attached = { { itemID = ORE, count = 20, item = back[1] } } })
        assert.is_nil(ns.Held.Current())
    end)
end)
