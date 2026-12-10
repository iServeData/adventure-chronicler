-- Adventure Chronicler: the themed "answer your party?" prompt (0.4.4), in place of the game's plain popup.
-- A party member pressed Ask my party; you choose whether to answer them. Only done, in your log or not
-- done is sent, and only for the quests they asked about.
local _, ns = ...
ns = ns or {}
ns.ui = ns.ui or {}

local U = {}
ns.ui.partyprompt = U

local f, text, pending, timer
local TIMEOUT = 30   -- seconds; the ask is dropped if you don't choose

local function W() return ns.ui.widgets end
local function App() return ns.App end

local function close()
  if timer and timer.Cancel then timer:Cancel() end
  timer, pending = nil, nil
  if f then f:Hide() end
end

local function build()
  f = W().window("AdventureChroniclerPartyPrompt", W().BRAND, 420, 196,
    { compass = true, header = 40, titleSize = 17, subtitle = "Party quests" })
  f:SetPoint("TOP", UIParent, "TOP", 0, -140)
  text = W().text(f, "body", 13, W().CREAM)
  text:SetPoint("TOPLEFT", 20, -54); text:SetPoint("RIGHT", -20, 0)
  text:SetJustifyH("LEFT")
  local note = W().text(f, "body", 11, W().MUTED)
  note:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -8); note:SetPoint("RIGHT", -20, 0)
  note:SetJustifyH("LEFT")
  note:SetText("Only done, in your log or not done is sent. Always answer can be changed in Settings, Privacy.")
  local answer = W().button(f, "Answer", 110, function() U.choose(false) end, "gold", 26)
  answer:SetPoint("BOTTOMLEFT", 18, 14)
  local always = W().button(f, "Always answer", 130, function() U.choose(true) end, "dark", 26)
  always:SetPoint("LEFT", answer, "RIGHT", 10, 0)
  local later = W().button(f, "Not now", 90, close, "dark", 26)
  later:SetPoint("BOTTOMRIGHT", -18, 14)
  f.closeButton:SetScript("OnClick", close)
  f:HookScript("OnHide", function() if pending then close() end end)
end

-- who: the member's name; n: how many quests they asked about; go(): sends your answer.
function U.show(who, n, go)
  if not f then build() end
  if timer and timer.Cancel then timer:Cancel() end
  pending = { who = who, go = go }
  text:SetText(string.format("|cffd6ab5c%s|r asks which of their %d quests you've done. Answer them?",
    (tostring(who):gsub("|", "||")), n))
  f:Show(); f:Raise()
  if C_Timer and C_Timer.NewTimer then timer = C_Timer.NewTimer(TIMEOUT, close) end
end

function U.text() return text and text:GetText() end
-- For tests: press Answer (always = false) or Always answer (always = true).
function U.choose(always)
  local p = pending; close()
  if always and App() and App().settings then App().settings.party_quest_ask_first = false end
  if p then p.go() end
end
function U.pending() return pending end

return U
