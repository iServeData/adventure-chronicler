-- Adventure Chronicler: the quest tracker (0.6.0; tracked recipes 0.6.1). Off unless you turn it on.
--
-- The game's own tracker shows the quests on its watch list. This one shows the same watch list in the same
-- place, see-through like the game's, and adds what Quest check already knows: your party's answers under
-- each quest, Share where it helps, and the parchment quest popup on hover. A background behind it, and how
-- strong, are settings. Turning it off shows the game's tracker again.
--
-- Track (in Quest check) adds a quest to the game's watch list or takes it off, with the game's own
-- functions, so it works with either tracker. The game's limit on watched quests still applies.
-- Nothing here sends anything: the party line uses the answers Quest check already has.
local _, ns = ...
ns = ns or {}

local T = {}
ns.tracker = T

T.ALPHA_CHOICES = { 20, 40, 60, 80, 100 }   -- background strength, percent
T.DEFAULT_ALPHA = 60

function T.alphaChoiceLabel(v)
  v = tonumber(v) or T.DEFAULT_ALPHA
  return tostring(v) .. "%" .. (v == 100 and " (solid)" or "")
end

-- The setting as one of the choices, else the default.
function T.alpha(v)
  v = tonumber(v)
  for _, c in ipairs(T.ALPHA_CHOICES) do if v == c then return c end end
  return T.DEFAULT_ALPHA
end

local function QC() return ns.questcheck end

-- The game's limit on watched quests, or nil when it doesn't say.
function T.limit(api)
  local n = tonumber(api.MAX_WATCHABLE_QUESTS)
  if n and n > 0 then return n end
  return nil
end

-- Whether a quest (by id and quest log index) is on the game's watch list: true, false, or nil when the
-- game won't say. Older clients go by quest log index (the global functions); WoW Forever and newer
-- clients by quest id (C_QuestLog).
function T.isWatched(api, id, index)
  if index and api.IsQuestWatched then
    local ok, r = pcall(api.IsQuestWatched, index)
    if ok then return r == true or r == 1 end
  end
  local C = api.C_QuestLog
  if C and C.GetQuestWatchType and id then
    local ok, r = pcall(C.GetQuestWatchType, id)
    if ok then return r ~= nil end
  end
  if C and C.IsQuestWatched and id then
    local ok, r = pcall(C.IsQuestWatched, id)
    if ok then return r == true end
  end
  return nil
end

-- Whether this client lets an add-on change the watch list at all.
function T.canTrack(api)
  local C = api.C_QuestLog
  return (api.AddQuestWatch and api.RemoveQuestWatch) ~= nil
      or (C and C.AddQuestWatch and C.RemoveQuestWatch) ~= nil
end

local function count(api)
  local C = api.C_QuestLog
  for _, fn in pairs({ api.GetNumQuestWatches or false, C and C.GetNumQuestWatches or false }) do
    if fn then
      local ok, n = pcall(fn)
      if ok and type(n) == "number" then return n end
    end
  end
  return nil
end
T.count = count

-- Tells the game's tracker to redraw (older clients don't do it by themselves after an add-on change).
local function redraw(api)
  if api.QuestWatch_Update then pcall(api.QuestWatch_Update) end
  if api.QuestLog_Update then pcall(api.QuestLog_Update) end
end

