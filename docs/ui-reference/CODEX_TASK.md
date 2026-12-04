# 莫忘 Remember · Android 优先 UI 精确复刻与完整动效实施任务书

**版本：2026-12-01 / Android-first 全新交付基线。旧交接包、旧 CODEX_TASK、旧 UI 实现全部作废为设计依据。本目录是完整的新交付包。验收严格分两阶段：先 Android，Android 正式通过且用户明确确认后才开始 iOS。**

## 0. 你的角色和任务

你是负责 Flutter 产品实现、设计系统、交互动效和回归测试的工程师。用户已经通过多轮设计确认，最终认可 `reference/remember_apple_typography_refined.html` 以及 `reference/user-approved/` 内的 14 张截图。不是请你重新设计，也不是请你制作另一个风格类似的应用。**当前第一阶段唯一的实现与验收平台是 Android。** 将用户批准的视觉和交互准确迁移到 Flutter 共享 UI 层，并完成 Android 原生能力与 Android 验收；保护现有 iOS 工程和跨平台架构，但 iOS 专属适配、构建、模拟器/真机测试及验收全部留到第二阶段。

前一次实施未完整复刻页面，尤其遗漏动效。本次必须有逐页、逐状态、逐动效的可核验证据。不得以“风格基本相似”“已完成 UI 重构”“flutter analyze 通过”代替验收。截图不等于动效证据。计划不等于代码。未验证不等于已通过。Android 和 iOS 必须分阶段验收，不能用 Android 通过推定 iOS 通过，也不能把 iOS 延期项目算作 Android 失败。

## 1. 输入文件、权威次序、禁止事项

必须完整阅读本目录全部规范：

- `reference/user-approved/`：本次用户亲自提供的 14 张最终截图，最高视觉优先级，文件未裁切、未改色、未重新压缩。其原始名称/尺寸/hash 见 `spec/user-approved-manifest.json`。
- `reference/remember_apple_typography_refined.html`：最终交互原型原件。完整阅读所有 HTML、CSS（包括末尾 Typography refinement v2 与媒体查询）、JS 模板、路由、状态、事件、图标路径和动画。打开浏览器实际体验。没有用户截图的页面，以此作为视觉基准。
- `reference/prototype-captures/`：从上述 HTML 实际渲染出的补充状态截图；不是 Flutter 实现结果，也不是用户对每一张额外截图的独立批准。用于帮助定位细节。文件和渲染范围见 `spec/capture-manifest.json`。
- `spec/DESIGN_SYSTEM.md`：最终色彩、字体、几何、组件、布局与适配规范；`spec/computed-style-reference.json`（若提供）记录浏览器的最终级联计算值，以对应 viewport 为条件，不是 Flutter 的固定像素处方。
- `spec/SCREEN_CONTRACTS.md`：所有页面、子页面、弹层、分支、操作与真实业务接入说明。
- `spec/MOTION_CONTRACTS.md`：动画、时长、曲线、反向过渡、手势、减少动态效果、证据要求；全部是工程验收范围。明确区分 HTML 已有表现和用户批准的 Flutter 增强。
- `qa/ACCEPTANCE_MATRIX.tsv`：逐条验收的初始清单；`qa/VERIFICATION_PROTOCOL.md`：如何生成可重复截图、差异报告、帧序列和测试报告。
- `UI.txt`：原项目的 UI 与原生资源索引，实际代码以当前 checkout 为准。
- `reference/original-references/`：老 UI 与分享参考图，只供业务和历史说明，不是最终视觉基准。

**阶段范围：** 本目录除 `IOS-P2-*` 行外，现有验收矩阵条目均属于第一阶段 Android 验收。第二阶段 iOS 条目在 Android 阶段全部标记为 `DEFERRED`。不得自动启动第二阶段；必须先达到 `PHASE_GATES.md` 的 Android Gate，再等待用户明确授权。共享 Flutter UI 的设计规范可供两平台复用，但当前所有视觉证据、原生行为证据和验收结论只针对 Android。

