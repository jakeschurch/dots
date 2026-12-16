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

    def test_events_include_all_pages_ignore_self_and_pending_reviews(self):
        pr = {
            "id": 1,
            "number": 2,
            "created_at": NOW,
            "title": "title",
            "repository_url": "https://api.github.com/repos/org/repo",
            "html_url": "url",
        }

        def comment(i, login="other", **extra):
            return {
                "id": i,
                "user": {"login": login},
                "created_at": LATER,
                "html_url": "url",
                **extra,
            }

        self.api.side_effect = [
            [{"incomplete_results": False, "total_count": 1, "items": [pr]}],
            [
                [
                    comment(5, state="APPROVED", submitted_at=LATER),
                    comment(6, state="PENDING", submitted_at=None),
                ]
            ],
            [[comment(1), comment(2, "JAKE")], [comment(3)]],
            [[comment(4, pull_request_review_id=5)]],
        ]
        self.assertEqual(
            [event[0] for event in notifier.events("jake", NOW)],
            ["pr:1", "review:5", "comment:1", "comment:3", "inline:4"],
        )

    def test_incomplete_search_does_not_advance(self):
        self.api.return_value = [
            {"incomplete_results": True, "total_count": 0, "items": []}
        ]
        with self.assertRaises(RuntimeError):
            list(notifier.events("jake", NOW))

    def test_drafted_inline_comments_notify_on_submission_and_later_replies(self):
        submitted = "2026-11-30T12:10:00Z"
        replied = "2026-11-30T12:11:00Z"
        notifier.save(
            self.path,
            {
                "login": "jake",
                "baseline": "2026-11-30T11:00:00Z",
                "cursor": "2026-11-30T12:09:00Z",
                "seen": {},
            },
        )
        pr = {
            "id": 1,
            "number": 1,
            "created_at": "2026-11-30T10:00:00Z",
            "title": "title",
            "html_url": "url",
            "repository_url": "https://api.github.com/repos/org/repo",
        }
        review = {
            "id": 2,
            "user": {"login": "reviewer"},
            "submitted_at": submitted,
            "state": "COMMENTED",
            "html_url": "url",
        }
        comments = [
            {
                "id": i,
                "user": {"login": "reviewer"},
                "created_at": when,
                "pull_request_review_id": 2,
                "html_url": "url",
            }
            for i, when in [(3, NOW), (4, replied)]
        ]

        def api(endpoint, **params):
            if endpoint == "user":
                return [{"login": "jake"}]
            if endpoint == "search/issues":
                return [{"incomplete_results": False, "total_count": 1, "items": [pr]}]
            if endpoint.endswith("/reviews"):
                return [[review]]
            if "/pulls/" in endpoint:
                return [comments]
            return [[]]

        self.api.side_effect = api
        notifier.poll(self.path, replied)
        notifier.poll(self.path, replied)
        self.assertEqual(self.notify.call_count, 3)
        self.assertEqual(
            json.loads(self.path.read_text())["seen"],
            {
                "review:2": submitted,
                "inline:3": submitted,
                "inline:4": replied,
            },
        )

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
