# 0.1.16 双书源设备测试（2026-10-12）

本次在线验收**未全部通过**。文库8的推荐、封面样本、排行、完结列表、详情目录和正文已能使用；标题与作者搜索受站点验证阻断，分类选择器仍显示加载。轻书架在当前测试网络下无法取得在线数据，匿名 API / Hub 请求均返回 HTTP 502。

## 环境与保留情况

- 工作目录 `D:/Projects/LiteTale`，分支 `feat/expressive-sources`。测试已有发布包，未重置工作区、安装降级或清空应用数据。
- 已安装版本 `0.1.16+51`，Android 35 x86_64 模拟器，versionCode 4051。设备安装包 SHA-256 与已交付 x86_64 APK 相同，见 [installed-release.json](installed-release.json)。
- 平板布局 2560×1800 / density 320；补测手机布局 1080×2400 / density 420。结束后恢复原平板尺寸、字号缩放 1.0、旋转设置及文库8书源，见 [device-restoration.json](device-restoration.json)。
- 沿用既有会话，新增登录提交 0 次，没有导出账号表单、密码、Cookie、令牌或原始 WebView DOM。阅读操作会正常更新本机阅读位置。
- 本次只有 QA 脚本和记录变更，没有修改生产代码、版本号或重新封装 APK。

## 在线结果

| 书源 / 流程 | 结果与证据 |
| --- | --- |
| 文库8推荐与封面 | 通过。当前首页有实际书目和已加载封面，见 [首页](wenku8-home-settled.png)。不是把尚未加载的初始截图当作成功。 |
| 文库8详情与目录 | 通过。实际打开《魔法少女育成计划》，作者、状态、标签、卷及章节列表可见，见 [详情](release-detail.png)。 |
| 文库8正文 | 通过。序章及第一章“黑与白”可读，默认宋体和中文标题可辨，见 [正文](release-reader.png)。本次没有重新测试字体导入。 |
| 文库8排行 / 完结 | 默认排行及完结首页通过，见 [排行](wenku8-ranking.png)、[完结](wenku8-completed.png)。其他排行条件、后续分页未逐一验收。 |
| 文库8分类 | 部分通过。保存的标签列表能显示真实书目；右侧分类选择器仍为加载图标，见 [分类](wenku8-category-settled.png)。不能报告分类完整通过。 |
| 文库8标题搜索 | 未通过。搜索 `Re`，首次与重试均显示站点验证提示，见 [首次搜索](wenku8-search-initial-error.png)、[重试](wenku8-search-retry.png)。有错误状态和重试入口，没有一直停在全屏加载。 |
| 文库8作者搜索 | 未通过。详情点击作者“远藤浅蜊”后也遇到站点验证，见 [作者搜索](wenku8-author-search.png)。搜索结果进入详情链路因此未验收。 |
| 文库8前后翻页 | 通过。平板双页及手机单页的点击下一页、滑动下一页、点击上一页均已核对，正文连续，返回内容与之前对应。见下面阅读证据。 |
| 文库8章节边界 | 向后续章节翻页通过。新章第一页向上一章点击时出现既有“再次点击加载上一章”提示；这一次图片不相同属于边界确认，不是章节内上一页失败。 |
| 文库8书架 | 显示“暂无书架”，没有可对照的远端书架数据。仅记录空状态，不能据此确认远端账户收藏接口正常，见 [书架](wenku8-bookcase.png)。没有操作新增、删除、移动收藏。 |
| 轻书架推荐 / 全部 / 搜索 | 未通过。均结束于错误状态，见 [首页](shelf-home-initial.png)、[全部](shelf-all-books.png)、[搜索](shelf-search.png)。 |
| 轻书架历史进入详情 | 未通过。从已有历史《边缘人的我因换座位而被S级美少女围绕展开了秘密关系。1》进入详情，显示错误和“重新加载”按钮，见 [详情失败](shelf-history-to-detail.png)。 |
| 轻书架正文 / 在线目录 | 当前无法验收，不能取得新详情和章节。没有把失败的详情或旧本机历史当作正文通过。 |
| 轻书架本机书架 | 观察到本机空状态；此入口对轻书架为本机收藏，不证明远端 API 可用。 |
| 切换书源 / 历史隔离 | 文库8 → 轻书架 → 文库8后保存的登录标记仍在；两边历史分别显示各自书目。文库8重启后也能重新加载首页，见 [状态检查](wenku8-state-checks.json)、[历史](wenku8-history.png)。标记保留不等于已证明轻书架令牌在线有效。 |

## 阅读视觉检查

