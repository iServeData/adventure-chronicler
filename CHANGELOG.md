# Changelog

Built from `changelog.toml` by `tools/build_changelog.py`; edit that file, not this one.

## 0.6.11 · 2026-12-16 · Lighter on the game, and /ac perf (prototype, unreleased)

- **Improved** (Recorder): While nothing is recording, the add-on no longer reads your quest log each time it changes. Start and Continue read it again, so quest progress is still counted from then.
- **New** (Settings): /ac perf says how much memory the add-on uses, and its CPU time while the game's script profiling is on. It uses only the game's own counters.

## 0.6.10 · 2026-12-15 · Merge recordings; the quest tracker keeps its height after a reload (prototype, unreleased)

- **New** (Review): Select under the list of recordings shows a tick box on each stopped one. Merge makes one new recording from the ticked ones in time order, with the time between them as pauses and their notes and bookmarks kept. The originals stay until you delete them.
- **Fixed** (Quests): With Height set to To the screen's bottom, the quest tracker no longer shrinks to one row after a reload. It measures again once the game's tracker has settled, and whenever the game moves it.

## 0.6.9 · 2026-12-12 · Track this zone's quests uses your quest log's zone headings (prototype, unreleased)

- **Fixed** (Quests): Track this zone's quests tracks the quests under your zone's heading in the quest log. It no longer uses the game's on-map answer, which in some zones counted a neighbouring zone's quests and missed the zone's own.
- **Improved** (Quests): A subzone counts as the zone it's in. The setting's description now says this zone's quests are the ones under its heading in your quest log.

## 0.6.8 · 2026-12-12 · Quest tracker: zone dividers and Share; Quest check: Share tracked and both Track buttons (prototype, unreleased)

- **New** (Quests): With quests from more than one zone, the tracker puts a small divider with the zone's name and count above each zone's quests. Zones go A to Z, as in Quest check.
- **New** (Quests): Once someone's add-on has answered, the tracker's heading shows Share with a count: your tracked quests someone who answered hasn't done, offered one per press of Share next in a sharing bar under the heading.
- **New** (Quests): Quest check has Share tracked and Share all beside Collapse all, through the same sharing bar. The Share all on each zone stays.
- **Fixed** (Quests): Ask my party stays in the tracker's heading until someone's add-on answers. The game showing a nearby member with a quest no longer hides it; those circles still show.
- **Fixed** (Quests): Changing another Quest tracker setting, such as Show quest item buttons, no longer runs Track this zone's quests again. Only turning it on, or entering a zone, does.
- **Improved** (Quests): A Quest check zone with some quests tracked and some not shows both Untrack all and Track all, with the zone name still ending before the buttons.

## 0.6.7 · 2026-12-12 · Quest tracker: the game's tracker stays hidden, and tidier rows (prototype, unreleased)

- **Fixed** (Quests): The game's own quest tracker no longer shows through ours in fights or when you target an enemy.
- **Improved** (Quests): The quest item button sits inside the quest's row, at the right under the objective counts.
- **Improved** (Quests): The gold "?" on a finished quest moves to the second line, before Ready to turn in, in the tracker and Quest check, so titles stay lined up.
- **Improved** (Quests): Each Quest check zone has one button, Track all or Untrack all, and the zone name no longer runs under it.

## 0.6.6 · 2026-12-12 · Quest check: icons like the tracker's, the turn-in mark and Pin everywhere (prototype, unreleased)

- **Improved** (Quests): Quest check shows icons in place of the Track and Share buttons, the same as the tracker's, from the right: Focus, Pin, Map, Share, then a Track tick. Bright is on, faint is off, and the columns line up.
- **New** (Quests): Quest check shows the game's gold turn-in mark before a finished quest's title, as the tracker does.
- **Improved** (Quests): Pin shows on every tracked quest whether or not Track this zone's quests is on. A pin keeps the quest tracked on zone changes while that setting is on.

## 0.6.5 · 2026-12-12 · Quest tracker: zone tracking, pins, failed quests and the game's colours (prototype, unreleased)

