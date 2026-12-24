-- Saved settings (account-wide, MailworthyDB): the bank alt per realm + faction,
-- the history of names the player confirmed, and the decision-rule settings that
-- Valuation reads. Only values the player touched are saved; everything else is
-- Valuation.DEFAULTS (so the disenchant default keeps following the disenchant addon
-- until the player sets it).
local _, ns = ...

local Config = {}
ns.Config = Config

local Util = ns.Util

Config.MIN_GAIN_STEPS = { 0, 100, 200, 300, 500, 1000, 2000, 5000, 10000, 20000, 50000 }
Config.PCT_STEPS = { 0, 0.1, 0.15, 0.2, 0.25, 0.3, 0.4, 0.5, 0.75, 1 }
Config.MAX_NAMES = 10

local function db()
    Util.Store(MailworthyDB, "settings")
    Util.Store(MailworthyDB, "realms")
    Util.Store(MailworthyDB, "bankAlts")
    Util.Store(MailworthyDB, "names")
    return MailworthyDB
end

--- Collapse spaces; Forever names are "First Surname" (Characters.CleanSpaces).
Config.Clean = ns.Characters.CleanSpaces

local realmKey = Util.RealmKey

-- Settings -------------------------------------------------------------------

-- Settings each character keeps for itself (MailworthyCharDB.settings), over the account's value
-- until it sets one: an enchanter bank alt can sell its dust while the mains keep their materials
-- (operator, 2026-11-13: "a setting to change that suggestion, so that my bank alt can know to AH
-- the materials instead of saving them").
-- keepBest (BestKeep.lua; operator, 2026-12-06): a character's own too, and off on the bank alt until it
-- is set there (Config.Values): the bank alt holds bandages and potions to sell.
-- handDownBags (HandDown.lua; operator, 2026-12-06): a character's own, on everywhere.
-- sendFood (Food.lua; operator, 2026-12-09, pick 8A): a character's own, and off on the bank alt until it
-- is set there, like keepBest: the bank alt holds food to sell.
Config.CHARACTER = { keepProfessionMats = true, matsToBankAlt = true, keepBest = true, handDownBags = true,
    sendFood = true }

local function charSettings()
    if type(MailworthyCharDB) ~= "table" then return {} end
    return Util.Store(MailworthyCharDB, "settings")
end

-- The switch per profession (Valuation.ProfessionMode; operator, 2026-11-29): here / alt / off, saved for
-- this character (MailworthyCharDB.professionModes[key], `key` a crafting profession's skill line ID or a
-- class skill's id). The old "Profession materials" button's values (Config.CHARACTER) stay as they were
-- saved: a profession nobody has set follows them.
local function modes()
    if type(MailworthyCharDB) ~= "table" then return {} end
    return Util.Store(MailworthyCharDB, "professionModes")
end

function Config.Values()
    local s = ns.Valuation.Settings(db().settings, ns.Prices.DisenchantAddonInstalled())
    for key in pairs(Config.CHARACTER) do
        local own = charSettings()[key]
        if own ~= nil then s[key] = own end
    end
    -- Keep my best bandage and potions: on, except on the bank alt, until this character sets it
    -- (operator, 2026-12-06: "Settings toggle", off by default on the bank alt, which holds things to sell).
    if charSettings().keepBest == nil and db().settings.keepBest == nil and Config.IsBankAltHere() then
        s.keepBest = false
    end
    -- Send food to who eats it: the same (operator, 2026-12-09, pick 8A).
    if charSettings().sendFood == nil and db().settings.sendFood == nil and Config.IsBankAltHere() then
        s.sendFood = false
    end
    s.professionModes = {}
    for key, mode in pairs(modes()) do s.professionModes[key] = mode end
    return s
end

--- This character's switch for a profession: "here" / "alt" / "off".
function Config.ProfessionMode(key)
    return ns.Valuation.ProfessionMode(Config.Values(), key)
end

Config.BUSY = "Sending: that can't change until it's done."

--- Set this character's switch for a profession (`mode`: "here" / "alt" / "off"; nil: back to what the
--- old setting says). The items saved the other way on their rows (BankWhere) follow the profession
--- again. Not while a send runs (what is on its way was previewed). Returns what to hand to
--- Config.RestoreProfessionMode to undo it, or nil.
function Config.SetProfessionMode(key, mode, how)
    if ns.Mailer and ns.Mailer.Busy() then
        ns.Print(Config.BUSY)
        return nil
    end
    key = tonumber(key) or key
    if mode ~= nil and mode ~= "here" and mode ~= "alt" and mode ~= "off" then return nil end
    local undo = { key = key, mode = modes()[key], rows = ns.BankWhere and ns.BankWhere.ClearProfession(key) or {} }
    modes()[key] = mode
    ns.Log.Add("config", "profession %s = %s (this character) by %s", tostring(key), tostring(mode), tostring(how))
    if ns.Bags then ns.Bags.InputsChanged("settings", true) end
    return undo
end

--- Undo a Config.SetProfessionMode: the switch as it was saved, and the rows it cleared.
function Config.RestoreProfessionMode(undo)
    if type(undo) ~= "table" or (ns.Mailer and ns.Mailer.Busy()) then return false end
    modes()[undo.key] = undo.mode
    for itemID, entry in pairs(undo.rows or {}) do ns.BankWhere.Restore(itemID, entry) end
    ns.Log.Add("config", "profession %s back to %s (this character)", tostring(undo.key), tostring(undo.mode))
    if ns.Bags then ns.Bags.InputsChanged("settings", true) end
    return true
end

--- This character's switches, one per crafting profession it has, then its class's own skills
--- (ClassSkills: here or off): { { key, name, rank, mode, mats, classSkill, set } }. `set`: the player set
--- this profession's own switch (else `mode` is what the old setting, or the default, says).
function Config.ProfessionSwitches()
    local v, list = Config.Values(), {}
    for _, p in ipairs(ns.Characters.Professions()) do
        local id = tonumber(type(p) == "table" and p.skillLine or p)
        local known = ns.Valuation.PROFESSION_MATS[id or -1]
        if known then
            list[#list + 1] = { key = id, name = known.name, rank = type(p) == "table" and tonumber(p.rank) or nil,
                mode = ns.Valuation.ProfessionMode(v, id), mats = known.mats, set = modes()[id] ~= nil }
        end
    end
    for _, id in ipairs(ns.ClassSkills.OfClass(ns.Classes.Mine())) do
        local skill = ns.ClassSkills.SKILLS[id]
        local mode = ns.Valuation.ProfessionMode(v, id)
        list[#list + 1] = { key = id, name = skill.name, mode = mode == "off" and "off" or "here", mats = skill.items,
            classSkill = true }
    end
    return list
end

function Config.Get(key) return Config.Values()[key] end

local function serverTime()
    local ok, t = pcall(GetServerTime)
    return ok and tonumber(t) or time()
end

--- The first server time Mailworthy saw this realm (recorded at login), for Valuation.ServerDay.
function Config.FirstSeen()
    local _, realm = ns.Characters.Current()
    local entry = Util.Store(db(), "realms", tostring(realm))
    if type(entry.firstSeen) ~= "number" then entry.firstSeen = serverTime() end
    return entry.firstSeen
end

--- Days since launch for the decision rule (nil when the server time is unknown).
function Config.ServerDay()
    return ns.Valuation.ServerDay(serverTime(), Config.FirstSeen())
end

ns.On("PLAYER_LOGIN", function() Config.FirstSeen() end)

-- Saved switches outside the decision rule. glowEverywhere: the locked-item glow
-- in the bags away from the mailbox too (off: only while a mailbox is open).
-- tooltips: how much Mailworthy adds to item tooltips, Config.Tooltips (not a boolean).
-- vendorClosed / bankClosed: the vendor window and the bank window no longer open by themselves when a
-- merchant or the bank opens (Quick setup, step 4; operator, 2026-12-03: "make the vendor and bank sell
-- windows optional parts of the setup page, on by default"). Their buttons and Triangle still open them.
Config.FLAGS = { minimapHidden = true, tagsEverywhere = true, glowEverywhere = true, hidePinWarning = true,
    tooltips = true, hideSuggestions = true, hideNeeds = true, vendorClosed = true, bankClosed = true }

-- Item tooltips (a CurseForge request, 2026-11-14: "make the item tooltip text either reduced or
-- hidden"): "full" (the verdict, its numbers, why it was mailed), "short" (one line: the tag, plus
-- any warning), "off" (none). The Mailworthy window's own rows keep their line: it says what a
-- click on the row does.
Config.TOOLTIPS = { "full", "short", "off" }

function Config.Set(key, value)
    if ns.Valuation.DEFAULTS[key] == nil and not Config.FLAGS[key] then return end
    if Config.CHARACTER[key] then
        charSettings()[key] = value
        ns.Log.Add("config", "%s = %s (this character)", key, tostring(value))
    else
        db().settings[key] = value
        ns.Log.Add("config", "%s = %s", key, tostring(value))
    end
    -- Lazily: the settings window redraws the tags itself when it closes (BankAlt).
    if ns.Bags then ns.Bags.InputsChanged("settings", true) end
end

--- Pure: the next value in `steps` from `value` in direction +1 / -1 (from the
--- nearest step, so a value saved between steps still moves sensibly).
function Config.NextStep(steps, value, dir)
    local nearest, nearestDistance = 1, math.huge
    for i, v in ipairs(steps) do
        local distance = math.abs(v - (value or 0))
        if distance < nearestDistance - 1e-9 then nearest, nearestDistance = i, distance end
    end
    local i = math.max(1, math.min(#steps, nearest + (dir > 0 and 1 or -1)))
    return steps[i]
end

function Config.Step(key, dir)
    local steps = key == "minGain" and Config.MIN_GAIN_STEPS or key == "minGainPct" and Config.PCT_STEPS or nil
    if not steps then return end
    Config.Set(key, Config.NextStep(steps, Config.Get(key), dir))
end

function Config.MinimapShown() return db().settings.minimapHidden ~= true end

--- A saved switch from Config.FLAGS (false until set).
function Config.Flag(key) return db().settings[key] == true end

--- Does the vendor window (`which` "vendor") or the bank window ("bank") open by itself when its merchant
--- or bank opens? On until switched off in Quick setup (operator, 2026-12-03: "on by default"; of two
--- meanings of off, "Doesn't open by itself": the button under the merchant or bank window and Triangle
--- still open it). The feature switches vendorDock / bankDock are checked beside it.
Config.OPENS = { vendor = "vendorClosed", bank = "bankClosed" }
function Config.Opens(which)
    local key = Config.OPENS[which]
    return key ~= nil and not Config.Flag(key)
end

--- Switch it (Quick setup's two buttons). Returns the new state.
function Config.SetOpens(which, on)
    local key = Config.OPENS[which]
    if not key then return nil end
    Config.Set(key, on ~= true)
    return Config.Opens(which)
end

--- How much Mailworthy adds to item tooltips: "full" (the default), "short" or "off".
function Config.Tooltips()
    local v = db().settings.tooltips
    return (v == "short" or v == "off") and v or "full"
end

--- Settings' Item tooltips button: full -> short -> off -> full.
function Config.CycleTooltips()
    local list, now = Config.TOOLTIPS, Config.Tooltips()
    for i, v in ipairs(list) do
        if v == now then
            Config.Set("tooltips", list[i % #list + 1])
            return Config.Tooltips()
        end
    end
end

-- Bank alt --------------------------------------------------------------------

function Config.BankAlt()
    return db().bankAlts[(realmKey())]
end

local function knownEntry(name)
    local lower = name:lower()
    for _, entry in ipairs(ns.Characters.Mailable()) do
        if tostring(entry.name):lower() == lower then return entry end
    end
    return nil
end

function Config.IsKnown(name)
    name = Config.Clean(name)
    return name ~= nil and knownEntry(name) ~= nil
end

local function remember(name, realm, faction)
    local names = db().names
    for i = #names, 1, -1 do
        local e = names[i]
        if e.realm == realm and e.faction == faction and tostring(e.name):lower() == name:lower() then
            table.remove(names, i)
        end
    end
    table.insert(names, 1, { name = name, realm = realm, faction = faction })
    while #names > Config.MAX_NAMES * 4 do table.remove(names) end
end

--- Save the bank alt for this realm + faction. A known character's name is
--- used exactly as recorded (so a typed "roknua themicrulah" can't misspell it).
function Config.SetBankAlt(name)
    name = Config.Clean(name)
    if not name then return nil end
    local entry = knownEntry(name)
    if entry then name = entry.name end
    local key, realm, faction = realmKey()
    db().bankAlts[key] = name
    remember(name, realm, faction)
    ns.Log.Add("config", "bank alt for %s = %s%s", key, name, entry and "" or " (not seen by Mailworthy)")
    if ns.Bags then ns.Bags.InputsChanged("bank alt", true) end
    return name
end

--- This character declares itself the bank alt (the control in the settings window).
--- Same slot as a picked name, so every other character on this realm + faction
--- on this account mails to it, and BankAlt.IsBankAlt() is true here. Needed when
--- the bank alt lives on a second WoW account: SavedVariables are per account, so
--- the main's choice never reaches this one. Not added to the names history.
function Config.SetBankAltHere()
    local name = Config.Clean(ns.PlayerName())
    if not name then return nil end
    local key = realmKey()
    db().bankAlts[key] = name
    ns.Log.Add("config", "bank alt for %s = %s (this character)", key, name)
    if ns.Bags then ns.Bags.InputsChanged("bank alt", true) end
    return name
end

--- No bank alt on this realm + faction any more (undo for SetBankAltHere).
function Config.ClearBankAlt()
    local key = realmKey()
    if db().bankAlts[key] == nil then return end
    db().bankAlts[key] = nil
    ns.Log.Add("config", "bank alt for %s cleared", key)
    if ns.Bags then ns.Bags.InputsChanged("bank alt", true) end
end

--- Does this character bank here what goes "to the bank" (it is the bank alt, or has none)?
--- (BankAlt.BanksHere; Valuation.Verdict's `banksHere`.)
function Config.BanksHere()
    return Config.IsBankAltHere() or not Config.BankAlt()
end

--- Is this character the saved bank alt for its realm + faction?
function Config.IsBankAltHere()
    local alt = Config.BankAlt()
    return alt ~= nil and tostring(alt):lower() == tostring(ns.PlayerName()):lower()
end

function Config.ForgetName(name)
    local _, realm, faction = realmKey()
    local names = db().names
    for i = #names, 1, -1 do
        local e = names[i]
        if e.realm == realm and e.faction == faction and e.name == name then table.remove(names, i) end
    end
end

--- Names to offer, this realm + faction: known characters first (by name), then
--- saved names Mailworthy hasn't seen log in. { name, known, class, level }.
function Config.Choices()
    local list, seen = {}, {}
    for _, entry in ipairs(ns.Characters.Mailable()) do
        list[#list + 1] = { name = entry.name, known = true, class = entry.class, level = entry.level }
        seen[tostring(entry.name):lower()] = true
    end
    local _, realm, faction = realmKey()
    local me = tostring(ns.PlayerName()):lower()
    for _, e in ipairs(db().names) do
        local lower = tostring(e.name):lower()
        if e.realm == realm and e.faction == faction and not seen[lower] and lower ~= me then
            list[#list + 1] = { name = e.name, known = false }
            seen[lower] = true
        end
    end
    return list
end

--- Pure: the first choice whose name starts with `prefix` (case-insensitive), or nil.
function Config.Complete(prefix, choices)
    prefix = Config.Clean(prefix)
    if not prefix then return nil end
    prefix = prefix:lower()
    for _, c in ipairs(choices) do
        if tostring(c.name):lower():sub(1, #prefix) == prefix then return c.name end
    end
    return nil
end
