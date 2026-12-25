# Contributing to NanoIngest

[Contributor guide](docs/contributing.en.md) · [Report a bug or request a feature](https://github.com/Start-All/NanoIngest-macOS/issues/new/choose) · [Security policy](SECURITY.md) · [简体中文](#简体中文)

We welcome reports and pull requests in English or Simplified Chinese.

[0.1.2](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2) is the latest stable release. For that version, [build from the 0.1.2 tag](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/docs/contributing.en.md#build-and-check-locally). The code and checks below cover the experimental 0.2 series on `main`. Use [separate test data](docs/guide.en.md#install-or-upgrade) for each series.

**Reporting a problem?** Include the app version and build, macOS version, camera connection and destination type. Explain what you expected and what appeared in the Import Ledger. Reproduce the problem with a disposable clip and empty folders. Keep original media, settings exports, ledgers, real paths and credentials private. [Report vulnerabilities privately](https://github.com/Start-All/NanoIngest-macOS/security/advisories/new).

**Preparing a pull request?** Branch from `main`, add a test for the behavior you changed and [run the local checks](docs/contributing.en.md#build-and-check-locally). Run `python3 scripts/check-privacy.py` after staging your changes. Tell reviewers which [hardware checks](docs/contributing.en.md#hardware-checks) you ran and which you couldn’t run.

[Find the relevant code](docs/contributing.en.md#find-the-relevant-code) · [Import and recovery](docs/architecture.md) · [Release checks](docs/contributing.en.md#release-checks)

<a name="简体中文"></a>

## 开发与反馈指南

[报告问题](https://github.com/Start-All/NanoIngest-macOS/issues/new/choose) · [英文贡献指南](docs/contributing.en.md) · [私密安全报告](SECURITY.md#如何报告安全问题) · [开发历程](CHANGELOG.md#简体中文) · [导入与恢复](docs/architecture.md#简体中文)

欢迎用中文或英文反馈。维护者 [@Start-All](https://github.com/Start-All) 负责本仓库的版本发布。请注明应用版本和构建号，尤其是 1.3.0 和 1.3.1 有多个不同快照。

[0.1.2](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2) 是最新正式版。如需构建正式版，请检出 `0.1.2` 标签并参照[该版本的构建步骤](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/CONTRIBUTING.md#本地验证)。下文的代码入口和测试步骤适用于 `main` 上的 0.2 系列实验版。

## 怎样提供可复现的问题

先用一段可丢弃的视频和空目录复现，保持自动删除关闭。报告中写明 macOS 版本、芯片、相机连接方式、NAS 是否已挂载、传输模式、校验选项和账本状态。若担心素材丢失，请先保留原始文件、待传副本和本地账本，暂停重置与覆盖操作。

请用示例名称替换真实路径、设备 UUID、NAS 地址和用户信息。不要附带导出的 JSON、应用数据目录、原始照片或视频、Telegram Token、Chat ID 或安全作用域书签。

## 修改前先定位问题

| 现象 | 代码入口 | 验证重点 |
| --- | --- | --- |
| 挂载后没有启动，或同一设备重复处理 | [ImportCoordinator](Sources/NanoIngestApp/ImportCoordinator.swift) · [VolumeMonitor](Sources/NanoIngestApp/VolumeMonitor.swift) · [VolumeDescriptionParser](Sources/NanoIngestCore/VolumeDescriptionParser.swift) | 挂载描述延迟到达、UUID 解析、卸载后重新连接 |
| 网络卷重复打开或状态停在启动中 | [BonjourMonitor](Sources/NanoIngestApp/BonjourMonitor.swift) · [NetworkActions](Sources/NanoIngestApp/NetworkActions.swift) | 共享已挂载、重复权限检查、服务重新出现 |
| 日期目录不对或文件名冲突 | [MediaDateReader](Sources/NanoIngestCore/MediaDateReader.swift) · [TemplateRenderer](Sources/NanoIngestCore/TemplateRenderer.swift) | 媒体时间、跨日时区、文件名与不安全路径 |
| 重传、去重或待传区数据不一致 | [TransferEngine](Sources/NanoIngestCore/TransferEngine.swift) · [ImportDatabase](Sources/NanoIngestCore/ImportDatabase.swift) | 重复挂载、同名文件、离线后重新挂载、原路径覆盖 |
| 通知乱序或内容缺失 | [TelegramComposer](Sources/NanoIngestApp/TelegramComposer.swift) · [TelegramOutbox](Sources/NanoIngestApp/TelegramOutbox.swift) | 设备挂载和任务开始分开验证，网络延迟不应阻塞弹出 |
| 界面切换或数字不一致 | [ImportMonitor](Sources/NanoIngestApp/Monitor/ImportMonitor.swift) · [TransferStatistics](Sources/NanoIngestApp/TransferStatistics.swift) · [LedgerProjection](Sources/NanoIngestApp/LedgerProjection.swift) | 空扫描、写入与回读切换、失败回退、筛选中的批量操作 |

请从 `main` 建立分支。实验版升级测试覆盖 0.2.0（Build 17）到 0.2.1（Build 24）。跨系列不支持自动迁移。测试 0.1.2 前请备份设置、账本和待传文件，并[隔离两套数据](docs/guide.md#安装与升级)。`archive/2026-07-25` 用于查阅历史。

在[核心测试](Tests/NanoIngestCoreTests)或[应用测试](Tests/NanoIngestAppTests)加入使用临时目录的最小复现，并保留原有 [NanoIngestSelfTest](Sources/NanoIngestSelfTest/main.swift) 用例。提交时说明原有行为、改动后的结果和没有验证的硬件场景。

## 本地验证

在 macOS 上使用完整 Xcode 26 或更高版本。若 Xcode 在其他位置，请相应调整路径。

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcrun swift --version
python3 scripts/check-privacy.py
xcrun swift scripts/check-demo.swift
xcrun swift test
xcrun swift run NanoIngestSelfTest
catalog="$(mktemp -d)"
xcrun swift build --product NanoIngest \
  -Xswiftc -emit-localized-strings \
  -Xswiftc -emit-localized-strings-path -Xswiftc "$catalog"
xcrun swift scripts/check-localizations.swift "$catalog"
zsh scripts/build-app.sh
python3 scripts/check-package.py dist/NanoIngest-0.2.1.dmg
```

Build 24 包含 171 项 XCTest 单元测试和 14 项自测。测试失败时进程会返回非零退出码。请使用带 `venv` 和 pip 的 Python 3.9 或更高版本。打包脚本在临时环境中安装[固定版本的工具](Tools/Installer/requirements.txt)，首次构建需要访问 PyPI 或使用本地缓存。

脚本读取 [Info.plist](Packaging/Info.plist) 中的版本，生成图标，打包双语资源和许可证，移除本地构建路径并签名。随后以只读方式挂载 DMG，检查访达布局和「应用程序」快捷方式，重新验签并逐一比对应用文件。全部通过后才替换上次构建的磁盘映像。默认采用临时签名。已安装 Developer ID Application 证书时，可通过 `NANOINGEST_SIGNING_IDENTITY` 指定签名身份。公证状态需要单独核实。

[GitHub Actions](.github/workflows/ci.yml) 会检查 `main` 和 `preview/**` 的推送，以及面向 `main` 的拉取请求。新增界面文字请用 `String(localized:)`，同步更新 [英文](Packaging/en.lproj) 和 [简体中文](Packaging/zh-Hans.lproj) 资源。保留格式参数。查看[模拟演示生成方法](docs/demo.md#简体中文)可以检查文字排版。编译器导出的 `.stringsdata` 可能带有本地源码路径，请勿上传。

### 推送前检查隐私

暂存准备提交的文件后，在仓库根目录运行 `python3 scripts/check-privacy.py`。如需检查仓库外的发布草稿，将环境变量 `NOTES` 设为文件路径，再加上参数 `--notes "$NOTES"`。可以重复使用该参数，逐份检查草稿或日志。脚本只在本地读取 Git 暂存区和指定的文件，未暂存的内容不在检查范围内。

检查项包括非示例 SMB 主机、内网地址、本机路径、设备标识、凭据和过时的项目链接。发现可疑文本时，脚本只输出 Git 对象短编号、行号和风险类型。将 `BLOB` 设为提示的编号，运行 `git ls-files --stage | grep "$BLOB"` 可在本机定位文件。请勿公开这条命令的输出。脚本还会核对 `docs/media` 中演示图片的文件格式、元数据和结尾，拒绝非预期的二进制文件。仍需人工查看画面，并使用 `scripts/check-package.py` 单独检查 DMG。CI 在上传后复查，请在推送前先运行本地检查。

### 实机复核清单

以下项目需要对应设备或服务。请在变更说明里分别标注通过、失败或未测试。

- [ ] **概览切换**。空扫描保留概览，写入后显示进度，回读时显示校验，结束后自动恢复。停在账本时不能跳回概览。
- [ ] **在线导入**。用独立目录导入一个已知文件。对来源与 NAS 副本分别运行 `shasum -a 256`，核对内容、日期路径和账本。
- [ ] **重复挂载**。安全弹出后再次接入同一设备，确认不会又生成一份副本。
- [ ] **离线补传**。默认模式下让测试共享离线，再接入含新素材的设备。确认账本显示待传，恢复挂载后检查 NAS 文件和暂存清理。
- [ ] **重传与冲突**。仅对测试副本请求重传，检查目标相对路径、覆盖结果和重传标记。
- [ ] **弹出与通知**。测试无新媒体时的 10 秒倒计时及取消条件。仅在配置了专用测试聊天时检查 Telegram 通知次序。

## 发布检查

1. 核对版本、构建号和目标提交。在 [开发历程](CHANGELOG.md#简体中文) 记录用户能观察到的改变、已知限制以及有无配置迁移。
2. 运行自测和受影响的实机场景。归档前检查源码、文档和附件中是否含有私人配置、凭据或设备信息。
3. 对最终要上传的 DMG 运行 `shasum -a 256`。在发布说明中注明适用系统、架构、签名与公证状态，区分实测结果和待验证项。
4. 发布后核对标签指向，重新下载 DMG，比对发布页的 SHA-256，并测试将应用拖到「应用程序」文件夹。0.1.2 标记为 Latest，0.2.0、0.2.1 和历史还原版本均标记为 Pre-release。
5. 早期 1.x 快照的压缩命令会保留本机用户和组编号。请勿直接分发这些历史脚本生成的安装包。
