# LiteTale v1.2.8test3 后续三项 UI 修订（2026-12-03）

本轮由 Antigravity 原生对话在 `D:/Projects/LiteTale`（`feat/expressive-sources` @ `7f5cb216a6cb7dce43e4d1ab94787d5c83355321`，真实暂存区为空）独立完成以下三项界面修订。未修改版本号、未封装、未触发 CI、未提交或推送。旧 `v1.2.8test3`（`b164` / Android `2164`）包**不包含**本轮修订。

## 一、缓存详情进入时图标先旧后新闪变修复

### 证据口径与边界说明

在实机截图 `D:/Tencent Files/3062278642/nt_qq/nt_data/Pic/2026-12/Ori/f01cf9e3498a7dffc0e20e999d77758a.png` 中可观察到：
- 顶部返回按钮显示 `CupertinoIcons.chevron_back` + 扁平描边圆；
- 右上动作条显示 `CupertinoIcons.tag` + `CupertinoIcons.refresh` + 扁平描边胶囊；
- 左下收藏按钮显示 `CupertinoIcons.bookmark_fill` + 扁平蓝底圆；
- 书名已显示（`hintTitle == info.title`），而作者/简介/阅读按钮/目录尚未显现，底栏尚未退出。

单张静态截图仅能观察到三组控件在当时画面处于 Flutter `attachmentFallback` 占位外观，**无法直接证明真机恰好命中了 `lateDuringSlide`、100ms 超时或 3 个 `UIGlassEffect` 的真实创建时长**。源码走读与 Mock 平台视图测试可以证明并修正如下可复现的详情交接路径（真实设备的唯一触发根因与无闪观感仍待上机复测，`deviceTested: false`）：
1. **缓存详情同步初始化缺失导致后挂载与预热绕过**：
   - `NovelInfoCubit.load()` 此前对 RAM `_detailCache`（`source_api.dart`）与磁盘 `_diskCache`（`source_cache_store.dart`）均先同步 `emit(NovelInfoLoading())` 再异步读取详情与 `optionalHistory()`。
   - 首帧仅 `IosReaderBackButton` 在树上向 `IosPageChromeWarmup` 注册（`_pending = 1`）；`AppleGlassActions`（`novel_info_page.dart:270`）和收藏 `ReaderRoundAction`（`book_details_view.dart:531`）首帧均未挂载。
   - 预热释放（或 `maximumHold` 超时）把 `entranceStarted` 置为 `true` 后，`NovelInfoLoaded` 才到达并挂载右上动作条与收藏按钮，可在 `_AppleChrome._created` 命中 `lateDuringSlide -> _deferPreviewHandoff = true`，使之以 Flutter `CupertinoIcons` 占位渲染直到路由动画结束后才切到 UIKit SF Symbols。
2. **预热超时余量与 `chromeAtRest` 滞后一帧**：
   - 原 `IosPageChromeWarmup.maximumHold = 100ms` 对多控件并发创建余量较紧；
   - `_IosPageArrivalState` 原为 `chromeAtRest: _chromeAtRest && _pending == null`，在 `AnimationStatus.completed` 且 `BookDetailsView` 已启动 reveal 后，仍需多等一次 post-frame 才清 `_pending`，使占位状态在动画完成首帧仍维持一帧。

### 修改内容

