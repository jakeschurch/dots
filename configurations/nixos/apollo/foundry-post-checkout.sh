#!/usr/bin/env bash
# A nested subvolume keeps disposable Mix output out of home snapshots.
[[ $3 == 1 && -f .git && ! -L platform && -f platform/mix.exs ]] || exit 0
[[ ! -e platform/_build && ! -L platform/_build ]] || exit 0
git check-ignore -q platform/_build/ || exit 0

# Checkouts must also work on other filesystems.
btrfs subvolume create platform/_build >/dev/null || echo "Skipping Foundrybox build subvolume in $PWD" >&2
