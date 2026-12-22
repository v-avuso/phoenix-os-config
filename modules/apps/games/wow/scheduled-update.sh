# Embedded in wow-addons after acquiring its shared lock. wow_sync and instawow
# come from that wrapper. Keep all attempts in one service invocation so only a
# terminal failure reaches systemd's OnFailure notification.
wow_require_idle() {
  local status
  if pgrep --ignore-case --exact 'Wow(-64|T|B|Classic|ClassicT|ClassicB)?\.exe' > /dev/null; then
    echo 'WoW is running; skipping scheduled add-on updates.'
    return 1
  else
    status=$?
    if (( status != 1 )); then
      echo "Cannot determine whether WoW is running (pgrep status $status)." >&2
      return 2
    fi
  fi
}

wow_check_or_skip() {
  local status
  if wow_require_idle; then
    return 0
  else
    status=$?
    if (( status == 1 )); then
      exit 0
    fi
    exit "$status"
  fi
}

wow_online() {
  [[ -n $(ip -4 route show default) || -n $(ip -6 route show default) ]]
}

# Retry silently after 1, 5 and 15 minutes. Without a default route (for
# example Wi-Fi failing to resume from suspend) an attempt fails without
# contacting any source. Each attempt has its own five-minute network timeout.
wow_update_profile() {
  local profile=$1 status=1 delay
  export INSTAWOW_NETWORK_TIMEOUT=300
  for delay in 0 60 300 900; do
    if (( delay > 0 )); then
      echo "Retrying scheduled WoW $profile add-on update in $delay seconds." >&2
      # Commands by hand and the launcher need not wait for a retry.
      flock -u 9
      sleep "$delay"
    fi
    # Still held on the first attempt, unless the other client lost it.
    if ! flock -w 3600 9; then
      echo "The add-ons are in use; giving up the scheduled $profile update." >&2
      return 75
    fi
    wow_check_or_skip
    if ! wow_online; then
      status=75
      echo "No default network route for scheduled WoW $profile add-on update." >&2
      continue
    fi
    if { if [[ $profile == phoenix-forever ]]; then wow_sync_forever "$wow_manifest"; else wow_sync; fi; }; then
      wow_check_or_skip
      if instawow -v -p "$profile" update; then
        return 0
      else
        status=$?
      fi
    else
      status=$?
    fi
    echo "Scheduled WoW $profile add-on update failed (status $status)." >&2
  done
  return "$status"
}

# Treat 05:00 Berlin time as the start of the update day. A startup check
# before then can recover yesterday's run without consuming today's.
read -r wow_day wow_hour <<< "$(TZ=Europe/Berlin date '+%F %H')"
if (( 10#$wow_hour < 5 )); then
  wow_day=$(TZ=Europe/Berlin date -d "$wow_day 12:00 yesterday" +%F)
fi

# A day whose retries all fail is skipped quietly; later runs that day do not
# retry. "<day> <count>" counts failed update days since the last success, and
# only the third consecutive one reaches the terminal notification.
wow_update_if_due() {
  local profile=$1 stamp="$wow_state/$1.last-success" failures="$wow_state/$1.failures"
  local status failed_day=none failed_count=0
  if [[ -f $failures ]]; then
    read -r failed_day failed_count < "$failures" || true
  fi
  if [[ $wow_force != --force ]] && { [[ -f $stamp && $(<"$stamp") == "$wow_day" ]] || [[ $failed_day == "$wow_day" ]]; }; then
    return 0
  fi
  if wow_update_profile "$profile"; then
    printf '%s\n' "$wow_day" > "$stamp.tmp" && mv -f -- "$stamp.tmp" "$stamp"
    rm -f -- "$failures"
    return 0
  else
    status=$?
  fi
  if [[ $failed_day != "$wow_day" ]]; then
    failed_count=$((failed_count + 1))
  fi
  printf '%s %s\n' "$wow_day" "$failed_count" > "$failures.tmp" && mv -f -- "$failures.tmp" "$failures"
  if (( failed_count >= 3 )); then
    echo "Scheduled WoW $profile add-on updates failed on $failed_count consecutive update days." >&2
    return "$status"
  fi
  echo "Scheduled WoW $profile add-on update failed (update day $failed_count of 3 before notifying); skipping until the next update day." >&2
}

# Each client is attempted even if the other fails; retain a notifying
# failure for the existing terminal notification.
wow_force=${1:-}
result=0
if [[ $wow_forever_enabled == true ]]; then
  wow_update_if_due phoenix-forever || result=$?
fi
if [[ $wow_retail_enabled == true ]]; then
  wow_update_if_due phoenix-retail || result=$?
fi
exit "$result"
