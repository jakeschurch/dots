"""Poll authored GitHub PRs once; launchd/systemd supplies the one-minute interval."""

import fcntl
import json
import os
import subprocess
import sys
from datetime import UTC, datetime, timedelta
from html import escape
from pathlib import Path
from urllib.parse import urlencode


def api(endpoint, **params):
    separator = "&" if "?" in endpoint else "?"
    result = subprocess.run(
        [
            "gh",
            "api",
            "--hostname",
            "github.com",
            "--method",
            "GET",
            "--paginate",
            "--slurp",
            endpoint + separator + urlencode(params),
        ],
        check=True,
        stdout=subprocess.PIPE,
        text=True,
        timeout=120,
    )
    return json.loads(result.stdout)


def events(login, since):
    pages = api(
        "search/issues", q=f"is:pr author:{login} updated:>={since}", per_page=100
    )
    if any(page["incomplete_results"] or page["total_count"] > 1000 for page in pages):
        raise RuntimeError(
            "GitHub returned an incomplete PR search; keeping the previous cursor"
        )
    for page in pages:
        for pr in page["items"]:
            repo = pr["repository_url"].removeprefix("https://api.github.com/repos/")
            label = f"{repo}#{pr['number']}"
            yield (
                f"pr:{pr['id']}",
                pr["created_at"],
                f"PR created · {label}",
                pr["title"],
                pr["html_url"],
            )
            review_times = {}
            endpoints = [
                (f"repos/{repo}/pulls/{pr['number']}/reviews", "review", {}),
                (
                    f"repos/{repo}/issues/{pr['number']}/comments",
                    "comment",
                    {"since": since},
                ),
                (
                    f"repos/{repo}/pulls/{pr['number']}/comments",
                    "inline",
                    {"since": since},
                ),
            ]
            for endpoint, kind, params in endpoints:
                for items in api(endpoint, per_page=100, **params):
                    for item in items:
                        actor = (item.get("user") or {}).get("login", "ghost")
                        when = (
                            item.get("submitted_at")
                            if kind == "review"
                            else item["created_at"]
                        )
                        if kind == "review":
                            review_times[item["id"]] = when
                        elif kind == "inline":
                            when = max(
                                when,
                                review_times.get(item["pull_request_review_id"])
                                or when,
                            )
                        if actor.casefold() == login.casefold() or not when:
                            continue
                        action = (
                            item["state"].lower().replace("_", " ")
                            if kind == "review"
                            else "commented"
                        )
                        yield (
                            f"{kind}:{item['id']}",
                            when,
                            f"{actor} {action} · {label}",
                            pr["title"],
                            item["html_url"],
                        )


def notify(title, body, url):
    if sys.platform == "darwin":
        subprocess.run(
            [
                "terminal-notifier",
                "-title",
                title,
                "-message",
                # terminal-notifier rejects a message that starts with one of these.
                "\\" + body if body.startswith(("[", "(", "{", '"', "'")) else body,
                "-open",
                url,
            ],
            check=True,
            timeout=30,
        )
    else:
        # Click listeners outlive the polling service and stay managed by systemd.
        subprocess.run(
            [
                "systemd-run",
                "--user",
                "--collect",
                "--quiet",
                "--expand-environment=no",
                "--property=Restart=on-failure",
                "--property=RestartSec=30s",
                f"--setenv=PATH={os.environ['PATH']}",
                "--",
                sys.executable,
                __file__,
                "--notification",
                title,
                body,
                url,
            ],
            check=True,
            timeout=30,
        )


def linux_notification(title, body, url):
    action = subprocess.run(
        [
            "notify-send",
            "--app-name=GitHub",
            "--icon=github",
            "--action=default=Open on GitHub",
            "--",
            title,
            escape(f"{body}\n{url}"),
        ],
        check=True,
        capture_output=True,
        text=True,
    )
    if action.stdout.strip() == "default":
        subprocess.run(["xdg-open", url], check=True, timeout=30)


def save(path, state):
    temporary = path.with_suffix(".tmp")
    temporary.write_text(json.dumps(state))
    temporary.replace(path)


def poll(path, now):
    login = api("user")[0]["login"]
    if not path.exists():
        save(path, {"login": login, "baseline": now, "cursor": now, "seen": {}})
        return
    state = json.loads(path.read_text())
    if state["login"] != login:
        raise RuntimeError(
            "gh account changed; remove the notifier state to establish a new baseline"
        )
    # shortcut: five-minute overlap covers search indexing lag; use direct repo polling if it proves insufficient.
    since = (datetime.fromisoformat(state["cursor"]) - timedelta(minutes=5)).strftime(
        "%Y-%m-%dT%H:%M:%SZ"
    )
    pending = sorted(events(login, since), key=lambda event: (event[1], event[0]))
    for key, when, title, body, url in pending:
        if when < state["baseline"] or when < since or key in state["seen"]:
            continue
        notify(title, body, url)
        state["seen"][key] = when
        save(path, state)
    state["cursor"] = now
    state["seen"] = {key: when for key, when in state["seen"].items() if when >= since}
    save(path, state)


def main():
    os.umask(0o077)
    directory = (
        Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state"))
        / "gh-notifier"
    )
    directory.mkdir(parents=True, exist_ok=True)
    with (directory / "lock").open("w") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return
        poll(
            directory / "state.json",
            datetime.now(UTC).strftime("%Y-%m-%dT%H:%M:%SZ"),
        )


if __name__ == "__main__":
    if len(sys.argv) == 5 and sys.argv[1] == "--notification":
        linux_notification(*sys.argv[2:])
    else:
        main()
