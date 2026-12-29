-- Mailworthy: namespace, saved variables, events and slash commands.
-- The design (entry points, decision rule, phases) is in docs/PLAN.md.
local addonName, ns = ...

ns.NAME = addonName
ns.VERSION = "@project-version@" -- the packager substitutes the release tag (also ## Version in the .toc)

function ns.Print(msg)
    print("|cff33ff99Mailworthy|r: " .. tostring(msg))
end

function ns.Init()
    MailworthyDB = type(MailworthyDB) == "table" and MailworthyDB or {}
    MailworthyCharDB = type(MailworthyCharDB) == "table" and MailworthyCharDB or {}
    MailworthyDB.blocked = MailworthyDB.blocked or {}
    MailworthyDB.characters = MailworthyDB.characters or {}
    MailworthyDB.selftest = nil -- discovery builds' self-test data (answers, test results, old log)
    MailworthyDB.log = type(MailworthyDB.log) == "table" and MailworthyDB.log or {}
    MailworthyCharDB.lockedItems = MailworthyCharDB.lockedItems or {} -- itemID -> { link, at }
    MailworthyCharDB.routes = MailworthyCharDB.routes or {}           -- this character's bindings (Routes.lua)
    MailworthyDB.routes = MailworthyDB.routes or {}                   -- realm|faction -> the account's bindings
    MailworthyDB.peers = MailworthyDB.peers or {}                     -- realm|faction -> Mailworthy users heard from
    MailworthyDB.features = MailworthyDB.features or {}
    MailworthyDB.pins = MailworthyDB.pins or {}                       -- item ID -> { kind, link, at }: the account's pins (Pins.lua)
    -- GUID server ID -> realm name, false = seen with two names (Characters.Realm)
    MailworthyDB.realmIDs = type(MailworthyDB.realmIDs) == "table" and MailworthyDB.realmIDs or {}
    -- GUID server ID -> the realm this account's recorded characters vouch for, false = they name two
    MailworthyDB.realmGuesses = type(MailworthyDB.realmGuesses) == "table" and MailworthyDB.realmGuesses or {}
    -- realm name -> the GUID server ID the game first named it for
    MailworthyDB.realmServers = type(MailworthyDB.realmServers) == "table" and MailworthyDB.realmServers or {}
end

-- Kill switches for each piece that touches Blizzard UI, so a problem in game
-- can be isolated with /mw feature <name> off + /reload instead of a new build.
ns.Features = { DEFAULTS = {
    mailButton = true, padTriangle = true, padNav = true, padLock = true, altClickLock = true, slotBorder = true,
    pinClick = true, padPin = true,
    padPick = true, -- Square on a mailbox row picks (PadKey.KEY_FEATURE); off: the pick button is a D-pad stop again
    -- Vendor.lua: the dock opening beside the merchant, its button under the merchant window, Triangle there
    vendorDock = true, vendorButton = true, padVendor = true,
    -- BankDock.lua: the dock opening beside the bank, its button under the bank window, Triangle at the bank
    bankDock = true, bankButton = true, padBank = true,
    -- BankDock.lua + BagAddons.BankView: a bag addon's own bank window counts as the bank window on screen
    bagAddonBank = true,
    bagsButton = true, -- MailSend.lua: the mail window's Bags button (the game's ToggleAllBags; mouse and keyboard)
    -- Widgets.Fold: the "-" in every window's title bar and its folded bar; R3 folds with a controller (PadKey)
    windowFold = true, padFold = true,
    minimapButton = true, bankAltTags = true, tooltipLines = true, comms = true, staleNudge = true, crafterOffer = true,
    tiers = true, tierCheck = true, guildTemplate = true, ledger = true, questNeeds = true, autoOpen = true,
    returnToSender = true, bankAltMail = true, peerMark = true, versionNotice = true, tripNudge = true,
    baganatorTags = true, bagnonTags = true, arkInventoryTags = true, betterBagsTags = true,
    controllerForeverTags = true, auctionatorTags = true,
    priceWatch = true, -- Prices.WatchWrites: a post-hook on Auctionator's price writes (tags follow the Selling tab)
    tsmAge = true, -- Prices.TSMDataTime: TSM's realm data age, read from its AppHelper (fresher source per item)
    tsmSignals = true, -- Prices.TSMSignals: TSM's market value and sale rate in every auction verdict
    paybacks = true, -- Paybacks.lua: the needs note, payback ideas and the payback pick
    firstMailNote = true, -- FirstMail.lua: Mailworthy's note in the first mail to a player (not an own character)
    -- Suggest.lua + SuggestUI.lua: the alts' professions suggested at login (the chat line, the window opening
    -- by itself) and Mail routing's Suggested (N)... button
    altBindings = true,
    -- Auctions.lua: this account's sold and expired auctions, counted as their mail is taken (LedgerHooks'
    -- take hooks), and their part in every auction verdict (Valuation.Own)
    auctionHistory = true,
    keepBest = true, -- BestKeep.lua: the best bandage, healing potion and mana potion this character can use stay
    -- HandDown.lua: a spare bag bigger than one this character uses stays; one that isn't goes to an alt that could use it
    handDown = true,
    -- Food.lua: a buffed food goes to the character of this account it is best for (or stays on this one),
    -- and a Food binding's player gets the kind they eat
    food = true,
    -- Held.lua: what a character stores on the bank alt stays there, held for it, and Send back mails it back
    held = true,
    -- Stored.lua, BoardStored.lua: at the bank alt's bank, what is in it for each character, with Send back
    stored = true,
    askProfession = true, -- MailBanners.lua: a barely trained profession that keeps something is asked about once
    boardMotion = true, -- BoardFly.lua: on the board, items glide to their new place and fly to who gets them
    -- Board.lua, Moves.lua (docs/BOARD-PLAN.md): the Leather board in place of the mail window's lists. A beta: on by
    -- itself only in an alpha or beta build, which only players who chose such files get
    leatherBoard = ns.VERSION:find("alpha", 1, true) ~= nil or ns.VERSION:find("beta", 1, true) ~= nil,
} }

