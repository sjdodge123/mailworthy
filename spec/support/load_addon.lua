-- Load the addon the way the client does: every file listed in the .toc,
-- in order, each called with (addonName, namespace).
require("spec.support.wow_stub")

local ROOT = "Mailworthy/"

local function tocFiles()
    local files = {}
    for line in io.lines(ROOT .. "Mailworthy.toc") do
        if line ~= "" and not line:match("^##") then
            files[#files + 1] = (line:gsub("\\", "/"))
        end
    end
    return files
end

--- `saved` (optional): SavedVariables as an older build left them,
--- { db = MailworthyDB, charDB = MailworthyCharDB }, in place before the files load.
return function(saved)
    WowStub.reset()
    if saved then _G.MailworthyDB, _G.MailworthyCharDB = saved.db, saved.charDB end
    local ns = {}
    for _, file in ipairs(tocFiles()) do
        local chunk = assert(loadfile(ROOT .. file))
        chunk("Mailworthy", ns)
    end
    ns.Init()
    -- Guard rail (operator, 2026-12-10: "weve had a few release break some functionality"). The addon
    -- catches a handler's or a listener's error and logs it, so the game goes on (ns.Fire, Util.Signal);
    -- in a spec that made a broken feature a passing test unless the spec read the log itself. Every log
    -- line that reports an error now fails the spec it happens in, at the line that logged it. A spec
    -- that breaks something on purpose says so first: WowStub.expectErrors = true (cleared at every load).
    local add = ns.Log.Add
    ns.Log.Add = function(area, fmt, ...)
        add(area, fmt, ...)
        if WowStub.expectErrors then return end
        local ok, msg = pcall(string.format, fmt, ...)
        msg = ok and msg or tostring(fmt)
        if area == "error" or msg:find("error", 1, true) then
            error(string.format("an error was caught and logged: [%s] %s", tostring(area), msg), 0)
        end
    end
    -- spec/verdict_kinds_spec.lua: every verdict's wording changed, so a decision that read the
    -- text instead of the kind fails the critical path run under it.
    if rawget(_G, "MAILWORTHY_SPEC_REWORD") then
        for _, def in pairs(ns.Valuation.KINDS) do def.text = "(reworded) " .. def.text end
    end
    return ns
end
