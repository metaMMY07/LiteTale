# LiteTale 0.0.19-dev.7 性能修复交接

工作目录 `D:\Projects\LiteTale`，分支 `feat/expressive-sources`，版本 `0.0.19-dev.7+26`。本轮承接 dev.6 的全部未提交修改，没有 reset、清理目录、卸载应用、提交或推送。请先看本文件，再看 `EXPRESSIVE_SOURCES_HANDOFF_0.0.19-dev.6.md`；书源与账号隔离规则未改。

## 触发与修改

用户反馈整机操作感觉卡顿，尤其滑动书单和点击封面。Luna 只读诊断见 `DEV6_JANK_REVIEW.md`，主代理逐项复核并实现：

- `lib/pages/home/recommend_page.dart`：推荐区块的多个 `shrinkWrap` 网格改为单一 `CustomScrollView`，分区标题和网格同属一个 viewport。保留区块顺序、间距、刷新、书源和点击路由。100 本书组件测试确认只构建视口附近的卡片，滚动后继续惰性创建。
- `lib/widgets/novel_card_press.dart`：移除 dev.6 对整张卡片/封面的 120 ms 缩放。`Listener` 在触屏当帧显示主题色状态层，松手 90 ms 消退；`InkWell` 继续负责涟漪、点击、滚动取消和语义。`test/novel_card_press_test.dart` 覆盖触屏早于 Flutter 100 ms tap deadline、取消和减少动画。
- `lib/widgets/cached_image.dart`：图片 Provider 使用 Flutter 的 `ImageDecoderCallback`，使 `ResizeImage` 真正限制解码尺寸。网格卡按像素宽度缓存，首帧淡入由 200 ms 缩至 120 ms，减少同时存在的透明度图层；详情小图仍为 200 ms。阅读器插图直接使用原 Provider，继续全尺寸解码。`test/cover_reveal_test.dart` 用 1080 px 测试图片确认 120 px 解码且 120 ms 淡入。

## 已有验证

- 全部 Dart 单元/组件测试：76 通过、2 个可选网络用例跳过；包含新增的滚动惰性创建、解码宽度、按压/取消、搜索与多书源隔离。相关改动的 10 个 Dart 文件定向 analyze 无问题；`git diff --check` 无空白错误。
- Android 15 x86_64 profile 公开书源滚动测试：237 帧记录，build p90 为 1.4 ms、raster p90 为 15.7 ms，详见 `build/press-response/scroll-profile-retry.log`。这份记录生成于最后的 120 ms 淡入调整前，只作候选实现的诊断。软件渲染模拟器的总帧时长中 224/237 帧超过 16 ms；没有可比的 dev.6 同场景 profile 基线，因此**不能据此宣称已达到真机满帧**。数据主要显示 UI 构建耗时较小、Raster 仍需真机关注。
- 先前公开书源、详情和插图 profile 用例已打印 `LNOVEL_PUBLIC_CHAIN_AND_ISOLATION_OK` 与 `All tests passed`，但随后驱动 VM service 断开，进程退出码为 1，见 `build/press-response/device-profile.log`；本轮不会把该次驱动整体标为通过。独立滚动 profile 用例最终通过。
- 最终 arm64-v8a 与 x86_64 release APK 构建成功。校验 `apk-verification.json` 确认版本、同一证书、ZIP 完整性、ABI 与 16 KB 对齐。x86_64 包经 `adb install -r` 原位安装并冷启动；`firstInstallTime` 保持 `2026-09-11 19:23:03`。主代理亲自查看 `release-screen.png`、`release-pressed.png`、`release-detail.png`、`release-scrolled.png`：书单滚动后卡片仍正常布局、按住时出现状态层、松手可进详情。部分公开源封面仍显示破图占位，dev.6 同源截图已有相同现象，本轮未将该源的远端图片问题记为已修复。

## 后续关注

真机上若仍持续掉帧，应以 profile 的 Raster Timeline 优先检查多张封面同时淡入，按相同书单和网络条件做开关对照；目前保留用户要求的封面淡入，没有凭静态代码完全删掉。Luna 报告还指出普通阅读器翻页触发整页重建及历史进度扫描、HTML 阅读器整章构建/定时 `jumpTo`；本版没有冒险改动阅读逻辑，待用对应长章节场景实测再处理。文库8仍需对应账号，模拟器的公开源测试不能代表用户设备的文库8登录状态或所有封面均可用。

## 委派与工作区

Luna 子任务仅做只读性能审查并写入 `docs/DEV6_JANK_REVIEW.md`，主代理完成修复、组件测试、设备测试、视觉验收和发行整合。本轮没有可调用的 `ask_dsh` 工具，未声称 dsh 完成任何产物。源代码和发行物均在 D 盘；C 盘旧任务目录不是工程。

发行文件位于 `artifacts/0.0.19-dev.7/final`，含双架构 APK、完整工作区源码 ZIP、tracked diff、测试摘要、截图与 SHA256 校验和。由于所有 dev.1–dev.7 代码仍未提交，源码 ZIP 是完整交付，单独的 tracked diff 不包含 untracked 新文件。交接 Luna 时保持该工作区与发行目录原样；不要从旧 HEAD 重建并丢掉当前源码。
