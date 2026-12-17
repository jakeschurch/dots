---
name: verify-production-code
description: Prove or model-check invariants in production Elixir or Rust, assess verification coverage, or replay a historical bug against a proof. Use for Lynx, Lean, GenServer interleavings, Rust verification harnesses and high-consequence decision logic. Skip routine unit tests, CRUD and general code review.
---

# Verify production code

Start with the failure a caller would observe. Identify the production entry point, the state it actually reads and the instant at which the guarantee must hold. Separate safety (a revoked grant cannot authorize a write) from progress (a paused owner cannot stall claims). Each needs its own evidence.

Prefer an existing repo harness. Read its toolchain pins, CI selection rules and nearby tests. Keep proofs linked to the implementation. A second copy of a scheduler or verifier can stay green after production breaks.

## Elixir

- For deterministic decisions, translate the production function with [Lynx](https://github.com/josevalim/lynx) and prove a quantified Lean theorem over the generated definition. Inspect the generated module and theorem axioms. Require the expected proof module and successful reports.
- For OTP races, use Lynx server laws with explicit clients, choices, failures and bounds. Assert replies and final state. Add a witness reaching the contested path. Two callers cannot exercise a four-slot capacity limit.
- If extraction is necessary, select clauses by head, retain dispatch order and reject unexpected shapes. Parameterize external effects. State which results are assumed. Verify a runtime example against the original module with real ETS, timers or storage where practical.
- In Foundrybox, start with `scripts/lynx/README.md`. The Margo check is defined in `ci/releases/foundry/pipeline.yaml`. Include each new production path in the check inputs and Nix fileset. Run the exact check locally and look for the expected law in its output.
- For Ash reads, inspect SQL and bound parameters, then exercise PostgreSQL. Distinguish the application timestamp, row evaluation, snapshot visibility and commit. Check the last authority read before a side effect.

## Rust

- Locate the owning crate, existing harnesses, feature set, target widths and CI commands. Reuse the project's verifier. For bounded safety with [Kani](https://model-checking.github.io/kani/tutorial-first-steps.html), call the production function from a proof harness. Generate inputs with `kani::any`, justify each assumption from the API contract, and cover both acceptance and rejection. Verify loop unwinding succeeds. Report bounds, stubs, enabled features and target.
- For Lean-backed verification with [Aeneas](https://github.com/AeneasVerif/aeneas), regenerate the Charon extraction and Lean definitions using compatible pins. Keep hand-written theorems separate. Audit external models and opaque dependencies. Check overflow, casts, empty inputs and error paths against the compiled crate.
- Treat async scheduling, unsafe code, FFI and database behavior as separate obligations whenever the selected tool models only pure decisions. Keep executable tests across those boundaries.

## Check the proof itself

Replay the same property on a known bad parent and its fix when available. Otherwise perturb one relevant branch in a disposable copy. Require the intended assertion to fail and a valid case to pass. Compilation errors, missing selectors, timeouts and unreachable cases do not establish detection.

For a counterexample, reproduce it on the runtime, fix the owning code when in scope, and retain the regression. Report the checked revision, commands, assumptions, bounds, historical evidence and remaining gaps. Distinguish local success from hosted CI.
