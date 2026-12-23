-- A small compositor: rules, windows that are not mapped yet, and process environments.
local rule, windows, events, environments = nil, {}, {}, {}
local real_open = io.open
io.open = function(path, mode)
  local pid = path:match("^/proc/(%d+)/environ$")
  if not pid then return real_open(path, mode) end
  local content = environments[tonumber(pid)]
  return content and { read = function() return content end, close = function() end } or nil
end
hl = {
  get_windows = function() return windows end,
  on = function(event, action) events[event] = action end,
  window_rule = function(spec)
    if rule then
      assert(spec.name == rule.name, "one rule is reused")
      for key in pairs(spec) do assert(key == "name" or key == "match", "effects would pile up: " .. key) end
      rule.match = spec.match
      return
    end
    rule = spec
    rule.set_enabled = function(_, enabled) rule.enabled = enabled end
    rule.is_enabled = function() return rule.enabled end
    return rule
  end,
}
dofile(arg[1])({ workspace = 5 })

local function window(pid, class, id)
  return { address = tostring(id), pid = pid, class = class, mapped = false, workspace = { id = 5 } }
end
local function open(w)
  w.mapped = true
  windows[#windows + 1] = w
  events["window.open_early"](w)
end
environments[10] = "HOME=/home/x\0AI_AGENT=claude-code\0"
environments[11] = "CLAUDECODE=1\0HOME=/home/x\0"
environments[20] = "HOME=/home/x\0NOT_CLAUDECODE=1\0NOTE=AI_AGENT=1\0"

assert(rule.workspace == "5" and rule.no_initial_focus and not rule.enabled)

local first = window(10, "org.app+1", 1)
events["window.class"](first)
assert(rule.enabled and rule.match.class == "^(org\\.app\\+1)$", rule.match.class)
local second = window(11, "other", 2)
events["window.title"](second)
assert(rule.match.class:find("other", 1, true) and rule.match.class:find("org", 1, true))
open(first)
assert(rule.enabled and rule.match.class == "^(other)$", "only the window still opening counts")
open(second)
assert(not rule.enabled, "the rule is off once every agent window is open")

local own = window(20, "org.app+1", 3)
events["window.class"](own)
assert(not rule.enabled, "a window of the user is left alone")
open(own)
events["window.class"](window(99, "gone", 4))
assert(not rule.enabled, "a process that ended is ignored")
events["window.title"](first)
assert(not rule.enabled, "an open window that changes its title is ignored")

first.workspace = { id = 7 }
events["window.class"](window(10, "dialog", 5))
assert(not rule.enabled, "a dialog stays with a window that was moved away")

local hidden = window(11, "hidden", 6)
events["window.class"](hidden)
assert(rule.enabled)
hidden.address = nil
-- Hyprland hands over a closed window as an object whose fields are all nil.
events["window.destroy"]({})
assert(not rule.enabled, "a window that never opened is forgotten")
