# LiteTale 设置移植交付复核

审查范围：`D:\Projects\LiteTale` 当前工作树，重点检查 `lib/settings/` 的持久化、书源隔离、`.litetale` 快照、更新入口和阅读生命周期。此次修正复核只读源码和交接日志，没有运行 Flutter、Rust、APK 构建或设备操作，也没有修改生产代码和既有测试；工作树中的其他 dirty 改动保留。

## 修正复核结论

上次报告的 P1 已消除。现在 Dart 与 Rust 都只接受 HTTPS 的 `wenku8.net` 根域或其子域名根地址，独立镜像域名会在保存前被拒绝；WebView 仍使用 `.wenku8.net` cookie 域，但允许的地址都处于该域内，因此不会再出现“允许输入的 host 与 cookie 域不匹配”。

上次报告的 P2 也已落实。导入确认框按实际包含域明确说明阅读数据会替换全部书源本机记录与统计、书架域会替换轻书架和轻小说百科的本机收藏/搜索记录；`build/settings-backup-scope-tests.log` 记录新增双书源 partial-reading overwrite 测试共 9 passed。除历史候选已关闭外，本次没有发现新的明确发布阻断。父任务提供的全库 144 passed/2 skipped、定向 analyze、Rust 9 passed 和 Android 导出/取消/设置域合并导入/重启验证，本次均只读取记录，未重复执行。

## P1 关闭：镜像 host 与登录 cookie 域已统一

实现证据：

- `lib/services/wenku8_host.dart:1-29` 拒绝 HTTP、独立域名、路径、非 443 端口、用户信息、查询和片段，并把允许的 host 归一化为 `https://<host>`。
- `lib/settings/source_settings_page.dart:41-53,128-140` 在保存前调用相同 Dart 校验并展示支持范围。
- `rust/src/lib.rs:129-170` 在 native 初始化和写入入口再次校验；旧数据库中不支持的值不被删除，启动客户端使用默认端点，只有重新保存支持值才会覆盖属性。
- `rust/src/database/entities/cookie/cookie_store.rs:39-50` 仅将 `wenku8.net` 及其子域映射到原站 cookie 记录；`rust/src/api/wenku8.rs:44-53`、`cf_bookshelf_loader.dart:178-190`、`cf_action_loader.dart:144-155` 的固定原站 cookie 域现在与输入约束一致。
- `test/wenku8_host_test.dart:8-90` 覆盖归一化、独立/伪装域名拒绝、异步保存顺序和写入失败；Rust `api_host_tests` (`rust/src/lib.rs:173-194`) 覆盖同域允许与不安全输入拒绝。

旧数据库值的处理也符合交接要求：`init_api_host()` 对历史不支持值使用默认客户端 host，但不改写 `api_host` 属性；这避免启动时把旧值误当成受信任 cookie 域。当前产品边界是同一登录域的 host 选择，不再宣称支持独立镜像服务。

## P2 关闭：覆盖导入语义已同步到 UI 与 SQLite 测试

实现和验证证据：

- `lib/settings/data_settings_page.dart:125-131` 现在按快照包含域列出全部书源阅读替换、两个本机书架/搜索键域替换和设置替换范围，并明确未包含域、账号、在线书架和下载保留。
- `rust/src/api/backup.rs:387-425` 的实现仍是既定语义：reading 覆盖清空 `active.db` 全部来源历史，bookshelves 覆盖清除四个本机收藏/搜索键；`docs/LNR_BACKUP_HANDOFF.md:30-32` 对此及双库事务边界描述准确。
- `rust/src/api/backup.rs:585-704` 新增真实 SQLite partial-reading overwrite 测试，验证两个旧来源被替换、导入来源写入、未选 settings 属性和账号/active source 等属性保留；日志记录该测试组 9 项全部通过。

## 已核对且未发现阻断的部分

- `lib/settings/settings_preferences.dart` 使用版本化 JSON、allowlist 和串行写入；`InitPage` 在进入首页前等待设置偏好、字体、主题、阅读统计和主要阅读 Cubit。设置页分组和页面入口在 `lib/settings/settings_page.dart`、`lib/pages/home/more_page.dart` 可达。
- `lib/settings/data_snapshot.dart` 对 schema、域、属性键、字体摘要、TTF/OTF 签名、纸张媒体和大小做校验；媒体写入摘要路径，不覆盖或删除旧文件。`rust/src/api/backup.rs:51-84,377-425` 在导入时锁定 active/properties 数据库并以单事务提交，失败会回滚数据库。
- `lib/sources/source_api.dart`、`lib/widgets/source_settings.dart` 和 `lib/sources/shelf_session.dart` 保持当前书源和各源账号分离；`backup.rs` 的源前缀校验覆盖 `lns:`、`lnv:` 和文库8数字 ID。快照范围不含账号/session，符合 `docs/LNR_BACKUP_HANDOFF.md` 的说明。
- `lib/cubits/api_host_cubit.dart:5-45` 通过 `initialized` 等待初始读取，保存前再次归一化并在失败时保留可用状态；旧不支持值的默认回退与 native 逻辑一致。`lib/pages/update_cubit.dart` 的 GitHub 仓库、HTTPS、版本和 stable/preview 过滤逻辑与设置页的手动检查入口相连；`lib/widgets/update_checker.dart` 在登录/首页启动路径挂载，未发现入口缺失。
- `lib/settings/reading_statistics.dart`、`lib/settings/reading_session_scope.dart`、`lib/pages/novel/reader_page.dart` 和 `html_reader_page.dart` 只在 reader route 处于前台且活跃时累计阅读会话，弹层/后台暂停，未发现与本次设置移植冲突的生命周期错误。
- 参考审查和交接文档对当前边界的描述一致：没有 `.lnr` 兼容、上游账号/翻译服务或云端统计；应用语言持久化也没有伪装成已实现功能。`hanVariant` 属于阅读设置，系统应用语言选择不在快照中。

## 交付边界

当前 `.litetale` 仍不携带账号/session、`api_host` 和 `active_source`；`.lnr` 兼容、上游平台账号/翻译服务和云端统计仍未实现，现有文档已按未实现边界描述。基于本次源码和日志复核，没有待处理的明确设置移植阻断；后续若要支持独立镜像域名，需要单独的账号/cookie 适配设计，不能仅放宽 host 正则。

