# LiteTale 工作约定

- 2026-12-03 用户最新覆盖（已整合、未封装）：暂时完整撤下拷贝漫画源、漫画模式及相关模块/入口，保留小说 PR #7 缓存和共享原站验证基础设施，不清用户本地旧数据。本轮修复内置幻梦与导入小说规则源的真实 CF/登录恢复，错误页「打开原网站」改为应用内「原站验证」并保留同排单个圆形重试；必须复核原请求，不能将首页可见或关闭网页视为成功。**小组件图标固定以 v1.2.8test2 快照 `b7350a01f4728d96dab3d70be5ac94a6bf40fa94` 为符号/大小/笔画/槽位和间距基准。除用户明确要求，后续功能、重构和封装不得改动该图标体系；打包前比较基准并记录例外，不能顺带重设计。** 幻梦后台网络预读恢复 test2 的零预读策略，保留前台读取及 PR7 缓存。详情和两版网络差异证据见 `docs/NOVEL_VERIFICATION_ICON_BASELINE_2026-12-03.md`；90 项最终整合检查、图标基准专项与目标分析通过。两版初始请求/UA未变，本机当前实网均200，尚不能确认设备403/CF唯一触发原因。旧 v1.2.9 b163 含漫画，不代表本轮修订；本轮未重新封装或验真机。

- 2026-12-03 v1.2.9（内部 b163）已封装并交付（Neon）：先读 `docs/V1_2_9_DELIVERY_2026-12-03.md`。完整采集 `D:/Projects/LiteTale` 当前共享工作区 1,170 个文件（含 PR #7 与 `build/qa/copy-pr7-integration-20261202/validation-receipt.json` 全部 65 项 SHA-256 核验一致、1,168 个源工作区文件哈希一致，仅隔离快照调整 `pubspec.yaml` 为 `1.2.9+163` 与 `.github/workflows/ios-preview.yml` 为 `--build-number 163`）生成隔离快照 `80decf30ca1acaeb0af859d6ac842676514c9402`（tree `3c192c35fd7fdc77d90ecf2475f81528b2bbbda0`），推送分支 `build/ios-preview-v129-b163-20261203` 触发 iOS Preview CI Run `46931232364`（#103 `success`，Xcode `26.2` `17C52`）并本地构建 Android `arm64-v8a` Release APK。最终交付至 `E:/Downloads/LiteTale-v1.2.9-20261203/`：APK（`versionName=1.2.9`/`versionCode=2163`、`30,459,594` 字节、`zipalign -c -P 16 4` 与 ELF 16KiB 通过、证书 SHA-256 `583079a20081a1bedaf8c1fbdf93e92bf3cc3544e0f7246fef7b1625d9066a02` 匹配 `v1.2.8test1`）与 iOS 未签名 IPA（`1.2.9`/`163`、`38,228,056` 字节、`iphoneos26.2` `arm64` `[1, 2]`、含 `rust_lib_wild.framework` 与全部 Swift 桥符号），附 `SHA256SUMS.txt`、`INSTALL.txt`、双方验证清单、`snapshot-manifest.json`、`Podfile.lock` 与 `delivery-receipt.json`。原工作区保留 `feat/expressive-sources` @ `7f5cb216a6cb7dce43e4d1ab94787d5c83355321`、真实暂存区为空；未建 Tag/Release/推 `main`，`deviceTested: false`，真实登录/210/CF HttpOnly 与真机手感仍待硬件验收。

- 2026-12-03 拷贝漫画与 PR #7 已整合验收：先读 `docs/COPY_COMICS_PR7_INTEGRATION_2026-12-03.md`。DSH 核心与 Neon 双端漫画 UI、来源/账号/代数/精确 origin 会话捕获及原 GET 复核、小说规则源可见恢复、短按轻反馈/长按径向层已整合；漫画图片仅有界内存预加载，不是磁盘离线下载。PR #7 的 15 文件三方合入当前共享源码，保留 test2 书架与后续玻璃修复；GitHub 已 merge 至原目标 `build/ios-preview-v128test1-b161-20261202`，commit `3a6f7f2e5af3d1e335c57566bf654695730a24fa`，不是 GitHub main。定向三组 53/83/46 检查、20 路径分析和 Android Kotlin 编译通过；未做 Xcode/真机登录/CF挑战、未封装或改版本。原工作区 HEAD/真实暂存区不变，新增漫画源码仍为本地共享增量；原 test2 IPA 不含本轮。

- 2026-12-02 iOS 详情控件空底座修复（DSH，Codex 已验收）：先读 `docs/IOS_DETAIL_GLASS_HANDOFF_2026-12-02.md`。`AppleGlassActions` 挂载占位首帧绘制完整 22pt 图标/44pt 槽位及禁用色，`AppleGlassButton` 不再将真实 fallback 设为 opacity 0；不改原生单视图、ready/route warmup/covered 交接、Swift、详情历史状态、test5 样式或 test2 书架工具栏。Codex 独立 17 项定向检查与 3 文件分析通过；原生材质首次合成仍待实体确认。未封装，test2 IPA 不含本修复；PR #7 仍未合并。

- 2026-12-02 v1.2.8test2（仅 iOS，b162）已交付：先读 `docs/IOS_SHELF_SOURCE_GLASS_2026-12-02.md`、`docs/IOS_SHELF_TOOLBAR_MOTION_2026-12-02.md` 与 `docs/V1_2_8_TEST2_DELIVERY_2026-12-02.md`。基于共享工作区当前源码（含 Codex 书架左上 `AppleGlassSourceGeometry`/`sourceStyle`/`prepareSourceButton` 与 Neon 右上 `AppleGlassActions.animateChanges`、`_widthCeiling` 解耦及 `AppleGlassPlugin.swift` 单平台视图右锚点展开）建隔离快照 `b7350a01f4728d96dab3d70be5ac94a6bf40fa94`（tree `dbb7e5326b0ee0d656a6c5fcc94890cccf36c536`，794 文件，不含 PR #7 `source_cache_store.dart` 及任何引用），推送至 `build/ios-preview-v128test2-b162-20261202` 触发 iOS Preview CI Run `46798636649`（`success`）并落盘至 `E:/Downloads/LiteTale-v1.2.8test2-20261202/LiteTale-v1.2.8test2-ios-unsigned.ipa`（`1.2.8`/`162`，`37,887,556` 字节，`deviceTested: false`）。未做 Android APK、未改原分支/HEAD/真实暂存区、未建 Tag/Release 或合并 PR #7。

