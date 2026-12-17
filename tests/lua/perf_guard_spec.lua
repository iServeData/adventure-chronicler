-- 0.6.11: guards for game performance and safety. These read the add-on's source; they don't run the game.
-- A new per-frame handler, a busy game feed or a way to run outside code fails here until it is looked at.
local ROOT = "addon/AdventureChronicler/"

local function files()
  local out = {}
  for line in io.lines(ROOT .. "AdventureChronicler.toc") do
    local f = line:match("^([%w_\\/]+%.lua)%s*$")
    if f then out[#out + 1] = (f:gsub("\\", "/")) end
  end
  out[#out + 1] = "init.lua"
  return out
end

local function read(f)
  local h = assert(io.open(ROOT .. f, "r"))
  local s = h:read("*a"); h:close()
  return s
end

-- Every per-frame handler we have, and why it's cheap. Each runs only while its frame is shown.
local ON_UPDATE = {
  ["ui/tracker.lua"] = 1,     -- quest item range colour, five times a second
  ["ui/minimap.lua"] = 2,     -- only while the minimap button is being dragged (set on drag start, cleared on stop)
  ["ui/recorder.lua"] = 1,    -- recorder window, once a second
  ["ui/indicator.lua"] = 1,   -- mini recorder, once a second
  ["ui/questpopup.lua"] = 1,  -- quest popup: is the mouse still over it, while it's open
}

describe("performance and safety guards", function()
  it("has only the per-frame handlers listed here", function()
    local found = {}
    for _, f in ipairs(files()) do
      local _, n = read(f):gsub('SetScript%(%s*"OnUpdate"%s*,%s*[%w_]', "")
      if n > 0 then found[f] = n end
    end
    assert.same(ON_UPDATE, found)
  end)

  it("slows down the timed per-frame handlers", function()
    assert.truthy(read("ui/tracker.lua"):find("self.wait = 0.2", 1, true))
    assert.truthy(read("ui/recorder.lua"):find("if tick >= 1 then", 1, true))
    assert.truthy(read("ui/indicator.lua"):find("if elapsed >= 1 then", 1, true))
    assert.truthy(read("ui/questpopup.lua"):find("if not f or not f:IsShown() then return end", 1, true))
  end)

  it("doesn't listen to the game's busiest feeds", function()
    for _, f in ipairs(files()) do
      local s = read(f)
      for _, ev in ipairs({ "COMBAT_LOG_EVENT", "UNIT_AURA", "UNIT_HEALTH", "UNIT_POWER", "UNIT_COMBAT",
                            "ACTIONBAR_UPDATE" }) do
        assert.is_nil(s:find(ev, 1, true), f .. " mentions " .. ev)
      end
    end
  end)

  it("never runs outside code, sends chat or changes the environment", function()
    for _, f in ipairs(files()) do
      local s = read(f)
      for _, word in ipairs({ "loadstring", "RunScript", "setfenv", "getfenv", "SendChatMessage",
                              "RunMacro", "CastSpellByName", "UseAction" }) do
        assert.is_nil(s:find(word, 1, true), f .. " uses " .. word)
      end
    end
  end)

  it("sends add-on messages only from the party quest check", function()
    for _, f in ipairs(files()) do
      if f ~= "core/questcheck.lua" then
        assert.is_nil(read(f):find("SendAddonMessage", 1, true), f .. " sends add-on messages")
      end
    end
  end)
end)
