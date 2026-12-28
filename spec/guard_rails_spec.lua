-- Guard rails (operator, 2026-12-10: "weve had a few release break some functionality. I want to setup
-- some institutional guard rails and make it more stable"; AGENTS.md "Stability"). They test the tests
-- and the source's shape, not a feature:
--   1. an error the addon catches and logs (Log.Caught) fails the spec it happens in
--      (spec/support/load_addon.lua, spec/support/helper.lua);
--   2. a button is built by Widgets (AGENTS "Windows and labels": "One way to build each thing"), except
--      the ones listed here with why. The list only ever gets shorter: a new one fails until it uses
--      Widgets.Button or is added here on purpose, in a PR that says so.
local loadAddon = require("spec.support.load_addon")

describe("guard rails", function()
    describe("an error the addon catches and logs", function()
        it("fails the spec it happens in: an event handler's, at the event", function()
            local ns = loadAddon()
            ns.On("BAG_UPDATE_DELAYED", function() error("a handler broke") end)
            local ok, err = pcall(ns.Fire, "BAG_UPDATE_DELAYED")
            assert.is_false(ok)
            assert.truthy(tostring(err):find("an error was caught and logged", 1, true))
            assert.truthy(tostring(err):find("a handler broke", 1, true))
            WowStub.caught = {} -- this spec caught the guard's raise itself: nothing left for helper.lua
        end)

        it("and a listener's (Util.Signal), and one caught under another area", function()
            local ns = loadAddon()
            local s = ns.Util.Signal("spec area")
            s.Add(function() error("a listener broke") end)
            assert.is_false((pcall(s.Fire)))
            assert.is_false((pcall(ns.Log.Caught, "ui", "%s: fold summary error: %s", "MailworthyFrame", "boom")))
            WowStub.caught = {}
        end)

        -- Codex review, 2026-12-10: the guard read every log line for the word, so a skipped stack of
        -- "Terror Wing" failed a spec, and the game refusing an addon message (its result code) did too.
        it("is told from an ordinary line by the call, never by its wording", function()
            local ns = loadAddon()
            assert.is_true((pcall(ns.Log.Add, "vendor", "skipped %s (bag 0 slot 3): locked", "[Terror Wing]")))
            assert.is_true((pcall(ns.Log.Add, "comms", "ask (A2) on %s", "GUILD error 3")))
            assert.same({}, WowStub.caught)
            assert.equal(0, ns.Log.CaughtCount())
        end)

        -- Codex review, 2026-12-10: LedgerHooks runs Paybacks.AfterSend under a pcall, which swallowed the
        -- guard's raise with the listener's error: the spec passed. What was caught is also kept, and
        -- spec/support/helper.lua fails the spec with it when it ends.
        it("is kept for the end of the spec when a pcall in the addon swallows the guard's raise", function()
            local ns = loadAddon()
            local swallowed = pcall(function()
                ns.Log.Caught("error", "%s listener: %s", "needs note", "boom")
            end)
            assert.is_false(swallowed)
            assert.equal(1, #WowStub.caught)
            assert.truthy(WowStub.caught[1]:find("[error] needs note listener: boom", 1, true))
            loadAddon()
            assert.equal(1, #WowStub.caught, "a later load doesn't hide it")
            WowStub.caught = {} -- (left there, helper.lua fails this spec: checked by hand when it was written)
        end)

        -- Codex review, 2026-12-10 (second pass): these caught an error of Mailworthy's own and said nothing.
        it("the needs note, the mail hooks and a fold bar's title no longer drop an error unsaid", function()
            local ns = loadAddon()
            ns.Fire("PLAYER_LOGIN")
            WowStub.expectErrors = true
            local function caughtBy(fn)
                local before = ns.Log.CaughtCount()
                fn()
                return ns.Log.CaughtCount() - before
            end
            local needs = ns.Paybacks.MyNeeds
            ns.Paybacks.MyNeeds = function() error("needs broke") end
            assert.equal(1, caughtBy(function()
                ns.Paybacks.AfterSend({ other = "Bob Surname", items = { { itemID = 2589 } }, at = 1, counted = true,
                    dir = "sent" })
            end))
            ns.Paybacks.MyNeeds = needs
            local crafters = ns.Routes.AltCrafters
            ns.Routes.AltCrafters = function() error("crafters broke") end
            assert.equal(1, caughtBy(function() assert.same({}, ns.SetupUI.Suggestions()) end))
            ns.Routes.AltCrafters = crafters
            local frame = ns.Vendor.Frame()
            ns.Widgets.FoldOptions(frame, { title = function() error("title broke") end })
            assert.equal(1, caughtBy(function() ns.Widgets.FoldSummary(frame) end))
        end)

        it("every place that catches an error logs it through Log.Caught", function()
            for line in io.lines("Mailworthy/Mailworthy.toc") do
                if line ~= "" and not line:match("^##") then
                    local n = 0
                    for code in io.lines("Mailworthy/" .. line:gsub("\\", "/")) do
                        n = n + 1
                        code = code:gsub("%-%-.*$", "")
                        -- (the game's own error text, UI_ERROR_MESSAGE, is no error of ours)
                        if code:find("Log%.Add%(") and code:find("error: %s", 1, true) and not code:find("UI error", 1, true) then
                            error(string.format("%s:%d logs a caught error with Log.Add: use Log.Caught", line, n))
                        end
                        assert.is_nil(code:find('Log%.Add%(%s*"error"'), line .. ":" .. n .. ": the error area is Log.Caught's")
                    end
                end
            end
        end)

        it("a spec that breaks something on purpose says so first; the next load expects none again", function()
            local ns = loadAddon()
            WowStub.expectErrors = true
            local after = false
            ns.On("BAG_UPDATE_DELAYED", function() error("on purpose") end)
            ns.On("BAG_UPDATE_DELAYED", function() after = true end)
            ns.Fire("BAG_UPDATE_DELAYED")
            assert.is_true(after, "in game the other handlers still run")
            local logged = false
            for _, line in ipairs(ns.Log.Lines()) do logged = logged or line:find("on purpose", 1, true) ~= nil end
            assert.is_true(logged)
            assert.same({}, WowStub.caught)
            loadAddon()
            assert.is_nil(WowStub.expectErrors)
        end)
    end)

    -- Pick 6A (operator, 2026-12-10): in game a caught error was silent.
    describe("an error caught in game", function()
        local function notes(ns)
            local n = 0
            for _, line in ipairs(WowStub.printed) do
                if line:find(ns.Log.ERROR_NOTE, 1, true) then n = n + 1 end
            end
            return n
        end

        it("says so in chat once a session, under whatever area it was caught; the log has each one", function()
            local ns = loadAddon()
            WowStub.expectErrors = true
            assert.is_false(ns.Log.Told())
            ns.Log.Add("comms", "ask (A2) on GUILD error 3") -- the game refused a message: no error of ours
            assert.equal(0, notes(ns))
            ns.On("BAG_UPDATE_DELAYED", function() error("a scan broke") end)
            ns.Fire("BAG_UPDATE_DELAYED")
            assert.equal(1, notes(ns))
            assert.is_true(ns.Log.Told())
            ns.Fire("BAG_UPDATE_DELAYED")
            ns.Log.Caught("ui", "row tooltip error: %s", "boom")
            assert.equal(1, notes(ns), "once: every bag update would repeat it")
            assert.equal(3, ns.Log.CaughtCount())
            assert.truthy(ns.Report.Build():find("errors caught this session: 3", 1, true), "/mw report counts them")
            local logged = 0
            for _, line in ipairs(ns.Log.Lines()) do
                if line:find("a scan broke", 1, true) then logged = logged + 1 end
            end
            assert.equal(2, logged, "the log has each one")
        end)

        it("a tooltip line's error, caught under its own area, says so too", function()
            local ns = loadAddon()
            WowStub.expectErrors = true
            ns.Log.Caught("bankalt", "tooltip error: %s", "boom")
            assert.equal(1, notes(ns))
        end)

        it("a session with no error says nothing", function()
            local ns = loadAddon()
            ns.Fire("PLAYER_LOGIN")
            ns.Fire("BAG_UPDATE_DELAYED")
            assert.equal(0, notes(ns))
            assert.equal(0, ns.Log.CaughtCount())
        end)
    end)

    describe("one way to build a button", function()
        -- file -> how many buttons it builds itself, and why Widgets.Button doesn't fit.
        local ALLOWED = {
            ["BankDock.lua"] = 2,      -- a list row (a whole-row press), and the button under the bank window
            ["Board.lua"] = 1,         -- an item's card (all of it is the press), its move mark, a place's cover
            ["MailButton.lua"] = 1,    -- the button under the mail window (created on UIParent, then parented)
            ["MailRows.lua"] = 1,      -- a list row
            ["MinimapButton.lua"] = 1, -- round, on the minimap
            ["PadKey.lua"] = 1,        -- hidden: the target of an override binding, never drawn
            ["Vendor.lua"] = 2,        -- a list row, and the button under the merchant window
        }

        local function tocFiles()
            local files = {}
            for line in io.lines("Mailworthy/Mailworthy.toc") do
                if line ~= "" and not line:match("^##") then files[#files + 1] = (line:gsub("\\", "/")) end
            end
            return files
        end

        -- A file's code without its comments, as one string: a call written over several lines is still one.
        local function source(file)
            local lines = {}
            for line in io.lines("Mailworthy/" .. file) do lines[#lines + 1] = (line:gsub("%-%-.*$", "")) end
            return table.concat(lines, "\n")
        end

        -- What CreateFrame is asked for in `code`: { buttons = n, unknown = { "kind", ... } }. A type that
        -- isn't written out as a string (a variable, a call) can't be told from a button: it is listed
        -- (Codex review, 2026-12-10: `local kind = "Button"; CreateFrame(kind)` and a single-quoted or
        -- multi-line call passed the first version).
        local function frames(code)
            local found = { buttons = 0, unknown = {} }
            local function read(arg)
                arg = arg:gsub("%s+$", "")
                local kind = arg:match('^"([^"]*)"$') or arg:match("^'([^']*)'$")
                if not kind then
                    found.unknown[#found.unknown + 1] = arg
                elseif kind:find("Button", 1, true) then
                    found.buttons = found.buttons + 1
                end
            end
            -- called, or handed to pcall / a guarded call with its arguments after it (Widgets' own idiom;
            -- Codex review, 2026-12-10)
            for arg in code:gmatch("CreateFrame%s*%(%s*([^,%)]*)") do read(arg) end
            for arg in code:gmatch("CreateFrame%s*,%s*([^,%)]*)") do read(arg) end
            return found
        end

        it("the reader itself: quotes of either kind, a call over two lines, a type that isn't written out", function()
            assert.equal(1, frames('CreateFrame("Button", "A", UIParent)').buttons)
            assert.equal(1, frames("CreateFrame('CheckButton', nil, f)").buttons)
            assert.equal(1, frames('local b = CreateFrame(\n    "Button",\n    name)').buttons)
            assert.equal(0, frames('CreateFrame("Frame", "A", UIParent, "BackdropTemplate")').buttons)
            assert.same({ "kind" }, frames('local kind = "Button"\nCreateFrame(kind, name)').unknown)
            assert.equal(1, frames('local ok, b = pcall(CreateFrame, "Button", name, UIParent)').buttons)
            assert.equal(0, frames('pcall(CreateFrame, "Frame", name, UIParent, "BackdropTemplate")').buttons)
            assert.same({ "kind" }, frames("call(CreateFrame, kind)").unknown)
        end)

        it("only Widgets builds one, but for the rows and host buttons listed here", function()
            local found = {}
            for _, file in ipairs(tocFiles()) do
                local f = frames(source(file))
                assert.same({}, f.unknown, file .. ": CreateFrame's type must be written out as a string")
                if file ~= "Widgets.lua" and f.buttons > 0 then found[file] = f.buttons end
            end
            for file, n in pairs(found) do
                assert.is_truthy(ALLOWED[file], file .. " builds a button itself: use Widgets.Button (or Widgets.Grow, "
                    .. "ConfirmButton), or list it in spec/guard_rails_spec.lua with why")
                assert.is_true(n <= ALLOWED[file], string.format("%s builds %d buttons itself, %d allowed: use Widgets.Button",
                    file, n, ALLOWED[file]))
            end
            for file, n in pairs(ALLOWED) do
                assert.equal(n, found[file] or 0, file .. ": fewer buttons of its own than allowed: lower its number here")
            end
        end)

        -- 2026-12-28: a new board button took the name of the bank's "Deposit all", so whatever looked that name up
        -- (a spec, the report, another addon) got the wrong one.
        it("no two frames share a name", function()
            local real, named, twice = _G.CreateFrame, {}, {}
            _G.CreateFrame = function(kind, name, ...)
                if name then
                    if named[name] then twice[#twice + 1] = name end
                    named[name] = true
                end
                return real(kind, name, ...)
            end
            local ok, err = pcall(function()
                local ns = require("spec.support.load_addon")({ db = { features = { leatherBoard = true } } })
                ns.Fire("PLAYER_LOGIN")
            end)
            _G.CreateFrame = real
            assert.is_true(ok, tostring(err))
            assert.is_true(named.MailworthyBoardShelfToAlt and named.MailworthyBoardBankAll, "the board was built")
            assert.same({}, twice)
        end)

        it("no frame comes from XML: the one XML file is the key bindings", function()
            local p = io.popen('ls Mailworthy | grep -i "\\.xml$"')
            local files = {}
            for name in p:lines() do files[#files + 1] = name end
            p:close()
            assert.same({ "Bindings.xml" }, files)
            for line in io.lines("Mailworthy/Bindings.xml") do
                assert.is_nil(line:find("<Button", 1, true) or line:find("<Frame", 1, true), line)
            end
        end)
    end)
end)
