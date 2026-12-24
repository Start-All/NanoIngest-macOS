# NanoIngest

[English](README.md) · **简体中文** · [正式版指南](docs/stable.md#简体中文) · [更新记录](CHANGELOG.md)

**接上 DJI Osmo Nano，Mac 会把新素材按拍摄日期归档到本机或 NAS。** NanoIngest 常驻菜单栏，默认保留相机原件并回读校验 SHA-256。目标离线时，先将副本暂存在 Mac 上。

## 下载

**[下载 0.1.2 正式版 · Build 12（ZIP）](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.1.2/NanoIngest-0.1.2.zip)** · [发布说明](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2) · [校验与安装](docs/stable.md#简体中文)

适用于 Apple Silicon 和 macOS 14 或更高版本，支持简体中文和英文。自动导入需要完全磁盘访问权限。应用采用临时签名，未经 Apple 公证，macOS 可能阻止打开。

> **如遇 0.2 实验版问题，请优先使用 0.1.2 正式版。** 两个系列共用设置和账本目录。请先完成补传、退出应用、断开相机，再按[切换指南](docs/stable.md#从-02-系列切回)备份并隔离数据。

## 第一次导入

在「快速设置」里选择目标和待传文件夹，分别测试写入，再配对相机的 DCIM 文件夹。清卡前务必打开并核实目标副本。

![NanoIngest 0.1.2 使用模拟数据展示传输](docs/media/overview-zh-Hans.png)

[离线补传演示](docs/demo.md) · [从源码构建](CONTRIBUTING.md) · [安全问题](SECURITY.md) · [许可证](LICENSE)
