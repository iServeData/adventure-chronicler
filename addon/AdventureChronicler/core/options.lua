-- Adventure Chronicler: the settings shown in the Options tab, grouped into categories (A-Z). Pure data
-- and helpers so they can be tested; the window in ui/settings.lua draws them. Every setting here can
-- also be changed in chat with /ac set.
local _, ns = ...
ns = ns or {}

local O = {}
ns.options = O

O.CATEGORIES = { "Export", "Loot", "Minimap", "Privacy", "Quest tracker", "Recording", "Windows" }

-- kind = "check" (default), "quality" (the minimum quality list), "hold" (seconds before a popup stays) or
-- "alpha" (how strong the quest tracker's background is, 0.6.0), and since 0.6.1 "pick" (a list from
-- ns.tracker[choices]), "colours" (the party colour swatches, keys) and "button" (Reset sets key back).
O.LIST = {
  { cat = "Export", key = "include_class_level", label = "Put my class and level in exports",
    help = "Not identifying on their own." },
  { cat = "Loot", key = "record_personal_loot", label = "Record my loot windows",
    help = "Off unless you turn it on. Seeing loot isn't receiving it; entries say \"seen\"." },
  { cat = "Loot", key = "loot_min_quality", kind = "quality", label = "Record items of quality",
    help = "Lower-quality items in a loot window are left out of the log. Quest items follow their own box." },
  { cat = "Loot", key = "loot_skip_quest", label = "Leave out quest items" },
  { cat = "Loot", key = "loot_skip_trade", label = "Leave out trade goods (cloth, leather, herbs, ore)" },
  { cat = "Loot", key = "loot_skip_junk", label = "Leave out junk you sell to vendors",
    help = "Grey (Poor quality) items." },
  { cat = "Minimap", key = "minimap_button", label = "Show the compass button on the minimap" },
  { cat = "Privacy", key = "include_identity", label = "Put my character name and realm in exports",
    help = "Off unless you turn it on." },
  { cat = "Privacy", key = "party_quest_answers", label = "Answer my party's quest checks",
    help = "Only done, in my log or not done for the quests they ask about. Never saved." },
  { cat = "Privacy", key = "party_quest_ask_first", label = "Ask me before answering someone new",
    help = "Once per party member each time you log in." },
  { cat = "Privacy", key = "party_share_notice", label = "Tell me when a party member shares several quests",
    help = "A notice with Review them, to accept or decline them one at a time." },
  { cat = "Quest tracker", key = "tracker_enabled", label = "Use Adventure Chronicler's quest tracker",
    help = "Off unless you turn it on. It takes the game's tracker's place, see-through like it; off shows the "
      .. "game's again." },
  { cat = "Quest tracker", key = "tracker_background", label = "Show a background behind it" },
  { cat = "Quest tracker", key = "tracker_bg_alpha", kind = "alpha", label = "Background strength",
    help = "Only with the background on." },
  { cat = "Quest tracker", key = "tracker_party", label = "Show my party's answers under each quest",
    help = "What Quest check already has; nothing extra is sent." },
  { cat = "Quest tracker", key = "tracker_party_style", kind = "pick", choices = "PARTY_STYLES",
    label = "Show my party as",
    help = "Circles: full has it, shaded done, dotted ring not done, plain ring no answer. Hover for names." },
  { cat = "Quest tracker", key = "tracker_colour1", keys = { "tracker_colour1", "tracker_colour2",
    "tracker_colour3", "tracker_colour4" }, kind = "colours", label = "Party colours",
    help = "In group order; click one to change it, shift-click to go back. By position, so no names are saved." },
  { cat = "Quest tracker", key = "tracker_share", label = "Show Share where it helps" },
  { cat = "Quest tracker", key = "tracker_map", label = "Show the map button",
    help = "Opens the map on that quest." },
  { cat = "Quest tracker", key = "tracker_items", label = "Show quest item buttons",
    help = "A quest's usable item beside it, as in the game's tracker. Red when out of range." },
  { cat = "Quest tracker", key = "tracker_height", kind = "pick", choices = "HEIGHT_CHOICES",
    label = "Tallest it gets", help = "Past this the mouse wheel scrolls it while the pointer is over it." },
  { cat = "Quest tracker", key = "tracker_recipes", kind = "pick", choices = "RECIPE_CHOICES",
    label = "Tracked professions",
    help = "Recipes you track: shown in ours with reagent counts, or kept in the game's tracker." },
  { cat = "Quest tracker", key = "tracker_zone", label = "Track this zone's quests",
    help = "When you enter a zone its quests are tracked and the rest untracked. Your focused and pinned quests "
      .. "stay. This zone's quests are the ones under its heading in your quest log." },
  { cat = "Quest tracker", key = "tracker_pos", kind = "button", button = "Reset",
    label = "Shift-drag the Quests heading to move it", help = "Reset puts it back where the game's was." },
  { cat = "Recording", key = "prompt_on_instance", label = "Ask to start when I enter a dungeon or raid",
    help = "It only asks; it never starts on its own." },
  { cat = "Recording", key = "record_pvp", label = "Record battlegrounds and my deaths" },
  { cat = "Recording", key = "record_quest_text", label = "Keep the quest giver's full text",
    help = "Objectives are always kept." },
  { cat = "Windows", key = "indicator_buttons", label = "Show the small buttons on the mini recorder" },
  { cat = "Windows", key = "popup_hold_seconds", kind = "hold", label = "Keep quest popups open after",
    help = "Or click the quest. Escape, X or a click elsewhere closes it." },
  { cat = "Windows", key = "whats_new_on_update", label = "Show What's new once after an update",
    help = "Help, What's new opens it any time." },
}

