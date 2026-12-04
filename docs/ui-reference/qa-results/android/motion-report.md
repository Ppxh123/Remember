# Android 动效验收

模拟器为 Pixel 7，API 36，1080 × 2400。时长列记录 Flutter 配置或系统组件使用方式。使用 `ui_motion_test.dart` 检查滑块位置、弹层位置和主题颜色的中间值。为避免调试构建截屏开销跳过中间帧，采样使用降速。该组帧证明过程可观察，真实速率、掉帧与真机 Profile 仍需实测。

| ID | 实现与触发 | 已有证据与待验 |
| --- | --- | --- |
| M01 | Tab 与 Android 页面统一淡入并上移 7 dp。页面入场 270 ms，由路由控制器同步底栏。 | 定时断言起点、135 ms 中间量、270 ms 到位和返回。API 36 复核分支进场、快速切换、搜索与系统减少动态。 |
| M02 | 导航胶囊 300 ms，导航文字和图标选中反馈 190 ms。 | API 36 有四页画面、x 坐标中间值和快速重定向，手势及三键安全区经过测量。原速和组件线宽证据沿用。 |
| M03 | 日期、物品和保险箱子页共用路由进度驱动底栏。底栏平移 95 dp，前 200 ms 淡出，屏蔽触摸和语义。 | 定时断言检查底栏在途透明度、点击屏蔽、子页隐藏和返回日期选中，Android 手势证据见下。 |
| M04 | 日期、物品、设置和已解锁保险箱超过 75 dp 显示玻璃紧凑栏，200 ms 淡入淡出。 | Android 四页均测 74/76 dp、在途透明度、居中、回顶及隐藏后不拦点击。系统减少动态时零时长。 |
| M05 | 独立遮罩 250 ms，面板打开 360 ms、关闭 260 ms，使用原型曲线。关闭完成后移除遮罩。 | 定时断言检查遮罩与面板分别推进、反向和移除。模拟器操作链含正常速度弹层开合。 |
| M06 | 24–28 dp 把手区跟随垂直拖动，约三分之一或下甩速度触发关闭。取消或短拖在 240 ms 内回弹。内容和滚轮各自滚动。 | 定时测试覆盖短拖回弹、取消和长拖关闭。Android 滚轮与退场打断见下。 |
| M07 | 圆形按钮与普通按钮共用 140 ms 按压缩放。松手、移出或取消复位。 | 圆形动作及实际表单保存均有定时证据，普通按钮按压时保留原触控区。 |
| M08 | 日期类型、日历模式、到期模式和分享比例使用 230 ms 选中滑块。筛选文字与底色、单选勾均使用 200 ms。 | 定时测试检查重新定向从当前位置连续开始。API 36 验证前景和实际像素颜色的中间值及单选勾交接。 |
| M09 | 日期历法字段、已过去分组、提醒字段和推算保质期字段使用局部尺寸过渡。日期和物品的局部增删使用 220 ms 尺寸和淡变。 | 已有窄屏及减少动态的组件证据。API 36 记录了在途透明度、原速画面及长列表偏移，并验证系统减少动态时物品直接更新。[系统减少动态](logs/android-goal-item-mutation-reduced-confirmed.txt) |
| M10 | 操作提示使用独立覆盖层，250 ms 从下方 12 dp 淡入，显示 2300 ms 后反向。新提示替换旧提示。 | 定时断言检查进入、停留、替换和消失。设置持久化失败走同一提示组件。 |
| M11 | 公历月历七列，切月 250 ms 横移淡入淡出，选中日 150 ms 尺寸和底色变化。 | 组件断言选中日从 34 dp 到 37 dp。Android 实测跨月在途位移、横拖取消、反向和闰日提交。 |
| M12 | 公农历滚轮以选中行吸附。提醒新增 24 小时时间滚轮，保留键盘直接输入。 | Android 时间滚轮验证慢拖、快甩、中心吸附、取消及提交，滚动时弹层位置稳定。 |
| M13 | 置顶列表代理抬升至 1.025 倍并增加阴影。拖动开始提供轻触觉。 | 自动化拖动两条置顶记录，确认手动顺序写入与触觉调用。原生可重排 Sliver 和整页共用滚动视口。长列表边缘、取消和跨进程仍待专项验证。 |
| M14 | 网格与列表以相邻条目为组进行 270 ms 高度插值和 250 ms 淡入淡出，共用封面缓存。 | API 36 过程断言检查双向中间高度、快速切换、20 项滚动及系统减少动态。封面身份、缓存和原速录屏沿用已有证据。 |
| M15 | 详情轮播用 `PageView`，箭头约 290 ms，选中圆点 180 ms。 | 定时测试在程序翻页中间读到 0 和 1 之间的页位置，已确认结束页及圆点。触摸滑动和取消仍需实际录屏。 |
| M16 | 可见源照片用 `Hero`，原图用 `InteractiveViewer` 缩放平移。原照片移出视口后使用原位淡出。 | Android 进入、缩放、平移、返回及降级过程见下。 |
| M17 | 生产 Android 入保险箱约 180 ms 尝试一次验证。解锁列表 240 ms 淡入；首帧透明度 .45，在途 .815、向下 2.35 dp，终态 1 和 0。 | 等待期间隐藏凭据，入场途中点上锁后首帧立即清除，重试可正常完成入场。真实认证成功、失败与取消的模拟器证据保留，实体设备单列。[在途](screenshots/M17-vault-unlock-mid.png) · [锁定](screenshots/M17-vault-interrupted-locked.png) · [定时](logs/android-goal-vault-unlock-motion.txt) · [模拟器原生](logs/android-goal-vault-isolated-native.txt) |
| M18 | 眼睛图标局部 160 ms 渐变。明文立即隐藏，锁定不保留过渡副本。 | 替身确认默认遮蔽、手动揭示和后台首帧重新遮蔽。敏感剪贴板仍待真机验证。 |
| M19 | 全局主题转场 250 ms。日期与物品的大数字直接使用当前文字颜色，卡片跟随同一主题过渡。减少动态时直接到位。 | 组件检查 0、125、250 ms 的六种颜色。API 36 在打开的日期详情及物品到期弹层实测系统浅深双向与中途反切。标题和弹层位置保持，弹层实例保留。[日期在途](screenshots/M19-android-date-detail-middle.png) · [弹层反向](screenshots/M19-android-expiry-sheet-reverse-middle.png) · [断言](logs/android-goal-theme-transition-current.txt) |
| M20 | 启动画面预览复用橙子图标，260 ms 淡入和微缩放。减少动态时预览时长为 0。 | 预览正常速度已有 130 ms 中间透明度证据。API 36 的普通和减少动态冷启均显示系统橙子画面并进入首页，迅速恢复保留进程。冷启帧时序仍按真机 Profile 采集。[普通冷启](screenshots/M20-android-native-splash.png) · [减少动态冷启](screenshots/M20-android-native-splash-reduced.png) · [断言](logs/android-goal-startup-system-recovery.txt) |
| M21 | 分享预览比例 270 ms 尺寸过渡，背景或标识改动时预览 200 ms 淡入。 | 定时断言核对比例调整的中间高度、标识关闭和重置。已回归三种 PNG 尺寸。背景图片与标识的逐帧复刻待补。 |
| M22 | 保存轻触觉，置顶重排成功触发选中轻触觉。 | 组件测试确认置顶拖动触发平台触觉请求。实体触觉及硬件偏好仍待真机验证。 |
| M23 | 动画读取平台减少动态效果设置。尺寸动效在该模式下直接布局，弹层保留可操作状态。 | 弹层首帧、取消和 320/360 dp 页面测试通过。完整设备系统设置与其他手势组合待验。 |

