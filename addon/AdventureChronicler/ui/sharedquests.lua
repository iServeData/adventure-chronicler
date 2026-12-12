-- Adventure Chronicler: Shared quests (0.5.0). A party member pressed Share all: first a small notice
-- ("X is sharing N quests"), with Review them or Not now. Review them opens a list of those quests. The game
-- still offers each one on its own, when they press Share next; the one it is offering now shows "Here now"
-- with Accept and Decline, which do the same as the game's own quest window buttons. There is no Accept all:
-- the game takes one quest per press. The logic is in core/questcheck.lua; this file only draws it.
local _, ns = ...
ns = ns or {}
ns.ui = ns.ui or {}

local U = {}
ns.ui.sharedquests = U

local note, noteText, noteTimer, f, scroll, body, intro, foot
local rows = {}
local NOTICE_TIMEOUT = 60   -- seconds; the notice goes away if you don't choose

local function W() return ns.ui.widgets end
local function App() return ns.App end
local function QC() return ns.questcheck end
local function QP() return ns.ui.questpopup end
local function esc(s) return (tostring(s or ""):gsub("|", "||")) end

local function titleOf(id)
  local inc = QC().incoming
  local t = inc and inc.titles[id]
  if (not t or t == "") and C_QuestLog and C_QuestLog.GetTitleForQuestID then
    local ok, v = pcall(C_QuestLog.GetTitleForQuestID, id)
    if ok and type(v) == "string" and v ~= "" then t = v end
  end
  return t or ("Quest " .. id)
end
U.titleOf = titleOf

local function closeNotice()
  if note then
    if noteTimer and noteTimer.Cancel then noteTimer:Cancel() end
    noteTimer = nil
    note:Hide()
  end
end

local function buildNotice()
  note = W().window("AdventureChroniclerShareNotice", W().BRAND, 420, 176,
    { compass = true, header = 40, titleSize = 17, subtitle = "Party quests" })
  note:SetPoint("TOP", UIParent, "TOP", 0, -140)
  noteText = W().text(note, "body", 13, W().CREAM)
  noteText:SetPoint("TOPLEFT", 20, -54); noteText:SetPoint("RIGHT", -20, 0)
  noteText:SetJustifyH("LEFT")
  local small = W().text(note, "body", 11, W().MUTED)
  small:SetPoint("TOPLEFT", noteText, "BOTTOMLEFT", 0, -8); small:SetPoint("RIGHT", -20, 0)
  small:SetJustifyH("LEFT")
  small:SetText("The game offers them one at a time. You accept or decline each one.")
  local review = W().button(note, "Review them", 120, function() closeNotice(); U.open() end, "gold", 26)
  review:SetPoint("BOTTOMLEFT", 18, 14)
  local later = W().button(note, "Not now", 90, closeNotice, "dark", 26)
  later:SetPoint("BOTTOMRIGHT", -18, 14)
  note.closeButton:SetScript("OnClick", closeNotice)
end

