"""Offline unit tests. Never contact Apple or GitHub."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import call, patch

import publish
import release
import verify


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.folder = Path(self.tmp.name)

    def draft(self):
        return dict(id=123, tag_name=publish.TAG, draft=True, prerelease=False,
                    assets=[dict(name=f, id=i, size=32, state="uploaded", digest="sha256:" + "a" * 64)
                            for i, f in enumerate(sorted(publish.EXPECTED))])

    def test_only_exact_draft_allowed(self):
        self.assertEqual(set(publish.check_draft(self.draft())), publish.EXPECTED)
        for key, bad in (("tag_name", "other"), ("draft", False), ("prerelease", True), ("assets", [])):
            with self.assertRaises(SystemExit):
                publish.check_draft({**self.draft(), key: bad})

    def test_no_unknown_or_unhashed_assets(self):
        for key, bad in (("name", "../unsafe"), ("digest", None), ("state", "new"), ("size", 0)):
            draft = self.draft()
            draft["assets"][0][key] = bad
            with self.assertRaises(SystemExit):
                publish.check_draft(draft)

    def test_refuse_mismatched_or_tampered_files(self):
        for name in publish.EXPECTED:
            (self.folder / name).write_bytes(b"sample")
        checks = self.folder / publish.MANIFEST
        checks.write_text(publish.manifest(self.folder))
        digest = verify.sha256(checks)
        with patch.object(publish, "verify_source") as source, patch.object(publish, "verify_image") as image:
            publish.verify_assets(self.folder, digest, "EXAMPLE123")
            image.assert_called_once_with(self.folder / publish.DMG, team="EXAMPLE123", notarized=True)
            with self.assertRaises(SystemExit):
                publish.verify_assets(self.folder, "0" * 64, "EXAMPLE123")
            (self.folder / publish.DMG).write_bytes(b"changed")
            with self.assertRaises(SystemExit):
                publish.verify_assets(self.folder, digest, "EXAMPLE123")
            source.assert_called_once()

    def test_require_team_and_notarization(self):
        with patch.object(verify, "run") as run:
            with self.assertRaises(SystemExit):
                verify.verify_image(self.folder / "sample.dmg", notarized=True)
            run.assert_called_once()
        with patch.object(verify, "run"), self.assertRaises(SystemExit):
            verify.verify_signature(self.folder / "sample.dmg", "unsafe team")

    @patch("builtins.print")
    def test_resume_without_resubmission_and_stop_on_rejection(self, _print):
        state = self.folder / "state.json"
        with patch.object(release, "STATE", state), patch.object(release, "notary") as apple:
            apple.side_effect = [{"id": "test-id"}, {"status": "Invalid"}, {"status": "Invalid"}]
            with self.assertRaises(SystemExit):
                release.notarize({})
            with self.assertRaises(SystemExit):
                release.notarize(json.loads(state.read_text()))
            self.assertEqual([c.args[0] for c in apple.call_args_list], ["submit", "info", "info"])

    def test_first_release_pins_and_confirms_signing_team(self):
        with patch.object(release, "output", side_effect=[b"[]", b"EXAMPLE123\n"]) as cmd, \
                patch.object(release, "run") as write:
            release.pin_team("owner/repo", "EXAMPLE123")
            self.assertEqual(cmd.call_args_list[0].args,
                             ("gh", "variable", "list", "-R", "owner/repo", "--json", "name"))
            write.assert_called_once_with("gh", "variable", "set", "APPDUET_TEAM_ID",
                                          "--body", "EXAMPLE123", "-R", "owner/repo")
            self.assertEqual(cmd.call_args_list[-1].args[:3], ("gh", "variable", "get"))

    def test_mismatched_team_blocks_release_without_overwriting(self):
        with patch.object(release, "output", side_effect=[b'[{"name":"APPDUET_TEAM_ID"}]', b"OTHER12345"]), \
                patch.object(release, "run") as write, self.assertRaises(SystemExit):
            release.pin_team("owner/repo", "EXAMPLE123")
        write.assert_not_called()

    def test_published_or_ambiguous_version_stops_before_tagging(self):
        draft = self.draft()
        for pages in ([[dict(draft, draft=False)]], [[dict(draft, prerelease=True)]], [[draft], [draft]]):
            with self.subTest(pages=pages), patch.object(release, "output", return_value=json.dumps(pages)), \
                    self.assertRaises(SystemExit):
                release.find_draft("owner/repo")

    def test_resume_uploads_only_missing_files_then_verifies_locally(self):
        draft = self.draft()
        folder = self.folder / publish.TAG
        folder.mkdir()
        files = [folder / name for name in sorted(publish.EXPECTED)]
        for file in files:
            file.write_bytes(b"example")
        draft["assets"] = [dict(draft["assets"][0], digest="sha256:" + verify.sha256(files[0]))]
        with patch.object(release, "DIST", self.folder), patch.object(release, "find_draft", return_value=draft), \
                patch.object(release, "git", return_value="commit"), patch.object(release, "pin_team"), \
                patch.object(release, "run") as run, patch.object(release, "publish_draft") as finish:
            release.publish("owner/repo", "commit", {"team": "EXAMPLE123"}, files, folder / "notes.md")
            self.assertEqual([c for c in run.call_args_list if c.args[0] == "gh"], [
                call("gh", "release", "upload", publish.TAG, "-R", "owner/repo", file) for file in files[1:]
            ])
            finish.assert_called_once_with("owner/repo", 123, "commit", verify.sha256(folder / publish.MANIFEST),
                                           "EXAMPLE123")

    @patch("builtins.print")
    def test_local_publisher_rechecks_before_making_draft_public(self, _print):
        draft = self.draft()
        for change in ("none", "failed verification", "changed asset", "moved main", "dirty checkout"):
            with self.subTest(change=change):
                events = []

                def read(*args):
                    checked = "verified" in events
                    if args[:2] == ("git", "status"):
                        return b"M VERSION" if checked and change == "dirty checkout" else b""
                    if args[:2] == ("git", "rev-parse"):
                        return b"commit"
                    if args[2] == "--method":
                        self.assertEqual(args[3:], ("PATCH", "repos/owner/repo/releases/123",
                                                    "-F", "draft=false", "-f", "make_latest=true"))
                        events.append("published")
                        return json.dumps(dict(draft, draft=False, html_url="https://example.org"))
                    if "/commits/" in args[2]:
                        if checked and change == "moved main" and args[2].endswith("/main"):
                            return b"moved"
                        return b"commit"
                    events.append("inventory")
                    meta = self.draft()
                    if checked and change == "changed asset":
                        meta["assets"][0]["id"] = 42
                    return json.dumps(meta)

                def verify_download(repo, inventory, digest, team):
                    self.assertEqual(inventory, publish.check_draft(draft))
                    if change == "failed verification":
                        raise SystemExit("bad signature")
                    events.append("verified")

                with patch.object(publish, "output", side_effect=read), \
                        patch.object(publish, "download_and_verify", side_effect=verify_download):
                    args = ("owner/repo", 123, "commit", "a" * 64, "EXAMPLE123")
                    if change == "none":
                        publish.publish_draft(*args)
                        self.assertEqual(events, ["inventory", "verified", "inventory", "published"])
                    else:
                        with self.assertRaises(SystemExit):
                            publish.publish_draft(*args)
                        self.assertNotIn("published", events)

    def test_existing_notes(self):
        notes = release.release_notes()
        self.assertIn(verify.STEM + "-universal.dmg", notes)
        self.assertIn("安装", notes)


if __name__ == "__main__":
    unittest.main()
