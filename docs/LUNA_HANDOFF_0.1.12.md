# Luna 交接：LiteTale 0.1.12

本构建在设备验收收尾前由用户改为“整行填充”需求，保留作历史检查点。当前实现、设备视觉与交付请读 [0.1.13 交接](LUNA_HANDOFF_0.1.13.md)，不要将旧靠左限宽规则恢复。

工作目录 `D:/Projects/LiteTale`，分支 `feat/expressive-sources`，版本 `0.1.12+47`。本轮接续用户提出的文库8首页导入失败、原生 403 和“我的”操作页在平板居中/两侧不能滑动的问题。保留此前字体、图标、设置移植与曲面翻页工作；没有 reset、clean、批量删除、创建提交或公开发布。

## 当前实现

- `lib/widgets/left_aligned_scrollable.dart` 提供单子视图、惰性列表和 sliver 列表三种靠左容器。限宽应用于内容，滚动视口保持全宽。My 及设置、数据、日志、字体、统计、下载、关于、账户和两种登录页均接入。
- `rust/src/wenku8/client.rs` 首页改用站点根、HTML 请求头、按声明解码和语义栏目/书目识别。403 后刷新会话一次；幂等 GET 的传输重试保持有界。无可用书目返回错误，不能用空成功掩盖挑战页或登录页。
- `lib/utils/wenku8_home_dom.dart` 的 WebView 脚本只提取最小书目字段，逐卡片筛选；Dart 端再次校验当前首页、来源域、URL 和书号。不要回退到整页 HTML 或复制 Cookie 的方案。
- `lib/utils/wenku8_network_error.dart` 与 `lib/widgets/wenku8_verification_page.dart` 说明“采用网页首页并返回”的具体操作，同时说明网页登录不保证原生接口解除限制。

## 网络边界

公网无凭据 HTML 请求仍遇到 Cloudflare 403；旧 Android 请求返回短非 XML 数据或 TLS 失败，没有发现经本次实测成功的官方读 API。封面 200 只说明图片 CDN 可读。用户截图中 WebView 能显示真实首页，但本机浏览器和模拟器没有同等原生账号/可读站点证据；本版解析回归不可当作原生首页、详情、目录或正文联网恢复。

首页备用仅存在于当前文库8推荐会话；详情/目录/正文仍走原接口。不能把首页导入能力描述为全站迁移，不引入第三方源码内的会话值或不经校验的镜像代理。

## 已完成委派

- [靠左布局与整合复核](LEFT_ALIGNED_SETTINGS_REVIEW_0.1.12.md)：实现、17 项定向 Widget 回归和路由审查；没有操作设备。
- [传输研究](WENKU8_TRANSPORT_RESEARCH_0.1.12.md)：无凭据公开路径探测；没有修改生产代码或使用参考仓库的会话。
- [WebView DOM 提取](WENKU8_DOM_REPAIR_0.1.12.md)：7 项目标回归与实际脚本的 Playwright/Edge 执行，完全使用本地夹具；最终设备视觉验收由根代理负责。

## 验证与产物状态

Rust `index_request_tests` 6 项通过，日志 `build/wenku8-0.1.12/rust-index-tests.log`。布局定向日志 `build/tablet-left-layout-2026-10-03-tests-final.log`；分析没有 error，下载页保留 4 条既有 info。文库8登录与容器额外分析无问题，见 `build/wenku8-0.1.12/login-analyze.log`。

全量 Flutter 回归已完成：169 passed、2 optional network skipped，日志 `build/wenku8-0.1.12/flutter-tests-final.log`。25 文件整合分析无 error/warning，4 条既有下载页 info 导致默认分析命令退出码为 1；不是新增编译错误。见 `build/wenku8-0.1.12/flutter-analyze-final.log`。

正式 APK 已生成于 `build/releases/0.1.12/`，ARM64 / x86_64 版本码分别 2047 / 4047；SHA 和证书见 [发布记录](releases/0.1.12.md) 与同目录 `apk-verification.json`。版本、ZIP、签名、ABI 和 16 KB 校验均通过，x86_64 正式包已覆盖安装到 Android 35 模拟器。构建日志 `build/wenku8-0.1.12/release-build.log`（469.2 秒）。待设备 QA 收尾后补充截图与结果。

设备 QA 入口 `tools/qa_left_aligned_android.py` 使用覆盖安装的正式 APK，从平板空白边缘直接拖动，输出截图和坐标，不填写登录表单、不导出账户 DOM，退出时恢复显示尺寸/密度/字号。测试后的源选择与路由由根代理复核恢复。
