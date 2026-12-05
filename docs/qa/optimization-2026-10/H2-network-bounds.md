# H2：Rust 网络请求有界

> 主代理最终补充：图片为 25s 单请求、30s 总预算；120s/150s 仅用于后台章节下载。search_compatible 原有 120s 索引回退已缩至 16s，防止外层切入浏览器后原生请求长期占用。Dart 已识别英文 timeout/timed out 和中文加载超时。下文为 Luna 初交历史，最终值以本段和 INTEGRATION.md 为准。调整后 Rust 策略测试 7/7 通过，见 build/optimization-2026-10/rust-network-final.log。

日期：2026-10-13  
工程：`D:/Projects/LiteTale`，分支 `feat/expressive-sources`  
依据：`docs/OPTIMIZATION_HANDOFF_2026-10-13.md` H2、`AGENTS.md`、`docs/API_STABILITY_REVIEW_0.1.17.md`

## 请求分类与预算

| 请求类型 | 本轮前 Rust 限制 | 本轮预算及重试 | 说明 |
|---|---|---|---|
| 首页/列表/搜索/分类/排行/详情/目录/正文/书架只读 GET | 全局 `reqwest::Client` 未设连接或请求 timeout；幂等 GET 最多 3 次发送，但每次无时间上限。临时客户端也未设置 timeout。 | 连接 5 秒；单请求 14 秒；幂等 GET 最多 3 次发送、共享 16 秒预算。首页 403 会话补取、初始化会话、验证码双 GET、书架列表的组合流程也各自被 16 秒总预算包住。 | 只对网络/传输类 GET 错误按原策略重试；HTTP 4xx/5xx 响应直接交给现有状态处理，不因状态码重放。429 不走通用重试。 |
| 验证码页面和图片 GET | 单个请求原有 12 秒，但两个连续请求没有共享总预算。 | 每个请求仍为 12 秒；整次验证码流程 16 秒。 | 认证锁等待也计入流程预算。 |
| 登录 POST、签到 POST、书架移动 POST | 无统一 Rust 网络 timeout；没有自动重试。 | 默认连接 5 秒、单请求 14 秒；继续不重试。 | 未添加重放逻辑，不改变账号或凭据状态处理。 |
| 书架添加/删除（站点以 GET 表达的写操作） | 走无 timeout 的临时客户端；没有自动重试。 | 临时客户端同样使用 5 秒连接、14 秒请求上限；继续不重试。 | 保留站点既有无自动跳转行为。 |
| 插图/封面下载 | 图片请求原有 25 秒请求 timeout，传输错误最多 3 次发送，重试链没有总上限。 | 单请求最多 120 秒，重试链共享 150 秒总预算。 | 继续仅对幂等 GET 的传输错误重试。 |
| 后台章节下载 | 与交互正文共用 `c_content`，没有可单独延长的下载预算。 | 交互正文采用 14 秒请求/16 秒总预算；后台章节下载采用 120 秒请求/150 秒总预算。 | `downloading.rs` 只把后台章节调用切到下载专用方法。没有叠加另一层章节总 timeout。 |
| 搜索索引本地回退 | `search_compatible` 的多页索引构建已有 120 秒总 timeout；单页 HTTP 本身未设上限。 | 保留 120 秒多页回退预算；每页 GET 新增 14 秒请求/16 秒重试预算。 | 这是已有的多页索引流程，不作为普通单页网络请求预算；请主代理确认现有调用方是否仍需要此完整回退时限。 |

外层 `Wenku8Browser` 的 18 秒网页命令预算和轻书架只读请求的 20 秒策略均已存在，本轮没有复制或改写 Dart 策略。单次 Rust 读请求现在在 16 秒内结束；验证码、首页、会话初始化和书架列表等连续请求流程另外有 16 秒整体上限。轻书架的错误映射和生命周期整合由主代理处理。

## 实际改动

