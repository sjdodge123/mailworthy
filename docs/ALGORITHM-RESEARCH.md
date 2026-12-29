# Decision algorithm research (2026-10-20)

**Status:** sections 4.1-4.5 are built (decision rule v2, PLAN "Decision rule"); the
beta build check is in section 1.

Goal (operator): **the most gold while leveling, with the player doing no math.**
Every factor below has to work with the defaults and no new setting the player must
understand. This doc covers two things: whether the current beta build needs an
addon update (no), and what should change in the mail / vendor / bank decision, ranked
by impact for Mailworthy.

## 1. Beta build check: no update needed

| Fact | Finding |
|---|---|
| Latest beta client | 1.60.1.**70450** (Oct 16); 70425 (Oct 15) carried the last real changes |
| Interface number | still **16001** (set in 70170 on Oct 1; the client version string has not moved off 1.60.1) |
| Beta ends | Oct 21 Pacific (stress test takes over, beta reopens after) |
| Launch | **Nov 4, 2026, 3 PM PST** (epoch `1793833200`); first raids Dec 9 (= launch day 35) |
| Addon-facing changes Oct 1 to 16 | none listed: no mail, bag, container, auction API or SavedVariables changes; `WOW_PROJECT_CAMELOT` constant added Oct 1; gamepad bindings made static Oct 1 |
| Game-data changes that touch our numbers | Oct 15: "many profession-created items have reduced vendor sell prices" (we read live vendor prices, nothing to change); Oct 15: AH gained an equip-level column |
| Mail globals we call | `GetSendMailPrice`, `GetInboxInvoiceInfo`, `GetSendMailItem`, `ClickSendMailItemButton`, `SetSendMailMoney`, `SetSendMailCOD`, `GetInboxHeaderInfo` all still used by `Blizzard_MailFrame/MailFrame.lua` on the `forever` branch |
| Removed globals reported by addon authors | `GetItemInfo`, `GetSpellInfo`, `math.randomseed`, ... reported nil on some builds. `Prices.lua` already prefers `C_Item.GetItemInfo` / `C_Item.GetItemInfoInstant` with the global as fallback; nothing else we call is on that list |
| Source mirrors | Ketho's `wow-ui-source-forever` stopped at 70009 (Sep 24); Bleakfiber's snapshot is 70205 (Oct 3). **No source for 70425 / 70450 exists**, so the API check above rests on the patch notes plus the mail frame at 70009 |

What to do before launch: nothing in code. Run `/mw report` once on the stress-test
build (Oct 21) and once on launch day; confirm Auctionator's Forever file still exposes
`API.v1` (340/341 did). If anything is blocked, that is the first PR.

## 2. What players actually use to decide AH vs vendor

Sources: Classic forum threads, Wowpedia "Working the Auction House", TSM / Lazy
Goldmaker price-source guides, the Forever beta AH guide (warcraftforever.games), and
three keep-or-sell addons updated this month (KeepOrSell, AuctionHouse Forever,
MuleMate / AuctionWorthy from PLAN "Related addons"). Nobody publishes week-by-week
price curves for fresh realms (NexusHub's API is gone; TSM has no region data on
Forever), so the time-based findings below are the consistent community account, not
measured data. Mailworthy should **measure them itself** (section 4).

| # | Factor | How players use it | Mailworthy today |
|---|---|---|---|
| 1 | **Net vs vendor after fees** | 5% faction cut (15% neutral), deposit lost if it expires, "if the deposit is more than it sells for, vendor it". Rules of thumb: MuleMate 110% of vendor, KeepOrSell 2x vendor, Wowpedia "vendor after it expires twice" | done: `ahNet = price x n x 0.95 - deposit - postage`, mail at >= 5s and 25% |
| 2 | **Is the price real?** | min buyout is "usually lower than market value and misleading when unusually low" (one 1c undercut); goblins use a market value / median, never the single lowest listing; AHF uses "the middle of the cheapest listings" | **not done**: we use Auctionator's single last-scan minimum |
| 3 | **Will it sell before it expires?** (liquidity) | TSM sale rate / sold-per-day; "avoid items where very few sell a day"; raw materials move constantly, crafted goods and low greens don't | **not done**: deposit counted as lost (relist factor 1.0) stands in for it, for every item alike |
| 4 | **How much is already listed** (competition) | number of listings / quantity available vs what you post; on a pooled commodity AH (Forever uses the modern `C_AuctionHouse`, commodities per unit) only the units priced below yours matter | **not done**: Auctionator stores the quantity, we don't read it |
| 5 | **Where the server is in its life** | week 1-2: everything raw sells (crafters levelling, bags), gold is scarce so nominal prices are low but demand is total; weeks 3-8: low-level mats glut as the population passes through; month 2+: alts and inflation lift low-level mats again, vendor prices stay fixed copper so the vendor gets relatively worse forever; raid opening lifts enchanting mats, herbs, elementals | **not done** |
| 6 | **Price age** | scan daily, distrust old data | done: 7-day max age |
| 7 | **Bag space and time** | the real constraint while levelling; vendoring is "guaranteed silver now" | partly: one-press mailing removes the time cost on the main; the bank alt still pays posting time per stack |

Prior-art thresholds for reference: MuleMate mails when AH after cut >= 110% of vendor;
KeepOrSell puts an item in "AuctionHouse" at >= 2x vendor and otherwise junk, with "no
auction price means no junk". Ours (5s and 25%) sits between them.

## 3. Data we can get without the player doing anything

| Signal | Source | Status |
|---|---|---|
| Unit price, age, exactness, disenchant | `Auctionator.API.v1` (stable, confirmed in game) | in use |
| **Quantity available** at the last scan, per day | `Auctionator.Database:GetPriceHistory(dbKey)[i].available` (Auctionator sums `available` over every listing in a full scan; `a[day]` keeps the day's max) | **not stable API** (README: "any other function may break"); `pcall` + nil checks, listed under Beta unknowns |
| **Daily price history** (up to 21 days, Auctionator default `PRICE_HISTORY_DAYS`) | same call: `minSeen` (lowest min buyout of the day), `maxSeen` (highest min buyout of the day) | same |
| dbKey for a link | `Auctionator.Utilities.BasicDBKeyFromLink(link)` = item ID as a string for everything but high-level gear | same |
| Days since launch | `GetServerTime()` (documented in Forever) minus `1793833200`; fall back to the first time Mailworthy saw this realm (`MailworthyDB.realms[realm].firstSeen`) for any later realm | new, trivial |
| Commodity or item | `C_AuctionHouse.GetItemCommodityStatus` (2 = commodity; measured) | available |

Nothing here needs the AH open, and nothing writes into Blizzard UI.

## 4. Proposed changes, ranked by impact

Impact = extra gold for a levelling player x how often it triggers, divided by
risk and code. All of them are pure `Valuation` logic plus one adapter function in
`Prices.lua`; nothing touches the controller UI.

### 4.1 HIGH: value items at a smoothed price, not the last minimum

Replace the single last-scan min buyout with the **median of the daily `maxSeen` over
the last 3 scanned days** (fall back to the API price when history is missing). Mark
the verdict "(1 scan)" when only one day exists. Why first: one 1-copper undercut
or one empty market flips a verdict today, in both directions, and this costs the
player nothing to understand. Cheap: ~30 lines plus specs.

**Revised 2026-11-07** (CurseForge report, Silk Cloth valued at 5s 30c while Auctionator's
last scan said 2s 70c): the median now only ever **lowers** the price. `maxSeen` is the
day's *highest* minimum buyout (Auctionator `Database/Mixin.lua`, `h[day]`), so on a
falling market, which a fresh realm is for every low-level material, the median of the
last three days' highs trails the market and over-values in the unsafe direction (mail,
postage, deposit for something that lists under the threshold). The last scan is what a
listing competes with today and what Auctionator shows, so it wins when lower; the median
still caps an empty-market spike. A below-market undercut now keeps the item for one scan,
the cautious direction.

