# NanoIngest 1.3.1 项目设计与实现说明

> 文档基线：NanoIngest 1.3.1（Build 8）  
> Bundle Identifier：`io.github.start-all.NanoIngest`  
> 最低系统：macOS 14  
> 文档日期：2026-07-25

## 1. 项目定位

NanoIngest 是一个原生 macOS 菜单栏应用。它的核心目标是：

1. 当 DJI Osmo Nano 通过 Vision Dock 连接到 Mac mini，并在设备上选择“文件传输：内置存储”后，自动识别新挂载的存储卷。
2. 从用户授权的 Nano `DCIM` 目录中寻找视频。
3. 按拍摄日期和用户配置的模板整理文件。
4. 将视频安全传输到用户选择的 NAS 目录。
5. NAS 不在线时先写入本地待传区，NAS 恢复后自动补传。
6. 使用 macOS 通知及 Telegram Bot 报告任务开始、完成、暂存和失败状态。

应用不依赖轮询、定时器、cron 或持续扫描。设备、网络卷和 NAS 服务均由系统事件驱动。

## 2. 核心设计原则

### 2.1 事件驱动，不轮询

NanoIngest 使用以下系统事件：

- `Disk Arbitration`：监听磁盘出现、描述更新、消失和安全弹出。
- `NSWorkspace`：监听本地卷及网络卷挂载和卸载。
- `NWBrowser`：监听 Bonjour `_smb._tcp` 服务变化。
- 应用激活事件：用户从系统设置返回时重新检查权限。

应用启动时会对当前已经挂载的卷执行一次初始扫描；“立即检查已挂载设备”是用户主动触发的一次性扫描。两者都不是周期轮询。

### 2.2 身份、授权与素材目录分离

Nano 的路径模型被拆分为三个概念：

| 概念 | 示例 | 用途 |
|---|---|---|
| 设备卷根目录 | `/Volumes/OsmoNano` | 设备身份、卷 UUID、挂载状态和安全弹出 |
| 已授权读取根目录 | `/Volumes/OsmoNano/DCIM` | macOS 安全作用域授权及实际读取起点 |
| 素材相对目录 | `DJI_001` | 在授权根目录下发现视频 |

最终素材位置为：

```text
/Volumes/OsmoNano/DCIM/DJI_001
```

设计上不要求用户选择不可选择的卷根目录。卷根目录由 Disk Arbitration 自动取得，用户只需通过系统文件夹选择器授权 `DCIM`。

### 2.3 所有用户相关路径均可配置

以下内容均不是硬编码运行条件：

- Nano 授权目录。
- Nano 素材相对目录，可配置多行。
- 视频扩展名。
- 每条规则的 NAS 目标目录。
- 共用本地待传目录。
- SMB URL。
- Bonjour 服务名称。
- 日期目录模板。
- 文件名模板。
- 时区及日期来源策略。

Bonjour 服务名称默认留空，素材目录默认为 `DJI_001`，用户可以修改。

### 2.4 权限优先

完全磁盘访问是应用的强制运行条件。检查未通过时：

- 不启动 Disk Arbitration 监听。
- 不启动 Bonjour。
- 不扫描卷。
- 不执行自动导入。
- 不执行本地待传区补传。

应用不能自行授予完全磁盘访问，只能打开系统设置、说明操作步骤，并在用户返回应用时重新检查。

### 2.5 数据安全优先

- 默认不删除 Nano 中的任何文件。
- 使用隐藏的 `.partial` 临时文件写入目标。
- 写入完成并通过配置的校验后才原子改名为正式文件。
- 传输失败时删除残留的临时文件。
- NAS 路径不存在时不会在 `/Volumes` 下创建一个同名本地目录。
- 删除源文件必须由用户在高级设置中主动开启。
- 写入本地待传区不被视为已经写入 NAS，因此不会触发源文件删除。

### 2.6 幂等和可恢复

导入账本为每个任务生成稳定的 `quickKey`。相同设备、规则、源文件和目标布局再次出现时会跳过，避免重复复制。

NAS 离线时，文件和账本状态一起进入本地待传区；NAS 恢复后继续传输，不需要重新连接 Nano。

## 3. 总体架构

