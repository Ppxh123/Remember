# 验收执行协议 · 第一阶段仅 Android，必须产生真实证据

## 0. 阶段范围（强制）

本协议当前只规定第一阶段 Android 验收。Android 模拟器与真实 Android 设备均须提供证据。当前不运行 iOS Simulator、不做 iOS 真机测试、不输出 iOS PASS；所有 `IOS-P2-*` 矩阵行保持 `DEFERRED`。`ios/` 工程及原生文件必须保留。只有 Android Gate 通过且用户明确签收后，才另行启动 iOS 验收，并建立 `docs/ui-reference/qa-results/ios/` 报告。

第一阶段证据路径：`docs/ui-reference/qa-results/android/`。不得将 HTML 浏览器截图或 HTML motion frames 当成 Android Flutter 验收证据。

## 1. 数据基线（测试专用，不能进入生产）

为了避免把真实日期/账号差异误判为视觉差异，固定测试时钟为北京时间 2026-11-30，主题浅色、系统字体缩放1.0、默认预警7天。原型 `state` 为参考 fixture，实际 Flutter 通过已有依赖注入、测试仓库或独立测试数据库建立，不得写入用户正式数据库。用领域服务计算真实日期，原型部分示例农历换算/年龄只是演示，不因截图而伪造业务结果。

日期 fixture：妈妈的生日（原始公历1980-12-12，目标2026-12-12，12天，提前3天09:00提醒，置顶）；2027 元旦（2027-01-01，32天，置顶）；期末考试（2026-12-20，20天）；我们的纪念日（原始2024-01-15，下一次2027-01-15，46天）；爷爷的生日（农历1950正月初三，使用实际服务计算目标）；搬家那天（2026-11-18，已过12天）。置顶初始为妈妈、元旦；已过去折叠。应用时区北京时间。物品 fixture：胶片相机（购入2026-08-12，无到期，多图）、护肤精华（购入2026-09-20，到期2026-12-05，5天警告）、无线耳机（购入2026-03-10，无到期）、咖啡豆（购入2026-10-16，到期2026-11-27，过期3天）、机械键盘（购入2026-07-08，无图无到期）。照片可使用原型 `art` SVG 测试图或等效的本地测试图；不能在真实无照片状态伪装成有物品照片。凭据使用原型虚构服务 GitHub/QQ/邮箱及 demo@example.com、123456789、hello@example.com；测试密码只能虚构，所有截图默认遮蔽。恢复与导出使用测试数据与独立测试文件。

## 2. 视觉验收

1. 逐张核对 14 张 `reference/user-approved`，按对应原文件名/编号记录。截图尺寸各不相同（见 manifest），有浏览器外框和截取边界，不能认为统一像素比例。只比较真实内容区域；先对齐可用宽度、安全区、滚动位置、字体缩放和测试数据。补充浏览器截图为414×844 CSS px、DPR2（828×1688像素），可用近似414×844逻辑 dp 的 Flutter 测试 viewport 生成可比较截图。保留原图，不得改变参考图。若模拟器逻辑尺寸不同，记录并依据比例及 token 对齐。
2. 建立基于 Flutter widget/golden、真实 Android 模拟器截图和 Android 真机截图三条路径。Golden 可稳定字体和 fixture，但不能替代运行时/真机验证。第一阶段只比较 Android；Android 系统原生弹窗、相册、文件、认证与系统栏差异单独记录。若 Android 模拟器或真机环境不可用，标 BLOCKED 并保留证据，不得报告通过。iOS 不在本阶段执行。
3. `visual-report.md` 每屏给出 source_ref、actual_screenshot、logical_viewport、devicePixelRatio、font/scale、theme、fixture、核对项、偏差、修正前后文件。建议同 viewport 下几何目标：主要 margin/卡片/导航边界在约2dp范围内；颜色实测相同 token（玻璃/阴影混合后允许合理差异）；行高/文字基线约2dp范围；字重目测+style 值双重核对。若平台字体、安全区、布局自适应导致差异，说明原因并截图，不可强扭曲字体或遮挡信息。不要使用单一 SSIM 阈值把系统字体差异或真实业务差异误判为失败；可对比叠加图、关键元素矩形与局部图。
4. 必测：浅色、深色、系统主题切换；宽度320/360/390/414或实际近似尺寸；字体放大1.3及2.0（或平台可用级别），键盘、长名称、长密码遮蔽/长账号、长备份文件名、三位数及更大倒计时、无图、空列表、筛选空、加载失败、网络关闭。确保无 overflow 黄黑条、内容截断、错误 safe area 或不可点击的按钮。截图中 demo-only 行应删除；空出的空间是合理生产差异。实际用户截图的卡片阴影很轻，不得用明显深色投影或硬分隔。

## 3. 动效证据（独立于静态截图）

