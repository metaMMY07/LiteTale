# 动效替换范围

审查基线为 `5ecf52c`（当前 `feat/android-motion` 工作区）。本文只定义撤回旧动效和接入 Novella Android 参考实现时的文件边界；本轮未修改源码、未构建、未操作设备，也不预设参考实现的具体动画参数。

## 结论

当前工作区把页面转场、返回手势、阅读器翻页、阅读菜单、图片首帧和封面 Hero 绑在同一组新增文件与入口改动上。用户明确不接受上一版封面放大和图片淡入；root 已确定撤回封面 Hero、图片淡入、自定义返回组合，并按 Novella 参考保留阅读页 220 ms 翻页、改为纯滑动 250 ms 阅读菜单。异步重新分页的数据一致性修复和安装/校验保护不属于动效，应独立保留。

## 应撤回或改写的旧动效实现

| 范围 | 当前改动 | 处理意见 |
| --- | --- | --- |
| `lib/theme/app_motion.dart:1-58` | 新增 `AppMotion`、300 ms Android builder、PredictiveBack/Fade Forwards 组合和系统减少动画分支 | 撤回自定义 Android 返回 builder及其全局接线。若新实现需要共享时长常量，可只保留与 Novella 对齐的中性常量；不要保留旧的 PredictiveBack/Fade Forwards 组合。 |
| `lib/services/reader_page_controller.dart:1-30` | 新增 220 ms `animateToPage`、`_turning` 和滚动中拒绝重入 | 220 ms 翻页和重入保护已确认与 Novella 参考一致，应迁移/保留；若重写文件，去掉对旧 `AppMotion` 的依赖，不把它和已撤回的页面返回组合绑定。 |
| `lib/widgets/book_cover_hero.dart:1-18` | 新增共享封面 Hero、`transitionOnUserGestures` 和减少动画开关 | 整体撤回或由参考实现替换。 |
| `lib/widgets/image_reveal.dart:1-45` | 新增解码帧淡入、同步缓存短路和加载占位 | 整体撤回或由参考实现替换。 |
| `lib/theme/material_you.dart:4,22-29` | 引入 `app_motion.dart` 并全局安装自定义页面转场 | 撤回这两个语义改动；保留原 Material You 主题。若参考实现仍需要全局 builder，应以新实现重新接入。 |
| `android/app/src/main/AndroidManifest.xml:9` | 新增 `android:enableOnBackInvokedCallback="true"` | 旧 PredictiveBack 方案的一部分。默认列为撤回项；只有参考实现仍使用 Android 系统返回回调时才重新保留。 |

`lib/widgets/novel_cover_card.dart:5,7-50` 的 `StatefulWidget`、每卡片 `_coverTag`、参数 Map 和 `BookCoverHero` 全部属于旧 Hero 入口，应撤回到原来的字符串导航和 `CachedImage`。`lib/main.dart:161-171` 的 Map 参数解析、`lib/pages/novel/novel_info_page.dart:23-33,169-193,357-423` 的 `coverPreview`/`coverTag`/`_CoverPreview`/详情 Hero 也应一起撤回或按新参考实现重写。详情页原有下载、书架、章节和加载错误逻辑要保留。

`lib/widgets/cached_image.dart:8,91-98` 的 `ImageReveal` import 和 `frameBuilder` 是旧图片淡入的唯一生产接线，应撤回并恢复原 `loadingBuilder` 行为。该文件中原有 URL 校验、书源请求、错误处理和 `FilterQuality.medium` 不属于动效替换范围，应保留。

`lib/pages/novel/reader_page.dart` 必须按语义拆分处理：

- `:24` 的自定义返回/动画接线应撤回；`:25` 的 `ReaderPageController`、`:139,145-147` 的 controller 和 `:188-193,216-220,283-301` 的 `_turnPage`/重入保护按 Novella 参考保留 220 ms 翻页语义。若实现改名，必须迁移该行为并保留系统减少动画时的即时翻页。
- `:398-约500` 的 `AnimatedSlide`+`AnimatedOpacity`、`IgnorePointer`、`ExcludeSemantics` 和 180 ms 菜单组合属于旧动效，应改为 Novella 风格的纯滑动 250 ms；原菜单按钮、章节列表、设置入口和点击区域逻辑要保留。若新纯滑动仍需要隐藏态触摸/语义处理，按参考实现验证，不沿用旧组合的默认行为。
- `:372-394` 的 `itemBuilder` 使用 `index + 1` 显示当前页码是独立的正确性修复，应保留；不要在撤回动效时恢复原来对所有页使用 `currentPageIndex + 1` 的错误。
- `:112-119` 的 `ObjectKey(state.pages)` 和 `:132` 的 `super.key` 是重新分页后重建阅读视图的修复，应保留。撤回自定义 controller 后使用普通 `PageController` 仍可保留该 key 机制。
- 仅由格式化造成的缩进变化不应作为功能回滚依据，建议在最终替换中收敛为最小语义 diff。

