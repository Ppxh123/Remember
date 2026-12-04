# Android-first 阶段说明

本设计系统是跨平台共享的视觉基准。第一阶段以 Android 系统字体、布局、安全区和真实设备渲染完成全部视觉验收；iOS 的 SF/苹方字体回退、safe area 与系统组件差异留到 Android Gate 通过后的第二阶段，不得在当前阶段用 iOS 未测试阻塞 Android。

# 最终视觉系统 · HTML → Flutter 映射

基准原件：`../reference/remember_apple_typography_refined.html`。下列数值按真实 CSS 末尾 v2 与未被覆盖的基底规则整理；rem 的实际像素值随根字号、媒体查询与字体环境而变化，应读取 computed-style-reference.json 及实际渲染，**不能把 CSS 源码前部过时的 36/750 等定义当成最终生效规则**。Flutter 使用逻辑 dp，并适配系统字体和安全区。图片经过用户截图裁切，原始尺寸不一，不能统一假定为 390×844 或 2×；以截图中的相对几何、HTML 414 宽基准与实际 Flutter viewport 比较。状态栏/导航手势条由操作系统提供。

## 1. 主题 tokens

| Token | Light | Dark |
|---|---|---|
| bg | #F5F5F7 | #000000 |
| card | #FFFFFF | #1C1C1E |
| ink | #1D1D1F | #F5F5F7 |
| muted (v2) | #66666D | #A7A7AD |
| line | #E5E5EA | #38383A |
| fill | #EDEDF0 | #2C2C2E |
| button | #171717 | #F5F5F7 |
| on | #FFFFFF | #171717 |
| glass | rgba(255,255,255,.78) | rgba(36,36,38,.82) |
| danger | #B62332 | #FF909A |
| dangerbg | #FCE9EB | #46242A |
| warn | #925500 | #F2C078 |
| warnbg | #FFF0D8 | #43321F |
| good | #248A3D | #71D48A |
| shadow | 0 4 24 #00000008 | 0 4 24 #00000033 |

不要使用橙色主题、蓝色主按钮或彩色装饰性渐变。用户可自定义分享图片颜色；品牌橙子不等于 UI 品牌色。真实照片的原色保留。分隔线与背景之间有细微层次；玻璃只用于导航、紧凑标题、底部分享工具栏等指定位置，不将全页变成玻璃卡片。暗色模式独立 token，不简单反色。

## 2. 字体（最终 v2）

系统字体回退；iOS 系统 SF 与苹方中文，Android 系统 sans-serif/Roboto 与系统中文 fallback；不打包 SF 或苹方专有字体。只用 400/500/600 三档常规字重（系统渲染可能合成或映射不同，视觉验收）。中文自然字距，大数字可以适当负字距；不压缩中文。辅助文字正常对比，非禁用态不能用极浅灰伪装。行高保留舒适，使用 TextScaler，动态字体可增加行高/换行，不以全局 clamp 强制忽略无障碍。

| 样式 / CSS selector | 最终声明（rem 根值以浏览器 computed 为准） | weight | 行高/附注 |
|---|---|---:|---|
| base | .96875rem | 400 | 1.55 |
| h1 主页面 | 1.875rem（≤380:1.8125rem） | 500 | 1.22，-0.35px |
| h2 区域 | 1.125rem（≤380:1.0625rem） | 500 | 1.35 |
| h3 | 1rem | 500 | 1.4 |
| eyebrow | .78125rem | 500 | muted |
| caption | .8125rem | 400 | 1.58 |
| small | .78125rem | 400 | 1.55 |
| nav | .71875rem | 500/600 active | 图标与文字间距4 |
| hero.top | .8125rem | 500 | muted |
| hero.event | 1.25rem | 600 | 居中、自然字距 |
| hero.event .caption | .875rem | 400 | 状态紧跟名称 |
| hero.big | 5.125rem（≤380:4.75rem） | 500 | 1.06、-0.035em、tabular/lining |
| hero.unit | 1.125rem | 500 | muted，基线对齐 |
| hero.foot | .8125rem | 400 | 1.55，居中 |
| chip | .875rem | 500/600 active | 选中黑白 |
| row.name | .96875rem | 500 | 1.4 |
| row.desc | .8125rem | 400 | 1.5 |
| days b | 1.5625rem | 500 | -0.02em、tabular |
| days small | .75rem | 500 | muted |
| search | .9375rem | 400 | placeholder muted opacity .92 |
| seg | .875rem | 400/600 active | |
| item.info h3 | 1rem | 500 | 1.4 |
| tag | .75rem | 500 | 小标签，不铺满卡片 |
| primary/secondary | .9375rem | 600 | |
| lockpanel h2 | 1.375rem | 600 | |
| lockpanel.caption | .875rem | 400 | 1.65 |
| lockpanel.small | .8125rem | 500 | |
| settinglabel | .8125rem | 500 | muted |
| value | .875rem | 400 | muted |
| subhead | 1rem | 600 | 居中标题 |
| subhead txtbtn | .875rem | 500 / 400 muted | 保存/取消/编辑 |
| detail-title | 1.75rem | 600 | 1.25 |
| detailhero h2 | 1.375rem | 600 | 1.35 |
| detailhero huge | 6rem（≤380:5.5rem） | 500 | 1.06、-0.035em、tabular/lining |
| huge small | 1.25rem | 500 | muted |
| datefoot | .875rem | 400 | 1.7 |
| quick | .8125rem | 500 | |
| metricgrid b | 1.1875rem | 600 | |
| field label/input | .9375rem | 500 / 400 | label 主色、输入次色 |
| field.column label/input | .8125rem / 1.3125rem | 500/500 | 名称输入更大 |
| wheel | .9375rem | 400/600 active | |
| sharepreview number | 4.625rem | 500 | 1.12、-.025em |
| sharebrand | .75rem | 600 | .08em |
| credential avatar | 1.9375rem | 600 | 首字大且清晰 |
| banner/note | .8125rem | 400 | 1.65 |
| footerinfo | .75rem | 400 | 1.75 |

