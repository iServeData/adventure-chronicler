-- Adventure Chronicler: the quest tracker window (0.6.0). The logic is in core/tracker.lua.
-- Off unless Settings, Quest tracker, "Use Adventure Chronicler's quest tracker" is on. While it is on, the
-- game's own tracker is hidden and this one sits where the game's was, see-through like it, in the game's
-- own fonts and colours. Turning it off shows the game's tracker again.
local _, ns = ...
ns = ns or {}
ns.ui = ns.ui or {}

local U = {}
ns.ui.tracker = U

local f, bg, header
local rows = {}
local WIDTH = 250
local pending = false

local function App() return ns.App end
local function T() return ns.tracker end
local function QC() return ns.questcheck end
local function QP() return ns.ui.questpopup end
local function W() return ns.ui.widgets end

local function esc(s) return (tostring(s or ""):gsub("|", "||")) end

-- The game's own tracker frame on this client (Classic's QuestWatchFrame, later clients' trackers).
local function gameTracker()
  return _G.QuestWatchFrame or _G.WatchFrame or _G.ObjectiveTrackerFrame
end

local hooked = false

-- Hides or shows the game's tracker. Never while a protected tracker is locked in a fight; it is
-- done when the fight ends instead.
local function setGameTracker(show)
  local g = gameTracker()
  if not g then return end
  if g.IsProtected and g:IsProtected() and App().api.InCombatLockdown and App().api.InCombatLockdown() then
    U.afterCombat = true
    return
  end
  if not hooked and g.HookScript then
    hooked = true
    g:HookScript("OnShow", function(self) if U.on() then pcall(self.Hide, self) end end)
  end
  if show then pcall(g.Show, g) else pcall(g.Hide, g) end
end

function U.on() return App() and App().settings and App().settings.tracker_enabled == true end

local function font(parent, template, fallbackSize, colour)
  local fs = parent:CreateFontString(nil, "OVERLAY", template)
  if not fs.GetFont or not fs:GetFont() then
    pcall(fs.SetFont, fs, W().FONT_BODY, fallbackSize, "")
    if colour then fs:SetTextColor(colour[1], colour[2], colour[3]) end
  end
  fs:SetJustifyH("LEFT")
  if fs.SetShadowOffset then fs:SetShadowOffset(1, -1) end
  return fs
end

local function row(i)
  if rows[i] then return rows[i] end
  local r = CreateFrame("Frame", nil, f)
  r:SetWidth(WIDTH - 16)
  r.head = CreateFrame("Button", nil, r)
  r.head:SetPoint("TOPLEFT", 0, 0); r.head:SetHeight(16)
  r.title = font(r.head, "GameFontNormal", 13, { 1, 0.82, 0 })
  r.title:SetPoint("LEFT", 0, 0); r.title:SetWordWrap(false)
  r.objectives = font(r, "GameFontHighlightSmall", 11, { 1, 1, 1 })
  r.objectives:SetPoint("TOPLEFT", 10, -17); r.objectives:SetPoint("RIGHT", r, "RIGHT", 0, 0)
  r.party = font(r, "GameFontDisableSmall", 10, { 0.75, 0.72, 0.64 })
  r.party:SetPoint("RIGHT", r, "RIGHT", 0, 0)
  r.share = W().button(r, "Share", 46, function()
    local ok, why = QC().share(App().ctx.api, r.questId)
    if ok then App().print("Shared " .. (r.questTitle or "the quest") .. " with your party.")
    else App().print(why == "alone" and "Join a party to share." or "This quest can't be shared.") end
  end, "dark", 16)
  r.share:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, 0)
  rows[i] = r
  return r
end

local function paintBackground()
  local s = App().settings
  if s.tracker_background then
    bg:SetColorTexture(0.04, 0.03, 0.02, T().alpha(s.tracker_bg_alpha) / 100)
    bg:Show()
    f.edge:Show()
  else
    bg:Hide()
    f.edge:Hide()
  end
end

