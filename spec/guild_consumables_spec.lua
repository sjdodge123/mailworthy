-- Guild rules for food and potions (Guild.lua, Routes.lua; operator, 2026-12-10, on
-- media/guild-food-prototype.html: "As but also i want to factor in the other consumes we've already mapped
-- as binding options with this update. the health/mana pots dont have guild equivalents"; picks 1A to 7A).
-- The guild's template names one player for each kind of eater and each kind of potion; they travel in a
-- message of their own (C2 / D2) and apply after the player's own characters and bindings, by the
-- member's level and class in the roster.
local loadAddon = require("spec.support.load_addon")

local BANK_ALT = "Roknua Themicrulah"
local ME = "Rettana Quilwrit"
local GM, OFFICER, MEMBER = "Guild Master", "Offi Cer", "Plain Member"
local TESSA, FINN, HANA, WARR, BOB = "Tessa Shield", "Finn Angler", "Hana Light", "Warr Blade", "Bob Surname"
local ALCHEMY = 171

local function use(gain)
    return "Use: Restores 665 health over 24 sec.  Must remain seated while eating. If you spend at least 10 sec "
        .. "eating, you will become well fed and gain " .. gain .. " for 15 min."
end
-- itemID -> { name, the level eating it needs, its "Use:" line }
local FOODS = {
    [4593] = { "Bristle Whisker Catfish", 15, use("8 Fishing Skill") },
    [3729] = { "Soothing Turtle Bisque", 15, use("5 Stamina") },
    [286153] = { "Savory Turtle Stew", 45, use("20 Stamina") },
    [12210] = { "Roast Raptor", 15, use("5 Intellect") },
}
local CATFISH, BISQUE, STEW, RAPTOR = 4593, 3729, 286153, 12210
local MINOR_HEALING, SUPERIOR_HEALING, MAJOR_HEALING, MAJOR_MANA = 118, 3928, 13446, 13444
local POTIONS = { [MINOR_HEALING] = "Minor Healing Potion", [SUPERIOR_HEALING] = "Superior Healing Potion",
    [MAJOR_HEALING] = "Major Healing Potion", [MAJOR_MANA] = "Major Mana Potion" }

describe("guild rules for food and potions", function()
    local ns, prices
    local REV = 1791900000 - 60

    local function hear(sender, text, channel)
        ns.Fire("CHAT_MSG_ADDON", "Mailworthy", text, channel or "GUILD", sender)
    end
    local function extras(list)
        local out = {}
        for _, r in ipairs(list) do out[#out + 1] = assert(ns.Guild.ExtraRule(r[1], r[2], r[3])) end
        return out
    end
    --- `sender` passes on food and potion rules written by `author` (default: the sender).
    local function shareExtras(sender, rev, list, author)
        for _, m in ipairs(ns.Guild.EncodeExtras(rev, author or sender, extras(list))) do hear(sender, m) end
    end
    local function shareTemplate(sender, rev, rules, author)
        for _, m in ipairs(ns.Guild.Encode(rev, author or sender, rules or {})) do hear(sender, m) end
    end
    local function printed() return table.concat(WowStub.printed, "\n") end
    local function quiet() for i = #WowStub.printed, 1, -1 do WowStub.printed[i] = nil end end
    --- A row's switch as its segments read ("Me", "Friend", "Guild"), or nil when it has none.
    local function segments(item)
        local states = ns.Routes.PickStates(item.choices, item.alt)
        if #states < 2 then return nil end
        local out = {}
        for i, state in ipairs(states) do out[i] = ns.Routes.PickLabel(state, item.choices) end
        return out
    end
    --- The guild's messages sent (the template's, the food and potion rules' and the two asks).
    local function sent()
        local out = {}
        for _, m in ipairs(WowStub.state.addonMessages) do
            if m.message:find("^[TQCD]2|") then
                assert.equal("GUILD", m.channel)
                out[#out + 1] = m.message
            end
        end
        return out
    end
    --- Step 1 of Add a rule: press the row of the guild member `name` (on whichever page it is).
    local function pick(name)
        local at
        for i, c in ipairs(ns.RoutesUI.Candidates()) do if c.name == name then at = i end end
        assert(at, name .. " isn't listed")
        while at > ns.RoutesUI.CANDIDATE_ROWS do
            _G.MailworthyFriendsPage:Click()
            at = at - ns.RoutesUI.CANDIDATE_ROWS
        end
        _G["MailworthyFriendsPick" .. at]:Click()
    end
    local function rows(itemID)
        local result = ns.Bags.Evaluate()
        local out = {}
        for _, where in ipairs({ "mail", "keep" }) do
            for _, it in ipairs(result[where]) do
                if it.itemID == itemID then
                    out[#out + 1] = { where = where, to = where == "mail" and (it.result.to or BANK_ALT) or nil,
                        reason = it.result.reason, item = it }
                end
            end
        end
        return out, result
    end
    local function row(itemID) return rows(itemID)[1] end
    local function food(slot, itemID, o)
        o = o or {}
        local f = FOODS[itemID]
        local it = WowStub.item(itemID, f[1], { class = 0, subclass = 5, sell = o.sell or 4, count = o.count or 5,
            minLevel = f[2], bound = o.bound })
        WowStub.setBag(0, slot, it)
        WowStub.state.tooltipLines[itemID] = { f[3] }
        if o.price then prices[it.hyperlink] = o.price end
        return it
    end
    local function potion(slot, itemID, o)
        o = o or {}
        local it = WowStub.item(itemID, POTIONS[itemID], { count = o.count or 5, sell = 25, class = 0 })
        WowStub.setBag(0, slot, it)
        if o.price then prices[it.hyperlink] = o.price end
        return it
    end
    local function member(name) -- the roster's record of a member, to change it
        for _, m in ipairs(WowStub.state.guild.members) do
            if m.name == name then return m end
        end
    end
    --- The guild master's template (no profession rules unless given) and food and potion rules, turned on.
    local function guildRules(list, rules)
        shareTemplate(GM, REV, rules)
        shareExtras(GM, REV, list)
        assert.is_true(ns.Guild.SetUse(true))
    end

    before_each(function()
        ns = loadAddon()
        WowStub.state.serverTime = ns.Valuation.LAUNCH_EPOCH + 20 * 86400
        REV = WowStub.state.serverTime - 60
        prices = {}
        _G.Auctionator = { API = { v1 = {
            GetAuctionPriceByItemLink = function(_, l) return prices[l] end,
            GetAuctionAgeByItemLink = function() return 0 end,
        } } }
        -- This character: a level 30 mage, so no food below is its own to keep but Intellect food.
        WowStub.state.class, WowStub.state.level = { "Mage", "MAGE", 8 }, 30
        WowStub.state.guild = { clubId = 7, name = "Bank Of Azeroth", rank = 3, members = {
            { name = GM, rank = 0, online = true, level = 60, classID = 2 },
            { name = OFFICER, rank = 1, online = true, level = 60, classID = 8 },
            { name = MEMBER, rank = 3, online = true, level = 20, classID = 8 },
            { name = TESSA, rank = 3, online = true, level = 60, classID = 1 },
            { name = FINN, rank = 3, online = true, level = 30, classID = 3 },
            { name = HANA, rank = 3, online = true, level = 60, classID = 5 },
            { name = WARR, rank = 3, online = true, level = 60, classID = 1 },
            { name = ME, rank = 3, online = true, level = 30, classID = 8 },
        } }
        ns.Fire("PLAYER_LOGIN")
        ns.Config.SetBankAlt(BANK_ALT)
        WowStub.state.addonMessages = {}
        quiet()
    end)
    after_each(function()
        _G.Auctionator = nil
        for _, line in ipairs(ns.Log.Lines()) do assert.is_nil(line:find("error", 1, true), line) end
    end)

    describe("the wire", function()
        it("one message per rule, decoded back; no rules is one empty message", function()
            local list = extras({ { "food:tank", TESSA, 1000 }, { "potions:healing", HANA } })
            local messages = ns.Guild.EncodeExtras(REV, GM, list)
            assert.same({ "C2|" .. REV .. "|Guild Master|1/2|food:tank=Tessa Shield:1000",
                "C2|" .. REV .. "|Guild Master|2/2|potions:healing=Hana Light:0" }, messages)
            local part = ns.Comms.Decode(messages[1]).part
            assert.same({ rev = REV, author = GM, index = 1, count = 2, rule = { to = TESSA, food = "tank", cap = 1000 } }, part)
            assert.equal("extras", ns.Comms.Decode(messages[1]).kind)
            assert.is_nil(ns.Comms.Decode(messages[2]).part.rule.cap, "0 on the wire: no cap")
            assert.same({ "C2|" .. REV .. "|Guild Master|0/0|" }, ns.Guild.EncodeExtras(REV, GM, {}))
            assert.same({ rev = REV, author = GM, index = 0, count = 0 }, ns.Comms.Decode("C2|" .. REV .. "|Guild Master|0/0|").part)
            assert.same({ kind = "extrasAsk", version = 2, rev = 12 }, ns.Comms.Decode("D2|12"))
        end)

        it("junk is dropped: a kind this build doesn't know, a profession, too many rules, a bad name", function()
            local head = "C2|" .. REV .. "|Guild Master|"
            assert.is_nil(ns.Comms.Decode(head .. "1/1|food:cake=Tessa Shield:0"))
            assert.is_nil(ns.Comms.Decode(head .. "1/1|potions:rage=Tessa Shield:0"))
            assert.is_nil(ns.Comms.Decode(head .. "1/1|171=Tessa Shield:0"), "a profession's rule travels in T2")
            assert.is_nil(ns.Comms.Decode(head .. "1/10|food:tank=Tessa Shield:0"), "at most nine rules")
            assert.is_nil(ns.Comms.Decode(head .. "2/1|food:tank=Tessa Shield:0"))
            assert.is_nil(ns.Comms.Decode(head .. "1/1|food:tank=Te|ssa:0"))
            assert.is_nil(ns.Comms.Decode(head .. "1/1|food:tank=Tessa Shield:1234567890"), "a cap of ten digits")
            assert.is_nil(ns.Comms.Decode(head .. "0/0|junk"))
            assert.is_nil(ns.Comms.Decode("D2|x"))
        end)

        it("why a message of its own: a food rule inside the template's message costs an older Mailworthy that part", function()
            assert.is_nil(ns.Guild.DecodePart(REV .. "|Guild Master|1/1|food:tank=Tessa Shield:0"))
            assert.is_nil(ns.Guild.DecodePart(REV .. "|Guild Master|9/9|171=Tessa Shield:0"), "a ninth rule")
        end)

        it("one rule per kind of eater and of potion: the first wins", function()
            local head = "C2|" .. REV .. "|Guild Master|"
            shareTemplate(GM, REV)
            hear(GM, head .. "1/2|food:tank=Tessa Shield:0")
            hear(GM, head .. "2/2|food:tank=Warr Blade:0")
            assert.equal("Tank food to Tessa Shield", ns.Guild.RulesText(ns.Guild.Extras().rules))
        end)
    end)

    describe("receiving", function()
        it("takes the guild master's and an officer's; says so with every rule; waits for the player's choice", function()
            shareTemplate(GM, REV, { { profession = ALCHEMY, to = MEMBER } })
            quiet()
            shareExtras(GM, REV, { { "food:tank", TESSA, 1000 }, { "potions:mana", HANA, 1000 } })
            assert.equal("Mana potions to Hana Light, Tank food to Tessa Shield", ns.Guild.RulesText(ns.Guild.Extras().rules))
            assert.truthy(printed():find("Guild Master shared a guild template (Alchemy to Plain Member, Mana potions to "
                .. "Hana Light, Tank food to Tessa Shield)", 1, true), printed())
            assert.is_false(ns.Guild.InUse())
            assert.equal(0, ns.Routes.Count(), "nothing applies until the player turns the guild rules on")
            shareExtras(OFFICER, REV + 5, { { "food:fishing", FINN } })
            assert.equal(OFFICER, ns.Guild.Extras().from)
            assert.equal("Fishing food to Finn Angler", ns.Guild.RulesText(ns.Guild.Extras().rules))
        end)

        it("turned on: a change is taken with the chat line that names every rule (pick 5A)", function()
            shareTemplate(GM, REV, { { profession = ALCHEMY, to = MEMBER } })
            ns.Guild.SetUse(true)
            quiet()
            shareExtras(GM, REV, { { "food:tank", TESSA, 1000 } })
            assert.truthy(printed():find("Guild rules updated by Guild Master: Alchemy to Plain Member, Tank food to Tessa "
                .. "Shield. Turn them off any time with /mw guild.", 1, true), printed())
            assert.is_true(ns.Guild.InUse())
            assert.equal(2, ns.Routes.Count())
        end)

        it("the same rules again with a newer revision (every Publish sends them): taken, no second chat line", function()
            guildRules({ { "food:tank", TESSA, 1000 } })
            quiet()
            shareExtras(GM, REV + 10, { { "food:tank", TESSA, 1000 } })
            assert.equal(REV + 10, ns.Guild.Extras().rev)
            assert.equal("", printed())
        end)

        it("turned off: taken without a word, and nothing applies", function()
            shareTemplate(GM, REV)
            ns.Guild.SetUse(false)
            quiet()
            shareExtras(GM, REV, { { "food:tank", TESSA } })
            assert.equal("", printed())
            assert.equal(1, #ns.Guild.Extras().rules)
            assert.equal(0, ns.Routes.Count())
            assert.is_false(ns.Guild.Template().use, "and the player's choice stays")
        end)

        it("drops a member's, a stranger's, another channel's, an older one and one from the future", function()
            shareTemplate(GM, REV)
            shareExtras(MEMBER, REV, { { "food:tank", MEMBER } })
            assert.is_nil(ns.Guild.Extras(), "rank 3 can't publish")
            shareExtras(GM, REV, { { "food:tank", TESSA } }, MEMBER)
            assert.is_nil(ns.Guild.Extras(), "a copy names its author: the author's rank is checked")
            for _, m in ipairs(ns.Guild.EncodeExtras(REV, GM, extras({ { "food:tank", TESSA } }))) do hear(GM, m, "PARTY") end
            assert.is_nil(ns.Guild.Extras())
            shareExtras(GM, WowStub.state.serverTime + ns.Guild.FUTURE + 5, { { "food:tank", TESSA } })
            assert.is_nil(ns.Guild.Extras())
            shareExtras(GM, REV, { { "food:tank", TESSA } })
            shareExtras(GM, REV - 5, { { "food:tank", WARR } })
            assert.equal(TESSA, ns.Guild.Extras().rules[1].to)
            assert.equal("pending", ns.Guild.OfferExtras("No Body", GM, REV + 9, extras({ { "food:tank", WARR } })),
                "a sender the roster doesn't know waits for it")
            ns.Fire("GUILD_ROSTER_UPDATE")
            assert.equal(TESSA, ns.Guild.Extras().rules[1].to)
        end)

        it("any member passes a copy on; a rule for someone outside the guild is left out", function()
            shareTemplate(GM, REV)
            shareExtras(MEMBER, REV, { { "food:tank", TESSA }, { "potions:healing", "No Body" } }, GM)
            local x = ns.Guild.Extras()
            assert.equal(GM, x.from)
            assert.equal(MEMBER, x.via)
            assert.equal("Tank food to Tessa Shield", ns.Guild.RulesText(x.rules))
        end)

        it("an empty message clears them", function()
            guildRules({ { "food:tank", TESSA } })
            assert.equal(1, ns.Routes.Count())
            shareExtras(GM, REV + 5, {})
            assert.equal(0, #ns.Guild.Extras().rules)
            assert.equal(0, ns.Routes.Count())
        end)

        it("at login everyone asks for both; a holder of newer food and potion rules answers with those only", function()
            ns.Guild.Ask("test")
            assert.same({ "Q2|0", "D2|0" }, sent())
            guildRules({ { "food:tank", TESSA } })
            WowStub.state.addonMessages = {}
            hear(MEMBER, "D2|0")
            assert.same({}, sent(), "a member waits a moment before answering")
            WowStub.runTimers(10)
            assert.same({ "C2|" .. REV .. "|Guild Master|1/1|food:tank=Tessa Shield:0" }, sent())
            WowStub.state.addonMessages = {}
            WowStub.state.now = WowStub.state.now + 31
            hear(MEMBER, "D2|" .. (REV + 50))
            assert.same({ "Q2|" .. REV, "D2|" .. REV }, sent(), "theirs is newer: this one asks")
        end)

        it("rules in the guild master's name they never published are corrected by their Mailworthy", function()
            WowStub.state.guild.rank = 0
            assert(ns.Guild.DraftAdd(TESSA, "food:tank"))
            assert(ns.Guild.Publish())
            local mine = ns.Guild.Extras().rev
            WowStub.state.addonMessages = {}
            shareExtras(MEMBER, mine + 50, { { "food:tank", MEMBER } }, ME)
            assert.equal(TESSA, ns.Guild.Extras().rules[1].to)
            assert.is_true(ns.Guild.Extras().rev > mine + 50)
            assert.same({ "C2|" .. ns.Guild.Extras().rev .. "|" .. ME .. "|1/1|food:tank=Tessa Shield:1000" }, sent())
            assert.truthy(printed():find("you never published", 1, true))
        end)

        it("a revision the guild master published a template at is no pass for forged food rules (Codex review)", function()
            WowStub.state.guild.rank = 0
            assert(ns.Guild.DraftAdd(MEMBER, ALCHEMY))
            assert(ns.Guild.Publish()) -- a template only: no food or potion rules
            local rev = ns.Guild.Template().rev
            assert.is_nil(ns.Guild.Extras())
            shareExtras(MEMBER, rev, { { "food:tank", MEMBER } }, ME) -- in this character's name, at that very revision
            local x = ns.Guild.Extras()
            assert.equal(0, #x.rules, "the forged rule didn't stick")
            assert.is_true(x.rev > rev, "and the real ones (none) went out again, newer")
            assert.equal(1, ns.Routes.Count() - 0, "only the Alchemy rule applies")
            -- the other way round: after that correction, a forged template at the correction's revision
            WowStub.state.addonMessages = {}
            shareTemplate(MEMBER, x.rev, { { profession = ALCHEMY, to = TESSA } }, ME)
            assert.equal(MEMBER, ns.Guild.Template().rules[1].to, "the forged template didn't stick either")
            assert.is_true(ns.Guild.Template().rev > x.rev)
        end)

        it("a cap that changed is a change: the chat line says the rules were updated (Codex review)", function()
            guildRules({ { "food:tank", TESSA, 1000 } })
            quiet()
            shareExtras(GM, REV + 10, { { "food:tank", TESSA, 2500 } })
            assert.equal(2500, ns.Guild.Extras().rules[1].cap)
            assert.truthy(printed():find("Guild rules updated by Guild Master: Tank food to Tessa Shield.", 1, true), printed())
            quiet()
            shareExtras(GM, REV + 20, { { "food:tank", TESSA } })
            assert.is_nil(ns.Guild.Extras().rules[1].cap)
            assert.truthy(printed():find("Guild rules updated by Guild Master", 1, true), "the cap taken off is a change too")
        end)

        it("/mw feature guildTemplate off: nothing is heard", function()
            MailworthyDB.features.guildTemplate = false
            shareExtras(GM, REV, { { "food:tank", TESSA } })
            assert.is_nil(ns.Guild.Extras())
        end)

        it("damaged saved rules are read as none, never an error", function()
            shareTemplate(GM, REV)
            ns.Guild.SetUse(true)
            MailworthyDB.guildExtras = { [ns.Guild.Key()] = { rev = REV, from = GM, rules = { 7, { to = {} }, { food = "tank" },
                { to = TESSA, food = "cake" }, { to = TESSA, profession = 171, food = "tank" } } } }
            assert.equal(0, ns.Routes.Count())
            assert.equal("no rules", ns.Guild.RulesText(ns.Guild.AllRules()))
            MailworthyDB.guildExtras = "junk"
            assert.is_nil(ns.Guild.Extras())
            assert.is_table(ns.Report.Build() and ns.Guild.ReportLines())
        end)
    end)

    describe("at the mailbox: food", function()
        it("the guild's fisher gets the fishing food, whatever its price under the cap (pick 4A)", function()
            guildRules({ { "food:fishing", FINN, 1000 } })
            food(1, CATFISH, { price = 22 })
            local r = row(CATFISH)
            assert.equal(FINN, r.to)
            assert.equal("Fishing food: the guild's Fishing food rule", r.reason)
            assert.same({ "Me", "Guild" }, segments(r.item))
            prices[WowStub.link(CATFISH, "Bristle Whisker Catfish")] = 1000
            assert.is_true(row(CATFISH).to ~= FINN, "at the cap: the normal rule")
        end)

        it("pick 3A: stat food only within 20 levels of the member; the row's Guild still sends it", function()
            guildRules({ { "food:tank", TESSA, 1000 } })
            food(1, STEW)
            food(2, BISQUE)
            assert.equal(TESSA, row(STEW).to, "a level 45 food, Tessa is 60")
            local bisque = row(BISQUE)
            assert.equal("keep", bisque.where)
            assert.equal("you can eat it, and you have no tank", bisque.reason, "a level 15 food is left off her rule")
            assert.same({ "Me", "Guild" }, segments(bisque.item), "my click wins")
            ns.Routes.Choose(bisque.item, bisque.item.choices[1].key)
            assert.equal(TESSA, row(BISQUE).to)
            ns.Routes.ClearPicks()
            member(TESSA).level = 22
            assert.equal(TESSA, row(BISQUE).to, "Tessa at 22 gets the Bisque")
            assert.is_true(row(STEW).to ~= TESSA, "and is too young for the Stew")
            member(TESSA).level = 34
            assert.equal(TESSA, row(BISQUE).to, "19 levels past it")
            member(TESSA).level = 35
            assert.equal("keep", row(BISQUE).where, "20 levels past it")
        end)

        it("Fishing food: old enough is enough", function()
            guildRules({ { "food:fishing", FINN } })
            food(1, CATFISH)
            member(FINN).level = 60
            assert.equal(FINN, row(CATFISH).to)
            member(FINN).level = 14
            assert.is_true(row(CATFISH).to ~= FINN, "too young to eat it")
        end)

        it("a member whose level the roster doesn't give, or who left the guild, gets nothing; no pick either once gone", function()
            guildRules({ { "food:tank", TESSA } })
            food(1, STEW)
            assert.equal(TESSA, row(STEW).to)
            member(TESSA).level = nil
            local r = row(STEW)
            assert.is_true(r.to ~= TESSA)
            assert.same({ "Me", "Guild" }, segments(r.item), "still a member: the row's Guild sends it")
            for i, m in ipairs(WowStub.state.guild.members) do
                if m.name == TESSA then table.remove(WowStub.state.guild.members, i) end
            end
            r = row(STEW)
            assert.is_true(r.to ~= TESSA)
            assert.is_nil(segments(r.item), "no switch: no one to send it to")
        end)

        it("pick 2A: with no tank of your own, the guild's tank before your other characters", function()
            MailworthyDB.characters[ns.Characters.Key("Other Alt", ns.Characters.Realm(), "Alliance")] = { name = "Other Alt",
                realm = ns.Characters.Realm(), faction = "Alliance", class = "PRIEST", level = 46, talents = false, professions = {} }
            food(1, STEW)
            assert.equal("Other Alt", row(STEW).to, "no guild rule: any of your characters old enough")
            guildRules({ { "food:tank", TESSA } })
            assert.equal(TESSA, row(STEW).to)
        end)

        it("your own characters first: a food one of them is best for never goes to the guild", function()
            guildRules({ { "food:caster", HANA } })
            food(1, RAPTOR)
            local r = row(RAPTOR)
            assert.equal("keep", r.where)
            assert.equal("your mage eats it", r.reason)
        end)

        it("your own binding first, however well the guild's rule fits; its kind's guild rule is left out", function()
            WowStub.state.class = { "Rogue", "ROGUE", 4 } -- (no Intellect food is this character's own)
            guildRules({ { "food:caster", OFFICER }, { "food:healer", HANA } })
            member(OFFICER).level, member(HANA).level = 20, 20
            food(1, RAPTOR)
            assert.equal(OFFICER, row(RAPTOR).to, "Intellect food: the guild's caster before its healer")
            ns.Routes.Add(BOB, ns.Routes.FOOD.healer) -- Intellect food fits a healer second best
            local r = row(RAPTOR)
            assert.equal(BOB, r.to, "friends before the guild")
            assert.same({ "Me", "Friend", "Guild" }, segments(r.item))
            for _, route in ipairs(ns.Routes.List()) do
                assert.is_false(route.scope == "guild" and route.food == "healer", "the guild's Healer food rule is left out")
            end
        end)

        it("a rule naming this character is left out; Send food to who eats it off: no food rule takes anything", function()
            guildRules({ { "food:tank", ME }, { "food:fishing", FINN } })
            assert.equal(1, ns.Routes.Count())
            food(1, CATFISH)
            assert.equal(FINN, row(CATFISH).to)
            ns.Config.Set("sendFood", false)
            assert.is_true(row(CATFISH).to ~= FINN)
        end)

        it("never past a lock or a bank pin; guild rules off: nothing goes to the guild", function()
            guildRules({ { "food:fishing", FINN } })
            local it = food(1, CATFISH)
            assert.equal(FINN, row(CATFISH).to)
            ns.Locks.ToggleItem(CATFISH, it.hyperlink, "spec")
            assert.equal("keep", row(CATFISH).where)
            ns.Locks.ToggleItem(CATFISH, it.hyperlink, "spec")
            assert.equal(FINN, row(CATFISH).to)
            ns.Guild.SetUse(false)
            assert.is_true(row(CATFISH).to ~= FINN)
        end)
    end)

    describe("at the mailbox: potions", function()
        before_each(function() ns.Config.Set("keepBest", false) end) -- (its own case below)

        it("each kind to its member, by the member's level: old enough, and less than 20 levels past it", function()
            guildRules({ { "potions:healing", HANA, 1000 }, { "potions:mana", OFFICER, 1000 } })
            potion(1, MAJOR_HEALING)
            potion(2, SUPERIOR_HEALING)
            potion(3, MAJOR_MANA)
            assert.equal(HANA, row(MAJOR_HEALING).to)
            assert.equal("Healing potions go to Hana Light", row(MAJOR_HEALING).reason)
            assert.equal(OFFICER, row(MAJOR_MANA).to)
            local superior = row(SUPERIOR_HEALING)
            assert.is_true(superior.to ~= HANA, "level 35: Hana is 25 levels past it")
            assert.same({ "Me", "Guild" }, segments(superior.item))
            member(HANA).level = 44
            assert.is_true(row(MAJOR_HEALING).to ~= HANA, "too young for a level 45 potion")
            assert.equal(HANA, row(SUPERIOR_HEALING).to)
        end)

        it("a mana potion never to a warrior, a rogue or a member whose class the roster doesn't give, by pick neither", function()
            guildRules({ { "potions:mana", WARR }, { "potions:healing", WARR } })
            potion(1, MAJOR_MANA)
            potion(2, MAJOR_HEALING)
            assert.equal(WARR, row(MAJOR_HEALING).to)
            local mana = row(MAJOR_MANA)
            assert.is_true(mana.to ~= WARR)
            assert.is_nil(segments(mana.item), "no Guild on its switch")
            member(WARR).classID = nil
            mana = row(MAJOR_MANA)
            assert.is_true(mana.to ~= WARR)
            assert.is_nil(segments(mana.item))
            member(WARR).classID = 5
            assert.equal(WARR, row(MAJOR_MANA).to, "a priest in the roster now")
        end)

        it("me first: the best potion this character can use stays before the guild's rule", function()
            ns.Config.Set("keepBest", true)
            guildRules({ { "potions:healing", FINN } })
            potion(1, MINOR_HEALING)
            potion(2, SUPERIOR_HEALING) -- needs level 35: this character is 30
            assert.equal("keep", row(MINOR_HEALING).where, "the best one it can use")
            member(FINN).level = 40
            assert.equal(FINN, row(SUPERIOR_HEALING).to)
        end)

        it("your own potions binding first, and its kind's guild rule is left out", function()
            guildRules({ { "potions:healing", HANA } })
            ns.Routes.Add(BOB, ns.Routes.POTIONS.healing)
            potion(1, MAJOR_HEALING)
            assert.equal(BOB, row(MAJOR_HEALING).to)
            assert.equal(1, ns.Routes.Count())
        end)
    end)

    describe("counting for the guild (pick 6A)", function()
        it("a guild food rule's mail carries its tag, and the export's template lists profession rules only", function()
            guildRules({ { "food:fishing", FINN } }, { { profession = ALCHEMY, to = MEMBER } })
            food(1, CATFISH, { count = 10 })
            local r = row(CATFISH)
            assert.same({ key = ns.Guild.Key(), what = "food:fishing", rev = REV }, r.item.result.guild)
            local tag = ns.Contributions.Tag({ attached = { { item = r.item, count = 10 } } })
            assert.same({ key = ns.Guild.Key(), what = "food:fishing", rev = REV, units = 10 }, tag)
            assert.is_true(ns.Contributions.Count(FINN, tag))
            local export = MailworthyAPI.v1.GetGuildExport("Bank Of Azeroth")
            assert.equal(10, export.givers[1].itemsAllTime)
            assert.same({ { professionSkillLineId = ALCHEMY, recipientName = MEMBER } }, export.template.rules)
        end)
    end)

    describe("editing (guild master and officers)", function()
        before_each(function() WowStub.state.guild.rank = 0 end)

        it("DraftAdd: one rule per kind, a second replaces it; no Mana potions rule for a warrior; a member can't", function()
            local r = assert(ns.Guild.DraftAdd(TESSA, "food:tank", "WARRIOR"))
            assert.same({ to = TESSA, food = "tank", cap = ns.Routes.DEFAULT_CAP }, r)
            local again, was = ns.Guild.DraftAdd(WARR, "food:tank")
            assert.equal(WARR, again.to)
            assert.equal(TESSA, was)
            assert.equal(1, #ns.Guild.DraftExtras())
            local none, why = ns.Guild.DraftAdd(WARR, "potions:mana", "WARRIOR")
            assert.is_nil(none)
            assert.equal("a warrior has no mana", why)
            assert(ns.Guild.DraftAdd(HANA, "potions:mana", "PRIEST"))
            assert.is_nil(ns.Guild.DraftAdd(HANA, "food:cake"))
            assert.is_true(ns.Guild.DraftChanged())
            ns.Guild.DraftStepCap("food:tank", 1)
            assert.equal(2500, ns.Guild.DraftGet("food:tank").cap)
            assert.is_true(ns.Guild.DraftRemove("potions:mana"))
            assert.equal(1, #ns.Guild.DraftExtras())
            WowStub.state.guild.rank = 3
            assert.is_nil(ns.Guild.DraftAdd(TESSA, "food:healer"))
        end)

        it("a damaged draft (an entry that is no rule) is read without it, never an error (Codex review)", function()
            assert(ns.Guild.DraftAdd(TESSA, "food:tank"))
            local d = MailworthyDB.guildDrafts[ns.Guild.Key()]
            d.extras = { false, 7, { to = TESSA, food = "tank", cap = 1000 }, { to = {} }, "x" }
            assert(ns.Guild.DraftAdd(HANA, "potions:healing"))
            assert.equal("Healing potions to Hana Light, Tank food to Tessa Shield", ns.Guild.RulesText(ns.Guild.DraftExtras()))
            assert.is_true(ns.Guild.DraftChanged())
            ns.RoutesUI.ShowGuild()
            assert.equal("guild", ns.RoutesUI.View())
            MailworthyDB.guildExtras = { [ns.Guild.Key()] = { rev = 5, from = GM, rules = 5 } }
            assert.same({}, ns.Guild.ExtraRules())
            ns.RoutesUI.Refresh()
        end)

        it("the Guild window: Add a rule, Healing potions; then Food and what they eat; Publish sends both messages", function()
            ns.RoutesUI.ShowGuild()
            assert.equal("Guild rules", ns.RoutesUI.TITLE.guild, "pick 7A: the name its switch already has")
            _G.MailworthyFriendsAdd:Click()
            pick(HANA)
            assert.equal("Healing potions", _G.MailworthyFriendsProfession1:GetText())
            assert.equal("Mana potions", _G.MailworthyFriendsProfession2:GetText())
            assert.equal("Food (the buffed food they eat: pick which next)", _G.MailworthyFriendsProfession3:GetText())
            assert.truthy(_G.MailworthyFriendsProfession4:GetText():find("Alchemy", 1, true), "then the professions")
            _G.MailworthyFriendsProfession1:Click()
            assert.equal("guild", ns.RoutesUI.View())
            assert.equal("Healing potions to Hana Light", ns.Guild.RulesText(ns.Guild.DraftExtras()))
            _G.MailworthyFriendsAdd:Click()
            pick(TESSA)
            assert.equal("Food (the buffed food they eat: pick which next)", _G.MailworthyFriendsProfession2:GetText(),
                "Tessa is a warrior: no Mana potions row")
            _G.MailworthyFriendsProfession2:Click()
            assert.equal("add", ns.RoutesUI.View())
            assert.equal("Tank food (Stamina and Armor food)", _G.MailworthyFriendsProfession1:GetText())
            assert.is_true(ns.Widgets.IsToggled(_G.MailworthyFriendsProfession2), "a warrior: Strength food is lit")
            _G.MailworthyFriendsBack:Click()
            assert.equal("Healing potions", _G.MailworthyFriendsProfession1:GetText(), "Back: what Tessa can get")
            _G.MailworthyFriendsProfession2:Click()
            _G.MailworthyFriendsProfession1:Click()
            assert.equal("guild", ns.RoutesUI.View())
            assert.equal("Healing potions to Hana Light, Tank food to Tessa Shield", ns.Guild.RulesText(ns.Guild.DraftExtras()))
            assert.truthy(_G.MailworthyFriendsRemove1:IsShown())
            _G.MailworthyFriendsCapUp2:Click()
            assert.equal(2500, ns.Guild.DraftGet("food:tank").cap)
            WowStub.state.addonMessages = {}
            _G.MailworthyFriendsPublish:Click()
            _G.MailworthyFriendsPublish:Click()
            local rev = WowStub.state.serverTime
            assert.same({ "T2|" .. rev .. "|" .. ME .. "|0/0|",
                "C2|" .. rev .. "|" .. ME .. "|1/2|potions:healing=Hana Light:1000",
                "C2|" .. rev .. "|" .. ME .. "|2/2|food:tank=Tessa Shield:2500" }, sent())
            assert.truthy(printed():find("Guild template published: Healing potions to Hana Light, Tank food to Tessa Shield. "
                .. "Members who turn the guild rules on mail these materials, food and potions.", 1, true), printed())
            assert.is_true(ns.Guild.InUse())
            assert.equal(2, ns.Routes.Count())
            assert.equal("Send again", _G.MailworthyFriendsPublish:GetText())
            -- Remove one, publish: the rest goes out again, in its own message
            _G.MailworthyFriendsRemove1:Click()
            _G.MailworthyFriendsRemove1:Click()
            assert.equal("Tank food to Tessa Shield", ns.Guild.RulesText(ns.Guild.DraftExtras()))
            assert.equal("Publish to guild", _G.MailworthyFriendsPublish:GetText())
        end)

        it("a guild that never had food or potion rules publishes its template alone, as before", function()
            assert(ns.Guild.DraftAdd(MEMBER, ALCHEMY))
            WowStub.state.addonMessages = {}
            assert(ns.Guild.Publish())
            assert.equal(1, #sent())
            assert.truthy(sent()[1]:find("^T2|"))
            assert.is_nil(ns.Guild.Extras())
        end)

        it("a member's view: the rules in force, why one is left out here, the count on the template line", function()
            WowStub.state.guild.rank = 3
            guildRules({ { "food:tank", ME }, { "potions:healing", HANA } }, { { profession = ALCHEMY, to = MEMBER } })
            ns.RoutesUI.ShowGuild()
            local text = {}
            for i = 1, 3 do text[i] = ns.RoutesUI.Frame():GetParent() and _G["MailworthyFriendsRemove" .. i]:IsShown() end
            assert.same({ false, false, false }, text, "a rule in force has no buttons")
            assert.truthy(ns.RoutesUI.GuildText(ns.Guild.Template(), false, nil, 2):find("3 rules", 1, true))
            assert.equal("that's you", ns.Guild.Why(ns.Guild.Extras().rules[2], {}, {}, ME))
            assert.truthy(table.concat(ns.Guild.ReportLines(), "\n"):find("guild rule left out: Tank food to " .. ME, 1, true))
            assert.truthy(table.concat(ns.Guild.ReportLines(), "\n"):find("guild rule Healing potions to Hana Light: roster "
                .. "yes, level 60, class PRIEST", 1, true))
        end)
    end)
end)
