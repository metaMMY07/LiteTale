# 评论失败页验证与圆形重试

用户截图 `0fbe83b6e4c3fbbf6a3fd9549756c734.png` 指出评论页仍显示竖排文字重试与打开原网站。本轮覆盖 iOS 和 Android 共用评论/回复页。

- 删除评论失败页的“打开原网站”和文字“重试”，只保留一行站点验证实色胶囊与 48×48 圆形实色刷新图标；刷新保留“重新加载”Tooltip/无障碍说明。
- `Wenku8RecoveryButton` 提供显式手动验证选项，使截图中“书页为空或未完成加载”的失败也能由用户打开原有 `Wenku8VerificationPage`。这不把格式错误伪装成已检测的 Cloudflare 挑战；没有外部浏览器跳转、自动验证或清 Cookie，原有同源、source/revision、取消与页面退出完成后重试检查保留。429 等待及明确访问拒绝仍不被当作可验证挑战。
- 哔哩/幻梦沿用各自真实恢复入口，其他无站点验证能力的来源只提供刷新，不新增虚假验证。
- `SourceErrorActionRow` 让长胶囊让出宽度，刷新保持圆形，窄屏大字号也不把两个按钮折成上下两行；既有推荐/搜索错误操作也复用此排布。

修改源码为 `lib/pages/novel/reviews_page.dart`、`lib/widgets/wenku8_recovery_button.dart`、`lib/widgets/source_website.dart`。原站请求与评论解析不变。

最小验证：评论页、验证按钮和原网站组件三个测试文件共 52 项通过，含 iOS/Android、iPad 横屏、320pt 大字号、单个圆形刷新及同一行几何、手动验证恢复、分页失败原页重试、刷新失败仍重试第一页与请求取消。5 文件目标分析无问题。日志位于 `build/qa/ui-fontweight-20261130/review-recovery-actions.log` 和 `review-recovery-analyze.log`。

未在实体设备完成真实 Cloudflare 验证，未重新封装；与本日 iOS 交互返回修复均保留在共享工作区，旧 test4 包不含本轮改动。
