# Changelog

## Guild Board

### 1.8.2 (2026-12-27)
- **Alts, dungeons, Legacy window:** right-click the minimap button. Alts lists each player with their alts under them, with a level range filter. Dungeon quests shows who has quests for each dungeon and is about the right level, one line per player. (thanks jspaceman) Legacy shows points earned, spent and unspent for everyone, with perks on hover. (thanks Blexas) `/gb hidealts` keeps your alts off the list.
- **Guildies on your map:** share your spot and guildies see a class colored dot on their world map. Off until you turn it on in that window; minimap pins are a separate switch. (thanks Blexas)
- **Quest item reminder:** loot an item that starts a quest and a popup tells you. `/gb questitems` turns it off. (thanks Blexas)
- **Tank skull:** for tanks in a dungeon or raid, your first target each pull gets the skull and your group sees its name in chat. Off until you turn it on in the right-click menu. (thanks bigbadjace)
- **Ding alerts** also say when an iconic talent is ready to learn, for you and for guildies, and when someone earns a Legacy point. (thanks Blexas)
- **Rested XP** is saved and synced for other addons to read. Nothing shows on screen. (thanks Blexas)
- **Quest tracker in one click:** right-click the minimap button for Untrack all quests and Track this zone (tracks only the quests for the zone you're in, closest first, up to the game's limit of 25). Auto-track zone does it every time you change zones; it's off until you turn it on. Also `/gb untrack`, `/gb trackzone` and `/gb autotrack`.
- **Fix:** the one-time "which spec is this weighted for" chat line never showed, because it ran before its print helper existed. (thanks Blexas)
- **Spec picker:** a Spec button at the top of AH Upgrades and Equip best gear. Auto guesses from your talents; pick your spec if you're low level or your points are spread around. Saved per character, and the first time you open either window it tells you which spec it's using.
- **Forever stat weights:** Enhancement Shaman counts Strength 2, Agility 1.2, Intellect 1 (Mental Dexterity) and Attack Power 1, with weapon DPS worth about 14 AP per point; Protection Paladin counts Stamina and Defense first. "Equip: +N Attack Power" lines and enchants count now, and attack power against one creature type counts at 30%.
- **Upgrade picks now judge stats, not item level:** AH Upgrades and Equip best gear score every piece by what its stats are worth to your spec (Strength and Agility for melee, Intellect and Spirit for healers, and so on, plus weapon damage) and compare it with what you wear. A higher item level with the wrong stats no longer shows up. The +N is the gain in points of your main stat.
- **Report button** on each AH Upgrades row: if a pick looks wrong, click Report. Hover it to see when to report. It sends the item, its score, your class, spec and level to the addon maker.
- **AH upgrades fix:** items whose stats the game hadn't loaded yet slipped through (an Intellect cape shown to an Enhancement Shaman). Now the panel waits for those items to load and checks them again, and never lists an item it couldn't check. Item names that show as "item 1234" fill in once they load.
- **Equip best gear:** open your bags and click Equip best gear (or `/gb equip`). It lists the gear in your bags that beats what you wear (armor type, weapons, level, item level, stats for your spec), you untick anything you want to skip, and one click puts it all on. Bind-on-equip items start unticked. Works with Bagnon too.

### 1.8.1 (2026-12-12)
- **AH upgrades** now judge gear by its real stats from the tooltip, not by its name. Some AH names carry the wrong suffix (an "of the Eagle" ring that is really Stamina and Arcane Resistance). Pieces with only Stamina, armor or resistances are tagged and listed last. (thanks Slixx)

### 1.8.0 (2026-12-12)
- **Bag gear sync** leaves out profession tools (Skinning Knife, Mining Pick, Blacksmith Hammer, fishing poles).
- **AH upgrades:** an Upgrades button on the auction house. It searches the AH for every gear slot (your armor type and weapons, usable at your level), and lists the best piece per slot that beats what you wear, with a bar for the item level gain and the price. Gear only shows when its stats suit your spec (no Strength on casters, no Intellect on rogues). Each row shows what you wear now. Click a row to open it and buy.
- **Gear leads on ding (Blexas):** when you level, chat lists the top 3 new gear leads for your class and spec (quest rewards with the quest and zone, crafted items, good dungeon drops), skipping quests you already did. `/gb gear upcoming`, `/gb gear past`, `/gb spec <name>` if it guesses your spec wrong, `/gb gear off` to stop. Lists by Blexas from the Forever Leveling BiS data.

