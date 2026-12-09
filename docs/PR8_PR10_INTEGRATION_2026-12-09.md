# PR #8 / #10 审查与 Android 整合（2026-12-09）

Codex 主导，AGY 桌面会话 `0320c221-6072-4520-b622-85bf68801b2c` 辅助目录与缩放源码复核及修复。证据目录：`E:/CodexData/multiagents/tasks/litetale-pr8-pr10-integration-20261209/`。

## 原 PR 与目标

- [PR #8](https://github.com/metaMMY07/LiteTale/pull/8)：目录每 100 话范围、阅读缩放与漫画磁盘缓存；原 head `062250144fe9ea2a4f0117a1e9baf7880810425d`，已合并提交 `0916ac71d0f6329e0e8f8f5dbebe3b6a36f7077a`。
- [PR #10](https://github.com/metaMMY07/LiteTale/pull/10)：发现/书架/历史独立选源持久化、混合书架/历史及有记录源筛选；审查 head `e11bdade8b2119f59959e35f566be3d66593a705`。
- 两份 PR 原目标均为 `build/ios-preview-v129test2-fix2-b171-20261205`，不是 `main`。不重新合并已合并的 #8，不改变作者的目标分支。

## 本轮实际修复

- 历史获取取消全局 200 本上限，避免较早的书源连同筛选入口消失。251 条混合来源记录已复现旧限制并通过修复检查。异常/失效来源记录显示占位及提示，保留删除能力，不在构建封面时抛异常或误标成文库8。
- 目录活动 100 话范围按真实 API 分页补齐，覆盖 Pixiv 每页 12 条、加载失败重试、倒序后刷新/切组及重复页无进展。调度按条目进展去重，避免异常源不断返回重复页造成请求循环。
- 翻页模式编程跳页同步退出缩放并重置子页；条漫可见页因图片尺寸变化而变更时继续完成长按回弹。回弹期间单指滑动不抢矩阵；二指可接管，保留双击/捏合、减少动态效果与原加载驻留节奏。修正 `forward(from: 0)` 的 dismissed 回调过早解除回弹所有权的真实复现。
- 磁盘目录页恢复直接读取持久化请求键中的 group/page/pageSize，不用 API 回包 offset/limit 反推；两条同步/异步恢复路径均验证短首页 offset=0/6/18、请求 pageSize=100 能离线命中 RAM。
- 历史续读按需补到保存章节及下一话，避免超出首 API 页的章节缺少目录/相邻话；离开页面后停止补载。
- 混合列表中的拷贝封面仍定位自身已打开仓库与磁盘作用域；当前漫画来源变化不使拷贝退回另一仓库上下文。
- 图片物理请求复用现有 `SharedReadPool`，分别保留使用者取消权；一个阅读器退出不会取消另一个正在读图/缓存的使用者，全部退出仍可取消且不会落盘。刷新/清内存有代数防护。
- 「清理漫画图片内存缓存」恢复只清内存，不误删受保护的漫画磁盘缓存。磁盘缓存仍由已有缓存设置管理。

移除导入源后保留的 library 文件仍按原文案在重新导入后恢复，本轮不改变该展示策略。缓存访问时间 800ms touch 防抖不等同于章节数据丢失，不扩展成生命周期重构。

## 验证

- `pr-head-tests.log`：原 PR 组合的 71 项通过。
- `history-limit-before.log`：新增 251 条历史检查在原 PR 上失败，仅得到 200 条。
- `final-regression-suite.log`：漫画、书源、书架、封面、缓存与工具栏 207 项通过，3 项 opt-in 实网测试跳过；不把跳过或 Mock 当作实网成功。
- `final-history-tests.log`：历史补充及独立选源双平台 9 项通过，包含异常来源记录。与上套件存在重合，不相加作唯一测试数。
- `zoom-final-tests.log`：9 项阅读缩放通过，覆盖 Android/iOS 共用路径及跳页/布局变化/回弹交接。
- Android API35 x86_64：真实调试 APK 编译/安装、实际 DEX 注册类与 ZIP 完整性通过；冷启动四 tab 可见。`android-native-driver-final.log` 为设备集成最终通过，真实 Rust/SQLite 持久化三页选源、真实文件漫画收藏/历史与生产界面混合筛选及第 6/29 页位。小说数据来自确定性 fixture，不冒称实网验收。
- 设备截图 `pr8-pr10-android-mixed-history.png` 已查看，显示双小说与漫画三项、各自来源及漫画保存页位。主机分页文件限制通过分开编译/模拟器运行解决；QA 的 RichText 文本查找已修正并以 hot restart 复跑通过，生产源码未改变。未制作正式 ARM64 发布包，调试产物不能作为用户安装包交付。
- 目标分析 0 error / 0 warning，仅 `venera_comic_api.dart:334` 一处原有 info；新增 Android 设备测试单独分析无问题。

## 工作区与验收边界

在 `C:/Users/30622/.codex/worktrees/pr8-pr10-review/LiteTale` 隔离审查。确认主工程 `lib/` 相对 b171 基线无独立内容偏差后，备份并同步差异；清单见 `local-integration-receipt.json` 与 `local-backup/`。主工程 `D:/Projects/LiteTale` 原 HEAD `7f5cb216a6cb7dce43e4d1ab94787d5c83355321` 和真实空暂存区保持。

`AppleGlassPlugin.swift` SHA-256 保持 `20f33f5c691f6f44e32b37869a5b7f659bd30020f757fcbaea4f82dfa739afe6`。未重设计原生图标、改变小说幻梦零后台网络预读、混用页书签与整书收藏，未改公开版本。Windows Widget/Mock 不代表 UIKit 真机合成或真实移动网络验收。

## 最终合并

#10 经 expected-head-SHA 保护合并为 `6e5681f79bd77cf8e466d9d0722c71750dfbd6bf`；复核修复提交 `ab50fdf4439ab3743c2dbe6e1bcbc0f5169c4a6b` 与 PR 合并记录一并整合为 `d08421d24126f32fadc4ca2ec591620bd198048d`，已非 force 推送原目标分支。两个 PR 原 head 的祖先检查均通过。后续文档/QA 查找器记录提交不改变生产 lib 树。

自动 iOS CI：Preview Run `48330688968` 已 success（生产 lib 树与最终提交一致）；reader acceptance Run `48330689202` 在原生编译前发现五处旧集成测试 API 错误。经 b171 基线比对确认这些旧调用早于两个 PR；三份测试把 `setEnabled(true/false)` 换为 `setEffect(nativeCurl/slide)`，不改生产翻页代码。CI 同命令 `dart analyze --no-fatal-warnings lib integration_test` 已退出 0（0 error，4 处既有 warning 及 info 保留）；`reader_curl_and_accent_test.dart` 3 项通过。修复推送后已单独触发 iOS 验收 Run `48332775807`，目标修复提交 `20d6d2acad32aefce791bbddf5d2cdad9027dbe2`；原生验收仍在运行，不冒称已通过或实体 iOS 验收。