```mermaid
flowchart TD
    Nano["Osmo Nano + Vision Dock"] -->|"文件传输模式 / 卷挂载"| VM["VolumeMonitor"]
    VM -->|"VolumeDescriptor"| AM["AppModel @MainActor"]
    AM -->|"配置快照"| TE["TransferEngine actor"]

    CFG["configuration.json"] --> AM
    AM --> UI["SwiftUI / MenuBarExtra"]
    AM --> PM["PermissionSupport"]

    TE -->|"读取 DCIM / 发现候选文件"| SRC["Nano 素材"]
    TE -->|"直传"| NAS["NAS 目标目录"]
    TE -->|"NAS 离线或总是暂存"| STG["本地待传区"]
    STG -->|"NAS 恢复"| NAS

    TE --> DB["ImportDatabase actor"]
    DB --> LEDGER["ledger.json"]
    DB --> HISTORY["history.json"]

    BM["BonjourMonitor / NWBrowser"] -->|"SMB 服务出现"| AM
    AM -->|"NSWorkspace.open(smb://…)"| MACOS["macOS SMB 挂载"]

    TE -->|"首次确认待传任务"| AM
    AM --> TG["Telegram Bot API"]
    AM --> UN["UserNotifications"]
```

## 4. 模块职责

### 4.1 `NanoIngestCore`

不依赖 SwiftUI，负责可测试的核心逻辑。

| 文件 | 职责 |
|---|---|
| `Models.swift` | 配置、规则、卷描述、任务事件、账本记录、状态枚举 |
| `TransferEngine.swift` | 设备匹配、文件发现、去重、直传、暂存、补传、校验 |
| `ImportDatabase.swift` | 串行维护账本和历史 JSON |
| `MediaDateReader.swift` | 读取 MP4/MOV 内嵌时间、文件名时间和文件系统时间 |
| `TemplateRenderer.swift` | 目录与文件名模板渲染、预览和路径安全 |
| `VolumeDescriptionParser.swift` | 将 Disk Arbitration 的 String、UUID、NSUUID、CFUUID 统一转换为字符串 |

### 4.2 `NanoIngestApp`

负责 macOS 系统集成和界面。

| 文件 | 职责 |
|---|---|
| `NanoIngestApp.swift` | 菜单栏应用入口、设置窗口、应用生命周期 |
| `AppModel.swift` | 主状态机、配置保存、权限门控、任务调度、通知 |
| `VolumeMonitor.swift` | Disk Arbitration 和 NSWorkspace 卷事件 |
| `BonjourMonitor.swift` | Bonjour `_smb._tcp` 浏览及状态回调 |
| `PermissionSupport.swift` | 完全磁盘访问及文件夹读写检查 |
| `TelegramClient.swift` | Telegram Bot API 请求和安全错误处理 |
| `ContentView.swift` | 简单/高级界面、权限中心、规则、历史和设置 |

### 4.3 并发模型

- `AppModel` 标记为 `@MainActor`，所有界面状态在主线程维护。
- `TransferEngine` 是 Swift `actor`，防止多个任务同时修改传输状态。
- `ImportDatabase` 是 Swift `actor`，串行维护账本和历史。
- Disk Arbitration 和 Bonjour 使用各自的串行 `DispatchQueue`。
- 系统回调通过 `Task { @MainActor ... }` 回到界面状态机。

## 5. 应用启动与权限流程

```mermaid
sequenceDiagram
    participant App as NanoIngest
    participant FDA as 完全磁盘访问检查
    participant VM as VolumeMonitor
    participant BM as BonjourMonitor

    App->>FDA: 实际读取受保护目录
    alt 检查通过
        FDA-->>App: granted
        App->>App: 刷新失效书签
        App->>VM: 启动事件监听
        App->>VM: 一次性扫描已挂载卷
        opt 已启用 SMB 自动发现
            App->>BM: 启动 NWBrowser
        end
    else 未通过
        FDA-->>App: actionRequired
        App->>VM: 停止监听
        App->>BM: 停止监听
        App->>App: 暂停自动导入与补传
    end
```

### 5.1 完全磁盘访问的检查方式

应用尝试读取当前用户目录下实际存在的受保护位置：

- `~/Library/Application Support/com.apple.TCC`
- `~/Library/Safari`
- `~/Library/Messages`
- `~/Library/Mail`

