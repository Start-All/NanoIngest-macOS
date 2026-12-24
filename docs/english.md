# NanoIngest

[简体中文](../README.md) · [Download 0.2.0-preview.3](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0-preview.3) · [Latest stable](https://github.com/Start-All/NanoIngest-macOS/releases/latest) · [Changelog](changelog.en.md) · [Report a problem](https://github.com/Start-All/NanoIngest-macOS/issues/new/choose) · [MIT](../LICENSE)

[![macOS build and tests](https://github.com/Start-All/NanoIngest-macOS/actions/workflows/ci.yml/badge.svg?branch=preview%2F0.2.0)](https://github.com/Start-All/NanoIngest-macOS/actions/workflows/ci.yml?query=branch%3Apreview%2F0.2.0)

**Connect your DJI Osmo Nano and let your Mac organize new clips by capture date.** Choose a NAS, external drive or local folder. By default, NanoIngest keeps camera originals and reads each new copy back to verify its SHA-256 digest. If the destination is offline, clips can wait on your Mac until it mounts again.

![Overview during a simulated import showing file progress, write speed, devices, verification and pending transfers](media/transfer-en.png)

[Everyday overview](media/overview-en.png) · [First setup](media/setup-en.png) · [Import Ledger](media/ledger-en.png) · [Offline transfer demo](demo.md#english)

[Watch the Build 14 demo in Dark Mode](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.0-preview.2/NanoIngest-Motion-en.mp4) · [中文浅色演示](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.0-preview.2/NanoIngest-Motion-zh-Hans.mp4)

The source and destination move below the progress ring during a transfer, then return to their original positions. Blue tracks writing and green tracks read-back. Check the Import Ledger for the verification result. To update progress directly and stop the sidebar highlight from sliding, turn on **System Settings → Accessibility → Display → Reduce motion**.

The screenshots show Build 15. **Workspace** lists Overview, Transfer Queue and Import Ledger. Overview reads **Auto Import** during a transfer. **Manage** opens Import Rules and Storage & Network. At the bottom, **Settings** opens General preferences and the question mark opens Help & Access. Both videos show the earlier Build 14 sidebar.

## Choose a build

The current preview download is **0.2.0-preview.3 · Build 15** with English and Simplified Chinese interfaces. The download requires **Apple Silicon and macOS 14 or later**. It has an ad hoc signature and no Apple notarization. macOS may block it. You can [build from source](#build-and-test). The release page lists the SHA-256 digest of the ZIP.

**Build 15** requires SHA-256 read-back for replacements, queue deliveries and direct imports before automatic removal of the originals. If a bookmark points elsewhere, select the folder again. Editing a Telegram token or chat ID turns off automatic sending. Confirm the recipient before enabling it again. [See all changes](changelog.en.md).

| Build | Use |
| --- | --- |
| [0.2.0 preview · Build 15](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0-preview.3) | Use the updated sidebar, Import Ledger and Transfer Queue to check each copy. |
| [0.1.1 stable · Build 11](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.1) | Use the original Chinese interface. See the [design notes](design.en.md). |
| [0.1.2 preview · Build 12](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2-preview.1) | Explore the previous bilingual interface. The [earlier 1.x snapshots](changelog.en.md) are for source review. |

> **Quit the previous copy before switching builds.** These versions share local settings and an import ledger. Finish pending transfers, back up `~/Library/Application Support/NanoIngest/` and keep the queue folder intact. Existing rules still apply, including deletion, replacement and notification options. Start with disposable clips and an empty destination.

## Try one clip

1. Download `NanoIngest-0.2.0.zip` from the Build 15 release page. In the download folder, run `shasum -a 256 NanoIngest-0.2.0.zip` and compare the result with the release page. Unzip and move the app to Applications.
2. Mount your share in Finder if you use a NAS. Open NanoIngest and click **Choose Destination** in **Overview**. Reopen the window from the menu bar at any time. Check **Settings → General** for version `0.2.0-preview.3 (15)`.
3. Connect the camera and select **File Transfer → Internal Storage** on the device. When it appears in Finder, click **Choose Camera Folder** and select `DCIM`. The default rule looks for MP4 and MOV files under `DJI_001`.
4. With both folders selected and **Auto Import** on, NanoIngest checks connected cameras. To review the rule first, turn off **Auto Import** before pairing, then click **Check Now** when ready. Grant access to selected locations when macOS prompts. Use **Help & Access** to test reads and writes.
5. Select the clip in **Import Ledger** and open **File Info** to check the destination and verification method. Inspect the copy in Finder before deciding what to do with the original.

For example, a clip recorded on January 17, 2026 in the rule’s time zone goes from `DCIM/DJI_001/DJI_0001.MP4` to `<destination>/2026/2026-01-17/DJI_0001.MP4` by default.

## Overview and Transfer Queue

Overview normally shows the source, destination, recent files and queue usage. When a transfer starts, the same page shows live progress. **The ring tracks one phase of the current file.** Blue shows writing. Green shows read-back verification. A file can still be under verification after writing reaches 100%. Overview returns to its regular layout when the transfer ends. If you are on another page, you stay there.

![Two simulated clips transfer from the Mac and pass read-back checks as the queue drops to zero](media/offline-en.gif)

The camera is already disconnected. Two copies totaling 2.35 GB are waiting on the Mac. They resume in order when the destination returns. All paths, permissions, files and speeds are [simulated](demo.md#english). The animation compresses time.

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

Use a full installation of Xcode 26 or later on a Mac. Run these commands from the repository root for this version. The tests use temporary files and require no camera or NAS.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcrun swift test
xcrun swift run NanoIngestSelfTest
zsh scripts/build-app.sh
python3 scripts/check-package.py dist/NanoIngest-0.2.0.zip
```

The build includes both language resources and a layered icon. The packaging script verifies the signature before and after extraction. A local ZIP may have a different digest from the published asset.

Maintained by [@Start-All](https://github.com/Start-All). See [Contributing](contributing.en.md) and [How imports and recovery work](architecture.md#english). Released under the [MIT license](../LICENSE).
