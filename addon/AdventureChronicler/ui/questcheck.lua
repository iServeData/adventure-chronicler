-- Adventure Chronicler: the Quest check window (0.4.0). Top: "Have I done it?" for your own character.
-- Below: Party quests, the quests in your log with each group member's answer after you press
-- Ask my party. The logic is in core/questcheck.lua; this file only draws it.
local _, ns = ...
ns = ns or {}
ns.ui = ns.ui or {}

local U = {}
ns.ui.questcheck = U

local f, input, results, askButton, askNote, scroll, body, empty, summary, allButton, bar
local shareTracked, shareEvery
local rows, heads = {}, {}
U.collapsed = {}   -- zone -> true while folded (0.4.4); kept for the session
local COLOUR = { done = "8fd18f", in_log = "e0c070", not_done = "f0e6cf", no_addon = "a89880" }

local function W() return ns.ui.widgets end
local function App() return ns.App end
local function QC() return ns.questcheck end

-- Ask my party (also from the quest tracker's heading, 0.6.1). Says in chat why when it can't.
function U.ask()
  local ok, why = QC().ask(App().ctx.api, App().now())
  if not ok then
    App().print(({ alone = "You're not in a group.", empty = "Your quest log is empty.",
                   wait = "Asked a moment ago; the answers are coming in.",
                   unsupported = "This game client can't send add-on messages.",
                   throttle = "Too many add-on messages just now; try again in a few seconds.",
                   lockdown = "The game isn't letting add-ons send messages right now (in an instance or a fight).",
                   not_in_group = "You're not in a group.",
                   general_error = "The game didn't send the ask. Trial and veteran accounts can't send "
                     .. "add-on messages." })[why] or ("Couldn't ask (" .. tostring(why) .. ")."))
  end
  if ns.ui.tracker and ns.ui.tracker.refresh then ns.ui.tracker.refresh() end
  return ok
end

local function runSelf()
  local api = App().ctx.api
  local hits, why, n = QC().selfCheck(api, App().db, input:GetText())
  if why == "empty" then results:SetText("|cffa89880Type a quest number, or part of its name.|r")
  elseif why == "not_found" then
    results:SetText("No quest you've seen matches that. Names come from your quest log and your recorded "
      .. "sessions; a quest number always works.")
  elseif why == "too_many" then results:SetText(n .. " quests match. Type more of the name.")
  else
    local lines = {}
    for _, h in ipairs(hits) do lines[#lines + 1] = QC().selfLine(h) end
    results:SetText(table.concat(lines, "\n"))
  end
end
U.runSelf = runSelf

local function P() return ns.ui.details end

local function QP() return ns.ui.questpopup end

-- The quest title (0.4.5): hovering shows the quest popup, laid out like the map's quest details with
-- the rewards inside it; a click keeps it open; shift-click links the quest in chat.
local function questHover(btn, q)
  btn:SetScript("OnEnter", function(self) QP().hover(self, q) end)
  btn:SetScript("OnLeave", nil)   -- the popup closes itself once the pointer is off both
  btn:SetScript("OnClick", function(self)
    if P() and P().shiftDown() then P().link({ quest = { quest_id = q.id, title = q.title } }) return end
    QP().click(self, q)
  end)
end

local ICON = 18
local function iconButton(parent, tex, lines, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(ICON, ICON)
  b:SetNormalTexture(W().media(tex))
  b:SetHighlightTexture(W().media("button_glow"), "ADD")
  b:SetScript("OnClick", onClick)
  b:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    for k, l in ipairs(lines) do
      if k == 1 then GameTooltip:SetText(l, 1, 0.82, 0, 1, true) else GameTooltip:AddLine(l, 0.94, 0.9, 0.81, true) end
    end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

local function TR() return ns.tracker end

local function row(i)
  if rows[i] then return rows[i] end
  local r = CreateFrame("Frame", nil, body)
  r:SetPoint("RIGHT", body, "RIGHT", 0, 0)
  r.head = CreateFrame("Button", nil, r)
  r.head:SetPoint("TOPLEFT", 0, -2); r.head:SetHeight(16)
  r.title = W().text(r.head, "body", 13, W().GOLD)
  r.title:SetPoint("LEFT", 0, 0)
  r.title:SetJustifyH("LEFT"); r.title:SetWordWrap(false)
  r.who = W().text(r, "body", 12, W().CREAM)
  r.who:SetJustifyH("LEFT")
  -- Share (0.4.4): the quest log's own Share, from here. The game offers it to each member to accept.
  -- 0.6.6: icons in place of buttons, the same as the tracker's, from the right: Focus, Pin, Map, Share,
  -- then Track. Bright is on, faint is off; a column stays empty where a quest can't use it.
  r.shareBtn = iconButton(r, "icon_share", { "Share with your party" }, function()
    local ok, why = QC().share(App().ctx.api, r.questId)
    if ok then App().print("Shared " .. (r.questTitle or "the quest") .. " with your party.")
    else App().print(why == "alone" and "Join a party to share." or "This quest can't be shared.") end
  end)
  -- Track (0.6.0): puts the quest on the game's watch list or takes it off; both trackers show it.
  r.trackBtn = iconButton(r, "icon_track", { "Track", "Bright when the quest is tracked. Click to track or untrack." },
    function() U.track(r) end)
  r.mapBtn = iconButton(r, "icon_map", { "Show on the map" }, function()
    if not TR().openMap(App().ctx.api, r.questId) then
      App().print("The map can't open to this quest on this client.")
    end
  end)
  r.pinBtn = iconButton(r, "icon_pin", { "Pin", "Pinned quests stay tracked when you change zone with Track this "
    .. "zone's quests on. Click again to unpin." }, function()
    TR().togglePin(App().pins, r.questId)
    U.refresh()
    if ns.ui.tracker then ns.ui.tracker.refresh() end
  end)
  r.focusBtn = iconButton(r, "icon_focus", { "Focus", "The game's arrow and map pin follow the focused quest. "
    .. "Click again to stop." }, function()
    TR().focus(App().ctx.api, r.questId)
    U.refresh()
    if ns.ui.tracker then ns.ui.tracker.refresh() end
  end)
  -- The game's gold turn-in mark before a finished quest's title, as in the tracker (0.6.6).
  r.mark = W().text(r.head, "body", 14, { 1, 0.82, 0 })
  r.mark:SetPoint("LEFT", 0, 0); r.mark:SetText("?"); r.mark:Hide()
  rows[i] = r
  return r
end

local function esc(s) return (tostring(s or ""):gsub("|", "||")) end

local function paintTrack(r)
  local on = TR().isWatched(App().ctx.api, r.questId, r.questIndex) == true
  r.tracked = on
  r.trackBtn:SetAlpha(on and 1 or 0.35)
end

function U.setZone(quests, want)
  local api = App().ctx.api
  local changed, limited = TR().setAll(api, quests, want)
  if limited then
    App().print("The game tracks up to " .. (TR().limit(api) or "a set number of") .. " quests. Tracked "
      .. changed .. " here.")
  end
  U.refresh()
  if ns.ui.tracker then ns.ui.tracker.refresh() end
end

function U.track(r)
  local api = App().ctx.api
  local now, why = TR().toggle(api, r.questId, r.questIndex)
  if now == nil then
    local lim = TR().limit(api)
    App().print(why == "limit" and ("The game tracks up to " .. lim .. " quests. Untrack one first.")
      or why == "unsupported" and "This game client doesn't let add-ons change the tracked quests."
      or "The game didn't change it" .. (lim and (" (it tracks up to " .. lim .. " quests).") or "."))
  end
  paintTrack(r)
  if ns.ui.tracker then ns.ui.tracker.refresh() end
end

-- A zone heading (0.4.4), like the quest log's: click to fold or unfold its quests.
local function head(i)
  if heads[i] then return heads[i] end
  local h = CreateFrame("Button", nil, body)
  h:SetHeight(20)
  h.text = W().text(h, "body", 13, W().GOLD)
  h.text:SetPoint("LEFT", 0, 0); h.text:SetJustifyH("LEFT"); h.text:SetWordWrap(false)
  h.rule = h:CreateTexture(nil, "ARTWORK")
  h.rule:SetColorTexture(W().GOLD[1], W().GOLD[2], W().GOLD[3], 0.35)
  h.rule:SetHeight(1)
  h.rule:SetPoint("BOTTOMLEFT", 0, 0); h.rule:SetPoint("BOTTOMRIGHT", 0, 0)
  h:SetScript("OnClick", function(self)
    U.collapsed[self.zone] = not U.collapsed[self.zone] or nil
    U.refresh()
  end)
  -- Share all (0.5.0): the zone's quests someone who answered hasn't done, one per press of Share next.
  h.shareAll = W().button(h, "Share all", 104, function() U.startShareAll(h.zone, h.shareIds, h.titles) end,
    "dark", 18)
  h.shareAll:SetPoint("RIGHT", h, "RIGHT", 0, 1)
  -- Track all / Untrack all (0.6.5): the zone's quests on the game's watch list or off it, in one press.
  h.trackAll = W().button(h, "Track all", 104, function(self) U.setZone(h.quests, self.want ~= false) end, "dark", 18)
  h.untrackAll = W().button(h, "Untrack all", 104, function() U.setZone(h.quests, false) end, "dark", 18)
  heads[i] = h
  return h
end

local function plural(n, one, many) return n .. " " .. (n == 1 and one or many) end

-- One line per member who answered: how many of your quests they've done, have or haven't done.
local function countsText(list, members)
  local lines = {}
  for _, c in ipairs(QC().counts(list, members)) do
    if QC().answers[c.name] or c.in_log > 0 then
      lines[#lines + 1] = string.format("|cfff0e6cf%s:|r  |cff8fd18f%d done|r   |cffe0c070%d has it|r   "
        .. "|cfff0e6cf%d not done|r", esc(c.name), c.done, c.in_log, c.not_done)
    end
  end
  return table.concat(lines, "\n")
end

-- Share all (0.5.0): tells your party's add-ons which quests are coming, then shows the sharing bar.
function U.startShareAll(zone, ids, titles)
  local ok, why = QC().startShareAll(App().ctx.api, zone, ids, titles)
  if not ok then
    App().print(why == "alone" and "Join a party to share." or why == "empty" and "Nothing here to share."
      or "The game didn't send the notice; try again in a few seconds.")
  else
    local n = #QC().sharing.ids
    App().print((zone == "tracked quests" and ("Sharing " .. n .. " tracked quests")
      or ("Sharing " .. n .. " quests from " .. tostring(zone))) .. ". Press Share next for each one.")
  end
  U.refresh()
  if ns.ui.tracker and ns.ui.tracker.refresh then ns.ui.tracker.refresh() end
  return ok
end

function U.shareNext()
  local id, ok, why = QC().shareNext(App().ctx.api)
  local sh = QC().sharing
  local title = sh and sh.titles[id] or ("Quest " .. tostring(id))
  if id and ok then App().print("Shared " .. title .. " with your party.")
  elseif id then App().print(title .. (why == "alone" and ": join a party to share." or " can't be shared now."))
  end
  U.refresh()
  if ns.ui.tracker and ns.ui.tracker.refresh then ns.ui.tracker.refresh() end
end

-- The sharing bar (0.5.0), at the top of the list while Share all is going: where you are, who took
-- what (from their add-on), Share next and Stop.
local function buildBar()
  bar = CreateFrame("Frame", nil, body)
  bar:SetHeight(48)
  bar.bg = bar:CreateTexture(nil, "BACKGROUND")
  bar.bg:SetAllPoints()
  bar.bg:SetColorTexture(W().GOLD[1], W().GOLD[2], W().GOLD[3], 0.10)
  bar.text = W().text(bar, "body", 12, W().CREAM)
  bar.text:SetPoint("TOPLEFT", 8, -6); bar.text:SetPoint("RIGHT", bar, "RIGHT", -190, 0)
  bar.text:SetJustifyH("LEFT")
  bar.stop = W().button(bar, "Stop", 60, function()
    QC().stopSharing(); U.refresh()
    if ns.ui.tracker and ns.ui.tracker.refresh then ns.ui.tracker.refresh() end
  end, "dark", 22)
  bar.stop:SetPoint("TOPRIGHT", -6, -6)
  bar.next = W().button(bar, "Share next", 110, function() U.shareNext() end, "gold", 22)
  bar.next:SetPoint("RIGHT", bar.stop, "LEFT", -6, 0)
end

local function barText(sh)
  local nxt = QC().nextShare()
  local line = string.format("|cffd6ab5cSharing %s|r  %d of %d shared", esc(sh.zone), sh.at, #sh.ids)
  if nxt then line = line .. "\n|cffa89880Next: " .. esc(sh.titles[nxt] or ("Quest " .. nxt)) .. "|r"
  else line = line .. "\n|cff8fd18fAll shared.|r" end
  local took = {}
  for _, id in ipairs(sh.ids) do
    for who, st in pairs(sh.replies[id] or {}) do
      if st == "accepted" then took[#took + 1] = esc(QC().short(who)) end
    end
  end
  if #took > 0 then line = line .. "  |cff8fd18f" .. #took .. " accepted|r" end
  return line
end

local function refresh()
  if not f or not f:IsShown() then return end
  local api = App().ctx.api
  local list, members = QC().rows(api)
  local channel = QC().channel(api)
  local canTrack, canMap, canFocus = TR().canTrack(api), TR().canMap(api), TR().canFocus(api)
  local focused = canFocus and TR().focused(api) or nil
  local mine = {}   -- your own log, for the turn-in mark on finished quests
  if ns.capture and ns.capture.quests and ns.capture.quests.readLog then
    local ok, log = pcall(ns.capture.quests.readLog, api)
    if ok and type(log) == "table" then mine = log end
  end
  for _, r in ipairs(rows) do r:Hide() end
  for _, h in ipairs(heads) do h:Hide() end
  local y = 0
  local sh = QC().sharing
  if sh and not bar then buildBar() end
  if bar then bar:SetShown(sh ~= nil) end
  if sh then
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", 0, 0); bar:SetPoint("RIGHT", body, "RIGHT", 0, 0)
    bar.text:SetText(barText(sh))
    bar.next:SetEnabled(QC().nextShare() ~= nil and channel ~= nil)
    bar.stop:SetText(QC().nextShare() and "Stop" or "Done")
    y = 56
  end
  local counts = countsText(list, members)
  summary:SetShown(counts ~= "")
  if counts ~= "" then
    summary:ClearAllPoints()
    summary:SetPoint("TOPLEFT", 0, -y); summary:SetPoint("RIGHT", body, "RIGHT", 0, 0)
    summary:SetText(counts)
    y = y + (tonumber(summary:GetStringHeight()) or 16) + 10
  end
  local n = 0
  local groups = QC().groups(list)
  -- Collapse all / Expand all (0.4.9): above the list once there are two or more zones. It reads
  -- Expand all only when every zone is folded.
  local allFolded = #groups > 0
  for _, g in ipairs(groups) do if not U.collapsed[g.zone] then allFolded = false end end
  U.allFolded = allFolded
  if #groups > 1 then allButton:Show() else allButton:Hide() end
  allButton:SetText(allFolded and "Expand all" or "Collapse all")
  -- Share tracked / Share all (0.6.8): the quests someone who answered hasn't done, tracked ones or every
  -- zone's, zones A to Z. Share all shows when they're in more than one zone (one zone has its own button).
  U.everyIds, U.trackedIds, U.everyTitles = {}, {}, {}
  local zonesWith = 0
  for _, g in ipairs(groups) do
    if #g.shareIds > 0 then zonesWith = zonesWith + 1 end
    local want = {}
    for _, id in ipairs(g.shareIds) do want[id] = true end
    for _, q in ipairs(g.rows) do
      U.everyTitles[q.id] = q.title
      if want[q.id] then
        U.everyIds[#U.everyIds + 1] = q.id
        if canTrack and TR().isWatched(api, q.id, q.index) then U.trackedIds[#U.trackedIds + 1] = q.id end
      end
    end
  end
  U.canShareEvery = channel ~= nil and sh == nil and #U.everyIds > 1 and zonesWith > 1
  U.canShareTracked = channel ~= nil and sh == nil and #U.trackedIds > 0
  local anchor = #groups > 1 and allButton or nil
  for _, pair in ipairs({ { shareEvery, U.canShareEvery, "Share all " .. #U.everyIds },
                          { shareTracked, U.canShareTracked, "Share tracked " .. #U.trackedIds } }) do
    local b, on, text = pair[1], pair[2], pair[3]
    b:SetShown(on)
    if on then
      b:SetText(text)
      b:ClearAllPoints()
      if anchor then b:SetPoint("RIGHT", anchor, "LEFT", -6, 0)
      else b:SetPoint("TOPRIGHT", f, "TOPRIGHT", -34, -238) end
      anchor = b
    end
  end
  local topRow = #groups > 1 or U.canShareEvery or U.canShareTracked
  local listTop = topRow and -266 or -238
  if U.listTop ~= listTop then
    U.listTop = listTop
    scroll:SetPoint("TOPLEFT", 20, listTop)
  end
  for gi, g in ipairs(groups) do
    local h = head(gi)
    h.zone = g.zone
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", 0, -y); h:SetPoint("RIGHT", body, "RIGHT", 0, 0)
    local more = g.share > 0 and ("  |cff8fd18f" .. g.share .. " to share|r") or ""
    h.text:SetText((U.collapsed[g.zone] and "+ " or "- ") .. esc(g.zone) .. "  |cffa89880"
      .. plural(#g.rows, "quest", "quests") .. "|r" .. more)
    h.shareIds, h.titles = g.shareIds, {}
    for _, q in ipairs(g.rows) do h.titles[q.id] = q.title end
    -- Share all shows with two or more to share, while not already sharing.
    h.canShareAll = channel ~= nil and #g.shareIds > 1 and sh == nil
    h.shareAll:SetShown(h.canShareAll)
    if h.canShareAll then h.shareAll:SetText("Share all " .. #g.shareIds) end
    -- Track all / Untrack all (0.6.8): Track all while any of the zone's quests is untracked, Untrack all
    -- while any is tracked, so a partly tracked zone shows both. From the right: Share all, Track all,
    -- Untrack all; the zone text stops before the buttons.
    h.quests = {}
    for _, q in ipairs(g.rows) do if q.index then h.quests[#h.quests + 1] = { id = q.id, index = q.index } end end
    h.canTrackAll = canTrack and TR().wouldChange(api, h.quests, true) > 0
    h.canUntrackAll = canTrack and TR().wouldChange(api, h.quests, false) > 0
    local left = h.canShareAll and h.shareAll or nil
    for _, pair in ipairs({ { h.trackAll, h.canTrackAll }, { h.untrackAll, h.canUntrackAll } }) do
      local b, on = pair[1], pair[2]
      b:SetShown(on)
      if on then
        b:ClearAllPoints()
        if left then b:SetPoint("RIGHT", left, "LEFT", -6, 0) else b:SetPoint("RIGHT", h, "RIGHT", 0, 1) end
        left = b
      end
    end
    h.trackAll:SetText("Track all"); h.trackAll.want = true
    h.text:ClearAllPoints(); h.text:SetPoint("LEFT", 0, 0)
    if left then h.text:SetPoint("RIGHT", left, "LEFT", -8, 0) else h.text:SetPoint("RIGHT", h, "RIGHT", 0, 0) end
    h:Show()
    y = y + 26
    if not U.collapsed[g.zone] then
      for _, q in ipairs(g.rows) do
        n = n + 1
        local r = row(n)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 10, -y); r:SetPoint("RIGHT", body, "RIGHT", 0, 0)
        r.questId, r.questTitle = q.id, q.title
        local done = mine[q.id] ~= nil and mine[q.id].complete == true
        -- 0.6.7: the turn-in mark goes on the line under the title, so titles stay lined up.
        r.mark:Hide(); r.finished = done
        r.title:ClearAllPoints(); r.title:SetPoint("LEFT", 0, 0)
        r.title:SetWidth(0)   -- a reused row: back to its natural width before measuring
        r.title:SetText(esc(q.title) .. "  |cffa89880" .. q.id .. "|r")
        r.head:SetWidth(math.max(60, (tonumber(r.title:GetStringWidth()) or 200) + 4))
        questHover(r.head, q)
        -- Share (0.5.0) only where it can help: in a group, shareable, and someone might still take it.
        r.canShare = channel ~= nil and QC().worthSharing(q)
        r.questIndex = q.index
        local x = 0
        local function slot(btn, on, shown)
          btn:SetShown(on and shown)
          if on then btn:ClearAllPoints(); btn:SetPoint("TOPRIGHT", r, "TOPRIGHT", -x, 0); x = x + ICON + 6 end
        end
        slot(r.focusBtn, canFocus, true)
        if canFocus then r.focusBtn:SetAlpha(focused == q.id and 1 or 0.35) end
        slot(r.pinBtn, canTrack, true)
        if canTrack then r.pinBtn:SetAlpha(TR().isPinned(App().pins, q.id) and 1 or 0.35) end
        slot(r.mapBtn, canMap, true)
        slot(r.shareBtn, channel ~= nil, r.canShare)
        slot(r.trackBtn, canTrack, true)
        if canTrack then paintTrack(r) end
        -- A long title stops before the icons and ends in "...".
        local room = (tonumber(body:GetWidth()) or 0) - 10 - x - 8
        local want = tonumber(r.title:GetStringWidth()) or 200
        if room > 60 and want > room then
          r.title:SetWidth(room); r.head:SetWidth(room)
        end
        local top = 21
        local bits = {}
        for _, m in ipairs(q.members) do
          bits[#bits + 1] = "|cff" .. COLOUR[m.status] .. esc(m.name) .. ": " .. QC().LABEL[m.status] .. "|r"
        end
        local line = #bits > 0 and table.concat(bits, "   ") or "|cffa89880No one else in your group.|r"
        if done then line = "|cffffd100?|r |cff40c040Ready to turn in|r   " .. line end
        if #q.share > 0 and q.pushable == true then
          line = line .. "\n|cff8fd18fCould share with " .. table.concat(q.share, ", ") .. "|r"
        elseif channel and q.pushable == false then
          line = line .. "\n|cffa89880The game doesn't let this one be shared.|r"
        end
        r.who:ClearAllPoints()
        r.who:SetPoint("TOPLEFT", 0, -top); r.who:SetPoint("RIGHT", r, "RIGHT", 0, 0)
        r.who:SetText(line)
        local hgt = top + math.max(16, tonumber(r.who:GetStringHeight()) or 16) + 10
        r:SetHeight(hgt)
        r:Show()
        y = y + hgt
      end
    end
  end
  empty:SetShown(#list == 0)
  scroll.setContentHeight(y)
  askButton:SetEnabled(channel ~= nil and #list > 0)
  if not channel then askNote:SetText("Join a party to ask.")
  elseif not QC().asked then
    askNote:SetText(#members .. " in your group. Has it shows by itself for members near you; for Done and Not "
      .. "done, press Ask my party (they need Adventure Chronicler).")
  else
    local answered = 0
    for _ in pairs(QC().answers) do answered = answered + 1 end
    askNote:SetText(string.format("%d of %d answered. Only members with Adventure Chronicler can answer.", answered,
      #members))
  end
end
U.refresh = refresh

local function build()
  f = W().window("AdventureChroniclerQuestCheck", W().BRAND, 560, 560,
    { compass = true, header = 40, titleSize = 17, subtitle = "Quest check" })
  -- Resizable from the corner grip (0.4.1): the party list grows with the window.
  f:SetResizable(true)
  if f.SetResizeBounds then f:SetResizeBounds(480, 480, 1100, 1000) end
  local h1 = W().text(f, "body", 13, W().GOLD)
  h1:SetPoint("TOPLEFT", 20, -54)
  h1:SetText("Have I done it?  |cffa89880a quest number, or part of its name|r")
  local box
  box, input = W().input(f, 28)
  box:SetPoint("TOPLEFT", 18, -74); box:SetPoint("RIGHT", f, "RIGHT", -110, 0)
  input:SetMaxLetters(60)
  input:SetScript("OnEnterPressed", function(self) self:ClearFocus(); runSelf() end)
  local go = W().button(f, "Check", 80, runSelf, "gold", 28)
  go:SetPoint("LEFT", box, "RIGHT", 10, 0)
  results = W().text(f, "body", 12, W().CREAM)
  results:SetPoint("TOPLEFT", 20, -110); results:SetPoint("RIGHT", -20, 0)
  results:SetJustifyH("LEFT")
  results:SetText("|cffa89880Checks your own character with the game's completed-quest list.|r")
  W().divider(f, -168, 16)

  local h2 = W().text(f, "body", 13, W().GOLD)
  h2:SetPoint("TOPLEFT", 20, -182)
  h2:SetText("Party quests  |cffa89880who has done the quests in your log|r")
  askButton = W().button(f, "Ask my party", 120, function()
    U.ask()
    refresh()
  end, "gold", 26)
  askButton:SetPoint("TOPRIGHT", -18, -178)
  askNote = W().text(f, "body", 11, W().MUTED)
  askNote:SetPoint("TOPLEFT", 20, -208); askNote:SetPoint("RIGHT", -20, 0)
  askNote:SetJustifyH("LEFT")
  allButton = W().button(f, "Collapse all", 110, function() U.toggleAll() end, "dark", 22)
  allButton:SetPoint("TOPRIGHT", -34, -238)
  allButton:Hide()
  -- 0.6.8: Share tracked and Share all beside Collapse all, through the same sharing bar.
  shareEvery = W().button(f, "Share all", 104, function()
    U.startShareAll("every zone", U.everyIds or {}, U.everyTitles or {})
  end, "dark", 22)
  shareTracked = W().button(f, "Share tracked", 124, function()
    U.startShareAll("tracked quests", U.trackedIds or {}, U.everyTitles or {})
  end, "dark", 22)
  shareEvery:Hide(); shareTracked:Hide()
  scroll, body = W().scroll(f, 490, 196)
  summary = W().text(body, "body", 12, W().CREAM)
  summary:SetJustifyH("LEFT")
  empty = W().text(f, "body", 12, W().MUTED)
  empty:SetPoint("TOPLEFT", 20, -244)
  empty:SetText("Your quest log is empty.")
  local note = W().text(f, "body", 11, W().MUTED)
  note:SetPoint("BOTTOMLEFT", 20, 48); note:SetPoint("RIGHT", -20, 0)
  note:SetJustifyH("LEFT")
  note:SetText("Not done doesn't mean they can take it: level, class and earlier quests still apply. "
    .. "Answers aren't saved. Share offers a quest to your party only when you press it; Share all, one per "
    .. "press of Share next.")
  -- The list fills the space between the party heading and this note, so the note never covers it.
  scroll:ClearAllPoints()
  scroll:SetPoint("TOPLEFT", 20, -238)
  scroll:SetPoint("RIGHT", f, "RIGHT", -34, 0)
  scroll:SetPoint("BOTTOM", note, "TOP", 0, 12)
  scroll:SetScript("OnSizeChanged", function(self, w)
    body:SetWidth(tonumber(w) or 490)
    refresh()   -- quest log and rewards are read once and kept, so this is only layout
  end)
  local grip = CreateFrame("Button", nil, f)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -3, 3)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  -- The window opens centred; sizing a centred window from its corner grows it both ways at once,
  -- which looks like a jump. Pin its top-left where it is first, so only the corner moves.
  grip:SetScript("OnMouseDown", function()
    local left, top = f:GetLeft(), f:GetTop()
    if left and top then
      f:ClearAllPoints()
      f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top)
    end
    f:StartSizing("BOTTOMRIGHT")
  end)
  grip:SetScript("OnMouseUp", function() f:StopMovingOrSizing() end)
  local close = W().button(f, "Close", 80, function() f:Hide() end)
  close:SetPoint("BOTTOMRIGHT", -18, 14)
  f:HookScript("OnShow", refresh)
  f:HookScript("OnHide", function() if QP() then QP().close() end end)
end

function U.open(query)
  if not f then build() end
  f:Show()
  f:Raise()
  if query and query ~= "" then input:SetText(query); runSelf() end
  refresh()
end

-- Fold every zone, or open them all again when every one is already folded.
function U.toggleAll()
  local list = QC().rows(App().ctx.api)
  local groups = QC().groups(list)
  local fold = not U.allFolded
  for _, g in ipairs(groups) do U.collapsed[g.zone] = fold or nil end
  refresh()
end

-- For the load test: whether Collapse all / Expand all shows, and what it says.
function U.shareTopShown() return U.canShareTracked == true, U.canShareEvery == true end
function U.allButton() return allButton and allButton:IsShown() ~= false, allButton and allButton.label:GetText() end

function U.results() return results and results:GetText() end

-- For the load test: the zone headings shown, and whether each shown row has its Share button.
function U.zones()
  local out = {}
  for _, h in ipairs(heads) do
    if h:IsShown() ~= false and h.text:GetText() then out[#out + 1] = h.text:GetText() end
  end
  return out
end
function U.shareAllShown()
  local out = {}
  for _, h in ipairs(heads) do if h:IsShown() ~= false and h.text:GetText() then out[#out + 1] = h.canShareAll end end
  return out
end
function U.rowIcons()
  local out = {}
  for _, r in ipairs(rows) do
    if r:IsShown() ~= false and r.title:GetText() then
      out[#out + 1] = { track = r.trackBtn:IsShown() ~= false and r.tracked == true, pin = r.pinBtn:IsShown() ~= false,
                        share = r.shareBtn:IsShown() ~= false, finished = r.finished == true }
    end
  end
  return out
end
function U.trackAllShown()
  local out = {}
  for _, h in ipairs(heads) do
    if h:IsShown() ~= false and h.text:GetText() then
      out[#out + 1] = { track = h.canTrackAll, untrack = h.canUntrackAll }
    end
  end
  return out
end
function U.barText() return bar and bar:IsShown() ~= false and bar.text:GetText() or nil end
function U.shareShown()
  local out = {}
  for _, r in ipairs(rows) do if r:IsShown() ~= false and r.title:GetText() then out[#out + 1] = r.canShare end end
  return out
end

-- For the load test: each shown row's title and whether it opens the quest popup.
function U.shown()
  local out = {}
  for _, r in ipairs(rows) do
    if r:IsShown() ~= false and r.title:GetText() then
      out[#out + 1] = { title = r.title:GetText(), hover = r.head:GetScript("OnEnter") ~= nil, head = r.head }
    end
  end
  return out
end

return U
