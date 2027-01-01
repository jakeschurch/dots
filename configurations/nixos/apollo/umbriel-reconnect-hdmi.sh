# shellcheck shell=bash
exec 9>"$XDG_RUNTIME_DIR/umbriel-reconnect-hdmi.lock"
flock -n 9 || exit 0

active() {
  umbriel outputs --json | jq -e --arg name "$1" \
    'any(.[]; .name == $name and .enabled and .powered)' >/dev/null
}

# Keep a desktop even if NVIDIA fails to bring HDMI back. A second press retries.
backup=apollo-hdmi-recovery
restore() {
  umbriel msg output-enable HDMI-A-1
  active HDMI-A-1 || exit 1
  umbriel output-destroy "$backup"
}

if active "$backup"; then
  restore
  exit
fi
active HDMI-A-1
umbriel output-create "$backup" 3440x1440@60
trap restore EXIT
active "$backup"
umbriel msg output-disable HDMI-A-1
# A refresh-rate change alone left the LG asleep. Give the KVM a full signal gap.
sleep 3
