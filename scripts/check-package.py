#!/usr/bin/env python3
"""Check the exact ZIP being distributed without extracting it or logging its contents."""
import hashlib
import plistlib
import re
import stat
import struct
import sys
from pathlib import Path, PurePosixPath
from zipfile import ZipFile


def require(condition, reason):
    if not condition:
        raise SystemExit(reason)


def check(path):
    root = "NanoIngest.app/Contents/"
    files = {
        "MacOS/NanoIngest", "Info.plist", "_CodeSignature/CodeResources",
        "Resources/NanoIngest.icns", "Resources/Assets.car", "Resources/LICENSE",
    }
    files.update(f"Resources/{lang}.lproj/{name}.strings"
                 for lang in ("en", "zh-Hans") for name in ("Localizable", "InfoPlist"))
    raw = path.read_bytes()
    with ZipFile(path) as package:
        require(not package.comment and package.testzip() is None, "ZIP integrity check failed")
        names = package.namelist()
        require(len(names) == len(set(names)), "Duplicate archive entry")
        expected = {root + name for name in files}
        directories = {str(p) + "/" for name in expected for p in PurePosixPath(name).parents
                       if str(p) != "."}
        require(set(names) - directories == expected, "Unexpected or missing package content")
        timestamps = set()
        for entry in package.infolist():
            require(not stat.S_ISLNK(entry.external_attr >> 16), "Unexpected symlink")
            # zip -X must omit extra fields in both headers, including Unix user/group IDs.
            offset = entry.header_offset
            length, extra = struct.unpack_from("<HH", raw, offset + 26)
            require(not (extra or entry.extra or entry.comment), "Unexpected ZIP metadata")
            require(raw[offset+30:offset+30+length] == entry.filename.encode(), "Header mismatch")
            timestamps.add(entry.date_time)
        require(len(timestamps) == 1 and next(iter(timestamps))[3:] == (0, 0, 0),
                "Package timestamps were not normalized")
        info = plistlib.loads(package.read(root + "Info.plist"))
        require(info == plistlib.loads(Path("Packaging/Info.plist").read_bytes()), "Wrong build info")
        require(package.read(root + "Resources/LICENSE") == Path("LICENSE").read_bytes(),
                "Missing or outdated license")
        for lang in ("en", "zh-Hans"):
            for table in ("Localizable", "InfoPlist"):
                name = f"{lang}.lproj/{table}.strings"
                require(package.read(root + "Resources/" + name) == (Path("Packaging") / name).read_bytes(),
                        "Unexpected localization data")
        binary = package.read(root + "MacOS/NanoIngest")
        icon = package.read(root + "Resources/NanoIngest.icns")
        assets = package.read(root + "Resources/Assets.car")
        require(icon[:4] == b"icns" and int.from_bytes(icon[4:8], "big") == len(icon), "Invalid ICNS")
        require(assets.startswith(b"BOMStore") and b"NanoIngest" in assets, "Missing icon catalog")
        for artifact in (binary, icon, assets):
            for text in (artifact, artifact.replace(b"\0", b"")):
                require(not re.search(rb"/(?:Users|var/folders|private/tmp|home/runner)/", text),
                        "Local build path in application")
                require(not re.search(rb"smb://[^/\s\x00]+@", text, re.I), "SMB URL contains credentials")
    print("ZIP verified. SHA-256", hashlib.sha256(raw).hexdigest())


if __name__ == "__main__":
    require(len(sys.argv) == 2, "Pass one packaged NanoIngest ZIP.")
    check(Path(sys.argv[1]))