- 2026-12-02 iOS 书架顶部玻璃与工具栏动效（Codex + Neon）：先读 `docs/IOS_SHELF_SOURCE_GLASS_2026-12-02.md` 与 `docs/IOS_SHELF_TOOLBAR_MOTION_2026-12-02.md`。书架选源复用首页中性玻璃与 `books.vertical` 原生配置，宽度 `min(136, viewportWidth * .34)`、44pt 高、8pt 左间距，保留原生选源；仅书架右上 `AppleGlassActions(animateChanges: true)` 从右锚点连续变宽/回缩，复用同一个原生玻璃视图，图标淡变，宽度弹簧 `mass1/stiffness200/damping26` 可反向接续且不随图标退场提前截断，旧动作即时停用，支持减少动态效果。19 项整合检查及 5 文件分析通过；未过滤旧导航套件有一处既有阅读菜单时序断言不匹配，未改阅读菜单参数。Windows 未编译 Xcode/验真机，未改版本或封装，原 test1 不含本轮新改动。

- 2026-12-02 v1.2.8test1 已交付（b161）：先读 `docs/MOTION_INTEGRATION_1_2_8_TEST1_2026-12-02.md` 与 `docs/V1_2_8_TEST1_DELIVERY_2026-12-02.md`。完整采集 Neon 详情手风琴/局部进度过渡及 DSH 按压反馈共享源码（793 项）建隔离快照 `c644d93c6e92ecd81d270ff21b82eee65a65392c`（分支 `build/ios-preview-v128test1-b161-20261202`，tree `f00fa6e0e3ea4a715d291e61f575586aebf535c7`）；Android ARM64 `versionName=1.2.8test1`/`versionCode=2161` 与 iOS CI Run `46697192710`（`1.2.8`/`161` 未签名预览 IPA）校验通过，交付至 `E:/Downloads/LiteTale-v1.2.8test1-20261202/`。未改原分支/HEAD/真实暂存区，未建 Tag/Release，未连接真机验收。

- 2026-12-02 详情页分卷手风琴与局部进度过渡：先读 `docs/DETAIL_ACCORDION_PROGRESS_MOTION_2026-12-02.md`。双端详情目录单卷与「展开全部/收起全部」改为 `260ms / easeInOutCubic` 可中断反向接续手风琴（与箭头 `RotationTransition` 同步），动画期间以至多 18 章可见窗口配合 `SliverList` + `findChildIndexCallback` 保持 `80+` 卷与 `1000+` 章懒加载，收起首帧即撤掉交互键；从阅读真实退场且章节进度变化后，仅顶部 CTA 文本、灰字副标题与底部目录出入高亮行做 `260ms / easeOutCubic` 局部过渡（保持不恢复整页 `returnRevealEpoch` 重播、支持 `disableAnimations`）。未碰 DSH 负责文件，未做全量回归、封装或真机验收。

- 本机封装和下载的 LiteTale APK、IPA 及配套交付文件统一存放在 `E:/Downloads` 的对应版本目录。向 DSH 或 AGY 派发封装任务时，指定这个最终交付路径，并从 E 盘读取历史安装包作签名对照。

- 2026-12-01 最新需求覆盖（v1.2.8 内部 159）：用户最新明确要求覆盖此前“阅读返回详情重播”和“缩小玻璃图标”记录。（1）所有 iOS 玻璃图标恢复 `v1.2.7test5`（快照 `6799c87c953183f269eae5fccbde012346e745e1`）样式、`AppleGlassIcon` 配置、符号规模与槽位布局，仅保留 PR #6 的 `UISlider` 同步/阻尼动画等集成改动；（2）详情页移除 `NovelInfoPage._returnRevealEpoch` / `BookDetailsView.returnRevealEpoch`，从阅读侧滑/退出返回详情时已加载的文字、封面和按钮保持静止不重播动画（仍保留 `loadHistory`、来源会话隔离、可取消侧滑、封面 Hero 与真实 `loading -> loaded` 首次到达显现）；（3）贡献者仅留在 GitHub `main` README（`e1c2f719a6bc1499d273d5ebcc6d6c22a69e267a`），不在软件关于页或安装包中新增，也不用旧工作区 README 覆盖 GitHub `main`。

- 2026-12-01 文字/控件动效与 PR #6：先读 `docs/WENKU_MOTION_INTEGRATION_2026-12-01.md`、`docs/research/WENKU_MOTION_2026-12-01.md` 和 `docs/PR6_INTEGRATION_2026-12-01.md`。REA 已核验 Wenku8_Flutter v0.5.6 APK，精确动效参数来自固定源码，不能称为真机或完整 Dart 反编译。双端详情文字进入及阅读完整退场返回后显现，保留封面 Hero；菜单/按压使用可接续阻尼，正文就绪后一次淡入，不改正文翻页。用户最新要求覆盖 PR 整数回正：轨道等宽页区域、连续小数位置、松手不吸附，底部页码即时预览，保留异步/来源隔离和双页确认；iOS 原生 UISlider 不自绘。iOS 全应用环形加载换中性系统菊花，启动图标原位渐隐复用底栏 240ms/easeOut 与挂载等待。PR #6 已按原目标合并到 `build/ios-preview-v127test5-b157-20261201`，merge `2d27b3d5952135791a9d277e59937919a022f598`，本地增量整合保留所有共享改动。未改本地分支/HEAD/真实暂存区，未做本轮封装或实体测试；原 test5 安装包不含本轮全部改动。

- 2026-11-30 双端页面动效与 iOS 控件：先读 `docs/ANIMEKO_MOTION_UI_2026-11-30.md` 和 `docs/research/ANIMEKO_NAVIGATION_2026-11-30.md`。按 Animeko 固定源码和 REA APK 证据使用 200ms 出场、400ms 入场、1/16 短滑渐变，保留封面 Hero 与 iOS 可取消侧滑，正文翻页不改。iOS 首页直接原生选源；强调色文字玻璃按钮/下载标签改实色动态强调色胶囊，“书源与账号”和“阅读显示”各用一个带分隔线的分组卡片。普通程序转场取消整页抗锯齿裁剪，侧滑期间保留；录屏卡片遮挡修复需真机复测，不能把合成机制推断说成运行时证明。115 项针对检查、17 文件分析通过；未封装、未改版本，test2 不含本轮。

- 2026-11-10 v1.2.4 iOS 底栏修订：先读 `docs/releases/1.2.4-ios-dock.md`。用户确认转场闪是旧新页面玻璃变样；已挂载 UIKit 玻璃随页面绘制，转场只停交互，首次布局开始挂载，UIKit 回调前仅同形占位。原生底栏移到 Navigator 外，普通页面固定显示，重选「发现」可回同一首页；中间路由无动画移除、顶页正常退场。阅读（含离线）及其面板全屏，退场结束复用底栏。详情阅读钮用无色调普通玻璃并保留等高。26 项相关检查及 IPA 校验通过，iOS 内部 46，只交付 iOS；玻璃实际表现待真机对照。

