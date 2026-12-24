#!/usr/bin/env python3
"""Check the exact ZIP being distributed without extracting it or logging its contents."""
import hashlib
import re
import stat
import struct
import sys
import zlib
from io import BytesIO
from pathlib import Path, PurePosixPath
from zipfile import BadZipFile, ZipFile


PROJECT = Path(__file__).resolve().parents[1]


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
    require(stat.S_ISREG(path.lstat().st_mode), "Expected a regular archive file")
    raw = path.read_bytes()
    # Hash and inspect one snapshot even if a new build replaces the pathname.
    with ZipFile(BytesIO(raw)) as package:
        require(not package.comment and raw[-22:-18] == b"PK\x05\x06", "Unexpected ZIP trailer")
        names = package.namelist()
        require(len(names) == len(set(names)), "Duplicate archive entry")
        expected = {root + name for name in files}
        directories = {str(p) + "/" for name in expected for p in PurePosixPath(name).parents
                       if str(p) != "."}
        require(set(names) == expected | directories, "Unexpected or missing package content")
        require(min(entry.header_offset for entry in package.infolist()) == 0, "Unexpected ZIP prefix")
        timestamps = set()
        for entry in package.infolist():
            mode = entry.external_attr >> 16
            require(entry.create_system == 3 and (mode & 0o7000) == 0, "Invalid Unix archive mode")
            require(entry.orig_filename == entry.filename and (entry.flag_bits & 1) == 0,
                    "Invalid archive name or encrypted entry")
            require(entry.is_dir() == bool(entry.external_attr & 0x10), "Conflicting directory flags")
            if entry.is_dir():
                require(stat.S_ISDIR(mode) and mode & stat.S_IXUSR and entry.file_size == 0,
                        "Invalid archive directory")
            else:
                require(stat.S_ISREG(mode) and mode & stat.S_IRUSR and entry.file_size > 0,
                        "Invalid archive file")
                if entry.filename == root + "MacOS/NanoIngest":
                    require(mode & stat.S_IXUSR, "Application is not executable")
                else:
                    require((mode & 0o111) == 0, "Unexpected executable resource")
            # zip -X must omit extra fields in both headers, including Unix user/group IDs.
            offset = entry.header_offset
            time, date = struct.unpack_from("<HH", raw, offset + 10)
            require(time == 0 and (1980 + (date >> 9), date >> 5 & 15, date & 31) == entry.date_time[:3],
                    "Inconsistent local timestamp")
            length, extra = struct.unpack_from("<HH", raw, offset + 26)
            require(not (extra or entry.extra or entry.comment), "Unexpected ZIP metadata")
            require(raw[offset+30:offset+30+length] == entry.filename.encode(), "Header mismatch")
            timestamps.add(entry.date_time)
        require(len(timestamps) == 1 and next(iter(timestamps))[3:] == (0, 0, 0),
                "Package timestamps were not normalized")
        require(package.testzip() is None, "ZIP integrity check failed")
        require(package.read(root + "Info.plist") == (PROJECT / "Packaging/Info.plist").read_bytes(),
                "Wrong build info")
        require(package.read(root + "Resources/LICENSE") == (PROJECT / "LICENSE").read_bytes(),
                "Missing or outdated license")
        for lang in ("en", "zh-Hans"):
            for table in ("Localizable", "InfoPlist"):
                name = f"{lang}.lproj/{table}.strings"
                require(package.read(root + "Resources/" + name) == (PROJECT / "Packaging" / name).read_bytes(),
                        "Unexpected localization data")
        binary = package.read(root + "MacOS/NanoIngest")
        # link-app.sh emits a native 64-bit Mach-O with file type MH_EXECUTE.
        require(len(binary) >= 32 and binary[:4] == b"\xcf\xfa\xed\xfe"
                and struct.unpack_from("<I", binary, 12)[0] == 2, "Invalid application executable")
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
    try:
        check(Path(sys.argv[1]))
    except (BadZipFile, EOFError, OSError, RuntimeError, ValueError, struct.error, zlib.error):
        raise SystemExit("Could not verify the packaged archive.") from None
