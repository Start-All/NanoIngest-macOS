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
  <a href="https://github.com/Start-All/NanoIngest-macOS/releases/download/0.1.2/NanoIngest-0.1.2.dmg"><img src="docs/artwork/download-en.svg" width="244" alt="Download NanoIngest 0.1.2 for macOS (DMG)"></a><br>
  <sub><a href="https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2"><strong>0.1.2 Stable</strong></a> &nbsp; · &nbsp; Apple silicon &nbsp; · &nbsp; macOS 14+ &nbsp; · &nbsp; DMG</sub>
</p>

<p align="center">
  <a href="docs/stable.md#install-and-try-one-clip">Install</a> &nbsp;·&nbsp;
  <a href="docs/stable.md#english">Guide</a> &nbsp;·&nbsp;
  <a href="docs/stable.md#switching-from-02">Switch from 0.2</a> &nbsp;·&nbsp;
  <a href="README.zh-Hans.md" lang="zh-Hans">简体中文</a>
</p>

<p align="center">
  <a href="docs/demo.md#english">
    <picture>
      <source media="(prefers-reduced-motion: reduce)" srcset="docs/media/transfer-en.png">
      <img src="docs/media/import-en.gif" width="820" alt="NanoIngest 0.2.1 in Blue Mist. A sample clip imports directly from Osmo Nano to the NAS, passes read-back verification and appears in Import Ledger.">
    </picture>
  </a><br>
  <sub><a href="https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.1"><strong>0.2.1 Experimental</strong></a> &nbsp;·&nbsp; Blue Mist &nbsp;·&nbsp; Auto Import</sub>
</p>

## Where your clips go

Clips go to **your chosen destination folder**, either on your Mac or on a NAS share mounted in Finder. By default, NanoIngest imports new MP4 and MOV clips and keeps their original filenames.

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

Search for the filename in **Import Ledger**. The **Imported** entry shows where NanoIngest saved the copy.

For example, suppose you chose **Trips** as your destination. To find a clip shot on January 17, 2026, open **Trips**, then the year folder **2026**, then the day folder **2026-01-17**. The default rule creates both folders for you.

</details>

<a name="第一次导入"></a>

## First import

**0.1.2 stable** is recommended for everyday use. It needs **Full Disk Access** for scans and transfers. **0.2.1 experimental** uses folder permissions. Both are ad hoc signed and lack Apple notarization, so macOS may block them. [Verify and install 0.1.2](docs/stable.md#install-and-try-one-clip) or [set up 0.2.1](docs/guide.en.md#install-or-upgrade).

1. **Choose a destination.** Mount your NAS in Finder if needed. Pick an empty folder in [Overview](docs/media/setup-en.png) on 0.2.1 or [Quick Setup](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/docs/media/setup-en.png) on 0.1.2. On 0.1.2, also choose a separate local queue folder and use **Test Write** for both.
2. **Pair the Nano.** Connect it via the Vision Dock, select **File Transfer → Internal Storage** and choose the camera’s `DCIM` folder in NanoIngest. With automatic imports enabled, pairing starts a scan of all matching clips.
3. **Check delivery.** Find the clip in **Import Ledger** and play the destination copy before clearing the camera. **Queued** means delivery is still pending.

[0.2.1 walkthrough](docs/guide.en.md#first-import) · [0.1.2 interface](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/docs/demo.md#english) · [Offline queue](docs/stable.md#when-the-nas-is-offline) · [Ledger status](docs/stable.md#read-the-import-ledger)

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

To use **Blue Mist** as shown above, turn off **Use native macOS style** under **Settings → General** in 0.2.1.

[0.2.1 guide](docs/guide.en.md) · [Auto Import demo](docs/demo.md#english) · [Overview](docs/media/overview-en.png) · [Import Ledger](docs/media/ledger-en.png)

<details>
<summary><strong>Preview a direct import</strong> · 0.2.1 Blue Mist · Sample data</summary>

![The 0.2.1 Blue Mist interface during a direct import from the camera to a NAS](docs/media/transfer-en.png)

</details>

<a name="文档与开发"></a>

## Documentation and development

**Stable 0.1.2** &nbsp; [Import rules](docs/stable.md#customize-imports) · [Notifications and privacy](docs/stable.md#privacy-and-backups) · [Release notes](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2) · [Source](https://github.com/Start-All/NanoIngest-macOS/tree/0.1.2) · [Build instructions](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/docs/contributing.en.md#build-and-check-locally)

**Development** &nbsp; [Changelog](docs/changelog.en.md) · [Architecture](docs/architecture.md#english) · [Contributing](docs/contributing.en.md) · [MIT license](LICENSE)

**Feedback** &nbsp; [Report an issue with sample data](https://github.com/Start-All/NanoIngest-macOS/issues/new/choose) · [Report a vulnerability privately](SECURITY.md)
