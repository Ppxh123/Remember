# Android 验证记录

测试设备是 Pixel 7 AVD，Android API 36，1080 × 2400，420 dpi。自动化使用独立测试数据库和固定时钟。保险箱截图使用虚构凭据和测试认证通道。通知原生回归在该 AVD 授予通知权限后执行。

| 检查 | 结果和证据 |
| --- | --- |
| 官方源锁文件校验 | 用隔离目录和官方包缓存运行 `flutter pub get --offline --enforce-lockfile`，通过。[日志](logs/dependency-lock.txt) |
| 静态检查 | 当前 `flutter analyze --no-pub` 无问题。[当前日志](logs/android-goal-current-analysis-unit-widget.txt) · [初次日志](logs/static-analysis.txt) |
| 单元和组件测试 | 当前 `flutter test --no-pub --reporter expanded` 通过 45 项，包含窄屏字体、减少动态效果和锁定首帧。[当前日志](logs/android-goal-current-analysis-unit-widget.txt) · [初次日志](logs/unit-and-widget.txt) |
| Android 业务回归 | `integration_test/android_ui_acceptance.dart` 的业务用例覆盖日期、农历、物品、照片字节、到期、备份回滚、真实通知调度和送达。11 项业务回归均取得通过结果。合并运行中 10 项通过，到期提醒退出断言等待异步保存状态提交后单独复测通过。[合并运行](logs/android-regression.txt) · [到期提醒复测](logs/android-item-reminders-retest.txt) |
| Android 界面与动效 | 界面与动效两项测试通过。[运行日志](logs/android-visual-and-motion.txt)。14 张确认图均有 Flutter 模拟器截图。共享组件的滑块、弹层和主题有过程帧，测试以降速采样。[视觉对照](visual-report.md) · [动效](motion-report.md) |
| Android 跨进程持久化 | 公历年度日期、农历日期、物品照片、到期状态 4 项均在新进程读取先前阶段的独立数据库并通过。[日志](logs/android-persistence-restart.txt) |
| 原生相册 | 模拟器经 MediaStore 写入 PNG，取回文件并验证为 1080 × 1920。应用另以导出字节断言了三种输出尺寸。[PNG](share-output-1080x1920.png) |

加密测试覆盖错误口令、篡改及截断、空设备恢复和替换事务回滚。原生照片选择、文件选择取消、真实保险箱验证、敏感剪贴板、系统分享的成功与取消还需要专项设备证据。完整状态、手势及逐项动画证据按 [验收矩阵](coverage.tsv) 记录。Android 真机暂不可用，iOS 条目全部保留为 DEFERRED。

新版调试 APK 已通过覆盖安装装回模拟器。启动后检查日期、物品、保险箱、设置四个入口，见 [构建与启动日志](logs/android-production-build.txt)。

首次用 `adb am start -W` 等待系统返回启动耗时，工具返回超时。随后 Android UI 层级中已确认四个入口可见，并保存了 [正式入口的启动截图](screenshots/production-startup.png)。该检查仅确认实际画面出现，冷启动耗时仍待专项测量。


## 第二轮动效复刻

- Dart 静态分析无问题。Flutter 单元和组件测试全部通过，共 40 项，其中 17 项属于动效专项。[静态分析](logs/motion-refinement-analysis.txt) · [组件与动效日志](logs/motion-refinement-unit.txt)
- Android 业务组合通过 10 项。到期状态回归的早期断言在界面返回前执行，已核实数据库中两条记录的到期数据，并在等待已保存条目显示后单独复测通过。 [组合日志](logs/motion-refinement-business.txt) · [到期状态复测](logs/motion-refinement-expiry-retest.txt)
- Android 界面和动效两项复测通过。本轮重新生成 14 张确认图对应的截图，并实际录制 22.56 秒的正常速度操作。[模拟器日志](logs/motion-refinement-visual.txt) · [视觉对照](visual-comparison.jpg) · [实速录屏](motion-stage-2-realtime.mp4)
- 新版调试 APK 已覆盖安装并启动。模拟器前台是莫忘的 MainActivity，安装包与构建 APK 的 SHA-256 一致，值为 `d98703fc7e870e1d5439e9dcebd2144c89f8d76036b35073372cc12a5df616f7`。[构建日志](logs/motion-refinement-build.txt)

组件通过和正常速度录屏分别说明可重复的状态变化和实际观察到的操作链。逐项完成度请以动效报告与覆盖矩阵为准。真机证据继续单独跟踪。

## 模拟器目标阶段定向回归

按覆盖矩阵挑选测试。仍适用的设备、录屏、截图和断言继续引用。本轮执行缺少证据的验收分支与改动直接影响的回归路径。组合场景在一次 Android 运行中完成，系统行为才调用系统入口，动效时长、曲线和中间状态按契约选定时断言或过程帧。已有业务、迁移、原生交互各自的独立覆盖继续保留。

### 物品首页边界

- 在 API 36 隔离模拟器上用独立 SQLite，补齐网格几何、列表 56 dp、有效 PNG 与无照片、损坏照片恢复、五种到期标签、搜索与筛选组合。照片重试首跑捕捉到 Flutter 的 `setState` 闭包返回 Future，改为同步丢弃缓存后，布局、重试与搜索断言均完成，证据在通知断言失败前已保存。最后一次只跑通知隔离分支，避免重拍或重复验证已通过的路径。[首跑](logs/android-goal-item-list-boundaries.txt) · [布局、照片与筛选](logs/android-goal-item-list-boundaries-confirmed.txt) · [画面对照](visual-report.md)
- `flutter test --no-pub --no-uninstall -d emulator-5564 --reporter expanded --dart-define=REMEMBER_ITEM_WARNING_ONLY=true integration_test/android_item_list_boundaries_test.dart` 通过。以首页初始化后的计划为基线，设置从 7 天改为 1 天，七天物品退出即将到期集合且改为正常标签，今天到期仍出现。真实数据库中的提醒规则和值未变，交付探针捕捉到零次额外调度。此前实际原生排程证据继续使用。[预警专项](logs/android-goal-item-warning-isolation.txt) · [原生排程](logs/android-goal-reminder-native-regression.txt)

### 筛选、日期空库以及物品布局动效

- 日期和物品筛选断言记录 220 ms 在途透明度、快速切换及最终选择。20 项物品布局的在途高度、快速反向和长滚动断言完成。用例最初挑到已完成的动画帧，改用局部动画状态后继续，布局定时断言输出后测试框架提示 `timeDilation` 尚未复原，已改为在用例结束前恢复。已有原速录像和缓存、照片身份断言继续引用。[筛选](logs/android-goal-result-motion-targeted.txt) · [布局](logs/android-goal-layout-mutation-timing.txt) · [原速录屏](motion-stage-2-realtime.mp4)
- 改动后的日期表单保存和详情删除分别走独立 SQLite，列表等到子页退出再过渡。定向运行 `flutter drive --no-pub --keep-app-running -d emulator-5564 --driver=test_driver/ui_redesign_driver.dart --target=integration_test/android_result_motion_test.dart --dart-define=REMEMBER_CAPTURE_UI=true --dart-define=REMEMBER_DATE_MUTATION_MOTION_ONLY=true` 通过。重点卡片在删除时有退场淡变。调试日志仍记录 IME 和 Impeller 合成消息，后续性能采样另列。[日期专项](logs/android-goal-date-mutation-featured.txt)
- 在隔离 API 36 用真正的系统 `transition_animation_scale=0`，使用 `flutter test --no-pub --no-uninstall -d emulator-5564 --reporter expanded --dart-define=REMEMBER_RESULT_REDUCED_MOTION_ONLY=true integration_test/android_result_motion_test.dart` 通过。日期筛选、物品网格和列表切换均首帧出结果，系统设置随后恢复为 1.0。[真实系统设置](logs/android-goal-result-motion-reduced.txt)

