# The Leather board (beta)

One board per person and place in place of the mailbox window's two lists: what goes to whom is where it
sits, a click locks an item, and an item is moved by dragging it (mouse) or with a button (controller).
Designed with the operator 2026-12-23 / 24 over seven passes of a mockup (kept out of the repository: it
holds Blizzard's art). This file is the build plan and the rules it changes.

All four stages are built (2026-12-26; the operator: "it needs to be feature complete", to judge whether it can
replace the list), at the mailbox, the vendor and the bank. Stage 1 was `v0.57.0-beta1`; the rest is not seen in game.

Switch: `/mw feature leatherBoard` (needs a /reload). **On by default only in an alpha or beta build**
(`Features`: the packager's version has "alpha" or "beta" in it), off in a release until the board is
finished. With it on, **List** on the board opens today's window in its place and **Board** on that window
goes back, with the mouse and with a controller; the choice is remembered (`MailworthyDB.mailView`).

## How it is built

The board is a second face of the mail window (`MailWindow.lua`), not a second window:

- The frame, opening by itself, folding, the tab watcher, `UI.Refresh`, `UI.Send`, `UI.Changed` ("what was
  previewed is what is sent"), `Mailer` and every check right before a mail goes are the ones in use today.
- With the switch on, today's widgets sit in a container of their own (`S.body`) that the board hides. They are
  still filled at every refresh, so the texts the board shows (the total, the fees, the receipt) are theirs.
- `BoardModel.lua` is pure: a scan in, boards, cards, shelves and their places out. `Board.lua` draws it.
  `Moves.lua` holds the one-time moves; `Bags.Evaluate` applies them like a row's pick.
- There is one board, and three windows it can stand in (`Board.AddHost`): the mail window, the vendor dock and the bank
  dock (`BoardDocks.lua`). It moves into the one that opens, and back into one still open when that closes. What is sold
  or banked, and every check before it, stays `Vendor.lua`'s and `BankDock.lua`'s.
- A file for each thing it does: `BoardCarry` (an item in hand), `BoardSelect` (several), `BoardAlways` (Always, the rest
  of a kind, the question), `BoardNotes` (the line at the top), `BoardPop` (the cog's panel, Ideas), `BoardOpen` (one board
  large, two side by side), `BoardFly` (what moves).

## Rules it changes (operator, 2026-12-24)

| Today | On the board | The operator's words |
|---|---|---|
| A row's switch offers only the bindings that take the item | An item can be sent **once** to anyone who has a board (this account's characters here, the players with a binding or a guild rule in force, a player this account owes), a player skipped this visit left out | "if i wanted to send swifthistle to bob this turn why is it stopping me from doing so?", "i just want to to show as a temp 1 time send" |
| Here and Alt pressed on a row are remembered | A move lasts **this visit** (to the vendor or the bank: until the item leaves the bags, or until logout), unless **Always** is pressed | "why by default does it change my routing rules. i think this conflicts with the design of 'do once'" |
| A pick never goes past a pin | A move goes past a pin for that visit; the pin itself stays | the same: one move, one visit |
| Bank items go to the bank alt one by one, or a profession's switch | **All 5 to <bank alt>** on the Bank shelf: this visit, one Undo, no rule and no question after it | 2026-12-28: "I want a clean way to shift all of the BH items to BA", "one visit, and i still want to be able to drag and drop in the bottom portion of the bank alt column" |
| Nothing is learned | After the same move on 3 visits, one question. Never a rule by itself (**stage 3**) | "can it learn over time with patterns?", "Yes, three" |

**No rule of Mailworthy's own holds a move** (operator, 2026-12-28: "why am i still getting blocked from recategorizing an
item? If im dragging it to a column please dont block me"): it goes past a binding naming this character, a failed price
call, no price source, who mailed the item here and who it is held for. What a move never does, as today: go past a hard
keep (locked, quest, conjured, in use, tool, ammo), item data not loaded or Return to sender; to the vendor,
when no vendor buys it. A soulbound item goes by no mail, but between the vendor, the bank and Your bags like any item
(operator, 2026-12-29: "I should still be able to move them from vendor to bank or my bags"); until then every move of
one was refused. On the bank alt a moved item stays what it was put down as: banked, held for its character; to be
sold, for the auction house (`Held.lua`). Nor does a move go to a name
that isn't on the list above (it is checked again at every scan, the one Send makes included); go to the bank
alt while there is none, it is skipped, or it is this character. A move is made only by the player, shown in the
preview like any recipient, and sent only by Send.

**An item's tooltip never covers the board** (operator, 2026-12-29: "The tooltips make it hard to see my items"): it stands
beside the window, and so do the game's "Equipped" comparisons, which the game itself puts on the side of the tooltip with
more screen, over the board. A comparison with no room beside the window isn't shown (`MailWindow.TipPlaces`).

**The bank alt's bank, by character** (operator, 2026-12-29: "I want a Bank Alt column on the bank screen for my alt looking
at the bank. So i can see what is currently stored in my bank for each character and have a button to mark to send back +
extract"; built the same day, `Stored.lua`, `BoardStored.lua`). One column, **In this bank**, right of the bank's own board, a
section per character, "Not from your characters" last. Where the design had a choice, it is this:

- Whose an item is: what is held for a character first (`Held.lua`), then what the mail log says they mailed here and didn't get
  back. The game doesn't say who an item came from, so one with neither has no name and only **Take out**.
- **Send back** is the two things asked for in one press: out of the bank, and marked. The mark is a one-time move like any on
  the board (AGENTS: shown in the preview, sent only by Send, over when the mailbox closes); what was only in the mail log is
  held for that character from then on, so a mailbox closed without Send loses nothing.
- Never merged onto a stack in the bags, never more than their share of a stack: it is split.
- Not a place to drop things: what goes into the bank goes on the bank's own board. The list view doesn't have the column.
- The window gets wider for it; where the screen has no room, the column stands under the bank's board, both of them shorter
  (`Model.StoredWidths`, `Model.StoredLayout`).
- The window opens by itself at the bank for this too, when something there is one of your characters'.

## Stages

1. **The mailbox board** (v0.57.0-beta1): boards and shelves, lock, move, one-time sends, Undo, Always where a rule
   for it exists today, Skip once, pages, Send / Stop, the total and the receipt; Square to pick an item up,
   Triangle to Send and back, Circle to put it back or close.
2. **Vendor and bank boards** (built), the bank alt's mailbox (Held, Release, Send back), L3 as designed. Questions,
   suggestions and price notices are answered on the board itself.
3. **The question after 3 visits** (built), a binding for a single item, "always sell this".
4. **Opening a board from its icon** (built), two side by side, picking several items (Shift, Ctrl, holding Cross),
   and the item flights.

Not built, of what the mockup showed: the total counting up mail by mail during a run (the boards count the mails), the
shake of a refused place and the opening of a board as animations.

## Open items of the design, settled 2026-12-24

- **Holding Cross.** Blizzard's own gamepad buttons are the click target of an override binding
  (`InputFunctionBinding.lua`: `SetOverrideBindingClick`, `RegisterForClicks`, `OnClick(self, mouseButton,
  down)`), exactly as `PadKey.lua`'s are, and get the press and the release; `IsKeyDown("PAD1")` says whether a
  pad button is still down (`HoldBindings.lua`, `GamepadMode.IsBindingDown`). So: the press starts a 0.35 s timer
  on an item, the release before it locks, the timer selects; the highlight moving or any other key cancels it; when a
  release never arrives, `IsKeyDown` at the timer decides. Other buttons keep acting on the press. Stage 4.
- **The bank's other problems** (combat, a bank that can't be used, an item it refuses): the reasons are
  `BankDock`'s own. A refused item stops the run, as today, and goes last on the next press, so it can't hold up
  the rest. Stage 2.
- **Speed.** Measured with the addon's own files on LuaJIT with its compiler off (no game calls behind them, so
  the game adds to it): 80 stacks, one bag read 2.3 ms, the list's redraw 0.4 ms, one lock 2.8 ms. A press may
  read the bags once, as a lock does today, so the rules stay in one place. Turning a page, picking something up and
  moving the highlight never do. Every frame is made at login and used again, at most 12 pictures move at once, and
  they are the game's own animations: no code runs per frame but while an item is in hand.
  Each redraw is timed and the slowest is in `/mw report`.

## Not known until it is seen in game

README.md "Beta unknowns", the Leather board rows.
