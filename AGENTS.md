## Agent skills

### Issue tracker

创建或读取任务与规格时，使用 `Ppxh123/Remember` 的 GitHub Issues。见 `docs/agents/issue-tracker.md`。

### Triage labels

分诊 Issue 时，按英文角色查找对应的中文标签。见 `docs/agents/triage-labels.md`。

### Domain docs

探索领域概念或架构决策前，按单上下文布局读取相关文档。见 `docs/agents/domain.md`。


## UI 与动效重构

在修改、评审或验收 UI 重构前，读取 [任务 #16](https://github.com/Ppxh123/Remember/issues/16) 和 [当前任务要求](docs/ui-reference/START_CODEX.txt)，再按 [阶段门禁](docs/ui-reference/PHASE_GATES.md) 与 [实施说明](docs/ui-reference/CODEX_TASK.md) 执行。以下路径均从仓库根目录解析。

- 复刻布局、样式和页面状态时，查 [原型 HTML](docs/ui-reference/reference/remember_apple_typography_refined.html)、[确认图](docs/ui-reference/reference/user-approved/)、[设计系统](docs/ui-reference/spec/DESIGN_SYSTEM.md) 和 [页面契约](docs/ui-reference/spec/SCREEN_CONTRACTS.md)。
- 实现或评审动画、转场和手势时，查 [M01–M23 动效契约](docs/ui-reference/spec/MOTION_CONTRACTS.md)。逐项核对触发、时长、曲线和结束状态，并验证适用的反向、取消、打断和减少动态效果。正常速度的录屏或带时间戳的过程帧与定时断言共同支撑验收。
- 执行验收时，按 [验证协议](docs/ui-reference/qa/VERIFICATION_PROTOCOL.md) 和 [原始清单](docs/ui-reference/qa/ACCEPTANCE_MATRIX.tsv) 核对 [当前覆盖矩阵](docs/ui-reference/qa-results/android/coverage.tsv)，把结果及证据更新到 [Android 验收目录](docs/ui-reference/qa-results/android/)。按模拟器和真机分别记录混合条目的结果，继续完成模拟器可执行项。iOS 验收按 UI 重构的阶段门禁安排。
- 接手验收时，从 [动效报告](docs/ui-reference/qa-results/android/motion-report.md)、[视觉报告](docs/ui-reference/qa-results/android/visual-report.md) 和 [测试报告](docs/ui-reference/qa-results/android/test-report.md) 定位已有证据。Android 回归入口是 [集成测试](integration_test/android_ui_acceptance.dart)，逐帧断言见 [动效测试](test/remember_motion_test.dart)。
- 在保留用户数据的模拟器上跑集成测试时，`flutter test` 使用 `--no-uninstall`，`flutter drive` 使用 `--keep-app-running`。测试记录写入独立数据库。

## Issue 交付

Android 首版阶段逐票完成自动化检查、Android 模拟器验收和评审。Android 首版完成后手动运行 iPhone Simulator 工作流，iOS 待验清单见 GitHub Issue #15。

每完成一个 Issue，先向用户汇报改动、验证结果和推送目标，再为该 Issue 创建一个 Git 提交并推送。
