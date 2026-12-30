"""Release a clean version from the maintainer's Mac. No signing key enters CI."""
import argparse
import fcntl
import json
import os
from pathlib import Path
import shutil
import sys
import tempfile

from publish import MANIFEST, TAG, publish_draft
from verify import ROOT, VERSION, STEM, output, require, run, team_id, verify_image, sha256

DIST = ROOT / "dist"
SIGNED = DIST / f"{STEM}-universal-signed.dmg"
STATE = ROOT / ".build" / f"{STEM}-submission.json"
PROFILE = os.getenv("APPDUET_NOTARY_PROFILE", "AppDuet")


def git(*args):
    return output("git", *args).decode().strip()


def save(data):
    temp = STATE.with_suffix(".tmp")
    temp.write_text(json.dumps(data, indent=2) + "\n")
    temp.replace(STATE)


def prepare(commit):
    data = json.loads(STATE.read_text()) if STATE.exists() else {}
    if data and data.get("commit") == commit:
        require(SIGNED.is_file() and sha256(SIGNED) == data["digest"],
                "Candidate changed. Restore the original or archive its submission record before rebuilding.")
    else:
        require(not data.get("submission"), "This version already has an Apple submission. Bump VERSION.")
        run("./scripts/package.sh", "--signed")
        data = {"commit": commit, "digest": sha256(SIGNED), "team": team_id(SIGNED)}
        save(data)
    verify_image(SIGNED, data["team"])
    return data


def notary(*args):
    return json.loads(output("xcrun", "notarytool", *args, "--keychain-profile", PROFILE,
                             "--output-format", "json"))


def notarize(data):
    if "submission" not in data:
        response = notary("submit", SIGNED, "--no-wait")
        data["submission"] = response["id"]
        save(data)
    submission = data["submission"]
    print("Apple submission:", submission, flush=True)
    status = notary("info", submission)["status"]
    if status == "In Progress":
        print("Waiting for Apple. Re-run the same command to resume after an interruption.", flush=True)
        run("xcrun", "notarytool", "wait", submission, "--keychain-profile", PROFILE, "--timeout", "20m")
        status = notary("info", submission)["status"]
    require(status == "Accepted", f"Apple returned {status}. Stop and review the notarytool log.")
    release = DIST / TAG
    release.mkdir(exist_ok=True)
    dmg = release / f"{STEM}-universal.dmg"
    if not (dmg.is_file() and data.get("stapled") == sha256(dmg)):
        with tempfile.TemporaryDirectory(dir=ROOT / ".build", prefix="ticket-") as folder:
            candidate = Path(folder) / dmg.name
            shutil.copyfile(SIGNED, candidate)
            require(sha256(candidate) == data["digest"], "Candidate digest does not match submission")
            run("xcrun", "stapler", "staple", candidate)
            verify_image(candidate, data["team"], notarized=True)
            candidate.replace(dmg)
        data["stapled"] = sha256(dmg)
        save(data)
    else:
        verify_image(dmg, data["team"], notarized=True)
    return dmg


def assets(dmg, commit):
    source = dmg.parent / f"{STEM}-source.zip"
    run("git", "archive", "--format=zip", "--prefix=" + STEM + "/", "-o", source, commit)
    checksums = dmg.parent / MANIFEST
    checksums.write_text("".join(f"{sha256(f)}  {f.name}\n" for f in (dmg, source)))
    return [dmg, source, checksums]


def release_notes():
    sections = (ROOT / "CHANGELOG.md").read_text().split("\n## ")
    entries = [s for s in sections if s.splitlines()[0].strip() == VERSION]
    require(len(entries) == 1, f"Provide a single CHANGELOG entry for {VERSION}")
    changes = entries[0].split("\n", 1)[1].strip()
    return (f"## AppDuet {VERSION}\n\n{changes}\n\n"
            "### Install · 安装\n\n"
            f"Download `{STEM}-universal.dmg` for Apple silicon or Intel (macOS 13+). "
            "Open it and drag AppDuet to Applications. No Xcode or Python required.\n\n"
            "下载通用 DMG，打开后将 AppDuet 拖进「应用程序」。支持 macOS 13 及以上。\n\n"
            "The manager is signed with Developer ID and notarized. Third-party client copies "
            "are local, experimental builds outside that notarization.\n\n"
            "签名和公证仅覆盖管理器及安装镜像。用户在本地制作的第三方应用副本不在公证范围内。\n")


def remote_commit():
    return git("ls-remote", "--exit-code", "origin", "refs/heads/main").split()[0]


