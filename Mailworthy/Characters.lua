-- Known characters (account-wide): every character that logs in with Mailworthy
-- is recorded, so the bank alt is picked from a list instead of typed. Mail
-- can't cross realm or faction, so only same realm + faction are offered.
local _, ns = ...

local Characters = {}
ns.Characters = Characters

local call = ns.Util.Call

--- "First Surname" on Forever (no realm suffix).
function ns.PlayerName()
    return call(GetUnitName, "player", true) or call(UnitName, "player")
end

--- Pure: a name with its spaces collapsed and trimmed, or nil (not a string, empty). Forever names
--- are "First Surname". (Config.Clean.)
function Characters.CleanSpaces(name)
    if type(name) ~= "string" then return nil end
    name = name:gsub("%s+", " "):match("^%s*(.-)%s*$")
    return name ~= "" and name or nil
end

--- Pure: a player name as mail wants it: spaces collapsed, any "-Realm" suffix dropped (guild
--- rosters and addon messages carry one; a Forever name never has a hyphen). (Routes.Clean.)
function Characters.Clean(name)
    name = Characters.CleanSpaces(name)
    if not name then return nil end
    name = name:match("^([^%-]+)") or name
    return Characters.CleanSpaces(name)
end

function Characters.Key(name, realm, faction)
    return string.format("%s|%s|%s", tostring(name), tostring(realm), tostring(faction))
end

-- The realm ----------------------------------------------------------------------------
-- Everything saved per realm (the bank alt, the account's bindings, the mail ledger, the
-- guild template, friends heard from) hangs off the realm's name, so a blank one is never
-- a realm (another addon's author, 2026-11-20: since a client patch `GetRealmName()`
-- returned ""; every character then started an empty "realm", and two realms shared it).
-- Characters.Realm asks, in order:
--   1. the game: `GetRealmName()`, when it is a non-empty string. Only this is ever saved:
--      for the character (MailworthyCharDB.realm) and, with the server ID in its GUID
--      (`Player-<serverID>-<id>`), for the server (MailworthyDB.realmIDs) and the realm
--      (MailworthyDB.realmServers);
--   2. the realm the game last named for this character (MailworthyCharDB.realm), which also
--      teaches the server and realm tables its server ID when that is only known now;
--   3. the realm the game named for another character with this server ID (realmIDs);
--   4. the account's recorded characters: the one realm this name and faction is known on
--      (what an older Mailworthy saved, before 2. existed), unless that record or its realm
--      is known to be of another server, or it was itself made from a server ID (`guess`). Only with a
--      server ID of its own: without one a namesake can't be told from the recorded one;
--   4b. what those characters vouch for: a character found by 4. says which realm its
--      server ID is on (MailworthyDB.realmGuesses), so a character never seen there finds
--      the realm too. Relied on only while the account has no characters recorded on another
--      realm (one the game has not itself put on another server ID): with characters on two
--      realms, one voucher can't say which. A character whose name is recorded on several realms
--      takes the one its own record was found on before (MailworthyCharDB.inferred). On a
--      client that never names the realm nothing else could tell it
--      (operator, 2026-11-20, after build 71037 was read giving "": "Yes, fix it"). A guess,
--      never a fact: two characters vouching for different realms end it (false), the
--      game's own name replaces it, and a character found this way vouches for nothing;
--   5. a placeholder, a realm of its own, so unnamed realms never share a bank alt:
--      "#<serverID>" for a server ID not known to stand for two realms, else one for this
--      character alone: "#<GUID>", or without a whole GUID "#?<token>", a token kept in this
--      character's own saved variables (MailworthyCharDB.realmToken); nil before those load.
-- A server ID the game named two realms for is never trusted again (realmIDs[id] = false):
-- what was recorded from it is forgotten, and it rules out 3. and 4. (a namesake on the
-- other realm). Nothing found by 3. to 5. is saved as a fact.
-- The answer holds while a mailbox is open and while a mail run is on or waits for the
-- game's answer, through the handlers of the event that ends either: what was previewed,
-- sent and logged in one visit is one realm's.
Characters.PLACEHOLDER = "#"
Characters.REALM_SOURCES = {
    game = "the game", saved = "this character's last login", server = "the server ID",
    characters = "this account's characters", siblings = "your other characters on this server",
    placeholder = "a placeholder (no realm known)", unknown = "unknown",
}

