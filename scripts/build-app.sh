#!/bin/zsh
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT_BUILD="$PROJECT_ROOT/.build"
PROJECT_CACHE="$PROJECT_ROOT/.module-cache"
PROJECT_DIST="$PROJECT_ROOT/dist"
PROJECT_APP="$PROJECT_DIST/NanoIngest.app"
PROJECT_ICON_BASE="$PROJECT_BUILD/NanoIngest-1024.png"
PROJECT_ICONSET="$PROJECT_BUILD/NanoIngest.iconset"
PROJECT_SIGNING_IDENTITY="${NANOINGEST_SIGNING_IDENTITY:--}"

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

if [[ -d "$PROJECT_APP" ]]; then
    rm -rf "$PROJECT_APP"
fi
mkdir -p "$PROJECT_APP/Contents/MacOS" "$PROJECT_APP/Contents/Resources"
cp "$PROJECT_BIN_PATH/NanoIngest" "$PROJECT_APP/Contents/MacOS/NanoIngest"
cp "$PROJECT_ROOT/Packaging/Info.plist" "$PROJECT_APP/Contents/Info.plist"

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

# File Provider may reattach empty Finder metadata while the bundle is assembled.
# Extended attributes are not part of the code signature and must be absent for
# strict verification and distribution archives.
xattr -cr "$PROJECT_APP"

plutil -lint "$PROJECT_APP/Contents/Info.plist"
codesign --verify --deep --strict "$PROJECT_APP"

rm -f "$PROJECT_DIST/NanoIngest-1.3.1.zip"
ditto \
    -c \
    -k \
    --norsrc \
    --keepParent \
    "$PROJECT_APP" \
    "$PROJECT_DIST/NanoIngest-1.3.1.zip"

echo "$PROJECT_APP"