只要能够读取其中一个实际存在的受保护目录，即认为完全磁盘访问已经生效。若目录存在但读取被拒绝，则显示需要用户处理。

### 5.2 文件夹授权

Nano 来源、NAS 目标和本地待传区都使用 macOS 安全作用域书签：

1. 用户通过 `NSOpenPanel` 选择目录。
2. 应用保存显示路径及 security-scoped bookmark。
3. 每次访问前解析书签并调用 `startAccessingSecurityScopedResource()`。
4. 访问完成后调用 `stopAccessingSecurityScopedResource()`。
5. 发现书签已失效但仍可解析时，自动重新创建书签。

### 5.3 读写测试

- Nano：检查授权目录可读，并确认至少一个配置的素材相对目录存在。
- NAS：实际创建、写入并删除一个隐藏测试文件。
- 待传区：必要时创建目录，再执行相同的写入和删除测试。

## 6. Nano 挂载检测

### 6.1 Disk Arbitration

`VolumeMonitor` 创建 `DASession` 并注册：

- `DARegisterDiskAppearedCallback`
- `DARegisterDiskDescriptionChangedCallback`
- `DARegisterDiskDisappearedCallback`

描述更新重点监听：

- 卷挂载路径。
- 卷名。
- 卷 UUID。

同时监听 `NSWorkspace.didMountNotification` 和 `didUnmountNotification`，用于补充本地卷及网络卷事件。

### 6.2 500 毫秒事件稳定窗口

磁盘刚出现时，卷名、UUID 或挂载路径可能尚未完整。应用收到出现或描述变化事件后，不立即处理，而是为该路径安排一次 500 毫秒后的结算：

- 新描述事件会替换该路径之前的 token。
- 只有最后一次 token 可以触发处理。
- 这是一次性防抖，不是轮询。

### 6.3 同一次挂载去重

`MountEventDeduplicator` 以标准化挂载路径记录已经发出的挂载事件：

- 同一次挂载只进入业务状态机一次。
- 卷卸载时移除该路径。
- 监听器停止时清空状态。
- 用户主动“立即检查”使用 `force: true`，可以重新检查当前已挂载设备，但账本仍会阻止重复复制。

### 6.4 CFUUID 兼容

Disk Arbitration 的卷 UUID 在运行时可能是 Core Foundation 的 `CFUUID`，并不一定能直接转换成 Swift `UUID`。

`VolumeDescriptionParser` 使用 `CFGetTypeID` 和 `CFUUIDGetTypeID` 识别真实类型，再通过 `CFUUIDCreateString` 生成纯 UUID 字符串，避免将 UUID 错误地保存为：

```text
<CFUUID 0x...> 00000000-...
```

这保证了配置中的纯 UUID 能与实际 Nano 卷匹配。

## 7. 设备规则匹配

一条导入规则可以包含以下来源条件：

- 启用状态。
- 卷名，默认 `Osmo Nano`。
- 卷 UUID。
- 设备厂商包含文本。
- 设备型号包含文本。
- 是否必须是可移除设备。
- 是否必须通过 USB。

核心传输引擎会对所有已填写条件执行组合匹配；填写的条件都必须成立。

卷 UUID 是最稳定的设备标识。卷名可修改且可能重复，因此建议保留配对时自动取得的 UUID。

## 8. 路径授权与素材发现

### 8.1 授权目录必须属于当前 Nano

传输引擎会验证授权目录：

1. 授权路径是当前卷根目录本身或其子目录；或
2. 授权目录和当前卷报告相同的卷 UUID。

否则拒绝读取，避免旧书签或错误目录让某条 Nano 规则读取其他磁盘。

### 8.2 相对目录安全

素材相对目录会：

- 将反斜杠统一为 `/`。
- 拒绝 `..`。
- 标准化 URL。
- 确认最终路径仍在授权根目录之内。

目录模板和文件名模板也执行独立的路径穿越防护。

### 8.3 文件枚举

对每个配置的相对素材目录：

- 递归枚举普通文件。
- 跳过隐藏文件和包内容。
- 仅保留配置扩展名，扩展名比较不区分大小写。
- 对多个相对目录中的重复路径去重。
- 读取文件大小及修改时间。
- 以相对卷根目录的路径排序，保证处理顺序稳定。

