-- MOCKED: the 0.3.2 fixes for WoW Forever, against a fake API modelled on what a real 0.3.0 log showed
-- (every loot window listed twice; no GetQuestLogTitle, only C_QuestLog; reward names not loaded yet).
-- All quests, items and text here are synthetic. Nothing here proves how the real client behaves.
local H = require("tests.lua.helper")

local function setup(settings)
  local ns = H.load()
  local db = ns.Session.newStore()
  local c = H.clock()
  ns.Session.start(db, c.now())
  local api = H.api()
  local ctx = H.ctx(ns, db, c, api, settings)
  ctx.fillItemName = function(id, name) return ns.Session.fillItemName(db, c.now(), id, name) end
  for _, m in pairs(ns.capture) do m.reset() end
  return ns, db, c, api, ctx
end

local function obs(db) return db.sessions[db.active_id].observations end

local function lootWindow(api, items)
  api.GetNumLootItems = function() return #items end
  api.GetLootSlotLink = function(i) return "|cffffffff|Hitem:" .. items[i][1] .. "::|h[" .. items[i][2] .. "]|h|r" end
  api.GetLootSlotInfo = function(i) return nil, nil, items[i][3] or 1 end
end

describe("loot windows on Forever", function()
  it("records a window once when the game reports it twice", function()
    local ns, db, c, api, ctx = setup({ record_personal_loot = true })
    lootWindow(api, { { 9101, "Fixture Hide" }, { 9102, "Fixture Cloth", 2 } })
    ns.capture.loot.onReady(ctx)
    ns.capture.loot.onReady(ctx) -- same moment, window still open
    c.advance(1); ns.capture.loot.onReady(ctx) -- one second later
    assert.equal(1, #obs(db))
    ns.capture.loot.onClosed()
    c.advance(1); ns.capture.loot.onReady(ctx) -- closed, but within 2 seconds: still the same window
    assert.equal(1, #obs(db))
  end)

  it("keeps separate windows, including the same items a little later", function()
    local ns, db, c, api, ctx = setup({ record_personal_loot = true })
    lootWindow(api, { { 9101, "Fixture Hide" } })
    ns.capture.loot.onReady(ctx); ns.capture.loot.onClosed()
    c.advance(5); ns.capture.loot.onReady(ctx); ns.capture.loot.onClosed()
    lootWindow(api, { { 9103, "Fixture Feather" } })
    c.advance(1); ns.capture.loot.onReady(ctx)
    assert.equal(3, #obs(db))
  end)
end)

-- A C_QuestLog-only quest log, as on Forever: no GetQuestLogTitle or GetNumQuestLogEntries globals.
local function modernLog(api, entries)
  api.selected = 0
  api.C_QuestLog = {
    GetNumQuestLogEntries = function() return #entries end,
    GetInfo = function(i)
      local e = entries[i]
      if e.header then return { title = e.header, isHeader = true, questLogIndex = i } end
      return { title = e.title, questID = e.id, level = e.level or 30, isHeader = false, questLogIndex = i }
    end,
    GetQuestObjectives = function(id)
      for _, e in ipairs(entries) do
        if e.id == id then
          local out = {}
          for _, o in ipairs(e.objectives or {}) do
            out[#out + 1] = { text = o[1], type = "monster", finished = o[2] == true,
                              numFulfilled = o[3], numRequired = o[4] }
          end
          return out
        end
      end
      return {}
    end,
    IsComplete = function(id) for _, e in ipairs(entries) do if e.id == id then return e.complete == true end end end,
    GetSelectedQuest = function() return api.selected end,
    SetSelectedQuest = function(id) api.selected = id end,
    GetTitleForQuestID = function(id) for _, e in ipairs(entries) do if e.id == id then return e.title end end end,
  }
  api.GetQuestLogQuestText = function()
    for _, e in ipairs(entries) do if e.id == api.selected then return e.description, e.summary end end
  end
  return entries
end

describe("quest log on Forever (C_QuestLog only)", function()
  it("records objectives and the summary when a quest is accepted, and keeps the player's selection", function()
    local ns, db, _, api, ctx = setup()
    modernLog(api, { { header = "Fixture Barrens" },
      { id = 9201, title = "Fixture Family", summary = "Find the fixture heirloom.",
        description = "A long synthetic speech.",
        objectives = { { "Fixture Heirloom: 0/1", false, 0, 1 } } },
      { id = 9202, title = "Fixture Errand" } })
    api.selected = 9202
    ns.capture.quests.onAccepted(ctx, 9201)
    local o = obs(db)[1]
    assert.equal("quest.accepted", o.type)
    assert.equal("Fixture Family", o.data.title)
    assert.equal("Find the fixture heirloom.", o.data.summary)
    assert.is_nil(o.data.description)
    assert.same({ index = 1, text = "Fixture Heirloom: 0/1", type = "monster", finished = false, fulfilled = 0,
                  required = 1 }, o.data.objectives[1])
    assert.equal(9202, api.selected)
  end)

  it("lists quests already in the log at Start and records progress", function()
    local ns, db, _, api, ctx = setup()
    local log = modernLog(api, { { id = 9203, title = "Fixture Wolves",
                                   objectives = { { "Fixture Wolf slain: 2/8", false, 2, 8 } } },
                                  { id = 9204, title = "Fixture Done", complete = true } })
    ns.capture.quests.snapshot(ctx)
    local snap = obs(db)[1]
    assert.equal("quest.snapshot", snap.type); assert.equal(2, snap.data.listed)
    assert.is_true(snap.data.quests[2].complete)
    log[1].objectives = { { "Fixture Wolf slain: 3/8", false, 3, 8 } }
    ns.capture.quests.onLogUpdate(ctx)
    local p = obs(db)[2]
    assert.equal("quest.progress", p.type); assert.equal(3, p.data.fulfilled)
  end)
end)

describe("finished quests (0.6.3)", function()
  it("is complete when IsComplete or ReadyForTurnIn says so, even with the log entry's flag false", function()
    local ns, _, _, api = setup()
    modernLog(api, { { id = 9301, title = "Fixture Ready" }, { id = 9302, title = "Fixture Turn In" },
                     { id = 9303, title = "Fixture Open" } })
    local info = api.C_QuestLog.GetInfo
    api.C_QuestLog.GetInfo = function(i) local t = info(i); t.isComplete = false; return t end
    api.C_QuestLog.IsComplete = function(id) return id == 9301 end
    api.C_QuestLog.ReadyForTurnIn = function(id) return id == 9302 end
    local log = ns.capture.quests.readLog(api)
    assert.is_true(log[9301].complete)
    assert.is_true(log[9302].complete)
    assert.is_false(log[9303].complete)
  end)
end)

describe("failed quests (0.6.5)", function()
  it("is failed when C_QuestLog.IsFailed says so or the log entry says -1", function()
    local ns, _, _, api = setup()
    modernLog(api, { { id = 9401, title = "Fixture Escort" }, { id = 9402, title = "Fixture Timed" },
                     { id = 9403, title = "Fixture Fine" } })
    local info = api.C_QuestLog.GetInfo
    api.C_QuestLog.GetInfo = function(i)
      local t = info(i); if t.questID == 9402 then t.isComplete = -1 end; return t
    end
    api.C_QuestLog.IsFailed = function(id) return id == 9401 end
    local log = ns.capture.quests.readLog(api)
    assert.is_true(log[9401].failed)
    assert.is_true(log[9402].failed)
    assert.is_false(log[9403].failed)
    assert.is_false(log[9402].complete)
  end)
end)

describe("objectives that reach the quest log after QUEST_ACCEPTED (0.3.3)", function()
  it("fills in empty fields from the next log updates, without adding entries", function()
    local ns, db, c, api, ctx = setup()
    local log = modernLog(api, { { id = 9211, title = "Fixture Crystal", summary = "Bring a fixture crystal." } })
    ns.capture.quests.onAccepted(ctx, 9211) -- the log has the quest but no objectives yet
    local o = obs(db)[1]
    assert.same({}, o.data.objectives)
    c.advance(1)
    log[1].objectives = { { "Fixture Crystal: 0/1", false, 0, 1 } }
    ns.capture.quests.onLogUpdate(ctx)
    assert.equal(1, #obs(db)) -- filled in place, not a second entry, and not counted as progress
    assert.equal("Fixture Crystal: 0/1", o.data.objectives[1].text)
    assert.equal("Bring a fixture crystal.", o.data.summary)
    assert.is_nil(ns.capture.quests.late[9211])
  end)

  it("fills in a quest the log didn't list yet, title from the log", function()
    local ns, db, c, api, ctx = setup()
    local entries = {}
    local log = modernLog(api, entries)
    api.C_QuestLog.GetTitleForQuestID = function() return nil end
    ns.capture.quests.onAccepted(ctx, 9212)
    local o = obs(db)[1]
    assert.is_nil(o.data.title)
    c.advance(2)
    log[1] = { id = 9212, title = "Fixture Late", objectives = { { "Fixture Shard: 0/3", false, 0, 3 } } }
    ns.capture.quests.onLogUpdate(ctx)
    assert.equal("Fixture Late", o.data.title); assert.equal(3, o.data.objectives[1].required)
  end)

  it("stops looking after the retry window and never invents objectives", function()
    local ns, db, c, api, ctx = setup()
    local log = modernLog(api, { { id = 9213, title = "Fixture Talk" } })
    ns.capture.quests.onAccepted(ctx, 9213)
    c.advance(ns.capture.quests.ACCEPT_RETRY + 1)
    ns.capture.quests.onLogUpdate(ctx)
    assert.is_nil(ns.capture.quests.late[9213])
    log[1].objectives = { { "Fixture Word: 0/1", false, 0, 1 } }
    ns.capture.quests.onLogUpdate(ctx)
    assert.same({}, obs(db)[1].data.objectives) -- too late: left as recorded
  end)

  it("doesn't retry when the objectives were there at once", function()
    local ns, _, _, api, ctx = setup()
    modernLog(api, { { id = 9214, title = "Fixture Ready", objectives = { { "Fixture Hide: 0/2", false, 0, 2 } } } })
    ns.capture.quests.onAccepted(ctx, 9214)
    assert.is_nil(ns.capture.quests.late[9214])
  end)
end)

describe("reward names that load later", function()
  it("fills in the name on the offer and on the recorded observations, for that item only", function()
    local ns, db, _, api, ctx = setup()
    local loaded = {}
    api.C_Item.RequestLoadItemDataByID = function() end
    api.C_Item.GetItemNameByID = function(id) return loaded[id] end
    api.GetQuestID = function() return 9301 end
    api.GetTitleText = function() return "Fixture Reward" end
    api.GetNumQuestChoices = function() return 2 end
    api.GetNumQuestRewards = function() return 0 end
    api.GetQuestItemInfo = function(_, i) return "", nil, 1, nil, nil, 9400 + i end
    ns.capture.quests.onComplete(ctx)
    ns.capture.quests.onGetQuestReward(ctx, 1)
    local offer, sel = obs(db)[1], obs(db)[2]
    assert.is_true(offer.data.choices[1].name_pending)
    ns.capture.quests.onItemInfo(ctx, 9401, true) -- not loaded yet: nothing changes
    assert.is_true(offer.data.choices[1].name_pending)
    loaded[9401] = "Fixture Boots"
    ns.capture.quests.onItemInfo(ctx, 9401, true)
    assert.equal("Fixture Boots", offer.data.choices[1].name); assert.is_nil(offer.data.choices[1].name_pending)
    assert.equal("Fixture Boots", sel.data.name)
    assert.is_true(offer.data.choices[2].name_pending) -- the other item stays pending
    loaded[9999] = "Unrelated"
    ns.capture.quests.onItemInfo(ctx, 9999, true) -- an item nobody asked about: ignored
    assert.equal(2, #obs(db))
  end)
end)

-- MOCKED: C_Map, the quest log and the watch list are fakes. Nothing here proves the real client agrees.
describe("track this zone's quests and pins (0.6.5)", function()
  -- 0.6.9: you're in a Fixture Vale subzone; the zone is the zone-type map above it.
  local function zoneMaps(api, zoneName)
    local maps = { [11] = { name = "Fixture Shore", mapType = 5, parentMapID = 10 },
                   [10] = { name = zoneName or "Fixture Vale", mapType = 3, parentMapID = 2 },
                   [2] = { name = "Fixture Continent", mapType = 2, parentMapID = 1 },
                   [1] = { name = "Fixture World", mapType = 1, parentMapID = 0 } }
    api.C_Map = { GetBestMapForUnit = function() return 11 end, GetMapInfo = function(m) return maps[m] end }
  end
  local function zoneLog(api, onMap)
    zoneMaps(api)
    modernLog(api, { { header = "Fixture Vale" }, { id = 9501, title = "Fixture Here" },
                     { id = 9502, title = "Fixture Also Here" }, { header = "Fixture Hills" },
                     { id = 9503, title = "Fixture Away" }, { id = 9504, title = "Fixture Pinned" },
                     { id = 9505, title = "Fixture Focused" } })
    local watched = {}
    api.C_QuestLog.IsOnMap = function(id) return onMap[id] == true, false end
    api.C_QuestLog.GetQuestWatchType = function(id) return watched[id] and 0 or nil end
    api.C_QuestLog.AddQuestWatch = function(id) watched[id] = true end
    api.C_QuestLog.RemoveQuestWatch = function(id) watched[id] = nil end
    api.C_QuestLog.GetNumQuestWatches = function() local n = 0; for _ in pairs(watched) do n = n + 1 end; return n end
    return watched
  end

  it("tracks the quests under this zone's heading, untracks the rest, keeps focused and pinned", function()
    local ns, _, _, api = setup()
    -- The game's on-map answer is backwards here (as seen in game); it isn't used.
    local watched = zoneLog(api, { [9503] = true })
    watched[9503] = true; watched[9504] = true
    local pins = { [9504] = true }
    local plan = ns.tracker.zonePlan(api, pins, 9505)
    local added, removed = ns.tracker.applyPlan(api, plan)
    assert.same({ [9501] = true, [9502] = true, [9504] = true, [9505] = true }, watched)
    assert.equal(3, added); assert.equal(1, removed)
    assert.equal(1, plan.kept_focus); assert.equal(1, plan.kept_pins)
    -- A second run changes nothing.
    plan = ns.tracker.zonePlan(api, pins, 9505)
    assert.equal(0, #plan.add + #plan.remove)
  end)

  it("puts focused and pinned first when the game has a watch limit", function()
    local ns, _, _, api = setup()
    local watched = zoneLog(api, {})
    api.MAX_WATCHABLE_QUESTS = 2
    ns.tracker.applyPlan(api, ns.tracker.zonePlan(api, { [9504] = true }, 9505))
    assert.same({ [9504] = true, [9505] = true }, watched)
  end)

  it("pins toggle by quest ID and prune quests that left the log", function()
    local ns = setup()
    local pins = {}
    assert.is_true(ns.tracker.togglePin(pins, 9504))
    assert.is_true(ns.tracker.isPinned(pins, 9504))
    assert.is_false(ns.tracker.togglePin(pins, 9504))
    pins[9504] = true; pins[9999] = true
    ns.tracker.prunePins(pins, { [9504] = true })
    assert.same({ [9504] = true }, pins)
  end)

  it("Track all and Untrack all change only what's needed and stop at the limit", function()
    local ns, _, _, api = setup()
    local watched = zoneLog(api, {})
    local qs = { { id = 9501 }, { id = 9502 }, { id = 9503 } }
    watched[9502] = true
    assert.equal(2, ns.tracker.wouldChange(api, qs, true))
    assert.equal(1, ns.tracker.wouldChange(api, qs, false))
    api.MAX_WATCHABLE_QUESTS = 2
    local changed, limited = ns.tracker.setAll(api, qs, true)
    assert.equal(1, changed); assert.is_true(limited)
    changed = ns.tracker.setAll(api, qs, false)
    assert.equal(2, changed); assert.same({}, watched)
  end)

  it("finds the zone from the map, else the zone text, and is off when neither is there", function()
    local ns, _, _, api = setup()
    zoneLog(api, {})
    assert.equal("Fixture Vale", ns.tracker.zoneName(api))
    assert.same({ [9501] = true, [9502] = true }, ns.tracker.zoneQuests(api))
    api.C_Map = nil
    api.GetRealZoneText = function() return "Fixture Hills" end
    assert.equal("Fixture Hills", ns.tracker.zoneName(api))
    assert.same({ [9503] = true, [9504] = true, [9505] = true }, ns.tracker.zoneQuests(api))
    api.GetRealZoneText = nil
    assert.is_nil(ns.tracker.zoneName(api))
    assert.same({}, ns.tracker.zoneQuests(api))
    assert.is_false(ns.tracker.canZone(api))
  end)

  it("tracks nothing new when no log heading matches the zone", function()
    local ns, _, _, api = setup()
    local watched = zoneLog(api, {})
    zoneMaps(api, "Fixture Elsewhere")
    watched[9501] = true
    ns.tracker.applyPlan(api, ns.tracker.zonePlan(api, {}, nil))
    assert.same({}, watched)
  end)
end)
