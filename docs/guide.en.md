<a name="nanoingest-user-guide"></a>

# NanoIngest 0.2.1 · Experimental user guide

[Home](../README.md) · [简体中文](guide.md) · [Demo](demo.md#english) · [Changelog](changelog.en.md)

This guide covers [0.2.1 (Build 24)](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.1). Both this build and [0.2.0 (Build 17)](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0) are experimental pre-releases.

**If you run into trouble, use [0.1.2, the latest stable release](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2).** [Back up and separate your data](stable.md#switching-from-02) before opening 0.1.2. For a fresh installation, see the [stable guide](stable.md#install-and-try-one-clip).

[First import](#first-import) · [Overview and queue](#overview-and-transfer-queue) · [Ledger states](#read-the-import-ledger) · [Import rules](#import-rules) · [Troubleshooting](#troubleshooting) · [Settings and privacy](#settings-and-privacy) · [Build and test](#build-and-test)

## Install or upgrade

The download requires an Apple Silicon Mac with macOS 14 or later. The app uses ad hoc signing and lacks Apple notarization. macOS may block it. You can also [build from source](#build-and-test).

**Before switching versions**, protect your import history and any copies that are still on your Mac.

1. Finish pending transfers in the version that queued them. Verify the destination copies, disconnect the camera and quit NanoIngest from the menu bar. Closing the window leaves it running.
2. Back up `~/Library/Application Support/NanoIngest/` (settings and ledger) and the actual queue folder, which defaults to `~/Movies/NanoIngestQueue`. A settings export omits the ledger and media. Keep both backups private.
3. **Switching between 0.1.2 and 0.2.x?** Both series use the same folders and have no supported automatic migration. Move the existing NanoIngest support folder to a safe location outside Application Support. Start fresh with a separate queue and empty test destination, or restore a backup from the matching version.
4. Check rules, destination paths, replacement, deletion and notifications before reconnecting. A pause in 0.2.x does not disable automatic import in 0.1.2.

**Upgrading from 0.2.0?** Version 0.2.1 reads settings and queue records from 0.2.0. If settings are unreadable, 0.2.1 pauses automatic import and preserves the file.

Download `NanoIngest-0.2.1.zip` from the [0.2.1 release](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.1). Use the command below to verify the ZIP, then unzip it and move NanoIngest to Applications. Launch it and confirm `0.2.1 (24)` under **Settings → General**.

### Verify the Build 24 ZIP with SHA-256

This checksum covers the ZIP with the blue N-arrow icon. The `0.2.1` tag still contains the original icon and its earlier ZIP checksum. Run this command in the folder containing the ZIP under its original name. Expect `NanoIngest-0.2.1.zip: OK`. If verification fails, stop and download the file again from the [release page](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.1).

```sh
echo '5f9edd4b227ae22c4da5f2ef544cc744c00105a5767030303ea0e124ba27df1f  NanoIngest-0.2.1.zip' | shasum -a 256 -c -
```

## First import

1. To start manually, turn off **Auto Import** in **Overview** first. If you use a NAS, mount the share in Finder. Click **Choose Destination**, start with an empty folder and leave deletion off.
2. Connect the camera and choose **File Transfer → Internal Storage**. When it appears in Finder, click **Choose Camera Folder** and select `DCIM`. The default rule looks for MP4 and MOV files under `DJI_001`.
3. Grant access to the selected folders when macOS prompts. With **Auto Import** on, NanoIngest checks connected cameras after pairing. With it off, **Check Now** imports all matching clips under enabled rules. Test reads and writes under **Help & Access**.
4. Select a clip in **Import Ledger** and open **File Info** to check its destination and verification method. Open the destination file in Finder to check playback.

[First setup](media/setup-en.png) · [Overview](media/overview-en.png) · [Import Ledger](media/ledger-en.png)

**Before clearing the camera**, check each final copy. Look for **Imported**, the expected path and **SHA-256 verified** under **Copy verification**. For **Queued** clips, verification covers the local copy. **Source SHA-256** alone tells you only about the original.

For example, a clip recorded on January 17, 2026 in the rule’s time zone keeps its filename.

```text
Camera         DCIM/DJI_001/DJI_0001.MP4
Destination    <destination>/2026/2026-01-17/DJI_0001.MP4
```

## Overview and Transfer Queue

Overview normally shows the source, destination, recent files and queue usage. During a transfer its title changes to **Auto Import**. **The ring tracks one phase of the current file.** Blue shows writing and green shows read-back. Verification may still be running after writing reaches 100%. Overview returns to its regular layout when the transfer ends. If you are on another page, you stay there.

![Two queued copies transfer from the Mac and pass read-back verification with the camera disconnected](media/offline-en.gif)

In this example two files totaling 2.35 GB resume from the Mac when the destination returns. The [demo uses sample data](demo.md#english) and compresses transfer time.

**Workspace** contains Overview, Transfer Queue and Import Ledger. **Manage** contains Import Rules and Storage & Network. Open **NanoIngest → Activity Log** in the menu bar to see events since launch. Closing the log returns you to the same page.

Drag the sidebar divider to resize it. Narrow windows hide the sidebar automatically. Widen the window to restore it, or click the sidebar button if you hid it manually. In a narrow ledger or queue, open **More Actions** to find **Check Now** and **Group by Folder**. **File Info** opens in a sheet.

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
- **Automatic ejection** has two independent switches. One ejects after transferring. The other waits ten seconds after a successful scan finds no new media. Both start off. All matching rules must agree. The countdown waits for the queue check. A delivery or a queue validation error cancels it. An offline destination alone does not. You can cancel from Overview or the menu bar.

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
| Missing source SHA-256 | NanoIngest keeps the staged copy. Compare the file with your original or another trusted copy before removing any records. |
| Automatically connect to a NAS | Mount the share, then enable **Connect to SMB when needed**. Use a URL such as `smb://nas.example/Media`. Authenticate in Finder. Bonjour defaults to the hostname. Enter the advertised service name if it differs. |
| Transfer or verification failed | Keep camera originals and staged copies. Choose **NanoIngest → Activity Log** in the menu bar to see the last 60 events since launch. Back up unreadable settings or ledger files before attempting recovery. |
| Change language | In **System Settings → General → Language & Region → Applications**, select NanoIngest and choose English or Simplified Chinese. Quit and reopen the app. |

## Settings and privacy

**Use native macOS style** is on by default under **Settings → General**. Turn it off to use **Blue Mist**, the rounded, pale blue sidebar and larger headings from 0.2.0. You can switch while a transfer is running. The choice stays on this Mac.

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

Run the following commands from the root of the `main` checkout. The [Build 24 tag](https://github.com/Start-All/NanoIngest-macOS/tree/0.2.1) preserves the original code. To build that version with the new app icon, replace the entire `Packaging/NanoIngest.icon` directory in a clean checkout of the tag with [the icon from commit 60c780c](https://github.com/Start-All/NanoIngest-macOS/tree/60c780cf2b0fe6864371688826723ee5d0dc9b1d/Packaging/NanoIngest.icon) before building.

[![Main branch build and tests](https://github.com/Start-All/NanoIngest-macOS/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Start-All/NanoIngest-macOS/actions/workflows/ci.yml?query=branch%3Amain)

Use a Mac with a full installation of Xcode 26 or later. The tests use temporary directories and sample data. No camera or NAS is required.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcrun swift test
xcrun swift run NanoIngestSelfTest
zsh scripts/build-app.sh
python3 scripts/check-package.py dist/NanoIngest-0.2.1.zip
```

Local checks for Build 24 passed 171 unit tests, 14 self-tests, localization checks and package checks. These tests did not cover physical cameras, live SMB shares, Telegram delivery or a Mac running macOS 14. Locally built ZIPs may have different digests from the published asset.

Maintained by [@Start-All](https://github.com/Start-All). See [Contributing](contributing.en.md) and [How imports and recovery work](architecture.md#english). Released under the [MIT license](../LICENSE).
