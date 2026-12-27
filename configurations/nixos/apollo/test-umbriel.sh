#!/usr/bin/env bash
# Use Apollo's patched umbriel, foot, wtype and jq. Optionally pass the rendered config.
set -euo pipefail

runtime=$(mktemp -d)
clients=()
cleanup() {
  for client in "${clients[@]}"; do
    kill "$client" 2>/dev/null || true
    wait "$client" || true
  done
  if [[ -n ${server:-} ]]; then
    kill "$server" 2>/dev/null || true
    wait "$server" || true
  fi
  rm -rf "$runtime"
}
trap cleanup EXIT
sed '/^autostart = /d' "${1:-$(dirname "$0")/umbriel.toml}" >"$runtime/config.toml"
unset DISPLAY WAYLAND_DISPLAY WAYLAND_SOCKET DBUS_SESSION_BUS_ADDRESS UMBRIEL_SOCKET
export HOME="$runtime" XDG_RUNTIME_DIR="$runtime" XDG_STATE_HOME="$runtime/state"
export XDG_CONFIG_HOME="$runtime/config" DBUS_SYSTEM_BUS_ADDRESS="unix:path=$runtime/no-bus"
# Headless outputs lack gamma ramps. Check encoder steps without touching the live display.
mkdir "$runtime/bin"
cat >"$runtime/bin/busctl" <<'EOF'
#!/usr/bin/env bash
if [[ $2 == get-property ]]; then echo "$CURRENT"; else echo "$7 $8"; fi
EOF
chmod +x "$runtime/bin/busctl"
cat >"$runtime/bin/noctalia" <<'EOF'
#!/usr/bin/env bash
echo "$*" >"$XDG_RUNTIME_DIR/osd"
EOF
chmod +x "$runtime/bin/noctalia"
check_step() {
  CURRENT=$1 PATH="$runtime/bin:$PATH" bash -euo pipefail "$(dirname "$0")/umbriel-display-step.sh" "$2" "$3"
}
[[ $(check_step "q 4000" Temperature -250) == "q 3750" ]]
[[ $(check_step "q 5000" Temperature +250) == "q 5000" ]]
[[ $(check_step "d 1" Brightness -0.1) == "d 0.9" ]]
[[ $(check_step "d 0.9" Brightness +0.1) == "d 1" ]]
[[ $(<"$runtime/osd") == "msg brightness-osd 1.0" ]]
[[ $(check_step "d 0.1" Brightness -0.1) == "d 0.1" ]]

WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=1 umbriel -c "$runtime/config.toml" >"$runtime/log" 2>&1 &
server=$!
export WAYLAND_DISPLAY=wayland-0 UMBRIEL_SOCKET="$runtime/umbriel-wayland-0.sock"

expect_windows() {
  for _ in {1..60}; do
    if [[ -S $UMBRIEL_SOCKET ]] && umbriel windows --json | jq -e "$1" >/dev/null; then
      return
    fi
    sleep 0.1
  done
  echo "Expected $1" >&2
  tail -20 "$runtime/log" >&2
  umbriel windows --json >&2
  exit 1
}

expect_windows 'length == 0'
# The rendered profile includes the Freefall cursor preset.
if [[ -n ${1:-} ]]; then
  coproc POINTER { freefall-wayland --output HEADLESS-1; }
  worker_pid=$POINTER_PID
  read -rt 3 state <&"${POINTER[0]}"
  [[ $state == ready ]]
  umbriel effects --json | jq -e '.cursor.name == "glow"' >/dev/null
  fd=${POINTER[1]}
  exec {fd}>&-
  wait "$worker_pid"
  umbriel effects --json | jq -e '.cursor.name == ""' >/dev/null
fi
foot sleep 45 >>"$runtime/log" 2>&1 &
clients+=("$!")
expect_windows 'length == 1 and .[0].visible and (.[0].floating | not)'
wtype -M logo -M shift -k space
expect_windows '.[0].floating'
wtype -M logo -M shift -k m
expect_windows '.[0].minimized'
wtype -M logo -M shift -k Return
expect_windows '.[0].visible and .[0].floating and (.[0].minimized | not)'

wtype -M logo -M shift -k space
expect_windows '.[0].floating | not'
foot sleep 45 >>"$runtime/log" 2>&1 &
clients+=("$!")
expect_windows 'length == 2 and all(.[]; .visible and (.floating | not))'
umbriel subscribe overview >"$runtime/overview" &
clients+=("$!")
umbriel settle
wtype -M ctrl -k Up
umbriel settle
jq -es 'last.data | .open and .mode == "workspaces"' "$runtime/overview" >/dev/null
wtype -k Escape
umbriel settle
wtype -M ctrl -M shift -k Up
umbriel settle
jq -es 'last.data | .open and .mode == "spread"' "$runtime/overview" >/dev/null
wtype -k Escape
umbriel settle
geometry='sort_by(.id) | map([.id, .x, .y, .w, .h])'
original=$(umbriel windows --json | jq -c "$geometry")
width=$(umbriel outputs --json | jq '.[0].usable_area.width')
wtype -M logo -k f
expect_windows "[.[] | select(.visible)] | length == 1 and (.[0] | .maximized and .w * 3 == .h * 4 and (2 * .x + .w - $width | fabs) <= 1)"
wtype -M logo -k f
expect_windows "($geometry) == $original"
wtype -M logo -M shift -k f
expect_windows "any(.[]; .maximized_to_edges and (.fullscreen | not) and .w == $width)"
wtype -M logo -M shift -k f
expect_windows "($geometry) == $original"
