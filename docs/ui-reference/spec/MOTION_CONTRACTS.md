# Motion Contract · 动效执行与验收（不可选，第一阶段 Android）

动效是用户明确确认的核心范围。**M01–M23 第一阶段必须全部在 Android 实现并验收；本阶段不要求 iOS 录屏、iOS 中间帧或 iOS 性能结论。** Android 通过并经用户签收后，第二阶段再按 iOS 原生行为复核并适配相同动效目标。先在设计系统建立可测试 token，再接入每个交互。区分 **H（HTML 源码已有的可观察动画/过渡）** 与 **F（用户已批准的 Flutter 动效补足，如拖拽让位/照片 Hero/列表过渡；HTML 有行为但可能无连续动画）**，不得声称 HTML 中所有 F 已实现。必要时用 Flutter 内置 AnimationController、Tween、CurvedAnimation、PageRouteBuilder、AnimatedAlign/Positioned、AnimatedContainer、AnimatedSwitcher、AnimatedSize、ReorderableListView、PageView、Hero、InteractiveViewer 等；技术名称非强制，效果与可靠性强制。原型不需要整页每次更新都重播入场；Flutter 必须避免闪烁。

## 时间/曲线 token

原型 `--ease: cubic-bezier(.2,.78,.25,1)` 对应 Flutter `Cubic(0.2,0.78,0.25,1.0)`；导航专用 `Cubic(.2,.8,.25,1)`；sheet 专用 `Cubic(.2,.85,.25,1)`。其他未声明曲线 CSS 默认 ease `Cubic(.25,.1,.25,1)`。方向反转自然，打断从当前动画值继续。时长是目标值，正常设备实现误差应≤一帧（60Hz约16.7ms）或说明系统路由例外；不得用等待定时器替代动画/真实处理。reduced motion 下仅非必要动效缩短/取消，保留状态和安全。不能阻塞正常触摸、返回、滚动。动画不用全局频繁重建业务数据或读取数据库。