### 日期、物品增删和 Android 通知撤销

- 日期原速模式 `REMEMBER_DATE_MUTATION_MOTION_ONLY=true` 与 `REMEMBER_DATE_MUTATION_RECORD=true` 走新建、删除和空态，验证独立 SQLite 从 0 到 1 再到 0。不重复抽样已有的透明度断言。[Android 运行](logs/android-goal-date-mutation-realtime.txt) · [原速录屏](motion-m09-date-mutation-realtime.mp4)
- 物品原速模式 `REMEMBER_ITEM_MUTATION_RECORD=true` 在隔离 API 36 使用真实 `NotificationDelivery`。先确认此夹具 ID 未占用，使用独立命名空间安排一项原生通知。取消删除仍有记录、照片、规则和该计划。确认删除后逐项检查 SQLite 和 Android 待发送通知均已清理，再保存第一条物品回到列表。第一次原生运行在异步撤销仍进行时就检查页面，修正为等待真实结果。测试后恢复原有通知权限。定时透明度沿用先前用交付探针的独立用例。[原生通过](logs/android-goal-item-mutation-native-confirmed.txt) · [原速录屏](motion-m09-item-mutation-confirmed.mp4) · [定时断言](logs/android-goal-item-mutation-motion.txt)
- `REMEMBER_ITEM_MUTATION_SCROLL_ONLY=true` 使用 32 项长列表并确认第 12 项在紧凑标题下方可点。首次定位对齐到了标题下的遮挡区，修正测试定位后从实际详情删除。列表偏移维持 1050.70 dp，下一项仍可点，数据库剩余 31 项。[长列表专项](logs/android-goal-item-mutation-scroll-confirmed.txt)
- `REMEMBER_ITEM_MUTATION_REDUCED=true` 使用 API 36 的真实系统 `transition_animation_scale=0`。删除和新增后直接显示对应结果，未创建物品列表 220 ms 切换组件。测试后恢复 1.0。[减少动态专项](logs/android-goal-item-mutation-reduced-confirmed.txt)

### 紧凑标题、小屏导航与失败提示

- 运行 `integration_test/android_shell_feedback_test.dart`，在 API 36 验证设置偏好首写失败、提示入场和退场、原外观和数据库保持，第二次写入独立数据库成功。日期与物品标题按 74、76 和 0 dp 验证，新增按钮可以进入真正的表单，回顶后不拦点击。日期再通过高速滑动跨过阈值。[Android 定时断言](logs/android-goal-shell-feedback.txt) · [失败提示](screenshots/M10-settings-error-visible.png)
- 第一轮保险箱夹具误用了 JSON 对象，现有解密契约接收三个字段组成的数组。修正后仅跑保险箱和设置，暂将隔离 AVD 的高度从 2400 改为 1850 像素。两页取得双向中间值，保险箱紧凑新增打开真实表单。小屏设置末行可滚至底栏上方，点击物品标签只切换页面，单独点击末行才打开启动画面预览。结束后恢复原分辨率。[定向日志](logs/android-goal-compact-vault-settings.txt) · [短视口](screenshots/S01-04-settings-last-row-short-viewport.png)
- 用真实系统 `transition_animation_scale=0` 运行 `REMEMBER_SHELL_FEEDBACK=reduced`，物品紧凑标题越过阈值和回顶均零时长，透明度直接到 1 和 0，测试后恢复 1.0。[系统减少动态](logs/android-goal-compact-reduced.txt)

### 提醒时间滚轮和公历切月

- `integration_test/android_picker_motion_test.dart` 使用真实组件，并分别通过 Android 时分轮的慢拖、快甩、吸附、取消和提交。公历验证七列首日位置、合法天数、起拖取消、切月中间位移和反向后提交闰日。组件夹具的颜色用于突出层级，实际应用画面另在正常入口记录。[Android 两个定向用例](logs/android-goal-picker-motion.txt)
- 更新受到入口改动影响的 `integration_test/android_reminder_sheet_test.dart`。原有提醒开关、预设、非法天数、取消和关闭断言保留，键盘直接输入 10:25 通过。[键盘入口](logs/android-goal-reminder-keyboard-fallback.txt)
- 临时设置隔离 AVD `transition_animation_scale=0`，`REMEMBER_PICKER_MOTION=reduced` 的月历首帧完成切月，实际提醒滚轮吸附后仍能提交，完成后恢复 1.0。[系统减少动态](logs/android-goal-picker-reduced.txt)
- 正常入口 APK 覆盖安装并按文件校验 SHA-256。从新建日期进入提醒，开启草稿提醒并打开时间轮，确认正常主题、09:00 和「键盘输入」入口。第一次 ADB 点击匹配到同名区块标题，改为定位可点行后走通。用真实 Android 返回键关闭两层弹层并退出草稿。[正常入口](logs/android-goal-picker-normal-entry.txt) · [画面](screenshots/M12-reminder-time-normal-entry.png)

### 日期详情和长列表返回

- API 36 独立 SQLite 上通过闰月纪念日验收，测量标题、状态、倒计时、日期及农历共同居中，核对三张等宽快捷卡、只读行、提醒摘要和删除入口。详情中置顶及取消写入 SQLite 并反映到首页；从详情实际打开提醒和分享。[Android 定向用例](logs/android-goal-date-detail-actions-final.txt) · [详情截图](screenshots/D06-01-android-lunar-detail-hero.png)
- 首次检查发现进入子页后父页底栏释放高度，返回偏移少 92 dp；修复后从详情及分享编辑器返回，偏移维持 2255.71 dp。滚回顶部确认纪念日筛选仍选中。取消提醒时保留既有规则并避免刷新父列表。导航淡出和禁用、闰月闰日详情、一次性提醒入口的受影响断言均通过。[首跑](logs/android-goal-date-detail-contract.txt) · [导航](logs/android-goal-date-viewport-nav-regression.txt) · [日期布局](logs/android-goal-date-detail-layout-regression-confirmed.txt) · [提醒入口](logs/android-goal-date-reminder-shortcut-regression-confirmed.txt)

### 物品照片、购入日期和保质期

- 复核物品详情已有 Android 证据，照片区域 4:3、两端箭头及圆点、名称和购入日皆有画面。实际到期日、生产日、保质期展示及跨进程读取，继续引用原验收。清除到期后的原生提醒撤回沿用原回归。[详情照片](screenshots/P20-android-item-purchased.png) · [跨进程](logs/android-persistence-restart.txt) · [原生提醒](logs/android-goal-item-reminders.txt)
- 实际 Android 到期组件核对 2026-12-31 加 2 天、2 月、1 年的实时预计日期。0 和越界年份分别出现对应错误，取消后未提交。该用例从输入组件发送更改事件，避免系统键盘和下拉菜单互换焦点时覆盖测试文字，原生键盘视觉仍引用单独的系统字体用例。[到期定向断言](logs/android-goal-item-form-validation-final.txt)
- 从正常的物品详情进入编辑，以独立 SQLite 和五张虚构照片核对横向缩略条、48 dp 移除触区、购入日期选择与清除。首写由注入故障延迟并拒绝，保存按钮禁用，失败后草稿仍在且数据库原值未变。第二次真实写入并读回四张正确顺序的照片及购入日，随后重新编辑并取消，存量照片与购入日保留。测试仅替换照片来源结果和第一次保存，实际 Android 相机和多选沿用原证据。[编辑定向断言](logs/android-goal-item-form-edit-confirmed.txt) · [照片条](screenshots/I04-03-android-item-photo-strip.png) · [保存失败](screenshots/I04-04-android-item-edit-failed.png)

