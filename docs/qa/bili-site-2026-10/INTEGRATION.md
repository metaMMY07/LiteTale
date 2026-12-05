# 0.1.19 哔哩原站整合记录

日期：2026-10-14。工程 `D:/Projects/LiteTale`，分支 `feat/expressive-sources`。保留接手时所有既有修改、旧安装包和报告，没有 reset/clean、批量删除、commit/push、卸载或清数据。

## 实现

- `source_api.dart` 现在注册 `BiliSiteSource`，浏览器回调走独立 `BiliBrowserSession`；旧 `lnovel.animes.garden` 适配器不再用于生产。一次只使用一个来源，旧 `bili:<nid>`、`bili:<nid>:<cid>`、卷 ID 保留；不与 `lnv:` 或其他站点数据合并。
- Android 使用本机实际 Chromium UA，移除嵌入式标记，不虚构版本。原域 `www.bilinovel.net` 提供移动 HTML，桌面 `linovelib.com` 结构兼容保留。详情读取基本信息和完整目录两个逻辑页面；移动目录明确验证失败时，仅回退一次到本站桌面目录，合计最多三次导航，不再逐卷等待。正文使用本站桌面阅读器，下一操作复位移动模式。
- 搜索提交网站自己的 POST 表单，支持单本重定向和真实下一页链接。`seabed` 对应 `bili:2844` / SeaBed。提交时设置旧 document 的 pending 标记，等待新 window；这修复了+57过早返回六本搜索推荐并取消 POST 的实际竞态。后续分页核对目标 path 和完整 query 后才处理成功/错误，避免导航提交前把旧页当新页。不是用榜单过滤关键词。
- 浏览器读取串行，命令最长5秒，文档15秒、搜索/正文30秒，排队时间计入预算。超时控制器按代数替换，排队超时及旧任务不能重置新控制器。公开结构和 JSON 有大小、节点和分页限制，Cookie 仅由平台浏览器保存。
- 移除维基文库、读书之家内置入口，保留历史和 ID 原站关联；用户自行导入的规则不删除。SF 规则导入能力保留。
- 不更改全宽操作区、水平路由转场、PTQ 翻页、不透明空白纸背、横屏双页及源字体优先。

## 证据与桥复核

主代理已阅读 `WEBSITE-probe.md`、`MOBILE-probe.md`、`SITE-adapter.md`、`MOBILE-lists.md`、`MOBILE-adapter.md`、`RENDER-lifecycle.md`、`RENDER-hooks.md`、`FINAL-review.md`、`COLD-start-review.md` 的桥复核，并整合独立适配器与共享接线。最终只读复核发现的搜索分页旧 DOM 竞态已由主代理修复，Luna 再次只读检查通过。Luna 修改分配的 source/test 文件，浏览器、安装与视觉验收由主代理完成；没有重复执行其已完成的探测。

`build/bili-site-2026-10/mobile-public-documents.json` 是实际 Dart DOM 脚本在移动浏览器中返回的公开书目片段，不含正文或 Cookie。实际适配器读取该片段的独立测试通过：72本去重首页书目，SeaBed 16卷224章，首章278138。日志 `browser-document-tests.log`。+60 source 与浏览器测试36项通过（`pagination-tests60.log`），+61新增启动边界后浏览器测试17项通过（`cold-attachment-tests61.log`），均纳入最终全量检查；实际编译 Dart JS 的13项浏览器 fixture 检查通过（`output/playwright/bili-site/dom-check.json`），包括合法重复文字必须保留。

最终代码 Flutter 全量375项通过，7项可选检查默认跳过，日志 `flutter61.log`。新增两项检查覆盖首次组件等待超过5秒仍可在总预算内完成，以及组件未挂接的有限超时；已挂接平台命令的超时与失效检查继续保留。附加真实浏览器片段测试单独启用并通过，不能把该离线重放称为再次联网通过。静态分析和最终安装结果见末尾交付记录。

## 实际联网与限制