local function place()
  f:ClearAllPoints()
  local g = gameTracker()
  if g and g.GetTop and g:GetTop() then
    f:SetPoint("TOPRIGHT", g, "TOPRIGHT", 0, 0)
  else
    f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -90, -230)   -- under the minimap, like the game's
  end
end

local function build()
  f = CreateFrame("Frame", "AdventureChroniclerTracker", UIParent)
  f:SetWidth(WIDTH); f:SetHeight(40)
  f:SetFrameStrata("LOW")
  bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  f.edge = CreateFrame("Frame", nil, f)
  f.edge:SetAllPoints()
  W().goldBorder(f.edge, 0)
  header = font(f, "GameFontNormalSmall", 11, { 0.8, 0.76, 0.63 })
  header:SetPoint("TOPLEFT", 8, -6)
  f:Hide()
end

-- Redraws now. Called through U.refresh, which waits a moment so a burst of quest events draws once.
function U.draw()
  pending = false
  if not U.on() then
    if f then f:Hide() end
    return
  end
  if not f then build() end
  local api = App().ctx.api
  local s = App().settings
  local list = T().rows(api)
  local channel = QC().channel(api)
  for _, r in ipairs(rows) do r:Hide() end
  header:SetText("Quests" .. (#list > 0 and ("  " .. #list) or ""))
  local y = 24
  for i, q in ipairs(list) do
    local r = row(i)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 8, -y)
    r.questId, r.questTitle = q.id, q.title
    local title = esc(T().titleText(q))
    if q.complete then title = title .. "  |cff40c040(Complete)|r" end
    r.title:SetText(title)
    r.head:SetWidth(math.max(60, math.min(WIDTH - 70, (tonumber(r.title:GetStringWidth()) or 150) + 4)))
    r.head:SetScript("OnEnter", function(self) QP().hover(self, q) end)
    r.head:SetScript("OnLeave", nil)
    r.head:SetScript("OnClick", function(self) QP().click(self, q) end)
    local lines = {}
    for _, o in ipairs(q.objectives or {}) do
      lines[#lines + 1] = (o.finished and "|cff9d9d9d- " or "- ") .. esc(o.text) .. (o.finished and "|r" or "")
    end
    r.objectives:SetText(table.concat(lines, "\n"))
    local h = 18 + (#lines > 0 and (tonumber(r.objectives:GetStringHeight()) or (#lines * 12)) or 0)
    local party = (s.tracker_party and channel) and T().partyLine(q) or ""
    r.party:SetShown(party ~= "")
    if party ~= "" then
      r.party:ClearAllPoints()
      r.party:SetPoint("TOPLEFT", 10, -(h + 1)); r.party:SetPoint("RIGHT", r, "RIGHT", 0, 0)
      r.party:SetText(esc(party))
      h = h + 2 + (tonumber(r.party:GetStringHeight()) or 11)
    end
    r.share:SetShown(s.tracker_share == true and channel ~= nil and QC().worthSharing(q))
    r:SetHeight(h)
    r:Show()
    y = y + h + 8
  end
  f:SetHeight(math.max(30, y))
  paintBackground()
  place()
  f:SetShown(#list > 0)
end

function U.refresh()
  if not U.on() then
    if f and f:IsShown() then f:Hide() end
    return
  end
  if pending then return end
  pending = true
  local t = App().api.C_Timer
  if t and t.After then t.After(0.2, U.draw) else U.draw() end
end

-- The settings may have changed (or the add-on loaded): swap trackers when on/off changed, and redraw.
-- The game's tracker is only shown again when we were the ones who hid it.
function U.apply()
  local on = U.on()
  if on ~= U.applied then
    if on then setGameTracker(false)
    elseif U.applied then setGameTracker(true) end
    if not U.afterCombat then U.applied = on end
  end
  U.refresh()
  if not on and f then f:Hide() end
end

-- After a fight: finish a swap that had to wait.
function U.afterFight()
  if U.afterCombat then U.afterCombat = false; U.apply() end
end

return U
