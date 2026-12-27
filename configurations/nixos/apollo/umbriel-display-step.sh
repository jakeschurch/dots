# shellcheck shell=bash
case "$1" in
  Brightness) low=0.1 high=1 ;;
  Temperature) low=2500 high=5000 ;;
  *) exit 2 ;;
esac

# Serialize encoder ticks so a fast turn cannot lose a read-modify-write.
exec 9>"$XDG_RUNTIME_DIR/umbriel-display.lock"
flock 9
target=(rs.wl-gammarelay / rs.wl.gammarelay "$1")
current=$(busctl --user get-property "${target[@]}")
read -r type value <<<"$current"
next=$(LC_ALL=C awk -v value="$value" -v delta="$2" -v low="$low" -v high="$high" \
  'BEGIN { v = value + delta; print (v < low ? low : v > high ? high : v) }')
busctl --user set-property "${target[@]}" "$type" "$next"
if [[ $1 == Brightness ]]; then
  # Noctalia interprets integer 1 as 1% and decimal 1.0 as 100%.
  LC_ALL=C printf -v level "%.1f" "$next"
  noctalia msg brightness-osd "$level"
fi
