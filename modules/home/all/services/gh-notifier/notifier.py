"""Poll GitHub once for reviews, review requests and mentions; launchd/systemd supplies the one-minute interval."""

import fcntl
import json
import os
import re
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


def search(query):
    pages = api("search/issues", q=query, per_page=100)
    if any(page["incomplete_results"] or page["total_count"] > 1000 for page in pages):
        raise RuntimeError(
            "GitHub returned an incomplete search; keeping the previous cursor"
        )
    for page in pages:
        for item in page["items"]:
            repo = item["repository_url"].removeprefix("https://api.github.com/repos/")
            yield item, repo, f"{repo}#{item['number']}"


def events(login, since):
    """Reviews on authored PRs, direct review requests, and direct @mentions."""
    me = login.casefold()
    # A team mention is @org/team, so it never matches a bare @login.
    mention = re.compile(rf"(?<![\w-])@{re.escape(login)}(?![\w-])", re.IGNORECASE)

    def actor(item, field="user"):
        return (item.get(field) or {}).get("login", "ghost")

    for pr, repo, label in search(f"is:pr author:{login} updated:>={since}"):
        for reviews in api(f"repos/{repo}/pulls/{pr['number']}/reviews", per_page=100):
            for review in reviews:
                who = actor(review)
                if who.casefold() == me or not review.get("submitted_at"):
                    continue
                state = review["state"].lower().replace("_", " ")
                yield (
                    f"review:{review['id']}",
                    review["submitted_at"],
                    f"{who} {state} · {label}",
                    pr["title"],
                    review["html_url"],
                )

    # user-review-requested excludes requests made to one of my teams.
    query = f"is:pr is:open user-review-requested:{login} updated:>={since}"
    for pr, repo, label in search(query):
        timeline = f"repos/{repo}/issues/{pr['number']}/timeline"
        for page in api(timeline, per_page=100):
            for event in page:
                if (
                    event.get("event") == "review_requested"
                    and actor(event, "requested_reviewer").casefold() == me
                ):
                    yield (
                        f"request:{event['id']}",
                        event["created_at"],
                        f"{actor(event, 'actor')} requested your review · {label}",
                        pr["title"],
                        pr["html_url"],
                    )

    for item, repo, label in search(f"mentions:{login} updated:>={since}"):
        number = item["number"]
        sources = [
            ("comment", f"repos/{repo}/issues/{number}/comments", {"since": since})
        ]
        if "pull_request" in item:
            sources.append(
                ("inline", f"repos/{repo}/pulls/{number}/comments", {"since": since})
            )
            # A review on my own PR already notifies above.
            if actor(item).casefold() != me:
                sources.append(("review", f"repos/{repo}/pulls/{number}/reviews", {}))
        pages = [("body", [[item]])] + [
            (kind, api(endpoint, per_page=100, **params))
            for kind, endpoint, params in sources
        ]
        for kind, texts in pages:
            for page in texts:
                for text in page:
                    who = actor(text)
                    when = text.get("submitted_at") or text.get("created_at")
                    if (
                        who.casefold() == me
                        or not when
                        or not mention.search(text.get("body") or "")
                    ):
                        continue
                    yield (
                        f"mention:{kind}:{text['id']}",
                        when,
                        f"{who} mentioned you · {label}",
                        item["title"],
                        text["html_url"],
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
