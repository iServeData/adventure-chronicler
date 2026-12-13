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

  it("lists the party in party-frame order, not A to Z (0.6.4)", function()
    local api = game()
    api.group = { "Fixturec", "Fixturea", "Fixtureb" }
    local rows = T.rows(api)
    local names = {}
    for _, m in ipairs(rows[1].members) do names[#names + 1] = m.name end
    assert.are.same({ "Fixturec", "Fixturea", "Fixtureb" }, names)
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
    assert.are.equal(13, #ns.options.inCategory("Quest tracker"))
  end)
end)

describe("Quest tracker recipes (0.6.1)", function()
  local ns, T
  before_each(function() ns = H.load(); T = ns.tracker end)

  local function api()
    local a = H.api()
    a.bags = { [2589] = 1 }
    a.C_Item.GetItemNameByID = function(id) return id == 2589 and "Fixture Cloth" or nil end
    a.C_TradeSkillUI = {
      GetRecipesTracked = function(recraft) if recraft then return {} end return { 3275 } end,
      GetRecipeSchematic = function()
        return { name = "Fixture Bandage", reagentSlotSchematics = {
          { reagentType = 1, quantityRequired = 2, required = true, reagents = { { itemID = 2589 } } },
          { reagentType = 0, quantityRequired = 1, required = false, reagents = { { itemID = 9999 } } },
          { reagentType = 1, quantityRequired = 1, required = true, reagents = { { itemID = 7777 } } } } }
      end,
    }
    return a
  end

  it("lists tracked recipes with reagents, have and need", function()
    local list = T.recipes(api())
    assert.are.equal(1, #list)
    assert.are.equal("Fixture Bandage", list[1].name)
    assert.are.equal(2, #list[1].reagents)              -- the optional slot is left out
    local name, n = T.reagentText(list[1].reagents[1])
    assert.are.equal("Fixture Cloth", name)
    assert.are.equal("1/2", n)
    name, n = T.reagentText(list[1].reagents[2])
    assert.are.equal("(item not loaded yet)", name)     -- says so rather than guessing a name
    assert.are.equal("0/1", n)
  end)

  it("is empty without recipe tracking", function()
    assert.are.same({}, T.recipes(H.api()))
  end)

  it("falls back to the recipe's name when there is no schematic", function()
    local a = api()
    a.C_TradeSkillUI.GetRecipeSchematic = nil
    a.C_TradeSkillUI.GetRecipeInfo = function() return { name = "Fixture Kit" } end
    local list = T.recipes(a)
    assert.are.equal("Fixture Kit", list[1].name)
    assert.are.same({}, list[1].reagents)
  end)
end)

describe("Quest tracker round 2 (0.6.1)", function()
  local ns, T
  before_each(function() ns = H.load(); T = ns.tracker end)

  it("gives each group position its colour and cycles the palette", function()
    local hex1 = T.colour({}, 1)
    local hex5 = T.colour({}, 5)
    assert.are.equal(hex1, hex5)                          -- past 4 reuses 1 to 4
    local _, name = T.colour({ tracker_colour2 = "teal" }, 2)
    assert.are.equal("Teal", name)
    assert.are.equal("blue", T.nextColour("red"))
    assert.are.equal("red", T.nextColour("blue", true))
    assert.are.equal(T.PALETTE[1][1], T.nextColour(T.PALETTE[#T.PALETTE][1]))
  end)

  it("reads positions from unit tokens only", function()
    assert.are.equal(2, T.position("party2"))
    assert.are.equal(7, T.position("raid7"))
    assert.is_nil(T.position("player"))
    assert.is_nil(T.position(nil))
  end)

  it("splits the game's count off either end of an objective", function()
    local a = { T.splitCount({ text = "0/40 Fixture Ore", fulfilled = 0, required = 40 }) }
    local b = { T.splitCount({ text = "Fixture Ore: 3/40", fulfilled = 3, required = 40 }) }
    assert.are.same({ "Fixture Ore", "0/40" }, a)
    assert.are.same({ "Fixture Ore", "3/40" }, b)
    assert.are.same({ "Speak to Fixture", "" }, { T.splitCount({ text = "Speak to Fixture" }) })
  end)

  it("keeps the list above the bottom of the screen", function()
    assert.are.equal(576, T.heightLimit("bottom", 600, 768, 24))
    assert.are.equal(384, T.heightLimit("half", 600, 768, 24))
    assert.are.equal(256, T.heightLimit("third", 600, 768, 24))
    assert.are.equal(176, T.heightLimit("half", 200, 768, 24))   -- never past the bottom
  end)

  it("waits for an answer before showing the party", function()
    assert.is_false(T.answered({ members = { { name = "Fixturea", status = "no_addon" } } }))
    assert.is_true(T.answered({ members = { { name = "Fixturea", status = "done" } } }))
    assert.is_false(T.anyAnswered({}))
    -- 0.6.8: the game showing a nearby member with the quest isn't an answer, but it is something to draw.
    local seen = { members = { { name = "Fixturea", status = "in_log", seen = true } } }
    assert.is_false(T.answered(seen)); assert.is_true(T.heard(seen))
    assert.is_false(T.anyAnswered({ seen })); assert.is_true(T.anyHeard({ seen }))
  end)

  it("groups tracked quests by zone A to Z, each zone in quest log order (0.6.8)", function()
    local function q(id, zone, share)
      return { id = id, title = "Fixture " .. id, zone = zone, members = {}, share = share and { "Fixturea" } or {},
               pushable = true }
    end
    local rows, groups, ids, titles = T.byZone({ q(1, "Fixture Vale", true), q(2, "Fixture Lands"),
                                                 q(3, "Fixture Vale"), q(4, "Fixture Lands", true) })
    assert.same({ 2, 4, 1, 3 }, { rows[1].id, rows[2].id, rows[3].id, rows[4].id })
    assert.equal(2, #groups); assert.equal("Fixture Lands", groups[1].zone)
    assert.same({ 4, 1 }, ids)
    assert.equal("Fixture 3", titles[3])
  end)

  it("opens the map with whichever function the client has", function()
    local calls = {}
    local api = { QuestMapFrame_OpenToQuestDetails = function(id) calls[#calls + 1] = id end,
                  C_SuperTrack = { SetSuperTrackedQuestID = function(id) calls[#calls + 1] = "st" .. id end } }
    assert.is_true(T.canMap(api))
    assert.is_true(T.openMap(api, 42))
    assert.are.same({ "st42", 42 }, calls)
    assert.is_false(T.canMap({}))
    assert.is_false(T.openMap({}, 42))
  end)

  it("finds a quest's usable item, and drops it once complete unless the game keeps it", function()
    local keep = false
    local api = { GetQuestLogSpecialItemInfo = function()
      return "|cffffffff|Hitem:1234::::|h[Fixture Rod]|h|r", "icon", 2, keep end }
    assert.are.equal(1234, T.questItem(api, 3, false).itemID)
    assert.is_nil(T.questItem(api, 3, true))
    keep = true
    assert.are.equal(1234, T.questItem(api, 3, true).itemID)
    assert.is_nil(T.questItem({}, 3, false))
  end)

  it("Reset puts every colour back", function()
    local s = { tracker_colour1 = "teal", tracker_colour2 = "pink" }
    local d = { tracker_colour1 = "red", tracker_colour2 = "blue" }
    ns.options.reset(s, d, { { keys = { "tracker_colour1", "tracker_colour2" } } })
    assert.are.same(d, s)
  end)
end)

describe("Quest tracker menus, focus and colours (0.6.2)", function()
  local ns, T
  before_each(function() ns = H.load(); T = ns.tracker end)

  local function api(over)
    local focused = 0
    local a = {
      GetQuestDifficultyColor = function(level) return level > 40 and { r = 1, g = 0.5, b = 0.25 }
        or { r = 0.25, g = 0.75, b = 0.25 } end,
      C_SuperTrack = { GetSuperTrackedQuestID = function() return focused end,
                       SetSuperTrackedQuestID = function(id) focused = id end },
      QuestUtil = { OpenQuestDetails = function() end },
      QuestMapFrame_OpenToQuestDetails = function() end,
      QuestMapQuestOptions_AbandonQuest = function() end,
      AddQuestWatch = function() end, RemoveQuestWatch = function() end,
    }
    for k, v in pairs(over or {}) do a[k] = v end
    return a
  end

  it("colours titles with the game's difficulty colour, or none", function()
    assert.are.same({ 1, 0.5, 0.25 }, { T.difficulty(api(), 44, 1) })
    assert.are.same({ 0.25, 0.75, 0.25 }, { T.difficulty(api(), 38, 1) })
    assert.is_nil(T.difficulty({}, 38, 1))
    assert.is_nil(T.difficulty(api(), nil, 1))
  end)

  it("uses the difficulty the game rates the quest for you first, as its quest log does (0.6.5)", function()
    local rated = api({
      C_PlayerInfo = { GetContentDifficultyQuestForPlayer = function(id) return id == 7 and 1 or nil end },
      GetDifficultyColor = function(rating) return rating == 1 and { r = 0.25, g = 0.75, b = 0.25 } end,
      GetQuestDifficultyColor = function() return { r = 0.5, g = 0.5, b = 0.5 } end,
    })
    assert.are.same({ 0.25, 0.75, 0.25 }, { T.difficulty(rated, 38, 7) })   -- the game's rating: green
    assert.are.same({ 0.5, 0.5, 0.5 }, { T.difficulty(rated, 38, 8) })      -- no rating: level-based colour
  end)

  it("focuses a quest and stops focusing it", function()
    local a = api()
    assert.is_nil(T.focused(a))
    assert.is_true(T.focus(a, 42)); assert.are.equal(42, T.focused(a))
    assert.is_true(T.focus(a, 42)); assert.is_nil(T.focused(a))
    assert.is_false(T.canFocus({}))
  end)

  it("offers the game's choices that this client has", function()
    local a = api()
    local keys = {}
    for _, c in ipairs(T.questMenu(a, { id = 7, index = 2 }, true)) do keys[#keys + 1] = c[1] end
    assert.are.same({ "focus", "details", "map", "share", "untrack", "abandon" }, keys)
    T.focus(a, 7)
    assert.are.equal("Stop focusing", T.questMenu(a, { id = 7 }, false)[1][2])
    assert.are.same({}, T.questMenu({}, { id = 7 }, false))
  end)

  it("Abandon goes to the game's own confirmation", function()
    local asked
    local a = api({ QuestMapQuestOptions_AbandonQuest = function(id) asked = id end })
    assert.is_true(T.questAction(a, { id = 9 }, "abandon"))
    assert.are.equal(9, asked)
  end)

  it("untracks a recipe the way the game does", function()
    local got
    local a = { C_TradeSkillUI = { SetRecipeTracked = function(...) got = { ... } end } }
    assert.is_true(T.untrackRecipe(a, { id = 3275, recraft = false }))
    assert.are.same({ 3275, false, false }, got)
    assert.is_false(T.untrackRecipe({}, { id = 3275 }))
  end)
end)
