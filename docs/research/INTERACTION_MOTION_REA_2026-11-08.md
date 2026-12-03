# LiteTale 进书、退书与组件交互调研

日期：2026-11-08。基线为工作区 `feat/expressive-sources`（HEAD `7f5cb216`，实际实现包含未提交改动）和已交付的 Android **v1.2.3 build20**。本轮只调研、记录和给出方案。

## 参考项目与证据

| 项目 | 核对范围 | 可借鉴的做法 |
| --- | --- | --- |
| [Aves 1.15.9](https://github.com/deckerst/aves/releases/tag/v1.15.9) | 官方 Izzy x86_64 APK，SHA-256 `8e69d5c913c5f2af22c61d4cb0bee60c6c8fd0919ee66c96d6e1eef433032683`；REA 确认包名 `deckers.thibault.aves`、内部版本 18304 和 Flutter AOT。模拟器只观察了首次欢迎页，查看器细节来自固定源码。 | [网格项目](https://github.com/deckerst/aves/blob/da49acde70a259986cc3b5b6b8f9d63337495e40/lib/widgets/collection/grid/tile.dart#L103-L125) 只对当前目标隐藏缩略图并保留原组件，快速滑动时允许取消离屏缩略任务；[缩略图加载](https://github.com/deckerst/aves/blob/da49acde70a259986cc3b5b6b8f9d63337495e40/lib/widgets/common/thumbnail/image.dart#L96-L127) 先用已有的小图，再按需要加载目标尺寸。可借鉴状态与解码复用；LiteTale 保留已经确认的无封面放大设计。 |
| [Yomiru 1.6.0](https://github.com/hesitation-snow/Yomiru) | 复用 11-02 的同一官方 APK 和 REA 模拟器证据。此前录像实际观察到详情返回时原列表和已显示封面保留。 | 返回时维持用户的滚动上下文。封闭的 Flutter AOT 不能确认该应用的业务调度、曲线或帧耗时。见[原始调研](DETAIL_COVER_RESEARCH_2026-11-02.md)。 |
| [Novella 2.7.0](https://github.com/celia-sh/Novella/tree/bedd62c5a20aa80e9bf922b33ea12887d991aa8a) | 复用 11-02 的正式 IPA 库存和 Hermes 包证据；此次补读同版本源码。未运行 iOS。 | [首屏](https://github.com/celia-sh/Novella/blob/bedd62c5a20aa80e9bf922b33ea12887d991aa8a/apps/mobile/src/screens/book-detail-screen.tsx#L128-L170) 沿用列表封面、标题；[重获焦点](https://github.com/celia-sh/Novella/blob/bedd62c5a20aa80e9bf922b33ea12887d991aa8a/apps/mobile/src/hooks/use-book-detail.ts#L63-L115) 保留就绪内容再刷新；[预读](https://github.com/celia-sh/Novella/blob/bedd62c5a20aa80e9bf922b33ea12887d991aa8a/apps/mobile/src/hooks/use-reader-chapter-preload.ts#L30-L64) 在空闲阶段安排且可取消。保留这些原则，首章立即读，也不移植 500 ms 骨架最短等待。 |
| [Wonderous](https://github.com/gskinnerTeam/flutter-wonderous-app/tree/747b945a7e5239356bf2664261aa2f3b020b8898) | Flutter 固定源码对照，未运行发行包。 | [按压反馈](https://github.com/gskinnerTeam/flutter-wonderous-app/blob/747b945a7e5239356bf2664261aa2f3b020b8898/lib/ui/common/controls/buttons.dart#L194-L236) 由单个按钮处理按下、松手与取消；[标签页](https://github.com/gskinnerTeam/flutter-wonderous-app/blob/747b945a7e5239356bf2664261aa2f3b020b8898/lib/ui/common/lazy_indexed_stack.dart#L24-L49) 首次访问才挂载，之后保留。适合把细小反馈限制在触发组件。 |

REA 证据：Aves 清单 `ev_e71c12bc76ae8fe094be8a9eee3399798d5150c1a4f3a0cfe0929dc08adfd981`、Flutter 身份 `ev_19656fcedff7574e64a56a123005e540fdd9aa0e49c8138badde61337e75be1c`、欢迎页 `ev_a58470c62b8fd1f95e70644f4e313b4dbbd0f7ca1fec12ec895f9da25d4d456f`。Yomiru APK 清单 `ev_94b83a729d44350d477ca793bfca0c672149e46a2bc6c1a41a77504c883a272d`、详情画面 `ev_1fa201c2746eca10094f2002f39afcb5701413b1af9173565b001111907623f8`；Novella IPA 库存 `ev_c2058083b45094e2a6810fa9a9bab62ccfa0a0a9e6726d05e35a5a59d0ce49da`。

## LiteTale：已确认的路径与待测的瓶颈

| 优先级 | 观察 | 为什么值得先做 |
| --- | --- | --- |
| P1 · 正文返回 | [`novel_info_page.dart:229`](../../lib/pages/novel/novel_info_page.dart#L229) 的 `pushNamed` 在 pop 开始就交还结果，随后 `loadHistory()` 可能在退场时重建下面的详情。历史标签的相似回调会进入 `HistoryLoading`，卸载可见列表。 | 已确定是转场期间的工作重叠；耗时大小仍需测。快速返回、进度没有变化时也不需要更新整页。 |
| P2 · 列表进详情 | [`novel_info_page.dart:105`](../../lib/pages/novel/novel_info_page.dart#L105) 在提示头部和完整详情之间换子树；[`book_details_view.dart:91`](../../lib/widgets/book_details_view.dart#L91) 仍在 `build` 扫描整份目录，Sliver 只延迟行组件。[`book_cover_image.dart:174`](../../lib/widgets/book_cover_image.dart#L174) 的 Android 路径会排缩略预览任务，Android 当前不消费该预览。带 BlurHash 的 URL 可能在首个 `await` 前跑像素循环。 | 快命中的详情反而更容易和入场重叠。保留头部和已有解码，目录元数据只在输入改变时计算；无消费者的缩略工作直接不排。 |
| P3 · 详情进正文 | 在线分页缓存未命中会同步 `TextPainter` 排版；滚动正文有同步解析。快速返回的章节与沉浸式边距变化可能导致再排一次。Android 仿真翻页开启时还有原生视图、截图与编码，iOS 非背景玻璃控件可能随路由可见性重新挂载。 | 分开测首章 I/O、解析、布局、Raster 和原生挂载；没有证据时不把分页、玻璃或毛玻璃底栏判为根因。 |
| P4 · 小组件反馈 | [`novel_cover_card.dart:29`](../../lib/widgets/novel_cover_card.dart#L29) 的 `InkWell` 水波在不透明封面之下，书架部分卡片只有手势回调。卷标题的箭头直接改变，现有底栏指示器已经能从当前进度接续。 | 封面只加看得见的按压层，目录只动箭头。避免整卡缩放或逐行进场带来的重排。 |

Android 全局页面目前是 300 ms 水平平移，子页有 `RepaintBoundary`；iOS 使用 Cupertino 路由。不能把所有慢帧归因于这条曲线，也不应覆盖 build20 的 Android 目录纵向动效。历史约定与 [`app_motion_test.dart:70`](../../test/app_motion_test.dart#L70) 要求保留无封面 Hero、原页静止的覆盖关系。

## 推荐施工顺序

1. **先隔离退场和进度刷新。** 复用 [`reader_chapter_sheet.dart:78`](../../lib/widgets/reader_chapter_sheet.dart#L78) 的 `route.completed`，保留路由名、参数、返回值和原生侧滑。实际返回完成、页面仍有效且书源/会话未变时刷新；取消侧滑无刷新。进度写入照常；比较旧、新阅读位置，相同就不发状态。同源历史静默更新，成功时只更新变化条目，来源或账号切换仍按现有隔离逻辑重置。
2. **再稳定详情首帧。** 列表点击仍立即开始请求，提示与完整详情共用同一头部；依照书籍 ID、书源/代数、请求头及真实解码规格复用已就绪封面，没就绪沿用现有占位/渐变。首次解析目录时缓存卷章总数、续读索引和可见行映射；只在目录或对应展开状态变化时重算。保留按需创建行。Android 跳过没有消费者的小图预览，保留原图缓存和已揭示状态；iOS 需要的预览及颜色继续使用。没有固定延迟、二次下载或无界预读。
3. **最后统一少量按压反馈。** Android 书卡使用裁剪到卡片内、盖在封面上方的 Material 按压层，按下即响应，松手或取消后回落；已有 Material 反馈的按钮沿用。卷章箭头只旋转自身，建议试 160 ms、沿用 `Curves.easeOutQuad`，列表依旧延迟创建。关闭动画时状态直接变化。iOS 沿用原生玻璃按压，不给平台视图再叠缩放；不动翻页、图片预览、底栏和主题。
4. **仅在测量确认后调整正文和原生层。** 首章请求优先，非必需的下一章预读、额外封面颜色采样或仿真页截图等到首屏/转场就绪，并取消过期任务。`TextPainter` 保持 Flutter UI 排版上下文，先消除无效重复和用对缓存。iOS 用实测的原生视图创建/布局耗时决定是否保留更多层，继续限制被覆盖页面的点击与无障碍焦点。

## 运行基线和验收口径

- LiteTale build20 x86_64 APK SHA-256 `33800e1ef1eed8db9f8a90a2e331eff70564f67eb4bda50259fa47d3054ca6af`。REA Flutter 证据 `ev_89fffa3936ec780f3d9a41717b4b1508394f7eb9a77e556fb3bb2aa9201e3cb7`，已安装同摘要 `ev_00795b143b4846fa01f0e8d34fbcdbbab1f663ca93ee8b1343268a76043e53ea`。独立 Android 15 x86_64 模拟器，1080×2400，60 Hz；只导入自制 EPUB，用来排除在线书源等待。详情端点 `ev_3f898ad6f1e1427621ae5886a79574e8b15d9ca2b3ab73b5a9da47c1bd9d82cc`。
- 首次进正文可见系统全屏提示（REA `ev_cac04b8f35368655ce058adc971a92b875da55efb41e3449538fd53b0ccf76d4`）。`lite-trace.perfetto-trace` 有 193 条实际帧/事务切片，其中没有 Flutter `SurfaceView` 层；能说明窗口和系统栏参与，不能拿它算 Flutter 掉帧比例或把期限超时归给某段 Dart 代码。[FrameTimeline 适用范围](https://perfetto.dev/docs/data-sources/frametimeline)。原始捕获、坐标和摘要在 `build/research/interaction-motion-2026-11-08/`。
- 清除系统首次提示后的 `lite-video.mp4` 和逐帧接触表 `lite-video-contact.png` 可辨认详情进入正文、正文向右退出到详情、详情返回本地书库。录像以画面核对阶段，脚本动作名仅表示输入意图；末次动作未在该录像中重新打开详情。`rea-records.json` 保留本轮 14 个目标相关 REA 记录。Aves 欢迎页要求主动同意条款，本轮仅观察欢迎页，未进入查看器。
- 后续 A/B 用同一设备、同一本短书/长目录、本地 EPUB/在线章；分别测“列表进详情、详情退回、进正文、正文退回”，冷/暖缓存各至少 10 次，网络耗时单列。用 [Flutter Profile 帧分析](https://docs.flutter.dev/perf/ui-performance) 和 [`addTimingsCallback`](https://api.flutter.dev/flutter/scheduler/SchedulerBinding/addTimingsCallback.html) 记录 UI/Raster P95、各阶段超刷新预算帧数、最长帧及点按到可读时间。60 Hz 预算约 16.67 ms，120 Hz 约 8.33 ms；看真实刷新率，UI 与 Raster 不能简单相加。iOS 本地 Apple Books 独立于应用内阅读，单列；模拟器录像只检验方向、首帧与返回位置，不代表实体设备帧率。

## 第一轮实现与验证

- 详情、历史和正文继续使用原来的书籍路由、参数及平台转场。退场完成才刷新，过期书源/会话不应用；详情只在续读位置有变化时更新。同源历史保留列表和行元素，结果相同不重建，换源仍按原流程更新。
- 详情的加载态和就绪态共用滚动页与头部。已显示、仍在 Flutter 内存缓存且尺寸合适的同源封面直接复用，缺图或换封面走原路径。Android 没有预览消费者时跳过 BlurHash 和缩略图采样，保留原封面淡入规则。目录总数和展开行偏移独立计算，章节只在可见列表需要时取出。
- Android 书卡使用局部按压层，松手或取消以 120 ms 退回；卷标题的箭头以 160 ms 旋转。减少动态效果时直接换状态。保留 iOS 系统玻璃、翻页、Android 目录进出方向和底栏。
- Flutter 回归验证了退场完成前没有刷新回调、旧书源结果隔离、无变化的进度不发新状态、同一头部元素延续、复用解码和按压取消。10,000 章样本展开时读取少于 100 章，首行正确。目标静态分析通过。本轮未改版本、未重新封装；未测实体帧率，也未据此改正文排版或原生平台视图生命周期。