默认扩展名：

```text
mp4, mov
```

默认素材相对目录：

```text
DJI_001
```

## 9. 日期与命名

### 9.1 日期来源策略

| 策略 | 取值顺序 |
|---|---|
| 媒体拍摄时间优先 | MP4/MOV `mvhd` → 文件名时间 → 创建时间 → 修改时间 → 当前时间 |
| 文件创建时间优先 | 创建时间 → 修改时间 → MP4/MOV `mvhd` → 当前时间 |
| 文件修改时间 | 修改时间 → 创建时间 → 当前时间 |

MP4/MOV 内嵌时间从 QuickTime `moov/mvhd` atom 读取，兼容 version 0 和 version 1。时间会从 QuickTime 1904 epoch 转换为 Unix epoch，并拒绝明显异常的年份。

文件名日期识别支持紧凑形式和带 `-`、`_`、空格的常见形式，例如：

```text
DJI_20250101120000_0001_D.MP4
2025-01-01_12-00-00.mov
```

### 9.2 默认模板

目录：

```text
{yyyy}/{yyyy-MM-dd}
```

文件名：

```text
{originalName}
```

### 9.3 模板变量

```text
{yyyy} {MM} {dd}
{yyyy-MM-dd} {yyyyMMdd}
{HH} {mm} {ss} {HHmmss}
{originalName} {stem} {extension}
```

用户可以指定 IANA 时区，例如 `Etc/UTC`。模板预览会使用当前时间和示例文件名实时生成目标相对路径。

### 9.4 路径字符清理

目录组件和文件名中的 `/`、`\`、`:`、空字符会被替换或删除。若文件名模板没有生成扩展名，应用自动保留源文件扩展名。

## 10. 去重账本

每个候选任务使用以下字段生成 SHA-256 `quickKey`：

```text
规则 UUID
设备卷 UUID；若没有 UUID 则使用卷名
源文件相对卷根路径
源文件大小
源文件修改时间（秒）
目标目录显示路径
渲染后的目标相对路径
```

字段之间使用不可见分隔符连接后计算 SHA-256。

若已有相同 `quickKey` 且状态为以下任意一种，则不再处理：

- `imported`
- `staged`
- `skipped`

状态为失败的任务可以在下次事件中重试。

清空界面历史不会清空导入账本，因此不会造成视频重新复制。

## 11. Telegram 开始通知的触发设计

开始通知不在“发现 Nano”时发送，而是在传输引擎完成以下判断后发送：

1. 设备已匹配规则。
2. 授权目录和素材目录有效。
3. 找到符合类型的候选文件。
4. 完成日期和目标模板渲染。
5. 计算 `quickKey`。
6. 确认账本中没有已导入、已暂存或已跳过的同一任务。
7. 即将尝试直传或写入待传区。

`TransferStartNotifier` 和 `OneShotStartGate` 保证一次 Nano 处理过程最多产生一次开始事件，即使存在多个文件或多条规则。

因此：

- 仅连接 Nano但没有视频：不发送。
- 重复连接且所有视频已处理：不发送。
- 用户点击手动检查但没有新任务：不发送。
- 存在一个或多个新任务：只发送一次。
- 若 NAS 目标配置缺失、书签失效或访问被拒绝，以至于任务在候选文件评估前就失败，则直接发送失败摘要，不发送“开始传输”。

开始通知内容：

```text
📥 NanoIngest 开始传输
设备：<卷名>
规则：<实际规则名>
文件：<首个待传文件>
大小：<文件大小>
状态：已确认新素材，开始执行传输任务
时间：<本地日期时间>
```

## 12. 传输模式

### 12.1 NAS 在线时直传，否则暂存

默认模式。

- NAS 目标存在且可写时直接传输。
- NAS 目录不存在时写入本地待传区。
- 直传发生错误时，会尝试转入待传区。

### 12.2 总是先暂存

不论 NAS 是否在线，先复制到本地待传区，再由补传流程写入 NAS。适合希望快速释放 Nano 或网络速度较慢的情况。

### 12.3 只直传

- 只允许直接写入 NAS。
- NAS 不存在或传输失败时记录失败。
- 不使用本地待传区。

## 13. 事务式复制

### 13.1 复制流程

1. 创建目标父目录。
2. 根据冲突策略确定最终文件名。
3. 创建隐藏临时文件：

   ```text
   .<文件名>.nanoingest-<UUID>.partial
   ```

4. 使用 4 MiB 数据块复制。
5. 复制过程中累计源数据 SHA-256 并报告进度。
6. 调用文件同步。
7. 按配置执行大小或 SHA-256 校验。
8. 使用移动或替换操作将临时文件变为正式文件。
9. 写入账本和历史。

任何步骤失败都会尝试删除 `.partial` 文件。

### 13.2 完整性校验

| 模式 | 行为 |
|---|---|
| 不额外校验 | 完成写入后直接提交；复制过程仍计算源 SHA-256 供账本使用 |
| 检查文件大小 | 比较源和临时目标的大小 |
| SHA-256 完整校验 | 重新读取临时目标并与源数据摘要比较 |

默认使用 SHA-256。

### 13.3 同名文件策略

| 策略 | 行为 |
|---|---|
| 跳过 | 目标文件存在即跳过 |
| 替换 | 内容相同则跳过；内容不同则校验后替换 |
| 自动编号 | 内容相同则跳过；内容不同则使用 `_2` 至 `_9999`，必要时使用 UUID |

默认使用自动编号。

## 14. NAS 离线待传

### 14.1 待传布局

```text
<待传根目录>/<规则 UUID>/<目标相对目录>/<文件名>
```

账本同时记录：

- 原始源文件信息。
- 最终 NAS 相对路径。
- 本地暂存相对路径。
- 校验值。
- `staged` 状态。

### 14.2 容量限制

待传容量以十进制 GB 计算：

```text
GB × 1,000,000,000
```

默认上限为 100 GB；设置为 `0` 表示不限。

### 14.3 自动补传触发

补传由事件触发：

- 网络卷挂载。
- 匹配的 Bonjour SMB 服务出现。
- Nano 处理结束后。
- 应用启动时的一次性已挂载卷扫描发现网络卷。

补传成功或按冲突规则跳过后：

- 更新账本状态。
- 删除本地暂存副本。
- 递归清理待传区中的空目录，但不会越过待传根目录。

若账本存在但暂存文件丢失，会生成明确的失败记录。

## 15. SMB 与 Bonjour

### 15.1 SMB 连接

用户可填写：

```text
smb://nas.example/Media
```

若省略 `smb://`，应用会自动补全。连接通过：

