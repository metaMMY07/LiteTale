# LightNovelReader 设置与阅读统计参考审查

## 范围与结论

此报告是源码参考审查，不是 UI 验收。截图所示可折叠的“更新 / 显示 / 数据 / 关于”主页与上游 tag 1.1.0 的 SettingsScreen 一致；主代理另已确认截图分组外边距为 8 dp、内容间距为 6 dp，主题页缩略预览卡片为约 110 × 170 dp（宽 × 高）。源码定位到旧版 tag 1.1.0，而不是当前 dev/1.3。无法仅凭截图确认 APK 构建号或截图是不是 1.1.0 构建；结论是“布局及入口与 1.1.0 源码吻合”。

参考仓库 D:/Projects/LiteTale/build/references/LightNovelReader：
- tag 1.1.0：a972c991d5b64db95830d8de77986da8cf456044
- dev/1.3 HEAD：9589e714d04778ba48450f013adbed00278e3692
- 上游：https://github.com/dmzz-yyhyy/LightNovelReader

主应用 D:/Projects/LiteTale 的设置页和统计/数据层仍在主代理并行整合。本报告对主应用的状态仅记录本次读到的符号和主代理告知的进行中状态；不把未完成整合写成已完成，也不代表视觉验收。

## 旧版页面结构与完整功能

tag 1.1.0 的 ui/home/settings/SettingsScreen.kt 在 SettingsScreen 中依次创建四张可折叠 SettingsCategory 卡片，初始 expanded=true，点击箭头切换，内容由 AnimatedVisibility 展开/收起。分组为：

| 分组 | 入口与行为 | LiteTale 对照 / 搬迁建议 |
|---|---|---|
| 更新 | 自动检查开关；更新渠道；分发平台；立即检查并显示 updatePhase | LiteTale 已有自己的 UpdateCubit / UpdateChecker。可复用分组呈现、开关和状态反馈；不要复制 GitHub / AppCenter 的渠道列表、解析器或更新请求。渠道必须由 LiteTale 实际发布通道支持。 |
| 显示 | 主题页入口；应用语言；汉字变体菜单 | 主题与纸张行为可映射 LiteTale 的 ThemeCubit、ReaderBackgroundCubit；字体已有独立字体页。Android 系统应用语言入口不适用于当前 Flutter 跨平台设置，汉字变体也需单独确认 LiteTale 的转换引擎。 |
| 数据 | 快照导出；数据导入；切换数据源；查看应用日志；日志级别 | 快照/导入需要 LiteTale 自有格式、数据模型、迁移与冲突语义。数据源选择已有 SourceSettings，可接自己的来源切换。上游 logcat 和日志等级依赖 Android / 上游日志设施，不是通用偏好。 |
| 关于 | 应用版本与构建信息对话框；QQ群；GitHub；统计开关在 1.1.0 源码中被整段注释；DEBUG 模式另有调试入口 | LiteTale 的 About/开源许可和品牌渠道应按本项目自身维护。不要迁入上游 QQ 群、捐赠地址、统计遥测或上游调试入口。 |

主代理确认的分组间距来自 SettingsCategory 的 Card 外边距 vertical/horizontal 8 dp；标题行有图标和箭头、16 dp 圆角，卡片内部内容纵向 6 dp 间距。1.3 将旧的四组卡片改为固定纵向的 Extensions、Reading、Display、Updates、Data、App、About，DEBUG 构建再显示调试组；该结构与截图版本不同。

### 主题与纸张

1.1.0 的 ThemeScreen 分为深色模式、应用主题和阅读器纸张设置。应用主题区用三张小型页面预览卡表示跟随系统、浅色、深色；每张约 110 dp 宽 × 170 dp 高。跟随系统是模式选择，是否能动态取色取决于 Android 版本；显式亮/暗色还可选调色板。1.1.0 的暗色主题列表包括默认与 Obsidian，亮色列表为默认。预览是演示卡，不应连带复制上游色板名称或 Android Material You 实现细节。

纸张区有启用背景图开关；启用后可选内置纸纹或自定义图。浅色和深色图片分别保存，选择自定义图后展示预览，可分别替换；选择内置图会清空自定义图片 URI 并重新启用背景。关闭图片后阅读器使用纯色底色；开启时另有固定 / 循环显示模式。相邻阅读排版项还包括文字颜色、背景颜色、阅读字体（支持导入字体）、字重、字号和行距。这些选项属于阅读器样式，不等同于应用界面主题。

