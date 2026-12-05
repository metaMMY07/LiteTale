# 左对齐设置页审查 0.1.12

日期：2026-10-03

## 修改

新增 [left_aligned_scrollable.dart](../lib/widgets/left_aligned_scrollable.dart)，提供限宽左对齐的单子视图滚动、惰性列表和 sliver 列表。每种视口都铺满页面宽度，最大内容宽度默认为 760 dp；平板内容从左侧 32 dp 开始，窄屏保持 16 dp 内边距。右侧剩余空白仍在滚动视口内，可以从该区域拖动页面。

布局已用于“我的”及其入口和后续操作页：

- [more_page.dart](../lib/pages/home/more_page.dart)：“我的”与旧版“更多”列表。
- [novel_download_page.dart](../lib/pages/novel/novel_download_page.dart) 和 [novel_download_info_page.dart](../lib/pages/novel/novel_download_info_page.dart)：下载列表及下载详情。
- [settings_page.dart](../lib/settings/settings_page.dart)、[source_settings_page.dart](../lib/settings/source_settings_page.dart)、[reader_settings_page.dart](../lib/settings/reader_settings_page.dart)、[theme_paper_page.dart](../lib/settings/theme_paper_page.dart)、[data_settings_page.dart](../lib/settings/data_settings_page.dart) 和 [logs_page.dart](../lib/settings/logs_page.dart)：设置、书源、阅读、主题纸张、快照数据与日志。
- [font_settings_page.dart](../lib/pages/home/font_settings_page.dart)、[reading_statistics_page.dart](../lib/settings/reading_statistics_page.dart)、[about_page.dart](../lib/pages/home/about_page.dart)、[account_page.dart](../lib/pages/home/account_page.dart) 和 [shelf_login_page.dart](../lib/pages/shelf_login_page.dart)：字体、统计总览/趋势、关于、账户及轻书架登录。

首次交付时未触及弹窗、阅读器、首页书单、书源/API 实现、字体优先级、底部导航或文库8登录页。文库8登录页最初仍为居中表单，根代理已在后续整合中改为左对齐，见下方复核记录。

## 验证

- Flutter 定向分析：`build/tablet-left-layout-2026-10-03-analyze-final.log`。18 个目标文件无 analyzer error；输出 4 条 info，均为下载页原有的 async context、`withOpacity`、`toList` 和 `print` 提示。
- Widget tests：`build/tablet-left-layout-2026-10-03-tests-final.log`。4 个测试文件、17 项通过：三种滚动容器从右侧空白处拖动，手机与平板“我的”布局，设置/统计布局，以及字体页 1.8 倍字号和平板滚动。
- `git diff --check` 对已跟踪的修改文件无空白错误；只输出工作区现有 CRLF/LF 提示。
- 未构建 APK，未启动或操作模拟器，也未执行 reset、clean 或删除操作。

## 待视觉检查

本轮没有生成设备截图。请根代理检查以下截图：横屏平板“我的”页（核对内容左边缘与右侧空白拖动）、设置主列表、主题与纸张、阅读设置、字体设置、书源与账号、数据快照、统计总览与趋势、下载列表与详情、关于；再检查 320 dp 手机及大字模式的字体页和阅读设置。文库8登录表单的居中/左对齐由根代理整合时一并确认。

## 根代理整合复核

只读复查日期：2026-10-03。重新遍历了“我的”两种显示分支及其后续路由：下载与下载详情、旧版账户、书源与两种登录页、设置主列表、阅读/主题纸张/字体/数据/日志、统计总览与趋势、关于。未发现仍把限宽滚动器整体居中、或将右侧空白排除在垂直滚动命中区之外的操作页。`login_page.dart` 现已接入 `LeftAlignedScrollView`；账户/下载错误态、空态和加载态中的 `Center` 是非滚动内容状态，不是把整页操作内容限宽居中。关于页图标、趋势页分段控件等是限宽左侧内容列内部的局部居中。站点验证 WebView 从首页推荐页进入，不属于“我的”入口；它使用剩余页面区域显示 WebView，也没有居中的限宽滚动列。

复核时首页解析的同书文字锚点问题已由根代理修复：`rust/src/wenku8/client.rs` 使用包含无 href 锚点的 selector，并在 697–702 行从同卡片无 href 文字锚点取标题；2074–2083 行新增了对 legacy fixture 的测试。`home_book_url`（2115–2136 行）接受同源 HTTP/HTTPS 数字书号链接并统一输出 HTTPS；跨主机、错误端口、查询参数和无效书号仍被拒绝。`send_idempotent_get`（85–102 行）每次最多发送三次；`index`（556–575 行）遇到 403 只做一次会话预热和一次首页重试，观察范围内没有无界重试。

公告/广告过滤位于 627–630 行：跳过标题含“公告”、标题恰为“广告”或“广告推广”、Telegram 群组，以及带 `span.txt` 的区块标题；不把合法“文库轻小说推广区”泛化为广告。现有负例（2067 行）以非法 aid 测广告，尚未用有效 aid 验证标题过滤，也没有用正例锁定合法推广区保留行为。建议补这两类纯解析夹具；这是覆盖建议，本次未发现该当前代码路径的确定性缺陷。

本次整合复核未编辑生产文件、未运行测试、未操作设备或访问账号网络。最终平板与手机的视觉检查仍由根代理完成。
