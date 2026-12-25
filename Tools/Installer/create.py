"""Place a signed NanoIngest bundle and an Applications shortcut in a fresh DMG."""
import subprocess
import sys
from pathlib import Path

import dmgbuild


def build(app, target):
    if app.name != "NanoIngest.app" or app.is_symlink() or not app.is_dir():
        raise SystemExit("Expected a NanoIngest application bundle.")
    if target.suffix != ".dmg" or target.exists() or target.is_symlink():
        raise SystemExit("Expected a fresh DMG destination.")
    subprocess.run(["codesign", "--verify", "--deep", "--strict", app], check=True)
    background = target.with_suffix(".tiff")
    subprocess.run(["xcrun", "swift", Path(__file__).with_name("Background.swift"), background],
                   check=True)
    # Point coordinates match Background.swift. Finder draws the real items.
    dmgbuild.build_dmg(str(target), "NanoIngest", lookForHiDPI=False, settings={
        "format": "UDZO",
        "files": [str(app)],
        "symlinks": {"Applications": "/Applications"},
        "icon": str(app / "Contents/Resources/NanoIngest.icns"),
        "background": str(background),
        "window_rect": ((160, 120), (660, 408)),
        "icon_locations": {app.name: (182, 236), "Applications": (473, 236)},
        "icon_size": 132,
        "text_size": 13,
    })


if __name__ == "__main__":
    build(*(Path(value).absolute() for value in sys.argv[1:]))
