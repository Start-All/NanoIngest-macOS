# NanoIngest

NanoIngest 是一个原生 macOS 菜单栏应用：当 Osmo Nano 的存储卷挂载后，自动把视频按拍摄日期传到用户选择的 NAS 文件夹。应用完全由系统事件触发，没有定时扫描或循环轮询。

## 主要能力

- Disk Arbitration 监听 USB/磁盘挂载事件。
- NSWorkspace 监听本地与网络卷挂载事件。
- Bonjour `_smb._tcp` 监听配置的 NAS 服务出现。
- 支持多个可启用、复制和删除的导入规则。
- 来源卷名、UUID、厂商、型号、相对目录和扩展名全部可修改。
- 目标文件夹、待传文件夹、SMB 地址和 Bonjour 名称全部可修改。
- 日期目录、文件名、时区和时间来源全部可修改。
- 临时文件写入、大小或 SHA-256 校验、原子改名。
- NAS 离线时可先写入容量受控的本地待传区。
- 持久化导入账本避免设备重复连接时重复复制。
- 默认不删除源素材；自动弹出和校验后删除均需用户主动启用。

## 系统要求

- macOS 14 或更高版本。
- Osmo Nano 通过 Multifunctional Vision Dock 连接。
- 使用 SMB NAS 时，建议先在 Finder 中连接一次并让 macOS 钥匙串保存认证。

## 安装

1. 把 `NanoIngest.app` 移到 `/Applications`。
2. 启动应用；它只显示在菜单栏。
3. 点击菜单栏图标，选择“打开 NanoIngest”。
4. 在“导入规则”中：
   - 连接 Nano 并选择设备卷根目录完成配对；
   - 选择 NAS 上的目标文件夹；
   - 检查日期目录和文件名预览。
5. 在“存储与 NAS”中选择本地待传目录，并按需设置 SMB 地址。
6. 在“应用设置”中按需启用登录时启动。

首次连接时，macOS 可能要求允许配件、可移除卷、本地网络和网络卷访问。Nano 屏幕上仍需选择“文件传输：内置存储”，存储卷出现后的流程由应用自动完成。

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
dist/NanoIngest-1.0.0.zip
```

运行内置集成测试：

```sh
xcrun swift run --disable-sandbox NanoIngestSelfTest
```

## 数据与安全

应用数据保存在：

```text
~/Library/Application Support/NanoIngest
```

其中包含配置、导入账本和显示历史。文件夹权限通过 macOS 安全作用域书签保存。SMB 密码不写入 NanoIngest 配置，由 macOS 处理。

源文件删除默认关闭。即使启用，也只有文件已经写入最终目标并通过配置的校验后才会尝试删除；写入本地待传区不算最终导入。
