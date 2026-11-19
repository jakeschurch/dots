#!/usr/bin/env bash
# vim:filetype=sh
# termcopy / copy — copy stdin (or files given as args) to the system clipboard.
# Dispatches by OS/display server; over SSH or with no display, falls back to
# the OSC 52 terminal escape so the *local* terminal's clipboard gets it.
#
#   echo hi | copy
#   copy file.txt

set -euo pipefail

osc52() {
  # Inside tmux: load the buffer and let tmux forward it to the outer
  # terminal via OSC 52 (-w), no passthrough config needed.
  if [ -n "${TMUX:-}" ] && command -v tmux >/dev/null 2>&1; then
    tmux load-buffer -w -
    return
  fi
  local data seq
  data=$(base64 | tr -d '\n')
  seq=$'\e]52;c;'"$data"$'\a'
  { printf '%s' "$seq" >/dev/tty; } 2>/dev/null || printf '%s' "$seq"
}

copy_stdin() {
  if [ -n "${SSH_TTY:-}${SSH_CONNECTION:-}" ] && [ -z "${WAYLAND_DISPLAY:-}" ] && [ -z "${DISPLAY:-}" ]; then
    osc52
    return
  fi

  case "$(uname -s)" in
  Darwin)
    pbcopy
    ;;
  Linux)
    if [ -n "${WAYLAND_DISPLAY:-}" ] && command -v wl-copy >/dev/null 2>&1; then
      wl-copy
    elif [ -n "${DISPLAY:-}" ] && command -v xclip >/dev/null 2>&1; then
      xclip -selection clipboard
    elif [ -n "${DISPLAY:-}" ] && command -v xsel >/dev/null 2>&1; then
      xsel --clipboard --input
    else
      osc52
    fi
    ;;
  *)
    osc52
    ;;
  esac
}

if [ "$#" -gt 0 ]; then
  cat -- "$@" | copy_stdin
else
  copy_stdin
fi