- +56安装检查证明桌面解析不能直接用于 Android，主页读取超时；保留 `device-4056` 失败证据。
- +57默认直连首页2.44秒，封面正常（主代理已复核 `device-4057/home.png`），但搜索竞态返回推荐书单，不能算搜索成功；保留 `device57-installed.log` 和截图。+58已修复旧 document 竞态。
- 本机原装 Android WebView执行修复后的真实 Dart脚本，默认直连搜索 SeaBed 成功（7.673秒，含正常站点初始化），基本详情0.908秒，完整目录被原站验证拦截。`android-native-search-direct.json`。独立直连章节也返回 Cloudflare“Attention Required”，不是加载器成功。
- 临时使用电脑已有本地代理做对照，搜索和基本详情、完整目录可读（目录2.601秒）；记录 `android-native-search-proxy.json`。这只是网络对照，不是内置代理或默认网络修复，不把代理地址写入 APK。测试结束必须恢复模拟器原来的无代理设置。
- +58代理对照中的首页、搜索、详情和翻页检查通过，但主代理视觉验收发现正文重复/顺序不符，因此未交付。随后找到原站插入的不可见 `p`：它们 computed display/visibility/color 正常，但 absolute 且 bounds 宽高均0。最终只过滤这一条件，不猜顺序、不洗牌、不按文本去重。默认直连的实际 Android WebView 原站桌面阅读器对照为 SeaBed 122个 DOM 段→102个实际绘制/提取段，Re 46→26段；提取顺序与绘制 DOM 一致，SeaBed 合法重复保留。证据 `android-paragraph-styles.json`、`android-desktop-reader-geometry-direct.json`。这些是实际 Dart 脚本对照，最终 APK 页面视觉检查另列。
- +57把 `.csgo` 当未就绪标记的实验不成立，已撤回；公开脚本的静态调查不能证明其正文含义。章节读取和翻页通过不能独立证明每本书的内容完整性。
- 本轮未覆盖全部出版社分类与榜型，也没有物理 ARM64/120Hz 帧时间结果。用户导入规则仍不执行外部 JS、登录或加密协议。

+60默认直连完整安装流程已经通过（`device-4060/checks.json`、截图由主代理复核）：首页2.44秒、SeaBed搜索11.14秒、详情/完整目录5.64秒，点击和滑动翻页有效，上一页返回截图摘要一致。首次升级保留检查因脚本没等待底部导航就绪而失败，保留 `upgrade-preservation-first.json`；补等待后两个导入示例重启仍可选择，文库8保存登录和首页恢复，APK摘要与原安装时间一致。

在该次重启曾观察到“哔哩网页组件响应超时”；独立复测+60冷启动成功（10.89秒，含脚本6秒固定等待）。静态时序复核发现首次组件 attach 被错误套进5秒平台命令上限，+61改为操作剩余总预算，真实平台命令仍限5秒；这修复了确定的过早超时路径，但不能仅凭同一提示断定早先设备失败发生在哪个命令。最终安装结果见末尾；早期失败证据不得删除或替换为通过。

## 最终安装与交付

交付 `0.1.19+61`：ARM64 versionCode2061、x86_64 versionCode4061，沿用原签名。`flutter61.log` 为375通过/7可选跳过，`analyze61.log` 为19目标无问题，`apk-verify61.log` 为ZIP、签名、ELF及16KB对齐通过，`install61.log` 为覆盖安装 Success。

默认直连完整流程记录在 `device-4061/checks.json`：首页2.39秒，搜索seabed返回SeaBed 11.34秒，详情/完整目录6.05秒，正文可读。主代理复核首页/封面、搜索、详情、横屏正文与翻页后图片，无底部截断。首轮自动阅读检查沿用旧进度，跨到下一章后单击上一章触发确认，因此原始摘要返回检查为false；第二次又碰到短章节结束、截图时仍在加载，不能当作章节内回页。两次原始JSON和截图保留并说明原因。最终从第一章起点测试点击/滑动下一页及返回上一页，摘要一致，见 `seabed-start-chapter-checks.json`。这不是120Hz或逐帧性能测量。

`cold-start-checks.json`：强停重启后Bili首页正常，封面由主代理复核。18.69秒是含脚本固定6秒等待和UIAutomator开销的端到端观测，不是精确启动基准；不能与暖态2.39秒直接比较。没有为通过验收启用代理。

`upgrade-preservation.json`：两个SF导入示例重启后仍可使用，内置SF存在，维基/读书之家缺席；文库8已保存登录和公开首页恢复。首次安装时间仍为 `2026-09-27 14:47:16`，未卸载或清数据；全局http_proxy为原来的null。安装x86_64摘要与交付文件一致，根代理只截图公开页面，不导出账号DOM、Cookie、令牌或原始网络日志。

交付目录 `build/releases/0.1.19/` 包含 `LiteTale-0.1.19-arm64-v8a.apk`、`LiteTale-0.1.19-x86_64.apk`、`apk-verification.json`；复制前后摘要复核一致，具体摘要见发布记录。后续接手入口为 `docs/LUNA_HANDOFF_0.1.19.md` 和本文件。未提交/推送，原工作区修改全部保留。

Luna 最终交接复核见 `DELIVERY-review.md`；主代理已阅读其桥复核，版本、摘要、验收范围和链接一致，无需修正。该复核没有重复运行设备/视觉检查。
