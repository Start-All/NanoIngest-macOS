# NanoIngest changelog

[Full changelog in English](docs/changelog.en.md) · [Releases](https://github.com/Start-All/NanoIngest-macOS/releases) · [简体中文](#简体中文)

**[0.1.2 is the latest stable release](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2).** It includes English and Simplified Chinese menus and warns about private data before exporting settings. If you encounter issues with the experimental [0.2.0](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0) or [0.2.1](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.1) prerelease, [switch back to 0.1.2 after separating your data](docs/stable.md#switching-from-02).

<a name="简体中文"></a>

## NanoIngest 开发历程

[中文首页](README.zh-Hans.md) · [所有发布版本](https://github.com/Start-All/NanoIngest-macOS/releases) · [English changelog](docs/changelog.en.md)

**[0.1.2 是最新正式版](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2)，推荐日常使用。** 0.2.0 和 0.2.1 均为实验性预发布版。如遇问题，请先[备份并隔离数据，再切回 0.1.2](docs/stable.md#从-02-系列切回)。

**安装包更新**　0.1.1、0.1.2、0.2.0 和 0.2.1 均改用 DMG。打开磁盘映像，将 NanoIngest 拖到「应用程序」即可安装。各版本保留原有的应用和签名，校验值以各自的发布页为准。

## 0.1.2 正式版 · Build 12

[下载与发布说明](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2) · [0.1.2 使用指南](docs/stable.md#简体中文) · [与 0.1.1 比较](https://github.com/Start-All/NanoIngest-macOS/compare/0.1.1...0.1.2)

- 应用跟随 macOS 的语言偏好，支持简体中文和英文。菜单、导入规则、账本、错误提示、通知和权限说明均提供双语版本。
- 导出设置前会提醒用户，备份中可能包含 Telegram 令牌、聊天 ID、路径和文件夹书签。设置与账本格式沿用 0.1.1。
- 源码与应用包均附带 MIT 许可证。自动化检查覆盖 macOS 构建、自测、翻译、安装包内容和元数据。

0.1.2 的自动导入需要完全磁盘访问权限。请在「快速设置」中选择相机目录、目标和本地待传文件夹。

## 0.2.1 实验性预发布版 · Build 24

[发布说明](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.1) · [与 0.2.0 比较](https://github.com/Start-All/NanoIngest-macOS/compare/0.2.0...0.2.1) · [0.2.1 使用指南](docs/guide.md)

- 未发现新素材时，先检查待传队列，再启动自动弹出倒计时。补传前校验失败时，相机保持连接，错误提示持续可见。
- 即使在复制前就发生错误，运行日志也会显示补传失败的文件名。缺少源文件 SHA-256 的副本留在本地待传队列中，其他正常文件继续补传。
- 导入规则为空的备份无法覆盖当前设置。概览会显示相机权限检查进度和需要处理的问题。
- 默认使用 macOS 原生样式。在「设置 → 通用」关闭「使用 macOS 原生样式」可恢复 0.2.0 的浅蓝圆角侧栏和较大标题。
- 窗口最小可缩至 680 × 470 点。侧边栏随窗口宽度调整，手动收起后保持隐藏。切换待传队列和导入账本时，搜索框保持原位。

**图标更新**　0.2.1 的应用已换用蓝色 N 形箭头图标并重新签名。程序代码、菜单栏图标和构建号保持不变。请使用[发布页上的新校验值](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.1)。

Build 24 通过了 171 项单元测试和 14 项自测。可读取 0.2.0 保存的设置，不支持迁移 0.1.x 的设置。

## 0.2.0 实验性预发布版 · Build 17

[发布说明](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0)

- 概览集中显示相机、目标和待传文件。传输时显示进度、速率与校验结果。可在导入账本中搜索文件、查看校验记录或批量请求重传。
- 自动导入按所选文件夹检查权限。关闭自动检查相机后，仍可手动扫描或补传。
- 目标恢复可用时，已启用规则下的暂存文件可自动补传，无需重接相机。覆盖文件、补传和直传后自动删除原件前均须通过 SHA-256 回读校验。

**图标更新**　0.2.0 的应用已换用蓝色 N 形箭头图标并重新签名。程序代码、菜单栏图标和构建号保持不变。请使用[发布页上的新校验值](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0)。

Build 17 通过了 151 项单元测试和 14 项自测。

**切换版本前**，请完成待传任务，从菜单栏退出应用，并备份配置、账本和待传目录。各版本共用本地数据，请勿同时运行，建议为每个版本单独保留备份。

## 2026-07-25 的开发记录

下表按开发顺序排列。每个标签指向本仓库中经过隐私处理的源码快照。复测列记录各版在归档时通过的自测用例数。

| 版本 · 构建 | 主要改动 | 复测通过 | 源码 |
| --- | --- | ---: | --- |
| [1.0.0 · 1](https://github.com/Start-All/NanoIngest-macOS/releases/tag/archive-1.0.0-build.1) | 相机挂载后按日期复制素材，增加 SHA-256 校验、去重、离线暂存和恢复补传。 | 5 | [查看源码](https://github.com/Start-All/NanoIngest-macOS/tree/archive-1.0.0-build.1) |
| [1.1.0 · 2](https://github.com/Start-All/NanoIngest-macOS/releases/tag/archive-1.1.0-build.2) | 加入简单模式、旧配置迁移和 Telegram 通知。当时使用钥匙串保存 Bot Token。 | 6 | [查看源码](https://github.com/Start-All/NanoIngest-macOS/tree/archive-1.1.0-build.2) |
| [1.2.0 · 3](https://github.com/Start-All/NanoIngest-macOS/releases/tag/archive-1.2.0-build.3) | 增加设备匹配通知，改由配置保存 Token。设置导出也包含 Token。 | 7 | [查看源码](https://github.com/Start-All/NanoIngest-macOS/tree/archive-1.2.0-build.3) |
| [1.3.0 · 4](https://github.com/Start-All/NanoIngest-macOS/releases/tag/archive-1.3.0-build.4) | 加入完全磁盘访问向导、来源读取和目标写入测试。权限未就绪时暂停监听。 | 9 | [查看源码](https://github.com/Start-All/NanoIngest-macOS/tree/archive-1.3.0-build.4) |
| [1.3.1 · 5](https://github.com/Start-All/NanoIngest-macOS/releases/tag/archive-1.3.1-build.5) | 尝试从子目录选择设备卷根目录。**已回退**。 | 10 | [查看源码](https://github.com/Start-All/NanoIngest-macOS/tree/archive-1.3.1-build.5) |
| [1.3.2 · 6](https://github.com/Start-All/NanoIngest-macOS/releases/tag/archive-1.3.2-build.6) | 调整 NAS 和待传目录选择，处理路径与书签冲突。**已回退**。 | 12 | [查看源码](https://github.com/Start-All/NanoIngest-macOS/tree/archive-1.3.2-build.6) |
| [1.3.0 · 4 修正](https://github.com/Start-All/NanoIngest-macOS/releases/tag/archive-1.3.0-build.4-mount-fix) | 回到初始 Build 4，合并过早到达的挂载事件，重启监听时清空去重状态，完成配对后重新检查已挂载设备。 | 10 | [查看源码](https://github.com/Start-All/NanoIngest-macOS/tree/archive-1.3.0-build.4-mount-fix) |
| [1.3.1 · 7](https://github.com/Start-All/NanoIngest-macOS/releases/tag/archive-1.3.1-build.7) | 修正 CFUUID 转换。卷根目录用于设备识别与弹出，读取权限指向 DCIM。 | 11 | [查看源码](https://github.com/Start-All/NanoIngest-macOS/tree/archive-1.3.1-build.7) |
| [1.3.1 · 8](https://github.com/Start-All/NanoIngest-macOS/releases/tag/archive-1.3.1-build.8) | 修复 Bonjour 重复启动时的状态显示。只有实际开始传输或暂存时才发开始通知。 | 12 | [查看源码](https://github.com/Start-All/NanoIngest-macOS/tree/archive-1.3.1-build.8) |
| [1.3.5 · 9](https://github.com/Start-All/NanoIngest-macOS/releases/tag/archive-1.3.5-build.9) | 导入账本取代历史页，增加原路径重传。连接 SMB 前检查挂载状态，按媒体日期汇总通知，限制大文件复制的进度更新频率。 | 14 | [查看源码](https://github.com/Start-All/NanoIngest-macOS/tree/archive-1.3.5-build.9) |
| [1.3.6 · 10](https://github.com/Start-All/NanoIngest-macOS/releases/tag/archive-1.3.6-build.10) | 可在无新素材时延迟 10 秒弹出。系统确认卸载和弹出后才通知。 | 14 | [查看源码](https://github.com/Start-All/NanoIngest-macOS/tree/archive-1.3.6-build.10) |
| [0.1.1 · 11](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.1) | 将 Telegram 通知改为串行发送，避免安全弹出消息抢在传输完成消息之前发出。设备弹出无需等待请求结束。 | 14 | [查看源码](https://github.com/Start-All/NanoIngest-macOS/tree/0.1.1) |

## 三次影响使用方式的修改

### 为什么回到 Build 4

早期配对流程把相机卷的根目录和素材的读取目录混在一起。Build 5 和 6 尝试通过目录选择器解决这个问题，随后撤回。回到 Build 4 后，先让挂载事件等待卷信息稳定，再处理系统返回的 UUID 类型。Build 7 将设备识别与目录授权分开，用户只需在相机上选择 `DCIM`。

[比较两份 Build 4](https://github.com/Start-All/NanoIngest-macOS/compare/archive-1.3.0-build.4..archive-1.3.0-build.4-mount-fix) · [查看 Build 7 的卷标识转换](https://github.com/Start-All/NanoIngest-macOS/blob/archive-1.3.1-build.7/Sources/NanoIngestCore/VolumeDescriptionParser.swift)

### 如何重新传一份已导入的视频

只读历史页不能控制下一次导入。Build 9 将界面改为直接操作去重账本。用户可为单个文件或整个目录请求重传。应用保留上次实际写入的相对路径，即使中间经过本地暂存，也能找到需要替换的目标。

[查看账本](Sources/NanoIngestCore/ImportDatabase.swift) · [查看复制和补传逻辑](Sources/NanoIngestCore/TransferEngine.swift)

### 为什么弹出通知有时先到

Build 10 会在设备弹出成功后发送通知，但两个独立的网络请求可能乱序完成。Build 11 让后一条通知等待前一条请求结束，即使前一条失败也会继续处理。磁盘弹出本身仍由系统回调驱动。

[比较 Build 10 与 11 的源文件](https://github.com/Start-All/NanoIngest-macOS/compare/archive-1.3.6-build.10..0.1.1)

## 归档与隐私处理

- **2026-07-25** 完成上述开发和 0.1.1 打包。Build 4 留下两个快照，挂载修正版单列。1.3.1 先后使用构建号 5、7、8。仅调整版本号、尚未完成修复的中间状态没有单独列出。
- **2026-08-20** 首次发布 0.1.1（Build 11）。
- **2026-12-24** 根据本地编辑差异和 0.1.1 源码重建 11 个开发快照。先按文件和上下文逆推，再正向核对。两份初始文件的新增记录仅保留了前段，缺失部分由后续完整源码逆推，已与保留片段核对。早期版本缺少原始安装包，无法逐字节比对。
- **2026-12-24** 为本仓库重新生成各版本快照和 Git 历史。用通用示例替换内部网络名称、挂载路径和地区示例，换用测试专用的设备标识。归档提交日期记录实际整理时间。

本仓库独立初始化，旧提交历史和安装包未导入。0.1.1（Build 11）使用独立的 Bundle ID 重新打包，并清理构建时写入二进制文件的本机路径。macOS 可能要求重新授权。此次打包沿用原版本号，安装包内容会有变化。

## 复测范围

上表为本仓库脱敏快照的复测结果。在 Apple Silicon 上使用 Xcode 27.3（Swift 6.4.4）执行各版 `NanoIngestSelfTest`，表内各版均无失败用例。不同构建复用了许多用例。测试使用临时目录和模拟数据，未连接实体相机、真实 SMB 共享或 Telegram 服务。

重新构建的 0.1.1 已通过安装包完整性和应用签名校验。签名前已移除调试符号并检查构建路径。步骤见[复测与打包指南](CONTRIBUTING.md#简体中文)。
