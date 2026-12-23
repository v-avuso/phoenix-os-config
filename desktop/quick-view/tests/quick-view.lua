-- A small compositor: windows, monitors and the special workspace each one shows.
local windows, monitors, focused, executed, binds, handlers, now, rules
os.time = function() return now end
local function workspace(name)
  name = tostring(name)
  return { name = name, id = tonumber(name) or -1, special = name:find("^special:") ~= nil }
end
local function add(name, class, title, address)
  local window = { workspace = workspace(name), class = class, title = title, address = address,
    tags = {}, mapped = true, focus_history_id = #windows }
  windows[#windows + 1] = window
  return window
end
local function show_special(name)
  focused.active_special_workspace = name and workspace(name) or nil
  handlers["workspace.special_active"]()
end
local function act(run) return run end
hl = {
  get_windows = function() return windows end,
  get_monitors = function() return monitors end,
  get_active_monitor = function() return focused end,
  get_active_special_workspace = function() return focused.active_special_workspace end,
  bind = function(key, action) binds[key] = action end,
  get_active_window = function() return focused.window end,
  window_rule = function() end,
  workspace_rule = function(rule) rules[rule.workspace] = rule.layout end,
  on = function(event, action) handlers[event] = action end,
  dispatch = function(run) run() end,
  dsp = {
    exec_cmd = function(command, rule) return act(function()
      executed[#executed + 1] = command
      executed.workspace = rule and rule.workspace
    end) end,
    focus = function(to) return act(function()
      if to.window then
        focused.window = to.window
        for _, window in ipairs(windows) do window.focus_history_id = window.focus_history_id + 1 end
        to.window.focus_history_id = 0
      elseif to.workspace:find("^special:") then
        for _, monitor in ipairs(monitors) do
          local active = monitor.active_special_workspace
          if active and active.name == to.workspace then monitor.active_special_workspace = nil end
        end
        show_special(to.workspace)
      end
    end) end,
    workspace = { toggle_special = function(name) return act(function()
      assert(focused.active_special_workspace.name == "special:" .. name)
      focused.window = nil
      show_special(nil)
    end) end },
    window = {
      move = function(to) return act(function()
        assert(to.follow == false, "moving must not drag the view along")
        to.window.workspace = workspace(to.workspace)
      end) end,
      tag = function(to) return act(function()
        local sign, tag = to.tag:match("^([+-])(.+)$")
        for i = #to.window.tags, 1, -1 do
          if to.window.tags[i] == tag then table.remove(to.window.tags, i) end
        end
        if sign == "+" then table.insert(to.window.tags, tag) end
      end) end,
    },
  },
}

local function load()
  binds, handlers, rules = {}, {}, {}
  dofile(arg[1])({ chooser = "choose", apps = {
    { name = "claude", key = "C", class = "Claude", command = "start-claude" },
    { name = "obsidian", key = "O", class = "Obsidian", command = "start-obsidian",
      instance = "^.* %- (.+) %- Obsidian [%d.]+$", stays = true },
  } })
end
local function reset()
  windows, executed, now = {}, {}, 1000
  monitors = { { name = "left", active_workspace = workspace("1") },
    { name = "right", active_workspace = workspace("11") } }
  focused = monitors[1]
  load()
end
local function at(window, name)
  assert(window.workspace.name == name, "expected " .. name .. ", got " .. window.workspace.name)
end

reset()
binds.C()
assert(executed[1] == "start-claude", "a missing app starts")
assert(executed.workspace == "special:claude" and focused.active_special_workspace.name == "special:claude",
  "and starts in the view")
assert(rules["special:claude"] == "monocle", "a window in the view fills the screen")
local started = add("special:claude", "Claude", "chat", "0x1")
handlers["window.open"](started)
binds.C()
at(started, "1")

reset()
local claude = add("6", "Claude", "chat", "0x1")
binds.C()
at(claude, "special:claude")
assert(focused.window == claude)
load() -- a deployment reloads the configuration while the view is open
binds.C()
at(claude, "6")
assert(#claude.tags == 0)

-- Closed by another overlay, also by another quick view.
local note = add("11", "Obsidian", "a - b - my-vault - Obsidian 1.15.1", "0x2")
binds.C()
show_special("special:communication")
at(claude, "6")
binds.C()
binds.O()
at(claude, "6")
at(note, "special:obsidian")

-- On another screen the view follows and still remembers the first home.
focused = monitors[2]
binds.O()
at(note, "special:obsidian")
assert(not monitors[1].active_special_workspace)
binds.O()
at(note, "11")

-- Tiled on the current workspace beside another window: still an overlay.
focused.window = nil
binds.O()
at(note, "special:obsidian")
binds.O()
at(note, "11")
assert(focused.window == note, "alone in front again, it keeps the keyboard")

-- Restored into the hidden view: it stays where it is closed.
reset()
claude = add("special:claude", "Claude", "chat", "0x1")
binds.C()
binds.C()
at(claude, "1")

-- Two vaults: ask, quote names for the shell, open the chosen one.
reset()
local hostile = add("11", "Obsidian", "n - it's $(id)\n - Obsidian 1.15.1", "0x3")
local newest = add("12", "Obsidian", "n - my-vault - Obsidian 1.15.1", "0x4")
add("13", "Obsidian", "other - my-vault - Obsidian 1.15.1", "0x5")
binds.O()
assert(executed[1] == [[choose 'it'\''s $(id) ' 'my-vault']], executed[1])
phoenix_quick_view_choose(3)
at(hostile, "11")
binds.O()
phoenix_quick_view_choose(2)
at(newest, "special:obsidian")
at(hostile, "11")
phoenix_quick_view_choose(1)
at(hostile, "11")

-- Obsidian started by its shortcut lives in the view, with every vault it reopens.
reset()
local other = add("1", "Terminal", "shell", "0x9")
binds.O()
assert(executed[1] == "start-obsidian" and executed.workspace == "special:obsidian")
now = now + 60
local mind = add("special:obsidian", "Obsidian", "n - mind - Obsidian 1.15.1", "0xa")
handlers["window.open"](mind)
hl.dsp.focus({ window = mind })()
local lore = add("special:obsidian", "Obsidian", "n - lore - Obsidian 1.15.1", "0xb")
handlers["window.open"](lore)
now = now + 15 -- a large vault loads, then Obsidian activates its window
handlers["window.urgent"](lore)
now = now + 60
binds.O()
at(mind, "special:obsidian")
at(lore, "special:obsidian")

-- The launcher asks which one and brings it to the workspace, for good.
phoenix_quick_view_launch("obsidian")
assert(executed[2] == "choose 'lore' 'mind'", executed[2])
phoenix_quick_view_choose(2)
at(mind, "1")
assert(#mind.tags == 0 and focused.window == mind and not focused.active_special_workspace)

-- From inside that window: a vault that waits in the view comes to the workspace.
handlers["window.urgent"](lore)
at(lore, "1")

-- Now it lives there: the shortcut only borrows it.
binds.O()
phoenix_quick_view_choose(1)
at(lore, "special:obsidian")
binds.O()
at(lore, "1")

-- A new vault opened while the view is in front goes to the workspace.
reset()
mind = add("special:obsidian", "Obsidian", "n - mind - Obsidian 1.15.1", "0xa")
binds.O()
lore = add("special:obsidian", "Obsidian", "n - lore - Obsidian 1.15.1", "0xb")
handlers["window.open"](lore)
at(lore, "1")
at(mind, "special:obsidian")
assert(not focused.active_special_workspace)

-- Links and a login restore come from outside and leave the view alone.
reset()
add("1", "Terminal", "shell", "0x9")
mind = add("special:obsidian", "Obsidian", "n - mind - Obsidian 1.15.1", "0xa")
handlers["window.open"](mind)
handlers["window.urgent"](mind)
at(mind, "special:obsidian")

-- Not running: the launcher starts it on the workspace, in front of any overlay.
reset()
show_special("special:communication")
phoenix_quick_view_launch("obsidian")
assert(executed[1] == "start-obsidian" and not executed.workspace and not focused.active_special_workspace)

print("Quick view: borrowing, returning, reload, screens, vault choice and living in the view passed")