优先级：用户新截图的外观 > 最终 HTML 的真实级联样式/行为 > 补充渲染与本任务书的推导。现有仓库 ADR、真实业务规则、安全约束与用户已保存数据优先于任何原型模拟逻辑。发现冲突时记录具体证据，选择不破坏业务且最接近批准设计的实现；真正涉及产品语义、安全协议或重大数据迁移的冲突才请求决策。不要再次询问已经锁定的颜色、布局、字体、导航、置顶、照片、分享等偏好。

禁止：WebView、截图当背景、假状态栏、假 Home 指示条、手机外框、桌面原型介绍栏、伪造样例业务记录、假成功、伪造测试、假认证、伪造系统通知或备份；禁止把默认 Material 组件外观直接当成最终效果；禁止为配合截图而降低数据保护、关闭测试、硬编码日期或示例账号；禁止以相近而非准确为理由随意更改视觉。允许保留 MaterialApp 和适合的 Flutter 基础组件作为技术载体，但必须实现指定外观。所有交互均须可用且可达。

## 2. 仓库基线与安全操作

目标仓库：https://github.com/Ppxh123/Remember 。用户说明删除了整个文件夹，旧交付作废；不可据此假定 GitHub 分支已重置或远程数据已删除。先确认实际 checkout 是否存在、`git remote -v`、`git status --short --branch`、`git log -8 --oneline`、当前 HEAD、`flutter --version`、`flutter devices`。如果用户在全新目录工作，使用该仓库的最新可信基线，按现有分支和仓库规则操作；不要擅自 `reset --hard`、强推、清除未提交改动或删数据。若尚未 clone，在用户允许的工作目录 clone；保留正常源代码、数据库、原生工程和测试。之前失败的 UI 不是设计依据，但仍可复用经证明正确的业务实现/组件，不能因为旧设计作废而破坏有效逻辑。

完整阅读当前 `AGENTS.md`、`CONTEXT.md`、`README.md`、`docs/agents/domain.md`、`docs/agents/issue-tracker.md`、`docs/agents/triage-labels.md`、全部相关 ADR，检查当前 `pubspec.yaml` 与测试目录。历史基线曾使用 Flutter 3.44.6、Dart、sqflite、lunar、timezone、flutter_local_notifications、image_picker、sodium_libs；不要把历史版本当作当前 checkout 的已验证事实。

历史代码路径索引：`lib/app/remember_app.dart`、`home_page.dart`、`app_calendar.dart`、`time_zone_dialog.dart`；`lib/dates/date_page.dart`、`date_form.dart`、`lunar_date_dialog.dart`、`date_entries.dart`、`lunar_date.dart`；`lib/items/items_page.dart`、`item_form.dart`、`item_expiry_dialog.dart`、`item_photo_picker.dart`、`item_entries.dart`、`item_expiry.dart`；`lib/vault/vault_page.dart`、`credential_vault.dart`；`lib/reminders/reminder_dialog.dart`、`reminders.dart`、`notification_delivery.dart`；`lib/backup/backup_page.dart`、`restore_page.dart`、`backup_exporter.dart`、`backup_importer.dart`、`backup_format.dart`、`backup_records.dart`、`backup_snapshot.dart`；`lib/storage/`；Android/iOS DeviceVault 和 BackupDestination；原图标及启动资源。以实际目录为准，不强制沿用旧 UI 文件布局。**第一阶段只实现和验收 Android 原生分支；不得删除、清空或擅自重构 `ios/`，不得改动 iOS 签名、权限描述、entitlements、storyboard、原生认证/备份实现来规避当前验收。** 若共享依赖变更不可避免地影响 iOS 工程，记录变更原因与后续验证项，不得宣称 iOS 已验证。

先运行可执行的基线测试并记录原始失败。按 AGENTS.md 的 Issue 规范跟踪实施；不要未经授权推送、合并或关闭 issue，按仓库要求汇报并确认推送目标。不得改掉 AGENTS.md 来规避规则。

## 3. 已锁定设计（不得自由改写）

