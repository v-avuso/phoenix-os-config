local configure = dofile(arg[1])
local rules, handlers, dispatched = {}, {}, {}
local function reset() rules, handlers, dispatched = {}, {}, {} end
hl = {
  window_rule = function(rule) rules[#rules + 1] = rule end,
  on = function(event, fn) handlers[event] = fn end,
  dispatch = function(action) dispatched[#dispatched + 1] = action end,
  dsp = { window = {
    move = function(args) return { kind = "move", args = args } end,
    fullscreen = function(args) return { kind = "fullscreen", args = args } end,
  } },
}
local function fire(event, w)
  handlers[event](w)
  local actions = dispatched
  dispatched = {}
  return actions
end
local function wow(fields)
  local w = { address = "0x1", mapped = true, class = "wow.exe", title = "World of Warcraft",
    xwayland = false, fullscreen = 2, monitor = { name = "HDMI-A-2" } }
  for key, value in pairs(fields or {}) do w[key] = value end
  return w
end

configure({enable = true, excluded_classes = {}, wow_monitor = "HDMI-A-2"})
assert(#rules == 2)
assert(rules[1].match.class == "^steam_app_default$")
assert(rules[2].match.class == "^wow\\.exe$")
-- The override owns WoW's main-window fullscreen and monitor; tiling and input
-- remain owned by the generic game policy. Both Wine backends match.
for _, rule in ipairs(rules) do
  assert(rule.fullscreen == true)
  assert(rule.monitor == "HDMI-A-2")
  assert(rule.suppress_event == "fullscreen maximize")
  assert(rule.match.title == "^World of Warcraft$")
  for key in pairs(rule) do
    assert(key == "match" or key == "fullscreen" or key == "monitor" or key == "suppress_event")
  end
  for key in pairs(rule.match) do
    assert(key == "class" or key == "title")
  end
end
for _, event in ipairs({ "window.open", "window.title", "window.class",
                         "window.fullscreen", "window.update_rules" }) do
  assert(handlers[event], event)
end

-- A settled window is left alone.
assert(#fire("window.fullscreen", wow()) == 0)
-- A window that left fullscreen is put back, on its own monitor.
local actions = fire("window.fullscreen", wow({ fullscreen = 0 }))
assert(#actions == 1 and actions[1].kind == "fullscreen")
assert(actions[1].args.action == "set" and actions[1].args.mode == "fullscreen")
-- A remap under the mouse on another monitor moves back without following focus.
actions = fire("window.open", wow({ fullscreen = 0, monitor = { name = "DP-1" } }))
assert(#actions == 2 and actions[1].kind == "move" and actions[2].kind == "fullscreen")
assert(actions[1].args.monitor == "HDMI-A-2" and actions[1].args.follow == false)
-- A late title qualifies the XWayland window too.
actions = fire("window.title", wow({ class = "steam_app_default", xwayland = true,
  monitor = { name = "DP-2" } }))
assert(#actions == 1 and actions[1].kind == "move")
-- Other windows, other titles and unmapped windows are untouched.
assert(#fire("window.open", wow({ title = "Battle.net", fullscreen = 0 })) == 0)
assert(#fire("window.open", wow({ class = "dialog.exe", fullscreen = 0 })) == 0)
assert(#fire("window.open", wow({ mapped = false, fullscreen = 0 })) == 0)

-- Without a configured monitor only fullscreen is enforced.
reset()
configure({enable = true, excluded_classes = {}})
assert(rules[1].monitor == nil)
actions = fire("window.open", wow({ fullscreen = 0, monitor = { name = "DP-1" } }))
assert(#actions == 1 and actions[1].kind == "fullscreen")

reset()
configure({enable = false, excluded_classes = {}})
assert(#rules == 0 and next(handlers) == nil)
configure({enable = true, excluded_classes = {"steam_app_default"}})
assert(#rules == 1 and rules[1].match.class == "^wow\\.exe$")
assert(#fire("window.open", wow({ class = "steam_app_default", fullscreen = 0 })) == 0)
reset()
configure({enable = true, excluded_classes = {"wow.exe"}})
assert(#rules == 1 and rules[1].match.class == "^steam_app_default$")
reset()
configure({enable = true, excluded_classes = {"steam_app_default", "wow.exe"}})
assert(#rules == 0 and next(handlers) == nil)
reset()
configure({enable = true, excluded_classes = {"dialog.exe"}})
assert(#rules == 2)
print("game fullscreen overrides: passed")
