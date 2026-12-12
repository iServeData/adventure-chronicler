-- Adventure Chronicler: event wiring. Each capture module lists the events it needs; this file
-- registers them and passes them on. Nothing here reads chat, other players or the combat log.
local ADDON, ns = ...
local App = ns.App

local modules = { ns.capture.zones, ns.capture.quests, ns.capture.encounters, ns.capture.pvp,
                  ns.capture.loot, ns.capture.screenshot }
local handlers = {}
for _, m in ipairs(modules) do
  for event, fn in pairs(m.events) do
    handlers[event] = handlers[event] or {}
    table.insert(handlers[event], fn)
  end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LOGIN")
frame:RegisterEvent("PLAYER_LOGOUT")
-- Quest check (0.4.0): Party quests answers, and forgetting them when the group changes.
pcall(frame.RegisterEvent, frame, "CHAT_MSG_ADDON")
pcall(frame.RegisterEvent, frame, "GROUP_ROSTER_UPDATE")
pcall(frame.RegisterEvent, frame, "UNIT_QUEST_LOG_CHANGED")   -- 0.4.1: a member's quest log changed (Has it)
pcall(frame.RegisterEvent, frame, "QUEST_DETAIL")     -- 0.5.0: a quest shared from a party member's Share all
pcall(frame.RegisterEvent, frame, "QUEST_FINISHED")
-- Quest tracker (0.6.0): redraw when the log or the watch list changes; finish a swap after a fight.
pcall(frame.RegisterEvent, frame, "QUEST_LOG_UPDATE")
pcall(frame.RegisterEvent, frame, "QUEST_WATCH_UPDATE")
pcall(frame.RegisterEvent, frame, "QUEST_WATCH_LIST_CHANGED")
pcall(frame.RegisterEvent, frame, "PLAYER_REGEN_ENABLED")
-- 0.6.1: tracked recipes in our tracker, and their have/need counts when your bags change.
pcall(frame.RegisterEvent, frame, "TRACKED_RECIPE_UPDATE")
pcall(frame.RegisterEvent, frame, "BAG_UPDATE_DELAYED")
pcall(frame.RegisterEvent, frame, "BAG_UPDATE_COOLDOWN")   -- quest item buttons' cooldowns
pcall(frame.RegisterEvent, frame, "SUPER_TRACKING_CHANGED")   -- 0.6.2: the focused quest moved
-- pcall: an event this client doesn't have (for example ITEM_DATA_LOAD_RESULT on an older client)
-- must not stop the others from registering.
for event in pairs(handlers) do pcall(frame.RegisterEvent, frame, event) end

frame:SetScript("OnEvent", function(_, event, ...)
  if event == "ADDON_LOADED" then
    if ... == ADDON then App.load() end
    return
  elseif event == "PLAYER_LOGIN" then
    ns.questcheck.register(App.api)
    App.recover()
    if ns.ui and ns.ui.tracker then pcall(ns.ui.tracker.apply) end   -- 0.6.0, only when turned on
    return
  elseif event == "PLAYER_LOGOUT" then
    App.onLogout()
    return
  end
  if not App.loaded then return end
  local tracker = ns.ui and ns.ui.tracker
  if event == "PLAYER_REGEN_ENABLED" then
    if tracker then pcall(tracker.afterFight) end
    if not handlers[event] then return end
  end
  if event == "BAG_UPDATE_COOLDOWN" then
    if tracker and tracker.cooldowns then pcall(tracker.cooldowns) end
    if not handlers[event] then return end
  end
  if event == "QUEST_LOG_UPDATE" or event == "QUEST_WATCH_UPDATE" or event == "QUEST_WATCH_LIST_CHANGED"
      or event == "TRACKED_RECIPE_UPDATE" or event == "SUPER_TRACKING_CHANGED"
      or (event == "BAG_UPDATE_DELAYED" and tracker and (tracker.recipeCount or 0) > 0) then
    if tracker then pcall(tracker.refresh) end
    if not handlers[event] then return end
  end
  if (event == "ZONE_CHANGED_NEW_AREA" or event == "QUEST_ACCEPTED") and tracker and tracker.zoneSoon then
    pcall(tracker.zoneSoon, event == "QUEST_ACCEPTED")   -- 0.6.5 Track this zone's quests, when turned on
  end
  if event == "UNIT_QUEST_LOG_CHANGED" then
    if ns.ui and ns.ui.questcheck and ns.ui.questcheck.refresh then pcall(ns.ui.questcheck.refresh) end
    if tracker then pcall(tracker.refresh) end
    return
  end
  if event == "CHAT_MSG_ADDON" or event == "GROUP_ROSTER_UPDATE" then
    local ok, err = pcall(event == "CHAT_MSG_ADDON" and App.onAddonMessage or App.onRoster, ...)
    if not ok then App.noteError(event, err) end
    if event == "CHAT_MSG_ADDON" then return end
  end
  if event == "QUEST_DETAIL" or event == "QUEST_FINISHED" or event == "QUEST_ACCEPTED" then
    local ok, err = pcall(App.onQuestOffer, event, ...)
    if not ok then App.noteError(event, err) end
  end
  local list = handlers[event]
  if not list then return end
  for _, fn in ipairs(list) do
    -- One module failing must never break the others or the player's UI.
    local ok, err = pcall(fn, App.ctx, ...)
    if not ok then App.noteError(event, err) end
  end
  if event ~= "BAG_UPDATE_DELAYED" then App.refresh() end
end)

-- The reward choice is only known when the player clicks "Complete Quest".
hooksecurefunc("GetQuestReward", function(choiceIndex)
  if not App.loaded then return end
  local ok, err = pcall(ns.capture.quests.onGetQuestReward, App.ctx, choiceIndex)
  if not ok then App.noteError("GetQuestReward", err) end
end)

-- Keep last_seen fresh so a crash (no logout event) still leaves an honest gap estimate.
C_Timer.NewTicker(30, function() if App.loaded and ns.Session.active(App.db) then App.db.last_seen = App.now() end end)
