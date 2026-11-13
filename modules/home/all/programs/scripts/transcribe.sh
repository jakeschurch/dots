#!/usr/bin/env bash
# Transcribe an audio file locally with whisper.cpp.
# Usage: transcribe <audio-file> [model]   (model default: small.en)
# Writes <audio-file>.txt next to the input and prints the transcript.
set -euo pipefail

input="${1:-}"
model="${2:-${WHISPER_MODEL:-small.en}}"

if [[ -z "$input" || ! -f "$input" ]]; then
  echo "usage: transcribe <audio-file> [model]" >&2
  exit 1
fi

models_dir="${XDG_CACHE_HOME:-$HOME/.cache}/whisper"
model_file="$models_dir/ggml-$model.bin"
if [[ ! -f "$model_file" ]]; then
  mkdir -p "$models_dir"
  whisper-cpp-download-ggml-model "$model" "$models_dir" >&2
fi

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# whisper.cpp wants 16 kHz mono WAV; this also handles m4a/mp3/etc.
ffmpeg -nostdin -loglevel error -i "$input" -ac 1 -ar 16000 "$tmp/audio.wav"

if ! whisper-cli -m "$model_file" -f "$tmp/audio.wav" -nt -np -otxt -of "$tmp/out" >/dev/null 2>"$tmp/log"; then
  cat "$tmp/log" >&2
  exit 1
fi
cp "$tmp/out.txt" "$input.txt"
cat "$input.txt"
