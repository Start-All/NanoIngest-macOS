# NanoIngest

[English](docs/english.md) · [下载 0.2.0-preview.3](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0-preview.3) · [最新正式版](https://github.com/Start-All/NanoIngest-macOS/releases/latest) · [开发历程](CHANGELOG.md) · [反馈问题](https://github.com/Start-All/NanoIngest-macOS/issues/new/choose) · [MIT](LICENSE)

[![macOS 构建与测试](https://github.com/Start-All/NanoIngest-macOS/actions/workflows/ci.yml/badge.svg?branch=preview%2F0.2.0)](https://github.com/Start-All/NanoIngest-macOS/actions/workflows/ci.yml?query=branch%3Apreview%2F0.2.0)

**接上 DJI Osmo Nano，让 Mac 按拍摄日期整理新视频。** 目标可以是 NAS、外置硬盘或本机文件夹。默认保留相机原件，并回读副本做 SHA-256 校验。目标离线时，NanoIngest 可以先把文件留在 Mac 上，等目标重新挂载后自动补传。

**[Read in English](docs/english.md)** · A native macOS menu bar app for verified camera imports, offline transfers and recovery.

![模拟直传中，概览显示当前文件进度、写入速度、设备、目标、校验和待补传项](docs/media/transfer-zh-Hans.png)

[日常概览](docs/media/overview-zh-Hans.png) · [首次设置](docs/media/setup-zh-Hans.png) · [导入账本](docs/media/ledger-zh-Hans.png) · [离线补传演示](docs/demo.md)

[观看 Build 14 动效演示 · 中文浅色](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.0-preview.2/NanoIngest-Motion-zh-Hans.mp4) · [English in Dark Mode](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.0-preview.2/NanoIngest-Motion-en.mp4)

设备和目标会在开始传输时移到进度环下方，结束后回到原位。蓝环显示写入进度，绿环显示回读进度。校验是否通过以导入账本为准。打开「系统设置 → 辅助功能 → 显示 → 减弱动态效果」后，进度直接更新，侧边栏选中背景不再滑动。

截图展示 Build 15 的侧边栏。工作区依次是「概览」「待传队列」「导入账本」。开始传输后「概览」会显示为「自动导入」。管理分组提供「导入规则」和「存储与网络」。左下角的「设置」打开通用偏好设置，问号打开帮助与权限。上方两段视频展示的是 Build 14 的早期布局。

## 选择版本

当前可下载的预览版为 **0.2.0-preview.3 · Build 15**，支持简体中文和英文。下载包适用于 **Apple Silicon、macOS 14 或更高版本**。应用采用临时签名，未经过 Apple 公证，macOS 可能阻止打开。可先[从源码构建](#从源码构建)。发布页提供安装包的 SHA-256。

**Build 15** 在覆盖已有文件、从待传区补传和直传后自动删除原件前，都会回读副本并核对 SHA-256。若授权书签指向了其他目录，应用会要求重新选择。编辑 Telegram 令牌或聊天 ID 后，请核对收件人并重新开启发送。[查看完整更新](CHANGELOG.md)

| 版本 | 适用场景 |
| --- | --- |
| [0.2.0 预发布版 · Build 15](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0-preview.3) | 使用新版侧边栏、导入账本和待传队列，查看每份副本的校验结果 |
| [0.1.1 正式版 · Build 11](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.1) | 使用原有中文界面。[查看该版设计说明](NanoIngest-0.1.1-design.md) |
| [0.1.2 预览版 · Build 12](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2-preview.1) | 查看上一版双语界面。[更早的 1.x 开发快照](CHANGELOG.md)仅供源码查阅 |

> **升级前请先退出旧版。** 这几个版本共用本地设置和账本。建议先完成待传任务，再备份 `~/Library/Application Support/NanoIngest/`，保留待传目录。新版会读取旧规则，包括已开启的删除、覆盖和通知选项。首次试用请选择可丢弃的素材和空的目标文件夹。

## 第一次导入

1. 从 Build 15 发布页下载 `NanoIngest-0.2.0.zip`。在下载目录运行 `shasum -a 256 NanoIngest-0.2.0.zip`，与发布页核对后解压，将应用放到“应用程序”。
2. 如果使用 NAS，先用访达挂载共享。启动应用，在「概览」中点「选择目标文件夹」。从菜单栏可重新打开窗口。在「设置 → 通用」中可核对版本号 `0.2.0-preview.3 (15)`。
3. 连接相机，在设备上选「文件传输」和「内置存储」。访达中出现相机后，点「选择相机文件夹」，选中 `DCIM`。默认扫描 `DJI_001` 下的 MP4 和 MOV 文件。
4. 两个文件夹选好且自动导入已开启时，应用会检查已连接的相机。希望先确认设置，可先关闭「自动导入」，再点「立即检查」。按 macOS 提示授权选中的位置，可在「帮助与权限」测试读取和写入。
5. 在「导入账本」选中文件，打开「文件信息」，核对目标路径与实际校验方式。在访达打开目标副本确认内容，再决定如何处理原件。

例如，按规则时区在 2026 年 1 月 17 日拍摄的 `DCIM/DJI_001/DJI_0001.MP4`，默认会保存为 `<目标文件夹>/2026/2026-01-17/DJI_0001.MP4`。

## 概览和队列

平时的概览显示来源、目标、最近文件及待传空间。开始写入后，概览自动切换到传输状态。**圆环表示当前文件、当前阶段的进度**。蓝色表示写入，绿色表示回读校验。写入达到 100% 时，文件可能仍在校验。传输结束后回到概览，查看其他页面时不会被切走。

![使用模拟数据演示两段素材从本地队列补传，分别回读校验后队列归零](docs/media/offline-zh-Hans.gif)

示例中的相机已断开。两份共 2.35 GB 的副本留在 Mac，目标上线后依次补传。图中路径、权限、文件和速率均为[模拟数据](docs/demo.md)，演示时间经过压缩。

| 账本状态 | 含义与操作 |
| --- | --- |
| 已导入 | 查看文件信息，区分 SHA-256、仅检查大小和未回读。早期记录可能没有校验信息。 |
| 待补传 | 文件仍在本机。重新挂载原目标或点「立即补传」。关闭相机自动导入后，已启用规则的待传副本仍能补传。 |
| 内容相同 | 目标已有 SHA-256 相同的文件。无需生成第二份。 |
| 已跳过 | 按同名策略跳过，不能据此确认内容相同。仅按名称跳过的暂存副本会留在本机。 |
| 等待重传 | 选中的记录等待原相机再次接入。重传将替换账本记录的目标，请先备份需要的旧版。尚未暂存时可以取消重传。 |
| 待传并替换 | 已为重传保留本地副本。恢复原目标后即可继续，无需再连接相机。 |

在账本里可以搜索、筛选、按列排序、按文件夹分组或批量选择。右键「请求重传…」可绕过正常去重。「移除记录…」保留所有文件，但相关暂存副本会失去自动补传记录。**安全弹出只表示设备已卸载。清卡前仍需检查最终副本。**

## 导入规则

- **传输方式**可选优先直传、总是先暂存或只直传。默认优先直传，目标离线时使用 `~/Movies/NanoIngestQueue`，上限 100 GB。队列统计只包含账本里的待传副本。变更待传目录或对应目标前请先完成补传。
- **同名文件**默认在内容不同的情况下自动编号，也可跳过或替换。应用先写入同目录下的临时文件，校验后再改名。覆盖和补传始终执行 SHA-256 回读。
- **删除相机原件**默认关闭。开启后，只有直接写入新副本、强制通过 SHA-256 校验、账本保存成功且处理同一原件的规则都允许删除时，才会尝试删除。暂存、补传和跳过都会保留相机原件。
- **自动弹出**分为传输完成后弹出和没有新素材时延迟 10 秒弹出，两项默认均关闭。后者要求扫描成功且匹配规则全部同意，可在概览或菜单栏取消倒计时。

<details>
<summary>文件夹结构、文件名与时间</summary>

默认目录模板为 `{yyyy}/{yyyy-MM-dd}`，文件名模板为 `{originalName}`。在「导入规则 → 自定义命名与日期」预览路径。默认优先使用媒体容器的拍摄时间，其次尝试文件名中的日期、创建时间、修改时间和当前时间。每条规则可选择日期依据和时区。

| 适用位置 | 变量 |
| --- | --- |
| 文件夹与文件名 | `{yyyy}` `{MM}` `{dd}` `{yyyy-MM-dd}` `{yyyyMMdd}` `{HH}` `{mm}` `{ss}` `{HHmmss}` |
| 仅文件名 | `{originalName}` `{stem}` `{extension}` |

</details>

## 常见问题

| 现象 | 检查方法 |
| --- | --- |
| 没找到相机 | 先确认访达能看到设备，再查「导入规则 → 设备匹配与扫描范围」中的卷名、UUID、可移除设备、USB 和相对目录。用「帮助与权限」测试读取。 |
| 目标离线 | 在「存储与网络」检查本地待传区和上限。只直传模式不会暂存。目标恢复后若仍未补传，确认原规则已启用，且原目标和待传目录都可访问。 |
| 希望自动连接 NAS | 挂载共享后启用「需要时请求连接 SMB」。可指定 `smb://nas.example/Media`，请在访达完成认证。Bonjour 默认使用主机名，可填写实际广播的服务名称。 |
| 传输或校验失败 | 保留相机原件和待传副本。从菜单栏选择「NanoIngest → 运行日志」，查看本次启动以来最近 60 项操作。设置或账本无法读取时，请先备份原文件。 |
| 更换应用语言 | 在 macOS 的「系统设置 → 通用 → 语言与地区 → 应用程序」选择 NanoIngest，指定简体中文或英文后重启应用。 |

## 设置和隐私

关闭窗口后应用仍在菜单栏运行。可在「偏好设置」管理登录启动、系统通知和 Telegram。新版按选定目录检查权限，不再要求先授予完全磁盘访问权限。

- **Telegram 默认关闭。** 启用后可分别选择设备连接、开始传输、完成、暂存、失败、补传和弹出通知。消息可能包含设备名、规则名、日期、文件名或错误信息。在发送测试消息前确认机器人和收件人。
- 令牌和聊天 ID 以明文保存在本机配置中。设置导出默认排除这两项，仍含路径、文件夹书签和网络位置。只导入可信备份。备份不含账本或素材。
- 重置会关闭登录项并清空配置和账本，保留素材与 macOS 系统权限。重置不会备份文件，失去账本记录的副本不会自动补传。
- 反馈问题请用虚构路径和文件名。不要提交配置、账本、私人媒体、凭据或未经脱敏的日志。安全问题请按[安全报告指南](SECURITY.md)私密反馈。

<details>
<summary>可选的 Telegram 配置</summary>

在 `@BotFather` 中用 `/newbot` 创建机器人，妥善保管令牌。向机器人发送 `/start`，或授予它在测试群组或频道内发言的权限。在「偏好设置 → 通知」输入令牌和聊天 ID 或 `@channelusername`，核对收件人后发送测试消息。开启 Telegram 后只勾选需要的事件。从 Mac 移除令牌不会将其撤销。

</details>

## 从源码构建

在 Mac 上使用完整的 Xcode 26 或更高版本，从此版本源码根目录运行以下命令。自测使用临时目录，不需要相机或 NAS。

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcrun swift test
xcrun swift run NanoIngestSelfTest
zsh scripts/build-app.sh
python3 scripts/check-package.py dist/NanoIngest-0.2.0.zip
```

构建脚本包含双语资源和分层图标，签名后会解压并再次验签。自行构建的 ZIP 摘要可能不同于发布附件。

由 [@Start-All](https://github.com/Start-All) 维护。欢迎通过[贡献指南](CONTRIBUTING.md)参与开发。[实现说明](docs/architecture.md)介绍导入、队列恢复和校验的边界。源码采用 [MIT 许可证](LICENSE)。
