# NanoIngest

**English** · [简体中文](README.zh-Hans.md)

**Automatically import DJI Osmo Nano clips to your Mac or NAS.** After setup, connect the camera and choose **File Transfer → Internal Storage**. NanoIngest runs in the macOS menu bar, sorts new clips by capture date and verifies copies by default. You can leave the window closed.

<a name="下载"></a>

## Download

**[Download 0.1.2 for macOS · Stable (ZIP)](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.1.2/NanoIngest-0.1.2.zip)** · [Verify and install](docs/stable.md#install-and-try-one-clip) · [Release notes](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2)

Apple Silicon · macOS 14 or later · English and Simplified Chinese · MIT

Version 0.1.2 requires **Full Disk Access** for automatic imports, manual scans and queued transfers. The app is ad hoc signed and has no Apple notarization. macOS may block it from opening.

> **Use 0.1.2 for everyday imports.** If experimental 0.2.0 or 0.2.1 gives you trouble, [follow the steps to switch back to 0.1.2](docs/stable.md#switching-from-02) before launching it. Both series use the same settings and ledger folder.

## Where your clips go

Choose a destination folder. NanoIngest keeps the original filename and groups clips by year and date. Here’s where a clip recorded on January 17, 2026 would go with the default rule.

```text
Camera       DCIM/DJI_001/DJI_0001.MP4
Mac or NAS   <destination>/2026/2026-01-17/DJI_0001.MP4
```

| What happens | How 0.1.2 handles it by default |
| --- | --- |
| You reconnect the camera | The app scans `DCIM/DJI_001` for MP4 and MOV files. The Import Ledger lets it skip clips already handled by the same rule. |
| Your NAS is offline | The app queues clips on your Mac. Once the share mounts again, it can deliver those copies without the camera. |
| A filename already exists | The app compares the files. It skips identical content and keeps both versions if they differ, using a name like `DJI_0001_2.MP4`. |
| A copy finishes writing | The app reads the copy back and checks its SHA-256 against the source before giving it the final name. Originals stay on the camera. |

You can also [set up separate rules](docs/stable.md#customize-imports) for different destinations, customize filenames, request an SMB connection or eject the camera automatically. Optional macOS and [Telegram notifications](docs/stable.md#privacy-and-backups) let you follow transfers with the window closed.

![Two sample clips in the queue move from the Mac to a reconnected NAS](https://raw.githubusercontent.com/Start-All/NanoIngest-macOS/0.1.2/docs/media/offline-en.gif)

*0.1.2 · Simulated transfers.* The queue falls from two clips to zero as the NAS comes back online. [How the queue works](docs/stable.md#when-the-nas-is-offline)

<a name="第一次导入"></a>

## First import

1. **Open NanoIngest from the menu bar.** Follow the [installation and permission steps](docs/stable.md#install-and-try-one-clip). If you use a NAS, mount the share in Finder.
2. **Set the destination first.** In [Quick Setup](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/docs/media/setup-en.png), choose an empty destination and a separate local queue folder. Use **Test Write** for each.
3. **Pair the camera.** Choose **File Transfer → Internal Storage** on the Nano. Click **Select Nano DCIM…** and choose `DCIM`. Pairing starts a scan of all matching clips.
4. **Check the final copy.** Open **Import Ledger** and play the file at the destination before clearing the camera. **Queued** means the clip still needs to reach its destination.

[Understand ledger entries](docs/stable.md#read-the-import-ledger) · [Customize import rules](docs/stable.md#customize-imports) · [Troubleshoot an import](docs/stable.md#troubleshooting)

## Experimental 0.2 releases

[0.2.1 · Build 24](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.1) and [0.2.0 · Build 17](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0) are **pre-releases**. They introduce a redesigned Overview and Import Ledger, folder-specific permissions and a switch to pause automatic camera scans. The `main` branch tracks this series.

[0.2.1 experimental guide](docs/guide.en.md) · [Watch the 21-second demo](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.1/NanoIngest-Motion-en.mp4) · [Demo timeline](docs/demo.md#english)

<details>
<summary>See the 0.2.1 transfer window with sample data</summary>

![Experimental 0.2.1 copying sample clips to a NAS](docs/media/transfer-en.png)

</details>

<a name="文档与开发"></a>

## Documentation and development

- **Stable 0.1.2** · [User guide](docs/stable.md#english) · [Source](https://github.com/Start-All/NanoIngest-macOS/tree/0.1.2) · [Build 0.1.2 from source](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/docs/contributing.en.md#build-and-check-locally)
- **Development** · [Changelog](docs/changelog.en.md) · [Experimental architecture](docs/architecture.md#english) · [Build and contribute](docs/contributing.en.md) · [MIT license](LICENSE)
- **Feedback** · [Report an issue with sample data](https://github.com/Start-All/NanoIngest-macOS/issues/new/choose) · [Report a vulnerability privately](SECURITY.md)
