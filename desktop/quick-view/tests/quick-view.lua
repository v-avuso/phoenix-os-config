-- A small compositor: windows, monitors and the special workspace each one shows.
local windows, monitors, focused, executed, binds, on_special
local function workspace(name)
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
  on_special()
end
local function act(run) return run end
hl = {
  get_windows = function() return windows end,
  get_monitors = function() return monitors end,
  get_active_monitor = function() return focused end,
  get_active_special_workspace = function() return focused.active_special_workspace end,
  bind = function(key, action) binds[key] = action end,
  on = function(event, action)
    assert(event == "workspace.special_active")
    on_special = action
  end,
  dispatch = function(run) run() end,
  dsp = {
    exec_cmd = function(command) return act(function() executed[#executed + 1] = command end) end,
    focus = function(to) return act(function()
      if to.window then focused.window = to.window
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
  binds = {}
  dofile(arg[1])({ chooser = "choose", apps = {
    { name = "claude", key = "C", class = "Claude", command = "start-claude" },
    { name = "obsidian", key = "O", class = "Obsidian", command = "start-obsidian",
      instance = "^.* %- (.+) %- Obsidian [%d.]+$" },
  } })
end
local function reset()
  windows, executed = {}, {}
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

-- In front already: focus only.
focused.window = nil
binds.O()
at(note, "11")
assert(focused.window == note)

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

print("Quick view: borrowing, returning, reload, screens and vault choice passed")
