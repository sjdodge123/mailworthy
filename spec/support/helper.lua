-- Loaded by busted before the specs (.busted: helper). One job: when a spec ends, an error the addon
-- caught that the spec didn't expect (WowStub.caught, spec/support/load_addon.lua) fails it, also when a
-- pcall in the addon swallowed the guard's own raise and the spec's assertions all passed.
require("spec.support.wow_stub")
local busted = require("busted")

busted.subscribe({ "test", "end" }, function(element, parent, status)
    local caught = WowStub.caught
    WowStub.caught = {}
    if #caught > 0 and status == "success" then
        busted.publish({ "error", "it" }, element, parent, table.concat(caught, "\n"), "")
    end
    return nil, true
end)
