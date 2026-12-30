"""Create a Universal 2 installer without modifying a running development app."""
import argparse
import os
from pathlib import Path
import re
import sys
import tempfile

from verify import ROOT, VERSION, STEM, output, run, require, team_id, verify_app, verify_image, sha256


def signing_identity():
    requested = os.getenv("APPDUET_SIGN_ID", "")
    listing = output("security", "find-identity", "-v", "-p", "codesigning").decode()
    identities = re.findall(r'([A-Fa-f0-9]{40}) "Developer ID Application: .*?\(([A-Z0-9]{10})\)"', listing)
    matches = [(fingerprint, team) for fingerprint, team in identities
               if not requested or requested.upper() in (team, fingerprint.upper())]
    require(len(matches) == 1, "Select one Developer ID Application identity using APPDUET_SIGN_ID (team or fingerprint).")
    return matches[0]


def build(signed):
    os.chdir(ROOT)
    dest = ROOT / "dist"
    dest.mkdir(exist_ok=True)
    kind = "signed" if signed else "local"
    target = dest / f"{STEM}-universal-{kind}.dmg"
    identity, team = signing_identity() if signed else (None, None)
    with tempfile.TemporaryDirectory(dir=ROOT / ".build", prefix="dmg-") as temp:
        work = Path(temp)
        app = work / "AppDuet.app"
        image = work / target.name
        run("scripts/build.sh", "--universal", "--output-dir", work)
        binary = (app / "Contents/MacOS/DualMac").read_bytes()
        require(os.fsencode(Path.home()) not in binary, "Local home path embedded in the executable")
        if signed:
            run("codesign", "--force", "--options", "runtime", "--timestamp", "--sign", identity, app)
            require(team_id(app) == team, "Wrong signing identity")
        verify_app(app, team)
        run("xcrun", "swift", "scripts/dmg/Background.swift", work, VERSION)
        run(Path(sys.executable).parent / "dmgbuild", "-s", "scripts/dmg/layout.py",
            "-D", "app=" + str(app), "-D", "background=" + str(work / "background.png"),
            "AppDuet", image)
        binary = (app / "Contents/MacOS/DualMac").read_bytes()
        require(os.fsencode(Path.home()) not in binary, "Local home path embedded in the executable")
        if signed:
            run("codesign", "--force", "--timestamp", "--sign", identity, image)
        verify_image(image, team, smoke=True)
        os.replace(image, target)
    target.with_suffix(".dmg.sha256").write_text(f"{sha256(target)}  {target.name}\n")
    print("Candidate only (not notarized):", target)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--signed", action="store_true",
                        help="Use a local Developer ID Application identity and a secure timestamp")
    build(parser.parse_args().signed)
