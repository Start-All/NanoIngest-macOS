#!/bin/zsh
set -euo pipefail

PROJECT_ROOT="${0:A:h:h}"
PROJECT_BUILD="${NANOINGEST_BUILD_DIR:-$PROJECT_ROOT/.build-release}"
PROJECT_CACHE="${NANOINGEST_MODULE_CACHE_DIR:-$PROJECT_ROOT/.module-cache-release}"
PROJECT_DIST="${NANOINGEST_DIST_DIR:-$PROJECT_ROOT/dist}"
# Resolve caller-relative overrides before changing into the source or app tree.
PROJECT_BUILD="${PROJECT_BUILD:a}"
PROJECT_CACHE="${PROJECT_CACHE:a}"
PROJECT_DIST="${PROJECT_DIST:a}"
TMPDIR="${TMPDIR:-/tmp}"
export TMPDIR="${TMPDIR:a}"
PROJECT_SIGNING_IDENTITY="${NANOINGEST_SIGNING_IDENTITY:--}"
PROJECT_VERSION="$(/usr/libexec/PlistBuddy \
    -c "Print :CFBundleShortVersionString" \
    "$PROJECT_ROOT/Packaging/Info.plist")"
if [[ -z "$PROJECT_VERSION" || "$PROJECT_VERSION" == */* ]]; then
    echo "Invalid bundle version for a disk image name." >&2
    exit 1
fi
PROJECT_IMAGE="$PROJECT_DIST/NanoIngest-$PROJECT_VERSION.dmg"
if [[ -L "$PROJECT_DIST" || -L "$PROJECT_IMAGE" || ( -e "$PROJECT_IMAGE" && ! -f "$PROJECT_IMAGE" ) ]]; then
    echo "Refusing a linked output directory or a non-regular disk image destination." >&2
    exit 1
fi

PROJECT_PACKAGE_ROOT=""
PROJECT_CANDIDATE_ROOT=""
cleanup() {
    if [[ -n "$PROJECT_CANDIDATE_ROOT" ]]; then rm -rf -- "$PROJECT_CANDIDATE_ROOT"; fi
    if [[ -n "$PROJECT_PACKAGE_ROOT" ]]; then rm -rf -- "$PROJECT_PACKAGE_ROOT"; fi
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

export CLANG_MODULE_CACHE_PATH="$PROJECT_CACHE"
export SWIFTPM_MODULECACHE_OVERRIDE="$PROJECT_CACHE"

mkdir -p "$PROJECT_BUILD" "$PROJECT_CACHE" "$PROJECT_DIST"
PROJECT_PACKAGE_ROOT="$(mktemp -d "$TMPDIR/NanoIngest-package.XXXXXXXX")"
PROJECT_APP="$PROJECT_PACKAGE_ROOT/NanoIngest.app"

cd "$PROJECT_ROOT"
PROJECT_BINARY="$(zsh "$PROJECT_ROOT/scripts/link-app.sh" release "$PROJECT_BUILD" \
    "$PROJECT_ROOT/Packaging/Info.plist")"

mkdir -p "$PROJECT_APP/Contents/MacOS" "$PROJECT_APP/Contents/Resources"
cp "$PROJECT_BINARY" "$PROJECT_APP/Contents/MacOS/NanoIngest"
cp "$PROJECT_ROOT/Packaging/Info.plist" "$PROJECT_APP/Contents/Info.plist"

# Ship the permissions prompts and interface strings with the signed app.
for language in en zh-Hans; do
    source_dir="$PROJECT_ROOT/Packaging/$language.lproj"
    target_dir="$PROJECT_APP/Contents/Resources/$language.lproj"
    mkdir -p "$target_dir"
    for table in Localizable InfoPlist; do
        plutil -lint "$source_dir/$table.strings"
        cp "$source_dir/$table.strings" "$target_dir/$table.strings"
    done
done
cp "$PROJECT_ROOT/LICENSE" "$PROJECT_APP/Contents/Resources/LICENSE"

# Compile the layered icon and the compatibility ICNS from the same vectors.
minimum_system="$(/usr/libexec/PlistBuddy -c "Print :LSMinimumSystemVersion" "$PROJECT_APP/Contents/Info.plist")"
xcrun actool "$PROJECT_ROOT/Packaging/NanoIngest.icon" \
    --compile "$PROJECT_APP/Contents/Resources" --app-icon NanoIngest \
    --platform macosx --target-device mac --minimum-deployment-target "$minimum_system" \
    --output-partial-info-plist "$PROJECT_PACKAGE_ROOT/icon.plist" \
    --output-format human-readable-text --notices --warnings
for key in CFBundleIconFile CFBundleIconName; do
    [[ "$(/usr/libexec/PlistBuddy -c "Print :$key" "$PROJECT_PACKAGE_ROOT/icon.plist")" == \
       "$(/usr/libexec/PlistBuddy -c "Print :$key" "$PROJECT_APP/Contents/Info.plist")" ]]
done

# Strip local debug paths before signing the distribution copy.
xcrun strip -S "$PROJECT_APP/Contents/MacOS/NanoIngest"
if LC_ALL=C grep -aqE '/Users/|/var/folders/|/private/tmp/|/home/runner/' "$PROJECT_APP/Contents/MacOS/NanoIngest"; then
    echo "Build path found in the application binary. Refusing to package." >&2
    exit 1
fi

find "$PROJECT_APP" -type d -exec chmod 755 {} +
find "$PROJECT_APP" -type f -exec chmod 644 {} +
chmod 755 "$PROJECT_APP/Contents/MacOS/NanoIngest"
xattr -cr "$PROJECT_APP"
if [[ "$PROJECT_SIGNING_IDENTITY" == "-" ]]; then
    codesign \
        --force \
        --deep \
        --sign - \
        --identifier io.github.start-all.NanoIngest \
        "$PROJECT_APP"
else
    codesign \
        --force \
        --deep \
        --options runtime \
        --timestamp \
        --sign "$PROJECT_SIGNING_IDENTITY" \
        --identifier io.github.start-all.NanoIngest \
        "$PROJECT_APP"
fi

plutil -lint "$PROJECT_APP/Contents/Info.plist"
codesign --verify --deep --strict "$PROJECT_APP"

# Install packaging tools in a temporary environment, never into the app.
umask 022
INSTALLER="$PROJECT_ROOT/Tools/Installer"
python3 -m venv "$PROJECT_PACKAGE_ROOT/venv"
PYTHON="$PROJECT_PACKAGE_ROOT/venv/bin/python"
"$PYTHON" -m pip --disable-pip-version-check install --quiet --only-binary=:all: \
    --require-hashes -r "$INSTALLER/requirements.txt"

# Build on the destination filesystem and only replace a previous image after
# a read-only remount, signature check and comparison with the signed bundle.
PROJECT_CANDIDATE_ROOT="$(mktemp -d "$PROJECT_DIST/.NanoIngest-image.XXXXXXXX")"
PROJECT_CANDIDATE="$PROJECT_CANDIDATE_ROOT/NanoIngest-$PROJECT_VERSION.dmg"
"$PYTHON" "$INSTALLER/create.py" "$PROJECT_APP" "$PROJECT_CANDIDATE"
"$PYTHON" "$PROJECT_ROOT/scripts/check-package.py" "$PROJECT_CANDIDATE" --source-app "$PROJECT_APP"

python3 - "$PROJECT_CANDIDATE" "$PROJECT_IMAGE" <<'PY'
import os
from pathlib import Path
import sys

candidate, target = map(Path, sys.argv[1:])
# Unlike mv, replace cannot silently place the DMG inside a directory.
if target.parent.is_symlink() or target.is_symlink() or (target.exists() and not target.is_file()):
    raise SystemExit("Disk image destination changed to a link or non-regular file.")
os.replace(candidate, target)
PY

echo "$PROJECT_IMAGE"