真机不可用，暂无真实设备刷新率、Build/Raster 超预算帧和硬件触觉数据。模拟器调试日志记录过启动跳帧，不能据此判断正式包帧率。


本轮复测还记录了实际中间量。导航胶囊中心从 65.68 dp 经 273.79 dp 移到 345.75 dp。弹层顶部从 914.29 dp 经 684.56 dp 到 592.29 dp。浅色背景红色通道从 0.9608 经 0.7606 变为 0.0000，反向切回浅色也已断言。三组共九帧，详见 [截图目录中的帧](screenshots/) 和 [运行日志](logs/android-visual-and-motion.txt)。

本轮新增定时断言位于 `test/remember_motion_test.dart`。验收状态以覆盖矩阵和各条未闭合证据为准。

## 第二轮模拟器录屏

[22.56 秒正常速度录屏](motion-stage-2-realtime.mp4) 来自 Pixel 7 模拟器，涵盖打开日期表单、切换分段、打开和关闭弹层、物品网格与列表切换、设置主题切换。录屏使用 Flutter 原速，进程运行用例中断言了 `timeDilation == 1`。动效中间位置另由定时组件测试断言。

## 模拟器目标阶段新增证据

| ID | 已补实现与验证 | 待补证据 |
| --- | --- | --- |
| M01 | API 36 切到设置时在途透明度 .876、下移 1.58 dp，后续标签到位为 1 和 0。重复点当前日期及搜索输入保持完成态。从日期表单返回时捕捉到反向位移。真实系统关闭过渡时直接到位。组件保留 0、135、270 ms 的阶段断言。[Tab 在途](screenshots/M01-M02-nav-contract-process.png) · [表单入场](screenshots/M01-date-form-entering.png) · [定时断言](logs/android-goal-navigation-contract-confirmed.txt) · [系统减少动态](logs/android-goal-navigation-three-button-reduced.txt) | Android 原生预测返回另见 M03 和 M06。 |
| M02 | API 36 日期→设置中途改点物品，滑块中心从 65.68 dp 经 273.79 dp 到 159.04 dp。四项终态宽 93.36 dp、图标在文字上方。关闭过渡时滑块直接到位。颜色和 1.65 → 2 线宽在 190 ms 内连续变化，物品图标的绘制断言沿用。[实速](motion-stage-2-realtime.mp4) · [定时断言](logs/android-goal-navigation-contract-confirmed.txt) · [线宽断言](logs/android-goal-nav-stroke.txt) · [三键减少动态](logs/android-goal-navigation-three-button-reduced.txt) | 实体设备帧时序见 R01-09。 |
| M03 | API 36 的日期表单随手势露出首页，回撤取消后顶部逐像素复原，草稿保留，底栏无可见内容和无障碍节点。保险箱的详情和编辑现走相同的页面路由。真实返回手势拖动编辑页约 2.35 dp，回撤后草稿保留。平台通道定时验证提交从当前位置继续，后续详情手势在后台锁定时退出并清理导航状态。开启系统减少动态后，编辑页位移为 0、透明度为 1，取消保留草稿，完成后回到详情，并可继续返回选中的保险箱标签。[日期断言](logs/android-goal-predictive-date-cancel.txt) · [保险箱断言](logs/android-goal-vault-predictive-navigation.txt) · [减少动态断言](logs/android-goal-vault-predictive-reduced.txt) · [常速](screenshots/M03-vault-predictive-progress.png) · [减少动态](screenshots/M23-vault-reduced-predictive.png) | 实体 Android 系统导航列入真机清单。 |
| M04 | 实测日期、物品、解锁保险箱与短视口设置四页。日期 74 dp 隐藏、76 dp 入场透明度约 .194，回到顶部时约 .750，最终消失；另外三页也取得独立过程值。日期快速滑至约 789 dp 后保持标题。三页紧凑新增按钮均可用。真实系统过渡关闭时，物品栏正反均直接到位。[日期入场](screenshots/M04-date-entering.png) · [日期终态](screenshots/M04-date-scrolled.png) · [回顶](screenshots/M04-date-returned.png) · [四页过程之一](logs/android-goal-shell-feedback.txt) · [保险箱与短视口设置](logs/android-goal-compact-vault-settings.txt) · [系统减少动态](logs/android-goal-compact-reduced.txt) | 真机帧时序见 R01-09。 |
| M05 | 组件覆盖遮罩和面板的独立进入与退出。修复弹层退场时二次点击透传底页，API 36 验证只触发一次、退场完成后可再打开，并从正常入口验证系统返回关闭外观弹层。实速录屏时长 9.26 秒，分辨率 720 × 1600。[录屏](motion-m05-system-realtime.mp4) · [转场日志](logs/android-goal-sheet-gesture-final.txt) · [系统返回](logs/android-goal-sheet-system-back.txt) | 安全确认弹层与系统预测返回手势的组合见 M06。 |
| M06 | 面板把手与非滚动区域都能起拖。Android 手拖内部日期滚轮只改变选值，弹层位移仍为 0。把手短拖位移约 0.179 个面板高度，取消恢复到 0。组件也覆盖拖标题关闭。日期表单和凭据编辑均实测系统预测返回在途与取消。[短拖](screenshots/M06-sheet-short-drag.png) · [恢复](screenshots/M06-sheet-drag-cancelled.png) · [弹层断言](logs/android-goal-sheet-gesture-final.txt) · [日期子页](logs/android-goal-predictive-date-cancel.txt) · [保险箱子页](logs/android-goal-vault-predictive-navigation.txt) | 实体设备的系统导航见真机清单。 |
| M07 | 圆形动作和日期、物品、保险箱表单及备份、分享主操作共用 140 ms 缩放。API 36 日期保存实际记录 1 → .986 → .970，按下时触区仍为 64 × 48 dp，距原边界 1 dp 的点仍可触发。移出和取消回 1，禁用时无缩放或写入。减少动态时首帧到 .97，松手可正常保存。[圆形动作](logs/android-goal-press-motion.txt) · [普通按钮](logs/android-goal-form-press.txt) · [在途](screenshots/M07-android-form-press-middle.png) · [按住](screenshots/M07-android-form-press-held.png) · [释放](screenshots/M07-android-form-press-released.png) | 物理触觉反馈见真机清单。 |
| M08 | API 36 从全部切到生日、纪念日再快速切回全部，选中与数据同步。日期组以 Cubic(.2, .78, .25, 1) 淡入，物品筛选使用整段透明度，均为 220 ms。新测试捕捉颜色反选、实际像素底色（R 约 .929 → .804 → .929）和文字前景。切外观时旧勾、新勾在途透明度 .75、.25。系统减少动态时直接换色，选择照常保存。慢速抽帧，分段沿用组件断言。[颜色过程](screenshots/M08-filter-chip-color-process.png) · [勾选过程](screenshots/M08-appearance-check-process.png) · [新增 Android 断言](logs/android-goal-choice-motion.txt) · [系统减少动态](logs/android-goal-choice-reduced.txt) · [列表筛选](logs/android-goal-result-motion-targeted.txt) · [分段组件](logs/android-goal-results.txt) | 实体设备帧时序见 R01-09。 |
| M09 | 日期筛选无结果使用同一组转场，快速切换后显示最终匹配内容。正常表单保存第一条、确认删除末条后，待子页返回再刷新数据库结果。空态、内容组和重点卡片使用 220 ms 尺寸与淡变。API 36 日期插入在途透明度 .578、删除后空态 .422、退场重点卡片 .886。物品删除后空态和插入时条目分别捕捉到 .095 和 .076，过程只在相关组呈现。从长列表删除第 12 项时保持 1050.70 dp 偏移。Android 截图桥可能取到前一幅已提交帧，中间数值由当帧组件断言提供。[日期原速](motion-m09-date-mutation-realtime.mp4) · [物品原速](motion-m09-item-mutation-confirmed.mp4) · [日期定时](logs/android-goal-date-mutation-featured.txt) · [物品定时](logs/android-goal-item-mutation-motion.txt) · [长列表](logs/android-goal-item-mutation-scroll-confirmed.txt) | 原速录像用于复核行为与画面，掉帧量化见 R01-09。 |
| M14 | API 36 独立 SQLite 20 项记录。网格→列表组高 270.21 → 214.57 → 200 dp，反向在途 251.30 dp。反向中再次选列表最终回到 200 dp，滚动可达第 20 项，存储 ID 顺序保持。系统关闭过渡后双向首帧直接到位。慢速抽帧的截图可能显示前一个已提交的渲染帧，数值以 Flutter 布局断言为准。[原速录屏](motion-stage-2-realtime.mp4) · [高度断言](logs/android-goal-layout-mutation-timing.txt) · [真实系统减少动态](logs/android-goal-result-motion-reduced.txt) · [封面缓存](logs/android-goal-results.txt) | 设备刷新率及 Profile 数据见真机验收清单。 |
| M10 | API 36 上注入首次偏好写入失败，提示从下方进入，测得透明度 .726、位移 3.28 dp。提示位于底栏上方且有 live region，出现时原外观和数据库不变。退场后重新选择，第二次写入独立 SQLite 成功。停留时长、替换不堆叠沿用已有定时断言。[错误画面](screenshots/M10-settings-error-visible.png) · [Android 定时过程](logs/android-goal-shell-feedback.txt) · [组件时序](logs/android-goal-motion-1.txt) · [原生复制](logs/android-goal-vault-clipboard.txt) | 实体设备呈现按真机清单执行。 |
| M11 | API 36 闰年二月每行七列，首日落在本地周起始对应的第 4 列，29 日有效。横向起拖超过阈值后取消仍停 2 月。切到 3 月在途横向量为栏宽的 .058，3 月 31 日可见，反向后仍提交 2 月 29 日。截图按 Flutter 慢速时钟抽取，跨年和回到今天沿用已有证据。[闰年二月](screenshots/M11-calendar-leap-february.png) · [取消后](screenshots/M11-calendar-after-gesture-cancel.png) · [切月过程](screenshots/M11-calendar-march-mid.png) · [定时日志](logs/android-goal-picker-motion.txt) · [跨年](logs/android-goal-date-pickers.txt) | 真机帧时序见 R01-09。 |
| M12 | 提醒时间轮中心行高 44 dp，小时慢拖的偏移从 396 到 454 dp，分钟快甩后选到 10:12，中心误差在 .5 dp 内，弹层顶部稳定。取消保留 09:00，确认把滚轮选值带回提醒。独立回归验证键盘输入 10:25。提醒、闰月和分享开关仍使用 48 × 28 dp 轨道，200 ms 横移 20 dp。[时间轮过程](screenshots/M12-reminder-time-drag.png) · [吸附](screenshots/M12-reminder-time-snapped.png) · [Android](logs/android-goal-picker-motion.txt) · [键盘](logs/android-goal-reminder-keyboard-fallback.txt) · [开关](logs/android-goal-motion-1.txt) · [闰月](logs/android-goal-reminder-calendar.txt) | 真机帧时序见 R01-09。 |
| M13 | 排序模式中，整行 420 ms 长按和手柄即时起拖使用独立触区。API 36 记录邻项位移 0 → 14.47 → 82 dp，拖拽项阴影高度达 3 dp。取消恢复原位和原顺序。系统减少动态时，抽检帧已让出完整一行，拖拽项保持原大小，放下后顺序写入独立库。长按、边缘滚动、写入后冷启及触觉请求沿用原证据。[起拖](screenshots/M13-pins-gap-before.png) · [让位途中](screenshots/M13-pins-gap-middle.png) · [完整让位](screenshots/M13-pins-gap-open.png) · [定时断言](logs/android-goal-pins-gap.txt) · [组件](logs/android-goal-results.txt) · [边缘](logs/android-goal-pins-motion-edge.txt) · [重启](logs/android-goal-pins-restart-confirmed.txt) | 真机触觉反馈和实体边缘拖动。 |
| M15 | Android 连续拖动到 0.32 页时取消并回到第 1 张，超过半页到 0.60 时释放并到达第 2 张。两端正确隐藏对应方向的箭头，单张图不显示箭头和圆点。组件验证箭头和圆点双向推进以及中间进度。[拖动](screenshots/M15-photo-drag-partial.png) · [取消](screenshots/M15-photo-drag-cancelled.png) · [超过半页](screenshots/M15-photo-drag-over-half.png) · [Android](logs/android-goal-photo-markers.txt) · [组件](logs/android-goal-photo-dot-assertions.txt) | 保存原速录屏时仍可继续核对流畅度。 |
| M16 | 可见源照片使用 320 ms 共享元素，原图按比例显示。API 36 已有双指 3.5 倍缩放、水平平移 55 dp 及返回第 2 张的证据。源照片仍挂载、底边在视口上方 12 dp 时，返回切换为原位淡出，中间帧透明度约 .80、位移为 0。回到详情仍是第 2 张，原照片恢复可见时再次使用共享元素。[正常进出](logs/android-goal-photo-viewport.txt) · [双指缩放](screenshots/M16-photo-pinched.png) · [无源淡出](screenshots/M16-hidden-source-fade.png) · [返回后](screenshots/M16-hidden-source-returned.png) · [断言](logs/android-goal-photo-hidden-source.txt) | 实体设备操作列入真机清单。 |
| M18 | 密码揭示时文字淡入 160 ms。长密码在单行横向滚动，重新遮挡和后台锁定立即移除明文。80 ms 定时断言验证透明度约 .5，随后后台首帧已清除测试口令。[日志](logs/android-goal-sheet-vault.txt) | 真机敏感复制和隐私保护。 |
| M21 | 背景切换 200 ms、标识淡变 180 ms、比例变高 270 ms。API 36 取得标识前中后、真实照片淡入约 .10 的中间帧、比例在途高度 540.62 dp。三比例使用同一稳定预览输出，即时关闭标识后的导出也符合完成态。比例切换时工具栏坐标不变，重置恢复默认色和尺寸。抽帧时降速。[标识中途](screenshots/M21-brand-intermediate.png) · [照片中途](screenshots/M21-photo-background-middle.png) · [比例中途](screenshots/M21-photo-ratio-middle.png) · [定向日志](logs/android-goal-share-selection-motion-confirmed.txt) | 真机图库保存由设备清单复核。 |
| M23 | 在 API 36 用系统 `transition_animation_scale=0` 启动，Flutter 媒体查询实际报告减少动态。主题、选择弹层和全屏照片路由的时长为 0，筛选不创建透明度过渡，照片按钮即时换页，全屏 Hero 关闭且返回保留第 2 张。保险箱编辑收到真实系统返回手势，画面只有系统箭头出现，页面不位移、不变淡，取消和完成返回均可用。正常入口的原生身份验证也能打开、取消和重试。测试后恢复原系统设置。[通用断言](logs/android-goal-reduced-motion-confirmed.txt) · [深色](screenshots/M23-android-dark-reduced.png) · [全屏](screenshots/M23-android-photo-reduced.png) · [保险箱](logs/android-goal-vault-predictive-reduced.txt) · [原生认证](logs/android-goal-vault-reduced-native-auth.txt) · [原生认证成功](logs/android-goal-vault-reduced-native-success.txt) | 临时 API 36 AVD 实测成功解锁及重新上锁。实体认证见真机清单。 |