## 应保留的非动效修复和交付保护

### Reader reflow

保留 `lib/pages/novel/reader_cubit.dart:145-186` 的完整语义改动：正文请求返回后重新读取同章节最新 `ReaderLoaded` 状态，章节或请求已变化时放弃旧结果；分页后 clamp 页码，并通过 `_savePageHistory` 写回当前页历史。`:193-226` 的范围检查和历史保存抽取也属于状态一致性保护。

保留 `lib/pages/novel/reader_page.dart:112-119` 的 `ObjectKey(state.pages)` 重建边界。新动效如果替换 `_ReaderView`，必须继续保证页表变化时旧 controller 不会把旧页码、旧页数或旧动画带入新页表。

将当前 `integration_test/android_motion_test.dart:197-223` 的 gate、延迟翻页、缩为单页、controller 页码和持久化 `progressPage` 断言迁移到独立的 reader reflow 测试。它们不能随着旧动效测试一并删除。`SlowMotionSource` 的 `chapterGate`/`shortChapter` fixture 也应迁移；`ready` 和封面慢加载部分是否保留，取决于新参考实现的详情页测试。

### 构建、安装和 APK 校验

保留 `tools/test_android_motion.ps1` 的安全流程：

- `:17-25` 从 `pubspec.yaml` 计算测试版本，检查已安装版本，拒绝降级或卸载；
- `:27-39` 的 build 失败处理、aapt 包名/versionName/versionCode 检查、显式 `adb install -r` 和失败时不卸载；
- `:42-67` 的手动启动、VM service 发现、`--use-existing-app --keep-app-running` 和端口清理。

如果旧的 `integration_test/android_motion_test.dart` 被替换或拆分，脚本的 `:28`、`:64` 目标路径和 `test_driver/android_motion.dart` 也必须同步改成新测试入口；不能为了撤回旧动效而恢复普通 `flutter drive --use-application-binary`，否则会重新引入自动卸载风险。

保留 `tools/verify_android_apks.py` 的版本、包名、签名、ZIP 完整性、ABI、16 KB 对齐和 APK SHA-256 报告。它当前 `:39` 还硬编码断言 `enableOnBackInvokedCallback`；若参考实现不再使用该 Manifest 开关，只调整这一项与新验收口径，不能删掉其余 release 校验。`tools/build_android.ps1` 的工具链、输出和版本参数属于构建流程，除非新版本号改变，否则保留。`pubspec.yaml:19` 的 `0.0.19-dev.1+20` 也应与最终 APK/校验报告保持一致。

## 应替换或标记过期的测试和文档

- `test/app_motion_test.dart:15-249` 中 Hero、旧平台通道返回和 `ImageReveal` 断言应整体替换为参考实现测试；现有 220 ms `ReaderPageController` 翻页/重入断言可迁移为 Novella 读者页验收。现有 `flutter/backgesture` 注入不能继续作为真实 Android 手势证据。
- `integration_test/android_motion_test.dart:43-196,224-246` 的旧详情 Hero、预测返回截图、旧菜单动画和平台通道取消/提交断言应整体替换；新集成测试需验证 Novella 风格纯滑动 250 ms 菜单和 220 ms 阅读翻页。`:197-223` 的 reflow 部分按上文迁移保留。
- `test_driver/android_motion.dart:1-11` 只有截图写入 harness；新测试仍需要截图时可保留并改成中性名称，否则随旧测试入口一起替换。截图文件 `cover-flight`、`predictive-preview`、`reader-controls` 等不能作为新参考动效的验收证据。
- `docs/ANDROID_MOTION_HANDOFF_0.0.19.md`、`docs/LUNA_MOTION_REVIEW_0.0.19.md`、`docs/LUNA_MOTION_QA_0.0.19.md` 和 `docs/releases/0.0.19-dev.1.md` 都描述当前旧方案。它们应改为“历史审查/已撤回”或重写为新参考实现，不能在新包中继续宣称旧的 300 ms/Fade Forwards/Hero/ImageReveal 行为；新的 220 ms 阅读翻页和 250 ms 纯滑动菜单只有在新实现与测试完成后才能写成已验收。
- `CHANGELOG.md` 和 `README.md` 的 0.0.19 动画宣传文字也应改写为最终实际行为。版本号、书源隔离、账号协议和 reader reflow 的事实可以保留。

## 耦合风险

