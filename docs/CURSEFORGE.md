# Putting Mailworthy on CurseForge

All paths below are in the **mailworthy** repo (LedgerLink has files with the
same names in its own `media/`). Releases already work the way LedgerLink's do: pushing a `v*` tag runs
`.github/workflows/release.yml`, and the BigWigs packager builds
`Mailworthy-<tag>-forever.zip` and attaches it to a GitHub release. The upload
to CurseForge starts as soon as the project exists, the `.toc` names its ID and
the repo has an API token.

## Assets (ready in this repo)

| What | File | Where it goes |
|---|---|---|
| Project avatar (400x400) | [media/logo-400.png](../media/logo-400.png) (512x512: [media/logo-512.png](../media/logo-512.png)) | CurseForge project avatar |
| In-game icon (AddOns list) | [Mailworthy/Textures/Icon.tga](../Mailworthy/Textures/Icon.tga) (64x64, uncompressed 32-bit) | shipped; `## IconTexture` in the `.toc` |
| Description (2026-12-29, for the Leather board) | [media/curseforge-description.html](../media/curseforge-description.html) | project description (paste into the editor's HTML/source view) |
| Gallery (redrawn 2026-12-29 for the Leather board; 1600x900, **upload in this order**, replacing every older image) | 1. [01-mailbox.png](../media/gallery/01-mailbox.png) (the board at the mailbox)<br>2. [10-move.png](../media/gallery/10-move.png) (moving an item: once, Undo, Always...)<br>3. [02-friends.png](../media/gallery/02-friends.png) (bindings, and what one player gets)<br>4. [08-routing.png](../media/gallery/08-routing.png) (a suggested crafter)<br>5. [09-vendor.png](../media/gallery/09-vendor.png) (the board at a merchant)<br>6. [06-bank.png](../media/gallery/06-bank.png) (the board at the bank)<br>7. [03-bank-alt.png](../media/gallery/03-bank-alt.png) (the bank alt: what it holds, tags, tooltip)<br>8. [05-guild-template.png](../media/gallery/05-guild-template.png) (guild rules)<br>9. [07-setup.png](../media/gallery/07-setup.png) (quick setup)<br>10. [04-settings.png](../media/gallery/04-settings.png) (settings, controller, the padlock) | project images / gallery |
| Icon source | [media/logo.svg](../media/logo.svg) | [tools/build-icons.sh](../tools/build-icons.sh) rebuilds the PNGs, the TGA and the screenshots |

**When to post the description and the gallery:** with the first plain `vX.Y.Z` release that has the Leather board
**on by default**, not before. Both show the board as what a player gets. Until `leatherBoard` in `Mailworthy/Core.lua`
is on in a plain release (now it is only in alpha and beta builds; `spec/board_spec.lua` checks that), a player would
open the mailbox and see the lists.

The gallery is drawn, not photographed: `media/gallery/*.html` + `gallery.css`, each window's layout and text captured
from the addon's own code under the specs' WoW stub (sample items, made-up names), the pictures Mailworthy's own
(`media/gallery/icons/`), none of the game's art. A file keeps its name when it is redrawn: the wiki shows them from `main`.

Short summary for the project card: **"One click at the mailbox sends everything
worth selling to your bank alt. Vendor the rest."**

Suggested categories: Auction & Economy, Mail, Bags & Inventory.

Dependencies: Auctionator, Siz DisenchantValue and Disenchantry are **optional**.
`.pkgmeta` (`optional-dependencies: auctionator, siz-disenchantvalue`) sets the
CurseForge relations on each upload; `## OptionalDeps: Auctionator, DisenchantValue,
Disenchantry` in the `.toc` makes them load first when installed. Disenchantry is not
in `.pkgmeta`: its CurseForge project went away
between v0.7.0 (2026-10-14, uploaded) and v0.8.0 (2026-10-20), and a relation slug
that doesn't exist makes CurseForge refuse the whole upload (error 1018; the GitHub
release still gets built). v0.8.0 and v0.9.0 never reached CurseForge for that reason.

## Steps

1. ~~Create the project~~ **Done:** project ID **1743661** (2026-10-13).
2. ~~Add the ID to the `.toc`~~ **Done:** `## X-Curse-Project-ID: 1743661` in
   `Mailworthy/Mailworthy.toc`.
3. ~~Add the API token~~ **Done:** `CF_API_KEY` is set (operator, 2026-10-13: every release goes to CurseForge).
   CurseForge: your account's API tokens page -> create a token, then:
   ```bash
   gh secret set CF_API_KEY --repo sjdodge123/mailworthy
   ```
   From then on every `v*` tag uploads there.
4. **Release tags:** plain `vX.Y.Z` (e.g. `v0.2.0`) upload as **release** files;
   `-alpha` / `-beta` tags would upload as alpha / beta files (not used any more).
   The packager picks the game version from `## Interface: 16001` (WoW Forever
   1.60.1) and the changelog from the commits since the previous tag.
5. CurseForge reviews new files before they show publicly
   (LedgerLink's took from minutes to a few hours).

## Toward v1.0

Releases go to CurseForge from v0.2.0 on. Before v1.0:

- [x] Phases 1-4c of `docs/PLAN.md`: prices + valuation, settings + bank alt picker,
      the real Mailworthy window (as in `media/ui-prototype.png`), sending, bank alt view.
- [x] Remove the self-test window, the Questions page, the attach / send tests and
      `/mw selftest` (`/mw report` instead); keep item locks (Alt+click, L3, window
      rows), the glow, the mail buttons and the Triangle binding.
- [x] Keep the blocked-action recorder, but quiet: one chat line per session.
- [x] Discovery session 2 passes: no blocked actions with mouse/keyboard or the
      controller (alpha4 and alpha5).
- [x] The description matches what shipped (`media/curseforge-description.html`, Phase 5).
- [ ] The v1.0 check passes (`docs/DISCOVERY-SESSION-2.md`).
- [ ] Tag `v1.0.0`.
