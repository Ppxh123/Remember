# 莫忘 UI 重构 · Android 阶段交付记录

## Android 模拟器交付

模拟器范围验收已完成，可以安装 APK 开始真机检查。142 项 Android 矩阵中 134 项通过、7 项等待实体设备、1 项接续 Issue 正式交付流程。iOS 的 14 项保留 DEFERRED。Android 总验收仍需真机和用户签收。[验收矩阵](coverage.tsv) · [真机操作清单](device-checklist.md)

- APK 文件为 `build/app/outputs/flutter-apk/remember-android-0.1.0-build1.apk`。版本 `0.1.0+1`，SHA-256 `2ec35423b707593f6feca971b1cb1b8cfa6506f5674a526320ade6d74f5f510a`。已在隔离 API 36 模拟器安装、取回并校验同一文件，经正常入口冷启和关键路径回归。[安装记录](logs/android-goal-handoff-apk.txt)
- 49 项单元和组件测试、静态分析均通过。14 张确认图及 50 张补充原型图都有对应 Android 证据；主题双向切换、途中反切、25 张深色补拍及 API 28 原生相册写入的拒绝与授权也已记录。[测试报告](test-report.md) · [确认图](visual-comparison-current.jpg) · [50 张索引](supplemental-visual-index.md)
- #16 保持开放。整票完成后的汇报、提交和推送按 AGENTS.md 执行，分支计划推送至 `origin/redesing-ui2`。[Issue 与交付检查](logs/android-goal-issue-delivery-boundary.txt)

工作位于 `redesing-ui2`，基线 `af4631c`，对应仓库 Issue #16。

## 本阶段源码

- 四个主入口为日期、物品、保险箱、设置。增加浅色、深色、跟随系统主题、悬浮导航、滚动紧凑标题和共用底部弹层。
- 日期模块增加重点倒计时、搜索与分组、置顶和排序、详情、编辑、删除、生日信息、公农历选择和表单提醒。日期分享页面可配置背景、标识和三种 PNG 比例。Android 使用系统分享面板和 MediaStore 写入相册。
- 物品模块增加可持久化的网格或列表、到期筛选、照片轮播和放大、记录编辑与删除。继续使用原照片分片及到期提醒服务。
- 保险箱沿用设备认证和密文存储。增加列表搜索、凭据详情、编辑删除和带敏感标记的 Android 剪贴板。离开或后台关闭会话并移除明文。
- 设置含应用外观、时区、预警、设备身份保护、关于和启动预览。备份分为管理、导出、恢复，并继续执行文件校验、替换确认和事务恢复。

## 证据与门禁

- [验收矩阵](coverage.tsv) 覆盖原始 142 项 Android 检查和 14 项 iOS 延期检查。
- [视觉对照](visual-report.md) 对应 14 张用户确认图。认证后的帧使用虚构记录和测试通道。
- [动效记录](motion-report.md) 及 [验证记录](test-report.md) 区分已执行的检查与仍缺证据的部分。
- [存储与备份](migration-report.md) 说明新增本机偏好的默认值、置顶和恢复策略。

用户暂时没有可用 Android 真机。原生认证成功与取消、应用切换器、敏感剪贴板、相机与相册权限、真实文件选择和硬件触觉、真机 Profile 等需要专项证据。额外状态与动效的证据也未齐。Android Gate 未通过，Issue #16 保持开放，当前改动留在本机工作树。iOS 验收统一延期。

首轮集成测试使用了 Flutter 默认的结束后卸载选项，模拟器上原调试包被卸载。卸载前没有检查该包是否保留本机记录，原数据状态无法确认。之后用 `--no-uninstall` 或 `--keep-app-running` 保留已安装的测试包，最后以覆盖安装的方式装回生产入口的调试 APK。

## 模拟器目标阶段

已有证据继续保留。新增有导航图标线宽、筛选空态、偏好异常提示、开关、长按与边缘滚动、共享按压反馈、弹层手势、密码揭示和分享标识的实现或定向验证。系统文件选择器已完成 API 36 导出、取消、选择与恢复链路。覆盖矩阵继续区分已有组件或模拟器证据与待补分支，Android 模拟器全量验收仍在进行。[动效](motion-report.md) · [回归与原生证据](test-report.md) · [真机验收清单](device-checklist.md)

置顶跨进程和 Android 原生分享接收端验收已补。根据补充图修正空日期、空物品、日期排序、时区和预警弹层、设备保护、关于、启动预览。报告新增 23 个补充状态截图，覆盖日期搜索、日历和历法、物品列表和照片、到期、设置及空态。[补充视觉对照](visual-report.md)

