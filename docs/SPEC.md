# RollRoster — Spec (v1)

A loot-roll HUD for **World of Warcraft: Forever**. Shows what dropped, who picked
Need / Greed / Pass, the roll numbers, and who won, so nobody has to scroll chat.

Status: **built (v1).** Checked in a real dungeon run on 2026-11-26.

---

## 1. What client is "Forever"? (verified)

Checked on 2026-11-25 against the local install and Blizzard's own UI source.

| Fact | Value | Where it came from |
|---|---|---|
| Product / folder | `wowf` / `_forever_` | `.build.info`, `.flavor.info` |
| Version | `1.60.1.71139` | `.build.info` |
| TOC interface number | `16001` | every Forever addon already installed |
| Project constant | `WOW_PROJECT_CAMELOT` (= 18) | installed addons (Questie, Atlas, ThreatPlates) |
| Content | Classic Era (`LE_EXPANSION_CLASSIC`) | same |
| Engine | Modern (Retail-style), with "secret values" | same, plus Blizzard UI source |
| Blizzard UI source | branch `forever` of `Gethe/wow-ui-source` | commit `d9c22e3`, "1.60.1 (71139)" |

So it is neither plain Retail nor plain Classic: **Classic content running on the modern
engine.** "Camelot" is Blizzard's internal name for it. `WOW_PROJECT_CAMELOT` only exists on
this client, so code must check it exists before comparing.

**What that means for loot rolls:** Forever ships the modern `C_LootHistory` API (the one
Retail got in 10.1). Blizzard's own loot-history window on Forever is built on it. That is
the clean path from the prompt, and it is our primary data source.

Confirmed in game on 2026-11-26: rolls on **trash / non-boss drops** show up in
`C_LootHistory` too, not only boss drops.

## 2. What the player sees

One movable, resizable panel with a scrollable list of rolls. **The panel never changes
size on its own**; rolls scroll inside it. The newest drop is at the top.

```
+-- RollRoster ---------------------------- [x] +
| [icon] Ironfoe                                |   <- roll in progress: full card
|        Waiting on 1                           |
|        (N) Torvald Ashgrove ..... 87          |
|        (N) Mirelle Stonebrook ... 42          |
|        (G) Odessa Quillfeather                |
|        (P) Fenwick Mossback                   |
|        ... Vex Cindermaw                      |
|-----------------------------------------------|
| [i] Hand of Justice   Odessa Quillfeather 99  |   <- finished: one line each
| [i] Runecloth x3       Mirelle Stonebrook 73  |
| [i] Savage Gladiator Chain     passed         |
|                                             // |   <- drag corner to resize
+-----------------------------------------------+
```

**A roll in progress** is a full card:

1. **Item** — icon, name in its quality color, stack count if more than 1. Hovering the
   icon shows the normal item tooltip; shift-click links it in chat.
2. **Status line** — "Waiting on 2", "Tied", then "Torvald Ashgrove won - Need 87" or
   "Everyone passed".
3. **One row per group member** — name in class color, their choice (Blizzard's own
   need / greed / pass icons), and the roll number once the game reveals it. The winner's
   row is highlighted.

**A finished roll** stays a full card while it is the latest drop (all of it, if several
items dropped together). Once something newer drops, and at least **15 seconds**
(configurable) after it finished, it shrinks to one line: small icon, item, winner and roll. Hover the line to see what everyone picked;
click it to open the full card, click again to shut it.

