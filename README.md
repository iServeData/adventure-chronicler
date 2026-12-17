# Adventure Chronicler

Adventure Chronicler (a provisional name) is a World of Warcraft addon for WoW Forever. You turn it on when you
want to remember an adventure. It notes the places you visit, the quests you turn in, the bosses you fight and
your battleground results, along with notes and bookmarks you write. When you're done, you can copy the session
out as a checked text export and turn it into a story. The story can be a private QuestersBoard Chronicle draft
or a Markdown, text or HTML file.

> Status: prototype, version 0.3.3. It has had **seven partial in-game test runs** (Windows; see [docs/test_results.md](docs/test_results.md)). The automated tests run
> against a mocked game API (see [docs/testing.md](docs/testing.md)).

## What it does and doesn't do

- It only records while you've started a session. While it's recording or paused, the compass button on
  the minimap shows a red (recording) or gold (paused) dot, and the mini recorder (REC / PAUSED, the time
  and small buttons) shows whenever the Recorder window is closed. The mini recorder's x hides it.
  It comes back from the compass and after a login or `/reload`. If the minimap button is off, closing the
  mini recorder says once in chat that it's still recording.
- The compass button on the minimap opens the Recorder, or while a session is open, the mini
  recorder (its first button opens the Recorder). Drag it around the minimap;
  `/ac set minimap off` hides it, and `/ac` always works.
- It records your own activity: zones, instance entry and exit, boss encounter results, quests you accept
  with their objectives and progress, quest turn-ins and reward choices, battleground results, your own deaths, and bookmarks.
- Off by default: personal loot, your character name and realm in exports, and the "start recording?" prompt
  when you enter an instance.
- Never recorded: chat or whispers, other players' names, Battle.net identifiers, party member names, the
  combat log. No telemetry, network access or automation. Exporting means you copy text yourself.
- Quest check (0.4.0): `/ac quest <number or name>` says whether you've done a quest. In the Quest check
  window, Ask my party sends the quest numbers in your log to your own party or raid through the game's add-on
  messages, and members who run the add-on answer done, in their log or not done. That's the only thing it
  ever sends, only when someone presses the button, and answers are never saved. See
  [docs/privacy.md](docs/privacy.md).
- Quest tracker (0.6.0, off unless you turn it on in Settings, Quest tracker): takes the game's tracker's
  place, see-through like it, with your party's Quest check answers and Share under each quest and an optional
  background. Track in Quest check adds a quest to the game's watch list or takes it off. Nothing extra is sent.
  Since 0.6.1 it also has party circles in your chosen colours, map and quest item buttons, tracked recipes,
  a height limit with scrolling, fold, and shift-drag to move. 0.6.2 adds right-click menus like the game's,
  a mark on the focused quest, titles in the game's difficulty colours, and Professions. 0.6.3 adds the game's
  gold turn-in mark on finished quests. 0.6.5 adds Failed on failed quests, Track this zone's quests (off by
  default) with Pin, and Track all and Untrack all on each zone in Quest check. 0.6.6 gives Quest check the
  tracker's icons and turn-in mark, and shows Pin whether or not zone tracking is on. 0.6.7 keeps the game's
  tracker hidden in fights and when targeting, puts the quest item button inside the row, moves the "?" to
  the second line, and gives each Quest check zone one Track all or Untrack all button. 0.6.8 adds
  zone dividers in the tracker, Share in its heading, Share tracked and Share all in Quest check, and both
  Track all and Untrack all on a partly tracked zone. 0.6.9 makes Track this zone's quests use the zone
  headings in your quest log, with a subzone counting as its zone. 0.6.10 keeps the tracker's height after a
  reload and adds Select and Merge in the review window to make one recording from several. 0.6.11 stops
  reading the quest log while nothing is recording and adds `/ac perf`.
- It records what the game reports and labels how sure it is (confirmed, seen, probably, uncertain). Entering
  a dungeon isn't treated as clearing it. Seeing a reward isn't treated as receiving it. One boss kill is one
  boss kill.

## Commands

