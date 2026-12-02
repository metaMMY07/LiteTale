# LiteTale 请求取消、耗时拆分与详情缓存优化方案

日期：2026-10-28。状态：调研与实施设计，尚未实现。

本轮只研究用户指定的三项：过期请求取消、分阶段耗时测量、详情缓存容量。没有修改产品功能、依赖、平台配置或版本号，没有重新打包。新增的离线特征测试仅放在 `build/qa/`，用于核实当前行为，不代表拟议功能已经实现。

## 1. 建议先后顺序

1. **先补最小测量**，得到当前排队、网络、解析、页面就绪的基线。
2. **优先完成幻梦请求生命周期**，包括排队移除、在途终止、共享请求订阅者隔离。保留当前限速、同源限制和超时预算。
3. **把详情与目录改成一次结果交付**，消除依赖全局缓存传递目录的隐含耦合。
4. **再实施按权重限制的详情缓存**，同时检查轻书架内层持有者；先试验容量，随后以设备内存和命中率确定值。

不建议这轮同时增加幻梦预加载、扩大并发、升级网络框架或重写所有书源。当前没有幻梦预加载；失效的交互请求本身就可能占用它的串行队列。

以上顺序是依赖关系：测量用于判断收益；原子交付用于避免缓存限额反过来增加请求。

## 2. 核实过的当前实现

| 环节 | 源码依据 | 当前行为与结论 |
| --- | --- | --- |
| 幻梦 HTTP 队列 | `lib/services/huanmeng_http_transport.dart:31` | `_tail` 串接；相同 URI 共享同一个 Future；最多 16 个不同 URI 的待完成任务；请求启动间隔 350 ms；每项从入队起算 9 秒。 |
| 排队超时 | 同文件 `:54` | 出队前、等待间隔后检查剩余时间。已经超预算的任务不会再发请求，不能描述为“16 个请求必然等待 144 秒”。 |
| 业务总预算 | `lib/sources/huanmeng_source.dart:26,394,435,529` | 单次 `_read` 默认 10 秒、详情等复合操作 30 秒；详情先请求详情再请求目录；目录最多 3 页、10000 章。传输层 9 秒通常更早到期。 |
| 实际网络清理 | `lib/sources/rules/scoped_rule_transport.dart:23` | 每次 `get` 独立创建 HttpClient；现有传输超时会 `close(force: true)`，finally 也会关闭。不是完全没有超时回收。 |
| UI 结果过期 | `lib/pages/search_page.dart:43`、`lib/pages/novel/reader_cubit.dart:145`、`lib/pages/novel/novel_info_cubit.dart` | 搜索序号、章节序号、关闭和会话检查可以阻止过期内容覆盖界面；这些检查尚未完整传到幻梦队列/连接。 |
| 正文入口 | `lib/sources/source_api.dart:448` | `isCurrent` 入口检查存在，但继续传给 adapter 的只有文库8分支；幻梦调用仍是 `chapter(aid,cid)`。 |
| 搜索请求前置工作 | `lib/sources/source_api.dart:488` | 第一页先经过共享 `_writes` 串行队列保存搜索历史，再调用书源。只测 HTTP 会漏掉这段等待。 |
| 详情页结果交付 | `lib/sources/source_api.dart:414,427` | `novelInfo` 加载完整详情并写外层缓存；随后 `novelReader` 对非文库8主要从缓存取目录，未命中会再次调用 detail。 |
| 外层详情缓存 | `lib/sources/source_api.dart:366` | 最多 32 本；普通 Map 按插入顺序淘汰。读取和已有键赋值不提升顺序，不能称为真正的 LRU；没有大小权重。 |
| 已有可复用缓存算法 | `lib/services/read_result_cache.dart:6` | 已有权重上限、条数上限、LRU、TTL、共享加载、清空代次防迟到回填及测试。它的共享 Future 尚不提供独立订阅者取消。 |
| 文库8内部缓存 | `lib/services/wenku8_read_repository.dart:19` | 详情 20 条/2000000 权重/5 分钟；正文 12 条/4000000 权重/30 分钟；已有会话隔离。权重是估算而非精确堆大小。 |
| 轻书架内部缓存 | `lib/sources/light_novel_shelf_source.dart:141,269` | `_details` 另存完整详情，未见容量淘汰；账号失效时清空。正文需要用目录把章节 ID 转成一基的 SortNum，不能直接删掉这份依赖。 |
| 已有分页缓存 | `lib/services/reader_pagination_cache.dart:65` | 已有独立的 3 项/1000000 code units 上限。这轮不调整其容量或字体/排版算法。 |