1. 只删除 `app_motion.dart` 而不处理 `material_you.dart`、`reader_page.dart` 和 `reader_page_controller.dart` 的 import，会直接造成编译失败；先完成引用清单，再移除旧文件。
2. 只撤回 `NovelCoverCard` 的 Hero 而保留 `main.dart` 的 Map 参数或 `NovelInfoPage` 的 `coverPreview`，会留下无效参数和加载态分支。反向地，所有其他详情入口仍传递字符串参数（`articlelist_page.dart:88`、`history_page.dart:106`、`recommend_page.dart:94`、`bookshelf_page.dart:397`），不能改成只接受 Map。
3. 只把 `ReaderPageController` 换回 `PageController`而撤掉 `ObjectKey`，会重新引入 reflow 后 controller 与 Cubit 页码脱节；这两个改动必须分别判断。
4. 回滚 Manifest 开关但不更新 `verify_android_apks.py:39`，会让正确的新 APK 在校验阶段被旧动效规则拒绝；保留开关但替换返回实现，则会继续把旧行为误报为已验收。
5. 停用或替换旧集成测试文件而不更新 `tools/test_android_motion.ps1` 的 build/drive target，会在设备测试前才失败；安全安装和测试入口需要一次性重绑。旧文件是否由后续维护者逐个处理，不属于本轮只读范围。
6. 旧文档和截图位于未纳入普通 Git diff 的 `build/`/`artifacts/` 交付路径中。新包只能引用新参考实现重新生成的证据；历史 `device-*`、Hero 和预测返回截图不能替代新验收。
7. `NovelCoverCard` 同时被发现、分类、搜索等入口复用。替换封面入口时要验证这些入口仍以原有书源 ID 导航，不能为了动效移除书源隔离或详情页面业务逻辑。

## 替换完成后的最小检查清单

1. `rg` 不再发现旧自定义返回 builder、`BookCoverHero`、`ImageReveal` 和 `flutter/backgesture` 的悬空引用；`ReaderPageController` 或 `AppMotion` 若被保留，必须只承载新参考确认的 220 ms 翻页/250 ms 菜单常量，文档与测试要能区分新旧语义。
2. reader reflow 独立测试仍覆盖“请求等待期间翻页”“新页表缩短后的 clamp”“controller 当前页”和 `progressPage` 持久化。
3. 新集成测试入口已写入 `tools/test_android_motion.ps1`，且安装保护仍是 `adb install -r` + attach-only + `--keep-app-running`。
4. APK 校验仍覆盖包名、版本、签名、ABI、ZIP、16 KB 对齐和 SHA；当前自定义返回组合回滚后，`enableOnBackInvokedCallback` 断言应移除或仅在新参考实现明确需要时保留。
5. 更新 0.0.19 文档和发布说明，明确哪些证据来自新参考实现，旧动效截图不再作为交付证明。

## 最终源码复核（2026-09-12）

本轮只读复核未发现新的交付阻断。结合 root 提供的 58 项单测和设备集成测试通过信息，当前实现与本范围的最新要求一致：

- `lib/widgets/reader_controls_transition.dart:22-39` 使用单一 250 ms `AnimationController`，显示调用 `forward()`、隐藏调用 `reverse()`，因此在反向过程中再次显示会从当前值继续；没有 opacity 动画。`:64-67` 在 `visible=false` 时立即 `IgnorePointer` 和 `ExcludeSemantics`，隐藏过程不会继续接收菜单点击或暴露语义。`:32-39` 在系统移除动画时直接设置端点值；`:54-59` 释放 `CurvedAnimation` 和 controller，未见释放遗漏。
- `lib/widgets/cached_image.dart:93-109` 的 `frameBuilder` 在首帧或同步加载时直接返回 `child`，未引入 `AnimatedOpacity`/`AnimatedSwitcher`；未解码时使用 `StackFit.passthrough` 的占位覆盖，保持外部约束下的布局尺寸。ReaderPage 的插图仍使用无淡入的普通 `Image` 路径。生产代码中已无 `BookCoverHero`、`ImageReveal`、旧 Android 页面转场 builder 或 `flutter/backgesture` 引用。
- `main.dart`、`novel_info_page.dart`、`novel_cover_card.dart`、`material_you.dart` 和 `AndroidManifest.xml` 相对 `HEAD` 已无旧封面参数、Hero 接线、自定义全局转场或 `enableOnBackInvokedCallback` 语义差异；详情入口回到原始字符串 ID 导航，封面回到普通 `CachedImage`。`tools/verify_android_apks.py:39` 也明确拒绝旧 Manifest opt-in，避免旧返回实现混入 release。
- `reader_page.dart:112-119` 的 `ObjectKey(state.pages)`、`reader_cubit.dart:145-186` 的请求完成后读取最新页码/章节校验、缩页 clamp 和历史写回均保留；集成测试中的延迟翻页、缩页到单页、controller 页码和 `progressPage` 断言仍在 `:182-207`。

剩余的是证据口径而非实现阻断：当前图片测试通过“无 `AnimatedOpacity`”和前后尺寸相同来覆盖无淡入/布局保持，未做像素级首帧截图；控制栏测试覆盖中途反向、隐藏点击屏蔽、减少动画和 `AnimatedOpacity` 缺失，但释放主要由实现中的 `dispose` 保证。两项不阻断本轮交付。