| ID | 类型 | 动画契约 | 验收观察 |
|---|---|---|---|
| M01 | H | screen enter 270ms，初 opacity .45，translateY +7→0，--ease；Tab/子页面进入用淡入+小位移，详情返回方向自然 | 0/约135/270ms 三帧可见实际变化，结束 opacity1/offset0；只在路由/Tab变化触发，不在搜索打字时重播 |
| M02 | H | 导航 pill 300ms Cubic(.2,.8,.25,1)，左5、宽1/4；图标颜色与文字选中随 180–200ms 过渡，线宽1.65→2 | 0/150/300ms 滑块横向连续穿过，不只换色；快速日期→设置→物品重定向，无跳回旧位置 |
| M03 | H | 进入子页 nav translateY +95、300ms，opacity→0 200ms；返回从当前位置反向，hidden 禁 hit/semantics | 子页不遮挡工具栏；返回选中正确、无突然跳出；系统返回/取消均正确 |
| M04 | H | scroll>75 紧凑 header opacity 0→1 200ms，背景 glass blur22/细分隔；回顶部反向，隐藏时不拦点击 | threshold 前后，慢滚/快滚/返回顶部；标题居中、新增可用，无重复大标题遮挡 |
| M05 | H | sheet overlay 黑#0006 opacity 0→1 250ms；panel translateY 从自身100%→0 360ms Cubic(.2,.85,.25,1)，上圆角32、grabber、max88%；关闭反向、遮罩/内容同步 | 打开/关闭 0/180/360ms，背景仍可见，完成后真正移除 overlay，系统返回/取消/点遮罩（安全不可中断操作除外） |
| M06 | F | sheet 拖动关闭/手势取消：跟随手指，合适阈值（约1/3高度或速度）、回弹低幅无明显过冲，释放约220–360ms，取消恢复原位。滚轮与内容滚动不能误触关闭；subpage 返回转场支持平台返回手势 | 慢拖低阈值回位、快速拖关闭、滚轮内滚动不误关闭，关闭期间再次打开无重复 modal |
| M07 | H | 按钮 down scale .97，140ms；背景/文字变化200ms；up/cancel scale1；选中/禁用态不延迟实际事件 | down 中间帧、松手、移出取消；控件按压实际变化，hit target不缩小；禁用不触发、勿整页缩放 |
| M08 | H/F | chips 色200ms，seg active 白底/轻影随选择，Flutter 建议 200–260ms 平滑滑动；单选勾状态过渡；筛选内容变化约180–240ms crossfade/size（避免大列表每行重播） | 切换全部→生日、物品已过期；选中与数据同步；快速切换最终一致；seg 从一次性→生日、显示历法行 |
| M09 | F | 展开/折叠已过去、提醒开关字段、表单附加行、空状态、删除/插入：180–260ms AnimatedSize/AnimatedSwitcher，必要时局部淡入；列表保持滚动位置，布局不突变 | 展开/收起、提醒 on/off、一次性→生日、搜索空/有结果；不出现 overflow、重复事件 |
| M10 | H | Toast 从 Y+12/opacity0 到0/1，250ms，约2300ms显示再反向；位置相对底栏/安全区；同类提示更新不堆叠；错误消息可用 Semantics live region | 复制/保存/失败触发，0/125/250ms；显示后消失；提示为真实结果；不盖住关键操作或输入 |
| M11 | F | 公历月份切换 220–270ms 轻横移/淡入；选中日 120–180ms fill/scale轻变；跨月年和模式切换保留选择 | 前后月、跨年、今天、选中；无日历格闪动/重复；手势取消恢复 |
| M12 | H/F | 滚轮 HTML 172高、44 item、scroll-snap；Flutter 真正惯性、吸附中心，选中高亮与上下衰减，滚动结束选值正确；time picker 等效；开关 track/knob 200ms，位移20dp（48×28） | 慢滚、快甩、停止、选年后月日校验、闰月开关、reminder toggle；选值与视觉一致，不是 Dropdown；手指拖动不误关 sheet |
| M13 | F | 置顶长按约420ms 或 handle 起拖，代理 scale1.02–1.04/轻阴影，邻项约180–250ms 平滑让位，边缘自动滚动；放下归位200ms；取消恢复、成功持久化；可轻触觉 | 长按→拖起→跨过一项→放下→重启顺序；至少三帧体现邻项让位；过滤禁拖时清楚说明；无误触详情 |
| M14 | F | 物品网格/列表切换约240–300ms 局部淡入+连续布局（可共享缩略图/布局动画）；filter/search 更新不重置业务数据、滚动合理 | grid→list→grid，观察中间帧，不闪黑/白屏；照片身份一致；快速切换不重复加载 |
| M15 | H/F | HTML 照片左右触摸/按钮切页行为；Flutter PageView 手势连续，程序切页约260–320ms，分页 dots 180ms；图片加载避免闪烁 | 滑动跨越半页中间帧、手势取消、点击箭头/点、最后/第一边界；点与实际照片一致；单图无无意义箭头 |
| M16 | F | 图片到全屏共享元素 Hero 约300–350ms，背景淡入黑，原图完整；InteractiveViewer 缩放/平移，关闭反向回到同一照片；不可见源时安全降级淡入/出 | 点击/中间/全屏/双指缩放/返回中间/详情六帧，正确当前图、无拉伸，无错乱 Hero tag |
| M17 | H/F | 进入保险箱约180ms后尝试系统认证一次；应用内锁定→解锁列表 200–270ms 克制淡入/位移；失败/取消停锁；立即锁/后台必须即时遮蔽明文，安全优先于退出动画；原生系统动画不可强改 | 测试 fake native result 仅测试代码覆盖 success/fail/cancel/no lock；真机系统分支分开记录；切走/后台旧列表不可在转场显示 |
| M18 | F | 密码 eye 状态约140–180ms 图标/文本局部淡变，揭示/遮蔽时稳定行高；进入编辑/返回/后台隐藏必须立即生效，不能因动画残留明文；删除确认遵循 sheet | 默认圆点，点击显示/隐藏、复制真实，退出无明文；长密码无抖动、显示状态不跨记录 |
| M19 | H/F | 主题 bg/card/ink/muted/line/fill/nav 全局过渡250ms，H 原型部分 surfaces 明确 transition；Flutter 扩展到全部组件；系统 bar 按 OS 能力一致，切换暗色无不匹配帧 | 浅→深→浅的0/125/250ms，四 Tab、sheet、详情均用 tokens，系统 mode 更新；无老主题卡片残留 |
| M20 | F | 启动画面（系统限制下）品牌淡入/微缩放 200–300ms，仅加载需要，不人为延长；预览可重复进入退出，不替换橙子主体 | 正常首启/减少动态效果/快速恢复，启动不额外等待、无假网络进度 |
| M21 | F | 分享预览背景色/背景图 180–250ms 局部过渡，ratio AnimatedSize 250–300ms，logo opacity 180ms，重置连续恢复；输出使用完成态、生成时防重复 | 预设→自定义→图片、比例1:1→4:5→9:16、标识开关、重置；实际 PNG 对照完成态，不截取过渡帧 |
| M22 | F | 轻触觉：成功保存、拖动开始/落位、必要的选中变化（平台支持且用户偏好允许），不要每次滚动/点击都震动 | 支持设备测试触觉；不可用不影响功能，测试记录实现分支 |
| M23 | H/F | reduced motion：读取 MediaQuery.disableAnimations / 平台无障碍偏好，非必要动画0或极短（≤50ms建议）；拖动/滚轮状态、系统认证仍正常，不用动画规避安全 | 运行减少动态效果测试，路由、sheet、筛选、照片、主题仍可用，无卡住的 controller |

## 工程验收

- 不允许仅展示动画代码定义；每个 M ID 必须有真实触发点与验证证据，记录 widget 路径、duration、curve、初态/中间/终态、反向、打断和 reduced motion。
- 自动化使用 `tester.pump` 指定时间点检查位移、opacity、颜色、尺寸/选中状态，不要只 `pumpAndSettle()`（会掩盖缺失动画）。用于动画的 key/semantics 稳定，避免测试仅断言存在 Animated* Widget。
- 实机/模拟器录屏或帧序列：导航、紧凑标题、sheet（开/关/拖动取消）、按钮、seg/chip、theme、Toast、日期滚轮、照片轮播/Hero、置顶拖拽、展开、分享预览、保险箱安全转场。记录设备、刷新率、操作路径、起止时间，文件名 Mxx。静态截图不能证明动画。
- 性能：profile 模式记录关键场景 frame timings（build/raster），60Hz目标约16.7ms/帧，120Hz约8.3ms，按实际设备刷新率解释；避免大 blur 未裁切、图片过大解码、每帧全局 rebuild、shader 首次卡顿。不得伪造稳定60/120fps；实际卡顿修复或如实报告。
- 应用进入后台、快速操作、系统返回、弹层连续开启、键盘、异步加载、认证取消、动画被打断时必须稳定。释放 controller/listener，检查 mounted 和会话有效性。不得牺牲业务正确性、数据安全来等待动画。