- **New** (Quests): Track this zone's quests, off by default: when you enter a zone its quests are tracked and the rest untracked, keeping your focused and pinned quests. This zone is the game's own answer, the quests on your current map.
- **New** (Quests): A Pin on each tracked quest while Track this zone's quests is on. A pinned quest stays tracked in every zone. The icons now sit in fixed columns from the right: Focus, Pin, Map, Share.
- **New** (Quests): Track all and Untrack all on each zone heading in Party quests, shown only when they'd change something.
- **New** (Quests): A failed quest shows the game's dim red Failed in place of its objectives.
- **Improved** (Quests): Click the Quests heading of the tracker to open the Party quests window.
- **Fixed** (Quests): Quest title colours follow the game's own difficulty rating for your level, so they match the quest log instead of showing some green quests grey.

## 0.6.4 · 2026-12-12 · Quest tracker: party in the game's party-frame order (prototype, unreleased)

- **Improved** (Quests): The tracker lists your party in the same order as the game's party frames, top to bottom, so the dots, their names on hover and the names line read the same way as the frames.

## 0.6.3 · 2026-12-12 · Quest tracker: the game's turn-in mark and a closer right edge (prototype, unreleased)

- **New** (Quests): A finished quest shows the game's gold turn-in mark before its title, and its objectives fold into Ready to turn in, as the game's tracker does.
- **Fixed** (Quests): Finished quests are recognised when the game says so through any of its own checks, so Ready to turn in shows on WoW Forever too.
- **Improved** (Quests): The tracker keeps room for its scroll bar only while the list scrolls, so the right edge matches the left.

## 0.6.2 · 2026-12-12 · Quest tracker: right-click menus, focus, difficulty colours and Professions (prototype, unreleased)

- **New** (Quests): Right-click a tracked quest for the same choices as the game's tracker: Focus, Open quest details, Open on the map, Share with your party, Untrack and Abandon. Abandon opens the game's own confirmation. Right-click a tracked recipe to untrack it. A choice this client doesn't have is left out.
- **New** (Quests): The quest you're focused on, the one the game's arrow follows, has a gold focus icon and a gold edge, like the game's tracker marks it. The focus icon on the other quests focuses that one. It follows the game, so focusing from the map moves it too.
- **Improved** (Quests): Quest titles are back in the game's difficulty colours (grey, green, yellow, orange, red), from the game's own function. A finished quest keeps its colour and shows Ready to turn in.
- **Improved** (Quests): Recipes is now Professions in the tracker, and Tracked professions in Settings, as in the game.
- **Fixed** (Settings): On the Quest tracker page a setting's note could be cut short with the page's note drawn over it. Each row now fits its whole note, and the page note follows the last setting.

## 0.6.1 · 2026-12-12 · Quest tracker: recipes, scrolling, party circles, map and quest item buttons (prototype, unreleased)

- **Fixed** (Quests): With our quest tracker on, recipes you track from a profession window disappeared, because on WoW Forever they live in the game's tracker that ours hides. Ours now shows them under the quests, each with its reagents and how many you carry out of how many it needs.
- **Fixed** (Quests): A long list no longer runs off the screen. The tracker stops a little above the bottom of the screen; past that the mouse wheel scrolls it while the pointer is over it, with a thin bar and how many more are below.
- **Fixed** (Quests): Long quest titles stop before Share and end in "..." instead of running under it, and a finished quest shows a green title with Ready to turn in rather than (Complete). With the background on, there is room inside the gold edge so text and buttons don't touch it.
- **New** (Quests): Quest item buttons like the game's tracker: a quest with a usable item shows it to the left of the quest. Click to use it; it turns red when the target is out of range and shows its cooldown. The game only lets add-ons set these up outside a fight, so during a fight the tracker keeps its layout and catches up after.
- **New** (Quests): Your party shows as a row of small circles in each member's colour: full has it, shaded done, dotted ring not done, plain ring no answer. Hover them for names. Settings, Quest tracker can switch back to names and pick the four colours, which follow group position so nothing is saved by name.
- **New** (Quests): Map and Share are small icons in a column of their own on the right, so titles stop before them. The map icon opens the world map on the quest with the game's own functions, where this client has them.
- **Improved** (Quests): Ask my party sits in the tracker's heading until someone answers, instead of a row of no answer under every quest. The heading also has a fold button, and shift-drag moves the tracker; Settings, Quest tracker, Reset puts it back.
- **Improved** (Quests): Objective counts line up on the right. Settings, Quest tracker adds Tallest it gets (to the screen's bottom, half or a third) and Tracked recipes (in ours, or left in the game's tracker while ours shows the quests). The Settings list scrolls when a category has more rows than fit.

