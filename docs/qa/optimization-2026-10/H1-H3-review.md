# H1/H3 只读复核

日期：2026-10-13  
工程：`D:/Projects/LiteTale`  
范围：`lib/services/reading_progress.dart`、`lib/services/reader_position.dart`、`lib/pages/novel/reader_cubit.dart`、`lib/pages/novel/html_reader_cubit.dart`、`lib/widgets/reading_progress_scope.dart`、`test/reading_progress_queue_test.dart`、`test/html_reader_requests_test.dart`。本次没有改动这些实现或测试文件。

## 发现

### H1-1：ReaderCubit 旧会话的读取失败仍可覆盖当前状态

`lib/pages/novel/reader_cubit.dart:104-112` 在请求开始时捕获 `session`，成功返回时检查账号代数；但 `:165-167` 的异常分支只检查 `isClosed` 和请求序号，没有复核代数。

触发：打开章节后，`_read` 仍在等待时，从其他入口切换/更新该书源账号，使 `readerSessionGeneration(aid)` 改变；旧 `_read` 随后以超时或断连失败，期间没有新的 ReaderCubit 请求递增 `_request`。异常分支会把旧会话的原始错误 emit 成 `ReaderError`，没有走账号变化处理。若新账号状态已经生效，这就是过期错误覆盖当前阅读状态。成功返回分支有代数保护；`HtmlReaderCubit` 的 `current()` 也会在 catch 路径检查代数，ReaderCubit 的失败分支行为不一致。

建议：将 `session` 与 `targetAid` 提升到 try 外可用，并在 catch 中先执行 close/request 检查，再复核 `_session(targetAid) == session`；代数已变化时发出与成功路径一致的账号变化错误或忽略旧异常。为该路径补一个可控 Completer 的 ReaderCubit 测试：开始读取、切换代数、完成 `completeError`，确认通用旧错误不会覆盖账号变化状态。`reloadCurrentPage` 的 catch (`:235-237`) 也只检查 close/request；若未来/异常状态触发其 `_read` 回退分支，同样应复核代数。

## 已检查、未确认缺陷的行为

- `ReadingProgressQueue` 按 `bookId` 合并，并串行 drain；旧写入结束后才处理更新位置，避免并发写入让旧进度最后落盘。失败快照只有在没有更新 pending 时才进入 retry；显式 flush 会重试。`flushBounded` 超时不会启动第二个 writer，实际 drain 仍在后台运行。这些语义与对应测试一致。
- `ReaderPosition` 的文字偏移沿用 Dart `String.length`（UTF-16 code unit）单位，图片按序号锚定；在内容不变、分页边界改变时，当前测试覆盖文本页和插图页往返映射。没有发现此条件下的锚点漂移反例。内容本身增删或选中的图片在正文中插入/删除时，仅保存偏移/序号无法保持原内容身份，当前行为退化到同偏移/同序号或末页；这属于锚点模型限制，未作为已证缺陷。
- 队列的 `isValid` 在 enqueue 和从 pending 取出后、调用 writer 前检查；writer 一旦开始，账号变化不能撤销正在进行的 `updateHistory`。Rust 历史写入是本地、按 `novel_id` upsert（`rust/src/api/wenku8.rs` 的 `update_history`），目前不是账号维度数据。因此没有证据把这点定为跨账号数据泄漏；若产品要求同一书源同一书籍的历史按账号隔离，需由主代理确认存储语义，并为提交边界增加代数保护/作用域键。
- Scope 在后台和 dispose 时请求最多 2 秒的 bounded flush。超时会保留在途 writer 以维持顺序；进程强杀仍可能丢失未完成写入。这是有界等待的生命周期风险，没有设备强杀测试。

## 验证与未测

- `D:\CodexToolchains\flutter-3.29.3\flutter\bin\flutter.bat test --no-pub test/reading_progress_queue_test.dart`：通过，6 项。
- 合并运行 `...flutter.bat test --no-pub test/reading_progress_queue_test.dart test/html_reader_requests_test.dart`：queue 的 6 项实际通过；整条命令因测试加载时 `lib/sources/rules/rule_source_definition.dart:372` 引用了缺失的 `_canonicalJson` 而失败，`html_reader_requests_test.dart` 未能执行。该 source registry 正在由其他工作修改，依主任务要求不将其记作 H1/H3 缺陷。
- 首次非 `--no-pub` 测试在依赖更新阶段因 Pub Cache 临时目录跨盘 rename（OS error 17）失败；普通 `flutter` 命令也不在当前进程 PATH 中，以上使用项目工具链绝对路径重试。
- 未运行全量 Flutter suite、物理设备/前后台强杀测试、在线站点测试；也未能用当前编译状态执行 HTML reader 请求用例或 ReaderCubit 账号切换失败用例。没有将这些未测写成通过。

## 桥复核

- 实际改动：只新增本审查报告；未修改 H1/H3 指定代码、测试、Dart 生成文件或其他产品文件。
- 检查结果：queue 定向测试 6/6 通过；只读检查 H1/H3 指定源文件、测试、`AGENTS.md`、`docs/OPTIMIZATION_HANDOFF_2026-10-13.md` 和 `docs/API_STABILITY_REVIEW_0.1.17.md`。
- 失败/未测：HTML reader 请求测试受 source registry 未完成修改中的 `_canonicalJson` 编译错误阻断；ReaderCubit stale-error 触发未运行测试；没有做真机生命周期验证。
- 风险/主代理需复核项：修复 ReaderCubit `loadChapter` 和回退读取异常分支的 session 校验；确认本地阅读历史是否刻意跨账号共享。若共享，writer 已启动后的代数变化不构成账户数据串写；若要账号隔离，当前 `bookId` 队列键和 Rust 历史主键都不足以表达该作用域。账号事件发生在本地 upsert 进行中时的提交边界也没有可取消保证。
