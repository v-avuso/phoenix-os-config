local configure = dofile(arg[1])
local rules = {}
hl = {
  window_rule = function(rule) rules[#rules + 1] = rule end,
  on = function() error("Fullscreen must not be enforced by event callbacks") end,
  dispatch = function() error("Existing windows must remain untouched") end,
}
configure({enable = true, excluded_classes = {}})
assert(#rules == 2)
assert(rules[1].match.class == "^steam_app_default$")
assert(rules[2].match.class == "^wow\\.exe$")
-- The override owns fullscreen and client event suppression; tiling, input and placement
-- remain owned by their existing policies.
for _, rule in ipairs(rules) do
  assert(rule.fullscreen == true)
  assert(rule.suppress_event == "fullscreen maximize")
  assert(rule.match.title == "^World of Warcraft$")
  assert(rule.match.xwayland == true)
  for key in pairs(rule) do
    assert(key == "match" or key == "fullscreen" or key == "suppress_event")
  end
  for key in pairs(rule.match) do
    assert(key == "class" or key == "title" or key == "xwayland")
  end
end
rules = {}
configure({enable = false, excluded_classes = {}})
assert(#rules == 0)
configure({enable = true, excluded_classes = {"steam_app_default"}})
assert(#rules == 1 and rules[1].match.class == "^wow\\.exe$")
rules = {}
configure({enable = true, excluded_classes = {"wow.exe"}})
assert(#rules == 1 and rules[1].match.class == "^steam_app_default$")
rules = {}
configure({enable = true, excluded_classes = {"dialog.exe"}})
assert(#rules == 2)
print("game fullscreen overrides: passed")