## 0.6.0 · 2026-12-12 · Quest tracker with party answers, and Track in Quest check (prototype, unreleased)

- **New** (Quests): An optional quest tracker, off unless you turn it on in Settings, Quest tracker. It takes the game's tracker's place, see-through like the game's, and adds your party's Quest check answers and Share under each quest. Hovering a quest shows the parchment quest popup. Turning it off brings the game's tracker back.
- **New** (Quests): Settings, Quest tracker can put a background behind it, from 20% to solid, and turn the party line or Share off.
- **New** (Quests): Quest check has Track on each quest. It adds the quest to the game's watch list or takes it off, so it shows in either tracker. The game's limit on tracked quests still applies.

## 0.5.0 · 2026-12-12 · Share only where it helps, Share all, and Quests on the mini recorder (prototype, unreleased)

- **Improved** (Quests): Quest check shows Share only when you're in a group and someone might still take the quest. It goes away once everyone who answered has done it or already has it. A quest the game won't let you share now says so.
- **New** (Quests): A zone with two or more quests to share has a Share all button. It first tells your party's add-ons which quests are coming, then shows a sharing bar: each press of Share next shares one quest, since the game shares one at a time. Stop ends it.
- **New** (Quests): When a party member presses Share all you get a notice with Review them or Not now. Review them lists their quests; the one the game is offering now shows Here now with Accept and Decline, the same as the game's own quest window. There is no Accept all. You can turn the notice off in Settings, Privacy.
- **Improved** (Quests): Party quests lists its zones A to Z ("The" counts) instead of the game's order, which puts the zone you're in first. Each zone's quests stay in quest log order.
- **New** (Recorder): The mini recorder's small buttons are on two rows and include Quests (Quest check) and Settings.
- **New** (Quests): When a party member has a newer Adventure Chronicler, one line in chat says so and where to download it. Only the version number is sent, and only with an Ask my party or an answer.

## 0.4.9 · 2026-12-12 · Collapse all zones in Quest check (prototype, unreleased)

- **New** (Quests): Quest check has a Collapse all button above the zones in Party quests once your log covers two or more zones. When every zone is folded it reads Expand all. Clicking one zone's heading still folds or opens just that zone.

## 0.4.8 · 2026-12-10 · Quest popups in Review, and moving kept popups (prototype, unreleased)

- **Improved** (Review): Hovering a quest in the details panel shows the same parchment quest popup as Quest check. A quest still in your log shows the game's details; one you've turned in or dropped shows what the session recorded: its text, objectives, the rewards offered and the XP and money you got.
- **New** (Quests): A kept quest popup can be dragged anywhere on screen. It closes with the window its quest is in, and opens beside the quest again next time.

## 0.4.7 · 2026-12-10 · The game's own parchment (prototype, unreleased)

- **Improved** (Windows): What's new, the session titles, Export and the text boxes use the game's own parchment and ink for your Quest Text Contrast setting, so they match the quest log and the quest popup. Where the game has no parchment art, the add-on's own stays.

## 0.4.6 · 2026-12-10 · Parchment follows Quest Text Contrast (prototype, unreleased)

- **Fixed** (Quests): Reward items in the quest popup sit on a dark plate, like the game's own quest rewards, so their names are easy to read on the parchment.
- **Fixed** (Settings): In Options, a setting whose name or explanation takes two lines no longer runs into the one below it.
- **New** (Windows): The parchment in What's new, the session titles, Export and the text boxes follows your Quest Text Contrast setting (Options, Accessibility), like the quest popup: Brown, White and Grey parchment with darker ink, or a dark page with pale text on Black. Default looks as before, and changing the setting repaints open windows.

## 0.4.5 · 2026-12-10 · Quest popups like the map, Recorder fits (prototype, unreleased)