```swift
NSWorkspace.shared.open(url)
```

完成，认证和凭据由 macOS/Finder 管理，NanoIngest 不保存 SMB 密码。

自动连接请求具有 30 秒节流，避免同一事件链重复唤起 Finder。

### 15.2 Bonjour

启用 SMB 自动连接后：

- 创建 `NWBrowser`。
- 浏览 `_smb._tcp`。
- 使用 TCP 参数并启用 peer-to-peer。
- 对服务名称执行不区分大小写的精确匹配。
- 目标服务首次出现时请求连接 SMB，并处理待传任务。

### 15.3 Bonjour 状态机

界面状态对应：

| NWBrowser 状态 | 界面 |
|---|---|
| setup / idle | 等待启动 |
| ready | 本地网络权限可用，正在监听 |
| waiting | 显示系统错误并提示检查本地网络权限 |
| failed | 显示无法启动及具体错误 |

`OneShotStartGate` 记录浏览器是否已经启动。后续配置保存、权限刷新或 Bonjour 名称修改只更新服务名，不会把已经处于 `ready` 的界面重新覆盖成“正在启动”。

## 16. Telegram Bot

### 16.1 配置与保存

- 支持 Bot Token。
- 支持数字 Chat ID 或 `@频道用户名`。
- Token 直接保存在 `configuration.json`。
- Token 不使用 macOS 钥匙串。
- 导出设置时 Token 会包含在导出的 JSON 中。
- 界面使用 `SecureField` 显示 Token，并提供“移除 Token”按钮。

### 16.2 API 实现

请求：

```text
POST https://api.telegram.org/bot<TOKEN>/sendMessage
Content-Type: application/json
```

JSON 字段：

