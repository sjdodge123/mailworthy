-- Guild template (operator, 2026-11-07: "the guild master can setup a template for the
-- rest of the guild members to use ... send enchanting to this person, send herbs here
-- ... to help distribute materials amongst the guild"). A template is a set of rules,
-- one per crafting profession, each a binding (Routes.lua) to one guild member: herbs
-- are Alchemy's materials, cloth Tailoring's, and so on. Chosen with the operator:
--
-- * Authors: the guild master and the rank below (rank index 0 and 1, "GM and officers")
--   make and change it. Copies: anyone holding it passes it on (operator, same day: "whoever
--   is online gets the copy, and it can be copied from them by any member"). Each copy names
--   its author; the receiver checks the author's rank in its own guild roster (a copy by
--   anyone else is dropped), takes only rules for players in that roster, and keeps the
--   newest revision. A copy naming an author who never published it is corrected by that
--   author's Mailworthy when it hears it: it sends the real one with a newer revision.
-- * Opt-in once: a member's Mailworthy says a template arrived and does nothing until the
--   player turns the guild rules on (the Guild window: /mw guild, the settings' Guild button).
--   Later updates then apply on their own, with a chat line naming every rule. One press
--   turns the guild rules off again (the Guild window, and the mailbox window's Bindings heading).
-- * Personal wins: the player's own bindings come first (a rule for a profession they
--   bound themselves is left out), and a rule for a profession this character has is left
--   out (a tailor keeps their cloth), as is a rule naming this character. Skip once works
--   on guild rules at the mailbox like on any binding.
--
-- Safety: a guild rule is a binding the player turned on; everything Routes.Divert does
-- for bindings holds (never over a hard keep, the per-unit cap sends market highs to the
-- bank alt, delivery follows the profession, the recipient is shown before Send).
--
-- Wire (Comms prefix, GUILD channel only; older Mailworthys drop unknown kinds):
--   T2|<revision>|<author>|<i>/<n>|<skill line>=<Name>:<cap copper, 0 = none>   one per rule
--   T2|<revision>|<author>|0/0|                                               an empty template
--   Q2|<revision held, 0 = none>     (ask: whoever holds a newer copy answers, one of them)
-- The Enchanting rule's Gear switch (Routes.GEAR_DE; operator, 2026-11-11: "guild master sets it
-- per rule") travels in that rule's cap, with no new field: an ODD cap means "gear only when
-- disenchanting pays more", and the cap is the even number below it (every cap step is even);
-- GEAR_NO_CAP is the switch with no cap. A Mailworthy from before the switch reads the same
-- message as an ordinary rule (every piece of gear, a cap one copper higher), keeps the odd
-- number and passes it on unchanged, so the switch survives a copy made by an older member and
-- no member is left without the template. A longer rule body would have been dropped by them.
-- The revision is the author's server time. Received data is validated like hellos:
-- known crafting skill lines, clean short names, at most MAX_RULES, a revision no more
-- than FUTURE seconds ahead. Switch: /mw feature guildTemplate off.
-- APIs: GetGuildInfo("player") (name, rank name, 0-based rank index), C_Club member info
-- guildRankOrder (1-based, Blizzard_Communities/GuildRoster.lua), GetGuildRosterInfo's
-- third return (0-based) as the fallback; all read in Ketho/wow-ui-source-forever.
--
-- Food and potion rules (operator, 2026-12-10, on media/guild-food-prototype.html: "As but also i want to
-- factor in the other consumes we've already mapped as binding options with this update. the health/mana
-- pots dont have guild equivalents"; picks 1A to 7A): beside its profession rules a template names one
-- player for each kind of eater a Food binding has (Food.GROUPS: "Tank food to Tessa") and one for each
-- kind of potion a potions binding has ("Healing potions to Hana"). Each is a binding like a friend's
-- (Routes.lua: `food` / `potions`, scope "guild"), after the player's own characters and bindings, under
-- the same switch ("Guild rules: on", pick 5A), with the rule's cap (pick 4A). What only a guild rule has:
-- the member's level and class come from the roster (Routes.Member), and a rule takes a food or a potion
-- only while the member is old enough for it and less than Routes.GUILD_SPAN levels past it (pick 3A;
-- Fishing and Herbalism food: old enough); a mana potion never for a warrior or a rogue, nor for a member
-- whose class the roster doesn't give.
-- They travel apart from the profession rules, as a message of their own with its own revision:
--   C2|<revision>|<author>|<i>/<n>|<what>=<Name>:<cap copper, 0 = none>   one per rule
--   C2|<revision>|<author>|0/0|                                           none
--   D2|<revision held, 0 = none>     (ask, as Q2)
-- `what` is the binding kind's name (Routes.FOOD / Routes.POTIONS: "food:tank", "potions:healing"). Why
-- apart: DecodePart below refuses a rule that isn't a crafting profession's and a ninth rule, so inside
-- "T2" they would cost every member on an older Mailworthy the whole template; an unknown letter they
-- just drop. Their own revision, because a copy of the template passed on by an older member carries
-- none of them: a newer member asks with D2. Author, sender and roster are checked as for the template.
local _, ns = ...

local Guild = {}
ns.Guild = Guild

Guild.MAX_RULES = 8         -- one per crafting profession
Guild.MAX_EXTRAS = 9        -- one per kind of eater (Food.GROUPS: 7) and per kind of potion (2)
Guild.PUBLISHER_RANK = 1    -- rank index 0 (guild master) and 1 (the officer rank below)
Guild.ANSWER_THROTTLE = 30  -- seconds between answers to asks
Guild.ASK_THROTTLE = 30     -- seconds between asks
Guild.ASK_DELAY = 12        -- seconds after login (after the hello)
Guild.FUTURE = 600          -- a revision further ahead of our server time is refused
Guild.GEAR_NO_CAP = 999999999 -- on the wire: the Gear switch on, no price cap (odd, 9 digits)

local pending = {} -- sender -> a template waiting for the roster
local assemble = ns.Comms.Assembler() -- guild key + sender -> the template being put together from its parts
local pendingExtras = {} -- sender -> food and potion rules waiting for the roster
local assembleExtras = ns.Comms.Assembler()
-- Per message ("template": the profession rules; "extras": the food and potion rules).
local lastAnswer = { template = -math.huge, extras = -math.huge }
local lastAsk = -math.huge
local answering = { template = false, extras = false }

local Util = ns.Util
local call = Util.Call

local function now() return call(GetTime) or 0 end
local serverTime = Util.Now
local function lower(name) return tostring(name):lower() end

function Guild.On() return ns.Features.On("guildTemplate") end

--- This character's guild name and rank index (0 = guild master), or nil outside a guild
--- (and until the game knows the guild, shortly after login).
function Guild.Mine()
    if call(IsInGuild) ~= true then return nil end
    local name, _, rankIndex = call(GetGuildInfo, "player")
    if type(name) ~= "string" or name == "" then return nil end
    return name, tonumber(rankIndex)
end

--- This character may publish the guild's template (guild master or the rank below).
function Guild.CanPublish()
    local name, rank = Guild.Mine()
    return name ~= nil and rank ~= nil and rank <= Guild.PUBLISHER_RANK
end

--- A guild member's rank index (0 = guild master) from this character's roster, or nil
--- when they aren't in it (or the roster isn't loaded yet).
function Guild.RankOf(name)
    name = ns.Routes.Clean(name)
    if not name or call(IsInGuild) ~= true then return nil end
    local club = rawget(_G, "C_Club")
    local clubId = type(club) == "table" and call(club.GetGuildClubId) or nil
    local members = clubId and call(club.GetClubMembers, clubId) or nil
    if type(members) == "table" and #members > 0 then
        for _, memberId in ipairs(members) do
            local info = call(club.GetMemberInfo, clubId, memberId)
            if type(info) == "table" and info.name and lower(ns.Routes.Clean(info.name)) == lower(name) then
                local order = tonumber(info.guildRankOrder)
                return order and order - 1 or nil
            end
        end
        return nil
    end
    for i = 1, tonumber((call(GetNumGuildMembers))) or 0 do
        local member, _, rankIndex = call(GetGuildRosterInfo, i)
        if member and lower(ns.Routes.Clean(member)) == lower(name) then return tonumber(rankIndex) end
    end
    return nil
end

--- The key a guild's template and contributions are kept under: "realm|faction|guild" for
--- `guild` (default: this character's guild), or nil outside a guild.
function Guild.Key(guild)
    if type(guild) ~= "string" or guild == "" then guild = Guild.Mine() end
    if not guild then return nil end
    return Util.RealmKey() .. "|" .. guild
end

local function guildKey() return Guild.Key() end

local function store(field) return Util.Store(MailworthyDB, field) end

--- The template this character's guild uses, or nil: { rev, from, at, rules = { { profession, to,
--- cap, gear (Routes.GEAR_DE or nil; the Enchanting rule only) } }, use = nil (not chosen yet) /
--- true / false }.
function Guild.Template()
    local key = guildKey()
    local t = key and store("guildTemplates")[key]
    if type(t) ~= "table" then return nil end
    Guild.ReadSaved(t.rules)
    return t