- Apple 原生应用为视觉参考；应用层视觉规范保持跨平台可复用，但第一阶段只在 Android 上实现并验收，系统交互使用 Android 原生能力。极致黑白灰，红/橙/绿只用于语义状态；橙子品牌主体是图标例外。自动跟随系统并可手动切换浅色/深色。
- 四个底部 Tab 固定顺序：日期 / 物品 / 保险箱 / 设置。首次启动直接日期页。悬浮玻璃导航、滑动选中胶囊。主页面大标题优先，右上角圆形新增。子页面独立居中导航标题，无悬浮 Tab 遮挡。
- 日期浅色重点卡片（深色随主题）。顶部标签左、图标右；核心事件名称+状态、数字+单位、目标日期居中。多置顶独立分组在即将到来之上，默认按剩余时间，手动排序持久化，重点卡片取第一个；无置顶取最近未来/当天，无未来隐藏重点卡片。独立日期详情；已过去默认折叠；筛选、搜索、排序。
- 物品默认双列等宽正方照片网格，可切换紧凑列表；搜索、状态筛选；详情顶部照片轮播及全屏查看、重点数字；表单顶部添加照片；预警默认 7 天可配置，不影响提醒。
- 保险箱统一全局主题；进入时尝试系统认证，取消后停留锁定页、可手动重试；服务首字头像、搜索、独立凭据详情、密码默认遮蔽、复制、编辑与删除；退出保险箱或应用后台自动锁定。
- 设置原生分组；备份与恢复独立管理首页、独立导出/恢复页；校验与替换安全流程不可删。日期详情分享/存图合并到一个编辑页面；预设/自定义颜色、背景图片、比例、标识、重置；真实系统分享及保存相册。
- 字体不是全细也不是全粗。以最终 HTML Typography refinement v2 生效规则为基准：400/500/600；主标题 Medium、关键事件标题 Semibold、大数字 Medium、普通信息 Regular/Medium，辅助信息保持对比。禁止重新使用老 750、700 全局粗体方案或过细方案。
- 保留现有橙子主体，不得用 Emoji 作为生产图标。外围与启动页允许重构；图标具体设计若原素材不可分离，应先保留已有主体和资源，记录限制，不能擅自换图。
- 克制 Apple 动效、触觉反馈、减少动态效果。功能层必须真实，动效层必须可测。

## 4. 实施顺序（每个阶段有证据，不是止步于计划）

### Gate A：基线与覆盖图

阅读全量参考，运行原型，列出所有 `routes`、主 Tab、`openSheet`/`choiceSheet`/`confirmSheet`、`handle` 的实际 action、输入事件、CSS 动画和手势。对照 `qa/ACCEPTANCE_MATRIX.tsv`，增补发现的状态。建立 `docs/ui-reference/qa-results/android/`，写 `baseline.md`、`coverage.tsv`（保留原始条目，追加 current_file / test / evidence / status / deviation）。状态允许 NOT_STARTED、IN_PROGRESS、PASS、FAIL、BLOCKED、NATIVE_DIFFERENCE、NOT_APPLICABLE、DEFERRED。`DEFERRED` 仅用于 `IOS-P2-*` 第二阶段条目；所有第一阶段 Android 条目不得用 DEFERRED。NATIVE_DIFFERENCE 与 NOT_APPLICABLE 必须给出理由，不得当作自动通过。不要只写矩阵然后停下；继续执行。

### Gate B：设计系统和全局框架

建立强类型主题/设计 tokens（可用 ThemeExtension），统一颜色、字体、间距、圆角、线性图标、玻璃材质、阴影、布局、按压、路由和 modal transition。统一组件：PageShell、LargeHeader、SubHeader、FloatingNav、GroupedSurface、SettingRow、DateRow、CountdownHero、SegmentedControl、FilterChip、StatusTag、SearchField、PhotoCard、BottomSheet、Pressable、Toast、EmptyState、SafeArea 等（名称可调整）。要求将动效同时落实到组件，不可拖到最后假补。运行浅/深色、主导航、系统返回、键盘/安全区、字体放大测试。

### Gate C：日期模块

