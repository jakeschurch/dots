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
sed '/^autostart = /d; s/spawn systemctl [^"]*/spawn false/g' "${1:-$(dirname "$0")/umbriel.toml}" >"$runtime/config.toml"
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

printf '#!/usr/bin/env bash\nexec bash -euo pipefail %q\n' "$(realpath "$(dirname "$0")/umbriel-reconnect-hdmi.sh")" >"$runtime/bin/umbriel-reconnect-hdmi"
chmod +x "$runtime/bin/umbriel-reconnect-hdmi"
export PATH="$runtime/bin:$PATH"

WLR_BACKENDS=headless WLR_HEADLESS_OUTPUTS=1 umbriel -c "$runtime/config.toml" >"$runtime/log" 2>&1 &
server=$!
export WAYLAND_DISPLAY=wayland-0 UMBRIEL_SOCKET="$runtime/umbriel-wayland-0.sock"

expect_state() {
  for _ in {1..60}; do
    if [[ -S $UMBRIEL_SOCKET ]] && umbriel "$1" --json | jq -e "$2" >/dev/null; then
      return
    fi
    sleep 0.1
  done
  echo "Expected $1 matching $2" >&2
  tail -20 "$runtime/log" >&2
  umbriel "$1" --json >&2
  exit 1
}

expect_windows() { expect_state windows "$1"; }

expect_windows 'length == 0'
foot sleep 45 >>"$runtime/log" 2>&1 &
clients+=("$!")
expect_windows 'length == 1 and .[0].visible and (.[0].floating | not)'
wtype -M logo -M shift -k space
expect_windows '.[0].floating'
wtype -M logo -M shift -k m
expect_windows '.[0].minimized'
wtype -M logo -M alt -k m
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
umbriel msg window-toggle-maximize
expect_windows "[.[] | select(.visible)] | length == 1 and (.[0] | .maximized and .w * 3 == .h * 4 and (2 * .x + .w - $width | fabs) <= 1)"
umbriel msg window-toggle-maximize
expect_windows "($geometry) == $original"
umbriel msg window-toggle-maximize-to-edges
expect_windows "any(.[]; .maximized_to_edges and (.fullscreen | not) and .w == $width)"
umbriel msg window-toggle-maximize-to-edges
expect_windows "($geometry) == $original"

# Preserve tile order on both axes while balancing an asymmetric split tree.
order='[sort_by(.x, .y)[].id], [sort_by(.y, .x)[].id], (.[] | select(.focused).id)'
# IPC reports client height, while the tile includes the compositor's title bar.
bar=$(sed -n '/^\[appearance.title_bar\]$/,/^\[/{s/^height = //p;}' "$runtime/config.toml")
areas="map(.w * (.h + (if .title_bar then ${bar:-0} else 0 end))) | max / min"
for count in 3 4; do
  foot sleep 45 >>"$runtime/log" 2>&1 &
  clients+=("$!")
  expect_windows "length == $count and all(.[]; .visible and (.floating | not))"
  umbriel settle
  expect_windows "($areas) > 1.2"
  before=$(umbriel windows --json | jq -c "[$order]")
  wtype -M logo -k equal
  umbriel settle
  expect_windows "[$order] == $before and ($areas) < 1.01"
  balanced=$(umbriel windows --json | jq -c "$geometry")
  wtype -M logo -k equal
  umbriel settle
  expect_windows "($geometry) == $balanced"
done

# Simulate the LG on the isolated compositor. Exercise both the shortcut and retry.
umbriel output-create HDMI-A-1 3440x1440@100
umbriel msg output-disable HEADLESS-1
restored='any(.[]; .name == "HDMI-A-1" and .enabled and .powered) and all(.[]; .name != "apollo-hdmi-recovery")'
for layer in reset resize powermenu; do
  umbriel msg submap "$layer"
  wtype -M logo -M ctrl -M shift -k r
  expect_state outputs 'any(.[]; .name == "apollo-hdmi-recovery" and .enabled) and any(.[]; .name == "HDMI-A-1" and (.enabled | not))'
  expect_state outputs "$restored"
done
umbriel output-create apollo-hdmi-recovery
umbriel msg output-disable HDMI-A-1
umbriel-reconnect-hdmi
expect_state outputs "$restored"
expect_windows 'length == 4'