```json
{
  "chat_id": "<Chat ID>",
  "text": "<消息>"
}
```

实现细节：

- Token 先通过格式正则检查。
- HTTP 超时为 20 秒。
- 文本截断到 4,000 字符。
- 检查 HTTP 2xx 和 Telegram 返回的 `ok`。
- 网络错误不会向界面回显包含 Token 的请求 URL。

### 16.3 通知类型

- 确认有新素材并开始传输。
- 导入成功。
- 进入本地待传区。
- 传输失败。

高级界面可以分别开关四种通知。

完成摘要包含：

```text
规则
已导入数量
待传数量
跳过数量
失败数量
首个错误信息
```

若同一批事件包含失败，失败通知优先；否则有导入或跳过时归类为成功；只有暂存时归类为待传。

## 17. macOS 通知

- 新安装默认不主动请求通知权限。
- 用户开启通知时才调用 `UNUserNotificationCenter.requestAuthorization`。
- 支持跳转到系统通知设置。
- 任务完成时发送摘要。
- 有失败时发送注意通知。
- 通知权限状态分为已允许、拒绝、未请求和未知。

## 18. 自动弹出与源文件删除

### 18.1 自动弹出

启用后，只有该规则本次产生了事件且没有失败，才调用 Disk Arbitration：

1. `DADiskUnmount`
2. `DADiskEject`

若系统拒绝卸载或弹出，错误会显示在界面中。

### 18.2 删除源文件

默认关闭。启用后仅在以下条件同时满足时删除：

- 本次是直接写入最终 NAS 目标。
- 不是因同名文件而跳过。
- 复制和校验已经成功。
- 账本已经写入。

若删除失败，目标文件仍保留，历史信息会记录“传输成功但源文件无法删除”。

## 19. 简单界面与高级界面

### 19.1 简单模式

侧边栏只显示：

- 状态。
- 权限检查。
- 快速设置。
- 历史记录。

快速设置包含最低限度配置：

- Nano `DCIM` 授权目录。
- 单个素材相对目录。
- 视频扩展名。
- NAS 目标目录。
- 简化的日期目录布局。
- 自动弹出。
- 本地待传目录。
- SMB 自动连接及 URL。
- macOS 通知。
- Telegram Bot。
- 登录时启动。

若存在多条规则，简单模式只编辑第一条；其他规则仍会运行。

简单日期布局：

| 选项 | 模板 |
|---|---|
| 年 / 日期 | `{yyyy}/{yyyy-MM-dd}` |
| 仅日期 | `{yyyy-MM-dd}` |
| 不创建日期目录 | 空字符串 |

### 19.2 高级模式

提供：

- 多规则添加、复制和删除。
- 卷名、UUID、厂商、型号、可移除和 USB 条件。
- 多个素材相对目录。
- 自定义扩展名。
- 完整目录和文件名模板。
- 时区和日期来源策略。
- 三种传输模式。
- 三种校验模式。
- 三种冲突策略。
- 自动弹出。
- 校验后删除源文件。
- 待传容量上限。
- Bonjour 服务名称。
- 四类 Telegram 通知独立开关。
- 配置导入、导出和应用数据目录。
- 连接说明。

## 20. 状态与历史界面

状态页显示：

- 完全磁盘访问状态。
- 当前工作状态。
- 传输进度。
- 已导入、待传和失败统计。
- 当前挂载卷及卷 UUID。
- 手动检查按钮。

历史支持按以下状态筛选：

- 已导入。
- 待传。
- 已跳过。
- 失败。

持久历史最多保留 2,000 条；界面加载和显示最近 500 条。

## 21. 配置和持久化数据

默认目录：

```text
~/Library/Application Support/NanoIngest
```

文件：

```text
configuration.json
ledger.json
history.json
```

### 21.1 配置保存

- 配置修改后延迟 350 毫秒原子写入，合并连续输入。
- 影响权限的设置修改后延迟 600 毫秒重新检查。
- 支持导出和导入 JSON。
- 配置 schema 当前为版本 3。
- 旧配置缺少新字段时提供兼容默认值。

### 21.2 默认配置

