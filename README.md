# NanoIngest

[English](docs/english.md) · [首次导入](#第一次导入) · [下载正式版 0.1.1](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.1) · [下载预览版 0.2.0-preview.3](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0-preview.3) · [更新日志](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/CHANGELOG.md) · [反馈问题](https://github.com/Start-All/NanoIngest-macOS/issues/new/choose) · [MIT](LICENSE)

**连接 DJI Osmo Nano，Mac 会按拍摄日期整理新视频。** NanoIngest 常驻 macOS 菜单栏，可把素材导入 NAS、外置硬盘或本机文件夹。默认保留相机原件，回读副本核对 SHA-256，并通过导入账本避免重复导入。

如果 NAS 离线，默认规则会先把素材存到 Mac 的待传队列。共享重新挂载后，NanoIngest 会自动补传这些副本，无需重新连接相机。

*Import DJI Osmo Nano clips on macOS, verify copies and resume queued transfers when your NAS reconnects.*

![NanoIngest 0.2 预览版使用模拟数据从相机直传到 NAS，显示进度、速度、校验与待传文件](https://raw.githubusercontent.com/Start-All/NanoIngest-macOS/0.2.0-preview.3/docs/media/transfer-zh-Hans.png)

*Build 15 · 模拟数据* · [日常概览](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/docs/media/overview-zh-Hans.png) · [首次设置](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/docs/media/setup-zh-Hans.png) · [导入账本](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/docs/media/ledger-zh-Hans.png) · [离线补传演示](#概览和队列)

**Build 15 动效演示** · [中文浅色 MP4](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.0-preview.3/NanoIngest-Motion-zh-Hans.mp4) · [英文深色 MP4](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.0-preview.3/NanoIngest-Motion-en.mp4) · 21 秒，使用模拟数据

## 选择版本

| 版本 | 界面与授权 | 下载与使用说明 |
| --- | --- | --- |
| **正式版 0.1.1** · Build 11 | 简体中文界面，提供「快速设置」。自动导入需要完全磁盘访问权限。 | [下载 ZIP](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.1.1/NanoIngest-0.1.1.zip) · [正式版指南](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.1/README.md) |
| **0.2.0-preview.3** · Build 15 | 使用简体中文或英文，按选定目录授权，在同一窗口查看传输、校验和待传任务。 | [下载 ZIP](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.0-preview.3/NanoIngest-0.2.0.zip) · [预览版说明](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0-preview.3) |

两个安装包均适用于搭载 **Apple Silicon** 且运行 **macOS 14 或更高版本** 的 Mac。应用采用临时签名，未经 Apple 公证，macOS 可能阻止打开。也可[从源码构建](#从源码构建)。

下文介绍 **Build 15**。双语旧版用户可查看 [0.1.2 指南](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2-preview.1/README.md)。

> **升级前**，请先完成待传任务，退出旧版，备份 `~/Library/Application Support/NanoIngest/` 和待传目录。各版共用本地配置和账本，请勿同时运行。旧规则中的删除、覆盖和通知选项仍然生效。

## Build 15 更新

- 覆盖已有文件或补传时，应用会**回读副本并核对 SHA-256**。直传后自动删除原件前也会执行这项校验。复制规则或更换相机来源后，删除原件选项会自动关闭。
- 即使同一轮补传成功，概览仍会保留**相机断开和原件清理失败**的提示。若保存的授权指向其他目录，请重新选择文件夹。
- **导入账本**能正确排序同一秒内的记录，批量操作前会重新核对列表和所选记录。切换页面和传输阶段时标题直接更新。「设置」整行高亮，右侧问号仍可单独打开帮助。
- 应用能区分不同服务器上的同名 SMB 共享。修改 **Telegram** 令牌或聊天 ID 后会暂停自动发送，核对收件人后可重新开启。

[查看完整更新](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/CHANGELOG.md) · [对比 Build 14 与 15](https://github.com/Start-All/NanoIngest-macOS/compare/0.2.0-preview.2...0.2.0-preview.3)

## 第一次导入

1. 下载 `NanoIngest-0.2.0.zip`，按下方方法核对文件。解压后，将 NanoIngest 移到「应用程序」。可在「设置 → 通用」确认版本为 `0.2.0-preview.3 (15)`。
2. 如果使用 NAS，先在访达挂载共享。打开「概览」，点「选择目标文件夹」。首次试用建议选择空目录，保持删除原件关闭。若想先检查规则，请在配对前关闭「自动导入」。
3. 连接相机，在设备上选择「文件传输 → 内置存储」。访达中出现相机后，点「选择相机文件夹」，选中 `DCIM`。默认扫描其下 `DJI_001` 目录中的 MP4 和 MOV 文件。
4. 按 macOS 提示授权选定目录，在「帮助与权限」测试读写。开启「自动导入」后，应用会在配对完成时检查已连接的相机。若已关闭，请点「立即检查」。
5. 在「导入账本」选中文件，打开「文件信息」，核对目标路径和实际校验方式。用访达打开副本，确认内容后再决定如何处理原件。

<details>
<summary>核对 Build 15 安装包的 SHA-256</summary>

保留原文件名，在 ZIP 所在目录运行以下命令。校验成功会显示 `NanoIngest-0.2.0.zip: OK`。如果校验失败，请停止安装并从[发布页](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0-preview.3)重新下载。

```sh
echo '0755153e0c8d0cb5a9380f127e2e6a389404259e290ac44a75978d3a9b746712  NanoIngest-0.2.0.zip' | shasum -a 256 -c -
```

</details>

例如，按规则时区在 2026 年 1 月 17 日拍摄的一段视频，默认保留原文件名。

```text
相机    DCIM/DJI_001/DJI_0001.MP4
目标    <目标文件夹>/2026/2026-01-17/DJI_0001.MP4
```

## 概览和队列

「概览」平时显示来源、目标、最近文件和待传空间。传输时，标题切换为「自动导入」。**圆环只显示当前文件、当前阶段的进度**。蓝色表示写入，绿色表示回读。写入达到 100% 后还可能在校验。传输结束后回到概览，浏览其他页面时不会被切走。

![相机已断开，两段暂存素材在目标恢复后依次补传并通过回读校验，队列归零](https://raw.githubusercontent.com/Start-All/NanoIngest-macOS/0.2.0-preview.3/docs/media/offline-zh-Hans.gif)

示例中两份副本共 2.35 GB，目标恢复后从 Mac 依次补传。设备、文件和速率均为[模拟数据](docs/demo.md)，时间经过压缩。

「工作区」包含概览、待传队列和导入账本。「管理」包含导入规则和存储与网络。「运行日志」已移至菜单栏，关闭日志即可回到原页面。

## 读懂导入账本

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

关闭窗口后应用仍在菜单栏运行。可在「偏好设置」管理登录启动、系统通知和 Telegram。Build 15 按选定目录检查权限，无需预先授予完全磁盘访问权限。

- **Telegram 默认关闭。** 启用后可分别选择设备连接、开始传输、完成、暂存、失败、补传和弹出通知。消息可能包含设备名、规则名、日期、文件名或错误信息。在发送测试消息前确认机器人和收件人。
- 令牌和聊天 ID 以明文保存在本机配置中。设置导出默认排除这两项，仍含路径、文件夹书签和网络位置。只导入可信备份。备份不含账本或素材。
- 重置会关闭登录项并清空配置和账本，保留素材与 macOS 系统权限。重置不会备份文件，失去账本记录的副本不会自动补传。
- 反馈问题请用虚构路径和文件名。不要提交配置、账本、私人媒体、凭据或未经脱敏的日志。安全问题请按[安全报告指南](SECURITY.md)私密反馈。

<details>
<summary>可选的 Telegram 配置</summary>

在 `@BotFather` 中用 `/newbot` 创建机器人，妥善保管令牌。向机器人发送 `/start`，或授予它在测试群组或频道内发言的权限。在「偏好设置 → 通知」输入令牌和聊天 ID 或 `@channelusername`，核对收件人后发送测试消息。开启 Telegram 后只勾选需要的事件。从 Mac 移除令牌不会将其撤销。

</details>

## 从源码构建

直接构建 `main` 会得到 0.1.2（Build 12）。以下命令将 [Build 15 源码](https://github.com/Start-All/NanoIngest-macOS/tree/0.2.0-preview.3) 下载到新目录，保留现有工作区。

[![0.2 预览分支构建与测试](https://github.com/Start-All/NanoIngest-macOS/actions/workflows/ci.yml/badge.svg?branch=preview%2F0.2.0)](https://github.com/Start-All/NanoIngest-macOS/actions/workflows/ci.yml?query=branch%3Apreview%2F0.2.0)

构建需要安装完整的 Xcode 26 或更高版本。测试使用临时目录和模拟数据，无需连接相机或 NAS。

```sh
git clone --depth 1 --branch 0.2.0-preview.3 https://github.com/Start-All/NanoIngest-macOS.git NanoIngest-preview-3
cd NanoIngest-preview-3
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcrun swift test
xcrun swift run NanoIngestSelfTest
zsh scripts/build-app.sh
python3 scripts/check-package.py dist/NanoIngest-0.2.0.zip
```

[Build 15 的 macOS CI](https://github.com/Start-All/NanoIngest-macOS/actions/runs/51502672706) 通过了 148 项单元测试、14 项自测、双语资源检查和打包检查。自动化测试未覆盖实体相机、真实 SMB 共享、Telegram 实际送达或 macOS 14 真机。自行构建的 ZIP 摘要可能与发布附件不同。

由 [@Start-All](https://github.com/Start-All) 维护。欢迎通过[贡献指南](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/CONTRIBUTING.md)参与开发。[实现说明](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/docs/architecture.md)介绍文件校验、队列恢复和原件清理。源码采用 [MIT 许可证](LICENSE)。