### 筛选颜色、外观勾选和设置版本

- API 36 上的 `android_choice_motion_test.dart` 读取实际渲染的筛选底色以及文字前景，捕获变化中的颜色后反选并校验恢复。外观弹层验证三行勾选、取消不写入、旧勾和新勾在退场中交接，深色即时更新并写入独立 SQLite。关闭系统过渡时颜色直接更新，选择结果仍正常保存。[定时与真实像素](logs/android-goal-choice-motion.txt) · [减少动态](logs/android-goal-choice-reduced.txt)
- 共享单选变化后，定向运行时区选择和日期倒计时重算。时区与实际待发送通知的同步沿用原生回归证据。[时区回归](logs/android-goal-choice-timezone-regression.txt) · [原生通知](logs/android-goal-reminder-native-regression.txt)
- 从正常 APK 进入设置，确认四组及「关于莫忘」行的真实 `versionName` 与 `dumpsys package` 相同。用系统主题切换并截图，比较状态栏和手势条亮度。Android 仍报告 `FORCE_LIGHT_NAVIGATION_BARS`，由截图直接核实最终手势条的实际样式。系统主题恢复为原先的 `no`。[正常入口](logs/android-goal-choice-normal-entry.txt) · [系统栏像素](logs/android-goal-system-bar-pixels.txt) · [原始窗口标志](logs/android-goal-system-bar-appearance.txt)

### 日期首页重点卡、跨日与搜索

- API 36 独立库以北京时间 2026-11-30 23:59 为初始时间。手动置顶首项、过去的置顶、无置顶时今天和全部过去无大卡依次验证。大卡中轴、状态、数字单位、目标日期及箭头位置用布局断言核对。刷新事件跨过午夜，页眉和重点卡同步更新，原日期保留。系统计时自动跨日由现有组件证据支持。[定向测试](logs/android-goal-date-home-contract.txt) · [跨日组件](logs/unit-and-widget.txt)
- 搜索在模拟器上展开并自动聚焦，找不到日期时独立显示无匹配并保留重点卡。清空及关闭还原列表，重开为空。[搜索定向](logs/android-goal-date-home-contract.txt) · [既有无匹配画面](screenshots/P02-android-date-search-empty.png)
- 取消两条置顶后停止测试应用并在新 PID 中回读同一独立库，四条日期仍在，置顶分组为空。清空置顶时库移除偏好键，冷启回到默认排序。另外建立独立库，按远到近写入默认置顶，确认 UI 从近到远且存储索引原值保留。已有拖动、手动顺序跨进程和删除一致性证据继续引用。[新进程](logs/android-goal-date-home-restart-confirmed.txt) · [已验证手动顺序](logs/android-goal-pins-restart-confirmed.txt) · [删除一致性](logs/android-goal-reminder-date-mutation.txt)

### 页面和底栏导航

- `android_navigation_contract_test.dart` 在手势模式测四项几何、玻璃栏内的胶囊、途中改点、子页入出和标题居中。初次定向断言把 14 dp 外边距与 5 dp 内边距相加时多计入 1 dp，修正测试后通过。搜索和重复点当前标签均不重播入场。已有原速操作沿用。[Android 定时](logs/android-goal-navigation-contract-confirmed.txt) · [原速](motion-stage-2-realtime.mp4)
- 隔离 AVD 上切换真实三键模式和关闭系统过渡，四项宽各 93.36 dp，底部系统留白 48 dp，栏的下沿离物理屏幕 53 dp。手势模式相应为 24 和 29 dp。动画直接到位且子页标签不响应点击。完成后恢复手势和原系统过渡设置。[三键与系统减少动态](logs/android-goal-navigation-three-button-reduced.txt) · [安装验证](logs/android-goal-navigation-normal-entry.txt)

- 使用 Pixel 7 AVD，API 36，1080 × 2400，420 dpi。已有报告和截图保留。针对本阶段改动执行的测试使用独立记录，安装保留应用数据。
- `flutter test --no-pub --reporter expanded test/remember_motion_test.dart` 按动效用例名筛选，记录了开关、失败提示、置顶、保险箱、分享、导航图标和筛选结果。[动效组件](logs/android-goal-motion-1.txt) · [导航图标](logs/android-goal-nav-stroke.txt) · [筛选与置顶](logs/android-goal-results.txt)
- `flutter test --no-pub --no-uninstall -d emulator-5554 --reporter expanded` 执行农历筛选和物品到期提醒用例。农历筛选匹配了农历日期及含农历的备份两项，物品提醒单项通过。[农历](logs/android-goal-reminder-calendar.txt) · [物品提醒](logs/android-goal-item-reminders.txt)
- `flutter drive --no-pub --keep-app-running -d emulator-5554 --driver=test_driver/ui_redesign_driver.dart --target=integration_test/ui_motion_test.dart --dart-define=REMEMBER_SHARE_MOTION_ONLY=true --dart-define=REMEMBER_CAPTURE_UI=true` 通过，新增 M21 品牌三帧，并在 Android 上断言刚切换标识时导出的文件与稳定后导出逐字节相等。[分享动效日志](logs/android-goal-share-motion.txt)
- 同一驱动以 `--dart-define=REMEMBER_PINS_MOTION_ONLY=true --dart-define=REMEMBER_CAPTURE_UI=true` 验证 22 条置顶日期的边缘滚动和落位写入，截图使用独立测试记录。[开始](screenshots/M13-pins-before.png) · [拖动中](screenshots/M13-pins-edge-scroll.png) · [结束](screenshots/M13-pins-after.png) · [运行日志](logs/android-goal-pins-motion-edge.txt)
- 受新导航、日期结果布局、提醒控件影响的应用和无障碍组件测试通过 15 项。另有弹层拖拽、滚动与保险箱揭示 3 项专项通过。[应用与无障碍](logs/android-goal-app-affected.txt) · [弹层与保险箱](logs/android-goal-sheet-vault.txt)
- `flutter test --no-pub --no-uninstall -d emulator-5554 --reporter expanded --dart-define=REMEMBER_NATIVE_DOCUMENT_PICKER=true integration_test/android_document_picker_test.dart` 通过。使用 ADB 操作 API 36 系统文件界面，分别取消导出、确认导出、取消选择、确认选择。导出的 304 字节加密文件在系统 Downloads 可见，校验后从独立源库成功恢复一条测试日期到独立目标库。[导出系统界面](screenshots/native-document-save.png) · [选择系统界面](screenshots/native-document-open.png) · [用例日志](logs/android-goal-native-document-picker.txt)
- `flutter test --no-pub --no-uninstall -d emulator-5554 --reporter expanded --dart-define=REMEMBER_NATIVE_MEDIA_PICKER=true integration_test/android_media_picker_test.dart` 通过。使用 ADB 操作 API 36 原生相册取消、多选并解码两张测试图，相机取消、拍照确认并解码一张图。确认真实 Android ChooserActivity 出现在前台，随后按系统返回回到莫忘。接收应用打开 PNG 和分享失败待补。[相机界面](screenshots/native-camera-capture.png) · [系统分享面板](screenshots/native-share-chooser.png) · [用例日志](logs/android-goal-native-media-picker.txt)
- 本阶段正常入口调试 APK 构建并覆盖安装成功。版本 0.1.0+1，电脑构建文件与模拟器安装文件的 SHA-256 同为 `0141074c9ac30b79540b97b087d0c2c35f835f4fcb6f06ad29c98446ae3fe495`。确认 MainActivity 位于前台，并检查系统无障碍层级识别四个标签。在手势导航模式下，从新建日期页测试短边缘滑动保留表单和完整边缘滑动回到日期首页。[构建和安装](logs/android-goal-production-smoke.txt) · [系统返回](logs/android-goal-system-back.txt) · [静态分析](logs/android-goal-analysis.txt)
- [Android 真机验收清单](device-checklist.md) 提供安装包后续验证的入口、步骤、预期和独立的性能采集项。

