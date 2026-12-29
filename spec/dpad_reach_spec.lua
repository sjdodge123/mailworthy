-- The D-pad reaches every button of every view, and never leaves the highlight stuck: from the
-- top-left start each button is a chain of D-pad presses away, and from each button there is a
-- way back (no dead end). Nav's direction search runs over real positions here: the stub solves
-- the windows' SetPoint / SetSize anchors (WowStub.state.layout), so a button placed where no
-- direction leads to it fails this spec before it fails a player with a controller.
local loadAddon = require("spec.support.load_addon")

local BOB = "Bob Surname"
local ENCHANTING = 333

-- Windows walked by the specs below (by name), so the last one can check none was left out.
local walked = {}

describe("D-pad reach in every view", function()
    local ns, watcher
    local function tick() watcher.scripts.OnUpdate(watcher, 0.2) end

    --- Every button the D-pad can't get to from the top-left one, and every one it can't get
    --- back from; both empty when the view is fully navigable.
    local function walk()
        local candidates = ns.Nav.Candidates()
        local function name(c) return c.button:GetName() or "?" end
        local function reach(from)
            local seen, queue = { [from] = true }, { from }
            while #queue > 0 do
                local c = table.remove(queue, 1)
                for _, dir in ipairs({ "up", "down", "left", "right" }) do
                    local n = ns.Nav.Pick(c, candidates, dir)
                    if n and not seen[n] then seen[n], queue[#queue + 1] = true, n end
                end
            end
            return seen
        end
        local start = ns.Nav.TopLeft(candidates)
        local fromStart = reach(start)
        local unreachable, stuck = {}, {}
        for _, c in ipairs(candidates) do
            if not fromStart[c] then unreachable[#unreachable + 1] = name(c) end
            if not reach(c)[start] then stuck[#stuck + 1] = name(c) end
        end
        table.sort(unreachable)
        table.sort(stuck)
        return candidates, unreachable, stuck
    end

    local function assertNavigable(view, atLeast)
        local root = ns.Nav.Root()
        walked[root and root:GetName() or "?"] = true
        local candidates, unreachable, stuck = walk()
        assert.truthy(#candidates >= atLeast, view .. ": only " .. #candidates .. " buttons")
        local spots = {}
        for _, c in ipairs(candidates) do spots[c.x .. "," .. c.y] = true end
        local distinct = 0
        for _ in pairs(spots) do distinct = distinct + 1 end
        assert.truthy(distinct > #candidates / 2, view .. ": the layout wasn't solved")
        assert.same({}, unreachable, view .. ": the D-pad never gets to " .. table.concat(unreachable, ", "))
        assert.same({}, stuck, view .. ": no way back from " .. table.concat(stuck, ", "))
        -- No two buttons of the view overlap (Codex review, 2026-11-15: the friends window's Guild... ran
        -- 26 px into Mail ledger..., so a click on one could press the other).
        local overlaps = {}
        for i, a in ipairs(candidates) do
            for j = i + 1, #candidates do
                local b = candidates[j]
                local aw, ah = a.button:GetWidth() or 0, a.button:GetHeight() or 0
                local bw, bh = b.button:GetWidth() or 0, b.button:GetHeight() or 0
                if math.abs(a.x - b.x) * 2 < aw + bw - 0.5 and math.abs(a.y - b.y) * 2 < ah + bh - 0.5 then
                    overlaps[#overlaps + 1] = (a.button:GetName() or "?") .. " / " .. (b.button:GetName() or "?")
                end
            end
        end
        table.sort(overlaps)
        assert.same({}, overlaps, view .. ": buttons overlap: " .. table.concat(overlaps, ", "))
    end

    before_each(function()
        ns = loadAddon()
        WowStub.state.layout = true
        _G.Minimap = WowStub.newWidget("Frame", "Minimap")
        WowStub.state.guild = { clubId = 3, name = "Bank Of Azeroth", rank = 0, members = {
            { name = BOB, rank = 3, level = 30, online = true, professions = { ENCHANTING } },
            { name = "Ann Other", rank = 2, level = 20, online = true, professions = { 197 } },
            { name = "Rettana Quilwrit", rank = 0, online = true },
        } }
        WowStub.state.gamepadUI = true
        ns.Fire("PLAYER_LOGIN")
        MailworthyDB.characters[ns.Characters.Key("Roknua Themicrulah", "Classic Beta PvP", "Alliance")] = {
            name = "Roknua Themicrulah", realm = "Classic Beta PvP", faction = "Alliance", class = "WARRIOR", level = 8,
        }
        ns.Config.SetBankAlt("Roknua Themicrulah")
        watcher = _G.MailworthyPadWatcher
        for slot, it in ipairs({ { 2770, "Copper Ore" }, { 2589, "Linen Cloth" }, { 2592, "Wool Cloth" },
            { 2835, "Rough Stone" }, { 4306, "Silk Cloth" }, { 2318, "Light Leather" } }) do
            WowStub.setBag(0, slot, WowStub.item(it[1], it[2], { count = 10, sell = 5 }))
        end
        -- (no vendor buys a Hearthstone: with the stub's default price it would be a soulbound V item,
        -- which the vendor dock lists since 2026-12-10)
        WowStub.setBag(0, 7, WowStub.item(6948, "Hearthstone", { bound = true, sell = 0 }))
    end)

    after_each(function()
        _G.Minimap = nil
        for _, line in ipairs(ns.Log.Lines()) do assert.is_nil(line:find("error", 1, true), line) end
    end)

    it("the mailbox window, without and with bindings", function()
        MailFrame:Show()
        SendMailFrame:Show()
        WowStub.state.activeFrame = MailFrame
        ns.MailWindow.Show("send")
        tick()
        assertNavigable("mailbox window", 4)
        ns.Routes.Add(BOB, ENCHANTING)
        ns.Routes.Add("Ann Other", 197)
        ns.MailWindow.Refresh()
        assertNavigable("mailbox window with bindings", 8)
        -- Row picks (2026-11-14): a button on Mailing rows (Strange Dust to Bob) and on Staying rows
        -- (cloth this character's Tailoring keeps, which Ann's binding could take).
        local professions = WowStub.state.professions
        WowStub.state.professions = { { index = 1, name = "Tailoring", rank = 1, maxRank = 75, skillLine = 197 } }
        WowStub.setBag(0, 8, WowStub.item(10940, "Strange Dust", { count = 10, sell = 2, class = 7, subclass = 12 }))
        WowStub.setBag(0, 9, WowStub.item(4338, "Mageweave Cloth", { count = 10, sell = 25, class = 7, subclass = 5 }))
        ns.MailWindow.Refresh()
        assert.truthy(ns.MailWindow.PickFor(10940), "a Mailing row's pick button")
        assert.truthy(ns.MailWindow.PickFor(4338), "a Staying row's pick button")
        assertNavigable("mailbox window, pick buttons on both lists", 10)
        -- One D-pad stop per row (UX review U4): Square picks on the row, the button is for the mouse.
        for _, c in ipairs(ns.Nav.Candidates()) do
            local name = tostring(c.button:GetName())
            assert.is_nil(name:find("Pick%d"), "a pick button is a D-pad stop: " .. name)
        end
        assert.truthy(ns.MailWindow.RowFor(10940) and ns.MailWindow.RowFor(4338))
        -- A banked row's Alt saved (2026-11-29): the line under the lists, with the whole profession and Undo.
        ns.MailWindow.PickFor(4338, ns.Routes.ALT):Click()
        tick()
        assert.is_true(_G.MailworthyMailFlipAll:IsVisible(), "All Tailoring: Alt")
        assert.is_true(_G.MailworthyMailFlipUndo:IsVisible())
        assertNavigable("mailbox window, a saved Here | Alt with its line", 12)
        _G.MailworthyMailFlipAll:Click()
        tick()
        assert.is_false(_G.MailworthyMailFlipAll:IsVisible(), "pressed: only Undo is left")
        assertNavigable("mailbox window, the whole profession set from the row", 11)
        _G.MailworthyMailFlipUndo:Click()
        _G.MailworthyMailFlipUndo:Click()
        tick()
        assert.is_false(_G.MailworthyMailFlipUndo:IsVisible(), "undone twice: the line is gone")
        WowStub.state.professions = professions
        WowStub.setBag(0, 8, nil)
        WowStub.setBag(0, 9, nil)
        for slot = 1, 16 do -- more than a page of rows: the page buttons show
            WowStub.setBag(1, slot, WowStub.item(3000 + slot, "Thing " .. slot, { count = 1, sell = 5 }))
        end
        WowStub.state.numSlots[1] = 16
        ns.MailWindow.Refresh()
        assert.is_true(_G.MailworthyMailPage:IsVisible(), "the Mailing list's page button")
        assert.is_true(_G.MailworthyMailPageBack:IsVisible(), "and its way back")
        assertNavigable("mailbox window, several pages", 11)
        -- No bank alt: Choose bank alt... sits on the To line.
        ns.Config.ClearBankAlt()
        ns.MailWindow.Refresh()
        assert.is_true(_G.MailworthyMailChooseAlt:IsVisible())
        assertNavigable("mailbox window, no bank alt", 5)
        ns.Routes.Remove(ns.Routes.List()[1].key)
        ns.Routes.Remove(ns.Routes.List()[1].key)
        ns.MailWindow.Refresh()
        assert.is_true(_G.MailworthyMailChooseAlt:IsVisible())
        assertNavigable("mailbox window, no bank alt, no bindings", 3)
    end)

    describe("the Leather board (the mailbox window's other face; switch leatherBoard)", function()
        local B
        local function board(o)
            o = o or {}
            ns = loadAddon({ db = { features = { leatherBoard = true } } })
            WowStub.state.layout = true
            WowStub.state.gamepadUI = true
            ns.Fire("PLAYER_LOGIN")
            ns.Config.SetBankAlt("Roknua Themicrulah")
            watcher, B = _G.MailworthyPadWatcher, ns.Board.shared
            WowStub.state.numSlots[1], WowStub.state.numSlots[2] = 16, 16
            for i = 1, o.items or 4 do
                WowStub.setBag(i > 16 and 2 or 1, (i - 1) % 16 + 1,
                    WowStub.item(3000 + i, "Ore " .. i, { count = 5, sell = 5, class = 7, subclass = 7 }))
            end
            for i = 1, o.junk or 2 do
                WowStub.setBag(0, i, WowStub.item(4000 + i, "Pelt " .. i, { quality = 0, sell = 12, class = 15 }))
            end
            for i = 1, o.friends or 0 do ns.Routes.Add("Friend" .. string.char(64 + i) .. " Surname", ENCHANTING) end
            MailFrame:Show()
            SendMailFrame:Show()
            WowStub.state.activeFrame = MailFrame
            ns.MailWindow.Show("send")
            for i = 1, o.sent or 0 do -- one item each, so each has a board
                for _, it in ipairs(ns.MailWindow.Result().mail) do
                    if it.itemID == 3000 + i then
                        ns.Moves.Set({ it }, { kind = ns.Moves.PERSON, to = "Friend" .. string.char(64 + i) .. " Surname" }, "x")
                    end
                end
                ns.MailWindow.Refresh()
            end
            tick()
            assert.is_true(ns.Board.Showing())
        end

        it("the bank alt alone, starting on its first item", function()
            board()
            assertNavigable("board", 8)
            assert.equal(B.cards[1].button, ns.Nav.Current())
        end)

        it("nothing in the bags", function()
            board({ items = 0, junk = 0 })
            assertNavigable("board, empty", 4)
        end)

        it("one player, two, three; pages of items", function()
            for n = 1, 3 do
                board({ items = 20, junk = 14, friends = n, sent = n })
                assertNavigable("board with " .. n .. " players", 20)
            end
        end)

        it("more players than one page holds: each page", function()
            board({ items = 14, friends = 9, sent = 9 })
            assert.is_true(_G.MailworthyBoardMore:IsVisible())
            assertNavigable("board, 9 players", 20)
            _G.MailworthyBoardMore:Click()
            ns.Nav.Revalidate()
            assertNavigable("board, 9 players, the second page", 10)
        end)

        it("a skipped player and a skipped bank alt; what waits in the list; Undo and Always after a move", function()
            board({ friends = 2, sent = 2 })
            _G.MailworthyBoard1Skip:Click()
            assertNavigable("board, bank alt skipped", 8)
            _G.MailworthyBoard1Skip:Click()
            _G.MailworthyBoard2Skip:Click()
            assertNavigable("board, a player skipped", 8)
            local function none() end
            ns.MailWindow.shared.Notices = function()
                return { { key = "a", text = "One?", buttons = { { text = "Here", press = none }, { text = "Alt", press = none },
                    { text = "Off", press = none } } }, { key = "b", text = "Two.", buttons = {} },
                    { key = "c", text = "3", buttons = {} } }
            end
            ns.MailWindow.Refresh()
            ns.Nav.Select(B.cards[1].button)
            ns.Board.PadSquare()
            ns.Nav.Press()
            assert.is_true(_G.MailworthyBoardUndo:IsVisible())
            assertNavigable("board with a notice, after a move", 14)
        end)

        it("several items picked, then in hand; the question Always asks", function()
            board({ items = 14, friends = 2, sent = 2 })
            for i = 1, 3 do
                ns.Nav.Select(B.cards[i].button)
                ns.Board.PadHold()
            end
            assert.is_true(_G.MailworthyBoardMovePicked:IsVisible())
            assertNavigable("board, three picked", 20)
            ns.Board.PadSquare()
            assertNavigable("board, three in hand", 4)
            ns.Nav.Press()
            ns.Nav.Revalidate()
            assert.is_true(_G.MailworthyBoardAlways:IsVisible())
            assertNavigable("board, after several moved", 14)
            _G.MailworthyBoardAlways:Click()
            ns.Nav.Revalidate()
            assertNavigable("board, after Always", 14)
        end)

        it("the cog's panel: every button on it, and nothing behind it", function()
            board({ friends = 2, sent = 2 })
            ns.Routes.Add("FriendA Surname", 171)
            ns.MailWindow.Refresh()
            _G.MailworthyBoard2Options:Click()
            assertNavigable("the cog's panel", 6)
            _G.MailworthyBoardPopShade:Click()
            _G.MailworthyBoard1Options:Click()
            assertNavigable("the bank alt's panel", 2)
        end)

        it("Ideas for a player owed: the panel with each idea's buttons", function()
            board({ friends = 1 })
            ns.Ledger.Store().players["bob surname"] = { name = BOB, received = 10000, sent = 0, inItems = {}, outItems = {}, at = 1 }
            MailworthyDB.tierCheck = { [ns.Characters.Key(ns.Characters.Current())] = { [186] = { rank = 100,
                crafts = { [5763] = { recipe = "Woolen Bag", reagents = { [2589] = 3 } } } } } }
            ns.Comms.Hear(BOB, ns.Paybacks.EncodeNeeds(BOB, ns.PlayerName(), WowStub.state.serverTime,
                { level = 24, bags = { 6, 6, 6, 6 } }), "WHISPER")
            WowStub.setBag(0, 8, WowStub.item(5763, "Woolen Bag", { class = 1, subclass = 0, sell = 50 }))
            WowStub.state.tooltipLines[5763] = { "8 Slot Bag" }
            ns.MailWindow.Refresh()
            tick()
            local ideas
            for _, b in ipairs(ns.Nav.Candidates()) do
                local text = b.button.GetText and b.button:GetText() or ""
                if text:find("^Ideas") then ideas = b.button end
            end
            assertNavigable("board, something to pay back", 9)
            assert(ideas, "Ideas on the line at the top"):Click()
            ns.Nav.Revalidate()
            assertNavigable("board, payback ideas open", 2)
        end)

        it("what this character banks: the Bank shelf's button to the bank alt, on the shelf and with it opened", function()
            board({ items = 14 })
            WowStub.state.professions = { { index = 1, name = "Blacksmithing", rank = 1, maxRank = 75, skillLine = 164 } }
            ns.Fire("SKILL_LINES_CHANGED")
            ns.MailWindow.Refresh()
            tick()
            assert.is_true(B.toAlt:IsVisible())
            assertNavigable("board, all of the Bank shelf to the alt", 10)
            ns.Board.Open("bank")
            tick()
            assert.is_true(B.toAlt:IsVisible())
            assertNavigable("board, the Bank shelf opened", 14)
        end)

        it("an item in hand: only the places it can go, the players without a board, More and Cancel", function()
            board({ items = 14, friends = 9, sent = 2 })
            ns.Nav.Select(B.cards[1].button)
            ns.Board.PadSquare()
            assert.is_true(ns.Board.Carrying())
            assert.is_true(_G.MailworthyBoardMorePeople:IsVisible())
            assertNavigable("board, an item in hand", 10)
            _G.MailworthyBoardMorePeople:Click()
            assertNavigable("board, an item in hand, more players", 8)
        end)

        it("a board opened, two side by side, and an item in hand there", function()
            board({ items = 12, friends = 5, sent = 5 })
            ns.Nav.Select(B.cards[1].button)
            ns.Board.PadOpen()
            assert.is_true(_G.MailworthyBoardBig1:IsVisible())
            assertNavigable("one board opened", 16)
            _G.MailworthyBoardRail1:Click()
            assert.is_true(_G.MailworthyBoardBig2:IsVisible())
            assertNavigable("two boards side by side", 16)
            ns.Nav.Select(B.cards[1].button)
            ns.Board.PadSquare()
            assertNavigable("two boards side by side, an item in hand", 9)
        end)

        it("the bank alt's own mailbox: its list, who it holds things for, Send back, an item in hand", function()
            for _, back in ipairs({ false, true }) do
                board({ items = 12, friends = 1, sent = 1 })
                ns.Config.SetBankAlt(ns.PlayerName())
                local me = ns.Characters.Key(ns.Characters.Current())
                MailworthyDB.held = { [me] = {} }
                for i, name in ipairs({ "Ann Ember", "Cid Ember" }) do
                    MailworthyDB.characters[ns.Characters.Key(name, "Classic Beta PvP", "Alliance")] = { name = name,
                        realm = "Classic Beta PvP", faction = "Alliance", class = "MAGE", level = 30 }
                    MailworthyDB.held[me][name:lower()] = { name = name, items = { [3010 + i] = { count = 5, at = 1 } } }
                end
                ns.Bags.InputsChanged("spec")
                ns.MailWindow.Refresh()
                if back then _G.MailworthyBoardSendBack:Click() end
                tick()
                assert.is_true(_G.MailworthyBoardSendBack:IsVisible())
                assertNavigable("the bank alt's boards" .. (back and ", Send back on" or ""), 12)
                ns.Nav.Select(B.cards[1].button)
                ns.Board.PadSquare()
                assertNavigable("the bank alt's boards, an item in hand", 7)
            end
        end)

        it("Up from the top lands on Send, Down from the bottom leads back", function()
            board({ friends = 1, sent = 1 })
            local candidates = ns.Nav.Candidates()
            ns.Nav.Select(ns.Nav.TopLeft(candidates).button)
            ns.Nav.Move("up")
            assert.equal(_G.MailworthyBoardSend, ns.Nav.Current())
        end)

        it("the list again, with its Board button", function()
            board()
            _G.MailworthyBoardList:Click()
            tick()
            assert.is_true(_G.MailworthyMailBoard:IsVisible())
            assertNavigable("list with a Board button", 6)
        end)
    end)

    it("the mailbox window asking about a barely trained profession: Here, Alt, Off", function()
        WowStub.state.professions = { { index = 1, name = "First Aid", rank = 5, maxRank = 75, skillLine = 129 } }
        WowStub.setBag(0, 2, WowStub.item(2589, "Linen Cloth", { count = 10, sell = 5, class = 7, subclass = 5 }))
        MailFrame:Show()
        SendMailFrame:Show()
        WowStub.state.activeFrame = MailFrame
        ns.MailWindow.Show("send")
        tick()
        for _, mode in ipairs({ "Here", "Alt", "Off" }) do assert.is_true(_G["MailworthyMailAsk" .. mode]:IsVisible(), mode) end
        assertNavigable("mailbox window with the profession question", 6)
        ns.Routes.Add(BOB, ENCHANTING)
        ns.MailWindow.Refresh()
        assertNavigable("mailbox window with the profession question and a binding", 8)
    end)

    it("the mailbox window holding another character's items: Send back, off and on", function()
        local me = ns.Characters.Key(ns.Characters.Current())
        MailworthyDB.characters[ns.Characters.Key("Sadie Ember", "Classic Beta PvP", "Alliance")] = {
            name = "Sadie Ember", realm = "Classic Beta PvP", faction = "Alliance", class = "MAGE", level = 30 }
        MailworthyDB.held = { [me] = { ["sadie ember"] = { name = "Sadie Ember", items = { [2592] = { count = 10, at = 1 } } } } }
        WowStub.setBag(0, 3, WowStub.item(2592, "Wool Cloth", { count = 10, sell = 5, class = 7, subclass = 5 }))
        MailFrame:Show()
        SendMailFrame:Show()
        WowStub.state.activeFrame = MailFrame
        ns.MailWindow.Show("send")
        tick()
        assert.is_true(_G.MailworthyMailSendBack:IsVisible())
        assertNavigable("mailbox window with Send back", 4)
        _G.MailworthyMailSendBack:Click()
        assert.is_true(ns.Widgets.IsToggled(_G.MailworthyMailSendBack))
        assertNavigable("mailbox window with Send back on", 4)
    end)

    it("the mailbox window with an own-crafter offer: Bind and Not for <name>", function()
        MailworthyDB.characters[ns.Characters.Key("Sadie Ember", "Classic Beta PvP", "Alliance")] = {
            name = "Sadie Ember", realm = "Classic Beta PvP", faction = "Alliance", class = "MAGE", level = 30,
            professions = { { name = "Tailoring", skillLine = 197, rank = 60 } },
        }
        WowStub.setBag(0, 3, WowStub.item(2592, "Wool Cloth", { count = 10, sell = 5, class = 7, subclass = 5 }))
        MailFrame:Show()
        SendMailFrame:Show()
        WowStub.state.activeFrame = MailFrame
        ns.MailWindow.Show("send")
        tick()
        assert.is_true(_G.MailworthyMailOfferBind:IsVisible(), "the offer shows (cloth for this account's tailor)")
        assert.is_true(_G.MailworthyMailOfferNot:IsVisible())
        assertNavigable("mailbox window with an offer", 6)
        ns.Routes.Add(BOB, ENCHANTING)
        ns.MailWindow.Refresh()
        assert.is_true(_G.MailworthyMailOfferBind:IsVisible())
        assertNavigable("mailbox window with an offer and a binding", 8)
    end)

    -- Suggested bindings (operator, 2026-11-22): one line for one suggestion, a heading (Fold, More,
    -- Not now) over up to three rows for several, the heading alone when folded.
    it("the mailbox window with suggestions: one line, several with More, folded", function()
        local function alt(name, skillLine, profession)
            MailworthyDB.characters[ns.Characters.Key(name, "Classic Beta PvP", "Alliance")] = {
                name = name, realm = "Classic Beta PvP", faction = "Alliance", class = "MAGE", level = 30,
                professions = { { name = profession, skillLine = skillLine, rank = 30 } },
            }
        end
        WowStub.state.group = { members = { { name = "Ann Other", online = true } } }
        WowStub.setBag(0, 3, WowStub.item(2592, "Wool Cloth", { count = 10, sell = 5, class = 7, subclass = 5 }))
        MailFrame:Show()
        SendMailFrame:Show()
        WowStub.state.activeFrame = MailFrame
        ns.MailWindow.Show("send")
        tick()
        assert.equal(1, #ns.MailWindow.Suggestions(), "Ann, the tailor in the group")
        assert.is_true(_G.MailworthyMailOfferVisit:IsVisible())
        assert.is_true(_G.MailworthyMailSuggestNotNow:IsVisible())
        assertNavigable("mailbox window, one suggestion", 7)
        WowStub.setBag(0, 1, WowStub.item(2770, "Copper Ore", { count = 10, sell = 5, class = 7, subclass = 7 }))
        WowStub.setBag(0, 6, WowStub.item(2318, "Light Leather", { count = 10, sell = 5, class = 7, subclass = 6 }))
        alt("Sadie Ember", 164, "Blacksmithing")
        alt("Anna Bolt", 165, "Leatherworking")
        alt("Cora Fenn", 202, "Engineering")
        alt("Dina Vale", 129, "First Aid")
        ns.MailWindow.Refresh()
        tick()
        assert.is_true(#ns.MailWindow.Suggestions() > 3, "more than a page")
        assert.is_true(_G.MailworthyMailSuggestMore:IsVisible())
        assert.is_true(_G.MailworthyMailOfferNot3:IsVisible())
        assertNavigable("mailbox window, several suggestions", 14)
        _G.MailworthyMailSuggestMore:Click()
        tick()
        assertNavigable("mailbox window, suggestions page 2", 7)
        _G.MailworthyMailSuggestFold:Click()
        tick()
        assert.is_false(_G.MailworthyMailOfferVisit:IsVisible())
        assertNavigable("mailbox window, suggestions folded", 5)
    end)

    it("the Send shortcut: Up from the top row lands on Send, Down from the bottom row leads back, the middle stays put", function()
        MailFrame:Show()
        SendMailFrame:Show()
        WowStub.state.activeFrame = MailFrame
        ns.Routes.Add(BOB, ENCHANTING)
        ns.Routes.Add("Ann Other", 197)
        ns.MailWindow.Show("send")
        tick()
        local send = _G.MailworthyMailSend
        assert.is_true(send:IsEnabled())
        local candidates = ns.Nav.Candidates()
        local start = ns.Nav.TopLeft(candidates).button
        local top, bottom = -math.huge, math.huge
        for _, c in ipairs(candidates) do top, bottom = math.max(top, c.y), math.min(bottom, c.y) end
        local jumped, stayed = 0, 0
        for _, c in ipairs(candidates) do
            local name = tostring(c.button:GetName())
            if not ns.Nav.Pick(c, candidates, "up") then
                ns.Nav.Select(c.button)
                ns.Nav.Move("up")
                if c.y >= top - 2 then
                    assert.equal(send, ns.Nav.Current(), "Up from the top row: " .. name)
                    jumped = jumped + 1
                else -- nothing in its cone above, but not the top row (Codex review): no jump to Send
                    assert.equal(c.button, ns.Nav.Current(), "Up from the middle: " .. name)
                    stayed = stayed + 1
                end
            end
            if not ns.Nav.Pick(c, candidates, "down") then
                ns.Nav.Select(c.button)
                ns.Nav.Move("down")
                if c.y <= bottom + 2 then
                    assert.equal(start, ns.Nav.Current(), "Down from the bottom row: " .. name)
                else
                    assert.equal(c.button, ns.Nav.Current(), "Down from the middle: " .. name)
                end
            end
        end
        assert.is_true(jumped >= 1, "no top-row button was tried")
        -- The binding rows' Skip once (right-hand, mid-window) is the case Codex found.
        ns.Nav.Select(_G.MailworthyMailSkip1)
        ns.Nav.Move("up")
        assert.are_not.equal(send, ns.Nav.Current(), "Up from a binding's Skip once never lands on Send")
    end)

    it("the mailbox window opened on the Inbox, and the report box", function()
        MailFrame:Show()
        InboxFrame:Show()
        WowStub.state.activeFrame = MailFrame
        ns.MailWindow.Show("inbox")
        tick()
        assertNavigable("mailbox window on the Inbox", 3)
        ns.MailWindow.Frame():Hide()
        ns.HandleSlash("report")
        tick()
        assertNavigable("report box", 1)
    end)

    it("settings: Mailing, Bags and more (with and without a binding), Mail routing... and the bank alt picker", function()
        ns.SettingsUI.Show()
        tick()
        assert.equal("mailing", ns.SettingsUI.Tab())
        assert.is_true(_G.MailworthySettingsRouting:IsVisible(), "Mailing: Mail routing... on the tabs' row")
        assertNavigable("settings, Mailing", 16)
        _G.MailworthySettingsTabMore:Click()
        tick()
        assert.is_true(_G.MailworthySettingsLocks:IsVisible(), "Bags and more: Locked items...")
        assert.is_true(_G.MailworthySettingsRouting:IsVisible(), "Bags and more: Mail routing... on the tabs' row")
        assertNavigable("settings, Bags and more", 13)
        ns.Routes.Add(BOB, ENCHANTING)
        ns.SettingsUI.Refresh()
        assertNavigable("settings, Bags and more with a binding", 13)
        -- A switch per profession on the Mailing tab (2026-11-29): Here / Alt / Off on a row each.
        local professions = WowStub.state.professions
        WowStub.state.professions = { { index = 1, name = "Tailoring", rank = 150, maxRank = 225, skillLine = 197 },
            { index = 2, name = "Enchanting", rank = 40, maxRank = 75, skillLine = 333 },
            { index = 3, name = "First Aid", rank = 5, maxRank = 75, skillLine = 129 } }
        _G.MailworthySettingsTabMailing:Click()
        tick()
        assert.is_true(_G.MailworthySettingsProf3Off:IsVisible(), "three professions, three rows")
        assert.is_false(_G.MailworthySettingsProf4Here:IsVisible())
        assertNavigable("settings, Mailing with three professions", 25)
        WowStub.state.professions = professions
        _G.MailworthySettingsChange:Click()
        tick()
        assertNavigable("settings picker", 3)
    end)

    it("friends: the list, adding (both steps) and the guild template", function()
        ns.Routes.Add(BOB, ENCHANTING)
        ns.Routes.Add("Ann Other", 197)
        ns.RoutesUI.Show()
        tick()
        assertNavigable("friends list", 6)
        -- the Enchanting binding's Gear switch (2026-11-11): one more stop under - and +
        local gear
        for _, c in ipairs(ns.Nav.Candidates()) do gear = gear or (c.button == _G.MailworthyFriendsGear1 and c) end
        assert.truthy(gear, "the Gear switch is a D-pad target")
        ns.Routes.ToggleGear(ns.Routes.List()[1].key)
        ns.RoutesUI.Refresh()
        assertNavigable("friends list, the Gear switch on", 7)
        for i, prof in ipairs({ 164, 165, 171, 186 }) do ns.Routes.Add("Friend Number" .. i, prof) end
        ns.RoutesUI.Refresh()
        assert.is_true(_G.MailworthyFriendsBindPageBack:IsVisible(), "the bindings list's two-way pager")
        assertNavigable("friends list, several pages", 7)
        _G.MailworthyFriendsAdd:Click()
        tick()
        assertNavigable("friends add, step 1", 3)
        _G.MailworthyFriendsPick1:Click()
        tick()
        -- you: the Healing potions and Mana potions rows (2026-12-04), the Food row (2026-12-09), then the
        -- eight professions, Back and Done
        assert.equal("Healing potions", _G.MailworthyFriendsProfession1:GetText())
        assert.equal("Mana potions", _G.MailworthyFriendsProfession2:GetText())
        assert.truthy(_G.MailworthyFriendsProfession3:GetText():find("^Food"))
        assertNavigable("friends add, step 2", 13)
        -- the Food row: the seven kinds of eater, every one a D-pad stop, and Back returns to step 2
        _G.MailworthyFriendsProfession3:Click()
        tick()
        assert.truthy(_G.MailworthyFriendsProfession1:GetText():find("^Tank food"))
        assert.is_true(_G.MailworthyFriendsProfession7:IsVisible(), "seven kinds of eater")
        assert.is_false(_G.MailworthyFriendsProfession8:IsVisible())
        local foodStops = {}
        for _, c in ipairs(ns.Nav.Candidates()) do foodStops[c.button] = true end
        for i = 1, 7 do
            assert.is_true(foodStops[_G["MailworthyFriendsProfession" .. i]] == true, "food row " .. i .. " is a D-pad stop")
        end
        assertNavigable("friends add, what they eat", 9)
        _G.MailworthyFriendsBack:Click()
        tick()
        assert.equal("Healing potions", _G.MailworthyFriendsProfession1:GetText(), "Back: what the player can get")
        -- a player whose class is known: the class row, the two potions rows under it, every row a D-pad stop
        _G.MailworthyFriendsBack:Click()
        tick()
        ns.RoutesUI.Candidates()[2].class = "PALADIN"
        _G.MailworthyFriendsPick2:Click()
        tick()
        assert.equal("Healing potions", _G.MailworthyFriendsProfession2:GetText())
        assert.equal("Mana potions", _G.MailworthyFriendsProfession3:GetText())
        assert.is_true(_G.MailworthyFriendsProfession12:IsVisible(), "twelve rows: none cut off")
        local stops = {}
        for _, c in ipairs(ns.Nav.Candidates()) do stops[c.button] = true end
        for i = 1, 12 do assert.is_true(stops[_G["MailworthyFriendsProfession" .. i]] == true, "row " .. i .. " is a D-pad stop") end
        assertNavigable("friends add, step 2 with a class row, the two potions rows and Food", 14)
        ns.RoutesUI.Frame():Hide()
        ns.Guild.DraftAdd(BOB, ENCHANTING)
        ns.Guild.DraftAdd("Ann Other", 197)
        ns.RoutesUI.ShowGuild()
        tick()
        assertNavigable("guild template", 3)
        local draftGear
        for _, c in ipairs(ns.Nav.Candidates()) do draftGear = draftGear or (c.button == _G.MailworthyFriendsGear1 and c) end
        assert.truthy(draftGear, "the Enchanting rule's Gear switch is a D-pad target in the editor")
        -- Food and potion rules (2026-12-10): rows of the editor like any rule, over two pages of them
        ns.Guild.DraftAdd(BOB, ns.Routes.FOOD.tank)
        ns.Guild.DraftAdd(BOB, ns.Routes.FOOD.fishing)
        ns.Guild.DraftAdd("Ann Other", ns.Routes.POTIONS.healing)
        ns.RoutesUI.Refresh()
        tick()
        assert.is_true(_G.MailworthyFriendsBindPageBack:IsVisible(), "five rules: the editor's two-way pager")
        assertNavigable("guild template, food and potion rules over two pages", 12)
        _G.MailworthyFriendsBindPage:Click() -- the second page: the last rule
        tick()
        assertNavigable("guild template, its second page", 6)
        -- Add a rule: a member, then what they get (the two potions rows, Food, the eight professions)
        _G.MailworthyFriendsAdd:Click()
        tick()
        assert.equal("guild", ns.RoutesUI.Target())
        assertNavigable("guild rule, step 1", 4)
        _G.MailworthyFriendsPick2:Click()
        tick()
        assert.equal("Healing potions", _G.MailworthyFriendsProfession1:GetText())
        assert.equal("Mana potions", _G.MailworthyFriendsProfession2:GetText())
        assert.truthy(_G.MailworthyFriendsProfession3:GetText():find("^Food"))
        assert.is_true(_G.MailworthyFriendsProfession11:IsVisible(), "eleven rows: none cut off")
        assert.is_false(_G.MailworthyFriendsProfession12:IsVisible(), "no class row for a guild rule")
        assertNavigable("guild rule, step 2", 13)
        -- its Food row: the seven kinds of eater, every one a D-pad stop, Back returns to step 2
        _G.MailworthyFriendsProfession3:Click()
        tick()
        assert.truthy(_G.MailworthyFriendsProfession1:GetText():find("^Tank food"))
        local eaterStops = {}
        for _, c in ipairs(ns.Nav.Candidates()) do eaterStops[c.button] = true end
        for i = 1, 7 do
            assert.is_true(eaterStops[_G["MailworthyFriendsProfession" .. i]] == true, "eater row " .. i .. " is a D-pad stop")
        end
        assertNavigable("guild rule, what they eat", 9)
        _G.MailworthyFriendsBack:Click()
        tick()
        assert.equal("Healing potions", _G.MailworthyFriendsProfession1:GetText(), "Back: what the member can get")
        _G.MailworthyFriendsProfession3:Click()
        _G.MailworthyFriendsProfession7:Click() -- Herbalism food
        tick()
        assert.equal("guild", ns.RoutesUI.View(), "a rule returns to the editor")
        assert.equal(4, #ns.Guild.DraftExtras())
    end)

    it("Settings' Mail routing... for a solo player: the empty list, its guild and bank alt lines, Guild... and Back",
        function()
        ns.SettingsUI.Show()
        tick()
        _G.MailworthySettingsRouting:Click()
        tick()
        assert.equal("list", ns.RoutesUI.View())
        assert.is_true(_G.MailworthyFriendsAdd:IsVisible())
        assert.is_true(_G.MailworthyFriendsGuild:IsVisible())
        assert.is_true(_G.MailworthyFriendsChangeAlt:IsVisible())
        assert.is_true(_G.MailworthyFriendsLedger:IsVisible())
        assertNavigable("mail routing list, no bindings", 5)
        -- a guild template from an officer: its Use guild rules joins the guild line
        local OFFICER = "Maribel Stoneward"
        table.insert(WowStub.state.guild.members, { name = OFFICER, rank = 1, online = true })
        local rules = { { profession = 197, to = "Ann Other" } }
        for _, m in ipairs(ns.Guild.Encode(WowStub.state.serverTime - 60, OFFICER, rules)) do
            ns.Fire("CHAT_MSG_ADDON", "Mailworthy", m, "GUILD", OFFICER)
        end
        ns.Fire("GUILD_ROSTER_UPDATE") -- the roster read: the template is taken
        ns.RoutesUI.Refresh()
        tick()
        assert.is_true(_G.MailworthyFriendsListGuildRules:IsVisible())
        assertNavigable("mail routing list, a guild template", 6)
        _G.MailworthyFriendsGuild:Click()
        tick()
        assert.equal("guild", ns.RoutesUI.View())
        assert.is_true(_G.MailworthyFriendsBack:IsVisible(), "from the list: Back returns there")
        assertNavigable("guild view from the list", 2)
        _G.MailworthyFriendsBack:Click()
        assert.equal("list", ns.RoutesUI.View())
    end)

    -- The owed notice's meter and Mark part paid (2026-11-22): -, Part paid, + under Mail ledger...
    it("the mailbox window with something to pay back", function()
        ns.Ledger.Store().players["bob surname"] = { name = BOB, received = 10000, sent = 2500, inItems = {}, outItems = {}, at = 1 }
        MailFrame:Show()
        SendMailFrame:Show()
        WowStub.state.activeFrame = MailFrame
        ns.MailWindow.Show("send")
        tick()
        assert.is_true(_G.MailworthyMailLedger:IsVisible())
        assert.is_nil(_G.MailworthyMailPartPaid, "one line since 2026-11-29: Mark part paid is in the ledger window")
        assertNavigable("mailbox window, something to pay back", 4)
    end)

    -- Payback ideas (2026-11-22): a row each with Not for <name>, behind the Ideas button on the owed
    -- notice's line (2026-11-29: folded until pressed).
    it("the mailbox window with payback ideas: folded and open", function()
        ns.Ledger.Store().players["bob surname"] = { name = BOB, received = 10000, sent = 0, inItems = {}, outItems = {}, at = 1 }
        MailworthyDB.tierCheck = { [ns.Characters.Key(ns.Characters.Current())] = { [186] = { rank = 100,
            crafts = { [5763] = { recipe = "Woolen Bag", reagents = { [2589] = 3 } } } } } }
        ns.Comms.Hear(BOB, ns.Paybacks.EncodeNeeds(BOB, ns.PlayerName(), WowStub.state.serverTime,
            { level = 24, bags = { 6, 6, 6, 6 } }), "WHISPER")
        WowStub.setBag(0, 8, WowStub.item(5763, "Woolen Bag", { class = 1, subclass = 0, sell = 50 }))
        WowStub.state.tooltipLines[5763] = { "8 Slot Bag" }
        MailFrame:Show()
        SendMailFrame:Show()
        WowStub.state.activeFrame = MailFrame
        ns.MailWindow.Show("send")
        tick()
        assert.is_true(_G.MailworthyMailIdeas:IsVisible(), "Ideas (1), beside Ledger...")
        assert.is_false(_G.MailworthyMailIdeaNot1:IsVisible(), "folded until pressed")
        assertNavigable("mailbox window, payback ideas folded", 5)
        _G.MailworthyMailIdeas:Click()
        tick()
        assert.is_true(_G.MailworthyMailIdeaNot1:IsVisible())
        assertNavigable("mailbox window, payback ideas open", 6)
    end)

    it("the ledger and the bank alt summary", function()
        local store = ns.Ledger.Store()
        store.players["bob surname"] = { name = BOB, received = 1000, sent = 0, inItems = {}, outItems = {}, at = 1 }
        store.players["ann other"] = { name = "Ann Other", received = 500, sent = 0, inItems = {}, outItems = {}, at = 1 }
        ns.LedgerUI.Show()
        tick()
        assert.is_true(_G.MailworthyLedgerPart1:IsVisible(), "Part paid on each row (2026-11-22)")
        assert.is_true(_G.MailworthyLedgerPartLess2:IsVisible())
        assertNavigable("ledger", 10)
        for i = 1, 8 do
            store.players["friend " .. i] = { name = "Friend " .. i, received = 100 * i, sent = 0, inItems = {}, outItems = {}, at = 1 }
        end
        ns.LedgerUI.Refresh()
        assert.is_true(_G.MailworthyLedgerPageBack:IsVisible(), "the ledger's two-way pager")
        assertNavigable("ledger, several pages", 4)
        ns.LedgerUI.Frame():Hide()
        ns.BankAlt.ShowWindow()
        tick()
        assertNavigable("summary", 1)
    end)

    -- The vendor dock (2026-12-02): rows with their Sell button (2026-12-06: a press on a row keeps it; the
    -- Sell | Keep segments are gone), a kept row, Vendor all and Done, and two pages.
    it("the vendor dock: nothing to sell, rows with their Sell button, a kept row, and two pages", function()
        ns.Config.SetBankAlt("Roknua Themicrulah")
        MerchantFrame:Show()
        ns.Fire("MERCHANT_SHOW")
        ns.Vendor.Toggle("spec")
        tick()
        assertNavigable("vendor dock, nothing to sell", 2)
        for i = 1, 3 do
            WowStub.setBag(0, i, WowStub.item(4865 + i, "Junk " .. i, { quality = 0, sell = 12, class = 15 }))
        end
        ns.Vendor.Refresh()
        assert.truthy(ns.Vendor.RowFor(4866, "sell"))
        assertNavigable("vendor dock", 2)
        ns.Vendor.RowFor(4866):Click()
        assert.equal(1, #ns.Vendor.Listed().kept)
        assertNavigable("vendor dock, a kept row", 2)
        -- A soulbound item a vendor buys, under its own heading (2026-12-10): a row and its Sell button.
        WowStub.setBag(0, 8, WowStub.item(6125, "Brawler's Pants", { bound = true, quality = 2, sell = 300, class = 4 }))
        ns.Vendor.Refresh()
        assert.truthy(ns.Vendor.RowFor(6125, "sell"), "the soulbound row has its Sell button")
        assertNavigable("vendor dock, a soulbound row", 2)
        WowStub.setBag(0, 8, nil)
        WowStub.state.numSlots[1] = 16
        for i = 4, 16 do
            WowStub.setBag(1, i - 3, WowStub.item(4865 + i, "Junk " .. i, { quality = 0, sell = 12, class = 15 }))
        end
        ns.Vendor.Refresh()
        assert.is_true(_G.MailworthyVendorPage:IsVisible(), "two pages")
        assertNavigable("vendor dock, two pages", 2)
        ns.Vendor.Frame():Hide()
        MerchantFrame:Hide()
    end)

    -- The same two windows as the Leather board (BoardDocks.lua, 2026-12-26): items with their Sell or Bank, two lanes
    -- of them, an item in hand, several picked, a board opened large, and nothing at all.
    for _, place in ipairs({ "vendor", "bank" }) do
        it("the Leather board at the " .. place, function()
            ns = loadAddon({ db = { features = { leatherBoard = true } } })
            WowStub.state.layout, WowStub.state.gamepadUI = true, true
            ns.Fire("PLAYER_LOGIN")
            ns.Config.SetBankAlt("Roknua Themicrulah")
            watcher = _G.MailworthyPadWatcher
            local B = ns.Board.shared
            local dock = place == "vendor" and ns.Vendor or ns.BankDock
            ns.Pins.SetMode(ns.Pins.HERE, "spec")
            local function fill(junk, pinned)
                WowStub.state.numSlots[0], WowStub.state.numSlots[1], WowStub.state.numSlots[2] = 16, 16, 16
                for slot = 1, 16 do
                    WowStub.setBag(0, slot, slot <= junk and WowStub.item(4865 + slot, "Junk " .. slot,
                        { quality = 0, sell = 12, class = 15 }) or nil)
                    WowStub.setBag(1, slot, slot <= pinned and WowStub.item(4000 + slot, "Cloth " .. slot,
                        { count = 1, sell = 5, class = 7, subclass = 5 }) or nil)
                    if slot <= pinned then
                        ns.Pins.Set(4000 + slot, WowStub.link(4000 + slot, "Cloth " .. slot), ns.Pins.BANK, "spec")
                    end
                end
                dock.Refresh()
                tick()
            end
            if place == "vendor" then
                MerchantFrame:Show()
                ns.Fire("MERCHANT_SHOW")
            else
                BankFrame:Show()
                WowStub.state.bankOpen = true
                ns.Fire("BANKFRAME_OPENED")
            end
            if not dock.Frame():IsShown() then dock.Toggle("spec") end
            fill(0, 0)
            assert.is_true(ns.Board.Showing())
            assertNavigable("board at the " .. place .. ", nothing", 3)
            fill(3, 3)
            assert.is_true(B.acts[3]:IsVisible(), "each with its own button")
            assertNavigable("board at the " .. place, 9)
            fill(12, 12)
            assert.is_true(B.acts[12]:IsVisible(), "two lanes")
            assertNavigable("board at the " .. place .. ", two lanes", 24)
            fill(16, 16)
            assertNavigable("board at the " .. place .. ", more than it holds", 24)
            ns.Nav.Select(B.cards[2].button)
            ns.Board.PadHold()
            assertNavigable("board at the " .. place .. ", one picked", 20)
            ns.Board.PadSquare()
            assertNavigable("board at the " .. place .. ", in hand", 4)
            ns.Board.PadCircle()
            ns.Board.PadCircle()
            ns.Board.Open(place)
            assertNavigable("board at the " .. place .. ", opened", 14)
            ns.Board.Open(place == "vendor" and "bank" or "vendor")
            assert.is_true(_G.MailworthyBoardBig1Kind1:IsVisible() and _G.MailworthyBoardBig2Kind1:IsVisible())
            assertNavigable("board at the " .. place .. ", two opened", 20)
            dock.Frame():Hide()
            MerchantFrame:Hide()
            BankFrame:Hide()
            WowStub.state.bankOpen = false
        end)
    end

    -- The bank alt's bank by character (BoardStored.lua, 2026-12-29): every Send back, Take out and Send all back.
    it("the Leather board at the bank alt's bank: what is stored in it", function()
        ns = loadAddon({ db = { features = { leatherBoard = true } } })
        WowStub.state.layout, WowStub.state.gamepadUI = true, true
        ns.Fire("PLAYER_LOGIN")
        ns.Config.SetBankAltHere()
        watcher = _G.MailworthyPadWatcher
        local B, held = ns.Board.shared, {}
        MailworthyDB.held = { [ns.Characters.Key(ns.Characters.Current())] = held }
        local function fill(n, each)
            for i, name in ipairs({ "Eli Stored", "Ada Second" }) do
                MailworthyDB.characters[ns.Characters.Key(name, "Classic Beta PvP", "Alliance")] = { name = name,
                    realm = "Classic Beta PvP", faction = "Alliance", class = "MAGE", level = 20 }
                held[name:lower()] = { name = name, items = {} }
                for j = 1, each do held[name:lower()].items[4000 + (i - 1) * each + j] = { count = 1, at = 1 } end
            end
            for slot = 1, 24 do
                WowStub.putInBank(slot, slot <= n and WowStub.item(4000 + slot, "Cloth " .. slot, { sell = 5, class = 7, subclass = 5 })
                    or nil)
            end
            ns.Bags.InputsChanged("spec", true)
            ns.BankDock.Refresh()
            tick()
        end
        BankFrame:Show()
        WowStub.state.bankOpen = true
        fill(6, 2)
        ns.Fire("BANKFRAME_OPENED")
        tick()
        assert.is_true(B.stored:IsVisible())
        assert.is_true(ns.Board.StoredRow(4006).act:IsVisible())
        assertNavigable("the bank alt's bank", 8)
        for i = 1, 5 do
            WowStub.setBag(0, i, WowStub.item(4865 + i, "Junk " .. i, { quality = 0, sell = 12, class = 15 }))
        end
        fill(6, 2)
        assertNavigable("the bank alt's bank, with items in the bags", 13)
        fill(24, 9)
        assert.is_true(B.stored.pager.next:IsVisible())
        assertNavigable("the bank alt's bank, two pages", 18)
        ns.Board.Open(ns.BoardModel.STORED)
        assertNavigable("the bank alt's bank, opened", 26)
        ns.Board.Open("bank")
        assertNavigable("the bank alt's bank, opened beside another", 14)
        ns.Board.ShowAll()
        ns.Pins.SetMode(ns.Pins.HERE, "spec")
        for i = 1, 8 do
            WowStub.setBag(0, i, WowStub.item(4865 + i, "Bar " .. i, { sell = 12, class = 7 }))
            ns.Pins.Set(4865 + i, "Bar " .. i, ns.Pins.BANK, "spec")
        end
        ns.Board.Host().room = function() return 660 end
        fill(24, 9)
        assert.is_true(select(2, WowStub.rect(B.boards[1])) > select(4, WowStub.rect(B.stored)), "one above the other")
        assertNavigable("the bank alt's bank, one above the other", 18)
        ns.BankDock.Frame():Hide()
        BankFrame:Hide()
        WowStub.state.bankOpen = false
    end)

    -- The bank dock (2026-11-29): rows with their Here | Alt segments (D-pad stops beside the row: no
    -- Square in a free-standing window), the line after a flip, Deposit all and Done.
    it("the bank dock: nothing to bank, rows with their switches, a flip's line, and two pages", function()
        ns.BankDock.Toggle("spec")
        tick()
        assert.is_true(_G.MailworthyBankDeposit:IsVisible())
        assertNavigable("bank dock, nothing to bank", 2)
        local professions = WowStub.state.professions
        WowStub.state.professions = { { index = 1, name = "Tailoring", rank = 1, maxRank = 75, skillLine = 197 } }
        ns.BankDock.Frame():Hide()
        BankFrame:Show()
        WowStub.state.bankOpen = true
        ns.Fire("BANKFRAME_OPENED")
        tick()
        assert.is_true(ns.BankDock.Frame():IsVisible(), "leather a tailor keeps: the dock opens with the bank")
        assert.truthy(ns.BankDock.RowFor(2318, "alt"), "a row's Alt segment")
        assertNavigable("bank dock with a row", 5)
        ns.BankDock.RowFor(2318, "alt"):Click()
        tick()
        assert.is_true(_G.MailworthyBankFlipAll:IsVisible())
        assertNavigable("bank dock, a row flipped to Alt: its line and the bank alt's list", 7)
        _G.MailworthyBankFlipUndo:Click()
        -- A press on a row keeps the item in the bags (2026-12-06): its row moves under Kept, with no Bank
        -- button and no switch, and is still a D-pad stop (a press there puts it back).
        tick()
        assert.truthy(ns.BankDock.RowFor(2318, "bank"), "a row's Bank button")
        ns.BankDock.RowFor(2318):Click()
        tick()
        assert.equal(1, #ns.BankDock.Listed().kept)
        assertNavigable("bank dock, a kept row", 3)
        ns.BankDock.RowFor(2318):Click()
        tick()
        assert.equal(0, #ns.BankDock.Listed().kept)
        ns.Pins.SetMode(ns.Pins.HERE, "spec") -- bank-here pins: twelve more rows
        for slot = 1, 12 do -- more than a page of rows: the pager shows
            WowStub.setBag(1, slot, WowStub.item(4000 + slot, "Cloth " .. slot, { count = 1, sell = 5, class = 7, subclass = 5 }))
            ns.Pins.Set(4000 + slot, WowStub.link(4000 + slot, "Cloth " .. slot), ns.Pins.BANK, "spec")
        end
        WowStub.state.numSlots[1] = 16
        ns.BankDock.Refresh()
        tick()
        assert.is_true(_G.MailworthyBankPage:IsVisible(), "the dock's page button")
        assertNavigable("bank dock, two pages", 16)
        WowStub.state.professions = professions
        BankFrame:Hide()
        ns.Fire("BANKFRAME_CLOSED")
    end)

    -- Quick setup (2026-11-29): four steps and the summary, each with its own buttons.
    it("quick setup: the bank alt, the professions, friends and guild, the controls, done", function()
        MailworthyDB.characters[ns.Characters.Key("Vela Tanner", "Classic Beta PvP", "Alliance")] = { name = "Vela Tanner",
            realm = "Classic Beta PvP", faction = "Alliance", class = "ROGUE", level = 31,
            professions = { { skillLine = 165, name = "Leatherworking", rank = 140, maxRank = 225 } } }
        local professions = WowStub.state.professions
        WowStub.state.professions = { { index = 1, name = "Tailoring", rank = 150, maxRank = 225, skillLine = 197 },
            { index = 2, name = "Mining", rank = 60, maxRank = 75, skillLine = 186 },
            { index = 3, name = "First Aid", rank = 5, maxRank = 75, skillLine = 129 } }
        for _, m in ipairs(ns.Guild.Encode(WowStub.state.serverTime - 60, "Rettana Quilwrit",
            { { profession = ENCHANTING, to = BOB, cap = 500 } })) do
            ns.Fire("CHAT_MSG_ADDON", "Mailworthy", m, "GUILD", BOB)
        end
        ns.SetupUI.Show()
        tick()
        assert.is_true(_G.MailworthySetupChoice2:IsVisible(), "two characters to pick from")
        assertNavigable("setup, bank alt", 9)
        _G.MailworthySetupNext:Click()
        tick()
        assert.is_true(_G.MailworthySetupProf2Off:IsVisible())
        assert.is_true(_G.MailworthySetupGather:IsVisible())
        assertNavigable("setup, professions", 13)
        _G.MailworthySetupNext:Click()
        tick()
        assert.is_true(_G.MailworthySetupBind1:IsVisible(), "Vela's Leatherworking")
        assert.is_true(_G.MailworthySetupGuild:IsVisible(), "the guild's rules")
        assertNavigable("setup, friends and guild", 9)
        _G.MailworthySetupNext:Click()
        tick()
        assert.is_true(_G.MailworthySetupPins:IsVisible())
        assert.is_true(_G.MailworthySetupVendor:IsVisible() and _G.MailworthySetupBank:IsVisible())
        assertNavigable("setup, controls", 9)
        local _, _, _, vendorX, vendorY = _G.MailworthySetupVendor:GetPoint()
        local _, _, _, bankX, bankY = _G.MailworthySetupBank:GetPoint()
        assert.is_true(bankY == vendorY and bankX > vendorX, "side by side at the default font")
        -- A font wide enough that the second switch would pass the window's edge: it goes under the first,
        -- Back and Next under both, every button still reachable (Codex review, 2026-12-03: not covered).
        local widthOf = ns.Widgets.WidthOf
        ns.Widgets.WidthOf = function(b, default)
            if b == _G.MailworthySetupVendor or b == _G.MailworthySetupBank then
                b:SetWidth(300)
                return 300
            end
            return widthOf(b, default)
        end
        ns.SetupUI.Refresh()
        ns.Widgets.WidthOf = widthOf
        _, _, _, vendorX, vendorY = _G.MailworthySetupVendor:GetPoint()
        _, _, _, bankX, bankY = _G.MailworthySetupBank:GetPoint()
        assert.is_true(bankX == vendorX and bankY < vendorY, "wrapped: the second under the first")
        local _, _, _, _, nextY = _G.MailworthySetupNext:GetPoint()
        assert.is_true(nextY < bankY - 22, "Next sits under the wrapped row")
        assertNavigable("setup, controls, wrapped", 9)
        ns.SetupUI.Refresh()
        _G.MailworthySetupNext:Click()
        tick()
        assert.equal("done", ns.SetupUI.Step())
        assertNavigable("setup, done", 6)
        WowStub.state.professions = professions
    end)

    it("locked items: empty, a few, and several pages", function()
        ns.LocksUI.Show()
        tick()
        assertNavigable("locked items, none", 1)
        local function lock(id, name) MailworthyCharDB.lockedItems[id] = { link = WowStub.link(id, name), at = 1 } end
        lock(2770, "Copper Ore")
        lock(4338, "Mageweave Cloth") -- not in the bags
        ns.LocksUI.Refresh()
        assertNavigable("locked items", 3)
        for i = 1, 8 do lock(5000 + i, "Thing " .. i) end
        ns.LocksUI.Refresh()
        assert.is_true(_G.MailworthyLocksPage:IsVisible(), "the pager")
        assert.is_true(_G.MailworthyLocksPageBack:IsVisible(), "and its way back")
        assertNavigable("locked items, several pages", 9)
        _G.MailworthyLocksPage:Click()
        assertNavigable("locked items, the last page", 7)
        ns.LocksUI.Frame():Hide()
        ns.SettingsUI.Show()
        _G.MailworthySettingsLocks:Click()
        tick()
        assertNavigable("locked items, opened from Settings", 7)
    end)

    -- The Suggested bindings window (SuggestUI.lua; operator, 2026-12-06): it opens by itself at login, so its
    -- every state is walked: nothing to suggest, open / bound / declined rows, a second page, and Mail
    -- routing's list with the Suggested (N)... button that opens it.
    it("suggested bindings: none, open, bound and declined rows, several pages, opened from Mail routing", function()
        local function alt(name, professions)
            local list = {}
            for _, p in ipairs(professions) do list[#list + 1] = { name = p[2], skillLine = p[1], rank = p[3] } end
            MailworthyDB.characters[ns.Characters.Key(name, "Classic Beta PvP", "Alliance")] = { name = name,
                realm = "Classic Beta PvP", faction = "Alliance", class = "MAGE", level = 30, professions = list }
        end
        ns.SuggestUI.Show()
        tick()
        assert.is_false(_G.MailworthySuggestBind1:IsVisible())
        assertNavigable("suggested bindings, none", 2)
        alt("Sadie Ember", { { 333, "Enchanting", 140 }, { 197, "Tailoring", 150 } })
        alt("Brann Holt", { { 164, "Blacksmithing", 95 } })
        ns.SuggestUI.Refresh()
        assert.is_true(_G.MailworthySuggestNot3:IsVisible())
        assert.is_true(_G.MailworthySuggestAll:IsVisible(), "Bind all")
        assertNavigable("suggested bindings, three open rows", 9)
        _G.MailworthySuggestBind1:Click()
        _G.MailworthySuggestNot2:Click()
        assert.is_false(_G.MailworthySuggestNot1:IsVisible(), "bound: Bound alone")
        assert.is_false(_G.MailworthySuggestBind2:IsVisible(), "declined: Not for alone")
        assertNavigable("suggested bindings, a bound and a declined row", 6)
        for i, name in ipairs({ "Anna Bolt", "Cora Fenn", "Dina Vale", "Edda Moss" }) do
            alt(name, { { ({ 165, 202, 129, 171 })[i], ({ "Leatherworking", "Engineering", "First Aid", "Alchemy" })[i], 10 * i } })
        end
        ns.SuggestUI.Refresh()
        assert.is_true(_G.MailworthySuggestPage:IsVisible(), "the pager")
        assert.is_true(_G.MailworthySuggestPageBack:IsVisible(), "and its way back")
        assertNavigable("suggested bindings, several pages", 12)
        _G.MailworthySuggestPage:Click()
        assertNavigable("suggested bindings, the last page", 8)
        ns.SuggestUI.Frame():Hide()
        ns.RoutesUI.Show()
        tick()
        assert.is_true(_G.MailworthyFriendsSuggested:IsVisible(), "beside Add a binding...")
        assertNavigable("mail routing, the list with Suggested (N)...", 6)
        _G.MailworthyFriendsSuggested:Click()
        tick()
        assert.equal(ns.SuggestUI.Frame(), ns.Nav.Root())
        assertNavigable("suggested bindings, opened from Mail routing", 10)
        ns.SuggestUI.Frame():Hide()
        ns.RoutesUI.Frame():Hide()
    end)

    it("pinned items: empty, a few, and several pages", function()
        ns.PinsUI.Show()
        tick()
        assertNavigable("pinned items, none", 1)
        local function pin(id, name, kind) MailworthyDB.pins[id] = { kind = kind or "bank", link = WowStub.link(id, name), at = 1 } end
        pin(2770, "Copper Ore")
        pin(4338, "Mageweave Cloth", "vendor") -- not in the bags
        ns.PinsUI.Refresh()
        assertNavigable("pinned items", 3)
        for i = 1, 8 do pin(5000 + i, "Thing " .. i) end
        ns.PinsUI.Refresh()
        assert.is_true(_G.MailworthyPinsPage:IsVisible(), "the pager")
        assert.is_true(_G.MailworthyPinsPageBack:IsVisible(), "and its way back")
        assertNavigable("pinned items, several pages", 9)
        ns.PinsUI.Frame():Hide()
        ns.SettingsUI.Show(nil, "more")
        _G.MailworthySettingsPinned:Click()
        tick()
        assertNavigable("pinned items, opened from Settings", 7)
    end)

    it("the pin warning: keep, unpin, bank here, don't show again", function()
        ns.PinWarning.Show(2589, WowStub.link(2589, "Linen Cloth"), "Tailoring")
        tick()
        assertNavigable("pin warning", 4)
        ns.PinWarning.Frame():Hide()
    end)

    -- CI's "controller" job runs this file: a new Mailworthy window (Nav.Attach) fails it until a
    -- spec above walks its views.
    it("walked every window the controller can drive", function()
        ns.Fire("PLAYER_LOGIN")
        local missing = {}
        for _, frame in ipairs(ns.Nav.Windows()) do
            local name = frame:GetName() or "?"
            if not walked[name] then missing[#missing + 1] = name end
        end
        table.sort(missing)
        assert.same({}, missing, "no D-pad reach spec for " .. table.concat(missing, ", "))
    end)
end)
