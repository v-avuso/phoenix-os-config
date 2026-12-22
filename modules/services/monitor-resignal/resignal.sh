#!/usr/bin/env bash
# Force a new signal on one output by switching to another refresh rate and back.
# Usage: resignal.sh OUTPUT
set -u

output=$1
settle=${RESIGNAL_SETTLE:-12} # seconds from USB return to a ready display input
hold=${RESIGNAL_HOLD:-2}

sleep "$settle"

# "<current mode> <lowest other rate at the same resolution>"
read -r current other < <(hyprctl monitors -j | jq -r --arg o "$output" '
    def rate: capture("@(?<r>[0-9.]+)Hz").r;
    .[] | select(.name == $o) | "\(.width)x\(.height)" as $res | .refreshRate as $now
    | ([.availableModes[] | select(startswith($res + "@")) | rate
        | select((tonumber - $now) | fabs > 1)] | min_by(tonumber) // "") as $alt
    | "\($res)@\($now * 100 | round / 100) \(if $alt == "" then "" else "\($res)@\($alt)" end)"') || true

if [ -z "${current:-}" ] || [ -z "${other:-}" ]; then
    echo "$output: not active or no second refresh rate; nothing to do"
    exit 0
fi

# hl.monitor merges into the existing rule, keeping position and scale.
set_mode() {
    hyprctl eval "hl.monitor({ output = \"$output\", mode = \"$1\" })" >/dev/null
}

trap 'set_mode "$current"' EXIT
set_mode "$other"
sleep "$hold"
echo "$output: signal restarted via $other, back to $current"