--- Pure: a non-empty string, or nil (a blank realm name is no answer).
local function named(v) return type(v) == "string" and v ~= "" and v or nil end

--- Pure: is `realm` a placeholder ("#91"), not a name?
function Characters.IsPlaceholder(realm)
    return type(realm) == "string" and realm:sub(1, 1) == Characters.PLACEHOLDER
end

--- The server ID in this character's GUID ("91" of "Player-91-0ABCDEF0"), or nil.
function Characters.ServerID()
    local guid = call(UnitGUID, "player")
    return type(guid) == "string" and guid:match("^Player%-(%d+)%-%x+$") or nil
end

--- Forget the records made on a server ID's word (Characters.Record's `guess`), except those on `keep`.
local function forgetGuessed(id, keep)
    local characters = ns.Util.Table(MailworthyDB.characters)
    for key, e in pairs(characters) do
        if type(e) == "table" and e.guess == id and e.realm ~= keep then characters[key] = nil end
    end
end

--- The game named `realm` for this character: remember it, and its server ID's realm.
local function learn(realm, id)
    if type(MailworthyCharDB) == "table" and MailworthyCharDB.realm ~= realm then MailworthyCharDB.realm = realm end
    if not id or type(MailworthyDB) ~= "table" then return end
    -- The realm's own server ID, kept even when that ID stops naming a realm (below): it still
    -- tells an old record of this realm from a namesake on another server (Codex review, fifth pass).
    local servers = ns.Util.Store(MailworthyDB, "realmServers")
    if servers[realm] == nil then servers[realm] = id end
    -- The game's word replaces what characters vouched for (4b.): a different guess goes, with
    -- what was recorded on it.
    local guesses = ns.Util.Store(MailworthyDB, "realmGuesses")
    if guesses[id] ~= nil and guesses[id] ~= realm then
        guesses[id] = nil
        forgetGuessed(id, realm)
    end
    -- And a guess that puts this realm on another server ID than its own is ended, with what was
    -- recorded on it (Codex review: those records stayed in this realm's lists).
    for other, guess in pairs(guesses) do
        if guess == realm and other ~= servers[realm] then
            guesses[other] = false
            forgetGuessed(other)
        end
    end
    local ids = ns.Util.Store(MailworthyDB, "realmIDs")
    if ids[id] == nil then
        ids[id] = realm
    elseif ids[id] ~= realm and ids[id] ~= false then
        ids[id] = false -- one server ID, two realms: it doesn't name a realm
        forgetGuessed(id) -- what was recorded on its word is forgotten
        ns.Log.Add("chars", "server ID %s seen on two realms: no longer used to find the realm", tostring(id))
    end
end

--- A character found by its own record vouches for the realm of its server ID (4b.).
local function vouch(realm, id)
    if not id or type(MailworthyDB) ~= "table" then return end
    local guesses = ns.Util.Store(MailworthyDB, "realmGuesses")
    if guesses[id] == nil then
        guesses[id] = realm
        ns.Log.Add("chars", "server ID %s: %s, as this account's characters say", tostring(id), tostring(realm))
    elseif guesses[id] ~= realm and guesses[id] ~= false then
        guesses[id] = false -- two characters, two realms: no guess for this ID any more
        forgetGuessed(id)
        ns.Log.Add("chars", "server ID %s: this account's characters name two realms, no guess", tostring(id))
    end
end

--- The one named realm the account's recorded characters know this name and faction on; or nil
--- and, when they know it on more than one, the set of those realms. Never a record of another server,
--- or one made from a server ID; nor
--- a realm the game has named for another server ID than `id` (MailworthyDB.realmServers: an old
--- record carries no server ID of its own, but its realm may have one by now: Codex review, fourth
--- pass). A sole record of another class, or of a higher level than this character's, is a
--- namesake's (a character never changes class, and never loses a level): nil. Class and level only
--- ever reject the one realm found: they never pick among several (a stale record of a deleted
--- character would then hand its namesake the other realm; Codex review of the vouching).
local function fromCharacters(id)
    local name, faction = ns.PlayerName(), call(UnitFactionGroup, "player")
    if not name or not faction or type(MailworthyDB) ~= "table" then return nil end
    local servers = ns.Util.Table(MailworthyDB.realmServers)
    local _, class = call(UnitClass, "player")
    local level = tonumber((call(UnitLevel, "player")))
    local function same(e)
        if type(e.class) == "string" and type(class) == "string" and e.class ~= class then return false end
        if tonumber(e.level) and level and tonumber(e.level) > level then return false end
        return true
    end
    local found, realms, count, fits = nil, {}, 0, false
    for _, e in pairs(ns.Util.Table(MailworthyDB.characters)) do
        if type(e) == "table" and e.name == name and e.faction == faction and not e.guess
            and (e.server == nil or e.server == id) then
            local realm = named(e.realm)
            if realm and not Characters.IsPlaceholder(realm) and (servers[realm] == nil or servers[realm] == id) then
                if not realms[realm] then realms[realm], count, found = true, count + 1, realm end
                fits = fits or same(e)
            end
        end
    end
    if count > 1 then return nil, realms end
    return count == 1 and fits and found or nil
end

--- The realm this account's characters vouch for on server ID `id` (4b.), when it can be relied
--- on; else nil and why not: "none" (nothing vouched), "ended" (they vouched for two realms, or the
--- game has the vouched realm on another server ID), "open" (the account has characters recorded
--- on another realm, which this ID may be too: one voucher is then not enough). Only a realm the
--- game itself has named for another server ID is counted out; what characters vouch for is not
--- (a mistaken voucher would unlock another server's guess; Codex review of the vouching, third
--- and fourth pass).
local function vouched(id)
    local guess = ns.Util.Table(MailworthyDB.realmGuesses)[id]
    if guess == nil then return nil, "none" end
    local servers = ns.Util.Table(MailworthyDB.realmServers)
    if not named(guess) or (servers[guess] ~= nil and servers[guess] ~= id) then return nil, "ended" end
    for _, e in pairs(ns.Util.Table(MailworthyDB.characters)) do
        local realm = type(e) == "table" and not e.guess and named(e.realm) or nil
        if realm and realm ~= guess and not Characters.IsPlaceholder(realm)
            and (servers[realm] == nil or servers[realm] == id) then
            return nil, "open"
        end
    end
    return guess
end

local function resolve()
    local id = Characters.ServerID()
    local realm = named(call(GetRealmName))
    if realm then
        learn(realm, id)
        return realm, "game"
    end
    realm = type(MailworthyCharDB) == "table" and named(MailworthyCharDB.realm) or nil
    if realm then
        -- The game named it for this character before; its server ID may only be known now (a login
        -- that had no GUID: Codex review, sixth pass).
        learn(realm, id)
        return realm, "saved"
    end
    local known
    if id and type(MailworthyDB) == "table" then known = ns.Util.Table(MailworthyDB.realmIDs)[id] end
    if named(known) then return known, "server" end
    local P = Characters.PLACEHOLDER
    if id and known ~= false then
        -- Not on a server ID known to stand for two realms: a namesake there may be on the other
        -- one, and a record's matching server ID then says nothing (Codex review, second pass). Not
        -- without a server ID either: nothing then tells this character from a namesake (third pass).
        local several
        realm, several = fromCharacters(id)
        local mine = type(MailworthyCharDB) == "table" and MailworthyCharDB or nil
        if realm then
            -- Remembered in this character's own saved variables, to tell its record from a
            -- namesake's that comes to fit later (below). Not a fact: MailworthyCharDB.realm is.
            if mine and mine.inferred ~= realm then mine.inferred = realm end
            vouch(realm, id)
            return realm, "characters"
        end
        -- Its name is recorded on more than one realm: the one its own record was found on before,
        -- when that is still among them. By its own record (never marked a guess: Codex review),
        -- without vouching.
        if several and mine and several[mine.inferred] then return mine.inferred, "characters" end
        -- What this account's characters vouch for on this server ID (4b.): for a character with no
        -- record of its own (a name on several realms means characters on several: never relied on).
        local guess, why = vouched(id)
        if guess and not several then return guess, "siblings" end
        -- Nothing vouched for this server ID, or not enough yet: its own placeholder, as before.
        -- "ended": what was said of this ID can't be relied on and it may stand for two realms, so
        -- a realm of this character alone, below.
        if why ~= "ended" then return P .. id, "placeholder" end
    end
    -- No server ID, or one that stands for two realms: a realm of this character alone. Its GUID,
    -- when it is a whole one (a cut-off one may be shared: Codex review, sixth pass).
    local guid = id and named(call(UnitGUID, "player"))
    if guid then return P .. guid, "placeholder" end
    -- No GUID either: a token of this character's own saved variables (a name can have a namesake
    -- on another realm; Codex review, second pass).
    if type(MailworthyCharDB) ~= "table" then return nil, "unknown" end
    if not named(MailworthyCharDB.realmToken) then
        MailworthyCharDB.realmToken = string.format("%d-%06d", ns.Util.Now(), math.random(0, 999999))
    end
    return P .. "?" .. MailworthyCharDB.realmToken, "placeholder"