- 2026-11-10 v1.2.4 iOS build10：先读 `docs/releases/1.2.4-ios-build10.md`。详情收藏圆钮与阅读胶囊等高，点击区填满。页面进退时原生玻璃视图保留、轻量外观跟随转场，UIKit 创建回调后才替换，新页面退完才恢复底栏，保留原生选源和侧滑取消。系统与 Flutter 启动页同用 104 点居中标志、24 点圆角和系统深浅背景。23 项相关检查及 IPA 资源核对通过；iOS 内部 45，只交付 iOS，真机转场留用户验收。

- 2026-11-09 v1.2.4 Android build10：先读 `docs/releases/1.2.4-android-build10.md`。按 Google Play 录屏重绘底栏书本丝带和头像，发现指针整圈、历史箭头逆时针起笔；快速切换从当前图形及底板两侧接续，保留毛玻璃、主题色、触摸区域和减少动态效果。16 项相关检查与实绘帧采样通过；Android 内部 103，APK 已校验，只交付 Android。

- 2026-11-09 v1.2.4 页面切换与动效：先读 `docs/releases/1.2.4.md`。iOS 保留 Cupertino 侧滑和 UIKit 玻璃；覆盖时隐藏交互控件但保留其平台视图，新增原生玻璃等入场后挂载。Hero 的隐藏测量不能视为到达，主导航没有 Hero 飞行，已去掉这次预排版。首章请求立即发出，首章呈现等实际到达及阅读布局就绪；取消或过期不得写进度。Android 书签、目录、设置和底栏图标按状态播放局部动效，保留 Material You 色盘、减少动态效果、原毛玻璃、全屏目录和半屏设置。71 项相关回归、16 目标分析通过；iOS 真机帧率由用户验收。Android 内部102、iOS 43。

- 2026-11-07 Android 阅读目录与选源：先读 `docs/research/REACT_NATIVE_PAPER_REVIEW_2026-11-07.md`。Android 目录保留全屏页，入场从底部向上、返回向下，动效结束后才交还选章。规则源卡片按视口延迟创建；Material 选源退场完成后才提交切换。保留 iOS 原生选源与目录、Android 半屏设置和主毛玻璃底栏。不引入 React Native 依赖。

- 2026-11-07 阅读标记：先读 `docs/READER_MARKS_2026-11-07.md`。阅读设置首项为「高亮与书签」。新选区仅高亮/笔记，长按已有高亮选回完整标记并显示「移除」；有笔记时先确认一并删除。标记按章节字符或 EPUB DOM 位置存本机，不改变阅读历史；原生卷页长按先取消该次翻页，图页可加书签。目录和设置各自为独立圆形控件，iOS 详情收藏圆形居中、信息精简。此前 53 项目标 Flutter 检查、Android Kotlin 编译和离线 Chromium 几何检查通过；移除功能另有 11 项目标 Flutter 检查通过。真机交用户验收。

- 2026-11-07 图片阅读点击：当前单页或双页有插图时，点击阅读内容不唤出菜单。关闭点击翻页时的全页菜单手势和 Android 原生翻页回调共用此判断。滚动阅读按视口内插图判断，预加载或已滚出画面的插图不挡纯文字页菜单。公开版本 1.2.2，Android 内部 96。

- 2026-11-07 微信式图片预览：先读 `docs/READER_IMAGE_PREVIEW_MOTION_2026-11-07.md`。REA 检查微信 Android 8.0.80 的共享元素退场、拖动缩放联动与动画接续，iOS 外观依据用户录屏。透明预览路由从实际插图矩形起落，已显示图片复用解码，PhotoView 继续处理缩放与平移。适屏单指下拖，松手承接当前位移、缩放与背景，短拖回弹。iOS 预览工具按钮采用深色玻璃与白图标。公开版本 1.2.2，Android 内部 95。

- 2026-11-07 阅读点击区与图片预览：iOS 单页/双页都按横向区域判断，左侧上一页、右侧下一页、中间切菜单；Android 阅读点击区保持原样。图片预览取消通栏灰底，iOS 复用原生玻璃胶囊，Android 使用主题色调按钮；仅点实际图片之外的画布关闭当前预览。使用 PhotoView 当前帧的缩放和偏移判定，不能按初始适屏矩形或黑色像素判定。双击/捏合/平移、保存相册、导出原图和请求缓存沿用。保留 v1.2.2，Android 内部94；Android 目录与半屏设置沿用上一轮。见 `docs/READER_IMAGE_PREVIEW_2026-11-07.md`。

- 2026-11-04 Android 目录回归：最新用户要求覆盖上一轮“目录半屏吸附”。只改 Android：目录改为完整路由页面，保留 AppBar 返回、当前章节定位、选章结果和行内 Ink 裁剪；不再半屏或拖动展开。阅读设置继续半屏预览/轻扫全屏；48dp 横条区固定在列表外，滚动选项不能带走。Android 最小高度=半屏，不再缩到0.35后触发外层关闭；外层 enableDrag:false，半屏下扫只走一次路由关闭，全屏下扫先回半屏。正文列表仍使用 SDK 滚动交接，边缘下扫可收起，不画有色 overscroll。19相关检查/5目标分析通过，版本仍1.2.2、Android内部93；iOS原生及fallback行为保留，只封APK。见 `docs/ANDROID_DIRECTORY_SETTINGS_2026-11-04.md`。

- 2026-11-04 Android 面板吸附：用户确认 iOS 已好，这次只改 Android。阅读目录/设置 `ReaderDraggableSheet.snapToPages` 仅 Android 开启，初始0.5、全屏1.0；横条轻扫后按方向自动到下一档，半屏下扫关闭，全屏下扫回半屏，250ms drawer curve，可中途重新接管；减少动态效果直达。列表使用SDK snap，横条程序jumpTo本身不触发SDK snap，必须在松手单独settle。iOS原生和旧fallback行为保持。18相关Widget检查（含40px短扫、反向接管、选章offset不变、关闭返回）与4目标分析通过；版本仍1.2.2，Android内部92，只封APK，不触发iOS构建。见 `docs/ANDROID_READER_SHEET_SNAP_2026-11-04.md`。

- 2026-11-04 拖动条追加：Android90移除外层handle后内部仅装饰条，用户指出目录不能拉起。`ReaderDraggableSheet` 持有同一DraggableScrollableController，横条28dp触摸区直接jumpTo调整size，内容仍用SDK滚动控制器；不能只把handle放进ListView，因为当前章offset>0时上拉会先滚列表。目录/设置共用，保留单handle与行内Ink裁剪。长目录中从handle上拉测试通过，最终Android内部91；iOS原生颜色源码沿用4dcf快照，构建身份须分别记录。

