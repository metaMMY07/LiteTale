# 漫画源、Pixiv 小说与漫画界面修订（2026-12-05）

Codex 主导核心与整合验证，AGY 桌面会话 `0320c221-6072-4520-b622-85bf68801b2c` 辅助界面和隔离封装。最新用户澄清：Android 加载变形末段的停顿属于原生设计，必须保留。

## 已验证的核心行为

- 拷贝完整阅读采用 Kira v1.7.8 固定源码的 mapi.hotmanga 节点与头部协议，发现/账号保持各自来源；不能将网页 chapter2 的 5 张预览当作完整章节。真实生产 Dart / Android 检查 8 部作品均读全：29、20、38、49、73、27、2、18 页，并解码首、第 6（存在时）、末页。另实际主程序从发现进入首话 29 页并跳至第 22 页显示图像。
- Venera 使用隔离 QuickJS、原脚本 API、DOM/加解密/图像变换、分页、来源设置、账号与源自己的 Cookie 状态。导入只检查元数据，不执行 init 或网络。包子附件的两处失效 DOM 标签选择器按固定 SHA 修补，保留原文件与版本，未知版本不自动改写。
- 真实 Android QuickJS 的 6 项集成检查通过，覆盖原始包子和 JM 脚本、异步网络与 DOM、JM AES/条带重排、动态选项、失败登录、并发挑战身份、Cookie 隔离、关闭 loading、注册表重启、页书签及导入阶段拒绝网络。
- 本机实网脚本：包子读到 287 章、首章 257 图并解码首末；JM 读到 81 章、首章 36 图并解码首末。网络曾出现瞬时 500，GET 只重试一次，鉴权/CF/429 不自动重放；不能声称所有源永久无 403。
- `pixiv.json` 原文件含两个 type=0 小说源与一个 type=2 漫画源。漫画源入口 `importSources` 现在真实写入两套注册表；小说普通导入也识别该原生协议。两个小说身份按原始导入 URL 区分，导出、改名、重启均保留 nativeAdapter；不执行 Legado 的 Java/Rhino JS，也不把小说转成漫画。
- 修正 Pixiv 漫画错误的 `search/illustrations` 地址，改用附件的官方 `search/artworks`。小说用官方 search/novels、novel、novel/series、content_titles 读搜索、完整目录和正文，保留章节/换页/注音与插图。漫画系列按官方分页读取，选中话 ID 与图片请求一致，拒绝不完整图页。
- 原始 Pixiv JSON 的真实 Android 检查：导入 2 小说 + 1 漫画；两个小说源各返回 30 条搜索、18 章目录及 2508 字正文；漫画系列 279 话，指定话完整 10/10 图，解码第 1、6、10 图。代理只在 QA 入口注入，生产默认网络配置未改变。
- 验证必须重读原始 GET 与实际内容形状；Pixiv 空 JSON/空正文、拷贝 210/空章节、无效图片不算验证成功。Cookie/UA 按确切来源、代数、账号与 origin 作用域注入；POST 不替换成 GET 验证。
- Kira 的 `material3_expressive_loading_indicator` 0.1.2 圆形实现已引入：原七形状、650ms spring 变形间隔、4666ms 全局旋转、阻尼 0.6/刚度 200/初速度 5，保留末段驻留。去掉旧自拟 circle、easeInOutCubic/18% 静止近似；兼容本项目 Dart 3.7，保留减少动态效果。MIT 与 AOSP Apache-2.0 许可随包登记。

## 验证证据

任务目录：`E:/CodexData/multiagents/tasks/litetale-comic-source-ui-20261205/`。

- `kira-eight-final.json`：8/8 完整图页与真实解码。
- `pixiv-android-live-final.json`：原文件真实导入和双小说/漫画完整读取。
- `venera-native-six-final.log`：6/6 真实 Android QuickJS；同步拒绝的错误仍向调用方传播，避免上游立即 promise rejection hook 打印已被 await 捕获的异常和私密请求。
- `final-core-verified-tests.log`：91 项核心/访问恢复/加载节奏/Pixiv 检查通过，3 项明确 opt-in 的 live 测试跳过；真实网络证据另列。
- `latest-novel-regressions.log`：44 项小说导入/注册/解析/跨站隔离与 Pixiv 回归通过。
- `pixiv-production-final-analyze.log`：目标生产核心分析无问题。
- `main-ui-detail.png` / `main-ui-detail-landscape.png`：主程序标题与封面无覆盖，横竖屏；`main-ui-reader-page22.png`：29 页首话第 22 页真实显示。`main-ui-error-log.txt` 为空。

## 界面及交付状态

AGY 已完成最新界面追加：漫画发现左上选源图标、标题和搜索框对齐小说，iOS 搜索改用正文内 AppTextField；详情透明顶部保留工具栏/安全区空间，横竖屏不盖封面；仅保留漫画源页底部必要说明，其余导入/源行/账号缓存解释移除；图页加载只画平台加载图标。

- 阅读底卡复用小说 `ReaderControlSurface` 的同一 `StadiumBorder`、原生 capsule 与裁剪，保留不计安全区的 100pt 内容高度、44pt 点击和原生滑杆。
- iOS 评论复用目录/设置的 `AppleReaderPanel` SwiftUI Form，新增多行 comment、message 和留窗加载更多 action。更新按 session 过滤；在 present 未完成时缓冲最新配置，关闭后取消订阅，不把旧话内容写入新面板。目录、设置与评论共用阅读纸张背景明暗判断。原站验证在原生面板真实关闭后触发。
- 漫画封面统一复用 `BookCoverImage`：iOS 玻璃模糊至清晰的 200ms 过渡，Android 对应渐变和 500ms 显示过渡；真实绘制后才登记已显示，Hero 和详情背景复用已解码图像。新增 cacheNamespace 隔离漫画来源/revision，不改变小说默认行为，也不绕过 Venera 自定义图片加载器。
- `comic_ui_polish_20261205_test.dart` 13 项通过，覆盖双平台封面、横竖屏、关闭/分页、原生 present 竞态/过期会话、纸张明暗以及内容高度/点击区。共享小说封面 26 项回归通过。测试在 Windows 走 Mock 原生通道，不代表 UIKit 实机合成。

当前未把旧 b169 或 b170 包当成本轮最新界面交付。不得覆盖旧包或改原工作区 HEAD/真实暂存区。`AppleGlassPlugin.swift` 固定基准 SHA-256 `20f33f5c691f6f44e32b37869a5b7f659bd30020f757fcbaea4f82dfa739afe6`。真实 iOS 玻璃合成、手感与用户网络/账号验证需设备验收，Windows Widget/Mock 和 Xcode device build 均不能替代。
