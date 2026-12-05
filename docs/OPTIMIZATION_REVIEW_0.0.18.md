# LiteTale 优化评审（0.0.18）

评审对象：`D:\Projects\LiteTale` @ `5ecf52c`（分支 `feat/litetale-multi-source`，工作区干净）
对照仓库：`https://github.com/metaMMY07/LiteTale` @ `main`（同为 `5ecf52c`）

> 说明：本地工作区与 GitHub `main` 在同一 commit，逐文件比对后**内容完全一致**，仅行尾（CRLF/LF）不同。本文结论对两者都成立。

---

## 0. 结论速览

| 你的诉求 | 现状 | 差距 |
|---|---|---|
| UI 动画"像原生安卓那样灵动" | `lib/` 下**几乎没有显式动画代码**；页面转场用的是 Android 10 时代的 Zoom 转场；翻页动画被主动注释掉 | 不是"调优"，而是**动画层基本缺失**，属于从 0 到 1 的建设 |
| 书源"自由切换" | 支持，但**只有 2 个编译期写死的书源** | 切换可用；扩展需要改代码 |
| 书源"自由导入" | **完全不存在**，全库 0 处导入/导出/剪贴板/文件选择代码 | 需要新增规则引擎 + 导入通道，是**新功能**而非优化 |

两个诉求的实现路径差别很大：动画是**低成本、高感知**（几十行改动就能质变）；书源导入是**高成本、需要架构改动**（且涉及法律风险，见第 5 节）。

---

## 1. 项目现状