### 2.1 三个容易被简单方案遗漏的问题

**超时不等于取消。** 外层 Future 超时可以先结束等待，而被包装的 Future 仍继续运行。现有传输自身有超时关闭，因此准确问题是“页面失去兴趣或较短业务期限结束时，尚不能主动贯穿到传输”，不是“所有请求永远悬挂”。Dart 明确区分两者：[Future.timeout](https://api.dart.dev/dart-async/Future/timeout.html)。

**缓存不能承担结果交接职责。** 大目录若因为超限不入缓存，`novelInfo → novelReader` 会变成两次完整详情请求。正常条数淘汰发生在这两次调用之间也有同样问题。缓存禁用时功能和请求次数都应依然正确。

**多份引用不等于多份对象，但会延长存活。** 外层缓存、书源内层缓存、详情页面和阅读器可能指向同一套目录。只从一个 Map 删除不会保证回收；把各层“估算字节”直接相加也可能重复计算。文库8内层 TTL 到期，不意味着外层持有的目录立即释放。

## 3. 本轮验证与证据边界

环境：本机 Flutter 3.29.3 / Dart 3.7.2；`pubspec.lock` 中 http 1.4.0、async 2.12.0。关键 Dart API 同时核对了本机 SDK 源码，未按最新在线 API 擅自升级工程。

本轮执行了 **20 项离线检查，全部通过**：新增研究特征检查 3 项，加已有幻梦传输测试 5 项、缓存测试 12 项。新增检查核实：

1. 相同 URI 仍合并；调用方忽略旧结果不会移除传输排队项，后面的最新项仍排在旧项后。
2. Source 层操作超时后，注入的未完成传输 Future 还能继续完成。这验证取消信号缺口；它不是实际 socket 泄漏实验。
3. 真实 `source_api` 的详情缓存命中不提升淘汰顺序；缓存淘汰后，取目录会重新调用 detail。

证据文件：

- `build/qa/request-lifecycle-research-2026-10-28/characterization_test.dart`
- `build/qa/request-lifecycle-research-2026-10-28/test-output.txt`
- `build/qa/request-lifecycle-research-2026-10-28/source-manifest.json`：本轮关键源码 SHA-256。

复现命令，在 `D:/Projects/LiteTale` 下执行：

```powershell
& 'D:/CodexToolchains/flutter-3.29.3/flutter/bin/flutter.bat' test --no-pub build/qa/request-lifecycle-research-2026-10-28/characterization_test.dart test/huanmeng_http_transport_test.dart test/read_result_cache_test.dart --reporter expanded
```

没有请求外部书源，没有本轮 iPhone/iPad/Android 真机延迟或堆快照。不能给出“快了百分之多少”或“节省多少真实内存”的结论。上轮 REA 包分析位于 `build/qa/luna-optimization-audit-2026-10-27/rea-evidence.json`；包结构证据不用于替代请求时序和内存证据。本轮问题直接对应可读源码，重点采用源码和离线行为验证。

## 4. 方案一：取消过期请求

### 4.1 把三个概念分开

| 对象 | 生命周期 | 职责 |
| --- | --- | --- |
| 页面操作 Operation | 一次搜索、一次详情打开、一次换章 | 保存来源/会话快照、总期限、取消原因、操作追踪 ID。 |
| 调用者订阅 Lease | 一个调用方对结果的等待 | 独立完成或取消；释放一次后不再影响其他订阅者。 |
| 共享任务 Job | 一次去重后的 HTTP 请求，或一次共享详情加载 | 持有真实资源、订阅者集合、队列状态及不可延长的任务期限。 |

建议接口语义为 `RequestContext + RequestLease<T>`，是设计名，当前尚不存在：

```text
context = { sourceScope, operationId, deadline, cancellation }
lease   = { result, cancel(reason), released }
job     = { key, state, subscribers, deadline, abortHandle, cleanup }
```

`lease.result` 必须在取消时有明确终态，例如抛出内部 `RequestCancelled`。UI 对自己主动取消的旧操作静默结束；仍在等待的当前操作超时则显示正常超时状态。不能把取消包装成原站故障、登录失效或空正文。

不要仅把共享 Future 换成 `CancelableOperation.value`：官方语义中取消后的 value 可以不再完成，如果上层直接 await，可能产生新的持续加载。即使使用该库，也需要明确的取消结果和底层 onCancel 清理：[CancelableOperation](https://pub.dev/documentation/async/latest/async/CancelableOperation-class.html)。

### 4.2 取消规则与状态机

```mermaid
stateDiagram-v2
    [*] --> Queued
    Queued --> Spacing: 获得队列位置
    Spacing --> Running: 间隔满足且有有效订阅者
    Queued --> Cancelled: 无订阅者或期限已到
    Spacing --> Cancelled: 无订阅者或期限已到
    Running --> Cleaning: 成功、失败、超时或最后订阅者取消
    Cleaning --> Completed: 成功且资源已清理
    Cleaning --> Failed: 失败且资源已清理
    Cleaning --> Cancelled: 取消且资源已清理
```

- 排队任务没有有效订阅者：立即摘除，释放容量，不创建连接，不消耗新的启动间隔。
- 等待 350 ms 间隔时取消：唤醒调度器重新评估，但不能缩短上一次实际请求造成的合法间隔。
- 在途任务只有一个订阅者，且其取消：中止该请求，丢弃后续解析/结果，完成清理后再调度。
- 两个页面共享同任务：A 离开只释放 A；B 仍可正常获得结果。只有最后一个订阅者离开才中止底层任务。
- 已进入 Cleaning 的任务不复活。新订阅不能附着其上；同键的新请求等待旧任务清理完成，再按限速和冷却规则启动。
- 终态和清理必须幂等。旧任务 finally 删除去重项时必须检查对象身份，不能删除后来同键的新任务。

将 `_tail` 链改成可移除节点的显式队列，保留活跃任务间 FIFO，第一阶段不叠加复杂优先级。最新查询替换自己的旧查询，而不是任意抢占其他页面的合法任务。

去重键包含来源/传输策略代次/账号代次及规范化请求参数。完整 URI 只可在内存内部参与精确比较，不进入日志。不同查询、书籍、章节、页码、账号或规则版本不能合并。容量继续限制真实任务数，另给订阅者设置防失控上限；取消项不占 16 项待完成预算。

### 4.3 期限与合并不能互相打架

- 操作总预算从用户开始操作算起，子请求继承剩余预算，不能每页目录重新获得完整 30 秒。
- 独立订阅者有自己的截止点；A 超时不应直接取消仍在等待的 B。
- 共享任务保持创建时的硬上限，新订阅者不能不断续命。后加入的 B 可以只得到任务剩余预算；界面需正确处理这一超时，不自动循环重试。
- 底层任务时限和调用者等待时限分别保存，不能用第一个订阅者的取消 token 充当所有人的 token。
- 时长、间隔和进程内期限统一使用可注入的单调计时来源。现有 DateTime 期限会受系统时钟调整影响。
- HTTP-date 格式的 Retry-After 仍需墙钟解释；收到时换算剩余冷却时间，之后用单调计时执行，且不缩短已经生效的更长冷却。

### 4.4 真实传输如何中止

沿用目前每请求独立 HttpClient 的结构，先接通取消，不同时引入连接池。这样关闭请求所属 client 不会误杀其他任务。

| 阶段 | 动作 |
| --- | --- |
| 尚未调用 getUrl | 不创建 client；立即返回取消。 |
| getUrl/建连期间 | 关闭该请求专属 client，终止可取消的连接任务，并接住晚到异常。 |
| 已得到 request、尚未得到 response | request.abort 加专属 client 的强制关闭，收敛到同一清理路径。 |
| response headers 已到、正在收 body | 取消 body subscription 并关闭专属 client；不能只依赖 request.abort。 |
| body 已收完、准备解析 | 再检查是否仍有订阅者/期限，避免无用解析。 |
| 同步解析正在执行 | Dart 同 isolate 的同步代码不能被页面事件中途抢断；解析前后检查，耗时过大时另行评估分块或 isolate。 |

官方规定 request 的完成 Future 已结束后 abort 不再有效；subscription.cancel 返回清理 Future；强制关闭 client 用于释放其活动连接。[request.abort](https://api.dart.dev/dart-io/HttpClientRequest/abort.html)、[subscription.cancel](https://api.dart.dev/dart-async/StreamSubscription/cancel.html)、[client.close](https://api.dart.dev/dart-io/HttpClient/close.html)。

本机 Dart 3.7.2 的 `_http/http_impl.dart` 中 `_ConnectionTarget.close` 也会取消 pending socket tasks，但不承诺操作系统 DNS 等底层行为全部瞬时结束。因此记录 `cancel_to_cleanup`，不宣称“取消耗时为零”。

**调度完成与等待完成必须分开。** 外层 timeout 不得直接视为物理任务结束并启动下一连接。持有 `cleanup` 终态，在资源释放后交还串行槽；清理异常需有上限和明确故障状态，不能形成永不完成的队列。如果资源无法确认释放，暂时拒绝新出站并记录诊断，不靠无限增加连接绕过。

收到 429 响应头即保存冷却，即使该页随后取消。若取消发生在响应头之前，不能凭空推断其状态；保留已有冷却和正常间隔。取消绝不能清 Cookie、重建来源以重置冷却、切换 host 或触发登录重试。

当前工程锁定 http 1.4.0，官方 changelog 中请求 abort 支持从 1.5.0 加入。首轮可直接利用现有 dart:io 路径，不要把新包 API 当成当前工程已有能力：[http changelog](https://pub.dev/packages/http/changelog)。

### 4.5 需要接入的真实入口

| 入口 | 取消时机 | 注意事项 |
| --- | --- | --- |
| SearchPage | 提交新查询、清空、切源/规则版本变化、dispose | 当前主要是提交式搜索，不能靠“增加输入防抖”替代取消；翻页取消不能丢掉已显示的前几页。 |
| NovelInfoCubit | 新一轮 load、关闭、相关账号/来源配置失效 | 整个详情＋目录使用同一操作上下文；加载历史的可选等待也单独计时。 |
| ReaderCubit / HtmlReaderCubit | 换章、关闭、相关会话失效 | 保留现有 generation 校验作为最后防线；已打开书籍按自身 source ID，不因首页选择改变而误取消。 |
| RecommendCubit/分类排行续页 | 筛选替换、刷新、切源、页面确实离开 | IndexedStack 中页面可能只隐藏不 dispose，需显式可见性生命周期；保留已有列表和滚动位置。 |
| 历史“继续阅读” | 再次选择另一条历史、离开入口 | 现在是直接 await info/volumes 的匿名回调，不能只改 Cubit 而漏掉此入口；也要防重复点击重复导航。 |

先给幻梦提供上下文能力；为 `BookSource`/`HuanmengTransport` 增加可选的能力接口或集中 dispatcher，明确哪些 adapter 支持真实 abort。保留旧方法包装以降低迁移面，更新 mocks。不能在不支持的实现上悄悄宣称已经物理取消。

文库8已有独立浏览器/原生链路、预取退让、会话和限流策略；第一阶段只接统一观测，暂不强行把它并入幻梦队列。哔哩 `_SiteSession` 的取消/有界流读取可参考结构，但其会话是整操作所有，不应照搬为共享任务所有权。

## 5. 方案二：可解释的耗时测量

### 5.1 需要同时观察两条时间线

**用户操作线**：从点击/提交，到目标内容首次可读。**物理请求线**：从入队，到传输、解析与清理完成。用 operation ID、job ID、subscriber ID 关联，不能拿一个共享请求的总时长重复算成多次网络请求。

| 指标 | 起止点/用途 |
| --- | --- |
| `input_to_dispatch` | 点击到书源分发；搜索再拆 `history_queue`、`history_write`，找出 `_writes` 等待。 |
| `cache_lookup` | 查询缓存和代次核验；附 hit/miss/oversize/expired/invalidation。 |
| `queue_wait` | 入队到获得调度位置；不含之后的限速间隔。 |
| `spacing_wait` | 获得位置到允许出站。 |
| `open_url` | 开始 getUrl 到取得 request；只称建连/准备总耗时，不把 DNS、TLS 单项猜出来。 |
| `headers_wait` | request.close 到 response headers；含客户端发送等成本，不称为纯服务器耗时。 |
| `body_read` | headers 到 body 结束，附实际接收的应用层 body bytes。 |
| `utf8_decode` / `json_decode` | 在传输返回 JSON 之前分别测；不能只在 Source 层测。 |
| `envelope_validate` / `model_map` | 验证 API 状态、转换目录和模型；包含详情、每页目录的子 span。 |
| `html_to_text` | 正文/简介 HTML 处理、访问提示检测，和 JSON 解码分开。 |
| `pagination` / `state_commit` | 排版及提交 UI 状态；不把阅读卡顿都归到 API。 |
| `first_readable_frame` | 当前操作的内容状态进入一次绘制后的代理指标；不是图片全部加载完成。 |
| `cancel_to_cleanup` | 取消发出到本地资源清理完成；同时计取消前后收到的 body 字节。 |

网络总时长为 open_url + headers_wait + body_read。对于一条完全串行的成功请求，可用各互斥阶段求和校验；对详情多请求、共享等待、并行本地历史，不可简单求和替代端到端耗时，需看关键路径。所有终态都结束 span；未执行的阶段记缺失，不伪填 0。

body bytes 不是压缩前后都准确的“网络流量”；dart:io 可能解压内容，必须把口径写成应用收到的字节。缓存命中无网络 span，合并等待另记 `join_wait`。

### 5.2 技术选择

- 单调 Stopwatch 做持续时长；可注入时钟便于 fake-time 测试。[Stopwatch](https://api.dart.dev/dart-core/Stopwatch-class.html)
- QA/profile 构建可用 `dart:developer TimelineTask` 关联异步任务，UI、排版和解析的同步小段另标注。并发段用子任务，避免错误嵌套。[TimelineTask](https://api.dart.dev/dart-developer/TimelineTask-class.html)
- 页面就绪另附 FrameTiming 的 build/raster 数据；`addPostFrameCallback` 本身不证明像素已经显示到屏幕，正式感知耗时还需设备录屏或 UI 测试。FrameTiming 回调可能批量送达，不能把“回调收到的时刻”当成实际绘制时刻。[Flutter FrameTiming callback](https://api.flutter.dev/flutter/scheduler/SchedulerBinding/addTimingsCallback.html)
- 第一轮不用接第三方遥测平台。QA 使用有条数和字节双上限的内存环形缓冲，结束后手动导出精简 JSON。日志关闭时接近空操作；不每个 chunk 写磁盘。
- 记录操作种类、书源类型、状态、时长、字节数、目录章数、队列深度、缓存统计；仅用进程内随机 ID 关联书/请求。不记录标题、搜索词、正文、完整 URL/query、Cookie、token、密码或原始响应。

### 5.3 如何判断该优化哪里

| 观测 | 后续决策 |
| --- | --- |
| 旧操作占队列时间高 | 先取消与合并，保持出站限速。 |
| 限速等待占比高但没有废弃请求 | 说明当前策略成本；不能为了漂亮数据无依据放宽频率。 |
| open_url 高 | 再独立评估连接复用；维持同源、账号隔离和逐请求取消能力。 |
| headers_wait 高 | 区分网络与上游问题，不用 UI 动画掩盖。 |
| decode/model_map 占用明显且造成掉帧 | 用设备 profile 判断 isolate/分块收益，同时算传输与对象复制成本。 |
| 网络结束到可读仍慢 | 查排版、字体/图片和 UI；不能继续只加 API 缓存。 |
| 搜索派发前慢 | 检查搜索历史队列；若移动为后台写入，需要保序和退出时保存，作为单独小项实施。 |

### 5.4 基线与验收方法

同版本、同设备、同网络比较：冷启动首次开书、暖缓存重开、快速提交 A/B/C 搜索、快速换章/退出、弱网 body、目录大/小、429、缓存超限。fixture/loopback 可以高频回放；真实书源采用少量间隔请求，遇限流停止。

每组先 5 次预热，受控场景至少 30 次记录中位数和范围；若要稳定报告 p95，扩到至少 100 次并同时给样本数。线上样本不足不硬报可靠尾延迟。取消、超时、429 单列数量和占比，不从成功样本中悄悄删掉失败以制造提速。

目标先定结构性指标：过期队列任务出站数为 0；共享同键出站数为 1；每个 operation/job 恰好一个终态；新操作只等待仍有效的工作、合法间隔或冷却。端到端百分比目标在基线后制定，不能先许诺固定秒数。

## 6. 方案三：详情缓存容量与复用

### 6.1 首先解除缓存和业务交接的耦合

提供一次返回 `SourceBookDetail(info, volumes)` 的统一入口，供详情页、历史继续阅读等使用。即使缓存关闭、条目超限、内存压力导致淘汰，同一操作仍直接持有返回结果，不再请求一次目录。

旧 `novelInfo`、`novelReader` 可暂保留兼容，但主路径不再通过“先 put 再 get”交付同一份结果。文库8仍委托现有 repository，保留 host/session 校验和 TTL；不因为这次改造新增一层长期目录副本。

明确刷新策略：首阶段保留当前“打开详情走正常加载，文库8内部自行缓存；手动刷新遵守原规则”的语义。暂不把所有详情打开改成永远命中外层缓存，也不无依据引入新 TTL。缓存主要服务明确允许复用的后续操作。

### 6.2 双重限制与权重

- 保留条数上限，增加 `maxEstimatedWeight`；任一超限就淘汰最久未使用的可淘汰条目。
- 真正消费详情/目录时提升 LRU；封面绘制的只读 peek 不提升，避免列表反复 build 把无关大目录保活。
- 超大条目正常返回给当前操作，但不留入缓存；不先驱逐其他条目再发现自己放不下。
- 缓存只存完整、验证成功、属于当前来源/账号/资源版本的结果。不存错误通知、残缺目录、已取消操作的迟到结果。
- weight 在写入时算一次，读取不重新遍历大目录；缓存后的列表视为只读。淘汰不得 clear 共享列表，否则当前阅读器的目录也会损坏。

建议估算内容：NovelInfo 的所有字符串与 tags；Volume 的 id/title；Chapter 的 aid/cid/url/title；列表元素槽、对象及缓存节点的保守固定开销。使用 code units × 2 作为字符串载荷的保守口径，结构开销由设备快照校准。重复字符串可先重复计费以保持上限保守，不在第一轮引入全局字符串驻留表。

**不是精确内存统计：** Dart 的对象布局、字符串表示、共享引用、分配器和 native/external 内存都会影响实际占用；JSON 序列化长度也不等于堆保留大小。不要为了估大小再复制整份目录成 JSON。

例如仅用于说明规模：假设每章字符串合计 100 code units、结构估值 96 字节，10000 章约为 2.96 MB 权重，32 份就是约 95 MB 权重；这不是本机或用户设备已测出的内存值。

### 6.3 容量试验建议

| 项目 | 首轮候选，尚未作为产品参数 |
| --- | --- |
| 全局详情条数 | 保留 32。 |
| 全局详情权重 | 对比 4 / 8 / 16 MiB；8 MiB 可作起始实验点。 |
| 单项权重 | 初始不超过总预算的一半；超限正常展示，不保留。 |
| 目录样本 | 100、1000、5000、10000 章；长标题/长 URL/多卷/大量 tags 分开。 |
| 观察值 | hit/miss、estimatedWeight、超大绕过数、淘汰数、重新请求数、GC 后存活对象、当前阅读器持有量。 |

这些参数要通过权重误差、内存曲线和重复下载率选择，不将 8 MiB 宣传为“应用总内存只有 8 MiB”。正文、图片、字体、WebView、排版以及在途 JSON 不在这个预算里。

### 6.4 多层持有者处理

| 持有者 | 建议 |
| --- | --- |
| `source_api._detailCache` | 替换为有界、可观察、按消费提升顺序的 store，支持按 source/book/session 失效。 |
| 文库8 `_details` | 第一轮保留已有独立策略；避免外层无意义持有整份目录，封面可用轻量摘要。 |
| 轻书架 `_details` | 同步制定上限或共享同一受控 store；不能只改外层。保留章节 ID → SortNum 的正确映射。若用轻量映射，也需独立有界且与目录版本一致，避免每章重新获取详情。 |
| 当前详情/阅读页面 | 属于活跃工作集，不强行驱逐；报告中分开统计，页面退出后释放引用。 |
| 封面等轻量摘要 | 不为了一个封面 URL 保留 10000 章；评估单独的小摘要缓存并设上限，已有书架持久摘要继续使用。 |

全局 epoch 与来源/账号 epoch 必须捕获于加载开始；只有结果完成时仍匹配才入库。登录切换、规则更新、删除本地书、内存压力清空等都不允许旧请求回填。已有 `readerSessionGeneration` 校验与 `ReadResultCache.clear()` 的 generation 思路保留，但“已有一些代次检查”不等于新路径自动安全。

优先复用 `ReadResultCache` 的有界/LRU/代次测试与算法。不直接把它的共享 Future 等同于新的 Lease。建议把“值存储”和“共享加载生命周期”明确分开；可新增窄用途的 `BoundedDetailStore`，避免为了取消幻梦改坏文库8的成熟缓存行为。是否抽出共同底层 helper，应由实现时 diff 规模决定，不是本轮重构目标。

### 6.5 内存验证方法

固定 fixture 逐步打开并退出多本书，记录进入前、加载高峰、退出并 GC 后的快照，查看 SourceBookDetail/Volume/Chapter 的存活数与 retaining path。再重复同一轮，确认曲线趋于平台而不是每轮增加。另测同时保留一个阅读器时的合理工作集。

分别观察 Dart heap、external/native 和进程内存；不能把图片解码峰值误归于目录缓存，也不能要求 GC 后 RSS 立刻同比下降。Flutter DevTools 提供对象保留路径和快照差异，适合校准估值与查引用持有者：[DevTools Memory](https://docs.flutter.dev/tools/devtools/memory)。

Android profile 可作为机制测试；iOS Windows 主机不能提供原生真机堆分析，应通过现有 macOS 构建链加设备诊断取得证据。模拟器/桌面数据不冒充 iPhone 实测。

## 7. 实施工单与依赖

| 工单 | 内容 | 主要位置 | 完成标准 |
| --- | --- | --- | --- |
| A | 最小追踪上下文、阶段计时、受控场景基线 | transport、source、search/reader/info 入口 | 成功/失败/取消均闭合；日志无敏感内容；能解释主要等待。 |
| B | Lease、显式可移除队列、可中止的专属传输 | huanmeng_http_transport、scoped_rule_transport、可选能力接口 | 同键合并、独立取消、资源清理、429 竞态测试通过。 |
| C | 将 B 接到页面生命周期 | 搜索、详情、分页/滚动阅读、推荐/续页、历史入口 | 退出/替换不再启动无用请求；当前有效调用不受牵连。 |
| D | 原子详情＋目录交付 | source_api、NovelInfoCubit、历史继续阅读 | 缓存关闭/条目超限时仍只加载一套完整详情。 |
| E | 权重 cache、持有者审计、容量试验 | 全局 store、轻书架内部详情、W8 外层引用 | 条数/权重上限成立；不截断目录、不破坏 SortNum、不迟到回填。 |
| F | 设备 A/B 和交付报告 | QA/profile 与现有平台构建链 | 结构性指标全部满足；延迟与内存结果附设备、样本数和范围。 |

A 在前；B/C 与 D 可以分开审查；E 必须在 D 后；F 比较同一组场景。共享业务修复适用于两平台，但本轮不改变 Android/iOS 各自 UI 和阅读模式约定。

## 8. 必须覆盖的边界用例

| 分类 | 用例与期望 |
| --- | --- |
| 排队取消 | A 在途，B/C 已过期，D 最新；B/C 不出站、不解析、不更新缓存。 |
| 共享取消 | A/B 同键，A 取消后 B 成功且只发一次；B 也取消则只清理一次。 |
| 取消阶段 | 建连前、等待 headers、body 中、解析前、结果提交前分别取消；无悬挂 Future、未处理异常和多余导航。 |
| 竞态 | 旧任务清理时新同键加入；新任务不被旧 finally 删除；取消与成功只落一个终态。 |
| 期限 | 新订阅不延长硬上限；操作预算耗尽不再启动下一目录页；修改系统时钟不改变进程内期限。 |
| 限流 | 429 头先到、随后取消；剩余队列不出站，Retry-After 不被重置。验证限流响应不是 JSON 成功。 |
| 缓存交付 | 容量为 0、单项超限、交付中发生淘汰时，info/catalog 一致，详情请求不翻倍。 |
| LRU | 消费命中提升顺序，封面 peek 不提升；超大条目不排挤正常缓存。 |
| 失效 | clear/注销/规则更新/本地书删除后，旧请求完成不回填；不同来源同数字 ID 不混合。 |
| 大目录 | 10000 章合法目录保持完整；超出原站/解析预算仍明确报错，不用静默截断解决内存。 |
| 轻书架 | 缓存淘汰后章节定位仍正确；同章不是按 cid 数字直接当 SortNum；账号切换无旧目录污染。 |
| UI 生命周期 | IndexedStack 隐藏页、返回、快速点击两条历史、滚动/分页阅读均覆盖；不把首页切源当成所有阅读器失效。 |
| 内存与耗时 | 多轮开关书后对象存活趋稳；关闭观测无明显回归；对比成功耗时同时报告取消/失败率。 |

真机性能阈值在基线后确定；单元测试使用可控时钟和阻塞 fixture，不写脆弱的“真实网络必须 300 ms 内成功”。

## 9. 分阶段上线与回退

测量、取消、原子详情、缓存容量分别成小变更，必要时用开发期独立开关对比。回退取消时仍保留既有 generation 检查、9/30 秒预算和冷却；回退缓存可以临时禁用保留，但原子详情交付必须继续工作。任何回退均不清用户账号、收藏、历史或字体。

这三项的预期收益分别是：**减少失效工作占用、明确等待发生位置、让缓存占用可控且不增加重复下载**。网络本身慢、原站失效或限制访问，不在这些改动能够保证解决的范围内。

## 10. 本轮交付状态

- 已完成：调用链和缓存持有者调研、SDK/官方接口核对、20 项离线检查、实施顺序/接口语义/边界用例/验收与回退方案。
- 未实施：取消能力、运行时计时、原子详情接口、缓存限额改造。
- 未测得：本轮真实手机端速度收益、取消连接时延和实际内存峰值；这些需要按上述工单取得基线和对比数据。