LiteTale 现有 ThemeCubit 持久化跟随系统 / 浅色 / 深色和明暗两套阅读文字色、底色；ReaderBackgroundCubit 持久化纸张启用、内置/自定义、明暗图片和透明度，FontSettingsPage 独立管理全局/小说字体。主代理告知已实现主题纸张与阅读设置偏好；这些代码仍在整合中，本报告没有作运行或视觉确认。迁移时保留 LiteTale 已有偏好存储键、图片路径安全规则和字体流程，避免复制上游 file:// URI/Android 文件选择器实现。上游固定循环背景的显示方式只有阅读器渲染端才有意义，不应只照搬设置控件。

### 语言与汉字变体

1.1.0 的 DisplaySettingsList 有两个不同概念：
- 应用语言：Android 13 及以上启动系统的 ACTION_APP_LOCALE_SETTINGS；较低版本显示“跟随系统/不可用”说明并不执行跳转。
- 汉字变体：应用内菜单写入 appLocaleKey。MenuOptions.AppLocaleOptions 枚举 none、zh-CN、zh-HK、zh-TW、ja-JP、ko-kr、ko-kp；SettingsViewModel 以 none 退回系统 locale，否则用所选 locale 覆盖应用资源语言。因此这个旧设置不是纯粹对小说正文做简繁替换。

dev/1.3 又在阅读设置中增加独立的 enableSimplifiedTraditionalTransform，并有 SimplifiedTraditionalProcessor 接入阅读文本处理；同时格式化页仍保留 AppLocaleOptions。这说明应拆分“UI/资源语言”和“正文简繁转换”两个偏好，不能把旧版 appLocaleKey 直接当作正文转换开关。

本次 LiteTale 对照未确认已有完整的 locale/简繁转换后台。应视为待核对能力：若仅有菜单而没有转换处理器，需标为未迁入，不要宣称生效。Flutter 平台语言行为、WebView/HTML 阅读器路径、繁简词汇级转换品质也需独立验证。

### 快照导出与导入语义

1.1.0 的 ExportUserDataDialog 有三个实际可选项：书架、阅读数据、设置，另有“保存到文件”和“导出并分享”两条动作。Bookmark checkbox 虽有字段/字符串，但 UI 代码被注释。ExportDataWork 将 JSON 包进 ZIP，压缩包内入口名为 data.json；数据根类型为 light novel reader data file，并按 webDataSourceId 分组。书架项包含书架和书架-书籍元数据；阅读数据包含单书阅读状态、阅读书单偏好、每日统计；设置包含 Reader、Settings.App、Settings.Display 三组 user data。

1.1.0 的 ImportDataWork 从所选 ZIP 的首个 entry 读取 JSON，检查格式类型和 webDataSourceId。默认数据源不匹配即失败；只有来源切换路径显式传 ignoreDataIdCheck=true 才忽略并取文件中第一组数据。SettingsScreen 的普通导入流程没有“合并/覆盖”确认，因此不能把旧版导入描述成会清空目标库的覆盖导入。普通导入大致是合并写入：
- 已存在同 ID 书架时，书架的 allBookIds、pinnedBookIds、updatedBookIds 与原数据做 union 后 distinct；不存在时按导入实体建立。
- 阅读状态以较晚 lastReadTime、较大 totalReadTime/readingProgress，已完成章节 ID 合并去重；最后阅读章节相关字段取导入值。
- 同路径 user data 用导入值 update，存在路径时是覆盖该值。
- 每日统计逐日 insert。数据库冲突如何解决由 DAO/表约束决定，不宜简化成“统计字段必然相加”。

固定 dev/1.3 的交互和格式都已变：选择文件后弹出“合并 / 覆盖”对话框并展示进行中、成功/失败 Toast；LocalDataManager 使用 AppLocalData CBOR，格式版本 currentAppDataVersion=0。这不是 1.1.0 JSON ZIP 的向后兼容升级保证，不能根据扩展名相同推断互通。1.3 的 merge 基于实体主键及各实体 merge() 规则；overwrite 会清理多张本地 Room 表及来源私有数据，再导入文件，属于破坏性覆盖语义；若 LiteTale 做部分数据导出，不能照搬全库清表覆盖。

