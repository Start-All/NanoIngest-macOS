<h1 align="center">
  <a name="nanoingest"></a>
  <img src="docs/artwork/banner.svg" width="100%" alt="NanoIngest">
</h1>

<p align="center">
  <strong>DJI Osmo Nano 视频自动归档到 Mac&nbsp;或&nbsp;NAS</strong><br>
  NanoIngest 常驻菜单栏，关闭窗口也能导入。
</p>

<a name="下载"></a>

<p align="center">
  <a href="https://github.com/Start-All/NanoIngest-macOS/releases/download/0.1.2/NanoIngest-0.1.2.dmg"><img src="docs/artwork/download-zh-Hans.svg" width="194" alt="下载 NanoIngest 0.1.2 正式版（macOS DMG）"></a><br>
  <sub><a href="https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2"><strong>0.1.2 正式版</strong></a> &nbsp; · &nbsp; Apple silicon &nbsp; · &nbsp; macOS 14+ &nbsp; · &nbsp; DMG</sub>
</p>

<p align="center">
  <a href="docs/stable.md#安装与首次导入">安装</a> &nbsp;·&nbsp;
  <a href="docs/stable.md#简体中文">使用指南</a> &nbsp;·&nbsp;
  <a href="docs/stable.md#从-02-系列切回">从 0.2 切回</a> &nbsp;·&nbsp;
  <a href="README.md" lang="en">English</a>
</p>

<p align="center">
  <a href="docs/demo.md#简体中文">
    <picture>
      <source media="(prefers-reduced-motion: reduce)" srcset="docs/media/transfer-zh-Hans.png">
      <img src="docs/media/import-zh-Hans.gif" width="820" alt="0.2.1 雾蓝界面。接入 Osmo Nano 后，应用自动把一段模拟视频直传到 NAS，回读校验并写入导入账本。">
    </picture>
  </a><br>
  <sub><a href="https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.1"><strong>0.2.1 实验版</strong></a> &nbsp;·&nbsp; 雾蓝 &nbsp;·&nbsp; 自动导入 &nbsp;·&nbsp; 模拟数据</sub>
</p>

## 素材会存到哪里

视频会保存到**你选择的目标文件夹**。这个文件夹可以在 Mac 上，也可以在已挂载的 NAS 共享中。默认导入新的 MP4 和 MOV 视频。

<p>
  <img align="left" src="docs/artwork/organize.svg" width="48" alt="">
  <strong>按拍摄日期归档，保留原文件名</strong><br>
  同一天拍的视频放在同一文件夹。
</p>

<p>
  <img align="left" src="docs/artwork/verify.svg" width="48" alt="">
  <strong>默认保留相机原件</strong><br>
  回读副本，比对 SHA-256。
</p>

<p>
  <img align="left" src="docs/artwork/queue.svg" width="48" alt="">
  <strong>NAS 离线时先暂存到 Mac</strong><br>
  重新挂载后补传，无需再接相机。
</p>

<details>
<summary>如何在访达中找到导入的视频？</summary>

在导入账本中搜索文件名，查看「已导入」记录里的目标位置。

例如，你选了「旅行视频」作为目标文件夹。要找 2026 年 1 月 17 日拍的视频，先打开「旅行视频」，再打开年份文件夹「2026」，最后打开当天的文件夹「2026-01-17」。后两层由默认规则自动创建，无需手动填写路径。

</details>

## 第一次导入

