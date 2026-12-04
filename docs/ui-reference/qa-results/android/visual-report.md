# Android 视觉对照

调试 APK 截图来自 Pixel 7 AVD，API 36，1080 × 2400，Flutter 逻辑视口约 411.43 × 914.29 dp，DPR 2.625。参考截图按原图缩放进行并排比较。日期时钟为北京时间 2026-11-30，应用布局使用 Android 系统 sans-serif 与系统中文回退。除补充深色截图外，下面各图使用浅色。Flutter 渲染截图不包含系统填绘的状态栏图标或底部手势横条。

[14 张参考图与 Android 对照](visual-comparison-current.jpg) · [初次对照](visual-comparison.jpg)

[50 张补充原型状态与 Android 证据索引](supplemental-visual-index.md)

共享浅深色令牌已逐值对照设计系统。标题和子页标题分别采用 30 dp/500 与 16 dp/600，检查的正文、辅助文字和按钮文字对比度均达 4.5:1。导航线性笔画保留已采集的选中过程证据。[样式断言](logs/android-goal-theme-tokens.txt) · [图标线宽](logs/android-goal-nav-stroke.txt)

| 原图 | Android Flutter | 核对与差异 |
| --- | --- | --- |
| QQ20261201-000824.png | [01-date-home.png](screenshots/01-date-home.png) | 已按最终参考重排首页和日期大号倒计时。并排检查发现初始置顶列表漏掉默认排序分支，已改为根据手动顺序或剩余时间分别生成。正常排序下置顶区与普通区独立。 |
| QQ20261201-000915.png | [02 一次性日期表单](screenshots/R01-07-current-02-date-create-once.png) | 名称标签位于输入框上方，三段类型及日期、提醒分组可见。Android 使用本平台的应用栏、键盘及内容间距。 |
| QQ20261201-001031.png | [03-items-grid.png](screenshots/03-items-grid.png) | 两列正方形封面与状态标签。模拟器用独立生成的测试照片，参考图使用另外一组样例。素材和条目顺序造成局部差异。 |
| QQ20261201-001045.png | [04 物品表单](screenshots/R01-07-current-04-item-create.png) | 顶部浅灰虚线卡通往系统相机及相册。名称、购入日和到期日标签分行显示。 |
| QQ20261201-001103.png | [05 生日表单](screenshots/R01-07-current-05-date-create-birthday.png) | 名称标签可见，生日选中后出现历法及日期分组。日期和时间文案由测试时钟决定。 |
| QQ20261201-001142.png | [锁定页](screenshots/V01-01-android-vault-lock-panel.png) · [先前记录](screenshots/06-vault-locked.png) | 锁面板最小高度 430 dp，106 dp 圆角锁底板、两行说明和黑色验证按钮居中。四项导航可用，系统验证提示随 Android 锁屏配置变化。 |
| QQ20261201-001218.png | [07 解锁保险箱](screenshots/R01-07-current-07-vault-unlocked.png) | 标题右侧上锁与新增并排，两者可操作，新增实际打开凭据表单。列表使用虚构账号和测试认证通道。 |
| QQ20261201-001259.png | [凭据详情](screenshots/V04-01-android-credential-detail-layout.png) · [先前记录](screenshots/08-credential-detail.png) | 75 dp 头像使用 23 dp 圆角，30 dp 服务名居中。账号与默认遮蔽的密码同组，删除操作有独立卡片和灰底图标。截图使用测试通道和假账号。 |
| QQ20261201-001316.png | [09-credential-edit.png](screenshots/09-credential-edit.png) | 凭据编辑默认遮蔽密码，保留三行和真实设备保护说明。输入框标签布局采用 Flutter 表单间距，参考中说明文案中的演示语句已移除。 |
| QQ20261201-001347.png | [10-settings.png](screenshots/10-settings.png) | 设有外观、日期与物品、数据与安全、关于四组。启动预览使用正式橙子图标。应用版本取系统构建信息。 |
| QQ20261201-001403.png | [11-appearance-sheet.png](screenshots/11-appearance-sheet.png) | 弹层保留三种外观选项、当前勾选、遮罩、抓手和取消。截图的勾选值由测试初始浅色配置决定。 |
| QQ20261201-001417.png | [12-backup-home.png](screenshots/12-backup-home.png) | 管理首页与口令表单分开，有导出和恢复两个入口。去掉原型演示提示，保留真实说明。 |
| QQ20261201-001427.png | [13-backup-export.png](screenshots/13-backup-export.png) | 加密导出两行口令，主操作和真实状态反馈。截图使用空口令状态。 |
| QQ20261201-001435.png | [14-backup-restore.png](screenshots/14-backup-restore.png) | 真实文件入口和口令要求。没有选择文件或口令为空时，校验按钮禁用。已移除原型示例备份入口。 |

