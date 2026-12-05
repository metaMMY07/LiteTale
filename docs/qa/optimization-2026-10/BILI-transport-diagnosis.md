# 哔哩榜单请求传输诊断

工作目录：`D:/Projects/LiteTale`  
目标：`https://lnovel.animes.garden/api/bili/top/weekvisit?page=1`

## 结论

Windows 上的纯 Dart `dart:io` / `package:http` 请求均在 1.1–1.3 秒内返回 HTTP 200，包含适配器相同的 `http.Request.send`、`Accept: application/json` 和禁用自动重定向设置。再加一个代表性的 Python Requests 风格 User-Agent 也没有改变结果。IPv4 与 IPv6 DNS 查询都返回两个地址。因此，在本次 Windows 运行环境中，没有复现适配器 10 秒超时；请求形态、Accept、重定向设置或是否带这个代表性 User-Agent 都不足以解释超时。

这项结果不能说明 Android API 35 或 FlutterTest 环境中的失败原因。主代理报告安装版 Android API 35 首页失败；此前 FlutterTest 在线链路两次也在榜单第一页的 10 秒请求时限内失败。当前证据把差异范围缩到运行环境或时段，但不能确定具体是哪一项。主代理仍需在 API 35 上确认超时发生于 DNS、连接、TLS、响应头还是响应体阶段，并与成功的 Python 请求及这里的 Windows 结果对照。

## 对照与实测

主代理已有的 Python 对照记录在 `D:/Projects/LiteTale/build/optimization-2026-10/bili-probes/first-page-comparison.json`：无 query 的榜单 URL 为 HTTP 200、28,567 字节、2.77 秒；`?page=1` 为 HTTP 200、28,570 字节、2.97 秒，两者各返回 30 项。该记录未保存 Python 请求 User-Agent。

本次脚本以纯 Dart 3.7.2 在 Windows 执行，未加载 FlutterTest binding。对 `?page=1` 固定发送五个匿名 GET；每个请求有 12 秒总时限、2 MiB 响应上限。响应体只流式计数后丢弃，不打印或保存正文。

| 请求方式 | HTTP 状态 | 字节 | 耗时 | 结果 |
| --- | ---: | ---: | ---: | --- |
| `dart:io HttpClient.getUrl`，Accept JSON | 200 | 28,570 | 1,085 ms | 完成 |
| `http.Client().send` 默认设置，Accept JSON | 200 | 28,570 | 1,228 ms | 完成 |
| `IOClient.send` 默认重定向策略，Accept JSON | 200 | 28,570 | 1,138 ms | 完成 |
| 适配器等价 `Request.send`，禁止自动重定向，Accept JSON | 200 | 28,570 | 1,118 ms | 完成 |
| 同上，另加 `python-requests/2.x (transport diagnostic)` User-Agent | 200 | 28,570 | 1,099 ms | 完成 |

最后一项的 User-Agent 只是代表性对照，不是从主代理 Python 请求中捕获的原始值。当前进程没有标准 `HTTP_PROXY` / `HTTPS_PROXY` / `ALL_PROXY` 等代理环境变量；脚本没有读取或更改系统代理设置。DNS 仅输出地址数量、不输出地址：IPv4 两个，IPv6 两个。这个结果不能说明 Dart 最终采用了哪个地址族。

## 桥复核

实际新增文件：

- `D:/Projects/LiteTale/build/optimization-2026-10/bili-probes/dart_transport_diagnostic.dart`：自包含纯 Dart 传输探针，只向固定榜单 URL 发 GET；不读取凭据，不打印正文。
- `D:/Projects/LiteTale/build/optimization-2026-10/bili-probes/dart-transport-summary.json`：本次探测摘要，只有运行环境、DNS 地址数量、请求状态、响应字节数、耗时和结果类别。
- `D:/Projects/LiteTale/docs/qa/optimization-2026-10/BILI-transport-diagnosis.md`：本桥复核记录。

执行命令及结果：

- `$env:PUB_CACHE='D:/CodexToolchains/pub-cache'; & 'D:/CodexToolchains/flutter-3.29.3/flutter/bin/cache/dart-sdk/bin/dart.exe' run 'build/optimization-2026-10/bili-probes/dart_transport_diagnostic.dart'`：退出码 0；固定五次请求均 HTTP 200，耗时 1,085、1,228、1,138、1,118、1,099 ms；IPv4/IPv6 DNS 各返回两个地址。完整安全摘要见上述 JSON。
- `& 'D:/CodexToolchains/flutter-3.29.3/flutter/bin/cache/dart-sdk/bin/dart.exe' analyze 'build/optimization-2026-10/bili-probes/dart_transport_diagnostic.dart'`：退出码 0，`No issues found!`。
- `& 'D:/CodexToolchains/flutter-3.29.3/flutter/bin/cache/dart-sdk/bin/dart.exe' format 'build/optimization-2026-10/bili-probes/dart_transport_diagnostic.dart'`：格式化后再次检查，`Formatted 1 file (0 changed)`。

失败与未测：

- 本次五次 Windows 纯 Dart GET 均未失败，未触发超时、HTTP 错误或响应上限。此前 FlutterTest 的两次在线尝试在榜单第一页 10 秒请求预算处失败，细节见 `D:/Projects/LiteTale/build/optimization-2026-10/bili-adapter-final.log`；这是 FlutterTest 运行，不是本次纯 Dart 进程。
- 主代理报告最终 Android API 35 安装版首页也失败；本子任务没有连接或操作模拟器，也没有在 Android 复跑。
- 本次没有复跑 Python、FlutterTest 在线用例或之前的 API 探测；没有精确 Python User-Agent、系统代理设置、地址 IP、DNS 选择顺序、TLS 细节或失败设备网络状态。

风险与主代理需复核项：

- Windows 成功只能证明当前 Windows 进程到榜单 URL 的这五种请求方式可用，不能外推到 FlutterTest 的 `HttpOverrides`、Android 的 DNS/IPv4/IPv6 路由、系统代理、证书链或网络安全策略。
- 请在 Android API 35 侧为一次受限匿名请求记录阶段化、无正文的诊断：开始时间、DNS 解析完成与地址族计数、连接完成、TLS 完成、首字节/状态码、响应字节数和总耗时；不要输出 URL 以外的秘密头部或任何正文。
- 若需要继续比较 User-Agent，请先记录 Python 请求的 User-Agent 类型而非凭据，并在 Android 复核中确认 `http.Client()` 的默认 IO transport、解析出的地址族和实际代理路径。不要据此改系统代理或 DNS。
- 继续保留“当前在线适配器完整链路未通过”的事实；本诊断没有验证第二页、作品详情、分卷、普通正文或插图章节。
