local loadCursorPolicy = assert(loadfile(arg[1]))
local listeners = {}
local layers = {}
local invisible = false
local writes = 0

hl = {
  on = function(event, handler) listeners[event] = handler end,
  get_layers = function(filter)
    assert(filter.namespace == "phoenix-blank")
    return layers
  end,
  get_config = function(option)
    assert(option == "cursor:invisible")
    return invisible
  end,
  config = function(settings)
    invisible = settings.cursor.invisible
    writes = writes + 1
  end,
  layer_rule = function() end,
}

local function emit(event, layer)
  if listeners[event] then listeners[event](layer) end
end

local first = { namespace = "phoenix-blank", mapped = true, address = "first" }
local second = { namespace = "phoenix-blank", mapped = false, address = "second" }
local focusCover = { namespace = "phoenix-blank-focus", mapped = true, address = "focus" }

loadCursorPolicy()
emit("layer.opened", { namespace = "unrelated" })
assert(writes == 0, "unrelated layers must leave the cursor alone")

layers = { focusCover }
emit("layer.opened", focusCover)
assert(not invisible and writes == 0, "focus-mode covers keep the cursor visible")

layers = { first, second }
emit("layer.opened", first)
assert(invisible and writes == 1, "the first mapped cover must hide the compositor cursor")
second.mapped = true
emit("layer.opened", second)
assert(invisible and writes == 1, "extra outputs must not overwrite cursor ownership")

-- Hyprland emits layer.closed before clearing the layer's mapped flag.
emit("layer.closed", first)
assert(invisible and writes == 1, "closing one cover must keep the cursor hidden")
first.mapped = false
emit("layer.closed", second)
assert(not invisible and writes == 2, "closing the last cover must restore the cursor")

invisible = true
emit("layer.opened", second)
emit("layer.closed", second)
assert(invisible and writes == 2, "preserve a cursor already hidden by configuration")

-- Reload creates new Lua state with baseline options while covers remain mapped.
invisible = false
loadCursorPolicy()
emit("config.reloaded")
assert(invisible and writes == 3, "reload must hide the cursor for existing covers")
emit("layer.closed", second)
assert(not invisible and writes == 4, "restoring after reload must clear the override")

print("blank cursor: multiple outputs, last close, baseline and reload passed")