补充证据见 [深色设置](screenshots/settings-dark.png)、[分享编辑器](screenshots/date-share.png) 和 [Android 相册实际写入的 1080 × 1920 PNG](share-output-1080x1920.png)。

当前证据完成了对应页面的模拟器逐张核对。剩余的页面分支、失败和空态、真机字体与系统区域、平台权限和完整动效见验收矩阵。

再次并排复核 14 张确认图时，补拍了三张当前表单图和解锁保险箱图，同时采用已修正的锁定页与凭据详情。其他对照沿用现有截图。文件选择、加密备份等入口按 Android 实际业务状态显示，参考图中的演示说明和示例文件按钮已移除。[补拍断言](logs/android-goal-reference-refresh.txt)

API 36 新增系统界面证据覆盖 [备份保存](screenshots/native-document-save.png)、[备份选择](screenshots/native-document-open.png)、[相机拍照确认](screenshots/native-camera-capture.png) 和 [系统分享](screenshots/native-share-chooser.png)。这些界面由 Android 提供，流程结果见[验证记录](test-report.md)。

### 补充状态对照

| 原型 | Android 截图 | 对照结果 |
| --- | --- | --- |
| P02 搜索 | [无匹配搜索](screenshots/P02-android-date-search-empty.png) | 确认展开、聚焦、筛选、关闭。Android 图选择无匹配输入，原型图是空查询，所以保留的列表内容不同。 |
| P03 日期排序 | [排序弹层](screenshots/P03-android-date-sort.png) | 修正取消与标题区域的对称布局，标题补全为「日期排序」。夹具日期与原型样例不同。 |
| P04 已过去 | [已过去展开](screenshots/P04-android-past-dates.png) | 展开时显示分组数量和列表，折叠隐藏过去条目。夹具只有一条过去日期。 |
| 日期首页补充 | [全部过去](screenshots/D01-14-android-all-past.png) · [读取失败](screenshots/D01-15-android-date-read-error.png) | 用三条全部过去的日期核对分组排序与收起，并验证读取失败后点击重试。 |
| P06 日期详情 | [公历生日](screenshots/P06-android-birthday-gregorian.png) · [农历生日](screenshots/P06-android-birthday-lunar.png) · [普通日期](screenshots/P06-android-date-detail-one-time.png) | 分别检查按录入生日计算目标年龄、生肖、星座。普通日期隐藏三张统计卡。 |
| P07/P17 提醒 | [开启](screenshots/P07-android-reminder-enabled.png) · [关闭](screenshots/P17-android-reminder-disabled.png) · [提前天数错误](screenshots/D11-03-android-reminder-invalid.png) | 将确认从底部移至顶部。关闭时隐藏时间与提前天数。开启时保留默认值、预设与自定义。 |
| P08/P09 分享照片 | [方形预览](screenshots/X01-04-android-lunar-photo-square.png) · [9:16 输出](share-output-lunar-photo-1080x1920.png) | 独立夹具核对实际照片、长标题末尾、农历日期与三位数。三个比例的稳定预览与输出解码像素相同。 |
| 分享背景选中状态 | [自定义色](screenshots/M21-custom-color-selected.png) · [照片](screenshots/P09-android-photo-background-selected.png) | 自定义色和照片都有与实际选择一致的按键高亮与可访问选中状态，重置后回到初始预设。 |
| P11/P12 公历 | [月历](screenshots/P11-android-gregorian-calendar.png) · [滚轮](screenshots/P12-android-gregorian-wheel.png) | 用真实滚动操作选日，跨年与返回今天通过。截图基准日期为 2026 年 12 月。 |
| P14–P16 历法与农历 | [历法弹层](screenshots/P14-android-calendar-type.png) · [农历表单](screenshots/P15-android-date-lunar-form.png) · [农历滚轮](screenshots/P16-android-lunar-wheel.png) | 历法切换保留名称草稿，农历使用独立滚轮及闰月开关，取消后未写入测试库。 |
| P19 物品列表 | [列表](screenshots/P19-android-items-list.png) | 有购入日期和无购入日期的两条夹具同时存在，切换到列表后偏好写入 SQLite。 |
| I01 物品尺寸、到期与照片异常 | [双列网格](screenshots/I01-02-android-item-grid-geometry.png) · [列表与已恢复照片](screenshots/I01-05-android-item-photo-recovered.png) · [筛选无匹配](screenshots/I01-08-android-item-filter-no-match.png) | 双列照片等宽且为正方形，列间距 11 dp、卡片圆角 20 dp，列表缩略图 56 dp。独立夹具显示五种到期标签，且损坏照片和无照片使用不同图标。 |
| M09 日期与物品增删 | [日期原速](motion-m09-date-mutation-realtime.mp4) · [物品原速](motion-m09-item-mutation-confirmed.mp4) · [物品删除终态](screenshots/M09-item-delete-end.png) · [物品首次保存终态](screenshots/M09-item-insert-end.png) | API 36 使用独立 SQLite。空库和有记录之间切换，旧内容退场期间禁用交互。 |
| S01 紧凑标题与短视口 | [日期](screenshots/M04-date-scrolled.png) · [物品](screenshots/M04-item-scrolled.png) · [保险箱](screenshots/M04-vault-scrolled.png) · [小屏设置末行](screenshots/S01-04-settings-last-row-short-viewport.png) | API 36 的标题居中，日期与物品为 1080 × 2400 像素，保险箱和设置为临时 1080 × 1850，密度均为 420 dpi。设置末行滚到导航上方。保险箱使用虚构凭据和认证通道替身。 |
| M10 设置保存失败 | [提示显示](screenshots/M10-settings-error-visible.png) · [退出后](screenshots/M10-settings-error-cleared.png) | API 36 真实设置页上的独立写入失败夹具。提示位于底栏上方，页面保持原外观。 |
| M11/M12 月历与提醒时间滚轮 | [公历闰日](screenshots/M11-calendar-leap-february.png) · [正常入口时间轮](screenshots/M12-reminder-time-normal-entry.png) | 七列闰年日历用于布局检查。正常 APK 上从新建日期进入提醒，默认滚轮为 09:00，键盘输入按钮可见。 |
| D06 详情大卡、快捷入口与日期信息 | [闰月纪念日详情](screenshots/D06-01-android-lunar-detail-hero.png) · [首页提醒行](screenshots/D01-12-android-date-row-reminder.png) | API 36、411.43 dp 宽、浅色、独立 SQLite，日期固定为 2026-01-01。按 P06 检查居中事件名、独立状态、96 dp 倒计时和等宽三卡。Android 本地化日期与星期同一行，下一行显示原始农历及闰月。日期信息与红色删除分组清楚。 |
| I04 物品编辑表单 | [顶部结构](screenshots/I04-01-android-item-edit-initial.png) · [横向照片条](screenshots/I04-03-android-item-photo-strip.png) · [首次写入失败](screenshots/I04-04-android-item-edit-failed.png) | API 36、411.43 dp 宽。五张夹具图横向滚动，购入与到期字段保持在名称组下方。保存失败保留原草稿。 |
| T01 设置首页、外观与系统栏 | [确认图 10](../../reference/user-approved/10-settings.png) · [正常入口浅色](screenshots/T01-01-android-settings-actual-version.png) · [正常入口深色](screenshots/S01-09-android-system-dark-bars.png) · [外观勾选](screenshots/T01-02-android-appearance-dark-checked.png) | 四组、32 dp 图标底板、18 dp 图标、缩进分割线及预警说明。关于行读取实际安装版本。1080 × 2400、420 dpi 正常 APK 的状态栏和手势横条在浅色用深色像素，在深色用浅色像素。 |
| D01 日期首页重点卡 | [置顶和几何](screenshots/D01-02-android-date-home-pinned-geometry.png) · [过去的置顶](screenshots/D01-04-android-date-home-pinned-past.png) · [跨午夜后](screenshots/D01-01-android-date-home-cross-midnight.png) | API 36 独立库，浅色。确认卡片标题、数字单位、日期与星期居中，右箭头不挤占中轴。跨日后今天不带单位。 |
| S01-03 导航与安全区 | [日期](screenshots/M02-nav-contract-date.png) · [物品](screenshots/M02-nav-contract-item.png) · [保险箱](screenshots/M02-nav-contract-vault.png) · [设置](screenshots/M02-nav-contract-settings.png) · [三键模式 Flutter 安全区](screenshots/S01-03-android-three-button-inset.png) | 四项宽约 93.36 dp，图标在文字上方。滑块宽等于一项。手势模式留给系统 24 dp，切换三键后留给系统 48 dp。 |
| P20–P22 物品照片 | [购入日期详情](screenshots/P20-android-item-purchased.png) · [第 2 张](screenshots/P21-android-item-second-photo.png) · [全屏](screenshots/P22-android-item-photo-fullscreen.png) | Android 断言详情轮播为 4:3，第 2 张末尾隐藏下一张按钮，全屏返回后保留页码。图片使用两张纯色测试图。 |
| P23–P25 到期 | [无照片到期详情](screenshots/P23-android-item-expiry.png) · [直接设置](screenshots/P24-android-item-expiry-direct.png) · [推算](screenshots/P25-android-item-expiry-calculated.png) | 夹具保质期 1 月，详情显示 29 天并隐藏照片区域。切到直接设置后取消，独立数据库中的原记录未变。 |
| P27 照片来源 | [照片来源](screenshots/P27-android-item-photo-source.png) | 原生相机和相册操作另有专项结果，这组证据覆盖进入来源弹层和取消。 |
| P39 应用时区 | [时区弹层](screenshots/P39-android-timezone-sheet.png) | 标题居中，保留北京时间、跟随手机时区与当前勾选。 |
| P36–P38 跟随系统深色 | [设置](screenshots/P36-android-system-dark-settings.png) · [日期](screenshots/P37-android-system-dark-dates.png) · [物品](screenshots/P38-android-system-dark-items.png) · [锁定保险箱](screenshots/T01-08-android-system-dark-vault.png) · [公历弹层](screenshots/T01-08-android-system-dark-date-sheet.png) | 在运行中切换 Android 夜间模式，五个状态使用深色主题。已解锁保险箱和更多暗色子页另查。 |
| P30–P33/P50 深色保险箱 | [列表](screenshots/P30-android-dark-vault.png) · [空态](screenshots/P50-android-dark-empty-vault.png) · [详情](screenshots/P31-android-dark-credential-detail.png) · [新增](screenshots/P33-android-dark-credential-create.png) · [编辑](screenshots/P32-android-dark-credential-edit.png) · [删除弹层](screenshots/V04-05-android-dark-delete-confirm.png) | 所有图片使用独立数据库、虚构数据及通道替身。详情以遮蔽状态拍摄。 |
| P44 深色替换确认 | [整体替换](screenshots/P44-android-dark-replace-confirm.png) · [错误口令](screenshots/B01-06-android-backup-wrong-passphrase.png) · [取消导出](screenshots/B01-02-android-export-cancelled.png) | 独立测试库上的真实备份页面，替换前可先导出，返回重新确认。 |
| P40 到期预警 | [预警弹层](screenshots/P40-android-warning-sheet.png) | 按原型在顶部并列取消、标题、完成，下方显示提前天数和影响范围说明。 |
| P45 设备身份保护 | [设备保护页](screenshots/P45-android-device-security.png) | 盾牌使用独立白色圆角底板，标题和真实系统说明位于其下。 |
| P46 关于莫忘 | [关于页](screenshots/P46-android-about.png) | 按原型分开名称和真实版本卡、离线说明。版本来自 Android 构建。 |
| P47 启动画面预览 | [预览页](screenshots/P47-android-launch-preview.png) | 继续使用正式橙子图标，增补「返回设置」操作。 |
| P48 空日期 | [空日期](screenshots/P48-android-empty-dates.png) | 补齐筛选、空态说明及全宽新增操作。 |
| P49 空物品 | [空物品](screenshots/P49-android-empty-items.png) | 补齐空态说明及全宽新增操作，使用独立空数据库。 |

