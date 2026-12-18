# GitHub PR notifications

Desktop profiles (including Apollo and the MacBook) poll GitHub every minute via
`gh api`, using the active github.com account. Run `gh auth login` on each machine
if needed, then apply the dotfiles with `nix run path:.`.

Notifies when someone submits a review on a PR you authored (including closed
PRs), requests your review directly, or @mentions you directly in an issue or PR.
Team review requests and team mentions do not notify. The initial run starts
quietly; subsequent runs catch up after sleep or network failures. It does not
mark GitHub notifications as read. Clicking a notification opens its exact PR,
comment, or review URL in your default browser.

State lives in `${XDG_STATE_HOME:-~/.local/state}/gh-notifier/state.json`. Stop the
service before deleting it to reset the baseline or change GitHub accounts.
Searches overlap by five minutes to allow for GitHub's search indexing delay;
longer indexing delays can miss events. Each computer notifies independently.

- macOS: `launchctl print gui/$(id -u)/org.nix-community.home.gh-notifier`;
  errors: `~/Library/Logs/gh-notifier.log`. Allow terminal-notifier notifications in
  macOS settings if banners do not appear.
- Linux: `systemctl --user status gh-notifier.timer`;
  errors: `journalctl --user -u gh-notifier.service`.

Tests: `python3 -m unittest discover -s modules/home/all/services/gh-notifier`.
