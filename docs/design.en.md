# NanoIngest 0.1.1 design and implementation

[Stable user guide](stable.md#english) · [Build history](changelog.en.md) · [Experimental 0.2.1 implementation](architecture.md#english) · [中文原文](../NanoIngest-0.1.1-design.md)

**July 25, 2026 · Build 11.** These notes describe the 0.1.1 design. The [source for this version](https://github.com/Start-All/NanoIngest-macOS/tree/0.1.1) is available under its own tag.

## Architecture

The app reacts to mount events and network discovery. The goal is to import a new clip once, recover after network outages and allow an explicit retry at the same destination. The three Swift package targets have distinct responsibilities.

| Target | Responsibility |
| --- | --- |
| `NanoIngestCore` | Settings, date and filename templates, import ledger and file transfers |
| `NanoIngestApp` | SwiftUI, menu bar, device events, Bonjour, SMB and notifications |
| `NanoIngestSelfTest` | Integration tests that run with temporary files |

Disk Arbitration reports device events. NSWorkspace provides mount notifications. Bonjour observes `_smb._tcp`. There is no periodic scan of disks, NAS shares or source directories while the app is idle.

## Ledger and explicit retries

The ledger persists duplicate detection and recovery state. An entry records the rule and device, source relative path, size, modification time, SHA-256, destination identity, actual destination relative path, staged relative path, status and any retry request time. It also stores the media date and time zone used to build the destination directory.

The UI groups entries by destination and path. You can search, filter, select an entire directory, remove entries, request or cancel retries and resume the local queue.

A retry preserves the actual destination path, including any suffix assigned on an earlier collision. When the camera reconnects, the app reads the original again, bypasses duplicate detection, writes a temporary file in the target directory and applies the selected verification policy. The verified file replaces the previous destination atomically. The retry flag clears on success. With offline staging enabled, it survives a trip through the local queue.

Removing an entry leaves the copies on the camera, Mac and NAS in place.

## Reset

Reset stops monitoring, disables the login item, clears the configuration, ledger and current UI state, restores defaults and rechecks permissions. It creates no backup. It retains media and macOS permissions. A file left in the local queue without a ledger entry cannot resume automatically.

## SMB and Bonjour

At startup, when a device matches or when a service appears, NanoIngest checks whether it actually needs an SMB connection. A request to macOS through `NSWorkspace.open` requires all five conditions.

1. Automatic SMB connection is enabled.
2. The URL is valid.
3. The enabled rule’s network destination is unavailable.
4. Mounted SMB identities have no matching server and share.
5. The repeat-request suppression interval has elapsed.

A manual connection request also checks for an existing mount. If one is present, the app updates the status and avoids another connection dialog.

Repeated starts reuse the current `NWBrowser` so a ready browser stays ready. Discovery triggers a conditional connection check and a queue pass.

## Telegram notifications

The advanced settings control each event independently. A single client sends notifications in order.

| Event | Trigger and contents |
| --- | --- |
| Device connected | At least one enabled rule matches. One notice per mounted path until unmount, with the device, matching rules and time. |
| Transfer started | Discovery and deduplication identify work. The first real transfer or staging task triggers a notice with the device, rule, task and time. A requested retry is labeled separately. |
| Transfer finished | Upload and skip counts, broken down by the capture date passed to the folder renderer in the rule’s time zone. The app reuses that value without rereading metadata. |
| Queued | New entries grouped by cause, such as an always-stage rule, unavailable destination or failed direct write. |
| Failed | File-level errors identify the file. Rule-level errors identify the rule. A count summarizes omitted errors if the message gets too long. |
| Queue resumed | The first real copy triggers a start notice with device, pending count, destination and time. A separate result reports successes by date, skips and failures, avoiding duplicate import summaries. |
| Ejected | The app requested ejection and both unmount and eject completed successfully. Manual ejection from Finder does not trigger this notice. |

The ejection event toggle defaults on within Telegram settings. The Telegram master switch still governs delivery. The message includes the device, a reason such as transfer completion or no new media, and a timestamp.

Each send waits for the previous request to finish, even if it failed. This keeps transfer and ejection notices in order while allowing the disk operation to proceed independently. Keep notification destinations private. Some notices can disclose filenames or network paths.

## Ejection with no new media

Each rule has an optional ten-second idle eject setting, off by default. The engine must match the device exactly against at least one enabled rule. Scanning must produce no pending events, and every matching rule must allow idle ejection. Read errors and missing source directories produce failure events, preventing this path.

A countdown belongs to a normalized mount path and has a unique token. Unmounting, mounting again, starting another job, stopping monitoring, resetting or editing a rule cancels the task. After ten seconds the app checks the current volume and repeats the full match against the latest configuration. It proceeds only if the rules and settings still agree.

Both ejection paths use Disk Arbitration. `VolumeMonitor` unmounts the entire disk with `DADiskUnmount` and calls `DADiskEject` after success. A dissenter or an error prevents the success notification.

## File integrity and memory use

1. Read sequentially in 4 MiB chunks.
2. Write each chunk to a temporary file while updating the source SHA-256. Release temporary Foundation objects in an autorelease pool per chunk.
3. Report initial progress immediately, throttle intermediate updates to one every 200 ms and force a final byte count.
4. With SHA-256 verification, read back the temporary destination to calculate its digest. Apply the chosen check before the final atomic move or replacement.

The changes limit temporary memory pressure and queued UI work. Build 11 retains normal filesystem caching and SHA-256 as the default.

## Menu bar, tests and distribution

The native `MenuBarExtra` keeps a stable text-only menu layout. The main window shows the filename, byte count and progress bar.

All 14 built-in tests passed for the reconstructed build. Coverage includes safe templates, MP4 dates, configuration decoding, default eject settings, volume events, Bonjour, verified transfers, deduplication, matching with no candidates, ledger reset, source errors and offline recovery. See the [test scope](changelog.en.md#verification-scope) for hardware limitations.

The Apple Silicon build has an ad hoc signature. The app on the mounted disk image must pass `codesign --verify --deep --strict`. Developer ID signing and Apple notarization remain separate distribution steps.