end

--- Saved rules as this build reads them (in place). A Mailworthy from before the Gear switch
--- stored the Enchanting rule's cap as it travelled: an odd cap with no `gear` field. Once that
--- player updates, the odd cap is read as what it is, the switch on and the even cap below, so
--- their copy says the same as everyone else's of that revision and goes out again unchanged.
function Guild.ReadSaved(rules)
    for _, r in ipairs(type(rules) == "table" and rules or {}) do
        local cap = type(r) == "table" and tonumber(r.cap) or nil
        if cap and r.gear == nil and ns.Routes.TakesGear(r) and cap % 2 == 1 then
            r.cap, r.gear = Guild.ReadCap(r.profession, cap)
        end
    end
    return rules
end

local function copyRules(rules)
    local out = {}
    for _, r in ipairs(type(rules) == "table" and rules or {}) do
        out[#out + 1] = { profession = r.profession, to = r.to, cap = r.cap,
            gear = ns.Routes.TakesGear(r) and r.gear == ns.Routes.GEAR_DE and ns.Routes.GEAR_DE or nil }
    end
    return out
end

-- Pure: the rules sorted by profession name (a template's order for display and wire).
local function sorted(rules)
    table.sort(rules, function(a, b)
        return tostring(ns.Routes.ProfessionName(a.profession)) < tostring(ns.Routes.ProfessionName(b.profession))
    end)
    return rules
end

--- Pure: what a food or potion rule is for, as its binding kind is named (Routes.FOOD / Routes.POTIONS:
--- "food:tank", "potions:healing"): on the wire, in its binding's key, and what the editor's row is
--- told apart by. Nil for anything else, a profession's rule included.
function Guild.ExtraWhat(rule)
    local food = ns.Routes.FoodGroup(rule)
    if food then return ns.Routes.FOOD[food] end
    local potions = ns.Routes.PotionsKind(rule)
    return potions and ns.Routes.POTIONS[potions] or nil
end

--- Pure: a food or potion rule for `what` (Guild.ExtraWhat's name), or nil when it names neither.
function Guild.ExtraRule(what, to, cap)
    local food = ns.Routes.FoodWhat(what)
    if food then return { to = to, food = food, cap = cap } end
    local potions = ns.Routes.PotionsWhat(what)
    return potions and { to = to, potions = potions, cap = cap } or nil
end

--- Pure: what tells a rule from the others of its list: a profession's skill line (a number) or
--- Guild.ExtraWhat's name (a string). The editor's rows carry it.
function Guild.RuleId(rule)
    if type(rule) ~= "table" then return nil end
    return tonumber(rule.profession) or Guild.ExtraWhat(rule)
end

--- Pure: a rule as a template names it: "Alchemy", "Tank food", "Healing potions".
function Guild.RuleName(rule)
    if Guild.ExtraWhat(rule) then return ns.Routes.What(rule) end
    return tostring(ns.Routes.ProfessionName(rule.profession))
end

-- Pure: food and potion rules as this build reads them: one per kind (the first wins), a player named,
-- nothing else kept (saved and received data alike).
local function copyExtras(rules)
    local out, seen = {}, {}
    for _, r in ipairs(type(rules) == "table" and rules or {}) do
        local what = type(r) == "table" and Guild.ExtraWhat(r) or nil
        if what and not seen[what] and type(r.to) == "string" and r.to ~= "" then
            seen[what] = true
            local cap = tonumber(r.cap)
            out[#out + 1] = { to = r.to, food = ns.Routes.FoodGroup(r), potions = ns.Routes.PotionsKind(r),
                cap = cap and cap > 0 and cap or nil }
        end
    end
    return out
end

-- Pure: the food and potion rules sorted by name (their order for display and wire).
local function sortedExtras(rules)
    table.sort(rules, function(a, b) return Guild.RuleName(a) < Guild.RuleName(b) end)
    return rules
end

-- Pure: do two lists of food and potion rules say the same (kind, player and cap)?
local function sameExtras(a, b)
    a, b = sortedExtras(copyExtras(a)), sortedExtras(copyExtras(b))
    if #a ~= #b then return false end
    for i = 1, #a do
        if Guild.ExtraWhat(a[i]) ~= Guild.ExtraWhat(b[i]) or lower(a[i].to) ~= lower(b[i].to) or a[i].cap ~= b[i].cap then
            return false
        end
    end
    return true
end

--- Pure: "Alchemy to Ann, Enchanting to Bob (gear only when disenchanting pays more), Tank food to Tessa"
--- / "no rules". `rules`: profession rules, food and potion rules, or both (Guild.AllRules).
function Guild.RulesText(rules)
    local parts = {}
    for _, r in ipairs(rules or {}) do
        parts[#parts + 1] = Guild.RuleName(r) .. " to " .. tostring(r.to)
            .. (ns.Routes.TakesGear(r) and r.gear == ns.Routes.GEAR_DE and " (gear only when disenchanting pays more)" or "")
    end
    return #parts > 0 and table.concat(parts, ", ") or "no rules"
end

--- The food and potion rules this character's guild uses, or nil: { rev, from, via, at, rules = { { to,
--- food (Food.GROUPS) or potions ("healing" / "mana"), cap } } }. On or off with the template (`use`).
function Guild.Extras()
    local key = guildKey()
    local x = key and store("guildExtras")[key]
    if type(x) ~= "table" then return nil end
    return x
