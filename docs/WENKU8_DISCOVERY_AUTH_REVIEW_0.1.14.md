# 文库8发现页登录状态回归检查（0.1.14）

新增 `test/discovery_auth_state_test.dart`，检查一个已挂载的 `IndexPage` 会随 `AuthCubit` 状态刷新：初始未登录显示访客提示，变为 authenticated 后展示推荐标签和夹具推荐内容，再变回 unauthenticated 后恢复访客提示。测试还比较同一页面 element，确保转换期间没有重建页面。

测试注入假 `AuthCubit` 和假 Rust bridge。bridge 只返回固定推荐标题和空属性值；数据库写入会立即报错，并断言写入次数为零。测试 zone 将普通 `HttpClient` 换成阻断客户端，因此没有调用真实网络、账号、WebView 或用户数据库。

验证命令：

```powershell
$env:PUB_CACHE = 'D:/CodexToolchains/pub-cache'
D:/CodexToolchains/flutter-3.29.3/flutter/bin/flutter.bat test --no-pub test/discovery_auth_state_test.dart
```

结果：通过，1 项测试全部通过。完整命令输出保存在 `build/wenku8-0.1.14/discovery-auth-test.log`。没有运行 `pub get` 或 APK 构建。

未覆盖边界：推荐标题来自本地 fake，不代表文库8接口或站点登录已恢复；测试验证的是 Cubit 状态更新触发的发现页切换，不验证真实账号、浏览器会话、cookie、数据库持久化或在线推荐加载。
