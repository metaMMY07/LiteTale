# LiteTale 0.0.19-dev.4 正文插图交接

唯一工程 `D:\Projects\LiteTale`；分支 `fix/wenku8-images`，基线 `5ecf52c`。工作区包含 dev.2/dev.3 改动，未提交或发布。日期：2026-09-12。

## 本次纠正

用户反馈 dev.3 仍未修复，并提供标题为“插图”的滚动阅读器截图，正文图片显示“图片加载失败”。上一轮实际验证的是封面和缓存恢复，没有覆盖真实正文插图，这是验证缺口。

《奇招百出的维多利亚》（3492）的公开章节 144956、148261、173928 使用 `pic.777743.xyz` CDN，封面却是 `img.wenku8.com`。旧 CachedImageProvider 只将 wenku8.net/com/cc 及其子域名判为文库8，其他域名统一走轻书架 HTTP 请求，因此给文库8插图发送了 `Referer: https://www.lightnovel.app/`。

主机直连同一真实图片 `https://pic.777743.xyz/3/3492/144956/178126.jpg`：错误轻书架 Referer 返回 403；正确文库8 Referer 返回 200 JPEG、667907 字节。记录在 `build/wenku8-illustrations/referer-probe.json`；三个章节的真实图片地址在 `chapter-images.json`。这些公开页面无需本次再次登录，不涉及账户修改。

## 实现原则

- 图片组件和 provider 必须明确传入 SourceId，不再从图片域名猜测所属书源。
- 文库8图片走既有 Rust 下载/缓存、文库8 Referer 与重试；轻书架图片保留其原有 HTTP 与 Referer。
- 各处从书籍 aid/novelId 等稳定身份计算 sourceOf，打开的书不会随着设置中的 activeSource 变化而换请求策略。NovelInfo 本身没有 aid，父页面需要传入书源。
- provider 相等性和 hashCode 加入 source，同 URL 不同书源的图片内存缓存不能混用。
- 不扩展 CDN 域名白名单，不关闭 TLS 验证，不添加代理；保留 dev.3 缓存恢复和 dev.2 动画。

调用点覆盖封面卡、推荐、书架、详情、历史、下载相关页面，以及分页 ReaderPage 和滚动 HtmlReaderPage。必填参数确保新增调用未带书源时编译失败。

## 测试设计与复现

`integration_test/wenku8_illustrations_test.dart` 使用真实 `api.chapterContent(3492,144956)`，经过生产 Rust 章节解析和缓存，提取真实插图地址；在 Android 上直接复现旧 Referer 的 403。然后在设置选中轻书架的情况下打开文库8章节，检查两种生产阅读器仍使用文库8 source 并显示真实解码图片。元数据仅指定公开书名/章节 ID，不替换章节内容或图片响应。

另用隔离的本地图片服务验证“当前文库8、图片属于轻书架”时仍发送轻书架 Referer。单元测试验证图片缓存键与已打开图片的 source 不随全局切换变化。这些不是应用内真实账号登录验收。

安全设备脚本继续显式 `adb install -r`，再 attach-only drive；不允许失败后卸载重试，不清空用户数据，不批量删除文件。测试会在模拟器产生该公开章节的阅读历史。

构建编号 23，版本 `0.0.19-dev.4`，ARM64 versionCode 2023、x86_64 4023。最终目录 `artifacts/0.0.19-dev.4/final`。源码 ZIP 包含全部当前源码与新增文件；patch 只覆盖已跟踪修改。旧交付保留。

```powershell
powershell -ExecutionPolicy Bypass -File tools/test_android_motion.ps1 -Target integration_test/wenku8_illustrations_test.dart
powershell -ExecutionPolicy Bypass -File tools/build_android.ps1
```

生产请求超时、重试与离线缓存验证边界沿用 dev.3 交接；本次重点是正文插图的书源误判和真实阅读器显示。不能从模拟器结果推断所有网络和所有书均已测试。

## 2026-09-13 续作验收

- 中断后先核对工作区与日志，没有重置旧改动。实际委派 ask_dsh，但调用超时且桥复核缺少报告 JSON，未视为完成；主代理检查其落盘改动后继续整合。完整经过见 `WENKU8_ILLUSTRATION_REVIEW.md`，交付保存 `dsh-handoff.log`。
- `flutter test --no-pub`：59 项通过、2 项可选网络测试跳过。全 lib 加相关测试的静态分析为 0 error、101 info/warning（退出码 1），不宣称全仓分析全绿。
- 最终 Android 15 x86_64 profile 回归全通过：旧错误 Referer 明确返回 403；轻书架本地隔离图片保留正确 Referer；设置选择轻书架时文库8正文仍走文库8下载。
- 两种生产阅读器真实显示章节 144956：滚动模式 3 张已挂载图片解码，分页模式第 1 张解码；最终 `device-tests.log` 有 `ILLUSTRATION_READER_OK html/normal` 及 `All tests passed`，无失败或收尾异常。不将此表述为全部 13 张或全部章节逐图验收。
- 主代理已逐张查看最终 `wenku8-illustration-html.png` 和 `wenku8-illustration-normal.png`：滚动页出现整张书衣与第二张人物插图，分页页出现书衣与 1/13 页码，未见加载失败占位。浅色截图与用户深色截图主题不同，布局/动画未作此次验收的优化目标。
- 前两次测试分别遇到“转场中采集到阅读器外图片”和“tearDown 对已关闭 Cubit emit”的测试代码问题；已缩小取样范围并直接恢复持久化设置。失败日志保留在 build 目录，不混作最终通过证据。未因失败卸载或清空模拟器数据。
- 双架构 release 构建成功（75.8 秒）；包名、版本、签名、ZIP 完整性、ABI 与 16 KB 对齐全部通过，报告 `apk-verification.json` 绑定各 APK SHA256。
- x86_64 release 覆盖安装与冷启动成功，firstInstallTime 仍为 `2026-09-11 19:23:03`。从 release 应用“历史 → 继续阅读”进入真实章节，第 1/13 页插图显示正常，主代理已查看 `release-reader-final.png`。此流程读取生产详情/目录及本机已缓存章节；未在本轮进行真实账号登录。