end

--- The food and potion rules held, as this build reads them (sorted copies; none: an empty list). What
--- the windows count and list: a damaged saved entry is no rule.
function Guild.ExtraRules()
    local x = Guild.Extras()
    return sortedExtras(copyExtras(x and x.rules))
end

--- Every rule of the guild's, profession rules first, then the food and potion rules (copies, for
--- display: the Guild window's rows, the chat lines, the count on the template line).
function Guild.AllRules()
    local t, x = Guild.Template(), Guild.Extras()
    local out = copyRules(t and t.rules)
    for _, r in ipairs(sortedExtras(copyExtras(x and x.rules))) do out[#out + 1] = r end
    return out
end

-- On / off (one press) ----------------------------------------------------------------

--- The guild rules are turned on for this account in this guild.
function Guild.InUse()
    local t = Guild.Template()
    return Guild.On() and t ~= nil and t.use == true
end

function Guild.SetUse(on)
    local t = Guild.Template()
    if not t then return false end
    t.use = on == true
    ns.Log.Add("guild", "guild rules %s", t.use and "on" or "off")
    return true
end

function Guild.ToggleUse() return Guild.SetUse(not Guild.InUse()) end

--- The guild's rules that apply to this character, as bindings (scope "guild"), given the
--- player's own bindings (`personal`, Routes' lists): none while off; a rule for a
--- profession this character has, for a profession bound personally, or naming this
--- character, is left out ("personal wins").
function Guild.Rules(personal)
    if not Guild.InUse() then return {} end
    local own, bound = {}, {}
    for _, p in ipairs(ns.Characters.Professions()) do own[tonumber(p.skillLine) or -1] = true end
    for _, r in ipairs(personal or {}) do bound[tonumber(r.profession) or -1] = true end
    local me = lower(ns.PlayerName())
    local out = {}
    local t, key = Guild.Template(), guildKey()
    for _, r in ipairs(t.rules or {}) do
        local id = tonumber(r.profession)
        if id and not own[id] and not bound[id] and r.to and lower(r.to) ~= me then
            -- rev and guildKey travel with the binding to the mail log and the guild contributions
            -- (Contributions.lua): what this rule mails is counted for the guild under that revision.
            out[#out + 1] = { to = r.to, profession = id, cap = r.cap, gear = r.gear, scope = "guild",
                key = "guild|" .. ns.Routes.Key(id, r.to), from = t.from, rev = tonumber(t.rev), guildKey = key }
        end
    end
    -- The food and potion rules: left out for a kind the player bound themselves and when they name this
    -- character ("personal wins"). The player's own characters come before them at the scan (Bags' `decide`,
    -- BestKeep), and the member's level and class are the roster's at each scan (Routes.Active).
    local x = Guild.Extras()
    local boundKind = {}
    for _, r in ipairs(personal or {}) do
        local what = Guild.ExtraWhat(r)
        if what then boundKind[what] = true end
    end
    for _, r in ipairs(copyExtras(x and x.rules)) do
        local what = Guild.ExtraWhat(r)
        if not boundKind[what] and lower(r.to) ~= me then
            out[#out + 1] = { to = r.to, food = r.food, potions = r.potions, cap = r.cap, scope = "guild",
                key = "guild|" .. ns.Routes.Key(what, r.to), from = x.from, rev = tonumber(x.rev), guildKey = key }
        end
    end
    return out
end

