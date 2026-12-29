# Mailworthy

A WoW Forever addon. Open a mailbox, press the **Mailworthy** button, and
every bag item worth more on the auction house (after fees) or disenchanted
than at the vendor goes to your bank alt. The rest stays in your bags to vendor.

- **Prices** come from Auctionator (optional, recommended) or TradeSkillMaster (its
  AuctionDB minimum buyout, capped by its market value). With both installed, each item is
  priced by whichever has the more up-to-date data for it, a tie going to Auctionator; the
  `/mw scan` workings say "(TSM; Auctionator: no price)" when TSM's won. With TradeSkillMaster
  installed its other numbers sharpen every auction verdict, whichever addon prices the item: its
  **market value** (built against bait listings and outliers) caps the price, and its **sale
  rate** (the share of postings that really sell, when its desktop app has it) decides how much
  of the deposit counts as lost: a tenth of it for an item that sells nine times in ten, nine
  tenths for one that sells one time in ten. The tooltip and `/mw scan` say when they did
  (`/mw feature tsmSignals off` for the verdicts as without them). **Disenchant values** of
  green, blue and purple gear come from Siz DisenchantValue (optional; learned from your
  own disenchants) or from the era disenchant tables priced with Auctionator (or TSM), the
  same number Disenchantry's tooltip shows; either addon installed switches the disenchant
  comparison on. Without Auctionator or TSM, Mailworthy mails every unlocked, tradeable white
  (common) item.
- **Preview first:** it shows the recipient, what goes and why, what stays and
  why, and a **Settings** button to fix anything before you press Send.
- **Keyboard/mouse first, controller too:** everything works with keyboard and mouse, and with a gamepad alone.
- **Lock items** you never want mailed: Alt+click (mouse) or L3 / LS (press the left stick) in your bags (controller); the lock follows the item.
- **Pin items** you always want banked: Ctrl+Alt+click (mouse) or R3 / RS (press the right stick) in your bags (controller). Each character picks where its pins go: **BA** (Send mails them to your bank alt) or **BH** (they stay, to bank on that character).
- **Every bag counts:** backpack, bags 1-4 (profession bags too) and the reagent bag.

## Using it

- **At a mailbox:** click the **Send Mail** tab and the Mailworthy window opens beside it
  (or click **Mailworthy** under the mail window; controller: R1 (RB on an Xbox controller) to the Send Mail tab opens
  it, Triangle (Y) closes and reopens it; Mailworthy's own hints draw your controller's buttons). Opened on the Inbox, its Send button is greyed out and says "Click Send Mail". The window shows who gets the mail, what goes and why,
  what stays and why, and the total gain. **Send** mails it all in one press, 12 stacks
  per mail; while it runs the button is **Stop** (the mail already on its way arrives, the rest
  stays). When it is done the window and chat say what went, to whom, for how much, and what
  stayed. Mailworthy never spends your last 5s on postage: if the postage would leave you with less than 5s, nothing is sent and Send shows the postage instead (and a run stops before the mail that would). Pressing an item locks it, so it stays. **Skip once** beside your bank alt keeps
  its share in the bags for this visit (bindings still go). Hovering an item says what the
  window does with it, or why it stays.
- **Return to sender:** a toggle in the window, on every character (bank alt too). Pressed,
  what other characters mailed you joins the Mailing list to go back to them (whole stacks, up
  to what they sent and you haven't mailed back; never a locked or quest item); pressed again,
  the list is back to normal. It is lit while on and turns itself off when the mailbox closes.
  It reads the mail ledger, so it knows what you took from the mailbox since that came in.
  `/mw feature returnToSender off` removes it.
- **No bank alt needed:** without one, the window still opens and mails your bindings;
  what's worth selling stays in your bags (listed under Staying, e.g. "Auction +5s: no bank
  alt") and your bags carry the AH / B / DE / V tags. Pick one any time with **Choose...** in
  the settings.
- **Quests come first:** an item an active quest asks for (Crisp Spider Meat for Redridge
  Goulash, not only "quest items") stays in your bags, is never tagged for the vendor, and
  its tooltip names the quest.
- **Conjured items stay:** a Healthstone, a mana gem, a mage's food and water are never mailed
  and never listed.
- **Your ammo stays:** the arrows your bow or crossbow fires, or the bullets your gun fires, stay
  in your bags ("ammo for your ranged weapon"), pinned, picked or mailed to you by someone else.
  The other type, and all ammo while no bow, crossbow or gun is equipped, is valued like any item.
- **Lock items** you never want mailed: Alt+click (mouse), L3 / LS in your bags (controller),
  or press the item in the Mailworthy window. Locked items show a **lock** over their icon while the
  Mailworthy window is open at the mailbox (a setting keeps it on everywhere), and hovering one
  says why; elsewhere a new lock shows for a moment so you see it took. Locks stay
  wherever the item moves. **Locked items** (`/mw locks`, or Settings > More) lists them with
  how many your bags hold and an Unlock button each, also for an item you banked or used up.
- **Pin items** you always want banked: Ctrl+Alt+click (mouse) or R3 / RS in your bags
  (controller), and again to unpin. Pins are saved for the account; where they go is each
  character's own setting (Settings > **Pinned items**), and it flips every pin on that character:
  - **BA, bank on alt** (the default): Send mails a pinned item to your bank alt every time,
    whatever the auction house or your professions say. If this character's profession uses the
    item, the pin still wins; a small window says so once (with **Unpin it**, **Bank pins here**
    and **Don't show this again**; `/mw pinwarning on` brings it back), and the item's tooltip
    and its row in the Mailworthy window say it every time.
  - **BH, bank here**: a pinned item stays in this character's bags, to go in its own bank.
    A character with no bank alt, and the bank alt itself, always bank their pins here.
    At the mailbox its row has a **Here | Alt** switch; click **Alt** (Square with a controller)
    and it goes to your bank alt instead, from then on, on that character, until you click
    **Here** again. The same goes for what your own professions still use, and a line under the
    list offers the whole profession in one press ("All First Aid: Alt").

  A pin never beats a lock or any other hard keep (the glow's tooltip says why when one wins),
  and never goes to a binding's friend; Return to sender beats it. A BA pin overrides the price
  rules: a pinned green, or grey junk, goes even without Auctionator. Pinned items always show
  their **BA** / **BH** tag, on every character, and glow in the same colour while the Mailworthy
  window is open (or always with the Lock symbol setting; a new pin flashes). `/mw pins` lists them.
- **One colour per destination**, the same on the bag tag, a pin's glow, the chip in the
  Mailworthy window, the summary, the tooltip and the legend under the bags: **AH** auction
  (blue), **BA** bank on your bank alt (green), **BH** bank here (teal), **DE** disenchant
  (purple), **V** vendor (brown), **F** a friend's binding takes it (orange), **R** back to
  sender (rose). The tags say what the mailbox does: an item a binding takes is **F**, and while
  Return to sender is on, what goes back is **R**. The legend lists only the tags in your bags.
- **Tags after a Send:** a main shows every tag from its first Send on (not only V), saved for
  the character, so a /reload or a relog keeps them.
- **On your bank alt:** bag slots carry **AH / B / DE / V** tags (list it, bank it for a
  later phase or for your own crafting, disenchant it, vendor it now) recomputed with that
  character's own prices;
  tooltips show today's verdict and why the item was mailed, or why it stays (a profession
  that still needs it, a quest, no price yet). The Mailworthy button opens the window there
  too: what it sells stays, and bindings and Return to sender mail from it; its **Summary...**
  button (or `/mw summary`) sums it up (`/mw feature bankAltMail off`: the button opens only
  the summary, as before).
- **Bank alt on a second WoW account** (played on another monitor): mail crosses accounts,
  saved settings don't. On your main, press **Change...** in `/mw` and type the alt's name under
  "Or type a name" (press **Use name** twice: Mailworthy hasn't seen that character). On the alt's account
  install Auctionator and Mailworthy, run an Auctionator scan there, open `/mw` and press
  **This character is my bank alt**: the tags, tooltips and summary come on. Each account
  keeps its own price scans, and the "Mailed for" tooltip line stays on the sending account.
- **No math needed:** prices are Auctionator's last scan, held down by the 3-day median
  when the last scan is a spike (one empty market can't flip a verdict; but when today's or yesterday's
  scan is likely enough to hold, the item goes anyway as an **AH long shot**: Mailworthy estimates the
  chance it sells there, lower for a taller spike, higher when the item's last three weeks reached
  that price before, and trusting the price less when few are listed, and mails it when that chance
  times the gain clears your minimum gain. Its row says "up to", the tooltip gives the chance, both
  prices and what you lose if it doesn't sell, and the total doesn't count it), half the deposit counts (the game refunds it on a sale), **your own auctions count**
  (Mailworthy counts each sale and each expired auction as you take its mail from the auction house, on
  any of the account's characters; from three finished auctions of an item in 30 days, how often it sold
  weighs its price, so an item that keeps coming back expired is tagged **V** with "not worth it: 0 of
  your 3 auctions sold", while one worth many times its vendor price keeps being tried; the tooltip says
  "Your auctions: 0 sold, 3 expired (30 days)."; `/mw feature auctionHistory off` for the verdicts as
  without it), a flooded
  market is valued at its floor, an item with no auction price yet goes to the bank alt to wait
  for one (grey junk stays for the vendor, with an auction price too: what the vendor's own sell-junk button sells is tagged **V**, never **AH**), recipes go to the friend bound to their
  profession (one you already know is never kept for you: it goes on like any item), and the rule knows the realm's launch day: before the first raids enchanting materials, herbs
  and elementals are tagged **B** (bank them, they sell higher later), and later the
  minimum gain grows with the gold supply. Details: `docs/PLAN.md` "Decision rule".
- **After sending:** your main's bags tag what's left for the vendor with **V** (grey
  junk too) for the rest of the session. Lock an item to keep it and its V goes.
- **Bag addons:** the tags and the lock symbol also show in **Baganator**, **Bagnon**,
  **ArkInventory** and **BetterBags** (the most-downloaded bag addons with a Forever build), with the
  legend under their bag window, and in **ControllerForever**'s own bags ("CF Bags", Full Window and
  Simple, and the bags side of its bank window). In Baganator the tag takes an icon corner like its other
  widgets ("Mailworthy tags and lock symbol" in its Icons settings: top left by default; move it,
  or take it out of every corner to turn Mailworthy off there). Another
  character's bags and the bank get no tags (the bank's locked items still show their lock).
  `/mw feature baganatorTags off` (or `bagnonTags`, `arkInventoryTags`, `betterBagsTags`, `controllerForeverTags`) turns one off.
- **Sell the V items at a vendor (the vendor dock):** at a merchant with something tagged **V**,
  Mailworthy's vendor dock opens beside the merchant window (Quick setup > 4 Controls > **Open at a
  merchant: off**, or `/mw feature vendorDock off`, stops
  that; the **Mailworthy: sell V (N)** button under the merchant window, `/mw vendor` and Triangle
  on a controller while the merchant window has the focus still open it). It lists the items the
  bag tags call **V**, each with what the vendor pays and why it is V. **Vendor all** sells that
  list and nothing else, re-reading each slot right before it sells it; when the run would push
  stacks out of the merchant's Buyback tab (it holds the last 12) it asks once first, and says
  afterwards how many can't be bought back. **A press on a row keeps the item**, as a press on a
  row of the mail window does: it is locked (as Alt+click does), so it stays in your bags and is
  never mailed or sold; what you kept this visit is listed under Kept, where a press puts it back.
  The **Sell** button at a row's right sells just that item. A **soulbound** item a vendor buys is
  listed too, under its own heading, Soulbound: its row's Sell sells it, and Vendor all sells it with
  the rest after asking once ("Sell 4 (1 soulbound)?"). **Press the row of any soulbound gear you
  still use to keep it** (or lock it with Alt+click): past the merchant's 12 Buyback slots a sold one
  is gone. What your own characters mailed here is listed like anything else. An item the bags tag V
  that the window still doesn't list (one another player mailed you) is named under the list with
  the reason.
  Selling stops when the merchant closes and at combat. Locked, quest, conjured and in-use
  items and tools are never on the list, and
  nothing is sold without the press. An item a friend's binding takes is **F**, not V, so it is
  never listed, and neither is anything another player mailed you (it may go back to them with
  Return to sender; the window says how many stacks stayed for that reason).
- **Bags:** the **Bags** button on the window's button row opens your bags, or closes them
  when they are open (mouse and keyboard; with a controller, the game's own bag button does it).
  `/mw feature bagsButton off` removes it.
- **Hold it for me, and Send back:** what a character of yours mails the bank alt to be banked there (**BA**: a
  profession on Alt, a row's Alt, a BA pin) stays yours. The bank alt keeps it, tagged **BH** ("held for Androl"):
  never listed, sold to a vendor or mailed on by its own rules. When you want it back, open the Mailworthy window on
  the bank alt: a line says "Holding 3 stacks for Androl and Cid", and **Send back** beside it puts them on the list,
  each to the character it came from. Check it, press Send. It is off again at the next visit. **Me** on a row
  hands that item to the bank alt's own rules instead, until you press **Held** or store more of it. It counts what
  is in the bank alt's bags (take it out of the bank first), what was mailed since this version, and characters of
  this WoW account. Off: `/mw feature held`.
- **What's in the bank alt's bank, by character** (beta, with the Leather board): at the bank, the bank alt's window has a
  column **In this bank**: what each of your characters stored there, or mailed there as far as the mail log goes back, and
  under "Not from your characters" everything else. **Send back** on an item (or **Send all back** beside a name) takes it out
  into your bags and marks it for that character: at the next mailbox it stands on their board, press Send there. The mark
  lasts until that mailbox closes; the item stays held for them after it. **Take out** only takes an item out. A locked item, or one
  pinned to the vendor, isn't sent back until you unlock or unpin it. It takes one stack at a time, needs a free bag slot for each,
  and never uses or merges anything. Off: `/mw feature stored`.
- **Fold a window:** every Mailworthy window has a small **-** left of its X. It folds the window to
  a bar where its title was, with one line of what it holds ("Mailworthy: vendor · 3 stacks · 3s 63c");
  **+** opens it again as it was, the X or Escape closes it. With a controller, **R3** folds the window
  the highlight is in, and the controller is the game's again until you open it (Triangle at the
  mailbox, the bank or the merchant; any other window from the button that opens it). The mail window,
  the bank dock and the vendor dock open by themselves, so they remember a fold: fold the vendor dock
  once and it comes up folded at the next merchant until you open it again. With a controller a window
  folds only where a key opens it again: beside a bag addon's own bank window Triangle is the addon's,
  so the bank dock doesn't fold there. Nothing is sent, sold or
  deposited from a folded window, and a window can't be folded while its Send, Vendor all or Deposit
  all is running. `/mw feature windowFold off` (then `/reload`) removes it, `/mw feature padFold off`
  the controller key.
- **Quick setup:** the **Setup** button in the Mailworthy window's title bar (and the bank
  window's; `/mw setup`; with a controller, Settings > Bags and more > **Quick setup...**) walks
  through four steps, buttons only: who your bank alt is; what you are
  leveling on this character (a **Here / Alt / Off** switch per profession, with one you barely
  trained pointed out); your other characters' professions to bind in one press, your guild's rules
  on or off, and **Add a binding...**; and the handful of presses worth knowing, for the mouse or
  the controller, with two switches under them, **Open at a merchant: on** and **Open at the bank: on**
  (off: the vendor window or the bank window no longer opens by itself; its button under the merchant
  or bank window, and Triangle on a controller, still open it). Every press saves at once; the last page says what is now set. The first time
  the window opens with nothing set up, one line points at it (**Not now** ends that).
- **At your bank:** a Mailworthy window opens beside the bank when your bags hold something tagged
  **BH** (bank it here: your professions' materials, your bank-here pins, and on a bank alt what
  it holds for later). Each row has the same **Here | Alt** switch as at the mailbox, so an item
  you'd rather mail is one click away and is remembered; what you flipped to Alt is listed under
  it, to be mailed at your next mailbox visit. **Deposit all** moves every listed stack into the
  bank, one after another, re-reading each slot right before it moves. **A press on a row keeps the
  item in your bags** (locked, as at the mailbox and the vendor; listed under Kept, where a press
  puts it back), and the **Bank** button at a row's right banks just that item. It stops when the bank closes, at combat and when the bank is full, and says
  what is still in your bags. A locked item is never listed. The **Mailworthy: bank** button
  under the bank window opens and closes it (`/mw bank`; Triangle on a controller while the bank
  has the focus). Quick setup > 4 Controls > **Open at the bank: off** (or `/mw feature bankDock off`)
  stops it opening by itself. With **Baganator**,
  **Bagnon**, **ArkInventory** or **BetterBags** showing the bank, the window sits beside their
  bank window and the button under it (`/mw feature bagAddonBank off` for the game's own bank
  window only); Triangle stays theirs there, and the window opens by itself (while **Open at the bank** is on). The window is
  docked to the bank window: on its right, or on its left when the right has no room, and it
  moves with it.
- **Vendor pins:** Ctrl+Alt+click (R3) a pinned item again and it becomes a vendor pin: it stays
  in your bags, tagged **V** on every character whatever the auction house says, so the vendor
  window sells it (a soulbound item too: an outgrown quest reward). A third press unpins. Never
  past a lock, a quest's item, a conjured item, an item in use or a profession tool; Return to
  sender beats it, as it beats every pin.
  `/mw feature vendorButton off` removes the button, `/mw feature padVendor off` the controller key,
  `/mw feature vendorDock off` keeps the dock from opening by itself.
- **Send a profession's materials to a friend** (`/mw routing` or `/mw friends`, or the settings'
  **Mail routing...** button, then **Add a binding...**): pick a guild member, party member or one of your own
  characters (online players first; their professions are shown and suggested), then the
  profession (one that player already gets from you reads **Bound**: press it, then **Sure?**, to remove
  that binding right there). From then on that profession's primary materials (dust, essences and shards for
  an enchanter, plus green and blue weapons and armor for them to disenchant; cloth for a
  tailor, herbs for an alchemist, metal and stone for a blacksmith, ...) are mailed to them,
  every time, for all your
  characters on that realm and faction (or this character only). Each binding has a
  **price cap**, checked against the item's auction price each (10s for a new binding; the
  **-** and **+** buttons step it from 50c to 100g, or to no cap): anything at or above it
  follows your normal rules, so what the market wants goes to your bank alt instead. An
  **Enchanting** binding also has a **Gear** button: "Gear: all green and blue" sends every
  green and blue piece, "Gear: only when disenchanting pays more" sends a piece only when it
  disenchants for more than the auction house would net and more than a vendor pays (a piece
  with no disenchant value still goes; dust, essences, shards and recipes always go). A new
  Enchanting binding or guild rule starts on "only when disenchanting pays more"; one made
  before keeps its setting. The
  Mailworthy window lists the bindings with **Skip once** (this mailbox
  visit only) and **Remove**. Locked items still stay. If the friend runs Mailworthy too,
  it tells yours which of their characters craft what (addon messages to guild and group;
  `/mw feature comms off` stops them), and the mail goes to **whichever of their characters
  has the profession**: the friend when they do, their crafter alt when they don't, and the
  friend when nothing is known. Never their bank alt. The window names the recipient.
