-- Adventure Chronicler: the Quest check window (0.4.0). Top: "Have I done it?" for your own character.
-- Below: Party quests, the quests in your log with each group member's answer after you press
-- Ask my party. The logic is in core/questcheck.lua; this file only draws it.
local _, ns = ...
ns = ns or {}
ns.ui = ns.ui or {}

local U = {}
ns.ui.questcheck = U

local f, input, results, askButton, askNote, scroll, body, empty, summary
local rows, heads = {}, {}
U.collapsed = {}   -- zone -> true while folded (0.4.4); kept for the session
local COLOUR = { done = "8fd18f", in_log = "e0c070", not_done = "f0e6cf", no_addon = "a89880" }

local function W() return ns.ui.widgets end
local function App() return ns.App end
local function QC() return ns.questcheck end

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

-- Hover popups like the review window's details panel (0.4.2): the quest title shows the game's quest
-- tooltip, each reward item the game's item tooltip; shift-click links either in chat.
local function hover(btn, show, target)
  btn:SetScript("OnEnter", function(self) show(self) end)
  btn:SetScript("OnLeave", function() if P() then P().hideTooltip() end end)
  btn:SetScript("OnClick", function() if P() and P().shiftDown() then P().link(target) end end)
end

local itemsOf = {}   -- row -> its item buttons
local function itemButton(r, j)
  itemsOf[r] = itemsOf[r] or {}
  if itemsOf[r][j] then return itemsOf[r][j] end
  local b = CreateFrame("Button", nil, r)
  b.text = W().text(b, "body", 12, W().CREAM)
  b.text:SetPoint("LEFT", 0, 0)
  b.text:SetJustifyH("LEFT"); b.text:SetWordWrap(false)
  itemsOf[r][j] = b
  return b
end

local function row(i)
  if rows[i] then return rows[i] end
  local r = CreateFrame("Frame", nil, body)
  r:SetPoint("RIGHT", body, "RIGHT", 0, 0)
  r.head = CreateFrame("Button", nil, r)
  r.head:SetPoint("TOPLEFT", 0, -2); r.head:SetHeight(16)
  r.title = W().text(r.head, "body", 13, W().GOLD)
  r.title:SetPoint("LEFT", 0, 0)
  r.title:SetJustifyH("LEFT"); r.title:SetWordWrap(false)
  r.rewardLabel = W().text(r, "body", 11, W().MUTED)
  r.who = W().text(r, "body", 12, W().CREAM)
  r.who:SetJustifyH("LEFT")
  -- Share (0.4.4): the quest log's own Share, from here. The game offers it to each member to accept.
  r.shareBtn = W().button(r, "Share", 64, function()
    local ok, why = QC().share(App().ctx.api, r.questId)
    if ok then App().print("Shared " .. (r.questTitle or "the quest") .. " with your party.")
    else App().print(why == "alone" and "Join a party to share." or "This quest can't be shared.") end
  end, "dark", 20)
  r.shareBtn:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, 0)
  rows[i] = r
  return r
end

local function esc(s) return (tostring(s or ""):gsub("|", "||")) end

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

local function itemText(it)
  local q = it.item_id and ns.ui.review and ns.ui.review.qualityOf and ns.ui.review.qualityOf(it.item_id)
  local hex = q and ns.options and ns.options.QUALITY_COLOUR[q] or "f2e6c9"
  local name = it.name or ("item " .. tostring(it.item_id))
  return "|cff" .. hex .. "[" .. esc(name) .. "]|r" .. ((it.count or 1) > 1 and (" x" .. it.count) or "")
end

-- Lays the reward items out left to right under the title, wrapping to a new line when full.
-- Returns the height used.
local function layoutRewards(r, rewards, top)
  for _, b in pairs(itemsOf[r] or {}) do b:Hide() end
  r.rewardLabel:Hide()
  if not rewards or #rewards == 0 then return 0 end
  local width = (tonumber(body:GetWidth()) or 490) - 10   -- rows sit 10 in, under their zone
  local choice = false
  for _, it in ipairs(rewards) do if it.kind == "choice" then choice = true end end
  r.rewardLabel:ClearAllPoints()
  r.rewardLabel:SetPoint("TOPLEFT", 0, -top)
  r.rewardLabel:SetText(choice and "Choose one:" or "Rewards:")
  r.rewardLabel:Show()
  local x = (tonumber(r.rewardLabel:GetStringWidth()) or 70) + 8
  local y, LINE = 0, 16
  for j, it in ipairs(rewards) do
    if j > 1 and it.kind == "reward" and rewards[j - 1].kind == "choice" then
      -- After the choices, the items every finisher gets.
      local b = itemButton(r, j + 100)
      b.text:SetText("|cffa89880and|r")
      b:SetScript("OnEnter", nil); b:SetScript("OnLeave", nil); b:SetScript("OnClick", nil)
      local w = (tonumber(b.text:GetStringWidth()) or 24) + 8
      if x + w > width then x, y = 0, y + LINE end
      b:ClearAllPoints(); b:SetPoint("TOPLEFT", x, -(top + y)); b:SetSize(w, LINE); b:Show()
      x = x + w
    end
    local b = itemButton(r, j)
    b.text:SetText(itemText(it))
    local w = (tonumber(b.text:GetStringWidth()) or 100) + 10
    if x + w > width and x > 0 then x, y = 0, y + LINE end
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", x, -(top + y)); b:SetSize(w, LINE)
    hover(b, function(self) P().showItem(self, it) end, { item = it })
    b:Show()
    x = x + w
  end
  return y + LINE + 2