dev/1.3 导出对话框新增 bookmark 传参，但 ExportDataWork 中可见的导出选择读取为 exportLocalBookCache、exportBookshelf、exportReadingData、exportSetting；应单独核实 bookmark 是否真正序列化，不应仅凭复选框认定已包含书签。LiteTale 的数据模型、来源 ID、账户信息和本地持久化与上游不等价。主代理告知快照/数据底层正在整合；实施时需明示格式版本、包含项、来源/版本兼容策略、相同 ID 冲突规则、导入失败的原子性，以及覆盖前备份/撤销方案。不得复用上游 ZIP/CBOR 格式并宣称兼容，除非实现了对应 schema。

## 阅读统计：本地计时与遥测必须分开

统计概览不是 1.1.0 SettingsScreen 的有效设置项。阅读主页顶栏的统计图标导航到 StatsOverviewScreen，详情页由 StatsDetailedScreen 提供。旧 AboutSettingsList 的“统计”开关整段注释，因此不能把截图中的“阅读统计”描述为 1.1.0 设置页内开启/关闭的功能。1.1.0 已有本地阅读统计模型与统计页，路径名当时为 ReadingStatisticsEntity / DailyReadingStats；1.3 将页面与统计仓库整理为 StatsOverviewScreen、StatsDetailedScreen、StatsRepository。

固定 1.3 阅读计时的核心路径在 ReaderScreen 的 LifecycleResumeEffect：阅读页面处于 resumed/前台时每秒累计本地阅读秒数和按小时热图数据；生命周期暂停/离开时停止计时并 flush。缓冲会在累计约 60 秒时写库，结束时以负值调用累积入口触发剩余秒数落库。ReaderViewModel 的 bookId 变化记录一次阅读事件。StatsRepository 将阅读秒数写到按书、按日 BookRecord 和 ReadingStatistics；热图按本地小时累计分钟并封顶 60；收藏、开始读、完读分别更新书籍状态名单。历史总阅读时长和每本书记录同本地 Room 库关联。统计以“阅读页面活跃时间”为近似，不是严格的用户注意力或屏幕可见时长证明；进程被系统直接杀死时未 flush 的短于批量阈值数据存在丢失可能。

MatomoAnalytics 是完全另一条链路：1.3 的设置/About 中可退出产品遥测，Analytics 实现发送应用启动及应用/设备维度；这不是本地阅读时长统计。旧版字符串中的 Microsoft AppCenter 是发布/服务历史痕迹。LiteTale 应保持本地读时统计与任何远端产品分析明确分离；除非用户产品需求明确批准，不迁移遥测、设备标识、远端事件上报或其隐私授权流程。主代理告知阅读统计数据底层正在整合；本报告没有验证其持久化或计时完整性。

## 依赖与不应直接迁入的上游功能

| 上游功能 / 符号 | 实际边界 | LiteTale 处理 |
|---|---|---|
| GitHub / AppCenter 更新平台与 update channel；UpdateCheckRepository、GithubParser、AppCenterParser | 上游 release / development / CI 分发端点、解析器及构建渠道。AppCenter 在后续实现中标为不支持；不是通用更新 UI。 | 用 LiteTale UpdateChecker 与实际发布源。只有产品确有多个受支持渠道时才展示渠道选择。 |
| 选择数据源；SourceChangeDialog、WebBookDataSource.id | 数据序列化按上游 web 数据源 ID 分组；来源切换会影响导入校验和小说 ID 命名空间。 | 映射已有 SourceSettings / SourceId 和每个来源的登录状态；勿把上游 source id 或迁移绕过开关直接复用。 |
| 查看应用日志 / log level | Android logcat、上游日志配置和 UI。 | 当前 LiteTale 页面无等价通用日志查看能力；除非实现安全、可控的本地诊断导出，不增加占位入口。 |
| 自动代理 | 1.3 DataSettingsList 的 isUseProxy 偏好，需要上游网络栈代理实现。 | LiteTale 有来源/API host 配置不是代理服务本身，不要将“自定义镜像地址”误当自动代理实现。 |
| 插件市场 / ExtensionsSettingsList | 插件管理器和远端插件元数据/运行接口。 | LiteTale 的 book source 列表是内置书源，不等于上游插件体系；不迁入依赖。 |
| MatomoAnalytics / 1.3 统计退出项 | 远端产品遥测，包含应用启动、设备和应用属性；隐私声明与 opt-out。 | 与本地阅读统计隔离，不默认迁移。1.1.0 设置项被注释，不构成必须复刻的行为。 |
| QQ、爱发电、上游仓库 URL | 上游社区、捐赠与品牌入口。 | 仅使用 LiteTale 自己维护的链接。 |

