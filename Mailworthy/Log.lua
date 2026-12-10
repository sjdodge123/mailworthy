-- Diagnostics log for /mw report: hooks, presses, locks, sends and mail events
-- (account-wide, so a report from the bank alt holds the main's session too). Also read
-- outside the game from the SavedVariables file (rl-companion), so each line carries its date.
local _, ns = ...

local Log = {}
ns.Log = Log

Log.MAX = 300
Log.SLACK = 50 -- lines past MAX before the oldest go, in one move (not one shift per line)

--- Pure: keep the newest `max` lines of `log` (in place), once it is `slack` lines over.
function Log.Trim(log, max, slack)
    local extra = #log - max
    if extra <= (slack or 0) then return end
    for i = 1, max do log[i] = log[i + extra] end
    for i = #log, max + 1, -1 do log[i] = nil end
end

function Log.Add(area, fmt, ...)
    local log = MailworthyDB and MailworthyDB.log
    if type(log) ~= "table" then return end
    local ok, msg = pcall(string.format, fmt, ...)
    if not ok then msg = tostring(fmt) end
    log[#log + 1] = string.format("%s %s [%s] %s", date("%m-%d %H:%M:%S"), ns.PlayerName and ns.PlayerName() or "?",
        area, msg)
    Log.Trim(log, Log.MAX, Log.SLACK)
end

-- An error of Mailworthy's own that it caught (a handler's, a listener's, a hook's, a tooltip line's): the
-- game goes on, and nothing said so, so a window that didn't open or a tag that wasn't drawn looked like
-- "sometimes it doesn't come up" (operator, 2026-12-10; pick 6A on media/route-override-prototype.html:
-- "One chat line, once a session"). Every place that catches one logs it through Log.Caught, never
-- Log.Add: the call says what it is, not the line's wording (Codex review, 2026-12-10: a guard that read
-- the text for "error" tripped on an item called Terror Wing). What the game refuses (an addon message's
-- result code, its own UI error text) is no error of ours and stays a plain line.
Log.ERROR_NOTE = "something went wrong and a window or a tag may be missing. /mw report has the details."
local told, caught = false, 0
--- Has this session's error line been printed (specs)?
function Log.Told() return told end
--- How many errors were caught this session (/mw report).
function Log.CaughtCount() return caught end

--- Log an error Mailworthy caught, as Log.Add does, and say so in chat the first time in a session.
function Log.Caught(area, fmt, ...)
    caught = caught + 1
    Log.Add(area, fmt, ...)
    if not told then
        told = true
        if ns.Print then pcall(ns.Print, Log.ERROR_NOTE) end
    end
end

--- The log, newest last; at most MAX lines (what is past them waits for the next trim).
function Log.Lines()
    local log = MailworthyDB and type(MailworthyDB.log) == "table" and MailworthyDB.log or {}
    if #log > Log.MAX then Log.Trim(log, Log.MAX, 0) end
    return log
end
