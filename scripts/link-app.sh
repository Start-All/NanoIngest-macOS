#!/bin/zsh
# Build the GUI for distribution or for the isolated sample renderer.
set -euo pipefail
configuration="$1"
scratch="$2"
bundle_info="$3"
export SDKROOT="$(xcrun --sdk macosx --show-sdk-path)"
sdk="$(xcrun --sdk macosx --show-sdk-version)"
minimum="$(/usr/libexec/PlistBuddy -c "Print :LSMinimumSystemVersion" "$bundle_info")"

# Some SwiftPM link jobs use the deployment target for both Mach-O versions.
# macOS selects the native controls and toolbar appearance using the linked SDK.
build_flags=(--scratch-path "$scratch" --configuration "$configuration")
xcrun swift build "$build_flags[@]" --product NanoIngest \
    -Xlinker -platform_version -Xlinker macos -Xlinker "$minimum" -Xlinker "$sdk" >&2
bin="$(xcrun swift build "$build_flags[@]" --show-bin-path)/NanoIngest"
versions="$(xcrun vtool -show-build "$bin")"
echo "$versions" | /usr/bin/awk -v os="$minimum" -v sdk="$sdk" '
    $1 == "minos" { minCount++; if ($2 != os) bad = 1 }
    $1 == "sdk" { sdkCount++; if ($2 != sdk) bad = 1 }
    END { exit (bad || !sdkCount || minCount != sdkCount) }
' || { echo "The app must target macOS $minimum and link the active SDK $sdk." >&2; exit 1; }
echo "Verified macOS target $minimum and SDK $sdk." >&2
echo "$bin"
