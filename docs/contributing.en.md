# Contributing to NanoIngest

[Stable guide](stable.md#english) · [Experimental guide](guide.en.md) · [Changelog](changelog.en.md) · [Import and recovery](architecture.md#english) · [Report a bug](https://github.com/Start-All/NanoIngest-macOS/issues/new/choose) · [中文指南](../CONTRIBUTING.md#简体中文)

English and Chinese reports are welcome. [@Start-All](https://github.com/Start-All) maintains the releases. Give both the version and build number because several early snapshots share a version. Follow the [private reporting process](../SECURITY.md) for vulnerabilities.

[0.1.2](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2) is the latest stable release. To build it, check out the `0.1.2` tag and follow the [stable build instructions](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/docs/contributing.en.md#build-and-check-locally). The code references and build instructions below cover the experimental 0.2 series on `main`.

## Reproduce a problem safely

Use an empty destination, a disposable clip and a separate queue folder. Keep deletion disabled. Report your macOS version, chip, camera connection, share availability, transfer mode, verification policy and ledger state. If an original may be at risk, preserve the camera, queued copies and ledger before changing anything. Avoid reset and replacement until you have a backup.

Use fictional paths. Exclude real footage, folder bookmarks, network names, device identifiers, chat IDs, tokens, setting exports and app data. An example folder such as `/Volumes/ExampleNAS/Clips` is enough.

## Find the relevant code

| Symptom | Start here | Check |
| --- | --- | --- |
| Missing or duplicate mounts | [ImportCoordinator](../Sources/NanoIngestApp/ImportCoordinator.swift), [VolumeMonitor](../Sources/NanoIngestApp/VolumeMonitor.swift), [VolumeDescriptionParser](../Sources/NanoIngestCore/VolumeDescriptionParser.swift) | Late metadata, UUID conversion, unmount and reconnect |
| Repeated SMB prompts or stalled discovery | [BonjourMonitor](../Sources/NanoIngestApp/BonjourMonitor.swift), [NetworkActions](../Sources/NanoIngestApp/NetworkActions.swift) | Mounted shares, permission rechecks, service reappearance |
| Incorrect date or filename | [MediaDateReader](../Sources/NanoIngestCore/MediaDateReader.swift), [TemplateRenderer](../Sources/NanoIngestCore/TemplateRenderer.swift) | Metadata, time zone boundaries, unsafe components and collisions |
| Retry, queue or duplicate problems | [TransferEngine](../Sources/NanoIngestCore/TransferEngine.swift), [ImportDatabase](../Sources/NanoIngestCore/ImportDatabase.swift) | Repeated mounts, offline recovery, same-path replacement |
| Notification order or missing details | [TelegramComposer](../Sources/NanoIngestApp/TelegramComposer.swift), [TelegramOutbox](../Sources/NanoIngestApp/TelegramOutbox.swift) | Separate device connection from transfer start. Ejection must not wait for the network. |
| Wrong workspace or counters | [ImportMonitor](../Sources/NanoIngestApp/Monitor/ImportMonitor.swift), [TransferStatistics](../Sources/NanoIngestApp/TransferStatistics.swift), [LedgerProjection](../Sources/NanoIngestApp/LedgerProjection.swift) | Empty scans, write and read-back transitions, rollback, selection under a filter |

Branch from `main`. Test experimental upgrades from 0.2.0 (Build 17) to 0.2.1 (Build 24). Before testing 0.1.2, back up settings, the ledger and queued files. [Keep each series’ data separate](guide.en.md#install-or-upgrade). Automatic migration between series is unsupported. The archive branch is for historical reference.

Add a temporary-file case to the [core](../Tests/NanoIngestCoreTests) or [app](../Tests/NanoIngestAppTests) suite and keep the existing [NanoIngestSelfTest](../Sources/NanoIngestSelfTest/main.swift) cases. Explain the original behavior, the fix, your checks and any untested hardware scenarios.

## Build and check locally

Use the full Xcode 26 toolchain or later. Adjust the path if Xcode is installed elsewhere. [CI](../.github/workflows/ci.yml) runs these checks for pushes to `main` and `preview/**` and pull requests targeting `main`.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
python3 scripts/check-privacy.py
xcrun swift scripts/check-demo.swift
xcrun swift test
xcrun swift run NanoIngestSelfTest
catalog="$(mktemp -d)"
xcrun swift build --product NanoIngest \
  -Xswiftc -emit-localized-strings \
  -Xswiftc -emit-localized-strings-path -Xswiftc "$catalog"
xcrun swift scripts/check-localizations.swift "$catalog"
zsh scripts/build-app.sh
python3 scripts/check-package.py dist/NanoIngest-0.2.1.dmg
```

Build 24 includes 171 XCTest unit tests and 14 self-tests. A failing test exits with a nonzero status. The build uses Python 3.9 or later with `venv` and pip. It installs the [pinned packaging tools](../Tools/Installer/requirements.txt) in a temporary environment. The first build needs access to PyPI or a local wheel cache.

The script reads [Info.plist](../Packaging/Info.plist), compiles the icon, bundles both languages and the license, strips local paths and signs the app. It mounts the DMG read-only, verifies the Finder layout and Applications shortcut, checks the signature and compares each file with the signed app before replacing the last good image. To select an installed signing identity, set `NANOINGEST_SIGNING_IDENTITY`. The default signature is ad hoc. Check notarization separately.

For a new message, use `String(localized:)` and add matching entries under [en.lproj](../Packaging/en.lproj) and [zh-Hans.lproj](../Packaging/zh-Hans.lproj). Preserve interpolation arguments. Render [sample screens](demo.md#english) to check text fit. Keep compiler output local because it can include source paths.

## Privacy check before a push

Stage the intended changes, then run `python3 scripts/check-privacy.py` from the repository root. To include a release draft saved outside the repository, add `--notes "$NOTES"` with `NOTES` set to its path. Repeat the option for each draft or log. The check reads the Git index and those files locally. It leaves unstaged edits out.

Look for unexpected SMB hosts, private addresses, local paths, identifiers, credentials and outdated project links. The check reports a short Git object ID, a line number and the category. To find the file locally, use `git ls-files --stage | grep "$BLOB"` after setting `BLOB` to the reported ID. Keep that output private. The script also checks the format, metadata and endings of demo images in `docs/media` and rejects unexpected binaries. Review visible content manually and run `scripts/check-package.py` on the DMG. CI repeats the checks after upload, so run them locally first.

## Hardware checks

Record each relevant check as passed, failed or untested.

- [ ] **Overview.** An empty scan keeps the current layout. Check progress, read-back and return to the idle layout. Remain on the ledger during another transfer and verify that the selected page stays put.
- [ ] **Online.** Import one known test clip. Compare source and destination with `shasum -a 256`. Check the date folder and ledger.
- [ ] **Reconnect.** Eject and reconnect. Confirm no duplicate copy appears.
- [ ] **Offline.** Disconnect the test share and import a new clip. Verify its queued status. Remount the share, then check the destination and local cleanup.
- [ ] **Replacement.** Request a retry on a disposable copy. Check the actual relative path and the retry flag.
- [ ] **Ejection and notifications.** Test the ten-second countdown and cancellation. Check notification order only with a dedicated test chat.

## Release checks

1. Verify the release tag, build number and commit. Document user-visible changes, limitations and migration steps.
2. Run the tests and relevant hardware checks. Review source, logs, screenshots and the final package for private data.
3. Compute the SHA-256 of the exact DMG. State the operating system, architecture, signing method and notarization status.
4. Download the published DMG and confirm its digest against the release page. Verify the tag target and test dragging the app into Applications. Keep 0.1.2 marked Latest. Mark 0.2.0, 0.2.1 and historical reconstructions as pre-releases.
5. Older build scripts can include local user and group IDs in archive metadata. Never distribute their output without a fresh privacy review.
