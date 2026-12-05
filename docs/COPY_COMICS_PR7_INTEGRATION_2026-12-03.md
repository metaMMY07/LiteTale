# 拷贝漫画与 PR #7 整合验收

日期：2026-12-03。用户授权 Neon + DSH 实现拷贝漫画，并在简单验收后与修复后的 PR 合并。

## 整合结果

- DSH 的拷贝漫画核心与 Neon 的双端 UI 已在共享工作区整合：发现/分类/排行/专题、搜索、分组目录、漫画阅读、继续阅读、本地收藏/历史、独立账号和可见验证入口；本轮只提供拷贝漫画，不宣称已支持任意漫画源导入。
- PR [#7](https://github.com/metaMMY07/LiteTale/pull/7) 的 15 个文件以 `c644d93c6e92ecd81d270ff21b82eee65a65392c` 为基线、`6fe4b766473b1da974e3e4c8d1183e18f05d9338` 为来件，三方无冲突合入当前工作区，保留 test2 书架玻璃、后续详情占位、按压和漫画改动。
- GitHub PR 已以 merge 方式合入其原目标 `build/ios-preview-v128test1-b161-20261202`，merge commit `3a6f7f2e5af3d1e335c57566bf654695730a24fa`；保留作者提交，不把此操作称为已合入 GitHub main。
- 主工作区仍为 `feat/expressive-sources`，HEAD `7f5cb216a6cb7dce43e4d1ab94787d5c83355321`；未操作真实暂存区，未重置/覆盖既有共享修改。漫画等本地增量没有因此被自动提交到 GitHub。

## 验收补齐

1. 可见验证页不再以“用户点击继续”或 DOM 挑战消失作为成功。平台会话按来源、规则版本、账号代数、精确 origin 读取，并经原失败 GET 的有界业务复核成功后授权；相同 UA/Cookie 才交给漫画和规则源 HTTP 请求，验证失败/取消/换源不能发布可用授权。
2. iOS 使用 WKHTTPCookieStore；Android 使用 CookieManager，补取原 target 路径，避免漏掉 `/api/...` Cookie。Android 旧 API 无法提供完整属性时，将未知 Cookie 路径收窄至实际请求路径，不把它放大为根路径。未将脚本 `document.cookie` 当作 HttpOnly Cookie 来源。
3. 登录页与验证页仅放行明确的 origin；移除根域后缀授权。补充登录页面对未批准子域、降级 HTTP 与带凭据 URL 的拒绝检查。
4. 短按保留原轻反馈；达到长按后才启用径向扩散。iOS 被动卡片不再以父级长按识别器争夺内层业务手势，拖动/取消撤回且不补发 tap；正文选区与图片缩放保留。
5. `NovelInfoPage` 将实际 `state.cause` 传给 `SourceErrorActions`，详情错误也接入通用验证。原文库8/哔哩专用恢复与 PR7 的缓存/429 行为保留。
6. 漫画批量操作准确标为运行期内存预加载；没有把内存缓存描述成磁盘离线下载。原小说下载功能保留。

## 实际定向检查

日志：`build/qa/copy-pr7-integration-20261202/`。

- `pr7-regressions.log`：53 项通过，涵盖缓存写失败降级、规则替换失效、简洁缓存页、预读/图片与详情/工具栏衔接。
- `comic-ui-session-tests.log`：83 项通过，涵盖漫画模型/API/会话/UI、登录导航、按压、原 iOS 表面/选源和发现状态。
- `final-rule-cache-tests.log`：46 项通过，最后重跑规则源两端引擎/传输/注册与 PR7 缓存集成。
- `analyze.log`：20 项路径静态分析无问题，包含漫画、验证、规则源、PR7 核心与相关测试。
- Android `:app:compileDebugKotlin --offline` 通过（Gradle 8.13 / JDK 17，2m11s，224 tasks），见 `android-kotlin-cached.log`。已有 EPUB `databaseEnabled` 弃用提示与 Gradle 9 兼容提示保留；没有新增编译错误，也没有运行 APK 打包/安装。

没有重跑与本次无关的全量套件。旧阅读菜单时序/旧“显示”文案断言不能拿来宣称本轮回归已全面通过。

## 交付边界

- 没有封装新 APK/IPA、改版本或安排发布。
- Windows 未执行 Xcode/iOS 编译或真机装机。UI 测试中的 WebView、Cookie 与服务响应为明确的模拟/本地服务，不代表真实 Cloudflare 已通过。
- DSH 的公开 COPY H5 探测在 `build/qa/comics-copy-20261202/live-probe.log`，已读到发现/搜索/详情/分组章节与真实 JPEG；匿名登录探测返回业务码 210。未用真实账号验证登录、远端书架或远端收藏，不能承诺真实账号链路已通过。
- 漫画图片为有界内存预加载；持久离线漫画与通用漫画源脚本导入不在本轮完成范围。

派单、契约与两方回执在 `E:/CodexData/multiagents/tasks/litetale-copy-comics-20261202/`。三方合并候选、原文件备份与 SHA 清单在本轮 QA 目录，支持后续复核。
