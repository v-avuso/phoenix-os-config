do
  local namespace = "phoenix-blank"
  local ownsInvisibility = false

  local function syncCursor(closingAddress)
    local covered = false
    for _, layer in ipairs(hl.get_layers({ namespace = namespace })) do
      -- Hyprland emits layer.closed before marking the surface unmapped.
      -- Focus-mode covers ("phoenix-blank-focus") keep the cursor visible.
      if layer.namespace == namespace and layer.mapped and layer.address ~= closingAddress then
        covered = true
        break
      end
    end

    local invisible = hl.get_config("cursor:invisible")
    if covered and invisible == false then
      hl.config({ cursor = { invisible = true } })
      ownsInvisibility = true
    elseif not covered and ownsInvisibility then
      ownsInvisibility = false
      if invisible == true then
        hl.config({ cursor = { invisible = false } })
      end
    end
  end

  hl.on("layer.opened", function(layer)
    if layer.namespace == namespace then
      syncCursor()
    end
  end)

  hl.on("layer.closed", function(layer)
    if layer.namespace == namespace then
      syncCursor(layer.address)
    end
  end)

  hl.on("config.reloaded", syncCursor)
end
