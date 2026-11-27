# RollCall — Spec (v1)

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

One movable panel. Each item being rolled on gets a card:

```
+-- RollCall ---------------------------- [H] [x] +
| [icon] Ironfoe                                   |
|        (N) Thrallmar .......... 87   <- winner   |
|        (N) Bigdaddy ........... 42               |
|        (G) Healbot ............ 91               |
|        (P) Stabby                                |
|        ... Sleepy            (hasn't rolled)     |
|        Thrallmar won - Need 87                   |
|--------------------------------------------------|
| [icon] Runecloth x3                              |
|        (G) Bigdaddy                              |
|        ... waiting on 4                          |
+--------------------------------------------------+
```

Per card:

1. **Item** — icon, name in its quality color, stack count if more than 1. Hovering the
   icon shows the normal item tooltip; shift-click links it in chat (same as Blizzard's
   frames).
2. **One row per group member** — name in class color plus their choice:
   Need / Greed / Pass / hasn't rolled yet. Icons are Blizzard's own roll icons
   (`lootroll-icon-need`, `-greed`, `-pass`), so it looks native.
3. **Roll number** next to the name once the game reveals it.
4. **Result line** when the roll ends: "Thrallmar won — Need 87", or "Everyone passed".
   The winner's row is highlighted.
5. **Order:** the newest drop is on top. Items that dropped together (one boss's loot)
   keep their drop order among themselves. A card never moves when its roll finishes;
   it only moves down when something newer drops.
6. **A finished card stays until a newer roll starts** ("keep", on by default). From then
   it stays another **15 seconds** (configurable), then fades out. Several rolls that
   finished before that newer roll (a boss dropping three items) stay and fade together.
   With keep off, a finished card fades 15 seconds after it finishes.

**History view:** the History button (or `/rc history`) switches the panel to a list of the
last **20** finished rolls, newest first: item, winner, roll. Hover a line for the full
per-player breakdown. (Not scrollable: 20 lines fit on the panel as they are.)

The panel hides itself when there is nothing to show. It is never shown empty: before the
first roll of a session there is no panel, and the X dismisses kept results. Kept results
do not survive `/reload` or logging out (the history does).

### Choices we show

| Game state | Shown as |
|---|---|
| NeedMainSpec | Need |
| NeedOffSpec | Need (off-spec) — not expected on Forever, handled anyway |
| Greed | Greed |
| Transmog | Transmog — not expected on Forever, handled anyway |
| Pass | Pass |
| NoRoll | hasn't rolled yet |

**Disenchant is not in v1 on the primary path.** Forever's loot-history API has no
Disenchant state (Classic Era content has no Disenchant roll). The chat fallback (section 4)
still recognises a Disenchant line if the client ever sends one.

## 3. Behavior

- Tracks **everyone's** rolls, whether or not you looted or can roll.
- **Does not touch Blizzard's roll popup.** We only read data; no roll buttons of our own.
- Draggable; position saved; lock toggle.
- **Quiet by default.** No chat output unless you ask. Optional one-line summary in your
  own chat frame when a roll finishes (off by default, never sent to other players).
- Event-driven. No per-frame polling. One shared timer handles fade-outs.
- Everything lives under one addon table; the only globals are the saved-variables table
  and the slash commands.

### Slash commands

`/rollcall` and `/rc` (note: RCLootCouncil also uses `/rc`; if both are ever installed,
`/rollcall` always works).

| Command | Does |
|---|---|
| `/rc` or `/rc help` | list commands |
| `/rc lock` / `/rc unlock` | lock or unlock dragging |
| `/rc reset` | put the panel back at its default position |
| `/rc grow up|down` | which way the panel gets taller. `up` (default): the bottom edge stays put. `down`: the top edge does. Card order does not change: newest drop on top. |
| `/rc test [scenario]` | fake a roll with made-up players (see section 7) |
| `/rc clear` | remove all cards from the panel |
| `/rc history` | toggle the history view |
| `/rc keep on|off` | finished cards stay until a newer roll starts (default on) |
| `/rc linger <seconds>` | how long finished cards stay after that (default 15) |
| `/rc summary on|off` | the optional chat summary line |
| `/rc debug on|off` | print raw roll data as it arrives (for development) |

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
- `LOOT_HISTORY_CLEAR_HISTORY` clears our active cards (not our own history list).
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

One account-wide saved variable, `RollCallDB`:

```lua
RollCallDB = {
  version = 1,
  locked = false,
  pos = { x, y, bottom },            -- left, top and bottom edges; nil = default position
  grow = "up",                       -- "up" or "down"
  keep = true,                       -- finished cards stay until a newer roll starts
  linger = 15,                       -- seconds a finished card stays (after that)
  historySize = 20,
  summary = false,                   -- chat summary line
  history = { ... },                 -- last N finished rolls
}
```

History survives `/reload` and logging out, capped at `historySize`.

## 6. No libraries

Plain Lua, no Ace3. What we need (events, saved variables, slash commands, one frame) is
about 60 lines without it; embedding Ace3 would add roughly 15 files to save maybe 30.
Ace3 becomes worth it the day we want a real options GUI or profiles, which v1 does not.

## 7. Test mode

`/rc test` feeds scripted fake rolls through the same Tracker the real source uses, with
timed steps so you watch choices arrive, then numbers, then the winner.

| Scenario | What it shows |
|---|---|
| `/rc test` or `mixed` | need + greed + pass + one slow roller, need wins |
| `need` | everyone needs, highest wins |
| `pass` | everyone passes |
| `tie` | two top rolls tie, then a winner resolves |
| `stack` | stack count > 1 |
| `two` | two items rolling at once |
| `raid` | 25 players, to check a tall card |
| `follow` | one roll finishes, a second drop starts a few seconds later |
| `boss` | three items at once, then a later single drop |

## 8. Out of scope for v1

- Replacing Blizzard's roll buttons
- Loot council / master looter
- Sharing roll data with other players via addon messages
- A settings GUI (slash commands only)
- Countdown bar for the roll timer (would need per-frame updates)

## 9. Open questions

1. **Do trash / non-boss drops fire `LOOT_HISTORY_UPDATE_DROP`?** **Yes** (dungeon run,
   2026-11-26). Source A is all we need.
2. **When do roll numbers appear** — as each player picks, or all at once at the end?
   Not recorded. Only affects how the card animates; the panel handles both.
3. **Are any loot-history values secret during combat?** Not recorded; no errors were seen
   in the run. The guard stays in place either way.
