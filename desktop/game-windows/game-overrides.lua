-- WoW's main window ("World of Warcraft") stays fullscreen on its own monitor.
-- D3D12 device recovery can remap or unfullscreen it, and a remapped window would
-- otherwise open tiled on the monitor under the mouse.
local FULLSCREEN = 2 -- Hyprland FSMODE_FULLSCREEN

return function(options)
  if options.enable == false then return end
  local excluded = {}
  for _, class in ipairs(options.excluded_classes) do
    excluded[class] = true
  end
  local classes, ordered = {}, {}
  for _, class in ipairs({ "steam_app_default", "wow.exe" }) do
    if not excluded[class] then
      classes[class] = true
      ordered[#ordered + 1] = class
    end
  end
  if #ordered == 0 then return end
  local monitor = options.wow_monitor

  -- Static rules cover the first map, for XWayland and native Wine Wayland alike.
  for _, class in ipairs(ordered) do
    hl.window_rule({
      match = {
        class = "^" .. class:gsub("%.", "\\.") .. "$",
        title = "^World of Warcraft$",
      },
      fullscreen = true,
      monitor = monitor,
      suppress_event = "fullscreen maximize",
    })
  end

  -- Re-assert after late titles, remaps and fullscreen exits. Only the event's
  -- WoW window is touched; focus and the cursor stay where they are.
  local busy = {}
  local function pin(w)
    if not (w and w.mapped and classes[w.class] and w.title == "World of Warcraft") then return end
    if busy[w.address] then return end
    busy[w.address] = true
    if monitor and w.monitor and w.monitor.name ~= monitor then
      hl.dispatch(hl.dsp.window.move({ monitor = monitor, follow = false, window = w }))
    end
    if w.fullscreen ~= FULLSCREEN then
      hl.dispatch(hl.dsp.window.fullscreen({ mode = "fullscreen", action = "set", window = w }))
    end
    busy[w.address] = nil
  end
  for _, event in ipairs({ "window.open", "window.title", "window.class",
                           "window.fullscreen", "window.update_rules" }) do
    hl.on(event, pin)
  end
end
