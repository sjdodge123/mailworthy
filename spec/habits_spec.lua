-- What the player keeps doing on the board (Habits.lua): counted per visit, asked about once at three, never a rule
-- by itself (operator, 2026-12-24: "Yes, three").
local loadAddon = require("spec.support.load_addon")

local BANK_ALT, BOB = "Roknua Themicrulah", "Bob Surname"
local ENCHANTING, ALCHEMY = 333, 171
local HERBS = { 2447, 765, 785 }

describe("Habits", function()
    local ns, M, H
    before_each(function()
        ns = loadAddon({ db = { features = { leatherBoard = true } } })
        ns.Fire("PLAYER_LOGIN")
        M, H = ns.Moves, ns.Habits
        ns.Config.SetBankAlt(BANK_ALT)
        ns.Routes.Add(BOB, ENCHANTING)
        WowStub.setBag(0, 1, WowStub.item(2452, "Swiftthistle", { count = 10, sell = 5, class = 7, subclass = 9 }))
        for i, id in ipairs(HERBS) do
            WowStub.setBag(0, i + 1, WowStub.item(id, "Herb " .. id, { count = 5, sell = 5, class = 7, subclass = 9 }))
        end
    end)
    local function items()
        local scan, out = ns.Bags.Evaluate(), {}
        for _, list in ipairs({ scan.mail, scan.keep }) do for _, item in ipairs(list) do out[#out + 1] = item end end
        return out
    end
    local function find(id) for _, item in ipairs(items()) do if item.itemID == id then return item end end end
    local function question(refused) return H.Question(items(), function() return not refused end) end
    --- A visit in which `id` is moved; mailed when it goes to a player.
    local function visit(id, kind, to)
        M.Set({ find(id) }, { kind = kind, to = to }, "x")
        if to then H.Sent({ attached = { { item = find(id) } } }) end
        ns.Fire("MAIL_CLOSED")
        M.Set({ find(id) }, nil, "x")
    end

    it("the third visit asks, while the move is made; before, and for a move taken back, nothing is asked", function()
        visit(2452, M.PERSON, BOB)
        visit(2452, M.PERSON, BOB)
        assert.is_nil(question())
        M.Set({ find(2452) }, { kind = M.PERSON, to = BOB }, "x")
        local q = question()
        assert.equal(3, q.n)
        assert.equal(2452, q.item.itemID)
        assert.truthy(q.offer.ask, "just this item, or all its profession uses")
        M.Undo()
        assert.is_nil(question())
        assert.is_nil(question(true), "not where it can't go")
    end)

    it("twice in one visit is one visit; a send that never went doesn't count", function()
        for _ = 1, 4 do H.Count(find(2452), { kind = M.PERSON, to = BOB }) end
        assert.is_nil(question())
        ns.Fire("MAIL_CLOSED")
        for _ = 1, 4 do
            M.Set({ find(2452) }, { kind = M.PERSON, to = BOB }, "x")
            ns.Fire("MAIL_CLOSED")
        end
        assert.equal(1, MailworthyCharDB.habits.moves[H.Key(2452, { kind = M.PERSON, to = BOB })].n)
    end)

    it("what stays counts when the visit ends: the vendor, the bank, the bags", function()
        for _, kind in ipairs({ M.VENDOR, M.BANK, M.BAGS }) do
            for _ = 1, 3 do visit(2452, kind) end
            assert.equal(3, MailworthyCharDB.habits.moves[H.Key(2452, { kind = kind })].n)
        end
        assert.equal(M.BAGS, question().move.kind)
    end)

    it("the whole Bank shelf sent at once isn't counted, nor asked about: it would be once for every item", function()
        for _ = 1, H.ASK + 1 do
            local all = items()
            M.Set(all, { kind = M.HOLD, quiet = true }, "x")
            assert.is_nil(question())
            local attached = {}
            for i, item in ipairs(items()) do attached[i] = { item = item } end
            H.Sent({ attached = attached })
            ns.Fire("MAIL_CLOSED")
        end
        assert.is_nil(next(ns.Util.Table(ns.Util.Table(MailworthyCharDB.habits).moves)))
        assert.is_nil(question())
    end)

    it("three visits counted before: sent with the whole shelf, it isn't asked about; moved by hand, it is (Codex review)", function()
        for _ = 1, H.ASK do
            M.Set({ find(2452) }, { kind = M.HOLD }, "x")
            H.Sent({ attached = { { item = find(2452) } } })
            ns.Fire("MAIL_CLOSED")
        end
        assert.truthy(question(), "the case")
        M.Set(items(), { kind = M.HOLD, quiet = true }, "x")
        assert.is_nil(question())
        M.Set({ find(2452) }, { kind = M.HOLD }, "x")
        assert.equal(M.HOLD, question().move.kind)
    end)

    it("a move that something held isn't one: locked before the window closed, or refused by the scan (Codex review)", function()
        local function counted(kind)
            return ns.Util.Table(ns.Util.Table(MailworthyCharDB.habits).moves)[H.Key(2452, { kind = kind })]
        end
        for _, kind in ipairs({ M.VENDOR, M.BANK }) do
            M.Set({ find(2452) }, { kind = kind }, "x")
            ns.Locks.ToggleItem(2452, "x", "spec")
            find(2452)
            ns.Fire("MAIL_CLOSED")
            assert.is_nil(counted(kind))
            ns.Locks.ToggleItem(2452, "x", "spec")
        end
        M.Set({ find(2452) }, { kind = M.VENDOR }, "x")
        WowStub.setBag(0, 1, WowStub.item(2452, "Swiftthistle", { count = 10, sell = 0, class = 7, subclass = 9 })) -- none buys it
        ns.Bags.InputsChanged("spec")
        find(2452)
        ns.Fire("MAIL_CLOSED")
        assert.is_nil(counted(M.VENDOR))
    end)

    it("a different herb to Bob each visit asks about the profession's materials", function()
        for _, id in ipairs(HERBS) do visit(id, M.PERSON, BOB) end
        local q = question()
        assert.equal("Alchemy", q.profession.name)
        assert.is_true(M.Always(q.offer))
        assert.truthy(ns.Routes.Get(ns.Routes.Key(ALCHEMY, BOB)))
        assert.is_nil(question(), "it is a rule now")
        M.Undo()
        assert.truthy(question(), "taken back, it is asked again")
    end)

    it("No is remembered, and can be taken back", function()
        for _ = 1, 3 do visit(2452, M.VENDOR) end
        local back = H.Never(question().key)
        assert.is_nil(question())
        back()
        assert.truthy(question())
    end)

    it("old counts are forgotten, and nothing is counted with the board off", function()
        visit(2452, M.VENDOR)
        MailworthyCharDB.habits.moves[H.Key(2452, { kind = M.VENDOR })].at = 1
        visit(2447, M.VENDOR)
        assert.is_nil(MailworthyCharDB.habits.moves[H.Key(2452, { kind = M.VENDOR })])
        MailworthyDB.features.leatherBoard = false
        H.Count({ itemID = 1 }, { kind = M.VENDOR })
        assert.is_nil(MailworthyCharDB.habits.moves["1>vendor"])
    end)
end)