- **技术栈**：Flutter 3.29.3 / Dart 3.7.2 + Rust（flutter_rust_bridge 2.11.1），`lib/` 94 个 dart 文件、`rust/` 36 个 rs 文件。
- **血统**：基于 [niuhuan/wild](https://github.com/niuhuan/wild) 改造，GNU GPL v3。
- **书源**：
  - 文库8 —— 逻辑在 Rust 侧（`rust/src/wenku8/`），Dart 通过 FRB 调用。
  - 轻书架 —— 纯 Dart（`lib/sources/light_novel_shelf_source.dart`），走 SignalR + 原生登录表单，含 WOFF2→TTF 字体解码。
- **UI**：Material 3 + `dynamic_color` 壁纸取色（`lib/theme/material_you.dart`），仅 Android 走 Material You（`usesMaterialYou` 按 `TargetPlatform.android` 判定）。

---

## 2. 动画诊断：为什么不够"灵动"

### 2.1 全量取证

对 `lib/` 搜索 Flutter 全部动画 API（`AnimationController` / `Tween` / `Animated*` / `Hero` / `CurvedAnimation` / `PageRouteBuilder` / `TweenAnimationBuilder` …）：

**真实动画调用只有 2 处**：

- `lib/pages/novel/reader_page.dart:701` —— 章节目录 `_scrollController.animateTo(...)`
- `lib/pages/novel/html_reader_page.dart:1265` —— 同类滚动

其余命中全部是 `AlwaysStoppedAnimation`（静态占位）和模型字段 `isAnimated`（文库8 的"动态封面"标志，与动画无关）。

**并且有被主动注释掉的动画**：

```dart
// lib/pages/novel/reader_page.dart:182-186（上一页）
// _pageController.previousPage(
//   duration: const Duration(milliseconds: 300),
//   curve: Curves.easeInOut,
// );
_pageController.jumpToPage(widget.state.currentPageIndex - 1);

// lib/pages/novel/reader_page.dart:213-217（下一页，同样被注释）
```

即：**阅读器点击翻页是瞬跳**（`jumpToPage`），不是动画。这对一个阅读 App 来说是最刺眼的一处"不流畅"。（全库共 4 处 `jumpToPage`，见 186 / 217 / 277 / 289 行。）

### 2.2 逐项问题清单

| # | 问题 | 证据位置 | 说明 |
|---|---|---|---|
| 1 | 点击翻页瞬跳 | `reader_page.dart:186,217,277,289` | 原 `previousPage/nextPage` 动画被注释，退化为 `jumpToPage` |
| 2 | 页面转场是 Android 10 时代的 Zoom | `material_you.dart:22-99` 未设 `pageTransitionsTheme` | Flutter 3.29.3 的 `_defaultBuilders` 里 Android = `ZoomPageTransitionsBuilder()`（已从本地 SDK 源码实测确认） |
| 3 | 无共享元素转场 | `novel_cover_card.dart:21`、`novel_card.dart:94` | 封面直接 `Navigator.pushNamed` 跳详情页，封面不会"长大"到详情页封面 |
| 4 | 封面图硬切、无淡入 | `cached_image.dart:86-92` | `loadingBuilder` 返回灰底 + `CircularProgressIndicator`，加载完成后**直接替换**，没有 fade-in，观感是"闪一下" |
| 5 | 列表无入场/错落动画 | 全库 | 无 `AnimatedList`、无 `flutter_animate` |
| 6 | 主题/配色切换无过渡 | `main.dart:41-53,137-152` | 直接换 `ThemeData`，无 `AnimatedTheme` |
| 7 | 无滚动物理调优 | `index_page.dart:136` 等 | 仅用 `NeverScrollableScrollPhysics` 锁父滚动，未定制手感 |
| 8 | **预测性返回未启用** | `android/app/src/main/AndroidManifest.xml` `<application>` | **缺 `android:enableOnBackInvokedCallback="true"`** |
| 9 | 阅读器 `PageView` 未配置 | `reader_page.dart:355-378` | 无 `physics`、无 `pageSnapping` 调优；手势可滑但点击瞬跳，两种交互手感不一致 |

### 2.3 Flutter 3.29.3 实际可用的转场（本地 SDK 实测）

从 `D:\CodexToolchains\flutter-3.29.3\flutter\packages\flutter\lib\src\material\` 读取确认为**当前 SDK 自带**：

`page_transitions_theme.dart` 中声明：
- `FadeUpwardsPageTransitionsBuilder`（Android 8 风格）
- `OpenUpwardsPageTransitionsBuilder`（Android 9 风格）
- **`FadeForwardsPageTransitionsBuilder`（Android 14 风格）** ← **3.29.3 已经有了**
- `ZoomPageTransitionsBuilder`（Android 10 风格，**当前默认**）
- `CupertinoPageTransitionsBuilder`（iOS 水平滑动）

`predictive_back_page_transitions_builder.dart` 中声明：
- **`PredictiveBackPageTransitionsBuilder`** ← 也在 3.29.3 中，**无需升级 Flutter**

`FadeForwardsPageTransitionsBuilder` 的实现细节（源码确认）：旧页向左位移 `-0.25`（`Curves.easeInOutCubicEmphasized`），新页在 `Interval(0, 0.75)` 内淡入，旧页在 `Interval(0, 0.25)` 内淡出。这就是 Android 14 的原生转场观感。

⚠️ 注意：其 `transitionDuration` 默认是 **800ms**，比原生体感偏慢，建议显式压到 ~450ms。

官方文档（`docs.flutter.dev/release/breaking-changes/default-android-page-transition`）确认后续 Flutter 版本已把 Android 默认从 `ZoomPageTransitionsBuilder` 改成 `PredictiveBackPageTransitionsBuilder`（非预测返回时回退到 `FadeForwards`），时长 300ms→450ms。**LiteTale 目前停在 3.29.3，等于没吃到这个变化。**

### 2.4 一个必须配套的动作

`docs.flutter.dev/platform-integration/android/predictive-back` 明确要求：预测性返回需要在 `<application>` 上加

```xml
android:enableOnBackInvokedCallback="true"
```

否则系统不会把返回手势作为预测性返回事件交给 Flutter，配了 `PredictiveBackPageTransitionsBuilder` 也看不到效果。

---

## 3. 书源诊断

### 3.1 现有架构

`lib/sources/book_source.dart`（全文仅 45 行）定义了抽象：

```dart
enum SourceId { wenku8('文库8'), lightNovelShelf('轻书架'); }   // ← 编译期枚举

abstract class BookSource {
  SourceId get id;
  Future<List<HomeBlock>> discover();
  Future<PageStatsNovelCover> search(String keyword, String type, int page);
  Future<SourceBookDetail> detail(String bookId);
  Future<SourceChapter> chapter(String bookId, String chapterId);
}
```

路由靠**字符串前缀猜**：

```dart
SourceId sourceOf(String id) =>
    id.startsWith('lns:') ? SourceId.lightNovelShelf : SourceId.wenku8;  // ← 兜底即文库8
```

注册表是硬编码字面量（`source_api.dart:48-51`）：

```dart
final Map<SourceId, BookSource> bookSources = {
  SourceId.wenku8: Wenku8Source(),
  SourceId.lightNovelShelf: shelfSource,
};
```

切换 = 存一个属性 `litetale.active_source`（`source_api.dart:60-76`）。

### 3.2 阻塞"自由导入"的三个结构性问题

1. **`SourceId` 是 enum**：新增源必须改代码、重新编译。运行时不可能加入新源。
2. **`sourceOf()` 是前缀兜底**：`lns:` 之外一律当文库8。一旦有第 3 个源，没有前缀的 ID 会全部误判为文库8，数据串源。这是**必须先修的地基**——建议书籍 ID 改为 `<sourceId>:<remoteId>` 的显式携带，而不是从前缀反推。
3. **不存在任何源描述载体**：没有 JSON/schema、没有选择器、没有导入通道。

全库搜索 `import_json|exportJson|订阅|FilePicker|Clipboard|share_plus` → **0 处业务命中**（只有 `StreamSubscription` 这类无关命中）。也就是说**导入/导出功能完全为零**。

### 3.3 要支持"自由导入"，需要补齐的层次

| 层 | 内容 |
|---|---|
| 源描述格式 | 定义 schema（元数据 + 搜索/详情/目录/正文四段规则），或用社区既有格式 |
| 规则求值 | CSS/XPath 选择器 + 表达式求值；复杂站点需要 JS 表达式 |
| JS 运行时 | 若走 JS 规则，需内嵌引擎（venera 用 `flutter_qjs`，另有 `flutter_js` 等选项）——会显著增大包体与复杂度 |
| 校验与容错 | 导入时校验、试跑（搜索一个关键词验证链路）、失败标记 |
| 导入通道 | 本地文件、URL 订阅、剪贴板、二维码 |
| 存储隔离 | 每源独立的书架/历史/搜索记录/登录态——与 `AGENTS.md` 里"一次只用一个书源、不得混合"的既有约定一致，这一点现有代码已经做到了 |

---

## 4. 建议（按性价比排序）

### P0 — 低风险、改动小、感知最强

1. **启用预测性返回**（两处改动，约 10 行）
   - `AndroidManifest.xml` 的 `<application>` 加 `android:enableOnBackInvokedCallback="true"`
   - `material_you.dart` 里给 `ThemeData` 加：
     ```dart
     pageTransitionsTheme: const PageTransitionsTheme(builders: {
       TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
     }),
     ```
   - 效果：返回手势页面跟随手指、可中途取消——**这正是"原生安卓"最标志性的手感**。

2. **恢复阅读器翻页动画**（把注释的代码改回来）
   - `reader_page.dart` 的 4 处 `jumpToPage` 恢复为 `animateToPage` / `nextPage` / `previousPage`（约 250ms、`Curves.easeOutCubic`）。
   - 顺带统一手势与点击的手感，并给 `PageView` 显式配置 `physics`。
   - 这是阅读类 App 用户**每天要触发几百次**的交互，收益最大。

3. **封面图淡入**
   - 在 `cached_image.dart` 的 `loadingBuilder` 外包 `AnimatedOpacity` / `AnimatedSwitcher`，或让 `Image` 用 `frameBuilder` 做 fade-in。
   - 顺带把灰底 `Container` 换成一个骨架/渐变占位，避免"闪白/闪灰"。

4. **非 Android 平台的转场**：Windows/iOS 上顺手指定 `CupertinoPageTransitionsBuilder`（水平滑动），比 `Zoom` 更跟手。

### P1 — 中等成本、显著提升"灵动感"

5. **Hero 共享元素转场**：列表封面 → 详情页封面。`novel_cover_card.dart` 和详情页包一层 `Hero(tag: ...)`，配合 `flightShuttleBuilder` 处理圆角变化。这是"高级感"的核心来源。
6. **引入 `animations`（flutter.dev 官方，3.0.0）**：
   - `OpenContainer`（Container transform）用于卡片→详情
   - `SharedAxis` / `FadeThrough` 用于 Tab 切换（`index_page.dart` 的 `TabBarView`）
7. **列表错落入场**：`flutter_animate`（4.5.2）的 `.animate().fadeIn().slideY()` + 索引延迟，用在推荐页/分类页网格。
8. **主题切换动画**：`AnimatedTheme` 包裹 `MaterialApp`，配色切换时颜色平滑过渡，而不是硬切。
9. **统一动效规范**：把时长/曲线集中成常量（如 `kMotionFast=150ms`、`kMotionMedium=250ms`、`kMotionEmphasized=450ms`，曲线统一 `Curves.easeOutCubic` / `easeInOutCubicEmphasized`），避免各处随手写 300ms。

### P2 — 架构级（书源导入）

10. **先修地基**：`sourceOf()` 从"前缀兜底"改成显式 ID 携带，杜绝第三个源的串源风险。
11. **`SourceId` 从 enum 改为 `String` + 源描述对象**，注册表改为运行时可增删的 map，并把"当前书源"存成 ID 字符串。
12. **定义源描述 schema**，先支持"声明式选择器"这一子集（覆盖大部分静态站点，不需要 JS），把 JS 规则作为后续可选能力——避免一上来就背 JS 引擎的复杂度。
13. **导入通道**：文件 / 剪贴板 / URL 至少先做两个。
14. **每源隔离**已有基础，继续保持。

### 其他顺手项

- `lib/pages/novel/reader_page.dart` 与 `html_reader_page.dart` 分别 ~53KB / ~57KB，单文件过大，拆分会明显降低后续改动成本。
- README 里 `docs/` 截图说明文字在 UTF-8 环境下显示正常，但仓库 README 内嵌的中文在部分终端（GBK 代码页）会乱码，建议在文档里注明或用英文兜底。

---

## 5. 可参考的项目调研

> ⚠️ **重要背景**：你让我查"哪些项目能满足要求"，但在调研中发现——**书源生态的核心项目 `gedoor/legado`（阅读3.0）已被下架**。

### 5.1 书源规则引擎类

| 项目 | 状态（实测） | 与 LiteTale 的相关性 |
|---|---|---|
| **`gedoor/legado`（阅读3.0）** | ⚠️ **已被下架**：`main`/`master` 的 README 已替换为侵权公告，源码文件返回 404 | 曾是书源 JSON 事实标准，现已不可用 |
| `hectorqin/reader`（阅读服务端） | ⚠️ README 内容已变为 `deleted` | 不可用 |
| `mgz0227/legado-Harmony` | ⚠️ 已闭源，README 明言"鸿蒙版包括后续 Flutter 重构安卓、iOS 版将不再开源" | 值得注意：**他们已经走了 Flutter 重构这条路，但选择了闭源** |
| `Luoyacheng/legado-E`、`Ecalose/legado`、`michlxf/legado` 等 fork | ✅ README 仍在（5532 字节），代码保留 | 现存可参考的规则引擎实现，但同样继承法律风险 |
| **Legado Tauri**（`docs.legadoteam.org`） | ✅ 文档站可访问 | 桌面版，**书源用纯 JavaScript 编写**，有公开发布的书源开发文档；架构思路（宿主 API + 规则脚本）值得借鉴 |
| **`venera-app/venera`** | ⚠️ 作者声明**已停止维护**，但代码/文档完整 | ⭐ **架构最贴近你的需求**：Flutter 应用 + **JS 编写的源**，用 `flutter_qjs`（fork 自 `ekibun/flutter_qjs`）作为引擎，且有 23KB 的 `doc/comic_source.md` 源格式文档。**这是"Flutter 应用如何做可导入源"的最佳现成范例** |
| `windyhusky/PixivSource` | ✅ 活跃 | 从**书源作者**视角看源该怎么写、怎么分发、怎么文档化 |

**结论**：想抄"可导入书源"的架构，看 **venera 的源码 + comic_source.md**（Flutter 同构，可直接对照）；想看"规则描述格式怎么设计"，看 **Legado Tauri 的 JS 书源文档**。但**不要把 legado 的书源 JSON 格式和公开书源集合直接内置进 LiteTale**——见 5.4。

### 5.2 Flutter 阅读器类

| 项目 | 说明 |
|---|---|
| `niuhuan/wild` | LiteTale 的上游，只支持文库8 |
| **`jqk6/anx-reader`（安读）** | Flutter 电子书阅读器，WebDAV 同步、阅读统计。⭐ 它的 TODO 里 **"翻页动画"仍未完成** —— 说明这是 Flutter 阅读器的**普遍短板**，你做成就是差异化优势 |
| `celia-sh/Novella` | 轻书架第三方客户端，原 Flutter 实现已归档，正迁移到 React Native + Expo |

### 5.3 动画方案

| 方案 | 说明 |
|---|---|
| **Flutter 内置** | `PredictiveBackPageTransitionsBuilder`、`FadeForwardsPageTransitionsBuilder`（3.29.3 已自带，**零依赖**） |
| `animations` 3.0.0 | flutter.dev 官方，Material Motion 规范实现：Container transform / Shared axis / Fade through |
| `flutter_animate` 4.5.2 | 声明式效果（fade/slide/scale/shimmer/blur），列表错落入场很省事 |
| `flutter_realistic_flipbook` | 仿真翻页（纸质书那种翻卷效果），如果想让阅读器更"高级"可以评估 |
| `flutter_qjs` / `flutter_js` | 若将来要做 JS 规则引擎才会用到 |

### 5.4 ⚠️ 法律与许可提醒（必须正视）

这一条比技术选型更重要，请务必评估：

- **上游 `gedoor/legado` 被下架的原因是侵权** —— README 公告明确提到阅文集团的知识产权保护行动，并声明"删除项目内容"，劝阻一切侵权行为。
- `hectorqin/reader` 同样已清空。
- `legado-Harmony` 因"盗版猖獗"而**主动闭源**，包括其 Flutter 重构版本。
- LiteTale 是 **GPL v3 公开仓库 + GitHub Release 分发**，品牌、README、THIRD_PARTY_NOTICES 都已成型 —— 属于**公开可追溯**的状态，法律暴露面比个人自用大得多。
- 现有两个书源（文库8、轻书架）是**自己实现的站点适配**，与"内置第三方站点规则集合"性质不同。

**建议的合规路线**：

1. 把能力做成**引擎 + 空白规则**：只提供导入机制、解析能力与编辑器，**不内置、不随安装包分发任何第三方站点的书源规则**。
2. 导入行为完全由用户发起（本地文件/URL），并在 UI 上明示"书源由用户自行提供，使用风险自负"。
3. **不要**做"书源订阅市场/一键导入聚合仓库"这类功能——这正是 legado 生态出事的地方。
4. 保留并延续现有的 `THIRD_PARTY_NOTICES.md` 习惯；若参考 venera/Legado Tauri 代码，注意其许可证（GPL 系需兼容，AGPL 需特别小心——Novella 就是 AGPL-3.0）。

> 以上是技术与风险事实梳理，不构成法律意见；正式发布前建议做一次合规确认。

---

## 6. 建议的落地顺序

```
第 1 步（1~2 天，低风险，立刻见效）
  ├─ AndroidManifest 加 enableOnBackInvokedCallback
  ├─ ThemeData 加 pageTransitionsTheme（PredictiveBack / FadeForwards，450ms）
  ├─ 恢复 reader_page 的 4 处翻页动画
  └─ cached_image 封面淡入
        ↓
第 2 步（3~5 天，观感质变）
  ├─ Hero 封面共享元素
  ├─ animations：Tab 切换 SharedAxis、卡片 OpenContainer
  ├─ flutter_animate：列表错落入场
  └─ AnimatedTheme 主题过渡
        ↓
第 3 步（架构，需单独立项）
  ├─ 修 sourceOf() 前缀兜底 → 显式 sourceId
  ├─ SourceId enum → String + 运行时源注册表
  ├─ 源描述 schema（先做纯选择器子集，不引入 JS 引擎）
  └─ 导入通道：文件 + 剪贴板
```

第 1 步做完再录一版对比视频，就能明显看出"灵动"的差别。

---

## 附录：本次评审的取证方式

- **代码取证**：对 `D:\Projects\LiteTale` 全库 grep 动画 API、导航调用、导入能力关键字；逐文件读取关键字。
- **SDK 取证**：直接读取本机 `D:\CodexToolchains\flutter-3.29.3\flutter\packages\flutter\lib\src\material\` 源码，确认 3.29.3 实际可用的 `PageTransitionsBuilder` 清单与默认值（未依赖记忆或猜测）。
- **官方文档**：`docs.flutter.dev/release/breaking-changes/default-android-page-transition`、`docs.flutter.dev/platform-integration/android/predictive-back`。
- **项目状态**：直接请求各仓库 `raw.githubusercontent.com` 的 README 与源码文件，实测 HTTP 状态确认存续状况。
- **一致性校验**：比对本地工作区与 GitHub `main` 的同一 commit，逐文件确认内容一致（仅行尾不同）。
