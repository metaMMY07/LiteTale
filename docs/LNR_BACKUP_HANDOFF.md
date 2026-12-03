# LiteTale 本机数据快照交接

## 范围与接口

本功能按 `build/references/LightNovelReader` 的 `1.1.0` 标签 `ExportDataWork` 参考可选导出域，但格式独立：`.litetale` 是 UTF-8 JSON，`format` 为 `litetale`、`version` 为 `1`。它不是 ZIP 中的 `data.json`，不兼容也不冒充 LightNovelReader 的 `.lnr`；导入 `.lnr` 或其他 schema 会明确拒绝。

快照只处理 LiteTale 当前设备的本机收藏、阅读记录与统计、allowlist 设置。文库8云书架留在原服务器，不复制成跨源书架，也不写服务器。快照不包含 cookies、Refresh/Access Token、密码、下载文件、`api_host` 或 `active_source`。实现没有打开账号/session 数据库。

- Rust FRB：`exportSnapshot(includeBookshelves, includeReading, includeSettings)` 返回 JSON 字符串；`inspectSnapshot(json)` 只验证并返回摘要；`importSnapshot(json, overwrite)` 校验后执行导入并返回摘要 JSON。
- Dart：`DataSnapshotService.build(...)` 生成并附带可移植媒体，返回 `SnapshotDocument`；`parse(String)` 验证文件；`restore(document, overwrite: ...)` 再校验、准备媒体后调用 Rust 导入。Rust read/write/inspect 回调可注入测试，不要求测试初始化真实 Rust 数据库。
- 文件选择/保存 UI 在 `DataSettingsPage`。Android 保存选择器由原生 `ACTION_CREATE_DOCUMENT` 处理。

## v1 结构与校验

根对象仅允许 `format`、`version`、`createdAt` 与可选 `bookshelves`、`reading`、`settings`。`createdAt` 是 RFC3339；至少要有一个数据域，未知根字段会拒绝。未选中的域不出现。

- `bookshelves.properties` 仅允许 `litetale.lns.local_shelf`、`litetale.lns.search_history`、`litetale.lnovel.local_shelf`、`litetale.lnovel.search_history`。值是 JSON 数组字符串；收藏项是本机书籍 id/title 等字段，搜索项是 key/type/time。LNS 和 LNovel 收藏各自按来源前缀校验，不接受混入其他书源。
- `reading.history` 保存 `reading_history` 的 11 个 snake_case 字段，保留原始 `novel_id`；数字 id 是文库8，`lns:<数字>` 是 LightNovelShelf，`lnv:<数字>` 是 LNovel。记录上限 100,000。`reading.statistics` 是 `{ "version": 1, "events": [...] }`，最多 100,000 行、16 MiB；每个事件仅允许 `id/sessionId/bookId/source/title/kind/occurredAt/seconds`。`source` 必须与 `bookId` 的来源匹配；session id 是 `<sessionId>:session` 且 `seconds=0`；duration id 是 `<sessionId>:yyyyMMdd:HH`，时间必须落在该本地小时的整点，`seconds` 为 1–86,400。`occurredAt` 仅接受无 `Z` 或 offset 的本地 ISO 墙钟时间，可带 1–6 位小数。标题最多 1,024 个 UTF-16 code unit；Rust 对 id/sessionId/bookId 的边界按 UTF-8 字节长度检查，分别为 512/512/2,048。
- `settings.properties` 只接受以下显式键：排版 `font_size`、`line_height`、`paragraph_spacing`、`top_bar_height`、`bottom_bar_height`、`left_padding`、`right_padding`；阅读器 `reader_type`、`reader_page_curl_v1`；主题 `reader_theme_mode`、`reader_{light,dark}_{background,text}_color`、`app_accent_v1`；屏幕与音量 `_screenUpOnReadingProperty`、`_screenUpOnScrollProperty`、`_volumeControlProperty`；以及 `litetale.settings_v1`、`litetale.font_settings_v1`、`reader_background_v1`。其他 properties 内容不会序列化。
- `litetale.settings_v1` 当前字段为 `version`、`autoUpdate`、`updateChannel`（`stable|preview`）、`hanVariant`（`system|zh-CN|zh-TW|zh-HK|ja-JP|ko-KR`）、`logLevel`（`off|error|info|debug`）、`blackTheme`、`tapToTurn`、`boundaryChapters`、`preventBack`。当前没有持久化应用语言字段；系统“应用语言”选择不在此快照内，不能把它描述为可移植设置。
- `litetale.font_settings_v1` 记录 `app`/`reader` 字体的 name、SHA-256 digest 和 `ttf|otf` extension。`reader_background_v1` 记录 version、enabled、builtin、0–1 opacity 和安全文件名引用。
- `settings.media.files` 保存 base64。字体名为 `<sha256>.ttf|otf`，每份最多 64 MiB；纸张文件只使用 `light_reader_background.png` / `dark_reader_background.png` 两个媒体名，每份最多 20 MiB、最多 24 MP。Flutter 校验字体内容摘要、图片签名和完整 codec 解码；纸张字节可为 PNG/JPEG，导入时按内容 SHA-256 写到 `snapshot_<sha256>.png`，后缀不代表转码。SVG、GIF、WebP 不支持；媒体字节不转码，也不承诺其他查看器如何解释 ICC/EXIF 等元数据。

