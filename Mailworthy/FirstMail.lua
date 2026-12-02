-- The first mail Mailworthy sends a player (operator, 2026-12-01: "lets keep a local list of all first
-- time mail recipients starting with this pr, for the first time we ever send mail to someone (not an
-- alt) we should add a message that this postage was automatically delivered via mailworthy", "mail
-- worthy addon avaliable on curseforge").
--
-- The list (MailworthyDB.firstMail, realm|name -> { name, realm, at }) starts empty with this build:
-- every player a Mailworthy run mails, once the game confirms the mail (MAIL_SEND_SUCCESS), whatever
-- the mail carried. This account's own characters and the saved bank alt (Ledger.IsOwn) are never on
-- it and never get the note. A mail to a player not on it carries Mailworthy's note as its body; every
-- other mail has none (operator, 2026-11-11: a body leaves a letter to delete after its items, so it
-- is one letter per player, ever). A mail the game refused leaves the player off the list: the next
-- mail carries the note. Only Mailworthy's own runs: a mail the player sends by hand is not counted.
local _, ns = ...

local FirstMail = {}
ns.FirstMail = FirstMail

FirstMail.NOTE = "This postage was automatically delivered via Mailworthy.\n\nMailworthy addon available on CurseForge."

local Util = ns.Util

--- realm|name, the way the list keys a player; nil for no name.
function FirstMail.Key(to, realm)
    local name = Util.NameKey(to)
    if not name then return nil end
    return tostring(realm or "?") .. "|" .. name
end

local function realm() return (ns.Characters.Realm()) end

--- The list (created on first use).
function FirstMail.Store() return Util.Store(MailworthyDB, "firstMail") end

--- Is `to` a player this account plays (its characters on this realm, the saved bank alt)?
local function own(to) return ns.Ledger.IsOwn(to) end

--- Has a Mailworthy run already mailed `to` (this realm)?
function FirstMail.Known(to)
    local key = FirstMail.Key(to, realm())
    return key ~= nil and type(Util.Table(MailworthyDB.firstMail)[key]) == "table"
end

--- The body of a mail to `to`: the note for a player Mailworthy never mailed (not one of this
--- account's), else "". "" with the switch off (`/mw feature firstMailNote off`).
function FirstMail.Body(to)
    if not ns.Features.On("firstMailNote") then return "" end
    if not Util.NameKey(to) or own(to) or FirstMail.Known(to) then return "" end
    return FirstMail.NOTE
end

--- A mail to `to` went (the game confirmed it): `to` is on the list from now on. True when it was
--- added just now. Never this account's own characters.
function FirstMail.Remember(to, at)
    local key = FirstMail.Key(to, realm())
    if not key or own(to) then return false end
    local store = FirstMail.Store()
    if type(store[key]) == "table" then return false end
    store[key] = { name = ns.Characters.Clean(to) or tostring(to), realm = realm(), at = at or Util.Now() }
    return true
end

--- How many players are on the list (every realm), for /mw report.
function FirstMail.Count()
    local n = 0
    for _, entry in pairs(Util.Table(MailworthyDB and MailworthyDB.firstMail)) do
        if type(entry) == "table" then n = n + 1 end
    end
    return n
end
