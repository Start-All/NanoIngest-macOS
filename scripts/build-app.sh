#!/bin/zsh
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT_BUILD="${NANOINGEST_BUILD_DIR:-$PROJECT_ROOT/.build-release}"
PROJECT_CACHE="${NANOINGEST_MODULE_CACHE_DIR:-$PROJECT_ROOT/.module-cache-release}"
PROJECT_DIST="${NANOINGEST_DIST_DIR:-$PROJECT_ROOT/dist}"
PROJECT_ICON_BASE="$PROJECT_BUILD/NanoIngest-1024.png"
PROJECT_ICONSET="$PROJECT_BUILD/NanoIngest.iconset"
PROJECT_SIGNING_IDENTITY="${NANOINGEST_SIGNING_IDENTITY:--}"
PROJECT_VERSION="$(/usr/libexec/PlistBuddy \
    -c "Print :CFBundleShortVersionString" \
    "$PROJECT_ROOT/Packaging/Info.plist")"
PROJECT_ARCHIVE="$PROJECT_DIST/NanoIngest-$PROJECT_VERSION.zip"
PROJECT_PACKAGE_ROOT="$(mktemp -d "${TMPDIR%/}/NanoIngest-package.XXXXXX")"
PROJECT_VERIFY_ROOT="$(mktemp -d "${TMPDIR%/}/NanoIngest-verify.XXXXXX")"
PROJECT_APP="$PROJECT_PACKAGE_ROOT/NanoIngest.app"

cleanup() {
    rm -rf "$PROJECT_PACKAGE_ROOT" "$PROJECT_VERIFY_ROOT"
}
trap cleanup EXIT

if [[ -d /Library/Developer/CommandLineTools/SDKs/MacOSX15.4.sdk ]]; then
    export SDKROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX15.4.sdk
else
    export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
fi
export CLANG_MODULE_CACHE_PATH="$PROJECT_CACHE"
export SWIFTPM_MODULECACHE_OVERRIDE="$PROJECT_CACHE"

mkdir -p "$PROJECT_BUILD" "$PROJECT_CACHE" "$PROJECT_DIST"

xcrun swift build \
    --disable-sandbox \
    --scratch-path "$PROJECT_BUILD" \
    --configuration release \
    --product NanoIngest

PROJECT_BIN_PATH="$(xcrun swift build \
    --disable-sandbox \
    --scratch-path "$PROJECT_BUILD" \
    --configuration release \
    --show-bin-path)"

mkdir -p "$PROJECT_APP/Contents/MacOS" "$PROJECT_APP/Contents/Resources"
cp "$PROJECT_BIN_PATH/NanoIngest" "$PROJECT_APP/Contents/MacOS/NanoIngest"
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

xcrun swift "$PROJECT_ROOT/Packaging/IconGenerator.swift" "$PROJECT_ICON_BASE"
if [[ -d "$PROJECT_ICONSET" ]]; then
    rm -rf "$PROJECT_ICONSET"
fi
mkdir -p "$PROJECT_ICONSET"
sips -z 16 16 "$PROJECT_ICON_BASE" --out "$PROJECT_ICONSET/icon_16x16.png" >/dev/null
sips -z 32 32 "$PROJECT_ICON_BASE" --out "$PROJECT_ICONSET/icon_16x16@2x.png" >/dev/null
sips -z 32 32 "$PROJECT_ICON_BASE" --out "$PROJECT_ICONSET/icon_32x32.png" >/dev/null
sips -z 64 64 "$PROJECT_ICON_BASE" --out "$PROJECT_ICONSET/icon_32x32@2x.png" >/dev/null
sips -z 128 128 "$PROJECT_ICON_BASE" --out "$PROJECT_ICONSET/icon_128x128.png" >/dev/null
sips -z 256 256 "$PROJECT_ICON_BASE" --out "$PROJECT_ICONSET/icon_128x128@2x.png" >/dev/null
sips -z 256 256 "$PROJECT_ICON_BASE" --out "$PROJECT_ICONSET/icon_256x256.png" >/dev/null
sips -z 512 512 "$PROJECT_ICON_BASE" --out "$PROJECT_ICONSET/icon_256x256@2x.png" >/dev/null
sips -z 512 512 "$PROJECT_ICON_BASE" --out "$PROJECT_ICONSET/icon_512x512.png" >/dev/null
cp "$PROJECT_ICON_BASE" "$PROJECT_ICONSET/icon_512x512@2x.png"
xcrun swift \
    "$PROJECT_ROOT/Packaging/ICNSBuilder.swift" \
    "$PROJECT_ICONSET" \
    "$PROJECT_APP/Contents/Resources/NanoIngest.icns"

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

rm -f "$PROJECT_ARCHIVE"
# Do not store local user/group IDs, access times or extended attributes.
(
    cd "$PROJECT_PACKAGE_ROOT"
    export TZ=UTC
    find NanoIngest.app -exec touch -t "$(date -u +%Y%m%d)0000" {} +
    /usr/bin/zip -X -q -r -y "$PROJECT_ARCHIVE" NanoIngest.app
)

ditto -x -k "$PROJECT_ARCHIVE" "$PROJECT_VERIFY_ROOT"
codesign \
    --verify \
    --deep \
    --strict \
    "$PROJECT_VERIFY_ROOT/NanoIngest.app"

echo "$PROJECT_ARCHIVE"
