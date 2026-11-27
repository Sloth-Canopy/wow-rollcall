# RollCall

A loot-roll HUD for **World of Warcraft: Forever**. When group loot drops, RollCall shows a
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

RollCall is not on CurseForge. Copy it in by hand:

1. Put `RollCall.toc` and the `.lua` files in a folder named `RollCall` inside
   `World of Warcraft\_forever_\Interface\AddOns\`.
2. Restart the game.
3. Check that **RollCall** is ticked in the AddOns list at character select.

Working from this repo on WSL, `./scripts/deploy.sh` does step 1 for you; see
[docs/DEV.md](docs/DEV.md).

Requires the Forever client (`## Interface: 16001`). No other addons or libraries needed.

## Use

The panel appears on its own when a roll starts. Rolls in progress are on top; finished ones
sit below and stay until the next roll starts, then fade. Click the X to dismiss them sooner.
Drag it wherever you like; it remembers.

Try it without a group: `/rc test`

| Command | Does |
|---|---|
| `/rc` or `/rc help` | list commands (`/rollcall` works too) |
| `/rc test [scenario]` | fake roll: `mixed`, `need`, `pass`, `tie`, `stack`, `two`, `raid`, `follow`, `boss` |
| `/rc history` | show or hide the last 20 finished rolls |
| `/rc clear` | empty the panel |
| `/rc lock` / `/rc unlock` | lock or unlock dragging |
| `/rc reset` | default position |
| `/rc grow up\|down` | which way the panel gets taller (default `up`) |
| `/rc keep on\|off` | finished rolls stay until the next roll starts (default on) |
| `/rc linger <seconds>` | how long they stay after that before fading (default 15) |
| `/rc summary on\|off` | one chat line, to you only, when a roll finishes (default off) |
| `/rc debug on\|off` | print raw roll data, for troubleshooting |

Hover an item icon for its tooltip; shift-click it to link the item in chat. In the history
view, hover a line to see what everyone picked.

## Not in this version

- Its own roll buttons (use Blizzard's popup)
- Disenchant rolls (the Forever client doesn't report them)
- Loot council / master looter
- A settings window

## Docs

- [docs/SPEC.md](docs/SPEC.md) — what it does and how the data flows
- [docs/PLAN.md](docs/PLAN.md) — milestones and decisions
- [docs/DEV.md](docs/DEV.md) — install loop, debugging tools, test checklist
