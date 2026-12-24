<a name="english"></a>

# NanoIngest experimental 0.2.1 demo

[Home](../README.md) · [User guide](guide.en.md) · [简体中文](#简体中文)

The screenshots and animations show **0.2.1 in Blue Mist**. To match this view, open **Settings → General** and turn off **Use native macOS style**.

## Automatic camera import

[First setup](media/setup-en.png) · [Overview](media/overview-en.png) · [Direct import](media/transfer-en.png) · [Import Ledger](media/ledger-en.png)

<picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="media/transfer-en.png">
  <img src="media/import-en.gif" alt="NanoIngest 0.2.1 in Blue Mist. A sample clip imports directly from Osmo Nano to the NAS, passes read-back verification and appears in Import Ledger.">
</picture>

When the Osmo Nano connects, NanoIngest scans for new clips. The blue ring tracks the direct copy to the NAS. The green ring tracks read-back verification. Once the check passes, the 1.48 GB clip appears in Recent Files and Import Ledger. The local queue stays empty.

## Offline transfers

[Watch the offline transfer demo](media/offline-en.gif) · [How the queue works](guide.en.md#overview-and-transfer-queue)

The camera is already disconnected. Two files totaling 2.35 GB are waiting on the Mac. When the destination comes online, the 870 MB file transfers first, followed by the 1.48 GB file. Blue shows the write phase. Green shows read-back verification. Each file leaves the queue after it finishes. Overview then reports two successful SHA-256 checks.

The videos, screenshots and GIFs use [fictional devices, permissions, paths and transfer samples](../Tools/Demo/Model.swift). Offscreen rendering gives some system controls their inactive appearance.

[See the stable 0.1.2 interface](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/docs/demo.md#english)

<details>
<summary>Earlier 21-second recordings · Build 23 · Native style</summary>

[English in Dark Mode · MP4](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.1/NanoIngest-Motion-en.mp4) · [中文浅色 · MP4](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.1/NanoIngest-Motion-zh-Hans.mp4)

Both silent videos use the SwiftUI views from Build 23 with simulated events. Each runs for 21 seconds at 2240 × 1488 and 30 fps. Transfer time is compressed, so the displayed rates are illustrative.

| Time | What to watch |
| --- | --- |
| 0–4.7 s | The camera connects, disconnects and reconnects before scanning. The source and destination card stays in place as the status changes. |
| 4.7–8.6 s | The first progress sample switches Overview to Auto Import. The blue ring, percentage and written bytes advance together. |
| 8.6–11.9 s | A green ring tracks verification. Read-back starts a new speed trace. The headline and imported count update together when the ledger saves the record. |
| 11.9–14 s | Overview returns. The camera disconnects and the imported clip stays in Recent Files. |
| 14–17.5 s | Selecting the new clip in Import Ledger shows its SHA-256 result in the footer. |
| 17.5–21 s | Settings shows 0.2.1 (23) and the native style switch before returning to Overview. |

</details>

## Regenerate the screenshots and GIF

On a Mac with Xcode 26 or later, run these commands from the repository root. Passing a new output directory leaves tracked media untouched.

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
out="$(mktemp -d)"
zsh scripts/render-demo.sh "$out"
xcrun swift scripts/check-demo.swift "$out"
open "$out"
```

The script builds an isolated entry point with an empty data directory per language. It draws only its own views, captures no desktop pixels and starts no device monitoring, network discovery or notifications. The renderer stays out of the shipping app. The checker verifies files, frames, timing and embedded metadata. Review visible text and paths before publishing.

<a name="简体中文"></a>

## NanoIngest · 0.2.1 实验版演示

[English](#english) · [返回首页](../README.zh-Hans.md) · [中文使用指南](guide.md)

截图和动图展示的是 **0.2.1 实验版的雾蓝样式**。在「设置 → 通用」中关闭「使用 macOS 原生样式」即可切换到图中的界面。

### 相机自动导入

[第一次设置](media/setup-zh-Hans.png) · [日常概览](media/overview-zh-Hans.png) · [相机直传](media/transfer-zh-Hans.png) · [导入账本](media/ledger-zh-Hans.png)

<picture>
  <source media="(prefers-reduced-motion: reduce)" srcset="media/transfer-zh-Hans.png">
  <img src="media/import-zh-Hans.gif" alt="0.2.1 雾蓝界面。接入 Osmo Nano 后，应用自动把一段模拟视频直传到 NAS，回读校验并写入导入账本。">
</picture>

Osmo Nano 接入后，应用会扫描新素材。蓝色圆环显示从相机直传到 NAS 的写入进度，绿色圆环显示回读校验进度。校验通过后，这段 1.48 GB 的视频才会出现在「最近文件」和「导入账本」里。整个过程无需本地暂存。

### 离线补传

[查看离线补传动图](media/offline-zh-Hans.gif) · [了解待传队列](guide.md#概览和队列)

示例中的相机已经断开。两段文件共 2.35 GB，暂存在 Mac 上。目标上线后，先传输 870 MB 的文件，再传输 1.48 GB 的文件。蓝色圆环表示写入，绿色圆环表示回读校验。每个文件完成后，待传计数才会减少。最后概览显示两份副本都通过了 SHA-256 校验。

设备、目录、权限、文件名、速率和进度都来自[模拟数据](../Tools/Demo/Model.swift)。窗口处于离屏状态，部分系统控件呈非活动颜色。

[查看 0.1.2 正式版界面](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2/docs/demo.md)

<details>
<summary>早期录屏与时间轴 · Build 23 · 原生样式 · 21 秒</summary>

[中文浅色 · MP4](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.1/NanoIngest-Motion-zh-Hans.mp4) · [English in Dark Mode · MP4](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.1/NanoIngest-Motion-en.mp4)

两段视频都用 Build 23 的 SwiftUI 界面和模拟数据录制。每段 21 秒，分辨率为 2240 × 1488，30 帧/秒，无声。传输时间经过压缩，画面中的速率不代表实际性能。

| 时间 | 画面 |
| --- | --- |
| 0–4.7 秒 | 相机接入、断开后重新连接，随后开始扫描。观察设备状态变化时来源和目标卡片的位置。 |
| 4.7–8.6 秒 | 首个进度样本到达，概览切换为「自动导入」。蓝环、百分比和写入字节数同步更新。 |
| 8.6–11.9 秒 | 绿环显示回读校验进度，校验速度从新曲线开始。记录保存后，标题和已导入数量同时更新。 |
| 11.9–14 秒 | 返回概览，断开相机，刚导入的视频留在「最近文件」中。 |
| 14–17.5 秒 | 在「导入账本」选中新视频，核对底部的 SHA-256 校验结果。 |
| 17.5–21 秒 | 在「设置」查看 0.2.1（23）和原生样式开关，随后回到概览。 |

</details>

## 重新生成截图与 GIF

在装有完整 Xcode 26 或更高版本的 Mac 上，从仓库根目录运行以下命令。输出到新的临时目录，便于逐张检查。省略输出参数将更新仓库中的演示文件。

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
out="$(mktemp -d)"
zsh scripts/render-demo.sh "$out"
xcrun swift scripts/check-demo.swift "$out"
open "$out"
```

脚本在临时目录构建独立入口，给两种语言各分配一个空数据目录。它只渲染当前进程创建的窗口，不截取桌面，也不启动相机监听、网络发现和通知。演示入口不随应用分发。检查脚本会核对文件、帧、时长和元数据。发布前还要人工检查画面中的文字和路径。
