# 2026-10 全局优化整合记录

执行依据：`docs/OPTIMIZATION_HANDOFF_2026-10-13.md`。工程 `D:/Projects/LiteTale`，分支 `feat/expressive-sources`；接手 HEAD `ed65ed4`，实际基线含大量后续未提交修改。接手清单保存在 `build/optimization-2026-10/baseline-status.txt` 与 `baseline-diff-stat.txt`。未重置、批量删除、提交/推送、卸载或清数据。

## 高优先级修复

H1：滚动与分页 reader 均按请求和书源会话代数接收结果，旧成功/失败和关闭后的回调不会覆盖当前状态。正文和配套字体成对返回，不依赖全局可变字体映射。慢历史 I/O 不再阻塞首次正文显示。Luna 桥审查发现的分页 catch 会话漏检已修复并补测试。详情见 H1-reader-requests.md。

H2：Rust 客户端及临时客户端统一连接 5s、默认请求 14s；只读最多三次发送共享 16s，HTTP 5xx/429 不走该传输重试。验证码单次 12s、组合 16s；图片 25s/次、30s 总预算；后台章节 120s/次、150s 总预算；搜索索引回退缩到 16s。登录 POST 和站点以 GET 表达的收藏写操作均不自动重放。Dart 同源浏览器及轻书架继续使用既有有界策略，不扩大登录 Cookie 域。详情见 H2-network-bounds.md 顶部最终更正。

H3：共享 ReadingProgressQueue 串行落盘，同一本书的待写快照按 300ms 固定窗口合并；切章、退出、前后台和历史读取触发最多 2s 等待，等待超时不并发启动另一个 writer。分页前缀索引将翻页位置查询变为 O(1)。统计仍独立计时。本机历史沿用书源+书籍语义，未迁移为每账号独立数据库；已开始的本地写入无法撤回，强杀仍可能丢最后未完成 I/O，不能承诺任何磁盘故障下零丢失。详情见 H3-reading-progress.md。

## 书源扩展

稳定来源注册保留旧三源 ID。规则源通过本地 JSON 或 HTTPS 直达 JSON 导入，逐项预览与验证，支持另存/替换、启用/停用、改名、移除和重启保持。移除保留原阅读记录及 ID→原站约束。Legado 为明确受限的 CSS/JSON 子集，不运行任意 JS/加密规则。

内置 SF 公开目录、读书之家经典文学和维基文库。SF 与读书之家已在实际 Dart 执行器及安装版完成详情、目录、正文；读书之家首回三分页合并。维基直连超时留档，只作为受网络条件限制的附加源。具体结果及不支持项见 S2-source-import.md、S3-bundled-sources.md 和 `docs/BOOK_SOURCE_IMPORT.md`。

一次只显示一个来源，搜索/书架/历史不合并，不自动把另一站点页码当作原位置。文库8和轻书架账号仍独立；公开规则源不获得账号 Cookie 或令牌。用户追加的哔哩轻小说是独立 `bili:` 适配器，不能与现有 lnovel.tw / `lnv:` 混为一谈；最终标为“哔哩轻小说（试用）”，不列为已经验证内容完整性的稳定阅读来源。

## 性能与视觉范围

滚动正文采用 ListView.builder，自动滚动按 Ticker 帧时间计算距离；手动拖动/后台停止自动滚动。ReaderCubit 接入精确键的有界分页缓存（最多 3 项、累计 1,000,000 code units），字体、排版、有效视口、源会话等变化都重排。该预算控制保留文本规模，不是总进程内存硬上限。

保持全屏水平覆盖转场、PTQ 卷页、双页横屏、不透明空白纸背、源字体优先、无阅读页码/时间/电量、“我的”及内部页面全宽操作区。没有恢复 Hero 或封面淡入，没有替换翻页算法。

本机缓存单次样本冷计算约 60ms、命中约 29μs，只证明避免重复计算；不是物理手机数据。没有物理 ARM64 / 120Hz 帧耗时与输入延迟，后续必须测量，不能声称达到 120fps。

## 验证分层