- 2026-11-04 v1.2.2 面板颜色修复：先读 `docs/READER_PANEL_APPEARANCE_FIX_2026-11-04.md`。iOS 整张原生 Form 保留；UIKit sheet/hosting 与 SwiftUI colorScheme 使用同一配置，分组背景按指定深浅色 traits 解析，隐藏 Form 隐式滚动背景，避免白底白字。原生设置回复需同步外观，不能只更新文字。Android 阅读目录/设置自己已有拖动条，showModalBottomSheet 必须显式 showDragHandle:false，避免继承全局第二条。目录选中背景/Ink 由行内裁剪 Material 承载，不能画到外层 sheet；滚动边界不画有色 overscroll。原阅读/音量/封面/书源及底栏不变，版本仍1.2.2、Android内部90。验证与交付边界见文档。

- 2026-11-03 v1.2.2：先读 `docs/READER_MENU_FIX_1.2.2.md`。用户要求尽快封装交其验证，Android89；详情收藏56×56居中，书评仅图标放右上角与下载并列。iOS阅读设置整张SwiftUI Form/系统sheet，不能恢复多UISlider平台视图+Flutter长列表的混合裁剪方案（实际出现中间标签丢失）。Flutter模态代理暂停底层手势/音量，session隔离关闭/返回；目录选择等关闭完成后才加载，Android目录使用sheet传入的同一个ScrollController。SwiftUI表单保留LiteTale自己的选项、系统色和原生玻璃滑杆；我的/显示内阅读设置亦复用。原翻页/音量策略、封面和主毛玻璃底栏不重做。REA参考与模拟器/实体边界见文档。

- 2026-11-03 v1.2.1：先读 `docs/READER_CONTROLS_1.2.1.md`。用户确认点击/音量没问题，360ms和AppDelegate音量实现不改。普通滑动越过完整页后携带剩余距离，不等收尾锁页；父索引回显与真正外部seek须区分并清理确认记录。新统一ReaderSettingsPanel/浮动ReaderToolbar，分页底部只松手跳本章页，不把EPUB有界窗口算整书总数。iOS滑杆必须走UIKit UISlider原生液态玻璃而非Cupertino圆头，自定义thumb会覆盖原生效果；范围/章节旧事件过滤，横向/点击recognizer不抢纵向列表。iOS系统黑白灰+systemBlue/可选原生色，保留custom RGB重启；不能用Material seed预览冒充iOS配色，Windows fallback截图不算UIKit实测。Android使用原Material You色盘/分组，应用毛玻璃底栏、书源/封面/详情不动。55相关检查/16目标分析通过，实体手感和玻璃外观交用户验证，内部Android88。

- 2026-11-03 手势/音量追加：先读 `docs/READER_GESTURE_VOLUME_FIX_1.2.0.md`。用户保留点击节奏；修复后台移除拖动后resumed未重建的首滑失效，拖动松手用SDK分页弹簧承接速度，点击/音量360ms不动。iOS改typed KVO/slider.value实际回读及有限失败，基线回调不按250ms超时变成反向键；原音量/新输出路由/旧清理隔离；音频通知在主队列按独立监听代数过滤旧回调。ReaderVolumeState纯Swift策略随设备构建运行6组检查，不能将其或模拟器说成真机音量验收。仍v1.2.0且交付文件不加build，Android内部87；来源、配色、封面/详情/页脚不重做。

- 2026-11-03 视频翻页追加：先读 `docs/READER_SLIDE_FOOTER_1.2.0.md`。用户明确覆盖旧“无时间/页码”要求；用户随后澄清要去掉的是翻页中两张页面交界的竖线，并非横屏中缝；普通动画已无阴影分隔且两页共用物理像素对齐位移。普通分页现在为两页同步水平平移，360ms缓起缓停，拖动可接管点击收尾，仅完成才提交。时间/本章页数放独立ReaderFooter，分钟更新不触动正文；共用布局预留页脚，固定图文与热点一起等比适配。本地页码必须按所属完整章节，不按有界预读窗口算整书总数。Android独立仿真选项/iOS Apple Books仍保留原逻辑，封面/详情/配色不动。本轮交付仍v1.2.0且文件名/关于页不显示build；内部平台代码只用于覆盖安装。

- 2026-11-02 最新追加：用户授权iOS详情分类标签改胶囊，并指出Android旧配色没完全恢复。先读 `docs/IOS_CAPSULE_ANDROID_PALETTE_1.2.0_FIX3.md`。只改详情标签，其他已验收布局不重做。胶囊须Flutter StadiumBorder与原生surface/玻璃同半径，不能只套外裁剪。Android底栏选中色恢复1.0.0 primary/primaryContainer及旧毛玻璃底色，materialSurface不再额外灰色混合，保留动态色/自选色/新卡片几何。Android导入ios-*色名映射旧预设，iOS色盘不动。13针对性检查通过，版本1.2.0+85；84APK和iOS26只有封面渐变，不包含此追加项。

- 2026-11-02 封面渐变修复二：先读 `docs/COVER_FADE_1.2.0_FIX2.md`。用户确认详情完成，禁止本轮改详情布局/主题。同步解码和预加载不等于已显示；封面真实paint后才登记/开始过渡，不能恢复build83的`synchronous`直接跳过。iOS所有来源200ms原生ease-in-out交叉渐变、无BlurHash源用同帧32×48层模糊底；Android主题色底与500ms单图渐变。已实际显示/减少动态效果直显。下载三页补接统一组件。Yomiru私有封面未提取，不得谎称完整反编译移植；Novella与Expo时序已按固定源码适配。10针对性检查通过，详情/主题散列未变，仍按用户要求只做必要构建与交付，版本1.2.0+84。

- 2026-11-02 封面/详情实施：先读 `docs/COVER_DETAILS_1.2.0_FIX1.md`。用户已授权 Android 参考 Yomiru、iOS 参考 Novella，详情必须多源通用；Android 恢复 1.0.0 色阶但保留毛玻璃底栏和几何，iOS 原生选色/玻璃保留。首页整页 spinner 不改，首帧动画仅封面，不能给 reader 插图加动画；缓存/已显示/减少动态效果直显。小预览 RAM 256项/8MiB、最多2活动无队列；原图仓库和文库8磁盘缓存沿用，source/revision 隔离。分卷/继续阅读/书架/书评按真实能力显示，保留原登录和站点恢复。用户要求尽快交付 APK+IPA 并自行测试，仅13针对性检查及目标分析通过，不重跑全量或声称实体已验；版本1.2.0+83，构建使用独立临时 index。

- 2026-11-02 详情/封面研究：先读 `docs/research/DETAIL_COVER_RESEARCH_2026-11-02.md`。用户已澄清首页整页转圈保留，只学习每本封面占位、首帧过渡、缓存再次显示；不能借此改首页为骨架屏或全局Loading。REA核验Yomiru1.6.0 APK与Novella2.7.0 IPA；Yomiru模拟器实际同书详情与新封面录像确认主题渐变占位后逐渐显现，但业务源码未公开、unified Dart AOT不被当前读取器支持，曲线/容量未知。Novella固定源码确认32×48 BlurHash、200ms cross-dissolve、memory-disk、256显示记录、尺寸分桶与可见附近行激活；120ms占位常量未使用，500ms页面骨架等待不引入。后续拟用专用封面组件，不能给Reader插图全局加动画；缓存直显、无额外请求制造占位。详情借鉴Yomiru卷卡和Novella封面头部，保留iOS系统色/玻璃与Android Material You。仅调研，未改1.2.0生产代码/包/版本；未运行Novella iOS，不把库存/字符串写成动态实测。

