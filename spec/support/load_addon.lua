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
    -- catches a handler's or a listener's error and logs it (Log.Caught), so the game goes on; in a spec
    -- that made a broken feature a passing test unless the spec read the log itself. Every caught error
    -- now fails the spec it happens in: raised at the line that logged it, and, because a pcall further
    -- up can swallow that too (Codex review, 2026-12-10: LedgerHooks around Paybacks.AfterSend), kept in
    -- WowStub.caught, which spec/support/helper.lua checks when the spec ends. A spec that breaks
    -- something on purpose says so first: WowStub.expectErrors = true (cleared at every load).
    local caught = ns.Log.Caught
    ns.Log.Caught = function(area, fmt, ...)
        caught(area, fmt, ...)
        if WowStub.expectErrors then return end
        local ok, msg = pcall(string.format, fmt, ...)
        msg = string.format("an error was caught and logged: [%s] %s", tostring(area), ok and msg or tostring(fmt))
        WowStub.caught[#WowStub.caught + 1] = msg
        error(msg, 0)
    end
    -- spec/verdict_kinds_spec.lua: every verdict's wording changed, so a decision that read the
    -- text instead of the kind fails the critical path run under it.
    if rawget(_G, "MAILWORTHY_SPEC_REWORD") then
        for _, def in pairs(ns.Valuation.KINDS) do def.text = "(reworded) " .. def.text end
    end
    return ns
end