-- What each category's footnote says.
O.NOTES = {
  ["Quest tracker"] = "It shows the quests on the game's watch list. Track in Quest check adds a quest or takes it "
    .. "off; the game's limit on watched quests still applies.",
  Loot = "These only change what's recorded from now on. Nothing already in your log is removed; use the "
    .. "review window's Filter to hide entries instead. Quality and item type come from the game's own item "
    .. "data on your computer; an item whose type the game doesn't say is kept.",
}

-- Item quality names, lowest first, as the game numbers them, with the colours the game uses.
O.QUALITY = { [0] = "Poor", [1] = "Common", [2] = "Uncommon", [3] = "Rare", [4] = "Epic", [5] = "Legendary" }
O.QUALITY_COLOUR = { [0] = "9d9d9d", [1] = "ffffff", [2] = "1eff00", [3] = "0070dd", [4] = "a335ee",
                     [5] = "ff8000" }
O.MIN_QUALITY_CHOICES = { 0, 1, 2, 3, 4 }

function O.qualityChoiceLabel(q, plain)
  q = tonumber(q) or 0
  if q <= 0 then return "All qualities" end
  local name = O.QUALITY[q] or tostring(q)
  if not plain then name = "|cff" .. (O.QUALITY_COLOUR[q] or "ffffff") .. name .. "|r" end
  return name .. (q >= 4 and " only" or " and better")
end

-- How long the pointer rests on a quest before its popup stays open (0.4.5), like the website's.
O.HOLD_CHOICES = { 0, 0.5, 1, 1.5, 2, 3, 5 }

function O.holdChoiceLabel(v)
  v = tonumber(v) or 0
  if v <= 0 then return "Only when I click" end
  return "After " .. tostring(v):gsub("%.0$", "") .. (v == 1 and " second" or " seconds")
end

-- The setting as a number the popup can use: one of the choices, else the default (1 second).
function O.holdSeconds(v)
  v = tonumber(v)
  for _, c in ipairs(O.HOLD_CHOICES) do if v == c then return c end end
  return 1
end

function O.inCategory(cat)
  local out = {}
  for _, o in ipairs(O.LIST) do if o.cat == cat then out[#out + 1] = o end end
  return out
end

-- Settings whose category, label or explanation contain the text (any case). "" finds nothing.
function O.search(text)
  text = (text or ""):lower():match("^%s*(.-)%s*$")
  if text == "" then return {} end
  local out = {}
  for _, o in ipairs(O.LIST) do
    local hay = (o.cat .. " " .. o.label .. " " .. (o.help or "")):lower()
    if hay:find(text, 1, true) then out[#out + 1] = o end
  end
  return out
end

-- Puts the given settings back to their defaults.
function O.reset(settings, defaults, list)
  for _, o in ipairs(list) do
    for _, k in ipairs(o.keys or { o.key }) do settings[k] = defaults[k] end
  end
end

return O
