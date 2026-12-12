-- Adventure Chronicler: the quest tracker (0.6.0). Off unless you turn it on (Settings, Quest tracker).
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
  local out = {}
  for _, q in ipairs(list) do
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

return T
