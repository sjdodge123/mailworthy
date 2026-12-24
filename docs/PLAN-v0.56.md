# Plan: v0.56.0 (bindings, alts, storage, materials)

Written 2026-12-23 against `origin/main` a6d9bef (v0.55.1; 1,887 specs pass, luacheck clean).
Not started. Delete this file in the release PR.

## The operator's picks (2026-12-23)

| Question | Pick |
| --- | --- |
| Several alts share a profession | **Highest skill first**, between this account's own alts only |
| Stored items on the alt | **Held list + Send back** |
| A profession at skill 25 or below, switch never set | **Ask once at the mailbox** |
| Autonomy | **Merge each PR as built, then tag v0.56.0** (public CurseForge release) |

Already shipped, nothing to build: a Here / Alt / Off switch per profession (v0.47.0), and mailing a
bank-here item to the bank alt from its row (v0.45.0; remembered per item since v0.47.0).

## PRs, in order

They share `Routes.lua` and `Bags.lua`, so they go one at a time, each branched from fresh `origin/main`.

### 1. Binding limit
- `Routes.MAX` 12 -> 100 per scope. No reason for 12 is recorded in the code or docs; the lists already page.
  100 stays as a guard against a damaged save.
- At the limit, say the number and what to do, in place of "too many bindings".
- Specs that fill the list to `Routes.MAX` build names with `string.char(64 + i)`: give them names that work to 100.

### 2. Alts with the same profession
- Suggested bindings lists every alt with the profession, also once one is bound (`Routes.AltCrafters`: `taken`);
  Bind all binds every row, not only the best (`Routes.BestCrafters`).
- Order: among this account's own alts bound for the **same profession**, the highest skill that still needs
  the material. Friends, guild rules and two different professions (Blacksmithing / Engineering) keep
  "lowest skill first".
- A plain pairwise rule would loop (own 110 before own 34, own 34 before a friend's 60, the friend's 60 before own 110).
  So the own alts of one profession compete as one group, placed by their lowest skill as today; the highest
  in the group gets the mail. Whether a friend or an alt gets a material does not change.
- Example, linen (Tailoring is done with it at 115): alts at 34 and 110 -> the 110 alt until 115, then the 34 alt.
- Critical path: two own tailors; the first passes the material; a friend between them; preview equals sent.

### 3. Ask once about a barely trained profession
- At the mailbox, one line per profession at skill 25 or below whose switch was never set, only when it is
  keeping something in the bags: "First Aid is at 5. Leveling it here?" with Here / Alt / Off.
- Any answer saves the switch, so it is never asked again. Nothing changes until it is answered.
- Reuses the segmented switch and `Config.SetProfessionMode`. Feature switch; D-pad walk added.

### 4. Held for a character, and Send back
- When Mailworthy mails BA items (a profession on Alt, a row's Alt, a BA pin), it records item, count and owner per
  realm and faction, in its own SavedVariables field (the ledger's log is pruned at 2,000 entries).
- On the bank alt those stacks stay: "held for <name>", before its price rules and bindings, never tagged AH.
  The row's switch releases one to its normal rule.
- **Send back** at the mailbox, off at every visit: previews held stacks to their owner ("To:" line and chip); only Send
  mails them. Whole stacks, never more than recorded; hard keeps, the 5s reserve and the slot re-check all apply.
- Return to sender counts against the same record, so nothing is owed twice.
- Limits: only items in the bags (not the alt's bank); only mail sent from this version on; only alts on the same
  WoW account. Otherwise Return to sender works as before.
- New way to mail: AGENTS.md Safety bullet, critical-path cases (mouse, controller, locked, off, a second owner,
  more in the bags than recorded), ARCHITECTURE.md, feature switch.

### 5. Material lists
- The table was built from client 1.60.1.70790; the installed client is 1.60.1.71542.
- Evidence so far: 8 profession windows read in game, 0 materials wrongly called done. No Engineering or Alchemy
  read, and that check can't find a material kept too long or one missing from the lists.
- Diff every profession's recipes against current sources. Change a row only when two sources agree, or one source and
  an in-game read. Edit `tools/tiers/data.py`, rebuild, list each change (old -> new, source) in the PR.
- If no source has data newer than 70790, change nothing and say so.

### 6. Release
- README (features, "Beta unknowns" with what to check in game), CurseForge description, HANDOFF; delete this file.
- Tag `v0.56.0` on green `main`, watch `release.yml`, report the CurseForge upload line.

## Gate for every PR
1. A failing spec first, then the change. No critical-path assertion is loosened. PR 2 changes a rule on purpose: any
   assertion it alters is named in the PR.
2. The full `busted --lua=luajit` suite, split into parallel parts by file (about 5 minutes in one go), and `luacheck .`.
3. `docs/ARCHITECTURE.md` updated where AGENTS.md asks for it.
4. Codex review of the diff; each real finding fixed with a spec.
5. PR opened, CI green (`critical-path`, `controller`, `lua`, `package`), still `OPEN`, then merged.

## When the run stops and asks
- A choice about what is mailed, or a player-facing label, that the picks above don't settle.
- A critical-path failure that only a weaker assertion would fix.
- Codex can't run, or CI fails for a reason outside the change.
- Before any second tag: v0.56.0 is the only one approved. A published file is fixed by a new release.

Not covered by any of this: nobody will have seen the new windows in game before the public release. The specs run
against a stub of the game.