正常字号不要直接拿用户截图像素值当 dp。上表 rem 通常近似 30/18/15.5/13/82/96px，但应以级联实测为准。列表天数与主倒计时保持数字宽度稳定；避免数字变化导致横向跳动。若 Android 字体 w500 与 iOS 渲染明显不一致，优先在系统支持的字重与可读性内精调，而非全面加粗。

## 3. 几何 / 共享组件（逻辑尺寸）

以下 CSS 逻辑 px 用于 Flutter 初始 dp 目标；根据实际宽度与系统 safe area 微调，主内容宽度 = 可用宽度 - 2×20，≤350 时水平14；平板或宽屏最大内容宽度约 520–620（以实际排版保证可读）。不要固定手机外框 414×880；那是浏览器桌面展示壳。

| 组件 | 尺寸与视觉 |
|---|---|
| main screen | 顶部内容 padding12，水平20，底部预留112；子页 top8、bottom35（有底部工具栏时90）；系统安全区额外考虑 |
| main header | margin top5 bottom24，左右 gap12；eyebrow bottom7；右按钮 gap8、底对齐 |
| circle | 46×46 圆形；白底轻影/黑底主操作；图标23；独立点击目标至少48，视觉不必扩大 |
| iconbtn | 44×44视觉，交互目标≥48；chevron视觉15，次色 |
| compact | 高46，模糊22，底分割线；居中标题，右新增，scroll>75 显示 |
| floating nav | 左右14，底部17（按系统安全区），高68，padding5，radius34，玻璃22 blur + saturate1.1；shadow 0 8 30 #0002，细边框；4等份；pill top/bottom/left5、width (available-10)/4、radius29；图标23，选中 stroke2，其余1.65 |
| hero | radius25，padding21 22 20，微阴影/轻边框；top 左右布局，pin16；event top18；big margin7 0 9、gap9、中心轴；foot top15、margin-top14、min-height34、细分隔线，右箭头绝对占位不拉偏中心 |
| filter chips | 外层 gap6, margin17 0 20；chip min38、radius20、padding水平13（窄屏10）；横向滚动不强制换行；触控区可扩至48 |
| section head | margin22 0 9；水平2；排序操作 min36 视觉，扩大触控；图标16 |
| group | radius20，裁切边缘，纯卡片色，轻阴影；不额外套第二层边框 |
| generic row | min-height61，padding12垂直14水平，gap12；tile42×42 radius12、icon22；分割线左61右14（与文字/图标底板对齐）；有两行文字时自然增高 |
| setting row | min57；tile32×32 radius9、icon18；右 value max48% 宽，末尾箭头，长文字换行/可访问性不截断关键信息 |
| search | 高46、radius14、水平13、gap9、icon19、bottom12；浅灰填充无描边 |
| segmented | fill radius12 padding3 gap3；按钮min38 radius9、水平10；选中卡片浅影0 1 4 #0001；白色滑块过渡 |
| photo grid | 2列等宽 gap11；card radius20；图像1:1 cover；info padding12 12 14；名称和tag间距5；无照片灰底 icon37 |
| tag | radius7，padding4 7，gap4，icon12；默认 fill/muted，warn/danger 对应 token |
| list thumbnail | 56×56 radius12 |
| primary/secondary | min50 radius16，padding10 15，gap8，icon19；全宽或按 lockpanel 220 上限 |
| lockpanel | min430，居中，gap13，padding25；symbol106×106 radius32、细线边、轻影、icon48 stroke1.3、margin-bottom9；主按钮max220 margin-top15 |
| settinglabel/note | label margin22 4 8；note margin9 4 19；字号见表 |
| subheader | 三列 1fr auto 1fr；min48、bottom15；按钮 min44+触控；左右不等宽也保证标题精确居中 |
| detailhero | radius27，padding28 16 24，边框line、轻影、bottom20；h2 margin10 0 4；数字 margin10 0，gap10；datefoot margin17、padding-top16、divider |
| quick / metricgrid | quick三等份 gap9, margin15 0 22、radius17、min76、icon23；metric三等份 gap8、radius16、padding13 6、bottom18 |
| form group | radius19，水平15、margin10 0 18；field min58、gap12；name field column padding15 vertical、label bottom6、input padding4；普通输入padding13 vertical；密码左对齐 |
| photo add | min126、radius22、fill、1px muted 虚线、gap7、icon30、bottom15；选中缩略图78×78 radius12、gap8、删除圆按钮25（扩大触控） |
| toggle | 48×28，radius20；knob22，left2 top2，位移20；不可把灰态错误识别为禁用 |
| carousel | radius24、4:3 照片、箭头圆35、左右9；点7×7 gap5，margin12 0 18；全屏黑底，保留原图可缩放 |
| credential hero | center，gap12、padding18 0 25；avatar75×75 radius23 fill；服务名 detail-title |
| sheet | 遮罩#0006、底部贴边；背景bg、top radius32、max88%可用高度，padding8 20 22；grabber34×4、opacity.4、bottom9；内容可滚动、键盘不遮挡 |
| calendar | 七列 gap3，day min39视觉圆，选中button/on，交互区域尽量覆盖格子 |
| wheel | 三列 gap7，margin20 0，height172、item44、padding64，上下 fade；中心高亮卡片 radius9 |
| toast | bottom100（相对导航/安全区调整），max90% width，padding12 20、radius24、反色背景，轻影 |
| share | preview radius24、padding19、gap16、ratio可变，inner radius20/20 10 padding，品牌上下居中；背景预设#E6E6E8/#FFFFFF/#27272A/#C7C7CC；swatch48 radius13 gap9，active outline2 offset3；底部工具栏 glass blur20、padding12 20 23、gap10 |
| empty / banner | empty padding55 20 gap13，icon40，明确新增按钮；banner radius14 padding13 15、fill/muted、margin12 0 |