def pin_team(repo, team):
    variables = json.loads(output("gh", "variable", "list", "-R", repo, "--json", "name"))
    if not any(v["name"] == "APPDUET_TEAM_ID" for v in variables):
        # This is the public 10-character team identifier, never a credential.
        run("gh", "variable", "set", "APPDUET_TEAM_ID", "--body", team, "-R", repo)
    trusted = output("gh", "variable", "get", "APPDUET_TEAM_ID", "-R", repo,
                     "--json", "value", "--jq", ".value").decode().strip()
    require(trusted == team, "The repository trusts another Developer ID team")


def github_repo():
    require(shutil.which("gh"), "Install GitHub CLI (gh), then run gh auth login.")
    repo = output("gh", "repo", "view", "--json", "nameWithOwner", "--jq", ".nameWithOwner").decode().strip()
    origin = git("remote", "get-url", "origin").removesuffix(".git")
    require(origin in ("https://github.com/" + repo, "git@github.com:" + repo, "ssh://git@github.com/" + repo),
            "gh and origin must point to the same GitHub project")
    require(git("remote", "get-url", "--push", "origin") == git("remote", "get-url", "origin"),
            "Refusing a different push URL")
    return repo


def find_draft(repo):
    pages = json.loads(output("gh", "api", "--paginate", "--slurp", f"repos/{repo}/releases?per_page=100"))
    matches = [r for page in pages for r in page if r["tag_name"] == TAG]
    require(len(matches) <= 1, "More than one GitHub release matches " + TAG)
    if not matches:
        return None
    draft = matches[0]
    require(draft["draft"], f"{TAG} is already published. Update VERSION and CHANGELOG.md for a new release.")
    require(not draft["prerelease"], "Refusing to publish a prerelease draft")
    return draft


def publish(repo, commit, data, files, notes):
    require(remote_commit() == commit, "Publish only the current origin/main commit")
    draft = find_draft(repo)
    expected_manifest = sha256(DIST / TAG / MANIFEST)
    pin_team(repo, data["team"])
    tag_ref = "refs/tags/" + TAG
    if not git("tag", "--list", TAG):
        run("git", "tag", "-a", TAG, commit, "-m", "AppDuet " + VERSION)
    require(git("rev-parse", TAG + "^{}") == commit, "Local tag points at another commit")
    run("git", "push", "origin", f"{tag_ref}:{tag_ref}")
    require(git("ls-remote", "origin", tag_ref).split()[0] == git("rev-parse", tag_ref), "Remote tag mismatch")

    if not draft:
        run("gh", "release", "create", TAG, "-R", repo, "--verify-tag", "--draft", "--title",
            f"AppDuet {VERSION}", "--notes-file", notes)
        draft = find_draft(repo)
    require(draft, "Cannot find the GitHub draft for " + TAG)
    existing = {a["name"]: a.get("digest") for a in draft["assets"]}
    require(set(existing) <= {f.name for f in files}, "Unexpected assets in the draft")
    for f in files:
        if f.name in existing:
            require(existing[f.name] == "sha256:" + sha256(f), "Draft has a different " + f.name)
        else:
            run("gh", "release", "upload", TAG, "-R", repo, f)
    publish_draft(repo, draft["id"], commit, expected_manifest, data["team"])


def release(mode):
    require(not git("status", "--porcelain"), "Commit changes before releasing")
    commit = git("rev-parse", "HEAD")
    require(git("show", "HEAD:VERSION").strip() == VERSION, "Unexpected VERSION")
    if mode == "publish":
        require(git("branch", "--show-current") == "main", "Release from main")
        repo = github_repo()
        find_draft(repo)  # Refuse a published version before building or contacting Apple.
        require(remote_commit() == commit, "Push main before publishing")
    notes = release_notes()
    run("swift", "test")
    run(sys.executable, "-m", "unittest", "discover", "-s", "scripts/dmg", "-p", "test_*.py")
    data = prepare(commit)
    if mode == "prepare":
        print("Signed locally. No notarization or upload:", SIGNED)
        return
    dmg = notarize(data)
    files = assets(dmg, commit)
    notes_file = dmg.parent / "release-notes.md"
    notes_file.write_text(notes)
    require(git("rev-parse", "HEAD") == commit and not git("status", "--porcelain"),
            "Working tree changed during packaging")
    if mode == "publish":
        publish(repo, commit, data, files, notes_file)
    else:
        print("Notarized local artifacts:", dmg.parent)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("mode", choices=["prepare", "notarize", "publish"])
    args = parser.parse_args()
    os.chdir(ROOT)
    STATE.parent.mkdir(exist_ok=True)
    # A second double-click must not submit the same build twice or race the draft.
    with (STATE.parent / "release.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            raise SystemExit("Another AppDuet release is running in this checkout.") from None
        release(args.mode)


if __name__ == "__main__":
    main()
