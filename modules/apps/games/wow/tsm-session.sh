# Embedded in a systemd user service, independent of the Lutris/Battle.net PID.
# systemd owns all descendants, including a replacement started by the updater.
tsm-app &

# Allow Battle.net two minutes to start. While it is open, wait indefinitely
# for Play; allow four minutes for Wine's game startup handoff after it exits.
remaining=120
seen_wow=0
while true; do
  if wow_game_running; then
    seen_wow=1
  else
    status=$?
    (( status == 1 )) || exit "$status"
    (( seen_wow == 0 )) || exit 0
    if wow_process_present 'Battle\.net\.exe'; then
      remaining=240
    else
      status=$?
      (( status == 1 )) || exit "$status"
      remaining=$((remaining - 2))
      (( remaining > 0 )) || exit 0
    fi
  fi
  sleep 2
done
