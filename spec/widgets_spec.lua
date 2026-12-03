-- Button labels stay inside their borders (2026-11-07: "button text commonly runs over the button
-- borders"), the mailbox window's binding rows name the recipient's skill, and the settings' Guild
-- button says where the guild rules stand.
local loadAddon = require("spec.support.load_addon")

describe("widgets and labels", function()
    local ns

    before_each(function()
        ns = loadAddon()
        ns.Fire("PLAYER_LOGIN")
    end)

    it("FitFont: the normal font when it fits, the small one when not, cut only when even that doesn't", function()
        local W = ns.Widgets
        assert.same({ 1, false }, { W.FitFont(182, 150) })
        assert.same({ 1, false }, { W.FitFont(182, 166) }, "exactly the room inside the border")
        assert.same({ 2, false }, { W.FitFont(182, 200, 160) })
        assert.same({ 2, true }, { W.FitFont(182, 260, 220) })
        assert.same({ 1, false }, { W.FitFont(182, nil) }, "can't measure: left as it is")
    end)

    it("a button's label switches to the small font after SetText when it runs over, and back", function()
        local widths = { GameFontNormal = 7, GameFontNormalSmall = 5 } -- pixels per character
        local font = "GameFontNormal"
        _G.GameFontNormal, _G.GameFontNormalSmall = { name = "GameFontNormal" }, { name = "GameFontNormalSmall" }
        local cut
        local fs = {
            GetUnboundedStringWidth = function() return #ns.Widgets.lastText * widths[font] end,
            SetWidth = function(_, w) cut = w > 0 and w or nil end,
        }
        local b = ns.Widgets.Button(_G.UIParent, "", 182, function() end, "MailworthyTestButton")
        rawset(b, "GetFontString", function() return fs end)
        rawset(b, "GetWidth", function() return 182 end)
        rawset(b, "SetNormalFontObject", function(_, f) font = f.name end)
        local function set(text)
            ns.Widgets.lastText = text
            b:SetText(text)
        end
        set("Friends...")
        assert.equal("GameFontNormal", font)
        set(string.rep("x", 30)) -- 210 normal, 150 small
        assert.equal("GameFontNormalSmall", font)
        assert.is_nil(cut)
        set(string.rep("x", 40)) -- 200 small: cut at the border
        assert.equal(166, cut)
        set("Done")
        assert.equal("GameFontNormal", font)
        assert.is_nil(cut)
        _G.GameFontNormal, _G.GameFontNormalSmall = nil, nil
    end)

    -- operator, 2026-11-30: "i dont like the ... collapsing labels" ("Me" and "Guild" were "..." and "Gu...").
    it("Grow: a button as wide as its label needs, never under its least, the least when it can't measure", function()
        local W = ns.Widgets
        local label, fsWidth = "Me", nil
        local fs = {
            GetUnboundedStringWidth = function() return #label * 9 end,
            SetWidth = function(_, w) fsWidth = w end,
        }
        local b = W.Button(_G.UIParent, "Me", 34, function() end, "MailworthyTestGrow")
        local width
        rawset(b, "SetWidth", function(_, w) width = w end)
        assert.equal(34, W.Grow(b, 34), "no font string to measure (the stub): the least")
        rawset(b, "GetFontString", function() return fs end)
        assert.equal(34, W.Grow(b, 34), "18 px of text and the art's edges fit the least")
        label = "Gladwrap"
        assert.equal(72 + W.PAD, W.Grow(b, 34), "a long name: its own width plus the art's edges")
        assert.equal(72 + W.PAD, width)
        assert.equal(0, fsWidth, "the label itself is never cut")
        assert.equal(72, W.LabelWidth(fs))
        assert.is_nil(W.LabelWidth({ GetStringWidth = function() return 0 end }), "nothing measured")
        assert.is_nil(W.LabelWidth(nil))
    end)

    -- UX review, 2026-11-30: "Not for Gladwrap", "Ideas (3)", "More (2/3)" were cut on fixed widths.
    it("AutoGrow: a button takes the width its label needs after every SetText, and its least again after", function()
        local W = ns.Widgets
        local widths = { GameFontNormal = 7, GameFontNormalSmall = 6 } -- pixels per character
        local font, text, width, cut = "GameFontNormal", "", 124, nil
        _G.GameFontNormal, _G.GameFontNormalSmall = { name = "GameFontNormal" }, { name = "GameFontNormalSmall" }
        local fs = {
            GetUnboundedStringWidth = function() return #text * widths[font] end,
            SetWidth = function(_, w) cut = w > 0 and w or nil end,
        }
        local b = W.Button(_G.UIParent, "", 124, function() end, "MailworthyTestAutoGrow")
        rawset(b, "GetFontString", function() return fs end)
        rawset(b, "GetWidth", function() return width end)
        rawset(b, "SetWidth", function(_, w) width = w end)
        rawset(b, "SetNormalFontObject", function(_, f) font = f.name end)
        local function set(t)
            text = t
            b:SetText(t)
        end
        assert.equal(b, W.AutoGrow(b))
        assert.equal(124, W.Least(b))
        set("Not for Bob") -- 77 px: the normal font, its least
        assert.same({ "GameFontNormal", 124 }, { font, width })
        set("Not for Gladwrap") -- 112 normal, 96 small: the small font fits the least (124 less its 16 of art)
        assert.same({ "GameFontNormalSmall", 124 }, { font, width })
        set("Not for Bartholomeus the Third") -- 180 small: it grows, never cut
        assert.same({ "GameFontNormalSmall", 180 + W.PAD }, { font, width })
        assert.is_nil(cut)
        assert.equal(180 + W.PAD, W.WidthOf(b, 124))
        set("Not for Bob")
        assert.same({ "GameFontNormal", 124 }, { font, width }, "back to its least")
        -- a button that doesn't grow is cut as before; one the client can't measure keeps its default
        assert.is_nil(W.Least(W.Button(_G.UIParent, "x", 50, function() end, "MailworthyTestNoGrow")))
        assert.equal(70, W.WidthOf(_G.MailworthyTestNoGrow, 70))
        _G.GameFontNormal, _G.GameFontNormalSmall = nil, nil
    end)

    -- UX review, 2026-11-30, the mechanical rest (M1, M4, M5, M6).
    it("Under: the y under a label as it is drawn, never less than the gap the code guessed", function()
        local W = ns.Widgets
        local function label(h) return { GetStringHeight = function() return h end } end
        assert.equal(-78 - 48, W.Under({}, -78, 48), "can't measure: the old gap")
        assert.equal(-78 - 48, W.Under(label(30), -78, 48), "shorter than the gap: the gap")
        assert.equal(-78 - 64, W.Under(label(60), -78, 48), "three lines: its height and 4")
        assert.equal(-78 - 60, W.Under(label(60), -78, 48, 0))
    end)

    it("FitHost: a button under one of Blizzard's windows takes the width its text needs, never under its least", function()
        local W = ns.Widgets
        local text = "Mailworthy: bank"
        local b = WowStub.newWidget("Button", "MailworthyTestHost")
        local width
        rawset(b, "SetWidth", function(_, w) width = w end)
        assert.equal(b, W.FitHost(b, 170))
        assert.equal(170, width, "nothing to measure: its least")
        rawset(b, "GetFontString", function() return { GetUnboundedStringWidth = function() return #text * 8 end } end)
        -- after every SetText, by the hook FitHost installed (Codex review: the spec called FitHost again
        -- instead, and passed with the hook gone)
        b:SetText(text)
        assert.equal(170, width, "128 px of text fits")
        text = "Mailworthy: bank (12) and a glyph"
        b:SetText(text)
        assert.equal(#text * 8 + 24, width, "a longer text: the button follows")
        text = "Mailworthy: bank"
        b:SetText(text)
        assert.equal(170, width, "and back to its least")
    end)

    it("PlaceSegments: side by side from the anchor, skipping what doesn't show", function()
        local W = ns.Widgets
        local anchor = WowStub.newWidget("Button", "MailworthyTestAnchor")
        local a, b, c = WowStub.newWidget("Button"), WowStub.newWidget("Button"), WowStub.newWidget("Button")
        assert.equal(6 + 44 + 36, W.PlaceSegments({ { a, 44 }, { b, nil }, { c, 36 } }, anchor, "RIGHT", 6))
        assert.same({ "LEFT", anchor, "RIGHT", 6, 0 }, rawget(a, "points").LEFT)
        assert.is_nil(rawget(b, "points"))
        assert.same({ "LEFT", anchor, "RIGHT", 50, 0 }, rawget(c, "points").LEFT)
    end)

    it("NameAndStatus: the status keeps its own width, the name takes what is left", function()
        local W = ns.Widgets
        local frame = WowStub.newWidget("Frame", "MailworthyTestList")
        local win = { width = 460, at = function(w, x, y, point) w:SetPoint(point or "TOPLEFT", frame, point or "TOPLEFT", x, y) end }
        local row = { text = WowStub.newWidget("FontString"), status = WowStub.newWidget("FontString") }
        rawset(row.status, "GetUnboundedStringWidth", function() return 120 end)
        W.NameAndStatus(win, row, "[Pattern: Robe of the Archmage]", "BA  not in your bags", -80, 90)
        assert.equal("[Pattern: Robe of the Archmage]", row.text.text)
        assert.equal("BA  not in your bags", row.status.text)
        assert.equal(460 - 28 - 24 - 90 - 10 - 120 - 10, rawget(row.text, "w"))
        assert.same({ "TOPRIGHT", frame, "TOPRIGHT", -24 - 90 - 10, -85 }, rawget(row.status, "points").TOPRIGHT)
        -- Codex review, 2026-11-30: a status wider than what is left overlapped the name's least 60 px
        rawset(row.status, "GetUnboundedStringWidth", function() return 270 end)
        W.NameAndStatus(win, row, "[Pattern: Robe of the Archmage]", string.rep("x", 45), -80, 90)
        local room = 460 - 28 - 24 - 90 - 10 - 10
        assert.equal(60, rawget(row.text, "w"), "the name keeps its least")
        assert.equal(room - 60, rawget(row.status, "w"), "the status is the one that is cut")
        assert.is_true(28 + rawget(row.text, "w") + 10 <= 460 - 24 - 90 - 10 - rawget(row.status, "w"), "they never overlap")
    end)

    it("TextHeight: a label's drawn height, nil where the client can't say", function()
        local W = ns.Widgets
        assert.equal(37, W.TextHeight({ GetStringHeight = function() return 36.2 end }))
        assert.is_nil(W.TextHeight({ GetStringHeight = function() return 0 end }))
        assert.is_nil(W.TextHeight({ GetStringHeight = function() error("boom") end }))
        assert.is_nil(W.TextHeight({}))
        assert.is_nil(W.TextHeight(nil))
    end)

    it("a binding row names the recipient's skill and the guild", function()
        assert.equal(" |cff888888(guild, skill 120)|r", ns.MailWindow.RouteTags(true, 120))
        assert.equal(" |cff888888(skill 40)|r", ns.MailWindow.RouteTags(false, 40))
        assert.equal(" |cff888888(guild)|r", ns.MailWindow.RouteTags(true, nil))
        assert.equal("", ns.MailWindow.RouteTags(false, nil))
    end)

    it("Send holds when a fresh scan sends an item somewhere the list didn't show (Codex review)", function()
        local function mail(itemID, to) return { itemID = itemID, result = { to = to } } end
        local changed = ns.MailWindow.Changed
        assert.same({}, changed({ mail(1, "Smith"), mail(2) }, { mail(1, "Smith"), mail(2) }, "Bank"))
        assert.same({}, changed({ mail(1, "Smith") }, { mail(1, "Smith"), mail(9) }, "Bank"), "new item, bank alt")
        assert.same({}, changed({ mail(1, "Smith") }, { mail(9, "Smith") }, "Bank"), "new item, a shown friend")
        assert.same({}, changed({ mail(1, "Smith"), mail(2) }, { mail(2) }, "Bank"), "an item gone: fewer mails")
        local c = changed({ mail(1, "Smith") }, { mail(1, "Jold") }, "Bank")
        assert.equal(1, #c)
        assert.equal("Smith", c[1].was)
        assert.equal("Jold", c[1].to)
        assert.equal(1, #changed({ mail(1, "Smith") }, { mail(1) }, "Bank"), "a friend's item now to the bank alt")
        assert.equal(1, #changed({ mail(1, "Smith") }, { mail(9, "Ann") }, "Bank"), "a new item to someone unseen")
        -- Codex re-review: the bank alt changed in Settings beside the list; one item ID, two items
        assert.equal(1, #changed({ mail(1) }, { mail(1) }, "Old Bank", "New Bank"), "the bank alt changed after the preview")
        assert.equal(1, #changed({ mail(1, "Smith") }, { mail(9) }, "Old Bank", "New Bank"), "a new item to the new bank alt")
        local function green(link, to) return { itemID = 15210, link = link, result = { to = to } } end
        local list = { green("[Raider Shortsword of the Tiger]"), green("[Raider Shortsword of the Monkey]", "Bob") }
        assert.same({}, changed(list, list, "Bank"), "two suffixes of one item ID, two recipients: unchanged")
        -- Codex review, 2026-11-08: an item the list showed under Staying, now in the mail.
        local c2 = changed({}, { mail(1081) }, "Bank", "Bank", { mail(1081) })
        assert.equal(1, #c2)
        assert.equal("Staying", c2[1].was)
        assert.equal(1, #changed(list, { green("[Raider Shortsword of the Tiger]", "Bob"),
            green("[Raider Shortsword of the Monkey]", "Bob") }, "Bank"))
        -- Codex review, 2026-11-08: Return to sender splits one item by stacks; restacked between the
        -- preview and Send, the same two recipients would get other amounts.
        local function cloth(n, to) return { itemID = 2592, link = "[Wool Cloth]", count = n, result = { to = to } } end
        local shownSplit = { cloth(20, "Bob"), cloth(10) }
        assert.same({}, changed(shownSplit, { cloth(20, "Bob"), cloth(10) }, "Bank"))
        local c3 = changed(shownSplit, { cloth(15, "Bob"), cloth(15) }, "Bank")
        assert.equal(2, #c3)
        assert.equal("Bob", c3[1].to)
        assert.equal(15, c3[1].count)
        assert.equal(20, c3[1].wasCount)
    end)

    -- One placer and one follower for the windows docked to one that isn't ours (the bank dock, the vendor
    -- dock; tester, 2026-12-03: "mailworthy vendor menu needs to dock to the merchant window").
    describe("docked windows (Widgets.Dock, Widgets.Docker)", function()
        local f, host
        local function measured(widget, right, width, left)
            rawset(widget, "GetRight", function() return right end)
            rawset(widget, "GetWidth", function() return width end)
            rawset(widget, "GetEffectiveScale", function() return 1 end)
            rawset(widget, "GetLeft", left and function() return left end or nil)
        end
        local function point(name) return (rawget(f, "points") or {})[name] end
        before_each(function()
            f = WowStub.newWidget("Frame", "SpecDocked")
            host = WowStub.newWidget("Frame", "SpecHost")
            f:Show() -- the stub's own widgets start hidden
            host:Show()
            measured(UIParent, 1000, 1000)
            measured(f, nil, 300)
            measured(host, 400, 300, 100)
        end)
        after_each(function()
            for _, key in ipairs({ "GetRight", "GetWidth", "GetEffectiveScale", "GetLeft" }) do rawset(UIParent, key, nil) end
        end)

        it("Dock: right with its gap, else left with its own, else the screen's edge; the middle with no host on screen", function()
            local W = ns.Widgets
            assert.equal("right", W.Dock(f, host, 48, 8))
            assert.same({ "TOPLEFT", host, "TOPRIGHT", 48, 0 }, point("TOPLEFT"))
            measured(host, 700, 300, 400) -- 700 + 48 + 300 is past the screen; 400 - 8 - 300 is on it
            assert.equal("left", W.Dock(f, host, 48, 8))
            assert.same({ "TOPRIGHT", host, "TOPLEFT", -8, 0 }, point("TOPRIGHT"))
            assert.is_nil(point("TOPLEFT"), "one anchor: the old one is cleared")
            measured(host, 900, 800, 100)
            assert.equal("screen", W.Dock(f, host, 48, 8))
            assert.equal(UIParent, point("TOPRIGHT")[2])
            host:Hide()
            assert.equal("center", W.Dock(f, host, 48, 8))
            assert.equal("center", W.Dock(f, nil, 48, 8))
            assert.truthy(point("CENTER"))
        end)

        it("Dock: a host scaled differently is measured in the docked window's own units", function()
            rawset(host, "GetEffectiveScale", function() return 2 end)
            measured(UIParent, 1000, 1000)
            rawset(host, "GetRight", function() return 340 end) -- 680 on a screen of 1000: 680 + 8 + 300 fits
            assert.equal("right", ns.Widgets.Dock(f, host, 8, 8))
            rawset(host, "GetRight", function() return 360 end) -- 720: it doesn't
            rawset(host, "GetLeft", function() return 180 end)  -- 360 - 8 - 300 is on screen
            assert.equal("left", ns.Widgets.Dock(f, host, 8, 8))
        end)

        it("Docker: follows a host that changes, puts a shown window beside one it isn't beside yet, leaves a docked one", function()
            local d = ns.Widgets.Docker(f, 8, 8)
            assert.is_nil(d.Side())
            f:Hide()
            assert.is_true(d.Follow(host), "a new host")
            assert.is_nil(d.Side(), "hidden: nothing is placed")
            f:Show()
            assert.is_false(d.Follow(host), "the same host")
            assert.equal("right", d.Side(), "shown and not beside it yet: placed")
            local placed = point("TOPLEFT")
            assert.is_false(d.Follow(host))
            assert.equal(placed, point("TOPLEFT"), "docked: left alone")
            local other = WowStub.newWidget("Frame", "SpecOtherHost")
            other:Show()
            measured(other, 900, 800, 100)
            assert.is_true(d.Follow(other), "another window took its place")
            assert.equal("screen", d.Side())
            assert.equal(other, d.Host())
            measured(other, 400, 300, 100) -- it made room: the next look docks it
            assert.is_false(d.Follow(other))
            assert.equal("right", d.Side())
            assert.is_true(d.Follow(nil), "the host went away")
            assert.equal("right", d.Side(), "left where it was")
            assert.equal("center", d.Place(nil))
        end)
    end)

    describe("two presses (Widgets.ConfirmButton; UX review U7)", function()
        local W, b, done
        before_each(function()
            W = ns.Widgets
            done = 0
            b = W.ConfirmButton(ns.RoutesUI.Frame(), "Remove", "Sure?", 80, function() done = done + 1 end,
                "MailworthyTestConfirm")
        end)

        it("the first press asks, the second within 3 seconds acts", function()
            b:Click()
            assert.equal(0, done)
            assert.equal("Sure?", b:GetText())
            assert.is_true(W.Armed(b))
            WowStub.state.now = WowStub.state.now + 2
            b:Click()
            assert.equal(1, done)
            assert.equal("Remove", b:GetText())
            assert.is_false(W.Armed(b))
        end)

        it("too late: the second press asks again; the timer puts the label back", function()
            b:Click()
            WowStub.state.now = WowStub.state.now + 4
            b:Click()
            assert.equal(0, done, "past 3 seconds: a new first press")
            assert.equal("Sure?", b:GetText())
            WowStub.runTimers(3)
            assert.equal("Remove", b:GetText())
            assert.is_false(W.Armed(b))
        end)

        it("the highlight moving to another button or the window closing cancels it", function()
            b:Click()
            ns.Nav.Select(_G.MailworthyFriendsDone)
            assert.is_false(W.Armed(b))
            assert.equal("Remove", b:GetText())
            b:Click()
            ns.Nav.Select(b) -- moving onto itself keeps it
            assert.is_true(W.Armed(b))
            ns.RoutesUI.Frame():Hide()
            assert.is_false(W.Armed(b))
            b:Click()
            b:Click()
            assert.equal(1, done)
        end)

        it("a new label waits until the button is not asking", function()
            b:Click()
            W.SetConfirmText(b, "Send again")
            assert.equal("Sure?", b:GetText())
            W.Disarm(b)
            assert.equal("Send again", b:GetText())
        end)
    end)

    it("the Mail routing list's guild line says where the guild rules stand", function()
        local text = ns.RoutesUI.GuildLineText
        assert.same({ "Switched off (/mw feature guildTemplate on).", nil }, { text(false, "Guildies", nil) })
        assert.same({ "Not in a guild.", nil }, { text(true, nil, nil) })
        assert.same({ "No guild template yet.", nil }, { text(true, "Guildies", nil) })
        assert.same({ "From Gm Name: 0 rules |cff33ff99(new)|r", "Use guild rules" },
            { text(true, "Guildies", { from = "Gm Name", rules = {} }) })
        assert.same({ "From Gm Name: 1 rule", "Guild rules: on" },
            { text(true, "Guildies", { from = "Gm Name", use = true, rules = { {} } }) })
        assert.same({ "From the mark: 2 rules", "Guild rules: off" },
            { text(true, "Guildies", { from = "Gm Name", use = false, rules = { {}, {} } }, "the mark") })
    end)
end)