新增弹层实速录屏、日期三种排序、筛选与搜索时的置顶保护、全部过去、读取重试、旧库界面默认值及 Android 系统深色跟随证据。模拟器已恢复到正常入口 APK，仍以覆盖矩阵跟踪剩余验收。[测试报告](test-report.md) · [验收矩阵](coverage.tsv)

新增模拟器原生保险箱测试。原 AVD 验证无设备锁提示，隔离 AVD 验证 PIN 成功、失败、取消、加密存储、后台和切换器防泄露、原生复制及敏感标记。深色保险箱的截图使用虚构凭据和内存通道替身。实体 Android 的认证、剪贴板和切换器复测已保留在真机清单。[测试报告](test-report.md) · [真机清单](device-checklist.md)

保险箱长口令在 2 倍字体下可滚动，返回后默认遮蔽，现代 Android 的迟到认证结果已经修正。提醒弹层顶部提交、预设与自定义已验，排程失败的旧规则得到恢复。Android 原生计划验证草稿提交、日期编辑重排、取消删除保留与确认删除撤销。[测试报告](test-report.md)

分享卡片追加真实系统选图、离线生成及三尺寸逐像素校验，补齐背景选中语义和过渡。测试覆盖输出期间禁止重复、取消、权限或保存异常恢复、原生分享过期文件清理。旧版 Android 相册真实权限继续单列。[测试报告](test-report.md)

备份部分补齐独立认证及恢复后重新加密、损坏和错误口令、取消及先导出后再确认、列表与时区刷新。实际 Android 文件选择器的历史证据保留，另从正常入口验证损坏文件反馈。[测试报告](test-report.md)

物品首页补齐损坏照片的重试入口和六条模拟器验收。使用独立数据库确认网格与列表尺寸、五种到期状态、预警不改已排提醒、搜索与筛选联动及空结果。已有空库、偏好持久化与原生通知证据继续使用。[验收矩阵](coverage.tsv) · [测试报告](test-report.md)

物品首页阶段正常入口 APK 已记录主机与安装文件的哈希，并从正常入口进入物品页。[物品阶段构建与安装记录](logs/android-goal-item-list-normal-entry.txt)

动效阶段补齐日期和物品的局部增删、日期筛选空态、物品网格与列表双向切换。新增原速录屏、物品长列表滚动偏移、系统减少动态和真实 Android 通知撤销证据。四页紧凑标题、小屏底栏和设置写入失败提示也已接受专项模拟器验证。142 项 Android 矩阵为 77 项通过、58 项进行中、7 项阻塞，iOS 的 14 项继续延期。[动效报告](motion-report.md) · [验收矩阵](coverage.tsv)

提醒时间增加 24 小时时分滚轮并保留键盘输入。公历七列、闰日、切月位移和手势取消已验证，系统减少动态下月历与提醒轮均可工作。142 项 Android 矩阵当前为 80 项通过、55 项进行中、7 项阻塞。[验收矩阵](coverage.tsv) · [测试记录](test-report.md)

日期详情补齐独立状态、居中倒计时、农历原始日期和信息分组。日期、提醒和分享快捷入口经过定向验证。修复长列表在进入子页后偏移跳动 92 dp 的问题。142 项 Android 矩阵为 86 项通过、49 项进行中、7 项阻塞。[验收矩阵](coverage.tsv) · [测试记录](test-report.md)

物品编辑改为横向照片条，移除触区 48 dp。独立 SQLite 核对保存失败保留草稿、重试保留照片顺序和购入日、再次编辑取消保留原记录。到期推算及非法或取消分支取得模拟器证据。142 项 Android 矩阵为 94 项通过、41 项进行中、7 项阻塞。[验收矩阵](coverage.tsv) · [测试记录](test-report.md)

筛选文字和单选勾补齐过渡，系统减少动态时直接切换。设置首页显示安装包版本，正常入口实测系统浅深色下的状态栏与手势横条。142 项 Android 矩阵为 99 项通过、36 项进行中、7 项阻塞。[验收矩阵](coverage.tsv) · [动效](motion-report.md)

日期首页补齐北京时区跨日、重点卡选取、搜索清空、默认置顶顺序和取消置顶后冷启回读。142 项 Android 矩阵为 106 项通过、29 项进行中、7 项阻塞。[验收矩阵](coverage.tsv) · [测试记录](test-report.md)

导航专项补齐四项等宽、快速重定向、Tab 和表单入场返回、手势与三键安全区及减少动态。142 项 Android 矩阵为 110 项通过、25 项进行中、7 项阻塞。[验收矩阵](coverage.tsv) · [动效](motion-report.md)

日期新建表单补验了真正起拖后的预测返回取消。后台日期页在手势中露出，继续退回边缘后恢复当前表单、保留草稿，底栏维持隐藏。保险箱的内联详情与编辑仍有独立导航缺口，相关矩阵项继续跟踪。[过程帧](screenshots/M03-date-predictive-progress.png) · [断言](logs/android-goal-predictive-date-cancel.txt)

