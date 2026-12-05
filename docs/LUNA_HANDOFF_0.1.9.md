# LiteTale 0.1.9 交接

唯一工作目录 `D:/Projects/LiteTale`，分支 `feat/expressive-sources`，版本 `0.1.9+44`。接手先检查 `git status`：工作区包含此前版本的大量未提交修改，不要重置、清理或将所有变化归到本次字体功能。

## 用户要求与入口

在“我的”增加自行导入字体的选项，分别控制全局界面字体和小说阅读字体，并实际测试可行。“我的 → 字体设置”直接进入；设置页也有入口。沿用全屏水平覆盖路由，保留原有书源隔离、图标配色、主题扩散、双页曲面翻页及沉浸阅读。

支持单个 TTF／OTF，最大 64 MB；两项独立导入、预览与恢复默认，导入后立即生效，重启后保留。部分轻书架章节使用混淆字体，必须优先保留 `chapterFont` 来解码字形；字体设置页已说明该例外。测试字体是本地 QA 输入，没有增加到 APK 资源。

## 实现位置

- `lib/services/imported_fonts.dart`：Android 系统文件选择器，SFNT 表边界与基本字体结构校验，后台 `compute` 计算 SHA-256。字体复制到应用数据根目录的 `imported_fonts/<SHA-256>.ttf|otf`，不保存外部路径或 URI。实际字节签名决定扩展名，兼容文件提供者错误标记 MIME。通过 Flutter `FontLoader` 注册，以内容摘要生成唯一 family；重复导入不重复注册。
- `lib/cubits/font_settings_cubit.dart`：属性 `litetale.font_settings_v1` 保存两项字体元数据，启动时分别恢复；一个字体缺失不影响另一项或应用启动。导入／恢复默认串行执行，设置写入成功后才切换，取消、校验或写入失败保留原选择；修正迟到初始化覆盖新选择的竞态。
- `lib/theme/imported_font_theme.dart`、`lib/main.dart`、`lib/pages/init_page.dart`：全局 provider 与启动恢复，主题 textTheme／primaryTextTheme、AppBar 显式文字样式使用界面字体，图标仍用 Material Icons。UI 字体恢复默认时返回原主题，不改变原生默认字体。
- `lib/pages/home/font_settings_page.dart`：两个卡片、真实中文／拉丁字形预览、状态与错误反馈；默认界面预览沿用原生文字回退，不额外强制成阅读字体。`more_page.dart` 与 `settings_page.dart` 提供入口。
- `reader_cubit.dart` 将分页时解析出的字体保存在 `ReaderLoaded.fontFamily`，绘制只能使用同一字段。`reader_page.dart` 只监听阅读字体变化，复用已加载正文，按 `ReaderPosition` 重排；全局 UI 字体变化不重排小说。章节加载期间不因字体监听使正在进行的请求失效。
- `reader_typography.dart` 的完整样式提供内置 CJK 回退。`html_reader_page.dart` 的滚动正文监听阅读字体；`novel_info_page.dart` 和 `novel_download_info_page.dart` 的简介使用主题字体，去掉固定 family。

新增依赖 `file_selector: 1.0.3`，Android 实现为 `0.5.1+17`；没有批量升级其他依赖。`MainActivity.kt` 对 `FileSelectorAndroidPlugin` 保留有 `plugins.has` 判断的注册后备：本机最初 pub get 在插件元数据写完后因桌面符号链接失败，中止了 Android 自动注册更新；`--no-pub` 不保证更新注册器。最终正式构建 pub get 已成功，自动注册也存在；后备不会重复注册。不要手改自动生成文件或全局 Flutter 设置。

## 验证与证据