| 检查 | 最终已执行结果 | 证据 |
| --- | --- | --- |
| Flutter 全量（含哔哩） | 336 通过，7 项可选联网未启用 | build/optimization-2026-10/flutter-release55.log |
| 变更目标静态分析（含哔哩） | 30 项目标，无问题 | build/optimization-2026-10/analyze-release55.log |
| Rust 策略本地服务器 | 7 通过、47 过滤 | build/optimization-2026-10/rust-network-final.log |
| 独立公网规则执行 | schema、SF、读书之家通过；维基跳过 | build/optimization-2026-10/bundled-live-direct-final.log |
| Android 文件导入 | 实际 DocumentsUI、预览、保存、重启选择通过 | device/import-file-result.json 与 PNG |
| Android HTTPS 导入 | 自有公开 JSON 经真实 TLS 下载、预览、保存、重启保持通过 | device/import-link-result.json 与 PNG |
| Android 新来源阅读 | SF 与读书之家正文、双页、点击/滑动/返回通过 | device/*reader-checks.json 与 PNG |
| 文库8安装版 | 搜索、跨页累计48本、详情、作者搜索、序章正文通过 | device/wenku8/*checks.json 与 PNG |
| 轻书架安装版 | HTTP502有限结束，登录标记保留，返回文库8正常；正文未恢复 | device/wenku8/shelf-checks.json 与 PNG |
| 哔哩安装版 | 榜单书名匹配、分卷目录、正文加载及章内点击/滑动/返回可用；API正文重复未修复 | device/bili/ 与下文限制 |
| APK | ARM64/x64 release 构建、ZIP、签名、ABI、16KB 对齐通过 | build/reader-curl/0.1.18-apk-verification.json |

设备为 API35 x86_64 模拟器，已有 2560×1800 横屏 override；不是物理平板。0.1.18 x64 原位升级，包名与签名沿用，firstInstallTime 保持 2026-09-27。截图由主代理逐张核对正文/目录与前后页面；哈希变化只作辅助，不能当作动效流畅度证据。

## 历史失败与未验收

- DSH hub 本轮检查不可用，因此工程子任务交给用户此前授权的 Luna xhigh；主代理已阅读 H2、规则执行、注册审查和分页缓存报告中的“桥复核”，补齐共同文件接线与冲突。
- 注册审查曾复现移除后跨站重用同 ID，现已保留持久 origin 约束；旧失败报告不删除。
- 引擎早期 `_canonicalJson` 临时编译失败和导入预览 dropdown 断言已修复；最终日志通过。
- Android 读书之家首次 QA 重复按了两次返回，脚本已修复并完整通过；不是应用退出故障。
- Wiki 本机 Dart 直连实际超时；Python 系统代理可用不能代替 Android 直连成功。
- 轻书架上轮匿名 API/Hub 502 事实保留，客户端修复不能代表上游恢复；受限在线正文、登录/刷新仍需上游正常后验收。文库8当前证据是同源浏览器公开读取，未验证所有原生 API 或收藏/评论等远端写入。
- 全量 Rust 测试包含公网/人工夹具，本轮只执行隔离的 7 项策略测试和 Android 两 ABI 构建；不将过滤项称为通过。
- HTTPS 导入已单独执行；初次 QA 的键盘弹出坐标变化和一次性长 URL 输入丢事件已在脚本解决，没有改产品逻辑。升级后仍需明确核对实际选中源，不能只从条目存在推断选择已生效。
- 哔哩最初有界章节样本（普通章与插图）通过；适配器补齐整个操作硬期限后，完整在线测试两次在榜单首请求 10s 超时，后续目录断言未执行，失败日志留在 bili-adapter-final.log。不得拿最初 Python 12/12 或部分章通过替代最终安装版完整链路。

## 哔哩最终集成与内容限制

0.1.18+54 安装版第一次推荐请求有限失败；稍后通过公开周点击榜查找 Re 命中《Re:从零开始的异世界生活》，详情约15.83s加载，分卷、作者和封面实际显示，序章与第一章均进入现有双页 reader。`device/bili/detail.png` 及 `long-chapter/long-reader-*.png` 已由主代理逐张复核：章内点击与滑动改变正文，返回与点击后页面一致；正文使用宋体、章节标题正常，没有阅读页码/时间/电量。它们只证明布局和翻页操作，不是正文完整性或帧率验收。

初次短序章 QA 的 `reader-swipe-next.png` 实际是跨章加载图，`previousReturnedToTapPage=false`；不能把“图像哈希改变”计为成功翻页。后来在长第一章内单独检查，点击、滑动、返回均正常，证据为 `device/bili/long-chapter/long-reader-checks.json`。此后没有为修复重复段落改动 reader 或分页算法。

主代理在截图中发现重复内容，Luna四个有界匿名GET确认：序章API `content` 本身已有46个无属性 `<p>`、10组重复签名，没有隐藏/CSS标记可供客户端过滤。上游固定提交已做特定过滤及基于cid的重排，API没有另一份原始正文或映射。不能在客户端二次洗牌或全局去重。主代理又仅对该章执行一次 `?force=1` 缓存刷新对照，20.84s超时；没有得到新正文，不能断言旧缓存已修复，也没有将force放进正常阅读/重试流程。见 `BILI-upstream-parser-review.md`、`build/optimization-2026-10/bili-probes/fresh-prologue-result.json`。

最终0.1.18+55保留用户可主动选择的试用入口，选源、推荐及详情显示实际内容限制；普通失败显示有限中文错误。书名查找仅是公开周点击榜逐页匹配，不支持全站关键词/作者搜索；非文库8标签不会误跳文库8分类。Bili正文重复问题仍由上游内容链路决定，未宣称已经解决。另一次完整FlutterTest在线检查也在首榜单10s超时，保留 `bili-live-integration.log`；Windows独立Dart传输探针五种形式返回200只能说明并非固定域名/查询参数错误。

## 主代理视觉复核

主代理已核对来源管理、文件和HTTPS预览、SF/读书之家目录与正文、文库8详情/作者结果/搜索跨页、轻书架502及返回文库8页面。0.1.18+54升级后通过真正dropdown选择两个导入样例，再各自重启，首页来源标题与实时SF封面一致，记录 `device/upgrade54/import-retained-result.json`。早期仅点到管理条目的脚本不能单独证明当前源；该弱检查已由真实选择及重启证据补足。

原始QA JSON中的 `visualReview=pending` 是拍摄时状态，最终以本节和最终安装记录为准，不回写原始失败结果。保留+53和+54两个历史APK快照，最终交付以release55校验及安装结果为准。

## 最终+55安装结论

ARM64/x64 release55构建完成，版本码2055/4055，ZIP、签名、ABI、ELF及16KB对齐通过。交付目录 `build/releases/0.1.18` 的两个APK摘要与校验报告一致。x64以 `adb install -r` 成功安装，安装APK摘要匹配交付文件，firstInstallTime仍为2026-09-27 14:47:16；记录 `device/installed-build55.json`。最初安装摘要脚本未允许Android路径中的 `~` 而触发QA断言，修正路径校验后通过；不是安装或签名失败。

两个导入样例在+55升级后再次由dropdown选择、重启并显示各自来源标题和真实SF书目，主代理已复核 `device/upgrade55/file-source-after-upgrade.png`、`link-source-after-upgrade.png`，报告 `import-retained-result.json`。最终试用入口、Re榜单查找及详情提示通过，主代理已复核 `device/final55/bili-source-notice.png` 与 `bili-detail-notice.png`；这次没有把内容重复写成通过。

最后已切回文库8，`device/final55/restored-wenku8.png` 显示首页书目和封面正常。首次切源后即刻读取的登录标记为false，导致一次QA汇总断言失败，原始 `final-trial-checks.json` / `device-final55.log`保留；重新打开同一“书源与账号”页，实际出现“文库8 · 已保存登录”，独立记录 `device/final55/login-marker-followup.json`。没有重新登录、清Cookie或改账号，以后QA应等待当前来源的账号区完成重建再判断标记。重新核验后已返回发现页。

最终确定性全量测试336通过/7可选联网跳过，30目标分析无问题。最终APK及视觉验收与上游内容限制均已写入 `docs/releases/0.1.18.md` 与 `docs/LUNA_HANDOFF_0.1.18.md`。这些检查完成后只补文档，没有修改需重新打包的应用代码。

最终安装包和后续接手入口见 `docs/releases/0.1.18.md`、`docs/LUNA_HANDOFF_0.1.18.md`。
