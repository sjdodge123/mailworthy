-- Guard rails (operator, 2026-12-10: "weve had a few release break some functionality. I want to setup
-- some institutional guard rails and make it more stable"; AGENTS.md "Stability"). They test the tests
-- and the source's shape, not a feature:
--   1. an error the addon catches and logs fails the spec it happens in (spec/support/load_addon.lua);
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
        end)

        it("and a listener's (Util.Signal), and a line that reports one under another area", function()
            local ns = loadAddon()
            local s = ns.Util.Signal("spec area")
            s.Add(function() error("a listener broke") end)
            assert.is_false((pcall(s.Fire)))
            assert.is_false((pcall(ns.Log.Add, "ui", "%s: fold summary error: %s", "MailworthyFrame", "boom")))
            assert.is_true((pcall(ns.Log.Add, "ui", "vendor dock shown by %s", "spec")), "an ordinary line passes")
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

        it("says so in chat once a session, and only for an error: the log has the rest", function()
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
            ns.Util.Signal("spec area").Add(function() error("a listener broke") end)
            assert.equal(1, notes(ns), "once: every bag update would repeat it")
            local logged = 0
            for _, line in ipairs(ns.Log.Lines()) do
                if line:find("a scan broke", 1, true) then logged = logged + 1 end
            end
            assert.equal(2, logged, "the log has each one")
        end)

        it("a session with no error says nothing", function()
            local ns = loadAddon()
            ns.Fire("PLAYER_LOGIN")
            ns.Fire("BAG_UPDATE_DELAYED")
            assert.equal(0, notes(ns))
        end)
    end)

    describe("one way to build a button", function()
        -- file -> how many buttons it builds itself, and why Widgets.Button doesn't fit.
        local ALLOWED = {
            ["BankDock.lua"] = 2,      -- a list row (a whole-row press), and the button under the bank window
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

        it("only Widgets builds one, but for the rows and host buttons listed here", function()
            local found = {}
            for _, file in ipairs(tocFiles()) do
                if file ~= "Widgets.lua" then
                    local n = 0
                    for line in io.lines("Mailworthy/" .. file) do
                        local code = line:gsub("%-%-.*$", "")
                        if code:find('CreateFrame%(%s*"Button"') or code:find('CreateFrame%(%s*"CheckButton"') then n = n + 1 end
                    end
                    if n > 0 then found[file] = n end
                end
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
    end)
end)
