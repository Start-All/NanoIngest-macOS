# NanoIngest 0.1.2 · Build 12

[English](#english) · [简体中文](#简体中文) · [GitHub Release](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2)

## English

**0.1.2 is the recommended stable release.** If you have trouble with experimental 0.2.0 or 0.2.1, follow the steps below before opening 0.1.2.

### Switching from 0.2

Both series use the same settings and ledger folder. Version 0.1.2 ignores the 0.2 pause switch for automatic imports and can start scanning mounted cameras as soon as access is available. It may treat an unreadable ledger as empty.

1. Finish pending transfers in the current version and verify the destination copies. If delivery is blocked, keep the originals and queued files. Resolve the pending queue in that version before switching.
2. Quit NanoIngest from the menu bar and disconnect the camera. Back up `~/Library/Application Support/NanoIngest/` and the entire queue folder, which defaults to `~/Movies/NanoIngestQueue`. Keep a separate backup of your media.
3. To start fresh, move the existing NanoIngest support folder to a safe location outside Application Support. Choose a separate queue and an empty test destination in 0.1.2. Keep each version’s data together. Avoid importing settings or sharing a live ledger across series.

### Install and try one clip

[Download the stable ZIP](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.1.2/NanoIngest-0.1.2.zip) for **Apple Silicon, macOS 14 or later**. It uses an ad hoc signature and lacks Apple notarization. macOS may block it. Run this command in the download folder and expect `NanoIngest-0.1.2.zip: OK` before unzipping.

```sh
echo '62a2aa40eb6e882db815b5e6afde93cdc7d4aec3d1087391097502a7d4d4873c  NanoIngest-0.1.2.zip' | shasum -a 256 -c -
```

1. Move NanoIngest to Applications and launch it. Choose **Open NanoIngest** from the menu bar. Automatic import in this version requires **Full Disk Access**. To check access, NanoIngest tries to list a protected folder. If you trust the app, enable it in **System Settings → Privacy & Security → Full Disk Access**, then click **Check Again**.
2. Mount your NAS in Finder. In **Quick Setup**, choose the destination and a local queue folder. Use **Test Write** for each. Leave source deletion off.
3. Connect your Osmo Nano, choose **File Transfer → Internal Storage** on the camera, then click **Select Nano DCIM…** and choose `DCIM`. Pairing starts a scan for MP4 and MOV clips in `DJI_001` under the default rule.
4. Check **Import Ledger** and play the final copy before clearing the camera. The default rule keeps originals and verifies copies with SHA-256. **Queued** means the copy is still on the Mac. Reconnect the NAS or choose **Resume Now**.

**Privacy.** Settings exports may contain a plaintext Telegram token, chat ID, paths and folder access bookmarks. Keep exports and ledger files private. A settings export excludes the ledger and queued media.

## 简体中文

**推荐日常使用 0.1.2 正式版。** 使用 0.2.0 或 0.2.1 实验版遇到问题时，请先按下列步骤处理数据，再打开 0.1.2。

### 从 0.2 系列切回

两个系列共用设置和账本目录。0.1.2 会忽略 0.2 的自动导入暂停开关，取得权限后可能立即扫描已挂载的相机。如果无法读取账本，0.1.2 可能按空账本处理。

1. 先在原版本完成补传并核实目标副本。如果补传受阻，请保留相机原件和本地暂存文件，先在原版本处理完队列再切换。
2. 从菜单栏退出 NanoIngest 并断开相机。备份 `~/Library/Application Support/NanoIngest/` 和整个待传文件夹，后者默认为 `~/Movies/NanoIngestQueue`。另行备份素材。
3. 如需全新设置，请将原 NanoIngest 数据目录移到 Application Support 之外的安全位置。在 0.1.2 中另选待传文件夹和空白测试目标。分开保管各版本的数据，避免跨系列导入设置或共用账本。

### 安装与首次导入

[下载正式版 ZIP](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.1.2/NanoIngest-0.1.2.zip)，适用于 **Apple Silicon 和 macOS 14 或更高版本**。应用采用临时签名，未经 Apple 公证，macOS 可能阻止其打开。请在下载目录运行以下命令，确认显示 `NanoIngest-0.1.2.zip: OK` 后再解压。

```sh
echo '62a2aa40eb6e882db815b5e6afde93cdc7d4aec3d1087391097502a7d4d4873c  NanoIngest-0.1.2.zip' | shasum -a 256 -c -
```

1. 将 NanoIngest 移至「应用程序」并启动，从菜单栏选择「打开 NanoIngest」。此版本的自动导入需要**完全磁盘访问权限**。应用会尝试列出受保护目录的内容来检查权限。确认信任应用后，可在「系统设置 → 隐私与安全性 → 完全磁盘访问权限」中启用，再回到应用点「重新检查」。
2. 在访达挂载 NAS。在「快速设置」选择目标和本地待传文件夹，分别点「测试写入」。保持删除源文件选项关闭。
3. 接入 Osmo Nano，在相机上选择「文件传输 → 内置存储」。点「连接并选择 Nano 的 DCIM…」，选中 `DCIM`。配对后会立即扫描，默认查找 `DJI_001` 下的 MP4 和 MOV 视频。
4. 在「导入账本」核对状态，播放目标副本后再清理相机。默认规则保留原件，并用 SHA-256 校验副本。「待传」表示副本仍在 Mac 上，可重新挂载 NAS 或点「立即补传」。

**隐私提醒**　导出的设置可能包含明文 Telegram 令牌、聊天 ID、路径和文件夹访问书签。请勿公开设置和账本。仅导出设置无法备份账本和待传素材。
