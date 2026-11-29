# RollOn

**See every loot roll at a glance.** RollOn is a small panel that shows, for each item your group rolls on, who picked Need, Greed or Pass, what number they rolled, and who won.

No more scrolling back through chat to work out who took the thing.

Built for **World of Warcraft: Forever**.

## What you get

- **A live card for every drop.** Each group member is listed in their class color with their choice and their roll. The winner's row is highlighted.
- **Works on everything that gets rolled on.** Boss loot and trash drops, in parties and raids.
- **Newest drop on top.** The latest roll stays open as a full card. Older ones shrink to a single line showing the item and the winner.
- **Built-in history.** The last 30 finished rolls stay in the list, even after a reload or logging out. Scroll with the mouse wheel, hover a line to see what everyone picked, or click it to open it back up.
- **Stays out of your way.** The panel only appears while you're in a party or raid. Drag it anywhere, resize it from the corner, and lock it when you're happy.
- **Private.** Everything is drawn on your own screen. RollOn never sends anything to chat or to other players.
- **Lightweight.** No libraries, no dependencies, no setup.

## Getting started

Install it, join a group, and the panel shows up by itself. To see it without a group, type:

`/ro test`

## Commands

Use `/rollon` or `/ro`.

| Command | What it does |
| --- | --- |
| `/ro show`, `/ro hide` | Show or hide the panel |
| `/ro lock`, `/ro unlock` | Lock or unlock moving and resizing |
| `/ro reset` | Put the panel back at its default position and size |
| `/ro test` | Play a fake roll so you can see how it looks |
| `/ro clear` | Empty the list |
| `/ro collapse <seconds>` | How long a finished roll stays open before shrinking |
| `/ro summary on`, `off` | Print one chat line (to you only) when a roll finishes |
| `/ro help` | List all commands |

## Good to know

- RollOn tracks the game's own loot rolls: the Need / Greed / Pass window that comes up when an item drops. It does not track manual `/roll` in chat.
- Loot handed out by a master looter isn't a roll, so it won't appear.
- If you close the panel with the X, it stays hidden until `/ro show`. RollOn reminds you in chat the next time you join a group.

## Feedback

Found a bug or have an idea? Leave a comment here.

## License

MIT
