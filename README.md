# RollRoster

A loot-roll HUD for **World of Warcraft: Forever**. When group loot drops, RollRoster shows a
small panel with the item, who picked Need / Greed / Pass, the roll numbers, and who won, so
you don't have to scroll chat to find out.

It only reads what the game already tells you. Blizzard's own roll popup is untouched, and
nothing is sent to other players.

> Status: v1 works in game. Checked in a real dungeon run, boss and trash drops both.

## Screenshots

_Coming soon._

| Rolling | Finished | History |
|---|---|---|
| _placeholder_ | _placeholder_ | _placeholder_ |

## Install

Install it from [CurseForge](https://www.curseforge.com/projects/1838092), with the
CurseForge app or by downloading the zip there.

To copy it in by hand instead:

1. Put `RollRoster.toc` and the `.lua` files in a folder named `RollRoster` inside
   `World of Warcraft\_forever_\Interface\AddOns\`.
2. Restart the game.
3. Check that **RollRoster** is ticked in the AddOns list at character select.

Working from this repo on WSL, `./scripts/deploy.sh` does step 1 for you; see
[docs/DEV.md](docs/DEV.md).

Requires the Forever client (`## Interface: 16001`). No other addons or libraries needed.

## Use

The panel shows by itself while you are in a party or raid. It is a fixed-size window with
a scrollable list of rolls, newest on top:

- A roll in progress is a full card: the item, everyone's choice, the roll numbers.
- The latest drop stays a full card after it finishes. When the next drop arrives, older
  finished rolls shrink to one line (item and winner). Hover a line to see what everyone
  picked; click it to open it up again.
- The last 30 finished rolls stay in the list, across reloads and logins. Scroll with the
  mouse wheel.

Drag the title bar to move it and the bottom-right corner to resize it. The X hides it
until `/rr show`. If it is still hidden when you join a group, RollRoster reminds you once
in chat.

Try it without a group: `/rr test`

| Command | Does |
|---|---|
| `/rr` or `/rr help` | list commands (`/rollroster` works too) |
| `/rr show` / `/rr hide` | show or hide the panel |
| `/rr test [scenario]` | fake roll: `mixed`, `need`, `pass`, `tie`, `stack`, `two`, `raid`, `follow`, `boss` |
| `/rr clear` | empty the list |
| `/rr lock` / `/rr unlock` | lock or unlock moving and resizing |
| `/rr reset` | default position and size |
| `/rr collapse <seconds>` | shortest time a finished roll stays open before shrinking (default 15) |
| `/rr summary on\|off` | one chat line, to you only, when a roll finishes (default off) |
| `/rr debug on\|off` | print raw roll data, for troubleshooting |

Hover an item icon for its tooltip; shift-click it to link the item in chat.

## Not in this version

- Its own roll buttons (use Blizzard's popup)
- Disenchant rolls (the Forever client doesn't report them)
- Loot council / master looter
- A settings window

## Docs

- [docs/SPEC.md](docs/SPEC.md) — what it does and how the data flows
- [docs/PLAN.md](docs/PLAN.md) — milestones and decisions
- [docs/DEV.md](docs/DEV.md) — install loop, debugging tools, test checklist

## License

[MIT](LICENSE)
