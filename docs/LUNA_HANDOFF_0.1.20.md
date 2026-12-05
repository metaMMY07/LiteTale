# LiteTale 0.1.20 交接

唯一工作目录 `D:/Projects/LiteTale`，分支 `feat/expressive-sources`，版本 `0.1.20+62`。大量既有修改仍在工作区；先检查 status，不以 HEAD 代表交付。禁止批量删除、reset/clean、覆盖他人修改、commit/push、卸载/清数据及导出账号、Cookie、令牌。上轮原站适配背景见 [0.1.19 交接](LUNA_HANDOFF_0.1.19.md)。

本轮用户实体平板打开 SeaBed 遇到原站验证，只有重试按钮。0.1.19 模拟器曾通过，不代表该用户设备可用。本轮重点是恢复流程，不承诺取消原站风控或任何设备都能自动验证。

`BiliBrowserSession` 新增 typed `BiliSiteVerificationRequired`，保留目标 URI、探针类型、sourceRevision 和移动/桌面模式。自动验证 pending 最多额外等6秒，受原操作总预算约束；需要人工时打开 `BiliVerificationPage`。页面让用户自行完成网站验证，再执行固定探针；严格核对同源、精确 path/完整 query、正常非挑战页面、非空正文与同章分页。Android 平台 Cookie flush 成功且页面/source/revision 仍有效才返回 true；不导出 Cookie，不伪造令牌。`WenkuWebView.enableVerificationCookies` 默认 false，只有 Bili 隐藏 renderer 和可见验证页开启 Android 第三方 Cookie；文库8默认保持。DOM storage 原插件已开启，UA 保持实际引擎版本且一次验证不改变模式。

用户确认过的公开章节/书目片段仅留 RAM，2分钟、8项/总计2MiB。重试先用刚加载的页面，避免立即第二次请求丢失验证结果。只对指定 www 移动/桌面 `/novel/<nid>/catalog` 建别名，其他文档必须保持实际 host。搜索仅持久化会话，仍重新执行原站真实 POST，不能缓存建议书单当搜索结果。章节/搜索挑战检查必须先于残留正文节点/结果和 readyState 判断。保留原段落几何过滤，不能全局去重或重新猜正文顺序。

`BiliRecoveryButton` 接到首页、详情、搜索、书架目录、分页与滚动阅读器；仅 typed Bili 错误显示。成功返回仍检查 mounted、active source/revision、原错误对象身份，才重试同一操作。书源与账号另有主动验证入口，成功不能递增 revision，否则刚确认片段会立即失效。`ReaderCubit`、`HtmlReaderCubit`、`NovelInfoCubit` 在异步完成和失败发射前校验 Bili source/revision，不能仅把 cause 置空却提交旧状态。详情各后续请求也先校验；其依赖注入默认仍调用原 source API，仅供可控延迟回归测试。

本轮 Luna 只读报告及桥复核全部已读。`SESSION-review.md` 的探针顺序/缓存主机缺口，以及 `FINAL-code-review.md` 的过期响应缺口均由根代理修复并补回归；不能以复核报告中的旧行号判断最终代码未修复。最终证据优先读 [整合记录](qa/bili-verification-2026-10/INTEGRATION.md)。

最终全量 Flutter417通过、7可选跳过；21目标静态分析无问题；实际 Dart DOM 脚本18项离线 Edge 场景通过。原签名 ARM64 versionCode2062、x86_64 versionCode4062，ZIP/签名/ELF及16KB对齐通过。发布目录与摘要见 [0.1.20发布记录](releases/0.1.20.md)。不得交付此前首次构建的同版本候选，正式目录里的 APK 才是补齐过期响应保护的最终构建。

最终安装包 Android 模拟器默认直连已通过 SeaBed 搜索、详情/完整目录、正文及章节内点击/滑动/返回；根代理已复核实际截图，横屏双页和标题正常，无页码/时间/电量栏或底部文字截断。验证页的打开、取消、正常页面确认/flush/返回也已通过；当时没有出现生产挑战，因此不能把该结果称为实体设备人工解题成功。未测物理 ARM64/120Hz。用户升级后若仍遇验证，使用错误页的“打开哔哩原站验证”，正文正常后点“验证完成并继续阅读”；如网页本身持续无法验证，应如实记录设备/网络边界。

保留所有既有全宽设置、字体、水平页面覆盖转场、仿真翻页/不透明空白背面、横屏双页、书源与账号/历史隔离。0.1.19 的内置来源精简及导入规则不变。升级数据/最终默认网络与安装摘要记录以本轮 `upgrade-preservation.json` 和整合记录最后一节为准；中断或设备未启动完成的原始失败记录仍保留。
