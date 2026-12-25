#!/usr/bin/env python3
"""Verify a read-only NanoIngest installer without running its application."""
import argparse
import hashlib
import os
import plistlib
import re
import stat
import struct
import subprocess
from contextlib import contextmanager
from pathlib import Path

PROJECT = Path(__file__).resolve().parents[1]
APP = "NanoIngest.app"
ICON = "Contents/Resources/NanoIngest.icns"


def require(condition, reason):
    if not condition:
        raise SystemExit(reason)


def hdiutil(*args):
    return subprocess.run(["hdiutil", *args], check=True, capture_output=True).stdout


@contextmanager
def mounted(path):
    hdiutil("verify", "-quiet", path)
    require(plistlib.loads(hdiutil("imageinfo", "-plist", path))["Format"] == "UDZO",
            "Expected a compressed read-only image.")
    info = plistlib.loads(hdiutil("attach", "-readonly", "-nobrowse", "-noautoopen",
                                  "-owners", "off", "-plist", path))
    devices = info["system-entities"]
    # Detach the image we actually mounted, even with another NanoIngest volume present.
    device = min((e["dev-entry"] for e in devices), key=len)
    try:
        roots = [Path(e["mount-point"]) for e in devices if "mount-point" in e]
        require(len(roots) == 1 and os.statvfs(roots[0]).f_flag & os.ST_RDONLY,
                "Expected a single read-only volume.")
        yield roots[0]
    finally:
        hdiutil("detach", "-quiet", device)


def check_privacy(raw):
    for text in (raw, raw.replace(b"\0", b"")):
        require(not re.search(rb"/(?:Users|var/folders|private/tmp|home/runner)/", text),
                "Local build path in package.")
        require(not re.search(rb"smb://[^/\s\x00]+@", text, re.I), "SMB URL contains credentials.")


def manifest(app):
    require(app.is_dir() and not app.is_symlink(), "Expected an application directory.")
    entries = {}
    for path in app.rglob("*"):
        mode = path.lstat().st_mode
        name = path.relative_to(app).as_posix()
        require(not mode & 0o7000 and (stat.S_ISDIR(mode) or stat.S_ISREG(mode)),
                "Unexpected bundle entry or permission.")
        if stat.S_ISDIR(mode):
            require(mode & stat.S_IXUSR, "Unusable bundle directory.")
            entries[name] = None
        else:
            require(mode & stat.S_IRUSR and path.stat().st_size > 0, "Unreadable or empty file.")
            require(bool(mode & 0o111) == (name == "Contents/MacOS/NanoIngest"),
                    "Unexpected executable permission.")
            raw = path.read_bytes()
            check_privacy(raw)
            entries[name] = hashlib.sha256(raw).digest()
    return entries


def check_project(app, entries):
    contents = app / "Contents"
    files = {"Info.plist": PROJECT / "Packaging/Info.plist", "Resources/LICENSE": PROJECT / "LICENSE"}
    for language in ("en", "zh-Hans"):
        for table in ("Localizable", "InfoPlist"):
            name = f"{language}.lproj/{table}.strings"
            files["Resources/" + name] = PROJECT / "Packaging" / name
    expected = {"Contents/" + name for name in files}
    expected.update({"Contents/MacOS/NanoIngest", "Contents/_CodeSignature/CodeResources",
                     ICON, "Contents/Resources/Assets.car"})
    directories = {str(p) for name in expected for p in Path(name).parents if str(p) != "."}
    require(set(entries) == expected | directories, "Unexpected or missing bundle contents.")
    for name, reference in files.items():
        require((contents / name).read_bytes() == reference.read_bytes(), "Unexpected build resources.")
    catalog = (contents / "Resources/Assets.car").read_bytes()
    require(catalog.startswith(b"BOMStore") and b"NanoIngest" in catalog, "Missing icon catalog.")


def check_layout(volume, artwork):
    # Installed only in the isolated packaging environment.
    from ds_store import DSStore
    from mac_alias import Alias

    require(artwork.is_file() and (volume / ".background.tiff").read_bytes() == artwork.read_bytes(),
            "Installer artwork changed during packaging.")
    with DSStore.open(str(volume / ".DS_Store"), "r") as store:
        window = store["."]["bwsp"]
        view = store["."]["icvp"]
        alias = Alias.from_bytes(view["backgroundImageAlias"])
        require(not window["ShowToolbar"] and not window["ShowSidebar"]
                and window["WindowBounds"].endswith("{660, 408}}")
                and view["arrangeBy"] == "none" and view["iconSize"] == 132
                and view["backgroundType"] == 2 and alias.target.posix_path == "/.background.tiff"
                and store[APP]["Iloc"] == (182, 236)
                and store["Applications"]["Iloc"] == (473, 236), "Unexpected Finder layout.")


def check(path, source):
    require(stat.S_ISREG(path.lstat().st_mode), "Expected a regular DMG file.")
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    with mounted(path) as volume:
        names = {APP, "Applications", ".background.tiff", ".DS_Store", ".VolumeIcon.icns"}
        require({p.name for p in volume.iterdir()} == names, "Unexpected disk image contents.")
        require(os.readlink(volume / "Applications") == "/Applications", "Invalid Applications link.")
        for name in names - {APP, "Applications"}:
            item = volume / name
            require(stat.S_ISREG(item.lstat().st_mode) and item.stat().st_size, "Missing installer artwork.")
            check_privacy(item.read_bytes())
        app = volume / APP
        entries = manifest(app)
        info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
        require(info["CFBundleIdentifier"] == "io.github.start-all.NanoIngest"
                and path.name == f'NanoIngest-{info["CFBundleShortVersionString"]}.dmg',
                "Wrong app identifier or installer version.")
        if source:
            require(entries == manifest(source), "The packaged app differs from the signed source.")
            check_layout(volume, path.with_suffix(".tiff"))
        if not source or info["CFBundleShortVersionString"] == plistlib.loads(
                (PROJECT / "Packaging/Info.plist").read_bytes())["CFBundleShortVersionString"]:
            check_project(app, entries)
        binary = (app / "Contents/MacOS/NanoIngest").read_bytes()
        require(len(binary) >= 32 and binary[:4] == b"\xcf\xfa\xed\xfe"
                and struct.unpack_from("<I", binary, 12)[0] == 2, "Invalid app executable.")
        icon = (app / ICON).read_bytes()
        require(icon[:4] == b"icns" and int.from_bytes(icon[4:8], "big") == len(icon)
                and (volume / ".VolumeIcon.icns").read_bytes() == icon, "Invalid app or volume icon.")
        subprocess.run(["codesign", "--verify", "--deep", "--strict", app], check=True)
    require(hashlib.sha256(path.read_bytes()).hexdigest() == digest, "Image changed during verification.")
    print("DMG verified. SHA-256", digest)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("image", type=Path)
    parser.add_argument("--source-app", type=Path, help="Check against a trusted app and the adjacent build TIFF.")
    args = parser.parse_args()
    try:
        check(args.image.absolute(), args.source_app)
    except (OSError, ValueError, KeyError, subprocess.CalledProcessError, struct.error, plistlib.InvalidFileException):
        raise SystemExit("Could not verify the packaged disk image.") from None
