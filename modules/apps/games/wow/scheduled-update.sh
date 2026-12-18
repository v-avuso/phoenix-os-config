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

# Without a default route every source fails to resolve. Skip quietly instead:
# the hourly catch-up retries once the network returns, so an outage (such as
# Wi-Fi failing to resume from suspend) does not raise failure notifications.
# Keep any earlier client's real failure for the terminal notification.
wow_skip_if_offline() {
  if [[ -z $(ip -4 route show default) && -z $(ip -6 route show default) ]]; then
    echo 'No default network route; skipping scheduled add-on updates until the next run.'
    exit "$result"
  fi
}

wow_update_profile() {
  local profile=$1 status=1 started=$SECONDS delay INSTAWOW_NETWORK_TIMEOUT=300
  export INSTAWOW_NETWORK_TIMEOUT
  for delay in 0 60 300 900; do
    if (( SECONDS - started + delay >= 300 )); then
      echo "Scheduled WoW $profile network budget exhausted; no further batch retry." >&2
      break
    fi
    if (( delay > 0 )); then
      echo "Retrying scheduled WoW $profile add-on update in $delay seconds." >&2
      sleep "$delay"
    fi
    wow_skip_if_offline
    wow_check_or_skip
    if { if [[ $profile == phoenix-forever ]]; then wow_sync_forever "$wow_manifest"; else wow_sync; fi; }; then
      wow_check_or_skip
      if (( SECONDS - started >= 300 )); then
        status=1
      elif INSTAWOW_NETWORK_TIMEOUT=$((300 - (SECONDS - started))) instawow -v -p "$profile" update; then
        return 0
      else
        status=$?
      fi
    else
      status=$?
    fi
    echo "Scheduled WoW $profile add-on update failed (status $status)." >&2
  done
  wow_skip_if_offline
  return "$status"
}

# Treat 05:00 Berlin time as the start of the update day. A startup check
# before then can recover yesterday's run without consuming today's.
read -r wow_day wow_hour <<< "$(TZ=Europe/Berlin date '+%F %H')"
if (( 10#$wow_hour < 5 )); then
  wow_day=$(TZ=Europe/Berlin date -d "$wow_day 12:00 yesterday" +%F)
fi

wow_update_if_due() {
  local profile=$1 stamp="$wow_state/$1.last-success" pending="$wow_state/$1.last-success.tmp"
  if [[ $wow_force != --force && -f $stamp && $(<"$stamp") == "$wow_day" ]]; then
    return 0
  fi
  wow_update_profile "$profile" || return "$?"
  printf '%s\n' "$wow_day" > "$pending" && mv -f -- "$pending" "$stamp"
}

# Each client gets an independent bounded budget and is attempted even if the
# other fails; retain a failure for the existing terminal notification.
wow_force=${1:-}
result=0
if [[ $wow_forever_enabled == true ]]; then
  wow_update_if_due phoenix-forever || result=$?
fi
if [[ $wow_retail_enabled == true ]]; then
  wow_update_if_due phoenix-retail || result=$?
fi
exit "$result"
