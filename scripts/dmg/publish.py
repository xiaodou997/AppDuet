"""Download and verify the GitHub draft on the signing Mac before publishing."""
import json
from pathlib import Path
import re
import tempfile
import zipfile

from verify import STEM, VERSION, output, require, run, sha256, verify_image

TAG = "v" + VERSION
DMG = f"{STEM}-universal.dmg"
SOURCE = f"{STEM}-source.zip"
MANIFEST = "SHA256SUMS"
EXPECTED = {DMG, SOURCE, MANIFEST}


def verify_source(archive):
    tracked = output("git", "ls-files", "-z").decode().strip("\x00").split("\x00")
    with zipfile.ZipFile(archive) as z:
        entries = [info for info in z.infolist() if not info.is_dir()]
        require(sorted(entry.filename for entry in entries) == sorted(f"{STEM}/{p}" for p in tracked),
                "Archive must contain exactly the files tracked at the tag")
        for entry in entries:
            filename = Path(entry.filename.split("/", 1)[1])
            require(filename.is_file() and not filename.is_symlink(), "Unexpected tracked file type")
            require(entry.file_size == filename.stat().st_size and z.read(entry) == filename.read_bytes(),
                    "Archive content mismatch: " + str(filename))


def manifest(files):
    return "".join(f"{sha256(files / name)}  {name}\n" for name in (DMG, SOURCE))


def verify_assets(folder, expected_manifest, team):
    require({p.name for p in folder.iterdir()} == EXPECTED, "Unexpected asset names")
    require(sha256(folder / MANIFEST) == expected_manifest, "Manifest digest mismatch")
    require((folder / MANIFEST).read_bytes() == manifest(folder).encode(), "Asset digest mismatch")
    verify_source(folder / SOURCE)
    verify_image(folder / DMG, team=team, notarized=True)


def check_draft(meta):
    require(meta["draft"] and meta["tag_name"] == TAG and not meta["prerelease"],
            "Expected an unpublished draft for the exact tag")
    items = meta["assets"]
    require(len(items) == 3 and {a["name"] for a in items} == EXPECTED, "Missing or extra draft assets")
    for asset in items:
        require(asset["state"] == "uploaded" and 0 < asset["size"] < 100 * 1024 * 1024, "Invalid attachment")
        require(re.fullmatch("sha256:[a-f0-9]{64}", asset.get("digest") or ""), "Missing GitHub asset digest")
    return {a["name"]: (a["id"], a["digest"]) for a in items}


def download_and_verify(repo, inventory, expected_manifest, team):
    print("Downloading and verifying GitHub assets on this Mac…", flush=True)
    with tempfile.TemporaryDirectory() as d:
        folder = Path(d)
        for name, (asset_id, digest) in inventory.items():
            path = folder / name
            with path.open("xb") as handle:
                run("gh", "api", "-H", "Accept: application/octet-stream",
                    f"repos/{repo}/releases/assets/{asset_id}", stdout=handle)
            require("sha256:" + sha256(path) == digest, "GitHub asset mismatch")
        verify_assets(folder, expected_manifest, team)


def publish_draft(repo, draft_id, commit, expected_manifest, team):
    require(isinstance(draft_id, int) and draft_id > 0 and re.fullmatch("[0-9a-f]{64}", expected_manifest),
            "Invalid draft ID or manifest digest")
    require(re.fullmatch("[A-Z0-9]{10}", team), "The repository must pin APPDUET_TEAM_ID")
    endpoint = f"repos/{repo}/releases/{draft_id}"

    def current_assets():
        require(not output("git", "status", "--porcelain"), "Working tree changed during publication")
        for ref in ("HEAD", f"refs/tags/{TAG}^{{}}"):
            require(output("git", "rev-parse", ref).decode().strip() == commit,
                    "Local HEAD and tag must still match the release commit")
        for ref in ("main", TAG):
            remote = output("gh", "api", f"repos/{repo}/commits/{ref}", "--jq", ".sha").decode().strip()
            require(remote == commit, "Tag and main must still match the release commit")
        return check_draft(json.loads(output("gh", "api", endpoint)))

    inventory = current_assets()
    download_and_verify(repo, inventory, expected_manifest, team)
    require(current_assets() == inventory, "Draft assets changed during validation")
    result = json.loads(output("gh", "api", "--method", "PATCH", endpoint, "-F", "draft=false",
                               "-f", "make_latest=true"))
    require(result["id"] == draft_id and not result["draft"] and result["tag_name"] == TAG,
            "Release did not publish")
    print("Published:", result["html_url"])
