# NanoIngest 0.1.2 · Build 12

[English](#english) · [简体中文](#简体中文) · [GitHub Release](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2)

## English

**0.1.2 is the recommended stable release.** If you have used experimental 0.2.0 or 0.2.1 on this Mac, [separate your data before launching 0.1.2](#switching-from-02).

[First import](#install-and-try-one-clip) · [Offline queue](#when-the-nas-is-offline) · [Ledger](#read-the-import-ledger) · [Rules](#customize-imports) · [Troubleshooting](#troubleshooting) · [Privacy](#privacy-and-backups)

### Install and try one clip

[Download the stable DMG](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.1.2/NanoIngest-0.1.2.dmg) for **Apple Silicon, macOS 14 or later**. The app is ad hoc signed and has no Apple notarization. macOS may block it. Run this command in the download folder before opening the disk image. If you do not see `NanoIngest-0.1.2.dmg: OK`, stop and check the download.

```sh
echo '4e84b6d5b31e750a86efcf4dbb191529a8a3436deb14bb3833d7b055e4d1fce6  NanoIngest-0.1.2.dmg' | shasum -a 256 -c -
```

1. **Install NanoIngest.** Open the DMG and drag NanoIngest onto the Applications folder on the right. When the copy finishes, eject the disk image and launch NanoIngest from Applications. Click the drive icon with a cloud in the menu bar and choose **Open NanoIngest**. Closing the window leaves it running.
2. **Check permissions.** Version 0.1.2 needs **Full Disk Access** to scan cameras, run manual checks and deliver queued clips. It tests access by trying to list a protected folder. If you trust the app, enable it in **System Settings → Privacy & Security → Full Disk Access**, then click **Check Again** in NanoIngest.
3. **Choose folders before pairing.** In **Simple → Quick Setup**, choose an empty folder under **NAS destination**. You can use a local folder on your Mac or a share mounted in Finder. Select a separate local queue folder. Use **Test Write** for both. Automatic deletion of originals is off by default. Leave it off in **Advanced → Import Rules**.
4. **Connect the Nano via its Vision Dock.** Choose **File Transfer → Internal Storage** on the camera. When it appears in Finder, click **Select Nano DCIM…** and choose `DCIM`. Pairing scans all matching clips immediately. To test with one clip, make sure only that clip matches the rule.
5. **Check delivery.** In **Import Ledger**, find the filename and confirm the destination. Open that copy in Finder and play it before clearing the camera. Ejecting the camera does not confirm delivery.

[Quick Setup screenshot](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/docs/media/setup-en.png) · [Transfer status](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/docs/media/overview-en.png) · [Simulated demo](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/docs/demo.md#english)

### When the NAS is offline

The default rule copies directly to the destination when available. If the share is offline, clips can wait in `~/Movies/NanoIngestQueue` on your Mac. The default queue limit is **100 GB**. If the next clip would exceed the limit, keep it on the camera. Deliver the queued clips to free space, then scan again.

Once a clip is queued and the camera is no longer in use, you can safely eject it. Keep the original. Leave NanoIngest running and remount the share in Finder. The app tries to deliver queued clips for enabled rules from your Mac. To try again, open **Import Ledger → Resume Now**.

**Keep the rule, destination and queue folder unchanged until delivery finishes.** Version 0.1.2 uses the current destination and reads the local copy during delivery. Do not edit or move queued files. Check the final copy even if the queue is empty.

### Read the Import Ledger

| Status | What to do |
| --- | --- |
| Imported | Check the file at the recorded destination. By default NanoIngest reads back each new copy and checks SHA-256 before giving it the final name. |
| Queued | Use **Resume Now** after the destination is available. The app uses the local copy and can finish without the camera. |
| Skipped | Check the existing destination file. The reason depends on the filename conflict rule. |
| Retry pending | **Retry** can replace the recorded destination file. Back it up first. If the clip also appears under **Queued**, remount the destination. Otherwise reconnect the camera so NanoIngest can reread the original. |

**Why did reconnecting skip a clip?** The ledger checks the rule, device, source path, size, modification time and destination path. Reconnecting does not recheck every destination file. If you moved or lost one, look up the record and use **Retry** only if you still have the original and want to write to that path again.

**What if two clips have the same name?** By default, identical files are skipped. Different content gets a numbered name such as `DJI_0001_2.MP4`. The optional **Skip existing files** policy checks the name alone. In 0.1.2 a skipped transfer can also remove the queued copy. Keep the default policy if you want to preserve both versions.

### Customize imports

- **Simple → Quick Setup** edits the first rule. Choose a date layout and preview the path. You can also enable launch at login, notifications or automatic ejection. Other enabled rules keep running in Simple mode.
- **Advanced → Import Rules** lets you set a destination per rule, select folders and extensions, and adjust the time zone, date source and naming templates. Defaults scan MP4 and MOV files under `DCIM/DJI_001`, including subfolders. The default templates are `{yyyy}/{yyyy-MM-dd}` and `{originalName}`.
- **Transfer modes** let you copy directly with an offline queue, always queue first or only copy directly. Direct-only mode leaves offline clips on the camera for a later scan. Keep SHA-256 verification enabled and automatic source deletion off.
- **Advanced → Storage & NAS** controls the shared queue and optional SMB connection. To request a connection when needed, use an address such as `smb://nas.example/Media`. Sign in through macOS and keep credentials out of the URL.

For example, set the folder template to `{yyyy}/{MM}` and the filename template to `{yyyyMMdd}_{originalName}`. A clip named `DJI_0001.MP4` from January 17, 2026 would appear at `2026/01/20260117_DJI_0001.MP4`. Check the preview before reconnecting the camera. A different path can cause a clip to be imported again.

### Troubleshooting

| Symptom | First checks |
| --- | --- |
| No window after launch | Choose **Open NanoIngest** from the menu bar. Use **Quit NanoIngest** there to stop background monitoring. |
| Camera connected, no import | Confirm the volume appears in Finder. Check Full Disk Access, the selected `DCIM` folder, the rule and file types. **Check Mounted Devices Now** can start an actual import. |
| Clips still queued | Check the share in Finder, write access, queue space and the original rule. Keep the local copies and ledger while resolving errors. |
| The destination file is missing | Search the ledger for the filename. Check the recorded path and [review the status](#read-the-import-ledger) before choosing **Retry**. |
| Unexpected date folder | Check the rule’s time zone. The default tries the video timestamp, a date in the filename, creation time, modification time and finally the current time. |

### Privacy and backups

In **Quick Setup**, you can enable macOS notifications or send transfer updates to Telegram. Telegram is off by default. Messages can include filenames and device details. Check the recipient before sending a test message.

Settings exports may contain a plaintext Telegram token, chat ID, paths and folder access bookmarks. Keep exports and ledger files private. Use fictional data in [issue reports](https://github.com/Start-All/NanoIngest-macOS/issues/new/choose).

A settings export excludes the ledger and media. Removing a queued record or resetting the app leaves media on disk but loses the corresponding automatic transfer. Back up the support folder, queue and footage separately before changing versions.

### Switching from 0.2

Both series use the same settings and ledger folder. Version 0.1.2 ignores the 0.2 pause switch for automatic imports and can start scanning mounted cameras as soon as access is available. It may treat an unreadable ledger as empty.

1. Finish pending transfers in the current version and verify the destination copies. If delivery is blocked, keep the originals and queued files. Resolve the pending queue in that version before switching.
2. Quit NanoIngest from the menu bar and disconnect the camera. Back up `~/Library/Application Support/NanoIngest/` and the entire queue folder, which defaults to `~/Movies/NanoIngestQueue`. Keep a separate backup of your media.
3. To start fresh, move the existing NanoIngest support folder to a safe location outside Application Support. Choose a separate queue and an empty test destination in 0.1.2. Keep each version’s data together. Avoid importing settings or sharing a live ledger across series.

[Back to NanoIngest](../README.md) · [Stable source](https://github.com/Start-All/NanoIngest-macOS/tree/0.1.2) · [Experimental guide](guide.en.md)

## 简体中文

**日常使用推荐 0.1.2 正式版。** 如果这台 Mac 用过 0.2.0 或 0.2.1 实验版，请先按[切换指南](#从-02-系列切回)隔离数据，再打开 0.1.2。

[首次导入](#安装与首次导入) · [离线补传](#nas-离线时) · [导入账本](#读懂导入账本) · [规则设置](#自定义导入) · [常见问题](#常见问题) · [隐私与备份](#隐私与备份)

### 安装与首次导入

[下载正式版 DMG](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.1.2/NanoIngest-0.1.2.dmg)，适用于 **Apple Silicon 和 macOS 14 或更高版本**。应用采用临时签名，未经 Apple 公证，macOS 可能阻止其打开。请在下载目录运行以下命令，确认显示 `NanoIngest-0.1.2.dmg: OK` 后再打开磁盘映像。如果校验失败，请停止安装并检查下载文件。

```sh
echo '4e84b6d5b31e750a86efcf4dbb191529a8a3436deb14bb3833d7b055e4d1fce6  NanoIngest-0.1.2.dmg' | shasum -a 256 -c -
```

1. **安装 NanoIngest。** 双击 DMG，把左侧的 NanoIngest 拖到右侧的「应用程序」文件夹。拷贝完成后弹出磁盘映像，再从「应用程序」启动 NanoIngest。点菜单栏里带云朵的硬盘图标，选择「打开 NanoIngest」。关闭窗口后，应用仍在后台运行。
2. **检查权限。** 0.1.2 的自动导入、手动扫描和补传都需要**完全磁盘访问权限**。应用会尝试列出受保护目录的内容来检查权限。确认信任应用后，在「系统设置 → 隐私与安全性 → 完全磁盘访问权限」中启用，再回到应用点「重新检查」。
3. **先选文件夹，再配对。** 在「简单 → 快速设置」的「NAS 目标」下选择一个空文件夹。这里也可以选择 Mac 本地目录。使用 NAS 时，先在访达挂载共享。再选一个独立的本地待传文件夹，分别点「测试写入」。「高级 → 导入规则」中的自动删除原件选项默认关闭，建议保持关闭。
4. **通过 Vision Dock 连接相机。** 在相机上选择「文件传输 → 内置存储」。访达显示设备后，点「连接并选择 Nano 的 DCIM…」并选中 `DCIM`。配对后会立即扫描所有符合规则的素材。如果只想试一段，请先确认只有这段视频符合规则。
5. **确认素材已送达。** 在「导入账本」中搜索文件名，核对目标位置。清理相机之前，请在访达打开目标文件并播放确认。安全弹出只表示设备已卸载。

[快速设置截图](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/docs/media/setup-zh-Hans.png) · [传输状态](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/docs/media/overview-zh-Hans.png) · [模拟演示](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/docs/demo.md)

### NAS 离线时

默认规则优先直传。NAS 离线时，应用会尝试把视频暂存在 Mac 上，默认位置为 `~/Movies/NanoIngestQueue`，待传容量上限默认是 **100 GB**。如果下一段视频会使队列超出上限，请保留相机原件，先完成已有补传，再重新扫描相机。

确认视频已进入待传区、相机读写已结束后，可以安全弹出相机。请保留原件。让 NanoIngest 继续运行，在访达重新挂载共享。应用会尝试从 Mac 补传已启用规则下的素材，无需再接相机。也可以在「导入账本」点「立即补传」。

**补传完成前，请保留原规则、目标位置和待传目录。** 0.1.2 补传时会读取当前的本地副本，写入规则当前指定的目标。请勿移动或修改待传文件。即使队列已经清空，也要核实最终副本。

### 读懂导入账本

| 状态 | 下一步 |
| --- | --- |
| 已导入 | 到记录中的目标位置核对文件。按默认规则，应用会回读新副本并比对 SHA-256，通过后再改成最终文件名。 |
| 待传 | 目标恢复后点「立即补传」。应用从 Mac 上的副本继续传输，无需相机。 |
| 已跳过 | 请检查目标已有的文件。是否比对过内容取决于同名文件策略。 |
| 等待重传 | 重传可能覆盖账本记录的目标文件，请先备份。如果在「待传」筛选结果里也能找到这条记录，只需重新挂载目标。否则，请接回相机以便重新读取原件。 |

**为什么重新接上相机，少了的视频没有自动补回来？** 账本根据规则、设备、来源路径、大小、修改时间和目标路径判断素材是否处理过。重连时不会逐个复查已导入的目标文件。如果你移走或误删了副本，确认原件仍在、确实要重新写入该位置后，再选中对应记录点「请求重传」。

**遇到同名视频会怎样？** 默认情况下，内容相同就跳过，内容不同则自动编号，例如 `DJI_0001_2.MP4`。如果手动改为「跳过已存在文件」，应用只看名称。0.1.2 补传遇到同名文件时，即使只按名称跳过，也可能清理本地待传副本。希望保留两份不同的视频时，建议使用默认策略。

### 自定义导入

- **简单 → 快速设置**　选择日期目录结构并预览路径，也可开启登录启动、通知或自动弹出。简单模式只修改第一条规则，其他已启用的规则仍会运行。
- **高级 → 导入规则**　可以分别指定目标、扫描目录、文件类型、时区、日期依据和命名模板。默认扫描 `DCIM/DJI_001` 及其子目录中的 MP4 和 MOV。目录模板默认为 `{yyyy}/{yyyy-MM-dd}`，文件名模板默认为 `{originalName}`。
- **传输策略**　支持优先直传且离线暂存、总是先暂存、只直传三种方式。只直传时，如果目标离线，请将素材留在相机上，待目标恢复后再扫描。建议保持 SHA-256 校验开启、自动删除原件关闭。
- **高级 → 存储与 NAS**　管理共用待传区和可选的 SMB 自动连接。需要时可填写类似 `smb://nas.example/Media` 的地址。请通过 macOS 登录，地址中不要包含凭据。

例如，将目录模板设为 `{yyyy}/{MM}`，文件名模板设为 `{yyyyMMdd}_{originalName}`，2026 年 1 月 17 日拍摄的 `DJI_0001.MP4` 就会存到 `2026/01/20260117_DJI_0001.MP4`。重新接入相机前请先查看路径预览。目标路径变化后，同一段素材可能再次导入。

### 常见问题

| 现象 | 优先检查 |
| --- | --- |
| 启动后没有窗口 | 在菜单栏选「打开 NanoIngest」。如需停止后台监听，请在同一菜单选「退出」。 |
| 相机已连接，导入没有开始 | 先确认访达能看到相机，再检查完全磁盘访问权限、所选的 `DCIM` 目录、规则和文件类型。菜单栏的「立即检查已挂载设备」会触发实际导入。 |
| 视频一直待传 | 检查访达中的共享、写入权限、待传空间以及原规则是否启用。排查时保留本地副本和账本。 |
| 目标中找不到文件 | 在账本中搜索文件名，核对记录里的路径并[查看状态](#读懂导入账本)，再决定是否需要「请求重传」。 |
| 日期目录和预期不同 | 先检查规则时区。默认依次尝试视频中的时间、文件名里的日期、创建时间和修改时间，最后才使用当前时间。 |

### 隐私与备份

「快速设置」支持开启 macOS 通知，也可以将传输状态发送到 Telegram。Telegram 默认关闭，消息中可能包含文件名和设备信息。发送测试消息前请先确认收件人。

导出的设置可能包含明文 Telegram 令牌、聊天 ID、路径和文件夹访问书签。请勿公开设置和账本。[反馈问题](https://github.com/Start-All/NanoIngest-macOS/issues/new/choose)时请使用虚构数据。

导出设置不包含账本和素材。移除待传记录或重置应用会保留磁盘上的文件，但对应的素材将无法自动补传。切换版本前请分别备份应用数据目录、待传文件夹和素材。

### 从 0.2 系列切回

两个系列共用设置和账本目录。0.1.2 会忽略 0.2 的自动导入暂停开关，取得权限后可能立即扫描已挂载的相机。如果无法读取账本，0.1.2 可能按空账本处理。

1. 先在原版本完成补传并核实目标副本。如果补传受阻，请保留相机原件和本地暂存文件，先在原版本处理完队列再切换。
2. 从菜单栏退出 NanoIngest 并断开相机。备份 `~/Library/Application Support/NanoIngest/` 和整个待传文件夹，后者默认为 `~/Movies/NanoIngestQueue`。另行备份素材。
3. 如需全新设置，请将原 NanoIngest 数据目录移到 Application Support 之外的安全位置。在 0.1.2 中另选待传文件夹和空白测试目标。分开保管各版本的数据，避免跨系列导入设置或共用账本。

[返回首页](../README.zh-Hans.md) · [正式版源码](https://github.com/Start-All/NanoIngest-macOS/tree/0.1.2) · [实验版指南](guide.md)
