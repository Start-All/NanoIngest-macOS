# NanoIngest

**English** · [简体中文](README.zh-Hans.md)

**Import DJI Osmo Nano footage automatically on your Mac.** When you connect the camera, NanoIngest sorts new clips by capture date on your NAS, an external drive or your Mac.

[Download for macOS](#download) · [Watch the 21-second demo](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.1/NanoIngest-Motion-en.mp4) · [User guide](docs/guide.en.md)

NanoIngest runs in the menu bar and skips clips you’ve already imported. By default, it keeps the originals on the camera and reads each copy back to verify its SHA-256 digest.

**NAS offline?** NanoIngest queues copies on your Mac by default. Mount the share again and the transfer resumes, even with the camera unplugged.

![NanoIngest copying sample clips from a camera to a NAS, with progress, speed and verification results](docs/media/transfer-en.png)

*Demo recorded with 0.2.1 Build 23 · Sample data* · [Reconnection, import and verification timeline](docs/demo.md#english)

<details>
<summary>Watch queued clips transfer when the NAS comes back online</summary>

![With the camera unplugged, NanoIngest transfers two queued clips to the NAS and verifies each copy](docs/media/offline-en.gif)

</details>

<a name="下载"></a>

## Download

**[Download NanoIngest 0.2.1 (ZIP)](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.1/NanoIngest-0.2.1.zip)** · [Release notes](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.1) · [Verify and install](docs/guide.en.md#install-or-upgrade)

**Apple Silicon · macOS 14 or later · English and Simplified Chinese**

Grant access to the camera and destination folders you select. The app is ad hoc signed. Apple hasn’t notarized it, so macOS may block it from opening.

**Build 24 replaces Builds 18 and 23 under the same 0.2.1 tag.** Download the ZIP again if you have an earlier build. Check **Settings → General** for `0.2.1 (24)`. Direct upgrades are supported from stable 0.2.0 and 0.2.1. For earlier releases or previews, [review the upgrade guide](docs/guide.en.md#install-or-upgrade) first.

Prefer the pale blue sidebar from 0.2.0? Turn off **Use native macOS style** in **Settings → General**.

<a name="第一次导入"></a>

## First import

For your first import, choose an empty destination and leave deletion of camera originals off.

1. **Choose a destination.** Mount your NAS share in Finder if needed. In **Overview**, click **Choose Destination**.
2. **Connect the camera.** Select **File Transfer → Internal Storage** on the camera. In **Overview**, click **Choose Camera Folder** and select `DCIM`. By default, NanoIngest imports new MP4 and MOV files under `DJI_001` automatically.
3. **Check the copy.** Select an **Imported** clip in **Import Ledger**. In **File Info**, check the destination path and look for **SHA-256 verified** under **Copy verification**. Open the destination file in Finder.

> **Check each final copy before clearing the camera.** For **Queued** clips, verification covers the copy on your Mac. Verification can continue after writing reaches 100%. Safe eject only confirms that the volume was unmounted. [Read the ledger states](docs/guide.en.md#read-the-import-ledger)

<a name="文档与开发"></a>

## Documentation and development

- **Using the app** · [Import rules](docs/guide.en.md#import-rules) · [Troubleshooting](docs/guide.en.md#troubleshooting) · [Settings and privacy](docs/guide.en.md#settings-and-privacy)
- **Development** · [Build from source](docs/guide.en.md#build-and-test) · [How imports work](docs/architecture.md#english) · [Changelog](docs/changelog.en.md) · [Contributing](docs/contributing.en.md) · [MIT license](LICENSE)
- **Feedback** · Use sample data when [reporting an issue](https://github.com/Start-All/NanoIngest-macOS/issues/new/choose). Follow the [security policy](SECURITY.md) to report vulnerabilities privately.
