# shellcheck shell=bash
set -euo pipefail
model="$HOME/.cache/freefall-trial/ggml-small.en.bin"
test -r "$model"
clip=$(mktemp "${XDG_RUNTIME_DIR:?}/freefall-XXXXXXXX.wav")
trap 'rm -f "$clip"' EXIT
timeout 12 ffmpeg -nostdin -v error -y -f pulse -i default -t 8 -ac 1 -ar 16000 "$clip"
timeout 60 whisper-cli -nt -np -t 2 -m "$model" -f "$clip"
