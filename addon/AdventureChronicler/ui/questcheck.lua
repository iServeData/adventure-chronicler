-- Adventure Chronicler: the Quest check window (0.4.0). Top: "Have I done it?" for your own character.
-- Below: Party quests, the quests in your log with each group member's answer after you press
-- Ask my party. The logic is in core/questcheck.lua; this file only draws it.
local _, ns = ...
ns = ns or {}
ns.ui = ns.ui or {}

local U = {}
ns.ui.questcheck = U

local f, input, results, askButton, askNote, scroll, body, empty
local rows = {}
local ROW_H = 46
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

local function row(i)
  if rows[i] then return rows[i] end
  local r = CreateFrame("Frame", nil, body)
  r:SetHeight(ROW_H - 4)
  r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
  r:SetPoint("RIGHT", body, "RIGHT", 0, 0)
  r.title = W().text(r, "body", 13, W().GOLD)
  r.title:SetPoint("TOPLEFT", 0, -2); r.title:SetPoint("RIGHT", 0, 0)
  r.title:SetJustifyH("LEFT"); r.title:SetWordWrap(false)
  r.who = W().text(r, "body", 12, W().CREAM)
  r.who:SetPoint("TOPLEFT", r.title, "BOTTOMLEFT", 0, -3); r.who:SetPoint("RIGHT", 0, 0)
  r.who:SetJustifyH("LEFT")
  rows[i] = r
  return r
end

local function refresh()
  if not f or not f:IsShown() then return end
  local api = App().ctx.api
  local list, members = QC().rows(api)
  for _, r in ipairs(rows) do r:Hide() end
  for i, q in ipairs(list) do
    local r = row(i)
    r.title:SetText(q.title .. "  |cffa89880" .. q.id .. "|r")
    local bits = {}
    for _, m in ipairs(q.members) do
      bits[#bits + 1] = "|cff" .. COLOUR[m.status] .. m.name .. ": " .. QC().LABEL[m.status] .. "|r"
    end
    local line = #bits > 0 and table.concat(bits, "   ") or "|cffa89880No one else in your group.|r"
    if #q.share > 0 then line = line .. "\n|cff8fd18fCould share with " .. table.concat(q.share, ", ") .. "|r" end
    r.who:SetText(line)
    r:Show()
  end
  empty:SetShown(#list == 0)
  scroll.setContentHeight(#list * ROW_H)
  local channel = QC().channel(api)
  askButton:SetEnabled(channel ~= nil and #list > 0)
  if not channel then askNote:SetText("Join a party to ask.")
  elseif not QC().asked then
    askNote:SetText(#members .. " in your group. Has it shows by itself for members near you; for Done and Not "
      .. "done, press Ask my party (they need Adventure Chronicler).")
  else
    local n = 0
    for _ in pairs(QC().answers) do n = n + 1 end
    askNote:SetText(string.format("%d of %d answered. Only members with Adventure Chronicler can answer.", n,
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
                     unsupported = "This game client can't send add-on messages." })[why] or "Couldn't ask.")
    end
    refresh()
  end, "gold", 26)
  askButton:SetPoint("TOPRIGHT", -18, -178)
  askNote = W().text(f, "body", 11, W().MUTED)
  askNote:SetPoint("TOPLEFT", 20, -208); askNote:SetPoint("RIGHT", -20, 0)
  askNote:SetJustifyH("LEFT")
  scroll, body = W().scroll(f, 490, 196)
  empty = W().text(f, "body", 12, W().MUTED)
  empty:SetPoint("TOPLEFT", 20, -244)
  empty:SetText("Your quest log is empty.")
  local note = W().text(f, "body", 11, W().MUTED)
  note:SetPoint("BOTTOMLEFT", 20, 48); note:SetPoint("RIGHT", -20, 0)
  note:SetJustifyH("LEFT")
  note:SetText("Not done doesn't mean they can take it: level, class and earlier quests still apply. "
    .. "Answers aren't saved and nothing is shared for you.")
  -- The list fills the space between the party heading and this note, so the note never covers it.
  scroll:ClearAllPoints()
  scroll:SetPoint("TOPLEFT", 20, -238)
  scroll:SetPoint("RIGHT", f, "RIGHT", -34, 0)
  scroll:SetPoint("BOTTOM", note, "TOP", 0, 12)
  scroll:SetScript("OnSizeChanged", function(self, w)
    body:SetWidth(tonumber(w) or 490)
    refresh()
  end)
  local grip = CreateFrame("Button", nil, f)
  grip:SetSize(16, 16)
  grip:SetPoint("BOTTOMRIGHT", -3, 3)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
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

return U