end

local held       -- { realm, source }: the last answer
local atMailbox  -- a mailbox is open (MAIL_SHOW .. after MAIL_CLOSED's handlers)
local settling   -- a mail's answer is being handled (through MAIL_SEND_SUCCESS's handlers)

--- Is a mail run on, or a mail of a stopped run still with the game?
local function mailing()
    local mailer = ns.Mailer
    return mailer ~= nil and (mailer.Busy() or (type(mailer.state) == "table" and mailer.state.pending ~= nil))
end

--- Does the last answer hold (a mailbox visit, a mail run, a mail still with the game)?
local function holding()
    return held ~= nil and (atMailbox or settling or mailing()) and true or false
end

--- This character's realm (the key its realm's saved data is kept under) and where it came from
--- (a key of Characters.REALM_SOURCES): see the list above. nil, "unknown" when nothing is known.
function Characters.Realm()
    if holding() then return held[1], held[2] end
    local realm, source = resolve()
    held = { realm, source }
    return realm, source
end

--- A new login, or the mailbox closed: the realm is asked again.
function Characters.ReleaseRealm() atMailbox, settling, held = false, false, nil end

ns.On("MAIL_SHOW", function()
    if mailing() and held then -- a mail of the last visit is still with the game: its realm stands
        atMailbox = true
        return
    end
    atMailbox, held = false, nil
    Characters.Realm()
    atMailbox = true
end)
-- Released once every MAIL_CLOSED handler has run (the ledger commits its pending takes there).
ns.On("MAIL_CLOSED", function() ns.AfterEvent(function() atMailbox = false end) end)
-- This file loads before Mailer.lua, so this runs first: the mail the game just confirmed is
-- credited by the mailer's handler, which clears its "busy" / "pending" before it writes the ledger.
ns.On("MAIL_SEND_SUCCESS", function()
    if not holding() then return end
    settling = true
    ns.AfterEvent(function() settling = false end)
end)