- [source_cache_store.dart](file:///D:/Projects/LiteTale/lib/services/source_cache_store.dart)：新增 `SourceCacheStore.readDetailSync`（上限 `maxSyncBytes = 2MiB`；非正预算直接返回 `null`；通过已打开的 `RandomAccessFile` 句柄校验真实长度并至多读取 `maxSyncBytes + 1` 字节、`finally` 关闭句柄，真实文件超出预算时直接返回 `null` 交还异步路径且不删除合法大缓存，同时保留 TTL 与来源作用域隔离）。
- [source_api.dart](file:///D:/Projects/LiteTale/lib/sources/source_api.dart)：新增 `peekBookDetail({required String aid})`（先查 `_detailCache` RAM，再查 `_diskCache.readDetailSync` 并回填 RAM，不发网络请求），并补充测试辅助 `debugSeedBookDetailCache`。
- [novel_info_cubit.dart](file:///D:/Projects/LiteTale/lib/pages/novel/novel_info_cubit.dart)：`NovelInfoCubit` 构造时通过 `peekDetail` / `w8.peekBookDetail` 同步命中缓存即直接以 `NovelInfoLoaded` 为初始状态（支持可选 `initialHistory`），首次 `load()` 不再回落 `NovelInfoLoading()`，仅后台同步 `loadHistory()`；手动 `refreshDetail()` / `load(refresh: true)` 仍按原刷新路径执行。
- [novel_info_page.dart](file:///D:/Projects/LiteTale/lib/pages/novel/novel_info_page.dart) 与 [history_page.dart](file:///D:/Projects/LiteTale/lib/pages/home/history_page.dart)：历史页点击条目传入 `initialHistory` 给 `novelInfoRoute` / `NovelInfoPage` / `NovelInfoCubit`，首帧即同步具备 `继续阅读` 文案、恢复章节与完整 3 组原生玻璃控件；封面 Hero、可取消侧滑、背景虚化与局部进度过渡全部保留。
- [ios_page_arrival.dart](file:///D:/Projects/LiteTale/lib/theme/ios_page_arrival.dart)：`IosPageChromeWarmup.maximumHold` 默认上限从 `100ms` 放宽至 `200ms`（视图就绪后仍立即释放，不额外睡眠），并移除 `chromeAtRest` 对 `_pending == null` 的冗余一帧延迟。
- **小组件图标基准**：未修改 `ios/Runner/AppleGlassPlugin.swift`（Git blob hash `bb4cfbf50643a3bbc596852ecd0401ddfb8aa0ef` 与 `v1.2.8test2` `b7350a01f4728d96dab3d70be5ac94a6bf40fa94` 逐字节一致），完整保留 22pt、44pt 槽位、`.regular/.medium` 与矢量符号体系。

## 二、移除历史页顶部书源滑块

- 定位到 [history_page.dart](file:///D:/Projects/LiteTale/lib/pages/home/history_page.dart) 中 `AppBar.bottom` 固定渲染的 `AppSegmentedButton<_HistoryTabSegment>`：在 iOS（`!supportsLocalEpub`）下仅剩 `activeSource.value.label` 单段按钮（如「幻梦轻小说」），并占据 56pt 高度。
- 修改：`AppBar.bottom` 仅在 `supportsLocalEpub` 为真时构建（Android/桌面保留在线书源与「本地 EPUB」双段切换）；iOS 端移除单段滑块与 `PreferredSize` 高度。
- 保留历史卡片、章节蓝胶囊、按源隔离、继续阅读、清空确认/范围、底栏与封面过渡，未混杂或删改历史数据。

## 三、设置页网站入口与首页验证入口区分

- 修改 [source_settings.dart](file:///D:/Projects/LiteTale/lib/widgets/source_settings.dart)：新增 `_opensWebsiteInSettings(SourceId)` 判定 `SourceId.bili`、`SourceId.lnovel`、`SourceId.huanmeng` 以及 `source.isRule && source.ruleId == 'sfacg_public'`（按真实规则 ID 识别，不依赖中文显示名）。
- 以上四源在「书源与账号」第二行恢复为「打开原网站」，点击调用 `openSourceWebsite(context, website)`（外部浏览器打开，不进 `SourceAccessVerificationPage`，不转存应用 Cookie，不改来源/账号/缓存），并随原生 `AppleGlassMenu` 选源即时更新。
- 保留文库8/轻书架的「原站登录」账号菜单（登录/重新登录/退出登录/原站验证）、其他自定义导入规则的「原站验证」，以及首页/发现/搜索/详情错误页的「原站验证」+ 单圆形重试按钮与底层验证回路。

## 四、验证与边界

- 静态分析：`dart analyze --no-fatal-warnings lib/services/source_cache_store.dart test/source_cache_store_test.dart test/detail_glass_handoff_test.dart` 与 `dart analyze --no-fatal-warnings lib test/detail_glass_handoff_test.dart test/ios_solid_surfaces_test.dart test/source_website_widgets_test.dart` -> `0` 错误（本次改动与新增文件零告警）。
- 专项测试：
  - `test/source_cache_store_test.dart`、`test/detail_glass_handoff_test.dart`、`build/qa/test3-ui-followup-review-20261203/sync_bound_repro_test.dart`（含句柄级真实文件字节上限、非正预算、作用域、TTL 与超大合法缓存不删交还异步读取回归）：全部通过。
  - `test/detail_loading_and_reveal_test.dart`、`test/source_website_widgets_test.dart`、`test/ios_solid_surfaces_test.dart`、`test/bookshelf_loading_test.dart --plain-name "local EPUB entry points"`、`test/ios_glass_navigation_test.dart` 定向基准/交接、以及 `test/ios_shelf_toolbar_motion_test.dart` / `test/bookshelf_cover_flight_test.dart` / `test/source_access/`：全部通过。
- Swift 图标基准核验：`git hash-object ios/Runner/AppleGlassPlugin.swift` == `git rev-parse b7350a01f4728d96dab3d70be5ac94a6bf40fa94:ios/Runner/AppleGlassPlugin.swift`（`bb4cfbf50643a3bbc596852ecd0401ddfb8aa0ef`）。
- **未验真机部分（`deviceTested: false`）**：本机为 Windows，无法运行 Xcode 编译或连接 iOS 真机实测；真机上的首帧 UIKit Liquid Glass 消闪观感、Safari/外部浏览器拉起体验及历史页实机排版仍待后续打包后由用户真机验收。


## 五、Codex 独立验收

### 需求与图标核验

三项改动通过代码验收：缓存详情首帧加载与原生控件交接、iOS 历史页单段书源滑块移除、四个指定源在设置页恢复外部网站入口。原生图标文件与 test2 基准逐字节一致，首页验证及现有阅读交互保持。

### 缓存读取补修与验证

独立复现了索引尺寸偏小而实际文件超限时仍被完整同步读取的问题，已交 Neon 补修为句柄长度校验及有界读取；超限合法缓存保留异步路径。初轮 51 项相关检查通过，补修后缓存与控件交接 16 项（含独立复现用例）通过，两组有重叠不累计；最终 11 文件静态分析无问题。日志与源码 SHA-256 见 `build/qa/test3-ui-followup-review-20261203/acceptance.json`。

### 交付边界

本轮未封装、未改版本或触发 CI；已交付的 b164 test3 包不含本轮修订。Windows Widget/Mock 检查通过不代表真机消闪已验收，`deviceTested: false`。原分支 HEAD 与真实空暂存区保持。
