# 0.1.17 安装版联网与阅读验收

验收日期：2026-10-12。工程 `D:/Projects/LiteTale`，分支 `feat/expressive-sources`。文库8的本轮读取路径已通过；轻书架的在线书目与正文仍未通过，不能把客户端故障处理通过写成书源恢复。

## 安装与环境

- Android 35、x86_64 模拟器 `emulator-5554`；沿用现有 AVD 和应用数据。
- 通过 `adb install -r` 覆盖安装 `0.1.17` / versionCode `4052`。设备上的 `base.apk` SHA-256 与最终交付包相同：`f38bcec0638e0799d5e3ead1e11d0eb1e1d11e621cd7242ee0c82f8ce65f5ef3`。
- 维持测试前的 2560 × 1800、density 320、字号缩放 1.0、自动旋转开启；未卸载、清空数据或提交新的登录表单。
- 只保存公开书目、阅读页和错误页截图；账号页仅在内存中定位控件，未导出账号 DOM、密码、Cookie 或令牌。

## 最终安装版检查

最终证据全部位于本目录的 `verified/`。下表中的“通过”只对应列出的具体范围。

| 范围 | 结果 | 证据 |
| --- | --- | --- |
| 文库8启动首页 | 通过；显示正常栏目与封面 | `search-home.png`、`restore-home.png` |
| 标题搜索 | `Re` 实际返回结果；首次结果等待 6.66 秒 | `search-checks.json`、`search-results.png` |
| 搜索分页 | 连续滚动累计出现 42 本不同书目，无分页错误 | `search-checks.json`、`search-pagination.png` |
| 分类 | 实际打开分类菜单，选择“恋爱”后显示书目，无加载错误 | `category-checks.json`、`category-picker.png`、`category-books.png` |
| 详情与作者搜索 | 《魔法少女育成计划》详情正常；作者“远藤浅蜊”搜索返回该书 | `detail-checks.json`、`detail-loaded.png`、`detail-author-search.png` |
| 正文 | “序章”显示正常双页正文，无读取错误 | `detail-checks.json`、`detail-reader.png` |
| 阅读翻页 | “第一章 黑与白”点击下一页、滑动下一页、点击上一页均生效；返回后的截图与此前页面摘要相同，人工确认正文顺序 | `wenku8-tablet-checks.json`、四张 `wenku8-tablet-*.png` |
| 轻书架故障处理 | 当前请求返回 HTTP 502；显示可重试服务错误，保存登录标记前后均在，没有错误地提示登录失效 | `shelf-checks.json`、`shelf-service-error.png` |
| 切源与重启 | 切回文库8、重启后首页可读，文库8登录标记保留 | `shelf-returned-wenku8.png`、`restore-checks.json`、`restore-home.png` |

主代理已逐张查看上述公开截图。翻页验证包含正文连续性，不能仅凭图像发生变化判定正确。轻书架“已保存登录”只证明本地凭据没有被删除，不证明服务端令牌有效。

结束时已回到文库8推荐页，并把分类和排序恢复为“校园 / 更新”；显示设置未改动。记录为 `verified/restored-controls.json`。

## 轻书架补测：仍未恢复

官方客户端[端点定义](https://github.com/LightNovelShelf/Flutter/blob/82f10455967ab020cb55842b9577967c8e5e3aaf/lib/data/api/endpoints.dart)仍为 `https://api.lightnovel.life` 和 `/hub/api`；[连接实现](https://github.com/LightNovelShelf/Flutter/blob/82f10455967ab020cb55842b9577967c8e5e3aaf/lib/core/network/signalr_connection.dart)同样采用直接 WebSocket、JSON SignalR 握手。没有找到可据以迁移的官方新地址。

在此前 API 根地址 502/超时、Hub 502、官网 200 的检查之后，又对系统网络配置与禁用代理的匿名 GET 做了对比。API 根地址两者均返回 502；Hub 直连返回 502、系统配置请求超时。证据为 `build/stability-0.1.17/shelf-connectivity-isolation.json`。这只能说明当前测试网络上的连接失败，不能推断所有网络或所有用户均不可用。官网后续也出现超时/HTTP 失败，不能把先前的官网 200 当作 API 健康证明。

额外启用了真实匿名书目测试：

```powershell
$env:PUB_CACHE='D:/CodexToolchains/pub-cache'
& 'D:/CodexToolchains/flutter-3.29.3/flutter/bin/flutter.bat' test test/light_novel_shelf_service_test.dart --dart-define=LIGHT_NOVEL_SHELF_LIVE_TEST=true --plain-name 'live anonymous feed can be loaded and cached' --reporter expanded
```

该在线测试约 7 秒后失败，异常为明确的 HTTP 502；日志 `build/stability-0.1.17/shelf-anonymous-live-final.log`。它没有使用账号数据，也没有发起登录 POST，失败发生在可获得书目之前。客户端超时、有限重连、刷新并发与账号保护的回归通过，不等于这项在线测试通过。待 API 能正常建立连接后，仍需重新验证轻书架搜索、详情、正文、配套章节字体和账号刷新；本轮不标记这些能力完成。

## 回归、历史失败与验收边界

- 确定性回归去重后 156 项通过。回归批次中有 2 项可选联网测试跳过；上文随后单独启用的轻书架匿名联网测试失败（502），另一项联网适配器测试仍未执行。静态分析无问题。详见 `docs/API_STABILITY_REVIEW_0.1.17.md`。
- `docs/qa/0.1.17/` 根目录是缺省搜索页码修正前的失败记录；`final/` 是搜索修正后、分页修正前的失败记录，均不是交付通过证据。两次旧 APK 已保留在 `build/stability-0.1.17/pre-search-correction/`、`pre-pagination-correction/`，不得交付。
- `qa-selector-failure/` 保留分类自动化的定位失败：合并语义矩形并非菜单按钮，部分菜单项处于屏幕外。工具已按实际控件行定位，并选择可见的“恋爱”。一次成功分类检查在保存通过 JSON 和截图后，控制台因 Windows 默认编码报错；已修正脚本标准输出为 UTF-8。这些脚本失败没有被删除或改写成通过。
- 恢复测试条件时曾在分类列表尚未恢复时提前点击，日志 `qa-restored-controls*.log` 保留；最终实际菜单选择与返回成功见 `qa-restored-controls-success.log`。没有据此宣称网络请求永不失败。
- 文库8收藏、评论等远端写入，以及新的真实验证码登录 POST 未在本轮执行；不清用户数据来重建测试条件。
- 没有物理 ARM64 设备测试或 120Hz 帧耗时测量。此处验证阅读内容与翻页行为，不提供帧率结论。

最终安装包、签名和 ABI 检查见 `docs/releases/0.1.17.md` 与 `build/releases/0.1.17/apk-verification.json`；后续交接见 `docs/LUNA_HANDOFF_0.1.17.md`。