### 置顶进程重启与分享接收端

- 对上次保存的独立测试库执行 `adb -s emulator-5554 shell am force-stop io.github.ppxh123.remember`，再运行 `flutter drive --no-pub --keep-app-running -d emulator-5554 --driver=test_driver/ui_redesign_driver.dart --target=integration_test/ui_motion_test.dart --dart-define=REMEMBER_PINS_RESTART_RUN=1796137089190470 --dart-define=REMEMBER_CAPTURE_UI=true`。新进程 PID 6739 读回完整 22 条顺序，首条置顶和重点卡片一致。此用例只读取上次拖动写入的数据。[新进程日志](logs/android-goal-pins-restart-confirmed.txt) · [新进程首页](screenshots/M13-pins-restart.png)
- 运行 `flutter test --no-pub --no-uninstall -d emulator-5554 --reporter expanded --dart-define=REMEMBER_NATIVE_SHARE_RECEIVER=true integration_test/android_media_picker_test.dart`。先断言无效图片返回原生 `image_unavailable`，再通过系统分享面板选择独立测试接收应用。接收端使用 Android 授予的只读 URI 解码 PNG，确认 64 × 64 尺寸和测试像素。取消已有上一轮证据。此接收应用与莫忘交付 APK 分开构建。[发送端](logs/android-goal-share-receiver.txt) · [接收端](logs/android-goal-share-receiver-android.txt) · [接收画面](screenshots/native-share-receiver.png)
- `flutter drive --no-pub --keep-app-running -d emulator-5554 --driver=test_driver/ui_redesign_driver.dart --target=integration_test/android_supplemental_states_test.dart --dart-define=REMEMBER_CAPTURE_UI=true` 两项通过。真实空日期和空物品读独立空库。日期搜索聚焦、无匹配、关闭、展开过去记录及排序弹层取消均通过。设置针对预警默认 7、非法 0/366、成功保存边界 1/365 和取消回读做了断言，补拍了时区、预警、设备保护、真实版本及启动预览。截图流程的调试日志仍有 Android 键盘合成掉帧与 Impeller opacity 校验消息，性能待专项验证。[定向运行](logs/android-goal-supplemental-refinement.txt) · [补充视觉对照](visual-report.md)
- 补充用例使用相同驱动加 `--dart-define=REMEMBER_CAPTURE_DATE_PICKERS_ONLY=true`。公历 2026 年 12 月和 2027 年 1 月往返、回到今天、手拖日滚轮、日历切换保持选值、取消保持表单原值、切农历保留名称草稿和取消不入库均通过。[日期选择器日志](logs/android-goal-date-pickers.txt)
- 使用相同驱动加 `--dart-define=REMEMBER_CAPTURE_ITEM_STATES_ONLY=true`，验证列表偏好写入、详情照片 4:3、第 2 张末尾状态、原图页返回保持页码、无照片到期详情、两种到期配置和取消、照片来源弹层。首跑先挂载页面再写入夹具，页面读到了空列表。复测改为挂载前写入独立库，操作通过。[物品状态日志](logs/android-goal-item-states-confirmed.txt)
- 受空态、弹层顶部及启动预览布局变更影响的测试通过 3 项，包括 320/360 dp 放大文字与启动预览。Dart 静态分析无问题。[组件](logs/android-goal-extra-layout-components.txt) · [静态分析](logs/android-goal-supplemental-analysis.txt)
- 补充布局调整后，用 `flutter build apk --debug --no-pub` 重建正常入口 APK 并覆盖安装。主机与模拟器安装文件的 SHA-256 均为 `7b72d21bed3b667a1c8e503cba84eeebd5a5e82101f7691ee20e9acf26459ed4`，版本 0.1.0+1。开启飞行模式、关闭 Wi-Fi 和移动数据，停止进程后从正常入口启动仍看到日期空页。截图包含系统飞行模式标记，测试完成后恢复模拟器原网络设置。[构建](logs/android-goal-supplemental-build.txt) · [离线启动记录](logs/android-goal-offline-start.txt) · [离线截图](screenshots/android-offline-empty-launch.png)

### 照片、弹层及系统减少动态

- 使用同一驱动加 `--dart-define=REMEMBER_CAPTURE_PHOTO_MOTION_ONLY=true`，测试连续拖动取消和超过半页、单图导航隐藏、Hero 往返以及双指缩放和平移。用带标记的测试图片复核过程帧。[相册运行](logs/android-goal-photo-markers.txt) · [圆点和定时断言](logs/android-goal-photo-dot-assertions.txt)
- 使用 `--dart-define=REMEMBER_CAPTURE_PHOTO_VIEWPORT_ONLY=true` 单验改动后的全屏界面，沿用前一轮有效的轮播拖动证据。原图在黑底按比例显示，缩放和平移可覆盖正文全屏，正常返回同一张照片。留存 320 ms 路由配置、两方向中间进度和可见标记帧。[全屏日志](logs/android-goal-photo-viewport.txt)
- `integration_test/ui_motion_test.dart` 加 `--dart-define=REMEMBER_SHEET_DISMISSAL_ONLY=true`。轮盘手势保持面板原位，短拖取消回弹，遮罩退出中二次点击不会透传，完全退出后正常重开。早期一次截图流程等待过久，另一次运行复现双击问题，最终回归通过。[最终运行](logs/android-goal-sheet-gesture-final.txt)
- 用正常入口 APK 验证系统返回关闭外观弹层，设置标签保持选中。录制实际打开、点遮罩关闭、再打开及系统返回关闭。已解析视频轨，时长 9.26 秒、720 × 1600，解码后抽帧确认两次开合。[系统返回](logs/android-goal-sheet-system-back.txt) · [实速录屏](motion-m05-system-realtime.mp4) · [时间戳抽帧](screenshots/M05-system-video-sampled.png) · [文件核验](logs/android-goal-sheet-video-metadata.txt)
- 在 API 36 将系统 `transition_animation_scale` 设为 0 运行 `--dart-define=REMEMBER_EXPECT_REDUCED_MOTION=true`，验证主题、弹层和全屏照片均为零时长，短路筛选动画且仍可操作。完成后恢复之前的 1.0。首次尝试的 `animator_duration_scale` 未使 Flutter 媒体查询报告减少动态，按本地 Flutter Android 嵌入层读取的系统字段复测通过。[系统设置与运行](logs/android-goal-reduced-motion-confirmed.txt)
- `--dart-define=REMEMBER_CAPTURE_DATE_DETAIL_ONLY=true` 三个详情样例通过。公历生肖按出生时的农历年，农历生日星座按录入生日转换出的原始公历日期，非生日隐藏指标。取消编辑未写入草稿，返回保留筛选。[日志](logs/android-goal-date-detail.txt)

