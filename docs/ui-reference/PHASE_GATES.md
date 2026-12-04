# Remember UI 重构 · 两阶段验收门禁

**强制顺序：Android 完整重构与验收 → 用户签收 Android → iOS 适配与验收。** 不允许并行验收，不允许 Codex 自行宣布 Android 通过后自动开始 iOS。

## 1. 当前阶段：Phase 1 — Android

### 当前唯一目标

把已确认的 Apple 风格 UI 在 Android 上完整重构并验收。包括：

- 四个主 Tab、所有详情页、编辑页、创建页、底部弹层、选择器、空状态、失败状态和深色状态。
- 14 张用户确认截图逐张复刻；50 张 HTML 补充截图用于补齐未直接截图页面和状态。
- HTML 单文件原型中的全部可用交互分支，按 SCREEN_CONTRACTS 转为真实 Flutter 行为。
- MOTION_CONTRACTS 中 M01–M23 全部 Android 实现与动效验收。
- Android 原生认证、通知、照片/相册、文件选择、分享、保存相册、应用生命周期与系统导航。
- Android 模拟器和至少一台真实 Android 设备的视觉、交互、安全和性能验收。
- 现有业务、数据库、提醒、保险箱和 `.remember` 加密备份的回归测试。

### Android 阶段范围边界

1. 当前阶段所有原型视觉与 Flutter 实现的实际截图、动画证据、原生系统行为证据必须来自 Android。
2. 必须使用 Android 模拟器进行可重复的页面/主题/尺寸测试；必须使用真实 Android 设备验证模拟器无法可靠覆盖的系统能力。
3. 不运行 iOS Simulator，不执行 iOS build/test，不做 iPhone 真机测试，不提供 iOS PASS 结论。
4. 不删除 `ios/`，不清理 iOS 工程，不改 iOS 签名、证书、entitlements、Info.plist 权限描述、LaunchScreen、DeviceVault 或 BackupDestination 来规避本阶段工作。
5. Flutter 共享 UI 和业务层保持平台无关、可复用。Android 特定代码应放在合理的平台抽象后，不得把 Android 专属实现硬编码进共享 Widget。
6. 若新增/升级 Flutter 插件会自动影响 iOS 工程，只允许必要且可解释的最小变更；将 iOS 后续验证列入 IOS-P2，不得宣称已在 iOS 上工作。
7. Android 上必须完成真实功能。原型中的认证、通知、备份、文件操作模拟不能作为生产实现。
8. Android 阶段结果统一输出到仓库 `docs/ui-reference/qa-results/android/`。

### Android Gate — 必须全部满足

- [ ] 142 项第一阶段 Android 验收矩阵全部完成；不残留 NOT_STARTED、IN_PROGRESS、FAIL、BLOCKED。
- [ ] 14/14 用户确认截图均有 Android Flutter 实际截图、差异分析和修正记录。
- [ ] 所有补充页面、弹层、失败、空状态和分支均有 Android 证据。
- [ ] M01–M23 共23项动效全部有 Android 触发测试、初态/中间态/终态证据；适用项还须覆盖反向、取消、打断和 Reduced Motion。
- [ ] Android 模拟器验收完成。
- [ ] 至少一台真实 Android 设备验收完成，记录型号、Android/API版本、分辨率/逻辑尺寸、刷新率（可获取时）及权限状态。
- [ ] Android 原生认证、通知、相册/照片、文件选择、系统分享、保存相册、应用后台自动锁定与切换器隐私保护均有真机证据。
- [ ] 现有和新增测试执行结果、失败日志、迁移/备份报告齐全；没有删除或弱化原测试来换取通过。
- [ ] 视觉报告、动效报告、测试报告、迁移报告、差异/阻塞清单齐全。
- [ ] 所有 iOS 第二阶段条目保持 DEFERRED，不得计入 Android 失败数或通过数。

允许状态例外：`NATIVE_DIFFERENCE` 只用于 Android 系统原生 UI 无法像 HTML 一样控制的外观差异，必须保留功能验收证据；`NOT_APPLICABLE` 必须写明经证实的理由。两者均不能用来掩盖未实现功能。

**Android Gate 通过 ≠ 用户已签收。** Codex 完成报告后必须停止，交给用户检查。没有用户明确确认，不得开始 iOS 阶段。

## 2. 第二阶段：Phase 2 — iOS（当前延期）

### 启动条件

只有同时满足以下条件才可启动：

1. Android Gate 全部满足。
2. `docs/ui-reference/qa-results/android/` 中的证据和报告已交付。
3. 用户明确回复确认 Android 验收通过，并授权开始 iOS 阶段。

Codex 不得根据自己的总结、测试绿灯或“看起来差不多”自行触发第二阶段。

### 第二阶段工作范围

- 复用第一阶段已确认的 Flutter 共享 UI，不重新设计、不随意改变已签收的视觉规范。
- 检查 iPhone 各尺寸布局、安全区域、SF/苹方中文字体回退、Dynamic Type 和系统状态栏。
- 实现并验收 iOS 原生 Face ID/Touch ID、照片/PhotoKit、文件 provider、通知、share sheet、相册写入、后台锁定与切换器隐私保护。
- 验收 iOS 手势返回、键盘、Home Indicator、VoiceOver、Reduced Motion、浅深色模式。
- 运行 iOS Simulator 与真实 iPhone 设备测试，完成 iOS 动效和性能证据。
- 完成 Android↔iOS `.remember` 加密备份双向导入/导出兼容性测试。
- 所有第二阶段报告写入 `docs/ui-reference/qa-results/ios/`，并更新 IOS-P2 条目状态。

第二阶段开始时应先重新检查当前 iOS 工程、插件配置和 Android 阶段共享代码变更；不得假定 iOS 工程未受依赖升级影响，也不得未经检查就宣称兼容。

## 3. 验收状态定义

| 状态 | 含义 | Android 阶段 | iOS 阶段 |
|---|---|---|---|
| NOT_STARTED | 尚未开始 | 可用 | 启动后可用 |
| IN_PROGRESS | 正在实施/验证 | 可用 | 启动后可用 |
| PASS | 有完整证据且通过 | 可用 | 启动后可用 |
| FAIL | 实际执行失败 | 可用 | 启动后可用 |
| BLOCKED | 因环境/权限等无法继续 | 真实阻塞才可用 | 启动后真实阻塞才可用 |
| NATIVE_DIFFERENCE | 系统 UI 合理差异，功能仍通过 | 有理由与证据才可用 | 启动后有理由与证据才可用 |
| NOT_APPLICABLE | 经证据证明不适用 | 有理由才可用 | 启动后有理由才可用 |
| DEFERRED | 明确延期，尚未验收 | 不得用于 Android 条目 | Android 阶段的所有 IOS-P2 条目必须保持此状态 |

`DEFERRED` 不是 PASS、FAIL 或 BLOCKED。不得把延期的 iOS 项目写成“iOS 已兼容”“iOS 已完成”或“跨平台全部通过”。

## 4. Codex 每阶段停机规则

- Android Gate 未通过：继续处理 Android 未完成项，不开始 iOS。
- Android Gate 已满足但用户未签收：输出 Android 验收候选报告并停止，等待用户确认。
- 用户签收 Android 并授权 iOS：才开始 Phase 2。
- iOS 阶段完成后，分别报告 Android 与 iOS 证据；不得用一个平台的结果替代另一个平台。
