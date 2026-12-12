# Privacy

Adventure Chronicler keeps everything on your computer, in the game's normal saved-data files. It has no
network access, no telemetry and no analytics. Nothing leaves your computer unless you copy an export and
paste it somewhere yourself, with one exception you control: Party quests (below), which talks only to your
own party or raid inside the game.

## When it records

Only between `/ac start` and `/ac stop`, and only while not paused. The compass button on the minimap shows a
red (recording) or gold (paused) dot the whole time, and the mini recorder (REC / PAUSED and the time) shows
whenever the Recorder window is closed. You can close the mini recorder with its x; it comes back
after a login or `/reload`. If you've also turned the minimap button off, chat says once that it's still
recording. If the game closes or crashes, the next login records a gap and doesn't pretend you were
recording. After a long gap the session is paused until you resume it.

## What it records

| Recorded | Default |
| --- | --- |
| Zones, instance entry and exit | On |
| Boss encounter start, end and result | On |
| Quests you accept, with their objectives and short objective summary; objective progress; the quests already in your log when you press Start | On |
| The quest giver's full quest text | **Off** (`/ac set questtext on`). Left out of exports unless it's on when you export |
| Quest reward window, reward chosen, quest turned in, reward items that appear in your bags | On |
| Battleground entry, result and exit, and your own deaths | On (`/ac set pvp off`) |
| Items shown in your own loot window | **Off** (`/ac set loot on`). The loot filter (lowest quality, quest items, trade goods, grey items) decides what is recorded: items it leaves out are never saved, so they can't be exported later. Items whose quality or type the game doesn't say are kept |
| Your notes, bookmarks and screenshot markers (not the images) | When you add them |

## What it never records

Chat, whispers, emotes, other players' names (including group, raid and battleground members and opponents),
Battle.net identifiers, the combat log, your location coordinates, or anything about other addons.

## What goes into an export

| Field | Default |
| --- | --- |
| Character class and level | Included (`/ac set classlevel off`) |
| Character name and realm | **Not included** (`/ac set identity on`) |
| Game client version, build and locale | Included, to help with compatibility |

Before you copy it, the export dialog says whether your name is included.

## Quest check and Party quests (0.4.0)

- **Have I done it?** (`/ac quest`, or the Quest check window) asks the game about your own character. Nothing
  is sent.
- **Ask my party** sends, through the game's add-on messages to your own party or raid only, the quest numbers
  in your quest log. It's sent only when you press the button.
- Party members who run Adventure Chronicler answer with one letter per quest: done, in their log or not
  done. Nothing else: no names, levels, objectives or anything from their sessions.
- Answering is a Privacy setting: **Answer my party's quest checks** (on) and **Ask me before answering
  someone new** (on: a popup, once per party member each time you log in). `/ac set partyanswers off` stops
  answering.
- Questions from anyone who isn't in your group, or on any other channel, are ignored.
- Answers and party members' names are kept in memory only, shown in the window while you're grouped, and
  forgotten when someone leaves, you leave the group, or you log out. They're never saved, recorded in a
  session or exported.
- It never shares, accepts or abandons a quest for you. Share, Share next, Accept and Decline each do one
  quest, only when you press them.
- **Share all** (0.5.0) sends your party the quest numbers you're about to share, so their add-on can list
  them. When you accept or decline one of those from the list (or accept it in the game's window), your
  add-on tells the sharer which: the quest number and accepted or declined, nothing else. **Tell me when a
  party member shares several quests** (Privacy, on) turns the notice off.
- Your add-on version number (0.5.0) goes along with an Ask my party or an answer, so a party member on an
  older version gets one chat line saying a newer one is out. Nothing is downloaded or changed for you.

## Quest tracker

The quest tracker (0.6.0) is off unless you turn it on. It reads your own quest log and the game's watch list,
and shows the party answers Quest check already has. It sends nothing and saves nothing beyond its settings.
Track and Untrack change the game's watch list, the same as shift-clicking a quest in the game's log.
Since 0.6.1 it also shows the recipes you track from a profession window, with reagent counts from your own
bags. Those are read on your computer only; nothing about them is sent or saved.
The party colours follow group position (first member, second and so on), so nothing is saved by name.
Quest item buttons are the game's own secure item buttons: the game uses the item when you click, and the
tracker's position, if you move it, is saved with your settings.
Since 0.6.2 its right-click menus call the game's own functions (focus, the quest log, the map, Untrack);
Abandon opens the game's own confirmation, so a quest is only dropped when you confirm there.
Since 0.6.5, Track this zone's quests (off by default) asks the game which of your quests are on your current map
and changes the watch list to match. Pinned quests are saved per character as quest numbers only
(AdventureChroniclerPins), and a pin is dropped once the quest leaves your log. Nothing about them is sent.

## Report a problem

`/ac report` builds a short text for you to copy and paste yourself: the add-on and game versions, whether a
session is recording and for how long, which settings are on, the last error the add-on caught (colour codes
removed, at most 200 characters) and what you type. It never includes your character name, realm, exports or
session contents, and nothing is sent anywhere.

## Screenshots

The addon never reads, stores or uploads screenshot images. It only notes that one was taken. The clean scene
preset hides the interface, the minimap, nameplates and the names above characters for a moment. **That
doesn't anonymise everything on screen.** Chat bubbles, guild banners, signs and other text in the world can
still appear. Check a
screenshot before you share it.

## Deleting

In `/ac review`, hovering an event shows the game's own item or quest tooltip, from the game data already
on your computer, and clicking it shows what was recorded. Nothing is looked up online or sent anywhere.

In `/ac review` you can delete a whole session, a single event or a note. Before you delete a session with
notes that were never exported, the addon warns you.

## AI

The addon doesn't use AI. The reference story scaffold is deterministic and doesn't use AI either. Nothing
here sends your data to an AI service. Any future feature that might do that would ask you first, every time.
