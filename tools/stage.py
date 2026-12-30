"""Prepare only a disposable, clean, pinned checkout. Python 3.10+, Git, Node."""
from pathlib import Path
import argparse
import subprocess
import hashlib
import json
import shutil
import sys
import plistlib

ROOT = Path(__file__).resolve().parents[1]
UPSTREAM = "527ea7ec64b4a2ac9de4016cc7d20969a32e81f1"
PACK = "4a83b9594c13e8f5d2de57433286f7381d4221961bbd4946c0699bcfbaed7e4f"
# Public, upstream release assets. A nightly tag can move; a digest cannot.
ASSETS = [
    ("LiveContainer/SideStore", "963596548", "SideStore.ipa", "4eb1b59380f4dab151e76378bef5739c52e5b930b67b64f5ea0ce423d1f29eb4"),
    ("LiveContainer/dylibify", "474085434", "dylibify", "6d23f6a2fc4d8442f87caa1161aebe6ecaafd0e8c41ce205da007efb04fc82c7")
]

def require(ok, why):
    if not ok:
        raise SystemExit(why)

def check_tree(target):
    def git(*args):
        return subprocess.check_output(["git", "-C", str(target), *args], text=True).strip()
    require(Path(git("rev-parse", "--show-toplevel")).resolve() == target, "Expected checkout root")
    require(git("rev-parse", "HEAD") == UPSTREAM, "Unexpected upstream revision")
    require(not git("status", "--porcelain", "--untracked-files=all"), "Refusing to modify non-clean checkout")
    require(hashlib.sha256((target / ".github/build_github.sh").read_bytes()).hexdigest() == PACK, "Unexpected upstream package script (use LF)")
    subprocess.run(["git", "-C", str(target), "apply", "--check", str(ROOT / "PairDeck.patch")], check=True)
    print("OK: clean upstream, pinned packaging and applicable patch")

def prepare(target):
    check_tree(target)
    subprocess.run(["git", "-C", str(target), "apply", str(ROOT / "PairDeck.patch")], check=True)
    for directory, files in [
        ("LiveContainerSwiftUI", ["PairDeckCore", "PairDeckHost", "PairDeckBoard"]),
        ("SideStoreSupport", ["PairDeckCore", "PairDeckRefresh"])]:
        for name in files:
            dest = target / directory / (name + ".swift")
            require(not dest.exists(), "Unexpected existing file")
            shutil.copyfile(ROOT / "Sources" / dest.name, dest)
    # A separate icon set leaves all upstream image files untouched.
    icon = target / "Resources/Assets.xcassets/PairDeckIcon.appiconset"
    subprocess.run(["node", str(ROOT / "tools/icon.mjs"), str(icon)], check=True)
    project = target / "LiveContainer.xcodeproj/project.pbxproj"
    old = "ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;"
    contents = project.read_text(encoding="utf-8")
    require(contents.count(old) == 2, "Unexpected icon configuration")
    project.write_text(contents.replace(old, old.replace("AppIcon;", "PairDeckIcon;")),encoding="utf-8", newline="\n")
    info = target / "LiveContainer/Info.plist"
    xml = info.read_text(encoding="utf-8")
    require(xml.count("<string>AppIcon</string>") == 1, "Unexpected icon key")
    info.write_text(xml.replace("<string>AppIcon</string>", "<string>PairDeckIcon</string>"), encoding="utf-8",newline="\n")
    meta = plistlib.loads(info.read_bytes())
    require(meta["PairDeckBuild"] == "0.1.0" and meta["CFBundleIdentifier"] == "$(PRODUCT_BUNDLE_IDENTIFIER)", "Bundle metadata changed")
    require(len(json.loads((icon / 'Contents.json').read_text())['images']) == 3, "Missing icon")
    package_source(target)
    subprocess.run(["git", "-C", str(target), "diff", "--check"], check=True)
    print("OK: staged PairDeck 0.1.0, 2 synchronized targets, 3 logo variants")

def package_source(target):
    s = (target / ".github/build_github.sh").read_text(encoding="utf-8")
    # Keep upstream's two-in-one layout. Use verified inputs, remove obsolete
    # cache cleanup (those directories do not exist in this upstream revision).
    lines = []
    for line in s.splitlines():
        if line.startswith("wget ") and line.endswith("/dylibify"):
            lines.append("test -x ./dylibify")
        elif line.startswith("wget ") and line.endswith("/SideStore.ipa"):
            lines.append("mv ../SideStore.ipa .")
        elif line.startswith(("rm -r .zsign_cache", "find payloadlc/", "brew install ldid")):
            continue
        else:
            lines.append(line)
    require(not any(l.startswith("wget ") for l in lines), "Unpinned download")
    with (target / "pairdeck-package.sh").open("x", encoding="utf-8", newline="\n") as f:
        f.write("set -euo pipefail\n"+"\n".join(lines)+"\n")

def get_assets(target):
    for repo, asset, name, digest in ASSETS:
        output = target / name
        require(not output.exists(), "Refusing to replace an asset")
        subprocess.run(["curl","--proto","=https","--proto-redir","=https","--fail","--location","--silent","--show-error","--retry","2",
                        "--max-time","120","--header","Accept: application/octet-stream",
                        f"https://api.github.com/repos/{repo}/releases/assets/{asset}","--output",str(output)],check=True)
        require(hashlib.sha256(output.read_bytes()).hexdigest()==digest,"Asset mismatch: "+name)
        if name=="dylibify":
            output.chmod(0o755)
        print("Verified:",name,digest)

if __name__ == "__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("command",choices=["check","stage","assets"])
    parser.add_argument("scratch",type=Path,help="clean, disposable LiveContainer checkout")
    args=parser.parse_args()
    {"check":check_tree, "stage":prepare, "assets":get_assets}[args.command](args.scratch.resolve(strict=True))