## LiteTale 对照清单（源码检查边界）

本次读取 LiteTale 当前工作树中的以下页面/状态符号：
- lib/pages/home/settings_page.dart：SourceSettings；FontSettingsPage；Material You 条件下的 AppColorSettings / LauncherIconSettings；阅读器类型、翻页动画、阅读/滚动时屏幕常亮、音量键翻页；跟随系统/浅色/深色；文库8镜像地址；网络缓存清理。
- lib/pages/home/more_page.dart：更多页导航包含设置、字体、关于等本地入口；未发现上游 About 的社区渠道应搬迁理由。
- lib/pages/novel/theme_cubit.dart：ReaderThemeMode 与明暗文字/底色持久化。
- lib/cubits/reader_background_cubit.dart、lib/settings/theme_paper_page.dart：纸张开关、内置纹理、明暗自定义图片、透明度和纸张页 UI。
- lib/pages/home/font_settings_page.dart、lib/cubits/font_settings_cubit.dart、lib/services/imported_fonts.dart：已有独立字体管理/导入路径。
- lib/pages/update_cubit.dart、lib/widgets/update_checker.dart：LiteTale 自有更新流。
- lib/settings/reading_statistics.dart、lib/settings/reading_statistics_page.dart：工作树中可见本地统计模型/页面代码；主代理告知统计和数据后端正在整合。此处仅标记文件存在，不代表全链路已完成。
- lib/settings/reader_settings_page.dart：阅读偏好页存在；与主代理所述设置整合并行，具体覆盖项需以最终代码/验证为准。
- 来源层：lib/sources/source_api.dart、book_source.dart、light_novel_shelf_source.dart、lnovel_source.dart；应按 LiteTale 的 SourceId/来源适配。

截至本次审查，LiteTale 快照/导入与统计代码处于主代理正在整合的工作树中；报告不判断 UI 是否完整，不代替格式兼容性审查、运行时测试或视觉验收。主代理负责最终整合和视觉验收。

## 固定源码链接