图标：HTML `paths` 对象提供线性 24×24 viewBox 路径（圆端、圆角、stroke1.65）。可用可合法移植的 SVG/CustomPainter 或一致的系统线性图标；必须对照实际形状（日期、物品、锁、齿轮、添加、搜索、pin、gift、heart、bell、sort、copy、eye、backup、folder、shield、check、camera 等），不要混入粗实心图标。导航选中稍增线宽。无意义装饰图标不得抢占信息。

## 4. 适配与细节

实际系统状态栏/导航手势区域、全面屏、Android 三键导航、横屏、刘海、软键盘；系统 UI 亮暗跟随主题。内容最后一行可完整滚动到导航上方，不让底栏截断。长标题、超大天数、超长账号/文件名、窄屏和大字体要合理换行或弹性布局，必要时减少大数字字号而不裁切单位。主要触控目标≥48dp、Semantics 标签、焦点顺序、VoiceOver/TalkBack、对比度目标 WCAG AA（正常文字4.5:1、大文字3:1），勿仅靠颜色表达状态。辅助按钮可使用视觉小图标但扩展 hit region。系统键盘、系统相册/文件/认证/分享弹窗不复刻皮肤，遵循平台。桌面 HTML 的 status/homebar/device/intro 都是原型壳，生产移除。

## 5. 已实测的浏览器级联参考

414×844 viewport 下根字号15.5px、body 15.0156px/400、主标题29.0625px/500、区域标题17.4375px/500、首页数字79.4375px/500、事件名19.375px/600、底部日期12.5938px/400、列表名15.0156px/500、选中导航11.1406px/600。实际平台字形需以用户截图核对；细节见 computed-style-reference.json。
