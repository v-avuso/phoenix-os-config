-- Opens the windows of coding agents on their own workspace, without focus.
-- Hyprland places a window while it opens, before Lua may move it, and its rules cannot
-- match a process. So a rule for the window's class is switched on from the moment an
-- agent's window names its class until it has opened.
local RULE = "phoenix-agent-windows"
-- Agents set these for every command they run, and children inherit them.
local MARKERS = { "AI_AGENT", "CLAUDECODE", "CODEX_THREAD_ID" }

return function(options)
  local opening = {}
  local rule = hl.window_rule({
    name = RULE,
    enabled = false,
    match = { class = "^$" },
    -- Not "silent": that focuses the last window again, and with it its monitor, although
    -- the pointer may be on another one. Without initial focus nothing switches either.
    workspace = tostring(options.workspace),
    no_initial_focus = true,
    suppress_event = "activatefocus",
  })

  local function started_by_agent(pid)
    if not pid or pid <= 1 then return false end
    local file = io.open("/proc/" .. pid .. "/environ", "rb")
    if not file then return false end
    local environment = "\0" .. (file:read("a") or "")
    file:close()
    for _, marker in ipairs(MARKERS) do
      if environment:find("\0" .. marker .. "=", 1, true) then return true end
    end
    return false
  end

  -- Dialogs stay with a window that was moved to another workspace.
  local function moved_away(pid)
    for _, window in ipairs(hl.get_windows()) do
      if window.pid == pid and window.mapped and window.workspace
        and window.workspace.id ~= options.workspace then return true end
    end
    return false
  end

  local function update()
    local classes, seen = {}, {}
    for address, window in pairs(opening) do
      if window.address ~= address then
        opening[address] = nil -- closed without ever opening
      elseif not seen[window.class] then
        seen[window.class] = true
        classes[#classes + 1] = window.class:gsub("([\\.^$|?*+(){}%[%]])", "\\%1")
      end
    end
    if #classes > 0 then
      hl.window_rule({ name = RULE, match = { class = "^(" .. table.concat(classes, "|") .. ")$" } })
    end
    rule:set_enabled(#classes > 0)
  end

  local function announced(window)
    if not window or window.mapped then return end
    if started_by_agent(window.pid) and not moved_away(window.pid) then
      opening[window.address] = window
      update()
    end
  end

  local function finished(window)
    -- A closed window arrives as an object without fields; update() drops it.
    if window and window.address then opening[window.address] = nil end
    if next(opening) or rule:is_enabled() then update() end
  end

  hl.on("window.class", announced)
  hl.on("window.title", announced)
  hl.on("window.open_early", finished)
  hl.on("window.destroy", finished)
end
