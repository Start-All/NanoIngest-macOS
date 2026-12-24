# NanoIngest

[English](README.md) · **简体中文**

**接上 DJI Osmo Nano，Mac 会把新素材按拍摄日期归档到本机或 NAS。** NanoIngest 常驻菜单栏，通过导入账本跳过已处理的文件。默认保留相机原件，并回读副本核对 SHA-256。

## 下载

**[下载 0.1.2 正式版（ZIP）](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.1.2/NanoIngest-0.1.2.zip)** · [发布说明](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2) · [校验与安装](docs/stable.md#简体中文)

Apple Silicon · macOS 14 或更高版本 · 简体中文和英文 · MIT

> **日常使用推荐 0.1.2 正式版。使用 0.2.0 或 0.2.1 实验版遇到问题时，请优先切回 0.1.2。** 两个系列共用设置和账本目录。切换前请完成补传、退出应用并断开相机，再按[切换指南](docs/stable.md#从-02-系列切回)备份并隔离数据。

0.1.2 的自动导入需要**完全磁盘访问权限**。安装包采用临时签名，未经 Apple 公证，macOS 可能阻止打开。

## 第一次导入

1. **选好文件夹。** 如果使用 NAS，先在访达挂载共享。在「快速设置」中选择空白目标和本地待传文件夹，分别测试写入。
2. **配对相机。** 在相机上选择「文件传输 → 内部存储」，点击「连接并选择 Nano 的 DCIM…」并选择 `DCIM`。配对后会开始扫描。
3. **核实目标副本。** 查看「导入账本」，在目标位置打开视频确认内容，再清理相机。

NAS 离线时，默认规则会先将素材暂存在 Mac 上，重新挂载共享后再补传。**「待传」表示文件还没有送达最终目标。**

![0.1.2 在 NAS 恢复连接后补传两段模拟视频](https://raw.githubusercontent.com/Start-All/NanoIngest-macOS/0.1.2/docs/media/offline-zh-Hans.gif)

*0.1.2 · 模拟数据* · [快速设置截图](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/docs/media/setup-zh-Hans.png) · [正式版源码](https://github.com/Start-All/NanoIngest-macOS/tree/0.1.2)

## 0.2 系列实验版

[0.2.1 · Build 24](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.1) 和 [0.2.0 · Build 17](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0) 均为**实验性预发布版**。这两个版本重新设计了概览和导入账本，支持按文件夹授权、暂停相机自动扫描。`main` 分支继续维护实验版代码。

<details>
<summary>查看实验版界面和动效演示</summary>

![0.2.1 实验版将模拟素材直传到 NAS](docs/media/transfer-zh-Hans.png)

[观看 21 秒演示](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.1/NanoIngest-Motion-zh-Hans.mp4) · [演示时间轴](docs/demo.md#简体中文) · [实验版指南](docs/guide.md)

</details>

## 文档与开发

- [正式版指南](docs/stable.md#简体中文) · [更新记录](CHANGELOG.md#简体中文) · [实验版工作原理](docs/architecture.md#简体中文)
- [构建与贡献](CONTRIBUTING.md) · [使用模拟数据反馈问题](https://github.com/Start-All/NanoIngest-macOS/issues/new/choose) · [安全问题](SECURITY.md) · [许可证](LICENSE)
