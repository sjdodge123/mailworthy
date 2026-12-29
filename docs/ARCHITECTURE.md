# Mailworthy architecture

A navigational index of the addon's code: what each module is for, how data moves through
it, and where to look before changing something. It names functions and files and does not
copy the code. Line numbers are left out on purpose: search for the function name.

- **Why** things are the way they are (decisions, pitfalls, state, what's left):
  [HANDOFF.md](HANDOFF.md). Its section 3 is the long per-module history; this file is the
  short map.
- **Design** (player flow, decision rule, bindings, guild template, tiers, ledger):
  [PLAN.md](PLAN.md).
- **Blizzard source findings and taint rules**: [FOREVER-UI-NOTES.md](FOREVER-UI-NOTES.md).
- **Rules** (Safety, controller, critical path, working rules): [AGENTS.md](../AGENTS.md).

Keep this file current: `AGENTS.md` ("Working rules") says when a PR has to update it.

## 1. Shape of the addon

- One addon folder, `Mailworthy/`. Every file starts with `local _, ns = ...` and puts its
  module on the shared namespace as `ns.<Module>` (`ns.Bags`, `ns.Routes`, ...). Window
  modules often alias their table as a local `UI`.
- **Events**: modules never register events themselves (one exception: `Blocked.lua`). They
  call `ns.On(event, fn)` (Core), which registers the event on one frame (`ns.eventFrame`)
  and runs every handler under `pcall`; errors go to the log.
- **Module-to-module listeners** (not game events): `Locks.OnChanged`, `Pins.OnChanged`,
  `Mailer.OnChanged`, `Mailer.OnSent`, `Ledger.OnChanged`, `Comms.OnMarksChanged`,
  `Version.OnChanged`, each a `ns.Util.Signal` (a listener's error is logged, never dropped);
  and Border's draw pipeline, `Border.AddDecorator` / `Border.AddRefresher`.
- **Shared helpers** (`Util.lua`, loaded after `Log`): `ns.Util.Call` (a guarded call returning every
  result; files take it as a local `call`), `ns.Util.Signal(area)`, and the small helpers in section 3.
- **Key bindings**: `Mailworthy/Bindings.xml` (the client loads it without a `.toc` line; the package
  layout check allows it) calls the global `MailworthyBinding`, which only opens Mailworthy's windows.
- **Frames** are all created at `PLAYER_LOGIN` (or `ADDON_LOADED`), on `UIParent` and then
  `SetParent`, never while a gamepad panel is open (AGENTS.md "Never write into Blizzard's
  controller UI").
- **Kill switches**: every piece that touches Blizzard UI checks `ns.Features.On(name)`
  (section 8), toggled with `/mw feature <name> on|off` + `/reload`.
- **Pure functions** (no WoW API calls, tested directly) hold most of the rules:
  `Valuation`, `Tiers`, `Disenchant`, and the pure helpers in `Routes`, `Returns`, `Ledger`,
  `Mailer.Plan`, `MailWindow`'s `*Text` functions.
- **Tests**: `spec/*_spec.lua`, busted on LuaJIT, against the WoW stub
  `spec/support/wow_stub.lua`; `spec/support/load_addon.lua` loads every file the `.toc` lists, in order.

## 2. Load order

From `Mailworthy/Mailworthy.toc` (`## Interface: 16001`; `SavedVariables: MailworthyDB`,
`SavedVariablesPerCharacter: MailworthyCharDB`; optional deps: Auctionator,
TradeSkillMaster, DisenchantValue, Disenchantry, Baganator, Bagnon, ArkInventory,
BetterBags, ControllerForever). Files load top to bottom; a module may call another one at run time whatever
the order, but anything run at file load (constants built from other modules,
`Border.AddDecorator`) needs the earlier file.

| # | Layer | Files |
|---|---|---|
| 1 | Foundation | `Core`, `Log`, `Util`, `Blocked`, `Characters`, `Gamepad`, `Locks`, `Palette`, `Pins`, `Border` |
| 2 | Pricing and rules | `Prices`, `Auctions`, `Disenchant`, `Tiers`, `TierData` (fills `ns.Tiers`), `TierCheck`, `Quests`, `Conjured`, `Recipes`, `Ammo`, `Valuation`, `Config`, `BankWhere`, `Classes`, `ClassSkills`, `Potions`, `BestKeep` |
| 3 | Bindings and peers | `Food` (before `Routes`: its binding kinds), `Routes`, `HandDown`, `Comms`, `Guild`, `Stale`, `Version` |
| 4 | Scan, send, records | `Bags`, `FirstMail`, `Mailer`, `Ledger`, `LedgerWire`, `LedgerHooks`, `LedgerExport`, `Contributions`, `Returns`, `Held`, `Paybacks`, `Moves`, `Habits`, `Trip`, `Suggest` |
| 5 | Windows and input | `Widgets`, `MailButton`, `Nav`, `PadKey`, `SettingsUI`, `RoutesUI`, `SetupUI`, `SuggestUI`, `LedgerUI`, `LocksUI`, `PinsUI`, `PinWarning`, `MinimapButton`, `FlipLine`, `MailWindow` (+ `MailTooltip`, `MailRows`, `MailFlip`, `MailRecipients`, `MailBanners`, `MailSuggestions`, `MailIdeas`, `MailBindings`, `MailTotals`, `MailSend`, `MailTabs`), `BoardModel`, `Board`, `BoardCarry`, `BoardNotes`, `BoardSelect`, `BoardAlways`, `BoardPop`, `BoardOpen`, `BoardFly`, `BoardDocks`, `BoardStored` (the Leather board), `BankAlt`, `Vendor`, `BankDock` |
| 6 | Integrations, report | `BagAddons`, `AuctionatorTags`, `Report` |

## 3. Module map

One row per file, in load order. "API" lists the entry points other modules use, not every
function. Specs: the module's own spec first; `critical_path` = `spec/critical_path_spec.lua`.

| File | Purpose | Main API | Specs |
|---|---|---|---|
| `Core.lua` | Namespace, SavedVariables init, event dispatch, feature switches, `/mw`, key bindings (`Bindings.xml`: Options > Keybindings > AddOns, "Mailworthy: settings" / "Mailworthy: bug report") | `ns.On`, `ns.Fire`, `ns.AfterEvent` (run once every handler of the event being dispatched has run), `ns.Init`, `ns.Print`, `ns.Features.On/Describe/Names/DEFAULTS` (`Names`: every switch, sorted: /mw help lists them from it), `ns.HandleSlash`, global `MailworthyBinding(which)`, `ns.BINDINGS` | core, bindings |
| `Log.lua` | Account-wide dated diagnostics log (300 lines); **`Log.Caught`**: the one call for an error Mailworthy caught (a handler's, a listener's, a hook's, a tooltip line's: `ns.Fire`, `Util.Signal` and every `pcall` that logs), which logs it like `Add` and, the first time in a session, prints one chat line, `ERROR_NOTE` (2026-12-10, pick 6A) | `Log.Add(area, fmt, ...)`, `Log.Caught(area, fmt, ...)`, `CaughtCount`, `Told`, `ERROR_NOTE`, `Log.Lines`, `Log.Trim` (pure) | core, guard_rails |
| `Util.lua` | Helpers every module shares: a guarded call, listener lists, server time, a timer with a synchronous fallback, the realm|faction key, SavedVariables stores, a name's lower-case key, an item's name from its link, "a, b and c" | `Util.Call`, `Signal(area)` (`Add`, `Fire`, `Count`), `Now`, `After`, `RealmKey`, `Table`, `Store(db, field, key)`, `NameKey`, `LinkName`, `ListText`, `Atlas(tex, name)` (Blizzard's art by name; false where the client has none) | util |
| `Blocked.lua` | Records `ADDON_ACTION_FORBIDDEN/BLOCKED` blamed on Mailworthy with the last command | `Blocked.OnEvent`, `Blocked.Lines` | blocked, report |
| `Characters.lua` | Known characters of the account; who this one can mail; **the realm** every per-realm store is keyed by (`Realm`: the game's name, never a blank one; else the realm it last named for this character, the realm it named for this GUID's server ID, the account's record of this name (a sole record of another class or a higher level is a namesake's; among several realms, the one this character's own record was found on before), the realm such recorded characters vouch for on this server ID, a placeholder `#<serverID>` / `#<GUID>` / `#?<token>`; held for a mailbox visit and a mail run) | `ns.PlayerName`, `Characters.Current/Record/Mailable/Key/Professions`, `Talents` (this character's talent trees, `{ points, names }` or false; recorded with it at login and on a point spent or a level gained, for `Food`), `Realm` (realm, source), `ReleaseRealm`, `ServerID`, `IsPlaceholder`, `RealmText` (`/mw report`), `Clean` / `CleanSpaces` (a name without realm and extra spaces; `Config.Clean` and `Routes.Clean` are aliases) | characters |
| `Gamepad.lua` | Read-only controller helpers: button names, glyphs, API presence | `Gamepad.Name/NameFor/Fill/Glyph/LabelStyle/Presence` | gamepad |
| `Locks.lua` | Per-character item locks (Alt+click, L3, LocksUI) | `Locks.IsItemLocked`, `ToggleItem`, `Toggle`, `List`, `BagCounts`, `OnChanged`, `ToggleSelectedBagSlot`, `MigrateSlotLocks`, `BagClick(o)` (the modified-click / pad-key / install code Locks and Pins share), `SetItems(list, on, how)` (several at once; returns its undo) | locks, locks_ui |
| `Palette.lua` | One colour and label per destination (AH, DE, V, BA, BH, F, R, ...) | entries, `ORDER`, `LEGEND`, `Hex`, `Letters`, `CHIP`, `Chip(entry, text)` (a window row's chip: its words beside its letters and colour) | border, bank_alt |
| `Pins.lua` | Account-wide pins (bank / vendor / `SELL`: to be sold, only from the Leather board's Always) and the per-character BA/BH mode | `Pins.Effective`, `Set`, `Toggle`, `SetMode`, `Mode`, `Kind`, `HereFor`, `HereBecause`, `OnChanged`, `ToggleSelectedBagSlot` (from `Locks.BagClick`) | pins, pin_mode |
| `Border.lua` | The padlock on locked items (the game's `bankslot-icon-lock` in the icon's bottom left corner, at 0.6 of its size, over a slightly dimmed icon; operator, 2026-12-26: it replaces a blue border; 2026-12-28: "needs to be a bit smaller and not take up the entire in-game icon") and the glow on pinned ones; the shared per-button draw pipeline; their tooltip line. `LockMark` / `ShowMark`: the same padlock on a board's row; `LockSize(width)` | `Border.RefreshButton`, `DrawBagSlot`, `AddDecorator`, `AddRefresher`, `RefreshAll`, `Clear`, `Install` | border |
| `Prices.lua` | Price-source adapter: Auctionator, TSM, or with both the fresher per item (`Fresher`; TSM's data age from its AppHelper, `WatchTSMData`); disenchant value; vendor price | `Prices.Source`, `SourceText`, `Lookup` (the price plus `tsm`: `TSMSignals`), `LookupPrice` (the price alone), `TSMSignals(link, priced)` (TradeSkillMaster's market value, 60-day price, region sale rate, units sold a day and own sale rate, whichever addon prices the item; `TSM_SIGNALS`), `LookupAuctionator`, `LookupTSM`, `Fresher` (pure), `MaxAgeDays`, `TSMAge`, `TSMDataTime`, `TSMAgeText`, `WatchTSMData` / `OnTSMData`, `ScanDay`, `MaterialPrice`, `Vendor`, `DisenchantValueFor`, `ClassID`, `History`, `WatchWrites` / `OnWrite` / `OnAuctionatorWrite` (Auctionator's quiet price writes), `ReportLines` | prices |
| `Auctions.lua` | **This account's own auctions**: how often each item sold and how often it came back expired, counted once per auction-house mail as its money or item is taken (`LedgerHooks`' take hooks call `Took`); per realm and faction, by item name, 30 days; decides nothing itself (`Bags` hands the counts to `Valuation.Own` as `item.auctions`) | `Auctions.On`, `Tracking` (on, and the client has `AUCTION_EXPIRED_MAIL_SUBJECT`: without it nothing is counted or read), `Took(h, take)`, `Record(kind, name, count, itemID, at)`, `For(link or name)` ({ sold, expired, soldUnits, expiredUnits, days }), `Kind` / `ItemInSubject` / `Sum` / `Day` / `Key` / `OfText` / `Text` (pure), `SubjectFormat`, `Store`, `Prune`, `OnChanged`, `ReportLines`; `DAYS`, `SUBJECT`, `SOLD`, `EXPIRED` | auctions, critical_path |
| `Disenchant.lua` | Era disenchant tables and expected value (port of Disenchantry 1.1.5) | `Disenchant.Outcomes`, `ExpectedValue` (pure), `Value` | disenchant |
| `Tiers.lua` | Material tiers: the skill at which a profession is done with a material | `Tiers.Threshold`, `Outgrown`, `OutgrownNames`, `PastText`, `Step`, `WorthConverting` (pure) | tiers |
| `TierData.lua` | **Generated** tier tables (`tools/tiers/build.py` from `tools/tiers/data.py`; edit those) | `Tiers.DONE`, `Tiers.KEEP`, `Tiers.CONVERT` | tiers (indirect) |
| `TierCheck.lua` | Reads the player's own profession window; materials past the table still used | `TierCheck.Scan`, `Crafts` (pure: output -> recipe, reagent counts (`quantityRequired`) and yield (`quantityMax`)), `MyCrafts` (this character's, the professions it has now; Paybacks reads it), `Annotate`, `Findings`, `Latest`, `ReportLines` | tier_check |
| `Quests.lua` | Items an active quest's objective names | `Quests.For(link)`, `Update`, `Invalidate` | quests |
| `Conjured.lua` | Conjured items (ID list, else the tooltip's "Conjured Item" line) | `Conjured.Is`, `Known` (pure), `How` | conjured |
| `Recipes.lua` | Recipes this character already knows (the tooltip's "Already known" line, `ITEM_SPELL_KNOWN`); per visit | `Recipes.Known`, `IsKnownLine` (pure), `Forget`, `ReportLines` | recipes |
| `Ammo.lua` | The ammo the equipped ranged weapon fires (bow / crossbow: arrows, gun: bullets): a hard keep, reason `"ammo"` | `Ammo.Is(item or link, fires)`, `Equipped`, `Fires`, `Matches` (pure), `RangedItem`, `ReportLines`, `REASON` | ammo, critical_path |
| `Valuation.lua` | **The decision rule** (pure): mail or keep, and the route, for one item; **verdict kinds** (`KINDS`: each keep's `kind`, display text and flags `hard` / `unmailable` / `priceKeep` / `quiet`; code reads the kind, never the reason text: `verdict_kinds_spec`); the **switch per profession** (`professionModes`: here / alt / off, else the old `keepProfessionMats` / `matsToBankAlt`) | `Valuation.Evaluate`, `Own(item, price)` (this account's own chance of selling it, from `item.auctions`: `OWN_MIN`, `OWN_PRIOR`), `LongShot(item, price, r, settings)` (a spike likely enough to hold: `LONG_SHOT_AGE`, `LONG_SHOT_SELLS`, `LONG_SHOT_PRIOR`, `LONG_SHOT_NEAR`, `LONG_SHOT_TSM_DAYS`), `ChanceText`, `UsualLabel`, `TSM(price)` (TradeSkillMaster's market value and sale rate as the verdicts may use them), `Spike(item, price, settings)` (a price spike on a kept material, pick 3A: the last scan at least `SPIKE_TIMES` the usual price and worth the minimum gain over buying it back; `SpikeText`), `DepthPrice(item, price, usual)` (pick 4D: a trade good above its usual price, counted between it and the last scan by the units listed against ours; never in a glut), `Listed(price)` (the units listed as a rule may count them: a positive finite count of the price's own day, `price.availableDay` / `price.day` from `Prices.LookupAuctionator`), `UnitPrice(price, field, item)` (the one unit price every rule reads; with `item`, a trade good's depth price: `SmoothedPrice` capped by TSM's market value; `Routes.Units` and `DisenchantsHere` call it too), `DepositShare`, `KINDS`, `K`, `Keep`, `Is`, `Flag`, `HardKeep`, `Verdict(item, banksHere)` (the bag tag for a valued item; none for a spare bag that stays, kind `spareBag`), `DEFAULT_CAP`, `Unpriced`, `IsVendorTrash` (grey with a sell price: kind `trash`), `Unmailable`, `NeededBy`, `ProfessionKeep`, `DisenchantsHere`, `Settings`, `DEFAULTS`, `STAPLES`, `SEND*`, `Money`, `ProfessionMode(settings, key)`, `ProfessionsOn(settings, mode)`, `ProfessionID(name)`, `WithoutProfessions`, `AltAsHere`, `MODES` (a profession keep and its bank-alt mail carry `neededID`) | valuation |
| `Config.lua` | Saved settings over `Valuation.DEFAULTS`; bank alt per realm/faction; flags; this character's switch per profession (`MailworthyCharDB.professionModes`) | `Config.Values/Get/Set/Step/Flag`, `Opens(which)` / `SetOpens(which, on)` (does the vendor or the bank window open by itself: on until switched off in Quick setup; `OPENS`), `Tooltips` / `CycleTooltips` (item tooltips: full / short / off), `BankAlt`, `SetBankAlt`, `SetBankAltHere`, `IsBankAltHere`, `BanksHere` (pins bank here), `Choices`; `Set` and the bank alt setters fire `Bags.InputsChanged`, `ProfessionMode(key)`, `SetProfessionMode(key, mode, how)` (clears the rows saved against it; returns an undo), `RestoreProfessionMode(undo)`, `ProfessionSwitches()` (the crafting professions here, then the class skills) | config |
| `BankWhere.lua` | **Here or on the alt, remembered**: one saved side per item, per character (`"alt"` on a bank-here row, `"here"` on a material its profession's switch mails), with the profession it was saved against; decides nothing itself (`Bags` `decide` applies it through `Routes.AltOffered`) | `BankWhere.Get`, `Entry`, `Set(itemID, where, link, profession, how)` (not while `Mailer.Busy()`), `Restore`, `ClearProfession`, `Any`, `List`, `Describe`, `OnChanged`; every change fires `Bags.InputsChanged` | bank_where, critical_path |
| `Classes.lua` | Class-only items from the tooltip "Classes:" line | `Classes.Of`, `Mine`, `ForOther` (pure), `Token`, `Name` | classes |
| `ClassSkills.lua` | A class's own skill items: a rogue's locked lockboxes (Classic's item IDs, else the tooltip's "Locked" / "Requires Lockpicking" line; unlocked ones by the bag slot's tooltip), a mage's Comprehension scrolls ("Requires Comprehension"); each class's reagents by item ID (a shaman's Fish Oil, ...), with the spell each is for | `ClassSkills.Of`, `Opened` (a bag slot: unlocked / locked / unknown), `Count` (a kind of lockbox's lock states over all bag groups), `Known` (pure), `Read` / `SkillPattern` / `IsLockedLine` (pure), `OfClass`, `ItemsText`, `How`, `Forget`, `ReportLines`, `ReagentSpell` / `IsReagent` / `Reagent` (a class skill's shape for `Routes.SkillItem`) / `HasReagents` (pure); `SKILLS`, `LOCKBOXES`, `REAGENTS` | class_skills |
| `Potions.lua` | Classic's healing and mana potions by item ID (what a Healing potions binding and a Mana potions binding take, and what a payback idea calls a healing or mana potion: `Paybacks.HEALING` / `MANA` / `NO_MANA` are these tables); the operator's picks of 2026-12-03 and 2026-12-04 (one binding per kind) in its header | `Potions.Kind` ("healing" / "mana" / nil), `Takes(itemID, kind, class)` (only the binding's own kind; a mana potion never for a warrior or a rogue), `Offered(kind, class)` (no Mana potions for a class without mana), `NoMana` (pure); `KINDS`, `NAMES` ("Healing potions" / "Mana potions"), `HEALING`, `MANA`, `HEALING_NAMES`, `MANA_NAMES`, `NO_MANA` | potions |
| `BestKeep.lua` | **Keep my best bandage and potions** (operator, 2026-12-06): Classic's 10 bandages by item ID with the First Aid skill each needs (`BANDAGES`) and the 12 potions' levels (`LEVELS`, the IDs of `Potions.lua`); of each kind (bandage, healing potion, mana potion) the best one in the bags this character can use (its First Aid skill, its level; no mana potion for a warrior or a rogue) is `item.best` for the scan, which `Valuation.Evaluate` keeps (kind `best`, every stack, no tag) and `Routes.Divert` leaves alone (me first, before a potions binding too); the picks in its header | `BestKeep.Kind` ("bandage" / "healing" / "mana" / nil), `Needs`, `Usable(itemID, me)`, `Pick(ids, me)`, `Text(kind, me)` (pure); `Me(professions)` (level, the higher of the game's and `PLAYER_LEVEL_UP`'s; class; First Aid skill), `On(settings)` (feature `keepBest` and the character's `keepBest` setting), `InBags(groups, settings)` (once per scan: itemID → `{ kind, text }`); `BANDAGES`, `LEVELS`, `KINDS`, `NAMES`, `FIRST_AID`, `FEATURE` | best_keep, critical_path, potions |
| `Routes.lua` | **Bindings**: a profession's materials (or a class's items, its skill's items like materials: `SkillItem`; or healing or mana potions: a Healing potions / Mana potions binding, `POTIONS` (kind → what `Add` takes), `PotionsKind` / `IsPotions` (a record with `potions = "healing"` or `"mana"` and neither a profession nor a class), `PotionsWhat`; or the buffed food a kind of eater is best served by: a Food binding, `FOOD` (kind of eater → what `Add` takes), `FoodGroup` / `IsFood` (a record with `food = "tank"` ... and neither a profession, a class nor potions), `FoodWhat`; `SplitPotions` / `MigratePotions`: 0.51's and 0.52's one Potions binding, `potions = true`, made into the two at login) to a player; skip once; row picks; a banked row's Here / Alt, saved (`Choose`) | `Routes.Divert`, `Divertible`, `Matches`, `SkillItem`, `Order(list, item, tiers)` (pure: who gets it first; this account's own characters bound for one profession stand as one, the highest skill that still needs it first), `Force`, `Choices`, `Pick/Picked/ClearPicks`, `PickKey(item)` (what a row's pick is kept by: the item's link, or a spare bag's share's own `item.pickKey`), `MINE` / `ALT`, `PickStates` / `NextPick` / `PickLabel` (the row button's cycle: Me or Here, Alt, then the bindings), `BankHere` / `AltOffered` / `ToBankAlt` (a bank-here row's Alt: to the bank alt this visit), `Active`, `List` (saved, then short-lived, then guild), `Add/Remove`, `AddTemp` / `Temp` / `ClearTemp` (short-lived bindings from a suggestion: scope `visit`, dropped at `MAIL_CLOSED`, or `group`, dropped by `GroupChanged` on `GROUP_ROSTER_UPDATE`, after the run when one is sending: `AfterRun` on `Mailer.OnChanged`; `TEMP`), `GroupNames` / `InGroup`, `Suggestions(scan, bankAlt)` (party members, players this account owes (`owed`: paying back in kind, This visit) and alts whose crafting profession would take some of the list; `Offer` = the first), `DismissOffer` / `OfferDismissed` / `RestoreOffer` (a "Not for" taken back), `AltCrafters(bankAlt)` (this account's other characters here and the crafting professions a saved binding could name for them, whatever the bags hold; `bound` marks one the player already has; never the bank alt, a profession this character has, one the player's own bindings give to a friend or to this character, a declined pair; alts that share a profession are all listed: the Suggested bindings window's and Quick setup's rows), `Crafter`, `Recipient`, `ClassPriced`, `PriceKeep`, `GearBeaten`, `NewGear` (a new Enchanting binding's or guild rule's Gear switch: on), `ToggleGear` / `StepCap` (saved or short-lived), `Takers` (the binding filter Divert and Choices share), `Skill(route, cache)` (one roster read per scan), `Member(name, cache)` (a guild member's level and class token from the roster, and whether it lists them), `GuildFits` / `GUILD_SPAN` (a guild food or potion rule: only a listed member, a mana potion only for a known class, and by the rule only a food or potion the member is old enough for and less than 20 levels past); every change of a binding, skip or pick fires `Bags.InputsChanged`, `AH` / `SellOffered` / `SellChoice` / `ToAuction` (a banked row's AH: to the bank alt to be sold, this visit; with `spike` for a profession's material), `BankBase(verdict)` (`HERE` / `ALT`: where its own rule banks it), `ToBankHere` (a saved Here on a material its profession mails), `Choose(item, state, how)` (Here / Alt on a banked row: saved in `BankWhere`; anything else: `Pick`) | routes |
| `Food.lua` | **Send food to who eats it** (operator, 2026-12-09, all As on `media/food-routing-prototype.html`): a buffed food's kind from its own "Use:" text (the words after "well fed", per client language: `WORDS`; 12 kinds: `KINDS`, `NAMES`), who each kind is best for (a skill food: the highest Fishing or Herbalism, `SKILLS`; a stat food: roles, `FITS`, from a character's class and the talent tree it has the most points in, `CLASS_ROLES`), and of this account's characters that can eat it the best one: mailed to it whatever the price, or kept when that is this character. A Food binding (`Routes`, one per kind of eater: `GROUPS`) for friends. Decides nothing in the scan itself (`Bags` `gatherFacts` sets `item.food`; `Valuation.Evaluate` keeps, `Bags` `decide` mails); the picks in its header | `Food.KindOf(text)` (pure: the kind, nil for plain food, a zone's speed, a feast), `Tree(talents)` / `Roles(class, talents)` / `Plan(food, who)` (pure: `{ kind, name, me, why = "skill" / "role" / "anyone", ... }` or nil: fit first, then the lowest level that can eat it, this character on a tie), `KeepText` / `ToText` / `Key` / `Choice` (an own character's segment on a row's switch: `foodTo`, `scope` "food", read "Friend") / `Result` (route `friend`, `what` "Fishing food", `food = { kind, why, ... }`) / `TierFor(kind, group)` / `GroupFor(class)` (pure), `On(settings)` (feature `food`, the character's `sendFood`, `CanRead`), `Of(itemID)` (the tooltip, remembered), `Who()` (this character live, unless it is the bank alt; `Characters.Mailable` with a name that is text and `talents` recorded, never the bank alt), `Fact(itemID, who)` (`{ kind, level, to / keep / keepLast, why }`), `ReportLines`, `Forget` (specs) | food |
| `HandDown.lua` | **Hand down bags** (operator, 2026-12-06): a spare plain bag in the bags that is bigger than a bag this character uses (the four it carries and the bag slots it bought in its bank; an empty slot counts as 0; a quiver or a profession bag in a slot is never compared) stays, one spare per slot it beats; one that isn't goes to the highest-level alt that could use it, whatever its price; one nobody could use follows the normal rule; until this character's bank has been seen only the carried bags count (operator, 2026-12-26). Records each character's bags for the account (`MailworthyDB.bags`: what it carries and its spare bags at login and every bag update, its bank's bags while the bank is open, the bags on their way to it); decides nothing in the scan itself (`Bags` `planBags` hands `Plan`'s place to each share as `item.handDown`; `Valuation.Evaluate` keeps, `Bags` `decide` mails); the picks in its header | `HandDown.Plan(spares, me, alts)` (pure: per spare `{ keep = "bigger", beats, where, alt }`, `{ to, beats, where }` or false; a kept one's `alt`, the row's offer, takes its slot too, so two kept bags are never offered one slot), `KeepText` / `ToText` / `Key` / `Choice` (the alt's segment on a row's switch: `handDown`, `scope` "handdown") / `Result` (route `friend`, `what` "a bigger bag for you", `handDown = { slots, beats, where }`) / `IsBag` / `Coming` / `KeepComing` (pure), `On(settings)` (feature `handDown`, the character's `handDownBags`, `CanRead`), `CanRead` (the client can say a bag's size), `Slots(item)` (a plain bag's slot count from `Paybacks.Facts`; false: not loaded; nil: not a plain bag), `Carried`, `BankBags` (`C_Bank.ShouldUsePlayerBagsInBank`, `FetchPurchasedBankTabData`; nil while the tab list is empty or shorter than `FetchNumPurchasedBankTabs`: not arrived yet), `Record`, `Me`, `Alts` (`Characters.Mailable` with recorded bags), `Sent(mail)` (from `Mailer`'s credit: any plain bag mailed to one of this account's characters with recorded bags, whatever sent it), `Took(itemID)` (from `LedgerHooks`' confirmed take: a bag on its way has arrived), `SeesTakes` (the take hooks are in: ledger or auction history), `BagSlots(itemID)`, `SetBankOpen` (specs), `ReportLines`; `FEATURE`, `SETTING`, `WHAT`, `SENT_DAYS` | hand_down, critical_path |
| `Comms.lua` | Addon messages between Mailworthys (prefix `Mailworthy`); peers; the name mark | `Comms.Register(letter, def)` (each module registers and owns its message kinds: decode, hear, channels, afterHello), `Kinds`, `RegisterPrefix`, `Announce` (the hello, then each kind's `afterHello` in registration order), `Ask`, `Hear` (dispatches through the registry; a skills or hello message marks the bag tags stale: `BankAlt.Invalidate`), `UpdatePeer(name, fields, create)`, `OnPeersChanged` (synchronous), `OnHeard`, `Assembler()` (multipart messages, per guild key + sender), `SendGuild`, `Whisper`, `Peers/Peer`, `Skill`, `Mark`, `OnMarksChanged` | peer_mark, routes, comms_wire |
| `Guild.lua` | **Guild template**: GM/officer rules, shared on GUILD, opted into per player: one per crafting profession (`T2`), and since 2026-12-10 (`media/guild-food-prototype.html`) one per kind of eater's food and per kind of potion (the "extras": a message of their own, `C2` / `D2`, with their own revision, so a Mailworthy from before them keeps the template) | `Guild.Rules` (both lists as bindings, scope `guild`), `Offer` / `OfferExtras` (one set of checks: author's rank, sender and recipients in the roster, revision), `Hear`, `Broadcast(reason, force, which)`, `Ask` (both asks), `CanPublish`, `InUse/SetUse/ToggleUse`, `Template`, `Extras`, `ExtraRules` (the extras as this build reads them: sorted copies, a damaged entry is no rule), `AllRules` (profession rules then extras, for display), `ExtraWhat` / `ExtraRule` / `RuleId` / `RuleName` (a rule's kind as `food:tank` / `potions:healing`, and back), `Encode` / `DecodePart`, `EncodeExtras` / `DecodeExtraPart`, `Draft` / `DraftExtras` / `DraftAll` / `DraftGet` / `DraftAdd(name, what, class)` / `DraftRemove` / `DraftStepCap` / `DraftToggleGear`, `Publish` | guild |
| `Stale.lua` | Stale-price nudge (Auctionator's age, or TSM's data age when younger); peers' scan days (display only) | `Stale.OwnAge`, `EffectiveAge` (pure), `Nudge` (pure), `Hear`, `Message`, `Current` | stale |
| `Version.lua` | "Your Mailworthy is out of date" from peers' release versions | `Version.Parse/Newer` (pure), `Hear`, `Message`, `Outdated`, `OnChanged` | version |
| `Bags.lua` | **The scan**: bag slots into items, each valued; the preview list (`Evaluate` in named steps: prepare settings, facts, decide, file, return split, sort); the shared last-moment re-check; the scan-inputs signal | `Bags.Evaluate`, `PrepareSettings`, `Settings(opts)` (the one settings builder: window, tags, report, trip), `SettingsLine`, `StillThere(stack, how)` + `RECHECKS`, `OnInputsChanged` / `InputsChanged(why, lazy)`, `Slots`, `Links` (what is in the bags, by link), `Fingerprint` / `FingerprintOf` (pure; bag contents without ammo stack sizes), `Group`, `CurrentSettings`, `ApplySendSwitches`, `SkipBankAlt/BankAltSkipped`, `HoldReason`, `ProfessionKeep`, `Scan` | bags, send_switches |
| `FirstMail.lua` | The players Mailworthy has mailed (operator, 2026-12-01) and its note in the first mail to each (not this account's characters or the bank alt: `Ledger.IsOwn`); listed once the game confirms a mail, per realm | `FirstMail.Body` (the note or ""), `Remember`, `Known`, `Key`, `Count`, `Store`; `NOTE` | first_mail, critical_path, routes |
| `Mailer.lua` | **The send**: plan 12 stacks per mail, re-check, attach, send, chain | `Mailer.Start`, `Plan` (pure), `Blocker`, `Short` (the list's postage + `RESERVE` against `GetMoney`), `Affords` (pure: postage + the 5s `RESERVE`), `ReserveText`, `PER_MAIL` (the one per-mail count), `StillThere` (`Bags.StillThere` with the mailer's words; ammo of a weapon equipped since the preview stays; so does a stack already attached), `Mismatch` (pure: why the Send Mail tab doesn't carry exactly the stacks a mail attached, or nil: item ID, count and, where the slot has a link, `Variant`), `Variant` (pure: a link's item ID, enchant, gems and suffix), `Stop`, `RequestStop`, `Busy`, `Status`, `OnChanged`, `OnSent` | mailer |
| `Ledger.lua` | Mail ledger: the log and balances (shared internals for its other files on `Ledger.internal`) | `Ledger.Add`, `Debts`, `Net`, `MarkPaid(name, amount)` (no amount, or all of it: back to zero; less: Mark part paid, a `paid` log entry with `part` and `left`), `PaidBack` (paid back so far, of all received), `StepPart` (pure: the part amount, `PART_STEP` 5s, `PART_DEFAULT` 20s), `Store`, `IsOwn`, `OnChanged` | ledger |
| `LedgerWire.lua` | The ledger's M2 / R2 (and old V2) value exchange (a payback's materials value in M2 messages of its own, age field `c`: `craft`); outbox and expect queues; registers those kinds with Comms | `Ledger.Hear*`, `EncodeAnswers`, `DecodeValues`, `DecodeAnswers`, `Flush` | ledger, comms_wire |
| `LedgerHooks.lua` | The take hooks and their confirmation (each confirmed take also goes to `Auctions.Took`, with the ledger switched off too, to `Held.Took` the same way, a mail sent by hand to `Held.Sent`, and a taken item to `HandDown.Took`; the header carries the invoice's type, item and count). What the ledger sees of mail: `RecordSent` (Mailer's own mails; a payback's unpriced item at its materials, capped at what's owed; then `Paybacks.AfterSend`), a taken `craft` value capped at what the sender owed this account, `Ledger.PaybackSent` (a returned payback undoes what its send counted), "<name> made you ..." for a payback, the `SendMail` / take post-hooks, the mail events | `Ledger.RecordSent`, `Install` | ledger |
| `LedgerExport.lua` | The Export log text (MARKED PAID / MARKED PART PAID lines) | `Ledger.ExportText` | ledger, payback |
| `Contributions.lua` | What this account mailed because of guild rules; `MailworthyAPI.v1.GetGuildExport` | `Contributions.Tag`, `Count`, `Hear`, `Share`, `Export`, `Build` | contributions |
| `Returns.lua` | Return to sender: per-visit toggle (its button shows only while on or when `Due`); what each sender is owed from the ledger | `Returns.On/Toggle/Available`, `Owed` (pure), `Split` (pure), `Due` (pure), `Result`, `Current` | returns |
| `Held.lua` | **Held, and Send back** (operator, 2026-12-23, "Held list + Send back"): what Mailworthy mails the bank alt to be banked there (a bank pin, a row's Alt, a profession on Alt: `Stores`) is remembered with whose it is; once taken out of the mail that many, in whole stacks, stay on the bank alt (kind `heldFor`, tag BH), before its price rules, professions, pins to bank here and bindings, or go back to their owner while Send back (this visit) or Return to sender is on. Me on the row releases an item, saved. **To be sold** (2026-12-28): what the player put on the upper half of the bank alt's board (`Sells`) stays there for the auction house, before its own bindings (`item.forSale`, `Bags` `takeHeld` and `decide`). Limits in its header | `Held.Sent(mail)` (Mailer's credit; LedgerHooks for Blizzard's Send button), `Took(header, item)` (LedgerHooks' confirmed take), `Current`, `Any` (cheap: per bag button), `IsDeposit(subject)` (pure: which of two characters' mails to each other stored), `Release(itemID, out)`, `SendingBack` / `SetBack` (cleared at `MAIL_CLOSED`), `Sold(name, units)` (`Auctions.OnChanged`), `Vendored(stack)` (`Vendor.Sell`, each stack sold), `Describe`, `Claim(itemID, name, n)` (held for that character from now on, and for sale here no more; returns its undo), `RowKey(link, names)`; pure: `Stores`, `Sells`, `Sale`, `SplitSale`, `Split`, `Keep`, `Result`, `Choice`, `Names` | held, critical_path, dpad_reach |
| `Stored.lua` | **What is in the bank alt's bank, by character, and the way back out** (operator, 2026-12-29: "a Bank Alt column on the bank screen"): whose each stack is, in units (`Claims`: `Held`'s record less what is in the bags, then what the mail ledger says a character of this account mailed here less what went back; the rest nobody's), and the run that takes stacks out into empty bag slots, one every `INTERVAL`, and marks them to go back (`Moves.Returning`; what only the ledger knew: `Held.Claim`). It mails, sells and uses nothing. Rules in its header | `Stored.On`, `Slots`, `Groups` (a section per character, nobody's last), `Count`, `Refused(entry)` (why it can't be sent back, in words), `Take(entries, back, after)`, `Blocker`, `FreeSlot`, `Busy`, `Run`, `Stop`, `RunText`, `What`, `Describe`; pure: `Mailed(log, me, ownOf)`, `Claims`, `Assign(slots, claims)` | stored, dpad_reach, critical_path |
| `Paybacks.lua` | Payback ideas: the needs note (`N2`, whispered with a counted mail's values: level, class, bag sizes, the ammo the ranged weapon fires; `ledger[realm|faction].needs`, 30 days, only from the character it names, for one of this account's), the gear note (`E2`: main hand, ranged weapon, quiver, empty gear slots; merged into the same record), the ideas from this character's own recipes for each player it owes, the best of each kind (a bigger bag; a quiver or ammo pouch for a hunter; armor of the type the class wears, a cloak or a shirt, for an empty slot; a wand; a scope; a sharpening stone or weightstone for the main hand; the ammo the weapon fires; healing or mana potions, food, bandages for their level), the payback pick (a choice after the bindings on a made item's row, route `payback`, off until picked), the materials value of an unpriced payback, the chat line at the profession window | `Paybacks.On`, `ShareNeeds`, `MyNeeds`, `EncodeNeeds` / `DecodeNeeds` / `EncodeGear` / `DecodeGear` / `Ideas` / `ForLevel` / `ArmorFor` / `SlotsFromLine` (pure), `MyGear`, `HearGear`, `NeedsAt`, the item tables (`SHARPENING`, `WEIGHTSTONE`, `SCOPES`, `HEALING`, `MANA`, `SLOT_OF`, ...), `AfterSend`, `HearNeeds`, `Needs`, `Facts`, `ForDebts`, `Targets`, `ChoiceFor`, `Result`, `MaterialsValue`, `Decline` / `Declined`, `Have`, `Remind`, `Reset`; `ROUTE` | paybacks, comms_wire, critical_path, tier_check |
| `Moves.lua` | **One-time moves on the Leather board** (operator, 2026-12-24; docs/BOARD-PLAN.md): where the player put an item this visit (`SELL`, `HOLD`, `VENDOR`, `BANK`, `BAGS`, `PERSON`), by `Routes.PickKey`, in memory only; who can be sent to once; Undo; the rule Always would make. Limits in its header | `Moves.On`, `Set(items, move, text)`, `For`, `Any`, `Drop(key)` (a row's switch pressed later), `People(routes)`, `Person`, `Refused(item, move, c)` (why not, in words), `OnlyBound(item, own)` (soulbound and held by nothing else: the vendor, the bank and the bags take it, no mail does), `GoesBack(item, to)` (what Send back does), `Returning(list, text, more)` (what was taken out of the bank to go back to who stored it: one Undo, `more` undone with it), `BoundHere(item)` (a binding naming this character: no Always for a player), `Apply` (the scan's), `OnceResult`, `AlwaysOffer` / `AllOffer` (just the item, or its profession), `Always` / `AlwaysMany`, `Doing(kind, itemID)`, `Did`, `CountStays` (what stayed where it was put, held by nothing, counts for `Habits`), `HoldAgain` (`quiet` on a move: the whole Bank shelf's, which `Habits` neither counts nor asks about), `Undo` / `UndoText` / `ForgetUndo`, `Prune(there)`, `EndVisit` | moves, one_item, critical_path |
| `Habits.lua` | **The question after three visits** (operator, 2026-12-24, "Yes, three"): the same move carried out on `ASK` visits, counted per character; read only by the board's question (`BoardAlways.lua`), never by a scan | `Habits.Key`, `Count`, `Sent(mail)` (Mailer's credit), `EndVisit`, `Question`, `Never` (No), `Forget`, `Describe` | habits, critical_path |
| `Trip.lua` | "Worth a mailbox trip" nudge away from a mailbox | `Trip.Check`, `Summary`, `TooltipText` | trip |
| `Suggest.lua` | Suggested bindings' state: fold (account), seen (per realm), Not now (one visit), on / off (switch `crafterOffer`, setting `hideSuggestions`); the chat line away from the mailbox when a crafter in the group could use something (once per player and profession a session, never in combat); **your alts' professions at login** (2026-12-06, switch `altBindings`): `LOGIN_DELAY` 5 s after `PLAYER_LOGIN`, when `Routes.AltCrafters` has a pair not bound and not seen, one chat line (`LoginText`) and the Suggested bindings window (`SuggestUI.Show`); in combat it waits for `PLAYER_REGEN_ENABLED`, with the controller UI on for the Mailworthy window at a mailbox (`MailboxOpened`, called by `MailWindow.Show`; never mid-send or in combat: the next opening then); binds nothing | `Suggest.On`, `AltsOn`, `Alts` (the rows, {} when off), `Open` (pure: not bound), `Fresh` (not bound, not seen), `LoginText` (pure), `LoginCheck`, `MailboxOpened(opener)`, `Waiting`, `LOGIN_DELAY`, `NAMES_SHOWN`, `Folded` / `SetFolded`, `Seen` / `MarkSeen`, `NotNow` / `Hidden`, `Order` / `ItemsText` / `JoinText` / `Key` (pure), `JoinCheck`, `Reset`, `DELAY` | suggest |
| `Widgets.lua` | Shared window/button/label/footer builders; the window skeleton (`Shell`: title, sub line, legend, Done, Show beside the opener, the end of a Refresh), `ListWindow` (paged rows, empty line, bottom row), `Pager`, `Views` (one window, several views), button explanations (`Tip`: tooltip and the controller highlight), two-press buttons (`ConfirmButton`: Remove, Forget, Publish); **the fold** every window but the pin warning has (2026-12-03, picks "all As" on `media/collapsible-windows-prototype.html`): a `-` left of the X (`<frame name>Fold`, mouse only: `Nav.Skip`) hides the window and shows a bar of its own in its place (`<frame name>Folded`: the title, one line, `+` `<frame name>Unfold`, an X `<frame name>FoldedClose`; in `UISpecialFrames`), both made with the window at login; hidden, so nothing on it can be pressed and the controller lets go of it | `Widgets.Window(name, width, height, parent, fold)`, `Fold(f, how)` / `Unfold` / `Folded` / `CanFold` / `Close(f)` (the window's host closed: the window or its bar goes, what was remembered stays) / `ShowFolded(f)` (a window that opens by itself, left folded) / `FoldRemembered(f)` (`MailworthyDB.folded`) / `FoldOptions(f, o)` (`title`, `summary`, `busy`, `remember`, `show`, `refresh`, `padBack`: the controller has a key that opens it again, `closed`: what a window closed while folded clears; `Shell` takes `summary`, `busy`, `remember`, `fold = false`) / `FoldAllowed(f)` (no run going, and with the controller UI on a key to open it again: not the bank dock beside a bag addon's bank window) / `FoldSummary` (on a fold, when the bar shows, and at bag updates only while the bar is on screen) / `FoldSync` (the `-` off while `FoldAllowed` says no) / `FoldTop` (the controller's R3) / `FoldBar`, `FoldText`, `FoldLine` (pure), `TitleRight(f)` (where a title bar's Setup button goes), `FoldReportLines`, `Button`, `Grow` (a button as wide as its label needs: the rows' switch segments), `AutoGrow` / `Least` / `WidthOf`, `TextHeight` / `Under` (the y under a label as drawn), `FitHost` (a button under one of Blizzard's windows, sized to its text), `PlaceSegments` (a switch's segments side by side), `NameAndStatus` (a list row's status in its own label) (a button that grows past its least after every `SetText`; its neighbours placed from the width it took), `LabelWidth`, `SetToggled`, `Label`, `Footer`, `PagerBack`, `PlaceBeside` (first `Unanchor`: a window placed beside the one it now places is pinned where it is, never a circular anchor), `Unanchor`, `Dock(f, host, rightGap, leftGap)` (a window of ours beside one that isn't: right, else left, else the screen's edge; the middle while the host isn't on screen) and `Docker(f, rightGap, leftGap)` (`Place`, `Follow`, `Side`, `Host`: keeps it beside a host that comes and goes; the bank dock and the vendor dock), `Shell`, `ListWindow`, `Pager`, `Views`, `Tip` / `ShowTip` / `TipText` / `TipTitle` (specs), `ConfirmButton(parent, text, confirmText, width, onConfirm, name, onArm, needs)` (`needs()` false: acts on the first press, no question), `Disarm` / `DisarmAll` / `Armed` / `SetConfirmText`, `CONFIRM_SECONDS` | widgets, fold |
| `FlipLine.lua` | The line after a row's Here / Alt was saved, for the mail window (`MailFlip`) and the bank dock: what was saved, All <profession>, Undo | `Widgets.FlipLine(o)` (`Set`, `Get`, `All`, `Undo`, `Fill`, `Layout`), `Widgets.FlipText`, `FlipWhere`, `FlipAllText` (pure) | bank_where, bank_dock |
| `MailButton.lua` | "Mailworthy" button under the mail window (both tabs); `Activate` entry point | `MailButton.Activate`, `GamepadUI`, `Refresh` | mailbutton |
| `Nav.lua` | Mailworthy's own D-pad navigation and highlight over its windows (a window's own X is never a candidate: Circle closes it) | `Nav.Attach`, `Move`, `Press`, `CloseTop`, `Follow`, `Root`, `Raise(frame)` (on OnShow, and from `Shell`'s Show for a window already open: the controller drives it), `Pick` (pure), `AnyShown(except)`, `Skip(button)` (not a D-pad stop: the mail rows' pick buttons), `DefaultWrap` (Down from the bottom row: the top-left, in every window unless `SetWrap` overrides), `SetStart(frame, fn)` (where the highlight starts) and `SetFilter(frame, fn)` (which buttons are stops now): the Leather board | nav, dpad_reach |
| `PadKey.lua` | Mailworthy's own override bindings (sets: mail, window, bags, merchant, bank, settings: every `Nav.Attach` window but the mailbox one, `Nav.AnyShown`); in the window and settings sets **R3 folds** the window the highlight is in (`MailworthyPadFold` → `Widgets.FoldTop`; switch `padFold`, and only while `windowFold` is on) | `PadKey.Wanted`, `Check`, `SETS`, `KEY_FEATURE`, `SET_KEY_FEATURE` (a key under another switch in another set), `FeatureFor(set, key)`, `KeyOn(set, key)` | padkey, fold |
| `SettingsUI.lua` | Settings window, laid out by rows, in views (`Widgets.Views`): tabs **Mailing** (bank alt, gain, listing length, disenchant, profession materials, Sell what I gather, Keep my best bandage and potions (`MailworthySettingsBest`, a row of its own that grows with its label, `Widgets.AutoGrow`, the window with it, `UI.WidthFor`; `UI.BestText` / `BestTip`), Hand down bags (`MailworthySettingsHandDown`, a row of its own that grows the same way; `UI.HandDownText` / `HandDownTip`), Send food to who eats it (`MailworthySettingsFood`, the same; `UI.FoodText` / `FoodTip`), Send by tag) and **Bags and more** (tags, glow, pins, tooltips, pin warning, minimap, suggestions, locked items, pinned items, summary, Report...), and pick (the bank alt picker); on the tabs' row of both tabs, **Mail routing...** (`MailworthySettingsRouting`, not a tab: `RoutesUI.Show(frame)`; operator 2026-11-22, `media/settings-routing-prototype.png`; Friends / Guild / Mail ledger and the solo fold into "Friends and guild..." left Bags and more for it); short labels with the explanation in a tooltip (`Widgets.Tip`); a bank alt picked or "This character is my bank alt" redraws the Mail routing window's bank alt line; on Mailing a **Here / Alt / Off switch per profession** (`MailworthySettingsProf<i>Here/Alt/Off`, up to `MAX_PROFESSIONS` rows; replaced the one Profession materials button, 2026-11-29); Bags and more > **Quick setup...** (`MailworthySettingsSetup` → `SetupUI.Show`: the controller's way in) | `SettingsUI.Show(opener, "mailing"\|"more"\|"pick")`, `Toggle`, `Refresh`, `RefreshIfShown`, `Tab` / `SetTab`, `Views`, `Choose`, `UseTyped`, `ToggleHere`, `OpenReport`, `TooltipsText`, `MatsText`, `Professions()`, `SetProfession(i, mode)`, `ProfessionText`, `ProfessionTip` | settings_ui, ux_views, dpad_reach |
| `RoutesUI.lua` | **Mail routing** window (was the Friends window; frame and button names keep `MailworthyFriends*`) on `Widgets.Shell` / `Views` / `Pager`: the list, where it always opens, in routing order: your bindings, Add a binding... and, while one of this account's other crafters isn't bound yet, **Suggested (N)...** (`MailworthyFriendsSuggested` → `SuggestUI.Show(frame)`), the guild line (`UI.GuildLineText`: whose template, **Guild rules: on / off** `MailworthyFriendsListGuildRules`, Guild...), the bank alt line (`SettingsUI.BankAltText`, Change... / Choose... `MailworthyFriendsChangeAlt` opens the settings' picker), Mail ledger...; add (two steps: step 2 lists the player's class items, Healing potions and Mana potions (no Mana potions row for a warrior or a rogue), the **Food** row (not for a guild rule; pressed, the same rows list the seven kinds of eater, `FoodOptions`, the one the player's class most likely is lit, and Back returns to what the player can get), then the professions, `Options`, `PROFESSION_ROWS` = 12; its hint line is placed from its drawn height; a row the player already bound to that player reads "<what>: Bound", lit, and is a `Widgets.ConfirmButton` whose second press removes that binding and stays on step 2 (`BoundKey`; operator, 2026-12-11; never a short-lived binding, never a guild rule's rows; `Bind` acts only on a row that still stands for the binding it was drawn with, or for none: `rowBound`, forgotten with `ForgetRows` when step 2 is left)), guild template view (Back to the list); Remove and Publish take two presses | `RoutesUI.Show(opener)`, `Options`, `FoodOptions`, `BoundKey`, `ForgetRows`, `HintLabel`, `TITLE`, `GuildLineText`, `OpenGuild(fromList)`, `Views`, `ShowGuild`, `Pick`, `Bind`, `Reload` | routes, guild, ux_views |
| `SetupUI.lua` | **Quick setup** (`/mw setup`, Setup in the mail window's and the bank dock's title bar, the mail window's first-time notice), one window in five views (`Widgets.Views`): bank alt (`MailworthySetupChoice<i>`, `...Here`, `...None`), professions (`...Prof<i>Here/Alt/Off`, `...Gather`), friends and guild (`...Bind<i>` for this account's other crafters, the first three rows of `Routes.AltCrafters`, `...Guild`, `...Add` → `RoutesUI.Show`), controls (`...Pins`; `...Vendor` "Open at a merchant: on / off" and `...Bank` "Open at the bank: on / off": `Config.SetOpens`, whether the vendor window and the bank window open by themselves, 2026-12-03), done; steps `...Step1`-`4`, `...Back`, `...Next`. Decides nothing itself: every press calls Config / Routes / Guild / Pins. The title-bar Setup buttons are `Nav.Skip`ped (mouse only: the mail window's top-left start and Up-to-Send shortcut are unchanged). Its Bound button takes back only a binding made in this window since it opened; it redraws on `Bags.OnInputsChanged` and `Pins.OnChanged` | `SetupUI.Show(opener)`, `Toggle`, `Refresh`, `RefreshIfShown`, `Step` / `SetStep`, `NextStep` (pure), `Wanted` / `NothingSet` / `Dismiss` (the notice), `Suggestions`, pure texts (`ChoiceText`, `ProfessionNote`, `BindingsText`, `ControlsText`, `SummaryText`), `Views`, `Frame`, `Summary`, `BindingsLine` (step 3's "Your bindings: ..." line: the rows sit under it as drawn, `Widgets.Under`) | setup_ui, dpad_reach |
| `SuggestUI.lua` | **Suggested bindings** window (2026-12-06, `media/alt-bindings-prototype.html`) on `Widgets.ListWindow`: this account's other characters here and their crafting professions (`Suggest.Alts`), a row each: **Bind** (`MailworthySuggestBind<i>` → `Routes.Add`, an ordinary account binding; lit Bound, a second press takes back one made here since it opened), **Not for <name>** (`...Not<i>` → `Routes.DismissOffer`; the row stays lit until the window closes, a second press is `Routes.RestoreOffer`), **Bind all (N)** (`...All`: every open row), **Mail routing...** (`...Routing`), Not now / Done (`...Done`). Opens by itself at login (`Suggest.LoginCheck`) or with the Mailworthy window (controller: `Suggest.MailboxOpened`), and from Mail routing's Suggested (N)...; opening it marks its rows seen (`Suggest.MarkSeen`); a folded one opens as it was. The one that opened beside the Mailworthy window closes at `MAIL_CLOSED` (it would keep the D-pad); one opened at login or by a button stays. Every press reads the row again (a pair bound or declined elsewhere meanwhile does nothing), and what it remembers it did (`boundHere`, `declinedHere`) is checked against what is saved at every `Bags.OnInputsChanged`: Bound takes back only the binding this window made, unchanged since. A line that doesn't fit makes the window wider (to 820), then is cut on one line with all of it as the row's tooltip title (`RowTitle`). No press changes a binding while `Mailer.Busy()`. Decides nothing itself and mails nothing | `SuggestUI.Show(opener, how)`, `Refresh`, `RefreshIfShown`, `Frame`, `List`, `RowLine`, `RowLabel`, `Hint`, `ToBind`, `OpenedBy`, pure texts (`RowText`, `RowTitle`, `ButtonText`, `BindTip`), `TITLE`, `ROWS` | suggest_ui, dpad_reach, critical_path |
| `LedgerUI.lua` | Ledger window on `Widgets.ListWindow`: debts, Mark paid (two presses), Part paid per row (`MailworthyLedgerPart<i>`, - / + `...PartLess<i>` / `...PartMore<i>`, two presses), Export log; pager on the bottom row | `LedgerUI.Show`, `Export` | ledger |
| `LocksUI.lua` | Locked items window on `Widgets.ListWindow`, with Unlock / Lock | `LocksUI.Show`, `Refresh` | locks_ui |
| `PinsUI.lua` | Pinned items window (`/mw pins`, Settings > Bags and more > "Pinned items (N)..."), built like LocksUI: rows with BA / BH / V and what the bags hold, Unpin (undo: Pin until it closes), none while `Mailer.Busy()`; listens to `Pins.OnChanged`, `Mailer.OnChanged`, `BAG_UPDATE_DELAYED` | `PinsUI.Show`, `Refresh`, `RefreshIfShown`, `Frame`, `List`, `ButtonText` | pins_ui, dpad_reach |
| `PinWarning.lua` | One-time warning when a BA pin takes an item a profession uses (on `Widgets.Shell`; Settings > Bags and more > "Pin warning" turns it back on) | `PinWarning.Check`, `Show` | pin_mode |
| `MinimapButton.lua` | Minimap button (Settings; Trip line in the tooltip) | `MinimapButton.Create`, `Refresh` | trip |
| `MailWindow.lua` | **The Mailworthy window** at the mailbox: frame, Create, Layout, Refresh (one fill per block), Show, events; the other `Mail*.lua` files add to the same `ns.MailWindow` table and share state on `MailWindow.shared` (internal); **Setup** in its title bar (`MailworthyMailSetup` → `SetupUI.Toggle`); folds (`Widgets.Fold`, remembered: the Send tab opening by itself brings up its bar; `Toggle` on a folded window opens it as it was) | `MailWindow.Show(tab, keep, auto)` (shown unfolded, it calls `Suggest.MailboxOpened`) / `Toggle/Refresh/RefreshIfShown`, `Result`, `Frame`, `FoldText`, `FoldLine` (pure) | mail_window, ux_views, fold |
| `MailTooltip.lua` | Row tooltips and the pick lines (mouse and the controller's highlight) | `MailWindow.TooltipLines` (third value: the Square line), `PickLines`, `InstallTooltip`, `TipPlaces` (pure: where a board row's tooltip and the game's comparisons stand, outside the window), `InstallCompare` | mail_window, board_docks |
| `MailRows.lua` | Mailing and Staying rows, their pick buttons (not D-pad stops: `Nav.Skip`), pagers, Square on a row; a suggestion's rows lit; the row **switch**: a segment per state (`MailworthyMailPick<i>`, `...S2`-`S4`; the lit one is where it goes), `choose` → `Routes.Choose` | (five segments since 2026-12-10: `SEGMENTS`; the "AH spike" chip, `CHIPS.spike`) `MailWindow.ChipRoom` (a Mailing row's chip and name widths), `HintShown`, `GainText` (a row's gain; "up to" on a long shot), `ChipFor`, `PadPick`, `RowFor`, `PickFor`, `HasPick` (choices or a bank-here row's Alt), `StayReason`, `WhyKept`, `RowLit`; `S.LightRows` (internal), `PickFor(itemID, state)` (a state's segment; without one, the next state's), `PickText(itemID)` (the lit segment), `SegmentStates`, `SegmentText`, `SEGMENTS` | mail_window, dpad_reach, suggest |
| `MailFlip.lua` | The mail window's flip line under the lists (`Widgets.FlipLine`, FlipLine.lua): what was saved, **All <profession>: Alt / Here** (`MailworthyMailFlipAll` → `Config.SetProfessionMode`), **Undo** (`MailworthyMailFlipUndo`); until the window hides | `MailWindow.Flip`, `FlipText`, `FlipWhere`, `FlipAllText` (pure, the Widgets ones), `FlipAll`, `FlipUndo`; `S.SetFlip`, `S.CreateFlip`, `S.FillFlip`, `S.LayoutFlip` (internal) | bank_where, critical_path, dpad_reach |
| `MailRecipients.lua` | The "To:" lines and their buttons, Return to sender | `MailWindow.Recipients`, `ToggleReturns` | mail_window, returns |
| `MailBanners.lua` | One helper for the mail window's notices (a label and 0-2 buttons): the **setup** notice (`MailworthyMailSetupStart`, `MailworthyMailSetupNot`) while `SetupUI.Wanted()`, the **question about a barely trained profession** (2026-12-24, switch `askProfession`: "First Aid is at 5. Leveling it here?" with `MailworthyMailAskHere` / `...Alt` / `...Off`, for one at `SetupUI.LOW_SKILL` or below, on Here, never set and keeping something in the bags; the answer is `Config.SetProfessionMode`, one at a time), the stale one, and the owed one on **one line** (2026-11-29; it was three rows): "You owe Bob 1g 49s", a small pay-back meter (paid back so far, a lighter part for what this Send would pay that player), "Send pays 70s", then Ideas (MailIdeas) and Ledger... (`MailworthyMailLedger`; its tooltip is the whole sentence: `OwedTip`). Mark part paid is only in the ledger window (LedgerUI); ; the **held** one (2026-12-24, `Held.lua`): "Holding 3 stacks for Androl and Cid" with the toggle **Send back** (`MailworthyMailSendBack`); hands over to the suggestions | `MailWindow.AskProfession(result)`, `AskText` (pure), `AnswerProfession(mode)`, `HeldCounts` / `HeldText` (pure), `ToggleSendBack`, `OwedText`, `OwedTip`, `SendShare` / `MeterText` / `PaysText` (pure), `MeterLine` | mail_window, ask_profession, payback, dpad_reach, critical_path |
| `MailSuggestions.lua` | The suggested bindings block: one line for one suggestion, else a heading (Fold `MailworthyMailSuggestFold`, More `...SuggestMore`, Not now `...SuggestNotNow`) over up to three rows, each While grouped / This visit (`MailworthyMailOfferVisit[n]`), Bind (`...OfferBind[n]`), Not for (`...OfferNot[n]`); a row's buttons light its list rows (mouse, `Nav.OnSelect`); never a price | `MailWindow.Offer`, `Suggestions`, `OfferText` / `SuggestHeadText` / `ShortText` (pure), `AcceptOffer`, `DeclineOffer` | suggest, mail_window, critical_path, dpad_reach |
| `MailIdeas.lua` | The payback ideas: an **Ideas (N)** button on the owed notice's line (`MailworthyMailIdeas`, lit while open, remembered: `MailworthyDB.ideasOpen`; folded until pressed since 2026-11-29) that opens a line saying whose they are and up to three rows, each the idea's line and Not for <name> (`MailworthyMailIdeaNot<i>`) | `MailWindow.Ideas`, `IdeaText` (pure) | paybacks, dpad_reach |
| `MailBindings.lua` | The bindings block (Skip once; Remove asks "Sure?": `Widgets.ConfirmButton`) | (internal) | mail_window, routes |
| `MailTotals.lua` | Total box, receipt, postage text | `MailWindow.TotalText`, `NoAltText`, `EmptyText`, `PostageText` | mail_window |
| `MailSend.lua` | **Previewed = sent**: the Send button's state and text, the re-scan compare, Send (nothing from a folded window: `Widgets.Folded`), Stop; the button row's **Bags** button (`MailworthyMailBags`: the game's `ToggleAllBags` on a press, mouse and keyboard only: never with the controller UI on; switch `bagsButton`) | `MailWindow.SendState`, `SendText`, `SendTip` / `SendTipText` (Send's tooltip, the board's too), `Changed`, `Send`, `Stop`, `CanToggleBags`, `ToggleBags` | mail_window, critical_path |
| `MailTabs.lua` | The tab watcher (`MailworthyTabWatcher`): follows the Send Mail tab, auto-open, empty-list recheck | `MailWindow.OnInbox`, `CheckTab`, `AutoOpen` | mail_window |
| `BoardModel.lua` | The Leather board's layout, **pure**: a scan in; the boards (the bank alt, then each player; at a vendor or a bank its one board), the shelves, their rows, columns, pages and widths out; each verdict's place and short reason | `BoardModel.Build`, `Dock` / `DockLayout` / `DockLanes` / `DockWidths` / `DockLine` / `DockUnder`, `PlaceOf`, `PlaceOfMove`, `PersonKey`, `Layout`, `ShelvesAt`, `ShelfLayout`, `Columns`, `Across`, `PageOf`, `NamesOn`, `Widths`, `OpenLayout` / `OpenRows` / `OpenWidth`, `Share`, `Page`, `Tag`, `Why`, `Short`, `Line`, `Under`, `Worth` | board_model |
| `Board.lua` | **The Leather board** (beta, switch `leatherBoard`; docs/BOARD-PLAN.md): the other face of the mail window, the vendor dock and the bank dock. One set of frames made at login, standing in the window (`AddHost`) that opened last, beside that list's container; draws `BoardModel`'s answer with Forever's own art (`Atlas`: a plain colour where the client has none); List / Board (`MailworthyDB.mailView`, one choice for the three); its Send is `UI.Send`'s, its texts the list's; the page buttons (the boards' names who is next) and the mouse wheel; the board with nothing to do. State shared with the other `Board*.lua` files on `Board.shared` | `Board.Available`, `Wanted(place)`, `Chosen`, `Showing`, `Choose(on)`, `AddHost`, `Host`, `Window`, `Place`, `Docked`, `View(on, place)`, `Create`, `Fill`, `Draw`, `Texts`, `Refresh`, `Dismiss`, `Busy`, `Skip` / `CanSkip`, `TurnBoards`, `MoreText`, `CalmText`, `NoteText`, `RowText` (pure texts), `PlaceAt`, `Frame`, `SendButton`, `PlaceSwitch`, `Timed`, `ReportLines` | board, board_fly, dpad_reach, critical_path |
| `BoardCarry.lua` | An item in hand on the board: picked up by its arrows, a drag or Square, put on a place (a cover over each board and shelf, a button per player without one) by a press, a drop or Cross; the line under the boards (what was moved, Undo, Always); held over the boards' page button it turns the page; what Square, Triangle and Circle do there | `Board.PickUp`, `Drop`, `DropUnderMouse`, `Cancel`, `Carrying`, `MoveTo`, `MoveMany`, `MoveSelected`, `Refusal`, `Reaches`, `Follow`, `Focus`, `NextPlace`, `Undo`, `PadSquare`, `PadTriangle`, `PadCircle`, `MoveLine`, `MovedText` | board, dpad_reach, critical_path |
| `BoardNotes.lua` | The line at the top of the board: what waits for an answer, one at a time with its own buttons (the list's notices, suggestions, ideas and the learned question), else how the board is used | `Board.CreateNotes`, `DrawNotes`, `HelpText` | board, dpad_reach |
| `BoardSelect.lua` | Several items picked, to move or lock together: Ctrl / Shift and a click, a board's picture, **Select**, holding Cross (`PadKey.lua`); decides nothing about mail | `Board.Select`, `SelectTo`, `SelectAll`, `Unselect`, `Selected`, `Picked`, `PressItem`, `PressPicture`, `ToggleSelecting`, `LockSelected`, `PadHold`, `CanHold`, `WhyFixed`, `Kinds` / `KindOf` | board_select, dpad_reach, critical_path |
| `BoardAlways.lua` | After a move: Always (`Moves.AlwaysOffer`; asks which of two), All <profession> (N), and the question after three visits (`Habits.Question`); all of the Bank shelf to the bank alt at one press (2026-12-28; its button is `B.toAlt`, placed by `placeToAlt` in `Board.lua`) | `Board.Bankable`, `AllToAlt`, `AllToAltText` (pure), `AllToAltTip`, `Board.Always`, `Offer`, `MoveRest`, `MovedMany`, `Questions`, `UnlessRuled` | one_item, habits, critical_path |
| `BoardPop.lua` | The one panel over the boards: a player's bindings with Skip and Remove, the guild rules' switch (the cog), the payback ideas; the D-pad stays in it | `Board.Pop`, `Close`, `Popped`, `OnPop`, `DrawPop` | board, dpad_reach |
| `BoardOpen.lua` | One board large, or two side by side, the others a rail of small ones (a press on a picture, L3) | `Board.Open`, `Opened`, `ShowAll`, `OpenWidth`, `PadOpen`, `DrawOpen` | board_open, dpad_reach |
| `BoardFly.lua` | What moves (switch `boardMotion`): an item glides to its new board, a run's items fly to who gets them and are faint once gone; twelve pictures made at login, the game's own animation groups; nothing waits for one | `Board.Spots` / `Glide` (around a redraw), `Went(key, stacks)` (each mail: `Mailer.OnMail`; each stack: `Board.RunMoved`), `Gone(item)`, `KeyFor`, `SendingPage`, `Motion`, `Land` | board_fly |
| `BoardDocks.lua` | The board at the vendor and at the bank: its one board with a Sell or Bank button per item, the big Vendor all / Deposit all (`Vendor.Run`, `BankDock.Run`), the shelves for the rest | `Board.ListFrame`, `AddDock`, `DrawDock`, `RunMoved(place, stack)`, `Ready`, `RoomBeside`, `PadDocked` | board_docks, dpad_reach, critical_path |
| `BoardStored.lua` | The column **In this bank** at the bank alt's bank: a section per character with Send all back, a row per item with Send back or Take out, "Not from your characters" last; beside the bank's own board, or under it where the screen has no room (`Model.StoredWidths`, `StoredLayout`); no place to drop things | `Board.CreateStored`, `StoredNeed`, `StoredNote` (pure), `FillStored`, `DrawStored`, `ClearStored`, `StoredMoved(entry, back)`, `StoredTip`, `StoredRow(itemID, to)`, `StoredHead(name)` | stored, dpad_reach, critical_path |
| `BankAlt.lua` | Bag tag verdicts and their decorator, tooltip lines (for the bag slot hovered when the tooltip's owner is a bag button, its `GetBagID` / `GetID` read only: stacks of one item can have different places), legend, summary window; its cache listens to `Bags.OnInputsChanged` | `BankAlt.Verdict` (alias of `Valuation.Verdict`), `Tag`, `Decorate`, `Refresh/Redraw/Invalidate`, `Stamp` (a number per scan), `Waiting`, `TooltipLines(item, record, settings, mode)`, `ReportLines`, `LegendText`, `TagShown`, `AnchorTag`, `ShowWindow` | bank_alt |
| `Vendor.lua` | **The vendor dock** beside the merchant (2026-12-02): the items tagged V with what the vendor pays and why, a row press keeps the item (2026-12-06, as a mail row's: a Mailworthy lock; what was kept this visit listed under Kept, where a press puts it back) and the row's **Sell** button (`MailworthyVendorRow<i>Sell`) sells that one (before: a Sell \| Keep switch, and the row press sold); a **soulbound item a vendor buys** (tagged V) is listed under its own heading, Soulbound, with its row's Sell button like any row (2026-12-10, pick 5C: before, only once vendor-pinned); what is tagged V and still not listed (one another player mailed, one no vendor buys) is named under the list with why (`Unlisted` in `Items`, `UnlistedText`), and in `/mw report`; Vendor all sells every listed stack, the soulbound ones too (re-checked), asking once when the run has a soulbound item or would push stacks out of the Buyback tab (the second press sells what the question named; a list that changes takes it back); refreshed on `Locks.OnChanged`. Anchored to the merchant window (`Host`: `MerchantFrame` while visible; `Widgets.Docker`: on its right, on its left when the right has no room, at the screen's edge with room on neither side), followed at every refresh and twice after `MERCHANT_SHOW` (the next frame, then `SETTLE` later): the game shows `MerchantFrame` from another event, so with no window yet at `MERCHANT_SHOW` the dock waits for it and opens docked (after `SETTLE` without one: in the middle, as before) | `Vendor.Toggle` (a folded dock: opens it), `Host`, `FoldText` / `FoldLine` (its folded line), `ReportLines` (`/mw report`: the merchant window as the dock sees it, where the dock was last put, the last merchant visit's line, each V-tagged item not listed with why), `OpenDecision(s)` (pure: does it open by itself, and why in words) / `VisitText(items, did)` (pure) / `LastVisit()` (the line every merchant opening leaves in the log, `[vendor] merchant visit N: 3 stacks to sell, 1 tagged V not listed: opened`, kept with its counts by every later line of that visit, and a `MERCHANT_CLOSED` that the merchant window outlives by a frame; 2026-12-10: words only, it decides nothing), `Items` (`sell` / `soulbound` / `kept` / `unlisted` = { item, why }: `OWED`, `NO_PRICE`, `OTHER`; `notLoaded` = items with no verdict yet), `All(items)` (pure: what Vendor all sells, `sell` then `soulbound`), `UnlistedText` (pure), `UNLISTED_WORDS`, `Stacks`, `StacksOf` / `Signature` / `Columns` / `Total` / `PastBuyback` / `RunText` / `AllText` / `ConfirmText` / `WhyText` / `RowTip` / `ButtonText` (pure), `Buyback` (`GetNumBuybackItems`), `StillThere` (`Bags.StillThere` with the vendor's words: never the ranged weapon's ammo, a conjured item or one another player mailed here), `Sell`, `AtMerchant`; for specs `Listed`, `RowFor`, `Text`, `StatusText`; `BUYBACK`, `ROWS`, `GAP`, `SETTLE` | vendor, recheck, dpad_reach, fold |
| `BankDock.lua` | **The bank dock**: a window beside the bank listing the bag items tagged BH (rows with a Here / Alt switch: `Routes.Choose`; a row press keeps the item in the bags, 2026-12-06: a Mailworthy lock, listed under Kept this visit, where a press puts it back; the row's **Bank** button, `MailworthyBankRow<i>Bank`, banks that one, as a row press did before), what was flipped to the bank alt, the flip line (`Widgets.FlipLine`) and **Deposit all** (one stack every `INTERVAL`, each through `Blocker`, `Bags.StillThere` and the game's own allow check; a stack still in its slot afterwards stops the run); opens with the bank when there is something to list; a button under `BankFrame`; **Setup** in its title bar (`MailworthyBankSetup`). The bank window it sits beside and that `Blocker` needs shown is `Host`: `BankFrame` when visible, else a bag addon's own bank window (`BagAddons.BankView`, switch `bagAddonBank`), else `BankFrame` shown out of sight; the dock is anchored to it (`Widgets.Docker`: on its right past the page tabs, on its left when the right has no room, at the screen's edge with room on neither side), and the dock and the button follow it at every refresh and twice after `BANKFRAME_OPENED` (the button only anchored under an addon's window, on `UIParent`, back under `BankFrame` at close) | `BankDock.Toggle` (a folded dock: opens it), `FoldText` / `FoldLine`, `Host`, `Items` (`here` / `alt` / `kept`), `RowFor(itemID, "here" / "alt" / "bank")`, `Stacks`, `Kind`, `Deposit`, `Blocker`, `AtBank`, `Busy` (a deposit or a take-out going), `Stop` (either), `Tabs` (the bank's bags), `FreeSlots`, `StillThere`, `CanSwitch`, `RowFor`, `Listed`, `Refresh`, `ReportLines`, pure texts (`ButtonText`, `DepositText`, `RunText`, `WhyText`, `RowTip`) | bank_dock, dpad_reach, padkey, fold |
| `BagAddons.lua` | Tags + glow in Baganator, Bagnon, ArkInventory, BetterBags, ControllerForever; the bank window each shows in place of `BankFrame` (read only; not proof of a bank) | `BagAddons.Install*`, `On`, `RefreshAll`, `BankView`, `ReportLines` | bag_addons, bank_dock |
| `AuctionatorTags.lua` | Tags on Auctionator's Selling tab item buttons | `AuctionatorTags.Install`, `OnSetItemInfo`, `RefreshAll` | auctionator_tags |
| `Report.lua` | `/mw report`; the shared copy box (`/mw scan`, ledger export); AH invoice cut | `Report.Open`, `Build`, `Show(text, heading, opener)` (beside the window that asked, else the middle of the screen) | report |

### 3.1 Building and changing a window

The rules are in AGENTS.md "Windows and labels"; this is where each one lives in the code.

| Need | Use | Where it is used |
|---|---|---|
| Folding a window to its title bar | built into `Widgets.Window` (so `Shell` and `ListWindow` too): nothing to add for the `-`, the bar, Escape or R3. Give `Shell` a `summary()` (the bar's one line), a `busy()` when the window runs something (no fold then, and call `Widgets.FoldSync` where the run's state is drawn), `remember = true` only for a window that opens by itself (its opening-by-itself path then calls `Widgets.ShowFolded` when `Widgets.FoldRemembered`, its closing-with-its-host path `Widgets.Close`, its Toggle `Widgets.Unfold` first, a `padBack()` saying whether the controller's key for it is there, and its run refusing a folded window: `Widgets.Folded`); `fold = false` for a window that only asks a question | every window; `remember`: the mail window, the bank dock, the vendor dock; `fold = false`: the pin warning |
| A window (title, sub line, legend, Done, placed beside its opener) | `Widgets.Shell` | Settings, Mail routing, Setup, the bank dock, the vendor dock, the pin warning, the bank alt summary |
| A paged list of rows with an empty line and a bottom row | `Widgets.ListWindow` | Locked items, Pinned items, Mail ledger, Suggested bindings |
| One window, several views | `Widgets.Views` | Settings, Mail routing, Setup |
| A button whose text fits whatever the font | `Widgets.Button` (after each `SetText`, `Widgets.Fit`: the small font, then cut) for a fixed place with a fixed label; `Widgets.AutoGrow(button)` for a label that names a player or carries a count (it grows instead of being cut; place its neighbours with `Widgets.WidthOf`); `Widgets.Grow(button, least)` for a switch's segments | every button; "Not for <name>", "Ideas (3)", "More (2/3)", "Ledger...", "Mail routing...", "All <profession>: Here"; the rows' switch segments (`MailRows`, `BankDock`) |
| A label's own width | `Widgets.LabelWidth(fontString)` (nil where the client can't measure: keep a default) | the owed line (`MailBanners`), a row's chip (`MailRows`) |
| What sits under a label that may wrap | `Widgets.Under(fontString, y, least, gap)` (`TextHeight`; where the client can't measure, the gap the code had) | the mail window's total line, idea rows and suggestion rows; a binding's cap line; the vendor dock's lines and buttons; Settings' version line; Setup's profession notes; the pin warning's buttons |
| A button under one of Blizzard's windows | created on UIParent, then parented; `Widgets.FitHost(button, least)` sizes it to its text | the Mailworthy button at the mailbox, "Mailworthy: sell V" at a merchant, "Mailworthy: bank" at the bank |
| A list row with a name and a status | `Widgets.NameAndStatus(win, row, name, status, y, buttonWidth)` | Locked items, Pinned items |
| Room for a grown chip or switch in a row | from the flexible column, which keeps a least: `MailWindow.ChipRoom` | Mailing rows |
| A choice between places (Me / Here / Alt / Friend / Guild) | the segmented switch: `MailRows` `createSwitch` / `fillSwitch` / `placeSwitch` → `Routes.Choose`; the dock's two segments; both placed by `Widgets.PlaceSegments` | Mailing and Staying rows, the bank dock's rows |
| A toggle that is on | `Widgets.SetToggled` (green fill) | Return to sender, Guild rules, every switch segment |
| A press that destroys something | `Widgets.ConfirmButton` ("Sure?" for 3 s; with `needs`, only when it must ask) | Remove (a binding), Forget (a character), Publish to guild, the vendor dock's Vendor all past the Buyback tab |
| An explanation | `Widgets.Tip(button, title, text)`: mouse-over and the controller's highlight | every button that needs one |
| A pager | `Widgets.Pager` / `PagerBack` ("<" and "2/5  >") | every list |
| Beside the window that opened it | `Widgets.PlaceBeside` (right, left, else over it; first `Unanchor`) | every window opened from another of ours |
| Docked to a Blizzard or bag-addon window | anchored to it, never parented into its frame: `Widgets.Docker(frame, rightGap, leftGap)`, `Place(host)` when the window is shown and `Follow(host)` at every refresh (right, else left, else the screen's edge; a host that comes up after the game's event, or another window in its place, gets the dock put beside it); the module's `Host()` names the window. `MailWindow.Show` places itself right of `MailFrame` | the bank dock (`BankDock.Host`), the vendor dock (`Vendor.Host`); the mail window |
| Controller reach | `Nav.Attach(frame)`; `Nav.Skip(button)` for a mouse-only button; a walk in `spec/dpad_reach_spec.lua` for every view | every window |
| A Blizzard call from a button | under `pcall`, behind a `/mw feature` switch, never with the controller UI on when it would run Blizzard's controller code (`MailWindow.CanToggleBags`); listed in section 6 and in README "Beta unknowns" until seen in game | the Bags button |
| A row of the board | `B.plain` (the whole card is the press; listed in `spec/guard_rails_spec.lua`); its buttons are `Widgets.Button`s | the Leather board |

Widths today: the mail window 640 (`MailWindow.shared.WIDTH`), the bank dock 580. The mail window as a
Leather board: 764 with two columns, 914 with three, wider for the names in it up to the room beside the
mailbox (`BoardModel.Widths`, `measure` in `Board.lua`), never narrower again until it closes. A window whose
text doesn't fit gets wider before anything is cut.

## 4. Data flows

### 4.1 A mailbox visit (preview, then send)

1. **Open.** `MAIL_SHOW` resets per-visit state in several modules (`Mailer`, `Conjured.Forget`, `ClassSkills.Forget`, `Recipes.Forget`,
   `Report`, `Trip`, `Stale`, `Comms`). `MailWindow`'s tab watcher (`MailworthyTabWatcher`,
   `OnUpdate` every 0.2 s: `FollowTab`, `AutoOpen`, `CheckTab`, `RecheckEmpty`) opens the
   window when the Send Mail tab appears (switch `autoOpen`; on the bank alt also
   `bankAltMail`). The `MailButton` or Triangle (`PadKey` "mail" set) calls
   `MailWindow.Toggle`. Mailworthy never switches mail tabs itself.
2. **Scan.** `MailWindow.Refresh` calls `Bags.Evaluate(Bags.CurrentSettings())`:
   - `Bags.Slots` (bags 0..`LastBag`, reagent bag included) then `Bags.Group` (per link +
     bound + in use).
   - Per item, the local `value(item)` gathers facts (`Locks.IsItemLocked`,
     `Pins.Effective`, `Quests.For`, `Conjured.Is`, `Recipes.Known` (recipes only: `item.known`), `Classes.Of`, `BestKeep.InBags` (once per scan over every bag group: `item.best` for the best bandage, healing potion and mana potion this character can use), `ClassSkills.Of` (`item.classSkill`, `item.ownSkill`; read only on a rogue or mage, or with a binding for that class; a kind of lockbox, `ClassSkills.Count` over `ctx.groups`: `classSkill` only while every box is known locked, `ownSkill` while any is locked or unknown), `ClassSkills.ReagentSpell` (`item.ownReagent`: one of this character's class's reagents, by item ID), `Prices.Vendor`,
     `Prices.Lookup` when `Prices.Source()` is set, `Auctions.For` (`item.auctions`: this account's own sold and expired auctions of it)), then:
     (a spare bag: `planBags` first, once per scan over every plain bag in the bags, `HandDown.Plan`; each share of a group's
     stacks, one that stays, one for an alt, the rest, is a row of its own, `Bags.Part` with `item.handDown`)
     (a consumable while `Food.On`: `Food.Fact` with `Food.Who`, read once per scan, sets `item.food`)
     `Valuation.Evaluate` (section 4.2) → `Routes.Divert` (section 4.3) → a food's own character (`Food.Result`, below) → `Routes.Choices` (plus a payback: `Paybacks.ChoiceFor`, once per scan `Paybacks.Targets`)
     and the row pick (`Routes.Picked` → `Routes.Force`, or a bank-here row's Alt: `Routes.AltOffered` →
     `Routes.ToBankAlt`; `item.bankHere`, `item.alt`), the side saved for this character
     (`BankWhere.Get` → `item.where`; `Routes.BankBase` → `item.bankRow`, `item.bankFor`: a saved Here on a
     material its profession mails makes `Routes.ToBankHere` the item's own verdict before `Routes.Divert`,
     a saved Alt is applied like the pick, after it) → `settings.hold` (no bank alt,
     or skipped for the visit: the bank alt's share stays) → `Bags.ApplySendSwitches` (the
     Send A/D/B/V switches; never on a pin or an Alt).
   - With the Leather board on, the player's move for the item (`Moves.For`) replaces the verdict last, after the row
     pick, through `Moves.Apply` (`Moves.Refused` first); `item.own` is the item's own verdict, `item.ruled` the one it
     had before the move. The end of the scan forgets the moves of items gone from the bags (`Moves.Prune`).
   - Held for another character: `settings.held = Held.Current()`; `takeHeld`, before everything else about an
     item, files its held stacks (`Held.Split`): kept (`Held.Keep`), or mailed to their owner while
     `settings.sendBack` (`Held.Result`) or Return to sender (`Returns.Result`; not owed there twice) is on. Never a
     hard keep, an unmailable item, a vendor pin or a released one; what is left over (`ctx.free`) is valued as usual.
     On the bank alt, what was sent there to be sold (`Held.SplitSale`) is a group of its own (`forSale`, its own
     `pickKey`): `decide` gives it `Held.Sale` and leaves out `Routes.Divert`, the food's own character and Hand down.
   - Return to sender: when `Returns.On()`, `settings.returns = Returns.Current()`; an item
     that is not a hard keep is split by `Returns.Split` into whole stacks per sender
     (`Returns.Result`, no row pick); the rest is valued as usual.
   - Each item is filed into `mail`, `keep` or `unmailable`; totals per recipient
     (`totals.byRecipient`, bank alt first as `""`), mails = stacks / 12 rounded up.
3. **Preview.** The window draws "To:" lines for every recipient (`UI.Recipients`), binding
   rows (`Routes.List`), Mailing rows with a chip each ("to X", "back to X", route chip),
   Staying rows with the reason, the total, and the Send button labelled with the
   recipients (`UI.SendText`). With the Leather board showing (`Board.View`) the same scan is drawn as a board per
   recipient and a shelf per place an item stays in; the list's widgets are filled as well, but hidden.
4. **Send.** `UI.Send` keeps the shown list, re-scans, and runs
   `UI.Changed(shown, fresh, ...)`; any change of recipient, a Staying item now mailed, or a
   changed count aborts with "Not sent: ...". Otherwise
   `Mailer.Start(result.mail, Config.BankAlt(), settings)`:
   - `Mailer.Plan` groups the previewed slots by recipient (bank alt first), 12 stacks a
     mail; `Mailer.Blocker` refuses (already running, a binding naming this character, a
     bank-alt mail with no bank alt, combat, Send Mail tab hidden, a client without `HasSendMailItem`, postage short: `Mailer.Short`, which keeps `Mailer.RESERVE` = 5s on the character).
   - `sendNext(i)`: `ClearSendMail`; each stack must pass `Mailer.StillThere` before
     `C_Container.UseContainerItem`; failures are skipped and listed as stayed.
   - `sendMail(i)`: the tab must carry exactly the stacks this mail attached (`Mailer.Mismatch`: used slots by `HasSendMailItem`, and by a name or item ID from `GetSendMailItem`; each one of the mail's stacks by item ID, count and, where `GetSendMailItemLink` gives the slot's link, `Mailer.Variant`, each once; an unreadable slot, a raising `HasSendMailItem` and stacks gone from the tab count as wrong; only a mail that attached nothing is skipped), `SetSendMailCOD(0)`, `SetSendMailMoney(0)`,
     postage check (`GetSendMailPrice` + `Mailer.RESERVE` against `GetMoney`, `Mailer.Affords`), `SendMail(to, subject, body)` (body: `FirstMail.Body`, Mailworthy's note in the first mail to a player who isn't one of this account's, else ""; `Mailer.Subject`: numbered among the mails to that recipient only, "Mailworthy 2/3", plain "Mailworthy" for one; a binding's adds what it carries, a return "returned to you"), 10 s watchdog.
   - `MAIL_SEND_SUCCESS`: credit (`MailworthyDB.mailed`, `FirstMail.Remember`, `Contributions.Tag/Count`,
     `Ledger.RecordSent` with exactly what was attached), then the next mail.
   - Stops on `MAIL_FAILED`, `MAIL_CLOSED`, `PLAYER_REGEN_DISABLED`, tab hidden, timeout,
     attachment mismatch, postage short, the player's Stop (`Mailer.RequestStop`). The receipt
     goes to `Mailer.OnSent` listeners (BankAlt redraw, chat line).
5. **Close.** `MAIL_CLOSED` clears the per-visit state: `Routes` (skip once, row picks, "This visit" bindings),
   `Suggest` (Not now),
   `Moves` (all but those to the vendor and the bank), `Returns` and `Held` (toggles off), `Bags` (bank alt skip), `Mailer.Stop`, `Ledger` (commit pending
   takes), `Contributions.Share`, `Border.RefreshAll`, `Trip`.

While `Mailer.Busy()`, anything that would change the list is refused (`Pins.Toggle`,
`Pins.SetMode`, `LocksUI`, `PinWarning` Unpin, MailWindow actions), so what goes out is
what was previewed.

### 4.2 The decision rule: `Valuation.Evaluate(item, price, settings)`

Checks in order (each returns a keep or mail verdict with a reason string; full detail in
PLAN.md "Decision rule"):

1. Hard keeps: locked, vendor pin (keep, tagged V), soulbound, quest item, conjured,
   "a quest needs it", in use, profession tool, the ranged weapon's ammo (`Valuation.IsAmmo` →
   `Ammo.Is`).
2. Pins: item info not loaded yet; bank here (BH); bank pin (mail to the bank alt, route
   `bank`, unless the price call failed).
3. Profession keep ("your X needs it", `ProfessionKeep` / `NeededBy` with tiers and
   `TierCheck` findings); with `matsToBankAlt` it mails to the bank alt instead.
   Then a class skill's item or a class's reagent (`item.ownSkill` / `item.ownReagent`), and then
   **the best bandage or potion** this character can use (`item.best`, `BestKeep.InBags`): kind `best`,
   "the best bandage you can use (First Aid 225)", every stack, no hard keep and no tag (item data not
   loaded: `notLoaded`). Then **a spare bag this character could put on** (`item.handDown.keep`,
   `HandDown.Plan`): kind `spareBag`, "bigger than your 10-slot bag", no hard keep and no tag (a bag whose size isn't loaded: `notLoaded`). Then **a buffed
   food this character is the best of its account for** (`item.food.keep`, `Food.Plan`): kind `food`, "your
   Protection warrior eats it" / "you have your highest Fishing (225)", no hard keep and no tag.
4. Local `evaluate`: no price source → whites and `Valuation.STAPLES` mail as `common`,
   the rest stays; `price.failed` → stays; no current price → step 5; vendor trash
   (`Valuation.IsVendorTrash`: grey with a sell price) → stays (kind `trash`, tagged V) whatever
   its auction price; else AH net vs disenchant net vs threshold
   (`Valuation.Threshold`, `MinGain`, `BankReason`), mail `ah` / `de` / `bank`, or
   "not worth it"; before that last one, a **long shot** (`Valuation.LongShot`: the median lowered the
   price, the last scan is a day old at most, and an estimated chance of selling there (the spike's
   height, the days of history that reached it, the units listed) times the gain less the deposit,
   less the postage, clears the threshold): mail `ah` with `longShot = { unit, last, chance, expected,
   gain, cost, median, days, seen, of, listed, atMedian, sells, moved }` and no `gain`.
   With TradeSkillMaster's numbers on the price (`price.tsm`, `Valuation.TSM`): its market value
   caps the unit price like the median (`tsmCap`), its sale rate replaces the half of the deposit
   that is counted (`Valuation.DepositShare`, `saleRate`), and in a long shot the sale rate is the
   chance at the usual price and the market value says leftover listing or moved market.
   With this account's own auctions of the item (`item.auctions`, `Valuation.Own`: 3 or more finished in
   30 days; chance = (sold + 1) / (sold + expired + 2), TSM's sale rate as the starting guess when it has
   one): `ahNet` is what a listing is expected to bring, vendor + chance x (sale - vendor) - (1 - chance)
   x deposit - postage, and the long shot counts that chance at the usual price. `r.own` = { chance, sold,
   expired, prior, usual (the figures without it) }; `own.used` when `ahNet` and `depositCounted` are the
   history's (only when lower than the rule's own: it never raises an item); `own.turned` when that alone took it under the
   minimum gain (the keep's reason adds "0 of your 3 auctions sold"), `own.spared` when it would have
   but the item sold at least as often as the starting guess (the rule's own figures stand).
5. `Valuation.Unpriced` (no AH price, or older than `maxAgeDays`): failed stays, grey stays,
   staples mail, otherwise route `noprice` (the bank alt).
6. Disenchant-here override for an Enchanting character (`DisenchantsHere`).

The verdict (`item.result`) carries `action`, `route`, `reason`, `gain` (nil on a long shot: `longShot.gain`
is what it brings if it sells; `Bags` totals it apart as `longShots` / `longGain`), `postage`,
`threshold`, pin and keep flags (`pinned`, `vendorPin`, `neededBy`, `best`, `spareBag`, `food`, `deHere`, `failed`, ...);
`Routes.Force`, `HandDown.Result`, `Food.Result` and `Returns.Result` add `to`, `what`, `guild`, `key` (`HandDown.Result`: `handDown`; `Food.Result`: `food`).

### 4.3 Bindings: `Routes.Divert(item, verdict, price, settings, routes)`

1. `Routes.Divertible`: never a hard keep (`Valuation.HardKeep`: a kind flagged `hard`), a pin, a failed price
   call or a verdict kept for this character.
2. `verdict.neededBy` (this character's own profession keep, or its class skill's:
   `item.ownSkill`, or its class's reagent: `item.ownReagent`) wins: me first.
   `verdict.best` (the best bandage or potion this character can use, `BestKeep`) the same: once the
   winning binding is known, it takes the item only when its recipient `Routes.IsMe` (then `forMe`, and no
   pick moves it); a Healing potions or Mana potions binding gets the lower ones. `verdict.spareBag` (a
   spare bag that stays, `HandDown`): no binding takes it. `verdict.food` (a food this character eats,
   `Food`): like `verdict.best`, only a binding whose recipient `Routes.IsMe` takes it (`forMe`).
3. `Routes.Units` (unit price; the cap price takes the higher of auction and vendor for
   gear).
4. Each binding from `Routes.Active()` (personal, account, short-lived, then `Guild.Rules`) that
   `Routes.Matches` (profession materials by tier, recipes via
   `Valuation.RecipeProfession`, class items with `Routes.ClassPriced`, a class skill's items
   (`Routes.SkillItem`: lockboxes, Comprehension scrolls) without it, a potions binding's healing or
   mana potions (`Potions.Takes` with the binding's kind and `toClass`) without it too, a food binding's
   foods (`item.food` and `Food.TierFor`; of several food bindings only the best-fitting tier stays in
   `Routes.Takers`, the player's own and the guild's rules apart, so an own binding goes before a guild
   rule that fits better) the same; a guild food or potion rule only through `Routes.GuildFits` (its
   member's level and class from the roster, set by `Routes.Active`; `Divert`'s fifth return names the
   rule that left the item off for its level, `result.levelOff`); a recipe this character
   already knows, `item.known`, never matches a binding whose recipient `Routes.IsMe`); the winner by
   `Routes.Order`: character, then account (and a short-lived one), then guild; lower known skill first, except
   between this account's own characters bound for one profession (`own`, `Routes.Active`): the highest skill that
   still needs it, the group placed by its lowest skill.
5. At or above the cap → the normal rule. `Routes.GearBeaten` (Enchanting Gear switch, on for a new
   binding or guild rule: `Routes.NewGear`) → the normal rule.
6. `Routes.Force` builds the mail verdict (`route = "friend"`, `to` from
   `Routes.Recipient` → `Routes.Crafter`, the peer's own character with that profession; a class
   binding's and a potions binding's mail goes to the player named).

**Hand down bags** (`Bags` `decide`, after `Routes.Divert`): a spare bag whose place is an alt
(`item.handDown.to`) and that no binding took is mailed to it (`HandDown.Result`: route `friend`, key
`handdown|<name>`), whatever its price; never past `Routes.Divertible` or a `neededBy` keep. The alt is a
choice on the row's switch after the bindings (`HandDown.Choice`, its first name as the label): Me puts
the bag back on its own rule for the visit, and on a spare that stays the alt's segment sends it. Each
share of a group has a pick of its own (`item.pickKey` = link + share key, `Routes.PickKey`): two of one bag
for two alts share a link, not a switch.

**Send food to who eats it** (`Bags` `decide`, after `Routes.Divert`): a food whose best character is
another of this account's (`item.food.to`) is mailed to it (`Food.Result`: route `friend`, key
`food|<name>`), whatever its price and before a friend's binding; only a binding naming this character
(`forMe`) keeps it here first, and a Stamina or Armor food with no tank (`why` "anyone") goes to a binding
first. Never past `Routes.Divertible` or a `neededBy` keep. With this character as that anyone
(`item.food.keepLast`) it stays when no binding took it (`Valuation.Evaluate` again with `keep`). The
character is the first choice on the row's switch (`Food.Choice`, read "Friend" like any binding): Me puts
the food back on its own rule for the visit.

The row pick (`Routes.Pick`, one visit) goes through `Routes.Choices`, which skips the tier
table, cap, Gear switch and profession keep but not `Divertible`, `ClassPriced`, a binding
naming this character, or Return to sender. On a bank-here row (`Routes.BankHere`: a profession's
keep or a bank-here pin) the cycle has **Alt** after Here (`Routes.PickStates`): `Routes.AltOffered`
(a bank alt taking this visit's mail, item data loaded, no hard keep nor failed price call; a binding
naming this character doesn't hold it since 2026-12-28: `Held` keeps it there for this character) → `Routes.ToBankAlt` (route `bank`,
`altPick`; gain and auction unit price from the item's own rule without the pin or profession keep).
Here and Alt on a banked row (`Routes.BankBase`: a bank-here row, or a material whose profession's switch
is on Alt, `craftBank`) are **saved for the character** (`Routes.Choose` → `BankWhere.Set`, only the side
that isn't the item's own rule), not picked for the visit: `Bags` `decide` reads `item.where` each scan and
applies a saved Alt only while `Routes.AltOffered` says so, after the visit's pick; Return to sender still
wins (`splitReturns`). `Config.SetProfessionMode` clears the rows saved against that profession. The
controller's Square cycles the switch, and a side it saved on the press before is put back once it moves on
to a binding (`MailRows` `cyclePick`): only the side it stops on stays.
A banked row's last place is **AH** (2026-12-10, picks 1A, 2B, 3A): `Routes.SellChoice` (offered by
`Routes.SellOffered`: Alt's limits and a price source) is appended to the row's choices like a payback or a
handed-down bag (`ah`, key `Routes.AH`), and picking it runs `Routes.ToAuction` (route `ah`, `sell`; the
rule's own figures without the keep, or the spike's). For a material a profession keeps the choice carries
`spike` (`Valuation.Spike`), and `decide` picks it with no press while no side is saved (`item.where` nil):
the result has `spike` and no `picked`, so the send switches still hold it. `item.spike` tells
`Routes.Choose` that neither side is the row's own rule, so Here or Alt pressed then is saved and holds the
item (`result.spikeHeld` says so on the row); AH on that row forgets a side saved that way.
A main that never sent tags an Alt, picked or saved, like a pin (`BankAlt.Refresh`, `BankAlt.Wanted`). The Staying list puts rows
with a pick button right after the locked ones (`Bags` `sortLists`), so they are on its first page.

### 4.4 Bag tags and tooltip lines

1. `BankAlt.Refresh` runs `Bags.Evaluate(BankAlt.Settings())` and stores
   `BankAlt.Verdict(item)` (AH / DE / V / BA / BH / F / R) per slot, link and item ID. The
   cache is redrawn on lock/pin changes, `Mailer.OnSent`, Settings closing, Auctionator's
   `RegisterForDBUpdate` (after a scan), any other Auctionator price write (`Prices.OnWrite`:
   the Selling tab saves the posted item's price without that callback; one redraw 0.2 s after a
   burst), and on `BAG_UPDATE_DELAYED` only when `Bags.Fingerprint()` changed
   or `BankAlt.Waiting()` (an item's data or vendor price not loaded, or a failed price
   call). A bag update that changed only an ammo stack's size (each shot of a bow or gun)
   just marks the cache stale (`BankAlt.Invalidate`), read again at the next hover or bag
   draw: redrawing every bag-addon button on each shot stuttered (CurseForge, 2026-11-14).
   `Comms.Hear` marks it stale too (a friend's skills can change a binding's verdict).
   `/mw report`: "bag tags: N bag update(s) this session, M redrew the tags".
2. `BankAlt.Decorate` (registered at load with `Border.AddDecorator`) draws the tag letter;
   `Border.RefreshButton` draws the lock or the pin's glow then runs every decorator.
3. Blizzard bags: `Border` post-hooks `UpdateItems` on the combined and individual bag
   frames. Bag addons: `BagAddons` calls `Border.DrawBagSlot` from each addon's own API.
   Auctionator: `AuctionatorTags` post-hooks `AuctionatorGroupsViewItemMixin.SetItemInfo`.
   Each registers a `Border.AddRefresher` so `Border.RefreshAll` reaches it.
4. Tooltips: `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item)` in
   `Border` (lock/pin line), `BankAlt` (verdict explanation) and `MailWindow` (its own rows).
   `Config.Tooltips()` (Settings > Item tooltips) sizes the first two: "full", "short" (the
   tag line and any warning; one sentence for a lock or pin), "off" (none). `MailWindow`'s
   row lines ignore it: they say what a click on the row does.
5. Textures and font strings sit on other addons' buttons but are kept in our own weak
   tables; no Lua field is written on a Blizzard or bag-addon frame.

### 4.5 Peers: Comms, Guild, Ledger

`Comms.Hear` validates every `CHAT_MSG_ADDON` with prefix `Mailworthy` and dispatches by kind through the
registry (`Comms.Register`: the owning module's decode and hear, the channels it is taken on). Every wire
format below is pinned byte for byte by `spec/comms_wire_spec.lua` (older Mailworthys still talk to this one):

| Kind | Sent by | Channel | Meaning |
|---|---|---|---|
| `H2` | `Comms.Announce` | GUILD + PARTY/RAID | Hello: own crafting skill lines and crafting alts |
| `A2` | `Comms.Ask` | GUILD + PARTY/RAID | Please say hello |
| `S2` | `Comms.Announce` | GUILD + PARTY/RAID | Skill ranks (material tiers) |
| `F2` | `Stale.Message` | GUILD + PARTY/RAID | Day of the freshest Auctionator scan (display only) |
| `U2` | `Version.Message` | GUILD + PARTY/RAID | Release version (release builds only) |
| `G2` | `Contributions.Messages` | GUILD | Guild-rule giving totals |
| `T2` | `Guild.Broadcast` | GUILD | One guild template rule part |
| `Q2` | `Guild.Ask` | GUILD | Ask for a newer template |
| `C2` | `Guild.Broadcast` | GUILD (dropped on any other channel before the copy check) | One guild food or potion rule part (`<what>=<Name>:<cap>`, `what` = `food:tank` / `potions:healing`); its own revision |
| `D2` | `Guild.Ask` | GUILD | Ask for newer food and potion rules |
| `M2` | `LedgerWire` outbox via `Comms.Whisper` | WHISPER | A sent mail's per-item values, to the recipient (a payback's materials value in a message of its own, age `c`) |
| `N2` | `Paybacks.AfterSend` via the ledger's outbox | WHISPER | The needs note: the sender's level, class, bag sizes, the ammo it fires (once a session per recipient) |
| `E2` | `Paybacks.AfterSend`, with `N2` | WHISPER | The gear note: main hand (blade / blunt), ranged weapon (bow / gun / crossbow / wand / thrown), quiver slots, empty gear slots |
| `R2` | `LedgerWire` (`Ledger.EncodeAnswers`) | WHISPER | The recipient's settled value when it differs |
| `V2` | (no longer sent) | WHISPER | Old value format, still decoded by `Ledger.DecodeValues` (`LedgerWire`) |

Peers are stored in `MailworthyDB.peers` and read by `Routes.Crafter` (which character of a
bound player has the profession), `Routes.Skill`, `Comms.Mark` (the name mark) and
`Version`. The ledger sees mail through post-hooks on `SendMail`, `TakeInboxItem`,
`TakeInboxMoney`, `AutoLootMailItem` and the send-tab events; `Returns.Owed` reads its log.

### 4.6 Away from the mailbox

- `Trip.Check` (on `BAG_UPDATE_DELAYED` / `PLAYER_REGEN_ENABLED`): 4 or fewer free slots →
  one chat line a session, and the minimap tooltip line.
- `Vendor` (at a merchant, the vendor dock): lists V-tagged items, Vendor all sells them all, asking first
  past the Buyback tab's 12, re-checking each slot (`Vendor.StillThere`); never sells what another player
  mailed and is owed back (`owedBack`; what this account's own characters mailed is listed as its tag says:
  `Characters.Mailable`, never a name only set as the bank alt), nor what a row's Keep locked.
- `Suggest.LoginCheck` (`Suggest.LOGIN_DELAY` after `PLAYER_LOGIN`): this account's other crafters not bound and
  not seen yet (`Routes.AltCrafters`, `Suggest.Fresh`) → one chat line a session and the Suggested bindings window
  (`SuggestUI`); after combat when it started in one; with the controller UI on the window waits for
  `MailWindow.Show` (`Suggest.MailboxOpened`). It binds nothing: a row becomes a binding on a press.
- `TierCheck` reads the profession window on `TRADE_SKILL_*` / `CRAFT_*`.
- `Stale` asks peers for their scan day at login when its own prices are old, and nudges in
  chat at the mailbox.

## 5. Events

Every `ns.On` handler, by event. `Blocked.lua` registers `ADDON_ACTION_FORBIDDEN` and
`ADDON_ACTION_BLOCKED` on its own frame.

| Event | Modules |
|---|---|
| `ADDON_LOADED` | Core (`ns.Init`), BagAddons, MailButton (`Blizzard_MailFrame`) |
| `PLAYER_LOGIN` | Core (first), Characters, Locks, Pins, Border, Auctions (prune), Config, Quests, HandDown (records its bags), Comms, Guild, Stale, Mailer, Ledger (owner index), LedgerHooks (prune, install), Contributions, PadKey, MailButton, Suggest (the alts' check, `LOGIN_DELAY` later), SettingsUI, RoutesUI, SuggestUI, LedgerUI, LocksUI, PinsUI, PinWarning, Widgets (tooltips and disarming on `Nav.OnSelect`), Bags (Locks / Pins changes into `Bags.InputsChanged`), MinimapButton, MailWindow, BankAlt, Vendor, BagAddons, AuctionatorTags, Prices (`WatchWrites`), Report |
| `MAIL_SHOW` | Characters (holds the realm for the visit), Conjured, ClassSkills, Recipes, Comms, Stale, Mailer, Trip, Suggest, MailButton, Report |
| `MAIL_CLOSED` | Characters (releases the realm once every handler has run: `ns.AfterEvent`), Border, Routes, HandDown (only while no take is seen, `HandDown.SeesTakes` false: the bags on their way to it are forgotten; else a bag is struck off at its take), Bags, Mailer, LedgerHooks, Contributions, Returns, Held (Send back off), Moves, Trip, Suggest, MailWindow, SuggestUI (the window that opened beside the Mailworthy window closes) |
| `MAIL_SEND_SUCCESS` | Characters (first: holds the realm through the handlers), Mailer, LedgerHooks |
| `MAIL_FAILED` | Mailer, LedgerHooks |
| `MAIL_SUCCESS` | LedgerHooks |
| `MAIL_INBOX_UPDATE` | Report (AH invoice cut) |
| `MAIL_SEND_INFO_UPDATE`, `SEND_MAIL_MONEY_CHANGED`, `SEND_MAIL_COD_CHANGED` | LedgerHooks (send-tab snapshot) |
| `UI_ERROR_MESSAGE` | Mailer (log) |
| `BAG_UPDATE_DELAYED` | Recipes (before BankAlt: forgets "not known"), Moves (a vendor or bank move whose item has left), HandDown (records the bags carried and the spare ones), BankAlt, MailWindow, LocksUI, PinsUI, Trip, Vendor, Widgets (a folded window's line) |
| `PLAYER_MONEY` | MailWindow |
| `PLAYER_REGEN_DISABLED` | PadKey (clear bindings), Mailer (stop) |
| `PLAYER_REGEN_ENABLED` | Trip, Suggest (the chat line's check; the login check that waited for combat to end) |
| `CHARACTER_POINTS_CHANGED`, `PLAYER_TALENT_UPDATE`, `PLAYER_LEVEL_UP` | Characters (this character's record follows its talents and level: `Food` reads them from the account's other characters; scans marked stale) |
| `BAG_CONTAINER_UPDATE`, `PLAYERBANKSLOTS_CHANGED`, `BANK_TABS_CHANGED` | HandDown (records the bags this character carries; the bank's while the bank is open) |
| `PLAYER_LEVEL_UP` | BestKeep (keeps the event's level, then `Bags.InputsChanged("level")`: what the character can use changed with nothing in the bags changing) |
| `SKILL_LINES_CHANGED` | BestKeep (`Bags.InputsChanged("skill", true)`: First Aid's skill; not seen on Forever, registered under `pcall`) |
| `CHAT_MSG_ADDON` | Comms (the ledger hears through `Comms.OnHeard` / `OnPeersChanged`), RoutesUI |
| `GROUP_ROSTER_UPDATE` | Comms, RoutesUI, Routes ("While grouped" bindings end), Suggest (the chat line's check) |
| `GUILD_ROSTER_UPDATE` | Guild, Contributions, RoutesUI |
| `QUEST_LOG_UPDATE` | Quests |
| `TRADE_SKILL_SHOW`, `TRADE_SKILL_LIST_UPDATE`, `TRADE_SKILL_DATA_SOURCE_CHANGED`, `TRADE_SKILL_UPDATE`, `CRAFT_SHOW`, `CRAFT_UPDATE` | TierCheck |
| `TRADE_SKILL_SHOW`, `CRAFT_SHOW` | Paybacks (the payback ideas' chat line, 2 s after) |
| `MERCHANT_SHOW`, `MERCHANT_CLOSED` | Vendor (the dock opens and closes with the merchant; `MERCHANT_SHOW` may come before the game shows `MerchantFrame`, so the dock follows the window on the next frame and `Vendor.SETTLE` later; each opening logs what the dock did and why, `Vendor.LastVisit`; a frame after `MERCHANT_CLOSED` a merchant window still up is logged) |
| `BANKFRAME_OPENED`, `BANKFRAME_CLOSED` | BankDock (the dock opens and closes with the bank, for what is stored there for a character too; a deposit and a take-out need the open flag), HandDown (the bank's bags are read only between them, and once more 0.5 s after it opens) |
| `INPUT_DEVICE_INTERFACE_TRANSITION` | PadKey, MailButton, Vendor, BankDock, MailSend (the Bags button shows with mouse and keyboard only) |

## 6. Hooks and outside APIs

Every hook is a post-hook installed under `pcall`. The taint rules are in AGENTS.md and
FOREVER-UI-NOTES.md; `spec/no_gamepad_taint_spec.lua` guards them.

| Target | Kind | Module (switch) |
|---|---|---|
| `HandleModifiedItemClick` | `hooksecurefunc` | Locks (`altClickLock`), Pins (`pinClick`) |
| `SendMail`, `TakeInboxItem`, `TakeInboxMoney`, `AutoLootMailItem` | `hooksecurefunc` | LedgerHooks (`ledger`, `auctionHistory` or `held`: installed for any; the ledger's own part only with `ledger`) |
| `GetInboxInvoiceInfo` (type, item name, count), `GetInboxHeaderInfo`, the global string `AUCTION_EXPIRED_MAIL_SUBJECT` | read at a take | LedgerHooks → Auctions (`auctionHistory`) |
| `ContainerFrameCombinedBags` / `ContainerFrameContainer.ContainerFrames[i]` `:UpdateItems` | `hooksecurefunc` on the frame | Border (`slotBorder` or `bankAltTags`) |
| `TooltipComparisonManager.AnchorShoppingTooltips` | `hooksecurefunc` on the manager | MailWindow (`leatherBoard`), `UI.InstallCompare`: a board row's comparisons stand beside the window; every other tooltip is left alone |
| `TooltipDataProcessor.AddTooltipPostCall(Item)` | tooltip post-call | Border (`slotBorder`), BankAlt (`tooltipLines`), MailWindow (`tooltipLines`) |
| `AuctionatorGroupsViewItemMixin.SetItemInfo` | `hooksecurefunc` on the mixin | AuctionatorTags (`auctionatorTags`) |
| Auctionator `API.v1` (prices, age, exact, disenchant, `RegisterForDBUpdate`) | API calls | Prices, Stale, BankAlt |
| `Auctionator.Database.SetPrice` (else `Auctionator.DatabaseMixin.SetPrice`, before Auctionator builds its database) | `hooksecurefunc` (not its public API) | Prices (`priceWatch`), for BankAlt's redraw |
| `TSM_API` (`ToItemString`, `GetCustomPriceValue`, `IsCustomPriceValid`) | API calls: its prices (`DBMinBuyout`, `DBMarket`) and, for every item, its other numbers (`DBMarket`, `DBHistorical`, `DBRegionSaleRate*1000`, `DBRegionSoldPerDay*1000`, `SaleRate*1000`: TSM rounds a custom price to a whole number, so the rates are asked for times 1000) | Prices (`tsmSignals` for the other numbers) |
| `TSM_APPHELPER_LOAD_DATA` (TSM's AppHelper data loader; not its public API) | `hooksecurefunc` on the global, when `Prices.lua` loads | Prices (`tsmAge`), TSM's realm data `downloadTime` for `TSMAge` |
| `DisenchantValueAPI.GetValue`; Disenchantry detected only | API calls | Prices |
| `Baganator.API.RegisterCornerWidget`, `CallbackRegistry` "ViewComplete" | addon API | BagAddons (`baganatorTags`) |
| `Bagnon.ContainerItem:Update` | `hooksecurefunc` | BagAddons (`bagnonTags`) |
| `ArkInventory.API.ItemFrameUpdated` | `hooksecurefunc` | BagAddons (`arkInventoryTags`) |
| BetterBags `Events:RegisterMessage` ("item/Updated", "item/Clearing", "bags/Draw/*/Done", "bags/DesignChanged") | addon messages | BagAddons (`betterBagsTags`) |
| `ControllerForever.Kit.refresh`, its grid class's `draw`; `Kit.live[Inv.ID]` and its grids' `buttons` / `tile.item` | `hooksecurefunc`; read only | BagAddons (`controllerForeverTags`) |
| Bag addons' bank windows: Baganator's `Baganator_*ViewBankViewFrame*` names in `UISpecialFrames`, `Bagnon.Frames:Get("bank")`, `ARKINV_Frame<ArkInventory.Const.Location.Bank>`, BetterBags `addon.Bags.Bank.frame` | read only (`IsVisible`; our button anchored under it) | BagAddons.BankView → BankDock (`bagAddonBank`) |
| `ToggleAllBags()` (Blizzard's global; bag addons hook or replace it) | called on a press of the mail window's Bags button, under `pcall`; never with the controller UI on (there it runs `SmartNavigation:RefreshButtonGroups`) | MailSend (`bagsButton`) |
| `SetOverrideBindingClick` / `ClearOverrideBindings` on `MailworthyPadWatcher` | override bindings | PadKey (`padNav`, `padTriangle`, `padLock`, `padPin`, `padVendor`, `padFold`) |
| `OnUpdate` watchers | own frames | PadKey (0.1 s), MailWindow tab watcher (0.2 s), MinimapButton (drag only) |
| `HookScript` | own frames only | MailWindow (and its `Mail*.lua` files), Nav, BankAlt, Widgets (`Tip`, `ConfirmButton`) |
| `GetInventoryItemID("player", INVSLOT_RANGED)`, `GetItemInfoInstant` (the weapon's and the ammo's class) | API calls (pcall'd) | Ammo; `GetItemInfoInstant` also Prices, `Bags.Fingerprint` |
| `C_TooltipInfo.GetItemByID`, `C_TooltipInfo.GetBagItem` (a lockbox's slot only), `C_Item.IsItemDataCachedByID` | API calls (pcall'd) | Classes, Conjured, Recipes, ClassSkills (`GetBagItem`: ClassSkills only) |
| `C_SpecializationInfo.GetSpecializationInfo(index)` (each talent tree's name and points spent; `GetTalentTabInfo` is this call in Forever's `Deprecated_Specialization_Vanilla.lua`) | API call (pcall'd; a client without it: `false`, the class alone decides) | Characters (`Talents`), read by Food (`food`) |
| `C_TooltipInfo.GetItemByID` (a consumable's "Use:" line: the "well fed" sentence), `GetItemInfo`'s `itemMinLevel` (`Paybacks.Facts`) | API calls (pcall'd; a kind is remembered, "no food" once the item's data is loaded) | Food (`food`) |
| `C_Container.GetContainerNumSlots` / `GetContainerNumFreeSlots` (bag slots 1-4 and the bank's bag tabs: size and bag family), `C_Bank.ShouldUsePlayerBagsInBank`, `C_Bank.FetchPurchasedBankTabData(Enum.BankType.Character)` (each tab's `.ID`; the tabs after the first hold a bag), `C_Bank.FetchNumPurchasedBankTabs` (the list is complete) | API calls (pcall'd; the bank's only between `BANKFRAME_OPENED` and `BANKFRAME_CLOSED`) | HandDown (`handDown`) |

Read-only: `FrameControlsManager:GetActiveFrame()`, `SmartNavigation:GetCurrentButton()`
(Locks, Pins, PadKey). Global API for other addons: `MailworthyAPI.v1.GetGuildExport`
(Contributions).

## 7. SavedVariables

`Core.Init` (at `ADDON_LOADED`) creates the tables marked *init*; the rest are created
lazily by their module. Keys `realm|faction` and `realm|faction|guild` scope data per
server side.

**`MailworthyDB`** (account)

| Field | Shape | Owner |
|---|---|---|
| `log` *init* | `{ "MM-DD HH:MM:SS name [area] msg" }`, 300 lines | Log |
| `blocked` *init* | `{ {event, fn, at, after, version} }`, 10 | Blocked |
| `characters` *init* | `["name|realm|faction"] = {name, realm, faction, class, level, professions, lastSeen, server, guess, talents}` (`talents`: `{ points = { per tree }, names = { ... } }`, `false` on a client that doesn't give them, absent until the character logs in with a build that has `Food.lua`: it is no food's recipient until then) (`server`: the GUID's server ID, written when the game named the realm; `guess`: the server ID a realm was taken from, such a record never vouches for a realm) | Characters |
| `features` *init* | `[switch] = bool` (only what the player changed) | Core |
| `routes` *init* | `[realm|faction] = { binding }` (account scope) | Routes |
| `peers` *init* | `[realm|faction][lowername] = {name, professions, characters, version, at, skills, release}` | Comms (`release`: Version) |
| `pins` *init* | `[itemID] = {kind = "bank"|"vendor"|"sell", link, at}` (`sell`: the Leather board's Always, 2026-12-26) | Pins |
| `settings` | `[key] = value` (only what the player touched; defaults in `Valuation.DEFAULTS`, flags in `Config.FLAGS` (`hideSuggestions`: Settings > Suggestions off; `hideNeeds`: Settings > Tell crafters off; `vendorClosed` / `bankClosed`: Quick setup's Open at a merchant / Open at the bank off, read through `Config.Opens`), `tooltips` = "full" / "short" / "off") | Config |
| `bankAlts` | `[realm|faction] = name` | Config |
| `bags` | `["name|realm|faction"] = { carried = { size of bag slots 1-4 }, bank = { size of each bag slot bought in the bank } or nil (never seen), spare = { slots of each plain bag lying in its bags }, at, bankAt, sent = { { slots, at } } (plain bags this account's characters mailed it, by any route; struck off as it takes each out of the mail, dropped after 30 days) }`; a size: 0 empty, a plain bag's slots, negative for a quiver or a profession bag | HandDown |
| `held` | `[holder Characters.Key][owner Util.NameKey] = { name, items = { [itemID] = { count, at, out, coming, away, sale } } }`: `count` held, `out` released on the row; `coming` (stored) and `away` (given back) are what is in the mail, a list of `{ count, at }`, one per stack (`sell` and the item's `name` on a `coming` one: to be sold); `sale` the same list with the `name`, what is here to be sold (30 days) | Held |
| `names` | `{ {name, realm, faction} }`, 40 | Config |
| `realms` | `[realm] = {firstSeen}` | Config |
| `realmIDs` *init* | `[GUID server ID] = realm name` as the game named it, or `false` once it named two for the ID | Characters |
| `realmGuesses` *init* | `[GUID server ID] = realm name` the account's recorded characters vouch for (a guess: used for a character with no record of its own, and only while the account has no characters recorded on another realm the game hasn't put on another server ID), or `false` once they vouched for two, or once the game named that realm for another server ID | Characters |
| `realmServers` *init* | `[realm name] = GUID server ID` the game first named it for (kept when `realmIDs[id]` turns `false`) | Characters |
| `crafterOffers` | `[realm|faction]["name|prof"] = true` ("Not for <name>" on a suggestion, at the mailbox or in the Suggested bindings window; nil again when taken back there) | Routes |
| `suggestSeen` | `[realm|faction]["name|prof"] = true` (a suggestion the player has looked at: at the mailbox, or a row of the Suggested bindings window once it was shown; a pair in here never opens that window at login) | Suggest |
| `suggestFolded` | `true` or nil (the suggestions block folded to one line) | Suggest |
| `fresh` | `[realm|faction][lowername] = {name, day, at}` | Stale |
| `tierCheck` | `[charKey][skillLine] = {rank, at, recipes, reagents, crafts, findings, ...}` (`crafts[output] = {recipe, reagents = {[itemID] = count}, yield}`) | TierCheck (Paybacks reads) |
| `mailed` | `[itemID] = {route, listRoute, reason, gain, at, from, to}`, 30 days | Mailer (BankAlt reads) |
| `auctions` | `["realm|faction"][item name, lower case] = { name, id, days = { [day] = { s, e, su, eu } } }`: this account's sold and expired auctions (mails and units) per day; days older than 30 pruned at login | Auctions (LedgerHooks' takes), read by Bags |
| `firstMail` | `["realm|name"] = {name, realm, at}`: every player a Mailworthy run mailed (confirmed), starting with the build that added it (2026-12-01); never this account's own characters; never pruned | FirstMail (Mailer) |
| `ledger` | `[realm|faction] = {log, players, expect, outbox, nextId, needs}` (`needs[lowername]` = a needs note: {name, to, at, needsAt, level, class, bags, fires, gearAt, main, ranged, quiver, empty}; each note counts 30 days from its own time, Paybacks; a guild rule's sent entry carries `scope = "guild"` and `guild = {key, profession (a profession's rule) or what (a food or potion rule: `food:tank`), rev}`; a payback's log entry carries `payback`, its items `source = "craft"`) | Ledger (Returns, Paybacks read) |
| `paybackDeclined` | `[realm|faction]["name|itemID"] = true` (Not for <name> on a payback idea) | Paybacks |
| `ideasOpen` | `true` or nil: the payback ideas open under the owed notice (folded until pressed; `ideasFolded`, the older field, is no longer read) | MailIdeas |
| `folded` | `[window frame name] = true`: a window that opens by itself (`MailworthyMailWindow`, `MailworthyBankDock`, `MailworthyVendorFrame`) left folded; cleared when it is opened again | Widgets |
| `mailView` | `"list"` or nil: List was pressed on the Leather board (nil: the board, while its switch is on); one choice for the mail, vendor and bank windows | Board |
| `setupDone`, `setupDismissed` | `true` or nil: quick setup reached its summary / Not now on the mail window's notice (either ends the notice) | SetupUI |
| `guildTemplates` | `[realm|faction|guild] = {rev, from, via, at, rules = { {profession, to, cap, gear} }, use}` | Guild |
| `guildExtras` | `[realm|faction|guild] = {rev, from, via, at, rules = { {to, food (a kind of eater) or potions ("healing" / "mana"), cap} }}`: the guild's food and potion rules; on or off with `guildTemplates[key].use`; absent on older data and in a guild that never published any | Guild |
| `guildDrafts`, `guildPublished`, `guildPublishedExtras` | drafts per guild key (`{rules, extras}`: `extras` starts from the rules held when a draft saved before 2026-12-10 has none); `[key][rev] = true` for each template revision this account published, and apart from it for each revision of the food and potion rules (a copy in this character's name at a revision its own kind's record lacks is corrected) | Guild |
| `guildGiven`, `guildHeard` | `[guild key][lowername] = {name, total, since, days, ...}` | Contributions |
| `minimap` | `{angle}` | MinimapButton |
| `selftest` | removed at init (discovery builds) | Core |

A binding record: `{to, profession = skillLineID | class = "MAGE" | potions = "healing" | "mana" | item = itemID (with `link`; no cap), cap, gear = "de"|nil, at}`;
a potions binding also `toClass` (the bound player's class token when it was known at binding time, or nil).
`potions = true` is 0.51's and 0.52's one binding for both kinds: `Routes.MigratePotions` (PLAYER_LOGIN) replaces it,
in this character's list and every realm's, with the two (healing only when `toClass` has no mana), where it was, same
`cap` and `at`; a list may then hold more than `Routes.MAX` (100 a list since v0.56.0, 12 before; `Routes.FULL` is what a refused `Add` or `SetScope` says). Until then it is no binding. A build from before these
leaves such a record alone (0.50 and older list only records with a profession or a class; 0.51 and 0.52 only
`potions = true`).

**`MailworthyCharDB`** (per character)

| Field | Shape | Owner |
|---|---|---|
| `lockedItems` *init* | `[itemID] = {link, at}` | Locks |
| `routes` *init* | `{ binding }` (character scope) | Routes |
| `settings` | `keepProfessionMats`, `matsToBankAlt`, `keepBest`, `handDownBags`, `sendFood` (`Config.CHARACTER`; `keepBest` and `sendFood` unset: on, off on the bank alt, `Config.Values`; `handDownBags` unset: on) | Config |
| `pinMode` | `"here"` or nil | Pins |
| `habits` | `{ moves = { [key] = { n, at, itemID / profession, kind, to } }, no = { [key] = true } }`: the same move on how many visits; No on its question | Habits |
| `professionModes` | `[skill line ID or class skill id] = "here" / "alt" / "off"` (a profession nobody set follows `settings.keepProfessionMats` / `matsToBankAlt`) | Config (Valuation reads `settings.professionModes`) |
| `bankWhere` | `[itemID] = {where = "alt" / "here", link, profession, at}`: Here / Alt saved on a row | BankWhere |
| `tagsAfterSend` | bool | BankAlt |
| `realm` | the realm the game last named for this character (`Characters.Realm`), used when it gives no realm name | Characters |
| `inferred` | the realm this character's own record was last found on (`Characters.Realm`, step 4): picks its record among namesakes' when its name is recorded on several realms; never a fact | Characters |
| `realmToken` | this character's own placeholder realm (`#?<token>`), made only when there is no realm to find and no GUID, or one that doesn't parse as a whole player GUID | Characters |
| `lockedSlots` | old slot locks; migrated to `lockedItems` and removed by `Locks.MigrateSlotLocks` | Locks |

Migrations live in `Core.Init`, `Locks.MigrateSlotLocks`, `Guild.ReadSaved` (old odd caps)
and `Contributions.Migrate`; `critical_path` loads an older build's SavedVariables.

## 8. Feature switches and slash commands

All default on (`ns.Features.DEFAULTS` in `Core.lua`; the help line there lists them too), but `leatherBoard`: on only in a build whose version has "alpha" or "beta" in it.

| Switch | Checked in |
|---|---|
| `mailButton` | MailButton |
| `autoOpen` | MailWindow, MailButton |
| `bankAltMail` | MailWindow, MailButton |
| `padTriangle`, `padNav`, `padLock`, `padPin`, `padVendor`, `padPick` (Square on a mailbox row; off: the pick button is a D-pad stop again) | PadKey, MailRows |
| `altClickLock` | Locks |
| `pinClick` | Pins |
| `slotBorder` | Border, BagAddons |
| `bankAltTags` | BankAlt, Border, BagAddons |
| `tooltipLines` | BankAlt, MailWindow (the Settings setting `tooltips` sizes BankAlt's and Border's lines: section 4.4) |
| `vendorButton` | Vendor, PadKey |
| `vendorDock` | Vendor (the dock opening beside the merchant by itself; the player's own switch for that is the setting `Config.Opens("vendor")`, Quick setup) |
| `bankDock` | BankDock (opening beside the bank by itself; the player's own switch: `Config.Opens("bank")`) |
| `bankButton` | BankDock (the button under `BankFrame`), PadKey |
| `padBank` | PadKey (Triangle at the bank; Blizzard's bank window only) |
| `bagAddonBank` | BankDock, BagAddons (a bag addon's bank window counts as the bank window: the dock beside it, the button under it, Deposit all with Baganator) |
| `bagsButton` | MailSend (the mail window's Bags button) |
| `windowFold` | Widgets (the `-` in every window's title bar and its folded bar; off + `/reload`: neither is made) |
| `padFold` | PadKey (R3 folds the window the controller's highlight is in) |
| `minimapButton` | MinimapButton |
| `comms`, `peerMark` | Comms |
| `staleNudge` | Stale |
| `versionNotice` | Version |
| `crafterOffer` | MailSuggestions, Suggest (all suggestions and the chat line) |
| `altBindings` | Suggest, SuggestUI, RoutesUI (the alts' professions at login: the chat line, the window opening by itself, Mail routing's Suggested (N)...; `crafterOffer` off turns them off too) |
| `tiers` | Tiers |
| `tierCheck` | TierCheck |
| `paybacks` | Paybacks (the needs note, ideas, the payback pick), MailIdeas, Bags (`decide`) |
| `firstMailNote` | FirstMail (`Body`: off = every mail has no text; the list is still kept) |
| `guildTemplate` | Guild |
| `ledger` | Ledger, Returns |
| `returnToSender` | Returns |
| `questNeeds` | Quests |
| `tripNudge` | Trip |
| `baganatorTags`, `bagnonTags`, `arkInventoryTags`, `betterBagsTags`, `controllerForeverTags` | BagAddons (`BagAddons.FEATURE`) |
| `auctionatorTags` | AuctionatorTags |
| `priceWatch` | Prices (`WatchWrites`) |
| `tsmAge` | Prices (`TSMDataTime`: off = TSM's data age unknown) |
| `auctionHistory` | Auctions (off = no auction is counted and no verdict reads the counts; the take hooks stay for the ledger) |
| `keepBest` | BestKeep (off = no bandage or potion is kept as the best one; beside the character's Settings toggle, "Keep my best bandage and potions") |
| `food` | Food (off = no consumable's tooltip is read, no food is kept as this character's or mailed to one of the account's, a Food binding takes nothing and Mail routing has no Food row: food follows the price rule; beside the character's Settings toggle, "Send food to who eats it"; talents are still recorded) |
| `held` | Held (what the bank alt holds for the account's others, and Send back) |
| `stored` | Stored, BoardStored, BankDock (what is in the bank alt's bank by character, Send back and Take out there; needs `held` and `leatherBoard`) |
| `boardMotion` | BoardFly (off: items on the board are simply where they are) |
| `leatherBoard` | Board (`Available`), Moves, Habits, MailWindow, Vendor, BankDock, Bags, MailTooltip, Report (the mailbox, the vendor and the bank as boards, and one-time moves; off: the list alone, and no item can be moved; needs a /reload) |
| `askProfession` | MailBanners (the mailbox's one-time question about a barely trained profession) |
| `handDown` | HandDown (off = no bag is kept as one this character could put on and none is handed down to an alt: bags follow the price rule; beside the character's Settings toggle, "Hand down bags"; the bags are still recorded) |
| `tsmSignals` | Prices (`TSMSignals`: off = TSM's market value and sale rate are never asked for; every verdict as without them) |

`/mw` (or `/mailworthy`), in `ns.HandleSlash`: (none) / `settings` → SettingsUI; `report` →
Report; `feature <name> on|off`; `locks` → LocksUI; `pins` → PinsUI;
`pinwarning on|off`; `routing` / `friends` / `bindings` → RoutesUI; `guild` → `RoutesUI.ShowGuild`;
`scan` → `Bags.Scan`; `ledger` / `log` → LedgerUI; `summary` → `BankAlt.ShowWindow`;
`vendor` → `Vendor.Toggle`; `bank` → `BankDock.Toggle`; `setup` → `SetupUI.Show`; anything else → help.

## 9. Where the Safety rules are enforced

The rules are in AGENTS.md "Safety"; `spec/critical_path_spec.lua` checks every mail
against them.

| Rule | Enforced in |
|---|---|
| Mail only to recipients shown in the preview, only after Send | `MailRecipients`: `UI.Recipients` ("To:" lines), row chips, `UI.SendText`; `MailSend`: `UI.Send` → `UI.Changed` (previewed = sent; nothing from a folded window, which is hidden: `Widgets.Folded`, as `Vendor.Sell` and `BankDock.Deposit` refuse a folded dock); `Mailer.Plan` takes only the previewed slots and `result.to` / the bank alt; `Mailer.Blocker` |
| A binding goes to the bound player, or their character with the profession (never their bank alt) | `Routes.Recipient` → `Routes.Crafter` (peer data from `Comms`); `Routes.Suggestions` (never one that would be redirected) |
| A saved binding is made only on the player's press; the alts suggested at login bind nothing by themselves | `Routes.Add` is called only from a button: Mail routing (`RoutesUI.Bind`; on a row that reads Bound the same press removes, after "Sure?", and never binds), Quick setup's Bind, the mailbox suggestion's Bind (`MailSuggestions`), the Suggested bindings window's Bind and Bind all (`SuggestUI`); `Suggest.LoginCheck` / `MailboxOpened` only print and show; `Routes.AltCrafters` is read-only |
| A short-lived binding: only once pressed, never saved; While grouped only to a group member and gone when they leave (after a run already sending); This visit gone at `MAIL_CLOSED` | `Routes.AddTemp` (`InGroup`, not this character, not bound already), `Routes.GroupChanged` / `Routes.AfterRun`, the bindings block lists them first (`MailBindings`), `MAIL_CLOSED` in `Routes`; `MailSuggestions` (accept only on a press, never mid-send); the Send-time compare (`UI.Changed`) catches one that ended after the preview |
| A guild rule is a binding only when on, authored by a GM/officer in the player's roster, to a roster member | `Guild.Rules` (`InUse`), `Guild.Offer` (`RankOf(author) <= PUBLISHER_RANK`, recipients in roster), `Guild.Hear` (GUILD only); editing: `Guild.CanPublish`, `DraftAdd`, `Publish` |
| A guild food or potion rule: after this account's own characters, its best potion and the player's own bindings; only to a player the roster lists, old enough for it and less than 20 levels past it (a row's pick skips the level only); a mana potion never for a warrior, a rogue or an unknown class; nothing with the guild rules off, no food with Send food to who eats it off | `Guild.Rules` (left out for a kind bound personally or naming this character), `Guild.OfferExtras` (the template's checks), `Routes.Active` + `Routes.Member` (roster level and class per scan), `Routes.GuildFits` in `Routes.Matches`, `Routes.Takers` (own before guild), `Bags` `decide` (own characters first), `Routes.Divert` (`verdict.best` / `verdict.food`); `spec/guild_consumables_spec.lua`, critical path |
| Return to sender: only what the ledger shows was mailed and not mailed back; whole stacks; no system/COD/returned mail; shown like any recipient | `Returns.Owed`, `Returns.Split`, `Returns.Available` (needs `ledger`); `Bags.Evaluate` (no split for a hard keep; returns win over pins and picks); "back to" chip in `MailWindow` |
| A payback: only once picked on the row, to the player it owes who left a needs note, for an item this character makes that their idea names; never past a hard keep, a pin, a failed price call or a profession keep; its value capped at what's owed | `Paybacks.ChoiceFor` (`Routes.Divertible`), `Paybacks.Targets` (`Ledger.Debts`, `Needs`, `Ideas`), `Bags` `decide` (a choice after the bindings; `Paybacks.Result`); Return to sender still wins (`splitReturns`); `LedgerHooks` `valued` (materials, capped), the take's `craft` cap |
| A one-time move on the Leather board: only on the player's press; by mail only to someone who has a board (this account's characters here, a binding's or a guild rule's player in force, a player this account owes; not one whose every binding is skipped) or a bank alt that takes this visit's mail; past a pin for the visit and every rule of Mailworthy's own (2026-12-28), never past a hard keep, item data or Return to sender; a soulbound item by no mail, only between the vendor, the bank and the bags (2026-12-29: `Moves.OnlyBound`; `Bags` `tally` keeps it in `unmailable` wherever it was moved); forgotten at `MAIL_CLOSED` (vendor, bank: when the item leaves the bags) | `Moves.Set` (never while `Mailer.Busy()`), `Moves.People` / `Person` and `Moves.Refused` at every scan from `Bags` `decide` (returns and held stacks are split off before it), `UI.Changed` at Send, `Mailer.Blocker` (a plan's `person` mails need no bank alt), `Moves.EndVisit`, `Moves.Prune`, and at `BAG_UPDATE_DELAYED` for a stack that left the bags with no scan since; Always only from its button (`Board.Always`), or an answer to `Board.Questions` |
| What Always saves for one item: a binding for that item (never past a hard keep, a pin, a failed price call, Return to sender or Skip once; what a profession here keeps stays, but for a rule made here for it), or an auction pin under a bank pin's limits, only with a price source | `Moves.OfferFor` → `Routes.AddItem` / `Pins.Set(Pins.SELL)`; `Routes.Matches` (`Routes.ItemOf`), `Routes.Divert` / `Routes.Order`; `Valuation.Evaluate` (`PIN_SELL`); `spec/one_item_spec.lua`, the critical path's Always cases |
| The question after three visits changes nothing by itself | `Habits.Count` (writes only `habits`), `Board.Questions` (its buttons save what Always would; No: `Habits.Never`) |
| The needs note: only to the character just mailed counted materials, only its facts | `Paybacks.AfterSend` (`ShareNeeds`, `entry.counted`), `Paybacks.EncodeNeeds`; read only from the character it names (`HearNeeds`) |
| Never attach money | `Mailer` local `sendMail` (`SetSendMailCOD(0)`, `SetSendMailMoney(0)`) |
| No text, but Mailworthy's note in the first mail to a player who isn't one of this account's | `FirstMail.Body` (the only body `Mailer` local `sendMail` passes), `FirstMail.Remember` at `MAIL_SEND_SUCCESS` |
| Postage never leaves the character with less than 5s | `Mailer.RESERVE`, `Mailer.Affords`: `Mailer.Short` → `Mailer.Blocker` and `UI.SendState` / `UI.PostageText` (before Send); the postage check in `Mailer` local `sendMail` (each mail); money or postage the game won't say: nothing goes |
| Never mail a locked item | `Valuation.Evaluate` (first check); `Mailer.StillThere` |
| Never mail an item an active quest names | `Quests.For` → `Valuation.Evaluate`; `Mailer.StillThere`; `Vendor.StillThere` |
| Never mail a conjured item | `Conjured.Is` → `Valuation.Evaluate`, `Valuation.Unmailable`; `Mailer.StillThere` |
| Never mail the ammo the equipped ranged weapon fires | `Ammo.Is` → `Valuation.IsAmmo` → `Valuation.Evaluate` (kind `ammo`, flagged `hard`); `Mailer.StillThere` and the attached-stack check in `Mailer` (a weapon equipped mid-send); `Vendor.StillThere` |
| No bank alt, or skipped for the visit: its share stays | `Bags.HoldReason` / `settings.hold` in `Bags.Evaluate`; `Bags.SkipBankAlt`; `Mailer.Blocker` |
| A binding or return never overrides a hard keep | `Routes.Divertible` (`Valuation.HardKeep`); `Bags.Evaluate` before `Returns.Split` |
| Cap: at or above it the normal rule applies; green/blue against max(auction, vendor) | `Routes.Divert`, `Routes.Units`; `Valuation.DisenchantsHere` |
| Enchanting Gear switch | `Routes.GearBeaten` (in `Routes.Divert`); wire format `Guild.WireCap` / `ReadCap` |
| Me first, then friends, then guild | `Valuation.ProfessionKeep` / `NeededBy` → `Routes.Divert` returns nil on `neededBy`; `Routes.Order`; `Guild.Rules` / `Guild.Why` drop what this character has or bound itself. The one exception, a kept material at a spiking price going to the bank alt for the auction house: `Valuation.Spike` → `Routes.SellChoice` → `Bags` `decide` (never to a binding: the item's own verdict stays the keep) |
| The row pick and what it can't bypass | `Routes.Pick` / `Picked` / `ClearPicks` (`MAIL_CLOSED`), `Routes.Choices` (`Divertible`, then `Routes.Takers`: `ClassPriced`, `IsMe`); a bank-here row's Alt: `Routes.AltOffered` (`BankHere`, `settings.hold`, `HardKeep`, failed price, item data); `Bags.Evaluate` (returns carry no pick; `ApplySendSwitches` skips `altPick`); the saved side: `Routes.Choose` → `BankWhere.Set` (never while `Mailer.Busy()`), applied in `Bags` `decide` only through `Routes.AltOffered`, so the same checks at every scan; a profession's switch: `Valuation.ProfessionMode` in `Valuation.ProfessionKeep` |
| What is held for another character stays, or goes back only to that character of this account, only while Send back or Return to sender is on, never more than it stored; never past a hard keep; a vendor-pinned one follows the rules it had | `Held.Sent` / `Took` (the record) → `Bags` `takeHeld` → `Held.Split` / `Keep` / `Result` (`known`: `Characters.Mailable`); `Held.Release` for the row's Me; `MailWindow.ToggleSendBack` |
| What is taken out of the bank alt's bank to go back goes only to the character of this account that stored or mailed it, never more than that, shown in the preview, sent only by Send; never a hard keep, a lock or a vendor pin | `Stored.Claims` / `Assign` (units), `Stored.Refused` at the press → `Moves.Returning` → the scan's `Moves.Refused` / `GoesBack` (`Characters.Mailable`), as for every one-time move; `spec/stored_spec.lua`, the critical path's "taken out of the bank alt's bank to go back" |
| Re-check each slot right before attaching; what is attached is exactly what the mail attached | `Bags.StillThere` (shared with the vendor and the bank, whose stacks also say `bound`: a soulbound one and another of its link can be for two places) via `Mailer.StillThere` in `sendNext`; `Mailer.Mismatch` in `sendMail` (item ID, count and variant of every used slot against the mail's stacks; nothing on a slot or a tab it can't read); `Mailer.Blocker` (no `HasSendMailItem`: no send) |
| No price source: only whites and `Valuation.STAPLES` (recipes only to their binding) | `Prices.Source`; `Valuation` local `evaluate`; `Routes.Matches` + `Valuation.RecipeProfession` |
| Priced but no or stale price → bank alt, never a class binding; failed price call stays; grey stays (with a current auction price too when a vendor buys it: `Valuation.IsVendorTrash` in the local `evaluate`, kind `trash`) | `Valuation.Unpriced`; `Prices.Lookup` / `TSMUnit` (`failed`); `Routes.PriceKeep`, `Routes.ClassPriced` |
| Auctionator + TSM: the fresher price per item; a failed Auctionator call never replaced by TSM's | `Prices.Fresher` (from `Prices.Lookup`) |
| This account's own auctions change what an item is worth, never past a keep; counted once per auction-house mail; not at all where an expiry can't be told | `LedgerHooks` `commit` (a confirmed take) → `Auctions.Took` / `Kind` (a `seller` invoice's money, an expiry subject's item on system mail) / `Tracking`; `Bags` (`item.auctions`) → `Valuation.Own` in the local `evaluate`, after every hard keep, pin and profession keep; the guard (`own.spared`) |
| Bank pin mails to the bank alt (never past a hard keep, unloaded data or a failed call; never to a binding) | `Pins.Effective` → `Valuation.Evaluate` pin branch; `Routes.Divertible` (pinned) |
| A profession binding mails its materials and recipes whatever the price, under its cap | `Routes.Matches`, `Routes.Force` |
| A class binding takes its class skill's items (locked lockboxes, Comprehension scrolls) and its class's reagents whatever the price, under its cap; a rogue or a mage keeps its own, a character of a class its reagents | `ClassSkills.Of` / `Count` → `Bags` (`gatherFacts`: `item.classSkill`, `item.ownSkill`, `item.ownReagent` from `ClassSkills.ReagentSpell`); `Routes.SkillItem` (with `ClassSkills.Reagent`) in `Routes.Matches` / `Routes.Takers` (no `ClassPriced`); `Valuation.Evaluate` (`ownSkill` keep, `neededBy`; item data first: `notLoaded`); `Routes.Choices` (no pick when a binding names this character for it) |
| A Healing potions binding takes Classic's healing potions and a Mana potions binding its mana potions, never the other kind, whatever the price, under its cap, for the player named; no mana potion for a warrior or a rogue; never a suggested binding (a guild rule since 2026-12-10: the guild food or potion rule row above); a saved Potions binding (both kinds) becomes the two | `Routes.PotionsKind` and `Potions.Takes` (the binding's kind, `toClass`) in `Routes.Matches`; `Routes.Crafter` (the player named); `Routes.Add` (`Routes.POTIONS.healing` / `.mana`, `toClass`; `Potions.Offered`: no Mana potions binding for a warrior or a rogue); `Routes.AddTemp`, `Guild.DraftAdd` and `Guild.DecodePart` take crafting professions only; `RoutesUI.Options` (no potions row for a guild rule, no Mana potions row for a class without mana); `Routes.SplitPotions` / `MigratePotions` at PLAYER_LOGIN |
| The best bandage, healing potion and mana potion in the bags that this character can use stay, every stack, before any binding (a potions binding too); never past a hard keep or a pin; the row's pick and Return to sender still move one; off on the bank alt until set there | `BestKeep.InBags` (`Bags.Evaluate`, once per scan) → `item.best` (`gatherFacts`) → `Valuation.Evaluate` (kind `best`, after the hard keeps, the pins, the profession keep and the class keeps); `Routes.Divert` (`verdict.best`: only a binding naming this character); `Routes.Choices` (the pick), `splitReturns` (no hard keep: it goes back); `Config.Values` (`keepBest`, the bank alt's default), `BestKeep.On` (feature `keepBest`) |
| A buffed food goes only to the character of this account (this realm and faction, logged in with this version, never the bank alt) it is best for, shown in the preview like any recipient, or stays when that is this character; then to a Food binding's player, made on a press; never past a hard keep, a pin, a failed price call, a profession's keep or Return to sender; the row's switch puts it back on its own rule | `Bags` `gatherFacts` (`Food.On`, a consumable, not conjured) → `Food.Fact` (`Food.Of`, `Food.Plan` over `Food.Who`) → `item.food` → `Valuation.Evaluate` (kind `food`, after the hard keeps, the pins and the profession, class, best and spare-bag keeps) / `Bags` `decide` (`Food.Result` after `Routes.Divert`, behind `Routes.Divertible` and `neededBy`; `forMe` first); `Routes.Divert` leaves a `food` keep; a Food binding: `Routes.Matches` (`Food.TierFor`), `Routes.Takers`; `spec/food_spec.lua`, the critical path's food cases |
| A spare plain bag bigger than one this character uses stays (one per slot it beats; until the bank has been seen, only the carried bags count); one that isn't goes only to one of this account's other characters on this realm and faction whose recorded bags it beats, the highest level first, shown in the preview like any recipient; never past a hard keep, a pin, a failed price call or Return to sender; the row's switch puts it back on its own rule | `Bags` `planBags` (outside it: `Routes.Divertible`, `Valuation.Unmailable`, a bound bag, `settings.returns[itemID]`) → `HandDown.Plan` (`HandDown.Me`, `HandDown.Alts`: `Characters.Mailable` with a record in `MailworthyDB.bags`) → `item.handDown` → `Valuation.Evaluate` (kind `spareBag`, after the hard keeps, the pins and the profession, class and best keeps) / `Bags` `decide` (`HandDown.Result`, after `Routes.Divert`); `Routes.Divert` leaves a `spareBag` keep; `Mailer`'s credit → `HandDown.Sent`, `LedgerHooks` `commit` → `HandDown.Took`; `spec/hand_down_spec.lua`, the critical path's hand-down cases |
| A binding naming this character keeps the item here (not a recipe it already knows: regular rules), but for the player's own Alt, or any move of theirs on the board | `Routes.Force` (`forMe`), `Routes.Divertible`, `Mailer.Blocker`; `Routes.Divert` + `Recipes.Known` |
| The list can't change during a send | `Mailer.Busy` checks in `Pins`, `LocksUI`, `PinWarning`, `MailWindow` |
| Deposit all never uses an item: only on a press, only what the dock lists, the bank open and usable before every stack | `BankDock.Blocker` (the `BANKFRAME_OPENED` flag, `BankDock.Host`: a bank window shown, `BankFrame` or a bag addon's through `BagAddons.BankView`, and `BankFrame` shown out of sight where no known addon's window is up (as before bag addons were followed), never enough by itself; `C_Bank.CanUseBank`), the run token and combat check in `BankDock.Deposit`, `BankDock.StillThere` (`Bags.StillThere`), `BankDock.Kind` (no locked item); `spec/bank_dock_spec.lua` fails if an item is used |
| Taking out of the bank never uses, merges or drops an item: only on a press, one stack at a time, into an empty bag slot | `Stored.Take` (its run token; before every stack `Stored.Blocker`: `BankDock.Blocker`, combat, the cursor empty; the bank slot re-read; `Stored.FreeSlot`: an empty slot of a normal bag; what doesn't arrive within `WAITS` stops the run) by `C_Container.PickupContainerItem` / `SplitContainerItem` only; never both directions at once (`BankDock.Busy`); `spec/stored_spec.lua` fails if an item is used |

## 10. Tests

- **Shipping gate**: `spec/critical_path_spec.lua` (CI job `critical-path`); `verdict_kinds_spec` runs it
  again with every reason reworded and fails on any source line that compares a reason's text. AGENTS.md
  "Critical path" says what it covers and what a new way to mail must add.
- **Controller gate** (CI job `controller`): `dpad_reach_spec` (D-pad walk of every view;
  a new window or view adds its walk), `padkey_spec`, `nav_spec`, `ux_views_spec`,
  `no_gamepad_taint_spec`.
- **Guard rails** (AGENTS.md "Stability"): `spec/support/load_addon.lua` makes every error the addon catches
  (`Log.Caught`) fail the spec it happens in, unless the spec set `WowStub.expectErrors = true` first;
  `spec/support/helper.lua` (busted's `helper`, `.busted`) fails a spec at its end for one a `pcall`
  swallowed (`WowStub.caught`; also at the next spec's start and a file's end, for one caught in an
  `after_each`). An error caught and never logged is outside it. `guard_rails_spec` tests that, fails the
  usual wording of a caught error ("... error: %s") logged with `Log.Add`, fails two frames given one name,
  and holds the list of the buttons not built by `Widgets` (rows, the buttons under Blizzard's windows, the
  minimap's, PadKey's hidden ones), which only gets shorter.
- **The Leather board**: `board_model_spec` (layout, pure), `moves_spec` (what a move may and may not do), `board_spec`
  (the window by mouse and by controller), its walks in `dpad_reach_spec` and its cases in `critical_path_spec`.
- **Folding windows**: `fold_spec` (every window, the remembered folds at the merchant, the bank and the mailbox, the
  controller's R3 and the controller let go of a folded window).
- **Everything else**: one `<module>_spec.lua` per module (section 3; `util_spec` for `Util`; `suggest_spec` for
  `Suggest`, `MailSuggestions` and the short-lived bindings; `suggest_ui_spec` for `Routes.AltCrafters`, the login
  check and `SuggestUI`; `paybacks_spec` for `Paybacks` and `MailIdeas`; `payback_spec`
  for the meter and Mark part paid), plus
  `send_switches_spec` (Bags.ApplySendSwitches), `pin_mode_spec` (BA/BH, PinWarning),
  `peer_mark_spec` (Comms.Mark), `kept_auction_spec` (Valuation.Spike, a banked row's AH, the spike's own move and their texts).
- Run: `eval "$(luarocks --lua-version=5.1 path)"`, `busted --lua=luajit`, `luacheck .`
  (`.luacheckrc` lists every WoW global the code reads).