| 项目 | 默认值 |
|---|---|
| 界面模式 | 简单 |
| 规则名称 | Osmo Nano |
| 卷名 | Osmo Nano |
| 素材目录 | DJI_001 |
| 扩展名 | mp4、mov |
| 目录模板 | `{yyyy}/{yyyy-MM-dd}` |
| 文件名模板 | `{originalName}` |
| 日期策略 | 媒体时间优先 |
| 传输模式 | NAS 在线直传，否则暂存 |
| 校验 | SHA-256 |
| 同名策略 | 自动编号 |
| 自动弹出 | 关闭 |
| 删除源文件 | 关闭 |
| 待传目录 | `~/Movies/NanoIngestQueue` |
| 待传上限 | 100 GB |
| SMB 自动连接 | 关闭 |
| Bonjour 名称 | 留空，按实际服务设置 |
| macOS 通知 | 新安装关闭 |
| Telegram | 关闭 |
| 登录时启动 | 关闭 |

## 22. 菜单栏和后台运行

- 应用使用 `MenuBarExtra`，默认不显示 Dock 图标。
- 工作时菜单栏图标切换为循环箭头。
- 菜单显示当前状态、详情和传输进度。
- 可打开设置、打开完全磁盘访问设置、手动检查和退出。
- 关闭设置窗口不会退出应用。
- 登录时启动使用 `SMAppService.mainApp`。

## 23. 错误处理

核心错误分为：

- 缺少配置。
- 模板无效。
- 目标不可用。
- 待传区容量超限。
- 完整性校验失败。
- 来源无效。

每个文件独立生成事件。单个文件失败不会阻止同一批次的其他文件继续处理。

典型错误信息包括：

- 授权书签失效。
- 授权目录不属于当前 Nano。
- 已挂载但读取被拒绝。
- 找不到配置的素材目录。
- NAS 目标权限错误。
- 待传记录存在但文件丢失。
- SHA-256 不一致。
- 自动弹出失败。
- Telegram Token、Chat ID、网络或 API 错误。

## 24. 安全与隐私

- 不收集遥测数据。
- 不上传视频到应用自己的服务。
- 视频只在 Nano、本地待传区和用户选择的 NAS 之间移动。
- SMB 密码由 macOS 管理。
- Telegram Token 保存在本地配置中，并可能随导出文件离开设备；用户需要自行保护配置文件。
- Telegram 请求路径包含 Token，但网络错误会被转换为通用错误，避免把完整 URL显示到界面。
- 路径输入、模板和相对目录均防止 `..` 路径穿越。
- 所有删除源文件能力默认关闭。

## 25. 系统框架与实现技术

| 技术 | 用途 |
|---|---|
| Swift 5 | 主语言 |
| SwiftUI | 设置、状态和历史界面 |
| AppKit | 文件选择器、窗口、Finder/SMB 打开 |
| DiskArbitration | 磁盘事件、卸载和弹出 |
| Network.framework | Bonjour SMB 服务发现 |
| ServiceManagement | 登录时启动 |
| UserNotifications | macOS 本地通知 |
| CryptoKit | SHA-256 |
| URLSession | Telegram Bot API |
| Swift Concurrency | actor、Task 和主线程隔离 |

Nano 连接后以存储卷形式提供文件，因此 macOS 端的自动导入使用 Apple 官方磁盘和文件系统接口，而不是 DJI Mobile SDK。应用不能在 Nano 尚未暴露存储卷时访问内部文件，也不能绕过设备屏幕上的“文件传输”确认。

## 26. 测试覆盖

内置自测试当前包含 12 项：

1. 模板时区与文件名。
2. 模板路径穿越防护。
3. MP4 内嵌时间读取。
4. v1 配置无损迁移。
5. v2 Telegram 配置迁移。
6. 新安装不抢先请求通知。
7. Disk Arbitration `CFUUID` 正确解析。
8. 挂载事件等待完整描述、同次挂载去重、重启后恢复。
9. Bonjour 重复启动不重新进入“启动中”。
10. 授权 `DCIM` 后事务直传、多个文件只产生一次开始事件、重复连接不产生开始事件。
11. 来源目录异常产生明确失败且不产生开始事件。
12. NAS 离线暂存和恢复补传。

当前验证结果：

```text
12 passed, 0 failed
```

## 27. 构建、签名与发布

项目使用 Swift Package Manager，包含：

