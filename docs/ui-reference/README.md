# Remember UI · Android-first Codex 交付包 · 2026-12-01

这是独立的 Android-first 新交付版本，**之前的交接包与旧任务书作废**。目标仓库 `https://github.com/Ppxh123/Remember`。

## 两阶段制度（必须遵守）

1. **第一阶段：Android 完整重构与验收。** 当前所有页面、真实交互、23 项动效、视觉对照、Android 原生能力和测试都以 Android 为唯一验收目标。必须覆盖 Android 模拟器和真实 Android 设备。
2. **第二阶段：iOS 适配与验收。** 只有第一阶段全部硬性项目通过、完整报告交给用户，并获得用户明确确认后才启动。不得自动并行进行 iOS 验收。

第一阶段不运行 iOS Simulator、不做 iOS 真机验收、不生成 iOS PASS 结论。`ios/` 工程及其原生代码、签名、权限和资源必须保留；共享 Flutter UI 保持平台无关。所有 iOS 验收条目以 `DEFERRED` 保留，不计入 Android 阶段失败，也不计为通过。

## 使用方法（Windows / macOS / Linux）

1. 解压 ZIP。里面只有一个 `ui-reference/` 目录。将整个目录放到 **Remember Flutter 仓库根目录的 `docs/` 下**，最终路径为 `Remember/docs/ui-reference/CODEX_TASK.md`。不要只复制任务书或单张截图。
2. 在 Codex 中打开 Remember 仓库根目录（含 `pubspec.yaml`、`lib/`、`AGENTS.md`）。如果本地项目目录已删除，先重新获取正确 Git 仓库基线；勿把交接文件当成应用源码。
3. 先读 `PHASE_GATES.md`，再把 `START_CODEX.txt` 全文复制给 Codex。它会读取完整任务书及子规范、HTML 和截图，然后按 Android 阶段实施。若 Codex 没有截图/设备权限，要求记录阻塞，不能自行宣称已通过。
4. Android 阶段证据统一放在仓库内 `docs/ui-reference/qa-results/android/`。检查真实 Flutter 截图、动效过程证据、测试输出和逐项矩阵，不要仅接受任务总结。
5. Android 验收完成后，先由你审阅报告并明确确认。只有确认后，才把第二阶段 iOS 指令交给 Codex。

## 文件索引

- `PHASE_GATES.md`：Android → iOS 两阶段门禁、状态定义和用户签收规则。
- `START_CODEX.txt`：本次应直接发送给 Codex 的完整启动指令。
- `CODEX_TASK.md`：总执行指令、设计约束、Android 实施阶段、业务安全及交付要求。
- `spec/DESIGN_SYSTEM.md`：最终 CSS 级联、颜色、字体、混合字重、尺寸、组件、适配。
- `spec/SCREEN_CONTRACTS.md`：完整逐屏契约（含细节页、表单、弹层、失败、空态、平台例外）。当前先在 Android 实现/验收，iOS 后续复用并适配。
- `spec/MOTION_CONTRACTS.md`：23 项动效契约；第一阶段全部在 Android 验收。
- `spec/computed-style-reference.json`：Chromium/Linux 414×844 CSS viewport 的生效样式；不是 Flutter 测试。
- `spec/HTML_ACTION_INDEX.tsv`：原型事件索引，帮助排查遗漏；生产删除模拟/测试专用动作。
- `qa/ACCEPTANCE_MATRIX.tsv`：142 项 Android 阶段检查 + 14 项 iOS 第二阶段延期检查。初始 Android 状态为 NOT_STARTED；iOS 条目为 DEFERRED。
- `qa/VERIFICATION_PROTOCOL.md`：Android 阶段截图、动效、测试和回归证据协议。
- `reference/user-approved/`：用户本次上传的14张最终截图，原图保留；对应原文件名见 `spec/user-approved-manifest.json`。
- `reference/prototype-captures/`：直接运行最终 HTML 生成的50张额外状态截图；不代表用户逐张批准，不是 Flutter 实现图；清单见 `spec/capture-manifest.json`。
- `reference/remember_apple_typography_refined.html`：最终交互原型原件（单文件）。
- `reference/original-references/`：初始项目和分享参考，不用于覆盖最终设计。
- `UI.txt`：原项目 UI 路径说明。

注意：HTML 演示认证/通知/备份等原生能力不是正式实现；示例图、账号、数据、模拟按钮和启动 Emoji 禁止进入生产。旧设计作废不等于擅自删除 Git 数据、业务逻辑或现有用户记录。新包本身不包含 Flutter 代码改动，不声称已完成 Flutter 实现或 Android 真机测试。

补充：`reference/motion-frames/` 含直接采样 HTML CSS transition/keyframe 的5组时间序列（导航滑块、导航隐藏、抽屉、主题、页面进入），不是 Flutter 动效测试。`README.json` 记录实际采样时间和浏览器动画属性。
