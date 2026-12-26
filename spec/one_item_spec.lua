-- A binding for one item, and an auction pin (the Leather board's Always; operator, 2026-12-24: "possible allow a new
-- binding to form based on the input"): what they take, what comes before them, where they are listed.
local loadAddon = require("spec.support.load_addon")

local BANK_ALT, BOB, ANN, ALT = "Roknua Themicrulah", "Bob Surname", "Ann Other", "Penny Lane"
local ALCHEMY, TAILORING = 171, 197
local HERB, WOOL = 2452, 2592

describe("a rule for one item", function()
    local ns, R
    before_each(function()
        ns = loadAddon({})
        ns.Fire("PLAYER_LOGIN")
        R = ns.Routes
        ns.Config.SetBankAlt(BANK_ALT)
        MailworthyDB.characters[ns.Characters.Key(ALT, "Classic Beta PvP", "Alliance")] = { name = ALT,
            realm = "Classic Beta PvP", faction = "Alliance", class = "MAGE", level = 20 }
        WowStub.setBag(0, 1, WowStub.item(HERB, "Swiftthistle", { count = 10, sell = 5, class = 7, subclass = 9 }))
        WowStub.setBag(0, 2, WowStub.item(2447, "Peacebloom", { count = 10, sell = 5, class = 7, subclass = 9 }))
        WowStub.setBag(0, 3, WowStub.item(WOOL, "Wool Cloth", { count = 20, sell = 5, class = 7, subclass = 5 }))
    end)
    after_each(function() _G.Auctionator = nil end)
    local function result(id)
        ns.Bags.InputsChanged("spec")
        local scan = ns.Bags.Evaluate()
        for _, list in ipairs({ scan.mail, scan.keep }) do
            for _, item in ipairs(list) do if item.itemID == id then return item.result, item end end
        end
    end
    local function tailor(skill)
        WowStub.state.professions = { { index = 1, name = "Tailoring", rank = skill, maxRank = 150, skillLine = TAILORING } }
        ns.Fire("SKILL_LINES_CHANGED")
    end

    it("takes that item only, before a binding for its profession, whatever its price", function()
        R.Add(ANN, ALCHEMY)
        assert.truthy(R.AddItem(BOB, HERB, WowStub.link(HERB, "Swiftthistle"), "account"))
        assert.equal(BOB, result(HERB).to)
        assert.equal(ANN, result(2447).to)
        _G.Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function() return 5000000 end,
            GetAuctionAgeByItemLink = function() return 0 end } } }
        assert.equal(BOB, result(HERB).to)
        assert.is_nil(result(2447).to, "Ann's has its price cap")
        assert.equal("Swiftthistle to Bob Surname", R.Describe(R.Get(R.Key("item:2452", BOB))))
    end)

    it("made once, never to this character, and dropped as one", function()
        assert.is_nil(R.AddItem((ns.PlayerName()), HERB, nil, "account"))
        assert.truthy(R.AddItem(BOB, HERB, nil, "account"))
        assert.is_nil(R.AddItem(BOB, HERB, nil, "account"))
        local back = R.DropItem(HERB)
        assert.is_nil(result(HERB).to)
        assert.is_nil(R.DropItem(HERB))
        back()
        assert.equal(BOB, result(HERB).to)
    end)

    it("me first: what this character uses stays, unless the rule was made on this character for it", function()
        tailor(60)
        assert.equal("Tailoring", result(WOOL).neededBy)
        R.AddItem(BOB, WOOL, nil, "account")
        assert.equal("Tailoring", result(WOOL).neededBy, "from every character: each keeps what it uses")
        R.DropItem(WOOL)
        R.AddItem(BOB, WOOL, nil, "character")
        assert.equal(BOB, result(WOOL).to)
        ns.BankWhere.Set(WOOL, nil)
        R.Choose((select(2, result(WOOL))), R.MINE, "spec")
        assert.equal("keep", result(WOOL).action, "the row's switch puts it back")
    end)

    it("the board's Always picks which of the two, and the rule holds the next scan", function()
        tailor(60)
        MailworthyDB.features = { leatherBoard = true }
        R.Add(BOB, ALCHEMY)
        for id, scope in pairs({ [WOOL] = "character", [HERB] = "account" }) do
            local _, item = result(id)
            local offer = ns.Moves.AlwaysOffer(item, { kind = ns.Moves.PERSON, to = ALT })
            assert.is_nil(offer.ask, "one answer: it isn't the bank alt's share")
            assert.is_true(ns.Moves.Always(offer))
            assert.equal(scope, R.Get(R.Key("item:" .. id, ALT)).scope)
            assert.equal(ALT, result(id).to)
        end
    end)

    it("one naming this character: what its profession keeps goes to nobody else by a pick (Codex review)", function()
        tailor(60)
        R.Add(BOB, TAILORING)
        local me = ns.PlayerName()
        table.insert(MailworthyDB.routes[ns.Util.RealmKey()], { to = me, item = WOOL, at = 1 })
        local r, item = result(WOOL)
        assert.equal("Tailoring", r.neededBy)
        assert.same({}, item.choices)
        R.Pick(R.PickKey(item), R.Key(TAILORING, BOB))
        assert.is_nil(result(WOOL).to)
        table.remove(MailworthyDB.routes[ns.Util.RealmKey()])
        assert.equal(BOB, result(WOOL).to, "without it, the pick sends it as before")
    end)

    it("one for a recipe says so as for any item (Codex review: the scan failed)", function()
        WowStub.setBag(0, 4, WowStub.item(2406, "Pattern: Fine Leather Boots", { count = 1, sell = 25, class = 9, subclass = 1 }))
        assert.truthy(R.AddItem(BOB, 2406, nil, "account"))
        assert.equal(BOB, result(2406).to)
        assert.truthy(result(2406).reason:find("your binding for this item", 1, true))
    end)

    it("Undo takes back what Always saved, not a pin or a lock set by hand since (Codex review)", function()
        MailworthyDB.features = { leatherBoard = true }
        local function always(kind, to)
            local offer = ns.Moves.AlwaysOffer(select(2, result(HERB)), { kind = kind, to = to })
            assert.is_true(ns.Moves.Always(offer.ask and offer.ask.just or offer))
        end
        always(ns.Moves.PERSON, ALT)
        ns.Pins.Set(HERB, "x", ns.Pins.BANK, "by hand")
        ns.Moves.Undo()
        assert.equal(ns.Pins.BANK, ns.Pins.Kind(HERB))
        assert.is_nil(R.Get(R.Key("item:" .. HERB, ALT)))
        always(ns.Moves.VENDOR)
        assert.equal(ns.Pins.VENDOR, ns.Pins.Kind(HERB))
        ns.Moves.Undo()
        assert.equal(ns.Pins.BANK, ns.Pins.Kind(HERB), "back as it was")
        ns.Pins.Set(HERB, "x", nil, "by hand")
        always(ns.Moves.BAGS)
        ns.Locks.ToggleItem(HERB, "x", "by hand")
        ns.Locks.ToggleItem(HERB, "x", "by hand")
        ns.Moves.Undo()
        assert.is_true(ns.Locks.IsItemLocked(HERB))
    end)

    it("a pin holds it; an auction pin sells what a profession keeps, and without prices the item follows its rule", function()
        tailor(60)
        ns.Pins.Set(WOOL, "x", ns.Pins.SELL, "spec")
        assert.equal("Tailoring", result(WOOL).neededBy, "nothing to sell it by")
        _G.Auctionator = { API = { v1 = { GetAuctionPriceByItemLink = function() return 5000 end,
            GetAuctionAgeByItemLink = function() return 0 end } } }
        local r = result(WOOL)
        assert.equal("mail|ah", r.action .. "|" .. r.route)
        assert.equal("ah", ns.Valuation.Verdict({ result = r }))
        R.AddItem(BOB, WOOL, nil, "character")
        assert.is_nil(result(WOOL).to, "the pin wins")
        assert.is_false(ns.Held.Stores(r), "to be sold: the bank alt holds nothing for this character")
        ns.Config.SetBankAlt((ns.PlayerName()))
        assert.equal("keep", result(WOOL).action, "on the bank alt itself it is listed, not mailed")
    end)

    it("an auction pin is in the pinned items, one press takes it off, and says AH", function()
        ns.Pins.Set(HERB, WowStub.link(HERB, "Swiftthistle"), ns.Pins.SELL, "spec")
        assert.equal(ns.Palette.AH, ns.Pins.Palette(HERB))
        assert.equal("sell", ns.Pins.List()[1].kind)
        assert.truthy(ns.Border.PinTooltip(ns.Pins.SELL):find("(AH)", 1, true))
        assert.is_nil(ns.Pins.Toggle(0, 1, "spec"))
        assert.is_nil(ns.Pins.Kind(HERB))
    end)
end)
