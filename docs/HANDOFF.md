# Mailworthy handoff (2026-10-13)

Everything a new agent needs to continue Mailworthy from this directory. It
was built in one long session that started in the LedgerLink repo; this file
replaces that conversation. Read it fully, then `docs/PLAN.md`.

## 1. What Mailworthy is

A WoW **Forever** addon (client 1.60.1, `## Interface: 16001`; classic-style game,
retail-style UI code). At a mailbox, one button mails every bag item worth more on
the auction house (after fees) or disenchanted than at a vendor to the player's
**bank alt**; the rest stays in the bags for the vendor. The bank alt then sees
tags (AH / DE / Vendor) recomputed with fresh prices. Optional integrations:
Auctionator (prices, recommended) and Siz DisenchantValue (disenchant values; switches
on the disenchant comparison) and Disenchantry (back on CurseForge since 2026-10-22; no API,
so `Disenchant.lua` recomputes its expected value from the same era tables; a switch too).

The operator (repo owner) plays on a **Windows PC with a gamepad**, tests in
game, and pastes reports back. **Keyboard/mouse is the priority** ("if mouse/kb
doesn't work no one will use it"); the controller is a must-have bonus that
must never break the game.

## 2. Where things are

| What | Where |
|---|---|
| Repo | GitHub `sjdodge123/mailworthy` (public), default branch `main` |
| Design + phases + decision rule | [docs/PLAN.md](PLAN.md) |
| **Architecture map** (modules, data flows, events, hooks, SavedVariables, switches, Safety rule enforcement) | [docs/ARCHITECTURE.md](ARCHITECTURE.md) |
| Decision-rule research (bank category, server age, competition; beta build check 2026-10-20), **built** as rule v2 | [docs/ALGORITHM-RESEARCH.md](ALGORITHM-RESEARCH.md) |
| Blizzard source findings + **taint rules** | [docs/FOREVER-UI-NOTES.md](FOREVER-UI-NOTES.md) |
| In-game discovery history (U1-U20 results, rerun scripts) | [docs/DISCOVERY-SESSION-2.md](DISCOVERY-SESSION-2.md) |
| CurseForge setup, assets, path to v1.0 | [docs/CURSEFORGE.md](CURSEFORGE.md) |
| Controller UI screenshot (reference) | [docs/img/forever-mailbox-gamepad.webp](img/forever-mailbox-gamepad.webp) |
| Logo source / avatar / in-game icon | [media/logo.svg](../media/logo.svg), [media/logo-400.png](../media/logo-400.png), [media/logo-512.png](../media/logo-512.png), [Mailworthy/Textures/Icon.tga](../Mailworthy/Textures/Icon.tga) |
| **Target release UI** (mailbox window) | [media/ui-prototype.html](../media/ui-prototype.html) -> [.png](../media/ui-prototype.png) |
| **Target bank alt view** (tags + tooltip + summary) | [media/bank-alt-prototype.html](../media/bank-alt-prototype.html) -> [.png](../media/bank-alt-prototype.png) |
| **Bindings UI** (binding rows in the mail window, the friends window) | [media/bindings-prototype.html](../media/bindings-prototype.html) -> [.png](../media/bindings-prototype.png) |
| **UX pass** (current layout of the mailbox, settings and friends windows, 2026-11-06) | [media/ux-pass-prototype.html](../media/ux-pass-prototype.html) -> [.png](../media/ux-pass-prototype.png) |
| **Guild template UI** (member and guild master views, 2026-11-07) | [media/guild-template-prototype.html](../media/guild-template-prototype.html) -> [.png](../media/guild-template-prototype.png) |
| **Quality-of-life pass** (built: A the send path, B the window and controller, C controller names, E the trip line; G researched; D the locked items window, F the own-crafter offer; operator's picks 2026-11-09: controller reach to Send (chosen: D-pad Up from the top row jumps to Send), Stop and a receipt, postage check, Choose bank alt on the To line, two-way pagers, locked items window, settings redraw the list, own-crafter binding offer, mailbox-trip line, button names by controller: Xbox and Steam Deck) | [media/qol-prototype.html](../media/qol-prototype.html) -> [.png](../media/qol-prototype.png) |
| **Enchanting binding: the Gear switch and the cap ladder** (built 2026-11-11 with the operator's picks, panel 9; from a CurseForge comment) | [media/disenchant-binding-prototype.html](../media/disenchant-binding-prototype.html) -> [.png](../media/disenchant-binding-prototype.png) |
| **Here / Alt on a bank-here row** (built 2026-11-21: the row's pick button cycles Here -> Alt -> Friend / Guild; operator: "use the same ui interaction that the other toggle does"; visit-only, like every pick) | [media/bank-here-toggle-prototype.html](../media/bank-here-toggle-prototype.html) |
| **Suggested bindings and paybacks** (2026-11-22: every question answered; **phase 1 built**: suggested bindings for the party and your alts, While grouped / This visit / Bind, fold, Not now, lit rows, the chat line, Settings > Suggestions; **phase 2 built**: the pay-back meter on the owed notice and Mark part paid (notice and ledger window); **phase 3 built** (bags and ammo): the needs note (`N2`), payback ideas from the crafter's own recipes (`TierCheck.MyCrafts`), the ideas block and the profession window's chat line, the payback pick on a made item's row, "made for you" subject, unpriced paybacks at their materials capped at what's owed on both sides; **the rest of the table built** (2026-11-22): the gear note (`E2`), quivers and ammo pouches, armor / cloaks / shirts for empty slots by the class's armor type, wands, scopes, stones, potions, food, bandages, the best of each kind; pay back in kind (a player you owe as a This visit suggestion) | [docs/RECOMMENDATIONS.md](RECOMMENDATIONS.md); sheet [media/recommendations-prototype.html](../media/recommendations-prototype.html) -> [.png](../media/recommendations-prototype.png) |
| **Bank dock, a remembered Here / Alt, quick setup, a smaller ledger** (prototype 2026-11-29, operator: "Yes, all A" on its six picks; five PRs: **1 built**: a Here / Alt / Off switch per profession per character (`Valuation.ProfessionMode`, Settings rows; replaces the one Profession materials button, whose saved value an unset profession still follows) and the row's switch in place of the cycling pick button, Here and Alt saved per item per character (`BankWhere.lua`, `Routes.Choose`, the line under the lists with All <profession> and Undo: `MailFlip.lua`); **2 built**: the bank dock (`BankDock.lua`: the BH rows with the same switch, the bank alt's list, Deposit all through `Blocker` before every stack, the button under `BankFrame`, Triangle at the bank, `/mw bank`; `Widgets.FlipLine` shared with the mail window; in-game unknowns in README) ; **3 built**: quick setup (`SetupUI.lua`: bank alt, a switch per profession with the barely trained one pointed out, this account's other crafters to bind in one press and the guild's rules, the controls; Setup in the mail window's and the dock's title bar, `/mw setup`, a first-time notice); **4 built**: the owed notice on one line (about 68 px to 28: "You owe Bob 1g 49s", a small meter, "Send pays 70s", Ideas (N), Ledger...; Mark part paid only in the ledger window; payback ideas folded behind Ideas (N) until pressed, `MailworthyDB.ideasOpen`); **5 done**: `media/curseforge-description.html` and the gallery (01 and 04 redrawn, new `06-bank` and `07-setup`); **to do by the operator**: paste the description into CurseForge and upload the four images; **after v0.47.0**: the dock beside a bag addon's own bank window (operator: "is the new bank dock not compatible with bagonator's bank view?", "Yes, build it"; `BankDock.Host`, `BagAddons.BankView`, switch `bagAddonBank`): Baganator hides `BankFrame`, so Deposit all was refused there; Bagnon, ArkInventory and BetterBags keep it shown out of sight, so only the dock's place and the button were off) | [media/bank-dock-prototype.html](../media/bank-dock-prototype.html) -> [.png](../media/bank-dock-prototype.png), [-mail.png](../media/bank-dock-prototype-mail.png), [-setup.png](../media/bank-dock-prototype-setup.png) |
| **Wider windows, no cut labels, a Bags button** (built 2026-11-30; operator: "i dont like the ... collapsing labels. just make the window wider", "id like an open bags button on this screen", "i dont like the tooltips overlapping here and this window should dock to my bank window"): the mail window 640 wide (520), the bank dock 580 (440); a row's switch segments as wide as their labels (`Widgets.Grow`), the owed line's text at its own width; **Bags** on the mail window's button row (`ToggleAllBags`, mouse and keyboard only: with the controller UI on it would run SmartNavigation from addon code; switch `bagsButton`); the dock's row lines on one line each with the reason whole in the row's tooltip, and the dock on the bank window's left when its right has no room. Not seen in game. From the same message, a V tag at a 3s 3-day median while the last scan said 29s ("it might be worth the risk to ah it"): **built as the AH long shot** (operator's pick; `Valuation.LongShot`, ALGORITHM-RESEARCH 4.1 revised 2026-11-30): mailed for the auction house when today's or yesterday's scan is likely enough to hold: an estimated chance of selling (the spike's height, the item's own history, the units listed) times the gain less the deposit, less the postage, against the usual threshold (the four refinements of ALGORITHM-RESEARCH 7.5, operator: "can you do 1-4?"); labelled on the row, kept out of the total. Then **TradeSkillMaster's numbers in every auction verdict** (operator: "can we build out the tsm data integrations", pick "Every AH verdict"; `Prices.TSMSignals`, `Valuation.TSM`, ALGORITHM-RESEARCH 7.7): its market value caps the price, its sale rate counts the deposit, both sharpen the long shot; switch `tsmSignals`; whether Forever's TSM has region sale data is not known (`/mw report` says) | no sheet (screenshots in the session) |
| **Bindings for your alts' professions, suggested at login** (built 2026-12-06; operator: "For every alt i have when i log in, i want to suggest mailworthy bindings next login. so that my mail can automatically go to the right alt based on their profession"; picks 1A window and chat line, 2A the controller waits for the mailbox, 3A suggested: nothing bound without a press, 4A all eight professions, 5A once per alt and profession, 6A "Suggested bindings"): `Routes.AltCrafters`, `Suggest.LoginCheck`, `SuggestUI.lua`, Mail routing's Suggested (N)..., Quick setup's step 3 on the same rows. Not picked: binding automatically (3B), leaving First Aid out (4B), the bank alt's professions (4C), asking at every login (5B). Not seen in game (README, Beta unknowns) | [media/alt-bindings-prototype.html](../media/alt-bindings-prototype.html) |
| **Tester feedback on the windows** (2026-12-03, a tester on v0.50.0, forwarded by the operator: "mailworthy vendor menu needs to dock to the merchant window", "and needs to be collapsible, all of the windows should be"). **Docking: built.** The vendor dock had a copy of the bank dock's placer and none of its following: it was placed once, at `MERCHANT_SHOW`, and the game shows `MerchantFrame` from another event (`PLAYER_INTERACTION_MANAGER_FRAME_SHOW`, its interaction manager), so with the window not up yet the dock stayed in the middle of the screen. Now one helper for both docks (`Widgets.Dock` / `Widgets.Docker`): the vendor dock waits for the merchant window and opens beside it, and follows it at every refresh; `/mw report` has a `vendor dock:` line. Not seen in game. Not handled: an addon's own window in the merchant's place (BetterBags Next, TradeSkillMaster's vendoring window): README "Beta unknowns". **Collapsible windows: the operator's pick**, five options on [media/collapsible-windows-prototype.html](../media/collapsible-windows-prototype.html) (its own PR; picked the same day: "all As"). **Built** (`Widgets.Fold` in `Widgets.Window`): a `-` left of every window's X but the pin warning's hides the window and shows a bar of its own in its place (title, one line, `+`, X); hidden on purpose, so nothing can be pressed on it, `PadKey` lets go of the controller and any press that opens the window opens it unfolded; remembered (`MailworthyDB.folded`) for the mail window and the two docks, which then open folded by themselves (`Widgets.ShowFolded`) and close with their host (`Widgets.Close`); R3 folds with a controller (`padFold`); `UI.Send` refuses a folded window; switch `windowFold`. Mail routing's bar has no line yet (`RoutesUI.lua` was being changed by another PR that day). Not seen in game | `Mailworthy/Widgets.lua` (`Dock`, `Docker`), `spec/vendor_spec.lua` "docked to the merchant window" |
| **The Leather board** (a beta, built 2026-12-24 to 26, all 4 stages): the mailbox, the vendor's and the bank's window as one board per person and place; a press locks, an item is moved by its arrows, a drag or Square, for this visit unless Always is pressed; several at once; a board opened large, two side by side; all of the Bank shelf to the bank alt at one press (2026-12-28); no rule of Mailworthy's own holds an item the player puts somewhere (2026-12-28; `Moves.Refused` has what does), and a soulbound one moves between the vendor, the bank and the bags (2026-12-29); an item's tooltip and its "Equipped" comparisons stand beside the window, never over it (2026-12-29); Send back on the bank alt, and what is in its bank by character with a button to take it out and send it back (2026-12-29); a question after the same move on three visits (`Moves.lua`, `Habits.lua`, `BoardModel.lua`, `Board*.lua`; switch `leatherBoard`, on by default only in alpha and beta builds; **List** goes back to the window it was). Not seen in game | [docs/BOARD-PLAN.md](BOARD-PLAN.md) (the design, the rules it changes, the stages), README "Beta unknowns", first four rows |
| **Five requests from a player** (v0.56.0, built 2026-12-24; operator's picks of 2026-12-23): why is there a max binding (**100 to a list**, was 12: `Routes.MAX`); several alts with similar professions (**Highest skill first** among your own: `Routes.Order`); professions trained only for a quest (**Ask once at the mailbox**: `MailWindow.AskProfession`); the material lists against the current client (`tools/tiers/data.py`, PLAN "Check of 2026-12-24"); storage on an alt (**Held list + Send back**: `Held.lua`). None of it seen in game yet | README "Beta unknowns", first three rows |
| **Mail routing from Settings** (decided and built 2026-11-22; operator: "there should be a top level Mail routing button on the settings", then "go with B, move them, call it Mail routing"): a **Mail routing...** button on Settings' top row (B; not A, a third tab) opens the Friends window retitled "Mail routing" on its list (bindings + Add a binding..., guild rules on / off + Guild..., bank alt + Change...); Friends / Guild / Mail ledger leave Bags and more (no solo fold); the mailbox window's Friends... becomes Mail routing...; `/mw routing` added; D-pad reach | [media/settings-routing-prototype.html](../media/settings-routing-prototype.html) -> [.png](../media/settings-routing-prototype.png) |
| **UX and architecture review** (2026-11-15: tech debt, simplification proposals U1-U9 / A1-A10, what the branch built) | [docs/UX-ARCHITECTURE-REVIEW.md](UX-ARCHITECTURE-REVIEW.md); sheet [media/simplify-prototype.html](../media/simplify-prototype.html) -> [.png](../media/simplify-prototype.png) |
| **CurseForge gallery** (10 images, redrawn 2026-12-29 for the Leather board; order and when to post: `docs/CURSEFORGE.md`; keep them in step when a window changes) | [media/gallery/](../media/gallery/) (`*.html` -> `*.png`, 1600x900) |
| CurseForge description (paste into the project page) | [media/curseforge-description.html](../media/curseforge-description.html) |
| Wiki pages carried with a PR (copied into the GitHub wiki after merge) | [docs/wiki/](wiki/README.md) |
| Rebuild icon/avatar/TGA/screenshots | [tools/build-icons.sh](../tools/build-icons.sh) (Chrome headless + Pillow) |
| Package layout check (CI) | [tools/check-package-layout.sh](../tools/check-package-layout.sh) |
| Agent rules | [AGENTS.md](../AGENTS.md) (CLAUDE.md includes it) |
| Blizzard's Forever UI source | GitHub `Ketho/wow-ui-source-forever` (branch `forever`); read with `gh api repos/Ketho/wow-ui-source-forever/contents/<path>?ref=forever --jq .content \| base64 -d`, search with `gh search code --repo Ketho/wow-ui-source-forever "<term>"`. Snapshot of build 70205: `Bleakfiber/Blizzard-Interface-Assets---Forever-1.60.1.70205` |
| Sibling project | LedgerLink (CurseForge 1728299), a separate repo. Its `/rl probe` sections S5-S8 (v1.3.0-v1.3.3) were Mailworthy's first discovery tool: price addons, bag values, mail/AH/gamepad APIs, smart navigation dumps, the bag "More" menu recorder, AH deposits. LedgerLink's own rules (wire format owned by Raid Ledger) don't apply here |

**Same-named files trap:** LedgerLink also has `media/logo-400.png`,
`media/curseforge-description.html`, etc. Always use paths inside this repo.

## 3. Code (Mailworthy/, load order = .toc)

The short map is [docs/ARCHITECTURE.md](ARCHITECTURE.md); this table keeps each module's history.

| File | Role |
|---|---|
| `Core.lua` | namespace, SavedVariables (`MailworthyDB` account, `MailworthyCharDB` per char), event dispatch `ns.On/ns.Fire`, slash `/mw`, **feature switches** `/mw feature <name> on|off` (mailButton, padTriangle, padNav, padLock, altClickLock, slotBorder, ..., peerMark; logged at login) |
| `Log.lua` | account-wide diagnostics log (300 lines, trimmed 50 at a time; each line dated `MM-DD HH:MM:SS` since rl-companion reads it from the SavedVariables file) |
| `Blocked.lua` | records `ADDON_ACTION_FORBIDDEN/BLOCKED` blamed on Mailworthy, with the last command; chat line |
| `Characters.lua` | known characters (name "First Surname", realm, faction, class, level, professions); `Mailable()` = same realm+faction; SavedVariables marker per login/reload |
| `Gamepad.lua` | read-only helpers: button symbols (`Glyph`: `CreateAtlasMarkup` of Blizzard's icon for the active controller), button names for chat by `labelStyle` (`Name` / `NameFor` / `Fill` with `{PADRSHOULDER}` marks: R1 / L3 / Triangle for "Shapes", RB / LS / Y otherwise), API presence |
| `Locks.lua` | **item locks** (by item ID, per character; follow the item; slot locks migrate); Alt+click via `hooksecurefunc("HandleModifiedItemClick")`; L3 via read-only `SmartNavigation:GetCurrentButton()` |
| `Border.lua` | blue glow on locked items: Blizzard's quest border texture tinted blue, on bag buttons via `hooksecurefunc(frame, "UpdateItems")` on combined + individual bag frames (`RefreshAll` skips closed frames: opening one runs `UpdateItems`); shown only while the Mailworthy window is open (`Border.WindowOpen`: the window's `IsVisible`; `MailWindow` refreshes it from the window's `OnShow` / `OnHide`; operator, 2026-11-07) unless the `glowEverywhere` flag is set; a glowing item's tooltip says why (`Border.TooltipLine`, `TooltipDataProcessor`, switch `slotBorder`); a fresh lock flashes `Border.FLASH` (3 s) anywhere, via `Locks.OnChanged(itemID, locked)`; Forever's `EnumerateValidItems` yields nil buttons up to `GetBagSize()` (v0.22.0 errored on them), so `RefreshFrame` skips them. **The one drawing helper** for any item button: `RefreshButton(button, bag, slot, itemID, wanted, link)` (glow + decorators; decorators get `(button, bag, slot, itemID, link)`), `Clear(button)`, `DrawBagSlot(button, bag, slot, shownID)` (a bag addon's live slot: draws what is in it now, clears it when empty or showing another item), `AddRefresher(fn)` (run by `RefreshAll`) |
| `BagAddons.lua` | tags + lock glow in **Baganator** (corner widget `mailworthy_lock`: the tag sits on it, so it follows the player's corner; out of every corner = off; "ViewComplete"; legend under its backpack frame, never in its button row, where Baganator calls SetFrameLevel), **Bagnon** (`Bagnon.ContainerItem.Update` post-hook, installed at our ADDON_LOADED: BagBrother copies class methods into buttons when it builds them) **ArkInventory** (`ArkInventory.API.ItemFrameUpdated`) and **BetterBags** (its Events module's `item/Updated` / `item/Clearing` messages, drawn on the decoration button); live slots only (another character's bags cleared), legend under each bag window; switches `baganatorTags`, `bagnonTags`, `arkInventoryTags`, `betterBagsTags`; `/mw report` "bag addon: ..." lines. Picked by CurseForge downloads with a Forever build (2026-11-08) |
| `MailButton.lua` | "Mailworthy" button under the mail window on both tabs (children of InboxFrame / SendMailFrame, created at login); `Activate` toggles the window; controller on the Inbox gets an "R1 first" hint in its own controller's names (`InboxHintLine`; we never switch tabs) |
| `Nav.lua` | Mailworthy's **own** controller navigation for its window: nearest button within 45 degrees, top-left start, gold highlight; `Nav.Follow` (PadKey's watcher, every tick) keeps the highlight on the window on top and returns to the opener's button when that window closes (`Resume`) |
| `PadKey.lua` | Mailworthy's **own override bindings** (watcher every 0.1 s, re-apply when replaced, clear on focus loss, at `PLAYER_REGEN_DISABLED` and when the interface hides, Alt+Z): set `mail` (Triangle), `window` (Triangle, D-pad, Cross, Circle), `bags` (L3 lock) |
| `Prices.lua` | Auctionator adapter (`Lookup`: AH price per unit, age in days, exact, disenchant; nil without a price source), TradeSkillMaster adapter (`Source()`: "Auctionator" wins, else "TSM", else nil; `LookupTSM`: `TSM_API.GetCustomPriceValue` DBMinBuyout capped by DBMarket, no age / history; `SourceText()` for settings and `/mw report`), disenchant value from Siz DisenchantValue (`DisenchantValueOf`: `DisenchantValueAPI.GetValue(link)`, else Auctionator's call; `deSource`), vendor price (`GetItemInfo` 11th return), class ID, `DisenchantAddon()` / `DisenchantAddonInstalled()` (Siz DisenchantValue by its API table, Disenchantry by `DisenchantryDB`) |
| `Disenchant.lua` | era disenchant tables ported from Disenchantry 1.1.5 (MIT; original-era rows only, Forever's ilvl 21-30 weapon essence quirk) and the pure expected value (chance x average quantity x material price, nil when a material has no price); `Value(itemFacts)` prices materials through `Prices.MaterialPrice` |
| `Auctions.lua` | this account's sold and expired auctions per item (counted at confirmed takes of the auction house's mail; `MailworthyDB.auctions`, 30 days), handed to `Valuation.Own` by `Bags` (2026-12-03) |
| `Valuation.lua` | **pure** decision rule: settings (defaults + saved, disenchant follows the disenchant addon, `keepProfessionMats` on), profession materials (`PROFESSION_MATS` by skill line ID x trade-goods subclass, `NeededBy`, `CraftingProfessions`; `settings.professions` filled by `Bags.Evaluate` from `Characters.Professions()`), deposit, thresholds, keep reasons, no-Auctionator rule, `Money` formatting |
| `Quests.lua` | items an active quest asks for (`Quests.For(link)` -> quest title): quest log objectives of type "item" (`C_QuestLog`, Vanilla calls as fallback), matched by item name; cache dropped on `QUEST_LOG_UPDATE`; switch `questNeeds`. `Valuation` keeps them ("a quest needs it", a hard keep in `Routes.HARD_KEEPS`) |
| `Conjured.lua` | conjured items (2026-11-10: a Healthstone, white and unpriced, was on the list for the bank alt): `Conjured.Is(itemID)` = a known Classic ID (`ITEMS`: healthstones with their Improved Healthstone IDs, soulstones, spellstones, firestones, mana gems, conjured food and water; each checked against Wowhead Classic) or the tooltip's "Conjured Item" line (`C_TooltipInfo.GetItemByID`, text `ITEM_CONJURED`, English fallback; a found line is kept for the session, "not conjured" only once `C_Item.IsItemDataCachedByID` says the item's data is loaded and until the next `MAIL_SHOW`; `ReportLines` for `/mw report`). `Bags.Evaluate` sets `item.conjured`; `Valuation` keeps it ("conjured item", in `Routes.HARD_KEEPS`, `Valuation.Unmailable`: not listed in the window, `/mw scan` names it under NOT MAILABLE); `Mailer.StillThere` refuses one too. No switch (a safety rule) |
| `Bags.lua` | scan bags 0-5 (`LastBag()` = `NUM_TOTAL_EQUIPPED_BAG_SLOTS`: backpack, bags 1-4, reagent bag; `IsBag()` shared with Locks) -> slots -> items (grouped per link + bound + in-use), locks, prices, verdicts, totals; `/mw scan` report in the copy box (sends nothing) |
| `Config.lua` | saved settings (`MailworthyDB.settings` only what the player touched, `bankAlts[realm|faction]` set by a pick or by the bank alt itself via `SetBankAltHere`, `names` history); flags `minimapHidden`, `tagsEverywhere`, `glowEverywhere`; choices, auto-complete, steppers |
| `Widgets.lua` | window / button / label / legend helpers shared by all windows; every button carries a hidden green fill, lit by `SetToggled(b, on)` on toggles that are on (`IsToggled` for specs) |
| `Mailer.lua` | sending: plan 12 stacks per mail, re-check each slot, attach, zero money/COD, `SendMail` with no body (operator, 2026-11-11: text left a letter the recipient had to delete) but Mailworthy's note in the first mail to a player who isn't one of this account's (`FirstMail.lua`, 2026-12-01), chain on `MAIL_SEND_SUCCESS`; stops on failure / close / combat / 10 s; the player's Stop (`RequestStop`: between mails it stops at once and gives the attachments back; while a mail waits for the game's answer that mail is counted and logged first); postage (`Short`: the list's postage against `GetMoney`, refused by `Blocker`; `GetSendMailPrice` against `GetMoney` before each `SendMail`; both keep `RESERVE` = 5s on the character, `Affords`, operator 2026-11-14); a receipt per run (`Receipt`, `ReceiptText`: what went, to whom, its gain, the stacks that stayed and why; `Dismiss` when the player changes the list; one `PlaySound` when everything went; `GainOf` values a part-sent item by the stacks that went); a run stopped by combat / a closed mailbox / a timeout while a mail was with the game keeps it as `state.pending`, and a `MAIL_SEND_SUCCESS` that then comes is counted and logged (`credit`; before, that mail went unrecorded) (QoL pass A, 2026-11-09); a run id kills a stopped run's timers; records `MailworthyDB.mailed` (30 days) |
| `MailWindow.lua` | the window at the mailbox (`media/ux-pass-prototype.png`): To, binding rows (only while there are bindings: Skip once / Remove, Mail routing... (was Friends...)), Mailing rows (chip + gain), Staying rows (reason), total (its second line: fees, or the mailer's status), Send / Settings (no Close: X, Escape, Circle); `UI.Layout` sizes the window to the rows shown; the Send button is **Stop** while a run is on ("Stopping..." while a mail waits for its answer), greyed out as "Nothing to send" with an empty list and as "Postage: 3s 60c" when the player can't pay (`UI.SendState`, `UI.PostageText`; redrawn on `PLAYER_MONEY`); after a run the total box holds the receipt (`Mailer.ReceiptText`, with `UI.VendorLeft`) and chat gets it once; the receipt gives way when something new joins the list (`UI.Grew`); an empty list is read again every `UI.RECHECK` seconds by the tab watcher (`UI.RecheckEmpty`), since a greyed-out Send can't be pressed to re-read the bags (QoL pass A, 2026-11-09); pagers are two buttons, "<" and "2/5  >" (`Widgets.PagerBack`; the ledger's and the friends window's too), wrapping both ways; the controller's Up from the top row lands on Send when it can be pressed, and Down from the bottom row goes back to the top-left (`Nav.SetWrap`); with no bank alt a **Choose bank alt...** button (`MailworthyMailChooseAlt`) opens Settings on the picker (`SettingsUI.Show(opener, "pick")`) and the total box says what one would get (`UI.NoAltText`, `UI.EmptyText`); a setting changed in Settings redraws the list at once (QoL pass B, 2026-11-09); rows toggle item locks, and a row's tooltip says so under the item's own (`UI.TooltipLines`: "Mailing to Roknua." / "Click to lock: ...", "Click to unlock."; switch `tooltipLines`; the controller's highlight on a row shows the same tooltip with "Press", through `Nav.OnSelect`; the lines join each build of the tooltip through `TooltipDataProcessor`, `UI.InstallTooltip`, so a rebuild keeps them; during a send they say locks can't change; `Border` leaves its Alt+click line off a tooltip a row owns, `UI.TooltipItem(tooltip)`; operator, 2026-11-09); pages of 8 / 5. Opened on the Inbox, there is no Send button (a note says to open the Send Mail tab; v0.16.1's secure "click" button on `MailFrameTab2` never showed in game and was removed, operator 2026-11-06: "otherwise just don't show it"), and `MailworthyTabWatcher` moves the window to Send Mail when the player goes there (Mailworthy's code never switches tabs). Several recipients: `UI.Recipients(totals)` puts one line per recipient under "To:" (what, how many mails; `Bags` totals `byRecipient`) and the Mailing list is grouped by recipient. **Return to sender** (`MailworthyMailReturn`, `UI.ToggleReturns`, beside Settings, lit while on; the controller legend moved under the buttons). On the bank alt: "This is your bank alt" on the To line, its share held, a **Summary...** button (`MailworthyMailSummary`) where Skip once sits |
| `BankAlt.lua` | bank alt view: verdicts with no postage (`Verdict`: ah / de / v), tags on bag buttons (a `Border` decorator; by bag slot, else by link / item ID for views with no slot; `TagShown`, `LegendText` shared with the bag addons), tooltip lines via `TooltipDataProcessor` (Settings > In your bags > **Item tooltips**: full / short / off, `Config.Tooltips`; short = the tag line plus any warning, off = none; Border's lock / pin line follows it too; a CurseForge request, 2026-11-14), redrawn on `BAG_UPDATE_DELAYED` only when `Bags.Fingerprint()` changed (ammo stack sizes left out: each shot of a bow or gun fired a full re-valuation and a redraw of every bag-addon button, a CurseForge stutter report with Baganator, 2026-11-14) or `BankAlt.Waiting()` (an item's data or vendor price not loaded, on any list, or a failed price call); an ammo-only update just marks the cache stale (`Invalidate`), read again at the next hover or bag draw, as a friend's skills or hello do (`Comms.Hear`); `/mw report` "bag tags: N bag update(s) this session, M redrew the tags", summary window (`/mw summary`, the Mailworthy window's Summary... on the bank alt; the mail button only with `bankAltMail` off); switches `bankAltTags`, `tooltipLines`; setting `tagsEverywhere` |
| `AuctionatorTags.lua` | the bag tags on Auctionator's Selling tab (2026-11-08): a `hooksecurefunc` post-hook on `AuctionatorGroupsViewItemMixin.SetItemInfo` at login (Auctionator 340 builds the tab on first AH open, copying the mixin into its pooled buttons; the posting panel's icon calls the global mixin), the item's stacks (`info.locations` / `info.location`, `GetBagAndSlot`) the first stack still holding that item (`Pick`: the bags may change before Auctionator redraws), drawn by `Border.RefreshButton` like a bag button (BankAlt's tag and the lock glow, their weak tables; its link passed for a link fallback); redrawn with every `Border.RefreshAll` (`Border.AddRefresher`: bags, prices, locks, the lock flash's end); shown where the bag tags are (`BankAlt.Active`); `/mw report` counts `BankAlt.TagShown` on visible buttons. Switch `auctionatorTags`; `/mw report` "auctionator tags: ..." |
| `SettingsUI.lua` | settings window, two views (`UI.View`): main (bank alt row with Change..., "What gets mailed": steppers, 2/8/24h, disenchant, profession materials; "In your bags": tags, glow; "More": friends, summary, minimap; the prices source) and pick (opened by Change..., or Choose... while no bank alt is set; the settings always open on main, a bank alt is optional since v0.28.0: known characters, "This character is my bank alt" for a second account, optional typed name with "not seen" second press, Back); a pick returns to main; controller via `PadKey` set `settings` (works away from the mailbox) |
| `MinimapButton.lua` | LedgerLink's minimap button (click: settings; drag: move); its tooltip carries `Trip.TooltipText()` ("Worth mailing now: ..."); feature `minimapButton` |
| `Report.lua` | `/mw report` (one copyable report: build, controller, switches, bank alt, settings, locks, last send, bindings, peers, blocked actions, log), the copy box `/mw scan` uses, and the AH sale-mail reader (house cut). Replaced the discovery self-test in Phase 5 |
| `Classes.lua` | class-only items (`Classes.Of(itemID)` -> `{ MAGE = true }` from the tooltip data's "Classes: ..." line, cached; `Token` for names and C_Club class IDs; `Mine`); class bindings in `Routes` read it, only when one exists |
| `Potions.lua` | **a Potions binding** (2026-12-03; a tester: "still not seeing potions binding options"; operator's picks 1A to 5A on [media/potions-binding-prototype.html](../media/potions-binding-prototype.html), docs/ALGORITHM-RESEARCH.md section 10): Classic's 12 healing and mana potions by item ID (`HEALING`, `MANA`; `Paybacks` reads the same tables), `Takes(itemID, kind, class)` (the binding's own kind only; no mana potion for a warrior or a rogue). **One binding per kind since 2026-12-04** (operator: "i want separate bindings for healing and mana potions"; picks: two rows replace the one, a saved Potions binding is split in two, no Mana potions row for a warrior or a rogue, the names "Healing potions" / "Mana potions"; ALGORITHM-RESEARCH 10.1): `Routes.Add(name, Routes.POTIONS.healing | .mana, { class })` saves `{ to, potions = "healing" | "mana", toClass }`; `Routes.Matches` takes them like materials (whatever the price, under the cap), the mail goes to the player named. 0.51's and 0.52's `potions = true` becomes the two at login (`Routes.MigratePotions`). Mail routing's step 2 has the two rows under the class row (`RoutesUI.Options`, eleven rows). Never a guild rule or a suggestion; nothing but the lock keeps a potion here. Open: every potion (1B), elixirs and flasks (1C), food and bandages, and a guild rule in a message of its own (4B) were not picked |
| `BestKeep.lua` | **Keep my best bandage and potions** (2026-12-06; operator: "keep the highest level bandage in the inventory, but V the rest", then "the same logic should apply for health and mana potions, if the class of the player can use mana"; picks: every stack, me first before a potions binding, a Settings toggle off by default on the bank alt, "the best bandage you can use (First Aid 225)"; docs/ALGORITHM-RESEARCH.md section 11): 10 bandages by item ID with their First Aid skill, the 12 potions' levels; `InBags` picks the best usable one of each kind per scan (`item.best`), `Valuation.Evaluate` keeps it (kind `best`, no hard keep, no tag), `Routes.Divert` leaves it (only a binding naming this character takes it). Replaces pick 3A of 2026-12-03. Setting `keepBest` (per character, `Config.CHARACTER`), feature `keepBest` |
| `Food.lua` | **Send food to who eats it** (2026-12-09; operator: "I want each category of food to be routed to the optimal alt", "do some research and find key words"; all As on `media/food-routing-prototype.html`; docs/ALGORITHM-RESEARCH.md section 14): `KindOf` (the key words after "well fed", six client languages), `Roles` / `Plan` (pure: who a food is best for), `Who` / `Fact` (this scan's characters and an item's place), `Result` / `Choice` (the mail verdict and the row's "Friend" segment), the Food binding's kinds of eater (`GROUPS`, `TierFor`); talents are recorded by `Characters.Talents` |
| `HandDown.lua` | **Hand down bags** (2026-12-06; operator: "automatically route bags to alts when they're no longer bigger than any used locally. include bank bags"; picks: highest level first, to the alt any price, a bigger one stays, stays until the bank is seen, "Hand down bags"; docs/ALGORITHM-RESEARCH.md section 12): `Plan` (pure: where each spare bag goes), the bag records (`MailworthyDB.bags`: `Record`, `Carried`, `BankBags`, `Me`, `Alts`, `Sent`), `Result` / `Choice` (the mail verdict and the row's segment), `On`, `ReportLines`; `Bags` `planBags` splits a group into shares, `Valuation.Evaluate` keeps (`spareBag`), `decide` mails |
| `ClassSkills.lua` | **class skills** (2026-11-20): a rogue's locked lockboxes (`LOCKBOXES`, Classic's IDs; else the tooltip's `LOCKED` line or "Requires Lockpicking"; `Opened(bag, slot)`: the slot's own tooltip has lost "Locked") and a mage's Comprehension scrolls ("Requires Comprehension (N)", `ITEM_MIN_SKILL`); `Of(itemID)` cached like `Conjured`, `Opened` is true / false / nil (unknown), `Count(itemID, groups)` = a kind's lock states over every bag group (a binding takes a kind only while every box is known locked, a rogue keeps it while any is locked or unknown); `Bags` sets `item.classSkill` / `item.ownSkill` only on a rogue or mage or with a binding for that class; `/mw report` "class skills: ..." |
| `Ammo.lua` | ammo (2026-11-14: a hunter's arrows were listed for the bank alt; operator: "Matching type only"): `Ammo.Equipped()` = the projectile subclass the ranged slot's weapon fires (`GetInventoryItemID("player", INVSLOT_RANGED)` + `GetItemInfoInstant`; bow / crossbow -> arrows 2, gun -> bullets 3; a wand, thrown or nothing -> nil), pure `Fires` / `Matches`, `Is(link)`, `ReportLines`. `Bags.Evaluate` reads the slot once per scan and sets `item.ammo`; `Valuation` keeps it ("ammo", after the tool keep, in `Routes.HARD_KEEPS`: no pin, binding, pick or return takes it); on the Staying list ("ammo for your ranged weapon"); `Mailer.StillThere` refuses one too (a bow equipped since the preview). No switch (a safety rule) |
| `SuggestUI.lua` | **the Suggested bindings window** (2026-12-06, [media/alt-bindings-prototype.html](../media/alt-bindings-prototype.html)): the alts' crafting professions as rows (`Routes.AltCrafters(bankAlt)`: `Characters.Mailable`'s saved professions; never the bank alt, a profession this character has, one the player's own bindings give to a friend or this character, a declined pair (alts sharing a profession are all listed since 2026-12-24); a guild rule doesn't hide a row), Bind (`Routes.Add`, account scope, default cap, Gear switch on for Enchanting) / Bound (takes back one made here), Not for <name> (`Routes.DismissOffer`, undone by a second press: `Routes.RestoreOffer`), Bind all (every open row), Mail routing.... `Suggest.LoginCheck` opens it 5 s after `PLAYER_LOGIN` when a pair is neither bound nor in `suggestSeen` (the mailbox block's store: a suggestion looked at there opens nothing here), with one chat line a session; in combat it waits for `PLAYER_REGEN_ENABLED`; with the controller UI on, for `MailWindow.Show` (`Suggest.MailboxOpened`), because a free-standing window of ours takes the D-pad (PadKey set `settings`). Showing it marks its rows seen. Codex review (2026-12-06, seven findings, all fixed): Bound takes back only the binding the window made and nobody changed since; the controller's window closes at `MAIL_CLOSED` and doesn't open in combat; a line that doesn't fit widens the window, then is cut with its whole text as the tooltip's title; a press reads its row again (a pair declined in the mailbox block meanwhile); a folded window opens as it was; a damaged entry in a saved professions list is skipped (`Routes` `ownSkill`). Switch `altBindings` (and `crafterOffer`, Settings > Suggestions). Open questions for a later pick: a class binding for a rogue or mage alt is still not suggested anywhere |
| `Suggest.lua` / `MailSuggestions.lua` | **suggested bindings** (2026-11-22, phase 1 of docs/RECOMMENDATIONS.md; operator's answers there): `Routes.Suggestions` grows the own-crafter offer to the party (a guild member's profession from the roster, anyone else's from their Mailworthy's hello) and the account's own characters, never a guild member outside the group. Short-lived bindings `Routes.AddTemp`: **While grouped** (a party member; `Routes.GroupChanged` on `GROUP_ROSTER_UPDATE` ends it) and **This visit** (an alt; ends at `MAIL_CLOSED`); in memory only, so a `/reload` ends them too. The block: one suggestion keeps the one-line offer layout (with Not now), several get a heading (Fold, remembered; More; Not now) over three rows; a not-yet-seen one reopens a folded block, comes first, tagged "new"; a row's buttons light the list rows it takes; never a price (operator: "if we have the value listed people might think twice"). Chat line away from the mailbox once per player and profession a session ("Dorn Ashby is in your group: their Blacksmithing could use your Copper Ore x20 at your next mailbox."), never in combat. Off: Settings > Bags and more > Suggestions (`hideSuggestions`), or `/mw feature crafterOffer off`. Kept button names `MailworthyMailOfferBind` / `MailworthyMailOfferNot` for row 1 (the offer's specs). |
| `Routes.lua` | **bindings to yourself** (2026-11-14): `Routes.Add` takes this character (never a class), the friends window lists it first (`Routes.Me`); here its materials stay (`Routes.Force`), the guild rule for that profession is left out (`Guild.Rules`, personal wins), the account's other characters mail them here. **row picks and me first** (2026-11-14): `Divert` leaves what this character's profession keeps (`verdict.neededBy`, an enchanter's `deHere` included) to it; `Divertible`, `Units` (a gear piece's cap counts its vendor price), `Force` (the mail verdict, or a keep for a binding naming this character); `Choices` (bindings that take the item, `Order` order, tiers aside), `NextPick` / `Pick` / `Picked` / `PickLabel` (Me / Friend / Guild), cleared at MAIL_CLOSED; `Bags.Evaluate` applies a pick and sets `item.choices` / `item.pickState`; the mailbox window's rows carry the button (`MailworthyMailPick<i>` / `MailworthyStayPick<i>`, `UI.PickLines`, `UI.PickFor`). `Valuation.DisenchantsHere` (Enchanting, a green or blue piece worth under `settings.deHereCap`, default 10s): kept, tag DE; soulbound items keep their vendor value and show V (`BankAlt.Refresh` tags the unmailable list; the vendor window still needs a vendor pin). **the own-crafter offer** (QoL pass F, 2026-11-09): `Routes.Offer(scan, bankAlt)` finds the one binding worth offering to a known character of this account (`Characters.Mailable`, its saved professions and ranks): the items no binding takes today (the bank alt's share, mailed or held) that `Routes.Divert` would send it, never to this character, the bank alt, for a profession this character has or any binding already names; `DismissOffer` / `OfferDismissed` (`MailworthyDB.crafterOffers[realm|faction]`, lazily created, no migration); the mail window shows it (`UI.OfferText`, `MailworthyMailOfferBind` / `MailworthyMailOfferNot`, switch `crafterOffer`), Bind is `Routes.Add`: an ordinary account binding, in the preview before Send; critical path: accepted by mouse and by controller, left alone, declined. **bindings** (2026-10-26): a crafting profession's materials to one player (`MailworthyDB.routes[realm\|faction]` for all the account's characters, `MailworthyCharDB.routes` for this one; this character's win). Pure `Divert(item, verdict, price, settings, routes)`: route `friend`, `to`, `what`; never over a hard keep; at or above the binding's `cap` (copper per unit, `CAP_STEPS`, 5g default, nil = none) the normal verdict stands with `capped`. `SkipOnce` per mailbox visit. `Candidates()`: party / raid units, guild via `C_Club` (`GetGuildRosterInfo` fallback), known characters, peers; `Clean` drops "-Realm". Pure `Crafter(route, peer)` / `Recipient(route)`: the bound player, or the character of theirs that has the profession (from their hello) **The Gear switch** (2026-11-11): `route.gear` (`Routes.GEAR_DE`), `Routes.TakesGear` / `IsGear` / `GearText` / `GearBeaten` / `ToggleGear`; `Routes.Divert`'s fourth return; `CAP_STEPS` from 50c, `DEFAULT_CAP` 10s |
| `TierData.lua` | **generated** by `tools/tiers/build.py` from `tools/tiers/data.py` (edit those, rerun): `Tiers.DONE` (rows), `Tiers.KEEP` (items kept beyond the subclasses), `Tiers.CONVERT` (leather up-conversions). Source: the 2026-11-06 recipe-by-recipe research of every profession, checked against Blizzard's Forever Game Data API the same day (PLAN "Material tiers") |
| `Tiers.lua` | **material tiers** (2026-11-06): the rules over `TierData.lua`'s tables; pure `Threshold`, `Outgrown`, `OutgrownNames`, `PastText`, `Step`, `WorthConverting` (a leather past its recipes stays while converting it pays at the AH). First Aid cloth: the next bandage's learn skill; the rest: the last recipe's grey, through the profession's own parts. No row = never outgrown. Used by `Valuation.NeededBy` (own rank) and `Routes.Matches` (the recipient's `route.skill`). Switch `tiers`; all of it only while `keepProfessionMats` is on |
| `TierCheck.lua` | **tier check** (2026-11-06): reads the player's own profession window when it opens or its list changes (`C_TradeSkillUI`: learned recipes' `relativeDifficulty` and schematic reagents; Classic globals as a fallback; linked / guild / NPC windows skipped), saves `MailworthyDB.tierCheck[char key][skill line]` (rank, time, recipe count, source, per reagent the hardest non-grey recipe using it, through the profession's own trade-goods and consumable parts, or false; and `findings`, the comparison with the table as `/mw report` prints it, item by item, so the SavedVariables file alone answers it for rl-companion). Pure `Summarize`, `Findings` (table says done, window says still used; First Aid cloth exempt), `FindingText`; `ReportLines` for `/mw report`; `Annotate` gives `Bags.Evaluate`'s profession entries `stillUsed`, which `Valuation.NeededBy` keeps. No frames, no hooks. Switch `tierCheck` |
| `Comms.lua` | hellos between Mailworthys (`C_ChatInfo`, prefix `Mailworthy`): `H2\|<own crafting skill lines>\|<Name=ids;...>` (the account's other crafters here) / `A2` / `S2\|<id:rank,...>\|<Name=id:rank;...>` (skill ranks after each hello, and again at the mailbox after a skill-up crosses a tier: `Steps`); peers in `MailworthyDB.peers[realm\|faction]` (60 days); throttled; everything received is validated data; a copy of a message heard on a second channel within 5 s is dropped (`Duplicate`: GUILD + PARTY); `GROUP_ROSTER_UPDATE` says hello only when someone new is online in the group (`Joined`); one log line per hello. Switch `comms`. **Mailworthy mark** (2026-11-08): `Runs(name)` (this character, the account's characters here, a peer, a character a peer's hello listed) and `Mark(name, text)` put the addon icon (`MARK`, a `\|T...\|t` escape) after a name in our own font strings: friends / guild window (candidates, step 2, binding and rule rows, the template's author), the mailbox window's "To:" lines, binding rows and pay-back line, ledger rows, the settings' bank alt row and picker; each window's footer (`Widgets.Footer`) then shows `MARK_KEY` "(icon) runs Mailworthy" (no hover needed). Not marked: item chips (84 px), the Send button (the "To:" lines above it carry the marks), hints and chat lines. When the names behind the marks change (a new peer, or a peer's characters or professions changed), `OnMarksChanged` redraws the open windows once per burst (`MARK_DELAY` 1 s; the mailbox window from the scan on screen, `Refresh(true)`); other packets redraw nothing. Switch `peerMark` |
| `Guild.lua` | **guild template** (2026-11-07): rules (one per crafting profession, each a binding to one guild member) published by the guild master or the rank below (`PUBLISHER_RANK` 1) over Comms on GUILD only: `T2\|<rev>\|<author>\|<i>/<n>\|<skill line>=<Name>:<cap>` per rule, `Q2\|<rev held>` asks; any holder passes a copy on (`answerSoon`: 1 s for an officer, 2-6 s otherwise, cancelled when another copy as new goes out). Receiver needs the sender in its roster and the author at rank 0-1 (`RankOf`: C_Club `guildRankOrder` - 1, `GetGuildRosterInfo` fallback; an unknown name waits for `GUILD_ROSTER_UPDATE`), drops rules for non-members, newest revision wins (never > 10 min ahead); an author hearing a revision in its name missing from `guildPublished` republishes (`correct`). `MailworthyDB.guildTemplates[realm\|faction\|guild]` = { rev, from, rules, use = nil/true/false }; drafts in `guildDrafts`. Opt-in once (`use`), one-press off (`SetUse` / `ToggleUse`). `Rules(personal)` = what `Routes.List` appends (scope "guild", key "guild\|..."): none while off, minus professions this character has, professions bound personally, rules naming this character. Everyone asks at login (12 s) with the revision held. Switch `guildTemplate` The Enchanting rule's Gear switch (2026-11-11): `rule.gear`, on the wire an odd cap (`Guild.WireCap` / `ReadCap`, `GEAR_NO_CAP`), `Guild.DraftToggleGear` **Food and potion rules** (2026-12-10, `media/guild-food-prototype.html`): one player per kind of eater and per kind of potion, held apart (`guildExtras`, messages `C2` / `D2`, own revision), bindings with scope `guild` held to the roster's level and class by `Routes.GuildFits`. |
| `Version.lua` | "your Mailworthy is out of date" (2026-11-08): a release build sends `U2\|vX.Y.Z` after each hello (Comms; older Mailworthys drop unknown kinds; fields after the version are left out, for later builds). `Parse` takes exactly `v<1-4 digits>.<1-4>.<1-4>`, at most 16 characters: a dev checkout (the packager's placeholder) and alpha/beta tags don't parse, so they never send and are never told. A peer's version is kept as `release` on its `MailworthyDB.peers` entry (survives its next hello, goes with the peer after 60 days). Newer than ours: one chat line a session (`ChatText`, only when heard live, not at login), `Text()` in the Mailworthy window's footer (first line) and under the settings' Prices line (the window grows 20 px), and a `/mw report` line. Not relayed (one bad claim would spread; guild hellos already reach every online guild Mailworthy). Switch `versionNotice` (sending follows `comms`) |
| `Stale.lua` | stale auction prices (2026-11-06): freshness = days since Auctionator saw the freshest of 12 everyday trade goods (`WATCH`, `GetAuctionAgeByItemID`); the scan day goes out as `F2\|<server day>` after each hello (Comms; older Mailworthys drop unknown kinds) and peers' days are kept in `MailworthyDB.fresh[realm\|faction]` (60 days; separate from `peers`, so bindings data is untouched). Pure `Nudge(ownAge, freshest, today, maxAgeDays, nudgeDays)`: nil up to `NUDGE_DAYS` (3, operator 2026-11-06), "self" past that (`ignored` past `maxAgeDays`, 7: those items stay in the bags), "peer" when someone heard in 14 days scanned within 2 days. Shown as "!" on the mail buttons, a line at the top of the Mailworthy window, and (peer only) one chat line at `MAIL_SHOW`; logging in stale sends an ask so fresh peers answer. Display only. Switch `staleNudge` |
| `Ledger.lua` | **mail ledger** (2026-11-07): the log of every mail sent (Mailer's own, recorded with exactly what it attached; Blizzard's Send button via a `SendMail` post-hook and the Send Mail tab read as it changes) and every item / gold taken (`TakeInboxItem` / `TakeInboxMoney` / `AutoLootMailItem` post-hooks, `MAIL_SUCCESS` / `MAIL_FAILED`, leftovers at `MAIL_CLOSED`); `MailworthyDB.ledger[realm\|faction]` = { log (newest 2000), players (running totals: received, sent, settled, item names), expect (senders' values), outbox (values waiting for a player) }. `Net(name)` = received - sent per player (`Owner` merges two peers only when each one's hello lists the other); `Debts()` lists only players with net > 0 (operator: never "who owes me"); `MarkPaid`; `ExportText`. Values: own price at send (`Valuation.SmoothedPrice`) with its scan age; received: the sender's `M2` whisper value and scan age (mail id, stack k; v0.25.0's `V2` still read) against our own price that day (`PriceThen`: last scan, else Auctionator's history), the fresher scan wins (`Pick`; tie or unknown age: the sender's, at most `PRICE_CAP` 3x own), else own price at take; a value other than the sender's goes back as `R2` naming the mail id and stack (`HearAnswers`: the sender's log and balance take it, once, within 3x either way). Switch `ledger` |
| `Contributions.lua` | **guild contributions** (2026-11-08, Raid Ledger ROK-2148): what this account's characters mailed because of a guild template rule, for Raid Ledger's guild contributions widget. `Routes.Divert` gives a guild rule's result `guild = { key, profession, rev }` (`Guild.Rules` carries `rev` and `guildKey`); `Mailer` at `MAIL_SEND_SUCCESS` turns it into `Contributions.Tag(mail)` (stack units of the guild-routed stacks), the ledger's sent entry gets `scope = "guild"` and `guild = { key, profession, rev }` (Export log: "guild rule: Enchanting"), and `Count` adds the units to `MailworthyDB.guildGiven[realm\|faction\|guild][lower name] = { name, total, since, days = { [UTC day] = units } }` (35 days kept; never mail to `Ledger.IsOwn`; apart from the log, so its pruning never touches it; `Migrate` at login cleans damaged tables). The read-only global **`MailworthyAPI.v1.GetGuildExport(guildName)`** (`Export` -> pure `Build`): Raid Ledger's exact contract block, fresh tables, never an error, nil when nothing; peers filtered by a roster read (`Roster`: read at every call, and on `GUILD_ROSTER_UPDATE` at most every `ROSTER_GAP` 10 s with one trailing read, so a member who left drops out; the session's last read at logout; day buckets only up to today; export errors kept in memory for `/mw report`, never logged). `/mw report` "guild contributions: ..." (counts only). No switch (operator: no consent switch). **Shared in hellos** (operator, 2026-11-08: "Yes, share in hellos"): `G2|<asOf>|<i>/<n>|<total>|<since>|<days back>:<units>;...` (`Encode` / `DecodePart`, at most `WIRE_PARTS` 4 messages) carries the sending character's own counter only (no name in it: nobody speaks for another), on GUILD only, after the hello (`Comms.Announce`) and at `MAIL_CLOSED` after a counted mail (`Share`); `Hear` takes it from GUILD only, never from this account's characters, asOf never in the future, days never above the total, the newest asOf wins, into `MailworthyDB.guildHeard[key][lower name]` (dropped after `HEARD_DAYS` 60 by `Migrate`); the export adds those givers while they are on the roster, never over this account's own, each with `asOf`. Information only: nothing reads `guildHeard` but the export |
| `Returns.lua` | **Return to sender** (2026-11-08): a per-visit toggle (off at `MAIL_CLOSED`); pure `Owed(log, me)` = per item ID, per sender, what this character took from their mail (no system, COD or returned mail) less what it mailed them since, the latest sender first; pure `Split(slots, owed)` = whole stacks, biggest first, never past what's owed. `Bags.Evaluate` (`settings.returns`) files those stacks under Mailing with route "return" (`Bags.Part`; the rest of the item is valued as usual); never a hard keep. Mailer sends them in their own mails ("Mailworthy: returned to you" (numbered "1/2" only when that player gets more than one)). Switch `returnToSender` (needs `ledger`) |
| `Held.lua` | **held, and Send back** (2026-12-24; operator's pick of 2026-12-23, "Held list + Send back"): what a main stores on the bank alt (BA) stays there, held for it, until Send back at the mailbox mails it back; what was put on its board to be sold stays there for the auction house (2026-12-28); limits (bags only, not the bank; since this version; this account) in its header |
| `Stored.lua` | **what is in the bank alt's bank, by character** (2026-12-29; operator: "I want a Bank Alt column on the bank screen for my alt looking at the bank ... have a button to mark to send back + extract"): whose each stack is (Held's record, then the mail log), Send back = out of the bank and marked for the next mailbox, Take out for the rest; drawn by `BoardStored.lua`, the bank board's second column. Not seen in game |
| `Trip.lua` | "worth a mailbox trip" (QoL pass item 9, 2026-11-09): on `BAG_UPDATE_DELAYED` (and `PLAYER_REGEN_ENABLED`), away from a mailbox (`MAIL_SHOW`..`MAIL_CLOSED`, or `MailFrame` shown) and out of combat, `FreeSlots()` (`C_Container.GetContainerNumFreeSlots` over bags 0..`NUM_BAG_SLOTS`, family 0 only: the backpack button's number; nil when the call fails for any bag, Codex review) at or under `THRESHOLD` (4) runs `Bags.Evaluate()` with the saved settings, only when `scanKey` (every slot's item and count, the scalar settings, the bindings) changed since the last scan (Codex review: the free count alone missed junk swapped for ore; prices arriving later don't rescan); above the threshold nothing is scanned and the cache is dropped. `Summary(scan)` = `{ items, gain }` or nil when the mail list is empty (no bank alt / on the bank alt: only a binding's mail counts, as `Bags.HoldReason` holds the rest). One chat line a session (`ChatText`; until `/reload`), and `TooltipText()` for the minimap button from the cached result (cleared at `MAIL_SHOW` / `MAIL_CLOSED`; nil once `Bags.HoldReason()` differs from the scan's). Display only. Switch `tripNudge` |
| `LedgerUI.lua` | the ledger window (`/mw ledger`, Settings > Mail routing... > Mail ledger..., the Mailworthy window's pay-back line): rows "Bob: 10s more than you've sent back" + what they sent + Mark paid (two presses), Export log... (the copy box) |
| `LocksUI.lua` | the locked items window (QoL pass D, 2026-11-09; `/mw locks`, Settings > More > "Locked items (N)..." = `MailworthySettingsLocks`, in the slot beside the Minimap button, so the Settings window did not grow): `Locks.List(also)` (by name; `count` from `Locks.BagCounts()`, bags 0..`Bags.LastBag()`), rows "link  x9 in your bags" / "not in your bags" + Unlock (`MailworthyLocksUnlockN`, `Locks.ToggleItem`), 6 a page, two-way pager on the bottom row beside Done (`Widgets.PagerBack`); the only way to remove a lock on an item that left the bags. A row unlocked here stays as "unlocked" with **Lock** until the window closes (undo; the list and the controller's highlight don't jump); no lock change during a send (`Mailer.Busy`, the hint shows `MailWindow.BUSY_LINE`, like the mail window's rows); redraws on `Locks.OnChanged` and `BAG_UPDATE_DELAYED`; `Nav.Attach` + PadKey's free-standing windows; walks in `dpad_reach_spec`, behaviour in `locks_ui_spec`. `Locks.PrintList` (the old chat line) is no longer called |
| `RoutesUI.lua` | the **Mail routing** window (was the friends window, 2026-11-22: `/mw routing` / `friends` / `bindings`, Settings' Mail routing... on the tabs' row, the Mailworthy window's Mail routing...; always opens on the list, which ends with the guild line (Guild rules: on / off, Guild...), the bank alt line (Change...) and Mail ledger...), three views (`UI.View`): list (the guild template line first, when there is one or this character can publish: "Guild rules: on / off / Use guild rules" one press, Edit... / Create...; guild rules as rows without buttons) (binding rows: cap stepper with `UI.CapText` "5g each or more: to my bank alt", scope, Remove; names the crafter the mail goes to; Add a binding...) and add (step 1 a player, online first; step 2 the profession, theirs suggested; Back one step; `UI.Target()` "guild": guild members only, the rule goes to the draft) and guild (guild master / officers: the draft's rules with cap and Remove, Add a rule..., Publish to guild); a binding returns to the list An Enchanting row (binding or draft rule) has a third line, the Gear switch (`MailworthyFriendsGear<i>`, `UI.GearHint`); a guild rule in force says it on its cap line (`UI.GuildCapText`) (2026-11-11) **A row already bound, on step 2** (2026-12-11; operator's screenshot: Healing and Mana potions bound to a player in an earlier build, the row looked like any other and a press said "Not bound: already bound.", with Remove three pages into the list; pick "Bound, remove there"): the row reads "<what>: Bound", lit, and its second press ("Sure?") removes the binding, staying on step 2 (`RoutesUI.BoundKey`, `Widgets.ConfirmButton`'s `needs`). Lit still also means "their profession" on a row that isn't bound; not picked: opening the list on the binding's row instead |

Tests: `spec/` (busted on LuaJIT, 587 specs; `critical_path_spec.lua` is the shipping gate, AGENTS.md "Critical path") with a WoW stub in
`spec/support/wow_stub.lua` (bags, mail send tab, postage, timers with delays,
override bindings, focused frame, item buttons that **error on any field write**; with
`WowStub.state.layout` it solves SetPoint / SetSize anchors so `spec/dpad_reach_spec.lua` walks
the real D-pad graph of every view: each button reachable from the top-left one, a way back from each).
`Nav` drives the most recently shown visible window (`Nav.Root`); Circle closes only that one.
Guard spec `no_gamepad_taint_spec.lua`: Mailworthy may only *read*
`FrameControlsManager:GetActiveFrame()` and `SmartNavigation:GetCurrentButton()`.

## 4. Measured facts (in game, 2026-10-13)

- Auctionator 340/341 on Forever: `Auctionator.API.v1` has `GetAuctionPriceByItemLink`,
  `GetAuctionAgeByItemLink`, `IsAuctionDataExactByItemLink`, `GetDisenchantPriceByItemLink`,
  `GetVendorPriceByItemLink`, `RegisterForDBUpdate` (caller ID "Mailworthy"). Prices only
  after a scan. Disenchant values were never seen (no green item tested).
- Disenchantry 1.1.1: no readable price data (`DisenchantryDB` = settings only); 1.1.5 (back on
  CurseForge 2026-10-22, project 1704637) computes an "Expected disenchant value" in its tooltip
  from era tables + Auctionator, all in its private namespace: Mailworthy ports the tables. Siz
  DisenchantValue (CurseForge `siz-disenchantvalue`, Forever 1.60.1, Sep 2026) documents
  `DisenchantValueAPI.GetValue(link)` = copper or nil for other addons (Auctionator's DE
  Value column uses it); not yet seen in game (2026-10-22).
- Postage: **30c per attached item** (30c empty). 12 attachments per mail.
- AH: modern `C_AuctionHouse`; durations index 1/2/3 = **2 / 8 / 24 hours**;
  deposit = **floor(vendor value of stack x 5%) x 1 / 4 / 12**, at least **1c** per listing (1s from
  the beta until the maintenance of 2026-11-17; `Valuation.MIN_DEPOSIT`), same for commodities
  and items, computable with the AH closed (0 for uncached items).
  `GetItemCommodityStatus`: 1 = item, 2 = commodity. AH cut assumed **5%** (not yet
  verified; `GetInboxInvoiceInfo` on a sale mail gives `consignment`).
- Attaching with `C_Container.UseContainerItem` works on a press **and from a timer**;
  `ClearSendMail()` returns items; `SendMail(name, subject, "")` to "First Surname"
  works; mail 2 chained after `MAIL_SEND_SUCCESS` with no press works; mails were in
  the bank alt's inbox 89 s later.
- Bags: backpack 20 slots, `NUM_BAG_SLOTS` 4, reagent bag = bag 5 (`NUM_TOTAL_EQUIPPED_BAG_SLOTS` 5, source;
  a CurseForge user had items there that v0.5.1 ignored, 2026-10-21); `GetContainerItemInfo` gives
  `isBound, hasNoValue, isLocked, quality, stackCount, itemID, hyperlink, iconFileID`;
  quest via `GetContainerItemQuestInfo`; sell price = `GetItemInfo` 11th return.
- Settings API: `Settings.RegisterCanvasLayoutCategory` (no `InterfaceOptions_AddCategory`); not used (taint risk).
- Mail auto-complete has no "my characters" flag (own list needed).
- SavedVariables persist across login, character switch and `/reload`.
- `labelStyle` "Shapes" (PlayStation); atlas markup works. Minimap buttons are not
  reachable with the controller.
- **alpha3/alpha4/alpha5: zero blocked actions** with controller and mouse/keyboard.
  Own Triangle binding: 9 presses, Blizzard replaced it twice in 2 minutes.
- **alpha5 (all 11 questions yes):** envelope icon, Alt+click and L3 locks, locks
  follow the item through sorting, blue glow, Triangle toggles the window, D-pad
  highlight reaches every button, Cross presses, Circle closes only our window,
  bags keep their Triangle, Cross still uses items.

## 5. Pitfalls (each cost a test round)

**Taint (the big one).** Any addon write into Blizzard's gamepad UI taints gamepad
input until `/reload`; the game then blocks `SetPreferredGamepadInteractTarget`,
jumping (`DescendStop`, `RunBinding`), `InteractUnit`, `ClearTarget`, `SpellStopCasting`
and bag item use (`UNKNOWN()`). Proven unsafe:
1. Prompted bindings on Blizzard footers (`AddPromptedBinding` + `Finalize`) - alpha1, tainted at login.
2. Registering our window: `FrameControlsManager:FrameShown`, own `CreatePromptedBindingFooter` (and by source/prior art `ShowUIPanel`) - this is why **L2/R2 into our window is not possible**.
3. **`Menu.ModifyMenu("MORE_CONTEXT_ACTIONS")`** (bag item Triangle "More" menu), even unclicked - alpha2. The operator asked for it twice; the answer is L3 + Bag locks.
4. `CreateFrame` while a gamepad panel is open (SmartNavigation's CreateFrame hook runs in our context). **Create every frame at login**, on UIParent, then `SetParent`.
5. Writing any Lua field on a Blizzard frame, or any `smartNavigation*` / `OnSmartNav*` / `buttonContext` key on ours.
6. `MailFrameTab_OnClick` from addon code (writes `MailFrame.activeSubFrame`, read by focus code): **never switch mail tabs ourselves**.
7. `SetFocus` from addon code (LedgerLink: blocked `SetPreferredGamepadInteractTarget`, client crash). The player clicks edit boxes.

Safe (verified or source-backed): own override bindings on our own frame
(`SetOverrideBindingClick(ourFrame, true, key, ourButton)`; gamepad modules don't
listen to `UPDATE_BINDINGS`); `hooksecurefunc` post-hooks; textures / font strings
on Blizzard frames kept in our own weak tables; read-only `GetActiveFrame`,
`GetCurrentButton`, `InputUtil.IsGamepadUIEnabled`; mail API calls from timers;
tooltip lines (Auctionator adds them, never blamed); source-backed, not yet seen in game:
a `SecureActionButtonTemplate` button with `type` = "click" and `clickbutton` = `MailFrameTab2`
pressed by the player's **mouse** (Blizzard's `SECURE_ACTIONS.click` presses the tab, like a
`/click` macro; `MailWindow.PlaceTabButton`: out of combat, mouse UI only, never via `Nav`,
whose Cross press is addon code). `no_gamepad_taint_spec` checks no Mailworthy file calls
`MailFrameTab_OnClick`, `PanelTemplates_SetTab` or a tab's `Click`.

**Unsolved:** plain buttons under `SendMailFrame` should be in smart navigation's
"Send Mail" group (`Utility.FindButtonGroups` walks all descendants, no bounds
check), but the D-pad never reached them in alpha3/alpha4. Hence `Nav` + `PadKey`.
Blizzard ships `SmartNavigationDebug` (overlay of navigable buttons) if this needs
revisiting; showing it needs `/run`, which the operator shouldn't be asked to do lightly.

**Timers outliving their run.** A `C_Timer.After` callback queued by a send run still
fires after that run stops (combat, mailbox closed): the first Mailer draft would then
call `SendMail` anyway. Every Mailer timer checks the run id and `busy`.

**Process pitfalls.**
- The operator **merges PRs silently**. Before pushing to a PR branch, gate the push
  on `gh pr view N --json state --jq .state` == OPEN (a printed check in the same
  script is not enough: PR #6 lost two commits that way, recovered in PR #7).
- zsh doesn't word-split `$(...)` in `for` loops; pass commit lists explicitly.
- Code run from `OnUpdate` / events is wrapped in `pcall` and only *logs* errors, so a
  spec passes while the code errors every tick (alpha5: `PadKey.Check` on `pairs(nil)`
  ten times a second flooded the 400-line log). Specs for such code assert the log
  has no error lines (`spec/padkey_spec.lua` `after_each`).
- The stub's `GetCenter`, `IsVisible` and parent tracking matter for `Nav` specs.
- **A game format string is not a Lua pattern, and English is one of eleven.** v0.54.0 read a bag's
  size by turning `CONTAINER_SLOTS` into a pattern with `%d` -> `(%d+)` alone; German, French, Spanish,
  Portuguese and Russian write it by position ("%1$d Platz %2$s"), which Lua refuses ("invalid capture
  index"). Hand down bags reads it in every scan, so with a spare bag in the bags the scan failed there:
  no bag tags, no preview (CurseForge, 2026-12-08). Turn a format into a pattern the way
  `Paybacks.SlotsFromLine`, `ClassSkills.SkillPattern` and `Auctions.ItemInSubject` do (positions,
  every other character escaped), give its spec the other languages' strings (Ketho/BlizzardInterfaceResources,
  branch `forever`, `Resources/GlobalStrings/<locale>.lua`), and never let a text that can't be read
  throw into `Bags.Evaluate`: everything that draws or mails hangs on that one call.
- Reports come back as one .txt with several reports (main + bank alt); read them all.
- Ask for in-game tests only when the source research says the fix is real; the
  operator wants few iterations.

## 6. Decisions

- Keyboard/mouse first; controller everywhere too; no mouse-only gestures, no
  required typing; `SetFocus` never.
- Locks are **per item ID** (all stacks, follow moves), per character; Alt+click
  (mouse), L3 in bags (controller), Bag locks page; blue quest-style glow.
  **No never-mail list** (operator, 2026-10-13: locks cover it).
- After a send, the main's bags get **V** tags (vendor items, grey junk) for the session;
  locks re-evaluate tags at once (operator, 2026-10-14). `BankAlt.Mode()` = "vendor".
- Settings: our own window, not Blizzard's options panel (registering there hands our
  tables to a controller-navigated panel; same taint pattern as the More menu).
  Valuation defaults apply until the player touches a setting.
- Mailbox entry: "Mailworthy" button under the mail window (both tabs); controller:
  R1 then Triangle; Mailworthy's own D-pad / Cross / Circle while its window is
  open; no L2/R2 cycling into it; no More-menu entry.
- Decision rule (PLAN): AH net = price x count x 0.95 - deposit - 30c postage vs
  vendor; deposit for the **24h listing** (operator, 2026-10-13) = floor(vendor x
  count x 5%) x 12, half counted (relist factor 0.5 since 2026-10-20; a glut counts it in full);
  mail when gain >= **5s and 25%** (defaults, steppers in settings);
  disenchant compared when enabled (default on if Siz DisenchantValue or Disenchantry is
  installed; the value from Siz DisenchantValue, else Auctionator, since 2026-10-22).
  **Without Auctionator: mail every unlocked, tradeable white (common) item**;
  greys and uncommon+ stay. Soulbound / quest items can't be mailed (don't list them).
- Decision rule v2 (operator, 2026-10-20: "most gold while levelling, no math for the
  player"; built from ALGORITHM-RESEARCH.md steps 1-5): the price is the last scan, capped by the
  3-day median of Auctionator's history when that is lower (2026-11-07: the median alone
  over-valued a falling market; its database, not the stable API: guarded); launch day from
  `GetServerTime()` against Nov 4, 2026 (`Valuation.LAUNCH_EPOCH`), or the realm's first
  sight when earlier; days 0-13 mailed unpriced white trade goods (replaced 2026-11-08: every
  unpriced item goes to the bank alt, see below); a glut (10x our count
  listed, -25%) is valued at the floor; **Bank** verdict (B tag) for late-demand trade
  goods before day 35 and gluts until day 60; the minimum gain grows 1/180 a day after
  day 35, capped at 2x. No new settings.
- Bank alt picked from known characters (same realm + faction), never typed by default.
- **Bank alt on a second WoW account** (Reddit r/wowaddons, 2026-10-24): SavedVariables are
  per account, so the main's pick never reaches the alt. The alt declares itself with the
  settings button "This character is my bank alt" (`Config.SetBankAltHere`, `ClearBankAlt`,
  `IsBankAltHere`); it writes the **same** `bankAlts[realm|faction]` slot a pick uses (one
  bank alt per realm + faction per account, so the account's other characters mail to it),
  and `BankAlt.IsBankAlt()` reads it. The typed path still refuses the character's own name
  and points at the button. Not crossing accounts: price scans (Auctionator per account) and
  the "Mailed for" history (`MailworthyDB.mailed`, written by the sender); the tooltip and
  summary skip the line when there's no record. The history is not carried in the mail
  body or subject (decided against in that PR).
- Bank alt view: AH / DE / V tags on bag slots recomputed with the bank alt's own
  prices; tooltip shows fresh verdict + "Mailed for: ..." (recorded at send time,
  `MailworthyDB.mailed`, 30-day expiry); summary window.
- Releases: **every tag publishes to CurseForge** (project **1743661**, `CF_API_KEY`
  set, `.toc` has the ID). Operator asked for plain release tags `vX.Y.Z` going
  forward; alpha tags upload as alpha files (v0.1.0-alpha5 did). **Check `git ls-remote
  --tags origin` for the latest tag before tagging** (the operator asked for "v0.6.0" on
  2026-10-21 when v0.8.0 already existed; v0.9.0 was agreed instead). Tag only when the
  operator says "tag X"; then watch the release run and report the CurseForge "Success!"
  line: the packager's later "Uploading ...zip... Success!" lines are the GitHub release,
  not CurseForge, and the run can fail after them.
- CurseForge feedback (user cursebandit, 2026-10-21, built the same day): every equipped bag
  is scanned, lockable and mailed (bags 0-5: the reagent bag was missing); the lock glow
  shows only while a mailbox is open, with a settings button ("Locked items glow blue:
  at the mailbox only / always", flag `glowEverywhere`) for the old behaviour; a new lock
  (Alt+click, L3) still glows 3 s away from a mailbox so the player sees it worked.
- Lock glow, operator 2026-11-07 ("only when looking at the mailbox with the addon open";
  "a hover tooltip indicating why they are blue"): the glow follows the Mailworthy window,
  not the mailbox (an open mailbox alone no longer lights the bags; settings button "Lock
  glow: in Mailworthy / always"), and a glowing item's tooltip says it is locked and how to
  unlock it. The 3 s flash for a new lock elsewhere stays.
- Profession materials (operator, 2026-10-22: "factor in the player's own professions"): a
  setting, on by default ("Keep my professions' materials", `keepProfessionMats`), keeps trade
  goods the character's crafting professions use, as the keep reason "your Tailoring needs
  it", before any pricing. Mapping by `GetProfessionInfo` skill line ID and item subclass
  (`Valuation.PROFESSION_MATS`); gathering professions need nothing; elementals stay mailable.
- Enchanting bindings take green and blue gear (operator, 2026-11-06: "the enchanter binding
  for friend sending should also include green or blue items that can be used for
  disenchanting"): `Routes.Matches` also takes uncommon / rare weapons and armor
  (`Valuation.CanDisenchant`, `Routes.GEAR_QUALITIES`; epics stay on the normal rule) for a
  binding on Enchanting 333. Soulbound gear is a hard keep; the binding's per-unit cap compares
  the piece's AH price, so a green the AH pays well for still goes to the bank alt.
- Bindings and guild rules take primary materials only (operator, 2026-11-07, after Linen
  Cloth went to a guild engineer: "only focus on the primary materials ... they can ask or
  acquire some minor pieces"): `Routes.Matches` checks the profession's own subclasses, not
  `Tiers.KEEP`. Two bindings taking one material (metal and stone: Blacksmithing and
  Engineering) go to the lower-skilled recipient (`Routes.Order`; operator: "Lowest skill
  first"); this account's own characters bound for one profession compete as one, and the highest skill
  among them that still needs the material gets it (operator, 2026-12-23: "Highest skill first"). Send holds when the fresh scan at Send moves an item to another recipient than the
  list showed (`MailWindow.Changed`: a skill heard after the preview can swap two bindings, or
  pass a material); the list redraws and a second press sends (Codex review; critical path case).
  The mailbox window's binding rows show the recipient's skill ("(guild, skill
  120)"), so a material past it going to the bank alt explains itself. Button labels fit
  their border (`Widgets.Fit` after every SetText: small font, then "...").
- The Send Mail tab opens the window (operator, 2026-11-08: "when you click send mail
  mailworthy should open. if you open mailworthy before that in the mailbox ui the button should
  be greyed out with a 'click send mail' text"): `MailWindow.AutoOpen`, the tab watcher's third
  job (reads `SendMailFrame:IsVisible()`, opens once per showing, switch `autoOpen`); on the
  Inbox Send shows disabled with `UI.InboxSendText` ("Click Send Mail", controller "Send Mail
  tab: R1") instead of being hidden, and `UI.Send` refuses there. Still never clicks a tab.
- Feedback of 2026-11-08 (operator): (1) "missing sharp tooth data" / "more items missing, all
  of these gems": Sharp Claw and Jade were in the data (`TierData.lua`, Blacksmithing keeps them
  while levelling); the tooltip only spoke for AH / B / DE / V verdicts, so a kept item was
  silent, and on a main before sending it showed nothing at all. Now `BankAlt.OtherLine` says
  why an item stays (`MailWindow.StayReason`) or, while the Mailworthy window shows, where the
  window mails it (`windowItem`: the window's own result). The operator suggested pulling item
  data from the Blizzard API (Raid Ledger's keys); not needed for this, no API call added.
  Since 2026-11-11 a profession keep is a **B** with "[Bank] Bank it: ..." (PLAN "B (bank)").
  (2) "if the player has an active quest for an item (not always quest items) it shouldn't
  recommend vendoring or auctioning": `Quests.lua`, a hard keep. (3) "skip once for their bank
  alt sends too": a Skip once / Undo skip button beside the bank alt's "To:" line
  (`Bags.SkipBankAlt`, cleared at `MAIL_CLOSED`). (4) "dont require a bank alt to use
  mailworthy": the Mailworthy button opens the window without one, the settings open on the
  main view (Choose... picks one), and the bank alt's share stays (`Bags.HoldReason`: the item
  is kept with `result.held` and its route, "Auction +5s: no bank alt" under Staying; bindings
  still mail; `Mailer.Blocker` refuses only a mail actually for a missing bank alt). Without a
  bank alt the bag tags show on that character (`BankAlt.Mode` "self"). Critical path cases:
  no bank alt, Skip once, and a quest item in every bag. (5) "this is a mage only item, id like
  to be able to friend mail these types of items too": class bindings, `{ to, class = "MAGE" }`
  beside the profession ones (`Routes.KeyOf` "class:MAGE|name", `What` "Mage items"; taken only
  when this character's class can't use the item; same cap, hard keeps, Skip once; not in guild
  templates). The friends window offers the picked player's class first when it is known.
  Class bindings keep the price rules (`Routes.PriceKeep`: no price, no Auctionator for a
  non-white item, a stale price); profession bindings still mail their materials whatever
  their price, as before (operator, same day: "keep as is"; written into AGENTS.md Safety).
- Bank alt mails, Return to sender, lit toggles (operator, 2026-11-08: "mailyworthy bank alt view should
  still allow mail automation, it should default to returning to sender"; asked what returning meant,
  the operator chose "the window works like a main's" with "a button that just allows me to 'queue up'
  a return to sender list ... a toggle ... everything that was mailed to you by someone gets put on the
  same list ... available to everyone ... clicking it again returns it to normal mode ... a highlight when
  toggled on. same with any other toggled button"). Chosen: the bank alt's Mailworthy button and
  Triangle open the window (`/mw feature bankAltMail off` restores the summary), its own share held
  ("this is your bank alt", `Bags.HoldReason`), Summary... in the window; the toggle is off by default
  and per visit (on by default would mail a bank alt's whole stock back to the mains, which mail it
  again); who sent what is the mail ledger's takes (works across accounts; nothing before the ledger),
  whole stacks only (no splitting: a stack bigger than what is owed stays), any price, never a hard
  keep, a return beats a binding. Not `ReturnInboxItem` (unopened mail): not asked for. Lit toggles:
  settings on/off buttons, the listing hours, the bank alt choice, Skip once / Undo skip, "Guild rules:
  on" (mail window and Guild view), Return to sender. AGENTS.md Safety names the new recipient; the
  critical path has three cases (mouse on a main, pressed twice, controller on the bank alt).
- Bag addons (operator, 2026-11-08: "id like to support the top 3 bag addons", then on the picks
  "those 3 and add betterbags too"): picked by CurseForge downloads among bag addons with a Forever
  1.60.1 build, read that day with CurseForge's Forever filter: **Bagnon 170.3M, Baganator 41.6M,
  ArkInventory 14.0M, BetterBags 4.9M** (AdiBags has no Forever build, only a 1.1K-download fork). Each through its own public interface read in its
  source (BagAddons.lua's header), drawn by the same `Border.RefreshButton` as Blizzard's bags and
  Auctionator's views. Chosen: tags only on live bag slots (another character's bags would show this
  character's verdicts and locks); the bank's locked items glow, bank items get no tag (they aren't
  valued); in Baganator the tag sits on our corner widget (top left by default, the player's corner
  otherwise; it holds the corner while a tag shows); the legend under each bag window, since nothing
  may be hover-only. The Baganator widget kept its v0.2x ID so its corner setting carries over.
- ControllerForever's bags (2026-12-28, a player's comment passed on by the operator: "Also can you make your
  labels work on Controller Forever bags?"): its 4.2.8 has its own window, "CF Bags and Bank" (its page of
  October named none). All Rights Reserved: read, nothing copied. No interface for other addons, so its global
  window kit is post-hooked (BagAddons.lua's header). Its `draw` runs over every tile on each D-pad step, so a
  tile is tagged again only when it changed or the tags were scanned anew (`BankAlt.Stamp`). Codex review: a slot
  refilled in a fight keeps the old item's ID on its tile (`item.crNow` marks it), its Bags part may load after
  login, and it draws the closed window ahead of a fight (skipped); a spec for each. Labels only: the
  bank dock beside its bank window and L3 / Alt+click locking on its tiles aren't built (`BagAddons.BankView`
  doesn't know it).
- Mailworthy mark (operator, 2026-11-08: "i want an a mailworthy icon or some sort of indicator on
  the mailworth ui when a player's name is mentioned showing if they have mailworthy as well"): the
  addon icon after the name (`Comms.Mark`), from the peers Comms already keeps, no new message.
  Own characters count (Mailworthy recorded them there), so the bank alt is marked too. No tooltip:
  each window's footer explains the icon while one shows. Switch `peerMark`.
- Update nudge (operator, 2026-11-08: "can we show a your version is outdated message when someone
  encounters another player with a newer version of mailworthy in game?"): `Version.lua`. The hello's
  `version` field is the wire format (2), not the release, and the hello's decoder in v0.30.0 and
  before rejects a third `|` field (the whole hello would be dropped), so the release goes in its own
  `U2` message. Chosen: no relay of the highest version heard (it can't be traced to a player who has
  it, and a typo or a prank would then spread guild to guild); the chat line only when a peer is heard
  live (once a session), the window lines also from kept peers. Old builds never show it: only builds
  from this one on.
- Tags in Auctionator (operator, 2026-11-08: "can the item badges we show on the bag also be shown in
  the Auctionator ah menus too?"): `AuctionatorTags.lua`. Read in Auctionator 340's source (its GitHub
  repo is private now; a player's Forever install was read): the Selling tab's bag list and the posting
  panel's icon are the only places it lists bag items (the Cancelling tab lists auctions, not bags), all
  `AuctionatorGroupsViewItemTemplate` buttons. Chosen: one post-hook on the mixin's `SetItemInfo`
  (Auctionator has no public API or callback for its buttons), the same tags in the same top-left spot
  and on the same characters as the bags (no new setting), no legend in Auctionator's frame (the bags'
  legend shows under the bags, which the AH opens; Mailworthy's tooltip lines show on Auctionator's
  icons already). A favourite that isn't in the bags gets no tag.
- Popups beside their opener (operator, same day: the new popups "overlap the existing menus
  and you cant read the new popup easily without closing the old one"): `Widgets.PlaceBeside`
  puts settings / friends / the bank alt summary to the right of the Mailworthy window that
  opened them, else to its left, else squarely over it; centred from `/mw` and the minimap
  button. Every window is opaque now (backdrop alpha 1) and clamped to the screen.
- Sell what I gather (operator, 2026-11-06: "some players use gathering professions simply to
  gather materials to send to the ah ... a toggle in the ui, off by default"): setting
  `sellGathered` (off), the settings button "Sell what I gather" under What gets mailed.
  Only changes the gather-and-craft overlap (a pure gatherer already mailed everything): what
  `Valuation.GATHERED_MATS` (Mining 186 = metal & stone, Herbalism 182 = herbs, Skinning 393 =
  leather, Fishing 356 = meat and fish subclass) brings in skips the "your X needs it" keep and
  is valued like anything else. Mining covers bars too (one subclass; smelting is Mining's).
- TradeSkillMaster as a price source (CurseForge user Warki7, 2026-11-08: "possible to use this with
  TradeSkillMaster?"): `Prices.Source()`; Auctionator wins when both are installed (no new setting:
  its scans carry the age, exactness and history decision rule v2 uses; TSM's public API gives none).
  TSM counts as "with Auctionator" in AGENTS.md Safety: an item it has no price for stays (to the
  bank alt since 2026-11-08), a failed
  call (a raise, or a source `IsCustomPriceValid` rejects) never counts as "no price yet", and the
  launch-week white trade goods exception applies the same way. Unit price = the lower of
  `DBMinBuyout` and `DBMarket` (this realm's AuctionDB; never region data). With TSM alone there is
  no price age, so no "price too old" keep and no stale nudge. Critical path: TSM alone, TSM with a
  failing call, and both installed (TSM never asked). Not changed: `BankAlt.lua` / `MailWindow.lua`
  texts that say "Auctionator" for the no-source case (other sessions were editing them).
- Auctionator + TSM: the fresher per item (2026-11-17; a user keeps Auctionator for its Selling tab
  and never scans, so everything went to the bank alt "no price" while TSM had prices). Operator:
  "it shouldnt be a fixed rule, it should be whichever addon has the most up to date scan data";
  per item, workings + report say which, no setting. `Prices.Lookup` = `LookupAuctionator`, then
  `Prices.Fresher` against `LookupTSM` (TSM asked only when it could win; `over` = what it
  replaced). TSM's API has no scan time: `Prices.WatchTSMData` post-hooks `TSM_APPHELPER_LOAD_DATA`
  at file load for the realm block's `downloadTime` (README "Beta unknowns"; `/mw feature tsmAge`);
  unknown age = TSM only fills where Auctionator has no current price. A TSM price with a known age
  past the limit is stale (TSM alone too). `MaterialPrice` falls back to TSM. Critical path: both
  installed (TSM prices what Auctionator lacks, never asked for what it priced today), a stale
  Auctionator beaten by fresher TSM data, a failing TSM changes nothing.
- No auction price yet = to the bank alt (operator, 2026-11-08, a screenshot of "Plans: Iridescent
  Hammer" tagged "[Keep] Stays in your bags: no auction price yet": "going to the bank alt on no data
  is better than holding on the main"). `Valuation.Unpriced`: with a price source and no auction
  price, route `noprice` (chip "No price", `/mw scan` "NO PRICE", no gain); a price past the age limit
  counts as none ("auction price too old (N days)"); grey junk and a failed call stay; unpriced gear
  too (`UNPRICED_GEAR`). Operator's answers the same day: no price source = "Whites + staples +
  recipes", "Yes, gear goes too", "Stale prices go too" (the stale nudge now says old-priced items go
  to the bank alt). Class bindings never take an item without a current auction price, whatever
  its route (`Routes.Divert`; a disenchant value alone isn't one: Codex review). A failed price
  call reaches no binding either (Codex review; materials included), and mails nothing on a
  disenchant value either (second Codex pass). The total line counts them ("+9s more than
  vendoring, 2 with no price yet", `MailWindow.TotalText`); the bank alt's own tooltip says why its
  share stays (`OtherLine` with `Bags.HoldReason`); the stale nudge says old-priced items "count as
  unpriced". Staple trade goods (`Valuation.STAPLES`, ~110 Classic IDs, one table) are
  "always mail" as a common item when unpriced (Bank on top), and without any price source whatever
  their quality. Recipes: `Valuation.RecipeProfession` (class 9, `Enum.ItemRecipeSubclass`) makes a
  recipe part of its profession's binding (`Routes.Matches`; reason "Blacksmithing recipe goes to
  Bob"; mailed with the materials, same subject); the cap applies to a priced recipe, a stale
  price included (Codex review: a 9g plan 9 days old doesn't reach the friend under a 5g cap). Replaces the
  launch-days 0-13 white trade goods exception (`FreshRealmDefault`, `FRESH_REALM_DAYS` removed).
  AGENTS.md Safety rewritten; critical path: unpriced to the bank alt (hard keeps and junk stay, no
  bank alt = stays), recipes to the binding / the bank alt / over the cap, class binding never takes
  an unpriced item, staples without a price source; the old "unpriced stays" assertions changed on
  purpose, each with a comment saying what it was.
- Optional deps: `.pkgmeta` `optional-dependencies` auctionator, tradeskill-master (2026-11-08), siz-disenchantvalue and (since
  2026-10-26, the project being back) disenchantry: a slug that disappears fails the CurseForge
  upload with error 1018 (v0.8.0 and v0.9.0 did on disenchantry in October 2026), so if a tag's
  release run fails on it, drop the slug and re-tag; `## OptionalDeps: Auctionator, TradeSkillMaster,
  DisenchantValue, Disenchantry`.
- Disenchantry as a first-class disenchant source (operator, 2026-10-26: "support that as a first
  class enchanting market addon"): it has no API (its 1.1.5 zip was read; everything is in its
  private namespace), so `Disenchant.lua` carries its tables and formula and Mailworthy's number
  equals its tooltip. Source order: Siz DisenchantValue (learned values), the tables, Auctionator's
  own call. With Auctionator alone the tables still work ("era tables"); only the default of the
  checkbox depends on a disenchant addon being installed.

- Stale-prices nudge (operator, 2026-11-06: "10 people using mailworthy and 8 of them have scanned
  the ah but 2 haven't scanned in a week ... the 2 get a signal next time they look at the mailbox
  button"): `Stale.lua`. Chosen: share only each player's scan day, never prices (spoofable, and
  they don't fit a 255-byte message); display only, never a decision input; the nudge starts past
  3 days (operator, same day: "set that threshold to 3 days instead of 7"), while Valuation's
  7-day `maxAgeDays` still decides when prices stop counting (the text then says items stay); a quiet nudge with no fresher
  peer too, so a guild without other Mailworthy users still sees it; "comms range" is the guild /
  group channels, so the signal waits in SavedVariables for the next mailbox visit.

- UX pass (operator, 2026-11-06: "simplify the ui and ux while still keeping functionality";
  prototype `media/ux-pass-prototype.png` approved first): every window shows one task at a time
  and hides what doesn't apply; nothing was removed except the mailbox window's Close button (the
  X, Escape and Circle close it). Mailbox window: the bindings block only with bindings (Friends
  is in Settings otherwise), the lock hint on the Mailing heading, the fees line doubles as the
  mailer's status, the prices source moved to Settings, the window fits its rows. Settings: bank
  alt on one row + Change... (the picker is its own view, and the first-run view). Friends: list
  and add views. `Nav.Revalidate` moves the controller highlight off a button that a view switch
  hid. Also from the operator that day: Send on the **Inbox** tab "didn't do anything, it felt
  like a bug" (the status said why, too quietly): the button now reads "Open the Send Mail tab"
  and the window follows the player to that tab (we still never switch tabs ourselves).
  2026-11-06 later: v0.16.1 put a secure "click" button on the Send Mail tab in Send's place;
  in game it didn't show ("hides unless you are on the send mail tab ... otherwise just
  don't show it"), so it is gone: on the Inbox there is no Send button, only the note. Same
  day: "when sending to multiple people ... make sure the receiver is made clear": one "To:"
  line per recipient and the Mailing list grouped by recipient.

- Tier check (2026-11-06, asked from the tiers work: "verify the tiers against the live realm";
  rl-companion can't read game data): `TierCheck.lua`, PLAN "Material tiers". Chosen: the
  profession window's colours are ground truth for the tier rule, so Mailworthy reads them (read
  only, every API pcall'd) when the player opens their own profession; only learned recipes count
  (an unlearned recipe's colour isn't the player's); `GetAllRecipeIDs` first, else the filtered
  list; a material the table calls done but a non-grey recipe still uses is a `/mw report` line
  and stays in the bags until a later read shows it grey ("keep until the window says
  otherwise", the latest read wins: the rank only rises by crafting, which reopens the window).
  First Aid cloth is exempt (the operator's bandage-learn rule); a leather's own up-conversion
  doesn't count (Tiers.CONVERT decides that). Not done: the opposite direction (the table keeps a
  material the window shows only in grey recipes) is not reported, since unlearned recipes
  would make it noisy.

- Material tiers, full research (2026-11-06, v0.18.0 follow-up): every Forever recipe of every
  crafting profession read one by one (7 research agents; Tailoring 414, Leatherworking 512,
  Blacksmithing 437, Engineering 242, Enchanting 221, Alchemy 178, Cooking 123 recipes). It
  corrected v0.18.0's first-pass numbers (Blacksmithing Iron was mailed at 230 but is used to
  310; Engineering Bronze 240 -> 270) and gave Alchemy and Cooking real rows. The operator chose:
  leather up-conversions are decided by auction prices ("if the price is right we sell it,
  otherwise convert"); materials outside a profession's subclasses are kept while levelling
  only; the Alchemy herbs that still make level-60 potions stay for good. Checked again
  2026-12-24 against client 1.60.1.71619 (PLAN, "Check of 2026-12-24"). zockify lists many recipes with "source not known yet" (all were counted, the
  conservative choice).

- Material tiers (operator, 2026-11-06: "I just got my first aid to 80 ... I shouldn't be
  using linen cloth anymore ... once my friend goes past the similar threshold ... I just keep
  going to the AH"): `Tiers.lua`, PLAN "Material tiers". Chosen: for First Aid the threshold is where the next
  cloth's bandage becomes learnable (the operator's 80 for linen); for the other professions
  it is where every normal recipe using the material goes grey, because Forever's recipes (not
  Classic 1.15's: earlier tiers, new Mender's / Sterling Silver / Officer's sets) keep older
  materials in use past the levelling switch (research 2026-11-06, Forever client data via
  zockify and wow-professions.com's Forever guides; Wowhead's Forever skill numbers are
  script-drawn and couldn't be read); Alchemy and Cooking have no rows; conservative rows (no row = kept forever); the friend's skill is the
  highest known of their Mailworthy's `S2`, the guild roster rank and our own character's
  record, and unknown means the binding takes everything as before; a new message kind, so
  older Mailworthys are unaffected. No settings button (the Mats line shows the ranks; the
  window says "until skill N"); `/mw feature tiers off` is the way back.

- Bindings (operator, 2026-10-26: "send my enchanting mats to a guild member and bind that,
  until cancelled; easy to X on each send and to remove; few settings; an insane market high
  still goes to my alt"): `Routes.lua` / `RoutesUI.lua` / `Comms.lua`, PLAN "Bindings". Chosen:
  the cap is a per-unit price stepper on the binding row (5g default then; 10s since 2026-11-11), not a slider (numbers
  use steppers, controller rule); a binding beats the "keep my professions' materials" default (reversed 2026-11-14: me first, then
  friends, then the guild; the row's pick button sends it anyway, `Routes.Pick`);
  the bank alt's tags ignore bindings; delivery follows the profession (operator, same day:
  "get the materials to the friend that actually has the profession rather than their alt for
  the AH"): hellos carry every character's crafting professions, `Routes.Crafter` picks the
  bound player or the character of theirs that has the profession, and the "To their alt"
  toggle of the first draft is gone; the real recipient is always shown. Default scope: all
  the account's characters on the realm + faction. Not built: a slider widget, a never-mail
  list, typed names in the friends window (candidates only).

- Mail ledger (operator, 2026-11-07: "a player exportable log of everything that was sent, in case
  someone ever needs to validate where items went", and the balance with players who mailed you
  materials, "captured at the time of send", to "encourage players to pay back"; then "i dont ever
  want to see a list of 'who owes me' though"): `Ledger.lua` / `LedgerUI.lua`, PLAN "Mail ledger".
  Chosen with the operator: **gold counts** both ways; **every item** from another player counts
  (not own characters, system mail, COD); shown in the ledger window, a chat line on taking a
  mail, the mailbox window and Friends rows, **only the player's own side** (no list of who owes
  you, anywhere); values: when both run Mailworthy the sender's Mailworthy whispers the values
  it captured at send (the operator asked whether the addons can talk), capped at 3x the
  receiver's own price, else the receiver's price when they take it. Same day, later: "we should
  trust the more up to date value at time of send": each value carries its scan age, and the
  fresher scan at the time of send wins (PLAN "Mail ledger"). Then "implement the answer back":
  the receiver's settled value goes back to the sender (`R2`, held until the sender is heard
  from) so both logs match. Not the mail body (the
  2026-10-24 decision stands: nothing carried in mail text). The critical path checks the log
  holds exactly the mails sent.

- Guild template (operator, 2026-11-07: "the guild master ... can setup a template for the rest
  of the guild members ... send enchanting to this person, send herbs here"; then "a 1 click
  disable as well"): `Guild.lua`, PLAN "Guild template". Chosen with the operator: **opt-in
  once** (nothing is mailed until the member presses Use guild rules; later updates apply on
  their own with a chat line), **GM and officers** publish (rank index 0 and 1, checked in the
  receiver's own roster), **personal wins** (own bindings first; a rule for a profession this
  character has is left out; Skip once at the mailbox). Rules are profession bindings (herbs =
  Alchemy), one per profession; "Guild rules: on" in the Guild window (`/mw guild`, the settings'
  Guild button, `RoutesUI.ShowGuild`; 2026-11-07, out of Friends) and on the mailbox window's
  Bindings heading turns them all off. The author may name themself (`Routes.Me`, first in the
  rule's player list): the guild's other members mail them; their own client never does. Copies from anyone (operator, same day: "whoever is online gets the
  copy, and it can be copied from them by any member"): each copy names its author, whose rank
  the receiver checks; rules for non-members are dropped; one holder answers each ask; a copy in
  an author's name that they never published is corrected by their Mailworthy (PLAN "Guild
  template" on why a copy can't be signed). Not built: per-rule opt-out (Skip once covers a visit), several
  recipients per profession, publisher ranks other than 0 and 1.

- Guild contributions (Raid Ledger story ROK-2148; operator rulings 2026-11-08, "Yes, as ruled"):
  `Contributions.lua`. Raid Ledger's spec (section B) owns the shape, field names and caps;
  LedgerLink calls the API at export time and copies the result into its export string (it may only
  emit it once Raid Ledger's contract change is deployed). Rulings: only mail a **guild template
  rule** routed counts (not personal or class bindings, the bank alt, Return to sender, Blizzard's
  Send); **stack units** per sending character; **no consent switch** (everyone who exports
  appears); "users" = Mailworthy's `peers` (on this guild's roster, 60 days; `peer.at` is the
  last-seen time, already kept); **mail to your own characters doesn't count**, even an alt who is
  the rule's player; a read-only Mailworthy API, not LedgerLink reading `MailworthyDB`; no decrement
  for returned mail; no backfill. Name: `MailworthyAPI.v1.GetGuildExport` (the spec's namespaced
  form, like `Auctionator.API.v1`). An empty template exports `rules = {}` (an empty Lua table: how
  LedgerLink encodes it is its open question U4). Critical path: a guild rule's mail tagged and
  counted (a binding's and the bank alt's not), and v0.30.0's SavedVariables with a full mail log.
  Later the same day the operator ruled "Yes, share in hellos": each character tells its guild its own
  counts (G2, GUILD only), and the export carries heard guildmates too, each giver with `asOf` (Raid
  Ledger keeps the freshest). Raid Ledger ruled that an empty template exports `rules = []`.
- **Controller names follow the controller** (QoL pass, package C, item 13; operator, 2026-11-09:
  "Yes, add it"). Mailworthy typed PlayStation words. Now a window or tooltip draws the game's
  icon (`Gamepad.Glyph`: the Inbox hint's shoulder button, the lock glow tooltip's left stick
  press) and a chat line (`/mw help`, the Inbox hint line) names the key by `Gamepad.LabelStyle()`:
  R1 / L3 / Triangle for "Shapes", RB / LS / Y otherwise. A Steam Deck gets the Xbox names (asked,
  not answered: the default stands; the game has no Deck icon set). "Reverse" (Switch) gets the
  Xbox names too (operator, 2026-11-09: "Use Xbox names"), though Blizzard's icon for a Switch's
  top button is X (`gamepad-switch-128x-face-x`): there the chat name and the icon differ. Key strings from Blizzard's `GamepadConstants.lua`. No callback
  on `InputDeviceIconSetManager` (a registration on a Blizzard object): hints pick the new icons up
  at their next redraw (`MAIL_SHOW`, `INPUT_DEVICE_INTERFACE_TRANSITION`). Log lines and the
  `padTriangle` switch keep their words (identifiers, not button prompts). Left for package B:
  `UI.InboxSendText` in `MailWindow.lua` still says "Send Mail tab: R1". Only "Shapes" seen in game.

- **Trip line** (QoL pass item 9, built 2026-11-09, `Trip.lua`): the operator picked it ("i like
  1,2,8,9 and 12") and approved the prototype (`media/qol-prototype.png`); the three defaults
  were put to them and **not answered**, so they stand until they say otherwise: 4 or fewer free
  slots, one chat line per session, only when something would be mailed. Built beyond the brief:
  free slots are the backpack button's count (bags 0-4, family 0), not every equipped bag: a herb
  bag's or the reagent bag's empty slots hold no loot and would have kept the line quiet; no scan
  in combat; a rescan only when the bags, settings or bindings changed. No critical-path case (nothing is mailed).
- **Locked items window** (QoL pass item 7, package D, built 2026-11-09, `LocksUI.lua`): as the
  approved prototype, with three choices beyond it: the Settings button took the free slot beside
  "Minimap button" (the window's height is unchanged); a row unlocked in the window stays, greyed
  as "unlocked" with a Lock button, until the window closes (a wrong press on an item that is not
  in the bags could not be undone otherwise); the pager sits on the bottom row beside Done. Locks
  can't change there during a send, as in the mail window. No critical-path case (nothing is
  mailed; an unlocked item goes through the normal rule on the next scan). The gallery sheet
  `media/gallery/04-settings.html` was not redrawn (it already lacks the Guild and Mail ledger buttons).

- **The Gear switch and the cap ladder** (2026-11-11; a CurseForge comment: "When adding a friend
  as an enchanter, the option to only send green/blue items if the disenchant value is greater
  than vendor/ah would be great"; prototype `media/disenchant-binding-prototype.png`). The
  operator's picks: the switch sits "on each enchanting binding"; a piece with no disenchant value
  is "sent anyway as today"; the "guild master sets it per rule"; the cap ladder gets "1s and 50c
  as lowest options as well" and a new binding starts at 10s ("i think 10s is a good default
  option to start"; it was 5g).
  - **On by default** (2026-11-29; operator: "Change the default", after a 25s green that disenchants
    for 3s went to a guild enchanter by a rule with the switch off): `Routes.NewGear(profession)` sets
    it on a new Enchanting binding (`Routes.Add`, `opts.gear = false` for every piece), a short-lived
    one (`AddTemp`, and the suggestion's preview route) and a new guild rule (`Guild.DraftAdd`, so it
    travels as an odd cap). Saved bindings and rules keep what they have (nil = every piece). A
    short-lived binding's switch and cap now answer a press (`ToggleGear` / `StepCap` reach `temp`).
  - `route.gear` = nil (every green and blue piece) or `Routes.GEAR_DE`. `Routes.GearBeaten`
    (pure) is asked in `Routes.Divert` after the cap: with the switch on, a green or blue weapon
    or armor piece goes to the binding only when its disenchant value after postage is MORE than
    the verdict's AH net (none without a current auction price) and than the vendor price;
    otherwise the item keeps its normal verdict and `result.gearBeaten` says why (`/mw scan`:
    "not to Bob: DE net 8s 70c is no more than the AH net 38s 70c"). The disenchant value is
    `price.de` whatever the "Include disenchant value" setting says; without a price source
    there is no price table, and `Bags.Evaluate` reads a disenchant addon's own value into
    `item.de` for gear when a binding has the switch on (Codex review). Dust, essences, shards and
    recipes are never asked.
  - `Routes.CAP_STEPS` = 50c, 1s, 5s, 10s, 25s, 50s, 1g ... 100g; `Routes.DEFAULT_CAP` = 10s. A
    saved binding keeps its cap. The cap is checked against the auction price EACH, so a new
    binding now leaves anything that sells for 10s or more to the normal rule until the player
    steps it up (the own-crafter offer counts with the same 10s).
  - Guild template: the rule's switch travels in its cap, with no new field (`Guild.WireCap` /
    `Guild.ReadCap`): an odd cap on the Enchanting rule = the switch on, the cap is the even
    number below; 999999999 = the switch with no cap. Every cap step is even (a spec holds that).
    Why not a new field: a Mailworthy from before the switch drops a rule body it can't match, so
    it would never complete that template; and it re-encodes what it holds, so a new field would
    be lost in the copies it passes on. An odd cap is an ordinary rule to it (every piece, a cap
    one copper higher, shown as "10s 1c"), kept and passed on as it is.
  - A member who took the template on a build from before the switch has the odd cap saved with
    no `gear` field: `Guild.ReadSaved` (in `Guild.Template` / `Guild.Draft`) reads it as the switch
    on, so the same revision means the same on every side after they update (Codex review).
  - UI: `MailworthyFriendsGear<i>`, a third line on an Enchanting row (binding or draft rule), lit
    while on (`Widgets.SetToggled`); the row is `GEAR_LINE` taller, so `fillRows` adds up the rows'
    heights. A member reads a guild rule's switch on its cap line (`UI.GuildCapText`).
  - Critical path: six cases added (the 10s default; the switch by mouse, by controller, on a
    guild rule; a binding and a guild template saved before it). Six existing cases had a price lowered under the new
    10s default (the robes 50s to 9s, wool 90s to 9s, a recipe 20s to 5s): a rule the operator
    changed on purpose, no assertion loosened.
- Class skills (2026-11-20; a CurseForge comment: "Could you add the option to send lockboxes to a
  rogue friend/alt?"; operator: "Add certain class based routings. Lock boxes can route to rouges for
  training, or generally to alts if not bound to rogues, comprehension items to mages(class specific
  profession)"). Asked three things, the operator chose: the price rule "Like profession mats" (whatever
  the price, the cap when there is one; not the class binding's "needs a current auction price"); with
  no binding for that class "Normal rule, as today" (not "always to the bank alt"); on a rogue or a mage
  "Yes, they stay". So: no new binding kind. The existing class binding ("Rogue items to Bob") also
  takes its class skill's items (`Routes.SkillItem`; reason "Lockboxes go to Bob", same mail run and
  subject as the class's other items), `Routes.Takers` skips `ClassPriced` for them, and
  `Valuation.Evaluate` keeps them on that class (`item.ownSkill`, kind `profession`, `neededBy`
  "Lockpicking" / "Comprehension", gated on "Keep my professions' materials"; in the bags even with "on
  my bank alt"; no Bank tag: `BankForCraft` leaves them out; a bank pin's `pinConflict` names the
  skill). My own calls, not the operator's: a lockbox already unlocked (the bag slot's tooltip without
  "Locked") is no lockbox, and the lock state is counted per kind over all the bags: a binding takes a kind only
  while every one of its boxes is known to be locked, a rogue keeps it while any is locked or can't be
  told; skill names are English
  only; the friends window's step 2 reads "Rogue items (lockboxes, and what only a rogue can use)".
  Not done: no own-character offer for a rogue or mage alt (`Routes.Offer` is professions only), class
  bindings still aren't in guild templates. Critical path: three cases added (both bindings by mouse
  with unpriced items, hard keeps and an unlocked box; a rogue binding by controller without
  Auctionator; a rogue at the mailbox). README "Beta unknowns" lists what to check in game.
  Codex review, two passes. First, four findings, all fixed with a spec each: an unloaded lockbox on
  a rogue is the `notLoaded` hard keep before the own-skill keep (a pick or Return to sender took it);
  one unlocked box sent a rogue's locked boxes of the same kind down the normal rule; no pick for a
  class skill's item a binding names this character for (`Routes.Choices`; the keep's `neededBy`
  stopped `Routes.Divert` before `forMe`); the slot tooltip is read only where Lockpicking matters.
  The fix for the second one first split a kind into a locked and an unlocked row; the second pass
  found three defects in exactly that (two rows with one link: a slot swap mid-run passed the attach
  re-check, the bag tooltip and the controller's pick followed the wrong row). **Don't split a bag
  group by a state `Bags.StillThere` doesn't re-check**: the split was replaced by the per-kind rule
  above, which needs neither. Third pass, two findings, both fixed with a spec: a lock state that
  can't be read (no `GetBagItem`, a failed call, an unloaded tooltip) counted as locked and sent an
  unlocked box to the binding (`Opened` is now three-valued, unknown never goes to a binding); an
  unlocked box in another bag group (attached to the Send Mail tab: in use) wasn't counted with the
  locked one of its kind (`Count` over every group). Left as it was, the same two gaps on the profession keep
  (`Valuation.Evaluate` returns the profession keep before the item-data check, and `Routes.Choices`
  offers another binding while a binding names this character): older than this change, for the
  operator to decide.
- Vendor trash (operator, 2026-11-20, with before / after screenshots of the merchant's sell-trash
  button: "a lot of these items are vendor trash. there is a build in button on the vendor to 'sell
  trash' and it sells all trash. Those items shouldnt be suggested to AH even if the price is
  favorable. those dont sell"): a grey item with a current auction price was priced like any other
  and tagged AH (only an unpriced grey was junk). Now a grey item a vendor buys stays whatever its
  auction price (`Valuation.IsVendorTrash`; kind `trash`, "vendor trash", a `priceKeep`: no class
  binding takes it), tagged V, listed by the Vendor window, never mailed by the Send: V switch. The
  definition is Blizzard's own (`ContainerFrame.lua`, `UpdateJunkItem`: quality Poor and not
  `noValue`; the button itself, `C_MerchantFrame.SellAllJunkItems`, is C code, so "it sells exactly
  those" is read from the bag's junk coin, not from the seller). Unchanged: a bank pin still mails
  it, a profession keep and Return to sender come first, a failed price call keeps it as "no price",
  an unpriced grey is "junk (no price data)" as before, and a grey item no vendor buys is priced
  like anything else (the button doesn't sell it). Critical path: two cases (mouse; controller with
  a bank pin).
- No realm name from the game (2026-11-20; the operator forwarded another addon author's post: since
  client build 71037, up from 70959, `GetRealmName()` returns ""; asked "Do Mailworthy or ledgerlink
  add-ons use these values?", then "Yes, fix it"). **Not seen on our client:** read through
  rl-companion the same day, every session ran build 70959 and every record holds the full name
  ("CAMWOW US2 Realm 9 RP PvP"); nothing under a blank key. Built as a guard. Mailworthy read the
  realm in one place (`Characters.Current`) and keyed by it: the bank alt, the account's bindings,
  peers, the ledger, guild templates and giving, the scan-day store, the crafter offers, the launch
  day, the known characters. A blank name was a realm like any other: every character would start
  an empty one (no bank alt, no account bindings, an empty ledger), and two realms of one faction
  would share it, so a bank alt picked on one would be mailed to on the other. Now
  `Characters.Realm()` (realm, source) never takes a blank or non-string name. In order: the game's
  name, the only thing ever saved (`MailworthyCharDB.realm`, new; with the GUID's server ID,
  `MailworthyDB.realmIDs`, new; `UnitGUID("player")` = `Player-<serverID>-<8 hex>`, the shape
  LedgerLink confirmed on the beta 2026-10-05); else the realm the game last named for this
  character; else the realm the game named for another character with this server ID; else the one
  named realm the account's `characters` record this name and faction on (what an older build
  saved), never a record of another server (`server`, written only when the game named the realm)
  or one made from a server ID (`guess`); else a placeholder realm: `#<serverID>`, or for a server
  ID that stands for two realms (`realmIDs[id] = false`: the game named two; the name's record is
  then not asked either) or a missing GUID one for the character alone (`#<GUID>` when it is a whole one, else `#?<token>`,
  a token in `MailworthyCharDB.realmToken`); nil only before the saved variables load. The answer
  holds from `MAIL_SHOW` until every `MAIL_CLOSED` handler has run (`ns.AfterEvent`, new in Core: no
  timer), while a mail run is busy or a mail waits for the game's answer, and through
  `MAIL_SEND_SUCCESS`'s handlers, so one visit previews, sends and logs under one realm.
  `Prices.TSMDataTime` reads the same realm; `/mw report` has a "realm:" line with what the game
  gave, what is used and from where. Nothing is migrated: saved data stays under the real realm name
  and is found again.
  **Known limits:** what v0.44.1 or older saved under a blank realm (key "|Faction") during such a
  period is left where it is; on a build that never names the realm, a character first seen there
  on an account whose realm the game never named for this version (no `realmIDs` yet) gets the
  server's placeholder, not the account's old realm (set the bank alt again; it starts over under
  the real name once the game gives one); and a namesake on a second realm, never recorded there,
  is taken for the recorded one while the game has named neither realm for this version (old
  records carry no server ID). Assumed throughout: one server ID per realm.
  Codex review (2026-11-20), six passes, fourteen findings, all fixed with a spec each. First: the
  name's record was asked before the server ID (a namesake on another realm got the first realm's
  bank alt); a realm taken from the server ID was saved through the character's own record and
  outlived the ID being distrusted (now marked `guess`, never saved, forgotten with the ID); unnamed
  realms shared one writable key (`#91` for an ID known to stand for two, `nil` without a GUID); a
  realm name arriving mid-send split the ledger over two keys (the hold). Second: on an ID known to
  stand for two realms, a record with that same ID still vouched for a namesake; `#?<name>` was
  shared by namesakes without a GUID (now the per-character token); a mail confirmed after the stop
  was logged after the hold ended (the mailer clears `pending` before it writes the ledger: the hold
  now lasts through `MAIL_SEND_SUCCESS`'s handlers); and the release at `MAIL_CLOSED` used a timer
  whose synchronous fallback ran before the ledger's own close handler (`ns.AfterEvent`). Third
  pass, two findings, both about a character with no GUID: the name's record was still asked (a
  namesake got the recorded realm; now never without a server ID), and a login without a GUID
  erased the server ID its record had (kept now). Fourth pass, one finding: an old, server-less
  record was still taken for a namesake on another server after the game had named the record's
  realm for a different server ID (`fromCharacters` now skips a realm tied to another ID). Fifth
  pass, one finding: that tie was read from `realmIDs`, and was lost when the ID was found to stand
  for two realms (`false`); a realm's server ID is now kept apart (`MailworthyDB.realmServers`).
  Sixth pass, two findings, both needing a missing or cut-off GUID: a realm named on a login without
  a GUID never learned its server ID (the saved realm now teaches it at the next login that has
  one), and a cut-off GUID was used as a character's own placeholder (only a whole one is; else the
  token).
  Critical path: three cases (mouse: the saved bank alt still gets the mail; controller: an older
  build's saved data; a never-seen character never gets another realm's bank alt).
- The blank realm name, seen (2026-11-20, evening): read through rl-companion after the operator
  logged a character out, the client was on build **71037** and `GetRealmName()` gave `""`
  (LedgerLink's export of that login: `"raw":{...,"realmName":""}`, client build `1.60.1.71037`;
  Mailworthy's log: `recorded Rok Nstone (, Alliance)`). The PC still had Mailworthy **v0.44.0**,
  which saved under the blank realm as predicted: a record `Rok Nstone||Alliance`, `realms[""]`,
  empty `routes` / `fresh` / `peers` under `|Alliance`, and a ledger under `|Alliance` with two
  mails from the player's own alt counted as another player's. All of it is left where it is
  (v0.44.2 and later never read it). The GUID was `Player-6935-00C3240F`; another character of the
  same realm has server ID 6935 too.
  Replaying that saved data against v0.44.2 (spec harness): the four recorded characters find the
  realm and the bank alt, a **new** character gets `#6935` and no bank alt, for good, since on
  71037 the game never names the realm and `realmIDs` is learned from nothing else. The operator
  ("Let new characters find the realm from your existing ones on this build?": "Yes, fix it"):
  a character found by its own record now **vouches** for the realm of its server ID
  (`MailworthyDB.realmGuesses[id] = realm`, `vouch`), and a character with no record of its own
  takes that realm (source `siblings`; its record is marked `guess`, so it vouches for nothing and
  nothing is saved as a fact). A guess is relied on only while the account has no characters
  recorded on another realm, unless the game itself has put that realm on another server ID
  (`vouched`: "open" otherwise, and the character keeps the server's placeholder as before): with
  characters on two realms, one voucher can't say which realm a server ID is. A character whose
  name is recorded on several realms takes the one its own record was found on before, remembered
  in its own saved variables (`MailworthyCharDB.inferred`; by its own record, source `characters`,
  never marked a guess, without vouching), and otherwise has no realm, as before. Two characters vouching for different realms end the guess
  (`false`: what was recorded on it is forgotten and a never-seen character gets a realm of its
  own, `#<GUID>`); the game's own name replaces a different guess the same way; a guess for a
  realm the game named for another server ID is ended too, with what was recorded on it (so a
  realm that really had two server IDs would lose its second ID's guessed records until those
  characters log in again: the one-ID-per-realm assumption, which `fromCharacters` relies on too).
  Codex review of the vouching, four passes: a name recorded on two realms fell through to the guess
  and lost its own record (fixed); a contradicted guess left its records in the realm's lists
  (fixed); with an ended guess, two characters whose names are on several realms shared `#<id>`
  (fixed: a realm of the character alone); a realm with two server IDs loses a right guess (not
  changed: the assumption above). Third pass, one finding, fixed: with two realms on one server ID,
  the first realm's voucher sent the other realm's namesake and new characters to the first realm
  until one of the other realm's own characters logged in (the "open" rule and
  `MailworthyCharDB.inferred` above). Fourth pass, two findings, fixed: counting what the other
  realm's characters vouch for let one mistaken voucher unlock the guess (only the game's own word
  counts a realm out now), and the level check dropped a deleted character's stale record, leaving
  its recreated namesake the other realm's record alone (class and level now only reject a sole
  record, never pick among realms). Fifth pass, one finding, **accepted by the operator**
  (2026-11-20, asked "log a character on a second realm so I can check, or ship it as is?": "Ship
  it as is"): the whole step rests on a GUID server ID being one realm's. If two realms share an ID, a correct
  voucher for the recorded realm sends a new character on the other, unrecorded realm to the
  recorded one and its bank alt (origin/main gives it `#<id>` and none). No code narrows that:
  it is the premise. Not checked in game; one sign against taking it for granted: the client's
  own folder for this realm is `91` while the GUID says 6935. Checkable with one character on a
  second realm (`/mw report`, "server ID"): if two realms turn out to share an ID, replace the
  vouching with a one-press "this character is on my other characters' realm" confirmation. This reverses, for guesses only, the
  review's "only the game's name teaches a server ID": `realmIDs` and `realmServers` are still
  facts. To make the record a character is found by harder to mistake, a record of another class,
  or of a higher level than the character logging in, is a namesake's and is not taken
  (`fromCharacters`; only for a name recorded on one realm: among several, class and level pick
  nothing). **Known limits now:** a new character that logs in before any recorded
  character has logged in on this version still gets the placeholder until one does, and on an
  account with characters recorded on several realms it keeps the placeholder (no guess is relied
  on there, unless the game names the other realms); a namesake
  of the same class and at least the recorded level, on a realm where the account has no other
  recorded character, is taken for the recorded one, and its vouching then points new characters
  of that server at the recorded realm (the preview still names the recipient). Critical path: one
  case (a new character mails to the realm's bank alt once a recorded one has logged in; another
  server ID gets no bank alt).

- First mail note (operator, 2026-12-01: "lets keep a local list of all first time mail recipients
  starting with this pr, for the first time we ever send mail to someone (not an alt) we should add a
  message that this postage was automatically delivered via mailworthy", "mail worthy addon avaliable on
  curseforge"). `FirstMail.lua`: `MailworthyDB.firstMail[realm|name]` lists every player a Mailworthy
  run mailed, from that build on (the list starts empty: a friend mailed before it gets the note once
  too), added at `MAIL_SEND_SUCCESS`; a mail to a player not on it carries the note as its body
  ("This postage was automatically delivered via Mailworthy." / "Mailworthy addon available on
  CurseForge.", the operator's words with the spelling fixed). Never to this account's characters or
  the bank alt (`Ledger.IsOwn`); a refused mail leaves the player off the list; mail sent by hand is
  not counted. This is the one exception to "no body" (2026-11-11): one letter per player, ever.
  Switch: `firstMailNote`. Not shown in the preview (no label change was picked); the log says
  "and the first mail note" on that `SendMail` line.
- **This account's own auctions in every auction verdict** (2026-12-03; operator: "when an auction
  expires we get a message back from the ah saying it expired, can we keep a tracker of how many times we
  posted an item and had it expire and then change our recommendation of ah vs V based on that data?";
  picks: "Expected gain", "3", "30 days", "not worth it: 0 of your 3 auctions sold"). `Auctions.lua`
  counts a sale (a `seller` invoice's money) and an expiry (the item of a mail whose subject is the
  game's `AUCTION_EXPIRED_MAIL_SUBJECT`) once each, at the take the game confirms (`LedgerHooks`'
  `commit` calls `Auctions.Took`; the take hooks are now installed for `ledger` or `auctionHistory`),
  into `MailworthyDB.auctions[realm|faction][item name]`, per day, 30 days. `Bags` hands the counts to
  `Valuation.Own` (`item.auctions`): from 3 finished auctions, chance = (sold + 1) / (sold + expired + 2)
  (TSM's sale rate as the starting guess), gain = chance x (sale - vendor) - (1 - chance) x deposit -
  postage, used only when lower than the rule's own figure (it never raises an item: Codex review). One
  guard added while building, then the operator's pick ("Keep the guard", 2026-12-03): an item that sold at
  least as often as the starting guess is never taken off the auction house by it (`own.spared`). A `MAIL_FAILED` without an item ID now drops the
  oldest waiting item take (it was counted as taken when the mailbox closed, in the ledger too). Nothing is counted or read on a client without
  the subject string (not in Forever's source: README "Beta unknowns"). Numbers and what they rest on:
  ALGORITHM-RESEARCH 9. Switch: `auctionHistory`. Not seen in game.
- **The vendor window and the bank window are optional, in Quick setup** (2026-12-03; operator: "make
  the vendor and bank sell windows optional parts of the setup page, on by default"; picks: off =
  "Doesn't open by itself", "Step 4, Controls", "Open at a merchant: on / Open at the bank: on").
  Two buttons under Pins on the Controls step (`MailworthySetupVendor`, `MailworthySetupBank`) save
  `settings.vendorClosed` / `bankClosed` for the account (`Config.Opens`, `SetOpens`); `Vendor`'s
  `MERCHANT_SHOW` and `BankDock`'s `BANKFRAME_OPENED` check it beside their feature switch. Off, the
  button under the merchant or bank window, Triangle and `/mw vendor` / `/mw bank` still open the
  window. Not in Settings and not on the summary page (neither was picked). Not seen in game.
- **Keep my best bandage and potions** (2026-12-06; operator: "can you add a check for the inventory to
  keep the highest level bandage in the inventory, but V the rest. right now mailworthy marks all of them
  for vendor, but most people keep at least 1 stack of the highest level bandage they can use"; then "the
  same logic should apply for health and mana potions, if the class of the player can use mana"). Of each
  kind, the best one in the bags the character can use (a bandage's First Aid skill, a potion's level; no
  mana potion for a warrior or a rogue) stays; the others are valued as before. Picks: **every stack** of
  it (not one); **me first**, before a Healing potions or Mana potions binding (replaces pick 3A, "nothing
  keeps a potion but the lock"; the critical path's and `potions_spec`'s cases changed on purpose); a
  **Settings toggle** per character (`MailworthySettingsBest`, a row of its own on the Mailing tab), on by
  default, off by default on the bank alt; the label **"the best bandage you can use (First Aid 225)"**.
  No hard keep and no bag tag: the row's pick, a pin and Return to sender still move it. Mine: the label's
  number is the character's own skill or level; a locked best one is still the best (the next one down
  isn't kept in its place); the standard critical-path bag's unpriced potion is now one the level 8 test
  character can't drink (Superior Healing Potion), so its old assertions stand unchanged, and five new
  cases cover the keep. Codex review: a level or a skill gained makes the bag tags read the scan again
  (`PLAYER_LEVEL_UP`, `SKILL_LINES_CHANGED`), and the Settings toggle grows with its label, the window
  with it. `BestKeep.lua`, docs/ALGORITHM-RESEARCH.md section 11. Not seen in game.
- **Send food to who eats it** (2026-12-09; operator: "add food based routing. I.e this fishing food should
  go to my highest level fishing alt or friend binding", "Stamina food can go to anyone, but priority on prot
  tanks", then "I want each category of food to be routed to the optimal alt ... consistent with the existing
  ui options we already have. Me/Friend/Guild" and "do some research and find key words"; "All As, build it").
  A buffed food's kind is read from its "Use:" text (the words after "well fed": 12 kinds, six client
  languages); each kind has who it is best for (highest Fishing / Herbalism; tank, Strength, Agility, caster,
  healer from the class and the talent tree with the most points, recorded at login). Of the account's
  characters that can eat it, fit first, then the **lowest level**; another character: mailed there whatever
  the price (route `friend`, chip "to <name>", the switch's segment reads **Friend**); this one: it stays
  (kind `food`, no hard keep, no tag). Then a **Food binding** (Mail routing > Food > what they eat: seven
  kinds of eater), under its cap; Stamina and Armor food with no tank and no binding: any of the account's.
  Never the bank alt, a character that hasn't logged in with this version, another realm or faction; never a
  guild rule (pick 6A: its own sheet and PR). Toggle **"Send food to who eats it"** (`MailworthySettingsFood`,
  per character, on; off on the bank alt until set). A new recipient kind (AGENTS.md Safety, the critical
  path's six cases). Not seen in game: the tooltip's "Use:" line through `C_TooltipInfo`, the talents call
  and the trees' order (README "Beta unknowns"). Open: guild template food rules; a Mexican Spanish client.
- **Guild rules for food and potions** (2026-12-10; operator, asked "Draft the options sheet for guild food
  rules next?": "Yes, draft it", then on [media/guild-food-prototype.html](../media/guild-food-prototype.html):
  "As but also i want to factor in the other consumes we've already mapped as binding options with this
  update. the health/mana pots dont have guild equivalents"). Picks 1A to 7A, applied to food and to the two
  potions bindings: one player per kind of eater and per kind of potion (1A); the guild's tank before the
  account's non-tanks for Stamina and Armor food (2A); only what suits the member's level in the roster:
  old enough, less than 20 levels past it, Fishing and Herbalism food old enough only (3A; **the sheet
  gave this for food; for potions the operator picked the same 20 levels the same day: "Yes, keep 20
  levels"**); under the rule's cap (4A); under "Guild rules: on", with the chat line (5A); counted for the
  guild (6A); "Tank food to Tessa", the row "Stamina food: the guild's Tank food rule", the window "Guild
  rules" (7A). They replace "never a guild template rule" for potions (that sheet's 4A) and for food (the
  food sheet's 6A). `Guild.lua` holds them apart from the profession rules (`guildExtras`, own revision,
  `C2` / `D2`) because an older Mailworthy drops a whole template that carries a rule it doesn't know; one
  `take` checks both. `Routes.Active` reads each rule's member from the roster (`Routes.Member`) and
  `Routes.GuildFits` holds the rule to it. Found while building: a copy of a guild message on another
  channel made the guild's real one a "duplicate" (Comms' copy check), so `C2` / `D2` declare `channels`;
  **`T2` / `Q2` still don't** (as before this build; not changed here). Not built: several players per
  kind (1B), a "from level N" stepper (3C), a second switch (5B). Labels left as they were although they
  say "materials": the two "Guild rules off: your materials no longer follow the guild template" lines, the
  list toggle's and Quick setup's tooltips. Not seen in game (README "Beta unknowns").
- **Hand down bags** (2026-12-06; operator: "lets add a feature to automatically route bags to alts when
  they're no longer bigger than any used locally. include bank bags"). A spare plain bag bigger than a bag
  the character uses (the four it carries, the bag slots bought in its bank; an empty slot is 0; a quiver or
  profession bag in a slot is never compared) stays, one spare per slot it beats; one that isn't goes to an
  alt that could use it; one nobody could use follows the rule it had. Picks: the **highest-level** alt that
  could use it (not the biggest gain); **to the alt whatever its price**; a bigger one **stays** (kind
  `spareBag`, no hard keep, no tag); **until the bank has been seen** only the carried bags count
  (operator, 2026-12-26; before, such a spare stayed until the bank was opened once); the toggle is **"Hand down bags"** (`MailworthySettingsHandDown`, per character, on, the bank alt
  too). A new recipient kind (AGENTS.md Safety, the critical path's five cases): only this account's other
  characters on this realm and faction whose bags are recorded (`MailworthyDB.bags`: carried and spare bags
  at login and every bag update, the bank's while it is open, the bags on their way). Mine: biggest spares
  first, each placed bag takes its slot; the row reuses the F chip "to <name>" and the switch names the alt;
  locked, pinned, soulbound and Return-to-sender bags are outside the rule. Forever's bank bags (tabs after
  the first, `C_Bank.ShouldUsePlayerBagsInBank`, `FetchPurchasedBankTabData`, `GetContainerNumSlots(tab.ID)`)
  are read in Blizzard's source, not seen in game. `HandDown.lua`, docs/ALGORITHM-RESEARCH.md section 12.
  The critical path's payback bag (an 8-slot bag, the test character has two empty bag slots) now stays
  until picked instead of going to the bank alt; its assertions stand unchanged. Codex review (six
  findings): each share of a split group has its own pick (`Routes.PickKey`); a kept bag's offered alt
  takes its slot; a bag on its way is struck off at its take (`HandDown.Took` from `LedgerHooks`), not at
  `MAIL_CLOSED`; any plain bag mailed to an own character counts as on its way; bank tab data that hasn't
  arrived is no answer; the bag tooltip speaks for the slot hovered. Kept on purpose: a client without the
  bank calls counts as a bank with no bag slots.
- **A row press keeps, in all three windows** (2026-12-06; operator, from in-game testing: "Unify the UX on
  the bank, vendor and mail windows. On the mail window he can click a row to keep it. On the vendor window
  there is a Sell/Keep toggle instead"; pick "Press keeps, Sell button"). Vendor window: a press on a row
  keeps the item (the Mailworthy lock; under Kept, where a press puts it back), the Sell | Keep switch is
  gone, and a **Sell** button at the row's right sells that one (what the row press did). Bank dock: the
  same, with a **Bank** button, a Kept list of its own, and Here | Alt unchanged. Nothing removed: keep, put
  back, sell / bank one, Vendor all / Deposit all. The same day: "Why are items showing as V (vendor) in his
  bags but not showing in the vendor window's list?": a soulbound item a vendor buys is tagged V but listed
  only when vendor-pinned, and the window said "Nothing in your bags is tagged V." beside it. Now what is
  tagged V and not listed is named under the list with why (`Vendor.Items().unlisted`, `UnlistedText`), and
  `/mw report` has a line for each. Picked 2026-12-10 (5C on `media/route-override-prototype.html`: "listed
  apart", "but i want them to still function off the same button"): soulbound V items are listed under their
  own heading, Soulbound, and Vendor all sells them with the rest, asking first when its run has one. Not
  picked yet: one name for the lock
  ("Locked" in the mail window, "Kept" in the docks): both left as they were. Codex review (three
  findings, all fixed): a vendor row press changes no lock while a send runs (the bank dock's row already
  had the guard); the two headings stay short (what Sell / Bank does is on the button and in the row's
  tooltip), never past the window's edge in a wide font; the soulbound line names the pin cycle, not a
  count of presses (an item with a bank pin is one press from the vendor pin). Not seen in game.

## 7. State right now

- alpha5's in-game check passed (DISCOVERY-SESSION-2.md "Results of the alpha5 run");
  the one bug it showed (`PadKey.Check` erroring while idle) is fixed in v0.2.0.
- Tags so far: v0.2.0 (Phase 1), v0.3.0 (settings), v0.4.0 (sending), v0.5.0 (bank alt
  view), v0.5.1 (window refreshes after sending), v0.6.0, v0.7.0 (2026-10-14), v0.8.0
  (decision rule v2, 2026-10-20), v0.9.0 (CurseForge feedback: reagent bag, mailbox-only
  glow, 2026-10-22; its upload and v0.8.0's failed on the then-dead `disenchantry`
  relation), v0.9.1 (relation dropped; the first file on CurseForge since v0.7.0), v0.10.0
  (Siz DisenchantValue as the disenchant source, 2026-10-21), v0.11.0 (profession materials
  kept, 2026-10-22), v0.12.0 (description refresh, 2026-10-24), **v0.13.0** (bindings: a
  profession's materials to a friend with delivery by profession; Disenchantry as a
  disenchant source through the ported era tables; `disenchantry` relation restored,
  2026-10-26), **v0.14.0** (UX pass: one task per window, windows fit their content; Send
  on the Inbox says to open the Send Mail tab and the window follows; PR #33, 2026-11-06),
  **v0.15.0** (the stale-prices nudge: `Stale.lua`, the "!" on the Mailworthy button past 3
  days, peers' scan days over the addon messages; PR #34, 2026-11-06), v0.16.0 ("Sell what I
  gather"; PR #35), v0.16.1 (the Inbox's "Open the Send Mail tab" is a secure click on the
  tab; PR #36), **v0.17.0** (Enchanting bindings take green and blue gear; popups open beside
  their opener; PR #37), **v0.17.1** (no Send button on the Inbox: v0.16.1's secure tab
  button never showed in game; one "To:" line per recipient; PR #38, all 2026-11-06).
  **CurseForge has v0.17.1 as its latest file** (release run 42285823587: "Uploading
  Mailworthy-v0.17.1-forever.zip (1.60.1 release) ... Success!"); its project description
  is `media/curseforge-description.html` as of PR #30 (pasted by the operator).
- Confirmed in game: the `/mw scan` math (v0.2.0, by hand), settings with mouse and
  controller and after `/reload`, one-press sending with no money / COD, the window
  lists, row locks, minimap button (v0.4.0; operator 2026-10-14).
- Phase 5 (release clean-up) built: the self-test is gone, `/mw report` replaces it.
  Pending: the Phase 4c check and a v1.0 spot check on one build
  (DISCOVERY-SESSION-2.md "v1.0 check"), then tag `v1.0.0` when the operator says so.
- Still open: AH cut (needs a sale mail; the invoice reader in `Report.lua` logs it),
  disenchant prices for green items (Siz DisenchantValue, or the era tables with
  Disenchantry: see either in game), the in-game checks of bindings and of the Disenchantry value (item 7 below), of
  the UX pass (item 8) of the stale-prices nudge (item 9), of the material tiers (item 10) and of
  the tier check (item 12), and README "Beta unknowns".

## 8. What's left (in order)

1. Phases 1-5 are built (see PLAN "Phases" and the module table above).
2. **Run the v1.0 check** with the operator (DISCOVERY-SESSION-2.md "v1.0 check"); fix
   what fails in its own PR first.
3. **Tag `v1.0.0`** when the operator says so.
4. In-game check of the 2026-10-21 feedback build: a white item in the reagent bag shows in
   `/mw scan` and the window and gets mailed; Alt+click / L3 lock it; the lock glow is gone
   away from the mailbox except a 3 s flash on a new lock, back at one, and the settings
   button turns it on everywhere.
5. After 1.0: an in-game check of decision rule v2 (`/mw scan` after an Auctionator scan: the
   "(3-day median ...)" and "market: ..." workings, "launch day N", a B item on the bank alt);
   a tailor's cloth (or any crafter's material) shown as "KEEP ... your Tailoring needs it" in
   `/mw scan` and the window, and mailed again with the setting off;
   the AH cut from a sale mail (`[invoice]` lines in `/mw report`), a green item's DE verdict
   with Siz DisenchantValue installed (`/mw scan` "disenchant Xc each" against its tooltip,
   `/mw report` "Siz DisenchantValue installed").
   Not planned: ForeverMail / Kerzo Postal Suite compatibility (operator, 2026-11-09: "we dont need to
   support them. lets out compete them instead"; see PLAN "ForeverMail and Kerzo Postal Suite").
6. README "Beta unknowns" table and PLAN's "Still open" list kept current after each report.
7. In-game check of bindings (2026-10-26): `/mw friends` lists guild members with "online" and
   professions (C_Club on Forever) and party members; a binding's materials show "to <first
   name>" in the window and arrive with subject "Mailworthy 1/1: Enchanting materials";
   Skip once / Remove; two Mailworthy users see each other in `/mw report` ("mailworthy peer"
   with their other crafters) and a binding for a profession only an alt of theirs has shows
   "delivered to their ... character" and arrives there.
8. In-game check of the UX pass (2026-11-06), mouse and controller: the mailbox window's
   height follows its rows (no gaps, nothing overlapping on the Mailing heading line), the
   bindings block appears only with a binding; opened on the Inbox, Send reads "Open the Send
   Mail tab" and the window follows to Send Mail, where Send works; settings open on the main view
   with no bank alt (Choose... opens the picker), Change... / Back, and the D-pad reaches every button in both views; the
   friends window's list and add views, Back from step 2 and step 1; long button texts fit
   ("Keep my professions' materials: on (Tailoring, Enchanting)").
9. In-game check of the stale-prices nudge (2026-11-06): with two guild members running
   Mailworthy, one scans the AH and the other hasn't for over 3 days (a week for the "stay in your bags" wording): the stale one's
   `/mw report` shows "price stamp: <name> scanned 0 day(s) ago", the Mailworthy button shows
   "!", the window's top line names the fresh player, and one chat line appears at the mailbox.
   After their own scan, all of it is gone. `/mw report` "price freshness" reads a plausible age.
10. In-game check of the material tiers (2026-11-06): First Aid 80+ with Linen Cloth in the
   bags: linen in the Mailing list, wool under Staying with "your First Aid needs it (until
   skill 150)", `/mw report` "First Aid 80 is past Linen Cloth"; a binding to a guild tailor:
   `/mw report` "binding: ... skill N" from the roster; two Mailworthy users: "skills: ..." in
   each other's peer line, and past the friend's threshold the material goes to the bank alt
   with "not to <name>: their <profession> (N) is past it" in `/mw scan`.
11. Done (operator 2026-11-06, "Yes, keep them"): on Forever First Aid also makes the
   healing potions, Anti-Venoms and Tourniquets, so `PROFESSION_MATS[129].items` keeps those
   exact items (`Valuation.Uses`: listed item IDs whatever their class, or the subclasses):
   Peacebloom, Briarthorn, Bruiseweed, Liferoot, Sungrass, Golden Sansam, Small / Large / Huge
   Venom Sac, Thick / Rugged Leather, each with a First Aid tier row (its recipe's grey) or
   none (used at 300). Poultice reagents (Spider Ichor, Murloc Fin, Elemental Water, Essence
   of Water) were not asked about and stay mailable. Swollen Venom Sac (Potent Anti-Venom)
   has no known item ID yet: read it in game and add it. In game: a first-aider's Briarthorn
   under Staying "your First Aid needs it (until skill 125)".
12. In-game check of the tier check (2026-11-06): open each crafting profession on a character
   that has one; `/mw report` shows "tier check: <name> <profession> <rank> read ... (N learned
   recipes, C_TradeSkillUI)" with N about the window's learned recipe count (if the source says
   "filtered list", clear the window's search and filters and reopen it). Each "tier check: X
   still used by Y (colour) at skill N, table says done at M" line: confirm Y's colour in the
   window, then raise X's row in `tools/tiers/data.py` and rerun `tools/tiers/build.py`. Until
   then X shows under Staying "your <profession> needs it (Y still yellow)". `/mw report` is
   optional: after opening the windows, `/reload` or log out and the same lines are in
   `Mailworthy.lua` (SavedVariables) under `MailworthyDB.tierCheck[...][skill line].findings`.
13. In-game check of the guild template (2026-11-07), mouse and controller: the guild master's
   `/mw report` says "guild: <guild>, rank 0, can publish"; Friends shows "No guild template
   yet" with Create...; add Enchanting to a member and Alchemy to another, Publish to guild. A
   second guild member with Mailworthy online gets the chat line, Friends shows "Guild template
   from <GM>: 2 rules (new)" and Use guild rules; after it the Mailworthy window lists the rules
   with "(guild)" and the mail arrives; "Guild rules: on" on the Bindings heading turns them off.
   An officer (rank 1) can publish too; a rank 2 member's Friends has no Edit.
14. In-game check of the mail ledger (2026-11-07), mouse and controller: mail a friend by hand
   (Blizzard's Send) and with a binding, and take a mail from them (click an attachment, and Open
   All): `/mw ledger` Export log has a line for each with names, items, IDs and values; taking
   it prints "Received ... from <name>. You've received Xs more ..." and the Mailworthy window
   shows the pay-back line; paying back by mail clears it; Mark paid needs two presses. `/mw
   report` "ledger: on, ... 0 take(s) unconfirmed" (unconfirmed takes mean `MAIL_SUCCESS` didn't
   fire for them). With both players on Mailworthy, the receiver's export says "sender's value".
15. In-game check of the quality pass (2026-11-08, from rl-companion's SavedVariables data), controller:
   open the Mailworthy window, press Settings with Cross: the gold highlight is on a settings button
   at once (before: it stayed on the window below until a D-pad press); close settings with the
   mouse or Circle: the highlight is back on the window's Settings button. With the Mailworthy window
   open, Alt+Z: Cross jumps (`/mw report` "pad: window bindings cleared (interface hidden)"); Alt+Z
   again: the D-pad drives the window. In a party with a guildmate who runs Mailworthy: `/mw report`
   "comms this session: N heard, M copies dropped" with M > 0, and the log has one "hello (...)" line
   per hello and dated lines ("11-08 15:31:21 ...").
16. In-game check of the bag addons (2026-11-08), one at a time, with the Mailworthy window open at a
   mailbox and away from it: **Baganator** (single and category view), **Bagnon**, **ArkInventory**,
   **BetterBags**.
   On a character with tags (bank alt, or no bank alt set): AH / B / DE / V on the bag icons, the
   legend under the bag window; lock an item (Alt+click): its tag goes and it glows blue while the
   Mailworthy window is open; move, sort and sell items: no tag left on an empty slot; view another
   character's bags: no tags; open the bank: locked items glow, no tags. `/mw feature bagnonTags off`
   + `/reload`: nothing drawn. `/mw report` "bag addon: <name> v..., switch ...=on, hooked, N
   button(s) seen, 0 error(s), legend shown under its bags"; the log has no "bagaddons ... error".
17. In-game check of the tags in Auctionator (2026-11-08), mouse and controller: on the bank alt (or a
   character with no bank alt) at the auction house, Auctionator's Selling tab shows the same AH / B / DE /
   V tags as the bags on its bag list, still right after scrolling the list, collapsing a group, and after
   posting or moving a stack; the item picked for posting shows its tag too. `/mw report` "auctionator
   tags: hooked; N Auctionator button(s) seen, M tagged now, ... 0 error(s)". `/mw feature
   auctionatorTags off` + `/reload`: no tags there, and the report says "off".
18. In-game check of the guild contributions (2026-11-08), once a guild rule's mail went: `/mw report`
   "guild contributions: this guild, 1 character(s), N unit(s) counted" with N the stack units mailed;
   `/mw ledger` Export log marks that mail "guild rule: <profession>"; the report's "guild export:" line
   shows what `MailworthyAPI.v1.GetGuildExport()` returns (template revision and rule count, peers,
   givers); LedgerLink's export then carries the same `mailworthy` block.