**Revised 2026-11-30** (operator, on an item tagged V: vendor 2s 50c, 3-day median 3s, Auctionator's
last scan 29s: "not sure i agree with this logic, the current price is 29s, it might be worth the risk
to ah it"; picked "Long shot to AH" over "trust today's scan" and "keep the rule"): the median still
values the item, but the cap protected against a loss that is small and known. A listing that fails
costs the deposit and the postage (1s 74c there) and the item can still be vendored; a spike that
holds pays many times that (23s). So an item the median says isn't worth it is mailed for the auction
house anyway, as a **long shot**, when the last scan is at most a day old, the market isn't a glut, and
selling at the last scan's price would gain at least **5x** what a failed listing costs, with the whole
deposit counted. Read as odds: worth it when the spike holds more than about one time in six. It is
listed now (never banked for a later phase), labelled on its row ("AH long shot", "up to +23s"), and
its gain stays out of the total, which counts only what the rule stands behind.

**Revised again the same day**, after section 7's reading (operator, on 7.5's four refinements: "can
you do 1-4?"): the flat 5x became an estimated chance, and the test an expected gain
(`Valuation.LongShot`):

```
p        = median x (last scan / median) ^ (listed / (listed + count))     4. a thin market says less
guess    = 0.5 / sqrt(p / median)                                          1. a taller spike sells less often
chance   = (earlier days whose high reached p + 2 x guess) / (earlier scanned days + 2)   2. been here before?
expected = chance x (gain if sold - deposit) - postage                     3. what is really at risk
long shot when expected >= the usual threshold (1s, or 25% of the vendor value)
```

- 0.5 is what "half the deposit" already assumes at the usual price; the square root is the middle of
  what 7.3 leaves open (sale chance falling as a power of the price, between flat revenue and no
  effect); the 2 is the rule of succession's two imagined days, here leaning to the guess instead of
  to one in two. "Reached" is within 10%. Up to Auctionator's 21 days count.
- The deposit is lost only when the spike is still there once the bank alt lists it and the listing
  then fails; with one sale in two given that it held, that happens as often as the sale, so it is
  weighed by the same chance. The postage is spent either way. On the bank alt's own view there is
  no postage, so what the mailbox mailed the bank alt still lists.
- Auctionator's quantity is the highest it saw that day (7.6): a ceiling on what the last scan
  listed. A small one is a thin market for sure; a large one may be stock bought out since, and then
  nothing is taken off the price. (Whether cheaper stock was seen earlier the same day can't be
  told: Auctionator keeps a day's low only when it comes after a higher price.)
- The operator's item (29s over 3s, two earlier days, quantity unknown): chance 8%, expected 1s 59c:
  mailed. The same with twenty flat days behind it: 1.5%, not mailed. With one unit listed: counted at
  9s 33c, not mailed. All of it is judgement resting on what section 7 read, not measured: no sale data.

### 4.2 HIGH: a fresh-realm default for unpriced white trade goods

In the first weeks almost nothing has a price even with Auctionator installed, and
"no price" currently means **keep for the vendor**. On a fresh realm the opposite is
right for cloth, ore, herbs, leather: they always sell. Rule: with Auctionator present
but no price, mail white (quality 1) **trade goods (class 7)** and tag them `AH` on the
bank alt, exactly like the no-Auctionator rule already does for every white item. Stop
doing it once the item has a price or after launch day 14, whichever comes first. This
is where most levelling gold is made and where our data is thinnest.

### 4.3 HIGH: a liquidity factor from supply and trend (competition)

From the history, compute per item:

```
available = quantity listed at the last scan (units)
trend     = median(maxSeen, last 3 days) / median(maxSeen, days 4-10) - 1    -- nil with < 4 days
glut      = available >= 10 x our count  and  trend <= -0.25
thin      = available == 0 or nil for 7 days with a price older than 3 days
```

Use it two ways, both invisible to the player:

- **Expected price haircut**: `glut` values the item at the 3-day `minSeen` instead of
  the median (you will be undercutting into a falling market), and counts the deposit
  as lost (relist 1.0). Everything else counts the deposit at **0.5** (refunded when it
  sells; raw materials sell). Today's 1.0 for all items is the single biggest reason
  cheap stacks of cloth fail the 5s gate.
- **Bank trigger**: `glut` on a bank-eligible item (4.4) means "mail it, don't list it".

"How many other stacks" is not available as a count; the AH is pooled per unit for
commodities on Forever, so units available is the right measure anyway.

### 4.4 MEDIUM-HIGH: the **Bank** category (operator request)

A fourth verdict next to AH / DE / V: **B**: mail it to the bank alt, but **hold it**
for a later phase where it sells higher. The main's window shows it in the Mailing list
with a "bank" chip; the bank alt sees a `B` tag, the tooltip says "Bank: expected to
sell higher after Dec 9 (raids)" and the summary gets a "Bank" line. It is still mailed
through the same safe path (unlocked, tradeable, to the saved alt, after Send).

An item is **B** when it would be mailed anyway (AH or common route) **and** one of:

1. **Phase list**: its item class / subclass is on the late-demand list and the
   server is before the phase that wants it:
   - enchanting materials (dust, essence, shard; class 7 subclass 12) before day 35
     (first raids Dec 9): everybody enchants at 60, nobody while levelling;
   - herbs from Bruiseweed up (level 20+ herbs, class 7 subclass 9) before day 35:
     raid consumables;
   - elemental drops (Elemental Earth / Fire / Water / Air, Essence of X, class 7
     subclass 10 "elemental") before day 35;
   - level 40+ ore and bars (Mithril, Truesilver, Thorium) before day 35.
   Low-level cloth, ore, leather and herbs are **not** on it: the levelling player
   needs the gold now (mount at 40), and their later recovery is slow and uncertain.
2. **Measured glut** (4.3) on any trade good whose 10-day `maxSeen` median is at least
   1.5x today's price: the market is flooded right now and was better last week.

Cap: B never applies after launch day 60 (the phase table is over; from there the
measured signal in 4.3 alone decides, and only as a haircut). Bank space on the alt is
finite, so B is selective by design; the player can still lock an item to keep it, or
the bank alt can list a B item whenever they like (tags are advice).

Cost: a phase table and list in `Valuation`, `route = "bank"` through `Bags`, `Mailer`
(no change), `MailWindow` chip, `BankAlt` tag + tooltip + summary line, `Report`.
Medium. Risk: a wrong phase list banks gold the player wanted; mitigated by the
"would be mailed anyway" precondition and the day-60 cap.

### 4.5 MEDIUM: server age as a threshold modifier

Days since launch feeds three small things, no new setting:

| Launch day | Effect |
|---|---|
| 0-13 | 4.2 fresh-realm default on; min gain stays 5s / 25% |
| 14-34 | 4.4 phase list active; glut detection has enough history to work |
| 35+ | enchanting / herb / elemental B items switch to AH; vendor gets relatively worse as gold inflates: grow `minGain` by 1/180 per day past day 35, capped at 2x (5s until day 35, 6s 52c at day 90) so the preview does not fill with 5s items the player no longer cares about |

Low code, medium value; mostly it keeps the preview short later on.

### 4.6 LOW: stack-count competition for gear

For non-commodity items (greens, weapons) `available` is a listing count. The DE route
already dominates for greens with Disenchantry; a listing count adds little. Skip.

### 4.7 LOW: `exact` flag

Auctionator's `IsAuctionDataExactByItemLink` is already read and unused. Apply a 10%
haircut to inexact prices in 4.1. One line, small gain.

## 5. Recommended order

1. **4.1 + 4.7** (smoothed price): one PR, pure `Valuation` + `Prices.History`.
2. **4.2** (fresh-realm default) + the `ServerDay` helper from 4.5: must ship before Nov 4.
3. **4.3** (liquidity haircut, relist factor 0.5 by default) with its specs.
4. **4.4** (Bank category) on top of 4.3 and the phase table.
5. **4.5** threshold scaling, last, after a few weeks of real data from `/mw report`.

Every PR adds its unknowns to README "Beta unknowns": `Auctionator.Database` history
being readable on Forever, `GetItemCommodityStatus` away from the AH, and the
`GetServerTime` anchor.

## 6. Sources

Build and API:
[MMO-Champion Oct 15 notes](https://www.mmo-champion.com/content/14618-WoW-Forever-Beta-Development-Notes-October-15),
[every beta build in order](https://wowforevertierlist.com/beta/patch-notes),
[Blizzard forum: addon feedback](https://us.forums.blizzard.com/en/wow/t/wow-forever-beta-addon-feedback/2385926),
[Forever addon dev guide, interface 16001](https://wowforeverguides.com/addons/developers),
[Icy Veins roadmap](https://www.icy-veins.com/wow-forever/roadmap),
[wowguide roadmap](https://wowguide.net/en/guides/wow-forever-roadmap),
[Ketho/wow-ui-source-forever](https://github.com/Ketho/wow-ui-source-forever).

Market behaviour:
[Forever AH guide (cut, durations, beta prices)](https://warcraftforever.games/guides/auction-house),
[Wowpedia: Working the Auction House](https://wowpedia.fandom.com/wiki/Working_the_Auction_House),
[Classic forum: AH vs selling on a new server](https://us.forums.blizzard.com/en/wow/t/auction-house-vs-selling-for-new-server/197786),
[Classic forum: vendor instead of AH?](https://us.forums.blizzard.com/en/wow/t/do-you-mostly-vendor-instead-of-sell-on-ah/289082),
[TSM value sources](https://support.tradeskillmaster.com/en_US/custom-strings/which-value-sources-can-i-use-and-what-do-they-mean),
[Lazy Goldmaker: TSM tooltip](https://thelazygoldmaker.com/what-on-earth-does-the-tsm-tooltip-mean),
[Lazy Goldmaker: price data on anniversary realms](https://thelazygoldmaker.com/this-is-how-you-get-pricing-data-for-the-anniversary-realms),
[Fresh Classic investment guide](https://www.mmojugg.com/news/fresh-classic-wow-servers-investment-guide.html),
[Forever gold farming guide](https://timesaver.gg/blog/wow-forever-gold-farming-guide).

Prior art and Auctionator internals:
[KeepOrSell](https://github.com/svengabr/KeepOrSell),
[AuctionHouse Forever](https://github.com/severd8/auctionhouseforever),
Auctionator `Source/Database/Mixin.lua` and `Source/API/v1/README.md` (public copy at
`aby-ui/repo-base`; the `l` / `h` / `a` per-day fields and `GetPriceHistory`).

## 7. Outside models for vendor vs auction (2026-11-30)

Operator: "are there any wow economy white papers with economic models we can study to get a better
sense of vendor vs auction?" Three research agents read what follows that day. Nothing here was
checked a second time: open a source before leaning on a number from it. 7.5 lists what it suggests, and what was built from it.

### 7.1 What the tools do

- **Only Auctioneer makes this call per item by itself** (`Auc-Util-ItemSuggest`): market price x count
  x 0.95, less the deposit times the expected number of failed listings (1 by default; with its sales
  log, failed / (sold + 1)), against the vendor price; the larger wins. That is our rule's shape. Its
  Resale searcher counts 3 lost deposits.
- Every other tool uses a threshold: TradeSkillMaster's default minimum price is
  max(25% of market value, **1.5x vendor**), and its Vendoring module sells an item only after **20
  failed listings**; Auctionator warns when the vendor pays more than the price less the 5% cut;
  Auctionworthy (on Auctionator's data) wants the last scan 5% over vendor + 24h deposit + cut.
- A market price is never the raw lowest listing: TSM trims each scan (the cheapest 30%, stops at a 20%
  jump, drops beyond 1.5 standard deviations) and weights 14 days with a half-life of about 2 days;
  The Undermine Journal takes the cost of the cheapest 15% of the stock; aux (vanilla / Classic), the
  closest to our data, takes a **weighted median of 11 daily minimum buyouts** (0.99 per day of age);
  Auctioneer Classic ignores a lowest listing more than 30% under market and needs 5 sightings.
- **Nobody derives a sale probability from listings.** Sale rate always comes from sales records (TSM's
  uploaded accounting, Auctioneer's BeanCounter). From the last scan, the daily lows and highs and the
  units listed, it cannot be computed.
- Deposit: 5% of the vendor price per 2 hours listed (2h / 8h / 24h = 5 / 20 / 60%), back on a sale,
  lost otherwise; Forever's 1s minimum per listing dropped to 1c with the maintenance of 2026-11-17
  (section 13; counted here since 2026-12-09).

Sources: [TSM market value](https://support.tradeskillmaster.com/tsm-addon-documentation/auctiondb-market-value),
[TSM price sources](https://support.tradeskillmaster.com/custom-strings/which-price-sources-can-i-use-and-what-do-they-mean),
[TSM vendoring operations](https://support.tradeskillmaster.com/tsm-addon-documentation/tsm-addon-vendoring-operations),
[aux history](https://github.com/shirsig/aux-addon/blob/HEAD/core/history.lua),
[The Undermine Journal's snapshot parser](https://github.com/erorus/newsstand/blob/HEAD/scripts/parsesnapshot.php),
[Auctionworthy](https://www.curseforge.com/wow/addons/auctionworthy); Auctioneer and TSM code read on public
GitHub mirrors, not their own repositories.

### 7.2 The decision as expected value

For a lot worth V at a vendor, listed at P, with deposit D, postage c and a chance q that it sells:

```
gain over vendoring = q * (0.95 * P - V) - (1 - q) * D - c
break-even q*       = (D + c) / (0.95 * P - V + D)
"gain if sold >= k x (D + c)"  is the same as  q* <= 1 / (k + 1)        -- k = 5: one time in six
```

For the item that raised the long shot (vendor 2s 50c, deposit 1s 44c, postage 30c):

| last scan | x vendor | gain if sold | break-even q | break-even if only the postage is at risk |
|---|---|---|---|---|
| 5s | 2.0 | 1s 95c | 47% | 74% |
| 8s | 3.2 | 4s 80c | 27% | 16% |
| 12s | 4.8 | 8s 60c | 17% | 8% |
| 20s | 8.0 | 16s 20c | 10% | 4% |
| 29s | 11.6 | 24s 75c | 7% | 2.5% |

The last column: Send only pays the postage. The deposit is paid on the bank alt, after its own
scan, so a spike that is gone by then costs 30c, not 1s 74c.

### 7.3 What the theory and the evidence say about our rule

- **The median of three days, capped by the last scan, is the right estimator** for three points: it
  is the only one that survives one bad day in three, and after the cheap listings are bought the
  lowest price left is a selected observation that partly reverts. Fancier estimators (trimmed means,
  outlier flags from the spread) need 7 to 10 points.
- **Sale probability falls as the price rises above the usual one.** eBay posted prices sold about
  41-49% of the time at 60-85% of the reference price, 28-31% at 85-100%, 20-26% at 100-120% and 15-21%
  above that (Einav et al., 2015); a field experiment found 95% at a low reserve against 49% at a high
  one, falling faster with few buyers (Lucking-Reiley). So one in six is the low end for a modest
  premium and optimistic for a spike of 5x to 10x: the long shot's 5x is **flat in the height of the
  spike**, where a taller spike should need more.
- **"Half the deposit counted" assumes a 50% sale for the deposit and a 100% sale for the price.** At
  the rule's own threshold the true expected gain is about zero if the sale chance is one in two.
- Undercutting markets cycle: a jump up, then small steps down (Edgeworth cycles: gasoline, about a
  week; repricing software on Amazon, under two hours). A lowest price just after a jump is more
  often a ceiling than a floor.
- With no sales data the sale chance is a prior, whatever the formula. It could only be measured from
  the player's own sold and expired listings (about 30 outcomes per bucket of spike height).

Sources: Einav, Kuchler, Levin, Sundaresan, [Assessing Sale Strategies in Online Markets Using Matched
Listings](https://web.stanford.edu/~leinav/pubs/AEJmicro2015.pdf) (2015); Lucking-Reiley, [Field Experiments
on the Effects of Reserve Prices in Auctions](https://www.cs.princeton.edu/courses/archive/spr08/cos444/papers/L-R_reserve_more_magic00.pdf);
Ferguson, [Optimal Stopping, ch. 4](https://www.math.ucla.edu/~tom/Stopping/sr4.pdf) (selling with a cost per
offer); Baye, Morgan, Scholten, [Price Dispersion in the Small and in the Large](https://faculty.haas.berkeley.edu/rjmorgan/Small&Large.pdf)
(the gap between the two lowest prices: 22% with two sellers, 3.5% with seventeen); Noel, [Edgeworth Price
Cycles](https://escholarship.org/content/qt64j579g9/qt64j579g9.pdf). The studies of game auction houses themselves are in 7.4.

### 7.4 Published studies of game auction houses

- **Marks (2009), a Stanford honors thesis on WoW itself**: 446,880 auctions over 19 days on one
  realm, outcomes rebuilt from scans every 15 minutes. 63% sold, 37% expired; 97% of sales were
  buyouts, so the auction house is a posted-price market. For the 50 most-listed trade goods, with the
  price measured against that day's sold prices: **93% sold at the typical price, 77% one standard
  deviation above it, 22% three above, and extreme outliers never**. Gear sold 41% of the time. Some
  sellers post far-overpriced listings on purpose to mislead scanning addons. (Upper bounds: some
  cancellations were counted as sales; trade goods had no deposit then.)
- **Drachen et al. (2016), the game Glitch**, the only data with true outcomes: 2.9 million auctions,
  85% sold within the 3-day listing. Its vendor paid 70% of the usual price, and the single
  most-listed item sold for more than the vendor only 25% of the time: the vendor check matters most
  on the most heavily listed cheap goods. About 31% of items had strongly right-skewed prices.
- A liquid WoW cloth varied 5 to 18% (standard deviation over mean) within a month, more on smaller
  realms, and realm medians differed by about 1.5x (Kosminsky, 2010): a region-wide price is a poor
  stand-in. So "one standard deviation above the market" is under about 10 to 18% for a liquid
  material: Marks's curve falls fast.
- Phases (TBC Classic scan data, qualitative; Özsoy, 2022): what a raid gates starts very high and
  decays, cloth and shards spike at each content patch, a new source crashes a price the same day.
  That thesis uses medians because the lowest buyout carries bait listings.
- **Nobody has measured** how fast a lowest listing is undercut, how long a spike lasts after the cheap
  stock is bought, sell-through by listing duration or by units listed, or what a lost deposit does to
  listing behaviour; and there is no study of a fresh Classic realm's prices.

What this adds for the long shot: for a material people trade every day, a last scan far above the
recent prices sells at that price almost never unless the market itself moved. The long shot pays
when the cheap stock really is gone and stays gone until the listing sells, or when the bank alt
lists under the spike and still clears the cost. That is the case for 7.5's first three items.

Sources: Marks, [Price Dynamics in Virtual World Auctions](https://purl.stanford.edu/pd000kr9463) (2009);
Drachen, Riley, Baskin, Klabjan, [Going Out of Business: Auction House Behavior in the MMO Glitch](https://arxiv.org/abs/1603.07610);
Kosminsky, [World of Warcraft: The Viability of MMORPGs as Platforms for Modeling and Evaluating Perfect
Competition](https://jvwr-ojs-utexas.tdl.org/jvwr/index.php/jvwr/article/view/869) (2010); Özsoy,
[World of Warcraft: A Correlation Between a Virtual Economy and Real Economy](https://lutpub.lut.fi/handle/10024/164399) (2022).
Castronova's papers and Lehdonvirta and Castronova's book give the frame (a vendor that buys without
limit is a price floor and a gold faucet) but no listing-level numbers that agent could open.

### 7.5 What it suggests

Items 1 to 4 were **built on 2026-11-30** (operator: "can you do 1-4?"), as one expected-gain test:
4.1's last revision has the formula. As they were put to the operator:

1. **A taller spike needs more.**
2. **Has it been here before?** Count the days of history whose high reached the last scan (the rule
   of succession); a price that comes back every few days passes easily. This reads a cycle top
   from a leftover.
3. **Count the postage only at the mailbox, the deposit on the bank alt.**
4. **Thin markets lie more.** Weigh the last scan by the units listed: one listing left says little.

Not built:

5. Learn the sale chance from this account's own listings (sold against expired). **Built 2026-12-03**
   (section 9).
6. With TradeSkillMaster installed, key into what it has and Auctionator hasn't (7.6): its market
   value as the check on a bait listing, its region sale rate as the chance. **Built 2026-11-30**
   (7.7).

### 7.6 What Auctionator and TradeSkillMaster keep (operator: "does auctionator itself have any metrics ... market averages or anti-bait metrics?", "same goes for trade skill master")

**Auctionator** (its `Source/Database/Mixin.lua` and `Source/API/v1`, read on a public mirror,
2026-11-30). Per item, nothing but the lowest listing over time:

| It keeps | What it is | Mailworthy |
|---|---|---|
| `m` | the last seen minimum buyout | the price (`GetAuctionPriceByItemLink`) |
| `h[day]` | the highest minimum of each day, 21 days | `maxSeen`: the 3-day median, the trend, the long shot's history |
| `l[day]` | the lowest minimum of each day, stored only when a lower price comes after a higher one the same day (a morning low followed by an evening spike leaves none) | `minSeen`: a glut's floor |
| `a[day]` | the **highest quantity seen** that day | `available`: the glut test, the long shot's depth (a ceiling on the count at the last scan, not the count) |
| `GetPriceAge` | days since last seen | the age limit |
| `GetMeanPrice(key, days)` | the plain mean of the daily lows | not used: the median resists one bad day, a mean doesn't |
| `IsAuctionDataExact` | the price is this item's, not a similar name's | the 10% haircut |

It has no average of listings, no sale data and **nothing against bait**: it only ever records the
cheapest listing, which is the one number a bait listing or a bought-out market moves. Everything
it stores is already read here.

**TradeSkillMaster** (its support pages, section 7.1's sources; through `TSM_API.GetCustomPriceValue`,
which `Prices.lua` already calls). It has what Auctionator lacks:

| Source | What it is | Use it would have |
|---|---|---|
| `DBMarket` | a market value built against outliers: the cheapest 30% of each scan, cut at a 20% jump and at 1.5 standard deviations, 14 days weighted with a half-life near 2 days | **the check on a bait listing**: a last scan far above `DBMarket` is a leftover; `DBMarket` near the last scan means the market moved. Read today, only as min(`DBMinBuyout`, `DBMarket`) when TSM prices the item |
| `DBMinBuyout` | the lowest listing at its last data | read today |
| `DBHistorical` | 60-day average of `DBMarket` | a longer "usual price" than 21 days |
| `DBRegionMarketAvg`, `DBRegionHistorical` | the same across the region's realms | weak here: realm prices differ by about 1.5x (7.4) |
| `DBRegionSaleRate` | the share of postings that sell, from players' uploaded sales | **the sale chance itself**, in place of the long shot's guess |
| `DBRegionSoldPerDay`, `DBRegionSaleAvg` | units sold per day, average sale price | how liquid the item is; a price that really sold |

The region sale figures need TSM's desktop app, and were reported missing on Season of Discovery and
Hardcore; whether Forever has them is not known (a README "Beta unknown" before anything leans on
them). With both addons installed Mailworthy today asks TSM only when its data is fresher.

### 7.7 TradeSkillMaster's numbers in every auction verdict (built 2026-11-30)

Operator: "can we build out the tsm data integrations so that our recommendations are more
accurate?"; of three reaches (long shot only, every auction verdict, show only): **every auction
verdict**. Then: "read the tsm addon code if you need to". Read in TSM 4.12.35 on a public mirror:

- Its sources are registered in `TradeSkillMaster.lua`: `DBMarket`, `DBMinBuyout`, `DBRecent`,
  `DBHistorical`, `DBRegionMarketAvg`, `DBRegionHistorical`, `DBRegionSaleAvg`, `DBRegionSaleRate`,
  `DBRegionSoldPerDay`, and from its Accounting `SaleRate` (this account's sales over its sales plus
  failed auctions, 180 days), `NumExpires`, `AvgSell`.
- `LibTSM/Service/CustomPrice.lua` rounds every custom price (`floor(x + 0.5)`) and returns nothing at
  0 or under. A sale rate asked for as it is comes back 1 or nothing, so the rates are asked for as
  `DBRegionSaleRate*1000` (the region figures are stored times 1000 and divided on the way out).
- `Core/Service/AuctionDB/Core.lua` loads realm, region and region-sale data in separate blocks, each
  only when the desktop app supplied it: a realm can have a market value and no sale rate.

What the verdicts do with them (`Prices.TSMSignals`, `Valuation.TSM`):

| TSM's number | Where | Effect |
|---|---|---|
| Market value | every auction verdict, while TSM's realm data is within the age limit | caps the unit price, as the 3-day median does: the lowest of last scan, median and market value |
| Region sale rate | every auction verdict | the deposit counted is deposit x (1 - rate) in place of the flat half (a glut still counts it whole) |
| Region sale rate | the long shot | the chance at the usual price in place of one in two; the deposit is lost (1 - rate) / rate times as often as the item sells |
| Market value | the long shot | up at the price (within 10%): the market moved, the chance is the sale rate itself; under it: five more days of history that never reached the price |
| 60-day price, units sold a day, own sale rate | `/mw scan` only | shown, decide nothing yet |

One price for an item wherever a rule reads one (`Valuation.UnitPrice`): the verdict, a binding's price
cap, an Enchanting binding's Gear switch and disenchant-here all see the capped price, so TSM's value
can change what such a rule does with an item, as any price does, and the preview shows it. The mail
ledger's values are not touched. A TSM call that raises, on any of its sources or in its validity
check, drops everything of TSM's for that item, a price of its that had just won included.

The same item three ways (vendor 2s 50c, last scan 29s, two earlier days at 3s): without TSM, a
long shot at 8%; with TSM's market value at 3s 20c, 3.6%, it stays (a leftover listing); with TSM's
market value at 28s, the market moved: mailed at one in two. Judgement, not measured: the five days,
and using the region's rate for one realm. The own sale rate is the better number where it has
enough listings behind it, and TSM's public API gives no count of them: left for later.

### 7.8 How TradeSkillMaster gets its numbers (operator: "how does tsm actually scan?")

Read in TSM 4.12.35 (`Core/Lib/AppHelper.lua`, `Core/Service/AuctionDB/Core.lua`, a public mirror):

- **The addon does not scan the auction house for its price data.** Its AuctionDB module has no scan
  in it: at login it takes whatever the **TSM Desktop Application** wrote to
  `TradeSkillMaster_AppHelper/AppData.lua`, which calls the global `TSM_APPHELPER_LOAD_DATA(tag, realm or
  region, data)` once per block. The app downloads those blocks from TSM's servers; without the app the
  addon prints that it has no pricing data for the realm.
- The blocks: `AUCTIONDB_REALM_DATA` (per item: minimum buyout, market value, recent value), `..._REALM_
  SCAN_STAT`, `..._REALM_HISTORICAL`, and for the region `..._REGION_STAT`, `..._REGION_HISTORICAL`,
  `..._REGION_SALE` (sale average, sale rate, sold per day) and `..._REGION_COMMODITY`. Each starts with
  its `downloadTime`. A realm can have its prices and no region sale block.
- So its market value is computed on TSM's servers from their own snapshots of the realm's auctions
  (the trimming in 7.1), and its sale figures from the sales records players' apps upload from TSM's
  Accounting. In game, TSM searches the auction house only for what you ask of it (Shopping,
  Auctioning, Sniper: `LibTSM/Service/AuctionScan.lua`); those searches don't feed its market value.
- What that means here: TSM's numbers are as old as the last time the desktop app ran and the game
  was reloaded (the app writes a file the addon reads at login), which is why Mailworthy reads the
  block's `downloadTime` and uses the market value only inside the age limit. 4.12 names the prices
  block `AUCTIONDB_REALM_DATA`, 4.14 `AUCTIONDB_NON_COMMODITY_DATA`: Mailworthy takes its age from either
  (`Prices.TSM_REALM_TAGS`). How TSM's servers get a Forever realm's auctions, and how often, is not
  in the addon's code and was not looked up.

## 8. Class reagents for class bindings (2026-12-02)

The case: a "Shaman items" binding to a friend, 14 Fish Oil in the bags (vendor 7c each, last scan 47c
each, 3-day median 15c). Fish Oil's tooltip has no "Classes:" line, so the binding didn't take it; the
normal rule made it an AH long shot to the bank alt (about 35% to sell, +4s 97c over the vendor if it does,
1s 30c of deposit and postage lost if not). Operator: "i just set up shaman item routing to a player and
fish oil (shaman reagent) isnt being routed", "this type of reagent routing should be applied to all
classes". Picks on `media/vendor-dock-prototype.html` (operator, 2026-12-02: "all A"):

- **4A**: a class binding takes its class's reagents like a profession's materials, whatever their price,
  under the cap (10s each by default) when there is a price. 4B (the class price rule: no current auction
  price, bank alt) was not picked. Both send the 14 Fish Oil to the friend; they differ only for a reagent
  with no auction price.
- **5A**: on a character of that class they stay (me first), as a rogue's lockboxes do; the row's pick and a
  bank pin still move them.
- **6A**: every Classic class reagent, the vendor-bought ones too, not only the three that drop (Fish Oil,
  Shiny Fish Scales, Light Feather). The prototype's table listed the vials (Empty, Leaded, Crystal) under
  the rogue; they were taken off after the Codex review: Alchemy uses them too, and a rogue binding took an
  alchemist's vials past "me first" (Alchemy's own keep table doesn't list vendor-bought vials). My call, not
  the operator's: they follow the normal rule as before.

What it rests on: the list is read in a source, each item ID checked against Wowhead Classic (2026-12-02;
names only, not checked against Forever's item data). That the game has no call naming another class's
spell reagents is judgement from Forever's API documentation (spell tooltips name reagents only for spells
this character knows). The spell names in the keep's reason are judgement.

## 9. This account's own auctions: sold against expired (2026-12-03)

Operator: "when an auction expires we get a message back from the ah saying it expired, can we keep a
tracker of how many times we posted an item and had it expire and then change our recommendation of ah vs
V based on that data?" No item was named; the options were put on 7.2's item with a usual price: a green,
vendor 2s 50c, auction price 8s, 24h deposit 1s 44c, postage 30c. Today's rule: +4s 8c, AH, whatever its
record.

**The options**, as put to the operator, and the picks:

| Option | sold 0, expired 3 | Effect |
|---|---|---|
| **Expected gain** (picked) | 20%: -43c, V | the chance weighs the sale and the deposit |
| Deposit only | +3s 65c, AH | the rate replaces "half the deposit", as TSM's region rate does; an item that never sells stays AH (+3s 36c at 0%) |
| Three strikes | V | three expiries in a row, whatever the price: a 50s item goes V too, giving up about 7s 55c of expected gain |
| Track and show only | AH | counts shown, nothing decided |

- **Expected gain**: chance = (sold + 1) / (sold + expired + 2) (the rule of succession: a starting guess
  of one in two that counts as two auctions, `Valuation.OWN_PRIOR`; with TradeSkillMaster's region sale
  rate, that rate is the guess), and 7.2's formula: gain = chance x (sale - vendor) - (1 - chance) x
  deposit - postage.
- **From 3 finished auctions** (`Valuation.OWN_MIN`; 1 and 5 were the others: at 1 the 8s green goes V
  after a single expiry, 33%, +44c).
- **Remembered 30 days** (`Auctions.DAYS`; 60 days and "never forgotten" were the others).
- **Wording**: "not worth it: 0 of your 3 auctions sold" on the row; the tooltip's sentence adds "Your
  auctions: 0 sold, 3 expired (30 days)."

The picked table, as the code computes it (`spec/auctions_spec.lua`):

| Item | Record | Chance | Gain | Verdict |
|---|---|---|---|---|
| 8s green | none, or under 3 finished | | +4s 8c | AH (today's rule) |
| 8s green | sold 0, expired 3 | 20% | -43c | V |
| 8s green | sold 1, expired 2 | 40% | +88c | V (under the 1s minimum) |
| 8s green | sold 2, expired 1 | 60% | +2s 19c | AH |
| 8s green | sold 3, expired 0 | 80% | +3s 50c | AH |
| 50s item, same vendor price | sold 0, expired 3 | 20% | +7s 55c | AH |
| 50s item | sold 0, expired 15 | 6% | under 1s | V |

The table put to the operator said +2s 18c and +3s 49c on the fourth and fifth rows: it rounded the counted
deposit up, the code rounds it down as it always has. Same verdicts, a copper apart.

**How it is counted** (`Auctions.lua`). One finished auction is one mail from the auction house, counted
once, when its money or item is taken and the game confirms it (the mail ledger's take hooks): a sale is a
`seller` invoice's money (`GetInboxInvoiceInfo`, read in Forever's `MailFrame.lua`; the pending invoice has
no money and is never taken), an expiry is a system mail without an invoice whose subject is the game's
`AUCTION_EXPIRED_MAIL_SUBJECT`. "Posted" is sold + expired; a cancelled auction is not counted (the player
took it down, the market didn't). By item name, because a sale invoice names its item and nothing else; per
realm and faction, for the whole account (the bank alt takes the mail, every character's verdicts read
it). Counted in mails, with the units kept beside them: a stack of 20 that comes back is one expiry, not
twenty.

**What it rests on.**

- Read in a source: the invoice call and its types (Forever's `MailFrame.lua`); the auction house being
  the retail one (`C_AuctionHouse.PostItem` / `PostCommodity` in its API documentation).
- **Not in Forever's source**: the global string `AUCTION_EXPIRED_MAIL_SUBJECT` (its UI source has no
  global strings). It has been in every client since the original game and is how TradeSkillMaster's
  Accounting and Postal tell an expiry, but nobody has seen it on Forever: README "Beta unknowns". Without
  it nothing is counted or read at all, sales neither (sales alone would say every item always sells).
- Judgement, not measured: the starting guess of one in two and its weight of two auctions (the long
  shot's own, 7.5); 3 finished auctions as enough; 30 days. Section 7.3 put the number needed to measure a
  sale chance at about 30 outcomes per bucket; three per item is a prior nudged by evidence, not a
  measurement.
- Not known from a mail: the price an auction was posted at. An item posted far over the market and left
  to expire counts against the item like any expiry.
- A commodity bought in parts sends one sale mail per purchase and one expiry mail for what is left, so a
  stack that mostly sold counts several sales against one expiry: it leans toward trying again.

**One guard, added while building and then picked** (`own.spared` in `Valuation`; put to the operator
with the case below, 2026-12-03: "Keep the guard"): the history only takes
an item off the auction house when it sold **less often than the starting guess** (one in two, or TSM's
rate). The formula values even a good record a little under the plain rule for an item right at the
minimum gain (the plain rule counts the sale in full): the 8s green's twin listed at 4s 76c is +1s by
the plain rule and 56c by the formula after selling 3 times in 4, which would read "not worth it: 3 of your
4 auctions sold". With the guard such an item keeps the rule's own verdict and figures. It changes no
number in the picked table.

It only ever lowers what an item is worth: never past a hard keep, a pin, a profession's keep or a failed
price call, all of which come before it. Disenchanting takes over when it then pays more. A long shot
counts the own chance at the usual price in place of one in two (or TSM's rate) when it is the lower.

**Codex review (2026-12-03)**, five findings, all real, all fixed with a spec each:

1. The formula alone could *raise* an item: the plain rule counts half the deposit, the formula at 20 sold
   and 0 expired counts a twentieth of it, so a green the rule keeps at +75c (auction 4s 50c) was mailed at
   +1s 32c; and 3 sold, 0 expired raised a long shot's chance. Now the history's figure is used only when
   it is the lower one (`own.used`), and a long shot takes the own chance only when it is under the
   starting guess. So "it only ever lowers" holds: a good record leaves an item exactly as it was. Whether
   a record of sales should *promote* an item the rule keeps is a rule nobody picked; it would be the
   operator's pick.
2. `MAIL_FAILED` may come without an item ID (Forever's API documentation); the refused take then stayed
   waiting and the mailbox closing counted it, an expiry here and a received mail in the ledger. A refusal
   without an ID now drops the oldest waiting item take.
3. The guard compared floating point: 1 sold in 5 against TSM's one in five came out a hair under it.
4. An expired commodity comes back as one mail with a stack per attachment: each stack counted an expiry.
   Counted once per mail now (by the attachment slots taken, per mailbox visit), units added.
5. The tooltip's item was rebuilt without the counts while the Mailworthy window was open.

## 10. A Potions binding (2026-12-03)

The case: a tester's bags with Greater Mana Potion x2 and Mana Potion x2, both on their way to the auction
house (about +7s over a vendor for each pair in the screenshot; worked back from that gain, the 5% cut, 30c
postage and the 1s 20c vendor price, about 5 to 6s each, an estimate), and Greater Healing Potion x6 locked
and staying. Tester: "still not seeing potions binding options". Mail routing's step 2 had a row for the
player's class items and one per crafting profession; an Alchemy binding takes herbs and recipes, no binding
took a potion. Nothing in the docs or the git history shows a potions binding asked for or decided before.
Picks on `media/potions-binding-prototype.html` (operator, 2026-12-03: A on all five):

- **1A**: healing and mana potions only, 12 Classic item IDs (Minor to Major Healing, Minor to Major Mana:
  the table payback ideas already used, now `Potions.lua`). A mana potion is left out for a player who was a
  warrior or a rogue when bound (`toClass`), as a payback idea leaves it out. Not picked: 1B every potion
  (about 45 IDs), 1C potions, elixirs and flasks by the game's item class.
- **2A**: like a profession's materials and a class's reagents: whatever the price, under the binding's cap
  (10s each to start); at or above it the normal rule. Not picked: 2B the class price rule (no current
  auction price: the bank alt). They differ only for a potion with no current price or without Auctionator.
- **3A**: nothing keeps a potion for the sending character but the lock, as before the binding. Not picked:
  3B a new keep for potions within 10 levels under the character's own.
- **4A**: never a guild template rule. A rule travels as `<skill line>=<name>:<cap>`; an older Mailworthy
  drops a rule whose skill line it doesn't know and then never completes the template (`Guild.DecodePart`,
  `Comms.Assembler`), so one Potions rule would leave every member on an older version without guild rules.
- **5A**: the row reads "Potions (healing and mana potions)" and sits under the class row. For a player
  whose class has no mana the bracket says what the binding takes for them, "healing potions" (my call,
  following 1A: the picked label would name mana potions the binding never sends them).

With the picks, the tester's mana potions go to the bound player (under the 10s cap), the locked healing
potions stay, and a potion with no auction price goes to the player instead of waiting on the bank alt.

What it rests on: the 12 IDs are read in a source, each checked against Wowhead Classic's tooltip data
(2026-12-03: the names, the required levels, the vendor prices, and that none binds; not checked against
Forever's item data, so a potion Forever adds under a new ID isn't taken). The wire behaviour behind 4A is
read in the source. That an ID table is safer than the item class is judgement: Classic Era files every
consumable under one subclass, and how Forever files them has not been seen in game. The unit prices of the
tester's potions are an estimate from the screenshot's gains, not measured.

### 10.1 One binding per kind (2026-12-04)

The case: the operator, the day after 0.51 shipped the one binding: "i want separate bindings for healing and
mana potions". One Potions binding sent all 12 potions to one player, so healing potions for a tank and mana
potions for a healer could not both be bound. Picks (operator, 2026-12-04, the first option of each question):

- **Rows: two replace the one.** Step 2 offers "Healing potions" (the 6 healing IDs) and "Mana potions" (the 6
  mana IDs), each its own binding with its own player, cap and Remove. Both kinds to one player is two
  presses and two of the 12 bindings a scope holds, where it was one. Not picked: three rows (the one for
  both kept beside the two).
- **Saved ones: split in two.** A Potions binding saved by 0.51 or 0.52 becomes "Healing potions to <player>"
  and "Mana potions to <player>" at login, where it was in the list, with its cap, date and class; healing only
  for a warrior or a rogue. The same potions go to the same player as before. Not picked: leave it as one
  binding for both until removed.
- **No mana: no Mana potions row.** A warrior or a rogue is offered Healing potions only, `Routes.Add` refuses
  a Mana potions binding for one, and a saved one takes nothing, so pick 1A's rule stands. A player whose
  class isn't known is offered both, as before. Not picked: offer it for anyone ("my press wins").
- **Wording: "Healing potions" / "Mana potions"** on the step 2 row, in the bindings list, on the mail
  window's "To:" line, in the row's reason ("Healing potions go to Bob") and in the hint. The mail row's chip
  reads "to <name>" as for every binding (`MailRows`): it names the player, not what they get, and was left
  as it is (the question's option said "the chip" too; that was wrong about what the chip shows). Not picked: the range in brackets on the step 2 rows ("(Minor to Major)").

Mine, following the picks: the split keeps both halves even where it takes a list past the 12-binding limit
(a full list of twelve Potions bindings becomes twenty-four); dropping one would stop mail that went before,
and nothing can be added until the list is back under the limit. A build older than this one reads the new
records as no binding (0.51 and 0.52 know only the both-kinds record), so after a downgrade the potions
follow the normal rule until the update is back.

What it rests on: nothing new is measured. The kinds are the two ID tables of section 10 (read in a source);
that the split mails what was mailed before is covered by specs (`spec/potions_spec.lua`, the critical path's
older-SavedVariables case), not seen in game.

## 11. Keep my best bandage and potions (2026-12-06)

The case: the operator, on a character's bandages: "can you add a check for the inventory to keep the highest
level bandage in the inventory, but V the rest. right now mailworthy marks all of them for vendor, but most
people keep at least 1 stack of the highest level bandage they can use". Then, the same day: "the same logic
should apply for health and mana potions, if the class of the player can use mana". Before, a bandage or a
potion was valued like any item: the auction house when it pays, else the vendor (the V tag, which the
vendor window sells on a press), and pick 3A of section 10 said nothing keeps a potion but the lock.

The rule: of each kind (bandage, healing potion, mana potion), the best one in the bags that the character
can use stays; every other one is valued as before. "Can use" is the item's own requirement: a bandage's
First Aid skill (Linen 1, Heavy Linen 20, Wool 50, Heavy Wool 75, Silk 100, Heavy Silk 125, Mageweave 150,
Heavy Mageweave 175, Runecloth 200, Heavy Runecloth 225; none without First Aid), a potion's level (healing:
1, 3, 12, 21, 35, 45; mana: 5, 14, 22, 31, 41, 49); a mana potion is nothing to a warrior or a rogue. "Best"
is the one that needs the most. One the character can't use yet is never the best and is never kept by this
rule.

Picks (operator, 2026-12-06), each with the numbers for the case:

- **How much: every stack of it.** A bag with 3 stacks of Heavy Runecloth Bandage (60) and one of Runecloth
  (20) at First Aid 300: all 60 Heavy stay, the 20 Runecloth follow the rule (V). 10 Major Healing Potions:
  all 10 stay. Not picked: one stack (20 Heavy stay, 40 Heavy and 20 Runecloth follow the rule; 5 of the 10
  potions go). Cost of the pick: an alchemist's own best potions all stay until moved on the row, pinned to
  the bank alt, or the keep is switched off.
- **Bindings: me first.** With "Healing potions to Bob", the best healing potion this character can use
  stays and Bob gets the lower ones (and the ones it can't drink yet); with every stack kept, none of the
  best kind reaches Bob unless the row's switch sends it. This replaces pick 3A. Not picked: the binding
  takes them all, as before, and the keep only where no binding takes that kind.
- **Switch: a Settings toggle**, "Keep my best bandage and potions", each character's own, on by default
  and off by default on the bank alt (it holds bandages and potions to sell) until set there; `/mw feature
  keepBest` for the account. Not picked: the feature switch alone.
- **Label: "the best bandage you can use (First Aid 225)"** / "the best healing potion you can use (level
  45)" / "the best mana potion you can use (level 45)". Not picked: "your best bandage", "you use it: your
  best bandage".

Mine, following the picks: the number in the label is the character's own skill or level (it says why a
better one in the bags isn't the one kept); the keep sits after the hard keeps, the pins, a profession's keep
(a Minor Healing Potion in an alchemist's bags is its material first) and the class keeps, and is no hard
keep, like a class's reagent: the row's pick, a bank pin, a vendor pin and Return to sender still move it,
and it has no bag tag (it is used from the bags, not banked). The best one is picked over every stack in the
bags whatever its state: a locked best bandage is still the best, so the next one down is not kept in its
place. A binding naming this character still makes the potion its own (no pick moves it), as before. With
no level or no First Aid skill from the game, nothing is usable and nothing is kept: the item follows the
rule it had.

What it rests on: the 10 bandage IDs with their skills and the 12 potions' levels are read in a source, each
checked against Wowhead's Forever and Classic tooltip data (2026-12-06: the name and the "Requires First Aid
(N)" / "Requires Level N" line; Minor Healing Potion has no such line, so level 1). That the game applies
those requirements on Forever as the tooltip says is not seen in game, nor is the Settings row's layout. That
"most people keep at least 1 stack" is the operator's judgement; nothing here is measured. A bandage or
potion Forever adds under a new ID is not in the tables (README "Beta unknowns"), and the battleground
bandages are left out.

## 12. Hand down bags (2026-12-06)

The case: the operator: "lets add a feature to automatically route bags to alts when they're no longer bigger
than any used locally. include bank bags". Before, a bag lying in the bags was valued like any item: the
auction house when it pays, else the vendor, or the bank alt with no price; so a 14-slot bag worth listing was
mailed off for sale by a character carrying 6-slot bags, and a spare one never reached an alt that could use it.

The rule: a spare plain bag (item class Container, subclass Bag; not a quiver, a soul, herb or enchanting bag)
is compared with the bags the character uses: the four bag slots it carries and the bag slots it bought in its
bank, an empty slot counting as 0, a quiver or a profession bag in a slot never compared. Bigger than the
smallest of them: it stays. No bigger than any: it goes to an alt that could use it. No alt: the rule it had.

Picks (operator, 2026-12-06), each with the numbers for the case put to them:

- **Which alt: the highest level first.** A spare 8-slot bag; Bob (level 40) carries 8/6/6/empty; Cid (level
  52) carries 10/10/8/8 with a 6-slot bag in the bank. Picked: the highest-level alt that can use it at all,
  however small the gain: Cid (+2 slots, in the bank). Not picked: the biggest gain (Bob, +8, the
  recommendation); the bank alt first, then the biggest gain.
- **Priced bags: to the alt, any price.** A 14-slot bag at 1g 50s and a 16-slot at 8g, an alt could use
  either: both go to the alt, like a profession binding's materials with no cap; the row's switch puts one
  back on its own rule (the auction house) for the visit. Not picked: the auction house wins (only a bag the
  rule wouldn't list goes to an alt); to the alt under a 1g cap.
- **Bigger than one used here: it stays.** A 12-slot bag while carrying 14/14/12/10: kept in the bags,
  "bigger than your 10-slot bag", no bag tag, before any binding; one spare per slot it beats (of two spare
  12s, one stays and the other is handed down); no hard keep. Not picked: as before (the price rule).
- **The bank not seen: it stays until it is.** Bank bags can only be read at the bank. Until the character's
  bank has been opened once with this version, a spare no bigger than a carried bag stays, "open your bank
  once so Mailworthy knows its bags". Not picked: only the carried bags count until then (the bag is handed
  down at once; one the bank could have used may go); no hand-down until then, the price rule meanwhile.
  **Changed on 2026-12-26 to that second option**: "currently the bags will stay on your current character until
  the bank is opened. this should be default instead to mail them away as long as the current inventory doesnt
  need them. if the bank is opened later and bags are needed we can mail them back". A spare 8-slot bag while
  carrying 14/14/12/10, the bank never seen: handed to the alt with a 6-slot bag at once. When the bank turns out
  to hold a 6-slot bag, the alt's own scan hands the 8 back, if it is still a spare there; one the alt put on
  stays with it. One no alt could use follows the price rule from the start, so it can be sold before the bank
  is seen.
- **The name: "Hand down bags"**, a Settings toggle, each character's own, on by default. Not picked:
  "Outgrown bags to alts" (the recommendation), "Spare bags to alts".

Mine, following the picks: the biggest spares are placed first (the best bag gets the first slot it beats),
and each spare placed takes its slot, here and on the alt, so the next is compared with it; a tie between a
carried bag and a bank bag is the carried one's, and between two alts of one level the name's. An alt is a
recipient only once its bags are recorded (it logged in with this version) and it is on this realm and
faction; its bank's bags count once it has opened its bank, and are left out, not guessed, before. What an
alt already has counts as its own: the spare bags lying in its bags, and every plain bag this account mailed
it, by any route, until it takes it out of the mail (30 days at most; with the mail ledger and the auction
history both switched off no take is seen, and a mailbox visit stands for it), so two spares never go for one
slot; the bag a new one would replace is
not counted as a spare of the alt's. The keep sits after the hard keeps, the pins and the profession, class
and best keeps; a locked, pinned or soulbound bag, one whose price call failed and one Return to sender has a
claim on this visit are outside the rule and keep the place they had (they don't take a slot in the count
either). A bag whose size the client hasn't loaded stays as item data not loaded. The row's switch has the
alt after the bindings, by its first name: Me puts a handed-down bag back on its own rule for the visit, and
on a bag that stays the alt's segment sends it, offered only for a slot of the alt's that no handed-down bag
and no other kept bag's offer took; each row of a split group keeps its own pick. The row reuses the binding chip, "to <name>" in F's colour
(one name for each thing: mail to a player), and the mail's subject is "Mailworthy: a bigger bag for you".
The bank alt hands down and is handed to like any character; the account bank's bags are not compared. With
no bag sizes from the game, or on a client that can't read a bag's tooltip, the rule is off and a bag follows
the rule it had.

What it rests on: that Forever's bank holds a player's bags in the tabs after the first, and the calls that
give their sizes, are read in Blizzard's source (Camelot/BankFrame.lua, BankDocumentation.lua, 2026-12-06),
not seen in game; a tab list that is empty, or shorter than the game's count of bought tabs, is taken as not
arrived yet (the bank stays not seen), while a client without those calls counts as a bank with no bag slots
(else every bag would wait for a bank that can never be read); a bag's slot count is the tooltip's "N Slot Bag" line, as the payback ideas read it since
2026-11-22. Which alt should get a bag and whether an alt's upgrade beats a sale are the operator's judgement;
nothing here is measured. README "Beta unknowns" lists what to check in game.

## 13. The minimum deposit is 1c again (2026-12-09)

Operator, 2026-12-09: "do we still have a fixed 1s ah value for all timeslots? check blueposts but that is
not the current ah setting as of now". It did: `Valuation.MIN_DEPOSIT` was 100, per listing, for 2h, 8h
and 24h alike, from a player's report of 2026-11-07.

**What Blizzard changed** (read on news sites that quote the notes, not in the game): the hotfix notes of
2026-11-10 say "Adjusted the minimum deposit amount to 1 copper (was 1 silver)"; the change was pulled
from that hotfix and went live with the weekly maintenance of 2026-11-17 (US; 11-18 EU). Nothing found
after it changes the deposit again, and nothing says the formula changed: 5% of the vendor value per 2
hours listed, as measured on the beta (2026-10-13), so the listing length counts again for a cheap item.
Whether the 1c is per auction or per stack is not said; it is counted per bag stack as before, which at
1c makes no difference worth a verdict.

**What it changes**: `MIN_DEPOSIT = 1`. Only items whose 24h deposit, floor(vendor value of the lot x 5%)
x 12, was under 1s per stack: a lot a vendor buys for less than 1s 80c per stack. Their deposit was
counted at 1s (50c with the usual half), and is now their own. Minimum gain 1s and 25%, postage 30c:

| Lot | Vendor | Auction | Deposit before, counted | Now, counted | Gain before | Now |
|---|---|---|---|---|---|---|
| 10 of a 4c food at 22c | 40c | 2s 9c after the cut | 1s, 50c | 24c, 12c | +89c, V | +1s 27c, AH |
| 25 Copper Ore (2 stacks) at 50c | 1s 25c | 11s 87c | 2s, 1s | 72c, 36c | +9s 2c, AH | +9s 66c, AH |
| 20 Linen Cloth at 40c | 2s | 7s 60c | 1s 20c, 60c | the same | +4s 70c | the same |
| 1 item no vendor buys, at 7s | 0 | 6s 65c | 1s, 50c | 1c, 0 | +5s 85c | +6s 35c |

It only ever raises what a cheap lot is worth at the auction house, by at most 50c a stack with the usual
half (1s a stack where the deposit counts whole: a glut, a long shot's loss). Rests on: the notes as
quoted by Wowhead, PC Games and others (read in a source); the formula under the minimum (measured on the
beta); not measured in game since the change (README "Beta unknowns").

## 14. Send food to who eats it (2026-12-09)

The case: the operator, with two foods in the bags of one character: "add food based routing. I.e this fishing
food should go to my highest level fishing alt or friend binding." and "Stamina food can go to anyone, but
priority on prot tanks". The foods: 10 Bristle Whisker Catfish (8 Fishing Skill, level 15; vendor 4c, auction
22c, 5 days old) and 2 Soothing Turtle Bisque (5 Stamina, level 15; vendor 3s, auction 3s 29c). Before, no rule
looked at what a food does: the catfish went to the bank alt for the auction house (+1s 27c at a 1c minimum
deposit; kept for the vendor, +89c, at the 1s one) and the Bisque stayed for the vendor (6s; 4s 15c net at
auction). A first sheet (Fishing and Stamina food only, a switch reading "Me | Fisheralt") got: "I want to
expand this though instead of just for fishing and stamina food. I want each category of food to be routed to
the optimal alt. Additionally, the me/fisheralt me/tankalt buttons should instead just be consistent with the
existing ui options we already have. Me/Friend/Guild", and "do some research and find key words".

The key words: every buffed food's "Use:" text ends with one sentence, "... you will become well fed and gain
8 Fishing Skill for 15 min. Additionally, experience gained from kills is increased by 5%." The words between
the number and "for 15 min" are the food's kind. 118 buffed foods, 12 kinds: Stamina 24, Intellect 17, Strength
15, Agility 14, Spell Damage 9, Attack Power 7, Healing Power 6 (and one "Healing done"), Fishing Skill 6,
Spirit 6, Critical Strike chance 2, Armor 1, Herbalism skill 1; 5 foods name two stats, 2 a zone's movement
speed, 2 are feasts.

Picks (operator, 2026-12-09: "All As, build it", on `media/food-routing-prototype.html`):

- **1A Which foods: every buffed food, by its key words.** Zone-only speed foods and the feasts follow the
  rule they had, as does a food whose words aren't known. Not picked: plain food and water too (much more mail
  for a few copper each).
- **2A How alts get it: with no press**, like Hand down bags, worked out at each scan and shown before Send.
  An alt counts once it has logged in with this version. Not picked: bindings suggested at login.
- **3A Which of several: fit first, then the lowest level that can eat it** (food comes in steps, level 1, 5,
  15, 25, 35, 45, 55, and a higher character has a stronger one); a skill food by the highest skill. The 5
  Stamina Bisque goes to a level 22 tank, not a level 48 one, who can eat 20 Stamina. Not picked: the highest
  level (as Hand down bags); this character whenever it fits.
- **4A A tank, a healer, a caster: class, then the talent tree with the most points**, recorded at each login.
  Warrior: Protection tank, else Strength. Paladin: Protection tank, Holy healer, else Strength. Rogue, hunter:
  Agility. Priest: Shadow caster, else healer. Shaman: Enhancement Strength, Elemental caster, Restoration
  healer. Druid: Feral Agility (a tank only with no other), Balance caster, Restoration healer. Mage, warlock:
  caster. No points spent: the class's first. Not picked: class only (a Fury warrior gets Stamina food); a
  role switch per character.
- **5A Friends: a Food binding**, one row in Mail routing that asks what the player eats: Tank, Strength,
  Agility, Caster, Healer, Fishing, Herbalism food. A friend's talents and skill can't be known, so the
  binding says it. Order: this character, the account's characters, then the player's bindings. Not picked: a
  friend's binding before the account's own characters; no friend bindings.
- **6A Guild: not in this build.** A guild food rule changes what guild members' Mailworthys send each other
  (an older one drops a template with a rule it doesn't know): its own sheet and PR.
- **7A Price: like a profession's materials.** To the account's own characters whatever the price (the
  catfish, +1s 27c at auction, goes to the fisher); to a friend under the binding's cap. Not picked: price
  rules first (the catfish is auctioned, the Bisque goes to the tank).
- **8A Words:** "Send food to who eats it"; "Fishing food: Fisheralt has your highest Fishing (225)",
  "Stamina food: Tankalt is your Protection warrior", "your Protection warrior eats it".

Mine, following the picks: which kind goes to which role (Stamina and Armor: tank; Strength; Agility; attack
power and critical strike: Strength or Agility; spell damage: caster; Intellect: caster, then healer; Spirit:
healer, then caster; healing: healer); a food naming several stats goes by the first ("25 Strength and 10
Stamina": Strength), and one naming an attack and a spell bonus is a feast (not routed); this character is in
the running like any other and wins a tie, so a food it is the best for stays, with no tag, before any binding
(a character that fits keeps its food rather than auctioning it: the Settings switch, a bank pin or the row's
switch are the ways out). "Stamina food can go to anyone": with no tank, a Tank food binding's player first,
then any of the account's characters by the same lowest level, this one included. The bank alt is never a
food's recipient (a level 1 bank alt would be the lowest level for every starter food) and the switch starts
off there, as Keep my best bandage and potions does. Two food bindings that both take a food (Intellect: a
Caster food and a Healer food binding): the one whose kind of eater comes first for it. The seven kinds of
eater are rows of the step that already lists what a player can get, the likely one lit from the class, not a
seven-segment switch (it doesn't fit the window). The row's switch reads Me | Friend | Guild as for any
binding: one of the account's characters is "Friend", as it already is when a saved binding names it; the
name is on the "To:" line, the chip and the switch's tooltip.

What it rests on. Read: the sentence and the key words, in Forever's own item text as Wowhead's tooltip data
gives it (18 foods fetched 2026-12-09 in English; 13 in German, French, Spanish, Portuguese and Russian, the
words written as those texts have them); the counts, from MaxDPS's list built from the game files of the same
day; that tanks eat Stamina and Armor, Strength and Agility classes their stat, casters spell damage and
Intellect, healers healing and Spirit, agrees with Method's and Rankedboost's "best food by role" tables; the
talents call, in Blizzard's Forever source. Judgement: the class and tree to role table, the lowest-level
rule, and that an alt's meal beats a sale. Measured: nothing; not seen in game (README "Beta unknowns").

## 15. Guild rules for food and potions (2026-12-10)

The question (operator, 2026-12-10, on `media/guild-food-prototype.html`, after "Yes, draft it" to a sheet
for the food routing sheet's pick 6A): "As but also i want to factor in the other consumes we've already
mapped as binding options with this update. the health/mana pots dont have guild equivalents". So: every A,
and the Healing potions and Mana potions bindings become guild rules in the same build.

The picks, with the two foods that raised food routing (10 Bristle Whisker Catfish: vendor 4c each, auction
22c each, +1s 27c at the auction house; Soothing Turtle Bisque x2: vendor 3s each, 4s 15c net at auction),
on a member with no tank and no fisher of their own:

- **1A One player per kind**: the seven kinds of eater a Food binding has, and (the operator's addition) the
  two kinds of potion. Not picked: up to three players per kind with the lowest level first (1B), one
  quartermaster for all food (1C).
- **2A The guild's tank before the account's non-tanks** for Stamina and Armor food, as a friend's Tank food
  binding already is. Not picked: any of your characters first (2B: the Bisque stays whatever the tank's
  level).
- **3A By the member's level in the roster**: old enough to eat it, and less than 20 levels past it; Fishing
  and Herbalism food: old enough is enough; a level the roster doesn't give: nothing. The Bisque (level 15):
  to a level 22 tank, not to a level 60 one. Not picked: old enough only (3B: the level 60 tank gets every
  Stamina food in the guild), a stepper per rule (3C).
- **4A The rule's cap** (10s each until the guild master changes it): the catfish at 22c goes to the guild's
  fisher. Not picked: only what you wouldn't auction (4B: the catfish is auctioned).
- **5A Under "Guild rules: on"**, with the chat line that names every rule. Not picked: a second switch.
- **6A Counted for the guild** like materials; the exported template lists profession rules only.
- **7A Words**: "Tank food to Tessa"; the row "Stamina food: the guild's Tank food rule"; the window "Guild
  rules".

For potions too: the 20 levels of 3A. The sheet's numbers were food's, so it was asked after the build
("Should guild potion rules use the same 20-level rule as food?") with the numbers below; the operator,
2026-12-10: "Yes, keep 20 levels".
With Classic's potion levels (healing 1, 3, 12, 21, 35, 45; mana 5, 14, 22, 31, 41, 49) a level 60 member
gets Major Healing (45), Superior Mana (41) and Major Mana (49) by the rule, not Superior Healing (35); a
level 30 member gets Healing (12) and Greater Healing (21), Lesser Mana (14) and Mana (22). The other
reading, old enough only, would mail a level 60 healer every healing potion in the guild. It is one number
(`Routes.GUILD_SPAN`) and a row's Guild sends what it leaves off. A mana potion for a member whose class the
roster doesn't give: not sent (it can't be checked), where a friend's binding with no class known takes it.

What the order is, and why nothing else moved: this account's characters (a food one of them is best for),
the best potion this character can use, the player's own bindings, then the guild's rule (the operator's
"me first, then friends, then the guild" of 2026-11-14). One thing changed for a Food binding too: of an own
binding and a guild rule for the same food the own one goes first even when the guild's kind of eater fits
the food better (before, with no guild food rules, only the best-fitting kind was kept).

What it rests on. Read in the code: `Guild.DecodePart` refuses a rule whose skill line isn't a crafting
profession and a ninth rule, so a food rule inside `T2` would cost a member on an older Mailworthy the whole
template (hence `C2`); the roster's `level` and `classID`, which `Routes.Candidates` already reads for the
Add a binding list. Carried over from section 14: that food comes in steps of ten levels (MaxDPS's list).
Judgement: 20 levels ("two steps"), one player per kind, no level rule for skill food, the same 20 for
potions. Measured: nothing; not seen in game (README "Beta unknowns").

## 16. A kept material and the auction house: a third place on the row, and price spikes (2026-12-10)

Operator: "my druid is a skinner and a leatherworker, so the addon correctly identifies items related to
leatherworking as BH (bank here), but recently the price of light leather spiked on the AH and was selling
for 20s a stack, i would like mailworthy to pick up on that spike and recommend selling at those prices. I
think what happened though is that mailworthy is looking at the individual price of each light leather
piece ... I saw it showed BH and there wasnt an easy way to override that and send it to auction".

What the rule did, run on the case (20 Light Leather, 15c each at a vendor, about 22c at auction, 1s at
the last scan; `spec/kept_auction_spec.lua` holds the numbers):

| Who holds it | History | Verdict before |
|---|---|---|
| a leatherworker under skill 135 | any | BH. The price was never read: the profession keep comes first |
| the same, "Sell what I gather" on | 1s today, 22c the four days before | V, "not worth it": valued at the 3-day median |
| the same | 1s today and yesterday | AH, +14s 80c |
| the same | 3s today (13 times) | AH, a long shot |
| no profession, 3 pieces | settled at 1s | AH. Only a single piece fails |

So the guess (one piece priced alone) was not the cause: the rule values the whole count. Two other things
were: a kept material never read the price, and a spike's first scanned day is valued at the median.

Options and picks are on `media/route-override-prototype.html`. Picked: **1A** (Here | Alt | AH on a kept
row, AH for the visit), **2B** ("it moves by itself") and **3A** (the bar). Built:

- `Valuation.Spike`: the last scan (today's or yesterday's) at least twice the usual price
  (`Valuation.UnitPrice`: the 3-day median, TradeSkillMaster's market value when lower), and

      over = sale after the cut - deposit counted - postage - usual price x count

  at least `Valuation.Threshold` of the buy-back cost (1s and 25%). For a material you keep the vendor is the
  wrong yardstick: selling it means buying it back, so the gain is counted against that. On the case: 19s 00c
  - 90c - 30c - 4s 40c = **+13s 40c**. At 44c (twice): +2s 76c, it moves. At 35c (1.6 times): +1s 05c, it
  doesn't. Never in a glut, after a failed price call, or with one scanned day alone (nothing to call usual).
  This account's own auctions of the item (section 9) lower it as they lower any auction verdict: from 3
  finished auctions that sold less often than the starting guess, the sale and the deposit are weighed by
  that chance (0 sold of 30: no spike; 1 of 4: still one, at a lower figure; 5 of 6: the rule's own figure).
- A material a profession keeps (Here or Alt) goes to the bank alt for the auction house while that holds,
  with no press: the one exception to "me first" (AGENTS.md "Safety"). Never to a binding, never a bank-here
  pin, a class skill's item or a reagent. Here or Alt pressed on its row is remembered and holds it.

What it rests on: the formula's parts (cut, deposit, postage) are the rule's own, measured before; **twice**
and counting against the usual price are judgement, nothing measured. Auctionator's last scan is the lowest
buyout it saw, so a spike can be a few units left after a buyout: the operator's remark on pick 4 ("the
volume that the leather is selling at speaks a lot more about the ability to sell") is about exactly that,
and pick 4 (how a commodity's first-day price is counted: 4C, 4D or 4E on the sheet) is **open**. Whatever
is picked there is meant to feed this bar too.

Chosen while building, not picked by the operator, each said in the PR: AH is the last place on the switch
(after a friend's binding and a guild rule); the switch has five segments (it had four) so none stands for
two places on a row with all five; the row's chip for a spike reads "AH spike".

## 17. A commodity's price by depth (2026-12-10)

Pick 4 of `media/route-override-prototype.html`, on a first-day spike of something the character doesn't
keep (section 16's second row: "not worth it" at the 3-day median). The sheet offered the rule as it was
with the price shown (4A) or a looser long shot (4B). The operator took neither: "this is a little trickier
with a commodity like leather. the longshot rule moreso applies to a piece of gear that might or might not
sell. the price of a commodity like leather is a lot more solid and doesnt swing around like a random piece
of gear would. the volume that the leather is selling at speaks a lot more about the ability to sell."

Three rules were then put with numbers on the same case (20 Light Leather, usual 22c, last scan 1s):

| Units listed | Before | 4C: deep market only (10x ours) | 4D: by depth | 4E: always the last scan |
|---|---|---|---|---|
| 5 | V | V | AH at 30c, +1s 50c | AH, +14s 80c |
| 40 | V | V | AH at 60c, +7s 20c | AH, +14s 80c |
| 400 | V | AH, +14s 80c | AH at 93c, +13s 47c | AH, +14s 80c |

Picked: **4D** ("4D: by depth"). Built as `Valuation.DepthPrice`, inside `Valuation.UnitPrice`:

    counted = usual x (last / usual) ^ (listed / (listed + count))

for a trade good (item class 7) whose last scan, today's or yesterday's, is above its usual price (the
3-day median, or TradeSkillMaster's market value when lower), with `listed` the units the price source
counted and `count` ours. It is the long shot's own depth step (7.5, part 4) without the chance taken off:
a commodity sells at the market's price, so the question is only whether the last scan is the market. The
long shot no longer runs for an item priced this way (it would be the same price with a chance off it).

- One price for the item: the verdict, a binding's cap (`Routes.Units`) and the spike bar of section 16 all
  read it. For the spike that means 5 units left at 1s (30c, 1.4 times usual) move nothing, 40 listed move
  it at 60c (+5s 80c over buying back), 400 at 93c (+12s 07c).
- With no count of units listed (TradeSkillMaster alone gives none) nothing changes: the median for the
  verdict, the last scan for the spike bar as pick 3A was built.
- Never in a glut (valued at the floor, for every caller: `DepthPrice` asks `Liquidity` itself), never above
  the last scan, never under the usual price.
- A count is no count (`Valuation.Listed`) when it is 0 (an item with a price had at least one unit listed:
  the count wasn't taken), not a finite number, or of another day than the price (`price.availableDay`
  against `price.day`: Auctionator's newest history row can be older than the scan its price is from).
- It can count a trade good above TradeSkillMaster's market value, which until now capped every price:
  that value is a 14-day weighted average and would hold a real first-day move down like the median does.
  Put to the operator as its own question ("Should a trade good's depth price be allowed above
  TradeSkillMaster's market value?"), 2026-12-10: "Yes, allow it".

What it rests on: the formula is section 7.5's (judgement, from sell-through against price). Auctionator's
`available` for a day is the **highest** count it saw that day (7.6), so after a buyout later the same day
it overstates the depth and the price counts higher than it should: the cost of that is the postage of a
lot that comes back valued at the usual price. Nothing measured.

## 18. Banking on the alt what a binding keeps for this character (2026-12-28)

Operator, with Bolt of Woolen Cloth in the bags of a character a First Aid binding names: "i tried to send items
that marked for my local character to BH and i want to bank them on my bank alt but i see this. it works for items
that are marked for AH. it should work for any item i want to Bank".

Until then nothing mailed an item past a binding naming this character (section 4's Alt, 2026-11-21; the board's
moves, 2026-12-24). The reason was a loop, not a price: on the bank alt the same binding mailed the item straight
back, 30c a stack each way for nothing. Since 2026-12-23 the bank alt holds what a character banked there, before its
own bindings (`Held.lua`), so the loop is gone and the limit with it:

- to the bank alt **to be banked** (the row's Alt, saved or not; the lower half of its board): allowed;
- to the bank alt **to be sold** (the row's AH, the upper half), or to another player: refused as before. An item
  to be sold isn't held there, so the loop would be back.

The same day, with Rough Stone in hand and the upper half red ("Not here: Blacksmithing materials are for this
character"): "why am i still getting blocked from recategorizing an item? If im dragging it to a column please dont
block me". So on the Leather board the second line is gone too: where the player puts an item, it goes. For the same loop
the bank alt now remembers what was sent **to be sold** (`Held.lua`, `sale`) and keeps it for the auction house before
its bindings. It is a count, for 30 days (judgement: as long as an auction's outcome counts, section 7.5), less what an
auction sold or was mailed on. The list's own switch (the row's AH) keeps its limit.

With `/mw feature held` off nothing is held, and the loop is what the player gets. That is said in AGENTS.md rather
than guarded: the switch is off only by hand, and both mails are previewed.

Rests on: `Held.Stores` and the bank alt's scan order, read in the code and run end to end in
`spec/critical_path_spec.lua` (mailed, held, not mailed back, returned by Send back; to be sold: kept for the auction
house, not mailed back). Not seen in game.