- 2026-11-02 1.2.0 已封装：先读 `docs/READER_IMAGES_1.2.0.md` 和 `docs/releases/1.2.0.md`。普通阅读用 Legado 标准覆盖状态机，完成才提交位置，短拖取消；本地章节追加不能取消正在翻动的页，双页半幅补齐需刷新缓存。六内置源/规则源阅读插图共用原字节缓存与独立 PhotoView，保留 source/revision/请求头；坏解码须可显式重试，旧失败不得失效新会话。Android CSS EPUB 热点映射原资源，流式/固定/SVG 位图都要测，不能导出整页截图；PTQ 原生页点图优先于翻页。相册只添加自有图片，导出取消与失败/成功分开；iOS 本地 EPUB 仍用 Apple Books。包含此前批量导入与分类。最终968通过/14跳过、14目标分析及Kotlin/Xcode设备Release编译通过，真实Chromium三版式通过；无实体装机，独立模拟器相册写入测试未完成不算通过。Android1.2.0+82、iOS1.2.0/build24已放下载目录 `LiteTale-1.2.0-20261102/`。独立构建提交bfe4720、CI41385363695成功，两APK签名/对齐和IPA双重复核通过；生产源码快照877项匹配，本机原HEAD/暂存区不变，封装后仅补发布与交接文档。以下“未打包”是此前实施阶段记录。

- 2026-11-02 本地 EPUB 批量导入与分类：先读 `docs/EPUB_BATCH_LIBRARY_2026-11-02.md`。多选使用 openFiles 并保留 EPUB UTI；队列由 LocalEpubLibrary 持有，单重解析、逐本成功/重复/失败，停止只取消未开始项，分类保存失败不能回滚已入库书籍。iOS 批量后不自动打开 Apple Books，单本保持原行为。分类为独立元数据，多分类不复制文件，不改 EPUB ID/原书/CSS/阅读锚点；两槽校验快照、较新 schema/双损坏禁止覆盖，分类目录首次写入才创建。没有新增批量物理删除或文件夹扫描。新增21测试，全量952通过/14跳过，8目标分析无问题；未验实体，iOS截图是widget fallback。版本仍1.1.1+81，未提交或封装；旧build81/iOS23不含此功能。本机原HEAD/暂存区不变。

- 2026-11-01 评论修复一：先读 `docs/SOURCE_COMMENTS_FIX1_2026-11-01.md` 和 `docs/releases/1.1.1-comments-fix1.md`。哔哩评论必须覆盖实际BiliBrowserSession路径，不能只用直接HTTP测试；新增白名单仅reviews_正整数_正整数.html且无query/fragment，不能放开登录/长评全文/跨站。轻书架GetComments补Size10，SignalR成功调用内的业务500也进入既有最多一次重试；401续期/403/429及取消逻辑保留，不重试写入，不清账号、不将500伪造为空评论。真实公开样本有持续业务500，不能宣称所有书恢复。931回归通过/14可选跳过，6目标分析和两种移动配置真实浏览器通过；未验实体。Android1.1.1+81、iOS1.1.1/build23已封装到下载目录 `LiteTale-1.1.1-comments-fix1-20261101/`；源码ad0dc588、设备CI41283268483成功，APK签名/对齐和IPA双重结构校验通过，640构建源码与原分支/暂存区不变。旧build80/iOS22不含此修复。

- 2026-11-01 原站只读评论：先读 `docs/SOURCE_COMMENTS_2026-11-01.md` 和 `docs/releases/1.1.1-comments.md`。文库8补既有同源reviews提取；轻书架用官方GetComments并按需显示回复；百科保留评论/引用；哔哩只展示原站公开书评并跟随实际有效分页，不能把HTML注释掉的分页或登录后内容当公开内容；SF固定sfacg_public/原站Common.ashx区分简评/长评/回复，当前原站维护公告不是普通评论。幻梦检查两本原站详情无评论，不猜接口。评论只在点击后读；24页/2MiB/2分钟缓存，账号/书籍/页码/类型/回复隔离，最后订阅者取消且25秒总预算，刷新失败保留旧内容但重试第一页。全量920通过/14可选跳过，四个新增真实公开读取另行通过（SF仅维护状态），19目标分析无问题。Android1.1.1+80、iOS1.1.1/build22已封装至下载目录 `LiteTale-1.1.1-comments-20261101/`，同源构建提交22384f5、设备CI41270527402成功；APK签名/对齐及IPA结构已验，640构建源码与原暂存区不变。未连接实体设备，不能误报旧build21包含本轮功能。

- 2026-10-31 最新UI要求：iOS选源保持原生液态玻璃下拉菜单，只在菜单外下方显示当前书源网址和“打开原网站”，不得改为卡片选源弹层。已恢复 `AppDropdownButtonFormField → AppleGlassMenu` 并封装为1.1.1/iOS build21，见 `docs/releases/1.1.1-ios-menu.md`。IPA已放下载目录，文件名带ios-21；build20旧包不包含此恢复。31项相关回归、2目标分析、实际上传快照878测试通过／10可选跳过，设备IPA构建21和本机校验成功，实体测试由用户进行。Android仍用1.1.1+79；本地feature分支、HEAD、暂存区不变。

- 2026-10-31 按用户要求封装1.1.1测试版：Android1.1.1+79、iOS1.1.1/build20，先读 `docs/releases/1.1.1-source-sites.md`。下载目录 `C:/Users/30622/Downloads/LiteTale-1.1.1-20261031/`；独立构建提交0095d2d，本地feature分支、HEAD、暂存区不变。工作区及上传快照878通过／10可选跳过，APK签名和对齐／IPA结构校验通过，设备IPA构建20成功；模拟器CI19在Xcode编译后触及20分钟步骤超时，没有运行结果，不能算通过或宣称实体已验收。用户自行装机测试。

- 2026-10-30 至31：Android发现页左上角新增选源入口，双平台选源列表显示原站网址及独立外部浏览器按钮；网络加载8秒后及失败页提供原站对照入口，本地EPUB不显示。先读 `docs/SOURCE_WEBSITE_HANDOFF_2026-10-30.md`。Timer不得改变原请求、缓存、429冷却、登录或当前书源；打开原站不附加应用Cookie。Flutter878通过／10可选跳过，版本仍1.1.0+78，尚未重新打包。

