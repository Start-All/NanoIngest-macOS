# NanoIngest

**English** · [简体中文](README.zh-Hans.md)

**Automatically import DJI Osmo Nano clips to your Mac or NAS.** NanoIngest runs in the menu bar, organizes new clips by capture date and uses an import ledger to skip files it has already handled. The default rule keeps camera originals and verifies copies with SHA-256.

<a name="下载"></a>

## Download

**[Download 0.1.2 for macOS · Stable (ZIP)](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.1.2/NanoIngest-0.1.2.zip)** · [Release notes](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2) · [Verify and install](docs/stable.md#english)

Apple Silicon · macOS 14 or later · English and Simplified Chinese · MIT

> **Use 0.1.2 for everyday imports. If you run into problems with experimental 0.2.0 or 0.2.1, switch back to 0.1.2.** Both series use the same settings and ledger folder. Finish pending transfers, quit the app, disconnect the camera and [back up and separate the data](docs/stable.md#switching-from-02) before switching.

The stable build requires **Full Disk Access** for automatic imports. The download is ad hoc signed and lacks Apple notarization. macOS may block it from opening.

<a name="第一次导入"></a>

## First import

1. **Choose your folders.** Mount your NAS in Finder if needed. In **Quick Setup**, select an empty destination and a local queue folder. Test write access to both.
2. **Pair the camera.** Choose **File Transfer → Internal Storage** on the camera. Use **Select Nano DCIM…** to select the `DCIM` folder. Pairing starts a scan.
3. **Verify the result.** Open **Import Ledger** and play the final copy at the destination before clearing the camera.

If your NAS is offline, the default rule queues copies on your Mac until the share is available again. **Queued** means the file still needs to reach its final destination.

![NanoIngest 0.1.2 resumes two sample clips when the NAS comes back online](https://raw.githubusercontent.com/Start-All/NanoIngest-macOS/0.1.2/docs/media/offline-en.gif)

*0.1.2 · Simulated transfers* · [Quick Setup](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/docs/media/setup-en.png) · [Stable source](https://github.com/Start-All/NanoIngest-macOS/tree/0.1.2)

## Experimental 0.2 releases

[0.2.1 · Build 24](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.1) and [0.2.0 · Build 17](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0) are **pre-releases**. They introduce a redesigned Overview and Import Ledger, folder-specific permissions and a switch to pause automatic camera scans. The `main` branch tracks this experimental series.

<details>
<summary>See the experimental interface and demo</summary>

![Experimental 0.2.1 copying sample clips to a NAS](docs/media/transfer-en.png)

[Watch the 21-second demo](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.1/NanoIngest-Motion-en.mp4) · [Demo timeline](docs/demo.md#english) · [Experimental guide](docs/guide.en.md)

</details>

<a name="文档与开发"></a>

## Documentation and development

- [Stable guide](docs/stable.md#english) · [Changelog](docs/changelog.en.md) · [How the experimental version works](docs/architecture.md#english)
- [Build and contribute](docs/contributing.en.md) · [Report an issue with sample data](https://github.com/Start-All/NanoIngest-macOS/issues/new/choose) · [Security](SECURITY.md) · [License](LICENSE)
