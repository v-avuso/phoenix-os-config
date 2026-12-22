# Only an authoritative compositor reply can establish that a shortcut is missing.
registrations() {
  timeout 2s hyprctl -j globalshortcuts 2>/dev/null | jq -rs '
    if length == 1 and (.[0] | type == "array" and all(.[]; (.name | type) == "string"))
    then .[0] | map(.name) |
      contains(["menu.kando.Kando:global-menu", "menu.kando.Kando:contextual-menu"])
    else error("invalid Hyprland shortcut response")
    end
  ' 2>/dev/null
}

kando_state() {
  timeout 2s systemctl --user show kando.service --property=SubState,InvocationID
}

check_shortcuts() {
  local present state current_state
  present=$(registrations) && [[ $present == false ]] || return 0
  state=$(kando_state) && [[ $'\n'$state$'\n' == *$'\nSubState=running\n'* ]] || return 0

  # Give transient changes and independent Kando restarts time to settle.
  sleep 1
  present=$(registrations) && [[ $present == false ]] || return 0
  current_state=$(kando_state) && [[ $current_state == "$state" ]] || return 0

  echo "Kando shortcut registration missing, restarting kando.service"
  if timeout 15s systemctl --user try-restart kando.service; then
    sleep 2
    if present=$(registrations) && [[ $present == true ]]; then
      echo "Both Kando shortcuts are registered"
      return 0
    fi
    echo "Could not verify Kando shortcut recovery"
  fi

  sleep 10
}

while sleep 3; do
  check_shortcuts
done
