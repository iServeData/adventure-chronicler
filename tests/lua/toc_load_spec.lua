-- MOCKED smoke test: loads every file in the .toc order against stub frames and drives the slash
-- commands end to end. It catches load-order and wiring mistakes; it says nothing about how the
-- real client draws the windows.
local H = require("tests.lua.helper")

local function stubObject()
  local o = {}
  return setmetatable(o, { __index = function(t, k)
    local f = function() return stubObject() end
    if k == "GetText" then f = function() return rawget(t, "_text") or "" end end
    if k == "SetText" then f = function(_, v) t._text = v end end
    if k == "IsShown" then f = function() return t._shown end end
    if k == "Show" then f = function() t._shown = true end end
    if k == "Hide" then f = function() t._shown = false end end
    if k == "SetShown" then f = function(_, v) t._shown = v and true or false end end
    if k == "SetFrameStrata" then f = function(_, v) t._strata = v end end
    if k == "GetFrameStrata" then f = function() return t._strata end end
    rawset(t, k, f)
    return f
  end })
end

local function withGame(fn)
  local saved = {}
  local fake = H.api()
  local events, printed = {}, {}
  local G = {
    CreateFrame = function()
      local f = stubObject()
      f.RegisterEvent = function(_, e) events[e] = true end
      f.SetScript = function(self, name, h) rawset(self, "_" .. name, h) end
      return f
    end,
    UIParent = fake.UIParent, UISpecialFrames = {}, GameTooltip = stubObject(), ChatFontNormal = {},
    DEFAULT_CHAT_FRAME = { AddMessage = function(_, m) printed[#printed + 1] = m end },
    StaticPopupDialogs = {}, StaticPopup_Show = function() end, SlashCmdList = {},
    hooksecurefunc = function() end, C_Timer = { After = function() end, NewTicker = function() end },
    C_CVar = fake.C_CVar, InCombatLockdown = fake.InCombatLockdown, Screenshot = fake.Screenshot,
    GetBuildInfo = function() return "1.60.1", "00000", "", 16001 end, GetLocale = function() return "enUS" end,
    UnitClass = function() return "Hunter", "HUNTER" end, UnitName = function() return "Examplechar" end,
    UnitLevel = function() return 24 end, GetRealmName = function() return "Example Realm" end,
    GetCursorPosition = function() return 100, 300 end,
    time = function() return 1800000000 end, date = os.date, tinsert = table.insert,
    IsShiftKeyDown = function() return false end, ChatEdit_InsertLink = function() return false end,
    GetQuestLink = false,
  }
  local mm = stubObject()
  mm.GetWidth = function() return 140 end
  mm.GetCenter = function() return 100, 200 end
  mm.GetEffectiveScale = function() return 1 end
  G.Minimap = mm
  for k, v in pairs(G) do saved[k] = rawget(_G, k); _G[k] = v end
  local ok, err = pcall(fn, events, printed)
  for k in pairs(G) do _G[k] = saved[k] end
  _G.AdventureChroniclerDB, _G.AdventureChroniclerCharDB = nil, nil
  if not ok then error(err, 0) end
end

describe("addon load (stubbed)", function()
  it("loads every .toc file and runs the commands", function()
    withGame(function(events, printed)
      local ns, frames = {}, {}
      local real = _G.CreateFrame
      _G.CreateFrame = function(...) local f = real(...); frames[#frames + 1] = f; return f end
      for line in io.lines("addon/AdventureChronicler/AdventureChronicler.toc") do
        if line ~= "" and not line:match("^##") then
          local path = "addon/AdventureChronicler/" .. line:gsub("\\", "/")
          assert(loadfile(path))("AdventureChronicler", ns)
        end
      end
      assert.truthy(events.QUEST_TURNED_IN); assert.truthy(events.ADDON_LOADED)
      assert.is_nil(events.COMBAT_LOG_EVENT_UNFILTERED); assert.is_nil(events.CHAT_MSG_SAY)
      local onEvent = rawget(frames[1], "_OnEvent")
      onEvent(frames[1], "ADDON_LOADED", "AdventureChronicler")
      onEvent(frames[1], "PLAYER_LOGIN")
      local slash = _G.SlashCmdList.ADVENTURECHRONICLER
      slash("")  -- opens the recorder window with no session
      slash("start Synthetic test")
      slash("")  -- closes it
      slash("")  -- and opens it again while recording
      slash("help")
      slash("note A short synthetic note")
      slash("mark")
      slash("pause"); slash("resume")
      -- The indicator's small buttons can be hidden and shown again.
      slash("set buttons off")
      assert.is_false(_G.AdventureChroniclerDB.settings.indicator_buttons)
      slash("set buttons on")
      assert.is_true(_G.AdventureChroniclerDB.settings.indicator_buttons)
      -- 0.3.3 window flow. The Adventure Recorder is open (slash("") above), so the mini recorder steps aside.
      local settings0 = _G.AdventureChroniclerDB.settings
      assert.is_nil(settings0.show_indicator); assert.is_nil(settings0.indicator_minimized) -- retired
      local function mshown() local f = ns.ui.indicator.frames(); return f ~= nil and f:IsShown() == true end
      assert.is_true(ns.ui.recorder.isShown()); assert.is_false(mshown())
      -- Closing the Adventure Recorder while recording shows the mini recorder.
      ns.ui.recorder.close(); ns.ui.indicator.closed = false; ns.App.refresh() -- (the stub has no OnHide)
      assert.is_true(mshown())
      local _, btns = ns.ui.indicator.frames()
      -- 0.5.0: Quests and Settings on a second row.
      assert.truthy(btns.quests); assert.truthy(btns.settings)
      assert.equal(2, ns.ui.indicator.rows())
      -- Its x hides it; the compass brings it back; the compass again opens the Adventure Recorder.
      rawget(btns.close, "_OnClick")(btns.close)
      assert.is_false(mshown())
      ns.App.compass(); assert.is_true(mshown()); assert.is_false(ns.ui.recorder.isShown())
      ns.App.compass(); assert.is_true(ns.ui.recorder.isShown()); assert.is_false(mshown())
      ns.App.compass(); assert.is_false(ns.ui.recorder.isShown()) -- closes it again
      ns.ui.indicator.closed = false; ns.App.refresh(); assert.is_true(mshown())
      -- With the minimap button off, closing it says once in chat how to get back.
      slash("set minimap off")
      local before = #printed
      rawget(btns.close, "_OnClick")(btns.close); ns.ui.indicator.reopen()
      rawget(btns.close, "_OnClick")(btns.close)
      local told = 0
      for i = before + 1, #printed do
        if printed[i]:find("Still recording, /ac to open.", 1, true) then told = told + 1 end
      end
      assert.equal(1, told)
      slash("set minimap on"); ns.ui.indicator.reopen()
      -- The old setting answers with what to do now.
      before = #printed
      slash("set indicator hide")
      assert.truthy(printed[before + 1]:find("gone since 0.3.3", 1, true))
      assert.is_nil(settings0.show_indicator)
      -- The minimap button: shown with a dot while recording, draggable, and can be turned off.
      local mb, dot = ns.ui.minimap.frame()
      assert.is_true(mb:IsShown()); assert.is_true(dot:IsShown())
      rawget(mb, "_OnDragStart")(mb)
      rawget(mb, "_OnUpdate")(mb)  -- cursor is straight above the centre
      assert.equal(90, settings0.minimap_angle)
      rawget(mb, "_OnDragStop")(mb)
      slash("set minimap off")
      assert.is_false(settings0.minimap_button); assert.is_false(mb:IsShown())
      slash("set minimap on")
      assert.is_true(mb:IsShown())
      slash("stop")
      assert.is_false(dot:IsShown())
      local db = _G.AdventureChroniclerCharDB
      local s = db.sessions[db.order[1]]
      assert.equal("stopped", s.state); assert.equal(2, #s.notes)
      assert.is_false(_G.AdventureChroniclerDB.settings.include_identity)
      assert.is_false(_G.AdventureChroniclerDB.settings.record_personal_loot)
      assert.is_false(_G.AdventureChroniclerDB.settings.prompt_on_instance)
      -- The quest tracker (0.6.0): off by default; turning it on hides the game's and draws ours.
      assert.is_false(_G.AdventureChroniclerDB.settings.tracker_enabled)
      local gameTracker = stubObject(); gameTracker._shown = true
      -- 0.6.7: hidden by moving it into a hidden frame, and put back where it was afterwards.
      local home = {}
      gameTracker._parent = home
      gameTracker.GetParent = function(self) return self._parent end
      gameTracker.SetParent = function(self, p) self._parent = p end
      _G.QuestWatchFrame = gameTracker
      _G.AdventureChroniclerDB.settings.tracker_enabled = true
      _G.AdventureChroniclerDB.settings.tracker_background = true
      -- 0.6.1: a tracked recipe draws under the quests.
      _G.C_TradeSkillUI = {
        GetRecipesTracked = function(recraft) return recraft and {} or { 3275 } end,
        GetRecipeSchematic = function() return { name = "Fixture Bandage", reagentSlotSchematics = {
          { reagentType = 1, quantityRequired = 2, reagents = { { itemID = 2589 } } } } } end,
      }
      -- 0.6.10: ours redraws when the game moves its tracker (after a reload it settles late).
      local hookedOn, hookedName, onMove
      local keptHook = _G.hooksecurefunc
      _G.hooksecurefunc = function(o, name, fn)
        if o == gameTracker then hookedOn, hookedName, onMove = o, name, fn end
      end
      local tops = { 300 }
      gameTracker.GetTop = function() return tops[1] end
      ns.ui.tracker.apply(); ns.ui.tracker.draw()
      _G.hooksecurefunc = keptHook
      assert.equal(gameTracker, hookedOn); assert.equal("SetPoint", hookedName)
      local redraws = 0
      local keptRefresh = ns.ui.tracker.refresh
      ns.ui.tracker.refresh = function() redraws = redraws + 1 end
      onMove(); onMove()                      -- same place twice: one redraw
      tops[1] = 520; onMove()                 -- moved: another
      assert.equal(2, redraws)
      ns.ui.tracker.refresh = keptRefresh
      assert.is_false(gameTracker._shown)
      assert.is_true(ns.ui.tracker.tuckedAway())
      assert.equal(1, ns.ui.tracker.recipeCount)
      -- 0.6.2: the right-click menu opens with the choices and does the one picked.
      local picked
      ns.ui.tracker.menu(stubObject(), "Fixture Quest", { { "focus", "Focus" }, { "abandon", "Abandon..." } },
        function(what) picked = what end)
      assert.equal(2, #ns.ui.tracker.menuShown.choices)
      ns.ui.tracker.menuShown.pick("abandon")
      assert.equal("abandon", picked)
      _G.C_TradeSkillUI = nil
      _G.AdventureChroniclerDB.settings.tracker_enabled = false
      ns.ui.tracker.apply()
      assert.is_true(gameTracker._shown)
      assert.equal(home, gameTracker._parent)
      _G.QuestWatchFrame = nil
      -- A stopped session can be renamed from the review window.
      slash("review")
      ns.ui.review.startRename()
      ns.App.rename("Renamed after stopping", s.id)
      assert.equal("Renamed after stopping", s.title)
      slash("export")
      assert.truthy(s.exported_at)
      assert.truthy(#printed > 0)
      -- 0.6.10: Select and Merge in the review window make a new recording; the originals stay.
      slash("start"); slash("stop")
      local nBefore = #ns.App.db.order
      local extra = ns.App.db.order[nBefore]
      local RV = ns.ui.review
      RV.picking = true
      for _, id in ipairs(ns.App.db.order) do RV.picked[id] = true end
      RV.refresh(); RV.askMerge()
      local merged = assert(ns.App.merge(RV.pickedIds()))
      assert.equal(nBefore + 1, #ns.App.db.order)
      assert.is_false(RV.picking); assert.equal(merged.id, RV.selected)
      ns.Session.deleteSession(ns.App.db, merged.id); ns.Session.deleteSession(ns.App.db, extra)
      -- The QuestersBoard address: https only, saved in settings, cleared on request.
      local settings = _G.AdventureChroniclerDB.settings
      assert.equal("", settings.questersboard_url)
      assert.equal("https://example.com/import", ns.App.link())  -- the shipped default
      slash("link http://example.com/import")
      assert.equal("", settings.questersboard_url)
      slash("link https://example.org/board/import")
      assert.equal("https://example.org/board/import", settings.questersboard_url)
      assert.equal("https://example.org/board/import", ns.App.link())
      slash("export")  -- the window opens with the address set
      for _, k in ipairs({ "markdown", "text", "json", "code" }) do ns.ui.export.setKind(k) end
      -- 0.3.4: the import code shows "Paste the code at:" with the address, instead of a button.
      assert.equal("https://example.org/board/import", ns.ui.export.pasteAddress())
      slash("link clear")
      assert.equal("", settings.questersboard_url)
      assert.equal("https://example.com/import", ns.App.link())
      ns.ui.export.setKind("code")
      assert.equal("https://example.com/import", ns.ui.export.pasteAddress())

      -- A community build's values (core/community.lua) come after your own and before the default.
      ns.COMMUNITY.import_url = "https://example.net/wow/import"
      ns.COMMUNITY.invite = "https://example.net/invite"
      ns.COMMUNITY.name = "Example Community"
      assert.equal("https://example.net/wow/import", ns.App.link())
      assert.equal("https://example.net/invite", ns.App.invite())
      slash("community http://example.com/x")  -- refused: not https
      assert.equal("", settings.community_invite)
      slash("community https://example.com/own-invite")
      assert.equal("https://example.com/own-invite", ns.App.invite())
      slash("community clear")
      assert.equal("https://example.net/invite", ns.App.invite())

      -- The settings window opens on each tab; the tick boxes change the same settings as /ac set.
      slash("settings")
      assert.is_true(ns.ui.settings.isShown())
      -- 0.3.7: Settings sits on the same layer as the other windows, so it opens in front of Review.
      assert.equal("DIALOG", ns.ui.settings.frame():GetFrameStrata())
      for _, tab in ipairs(ns.ui.settings.TABS) do ns.ui.settings.open(tab) end
      ns.ui.settings.open("Options")
      local rowsShown = ns.ui.settings.rows()
      assert.truthy(#rowsShown >= 1)
      local parts = ns.ui.settings.parts()
      parts.search:SetText("quest")
      rawget(parts.search, "_OnTextChanged")(parts.search)
      assert.equal("quest", ns.ui.settings.search)
      local lootRow
      for _, r in ipairs(rowsShown) do if r.key == "loot_skip_quest" then lootRow = r end end
      assert.truthy(lootRow)
      lootRow.check.GetChecked = function() return true end
      rawget(lootRow.check, "_OnClick")(lootRow.check)
      assert.is_true(settings.loot_skip_quest)
      slash("set lootquest off"); assert.is_false(settings.loot_skip_quest)
      slash("set lootquality uncommon"); assert.equal(2, settings.loot_min_quality)
      slash("set lootquality all"); assert.equal(0, settings.loot_min_quality)
      -- 0.6.1: Quest tracker settings scroll and have lists, colour swatches and Reset.
      parts.search:SetText("")
      rawget(parts.search, "_OnTextChanged")(parts.search)
      ns.ui.settings.category = "Quest tracker"; ns.ui.settings.open("Options")
      local seen = {}
      for _, r in ipairs(ns.ui.settings.rows()) do if r:IsShown() then seen[r.key] = r end end
      assert.truthy(seen.tracker_colour1); assert.truthy(seen.tracker_pos); assert.truthy(seen.tracker_height)
      rawget(seen.tracker_colour1.swatches[2], "_OnClick")(seen.tracker_colour1.swatches[2])
      assert.equal("green", settings.tracker_colour2)
      settings.tracker_pos = { x = -10, y = -20 }
      rawget(seen.tracker_pos.press, "_OnClick")(seen.tracker_pos.press)
      assert.is_false(settings.tracker_pos)
      ns.ui.settings.category = "Loot"

      -- 0.6.11: /ac perf uses the game's own counters; CPU only while script profiling is on.
      local saved = { _G.UpdateAddOnMemoryUsage, _G.GetAddOnMemoryUsage, _G.GetAddOnCPUUsage, _G.C_CVar }
      local profiling = "0"
      _G.UpdateAddOnMemoryUsage = function() end
      _G.GetAddOnMemoryUsage = function(name) return name == "AdventureChronicler" and 1234.5 or 0 end
      _G.GetAddOnCPUUsage = function() return 42 end
      _G.C_CVar = { GetCVar = function(name) if name == "scriptProfile" then return profiling end end }
      local from = #printed
      slash("perf")
      local said = table.concat(printed, "\n", from + 1)
      assert.truthy(said:find("Memory: 1,234 KB.", 1, true))
      assert.truthy(said:find("script profiling", 1, true))
      assert.is_nil(said:find("CPU: 42", 1, true))
      profiling = "1"
      from = #printed
      slash("perf")
      said = table.concat(printed, "\n", from + 1)
      assert.truthy(said:find("CPU: 42 ms since loading", 1, true))
      assert.truthy(said:find("Recordings kept:", 1, true))
      _G.UpdateAddOnMemoryUsage, _G.GetAddOnMemoryUsage, _G.GetAddOnCPUUsage, _G.C_CVar =
        saved[1], saved[2], saved[3], saved[4]

      -- Report a problem: version and settings, no names, and where to paste it.
      ns.App.noteError("LOOT_READY", "Interface/AddOns/AdventureChronicler/capture/loot.lua:1: |cffff0000boom|r")
      slash("report")
      ns.ui.report.setWhat("The mini recorder didn't show")
      local report = ns.ui.report.text()
      assert.truthy(report:find("Adventure Chronicler 0.6.11", 1, true))
      assert.truthy(report:find("loot.lua:1: boom", 1, true))
      assert.truthy(report:find("What happened: The mini recorder didn't show", 1, true))
      assert.is_nil(report:find("Examplechar", 1, true)); assert.is_nil(report:find("Example Realm", 1, true))
      assert.is_nil(report:find("AC1.", 1, true))
      assert.equal("https://example.net/invite", ns.ui.report.place())

      -- Quest check (0.4.0): in chat, and the window, without a group.
      local printedBefore = #printed
      slash("quest 101")
      assert.truthy(printed[printedBefore + 1]:find("(101)", 1, true))
      slash("quests")
      assert.truthy(ns.ui.questcheck.results())
      -- 0.4.2: a quest in the log shows its reward items, with hover popups on the title and each item.
      _G.C_QuestLog = { GetNumQuestLogEntries = function() return 1 end,
        GetInfo = function() return { questID = 202, title = "Fixture Wolves", level = 10, questLogIndex = 1 } end,
        GetQuestObjectives = function() return {} end, IsQuestFlaggedCompleted = function() return false end,
        GetSelectedQuest = function() return 0 end, SetSelectedQuest = function() end }
      _G.GetNumQuestLogChoices = function() return 1 end
      _G.GetQuestLogChoiceInfo = function() return "Fixture Mantle", 0, 1 end
      _G.GetQuestLogItemLink = function() return "|Hitem:9001::|h[Fixture Mantle]|h" end
      ns.questcheck.rewardCache = {}
      ns.ui.questcheck.refresh()
      local shown = ns.ui.questcheck.shown()
      assert.equal(1, #shown)
      assert.truthy(shown[1].title:find("Fixture Wolves", 1, true)); assert.is_true(shown[1].hover)
      -- 0.4.5: the rewards moved into the quest popup, laid out like the map's quest details.
      local QP = ns.ui.questpopup
      _G.C_QuestLog.GetQuestObjectives = function()
        return { { text = "Fixture Wolf slain: 3/8", finished = false, numFulfilled = 3, numRequired = 8 } }
      end
      _G.GetQuestLogQuestText = function() return "Fixture description text.", "Slay 8 Fixture Wolves." end
      _G.GetQuestLogRewardXP = function() return 4050 end
      _G.GetQuestLogRewardMoney = function() return 12050 end
      ns.questcheck.detailCache = {}
      local q = { id = 202, title = "Fixture Wolves", index = 1 }
      local lines = QP.show(shown[1].head, q)
      local all = table.concat(lines, "\n")
      for _, want in ipairs({ "Fixture Wolves", "Slay 8 Fixture Wolves.", "- Fixture Wolf slain: 3/8", "Description",
                              "Fixture description text.", "Rewards", "You will receive:", "[Fixture Mantle]",
                              "1g 20s 50c", "Experience: 4,050" }) do
        assert.truthy(all:find(want, 1, true), want)
      end
      assert.is_true(QP.isShown()); assert.is_false(QP.isPinned())
      settings.popup_hold_seconds = 1
      QP.tick(0.5); assert.is_false(QP.isPinned())    -- resting on it, not long enough yet
      QP.tick(0.6); assert.is_true(QP.isPinned())     -- kept after the hold time
      QP.close(); assert.is_false(QP.isShown())
      QP.click(shown[1].head, q); assert.is_true(QP.isPinned())   -- a click keeps it
      QP.click(shown[1].head, q); assert.is_false(QP.isShown())   -- and a second click closes it
      settings.popup_hold_seconds = 0
      QP.show(shown[1].head, q); QP.tick(5); assert.is_false(QP.isPinned())   -- 0: only a click keeps it
      QP.close()
      settings.popup_hold_seconds = 1
      -- 0.4.8: the review panel's quest rows use the same popup. A quest in the log reads the game's
      -- details; one that isn't shows what was recorded, and never reads the log's selected quest.
      assert.equal(1, ns.questcheck.logIndex(_G, 202)); assert.is_nil(ns.questcheck.logIndex(_G, 303))
      local Pd = ns.ui.details
      assert.equal(1, Pd.popupQuest({ quest_id = 202, title = "Fixture Wolves" }).index)
      local gone = Pd.popupQuest({ quest_id = 303, title = "Fixture Gone", level = 12 })
      assert.is_nil(gone.index); assert.is_true(gone.data.recorded); assert.equal("Fixture Gone", gone.data.title)
      local goneLines = table.concat(QP.show(shown[1].head, gone), "\n")
      assert.truthy(goneLines:find("Fixture Gone", 1, true)); assert.truthy(goneLines:find("Level 12", 1, true))
      assert.falsy(goneLines:find("Fixture description text.", 1, true))
      QP.close()
      -- A kept popup can be dragged; one that isn't kept stays put.
      local moved = 0
      QP.show(shown[1].head, q)
      local pf = QP.frame()
      pf.StartMoving = function() moved = moved + 1 end
      pf._OnDragStart(pf); assert.equal(0, moved)
      QP.click(shown[1].head, q); assert.is_true(QP.isPinned())
      pf._OnDragStart(pf); assert.equal(1, moved)
      QP.close()
      -- The parchment follows Quest Text Contrast: the game's helper where it has one, else the setting.
      assert.is_true(QP.look({ C_CVar = { GetCVar = function() return "4" end } }).light)
      assert.is_false(QP.look({ C_CVar = { GetCVar = function() return "1" end } }).light)
      local helped = QP.look({ QuestTextContrast = { UseLightText = function() return false end,
        GetDefaultBackgroundAtlas = function() return "Fixture-Parchment" end } })
      assert.equal("Fixture-Parchment", helped.atlas); assert.is_false(helped.light)
      -- 0.4.6: item cards sit on a dark plate on every preset, so the quality colours read.
      for _, light in ipairs({ false, true }) do
        local plate = QP.plate({ light = light })
        assert.is_true(plate[1] + plate[2] + plate[3] < 0.6); assert.is_true(plate[4] >= 0.85)
      end
      -- 0.4.6: every parchment area follows the same setting: Default keeps today's ink, Brown to Grey
      -- deepen it, Black turns it pale with a gold title.
      local Wd = ns.ui.widgets
      assert.equal("default", Wd.paperInkSet({ mode = 0, light = false }))
      assert.equal("tinted", Wd.paperInkSet({ mode = 1, light = false }))
      assert.equal("tinted", Wd.paperInkSet({ mode = 3, light = false }))
      assert.equal("black", Wd.paperInkSet({ mode = 4, light = true }))
      assert.same(Wd.INK, Wd.paperInk("text", { mode = 0 }))
      assert.is_true(Wd.paperInk("title", { mode = 4, light = true })[1] > 0.9)
      assert.is_true(#Wd.papers > 0 and #Wd.inks > 0)
      -- 0.4.7: with the game's parchment art, its ink too, so the windows match the quest log.
      local gameLook = { mode = 0, light = false, atlas = "Fixture-Parchment", text = { 0.1, 0.2, 0.3 },
                         title = { 0.4, 0.5, 0.6 } }
      assert.same({ 0.1, 0.2, 0.3 }, Wd.paperInk("text", gameLook))
      assert.same({ 0.4, 0.5, 0.6 }, Wd.paperInk("title", gameLook))
      assert.equal(4, Wd.repaintPaper and (function()
        _G.C_CVar = { GetCVar = function() return "4" end }
        local l = Wd.repaintPaper(); _G.C_CVar = nil; return l.mode end)())
      _G.GetQuestLogQuestText, _G.GetQuestLogRewardXP, _G.GetQuestLogRewardMoney = nil, nil, nil
      _G.C_QuestLog, _G.GetNumQuestLogChoices, _G.GetQuestLogChoiceInfo, _G.GetQuestLogItemLink = nil, nil, nil, nil
      -- 0.4.4: quests under their quest log zone heading, with counts; Share only in a group, for a quest
      -- the game says can be shared.
      local pushed = 0
      _G.C_QuestLog = { GetNumQuestLogEntries = function() return 2 end,
        GetInfo = function(i)
          if i == 1 then return { isHeader = true, title = "Fixture Vale" } end
          return { questID = 202, title = "Fixture Wolves", level = 10, questLogIndex = 2 }
        end,
        GetQuestObjectives = function() return {} end, IsQuestFlaggedCompleted = function() return false end,
        GetSelectedQuest = function() return 0 end, SetSelectedQuest = function() end,
        IsPushableQuest = function() return true end }
      _G.QuestLogPushQuest = function() pushed = pushed + 1 end
      ns.questcheck.rewardCache = {}
      ns.ui.questcheck.refresh()
      assert.same({ "- Fixture Vale  |cffa898801 quest|r" }, ns.ui.questcheck.zones())
      assert.same({ false }, ns.ui.questcheck.shareShown())   -- not in a group
      _G.IsInGroup = function() return true end
      ns.ui.questcheck.refresh()
      assert.same({ false }, ns.ui.questcheck.shareShown())   -- 0.5.0: in a group of one, no one to share with
      local oldName, oldNum = _G.UnitName, _G.GetNumGroupMembers
      _G.GetNumGroupMembers = function() return 1 end
      _G.UnitName = function(u) return u == "party1" and "Fixture Ally" or "Fixture Me" end
      ns.ui.questcheck.refresh()
      assert.same({ true }, ns.ui.questcheck.shareShown())   -- no answer yet: they might want it
      assert.is_true((ns.questcheck.share(ns.App.ctx.api, 202)))
      assert.equal(1, pushed)
      -- 0.5.0: once everyone who answered has it or has done it, Share goes away.
      ns.questcheck.answers = { ["Fixture Ally"] = { [202] = "done" } }
      ns.ui.questcheck.refresh()
      assert.same({ false }, ns.ui.questcheck.shareShown())
      ns.questcheck.answers = { ["Fixture Ally"] = { [202] = "not_done" } }
      ns.ui.questcheck.refresh()
      assert.same({ true }, ns.ui.questcheck.shareShown())
      assert.same({ false }, ns.ui.questcheck.shareAllShown())   -- Share all needs two or more
      -- 0.6.5: Track all shows while a zone quest is untracked, Untrack all while one is tracked.
      local watched = {}
      _G.C_QuestLog.GetQuestWatchType = function(id) return watched[id] and 0 or nil end
      _G.C_QuestLog.AddQuestWatch = function(id) watched[id] = true end
      _G.C_QuestLog.RemoveQuestWatch = function(id) watched[id] = nil end
      ns.ui.questcheck.refresh()
      assert.same({ { track = true, untrack = false } }, ns.ui.questcheck.trackAllShown())
      ns.ui.questcheck.setZone({ { id = 202, index = 2 } }, true)
      assert.is_true(watched[202])
      assert.same({ { track = false, untrack = true } }, ns.ui.questcheck.trackAllShown())
      -- 0.6.8: one tracked quest to share: Share tracked shows; Share all needs quests in two zones.
      assert.same({ true, false }, { ns.ui.questcheck.shareTopShown() })
      -- 0.6.6: icons in place of buttons, bright Track when tracked, and the turn-in mark when finished.
      assert.same({ { track = true, pin = true, share = true, finished = false } }, ns.ui.questcheck.rowIcons())
      _G.C_QuestLog.IsComplete = function() return true end
      ns.ui.questcheck.refresh()
      assert.is_true(ns.ui.questcheck.rowIcons()[1].finished)
      _G.C_QuestLog.IsComplete = nil
      -- 0.6.5: Track this zone's quests with pins in our tracker; 0.6.9: a quest under another zone's
      -- heading is untracked even when the game's on-map answer says yes.
      _G.C_QuestLog.IsOnMap = function() return true, true end
      local realZoneText = _G.GetRealZoneText
      _G.GetRealZoneText = function() return "Fixture Hills" end
      ns.App.settings.tracker_enabled = true; ns.App.settings.tracker_zone = true
      ns.ui.tracker.apply(); ns.ui.tracker.draw()
      ns.ui.tracker.zoneNow(false)
      assert.is_nil(watched[202])
      ns.App.pins[202] = true
      ns.ui.tracker.zoneNow(false)
      assert.is_true(watched[202])
      -- 0.6.8: changing another tracker setting doesn't run Track this zone's quests again.
      local ranZone = 0
      local realSoon = ns.ui.tracker.zoneSoon
      ns.ui.tracker.zoneSoon = function() ranZone = ranZone + 1 end
      ns.App.settings.tracker_items = not ns.App.settings.tracker_items
      ns.ui.tracker.apply()
      assert.equal(0, ranZone)
      ns.App.settings.tracker_items = not ns.App.settings.tracker_items
      ns.App.settings.tracker_zone = false; ns.ui.tracker.apply()
      ns.App.settings.tracker_zone = true; ns.ui.tracker.apply()
      assert.equal(1, ranZone)   -- turning it back on does
      ns.ui.tracker.zoneSoon = realSoon
      -- 0.6.8: an answer from the add-on puts Share N in the heading for the tracked quest.
      ns.ui.tracker.draw()
      assert.is_true(ns.ui.tracker.shareHeadShown == true)
      ns.App.settings.tracker_enabled = false; ns.App.settings.tracker_zone = false
      ns.ui.tracker.apply()
      ns.App.pins[202] = nil
      _G.C_QuestLog.GetQuestWatchType, _G.C_QuestLog.AddQuestWatch, _G.C_QuestLog.RemoveQuestWatch = nil, nil, nil
      _G.C_QuestLog.IsOnMap = nil
      _G.GetRealZoneText = realZoneText
      -- 0.5.0: a party member's Share all notice, the Shared quests window and the game's offer.
      ns.App.settings.party_share_notice = true
      assert.equal("notice", ns.App.onAddonMessage("ACQUEST", "1!3:202,909", "PARTY", "Fixture Ally"))
      assert.is_true(ns.ui.sharedquests.noticeShown())
      assert.truthy(ns.ui.sharedquests.noticeText():find("sharing 2 quests", 1, true))
      ns.ui.sharedquests.open()
      local sq = ns.ui.sharedquests.shown()
      assert.equal(2, #sq)
      assert.is_false(sq[1].accept)
      assert.truthy(sq[1].state:find("Waiting for Fixture Ally", 1, true))
      local took = 0
      _G.GetQuestID, _G.GetTitleText = function() return 909 end, function() return "Fixture Letters" end
      _G.AcceptQuest = function() took = took + 1 end
      ns.App.onQuestOffer("QUEST_DETAIL")
      sq = ns.ui.sharedquests.shown()
      assert.truthy(sq[2].title:find("Fixture Letters", 1, true))
      assert.is_true(sq[2].accept); assert.is_false(sq[1].accept)
      assert.is_true(ns.ui.sharedquests.answer(909, true))
      assert.equal(1, took)
      ns.App.onQuestOffer("QUEST_ACCEPTED", 3, 909)
      assert.truthy(ns.ui.sharedquests.shown()[2].state:find("Accepted", 1, true))
      _G.GetQuestID, _G.GetTitleText, _G.AcceptQuest = nil, nil, nil
      ns.questcheck.clearIncoming()
      -- 0.5.0: one chat line per login when a party member has a newer version.
      local beforeNewer = #printed
      assert.equal("newer", ns.App.onAddonMessage("ACQUEST", "1v0:99.0.0", "PARTY", "Fixture Ally"))
      assert.is_false(ns.App.tellNewer("99.0.1"))
      local newer = 0
      for i = beforeNewer + 1, #printed do
        if printed[i]:find("A newer Adventure Chronicler (99.0.0) is out", 1, true) then newer = newer + 1 end
      end
      assert.equal(1, newer)
      ns.questcheck.newer, ns.App.toldNewer = nil, nil
      ns.questcheck.answers = {}
      _G.UnitName, _G.GetNumGroupMembers = oldName, oldNum
      _G.IsInGroup = nil
      -- 0.4.9: Collapse all / Expand all shows with two or more zones and folds or opens them together.
      assert.is_false((ns.ui.questcheck.allButton()))   -- one zone: no button
      local entries = { { isHeader = true, title = "Fixture Vale" },
        { questID = 202, title = "Fixture Wolves", level = 10, questLogIndex = 2 },
        { isHeader = true, title = "Fixture Ridge" },
        { questID = 203, title = "Fixture Stones", level = 11, questLogIndex = 4 } }
      _G.C_QuestLog.GetNumQuestLogEntries = function() return #entries end
      _G.C_QuestLog.GetInfo = function(i) return entries[i] end
      ns.questcheck.rewardCache = {}
      ns.ui.questcheck.collapsed = {}
      ns.ui.questcheck.refresh()
      local allShown, label = ns.ui.questcheck.allButton()
      assert.is_true(allShown); assert.equal("Collapse all", label)
      assert.equal(2, #ns.ui.questcheck.shown())
      ns.ui.questcheck.toggleAll()
      assert.equal("Expand all", select(2, ns.ui.questcheck.allButton()))
      assert.equal(0, #ns.ui.questcheck.shown())
      assert.same({ "+ Fixture Ridge  |cffa898801 quest|r", "+ Fixture Vale  |cffa898801 quest|r" },   -- A to Z (0.5.0)
        ns.ui.questcheck.zones())
      ns.ui.questcheck.collapsed["Fixture Vale"] = nil   -- one opened by hand: back to Collapse all
      ns.ui.questcheck.refresh()
      assert.equal("Collapse all", select(2, ns.ui.questcheck.allButton()))
      ns.ui.questcheck.toggleAll()
      assert.equal("Expand all", select(2, ns.ui.questcheck.allButton()))
      ns.ui.questcheck.toggleAll()
      assert.equal(2, #ns.ui.questcheck.shown())
      ns.ui.questcheck.collapsed = {}
      _G.C_QuestLog, _G.QuestLogPushQuest = nil, nil
      -- The themed answer prompt (0.4.4) in place of the game's plain popup.
      local went = 0
      ns.ui.partyprompt.show("Fixturea Fixturevale", 3, function() went = went + 1 end)
      assert.truthy(ns.ui.partyprompt.text():find("Fixturea Fixturevale", 1, true))
      assert.truthy(ns.ui.partyprompt.text():find("3 quests", 1, true))
      ns.ui.partyprompt.choose(true)
      assert.equal(1, went); assert.is_false(settings.party_quest_ask_first)
      assert.is_nil(ns.ui.partyprompt.pending())
      settings.party_quest_ask_first = true
      -- The Recorder's links (0.4.1): Quests between Review and Settings, with and without a session.
      assert.same({ "review", "sep1", "quests", "sep2", "settings" }, ns.ui.recorder.linkRow(false))
      assert.same({ "pause", "sep1", "mark", "sep2", "review", "sep3", "quests", "sep4", "settings" },
        ns.ui.recorder.linkRow(true))
      -- 0.4.5: when the five links are wider than the window, the session actions go on their own row.
      local R = ns.ui.recorder
      local w10 = function() return 10 end
      assert.equal(1, #R.linkLines(true, w10, 270))
      local wide = R.linkLines(true, function() return 40 end, 270)
      assert.same({ { "pause", "sep1", "mark" }, { "review", "sep2", "quests", "sep3", "settings" } }, wide)
      assert.equal(1, #R.linkLines(false, function() return 40 end, 270))
      -- 0.4.5: a recent line cut short shows its whole text on hover; one that fits shows nothing.
      local W = ns.ui.widgets
      local function fs(textW, roomW, cut)
        local o = { _shown = true, IsShown = function(t) return t._shown end,
                    GetText = function() return "Fixture text" end,
                    GetStringWidth = function() return textW end, GetWidth = function() return roomW end }
        if cut ~= nil then o.IsTruncated = function() return cut end end
        return o
      end
      assert.is_true(W.cutShort(fs(300, 200))); assert.is_false(W.cutShort(fs(150, 200)))
      assert.is_true(W.cutShort(fs(10, 200, true))); assert.is_false(W.cutShort(fs(300, 200, false)))
      local long = fs(300, 200)
      local tipText
      _G.GameTooltip.SetText = function(_, t) tipText = t end
      local hit = W.fullTextOnHover(_G.UIParent, long)
      rawget(hit, "_OnEnter")(hit)
      assert.equal("Fixture text", tipText)
      tipText = nil
      local short = fs(100, 200)
      local hit2 = W.fullTextOnHover(_G.UIParent, short)
      rawget(hit2, "_OnEnter")(hit2)
      assert.is_nil(tipText)
      slash("set popuphold 2"); assert.equal(2, settings.popup_hold_seconds)
      slash("set popuphold 0"); assert.equal(0, settings.popup_hold_seconds)
      slash("set popuphold 7"); assert.equal(0, settings.popup_hold_seconds)   -- not a choice: unchanged
      settings.popup_hold_seconds = 1
      assert.equal("Only when I click", ns.options.holdChoiceLabel(0))
      assert.equal("After 1 second", ns.options.holdChoiceLabel(1))
      assert.equal("After 1.5 seconds", ns.options.holdChoiceLabel(1.5))
      assert.equal(1, ns.options.holdSeconds("junk"))
      slash("set partyanswers off"); assert.is_false(settings.party_quest_answers)
      slash("set partyanswers on"); assert.is_true(settings.party_quest_answers)

      -- What's new opens on the newest version, and from Help.
      slash("whatsnew")
      assert.is_true(ns.ui.whatsnew.isShown())
      assert.equal("0.6.11", ns.ui.whatsnew.current().version)

      -- The review window's Filter only hides rows.
      slash("review")
      local obsBefore = #s.observations
      ns.ui.review.filter.types.Notes = true
      ns.ui.review.refresh()
      assert.equal(obsBefore, #s.observations)
      ns.reviewfilter.clear(ns.ui.review.filter)

      -- 0.3.5: the status line has the export size; a row's details panel opens and closes; nothing changes.
      ns.ui.review.refresh()
      local bytes = ns.ui.review.exportSize(s)
      assert.truthy(bytes and bytes > 0)
      assert.truthy(ns.ui.review.statusText(s, bytes):find("export ", 1, true))
      local firstObs = { t = 1800000000, obs = { type = "loot.seen", certainty = "seen", t = 1800000000,
        data = { items = { { item_id = 101, name = "Example Rags", count = 2 } } } } }
      ns.ui.details.toggle(_G.UIParent, firstObs)
      assert.is_true(ns.ui.details.isShown())
      local shownText = table.concat(ns.ui.details.texts(), "\n")
      assert.truthy(shownText:find("Example Rags x2", 1, true))
      ns.ui.details.showEntry(_G.UIParent, firstObs)
      ns.ui.details.toggle(_G.UIParent, firstObs)
      assert.is_false(ns.ui.details.isShown())
      assert.equal(obsBefore, #s.observations)

      -- 0.3.6: Shift-click puts an item or quest in chat: the game's link, else the name as plain text.
      local inserted = {}
      _G.ChatEdit_InsertLink = function(t) inserted[#inserted + 1] = t; return true end
      _G.GetQuestLink = nil
      local P = ns.ui.details
      assert.is_true(P.link({ quest = { quest_id = 42, title = "Example Errand", level = 12 } }))
      assert.equal("[Example Errand]", inserted[#inserted])
      _G.GetQuestLink = function(id) return "|cffffff00|Hquest:" .. id .. ":12|h[Example Errand]|h|r" end
      P.link({ quest = { quest_id = 42, title = "Example Errand" } })
      assert.equal("|cffffff00|Hquest:42:12|h[Example Errand]|h|r", inserted[#inserted])
      local n0 = #inserted
      P.link({ item = { item_id = 101, name = "Example Rags" } }) -- not loaded: asks the game, tries again
      assert.equal(n0, #inserted)
      P.link({ item = { item_id = 101, name = "Example Rags" } }, true)
      assert.equal("[Example Rags]", inserted[#inserted])
      _G.C_Item = { GetItemInfo = function() return "Example Rags", "|cff9d9d9d|Hitem:101::|h[Example Rags]|h|r" end }
      P.link({ item = { item_id = 101, name = "Example Rags" } })
      assert.equal("|cff9d9d9d|Hitem:101::|h[Example Rags]|h|r", inserted[#inserted])
      _G.C_Item = nil
      -- The quest log list in the details panel: each quest row hovers and links.
      local snap = { t = 1800000000, obs = { type = "quest.snapshot", certainty = "seen", t = 1800000000,
        data = { listed = 1, kept = 1, quests = { { quest_id = 42, title = "Example Errand", level = 12 } } } } }
      P.open(_G.UIParent, snap)
      assert.truthy(table.concat(P.texts(), "\n"):find("Example Errand (12)", 1, true))
      P.hide()

      -- 0.3.6: every main window says Adventure Chronicler at the top; the taller ones name the window under it.
      local win = ns.ui.widgets.window("AdventureChroniclerTest", ns.ui.widgets.BRAND, 300, 200,
        { header = 48, compass = true, subtitle = "Recorder" })
      assert.equal("Adventure Chronicler", win.title:GetText())
      assert.equal("Recorder", win.subtitle:GetText())
      assert.is_nil(rawget(ns.ui.widgets.window("AdventureChroniclerTest2", "x", 100, 100), "subtitle"))

      -- 0.3.6: continue a stopped session. It asks first; the stopped time becomes a pause; same session.
      assert.equal("stopped", s.state)
      local asked
      _G.StaticPopup_Show = function(which, a, _, data) asked = { which, a, data } end
      slash("continue")
      assert.equal("ADVENTURECHRONICLER_CONTINUE", asked[1]); assert.equal(s.id, asked[3].id)
      assert.equal("stopped", s.state) -- nothing happens until the player says yes
      local nSeg, nNotes, stoppedAt = #s.segments, #s.notes, s.ended_at
      ns.App.continue(s.id, true)
      assert.equal("recording", s.state); assert.equal(s.id, db.active_id); assert.is_nil(s.ended_at)
      local pause = s.segments[nSeg + 1]
      assert.same({ "paused", "player", stoppedAt }, { pause.kind, pause.reason, pause.start })
      assert.equal("recording", s.segments[nSeg + 2].kind)
      assert.equal(nNotes + 1, #s.notes)
      assert.truthy(s.notes[#s.notes].text:find("^Continued after stopping %(stopped "))
      assert.equal("Already imported it? Paste it at the same address to update that story's log.",
        ns.ui.export.secondLine(s, false))
      assert.truthy(ns.ui.export.secondLine({}, false):find("/ac link", 1, true))
      slash("stop")
      -- Another session recording: the stopped one can't continue until that one stops.
      slash("start Second synthetic run")
      local before2 = #printed
      ns.App.continue(s.id, true)
      assert.equal("stopped", s.state)
      assert.truthy(printed[before2 + 1]:find("Stop the current session first.", 1, true))
      slash("stop")
      _G.StaticPopup_Show = function() end

      ns.App.DEFAULT_LINK = ""
      ns.COMMUNITY.import_url = ""
      assert.is_nil(ns.App.link())
      ns.ui.export.setKind("code")  -- no address at all: the field is empty, nothing breaks
      assert.equal("", ns.ui.export.pasteAddress())
    end)
  end)
end)
