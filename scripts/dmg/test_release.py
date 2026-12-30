"""Offline unit tests. Never contact Apple or GitHub."""
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import publish
import release
import verify


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.folder = Path(self.tmp.name)

    def draft(self):
        return dict(tag_name=publish.TAG, draft=True, prerelease=False,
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

    def test_resume_without_resubmission_and_stop_on_rejection(self):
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

    def test_existing_notes(self):
        notes = release.release_notes()
        self.assertIn(verify.STEM + "-universal.dmg", notes)
        self.assertIn("安装", notes)


if __name__ == "__main__":
    unittest.main()
