-- Adventure Chronicler: controller. Connects saved data, the session logic, capture modules and the UI.
local ADDON, ns = ...
ns = ns or {}
local S = ns.Session
local L = ns.limits

local App = { loaded = false, warnedFull = false }
ns.App = App

App.VERSION = "0.6.11"
App.DEFAULT_SETTINGS = {
  prompt_on_instance = false,   -- ask (never auto-start) when entering a dungeon or raid
  record_pvp = true,            -- battleground entry/exit/result and own deaths
  record_personal_loot = false, -- opt-in
  record_quest_text = false,    -- opt-in: the quest giver's full text (objectives are always kept)
  include_identity = false,     -- opt-in: character name and realm in exports
  include_class_level = true,   -- class and level in exports (not identifying on their own)
  indicator_buttons = true,     -- small Open, Note, Bookmark, Pause, Stop, Export, Review buttons on the mini recorder
  minimap_button = true,        -- the compass button on the minimap (Adventure Recorder, or the mini recorder
                                -- while a session is open)
  minimap_angle = 200,          -- where that button sits around the minimap, in degrees (drag it to change)
  questersboard_url = "",       -- your own import address, set with /ac link ("" = the community's, or the default)
  community_invite = "",        -- your own community invite, set with /ac community ("" = the build's)
  -- Loot filter for recording (only when record_personal_loot is on). Left-out items are never recorded.
  loot_min_quality = 0,         -- 0 Poor (everything) ... 4 Epic
  loot_skip_quest = false,
  loot_skip_trade = false,
  loot_skip_junk = false,
  whats_new_on_update = true,   -- open What's new once after the add-on is updated
  last_seen_version = "",       -- the version What's new last opened for ("" = a fresh install: not shown)
  party_quest_answers = true,   -- answer a party member's Quest check (done / in my log / not done only)
  party_quest_ask_first = true, -- ask me once per party member per login before answering them
  party_share_notice = true,    -- 0.5.0: show a notice when a party member is about to share several quests
  popup_hold_seconds = 1,       -- a quest popup stays open after the pointer rests on it this long (0 = click only)
  tracker_enabled = false,      -- 0.6.0: our quest tracker in place of the game's (off unless turned on)
  tracker_background = false,   -- a background behind it (the game's is see-through)
  tracker_bg_alpha = 60,        -- that background's strength, percent
  tracker_party = true,         -- party answers under each tracked quest
  tracker_share = true,         -- Share on tracked quests where it helps
  tracker_party_style = "circles", -- 0.6.1: the party as circles (hover for names) or as names
  tracker_colour1 = "red",      -- the circles' colours by group position (party1 to party4), never by name
  tracker_colour2 = "blue",
  tracker_colour3 = "green",
  tracker_colour4 = "purple",
  tracker_map = true,           -- the map button on each tracked quest
  tracker_items = true,         -- the quest's usable item beside it, like the game's tracker
  tracker_height = "bottom",    -- how tall the list gets before it scrolls
  tracker_recipes = "ours",     -- tracked recipes in ours, or left in the game's tracker
  tracker_collapsed = false,    -- folded down to its heading
  tracker_zone = false,         -- 0.6.5: track the quests of the zone you're in, untrack the rest
  tracker_pos = false,          -- where you shift-dragged it ({ x, y } from the top right), false = the game's spot
}

App.RETIRED_SETTINGS = { "show_indicator", "indicator_minimized" }

-- Where the export window says to paste the code when neither you (/ac link) nor the build
-- (core/community.lua) set an address. A placeholder: the public source ships no community address.
App.DEFAULT_LINK = "https://example.com/import"

-- Accepts only a plain https:// address (no spaces, quotes or WoW escape codes), up to 200 characters.
function App.validLink(url)
  if type(url) ~= "string" then return nil end
  url = url:match("^%s*(.-)%s*$")
  if #url > 200 or #url < 12 then return nil end
  if not url:lower():match("^https://[%w%-%.]+%.[%a][%w%-]*") then return nil end
  if url:find("[%s%c\"'<>|\\`]") then return nil end
  return url
end

local function community() return ns.COMMUNITY or {} end

-- The address the export window shows: yours if set and valid, then the community build's, then the default.
function App.link()
  return App.validLink(App.settings and App.settings.questersboard_url) or App.validLink(community().import_url)
    or App.validLink(App.DEFAULT_LINK)
end

-- The community invite: yours (/ac community) if set, otherwise the build's. nil when there is none.
function App.invite()
  return App.validLink(App.settings and App.settings.community_invite) or App.validLink(community().invite)
end

-- Where Report a problem says to paste the report: the community invite, otherwise the issue page.
function App.reportPlace()
  return App.invite(), App.validLink(community().issues_url)
end

function App.setInvite(url)
  if url == nil or url == "" then
    local own = App.validLink(App.settings.community_invite)
    App.print("Community invite: " .. (App.invite() or "none") .. (own and "" or " (from the add-on)"))
    return
  end
  if url == "clear" or url == "off" or url == "default" then
    App.settings.community_invite = ""
    App.print("Community invite is back to the add-on's: " .. (App.invite() or "none"))
    return
  end
  local ok = App.validLink(url)
  if not ok then
    App.print("That doesn't look like an https:// address. Example: /ac community https://example.com/invite")
    return
  end
  App.settings.community_invite = ok
  App.print("Community invite set to " .. ok)
  App.refresh()
end

-- The last error the add-on itself caught (kept until /reload or logout, never saved). Report a problem
-- shows it.
App.lastError = nil
function App.noteError(where, err)
  App.lastError = { where = tostring(where), message = tostring(err), t = App.now and App.now() or 0 }
  if App.debug then App.print("error in " .. tostring(where) .. ": " .. tostring(err)) end
end

function App.setLink(url)
  if url == nil or url == "" then
    local own = App.validLink(App.settings.questersboard_url)
    App.print("Import address: " .. (App.link() or "none") .. (own and "" or " (the add-on's)"))
    return
  end
  if url == "clear" or url == "off" or url == "default" then
    App.settings.questersboard_url = ""
    App.print("Import address is back to the add-on's: " .. (App.link() or "none"))
    return
  end
  local ok = App.validLink(url)
  if not ok then
    App.print("That doesn't look like an https:// address. Example: /ac link https://example.com/import")
    return
  end
  App.settings.questersboard_url = ok
  App.print("Import address set to " .. ok)
  App.refresh()
end

local api = _G
App.api = api

function App.now() return api.time() end

function App.print(msg)
  if api.DEFAULT_CHAT_FRAME then api.DEFAULT_CHAT_FRAME:AddMessage("|cffd9a441Adventure Chronicler:|r " .. msg) end
end

local function clientInfo()
  local version, build, _, interface = api.GetBuildInfo()
  return { flavor = "forever", version = version, build = build, interface = interface,
           locale = api.GetLocale and api.GetLocale() or nil }
end

local function characterInfo()
  local _, classFile = api.UnitClass("player")
  return { name = api.UnitName("player"), realm = api.GetRealmName and api.GetRealmName() or nil,
           class = classFile, level = api.UnitLevel("player") }
end

-- Called once SavedVariables are available.
function App.load()
  api.AdventureChroniclerDB = type(api.AdventureChroniclerDB) == "table" and api.AdventureChroniclerDB or {}
  local acct = api.AdventureChroniclerDB
  acct.schema = acct.schema or 1
  acct.settings = type(acct.settings) == "table" and acct.settings or {}
  -- Settings from before 0.3.4 have no last_seen_version: that's an update, so What's new shows once.
  if acct.settings.last_seen_version == nil and next(acct.settings) ~= nil then
    acct.settings.last_seen_version = "older"
  end
  for k, v in pairs(App.DEFAULT_SETTINGS) do if acct.settings[k] == nil then acct.settings[k] = v end end
  -- Retired in 0.3.3: the small tab and /ac set indicator hide (closing the mini recorder does that now).
  for _, k in ipairs(App.RETIRED_SETTINGS) do acct.settings[k] = nil end
  App.settings = acct.settings
  api.AdventureChroniclerCharDB = S.migrateStore(api.AdventureChroniclerCharDB)
  App.db = api.AdventureChroniclerCharDB
  -- 0.6.5: pinned quests, per character, by quest ID only.
  api.AdventureChroniclerPins = type(api.AdventureChroniclerPins) == "table" and api.AdventureChroniclerPins or {}
  App.pins = api.AdventureChroniclerPins
  App.loaded = true
end

-- Called at PLAYER_LOGIN: record any gap since the last save and tell the player.
function App.recover()
  local s, how, gap = S.recover(App.db, App.now(), App.db.last_seen)
  if s then
    if how == "auto_paused" then
      App.print(string.format("Your session was paused because the game was closed for %s. Type /ac resume to "
        .. "continue it or /ac stop to end it.", ns.util.formatDuration(gap or 0)))
    else
      App.print("Recording continues (" .. s.state .. ").")
    end
  end
  App.checkWhatsNew()
  App.refresh()
end

function App.onLogout()
  if App.db then App.db.last_seen = App.now() end
end

function App.refresh()
  if ns.ui and ns.ui.indicator then ns.ui.indicator.update() end
  if ns.ui and ns.ui.minimap then ns.ui.minimap.update() end
  if ns.ui and ns.ui.review and ns.ui.review.refresh then ns.ui.review.refresh() end
  if ns.ui and ns.ui.recorder and ns.ui.recorder.refresh then ns.ui.recorder.refresh() end
  if ns.ui and ns.ui.settings and ns.ui.settings.refresh then ns.ui.settings.refresh() end
  if ns.ui and ns.ui.tracker and ns.ui.tracker.apply then ns.ui.tracker.apply() end
end

-- Capture modules call this. Records only while a session is recording (markers also while paused).
function App.record(obs, opts)
  if not App.loaded then return end
  local result = S.observe(App.db, App.now(), obs, opts)
  if result == "dropped" and not App.warnedFull then
    App.warnedFull = true
    App.print(string.format("This session reached %d observations. New ones are counted but not kept. "
      .. "Your notes are not affected.", L.max_observations))
  end
  return result
end

App.ctx = {
  api = api,
  now = function() return App.now() end,
  active = function() return App.db ~= nil and S.active(App.db) ~= nil end,
  record = function(obs, opts) return App.record(obs, opts) end,
  amend = function(key, data) return S.amendLast(App.db, App.now(), key, data) end,
  fillItemName = function(itemID, name) return S.fillItemName(App.db, App.now(), itemID, name) end,
  settings = setmetatable({}, { __index = function(_, k) return App.settings and App.settings[k] end }),
  onInstanceEnter = function(inst) App.onInstanceEnter(inst) end,
  notify = function(msg) App.print(msg) end,
}

function App.onInstanceEnter(inst)
  if not App.settings.prompt_on_instance or S.active(App.db) then return end
  if inst and (inst.type == "party" or inst.type == "raid") and api.StaticPopup_Show then
    api.StaticPopup_Show("ADVENTURECHRONICLER_START_PROMPT", inst.name or "this instance")
  end
end

-- ------------------------------------------------------------- commands

local messages = {
  active = "A session is already open. Use /ac stop first.",
  no_session = "No session is open. Use /ac start.",
  not_recording = "The session isn't recording.",
  not_paused = "The session isn't paused.",
  title_too_long = "That session name is too long (" .. L.max_title_chars .. " characters at most).",
  full_no_stopped = "You have " .. L.max_sessions .. " sessions and none is stopped. Stop or delete one first.",
}

function App.start(title)
  local info = { client = clientInfo(), character = characterInfo(), title = title }
  local s, why, oldest = S.start(App.db, App.now(), info)
  if not s and why == "full" then
    local old = App.db.sessions[oldest]
    if api.StaticPopup_Show then
      local warn = S.hasUnexportedNotes(old) and " It has notes that were never exported." or ""
      api.StaticPopup_Show("ADVENTURECHRONICLER_REMOVE_OLDEST", warn, nil, { id = oldest, title = title })
    end
    return
  end
  if not s then App.print(messages[why] or why) return end
  App.warnedFull = false
  -- Record where the session begins.
  if ns.capture.zones then ns.capture.zones.reset(); ns.capture.zones.check(App.ctx) end
  if ns.capture.quests then pcall(ns.capture.quests.snapshot, App.ctx) end
  App.print("Recording started. /ac pause, /ac note, /ac mark, /ac stop.")
  if ns.ui and ns.ui.indicator then ns.ui.indicator.closed = false end
  App.refresh()
end

App.CONTINUE_WHY = {
  active = "Stop the current session first.",
  full = "This session is full.",
  not_stopped = "Only a stopped session can be continued.",
  not_found = "That session is gone.",
}

App.MERGE_WHY = {
  few = "Tick two or more recordings to merge.",
  not_found = "One of those recordings is gone.",
  not_stopped = "Only stopped recordings can be merged. Stop the current one first.",
  full = "There's no room for another recording. Delete one first.",
  too_big = "Those recordings together hold more than one recording can. Tick fewer.",
}

-- Merge stopped recordings into a new one (review window, 0.6.10). The originals are kept.
function App.merge(ids)
  local m, why = S.merge(App.db, App.now(), ids)
  if not m then App.print(App.MERGE_WHY[why] or why) return nil end
  App.print("Merged " .. #ids .. " recordings into " .. m.title .. ". The originals are still there.")
  if ns.ui and ns.ui.review then
    ns.ui.review.picking, ns.ui.review.picked, ns.ui.review.selected = false, {}, m.id
  end
  App.refresh()
  return m
end

-- Continue a stopped session (review window or /ac continue). confirmed = the player said yes.
function App.continue(id, confirmed)
  local s = id and App.db.sessions[id] or S.lastStopped(App.db)
  if not s then App.print("There's no stopped session to continue.") return end
  local ok, why = S.canContinue(App.db, s.id)
  if not ok then App.print(App.CONTINUE_WHY[why] or why) return end
  if not confirmed and api.StaticPopup_Show then
    api.StaticPopup_Show("ADVENTURECHRONICLER_CONTINUE", s.title ~= "" and s.title or "Untitled", nil, { id = s.id })
    return
  end
  local _, gap = S.continue(App.db, App.now(), s.id)
  App.warnedFull = false
  -- A visible line where it picks up again. Nothing is assumed about the time in between.
  local n = S.addNote(s, App.now(), "Continued after stopping (stopped " .. S.shortDuration(gap) .. ")", "bookmark")
  if n then
    App.record({ type = "marker.bookmark", certainty = "confirmed", data = { note_id = n.id } },
      { allow_paused = true })
  end
  if ns.capture.zones then ns.capture.zones.reset(); ns.capture.zones.check(App.ctx) end
  if ns.capture.quests and ns.capture.quests.rebase then pcall(ns.capture.quests.rebase, App.ctx) end
  App.print("Recording continues in " .. (s.title ~= "" and s.title or "Untitled")
    .. ". The time it was stopped shows as a pause.")
  if ns.ui and ns.ui.indicator then ns.ui.indicator.closed = false end
  App.refresh()
  if ns.ui and ns.ui.recorder and ns.ui.recorder.open then ns.ui.recorder.open() end
end

function App.removeOldestThenStart(id, title)
  S.deleteSession(App.db, id)
  App.start(title)
end

function App.pause()
  local s, why = S.pause(App.db, App.now(), "player")
  App.print(s and "Paused. Nothing is recorded until /ac resume." or messages[why])
  App.refresh()
end

function App.resume()
  local s, why = S.resume(App.db, App.now())
  App.print(s and "Recording resumed." or messages[why])
  App.refresh()
end

function App.stop()
  local s, why = S.stop(App.db, App.now())
  if s then
    App.print("Session stopped. /ac review to look it over, /ac export to copy it.")
  else
    App.print(messages[why])
  end
  if ns.ui and ns.ui.indicator then ns.ui.indicator.closed = false end
  App.refresh()
end

function App.rename(title, id)
  local s = id and App.db.sessions[id] or S.active(App.db)
  if not s then App.print(messages.no_session) return end
  local ok, why = S.rename(s, App.now(), title)
  if not ok then App.print(messages[why] or why) return end
  App.print(s.title ~= "" and ("Session renamed: " .. s.title) or "Session name cleared.")
  App.refresh()
end

function App.note(text)
  local s = S.active(App.db)
  if not s then App.print(messages.no_session) return end
  if text and text ~= "" then
    local n, why, len, limit = S.addNote(s, App.now(), text, "note")
    if n then App.print("Note saved.")
    elseif why == "too_long" then
      App.print(string.format("That note is %d characters; the limit is %d. Use /ac note on its own for the editor.",
        len, limit))
    else App.print(why == "too_many" and "This session has the most notes it can hold." or "Nothing to save.") end
  elseif ns.ui and ns.ui.notes then
    ns.ui.notes.open(s.id)
  end
  App.refresh()
end

function App.mark(label)
  local s = S.active(App.db)
  if not s then App.print(messages.no_session) return end
  local n, why = S.addNote(s, App.now(), label or "", "bookmark")
  if n then
    App.record({ type = "marker.bookmark", certainty = "confirmed", data = { note_id = n.id } },
      { allow_paused = true })
    App.print("Bookmark added.")
  else
    App.print(why == "too_long" and "That bookmark label is too long." or "Couldn't add a bookmark.")
  end
  App.refresh()
end

function App.shot(preset)
  local ok, why = ns.capture.screenshot.take(App.ctx, preset)
  if not ok then
    local msg = {
      in_combat = "Clean scene isn't available in combat. Try again when combat ends.",
      busy = "A screenshot is already being taken.",
      unknown_preset = "Use /ac shot (as seen) or /ac shot clean.",
      unavailable = "Screenshots aren't available.",
    }
    App.print(msg[why] or why)
  end
end

function App.export(id)
  local s = id and App.db.sessions[id] or S.active(App.db)
  if not s then
    local last = App.db.order[#App.db.order]
    s = last and App.db.sessions[last]
  end
  if not s then App.print("There are no sessions to export.") return end
  local text, why, size = ns.Export.toText(s, App.settings, App.VERSION)
  if not text then
    if why == "too_large" then
      App.print(string.format("This session is too large to export (%d KB; the limit is %d KB). "
        .. "Delete some observations in /ac review.", math.ceil(size / 1024), L.max_export_bytes / 1024))
    else
      App.print("Export failed. Please report this with /ac version.")
    end
    return
  end
  local before = s.exported_at ~= nil
  s.exported_at = App.now()
  if ns.ui and ns.ui.export then ns.ui.export.open(text, s, before) end
end

function App.review()
  if ns.ui and ns.ui.review then ns.ui.review.open() end
end

function App.settingsWindow(tab)
  if ns.ui and ns.ui.settings then ns.ui.settings.open(tab) end
end

function App.whatsNew(version)
  if ns.ui and ns.ui.whatsnew then ns.ui.whatsnew.open(version) end
end

-- After an update (not on a fresh install), open What's new once, unless that's turned off.
-- Returns true if it opened.
function App.checkWhatsNew()
  local seen = App.settings.last_seen_version
  App.settings.last_seen_version = App.VERSION
  if seen == nil or seen == "" or seen == App.VERSION then return false end
  if App.settings.whats_new_on_update ~= true then return false end
  App.whatsNew(App.VERSION)
  return true
end

-- Quest check (0.4.0). "/ac quest 1234" or "/ac quest wolves" says in chat; no text opens the window.
function App.questCheck(query)
  query = query or ""
  if query == "" then
    if ns.ui and ns.ui.questcheck then ns.ui.questcheck.open() end
    return
  end
  local QC = ns.questcheck
  local hits, why, n = QC.selfCheck(api, App.db, query)
  if why == "not_found" then
    App.print("No quest you've seen matches \"" .. query .. "\". Try its quest number: /ac quest 1234.")
  elseif why == "too_many" then App.print(n .. " quests match. Type more of the name, or /ac quests.")
  elseif why == "empty" then App.print("Usage: /ac quest <quest number or part of its name>")
  else for _, h in ipairs(hits) do App.print(QC.selfLine(h)) end end
end

function App.partyQuests()
  if ns.ui and ns.ui.questcheck then ns.ui.questcheck.open() end
end

-- Add-on messages and group changes for Party quests. Never recorded in a session.
function App.onAddonMessage(prefix, msg, channel, sender)
  local QC = ns.questcheck
  local r = QC.onMessage(api, App.settings, App.now(), prefix, msg, channel, sender, function(who, n, go)
    if ns.ui and ns.ui.partyprompt then
      ns.ui.partyprompt.show(who, n, go)   -- 0.4.4: themed like the other windows
    elseif api.StaticPopup_Show then
      api.StaticPopup_Show("ADVENTURECHRONICLER_PARTY_ANSWER", who, tostring(n), { go = go })
    end
  end)
  if (r == "stored" or r == "reply") and ns.ui and ns.ui.questcheck then ns.ui.questcheck.refresh() end
  if (r == "stored" or r == "reply") and ns.ui and ns.ui.tracker then ns.ui.tracker.refresh() end
  if r == "notice" and ns.ui and ns.ui.sharedquests then ns.ui.sharedquests.notice() end
  if r == "notice_more" and ns.ui and ns.ui.sharedquests then ns.ui.sharedquests.refresh() end
  if r == "newer" then App.tellNewer(QC.newer) end
  return r
end

-- The add-on page, where Download is (0.5.0): the community's QuestersBoard add-on page, otherwise the
-- public releases page next to the issue page. nil when neither is known.
function App.addonPage()
  local board = App.validLink(community().board_url)
  if board then return (board:gsub("/+$", "")) .. "/addon" end
  local issues = App.validLink(community().issues_url)
  if issues and issues:find("/issues$") then return (issues:gsub("/issues$", "/releases")) end
  return nil
end

-- One chat line per login when a party member has a newer version (0.5.0). Only the version number came
-- over; nothing is downloaded or changed for you.
App.toldNewer = nil
function App.tellNewer(v)
  if not v or App.toldNewer then return false end
  App.toldNewer = v
  local page = App.addonPage()
  App.print("A newer Adventure Chronicler (" .. v .. ") is out; you have " .. App.VERSION .. "."
    .. (page and (" Download it from " .. page) or " Download it from your community's add-on page."))
  return true
end

-- The game is offering you a quest, or closed its quest window, or you accepted one (0.5.0): for the Shared
-- quests window. Only quests from a party member's Share all notice are looked at.
function App.onQuestOffer(event, ...)
  local QC = ns.questcheck
  local changed = false
  if event == "QUEST_DETAIL" then
    local id = api.GetQuestID and api.GetQuestID() or nil
    local title = api.GetTitleText and api.GetTitleText() or nil
    changed = QC.offered(api, id, title)
  elseif event == "QUEST_FINISHED" then
    changed = QC.incoming ~= nil and QC.incoming.current ~= nil
    QC.offerClosed()
  elseif event == "QUEST_ACCEPTED" then
    local a, b = ...
    changed = QC.onAccepted(api, b or a)
  end
  if changed and ns.ui and ns.ui.sharedquests then ns.ui.sharedquests.refresh(event == "QUEST_DETAIL") end
  return changed
end

function App.onRoster()
  ns.questcheck.onRoster(api)
  if ns.ui and ns.ui.questcheck then ns.ui.questcheck.refresh() end
  if ns.ui and ns.ui.tracker then ns.ui.tracker.refresh() end
end

-- /ac perf (0.6.11): this add-on's memory, and its CPU time when the game's script profiling is on.
-- Only the game's own counters; nothing is sent anywhere.
local function addonFn(name)
  return (api.C_AddOns and api.C_AddOns[name]) or api[name]
end
local function cvar(name)
  local f = (api.C_CVar and api.C_CVar.GetCVar) or api.GetCVar
  if not f then return nil end
  local ok, v = pcall(f, name)
  return ok and v or nil
end
function App.perfReport()
  local lines = {}
  local upd, mem = addonFn("UpdateAddOnMemoryUsage"), addonFn("GetAddOnMemoryUsage")
  if upd and mem then
    pcall(upd)
    local ok, kb = pcall(mem, "AdventureChronicler")
    if ok and type(kb) == "number" then
      lines[#lines + 1] = string.format("Memory: %s KB.", ns.questcheck.thousands(kb))
    end
  end
  if #lines == 0 then lines[1] = "Memory: the game doesn't say." end
  local cpu = addonFn("GetAddOnCPUUsage")
  if tostring(cvar("scriptProfile")) == "1" and cpu then
    local updCpu = addonFn("UpdateAddOnCPUUsage")
    if updCpu then pcall(updCpu) end
    local ok, ms = pcall(cpu, "AdventureChronicler")
    local secs = api.GetTime and api.GetTime() or nil
    if ok and type(ms) == "number" then
      lines[#lines + 1] = string.format("CPU: %s ms since loading%s.", ns.questcheck.thousands(ms),
        secs and secs > 0 and string.format(" (%.2f ms a second)", ms / secs) or "")
    end
  else
    lines[#lines + 1] = "CPU: shown only while the game's script profiling is on (/console scriptProfile 1, "
      .. "then /reload). Turn it off afterwards (/console scriptProfile 0), as it slows every add-on a little."
  end
  local n = 0
  for _ in pairs((App.db and App.db.sessions) or {}) do n = n + 1 end
  lines[#lines + 1] = string.format("Recordings kept: %d. Recording now: %s.", n,
    (App.db and S.active(App.db)) and "yes" or "no")
  return lines
end
function App.perf()
  for _, line in ipairs(App.perfReport()) do App.print(line) end
end

function App.reportProblem()
  if ns.ui and ns.ui.report then ns.ui.report.open() end
end

-- What Report a problem lists. Nothing identifying: no log, import code or names.
function App.reportInfo(what)
  local version, build, _, interface = api.GetBuildInfo()
  local s = S.active(App.db)
  local I = ns.ui and ns.ui.indicator
  return {
    version = App.VERSION, client = { version = version, build = build, interface = interface },
    session = s and { state = s.state, recorded = S.recordedSeconds(s, App.now()) } or nil,
    mini_shown = I and I.frames and (function() local f = I.frames(); return f ~= nil and f:IsShown() == true end)()
      or false,
    settings = App.settings, last_error = App.lastError, what = what,
  }
end

function App.recorder()
  if ns.ui and ns.ui.recorder then ns.ui.recorder.toggle() end
end

-- What clicking the compass does, from what is on screen:
--   no session                       -> open or close the Recorder
--   session, Adventure Recorder open -> close it (the mini recorder takes over)
--   session, mini recorder showing   -> open the Recorder
--   session, mini recorder closed    -> show the mini recorder
function App.compassAction(active, recorderShown, miniShown)
  if not active then return recorderShown and "close_recorder" or "open_recorder" end
  if recorderShown then return "close_recorder" end
  if miniShown then return "open_recorder" end
  return "show_mini"
end

App.COMPASS_TIPS = {
  open_recorder = "Click to open the Recorder.",
  close_recorder = "Click to close the Recorder.",
  show_mini = "Click to show the mini recorder.",
}

local function compassState()
  local R, I = ns.ui and ns.ui.recorder, ns.ui and ns.ui.indicator
  local active = S.active(App.db) ~= nil
  local recorderShown = R and R.isShown and R.isShown() or false
  local miniShown = active and I and I.visible and I.visible(true, recorderShown, I.closed) or false
  return App.compassAction(active, recorderShown, miniShown)
end

function App.compassTip() return App.COMPASS_TIPS[compassState()] end

function App.compass()
  local action = compassState()
  local R, I = ns.ui.recorder, ns.ui.indicator
  if action == "open_recorder" then R.open()
  elseif action == "close_recorder" then R.close()
  else I.reopen() end
  App.refresh()
end

_G.AdventureChronicler_OnCompartmentClick = function() App.compass() end -- luacheck: ignore

return App
