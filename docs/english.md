# Import DJI Osmo Nano footage on macOS

[中文说明](../README.md) · [Download 0.1.1](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.1) · [Development history](../CHANGELOG.md) · [Report a problem](https://github.com/Start-All/NanoIngest-macOS/issues/new/choose)

NanoIngest runs in the menu bar. When macOS mounts the paired camera, NanoIngest finds new videos, sorts them by capture date and copies them to your NAS. If the NAS is offline, the default rule queues footage on your Mac until the share mounts again. The import ledger tracks which copies still need attention.

## Choose a build

Use **0.1.1 (build 11)** on Apple Silicon running macOS 14 or later. The earlier 1.x releases are reconstructed development snapshots. The interface is in Chinese. The labels below match the controls in the app.

The ZIP uses an ad hoc signature and has no Apple notarization. Automatic imports require Full Disk Access. Review the [source](../Sources) and [build locally](#build-and-test) if you prefer.

To check the original download before installing, run this command from your download directory.

```sh
shasum -a 256 NanoIngest-0.1.1.zip
```

The SHA-256 digest of the rebuilt ZIP in this repository is `0a2afbae4a653a9ee5647054e19b34a7f27873f165402b414d502deb3da962c8`. A local rebuild can have a different digest.

This build uses a new bundle identifier, `io.github.start-all.NanoIngest`. macOS may ask you to grant access again. Quit any earlier copy before starting this one. Both use the same local settings and import ledger.

## Try one clip

1. Unzip the app and move it to Applications. Open it, then choose **打开 NanoIngest** from the menu bar. Follow the permissions guide in System Settings → Privacy & Security → Full Disk Access. Return to the app and select **重新检查** to recheck.
2. Mount the share in Finder. Under **快速设置** (Quick Setup), choose an empty NAS destination and a local staging folder. Run **测试写入** for each. The default queue limit is 100 GB.
3. Connect the camera via the Multifunctional Vision Dock and select file transfer for internal storage on the camera. Click **连接并选择 Nano 的 DCIM…** and select the `DCIM` folder. Pairing starts a scan immediately. The default rule looks for MP4 and MOV files in `DJI_001` under that folder.
4. Open **导入账本** (Import Ledger). For a clip recorded on July 25, 2026 in the rule’s time zone, the default destination looks like `2026/2026-07-25/DJI_0001.MP4`. Check the copy on the NAS before clearing the camera.

| Ledger state | What to do |
| --- | --- |
| 已导入 · Imported | Check the file at the recorded destination. Reconnecting the camera normally skips processed footage. |
| 待传 · Queued | Mount the share again. **立即补传** retries queued files for enabled rules with available destinations. |
| 已跳过 · Skipped | Check the existing file. The explicit skip policy does not compare file contents. |
| 等待重传 · Retry requested | Reconnect the camera unless a copy is already queued. A retry replaces the file at the recorded target path. |

The default rule verifies the temporary copy with SHA-256 before renaming it and keeps the camera original. Leave source deletion off when trying the app. Ejection can follow staging or a skipped transfer. A successful eject alone cannot confirm that the NAS has the file.

## If nothing happens

- **Camera missing.** Confirm Finder can see the volume, then check **权限检查** (Permissions). The menu item **立即检查已挂载设备** checks mounted devices again.
- **No videos found.** Check the relative folder, allowed extensions and pairing. When access starts at `DCIM`, the relative folder is usually just `DJI_001`.
- **Share unavailable.** Connect in Finder first. For optional SMB discovery, enter your SMB URL and enable automatic connection. In **高级 → 存储与 NAS**, match the Bonjour service name to the one advertised by the NAS. Do not embed credentials in the URL.

Keep exported settings private. They can contain a plaintext Telegram bot token, chat ID, paths and macOS bookmarks. Optional notifications can send filenames and destination paths to Telegram.

## Build and test

From the repository root, use a full Xcode installation. The self-tests run against temporary files without a physical camera or NAS.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcrun swift run NanoIngestSelfTest
zsh scripts/build-app.sh
```

For 0.1.1, expect `14 passed, 0 failed` and a ZIP in `dist/`. The [transfer engine](../Sources/NanoIngestCore/TransferEngine.swift), [volume monitor](../Sources/NanoIngestApp/VolumeMonitor.swift) and [test cases](../Sources/NanoIngestSelfTest/main.swift) are useful places to start a review.

Maintained by [@Start-All](https://github.com/Start-All). Reports in English or Chinese are welcome. Include your app build, macOS version, transfer mode and a minimal example using disposable files. Omit private media, configuration exports and identifiers.