- **Fixed** (Recorder): While recording, Pause, Bookmark, Review, Quests and Settings no longer run past the window's edges: when they don't fit on one row, Pause and Bookmark get a row of their own.
- **New** (Recorder): A recent entry or session title too long for the window ends in "..."; hover it to see the whole text in a small popup.
- **New** (Quests): Hovering a quest in Quest check shows a popup laid out like the map's quest details: objectives with progress, the description, and the rewards as item cards with XP and money. It uses the game's parchment and follows your Quest Text Contrast setting (Options, Accessibility).
- **Improved** (Quests): Reward items moved from their own line under each quest into the popup. Hover an item for the game's tooltip with the Equipped compare; shift-click to link it.
- **New** (Settings): Quest popups stay open like the website's: click the quest, or rest on it for the time set in Options, Windows (1 second unless you change it; Only when I click turns the timer off). Escape, its X or a click elsewhere closes it.

## 0.4.4 · 2026-12-09 · Party quests by zone, with counts and Share (prototype, unreleased)

- **Improved** (Quests): Party quests groups your quests under the same zone headings as your quest log, each with how many quests it has and how many you could share. Click a heading to fold it.
- **New** (Quests): Counts at the top of Party quests: for each party member who answered, how many of your quests they've done, have or haven't done.
- **New** (Quests): A Share button on each quest you can share, the same as the quest log's Share: the game offers it to your party and each member accepts or declines.
- **Improved** (Quests): When a party member asks about your quests, the question now opens in an Adventure Chronicler window, with Answer, Always answer and Not now.

## 0.4.3 · 2026-12-09 · Party quests answers on WoW Forever (prototype, unreleased)

- **Fixed** (Quests): Ask my party now gets answers on WoW Forever. Party members' asks and answers come from their full first and second name, which the add-on didn't match to your group before, so everyone showed No answer. Other game editions keep using one name.
- **Improved** (Quests): If the game won't send your ask (too many messages, an instance or fight, or an account that can't send add-on messages), Ask my party says why instead of waiting for answers that can't come.

## 0.4.2 · 2026-12-09 · Reward items in Quest check, smoother resizing (prototype, unreleased)

- **New** (Quests): Each quest in Party quests lists its reward items. Hover an item for the game's item details, or the quest name for the quest, like in the Review window; shift-click either to link it in chat.
- **Fixed** (Quests): Resizing the Quest check window from its corner no longer makes it jump; only the corner you drag moves.

## 0.4.1 · 2026-12-09 · Quests link, Has it without the add-on, and a roomier Quest check (prototype, unreleased)

- **New** (Recorder): A Quests link in the Recorder window, beside Review and Settings, opens the Quest check window, so you don't need to remember /ac quests.
- **Fixed** (Quests): The note at the bottom of the Quest check window no longer covers the last quests in the Party quests list.
- **Improved** (Quests): The Quest check window is bigger and can be resized from its bottom-right corner; the Party quests list grows with it.
- **New** (Quests): Party quests shows Has it by itself for group members near you who have the quest in their log, even if they don't run Adventure Chronicler; it updates as their quest log changes. The game doesn't tell add-ons about other players' completed quests, so Done and Not done still come from Ask my party.

## 0.4.0 · 2026-12-09 · Quest check: have I done it, and Party quests (prototype, unreleased)

- **New** (Quests): Have I done it? Type /ac quest with a quest number or part of its name, or open /ac quests, to see whether your character has done that quest, has it in the quest log now, or hasn't done it. It uses the game's own completed-quest list. Names come from your quest log and your recorded sessions; a quest number always works.
- **New** (Quests): Party quests in the Quest check window: press Ask my party, and party members who also run Adventure Chronicler answer for each quest in your log: Done, Has it or Not done. Quests a member hasn't done show "Could share with" their name. It never shares or accepts a quest for you, and level, class and earlier quests still decide whether they can take it.
- **New** (Settings): Two Privacy settings: Answer my party's quest checks (on), and Ask me before answering someone new (on: once per party member each login). Only quest numbers and done, in my log or not done are sent, only to your own party or raid. Answers and names are kept in memory only and are forgotten when you leave the group or log out. /ac set partyanswers off turns answering off.

## 0.3.8 · 2026-11-26 · What's new is easier to read (prototype, unreleased)

- **Improved** (Windows): What's new is easier to read on its parchment: the New, Improved and Fixed labels are darker and in capitals, area names are in dark ink, and commands are dark red instead of gold.

