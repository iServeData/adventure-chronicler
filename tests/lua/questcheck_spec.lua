-- MOCKED tests for Quest check (0.4.0): the self check, the party ask and answer messages, and what is
-- ignored. They use a fake game API; whether WoW Forever has these functions is checked in the client.
local H = require("tests.lua.helper")

local function game(over)
  local api = H.api()
  api.done = { [101] = true }
  api.log = { { questID = 202, title = "Fixture Wolves" }, { questID = 303, title = "Fixture Letters" } }
  api.sent = {}
  api.group = { "Fixturea", "Fixtureb" }
  api.C_QuestLog = {
    IsQuestFlaggedCompleted = function(id) return api.done[id] == true end,
    GetNumQuestLogEntries = function() return #api.log end,
    GetInfo = function(i) local q = api.log[i]; return q and { questID = q.questID, title = q.title, level = 10 } end,
    GetQuestObjectives = function() return {} end,
    GetTitleForQuestID = function(id) return id == 101 and "Fixture Old Quest" or nil end,
  }
  api.C_ChatInfo = { SendAddonMessage = function(p, m, c) api.sent[#api.sent + 1] = { p, m, c } end,
                     RegisterAddonMessagePrefix = function() end }
  api.IsInGroup = function() return #api.group > 0 end
  api.IsInRaid = function() return false end
  api.GetNumGroupMembers = function() return #api.group end
  api.UnitName = function(u)
    if u == "player" then return "Fixtureme" end
    local i = tonumber(u:match("^party(%d+)$") or "")
    return i and api.group[i] or nil
  end
  for k, v in pairs(over or {}) do api[k] = v end
  return api
end

local ON = { party_quest_answers = true, party_quest_ask_first = false }

describe("Quest check", function()
  local ns, QC
  before_each(function() ns = H.load(); QC = ns.questcheck; QC.reset() end)

  it("checks your own character by quest number", function()
    local api = game()
    local hits = QC.selfCheck(api, {}, "101")
    assert.are.equal("done", hits[1].status)
    assert.are.equal("Fixture Old Quest", hits[1].title)
    assert.are.equal("not_done", QC.selfCheck(api, {}, "[999]")[1].status)
    assert.are.equal("in_log", QC.selfCheck(api, {}, "quest 202")[1].status)
    assert.truthy(QC.selfLine(hits[1]):find("you've done it", 1, true))
  end)

  it("finds names in your log and your recorded sessions", function()
    local api = game()
    local db = { sessions = { a = { observations = {
      { type = "quest.turned_in", data = { quest_id = 101, title = "Fixture Old Quest" } } } } } }
    local hits = QC.selfCheck(api, db, "old quest")
    assert.are.equal(101, hits[1].id)
    assert.are.equal("done", hits[1].status)
    assert.are.equal("in_log", QC.selfCheck(api, db, "WOLVES")[1].status)
    local _, why = QC.selfCheck(api, db, "dragons")
    assert.are.equal("not_found", why)
    local _, empty = QC.selfCheck(api, db, "  ")
    assert.are.equal("empty", empty)
  end)

  it("says the game doesn't say when the client has no completed-quest function", function()
    local api = game()
    api.C_QuestLog.IsQuestFlaggedCompleted = nil
    local hits = QC.selfCheck(api, {}, "999")
    assert.is_nil(hits[1].status)
    assert.truthy(QC.selfLine(hits[1]):find("doesn't say", 1, true))
  end)

  it("asks the party about the quests in your log, only when grouped", function()
    local api = game()
    assert.is_true(QC.ask(api, 100))
    assert.are.same({ "ACQUEST", "1?1:202,303", "PARTY" }, api.sent[1])
    local ok, why = QC.ask(api, 102)
    assert.is_false(ok); assert.are.equal("wait", why)
    api.group = {}
    local ok2, why2 = QC.ask(api, 200)
    assert.is_false(ok2); assert.are.equal("alone", why2)
  end)

  it("answers with done, in my log or not done only", function()
    local api = game()
    assert.are.equal("answered", QC.onMessage(api, ON, 10, "ACQUEST", "1?4:101,202,999", "PARTY", "Fixturea"))
    assert.are.same({ "ACQUEST", "1=4:101d,202l,999n", "PARTY" }, api.sent[1])
  end)

  it("asks first, once per member, and never answers with the setting off", function()
    local api = game()
    local asked
    local s = { party_quest_answers = true, party_quest_ask_first = true }
    assert.are.equal("asking", QC.onMessage(api, s, 10, "ACQUEST", "1?1:101", "PARTY", "Fixturea",
      function(who, n, go) asked = { who, n }; go() end))
    assert.are.same({ "Fixturea", 1 }, asked)
    assert.are.equal(1, #api.sent)
    assert.are.equal("answered", QC.onMessage(api, s, 20, "ACQUEST", "1?2:101", "PARTY", "Fixturea-Realm"))
    assert.are.equal("ignored", QC.onMessage(api, { party_quest_answers = false }, 30, "ACQUEST", "1?3:101",
      "PARTY", "Fixtureb"))
  end)

  it("matches WoW Forever's two-name senders to the group (0.4.3)", function()
    -- Forever: UnitName gives the second name as its second value; messages come from "First Second".
    local api = game({ WOW_PROJECT_ID = 18, WOW_PROJECT_CAMELOT = 18 })
    local second = { Fixtureme = "Fixturehome", Fixturea = "Fixturevale", Fixtureb = "Fixturedoon" }
    local plain = api.UnitName
    api.UnitName = function(u) local n = plain(u); return n, n and second[n] end
    assert.are.same({ "Fixturea Fixturevale", "Fixtureb Fixturedoon" }, QC.members(api))
    assert.are.equal("answered", QC.onMessage(api, ON, 10, "ACQUEST", "1?4:101,202", "PARTY", "Fixturea Fixturevale"))
    assert.are.same({ "ACQUEST", "1=4:101d,202l", "PARTY" }, api.sent[1])
    assert.are.equal("ignored", QC.onMessage(api, ON, 20, "ACQUEST", "1?5:101", "PARTY", "Fixtureme Fixturehome"))
    assert.are.equal("ignored", QC.onMessage(api, ON, 30, "ACQUEST", "1?6:101", "PARTY", "Fixturea Fixtureother"))
    assert.is_true((QC.ask(api, 100)))
    local no = QC.asked.no
    assert.are.equal("stored", QC.onMessage(api, ON, 101, "ACQUEST", "1=" .. no .. ":202d", "PARTY",
      "Fixtureb Fixturedoon"))
    local rows = QC.rows(api)
    assert.are.same({ name = "Fixtureb Fixturedoon", status = "done" }, rows[1].members[2])
  end)

  it("uses one name on retail and the other editions (0.4.3)", function()
    -- There UnitName's second value is a realm (cross-realm members) and senders are "Name-Realm".
    local api = game({ WOW_PROJECT_ID = 1, WOW_PROJECT_CAMELOT = 18 })
    local plain = api.UnitName
    api.UnitName = function(u) local n = plain(u); return n, n == "Fixturea" and "Fixturerealm" or nil end
    assert.are.same({ "Fixturea", "Fixtureb" }, QC.members(api))
    assert.are.equal("answered", QC.onMessage(api, ON, 10, "ACQUEST", "1?4:101", "PARTY", "Fixturea-Fixturerealm"))
    assert.are.equal("ignored", QC.onMessage(api, ON, 20, "ACQUEST", "1?5:101", "PARTY", "Fixtureb Fixturedoon"))
    assert.is_false(QC.forever(api))
    assert.is_true(QC.forever({ WOW_PROJECT_ID = 18 }))
  end)

  it("groups quests by quest log zone, counts answers and shares on a press (0.4.4)", function()
    local api = game()
    local entries = { { isHeader = true, title = "Fixture Vale" }, { questID = 202, title = "Fixture Wolves" },
                      { isHeader = true, title = "Fixture Hills" }, { questID = 303, title = "Fixture Letters" } }
    api.C_QuestLog.GetNumQuestLogEntries = function() return #entries end
    api.C_QuestLog.GetInfo = function(i) return entries[i] end
    local zones, order = QC.logZones(api)
    assert.are.same({ [202] = "Fixture Vale", [303] = "Fixture Hills" }, zones)
    assert.are.same({ "Fixture Vale", "Fixture Hills" }, order)
    assert.is_true((QC.ask(api, 100)))
    QC.onMessage(api, ON, 101, "ACQUEST", "1=" .. QC.asked.no .. ":202d,303n", "PARTY", "Fixturea")
    local list, members = QC.rows(api)
    local groups = QC.groups(list)
    assert.are.equal(2, #groups)
    -- 0.5.0: zones A to Z, not the game's order.
    assert.are.equal("Fixture Hills", groups[1].zone); assert.are.equal(1, groups[1].share)
    assert.are.equal("Fixture Vale", groups[2].zone); assert.are.equal(0, groups[2].share)
    local c = QC.counts(list, members)
    assert.are.same({ name = "Fixturea", done = 1, in_log = 0, not_done = 1, no_addon = 0 }, c[1])
    assert.are.same({ name = "Fixtureb", done = 0, in_log = 0, not_done = 0, no_addon = 2 }, c[2])
    -- Share: only when the game says the quest can be shared; the player's selection is put back.
    assert.is_nil(QC.pushable(api, 202))
    local selected, pushed = 7, 0
    api.C_QuestLog.IsPushableQuest = function(id) return id == 202 end
    api.C_QuestLog.GetSelectedQuest = function() return selected end
    api.C_QuestLog.SetSelectedQuest = function(id) selected = id end
    api.QuestLogPushQuest = function() pushed = pushed + 1 end
    assert.is_true((QC.share(api, 202)))
    assert.are.equal(1, pushed); assert.are.equal(7, selected)
    local ok, why = QC.share(api, 303)
    assert.is_false(ok); assert.are.equal("not_shareable", why)
    api.group = {}
    local ok2, why2 = QC.share(api, 202)
    assert.is_false(ok2); assert.are.equal("alone", why2)
    assert.are.equal(1, pushed)
  end)

  it("reports why the game refused to send an ask (0.4.3)", function()
    local api = game()
    api.C_ChatInfo.SendAddonMessage = function() return 11 end
    local ok, why = QC.ask(api, 100)
    assert.is_false(ok); assert.are.equal("lockdown", why)
    assert.is_nil(QC.asked)
    api.C_ChatInfo.SendAddonMessage = function() return 0 end
    assert.is_true((QC.ask(api, 200)))
  end)

  it("ignores strangers, yourself, other channels, bad numbers and floods", function()
    local api = game()
    assert.are.equal("ignored", QC.onMessage(api, ON, 1, "ACQUEST", "1?1:101", "PARTY", "Stranger"))
    assert.are.equal("ignored", QC.onMessage(api, ON, 1, "ACQUEST", "1?1:101", "PARTY", "Fixtureme"))
    assert.are.equal("ignored", QC.onMessage(api, ON, 1, "ACQUEST", "1?1:101", "WHISPER", "Fixturea"))
    assert.are.equal("ignored", QC.onMessage(api, ON, 1, "OTHER", "1?1:101", "PARTY", "Fixturea"))
    assert.are.equal("ignored", QC.onMessage(api, ON, 1, "ACQUEST", "1?1:abc", "PARTY", "Fixturea"))
    assert.are.equal("ignored", QC.onMessage(api, ON, 1, "ACQUEST", "1?1:0", "PARTY", "Fixturea"))
    assert.are.equal("ignored", QC.onMessage(api, ON, 1, "ACQUEST", "1?1:12345678", "PARTY", "Fixturea"))
    local many = {}
    for i = 1, 41 do many[#many + 1] = tostring(i) end
    assert.are.equal("ignored", QC.onMessage(api, ON, 1, "ACQUEST", "1?1:" .. table.concat(many, ","), "PARTY",
      "Fixturea"))
    assert.are.equal("answered", QC.onMessage(api, ON, 1, "ACQUEST", "1?1:101", "PARTY", "Fixturea"))
    assert.are.equal("ignored", QC.onMessage(api, ON, 2, "ACQUEST", "1?2:101", "PARTY", "Fixturea"))
  end)

  it("keeps answers to your latest ask in memory and shows who you could share with", function()
    local api = game()
    QC.ask(api, 100)
    assert.are.equal("stored", QC.onMessage(api, ON, 101, "ACQUEST", "1=1:202d,303n,999n", "PARTY", "Fixturea"))
    assert.are.equal("ignored", QC.onMessage(api, ON, 101, "ACQUEST", "1=7:202d", "PARTY", "Fixtureb"))
    local rows = QC.rows(api)
    assert.are.equal(2, #rows)
    assert.are.same({ { name = "Fixturea", status = "done" }, { name = "Fixtureb", status = "no_addon" } },
      rows[1].members)
    assert.are.same({ "Fixturea" }, rows[2].share)
    api.group = { "Fixtureb" }
    QC.onRoster(api)
    assert.is_nil(QC.answers.Fixturea)
    api.group = {}
    QC.onRoster(api)
    assert.is_nil(QC.asked)
  end)

  it("shows Has it from the game for members without the add-on (0.4.2)", function()
    local api = game()
    api.C_QuestLog.IsUnitOnQuest = function(unit, id) return unit == "party2" and id == 303 end
    local rows = QC.rows(api)
    assert.are.same({ name = "Fixtureb", status = "no_addon" }, rows[1].members[2])
    assert.are.same({ name = "Fixtureb", status = "in_log", seen = true }, rows[2].members[2])
    assert.are.same({}, rows[2].share)                     -- the game never says Not done
    QC.ask(api, 100)
    QC.onMessage(api, ON, 101, "ACQUEST", "1=1:202n,303d", "PARTY", "Fixtureb")
    rows = QC.rows(api)
    assert.are.same({ name = "Fixtureb", status = "done" }, rows[2].members[2])   -- their own answer wins
    assert.are.same({ "Fixtureb" }, rows[1].share)
  end)

  it("uses the older quest-number function, and says nothing on a client without either", function()
    local api = game()
    api.IsUnitOnQuestByQuestID = function(id, unit) return (id == 202 and unit == "party1") and 1 or nil end
    assert.is_true(QC.unitOnQuest(api, "party1", 202))
    assert.is_false(QC.unitOnQuest(api, "party1", 303))
    api.IsUnitOnQuestByQuestID = function() error("not here") end
    assert.is_false(QC.unitOnQuest(api, "party1", 202))
    api.IsUnitOnQuestByQuestID = nil
    assert.is_nil(QC.unitOnQuest(api, "party1", 202))
    assert.is_nil(QC.unitOnQuest(api, nil, 202))
  end)

  it("reads each quest's reward items once, and puts your quest log selection back (0.4.2)", function()
    local api = game()
    local selected, sets = 303, 0
    api.C_QuestLog.GetSelectedQuest = function() return selected end
    api.C_QuestLog.SetSelectedQuest = function(id) selected = id; sets = sets + 1 end
    local REW = { [202] = { choice = { { 9001, "Fixture Mantle" }, { 9002, "Fixture Band" } },
                            reward = { { 9003, "Fixture Potion", 5 } } } }
    api.GetNumQuestLogChoices = function() return #((REW[selected] or {}).choice or {}) end
    api.GetNumQuestLogRewards = function() return #((REW[selected] or {}).reward or {}) end
    api.GetQuestLogChoiceInfo = function(i) local c = REW[selected].choice[i]; return c[2], 0, 1 end
    api.GetQuestLogRewardInfo = function(i) local c = REW[selected].reward[i]; return c[2], 0, c[3] end
    api.GetQuestLogItemLink = function(kind, i)
      local c = REW[selected] and REW[selected][kind] and REW[selected][kind][i]
      return c and ("|cffffffff|Hitem:" .. c[1] .. "::::|h[" .. c[2] .. "]|h|r") or nil
    end
    local rows = QC.rows(api)
    assert.are.same({ { item_id = 9001, name = "Fixture Mantle", count = 1, kind = "choice" },
                      { item_id = 9002, name = "Fixture Band", count = 1, kind = "choice" },
                      { item_id = 9003, name = "Fixture Potion", count = 5, kind = "reward" } }, rows[1].rewards)
    assert.are.same({}, rows[2].rewards)
    assert.are.equal(303, selected)                        -- the player's selection is back
    local before = sets
    QC.rows(api); QC.rows(api)
    assert.are.equal(before, sets)                         -- kept in memory, not read again
  end)

  it("reads again later when the game hasn't loaded an item, and copes with older clients", function()
    local api = game()
    local loaded, reads, sel = false, 0, 1
    api.GetQuestLogSelection = function() return sel end
    api.SelectQuestLogEntry = function(i) sel = i end
    api.GetNumQuestLogChoices = function() reads = reads + 1; return 1 end
    api.GetQuestLogChoiceInfo = function() return "Fixture Cloak", 0, 1 end
    api.GetQuestLogItemLink = function() return loaded and "|Hitem:9004::|h[Fixture Cloak]|h" or nil end
    local asked = {}
    api.C_Item = { RequestLoadItemDataByID = function(id) asked[#asked + 1] = id end }
    local r = QC.rewards(api, 202, 2)
    assert.are.same({ { name = "Fixture Cloak", count = 1, kind = "choice" } }, r)
    assert.are.equal(1, sel)
    loaded = true
    r = QC.rewards(api, 202, 2)
    assert.are.equal(9004, r[1].item_id)
    QC.rewards(api, 202, 2)
    assert.are.equal(2, reads)
    api.GetQuestLogItemLink = nil
    assert.are.same({}, QC.rewards(api, 999, 3))           -- no reward functions: nothing, no error
  end)

  it("splits long answers under the game's message limit", function()
    local items = {}
    for i = 1, 40 do items[#items + 1] = tostring(1000000 + i) .. "d" end
    local msgs = QC.pack("1=5:", items)
    assert.is_true(#msgs >= 2)
    for _, m in ipairs(msgs) do assert.is_true(#m <= 250); assert.truthy(m:find("^1=5:")) end
  end)

  it("shows Share only where someone might still take it (0.5.0)", function()
    local q = { pushable = true, members = { { name = "Fixturea", status = "done" },
                                             { name = "Fixtureb", status = "in_log", seen = true } } }
    assert.is_false(QC.worthSharing(q))   -- everyone has it or has done it
    q.members[2] = { name = "Fixtureb", status = "no_addon" }
    assert.is_true(QC.worthSharing(q))    -- no answer: we can't tell, so Share stays
    q.members[2] = { name = "Fixtureb", status = "not_done" }
    assert.is_true(QC.worthSharing(q))
    q.pushable = false
    assert.is_false(QC.worthSharing(q))   -- the game won't share it
    assert.is_false(QC.worthSharing({ pushable = true, members = {} }))   -- on your own
    local groups = QC.groups({
      { id = 1, zone = "Fixture Vale", share = { "Fixturea" }, pushable = true, members = {} },
      { id = 2, zone = "Fixture Vale", share = { "Fixturea" }, pushable = false, members = {} },
      { id = 3, zone = "Fixture Vale", share = {}, pushable = true, members = {} } })
    assert.are.same({ 1 }, groups[1].shareIds)
    local names = {}
    for _, g in ipairs(QC.groups({ { id = 1, zone = "The Hinterlands", share = {}, members = {} },
      { id = 2, share = {}, members = {} }, { id = 3, zone = "Badlands", share = {}, members = {} },
      { id = 4, zone = "stranglethorn Vale", share = {}, members = {} },
      { id = 5, zone = "Arathi Highlands", share = {}, members = {} } })) do names[#names + 1] = g.zone end
    assert.are.same({ "Arathi Highlands", "Badlands", "stranglethorn Vale", "The Hinterlands", "Other quests" },
      names)
    assert.are.equal(2, groups[1].share)
  end)

  it("shares all one quest per press, after a notice to the party (0.5.0)", function()
    local api = game()
    local pushed = {}
    api.C_QuestLog.IsPushableQuest = function() return true end
    api.C_QuestLog.GetSelectedQuest = function() return 0 end
    api.C_QuestLog.SetSelectedQuest = function(id) api.selected = id end
    api.QuestLogPushQuest = function() pushed[#pushed + 1] = api.selected end
    assert.is_true(QC.startShareAll(api, "Fixture Vale", { 202, 303, 202 }, { [202] = "Fixture Wolves" }))
    assert.are.same({ "ACQUEST", "1!1:202,303", "PARTY" }, api.sent[1])
    assert.are.equal(0, #pushed)          -- the notice shares nothing
    assert.are.equal(202, QC.nextShare())
    local id, ok = QC.shareNext(api)
    assert.are.equal(202, id); assert.is_true(ok)
    assert.are.same({ 202 }, pushed)      -- one press, one quest
    QC.shareNext(api)
    assert.are.same({ 202, 303 }, pushed)
    assert.is_nil(QC.nextShare())
    local none, ok3, why = QC.shareNext(api)
    assert.is_nil(none); assert.is_false(ok3); assert.are.equal("done", why)
    -- A party member's add-on says they took one; strangers and other lists are ignored.
    assert.are.equal("reply", QC.onMessage(api, ON, 10, "ACQUEST", "1+1:202a", "PARTY", "Fixturea"))
    assert.are.equal("accepted", QC.sharing.replies[202].Fixturea)
    assert.are.equal("ignored", QC.onMessage(api, ON, 10, "ACQUEST", "1+2:202a", "PARTY", "Fixturea"))
    assert.are.equal("ignored", QC.onMessage(api, ON, 10, "ACQUEST", "1+1:999a", "PARTY", "Fixturea"))
    assert.are.equal("ignored", QC.onMessage(api, ON, 10, "ACQUEST", "1+1:202a", "PARTY", "Stranger"))
    QC.stopSharing()
    assert.is_nil(QC.sharing)
    api.group = {}
    local ok4, why4 = QC.startShareAll(api, "Fixture Vale", { 202 })
    assert.is_false(ok4); assert.are.equal("alone", why4)
  end)

  it("lists quests a party member is sharing and answers only the one offered (0.5.0)", function()
    local api = game()
    local accepted, declined = 0, 0
    api.AcceptQuest = function() accepted = accepted + 1 end
    api.DeclineQuest = function() declined = declined + 1 end
    assert.are.equal("notice", QC.onMessage(api, ON, 10, "ACQUEST", "1!4:202,303", "PARTY", "Fixturea"))
    assert.are.same({ 202, 303 }, QC.incoming.ids)
    assert.are.equal("notice_more", QC.onMessage(api, ON, 10, "ACQUEST", "1!4:404", "PARTY", "Fixturea"))
    assert.are.same({ 202, 303, 404 }, QC.incoming.ids)
    -- Not offered yet: Accept does nothing.
    local ok, why = QC.answerOffer(api, 202, true)
    assert.is_false(ok); assert.are.equal("not_here", why)
    assert.are.equal(0, accepted)
    -- The game offers it; Accept calls the game's own AcceptQuest once; QUEST_ACCEPTED marks it.
    assert.is_true(QC.offered(api, 202, "Fixture Wolves"))
    assert.are.equal("here", QC.incoming.state[202])
    assert.is_true(QC.answerOffer(api, 202, true))
    assert.are.equal(1, accepted)
    assert.is_true(QC.onAccepted(api, 202))
    assert.are.equal("accepted", QC.incoming.state[202])
    assert.are.same({ "ACQUEST", "1+4:202a", "PARTY" }, api.sent[#api.sent])
    assert.is_false(QC.onAccepted(api, 999))   -- not one of theirs: nothing sent
    -- Declined from our window.
    QC.offered(api, 303)
    assert.is_true(QC.answerOffer(api, 303, false))
    assert.are.equal(1, declined)
    assert.are.equal("declined", QC.incoming.state[303])
    assert.are.same({ "ACQUEST", "1+4:303x", "PARTY" }, api.sent[#api.sent])
    -- Closed without an answer: it can come again.
    QC.offered(api, 404); QC.offerClosed()
    assert.are.equal("closed", QC.incoming.state[404])
    assert.is_true(QC.offered(api, 404))
    assert.is_false(QC.offered(api, 555))
    -- The setting off: no notice is kept.
    QC.reset()
    assert.are.equal("ignored", QC.onMessage(api, { party_share_notice = false }, 10, "ACQUEST", "1!5:202",
      "PARTY", "Fixturea"))
    assert.is_nil(QC.incoming)
    assert.are.equal("ignored", QC.onMessage(api, ON, 10, "ACQUEST", "1!5:abc", "PARTY", "Fixturea"))
    assert.are.equal("ignored", QC.onMessage(api, ON, 10, "ACQUEST", "1!5:202", "WHISPER", "Fixturea"))
  end)

  it("notes a newer add-on version in the party, sent only with asks and answers (0.5.0)", function()
    local api = game()
    QC.myVersion = function() return "0.5.0" end
    assert.is_true(QC.newerThan("0.5.1", "0.5.0"))
    assert.is_true(QC.newerThan("0.10.0", "0.9.9"))
    assert.is_false(QC.newerThan("0.5.0", "0.5.0"))
    assert.is_false(QC.newerThan("0.4.9", "0.5.0"))
    assert.is_false(QC.newerThan("1.0", "0.5.0"))
    assert.are.equal("ignored", QC.onMessage(api, ON, 10, "ACQUEST", "1v0:0.4.9", "PARTY", "Fixturea"))
    assert.are.equal("newer", QC.onMessage(api, ON, 10, "ACQUEST", "1v0:0.5.1", "PARTY", "Fixturea"))
    assert.are.equal("0.5.1", QC.newer)
    assert.are.equal("ignored", QC.onMessage(api, ON, 10, "ACQUEST", "1v0:0.5.1", "PARTY", "Fixtureb"))
    assert.are.equal("ignored", QC.onMessage(api, ON, 10, "ACQUEST", "1v0:junk", "PARTY", "Fixturea"))
    QC.ask(api, 100)
    assert.are.same({ "ACQUEST", "1v0:0.5.0", "PARTY" }, api.sent[#api.sent])
    api.sent = {}
    QC.onMessage(api, ON, 200, "ACQUEST", "1?7:202", "PARTY", "Fixturea")
    assert.are.same({ "ACQUEST", "1=7:202l", "PARTY" }, api.sent[1])
    assert.are.same({ "ACQUEST", "1v0:0.5.0", "PARTY" }, api.sent[2])
  end)

  it("never saves answers or names", function()
    local src = H.read("addon/AdventureChronicler/core/questcheck.lua")
    assert.is_nil(src:find("AdventureChroniclerDB", 1, true))
    assert.is_nil(src:find("AdventureChroniclerCharDB", 1, true))
  end)
end)
