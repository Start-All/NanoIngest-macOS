# NanoIngest

NanoIngest 是一个原生 macOS 菜单栏应用：当 Osmo Nano 的存储卷挂载后，自动把视频按拍摄日期传到用户选择的 NAS 文件夹。应用完全由系统事件触发，没有定时扫描或循环轮询。

## 主要能力

- Disk Arbitration 监听 USB/磁盘挂载事件。
- NSWorkspace 监听本地与网络卷挂载事件。
- 挂载通知采用一次性事件防抖，等待卷名和 UUID 稳定后再匹配规则；不使用轮询。
- Bonjour `_smb._tcp` 监听配置的 NAS 服务出现。
- 支持多个可启用、复制和删除的导入规则。
- 可在简单界面和高级界面之间即时切换。
- 完全磁盘访问是强制运行条件；未通过检查时自动导入保持暂停。
- 独立权限中心显示 Nano、NAS、待传区、本地网络和通知状态。
- 简单界面只显示设备、目标、暂存、日期目录、视频类型和通知等核心设置。
- 来源卷名、UUID、厂商、型号、相对目录和扩展名全部可修改。
- 目标文件夹、待传文件夹、SMB 地址和 Bonjour 名称全部可修改。
- 日期目录、文件名、时区和时间来源全部可修改。
- 临时文件写入、大小或 SHA-256 校验、原子改名。
- NAS 离线时可先写入容量受控的本地待传区。
- 持久化导入账本避免设备重复连接时重复复制。
- 默认不删除源素材；自动弹出和校验后删除均需用户主动启用。
- 可通过 Telegram Bot 发送开始传输、导入成功、进入待传区或失败通知。
- Bot Token 随应用配置自动保存，所有通知类型均可在高级界面中独立开关。

## 系统要求

- macOS 14 或更高版本。
- Osmo Nano 通过 Multifunctional Vision Dock 连接。
- 使用 SMB NAS 时，建议先在 Finder 中连接一次并让 macOS 钥匙串保存认证。

## 安装

1. 把 `NanoIngest.app` 移到 `/Applications`。
2. 启动应用；它只显示在菜单栏。
3. 点击菜单栏图标，选择“打开 NanoIngest”。
4. 按权限向导打开“系统设置 → 隐私与安全性 → 完全磁盘访问权限”，添加并启用 NanoIngest。
5. 返回 NanoIngest 并点击“重新检查”；通过前应用不会监听或处理设备。
6. 在“导入规则”中：
   - 连接 Nano 并选择设备上的 `DCIM` 文件夹完成授权与配对；
   - 选择 NAS 上的目标文件夹；
   - 检查日期目录和文件名预览。
7. 在“存储与 NAS”中选择本地待传目录，并按需设置 SMB 地址。
8. 在“应用设置”中按需启用通知和登录时启动。

界面左上方可以在“简单”和“高级”之间切换。简单模式适合日常设置；高级模式提供多设备规则、精确卷匹配、命名模板、校验和冲突策略等全部选项。

## 权限与检查

- 完全磁盘访问：强制要求。应用以读取受保护目录的实际结果进行检查；未通过时 Disk Arbitration、Bonjour、卷扫描和补传都不会启动。
- Nano 来源：通过系统文件夹选择器授权设备上的 `DCIM` 文件夹；卷根目录只由应用内部用于识别设备和弹出，连接后可执行读取测试。
- NAS 目标：选择后自动执行创建、写入和删除临时测试文件。
- 本地待传区：选择后自动执行相同的写入测试。
- 本地网络：只有启用 SMB 自动发现时才启动 Bonjour，并由 macOS 在合适时机请求权限。
- macOS 通知：新安装默认关闭；用户打开通知开关时才请求权限。
- 书签失效：应用会在权限检查时自动刷新仍可解析的安全作用域书签。

macOS 不提供让应用自行授予完全磁盘访问的 API，因此最终开关必须由用户在系统设置中手动打开。返回应用时会由应用激活事件自动复查，不使用轮询。

## Telegram Bot 通知

1. 在 Telegram 中联系 `@BotFather`，使用 `/newbot` 创建机器人并取得 Bot Token。
2. 先从目标私人聊天向机器人发送 `/start`，或把机器人加入目标群组/频道并授予发送权限。
3. 在 NanoIngest 的“快速设置 → 通知”或“高级模式 → 应用设置 → Telegram Bot”中启用 Telegram。
4. 填写 Bot Token 和 Chat ID；频道也可以使用 `@channelusername`。
5. 点击“发送测试消息”验证。

Bot Token 会写入 NanoIngest 的应用配置，并包含在设置导出文件中，请妥善保管。应用不再读取或写入 macOS 钥匙串；从 1.1.0 升级后需要重新填写一次 Token。Telegram 机器人无法主动联系从未与其互动过的用户。

只有在匹配的 Nano 中确认存在账本尚未处理的新素材、并即将开始直传或写入待传区时，应用才会发送开始通知。通知包括设备卷名、实际执行的导入规则、首个待传文件、大小和时间。仅连接设备或重复连接且没有新素材时不会发送开始通知；处理结束后仍会按结果发送成功、待传或失败摘要。

首次连接时，macOS 可能要求允许配件、可移除卷、本地网络和网络卷访问。Nano 屏幕上仍需选择“文件传输：内置存储”，存储卷出现后的流程由应用自动完成。

如果 Nano 已经挂载后才完成设备配对，应用会立即重新检查当前挂载卷，无需拔插设备。未匹配到规则时，状态页会显示检测到的卷名和 UUID。

## 路径模板

默认目录模板：

```text
{yyyy}/{yyyy-MM-dd}
```

默认文件名模板：

```text
{originalName}
```

可用变量：

```text
{yyyy} {MM} {dd} {yyyy-MM-dd} {yyyyMMdd}
{HH} {mm} {ss} {HHmmss}
{originalName} {stem} {extension}
```

## 从源码构建

```sh
./scripts/build-app.sh
```

输出位于：

```text
dist/NanoIngest.app
dist/NanoIngest-1.3.1.zip
```

运行内置集成测试：

```sh
xcrun swift run --disable-sandbox NanoIngestSelfTest
```

默认构建使用临时签名。若本机安装了 Developer ID Application 证书，可使用稳定签名：

```sh
NANOINGEST_SIGNING_IDENTITY="Developer ID Application: Your Name (TEAMID)" \
./scripts/build-app.sh
```

正式长期使用建议采用 Developer ID 签名并公证，否则重新构建的临时签名版本可能需要重新授予隐私权限。

## 数据与安全

应用数据保存在：

```text
~/Library/Application Support/NanoIngest
```

其中包含配置、导入账本和显示历史。文件夹权限通过 macOS 安全作用域书签保存。SMB 密码不写入 NanoIngest 配置，由 macOS 处理。

源文件删除默认关闭。即使启用，也只有文件已经写入最终目标并通过配置的校验后才会尝试删除；写入本地待传区不算最终导入。
