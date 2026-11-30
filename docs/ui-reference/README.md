# Remember / 莫忘 — Codex UI 重构交接包

本包包含最终确认的 UI 原型、页面截图、用户参考截图、原项目 UI 路径索引，以及可直接交给 Codex 执行的工程任务说明。

## 使用方法

1. 在 Codex 中打开本地 `Ppxh123/Remember` 仓库。
2. 将本目录解压到仓库 `docs/` 下，建议目录名为 `docs/ui-reference/`（最终路径应为 `docs/ui-reference/CODEX_TASK.md`）。
3. 向 Codex 发送：

   > 请先完整阅读 `docs/ui-reference/CODEX_TASK.md`，并按其中的要求在当前 Remember 仓库实施 Flutter UI 重构。设计已经确认，不需要重新进行设计访谈。先审查仓库与现有测试，再按阶段落地，保留所有业务、安全、存储和平台能力。

4. 确保 Codex 能读取 `reference/` 下的 HTML 和 PNG 文件。HTML 可在浏览器中单独打开作为交互原型。

## 文件说明

- `CODEX_TASK.md`：完整实施任务、已确认的设计决策、工程约束、阶段和验收标准。
- `UI.txt`：用户提供的原项目 UI 文件路径清单。
- `reference/remember_apple_typography_refined.html`：最终认可的单文件 HTML 交互原型。
- `reference/previews/`：该最终原型的页面效果截图。
- `reference/user-screenshots/`：用户提供的原始页面参考截图。日期旧截图的重点卡片仍是左对齐，最终应以 HTML 中居中版本为准。

注意：本包只提供设计参考和任务说明，不包含 Flutter 源码，也不会自动修改 GitHub 仓库。