- `NanoIngestCore` library。
- `NanoIngest` executable。
- `NanoIngestSelfTest` executable。

构建：

```sh
./scripts/build-app.sh
```

测试：

```sh
xcrun swift run --disable-sandbox NanoIngestSelfTest
```

构建脚本执行：

1. Release 编译。
2. 组装 `.app`。
3. 生成多尺寸图标及 `.icns`。
4. 清理扩展属性。
5. 代码签名。
6. `plutil` 检查。
7. 严格验签。
8. 使用 `ditto --norsrc` 创建 ZIP。
9. 打包后再次清理并验签。

默认使用 ad-hoc 临时签名。若提供 Developer ID：

```sh
NANOINGEST_SIGNING_IDENTITY="Developer ID Application: ..." \
./scripts/build-app.sh
```

则启用 hardened runtime 和 timestamp。

当前构建机器没有有效的 Developer ID 身份，因此正式 ZIP 内是可验证的临时签名。应用内容改变后 CDHash 会改变，替换版本时 macOS 可能要求重新添加完全磁盘访问。要让隐私权限跨版本更稳定，需要长期使用同一个 Developer ID 或持久的本地签名身份。

## 28. 已知边界与取舍

1. 用户仍需在 Nano 上选择一次“文件传输：内置存储”；应用不能绕过设备固件确认。
2. 完全磁盘访问必须由用户在系统设置中授予。
3. 应用不会周期扫描；若系统事件被外部条件阻断，可使用一次性“立即检查”。
4. SMB 挂载由 macOS 完成，应用只发起打开 URL 的请求。
5. Bonjour 使用配置服务名的精确、不区分大小写匹配。
6. 简单模式只编辑第一条规则。
7. Telegram Token 是配置数据的一部分，不受钥匙串保护。
8. 临时签名版本替换后可能需要重新授予隐私权限。
9. 历史可以清空，但当前界面不提供清空导入账本的按钮，这是为了防止误触导致重复传输。
10. 自动弹出依赖系统允许卸载；仍被其他进程占用时可能失败。

## 29. 一次完整任务的最终流程

```mermaid
flowchart TD
    A["用户在 Nano 选择文件传输"] --> B["macOS 挂载 /Volumes/OsmoNano"]
    B --> C["Disk Arbitration / NSWorkspace 事件"]
    C --> D["500ms 等待卷描述稳定"]
    D --> E["解析卷名、CFUUID、协议和可移除属性"]
    E --> F{"是否匹配启用规则？"}
    F -- 否 --> G["显示未匹配卷名和 UUID"]
    F -- 是 --> H["解析 DCIM 安全作用域书签"]
    H --> I["验证授权目录属于当前卷"]
    I --> J["枚举 DJI_001 中的视频"]
    J --> JA{"NAS 目标配置能否解析？"}
    JA -- "缺少配置、书签或权限错误" --> S["记录失败"]
    JA -- "可访问或当前未挂载" --> K["读取拍摄日期并渲染目标路径"]
    K --> L{"账本已有完成记录？"}
    L -- 是 --> M["跳过，不发送开始通知"]
    L -- 否 --> N["仅首次触发传输开始事件和 Telegram"]
    N --> O{"NAS 可用且规则允许直传？"}
    O -- 是 --> P["写入 .partial / 校验 / 原子提交"]
    O -- 否 --> Q{"规则允许暂存？"}
    Q -- 是 --> R["写入本地待传区并记录 staged"]
    Q -- 否 --> S["记录失败"]
    P --> T["更新账本和历史"]
    R --> T
    S --> T
    T --> U["发送完成、待传或失败摘要"]
    U --> V{"启用自动弹出且无失败？"}
    V -- 是 --> W["卸载并弹出 Nano"]
    V -- 否 --> X["保持设备挂载"]
```

## 30. 当前发布物

当前唯一维护版本：

```text
NanoIngest 1.3.1
Build 8
io.github.start-all.NanoIngest
macOS 14+
```

发布 ZIP SHA-256：

```text
b373f69df0d61838ff79da0a04171ac0f0f1d9452c6e77d3138b6ccf247a8a50
```

该版本已完成发布包解压、严格代码签名校验及 12 项内置回归测试。