### 日期首页剩余分支

- `integration_test/android_supplemental_states_test.dart` 加 `--dart-define=REMEMBER_CAPTURE_DATE_LIST_GAPS_ONLY=true`。首次读取故意返回错误，随后从同一独立 SQLite 库重试，确认只读两次。库中三条普通日期全部过去，首页隐去未来分组和最近日期卡，保留已过去预设折叠。展开顺序为最近、中间、较早，再折叠后隐藏三条。组合运行中这条通过，排序用例最后定位搜索入口时遇到滚动问题。[运行日志](logs/android-goal-date-list-gaps.txt) · [加载错误](screenshots/D01-15-android-date-read-error.png) · [全部过去](screenshots/D01-14-android-all-past.png)
- 加 `--dart-define=REMEMBER_DATE_LIST_ORDER_ONLY=true` 只复测排序用例。断言最近、最远和名称分别形成不同顺序，当前选项勾选正确，取消不改变顺序；筛选和搜索均禁用置顶拖动，退出排序后回顶重开搜索，SQLite 中置顶顺序保持不变。[定向通过日志](logs/android-goal-date-order-confirmed.txt) · [名称排序](screenshots/D01-11-android-name-order.png) · [禁止重排](screenshots/D01-10-android-filter-reorder-disabled.png)
- 使用 `flutter test --no-pub --no-uninstall -d emulator-5554 --reporter expanded --dart-define=REMEMBER_QA_LEGACY_DEFAULTS_RUN=1796117658499154 integration_test/android_supplemental_states_test.dart`。只读前一轮迁移测试保留的独立数据库，确认三条日期仍在、旧日期分类和原始值正确、界面键缺失时回到跟随系统、7 天、网格和无置顶。[旧库记录](logs/android-goal-legacy-defaults.txt)
- 使用相同 Android 驱动加 `--dart-define=REMEMBER_CAPTURE_SYSTEM_DARK_ONLY=true`。应用停在日期首页时，用 `adb shell cmd uimode night yes` 切深色。观察到同一应用进程实际收到平台深色并刷新，确认四标签与日期选择弹层均跟随，无额外 SQLite 偏好写入。结束后系统夜间状态恢复为 `no`。[系统跟随日志](logs/android-goal-system-dark.txt) · [深色截图](visual-report.md)
- 本轮只增加验证用例和证据。完成后把上一轮已验证的正常入口 APK 覆盖安装回模拟器，未重新构建相同应用。APK 与安装件的 SHA-256 同为 `e289754700884fc3926aad63ccd2c7acd44c5398feb265696b216696d753a2cf`。[恢复日志](logs/android-goal-production-restored.txt)

### 保险箱深色、异常与生命周期

- `integration_test/android_vault_states_test.dart`。独立库配合一个只在内存保存虚构数据的通道替身。第一用例断言自动认证取消后没有循环弹出，可手动重试。新增必填校验、失败后保留草稿、保存、仅按服务或账号搜索、密码默认遮蔽、编辑取消和提交、删除取消和确认、主动锁定均通过。该组合运行的第二用例初次使用了不合法的生命周期跳跃，后续拆开修正。[第一用例通过记录](logs/android-goal-vault-states-confirmed.txt)
- `flutter test --no-pub --no-uninstall -d emulator-5554 --reporter expanded --dart-define=REMEMBER_VAULT_LIFECYCLE_ONLY=true integration_test/android_vault_states_test.dart` 只回归第二用例。分别在切离保险箱、应用暂停后交付迟到认证结果，确认对应会话关闭。应用进入非活动状态后，编辑窗和未保存草稿同步消失。[生命周期日志](logs/android-goal-vault-lifecycle.txt)
- 同一测试使用 `flutter drive --no-pub --keep-app-running` 及 `--dart-define=REMEMBER_VAULT_VISUAL_ONLY=true` 单独补拍深色截图。正常入口 APK 已重新覆盖安装。在原有 API 36 AVD 未设置安全锁屏时，真实自动认证及手动重试都显示启用锁屏提示，保险箱仍锁定。[视觉运行](logs/android-goal-vault-dark-visual.txt) · [真实无锁屏日志](logs/android-goal-vault-no-device-lock.txt) · [无锁屏截图](screenshots/V01-03-android-no-device-lock.png)
- 在新建的独立 `RememberVaultQA36` AVD 上配置测试 PIN。正常入口 APK 原生系统验证可取消和成功，保存虚构凭据后测试库只有一条密文，读不到虚构明文字段。确认详情页默认遮蔽、窗口带 `FLAG_SECURE`，应用切换器视觉复核为黑色缩略图，返回后重新锁定。认证中离开并返回时也保持锁定。原 AVD 未设置或更改 PIN。[原生操作日志](logs/android-goal-vault-isolated-native.txt) · [切换器截图](screenshots/V01-08-android-isolated-recents.png)
- 独立 AVD 实测错误 PIN 保持验证，随后正确 PIN 解锁并重新解密已保存凭据，原生删除通过。Shell 粘贴无法提供可判定的结果后，改用单独安装的 QA 探针在前台读取 Android 剪贴板。账号、口令分别匹配虚构夹具，敏感标记均为 true。探针只记录布尔结果，莫忘正常入口 APK 不含该探针。[原生操作](logs/android-goal-vault-isolated-native.txt) · [剪贴板日志](logs/android-goal-vault-clipboard.txt) · [探针结果截图](screenshots/V04-03-android-sensitive-clipboard-probe.png)
- `--dart-define=REMEMBER_VAULT_EDGE_ONLY=true` 的长密码用例通过。2 倍字体下长串可横向滚动，显示前中后表单行尺寸相同，返回再打开仍为遮蔽，Flutter 未报告布局异常。初次运行复现现代认证结果跨过后台后仍可解锁。修正后用 `REMEMBER_VAULT_STALE_ONLY=true` 只重测迟到结果和旧版系统凭据活动。迟到会话关闭，旧版活动兼容分支用通道替身仍可返回；API 36 正常入口另实测正确 PIN 打开既有密文QA记录，离开后重锁。[长串及复现](logs/android-goal-vault-edge-initial.txt) · [长串截图](screenshots/V04-02-long-fixture-large-font.png) · [修复回归](logs/android-goal-vault-edge-confirmed.txt) · [正常入口 PIN](logs/android-goal-vault-foreground-native.txt)

### 提醒弹层

