-- Adventure Chronicler: the quest popup (0.4.5). Hovering a quest in the Quest check window shows its
-- details laid out like the game's own quest details on the map: title, objectives, description and
-- rewards, on the game's parchment. The parchment and text colours follow the game's Quest Text
-- Contrast setting (Options, Accessibility). Reward items are cards; hovering one shows the game's
-- item tooltip with its compare. Like the website's popups, a click keeps it open, and so does
-- resting on the quest for the time set in Options (Windows). Escape, its X or a click elsewhere
-- closes a kept popup. Nothing here is saved or recorded.
local _, ns = ...
ns = ns or {}
ns.ui = ns.ui or {}

local U = {}
ns.ui.questpopup = U

local WIDTH, PAD, CARD_W, CARD_H = 340, 18, 146, 40
local GRACE = 0.25   -- seconds the pointer can be off the quest and popup before an open popup closes

local function W() return ns.ui.widgets end
local function App() return ns.App end
local function QC() return ns.questcheck end
local function P() return ns.ui.details end

local f, content, bar, closeX, hint
local texts, cards = {}, {}
local edges = {}
U.state = { pinned = false, held = 0, away = 0, anchor = nil, data = nil }

-- ----------------------------------------------------------------- the game's look

-- The Quest Text Contrast presets (the questTextContrast setting, 0 to 4), for clients without the
-- game's own helper: background and text colours close to the game's.
U.PRESETS = {
  [0] = { name = "Default", bg = { 0.87, 0.78, 0.60 }, light = false },
  [1] = { name = "Brown", bg = { 0.55, 0.42, 0.28 }, light = false },
  [2] = { name = "White", bg = { 0.96, 0.94, 0.89 }, light = false },
  [3] = { name = "Grey", bg = { 0.62, 0.62, 0.62 }, light = false },
  [4] = { name = "Black", bg = { 0.06, 0.05, 0.04 }, light = true },
}
local INK = { text = { 0.18, 0.12, 0.06 }, title = { 0, 0, 0 } }
local PALE = { text = { 0.93, 0.89, 0.80 }, title = { 1, 0.82, 0 } }

local function colour(t, fallback)
  if type(t) == "table" and tonumber(t[1] or t.r) then
    return { tonumber(t[1] or t.r), tonumber(t[2] or t.g), tonumber(t[3] or t.b) }
  end
  return fallback
end

-- What the popup should look like now: { mode, light, atlas, bg, text, title }.
function U.look(api)
  api = api or _G
  local mode = 0
  local getCVar = (api.C_CVar and api.C_CVar.GetCVar) or api.GetCVar
  if getCVar then
    local ok, v = pcall(getCVar, "questTextContrast")
    mode = ok and tonumber(v) or 0
  end
  local preset = U.PRESETS[mode] or U.PRESETS[0]
  local light, atlas = preset.light, nil
  local Q = api.QuestTextContrast
  if type(Q) == "table" then
    if Q.UseLightText then
      local ok, v = pcall(Q.UseLightText)
      if ok and v ~= nil then light = v == true end
    end
    if Q.GetDefaultBackgroundAtlas then
      local ok, v = pcall(Q.GetDefaultBackgroundAtlas)
      if ok and type(v) == "string" and v ~= "" then atlas = v end
    end
  end
  local base = light and PALE or INK
  local textC, titleC = base.text, base.title
  if api.GetMaterialTextColors then
    local ok, t, ti = pcall(api.GetMaterialTextColors, light and "Stone" or "Parchment")
    if ok then textC, titleC = colour(t, textC), colour(ti, titleC) end
  end
  return { mode = U.PRESETS[mode] and mode or 0, light = light, atlas = atlas, bg = preset.bg,
           text = textC, title = titleC }
end

-- The item card's plate: { r, g, b, alpha, edge r, g, b }. Dark brown on the light presets, a little
-- lighter than the background on Black.
function U.plate(look)
  if look.light then return { 0.16, 0.14, 0.11, 0.95, 0.42, 0.34, 0.20 } end
  return { 0.13, 0.09, 0.05, 0.88, 0.36, 0.25, 0.12 }
end

-- ----------------------------------------------------------------- building