按 SCREEN_CONTRACTS 的 D 系列完整实现首页、搜索、筛选、排序、置顶长按拖动、已过去折叠、详情、增改删、公历/农历、提醒。实现数据持久化与兼容迁移（若已有则复用），保证 reminder reschedule/cancel 的一致性。先对照 01/02/05 用户截图，再对照其他渲染状态。录制置顶排序与日历滚轮动效。

### Gate D：物品模块

实现网格/列表、搜索、筛选、状态标签、详情、照片轮播、全屏缩放、创建/编辑/删除、拍照/相册、到期两种模式、提醒、空/异常状态。图示只是测试素材，正式应用展示真实照片。对照 03/04 用户截图。录制网格切换、照片进入/返回、到期抽屉。

### Gate E：保险箱

实现锁定、原生认证（包括取消/失败/未设锁屏）、解锁列表、详情、编辑/新增、删除、复制、密码遮蔽、后台自动锁。路由内部页面算保险箱安全域，切出域即锁，不应为每次内部详情跳转重复认证；但进入后台必须失效并清除敏感页面。系统认证弹窗本身导致的生命周期变化需要按原生服务正确区分，防止错误解锁和循环认证。对照 06/07/08/09 截图，录制应用内动效，原生系统弹窗接受平台合理差异。

### Gate F：设置、备份、分享和品牌

实现设置分组与外观、时区、到期预警选择；独立备份管理、导出和恢复，真实 native file picker、口令、校验、确认、回滚与通知恢复；统一分享编辑页、真正 PNG、系统分享和存相册；关于、安全说明、启动页。不得在生产模式留“演示数据”“使用示例备份”“模拟验证成功”等按钮或提示。对照 10–14 新截图；允许移除其演示专用行及留白的相应变化。真实 API 的成功/失败/取消要可见且可恢复。

### Gate G：Android 全量验证、修正与交付

根据验收矩阵中所有第一阶段条目逐项跑 Android 测试、操作、截图和动效证据。逐页发现差异→修正→重新截取。主要页面没有 Android 截图或动效没有 Android 帧序列/测试时不得标 PASS。必须覆盖 Android 模拟器与至少一台真实 Android 设备；Android 原生认证、通知、照片、文件选择、分享、保存相册、生命周期与系统导航要有真实设备证据。执行全部可用测试，记录命令、退出码、日志、Android 设备型号/API level/屏幕参数与未验证项。**本阶段不运行 iOS Simulator、不做 iOS 真机验收，不要求 iOS 验收截图。** iOS 专属条目保持 DEFERRED。持续执行可独立完成的 Android 内容；遇到环境/权限/业务冲突记录阻塞，不虚构结果。若工具会话中断，保存进度与剩余任务，下一次恢复而非宣布完成。

### Gate H：Android 正式验收门禁

按 `PHASE_GATES.md` 检查 Android 阶段全部硬性标准。不得仅因开发者认为完成而自行进入 iOS。Android 阶段报告、全部证据和未完成项交给用户审核；只有用户明确确认 Android 验收通过，才可以启动第二阶段 iOS。

## 5. 不可破坏的领域规则与数据边界

