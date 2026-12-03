# LiteTale 0.1.10 设置移植交接

主工程 `D:/Projects/LiteTale`，分支 `feat/expressive-sources`，版本 `0.1.10+45`。接手先看 `git status`、[本地发布记录](releases/0.1.10.md) 和 [设备验收](qa/0.1.10/device-checks.md)。工作树含大量先前版本的未提交工作，禁止重置、批量删除或把所有差异归到本次设置移植。

## 用户方向

直接移植 LightNovelReader 的设置界面和操作逻辑；截图布局对应固定上游 1.1.0，参考位置见 `LNR_SETTINGS_REFERENCE_REVIEW.md`。本次适配 LiteTale 自身的书源/数据库/更新服务。用户最新要求先完成设置；旧字体项目的 bug 尚未描述，下一步收到反馈后再定位，不应自行猜测修复。

## 入口与实现

- `lib/pages/home/more_page.dart` 的“设置”入口；`lib/pages/home/settings_page.dart` 只转导出，实际文件位于 `lib/settings/`。
- `settings_page.dart`、`settings_widgets.dart`：更新/显示/数据/关于分组和公共条目，所有独立页面用既有 `HorizontalCoverPageRoute`。`settingsSurfaceLayer` 对旧系统动态色板缺失 M3 surface 角色时补层次，避免卡片/热图融入背景；手机适配、平板内容最大 760 dp。
- `settings_preferences.dart`：版本化 `litetale.settings_v1`，串行写入后才 emit；更新渠道、地区字形、日志、纯黑、点击翻页、边界章节和防误返。`settings_theme.dart` 给全局文本设置 locale 和纯黑主题。地区字形与正文简繁转换是不同功能。
- `theme_paper_page.dart`、`reader_settings_page.dart`：主题、纸张、文字、原字体管理入口；原有 Cubit 持久化键继续使用。滑条在拖动中更新局部显示，结束才存储。
- `reading_statistics.dart`、`reading_session_scope.dart`、`reading_statistics_page.dart`：真实前台阅读，正文加载和路由/弹层/生命周期/空闲守卫；各源单独查看。分页与 HTML 阅读器接入 Scope，音量/辅助交互续活跃。不要从旧进度构造历史时长。
- `data_snapshot.dart`、`data_settings_page.dart`、`rust/src/api/backup.rs`：自有版本化 `.litetale` JSON、三类可选数据、媒体内容摘要、安全校验、合并与覆盖、两库事务。FRB 生成文件已更新，接口签名未在最后修正中改变。
- `settings_platform.dart`、Android `SettingsDocumentChannel.kt`：实际 SAF 保存、SDK 与系统应用语言入口；manifest 的 localeConfig 目前仅中文资源。快照专用 MIME 为 `application/vnd.litetale.snapshot`，避免 Android 自动追加 `.json`。
- `source_settings_page.dart`、`services/wenku8_host.dart`、`ApiHostCubit`、Rust `normalize_api_host`：只保存同一 `wenku8.net` 登录域内的 HTTPS 根地址；原生和 Dart 双重检查。旧不支持的属性保留在 DB，但客户端启动使用默认站。若以后支持独立镜像，必须先设计账号 cookie 适配，不能只放宽域名校验。
- `app_logs.dart`、`logs_page.dart`：只记录编写好的操作摘要，不输出账号、headers、token、原始异常或正文；限制行数/文件大小。
- `UpdateCubit` / `UpdateChecker`：项目自有 GitHub 正式/预览渠道，真实 SemVer、失败/未发布状态和重试；关闭自动检查不影响手动检查。

## 保持不变的约定

一次使用一个书源，各源账号/收藏/搜索/历史分别保存。阅读测量和绘制必须使用相同尺寸、字体、locale、缩放和粗体；加密章节 `chapterFont` 优先于用户字体。平板双页、旋转正文锚点、纸张曲面和系统栏生命周期继续沿用。阅读不新增页码、时间、电量或进度页脚；全屏转场不恢复旧淡入或缩放。

快照不含账号/session、镜像或当前来源、离线下载和文库8云书架；`.lnr` 不兼容。覆盖 reading 类别会替换全部书源本机历史；未选的类别保留，提示与真实 SQLite 双源测试均明确此行为。媒体先写新摘要文件再提交数据库；失败可能留下未引用副本，禁止批量删除或覆盖旧文件。

## 验证与产物

最终 APK 在 `build/releases/0.1.10/`，该目录保存签名/对齐验证 JSON 与 SHA256SUMS。构建使用 `tools/build_android.ps1 -Version 0.1.10 -BuildNumber 45`；Android SDK 在 `D:/Codex-Migrated/Android/Sdk`。

| 证据 | 结果 / 路径 |
| --- | --- |
| 完整 Flutter 单元/Widget | 144 passed，2 optional skipped；`build/settings-complete-tests.log` |
| 快照/统计/偏好/更新/布局定向 | 28 passed；`build/settings-final-tests.log` |
| 最后 host/布局修正 | 8 passed；`build/settings-delivery-regression-tests.log` |
| 设置与阅读静态分析 | `build/settings-final-analyze.log`、`settings-delivery-regression-analyze.log`，No issues found |
| Rust 快照 | 9 passed；`build/settings-backup-scope-tests.log` |
| 原生 host | 1 passed；`build/settings-mirror-native-tests.log` |
| 构建 | `build/settings-final-apk.log`；最后图表宽度修正后的最终包为 `build/settings-final-chart-apk.log` |
| 正式 APK UI/文件选择器 | `docs/qa/0.1.10/` 与 `tools/qa_settings_android.py` |

详细专项交接：`LNR_BACKUP_HANDOFF.md`、`LNR_STATS_HANDOFF.md`、`LNR_UPDATE_SETTINGS_REVIEW.md`、`LNR_SETTINGS_LAYOUT_REVIEW.md`。`LNR_SETTINGS_DELIVERY_REVIEW.md` 已复核关闭 P1/P2；最终安装、截图和性能边界由主线程负责。中途截图是调试证据，尤其 `22-settings-final-light.png` 为返回转场中间帧，不能作为最终界面图。

这次没有更改已有账号会话、公开发布、创建 PR 或提交。用户尚未描述的字体 bug 继续留作下一项工作。

## Luna 最终交接核对记录

2026-10-02 只读核对：两个 APK 的实算 SHA-256、文件字节数、`apk-verification.json`、`SHA256SUMS.txt` 与 `docs/qa/0.1.10/device-checks.md` 一致；ARM64 为 `a4ac1c6b9a5607927e410777a6fc3bcf2d67ab48905e7a326ff1401faaa8c1e8`（2045），x86_64 为 `6d8ff1eb2986e69ecae2f9e18d0c06a671f42585b8e1c279903130b0da075560`（4045）。三个交接/发布/设备文档及交接列出的关键日志均存在，版本为 `0.1.10+45`；历史字体 bug 仍明确等待用户描述。本次仅做文件存在性、内容与哈希核对，未运行测试、构建或设备验收。