local function edge(layer)
  local t = f:CreateTexture(nil, layer or "BORDER")
  edges[#edges + 1] = t
  return t
end

local function fontText(face, size, object)
  local fs = W().text(content, face, size)
  if object and _G[object] and fs.SetFontObject then pcall(fs.SetFontObject, fs, _G[object]) end
  fs:SetJustifyH("LEFT")
  fs:SetWidth(WIDTH - PAD * 2)
  return fs
end

local function text(i, face, size, object)
  if texts[i] then return texts[i] end
  texts[i] = fontText(face, size, object)
  return texts[i]
end

local function itemIcon(id)
  if not id then return nil end
  local C = _G.C_Item
  for _, fn in ipairs({ C and C.GetItemIconByID, _G.GetItemIcon }) do
    local ok, v = pcall(fn, id)
    if ok and v then return v end
  end
  return "Interface\\Icons\\INV_Misc_QuestionMark"
end

local function quality(id)
  local r = ns.ui.review
  return id and r and r.qualityOf and r.qualityOf(id) or nil
end

local function card(i)
  if cards[i] then return cards[i] end
  local c = CreateFrame("Button", nil, content)
  c:SetSize(CARD_W, CARD_H)
  c.edge = c:CreateTexture(nil, "BACKGROUND", nil, 1)
  c.edge:SetAllPoints()
  c.back = c:CreateTexture(nil, "BACKGROUND", nil, 2)
  c.back:SetPoint("TOPLEFT", 1, -1); c.back:SetPoint("BOTTOMRIGHT", -1, 1)
  c.icon = c:CreateTexture(nil, "ARTWORK")
  c.icon:SetSize(36, 36); c.icon:SetPoint("LEFT", 2, 0)
  c.count = c:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
  c.count:SetPoint("BOTTOMRIGHT", c.icon, "BOTTOMRIGHT", -2, 2)
  c.name = W().text(c, "body", 12)
  c.name:SetPoint("LEFT", c.icon, "RIGHT", 6, 0); c.name:SetPoint("RIGHT", -4, 0)
  c.name:SetJustifyH("LEFT")
  if c.name.SetMaxLines then c.name:SetMaxLines(2) end
  c:SetScript("OnEnter", function(self)
    if not self.item then return end
    P().showItem(self, self.item)
    -- The map's quest rewards show the compare with what you have equipped; so does this.
    if _G.GameTooltip_ShowCompareItem then pcall(_G.GameTooltip_ShowCompareItem, _G.GameTooltip) end
  end)
  c:SetScript("OnLeave", function() P().hideTooltip() end)
  c:SetScript("OnClick", function(self)
    if self.item and P().shiftDown() then P().link({ item = self.item }) end
  end)
  cards[i] = c
  return c
end

local function paint(look)
  if not f then return end
  f.bg:SetColorTexture(look.bg[1], look.bg[2], look.bg[3], 1)
  local shown = false
  if look.atlas and f.art.SetAtlas then
    local ok = pcall(f.art.SetAtlas, f.art, look.atlas)
    shown = ok
  end
  f.art:SetShown(shown)
  local e = U.state.pinned and W().GOLD or (look.light and { 0.35, 0.30, 0.22 } or { 0.36, 0.25, 0.12 })
  for _, t in ipairs(edges) do t:SetColorTexture(e[1], e[2], e[3], U.state.pinned and 1 or 0.9) end
  f.look = look
end

local function build()
  f = CreateFrame("Frame", "AdventureChroniclerQuestPopup", UIParent)
  f:SetSize(WIDTH, 200)
  f:SetFrameStrata("DIALOG")
  f:SetToplevel(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  -- 0.4.8: a kept popup can be dragged anywhere; it goes back beside the quest next time it opens.
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) if U.state.pinned then self:StartMoving() end end)
  f:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    if self.SetUserPlaced then self:SetUserPlaced(false) end
  end)
  f:Hide()
  f.bg = f:CreateTexture(nil, "BACKGROUND", nil, -8)
  f.bg:SetAllPoints()
  f.art = f:CreateTexture(nil, "BACKGROUND", nil, -7)   -- the game's parchment, when it has one
  f.art:SetAllPoints()
  local top, bottom, left, right = edge(), edge(), edge(), edge()
  top:SetPoint("TOPLEFT"); top:SetPoint("TOPRIGHT"); top:SetHeight(2)
  bottom:SetPoint("BOTTOMLEFT"); bottom:SetPoint("BOTTOMRIGHT"); bottom:SetHeight(2)
  left:SetPoint("TOPLEFT"); left:SetPoint("BOTTOMLEFT"); left:SetWidth(2)
  right:SetPoint("TOPRIGHT"); right:SetPoint("BOTTOMRIGHT"); right:SetWidth(2)
  content = CreateFrame("Frame", nil, f)
  content:SetPoint("TOPLEFT", PAD, -PAD); content:SetPoint("BOTTOMRIGHT", -PAD, PAD)
  closeX = W().deleteButton(f)
  closeX:SetPoint("TOPRIGHT", -6, -6)
  closeX:SetScript("OnClick", function() U.close() end)
  closeX:Hide()
  hint = fontText("body", 10)
  bar = f:CreateTexture(nil, "OVERLAY")
  bar:SetColorTexture(W().GOLD[1], W().GOLD[2], W().GOLD[3], 0.9)
  bar:SetPoint("BOTTOMLEFT", 2, 2); bar:SetHeight(3); bar:SetWidth(1)
  bar:Hide()
  if _G.UISpecialFrames then table.insert(_G.UISpecialFrames, "AdventureChroniclerQuestPopup") end
  f:SetScript("OnUpdate", function(_, dt) U.tick(dt) end)
  f:SetScript("OnHide", function()
    if f.StopMovingOrSizing then f:StopMovingOrSizing() end
    U.state.pinned, U.state.anchor, U.state.data = false, nil, nil
    P().hideTooltip()
  end)
  f:RegisterEvent("CVAR_UPDATE")
  if f.RegisterEvent then pcall(f.RegisterEvent, f, "GLOBAL_MOUSE_DOWN") end
  f:SetScript("OnEvent", function(_, event)
    if event == "CVAR_UPDATE" then
      if f:IsShown() then paint(U.look(App().ctx.api)) end
    elseif event == "GLOBAL_MOUSE_DOWN" then
      -- A click anywhere else closes a kept popup, as on the website.
      local a = U.state.anchor
      if U.state.pinned and f:IsShown() and not f:IsMouseOver() and not (a and a:IsMouseOver()) then U.close() end
    end
  end)
