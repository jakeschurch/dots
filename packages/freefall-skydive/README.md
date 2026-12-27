# Freefall on Apollo

Use `freefall --mode linux --bar` for Skydive. Use `freefall-local` for the optional Umbriel experiment. Only run one bar at a time because both start in the same corner.

Local mode needs a GPU-enabled llama.cpp server with Unix socket support (tested with build b13733). Put `llama-server` on PATH or set `FREEFALL_LLAMA_SERVER` to its executable. The launcher starts the server on a private socket and stops it when the bar exits. For an existing server with alias `ui-mate`, use `freefall --mode linux --bar --local-socket /absolute/path/to/mate.sock`.

The launcher expects these files in `~/.cache/freefall-trial/`. It never downloads weights.

- [UI-Mate GGUF](https://huggingface.co/bartowski/tencent_UI-Mate-9B-GGUF/tree/695da95fcfcb1fed85e9b4dd6d698e3575f09288) — `tencent_UI-Mate-9B-Q5_K_M.gguf` and `mmproj-tencent_UI-Mate-9B-f16.gguf`
- [Whisper](https://huggingface.co/ggerganov/whisper.cpp/tree/5359861c739e955e79d9a303bcbc70fb988958b1) — `ggml-small.en.bin` for optional dictation

Type a request or press **Local mic** to dictate for eight seconds. Review the draft and press Enter. UI-Mate receives the request over the local socket and plans up to six steps. For example, try these requests.

- Switch to workspace 3 and open Google Chrome at git.jakeschurch.com
- Click the second field and type Apollo
- Go to the next workspace

The adapter supports workspaces 1–9, next and previous, new Chrome windows, HTTPS destinations present in the request, and clicks with optional literal text from the request. For each click, UI-Mate gets a fresh screenshot and locates the control. The local model cannot send arbitrary shell commands.

Review each step in the bar. Check the cyan circle before approving a click. Hover over long text to see it in full. **Deny** or wait 60 seconds to cancel remaining steps. Completed steps remain in effect. The focus check detects window changes but cannot verify which field has focus. Avoid sensitive forms and terminals.
