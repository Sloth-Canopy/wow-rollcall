# RollRoster

**See every loot roll at a glance.** RollRoster is a small panel that shows, for each item your group rolls on, who picked Need, Greed or Pass, what number they rolled, and who won.

No more scrolling back through chat to work out who took the thing.

Built for **World of Warcraft: Forever**.

## What you get

- **A live card for every drop.** Each group member is listed in their class color with their choice and their roll. The winner's row is highlighted.
- **Works on everything that gets rolled on.** Boss loot and trash drops, in parties and raids.
- **Newest drop on top.** The latest roll stays open as a full card. Older ones shrink to a single line showing the item and the winner.
- **Built-in history.** The last 30 finished rolls stay in the list, even after a reload or logging out. Scroll with the mouse wheel, hover a line to see what everyone picked, or click it to open it back up.
- **Stays out of your way.** The panel only appears while you're in a party or raid. Drag it anywhere, resize it from the corner, and lock it when you're happy.
- **Private.** Everything is drawn on your own screen. RollRoster never sends anything to chat or to other players.
- **Lightweight.** No libraries, no dependencies, no setup.

## Getting started

Install it, join a group, and the panel shows up by itself. To see it without a group, type:

`/rr test`

## Commands

Use `/rollroster` or `/rr`.

| Command | What it does |
| --- | --- |
| `/rr show`, `/rr hide` | Show or hide the panel |
| `/rr lock`, `/rr unlock` | Lock or unlock moving and resizing |
| `/rr reset` | Put the panel back at its default position and size |
| `/rr test` | Play a fake roll so you can see how it looks |
| `/rr clear` | Empty the list |
| `/rr collapse <seconds>` | How long a finished roll stays open before shrinking |
| `/rr summary on`, `off` | Print one chat line (to you only) when a roll finishes |
| `/rr help` | List all commands |

## Good to know

- RollRoster shows rolls made through the game's group loot system. Loot handed out by a master looter isn't a roll, so it won't appear.
- If you close the panel with the X, it stays hidden until `/rr show`. RollRoster reminds you in chat the next time you join a group.

## Feedback

Found a bug or have an idea? Leave a comment here.

## License

MIT
