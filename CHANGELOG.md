# NanoIngest changelog

[Full changelog in English](docs/changelog.en.md) · [Releases](https://github.com/Start-All/NanoIngest-macOS/releases) · [简体中文](#简体中文)

**[0.2.1 · Build 24](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.1)** fixes idle ejection after queue errors, protects settings from empty backups and improves camera status messages.

[Compare 0.2.0 and 0.2.1](https://github.com/Start-All/NanoIngest-macOS/compare/0.2.0...0.2.1) · [Upgrade guide](docs/guide.en.md#install-or-upgrade) · [Preview history](docs/changelog.en.md#020-preview--build-16)

The 1.x tags reconstruct one day of development. The [0.1.1 release](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.1) uses a new bundle identifier and a rebuilt app package. The source snapshots use generic examples and test identifiers.

<a name="简体中文"></a>

## NanoIngest 开发历程

[中文首页](README.zh-Hans.md) · [使用指南](docs/guide.md) · [English changelog](docs/changelog.en.md)

**[0.2.1 · Build 24](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.1) 是最新正式版。** 早期开发使用 1.x 编号。正式打包时改为 0.1.1，内部构建号延续到 11。本仓库提供经过隐私处理的源码和重新打包的应用，保留开发时的版本号与构建号。

## 0.2.1 正式版 · Build 24

[查看正式版](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.1) · [比较 0.2.0 与 0.2.1](https://github.com/Start-All/NanoIngest-macOS/compare/0.2.0...0.2.1) · [安装与升级](docs/guide.md#安装与升级)

Build 24 替换了同一版本号下的 Build 18 和 23。请重新下载并按[升级指南](docs/guide.md#安装与升级)核对校验值。

- 未发现新素材时，应用会先检查待传队列，再启动自动弹出倒计时。补传前校验失败时，相机保持连接，错误提示持续可见。
- 补传在复制前失败时，活动记录会显示具体文件名，统计也会把这些失败归入补传。
- 导入规则为空的备份无法覆盖当前设置。
- 概览会显示相机权限检查进度和需要处理的问题。经典样式的侧栏缩到最窄时，英文菜单 **Storage & Network** 也能完整显示。

### 0.2.1 的其他改动

- 默认使用 macOS 原生样式。在「设置 → 通用」关闭「使用 macOS 原生样式」即可恢复 0.2.0 的浅蓝圆角侧栏和较大标题。
- 英文界面在中等窗口宽度下切换队列与账本时，搜索框也能保持原宽。启用状态筛选后，筛选图标会变为实心。
- 待传记录缺少源文件 SHA-256 时，保留本地副本和待传记录，其他正常文件继续补传。
- 侧边栏可拖动调宽，也可用工具栏按钮收起。窗口变窄时自动收起，重新加宽后恢复。手动隐藏的侧边栏会保持隐藏。窗口最小可缩至 680 × 470 点。
- 概览、待传队列、导入规则和设置会按可用空间调整布局。窄窗口下，账本和队列的「立即检查」和「按文件夹分组」移到「更多操作」，「文件信息」改用弹出面板。
- 修复导入账本与待传队列切换时右上角的闪烁。搜索框和共用按钮保持原位，加载期间不会短暂显示另一页的记录。
- 菜单栏仅在空闲时恢复带云朵标记的硬盘图标。传输、警告和待传状态的图标保持不变。

支持从 0.2.0 和 0.2.1 正式版直接升级。移除了更早版本的配置迁移和已停用的界面模式。预览版不在支持范围内。Build 24 通过 171 项单元测试和 14 项自测。

## 0.2.0 正式版 · Build 17

[查看正式版](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0) · [比较 0.1.1 与 0.2.0](https://github.com/Start-All/NanoIngest-macOS/compare/0.1.1...0.2.0) · [安装与升级](docs/guide.md#安装与升级)

本版基于 [Preview 4 · Build 16](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0-preview.4)，通过 151 项单元测试和 14 项自测。

- 相比 0.1.1，界面新增英文，自动导入按所选文件夹检查权限，无需授予完全磁盘访问权限。
- 概览集中显示相机、目标和待传文件。传输时显示进度、速率与校验结果。可在导入账本中搜索文件、查看副本校验记录或批量请求重传。
- 关闭自动导入后，仍可手动检查。目标恢复可用时，已启用规则下的暂存文件可自动补传，无需重接相机。覆盖文件、补传和直传后自动删除原件前均需通过 SHA-256 回读校验。

**升级前**，请完成待传任务，从菜单栏退出旧版，备份配置、账本和待传目录。各版本共用本地数据，请勿同时运行。连接相机前请核对原有的删除、覆盖和通知选项，升级后这些设置仍然生效。

## 0.2.0 预发布版 · Build 16

[查看预发布版](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0-preview.4) · [比较 Build 15 与 16](https://github.com/Start-All/NanoIngest-macOS/compare/0.2.0-preview.3...0.2.0-preview.4) · [导入与恢复](docs/architecture.md#简体中文)

- 相机接入、权限刷新或扫描长文件名时，概览中的来源和目标卡片保持原位。重复收到同一设备的挂载通知时，界面不再短暂显示「未连接」。
- 传输开始和结束时，概览各区域同步切换，避免卡片遮挡进度环。记录保存后显示「已写入账本」。
- 每个文件的写入和回读分别绘制速率曲线。每个阶段结束时立即显示最终进度，避免动画延续到下一阶段。

## 0.2.0 预发布版 · Build 15

[查看预发布版](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0-preview.3) · [比较 Build 14 与 15](https://github.com/Start-All/NanoIngest-macOS/compare/0.2.0-preview.2...0.2.0-preview.3) · [导入与恢复](docs/architecture.md#简体中文)

- 覆盖已有目标、从待传区写入目标和直传后自动删除原件前，强制执行 SHA-256 回读。重传时比对账本中已有的摘要。原件或目标变动、目录被替换或书签与所选路径不符时，中止有风险的操作并保留来源。
- 防止目录模板或待传路径绕回相机。相机中途断开或清理失败时保留错误提示。同一轮后续补传成功不会盖掉之前的错误。
- 修正同一秒内多条记录的排序。批量操作前会核对选择和列表是否仍然一致。暂停自动导入时保留已排队的手动检查。重置失败时尝试恢复配置，退出时等待传输及账本操作完成。
- 侧边栏保留工作区与管理两组，设置和帮助固定在底部。工作区只列出概览、待传队列和导入账本。可从菜单栏的 NanoIngest 菜单打开「运行日志」。选中设置时整行高亮，右侧问号仍可单独打开帮助。切换页面或传输阶段时标题直接更新，进度环和数值继续平滑变化。调整账本行距和窄窗口中的队列布局，按规则显示启用状态与目标可用性。传输时显示当前规则与实际校验方式。
- SMB 连接检查区分同名共享。编辑 Telegram 令牌或聊天 ID 后自动关闭发送，确认收件人后可重新开启。修复长消息截断及清理失败漏报。
- 发布前检查模拟素材的元数据、应用包权限与可执行文件。新包通过验证后才替换已有 ZIP。通过严格并发检查、148 项单元测试和 14 项自测。

## 0.2.0 预发布版 · Build 14

[查看预发布版](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0-preview.2) · [比较 Build 13 与 14](https://github.com/Start-All/NanoIngest-macOS/compare/0.2.0-preview.1...0.2.0-preview.2) · [动效演示](docs/demo.md#简体中文)

- 侧边栏选中背景跟随当前行。概览中的来源和目标在实际传输时移到进度下方，结束后返回原位。扫描和空闲时保留日常概览。
- 圆环、百分比和字节数同步更新。切换文件、目标和回读阶段时重新起算，避免倒转和沿用旧速率。账本更新期间保留最后一次读数。
- 只有本次导入的副本全部通过 SHA-256 校验且没有待传或错误时，概览才显示绿色完成勾。安全弹出和网络提示不会重放该反馈。
- 支持 macOS「减弱动态效果」。启用后选中背景、进度和计数直接更新。导入规则与原件处理方式保持不变。

## 0.2.0 预发布版 · Build 13

[查看预发布版](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0-preview.1) · [比较 Build 12 与 13](https://github.com/Start-All/NanoIngest-macOS/compare/0.1.2-preview.1...0.2.0-preview.1) · [导入过程与恢复](docs/architecture.md#简体中文) · [双语演示](docs/demo.md#简体中文)

- 合并简单与高级模式。侧边栏按工作区和管理分组。平时的概览显示设备、目标、最近文件和队列。写入和回读时原地显示进度、速率、去向、校验结果和待处理项。
- 分开控制接入时自动导入、手动扫描和补传。导入账本支持搜索、排序、分组、批量重传和查看校验依据。相机离线时待传队列仍可工作。
- 复制前核对来源，使用独立临时文件，检查同名冲突并保留原目标。默认保留相机原件。如启用删除，需相关规则全部同意、直传写入、SHA-256 回读和记账成功。仅按名称跳过的暂存副本会保留。
- 延续旧版配置、账本和去重键。新增可选的校验记录，旧记录缺失时标注为未记录。读取失败时保留原文件。更换版本前请退出应用并备份应用数据和待传目录。
- 按所选目录检查读写权限，自动连接 SMB 和 Telegram 默认关闭。导出设置默认排除令牌和聊天 ID。旧设置中已启用的选项仍会生效。
- 新增原生分层应用图标、中英文界面截图、队列演示和自动化测试。CI 检查导入兼容性、中断后恢复、权限、翻译、演示素材和应用包。真实相机、SMB、弹出及通知服务仍需实机验证。

## 0.1.2 预览版 · Build 12

[查看预发布版](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2-preview.1) · [比较 Build 11 与 12](https://github.com/Start-All/NanoIngest-macOS/compare/0.1.1...0.1.2-preview.1)

- 菜单、规则、导入账本、错误、通知和系统权限说明支持英文与简体中文。保存导出文件前会提醒用户保护令牌、聊天 ID、路径和文件夹书签。
- 增加双语使用与开发说明、[模拟演示](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2-preview.1/docs/demo.md)和[安全问题报告指南](SECURITY.md)。源码与新应用包附带 MIT 许可证。
- 使用 GitHub Actions 检查 macOS 构建、自测、翻译参数、安装包内容和 ZIP 元数据。未改变配置格式或导入账本格式。当时的正式版仍为 0.1.1。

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

重新构建的 0.1.1 已通过压缩包完整性检查、解压和本地签名校验。打包脚本在签名前移除调试符号并检查构建路径，压缩时省略本地用户与组编号。步骤见[复测与打包指南](CONTRIBUTING.md#简体中文)。