-- Adds the quest to the watch list or takes it off. Returns the new state (true watched, false not), or
-- nil and why: "unsupported", "limit", "refused" (the game didn't take it).
function T.toggle(api, id, index)
  if not T.canTrack(api) then return nil, "unsupported" end
  local was = T.isWatched(api, id, index)
  local C = api.C_QuestLog
  if was then
    if index and api.RemoveQuestWatch then pcall(api.RemoveQuestWatch, index)
    elseif C and C.RemoveQuestWatch then pcall(C.RemoveQuestWatch, id) end
  else
    local lim, n = T.limit(api), count(api)
    if lim and n and n >= lim then return nil, "limit" end
    if index and api.AddQuestWatch then pcall(api.AddQuestWatch, index)
    elseif C and C.AddQuestWatch then pcall(C.AddQuestWatch, id) end
  end
  redraw(api)
  local now = T.isWatched(api, id, index)
  if now == nil then return not was end
  if now == (was and true or false) then return nil, "refused" end
  return now
end

-- One line about the party for a Quest check row: "Fixturea done, Fixtureb has it", or "" when alone.
-- Only what the members' add-ons answered or the game shows; "No answer" when neither says.
function T.partyLine(q)
  local bits = {}
  for _, m in ipairs(q.members or {}) do
    bits[#bits + 1] = QC().short(m.name) .. " " .. (QC().LABEL[m.status] or ""):lower()
  end
  return table.concat(bits, ", ")
end

-- The tracker's rows: the watched quests in quest log order, each a Quest check row plus its level,
-- complete flag and objectives. Uses QC.rows, so party answers and Share come along.
function T.rows(api)
  local list, members = QC().rows(api)
  local log = {}
  if ns.capture and ns.capture.quests and ns.capture.quests.readLog then
    local ok, out = pcall(ns.capture.quests.readLog, api)
    if ok and type(out) == "table" then log = out end
  end
  -- The party in the game's party-frame order (party1 at the top), not A to Z, so the dots, names and
  -- tooltip read the same way down as the frames on the left (0.6.4).
  local units = QC().units(api) or {}
  local function slot(name) return T.position(units[name]) or 99 end
  local out = {}
  for _, q in ipairs(list) do
    if type(q.members) == "table" then
      table.sort(q.members, function(a, b)
        local x, y = slot(a.name), slot(b.name)
        if x ~= y then return x < y end
        return tostring(a.name):lower() < tostring(b.name):lower()
      end)
    end
    if T.isWatched(api, q.id, q.index) then
      local l = log[q.id] or {}
      q.level, q.complete, q.objectives = l.level, l.complete == true, l.objectives or {}
      q.failed = l.failed == true and not q.complete
      out[#out + 1] = q
    end
  end
  return out, members
end

-- The title line: "[10] Title", with (Complete) when the game says so.
function T.titleText(q)
  local lv = tonumber(q.level)
  return (lv and lv > 0 and ("[" .. lv .. "] ") or "") .. (q.title or "")
end

-- Tracked recipes (0.6.1). On WoW Forever the game's tracker also shows the recipes you track from a
-- profession window, so while ours stands in for it, ours shows them too: each recipe's name and its
-- reagents with how many you carry and how many it needs. All from the game's own functions; when the game
-- doesn't say a reagent's name yet (not loaded), the line says so instead of guessing.
local function itemName(api, id)
  local C = api.C_Item
  for _, fn in ipairs({ C and C.GetItemNameByID or false, C and C.GetItemInfo or false, api.GetItemInfo or false }) do
    if fn then
      local ok, n = pcall(fn, id)
      if ok and type(n) == "string" and n ~= "" then return n end
    end
  end
  return nil
end

local function itemCount(api, id)
  local C = api.C_Item
  for _, fn in ipairs({ C and C.GetItemCount or false, api.GetItemCount or false }) do
    if fn then
      local ok, n = pcall(fn, id)
      if ok and type(n) == "number" then return n end
    end
  end
  return nil
end

-- The tracked recipes: { { id, recraft, name, reagents = { { id, name, have, need } } } }. Empty when none
-- are tracked or this client has no recipe tracking.
function T.recipes(api)
  local C = api.C_TradeSkillUI
  local out = {}
  if not (C and C.GetRecipesTracked) then return out end
  for _, recraft in ipairs({ false, true }) do
    local ok, ids = pcall(C.GetRecipesTracked, recraft)
    if ok and type(ids) == "table" then
      for _, id in ipairs(ids) do
        local r = { id = id, recraft = recraft, reagents = {} }
        local sok, sch = false, nil
        if C.GetRecipeSchematic then sok, sch = pcall(C.GetRecipeSchematic, id, recraft) end
        if sok and type(sch) == "table" then
          r.name = sch.name
          for _, slot in ipairs(sch.reagentSlotSchematics or {}) do
            local first = slot.reagents and slot.reagents[1]
            local basic = slot.reagentType == nil or slot.reagentType == 1
            if first and first.itemID and basic and slot.required ~= false then
              r.reagents[#r.reagents + 1] = { id = first.itemID, name = itemName(api, first.itemID),
                                              have = itemCount(api, first.itemID),
                                              need = tonumber(slot.quantityRequired) or 1 }
            end
          end
        end
        if not r.name and C.GetRecipeInfo then
          local iok, info = pcall(C.GetRecipeInfo, id)
          if iok and type(info) == "table" then r.name = info.name end
        end
        out[#out + 1] = r
      end
    end
  end
  return out
end

-- One reagent line: "Linen Cloth  1/2". have/need; the have part left out when the game doesn't say.
function T.reagentText(g)
  local name = g.name or "(item not loaded yet)"
  return name, (g.have and (g.have .. "/") or "") .. tostring(g.need)
end

-- --------------------------------------------------------------- 0.6.1: party circles, counts, map, items

-- Party colours go by group position (party1 to party4), so no names are saved. Each has a name for the
-- settings and for colour-blind players; the circles' shapes differ too.
T.PALETTE = {
  { "red", "Red", "e8603c" }, { "blue", "Blue", "4a9fe8" }, { "green", "Green", "7ccf6e" },
  { "purple", "Purple", "c58ce8" }, { "orange", "Orange", "f0a040" }, { "yellow", "Yellow", "f0dc50" },
  { "teal", "Teal", "40c8c0" }, { "pink", "Pink", "f08cc0" }, { "white", "White", "f0ece0" },
}
T.DEFAULT_COLOURS = { "red", "blue", "green", "purple" }

function T.paletteEntry(key)
  for _, c in ipairs(T.PALETTE) do if c[1] == key then return c end end
  return nil
end

-- The colour (hex) for group position n, from the settings; positions past 4 reuse 1 to 4.
function T.colour(settings, n)
  n = ((math.max(1, tonumber(n) or 1) - 1) % 4) + 1
  local key = settings and settings["tracker_colour" .. n]
  local c = T.paletteEntry(key) or T.paletteEntry(T.DEFAULT_COLOURS[n])
  return c[3], c[2]
end

-- The next colour after key, for a click on a swatch (shift-click goes back).
function T.nextColour(key, back)
  for i, c in ipairs(T.PALETTE) do
    if c[1] == key then
      local j = back and (i - 2) % #T.PALETTE + 1 or i % #T.PALETTE + 1
      return T.PALETTE[j][1]
    end
  end
  return T.PALETTE[1][1]
end

-- A member's group position from their unit token (party2 = 2, raid7 = 7), or nil.
function T.position(unit)
  return tonumber(tostring(unit or ""):match("^party(%d+)$") or tostring(unit or ""):match("^raid(%d+)$") or "")
end

-- Which circle each answer gets. Full: has it in their log. Shaded: done it. Dotted ring: hasn't done it.
-- Plain ring: no answer (no add-on, or not asked yet).
T.SHAPE = { in_log = "party_full", done = "party_done", not_done = "party_not", no_addon = "party_none" }
T.SHAPE_WORDS = { in_log = "has it", done = "done", not_done = "not done", no_addon = "no answer" }

-- True when anyone in the group has an answer for this quest (an add-on answer, or the game showing
-- they have it). Until then the tracker shows Ask my party in its heading instead of rows of no answer.
-- 0.6.8: only an answer from someone's add-on counts here. The game showing a nearby member with the quest
-- (seen) doesn't, so Ask my party stays in the heading until someone actually answers.
function T.answered(q)
  for _, m in ipairs(q.members or {}) do if m.status ~= "no_addon" and not m.seen then return true end end
  return false
end

function T.anyAnswered(list)
  for _, q in ipairs(list or {}) do if T.answered(q) then return true end end
  return false
end

-- Anything to draw circles for: an add-on answer or the game showing a member with the quest (0.6.8).
function T.heard(q)
  for _, m in ipairs(q.members or {}) do if m.status ~= "no_addon" then return true end end
  return false
end

function T.anyHeard(list)
  for _, q in ipairs(list or {}) do if T.heard(q) then return true end end
  return false
end

-- 0.6.8: the tracked quests by zone, zones A to Z as in Quest check, each zone's quests in quest log order.
-- Returns the rows in that order, the zone groups, and the tracked quests someone who answered hasn't done
-- (for Share in the heading) with their titles.
function T.byZone(list)
  local groups = QC().groups(list or {})
  local out, ids, titles = {}, {}, {}
  for _, g in ipairs(groups) do
    for _, q in ipairs(g.rows) do out[#out + 1] = q; titles[q.id] = q.title end
    for _, id in ipairs(g.shareIds) do ids[#ids + 1] = id end
  end
  return out, groups, ids, titles
end

-- An objective as its words and its count, the count right-aligned in the tracker: "Stolen Ore", "0/40".
-- The count is the game's own (numFulfilled/numRequired); the words are the game's text with that count
-- taken off either end. Without a count the whole text stays and the count is "".
function T.splitCount(o)
  local text = tostring(o.text or "")
  local a, b = tonumber(o.fulfilled), tonumber(o.required)
  if not (a and b and b > 0) then return text, "" end
  local shown = a .. "/" .. b
  local words = text:gsub("^%s*%d+%s*/%s*%d+%s*", ""):gsub("%s*:?%s*%d+%s*/%s*%d+%s*$", "")
  if words == "" then words = text end
  return words, shown
end

-- How tall the list can get (Settings, Tallest it gets): down to a little above the bottom of the screen,
-- half the screen or a third. Never past the bottom.
T.HEIGHT_CHOICES = { { "bottom", "To the screen's bottom" }, { "half", "Half the screen" },
                     { "third", "A third of the screen" } }
function T.heightLimit(choice, top, screen, gap)
  screen = tonumber(screen) or 768
  top = tonumber(top) or screen * 0.7
  local toBottom = math.max(80, top - (gap or 24))
  if choice == "half" then return math.max(80, math.min(toBottom, screen / 2)) end
  if choice == "third" then return math.max(80, math.min(toBottom, screen / 3)) end
  return toBottom
end

T.PARTY_STYLES = { { "circles", "Circles" }, { "names", "Names" } }
T.RECIPE_CHOICES = { { "ours", "In ours" }, { "game", "In the game's tracker" } }

function T.choiceLabel(list, v)
  for _, c in ipairs(list) do if c[1] == v then return c[2] end end
  return list[1][2]
end

function T.choiceValue(list, v)
  for _, c in ipairs(list) do if c[1] == v then return v end end
  return list[1][1]
end

-- The map button: opens the world map on the quest with the game's own functions, and makes it the quest
-- the game's arrow and map pin follow where this client has that. Returns true when something opened.
-- Which of these WoW Forever has is checked in the client (docs/testing.md).
function T.canMap(api)
  return api.QuestMapFrame_OpenToQuestDetails ~= nil
      or (api.GetQuestUiMapID ~= nil and api.OpenWorldMap ~= nil)
end

function T.openMap(api, id)
  if not id then return false end
  local st = api.C_SuperTrack
  if st and st.SetSuperTrackedQuestID then pcall(st.SetSuperTrackedQuestID, id) end
  if api.QuestMapFrame_OpenToQuestDetails then
    local ok = pcall(api.QuestMapFrame_OpenToQuestDetails, id)
    if ok then return true end
  end
  if api.GetQuestUiMapID and api.OpenWorldMap then
    local ok, map = pcall(api.GetQuestUiMapID, id)
    if ok and tonumber(map) and tonumber(map) > 0 then
      return (pcall(api.OpenWorldMap, map))
    end
  end
  return false
end

-- A quest's usable item (the game's quest item button): { itemID, icon, charges }, or nil. Finished quests
-- leave it out unless the game says to keep showing it.
function T.questItem(api, index, complete)
  if not (index and api.GetQuestLogSpecialItemInfo) then return nil end
  local ok, link, icon, charges, whenComplete = pcall(api.GetQuestLogSpecialItemInfo, index)
  if not ok or type(link) ~= "string" then return nil end
  local id = tonumber(link:match("item:(%d+)"))
  if not id then return nil end
  if complete and not whenComplete then return nil end
  return { itemID = id, icon = icon, charges = tonumber(charges) or 0 }
end

-- ------------------------------------------------------------------ 0.6.2

-- The colour the game gives a quest's title (grey, green, yellow, orange, red). Returns r, g, b, or nil
-- when the client can't say (the title then stays gold). Never worked out by the add-on itself.
-- 0.6.5: first the way the game's own quest log does it on this client: the difficulty the game rates the
-- quest for you, C_PlayerInfo.GetContentDifficultyQuestForPlayer, coloured by the game's GetDifficultyColor.
-- Only when that's missing, the older GetQuestDifficultyColor from the quest's level.
local function rgb(c)
  if type(c) ~= "table" then return nil end
  local r, g, b = tonumber(c.r), tonumber(c.g), tonumber(c.b)
  if r and g and b then return r, g, b end
  return nil
end

function T.difficulty(api, level, id)
  local pi = api.C_PlayerInfo
  if id and pi and pi.GetContentDifficultyQuestForPlayer and api.GetDifficultyColor then
    local ok, rating = pcall(pi.GetContentDifficultyQuestForPlayer, id)
    if ok and rating ~= nil then
      local ok2, c = pcall(api.GetDifficultyColor, rating)
      if ok2 then
        local r, g, b = rgb(c)
        if r then return r, g, b end
      end
    end
  end
  level = tonumber(level)
  if not (level and level > 0 and api.GetQuestDifficultyColor) then return nil end
  local ok, c = pcall(api.GetQuestDifficultyColor, level, nil, id)
  if not ok then return nil end
  return rgb(c)
end

-- Focus: the quest the game's arrow and map pin follow (the game's super-tracked quest).
function T.canFocus(api)
  local st = api.C_SuperTrack
  return st ~= nil and st.GetSuperTrackedQuestID ~= nil and st.SetSuperTrackedQuestID ~= nil
end

function T.focused(api)
  if not T.canFocus(api) then return nil end
  local ok, id = pcall(api.C_SuperTrack.GetSuperTrackedQuestID)
  id = ok and tonumber(id) or nil
  if id and id > 0 then return id end
  return nil
end

-- Focuses the quest, or stops focusing it when it already is (as the game's Focus and Stop focus).
function T.focus(api, id)
  if not (id and T.canFocus(api)) then return false end
  local now = T.focused(api) == id
  pcall(api.C_SuperTrack.SetSuperTrackedQuestID, now and 0 or id)
  return true
end

-- The right-click menu on a tracked quest: the same choices as the game's tracker, each only where this
-- client has the game function behind it. q is a tracker row; share says if Share would help here.
function T.questMenu(api, q, share)
  local out = {}
  if T.canFocus(api) then
    out[#out + 1] = { "focus", T.focused(api) == q.id and "Stop focusing" or "Focus" }
  end
  local QU = api.QuestUtil
  if QU and QU.OpenQuestDetails then out[#out + 1] = { "details", "Open quest details" } end
  if T.canMap(api) then out[#out + 1] = { "map", "Open on the map" } end
  if share then out[#out + 1] = { "share", "Share with your party" } end
  if T.canTrack(api) then out[#out + 1] = { "untrack", "Untrack" } end
  if api.QuestMapQuestOptions_AbandonQuest then out[#out + 1] = { "abandon", "Abandon..." } end
  return out
end

-- Does a menu choice. Abandon opens the game's own "Abandon this quest?" box; nothing is dropped without
-- your OK there. Returns true when the game was asked to do it.
function T.questAction(api, q, what)
  if what == "focus" then return T.focus(api, q.id) end
  if what == "details" then return (pcall(api.QuestUtil.OpenQuestDetails, q.id)) end
  if what == "map" then return T.openMap(api, q.id) end
  if what == "share" then return (QC().share(api, q.id)) == true end
  if what == "untrack" then return T.toggle(api, q.id, q.index) ~= nil end
  if what == "abandon" then return (pcall(api.QuestMapQuestOptions_AbandonQuest, q.id)) end
  return false
end

-- Untrack a recipe, as the game's Profession section does on right-click.
function T.canUntrackRecipe(api)
  local C = api.C_TradeSkillUI
  return C ~= nil and C.SetRecipeTracked ~= nil
end

function T.untrackRecipe(api, r)
  if not (r and r.id and T.canUntrackRecipe(api)) then return false end
  return (pcall(api.C_TradeSkillUI.SetRecipeTracked, r.id, false, r.recraft == true))
end

-- ------------------------------------------------------------------ 0.6.5
-- Track this zone's quests and pins. 0.6.9: "this zone's quests" are the ones the quest log files under the
-- heading for the zone you're in. The zone is your map stepped up to its zone-type map (a subzone counts as its
-- zone), else the game's zone text. The game's IsOnMap answer isn't used: in some zones it says yes for quests
-- from a neighbouring zone and no for the zone's own. Both names come from the game, in its own language.
-- Pins are ours (the game has none), kept per character by quest ID in AdventureChroniclerPins.

local ZONE_MAP = 3   -- Enum.UIMapType.Zone

function T.canZone(api)
  return (api.C_Map ~= nil or api.GetRealZoneText ~= nil) and T.canTrack(api)
end

-- The name of the zone you're in, or nil when the game can't say.
function T.zoneName(api)
  local M = api.C_Map
  if M and M.GetBestMapForUnit and M.GetMapInfo then
    local ok, m = pcall(M.GetBestMapForUnit, "player")
    local steps = 0
    while ok and type(m) == "number" and m > 0 and steps < 10 do
      local okInfo, info = pcall(M.GetMapInfo, m)
      if not okInfo or type(info) ~= "table" then break end
      if info.mapType == ZONE_MAP and type(info.name) == "string" and info.name ~= "" then return info.name end
      m = info.parentMapID; steps = steps + 1
    end
  end
  if api.GetRealZoneText then
    local ok, z = pcall(api.GetRealZoneText)
    if ok and type(z) == "string" and z ~= "" then return z end
  end
  return nil
end

-- { [quest id] = true } for the quests under this zone's heading in your log.
function T.zoneQuests(api)
  local out = {}
  local zone = T.zoneName(api)
  if not zone or not QC() then return out end
  local byQuest = QC().logZones(api)
  for id, z in pairs(byQuest or {}) do if z == zone then out[id] = true end end
  return out
end

function T.isPinned(pins, id) return type(pins) == "table" and id ~= nil and pins[id] == true end

function T.togglePin(pins, id)
  if type(pins) ~= "table" or not id then return false end
  pins[id] = (pins[id] ~= true) or nil
  return pins[id] == true
end

-- Drops pins for quests no longer in the log, so the saved list never grows.
function T.prunePins(pins, inLog)
  if type(pins) ~= "table" then return end
  for id in pairs(pins) do if not inLog[id] then pins[id] = nil end end
end

-- Puts a quest on the watch list or takes it off, whatever it is now. true when it ends as wanted.
function T.setWatched(api, id, index, want)
  local now = T.isWatched(api, id, index)
  if now == want then return true end
  local r = T.toggle(api, id, index)
  return r == want
end

-- The quest log in order, as { { id, index } ... }.
local function logList(api)
  local out = {}
  if not (ns.capture and ns.capture.quests and ns.capture.quests.readLog) then return out end
  local ok, log, order = pcall(ns.capture.quests.readLog, api)
  if not ok or type(log) ~= "table" then return out end
  for _, id in ipairs(order or {}) do
    if log[id] then out[#out + 1] = { id = id, index = log[id].index } end
  end
  return out
end
T.logList = logList

-- What a zone change should do: { add = {...}, remove = {...}, kept_focus, kept_pins } with { id, index }
-- entries. Wanted: under this zone's log heading, focused or pinned; with a watch limit, focused and pinned
-- first, then log order.
function T.zonePlan(api, pins, focused)
  local list = logList(api)
  local first, rest, want = {}, {}, {}
  local keptFocus, keptPins = 0, 0
  local here = T.zoneQuests(api)
  for _, q in ipairs(list) do
    if q.id == focused then first[#first + 1] = q; keptFocus = 1
    elseif T.isPinned(pins, q.id) then first[#first + 1] = q; keptPins = keptPins + 1
    elseif here[q.id] then rest[#rest + 1] = q end
  end
  local lim = T.limit(api)
  local n = 0
  for _, part in ipairs({ first, rest }) do
    for _, q in ipairs(part) do
      if not lim or n < lim then want[q.id] = true; n = n + 1 end
    end
  end
  local plan = { add = {}, remove = {}, kept_focus = keptFocus, kept_pins = keptPins }
  for _, q in ipairs(list) do
    local w = T.isWatched(api, q.id, q.index)
    if want[q.id] and w == false then plan.add[#plan.add + 1] = q
    elseif not want[q.id] and w == true then plan.remove[#plan.remove + 1] = q end
  end
  return plan
end

-- Carries out a plan: untracks first so the limit has room. Returns how many were tracked and untracked.
function T.applyPlan(api, plan)
  local added, removed = 0, 0
  for _, q in ipairs(plan.remove) do if T.setWatched(api, q.id, q.index, false) then removed = removed + 1 end end
  for _, q in ipairs(plan.add) do if T.setWatched(api, q.id, q.index, true) then added = added + 1 end end
  return added, removed
end

-- Track all / Untrack all for a zone heading in Party quests: { { id, index } ... }, want true or false.
-- Returns how many changed and whether the game's limit stopped it.
function T.setAll(api, quests, want)
  local changed, limited = 0, false
  for _, q in ipairs(quests or {}) do
    local now = T.isWatched(api, q.id, q.index)
    if now ~= want then
      local r, why = T.toggle(api, q.id, q.index)
      if r == want then changed = changed + 1 elseif why == "limit" then limited = true; break end
    end
  end
  return changed, limited
end

-- How many of these would change with Track all (want true) or Untrack all (want false).
function T.wouldChange(api, quests, want)
  local n = 0
  for _, q in ipairs(quests or {}) do if T.isWatched(api, q.id, q.index) == not want then n = n + 1 end end
  return n
end

return T
