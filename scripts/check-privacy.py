#!/usr/bin/env python3
"""Inspect staged Git objects and optional release text without logging matched values."""
import argparse
import ipaddress
import re
import struct
import subprocess
import sys
import zlib
from io import BytesIO
from pathlib import Path
from urllib.parse import unquote

# Keep allowlists narrow. These are the fictional values used by NanoIngestSelfTest and Tools/Demo.
PROJECT = "nanoingest-macos"
TEST_UUID = "00000000-0000-4000-8000-000000000001"
VOLUMES = {"CameraDemo", "ExampleNAS", "Osmo Nano"}
LOCAL_FILES = re.compile(
    r"(?:\.env(?:\..*)?|(?:configuration|ledger|history|NanoIngest-configuration.*)\.json"
    r"|.*\.(?:p8|p12|keychain-db|stringsdata|mobileprovision))", re.I
)
PATTERNS = {
    "local user path": r"/Users/[\w.-]+|/home/[\w.-]+/[\w.-]",
    "build path": r"/(?:private/tmp|var/folders)/[\w.-]+",
    "local hostname": r"(?<![\w.-])(?:[\w-]+\.)+(?:local|lan|internal|home\.arpa)(?![\w-])",
    "URL credentials": r"\b(?:https?|smb|ssh|ftp)://[^\s/\\?#]+@",
    "bot token": r"(?<!\d)\d{6,14}:[A-Za-z0-9_-]{30,}",
    "access key": r"\b(?:gh[pousr]_|github_pat_|sk-)[\w-]{24,}|-{5}BEGIN [A-Z ]*PRIVATE KEY-{5}",
}
RULES = [(name, re.compile(pattern, re.I)) for name, pattern in PATTERNS.items()]
SETTING = re.compile(
    r"""\b(botToken|bonjourServiceName|chatID)["']?\s*(?::\s*String\s*)?[:=]\s*["']([^"'\r\n]+)["']""",
    re.I,
)
SMB = re.compile(r"""\bsmb:/{2}(?!\[\^)([^\s/\\'"?#<>]+)""", re.I)
REPOSITORY = re.compile(r"\b(?:github\.com|raw\.githubusercontent\.com)/start-all/([\w.-]+)", re.I)
VOLUME = re.compile(r"""/Volumes/(?=[\w.-])([^/'"\r\n]+)""")
UUID = re.compile(r"\b[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}\b", re.I)
IP = re.compile(
    r"(?<![\d.])(?:\d{1,3}\.){3}\d{1,3}(?!\d|\.\d)"
    r"|\b(?:f[cd][\da-f]{2}|fe[89ab][\da-f]):[\da-f:.]+|\[([:\da-f.]+)\]", re.I
)

# Match the output of Tools/Demo/Render.swift, not arbitrary files with an image signature.
DEMOS = {
    f"docs/media/{scene}-{language}." + ("gif" if scene in ("import", "offline") else "png")
    for scene in ("setup", "overview", "transfer", "ledger", "import", "offline")
    for language in ("en", "zh-Hans")
}
PNG = b"\x89PNG\r\n\x1a\n"
GIF = (b"GIF87a", b"GIF89a")


def require(condition):
    if not condition:
        raise ValueError


def check_png(stream):
    def chunk():
        size, kind = struct.unpack(">I4s", stream.read(8))
        payload = stream.read(size)
        crc, = struct.unpack(">I", stream.read(4))
        require(zlib.crc32(payload, zlib.crc32(kind)) == crc)
        return kind, payload

    require(stream.read(8) == PNG)
    kind, header = chunk()
    width, height, fmt = struct.unpack(">II5s", header)
    require(kind == b"IHDR" and fmt == b"\x08\x02\0\0\0")  # 8-bit RGB, no interlace
    require(900 <= width <= 4096 and 580 <= height <= 4096)
    kind, payload = chunk()
    if kind == b"sRGB":
        require(payload == b"\0")
        kind, payload = chunk()
    if kind == b"eXIf":
        # ImageIO writes a TIFF header with only PixelXDimension and PixelYDimension.
        expected = (struct.pack(">2sHIH", b"MM", 42, 8, 1)
                    + struct.pack(">HHIIIH", 0x8769, 4, 1, 26, 0, 2)
                    + struct.pack(">HHII", 0xA002, 4, 1, width)
                    + struct.pack(">HHIII", 0xA003, 4, 1, height, 0))
        require(payload == expected)
        kind, payload = chunk()
    decoder = zlib.decompressobj()
    remaining = height * (1 + 3 * width)
    while kind == b"IDAT":
        remaining -= len(decoder.decompress(payload, remaining + 1))
        require(remaining >= 0 and not decoder.unused_data)
        kind, payload = chunk()
    require(decoder.eof and not remaining and (kind, payload) == (b"IEND", b""))