--- "the game says "X"" / "the game gives no realm name (""): using X, from this character's last
--- login; server ID 91", for /mw report.
function Characters.RealmText()
    local raw = call(GetRealmName)
    local realm, source = Characters.Realm()
    local id = Characters.ServerID()
    local said = named(raw) and string.format("the game says %q", raw)
        or string.format("the game gives no realm name (%s)", type(raw) == "string" and string.format("%q", raw) or tostring(raw))
    local using = (source == "game" and realm == raw) and "" or string.format(": using %s, from %s", tostring(realm),
        Characters.REALM_SOURCES[source] or tostring(source))
    return string.format("%s%s; server ID %s", said, using, tostring(id or "unknown"))
end

function Characters.Current()
    return ns.PlayerName(), (Characters.Realm()), call(UnitFactionGroup, "player")
end

local function professions()
    local list = {}
    for _, index in ipairs({ call(GetProfessions) }) do
        local name, _, rank, maxRank, _, _, skillLine = call(GetProfessionInfo, index)
        if name then list[#list + 1] = { name = name, rank = rank, maxRank = maxRank, skillLine = skillLine } end
    end
    return list
end

--- This character's professions right now: { { name, rank, maxRank, skillLine }, ... }.
function Characters.Professions() return professions() end

Characters.MAX_TREES = 5 -- talent trees asked for (three on Forever)

--- This character's talent trees right now, for Food.lua (who eats what: the tree with the most points):
--- { points = { n, ... }, names = { the game's name of each tree, ... } }, or false on a client that
--- doesn't give them (the class alone decides then).
--- `C_SpecializationInfo.GetSpecializationInfo(index)` -> specId, name, description, icon, role,
--- primaryStat, pointsSpent (Blizzard_DeprecatedSpecialization/Deprecated_Specialization_Vanilla.lua in
--- Ketho/wow-ui-source-forever: GetTalentTabInfo is that call; read 2026-12-09, not seen in game).
function Characters.Talents()
    local spec = rawget(_G, "C_SpecializationInfo")
    if type(spec) ~= "table" or type(spec.GetSpecializationInfo) ~= "function" then return false end
    local points, names = {}, {}
    for i = 1, Characters.MAX_TREES do
        local ok, _, name, _, _, _, _, spent = pcall(spec.GetSpecializationInfo, i)
        if not ok or (name == nil and spent == nil) then break end -- past the last tree (an error there too)
        points[i], names[i] = math.max(0, math.floor(tonumber(spent) or 0)), type(name) == "string" and name or ""
    end
    if #points == 0 then return false end
    return { points = points, names = names }
end

function Characters.Describe(entry)
    local profs = {}
    for _, p in ipairs(entry.professions or {}) do
        profs[#profs + 1] = string.format("%s %s/%s", tostring(p.name), tostring(p.rank), tostring(p.maxRank))
    end
    return string.format("%s (%s, %s) %s level %s, professions: %s", tostring(entry.name), tostring(entry.realm),
        tostring(entry.faction), tostring(entry.class), tostring(entry.level),
        #profs > 0 and table.concat(profs, ", ") or "none")
end

function Characters.Record()
    local name, realm, faction = Characters.Current()
    if not name or not realm or not faction then return end
    local _, class = call(UnitClass, "player")
    local entry = {
        name = name, realm = realm, faction = faction, class = class, level = call(UnitLevel, "player"),
        professions = professions(), lastSeen = ns.Util.Now(),
        -- Its talent trees (Food.lua: a food goes to the character it is best for). Recorded from this
        -- version on: a record without the field is a character that hasn't logged in with it yet.
        talents = Characters.Talents(),
    }
    -- Where the realm came from (Characters.Realm): `server` is the GUID's server ID when the game
    -- named the realm for this character (now or before), else what the record already said;
    -- `guess` marks a realm taken from the server ID alone, which never vouches for another character.
    local key = Characters.Key(name, realm, faction)
    local _, source = Characters.Realm()
    local id, old = Characters.ServerID(), MailworthyDB.characters[key]
    entry.server = type(old) == "table" and old.server or nil
    -- A login without a GUID never erases the server ID the record has (Codex review, third pass).
    if id and (source == "game" or source == "saved") then entry.server = id end
    if source == "server" or source == "siblings" then entry.guess = id end
    MailworthyDB.characters[key] = entry
    ns.Log.Add("chars", "recorded %s", Characters.Describe(entry))
    return entry
end

--- Characters this one can mail: same realm and faction, not itself, by name.
function Characters.Mailable()
    local name, realm, faction = Characters.Current()
    local list = {}
    -- A saved record is data: an entry that isn't a table is skipped (Codex review, 2026-12-09: Hand down
    -- bags reads this list in every scan with a spare bag in the bags, HandDown.Alts, and one damaged
    -- entry errored here and took the scan, the bag tags with it).
    for _, entry in pairs(MailworthyDB and type(MailworthyDB.characters) == "table" and MailworthyDB.characters or {}) do
        if type(entry) == "table" and entry.realm == realm and entry.faction == faction and entry.name ~= name then
            list[#list + 1] = entry
        end
    end
    table.sort(list, function(a, b) return tostring(a.name) < tostring(b.name) end)
    return list
end

ns.On("PLAYER_LOGIN", function()
    Characters.ReleaseRealm()
    Characters.Record()
end)

-- A point spent, a respec or a new level: the record's talents and level follow (Food.lua reads them from
-- this account's other characters). Both events are in Forever's PaperDollFrame (Blizzard_UIPanels_Game/
-- Camelot); a client without one never fires it, and the next login records them.
local function talentsChanged()
    if type(MailworthyDB) ~= "table" or type(MailworthyDB.characters) ~= "table" then return end
    local name, realm, faction = Characters.Current()
    local entry = name and realm and faction and MailworthyDB.characters[Characters.Key(name, realm, faction)] or nil
    if type(entry) ~= "table" then return end
    entry.talents = Characters.Talents()
    entry.level = call(UnitLevel, "player") or entry.level
    if ns.Bags then ns.Bags.InputsChanged("talents", true) end
end
ns.On("CHARACTER_POINTS_CHANGED", talentsChanged)
ns.On("PLAYER_TALENT_UPDATE", talentsChanged)
ns.On("PLAYER_LEVEL_UP", function() ns.Util.After(0, talentsChanged) end)
