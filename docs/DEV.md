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

### Panel and fake rolls

Solo, out of a group:

- [ ] After login there is no panel (not in a group)
- [ ] `/rc test`: the panel appears; five players pick one at a time, numbers appear, the Need roller wins with a highlighted row
- [ ] The finished card stays a full card. Run `/rc pass`: once it is 15 seconds old, the first card shrinks to one line (item + winner) and the new one stays full
- [ ] Hover the line: tooltip lists everyone's choice. Click it: full card. Click again: one line
- [ ] `/rc need`, `/rc pass`, `/rc tie`, `/rc stack`, `/rc raid`: each lands on top of the list; the panel does not change size
- [ ] `/rc two`: two cards, in drop order
- [ ] `/rc follow`: second roll lands on top of the first and stays on top, as a full card, after it finishes; the first shrinks to one line
- [ ] `/rc boss`: three cards in drop order, all staying full; the fourth roll lands on top and the three shrink
- [ ] Mouse wheel scrolls the list; the thin bar on the right moves; a new roll jumps the list back to the top
- [ ] Hovering an item icon shows its tooltip; the roll icons look like Blizzard's
- [ ] Drag the title bar to move, drag the bottom-right corner to resize; `/reload`, `/rc show`: same place, same size
- [ ] `/rc lock`: no moving, no resizing, grip gone. `/rc unlock` restores. `/rc reset`: default place and size
- [ ] `/rc collapse 3`: older finished cards shrink 3 seconds after finishing
- [ ] The X hides the panel and says how to get it back; `/rc show` does
- [ ] `/rc clear` empties the list ("No rolls yet.")
- [ ] `/rc summary on` prints one line per finished roll, to you only

### Easter egg

- [ ] `/rc nick Somename`, then `/rc test nick`: that player's row shows a grey comment after he picks Need, and he wins the cloth with a 3
- [ ] `/rc nick` says who is being watched; `/rc nick off` removes the comments

### Group behavior and real rolls

- [ ] Joining a party or raid shows the panel; leaving hides it
- [ ] After the X, joining a group does not show it until `/rc show`; a chat line says the panel is hidden
- [ ] That chat line appears once per group, not again on zoning into the dungeon
- [ ] Dungeon with group loot on: boss and trash drops each show a correct card
- [ ] Finished real rolls are still in the list after `/reload` (fake ones are not)
- [ ] No errors while rolling during combat
- [ ] Blizzard's own roll popup still works as normal
