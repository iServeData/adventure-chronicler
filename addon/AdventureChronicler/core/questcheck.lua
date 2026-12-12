-- Adventure Chronicler: Quest check (0.4.0). Two things, both started by the player:
--
-- 1. "Have I done it?" for your own character: a quest number, or part of a name from your quest log or
--    your recorded sessions, checked with the game's own completed-quest flag.
-- 2. Party quests: you press Ask my party, and party members who run this add-on answer, for each quest in
--    your quest log, one of: done, in their log, or not done. Only quest numbers and those three letters
--    travel, over the game's add-on message channel to your own party or raid. Nothing is shared for you,
--    nothing is accepted for you, and answers are kept in memory only (never saved): names are shown while
--    you're grouped and forgotten when you leave the group or log out.
--
-- 3. (0.4.1) Without anyone pressing anything, the game itself says which party members near you have a quest
--    from your log in their log ("Has it"), whether or not they run this add-on. The game says nothing about
--    other players' completed quests, so "Done" and "Not done" still need their add-on to answer.
--
-- Answering is a setting (Privacy): on by default, and by default it asks you once per party member per
-- login before your add-on answers them.
--
-- Wire format (prefix ACQUEST, version 1, at most 255 bytes per message):
--   ask     "1?<n>:<id>,<id>,..."         n = this ask's number (1-999); up to MAX_IDS quest numbers
--   answer  "1=<n>:<id><s>,<id><s>,..."   s = d (done), l (in their log), n (not done); split across
--                                         several messages when long
--   notice  "1!<n>:<id>,<id>,..."         (0.5.0) I'm about to share these quests one by one (Share all)
--   reply   "1+<n>:<id><a|x>"             (0.5.0) I accepted (a) or declined (x) one you shared
--   version "1v0:<x.y.z>"                 (0.5.0) my add-on version, sent only with an ask or an answer
-- Anything else is ignored; older versions ignore the 0.5.0 kinds. Quest numbers are 1 to 9999999.
local _, ns = ...
ns = ns or {}

local QC = { answers = {}, allowed = {}, lastAsk = {}, asked = nil, askNo = 0, roster = {}, sharing = nil,
             incoming = nil, newer = nil }
ns.questcheck = QC

QC.PREFIX = "ACQUEST"
QC.MAX_IDS = 40          -- quest numbers in one ask (quest logs hold fewer)
QC.MAX_BYTES = 250       -- room under the game's 255-byte limit
QC.ASK_COOLDOWN = 5      -- seconds between your own asks
QC.ANSWER_COOLDOWN = 3   -- seconds between answers to the same party member
QC.MAX_ID = 9999999
QC.STATUS = { d = "done", l = "in_log", n = "not_done" }
QC.LABEL = { done = "Done", in_log = "Has it", not_done = "Not done", no_addon = "No answer" }

function QC.reset()
  QC.answers, QC.allowed, QC.lastAsk, QC.asked, QC.askNo, QC.roster = {}, {}, {}, nil, 0, {}
  QC.sharing, QC.incoming, QC.newer = nil, nil, nil
  QC.rewardCache = {}
  QC.detailCache = {}
end

-- ---------------------------------------------------------------- the game's functions

local function flagged(api, id)
  local f = (api.C_QuestLog and api.C_QuestLog.IsQuestFlaggedCompleted) or api.IsQuestFlaggedCompleted
  if not f then return nil end
  local ok, r = pcall(f, id)
  if not ok then return nil end
  return r == true
end
QC.flagged = flagged

-- Your quest log as { [id] = title } and the ids in log order (ns.capture.quests.readLog), plus
-- { [id] = quest log index }.
local function myLog(api)
  local log, order, index = {}, {}, {}
  if ns.capture and ns.capture.quests and ns.capture.quests.readLog then
    local ok, out, ord = pcall(ns.capture.quests.readLog, api)
    if ok and type(out) == "table" then
      for id, q in pairs(out) do log[id] = q.title or ""; index[id] = q.index end
      order = ord or {}
    end
  end
  return log, order, index
end
QC.myLog = myLog

-- What your own character says about one quest: "done", "in_log", "not_done", or nil when the game
-- won't say (no completed-quest function on this client).
function QC.status(api, id, log)
  log = log or myLog(api)
  if log[id] then return "in_log" end
  local f = flagged(api, id)
  if f == nil then return nil end
  return f and "done" or "not_done"
end

-- -------------------------------------------------------------------- "Have I done it?"

local function trim(s) return ((s or ""):gsub("^%s+", ""):gsub("%s+$", "")) end

