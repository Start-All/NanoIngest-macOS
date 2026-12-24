# NanoIngest

[简体中文](../README.md) · [Quick start](#try-one-clip) · [Stable 0.1.1](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.1) · [0.2 Preview 3](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0-preview.3) · [Changelog](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/docs/changelog.en.md) · [Report an issue](https://github.com/Start-All/NanoIngest-macOS/issues/new/choose) · [MIT](../LICENSE)

**Connect your DJI Osmo Nano and let your Mac organize new clips by capture date.** NanoIngest runs in the macOS menu bar. It copies clips to a NAS, an external drive or a local folder and uses an import ledger to avoid duplicates. By default it keeps the originals on the camera and reads each new copy back to verify its SHA-256 digest.

If your NAS is offline, the default rule queues copies on your Mac. NanoIngest delivers those copies when the share mounts again, even if the camera is disconnected.

![NanoIngest 0.2 preview during a simulated import from a camera to a NAS, with progress, speed, verification and queued files](https://raw.githubusercontent.com/Start-All/NanoIngest-macOS/0.2.0-preview.3/docs/media/transfer-en.png)

*Build 15 · Sample data* · [Overview](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/docs/media/overview-en.png) · [First setup](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/docs/media/setup-en.png) · [Import Ledger](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/docs/media/ledger-en.png) · [Offline transfer demo](#overview-and-transfer-queue)

**Build 15 demo** · [English in Dark Mode (MP4)](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.0-preview.3/NanoIngest-Motion-en.mp4) · [简体中文浅色版 (MP4)](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.0-preview.3/NanoIngest-Motion-zh-Hans.mp4) · 21 seconds with sample data

## Choose a build

| Release | Interface and permissions | Download and guide |
| --- | --- | --- |
| **Stable 0.1.1** · Build 11 | Quick Setup in Simplified Chinese. Automatic imports require Full Disk Access. | [Download ZIP](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.1.1/NanoIngest-0.1.1.zip) · [Stable guide](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.1/docs/english.md) |
| **0.2.0-preview.3** · Build 15 | English and Simplified Chinese. Grant access to the folders you choose. Track transfers, verification and the queue in one window. | [Download ZIP](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.0-preview.3/NanoIngest-0.2.0.zip) · [Release notes](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0-preview.3) |

Both downloads require **Apple Silicon and macOS 14 or later**. Both builds use ad hoc signing and have no Apple notarization. macOS may block them. You can also [build from source](#build-and-test).

The steps and screenshots below cover **Build 15**. For the earlier bilingual preview, see the [0.1.2 guide](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2-preview.1/docs/english.md).

> **Before upgrading**, finish pending transfers, quit the old app and back up `~/Library/Application Support/NanoIngest/` and the queue folder. The builds share settings and an import ledger. Run only one copy at a time. Existing deletion, replacement and notification rules still apply.

## What changed in Build 15

- NanoIngest requires **SHA-256 read-back** when replacing a file or delivering a queued copy. The same check runs before automatic removal of an original after direct import. Duplicating a rule or pairing a different source turns off deletion for that rule.
- **Camera disconnects and cleanup errors** stay visible even if a later delivery succeeds in the same run. If a saved permission points elsewhere, select the folder again.
- **Import Ledger** sorts records created in the same second correctly. Batch actions recheck the list and selection. Page and transfer titles switch instantly. The Settings highlight spans the row, and the question mark still opens Help & Access independently.
- NanoIngest distinguishes same-named SMB shares on different servers. Editing the **Telegram** token or chat ID turns off automatic sending. Check the recipient before enabling it again.

[Full changelog](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/docs/changelog.en.md) · [Compare Builds 14 and 15](https://github.com/Start-All/NanoIngest-macOS/compare/0.2.0-preview.2...0.2.0-preview.3)

## Try one clip

1. Download `NanoIngest-0.2.0.zip` and verify it using the command below. Unzip the app, move it to Applications and check **Settings → General** for `0.2.0-preview.3 (15)`.
2. Mount your share in Finder if you use a NAS. In **Overview**, click **Choose Destination**. Start with an empty folder and leave deletion off. To review the rule before importing, turn off **Auto Import** before pairing.
3. Connect the camera and choose **File Transfer → Internal Storage**. When it appears in Finder, click **Choose Camera Folder** and select `DCIM`. The default rule looks for MP4 and MOV files under `DJI_001`.
4. Grant access to the selected folders when macOS prompts. With **Auto Import** on, NanoIngest checks connected cameras after pairing. Otherwise, click **Check Now**. Test reads and writes under **Help & Access**.
5. Select a clip in **Import Ledger** and open **File Info** to check its destination and verification method. Open the copy in Finder before deciding what to do with the original.

<details>
<summary>Verify the Build 15 ZIP with SHA-256</summary>

Run this command in the folder containing the ZIP under its original name. Expect `NanoIngest-0.2.0.zip: OK`. If verification fails, stop and download the file again from the [release page](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0-preview.3).

```sh
echo '0755153e0c8d0cb5a9380f127e2e6a389404259e290ac44a75978d3a9b746712  NanoIngest-0.2.0.zip' | shasum -a 256 -c -
```

</details>

For example, a clip recorded on January 17, 2026 in the rule’s time zone keeps its filename.

```text
Camera         DCIM/DJI_001/DJI_0001.MP4
Destination    <destination>/2026/2026-01-17/DJI_0001.MP4
```

## Overview and Transfer Queue

Overview normally shows the source, destination, recent files and queue usage. During a transfer its title changes to **Auto Import**. **The ring tracks one phase of the current file.** Blue shows writing and green shows read-back. Verification may still be running after writing reaches 100%. Overview returns to its regular layout when the transfer ends. If you are on another page, you stay there.

![Two queued copies transfer from the Mac and pass read-back verification with the camera disconnected](https://raw.githubusercontent.com/Start-All/NanoIngest-macOS/0.2.0-preview.3/docs/media/offline-en.gif)

In this example two files totaling 2.35 GB resume from the Mac when the destination returns. The [demo uses sample data](demo.md#english) and compresses transfer time.

**Workspace** contains Overview, Transfer Queue and Import Ledger. **Manage** contains Import Rules and Storage & Network. Open **NanoIngest → Activity Log** in the menu bar to see events since launch. Closing the log returns you to the same page.

## Read the Import Ledger

| Ledger state | What to check |
| --- | --- |
| Imported | Open File Info to distinguish SHA-256, size only and no read-back. Older records may lack verification details. |
| Queued | The file is on your Mac. Remount the original destination or click **Resume Now**. Enabled rules can still deliver queued copies with camera Auto Import off. |
| Identical | The existing file has the same SHA-256 digest. No extra copy is needed. |
| Skipped | The rule skipped an existing name without comparing contents. Any staged copy stays on the Mac. |
| Retry pending | Reconnect the original camera. A retry replaces the file at the recorded path. Back up anything you want to keep. You can cancel a retry before staging. |
| Replacement | A staged copy is ready to replace the target. Reconnect the original destination. The camera can remain disconnected. |

Search, filter, sort by column, group by folder or select multiple rows in the ledger. Right-click and choose **Request Retransfer…** to bypass normal deduplication. **Remove Records…** keeps the files but stops automatic delivery of any associated queued copies. **A successful eject only confirms that the volume was unmounted.** Check the final copies before clearing the camera.

## Import Rules

- **Transfer mode** offers direct with offline fallback, always stage first or direct only. The default favors direct transfer and falls back to `~/Movies/NanoIngestQueue` with a 100 GB limit. Queue usage counts pending copies in the ledger. Finish pending deliveries before changing the queue or its destinations.
- **Name conflicts** default to a numbered filename if the contents differ. You can also skip or replace. NanoIngest writes a temporary file alongside the destination and verifies it before renaming. Replacements and queue deliveries always use SHA-256 read-back.
- **Delete originals** starts off. If enabled, every participating rule must allow deletion, write a new direct copy, pass a mandatory SHA-256 check and save its receipt before NanoIngest attempts removal. Staging, resuming and skipping leave camera originals in place.
- **Automatic ejection** has two independent switches. One ejects after transferring. The other waits ten seconds after a successful scan finds no new media. Both start off. All matching rules must agree to the countdown. Cancel it from Overview or the menu bar.

<details>
<summary>Folders, filenames and dates</summary>

The default templates are `{yyyy}/{yyyy-MM-dd}` and `{originalName}`. Preview the result under **Import Rules → Custom naming and dates**. By default the app tries embedded capture time, the filename, creation time, modification time and finally the current time. Each rule can choose its date source and time zone.

| Where | Fields |
| --- | --- |
| Folder or filename | `{yyyy}` `{MM}` `{dd}` `{yyyy-MM-dd}` `{yyyyMMdd}` `{HH}` `{mm}` `{ss}` `{HHmmss}` |
| Filename only | `{originalName}` `{stem}` `{extension}` |

</details>

## Troubleshooting

| Problem | Try this |
| --- | --- |
| Camera not found | Check Finder, then **Import Rules → Device matching and scan scope**. Review volume name, UUID, removable and USB filters and the relative directory. Test read access under **Help & Access**. |
| Destination offline | Review the local queue and limit in **Storage & Network**. Direct-only mode cannot stage files. If delivery stalls, check that the original rule is enabled and both the original destination and queue are accessible. |
| Automatically connect to a NAS | Mount the share, then enable **Connect to SMB when needed**. Use a URL such as `smb://nas.example/Media`. Authenticate in Finder. Bonjour defaults to the hostname. Enter the advertised service name if it differs. |
| Transfer or verification failed | Keep camera originals and staged copies. Choose **NanoIngest → Activity Log** in the menu bar to see the last 60 events since launch. Back up unreadable settings or ledger files before attempting recovery. |
| Change language | In **System Settings → General → Language & Region → Applications**, select NanoIngest and choose English or Simplified Chinese. Quit and reopen the app. |

## Settings and privacy

NanoIngest stays in the menu bar when you close the window. Manage launch at login, system notifications and Telegram in **Preferences**. This build checks access to selected locations without a blanket Full Disk Access requirement.

- **Telegram starts off.** Choose events for connection, transfer start, completion, staging, failure, queue delivery and ejection. Messages can contain device names, rule names, dates, filenames or error details. Check the bot and recipient before sending a test message.
- The local settings file stores the bot token and chat ID in plaintext. Exports omit both by default but include paths, folder bookmarks and network locations. Import only trusted backups. A settings backup excludes the ledger and media.
- Reset disables the login item and clears settings and ledger records. It keeps media and macOS permissions. It creates no backup. Files without records will no longer resume automatically.
- Use fictional paths and filenames in reports. Keep configuration files, ledger data, private media, credentials and unredacted logs out of issues. Follow the [security policy](../SECURITY.md) for private reports.

<details>
<summary>Optional Telegram setup</summary>

Create a bot with `/newbot` in `@BotFather`. Keep its token private. Send `/start` to the bot or give it permission to post in a test group or channel. Under **Preferences → Notifications**, enter the token and the chat ID or `@channelusername`. Check the recipient before sending a test message. Turn on Telegram and select only the events you need. Removing the token from this Mac does not revoke it.

</details>

## Build and test

The `main` branch builds 0.1.2 (Build 12). The commands below clone the [Build 15 source](https://github.com/Start-All/NanoIngest-macOS/tree/0.2.0-preview.3) into a new directory, leaving any existing checkout untouched.

[![0.2 preview build and tests](https://github.com/Start-All/NanoIngest-macOS/actions/workflows/ci.yml/badge.svg?branch=preview%2F0.2.0)](https://github.com/Start-All/NanoIngest-macOS/actions/workflows/ci.yml?query=branch%3Apreview%2F0.2.0)

Use a Mac with a full installation of Xcode 26 or later. The tests use temporary directories and sample data. No camera or NAS is required.

```sh
git clone --depth 1 --branch 0.2.0-preview.3 https://github.com/Start-All/NanoIngest-macOS.git NanoIngest-preview-3
cd NanoIngest-preview-3
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcrun swift test
xcrun swift run NanoIngestSelfTest
zsh scripts/build-app.sh
python3 scripts/check-package.py dist/NanoIngest-0.2.0.zip
```

[Build 15 on macOS CI](https://github.com/Start-All/NanoIngest-macOS/actions/runs/51502672706) passed 148 unit tests, 14 self-tests, localization checks and package checks. These tests did not cover physical cameras, live SMB shares, Telegram delivery or a Mac running macOS 14. Locally built ZIPs may have different digests from the published asset.

Maintained by [@Start-All](https://github.com/Start-All). See [Contributing](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/docs/contributing.en.md) and [How imports and recovery work](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/docs/architecture.md#english). Released under the [MIT license](../LICENSE).
