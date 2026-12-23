local root = assert(arg[1])
package.path = root .. "/?.lua;" .. package.path
-- Session startup initializes current.lua from this palette on first login.
package.loaded["scheme.current"] = require("scheme.default")
local rules, actions, windows = {}, {}, {}
local function action(kind)
    return function(value) return { kind = kind, value = value } end
end
hl = {
    window_rule = function(rule) rules[#rules + 1] = rule end,
    workspace_rule = function() end,
    layer_rule = function() end,
    get_active_special_workspace = function() return nil end,
    get_windows = function() return windows end,
    dispatch = function(value) actions[#actions + 1] = value end,
    dsp = {
        focus = action("focus"), exec_cmd = action("exec"),
        window = { move = action("move") },
        workspace = { toggle_special = action("toggle") },
    },
}
require("hyprland.rules")
local communication = {}
local routes_communication = false
for _, rule in ipairs(rules) do
    if rule.tag == "+communication_app" then
        for class in rule.match.class:gmatch("[^|]+") do communication[class] = true end
    end
    if rule.match.tag == "communication_app" and rule.workspace == "special:communication" then
        routes_communication = true
    end
end
assert(not communication.discord, "Upstream's rule would open the overlay for every Discord window")
assert(communication.equibop and communication.vesktop and communication.whatsapp)
assert(routes_communication, "Other communication clients retain their route")

-- The user file holds the two silent rules; the rest of it needs a compositor.
local user = assert(io.open(assert(arg[2]))):read("a")
for class, workspace in pairs({ discord = "communication", psysonic = "music" }) do
    local rule = 'class = "^' .. class .. '$" }, workspace = "special:' .. workspace .. ' silent"'
    assert(user:find(rule, 1, true), class .. " must open silently on its overlay")
end

local toggle = require("utils.functions").toggle
for class, overlay in pairs({ discord = "communication", psysonic = "music" }) do
    local target = "special:" .. overlay
    windows, actions = {}, {}
    toggle(overlay)()
    local started = {}
    for _, entry in ipairs(actions) do
        if entry.kind == "exec" then started[#started + 1] = entry.value end
    end
    assert(#started == 1 and started[1] == "'" .. class .. "'", "A missing app starts, and only that one")

    windows, actions = { { class = class, workspace = { name = "4" } } }, {}
    toggle(overlay)()
    local moved = false
    for _, entry in ipairs(actions) do
        assert(entry.kind ~= "exec", "A running app must not start again")
        if entry.kind == "move" then moved = entry.value.workspace == target end
    end
    assert(moved, "The shortcut fetches " .. class .. " from a normal workspace")
end
print("Overlay app routing and shortcuts passed")