end

-- ----------------------------------------------------------------- filling in

local function esc(s) return (tostring(s or ""):gsub("|", "||")) end

local function lay(items, y, look, start)
  local i = start
  for j, it in ipairs(items) do
    local c = card(i)
    c.item = it
    c:ClearAllPoints()
    c:SetPoint("TOPLEFT", ((j - 1) % 2) * (CARD_W + 12), -(y + math.floor((j - 1) / 2) * (CARD_H + 6)))
    -- A dark plate behind each item, like the game's own quest rewards, so the quality colours read on
    -- light parchment too (0.4.6: a faint tint was too light).
    local plate = U.plate(look)
    c.back:SetColorTexture(plate[1], plate[2], plate[3], plate[4])
    c.edge:SetColorTexture(plate[5], plate[6], plate[7], 0.9)
    c.icon:SetTexture(itemIcon(it.item_id))
    c.count:SetText((it.count or 1) > 1 and tostring(it.count) or "")
    local q = quality(it.item_id)
    local qc = q and ns.options.QUALITY_COLOUR[q] or "f2e6c9"
    c.name:SetText("|cff" .. qc .. esc(it.name or ("Item " .. tostring(it.item_id))) .. "|r")
    c:Show()
    i = i + 1
  end
  local rows = math.ceil(#items / 2)
  return y + rows * (CARD_H + 6), i
end

-- Fills the popup with a quest's details. Returns the lines shown (for the load test).
function U.fill(d, look)
  for _, t in ipairs(texts) do t:Hide() end
  for _, c in ipairs(cards) do c:Hide(); c.item = nil end
  local y, n, out = 0, 0, {}
  local function put(str, kind)
    n = n + 1
    local t = kind == "title" and text(n, "title", 18, "QuestTitleFont")
      or kind == "head" and text(n, "title", 15, "QuestTitleFont") or text(n, "body", 12, "QuestFont")
    local c = (kind == "title" or kind == "head") and look.title or look.text
    t:SetTextColor(c[1], c[2], c[3])
    t:ClearAllPoints(); t:SetPoint("TOPLEFT", 0, -y)
    t:SetText(str)
    t:Show()
    y = y + (tonumber(t:GetStringHeight()) or 14) + (kind == "title" and 10 or kind == "head" and 6 or 8)
    out[#out + 1] = str
  end
  put(esc(d.title or ("Quest " .. tostring(d.id))), "title")
  if d.summary then put(esc(d.summary)) end
  for _, o in ipairs(d.objectives or {}) do
    if o.text then
      local c = o.finished and "|cff808080" or ""
      put(c .. "- " .. esc(o.text) .. (o.finished and "|r" or ""))
    end
  end
  if d.description then put("Description", "head"); put(esc(d.description)) end
  if d.recorded and not d.summary and not d.description and #(d.objectives or {}) == 0 and d.level then
    put("Level " .. tostring(d.level))
  end
  local start = 1
  if #d.choices > 0 or #d.always > 0 or d.xp > 0 or d.money > 0 then
    put("Rewards", "head")
    if #d.choices > 0 then
      put(#d.choices == 1 and "You will receive:" or "You will be able to choose one of these rewards:")
      y, start = lay(d.choices, y, look, start)
      y = y + 4
      for _, it in ipairs(d.choices) do out[#out + 1] = "[" .. tostring(it.name) .. "]" end
    end
    if #d.always > 0 or d.xp > 0 or d.money > 0 then
      put(#d.choices > 0 and "You will also receive:" or "You will receive:")
      if #d.always > 0 then
        y = lay(d.always, y, look, start) + 4
        for _, it in ipairs(d.always) do out[#out + 1] = "[" .. tostring(it.name) .. "]" end
      end
      if d.money > 0 then
        local coins = _G.GetCoinTextureString and select(2, pcall(_G.GetCoinTextureString, d.money))
        put(type(coins) == "string" and coins or QC().moneyText(d.money))
      end
      if d.xp > 0 then put("Experience: " .. QC().thousands(d.xp)) end
    end
  end
  hint:ClearAllPoints(); hint:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(y + 2))
  local m = look.light and { 0.66, 0.60, 0.50 } or { 0.36, 0.28, 0.18 }
  hint:SetTextColor(m[1], m[2], m[3])
  local from = d.recorded and (U.FROM_RECORD .. " ") or ""
  hint:SetText(from .. (U.state.pinned
    and "Drag to move it. Escape, X or a click elsewhere closes it. Shift-click an item to link it."
    or "Click the quest to keep this open. Shift-click an item to link it."))
  hint:Show()
  y = y + (tonumber(hint:GetStringHeight()) or 12) + 4
  f:SetHeight(math.min(y + PAD * 2, 900))
  return out
end

local function setPinned(on)
  U.state.pinned = on
  closeX:SetShown(on)
  bar:Hide()
  if f.look then paint(f.look) end
  if U.state.data then U.fill(U.state.data, f.look) end
end

-- ----------------------------------------------------------------- showing

local function hold() return ns.options.holdSeconds(App().settings.popup_hold_seconds) end

U.FROM_RECORD = "Not in your quest log now: this is what the session recorded."

-- q = a Quest check row: { id, title, index, ... }, or { id, data } with the details already worked out
-- (the review window's quests that aren't in your log, from what was recorded).
function U.show(anchor, q, pinned)
  if not q or not q.id then return end
  if not f then build() end
  local d = q.data or QC().details(App().ctx.api, q.id, q.index, q.title)
  if not d then return end
  U.state.anchor, U.state.data, U.state.held, U.state.away = anchor, d, 0, 0
  U.state.pinned = pinned == true
  local look = U.look(App().ctx.api)
  paint(look)
  closeX:SetShown(U.state.pinned)
  local lines = U.fill(d, look)
  f:ClearAllPoints()
  -- Beside the quest, on whichever side has room.
  local right = anchor.GetRight and tonumber(anchor:GetRight())
  local screen = UIParent.GetRight and tonumber(UIParent:GetRight())
  if right and screen and right + 14 + WIDTH > screen then
    f:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -14, 10)
  else
    f:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 14, 10)
  end
  bar:SetWidth(1); bar:SetShown(not U.state.pinned and hold() > 0)
  f:Show(); f:Raise()
  return lines
end

-- The quest title's hover: shows it (a kept popup for another quest stays until this one is kept).
function U.hover(anchor, q)
  if U.state.pinned and f and f:IsShown() then return end
  U.show(anchor, q, false)
end

-- The quest title's click: keeps it open, or closes it if it's already kept.
function U.click(anchor, q)
  if f and f:IsShown() and U.state.pinned and U.state.data and U.state.data.id == q.id then U.close() return end
  if f and f:IsShown() and U.state.data and U.state.data.id == q.id then setPinned(true) return end
  U.show(anchor, q, true)
end

function U.close() if f then f:Hide() end end

-- Each frame: an open popup closes when the pointer is off both the quest and the popup for a moment,
-- and is kept once the pointer has rested on them for the hold time.
function U.tick(dt)
  if not f or not f:IsShown() then return end
  local a = U.state.anchor
  -- The window the quest was in closed: so does its popup, kept or not.
  if a and a.IsVisible and a:IsVisible() == false then U.close() return end
  if U.state.pinned then return end
  local over = f:IsMouseOver() or (a and a:IsMouseOver())
  if not over then
    U.state.away = U.state.away + (dt or 0)
    if U.state.away >= GRACE then U.close() end
    return
  end
  U.state.away = 0
  local h = hold()
  if h <= 0 then return end
  U.state.held = U.state.held + (dt or 0)
  bar:SetWidth(math.max(1, math.min(1, U.state.held / h) * (WIDTH - 4)))
  if U.state.held >= h then setPinned(true) end
end

function U.isShown() return f ~= nil and f:IsShown() == true end
function U.isPinned() return U.isShown() and U.state.pinned end
function U.frame() return f end

return U
