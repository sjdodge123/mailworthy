-- The decision rule (docs/PLAN.md "Decision rule"): mail an item to the bank
-- alt when the auction house (after cut, deposit and postage) or disenchanting
-- beats the vendor by at least the minimum gain, or when there's no auction price yet
-- (Valuation.Unpriced); otherwise it stays in the bags.
-- Pure: no WoW API calls, so every case is a busted spec.
--
-- An item is every stack of one item link in the bags (so one item never
-- splits into "mail 20, keep 3"). Measured on Forever (2026-10-13):
--   deposit = floor(vendor value of the listing x 5%) x 1 / 4 / 12 for 2h / 8h / 24h,
--             at least 1c per listing (Forever's minimum since 2026-11-17; 1s before: MIN_DEPOSIT)
--   postage = 30c per attached stack
local _, ns = ...

local Valuation = {}
ns.Valuation = Valuation

Valuation.DEPOSIT_RATE = 0.05
-- Forever's minimum auction deposit, per listing: 1c since the weekly maintenance of 2026-11-17 (US;
-- 11-18 EU). Blizzard's hotfix notes of 2026-11-10: "Adjusted the minimum deposit amount to 1 copper
-- (was 1 silver)". It was 1s from the beta until then (a player on CurseForge, 2026-11-07), and this
-- counted 1s until 2026-12-09 (operator: "do we still have a fixed 1s ah value for all timeslots? ...
-- that is not the current ah setting as of now"). Counted per stack in the bags, each stack a listing.
Valuation.MIN_DEPOSIT = 1
Valuation.MEDIAN_DAYS = 3        -- the smoothed price: median of the last 3 scanned days
Valuation.LAUNCH_EPOCH = 1793833200 -- Forever launch: 2026-11-04 15:00 PST (docs/ALGORITHM-RESEARCH.md)
Valuation.TRADE_GOODS = 7        -- item class: cloth, ore, herbs, leather, enchanting materials...
Valuation.RAID_DAY = 35          -- Dec 9, 2026: the first raids; enchanting mats, herbs, elementals sell from here
Valuation.BANK_UNTIL_DAY = 60    -- no Bank verdicts from this launch day on (research 4.4)
Valuation.BANK_RECOVERY = 1.5    -- a glut is banked when last week's median was 1.5x today's floor price
Valuation.INFLATION_DAYS = 180   -- after RAID_DAY the minimum gain grows by 1/180 per launch day (research 4.5) ...
Valuation.INFLATION_CAP = 2      -- ... up to twice the setting: vendor prices are fixed copper, gold inflates
Valuation.INEXACT_HAIRCUT = 0.10 -- off an inexact price (Auctionator matched a similar name)
Valuation.TREND_DAYS = 10        -- liquidity: the 3-day median against the median of scanned days 4-10
Valuation.GLUT_SUPPLY = 10       -- a glut: at least 10x our count listed ...
Valuation.GLUT_DROP = 0.25       -- ... and the recent median 25% or more under the older one
-- A long shot (Valuation.LongShot): an estimated chance of selling at the last scan's price.
Valuation.LONG_SHOT_AGE = 1      -- only on a last scan that is today's or yesterday's
Valuation.LONG_SHOT_SELLS = 0.5  -- the chance at the usual price (what "half the deposit" assumes) ...
Valuation.LONG_SHOT_MIN_SELLS = 0.01 -- ... or TradeSkillMaster's sale rate, never under one in a hundred
Valuation.LONG_SHOT_TSM_DAYS = 5 -- TSM's market value under the price counts as this many days against: it
                                 -- weighs 14 days, half of the weight in the last two
Valuation.LONG_SHOT_PRIOR = 2    -- ... which counts as this many days of history
Valuation.LONG_SHOT_NEAR = 0.9   -- a day's high "reached" a price at 90% of it
-- This account's own auctions of an item (Auctions.lua; operator, 2026-12-03: "Expected gain", "3", "30 days"):
Valuation.OWN_MIN = 3   -- finished auctions (sold + expired) before an item's own history counts
Valuation.OWN_PRIOR = 2 -- the starting guess (one in two, or TSM's sale rate) counts as this many auctions
Valuation.OWN_EPSILON = 1e-9 -- "at least the starting guess", past the floating point
Valuation.DEPOSIT_MULTIPLIER = { 1, 4, 12 } -- AH durations 1 / 2 / 3 = 2h / 8h / 24h
Valuation.DURATION_HOURS = { 2, 8, 24 }

Valuation.DEFAULTS = {
    duration = 3,         -- 24h listing (operator, 2026-10-13)
    relistFactor = 0.5,   -- half the deposit counted: the game refunds it on a sale, and raw materials sell
                          -- (research 4.3); a glut counts it in full
    cut = 0.05,           -- AH cut, until a sale mail confirms it
    postage = 30,         -- copper per attached stack
    minGain = 100,        -- 1s (operator, 2026-11-07; was 5s) ...
    minGainPct = 0.25,    -- ... and 25% of the vendor value, both
    maxAgeDays = 7,       -- older Auctionator prices don't count
    disenchant = false,   -- Valuation.Settings switches it on when a disenchant addon is installed
    keepProfessionMats = true, -- materials this character's crafting professions use stay (operator, 2026-10-22)
    -- With keepProfessionMats: those materials wait on the bank alt instead of in this character's
    -- bank (the B tag, mailed like the other banked items; the Bank send switch gates them too).
    matsToBankAlt = false,
    sellGathered = false,      -- ... except what its gathering professions gather (operator, 2026-11-06: off by default)
    -- The best bandage, healing potion and mana potion this character can use stay (BestKeep.lua; operator,
    -- 2026-12-06). Per character; Config.Values turns it off on the bank alt until it is set there.
    keepBest = true,
    -- Hand down bags (HandDown.lua; operator, 2026-12-06): a spare bag bigger than one this character uses
    -- stays, one that isn't goes to an alt that could use it. Per character.
    handDownBags = true,
    -- Send food to who eats it (Food.lua; operator, 2026-12-09): a buffed food goes to the character of this
    -- account it is best for, or stays when that is this one. Per character; Config.Values turns it off on
    -- the bank alt until it is set there.
    sendFood = true,
    -- What Send takes of the bank alt's share, by verdict (Valuation.SEND; applied by Bags.ApplySendSwitches):
    sendAuction = true,    -- items for the auction house (the AH tag)
    sendDisenchant = true, -- items to disenchant (DE)
    sendBank = true,       -- items to bank for a later phase (B)
    sendVendor = false,    -- items a vendor pays more for (V): they stay unless the player wants them sent too
}

-- The setting behind each verdict tag (Valuation.Verdict), in the order the settings window shows them.
Valuation.SEND = { ah = "sendAuction", de = "sendDisenchant", b = "sendBank", v = "sendVendor" }
Valuation.SEND_ORDER = { "ah", "de", "b", "v" }
Valuation.SEND_LABEL = { ah = "Auction", de = "Disenchant", b = "Bank", v = "Vendor" }
Valuation.SEND_TAG = { ah = "AH", de = "DE", b = "BA", v = "V" } -- as the bag tags read (Palette: what Send mails is BA)
Valuation.VENDOR = "vendor" -- the route of a vendor (V) item mailed because sendVendor is on

-- What each crafting profession needs from the trade goods (class 7) in the bags, by
-- the profession's skill line ID (GetProfessionInfo's 7th return) and the item's
-- subclass (modern numbering, as Valuation.SUBCLASS: 1 parts, 2 explosives, 3 devices,
-- 5 cloth, 6 leather, 7 metal & stone, 8 meat and fish, 9 herbs, 12 enchanting).
-- Gathering professions (Mining, Herbalism, Skinning, Fishing) need nothing: what they
-- gather is what gets sold. Elemental materials are used by several professions in
-- small amounts and stay mailable (lock them to keep them).
Valuation.PROFESSION_MATS = {
    [164] = { name = "Blacksmithing", subclasses = { [7] = true }, mats = "metal and stone" },
    [202] = { name = "Engineering", subclasses = { [7] = true, [1] = true, [2] = true, [3] = true },
        mats = "metal and stone, parts, explosives, devices" },
    [165] = { name = "Leatherworking", subclasses = { [6] = true }, mats = "leather and hides" },
    [197] = { name = "Tailoring", subclasses = { [5] = true }, mats = "cloth" },
    [129] = { name = "First Aid", subclasses = { [5] = true },
        mats = "cloth, healing-potion herbs, venom sacs, leather, poultice reagents" },
    [171] = { name = "Alchemy", subclasses = { [9] = true }, mats = "herbs" },
    [333] = { name = "Enchanting", subclasses = { [12] = true }, mats = "dust, essences and shards" },
    [185] = { name = "Cooking", subclasses = { [8] = true }, mats = "meat and fish" },
}

-- Beyond the subclasses, the exact items each profession keeps (Tiers.KEEP, TierData.lua): on
-- Forever First Aid also makes potions, Anti-Venoms and Tourniquets; a blacksmith's gems, an
-- engineer's cloth, a cook's tea herbs ... while levelling (research and operator, 2026-11-06).
for id, p in pairs(Valuation.PROFESSION_MATS) do p.items = ns.Tiers.KEEP[id] end

-- What each gathering profession brings in, by skill line ID and trade-goods subclass. Used
-- only by the "Sell what I gather" setting (sellGathered, off by default): a miner who is
-- also a blacksmith, an herbalist who is also an alchemist, ... mails what they gather to
-- be sold instead of keeping it for the crafting profession (operator, 2026-11-06: "some
-- players use gathering professions simply to gather materials to send to the ah").
-- Mining covers all of metal & stone (ore, stone, and the bars its own smelting makes).
Valuation.GATHERED_MATS = {
    [186] = { name = "Mining", subclasses = { [7] = true }, mats = "metal and stone" },
    [182] = { name = "Herbalism", subclasses = { [9] = true }, mats = "herbs" },
    [393] = { name = "Skinning", subclasses = { [6] = true }, mats = "leather and hides" },
    [356] = { name = "Fishing", subclasses = { [8] = true }, mats = "fish" },
}

--- Pure: the gathering professions among `professions` (ids or { skillLine = } entries).
function Valuation.GatheringProfessions(professions)
    local list = {}
    for _, p in ipairs(type(professions) == "table" and professions or {}) do
        local id = type(p) == "table" and p.skillLine or p
        local known = Valuation.GATHERED_MATS[tonumber(id) or -1]
        if known then list[#list + 1] = known end
    end
    return list
end

--- Pure: the name of this character's gathering profession that brings in the item, or nil.
function Valuation.GatheredBy(item, professions)
    if item.classID ~= Valuation.TRADE_GOODS then return nil end
    for _, p in ipairs(Valuation.GatheringProfessions(professions)) do
        if p.subclasses[item.subclassID] then return p.name end
    end
    return nil
end

--- Pure: the crafting professions among `professions` (a list of skill line IDs, or of
--- { skillLine = ... } entries) that Mailworthy keeps materials for: { { name, mats }, ... }.
function Valuation.CraftingProfessions(professions)
    local list = {}
    for _, p in ipairs(type(professions) == "table" and professions or {}) do
        local id = type(p) == "table" and p.skillLine or p
        local known = Valuation.PROFESSION_MATS[tonumber(id) or -1]
        if known then list[#list + 1] = known end
    end
    return list
end

--- Pure: a crafting profession (a PROFESSION_MATS entry) uses the item: a trade good of one
--- of its subclasses, or one of its listed `items` (by item ID, whatever its class).
function Valuation.Uses(p, item)
    if type(p) ~= "table" then return false end
    if p.items and p.items[tonumber(item.itemID) or -1] then return true end
    return item.classID == Valuation.TRADE_GOODS and p.subclasses[item.subclassID] == true
end

-- A switch per profession, per character (operator, 2026-11-29: "i'll have first aid level 5 with no
-- intention of actually leveling first aid on that character but it keeps telling me to bank here";
-- media/bank-dock-prototype.html, pick 3A: it replaces the all-or-nothing "Profession materials" button):
--   here  its materials stay, to bank on this character (BH)
--   alt   they are mailed to the bank alt to hold (BA)
--   off   not leveling it: they are valued like anything else
-- `settings.professionModes[key]` (Config: MailworthyCharDB.professionModes), `key` a crafting profession's
-- skill line ID or a class skill's id (ClassSkills: "lockpicking"; here or off, it is used from the bags).
-- A profession the player hasn't set follows what the old button saved (keepProfessionMats,
-- matsToBankAlt), so nothing changes on an older build's settings until a switch is pressed.
Valuation.MODE_HERE, Valuation.MODE_ALT, Valuation.MODE_OFF = "here", "alt", "off"
Valuation.MODES = { "here", "alt", "off" }

--- Pure: this character's switch for a profession: "here" / "alt" / "off".
function Valuation.ProfessionMode(settings, key)
    if type(settings) ~= "table" then return "off" end
    local saved = type(settings.professionModes) == "table" and settings.professionModes[tonumber(key) or key] or nil
    if saved == "here" or saved == "alt" or saved == "off" then return saved end
    if not settings.keepProfessionMats then return "off" end
    return settings.matsToBankAlt and "alt" or "here"
end

--- Pure: the entries of `settings.professions` whose switch is `mode`; without `mode`, every one that
--- isn't off (a list for Valuation.NeededBy).
function Valuation.ProfessionsOn(settings, mode)
    local list = {}
    for _, p in ipairs(type(settings) == "table" and type(settings.professions) == "table" and settings.professions or {}) do
        local now = Valuation.ProfessionMode(settings, tonumber(type(p) == "table" and p.skillLine or p))
        if (mode == nil and now ~= "off") or now == mode then list[#list + 1] = p end
    end
    return list
end

--- Pure: a crafting profession's skill line ID from its name (a verdict's `neededBy`), or nil.
function Valuation.ProfessionID(name)
    for id, p in pairs(Valuation.PROFESSION_MATS) do
        if p.name == name then return id end
    end
    return nil
end

--- Pure: a copy of `settings` in which no profession keeps anything (a row's Alt: Routes.ToBankAlt).
function Valuation.WithoutProfessions(settings)
    local s = {}
    for k, v in pairs(settings or Valuation.DEFAULTS) do s[k] = v end
    s.keepProfessionMats, s.professionModes = false, nil
    return s
end

--- Pure: a copy of `settings` in which every profession on Alt is on Here (a row's saved Here on a
--- material its profession sends to the bank alt: Routes.ToBankHere). One that is off stays off.
function Valuation.AltAsHere(settings)
    local s, modes = {}, {}
    for k, v in pairs(settings or Valuation.DEFAULTS) do s[k] = v end
    for k, v in pairs(type(s.professionModes) == "table" and s.professionModes or {}) do modes[k] = v end
    for _, p in ipairs(type(s.professions) == "table" and s.professions or {}) do
        local id = tonumber(type(p) == "table" and p.skillLine or p)
        if id and Valuation.ProfessionMode(settings, id) == "alt" then modes[id] = "here" end
    end
    s.professionModes = modes
    return s
end

--- Pure: the name of this character's crafting profession that uses the item, or nil.
--- A profession whose skill (`rank` in a { skillLine, rank } entry) is past the item
--- (Tiers: Linen Cloth is done for First Aid at 80) doesn't count, unless `tiers` is
--- false. Second return: { name, skill } of the first profession past it, when none
--- needs it; third: the skill at which the needing profession will be done with it; fourth:
--- the conversion ({ into, count, name }) when it's past its own recipes but converting it pays
--- (Tiers.WorthConverting with `priceOf`, an itemID -> unit auction price function); fifth: the
--- non-grey recipe ({ recipe, difficulty, via }) the profession window last showed still using a
--- material the table calls done (the entry's `stillUsed`, TierCheck.Annotate): it stays; sixth: the
--- needing profession's skill now (with the third), so the reason can say how far it is from done.
function Valuation.NeededBy(item, professions, tiers, priceOf)
    local outgrown
    for _, p in ipairs(type(professions) == "table" and professions or {}) do
        local id = tonumber(type(p) == "table" and p.skillLine or p)
        local known = Valuation.PROFESSION_MATS[id or -1]
        if Valuation.Uses(known, item) then
            local rank = type(p) == "table" and tonumber(p.rank) or nil
            local outgrownHere = tiers ~= false and ns.Tiers.Outgrown(id, item.itemID, rank)
            local window = outgrownHere and type(p.stillUsed) == "table" and p.stillUsed[tonumber(item.itemID) or -1] or nil
            local convert = outgrownHere and not window and ns.Tiers.WorthConverting(id, item.itemID, priceOf) or nil
            if window then
                return known.name, nil, nil, nil, window
            elseif convert then
                return known.name, nil, nil, convert
            elseif outgrownHere then
                outgrown = outgrown or { name = known.name, skill = rank }
            else
                local at = tiers ~= false and ns.Tiers.Threshold(id, item.itemID) or nil
                return known.name, nil, at, nil, nil, at and rank or nil
            end
        end
    end
    return nil, outgrown
end

--- Pure: days since the realm launched (0 before launch and on launch day). `now` is
--- the server time; `firstSeen` the first server time Mailworthy saw this realm, which
--- stands in for the launch of any realm that opens later than Forever's first wave.
function Valuation.ServerDay(now, firstSeen)
    now = tonumber(now)
    if not now then return nil end
    local launch = Valuation.LAUNCH_EPOCH
    if tonumber(firstSeen) and firstSeen < launch then launch = firstSeen end
    return math.max(0, math.floor((now - launch) / 86400))
end

-- Unpriced items (operator, 2026-11-08: "going to the bank alt on no data is better than holding
-- on the main"): with an auction price source installed but no auction price for an item, it is
-- mailed to the bank alt (route NO_PRICE, chip "No price") to wait there for one, instead of
-- staying in the bags. Grey junk stays for the vendor; a failed price call is never "no price
-- yet" (AGENTS safety): that item stays. The hard keeps (locked, soulbound, quest, conjured, a
-- quest needs it, in use, tools) and the profession keep come first, as for everything.
Valuation.NO_PRICE = "noprice"
Valuation.UNPRICED_GEAR = true -- unpriced green / blue weapons and armor go too (see the PR's questions)

-- Staple trade goods ("flat rules for certain common tradegoods", operator, 2026-11-08): what
-- always sells above a vendor on any realm, at any level. Used only when there's no auction
-- price: then the item is mailed as a common item ("always mail", never an invented copper
-- value), with the Bank verdict (BankReason: late-demand goods before the first raids) on top.
-- Without any price source too, whatever its quality (the green and blue essences, shards and
-- elemental essences, which the white-items rule would keep). Replaces the launch-days 0-13
-- exception for white trade goods (2026-10-20). Classic item IDs (cross-checked with TierData.lua,
-- Disenchant.lua and Stale.lua where they appear there).
Valuation.STAPLES = {
    -- cloth
    [2589] = "Linen Cloth", [2592] = "Wool Cloth", [4306] = "Silk Cloth", [4338] = "Mageweave Cloth",
    [14047] = "Runecloth", [14256] = "Felcloth",
    -- leather and hides
    [2934] = "Ruined Leather Scraps", [2318] = "Light Leather", [2319] = "Medium Leather", [4234] = "Heavy Leather",
    [4304] = "Thick Leather", [8170] = "Rugged Leather", [783] = "Light Hide", [4232] = "Medium Hide",
    [4235] = "Heavy Hide", [8169] = "Thick Hide", [8171] = "Rugged Hide",
    -- ore, bars and stone
    [2770] = "Copper Ore", [2771] = "Tin Ore", [2772] = "Iron Ore", [2775] = "Silver Ore", [2776] = "Gold Ore",
    [3858] = "Mithril Ore", [7911] = "Truesilver Ore", [10620] = "Thorium Ore", [11370] = "Dark Iron Ore",
    [2840] = "Copper Bar", [3576] = "Tin Bar", [2841] = "Bronze Bar", [2842] = "Silver Bar", [3575] = "Iron Bar",
    [3577] = "Gold Bar", [3859] = "Steel Bar", [3860] = "Mithril Bar", [6037] = "Truesilver Bar", [12359] = "Thorium Bar",
    [2835] = "Rough Stone", [2836] = "Coarse Stone", [2838] = "Heavy Stone", [7912] = "Solid Stone", [12365] = "Dense Stone",
    -- herbs
    [2447] = "Peacebloom", [765] = "Silverleaf", [2449] = "Earthroot", [785] = "Mageroyal", [2450] = "Briarthorn",
    [3820] = "Stranglekelp", [2453] = "Bruiseweed", [3355] = "Wild Steelbloom", [3369] = "Grave Moss",
    [3356] = "Kingsblood", [3357] = "Liferoot", [3818] = "Fadeleaf", [3821] = "Goldthorn", [3358] = "Khadgar's Whisker",
    [3819] = "Wintersbite", [4625] = "Firebloom", [8831] = "Purple Lotus", [8836] = "Arthas' Tears", [8838] = "Sungrass",
    [8839] = "Blindweed", [8845] = "Ghost Mushroom", [8846] = "Gromsblood", [13464] = "Golden Sansam",
    [13463] = "Dreamfoil", [13465] = "Mountain Silversage", [13466] = "Plaguebloom", [13467] = "Icecap",
    [13468] = "Black Lotus",
    -- elemental
    [7067] = "Elemental Earth", [7068] = "Elemental Fire", [7069] = "Elemental Air", [7070] = "Elemental Water",
    [7075] = "Core of Earth", [7076] = "Essence of Earth", [7077] = "Heart of Fire", [7078] = "Essence of Fire",
    [7079] = "Globe of Water", [7080] = "Essence of Water", [7081] = "Breath of Wind", [7082] = "Essence of Air",
    [7972] = "Ichor of Undeath", [12803] = "Living Essence", [12808] = "Essence of Undeath",
    -- enchanting
    [10940] = "Strange Dust", [11083] = "Soul Dust", [11137] = "Vision Dust", [11176] = "Dream Dust",
    [16204] = "Illusion Dust", [10938] = "Lesser Magic Essence", [10939] = "Greater Magic Essence",
    [10998] = "Lesser Astral Essence", [11082] = "Greater Astral Essence", [11134] = "Lesser Mystic Essence",
    [11135] = "Greater Mystic Essence", [11174] = "Lesser Nether Essence", [11175] = "Greater Nether Essence",
    [16202] = "Lesser Eternal Essence", [16203] = "Greater Eternal Essence", [10978] = "Small Glimmering Shard",
    [11084] = "Large Glimmering Shard", [11138] = "Small Glowing Shard", [11139] = "Large Glowing Shard",
    [11177] = "Small Radiant Shard", [11178] = "Large Radiant Shard", [14343] = "Small Brilliant Shard",
    [14344] = "Large Brilliant Shard",
}

function Valuation.IsStaple(item)
    return Valuation.STAPLES[tonumber(item.itemID) or -1] ~= nil
end

-- Recipes (item class 9) by subclass (Enum.ItemRecipeSubclass, Blizzard_APIDocumentationGenerated/
-- ItemConstantsDocumentation.lua on Forever): the crafting profession (skill line ID, as
-- PROFESSION_MATS) that learns it. Books (0) and Fishing (9) have no crafting profession: they
-- follow the normal rule. A profession binding takes its recipes (Routes.Matches).
Valuation.RECIPE = 9
Valuation.RECIPE_PROFESSION = {
    [1] = 165, [2] = 197, [3] = 202, [4] = 164, [5] = 185, [6] = 171, [7] = 129, [8] = 333,
}

--- Pure: the crafting profession (skill line ID) that learns a recipe, or nil.
function Valuation.RecipeProfession(item)
    if item.classID ~= Valuation.RECIPE then return nil end
    return Valuation.RECIPE_PROFESSION[tonumber(item.subclassID) or -1]
end

-- Research 4.4: trade goods whose demand comes with the level-60 crowd and the first
-- raids, not while everyone levels. Subclasses use the modern client's numbering.
Valuation.SUBCLASS = { METAL = 7, HERB = 9, ELEMENTAL = 10, ENCHANTING = 12 }
Valuation.STARTER_HERBS = { -- sold now: levelling alchemists want them, and the player needs the gold
    [2447] = "Peacebloom", [765] = "Silverleaf", [2449] = "Earthroot", [785] = "Mageroyal",
    [2450] = "Briarthorn", [3820] = "Stranglekelp",
}
Valuation.LATE_METALS = {
    [3858] = "Mithril Ore", [3860] = "Mithril Bar", [7911] = "Truesilver Ore", [6037] = "Truesilver Bar",
    [10620] = "Thorium Ore", [12359] = "Thorium Bar", [11370] = "Dark Iron Ore", [11371] = "Dark Iron Bar",
    [12360] = "Arcanite Bar",
}

--- Pure: what kind of late-demand item this is ("enchanting materials", "herbs", "elemental
--- materials", "high-level metal"), or nil for everything that sells now.
function Valuation.LateDemand(item)
    if item.classID ~= Valuation.TRADE_GOODS then return nil end
    local sub = item.subclassID
    if sub == Valuation.SUBCLASS.ENCHANTING then return "enchanting materials" end
    if sub == Valuation.SUBCLASS.ELEMENTAL then return "elemental materials" end
    if sub == Valuation.SUBCLASS.HERB and not Valuation.STARTER_HERBS[item.itemID] then return "herbs" end
    if Valuation.LATE_METALS[item.itemID] then return "high-level metal" end
    return nil
end

--- Pure: for an item that is being mailed for the auction house (or as a common item):
--- the reason to bank it on the alt instead of listing it now, or nil. Before the first
--- raids, late-demand trade goods; until BANK_UNTIL_DAY, a glut that was worth 1.5x more
--- last week. Never without a known server day, never for disenchanting.
function Valuation.BankReason(item, r, settings)
    local day = tonumber(settings and settings.serverDay)
    if day == nil or day >= Valuation.BANK_UNTIL_DAY then return nil end
    if day < Valuation.RAID_DAY then
        local what = Valuation.LateDemand(item)
        if what then return string.format("bank: %s sell once raids open (launch day %d)", what, Valuation.RAID_DAY) end
    end
    local L = r and r.liquidity
    if item.classID == Valuation.TRADE_GOODS and L and L.glut and L.older and r.ahUnit
        and L.older >= Valuation.BANK_RECOVERY * r.ahUnit then
        return string.format("bank: the market is flooded (%d listed, %+d%% vs last week)", L.available,
            math.floor(L.trend * 100 + 0.5))
    end
    return nil
end

--- Settings for a scan: saved values over the defaults. The disenchant default
--- follows the disenchant addon (Siz DisenchantValue or Disenchantry installed)
--- until the player sets it (then their choice sticks).
function Valuation.Settings(saved, disenchantAddonInstalled)
    local s = {}
    for k, v in pairs(Valuation.DEFAULTS) do s[k] = v end
    s.disenchant = disenchantAddonInstalled == true
    for k, v in pairs(type(saved) == "table" and saved or {}) do
        if Valuation.DEFAULTS[k] ~= nil and type(v) == type(Valuation.DEFAULTS[k]) then s[k] = v end
    end
    if not Valuation.DEPOSIT_MULTIPLIER[s.duration] then s.duration = Valuation.DEFAULTS.duration end
    return s
end

--- Pure: the deposit for `count` items listed in `listings` auctions (default 1): the
--- vendor-based deposit, and never under Forever's minimum per listing.
function Valuation.Deposit(vendorUnit, count, duration, listings)
    local mult = Valuation.DEPOSIT_MULTIPLIER[duration] or Valuation.DEPOSIT_MULTIPLIER[Valuation.DEFAULTS.duration]
    local deposit = math.floor((vendorUnit or 0) * (count or 0) * Valuation.DEPOSIT_RATE) * mult
    return math.max(deposit, Valuation.MIN_DEPOSIT * math.max(1, tonumber(listings) or 1))
end

-- Profession tools stay in the bags whatever they'd sell for (the v0.2.0 scan
-- listed a Fishing Pole to mail). Classic item IDs; fishing poles also by class
-- (weapon, subclass 20).
Valuation.TOOLS = {
    [2901] = "Mining Pick", [5956] = "Blacksmith Hammer", [7005] = "Skinning Knife",
    [4471] = "Flint and Tinder", [6219] = "Arclight Spanner", [10498] = "Gyromatic Micro-Adjustor",
    [6218] = "Runed Copper Rod", [6339] = "Runed Silver Rod", [11130] = "Runed Golden Rod",
    [11145] = "Runed Truesilver Rod", [16207] = "Runed Arcanite Rod", [6256] = "Fishing Pole",
}
Valuation.FISHING_POLE_SUBCLASS = 20

function Valuation.IsTool(item)
    return Valuation.TOOLS[item.itemID] ~= nil
        or (item.classID == 2 and item.subclassID == Valuation.FISHING_POLE_SUBCLASS)
end

--- Conjured items (Conjured.lua: healthstones, mana gems, a mage's food and water) never leave
--- the bags: `item.conjured` (the bag scan's answer, which reads the tooltip too) or a known ID.
function Valuation.IsConjured(item)
    return item.conjured == true or ns.Conjured.Known(item.itemID)
end

--- Ammo the equipped ranged weapon fires (Ammo.lua, operator 2026-11-14: "Matching type only"):
--- `item.ammo`, the bag scan's answer.
function Valuation.IsAmmo(item)
    return item.ammo == true
end

--- Soulbound, quest and conjured items can never be mailed: the window doesn't list them.
function Valuation.Unmailable(result)
    return Valuation.Flag(result, "unmailable")
end

--- Armor (class 4) or weapon (class 2), uncommon or better.
function Valuation.CanDisenchant(item)
    return (item.classID == 2 or item.classID == 4) and (item.quality or 0) >= 2
end

--- The unit price an item is valued at (docs/ALGORITHM-RESEARCH.md 4.1 / 4.7): the last
--- scan's price, or the median of the highest minimum buyout over the last MEDIAN_DAYS
--- scanned days when that is lower, so one empty-market spike in the latest scan can't make
--- a dud mailworthy. An inexact price loses INEXACT_HAIRCUT. Returns copper (nil without a
--- price) and the number of scanned days behind it (1 = the last scan alone).
local function median(list)
    local n = #list
    if n == 0 then return nil end
    table.sort(list)
    return n % 2 == 1 and list[(n + 1) / 2] or math.floor((list[n / 2] + list[n / 2 + 1]) / 2)
end

--- The scanned days of a price history (rows with a maxSeen), newest first.
local function scannedDays(price)
    local days = {}
    for _, row in ipairs(type(price) == "table" and type(price.history) == "table" and price.history or {}) do
        if type(row) == "table" and row.maxSeen then days[#days + 1] = row end
    end
    return days
end

--- `field` = "maxSeen" (default) or "minSeen" (a glut: the floor of the market).
--- The median only ever lowers the price: when the last scan is under it, the last scan wins
--- (a CurseForge report, 2026-11-07: "says silk cloth 5s30 while its 2s70"). Auctionator's
--- maxSeen is the day's HIGHEST minimum buyout, so on a falling market (a fresh realm) the
--- median of the last days' highs trails the market and over-values everything; the last
--- scan is what a listing competes with today, and it's the price Auctionator itself shows.
--- Third and fourth returns, when the last scan won: the median it beat and its days.
function Valuation.SmoothedPrice(price, field)
    if type(price) ~= "table" or price.ah == nil then return nil, 0 end
    local recent = {}
    for i, row in ipairs(scannedDays(price)) do
        if i > Valuation.MEDIAN_DAYS then break end
        recent[#recent + 1] = row[field or "maxSeen"] or row.maxSeen
    end
    local unit, scans, over, overDays = price.ah, 1, nil, nil
    if #recent >= 2 then
        local m = median(recent)
        if m <= price.ah then unit, scans = m, #recent else over, overDays = m, #recent end
    end
    if price.exact == false then unit = math.floor(unit * (1 - Valuation.INEXACT_HAIRCUT)) end
    return unit, scans, over, overDays
end

--- Pure (research 4.3): how the market for an item looks, from Auctionator's history.
--- { available = units listed at the last scan, recent / older = medians of the last 3 and
--- the previous 7 scanned days, trend = recent / older - 1 (nil with fewer than 2 + 2 days),
--- glut = at least GLUT_SUPPLY x `count` listed and the trend down GLUT_DROP or more }.
--- A glut is valued at the floor of the market with the deposit counted as lost.
function Valuation.Liquidity(price, count)
    local L = { available = type(price) == "table" and tonumber(price.available) or nil, glut = false }
    local recent, older = {}, {}
    for i, row in ipairs(scannedDays(price)) do
        if i <= Valuation.MEDIAN_DAYS then recent[#recent + 1] = row.maxSeen
        elseif i <= Valuation.TREND_DAYS then older[#older + 1] = row.maxSeen end
    end
    if #recent >= 2 and #older >= 2 then
        L.recent, L.older = median(recent), median(older)
        if L.older > 0 then L.trend = L.recent / L.older - 1 end
    end
    L.glut = L.available ~= nil and tonumber(count) ~= nil and L.available >= Valuation.GLUT_SUPPLY * count
        and L.trend ~= nil and L.trend <= -Valuation.GLUT_DROP
    return L
end

--- Pure: TradeSkillMaster's numbers for a price, as the verdicts may use them (operator, 2026-11-30: "can
--- we build out the tsm data integrations so that our recommendations are more accurate?", pick "Every
--- AH verdict"; Prices.TSMSignals fills `price.tsm`): { market (its market value, copper per unit: only
--- while its realm data is no older than the age limit), saleRate (the region's share of postings that
--- sell, 0 to 1) }, or nil when it has neither. Never after a failed price call.
function Valuation.TSM(price)
    local t = type(price) == "table" and not price.failed and type(price.tsm) == "table" and price.tsm or nil
    if not t then return nil end
    local market = t.current == true and tonumber(t.market) or nil
    if market and market <= 0 then market = nil end
    local rate = tonumber(t.saleRate)
    if rate and (rate <= 0 or rate ~= rate) then rate = nil end
    if rate and rate > 1 then rate = 1 end
    if not market and not rate then return nil end
    return { market = market, saleRate = rate }
end

-- A commodity's price by depth (operator, 2026-12-10, pick 4D on media/route-override-prototype.html: "the
-- longshot rule moreso applies to a piece of gear that might or might not sell. the price of a commodity
-- like leather is a lot more solid and doesnt swing around like a random piece of gear would. the volume
-- that the leather is selling at speaks a lot more about the ability to sell"). The median keeps one
-- overpriced listing from emptying the bags; for a trade good, how many units are listed says whether
-- the last scan is one listing or the market. So a trade good whose last scan (today's or yesterday's)
-- is above its usual price is counted between the two, by the units listed against ours:
--     counted = usual x (last / usual) ^ (listed / (listed + count))
-- (the long shot's own depth formula, Valuation.LongShot part 4, without its chance: a commodity sells at
-- the market's price). 20 Light Leather, usual 22c, last scan 1s: 5 listed, 30c; 40 listed, 60c; 400
-- listed, 93c. Without a count of units listed (TradeSkillMaster alone gives none) nothing changes.
-- It starts from TradeSkillMaster's market value when that is the usual price, and can count above it
-- (operator, the same day, asked whether it may: "Yes, allow it").
-- Auctionator's count is the highest it saw that day, so a buyout since can overstate it: said in the
-- README. The numbers are judgement (docs/ALGORITHM-RESEARCH.md 17).

--- Pure: the unit price a trade good is counted at when its last scan is above `usual` (Valuation.UnitPrice's:
--- the median, or TradeSkillMaster's market value), and { usual, last, listed } saying so; `usual` and nil
--- for anything else (not a trade good, no price or a failed call, a scan older than yesterday, no count of
--- units listed, a last scan at or under the usual price).
function Valuation.DepthPrice(item, price, usual)
    if type(item) ~= "table" or item.classID ~= Valuation.TRADE_GOODS then return usual, nil end
    if type(price) ~= "table" or price.failed or price.ah == nil or not usual or usual <= 0 then return usual, nil end
    local age = tonumber(price.age)
    if age == nil or age > Valuation.LONG_SHOT_AGE then return usual, nil end
    local listed = Valuation.Listed(price)
    if not listed then return usual, nil end
    local last = price.ah
    if price.exact == false then last = math.floor(last * (1 - Valuation.INEXACT_HAIRCUT)) end
    if last <= usual then return usual, nil end
    local n = math.max(1, tonumber(item.count) or 1)
    -- Never in a glut, whoever asks (Codex review, 2026-12-10: the verdict asked for the floor price and
    -- got no depth, a binding's cap asked for the usual one and got it: two prices for one item).
    if Valuation.Liquidity(price, n).glut then return usual, nil end
    local counted = math.floor(usual * (last / usual) ^ (listed / (listed + n)) + 0.5)
    if not (counted > usual and counted <= last) then return usual, nil end -- (a NaN is neither)
    return counted, { usual = usual, last = last, listed = listed }
end

--- Pure: the units listed at the last scan as a rule may count them (`price.available`), or nil for no
--- count: none recorded (nil, and 0: an item with a price had at least one unit listed, so 0 is a count
--- that wasn't taken, never an empty market), not a finite number (Codex review, 2026-12-10: a count of
--- inf made the price NaN, and a cap compared with NaN lets everything through), or a count of another day
--- than the price's (`price.availableDay` and `price.day`, Prices.LookupAuctionator: the newest history
--- row can be older than the scan the price is from; days that can't be told are taken as the same).
function Valuation.Listed(price)
    if type(price) ~= "table" then return nil end
    local listed = tonumber(price.available)
    if not listed or listed ~= listed or listed <= 0 or listed == math.huge then return nil end
    if price.availableDay ~= nil and price.day ~= nil and price.availableDay ~= price.day then return nil end
    return listed
end

--- Pure: the unit price an item is valued at, everywhere a rule reads one (the verdict, a binding's cap,
--- the Gear switch, disenchant-here): Valuation.SmoothedPrice, then TradeSkillMaster's market value when
--- that is lower (Codex review, 2026-11-30: capped in the verdict only, a binding's cap and its Gear
--- switch read two different prices for one item), then, with `item` (a trade good: its count says how
--- deep the market is against it), Valuation.DepthPrice. Returns SmoothedPrice's four, then { market, was }
--- when TSM's value lowered it, then DepthPrice's { usual, last, listed } when the depth raised it.
--- `field` "minSeen" (a glut: the floor of the market) is never raised.
function Valuation.UnitPrice(price, field, item)
    local unit, scans, over, overDays = Valuation.SmoothedPrice(price, field)
    if unit == nil then return nil, scans end
    local tsm = Valuation.TSM(price)
    local cap
    if tsm and tsm.market and tsm.market < unit then
        unit, cap = tsm.market, { market = tsm.market, was = unit }
    end
    local depth
    if item ~= nil and field == nil then unit, depth = Valuation.DepthPrice(item, price, unit) end
    return unit, scans, over, overDays, cap, depth
end

--- Pure: this account's own chance of selling an item, from its finished auctions (operator, 2026-12-03:
--- "can we keep a tracker of how many times we posted an item and had it expire and then change our
--- recommendation of ah vs V based on that data?"; picked "Expected gain", from "3" finished auctions).
--- `item.auctions` (Bags, from Auctions.For): { sold, expired } mails of the last 30 days. The chance is
--- the rule of succession, (sold + 1) / (sold + expired + 2): the starting guess of one in two counts as
--- OWN_PRIOR auctions; with TradeSkillMaster's region sale rate, that rate is the guess. Returns { chance,
--- sold, expired, prior }, or nil under OWN_MIN finished auctions, without a price or after a failed
--- price call. The numbers are judgement (docs/ALGORITHM-RESEARCH.md 9): nothing measured yet.
function Valuation.Own(item, price)
    local a = type(item) == "table" and type(item.auctions) == "table" and item.auctions or nil
    if not a or type(price) ~= "table" or price.failed then return nil end
    local sold = math.max(0, math.floor(tonumber(a.sold) or 0))
    local expired = math.max(0, math.floor(tonumber(a.expired) or 0))
    if sold + expired < Valuation.OWN_MIN then return nil end
    local tsm = Valuation.TSM(price)
    local prior = tsm and tsm.saleRate or Valuation.LONG_SHOT_SELLS
    return { chance = (sold + Valuation.OWN_PRIOR * prior) / (sold + expired + Valuation.OWN_PRIOR),
        sold = sold, expired = expired, prior = prior }
end

--- Pure: the share of the deposit counted as spent. Without a sale rate, the setting's half (the game
--- refunds it on a sale, and raw materials sell); with TradeSkillMaster's, the share of postings that
--- don't sell: 90% for an item that sells one time in ten, 20% for one that sells four in five. A glut
--- counts it whole, as before.
function Valuation.DepositShare(saleRate, glut, settings)
    if glut then return 1 end
    if saleRate then return 1 - saleRate end
    return settings.relistFactor
end

--- Pure: a long shot (operator, 2026-11-30, on an item tagged V at a 3s 3-day median while the last scan
--- said 29s: "the current price is 29s, it might be worth the risk to ah it"; picked: "Long shot to AH").
--- SmoothedPrice values a spike at the median, so one overpriced listing can't make a dud look
--- mailworthy. But a spike sometimes is the new price, and trying costs little: so an item the median
--- says isn't worth it still goes to the auction house when its EXPECTED gain, at an estimated chance of
--- selling, clears the usual threshold. Four parts (operator, same day, on docs/ALGORITHM-RESEARCH.md
--- 7.5's four refinements: "can you do 1-4?"):
---   1. a taller spike sells less often: the chance starts at LONG_SHOT_SELLS (one in two, what "half
---      the deposit" already assumes at the usual price) divided by the square root of the spike's height;
---   2. has the price been here before: that guess counts as LONG_SHOT_PRIOR days of history, and every
---      earlier scanned day (up to Auctionator's 21) counts as one more: a day whose high reached the
---      price (within LONG_SHOT_NEAR) for, any other against. Never seen in two days: still likely
---      enough; never seen in twenty: no;
---   3. the postage is spent for sure, the deposit only when the spike is still there once the bank alt
---      lists it and the listing then fails, which is as often as it sells: so
---      expected = chance x (gain if sold - deposit) - postage (on the bank alt's own view, no postage);
---   4. a thin market says less: with `listed` units at the last scan against our `count`, the price
---      counted lies between the median and the last scan, median x (last / median) ^ (listed / (listed +
---      count)). Auctionator's quantity is the highest it saw that day, so it is a ceiling on what the
---      last scan listed: a small one is a thin market for sure; a large one may be stock that was bought
---      out since, and then nothing is taken off (Codex review, 2026-11-30: a "cheaper earlier today"
---      test can't tell, Auctionator keeps a day's low only when it comes after a higher price).
--- With TradeSkillMaster's numbers (Valuation.TSM): its sale rate is the chance at the usual price in
--- place of one in two (so the deposit is lost (1 - rate) / rate times as often as the item sells), and
--- its market value is the check on a leftover listing: when it has reached the price counted, the
--- market moved and the chance is that rate itself, whatever the spike's height or the history say;
--- when it hasn't, it counts as LONG_SHOT_TSM_DAYS more days on which the price wasn't reached.
--- Still: only when the median (or TSM's market value) lowered the price, never in a glut, and only on
--- a last scan LONG_SHOT_AGE days old at most. The numbers are judgement resting on what section 7 read (eBay
--- sell-through against price, the rule of succession), not measured here: no sale data.
--- Returns { unit (the price it is counted at), last (the last scan's), chance, expected, gain (if it
--- sells at `unit`, postage paid), cost (what a failed listing costs: deposit + postage), median, days
--- (the median it is valued at otherwise, and its days), seen, of (earlier days that reached it, and how
--- many there are: Auctionator's own days only), listed (the quantity used, or nil), atMedian (the
--- verdict's own gain), sells (TSM's sale rate, when used), moved (TSM's market value reached it),
--- tsmDays (the days TSM's market value counted against it) }, or nil.
function Valuation.LongShot(item, price, r, settings)
    if type(price) ~= "table" or price.failed or price.ah == nil or type(r) ~= "table" then return nil end
    -- A trade good already counted by its depth (Valuation.DepthPrice, pick 4D): that is this rule's own
    -- price for it, with no chance taken off. What didn't clear the minimum there can't here.
    if r.depth then return nil end
    if ((r.scans or 1) < 2 and not r.tsmCap) or (r.ahUnit or 0) <= 0 or r.deposit == nil then return nil end
    if r.liquidity and r.liquidity.glut then return nil end
    local age = tonumber(price.age)
    if age == nil or age > Valuation.LONG_SHOT_AGE then return nil end
    local last = price.ah
    if price.exact == false then last = math.floor(last * (1 - Valuation.INEXACT_HAIRCUT)) end
    if last <= r.ahUnit then return nil end
    local n = item.count or 1
    local days = scannedDays(price) -- newest first: [1] is the spike's own day
    local near = Valuation.LONG_SHOT_NEAR
    -- 4. How much the last scan counts: the units listed against ours.
    local listed = tonumber(price.available)
    if not listed or listed <= 0 then listed = nil end
    local unit = last
    if listed then unit = math.floor(r.ahUnit * (last / r.ahUnit) ^ (listed / (listed + n)) + 0.5) end
    if unit <= r.ahUnit then return nil end
    -- 1. and 2. The chance it sells there: a guess from the spike's height, then the item's own history.
    local tsm = Valuation.TSM(price)
    -- The chance at the usual price: TSM's rate, else one in two; this account's own (r.own) when that is
    -- lower, never when it is higher (Codex review, 2026-12-03: 3 sold, 0 expired made a long shot of a
    -- spike the rule keeps; the history only ever lowers).
    local sells = (tsm and tsm.saleRate) or Valuation.LONG_SHOT_SELLS
    if r.own and r.own.chance < sells then sells = r.own.chance end
    sells = math.max(Valuation.LONG_SHOT_MIN_SELLS, sells)
    local guess = sells / math.sqrt(unit / r.ahUnit)
    local seen, of = 0, 0
    for i = 2, #days do
        of = of + 1
        if days[i].maxSeen >= unit * near then seen = seen + 1 end
    end
    -- TSM's market value: up at the price, the market moved and it is no leftover listing; under it, it
    -- says what LONG_SHOT_TSM_DAYS more days of history that never reached the price would say.
    local moved = tsm ~= nil and tsm.market ~= nil and tsm.market >= unit * near
    local against = (tsm and tsm.market and not moved) and Valuation.LONG_SHOT_TSM_DAYS or 0
    local chance = (seen + Valuation.LONG_SHOT_PRIOR * guess) / (of + against + Valuation.LONG_SHOT_PRIOR)
    if moved then chance = sells end
    -- 3. What it is expected to bring over the vendor.
    local sold = math.floor(unit * n * (1 - settings.cut)) - (r.vendor or 0)
    local postage = r.postage or 0
    local expected = math.floor(chance * (sold - r.deposit * (1 - sells) / sells)) - postage
    if expected < (r.threshold or 0) then return nil end
    return { unit = unit, last = last, chance = chance, expected = expected, gain = sold - postage,
        cost = r.deposit + postage, median = r.ahUnit, days = r.scans, seen = seen, of = of, listed = listed,
        atMedian = r.gain, sells = tsm and tsm.saleRate or nil, moved = moved or nil,
        tsmDays = against > 0 and against or nil }
end

-- A price spike on a material this character keeps (operator, 2026-12-10: "my druid is a skinner and a
-- leatherworker ... recently the price of light leather spiked on the AH and was selling for 20s a stack, i
-- would like mailworthy to pick up on that spike and recommend selling at those prices"; picks 2B and 3A on
-- media/route-override-prototype.html). A kept material never read the price at all. For one, the vendor
-- is the wrong yardstick: selling it means buying it back later, so the gain is counted against buying the
-- same units back at the usual price (the 3-day median, or TradeSkillMaster's market value when lower:
-- Valuation.UnitPrice). The bar (pick 3A): the last scan at least SPIKE_TIMES the usual price, and that
-- gain clears the usual minimum (Valuation.Threshold of the buy-back cost: 1s and 25%). Only on a scan
-- from today or yesterday (LONG_SHOT_AGE), never in a glut, after a failed price call or with nothing to
-- call usual (one scanned day alone). The numbers are judgement (docs/ALGORITHM-RESEARCH.md 16).
Valuation.SPIKE_TIMES = 2

--- Pure: a spike on `item` at `price`, or nil: { unit (the last scan's price), usual, times, sale (after
--- the cut), deposit, depositCounted, postage, back (buying the units back at `usual`), over (the gain
--- over buying back: what the bar reads), gain (over the vendor, as every other verdict counts it),
--- threshold, scans, tsmCap, own (Valuation.Own, when this account's own auctions lowered it), depth
--- (Valuation.DepthPrice's, when `unit` is the price counted by depth, not the last scan's) }.
--- Decides nothing itself: Routes.SellChoice offers it on a kept row, and
--- Bags' `decide` moves a profession's material on it (pick 2B).
function Valuation.Spike(item, price, settings)
    settings = settings or Valuation.DEFAULTS
    if type(item) ~= "table" or item.vendor == nil then return nil end
    if type(price) ~= "table" or price.failed or price.ah == nil then return nil end
    local age = tonumber(price.age)
    if age == nil or age > Valuation.LONG_SHOT_AGE then return nil end
    local n = item.count or 1
    if Valuation.Liquidity(price, n).glut then return nil end
    local usual, scans, _, _, tsmCap = Valuation.UnitPrice(price)
    if not usual or usual <= 0 or ((scans or 1) < 2 and not tsmCap) then return nil end
    -- A trade good with a count of units listed is counted by its depth here too (pick 4D: "feed the same
    -- price into 2B's bar"): 5 units left at 1s after a buyout are 30c against our 20, no spike. Without
    -- that count (or for a material that is no trade good) the last scan itself, as pick 3A was built.
    local last, depth = Valuation.DepthPrice(item, price, usual)
    if not depth then
        local known = item.classID == Valuation.TRADE_GOODS and Valuation.Listed(price) ~= nil
        if known then return nil end -- counted, and not above the usual price
        last = price.ah
        if price.exact == false then last = math.floor(last * (1 - Valuation.INEXACT_HAIRCUT)) end
    end
    if last < usual * Valuation.SPIKE_TIMES then return nil end
    local tsm = Valuation.TSM(price)
    local postage = (settings.postage or 0) * (item.stacks or 1)
    local deposit = Valuation.Deposit(item.vendor, n, settings.duration, item.stacks)
    local counted = math.floor(deposit * Valuation.DepositShare(tsm and tsm.saleRate or nil, false, settings) + 0.000001)
    local sale = math.floor(last * n * (1 - settings.cut))
    local back, vendor = usual * n, item.vendor * n
    local over, gain = sale - counted - postage - back, sale - counted - postage - vendor
    -- This account's own auctions of it (Valuation.Own; AGENTS "Safety": they go into every auction
    -- verdict, and only ever lower what an item is worth). One that keeps expiring sells at its own chance:
    -- the sale and the deposit are weighed by it, as in the verdict, against buying back here. Not when it
    -- sold at least as often as the starting guess (the verdict's guard). Codex review, 2026-12-10: a
    -- material with 30 expired auctions and none sold was still moved on a spike.
    local own = Valuation.Own(item, price)
    if own and own.chance < own.prior - Valuation.OWN_EPSILON then
        local ownCounted = math.floor(deposit * Valuation.DepositShare(own.chance, false, settings) + 0.000001)
        local ownOver = math.floor(own.chance * (sale - back) + 0.000001) - ownCounted - postage
        local ownGain = math.floor(own.chance * (sale - vendor) + 0.000001) - ownCounted - postage
        if ownOver < over then over, gain, counted = ownOver, math.min(gain, ownGain), ownCounted end
    else
        own = nil
    end
    local threshold = Valuation.Threshold(back, settings)
    if over < threshold then return nil end
    return { unit = last, usual = usual, times = last / usual, sale = sale, deposit = deposit, depositCounted = counted,
        postage = postage, back = back, over = over, gain = gain,
        threshold = threshold, scans = scans, tsmCap = tsmCap, own = own, depth = depth }
end

--- Pure: a spike in words: "1s each today, usually 22c"; counted by depth (Valuation.DepthPrice), with the
--- last scan and the units listed, as a long shot's line says it: "1s each today (40 listed: counted at
--- 60c), usually 22c".
function Valuation.SpikeText(spike)
    if spike.depth then
        return string.format("%s each today (%d listed: counted at %s), usually %s", Valuation.Money(spike.depth.last),
            spike.depth.listed, Valuation.Money(spike.unit), Valuation.Money(spike.usual))
    end
    return string.format("%s each today, usually %s", Valuation.Money(spike.unit), Valuation.Money(spike.usual))
end

--- Pure: what a verdict's lower price is called beside the last scan: "the 3-day median", or
--- "TradeSkillMaster's market value" when that is what lowered it.
function Valuation.UsualLabel(r)
    if type(r) == "table" and r.tsmCap then return "TradeSkillMaster's market value" end
    return string.format("the %d-day median", type(r) == "table" and (r.scans or 1) or 1)
end

--- Pure: a chance as the player reads it: "about 8%", never "0%" for a chance that passed.
function Valuation.ChanceText(chance)
    return string.format("about %d%%", math.max(1, math.floor((tonumber(chance) or 0) * 100 + 0.5)))
end

--- The minimum gain in force: the setting, grown with the server's age from RAID_DAY on
--- so the preview doesn't fill with 5s items the player no longer cares about.
function Valuation.MinGain(settings)
    local day = tonumber(settings.serverDay)
    local extraDays = math.max(0, (day or 0) - Valuation.RAID_DAY)
    local grown = settings.minGain + math.floor(settings.minGain * extraDays / Valuation.INFLATION_DAYS)
    return math.min(grown, settings.minGain * Valuation.INFLATION_CAP)
end

function Valuation.Threshold(vendorTotal, settings)
    return math.max(Valuation.MinGain(settings), math.ceil(vendorTotal * settings.minGainPct))
end

-- Verdict kinds (UX and architecture pass, 2026-11-15). A keep verdict's `kind` is what code reads;
-- its `reason` is only what the player reads, so rewording a reason never changes a decision. Before,
-- Routes.HARD_KEEPS, BankAlt.QUIET_KEEPS and about 30 comparisons matched the display text, and one of
-- them matched text nothing produced any more. spec/verdict_kinds_spec.lua keeps it that way: no code
-- compares a reason, and the critical path passes again with every reason reworded.
--   hard:       nothing overrides it: no binding, pick, pin or Return to sender (AGENTS.md Safety)
--   unmailable: the game can never mail it; the window doesn't list it
--   priceKeep:  kept for want of a price: a class binding never takes it (Routes.PriceKeep)
--   quiet:      the bag tooltip adds nothing (the game's own line, or the lock symbol's, says it)
-- `text` may hold one %s (the profession, the binding's materials).
Valuation.KINDS = {
    locked = { text = "locked", hard = true, quiet = true },
    vendorPin = { text = "vendor: you pinned it" },
    soulbound = { text = "soulbound", hard = true, unmailable = true, quiet = true },
    questItem = { text = "quest item", hard = true, unmailable = true, quiet = true },
    conjured = { text = ns.Conjured.REASON, hard = true, unmailable = true, quiet = true },
    questNeeds = { text = "a quest needs it", hard = true },
    inUse = { text = "in use", hard = true, quiet = true },
    tool = { text = "profession tool", hard = true },
    ammo = { text = ns.Ammo.REASON, hard = true },
    notLoaded = { text = "item info not loaded yet", hard = true, quiet = true },
    pinHere = { text = "bank here: you pinned it" },
    priceFailed = { text = "no price", priceKeep = true }, -- the price call failed (also `failed = true`)
    noPrice = { text = "no price", priceKeep = true },     -- unpriced gear while UNPRICED_GEAR is off
    junk = { text = "junk (no price data)", priceKeep = true },
    trash = { text = "vendor trash", priceKeep = true }, -- grey with a sell price, whatever its auction price
    uncommon = { text = "uncommon or better (no price data)", priceKeep = true }, -- no price source
    profession = { text = "your %s needs it" },
    best = { text = "the best %s" }, -- "... bandage you can use (First Aid 225)" (BestKeep.Text)
    spareBag = { text = "%s" }, -- "bigger than your 10-slot bag" (HandDown.KeepText)
    food = { text = "%s" }, -- "your Protection warrior eats it" / "you have your highest Fishing (225)" (Food.KeepText)
    deHere = { text = "disenchant it here: your Enchanting levels on it" },
    notWorth = { text = "not worth it" },
    heldFor = { text = "held for %s" }, -- stored here by another character of the account (Held.Keep)
    forMe = { text = "%s are for this character" }, -- a binding naming this character (Routes.Force)
    oneForMe = { text = "your binding keeps it on this character" }, -- the same, a binding for one item
    moved = { text = "you moved it to your bags" }, -- this visit, on the Leather board (Moves.lua)
}

--- Kind ids for code: `K.locked` is "locked"; a misspelt `K.lokced` errors at once instead of never matching.
Valuation.K = setmetatable({}, { __index = function(_, id)
    error("Valuation.K: no verdict kind " .. tostring(id), 2)
end })
for id in pairs(Valuation.KINDS) do rawset(Valuation.K, id, id) end

--- Pure: a verdict's flag (Valuation.KINDS: hard, unmailable, priceKeep, quiet); only keep verdicts have one.
function Valuation.Flag(r, flag)
    if type(r) ~= "table" or r.action ~= "keep" or r.kind == nil then return false end
    local kind = Valuation.KINDS[r.kind]
    return kind ~= nil and kind[flag] == true
end

--- Pure: a keep that nothing overrides (AGENTS.md Safety: binding, pick, pin, Return to sender).
function Valuation.HardKeep(r) return Valuation.Flag(r, "hard") end

--- Pure: is `r` a verdict of this kind (an id from Valuation.K)?
function Valuation.Is(r, kind) return type(r) == "table" and r.kind ~= nil and r.kind == kind end

--- A keep verdict of `kind` (Valuation.K), `arg` filling its text's %s.
function Valuation.Keep(kind, extra, arg)
    local def = Valuation.KINDS[kind]
    if not def then error("Valuation.Keep: no verdict kind " .. tostring(kind), 2) end
    local r = extra or {}
    r.action, r.kind = "keep", kind
    r.reason = def.text:find("%s", 1, true) and string.format(def.text, tostring(arg)) or def.text
    return r
end
local keep = Valuation.Keep
local K = Valuation.K
-- The texts some windows and specs show (display only: code reads `kind`).
Valuation.PIN_HERE_REASON = Valuation.KINDS.pinHere.text
Valuation.VENDOR_PIN_REASON = Valuation.KINDS.vendorPin.text
Valuation.DE_HERE_REASON = Valuation.KINDS.deHere.text

--- A mail verdict; an auction / common route may turn into "bank" (listRoute keeps the original).
local function mail(route, reason, r, item, settings)
    r.action, r.route, r.reason = "mail", route, reason
    if route == "ah" or route == "common" then
        local why = Valuation.BankReason(item, r, settings)
        if why then r.listRoute, r.route, r.reason = route, "bank", why end
    end
    return r
end

--- Pure: a verdict that keeps an item for this character's own crafting, which the bank holds as
--- well as the bags (operator, 2026-11-11: "if the recommendation is to keep in my bag because some
--- profession needs it, it should recommend Banking"). Not one to convert: that's crafted now.
function Valuation.BankForCraft(r)
    return type(r) == "table" and r.action == "keep" and r.neededBy ~= nil and not r.convert and not r.deHere
        and not r.ownSkill -- a rogue's lockbox, a mage's scroll: picked or read from the bags, not banked
end

--- Pure: the tag for a valued item (`item.result`, Valuation.Evaluate's verdict after Bags.Evaluate's
--- bindings, picks and returns): "ah" / "de" when the auction house or disenchanting beats the vendor by
--- the minimum gain, "b" when it should be banked for a later phase instead of listed, "craft" when this
--- character's own profession needs it (bank it until then), "here" for a bank-here pin, "friend" /
--- "return" for what the mailbox sends to a binding or back to its sender, "v" when the vendor wins,
--- nil when there's nothing to say (locked, soulbound, tool, no price...). `banksHere`: this character
--- banks what goes "to the bank" itself (Config.BanksHere: it is the bank alt, or has none).
--- Was BankAlt.Verdict (A3: Bags.ApplySendSwitches read it a layer up).
function Valuation.Verdict(item, banksHere)
    local r = item.result
    if not r then return nil end
    if r.pinned and Valuation.Is(r, K.pinHere) then return "here" end
    if Valuation.Is(r, K.heldFor) then return "here" end -- stored here for another character (Held.lua)
    if r.vendorPin then return "v" end -- a vendor pin (Pins.lua): V whatever the market says
    -- A pin valued for the bank alt where pins bank here (banksHere) is a bank-here pin.
    if r.pinned and r.action == "mail" and r.route == "bank" and banksHere then return "here" end
    if Valuation.BankForCraft(r) then return "craft" end
    -- An enchanter's cheap green or blue piece, soulbound or not: disenchant it here (Valuation.DisenchantsHere).
    if r.deHere and r.action == "keep" then return "de" end
    -- Soulbound, with a vendor price: V (the vendor window lists it under its own heading, Vendor.lua).
    if Valuation.Is(r, K.soulbound) and (r.vendor or 0) > 0 then return "v" end
    if r.action == "mail" then
        -- Where the mailbox sends it, as the window does (operator, 2026-11-13: tags that ignored
        -- bindings and Return to sender disagreed with the window).
        if r.route == "return" or r.route == "payback" then return "return" end -- back to who mailed it
        if r.to then return "friend" end
        if r.route == "bank" then return "b" end
        return (r.route == "ah" or r.route == "de") and r.route or nil
    end
    if Valuation.Is(r, K.notWorth) and (r.vendor or 0) > 0 then return "v" end
    -- Grey junk a vendor buys, with an auction price (vendor trash) or without.
    local unpriced = Valuation.Is(r, K.noPrice) or Valuation.Is(r, K.priceFailed) or Valuation.Is(r, K.junk)
        or Valuation.Is(r, K.trash)
    if item.quality == 0 and unpriced and (item.vendor or 0) > 0 then return "v" end
    return nil
end

local evaluate

-- item.pin: where this character banks the item's pin (Pins.Effective; Pins.lua loads before this
-- file, kept apart so this stays pure): on the bank alt (BA) or here (BH).
Valuation.PIN_BANK = "bank"
Valuation.PIN_HERE = "here"
Valuation.PIN_VENDOR = "vendor"
Valuation.PIN_SELL = "sell"

--- Pure: the crafting profession of this character that uses the item and keeps it (the keep
--- below), or nil; with the rest of Valuation.NeededBy's returns, then that profession's switch
--- ("here" / "alt": Valuation.ProfessionMode). The professions kept here first: with two that use it,
--- it stays while the one kept here does. One that is off never keeps it.
local function professionKeep(item, settings)
    local past
    for _, mode in ipairs({ "here", "alt" }) do
        local list = Valuation.ProfessionsOn(settings, mode)
        if #list > 0 then
            local profession, outgrown, untilSkill, convert, window, skillNow = Valuation.NeededBy(item, list,
                settings.tiers, settings.priceOf)
            -- "Sell what I gather": what a gathering profession brought in is valued like anything else.
            if profession and settings.sellGathered and Valuation.GatheredBy(item, settings.professions) then profession = nil end
            if profession then return profession, outgrown, untilSkill, convert, window, skillNow, mode end
            past = past or outgrown
        end
    end
    return nil, past
end
Valuation.ProfessionKeep = professionKeep

--- Pure: the profession that keeps the item on this character (its switch on Here), or nil.
local function keptHere(item, settings)
    local profession, _, _, _, _, _, mode = professionKeep(item, settings)
    return mode == "here" and profession or nil
end

--- Pure: what of this character's class keeps the item, by name, or nil: its class skill (`item.ownSkill`:
--- a rogue's lockbox, a mage's scroll) while that skill's switch isn't off (`item.ownSkillKey`, ClassSkills'
--- id; without one, the old setting); else the spell one of its class's reagents is for (`item.ownReagent`,
--- ClassSkills.REAGENTS: a shaman's Fish Oil, "Water Walking"; operator, 2026-12-02, pick 5A).
local function ownSkillKept(item, settings)
    if item.ownSkill ~= nil and Valuation.ProfessionMode(settings, item.ownSkillKey) ~= "off" then
        return item.ownSkill
    end
    return item.ownReagent
end

--- item: { link, itemID, count, stacks, quality, classID, vendor (copper per unit; nil = not
---   loaded yet), bound, quest, conjured (Conjured.Is), ownSkill / classSkill (this character's class
---   skill that levels on it: ClassSkills), best ({ kind, text }: the best bandage or potion this character
---   can use, BestKeep.InBags), handDown ({ keep, beats, where } or { to, ... }: a spare bag's place,
---   HandDown.Plan), auctions ({ sold, expired }: this account's own finished
---   auctions of it, Auctions.For), questFor (the title of an active quest
---   that needs it), inUse (locked by the game), locked (Mailworthy lock), pin ("bank" / "here" / "vendor": Pins.Effective) }
--- price: nil when there's no price source at all (no Auctionator); else
---   { ah = copper per unit or nil, age = days or nil, de = copper per item or nil }
---   history = Prices.History rows (optional), exact = true / false / nil }
--- Returns { action = "mail" | "keep", route = "ah" | "de" | "common" | "bank" | "noprice" (mail only;
---   Bags.ApplySendSwitches may add "vendor";
---   bank = mail it and hold it, listRoute = the route it would have had; noprice = no auction price
---   yet, the bank alt holds it), reason, failed (a "no price" keep: the price call failed),
---   vendor, deposit, depositCounted, postage, ahUnit (the smoothed unit price), median / medianDays
---   (the higher median the last scan beat, if it did), scans (days
---   behind it), liquidity (Valuation.Liquidity), ahNet, deNet, gain, threshold,
---   longShot (Valuation.LongShot: route "ah" with no gain of its own), tsmCap ({ market, was }: TSM's
---   market value lowered the unit price), saleRate (TSM's, when the deposit was counted by it), own
---   (Valuation.Own, when this account's own auctions of it counted: plus usual = the rule's figures without
---   them, used = ahNet and depositCounted are the history's (not when it would value the item higher: it
---   only ever lowers), turned = it took the item off the auction house, spared = it would have, but the
---   item sold too often for that) } (copper, totals).
function Valuation.Evaluate(item, price, settings)
    settings = settings or Valuation.DEFAULTS
    if item.locked then return keep(K.locked) end
    -- A vendor pin (Pins.lua): it stays for the vendor and shows V, soulbound or not (an outgrown quest
    -- reward: before the soulbound keep, so it gets the tag; a vendor buys what can't be mailed). It
    -- only ever keeps an item; a quest's item, a conjured item, an item in use, a profession tool and
    -- the ranged weapon's ammo keep their own reason, and without a vendor price there is nothing to vendor.
    if item.pin == Valuation.PIN_VENDOR and not item.quest and not item.questFor and not item.inUse
        and not Valuation.IsConjured(item) and not Valuation.IsTool(item) and not Valuation.IsAmmo(item)
        and (item.vendor or 0) > 0 then
        return keep(K.vendorPin, { vendor = item.vendor * (item.count or 1), pinned = true,
            vendorPin = true, bound = item.bound or nil })
    end
    -- Soulbound: never mailed. What a vendor buys carries its value, so the bag shows V (operator,
    -- 2026-11-14: "Soulbound items weren't being tagged as vendor"); the vendor window lists one under
    -- its own heading (Vendor.lua, 2026-12-10). Never for a quest's item, one in use, a conjured one or a tool.
    -- On an enchanter, a cheap green or blue piece is tagged DE instead: disenchant it here.
    -- `onlyBound`: nothing else holds it, so the player may still put it on the vendor's, the bank's or the bags' shelf
    -- (Moves.OnlyBound).
    if item.bound then
        local onlyBound = not item.quest and not item.questFor and not item.inUse and not Valuation.IsConjured(item)
            and not Valuation.IsTool(item) and not Valuation.IsAmmo(item)
        local sellable = onlyBound and (item.vendor or 0) > 0
        return keep(K.soulbound, { onlyBound = onlyBound or nil,
            vendor = sellable and item.vendor * (item.count or 1) or nil,
            deHere = sellable and Valuation.DisenchantsHere(item, nil, settings) or nil })
    end
    if item.quest then return keep(K.questItem) end
    -- Conjured (a Healthstone, operator 2026-11-10): gone 15 minutes after logout, never mailed.
    if Valuation.IsConjured(item) then return keep(K.conjured) end
    -- An item an active quest's objective names (Quests.lua), quest item or not: never sold.
    if item.questFor then return keep(K.questNeeds, { quest = item.questFor }) end
    if item.inUse then return keep(K.inUse) end
    if Valuation.IsTool(item) then return keep(K.tool) end
    -- The ammo the equipped bow, crossbow or gun fires (operator, 2026-11-14): a hunter's arrows were
    -- listed for the bank alt. The other type is valued like any item.
    if Valuation.IsAmmo(item) then return keep(K.ammo) end
    -- A bank pin (Pins.lua): the player asked for this item to always go to the bank alt and be
    -- banked there, whatever the market or a profession of this character says. Past every hard
    -- keep above, so a pin never mails what the rule wouldn't touch. It overrides the no-price-source
    -- rule and the grey junk rule (operator, 2026-11-13: "Pins override them"), not the item data
    -- hard keep or a failed price call.
    -- A bank-here pin (BH: this character's setting, no bank alt, or the bank alt itself): it stays
    -- to go in this character's own bank. Not a hard keep: Return to sender still wins (operator,
    -- 2026-11-13), as over a BA pin.
    -- Item data first, for either pin: an item whose data hasn't loaded is a hard keep, so not even
    -- Return to sender takes it (Codex review, 2026-11-13).
    if (item.pin == Valuation.PIN_HERE or item.pin == Valuation.PIN_BANK) and item.vendor == nil then
        return keep(K.notLoaded)
    end
    if item.pin == Valuation.PIN_HERE then
        return keep(K.pinHere, { pinned = true, vendor = (item.vendor or 0) * (item.count or 1) })
    end
    if item.pin == Valuation.PIN_BANK then
        if type(price) == "table" and price.failed then
            return keep(K.priceFailed, { vendor = item.vendor * (item.count or 1), failed = true })
        end
        -- The pin beats "keep my professions' materials" (operator, 2026-11-13: "a bank pin is a hard
        -- decision by the user and needs to be honored"); pinConflict names the profession, so the
        -- window and the tooltip say so (and PinWarning offers a way out).
        return { action = "mail", route = "bank", listRoute = "common", reason = "bank: you pinned it", pinned = true,
            -- With "on my bank alt" the materials go there anyway: no conflict to report.
            pinConflict = keptHere(item, settings) or ownSkillKept(item, settings) or nil,
            vendor = (item.vendor or 0) * (item.count or 1), postage = (settings.postage or 0) * (item.stacks or 1) }
    end
    -- An auction pin (Pins.SELL; the Leather board's Always on "to be sold"; operator, 2026-12-24): to the bank alt to
    -- be sold whatever a profession here says, with a price source; without one there is nothing to sell it by, and
    -- it follows the normal rule. Under a bank pin's limits.
    if item.pin == Valuation.PIN_SELL and type(price) == "table" then
        if item.vendor == nil then return keep(K.notLoaded) end
        if price.failed then return keep(K.priceFailed, { vendor = item.vendor * (item.count or 1), failed = true }) end
        local r = ns.Routes.ToAuction(item, settings, price)
        r.sellPin, r.reason = true, "auction house: you pinned it"
        return r
    end
    local profession, _, untilSkill, convert, window, skillNow, mode = professionKeep(item, settings)
    if profession then
        local neededID = Valuation.ProfessionID(profession)
        -- "On my bank alt" (shindo107's feat/craft-mats-to-alt): mailed there and banked (BA), not kept
        -- here. Never one to convert (that is crafted now, here), never before the item's data or with a
        -- failed price call, and without a price source only what the rule mails then: white items and
        -- staples.
        if mode == "alt" and not convert and item.vendor ~= nil
            and not (type(price) == "table" and price.failed)
            and (price ~= nil or item.quality == 1 or ((item.quality or 0) >= 1 and Valuation.IsStaple(item))) then
            return { action = "mail", route = "bank", listRoute = "common", craftBank = true,
                reason = "bank: your " .. profession .. " needs it", untilSkill = untilSkill, skillNow = skillNow,
                window = window, neededBy = profession, neededID = neededID, vendor = item.vendor * (item.count or 1),
                postage = (settings.postage or 0) * (item.stacks or 1) }
        end
        return keep(K.profession, { untilSkill = untilSkill, skillNow = skillNow, convert = convert,
            window = window, neededBy = profession, neededID = neededID }, profession)
    end
    -- This character's class has a skill of its own that levels on the item (item.ownSkill, set by
    -- Bags from ClassSkills.lua: a rogue's locked lockbox "Lockpicking", a mage's scroll
    -- "Comprehension"), or its spells use it up (item.ownReagent: a shaman's Fish Oil, "Water Walking";
    -- operator, 2026-12-02, pick 5A): it stays like a profession's material (operator, 2026-11-20: "Yes, they
    -- stay"), in the bags even with "on my bank alt" (it is picked or read here). Me first: no binding
    -- takes it (Routes.Divert), the row's pick and a bank pin still do.
    local own = ownSkillKept(item, settings)
    if own then
        -- Item data first: an item whose data hasn't loaded is a hard keep, so no pick and no Return to
        -- sender takes it from this keep (Codex review, 2026-11-20).
        if item.vendor == nil then return keep(K.notLoaded) end
        return keep(K.profession, { neededBy = own, ownSkill = true }, own)
    end
    -- The best bandage, healing potion or mana potion in the bags that this character can use (item.best,
    -- set by Bags from BestKeep.lua; operator, 2026-12-06: "keep the highest level bandage in the
    -- inventory, but V the rest", "the same logic should apply for health and mana potions"): it stays,
    -- every stack of it, in the bags (no tag: it is used from there). Me first: no binding takes it, a
    -- Healing potions or Mana potions binding neither (Routes.Divert; pick "Me first"); the row's pick and
    -- a bank pin still do, and Return to sender. Past every hard keep and pin above, and past a
    -- profession that uses it as a material (a Minor Healing Potion in an alchemist's bags).
    if item.best then
        -- Item data first, as for a class skill's item: no pick takes one whose data hasn't loaded.
        if item.vendor == nil then return keep(K.notLoaded) end
        return keep(K.best, { best = item.best.kind }, item.best.text)
    end
    -- A spare bag this character could put on (item.handDown, set by Bags from HandDown.lua; operator,
    -- 2026-12-06, pick "It stays"): bigger than a bag it carries or has in its bank, one spare per slot it beats.
    -- It stays in the bags, with no tag (it is put on from there), before any binding (Routes.Divert);
    -- the row's switch, a pin and Return to sender still move it. Past every hard keep and pin above. A
    -- bag whose size the client hasn't loaded is item data not loaded: a hard keep until it is.
    if type(item.handDown) == "table" and item.handDown.keep then
        if item.vendor == nil or item.handDown.keep == ns.HandDown.UNKNOWN then return keep(K.notLoaded) end
        return keep(K.spareBag, { spareBag = item.handDown.keep }, ns.HandDown.KeepText(item.handDown))
    end
    -- A buffed food this character is the best one of its account for (item.food, set by Bags from
    -- Food.lua; operator, 2026-12-09: "I want each category of food to be routed to the optimal alt", and
    -- that is this one): it stays in the bags, with no tag (it is eaten from there), before any binding
    -- (Routes.Divert); the row's switch, a pin and Return to sender still move it. Past every hard keep and
    -- pin above, and past a profession that uses it.
    if type(item.food) == "table" and item.food.keep then
        if item.vendor == nil then return keep(K.notLoaded) end
        return keep(K.food, { food = item.food.kind }, ns.Food.KeepText(item.food))
    end
    local r = evaluate(item, price, settings)
    -- Level my professions (operator, 2026-11-14: "when i see something with low sale price like that and
    -- its green i would immediately want to mail it to my DE to level their profession"): on a character
    -- with Enchanting, a green or blue piece that only a vendor would buy, or that has no auction price, and
    -- is worth less than the cap (the higher of its auction and vendor price) stays to be disenchanted here
    -- (tag DE). What the auction house or a disenchant sale pays more for still goes (profit first).
    -- A long shot is still a piece the median says only a vendor would buy: me first, it stays to be
    -- disenchanted here too (Codex review, 2026-11-30: it went to the auction house past this keep, and
    -- from there an Enchanting binding could take it).
    if (Valuation.Is(r, K.notWorth) or (r.action == "mail" and r.route == Valuation.NO_PRICE)
            or (r.action == "mail" and r.longShot ~= nil)
            or Valuation.Is(r, K.noPrice) or Valuation.Is(r, K.uncommon))
        and Valuation.DisenchantsHere(item, price, settings) then
        -- `was`: the verdict it replaces, so the price rules still read it (Routes.PriceKeep: a class
        -- binding never takes an unpriced green, picked or not; Codex review, 2026-11-14).
        return keep(K.deHere, { vendor = r.vendor, ahUnit = r.ahUnit, gain = r.gain or (r.longShot and r.longShot.atMedian),
            deHere = true,
            neededBy = "Enchanting", was = { action = r.action, route = r.route, reason = r.reason, kind = r.kind } })
    end
    local kept = Valuation.ProfessionsOn(settings)
    if #kept > 0 and not Valuation.Is(r, K.notLoaded) then
        local _, outgrown = Valuation.NeededBy(item, kept, settings.tiers, settings.priceOf)
        r.outgrown = outgrown -- "your First Aid (80) is past it", in the workings
    end
    return r
end

Valuation.ENCHANTING = 333
-- A new binding's price cap, copper per unit (Routes.DEFAULT_CAP reads it), and an enchanter's
-- disenchant-here cap without a binding of their own: 10s (operator, 2026-11-11: "i think 10s is a good
-- default option to start"; it was 5g, 2026-10-26). Here, not in Routes: Valuation reads it (A3).
Valuation.DEFAULT_CAP = 1000

--- Pure: this character has Enchanting ("Keep my professions' materials" on) and `item` is a green or
--- blue weapon or armor piece worth less than `settings.deHereCap` (copper per unit; default the
--- bindings' 10s, Valuation.DEFAULT_CAP), its worth the higher of its current auction and vendor price.
function Valuation.DisenchantsHere(item, price, settings)
    settings = settings or Valuation.DEFAULTS
    if Valuation.ProfessionMode(settings, Valuation.ENCHANTING) == "off" then return false end
    if not ((item.quality == 2 or item.quality == 3) and Valuation.CanDisenchant(item)) then return false end
    local enchanter = false
    for _, p in ipairs(type(settings.professions) == "table" and settings.professions or {}) do
        if tonumber(type(p) == "table" and p.skillLine or p) == Valuation.ENCHANTING then enchanter = true end
    end
    if not enchanter then return false end
    local worth = tonumber(item.vendor) or 0
    if type(price) == "table" and price.ah ~= nil and (price.age == nil or price.age <= settings.maxAgeDays) then
        worth = math.max(worth, Valuation.UnitPrice(price) or 0)
    end
    return worth < (tonumber(settings.deHereCap) or Valuation.DEFAULT_CAP)
end

--- Pure: is `item` what the merchant's Sell All Junk button sells: grey (quality Poor) with a sell
--- price? (item.vendor nil = not loaded yet: not known to be.)
function Valuation.IsVendorTrash(item)
    return type(item) == "table" and item.quality == 0 and (tonumber(item.vendor) or 0) > 0
end

-- Evaluate past the hard keeps and the profession keep: price against vendor.
evaluate = function(item, price, settings)
    if item.vendor == nil then return keep(K.notLoaded) end

    local n = item.count or 1
    local vendor = item.vendor * n
    local postage = settings.postage * (item.stacks or 1)

    if price == nil then
        -- No price source: mail plain white (common) items, keep the rest (operator, 2026-10-13),
        -- except the staple trade goods, whatever their quality (operator, 2026-11-08).
        if item.quality == 1 then
            return mail("common", "common item (no price data)", { vendor = vendor, postage = postage }, item, settings)
        end
        if (item.quality or 0) >= 1 and Valuation.IsStaple(item) then
            return mail("common", "staple trade good (no price data)", { vendor = vendor, postage = postage }, item, settings)
        end
        return keep(item.quality == 0 and K.junk or K.uncommon, { vendor = vendor })
    end

    -- The auction price call failed: nothing is mailed on it, not even for a disenchant value
    -- (AGENTS safety: never when the price call failed; Codex review, 2026-11-08).
    if price.failed then return keep(K.priceFailed, { vendor = vendor, failed = true }) end
    local r = { vendor = vendor, postage = postage }
    local stale = price.ah ~= nil and price.age ~= nil and price.age > settings.maxAgeDays
    if price.ah ~= nil and not stale then
        r.liquidity = Valuation.Liquidity(price, n)
        -- TradeSkillMaster's numbers, when it has them (Valuation.TSM): its market value caps the price
        -- like the median does (Valuation.UnitPrice), and its sale rate says how much of the deposit to count.
        r.ahUnit, r.scans, r.median, r.medianDays, r.tsmCap, r.depth = Valuation.UnitPrice(price,
            r.liquidity.glut and "minSeen" or nil, item)
        local tsm = Valuation.TSM(price)
        r.saleRate = tsm and tsm.saleRate or nil
        r.deposit = Valuation.Deposit(item.vendor, n, settings.duration, item.stacks)
        -- (a hair over, so 1s 20c at one in ten is 12c, not the 11c that 0.1 as a float makes it)
        r.depositCounted = math.floor(r.deposit * Valuation.DepositShare(r.saleRate, r.liquidity.glut, settings) + 0.000001)
        local sale = math.floor(r.ahUnit * n * (1 - settings.cut))
        r.ahNet = sale - r.depositCounted - postage
        -- This account's own auctions of it (Valuation.Own): the chance weighs the sale as well as the
        -- deposit, gain = chance x (sale - vendor) - (1 - chance) x deposit - postage, so ahNet is what it is
        -- expected to bring: the sale when it sells, the vendor's price when it comes back. `usual` keeps
        -- the rule's own figures (see the guard below).
        local own = Valuation.Own(item, price)
        if own then
            own.usual = { ahNet = r.ahNet, depositCounted = r.depositCounted, saleRate = r.saleRate }
            local counted = math.floor(r.deposit * Valuation.DepositShare(own.chance, r.liquidity.glut, settings) + 0.000001)
            local net = vendor + math.floor(own.chance * (sale - vendor) + 0.000001) - counted - postage
            -- Never above the rule's own figure (Codex review, 2026-12-03: a record of 20 sold, 0 expired
            -- counted so little of the deposit that an item the rule keeps, +75c, was mailed at +1s 32c).
            -- The history only ever lowers what an item is worth: a good record leaves it as it was.
            r.own = own
            if net < r.ahNet then
                own.used, r.saleRate, r.depositCounted, r.ahNet = true, nil, counted, net
            end
        end
    end
    if settings.disenchant and price.de ~= nil and Valuation.CanDisenchant(item) then
        r.deNet = math.floor(price.de * n) - postage
    end
    if r.ahNet == nil and r.deNet == nil then
        return Valuation.Unpriced(item, price, vendor, postage, settings, stale and price.age or nil)
    end
    -- Vendor trash (operator, 2026-11-20: "there is a build in button on the vendor to 'sell trash' ...
    -- Those items shouldnt be suggested to AH even if the price is favorable. those dont sell"): what
    -- the merchant's Sell All Junk button sells, a grey item with a sell price (Blizzard's
    -- ContainerFrameItemButtonMixin:UpdateJunkItem: quality Poor and not noValue), stays for the
    -- vendor whatever the auction house lists it for. Without a current price it is junk already
    -- (Valuation.Unpriced, above); a grey no vendor buys isn't that button's junk, and is priced
    -- like anything else below.
    if Valuation.IsVendorTrash(item) then return keep(K.trash, { vendor = vendor }) end

    local function pick(ahNet)
        local best, route = ahNet, "ah"
        if r.deNet ~= nil and (best == nil or r.deNet > best) then best, route = r.deNet, "de" end
        return best - vendor, route
    end
    local route
    r.gain, route = pick(r.ahNet)
    r.threshold = Valuation.Threshold(vendor, settings)
    -- Its own auctions took it under the minimum gain, where the rule without them would mail it. That
    -- stands only for an item that sold less often than the starting guess (one in two, or TSM's rate):
    -- the history is evidence against it, `turned`. One that sold at least that often keeps the rule's own
    -- verdict and figures, `spared`: the formula values even a spotless record under the plain rule near
    -- the line, and "not worth it: 3 of your 3 auctions sold" would be wrong (a guard added while building;
    -- operator, 2026-12-03: "Keep the guard"; docs/ALGORITHM-RESEARCH.md 9).
    if r.own and r.gain < r.threshold then
        local usual = r.own.usual
        local usualGain, usualRoute = pick(usual.ahNet)
        if usualGain >= r.threshold then
            -- (a hair under: a record that is exactly the guess, 1 sold in 5 at TSM's one in five, comes
            -- out 0.19999999999999998; Codex review, 2026-12-03)
            if r.own.chance >= r.own.prior - Valuation.OWN_EPSILON then
                r.ahNet, r.depositCounted, r.saleRate = usual.ahNet, usual.depositCounted, usual.saleRate
                r.gain, route, r.own.spared, r.own.used = usualGain, usualRoute, true, nil
            else
                r.own.turned = true
            end
        end
    end
    if r.gain >= r.threshold then
        return mail(route, route == "ah" and "auction house" or "disenchant", r, item, settings)
    end
    -- Disenchanting alone doesn't pay, and the auction house has no (current) price: it may still
    -- sell there, so it goes like any unpriced item.
    if price.ah == nil or stale then
        return Valuation.Unpriced(item, price, vendor, postage, settings, stale and price.age or nil)
    end
    -- Not worth it at the median, but the last scan is above it and likely enough to hold: a long shot.
    -- Listed now, not banked for a later phase (no BankReason: the spike is today's), and with no gain
    -- of its own: the totals count only what the rule stands behind, the row says "up to".
    local shot = Valuation.LongShot(item, price, r, settings)
    if shot then
        r.action, r.route, r.reason = "mail", "ah", "auction house: a long shot"
        r.longShot, r.gain = shot, nil
        return r
    end
    local kept = keep(K.notWorth, r)
    -- What turned it, on the row and in the tooltip (operator, 2026-12-03: "not worth it: 0 of your 3
    -- auctions sold"). Display only: code reads the kind and `own.turned`.
    if r.own and r.own.turned then kept.reason = kept.reason .. ": " .. ns.Auctions.OfText(r.own.sold, r.own.expired) end
    return kept
end

--- Pure: the verdict for an item the price source has no auction price for, or only one older
--- than the age limit (`staleDays`: its age; operator, 2026-11-08: "Stale prices go too"): a
--- failed price call keeps it (never "no price yet"), grey junk stays for the vendor, a staple
--- trade good is mailed as a common item (Bank on top, BankReason), anything else goes to the bank
--- alt to wait for a price (route NO_PRICE). Unpriced gear only while UNPRICED_GEAR is on.
function Valuation.Unpriced(item, price, vendor, postage, settings, staleDays)
    if type(price) == "table" and price.failed then return keep(K.priceFailed, { vendor = vendor, failed = true }) end
    if (item.quality or 0) == 0 then return keep(K.junk, { vendor = vendor }) end
    local old = staleDays and string.format("auction price too old (%d days)", staleDays) or nil
    if Valuation.IsStaple(item) then
        return mail("common", staleDays and string.format("staple trade good (price %d days old)", staleDays)
            or "staple trade good (no price yet)", { vendor = vendor, postage = postage }, item, settings)
    end
    if not Valuation.UNPRICED_GEAR and Valuation.CanDisenchant(item) then return keep(K.noPrice, { vendor = vendor }) end
    return mail(Valuation.NO_PRICE, old or "no auction price yet", { vendor = vendor, postage = postage }, item, settings)
end

--- "1g 2s 3c", "-45c", "0c".
function Valuation.Money(copper)
    copper = math.floor((copper or 0) + 0.5)
    local sign = copper < 0 and "-" or ""
    copper = math.abs(copper)
    local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
    local parts = {}
    if g > 0 then parts[#parts + 1] = g .. "g" end
    if s > 0 then parts[#parts + 1] = s .. "s" end
    if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "c" end
    return sign .. table.concat(parts, " ")
end
