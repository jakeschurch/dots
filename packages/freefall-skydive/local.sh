# shellcheck shell=bash
set -euo pipefail
models="$HOME/.cache/freefall-trial"
server=${FREEFALL_LLAMA_SERVER:-llama-server}
command -v "$server" >/dev/null || { echo "Set FREEFALL_LLAMA_SERVER to your llama-server executable" >&2; exit 1; }
runtime=$(mktemp -d "${XDG_RUNTIME_DIR:?}/freefall-XXXXXXXX")
socket="$runtime/mate.sock"
"$server" --host "$socket" --no-webui --alias ui-mate -ngl 99 -c 8192 -np 1 -t 4 \
  -m "$models/tencent_UI-Mate-9B-Q5_K_M.gguf" \
  --mmproj "$models/mmproj-tencent_UI-Mate-9B-f16.gguf" &
pid=$!
trap '
  kill "$pid" 2>/dev/null || true
  wait "$pid" || true
  rm -f "$socket"
  rmdir "$runtime"
' EXIT
for _ in {1..120}; do
  kill -0 "$pid" || exit 1
  if curl -fs --max-time 1 --unix-socket "$socket" http://localhost/health >/dev/null; then
    "${0%/*}/freefall" --mode linux --bar --local-socket "$socket"
    exit
  fi
  sleep 1
done
echo "UI-Mate startup timed out" >&2
exit 1
