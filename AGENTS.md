# Mailworthy agent rules

Mailworthy is a WoW Forever addon (`## Interface: 16001`). Start with
`docs/HANDOFF.md` (state, decisions, pitfalls, what's left), then `docs/PLAN.md`
(design) and `docs/FOREVER-UI-NOTES.md` (Blizzard source findings, taint rules).
To find code, use `docs/ARCHITECTURE.md` (module map, data flows, events, hooks,
SavedVariables, feature switches, where each Safety rule is enforced) before reading files.

## Safety (STRICT)

- Mail goes **only** to the recipients shown in the preview, and only after the
  player presses Send: the saved bank alt, and, for a binding (`Routes.lua`), the
  bound player, or the character of theirs that has the bound profession as their
  own Mailworthy reported it (never their bank alt for the AH). A binding can be short-lived, from a
  suggestion (`Suggest.lua`, `Routes.AddTemp`; operator, 2026-11-22): **While grouped** (a player in this
  character's group, until either leaves it) or **This visit** (one of this account's characters, or a player this
  character owes in the mail ledger, paying back in kind: operator, 2026-11-22, "build the rest of the table";
  until the mailbox closes), made only when the player presses it, never saved, under the same rules as any binding (a
  run already sending when its player leaves the group finishes as previewed; it ends after). A saved binding
  is made only on the player's press too: Mailworthy suggests one for this account's other characters'
  professions at login (`Suggest.lua`, `SuggestUI.lua`; operator, 2026-12-06: "For every alt i have when i log
  in, i want to suggest mailworthy bindings next login", pick "Suggested, I press"), and never makes it itself. A
  guild template rule
  (`Guild.lua`) is a binding only once the player turned the guild rules on, only when its
  author is a guild master or officer in their own roster (any member may pass a copy on), and
  only to a player in that roster (operator, 2026-11-07). A template's rule is for a crafting
  profession's materials, for the food of one kind of eater or for one kind of potion (the **guild
  rules for food and potions** bullet below; operator, 2026-12-10). With **Return to sender**
  (`Returns.lua`) on for the visit, also the player who mailed this character an item, for
  what the mail ledger shows they mailed it and it hasn't mailed back (whole stacks; no
  system, COD or returned mail), whatever its price, and only when that player is shown in
  the preview like any recipient, a "To:" line and the "back to <name>" chip on each row
  (operator, 2026-11-08: "any new recipient should be shown even if its a return to
  sender"). A **payback** (`Paybacks.lua`; operator, 2026-11-22: "build phase 3" of docs/RECOMMENDATIONS.md
  with "the payback pick starts off, one click away"): the player whose counted mail this character took
  and who it still owes, for an item this character's own professions make that the payback idea named for
  that player, only once the player picks it on the row for the visit, shown in the preview like any
  recipient (a "To:" line and the "PB back to <name>" chip), never past a hard keep, a pin, a failed price
  call or what this character's own professions keep; Return to sender still wins. Its value counts off the
  debt (with no auction price: its materials, never more than what's owed). A **hand-down** (`HandDown.lua`;
  operator, 2026-12-06, the Hand down bags bullet below): one of this account's other characters on this realm
  and faction, for a spare bag it could use, shown in the preview like any recipient (a "To:" line and the
  "to <name>" chip). A **food's own character** (`Food.lua`; operator, 2026-12-09, the Send food to who eats
  it bullet below): one of this account's other characters on this realm and faction, for a buffed food it
  is the best one for, shown in the preview like any recipient (a "To:" line and the "to <name>" chip).
  The **needs note** this
  character whispers with a counted mail's values tells only that player's character its level, class, bag
  sizes and the ammo its ranged weapon fires, and its **gear note** (2026-11-22) what its main hand and ranged
  weapon are, its quiver's size and which gear slots are empty; nothing else (Settings > Tell crafters, on by
  default). Never attach money. A mail has no text, except Mailworthy's note in the first mail a run ever
  sends a player who isn't one of this account's characters or the bank alt (`FirstMail.lua`; operator, 2026-12-01:
  "for the first time we ever send mail to someone (not an alt) we should add a message that this postage was
  automatically delivered via mailworthy"): nothing else is ever written in it. Never send a mail whose postage would leave the character
  with less than 5s (`Mailer.RESERVE`; operator, 2026-11-14: "you should always have a reserve
  of 5s before mailworthy will auto send"): Send stays greyed out, and a run stops before the
  mail that would.
  Never mail a locked item.
- Never mail an item an active quest's objective names, quest item or not (operator,
  2026-11-08). Never mail a conjured item (a Healthstone, a mana gem, a mage's food and water;
  `Conjured.lua`; operator, 2026-11-10: "should always be keep as they are ephemeral items"). Never mail the
  ammo the equipped ranged weapon fires (arrows for a bow or a crossbow, bullets for a gun; `Ammo.lua`;
  operator, 2026-11-14: "Matching type only"); the other type, and all ammo while no bow, crossbow or gun
  is equipped, follows the normal rule. Without a bank alt (optional), or with it skipped for the visit, its share
  stays in the bags; only bindings mail.
- A binding or a return never overrides a hard keep (locked, soulbound, quest, conjured, in use, tool, ammo); at or
  above its price cap the normal rule applies and the item goes to the bank alt. An Enchanting
  binding or guild rule with its Gear switch on (`Routes.GearBeaten`; operator, 2026-11-11) leaves a
  green or blue piece to the normal rule too, when it disenchants for no more than it sells for. A
  green or blue piece's cap is checked against the higher of its auction and vendor price.
- **Several bindings on one material**: this character's before the account's before the guild's, then the
  recipient with the **lowest skill** in their profession (operator, 2026-11-07, Blacksmithing and
  Engineering: "Lowest skill first"). Between **this account's own characters bound for the same
  profession** the **highest skill that still needs the material** gets it (`Routes.Order`; operator,
  2026-12-23, pick "Highest skill first": "Linen goes to the Tailoring 110 alt until it reaches 115, then to
  the 34 alt. Finishes one crafter first."); against anyone else's binding they stand as one, at the lowest
  skill among them, so whether a friend or one of the player's own gets it is decided as before.
- Me first, then friends, then the guild (operator, 2026-11-14: "Make me a profit/level my professions
  first, then the same to my friend rules, then the same to my guild rules"): what this character's own
  professions still use stays with it before any binding takes it; then the player's own bindings, then
  guild rules. "Still use" is per profession and per material, for every crafting profession (First Aid,
  Alchemy, Blacksmithing, Cooking, Enchanting, Engineering, Leatherworking, Tailoring; `Tiers.lua`,
  `TierData.lua`; operator, 2026-11-06 and 2026-11-23: "confirm this type of check for all professions"):
  a profession that uses the material keeps it until its own skill reaches the skill at which it is done
  with it (First Aid cloth: where the next bandage is learnable; the rest: where its last recipe using it
  turns grey), or while its profession window still shows a non-grey recipe using it (`TierCheck.lua`;
  not First Aid cloth, `TierCheck.EXEMPT`: the next bandage's learn skill alone decides),
  or while converting it up pays (leathers); a profession that doesn't use it never keeps it, and with
  two that do, it stays until both are done with it. The keep names that profession, the skill it is
  done at and this character's skill now ("your Blacksmithing needs it (until skill 210, you're at
  150)"). Each profession has a switch on each character (`Valuation.ProfessionMode`, Settings; operator,
  2026-11-29: "i'll have first aid level 5 with no intention of actually leveling first aid on that
  character but it keeps telling me to bank here", "Yes, all A" on `media/bank-dock-prototype.html`; it
  replaces the one Profession materials button, whose saved value a profession nobody set still follows):
  **Here** (the keep above), **Alt** (its materials are mailed to the bank alt to hold, BA) or **Off** (not
  leveled here: it keeps nothing, and its materials follow the normal rule like any item, a binding
  included). One at skill 25 or below whose switch nobody set, while it keeps something in the bags, is
  asked about at the mailbox (`MailWindow.AskProfession`; operator, 2026-12-23, pick "Ask once at the
  mailbox": "First Aid is at 5. Leveling it here?", Here / Alt / Off, then never again): nothing changes
  until the player answers, and the answer is that switch. The row's switch (`Routes.Pick`, one mailbox visit, cleared at MAIL_CLOSED) sends an
  item to any binding whose profession or class takes it, past the profession keep, the cap, the Gear
  switch and the tier table ("my click wins"), and the row shows where it goes; never past a hard keep,
  a pin, a failed price call, a class binding's price rule, Return to sender or a binding naming this
  character. On a bank-here row (BH: what this character's own professions still use, or a bank-here pin;
  `Routes.BankHere`) the same switch names the item's own rule **Here** and, beside it, **Alt** mails it to
  the bank alt like a bank pin (operator, 2026-11-21: "i want to be able to click a toggle between
  Here/Alt"; `Routes.AltOffered`): past the bank-here pin, the price rules and (operator, 2026-12-28: "it
  should work for any item i want to Bank") a binding naming this character, whose items the bank alt holds
  there for it (the Held bullet below; with `/mw feature held` off nothing holds them, and that binding on the
  bank alt mails them back; an item only such a binding keeps, no profession here, is no BH row and has no such
  switch: the Leather board's move or a bank pin banks it on the alt); never past a hard keep, item data not loaded yet or a failed price call, and only
  while the bank alt takes this visit's mail (none while it is skipped, unset, or this character); the send switches don't
  hold it, and it never sends a bank-here pin to a binding. Here and Alt are **remembered for that item on
  that character** until the player flips them back (`BankWhere.lua`, `Routes.Choose`; operator,
  2026-11-29: "Yes, all A", pick 2A; replaces "for the visit"): the saved Alt is applied at every scan
  through those same checks, after the visit's pick, so one that can't be honoured leaves the item where
  its own rule puts it; a saved **Here** keeps one material of a profession whose switch is on Alt. A
  binding picked on the row still lasts one visit. A banked row's switch has a third place, **AH**
  (`Routes.SellChoice`, `Routes.ToAuction`; operator, 2026-12-10: "I saw it showed BH and there wasnt an easy
  way to override that and send it to auction", pick 1A on `media/route-override-prototype.html`): it mails
  the item to the bank alt to be sold, for this visit only (a pick, cleared at MAIL_CLOSED), under Alt's
  limits and only with a price source: never past a hard keep, item data not loaded yet, a failed price
  call or a binding naming this character, and only while the bank alt takes this visit's mail; the send
  switches don't hold the player's press. **One exception to "me first"** (the same day, picks 2B and 3A:
  "i would like mailworthy to pick up on that spike and recommend selling at those prices"): a material a
  profession keeps (Here or Alt; never a bank-here pin, a class skill's item or a reagent) goes to that AH
  place **by itself** while its price is a spike (`Valuation.Spike`): today's or yesterday's scan at least
  twice the usual price (the 3-day median, or TradeSkillMaster's market value when lower; a trade good with a
  count of units listed is counted by its depth first, pick 4D below), and selling it
  now worth at least the usual minimum gain more than buying the same units back at that usual price (this
  account's own auctions of it lower that like any auction verdict; a tag's scan moves nothing where the
  mailbox wouldn't: no bank alt, skipped, or the bank alt itself). It
  is previewed like anything mailed (the "AH spike" chip, AH lit on its switch), never goes to a binding,
  and Send: AH off holds it. Here or Alt pressed on its row during the spike is remembered and holds it
  there through this spike and later ones; AH on that row forgets a Here or Alt saved that way.
- **One-time moves on the Leather board** (`Moves.lua`, `Board.lua`; a beta, `/mw feature leatherBoard`; operator,
  2026-12-24: "if i wanted to send swifthistle to bob this turn why is it stopping me from doing so?", "i just want to
  to show as a temp 1 time send"; docs/BOARD-PLAN.md): the player can put an item on any board or shelf, and it goes
  there **once**, no rule changed ("i think this conflicts with the design of 'do once'"). By mail: to the bank alt,
  while it takes this visit's mail, or to **anyone who has a board, whether or not a binding of theirs takes the
  item**: this account's other characters on this realm and faction, a player a binding or a guild rule in force mails
  to, a player this account owes in the mail ledger; not one whose every binding is skipped this visit. Never to any
  other name; who has a board is asked again at every scan, the one Send makes included, so a player whose last
  binding is gone gets nothing. Shown on their board in the preview like any recipient. Cleared at MAIL_CLOSED; a
  move to the vendor or the bank lasts until the item leaves the bags, in memory only. **No rule of Mailworthy's own holds it** (operator, 2026-12-28: "why am i still getting blocked from recategorizing
  an item? If im dragging it to a column please dont block me"): it goes past a pin for the visit (the pin stays), a binding
  naming this character, a failed price call, no price source, what another player mailed here (to the vendor), and what is
  held here for another character (released by it). What still does (`Moves.Refused`): a hard keep (a lock is the player's
  own), item data not loaded yet; Return to sender while it is on; Skip once on that board; no board,
  no bank alt that takes this visit's mail, no vendor that buys it. A **soulbound** item is never mailed and never put on a
  person's board or the bank alt's, but it moves between the vendor, this character's bank and its bags as any item does
  (`Moves.OnlyBound`; operator, 2026-12-29: "Mail being refused is fine, since they're soulbound, but I should still be able
  to move them from vendor to bank or my bags"), unless something else holds it too (a quest's, conjured, in use, a tool,
  ammo). On the bank alt a moved item stays what it was put down as: on the
  lower half of the board **banked**, held there for this character; on the upper half **to be sold** (the Held bullet
  below), so a binding naming this character doesn't mail it straight back. The send switches don't hold
  it. Several items picked together (Ctrl or Shift and a click, **Select**, holding Cross) are that many moves, each
  under its own checks. **All of the Bank shelf at one press** (`Board.AllToAlt`, "All 5 to <bank alt>" on that shelf;
  operator, 2026-12-28: "I want a clean way to shift all of the BH items to BA", "one visit, and i still want to be able to
  drag and drop in the bottom portion of the bank alt column"): that many moves to be banked there, this visit, one
  Undo, each under the same checks (one that can't go stays, and the button says "5 of 6"); no rule is saved, and it is
  never counted for the question below. The board stands at the vendor and at the bank too, in their windows (`BoardDocks.lua`; operator,
  2026-12-26: "make sure the vendor and bank windows are built as well"): a move made there to the bank alt is mailed at
  the next mailbox, once, and an item goes to a player only from a mailbox. Selling and depositing are `Vendor.lua`'s and
  `BankDock.lua`'s own, with every check they have. Off (the default outside alpha and beta builds), no item can be moved.
- **What Always saves** (`Moves.AlwaysOffer`, `BoardAlways.lua`; operator, 2026-12-24: "possible allow a new binding to
  form based on the input. can it learn over time with patterns?", "Yes, three"): only on the player's press, only a rule,
  and Undo takes it back. To a player: a binding for **just this item** (`Routes.ItemOf`) or for all its profession uses,
  asked each time both are possible. An item's binding is this account's like any other, mails that item whatever its price
  (no cap) and comes before a profession's or a class's; what this character's own professions keep stays with it unless
  the rule was made on this character for an item they keep (then it is this character's only). Never past a hard keep, a
  pin, a failed price call or Return to sender, and Skip once holds it; not offered where it would do nothing: a binding for an item one naming this character takes (that one comes
  first), an auction pin with no price source, a vendor pin for what another player mailed here (a pin never sells it; what
  this account's own characters mailed here is sold as its tag says: operator, 2026-12-29, "i see items that are clearly marked
  for V for vendor but down show up in my vendor page"). To be sold: an **auction pin** (`Pins.SELL`, every
  character of the account): the item goes to the bank alt for the auction house whatever a profession keeps, under a bank
  pin's limits, and only with a price source. The vendor and the bank: the pin made by hand, or Here / Alt remembered for what a
  profession keeps. Your bags: the lock. Released: `Held.Release`. **The question** (`Habits.lua`): the same move carried
  out on three visits is asked about once, on the board; it never makes a rule by itself, and No is never asked again.
- **Keep my best bandage and potions** (`BestKeep.lua`; operator, 2026-12-06: "keep the highest level
  bandage in the inventory, but V the rest ... most people keep at least 1 stack of the highest level
  bandage they can use"; "the same logic should apply for health and mana potions, if the class of the
  player can use mana"): of Classic's bandages (10 item IDs), healing potions and mana potions (the 12 of
  `Potions.lua`), the best one of each kind in the bags that this character can use (a bandage's First Aid
  skill, a potion's level; no mana potion on a warrior or a rogue) stays in the bags, every stack of it
  (pick "Every stack of it"), with no tag, before any binding takes it, a Healing potions or a Mana potions
  binding too (pick "Me first"); the lower ones, and one it can't use yet, follow the normal rule as
  before. It is no hard keep: the row's pick, a bank pin, a vendor pin and Return to sender still move it;
  it never takes an item past a hard keep, a pin or a profession's keep, and a binding naming this
  character still makes the potion this character's (no pick moves it). Each character has its switch
  (Settings, "Keep my best bandage and potions": on, and off on the bank alt until it is set there, pick
  "Settings toggle"; `/mw feature keepBest`); off, a bandage or a potion follows the rules it had.
- **Hand down bags** (`HandDown.lua`; operator, 2026-12-06: "lets add a feature to automatically route bags
  to alts when they're no longer bigger than any used locally. include bank bags"): a spare plain bag in the
  bags (never a quiver or a profession bag) that is bigger than a bag this character uses stays, with no
  tag, one spare per slot it beats, before any binding (pick "It stays": "bigger than your 10-slot bag").
  "Uses": the four bag slots it carries and the bag slots it bought in its bank, an empty one counting as 0;
  a quiver or a profession bag in a slot is never compared. A spare that is no bigger than any of them is
  mailed to **one of this account's other characters** on this realm and faction that could use it, the
  highest level first (pick "Highest level first"), whatever its price (pick "To the alt, any price"),
  only when its bags are recorded (it logged in with this version; its bank's bags once it opened its
  bank), and one spare per slot of the alt's that it beats: the spare bags the alt holds and every plain
  bag this account mailed it, until it takes it out of the mail, count as the alt's. One no alt could use follows the normal rule. Until this
  character's bank has been opened once, only the bags it carries count (operator, 2026-12-26: "this should be
  default instead to mail them away as long as the current inventory doesnt need them. if the bank is opened
  later and bags are needed we can mail them back"; it replaces "It stays until seen"): the alt, where the bag is
  still a spare, hands it back by this same rule once the bank's bags are known. A bag whose size the client
  hasn't loaded stays. The alt is shown in the preview like any recipient; the row's switch names it, and Me puts
  the bag back on its own rule for the visit (on a spare that stays, the alt's segment sends it, offered
  only for a slot of the alt's that nothing else took); each row of a split group has its own switch. Never
  past a hard keep, a pin or a failed price call, and Return to sender still wins (a bag it has a claim on
  this visit follows its own rule). Each character has its switch (Settings, "Hand down bags": on, the
  bank alt too; `/mw feature handDown`); off, or on a client that can't say a bag's size, a bag follows the
  rules it had.
- **Send food to who eats it** (`Food.lua`; operator, 2026-12-09: "add food based routing. I.e this fishing
  food should go to my highest level fishing alt or friend binding", "Stamina food can go to anyone, but
  priority on prot tanks", "I want each category of food to be routed to the optimal alt"; "All As, build
  it" on `media/food-routing-prototype.html`): a food whose "Use:" text has the Well Fed sentence is told by
  the words after it (12 kinds, `Food.WORDS`, per client language; never plain food or water, a zone's
  movement speed, a feast, or words Mailworthy doesn't know: those follow the rules they had). Each kind has
  who it is best for: Fishing and Herbalism food the highest skill; Stamina and Armor a tank; Strength,
  Agility, attack power, critical strike, spell damage, Intellect, Spirit and healing food the role that
  uses it, from a character's class and the talent tree it has the most points in (pick 4A). Of **this
  account's characters** on this realm and faction that are old enough to eat it, this one included, the
  best fit, then the lowest level (pick 3A), this one on a tie: another character gets it by mail, whatever
  its price (pick 7A), shown in the preview like any recipient; this character keeps it, with no tag,
  before any binding ("your Protection warrior eats it"). A character counts only once it has logged in
  with this version (its talents recorded), and never the bank alt. Then a **Food binding** (`Routes.FOOD`,
  one per kind of eater: Tank, Strength, Agility, Caster, Healer, Fishing, Herbalism food; pick 5A): the
  player named, made only on the player's press, like a profession's materials (whatever the price, under
  the cap), never a suggested binding (pick 6A), and a guild template rule since 2026-12-10 (the guild
  rules for food and potions bullet below); a Stamina or Armor food with no
  tank goes to a Tank food binding first, then to any of the account's characters. The row's switch reads
  Me | Friend as for any binding (one of the account's characters is "Friend"), and Me puts the food back
  on its own rule for the visit. It is no hard keep: the row's pick, a bank pin, a vendor pin and Return to
  sender still move it; it never takes a food past a hard keep, a pin, a failed price call or a
  profession's keep, and a binding naming this character still keeps its kind here (no pick moves it).
  Each character has its switch (Settings, "Send food to who eats it": on, and off on the bank alt until it
  is set there; `/mw feature food`); off, or on a client that gives no item tooltips, a food follows the
  rules it had and a Food binding takes nothing.
- **Guild rules for food and potions** (`Guild.lua`, `Routes.lua`; operator, 2026-12-10, on
  `media/guild-food-prototype.html`: "As but also i want to factor in the other consumes we've already mapped
  as binding options with this update. the health/mana pots dont have guild equivalents"; picks 1A to 7A; it
  replaces "never a guild template rule" for a Food binding and for a potions binding): beside its profession
  rules a guild's template names **one player for each kind of eater** a Food binding has (Tank, Strength,
  Agility, Caster, Healer, Fishing, Herbalism food) and **one for each kind of potion** (Healing potions, Mana
  potions). Each is a guild template rule like any other (the first bullet: the player turned the guild
  rules on, a guild master or officer wrote it, the player named is in this character's roster), a binding
  like a friend's Food or potions binding, and it comes **after** this account's own characters (a food one
  of them is best for), the best potion this character can use, and the player's own bindings (a guild rule
  for a kind the player bound themselves, or naming this character, is left out); only a Stamina or Armor
  food with no tank of the account's goes to the guild's tank before the account's other characters (pick
  2A, as to a Tank food binding). Whatever the price, under the rule's cap (pick 4A). What only a guild
  rule has: the player's level and class are read from this character's roster at every scan
  (`Routes.Member`, `Routes.GuildFits`), and a rule takes a food or a potion only while that player is old
  enough for it and less than 20 levels past it (`Routes.GUILD_SPAN`, pick 3A; Fishing and Herbalism food:
  old enough is enough); a player the roster no longer lists gets nothing, a player whose level it doesn't
  give gets nothing by the rule, and a mana potion never goes to a warrior, a rogue or a player whose
  class the roster doesn't give. The row's switch reads Me | Guild (Friend before it when the player has a
  binding too), and its Guild sends a food or a potion the level rule left off ("my click wins"), never to
  a player the roster doesn't list, never a mana potion to a class without mana. Never past a hard keep, a
  pin, a failed price call or a profession's keep, and Return to sender still wins. With "Send food to who
  eats it" off no food rule takes anything. They travel in a message of their own (`C2`, asked for with
  `D2`), with their own revision, checked like the template's: a Mailworthy from before them keeps the
  profession rules and mails no food or potion to the guild. Their mail counts in the guild contributions
  like a profession rule's (pick 6A).
- **Held, and Send back** (`Held.lua`; operator, 2026-12-23, pick "Held list + Send back"; a player: "a bank here mail
  option", to mail an alt what the bank would hold "and have the alt mail them back when I choose"): what Mailworthy
  mails the bank alt to be banked there (BA: a profession on Alt, a row's Alt, a bank pin; never what goes to be
  sold, or to wait for a price) is remembered with the character it came from. On the bank alt that many, in whole
  stacks, stay ("held for <name>", tagged BH) before its own price rules, professions, pins to bank here and
  bindings. They go back **only to the character of this account that stored them** (this realm and faction), shown in
  the preview like any recipient, and only while **Send back** is on (a toggle for the visit, off again at
  MAIL_CLOSED) or Return to sender is; never more than was stored, never a stack merged of several characters'
  items. Never past a hard keep; a vendor-pinned item follows the rules it had (Return to sender still wins over a
  pin). A mail given back that returns unopened is held again. The row's Me releases an item to the bank alt's own rules (saved,
  until Held is pressed or more of it is stored). **To be sold** (operator, 2026-12-28, with the one-time moves above): what
  the player put on the upper half of the bank alt's board is remembered too (`Held.Sells`), and on the bank alt that many,
  in whole stacks, stay for the auction house, tagged AH, before its own professions, pins to bank here and bindings; never
  held for anybody (Send back leaves it), never past a hard keep, a vendor pin or Return to sender; the row's switch or a
  move still sends it on. It is over when that many are mailed on, sold to a vendor or by an auction, or after 30 days. An item the
  player moves to somebody other than who stored it, or to the vendor, is held for its owner no more once it went. `/mw feature held`; off, those items
  follow the rules they had.
- **What is in the bank alt's bank** (`Stored.lua`, `BoardStored.lua`; operator, 2026-12-29: "I want a Bank Alt column on the
  bank screen for my alt looking at the bank. So i can see what is currently stored in my bank for each character and have a
  button to mark to send back + extract"): at the bank alt's bank the Leather board lists the bank's contents by the character of
  this account (this realm and faction) each is there for: first what is held for them (above, less what is in the bags), then
  what the mail log says they mailed here and didn't get back; the rest stands under "Not from your characters". **Send back**
  takes it out of the bank into the bags and marks it, a one-time move like the board's others, to go back **only to that
  character, never more than they stored or mailed**; it is shown in the preview at the next mailbox like any recipient and
  only Send mails it. The mark is over when that mailbox closes; the item is still held for them. Never for a hard
  keep, a lock or a vendor pin (the button says which); Undo takes the mark back. **Take out** takes an item out and marks nothing.
  Taking out is only ever on a press: one stack at a time, each re-read right before, only while the bank's own event says it is
  open and the game says it can be used, out of combat, with nothing on the cursor, and only into an empty bag slot: never
  onto another stack, never by the call that uses an item; what doesn't arrive stops the run. `/mw feature stored`; off, no column.
- Re-check each slot right before attaching it; skip anything that changed. Right before each mail goes,
  the Send Mail tab must carry exactly the stacks that mail attached, nothing else and nothing missing
  (`Mailer.Mismatch`; operator, 2026-12-06: "Yes, tighten it"; before, only their number was compared,
  so a stack another addon's button or a click attached in place of one that didn't would have gone
  unpreviewed): the same item, the same count and, where the game gives the attachment's link, the same
  variant (a random-suffix green shares its item ID with another; `Mailer.Variant`). Otherwise the
  attachments are given back and nothing more is sent. What can't be checked doesn't go: a slot the game
  gives no item or count for stops the run, and a client that doesn't say which attachment slots are used
  (`HasSendMailItem`) never sends.
- **Deposit all** at the bank (`BankDock.lua`; operator, 2026-11-29: "a deposit all BH items button") is not
  mail, but its call is the one that uses an item (eats the food, equips the gear) when no bank is open.
  It moves only what the dock lists (the bag items tagged BH; never a Mailworthy-locked item: "a locked
  item stays in the bags", pick 5A), only on a press, and before every stack checks that the bank's own
  event says it is open, a bank window is shown (`BankDock.Host`: `BankFrame`, or, where a bag addon
  hides it, that addon's own bank window: Baganator, Bagnon, ArkInventory, BetterBags; operator,
  2026-11-29: "is the new bank dock not compatible with bagonator's bank view?", "Yes, build it"), the
  game says the character bank can be used
  (`C_Bank.CanUseBank`) and combat hasn't started, with the bank type passed explicitly; a client that
  can't answer one of those never deposits. A bag addon's bank window alone is never enough (it also
  opens away from a banker): the event and the game's answer still decide. Each slot is re-read right before it moves, and a stack the
  bank didn't take stops the run. `spec/bank_dock_spec.lua` fails if an item is ever used.
- Without Auctionator (no price source), the only items mailed are unlocked, tradeable white
  (common) items and the staple trade goods (`Valuation.STAPLES`, whatever their quality)
  (operator, 2026-11-08: "Whites + staples + recipes"; recipes only to their profession's
  binding). With Auctionator (or TSM), an item without an auction price, or whose only price
  is past the age limit, goes to the **bank alt**, never to a class binding (operator,
  2026-11-08: "going to the bank alt on no data is better than holding on the main";
  "Yes, gear goes too"; "Stale prices go too"; replaces "an item without a price stays in
  the bags" and its launch-days 0-13 exception for white trade goods). With both installed, each
  item's price is the more up-to-date of the two (`Prices.Fresher`; operator, 2026-11-17: "it
  shouldnt be a fixed rule, it should be whichever addon has the most up to date scan data";
  replaces "Auctionator + TSM: unpriced stays, never priced by TSM"), so it goes to the bank alt
  unpriced only when neither has a current price; a failed Auctionator call is never replaced by
  TSM's price, and a TSM call that fails counts as TSM not installed (Auctionator's own result
  stands, as before 2026-11-17; operator chose "a TSM failure ... leaves today's result"). An item the 3-day median says is worth no more than a vendor still goes to the bank alt for the
  auction house, shown as an **AH long shot**, when today's or yesterday's scan is above that median and what the
  item is expected to bring at that price clears the usual minimum gain: an estimated chance of selling (lower for a
  taller spike, raised or lowered by how often the item's own history reached that price, the price itself counted
  for less when few are listed) times the gain less the deposit, less the postage (`Valuation.LongShot`; operator,
  2026-11-30: "the current price is 29s, it might be worth the risk to ah it", pick "Long shot to AH"; then, on the
  four refinements of docs/ALGORITHM-RESEARCH.md 7.5, "can you do 1-4?"); never past a hard
  keep, a profession's keep, vendor trash or a failed price call. A **trade good** is no long shot (operator,
  2026-12-10, pick 4D on `media/route-override-prototype.html`: "the longshot rule moreso applies to a piece of
  gear that might or might not sell. the price of a commodity like leather is a lot more solid ... the volume
  that the leather is selling at speaks a lot more about the ability to sell"): when today's or yesterday's
  scan is above its usual price and the price source says how many units are listed, it is valued between
  the two by those units against ours, usual x (last / usual) ^ (listed / (listed + count))
  (`Valuation.DepthPrice`, in `Valuation.UnitPrice`: the verdict, a binding's cap and the spike on a kept
  material read that one price), so a deep market's new price counts on its first day and a few units left
  after a buyout count for little; above TradeSkillMaster's market value too, which is the usual price it
  starts from (operator, the same day: "Yes, allow it"). With no count of units listed nothing changes; never in a glut. With TradeSkillMaster installed, beside Auctionator
  or alone, its other numbers go into every auction verdict (`Prices.TSMSignals`, `Valuation.TSM`; operator,
  2026-11-30: "can we build out the tsm data integrations so that our recommendations are more accurate?", pick
  "Every AH verdict"): its market value caps the price like the median does (only while its realm data is within
  the age limit; a trade good counted by its depth, below, starts from that value and can count above it), its sale rate says how much of the deposit counts in place of the flat half, and in a long shot
  the sale rate is the chance at the usual price and the market value tells a leftover listing from a market that
  moved. They change what an item is worth, never past a keep; and, like any price, what a price rule then does with it
  (a binding's cap and an Enchanting binding's Gear switch read the same capped price: `Valuation.UnitPrice`),
  always as the preview shows. A number TSM doesn't give leaves that part as without it, and a TSM call that
  fails counts as TSM not installed, its price included (`/mw feature tsmSignals`). **This account's own
  auctions** go into every auction verdict too (`Auctions.lua`, `Valuation.Own`; operator, 2026-12-03: "can we keep
  a tracker of how many times we posted an item and had it expire and then change our recommendation of ah vs V
  based on that data?", picks "Expected gain", "3", "30 days", "not worth it: 0 of your 3 auctions sold"): each
  sale and each expired auction is counted once, when its mail from the auction house is taken (a sale invoice's
  money, an "Auction expired" mail's item; never a cancelled auction), per realm and faction for the whole account,
  and remembered 30 days. From 3 finished auctions of an item, its chance of selling, (sold + 1) / (sold + expired
  + 2) (TradeSkillMaster's sale rate as the starting guess in place of one in two), weighs the sale as well as the
  deposit: gain = chance x (sale - vendor) - (1 - chance) x deposit - postage, so an item that keeps expiring
  stays for the vendor ("not worth it: 0 of your 3 auctions sold") while one worth many times its vendor price
  keeps being tried. It only ever lowers what an item is worth (a record of sales never mails what the rule
  keeps, as a long shot neither), never past a keep, and never takes off the auction house an item that sold at
  least as often as the starting guess. An expired auction that comes back as several stacks in one mail is one
  expiry; a take the game refused counts nothing. On a client that can't tell an expiry (no
  `AUCTION_EXPIRED_MAIL_SUBJECT`) nothing is counted or read (`/mw feature auctionHistory`). Grey junk stays, with an auction price too when a vendor buys it
  (vendor trash: what the merchant's Sell All Junk button sells, `Valuation.IsVendorTrash`; operator,
  2026-11-20: "Those items shouldnt be suggested to AH even if the price is favorable. those dont
  sell"), an item whose price call failed stays, and the hard keeps above come first.
  A **bank pin** (`Pins.lua`, Ctrl+Alt+click / R3) mails the pinned item to the bank alt whatever
  its price or quality, grey junk too and without a price source (operator, 2026-11-13: "Pins
  override them"); never past a hard keep, item data not loaded yet or a failed price call, and
  never to a binding. With Return to sender on, what another player mailed goes back to them,
  pinned or not (operator, 2026-11-13: "return to sender should win").
  A profession binding mails its materials and its profession's recipes to the bound player
  whatever their price (operator, 2026-11-08: "keep as is"; recipes: "recipes should go to
  their respective profession mappings"), under its price cap when there is a price; a class
  binding follows the price rules above, except for what its class's own skill levels on
  (`ClassSkills.lua`): a rogue's binding takes locked lockboxes and a mage's Comprehension
  scrolls like a profession's materials, whatever their price, under the cap when there is a
  price (operator, 2026-11-20: "Lock boxes can route to rouges for training ... comprehension
  items to mages(class specific profession)"; "Like profession mats"). Without a binding for
  that class they follow the normal rule ("Normal rule, as today"); a lockbox already
  unlocked is no lockbox, and no binding takes a kind of lockbox while one of its boxes is, or
  while the game doesn't say whether it is locked. On a rogue or a mage itself they stay like its professions'
  materials ("Yes, they stay"; me first: the row's pick and a bank pin still move them). A class's
  **reagents** (`ClassSkills.REAGENTS`, Classic's by item ID: a shaman's Fish Oil and Ankh, a mage's and a
  priest's Light Feather, a druid's seeds, a rogue's poison reagents, ...; not the vials, which Alchemy uses too) go the same way (operator,
  2026-12-02: "fish oil (shaman reagent) isnt being routed", "this type of reagent routing should be applied
  to all classes"; picks 4A, 5A, 6A on `media/vendor-dock-prototype.html`): a binding for that class takes
  them whatever their price, under the cap when there is a price; a character of that class keeps its own
  ("your Water Walking needs it"; the row's pick and a bank pin still move them).
  A **Healing potions binding** and a **Mana potions binding** (`Potions.lua`, `Routes.POTIONS`; a tester,
  2026-12-03: "still not seeing potions binding options"; the operator's picks 1A to 5A the same day on
  `media/potions-binding-prototype.html`; one binding per kind: operator, 2026-12-04, "i want separate
  bindings for healing and mana potions", picks "Two rows replace it", "Split it in two", "No Mana row for
  them", "Healing potions / Mana potions") each mail their own kind of Classic's potions (6 item IDs each,
  Minor to Major) to the player named, never to another of their characters, like a profession's
  materials: whatever their price, under the cap when there is a price. A Healing potions binding never
  takes a mana potion, nor the other way round. A mana potion never goes to a player who was a warrior or a
  rogue when bound: no Mana potions binding is offered or made for one, one saved for one takes nothing,
  and the potion follows the normal rule. The best potion of its kind that this character can use stays
  first (Keep my best bandage and potions, above; operator, 2026-12-06, pick "Me first": it replaces
  "nothing keeps a potion for this character but the lock"); nothing else keeps one but the lock (the
  row's Me puts one back on its own rule for the visit). Neither is ever a suggested binding (a guild
  template names a player for each kind since 2026-12-10: the guild rules for food and potions bullet
  above), and neither takes a potion past a hard keep, a pin, a failed price call or Return to
  sender. One naming this character keeps its kind of potions here, and no pick moves them; with another
  binding for that kind beside it, the bindings' usual order says which applies (this character's own
  first, then the account's as they were made). The one Potions binding for both kinds that v0.51.0 and
  v0.52.0 saved becomes the two at login (`Routes.MigratePotions`): the same potions to the same player,
  under the same cap, healing only for a warrior or a rogue.

## Never write into Blizzard's controller UI (STRICT)

Every one of these tainted gamepad input in game (jumping, targeting, item use
blocked until /reload):

- no prompted bindings on Blizzard footers, no `GamepadSharedUtility` footers of
  our own, no `FrameControlsManager` registration, no `ShowUIPanel` for our frames;
- no entries in the gamepad "More" menu (`Menu.ModifyMenu("MORE_CONTEXT_ACTIONS")`);
- no Lua fields written on Blizzard frames, no `smartNavigation*` / `OnSmartNav*` /
  `buttonContext` keys on ours;
- no `CreateFrame` while a gamepad panel is open: create every frame at login
  (on UIParent, then `SetParent`);
- never switch mail tabs from addon code (`MailFrameTab_OnClick`);
- **never call `SetFocus`** (it crashed the gamepad UI in LedgerLink).

Allowed: our own override bindings on our own frame (`PadKey.lua`, out of combat,
cleared on focus loss and at `PLAYER_REGEN_DISABLED`), `hooksecurefunc` post-hooks,
textures / font strings on Blizzard frames kept in our own tables, read-only
`FrameControlsManager:GetActiveFrame()` / `SmartNavigation:GetCurrentButton()`.
`spec/no_gamepad_taint_spec.lua` guards this; keep it passing.

## Input (STRICT)

- **Keyboard/mouse first**, controller too: every feature works with both.
- Controller navigation in our windows goes through `Nav.lua` + `PadKey.lua`
  (Mailworthy's own highlight and bindings), not Blizzard's smart navigation.
- No right-click-only, modifier-only (Alt+click has the controller's L3 twin),
  drag or hover-only actions; no required typing.
- Every piece that touches Blizzard UI has a `/mw feature` switch.
- CI's `controller` job is the controller gate: `spec/dpad_reach_spec.lua` walks the D-pad over
  every view of every window (each button reachable from the top-left one, a way back from each)
  and fails for a window with no walk; with the padkey, nav, ux_views and no_gamepad_taint specs.
  A new window or view adds its walk there; never loosen it to make a change pass.

## Windows and labels (STRICT)

How every Mailworthy window is built and changed (operator, 2026-11-30: "i dont like the ... collapsing
labels. just make the window wider"; "i dont like the tooltips overlapping here and this window should
dock to my bank window"; "evaluate and unify any ux gaps and simplify things without removing
functionality"; "I want future changes to adhere to a similar methodology"). The helpers and which
window uses what are in `docs/ARCHITECTURE.md` section 3.1.

- **No label is cut with "...".** Pixel widths in the code were written for the game's default font;
  players run wider ones. A width is a least, never a promise that the text fits:
  - a button whose text varies (a name, a count: `Widgets.AutoGrow`) or that sits in a row beside
    others (a switch's segments: `Widgets.Grow`) is sized to its text, and its neighbours are placed
    from the width it took (`Widgets.WidthOf`), never from a constant;
  - a label that names a player, an item, a profession or money takes its own width
    (`Widgets.LabelWidth`) or the rest of its row, never a fixed 140 px;
  - when the text still doesn't fit, **the window gets wider** first. Cutting is the last resort, on
    one line (`SetWordWrap(false)`), with the whole text in that row's tooltip.
- **Two texts never share space.** A label that can wrap is given the height for it (what sits under
  it is placed with `Widgets.Under`, from its drawn height, never from a guessed gap), or kept to one
  line; a row's two lines never wrap onto each other; a grown chip or switch takes its room from the
  row's flexible column (the item's name), which keeps a least of its own
  (`MailWindow.ChipRoom`).
- **A window that belongs to another window is anchored to it** and moves with it: on its right, on
  its left when the right has no room, at the screen's edge only with room on neither side
  (`Widgets.Docker`: the bank dock and the vendor dock; one of our windows opened from another: `Widgets.PlaceBeside`). Anchored
  only: nothing of ours goes into Blizzard's or a bag addon's frame.
- **One way to build each thing.** A new window is a `Widgets.Shell` or `Widgets.ListWindow`; a
  choice between places is the segmented switch the mailbox rows have (the lit segment is where it
  goes); a toggle that is on is lit green (`Widgets.SetToggled`); a destructive press is a
  `Widgets.ConfirmButton`; an explanation is a `Widgets.Tip` (shown for the mouse and for the
  controller's highlight). Don't add a second way; extend the helper.
- **Every window folds** (`Widgets.Fold`, built into `Widgets.Window`; operator, 2026-12-03: "all As"
  on `media/collapsible-windows-prototype.html`): a `-` left of the X, a bar with the title and one
  line in its place, `+` to open it as it was; R3 with a controller, and a folded window lets go of
  the controller. A new window gets it by being a `Shell` or `ListWindow`: give it a `summary`; only a
  window that asks a question and goes away passes `fold = false`. A folded window is hidden: nothing
  is ever sent, sold or deposited from it (its run checks `Widgets.Folded`), and it can't be folded
  while its run is going. Only a window that opens by itself remembers a fold, and with the controller
  UI on it folds only where a key opens it again (`padBack`).
- **One name for each thing**, the same on the bag tag, the row's chip, the switch, the tooltip, the
  settings and in chat. Before naming something, look for the name it already has.
- **A common action gets a button of its own on the screen where it is needed** (the mail window's
  Bags button), under the Input rules above; where the controller UI can't have it without a taint
  risk, the button is not shown there and the reason is written beside the code.
- **Changing the UI: evaluate, unify, simplify, remove nothing.** Before adding a control, look for
  the existing one that does the same job in another window and use it. A simplification keeps every
  function a player has today (same reach by mouse and by controller): say in the PR description
  what was unified and that nothing was removed. A change to a label a player reads, or to where a
  control sits, is the operator's pick: show the options (a prototype sheet under `media/` for more
  than a couple), build what was picked.
- **A rule about what is mailed or what an item is worth changes only on the operator's pick**, from
  options that give the numbers for the case that raised it; the pick and its date go beside the code
  and in `docs/ALGORITHM-RESEARCH.md`, and what the numbers rest on (measured, read in a source, or
  judgement) is said there.
- Not seen in game = say so: a layout or a Blizzard call that only the specs have exercised is listed
  under "Beta unknowns" in README.md with what to check.

## Critical path (STRICT)

`spec/critical_path_spec.lua` is the shipping gate: a mailbox visit with a realistic
bag, by mouse and by controller, with and without Auctionator, with a binding, with a Healing potions and a Mana potions binding (made in
the friends window by mouse and by controller; their locked, bank-pinned and price-call-failed potions never go to
their player; healing potions to one player and mana potions to another, both shown before Send; naming this
character, they stay; a warrior gets no mana potions; Return to sender still wins), with the best bandage and
potions (every stack of the best one stays, the lower ones and one it can't use yet go; before a potions binding,
whose player gets the lower ones; the row's switch sends one, by mouse and by controller; a lock still wins;
switched off in Settings, as before; Return to sender still wins), with a spare bag (Hand down bags: the one
bigger than a bag it uses stays, the one that isn't is previewed to the alt that could use it and sent as
previewed, by mouse; the row's switch puts it back on its own rule, by controller; with the bank never
seen the carried bags decide; a lock still wins; switched off in Settings, as before; Return to sender still wins; a
character of the other faction or with no bags recorded is never named), with a buffed food (Send food to
who eats it: the fisher's and the tank's are previewed to them and sent as previewed, the one this character
eats stays, by mouse; the row's switch puts one back on its own rule, by controller; a Food binding made in
the friends window by mouse and by controller, whose player gets only what none of the account's characters
eats; a lock still wins; switched off in Settings, as before; Return to sender still wins; the bank alt, a
character of the other faction or one that hasn't logged in with this version is never named), with guild rules for
food and potions (nothing until the player turns the guild rules on, then previewed and sent as previewed, by mouse; the
row's switch puts one back on its own rule, by controller; made and published in the Guild window by mouse and by
controller; this account's own food and its best potion stay first; a food or a potion that doesn't suit the player's
level in the roster, a mana potion for a warrior, a player the roster no longer lists or gives no level for, and a
player outside the roster are never mailed; a lock still wins; off in one press, or with Send food to who eats it off;
Return to sender still wins; counted for the guild), with a suggested binding
(While grouped, This visit, its player leaving the group), with a payback (picked by mouse and by controller,
left alone, locked), with paying back in kind (This visit to a player owed), with two of this account's characters bound for one profession (the highest skill that still needs the material, then the other; a friend lower than both first; by mouse and by controller), with a binding made in the Suggested bindings window that opens at login (Bind by mouse and by controller; left alone or answered Not for, nothing goes to the alt), with a bank pin, with a long shot (a spike likely enough to hold to be worth listing; locked, it stays), with TradeSkillMaster's market value and sale rate (what they keep stays; a TSM that fails changes nothing), with this account's own auction history (an item whose auctions keep expiring stays; one that sells goes; a lock still wins; switched off, nothing is counted), with a bank-here row's Alt (remembered: sent again the next visit with no click, never past a lock or a skipped bank alt; the whole profession from the row; a profession's switch on Alt and Off; the mailbox's question about a barely trained one: unanswered nothing changes, Off by mouse and Alt by controller, never past a lock), with what the bank alt holds for another character (stored by the main as before; held, nothing goes; Send back by
mouse and by controller, each stack to who stored it, never more than that nor a locked one; off at the next visit; an owner no
longer this account's gets nothing; Me releases it; switched off, nothing is held; Return to sender sends it back once; taken out of its bank to go back, by mouse and by controller: previewed to who stored or mailed it and sent as previewed at the next mailbox, never more than that, Take out mails nobody anything; a lock, a character gone, Undo and a mailbox closed without Send each send nothing; a stack swapped in the bank stays there; switched off, no column), on the Leather board (untouched it mails what the list would; a one-time send by mouse and by controller, previewed on its player's board, sent as previewed, forgotten the next visit; without a bank alt too; Skip once on their board holds it; Undo; Always, for the profession, for just the item and to be sold, each still held by a lock, a failed price and Skip once; an item another alt bound to this character goes to nobody else by a row's switch; several items at once; all of the Bank shelf to the bank alt at one press, by mouse and by controller, and one item of it put on the lower half of the bank alt's board, what a binding naming this character keeps included (previewed, sent as previewed, Undo, back on its own rule the next visit, held on the bank alt and not mailed back by that binding, returned by Send back; on the upper half, by mouse and by controller, to be sold: on the bank alt it stays for the auction house, neither that binding nor Send back mails it; a failed price call holds neither; a lock, a skipped bank alt and the bank alt itself still do); the question after three visits: unanswered nothing changes, No is never asked again; moved at the vendor or the bank to the bank alt, mailed once at the next mailbox as previewed; the vendor's board never sells a hard keep; soulbound gear moved off it to the bank or the bags is not sold, and mailed to nobody at the next mailbox; a hard keep, a lock and Return to sender still win; a failed price call and a binding naming this character keep an item until the player puts it on a board, then it is sent as previewed and no rule is made; never to a player without a board; a binding gone between the preview and Send sends nothing until pressed again; a folded board and the Inbox send nothing; switched off, the list), with a kept row's AH (by mouse: to the bank alt this visit only, a bank-here pin's row too) and a price spike on a kept material (previewed to the bank alt with no press and sent as previewed; Here holds it the next visit too, AH lets it go; a lock, a skipped bank alt, the bank alt itself and Send: AH off each keep it; by controller, Square goes Here, Alt, AH), with vendor trash, with a folded window (nothing sent from it; opened again, by mouse and by controller, what it shows is what is sent), with a stack something else attaches mid-run in place of one that didn't attach (nothing sent; Send again mails as previewed), with a friend's first mail (Mailworthy's note once, never to the bank alt; a refused one
leaves it for the next), with a hunter's
ammo, with a guild
template (on and off), with Return to sender (on a main and on the bank alt), with the 5s
money reserve (before Send and mid-run), with no realm name from the game (`Characters.Realm`: the
saved bank alt still found, unnamed realms never sharing one), and on
an older build's SavedVariables (the old Profession materials value and v0.52.0's one Potions binding, split
in two at login, included); every mail checked against the Safety rules above, and
what was previewed must be exactly what was sent. CI runs it as its own job,
`critical-path`, which main's branch protection requires (operator, 2026-11-07); `release.yml`
publishes a tag only after all of CI passes.

- Never loosen, skip or delete one of its assertions to make a change pass; fix the
  change. If the operator changes a rule on purpose, update the test in the same PR
  and say so in the PR description.
- A new way to mail (a recipient kind, a send path, a SavedVariables migration) adds
  its case here. Keep it to outcomes: thresholds and prices belong in other specs.

## Stability (STRICT)

Guard rails against a release that breaks something nobody tested (operator, 2026-12-10: "weve had a few
release break some functionality. I want to setup some institutional guard rails and make it more stable").

- **A caught error is a failed spec.** The addon catches a handler's, a listener's or a hook's error and
  logs it, so the game goes on. Every such place logs through `Log.Caught`, never `Log.Add`: the call says
  it is an error, not the line's wording (`spec/guard_rails_spec.lua` fails a `Log.Add` that does).
  `spec/support/load_addon.lua` raises on each in the spec it happens in, and `spec/support/helper.lua`
  fails the spec when it ends for one a `pcall` swallowed. A spec that breaks something on purpose sets
  `WowStub.expectErrors = true` first. Never set it to get a spec to pass; never catch an error of
  Mailworthy's own without `Log.Caught` (a `pcall` around our own code that drops the error is a bug: the
  guard can't see what was never logged, and only a reviewer finds it). What the game or another addon
  refuses (a hook that won't install, a frame that won't anchor, an addon message's result code) is no
  error of ours and stays a plain `Log.Add` line; the source check in `guard_rails_spec` knows only the
  usual wording ("... error: %s"), so which call a new line uses is the author's call. In game the first caught error
  of a session prints one chat line (`Log.ERROR_NOTE`; operator, 2026-12-10, pick 6A on
  `media/route-override-prototype.html`), so a player can tell a broken window from one with nothing to show.
- **A window that opens by itself says why it did or didn't.** One log line per opening event with what it
  found and what it did (`Vendor.OpenDecision` / `Vendor.LastVisit`: "merchant visit 3: 0 stacks to sell, 1
  tagged V not listed: nothing to sell"), and the last one in `/mw report`. "It didn't come up" is answered
  from a report, not from a guess: a fix for something only seen in game starts from that line. A new
  window that opens by itself gets its line with it.
- **One way to build each thing is checked, not remembered.** `spec/guard_rails_spec.lua` lists the buttons
  not built by `Widgets` and why; the list only gets shorter. A new exception is added there on purpose,
  and the PR description says so. It reads `CreateFrame` where it is called or handed to `pcall`: the frame
  type is always written out as a string (a variable fails it), and no frame comes from XML. It reads
  text, not Lua (a `CreateFrame` reached another way passes). It checks buttons only; the other helpers
  (`Shell`, `SetToggled`, `ConfirmButton`, `Tip`) are still a reviewer's job.
- **A behaviour only the specs have exercised is not known to work in game.** It goes under "Beta unknowns"
  in README.md with what to check ("Windows and labels" says the same of layouts), and the PR description
  names it.

## Working rules

- Branches and PRs only; never push to `main`, never force-push.
- The operator merges PRs without saying so: gate every push to a PR branch on
  `gh pr view N --json state --jq .state` being `OPEN`; if merged, branch from
  `origin/main` and open a new PR.
- Tag only when the operator says so ("tag vX.Y.Z"). Every tag publishes to
  CurseForge (project 1743661); plain `vX.Y.Z` = release file. Watch the release run
  and report the CurseForge upload line.
- Never invent WoW API functions: read Blizzard's Forever source
  (Ketho/wow-ui-source-forever) first; wrap anything unverified in `pcall` / nil
  checks and list it under "Beta unknowns" in README.md.
- In-game checks go into one copyable report (`/mw report`), not
  lists of `/dump` lines. Ask for an in-game test only when research shows the fix
  is real.
- Mailworthy files share names with LedgerLink's (`media/logo-400.png`, ...): link
  them by full path in messages.
- Before every push: `eval "$(luarocks --lua-version=5.1 path)"`, then
  `busted --lua=luajit` and `luacheck .`.
- **Codex review before every PR** (operator, 2026-11-07): before opening a PR, have Codex
  review the branch's diff against `origin/main` (Claude Code: the `codex:codex-rescue`
  subagent, review only, no edits), check each finding against the code, fix the real ones
  with a spec each, and list in the PR description what Codex found and what was fixed or why
  not. Commits pushed to an open PR that change behaviour get the same review.
  **Not for a docs-only PR** (operator, 2026-11-09: "theres no reason to codex review a docs
  only pr"): a PR that changes no Lua, spec, `.toc` / packaging or CI workflow (markdown,
  prototype sheets and images under `media/`) skips it; its description says "docs only".
- **Keep `docs/ARCHITECTURE.md` current (STRICT).** Before opening a PR, or pushing commits to
  an open one, that adds, removes or renames a module, a public function (`ns.<Module>.<Name>`
  that another module or a spec calls), an event handler (`ns.On`), a hook (`hooksecurefunc`,
  `HookScript`, `TooltipDataProcessor`, a bag-addon or Auctionator API), a SavedVariables field
  (`MailworthyDB`, `MailworthyCharDB`), a feature switch or a `/mw` command, or moves where a
  Safety rule is enforced, update `docs/ARCHITECTURE.md` in the same PR. The PR description
  says it was updated, or why no update was needed.
