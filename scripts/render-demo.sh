#!/bin/zsh
# Render the actual views in a separate build without starting the app delegate.
set -euo pipefail
umask 077
root="$(cd "$(dirname "$0")/.." && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/NanoIngest-demo.XXXXXXXX")"
trap 'rm -rf "$scratch"' EXIT
out="${1:-$root/docs/media}"
mkdir -p "$out"
out="$(cd "$out" && pwd)"
cd "$scratch"
cp "$root/Package.swift" .
cp -R "$root/Sources" "$root/Tests" .
app=Sources/NanoIngestApp
cp "$root/Tools/Demo/Model.swift" "$app/SampleModel.swift"
cp "$root/Tools/Demo/View.swift" "$app/PreviewFrame.swift"
cp "$root/Tools/Demo/Render.swift" "$app/NanoIngestApp.swift"
bin="$(zsh "$root/scripts/link-app.sh" debug "$scratch/.build" "$root/Packaging/Info.plist")"
bundle="$scratch/Preview.app/Contents"
mkdir -p "$bundle/MacOS" "$bundle/Resources"
cp "$bin" "$bundle/MacOS/"
cp "$root/Packaging/Info.plist" "$bundle/"
plutil -replace CFBundleIdentifier -string io.github.start-all.NanoIngest.Demo "$bundle/Info.plist"
cp -R "$root/Packaging/"*.lproj "$bundle/Resources/"
for language in en zh-Hans; do
    locale=en_US
    [[ "$language" != zh-Hans ]] || locale=zh_CN
    mkdir "$scratch/$language"
    NANOINGEST_DATA_DIR="$scratch/$language" TZ=UTC \
        "$bundle/MacOS/NanoIngest" "$out" "$language" \
        -AppleLanguages "($language)" -AppleLocale "$locale"
done