-- A party member's Share all notice came in.
function U.notice()
  local inc = QC().incoming
  if not inc then return end
  if f and f:IsShown() then U.refresh() return end
  if not note then buildNotice() end
  if noteTimer and noteTimer.Cancel then noteTimer:Cancel() end
  noteText:SetText(string.format("|cffd6ab5c%s|r is sharing %d %s with the party.", esc(inc.from), #inc.ids,
    #inc.ids == 1 and "quest" or "quests"))
  note:Show(); note:Raise()
  if C_Timer and C_Timer.NewTimer then noteTimer = C_Timer.NewTimer(NOTICE_TIMEOUT, closeNotice) end
end

function U.noticeText() return noteText and noteText:GetText() end
function U.noticeShown() return note ~= nil and note:IsShown() == true end

local STATE = {
  coming = "|cffa89880Waiting for %s to share it|r",
  here = "|cff8fd18fHere now|r",
  accepted = "|cff8fd18fAccepted|r",
  declined = "|cffa89880Declined|r",
  closed = "|cffa89880Closed. Ask %s to share it again.|r",
}

local function row(i)
  if rows[i] then return rows[i] end
  local r = CreateFrame("Frame", nil, body)
  r:SetHeight(44)
  r.head = CreateFrame("Button", nil, r)
  r.head:SetPoint("TOPLEFT", 0, -2); r.head:SetHeight(16)
  r.title = W().text(r.head, "body", 13, W().GOLD)
  r.title:SetPoint("LEFT", 0, 0); r.title:SetJustifyH("LEFT"); r.title:SetWordWrap(false)
  r.state = W().text(r, "body", 12, W().CREAM)
  r.state:SetPoint("TOPLEFT", 0, -22); r.state:SetJustifyH("LEFT")
  r.decline = W().button(r, "Decline", 76, function() U.answer(r.questId, false) end, "dark", 20)
  r.decline:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, 0)
  r.accept = W().button(r, "Accept", 72, function() U.answer(r.questId, true) end, "gold", 20)
  r.accept:SetPoint("RIGHT", r.decline, "LEFT", -6, 0)
  rows[i] = r
  return r
end

function U.answer(id, accept)
  local ok, why = QC().answerOffer(App().ctx.api, id, accept)
  if not ok then
    App().print(why == "not_here" and "The game isn't offering that quest right now."
      or "The game didn't take that. Use its quest window instead.")
  end
  U.refresh()
  return ok
end

function U.refresh(offered)
  local inc = QC().incoming
  if not f or not f:IsShown() then
    -- The game is offering one from the notice: open the list so its Accept is at hand.
    if offered and inc then U.open() end
    return
  end
  for _, r in ipairs(rows) do r:Hide() end
  if not inc then
    intro:SetText("No one is sharing quests with you right now.")
    scroll.setContentHeight(0)
    return
  end
  local done = 0
  for _, id in ipairs(inc.ids) do
    if inc.state[id] == "accepted" or inc.state[id] == "declined" then done = done + 1 end
  end
  intro:SetText(string.format("From |cffd6ab5c%s|r: %d of %d answered.", esc(inc.from), done, #inc.ids))
  local y = 0
  for i, id in ipairs(inc.ids) do
    local r = row(i)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 0, -y); r:SetPoint("RIGHT", body, "RIGHT", 0, 0)
    r.questId = id
    local st = inc.state[id] or "coming"
    local title = titleOf(id)
    r.title:SetText(esc(title) .. "  |cffa89880" .. id .. "|r")
    r.head:SetWidth(math.max(60, (tonumber(r.title:GetStringWidth()) or 200) + 4))
    local q = { id = id, title = title }
    r.head:SetScript("OnEnter", function(self) QP().hover(self, q) end)
    r.head:SetScript("OnLeave", nil)
    r.head:SetScript("OnClick", function(self) QP().click(self, q) end)
    r.state:SetText(string.format(STATE[st] or "", esc(inc.from)))
    r.accept:SetShown(st == "here"); r.decline:SetShown(st == "here")
    r:Show()
    y = y + 48
  end
  scroll.setContentHeight(y)
end

local function build()
  f = W().window("AdventureChroniclerSharedQuests", W().BRAND, 460, 420,
    { compass = true, header = 40, titleSize = 17, subtitle = "Shared quests" })
  intro = W().text(f, "body", 13, W().CREAM)
  intro:SetPoint("TOPLEFT", 20, -54); intro:SetPoint("RIGHT", -20, 0)
  intro:SetJustifyH("LEFT")
  foot = W().text(f, "body", 11, W().MUTED)
  foot:SetPoint("BOTTOMLEFT", 20, 48); foot:SetPoint("RIGHT", -20, 0)
  foot:SetJustifyH("LEFT")
  foot:SetText("The game offers one quest at a time, when they press Share next. Accept and Decline here do the "
    .. "same as the game's quest window. Hover a title for its details.")
  scroll, body = W().scroll(f, 400, 240)
  scroll:ClearAllPoints()
  scroll:SetPoint("TOPLEFT", 20, -80)
  scroll:SetPoint("RIGHT", f, "RIGHT", -34, 0)
  scroll:SetPoint("BOTTOM", foot, "TOP", 0, 12)
  scroll:SetScript("OnSizeChanged", function(_, w) body:SetWidth(tonumber(w) or 400) end)
  local close = W().button(f, "Close", 80, function() f:Hide() end)
  close:SetPoint("BOTTOMRIGHT", -18, 14)
  f:HookScript("OnShow", function() U.refresh() end)
  f:HookScript("OnHide", function() if QP() then QP().close() end end)
end

function U.open()
  if not f then build() end
  f:Show(); f:Raise()
  U.refresh()
end

function U.isShown() return f ~= nil and f:IsShown() == true end

-- For the load test: each row's title, state text and whether Accept shows.
function U.shown()
  local out = {}
  for _, r in ipairs(rows) do
    if r:IsShown() ~= false and r.title:GetText() then
      out[#out + 1] = { title = r.title:GetText(), state = r.state:GetText(), accept = r.accept:IsShown() ~= false,
                        id = r.questId }
    end
  end
  return out
end

return U
