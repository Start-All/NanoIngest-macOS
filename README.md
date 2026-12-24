# NanoIngest

**English** · [简体中文](README.zh-Hans.md) · [Stable guide](docs/stable.md#english) · [Changelog](docs/changelog.en.md)

**Import DJI Osmo Nano clips to your Mac or NAS by capture date.** NanoIngest runs in the menu bar. The default rule keeps camera originals, verifies copies with SHA-256 and queues files locally if the destination is offline.

## Download

**[Download 0.1.2 · Build 12 (ZIP)](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.1.2/NanoIngest-0.1.2.zip)** · [Release notes](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2) · [Verify and install](docs/stable.md#english)

Apple Silicon · macOS 14 or later · English and Simplified Chinese · MIT

Automatic import in this release requires Full Disk Access. The download uses an ad hoc signature and lacks Apple notarization. macOS may block it.

> **If you have trouble with experimental 0.2 releases, use 0.1.2.** Finish queued transfers, quit the app and disconnect the camera. [Back up and separate your data](docs/stable.md#switching-from-02) before switching. Both series use the same settings and ledger folder.

## First import

In Quick Setup, select a destination and a local queue. Test both folders, then pair the camera’s DCIM folder. Open the destination copy before clearing the camera.

![NanoIngest 0.1.2 showing sample transfers](docs/media/overview-en.png)

[Offline queue demo](docs/demo.md#english) · [Build from source](docs/contributing.en.md) · [Security](SECURITY.md) · [License](LICENSE)
