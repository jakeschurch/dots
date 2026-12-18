import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import notifier

NOW = "2026-11-30T12:00:00Z"
LATER = "2026-11-30T12:01:00Z"


class NotifierTest(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.path = Path(self.directory.name) / "state.json"
        self.api = patch.object(
            notifier, "api", return_value=[{"login": "jake"}]
        ).start()
        self.notify_patch = patch.object(notifier, "notify")
        self.notify = self.notify_patch.start()
        self.addCleanup(patch.stopall)

    def test_baseline_then_overlap_and_restart_do_not_repeat(self):
        with patch.object(notifier, "events") as events:
            notifier.poll(self.path, NOW)
            events.assert_not_called()
        activity = [
            ("old", "2026-11-30T11:59:59Z", "old", "title", "url"),
            ("pr:1", NOW, "created", "title", "url"),
            ("review:2", LATER, "approved", "title", "url"),
        ]
        with patch.object(notifier, "events", return_value=activity):
            notifier.poll(self.path, LATER)
            notifier.poll(self.path, LATER)
        self.assertEqual(self.notify.call_count, 2)

    def test_failure_keeps_cursor_and_successful_deliveries(self):
        notifier.poll(self.path, NOW)
        activity = [(str(i), LATER, "comment", "title", "url") for i in range(2)]
        self.notify.side_effect = [None, RuntimeError("desktop unavailable")]
        with (
            patch.object(notifier, "events", return_value=activity),
            self.assertRaises(RuntimeError),
        ):
            notifier.poll(self.path, LATER)
        state = json.loads(self.path.read_text())
        self.assertEqual(state["cursor"], NOW)
        self.assertEqual(state["seen"], {"0": LATER})

    def test_api_failure_keeps_cursor(self):
        notifier.poll(self.path, NOW)
        before = self.path.read_text()
        with (
            patch.object(notifier, "events", side_effect=RuntimeError("network")),
            self.assertRaises(RuntimeError),
        ):
            notifier.poll(self.path, LATER)
        self.assertEqual(self.path.read_text(), before)

    def test_events_are_reviews_direct_requests_and_direct_mentions(self):
        def pr(number, author="jake"):
            return {
                "id": number,
                "number": number,
                "created_at": NOW,
                "title": "title",
                "body": "",
                "user": {"login": author},
                "pull_request": {},
                "repository_url": "https://api.github.com/repos/org/repo",
                "html_url": "url",
            }

        def text(i, login="other", body="", **extra):
            return {
                "id": i,
                "user": {"login": login},
                "created_at": LATER,
                "body": body,
                "html_url": "url",
                **extra,
            }

        def found(*items):
            return [
                {"incomplete_results": False, "total_count": len(items), "items": items}
            ]

        def api(endpoint, **params):
            query = params.get("q", "")
            if query.startswith("is:pr author:jake"):
                return found(pr(1))
            if "user-review-requested:jake" in query:
                return found(pr(2, "other"))
            if query.startswith("mentions:jake"):
                return found(pr(3, "other") | {"body": "cc @Jake"})
            if endpoint == "repos/org/repo/pulls/1/reviews":
                return [
                    [text(5, state="CHANGES_REQUESTED", submitted_at=LATER)],
                    [
                        text(6, state="PENDING", submitted_at=None),
                        text(7, "JAKE", state="COMMENTED", submitted_at=LATER),
                    ],
                ]
            if endpoint.endswith("/timeline"):
                request = {"event": "review_requested", "created_at": LATER}
                return [
                    [
                        request | {"id": 8, "requested_reviewer": {"login": "Jake"}},
                        request | {"id": 9, "requested_team": {"slug": "platform"}},
                        {"event": "commented", "id": 10, "created_at": LATER},
                    ]
                ]
            if endpoint == "repos/org/repo/issues/3/comments":
                return [
                    [
                        text(11, body="ping @jake."),
                        text(12, body="@org/jake and @jake-bot and a@jake"),
                        text(13, "jake", body="@jake"),
                    ]
                ]
            if endpoint == "repos/org/repo/pulls/3/comments":
                return [[text(14, body="(@jake)")]]
            if endpoint == "repos/org/repo/pulls/3/reviews":
                return [[text(15, body="@jake", created_at=None, submitted_at=LATER)]]
            raise AssertionError(endpoint)

        self.api.side_effect = api
        self.assertEqual(
            [event[0] for event in notifier.events("jake", NOW)],
            [
                "review:5",
                "request:8",
                "mention:body:3",
                "mention:comment:11",
                "mention:inline:14",
                "mention:review:15",
            ],
        )

    def test_incomplete_search_does_not_advance(self):
        self.api.return_value = [
            {"incomplete_results": True, "total_count": 0, "items": []}
        ]
        with self.assertRaises(RuntimeError):
            list(notifier.events("jake", NOW))

    def test_linux_notification_escapes_literal_markup(self):
        self.notify_patch.stop()
        with (
            patch.object(notifier.sys, "platform", "linux"),
            patch.object(notifier.subprocess, "run") as run,
        ):
            run.return_value.stdout = ""
            notifier.linux_notification(
                "reviewer commented",
                "fix: preserve <b> & tags",
                "https://github.com/org/repo/pull/1",
            )
        self.assertEqual(
            run.call_args.args[0][-1],
            "fix: preserve &lt;b&gt; &amp; tags\nhttps://github.com/org/repo/pull/1",
        )

    def test_macos_notification_opens_artifact_and_passes_text_as_arguments(self):
        self.notify_patch.stop()
        title = '" & do shell script "bad"'
        with (
            patch.object(notifier.sys, "platform", "darwin"),
            patch.object(notifier.subprocess, "run") as run,
        ):
            notifier.notify(
                title, "body", "https://github.com/org/repo/pull/1#discussion_r2"
            )
        argv = run.call_args.args[0]
        self.assertEqual(
            argv,
            [
                "terminal-notifier",
                "-title",
                title,
                "-message",
                "body",
                "-open",
                "https://github.com/org/repo/pull/1#discussion_r2",
            ],
        )

    def test_macos_notification_escapes_leading_bracket_in_message(self):
        self.notify_patch.stop()
        with (
            patch.object(notifier.sys, "platform", "darwin"),
            patch.object(notifier.subprocess, "run") as run,
        ):
            notifier.notify("title", "[sc-1] body", "url")
        self.assertEqual(run.call_args.args[0][4], "\\[sc-1] body")

    def test_linux_click_opens_exact_artifact_and_dismissal_does_not(self):
        url = "https://github.com/org/repo/pull/1#discussion_r2"
        for action in ("default\n", ""):
            with (
                self.subTest(action=action),
                patch.object(notifier.subprocess, "run") as run,
            ):
                run.return_value.stdout = action
                notifier.linux_notification("title", "body", url)
                self.assertIn(
                    "--action=default=Open on GitHub", run.call_args_list[0].args[0]
                )
                if action:
                    self.assertEqual(run.call_args_list[1].args[0], ["xdg-open", url])
                else:
                    run.assert_called_once()

    def test_linux_click_listener_runs_outside_polling_service(self):
        self.notify_patch.stop()
        with (
            patch.object(notifier.sys, "platform", "linux"),
            patch.object(notifier.subprocess, "run") as run,
        ):
            notifier.notify("title", "body", "url")
        argv = run.call_args.args[0]
        self.assertEqual(argv[:4], ["systemd-run", "--user", "--collect", "--quiet"])
        self.assertIn("--expand-environment=no", argv)
        self.assertIn("--property=Restart=on-failure", argv)
        self.assertEqual(argv[-4:], ["--notification", "title", "body", "url"])


if __name__ == "__main__":
    unittest.main()
