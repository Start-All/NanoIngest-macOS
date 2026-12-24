# NanoIngest · 导入演示

[English](#english) · [中文使用指南](../README.md)

[播放 Build 14 动效演示 · 中文浅色](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.0-preview.2/NanoIngest-Motion-zh-Hans.mp4) · [英文深色](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.0-preview.2/NanoIngest-Motion-en.mp4)

两段视频各 14.6 秒，使用模拟数据连续渲染应用窗口。可以观察相机接入、导入、回读、保存账本和返回概览。两段视频均无声，文件传输时间经过压缩。下方 GIF 单独演示目标离线后的补传，文末的脚本用于重建截图与 GIF。

[第一次设置](media/setup-zh-Hans.png) · [日常概览](media/overview-zh-Hans.png) · [相机直传](media/transfer-zh-Hans.png) · [导入账本](media/ledger-zh-Hans.png)

![目标上线后两段文件从 Mac 补传，每段分别写入、校验，结束后回到概览](media/offline-zh-Hans.gif)

示例中的相机已经断开。两段文件共 2.35 GB，暂存在 Mac 上。目标上线后，先传输 870 MB 的文件，再传输 1.48 GB 的文件。蓝色圆环表示写入，绿色圆环表示回读校验。每个文件完成后，待传计数才会减少。最后概览显示两份副本都通过了 SHA-256 校验。

截图和 GIF 展示 Build 15 的界面。上方两段视频保留 Build 14 的早期布局。设备、目录、权限、文件名、速率和进度都来自[模拟数据](../Tools/Demo/Model.swift)。动图压缩了时间，不能用于衡量传输性能。窗口处于离屏状态，部分系统控件呈非活动颜色。

## 重新生成

在装有完整 Xcode 26 或更高版本的 Mac 上，从仓库根目录运行以下命令。输出到新的临时目录，便于逐张检查。省略输出参数将更新仓库中的演示文件。

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
out="$(mktemp -d)"
zsh scripts/render-demo.sh "$out"
xcrun swift scripts/check-demo.swift "$out"
open "$out"
```

脚本在临时目录构建独立入口，给两种语言各分配一个空数据目录。它只渲染当前进程创建的窗口，不截取桌面，也不启动相机监听、网络发现和通知。演示入口不随应用分发。检查脚本会核对文件、帧、时长和元数据。发布前还要人工检查画面中的文字和路径。

## English

[Watch Build 14 in English, Dark Mode](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.0-preview.2/NanoIngest-Motion-en.mp4) · [Simplified Chinese, Light Mode](https://github.com/Start-All/NanoIngest-macOS/releases/download/0.2.0-preview.2/NanoIngest-Motion-zh-Hans.mp4)

Each silent 14.6-second video captures the running window with simulated events. Watch a camera connect, a file transfer, read-back, the ledger update and the return to Overview. Transfer time is compressed. The GIF below shows a separate offline recovery scenario. The rendering script above regenerates the screenshots and GIFs.

[First setup](media/setup-en.png) · [Overview](media/overview-en.png) · [Direct import](media/transfer-en.png) · [Import Ledger](media/ledger-en.png) · [User guide](english.md)

![Two queued copies resume from the Mac, pass read-back verification and return to Overview](media/offline-en.gif)

The camera is already disconnected. Two files totaling 2.35 GB are waiting on the Mac. When the destination comes online, the 870 MB file transfers first, followed by the 1.48 GB file. Blue shows the write phase. Green shows read-back verification. Each file leaves the queue after it finishes. Overview then reports two successful SHA-256 checks.

The videos show the earlier Build 14 layout. The screenshots and GIF show SwiftUI views from Build 15 with [fictional devices, permissions, paths and transfer samples](../Tools/Demo/Model.swift). The animation compresses time and cannot measure performance. Offscreen rendering gives some system controls their inactive appearance.

Use the commands above on a Mac with Xcode 26 or later. Passing a new output directory leaves tracked media untouched. The script builds an isolated entry point with an empty data directory per language. It draws only its own views, captures no desktop pixels and starts no device monitoring, network discovery or notifications. The renderer stays out of the shipping app. The checker verifies files, frames, timing and embedded metadata. Review visible text and paths before publishing.
