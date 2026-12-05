# 0.1.19 最终交接复核

## 结论

交接记录与最终验收证据一致，未发现需要更正的冲突。发布版本为 `0.1.19+61`；ARM64 `versionCode 2061`、x86_64 `versionCode 4061`。发布记录中的两个 SHA-256 与 `build/releases/0.1.19/apk-verification.json` 完全相同，APK 文件及校验文件都存在。Luna 交接链接到发布记录，发布记录中的 ARM64、x86_64 APK 和校验结果链接目标均可在交付目录找到。

## 交叉核对

- **包与摘要：** ARM64 为 `7a7ea7796edac36a8c5b3b3b3a2a8efcc04e9e98b4db564a0c4e4a86d31cb55a`，x86_64 为 `5678405c2f5f3e1565aa1c3af1479f2072c2875a32db5ebb08626426bce6709e`。发布文档、交接文档引用和 APK 验证 JSON 的架构/versionCode 对应一致；校验记录显示 ZIP 完整性及 16KB 对齐通过，证书摘要相同。
- **最终直连实测：** `device-4061/checks.json` 标注 `default-direct`，首页 2.39 秒、SeaBed 搜索 11.34 秒、详情 6.05 秒，结果和目录标记为成功。交接与发布记录使用相同数据，并将这些结论限定为 SeaBed 抽样，没有声称全书库验证。
- **早期代理对照：** `INTEGRATION.md` 将早期 Android 原生 WebView 默认直连（搜索成功、目录遇验证）与临时本地代理对照（目录可读）分开记录；同时说明代理不是内置方案，最终安装验收使用默认直连、测试后恢复无代理。交接和发布入口把细节指向该整合记录，没有将代理结果写成最终默认网络结果。
- **翻页摘要：** 失败/非通过证据保留在 `seabed-reader-checks.json`（章节边界的上一页摘要 `false`）和 `seabed-within-chapter-checks.json`（短章节结束、加载期间操作，摘要 `false`）。最终从章节起点复测的 `seabed-start-chapter-checks.json` 单独记录 `previousReturnedToTapPage: true`。整合文档、交接文档均描述为先前摘要未通过、随后独立章节内复测通过；`checks.json` 仅标记执行过阅读交互检查并指向最终章节内报告，没有将这些不同场景合并成一个通过值。
- **冷启动：** `cold-start-checks.json` 的 18.69 秒同时标注 `timingIncludesHarnessRestartWait: true`、`performanceMeasured: false`。交接和整合记录说明含脚本固定等待和 UIAutomator 开销，不作为精准启动基准，也不与暖态 2.39 秒直接比较。
- **升级保留：** `upgrade-preservation.json` 的安装摘要与最终 x86_64 交付包摘要一致；记录未清数据、保留原安装时间、恢复无代理、导入规则和文库8登录/首页。文档对应叙述一致。
- **范围边界：** 发布、交接和整合记录都明确没有物理 ARM64/120Hz 性能结论，也未覆盖全出版社/榜型或全书库正文；没有把模拟器 4061 的验证扩大成这些结论。

## 桥复核与范围

已逐项复核主代理指定的 `docs/LUNA_HANDOFF_0.1.19.md`、`docs/releases/0.1.19.md`、`docs/qa/bili-site-2026-10/INTEGRATION.md`、`device-4061/checks.json`、`cold-start-checks.json`、`seabed-start-chapter-checks.json`、`upgrade-preservation.json` 和 `build/releases/0.1.19/apk-verification.json`。为确认翻页摘要没有混写，另只读核对了同目录两份较早的 reader 检查 JSON。

未联网、未安装/测试/探测、未读账号或 Cookie，未修改生产/测试代码；唯一新增内容是本交接复核报告。复核限于文档、JSON 元数据及交付文件存在性，不重复主代理的设备或视觉验收。
