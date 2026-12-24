## 改动与原因 / What changed and why

<!-- 简述可观察的变化，链接相关 Issue。Describe the user-visible change and link any issue. -->

## 文件和配置影响 / Data impact

<!-- 说明是否影响原件、同名冲突、暂存、账本或旧配置。Mention effects on originals, conflicts, staging, the ledger or older settings. -->

## 验证 / Verification

- macOS、芯片和 Xcode / Environment
- `xcrun swift test` 和 `xcrun swift run NanoIngestSelfTest` 结果 / XCTest and self-test results
- 实机检查及未覆盖场景 / Hardware checks and untested cases
- 中英文界面、概览切换和模拟素材（如适用） / Languages, Overview transitions and synthetic media, if applicable
- 本地隐私检查 / Local privacy review with `python3 scripts/check-privacy.py`

<!-- 不要粘贴设置、设备标识、凭据或私人路径。Omit configuration, identifiers, credentials and private paths. -->
