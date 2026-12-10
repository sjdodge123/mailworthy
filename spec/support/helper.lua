-- Loaded by busted before the specs (.busted: helper). One job: an error the addon caught that no spec
-- expected (WowStub.caught, spec/support/load_addon.lua) fails the run, also when a pcall in the addon
-- swallowed the guard's own raise and every assertion passed.
--   - when a spec ends: its own (busted counts the spec as a success as well as an error: the run still
--     fails, which is what matters);
--   - when the next spec starts, and when a file and the run end: one caught in a spec's after_each,
--     which busted runs after "test end" (Codex review, 2026-12-10: it failed the next spec, or after
--     the last spec nothing at all). It is reported against the block it was found in.
require("spec.support.wow_stub")
local busted = require("busted")

local function drain()
    local caught = WowStub.caught
    WowStub.caught = {}
    return #caught > 0 and table.concat(caught, "\n") or nil
end

busted.subscribe({ "test", "end" }, function(element, parent, status)
    local message = drain()
    if message and status == "success" then busted.publish({ "error", "it" }, element, parent, message, "") end
    return nil, true
end)

local function leftover(kind)
    return function(element, parent)
        local message = drain()
        if message then
            busted.publish({ "error", kind }, element, parent, "caught after the spec before this point ended"
                .. " (its after_each, or a timer): " .. message, "")
        end
        return nil, true
    end
end
busted.subscribe({ "test", "start" }, leftover("it"))
busted.subscribe({ "file", "end" }, leftover("file"))
busted.subscribe({ "suite", "end" }, leftover("suite"))