- `flutter drive --no-pub --keep-app-running -d emulator-5554 --driver=test_driver/ui_redesign_driver.dart --target=integration_test/android_reminder_sheet_test.dart --dart-define=REMEMBER_CAPTURE_UI=true`。顶部取消、完成及启用开关按契约排列。检查 09:00 默认值，选择 10:25，校验当天/1/3/7 预设和自定义联动，拒绝负数、空值和 3652059，接受 3652058，取消和关闭均按预期返回。[弹层验收日志](logs/android-goal-reminder-sheet.txt) · [关](screenshots/P17-android-reminder-disabled.png) · [开](screenshots/P07-android-reminder-enabled.png) · [校验状态](screenshots/D11-03-android-reminder-invalid.png)
- `--dart-define=REMEMBER_REMINDER_FAILURES_ONLY=true`。故障注入复现排程失败后新规则仍被写入。修正为排程成功后提交规则，发生异常时尝试按旧规则恢复系统计划。复测证明拒绝权限、过期及排程异常都有提示且无新增 SQLite 规则；局部改写的旧系统计划在替身中恢复，后续重试可正常保存。[复现](logs/android-goal-reminder-failure-initial.txt) · [通过](logs/android-goal-reminder-failure-confirmed.txt)
- 独立 API 36 AVD 配置真实通知拒绝。在 `--dart-define=REMEMBER_REMINDER_NATIVE_DENIAL_ONLY=true` 分支调用原生插件，应用提示权限未开启，独立库没有新增规则。另在原 AVD 针对受提交顺序/按钮入口修改影响的物品提醒用例复测，直填和推算、改期、切时区和关闭通过。[系统拒绝](logs/android-goal-reminder-native-denied.txt) · [物品提醒回归](logs/android-goal-reminder-native-regression.txt) · [表单入口组件](logs/android-goal-reminder-header-widgets.txt)
- 独立 API 36 AVD 运行 `--dart-define=REMEMBER_REMINDER_NATIVE_DRAFT_ONLY=true`。在日期新建表单配置提醒后，日期、规则和系统计划均未写入。提交表单后独立库出现对应日期与规则，Android 的待处理通知有一条对应计划。测试结束撤销夹具计划及临时通知授权。[日期草稿接入原生通知](logs/android-goal-reminder-native-draft.txt)
- 独立 AVD 运行 `--dart-define=REMEMBER_REMINDER_NATIVE_MUTATION_ONLY=true`。通过正常日期详情改标题和目标日，确认待处理通知保留相同 ID，名与北京时间戳同步更新。取消删除保留原记录和计划，确认删除清理日期、置顶、提醒规则及 Android 待处理通知。[日期提醒重排和撤销](logs/android-goal-reminder-date-mutation.txt)

### 日期与物品名称输入在 Android 系统放大字体下

- 在独立 AVD 用 `wm size 840x1840`、420 dpi 与 Android `font_scale=2.0` 复查了 320 dp 宽度的首页和键盘状态。首次实测看到浮动名称标签被卡片裁切。共享名称输入组件把标签放到输入框上方，保留名称在 Android 可访问输入节点的 `hint` 属性。修正后使用同一正常入口构建分别核对日期和物品表单。输入长稿后标签可见，提交/取消可操作，检查进程日志没有布局溢出。测试结束恢复系统尺寸与字体。[初始截图](screenshots/S01-10-android-system-font-2-form.png) · [日期修正](screenshots/S01-10-name-field-2x-date.png) · [物品修正](screenshots/S01-10-name-field-2x-item.png) · [真实系统回归](logs/android-goal-name-field-real-font-confirmed.txt)
- `flutter test --no-pub --reporter expanded test/remember_ui_accessibility_test.dart` 两个案例均通过，分别使用 320 dp / 2.0 倍和 360 dp / 1.3 倍字体，分别断言日期和物品标签位于输入框上方。静态分析无问题。[组件](logs/android-goal-name-field-accessibility.txt) · [静态分析](logs/android-goal-name-field-analysis.txt)
- 同一 320 dp、2 倍系统字体配置从 Android DocumentsUI 选择长文件名夹具。应用内文件名可换行，完整保留尾部扩展名。未填口令时校验仍禁用。首次点中了 DocumentsUI 的预览按钮，后续只改选取方式并完成验证。[真实文件名](screenshots/S01-10-backup-long-file-2x.png) · [运行日志](logs/android-goal-long-backup-filename-confirmed.txt)
- 当前阶段正常入口 APK 版本 0.1.0+1，文件及刚覆盖安装的模拟器基包 SHA-256 均为 `a33c7978a6b6fe20320a7cc5caeeba34d23088ddbad44a500ef7af767be3752d`。[构建与安装](logs/android-goal-name-field-stage-build.txt)

### 分享卡片照片与长标题

- 独立 API 36 AVD 进入飞行模式并关闭 Wi-Fi，用系统相册选择本地测试图。在 `integration_test/android_share_output_test.dart` 的 `--dart-define=REMEMBER_SHARE_NATIVE_PICKER=true` 用例中，模拟器稳定预览的 3 倍像素与送往保存通道的 PNG 解码像素逐一相等，涵盖 1080 × 1080、1080 × 1350 和 1080 × 1920。组合包含长中文标题、原始农历日期、三位数和截图可识别的照片。挂起保存时验证两项输出按钮禁用且第二次点按未生成额外 PNG。原生 MediaStore 保存沿用以前证据，测试结束恢复网络设置。[实际选择和导出日志](logs/android-goal-share-photo-output.txt) · [应用产生的 PNG](share-output-lunar-photo-1080x1920.png) · [PNG 校验](logs/android-goal-share-photo-png-hash.txt)
- 同一驱动追加 `--dart-define=REMEMBER_SHARE_SELECTION_ONLY=true`。只核对修改后的选中外观、可访问选中语义、照片背景过渡、比例中间高度和工具栏固定位置，并确认重置恢复默认色及方形比例。抽帧采用 5 倍降速，原始动画配置不变。第一次测试未在 Flutter 校验之前重置降速，补了 `finally` 后断言全部通过。[定向复测](logs/android-goal-share-selection-motion-confirmed.txt) · [背景中间帧](screenshots/M21-photo-background-middle.png) · [比例中间帧](screenshots/M21-photo-ratio-middle.png)
- `--dart-define=REMEMBER_SHARE_EXPORT_ERRORS_ONLY=true` 注入通道取消、相册权限拒绝及保存失败。取消静默，拒绝和异常有明确反馈，均不会报保存成功，操作恢复可用。真实系统接收端与点返回沿用既有证据。[UI 错误分支](logs/android-goal-share-export-errors.txt)
- `flutter test --no-pub --no-uninstall -d emulator-5564 --reporter expanded --dart-define=REMEMBER_NATIVE_SHARE_PRUNE_ONLY=true integration_test/android_media_picker_test.dart`。真实 Android 分享调用清除超过 24 小时的夹具 PNG，保留刚创建的文件，并生成可解码的新图。[原生缓存清理](logs/android-goal-share-cache-prune.txt)
- 错误反馈的可见状态补拍了通知动画结束帧，仍为通道注入的拒绝结果。最新阶段 APK 版本 0.1.0+1，正常入口已在隔离 AVD 安装并启动，主机 APK 和设备基包 SHA-256 一致，为 `5689f363d9eb18f27ddd346c44b59e2c7c27788cf4ad9b2deb76c5c21c74733a`。[提示画面](screenshots/X01-06-android-save-permission-denied.png) · [视觉用例](logs/android-goal-share-export-errors-visual.txt) · [安装和校验](logs/android-goal-share-stage-build.txt)

### 备份恢复与独立设备认证