## 0.3.7 · 2026-11-26 · Settings opens in front (prototype, unreleased)

- **Fixed** (Windows): Settings no longer opens behind the review window. Any Adventure Chronicler window you open now comes to the front.
- **Fixed** (Review): After you delete the last session, the details panel closes and Rename and Filter are hidden until there is a session again.

## 0.3.6 · 2026-11-26 · Continue a stopped session, Shift-click quests (prototype, unreleased)

- **New** (Review): Continue a session you stopped: select it in the review window and click Continue, or type /ac continue for the one you stopped last. It asks first, then the same session records again. The time it was stopped shows as a pause, a "Continued after stopping" line marks where it picks up, and nothing is assumed about the time in between.
- **Improved** (Export): A session you continue keeps its session ID, so if you already imported it, pasting the new code at the same address offers to update that story's log instead of making a second story. The export window says so.
- **Fixed** (Review): Shift-click now works on quests as well as items, in the details panel (including the quest log list at Start) and on timeline rows about one item or quest. It puts the game's link in chat where the game makes one, otherwise the name in brackets.
- **Improved** (Windows): Every main window now says Adventure Chronicler at the top. The Recorder, Settings, What's new and Report a problem windows show their own name under it in smaller text; the slim Review, Export and Note windows keep one line.

## 0.3.5 · 2026-11-26 · Event details in review, export size (prototype, unreleased)

- **New** (Review): Under the session's title, a status line with the state, time recorded, events and notes, and the export size, for example "export 6.2 KB of 512 KB". It turns amber from 400 KB and red if the session is too large to export.
- **New** (Review): Hover over an event to see more. Items show the game's own item tooltip; quests show the game's quest tooltip where WoW Forever has one, or what was recorded (level, objectives). Loot windows list each item in its quality colour.
- **New** (Review): Click an event for a details panel beside the review window with everything recorded for it: zone, instance and difficulty, quest objectives, reward choices, items and certainty. Anything not recorded says so. Shift-click an item to put its link in chat. Click the event again, or the x, to close it.
- **Improved** (Review): Instance portals that report Entered, Left, Entered within a second now show as one row, for example "Entered Scarlet Monastery [+2 enter/leave lines]". Every line is still kept and exported; the tooltip and details panel list them all, and the row's x deletes all of them.
- **Fixed** (Review): The review and What's new windows' scroll bars showed as plain dark squares on WoW Forever. They are now slim gold bars that only appear when there is more to scroll, and the mouse wheel scrolls.

## 0.3.4 · 2026-11-26 · Settings window, loot filter and What's new (prototype, unreleased)

