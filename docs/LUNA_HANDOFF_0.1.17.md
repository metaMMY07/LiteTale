# 0.1.17 双书源稳定性修复交接

工作目录 `D:/Projects/LiteTale`，分支 `feat/expressive-sources`，版本 `0.1.17+52`。本轮从已有未提交修改继续工作，没有重置、批量删除、卸载、清空数据或 commit/push。最终包与实机验收以 `docs/releases/0.1.17.md` 和 `docs/qa/0.1.17/device-checks.md` 为准。

## 已确定的原因与修复

文库8搜索必须使用当前同源页面的真实 GBK 表单，POST `/so.php` 后再读取搜索结果。第一页真实地址省略 `page=1`，现已在地址校验和 DOM 提取两层兼容；页码重复、非法参数和跨站地址仍拒绝。网站要求搜索至少间隔 5 秒，分页也会受到该限制。现在按 host、搜索类型和原始关键词暂存下一页的真实链接，分页不重复提交表单。收到明确的限流秒数时最多等 10 秒，只重读一次 GET；持续限流有限失败，登录 POST 不重试。

分类拆开标签与书目错误，旧请求不能覆盖新选择，分页错误保留已有结果；本机偏好失败不再阻塞首次列表。搜索、详情、分类和正文错误均可进入可见站点验证，完成后重试；取消、离开或换源不重放。详情加载按请求代数隔离过期结果。继续保留 WebView 命令超时、过期渲染器重建、严格同源和读取后清空到 `about:blank` 的约束。

轻书架当前官方 API 根地址在本机网络出现 502 或超时，Hub 返回 502，官网 200。没有证据表明另一个 API 地址可用，因此没有猜测镜像或改 DNS。客户端改为区分服务器故障、网络、超时、限流和认证失效，只有明确认证失败才使凭据失效。只读请求短暂失败最多重连一次，未知方法和写操作不自动重试；每次连接、握手与结果合计限时 20 秒。SignalR 支持跨消息分帧、心跳合并和缓冲上限，同账号同参数的在途读取合并。

轻书架刷新采用单次并发合并，token 被拒绝后只刷新、重放一次读取。账号变化有代数检查，凭据写入串行；旧刷新不能删除新账号，退出不能因紧接着新登录而跳过旧凭据删除。服务器 5xx 保留凭据。混淆正文继续用配套书源字体，不猜测解码；用户此前验收的字体、双页、翻页与 UI 本轮没有扩展改造。

## 相关文件

- 文库8：`lib/services/wenku8_browser.dart`、`lib/utils/wenku8_search_navigation.dart`、`lib/utils/wenku8_read_dom.dart`、`lib/sources/source_api.dart`、`lib/widgets/wenku8_recovery_button.dart`。
- 页面：`lib/pages/home/category_page.dart`、推荐状态、搜索、详情与阅读错误恢复入口。
- 轻书架：`lib/services/shelf_api_error.dart`、`lib/services/light_novel_shelf_service.dart`、`lib/sources/shelf_session.dart`、`lib/sources/light_novel_shelf_source.dart`。
- 验收工具：`tools/qa_api_stability_android.py`、`tools/qa_source_reading_android.py`。只保存公开页面截图和有限布尔值；不导出账号表单、Cookie、令牌或原始日志。

## 回归与历史失败记录

本轮去重后 156 项测试通过，2 项可选联网测试未启用。真实 loopback WebSocket 与离线 Chromium 均已运行；离线夹具不能代替实机联网。具体日志及静态分析见 `docs/API_STABILITY_REVIEW_0.1.17.md`。

`docs/qa/0.1.17/final/` 名字是历史遗留，其中是第一次搜索修正后的分页失败记录，不能当作最终通过。修正前两批 APK 分别保留在 `build/stability-0.1.17/pre-search-correction/` 与 `pre-pagination-correction/`，不用于交付。

## 后续注意

最终 APK 已构建并校验，版本 `0.1.17+52`；x86_64 包已覆盖安装，设备 `base.apk` 摘要与交付包一致。文库8实际标题搜索、42 本跨页书目、分类、详情、作者搜索、双页正文、点击/滑动/返回翻页、切源及重启均已检查；主代理逐张完成截图复核。完整证据在 `docs/qa/0.1.17/verified/`，说明为 `docs/qa/0.1.17/device-checks.md`。结束时文库8推荐页、分类“校园 / 更新”和原显示设置已恢复。

轻书架追加的匿名直连与实际 WebSocket 测试仍为 502；在线测试日志 `build/stability-0.1.17/shelf-anonymous-live-final.log` 为失败，不能忽略或改成跳过。156 项确定性回归通过；此前 2 项可选联网跳过中已单独启用这一项，另一项联网适配器仍未执行。下一位接手先复查官方 Hub 健康状态；能连接后再验收书目、详情、正文与令牌刷新，不要从当前本地登录标记推断服务端认证可用。

不能宣称文库8所有原生接口已恢复，当前验收范围是同源浏览器读取路径；收藏、评论等远端写入未验证。轻书架服务端未恢复时，不能宣称在线正文通过，也不能把保存登录标记当作 token 仍有效。不要为此清空用户数据、放宽 host 校验或覆盖配套章节字体。本轮没有物理 ARM64 或 120Hz 性能验收。
