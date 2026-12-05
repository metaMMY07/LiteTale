# LiteTale 阅读统计交接

阅读统计保存在本机 Rust property key `litetale.reading_statistics_v1`。现有用户启动后看到空统计；模块不会从历史页码推测阅读时长，也不会把统计发送到网络。

## 接入方式

在应用级 BlocProvider 中创建一次 Cubit，并在页面树可用前初始化：

```dart
BlocProvider<ReadingStatisticsCubit>(
  create: (_) => ReadingStatisticsCubit()..initialize(),
  child: const LiteTaleApp(),
)
```

设置页可以通过应用已有的横向页面路由打开统计页：

```dart
Navigator.of(context).push<void>(
  HorizontalCoverPageRoute<void>(
    builder: (_) => const ReadingStatisticsPage(),
  ),
);
```

在实际阅读正文外包裹 `ReadingSessionScope`。正文还在加载时传 `isReading: false`；阅读器自身需要暂停计时的弹层可传 `active: false`。指针交互会自动续活跃状态；翻页键、音量键和辅助功能输入应在处理后调用 `ReadingSessionScope.recordActivity(context)`：

```dart
ReadingSessionScope(
  bookId: bookId,
  title: bookTitle,
  isReading: chapterContentLoaded,
  active: !readerOverlayOpen,
  child: existingReaderBody,
)
```

Scope 只在应用 resumed、阅读页为顶层路由且内容可读时计时。它每 500 毫秒检查路由是否仍在顶层，每 30 秒把累计时间写入本机存储；离开阅读、进入后台或长期无操作时会结束当前会话，返回前台或重新显示阅读页时开始新会话。默认 5 分钟没有交互会暂停，用户交互可恢复计时。

备份模块可使用：

```dart
final snapshot = context.read<ReadingStatisticsCubit>().snapshot(
  source: SourceId.lightNovelShelf,
);
final json = context.read<ReadingStatisticsCubit>().exportJson();
await context.read<ReadingStatisticsCubit>().importJsonMerge(json);
```

`snapshot()` 可按 `SourceId` 筛选，提供累计秒数、会话数、活跃天数、每日/每小时/每本书分布和书名。统计页默认筛选创建时的当前来源，并允许切换来源；不同来源不会合并到同一视图。

## 存储格式和合并规则

单键 JSON 使用 `{ "version": 1, "events": [...] }`。事件包含 `id`、`sessionId`、`bookId`、`source`、`title`、`kind`、`occurredAt` 和 `seconds`。时间写成本地 ISO-8601 墙钟值，不带时区偏移。`source` 必须与 `sourceOf(bookId).name` 一致。

`kind: "session"` 的稳定 ID 是 `<sessionId>:session`，`seconds` 必须为零；它代表一次实际前台阅读会话。`kind: "duration"` 的 ID 是 `<sessionId>:<yyyyMMdd>:<HH>`，`occurredAt` 是对应本地小时的起点，`seconds` 是该会话在此小时的单调累计值。合并相同的时长 ID 时保留较大的 `seconds`，所以重复导入不会重复增加时间；会话 ID 按唯一值去重。

导入和读取会校验事件类型、书籍来源、时间、稳定 ID 和字段长度；事件上限为 100,000，JSON 上限为 16 MiB。损坏的本机 JSON 不会阻止启动，会显示空统计和读取提示。统计源不包含远程遥测接口。

## 验收记录

在 `D:\Projects\LiteTale` 使用 Flutter `D:\CodexToolchains\flutter-3.29.3\flutter\bin\flutter.bat`、`PUB_CACHE=D:/CodexToolchains/pub-cache` 验证：

- `flutter test test/reading_statistics_test.dart`：7 项测试全部通过。覆盖空态、持久化串行、跨本地日/小时切片、单会话重复累计、来源隔离、重启恢复、最大秒数合并与重复导入去重、坏 JSON 容错，以及正文延迟加载、路由覆盖和后台暂停。
- `flutter analyze lib/settings/reading_statistics.dart lib/settings/reading_session_scope.dart lib/settings/reading_statistics_page.dart test/reading_statistics_test.dart`：`No issues found!`。

统计页的视觉验收由主代理完成；以上记录仅说明测试与静态分析结果。