function ns.Features.Describe()
    local list = {}
    for key in pairs(ns.Features.DEFAULTS) do list[#list + 1] = key .. "=" .. (ns.Features.On(key) and "on" or "off") end
    table.sort(list)
    return table.concat(list, ", ")
end

--- Every switch's name, sorted, joined by `sep`: /mw help's list is this table, never a hand-typed copy
--- (it had drifted: bagsButton was missing).
function ns.Features.Names(sep)
    local list = {}
    for key in pairs(ns.Features.DEFAULTS) do list[#list + 1] = key end
    table.sort(list)
    return table.concat(list, sep or ", ")
end

function ns.Features.On(name)
    local saved = MailworthyDB and MailworthyDB.features and MailworthyDB.features[name]
    if saved == nil then return ns.Features.DEFAULTS[name] == true end
    return saved
end

local function featureCommand(rest)
    local name, value = rest:match("^(%S+)%s+(%S+)$")
    local known
    for key in pairs(ns.Features.DEFAULTS) do
        if name and key:lower() == name:lower() then known = key end
    end
    if not known or (value ~= "on" and value ~= "off") then
        ns.Print("Usage: /mw feature <name> on|off (then /reload). Now: " .. ns.Features.Describe())
        return
    end
    MailworthyDB.features[known] = value == "on"
    ns.Log.Add("feature", "%s %s", known, value)
    ns.Print(known .. " " .. value .. ". /reload to apply.")
end

-- Event dispatch: modules register handlers with ns.On(event, fn).
local handlers = {}
local events = CreateFrame("Frame")
ns.eventFrame = events

function ns.On(event, fn)
    if not handlers[event] then
        handlers[event] = {}
        pcall(events.RegisterEvent, events, event)
    end
    table.insert(handlers[event], fn)
end

local dispatching, afterEvent = 0, {}

--- Run `fn` once every handler of the event being dispatched has run (at once when none is):
--- for state that must outlive the other handlers of the same event, with no timer involved.
function ns.AfterEvent(fn)
    if dispatching == 0 then return fn() end
    afterEvent[#afterEvent + 1] = fn
end

function ns.Fire(event, ...)
    dispatching = dispatching + 1
    for _, fn in ipairs(handlers[event] or {}) do
        local ok, err = pcall(fn, ...)
        if not ok and ns.Log then ns.Log.Caught("error", "%s handler: %s", event, tostring(err)) end
    end
    dispatching = dispatching - 1
    if dispatching > 0 or #afterEvent == 0 then return end
    local queue = afterEvent
    afterEvent = {}
    for _, fn in ipairs(queue) do
        local ok, err = pcall(fn)
        if not ok and ns.Log then ns.Log.Caught("error", "after %s: %s", event, tostring(err)) end
    end
end

events:SetScript("OnEvent", function(_, event, ...) ns.Fire(event, ...) end)

ns.On("ADDON_LOADED", function(name)
    if name == addonName then ns.Init() end
end)

-- First handler for PLAYER_LOGIN (Core loads first): record which pieces are on,
-- so a blocked action in the log can be matched to the switches.
ns.On("PLAYER_LOGIN", function()
    if ns.Log then ns.Log.Add("feature", "at login: %s", ns.Features.Describe()) end
end)

-- {KEY} marks become the names on the player's own controller when the list is printed
-- (R1 / Triangle / L3 or RB / Y / LS: Gamepad.Fill).
local HELP = {
    "At a mailbox: open the Send Mail tab and the Mailworthy window opens (the Mailworthy button under the mail window"
        .. " toggles it). Controller: Send Mail tab ({PADRSHOULDER}); {PAD4} closes and reopens it.",
    "Lock an item (it stays locked wherever it moves): Alt+click it, or {PADLSTICK} in your bags (controller).",
    "Pin an item to always bank it: Ctrl+Alt+click it, or {PADRSTICK} in your bags (controller). Settings > Bags and"
        .. " more > Pins picks where, per character: BA (Send mails it to your bank alt) or BH (it stays, to bank here)."
        .. " Again: always vendor it (it stays, tagged V). A third time unpins."
        .. " Pinned items... (/mw pins) lists them, each with Unpin; Pin warning (/mw pinwarning on|off).",
    "Locked items show a lock while the Mailworthy window is open (settings: always); a new one shows it a moment anywhere."
        .. " In the Mailworthy window, pressing an item locks or unlocks it.",
    "/mw or /mw settings - bank alt, minimum gain, disenchant, listing length, keep your professions' materials"
        .. " (also: tags, lock symbol, minimap button)",
    "/mw routing (or /mw friends) - where your mail goes: send a profession's materials to a guild member, party"
        .. " member or one of your characters (bindings; the Mailworthy window shows them with Skip once), the guild's"
        .. " rules and the bank alt; Settings > Mail routing... opens it too",
    "/mw guild - your guild's template: turn the guild rules on or off; the guild master and officers edit it",
    "/mw locks - this character's locked items, each with Unlock (also for an item no longer in your bags)",
    "/mw pins - the pinned items, each with Unpin (also for an item no longer in your bags)",
    "/mw scan - what Mailworthy would mail and why (sends nothing)",
    "Away from a mailbox: with 4 or fewer bag slots left, one chat line a session says what is worth mailing"
        .. " (the minimap button's tooltip too; /mw feature tripNudge off)",
    "/mw ledger - what other players mailed you beyond what you sent back, and Export log (every mail sent"
        .. " and received)",
    "/mw setup - quick setup, step by step: your bank alt, what you are leveling, your friends and guild, the controls",
    "/mw summary - on your bank alt (or without one): what to list, disenchant or vendor",
    "At a vendor: the \"Mailworthy: sell V\" button under the merchant window ({PAD4} with a controller, or /mw vendor)"
        .. " lists the items tagged V and sells them, 12 stacks a press (the Buyback tab can undo a press).",
    "At your bank: the Mailworthy window beside it lists what your bags hold that is tagged BH, with a Here | Alt"
        .. " switch on each row and Deposit all (the \"Mailworthy: bank\" button under the bank, {PAD4} with a"
        .. " controller, or /mw bank).",
    "/mw feature <{FEATURES}> on|off"
        .. " - isolate a problem (then /reload)",
    "/mw report - a copyable report for bug reports",
    "/mw help - this list",
}

local function showHelp()
    ns.Print("v" .. ns.VERSION .. " - commands (/mw or /mailworthy):")
    for _, line in ipairs(HELP) do
        -- A function as the replacement: gsub then takes its result as it is (no % escapes to trip on).
        print("  " .. ns.Gamepad.Fill((line:gsub("{FEATURES}", function() return ns.Features.Names("|") end))))
    end
end

function ns.HandleSlash(msg)
    ns.lastCommand = "/mw " .. tostring(msg or "")
    local cmd, rest = string.match(string.lower(msg or ""), "^%s*(%S*)%s*(.-)%s*$")
    if cmd == "report" then
        ns.Report.Open()
    elseif cmd == "feature" then
        featureCommand(rest)
    elseif cmd == "locks" then
        ns.LocksUI.Show()
    elseif cmd == "pins" then
        ns.PinsUI.Show() -- the window, with Unpin (UX review U3; it printed the list)
    elseif cmd == "pinwarning" then
        ns.Config.Set("hidePinWarning", rest == "off")
        ns.Print("Pin warning " .. (rest == "off" and "off." or "on: pinning an item your profession uses warns once."))
        if ns.SettingsUI then ns.SettingsUI.RefreshIfShown() end
    elseif cmd == "routing" or cmd == "friends" or cmd == "bindings" then
        ns.RoutesUI.Show()
    elseif cmd == "guild" then
        ns.RoutesUI.ShowGuild()
    elseif cmd == "scan" then
        ns.Bags.Scan()
    elseif cmd == "ledger" or cmd == "log" then
        ns.LedgerUI.Show()
    elseif cmd == "summary" then
        ns.BankAlt.ShowWindow()
    elseif cmd == "vendor" then
        ns.Vendor.Toggle("/mw vendor")
    elseif cmd == "bank" then
        ns.BankDock.Toggle("/mw bank")
    elseif cmd == "setup" then
        ns.SetupUI.Show()
    elseif cmd == "" or cmd == "settings" then
        ns.SettingsUI.Show()
    else
        showHelp()
    end
end

-- Key bindings (Bindings.xml; UX pass U9, 2026-11-15): Options > Keybindings > AddOns, so a controller
-- player can open Settings or the report away from a mailbox. Only Mailworthy's own windows.
BINDING_NAME_MAILWORTHY_SETTINGS = "Mailworthy: settings"
BINDING_NAME_MAILWORTHY_REPORT = "Mailworthy: bug report"
ns.BINDINGS = { settings = true, report = true }

--- A key binding pressed (Bindings.xml): "settings" toggles the Settings window, "report" opens the report.
function MailworthyBinding(which)
    if not ns.BINDINGS[which] then return end
    ns.lastCommand = "binding " .. tostring(which)
    if which == "settings" then
        if ns.SettingsUI.Frame() and ns.SettingsUI.Frame():IsShown() then ns.SettingsUI.Frame():Hide()
        else ns.SettingsUI.Show() end
    else
        ns.HandleSlash(which)
    end
end

SLASH_MAILWORTHY1 = "/mw"
SLASH_MAILWORTHY2 = "/mailworthy"
SlashCmdList.MAILWORTHY = function(msg) ns.HandleSlash(msg) end
