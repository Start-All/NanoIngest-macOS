# NanoIngest changelog

[Home](../README.md) · [Releases](https://github.com/Start-All/NanoIngest-macOS/releases) · [Contributing](contributing.en.md) · [中文开发历程](../CHANGELOG.md#简体中文)

**[0.1.2 is the latest stable release](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2).** Use it for everyday imports. Versions 0.2.0 and 0.2.1 are experimental prereleases. If you run into problems with either, [switch back to 0.1.2 after separating your data](stable.md#switching-from-02).

**Installer update** · Versions 0.1.1, 0.1.2, 0.2.0 and 0.2.1 now ship as disk images. Open the DMG and drag NanoIngest to Applications. Each DMG contains the original signed app. Use the checksum on its release page.

## 0.1.2 stable · Build 12

[Download and release notes](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2) · [0.1.2 guide](stable.md#english) · [Compare with 0.1.1](https://github.com/Start-All/NanoIngest-macOS/compare/0.1.1...0.1.2)

- NanoIngest follows your macOS language preference for English or Simplified Chinese. Menus, import rules, the ledger, errors, notifications and permission prompts are localized.
- The settings export dialog warns that backups can contain Telegram credentials, chat IDs, paths and folder bookmarks. Settings and ledger formats are unchanged from 0.1.1.
- The source and app bundle include the MIT license. Automated checks cover the macOS build, self-tests, translations, package contents and metadata.

Automatic import in 0.1.2 requires Full Disk Access. Use Quick Setup to select the camera folder, destination and local queue.

## 0.2.1 experimental prerelease · Build 24

[Release notes](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.1) · [Compare with 0.2.0](https://github.com/Start-All/NanoIngest-macOS/compare/0.2.0...0.2.1) · [0.2.1 guide](guide.en.md)

- An empty camera scan waits for the queue check before starting the idle eject countdown. If a queued file fails validation, the camera stays connected and the error remains visible.
- Queue failures identify the affected clips even when copying never starts. A file missing its original SHA-256 stays in the queue while other valid files continue.
- A settings backup with no import rules can no longer replace the current configuration. Overview displays the camera permission check and any action required.
- The native macOS appearance is on by default. Turn off **Use native macOS style** in **Settings → General** for the pale blue sidebar and larger headings from 0.2.0.
- The window resizes down to 680 × 470 points. The sidebar adapts to the available width and remembers when you hide it manually. The search field stays in place when switching between Transfer Queue and Import Ledger.

**App icon update** · The 0.2.1 app was re-signed with the blue N-arrow icon. The executable code, menu bar icon and build number are unchanged. Use the [updated checksum on the release page](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.1).

Build 24 passed 171 unit tests and 14 self-tests. It reads settings saved by 0.2.0 but does not migrate 0.1.x settings.

## 0.2.0 experimental prerelease · Build 17

[Release notes](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0)

- Overview shows the camera, destination and queued files. During a transfer it shows progress, speed and verification results. Import Ledger supports search, verification details and batch retries.
- Auto Import checks access to the folders you select. Manual scans and queue delivery remain available when automatic camera checks are off.
- Queued files under enabled rules resume when the destination returns, even with the camera disconnected. Replacements, queue deliveries and direct copies followed by automatic deletion of originals require SHA-256 read-back.

**App icon update** · The 0.2.0 app was re-signed with the blue N-arrow icon. The executable code, menu bar icon and build number are unchanged. Use the [updated checksum on the release page](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0).

Build 17 passed 151 unit tests and 14 self-tests.

**Before switching versions**, finish queued transfers, quit NanoIngest from the menu bar and back up your settings, ledger and queue folder. All builds share local data. Run only one at a time and keep a separate backup for each version.

## Development on July 25, 2026

The rows follow implementation order. The test count records successful cases when each sanitized snapshot was checked during reconstruction.

| Version · Build | Change | Tests | Code |
| --- | --- | ---: | --- |
| [1.0.0 · 1](https://github.com/Start-All/NanoIngest-macOS/releases/tag/archive-1.0.0-build.1) | Imported clips on mount, organized them by date and added SHA-256 checks, duplicate detection and offline recovery. | 5 | [Source](https://github.com/Start-All/NanoIngest-macOS/tree/archive-1.0.0-build.1) |
| [1.1.0 · 2](https://github.com/Start-All/NanoIngest-macOS/releases/tag/archive-1.1.0-build.2) | Introduced Simple mode, configuration migration and Telegram. This snapshot kept the bot token in Keychain. | 6 | [Source](https://github.com/Start-All/NanoIngest-macOS/tree/archive-1.1.0-build.2) |
| [1.2.0 · 3](https://github.com/Start-All/NanoIngest-macOS/releases/tag/archive-1.2.0-build.3) | Added connection notices and moved the token to configuration. Exports started including it. | 7 | [Source](https://github.com/Start-All/NanoIngest-macOS/tree/archive-1.2.0-build.3) |
| [1.3.0 · 4](https://github.com/Start-All/NanoIngest-macOS/releases/tag/archive-1.3.0-build.4) | Added Full Disk Access guidance and read/write tests. Paused monitoring while permissions were missing. | 9 | [Source](https://github.com/Start-All/NanoIngest-macOS/tree/archive-1.3.0-build.4) |
| [1.3.1 · 5](https://github.com/Start-All/NanoIngest-macOS/releases/tag/archive-1.3.1-build.5) | Tried deriving the camera volume root from a selected subfolder. **Reverted.** | 10 | [Source](https://github.com/Start-All/NanoIngest-macOS/tree/archive-1.3.1-build.5) |
| [1.3.2 · 6](https://github.com/Start-All/NanoIngest-macOS/releases/tag/archive-1.3.2-build.6) | Changed NAS and queue folder selection to reconcile paths and bookmarks. **Reverted.** | 12 | [Source](https://github.com/Start-All/NanoIngest-macOS/tree/archive-1.3.2-build.6) |
| [1.3.0 · 4 (mount fix)](https://github.com/Start-All/NanoIngest-macOS/releases/tag/archive-1.3.0-build.4-mount-fix) | Returned to Build 4, coalesced early mount events, cleared duplicate-event state on restart and rescanned after pairing. | 10 | [Source](https://github.com/Start-All/NanoIngest-macOS/tree/archive-1.3.0-build.4-mount-fix) |
| [1.3.1 · 7](https://github.com/Start-All/NanoIngest-macOS/releases/tag/archive-1.3.1-build.7) | Fixed CFUUID conversion. Matched the device at its volume root and scoped reads to DCIM. | 11 | [Source](https://github.com/Start-All/NanoIngest-macOS/tree/archive-1.3.1-build.7) |
| [1.3.1 · 8](https://github.com/Start-All/NanoIngest-macOS/releases/tag/archive-1.3.1-build.8) | Preserved Bonjour state on repeated starts. Sent a start notice only when a real transfer or staging job began. | 12 | [Source](https://github.com/Start-All/NanoIngest-macOS/tree/archive-1.3.1-build.8) |
| [1.3.5 · 9](https://github.com/Start-All/NanoIngest-macOS/releases/tag/archive-1.3.5-build.9) | Added a ledger with same-path retries, checked SMB mount status first, grouped notifications by capture date and throttled progress updates. | 14 | [Source](https://github.com/Start-All/NanoIngest-macOS/tree/archive-1.3.5-build.9) |
| [1.3.6 · 10](https://github.com/Start-All/NanoIngest-macOS/releases/tag/archive-1.3.6-build.10) | Added an optional ten-second eject delay for idle media and waited for confirmed ejection before notifying. | 14 | [Source](https://github.com/Start-All/NanoIngest-macOS/tree/archive-1.3.6-build.10) |
| [0.1.1 · 11](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.1) | Sent Telegram messages in sequence so ejection notices follow transfer notices. The eject operation runs independently. | 14 | [Source](https://github.com/Start-All/NanoIngest-macOS/tree/0.1.1) |

## Why these changes mattered

### Pairing and the return to Build 4

The first design treated the camera volume root and the authorized media folder as a single location. The folder picker changes in Builds 5 and 6 were rolled back. The replacement waited for mount metadata to settle and handled the system UUID type explicitly. By Build 7, selecting DCIM was sufficient to authorize reading while the volume root identified the device for ejection.

[Compare the two Build 4 snapshots](https://github.com/Start-All/NanoIngest-macOS/compare/archive-1.3.0-build.4..archive-1.3.0-build.4-mount-fix) · [Build 7 volume parser](https://github.com/Start-All/NanoIngest-macOS/blob/archive-1.3.1-build.7/Sources/NanoIngestCore/VolumeDescriptionParser.swift)

### Replacing a clip at its original destination

Build 9 made the ledger editable. You can flag a file or directory for a retry. The [ledger](../Sources/NanoIngestCore/ImportDatabase.swift) stores the final relative path, including any collision suffix. The [transfer engine](../Sources/NanoIngestCore/TransferEngine.swift) reuses that path even when the replacement first waits in the local queue.

### Notification order

In Build 10, independent network requests could finish in reverse order. [Build 11](https://github.com/Start-All/NanoIngest-macOS/compare/archive-1.3.6-build.10..0.1.1) waits for the preceding message to succeed or fail before sending the next. Ejection still follows the system callback without waiting for Telegram.

## Reconstruction and privacy

- **July 25, 2026.** The original development sequence ended with the 0.1.1 package. Build 4 has two distinct snapshots. Version 1.3.1 spans Builds 5, 7 and 8. Version-only work in progress is omitted.
- **August 20, 2026.** First release of 0.1.1 (Build 11).
- **December 24, 2026.** Eleven development snapshots were reconstructed from local edits and the 0.1.1 sources. Changes were traced backwards and checked forwards. Two initial additions had only partial records. Their missing portions were inferred from later complete sources and checked against the surviving fragments. The early packages were unavailable for byte-for-byte comparison.
- **December 24, 2026.** A separate Git history was created using substitute network, device and location examples. Commit timestamps reflect the reconstruction. The rebuilt 0.1.1 has a different bundle identifier and stripped build paths. macOS may prompt again for access.

## Verification scope

The historical test counts come from temporary files and simulated inputs on Apple Silicon with Xcode 27.3 and Swift 6.4.4. Cases repeat across builds. No physical camera, live SMB share or Telegram account was used for those tests. The rebuilt 0.1.1 passed disk image and app signature checks. See [release checks](contributing.en.md#release-checks).
