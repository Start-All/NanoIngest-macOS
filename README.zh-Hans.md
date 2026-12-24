# NanoIngest

[English](README.md) · **简体中文**

**接上 DJI Osmo Nano，把新素材自动归档到 Mac 或 NAS。** NanoIngest 常驻 macOS 菜单栏。首次设置后，每次接入相机并选择「文件传输 → 内置存储」，应用就会查找新视频、按拍摄日期整理，默认还会校验副本。关掉窗口也能继续工作。

## 下载

**[下载 0.1.2 正式版（ZIP）](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.1.2/NanoIngest-0.1.2.zip)** · [校验与安装](docs/stable.md#安装与首次导入) · [发布说明](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2)

Apple Silicon · macOS 14 或更高版本 · 简体中文和英文 · MIT

0.1.2 的自动导入、手动扫描和补传都需要**完全磁盘访问权限**。应用采用临时签名，未经 Apple 公证，macOS 可能阻止打开。

> **日常使用推荐 0.1.2 正式版。** 如果使用 0.2.0 或 0.2.1 实验版遇到问题，请优先切回 0.1.2。两个系列共用设置和账本目录，打开正式版前请先按[切换指南](docs/stable.md#从-02-系列切回)保护数据。

## 素材会存到哪里

假设你在 2026 年 1 月 17 日拍了一段视频，默认规则会保留原文件名，在你选择的目标文件夹下按年份和日期归档。

```text
相机        DCIM/DJI_001/DJI_0001.MP4
Mac 或 NAS  <目标文件夹>/2026/2026-01-17/DJI_0001.MP4
```

| 使用场景 | 0.1.2 默认如何处理 |
| --- | --- |
| 再次连接相机 | 扫描 `DCIM/DJI_001` 下的 MP4 和 MOV 视频，根据导入账本跳过同一规则下已处理的素材。 |
| 外出时连不上 NAS | 先在 Mac 上暂存。重新挂载共享后，应用可以直接从 Mac 补传，无需再接相机。 |
| 目标中有同名视频 | 内容相同就跳过，内容不同则保留两份，新文件会自动编号，例如 `DJI_0001_2.MP4`。 |
| 视频写入完成 | 回读副本，与来源文件比对 SHA-256，通过后再改成最终文件名。相机原件默认保留。 |

你还可以为不同目标[分别设置导入规则](docs/stable.md#自定义导入)，自定义文件名、按需连接 SMB 共享或自动弹出相机。开启 macOS 或 [Telegram 通知](docs/stable.md#隐私与备份)后，关着窗口也能了解传输情况。

![两段模拟视频在 NAS 恢复连接后从 Mac 补传到目标](https://raw.githubusercontent.com/Start-All/NanoIngest-macOS/0.1.2/docs/media/offline-zh-Hans.gif)

*0.1.2 · 模拟数据*　NAS 重新挂载后，待传数量从 2 降到 0。[了解离线补传](docs/stable.md#nas-离线时)

## 第一次导入

1. **从菜单栏打开 NanoIngest。** 按[安装指南](docs/stable.md#安装与首次导入)完成授权。使用 NAS 时，先在访达挂载共享。
2. **先选目标和待传文件夹。** 在[快速设置](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/docs/media/setup-zh-Hans.png)中选择一个空白目标和独立的本地待传文件夹，分别点「测试写入」。
3. **配对相机。** 在相机上选择「文件传输 → 内置存储」，点「连接并选择 Nano 的 DCIM…」并选择 `DCIM`。配对后会立即扫描所有符合规则的素材。
4. **核实最终副本。** 查看「导入账本」，在目标位置播放视频，确认内容后再清理相机。「待传」表示素材还没有送达最终目标。

[读懂导入账本](docs/stable.md#读懂导入账本) · [自定义导入规则](docs/stable.md#自定义导入) · [排查导入问题](docs/stable.md#常见问题)

## 0.2 系列实验版

[0.2.1 · Build 24](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.1) 和 [0.2.0 · Build 17](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0) 均为**实验性预发布版**。这两个版本重新设计了概览和导入账本，支持按文件夹授权、暂停相机自动扫描。`main` 分支继续维护实验版代码。

[0.2.1 实验版指南](docs/guide.md) · [观看 21 秒演示](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.1/NanoIngest-Motion-zh-Hans.mp4) · [演示时间轴](docs/demo.md#简体中文)

<details>
<summary>查看 0.2.1 传输界面（模拟数据）</summary>

![0.2.1 实验版将模拟素材直传到 NAS](docs/media/transfer-zh-Hans.png)

</details>

## 文档与开发

- **0.1.2 正式版** · [使用指南](docs/stable.md#简体中文) · [正式版源码](https://github.com/Start-All/NanoIngest-macOS/tree/0.1.2) · [从源码构建 0.1.2](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/CONTRIBUTING.md#本地验证)
- **参与开发** · [更新记录](CHANGELOG.md#简体中文) · [实验版工作原理](docs/architecture.md#简体中文) · [构建与贡献](CONTRIBUTING.md#简体中文) · [MIT 许可证](LICENSE)
- **反馈问题** · [使用模拟数据报告问题](https://github.com/Start-All/NanoIngest-macOS/issues/new/choose) · [私密报告安全问题](SECURITY.md#如何报告安全问题)