保险箱改用可跟手的页面路由。API 36 实测凭据编辑预测返回的在途和取消，平台通道定时验证提交从当前位置继续、详情手势途中锁定会清除子页和手势。受影响的保险箱功能回归通过。142 项 Android 矩阵当前为 111 项通过、24 项进行中、7 项阻塞。[验收矩阵](coverage.tsv) · [过程帧](screenshots/M03-vault-predictive-progress.png) · [回归](logs/android-goal-vault-navigation-affected.txt)

保险箱预测返回阶段的正常入口 APK 已在隔离 API 36 覆盖安装校验。冷启动后用系统边缘手势从日期表单返回首页，确认四个标签恢复。[构建和安装](logs/android-goal-vault-predictive-stage-apk.txt)

系统减少动态时的保险箱预测返回、物品详情同时有两种日期及均无日期的分支已验收。142 项 Android 矩阵当前为 113 项通过、22 项进行中、7 项阻塞。专项完成后恢复系统过渡设置和同一正常入口 APK。[覆盖矩阵](coverage.tsv) · [减少动态](logs/android-goal-vault-predictive-reduced.txt) · [物品详情](logs/android-goal-item-detail-fallbacks.txt)

随后补齐置顶拖拽的相邻卡片让位、减少动态下的排序、物品表单的两次系统返回，以及日期表单的非法日期与保存失败分支。Android 矩阵现为 116 项通过、19 项进行中、7 项阻塞。[置顶证据](logs/android-goal-pins-gap.txt) · [返回证据](logs/android-goal-item-keyboard-system-back.txt) · [日期保存证据](logs/android-goal-date-form-errors.txt)

补验改期和提醒跨进程恢复、时区与物品列表的首读失败重试。修正保险箱锁面板和凭据详情后按确认图核对。Android 矩阵现为 120 项通过、15 项进行中、7 项阻塞。[跨进程](logs/android-goal-date-reminder-restart.txt) · [读取重试](logs/android-goal-home-load-retry.txt) · [视觉对照](visual-report.md)

保险箱布局阶段的正常入口 APK 已在隔离 API 36 模拟器安装核对。冷启后从更新后的保险箱锁页实际进入系统认证，取消恢复锁定页和验证入口。[构建和安装](logs/android-goal-vault-layout-stage.txt)

物品照片选择已经区分相机权限拒绝、相机不可用和文件读取失败。全屏照片在源照片已经滚出视口时原位淡出，源照片可见时保留共享元素。Android 矩阵现为 122 项通过、13 项进行中、7 项阻塞。[权限与读取](logs/android-goal-item-photo-errors.txt) · [无源淡出](logs/android-goal-photo-hidden-source.txt)

照片阶段的正常入口 APK 已在隔离 API 36 模拟器覆盖安装并按哈希核对。冷启动后打开物品照片来源弹层，两次系统返回分别回到表单和选中的物品标签。[构建和安装](logs/android-goal-photo-stage-apk.txt)

完成 14 张确认图的更新对照、保留原用例并检查当前 Flutter 静态分析与 45 项组件和单元测试。修复保险箱退到后台时锁定页迟一帧出现的回归。Android 矩阵现为 124 项通过、11 项进行中、7 项阻塞。[14 张对照](visual-comparison-current.jpg) · [静态及组件](logs/android-goal-current-analysis-unit-widget.txt) · [锁定首帧](logs/android-goal-vault-lock-first-frame.txt)

保险箱锁定首帧阶段使用的正常入口 APK 为 `0.1.0+1`。隔离 API 36 模拟器覆盖安装并核对基包哈希，冷启动进入正常保险箱，系统认证取消后回到选中的锁定页。[构建和安装](logs/android-goal-lock-first-frame-stage-apk.txt)

随后补齐普通按钮按压、主要控件的触区与焦点、系统启动和恢复。Android 矩阵现为 127 项通过、8 项进行中、7 项阻塞。沿用同一正常入口 APK，验证完成后恢复模拟器原过渡比例。[按压](logs/android-goal-form-press.txt) · [语义](logs/android-goal-form-focus-semantics.txt) · [系统启动](logs/android-goal-startup-system-recovery.txt)

补齐保险箱解锁入场与中途上锁、共享浅深色令牌，以及系统减少动态下的原生认证成功。Android 矩阵现为 130 项通过、5 项进行中、7 项阻塞。新增验证沿用同一正常入口 APK，原模拟器保持原锁屏配置。[解锁入场](logs/android-goal-vault-unlock-motion.txt) · [主题令牌](logs/android-goal-theme-tokens.txt) · [减少动态原生认证](logs/android-goal-vault-reduced-native-success.txt)

