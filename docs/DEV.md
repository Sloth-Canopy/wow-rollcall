# RollCall — Dev guide

How to get the addon into the game, reload it, and see what it is doing.

## Install / update

The repo lives in WSL; the game lives on Windows. Windows can't follow a link into WSL, so
a script copies the addon files across:

```bash
cd ~/projects/wow-rollcall
./scripts/deploy.sh
```

It copies the `.toc` and `.lua` files at the repo root into

`C:\Program Files (x86)\World of Warcraft\_forever_\Interface\AddOns\RollCall\`

and nothing else (`docs/`, `.git` and `scripts/` stay out of the game folder). It never
touches other addons. CurseForge manages the rest of that folder; RollCall is not from
CurseForge, so it should show there as unmanaged, if at all.

If the game ever moves, point the script somewhere else for one run:

```bash
ROLLCALL_ADDONS_DIR="/mnt/d/Games/World of Warcraft/_forever_/Interface/AddOns" ./scripts/deploy.sh
```

## The edit loop

1. Edit files in the repo.
2. `./scripts/deploy.sh`
3. In game: `/reload`

`/reload` re-reads Lua files. **The first install, and any change to `RollCall.toc`
(including adding a new `.lua` file to it), is safest with a full exit and restart of the
game** — the game reads the list of addons and their TOC files at startup.

At the character select screen, the **AddOns** button lists RollCall. If it says
"out of date", Forever was patched and `## Interface:` in `RollCall.toc` needs the new
number; tick "Load out of date AddOns" to keep using it meanwhile.

## Seeing errors: BugSack + BugGrabber

By default the game hides Lua errors. Install both from CurseForge:

- **BugGrabber** catches every Lua error.
- **BugSack** shows them: a minimap bag icon turns red when something broke. Click it to
  read the error with file name and line number. Copy that text to whoever is fixing it.

Without them: `/console scriptErrors 1` makes the game pop up errors itself.

## Watching events: `/etrace`

Opens Blizzard's Event Trace window, a live log of every game event with its arguments.
Type a filter in its search box (for example `LOOT`) to cut the noise. For RollCall the
interesting ones are:

- `LOOT_HISTORY_UPDATE_DROP` — a roll changed (someone picked, numbers came in, winner set)
- `START_LOOT_ROLL` — a roll you can take part in started
- `CHAT_MSG_LOOT` — the chat lines about rolls and loot

## Poking at values: `/dump`

`/dump <any Lua expression>` prints the result, tables included. Useful ones:

```
/dump GetBuildInfo()
/dump WOW_PROJECT_ID, WOW_PROJECT_CAMELOT
/dump C_LootHistory.GetAllEncounterInfos()
/dump RollCallDB
```

`/rc debug on` makes RollCall print its own raw data as it arrives.

## Where settings are stored

`RollCallDB` is written to
`_forever_\WTF\Account\<account>\SavedVariables\RollCall.lua` on logout or `/reload`.
Delete that file (with the game closed) to start from defaults.

## Manual test checklist

Grows with each milestone. Tick through the sections that exist so far.

### Skeleton (M2)

- [ ] RollCall is in the AddOns list at character select, not marked as an error
- [ ] Logging in shows no Lua error (BugSack stays quiet)
- [ ] `/rc` prints the command list; `/rollcall` does the same
- [ ] `/rc linger 30` then `/reload` then `/rc help` still shows 30 (settings are saved)
- [ ] `/rc banana` says it's an unknown command

### Fake rolls (M3)

- [ ] `/rc test` (mixed): need + greed + pass + one slow roller; need wins
- [ ] `/rc test need`: everyone needs, highest roll wins
- [ ] `/rc test pass`: "Everyone passed"
- [ ] `/rc test tie`
- [ ] `/rc test stack`: stack count shows
- [ ] `/rc test`, then `/rc test pass`: the newer roll is on top and stays there after both finish
- [ ] Run several tests in a row: the panel's bottom edge stays put and it gets taller upward (`/rc grow down` flips that)
- [ ] `/rc test raid`: 25 players fit
- [ ] Hovering an item icon shows its tooltip; the roll icons look like Blizzard's
- [ ] Drag the panel, `/reload`, `/rc test`: it reappears where you left it
- [ ] `/rc lock` stops dragging; `/rc reset` puts it back; `/rc clear` or the X empties it

### Real rolls (M4) — built, needs a dungeon run

- [ ] Dungeon with group loot on, `/rc debug on`: a boss drop shows a correct card
- [ ] A trash drop shows a card (answers SPEC open question 1)
- [ ] Note when the roll numbers appear (open question 2)
- [ ] No errors while rolling during combat (open question 3)
- [ ] Blizzard's own roll popup still works as normal

### Polish (M5)

- [ ] With `/rc keep off`, finished cards fade after the linger time
- [ ] `/rc history` (or the History button) lists finished rolls, newest first, and survives `/reload`
- [ ] Hovering a history line shows who picked what; the X or "Rolls" goes back
- [ ] `/rc linger 3` makes finished cards go away sooner
- [ ] `/rc test`: the finished card stays put (no fade) until another roll starts
- [ ] `/rc test follow`: first result stays, drops below the second roll when it starts, then fades after the linger time; the second stays on top the whole time, including after it finishes
- [ ] `/rc test boss`: three results stay together; when the fourth roll starts they sit below it and fade together
- [ ] `/rc keep off`: finished cards fade on their own again
- [ ] `/rc summary on` prints one line per finished roll, to you only