- 2026-10-28 后续封装已交付：Android `1.1.0+78`、iOS `1.1.0/build19`，先读 `docs/releases/1.1.0-read-latency.md`。下载目录 `C:/Users/30622/Downloads/LiteTale-1.1.0-20261028/`。独立源码提交7697d5b在专用构建分支，本地feature分支／HEAD／暂存区未改变；没有正式Release。源码快照860通过／10可选跳过，设备IPA构建与iOS模拟器8项均成功，APK签名／ZIP／16KiB对齐已验，未进行本轮实体装机或大陆网络A/B。以下“未打包／未提交”对应此前优化实施阶段。

- 2026-10-28 全书源加载优化：先读 `docs/LUNA_HANDOFF_READ_LATENCY_2026-10-28.md` 与 `docs/qa/read-latency-2026-10-28/INTEGRATION.md`。全部发现标签用 `DiscoveryTab` 保活，来源／revision 隔离；普通标签切换不重载，主动刷新有效。详情／历史一次交付完整 `SourceBookDetail`；共享请求独立取消，最后调用者离开才取消物理任务，旧清理不能碰新任务。幻梦可移除队列保留 16 项／350ms／9秒及429冷却；哔哩两页一个浏览器操作但仍需两个真实页面。详情与正文缓存均有界，轻书架额外一个活动目录保持 SortNum 正确；文库8／EPUB 沿用专用缓存。最终 Flutter 860 通过／10 可选跳过，31目标分析无问题；本轮版本仍1.1.0+77，未提交、打包或测实体大陆网络／iOS，不宣称所有来源瞬时首开。保留以下既有约定。

- 1.0.0修复构建73：先读 `docs/LUNA_HANDOFF_1.0.0_FIX5.md`、`docs/qa/wenku8-rate-limit-fix5-2026-10/INTEGRATION.md`。文库8429不是登录失效或CF验证，遵守Retry-After，不得换通道重试、清登录或轮换域名。书架合并刷新，只按需读当前组，网页首组响应复用10秒一次并按host/账号代数隔离，账号变化必须清种子。生产书架已用中央BrowserSession，不能接回独立CfBookshelfLoader的全分组预读。网页队列总30秒，过期任务不得迟到导航或影响新renderer；原生封面/正文/详情缓存锁分开，详情缓存预算含排队。687 Flutter通过/6可选跳过，17目标分析及35可执行Rust单元通过；旧Rust顶层测试缺夹具与日志初始化问题仍在，不得宣称全套通过。最终模拟器429/悬挂是受控夹具；真实公开阅读已通过，真实账号书架、实体ARM64和iOS未验收。保留以下构建72的EPUB优化。

- 1.0.0 修复构建72：先读 `docs/LUNA_HANDOFF_1.0.0_FIX4.md`、`docs/qa/epub-loading-fix4-2026-10/INTEGRATION.md` 和 `docs/releases/1.0.0-fix4.md`。本地 EPUB 章节投影不重复计算全ZIP摘要，但受管归档首次验证、CRC和资源限额不能移除。字体／章节投影／元数据／编码页图分别有界复用，缓存键覆盖书籍revision、实际字体和完整视口参数；原生池仍3项，元数据8项，两者不能混用预算。最后CSS阅读器关闭45秒后释放原生池，新owner可以复用旧owner已完成的共享工作，删书或重导入则不能沿用。Android11+快速无损WebP，旧系统PNG；quality0是无损编码投入，不是降画质。全量673通过／6可选联网跳过，最终装机、像素及计时口径见整合记录。不可宣称任意书瞬时首开、首帧统计、实体120Hz或iOS已完成。以下旧记录保留为历史。

- 1.0.0 修复构建71：先读 `docs/LUNA_HANDOFF_1.0.0_FIX3.md`、`docs/qa/epub-css-engine-2026-10/INTEGRATION.md` 和 `docs/releases/1.0.0-fix3.md`。用户明确取消本地 EPUB 仿真翻页；按 localEpub 书籍身份使用普通翻页，不修改全局 curl 偏好，在线书源保留原有曲面翻页。Android 分页使用离线 CSS/Foliate 内核，逐资源分派固定与流式版式；schema3/style8保存原ZIP，同原文件再导入保留身份与进度，旧缓存仍可读。DOM位置独立于旧字符偏移。字体兼容只改浏览器副本，不改原文件、全局字体或在线混淆配套字体。来源、许可、样本实测和未支持范围分别记录，不宣称全CSS／实体性能／iOS已验收。以下早期记录保留为历史。

- 本地最新交付为 `0.1.22+64`，工程/分支不变；GitHub仍是已发布0.1.21，本轮未commit/push/评论issue。先读 `docs/LUNA_HANDOFF_0.1.22.md`、`docs/qa/shelf-device-id-2026-10/INTEGRATION.md` 和 `docs/releases/0.1.22.md`。轻书架 `x-id` 必须统一由 `ShelfDeviceId.instance` 提供：首次UUID v4保存至独立安全存储键 `litetale.lns.deviceId` 后才发送，后续WebSocket、登录/刷新HTTP共用；退出登录/账号恢复只能处理原refresh键，不能删设备ID。缓存首次完整操作；调用方超时不能清掉仍执行的平台写入并重新生成ID。格式/存储异常安全失败，不发临时编号；等待须在原网络预算内，过期/退出后不能迟到连接或提交POST。441通过/7可选跳过，8目标分析无问题，匿名公开接口实际通过；最终APK三个进程首页正常，两次重启ID加密条目不变，原轻书架及文库8登录保留。不得把loopback/存储摘要检验写成设备明文header抓包或全部正文验收。以下0.1.21及更早保留为历史。

- 0.1.21 历史交付为 `0.1.21+63`，工程/分支不变。先读 `docs/LUNA_HANDOFF_0.1.21.md`、`docs/qa/bili-mobile-2026-10/INTEGRATION.md` 与 `docs/releases/0.1.21.md`。哔哩章节使用 `www.bilinovel.net` 普通移动页，不能恢复固定桌面章节入口；原 `bili:` ID不变，每页匹配 HTTPS origin/path/完整query，续页同origin、同书同章且无query。明确拒绝访问用 `BiliSiteAccessDenied`，不能给虚假验证成功入口或因硬拒绝换主机；可见页面拒绝时禁用确认。原站正文末尾明确加载失败通知用 `contentIncomplete`，有限等待后打开原站完成阅读要求，再确认完整正文。没有伪造广告/验证完成状态，不保证绕过原站限制。正常页面确认仍须平台flush及source/revision/生命周期检查后才写有界RAM快照，不能导出Cookie。428通过/7可选跳过、7目标分析和27项离线DOM通过；设备运行结果、受控夹具与真实广告/实体平板/120Hz的边界必须分别记录。以下0.1.20及更早内容保留为历史背景。