--- Pure: why a template rule doesn't apply here, or nil (for the friends window and the report).
function Guild.Why(rule, personal, professions, me)
    local what = Guild.ExtraWhat(rule)
    if what then -- a food or potion rule: nothing of this character's professions keeps it
        for _, r in ipairs(personal or {}) do
            if Guild.ExtraWhat(r) == what then return "your own binding comes first" end
        end
        if lower(rule.to) == lower(me) then return "that's you" end
        return nil
    end
    for _, p in ipairs(professions or {}) do
        if tonumber(p.skillLine) == tonumber(rule.profession) then return "you have " .. tostring(p.name) end
    end
    for _, r in ipairs(personal or {}) do
        if tonumber(r.profession) == tonumber(rule.profession) then return "your own binding comes first" end
    end
    if lower(rule.to) == lower(me) then return "that's you" end
    return nil
end

-- Wire ------------------------------------------------------------------------------------

--- Pure: a rule's cap as it travels (copper, 0 = none): odd when the Enchanting rule's Gear
--- switch is on (the cap is then the even number below; GEAR_NO_CAP = the switch, no cap).
function Guild.WireCap(rule)
    local cap = math.max(0, math.floor(tonumber(rule.cap) or 0))
    if not ns.Routes.TakesGear(rule) then return cap end
    -- the Enchanting rule with the switch off: never odd (a cap edited by hand would read as "on")
    if rule.gear ~= ns.Routes.GEAR_DE then return cap - cap % 2 end
    if cap == 0 or cap >= Guild.GEAR_NO_CAP - 1 then return Guild.GEAR_NO_CAP end
    return cap - cap % 2 + 1
end

