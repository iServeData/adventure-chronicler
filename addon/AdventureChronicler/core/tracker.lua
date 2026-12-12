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
function T.answered(q)
  for _, m in ipairs(q.members or {}) do if m.status ~= "no_addon" then return true end end
  return false
end

function T.anyAnswered(list)
  for _, q in ipairs(list or {}) do if T.answered(q) then return true end end
  return false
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

-- The colour the game gives a quest's title for your level (grey, green, yellow, orange, red), from the
-- game's own GetQuestDifficultyColor. Returns r, g, b, or nil when the client doesn't have it (the title
-- then stays gold). Never worked out by the add-on itself.
function T.difficulty(api, level, id)
  level = tonumber(level)
  if not (level and level > 0 and api.GetQuestDifficultyColor) then return nil end
  local ok, c = pcall(api.GetQuestDifficultyColor, level, nil, id)
  if not ok or type(c) ~= "table" then return nil end
  local r, g, b = tonumber(c.r), tonumber(c.g), tonumber(c.b)
  if not (r and g and b) then return nil end
  return r, g, b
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

return T
