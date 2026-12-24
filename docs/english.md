# NanoIngest

[简体中文](../README.md) · [Download](#download) · [Watch the 21-second demo](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.0-preview.4/NanoIngest-Motion-en.mp4) · [User guide](guide.en.md)

**Automatically import DJI Osmo Nano footage on macOS. Organize clips by capture date on your NAS, an external drive or your Mac.**

NanoIngest runs in the menu bar. Choose the camera and destination folders once. On later connections, it checks the import ledger to skip clips you’ve already imported. By default, it keeps the camera originals and reads each copy back to verify its SHA-256 digest.

**Away from your home NAS?** The default rule queues copies on your Mac. When you mount the share again, NanoIngest delivers those copies automatically, even if you’ve unplugged the camera.

![NanoIngest copying sample clips from a camera to a NAS, with progress, speed and verification results](https://raw.githubusercontent.com/Start-All/NanoIngest-macOS/0.2.0-preview.4/docs/media/transfer-en.png)

*0.2 preview · Build 16 · Sample data* · [Reconnection, import and verification timeline](demo.md#english)

<details>
<summary>Show the animation of queued transfers when the NAS reconnects</summary>

![With the camera unplugged, NanoIngest transfers two queued clips to the NAS and verifies each copy](https://raw.githubusercontent.com/Start-All/NanoIngest-macOS/0.2.0-preview.4/docs/media/offline-en.gif)

</details>

## Download

Both downloads require **an Apple Silicon Mac running macOS 14 or later**. The app is ad hoc signed and hasn’t been notarized by Apple. macOS may block it.

| Release | Interface and access | Install |
| --- | --- | --- |
| [Stable 0.1.1](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.1) | Simplified Chinese only. Auto Import requires Full Disk Access. | [Download ZIP](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.1.1/NanoIngest-0.1.1.zip) · [Quick Setup](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.1/docs/english.md) |
| [0.2.0-preview.4](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0-preview.4) | English and Simplified Chinese. Grant access to selected folders. | [Download ZIP](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.0-preview.4/NanoIngest-0.2.0.zip) · [Verify and install](guide.en.md#install-or-upgrade) |

**Switching versions?** Finish pending transfers, quit the old app and [back up your settings, ledger and queued files](guide.en.md#install-or-upgrade). Both versions share local data. Existing deletion and replacement rules still apply. Run only one version at a time.

## First import

These steps cover the **0.2 preview**. For your first import, choose an empty destination and leave deletion of camera originals off.

1. **Choose a destination.** Mount your NAS share in Finder if needed. In **Overview**, click **Choose Destination**.
2. **Connect the camera.** Select **File Transfer → Internal Storage** on the camera. In **Overview**, click **Choose Camera Folder** and select `DCIM`. By default, NanoIngest imports new MP4 and MOV files under `DJI_001` automatically.
3. **Check the copy.** Select an **Imported** clip in **Import Ledger**. In **File Info**, check the destination path and look for **SHA-256 verified** under **Copy verification**. Open the destination file in Finder.

> **Check each final copy before clearing the camera.** For **Queued** clips, verification covers the copy on your Mac. Verification can continue after writing reaches 100%. Safe eject only confirms that the volume was unmounted. [Read the ledger states](guide.en.md#read-the-import-ledger)

## Documentation and development

- **Using the app** · [Import rules](guide.en.md#import-rules) · [Troubleshooting](guide.en.md#troubleshooting) · [Settings and privacy](guide.en.md#settings-and-privacy)
- **Development** · [Build from source](guide.en.md#build-and-test) · [How imports work](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.4/docs/architecture.md#english) · [Changelog](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.4/docs/changelog.en.md) · [Contributing](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.4/docs/contributing.en.md) · [MIT license](../LICENSE)
- **Feedback** · Use sample data when [reporting an issue](https://github.com/Start-All/NanoIngest-macOS/issues/new/choose). Follow the [security policy](../SECURITY.md) to report vulnerabilities privately.
