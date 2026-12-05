# Luna 交接：LiteTale 0.1.13

目录 `D:/Projects/LiteTale`，分支 `feat/expressive-sources`，版本 `0.1.13+48`。用户将“靠左限宽”改为“我的及内部所有界面卡片占满整行”。本版覆盖全部操作子页，不能只改入口页。

## 实现

`lib/widgets/left_aligned_scrollable.dart` 的三种容器默认 `maxContentWidth = double.infinity`，计算后仍是扣除边距的有限宽度。滚动视口全宽，两侧边距可拖动。删除 `more_page.dart`、`login_page.dart`、`shelf_login_page.dart` 的 720/440/460 dp 显式上限。全部既有接入页面直接获得整行宽度；不重写其设置逻辑。

范围：My/旧更多、字体、主题与纸张、阅读、书源与账号、账户、数据、日志、统计及趋势、下载及详情、关于、两种登录。局部预览图、图标、图例和验证码保留尺寸。更新既有布局回归的宽度和边距断言。

最终设备检查另发现 My 的“关于”一行停在外层导航栏下面。`more_page.dart` 的滚动末尾现加上 `MediaQuery.paddingOf(context).bottom`，沿用外层 `extendBody` 传下的导航高度；保持玻璃背景，避免最后入口被遮住。既有 My 布局测试现模拟叠放导航栏，断言末行可完整滑到栏上方，三种尺寸/字号通过。

## 继承的工作与限制

0.1.12 的 Rust 首页请求/解析、WebView DOM 最小字段提取与传输研究保留，见 [前一轮交接](LUNA_HANDOFF_0.1.12.md)、[DOM 报告](WENKU8_DOM_REPAIR_0.1.12.md) 和 [传输报告](WENKU8_TRANSPORT_RESEARCH_0.1.12.md)。6 项 Rust 回归与真实浏览器夹具已有通过结果；本版 Flutter 全量回归也包含 DOM 测试。

原生文库8 HTML 路径仍遇到 403，没有实测成功的官方备用读 API。首页导入不能保证详情、目录与阅读可用。禁止放宽域名校验或复制网页登录 Cookie。轻书架加密正文继续优先使用配套书源字体，普通标题用阅读字体；双页、曲面文字变形、不透明空白背面和全屏左右覆盖转场不改动。

## 验证和本地产物

- Flutter 169 通过、2 可选联网跳过，7 文件分析无问题。日志 `build/full-width-0.1.13/flutter-tests.log`、`flutter-analyze.log`。
- 补丁后的 My 3 项布局回归通过，两个文件分析无问题；日志 `more-navigation-inset-tests.log`、`more-navigation-inset-analyze.log`。
- 最终 release 重建成功，Gradle 99.8 秒。ARM64 / x86_64 版本码 2048 / 4048，产物 `build/releases/0.1.13/`；ZIP、ABI、版本、签名和 16 KB 对齐通过。最终摘要见 [构建记录](releases/0.1.13.md)，不要使用首轮 APK 的旧摘要。
- 保留既有 Android Debug 证书支持覆盖升级，这是本地 release 模式构建，不是新的公开发行签名。
- 设备 QA 为 `tools/qa_full_width_android.py`，校验安装版本并使用路由内容标记；只点击完全可见的操作行，避免旧 QA 脚本误点到底部导航。最终完整运行成功，平板 1280×900 dp / 1.4 倍字号与手机 360×800 dp / 1.8 倍字号均检查，19 张截图由根代理逐张验收，左右边距手势有效。只保存 PNG 和视口/路由坐标，不导出账户 DOM，不填写登录或执行导入导出。完整结果与未覆盖的登录/下载详情边界见 [设备记录](qa/0.1.13/device-checks.md)。
- 已从设备安装目录实算 APK SHA-256，与最终交付 x86_64 包一致；测试后恢复物理显示 1080×2400、密度 420、字号 1.0、原旋转配置和轻小说百科书源。当前进程检查未发现崩溃或布局溢出消息；这不等同于实际 120 Hz 性能测量。

根代理负责整合、测试、构建、安装和视觉验收；Luna 只读审查记录为 `docs/FULL_WIDTH_OPERATIONS_REVIEW_0.1.13.md`。工具表没有 `ask_dsh`，未虚构委派或桥报告。没有 reset/clean、批量删除、提交、新工作目录或公开发布。