--- Pure: the cap and the Gear switch of a rule read from the wire (Guild.WireCap's inverse): an
--- odd cap on the Enchanting rule is the switch. Any other rule's cap is taken as it is.
function Guild.ReadCap(profession, cap)
    cap = tonumber(cap) or 0
    if tonumber(profession) ~= ns.Routes.ENCHANTING or cap % 2 == 0 then return cap > 0 and cap or nil, nil end
    if cap >= Guild.GEAR_NO_CAP then return nil, ns.Routes.GEAR_DE end
    return cap > 1 and cap - 1 or nil, ns.Routes.GEAR_DE
end

--- Pure: a template's messages (one per rule; one empty message for no rules), naming its author.
function Guild.Encode(rev, author, rules)
    rev = math.floor(tonumber(rev) or 0)
    rules = rules or {}
    local head = string.format("T%d|%d|%s|", ns.Comms.VERSION, rev, tostring(author))
    if #rules == 0 then return { head .. "0/0|" } end
    local out = {}
    for i, r in ipairs(rules) do
        out[i] = head .. string.format("%d/%d|%d=%s:%d", i, #rules, tonumber(r.profession) or 0, tostring(r.to),
            Guild.WireCap(r))
    end
    return out
end

local function goodName(name)
    name = ns.Routes.Clean(name)
    if not name or #name > ns.Comms.MAX_NAME or name:find("[%c=;|:]") then return nil end
    return name
end

--- Pure: the body of a "T" message (after "T2|"), or nil: { rev, author, index, count, rule =
--- { profession, to, cap, gear } or nil (an empty template) }.
function Guild.DecodePart(rest)
    local rev, author, index, count, body = tostring(rest):match("^(%d+)|([^|]+)|(%d+)/(%d+)|(.*)$")
    if not rev or #rev > 10 or #index > 2 or #count > 2 then return nil end
    author = goodName(author)
    if not author then return nil end
    rev, index, count = tonumber(rev), tonumber(index), tonumber(count)
    if count > Guild.MAX_RULES or index > count then return nil end
    if count == 0 then
        if index ~= 0 or body ~= "" then return nil end
        return { rev = rev, author = author, index = 0, count = 0 }
    end
    if index < 1 then return nil end
    local profession, name, cap = body:match("^(%d+)=([^:]+):(%d+)$")
    profession, name = tonumber(profession), name and goodName(name)
    if not profession or not ns.Routes.ProfessionName(profession) or not name or #cap > 9 then return nil end
    local gear
    cap, gear = Guild.ReadCap(profession, cap)
    return { rev = rev, author = author, index = index, count = count,
        rule = { profession = profession, to = name, cap = cap, gear = gear } }
end

--- Pure: the food and potion rules' messages (one per rule; one empty message for none), naming their author.
function Guild.EncodeExtras(rev, author, rules)
    rev = math.floor(tonumber(rev) or 0)
    rules = copyExtras(rules)
    local head = string.format("C%d|%d|%s|", ns.Comms.VERSION, rev, tostring(author))
    if #rules == 0 then return { head .. "0/0|" } end
    local out = {}
    for i, r in ipairs(rules) do
        out[i] = head .. string.format("%d/%d|%s=%s:%d", i, #rules, Guild.ExtraWhat(r), tostring(r.to),
            math.max(0, math.floor(tonumber(r.cap) or 0)))
    end
    return out
end

--- Pure: the body of a "C" message (after "C2|"), or nil: { rev, author, index, count, rule = { to, food or
--- potions, cap } or nil (none) }. A kind this build doesn't know is refused, like a profession it doesn't.
function Guild.DecodeExtraPart(rest)
    local rev, author, index, count, body = tostring(rest):match("^(%d+)|([^|]+)|(%d+)/(%d+)|(.*)$")
    if not rev or #rev > 10 or #index > 2 or #count > 2 then return nil end
    author = goodName(author)
    if not author then return nil end
    rev, index, count = tonumber(rev), tonumber(index), tonumber(count)
    if count > Guild.MAX_EXTRAS or index > count then return nil end
    if count == 0 then
        if index ~= 0 or body ~= "" then return nil end
        return { rev = rev, author = author, index = 0, count = 0 }
    end
    if index < 1 then return nil end
    local what, name, cap = body:match("^([%a:]+)=([^:]+):(%d+)$")
    name = name and goodName(name)
    if not what or not name or #cap > 9 then return nil end
    cap = tonumber(cap)
    local rule = Guild.ExtraRule(what, name, cap > 0 and cap or nil)
    if not rule then return nil end
    return { rev = rev, author = author, index = index, count = count, rule = rule }
end

local function myRev()
    local t = Guild.Template()
    return t and tonumber(t.rev) or 0
end

local function myExtrasRev()
    local x = Guild.Extras()
    return x and tonumber(x.rev) or 0
end

--- Send the copy this character holds to the guild: anyone who has one may (each receiver checks its
--- author). `which`: "template" (the profession rules), "extras" (the food and potion rules), or nil for
--- both (Publish). Each is throttled apart unless `force`.
function Guild.Broadcast(reason, force, which)
    if not Guild.On() then return false end
    local sent = false
    local t = Guild.Template()
    if which ~= "extras" and t and (force or now() - lastAnswer.template >= Guild.ANSWER_THROTTLE) then
        lastAnswer.template = now()
        for _, message in ipairs(Guild.Encode(t.rev, t.from, t.rules)) do sent = ns.Comms.SendGuild(message) or sent end
        ns.Log.Add("guild", "template sent (%s): %d rule(s) by %s", tostring(reason), #(t.rules or {}), tostring(t.from))
    end
    local x = Guild.Extras()
    if which ~= "template" and x and (force or now() - lastAnswer.extras >= Guild.ANSWER_THROTTLE) then
        lastAnswer.extras = now()
        local rules = sortedExtras(copyExtras(x.rules))
        for _, message in ipairs(Guild.EncodeExtras(x.rev, x.from, rules)) do sent = ns.Comms.SendGuild(message) or sent end
        ns.Log.Add("guild", "food and potion rules sent (%s): %d rule(s) by %s", tostring(reason), #rules, tostring(x.from))
    end
    return sent
end

--- Ask the guild for a template newer than ours (Q2|<our revision>, 0 = none) and for newer food and
--- potion rules (D2, the same way); 30 s apart.
function Guild.Ask(reason)
    if not Guild.On() or call(IsInGuild) ~= true or now() - lastAsk < Guild.ASK_THROTTLE then return false end
    lastAsk = now()
    ns.Log.Add("guild", "asked for the template (%s)", tostring(reason))
    local sent = ns.Comms.SendGuild(string.format("Q%d|%d", ns.Comms.VERSION, myRev()))
    return ns.Comms.SendGuild(string.format("D%d|%d", ns.Comms.VERSION, myExtrasRev())) or sent
end

-- An ask that our copy answers: wait a moment (a publisher 1 s, anyone else 2-6 s) and send it,
-- unless someone else sends one at least as new meanwhile: one answer per ask, not the guild's.
local function answerSoon(asker, which)
    if answering[which] then return end
    answering[which] = true
    local timer = rawget(_G, "C_Timer")
    local function go()
        if not answering[which] then return end
        answering[which] = false
        Guild.Broadcast("asked by " .. asker, false, which)
    end
    if type(timer) ~= "table" or type(timer.After) ~= "function" then return go() end
    timer.After(Guild.CanPublish() and 1 or (2 + math.random() * 4), function() pcall(go) end)
end

local function refreshWindows()
    if ns.MailWindow and ns.MailWindow.RefreshIfShown then ns.MailWindow.RefreshIfShown() end
    if ns.RoutesUI and ns.RoutesUI.RefreshIfShown then ns.RoutesUI.RefreshIfShown() end
end

-- The revisions this account published, per guild: the template's, and apart from them the food and
-- potion rules' (Codex review, 2026-12-10: with one record for both, a revision this character published
-- a template at let a forged copy of the other kind in its name through; the real one, at the same
-- revision, was then "not newer").
local function published(key, which)
    return Util.Store(MailworthyDB, which == "extras" and "guildPublishedExtras" or "guildPublished", key)
end

-- This account has a record of publishing anything for this guild (none at all: its saved data was lost).
local function publishedAny(key)
    return next(published(key)) ~= nil or next(published(key, "extras")) ~= nil
end

-- The two things a guild shares, each with its own revision, store, parts and words; one set of checks
-- for both (take, below).
local SHARED = {
    template = { field = "guildTemplates", pending = pending, log = "template",
        copy = function(rules) return sorted(copyRules(rules)) end },
    extras = { field = "guildExtras", pending = pendingExtras, log = "food and potion rules",
        copy = function(rules) return sortedExtras(copyExtras(rules)) end },
}

-- Someone passed on a template (or food and potion rules) in this character's name that it never
-- published: send the real one again with a newer revision, so every copy is replaced.
local function correct(which, key, forgedRev, sender)
    local kind = SHARED[which]
    ns.Log.Add("guild", "%s in my name I never published (revision %d, from %s): correcting", kind.log, forgedRev, sender)
    if not Guild.CanPublish() then return "forged" end
    if which == "template" then Guild.Template() end -- a copy saved by an older build is read as this one reads it
    local held = store(kind.field)[key]
    held = type(held) == "table" and held or nil
    local rev = math.max(serverTime(), forgedRev + 1)
    local mine = { rev = rev, from = ns.PlayerName(), at = serverTime(), rules = kind.copy(held and held.rules) }
    if which == "template" then mine.use = held and held.use end
    store(kind.field)[key] = mine
    published(key, which)[rev] = true
    ns.Print(string.format("%s passed on a guild template in your name that you never published. Your guild "
        .. "got your real one again.", sender))
    Guild.Broadcast("correction", true, which)
    return "forged"
end

-- The player's choice for this guild's rules (the template's `use`) as a newer copy of `which` finds it.
-- A new template: on stays on; off and not chosen yet both read as not chosen (nil: the player is told a
-- template arrived, as before the food and potion rules). New food and potion rules: on, off (they are
-- taken without a word), or nil (not chosen yet, or no template held).
local function useNow(which, key)
    local t = store("guildTemplates")[key]
    if type(t) ~= "table" then return nil end
    if which == "template" then return t.use or nil end
    return t.use
end

-- Take a complete copy of `which` ("template" / "extras") from `sender`, written by `author`: newer than
-- ours, by a guild master or officer in our roster (the sender just has to be in it); a rule for someone
-- not in the guild is left out. A name the roster doesn't know yet waits for GUILD_ROSTER_UPDATE.
-- Returns "taken", "pending", or why not.
local function take(which, sender, author, rev, rules)
    local kind = SHARED[which]
    local key = guildKey()
    if not key then return "no guild" end
    local current = store(kind.field)[key]
    current = type(current) == "table" and current or nil
    if current and (tonumber(current.rev) or 0) >= rev then return "not newer" end
    if rev > serverTime() + Guild.FUTURE then
        ns.Log.Add("guild", "%s from %s dropped: revision in the future", kind.log, sender)
        return "future"
    end
    local me = lower(ns.PlayerName())
    local authorRank = lower(author) == me and select(2, Guild.Mine()) or Guild.RankOf(author)
    if Guild.RankOf(sender) == nil or authorRank == nil then
        kind.pending[lower(sender)] = { sender = sender, author = author, rev = rev, rules = rules }
        ns.Routes.RequestRoster()
        return "pending"
    end
    kind.pending[lower(sender)] = nil
    if authorRank > Guild.PUBLISHER_RANK then
        ns.Log.Add("guild", "%s by %s (from %s) dropped: rank %d can't publish", kind.log, author, sender, authorRank)
        return "rank"
    end
    if lower(author) == me and not published(key, which)[rev] then
        -- Our own record of what we published decides, each kind's its own; with none at all, of either
        -- kind (SavedVariables lost or reset), the copy is taken back as ours rather than "corrected" to nothing.
        if publishedAny(key) then return correct(which, key, rev, sender) end
        published(key, which)[rev] = true
    end
    local kept = {}
    for _, r in ipairs(rules) do
        if Guild.RankOf(r.to) ~= nil or lower(r.to) == me then
            kept[#kept + 1] = r
        else
            ns.Log.Add("guild", "rule %s to %s left out: not in the guild", tostring(Guild.RuleId(r)), tostring(r.to))
        end
    end
    kept = kind.copy(kept)
    local via = lower(sender) ~= lower(author) and sender or nil
    local use = useNow(which, key)
    -- Food and potion rules that say what the ones held said (every Publish sends them again, with the
    -- template's new revision): taken, with no second chat line. A cap that changed is a change (Codex
    -- review, 2026-12-10: compared by their text, which has no caps, a new cap applied without a word).
    local same = which == "extras" and sameExtras(kept, current and current.rules)
    local taken = { rev = rev, from = author, via = via, at = serverTime(), rules = kept }
    if which == "template" then taken.use = use end
    store(kind.field)[key] = taken
    ns.Log.Add("guild", "%s by %s (from %s) taken: %s", kind.log, author, sender, Guild.RulesText(kept))
    local copy = via and (" (copy from " .. via .. ")") or ""
    -- The chat line names every rule in force, the profession rules and the food and potion rules.
    local all = Guild.RulesText(Guild.AllRules())
    if not same and use == true then
        ns.Print(string.format("Guild rules updated by %s%s: %s. Turn them off any time with /mw guild.", author, copy, all))
    elseif not same and use == nil then
        ns.Print(string.format("%s shared a guild template%s (%s). Open Mail routing in Mailworthy settings (/mw guild)"
            .. " to use it.", author, copy, all))
    end
    -- Food and potion rules with no template to turn on (its messages were missed): ask for it.
    if which == "extras" and store("guildTemplates")[key] == nil then Guild.Ask("rules without a template") end
    refreshWindows()
    return "taken"
end

--- Take a complete template copy (its profession rules) from `sender`, written by `author` (take, above).
function Guild.Offer(sender, author, rev, rules)
    return take("template", sender, author, rev, rules)
end

--- Take a complete copy of the food and potion rules from `sender`, written by `author` (take, above).
function Guild.OfferExtras(sender, author, rev, rules)
    return take("extras", sender, author, rev, rules)
end

--- A decoded "template" / "templateAsk" or "extras" / "extrasAsk" message from `sender` on `channel`
--- (Comms.Hear).
function Guild.Hear(sender, msg, channel)
    if not Guild.On() or channel ~= "GUILD" then return nil end
    if msg.kind == "templateAsk" or msg.kind == "extrasAsk" then
        local which = msg.kind == "extrasAsk" and "extras" or "template"
        local theirs, mine = tonumber(msg.rev) or 0, which == "extras" and myExtrasRev() or myRev()
        if mine > theirs then answerSoon(sender, which) end
        if theirs > mine then Guild.Ask("newer copy at " .. sender) end
        return nil
    end
    local part = msg.part
    local extras = msg.kind == "extras"
    -- someone else is sending one as new: no need
    if extras then
        if part.rev >= myExtrasRev() then answering.extras = false end
    elseif part.rev >= myRev() then
        answering.template = false
    end
    -- Per guild and sender, like Contributions: parts heard in another guild never join.
    local parts = (extras and assembleExtras or assemble)((guildKey() or "") .. "\n" .. lower(sender),
        table.concat({ part.rev, part.count, part.author }, "|"), part.index, part.count, part.rule)
    if not parts then return nil end
    local rules, seen = {}, {}
    for i = 1, part.count do
        local r = parts[i]
        local id = Guild.RuleId(r)
        if not seen[id] then -- one rule per profession, per kind of eater and per kind of potion: the first wins
            seen[id] = true
            rules[#rules + 1] = r
        end
    end
    return take(extras and "extras" or "template", sender, part.author, part.rev, rules)
end

-- The kinds (Comms.Register). GUILD only, checked in Guild.Hear (a copy on another channel still
-- tells the ledger the sender is online, as before the registry).
ns.Comms.Register("T", {
    kind = "template",
    module = "Guild",
    decode = function(rest)
        local part = ns.Guild.DecodePart(rest)
        return part and { part = part } or nil
    end,
    hear = function(name, msg, channel) return ns.Guild.Hear(name, msg, channel) or nil end,
})
ns.Comms.Register("Q", {
    kind = "templateAsk",
    module = "Guild",
    decode = function(rest)
        local rev = rest:match("^(%d*)$")
        return rev and #rev <= 10 and { rev = tonumber(rev) or 0 } or nil
    end,
    hear = function(name, msg, channel) return ns.Guild.Hear(name, msg, channel) or nil end,
})

-- The food and potion rules' two kinds are taken on GUILD only, dropped elsewhere before Comms' copy check:
-- a copy on another channel can't make the guild's real one a "duplicate" (as G2, Contributions.lua).
ns.Comms.Register("C", {
    kind = "extras",
    module = "Guild",
    channels = { GUILD = true },
    decode = function(rest)
        local part = ns.Guild.DecodeExtraPart(rest)
        return part and { part = part } or nil
    end,
    hear = function(name, msg, channel) return ns.Guild.Hear(name, msg, channel) or nil end,
})
ns.Comms.Register("D", {
    kind = "extrasAsk",
    module = "Guild",
    channels = { GUILD = true },
    decode = function(rest)
        local rev = rest:match("^(%d*)$")
        return rev and #rev <= 10 and { rev = tonumber(rev) or 0 } or nil
    end,
    hear = function(name, msg, channel) return ns.Guild.Hear(name, msg, channel) or nil end,
})

-- Editing (guild master / officers) -----------------------------------------------------------

-- The draft of this guild: { rules = profession rules, extras = food and potion rules }, each a copy of
-- what is published until Publish. A draft saved before the food and potion rules has no `extras`: it
-- starts from the ones held.
local function draft()
    local key = guildKey()
    if not key then return nil end
    local drafts = store("guildDrafts")
    if type(drafts[key]) ~= "table" then
        local t = Guild.Template()
        drafts[key] = { rules = t and copyRules(t.rules) or {} }
    end
    local d = drafts[key]
    if type(d.rules) ~= "table" then d.rules = {} end
    if type(d.extras) ~= "table" then
        local x = Guild.Extras()
        d.extras = sortedExtras(copyExtras(x and x.rules))
    else
        -- Saved data: an entry that is no rule is dropped before anything sorts or names it (Codex review,
        -- 2026-12-10: `extras = { false }` errored at the next Add a rule).
        d.extras = copyExtras(d.extras)
    end
    return d
end

--- The profession rules being edited: a copy of the template until published. Nil outside a guild.
function Guild.Draft()
    local d = draft()
    return d and Guild.ReadSaved(d.rules) or nil
end

--- The food and potion rules being edited (as Guild.Draft). Nil outside a guild.
function Guild.DraftExtras()
    local d = draft()
    return d and d.extras or nil
end

--- Every rule being edited, the profession rules first (the editor's rows; the same tables as the draft's).
function Guild.DraftAll()
    local d = draft()
    if not d then return nil end
    local out = {}
    for _, r in ipairs(Guild.ReadSaved(d.rules)) do out[#out + 1] = r end
    for _, r in ipairs(d.extras) do out[#out + 1] = r end
    return out
end

--- The draft differs from what is published (the template or the food and potion rules).
function Guild.DraftChanged()
    local key = guildKey()
    local drafts = key and store("guildDrafts")[key]
    if type(drafts) ~= "table" then return false end
    local x = Guild.Extras()
    if type(drafts.extras) == "table" and not sameExtras(drafts.extras, x and x.rules) then return true end
    local t = Guild.Template()
    local a, b = sorted(copyRules(drafts.rules)), sorted(copyRules(t and t.rules))
    if not t then return #a > 0 end
    if #a ~= #b then return true end
    for i = 1, #a do
        if a[i].profession ~= b[i].profession or lower(a[i].to) ~= lower(b[i].to) or a[i].cap ~= b[i].cap
            or a[i].gear ~= b[i].gear then
            return true
        end
    end
    return false
end

--- Add a rule: a profession's materials (`what`: its skill line), or a kind of food or of potions
--- (`what`: Routes.FOOD[group] / Routes.POTIONS[kind]; `class`: the member's class token when it is known,
--- no Mana potions rule for a warrior or a rogue) to a guild member; a rule for the same profession or
--- kind is replaced. Returns the rule and the name it replaced, or nil and why.
function Guild.DraftAdd(name, what, class)
    if not Guild.CanPublish() then return nil, "only the guild master and officers can" end
    name = ns.Routes.Clean(name)
    if not name then return nil, "no name" end
    if #name > ns.Comms.MAX_NAME or name:find("[%c=;|:]") then return nil, "not a player name" end
    local extra = Guild.ExtraRule(what, name, ns.Routes.DEFAULT_CAP)
    if extra then
        class = class and ns.Classes.Token(class) or nil
        if extra.potions and not ns.Potions.Offered(extra.potions, class) then
            return nil, "a " .. tostring(ns.Classes.Name(class) or class):lower() .. " has no mana"
        end
        local rules = Guild.DraftExtras()
        for i, r in ipairs(rules) do
            if Guild.ExtraWhat(r) == what then
                local was = r.to
                extra.cap = r.cap
                rules[i] = extra
                return extra, was
            end
        end
        if #rules >= Guild.MAX_EXTRAS then return nil, "too many rules" end
        rules[#rules + 1] = extra
        sortedExtras(rules)
        return extra
    end
    local profession = tonumber(what)
    if not ns.Routes.ProfessionName(profession) then return nil, "not a crafting profession" end
    local rules = Guild.Draft()
    for i, r in ipairs(rules) do
        if tonumber(r.profession) == profession then
            local was = r.to
            rules[i] = { profession = profession, to = name, cap = r.cap, gear = r.gear }
            return rules[i], was
        end
    end
    if #rules >= Guild.MAX_RULES then return nil, "too many rules" end
    local rule = { profession = profession, to = name, cap = ns.Routes.DEFAULT_CAP, gear = ns.Routes.NewGear(profession) }
    rules[#rules + 1] = rule
    sorted(rules)
    return rule
end

-- The draft's list that holds the rule `id` names (Guild.RuleId) and its index there, or nil.
local function draftFind(id)
    if id == nil then return nil end
    local extra = type(id) == "string" and tonumber(id) == nil
    local rules = (extra and Guild.DraftExtras() or Guild.Draft()) or {}
    for i, r in ipairs(rules) do
        if Guild.RuleId(r) == (extra and id or tonumber(id)) then return rules, i, r end
    end
    return nil
end

--- The draft's rule `id` names (Guild.RuleId: a profession's skill line or a kind's name), or nil.
function Guild.DraftGet(id)
    local _, _, r = draftFind(id)
    return r
end

function Guild.DraftRemove(id)
    local rules, i = draftFind(id)
    if not rules then return false end
    table.remove(rules, i)
    return true
end

function Guild.DraftStepCap(id, dir)
    local _, _, r = draftFind(id)
    if r then r.cap = ns.Routes.NextCap(r.cap, dir) end
end

--- Flip the draft's Enchanting rule's Gear switch (Routes.GEAR_DE / every piece). Returns true
--- when that rule has one.
function Guild.DraftToggleGear(id)
    local _, _, r = draftFind(id)
    if not r or not ns.Routes.TakesGear(r) then return false end
    r.gear = r.gear ~= ns.Routes.GEAR_DE and ns.Routes.GEAR_DE or nil
    return true
end

--- Publish the draft to the guild: a new revision, sent at once; this character's own copy
--- turns on (they made it; one press turns it off). The food and potion rules go with it, in their own
--- message, once the guild has (or had) any. Returns true, or nil and why.
function Guild.Publish()
    if not Guild.On() then return nil, "the guild template is switched off (/mw feature guildTemplate)" end
    if not Guild.CanPublish() then return nil, "only the guild master and officers can" end
    local key = guildKey()
    local rules = sorted(copyRules(Guild.Draft()))
    local extras = sortedExtras(copyExtras(Guild.DraftExtras()))
    local current, held = Guild.Template(), Guild.Extras()
    local rev = math.max(serverTime(), current and (tonumber(current.rev) or 0) + 1 or 0,
        held and (tonumber(held.rev) or 0) + 1 or 0)
    store("guildTemplates")[key] = { rev = rev, from = ns.PlayerName(), at = serverTime(), rules = rules,
        use = current == nil and true or current.use }
    if held or #extras > 0 then
        store("guildExtras")[key] = { rev = rev, from = ns.PlayerName(), at = serverTime(), rules = extras }
        published(key, "extras")[rev] = true
    end
    store("guildDrafts")[key] = nil
    published(key)[rev] = true
    ns.Log.Add("guild", "published: %s", Guild.RulesText(Guild.AllRules()))
    Guild.Broadcast("published", true)
    refreshWindows()
    return true
end

--- Lines for /mw report.
function Guild.ReportLines()
    local guild, rank = Guild.Mine()
    if not guild then return { "guild template: not in a guild (or the guild isn't known yet)" } end
    local lines = { string.format("guild: %s, rank %s%s", guild, tostring(rank), Guild.CanPublish() and ", can publish" or "") }
    local t = Guild.Template()
    if not t then
        lines[#lines + 1] = "guild template: none heard"
    else
        lines[#lines + 1] = string.format("guild template: from %s%s (%s), %s; in use: %s", tostring(t.from),
            t.via and (", copy from " .. tostring(t.via)) or "", date("%b %d %H:%M", tonumber(t.rev) or 0),
            Guild.RulesText(t.rules),
            t.use == true and "yes" or (t.use == false and "no" or "not chosen yet"))
        local personal = {}
        for _, r in ipairs(ns.Routes.List()) do if r.scope ~= "guild" then personal[#personal + 1] = r end end
        for _, r in ipairs(t.rules or {}) do
            local why = Guild.Why(r, personal, ns.Characters.Professions(), ns.PlayerName())
            if why then lines[#lines + 1] = string.format("guild rule left out: %s to %s (%s)",
                tostring(ns.Routes.ProfessionName(r.profession)), tostring(r.to), why) end
        end
    end
    local x = Guild.Extras()
    if x then
        local kept = sortedExtras(copyExtras(x.rules))
        lines[#lines + 1] = string.format("guild food and potion rules: from %s%s (%s), %s", tostring(x.from),
            x.via and (", copy from " .. tostring(x.via)) or "", date("%b %d %H:%M", tonumber(x.rev) or 0),
            Guild.RulesText(kept))
        local personal = {}
        for _, r in ipairs(ns.Routes.List()) do if r.scope ~= "guild" then personal[#personal + 1] = r end end
        for _, r in ipairs(kept) do
            local why = Guild.Why(r, personal, ns.Characters.Professions(), ns.PlayerName())
            local level, class, member = ns.Routes.Member(r.to)
            if why then
                lines[#lines + 1] = string.format("guild rule left out: %s to %s (%s)", Guild.RuleName(r), tostring(r.to), why)
            else
                lines[#lines + 1] = string.format("guild rule %s to %s: roster %s, level %s, class %s", Guild.RuleName(r),
                    tostring(r.to), member and "yes" or "no", tostring(level), tostring(class))
            end
        end
    end
    if Guild.CanPublish() and Guild.DraftChanged() then lines[#lines + 1] = "guild template: unpublished changes" end
    return lines
end

ns.On("GUILD_ROSTER_UPDATE", function()
    for name, p in pairs(pending) do
        pending[name] = nil
        pcall(Guild.Offer, p.sender, p.author, p.rev, p.rules)
    end
    for name, p in pairs(pendingExtras) do
        pendingExtras[name] = nil
        pcall(Guild.OfferExtras, p.sender, p.author, p.rev, p.rules)
    end
end)

-- At login everyone asks with the revision they hold: whoever online has a newer copy answers,
-- and whoever has an older one asks back, so the newest copy spreads both ways.
ns.On("PLAYER_LOGIN", function()
    if not Guild.On() or not (C_Timer and type(C_Timer.After) == "function") then return end
    C_Timer.After(Guild.ASK_DELAY, function() pcall(Guild.Ask, "login") end)
end)
