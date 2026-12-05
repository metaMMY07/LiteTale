# v1.2.9 封装交接（2026-12-03）

状态：源码整合与针对验收已完成；交由 Antigravity Gemini Neon 沿原隔离快照工作流封装 Android ARM64 APK 与未签名 iOS IPA。此文件不是制品交付证明，实际构建与校验结果另记交付记录。

- 来源：`D:/Projects/LiteTale` 当前共享工作区全部生产源码，分支 `feat/expressive-sources`，HEAD `7f5cb216a6cb7dce43e4d1ab94787d5c83355321`，真实暂存区为空。原分支、HEAD、暂存区保持不变，仅隔离快照设置版本。
- 对外版本：两端均 `1.2.9`；内部构建号先核对现有制品与 CI，再选择未使用且递增的编号。沿用原 Android 签名、包名与 iOS Bundle ID，不创建 Tag/Release，不推送 main。
- 完整包含拷贝漫画核心与 UI、可见验证恢复、`SourceSessionAuthority`、双端 `captureScopedSession` 桥、短长按修复，以及 PR #7 的 `source_cache_store.dart` 与全部调用。不能沿用 test2 排除 PR #7 的旧过滤条件，也不能只采集已跟踪文件。
- PR #7 已合并到其原目标分支 `build/ios-preview-v128test1-b161-20261202`，merge `3a6f7f2e5af3d1e335c57566bf654695730a24fa`；当前共享源码已用增量三方合并保留 Neon/DSH 改动。
- 必须包含 `LICENSES/Kira-MIT.txt`、第三方声明与本轮更新记录。参考 `docs/COPY_COMICS_PR7_INTEGRATION_2026-12-03.md` 与 `E:/CodexData/multiagents/tasks/litetale-copy-comics-20261202/INTEGRATION_STATUS.md`。
- 验收凭据：`build/qa/copy-pr7-integration-20261202/validation-receipt.json`（65 项最终文件摘要）；三组针对检查 53、83、46 项通过，目标分析无问题，Android `compileDebugKotlin --offline` 成功。尚未 Xcode 编译与真机安装；封装过程补齐 Release/设备构建校验。
- 最终目录：`E:/Downloads/LiteTale-v1.2.9-20261203/`。交付 ARM64 APK、未签名 iPhone/iPad 设备 IPA、SHA256SUMS、安装说明、两端验证 JSON、完整快照清单与 delivery receipt。Android 签名须从 E 盘历史安装包实读对照，并检查 16KiB 对齐；IPA 检查 ZIP、版本、arm64/iphoneos、Bundle ID、字体与 Rust 框架。
- 验证边界：未验证真实账号登录/远端书架；匿名公开拷贝漫画请求曾成功，真实账号接口仍可能返回业务 210。漫画图片仅有界 RAM 预加载，不是持久离线漫画。不得宣称所有 403/Cloudflare 已解决或实体测试通过。

仅做必要构建、制品校验与实际构建错误的最小修复，不追加功能、全量审查或改变已验收 UI。