-- Titles you've seen: your quest log first, then your recorded sessions. { [id] = title }.
function QC.knownTitles(api, db)
  local out = {}
  local log = myLog(api)
  for id, t in pairs(log) do if t ~= "" then out[id] = t end end
  for _, s in pairs((db and db.sessions) or {}) do
    for _, o in ipairs(s.observations or {}) do
      local d = o.data
      if type(o.type) == "string" and o.type:find("^quest%.") and type(d) == "table"
          and type(d.quest_id) == "number" and type(d.title) == "string" and d.title ~= "" and not out[d.quest_id] then
        out[d.quest_id] = d.title
      end
    end
  end
  return out
end

-- Looks up "1234", "[1234]", "quest 1234" or part of a name. Returns a list of
-- { id, title, status } (status as QC.status) and a reason when there's nothing:
--   "empty", "not_found" (no title you've seen matches), "too_many" (more than 8 match).
function QC.selfCheck(api, db, query)
  local q = trim(query)
  if q == "" then return {}, "empty" end
  local log = myLog(api)
  local num = tonumber(q:match("^%[?%s*(%d+)%s*%]?$") or q:lower():match("^quest%s+(%d+)$") or "")
  local titles = QC.knownTitles(api, db)
  if num then
    if num < 1 or num > QC.MAX_ID then return {}, "not_found" end
    local title = titles[num]
    if not title and api.C_QuestLog and api.C_QuestLog.GetTitleForQuestID then
      local ok, t = pcall(api.C_QuestLog.GetTitleForQuestID, num)
      if ok and type(t) == "string" and t ~= "" then title = t end
    end
    return { { id = num, title = title, status = QC.status(api, num, log) } }
  end
  local needle = q:lower()
  local hits = {}
  for id, t in pairs(titles) do
    if t:lower():find(needle, 1, true) then hits[#hits + 1] = { id = id, title = t } end
  end
  if #hits == 0 then return {}, "not_found" end
  table.sort(hits, function(a, b)
    if a.title:lower() == b.title:lower() then return a.id < b.id end
    return a.title:lower() < b.title:lower()
  end)
  if #hits > 8 then return {}, "too_many", #hits end
  for _, h in ipairs(hits) do h.status = QC.status(api, h.id, log) end
  return hits
end

function QC.selfLine(hit)
  local name = hit.title and ("[" .. hit.title .. "]") or "That quest"
  local what = ({ done = "you've done it", in_log = "it's in your quest log now",
                  not_done = "you haven't done it" })[hit.status] or "the game doesn't say on this client"
  return string.format("%s (%d): %s.", name, hit.id, what)
end

-- --------------------------------------------------------------------------- the group

local function short(name) return (name or ""):match("^([^%-]+)") or name or "" end
QC.short = short

-- WoW Forever (0.4.3) requires two names: add-on messages come from the full name ("First Second"), and
-- UnitName gives the second name as its second value. Retail and the other editions use one name: that
-- second value is a realm there, and senders look like "Name-Realm". So a unit's key is "First Second"
-- on Forever and "Name" everywhere else.
QC.PROJECT_FOREVER = 18   -- WOW_PROJECT_CAMELOT, Forever's project ID
function QC.forever(api)
  local id = api.WOW_PROJECT_ID
  return id ~= nil and id == (api.WOW_PROJECT_CAMELOT or QC.PROJECT_FOREVER)
end
local function unitKey(api, unit)
  if not api.UnitName then return nil end
  local name, second = api.UnitName(unit)
  if type(name) ~= "string" or name == "" then return nil end
  name = short(name)
  if QC.forever(api) and type(second) == "string" and second ~= "" then return name .. " " .. second end
  return name
end
QC.unitKey = unitKey

-- "RAID", "PARTY", "INSTANCE_CHAT" or nil when you're on your own.
function QC.channel(api)
  local inst = api.LE_PARTY_CATEGORY_INSTANCE
  if inst and api.IsInGroup and api.IsInGroup(inst) and not (api.IsInGroup(api.LE_PARTY_CATEGORY_HOME or 1)) then
    return "INSTANCE_CHAT"
  end
  if api.IsInRaid and api.IsInRaid() then return "RAID" end
  if api.IsInGroup and api.IsInGroup() then return "PARTY" end
  return nil
end

-- { [key] = unit token } and the keys in roster order, for the group's other members (party1.., raid1..).
local function roster(api)
  local units, order = {}, {}
  local raid = api.IsInRaid and api.IsInRaid()
  local n = api.GetNumGroupMembers and api.GetNumGroupMembers() or 0
  local me = unitKey(api, "player")
  for i = 1, math.min(n, 40) do
    local unit = raid and ("raid" .. i) or ("party" .. i)
    local key = unitKey(api, unit)
    if key and key ~= me and not units[key] then units[key] = unit; order[#order + 1] = key end
  end
  return units, order
end

-- Your group's other members, by key (full name on WoW Forever), in roster order: { "Name", ... }.
function QC.members(api)
  local _, order = roster(api)
  return order
end

-- { [key] = unit token } for the group's other members.
function QC.units(api)
  return (roster(api))
end

-- The member key an add-on message's sender belongs to, or nil when they aren't in your group.
-- Forever: the full "First Second". Elsewhere: "Name-Realm" or "Name", matched by name.
function QC.senderKey(api, sender)
  if type(sender) ~= "string" or sender == "" then return nil end
  local units = roster(api)
  local tries = QC.forever(api) and { sender } or { short(sender) }
  for _, k in ipairs(tries) do
    if units[k] then return k end
  end
  return nil
end

-- Does the game say this group member has quest `id` in their log? true, false, or nil when this client
-- has no such function. The game only knows for members near you; a false can mean out of range.
function QC.unitOnQuest(api, unit, id)
  if not unit then return nil end
  local tries = {
    api.C_QuestLog and api.C_QuestLog.IsUnitOnQuest and function() return api.C_QuestLog.IsUnitOnQuest(unit, id) end,
    api.IsUnitOnQuestByQuestID and function() return api.IsUnitOnQuestByQuestID(id, unit) end,
  }
  local any = false
  for i = 1, 2 do
    local f = tries[i]
    if f then
      any = true
      local ok, r = pcall(f)
      if ok and (r == true or r == 1) then return true end
    end
  end
  if any then return false end
  return nil
end

-- ---------------------------------------------------------------- reward items (0.4.2)

-- The reward items of a quest in your log, for the Quest check rows:
-- { { item_id, name, count, kind = "choice" | "reward" } ... }. The game shows these for the selected
-- quest log entry only, so this selects it, reads, and puts the player's own selection straight back
-- (like the objective reading in capture/quests.lua). Read once per quest and kept in memory for the
-- session; an item the game hasn't loaded yet is read again on a later refresh (up to REWARD_TRIES).
QC.rewardCache = {}
QC.REWARD_TRIES = 3
QC.MAX_REWARDS = 10

local function itemIdOf(link)
  return type(link) == "string" and tonumber(link:match("item:(%d+)")) or nil
end

local function readRewards(api, id, index)
  local link = api.GetQuestLogItemLink
  local numChoices = api.GetNumQuestLogChoices
  if not (link and numChoices) then return nil end
  local C = api.C_QuestLog
  local modern = C and C.SetSelectedQuest
  if not modern and not (api.SelectQuestLogEntry and index) then return nil end
  local prev
  if modern then prev = C.GetSelectedQuest and C.GetSelectedQuest() or nil
  else prev = api.GetQuestLogSelection and api.GetQuestLogSelection() or nil end
  local items, whole = {}, true
  local Q = ns.capture and ns.capture.quests
  if Q then Q.busy = true end
  local ok = pcall(function()
    if modern then C.SetSelectedQuest(id) else api.SelectQuestLogEntry(index) end
    local function read(kind, n, info)
      for i = 1, math.min(tonumber(n) or 0, QC.MAX_REWARDS - #items) do
        local okL, l = pcall(link, kind, i)
        local iid = okL and itemIdOf(l) or nil
        local name, count
        if info then
          local okI, nm, _, ct = pcall(info, i)
          if okI then name, count = nm, ct end
        end
        if not iid then whole = false end
        if iid or name then
          items[#items + 1] = { item_id = iid, name = type(name) == "string" and name or nil,
                                count = tonumber(count), kind = kind }
        end
      end
    end
    local okC, c = pcall(numChoices, id)
    read("choice", okC and c or 0, api.GetQuestLogChoiceInfo)
    if api.GetNumQuestLogRewards then
      local okR, r = pcall(api.GetNumQuestLogRewards, id)
      read("reward", okR and r or 0, api.GetQuestLogRewardInfo)
    end
  end)
  if modern then
    if prev and prev ~= 0 and prev ~= id then pcall(C.SetSelectedQuest, prev) end
  elseif prev then pcall(api.SelectQuestLogEntry, prev) end
  if Q then Q.busy = false end
  if not ok then return nil end
  return items, whole
end

function QC.rewards(api, id, index)
  local c = QC.rewardCache[id]
  if c and (c.whole or c.tries >= QC.REWARD_TRIES) then return c.items end
  local items, whole = readRewards(api, id, index)
  if not items then
    QC.rewardCache[id] = { items = {}, whole = true, tries = 0 }   -- this client can't say
    return {}
  end
  QC.rewardCache[id] = { items = items, whole = whole, tries = (c and c.tries or 0) + 1 }
  if not whole and api.C_Item and api.C_Item.RequestLoadItemDataByID then
    for _, it in ipairs(items) do
      if it.item_id then pcall(api.C_Item.RequestLoadItemDataByID, it.item_id) end
    end
  end
  return items
end

-- ---------------------------------------------------------------- quest details (0.4.5)

-- What the quest popup shows for a quest in your log, like the map's quest details: objectives with
-- progress, the description, the reward items, XP and money. Only for showing; nothing here is saved
-- or recorded. The texts are read once per quest per session (they don't change); objectives are
-- read each time so progress is current.
QC.detailCache = {}

local function textOf(api, id, index)
  local c = QC.detailCache[id]
  if c then return c end
  local Q = ns.capture and ns.capture.quests
  c = {}
  if Q and Q.selectAndRead and api.GetQuestLogQuestText
     and ((api.C_QuestLog and api.C_QuestLog.SetSelectedQuest) or api.SelectQuestLogEntry) then
    Q.busy = true
    local ok, desc, summary = Q.selectAndRead(api, index, id)
    Q.busy = false
    if ok then
      c.description = type(desc) == "string" and desc ~= "" and desc or nil
      c.summary = type(summary) == "string" and summary ~= "" and summary or nil
    end
  end
  QC.detailCache[id] = c
  return c
end

-- Where a quest sits in your quest log now, or nil when it isn't there (0.4.8). The popup only reads
-- the game's quest text and rewards for quests in the log, so it never shows another quest's text.
function QC.logIndex(api, id)
  id = tonumber(id)
  if not id then return nil end
  local C = api.C_QuestLog
  if C and C.GetLogIndexForQuestID then
    local ok, i = pcall(C.GetLogIndexForQuestID, id)
    if ok and type(i) == "number" and i > 0 then return i end
  end
  if C and C.GetNumQuestLogEntries and C.GetInfo then
    local ok, n = pcall(C.GetNumQuestLogEntries)
    if ok and type(n) == "number" then
      for i = 1, math.min(n, 200) do
        local okInfo, info = pcall(C.GetInfo, i)
        if okInfo and type(info) == "table" and not info.isHeader and info.questID == id then
          return info.questLogIndex or i
        end
      end
      return nil
    end
  end
  if api.GetNumQuestLogEntries and api.GetQuestLogTitle then
    for i = 1, math.min(api.GetNumQuestLogEntries() or 0, 200) do
      local _, _, _, isHeader, _, _, _, qid = api.GetQuestLogTitle(i)
      if not isHeader and qid == id then return i end
    end
  end
  return nil
end

function QC.details(api, id, index, title)
  if not id then return nil end
  local t = textOf(api, id, index)
  local Q = ns.capture and ns.capture.quests
  local okO, objectives = pcall(function() return Q and Q.readObjectives(api, index, id) or {} end)
  local function num(f)
    if not f then return 0 end
    local ok, v = pcall(f, id)
    return ok and tonumber(v) or 0
  end
  local items = QC.rewards(api, id, index)
  local choices, always = {}, {}
  for _, it in ipairs(items) do
    if it.kind == "choice" then choices[#choices + 1] = it else always[#always + 1] = it end
  end
  return { id = id, title = title, summary = t.summary, description = t.description,
           objectives = okO and objectives or {}, choices = choices, always = always,
           xp = num(api.GetQuestLogRewardXP), money = num(api.GetQuestLogRewardMoney) }
end

-- "1g 20s 5c" for copper, when the game's coin icons aren't available.
function QC.moneyText(copper)
  copper = math.floor(tonumber(copper) or 0)
  if copper <= 0 then return "" end
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  local out = {}
  if g > 0 then out[#out + 1] = g .. "g" end
  if s > 0 then out[#out + 1] = s .. "s" end
  if c > 0 then out[#out + 1] = c .. "c" end
  return table.concat(out, " ")
end

-- "4,050"
function QC.thousands(n)
  local s = tostring(math.floor(tonumber(n) or 0))
  local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  return (out:gsub("^,", ""))
end

-- Sends one message. Returns true, or false and the game's reason (0.4.3: the result was ignored before).
QC.SEND_RESULT = { [1] = "invalid_prefix", [2] = "invalid_message", [3] = "throttle", [4] = "invalid_chat_type",
                   [5] = "not_in_group", [9] = "general_error", [11] = "lockdown" }
local function send(api, msg, channel)
  local f = (api.C_ChatInfo and api.C_ChatInfo.SendAddonMessage) or api.SendAddonMessage
  if not f then return false, "unsupported" end
  local res = { pcall(f, QC.PREFIX, msg, channel) }
  if not res[1] then return false, "general_error" end
  local code = res[#res]   -- the result is the last value (older wrappers put it second)
  if #res > 1 and type(code) == "number" and code ~= 0 then return false, QC.SEND_RESULT[code] or "general_error" end
  if code == false then return false, "general_error" end
  return true
end
QC.send = send

function QC.register(api)
  local f = (api.C_ChatInfo and api.C_ChatInfo.RegisterAddonMessagePrefix) or api.RegisterAddonMessagePrefix
  if f then pcall(f, QC.PREFIX) end
end

-- Splits "head" + items joined by commas into messages of at most MAX_BYTES.
local function pack(head, items)
  local out, cur = {}, head
  for _, it in ipairs(items) do
    local add = (cur == head and "" or ",") .. it
    if #cur + #add > QC.MAX_BYTES then out[#out + 1] = cur; cur = head .. it else cur = cur .. add end
  end
  if cur ~= head or #out == 0 then out[#out + 1] = cur end
  return out
end
QC.pack = pack

local function parseIds(list)
  local ids, seen = {}, {}
  if type(list) ~= "string" or list == "" or #list > QC.MAX_BYTES or list:find("[^%d,]") then return nil end
  for part in list:gmatch("[^,]+") do
    local id = tonumber(part)
    if not id or id < 1 or id > QC.MAX_ID or #part > 7 then return nil end
    if not seen[id] then seen[id] = true; ids[#ids + 1] = id end
    if #ids > QC.MAX_IDS then return nil end
  end
  return #ids > 0 and ids or nil
end

-- Ask your group about the quests in your log. Returns true, or false and why:
-- "alone", "empty" (nothing in your log), "wait" (asked moments ago), "unsupported".
function QC.ask(api, now)
  local channel = QC.channel(api)
  if not channel then return false, "alone" end
  if QC.asked and now - QC.asked.at < QC.ASK_COOLDOWN then return false, "wait" end
  local _, order = myLog(api)
  local ids = {}
  for _, id in ipairs(order) do if #ids < QC.MAX_IDS then ids[#ids + 1] = tostring(id) end end
  if #ids == 0 then return false, "empty" end
  QC.askNo = QC.askNo % 999 + 1
  QC.asked = { no = QC.askNo, at = now, ids = {} }
  for _, id in ipairs(ids) do QC.asked.ids[#QC.asked.ids + 1] = tonumber(id) end
  QC.answers = {}
  for _, msg in ipairs(pack("1?" .. QC.askNo .. ":", ids)) do
    local ok, why = send(api, msg, channel)
    if not ok then QC.asked = nil; return false, why end
  end
  QC.sendVersion(api, channel)
  return true
end

-- ---------------------------------------------------------------- versions (0.5.0)

-- This add-on's version, for the version line. nil in tests that load only this file.
function QC.myVersion() return ns.App and ns.App.VERSION or nil end

local function versionParts(v)
  if type(v) ~= "string" or #v > 16 or not v:match("^%d+%.%d+%.%d+$") then return nil end
  local a, b, c = v:match("^(%d+)%.(%d+)%.(%d+)$")
  return { tonumber(a), tonumber(b), tonumber(c) }
end
QC.versionParts = versionParts

-- Whether version a is newer than version b ("0.5.1" > "0.5.0"). false when either isn't x.y.z.
function QC.newerThan(a, b)
  local x, y = versionParts(a), versionParts(b)
  if not x or not y then return false end
  for i = 1, 3 do if x[i] ~= y[i] then return x[i] > y[i] end end
  return false
end

function QC.sendVersion(api, channel)
  local v = QC.myVersion()
  if v and versionParts(v) then send(api, "1v0:" .. v, channel) end
end

-- Your answer to one ask: the messages to send.
function QC.answerMessages(api, no, ids)
  local log = myLog(api)
  local items = {}
  for _, id in ipairs(ids) do
    local st = QC.status(api, id, log)
    local c = st == "done" and "d" or st == "in_log" and "l" or "n"
    if st ~= nil then items[#items + 1] = id .. c end
  end
  if #items == 0 then return {} end
  return pack("1=" .. no .. ":", items)
end

-- Handles one add-on message. settings: party_quest_answers, party_quest_ask_first. confirm(sender, n, go)
-- is called when the player should be asked first (go() answers). Returns what happened, for tests:
-- "answered", "asking", "ignored", "stored".
function QC.onMessage(api, settings, now, prefix, msg, channel, sender, confirm)
  if prefix ~= QC.PREFIX or type(msg) ~= "string" or #msg > 255 then return "ignored" end
  if channel ~= "PARTY" and channel ~= "RAID" and channel ~= "INSTANCE_CHAT" then return "ignored" end
  local who = QC.senderKey(api, sender)   -- nil for you (you're not in your own list) and for strangers
  if not who then return "ignored" end
  local kind, no, rest = msg:match("^1([%?=!%+v])(%d%d?%d?):(.*)$")
  no = tonumber(no)
  if not kind or not no then return "ignored" end
  if kind == "v" then
    -- A newer version in your party: noted once, for the one chat line (0.5.0).
    local mine = QC.myVersion()
    if mine and QC.newerThan(rest, mine) and (not QC.newer or QC.newerThan(rest, QC.newer)) then
      QC.newer = rest
      return "newer"
    end
    return "ignored"
  end
  if kind == "!" then
    -- Share all is coming (0.5.0): remember which quests, so the review window can list them.
    if settings.party_share_notice == false then return "ignored" end
    local ids = parseIds(rest)
    if not ids then return "ignored" end
    local inc = QC.incoming
    if inc and inc.from == who and inc.no == no then
      for _, id in ipairs(ids) do
        if not inc.state[id] then inc.ids[#inc.ids + 1] = id; inc.state[id] = "coming" end
      end
      return "notice_more"
    end
    QC.incoming = { from = who, no = no, at = now, ids = {}, state = {}, titles = {} }
    for _, id in ipairs(ids) do
      if not QC.incoming.state[id] then
        QC.incoming.ids[#QC.incoming.ids + 1] = id; QC.incoming.state[id] = "coming"
      end
    end
    return "notice"
  end
  if kind == "+" then
    -- Someone took or turned down a quest from your Share all (0.5.0).
    local sh = QC.sharing
    if not sh or no ~= sh.no then return "ignored" end
    local id, a = rest:match("^(%d+)([ax])$")
    id = tonumber(id)
    if not id or not sh.want[id] then return "ignored" end
    sh.replies[id] = sh.replies[id] or {}
    sh.replies[id][who] = a == "a" and "accepted" or "declined"
    return "reply"
  end
  if kind == "?" then
    if not settings.party_quest_answers then return "ignored" end
    local ids = parseIds(rest)
    if not ids then return "ignored" end
    if QC.lastAsk[who] and now - QC.lastAsk[who] < QC.ANSWER_COOLDOWN then return "ignored" end
    QC.lastAsk[who] = now
    local reply = function()
      local msgs = QC.answerMessages(api, no, ids)
      for _, m in ipairs(msgs) do send(api, m, QC.channel(api) or channel) end
      if #msgs > 0 then QC.sendVersion(api, QC.channel(api) or channel) end
    end
    if settings.party_quest_ask_first and not QC.allowed[who] then
      if confirm then confirm(who, #ids, function() QC.allowed[who] = true; reply() end) end
      return "asking"
    end
    reply()
    return "answered"
  end
  -- an answer: only to your latest ask, and only about quests you asked about
  if not QC.asked or no ~= QC.asked.no then return "ignored" end
  if type(rest) ~= "string" or rest == "" or rest:find("[^%ddln,]") then return "ignored" end
  local wanted = {}
  for _, id in ipairs(QC.asked.ids) do wanted[id] = true end
  local got = QC.answers[who] or {}
  local any = false
  for part in rest:gmatch("[^,]+") do
    local id, s = part:match("^(%d+)([dln])$")
    id = tonumber(id)
    if id and wanted[id] then got[id] = QC.STATUS[s]; any = true end
  end
  if not any then return "ignored" end
  QC.answers[who] = got
  return "stored"
end

-- Someone left: forget their answers. Left the group: forget everything.
function QC.onRoster(api)
  local members = QC.members(api)
  if #members == 0 then
    QC.answers, QC.allowed, QC.lastAsk, QC.asked, QC.sharing = {}, {}, {}, nil, nil
    return
  end
  local keep = {}
  for _, m in ipairs(members) do keep[m] = true end
  for who in pairs(QC.answers) do if not keep[who] then QC.answers[who] = nil end end
  for who in pairs(QC.allowed) do if not keep[who] then QC.allowed[who] = nil end end
end

-- The zone each quest in your log sits under (0.4.4), as the game's quest log groups them: the header above
-- it ("Tanaris", "Dungeons"). { [quest id] = zone }, and the zones in log order.
function QC.logZones(api)
  local zone, order, seen, cur = {}, {}, {}, nil
  local function add(id, z)
    if not z then return end
    zone[id] = z
    if not seen[z] then seen[z] = true; order[#order + 1] = z end
  end
  local C = api.C_QuestLog
  if C and C.GetNumQuestLogEntries and C.GetInfo then
    local ok, n = pcall(C.GetNumQuestLogEntries)
    if ok and type(n) == "number" then
      for i = 1, math.min(n, 200) do
        local okInfo, info = pcall(C.GetInfo, i)
        if okInfo and type(info) == "table" then
          if info.isHeader then cur = type(info.title) == "string" and info.title or nil
          elseif type(info.questID) == "number" then add(info.questID, cur) end
        end
      end
      return zone, order
    end
  end
  if api.GetNumQuestLogEntries and api.GetQuestLogTitle then
    for i = 1, math.min(api.GetNumQuestLogEntries() or 0, 200) do
      local title, _, _, isHeader, _, _, _, id = api.GetQuestLogTitle(i)
      if isHeader then cur = title elseif id then add(id, cur) end
    end
  end
  return zone, order
end

-- Can you share this quest with your party (0.4.4)? true, false, or nil when the game won't say.
function QC.pushable(api, id)
  local C = api.C_QuestLog
  if not (C and C.IsPushableQuest) or not api.QuestLogPushQuest then return nil end
  local ok, yes = pcall(C.IsPushableQuest, id)
  if not ok then return nil end
  return yes == true
end

-- Shares one quest from your log with your party, the same as the quest log's Share button: you press it,
-- the game offers the quest to each member, and they accept or decline. Your own quest log selection is
-- put back. Returns true, or false and why ("alone", "not_shareable").
function QC.share(api, id)
  if not QC.channel(api) then return false, "alone" end
  if not QC.pushable(api, id) then return false, "not_shareable" end
  local C = api.C_QuestLog
  local prev = C.GetSelectedQuest and C.GetSelectedQuest() or nil
  local ok = pcall(function() C.SetSelectedQuest(id); api.QuestLogPushQuest() end)
  if prev and prev ~= id then pcall(C.SetSelectedQuest, prev) end
  if not ok then return false, "not_shareable" end
  return true
end

-- Whether Share helps for this row (0.5.0): you're in a group, the game lets it be shared, and at least one
-- member might still take it. Members who answered Done or Has it (or whom the game shows with it) don't need
-- it; a member with no answer might, since without the add-on we can't tell.
function QC.worthSharing(q)
  if q.pushable ~= true or #q.members == 0 then return false end
  for _, m in ipairs(q.members) do
    if m.status == "not_done" or m.status == "no_addon" then return true end
  end
  return false
end

-- The rows grouped by zone (0.4.4), zones A to Z (0.5.0): { { zone, rows = {...}, share = n, shareIds } ... }.
-- share: how many quests in the zone someone who answered hasn't done. shareIds (0.5.0): those of them the
-- game lets you share, for Share all.
function QC.groups(list)
  local out, at = {}, {}
  for _, q in ipairs(list) do
    local z = q.zone or "Other quests"
    if not at[z] then at[z] = #out + 1; out[#out + 1] = { zone = z, rows = {}, share = 0, shareIds = {} } end
    local g = out[at[z]]
    g.rows[#g.rows + 1] = q
    if #q.share > 0 then
      g.share = g.share + 1
      if q.pushable == true then g.shareIds[#g.shareIds + 1] = q.id end
    end
  end
  -- A to Z by the zone's full name (0.5.0; "The" counts), not the game's order, which puts the zone you're in
  -- first. Quests without a zone come last. Each zone's quests stay in quest log order.
  table.sort(out, function(a, b)
    local ao, bo = a.zone == "Other quests", b.zone == "Other quests"
    if ao ~= bo then return bo end
    local al, bl = a.zone:lower(), b.zone:lower()
    if al ~= bl then return al < bl end
    return a.zone < b.zone
  end)
  return out
end

-- ---------------------------------------------------------------- Share all (0.5.0)
-- The game shares one quest per press of Share, so Share all is a short list you go through: each press of
-- Share next shares the next one. Before the first, your party's add-ons get a notice listing the quests, so
-- they can open a window to review and accept them one at a time. Nothing is shared on its own.

QC.shareNo = 0

-- Starts Share all for these quests (ids, titles by id). Returns true, or false and why.
function QC.startShareAll(api, zone, ids, titles)
  local channel = QC.channel(api)
  if not channel then return false, "alone" end
  if type(ids) ~= "table" or #ids == 0 then return false, "empty" end
  QC.shareNo = QC.shareNo % 999 + 1
  local sh = { no = QC.shareNo, zone = zone, ids = {}, titles = titles or {}, at = 0, want = {}, replies = {} }
  for _, id in ipairs(ids) do
    if #sh.ids < QC.MAX_IDS and not sh.want[id] then sh.ids[#sh.ids + 1] = id; sh.want[id] = true end
  end
  local parts = {}
  for _, id in ipairs(sh.ids) do parts[#parts + 1] = tostring(id) end
  for _, msg in ipairs(pack("1!" .. sh.no .. ":", parts)) do
    local ok, why = send(api, msg, channel)
    if not ok then return false, why end
  end
  QC.sharing = sh
  return true
end

-- The next quest Share next would share, or nil when the list is done.
function QC.nextShare()
  local sh = QC.sharing
  if not sh then return nil end
  return sh.ids[sh.at + 1]
end

-- Shares the next quest in the list (one press, one quest). Returns the id and true, or the id, false and why.
-- A quest that can't be shared any more is skipped over on the same press.
function QC.shareNext(api)
  local sh = QC.sharing
  if not sh then return nil, false, "none" end
  local id = sh.ids[sh.at + 1]
  if not id then return nil, false, "done" end
  sh.at = sh.at + 1
  local ok, why = QC.share(api, id)
  return id, ok, why
end

function QC.stopSharing() QC.sharing = nil end

-- ---------------------------------------------------------------- Shared with you (0.5.0)
-- From a party member's Share all notice. "coming" until the game offers it (the quest window opens with
-- it: QUEST_DETAIL), then "here"; "accepted" or "declined" after. Accept and Decline in our window call the
-- game's own AcceptQuest and DeclineQuest, only on your press, and only for the quest the game is offering.

-- The game is offering you a quest (QUEST_DETAIL). Returns true when it's one from the notice.
function QC.offered(_, id, title)
  local inc = QC.incoming
  id = tonumber(id)
  if not inc or not id or not inc.state[id] then return false end
  for k, st in pairs(inc.state) do if st == "here" and k ~= id then inc.state[k] = "coming" end end
  if inc.state[id] == "coming" or inc.state[id] == "closed" then inc.state[id] = "here" end
  if title and title ~= "" then inc.titles[id] = title end
  inc.current = id
  return true
end

-- The quest window closed (QUEST_FINISHED) without an answer from us: it can be shared again.
function QC.offerClosed()
  local inc = QC.incoming
  if not inc or not inc.current then return end
  if inc.state[inc.current] == "here" then inc.state[inc.current] = "closed" end
  inc.current = nil
end

local function replyTo(api, id, a)
  local inc = QC.incoming
  local channel = QC.channel(api)
  if inc and channel then send(api, "1+" .. inc.no .. ":" .. id .. a, channel) end
end

-- You accepted a quest (QUEST_ACCEPTED, any way you did it). Tells the sharer when it was one of theirs.
function QC.onAccepted(api, id)
  local inc = QC.incoming
  id = tonumber(id)
  if not inc or not id or not inc.state[id] or inc.state[id] == "accepted" then return false end
  inc.state[id] = "accepted"
  if inc.current == id then inc.current = nil end
  replyTo(api, id, "a")
  return true
end

-- Accept or Decline pressed in the Shared quests window. Only for the quest the game is offering now.
function QC.answerOffer(api, id, accept)
  local inc = QC.incoming
  if not inc or inc.current ~= id or inc.state[id] ~= "here" then return false, "not_here" end
  local f = accept and api.AcceptQuest or api.DeclineQuest
  if not f then return false, "unsupported" end
  local ok = pcall(f)
  if not ok then return false, "failed" end
  if not accept then
    inc.state[id] = "declined"
    inc.current = nil
    replyTo(api, id, "x")
  end   -- an accept is marked when the game says so (QUEST_ACCEPTED)
  return true
end

function QC.clearIncoming() QC.incoming = nil end

-- Counts per group member over the rows (0.4.4): { { name, done, in_log, not_done, no_addon } ... }.
function QC.counts(list, members)
  local out = {}
  for i, m in ipairs(members) do
    local c = { name = m, done = 0, in_log = 0, not_done = 0, no_addon = 0 }
    for _, q in ipairs(list) do
      local st = q.members[i] and q.members[i].status or "no_addon"
      c[st] = (c[st] or 0) + 1
    end
    out[#out + 1] = c
  end
  return out
end

-- The rows the Party quests window shows: one per quest in your log, with every group member's answer.
-- { { id, title, you = status, members = { { name, status } ... }, share = { names not done } } }
function QC.rows(api)
  local log, order, index = myLog(api)
  local members = QC.members(api)
  table.sort(members, function(a, b) return a:lower() < b:lower() end)
  local units = QC.units(api)
  local zones = QC.logZones(api)
  local out = {}
  for _, id in ipairs(order) do
    local row = { id = id, title = log[id] ~= "" and log[id] or ("Quest " .. id), members = {}, share = {},
                  rewards = QC.rewards(api, id, index[id]), index = index[id], zone = zones[id],
                  pushable = QC.pushable(api, id) }
    for _, m in ipairs(members) do
      local st = QC.answers[m] and QC.answers[m][id] or (QC.answers[m] and "not_answered") or "no_addon"
      if st == "not_answered" then st = "no_addon" end
      if st == "no_addon" and QC.unitOnQuest(api, units[m], id) then
        row.members[#row.members + 1] = { name = m, status = "in_log", seen = true }   -- the game says so
      else
        row.members[#row.members + 1] = { name = m, status = st }
      end
      if st == "not_done" then row.share[#row.share + 1] = m end
    end
    out[#out + 1] = row
  end
  return out, members
end

return QC