| Command | What it does |
| --- | --- |
| `/ac` | Open or close the recorder window |
| `/ac start [name]` | Start a session |
| `/ac pause` / `/ac resume` | Pause or continue recording |
| `/ac note [text]` | Add a note. With no text, it opens the editor. |
| `/ac mark [label]` | Add a bookmark |
| `/ac title <name>` | Rename the session that is open (or click the title in the recorder). Any session, stopped too, can be renamed from its title in `/ac review` |
| `/ac shot` / `/ac shot clean` | Take a screenshot as seen, or a clean scene (outside combat) |
| `/ac stop` | End the session |
| `/ac continue` | Record again in the session you stopped last (asks first; the stopped time shows as a pause) |
| `/ac review` | Review, edit or delete sessions, notes and events. The line under the title shows the export size. Hover an event for a tooltip (the game's own for items); click it for everything recorded |
| `/ac export` | Show the latest session to copy: the import code for QuestersBoard, or Markdown, Text or JSON to keep as a file |
| `/ac link <https://...>` | Set the address the export window says to paste the code at. It starts as your community's address (or the placeholder `https://example.com/import` in the public build); `/ac link clear` goes back to it |
| `/ac settings` (or `/ac options`) | Open the Settings window: Community, Export, Options (searchable, by category) and Help |
| `/ac community <https://...>` | Set the invite shown on the Community tab and in Report a problem; `/ac community clear` goes back to the add-on's |
| `/ac quest <number or name>` | Have I done this quest? Says in chat: done, in your quest log, or not done |
| `/ac quests` | The Quest check window: Have I done it?, and Party quests (Ask my party) |
| `/ac report` | Report a problem: a short report to copy, with versions, settings and the last error the add-on caught. No names |
| `/ac whatsnew` | Show what changed in each version. It also opens once after an update (`/ac set whatsnew off` to stop that) |
| `/ac perf` | This add-on's memory use, and its CPU time while the game's script profiling is on (`/console scriptProfile 1`, then `/reload`; turn it off afterwards) |
| `/ac set lootquality all\|common\|uncommon\|rare\|epic` | Lowest loot quality recorded. `/ac set lootquest`, `loottrade` and `lootjunk on\|off` leave out quest items, trade goods and grey items |
| `/ac set <setting> on\|off` | Change settings (`prompt`, `pvp`, `loot`, `identity`, `classlevel`, `buttons`, `questtext`). `questtext` (off by default) also keeps the quest giver's full text. `buttons` shows or hides the small Open, Note, Bookmark, Pause, Stop, Export, Review, Quests and Settings buttons on the mini recorder (two rows). `minimap off\|on` hides or shows the minimap button |

If another addon already uses `/ac`, use `/advchron` instead.

## Game performance and safety

- No constant per-frame work. The few per-frame handlers run only while their window is shown, and the timed
  ones run once a second or five times a second. A test lists every one, so a new one has to be looked at.
- Hidden windows don't redraw. Bursts of quest updates become one tracker redraw, which waits until a fight
  ends when the game requires it.
- It doesn't listen to the combat log, health, power or auras, and while nothing is recording it doesn't read
  your quest log.
- It never runs outside code, sends chat, casts or uses actions. Party quest checks are the only add-on
  messages; those from outside your group are ignored, and only quest numbers within set limits are accepted.
- Every handler is wrapped, so an error is noted for `/ac report` and the rest of your interface keeps working.
- `/ac perf` shows what it costs on your PC, using the game's own counters.

## Repository layout

| Path | Contents |
| --- | --- |
| `addon/AdventureChronicler/` | The addon. This folder is all that goes in the zip. |
| `schema/` | JSON Schema for the export format |
| `reference/validator/` | Python (standard library) validator for exports |
| `reference/scaffold/` | Python story scaffold (Markdown, text, HTML or JSON for an import form) |
| `tests/` | Mocked Lua tests (busted) and the committed export fixture |
| `tools/` | Hygiene check, schema generator and zip builder |
| `docs/` | Install, privacy, schema, security, testing and design notes |

## Documentation

- [Supported clients](docs/supported_clients.md) and [compatibility](docs/compatibility.md)
- [Install](docs/install.md)
- [Privacy](docs/privacy.md)
- [Recording and export](docs/recording_and_export.md)
- [Export schema and the QuestersBoard mapping](docs/schema.md)
- [Security and threat model](docs/security.md)
- [Testing and the in-game checklist](docs/testing.md), [in-game results](docs/test_results.md)
- [Release checklist](docs/release_checklist.md)
- [Story editor specification](docs/story_editor_spec.md)
- [Future desktop companion (design only)](docs/future_companion.md)

## Rules this project follows

The addon is free, and its code is visible to anyone, as Blizzard's UI add-on policy requires. It has no ads,
donation prompts or paid features, and it doesn't automate gameplay. It's an independent project and is not
made, endorsed or supported by Blizzard Entertainment.

## Licence

No licence has been chosen yet. Until one is added, you can read the code, but no permission is granted to
copy, modify or redistribute it.