- **A crafter of your own:** when your bags hold what another character of yours crafts with (cloth
  for your tailor, green gear for your enchanter) and no binding takes it, the mailbox window offers
  one: "Sadie Ember is your enchanter (skill 140). Send them the 3 items that disenchant instead?"
  **Bind** makes an ordinary binding, and the list shows the items going to them before you press
  Send; **Not for Sadie** stops the offer for that character and profession. Never your bank alt, and
  never a profession this character has itself. `/mw feature crafterOffer off` turns it off.
- **Your alts' professions, at login:** every character you log in is remembered with its crafting
  professions. A few seconds after your next login on another character of that realm and faction,
  one chat line names the ones that have no binding yet and the **Suggested bindings** window opens: a
  row per character and profession (all eight: Alchemy, Blacksmithing, Cooking, Enchanting, Engineering,
  First Aid, Leatherworking, Tailoring) with **Bind** (an ordinary binding for all your characters:
  that profession's materials go to that character instead of the bank alt, and stay on it when you play
  it; pressed again it takes it back) and **Not for <name>** (never suggested again; a second press takes
  that back while the window is open), **Bind all** (every row; characters who share a profession: the
  highest skill gets each material until it is done with it, then the next) and **Not now**. Nothing is bound without a press. Each character and profession opens the
  window once; what you left is under Settings > Mail routing... > **Suggested (N)...** and in Quick
  setup's step 3. Never your bank alt, a profession the character you are on has itself, or a profession
  you already bound to a friend. Logging in mid-fight, the window waits for the fight to end; with the controller UI
  on it waits for the Mailworthy window at your next mailbox (a window of ours takes the D-pad while it
  is open), and closes with the mailbox. Off: Settings > Bags and more > **Suggestions: off**, or `/mw feature altBindings off`.
- **Who runs Mailworthy:** wherever Mailworthy's windows name a player (the friends and guild
  windows, the "To:" lines at the mailbox, the ledger, the bank alt picker), the Mailworthy icon
  follows the name when that player runs Mailworthy too (their Mailworthy said hello, one of
  their characters it listed, or one of your own characters); the window's bottom line says
  what the icon means. `/mw feature peerMark off` hides it.
- **Update nudge:** when a player in your guild or group runs a newer Mailworthy, one chat line
  says so ("Mailworthy v0.31.0 is out (Bob has it); you have v0.30.0. Update from CurseForge."),
  once a session, and a line at the bottom of the Mailworthy window and of the settings says the
  same until you update. Each Mailworthy says its version after its hello (from this release on;
  older ones keep working and just don't say it). Only versions heard straight from a player
  count: nothing is passed on. `/mw feature versionNotice off` hides it.
- **Tags in Auctionator too:** with Auctionator installed, the same AH / B / DE / V tags the
  bags show appear on the item icons of Auctionator's Selling tab (its bag list and the item
  being posted), on the characters whose bags show them. `/mw feature auctionatorTags off`
  hides them. Selecting an item there checks its price, and the tags follow that price at once,
  not only after the next scan (`/mw feature priceWatch off` turns that off). A DE tag's tooltip
  says which auction price it beat.
- **Class-only items to a friend of that class:** a scroll or piece of gear whose tooltip says
  "Classes: Mage" can go to your mage friend. In `/mw friends`, pick the player; when their
  class is known (party, guild, your own characters), "Mage items" is the first choice. It
  takes only what your own class can't use, with the same price cap and Skip once.
- **Lockboxes to a rogue, Comprehension scrolls to a mage:** a "Rogue items" binding also
  takes every locked lockbox, and a "Mage items" binding every Comprehension scroll, so your
  rogue friend or alt can level Lockpicking on them (a mage, Comprehension). Like a
  profession's materials they go whatever their price, also with no auction price or without
  Auctionator, and to the bank alt instead only at or above the binding's price cap. A lockbox
  someone already picked isn't sent (nor the locked ones of the same kind, until you have
  looted it). Without such a binding nothing changes. On a rogue or a
  mage, its own lockboxes or scrolls stay in the bags ("Keep my professions' materials"); the
  row's button still sends one to a friend, and a bank pin to the bank alt.
- **Class reagents to their class:** a class binding also takes that class's reagents (a shaman's
  Fish Oil, Shiny Fish Scales and Ankh; a mage's or a priest's Light Feather; a druid's seeds and
  berries; a rogue's poison reagents (not vials, which alchemists use too); a priest's candles, a paladin's symbols, a mage's
  powder and runes, a warlock's stone and figurine), whatever their price, like lockboxes. On a
  character of that class they stay in the bags ("your Water Walking needs it").
- **Potions to a player:** in Mail routing, **Healing potions** and **Mana potions** under the player's class
  row are two bindings: one sends every healing potion (Minor to Major) to that player, the other every mana
  potion, so your tank can get the healing potions and your healer the mana potions. For both kinds to one
  player, bind both rows. Each has its own price cap and its own Remove. Like a profession's materials they go
  whatever their price, also with no auction price or without Auctionator, and follow the normal rule only at
  or above the binding's price cap. A warrior or a rogue is offered Healing potions only. The best potion of
  each kind that you can drink yourself stays first (**Your best bandage and potions stay**, below); to keep
  others, lock them. Elixirs, flasks, food and bandages are not part of a potions binding. A guild's template
  can name a player for each kind too (**Guild template**, below). A **Potions** binding made in 0.51 or 0.52 (both kinds)
  becomes the two at your next login, with the same player and cap.
- **Guild template** (`/mw guild`, or **Mail routing...** in Mailworthy settings, then **Guild...**; **Guild rules: on / off**
  is on the Mail routing list too): the guild master
  (or an officer, the rank right below) presses **Add a rule...** and sets one rule per
  profession: "Enchanting to Bob", "Alchemy (herbs) to Ann", "Tailoring (cloth) to me", each
  with a price cap (and, for the Enchanting rule, the same **Gear** button as a binding of your
  own), then **Publish to guild**. Every guild member running Mailworthy gets a
  chat line and the Guild window shows "Guild template from ..." with its rules; nothing is
  mailed until they press **Use guild rules** once. Later updates then apply on their own
  (with a chat line). **One press turns the guild rules off** again: "Guild rules: on" in the
  Guild window, or on the Bindings heading of the Mailworthy window. Like a binding, a rule
  takes only the profession's primary materials. When two rules take the same material
  (metal and stone: Blacksmithing and Engineering), it goes to whichever recipient has the lower
  skill in their profession, so both keep levelling. (Your own characters bound for one
  profession are the exception: the highest skill that still needs the material gets it, so one
  crafter finishes first. With tailors at 110 and 34, linen goes to the first until 115, then to the other.) Your own bindings come
  first, and a rule for a profession you have yourself is left out (a tailor keeps their
  cloth). Skip once works on guild rules too. Any guildmate running Mailworthy passes a copy on
  to whoever logs in (hidden addon messages), so the guild master doesn't need to be online; a
  copy is taken only when its author is the guild master or an officer in your own roster, and
  only its rules for guild members. `/mw feature guildTemplate off` turns all of it off.
  **Food and potions** (the window is now titled **Guild rules**): Add a rule... also offers **Healing
  potions**, **Mana potions** (not for a warrior or a rogue) and **Food**, which then asks what the member
  eats (Tank, Strength, Agility, Caster, Healer, Fishing or Herbalism food): "Tank food to Tessa", one
  player per kind, each with a price cap. For a member they work like a friend's Food or potions binding
  that the guild made: after your own characters (a food one of them eats), the best potion you can drink
  yourself and your own bindings, under the rule's cap, shown before Send with **Guild** lit on the row's
  switch (**Me** puts it back on its own rule for the visit). Mailworthy reads the named player's level
  and class from your guild roster: a rule takes a food or a potion only while that player is old enough
  for it and **less than 20 levels past it** (your level 15 Bisque isn't mailed to a level 60 tank;
  Fishing and Herbalism food only needs them old enough), nothing for a player the roster no longer lists,
  and never a mana potion for a warrior or a rogue. The row's Guild still sends one the level rule left
  off. With **Send food to who eats it** off, no food rule takes anything. These rules travel in a message
  of their own: a guildmate on a Mailworthy from before them keeps the profession rules and mails no food
  or potions to the guild until they update. What they mail counts in the guild contributions too.
- **Stale auction prices** get a nudge at the mailbox: once your Auctionator prices are over
  3 days old, the Mailworthy button gets a **!** and the window says so (past 7 days
  Mailworthy stops trusting them, and those items go to the bank alt to wait for a fresh price,
  like items with no price yet). When another Mailworthy user in
  your guild or group has scanned in the last 2 days, it says who, and one chat line tells
  you at the mailbox. Only the day of each player's scan is shared (with the addon messages
  above), never prices, and it never changes what gets mailed. `/mw feature staleNudge off`
  hides it.