- **Improved** (Export): The export window shows two steps: 1. Copy the code, 2. Paste the code at, with the import address in a field to copy. The Open QuestersBoard button and its second window are gone, since add-ons can't open a browser.
- **New** (Settings): A settings window (`/ac settings`, or Settings in the Adventure Recorder) with Community, Export, Options and Help tabs and the version in the corner. Options lists every setting as a tick box in categories (Export, Loot, Minimap, Privacy, Recording, Windows), with a search box and Defaults. `/ac set` still works.
- **New** (Settings): Loot filter for recording: the lowest item quality to record, and boxes to leave out quest items, trade goods or grey junk. Left-out items are not recorded at all, from then on; nothing already recorded changes. When the game doesn't say an item's type or quality, the item is kept.
- **New** (Settings): Community tab: your community's name, its invite to copy and its QuestersBoard address. A community's own build fills these in; anyone can set an invite with `/ac community https://...`.
- **New** (Review): A Filter in the review window, like the profession filter: hide entry types (Check all, Uncheck all), loot by quality (Unknown quality for items the game hasn't loaded) and "seen" loot you then received. It only hides rows; nothing is deleted and exports keep everything. The button shows how many filters are on, and its red x clears them.
- **New** (Windows): Report a problem (Help tab or `/ac report`): a short report to copy with the add-on and game versions, which settings are on and the last error the add-on caught, plus a line you type. No log, import code or names. It says where to paste it: your community's invite, or this project's GitHub issues.
- **New** (Windows): What's new (Help tab or `/ac whatsnew`): every version's changes, newest first, with Newer and Older. It opens once after an update; turn that off in Options, Windows.

## 0.3.3 · 2026-11-26 · Mini recorder and compass (prototype, unreleased)

- **Improved** (Windows): Closing the Adventure Recorder while recording now leaves the mini recorder (REC or PAUSED, the time and the small buttons) on screen. With no session open, closing it leaves only the compass on the minimap.
- **Improved** (Windows): The compass on the minimap opens the Adventure Recorder, or while a session is open, the mini recorder; from the mini recorder it opens the Adventure Recorder. Its red or gold dot still shows when recording or paused.
- **Improved** (Windows): The mini recorder's x hides it; the compass brings it back, and it shows again after a login or /reload while a session is open. If the minimap button is off, chat says once that it's still recording.
- **Improved** (Settings): The small tab and /ac set indicator hide are gone, since closing the mini recorder does the same. The chat reminders that went with them are gone too.
- **Fixed** (Recorder): On WoW Forever, a quest whose objectives weren't in the quest log yet when you accepted it gets them filled in from the next quest log updates (for up to 10 seconds). Nothing is added that the log doesn't show.

## 0.3.2 · 2026-11-25 · Forever quest log, loot and reward name fixes (prototype, unreleased)

- **Fixed** (Recorder): On WoW Forever, accepted quests now record their objectives and progress, and Start lists the quests already in your log. The add-on now reads the quest log the way Forever provides it.
- **Fixed** (Recorder): Each loot window is recorded once. Forever reported every window twice, so loot was listed twice.
- **Fixed** (Recorder): Reward items the game hadn't loaded yet get their names filled in when the game sends them, instead of staying "name not loaded yet".

## 0.3.1 · 2026-11-24 · Smaller indicator and a minimap button (prototype, unreleased)

- **New** (Recorder): The REC indicator has an x button that shrinks it to a small tab with a red (recording) or gold (paused) dot and the time. Click the tab to bring the full window back; the choice is remembered.
- **New** (Recorder): A compass button at the start of the indicator's row (and on the small tab) opens the recorder, so you don't have to type /ac.
- **New** (Windows): A compass button on the minimap opens the recorder at any time, shows a red or gold dot while a session is open, and can be dragged around the minimap. /ac set minimap off hides it.
- **New** (Settings): /ac set indicator hide hides the REC indicator completely (off by default). Chat then reminds you when recording starts, resumes or continues after login; /ac set indicator show brings it back.

## 0.3.0 · 2026-11-24 · Quest objectives and progress (prototype, unreleased)

- **New** (Recorder): Accepting a quest records its title, objectives (for example "Fixture Wolf slain: 0/8") and short objective summary. Objective progress is recorded as it changes; changes in a row for the same objective become one entry with the last count.
- **New** (Recorder): Pressing Start lists the quests already in your log, marked "already in progress".
- **New** (Settings): `/ac set questtext on` also keeps the quest giver's full text. It's off by default and left out of exports unless it's on when you export.
- **Improved** (Export): Exports use schema version 2, which adds the quest log entries. Readers that know version 2 still accept version 1 files.

## 0.2.6 · 2026-11-24 · Quick buttons on the recording indicator (prototype, unreleased)

- **New** (Recorder): The REC / PAUSED indicator has a row of small buttons: Add note, Bookmark, Pause (Resume while paused), Stop (asks first), Export and Review, each with a tooltip. `/ac set buttons off` hides the row.

## 0.2.5 · 2026-11-24 · Rename sessions in Review (prototype, unreleased)

- **New** (Review): Sessions can be renamed in the review window, including stopped ones: click the title or Rename, type, and press Enter (Escape keeps the old name). Only the title changes.
- **Improved** (Export): The Open QuestersBoard button has a default address, the placeholder `https://example.com/import`, so it works before you set your own. `/ac link https://...` replaces it and `/ac link clear` goes back to the default.

## 0.2.4 · 2026-11-24 · Export as Markdown, Text or JSON (prototype, unreleased)

- **New** (Export): The export window has a Format row: Import code (the checked code QuestersBoard reads), Markdown, Text and JSON. The last three are readable copies to keep as a file; WoW doesn't let add-ons save files, so the window suggests a file name for you to paste into. Only the import code can be imported.
- **New** (Export): The readable copies follow the same privacy settings as the import code: no chat, no other players, and no character name unless you turned it on. Notes are written out in full, and paused or missing time is shown.
- **New** (Export): An Open QuestersBoard button. WoW doesn't let add-ons open a browser, so it shows your community's QuestersBoard address ready to copy. Set it once with `/ac link https://...` (https only); it's saved with your settings on your computer.

## 0.2.3 · 2026-11-24 · Notes open on top (prototype, unreleased)

- **Fixed** (Notes): A note opened while the export window is showing comes up on top of it. Of the two, whichever was opened or clicked last is in front.
- **Fixed** (Recorder): The recorder's short list leaves out the repeat count, which got cut off ("[+1 re..."). The review window still shows it, as "[+1 repeat]" or "[+2 repeats]".

## 0.2.2 · 2026-11-24 · Rename while recording, one death at a time (prototype, unreleased)

- **New** (Recorder): The session title can be changed while recording: click it in the recorder, type, and press Enter (Escape keeps the old name). `/ac title <name>` does the same. Renaming doesn't change any observations.
- **Fixed** (Recorder): Boats, zeppelins and the moment after a reload no longer log the continent (for example "Arrived in Eastern Kingdoms") as a place you arrived in. The next real zone is logged instead.
- **Fixed** (Recorder): A death is logged once even when the client reports it twice. Another death is logged only after you've been alive in between (released and came back, or were resurrected).
- **Fixed** (Review): A bookmark with no label shows as "Bookmark" in the review list, without a trailing colon.

## 0.2.1 · 2026-11-24 · The add-on's own look (prototype, unreleased)

- **Improved** (Windows): The recorder, review, note and export windows use the add-on's own look from the mock instead of the stock frames: dark panel with a double gold border, compass emblem, serif titles, weathered parchment for the session title, a gold timeline with icons, and tall Add note, Stop (red) and Export buttons.
- **Improved** (Windows): The artwork is drawn by `tools/gen_textures.py` and shipped as TGA files in `media/`. Nothing is copied from the mock or from Blizzard files.
- **Fixed** (Windows): Long timeline entries end with "..." inside the window instead of running past the edge.

## 0.2.0 · 2026-11-24 · Recorder window (prototype, unreleased)

- **New** (Recorder): A recorder window, following panel 1 of the approved mock. `/ac` on its own, the REC indicator and the add-on menu open it. It shows whether recording is on, the session title, recorded time and the latest three entries, with Add note, Stop and Export, plus Pause, Bookmark and Review all. With no session open you can name one and press Start.
- **Improved** (Recorder): Stop asks first, because a stopped session can't be resumed.
- **New** (Settings): `/ac help` lists the commands. `/ac review` still opens the full review window.

## 0.1.1 · 2026-11-24 · Fixes from the first in-game tests (prototype, unreleased)

- **Fixed** (Recorder): Taking a flight path no longer logs the same zone arrival twice.
- **Fixed** (Export): The export window stays on top of the review window instead of letting its rows show through.
- **Improved** (Screenshots): Clean scene also hides the minimap and the names shown above characters, pets and NPCs, and restores the exact previous values afterwards. A minimap you'd already hidden stays hidden.
- **New** (Screenshots): After each screenshot, a chat message says it was saved and roughly when (the time it was requested), so the file is easy to find in the Screenshots folder.
- **Fixed** (Review): Review no longer shows a bookmark twice.

## 0.1.0 · 2026-11-24 · First prototype (prototype, unreleased)

- **New** (Recorder): First prototype for WoW Forever (interface 16001). Sessions you start yourself: start, pause, resume, stop, crash and reload recovery, and honest gaps for time that wasn't recorded.
- **New** (Recorder): Records zones, instances, encounters, quest turn-ins and reward choices, battleground results and your own deaths. Personal loot is off by default.
- **New** (Notes): Notes and bookmarks that are never silently cut off, and a review window where you can delete entries.
- **New** (Screenshots): Screenshots "as seen" and "clean scene". Clean scene restores the interface exactly afterwards.
- **New** (Export): The ACX1 export with a CRC-32 checksum, a versioned JSON schema, a reference validator and a fixed story scaffold.