- 首次启动无登录、可离线；不增加网络依赖来加载关键 UI、字体、图标或记录。原数据源 SQLite；UI 经现有仓库/服务层访问。日期和时区由 AppCalendar/相关 service 统一，不在 Widget 中重新手算农历、日期边界或时区。默认北京时间、可跟随设备；时区/跨日/设备恢复触发倒计时与提醒重算，原始日期不变。
- 生日、纪念日按原历法重复；闰月原始属性保留；无对应闰月取普通同名月；不足天数取月末；农历录入 1901–2100；一次性不重复。目标生日年龄/生肖/星座遵循明确历法与目标日期定义，避免假计算或错误年份；不能改变原始记录。
- 物品只有名称必填，日期和照片可稍后补；照片原始数据持久化、移除/删除一致；保质期天/月/年按已有规则推算，清除到期日同时清除相应提醒；更新到期/日期/删除时同步通知；申请权限、拒绝或过去时间不得伪称安排成功。
- 密钥、明文、口令、照片不得进入日志、截图测试真实账户、崩溃报告或不安全缓存。严格遵守 ADR 0002；加密存储，真实设备认证，离开/后台重锁、应用切换器遮挡；包含凭据的备份独立认证，不借用列表解锁状态。复制只在有效会话中执行，平台支持时使用敏感剪贴板标记/合适清除策略，不能误删用户后来复制的数据。所有异步回调检查会话/路由有效性，后台不能恢复解锁页面。
- 备份 `.remember` 保持 ADR 0001 兼容（REMEMBER 标识、版本、Argon2id、XChaCha20-Poly1305 Secretstream、校验与原子替换）；沿用 exporter/importer、文件选择器、加密与流式读写，恢复后重新建立设备保护并安排通知。不要因新增置顶/主题/布局设置而随意修改文件格式。需要持久化新增字段时做兼容迁移、定义旧备份缺省值，明确备份是否包含及版本策略；任何不能兼容的新格式/安全架构决策必须明确处理，不得静默破坏。验证取消、损坏、错误口令、写入失败、恢复事务回滚和既有备份格式兼容。第一阶段在 Android 上验证导出/导入、旧文件兼容和数据恢复；Android↔iOS 真实设备互通验收列入第二阶段，不得据 Android 测试推定跨平台互通已通过。
- 真实分享使用单一布局生成可分享 PNG，1080×1080 / 1080×1350 / 1080×1920；预览与输出保持一致（原型 canvas 与 DOM 存在轻微布局差异，生产应解决而非复制缺陷）；调用原生分享和相册写入，处理权限拒绝和取消，实际成功才提示。不要分享凭据明文。
- 新增功能与原项目已有功能区分：编辑/删除/多置顶和排序、搜索/筛选、偏好、分享等先检查当前 repo 支持程度；缺的实现真实 repository API、迁移与回归，不允许仅给 UI 加假按钮。需要改变 ADR 或不可逆数据语义时按项目规则处理。

## 6. 最终交付及硬性完成定义

第一阶段在 `docs/ui-reference/qa-results/android/` 输出（第二阶段未来单独使用 `docs/ui-reference/qa-results/ios/`，不得混写）：
1. `coverage.tsv`：全部状态、组件和动效都有对应实现与证据；不得删除未通过项。
2. `visual-report.md`：新截图原文件名、HTML capture、Flutter 实际截图路径、设备/viewport/字体/主题/fixture、关键尺寸和逐项差异、修正记录。
3. `motion-report.md`：逐动效触发、正向/反向、中间帧、实际实现时长/曲线、手势取消、reduced motion、帧性能和证据。
4. `test-report.md`：完整命令、结果与日志路径，现有/新增测试、真实权限和平台状态，模拟器与真机未验证范围。
5. `migration-report.md`：新增数据、schema version、迁移、旧备份兼容、真实加密验证；无改动也写明。
6. `summary.md`：文件变更、新依赖理由、保留功能、剩余差异和阻塞，按 AGENTS.md 汇报提交与推送。

**第一阶段 Android 完成标准：** 14 张用户图逐一核对 + 所有额外页面/弹层/状态逐一验证 + M01–M23 全部有 Android 测试或实际过程证据 + Android 真实业务/存储/安全流程未退化 + 浅深色与 Android 可访问性通过 + Android 模拟器和真实设备验证 + 原有及新增测试通过（或明确记录真实阻塞）。第一阶段矩阵中不得残留 NOT_STARTED、IN_PROGRESS、FAIL 或 BLOCKED；NATIVE_DIFFERENCE / NOT_APPLICABLE 仅可在理由充分且不影响功能时保留。所有 IOS-P2 条目必须保持 DEFERRED。任何未完成、未验证、仅做了静态 UI 的项目不可宣称 Android 验收通过。**即使 Android Gate 满足，也必须等待用户明确确认，不能自动开始 iOS。** 先审计，直接持续实施；不再进行设计访谈。不要用一段漂亮总结代替实际文件和证据。
