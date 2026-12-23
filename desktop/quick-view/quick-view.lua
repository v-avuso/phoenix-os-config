-- Shows an app's own window over the current workspace and returns it afterwards.
-- A window lives on one workspace only, so the view borrows it: it moves to a
-- special workspace and carries its home as a tag, which survives config reloads.
local HOME_TAG = "^quick_view_home_(%d+)$"

return function(options)
  local by_name, choices = {}, nil

  local function special(app) return "special:" .. app.name end

  local function home_of(window)
    for _, tag in ipairs(window.tags or {}) do
      local id = tag:match(HOME_TAG)
      if id then return id, tag end
    end
  end

  local function set_home(window, id)
    local _, old = home_of(window)
    if old then hl.dispatch(hl.dsp.window.tag({ tag = "-" .. old, window = window })) end
    if id then hl.dispatch(hl.dsp.window.tag({ tag = "+quick_view_home_" .. id, window = window })) end
  end

  local function is_shown(name)
    for _, monitor in ipairs(hl.get_monitors()) do
      local active = monitor.active_special_workspace
      if active and active.name == name then return true end
    end
    return false
  end

  -- However a view was closed: its shortcut, another special workspace, the bar.
  local function return_windows()
    for _, window in ipairs(hl.get_windows()) do
      local name = window.workspace and window.workspace.name
      local app = name and by_name[name]
      local home = app and home_of(window)
      if home and not is_shown(name) then
        set_home(window, nil)
        hl.dispatch(hl.dsp.window.move({ window = window, workspace = home, follow = false }))
      end
    end
  end

  local function show(app, window)
    local monitor = hl.get_active_monitor()
    local here = monitor and monitor.active_workspace
    if not here then return end
    local from = window.workspace
    if from and from.id == here.id then
      hl.dispatch(hl.dsp.focus({ window = window }))
      return
    end
    local fetch = from and from.name ~= special(app)
    if fetch then
      set_home(window, from.special and here.id or from.id)
    elseif not home_of(window) then
      -- Restored into the view by a login: it goes home to where it is closed.
      set_home(window, here.id)
    end
    -- Open the view first: a fetched window that empties another special workspace
    -- closes that one, and this must not send the window back.
    hl.dispatch(hl.dsp.focus({ workspace = special(app) }))
    if fetch then
      hl.dispatch(hl.dsp.window.move({ window = window, workspace = special(app), follow = false }))
    end
    hl.dispatch(hl.dsp.focus({ window = window }))
  end

  -- The most recently used window of each instance; without a pattern there is one.
  local function instances(app)
    local windows = {}
    for _, window in ipairs(hl.get_windows()) do
      if window.mapped and window.class == app.class then windows[#windows + 1] = window end
    end
    table.sort(windows, function(a, b) return a.focus_history_id < b.focus_history_id end)
    local seen, found = {}, {}
    for _, window in ipairs(windows) do
      local label = app.instance and (window.title:match(app.instance) or window.title) or ""
      if not seen[label] then
        seen[label] = true
        found[#found + 1] = { label = label, address = window.address }
      end
    end
    return found
  end

  local function window_at(address)
    for _, window in ipairs(hl.get_windows()) do
      if window.address == address then return window end
    end
  end

  local function quote(text) return "'" .. text:gsub("%c", " "):gsub("'", [['\'']]) .. "'" end

  local function toggle(app)
    local active = hl.get_active_special_workspace()
    if active and active.name == special(app) then
      hl.dispatch(hl.dsp.workspace.toggle_special(app.name))
      return
    end
    local found = instances(app)
    if #found == 0 then
      hl.dispatch(hl.dsp.exec_cmd(app.command))
    elseif #found == 1 then
      show(app, window_at(found[1].address))
    else
      table.sort(found, function(a, b) return a.label < b.label end)
      choices = { app = app, found = found }
      local labels = {}
      for i, instance in ipairs(found) do labels[i] = quote(instance.label) end
      hl.dispatch(hl.dsp.exec_cmd(options.chooser .. " " .. table.concat(labels, " ")))
    end
  end

  -- The chooser answers with the position in the list, never with a window title.
  function phoenix_quick_view_choose(position)
    local instance = choices and choices.found[position]
    local window = instance and window_at(instance.address)
    local app = choices and choices.app
    choices = nil
    if window then show(app, window) end
  end

  for _, app in ipairs(options.apps) do
    by_name[special(app)] = app
    hl.bind(app.key, function() toggle(app) end)
  end
  hl.on("workspace.special_active", return_windows)
end