- 新增 `rust/src/request_policy.rs`，统一连接、默认请求、读取重试和下载预算；共享预算会随重试递减，响应 body 也受同一请求 timeout 限制。
- `rust/src/lib.rs` 使用有界客户端构造器；`rust/src/wenku8/client.rs` 的三个临时客户端也使用同一连接/请求上限。
- 将后台章节下载改用独立长下载策略，交互正文继续使用短读取预算；图片/封面下载保留更长的明确预算。
- 为验证码、首页 403 会话恢复、会话初始化和书架列表补上组合流程总预算，防止多次串行网络等待叠加。
- GET 的原有重试条件和最多 3 次发送保留；登录、签到、移动书架等 POST 和添加/删除书架写操作没有自动重试。5xx、429、认证和解析状态不由请求策略重放。
- FRB 生成文件、Dart 错误映射、WebView 超时、轻书架策略、账号数据、UI 和翻页均未改。

任务简报原先将 client 文件写作 `rust/src/client.rs`，仓库中的实际文件是 `rust/src/wenku8/client.rs`。为区分章节交互读取与后台下载，额外改动了 `rust/src/downloading.rs` 的单个调用点；这项所有权扩展已与主代理确认。

## 检查结果

使用 `D:/CodexToolchains/rustup/toolchains/stable-x86_64-pc-windows-msvc` 工具链，设置 `RUSTUP_HOME=D:/CodexToolchains/rustup`、`CARGO_HOME=D:/CodexToolchains/cargo`。

- `cargo check --manifest-path rust/Cargo.toml --lib`：通过，退出码 0。输出包含工程其他模块已有的 unused/dead-code 警告（共 86 项），无编译错误。
- `cargo test --manifest-path rust/Cargo.toml --lib request_policy::tests --`：7 项通过，0 失败。loopback 测试覆盖慢响应预算、响应头到达后的 body timeout、断连后下一请求成功、502 单次返回且不重试、正常响应、长下载预算和策略常量。
- `git diff --check -- rust/src/lib.rs rust/src/wenku8/client.rs rust/src/downloading.rs`：通过。新增策略文件由 `rustfmt --edition 2021 rust/src/request_policy.rs` 格式化。
- 第一轮断连测试误把“服务端收头前关闭”当成必然 transport error；实际客户端可将其识别为空响应。测试夹具现改为先声明 4 字节响应体、只发 1 字节后断开，并验证 body 读取报错以及同一客户端后续正常请求成功。最终 7 项结果以上述通过数为准。

## 失败/未测

- 本轮没有访问文库8或轻书架的真实在线端点；本地 loopback 结果不能代表在线恢复。沿用 `docs/API_STABILITY_REVIEW_0.1.17.md` 的记录：轻书架 API 根地址和 Hub 曾返回 502，在线正文不能标记通过。文库8浏览器同源阅读路径的线上结果也不由这次 Rust 检查代替。
- 没有运行完整 `cargo test --lib`：现有 `rust/src/test.rs` 含在线站点请求和依赖 `rust/target/` 下人工 fixture 的测试；本轮只运行隔离的策略测试。
- 没有执行 Android 交叉编译、设备验证或 APK 构建；此次检查在 Windows MSVC 目标完成。
- 初次过滤测试有 1 项断连夹具断言失败，原因和修正见“检查结果”；修正后的最终运行全部通过。

## 风险与主代理桥复核

- **桥复核：实际改动**：`rust/src/lib.rs`、`rust/src/wenku8/client.rs`、`rust/src/request_policy.rs`（新增）、`rust/src/downloading.rs`、本报告。未改 Dart 或生成文件。
- **桥复核：检查命令结果**：上述 `cargo check` 通过；策略测试 7/7 通过；`git diff --check` 通过。输出中的既有警告仍需按工程整体计划处理，不属于本次变更。
- **桥复核：失败/未测**：完整 Rust 测试、Android 交叉编译、设备检查和真实网站在线验证未执行；首次断连夹具断言失败后已修正并通过。
- **桥复核：风险**：`search_compatible` 多页索引回退保留已有 120 秒整体时限，尽管每一 HTTP 请求都有上限；请核实它的 UI 调用方与 18 秒网页命令预算无关，并决定是否为该多页搜索定义更短的业务总预算。下载预算是上限，不等于在线端点或大文件已实测可用。
- **桥复核：主代理需复核项**：复核 Flutter/Dart 侧错误分类能保留 reqwest timeout、断连与 HTTP 状态区别；确认 light shelf 5xx 凭据保留和 20 秒只读预算保持原样；确认搜索索引回退的 120 秒产品时限可接受。FRB 无签名变化，本轮没有生成或手改 FRB 代码。
