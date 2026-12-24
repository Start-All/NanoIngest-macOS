# Security · 安全报告

[Report privately on GitHub / 在 GitHub 私密报告](https://github.com/Start-All/NanoIngest-macOS/security/advisories/new)

## Reporting a vulnerability

Use **Security → Report a vulnerability** for unintended reads, writes outside the selected folders, credential exposure, data loss or unsafe replacement of originals. Sign in to GitHub first. If the private form is unavailable, open an issue asking for a private contact method. Keep the details out of public issues and pull requests.

Include the affected tag or commit, macOS version, transfer mode and the smallest reproducible sequence. Use empty folders, synthetic filenames and disposable files. Explain what you expected, what changed and whether the original still exists. If data may be at risk, pause imports and preserve the camera, queue and ledger before retrying or resetting.

**Keep the following private**

- Configuration exports, ledger files and macOS folder bookmarks. The local configuration stores the Telegram bot token and chat ID in plaintext. Exports from 0.1.2 can include both. Experimental 0.2 builds omit these values by default unless you choose to include credentials.
- Raw logs, real network paths, device names, volume identifiers, serial numbers and personal media.
- Notification screenshots that include filenames, destinations, names or message content. Use a written example such as `smb://nas.example/Media` instead.

If a credential was exposed, revoke or rotate it with its provider. Deleting a post cannot invalidate a copied credential. Do not send the old or new value in a report.

Please identify whether you use [the stable build](https://github.com/Start-All/NanoIngest-macOS/releases/latest), an experimental 0.2 release or `main`. The 1.x pre-releases are reconstructed historical snapshots. Use them for reference only. [GitHub’s private reporting guide](https://docs.github.com/en/code-security/how-tos/report-and-fix-vulnerabilities/report-privately) explains who can see the report.

## 如何报告安全问题

如果发现越权读写、凭据泄露、文件丢失、错误覆盖或误删原件，请登录 GitHub，选择 **Security → Report a vulnerability** 私密报告。如果私密入口不可用，可在公开 Issue 中仅询问私下联系方式，请勿附上漏洞细节或复现步骤。

请说明版本标签或提交、macOS 版本、传输模式、最小复现步骤、预期和实际结果，以及原件是否还在。使用空目录、虚构文件名和可丢弃的素材。若有丢失风险，请先暂停导入，保留相机原件、待传副本和账本，再决定是否重试或重置。

**请勿上传以下资料**

- 导出配置、账本和 macOS 文件夹访问书签。本地配置以明文存储 Telegram 机器人令牌和聊天 ID。0.1.2 的导出文件可能包含这两项。0.2 实验版默认不导出凭据，手动勾选后仍会包含这两项。
- 原始日志、真实 NAS 地址、设备名、卷标识、序列号或私人素材。
- 能看到文件名、目标路径、个人信息和消息内容的通知截图。可改用 `smb://nas.example/Media` 这样的虚构示例。

如凭据已外泄，请在对应服务端撤销或轮换。删除帖子无法让已被复制的凭据失效，报告中也不要提供任何新旧凭据。

请区分[正式版](https://github.com/Start-All/NanoIngest-macOS/releases/latest)、0.2 实验版和 `main`。1.x 系列为还原的开发快照，仅供查阅。
