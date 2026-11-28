# RollRoster — Plan

How we get from an empty folder to the addon in [SPEC.md](SPEC.md). One commit per
milestone. Nothing is pushed anywhere without asking.

Status: **all milestones done.** Real rolls checked in a dungeon run on 2026-11-26.

## Decisions already made (say so if you disagree)

| Decision | Choice | Why |
|---|---|---|
| Target client | Forever only: `## Interface: 16001` | Verified from the install. No multi-flavor TOC until someone needs it. |
| Data source | Modern `C_LootHistory` first; chat parser only if the in-game check needs it | The API hands us everything already structured. |
| Libraries | None (no Ace3) | See SPEC section 6. |
| Disenchant | Not shown on the API path | The API has no such state on this client. |
| UI construction | Lua only, no XML | One language to learn; easier to read in a diff. |
| Getting files into the game | Copy script (`scripts/deploy.sh`), not a symlink | See "Dev workflow" below. |

## Files

```
wow-rollcall/
  RollRoster.toc
  Core.lua          addon table, events, saved variables, slash commands
  Tracker.lua       roll state and saved history
  Source.lua        real rolls from the loot history API (chat parser later, if needed)
  UI.lua            panel, cards, rows, fade, history view
  TestData.lua      /rr test scenarios
  scripts/deploy.sh copies the addon files into the game's AddOns folder
  docs/SPEC.md  docs/PLAN.md  docs/DEV.md
  README.md
  .gitignore
```

Load order in the TOC: `Core.lua`, `Tracker.lua`, `UI.lua`, `TestData.lua`, `Source.lua`. Each file
receives the shared addon table through `local addonName, ns = ...` (WoW passes every file
of an addon the same private table; that is how files share code without globals).

## Milestones

### M1 — Docs (this commit)
SPEC + PLAN. **Stop here until you OK them.**

### M2 — Skeleton
- `RollRoster.toc`, `Core.lua` with the event frame, `RollRosterDB` defaults, `/rollroster` + `/rr`.
- `scripts/deploy.sh` and `docs/DEV.md`.
- **Done when:** addon appears in the AddOns list, loads with no errors, `/rr` prints help.

### M3 — UI with fake data
- `Tracker.lua`: roll state store, `Tracker:Apply(roll)`, change callbacks.
- `UI.lua`: panel, card pool, row pool, winner highlight, result line.
- `TestData.lua`: the scenarios from SPEC section 7, played with `C_Timer`.
- **Done when:** every `/rr test` scenario looks right, including two cards at once and the
  25-player card.

### M4 — Real rolls
- History-API source: `LOOT_HISTORY_UPDATE_DROP` → `GetSortedInfoForDrop` → `Tracker:Apply`.
- Stack count from `START_LOOT_ROLL`.
- Secret-value guard on everything read from the game.
- `/rr debug` prints raw drop info.
- **Done when:** one real dungeon run with group loot shows correct cards, and the three open
  questions in SPEC section 9 are answered.
- **Branch point:** if trash drops don't come through the API, add M4b — the chat-parser
  source — before moving on. **Outcome: trash drops do come through; M4b not needed.**

### M5 — Fade, history, polish
- Linger timer + fade-out (one `C_Timer` ticker, running only while a finished card is showing).
- History view, capped and saved.
- `lock` / `unlock` / `reset` / `clear` / `linger` / `summary`.
- **Done when:** the manual checklist in DEV.md passes end to end.

### M6 — README
Install steps, command list, screenshot placeholders.

## Dev workflow (goes into DEV.md at M2)

**Game AddOns folder (confirmed 2026-11-25):**
`/mnt/c/Program Files (x86)/World of Warcraft/_forever_/Interface/AddOns/`
(Windows: `C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns`)

**CurseForge:** the other addons in that folder are managed by the CurseForge app. RollRoster
is copied in by hand, so CurseForge should just list it as an unmanaged addon and leave it
alone. `deploy.sh` only ever writes inside `AddOns/RollRoster/`, never touches the other
folders. BugSack and BugGrabber can be installed through CurseForge like everything else.

**Why a copy script and not a symlink:** the game runs on Windows and cannot follow a link
that points into the WSL filesystem. The alternatives are moving the repo onto `/mnt/c`
(slow git, permission noise) or a Windows-side link to a `\\wsl.localhost\...` path (needs
admin and tends to break). `scripts/deploy.sh` copies just the `.toc` and `.lua` files into
`AddOns/RollRoster/` with `rsync`, takes well under a second, and keeps `docs/` and `.git` out
of the game folder. Loop is: edit → `./scripts/deploy.sh` → `/reload` in game.

**Tools to install in game:** BugSack + BugGrabber (catch Lua errors instead of losing them).
Built in: `/etrace` (watch events fire live), `/dump <expression>` (print any value),
`/reload` (reload the UI after a deploy). DEV.md will walk through each once.

**What I can and can't check from here:** there is no Lua interpreter on this machine and
no way for me to run the game, so every "done when" above is verified by you in game. I can
offer to install `lua5.1` for syntax checks before each deploy if you want that safety net
(`sudo apt install lua5.1`) — optional.

## Risks

| Risk | Plan |
|---|---|
| Trash drops missing from `C_LootHistory` | Did not happen: checked in game, trash drops are covered. |
| Secret values during combat | Single guard function; treat secret as unknown. |
| Forever patches change the interface number | TOC bump; addon shows as "out of date" until then but still loads if that setting is on. |
| `/rr` clashes with another addon | `/rollroster` always works. |
| I get an API detail wrong (I can't run the game) | Small milestones, `/rr debug`, BugSack. |
