#!/usr/bin/env bash
# Run on Apollo with TMPDIR on Btrfs.
set -euo pipefail
hook=$(realpath "$(dirname "$0")/foundry-post-checkout.sh")
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
git init -q "$tmp/repo"
cd "$tmp/repo"
git config core.hooksPath "$PWD/.git/hooks"
ln -s "$hook" .git/hooks/post-checkout
mkdir platform
touch platform/mix.exs
echo '/_build/' >platform/.gitignore
git add platform
git -c user.email=test@localhost -c user.name=test commit -qm fixture --no-gpg-sign
git worktree add -q --detach "$tmp/linked"
cd "$tmp/linked"
[[ $(stat -c %i platform/_build) == 256 ]]
touch platform/_build/keep
git checkout -q --detach HEAD
[[ -f platform/_build/keep ]]
cd "$tmp/repo"
[[ ! -e platform/_build ]]
git worktree remove "$tmp/linked"