每个 M01–M23 对应一行 motion-report。记录组件及测试名称、实际 duration/curve、触发、初态/至少一个中间态/终态、反向/取消、快速打断、reduced motion。使用 `tester.pump(Duration(milliseconds: ...))` 而非仅 `pumpAndSettle()`；直接断言滑块位置、Transform、opacity、颜色、尺寸或 ScrollController 值。录屏可用平台工具；若无法录屏，至少输出带时间标记的序列截图及断言。`reference/motion-frames/` 如存在，仅是 HTML 参考，不能当作 Flutter 已实现动效的证据。

关键顺序：Tab 0→3→1，进入详情返回，滚动>75/回顶部；打开、拖动、取消、关闭 sheet；按钮按下/松开；日期类型与历法切换；开启关闭提醒；展开过去、置顶拖拽并重启；网格切换、照片滑动、Hero全屏缩放与返回；保险箱安全锁定；主题变换；分享比例/背景/logo；Toast。所有动效用统一 tokens，真实业务失败应给正确状态反馈，不用动画延迟数据。

性能在 profile 模式测关键动画 frame timings，记录设备和刷新率、采样范围、build/raster 超预算帧；60Hz预算约16.7ms，120Hz约8.3ms。修复可重复卡顿，不得凭感觉宣称恒定帧率。系统权限/生物识别由真实设备测试，测试 doubles 只能存在于测试环境。

## 4. 测试执行

先 `flutter pub get`、`flutter analyze`、`flutter test`；运行仓库实际已有的 integration_test（历史包括 date_persistence、annual_dates、lunar_dates、annual_reminders、items、item_expiry、item_reminders、native_reminder、backup_format、backup_portability、backup_replace、backup_restore；以当前文件为准）。第一阶段按 `AGENTS.md` 使用 Android 模拟器 workflow，并在真实 Android 设备上完成系统认证、通知、相册、文件、分享、生命周期和性能验收。**不要运行 iPhone Simulator workflow，不要把 iOS 未执行标成 BLOCKED；iOS 项目统一标记 DEFERRED。** 现有 #15 可作为历史平台验收参考，不等于本次重构已验证。记录命令、exit code、测试名称、实际运行数量、失败日志；不能跳过原断言、删除测试或伪造结果。因 UI 变更更新 finder 时保持原行为断言，并补新行为测试。对于不可用真机、系统许可、构建依赖或 CI，区分“未执行”与“执行失败”，记录环境和可复现步骤。

新增 Android 阶段测试至少覆盖：持久化置顶及顺序、筛选/排序、详情与回退、年度日期和时区、创建编辑删除提醒同步、保质期及提醒清除、多照片、网格列表偏好、真实身份认证成功取消失败及锁定/后台保护、敏感剪贴板、恢复校验错误和回滚、旧 schema/旧备份迁移、主题和预警持久化、PNG实际比例及内容、Android 真实分享和相册权限/失败。iOS 原生认证、PhotoKit、iOS 文件 provider、iOS share sheet、iOS 通知和 iOS 生命周期检查全部留在第二阶段。不得因新增 UI 功能更改原有安全测试含义。重复操作、异步回调、未完成表单、恢复中断以及权限拒绝都必须验证。

## 5. 硬性验收门槛

`ACCEPTANCE_MATRIX.tsv` 中142项 Android 阶段行初始化 NOT_STARTED；复制到 `docs/ui-reference/qa-results/android/coverage.tsv` 并补充实际代码、测试、证据、状态、偏差。14项 `IOS-P2-*` 行保持 DEFERRED，不能计入 Android 通过率。PASS 必须可追溯 Android 证据。NATIVE_DIFFERENCE 仅用于不可强改的 Android 系统 UI（真实认证/系统 picker/权限/分享等），仍需验证功能；NOT_APPLICABLE 必须有明确理由。Android 阶段未通过、未执行或 BLOCKED 不得报 Android Gate 通过。按各阶段逐步修复差异，最终交付可运行 Flutter 源码、测试和证据。不要再用“视觉大体一致”的总结取代逐项检查。


## 6. Android Gate 与 iOS 延期

- Android Gate 以 `PHASE_GATES.md` 为唯一门禁依据。Android 的142项矩阵检查必须全部完成；允许有理由充分且功能已验证的 NATIVE_DIFFERENCE / NOT_APPLICABLE，不能残留 NOT_STARTED、IN_PROGRESS、FAIL 或 BLOCKED。
- 必须有 Android 模拟器和至少一台真实 Android 设备的证据；M01–M23 必须逐项有 Android 过程证据与测试断言。
- `IOS-P2-*` 的14项检查保持 DEFERRED。DEFERRED 表示主动延期，不表示通过、失败或环境阻塞。
- Android 报告完成后，停止在 Android Gate，等待用户明确签收。未获用户授权，不得开始 iOS 适配或验收。