- 隔离 API 36 AVD 上用 `flutter test --no-pub --no-uninstall -d emulator-5564 --reporter expanded --dart-define=REMEMBER_BACKUP_NATIVE_CREDENTIAL_ONLY=true integration_test/android_backup_ui_test.dart`。创建源凭据、取消导出、重试导出、恢复、验证恢复结果都分别出现原生系统认证页。取消后无文件保存调用。备份字节使用原格式加密，文件目的地通道写入测试目录。恢复目标数据库的密文不同于源密文，重新验证能够读回相同虚构凭据。系统文件提供方的原生保存和取消沿用先前通过证据。[实际 PIN 与重新加密](logs/android-goal-backup-native-credential.txt) · [既有系统文件](logs/android-goal-native-document-picker.txt)
- 同一测试文件使用 `flutter drive --no-pub --keep-app-running` 加截图选项，在独立 SQLite 库上验证恢复错误和整体替换。系统文件交接用通道替身，校验、加解密、事务和正常页面真实执行。版本不支持、截断和错误口令均有反馈且保留旧记录。取消替换或先导出后返回均未改数据。导出的空口令与不一致提示在提交前出现，等待保存回调时显示进度，取消时无成功提示。明确确认后日期列表刷新、应用时区更新、恢复提醒传给调度替身，保险箱进入锁定页。UI 夹具通过组件控制器填写口令，系统键盘另在正常入口验证。[界面和恢复流程](logs/android-goal-backup-ui-result.txt) · [替换确认](screenshots/P44-android-dark-replace-confirm.png) · [导出取消](screenshots/B01-02-android-export-cancelled.png)
- 测试后重装已校验的正常入口 APK。实际从 Android 文件选择器打开损坏夹具，用系统键盘输入口令，校验后给出损坏提示，没有出现替换确认。复用同一阶段 APK，主机与安装件 SHA-256 一致。[正常入口操作](logs/android-goal-backup-normal-entry.txt) · [错误画面](screenshots/B01-06-android-normal-corrupt.png)

### 日期表单的 Android 预测返回取消

- 使用正常入口 APK，在 API 36 手势导航下向内拖、停留、退回屏幕边缘再抬手。过程帧同时显示系统返回箭头和逐渐露出的日期首页。取消后顶部区域逐像素恢复，日期草稿仍在输入框，底栏无可见内容和无障碍节点。完整返回复用已有长滑证据。[系统手势与断言](logs/android-goal-predictive-date-cancel.txt) · [过程帧](screenshots/M03-date-predictive-progress.png) · [取消后](screenshots/M03-date-predictive-cancelled.png) · [长滑](logs/android-goal-system-back.txt)

### 保险箱子页的 Android 预测返回与后台锁定

- 在隔离 API 36 模拟器使用独立 SQLite 和虚构凭据进行定向检查。Android 指针流实际触发了预测返回，编辑页最大位移约 2.35 dp，沿原路退回后恢复并保留未保存草稿。平台通道定时断言另外验证了提交不会跳回转场起点，以及手势途中切后台后页面、草稿和导航手势状态一并清除。真实设备认证与加密沿用既有证据。[系统手势与定时断言](logs/android-goal-vault-predictive-navigation.txt) · [在途截图](screenshots/M03-vault-predictive-progress.png)
- 因凭据页改用独立路由，在 Android 定向回归两个受影响的用例。搜索、创建、保存失败和重试、编辑、删除、离开锁定、迟到认证和后台清除编辑草稿均通过。修改文件的 Dart 分析无问题。[回归日志](logs/android-goal-vault-navigation-affected.txt)
- 把隔离 API 36 的系统过渡动画比例临时设为 0。观察到系统边缘手势进入并退出导航状态，过程截图与起拖前的差异只出现在系统返回箭头。Flutter 定时断言确认编辑页保持 0 位移和 1 透明度，取消保留草稿，提交后回到详情，再用系统返回恢复选中的保险箱标签。认证使用夹具通道，测试后恢复设备动画设置。[系统设置和断言](logs/android-goal-vault-predictive-reduced.txt) · [原始画面](screenshots/M23-vault-reduced-before.png) · [在途画面](screenshots/M23-vault-reduced-predictive.png)
- 正常入口 APK 在同一系统设置下打开 Android 原生身份验证。系统返回取消后保险箱保持锁定，重新验证再次打开系统界面。认证成功组合仍待补证。[原生认证取消与重试](logs/android-goal-vault-reduced-native-auth.txt)

### 物品详情缺少日期和双日期的分支

- API 36 上使用独立 SQLite 验证两种此前缺少证据的分支。物品既无购入日也无到期日时，数字卡和照片轮播都隐藏，仍可设置到期日。同时有购入日和到期日时，只显示到期的 4 天，不显示已持有的 11 天。单独购入日和单独到期日沿用原证据。应用代码与阶段 APK 无需重建。[断言](logs/android-goal-item-detail-fallbacks.txt) · [无日期](screenshots/I03-04-android-item-detail-undated.png) · [到期优先](screenshots/I03-04-android-item-detail-expiry-priority.png)

### 置顶相邻让位与物品表单系统返回

- Android API 36 的独立库中，抽帧记录相邻卡片位移 0 → 14.47 → 82 dp，拖拽取消后恢复位置和顺序。系统减少动态时让位迅速到达一列高度，拖拽项保持原大小。放下把一项移过邻项，数据库读回手动顺序。边缘滚动、跨进程和长按证据继续沿用。[定时断言](logs/android-goal-pins-gap.txt) · [让位在途](screenshots/M13-pins-gap-middle.png) · [让位结束](screenshots/M13-pins-gap-open.png)
- 正常入口中，新建物品输入草稿后，第一次按系统返回收起实际键盘并保留草稿，第二次退出并回到选中的物品标签，列表中没有未保存草稿。全局返回同时沿用日期与保险箱的预测返回，以及设置和备份取消的证据。[真实键盘和系统返回](logs/android-goal-item-keyboard-system-back.txt)

### 日期表单校验与保存错误

- 正常入口的空名称触发必填提示。在独立 SQLite 中把超出范围的公历日期切为农历，界面提示可选年份并禁用保存。切回公历后，延迟第一次写入，同时点第二次保存并发送系统返回，确认只有一次写入请求且表单仍在。注入首写失败后，名称和日期草稿保留、数据库仍为空。重试只写入一条公历生日记录。[正常入口必填](logs/android-goal-item-keyboard-system-back.txt) · [定向断言](logs/android-goal-date-form-errors.txt) · [农历提示](screenshots/D07-08-android-out-of-range-lunar.png) · [保存错误](screenshots/D07-08-android-date-save-failed.png)

### 日期改期和提醒跨进程

- 通过正常日期编辑流程将独立库内的夹具由 12 月 8 日改到 12 月 12 日。停止旧进程后，新 PID 使用同一 SQLite 库，直接打开更新后的详情并读回提前 1 天、北京时间 10:25 的提醒规则，重新计算仍为 12 月 11 日 10:25。计算走真实提醒服务，Android 通知队列的改期验证沿用原生证据。[跨进程断言](logs/android-goal-date-reminder-restart.txt) · [原生通知重排](logs/android-goal-reminder-date-mutation.txt)

### 首读失败重试与保险箱布局

