# NanoIngest user guide

[Home](english.md) · [简体中文](guide.md) · [Demo](demo.md#english) · [Changelog](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.4/docs/changelog.en.md)

This guide covers **0.2.0-preview.4 (Build 16)**. For older versions, see the [0.1.1 stable guide](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.1/docs/english.md) or the [0.1.2 preview guide](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2-preview.1/docs/english.md).

[First import](#first-import) · [Overview and queue](#overview-and-transfer-queue) · [Ledger states](#read-the-import-ledger) · [Import rules](#import-rules) · [Troubleshooting](#troubleshooting) · [Settings and privacy](#settings-and-privacy) · [Build and test](#build-and-test)

## Install or upgrade

The download requires an Apple Silicon Mac with macOS 14 or later. The app uses ad hoc signing and lacks Apple notarization. macOS may block it. You can also [build from source](#build-and-test).

**If you’ve used NanoIngest before**, take these steps before switching versions.

1. Let the old version finish pending transfers, then quit it from the menu bar. Closing the window leaves it running.
2. Back up `~/Library/Application Support/NanoIngest/` and the queue folder you use. Exporting settings leaves out the ledger and media.
3. The versions share settings and an import ledger. Run only one at a time. Review deletion, replacement and notification options before connecting a camera. These settings carry over.

Download `NanoIngest-0.2.0.zip` from the [preview release](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0-preview.4). Use the command below to verify the ZIP, then unzip it and move NanoIngest to Applications. Launch it and confirm `0.2.0-preview.4 (16)` under **Settings → General**.

### Verify the Build 16 ZIP with SHA-256

Run this command in the folder containing the ZIP under its original name. Expect `NanoIngest-0.2.0.zip: OK`. If verification fails, stop and download the file again from the [release page](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0-preview.4).

```sh
echo '05596658e0e80c3a1c3277e1be4cee232073c0e1936a1d56c9d9e45ebea40012  NanoIngest-0.2.0.zip' | shasum -a 256 -c -
```

## First import

1. To start manually, turn off **Auto Import** in **Overview** first. If you use a NAS, mount the share in Finder. Click **Choose Destination**, start with an empty folder and leave deletion off.
2. Connect the camera and choose **File Transfer → Internal Storage**. When it appears in Finder, click **Choose Camera Folder** and select `DCIM`. The default rule looks for MP4 and MOV files under `DJI_001`.
3. Grant access to the selected folders when macOS prompts. With **Auto Import** on, NanoIngest checks connected cameras after pairing. With it off, **Check Now** imports all matching clips under enabled rules. Test reads and writes under **Help & Access**.
4. Select a clip in **Import Ledger** and open **File Info** to check its destination and verification method. Open the destination file in Finder to check playback.

[First setup](https://raw.githubusercontent.com/Start-All/NanoIngest-macOS/0.2.0-preview.4/docs/media/setup-en.png) · [Overview](https://raw.githubusercontent.com/Start-All/NanoIngest-macOS/0.2.0-preview.4/docs/media/overview-en.png) · [Import Ledger](https://raw.githubusercontent.com/Start-All/NanoIngest-macOS/0.2.0-preview.4/docs/media/ledger-en.png)

**Before clearing the camera**, check each final copy. Look for **Imported**, the expected path and **SHA-256 verified** under **Copy verification**. For **Queued** clips, verification covers the local copy. **Source SHA-256** alone tells you only about the original.

For example, a clip recorded on January 17, 2026 in the rule’s time zone keeps its filename.

```text
Camera         DCIM/DJI_001/DJI_0001.MP4
Destination    <destination>/2026/2026-01-17/DJI_0001.MP4
```

## Overview and Transfer Queue

Overview normally shows the source, destination, recent files and queue usage. During a transfer its title changes to **Auto Import**. **The ring tracks one phase of the current file.** Blue shows writing and green shows read-back. Verification may still be running after writing reaches 100%. Overview returns to its regular layout when the transfer ends. If you are on another page, you stay there.

![Two queued copies transfer from the Mac and pass read-back verification with the camera disconnected](https://raw.githubusercontent.com/Start-All/NanoIngest-macOS/0.2.0-preview.4/docs/media/offline-en.gif)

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

The `main` branch builds 0.1.2 (Build 12). The commands below clone the [Build 16 source](https://github.com/Start-All/NanoIngest-macOS/tree/0.2.0-preview.4) into a new directory, leaving any existing checkout untouched.

[![0.2 preview build and tests](https://github.com/Start-All/NanoIngest-macOS/actions/workflows/ci.yml/badge.svg?branch=preview%2F0.2.0)](https://github.com/Start-All/NanoIngest-macOS/actions/workflows/ci.yml?query=branch%3Apreview%2F0.2.0)

Use a Mac with a full installation of Xcode 26 or later. The tests use temporary directories and sample data. No camera or NAS is required.

```sh
git clone --depth 1 --branch 0.2.0-preview.4 https://github.com/Start-All/NanoIngest-macOS.git NanoIngest-preview-4
cd NanoIngest-preview-4
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcrun swift test
xcrun swift run NanoIngestSelfTest
zsh scripts/build-app.sh
python3 scripts/check-package.py dist/NanoIngest-0.2.0.zip
```

[Build 16 on macOS CI](https://github.com/Start-All/NanoIngest-macOS/actions/runs/51512538852) passed 151 unit tests, 14 self-tests, localization checks and package checks. These tests did not cover physical cameras, live SMB shares, Telegram delivery or a Mac running macOS 14. Locally built ZIPs may have different digests from the published asset.

Maintained by [@Start-All](https://github.com/Start-All). See [Contributing](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.4/docs/contributing.en.md) and [How imports and recovery work](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.4/docs/architecture.md#english). Released under the [MIT license](../LICENSE).