由主代理逐张查看以下截图，JSON 中的 `visualReview` 已补充人工复核结果。图片 SHA-256 的变化只用于辅助确认输入产生变化，不用它代替正文核对或动画性能测试。

- [平板章节内检查](wenku8-tablet-within-chapter-checks.json)：[起始](wenku8-tablet-within-chapter-before.png)、[点击下一页](wenku8-tablet-within-chapter-tap-next.png)、[滑动下一页](wenku8-tablet-within-chapter-swipe-next.png)、[点击上一页](wenku8-tablet-within-chapter-tap-previous.png)。返回截图与点击下一页的 SHA-256 相同，文本也已核对。
- [手机检查](wenku8-phone-reader-checks.json)：[起始](wenku8-phone-reader-before.png)、[点击下一页](wenku8-phone-reader-tap-next.png)、[滑动下一页](wenku8-phone-reader-swipe-next.png)、[点击上一页](wenku8-phone-reader-tap-previous.png)。已核对单页内容连续和正确返回。
- [恢复平板布局](wenku8-reader-restored-tablet.png)：双页重新排版可读。
- [跨章检查](wenku8-tablet-reader-checks.json)：保留第一次章节边界点击的原始哈希结果及确认提示说明；没有把 `previousReturnedToTapPage=false` 隐去或误判为章节内失败。

未测物理 ARM64 设备、用户平板网络、120Hz 帧时间或首次打开新书的精确响应延迟。这些静态截图不证明仿真翻页全过程的帧率和纸张曲面质量。

## 轻书架独立联网核对

匿名公开请求在桌面进行，不携带账号数据：API 根地址及 `/hub/api` 均为 HTTP 502；官网页面为 HTTP 200。使用系统代理和绕过系统代理的 API 请求结果均为 502，稍后复查仍一致。见 [首次 HTTP 检查](shelf-anonymous-http.json)、[传输核对](shelf-anonymous-transport-check.json)、[最后复查](shelf-public-final-check.json)。

已有 `live anonymous feed can be loaded and cached` 测试启用联网开关后，WebSocket 升级同样收到 HTTP 502，日志 `D:/Projects/LiteTale/build/shelf-live-2026-10-12.log`。这一独立失败说明当前问题不能只归为用户登录过期；仅凭本次网络不能断言服务全网故障。也没有尝试变更账号、绕过验证或猜测备用服务器。

核对上游当前 [官方端点定义](https://github.com/LightNovelShelf/Flutter/blob/main/lib/data/api/endpoints.dart)，仍使用 `https://api.lightnovel.life`，与本工程一致。官网能打开不代表 API / Hub 已恢复。

## 自动回归与脚本误报

`shelf_session_recovery_test.dart`、`shelf_login_test.dart`、`source_isolation_review_test.dart` 合计 **13 项通过**，日志 `D:/Projects/LiteTale/build/two-source-regression-2026-10-12.log`。这些是会话恢复、登录界面和书源隔离回归，不代表轻书架在线通过。文库8上一轮 40 项离线检查结果仍保留，未把本次设备测试重复计入。

[wenku8-catalog-checks.json](wenku8-catalog-checks.json) 保留了旧选择器对完结列表的失败记录。旧脚本固定只认 `y > 470` 的卡片，而该布局首行在 `y=448`，主代理查看截图确认列表实际已加载，因此在最终矩阵中纠正为通过。旧 `settledError` 字段不能当作本次应用确实出现错误的证据。

新增 `tools/qa_source_reading_android.py` 带 0.1.16 / 4051 安装版本保护，只保存截图及有限元数据；底部导航定位同时检查屏幕底部，避免把“我的书架”标题误点为“我的”入口。最终汇总见 [device-checks.json](device-checks.json)。

## 留给下一轮的具体事项

1. 文库8搜索验证：错误页只有重试，提示打开站点却没有直接验证入口；需要补齐正常站点验证、返回及同一查询重试的流程。没有证明当前搜索限制已解除。
2. 分类选择器：`CategoryPage` 的标签加载与标签书目共用 `_errorMessage`，成功加载书目会清掉标签加载错误，可能造成选择器持续转圈。需要拆分两种状态并加入并发完成顺序回归；本次未修改。
3. 轻书架先排查 API / Hub 在可用网络下的状态，再继续新详情、正文、登录刷新和字体验收。现有“登录已失效或网络不可用，请重新登录”文案未区分服务器 502，容易误导，后续应分别提示。
4. 文库8书架、收藏写入、评论及下载仍不能因只读正文通过而宣称全部原生 API 正常。此轮没有对远端账号做写入测试。