**Order:** newest drop on top. Items that dropped together (one boss's loot) keep their
drop order among themselves. A card never moves when its roll finishes; it only moves
down when something newer drops. When a new drop arrives the list jumps back to the top.

**The list is the history.** Nothing fades away: the last **30** finished rolls stay in
the list, saved across `/reload` and logging out. Scroll with the mouse wheel; a thin bar
on the right shows where you are. Fake rolls from `/rr test` are not saved.

**When it shows:** only while you are in a party or raid. The X (or `/rr hide`) hides it
until `/rr show`. `/rr show` and `/rr test` also show it when you are solo, until you
reload or leave a group. While it is hidden, joining a group prints one reminder in your
own chat ("the panel is hidden. /rr show brings it back."), so a panel closed weeks ago
doesn't stay forgotten.

### Choices we show

| Game state | Shown as |
|---|---|
| NeedMainSpec | Need |
| NeedOffSpec | Need (off-spec) — not expected on Forever, handled anyway |
| Greed | Greed |
| Transmog | Transmog — not expected on Forever, handled anyway |
| Pass | Pass |
| NoRoll | hasn't rolled yet |

**Disenchant is not shown.** Forever's loot-history API has no Disenchant state (Classic
Era content has no Disenchant roll).

## 3. Behavior

- Tracks **everyone's** rolls, whether or not you looted or can roll.
- **Does not touch Blizzard's roll popup.** We only read data; no roll buttons of our own.
- Drag the title bar (or any empty part) to move; drag the bottom-right corner to resize.
  Position and size are saved. Lock stops both.
- **Quiet by default.** No chat output unless you ask. Optional one-line summary in your
  own chat frame when a roll finishes (off by default, never sent to other players).
- Event-driven. No per-frame polling, no repeating timers.
- Everything lives under one addon table; the only globals are the saved-variables table,
  the panel frame's name and the slash commands.

### Slash commands

`/rollroster` and `/rr` (note: RCLootCouncil also uses `/rr`; if both are ever installed,
`/rollroster` always works).

| Command | Does |
|---|---|
| `/rr` or `/rr help` | list commands |
| `/rr show` / `/rr hide` | show or hide the panel |
| `/rr lock` / `/rr unlock` | lock or unlock moving and resizing |
| `/rr reset` | default position and size |
| `/rr test [scenario]` | fake a roll with made-up players (see section 7); `/rr <scenario>` works too |
| `/rr clear` | empty the list, saved rolls included |
| `/rr collapse <seconds>` | how long a finished roll stays a full card at least (default 15); the latest drop stays one until the next drop |
| `/rr summary on|off` | the optional chat summary line |
| `/rr debug on|off` | print raw roll data as it arrives (for development) |

## 4. Where the data comes from

The UI never talks to the game directly. It renders a **roll state** that a **source**
keeps up to date. Two sources, one shape of data.

```
 game events --> Source (history API | chat parser | test) --> Tracker --> UI
```

### Roll state

```lua
roll = {
  key        = "enc:<encounterID>:<lootListKey>",  -- unique per drop
  itemLink   = "|cff...|Hitem:...|h[Ironfoe]|h|r",
  count      = 1,
  phase      = "rolling" | "done",
  result     = nil | "won" | "allPassed" | "cancelled",
  winner     = nil | <player entry>,
  players    = {            -- sorted the way the game sorts them
    { name, class, choice = "need"|"needOff"|"greed"|"transmog"|"pass"|"none",
      roll = nil | number, isWinner = bool, isSelf = bool },
  },
  startedAt, finishedAt,
}
```

Lifecycle: **started → choices arriving → numbers arriving → done (winner / all passed)**.

### Source A — loot history API (primary)

- Listen for `LOOT_HISTORY_UPDATE_DROP(encounterID, lootListKey)`.
- Call `C_LootHistory.GetSortedInfoForDrop(encounterID, lootListKey)` and copy it into the
  roll state. It already gives per-player name, class, choice, roll number and `isWinner`,
  plus `winner` and `allPassed` for the drop.
- `LOOT_HISTORY_CLEAR_HISTORY` removes rolls still in progress from our list (they will
  never finish); finished rolls stay.
- The drop info has no stack count. We get that from `START_LOOT_ROLL` +
  `GetLootRollItemInfo(rollID)` and match it to the drop by item link. That event only fires
  for rolls *you* are eligible for, so for other rolls the count is simply not shown.

