# LiteTale 0.0.19-dev.6 交接

工作目录 `D:\Projects\LiteTale`，分支 `feat/expressive-sources`，版本 `0.0.19-dev.6+25`。保留之前所有未提交修改；没有 reset、提交、推送或批量删除。交接日期 2026-09-22。

## 本轮实现

- 参考 [m3e-canvas](https://github.com/lnkiai/m3e-canvas/tree/d4330fadd749c9cc30dec413b7cf88858dad20b5) 的按压缩放/取消、形状内状态层和减少动画设计，在 `novel_card_press.dart` 添加 120 ms、0.985 的可逆按压反馈。保留正常 InkWell 点击、滚动取消、语义。未复制其 React 实现。详细依据见 `M3E_PRESS_REVIEW.md`。
- 保留 dev.5 的 200 ms 首帧封面淡入、缓存立即显示；不恢复 Hero 放大或正文淡入。
- 从 [legado-source](https://github.com/MajoSissi/legado-source/tree/e8ff3c75b0cd27c11de4edfcef9245a24a2fda61) 的轻小说百科规则找到公开站点并核验，编写原生 Dart HTML 适配器 `lnovel_source.dart`，没有导入或执行下载的 JavaScript，也不声称兼容任意阅读书源。
- 第三源 `SourceId.lnovel`、书籍/章节前缀 `lnv:`，免登录。现有发现、分类、人气排序、全部书籍、详情、分卷目录、正文及插画界面复用。推荐只取 12 本，完整目录分页加载。
- 搜索、收藏使用 `litetale.lnovel.*` 属性键，保留旧 `litetale.lns.*` 数据。文库8仍使用原 API。第三源图片有独立 Referer/UA，缓存键仍包含书源；阅读中切换发现书源不改变已打开书籍的来源。
- `selectSource` 在串行保存成功后通知页面；搜索监听切源/账号版本并作废旧请求；历史删除不会在切源重新加载后覆盖新状态。

## 明确限制

轻小说百科当前忽略 `q[name_cont]` 搜索参数：真实关键词与随机不存在关键词返回相同默认列表，分页和分类正常。因此新源搜索明确提示“按目录逐页查找”，使用繁体关键词，仅过滤当前目录页；用户可继续查找下一页，绝不把无关书单当搜索结果。它不是全库即时搜索。作者查找禁用。原始证据见 `SOURCE_CANDIDATE_REVIEW.md`、`build/expressive-sources/search-recheck.json`。

新源仅公开内容，无站点账号/云书架同步/离线下载。没有替用户注册、登录、提交评论或修改远程书架。网络/站点结构改变会显示错误。图片是站点公开的 WebP 链接，不另换中转站、不关闭 TLS。

`SOURCE_ISOLATION_REVIEW.md` 中独立审查发现的 HTML 阅读器快速换章并发风险属于现有问题，本轮未修改它。书籍 ID 绑定来源是有意行为，不能按全局 activeSource 改掉已经打开的阅读路由。

## 环境恢复

SDK 迁移到 `D:\Codex-Migrated\Android\Sdk` 后，旧构建路径失效。已更新两个构建/设备脚本和 APK 校验工具。AVD 注册 ini 的 `path` 修正为迁移后的原 AVD 目录，备份 `build/expressive-sources/avd-before.ini`；没有创建空设备、卸载或清空已有应用数据。旧 C 盘项目仅作为任务 cwd，生产代码仍只在 D 盘。

上一次 `device-tests.log` 停在 Rust 编译，不能视为设备通过。续跑以 `device-resume.log` 等最终日志为准。

## 验证记录

- 单元/组件测试初次全量 74 通过、2 项可选网络测试跳过，见 `unit-tests.log`。含卡片取消/减少动画、封面首帧、第三源解析与切源搜索竞态。
- 最终全量 `unit-final.log`：74 通过、2 项可选网络测试跳过。核心本轮组件、source、搜索、目录、历史和集成测试定向分析无问题，见 `analyze-verified.log`；详情页另有 8 条既有风格/异步提示、无编译错误，未声称整仓告警清零。
- Android 15 x86_64 profile 真实公开链路通过，最终 `device-visual.log` 包含 `LNOVEL_PUBLIC_CHAIN_AND_ISOLATION_OK`、`All tests passed`。验证真实书籍 3638 详情/分卷、章节 138730 文本、138746 插图、匹配与不存在关键词过滤、本机收藏未写入轻书架键、保存后重新加载源选择、打开第三源插图后切换发现源仍使用第三源图片 Provider。
- 第一轮设备用例通过，但截图抓到转场中的旧页面，不能用作设置/详情视觉验收；已强化目标页面与图片等待后重跑。主代理亲自查看最终设置、详情、首幅正文插图、按压截图，页面正确、图片正常显示。截图不等于帧率基准，未测量真机 FPS，也未断言整站每张图片可用。
- 按压在 Android 上检查了 0.985 → 1、布局边界不变；滚动取消、减少动画、点击语义由组件测试验证。
- 最终 `release-final.log` 双架构构建成功，APK 校验见 `apk-verification.json`：版本 dev.6，ARM64 2025、x86_64 4025，包名/签名/ZIP/ABI/16 KB 对齐通过。
- x86_64 release 通过 `adb install -r` 覆盖安装并冷启动；主代理查看 `release-home.png`。firstInstallTime 仍为 `2026-09-11 19:23:03`，没有卸载清数据。测试恢复了源选择、阅读器类型、新源收藏和搜索历史；留下了公开测试书籍的阅读记录。
- 交付目录 `artifacts/0.0.19-dev.6/final` 包含双架构 APK、源码 ZIP（含原有未提交工作）、tracked diff、截图、文档和校验和。设备 SQL 日志仅在本地保留，交付仅摘取测试状态，防止以后账号数据进入发行日志。

## 委派留痕

Luna 完成卡片反馈、候选源真实网络核验、隔离审查三个独立子任务。主代理整合修改、处理搜索降级和迁移路径，并负责设备及视觉验收。本轮没有可调用的 ask_dsh 工具，未将任何工作报告为 dsh 完成。
