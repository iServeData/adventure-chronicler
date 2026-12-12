-- MOCKED tests for the quest tracker (0.6.0): which quests it shows, Track on and off with the game's
-- watch list, the game's limit, and the party line. They use a fake game API; whether WoW Forever has
-- these functions, and how its own tracker frame behaves, is checked in the client (docs/testing.md).
local H = require("tests.lua.helper")

local function game(style)
  local api = H.api()
  api.log = { { questID = 202, title = "Fixture Wolves", level = 10 },
              { questID = 303, title = "Fixture Letters", level = 12 },
              { questID = 404, title = "Fixture Ore", level = 14 } }
  api.watched = { [202] = true }
  api.group = {}
  api.MAX_WATCHABLE_QUESTS = 2
  api.C_QuestLog = {
    IsQuestFlaggedCompleted = function() return false end,
    GetNumQuestLogEntries = function() return #api.log end,
    GetInfo = function(i)
      local q = api.log[i]
      return q and { questID = q.questID, title = q.title, level = q.level, questLogIndex = i,
                     isComplete = q.questID == 303 and 1 or nil } end,
    GetQuestObjectives = function(id)
      if id == 202 then return { { text = "Fixture wolf pelt: 3/8", finished = false } } end
      return {}
    end,
  }
  local function n()
    local c = 0
    for _ in pairs(api.watched) do c = c + 1 end
    return c
  end
  if style == "global" then
    local function idAt(i) return api.log[i] and api.log[i].questID end
    api.IsQuestWatched = function(i) return api.watched[idAt(i)] == true end
    api.AddQuestWatch = function(i) api.watched[idAt(i)] = true end
    api.RemoveQuestWatch = function(i) api.watched[idAt(i)] = nil end
    api.GetNumQuestWatches = n
  else
    api.C_QuestLog.GetQuestWatchType = function(id) return api.watched[id] and 0 or nil end
    api.C_QuestLog.AddQuestWatch = function(id) api.watched[id] = true end
    api.C_QuestLog.RemoveQuestWatch = function(id) api.watched[id] = nil end
    api.C_QuestLog.GetNumQuestWatches = n
  end
  api.IsInGroup = function() return #api.group > 0 end
  api.IsInRaid = function() return false end
  api.GetNumGroupMembers = function() return #api.group end
  api.UnitName = function(u)
    if u == "player" then return "Fixtureme" end
    local i = tonumber(u:match("^party(%d+)$") or "")
    return i and api.group[i] or nil
  end
  return api
end

describe("Quest tracker", function()
  local ns, T
  before_each(function() ns = H.load(); T = ns.tracker; ns.questcheck.reset() end)

  for _, style in ipairs({ "quest id (C_QuestLog)", "global" }) do
    local which = style == "global" and "global" or nil
    it("shows only watched quests, with level, objectives and complete (" .. style .. ")", function()
      local api = game(which)
      api.watched[303] = true
      local rows = T.rows(api)
      assert.are.equal(2, #rows)
      assert.are.equal(202, rows[1].id)
      assert.are.equal("[10] Fixture Wolves", T.titleText(rows[1]))
      assert.are.equal("Fixture wolf pelt: 3/8", rows[1].objectives[1].text)
      assert.is_false(rows[1].complete)
      assert.is_true(rows[2].complete)
    end)

    it("Track adds and removes with the game's watch list (" .. style .. ")", function()
      local api = game(which)
      assert.is_true(T.canTrack(api))
      assert.is_false(T.isWatched(api, 303, 2))
      assert.is_true(T.toggle(api, 303, 2))
      assert.is_true(api.watched[303])
      assert.is_false(T.toggle(api, 303, 2))
      assert.is_nil(api.watched[303])
    end)

    it("keeps to the game's limit (" .. style .. ")", function()
      local api = game(which)
      api.watched[303] = true
      local now, why = T.toggle(api, 404, 3)
      assert.is_nil(now)
      assert.are.equal("limit", why)
      assert.is_nil(api.watched[404])
      assert.is_false(T.toggle(api, 303, 2))   -- taking one off still works
    end)
  end

  it("says when the game didn't take it", function()
    local api = game()
    api.C_QuestLog.AddQuestWatch = function() end
    local now, why = T.toggle(api, 303, 2)
    assert.is_nil(now)
    assert.are.equal("refused", why)
  end)

  it("says when this client has no watch functions", function()
    local api = game()
    api.C_QuestLog.AddQuestWatch, api.C_QuestLog.RemoveQuestWatch = nil, nil
    assert.is_false(T.canTrack(api))
    local _, why = T.toggle(api, 303, 2)
    assert.are.equal("unsupported", why)
  end)

  it("puts the party's answers on one line, only what Quest check has", function()
    local api = game()
    api.group = { "Fixturea", "Fixtureb" }
    ns.questcheck.answers.Fixturea = { [202] = "done" }
    local rows = T.rows(api)
    assert.are.equal("Fixturea done, Fixtureb no answer", T.partyLine(rows[1]):gsub("%s+$", ""))
  end)

  it("background strength keeps to its choices", function()
    assert.are.equal(60, T.alpha(nil))
    assert.are.equal(40, T.alpha(40))
    assert.are.equal(60, T.alpha(33))
    assert.are.equal("100% (solid)", T.alphaChoiceLabel(100))
  end)

  it("settings are off by default and sorted A to Z", function()
    local d = ns.App and ns.App.DEFAULT_SETTINGS
    local src = H.read("addon/AdventureChronicler/core/app.lua")
    assert.truthy(src:find("tracker_enabled = false", 1, true))
    assert.is_nil(d)   -- app.lua isn't loaded by the helper; the source check above stands in
    local cats = ns.options.CATEGORIES
    local sorted = {}
    for i, c in ipairs(cats) do sorted[i] = c end
    table.sort(sorted)
    assert.are.same(sorted, cats)
    assert.are.equal(5, #ns.options.inCategory("Quest tracker"))
  end)
end)