### Source B — chat parser (fallback)

Used only if Source A turns out not to cover something (see section 9). Parses
`CHAT_MSG_LOOT` using patterns built from Blizzard's own localized strings
(`LOOT_ROLL_NEED`, `LOOT_ROLL_GREED`, `LOOT_ROLL_PASSED`, `LOOT_ROLL_ROLLED_NEED`,
`LOOT_ROLL_WON`, `LOOT_ROLL_ALL_PASSED`, ...). No hardcoded English.

Known wrinkle (seen in another installed addon's code): Forever prefixes these lines with a
`|HlootHistory:...|h[Loot]|h:` link and wraps names in color codes, so they must be stripped
before matching.

**Source B was not built.** The in-game check (2026-11-26) showed Source A covers boss and
trash drops alike, so there is nothing for a chat parser to add.

### Secret values

The modern engine can hand addons "secret" values (mostly in combat inside instances) that
throw an error if you compare or concatenate them. Every value read from the game goes
through one guard (`issecretvalue`); a secret value is treated as "unknown" and the card
shows what it can.

## 5. Saved settings

One account-wide saved variable, `RollRosterDB`:

```lua
RollRosterDB = {
  version = 2,
  shown = true,                      -- false after the X or /rr hide
  locked = false,
  pos = { x, y },                    -- top-left corner; nil = default position
  size = { w, h },                   -- nil = default size (260 x 300)
  linger = 15,                       -- seconds before a finished roll collapses
  historySize = 30,                  -- finished rolls kept in the list
  summary = false,                   -- chat summary line
  debug = false,
  history = { ... },                 -- the finished rolls, in drop order
}
```

## 6. No libraries

Plain Lua, no Ace3. What we need (events, saved variables, slash commands, one frame) is
about 60 lines without it; embedding Ace3 would add roughly 15 files to save maybe 30.
Ace3 becomes worth it the day we want a real options GUI or profiles, which v1 does not.

## 7. Test mode

`/rr test` feeds scripted fake rolls through the same Tracker the real source uses, with
timed steps so you watch choices arrive, then numbers, then the winner.

| Scenario | What it shows |
|---|---|
| `/rr test` or `mixed` | need + greed + pass + one slow roller, need wins |
| `need` | everyone needs, highest wins |
| `pass` | everyone passes |
| `tie` | two top rolls tie, then a winner resolves |
| `stack` | stack count > 1 |
| `two` | two items rolling at once |
| `raid` | 25 players, to check a tall card |
| `follow` | one roll finishes, a second drop starts a few seconds later |
| `boss` | three items at once, then a later single drop |

### Easter egg: the usual suspect

Not in `/rr help`. `/rr nick <first name>` (or first and last name) names one friend who is known to roll Need
on everything. From then on his row gets a small grey comment when he picks ("of course",
or "is he okay?" on the rare Greed or Pass). `/rr nick off` stops it; `/rr test nick` shows
it with a fake roll.

It is display only, on your own screen: nothing is said in chat, nothing is sent to anyone,
and it rolls on nothing. The name is stored in your saved settings, not in the addon's code.

## 8. Out of scope for v1

- Replacing Blizzard's roll buttons
- Loot council / master looter
- Sharing roll data with other players via addon messages
- A settings GUI (slash commands only)
- Countdown bar for the roll timer (would need per-frame updates)
- Dragging the scrollbar (mouse wheel only)

## 9. Open questions

1. **Do trash / non-boss drops fire `LOOT_HISTORY_UPDATE_DROP`?** **Yes** (dungeon run,
   2026-11-26). Source A is all we need.
2. **When do roll numbers appear** — as each player picks, or all at once at the end?
   Not recorded. Only affects how the card animates; the panel handles both.
3. **Are any loot-history values secret during combat?** Not recorded; no errors were seen
   in the run. The guard stays in place either way.
