# Guild Board and friends: WoW Forever addons

<img src="images/guild-board-logo.png" width="160" alt="Guild Board logo">

Small addons for World of Warcraft: Forever. Each folder is one addon.

| Addon | What it does | Command |
|---|---|---|
| **Guild Board** | Built for a guild of friends. Tooltips show who in the guild needs an item, can make it, could use it to level a profession, or would get an upgrade from it. Flag dungeons you want to run from the minimap button. Plus shared quests, a death log, level-up popups and a guild window with alts grouped under their main. | `/gb` or the minimap button |
| **Fish Focus** | While you fish it turns the game sound up, mutes music, and shows a cast bar, so the bobber splash is easy to catch. | `/fishfocus` |

## Install

**Easiest: CurseForge.** Search for **Push To Prod: Guild Board** in the CurseForge app with your WoW Forever install selected, click Install, and it keeps itself updated. Page: https://www.curseforge.com/wow/addons/push-to-prod-guild-board (there is another addon just called Guild Board, that one is not ours.)

**By hand:**

1. Open the [Releases](../../releases) page and download the zip for the addon you want.
2. Right-click the zip and choose Extract All.
3. Move the addon folder into `World of Warcraft\_forever_\Interface\AddOns`.
   It should look like `AddOns\GuildBoard\GuildBoard.toc`, not a folder inside a folder.
4. Restart WoW. On the character select screen click AddOns and make sure it is checked.

To update, download the new zip and replace the old folder.

## Make a button for it (macro)

You can type the commands in chat, or put them on a button:

1. Press Enter, type `/macro`, press Enter again.
2. Click **New**.
3. Type a name (for example `Board`), click any icon, click **Okay**.
4. Click in the big empty text box and type the command, for example `/gb`
5. Drag the macro's icon from the top of that window onto an empty action bar slot.
6. Close the macro window. Clicking the button now runs the command.

Useful ones to make:

| Button | Type this in the macro | What it does |
|---|---|---|
| Board | `/gb` | Opens the guild roster |
| Run | `/gb run` | Opens the report for the dungeon or raid you just did |
| Character Card | Shift+click the minimap button, `/gb card` or `/cp` | Your character summary to copy and paste (replaces the old Claude Paste addon) |

## Post it in Discord

Every one of these windows opens with the text already highlighted.

1. Click the button (or type the command).
2. Press **Ctrl+C** to copy.
3. Click into the Discord channel and press **Ctrl+V** to paste, then Enter.
4. If Discord says the message is too long and offers to send it as a file, say yes. It posts as a small text file anyone can open.
5. Back in game, press **Esc** to close the window.

Where to post what:

- **Guild roster** (`/gb`): the guild's roster channel, whenever someone wants a fresh copy. Only one person needs to post it, because everyone's addon holds the whole roster.
- **Run report** (`/gb run`): after a dungeon or raid. Reset your damage meter before the first pull so the report only covers that run.
- **Character summary** (`/cp`): send it to whoever is helping you with gear, talents or quests.

## Guild Board: what it does

No commands needed for most of it. It works through tooltips and one minimap button.

**On item tooltips**
- Blue **Guild needs: Kris 10** means a friend asked for it. To ask for something yourself, **Alt+click** the item anywhere (bags, chat link, auction house) and type how many. It counts down as the items land in your bags.
- Yellow **Could use (leveling)** means a friend's profession is at the skill level where that material levels it. Send it instead of selling it.
- Green **Upgrade for** means it's an item level upgrade for a friend who can use it (armor type, weapon skill, main stat and level are checked).
- Gold **Guild can make** means a friend knows the recipe. Each crafter opens their profession window once to share it.

![Alt+click an item to ask the guild for it](images/needs-chat.png) ![What it looks like on the tooltip](images/needs-tooltip.png)

**Minimap button**
- Left-click: **To-Do List**, your own checklist with an arrow to the next stop.
- Right-click: a menu with To-Do List, Party & Upkeep, Dungeons, Sync guild, Guild window and Character Card.
- Shift+click: Character Card.

![Minimap button and its right-click menu](images/150-minimap-menu.png)

- Dungeons (in the menu): tick the dungeons you want to run. Friends in level range get a heads-up. A tick turns off by itself when you click it again, leave that dungeon after killing 3+ bosses, out-level it, or after 48 hours.

**To-Do List (left-click, or `/todo`)**
- A small checklist you can drag anywhere. Tick a step when it's done, use the up and down buttons to reorder, x to remove.
- To add things, open Party & Upkeep and press **+ To-Do** on a quest, turn-in or upkeep line.
- The arrow points at your first open step that has a location. Click a step to point at that one instead. Quest locations come from Questie when you have it installed.
- Quests check themselves off when you turn them in.

