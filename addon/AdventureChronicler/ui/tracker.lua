-- Adventure Chronicler: the quest tracker window. The logic is in core/tracker.lua.
-- Off unless Settings, Quest tracker, "Use Adventure Chronicler's quest tracker" is on. While it is on, the
-- game's own tracker is hidden and this one sits where the game's was, see-through like it, in the game's
-- own fonts and colours. Turning it off shows the game's tracker again.
--
-- 0.6.1: party circles (or names), map and Share icons in a column of their own so titles stop before them,
-- objective counts on the right, Ready to turn in, Ask my party and fold in the heading, shift-drag to move,
-- a height limit with mouse-wheel scrolling, room inside the gold edge, tracked recipes, and the quests'
-- usable item buttons like the game's tracker has.
-- 0.6.2: right-click menus like the game's (Focus, details, map, Share, Untrack, Abandon; Untrack on a
-- recipe), the focused quest marked, titles in the game's difficulty colours, and "Professions".
-- 0.6.3: the game's gold turn-in mark on finished quests, and scroll-bar room only while the list scrolls.
--
-- Item buttons use the game's secure item button, so the game itself uses the item. The game only lets an
-- add-on set them up or move them outside a fight: while one is showing in a fight the tracker keeps its
-- layout and catches up when the fight ends.
local _, ns = ...
ns = ns or {}
ns.ui = ns.ui or {}

local U = {}
ns.ui.tracker = U

local f, bg, header, headHit, foldButton, askButton, sf, child, more, recHeader, itemHolder, menu
local shareHead, shareBar
local rows, recRows, items, dividers = {}, {}, {}, {}
local BAR_H = 38                    -- the sharing bar under the heading (0.6.8)
local DIV_H = 16                    -- a zone divider (0.6.8)
local WIDTH = 250
local ICON = 16
local ITEM = 22
local BAR_ROOM = 12                 -- the scroll bar and a gap, right of the list, only while it scrolls
local barRoom = 0                   -- the room kept for the scroll bar on this draw (0 or BAR_ROOM)
local BOTTOM_GAP = 24               -- the list stops this far above the bottom of the screen
local HEAD = 18                     -- the heading's height
local DOT, DOT_GAP = 10, 3
local pending = false

local function App() return ns.App end
local function T() return ns.tracker end
local function QC() return ns.questcheck end
local function QP() return ns.ui.questpopup end
local function W() return ns.ui.widgets end

local function esc(s) return (tostring(s or ""):gsub("|", "||")) end

local function inFight()
  local api = App().api
  return api.InCombatLockdown and api.InCombatLockdown() and true or false
end

local function rgb(hex)
  return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end

function U.on() return App() and App().settings and App().settings.tracker_enabled == true end

-- ------------------------------------------------------------------ the game's tracker

-- The game's own tracker frame on this client (Classic's QuestWatchFrame, later clients' trackers).
local function gameTracker()
  return _G.QuestWatchFrame or _G.WatchFrame or _G.ObjectiveTrackerFrame
end

