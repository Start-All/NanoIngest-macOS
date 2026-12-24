#!/bin/zsh
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
PROJECT_BUILD="${NANOINGEST_BUILD_DIR:-$PROJECT_ROOT/.build-release}"
PROJECT_CACHE="${NANOINGEST_MODULE_CACHE_DIR:-$PROJECT_ROOT/.module-cache-release}"
PROJECT_DIST="${NANOINGEST_DIST_DIR:-$PROJECT_ROOT/dist}"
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

export CLANG_MODULE_CACHE_PATH="$PROJECT_CACHE"
export SWIFTPM_MODULECACHE_OVERRIDE="$PROJECT_CACHE"

mkdir -p "$PROJECT_BUILD" "$PROJECT_CACHE" "$PROJECT_DIST"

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