- API 36 分别挂起并拒绝第一次应用时区读取和第一次物品列表读取，实际验证等待状态、错误入口与重试后的记录。每个入口各读取两次，第二次用同一独立 SQLite 返回原数据。日期列表、保存防护、备份等入口的错误分支沿用对应模块证据。[读取断言](logs/android-goal-home-load-retry.txt) · [物品读取错误](screenshots/S01-08-android-item-list-load-error.png)
- 假账号夹具确认保险箱的 430 dp 锁面板、106 dp 锁图标底板、独立凭据详情、75 dp 头像、23 dp 头像圆角、居中服务名、同组账号和固定遮蔽的密码，以及独立删除卡。按用户确认图核对这两处更新后的页面。[布局断言](logs/android-goal-vault-layout.txt) · [锁定页](screenshots/V01-01-android-vault-lock-panel.png) · [凭据详情](screenshots/V04-01-android-credential-detail-layout.png)
- 凭据文字样式调整后，只重跑受影响的深色、两倍字号长口令用例。长口令保持水平可滚，显示与遮蔽时行高稳定，返回再打开重新遮蔽。正常入口的原生身份验证取消也通过。[大字号](logs/android-goal-vault-layout-large-font.txt) · [APK 正常入口](logs/android-goal-vault-layout-stage.txt)

### 物品照片错误与重试

- API 36 的物品表单在照片选择边界分别注入相机权限拒绝、无可用相机和文件读取失败。界面给出对应提示，保留名称草稿和空照片列表，数据库保持原状。从相册重试后成功保存一张与夹具数据一致的照片。原生相册多选、相机拍照及取消沿用既有证据，实体权限仍在真机清单。[错误回归](logs/android-goal-item-photo-errors.txt) · [权限提示](screenshots/I04-02-android-camera-permission-denied.png) · [既有原生操作](logs/android-goal-native-media-picker.txt)
- API 36 以第 2 张图打开全屏，随后调整底层详情页滚动偏移。源照片仍在 Flutter 缓存中，但底边比视口顶边高 12 dp。返回时全屏照片保留在原位置淡出，记录到约 .80 透明度和 0 位移。返回仍停第 2 张，原照片重新可见时恢复共享元素。其他页面共用的默认导航另用 M03 定向回归。[淡出断言](logs/android-goal-photo-hidden-source.txt) · [淡出中间帧](screenshots/M16-hidden-source-fade.png)

### 确认图更新与原用例核对

- API 36 仅补拍一次性日期、生日、物品表单和已解锁保险箱四张当前画面。三张表单验证可见的名称标签在输入框上方。解锁列表核对上锁、添加按钮并排，实际点击添加可打开表单。其他回归截图沿用对应版本的证据。已逐张并排复核 14 张用户确认图并更新视觉对照。[补拍记录](logs/android-goal-reference-refresh.txt) · [14 张对照](visual-comparison-current.jpg)
- 首次运行完整组件测试发现，退出到后台时密码首帧已清除，但保险箱子页延迟一帧移出，导致锁定页晚一帧出现。调整锁定时的路由清理后，保留原断言，专项用例验证了首次重绘立即显示锁定页并清除已揭示密码。
- 静态分析和 45 项单元、组件测试均通过。比对原受改测试文件，用例数量保留。「三个入口」用例随产品变更覆盖四个入口。安卓定向重验物品改期、切时区、清除到期时的原生计划，等待应用主动排程。农历生日和纪念日用例保留当日状态断言，并在停止进程后从同一独立库复核。[静态和组件日志](logs/android-goal-current-analysis-unit-widget.txt) · [原 Android 用例](logs/android-goal-original-regressions-current.txt)

### 普通按钮、键盘焦点与启动

- API 36 实测普通保存按钮在 140 ms 配置下达到约 .986 的中间比例和 .970 的按住状态。64 × 48 dp 触区保持原样。退出触区、取消、禁用和系统减少动态分支均通过。[按压证据](logs/android-goal-form-press.txt)
- 新增组件测试复核主要控件的 48 dp 触区、选中状态语义和键盘 Tab / Shift+Tab 焦点。实体 TalkBack 朗读步骤已写入真机清单。[组件语义](logs/android-goal-form-focus-semantics.txt) · [真机清单](device-checklist.md)
- 正常入口 APK 在 API 36 普通和关闭过渡两种模式冷启成功，均显示系统橙子启动画面和正常首页。回到桌面再快速唤回，进程保留。减少动态时设置预览首帧即显示正式图标。真机性能另行使用 Profile 包采集。[启动结果](logs/android-goal-startup-system-recovery.txt)

### 保险箱解锁入场与共享样式

- API 36 使用独立库和可控认证回复，验证等待期间只发出一次请求且没有凭据列表。真实 Flutter 布局的 240 ms 入场中，透明度从 .45 到 .815，位置仍偏移 2.35 dp。途中上锁的下一帧恢复锁定并移除凭据，重试终态为 1 透明度和 0 位移。真实系统认证结果沿用原生测试证据。[动画断言](logs/android-goal-vault-unlock-motion.txt) · [过程帧](screenshots/M17-vault-unlock-mid.png)
- 浅色、深色分别核对共享色彩值、主标题和子页字重，以及正文与按钮对比度。图标线宽和已经对照的 Android 画面继续沿用。[共享样式](logs/android-goal-theme-tokens.txt)
- 为减少动态与真实认证的组合新增临时 API 36 AVD，安装同一正常入口 APK 并校验安装包哈希。关闭系统过渡后，用临时用户的测试 PIN 完成原生认证，空保险箱进入已解锁状态，点击立即上锁恢复锁定页。已有的原生取消和重试记录继续沿用，临时模拟器测试后已清理。[原生认证成功](logs/android-goal-vault-reduced-native-success.txt)

### API 28 旧版相册写入

- 在临时 Android 9 模拟器安装并按哈希核对正常入口 APK。从虚构日期进入分享，首次点击保存时由系统请求存储权限。实际拒绝后无新增 MediaStore 记录，分享页仍可重试。随后实际授权，系统只新增一张 PNG，取回并验证为 1080 × 1080。API 36 写入和缓存清理继续沿用原日志。临时模拟器已清理。[原生弹窗](screenshots/X01-06-android-api28-native-permission.png) · [实际 PNG](share-output-api28-1080x1080.png) · [验证日志](logs/android-goal-share-api28-storage.txt)

### 主题切换与深色画面

- 从 Android 系统触发浅→深，观察当前日期详情。修正倒计时文字继承的颜色滞后和卡片的二次插值后，日期文字及六种前景/背景相关色一起过渡。物品到期弹层保持同一实例及相同位置，通过系统深→浅和中途反切，系统选择不写入应用偏好。Flutter 定时断言覆盖 0、125、250 ms 和减少动态。[Android 过程证据](logs/android-goal-theme-transition-current.txt) · [弹层反切帧](screenshots/M19-android-expiry-sheet-reverse-middle.png)
- 深色专项通过日期、物品、设置与备份的 25 个新增页面和弹层状态，使用同一独立 SQLite 夹具。已将 25 张 PNG 从应用的测试文件目录取回，补充原先的四入口、保险箱及公历证据。[断言和画面名](logs/android-goal-dark-surfaces-full.txt) · [视觉报告](visual-report.md)

### 模拟器交付包

- 最终源码运行 `flutter analyze --no-pub` 和 `flutter test --no-pub --reporter expanded`，分析无问题，49 项单元和组件测试全部通过。正常入口 APK 覆盖安装，安装后取回基包验证与交付文件 SHA-256 一致。系统冷启并回归四入口、日期表单、设置外观和保险箱锁态。[静态及组件日志](logs/android-goal-handoff-analysis-tests.txt) · [交付 APK 安装记录](logs/android-goal-handoff-apk.txt)
