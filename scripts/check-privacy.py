#!/usr/bin/env python3
"""Inspect staged Git objects and optional release text without logging matched values."""
import argparse
import ipaddress
import re
import subprocess
import sys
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
    if data.startswith((b"\xff\xfe", b"\xfe\xff")):
        text = data.decode("utf-16", errors="replace")
    else:
        text = data.decode("utf-8", errors="replace")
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
        if not data.startswith((b"\x89PNG\r\n\x1a\n", b"GIF89a", b"GIF87a")):
            flagged += inspect(data, label)
    for i, draft in enumerate(args.notes, 1):
        flagged += inspect(draft.read_bytes(), f"Draft {i}")
    if not count:
        raise SystemExit("No indexed files. Run from the repository root after staging changes.")
    if flagged:
        raise SystemExit(f"Review {flagged} potential privacy issue(s) before publishing.")
    print(f"Checked {count} index entries and {len(args.notes)} drafts. Review images and archives separately.")


if __name__ == "__main__":
    try:
        main()
    except (OSError, subprocess.CalledProcessError):
        raise SystemExit("Could not read the Git index, a staged object or a release draft.") from None
