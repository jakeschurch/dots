# Freefall on Apollo

Use `freefall --mode linux --bar` for Skydive. Use `freefall-local` for the optional Umbriel experiment. Only run one bar at a time because both start in the same corner.

Local mode needs a GPU-enabled llama.cpp server with Unix socket support (tested with build b13733). Put `llama-server` on PATH or set `FREEFALL_LLAMA_SERVER` to its executable. The launcher starts the server on a private socket and stops it when the bar exits. For an existing server with alias `ui-mate`, use `freefall --mode linux --bar --local-socket /absolute/path/to/mate.sock`.

The launcher expects these files in `~/.cache/freefall-trial/`. It never downloads weights.

- [UI-Mate GGUF](https://huggingface.co/bartowski/tencent_UI-Mate-9B-GGUF/tree/695da95fcfcb1fed85e9b4dd6d698e3575f09288) — `tencent_UI-Mate-9B-Q5_K_M.gguf` and `mmproj-tencent_UI-Mate-9B-f16.gguf`
- [Whisper](https://huggingface.co/ggerganov/whisper.cpp/tree/5359861c739e955e79d9a303bcbc70fb988958b1) — `ggml-small.en.bin` for local speech recognition

UI-Mate is the default. To try Gemma instead, run `FREEFALL_MODEL=gemma4 freefall-local` with [Gemma 4 12B](https://huggingface.co/unsloth/gemma-4-12b-it-GGUF/tree/fc034cfff751157913579611efad8462ac1be606) files `gemma-4-12b-it-Q4_K_M.gguf` and `mmproj-F16.gguf` in `~/.cache/freefall-trial/gemma4/`. The local server alias remains `ui-mate` for compatibility.

Press **Play** with the input empty to start hands-free mode. **Mic on** means nearby speech can trigger actions without a confirmation. Wait for the reply before speaking again. Freefall pauses capture while it processes a voice request and displays the reply as a caption. The red Stop button disconnects and closes the mic.

For a text-only session, enter a request before connecting and click **Send**. Typed requests get captions without spoken output. The adapter keeps the conversation in memory until disconnect. It reads the local server’s context size and reserves 3,072 tokens for screenshots, tool definitions, instructions and output. When the conversation and active request exceed the remaining budget, the local model summarizes older exchanges together with the previous summary. Recent exchanges stay verbatim while they fit. The active request, pending clarification and last verified site stay separate from the summary. Summaries can lose detail. The server must expose `/props` and `/tokenize` and provide at least 4,096 tokens of context. Answer a clarification with the missing detail or cancel it by saying “never mind”. The local server receives this context and fresh screenshots for visual questions, clicks and outcome checks. After acting, Freefall checks the focused workspace or looks for visual evidence. If it cannot confirm the result, it stops the plan without repeating the action. A failed check can mean the page loaded slowly or the model misread it. Whisper uses temporary WAV files under the user runtime directory and deletes them after transcription.

Try these requests.

- Can you hear me?
- Switch to workspace 2 and open Google Chrome at git.jakeschurch.com
- How many PRs are open? (Show the PR list first.)
- Click the second field and type Apollo

Freefall chooses one tool at a time and checks the result before choosing another. Within one request the model sees its prior tool calls paired with their results, including blocked duplicates, and only the latest screenshot. If the current task alone exceeds the text budget, older call and result pairs are removed together while verified results stay available. Tool messages expire when that request ends. The 20-step limit includes inspections, rejected calls and proposed answers. The model reviews each answer against the original request and current evidence. A plan alone does not count as completion. It supports workspace numbers 1–9, next, previous and switching to a named app on a unique numbered workspace, Chrome launches, explicit HTTPS destinations, clicks, and literal text. A cyan circle briefly marks each click. Stop interrupts the session but cannot reverse completed actions. The model can misread controls and background speech. Avoid sensitive forms and terminals.

Local replies and idle microphone captions clear after ten seconds. The session keeps its history. After two inspections without a verified action, the model gets the current screen and the other tools. A third identical choice without progress triggers a final answer or clarification attempt with tools disabled. The adapter still reviews that response.

Look for `[local]` on standard error for the route, model token counts, step number, tool name, repeat count and review outcome. These diagnostics omit prompts, tool arguments, screenshots and answers.