### 深色页面与弹层补拍

API 36 验收了实际深色底色、卡片及弹层表面。25 张新增画面来自同一轮独立库用例；此前四首页、公历弹层和保险箱各状态继续沿用。[画面清单与定向断言](logs/android-goal-dark-surfaces-full.txt)

| 模块 | 当前画面 |
| --- | --- |
| 日期与提醒 | [新建](screenshots/T01-08-dark-date-create.png) · [编辑](screenshots/T01-08-dark-date-edit.png) · [排序](screenshots/T01-08-dark-date-sort.png) · [历法](screenshots/T01-08-dark-calendar-type.png) · [农历](screenshots/T01-08-dark-lunar-wheel.png) · [提醒关闭](screenshots/T01-08-dark-reminder-disabled.png) · [提醒开启](screenshots/T01-08-dark-reminder-enabled.png) · [时间轮](screenshots/T01-08-dark-reminder-time.png) |
| 分享 | [编辑器](screenshots/T01-08-dark-date-share-editor.png) · [炭黑背景](screenshots/T01-08-dark-share-charcoal.png) · [自定义色](screenshots/T01-08-dark-share-custom-color.png) |
| 物品 | [新建](screenshots/T01-08-dark-item-create.png) · [编辑](screenshots/T01-08-dark-item-edit.png) · [照片来源](screenshots/T01-08-dark-item-photo-source.png) · [到期直接设置](screenshots/T01-08-dark-expiry-direct.png) · [保质期推算](screenshots/T01-08-dark-expiry-calculated.png) |
| 设置 | [外观](screenshots/T01-08-dark-appearance.png) · [时区](screenshots/T01-08-dark-timezone.png) · [到期预警](screenshots/T01-08-dark-expiry-warning.png) · [设备保护](screenshots/T01-08-dark-device-security.png) · [关于](screenshots/T01-08-dark-about.png) · [启动预览](screenshots/T01-08-dark-launch-preview.png) |
| 备份 | [管理](screenshots/T01-08-dark-backup-home.png) · [导出](screenshots/T01-08-dark-backup-export.png) · [恢复](screenshots/T01-08-dark-backup-restore.png) |
