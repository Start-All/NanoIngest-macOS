# NanoIngest · 模拟演示

[English](#english) · [中文首页](../README.zh-Hans.md)

示例只使用虚构的相机卷、NAS 目标和三条内存账本记录。截图和动图使用 0.1.2 正式版的 SwiftUI 视图。深蓝色标题栏用于标注演示步骤与模拟数据。

[快速设置](media/setup-zh-Hans.png) · [传输状态](media/overview-zh-Hans.png) · [查看动画](media/offline-zh-Hans.gif)

| 阶段 | 画面中的变化 |
| --- | --- |
| 离线 | 一段素材已导入，另外两段留在本地，待传数为 2。 |
| 重新挂载 | 示例 NAS 出现在挂载列表。两段视频依次补传，待传数降为 1。 |
| 结束 | 待传数归零，三条账本记录都显示已导入。实际清卡前仍需核对 NAS 文件。 |

在装有完整 Xcode 的 Mac 上，从仓库根目录运行下方命令。输出目录可自选。省略参数时会更新仓库的演示图片。

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
zsh scripts/render-demo.sh "$(mktemp -d)"
```

脚本在临时目录编译独立程序，使用空数据目录，直接渲染应用自身的视图。它不会截取桌面，不会启动设备监听、发现 NAS、发送通知或访问个人素材。示例中的权限结果、文件大小和进度均为模拟值。渲染程序不会打包进正式应用。

## English

[Quick Setup](media/setup-en.png) · [Transfer progress](media/overview-en.png) · [Animated replay](media/offline-en.gif) · [English guide](english.md)

The 0.1.2 demo renders three fictional ledger entries using the app’s SwiftUI views. A dark blue heading marks the simulated steps. This is an illustration of the workflow. It does not measure copy speed or verify hardware compatibility.

| Step | What to look for |
| --- | --- |
| Offline | One clip is already imported. Two more wait on the Mac. |
| Share mounted | ExampleNAS appears in the volume list. The app resumes each clip in turn. |
| Finished | The queue reaches zero and all three rows show green checks. Verify the actual NAS copies before erasing any camera originals. |

Run the command above from the repository root on a Mac with full Xcode. Pass an empty output directory to keep the checked-in assets unchanged. The renderer builds a temporary app with an empty data directory and renders only its own view hierarchy. It never starts the normal app delegate, camera monitoring, NAS discovery or notifications. It captures no desktop pixels. Permissions, byte counts, paths and progress come from [fixture data](../Tools/Demo/Model.swift). The renderer stays out of the shipping app.
