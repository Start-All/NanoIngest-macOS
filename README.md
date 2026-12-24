<h1 align="center">
  <a name="nanoingest"></a>
  <img src="docs/artwork/banner.svg" width="100%" alt="NanoIngest">
</h1>

<p align="center">
  <strong>Automatically import DJI Osmo Nano clips to your Mac&nbsp;or&nbsp;NAS.</strong><br>
  NanoIngest runs in the menu bar, even with the window closed.
</p>

<a name="download"></a>
<a name="下载"></a>

<p align="center">
  <a href="https://github.com/Start-All/NanoIngest-macOS/releases/download/0.1.2/NanoIngest-0.1.2.zip"><img src="docs/artwork/download-en.svg" width="244" alt="Download NanoIngest 0.1.2 for macOS (ZIP)"></a><br>
  <sub><a href="https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2"><strong>0.1.2 Stable</strong></a> &nbsp; · &nbsp; Apple silicon &nbsp; · &nbsp; macOS 14+ &nbsp; · &nbsp; ZIP</sub>
</p>

<p align="center">
  <a href="docs/stable.md#install-and-try-one-clip">Install</a> &nbsp;·&nbsp;
  <a href="docs/stable.md#english">Guide</a> &nbsp;·&nbsp;
  <a href="docs/stable.md#switching-from-02">Using 0.2?</a> &nbsp;·&nbsp;
  <a href="README.zh-Hans.md" lang="zh-Hans">简体中文</a>
</p>

## Where your clips go

Clips go to **the folder you choose in Quick Setup**, either on your Mac or on a NAS share mounted in Finder. By default, NanoIngest imports new MP4 and MOV clips and keeps their original filenames.

<p>
  <img align="left" src="docs/artwork/organize.svg" width="48" alt="">
  <strong>Sorted by capture date</strong><br>
  One folder for each day you film.
</p>

<p>
  <img align="left" src="docs/artwork/verify.svg" width="48" alt="">
  <strong>Originals kept by default</strong><br>
  Copies verified with SHA-256.
</p>

<p>
  <img align="left" src="docs/artwork/queue.svg" width="48" alt="">
  <strong>Offline queue on your Mac</strong><br>
  Remount your NAS to resume.
</p>

<details>
<summary>How do I find a clip in Finder?</summary>

Search for the filename in [Import Ledger](docs/stable.md#read-the-import-ledger). The **Imported** entry shows where NanoIngest saved the copy.

For example, suppose you chose **Trips** as your destination. To find a clip shot on January 17, 2026, open **Trips**, then the year folder **2026**, then the day folder **2026-01-17**. The default rule creates both folders for you.

</details>

<p align="center">
  <a href="https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/docs/demo.md#english"><img src="https://raw.githubusercontent.com/Start-All/NanoIngest-macOS/0.1.2/docs/media/offline-en.gif" width="560" alt="In 0.1.2, two queued clips transfer from the Mac when the NAS reconnects. The queue drops to zero."></a><br>
  <sub>0.1.2 &nbsp; · &nbsp; Simulated transfers &nbsp; · &nbsp; <a href="docs/stable.md#when-the-nas-is-offline">Resume without the camera</a></sub>
</p>

<a name="第一次导入"></a>

## First import

We recommend **0.1.2** for everyday use. This version needs **Full Disk Access** to scan and transfer files. The app is ad hoc signed and has no Apple notarization, so macOS may block it. [Verify the ZIP and review permissions](docs/stable.md#install-and-try-one-clip).

1. **Choose your folders.** Click the drive with a cloud in the menu bar to open NanoIngest. For a NAS, mount the share in Finder first. In [Quick Setup](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/docs/media/setup-en.png), choose an empty destination and a separate local queue folder. Use **Test Write** for both.
2. **Pair your camera.** Connect the Nano via its Vision Dock and select **File Transfer → Internal Storage**. Click **Select Nano DCIM…** and choose `DCIM`. Pairing immediately scans all matching clips.
3. **Check the result.** Find the clip in [Import Ledger](docs/stable.md#read-the-import-ledger) and play the destination copy before clearing the camera. **Queued** means delivery is still pending.

<details>
<summary><strong>Which files are skipped on the next import?</strong></summary>

The default rule scans `DCIM/DJI_001` and keeps original filenames. The ledger skips clips already handled by that rule. If a filename already exists, NanoIngest compares the content. It skips identical files and gives different clips separate names such as `DJI_0001_2.MP4`.

For new copies, NanoIngest reads the file back and compares its SHA-256 with the source before assigning the final name.

[Troubleshoot an import](docs/stable.md#troubleshooting)

</details>

<details>
<summary><strong>Can I change the filenames and import rules?</strong></summary>

Choose a folder and naming template for each destination. You can also request an SMB connection, eject the camera automatically and follow transfers through macOS or Telegram notifications.

[Customize imports](docs/stable.md#customize-imports) · [Notifications and privacy](docs/stable.md#privacy-and-backups)

</details>

## Experimental 0.2 releases

[0.2.1 · Build 24](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.1) and [0.2.0 · Build 17](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0) are pre-releases. Try the redesigned Overview and Import Ledger, grant access to individual folders or pause automatic scans. The `main` branch tracks this series.

> **If you have trouble with 0.2, switch back to 0.1.2 stable.** Both series share a settings and ledger folder, so [separate your data before opening 0.1.2](docs/stable.md#switching-from-02).

[0.2.1 guide](docs/guide.en.md) · [21-second demo (MP4)](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.1/NanoIngest-Motion-en.mp4) · [Demo timeline](docs/demo.md#english)

<details>
<summary><strong>Preview the 0.2.1 transfer window</strong> · Sample data</summary>

![Experimental 0.2.1 transferring sample clips to a NAS](docs/media/transfer-en.png)

</details>

<a name="文档与开发"></a>

## Documentation and development

**Stable 0.1.2** &nbsp; [Import rules](docs/stable.md#customize-imports) · [Notifications and privacy](docs/stable.md#privacy-and-backups) · [Release notes](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2) · [Source](https://github.com/Start-All/NanoIngest-macOS/tree/0.1.2) · [Build instructions](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/docs/contributing.en.md#build-and-check-locally)

**Development** &nbsp; [Changelog](docs/changelog.en.md) · [Architecture](docs/architecture.md#english) · [Contributing](docs/contributing.en.md) · [MIT license](LICENSE)

**Feedback** &nbsp; [Report an issue with sample data](https://github.com/Start-All/NanoIngest-macOS/issues/new/choose) · [Report a vulnerability privately](SECURITY.md)
