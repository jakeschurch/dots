# shellcheck shell=bash
set -euo pipefail
models="$HOME/.cache/freefall-trial"
server=${FREEFALL_LLAMA_SERVER:-llama-server}
command -v "$server" >/dev/null || { echo "Set FREEFALL_LLAMA_SERVER to your llama-server executable" >&2; exit 1; }
case ${FREEFALL_MODEL:-ui-mate} in
  ui-mate)
    model="$models/tencent_UI-Mate-9B-Q5_K_M.gguf"
    vision="$models/mmproj-tencent_UI-Mate-9B-f16.gguf"
    ;;
  gemma4)
    model="$models/gemma4/gemma-4-12b-it-Q4_K_M.gguf"
    vision="$models/gemma4/mmproj-F16.gguf"
    ;;
  *) echo "Set FREEFALL_MODEL to ui-mate or gemma4" >&2; exit 1 ;;
esac
runtime=$(mktemp -d "${XDG_RUNTIME_DIR:?}/freefall-XXXXXXXX")
socket="$runtime/mate.sock"
"$server" --host "$socket" --no-webui --alias ui-mate -ngl 99 -c 8192 -np 1 -t 4 \
  -m "$model" --mmproj "$vision" &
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
echo "Local model startup timed out" >&2
exit 1
