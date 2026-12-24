# NanoIngest · 导入演示

[English](#english) · [返回首页](../README.md) · [中文使用指南](guide.md)

[中文浅色 · MP4](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.0-preview.3/NanoIngest-Motion-zh-Hans.mp4) · [English in Dark Mode · MP4](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.0-preview.3/NanoIngest-Motion-en.mp4)

两段视频都用 Build 15 的 SwiftUI 界面和模拟数据录制。每段 21 秒，分辨率为 2240 × 1488，30 帧/秒，无声。传输时间经过压缩，画面中的速率不代表实际性能。

| 时间 | 画面 |
| --- | --- |
| 0–3 秒 | 概览从等待相机切换到检查新素材。 |
| 3–8.5 秒 | 开始直传，标题切换为「自动导入」，蓝环与字节数同步更新。 |
| 8.5–12.5 秒 | 绿环显示回读进度，校验通过后写入导入账本。 |
| 12.5–17 秒 | 回到概览，再选中刚导入的文件，查看账本底部的 SHA-256 校验结果。 |
| 17–21 秒 | 打开「设置」查看版本和整行高亮，随后返回概览。 |

### 离线补传

[第一次设置](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/docs/media/setup-zh-Hans.png) · [日常概览](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/docs/media/overview-zh-Hans.png) · [相机直传](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/docs/media/transfer-zh-Hans.png) · [导入账本](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/docs/media/ledger-zh-Hans.png)

![目标上线后两段文件从 Mac 补传，每段分别写入、校验，结束后回到概览](https://raw.githubusercontent.com/Start-All/NanoIngest-macOS/0.2.0-preview.3/docs/media/offline-zh-Hans.gif)

示例中的相机已经断开。两段文件共 2.35 GB，暂存在 Mac 上。目标上线后，先传输 870 MB 的文件，再传输 1.48 GB 的文件。蓝色圆环表示写入，绿色圆环表示回读校验。每个文件完成后，待传计数才会减少。最后概览显示两份副本都通过了 SHA-256 校验。

设备、目录、权限、文件名、速率和进度都来自[模拟数据](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/Tools/Demo/Model.swift)。窗口处于离屏状态，部分系统控件呈非活动颜色。

## 重新生成截图与 GIF

在装有完整 Xcode 26 或更高版本的 Mac 上，从 [Build 15 源码](https://github.com/Start-All/NanoIngest-macOS/tree/0.2.0-preview.3) 根目录运行以下命令。`main` 中的脚本生成的是 [Build 12 的旧版演示](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2-preview.1/docs/demo.md)。输出到新的临时目录，便于逐张检查。省略输出参数将更新仓库中的演示文件。

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
out="$(mktemp -d)"
zsh scripts/render-demo.sh "$out"
xcrun swift scripts/check-demo.swift "$out"
open "$out"
```

脚本在临时目录构建独立入口，给两种语言各分配一个空数据目录。它只渲染当前进程创建的窗口，不截取桌面，也不启动相机监听、网络发现和通知。演示入口不随应用分发。检查脚本会核对文件、帧、时长和元数据。发布前还要人工检查画面中的文字和路径。

## English

[Home](english.md) · [User guide](guide.en.md)

[English in Dark Mode · MP4](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.0-preview.3/NanoIngest-Motion-en.mp4) · [中文浅色 · MP4](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.0-preview.3/NanoIngest-Motion-zh-Hans.mp4)

Both silent videos use the SwiftUI views from Build 15 with simulated events. Each runs for 21 seconds at 2240 × 1488 and 30 fps. Transfer time is compressed, so the displayed rates are illustrative.

| Time | What to watch |
| --- | --- |
| 0–3 s | Overview detects the camera and checks for new clips. |
| 3–8.5 s | Direct import starts. The title switches to Auto Import as the blue ring and byte count advance together. |
| 8.5–12.5 s | The green ring tracks read-back. NanoIngest records the verified copy in Import Ledger. |
| 12.5–17 s | The view returns to Overview, then selects the new file in the ledger to show its SHA-256 result in the footer. |
| 17–21 s | Settings shows the build number and the full-row highlight, then the window returns to Overview. |

### Offline transfers

[First setup](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/docs/media/setup-en.png) · [Overview](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/docs/media/overview-en.png) · [Direct import](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/docs/media/transfer-en.png) · [Import Ledger](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/docs/media/ledger-en.png) · [User guide](english.md)

![Two queued copies resume from the Mac, pass read-back verification and return to Overview](https://raw.githubusercontent.com/Start-All/NanoIngest-macOS/0.2.0-preview.3/docs/media/offline-en.gif)

The camera is already disconnected. Two files totaling 2.35 GB are waiting on the Mac. When the destination comes online, the 870 MB file transfers first, followed by the 1.48 GB file. Blue shows the write phase. Green shows read-back verification. Each file leaves the queue after it finishes. Overview then reports two successful SHA-256 checks.

The videos, screenshots and GIF use [fictional devices, permissions, paths and transfer samples](https://github.com/Start-All/NanoIngest-macOS/blob/0.2.0-preview.3/Tools/Demo/Model.swift). Offscreen rendering gives some system controls their inactive appearance.

Run the commands above from the [Build 15 source](https://github.com/Start-All/NanoIngest-macOS/tree/0.2.0-preview.3) on a Mac with Xcode 26 or later to regenerate the screenshots and GIF. The script on `main` renders the [Build 12 demo](https://github.com/Start-All/NanoIngest-macOS/blob/0.1.2-preview.1/docs/demo.md#english). Passing a new output directory leaves tracked media untouched. The script builds an isolated entry point with an empty data directory per language. It draws only its own views, captures no desktop pixels and starts no device monitoring, network discovery or notifications. The renderer stays out of the shipping app. The checker verifies files, frames, timing and embedded metadata. Review visible text and paths before publishing.
