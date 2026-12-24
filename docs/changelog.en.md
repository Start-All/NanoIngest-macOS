# NanoIngest changelog

[English guide](guide.en.md) · [Contributing](contributing.en.md) · [中文开发历程](../CHANGELOG.md#简体中文)

**[0.2.1 · Build 24](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.1) is the latest stable release.** The 1.x tags describe earlier experiments. The release version changed to 0.1.1 while the internal build number continued.

## 0.2.1 stable · Build 24

[Stable release](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.1) · [Compare 0.2.0 and 0.2.1](https://github.com/Start-All/NanoIngest-macOS/compare/0.2.0...0.2.1) · [Install or upgrade](guide.en.md#install-or-upgrade)

Build 24 replaces Builds 18 and 23 under the same 0.2.1 tag. Download a fresh ZIP and verify its checksum in the [upgrade guide](guide.en.md#install-or-upgrade).

- After a scan finds no new clips, the idle eject countdown now waits for the queue check. If a queued file fails validation, the camera stays connected and the error remains visible.
- The activity log identifies the affected files when a transfer fails before copying starts. Transfer statistics classify them as queue failures.
- A settings backup with no import rules can no longer replace the current configuration.
- Overview shows when camera access is still being checked or needs attention. In the classic sidebar, **Storage & Network** fits even at the minimum width.

### Other changes in 0.2.1

- Use the default native appearance or turn off **Use native macOS style** in **Settings → General** for the pale blue sidebar and larger headings from 0.2.0.
- Keep the search field still when switching between the queue and ledger, including at intermediate window widths in English. The filter icon fills when a status filter is active.
- A queued file missing its original SHA-256 stays on this Mac. Other valid transfers can continue.
- Resize the sidebar or hide it with the toolbar button. Narrowing the window hides it automatically. Widening the window restores it if you hadn’t hidden it yourself. The minimum window size is now 680 × 470 points.
- Overview, Transfer Queue, Import Rules and Settings adapt to the available space. In narrow windows, open **More Actions** for **Check Now** and **Group by Folder** in the ledger or queue. **File Info** opens in a separate sheet.
- Switching between Import Ledger and Transfer Queue keeps the search field and shared toolbar buttons in place. Each page shows only its own records while loading.
- The original drive icon with a cloud badge returns when the menu bar app is idle. Transfer, warning and queued-file icons stay the same.

Direct upgrades support stable 0.2.0 and 0.2.1 data. Removed migrations for older settings and retired interface modes. Previews are outside the supported upgrade path. Build 24 passed 171 unit tests and 14 self-tests.

## 0.2.0 stable · Build 17

[Stable release](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0) · [Compare 0.1.1 and 0.2.0](https://github.com/Start-All/NanoIngest-macOS/compare/0.1.1...0.2.0) · [Install or upgrade](guide.en.md#install-or-upgrade)

Based on [Preview 4 · Build 16](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0-preview.4), this release passed 151 unit tests and 14 self-tests.

- Since 0.1.1, NanoIngest has added an English interface. Auto Import checks access to the folders you select and no longer requires Full Disk Access.
- Overview shows the camera, destination and queued files. During transfers it shows progress, speed and verification results. Search the Import Ledger to check how a copy was verified or request retries for several files at once.
- With Auto Import off, you can still run manual checks. Queued files under enabled rules resume automatically when the destination returns, even without the camera. Replacements, queue deliveries and direct copies followed by automatic deletion of originals require SHA-256 read-back.

**Before upgrading**, finish queued transfers, quit the old version from the menu bar and back up your settings, ledger and queue folder. Versions share local data, so run only one at a time. Review deletion, replacement and notification settings before connecting a camera. These settings carry over.

## 0.2.0 preview · Build 16

[Preview release](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0-preview.4) · [Compare Builds 15 and 16](https://github.com/Start-All/NanoIngest-macOS/compare/0.2.0-preview.3...0.2.0-preview.4) · [Import and recovery](architecture.md#english)

- The source and destination card stays in place when a camera connects, permissions refresh or a scan encounters a long filename. Repeated mount notifications no longer make the camera briefly appear disconnected.
- Overview panels switch together when a transfer starts or ends, keeping the progress ring visible. Once NanoIngest saves a record, the transfer status reads “Saved to ledger”.
- The speed chart starts a fresh line for each file and each write or read-back phase. Progress shows the final value immediately so the animation ends before the next phase.

## 0.2.0 preview · Build 15

[Preview release](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0-preview.3) · [Compare Builds 14 and 15](https://github.com/Start-All/NanoIngest-macOS/compare/0.2.0-preview.2...0.2.0-preview.3) · [Import and recovery](architecture.md#english)

- Replacements, queue deliveries and direct writes before automatic original removal require SHA-256 read-back. Retries check the recorded digest when available. Changed originals, replaced destination folders and mismatched bookmarks stop unsafe operations and preserve the source.
- Prevent folder templates and queue paths from routing files back to the camera. A later delivery in the same run can no longer hide a camera disconnect or cleanup failure.
- Sort entries saved in the same second consistently and recheck selections before bulk edits. Pausing automation preserves explicit scans. A failed ledger reset triggers settings recovery. Quitting waits for transfers and ledger edits.
- Keep Settings and Help below Workspace and Manage. Workspace now lists only Overview, Transfer Queue and Import Ledger. Open Activity Log from the NanoIngest menu in the menu bar. The Settings highlight spans the full row, including the separate Help button. Page and transfer titles change immediately while the progress ring and counters continue to animate. Adjust ledger spacing, compact queue controls and status for disabled rules and multiple destinations. Live transfers show the relevant rule and verification mode.
- Distinguish same-named SMB shares on different servers. Editing a Telegram token or chat ID disables automatic sending until you enable it again. Preserve essential details in long messages and report cleanup failures.
- Validate demo metadata, ZIP permissions and executable content. Replace an existing ZIP only after the new archive passes validation. Build 15 passed strict concurrency checks, 148 unit tests and 14 self-tests.

## 0.2.0 preview · Build 14

[Preview release](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0-preview.2) · [Compare Builds 13 and 14](https://github.com/Start-All/NanoIngest-macOS/compare/0.2.0-preview.1...0.2.0-preview.2) · [Motion demo](demo.md#english)

- The sidebar highlight moves with the selected row. Overview moves the source and destination below progress during transfers, then returns them to their original positions. A scan alone leaves the everyday layout in place.
- The ring, percentage and bytes update together. New files, destinations and verification phases start fresh without rewinding the previous gauge or carrying over its speed. The last measurement stays visible during ledger updates.
- The green completion check requires SHA-256 verification of all imported copies in the current result, with no pending transfers or errors. Ejection and network notices cannot replay it.
- With macOS Reduce Motion enabled, navigation, progress and counts update directly. Import rules and handling of originals are unchanged.

## 0.2.0 preview · Build 13

[Preview release](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0-preview.1) · [Compare Builds 12 and 13](https://github.com/Start-All/NanoIngest-macOS/compare/0.1.2-preview.1...0.2.0-preview.1) · [Import and recovery](architecture.md#english) · [Bilingual demo](demo.md#english)

- One window replaces the Simple and Advanced layouts. The sidebar groups Workspace and Manage. Overview shows devices, destinations, recent files and the queue. During writes and read-back it shows progress, throughput, route, verification and pending work in place.
- Automatic camera checks, manual scans and queue delivery operate independently. The ledger supports search, sorting, grouping, batch retries and verification details. Queued files can resume with the camera disconnected.
- Each copy checks the source, uses a unique temporary file, handles collisions and tracks the intended destination. Camera originals stay by default. Deletion requires agreement from participating rules, direct writes, SHA-256 read-back and persisted receipts. A name-only skip keeps the local copy.
- Existing settings, ledger records and duplicate keys carry over. Verification evidence is optional and unknown for older records. Unreadable files stay intact. Quit the app and back up app data and the queue before switching versions.
- Access checks use the selected folders. Automatic SMB connection and Telegram start off. Settings exports omit the token and chat ID by default. Previously enabled options still apply.
- Added a layered app icon, bilingual screenshots, queue walkthrough and automated tests. CI checks compatibility, interruption recovery, permissions, translations, demo assets and packaging. Physical camera, SMB, ejection and notification service checks remain outstanding.

## 0.1.2 preview · Build 12

[Preview release](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2-preview.1) · [Compare Builds 11 and 12](https://github.com/Start-All/NanoIngest-macOS/compare/0.1.1...0.1.2-preview.1)

- English and Simplified Chinese menus, import rules, ledger, errors, notifications and macOS permission prompts. The export dialog warns about tokens, chat IDs, paths and folder bookmarks.
- Bilingual documentation, a [simulated walkthrough](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2-preview.1/docs/demo.md#english) and a [security policy](../SECURITY.md). The source and new app bundle include the MIT license.
- CI checks macOS builds, self-tests, translations, package contents and ZIP metadata. Settings and ledger formats stay the same.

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

The historical test counts come from temporary files and simulated inputs on Apple Silicon with Xcode 27.3 and Swift 6.4.4. Cases repeat across builds. No physical camera, live SMB share or Telegram account was used for those tests. The rebuilt 0.1.1 passed archive integrity and local signature checks after extraction. See [release checks](contributing.en.md#release-checks).