- 0.1.20 历史交付为 `0.1.20+62`，工程/分支不变。先读 `docs/LUNA_HANDOFF_0.1.20.md`、`docs/qa/bili-verification-2026-10/INTEGRATION.md` 与 `docs/releases/0.1.20.md`。实体平板 SeaBed 遇原站挑战，本轮新增 typed Bili 验证异常、有限自动等待、同源可见验证及确认后继续阅读；不得把模拟器无挑战成功当作实体设备解拦。Cookie 留在平台，只有 Bili 两个 renderer 开启第三方 Cookie，W8默认不变。确认页面必须匹配目标/完整查询且非挑战，flush及 source/revision/生命周期检查通过后才接纳。临时公开片段仅 RAM 2分钟/8项/2MiB，只有指定 www 移动/桌面 catalog 可互用。Reader/HtmlReader/NovelInfo 的旧成功和旧失败都要丢弃，不能只清 cause。最终417通过/7可选跳过、21目标分析与18项离线DOM通过；默认直连APK阅读/翻页及普通页面验证返回通过，实体挑战/ARM64/120Hz仍未验收。以下0.1.19及更早内容保留为历史背景。

- 0.1.19 历史交付为 `0.1.19+61`，仍在 `feat/expressive-sources`。先读 `docs/LUNA_HANDOFF_0.1.19.md`、`docs/qa/bili-site-2026-10/INTEGRATION.md` 和 `docs/releases/0.1.19.md`。哔哩接线为 `BiliSiteSource` + 独立 `BiliBrowserSession`，原域 `www.bilinovel.net` 移动页面，保留桌面结构兼容；`bili:` 书/卷/章 ID 不改。搜索提交原站真实表单，旧 window 的 pending 标记阻止读取推荐内容；后续分页必须核对目标 path 和完整 query，不能接纳导航提交前的旧页成功/错误。详情读取基本页和整本目录两个逻辑页面；移动目录明确验证失败时只回退一次到本站桌面目录，最多三次导航，不恢复逐卷 API 扇出。旧 `BiliApiSource` 仅留历史，不能重新注册其第三方 API。已移除维基文库、读书之家内置入口，保留用户数据和 ID→原站约束，明确手动导入的规则可保留。
- 首次网页组件 attach 使用操作剩余总预算，不能套已挂接平台命令的5秒上限；真正的 mode/load/JS 命令仍最长5秒。375项全量测试、冷启动相关复核和最终安装证据以0.1.19整合记录为准。
- 0.1.19 正文使用原站 `www.linovelib.com` 桌面阅读器；UA 保留设备实际 Chromium 版本，每次操作先复位移动模式，仅章节/目录回退改桌面模式，不能串入文库8。直接 Android WebView 几何对照发现不可见重复 `p` 是 absolute 且 bounds 宽高均0；只过滤这一定点条件，不删除所有 absolute、不按文本全局去重或重排。SeaBed/Re 样本提取分别102/26段，与原站实际绘制段落顺序相符，不能据此宣称全书库无误。`.csgo` 就绪猜测已撤掉；公开 zation.js 只是广告脚本。早期代理对照与最终默认网络须分别记录，APK 无代理配置，测试后恢复原代理状态。浏览器命令、排队和读取有超时，过期代数不能重置新 renderer，不导出 Cookie/账号。物理 ARM64/120Hz 性能仍未验收。以下 0.1.18 段落保留为历史基线，哔哩实现和内置来源以 0.1.19 记录为准。

- 0.1.18：滚动/分页 reader 用请求及书源会话代数拒绝旧成功和旧失败；SourceChapter 与字体成对保存。进度共用串行合并队列，正文不等待磁盘；本地历史仍沿用书源+书籍语义。规则源 ID 与原站关联在移除后保留，旧三源 ID 不迁移；只支持明确列出的 CSS/JSON 子集，外部规则不执行 JS/登录/加密。内置 SF 公开目录、读书之家、条件性维基文库；哔哩为独立 SourceId.bili / bili: 的试用入口，通过 lnovel.animes.garden 公共 API；实测接口正文有重复段落，未通过内容完整性验收，选源/推荐/详情必须保留提示，不能替换旧 lnovel.tw / lnv:。哔哩书名查找是公开榜单逐页匹配，不是全站搜索；分卷最多3并发，80卷/10000章/30s目录总预算，超限明确失败。不能把网络超时、上游502或模拟器截图写成在线恢复/120Hz达标。桥报告、实际在线失败与最终安装验证均在 optimization-2026-10 目录，优先以 INTEGRATION.md 为准。

- 最新工作分支 `feat/expressive-sources`，版本 `0.1.18+55`。全局优化先读 `docs/LUNA_HANDOFF_0.1.18.md`、`docs/qa/optimization-2026-10/INTEGRATION.md` 与 `docs/releases/0.1.18.md`；双书源历史先读 `docs/LUNA_HANDOFF_0.1.17.md`、`docs/API_STABILITY_REVIEW_0.1.17.md`，安装后验收见 `docs/qa/0.1.17/device-checks.md`；文库8持续加载背景见 `docs/LUNA_HANDOFF_0.1.16.md`。网页命令必须有超时，过期控制器用代数隔离重建，GET 不等待图片全部加载。其余工作优先读 `docs/releases/0.1.15.md`、`docs/LUNA_HANDOFF_0.1.15.md`、`docs/LUNA_HANDOFF_0.1.14.md` 和 `docs/BOOK_CURL_HANDOFF_0.0.19-dev.13.md`。平板横屏采用真正双页；`ReaderViewportLayout` 的尺寸、系统字号缩放与粗体必须同时用于分页和绘制，`ReaderPosition` 保留旋转锚点。阅读时不显示页码、时间或进度，`ReaderSystemUiScope` 按路由生命周期控制系统栏。第三源 `lnovel` / `lnv:` 公开免登录；搜索是有明确提示的目录逐页查找，不是站端全文搜索。Android SDK 已迁至 `D:\Codex-Migrated\Android\Sdk`。

- 0.1.17：文库8搜索使用同源真实 GBK 表单；搜索第一页允许省略 page=1，分页复用按查询隔离的真实下一页链接，不重复 POST。只有明确搜索间隔提示才等待最多10秒并重读一次 GET，持续限流有限失败。轻书架只读请求瞬时失败重连一次，每次总计20秒，登录/写入不重试；5xx不清凭据，只有明确认证失败才失效。刷新合并、账号代数隔离和凭据串行落盘必须保留。轻书架当前网络匿名 Hub 502，API根地址502/超时，不能把离线夹具通过当作在线正文恢复。