![To-Do List with the arrow](images/150-game-plan.png)

- `/plan paste` opens a box where you can paste a list of steps, one per line, like `Buy thread @ Hillsbrad Foothills 62.2 19.0 | note`. Start a line with `[both]` to share that step with your party.

**Party & Upkeep (right-click menu, or `/gb track`)**
- **Personal:** repair, empty gear slots, full bags, trainer visits, profession caps, quests ready to turn in.
- **Party:** who needs to repair or clear bags, then the quests your group has in common. Shows 5, **More** shows up to 20. **Skip** takes a quest off the list, and the "skipped" line at the bottom brings any of them back.
- **Share:** a **Share** button for every quest you can give someone, and an **Ask** button for every quest they have that you don't. Ask makes their Guild Board share it, and you get the normal accept popup.
- **Dungeon:** opens by itself when you zone into a dungeon. Who needs to repair, where everyone is (area name, in range or not), quests for that dungeon and who has them, bosses down, and a one-click run report.
- The party parts only see people who also run Guild Board.
- Screenshots here are from 1.5.0, where these were called Game Plan and Tracker.

![Party tab: quests you have in common](images/150-party-tab.png) ![Share tab: ask for quests your party has](images/150-share-tab.png)

![Dungeon picker from the menu](images/150-dungeon-picker.png)

**At the mailbox:** a **Send needs** button fills in a mail to whoever needs something you're carrying. You still click Send.

**Guild window (`/gb` or right-click the minimap button)**
- Roster from the guild list, with alts grouped under their main from guild notes ("alt of Kris", "Kris alt" or just "Kris"). Anyone offline 7+ days is hidden until they log back in.
- Dungeon flags, needs, level race (and who's falling behind), shared quests, the Hall of Shame (deaths this week), hearths and flight paths you're missing, and a party gear check.

**Also**
- A popup when a friend levels up, and a chat line when a friend dies.
- A heads-up when a friend is questing in your zone, with how many quests you share.

![Zone heads-up in chat](images/150-zone-headsup.png)

- When you zone into a dungeon, a quick check of empty gear slots in your group.
- If a friend has a newer version, it tells you once so you know to update.
- Notes for offline guildies: `/gb tell Kris thanks for the bags!` and Kris gets a popup the next time they log in (right away if they're online). You get a chat line when they read it. `/gb tell` on its own lists your notes still waiting. Notes pass through guildies' addons until delivered, so keep secrets for whispers. They expire after 14 days.

**Commands, if you want them**
- `/gb note <text>` and `/gb spec <text>` set your note and spec.
- `/gb run` shows damage, healing and damage taken for the run (`/gb run last` for the last fight).
- `/gb bug <what happened>` opens a bug report to paste in #addons.
- `/gb sync` asks everyone online to resend.
- Officers only: `/gb disable <feature>` switches a broken feature off for the whole guild until a fix ships, `/gb enable <feature>` turns it back on.

**If something breaks:** the addon catches its own errors. A feature that keeps failing pauses itself until `/reload` instead of breaking the rest, and damaged saved data is repaired on login.

## Fish Focus

Start fishing and Fish Focus does the rest. It turns the game sound up and mutes the music so the bobber splash is easy to hear, and it puts a bar on screen that counts down the cast. When you stop fishing, your sound settings go back to how they were.

![Fish Focus bar while fishing](images/fish-focus.png)

- When you hear the splash, click the bobber (or press your Interact key).
- `/fishfocus` turns it off or back on.

## What is shared

Guild Board only talks over the game's guild addon channel, so only your guild sees it.
It shares level, class, spec, item level per gear slot, zone, professions, known recipes, your note, your needs and
dungeon flags, your quest list, your deaths, your hearth location and known flight paths, any notes you leave with `/gb tell`, and the text of any
Guild Board error (so bugs reach the maintainer). It never shares gold or bags. None of these addons contact the internet.

## Want to help?

- **Found a bug or have an idea?** Open an [Issue](../../issues). Say what you typed, what you expected, and what happened. A screenshot helps.
- **Want to change the code?** Fork this repo (the Fork button at the top), make your change in your copy, and send a pull request. Nothing changes here until it is reviewed and accepted.
- **Before you send it:** load the addon in game, run the commands you touched, and say in the pull request what you tested.
- Each addon is a folder of `.lua` files and one `.toc` file. No build tools needed.

## License

MIT. Use it, change it, share it. See [LICENSE](LICENSE).

## Changes

See [CHANGELOG.md](CHANGELOG.md).