整个 JSON 最大 256 MiB。Rust 会拒绝未知域、字段、属性键、坏类型和书源前缀；Rust parse 会解码 base64、校验字体摘要/头部、完整解码 PNG/JPEG，并核对所选字体与纸张引用。Dart 在写 DB 前还会做完整字体表校验及 Flutter 图片 codec 解码。纸张摘要文件名必须与媒体内容 SHA-256 一致。

## 合并、覆盖与数据库保护

默认合并时，设置按键覆盖；收藏按 id 去重，保留已有顺序并以导入行更新重复书籍元数据，新书追加在末尾；搜索按 `(type,key)` 元组去重，保留同一键中较新的时间并按时间倒序；阅读记录按 `novel_id` 取 `last_read_at` 较新的值；统计按 id 去重，duration 对同一小时桶保留累计秒数较大的值，session 保留 `occurredAt` 较新的整行。

`overwrite: true` 仅作用于快照包含的域：bookshelves 域先删除四个本机收藏/搜索键，再写入快照中存在的键；reading 域清空当前 `active.db` 全部来源的本机阅读历史并替换统计 key；settings 域清空设置 allowlist，再写快照设置和显式缺省值。显式 reset 值包括排版 18/1.3/24/56/56/16/16、accent `system`、`ReaderType.normal`、卷页/音量/阅读常亮为 false、滚动常亮为 true、字体选择为空、纸张 enabled=true/builtin=false/opacity=0.1 且无纸张引用。缺少颜色/主题偏好、`litetale.settings_v1` 等键时由对应 Cubit/Preferences 使用应用缺省值。cookies、tokens、下载和 allowlist 外的属性不受影响。

导入从已初始化数据库连接取得 `active.db`/`properties.db` 路径，使用绑定值 ATTACH 固定属性库别名；JSON 不能指定路径或 SQL。两库在单个 SQLite 事务中提交，先取得双方数据库锁；为保证 attached-database 回滚事务语义，遇到 WAL/OFF/MEMORY journal mode 会明确拒绝导入，不会悄悄改数据库模式。媒体先写入新的摘要路径，再执行数据库事务；数据库失败会回滚两库，已落盘的新摘要文件可能成为未引用文件。旧字体和旧纸张不会被覆盖或删除，快照逻辑不删除文件。

## 限制

- build 时若所选字体文件在本机缺失，会清空该作用域选择并加 warning；parse/restore 对外来快照严格要求被选字体的媒体存在且 SHA 与文件名一致，否则拒绝，不会覆盖现有选择。
- Rust 检查字体媒体的 SHA、TTF/OTF 签名和大小；更完整的字体表结构校验由 Dart importer 执行。经应用恢复流程导入时，两层校验都会运行。
- 当前没有持久化应用语言字段，`hanVariant` 会随快照导入；系统“应用语言”选择不在此快照内。

## 验证记录

定向 Flutter 服务测试命令：

```powershell
$env:PUB_CACHE = 'D:\CodexToolchains\pub-cache'
D:\CodexToolchains\flutter-3.29.3\flutter\bin\flutter.bat test test/data_snapshot_test.dart
D:\CodexToolchains\flutter-3.29.3\flutter\bin\flutter.bat analyze lib/settings/data_snapshot.dart test/data_snapshot_test.dart
```

Rust 定向测试命令（Windows PowerShell）：

```powershell
$env:CARGO_HOME = 'D:\CodexToolchains\cargo'
$env:RUSTUP_HOME = 'D:\CodexToolchains\rustup'
$env:RUSTUP_TOOLCHAIN = 'stable-x86_64-pc-windows-msvc'
$env:CARGO_TARGET_DIR = 'D:\CodexToolchains\target'
Import-Module 'D:\CodexToolchains\VS2022BuildTools\Common7\Tools\Microsoft.VisualStudio.DevShell.dll'
Enter-VsDevShell -VsInstallPath 'D:\CodexToolchains\VS2022BuildTools' -SkipAutomaticLocation -DevCmdArguments '-arch=x64 -host_arch=x64'
& 'D:\CodexToolchains\cargo\bin\cargo.exe' test api::backup::tests --lib
```

本次 Rust 结果：9 passed、0 failed（含原有 8 项及新增回归：媒体摘要/完整图片校验、收藏顺序与搜索 tuple 去重、session 按较新 occurredAt 合并，以及双文件临时 SQLite 上的跨书源 partial-reading overwrite）。新用例用两条旧 history（LNS 与 LNovel）导入仅含一条 LNS history 的 reading-only 快照，验证所有旧 history 被替换、导入行保留；settings、两个本地源的四个书架/搜索属性、`api_host`、`active_source` 与 token 哨兵属性均保留。完整命令输出：`D:\Projects\LiteTale\build\settings-backup-scope-tests.log`。

Dart 本次由主线程组合运行 5 个测试文件，28 项全部通过；其中 `test/data_snapshot_test.dart` 的 8 项全部通过，包含新增的纸张引用缺失/摘要不符及损坏 PNG 回归测试。完整日志：`build/settings-final-tests.log`。当前 `DataSettingsPage` 仅在导出选择 reading 或导入文档含 reading 域时才持久化统计。本次 agent 未运行 analyze 或构建 APK；最终 analyze、APK 和视觉验收由主线程处理。