- **Worth a mailbox trip**: away from a mailbox, when you have 4 or fewer bag slots left and
  something in your bags would be mailed, one chat line a session says so ("2 bag slots left.
  14 items are worth mailing: +2g 10s more than vendoring."), and the minimap button's tooltip
  carries "Worth mailing now: 14 items, +2g 10s" while it holds. The count is the one on the
  backpack button (profession bags and the reagent bag don't count). Your bags are only
  valued at or under 4 free slots, out of combat, when something in them changed. Without a bank alt it speaks up only when a
  binding would mail. Nothing is sent. `/mw feature tripNudge off` hides it.
- **Mail ledger** (`/mw ledger`, Settings > Mail routing... > Mail ledger...): Mailworthy logs every mail
  your characters send (its own and Blizzard's Send button) and every item or gold you take
  out of the mailbox: date, both names, subject, each item with its count and value. **Export
  log...** puts all of it in a copy box, so you can show where items went. From the same log,
  when another player mails you more than you've mailed them back, you see it: a chat line
  when you take it ("Received 20 Linen Cloth (10s) from Bob. You've received 10s more from Bob
  than you've sent back."), a line at the top of the Mailworthy window, the ledger window and
  their binding in Friends. Pay back by mail, materials or gold; it counts when it goes.
  **Mark paid** (two presses) clears it if you settled another way. Only your own side ever
  shows: nobody is listed as owing you. Values are taken when the mail is sent: your prices
  for what you send; for what you receive, when the sender runs Mailworthy too, whichever of
  the two players had the more recent auction scan when the mail went (theirs counts at most
  3x your own price), else your price when you take it. When that value differs from the
  sender's, the receiver's Mailworthy tells theirs (as soon as the two are online in the same
  guild or group), so both see the same number. The export shows each value's scan age. Your own
  characters, the auction house, system mail and COD mail don't count; a returned mail takes
  back what you sent. `/mw feature ledger off` stops all of it.
- **Paying back** (2026-11-22): one line in the Mailworthy window says what you owe ("You owe Bob
  1g 49s"), with a small meter of what you've paid back so far and what this Send would pay, and
  **Ledger...**; in the ledger window, **Part paid** on a player's row (an amount, two presses) logs
  part of it paid another way (an enchant in person, a trade). When the player who mailed you runs
  Mailworthy, it
  also sent a short **needs note** with the mail (their level, class, bag sizes and the ammo their
  ranged weapon fires; nothing else, whispered to you only), and your Mailworthy suggests what your own
  professions make that they could use: **payback ideas** ("Woolen Bag: Bob's smallest bag holds 6; this
  one holds 8"; a quiver for a hunter, armor of the type they wear or a cloak for an empty slot, a wand, a
  scope, a sharpening stone or weightstone for their weapon, ammo, potions, food or bandages for their
  level), with the materials you have, at the mailbox (behind the **Ideas (N)** button on that line) and
  when you open that profession's window. Their
  Mailworthy also says what their weapons are, the size of their quiver and which gear slots are empty
  (the gear note, sent with the needs note). A gatherer pays back in kind: a player you owe whose
  profession uses something in your bags is suggested at the mailbox for this visit.
  Mailworthy never crafts: once you've made it, its row's pick button offers that player after Me, a
  payback for this visit (off until you pick it), mailed as "Mailworthy: made for you (Woolen Bag)". It
  counts off what you owe at its auction price, or, with none, at its materials (never more than you
  owe). Your own needs note: Settings > Bags and more > **Tell crafters** (on by default).
  `/mw feature paybacks off` stops the note, the ideas and the pick.
- Profession tools (fishing poles, Mining Pick, Blacksmith Hammer, Skinning Knife, ...)
  always stay. Gold is never attached.
- **Your professions' materials stay** (on by default; Settings has a switch per profession, per
  character: **Here** keeps them to bank on that character, **Alt** mails them to your bank alt to
  hold, **Off** is for a profession you aren't leveling there, and then they are valued like any
  other item: an enchanter bank alt can sell the dust from what it disenchants while your mains
  keep their materials, and a First Aid you trained once stops holding your cloth). A profession at skill 25 or below that is
  holding something in your bags is asked about once at the mailbox ("First Aid is at 5. Leveling it
  here?"): any answer sets its switch, and nothing changes until you answer. The switch covers:
  cloth for a tailor or first-aider, leather for a leatherworker, metal and stone for a
  blacksmith or engineer (plus parts, explosives and devices), herbs for an alchemist, dust,
  essences and shards for an enchanter, meat and fish for a cook. Each profession also keeps
  the other materials it **levels** with: a blacksmith's gems and lower elementals, an
  engineer's cloth, a cook's tea herbs, a first-aider's potion herbs, venom sacs and
  Tourniquet leather (Forever's First Aid makes healing potions). Valuables a profession only
  uses at skill 300 (Essence of Water, Righteous Orb, Star Ruby, Arcanite, ...) still go to
  the auction house; lock them to keep them. Gathering professions keep nothing: what they
  gather is what gets sold.
  The same button (per character) has a third state, **on my bank alt**: these materials are
  still kept for your crafting, but they wait on the bank alt instead of in this character's
  bank. They show the **BA** tag and are mailed with the other banked items (Send by tag's
  **BA** switch holds them back too). Materials to convert now (leather to the next tier) stay here, and so does
  everything a hard keep covers; you mail them back from the bank alt when you craft.
- **Materials you've levelled past are mailed again.** First Aid keeps each cloth until the
  next bandage is learnable (Linen Cloth until 80, Wool until 150, ...). Everything else is
  kept until every recipe that uses it, directly or through a part the profession makes
  (bolts, cured hides, grinding stones, blasting powders), has gone grey. That comes from all
  of Forever's recipes, read one by one (Forever reuses older materials well past where
  Classic moved on: a blacksmith keeps Iron Bar for good, for the Iron Buckle in a 310 belt).
  Alchemy herbs that still make level-60 potions (Swiftthistle, Stranglekelp, Goldthorn,
  Khadgar's Whisker, Arthas' Tears, Purple Lotus, Wintersbite, plus Oily Blackmouth) stay for
  good, and so does anything used at 300. **Leather** past its own recipes stays while
  converting it up (4 Light Leather make a Medium) is worth more at the auction house than
  selling it, and goes when selling pays. The window says "your First Aid needs it (until
  skill 80)" or "convert it: 4 make a Medium Leather (pays more)". The tables:
  `Mailworthy/TierData.lua` (built from `tools/tiers/data.py`). The same goes for
  **bindings**: once your friend's skill in the bound profession is past a material, it goes
  to your bank alt instead (or to another binding that still needs it). Their skill comes
  from their Mailworthy (sent with the addon messages above, again after each skill-up that
  passes a material), the guild roster (Blacksmithing, Tailoring, ... but not First Aid or
  Cooking), or your own character's last login. When nothing is known, the binding takes
  everything, as before. `/mw feature tiers off` keeps every material again.
- **Tier check** (the tiers above come from a beta-client snapshot, so they are checked against
  the live realm): when you open one of your own crafting professions, Mailworthy reads the
  colour of every recipe you know (orange / yellow / green / grey) and which materials it uses.
  A material the table calls done that a recipe above grey still uses (directly, or through a
  part like a bolt of cloth or a grinding stone) is listed in `/mw report` ("tier check: Linen
  Cloth still used by Soft-soled Linen Boots (yellow) at skill 120, table says done at 115"),
  and it stays in your bags until the window shows that recipe grey. First Aid cloth is not
  checked (it is done when the next bandage can be learned, not when the old one turns grey).
  Read only: nothing is clicked or changed in the profession window. The same lines are saved in
  Mailworthy's SavedVariables (`MailworthyDB.tierCheck`, written at `/reload` or logout), so
  running `/mw report` is optional. `/mw feature tierCheck off`.
- **Your best bandage and potions stay** (Settings > Mailing > **Keep my best bandage and potions**, on by
  default): the best bandage in your bags that your First Aid skill can use, the best healing potion your
  level can drink and the best mana potion (not on a warrior or a rogue) stay in your bags, every stack, with
  no tag; the row says "the best bandage you can use (First Aid 225)". The lower ones are valued as before:
  AH when it pays, else **V**. One you can't use yet (a Major Healing Potion at level 30) is never the one
  kept. It comes before a binding too: with **Healing potions** bound to a friend, your best one stays and
  they get the rest. The row's switch still sends one to a binding's player for the visit, a pin still moves
  it, Return to sender still sends back what another player mailed you, and a lock still wins. Each character
  has its own switch; it starts **off on your bank alt**, which holds them to sell. `/mw feature keepBest off`
  turns it off for the account.
- **Hand down bags** (Settings > Mailing > **Hand down bags**, on by default): a spare bag in your bags that
  is bigger than one you use stays, so you can put it on; the row says "bigger than your 10-slot bag" (or
  "you have an empty bag slot", or the same for your bank). "One you use" is the four bags you carry and the
  bags in the bag slots you bought in your bank; a quiver or a profession bag in a slot is never compared,
  and only plain bags are handed down. A spare that is no bigger than any of them is mailed to the
  **highest-level alt that could use it** (same realm and faction), whatever its price, shown like any
  recipient: a "To:" line and "to <name>" on its row. An alt gets one bag per slot it could use: the spare
  bags it already holds and the ones your characters mailed it, until it takes them out of the mail, count. A bag no alt could use is valued as before
  (AH when it pays, else **V**). Bank bags can only be read at the bank, so a character's count once it has **opened its bank**;
  until then only the bags it carries do, and if its bank turns out to need a bag it sent away, the alt mails it
  back unless it uses it. An alt counts once it has **logged in with this version**. The
  row's switch puts a handed-down bag back on its own rule for the visit (Me), or sends one that stays to
  the alt; a pin still moves it, Return to sender still sends back what another player mailed you, and a
  lock still wins. Each character has its own switch. `/mw feature handDown off` turns it off for the
  account; `/mw report` lists the bags it knows of ("hand down bags:").
- **Send food to who eats it** (Settings > Mailing > **Send food to who eats it**, on by default): a food
  with a Well Fed bonus goes to the character of yours it is best for (same realm and faction), whatever its
  price, shown like any recipient: a "To:" line and "to <name>" on its row. **Fishing** and **Herbalism**
  food to your highest skill ("Fishing food: Fisher has your highest Fishing (225)"); **Stamina** and
  **Armor** food to your tank, and with no tank to any of your characters; **Strength**, **Agility**, attack
  power and critical strike food to the characters that fight with those; **spell damage** and **Intellect**
  food to your casters, **healing** and **Spirit** food to your healers. Who is what comes from the class and
  the talent tree with the most points (a warrior or paladin in Protection is a tank; a Shadow priest a
  caster). Of several that fit, the **lowest level that can eat it** gets it: the food is still the best one
  for that character. When the best character is the one at the mailbox, the food **stays** ("your
  Protection warrior eats it"), also when the auction house would pay for it. Friends: **Mail routing > Add a
  binding... > Food** asks what the player eats (Tank, Strength, Agility, Caster, Healer, Fishing or
  Herbalism food); your own characters come first, the binding gets what none of them eats, under its cap.
  The row's switch reads **Me | Friend** as for any binding (one of your characters is "Friend" there too):
  Me puts the food back on its own rule for the visit. A character counts once it has **logged in with this
  version** (its talents are recorded then); your bank alt never gets food this way, and the switch starts
  **off on your bank alt**. Plain food and water, zone-only speed food and feasts are valued as before, and
  so is a food whose text Mailworthy doesn't know (English, German, French, Spanish, Portuguese and Russian
  clients are covered). A pin still moves a food, Return to sender still sends back what another player
  mailed you, and a lock still wins. `/mw feature food off` turns it off for the account; `/mw report` lists
  who counts as what and where each food goes ("food routing:").
- **Sell what I gather** (off by default, a setting turns it on): for a gatherer who also
  crafts with the same materials (a miner-blacksmith, an herbalist-alchemist, a
  skinner-leatherworker, a fisher-cook), what the gathering profession brings in is mailed
  to be sold instead of kept for the craft. Mining counts all metal and stone (ore, stone
  and the bars its smelting makes).
- **Send by tag** (settings: AH / DE / BA / V, one switch each): what Send takes of the bank
  alt's share, by the verdict the bag tag shows. **AH** (list it), **DE** (disenchant it) and
  **BA** (bank it on the alt for a later phase) are on; switch one off and those items stay in
  your bags (the window says "sending Auction items is off"). **V** (a vendor pays more) is off:
  switch it on and items the auction house prices under a vendor go to the bank alt too, for it
  to sell, with their postage counted in the total (it is often more than the item is worth).
  Grey junk, items with no auction price and failed price lookups still stay. The switches
  change what is mailed, never a tag; a binding's share, a return, a pinned item and every hard
  keep are untouched.

```
/mw                   settings: bank alt (pick, type, or "This character is my bank alt"), minimum gain, disenchant, listing length, tags, lock symbol, a Here / Alt / Off switch per profession, Mail routing..., minimap button
/mw scan              what Mailworthy would mail and why, with the numbers (sends nothing)
/mw setup             quick setup, step by step: your bank alt, what you are leveling on this character, your friends and guild, the presses worth knowing
/mw routing           where your mail goes: your bindings (Add a binding...), the guild's rules, the bank alt (also /mw friends)
/mw guild             your guild's template: guild rules on / off; the guild master and officers edit and publish it
/mw summary           on your bank alt: what to list, disenchant or vendor
/mw locks             this character's locked items, each with Unlock (also for one no longer in your bags)
/mw pins              the account's pinned items, and where this character banks them (BA / BH)
/mw pinwarning on|off the warning when a pin to the bank alt takes what your profession uses
/mw report            a copyable report for bug reports
/mw feature <name> on|off   turn one piece off to isolate a problem (then /reload); /mw feature lists them
/mw help              all commands
```

The design, decision rule and phases are in [docs/PLAN.md](docs/PLAN.md).

## Guild contributions and the API for other addons

Mailworthy counts what each of your characters mails because of your **guild's template**
(the guild rules above), so Raid Ledger's guild contributions widget can thank the big givers.
Only a guild rule's mail counts: your own bindings, the bank alt, Return to sender and mail
sent with Blizzard's Send button never do, and neither does mail to your own characters (an alt
who is the guild's crafter included). Items count as **stack units** (20 Strange Dust in one mail
= 20), per sending character, per UTC day for the last 35 days, plus an all-time total since the
character's first counted mail. Nothing sent before this version is counted. The mail log
marks those mails "guild rule: Enchanting" in Export log. There is no switch.

Each character also tells its **guild** (only the guild) its own counts, right after its hello and
when you close the mailbox after mailing something because of the template, so any guildmate who
exports with LedgerLink carries everyone's (operator, 2026-11-08: "Yes, share in hellos"). Only the
counts and since when go; never the items or who got them. A guildmate's counts are kept
(`MailworthyDB.guildHeard`) while they're on your roster and heard from in the last 60 days, are
checked like every hello, and change nothing Mailworthy mails. Your own counts are in
`MailworthyDB.guildGiven`.

**`MailworthyAPI.v1.GetGuildExport(guildName)`** is a read-only global for other addons
(LedgerLink calls it when it builds its export string for Raid Ledger). `guildName` is optional
(default: your current guild; at logout pass the name you cached). It never errors, never writes
anything, returns new tables every call (never Mailworthy's own), and returns `nil` outside a
guild or when there is nothing to say. Otherwise, exactly the shape Raid Ledger's contract
defines (story ROK-2148; a part with nothing in it is left out):

```lua
{
  generatedAt = <GetServerTime()>,
  template = {                         -- the guild template you hold (no price caps, no on/off choice)
    rev = <revision, the author's server time>, author = "<Guild Master>",
    rules = { { professionSkillLineId = 333, recipientName = "<Name>" }, ... },   -- at most 8
  },
  peers = { { name = "<Name>", lastSeenAt = <server time> }, ... },
    -- Mailworthy users on this guild's roster heard from in the last 60 days, newest first, at most 1000
  givers = { { characterName = "<Name>", itemsAllTime = <n>, countingSince = <server time>,
               days = { { day = <floor(server time / 86400)>, items = <n> }, ... },
               asOf = <server time those counts were taken> }, ... },
    -- your characters with anything counted for this guild (asOf = generatedAt), then guildmates whose
    -- Mailworthy told yours theirs (asOf = when they did; only while on the roster); yours first, then
    -- theirs, each most first; at most 200; days ascending, the last 35 UTC days, non-zero only
}
```

Names are as Mailworthy holds them ("First Surname", no realm) and at most 48 bytes; a longer
one is left out, never shortened. Nothing else leaves: no gold, no item names, no mail log, no
bindings, no bag contents. `/mw report` has "guild contributions" and "guild export" lines (counts
only: what is counted, and what the API returns right now).

## Beta unknowns (check in game)

Everything unverified is wrapped defensively (pcall / nil checks). Results of
each in-game round are in [docs/DISCOVERY-SESSION-2.md](docs/DISCOVERY-SESSION-2.md).

| API / behaviour | What to check | Status |
|---|---|---|
| **The Leather board** (beta, 2026-12-24; `Board.lua`; on in alpha and beta builds, else `/mw feature leatherBoard on` and a /reload): its look. The art is Forever's own by atlas name (the metal frame's pieces, the legacy reward cards, the cursor's move arrows) and `UI-Classes-Circles`, with `SetTextureSliceMargins`; the names and sizes were read in Blizzard's source, only the specs have drawn it | at a mailbox: a metal frame with leather boards, the bank alt first, then each player, three shelves on the right; no green or missing squares, no text over another or over the frame, the cards' corners not stretched; also with a wide font and on a small screen. `/mw report`'s "leather board: on" line ends in "Forever's art" ("plain": the client lacks a piece) | not seen in game |
| The board's **moving by mouse** (`RegisterForDrag`, `OnDragStart` / `OnDragStop`, `IsMouseOver`, `GetCursorPosition`; `BoardCarry.lua`) | drag an item to another board and let go: the icon follows the mouse, the place under it lights up, the item stands there with "you moved it, this visit"; let go beside the boards: it stays. The same with its arrows and a click; Undo; an item moved to the vendor, then your bags sorted or its stack split: it still waits for the vendor; the next visit it is back on its own rule | not seen in game |
| The board's **controller keys**: Square picks an item up and goes to the next place, Cross puts it there, Triangle goes to Send and back, Circle puts it back or closes the window (`PadKey`'s own bindings) | each of them, then close the mailbox and jump, target and use an item: nothing is blocked, and `/mw report` lists no blocked action | not seen in game |
| The Bank shelf's **All 5 to <bank alt>** button (2026-12-28; `BoardAlways.lua`): beside the shelf's name; with the shelf opened large, at its foot; where page buttons leave no room, on the line over the boards | press it: every item there stands on the lower half of the bank alt's board, Undo takes all of it back, the button overlaps nothing; send, then on the bank alt take the mail: it is held for this character, a binding of its own doesn't mail it back, **Send back** does | not seen in game |
| **Nothing Mailworthy decided holds a drag** (2026-12-28; `Moves.lua`, `Held.lua`): an item a binding keeps for this character, one whose price lookup failed, one another player mailed here, put on any board or shelf; and the bank alt keeping what was sent **to be sold** for the auction house | put such an item on the upper half of the bank alt's board and send; on the bank alt take the mail: it is on the Auction house board, tagged AH, and Send mails nothing back; list it, and once it sold and the mail's money is taken `/mw report`'s "held" line has no "to be sold here" left | not seen in game |
| The board's **tooltips beside the window** (2026-12-29; `MailTooltip.lua`): the item's, and the game's "Equipped" comparisons with it, moved by a hook on Blizzard's `TooltipComparisonManager` (read in its source); a comparison with no room beside the window isn't shown | at a vendor, hover a piece of gear you have something equipped for, also with other addons adding lines: none of the tooltips covers the window, at the mailbox and the bank too; then hover gear in your bags: its comparisons stand where they always did | not seen in game |
| **A soulbound item moved** between the vendor, the bank and Your bags (2026-12-29; `Moves.lua`) | at a vendor, Move it on a soulbound piece, then the Bank shelf: it leaves the list and Vendor all doesn't sell it; at the bank it is under this bank, and **Bank** or **Deposit all** puts it there; moved to a player's or the bank alt's place, it stays in hand with "it is soulbound" | not seen in game |
| **In this bank**, the bank alt's column (2026-12-29; `Stored.lua`, `BoardStored.lua`): items are taken out with `C_Container.PickupContainerItem` / `SplitContainerItem`, then `PickupContainerItem` on an empty bag slot (all read in Blizzard's source; Mailworthy had only ever put items in). How long the server takes per stack is a guess (a new one each 0.25 s, up to 10 s waiting for one to arrive; one that comes later is in the bags, not marked). Whose an item is comes from what was stored since 2026-12-24 and from the mail log before that | on the bank alt, at the bank: the column lists each character with what they mailed here; **Send back** on one: it lands in your bags, the line says "goes back to ... at your next mailbox", nothing stays on the cursor; part of a bigger stack: only their share is taken out; at the mailbox it is on their board, Send mails it. Also with a bag addon's bank window, with the bags full (it says so), and with the bank closed mid-run (it stops). On a small screen or with a wide font the column stands under the bank's own board; its tooltips stand beside the window | not seen in game |
| The board's **answers on the board** (2026-12-26; `BoardNotes.lua`, `BoardPop.lua`): the line at the top asks one thing at a time with its own buttons ("1/3 >" for the rest), the cog on a board opens a small panel. Only the specs have drawn either | with a barely trained profession: Here, Alt and Off are on the line and answer there; a player's cog: their bindings with Skip and Remove, nothing behind the panel can be pressed, Circle or a press beside it closes it | not seen in game |
| **Several items at once** and **holding Cross** (2026-12-26; `BoardSelect.lua`, `PadKey.lua`): `IsControlKeyDown`, `IsMetaKeyDown`, `IsShiftKeyDown`; a hold is a press with no release 0.35 s later (`IsKeyDown("PAD1")` where a release never arrives). Item kinds are named by `C_Item.GetItemClassInfo` / `GetItemSubClassInfo` | Ctrl+click (Cmd on a Mac) and Shift+click pick items, then drag one of them: all go; Select does it without a key. With a controller: a quick Cross locks, a held one picks and does not lock on release; Square moves them | not seen in game |
| **A board opened** from its picture, two side by side (2026-12-26; `BoardOpen.lua`) | press a round picture: that board fills the window; press a small one: both side by side, the window wider when it has to be; press the picture again or All boards: back. L3 does the same | not seen in game |
| The board **at the vendor and at the bank** (2026-12-26; `BoardDocks.lua`): one set of frames moved between the three windows with `SetParent` | at a vendor and at a bank: the same leather look, Sell or Bank on each item, Vendor all / Deposit all, which becomes Stop while it runs; then a mailbox straight after: the board is there, nothing is left in the other window; List, and the lists are as before | not seen in game |
| **What moves** on the board (2026-12-26; `BoardFly.lua`): `CreateAnimationGroup`, `Translation`, `Scale`, `Alpha` (in Forever's API documentation), and `OnMouseWheel` for a board's pages | lock an item: its icon glides to Your bags; Send: icons fly to each player's picture, the board counts "1 of 2 mails sent"; no picture stays behind; the wheel turns a long board's pages. `/mw feature boardMotion off` stops it all | not seen in game |
| The board's **speed**: each bag read with its redraw is timed with `debugprofilestop` (in Forever's API documentation); measured only outside the game: 80 stacks, 2.8 ms a press | with full bags, lock and move a few items, then `/mw report`: the "slowest" figure on the leather board's line | not seen in game |
| **Held** and **Send back** (2026-12-24; `Held.lua`): what a main stores on the bank alt (BA) is held there for it. The counting rests on the game confirming each mail and each item taken out of one; only the specs have done either | on a main mail something tagged BA; on the bank alt take it out of the mail: its tag is BH and the tooltip says "Held for <main>". At the mailbox the line "Holding ... for <main>" shows with **Send back** and doesn't overlap its button; pressed, the stacks are under Mailing "back to <main>"; Send, and the line is gone. The same after **Open All** in Blizzard's inbox | not seen in game |
| The mailbox's **question about a barely trained profession** (2026-12-24; `MailBanners.lua`): one line over the list, "First Aid is at 5. Leveling it here?", with Here, Alt and Off on its right and Here lit. Only the specs have drawn it | on a character with a crafting profession at skill 25 or below, its switch never touched, and one of its materials in the bags: open the mailbox. The line shows, the text and the three buttons don't overlap, the D-pad reaches them; Off: the material leaves "Staying" (or is tagged for the vendor), chat says so, and the line never comes back | not seen in game |
| **Several of your own alts with one profession** (2026-12-24; `Routes.Order`): the highest skill that still needs a material gets it, by the skill each alt had at its last login | bind two alts that share a profession (Suggested bindings > Bind all), with a material both use: it goes to the higher one; one that the higher one is done with goes to the other (the preview shows it before Send) | not seen in game |
| Mail routing's **Bound** rows and Quick setup's bindings line (2026-12-11). Step 2 of Add a binding... ("What should <name> get?") shows a row the player already bound to that player as "<what>: Bound", lit; a press turns it to "Sure?", a second removes the binding and the window stays on step 2. Quick setup's step 3 places its rows under the "Your bindings: ..." line as drawn (`GetStringHeight`). Only the specs have drawn either | with a binding to a player: Mail routing... > Add a binding... > that player: its row reads e.g. "Healing potions: Bound" and is lit like the player's own professions' rows; one press says "Sure?" and "Press again to remove this binding.", the second "Binding removed." and the row reads "Healing potions" again, unlit; left alone three seconds it goes back to Bound and nothing is removed. With eight or more bindings, `/mw setup` step 3: the "Your bindings: ..." text ends above the first row, never over it | **not seen in game** (specs only) |
| A trade good's price **by depth** (2026-12-10, pick 4D): `Auctionator.Database:GetPriceHistory(dbKey)[i].available` for the last scanned day is read as the units listed (not Auctionator's stable API; it keeps the day's highest count, so a buyout later that day overstates it). Assumed, not measured: that the count is of units, not listings, for a stackable trade good on Forever's pooled auction house | with Auctionator, right after a scan, on a trade good whose price is well above its usual one: `/mw scan` shows "AH <price> each (counted by depth: last scan <x> with <n> listed, usually <y>)" with `<n>` close to what the auction house lists for it, and the bag tooltip says "the last scan says <x> with <n> listed; usually <y>". If `<n>` is wildly off (a count of auctions, or of another day), send `/mw report` | **not seen in game** (specs only) |
| A kept row's **AH** and the price spike (2026-12-10): a third segment on a banked row's switch (Here \| Alt \| AH; five segments a row at most, it was four), the "AH spike" chip, and a material a profession keeps moving to Mailing by itself when the last scan is at least twice the 3-day median. Only the specs have drawn the wider switch; the spike rule's numbers are judgement | at a mailbox on a character whose profession keeps a material: its Staying row reads Here \| Alt \| AH with Here lit, none of the three cut, and the item's name still readable beside it (a row with a friend's binding and a guild rule too has five segments); AH moves it to Mailing with the AH chip and it is back under Staying at the next visit. With a material scanned today at twice its usual price or more: it is under Mailing with "AH spike" before any press, its bag tag reads AH, Here puts it back and keeps it there on the next visit, AH lets it go again; `/mw scan` shows "auction house: a price spike" | **not seen in game** (specs only) |
| The vendor window's **Soulbound** heading (2026-12-10): a soulbound item a vendor buys is listed under it, after To sell and before Kept, each row with its Sell button; Vendor all counts and sells them too and asks first ("Sell 4 (1 soulbound)?"). Only the specs have drawn it | at a merchant with a soulbound item a vendor buys in the bags (an outgrown quest reward): the window opens with it under Soulbound, the heading on one line; the merchant button and Vendor all count it; Vendor all's first press asks, the second sells everything listed; the row's Sell sells just that one; a press on the row moves it to Kept and Vendor all then needs one press. **Lock (press the row, or Alt+click) any soulbound gear you still use before Vendor all**: past the 12 Buyback slots a sold one is gone | **not seen in game** (specs only) |
| The vendor dock opening by itself (`Vendor.lua`): it follows `MERCHANT_SHOW` / `MERCHANT_CLOSED`, while the game shows and hides `MerchantFrame` from `PLAYER_INTERACTION_MANAGER_FRAME_SHOW` / `_HIDE` (Forever's `PlayerInteractionFrameManager.lua`; `MerchantFrame_OnHide` calls `CloseMerchant()`). Read in the source, not measured: the order of the two pairs when one merchant is opened straight from another, and whether a second `MERCHANT_CLOSED` can arrive after the next `MERCHANT_SHOW`. Since 2026-12-10 every merchant opening logs what the dock did and why, and a `MERCHANT_CLOSED` that the merchant window outlives | the next time the dock doesn't come up at a merchant: `/mw report` right there. "last merchant visit:" says why: "nothing to sell" (with "N tagged V not listed": mailed by another player), "opened folded, as you left it", "\"Open at a merchant\" is off", "N not loaded yet", or "then MERCHANT_CLOSED came with the merchant window still up" (**that one is the event order above: report it**); "the bag scan didn't finish" or "opening it didn't finish" comes with an `[error]` line in the log and the chat line "something went wrong ..." | open (2026-12-10) |
| The Suggested bindings window at login (`Suggest.lua`, `SuggestUI.lua`, 2026-12-06): opened by a `C_Timer.After` 5 s after `PLAYER_LOGIN`, centred, with one chat line; with the controller UI on it opens beside the Mailworthy window instead. Only the specs have drawn it | Log in on a character while another of this realm and faction has a crafting profession with no binding: the chat line and the window come up a few seconds in (after a `/reload` they don't: already shown); the rows don't overlap with a wide font ("Not for <name>" grows, the line is cut last); Bind turns to a lit Bound and the Mail routing list shows the binding; with a controller, nothing opens until Triangle at a mailbox, the highlight starts in the window, Circle returns to the Mailworthy window, and walking away from the mailbox closes it (the D-pad is the game's again); `/mw report` log lines `[suggest] login: ...` | not seen in game |
| The attached-stacks check before each mail (`Mailer.Mismatch`, 2026-12-06): a used slot by `HasSendMailItem(i)` (what Forever's `MailFrame.lua` `SendMailFrame_Update` asks; a client without it sends nothing: pressing Send says "Can't send: this game client doesn't say what a mail carries"; where it raises, the run stops before its first mail with "Mailworthy can't read the Send Mail tab"), each slot's item ID and stack count from `GetSendMailItem(i)`'s 2nd and 4th returns (read so by `SendMailFrame_Update`; legacy globals, not in the generated API docs, guarded), a count of 0 read as 1 for an item that doesn't stack; the slot's link from `GetSendMailItemLink(i)` (not in Forever's `MailFrame.lua`: when it is missing or gives nothing, the item ID and count decide) compared with the bag's link by item ID, enchant, gems and suffix only (`Mailer.Variant`). Only the specs have exercised it: a slot the game gives no item ID or count for stops the run | send a full list from the Mailworthy window (stackable items, gear, a random-suffix green): every mail goes as before. A run that stops with "mail N: ... is attached and isn't one of this mail's stacks; nothing sent", "Mailworthy can't read what is attached in slot N" or "Mailworthy can't read the Send Mail tab" with nothing else touching the mail is this check wrong: `/mw report` (its `api:` line says whether `HasSendMailItem` exists) | open (2026-12-06) |
| Quick setup's two switches (2026-12-03): **Open at a merchant** and **Open at the bank** on step 4, side by side under the Pins button (the second goes under the first when a wide font would push it past the window's edge). Only the specs have drawn them | `/mw setup` > 4 Controls: both read "on" and are lit green; switch one off, open a merchant with V items (or the bank with BH items): the Mailworthy window stays closed, its button under the merchant / bank window still opens it; with a controller the D-pad reaches both buttons and the highlight shows their explanation; `/mw report`: "vendor dock: ... opens by itself off (Quick setup)" | **not seen in game** (specs only) |
| This account's own auctions (`Auctions.lua`, 2026-12-03): a sale is counted when the money of a mail with a `seller` invoice is taken (`GetInboxInvoiceInfo`, read in Forever's `MailFrame.lua`), an expiry when the item of a system mail whose subject matches the global string `AUCTION_EXPIRED_MAIL_SUBJECT` ("Auction expired: %s") is taken. **That string is not in Forever's UI source** (it has no global strings); it is read with `rawget` and without it nothing is counted or used. Also assumed, not measured: the auction house's mail can't be replied to (`canReply` false, as the mail ledger already assumes for system mail); the item name in a sale invoice, in `GetInboxItem` and in the bag item's link are the same text (gear "of the Monkey" included); taking mail with a mail addon's Open All goes through `TakeInboxMoney` / `TakeInboxItem` / `AutoLootMailItem` | on the bank alt, let an auction expire and one sell, take both mails, then `/mw report`: "auction history: on; expiry subject "Auction expired: %s"; N item(s), 1 sold, 1 expired in 30 days" (**"expiry subject NOT FOUND" means Forever has no such string: nothing is tracked**); after three expiries of one item its bag tag turns **V**, the tooltip ends "Your auctions: 0 sold, 3 expired (30 days)." and `/mw scan` shows "your auctions: 0 sold, 3 expired in 30 days (20% to sell ...)" | **not seen in game** (specs only) |
| The first mail note (`FirstMail.lua`, 2026-12-01): the first mail a Mailworthy run sends a player who isn't one of this account's characters (or the bank alt) carries a body, "This postage was automatically delivered via Mailworthy." and "Mailworthy addon available on CurseForge.", through `SendMail(to, subject, body)`, the game's own third argument (Forever's `MailFrame.lua` Send button passes the body box's text there). Assumed, not measured: the body arrives with its line break and leaves a letter to take or delete after the items, as any mail with text does | send a binding's mail to a friend who has never had one: they get the items and the note, and a second Mailworthy mail to them has no text; a mail to your bank alt never has text; `/mw report`: "first mail note: on; players mailed (every realm): N"; `/mw feature firstMailNote off` + `/reload`: no text at all | **not seen in game** (specs only) |
| Square on a mailbox row (UX pass U4, 2026-11-15): `PAD3` bound with `SetOverrideBindingClick` on our own frame in PadKey's "window" set, like Cross and Circle; assumed free while the Mailworthy window drives the controller | with a controller at the mailbox and a binding that takes an item: the D-pad stops once per row (not on its pick button); Square on the row moves its pick (Me / Friend / Guild; a bank-here row: Here / Alt / ...) and the chip follows; with nothing to pick, Square does nothing; after closing the window Square is Blizzard's again; `/mw feature padPick off` + `/reload` gives Square back and makes the pick button a D-pad stop | open (2026-11-15) |
| Key bindings (`Bindings.xml`, UX pass U9, 2026-11-15): the client loads an addon's `Bindings.xml` by itself and Forever's Keybindings settings list addon bindings by `category` (`Blizzard_SettingsDefinitions_Frame/Keybindings.lua`: `ADDON_LOADED` with `containsBindings` rebuilds the list). Assumed, not measured: in controller mode a pad button can be bound to an addon binding there | Options > Keybindings > AddOns lists "Mailworthy: settings" and "Mailworthy: bug report"; bind a key and a pad button to each: away from a mailbox the key toggles Settings and the D-pad drives it, the other opens the report; jumping and targeting still work afterwards | open (2026-11-15) |
| Bank pins (`Pins.lua`): Ctrl+Alt+click on a bag item reaches the `HandleModifiedItemClick` post-hook (the lock's hook, which Alt alone reaches); with Ctrl held Blizzard's dress-up case may also run for gear. Controller: `PADRSTICK` (R3 / RS) bound in the bags with `SetOverrideBindingClick`, like L3; assumed free there, not measured | Ctrl+Alt+click an item: chat says "Bank pin on ...", the slot shows **BA** (with a bank alt; **BH** with Settings > Pinned items on bank here, or none), the Mailworthy window lists it for the bank alt (BA) or keeps it (BH); again unpins. With a controller: R3 on a bag item does the same, and nothing else happens (no camera or target change); `/mw feature padPin off` gives R3 back | open |
| Row presses on the vendor window and the bank dock (2026-12-06): a press on a row keeps the item (a Mailworthy lock) where it sold or banked it before, a **Sell** / **Bank** button at the row's right does that for one item, the bank dock has a Kept list, and the vendor window names what is tagged V and not listed. Only the specs have exercised the new rows (the button beside the row, the bank row's Bank button left of Here \| Alt, the wrapped "not listed" line) | at a merchant: press a row: the item moves under Kept and its lock glow shows; press it there: back under To sell; **Sell** on a row sells that one; with an item tagged V that another player mailed you in the bags the line "Tagged V, not listed: <name> (another player mailed it to you)" shows under the list, not cut, nothing overlapping, and `/mw report` has a "not listed:" line for each such item (a soulbound one is listed since 2026-12-10, under Soulbound: the row above). At the bank: the same with **Bank**, and Here \| Alt still at the right edge. With a controller: the D-pad reaches each row and its button, and Cross on a row keeps it | open (2026-12-06) |
| Selling V items (`Vendor.lua`, the vendor dock since 2026-12-02): `MerchantFrame` (button parented to it, created at login on UIParent; nil-checked; the dock anchored beside it, on its right, else its left, else at the screen's edge: `Widgets.Docker`, the bank dock's; since 2026-12-03 it follows the window at every refresh and on the next frame and 0.3 s after `MERCHANT_SHOW`, and waits for a window that isn't up at that event), `MERCHANT_SHOW` / `MERCHANT_CLOSED` (registered in `pcall`), `C_Container.UseContainerItem(bag, slot)` selling the stack while the merchant is open (`pcall`), `C_Timer.After` between stacks, `GetNumBuybackItems()` (in Forever's `Blizzard_UIPanels_Game/Vanilla/MerchantFrame.lua`; pcall'd, none counts as an empty Buyback tab) for Vendor all's question. Read in Forever's source 2026-12-03 (`Blizzard_UIPanels_Game/Shared/PlayerInteractionFrameManager.lua`, `Mainline/MerchantFrame.lua`, `Blizzard_UIParentPanelManager/Mainline/UIPanelWindows.lua`): the game shows `MerchantFrame` with `ShowUIPanel` from `PLAYER_INTERACTION_MANAGER_FRAME_SHOW` (`MerchantFrame_MerchantShow`), not from `MERCHANT_SHOW`, in the left panel area; it is movable, and its `OnHide` closes the merchant. Assumed, not measured: which of the two events comes first (the dock handles both orders; a tester's v0.50.0 dock was not docked, 2026-12-03); `FrameControlsManager:GetActiveFrame()` returns `MerchantFrame` when it has the controller's focus (the Triangle key depends on it). Not handled: an addon that shows its own window in the merchant's place and keeps `MerchantFrame` shown out of sight (BetterBags Next's experimental vendor panel `BetterBagsNextVendor`, read in its source 2026-12-03; TradeSkillMaster's vendoring window, not read): the dock then opens in the middle of the screen, the button under `MerchantFrame` is out of sight and Triangle has no `MerchantFrame` focus; `/mw vendor` and the dock opening by itself still work. Baganator, Bagnon and ArkInventory don't touch `MerchantFrame` (no mention in their sources, 2026-12-03) | at a merchant with V-tagged items: the button sits under the window's bottom-right corner, clear of the Merchant / Buyback tabs, and counts the V stacks; the dock opens beside the merchant (not over it, not over its Buyback tab, never in the middle of the screen first) and moves with it when the merchant window is dragged; `/mw report`: the `vendor dock:` line says `MerchantFrame on screen` and `last placed right` (or `left`); Vendor all sells exactly the listed stacks, and with more than 12 (or a Buyback tab already holding some) asks once first, the run's line naming how many can't be bought back; Keep locks the row's item (it glows, and moves under Kept), Sell unlocks it; closing the merchant mid-run stops it; with a controller, Triangle on the merchant window opens the dock, the D-pad reaches each row, its Sell | Keep, Vendor all and Done, and jumping / targeting still work afterwards (no taint) | mouse path **seen in game** as the standalone GenieVendor addon (2026-11-11, same calls and anchor); the dock, its placement, Vendor all's question, `/mw vendor` and the controller key **not seen in game** (specs only) |
| The bank dock (`BankDock.lua`; read in Blizzard's Forever source 2026-11-29, `Blizzard_UIPanels_Game`: `BankFrame` with `Camelot/BankFrame.lua`, no gamepad variant; `Mainline/ContainerFrame.lua` right-click: `C_Container.UseContainerItem(bag, slot, nil, BankFrame:GetActiveBankType(), false)`; `BankDocumentation.lua`: `C_Bank.CanUseBank`, `FetchPurchasedBankTabIDs`, `IsItemAllowedInBankType`, events `BANKFRAME_OPENED` / `BANKFRAME_CLOSED`; `Enum.BankType.Character` = 0; this client's bank has no Deposit All of its own). Assumed, not measured: that the call deposits when an addon makes it from a press and from a timer (it attaches at the mailbox and sells at a merchant that way); that `BANKFRAME_OPENED` / `BANKFRAME_CLOSED` fire here (only `EquipmentManager` registers them in the source; without them the dock never deposits, by design); that `C_Container.GetContainerNumFreeSlots` answers for the bank's tab IDs; that `BankFrame` exists at login (the button is parented to it then); that a window 48 px right of the bank clears its page tabs and the bags; that `FrameControlsManager:GetActiveFrame()` returns `BankFrame` when it has the controller's focus (Triangle depends on it) | at your bank with a BH-tagged item in the bags: the dock opens beside the bank, clear of its tabs and of the bags; the button sits under the bank's bottom-left corner and counts the stacks; Deposit all moves exactly the listed stacks and the line says "Banked N stacks."; closing the bank mid-run stops it and nothing is eaten, equipped or used; with a full bank it says so; flipping a row to Alt moves it under "Going to your bank alt" and the mailbox then lists it for the bank alt; with a controller, Triangle on the bank opens the dock, the D-pad reaches each row, its Here and Alt, Deposit all and Done, and jumping / targeting still work after. Then `/mw report`: the `bank dock:` lines | **not seen in game** (specs only) |
| The mail window's **Bags** button (`MailSend.lua`, 2026-11-30; read in Blizzard's Forever source, `Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua`: the global `ToggleAllBags()` opens every bag, or closes them when all are open; `Blizzard_MailFrame/MailFrame.lua` itself calls `OpenAllBags(MailFrame)` when the mailbox opens). Called under `pcall` on a press, with mouse and keyboard only: with the controller UI on, `ToggleAllBags` shows the combined bag, whose `OnShow` and search box run `SmartNavigation:RefreshButtonGroups`, so the button isn't shown there and never calls it. Not verified: that bags opened this way by an addon never block using an item from the game's own bag frames (bag addons draw their own). Also new that day and not seen in game: the mail window at 640 wide, the row switches sized to their labels (`Widgets.Grow`, `GetUnboundedStringWidth`), the bank dock at 580 wide and on the bank window's left when its right has no room | at the mailbox with mouse and keyboard: **Bags** on the button row opens the bags, a second press closes them, and items in the bags still use, equip and split as before, in and out of combat; no label in the window or the bank dock ends in "..." (Me, Guild, Here, Alt, "You owe <name> <money>"); with a controller: no Bags button; `/mw feature bagsButton off` + `/reload` removes it | **not seen in game** (specs only) |
| The bank dock beside a bag addon's bank window (`BankDock.Host`, `BagAddons.BankView`, 2026-11-29; read in each addon's source: Baganator 870 as installed, `ViewManagement/Initialize.lua` `HideDefaultBank` (`BankFrame:Hide()`, then under a hidden parent) and `SetupBankView` (`Baganator_SingleViewBankViewFrame<skin>` / `Baganator_CategoryViewBankViewFrame<skin>`, both names in `UISpecialFrames`; its `OnHide` closes the bank); Bagnon 12.1.14 with BagBrother (`core/features/uiOverrides.lua`: `BankFrame` under a hidden parent, still shown; `Bagnon.Frames:Get("bank")`, a frame once built); BetterBags (`core/init.lua`: `BankFrame` under `BetterBagsSneakyFrame`; `addon.Bags.Bank.frame`); ArkInventory from its author's test repository only (a 3.12.16 alpha: `BankFrame` under `ARKINV_Hidden`; `ARKINV_Frame3`), **not** its Forever release). Assumed, not measured: that `C_Bank.CanUseBank` says yes and the deposit call banks while `BankFrame` is hidden (Baganator's own right-click relies on the game for it); that each addon's window is up within 0.3 s of `BANKFRAME_OPENED` (the dock looks again on the next frame, then, and at every bag update); that a button anchored under those windows, and a dock 48 px to their right, clear their own tabs and buttons; with a controller Triangle is left to the addon (Baganator binds it on its item buttons) | with each of the four: open the bank with a BH item in the bags: the dock sits beside the addon's bank window, the button under its bottom-left corner; Deposit all banks the listed stacks; close the addon's bank window mid-run and it stops; open the addon's bank away from a banker (Baganator, Bagnon, ArkInventory can): no button, and Deposit says "Open the bank to deposit". Then `/mw report`: `bank dock: ... window <whose>` | **not seen in game** (specs only) |
| Folding windows (`Widgets.Fold`, 2026-12-03; no new Blizzard call: `Hide` / `Show` / `SetParent` / `SetFrameStrata` on our own frames, a `UIPanelCloseButton` and a `BackdropTemplate` frame made at login, our own `PADRSTICK` override binding). The folded window is hidden and a bar of ours stands in its place, anchored to it. Assumed, not measured: that a hidden window keeps its place, so the bar and a docked window's anchor stay where the window was; that the mail window's bar, a child of `SendMailFrame` like the window, is no more a controller target than the window's own buttons are; that R3 (`PADRSTICK`) can be taken with our override binding while one of our windows is open, as it is in the bags; that the title, the **-** and **Setup** don't overlap in a title bar with a wider font | by mouse: the **-** left of each window's X folds it to a bar where its title was, with its line ("Mailworthy · 20 items · 4 mails · to <name>", "Mailworthy: vendor · 3 stacks · 3s 63c", "Mailworthy: bank · 5 stacks to bank here"); **+** opens it on the same page; the bar's X and Escape close it; a window opened beside a folded one stays beside it. Fold the vendor dock, walk away, open another merchant: the bar comes up docked beside the merchant window, and the button under the merchant opens the dock; the same at the bank and at the mailbox (Send Mail tab). During a Send, Vendor all or Deposit all the **-** is greyed out. With a controller: the legend says "R3 fold"; R3 folds the window the highlight is in, the D-pad then moves the game's own UI again, Triangle at the mailbox / bank / merchant opens it; the highlight still starts top-left and Up from the mail window's top row still lands on Send; with Baganator's bank window the bank dock's **-** is greyed out and R3 doesn't fold it (Triangle is Baganator's there); jumping and targeting still work afterwards (no taint). `/mw report`: the `window fold:` line. `/mw feature windowFold off` + `/reload`: no **-** anywhere | **not seen in game** (specs only) |
| Professions' materials on the bank alt (settings' Mats button, third state; no new API) | on a character with a crafting profession and a bank alt: click the button to "on my bank alt": its materials' tag is BA, the mail window lists them under Mailing with the BA chip and "bank: your <profession> needs it", Send mails them; BA off in Send by tag keeps them; back to "on" and they stay again | **not seen in game** (specs only) |
| Window and controller (QoL pass B, 2026-11-09): two-way pagers ("<" beside "2/5  >") in the mail window, the ledger and the friends window, placed by anchor to the page button; D-pad Up from the top row to Send, Down from the bottom row to the top (`Nav.SetWrap`); Choose bank alt... on the To line | with a controller at the mailbox: one Up press from the first button lands on Send, Down returns; a list longer than a page shows "<" left of "1/2  >" without overlapping the heading, and both turn the page; with no bank alt, Choose bank alt... opens the picker and picking one fills the list; changing "at least" in Settings moves items between Mailing and Staying while Settings is open | open (2026-11-09) |
| Send path (QoL pass, 2026-11-09): `GetMoney()` and `GetSendMailPrice()` (both in Forever's `MailFrame.lua`, its own Send check), the `PLAYER_MONEY` event (standard, not found in Forever's source; registered in `pcall`, without it the postage note updates at the next redraw), `PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)` (the kit `MailFrame.lua` plays; `pcall`) | at a mailbox: Send, then Stop mid-run: the mail on its way arrives, the rest stays, the note says "Stopped after 1 of N"; a full send ends with "Sent N mails to ...: +gain" in the window and one chat line, and one click sound; with less money than the postage Send reads "Postage: ..." greyed out, and looting or selling a little brings it back | open (2026-11-09) |
| Trip line (2026-11-09): `C_Container.GetContainerNumFreeSlots(bag)` -> `numFreeSlots, bagFamily` (in Forever's `ContainerDocumentation.lua`; pcall'd, one bag without an answer = nothing scanned or said) summed over bags 0..`NUM_BAG_SLOTS` where `bagFamily` is 0, on `BAG_UPDATE_DELAYED` (and `PLAYER_REGEN_ENABLED`). Assumed, not measured: general bags report family 0 and a profession bag a non-zero one; a bag change always follows the loot that fills the bags; the scan at login has item data ready (a scan is repeated only when the bags, settings or bindings change, not when prices or item data arrive later) | away from a mailbox, fill the bags to 4 free slots (the backpack button's number) with something Mailworthy would mail: one chat line "N bag slots left. M items are worth mailing: +X more than vendoring.", the same N as the backpack button; hover the minimap button: "Worth mailing now: ..."; no second chat line until `/reload`; `/mw report` log lines `trip` show each scan. Off: `/mw feature tripNudge off` | open (2026-11-09) |
| Locked items window (QoL pass D, 2026-11-09; `LocksUI.lua`): no new API (`C_Container.GetContainerNumSlots` / `GetContainerItemInfo` for the "xN in your bags" counts, as the bag scan uses; `BAG_UPDATE_DELAYED` redraws it; `FontString:SetWordWrap(false)` on the rows, nil-checked and pcall'd) | `/mw locks` and Settings > More > "Locked items (N)...": the window opens (beside Settings from there), a saved item link draws as the item's coloured name in the row and a long name stays on one line, clear of Unlock; the count follows the bags; Unlock removes the lock (the blue glow goes, the mail list redraws) for an item in the bags and for one that isn't; the row stays as "unlocked" with Lock until the window closes; D-pad reaches every Unlock, the pager and Done, Cross presses, Circle closes; the Settings button's count follows | **not seen in game** (specs only) |
| Row tooltips from the controller (2026-11-09): the D-pad highlight on an item row of the Mailworthy window calls `GameTooltip:SetOwner` / `SetBagItem` / `AddLine` / `Show` from addon code (as the mouse path always has), `Hide` when it moves off; `NumLines` and `SetHyperlink(link)` (pcall'd) when the row's item already left its bag slot mid-send | with a controller at the mailbox: D-pad onto a Mailing row shows the item tooltip beside the window, ending "Press to lock: ..."; it goes when the highlight reaches Send; jumping, targeting and item use still work after closing the mailbox; `/mw report` "N row tooltip(s) shown" above 0. Off: `/mw feature tooltipLines off` | open (2026-11-09) |
| Conjured items (2026-11-10; `Conjured.lua`): the item IDs are Classic's (checked against Wowhead Classic); for anything else, `C_TooltipInfo.GetItemByID` (in Forever's `TooltipInfoDocumentation.lua`; pcall'd) and a line whose text is `ITEM_CONJURED` (a global string, not in Forever's source mirror; nil-checked, the English "Conjured Item" otherwise). Assumed: Forever's healthstones, mana gems and conjured food keep Classic's item IDs, and its tooltip data carries the "Conjured Item" line as its own line | a warlock with a Healthstone (or a mage with conjured water) at the mailbox: the item is on neither list of the Mailworthy window; `/mw report` line "conjured items (never mailed): ITEM_CONJURED = "Conjured Item"; in your bags: [Minor Healthstone] (item ID)" ("no ITEM_CONJURED text" = the global string is missing; "(tooltip)" = found by its tooltip line); `C_Item.IsItemDataCachedByID` (Forever's `ItemDocumentation.lua`; pcall'd, without it every scan reads every tooltip) | open (2026-11-10) |
| Known recipes (2026-11-14; `Recipes.lua`): `C_TooltipInfo.GetItemByID` (in Forever's `TooltipInfoDocumentation.lua`; pcall'd) and a line whose text is `ITEM_SPELL_KNOWN` (a global string Forever's `Blizzard_TrainerUI.lua` uses; nil-checked, the English "Already known" otherwise; no line type of its own in `TooltipInfoSharedDocumentation.lua`). Assumed: the tooltip data of a learned recipe carries "Already known" as its own line, as the bag tooltip shows it | a cook whose Cooking binding (saved for all characters) names them, with a recipe they know in the bags: it is no longer kept "for this character" but listed for the bank alt (or a friend's Cooking binding); `/mw report` line "known recipes (regular rules, never a binding to this character): ITEM_SPELL_KNOWN = "Already known"; in your bags: [Recipe: ...]" ("no ITEM_SPELL_KNOWN text" = the global string is missing; "none" with a known recipe in the bags = the line wasn't found) | open (2026-11-14) |
| Ammo (2026-11-14; `Ammo.lua`): `GetInventoryItemID("player", INVSLOT_RANGED)` (in Forever's `EquipmentManager.lua`; `INVSLOT_RANGED = 18` in `Constants.lua`; pcall'd) and the weapon's class from `GetItemInfoInstant`. Assumed, not in the source mirror: Classic's subclass numbers, bows 2 / guns 3 / crossbows 18 (weapon, class 2) and arrows 2 / bullets 3 (projectile, class 6) | a hunter with a bow at the mailbox: the arrows are on the Staying list as "ammo for your ranged weapon", bullets (if any) are not; `/mw report` line "ammo (kept for the ranged weapon): ranged slot item N, class 2 subclass 2; keeping arrows" | open (2026-11-14) |
| `## Interface: 16001` | addon loads without "out of date" | confirmed for LedgerLink (build 1.60.1.70205) |
| Auctionator `API.v1` on Forever | S5 | **confirmed** (Auctionator 340; price, age, exactness, disenchant calls) |
| Real AH prices for bag items | `/mw scan` after an Auctionator scan | **seen** (v0.2.0 scan: Copper Ore 1s 74c, Fishing Pole 9s, all age 0); per unit still to confirm against the tooltip; Mailworthy assumes `GetAuctionPriceByItemLink` is per unit and `GetAuctionAgeByItemLink` is in days (Auctionator's convention; S5 saw age 0) |
| TradeSkillMaster as the price source (2026-11-08, a CurseForge request; TSM 4.15 announces Forever support): `TSM_API.ToItemString(link)` -> "i:ID" (else "i:ID" read from the link), `TSM_API.GetCustomPriceValue("DBMinBuyout" / "DBMarket", itemString)` -> copper or nil + message, `TSM_API.IsCustomPriceValid(source)` to tell "no data" from a source TSM doesn't have (read in TSM 4.x's `Core/API.lua`; every call `pcall`'d, a raise or an unknown source = a failed call). With Auctionator too, it prices an item Auctionator has no current price for, or one TSM's data is fresher for (`Prices.Fresher`, 2026-11-17). No exactness or history through the API, so with TSM alone there's no 3-day median, no glut check and no stale-prices nudge; its data's age comes from the row below | TSM only (Auctionator disabled), after TSM's desktop app has synced: `/mw report` "prices: TradeSkillMaster", `/mw scan` prices match TSM's tooltip "Min Buyout" (or "Market Value" when lower); with both: "prices: Auctionator + TSM (whichever is fresher per item)". Open: whether Forever's TSM has realm AuctionDB data at all without the desktop app (an empty AuctionDB = every non-white item stays) | open (2026-11-08) |
| TradeSkillMaster's other numbers in every auction verdict (`Prices.TSMSignals`, 2026-11-30; read in TSM 4.12's own code on a public mirror: `CustomPrice.RegisterSource` in `TradeSkillMaster.lua` for `DBMarket`, `DBHistorical`, `DBRegionSaleRate`, `DBRegionSoldPerDay` and Accounting's `SaleRate`; `LibTSM/Service/CustomPrice.lua` rounds a custom price to a whole number and returns nil at 0, so the rates are asked for as `DBRegionSaleRate*1000`; `Core/Service/AuctionDB/Core.lua` loads the region sale data only when TSM's desktop app supplied it). Not known: whether Forever's TSM (4.15) has region sale data at all, whether a `*1000` string is still valid and still rounded there, and what `SaleRate` returns for an account that never posted through TSM. Every call is under `pcall`; a source TSM calls invalid is not asked again that session; a raise leaves the item as without TSM | with TSM and its desktop app data: `/mw scan` shows a "TSM: market value ..., N% of postings sell in the region ..." part on auction items, and "deposit ... counted ... (by TSM's sale rate)"; `/mw report` has "TSM numbers (on): answered for DBMarket N, ..., DBRegionSaleRate*1000 N ...": **0 for DBRegionSaleRate after a scan means Forever has no region sale data** (then only the market value is used); an item whose last Auctionator scan is far above TSM's market value is valued at TSM's; `/mw feature tsmSignals off` + `/reload` puts every verdict back | **not seen in game** (specs only) |
| TSM's data age (2026-11-17, a user with Auctionator for its Selling tab only, never scanned, and TSM): `TSM_API` has no scan time, so `Prices.WatchTSMData` post-hooks the global `TSM_APPHELPER_LOAD_DATA(tag, realmOrRegion, data)` when Mailworthy loads and keeps the `downloadTime` of each `"AUCTIONDB_NON_COMMODITY_DATA"` block for this realm ("Realm" or "Realm-Faction"). Read in TSM 4.14's `LibTSMApp/Source/Service/AppHelper.lua` and `Core/Service/AuctionDB/Core.lua` (its `realmUpdateTime`) and the desktop app's AppData.lua format (`select(2, ...).LoadData(tag, realm, [[return {downloadTime=...}]])`); not seen: how TradeSkillMaster_AppHelper's own `LoadData` reaches that global, and whether AppHelper loads after Mailworthy (alphabetically it should: it needs TradeSkillMaster, not us). Without it the age is unknown and TSM prices only what Auctionator has no current price for | TSM with its desktop app synced: `/mw report` "TSM: TSM realm data N days old" (N matching TSM's own "AuctionDB last updated"); "TSM data age unknown (...)" says why not. With Auctionator too, `/mw scan` on an item Auctionator never scanned: "AH ... (TSM; Auctionator: no price)". Switch: `/mw feature tsmAge off` | open (2026-11-17) |
| Auctionator's history: `Auctionator.Database:GetPriceHistory(key)` rows `{ rawDay, minSeen, maxSeen, available }` and `Auctionator.Utilities.BasicDBKeyFromLink(link)` (not its stable API; guarded, nil = last scan's price only) | `/mw scan` workings show "(3-day median; last scan ...)" or "(last scan; 3-day median ...)" and "market: N listed" | open |
| `GetServerTime()` as the launch-day anchor (`Valuation.LAUNCH_EPOCH` = Nov 4, 2026 15:00 PST) | `/mw report` "server: launch day N" | open |
| Trade-goods subclass numbers on Forever (`GetItemInfoInstant`: 7 metal, 9 herb, 10 elemental, 12 enchanting) | a Strange Dust / Bruiseweed stack shows **B** before Dec 9 | open |
| Controller in the settings window away from the mailbox (our own D-pad / Cross / Circle bindings with no Blizzard window focused) | v0.4.0 report | **works**, no blocked actions |
| Tooltip lines through `TooltipDataProcessor.AddTooltipPostCall` (item tooltips, bags and controller) | Phase 4c check | open |
| Disenchantry installed | `C_AddOns.IsAddOnLoaded("Disenchantry")` (in Forever's API docs), else `DisenchantryDB` exists | open (its CurseForge project, 1704637, is back since 2026-10-22; it has no API, so Mailworthy recomputes its "Expected disenchant value") |
| Disenchant tables (`Disenchant.lua`, ported from Disenchantry 1.1.5): a green item's `/mw scan` line "disenchant Xs each (Disenchantry)" equals Disenchantry's tooltip "Expected disenchant value"; materials priced by `Auctionator.API.v1.GetAuctionPriceByItemID` (else the `item:ID` link form); item level from `GetItemInfo`'s 4th return | a green weapon and a green armor piece with both addons installed | open (2026-10-26) |
| Profession materials: `GetProfessionInfo` 7th return is the skill line ID (Tailoring 197, Enchanting 333, ...; gathering for "Sell what I gather": Mining 186, Herbalism 182, Skinning 393, Fishing 356) and trade goods use the modern subclass numbering (cloth 5, leather 6, metal & stone 7, meat 8, herb 9, enchanting 12) | a tailor's cloth or an enchanter's dust in `/mw scan`: "KEEP ... your Tailoring needs it"; the settings window names the profession with its materials | open (2026-10-22; the subclass numbers match the decision rule's, seen for ore / herbs / enchanting materials) |
| Siz DisenchantValue: `DisenchantValueAPI.GetValue(link)` returns copper per item for a green or blue weapon / armor piece (its documented API for addons) | a green item in the bags with Siz DisenchantValue and Auctionator installed: `/mw scan` shows "disenchant Xc each" and a DE verdict matching the item's tooltip | open (2026-10-22; the addon folder name `DisenchantValue` in `## OptionalDeps` is a guess from its zip name and only affects load order) |
| Adding "Lock slot" to the bag item menu (Triangle) | alpha1 + alpha2 | **taints controller input even unclicked**: removed; Alt+click, L3 and the Mailworthy window's rows instead |
| Our own Triangle binding at the mailbox | alpha3/alpha4 self-test | **works**, no blocked actions |
| D-pad to buttons under SendMailFrame (smart navigation) | alpha3/alpha4 self-test | **no**; Mailworthy's own D-pad / Cross / Circle bindings instead, **work** (alpha5) |
| L3 lock in the bags, item locks that follow the item, blue glow | alpha5 self-test | **work** |
| Attach / send / chain mails from addon code | alpha2 self-test | **works**, including from a timer (no button press) |
| `SendMail` to a two-part "First Surname" name | alpha2 send test | **works** |
| Several mails in a row from one press | alpha2 send test | **works** (mail 2 sent after `MAIL_SEND_SUCCESS`, no press) |
| Writing into Forever's controller UI (footer bindings, FrameControlsManager) | alpha1 self-test | **never do it**: tainted gamepad input game-wide (2026-10-13) |
| Postage / AH deposit | alpha1 self-test, LedgerLink S8; a player on CurseForge (2026-11-07) | **30c per item**; deposit floor(vendor x 5%) x 1 / 4 / 12 (2h / 8h / 24h), **at least 1c** per listing on live Forever since the maintenance of 2026-11-17 (Blizzard's hotfix notes of 2026-11-10, read on news sites: "Adjusted the minimum deposit amount to 1 copper (was 1 silver)"; it was 1s from the beta until then, and Mailworthy counted 1s until 2026-12-09). Counted per bag stack. **Not measured in game since**: at the auction house, a cheap stack's 24h deposit should read floor(vendor value x 5%) x 12 (20 Linen Bandage: 1s 20c; 10 of an item a vendor buys for 4c: 24c), not 1s |
| AH cut | an AH sale mail (`GetInboxInvoiceInfo`) | open (5% assumed) |
| Tags and lock glow in Baganator (846, read 2026-11-08): `Baganator.API.RegisterCornerWidget` (onInit(itemButton), onUpdate(widget, details) with `details.itemID`; true holds the corner), `Baganator.CallbackRegistry:RegisterCallback("ViewComplete", fn, owner)`, `IsCornerWidgetActive(id)`, `RequestItemButtonsRefresh`, the tag anchored on our widget (Baganator places it in the chosen corner), the legend under the frame named `Baganator_*BackpackViewFrame*` found from a live button's parents (not `RegisterRegion`: Baganator calls `SetFrameLevel` on those); live buttons inherit ContainerFrameItemButtonTemplate (`GetBagID`), cached ones don't | Baganator on: AH / V / DE tags on the bag icons (top left; move "Mailworthy tags and lock glow" to another corner in its Icons settings and the tag follows), the legend under the backpack, a locked item glows with the Mailworthy window open; empty a slot, sort, switch single / category view: no tag left behind; another character's bags: no tags. `/mw report` "bag addon: Baganator v846 ..., hooked, N button(s) seen, 0 error(s), legend shown" | open (2026-11-08; the glow alone was installed on v843 on the game PC) |
| Tags and lock glow in Bagnon (12.1.x, BagBrother engine, read 2026-11-08): `hooksecurefunc(Bagnon.ContainerItem, "Update", ...)` at Mailworthy's ADDON_LOADED (BagBrother's `Item:Bind` copies class methods into each button when built, at PLAYER_ENTERING_WORLD), `IsCached` / `GetBag` / `GetID`, the button's `info.itemID` (read only), `Bagnon.Frames:Get("inventory")` for the legend | Bagnon on: tags on the inventory, the legend under it, the glow with the window open; sort and move items: tags follow; the offline character view: no tags. `/mw report` "bag addon: Bagnon ..., hooked". If the log says "Bagnon built its buttons before Mailworthy loaded", the hook came too late | open (2026-11-08) |
| Tags and lock glow in ArkInventory (its `Core/ArkInventoryAPI.lua`, author's repo, Sept 2026): `hooksecurefunc(ArkInventory.API, "ItemFrameUpdated", fn(frame, loc, bag, slot))`, `API.LocationIsOffline(loc)`, `API.getBlizzardBagIdFromWindowId(loc, bag)` (bag and bank locations only: it prints a warning for others), `API.ItemFrameItemTableGet(frame).h` (link), `Const.Location.Bag` / `Bank`, the window `ARKINV_Frame1` for the legend | ArkInventory on: tags on the bag window, the legend under it, the glow; another character's bags: no tags; no ArkInventory warnings in chat. `/mw report` "bag addon: ArkInventory ..., hooked" | open (2026-11-08) |
| Tags and lock glow in ControllerForever's bags (4.2.8, its source read 2026-12-28; no interface for other addons, so an update of it can break this): post-hooks on `ControllerForever.Kit.refresh` and on the `draw` of its grids' class (found from a grid's metatable); `Kit.live[Inv.ID]` (`open`, `frame`, `grid`, `fullGrid`, `simpleGrid`, `bankGrids`), a grid's `buttons`, a button's `tile.item` (`bag`, `slot`, `itemID`) read only | ControllerForever on with CF Bags: AH / BA / BH / DE / V in the top left corner of its item squares, in Full Window and in Simple, the legend under the window; the D-pad moves without a stutter; sell or move an item: no tag left on the wrong square; open it in a fight: no "blocked" message; at the bank the bags side is tagged, the bank side isn't; `/mw report` "bag addon: ControllerForever ..., hooked" with buttons seen | **not seen in game** (2026-12-28, specs only) |
| Tags and lock glow in BetterBags (its Forever build `BetterBags_Camelot.toc`, Interface 16001; source read 2026-11-08): `LibStub("AceAddon-3.0"):GetAddon("BetterBags")`, `:GetModule("Events"):RegisterMessage("item/Updated" / "item/Clearing", fn(ctx, item, decoration))` as its own Masque integration uses them; the item's `currentData` (`bagid`, `slotid`, `itemInfo.itemID`, `isItemEmpty`), `isFreeSlot`, `kind` (2 = guild bank) read only; the decoration (ContainerFrameItemButtonTemplate) drawn on; `addon.Bags.Backpack.frame` for the legend | BetterBags on: tags on its bag icons, the legend under the backpack, the glow with the window open; sort, move and sell items: no tag left on a free-slot button; `/mw report` "bag addon: BetterBags ..., hooked" | open (2026-11-08) |
| Disenchant prices for green items | Auctionator with a green item in bags | open |
| Tags follow Auctionator's Selling tab (`Prices.WatchWrites`, 2026-11-16): `hooksecurefunc` on `Auctionator.Database.SetPrice` (or `Auctionator.DatabaseMixin.SetPrice` when Mailworthy's PLAYER_LOGIN runs before Auctionator builds its database with `CreateAndInitFromMixin`); not Auctionator's public API, every step guarded. `RegisterForDBUpdate` fires only after a scan, and selecting an item in the Selling tab saves its price quietly (`ProcessItemResults` / `ProcessCommodityResults`) | Auctionator's source: `Source/Database/Mixin.lua`, `Source/Variables/Main.lua`, `Source_ModernAH/Tabs/Selling/Mixins/SaleItem.lua` | open (2026-11-16): on the bank alt, select a green in the Selling tab whose auction price moved since the last scan: its tag and Mailworthy's tooltip line follow the price in Auctionator's tooltip; `/mw report` "price watch: Auctionator.Database.SetPrice hooked; N Auctionator price write(s)". Switch: `/mw feature priceWatch off` |
| Tags on Auctionator's Selling tab (`AuctionatorTags.lua`): `hooksecurefunc` on `AuctionatorGroupsViewItemMixin.SetItemInfo`, the item info's `itemLink` / `itemCount` / `locations` (ItemLocation `GetBagAndSlot`) or `location` (the posting panel's icon); the buttons built from the mixin after login (on first AH open) and pooled (`CreateFramePool`, `SetItemInfo` again on every refresh) | Auctionator 340 source (the version measured on Forever): `Source/Groups/View.lua`, `ViewItem.lua` / `.xml`, `Source/Tabs/Selling/Mixins/BagItemSelected.lua` | open (2026-11-08): on the bank alt, the Selling tab's icons show the bags' tags, after scrolling and after selling or moving a stack; `/mw report` "auctionator tags: hooked; N Auctionator button(s) seen, M tagged now" |
| The gear note (`Paybacks.MyGear`, 2026-11-22): `GetInventoryItemID("player", slot)` for the main hand (16), the ranged slot (18) and the gear slots (nil when empty), the bag slots' inventory IDs from `C_Container.ContainerIDToInventoryID` (Forever's ContainerDocumentation; 19 + bag without it) for a quiver; Blacksmithing's stones, Engineering's scopes and Alchemy's potions by Classic's item IDs; armor types by class and level (plate and mail from 40, as Classic) | mail a friend who runs Mailworthy: their mailbox's ideas name a piece for a slot you have empty, of your armor type, and a stone for your weapon | open (2026-11-22) |
| Payback ideas (`Paybacks.lua`, 2026-11-22): a crafted bag's slot count read from its tooltip's `CONTAINER_SLOTS` line ("%d Slot %s", as Blizzard's auction house reads containers) through `C_TooltipInfo.GetItemByID`; recipes' reagent counts from `C_TradeSkillUI.GetRecipeSchematic`'s `reagentSlotSchematics[].quantityRequired` (read so by Forever's `ProfessionsUtil.lua`) and how many one craft makes from its `quantityMax` (`CraftingRecipeSchematic`, Forever's generated API docs); on a client without `C_TradeSkillUI`, Classic's `GetTradeSkillReagentInfo` / `GetCraftReagentInfo` third return and `GetTradeSkillNumMade` (not in Forever's source); `GetItemInfo`'s required level, class and subclass for a recipe's output (only once the client has the item) | open your profession window with a player you owe who runs Mailworthy and mailed you after this version: the chat line "Payback idea for <name>: ..." and the mailbox's ideas name a bag with more slots than theirs; `/mw report` | open (2026-11-22) |
| Mail ledger (`Ledger.lua`): `hooksecurefunc` post-hooks on `SendMail`, `TakeInboxItem`, `TakeInboxMoney` and `AutoLootMailItem` (Blizzard's Open All and shift-click call them; read in Forever's `MailFrame.lua`); the Send Mail tab read with `GetSendMailItem` / `GetSendMailItemLink` / `GetSendMailMoney` / `GetSendMailCOD` at `MAIL_SEND_INFO_UPDATE` / `SEND_MAIL_MONEY_CHANGED` / `SEND_MAIL_COD_CHANGED` and in the hook (not in Forever's generated API docs: legacy globals, guarded); `GetInboxHeaderInfo` returns 10 `wasReturned`, 12 `canReply`, 13 `isGM` (as `MailFrame.lua` reads them); `GetInboxItem` / `GetInboxItemLink`; `MAIL_SUCCESS(itemID)` confirms a take and `MAIL_FAILED(itemID)` refuses one (MailInfoDocumentation; unanswered takes count when the mailbox closes); value whispers `SendAddonMessage(prefix, text, "WHISPER", name)` | mail a friend by hand and take a mail from them: `/mw ledger` Export log shows both lines with item names and values, the chat line appears on taking it, `/mw report` "ledger: on, N log entries ... 0 take(s) unconfirmed"; with both on Mailworthy, the receiver's export says "sender's value" | open (2026-11-07) |
| SavedVariables survive `/reload` and relog | self-test marker, v0.4.0 settings | **work** (login, character switch, `/reload`) |
| One-press sending from the Mailworthy window (no money, no COD) | v0.4.0 | **works** (operator, 2026-10-14) |
| Reagent bag (bag 5, `NUM_TOTAL_EQUIPPED_BAG_SLOTS`) scanned, locked (Alt+click, L3) and mailed like bags 0-4 | a white item in the reagent bag: `/mw scan` lists it, Send mails it | open (CurseForge user report, 2026-10-21; source-backed: `Enum.BagIndex.ReagentBag` = 5 in `Blizzard_FrameXMLBase/Constants.lua`) |
| Guild members through `C_Club.GetGuildClubId` / `GetClubMembers` / `GetMemberInfo` (`name`, `presence`, `profession1ID` / `profession2ID` as skill line IDs, as Blizzard's Communities roster reads them on Forever; `GetGuildRosterInfo` fallback), party through `GetNumGroupMembers` / `GetUnitName(unit, true)` / `UnitIsConnected`, the roster asked for with `C_GuildInfo.GuildRoster()` | `/mw friends` lists guild and party members with "online" and their professions; a two-part name without a realm suffix lands in the binding and the mail arrives | open (2026-10-26) |
| Addon messages between Mailworthys: `C_ChatInfo.RegisterAddonMessagePrefix("Mailworthy")`, `SendAddonMessage(prefix, text, "GUILD" / "PARTY" / "RAID")`, `CHAT_MSG_ADDON` (sender possibly "Name-Realm") | two guild members with Mailworthy: `/mw report` shows "mailworthy peer: <name> (<professions>; other characters: ...)" on each, `/mw friends` marks them "Mailworthy", and a binding for a profession only an alt of theirs has says "delivered to their ... character" | open (2026-10-26) |
| Button labels that fit: `Button:GetFontString()`, `FontString:GetUnboundedStringWidth()` (`GetStringWidth` as the fallback), `Set{Normal,Highlight,Disabled}FontObject(GameFont*Small)`, `FontString:SetWidth(0 / n)` (all in Forever's source; each call in `pcall`) | the settings' long toggles ("Keep my professions' materials: on (...)") and the friends window's profession list sit inside their borders, in the small font when needed; a label too long even then ends in "..." at the border | open (2026-11-07) |
| Guild template: `GetGuildInfo("player")` (guild name, rank name, 0-based rank index, as Blizzard's TabardFrame reads it), `C_Club.GetMemberInfo` `guildRankOrder` (1-based, Communities `GuildRoster.lua`; `GetGuildRosterInfo` 3rd return as the fallback), `CHAT_MSG_ADDON`'s channel "GUILD" | the guild master's `/mw report` shows "guild: <name>, rank 0, can publish"; after Publish to guild, a member's shows "guild template: from <GM> ..., in use: not chosen yet" and a chat line; Use guild rules makes the rules appear in the Mailworthy window | open (2026-11-07) |
| Skill ranks: `GetProfessionInfo` 3rd return for this character (First Aid and Cooking included), `C_Club.GetMemberInfo` `profession1Rank` / `profession2Rank` for guild members (in Forever's `ClubDocumentation.lua` and Communities roster sort) | `/mw report` "kept for First Aid 85; First Aid 85 is past Linen Cloth (mailed)"; a binding line says "skill N" with a guild member's rank, or a Mailworthy peer's "skills: ..." | open (2026-11-06) |
| Scan freshness: `Auctionator.API.v1.GetAuctionAgeByItemID(caller, itemID)` (read in Auctionator's source: days since seen, nil past 21 days; else the `item:ID` link form) over 12 everyday trade goods; the scan day sent as `F2\|<server day>` after each hello | a character that hasn't scanned for a week, in a guild with a Mailworthy user who just scanned: `/mw report` "price stamp: <name> scanned 0 day(s) ago", a **!** on the Mailworthy button and the chat line at the mailbox | open (2026-11-06) |
| Tier check: Forever's Professions window is the retail one, fed by `C_TradeSkillUI` (in Forever's source: `GetBaseProfessionInfo` / `GetChildProfessionInfo` `professionID` / `skillLevel`, `GetRecipeInfo` `learned` / `relativeDifficulty` 0 orange .. 3 grey, `GetRecipeSchematic` `reagentSlotSchematics[].reagents[].itemID` / `outputItemID`, `GetFilteredRecipeIDs`, `IsTradeSkillLinked` / `IsTradeSkillGuild` / `IsTradeSkillGuildMember` / `IsNPCCrafting`; events `TRADE_SKILL_SHOW`, `TRADE_SKILL_LIST_UPDATE`, `TRADE_SKILL_DATA_SOURCE_CHANGED`). Not in Forever's Lua, tried first: `GetAllRecipeIDs` (retail has it; else the filtered list, so a search or "skill-up only" filter hides recipes). The Classic globals (`GetTradeSkillInfo`, `GetCraftInfo`, `CRAFT_SHOW`, ...) aren't in Forever's source; they are a fallback only. The skill line comes from `GetProfessionInfo` (matched by ID, else by name) | open each crafting profession: `/mw report` "tier check: <name> <profession> <rank> read ... (N learned recipes, C_TradeSkillUI)", N close to the window's learned recipe count; then any "still used" lines, checked against the window's colours | open (2026-11-06) |
| Items an active quest needs: `C_QuestLog.GetNumQuestLogEntries` / `GetInfo` (`title`, `questID`, `isHeader`) / `GetQuestObjectives` (`text`, `type` "item") from Forever's `QuestLogDocumentation.lua`; the Vanilla quest log's `GetNumQuestLogEntries` / `GetQuestLogTitle` / `GetNumQuestLeaderBoards` / `GetQuestLogLeaderBoard` as the fallback; the objective text as "Name: 3/5" (or "3/5 Name"), matched to the bag item's name; event `QUEST_LOG_UPDATE`. A quest under a collapsed header may not be counted | with Redridge Goulash in the log, Crisp Spider Meat: Staying "Redridge Goulash needs it", `/mw scan` "KEEP [Crisp Spider Meat] ...: a quest needs it (Redridge Goulash)", no V tag; turn the quest in and it's valued again | open (operator, 2026-11-08) |
| Realm name (2026-11-20; `Characters.Realm`): another addon's author reported `GetRealmName()` returning `""` since client build 71037. **Seen here the same evening** on build 71037 (LedgerLink's export: `"realmName":""`; Mailworthy v0.44.0 logged `recorded Rok Nstone (, Alliance)`); build 70959 that afternoon gave the full name. A blank or non-string name is never taken as a realm; the realm then comes from this character's last login, the server ID in `UnitGUID("player")` (`Player-<serverID>-<8 hex>`, pcall and pattern-checked) or the account's recorded characters (who then vouch for their server ID's realm, so a new character finds it too), else a placeholder realm of its own. Seen: two characters of one realm with the same server ID (6935). **Assumed, unchecked, accepted by the operator (2026-11-20):** a server ID belongs to one realm only (an ID the game names two realms for, or the characters vouch two realms for, is dropped); if two realms share one, a new character on the second is taken to be on the first. One sign against: the client's folder for this realm is `91`, the GUID says 6935 | `/mw report` line `realm: the game says "<name>"; server ID <n>`; on a client where the name is blank: `realm: the game gives no realm name (""): using <name>, from this character's last login; server ID <n>`, and the bank alt line still names the bank alt. **To check the premise:** the same line on a character of another realm must show another server ID | blank name confirmed on build 71037 (2026-11-20); the fallback itself not yet seen in game |
| Healing potions and Mana potions bindings (2026-12-03, one per kind since 2026-12-04; `Potions.lua`): healing and mana potions are told by Classic's 12 item IDs (each checked against Wowhead Classic's tooltip data, not against Forever's items), so a potion Forever adds under a new ID isn't taken; the Mail routing step's eleven rows, the two bindings' rows and the split of a saved Potions binding at login have only been through the specs | Mail routing > Add a binding > a player with mana: the rows "Healing potions" and "Mana potions" under their class row, the last profession row not cut off at the window's bottom; a warrior or a rogue: no "Mana potions" row; bind Healing potions to one player and Mana potions to another, then at the mailbox a Healing Potion shows "to <the first>", a Greater Mana Potion "to <the second>" and both arrive, a locked one stays; with a Potions binding made in 0.51 / 0.52: after login the list shows "Healing potions to ..." and "Mana potions to ..." where it was; `/mw report` "binding: Healing potions to ..." | open (2026-12-04) |
| Keep my best bandage and potions (2026-12-06; `BestKeep.lua`): a bandage is one of Classic's 10 item IDs with the First Aid skill using it needs, a potion one of the 12 of `Potions.lua` with its level (each checked against Wowhead's Forever and Classic tooltip data, not in game), so a bandage or potion Forever adds under a new ID is never the one kept, and the battleground bandages are left out; `GetProfessionInfo` gives First Aid's skill (line ID 129) and `UnitLevel("player")` the level (nil: nothing is kept); `PLAYER_LEVEL_UP` (its first argument the new level) and `SKILL_LINES_CHANGED` make the bag tags read the scan again (the second is registered under `pcall`: not seen on Forever); the Settings row, which grows with its label in a wide font and widens the window, has only been through the specs | a character with First Aid and two kinds of bandage: `/mw scan` shows the better one it can use as "KEEP ... the best bandage you can use (First Aid N)" with no bag tag, the lower one V (or AH); a potion above your level is not kept; with Healing potions bound to a friend, your best healing potion stays and its row's switch sends it; Settings > Mailing: "Keep my best bandage and potions: on" on a row of its own, not cut, nothing overlapping; on the bank alt it reads off; a potion you gain the level for loses its V tag at the level-up, without touching the bags | open (2026-12-06) |
| Guild rules for food and potions (2026-12-10; `Guild.lua`, `Routes.Member`, `Routes.GuildFits`). Not seen in game: the guild roster's `level` and `classID` fields (`C_Club.GetMemberInfo`; `GetGuildRosterInfo`'s 4th and 11th returns as the fallback), which the Add a binding list already shows but which now decide whether a food or a potion goes: that they are filled for offline members too, and how soon after login. The `C2` / `D2` addon messages (as `T2` / `Q2`: GUILD channel, one per rule). Judgement, not measured: "less than 20 levels past it" (food comes in steps of ten levels by MaxDPS's list; the operator picked the same number for potions). | a member's `/mw report` shows "guild food and potion rules: from <GM> ..." and, for each rule, "roster yes, level N, class X"; with the rules on, a food near the named player's level shows "to <name>" with Guild lit, a much weaker one doesn't; after the guild master publishes a change, a chat line names every rule | open (2026-12-10) |
| Send food to who eats it (2026-12-09; `Food.lua`). Read, not seen in game: a buffed food's "Use:" text ends "... you will become well fed and gain 8 Fishing Skill for 15 min." (Wowhead's Forever tooltip data, `nether.wowhead.com/forever/tooltip/item/<id>`, 18 foods in English and 13 in German, French, Spanish, Portuguese and Russian; the 12 kinds and their counts from MaxDPS's list of 118 buffed foods). Assumed: that `C_TooltipInfo.GetItemByID` hands an addon that same "Use:" line whole (as one line's `leftText`), in the client's language; that a consumable is item class 0; that `GetItemInfo`'s fifth return is the level eating it needs. The talents call, `C_SpecializationInfo.GetSpecializationInfo(index)` -> ..., name, ..., pointsSpent as its seventh return, is read in `Blizzard_DeprecatedSpecialization/Deprecated_Specialization_Vanilla.lua` (`GetTalentTabInfo` is that call); assumed: that the trees come in Classic's order (a warrior's third is Protection, a paladin's first Holy, a priest's third Shadow, a shaman's Elemental / Enhancement / Restoration, a druid's Balance / Feral / Restoration), and that `CHARACTER_POINTS_CHANGED` / `PLAYER_TALENT_UPDATE` fire on a point spent. Spanish (Mexico) wording, and any food Forever words differently, isn't recognised and follows the price rule | With a buffed food in the bags, `/mw report`: "food routing:" must say `talents call present`, list this character's trees with their points in the order the talent window shows them, "eats as" the right role, and name each food's kind ("Fishing food, level 15: to ..."). A food missing from that list wasn't recognised: send its tooltip text. On another client language, the same. `/mw feature food off` turns it off | unverified |
| The lock on locked items (2026-12-26; `Border.lua`): the atlas `bankslot-icon-lock` over the bag button's icon, with a shade under it (Blizzard's own overlay on a bank bag slot that isn't bought: Camelot/BankFrame.xml), else `Interface\LFGFrame\UI-LFG-ICON-LOCK`; on the game's bags, the bag addons', Auctionator's views and the Leather board | seen in game 2026-12-28 at the icon's full size ("the lock icon is good, but needs to be a bit smaller"). **Not seen yet** as it is now: 0.6 of the icon, in its bottom left corner; the item is easy to recognize, its count stays readable, a bag addon's own corner marks don't sit under it, nothing is left on a button that is reused |
| Hand down bags (2026-12-06; `HandDown.lua`). Read in Blizzard's Forever source the same day (`Blizzard_UIPanels_Game/Camelot/BankFrame.lua`, `BankDocumentation.lua`), not seen in game: the character bank's tabs after the first hold a player's bag each (`C_Bank.ShouldUsePlayerBagsInBank()`, `BankItemButtonBagTemplate`: "We skip the first bag as we start with the first bag purchased"); `C_Bank.FetchPurchasedBankTabData(Enum.BankType.Character)` lists the bought tabs with `.ID`, and `C_Container.GetContainerNumSlots(tab.ID)` is the size of the bag in it (the source sums it for the bank's pages). Assumed: that an empty bought bag slot answers 0; that `C_Container.GetContainerNumFreeSlots(bag)`'s second value (the bag family) is 0 for a plain bag and not 0 for a quiver or a profession bag, for a carried bag and for a bank tab; that those calls answer while the bank is open and that `BANKFRAME_OPENED` / `BANKFRAME_CLOSED` fire (the bank dock's row); that `BAG_CONTAINER_UPDATE`, `PLAYERBANKSLOTS_CHANGED` and `BANK_TABS_CHANGED` fire when a bag is put on or a slot bought (registered under `pcall`; a bag update or closing the bank reads again); that `C_Bank.FetchNumPurchasedBankTabs` gives the count of bought tabs (a tab list that is empty or shorter than it is taken as not arrived yet, and the bank as not seen); that a bag button's tooltip has that button as its owner with `GetBagID` / `GetID` (the tooltip then speaks for that slot; else for the item, as before); that a plain bag is item class 1, subclass 0, and its tooltip has the "N Slot Bag" line (`CONTAINER_SLOTS`; `Paybacks.Facts`); in another client language that the line is drawn from that language's own `CONTAINER_SLOTS` (read for all eleven in Ketho/BlizzardInterfaceResources, branch `forever`, 2026-12-09: German, French, Spanish, Portuguese and Russian put the number and the name by position, "%1$d Platz %2$s", and Russian has plural forms; only English seen in game. v0.54.0 used that text as a pattern as it stood: with a spare bag in the bags every scan failed there, so no bag tags and no preview; a line that can't be read now counts as a size not loaded, and the bag stays). A client without `ShouldUsePlayerBagsInBank` or `FetchPurchasedBankTabData` counts as a bank with no bag slots; one without `C_TooltipInfo.GetItemByID` switches the feature off. The account bank's bags are not compared. The Settings row has only been through the specs | with a spare bag bigger than one you carry: `/mw scan` shows "KEEP ... bigger than your N-slot bag", no bag tag; with one that isn't, before visiting the bank: "open your bank once so Mailworthy knows its bags"; after opening the bank: it is listed for your highest-level alt that has a smaller bag or an empty slot (log that alt in first), "to <name>" on its row and a "To:" line, and Send delivers it with the subject "Mailworthy: a bigger bag for you"; a second spare of that size isn't sent for the same slot, also after the alt opened a mailbox without taking the first; with two of one bag, one staying and one going, each bag's tooltip says its own; a bag in a bank bag slot smaller than the spare keeps it ("bigger than a N-slot bag in your bank"); a quiver in a bag slot is ignored; Settings > Mailing: "Hand down bags: on" on a row of its own, not cut. Then `/mw report`: the `hand down bags:` lines (your bags, your bank's bags, each alt's). On a client that isn't English, with a spare bag in the bags: the bag tags show, and `/mw scan` gives the bag's row as above, not "item data not loaded" | open (2026-12-06) |
| Lockboxes and Comprehension scrolls (2026-11-20; `ClassSkills.lua`): a lockbox is one of Classic's item IDs (Ornate Bronze to Eternium Lockbox, the four Junkboxes, the four Locked Chests; each checked against Wowhead Classic's tooltip, 2026-11-20: "Locked", "Requires Lockpicking (N)", no bind text; not checked against Forever), or an item whose `C_TooltipInfo.GetItemByID` tooltip has a line equal to `LOCKED` ("Locked") or matching `ITEM_MIN_SKILL` ("Requires %s (%d)") with "Lockpicking"; a Comprehension scroll is one whose tooltip has "Requires Comprehension (N)". Both global strings aren't in Forever's source mirror (nil-checked, English otherwise), and the skill names are compared in English only, so on another language's client lockboxes are found by the "Locked" line or their ID and Comprehension scrolls not at all (they then follow the class-only rule). Assumed: an item's by-ID tooltip carries the "Locked" line, the bag slot's tooltip (`C_TooltipInfo.GetBagItem`, in Forever's `TooltipInfoDocumentation.lua`) loses it once the box is picked, and the game mails a locked lockbox. If the slot's tooltip can't be read, no lockbox goes to a binding (`/mw report` then says "lock state unknown") | with a lockbox and a mage scroll in the bags: `/mw report` line "class skills (lockboxes, Comprehension scrolls): LOCKED = "Locked", ITEM_MIN_SKILL = "Requires %s (%d)"; in your bags: [Iron Lockbox] (Lockpicking, item ID), [Scroll: ...] (Comprehension, tooltip)"; a "Rogue items" binding shows the lockbox "to <rogue>" in the Mailworthy window and it arrives; on a rogue the lockbox is under Staying, "your Lockpicking needs it" | open (2026-11-20) |
| Class-only items: `C_TooltipInfo.GetItemByID(itemID).lines[i].leftText` (TooltipDataLineType.UsageRequirement, RaceClass; `args` with `field = "leftText"` as the fallback) starting with `ITEM_CLASSES_ALLOWED` ("Classes: %s"), class names through `LOCALIZED_CLASS_NAMES_MALE` / `_FEMALE`; a guild member's class from `C_Club.GetMemberInfo` `classID` | a "Mage items" binding to a mage friend: a mage-only scroll shows "to Bob" in the Mailworthy window and arrives; `/mw report` "binding: Mage items to ..." | open (operator, 2026-11-08) |
| Item tooltips setting and the ammo stutter fix (2026-11-14): Settings > In your bags > "Item tooltips: full / short / off" (`Config.Tooltips`); the bag tags skip a `BAG_UPDATE_DELAYED` that only changed an ammo stack's size (`Bags.Fingerprint`, item class 6 read with `GetItemInfoInstant`, as `Prices.ClassID` already does) | with Baganator (or any bags), shoot a target with a bow or gun: no stutter on each shot, and `/mw report` "bag tags: N bag update(s) this session, M redrew the tags": N grows with each shot, M doesn't; loot something: M grows and the tags follow. Settings > Item tooltips: short shows one "Mailworthy [AH: Auction]" line, off shows none, full as before; `/mw report` "item tooltips short" | **not seen in game** (specs only) |
| Lock glow only while the Mailworthy window is open (its `OnShow` / `OnHide`, `IsVisible` under the mail frame), "always" setting; a new lock flashes 3 s anywhere; a tooltip line on a glowing item (`TooltipDataProcessor.AddTooltipPostCall`, item type, `data.id`) | lock an item away from a mailbox: a 3 s glow on every stack, then nothing; open a mailbox: still nothing; open the Mailworthy window: glow, and hovering a glowing item shows "Locked in Mailworthy: ..."; close the window or the mailbox: gone | open (operator, 2026-11-07; before: any open mailbox, 2026-10-21) |
| Guild contributions shared in hellos: `G2\|<asOf>\|<i>/<n>\|<total>\|<since>\|<days back>:<units>;...` on `SendAddonMessage(prefix, text, "GUILD")` only, right after the hello and at `MAIL_CLOSED` after a counted mail; this character's own counts only | two guild members with Mailworthy, one mails a guild rule's materials and closes the mailbox: the other's `/mw report` "guild export: ..., 2 giver(s)" (theirs and the guildmate's) | open (2026-11-08) |
| Guild contributions' peer list at logout: the guild roster (`C_Club.GetClubMembers` / `GetMemberInfo`, `GetGuildRosterInfo` fallback) read every time the API is called, and on `GUILD_ROSTER_UPDATE` (at most every 10 seconds, with one more read after a burst); at `PLAYER_LOGOUT` the roster and `GetGuildInfo` may already be gone, so the last read of this session stands in for the name passed | log out with LedgerLink: its export carries `mailworthy.peers`; `/mw report` "guild contributions: this guild, N character(s), M unit(s) counted" after a guild rule's mail | open (2026-11-08) |
| The Mailworthy mark: the addon icon inline after a name (`\|TInterface\AddOns\Mailworthy\Textures\Icon:0\|t`, the same file as the minimap button; a texture escape in our own font strings, no frame) | `/mw friends` with a guild member who runs Mailworthy: the icon after their name, the footer "(icon) runs Mailworthy"; the bank alt's "To:" line at the mailbox | open (2026-11-08) |
| Controller names that follow the controller (`Gamepad.Name` / `Gamepad.Glyph`): `C_GamePad.GetDeviceMappedState(id).labelStyle` (the value Blizzard's `InputDeviceIconSetManager` picks its icon set by) "Letters" / "Generic" (Xbox) and "Reverse" (Switch): RB, LS, Y in chat for both, while the icons are the controller's own (a Switch's top button is drawn as X); the icons for `PADRSHOULDER` and `PADLSTICK` from `InputIconTextureSetUtility.GetNormalActiveInputIconButtonTexture` (in every set in Forever's `InputIconTexture.lua`) drawn in the Inbox hint and in the lock glow's tooltip line; what a Steam Deck reports (Mailworthy gives anything else the Xbox names) | with an Xbox or Switch controller, or on a Steam Deck: `/mw help` names RB / LS / Y, the Inbox hint under the mail window and a locked item's tooltip show that controller's buttons; `/mw report` gives the label style | open (only "Shapes", a PlayStation controller, has been seen in game: R1, L3, Triangle) |

## Picking up the work

Start with [docs/HANDOFF.md](docs/HANDOFF.md): state, decisions, pitfalls (taint!)
and what's left. Agent rules: [AGENTS.md](AGENTS.md).

## Release

CurseForge setup, assets and the first-release checklist: [docs/CURSEFORGE.md](docs/CURSEFORGE.md).
Icon and screenshot sources are in `media/`; `tools/build-icons.sh` rebuilds them.

## Development

```bash
eval "$(luarocks --lua-version=5.1 path)"
busted --lua=luajit
luacheck .
```

Rules for changes (and for coding agents) are in [AGENTS.md](AGENTS.md).
Releases: push a `v*` tag; the BigWigs packager builds `Mailworthy-<tag>.zip`.
