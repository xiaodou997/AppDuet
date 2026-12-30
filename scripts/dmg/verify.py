"""Validate a mounted installer. Never execute files from a downloaded image."""
import argparse
import hashlib
import os
from pathlib import Path
import plistlib
import re
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[2]
VERSION = (ROOT / "VERSION").read_text().strip()
if not re.fullmatch(r"(?:0|[1-9]\d?)\.(?:0|[1-9]\d?)\.(?:0|[1-9]\d?)", VERSION):
    raise SystemExit("Invalid VERSION")
STEM = "AppDuet-" + VERSION
IDENTIFIER = "local.dualmac.manager"


def require(condition, message):
    if not condition:
        raise SystemExit(message)


def run(*args, **kwargs):
    return subprocess.run(list(map(str, args)), check=True, **kwargs)


def output(*args):
    return run(*args, stdout=subprocess.PIPE).stdout


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def signature(path):
    result = run("codesign", "-dvvv", path, capture_output=True)
    return result.stderr.decode("utf-8", errors="replace")


def team_id(path):
    match = re.search(r"^TeamIdentifier=([A-Z0-9]{10})$", signature(path), re.M)
    require(match is not None, "Missing Developer ID team")
    return match[1]


def verify_signature(path, team, app=False):
    options = ["--verify", "--strict", "--all-architectures"]
    if app:
        options.append("--deep")
    if team:
        require(re.fullmatch("[A-Z0-9]{10}", team), "Invalid signing team")
        # Developer ID intermediate and Developer ID Application certificate.
        req = ('anchor apple generic and certificate 1[field.1.2.840.113635.100.6.2.6] exists '
               'and certificate leaf[field.1.2.840.113635.100.6.1.13] exists '
               f'and certificate leaf[subject.OU] = "{team}"')
        if app:
            req += f' and identifier "{IDENTIFIER}"'
        options.append("-R=" + req)
        require("Timestamp=" in signature(path), "A secure timestamp is required")
    run("codesign", *options, path)


def verify_app(app, team=None):
    require(app.is_dir() and not app.is_symlink(), "Missing AppDuet.app")
    contents = app / "Contents"
    require(not any(p.is_symlink() for p in app.rglob("*")), "Unexpected link inside app")
    metadata = plistlib.loads((contents / "Info.plist").read_bytes())
    require(metadata["CFBundleIdentifier"] == IDENTIFIER, "Wrong app identifier")
    require(metadata["CFBundleExecutable"] == "DualMac", "Wrong executable")
    require(metadata["CFBundleShortVersionString"] == VERSION, "Wrong version")
    require(metadata["LSMinimumSystemVersion"] == "13.0", "Unexpected minimum macOS")
    resources = contents / "Resources"
    require((ROOT / "LICENSE").read_bytes() == (resources / "LICENSE").read_bytes(), "Wrong license")
    for lang in ("en", "zh-Hans"):
        table = Path(lang + ".lproj") / "Localizable.strings"
        require((ROOT / "Sources/DualCore/Resources" / table).read_bytes() ==
                (resources / table).read_bytes(), f"Missing or stale locale {lang}")
    exe = contents / "MacOS/DualMac"
    archs = output("lipo", "-archs", exe).decode().strip().split()
    require(set(archs) == {"x86_64", "arm64"}, "Expected a Universal 2 build")
    for arch in archs:
        commands = output("xcrun", "vtool", "-arch", arch, "-show-build", exe).decode()
        require(re.search(r"minos\s+13\.0(?:\.0)?\s", commands), f"{arch}: wrong deployment target")
        details = run("codesign", "-dvvv", "--arch", arch, app, capture_output=True).stderr
        require(b"runtime" in details, f"{arch}: Hardened Runtime is missing")
    verify_signature(app, team, app=True)


def verify_image(image, team=None, notarized=False, smoke=False):
    image = Path(image).resolve()
    run("hdiutil", "verify", "-quiet", image)
    if notarized:
        require(team, "A pinned Developer ID team is required")
    if team:
        verify_signature(image, team)
    if notarized:
        run("xcrun", "stapler", "validate", image)
        run("spctl", "--assess", "--type", "open", "--context", "context:primary-signature", image)
    result = plistlib.loads(output("hdiutil", "attach", "-readonly", "-nobrowse", "-noautoopen",
                                   "-plist", image))["system-entities"]
    device = result[0]["dev-entry"]
    try:
        mounts = [Path(e["mount-point"]) for e in result if "mount-point" in e]
        require(len(mounts) == 1, "Expected a single volume")
        root = mounts[0]
        visible = {p.name for p in root.iterdir() if not p.name.startswith(".")}
        require(visible == {"AppDuet.app", "Applications"}, "Unexpected installer contents")
        require(os.readlink(root / "Applications") == "/Applications", "Wrong Applications link")
        for name in (".DS_Store", ".background.tiff", ".VolumeIcon.icns"):
            require((root / name).is_file() and not (root / name).is_symlink(), f"Missing {name}")
        verify_app(root / "AppDuet.app", team)
        if notarized:
            run("spctl", "--assess", "--type", "execute", root / "AppDuet.app")
        # Only used on a locally built image, never an artifact downloaded by CI.
        if smoke:
            with tempfile.TemporaryDirectory(prefix="AppDuet-install-") as td:
                copy = Path(td) / "AppDuet.app"
                run("ditto", root / copy.name, copy)
                verify_app(copy, team)
                import json
                executable = copy / "Contents/MacOS/DualMac"
                require(json.loads(output(executable, "--cli", "inspect", copy))["route"] == "unknown",
                        "Installed app failed inspection smoke test")
                require(len(json.loads(output(executable, "--cli", "adapters"))) >= 2,
                        "Installed app failed adapter smoke test")
    finally:
        for attempt in range(4):
            if subprocess.run(["hdiutil", "detach", "-quiet", device]).returncode == 0:
                break
            time.sleep(attempt + 1)
        else:
            raise SystemExit("Could not detach " + device)
    print("Verified installer:", image.name, flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("image", type=Path)
    parser.add_argument("--team")
    parser.add_argument("--notarized", action="store_true")
    args = parser.parse_args()
    verify_image(args.image, args.team, args.notarized)