def check_gif_pixels(stream, pixels):
    # ImageIO uses an 8-bit palette. Track LZW string lengths without rendering
    # pixels so data after the end code cannot be hidden in the last sub-block.
    require(stream.read(1) == b"\x08")
    data = bytearray()
    while size := stream.read(1)[0]:
        data.extend(stream.read(size))
    lengths = [1] * 4096
    bits = 0
    width = 9
    next_code = 258
    previous = 0
    while bits + width <= len(data) * 8:
        offset = bits // 8
        code = int.from_bytes(data[offset:offset+3], "little") >> (bits % 8) & ((1 << width) - 1)
        bits += width
        require(offset or code == 256)  # First code clears the dictionary.
        if code == 257:
            require(pixels == 0 and len(data) == (bits + 7) // 8)
            require(not bits % 8 or not (data[-1] >> (bits % 8)))
            return
        if code == 256:
            width, next_code, previous = 9, 258, 0
            continue
        require(code <= next_code and (previous or code < 256))
        if previous and next_code < 4096:
            lengths[next_code] = previous + 1
            next_code += 1
            if next_code == 1 << width and width < 12:
                width += 1
        previous = lengths[code]
        pixels -= previous
        require(pixels >= 0)
    raise ValueError


def check_gif(stream):
    require(stream.read(6) in GIF)
    width, height, flags = struct.unpack("<HH3s", stream.read(7))
    require(900 <= width <= 4096 and 580 <= height <= 4096 and flags == b"\xf7\0\0")
    stream.read(256 * 3)  # Global palette
    loop = b"\x21\xff\x0bNETSCAPE2.0\x03\x01\0\0\0"
    require(stream.read(len(loop)) == loop)
    frames = 0
    while (marker := stream.read(1)) == b"\x21":
        require(frames < 120)
        # Only graphics controls followed immediately by an image are allowed.
        require(stream.read(3) == b"\xf9\x04\x05")
        delay, = struct.unpack("<H", stream.read(2))
        require(0 < delay <= 500 and stream.read(3) == b"\xff\0\x2c")
        x, y, w, h, flags = struct.unpack("<HHHHB", stream.read(9))
        require(w and h and x + w <= width and y + h <= height and not flags)
        check_gif_pixels(stream, w * h)
        frames += 1
    require(frames >= 2 and marker == b"\x3b")


def valid_demo(data, name):
    stream = BytesIO(data)
    try:
        (check_png if name.endswith(".png") else check_gif)(stream)
        return not stream.read(1)
    except (ValueError, IndexError, struct.error, zlib.error):
        return False


def findings(line):
    text = unquote(line.replace("\\/", "/"))
    for name, pattern in RULES:
        if pattern.search(text):
            yield name
    for key, value in SETTING.findall(text):
        if (key.casefold(), value) != ("chatid", "123456"):
            yield "nonempty private setting"
    for host in SMB.findall(text):
        if host.rstrip(".,)").casefold() not in {"nas.example", "…"}:
            yield "unexpected SMB host"
    if any(v not in VOLUMES for v in VOLUME.findall(text)):
        yield "unexpected volume"
    if any(u != TEST_UUID for u in UUID.findall(text)):
        yield "device identifier"
    for value in REPOSITORY.findall(text):
        repo = value.rstrip(".").casefold()
        if repo.startswith("nanoingest") and repo not in {PROJECT, PROJECT + ".git"}:
            yield "unexpected project link"
    for match in IP.finditer(text):
        try:
            address = ipaddress.ip_address((match.group(1) or match.group(0)).rstrip("."))
        except ValueError:
            continue
        if address.is_private or address.is_link_local or address.is_loopback:
            yield "private address"


def inspect(data, label):
    encoding = "utf-16" if data.startswith((b"\xff\xfe", b"\xfe\xff")) else "utf-8-sig"
    try:
        text = data.decode(encoding)
        require(not text.startswith(("GIF87a", "GIF89a")))
        require(not re.search(r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f-\x9f]", text))
    except ValueError:
        print(label + " — unexpected binary or invalid text", file=sys.stderr)
        return 1
    matches = 0
    for number, line in enumerate(text.splitlines(), 1):
        for reason in sorted(set(findings(line))):
            print(f"{label} line {number} — {reason}", file=sys.stderr)
            matches += 1
    return matches


def git(*args):
    return subprocess.check_output(["git", *args], stderr=subprocess.DEVNULL)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--notes", action="append", default=[], type=Path,
                        help="also scan a local release draft or log (repeatable)")
    args = parser.parse_args()
    if git("rev-parse", "--show-prefix").strip():
        raise SystemExit("Run from the repository root to check the entire index.")
    flagged = 0
    count = 0
    for entry in git("ls-files", "--stage", "-z").split(b"\0"):
        if not entry:
            continue
        attr, raw_name = entry.split(b"\t", 1)
        mode, oid, stage = attr.decode("ascii").split()
        if stage != "0" or mode == "160000":
            raise SystemExit("Resolve conflicts and review submodules separately before publishing.")
        label = "Git blob " + oid[:12]
        filename = raw_name.decode("utf-8", errors="replace")
        if LOCAL_FILES.fullmatch(Path(filename).name) or any(findings(filename)):
            print(label + " — local file or identifier in filename", file=sys.stderr)
            flagged += 1
        data = git("cat-file", "blob", oid)
        count += 1
        if filename in DEMOS:
            if mode != "100644" or not valid_demo(data, filename):
                print(label + " — unexpected demo format, metadata or trailing data", file=sys.stderr)
                flagged += 1
        elif filename.lower().endswith((".png", ".gif")) or filename.startswith("docs/media/"):
            print(label + " — unexpected image or demo file", file=sys.stderr)
            flagged += 1
        else:
            flagged += inspect(data, label)
    for i, draft in enumerate(args.notes, 1):
        flagged += inspect(draft.read_bytes(), f"Draft {i}")
    if not count:
        raise SystemExit("No indexed files. Run from the repository root after staging changes.")
    if flagged:
        raise SystemExit(f"Review {flagged} potential privacy issue(s) before publishing.")
    print(f"Checked {count} index entries and {len(args.notes)} drafts. Review visible image content separately.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, subprocess.CalledProcessError):
        raise SystemExit("Could not read the Git index, a staged object or a release draft.") from None