以下为不可变 commit 链接，便于审阅对应版本的符号。tag 1.1.0：
- [SettingsScreen.kt — SettingsScreen / SettingsCategory](https://github.com/dmzz-yyhyy/LightNovelReader/blob/a972c991d5b64db95830d8de77986da8cf456044/app/src/main/kotlin/indi/dmzz_yyhyy/lightnovelreader/ui/home/settings/SettingsScreen.kt)
- [UpdatesSettingsList.kt — UpdatesSettingsList](https://github.com/dmzz-yyhyy/LightNovelReader/blob/a972c991d5b64db95830d8de77986da8cf456044/app/src/main/kotlin/indi/dmzz_yyhyy/lightnovelreader/ui/home/settings/list/UpdatesSettingsList.kt)
- [DisplaySettingsList.kt — app locale / Hanzi variant](https://github.com/dmzz-yyhyy/LightNovelReader/blob/a972c991d5b64db95830d8de77986da8cf456044/app/src/main/kotlin/indi/dmzz_yyhyy/lightnovelreader/ui/home/settings/list/DisplaySettingsList.kt)
- [ThemeScreen.kt — app theme / paper settings](https://github.com/dmzz-yyhyy/LightNovelReader/blob/a972c991d5b64db95830d8de77986da8cf456044/app/src/main/kotlin/indi/dmzz_yyhyy/lightnovelreader/ui/home/settings/theme/ThemeScreen.kt)
- [DataSettingsList.kt — snapshot / import / source / logs](https://github.com/dmzz-yyhyy/LightNovelReader/blob/a972c991d5b64db95830d8de77986da8cf456044/app/src/main/kotlin/indi/dmzz_yyhyy/lightnovelreader/ui/home/settings/list/DataSettingsList.kt)
- [Dialog.kt — ExportUserDataDialog](https://github.com/dmzz-yyhyy/LightNovelReader/blob/a972c991d5b64db95830d8de77986da8cf456044/app/src/main/kotlin/indi/dmzz_yyhyy/lightnovelreader/ui/components/Dialog.kt)
- [ExportDataWork.kt — v1.1 JSON/ZIP export](https://github.com/dmzz-yyhyy/LightNovelReader/blob/a972c991d5b64db95830d8de77986da8cf456044/app/src/main/kotlin/indi/dmzz_yyhyy/lightnovelreader/data/work/ExportDataWork.kt)
- [ImportDataWork.kt — v1.1 source-ID validation/import](https://github.com/dmzz-yyhyy/LightNovelReader/blob/a972c991d5b64db95830d8de77986da8cf456044/app/src/main/kotlin/indi/dmzz_yyhyy/lightnovelreader/data/work/ImportDataWork.kt)
- [StatsRepository.kt — local statistics persistence](https://github.com/dmzz-yyhyy/LightNovelReader/blob/a972c991d5b64db95830d8de77986da8cf456044/app/src/main/kotlin/indi/dmzz_yyhyy/lightnovelreader/data/statistics/StatsRepository.kt)
- [ReaderScreen.kt — 1.1.0 reader lifecycle/timer code](https://github.com/dmzz-yyhyy/LightNovelReader/blob/a972c991d5b64db95830d8de77986da8cf456044/app/src/main/kotlin/indi/dmzz_yyhyy/lightnovelreader/ui/book/reader/ReaderScreen.kt)
- [AboutSettingsList.kt — 1.1.0 active About rows and commented statistics switch](https://github.com/dmzz-yyhyy/LightNovelReader/blob/a972c991d5b64db95830d8de77986da8cf456044/app/src/main/kotlin/indi/dmzz_yyhyy/lightnovelreader/ui/home/settings/list/AboutSettingsList.kt)

固定 dev/1.3 commit 9589e714d04778ba48450f013adbed00278e3692：
- [SettingsScreen.kt — 1.3 group layout](https://github.com/dmzz-yyhyy/LightNovelReader/blob/9589e714d04778ba48450f013adbed00278e3692/app/src/main/kotlin/indi/dmzz_yyhyy/lightnovelreader/ui/home/settings/SettingsScreen.kt)
- [DataSettingsList.kt — merge/overwrite, proxy, storage](https://github.com/dmzz-yyhyy/LightNovelReader/blob/9589e714d04778ba48450f013adbed00278e3692/app/src/main/kotlin/indi/dmzz_yyhyy/lightnovelreader/ui/home/settings/list/DataSettingsList.kt)
- [LocalDataManager.kt — current local data format and merge/overwrite](https://github.com/dmzz-yyhyy/LightNovelReader/blob/9589e714d04778ba48450f013adbed00278e3692/app/src/main/kotlin/indi/dmzz_yyhyy/lightnovelreader/data/local/LocalDataManager.kt)
- [ImportDataWork.kt — 1.3 import worker](https://github.com/dmzz-yyhyy/LightNovelReader/blob/9589e714d04778ba48450f013adbed00278e3692/app/src/main/kotlin/indi/dmzz_yyhyy/lightnovelreader/data/work/ImportDataWork.kt)
- [MatomoAnalytics.kt — remote product analytics](https://github.com/dmzz-yyhyy/LightNovelReader/blob/9589e714d04778ba48450f013adbed00278e3692/app/src/main/kotlin/indi/dmzz_yyhyy/lightnovelreader/utils/analytics/MatomoAnalytics.kt)
- [StatsOverviewScreen.kt — statistics UI route](https://github.com/dmzz-yyhyy/LightNovelReader/blob/9589e714d04778ba48450f013adbed00278e3692/app/src/main/kotlin/indi/dmzz_yyhyy/lightnovelreader/ui/home/reading/stats/StatsOverviewScreen.kt)
- [ReadingSettingsList.kt — 1.3 separate reader preferences and text transform](https://github.com/dmzz-yyhyy/LightNovelReader/blob/9589e714d04778ba48450f013adbed00278e3692/app/src/main/kotlin/indi/dmzz_yyhyy/lightnovelreader/ui/home/settings/list/ReadingSettingsList.kt)
- [ReaderScreen.kt — 1.3 lifecycle timer](https://github.com/dmzz-yyhyy/LightNovelReader/blob/9589e714d04778ba48450f013adbed00278e3692/app/src/main/kotlin/indi/dmzz_yyhyy/lightnovelreader/ui/book/reader/ReaderScreen.kt)
- [StatsRepository.kt — 1.3 local read-time aggregation](https://github.com/dmzz-yyhyy/LightNovelReader/blob/9589e714d04778ba48450f013adbed00278e3692/app/src/main/kotlin/indi/dmzz_yyhyy/lightnovelreader/data/statistics/StatsRepository.kt)

