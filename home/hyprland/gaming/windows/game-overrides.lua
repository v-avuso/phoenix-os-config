return function(options)
  if options.enable == false then return end
  -- WoW's observed initial title identifies its main Wine window. Static
  -- fullscreen applies once at mapping, preserving subsequent manual toggles.
  local excluded = {}
  for _, class in ipairs(options.excluded_classes) do
    excluded[class] = true
  end
  for _, class in ipairs({ "steam_app_default", "wow.exe" }) do
    if not excluded[class] then
      hl.window_rule({
        match = {
          class = "^" .. class:gsub("%.", "\\.") .. "$",
          title = "^World of Warcraft$",
          xwayland = true,
        },
        fullscreen = true,
        suppress_event = "fullscreen maximize",
      })
    end
  end
end
