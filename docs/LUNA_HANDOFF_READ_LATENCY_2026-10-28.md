# 全书源响应与发现页保活交接

主工程仍为 `D:/Projects/LiteTale`。优化测试基线为 `1.1.0+77`；用户随后要求封装，现已交付 Android `1.1.0+78` 和 iOS `1.1.0/build19`，见 `docs/releases/1.1.0-read-latency.md`。用户要求全部书源的已加载发现标签切换不重载，公共加载减少重复等待；Android／iOS 原有设计与阅读模式不改。

先读 `docs/qa/read-latency-2026-10-28/INTEGRATION.md`，实施依据是 `docs/research/ASTRA_OPTIMIZATION_SELECTION_2026-10-28.md`。

- `DiscoveryTab` 保留四个发现子页的列表、筛选和位置，`IndexPage` 用来源和 revision 隔离，主导航继续使用原 `IndexedStack`。不可取消保活或在普通切换中调用 reload；手动刷新仍有效。
- 公共 `loadBookDetail` 交付完整详情＋目录；详情页和历史不再分两次获取。缓存超限只能不保留，不能截断目录或要求再读一次。
- `ReadRequest`＋`SharedReadPool` 区分调用者与共享任务。一个调用者离开不取消其他调用者；最后一个离开才向底层传播；旧 finally 不删新同键任务。`ReadResultCache.invalidate` 可摘除单键，旧加载不能迟到回填。
- 幻梦使用可移除队列与单调计时，保留 16 项／350 ms／9 秒边界。实际收到的 429 冷却不会因取消消失。`ScopedRuleSourceTransport` 的专属连接和响应体可取消；清理异常不能盖过取消或使其他 Future 悬挂。
- 哔哩详情两页合并为一个浏览器操作，仍是两个真实页面，只减少初始化和清理。取消或超时只替换所属 renderer，不清空下一任务。严格同源／同页／同章及验证拒绝保护全部保留。
- 公共详情 32 项／估值 8 MiB，轻书架冷详情 32 项／估值 4 MiB，单项超过各自预算一半不保留。轻书架另保留最近阅读一本工作目录，确保超限目录也不每章重下载，SortNum 仍从完整目录定位。不要把这些估值说成总进程内存上限或最优容量。
- 普通在线章节增加 4 项／约 4 MiB／5 分钟缓存，正文与字体配对，含会话代数。文库8与本地 EPUB 保留已有专用缓存和预加载。本轮没有扩大并发或预加载，也没有重新启用 ESJ。
- QA 计时默认关，`LITETALE_READ_DIAGNOSTICS=true` 开启最多 256 条无敏感内容的阶段记录。详情状态就绪不是屏幕首帧；实际大陆网络、iOS 和内存 A/B 仍未测。

最终全量 Flutter：**860 通过／10 可选跳过**；31 个目标分析无问题。实际上传快照也为860通过／10可选跳过，完整分析零错误，历史警告／提示保留。两个APK已校验签名、ZIP及16KiB对齐，IPA设备Release已验证，iOS模拟器8项通过，包含真实幻梦公开接口读取；不是实体设备或全书源网络测速。

独立构建提交 `7697d5bbf72485e32590c293ad52966aac6bc56b` 位于 `build/ios-preview-read-latency-2026-10-28`，本地feature分支、HEAD和Git暂存区保持不变，未创建正式Release。Android与IPA已复制到 `C:/Users/30622/Downloads/LiteTale-1.1.0-20261028/`，原始产物和校验记录在build/releases及本轮QA目录。iOS设备构建运行40654180128，模拟器运行40654180110，均成功。仍未测Android实体／iPhone／iPad、真实账号和大陆网络A/B；不得把受控／单源成功写成全部来源已恢复或任意首开瞬时。
