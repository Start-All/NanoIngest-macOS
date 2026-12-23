# NanoIngest

[English](docs/english.md) · [下载正式版](https://github.com/Start-All/NanoIngest-macOS/releases/latest) · [双语预发布版](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2-preview.1) · [开发历程](CHANGELOG.md) · [反馈问题](https://github.com/Start-All/NanoIngest-macOS/issues/new/choose) · [安全报告](SECURITY.md) · [MIT](LICENSE)

[![macOS 构建与测试](https://github.com/Start-All/NanoIngest-macOS/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/Start-All/NanoIngest-macOS/actions/workflows/ci.yml)

**把 DJI Osmo Nano 接到 Mac，按拍摄日期把视频导入 NAS。** NanoIngest 常驻菜单栏，配对后会在相机挂载时检查新素材。默认保留原件，用 SHA-256 校验副本，已处理的文件由导入账本去重。

**[Read in English →](docs/english.md)** NanoIngest imports DJI Osmo Nano clips on macOS. If the NAS is offline, it keeps a local copy and resumes when the share mounts again. The bilingual preview includes English and Simplified Chinese.

## NAS 离线时会发生什么

下面的示例有三段视频。第一段已导入，另外两段先留在 Mac。NAS 挂载后应用依次补传，待传数从 2 变为 0。

![模拟演示：两段视频在本地排队，NAS 挂载后依次补传，三段素材最终全部导入](docs/media/offline-zh-Hans.gif)

*画面由双语版的 SwiftUI 界面和虚构数据生成。未连接实体相机或 NAS，进度不代表传输速度。* [静态状态图](docs/media/overview-zh-Hans.png) · [查看快速设置](docs/media/setup-zh-Hans.png) · [生成演示的方法](docs/demo.md)

## 选择版本

| 版本 | 界面 | 适用场景 |
| --- | --- | --- |
| [0.1.1 · Build 11](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.1) | 简体中文 | 当前正式版 |
| [0.1.2 预览 · Build 12](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2-preview.1) | 简体中文、英文 | 体验双语界面和导出隐私提示 |
| [1.x 历史快照](CHANGELOG.md) | 简体中文 | 早期开发记录，仅供查阅源码 |

双语版跟随 macOS 首选语言。可在“系统设置 → 通用 → 语言与地区 → 应用程序”中单独指定 NanoIngest 的语言，退出后重新打开。

## 第一次导入

需要 macOS 14 或更高版本。现有安装包适用于 **Apple Silicon（arm64）**，采用临时签名，未经 Apple 公证。自动导入需要完全磁盘访问权限。你也可以先[从源码构建](#从源码构建)。

> **使用过早期安装包？** 本仓库的 0.1.1 使用独立的应用标识 `io.github.start-all.NanoIngest`，macOS 可能要求重新授权。两个版本使用相同的本地配置和账本目录。请先退出旧版，确认待传文件已处理，避免同时运行两个版本。

1. 从对应发布页下载应用 ZIP，在下载目录运行 `shasum -a 256 NanoIngest-0.1.1.zip`（预览版替换文件名），与该版本的 SHA-256 核对。解压后将应用移到“应用程序”。
2. 启动应用，在菜单栏选择“打开 NanoIngest”。按向导前往“系统设置 → 隐私与安全性 → 完全磁盘访问权限”，启用 NanoIngest，返回后点“重新检查”。
3. 在 Finder 中连接 NAS。在“快速设置”中**先选 NAS 目标和本地待传文件夹**，分别测试写入。首次试用建议选择空的测试目录，并保持删除源文件关闭。
4. 通过多功能图传模块（Multifunctional Vision Dock）连接相机，在相机上选择“文件传输 → 内置存储”。点“连接并选择 Nano 的 DCIM…”，选中 `DCIM`。默认素材目录为其下的 `DJI_001`，视频类型为 MP4 和 MOV。
5. 配对后应用会立即检查已挂载的设备。在“导入账本”确认状态，再到 NAS 打开一段素材，检查内容和日期。

<details>
<summary>查看快速设置截图（模拟数据）</summary>

![快速设置中选择相机 DCIM、NAS 目标并预览日期目录](docs/media/setup-zh-Hans.png)

</details>

例如，按规则时区在 2026 年 1 月 1 日拍摄的文件会保留原名，进入以下目录。

```text
相机    DCIM/DJI_001/DJI_0001.MP4
NAS     <目标文件夹>/2026/2026-01-01/DJI_0001.MP4
```

## 导入账本

| 看到的状态 | 含义和下一步 |
| --- | --- |
| 已导入 | 文件已写到目标位置。重新连接同一设备时，账本会过滤已处理的素材。 |
| 待传 | 副本仍在本地。重新挂载 NAS，或点“立即补传”。应用只处理已启用且目标可用的规则。 |
| 已跳过 | 目标已有文件。若使用“跳过已存在文件”，应用不会比对内容。请先确认 NAS 上的文件可用。 |
| 等待重传 | 尚未暂存时请重新连接原相机，已暂存时只需等待 NAS 恢复。重传会按原路径覆盖目标，请先保留需要的旧副本。 |

可以按文件名、来源、目标或规则搜索，按 NAS 目录批量选择记录。“请求重传”会绕过正常去重。默认模式下，NAS 离线时重传请求会随副本一起保留，直到写入目标成功。“从账本移除”只移除记录，磁盘上的文件仍保留。

**安全弹出只说明设备已卸载。** 本次素材可能仍在待传区，也可能因同名冲突被跳过。清理相机前请核对账本和 NAS 上的实际文件。

## 规则与故障排查

应用通过 Disk Arbitration 和 NSWorkspace 接收挂载事件，等待卷信息稳定后再匹配规则。空闲时没有定时扫描。简单模式只编辑第一条规则，其他启用的规则仍会运行。高级模式支持复制、停用或删除规则。

| 现象 | 检查方法 |
| --- | --- |
| 接入相机后没有反应 | 确认 Finder 已显示存储卷。在“权限检查”核对完全磁盘访问和来源读取权限，然后从菜单栏选择“立即检查已挂载设备”。 |
| 能看见相机但找不到视频 | 检查授权目录、相对路径和扩展名。授权 `DCIM` 后，相对路径通常只填 `DJI_001`。还可在高级模式核对卷名、UUID、厂商和型号。 |
| NAS 没有自动连接 | 用 Finder 验证共享后，在“快速设置 → NAS 自动连接”中填写 SMB 地址（如 `smb://nas.example/Media`），开启“需要时请求连接 SMB”，再到“高级 → 存储与 NAS”填写默认留空的 Bonjour 服务名称，确保其与 NAS 广播的 `_smb._tcp` 名称相同。应用只在需要时请求连接。 |
| 文件没有补传 | 检查规则是否已启用、目标和待传区是否可读写，以及本地剩余容量。默认暂存上限为 100 GB。“只直传，不使用暂存”模式在 NAS 离线时会报错。 |

在“高级 → 导入规则”可选择 NAS 在线时直传、总是先暂存或只直传。默认使用 SHA-256 完整校验和“内容不同则自动编号”。复制时先写临时文件，再按规则校验并原子改名。

<details>
<summary>路径模板和时间来源</summary>

默认目录模板为 `{yyyy}/{yyyy-MM-dd}`，文件名模板为 `{originalName}`。媒体拍摄时间优先时，依次尝试 MP4 内嵌时间、文件名中的日期、文件创建时间、修改时间和当前时间。可更换规则时区与时间来源。

| 适用位置 | 变量 |
| --- | --- |
| 目录和文件名 | `{yyyy}` `{MM}` `{dd}` `{yyyy-MM-dd}` `{yyyyMMdd}` `{HH}` `{mm}` `{ss}` `{HHmmss}` |
| 仅文件名 | `{originalName}` `{stem}` `{extension}` |

</details>

<details>
<summary>设备自动弹出</summary>

“传输完成后安全弹出”和“没有需要传输的媒体时，10 秒后安全弹出”可分别启用，默认都关闭。后一项要求扫描成功、无待处理素材，而且匹配的规则全部启用了此选项。设备卸载、重新处理、停止监听或修改规则会取消倒计时。

</details>

<details>
<summary>权限、登录启动和 Telegram 通知</summary>

未获得完全磁盘访问权限时，自动监听、扫描与补传会暂停。“权限检查”可测试来源读取、NAS 和待传区写入。macOS 还可能要求授权配件、网络卷或本地网络。可在“快速设置”中启用登录时启动和 macOS 通知。

1. 在 Telegram 联系 `@BotFather`，用 `/newbot` 创建机器人并取得 Bot Token。
2. 在私人聊天向机器人发送 `/start`，或将它加入目标群组或频道并授予发送权限。
3. 在“快速设置 → 通知”中启用 Telegram，填写 Token 与 Chat ID，点“发送测试消息”。频道也可填 `@channelusername`。
4. 在“高级 → 应用设置”中按需选择设备连接、开始传输、导入完成、暂存、失败、补传和安全弹出通知。

设备连接与开始传输是两个事件。完成和补传通知按生成目录时使用的媒体日期汇总。应用依次发送通知，无需等待网络请求完成即可弹出设备。只有应用触发弹出且系统确认成功才发送安全弹出通知。失败或补传消息可能包含文件名、错误详情或目标路径。

**Bot Token 会随配置明文保存，也会写入导出文件。** 从曾将 Token 存入钥匙串的 1.1.0 开发版迁移时，需重新填写 Token。

</details>

## 文件与隐私

- 配置和账本位于 `~/Library/Application Support/NanoIngest/`。默认待传目录为 `~/Movies/NanoIngestQueue`。请让 Finder 处理 SMB 认证，避免在 SMB 地址中写入密码。
- 删除源文件默认关闭。开启后，成功直传且未跳过的文件可能被删除，即使选择了“不额外校验”。建议保留默认校验和源文件。补传成功或按规则跳过时，应用会尝试清理本地暂存副本。
- “重置 NanoIngest”会清空配置和账本、关闭登录项，不会备份或删除媒体，也不会撤销 macOS 系统权限。重置前先处理待传文件，失去账本记录的文件不会自动补传。
- 反馈问题时请移除凭据、路径、卷标识和个人信息。不要上传设置、账本或原始素材。发现隐私或安全问题请按[安全报告指南](SECURITY.md)私密反馈。

## 从源码构建

在 macOS 上安装完整 Xcode，进入仓库根目录。以下命令只为当前终端选择 Xcode。自测使用临时文件，不需要相机或 NAS。

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcrun swift run NanoIngestSelfTest
zsh scripts/build-app.sh
python3 scripts/check-package.py dist/NanoIngest-0.1.2.zip
```

`main` 的自测应显示 `14 passed, 0 failed`，双语应用压缩包输出到 `dist/NanoIngest-0.1.2.zip`。使用打包脚本才能在应用包中包含两种语言资源。脚本会校验应用签名，并在解压后再次验签。若提示找不到 `SwiftUIMacros`，检查上面的路径是否指向完整 Xcode。

## 参与项目

维护者为 [@Start-All](https://github.com/Start-All)。[开发与反馈指南](CONTRIBUTING.md) 包含源码入口、验证步骤和发布检查清单。 [0.1.1 设计说明](NanoIngest-0.1.1-design.md) 介绍去重、断网补传与弹出机制。

源代码采用 [MIT 许可证](LICENSE)。
