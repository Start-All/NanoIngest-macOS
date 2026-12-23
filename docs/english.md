# NanoIngest

[简体中文](../README.md) · [Stable download](https://github.com/Start-All/NanoIngest-macOS/releases/latest) · [Bilingual preview](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2-preview.1) · [Changelog](changelog.en.md) · [Report a problem](https://github.com/Start-All/NanoIngest-macOS/issues/new/choose) · [Security](../SECURITY.md) · [MIT](../LICENSE)

[![macOS build and tests](https://github.com/Start-All/NanoIngest-macOS/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Start-All/NanoIngest-macOS/actions/workflows/ci.yml)

**Connect your DJI Osmo Nano to your Mac and import clips to a NAS by capture date.** NanoIngest lives in the menu bar. Once you pair a camera, mounting it starts an import. The default rule keeps camera originals, verifies copies with SHA-256 and uses an import ledger to avoid duplicates.

## What happens when the NAS is offline?

One clip has reached the NAS. Two more are waiting on the Mac. Watch the queue count drop from two to zero when the share mounts again.

![Two clips wait on the Mac, resume one at a time and join the first clip on the NAS.](media/offline-en.gif)

*The preview uses the app’s SwiftUI views and fictional data. Transfer speed is simulated.* [Static overview](media/overview-en.png) · [Setup screenshot](media/setup-en.png) · [How the demo works](demo.md#english)

## Choose a build

| Build | Language | Use |
| --- | --- | --- |
| [0.1.1 · Build 11](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.1) | Simplified Chinese | Current stable release |
| [0.1.2 preview · Build 12](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2-preview.1) | English and Simplified Chinese | English interface and privacy warning before exporting settings |
| [1.x snapshots](changelog.en.md) | Simplified Chinese | Reconstructed source for earlier development work |

The bilingual build follows your language preferences. To override the language, use **System Settings → General → Language & Region → Applications**, select NanoIngest, then quit and reopen it.

Downloadable builds require **Apple Silicon and macOS 14 or later**. They use ad hoc signing and have no Apple notarization. Automatic imports require Full Disk Access. You can [build locally](#build-and-test) and review the source before granting access.

> **Switching builds?** Quit the previous copy first. Both builds use the same settings and import ledger. Finish any queued transfers before switching. macOS may request access again for the bundle identifier `io.github.start-all.NanoIngest`.

## Try one clip

1. Download the application ZIP from the release page. Run `shasum -a 256 NanoIngest-0.1.2.zip` in the download folder, substituting the filename for your build. Compare the result with that release’s digest. Unzip and move the app to Applications.
2. Choose **Open NanoIngest** (打开 NanoIngest) in the menu bar. Enable the app under **System Settings → Privacy & Security → Full Disk Access**. Return and click **Check Again** (重新检查).
3. Mount the NAS in Finder. In **Quick Setup** (快速设置), choose an empty NAS destination and a local queue folder, then use **Test Write** for each. Leave deletion of originals off.
4. Attach the camera to the Multifunctional Vision Dock, connect it to your Mac and select **File Transfer → Internal Storage** on the camera. Click **Select Nano DCIM…** (连接并选择 Nano 的 DCIM…) and choose `DCIM`. By default the app looks for MP4 and MOV files under `DJI_001`.
5. Pairing triggers a scan of mounted devices. Open **Import Ledger** (导入账本). Play a clip on the NAS and confirm its date and contents before clearing the camera.

<details>
<summary>See the camera and destination settings with sample folders</summary>

![Quick Setup with a sample DCIM folder and NAS destination](media/setup-en.png)

</details>

A clip recorded on January 1, 2026 in the rule’s time zone keeps its original filename.

```text
Camera    DCIM/DJI_001/DJI_0001.MP4
NAS       <destination>/2026/2026-01-01/DJI_0001.MP4
```

## Read the ledger

| State | What to check |
| --- | --- |
| Imported · 已导入 | The destination has a copy. The ledger normally prevents a duplicate on reconnect. |
| Queued · 待传 | A copy remains on the Mac. Mount the NAS or choose **Resume Now** (立即补传). The rule must be enabled and the target available. |
| Skipped · 已跳过 | Check the existing file. The explicit skip policy does not compare contents. |
| Retry pending · 等待重传 | Reconnect the camera unless a copy is already queued. A retry replaces the file at the recorded path. Keep a separate copy of anything you want to preserve. |

Search by filename, source, destination or rule. Select a directory to act on several clips. **Retry** bypasses normal deduplication. If the NAS drops offline under the default rule, the queued copy retains the request until replacement succeeds. **Remove from Ledger** leaves the files on disk.

**Safe ejection only confirms that macOS ejected the device.** A video may still be queued or skipped. Verify the NAS copy before erasing an original.

## Troubleshooting

Simple mode edits the first rule. All enabled rules can run. Switch to Advanced to duplicate, disable or remove rules. Disk Arbitration and NSWorkspace notify the app about mounts. NanoIngest lets volume information settle before matching and does not poll when idle.

| Problem | Try this |
| --- | --- |
| The camera doesn’t start an import | Confirm the volume appears in Finder. Check **Permissions** (权限检查) and select **Check Mounted Devices Now** from the menu bar. |
| The camera mounts but clips are missing | Check the folder relative to `DCIM`, file types and pairing. Advanced rules can also match the volume name, UUID, vendor and model. |
| The NAS won’t connect | Test the share in Finder. In Quick Setup, supply a URL such as `smb://nas.example/Media` and enable SMB connection. Under **Advanced → Storage & NAS**, match the Bonjour name to the advertised `_smb._tcp` service. Never include a password in the URL. |
| The queue won’t drain | Check rule status, permissions for both folders and free space. The default queue limit is 100 GB. Direct-only mode fails when the share is offline. |

Under **Advanced → Import Rules**, choose direct copying with an offline queue, always queuing first, or direct copying only. Default verification uses SHA-256. A name collision with different contents gets a numbered filename. The engine writes a temporary copy, applies the selected verification policy and renames it atomically.

<details>
<summary>Dates and naming</summary>

The defaults are `{yyyy}/{yyyy-MM-dd}` and `{originalName}`. With capture date preferred, the app tries embedded MP4 metadata, filename, creation time, modification time and finally the current time. Each rule can choose its time zone and date strategy.

| Where | Fields |
| --- | --- |
| Folder or filename | `{yyyy}` `{MM}` `{dd}` `{yyyy-MM-dd}` `{yyyyMMdd}` `{HH}` `{mm}` `{ss}` `{HHmmss}` |
| Filename only | `{originalName}` `{stem}` `{extension}` |

</details>

<details>
<summary>Ejection</summary>

Ejection after a transfer and ejection after ten seconds with no new media are independent. Both start off. The countdown requires a successful scan, no pending media and permission from every matching rule. Unmounting the device, restarting processing, stopping monitoring or changing rules cancels it.

</details>

<details>
<summary>Permissions, login and Telegram</summary>

Automatic monitoring, scans and queued transfers pause without Full Disk Access. Test camera reads and destination and queue writes under Permissions. macOS may also ask for accessory, network share or local network access. Quick Setup includes launch at login and macOS notifications.

1. Use `/newbot` with `@BotFather`. Keep the resulting token private.
2. Send `/start` to your bot, or allow it to post in a test group or channel.
3. In Quick Setup, enable Telegram under Notifications, enter the bot token and chat ID or `@channelusername`, and send a test message.
4. In **Advanced → Settings**, select the events you want. Device connection and transfer start are separate events.

Completion summaries use the same media dates as the NAS folders. Notifications are sent in order. Disk ejection proceeds independently. Only successful ejections initiated by the app trigger ejection notices. Failure and queue messages may include filenames, error details or destination paths.

**Settings and exports may contain the bot token in plaintext.** If you previously used the Keychain-based 1.1.0 snapshot, enter the token again.

</details>

## Files and privacy

- Settings and the ledger live in `~/Library/Application Support/NanoIngest/`. The default queue is `~/Movies/NanoIngestQueue`. Use Finder for SMB authentication.
- Keep deletion off while testing. If enabled, a successful direct transfer can remove an original even with extra verification disabled. A successful or skipped queue transfer can remove the local queued copy.
- Reset clears the configuration and ledger and disables the login item. It leaves media and system permissions in place and creates no backup. Finish the queue first. Files without records will no longer resume automatically.
- Keep exported settings, ledger files, identifiers and original media out of issue reports. Use the [security policy](../SECURITY.md) for private reports.

## Build and test

Use a full installation of Xcode. Run these commands from the repository root. The self-tests use temporary files and require no camera or NAS.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcrun swift run NanoIngestSelfTest
zsh scripts/build-app.sh
python3 scripts/check-package.py dist/NanoIngest-0.1.2.zip
```

Expect `14 passed, 0 failed` on this revision. The packaging script includes both language resources and verifies the signature before and after extraction. The resulting ZIP is in `dist/`. A local build can have a different digest from a published build.

Maintained by [@Start-All](https://github.com/Start-All). Contributions in English or Chinese are welcome. See [Contributing](contributing.en.md), [0.1.1 design notes](design.en.md) and the [MIT license](../LICENSE).
