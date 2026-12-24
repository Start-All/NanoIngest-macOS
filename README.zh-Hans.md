# NanoIngest

[English](README.md) · **简体中文** · [下载](#下载) · [观看 21 秒演示](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.1/NanoIngest-Motion-zh-Hans.mp4) · [使用指南](docs/guide.md)

**接上 DJI Osmo Nano，Mac 会把新视频按拍摄日期归档到 NAS、外置硬盘或本机文件夹。**

NanoIngest 常驻 macOS 菜单栏。选好相机和目标文件夹后，它会根据导入账本跳过已导入的视频。默认保留相机原件，并在写入后回读副本，核对 SHA-256。

**在外拍摄，连不上家里的 NAS？** 默认规则会先把素材暂存在 Mac 上。回家重新挂载共享后，已暂存的文件会自动补传，无需再接相机。

![NanoIngest 将模拟素材从相机直传至 NAS，显示当前进度、速度和校验结果](docs/media/transfer-zh-Hans.png)

*录制版本 0.2.1 Build 23 · 模拟数据* · [相机重连、导入与校验的演示时间轴](docs/demo.md#简体中文)

<details>
<summary>展开动图，查看 NAS 重新上线后如何自动补传</summary>

![相机已断开，Mac 将两段暂存视频补传至 NAS 并逐一校验](docs/media/offline-zh-Hans.gif)

</details>

## 下载

**[下载 NanoIngest 0.2.1（ZIP）](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.1/NanoIngest-0.2.1.zip)** · [发布说明](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.1) · [校验与安装](docs/guide.md#安装与升级)

适用于 **Apple Silicon 芯片、macOS 14 或更高版本**。支持简体中文和英文，按所选文件夹授权。应用采用临时签名，未经 Apple 公证，macOS 可能阻止打开。

**0.2.1 的最新构建为 Build 24。** 已下载 Build 18 或 23 的用户请重新下载。可在「设置 → 通用」确认版本为 `0.2.1 (24)`。支持从 0.2.0 和 0.2.1 正式版直接升级。更早版本和预览版请先阅读[升级指南](docs/guide.md#安装与升级)。

喜欢 0.2.0 的浅蓝色侧边栏？在「设置 → 通用」关闭「使用 macOS 原生样式」即可。

## 第一次导入

建议先选一个空文件夹作为目标，并保持删除原件选项关闭。

1. **选择去向。** 使用 NAS 时，先在访达中挂载共享。打开「概览」，点「选择目标文件夹」。
2. **连接相机。** 在相机上选择「文件传输 → 内置存储」，回到「概览」点「选择相机文件夹」，选中 `DCIM`。默认会自动导入 `DJI_001` 下的新 MP4 和 MOV 视频。
3. **核对副本。** 在「导入账本」选中一条「已导入」记录。打开「文件信息」，核对目标路径，确认「副本校验」显示「SHA-256 校验通过」，再用访达打开目标文件。

> **清卡前，请逐一确认最终副本。** 「待补传」时校验的是 Mac 上的暂存文件。写入达到 100% 或相机已安全弹出，都不能证明目标副本已通过校验。[查看各状态的含义](docs/guide.md#读懂导入账本)

## 文档与开发

- **使用** · [导入规则](docs/guide.md#导入规则) · [常见问题](docs/guide.md#常见问题) · [设置和隐私](docs/guide.md#设置和隐私)
- **开发** · [从源码构建](docs/guide.md#从源码构建) · [实现说明](docs/architecture.md#简体中文) · [更新日志](CHANGELOG.md#简体中文) · [参与贡献](CONTRIBUTING.md#简体中文) · [MIT 许可证](LICENSE)
- **反馈** · [提交问题](https://github.com/Start-All/NanoIngest-macOS/issues/new/choose)时请使用模拟数据。安全问题请按[安全报告指南](SECURITY.md#如何报告安全问题)私密反馈。
