<a name="english"></a>

# How NanoIngest imports and recovers files

[Home](../README.md) · [User guide](guide.en.md) · [0.1.1 design notes](design.en.md) · [Contributing](contributing.en.md) · [简体中文](#简体中文)

This guide describes the experimental [0.2.1 · Build 24](changelog.en.md) implementation. [0.2.0 · Build 17](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0) is also a pre-release. For the latest stable release, see [0.1.2](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2) and its [user guide](stable.md#english).

NanoIngest finds new clips, organizes them, records the evidence for each copy and keeps offline work recoverable. Mounting, writing, verification, persistence and ejection have separate outcomes.

## From connection to copy

1. [VolumeMonitor](../Sources/NanoIngestApp/VolumeMonitor.swift) merges Disk Arbitration and workspace events. [VolumeProbe](../Sources/NanoIngestApp/VolumeProbe.swift) reads device metadata off the main thread. Unmounting cancels the corresponding work. Startup and manual scans also find attached cameras.
2. [ImportCoordinator](../Sources/NanoIngestApp/ImportCoordinator.swift) separates camera scans from queue delivery. Turning off automatic camera checks still allows explicit scans and delivery for enabled rules. Each pass takes a settings snapshot. Idle monitoring uses events without a polling loop.
3. [MediaScanner](../Sources/NanoIngestCore/MediaScanner.swift) matches rules against the volume, then enumerates the authorized folder. Read failures are distinct from an empty scan and block automatic ejection for that pass.
4. [ImportPlan](../Sources/NanoIngestCore/ImportPlan.swift) resolves dates and renders the path. The duplicate key preserves the 0.2.0 field order and timestamp precision across the rule, device, relative source path, size, modification time, destination and requested path. Explicit retries use the actual recorded path, including a collision suffix. If a digest was recorded, the retry must match it even when the filename, size and modification time are unchanged.
5. [TransferEngine](../Sources/NanoIngestCore/TransferEngine.swift) chooses the direct or staged route. [FileTransaction](../Sources/NanoIngestCore/FileTransaction.swift) streams bounded chunks into a temporary sibling, checks the written length and publishes by renaming. The rule selects read-back for ordinary copies. Replacements, queue deliveries and direct writes before automatic original removal require SHA-256 read-back. [MediaStorage](../Sources/NanoIngestCore/MediaStorage.swift) anchors operations to open directory descriptors and rejects unsafe components and symlinks below them. A new file appearing during a normal copy cannot silently be overwritten.

## What can be removed

| Situation | Behavior |
| --- | --- |
| Direct camera import | Originals stay by default. With deletion selected, [SourceCleanup](../Sources/NanoIngestCore/SourceCleanup.swift) waits for the pass to finish. Each participating rule must permit deletion, write a new file, pass mandatory SHA-256 read-back and persist its record. The original and copies are checked again before removal. |
| Offline destination | The default rule gives each pending job its own subdirectory. Staging records the original destination, relative path and digest. The camera can disconnect. |
| Queue delivery | [QueueRoute](../Sources/NanoIngestCore/QueueRoute.swift) checks the rule and destination. Without the original digest, the local copy stays queued. Delivery checks the recorded digest and rechecks the target after saving the record. If the target changed, the app attempts to restore the pending record, keeps the local file and reports a failure. |
| Name conflict | Identical content and a name-only skip have distinct evidence. After a name-only skip, find the retained local file in File Info. |
| Write or verification failure | The source stays in place. Completed files retain individual records. An interrupted file starts again from the beginning. |

[FolderReference](../Sources/NanoIngestCore/FolderReference.swift) checks the resolved bookmark against the selected path. A moved bookmark cannot silently redirect a rule. Destination checks cover rendered template paths and existing parents of a new queue. Before removing originals or queued copies, the engine checks the open roots, file identities and status-change timestamps again.

[ImportDatabase](../Sources/NanoIngestCore/ImportDatabase.swift) serializes whole passes, retries, removals and resets across suspension points within the app process. [LedgerIndex](../Sources/NanoIngestCore/LedgerIndex.swift) indexes IDs and duplicate keys, preserving queue order. The stored format remains a JSON array with ISO 8601 dates. The in-memory index changes after successful replacement. Older records without verification evidence show that the result was not recorded.

[SettingsFile](../Sources/NanoIngestCore/SettingsFile.swift) reads complete schema 4 settings from 0.2.0 and 0.2.1. Version 0.2.1 requires the automatic import choice (`importOnConnect`) and at least one rule. Each rule needs a unique identifier. A missing file starts a new configuration. An unreadable file pauses automatic import and stays in place.

Version 0.1.2 also uses schema 4 but omits `importOnConnect`. [Back up and isolate data](guide.en.md#install-or-upgrade) before switching series.

Media and ledger commits are separate. Power loss can leave a partial file or a published copy without a receipt. Preserve the camera, queue and app data before recovery and check the destination first. Run only one build at a time. Clearing the ledger leaves any orphaned staged copies for manual recovery.

## Window and controls

[AppModel](../Sources/NanoIngestApp/AppModel.swift) consumes ordered events. A run may process a camera and the local queue in succession. The first failure stays visible at the end of the run. Later successful deliveries cannot trigger the green completion check for that run. [LibraryState](../Sources/NanoIngestApp/Library/LibraryState.swift) owns navigation, searches and sheets. [Overview](../Sources/NanoIngestApp/Monitor/ImportMonitor.swift) normally shows endpoints, recent files and queue usage. The ring, throughput, route, session results and pending work appear with actual file progress. A scan, countdown or empty pass keeps the everyday layout. An import never changes the selected page.

[TransferStatistics](../Sources/NanoIngestApp/TransferStatistics.swift) uses the monotonic sampling clock for a 30-second history. Writes and read-back use separate byte deltas. Successful counts come from committed records. [LedgerProjection](../Sources/NanoIngestApp/LedgerProjection.swift) restricts grouped selections to visible search results.

[Overview](../Sources/NanoIngestApp/Monitor/ImportMonitor.swift) reserves one line for the title and two for the explanation. Mounts, permission checks and long filenames leave the route card in place. Only the status dot changes color gradually. When the first progress sample arrives or a pass ends, the header, route and lower panels switch together so the card cannot cover the gauge.

[InterfaceMotion](../Sources/NanoIngestApp/Library/InterfaceMotion.swift) keeps selection and progress animations local. The arc, percentage and byte count share a 180 ms linear interpolation. Final values appear immediately. A new file, destination or verification phase starts a fresh gauge and speed trace. Reduce Motion shows each sample directly. Copying and verification never wait for animation.

Both automatic eject options start off. After an empty scan, the ten-second countdown waits for the queue check and requires agreement from every matching rule. An offline destination alone allows the countdown. A queue transfer or preflight failure cancels it. Cancellation, removal, a fresh scan, relevant configuration changes or stopping monitoring clear it. Ejection notifications wait for the system to confirm both unmount and eject.

## Settings and external services

- [SettingsWriter](../Sources/NanoIngestApp/SettingsWriter.swift) coalesces edits. [SettingsFile](../Sources/NanoIngestCore/SettingsFile.swift) and the ledger use [PrivateFileStore](../Sources/NanoIngestCore/PrivateFileStore.swift) to write private files and replace atomically. Unreadable data remains available for recovery.
- [SMBShare](../Sources/NanoIngestCore/SMBShare.swift) keeps the host, port and share name. Automatic remount requests and Bonjour discovery are opt-in. Finder handles authentication.
- [TelegramComposer](../Sources/NanoIngestApp/TelegramComposer.swift) builds messages and [TelegramOutbox](../Sources/NanoIngestApp/TelegramOutbox.swift) sends them in order. Ejection proceeds independently. Local settings contain the token in plaintext. Exports omit the token and chat ID by default.

[Core tests](../Tests/NanoIngestCoreTests) · [App tests](../Tests/NanoIngestAppTests) · [Simulated demo](demo.md#english) · [Hardware checks](contributing.en.md#hardware-checks)

<a name="简体中文"></a>

## 一次导入如何完成

[English](#english) · [中文首页](../README.zh-Hans.md) · [使用指南](guide.md) · [0.1.1 设计记录](../NanoIngest-0.1.1-design.md) · [开发指南](../CONTRIBUTING.md#简体中文)

本文介绍实验版 [0.2.1 · Build 24](../CHANGELOG.md#简体中文) 的导入与恢复流程。[0.2.0 · Build 17](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0) 也属于预发布版。最新正式版请见 [0.1.2](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2) 和[正式版指南](stable.md#简体中文)。

用户选好相机和目标后，应用要能识别新素材、按规则归档、说明副本是否可用，并在目标离线时保留可恢复的任务。设备挂载、写入完成、校验通过、账本保存和安全弹出各有独立的结果。

## 从接入到写入

1. [VolumeMonitor](../Sources/NanoIngestApp/VolumeMonitor.swift) 汇总 Disk Arbitration 和系统工作区的挂载、卸载与唤醒事件。[VolumeProbe](../Sources/NanoIngestApp/VolumeProbe.swift) 在后台读取设备描述。重复通知会合并，卸载会取消对应工作。应用启动和手动检查也能发现已经连接的相机。
2. [ImportCoordinator](../Sources/NanoIngestApp/ImportCoordinator.swift) 区分相机扫描和本地队列补传。关闭自动导入后仍可手动扫描，已启用规则的待传文件仍能送达。每次操作采用启动时的规则快照。空闲时无需定时轮询。
3. [MediaScanner](../Sources/NanoIngestCore/MediaScanner.swift) 用卷信息匹配规则，在授权目录内枚举素材。无法读取与扫描为空会得到不同结果。每次扫描失败都会阻止这轮自动弹出。
4. [ImportPlan](../Sources/NanoIngestCore/ImportPlan.swift) 读取文件日期并渲染路径。去重键沿用 0.2.0 的字段、顺序与时间精度，包含规则、设备、来源相对路径、大小、修改时间、目标和预期路径。重传沿用账本中的实际路径，包括同名冲突时追加的编号。账本已有内容摘要时，即使文件名、大小和修改时间均未变化，重传也要核对摘要。
5. [TransferEngine](../Sources/NanoIngestCore/TransferEngine.swift) 按规则选择直传或暂存。[FileTransaction](../Sources/NanoIngestCore/FileTransaction.swift) 分块读取，在目标同目录创建独立临时文件，在改名前检查写入字节数。普通新副本按规则回读，覆盖、补传和准备自动删除原件的直传强制执行 SHA-256 回读。[MediaStorage](../Sources/NanoIngestCore/MediaStorage.swift) 通过已打开的目录操作子路径，拒绝越界组件和符号链接。普通写入不会覆盖临时出现的同名文件。

## 哪一份能被清理

| 情况 | 处理方式 |
| --- | --- |
| 相机直传 | 默认保留原件。选择删除后，[SourceCleanup](../Sources/NanoIngestCore/SourceCleanup.swift) 会等整轮扫描结束，要求涉及该文件的规则都允许删除、已写入新副本、通过强制 SHA-256 回读并完成记账。清理前再检查原件和目标是否变化。 |
| 目标离线 | 默认规则为每项任务分配独立的本地子目录。暂存成功后记下原目标、相对路径和摘要。相机可以断开。 |
| 补传 | [QueueRoute](../Sources/NanoIngestCore/QueueRoute.swift) 核对规则与目标。缺少源文件摘要时保留本地副本和待传记录。补传时比对已记录的摘要。记账后再检查目标，确认无变化才清理本地副本。如果此时目标已被替换，应用尝试恢复原待传记录，保留副本并报告失败。 |
| 同名文件 | 已比对出相同内容和仅按名称跳过有不同标记。仅按名称跳过时，保留本地文件，在账本的文件信息里可找到它。 |
| 写入或校验失败 | 保留来源。已完成的文件有各自的记录，下次只需重新处理未完成项。中途取消的文件从头复制。 |

[FolderReference](../Sources/NanoIngestCore/FolderReference.swift) 核对授权书签和所选路径，拒绝将移动后的书签直接用于其他目录。目标检查覆盖模板展开后的路径和待传目录已存在的上级目录。清理原件或待传副本前还会核对打开的目录、文件标识及其状态变更时间。

[ImportDatabase](../Sources/NanoIngestCore/ImportDatabase.swift) 在同一应用进程内串行处理导入、补传、重传、移除和重置，跨异步等待保持互斥。[LedgerIndex](../Sources/NanoIngestCore/LedgerIndex.swift) 索引记录 ID 和去重键，保留队列顺序。仍以 ISO 8601 日期写入 JSON 数组。文件替换成功后才更新内存索引。旧记录缺少校验依据时，界面会如实标为未记录。

[SettingsFile](../Sources/NanoIngestCore/SettingsFile.swift) 读取 0.2.0 和 0.2.1 写出的完整第 4 版配置。0.2.1 的配置必须包含自动导入选项（`importOnConnect`）和至少一条规则。每条规则都需要唯一标识。文件不存在时使用新配置，无法读取时暂停自动导入并保留原文件。

0.1.2 的配置版本号也是 4，但缺少 `importOnConnect` 字段。跨系列切换前请先[备份并隔离数据](guide.md#安装与升级)。

文件系统和账本分别提交。突然断电可能留下临时文件或尚未记账的目标副本。遇到异常先保留相机、待传目录和应用数据，并检查目标。不要并行运行多个版本。选择清空账本后，孤立的暂存文件需要人工处理。

## 概览与控制

[AppModel](../Sources/NanoIngestApp/AppModel.swift) 接收有序事件。一次调度可能先后处理相机和本机待传区。本轮首次失败的原因会保留到任务结束，后续补传成功也不会触发绿色完成勾。[LibraryState](../Sources/NanoIngestApp/Library/LibraryState.swift) 单独管理导航、搜索和面板。[概览](../Sources/NanoIngestApp/Monitor/ImportMonitor.swift) 默认呈现来源和目标、最近文件、待传队列。收到实际文件进度后，才显示圆环、速度、传输路径、本次结果和待处理项。单纯扫描、空闲倒计时和没有新文件的检查都保留日常概览。切换时不改变当前选页。

[TransferStatistics](../Sources/NanoIngestApp/TransferStatistics.swift) 按采样时的单调时钟计算最近 30 秒的速率。写入和回读各用自己的字节增量。成功数量来自落盘后的记录。[LedgerProjection](../Sources/NanoIngestApp/LedgerProjection.swift) 只对当前筛选结果计算分组和批量选择，隐藏文件不会被误选。

[概览](../Sources/NanoIngestApp/Monitor/ImportMonitor.swift)为单行标题和两行说明预留空间。连接相机、刷新授权或扫描长文件名时，来源和目标卡片保持原位，只有状态点过渡颜色。首个进度样本到达和本轮结束时，标题、卡片和下方内容同步切换，避免卡片盖住进度环。

[局部动效](../Sources/NanoIngestApp/Library/InterfaceMotion.swift)保留侧边栏高亮和进度反馈。圆环、百分比和字节数共用 180 毫秒的线性插值。阶段终值直接显示，新文件、目标切换和回读各自开始新的进度与速率曲线。启用「减弱动态效果」后直接显示实测值。导入和校验流程不等待动画结束。

两种自动弹出都默认关闭。未发现新素材时，须等队列检查完成，且所有匹配规则都允许，才会启动 10 秒倒计时。仅目标离线时仍可倒计时。开始补传或补传前检查失败都会取消倒计时。取消、拔出、重新扫描、调整相关设置或停止监控会取消倒计时。弹出通知在系统确认卸载和弹出后发送。

## 设置与外部服务

- [SettingsWriter](../Sources/NanoIngestApp/SettingsWriter.swift) 合并连续编辑。[SettingsFile](../Sources/NanoIngestCore/SettingsFile.swift) 和账本都通过 [PrivateFileStore](../Sources/NanoIngestCore/PrivateFileStore.swift) 私密写入并替换文件。无法解析的配置或账本会保留，供用户恢复。
- [SMBShare](../Sources/NanoIngestCore/SMBShare.swift) 只保留连接共享所需的主机、端口和共享名。自动连接和 Bonjour 发现需要主动开启，账户认证由访达处理。
- [TelegramComposer](../Sources/NanoIngestApp/TelegramComposer.swift) 生成消息，[TelegramOutbox](../Sources/NanoIngestApp/TelegramOutbox.swift) 按顺序发送。发消息不会阻塞弹出。令牌在本地设置中为明文，设置导出默认排除令牌和聊天 ID。

[核心测试](../Tests/NanoIngestCoreTests) · [应用测试](../Tests/NanoIngestAppTests) · [模拟数据演示](demo.md#简体中文) · [需要硬件的检查](../CONTRIBUTING.md#实机复核清单)