end

local function refresh()
  if not f or not f:IsShown() then return end
  local api = App().ctx.api
  local list, members = QC().rows(api)
  local channel = QC().channel(api)
  for _, r in ipairs(rows) do r:Hide() end
  for _, h in ipairs(heads) do h:Hide() end
  local y = 0
  local counts = countsText(list, members)
  summary:SetShown(counts ~= "")
  if counts ~= "" then
    summary:ClearAllPoints()
    summary:SetPoint("TOPLEFT", 0, 0); summary:SetPoint("RIGHT", body, "RIGHT", 0, 0)
    summary:SetText(counts)
    y = (tonumber(summary:GetStringHeight()) or 16) + 10
  end
  local n = 0
  for gi, g in ipairs(QC().groups(list)) do
    local h = head(gi)
    h.zone = g.zone
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", 0, -y); h:SetPoint("RIGHT", body, "RIGHT", 0, 0)
    local more = g.share > 0 and ("  |cff8fd18f" .. g.share .. " to share|r") or ""
    h.text:SetText((U.collapsed[g.zone] and "+ " or "- ") .. esc(g.zone) .. "  |cffa89880"
      .. plural(#g.rows, "quest", "quests") .. "|r" .. more)
    h:Show()
    y = y + 26
    if not U.collapsed[g.zone] then
      for _, q in ipairs(g.rows) do
        n = n + 1
        local r = row(n)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 10, -y); r:SetPoint("RIGHT", body, "RIGHT", 0, 0)
        r.questId, r.questTitle = q.id, q.title
        r.title:SetText(esc(q.title) .. "  |cffa89880" .. q.id .. "|r")
        r.head:SetWidth(math.max(60, (tonumber(r.title:GetStringWidth()) or 200) + 4))
        local quest = { quest_id = q.id, title = q.title }
        hover(r.head, function(self) P().showQuest(self, quest) end, { quest = quest })
        r.canShare = channel ~= nil and q.pushable == true
        r.shareBtn:SetShown(r.canShare)
        local top = 21
        top = top + layoutRewards(r, q.rewards, top)
        local bits = {}
        for _, m in ipairs(q.members) do
          bits[#bits + 1] = "|cff" .. COLOUR[m.status] .. esc(m.name) .. ": " .. QC().LABEL[m.status] .. "|r"
        end
        local line = #bits > 0 and table.concat(bits, "   ") or "|cffa89880No one else in your group.|r"
        if #q.share > 0 then
          line = line .. "\n|cff8fd18fCould share with " .. table.concat(q.share, ", ") .. "|r"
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
    refresh()
  end, "gold", 26)
  askButton:SetPoint("TOPRIGHT", -18, -178)
  askNote = W().text(f, "body", 11, W().MUTED)
  askNote:SetPoint("TOPLEFT", 20, -208); askNote:SetPoint("RIGHT", -20, 0)
  askNote:SetJustifyH("LEFT")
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
    .. "Answers aren't saved. Share offers a quest to your party only when you press it.")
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
end

function U.open(query)
  if not f then build() end
  f:Show()
  f:Raise()
  if query and query ~= "" then input:SetText(query); runSelf() end
  refresh()
end

function U.results() return results and results:GetText() end

-- For the load test: the zone headings shown, and whether each shown row has its Share button.
function U.zones()
  local out = {}
  for _, h in ipairs(heads) do
    if h:IsShown() ~= false and h.text:GetText() then out[#out + 1] = h.text:GetText() end
  end
  return out
end
function U.shareShown()
  local out = {}
  for _, r in ipairs(rows) do if r:IsShown() ~= false and r.title:GetText() then out[#out + 1] = r.canShare end end
  return out
end

-- For the load test: each shown row's title, reward texts and whether they have hover popups.
function U.shown()
  local out = {}
  for _, r in ipairs(rows) do
    if r:IsShown() ~= false and r.title:GetText() then
      local items = {}
      for j, b in pairs(itemsOf[r] or {}) do
        if j < 100 and b:IsShown() ~= false and b.text:GetText() then
          items[#items + 1] = { text = b.text:GetText(), hover = b:GetScript("OnEnter") ~= nil }
        end
      end
      out[#out + 1] = { title = r.title:GetText(), hover = r.head:GetScript("OnEnter") ~= nil, items = items }
    end
  end
  return out
end

return U