- 0.1.15 用户改为“我的 → 显示”，直接进入精简显示页；`SettingsPage` 保留类名作为兼容入口。只保留主题与纸张、字体、阅读显示和地区字形；阅读显示保留排版、阅读模式和仿真翻页效果，移除点击/音量键/章节边界/误返/亮屏等操作选项的 UI。不要恢复设置总页、更新/数据/语言/关于分组。关于、阅读统计与书源仍在“我的”独立进入。仅移除 UI，不删除本机偏好或后台实现；文库8沿用 0.1.14 已验收的同源会话路径。

- 设置实现位于 `lib/settings/`，首页原设置文件仅转导出。分组和操作参考 LightNovelReader 1.1.0（固定源码链接见 `docs/LNR_SETTINGS_REFERENCE_REVIEW.md`）；数据与更新必须调用 LiteTale 自有服务。快照采用 `.litetale` 版本化白名单，不兼容上游 `.lnr`，不携带账号/会话；两库在一个 SQLite 事务中恢复，媒体先写摘要路径，禁止覆盖或删除旧字体/纸张。阅读统计只计真实前台阅读并按书源区分；不要从旧进度虚构阅读时长。汉字变体选择地区字形，不转换正文。设置移植已完成；本轮修复记录见 0.1.11 字体、文库8和图标报告。
- 文库8镜像只支持 HTTPS 的 `wenku8.net` 或子域名根地址，与 WebView 登录 cookie 域保持一致；不能通过放宽 host 校验把原站会话转发给任意镜像。快照覆盖 reading 类别会替换全部书源本机历史和统计，确认文案必须明确，不得说只替换当前源。
- 0.1.13 用户要求“我的”及内部所有操作页的主卡片和操作行填满整行，不是只改入口页。`LeftAlignedScrollView/ListView/CustomScrollView` 默认没有内容宽度上限，仅保留手机/平板正常边距，滚动视口全宽；不要恢复居中或 720/760 dp 单侧窄列。范围包括全部设置子页、字体、数据、日志、统计、下载、关于、账户与登录。局部主题缩略图、图标、图例和验证码保留正常尺寸，两侧边距必须可以拖动。文库8首页逐个识别有效书链接/封面/同卡片书名，不依赖栏目位置；WebView 只返回最小 JSON 书目字段。公开原生 HTML 路径仍遇到 403，旧 Android 接口未返回有效读数据；不得把浏览器夹具通过或封面 200 当作全站 API 恢复。0.1.14 的同源网页备用覆盖详情、目录、正文、分类、排行及搜索；尚未验证的在线能力和仍走原生接口的功能必须单独说明。

- 0.1.11 稳定优先：轻书架混淆正文继续使用配套章节字体；普通 Unicode 章节标题单独使用阅读设置字体。未经独立字表验证的 CJK/GID 排序解码仅保存在 build/ 的 QA 实验中，不得写进生产。文库8的 WebView 备用流只读取已验证的配置同源页面最小字段，不回写网页登录 Cookie；持续 Cloudflare 拦截仍需明确说明，不能把 fixture 通过当作联网恢复。非紫色 launcher 资源从对应类型/尺寸的 iris PNG 仅重新配色，不能重画、缩放或改变 alpha。
- 0.1.14：首页“选择书源”直接打开 `SourceSettingsPage`；设置顺序为“显示、更新、关于”，用户要求移除整个“数据”分组，不能自行恢复。后台快照/日志实现及用户本机数据保留，没有批量删除文件。阅读统计入口仍在“我的”。验证码和登录错误独立；CAPTCHA 与登录 POST 固定同一传输/host，POST 不自动重试。浏览器 GET 串行、超时有上限，读取后转 about:blank；可见站点验证只能接纳配置同源正常页面，浏览器模式与登录标记按 host 保存。搜索/标签使用 GBK 查询编码，不按 UTF-8 解码遗留百分编码。测试截图只保存必要页面，不导出账号 DOM、密码、Cookie 或原始日志。
- 0.1.14 登录持久化要求正常页面 `ready && authenticated`，Android CookieManager flush 完成后才保存 host 标记；记住登录的 select 选择有效持久选项，不可赋予不存在的 value。确认同源 GET 重定向到 login.php 时启用该 host 的浏览器模式、清除标记并通知 AuthCubit，网络错误/挑战不清登录。列表标题只从同一卡片的同书号链接匹配；单本搜索重定向复用严格原始查询校验。最终 Flutter 229 通过、2 可选联网跳过；真实设备检查及 APK 摘要以 0.1.14 交付记录为准。

- `FontSettingsCubit` 分别保存全局与阅读字体，导入的 TTF／OTF 校验后以 SHA-256 文件名存入应用内部。阅读测量和绘制都必须使用 `ReaderLoaded.fontFamily`；源自加密章节的 `chapterFont` 优先于自定义阅读字体，不可覆盖成普通字体。换字体沿用 `ReaderPosition` 重排，不重新请求已加载正文。字体导入实测入口为 `tools/qa_font_import_android.py`，设备测试为 `integration_test/font_import_test.dart`。

- 旧动效记录可看 `docs/VENERA_COVER_HANDOFF_0.0.19-dev.5.md` 和 `docs/NOVELLA_MOTION_HANDOFF_0.0.19-dev.2.md`，仅作历史依据。dev.8 撤掉封面淡入、按压层、点击翻页动画和阅读菜单滑入；用户之后指定 dev.9 的所有全屏页面用左右水平覆盖转场，不用页面淡入淡出。弹窗和底部菜单不在该范围；不要误把旧封面/阅读器动效搬回。设备测试使用带版本保护的 `tools/test_android_motion.ps1`，不要让 Flutter drive 自动降级卸载已有应用。

- 主工程和唯一工作目录为 `D:\Projects\LiteTale`。C 盘旧工程内容已由用户手动清空，原目录可能仍作为空目录保留。
- 接手先读 `docs/LUNA_HANDOFF_0.0.18.md`，并检查 `git status`；本轮多书源实现保留在工作区。
- 用户要求一次只使用一个书源，设置里切换并分别保留账号登录；不得混合不同源的书架、搜索和历史。
- 用户明确禁止批量删除文件或目录。不得执行 `del /s`、`rd /s`、`rmdir /s`、`Remove-Item -Recurse`、`rm -rf`。确需删除时仅能一次删除一个明确路径的文件；需要批量删除则请用户手动处理。
- Android 构建入口为 `tools/build_android.ps1`。设备测试 fixture 不是用户真实账号的数据，不要据此声称受限接口已实测通过。
- 2026-09-11 迁移审查：C 盘 `C:\Users\30622\Documents\Codex\2026-08-31\x\work\wild-source` 中 Astra 的 60 个已修改或新增路径均已在本工程找到；D 盘包含后续正式版、品牌和 GitHub 发布修正。后续 Astra 工作只在 `D:\Projects\LiteTale` 进行，不要回到 C 盘旧目录编辑。
- Astra 后续只在 `D:\Projects\LiteTale` 工作；C 盘旧工程内容已不存在，不要尝试从 C 盘恢复或继续编辑。