完整单元／Widget 测试 116 项通过，2 项可选联网测试跳过，记录在 `docs/qa/0.1.9/flutter-tests.log`。新增 `test/font_settings_test.dart` 的 8 项覆盖独立存储／恢复、取消与损坏文件、64 MB 上限、表越界与集合字体拒绝、私有副本缺失／篡改、元数据路径防护、初始化竞态、真实 FontLoader 和 UI 默认字体／图标。最后修正默认预览后，再跑这 8 项全部通过（`font-tests-preview-final.log`）；本轮核心 14 个 Dart 文件静态分析通过，最后预览修改的两个文件也无问题。旧 HTML／详情页仍有既有 lint 提示，不要将此写成全仓零告警。

`integration_test/font_import_test.dart` 使用生产 FontLoader、FontSettingsPage、ReaderCubit／ReaderPage 与原生 PageCurlView，替换的只是选择器输入和设置读写。真实中文 TTF、真实 CFF OTF、CJK 回退、文本边界、换字体保留正文和独立重置通过，原生双页前后翻动均通过。**以 `font-device-verified.log` 为最终通过日志**。旧 `font-device*.log` 包含调试失败记录，名字带 passed 的旧日志也曾失败；不可据文件名推断结果。

设备测试先用 `reader.onPageChanged` 建立当前物理页的锚点，再比较换字体重排结果。初次进入沉浸模式会改变视口；以旧分页的页首去断言已经重排过的字符锚点，会造成无效的页码断言。这是测试基准修正，不能通过改生产锚点逻辑来掩盖。

正式 APK 使用实际 Android DocumentsUI 与生产数据库，在平板上完成 TTF／OTF 选择、取消、损坏文件拒绝、强制停止／重启和独立恢复默认。重启前只移动两个明确 QA 原文件到同目录 `.qa-original`，重启后两套字体依然存在；最后逐文件恢复原名。`system-picker-final/checks.json` 的 9 项全部通过，截图与 XML 同目录。此测试没有注入选择器或存储。

默认预览修正后重新构建最终 APK，在 1080×2400、density 420、font_scale 1.0 的手机视口完整重跑上述 9 项，`system-picker-phone-final/checks.json` 全部通过。主代理检查了手机默认预览、两套字体、移走原文件后重启和恢复默认截图，字形正确且按钮／文字未截断。模拟器保留数据覆盖安装的最终版本为 0.1.9／4044，未捕获应用 FATAL、Unhandled 或 MissingPlugin 错误。模拟器尺寸、密度和系统字号已恢复原值，字体选择也恢复默认。

第一次 DocumentsUI 冷启动比脚本等待长，最初脚本误报没有打开；失败截屏 XML 已显示 DocumentsUI。随后失败测试留下的系统选择器 task 覆盖主 Activity；脚本现在等待 DocumentsUI 并用 `am start -f 0x10008000` 清理活动栈后启动，保留应用数据。历史失败记录保留；验收使用最终检查报告。该参数只用于 QA，不是应用代码。

字体 QA 使用 Windows 本机楷体与等线作为中文输入，以及 Adobe [Source Sans 3 OTF](https://github.com/adobe-fonts/source-sans/blob/release/OTF/SourceSans3-Regular.otf) 作为拉丁 OTF 输入；另有 3 字节无效文件。原始 QA 文件在忽略目录 `build/font-qa/` 与模拟器 Download；测试文件不分发。

## 交付与后续注意

APK、复制后 SHA-256 与校验报告位于 `build/releases/0.1.9/`，以 `docs/releases/0.1.9.md` 和该目录 `apk-verification.json` 为准。ARM64 versionCode 2044，x86_64 为 4044；签名与 0.1.8 一致。构建／校验默认版本已同步到 0.1.9／44。继续使用 `tools/test_android_motion.ps1` 保留数据安装，不让 Flutter drive 卸载或降级。

字体换页测试使用本地章节 fixture，不代表书源接口或 120 Hz 真机性能验收；本次没有公开发布或创建提交。已导入字体的私有文件按内容去重，恢复默认只切换选择，不递归删除字体缓存；Flutter 动态字体也没有卸载接口。延续用户禁止批量删除文件的要求。