-- On WoW Forever tracked recipes live in the same frame as the game's quest list. With "Tracked recipes:
-- In the game's tracker", while a recipe is tracked the frame stays and only its quest parts are made
-- invisible and tiny (SetAlpha and SetScale, nothing of the game's written), as another Forever add-on does.
local QUEST_PARTS = { "QuestObjectiveTracker", "CampaignQuestObjectiveTracker" }
local SMALL = 0.001
local keptScale = {}

local function questParts()
  local out = {}
  for _, n in ipairs(QUEST_PARTS) do
    local m = _G[n]
    if type(m) == "table" and m.SetAlpha and m.SetScale then out[#out + 1] = m end
  end
  return out
end

local function setParts(hide)
  for _, m in ipairs(questParts()) do
    if hide then
      if keptScale[m] == nil then
        local ok, s = pcall(m.GetScale, m)
        keptScale[m] = (ok and tonumber(s) and s > SMALL * 2) and s or 1
      end
      pcall(m.SetAlpha, m, 0); pcall(m.SetScale, m, SMALL)
    elseif keptScale[m] ~= nil then
      pcall(m.SetAlpha, m, 1); pcall(m.SetScale, m, keptScale[m])
      keptScale[m] = nil
    end
  end
end

U.gameState = "shown"     -- what we did to the game's tracker: "shown" (nothing), "hidden", "parts"

local function wanted()
  if not U.on() then return "shown" end
  local s = App().settings
  if s.tracker_recipes == "game" and #questParts() > 0 and gameTracker() == _G.ObjectiveTrackerFrame
      and #T().recipes(App().ctx.api) > 0 then
    return "parts"
  end
  return "hidden"
end

local hooked = false

-- 0.6.7: hidden means moved into a hidden frame of ours, not only Hide(). The game shows its tracker again on
-- its own (for example when you target something), and once a fight starts an add-on can't hide it then,
-- because the game's quest item buttons make it a protected frame. Inside a hidden parent it stays out of
-- sight whatever the game does, and it is put back where it was when ours is turned off.
local hiddenParent, keptParent
local function tuckAway(g)
  if not hiddenParent then
    hiddenParent = CreateFrame("Frame")
    hiddenParent:Hide()
  end
  if g.GetParent and g.SetParent and g:GetParent() ~= hiddenParent then
    keptParent = g:GetParent()
    pcall(g.SetParent, g, hiddenParent)
  end
  pcall(g.Hide, g)
end
local function bringBack(g)
  if keptParent and g.SetParent then pcall(g.SetParent, g, keptParent) end
  keptParent = nil
  pcall(g.Show, g)
end
function U.tuckedAway()
  local g = gameTracker()
  return g ~= nil and hiddenParent ~= nil and g.GetParent ~= nil and g:GetParent() == hiddenParent
end

-- Puts the game's tracker in the state it should be in. Never in a fight; it is done when the fight ends.
-- The game's tracker is only shown again when we were the ones who hid it.
local function syncGame()
  local g = gameTracker()
  if not g then return end
  local want = wanted()
  if want == U.gameState then
    -- 0.6.7: put it right again if the game brought its quests back (seen after many watch-list changes).
    if want == "shown" then return end
    if inFight() then U.afterCombat = true; return end
    if want == "hidden" and g.GetParent and g:GetParent() ~= hiddenParent then tuckAway(g) end
    if want == "parts" then setParts(true) end
    return
  end
  if inFight() then U.afterCombat = true; return end
  if not hooked and g.HookScript then
    hooked = true
    g:HookScript("OnShow", function(self)
      if U.gameState == "hidden" and not inFight() then pcall(self.Hide, self) end
    end)
  end
  if U.gameState == "parts" then setParts(false) end
  local was = U.gameState
  if want == "hidden" then
    U.gameState = "hidden"
    tuckAway(g)
  elseif want == "parts" then
    U.gameState = "parts"
    if was == "hidden" then bringBack(g) else pcall(g.Show, g) end
    setParts(true)
  else
    U.gameState = "shown"
    if was == "hidden" then bringBack(g) end
  end
end

-- ------------------------------------------------------------------ parts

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

local function tip(owner, lines)
  GameTooltip:SetOwner(owner, "ANCHOR_LEFT")
  for i, l in ipairs(lines) do
    if i == 1 then GameTooltip:SetText(l, 1, 0.82, 0, 1, true) else GameTooltip:AddLine(l, 0.94, 0.9, 0.81, true) end
  end
  GameTooltip:Show()
end

local function iconButton(parent, tex, lines, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(ICON, ICON)
  b:SetNormalTexture(W().media(tex))
  b:SetHighlightTexture(W().media("button_glow"), "ADD")
  b:SetScript("OnClick", onClick)
  b:SetScript("OnEnter", function(self) tip(self, lines) end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end

-- A right-click menu in our colours: a title and a line per choice. Closes on a pick, on Escape, or on a
-- click anywhere else.
local MENU_W, MENU_ROW = 180, 20
local function buildMenu()
  menu = CreateFrame("Frame", "AdventureChroniclerTrackerMenu", UIParent)
  menu:SetFrameStrata("FULLSCREEN_DIALOG")
  menu:SetWidth(MENU_W)
  menu:EnableMouse(true)
  local mbg = menu:CreateTexture(nil, "BACKGROUND")
  mbg:SetAllPoints(); mbg:SetTexture(W().media("frame_bg"))
  W().goldBorder(menu, 0)
  menu.title = font(menu, "GameFontNormal", 13, { 1, 0.82, 0 })
  menu.title:SetPoint("TOPLEFT", 12, -8); menu.title:SetPoint("RIGHT", menu, "RIGHT", -12, 0)
  menu.title:SetWordWrap(false)
  menu.lines = {}
  if _G.UISpecialFrames then table.insert(_G.UISpecialFrames, "AdventureChroniclerTrackerMenu") end
  pcall(menu.RegisterEvent, menu, "GLOBAL_MOUSE_DOWN")
  menu:SetScript("OnEvent", function(self)
    if self:IsShown() and not (self.IsMouseOver and self:IsMouseOver()) then self:Hide() end
  end)
  menu:Hide()
end

local function line(n)
  if menu.lines[n] then return menu.lines[n] end
  local b = CreateFrame("Button", nil, menu)
  b:SetSize(MENU_W - 12, MENU_ROW)
  b:SetHighlightTexture(W().media("button_glow"), "ADD")
  b.label = font(b, "GameFontHighlight", 12, { 1, 1, 1 })
  b.label:SetPoint("LEFT", 6, 0)
  menu.lines[n] = b
  return b
end

function U.menu(owner, title, choices, onPick)
  if not menu then buildMenu() end
  if #choices == 0 then menu:Hide(); return end
  menu.title:SetText(esc(title))
  for n, b in ipairs(menu.lines) do if n > #choices then b:Hide() end end
  for n, c in ipairs(choices) do
    local b = line(n)
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", 6, -26 - (n - 1) * MENU_ROW)
    b.label:SetText(c[2])
    if c[1] == "abandon" then b.label:SetTextColor(1, 0.48, 0.42) else b.label:SetTextColor(1, 1, 1) end
    b:SetScript("OnClick", function() menu:Hide(); onPick(c[1]) end)
    b:Show()
  end
  menu:SetHeight(32 + #choices * MENU_ROW)
  menu:ClearAllPoints()
  menu:SetPoint("TOPRIGHT", owner, "TOPLEFT", -6, 0)
  menu:Show()
  U.menuShown = { title = title, choices = choices, pick = onPick }
end

local function row(i)
  if rows[i] then return rows[i] end
  local r = CreateFrame("Frame", nil, child)
  -- The focused quest: a soft gold band and a gold edge on the left, as the game's tracker marks it.
  r.band = r:CreateTexture(nil, "BACKGROUND")
  r.band:SetPoint("TOPLEFT", -6, 2); r.band:SetPoint("BOTTOMRIGHT", 0, -2)
  r.band:SetColorTexture(1, 0.82, 0, 0.12)
  r.edge = r:CreateTexture(nil, "BORDER")
  r.edge:SetPoint("TOPLEFT", -6, 2); r.edge:SetPoint("BOTTOMLEFT", -6, -2); r.edge:SetWidth(2)
  r.edge:SetColorTexture(1, 0.82, 0, 0.9)
  r.head = CreateFrame("Button", nil, r)
  r.head:SetPoint("TOPLEFT", 0, 0); r.head:SetHeight(16)
  r.head:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  r.title = font(r.head, "GameFontNormal", 13, { 1, 0.82, 0 })
  r.title:SetPoint("LEFT", 0, 0); r.title:SetWordWrap(false)
  if r.title.SetNonSpaceWrap then r.title:SetNonSpaceWrap(false) end
  -- The game's turn-in mark: the gold "?" over a quest giver when a quest is ready, before the title.
  r.mark = font(r.head, "GameFontNormal", 14, { 1, 0.82, 0 })
  r.mark:SetPoint("LEFT", 0, 0); r.mark:SetText("?"); r.mark:Hide()
  r.share = iconButton(r, "icon_share", { "Share with your party" }, function()
    local ok, why = QC().share(App().ctx.api, r.questId)
    if ok then App().print("Shared " .. (r.questTitle or "the quest") .. " with your party.")
    else App().print(why == "alone" and "Join a party to share." or "This quest can't be shared.") end
  end)
  r.map = iconButton(r, "icon_map", { "Show on the map" }, function()
    if not T().openMap(App().ctx.api, r.questId) then
      App().print("The map can't open to this quest on this client.")
    end
  end)
  r.focus = iconButton(r, "icon_focus", { "Focus", "The game's arrow and map pin follow the focused quest. "
    .. "Click again to stop." }, function()
    T().focus(App().ctx.api, r.questId)
    U.refresh()
  end)
  -- 0.6.5: pin; with Track this zone's quests on, a pinned quest stays tracked in every zone.
  r.pin = iconButton(r, "icon_pin", { "Pin", "Pinned quests stay tracked when you change zone with Track this "
    .. "zone's quests on. Click again to unpin." },
    function()
      T().togglePin(App().pins, r.questId)
      U.refresh()
    end)
  r.lines, r.counts = {}, {}
  r.party = font(r, "GameFontDisableSmall", 10, { 0.75, 0.72, 0.64 })
  -- The circles, one per member, and an invisible frame over them for the names on hover.
  r.dots = {}
  r.dotHit = CreateFrame("Frame", nil, r)
  r.dotHit:SetHeight(DOT + 2)
  r.dotHit:EnableMouse(true)
  r.dotHit:SetScript("OnEnter", function(self) if self.lines then tip(self, self.lines) end end)
  r.dotHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
  rows[i] = r
  return r
end

local function objLine(r, j)
  if r.lines[j] then return r.lines[j], r.counts[j] end
  local words = font(r, "GameFontHighlightSmall", 11, { 1, 1, 1 })
  local n = font(r, "GameFontHighlightSmall", 11, { 1, 1, 1 })
  n:SetJustifyH("RIGHT"); n:SetWordWrap(false)
  r.lines[j], r.counts[j] = words, n
  return words, n
end

local function dot(r, j)
  if r.dots[j] then return r.dots[j] end
  local t = r:CreateTexture(nil, "OVERLAY")
  t:SetSize(DOT, DOT)
  r.dots[j] = t
  return t
end

-- One tracked recipe: its name, then a line per reagent with have/need on the right.
local function recRow(i)
  if recRows[i] then return recRows[i] end
  local r = CreateFrame("Frame", nil, child)
  r.hit = CreateFrame("Button", nil, r)
  r.hit:SetPoint("TOPLEFT", 0, 0); r.hit:SetPoint("RIGHT", r, "RIGHT", 0, 0); r.hit:SetHeight(16)
  r.hit:RegisterForClicks("RightButtonUp")
  r.hit:SetScript("OnClick", function(self)
    local api = App().ctx.api
    if not T().canUntrackRecipe(api) then return end
    U.menu(self, r.recipe and r.recipe.name or "Recipe", { { "untrack", "Untrack" } }, function()
      T().untrackRecipe(api, r.recipe)
      U.refresh()
    end)
  end)
  r.title = font(r, "GameFontHighlight", 13, { 0.84, 0.67, 0.36 })
  r.title:SetPoint("TOPLEFT", 0, 0); r.title:SetPoint("RIGHT", r, "RIGHT", 0, 0)
  r.title:SetWordWrap(false)
  r.lines, r.counts = {}, {}
  recRows[i] = r
  return r
end

-- A quest's usable item, as the game's secure item button (made and changed outside fights only).
local function item(i)
  if items[i] then return items[i] end
  local b = CreateFrame("Button", "AdventureChroniclerTrackerItem" .. i, itemHolder, "SecureActionButtonTemplate")
  b:SetSize(ITEM, ITEM)
  b:RegisterForClicks("AnyUp", "AnyDown")
  b:SetAttribute("type1", "item")
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetAllPoints()
  b:SetHighlightTexture(W().media("button_glow"), "ADD")
  b.cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
  b.cd:SetAllPoints()
  b.count = b:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
  b.count:SetPoint("BOTTOMRIGHT", -1, 1)
  b:SetScript("OnEnter", function(self)
    if not self.logIndex then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if GameTooltip.SetQuestLogSpecialItem then pcall(GameTooltip.SetQuestLogSpecialItem, GameTooltip, self.logIndex) end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- Red when the target is out of the item's range, as in the game's tracker.
  b.wait = 0
  b:SetScript("OnUpdate", function(self, elapsed)
    self.wait = self.wait - (elapsed or 0)
    if self.wait > 0 then return end
    self.wait = 0.2
    local api = App().api
    local inRange = self.logIndex and api.IsQuestLogSpecialItemInRange
      and select(2, pcall(api.IsQuestLogSpecialItemInRange, self.logIndex))
    if inRange == 0 then self.icon:SetVertexColor(1, 0.3, 0.3) else self.icon:SetVertexColor(1, 1, 1) end
  end)
  b:Hide()
  items[i] = b
  return b
end

local function cooldown(b)
  local api = App().api
  if not (b.logIndex and api.GetQuestLogSpecialItemCooldown) then return end
  local ok, start, duration, enable = pcall(api.GetQuestLogSpecialItemCooldown, b.logIndex)
  if ok and start and duration and duration > 0 and enable ~= 0 then b.cd:SetCooldown(start, duration)
  else b.cd:Hide() end
end

function U.cooldowns()
  for _, b in ipairs(items) do if b:IsShown() then cooldown(b) end end
end

local function itemsShown()
  for _, b in ipairs(items) do if b:IsShown() then return true end end
  return false
end

-- Room between the edge and the text: more with the background on, so nothing touches the gold edge.
local function pad() return App().settings.tracker_background and 16 or 8 end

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
  local s = App().settings
  local pos = s.tracker_pos
  local g = gameTracker()
  if type(pos) == "table" and tonumber(pos.x) and tonumber(pos.y) then
    f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", pos.x, pos.y)
  elseif U.gameState == "parts" and g then
    -- The game's tracker shows the recipes there: ours goes beside it rather than over them.
    f:SetPoint("TOPRIGHT", g, "TOPLEFT", -8, 0)
  elseif g and g.GetTop and g:GetTop() then
    f:SetPoint("TOPRIGHT", g, "TOPRIGHT", 0, 0)
  else
    f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -90, -230)   -- under the minimap, like the game's
  end
end

local function savePosition()
  local right, top = f:GetRight(), f:GetTop()
  local pr, pt = UIParent:GetRight(), UIParent:GetTop()
  if right and top and pr and pt then
    App().settings.tracker_pos = { x = math.floor(right - pr + 0.5), y = math.floor(top - pt + 0.5) }
  end
  U.refresh()
end

local function build()
  f = CreateFrame("Frame", "AdventureChroniclerTracker", UIParent)
  f:SetWidth(WIDTH); f:SetHeight(40)
  f:SetFrameStrata("LOW")
  f:SetMovable(true)
  if f.SetClampedToScreen then f:SetClampedToScreen(true) end
  bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  f.edge = CreateFrame("Frame", nil, f)
  f.edge:SetAllPoints()
  W().goldBorder(f.edge, 0)
  header = font(f, "GameFontNormalSmall", 11, { 0.8, 0.76, 0.63 })
  -- Shift-drag the heading to move the tracker; Settings, Quest tracker, Reset puts it back.
  headHit = CreateFrame("Frame", nil, f)
  headHit:SetHeight(HEAD)
  headHit:EnableMouse(true)
  headHit:RegisterForDrag("LeftButton")
  headHit:SetScript("OnDragStart", function()
    if IsShiftKeyDown and IsShiftKeyDown() and not inFight() then f:StartMoving(); f.moving = true end
  end)
  headHit:SetScript("OnDragStop", function()
    if f.moving then f:StopMovingOrSizing(); f.moving = false; savePosition() end
  end)
  -- Click the heading to open Adventure Chronicler's Quests window (0.6.5); not after a shift-drag.
  headHit:SetScript("OnMouseUp", function(_, button)
    if button ~= "LeftButton" or f.moving or (IsShiftKeyDown and IsShiftKeyDown()) then return end
    if ns.ui.questcheck and ns.ui.questcheck.open then ns.ui.questcheck.open() end
  end)
  headHit:SetScript("OnEnter", function(self)
    tip(self, { "Quests", "Click to open the Quests window.",
                "Shift-drag to move it. Settings, Quest tracker, Reset puts it back." })
  end)
  headHit:SetScript("OnLeave", function() GameTooltip:Hide() end)
  foldButton = W().button(f, "-", 18, function()
    App().settings.tracker_collapsed = not App().settings.tracker_collapsed
    U.refresh()
  end, "dark", 16)
  askButton = W().button(f, "Ask my party", 86, function()
    if ns.ui.questcheck and ns.ui.questcheck.ask then ns.ui.questcheck.ask() end
  end, "gold", 16)
  -- 0.6.8: Share N in the heading once someone has answered: the tracked quests an answering member hasn't
  -- done, through the same sharing bar as Quest check's Share all (one quest per press of Share next).
  shareHead = W().button(f, "Share", 66, function()
    if ns.ui.questcheck and ns.ui.questcheck.startShareAll then
      ns.ui.questcheck.startShareAll("tracked quests", U.shareIds or {}, U.shareTitles or {})
    end
    U.refresh()
  end, "dark", 16)
  shareHead.icon = shareHead:CreateTexture(nil, "ARTWORK")
  shareHead.icon:SetSize(11, 11); shareHead.icon:SetPoint("LEFT", 6, 0)
  shareHead.icon:SetTexture(W().media("icon_share"))
  shareHead.label:ClearAllPoints(); shareHead.label:SetPoint("LEFT", shareHead.icon, "RIGHT", 4, 0)
  shareHead:SetScript("OnMouseDown", nil); shareHead:SetScript("OnMouseUp", nil)
  shareHead:SetScript("OnEnter", function(self)
    tip(self, { "Share", "Offers your tracked quests that someone who answered hasn't done, one per press of "
      .. "Share next. Level, class and earlier quests still decide whether they can take one." })
  end)
  shareHead:SetScript("OnLeave", function() GameTooltip:Hide() end)
  shareHead:Hide()
  -- The sharing bar while sharing is going: where you are, the next quest, Share next and Stop.
  shareBar = CreateFrame("Frame", nil, f)
  shareBar:SetHeight(BAR_H)
  shareBar.bg = shareBar:CreateTexture(nil, "BACKGROUND")
  shareBar.bg:SetAllPoints(); shareBar.bg:SetColorTexture(0.79, 0.64, 0.35, 0.12)
  shareBar.text = font(shareBar, "GameFontHighlightSmall", 11, { 0.84, 0.67, 0.36 })
  shareBar.text:SetPoint("TOPLEFT", 6, -5); shareBar.text:SetJustifyH("LEFT"); shareBar.text:SetWordWrap(false)
  shareBar.next2 = font(shareBar, "GameFontHighlightSmall", 10, { 0.66, 0.6, 0.5 })
  shareBar.next2:SetPoint("TOPLEFT", 6, -21); shareBar.next2:SetPoint("RIGHT", shareBar, "RIGHT", -6, 0)
  shareBar.next2:SetJustifyH("LEFT"); shareBar.next2:SetWordWrap(false)
  shareBar.stop = W().button(shareBar, "Stop", 40, function()
    QC().stopSharing(); U.refresh()
    if ns.ui.questcheck and ns.ui.questcheck.refresh then ns.ui.questcheck.refresh() end
  end, "dark", 16)
  shareBar.stop:SetPoint("TOPRIGHT", -4, -3)
  shareBar.go = W().button(shareBar, "Share next", 70, function()
    if ns.ui.questcheck and ns.ui.questcheck.shareNext then ns.ui.questcheck.shareNext() end
    U.refresh()
  end, "gold", 16)
  shareBar.go:SetPoint("RIGHT", shareBar.stop, "LEFT", -4, 0)
  shareBar.text:SetPoint("RIGHT", shareBar.go, "LEFT", -4, 0)
  shareBar:Hide()
  sf, child = W().scroll(f, WIDTH - 16 - BAR_ROOM, 100)
  -- No scrolling in a fight while an item button shows: the game won't let its button move then.
  local wheel = sf:GetScript("OnMouseWheel")
  sf:SetScript("OnMouseWheel", function(self, delta)
    if inFight() and itemsShown() then return end
    wheel(self, delta)
    U.placeItems()
  end)
  -- "N more, scroll here" under the list when it is cut off by the height limit.
  more = font(f, "GameFontDisableSmall", 10, { 0.75, 0.72, 0.64 })
  more:SetJustifyH("CENTER")
  recHeader = font(child, "GameFontNormalSmall", 11, { 0.8, 0.76, 0.63 })
  itemHolder = CreateFrame("Frame", nil, UIParent)
  itemHolder:SetAllPoints(UIParent)
  itemHolder:SetFrameStrata("LOW")
  -- Above the tracker's background and rows, now that the buttons sit inside it (0.6.7).
  if itemHolder.SetFrameLevel and f.GetFrameLevel then
    pcall(itemHolder.SetFrameLevel, itemHolder, (tonumber(f:GetFrameLevel()) or 1) + 20)
  end
  f:Hide()
end

-- The item buttons beside the rows that are in view; the others hidden. Outside fights only.
function U.placeItems()
  if not f or inFight() then return end
  local view = tonumber(sf:GetHeight()) or 0
  local off = tonumber(sf:GetVerticalScroll()) or 0
  for i = 1, math.max(#rows, #items) do
    local r = rows[i]
    local want = r ~= nil and r:IsShown() and r.item ~= nil and f:IsShown() and not App().settings.tracker_collapsed
    if want then
      local top = (r.top or 0) + (r.itemY or 0)
      want = top >= off - 2 and top + ITEM <= off + view + 2
    end
    local b = want and item(i) or items[i]
    if b and want then
      b:ClearAllPoints()
      b:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, -(r.itemY or 0))
      b.logIndex = r.logIndex
      local id = "item:" .. r.item.itemID
      if b:GetAttribute("item1") ~= id then b:SetAttribute("item1", id) end
      b.icon:SetTexture(r.item.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
      b.count:SetText((r.item.charges or 0) > 1 and tostring(r.item.charges) or "")
      cooldown(b)
      b:Show()
    elseif b then
      b:Hide()
    end
  end
end

-- The party under a quest: circles in each member's colour (hover for names) or one line of names.
local function drawParty(r, q, units, s, y)
  for _, t in ipairs(r.dots) do t:Hide() end
  r.party:Hide(); r.dotHit:Hide()
  if s.tracker_party_style == "names" then
    r.party:ClearAllPoints()
    r.party:SetPoint("TOPLEFT", 10, -(y + 1)); r.party:SetPoint("RIGHT", r, "RIGHT", 0, 0)
    r.party:SetText(esc(T().partyLine(q)))
    r.party:Show()
    return y + 2 + (tonumber(r.party:GetStringHeight()) or 11)
  end
  local lines = { esc(q.title or "") }
  for j, m in ipairs(q.members or {}) do
    if j > 9 then break end
    local hex = T().colour(s, T().position(units[m.name]) or j)
    local t = dot(r, j)
    t:SetTexture(W().media(T().SHAPE[m.status] or "party_none"))
    if m.status == "no_addon" then t:SetVertexColor(0.6, 0.58, 0.52) else t:SetVertexColor(rgb(hex)) end
    t:ClearAllPoints(); t:SetPoint("TOPLEFT", r, "TOPLEFT", 10 + (j - 1) * (DOT + DOT_GAP), -(y + 2))
    t:Show()
    lines[#lines + 1] = "|cff" .. hex .. esc(QC().short(m.name)) .. "|r: " .. (T().SHAPE_WORDS[m.status] or "")
  end
  if #(q.share or {}) > 0 and QC().worthSharing(q) then
    local names = {}
    for _, n in ipairs(q.share) do names[#names + 1] = QC().short(n) end
    lines[#lines + 1] = "Share: " .. esc(table.concat(names, ", ")) .. " could take it"
  end
  local n = math.min(9, #(q.members or {}))
  r.dotHit:ClearAllPoints(); r.dotHit:SetPoint("TOPLEFT", r, "TOPLEFT", 8, -(y + 1))
  r.dotHit:SetWidth(math.max(DOT, n * (DOT + DOT_GAP) + 2))
  r.dotHit.lines = lines
  r.dotHit:Show()
  return y + DOT + 5
end

-- Redraws now. Called through U.refresh, which waits a moment so a burst of quest events draws once.
function U.draw(again)
  pending = false
  syncGame()
  if not U.on() then
    if f then f:Hide() end
    U.placeItems()
    return
  end
  if not f then build() end
  -- An item button shows and a fight is on: keep the layout, catch up after the fight.
  if inFight() and itemsShown() then U.drawAfterFight = true; return end
  local api = App().ctx.api
  local s = App().settings
  local list = T().rows(api)
  local channel = QC().channel(api)
  local units = channel and QC().units(api) or {}
  -- 0.6.8: zones A to Z, each zone's quests in quest log order, under a divider when there's more than one.
  local groups
  list, groups, U.shareIds, U.shareTitles = T().byZone(list)
  local zoneOf = {}
  if #groups > 1 then
    for _, g in ipairs(groups) do
      if g.rows[1] then zoneOf[g.rows[1].id] = { name = g.zone, n = #g.rows } end
    end
  end
  for _, d in ipairs(dividers) do d:Hide() end
  for _, r in ipairs(rows) do r:Hide(); r.item = nil end
  for _, r in ipairs(recRows) do r:Hide() end
  local recipes = (U.gameState == "parts") and {} or T().recipes(api)
  U.recipeCount = #T().recipes(api)
  local P = pad()
  local CW = WIDTH - 2 * P - barRoom
  local folded = s.tracker_collapsed == true
  local answered = T().anyAnswered(list)
  local heard = T().anyHeard(list)
  -- The heading: Quests N, Ask my party while no one's add-on has answered (0.6.8: the game showing a member
  -- with a quest doesn't count), Share N once someone has, and the fold button.
  header:ClearAllPoints(); header:SetPoint("TOPLEFT", P, -(P - 2))
  header:SetText("Quests" .. (#list > 0 and ("  " .. #list) or ""))
  foldButton:ClearAllPoints(); foldButton:SetPoint("TOPRIGHT", f, "TOPRIGHT", -P, -(P - 4))
  foldButton:SetText(folded and "+" or "-")
  local ask = channel ~= nil and s.tracker_party == true and not answered and #list > 0 and not folded
  askButton:SetShown(ask)
  askButton:ClearAllPoints(); askButton:SetPoint("RIGHT", foldButton, "LEFT", -4, 0)
  local sh = QC().sharing
  local nShare = #(U.shareIds or {})
  local shareOn = channel ~= nil and s.tracker_share == true and answered and nShare > 0 and sh == nil
    and not folded
  U.shareHeadShown = shareOn
  shareHead:SetShown(shareOn)
  if shareOn then
    shareHead:SetText("Share " .. nShare)
    shareHead:ClearAllPoints(); shareHead:SetPoint("RIGHT", foldButton, "LEFT", -4, 0)
  end
  headHit:ClearAllPoints(); headHit:SetPoint("TOPLEFT", f, "TOPLEFT", P, -(P - 4))
  headHit:SetPoint("RIGHT", ask and askButton or (shareOn and shareHead) or foldButton, "LEFT", -4, 0)
  -- The sharing bar, while sharing is going (from here or from Quest check).
  local barH = 0
  if sh and channel and not folded then
    barH = BAR_H + 6
    shareBar:ClearAllPoints()
    shareBar:SetPoint("TOPLEFT", f, "TOPLEFT", P, -(P + HEAD)); shareBar:SetWidth(WIDTH - 2 * P)
    shareBar.text:SetText("Sharing " .. esc(sh.zone) .. "  |cffe8e2d0" .. sh.at .. " of " .. #sh.ids .. "|r")
    local nxt = QC().nextShare()
    local took = 0
    for _, id in ipairs(sh.ids) do
      for _, st in pairs(sh.replies[id] or {}) do if st == "accepted" then took = took + 1 end end
    end
    shareBar.next2:SetText((nxt and ("Next: " .. esc(sh.titles[nxt] or ("Quest " .. nxt))) or "|cff8fd18fAll shared.|r")
      .. (took > 0 and ("  |cff8fd18f" .. took .. " accepted|r") or ""))
    shareBar.go:SetEnabled(nxt ~= nil)
    shareBar.stop:SetText(nxt and "Stop" or "Done")
    shareBar:Show()
  else
    shareBar:Hide()
  end
  U.barShown = barH > 0
  sf:ClearAllPoints(); sf:SetPoint("TOPLEFT", P, -(P + HEAD + barH)); sf:SetWidth(CW); child:SetWidth(CW)
  local y = 0
  local bottoms = {}           -- each row's bottom, to count the ones below the view
  local canMap = s.tracker_map == true and T().canMap(api)
  local canFocus = T().canFocus(api)
  local canPin = T().canTrack(api)   -- 0.6.6: always, whether or not Track this zone's quests is on
  local shareColumn = s.tracker_share == true and channel ~= nil
  local focused = T().focused(api)
  U.dividerNames = {}
  local nd = 0
  for i, q in ipairs(list) do
    local z = zoneOf[q.id]
    if z then
      nd = nd + 1
      local d = dividers[nd]
      if not d then
        d = CreateFrame("Frame", nil, child)
        d:SetHeight(DIV_H)
        d.text = font(d, "GameFontNormalSmall", 10, { 0.79, 0.64, 0.35 })
        d.text:SetPoint("LEFT", 0, 0); d.text:SetJustifyH("LEFT"); d.text:SetWordWrap(false)
        d.rule = d:CreateTexture(nil, "ARTWORK")
        d.rule:SetHeight(1); d.rule:SetColorTexture(0.79, 0.64, 0.35, 0.4)
        d.rule:SetPoint("LEFT", d.text, "RIGHT", 6, 0); d.rule:SetPoint("RIGHT", d, "RIGHT", 0, 0)
        dividers[nd] = d
      end
      d:ClearAllPoints(); d:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y); d:SetWidth(CW)
      d.text:SetText(esc(z.name):upper() .. "  |cffa89880" .. z.n .. "|r")
      d:Show()
      U.dividerNames[#U.dividerNames + 1] = z.name
      y = y + DIV_H + 2
    end
    local r = row(i)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
    r:SetWidth(CW)
    r.top = y
    r.questId, r.questTitle, r.logIndex = q.id, q.title, q.index
    r.item = s.tracker_items == true and T().questItem(api, q.index, q.complete) or nil
    -- The icons on the right, each in a fixed column from the far right: Focus, Pin, Map, Share (0.6.5).
    -- A column stays when one quest doesn't use it (no Share), so the icons line up down the list.
    local share = s.tracker_share == true and channel ~= nil and QC().worthSharing(q)
    local isFocus = focused ~= nil and focused == q.id
    local x = 0
    local function slot(btn, on, shown)
      btn:SetShown(on and shown)
      if on then
        btn:ClearAllPoints(); btn:SetPoint("TOPRIGHT", r, "TOPRIGHT", -x, 0); x = x + ICON + 4
      end
    end
    slot(r.focus, canFocus, true)
    if canFocus then r.focus:SetAlpha(isFocus and 1 or 0.35) end
    slot(r.pin, canPin, true)
    if canPin then r.pin:SetAlpha(T().isPinned(App().pins, q.id) and 1 or 0.35) end
    slot(r.map, canMap, true)
    slot(r.share, shareColumn, share)
    r.band:SetShown(isFocus); r.edge:SetShown(isFocus)
    -- The title stops before the icons and ends in "..." when it's longer; hover shows the quest popup.
    local tw = CW - x
    -- 0.6.7: the turn-in mark sits on the line under the title, so titles stay lined up.
    local markW = 0
    r.mark:Hide()
    r.title:ClearAllPoints(); r.title:SetPoint("LEFT", markW, 0)
    r.title:SetWidth(tw - markW)
    r.title:SetText(esc(T().titleText(q)))
    -- The game's difficulty colour for your level; gold when the client doesn't say.
    local dr, dg, db = T().difficulty(api, q.level, q.id)
    if dr then r.title:SetTextColor(dr, dg, db) else r.title:SetTextColor(1, 0.82, 0) end
    r.head:SetWidth(tw)
    r.head:SetScript("OnEnter", function(self) QP().hover(self, q) end)
    r.head:SetScript("OnLeave", nil)
    r.head:SetScript("OnClick", function(self, button)
      if button == "RightButton" then
        local choices = T().questMenu(api, q, share)
        U.menu(self, q.title or "", choices, function(what)
          T().questAction(api, q, what)
          U.refresh()
        end)
        return
      end
      QP().click(self, q)
    end)
    -- Objectives: the words on the left, the game's count on the right; finished ones grey.
    local h = 18
    local objs = {}
    -- A finished quest folds its objectives into Ready to turn in, as the game's tracker does.
    -- A failed quest folds them into the game's dim red Failed, as the game's tracker does (0.6.5).
    if q.complete then objs[1] = { ready = true }
    elseif q.failed then objs[1] = { failed = true }
    else for _, o in ipairs(q.objectives or {}) do objs[#objs + 1] = o end end
    for j = 1, math.max(#objs, #r.lines) do
      local words, count = objLine(r, j)
      local o = objs[j]
      words:SetShown(o ~= nil); count:SetShown(o ~= nil)
      if o then
        words:ClearAllPoints(); words:SetPoint("TOPLEFT", 10, -h); words:SetPoint("RIGHT", r, "RIGHT", -44, 0)
        count:ClearAllPoints(); count:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, -h); count:SetWidth(42)
        if o.ready then
          words:SetText("|cffffd100?|r  |cff40c040Ready to turn in|r"); count:SetText("")
        elseif o.failed then
          local c = DIM_RED_FONT_COLOR
          local hex = (c and c.GenerateHexColor) and c:GenerateHexColor() or "ffcc1919"
          words:SetText("|c" .. hex .. esc(FAILED or "Failed") .. "|r"); count:SetText("")
        else
          local label, n = T().splitCount(o)
          local grey = o.finished and "|cff9d9d9d" or ""
          words:SetText(grey .. esc(label) .. (o.finished and "|r" or ""))
          count:SetText(grey .. n .. (o.finished and "|r" or ""))
        end
        h = h + math.max(12, (tonumber(words:GetStringHeight()) or 12)) + 1
      end
    end
    -- 0.6.7: the quest's item button inside the row, at the right under the counts, as the game's is.
    r.itemY = nil
    if r.item then r.itemY = h + 2; h = h + ITEM + 4 end
    -- The party, once anyone has answered (until then Ask my party is in the heading).
    for _, t in ipairs(r.dots) do t:Hide() end
    r.party:Hide(); r.dotHit:Hide()
    if s.tracker_party and channel and heard then h = drawParty(r, q, units, s, h) end
    r:SetHeight(h)
    r:Show()
    bottoms[#bottoms + 1] = y + h
    y = y + h + 8
  end
  -- Tracked recipes, under the quests.
  recHeader:SetShown(#recipes > 0)
  if #recipes > 0 then
    if #list > 0 then y = y + 4 end
    recHeader:ClearAllPoints(); recHeader:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
    recHeader:SetText("Professions  " .. #recipes)
    y = y + 18
    for i, rc in ipairs(recipes) do
      local r = recRow(i)
      r:ClearAllPoints(); r:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y); r:SetWidth(CW)
      r.title:SetText(esc(rc.name or "Recipe"))
      r.recipe = rc
      local h = 17
      for j = 1, math.max(#rc.reagents, #r.lines) do
        local name, n = objLine(r, j)
        local g = rc.reagents[j]
        name:SetShown(g ~= nil); n:SetShown(g ~= nil)
        if g then
          local label, count = T().reagentText(g)
          local done = g.have and g.have >= g.need
          name:SetWordWrap(false)
          name:ClearAllPoints(); name:SetPoint("TOPLEFT", 10, -h); name:SetPoint("RIGHT", r, "RIGHT", -44, 0)
          n:ClearAllPoints(); n:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, -h); n:SetWidth(42)
          name:SetText((done and "|cff9d9d9d" or "") .. esc(label) .. (done and "|r" or ""))
          n:SetText((done and "|cff9d9d9d" or "") .. count .. (done and "|r" or ""))
          h = h + 13
        end
      end
      r:SetHeight(h)
      r:Show()
      bottoms[#bottoms + 1] = y + h
      y = y + h + 8
    end
  end
  local content = math.max(10, y - 8)
  place()
  -- The height limit: past it the list scrolls with the mouse wheel while the pointer is over it.
  local screen = UIParent and UIParent.GetHeight and tonumber(UIParent:GetHeight()) or 768
  local top = f.GetTop and f:GetTop()
  local maxView = T().heightLimit(s.tracker_height, top, screen, BOTTOM_GAP) - (P + HEAD + barH) - P - 14
  local view = math.max(40, math.min(content, maxView))
  -- Room for the scroll bar only when the list is taller than the view, so the right edge matches the left.
  local room = (not folded and content > maxView) and BAR_ROOM or 0
  if room ~= barRoom and not again then
    barRoom = room
    return U.draw(true)
  end
  sf:SetHeight(view)
  sf.setContentHeight(content)
  local off = tonumber(sf:GetVerticalScroll()) or 0
  local cut = 0
  for _, bottom in ipairs(bottoms) do if bottom > off + view + 1 then cut = cut + 1 end end
  local extra = 0
  more:SetShown(cut > 0 and not folded)
  if cut > 0 and not folded then
    more:ClearAllPoints(); more:SetPoint("TOPLEFT", sf, "BOTTOMLEFT", 0, -3); more:SetPoint("RIGHT", sf, "RIGHT", 0, 0)
    more:SetText(cut .. " more, scroll here")
    extra = 14
  end
  sf:SetShown(not folded)
  if folded then f:SetHeight(P + HEAD + P - 6)
  else f:SetHeight(math.max(30, (P + HEAD + barH) + view + extra + P)) end
  paintBackground()
  f:SetShown(#list > 0 or #recipes > 0)
  U.placeItems()
  U.settle(top)
end

-- 0.6.10: after a reload the game's tracker (which ours is placed against) can still be moving into place
-- when we measure, so "To the screen's bottom" came out one row tall. If our top has moved since we
-- measured it, draw again (a few times at most), and draw again whenever the game moves its tracker.
local settles = 0
function U.settle(measured)
  local now = tonumber(f and f.GetTop and f:GetTop())
  measured = tonumber(measured)
  if measured and now and math.abs(now - measured) > 2 and settles < 3 then
    settles = settles + 1
    U.refresh()
  else
    settles = 0
  end
end

local watching = false
function U.watchGameTracker()
  local g = gameTracker()
  if watching or not g or not _G.hooksecurefunc then return end
  watching = true
  local last
  _G.hooksecurefunc(g, "SetPoint", function()
    local t = tonumber(g.GetTop and g:GetTop())
    if t ~= last then
      last = t
      if U.on() then U.refresh() end
    end
  end)
end

function U.refresh()
  if not U.on() then
    if f and f:IsShown() then f:Hide() end
    syncGame()
    U.placeItems()
    return
  end
  if pending then return end
  pending = true
  local t = App().api.C_Timer
  if t and t.After then t.After(0.2, U.draw) else U.draw() end
end

-- The settings may have changed (or the add-on loaded): put the game's tracker right, and redraw.
function U.apply()
  U.watchGameTracker()
  syncGame()
  U.applied = U.on()
  U.refresh()
  if not U.on() and f then f:Hide() end
  -- 0.6.8: only turning Track this zone's quests on (or loading with it on) runs it here, not any other
  -- setting change; zone changes run it from init.lua.
  local zoneOn = (App().settings or {}).tracker_zone == true
  if zoneOn and not U.zoneWas then U.zoneSoon(false) end
  U.zoneWas = zoneOn
end

-- After a fight: finish a swap or a redraw that had to wait.
function U.afterFight()
  if U.afterCombat then U.afterCombat = false; syncGame() end
  if U.drawAfterFight then U.drawAfterFight = false; U.refresh() end
  if U.zoneAfterFight then local only = U.zoneAfterFight; U.zoneAfterFight = false; U.zoneNow(only == "add") end
end

-- 0.6.5 Track this zone's quests. A zone change tracks the quests under this zone's log heading and untracks
-- the rest, keeping your focused and pinned quests. A new quest is only added (never untracking others) when
-- it's under that heading. Never in a fight: it waits for the fight to end.
function U.zoneNow(addOnly)
  local api = App().api
  local s = App().settings or {}
  if s.tracker_zone ~= true or not T().canZone(api) then return end
  if inFight() then U.zoneAfterFight = addOnly and (U.zoneAfterFight or "add") or "full"; return end
  local inLog = {}
  for _, q in ipairs(T().logList(api)) do inLog[q.id] = true end
  T().prunePins(App().pins, inLog)
  local plan = T().zonePlan(api, App().pins, T().focused(api))
  if addOnly then plan.remove = {} end
  local added, removed = T().applyPlan(api, plan)
  if added + removed == 0 then return end
  if not addOnly then
    local zone = T().zoneName(api)
    local kept = {}
    if plan.kept_focus > 0 then kept[#kept + 1] = "your focused quest" end
    local pins = plan.kept_pins
    if pins > 0 then kept[#kept + 1] = pins .. (pins == 1 and " pinned quest" or " pinned quests") end
    App().print(((zone and zone ~= "") and (zone .. ": ") or "")
      .. "tracking " .. added .. " more, untracked " .. removed
      .. "." .. (#kept > 0 and (" Kept " .. table.concat(kept, " and ") .. ".") or ""))
  end
  U.refresh()
end

-- The zone or the log changed: wait a moment so the game's map and log have caught up.
function U.zoneSoon(addOnly)
  local s = App().settings or {}
  if s.tracker_zone ~= true then return end
  local t = App().api.C_Timer
  if t and t.After then t.After(1, function() U.zoneNow(addOnly) end) else U.zoneNow(addOnly) end
end

return U