### 1.7.0 (2026-12-11)
- **Loadout sync:** Sync guild now also shares the gear in your bags and bank (item ID, item level, required level and stat lines) and your talents (every talent with points, plus spent and unspent counts), so the board can pick upgrades and talent points for each member. The bank is remembered each time you open it.
- **Notes window:** right-click the minimap button > Notes. Pick a guildie (green = online), type, Send. It shows your back-and-forth with them like an offline chat, marks your notes waiting or read, and an incoming note has a Reply button.
- **Notes for offline guildies:** `/gb tell <name> <note>` leaves a guildie a note. They get a popup the next time they log in (right away if they're online), and you get a chat line when they read it. Guildies' addons carry the note until it's delivered; it expires after 14 days. `/gb tell` on its own lists your notes still waiting. Officers can switch it off with `/gb disable notes`.
- Removed "I need this": Alt+click item needs, the "Guild needs" tooltip lines and the mailbox Send needs button are gone. Nobody was using them.
- Ding alerts (the popup, sound and chat line when you or a guildie levels) are now off by default; turn them on with: right-click the minimap button > Ding alerts, or /gb dings.
- Auto-roll: recipes, formulas and patterns are always left for you to roll, and crafting materials (trade goods, gems, reagents) get Greed instead of Pass.

### 1.6.4 (2026-12-01)
- Fixed: the Hearthstone timer threw an error when it updated in combat. The game hides cooldowns there, so it now sends "unknown" until you are out of combat.
- Fixed: the fake bug reports and "F" versions the 1.6.2 sync bug left in saved data are cleared at login.

### 1.6.3 (2026-11-30)
- Fixed: the bag space tracker, gear item IDs and compare items from 1.6.2 were never received from other guildies, so the guild window only ever showed your own bags. They sync now.
- Fixed: 1.6.2 users showed up as version "F" in /gb versions.
- Fixed: those same sync messages were being filed as fake bug reports.

### 1.6.2 (2026-11-29)
- Gear sync shares item IDs per slot, bag items worth comparing (greens and up, quest reward choices) and which Guild Board pieces each client has loaded, so guildies' gear can be named and compared from the base sync.
- Gear stats sharing (GearStats) is part of the addon now, with messages trimmed to fit the game's chat limit (long stat lines were being dropped).
- **Bag space tracker (Blexas):** the guild window lists everyone's bags as [reagent/bag1/bag2/bag3/bag4/backpack] with a general-slot total, fewest first. Special bags get a letter (Q quiver, S soul, H herb, E enchanting). Offline guildies show when they were last seen.
- Guild window hearths line shows each guildie's Hearthstone cooldown (ready or minutes left); it updates right after you hearth or cast Astral Recall.
- **Party names in class color:** your party members' names on friendly nameplates show in their class color. `/gb namecolor` turns it off or on. Blizzard locks friendly nameplates in dungeons and raids, so there it's the game's default.

### 1.6.1 (2026-11-29)
- **Sell junk is safer:** it never sells profession tools (Skinning Knife, Mining Pick, Blacksmith Hammer, fishing poles), anything that isn't weapon or armor, anything with a Use: effect, or anything whose tooltip says Forever, Legacy, Unique or Account.
- Fixed: "secret boolean" error when the vendor window marks junk in your bags.
- **New "What's in Guild Board" popup** at login: every feature in one plain-English line, click one for the details. Tick the box and it stays away until the next version. `/gb help` or the minimap menu opens it any time.
- Party & Upkeep options (the * button): new Fade option keeps the window see-through until your mouse is on it. Hide in combat now applies the moment you flip it.
- **Track button:** each Party tab quest has a Track button that adds it to your objective tracker, same as shift-clicking it in the quest log. Click again to Untrack.
- The minimap button's tooltip shows your version and says if you're out of date.
- Guildie ding popups only list what opened at their newest level, so a two-level jump stays one short line.

### 1.6.0 (2026-11-21)
- **Dungeon quests for the whole group:** the Dungeon tab now lists every quest anyone in your party has for that dungeon, who has it and who already finished it. Share it with one click, or Ask the person who has it. Synced silently between Guild Board users.
- **Ding popups (Blexas):** when you or a guildie levels up, the popup now names the iconic trainer spells and class quests that just opened up for that class, checked against WoW Forever levels.
- **Soul Shard button (John):** warlocks get a small draggable box with a Delete 1 shard button. Not a warlock? `/gb shards` turns it on to test.
- **Sell junk** now protects your swap gear and has a Keep list for anything you never want sold (medi). Selling BoE gear is an opt-in checkbox.
- **Auto-roll:** off by default. Turn it on from the minimap menu to Greed on gear and Pass on the rest.
- **Abandon gray quests:** one button in the quest log drops every quest that is gray to you.
- **Smart Send needs:** the mail button now reads "Give <name> <item>" and fills in the full name.
- **Minimap left-click opens Party & Upkeep.** The To-Do List is out for now and will come back in a later update.
- The guild window is now "Guild quests & flights". The Character Card is Shift+click only.
- Fixed: Party & Upkeep threw an error inside dungeons.

### 1.5.1 (2026-11-15)
Same-day cleanup from the first hour of 1.5.0.
- **Renamed for clarity:** Game Plan is now **To-Do List** and Tracker is now **Party & Upkeep**. Same windows, same buttons, clearer names. `/todo` opens the list; `/plan` still works.
- **Skip is now a button.** The checkbox on Party quests looked like "track this". It is now a Skip button, and the "skipped" line at the bottom opens the list so you can bring any one of them back.
- Skips clear themselves when you turn the quest in or drop it.
- The + Plan button is now **+ To-Do**, and shows **On list** once added.
- The Party & Upkeep window is a little wider so quest names and zones are not cut off.
- The empty To-Do List now tells you exactly where to click to add something.

### 1.5.0 (2026-11-15)
- **Game Plan:** left-click the minimap button for your own checklist with an arrow to the next stop. Add things from the Tracker with + Plan, reorder with the up and down buttons, tick or remove steps. Quests check themselves off when turned in. Quest locations use Questie when it is installed. `/plan paste` takes a pasted list of steps; start a line with `[both]` to share it with your party.
- **Tracker:** one window for upkeep and group play (right-click menu or `/gb track`), with Personal, Party, Share and Dungeon tabs.
- **Party tab:** quests your group has in common, 5 at a time with More for up to 20, and a box on each quest to skip it.
- **Share tab:** Share any quest a party member can take. Ask for a quest they have and their Guild Board shares it for them.
- **Dungeon tab:** opens by itself when you zone into a dungeon. Who needs to repair or clear bags, where everyone is (area name, in range or not), quests for that dungeon and who has them, bosses down, one-click run report.
- **Minimap button:** left-click is now Game Plan. Dungeons moved into the right-click menu, which also has Tracker, Sync guild, Guild window and Character Card.
- **Sync guild** in the menu asks everyone online to resend their info, same as `/gb sync`.
- Nothing new posts to chat or Discord. Party features use the silent addon channel and only see people who run Guild Board.
- Known limits: the game gives addons no position inside a dungeon, so there are no party dots on a map, only area names and range. The arrow needs Questie for quest locations.

### 1.4.0 (2026-11-15)
- Fixed: guildies with a two-part name showed up twice in needs, and "Send needs" could address a mail to yourself. Old duplicate entries are merged on login.
- Fixed: the "Send needs" button was hidden behind the mail window; it now sits just outside its top right corner.
- Fixed: officers with a two-part name could not use the kill switch.
- Fixed: bug reports showed "(nil)" for the game build.
- The minimap button now sits outside the minimap's edge instead of inside it. Drag it around the ring as before.
- New Character Card: Shift+click the minimap button (or /gb card, /cp) to copy your character summary. It replaces the separate Claude Paste addon; you can delete the old ClaudePaste folder.
- Out of date? The addon now nags you on screen with a raid warning at login and every 45 minutes until you update.
- `/gb versions` shows which guildies are on which version (green = newest, orange = needs to update).

### 1.3.1 (2026-11-15)
- Officer kill switch now records who flipped a feature and keeps a history (who, what, when), shown in `/gb bug`. Everyone also sees a chat line when a feature is switched back on.
- First version published to CurseForge.

### 1.3.0 (2026-11-15)
Big one, built for a guild of friends. Everything stays in game.
- **Needs:** Alt+click any item to say you need it. Friends see it in blue on the tooltip; it counts down as items arrive.
- **Mats for leveling:** yellow tooltip line when a friend's profession skill is in the range where that material levels it (WoW Forever leveling routes).
- **Upgrades:** green tooltip line when a non-BoP item is an item level upgrade for a friend who can use it.
- **Crafters:** gold tooltip line showing who knows the recipe.
- **Mailbox button:** Send needs fills in a mail to whoever needs what you carry.
- **Dungeon flags:** new minimap button; tick dungeons you want to run (WoW Forever dungeon list and level ranges). Auto-off after 48h, out-leveling, or leaving after 3+ boss kills.
- **Guild window:** roster from the guild list with alts grouped by guild notes, players offline 7+ days hidden, plus dungeon flags, needs, level race, shared quests, Hall of Shame, hearths and flight paths, party gear check.
- **Social:** level-up popups, death log with chat line, heads-up when friends quest in your zone, party gear check on entering a dungeon.
- **Version check:** tells you once when a guildmate has a newer version.
- **Self-heal:** every feature is error-guarded; a feature that keeps erroring pauses itself until /reload; saved data is checked and repaired on login and old data pruned; unknown messages from newer versions are ignored.
- **Bug reports:** `/gb bug` makes a report to paste. New errors are also shared quietly with the guild so the maintainer can fix them.
- **Officer kill switch:** `/gb disable <feature>` turns a broken feature off for the whole guild until a fix ships. 
- Known limits: Forever closes the combat log to addons, so the death log may show "something" as the killer. Scarlet Monastery and Dire Maul wings share an instance name, so finishing one wing clears all your flags for that dungeon.

### 1.2.1 (2026-11-14)
- Confirmed working between players: three characters from two accounts showed up on each other's board.
- Fixed spec showing the class name (for example "Shaman Shaman"). It is now blank until you set it with `/gb spec`.
- Note: item level is the game's average across all slots, so empty slots pull it down.

### 1.2 (2026-11-14)
- Added `/gb run` and `/gb run last`: damage done, healing done and damage taken per player, read from the game's built-in damage meter.
- Removed DPS from the guild roster and removed the `/gb dps` command. DPS now only appears in a run report someone chooses to post.

### 1.1 (2026-11-14)
- Roster now shares spec and average item level.
- Added `/gb spec` to set spec or role by hand.
- Added an opt-in DPS column (removed again in 1.2).

### 1.0 (2026-11-14)
- First version: level, class, zone, professions and a note shared over the guild addon channel, with relaying for offline members.
- `/gb` roster window with a "who can make what" list.

## Claude Paste (retired in Guild Board 1.4.0, now built in)

### 1.0 (2026-11-14)
- First version: `/cp` opens a window with character, stats, professions, gear, talents, quests and bags, ready to copy.

## Fish Focus

### 1.0.1 (2026-11-15)
- Fixed: a /reload, logout or disconnect while fishing could leave your music, ambience and voices muted. Your normal sound now always comes back.

### 1.0 (2026-11-14)
- First version: sound boost and cast bar while fishing, restored when you stop. `/fishfocus` toggles it.

## Known gaps
- The `/gb run` report has not been confirmed in a real dungeon run yet.
