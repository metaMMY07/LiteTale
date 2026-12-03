# 0.1.24：REA 参考研究与文库8缓存复用

版本 `0.1.24+66`；未提交、推送或远端发布。前轮 0.1.23 的未提交改动保留，原 `AGENTS.md` 修改未动。最终包在 `build/releases/0.1.24/`，摘要见 [发布记录](releases/0.1.24.md)。

本轮按用户要求先读 `E:/rea/使用说明.md`，使用既有 REA CLI/MCP 留存公开网页证据，并浅克隆三个参考项目。固定 SHA、具体源码与未采用的方案见 [参考核对](qa/wenku8-reuse-2026-10/REFERENCES.md)；不要将当前 gedoor 空仓公告当成可用源码，也不要照搬 Sigma 的多 WebView 或宽松 TLS 设置。

代码重点：`read_result_cache.dart` 提供有代次的 TTL/LRU/权重/单请求合并；`wenku8_read_repository.dart` 包住文库8 detail/chapter，缓存身份包含主机、会话、书与章；`reader_chapter_prefetch.dart` 在已显示当前章后 900 ms 计划一个下一章，分页与滚动 Cubit 均接入。自定义 read 测试注入默认不启用真实预取，可显式注入 prefetch 测试。

`Wenku8BrowserSession.prefetchChapter()` 只借用现有空闲文档，不初始化 renderer、不导航、不碰验证码、不打开验证、不重试，fetch 预算三秒。前台 `_serial()` 中断标记使后台在下一轮询让出，parking 中止 fetch。切入同一在途章会复用 Future；失效的前台 caller 不能在 Deferred 后补发请求。两个 Cubit 与 `readerChapter` 必须保留 isCurrent 链路。

`readingSessionRevision` 是同步阅读身份代次，与导航 `_epoch` 分开，网页会话采用、浏览器登录/登出与确认掉登录时推进；source_api 会话代次包含它。应用内登录/退出/镜像切换及清理接口缓存也隔离旧结果。不要只依赖异步 AuthCubit 通知，否则网页换账号后可能命中旧缓存。

新增网页缓存仅在进程内保留；原生 Rust 的持久章节缓存没有替换。原生接口与其他源未新增后台 GET，避免不可取消的原生请求持有章节锁。已有 `ReaderPaginationCache` 与卷页代码未重写。

490 测试通过、6 可选跳过、13 文件 analyze 通过。最终 x64 APK 覆盖安装、哈希一致、旧安装时间与文库8/轻书架保存登录保留；公开样本4343重开详情零请求，返回177990零请求，切入177991复用预取并开始预取177992。搜索Re真实表单200并找到结果，仍约四秒。详情见 [整合记录](qa/wenku8-reuse-2026-10/INTEGRATION.md)。

模拟器仍运行，文库8发现页，代理为空，9335转发已移除。连接的实体平板未操作。QA 可复跑 `tools/qa_wenku8_reuse_android.py`，会覆盖本地公开时间报告并恢复发现页；它保持数据，只针对 emulator-5554。禁止打印完整账号 XML、Cookie、验证码或章节正文。

后续 IPA 仍按 [已有准备方案](IPA_PREPARATION_2026-10-18.md) 在 macOS/iOS 上实测。本轮没有生成或宣称验证 IPA。