日常使用推荐 **0.1.2 正式版**，扫描和传输需要**完全磁盘访问权限**。**0.2.1 实验版**按文件夹授权。两个版本均采用临时签名，未经 Apple 公证，macOS 可能阻止打开。请先查看对应的安装指南并校验安装包。[安装 0.1.2](docs/stable.md#安装与首次导入) · [安装 0.2.1](docs/guide.md#安装与升级)

1. **选择目标。** 使用 NAS 时，先在访达挂载共享。在 0.2.1 的[概览](docs/media/setup-zh-Hans.png)或 0.1.2 的[快速设置](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/docs/media/setup-zh-Hans.png)中选择一个空文件夹。使用 0.1.2 时还要选择独立的本地待传文件夹，分别点「测试写入」。
2. **配对相机。** 通过 Vision Dock 连接相机，选择「文件传输 → 内置存储」，然后在 NanoIngest 中选中相机的 `DCIM` 文件夹。开启自动导入时，配对后会立即扫描所有符合规则的素材。
3. **确认送达。** 在「导入账本」中核对路径，播放目标位置的视频，确认无误后再清理相机。「待传」或「待补传」表示素材还未送达。

[0.2.1 操作指南](docs/guide.md#第一次导入) · [0.1.2 界面演示](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/docs/demo.md) · [离线补传](docs/stable.md#nas-离线时) · [账本状态](docs/stable.md#读懂导入账本)

<details>
<summary><strong>再次连接相机，哪些视频会被跳过？</strong></summary>

默认规则扫描 `DCIM/DJI_001`。应用会根据导入账本跳过同一规则下已处理的素材。如果新视频与目标中的文件同名，默认会比对内容。内容相同就跳过，内容不同则保留两份，新文件会自动编号，例如 `DJI_0001_2.MP4`。

新副本写入后，应用默认会回读文件并与原件比对 SHA-256。校验通过后才会改成最终文件名。

[排查导入问题](docs/stable.md#常见问题)

</details>

<details>
<summary><strong>可以自定义文件名和导入规则吗？</strong></summary>

可以为不同目标分别设置文件夹和命名模板，按需连接 SMB 共享或自动弹出相机。开启 macOS 或 Telegram 通知后，关着窗口也能了解传输情况。

[自定义导入](docs/stable.md#自定义导入) · [通知与隐私](docs/stable.md#隐私与备份)

</details>

## 0.2 系列实验版

[0.2.1 · Build 24](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.1) 和 [0.2.0 · Build 17](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.2.0) 均为预发布版。可以体验重新设计的概览和导入账本，按文件夹授权，或暂停相机自动扫描。`main` 分支维护这一系列的代码。

> **实验版遇到问题时，请优先使用 0.1.2 正式版。** 两个系列共用设置和账本目录，打开 0.1.2 前请先[按切换指南隔离数据](docs/stable.md#从-02-系列切回)。

要使用首页展示的**雾蓝**样式，请在 0.2.1 的「设置 → 通用」中关闭「使用 macOS 原生样式」。

[0.2.1 指南](docs/guide.md) · [自动导入演示](docs/demo.md#简体中文) · [概览](docs/media/overview-zh-Hans.png) · [导入账本](docs/media/ledger-zh-Hans.png)

<details>
<summary><strong>查看相机直传界面</strong> · 0.2.1 雾蓝 · 模拟数据</summary>

![0.2.1 雾蓝样式下，相机将模拟素材直传到 NAS](docs/media/transfer-zh-Hans.png)

</details>

## 文档与开发

**0.1.2 正式版** &nbsp; [导入规则](docs/stable.md#自定义导入) · [通知与隐私](docs/stable.md#隐私与备份) · [发布说明](https://github.com/Start-All/NanoIngest-macOS/releases/tag/0.1.2) · [正式版源码](https://github.com/Start-All/NanoIngest-macOS/tree/0.1.2) · [构建说明](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/CONTRIBUTING.md#本地验证)

**参与开发** &nbsp; [更新记录](CHANGELOG.md#简体中文) · [工作原理](docs/architecture.md#简体中文) · [参与贡献](CONTRIBUTING.md#简体中文) · [MIT 许可证](LICENSE)

**反馈问题** &nbsp; [使用模拟数据报告问题](https://github.com/Start-All/NanoIngest-macOS/issues/new/choose) · [私密报告安全问题](SECURITY.md#如何报告安全问题)
