-- Shows an app's own window over the current workspace. A window lives on one
-- workspace only, so the view, a special workspace, borrows it: the window carries
-- its home as a tag, which survives config reloads. A window without a home in the
-- view of an app that `stays` lives there until the launcher or the app itself
-- brings it to a workspace.
local HOME_TAG = "^quick_view_home_(%d+)$"
-- An app that starts in the view may restore several windows. Obsidian activates each
-- one again when its vault has loaded, which looks like choosing it by hand.
local START_SECONDS = 20

return function(options)
  local by_name, by_class, choices = {}, {}, nil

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

  local function current_workspace()
    local monitor = hl.get_active_monitor()
    return monitor and monitor.active_workspace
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
        local here = current_workspace()
        if here and tostring(here.id) == home and not hl.get_active_window() then
          hl.dispatch(hl.dsp.focus({ window = window }))
        end
      end
    end
  end

  local function show(app, window)
    local here = current_workspace()
    if not here then return end
    local from = window.workspace
    local fetch = from and from.name ~= special(app)
    if fetch then
      set_home(window, from.special and here.id or from.id)
    elseif not app.stays and not home_of(window) then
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

  local function close_view()
    local active = hl.get_active_special_workspace()
    if active then hl.dispatch(hl.dsp.workspace.toggle_special((active.name:gsub("^special:", "")))) end
  end

  -- From the view to the current workspace, for good.
  local function settle(_, window)
    local here = current_workspace()
    if not here then return end
    set_home(window, nil)
    hl.dispatch(hl.dsp.window.move({ window = window, workspace = here.id, follow = false }))
    close_view()
    hl.dispatch(hl.dsp.focus({ window = window }))
  end

  -- Whether the app was in use when it opened or activated this window.
  local function from_inside(app, window)
    if app.started and os.time() - app.started < START_SECONDS then return false end
    local last
    for _, other in ipairs(hl.get_windows()) do
      if other.address ~= window.address and other.mapped
        and (not last or other.focus_history_id < last.focus_history_id) then
        last = other
      end
    end
    return last ~= nil and last.class == app.class
  end

  local function in_view(window)
    local app = window and by_class[window.class]
    if app and window.workspace and window.workspace.name == special(app) then return app end
  end

  local function opened(window)
    local app = in_view(window)
    if not app then return end
    if not app.stays then
      local here = current_workspace()
      if here and is_shown(special(app)) then set_home(window, here.id) end
      return
    end
    if app.starting then
      app.started, app.starting = os.time(), false
    elseif from_inside(app, window) then
      settle(app, window)
    end
  end

  -- An app asks for the focus of a window it already has, such as another vault.
  local function activated(window)
    local app = in_view(window)
    if app and app.stays and from_inside(app, window) then settle(app, window) end
  end

  -- The most recently used window of each instance; without a pattern there is one.
  local function instances(app, workspace)
    local windows = {}
    for _, window in ipairs(hl.get_windows()) do
      if window.mapped and window.class == app.class
        and (not workspace or window.workspace.name == workspace) then windows[#windows + 1] = window end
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

  -- With several instances a menu asks which one.
  local function pick(app, found, action)
    if #found == 1 then
      action(app, window_at(found[1].address))
      return
    end
    table.sort(found, function(a, b) return a.label < b.label end)
    choices = { app = app, found = found, action = action }
    local labels = {}
    for i, instance in ipairs(found) do labels[i] = quote(instance.label) end
    hl.dispatch(hl.dsp.exec_cmd(options.chooser .. " " .. table.concat(labels, " ")))
  end

  local function toggle(app)
    local active = hl.get_active_special_workspace()
    if active and active.name == special(app) then
      hl.dispatch(hl.dsp.workspace.toggle_special(app.name))
      return
    end
    local found = instances(app)
    if #found == 0 then
      app.starting = true
      hl.dispatch(hl.dsp.focus({ workspace = special(app) }))
      hl.dispatch(hl.dsp.exec_cmd(app.command, { workspace = special(app) }))
    else
      pick(app, found, show)
    end
  end

  -- The chooser answers with the position in the list, never with a window title.
  function phoenix_quick_view_choose(position)
    local choice = choices
    choices = nil
    local instance = choice and choice.found[position]
    local window = instance and window_at(instance.address)
    if window then choice.action(choice.app, window) end
  end

  -- The launcher brings an app that stays in its view to the current workspace.
  function phoenix_quick_view_launch(name)
    local app = assert(by_name["special:" .. name])
    local found = instances(app, special(app))
    if #found > 0 then
      pick(app, found, settle)
    else
      app.starting = false
      close_view()
      hl.dispatch(hl.dsp.exec_cmd(app.command))
    end
  end

  for _, app in ipairs(options.apps) do
    by_name[special(app)], by_class[app.class] = app, app
    -- Every window fills the screen; several vaults lie behind each other.
    -- Without its own gaps, a rule for lone windows would miss some of them.
    hl.workspace_rule({ workspace = special(app), layout = "monocle", gaps_out = 0 })
    hl.window_rule({ match = { float = false, workspace = special(app) }, rounding = 0 })
    hl.bind(app.key, function() toggle(app) end)
  end
  hl.on("workspace.special_active", return_windows)
  hl.on("window.open", opened)
  hl.on("window.urgent", activated)
end
