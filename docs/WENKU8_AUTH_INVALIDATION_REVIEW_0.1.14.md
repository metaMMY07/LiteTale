# 文库8登录失效状态同步审查（0.1.14）

## 改动

`AuthCubit` 现在可注入 `Stream<void>` 登录失效事件，默认订阅 `Wenku8BrowserSession.instance.sessionInvalidations`。收到事件后会通过现有 `_preLoginState` 重新检查登录状态：检查为 false 或抛错时清除认证状态与用户名；检查为 true 时保留当前状态，不发送 logout 请求。

订阅处理会跳过正在进行的登录，并用现有认证 ticket 丢弃过期检查结果；较新的失效事件、登录、初始化或关闭都会使旧检查失效。关闭 Cubit 时会取消事件订阅。验证码异步结果由独立 generation 管理，因此尚未确认失效时的重查不会错误地取消验证码请求。

新增 `test/auth_session_invalidation_test.dart`，覆盖失效检查为 false、检查为 true、登录进行中收到事件、旧检查晚于新检查返回，以及关闭后收到事件。测试只使用 fake stream 和注入的状态检查函数。

发现页状态刷新场景见 [WENKU8_DISCOVERY_AUTH_REVIEW_0.1.14.md](WENKU8_DISCOVERY_AUTH_REVIEW_0.1.14.md)；本轮未重复运行该场景。

## 验证

命令：

```powershell
$env:PUB_CACHE = 'D:/CodexToolchains/pub-cache'
D:/CodexToolchains/flutter-3.29.3/flutter/bin/flutter.bat test --no-pub test/auth_cubit_test.dart test/auth_session_invalidation_test.dart
D:/CodexToolchains/flutter-3.29.3/flutter/bin/flutter.bat analyze --no-pub lib/pages/auth_cubit.dart test/auth_cubit_test.dart test/auth_session_invalidation_test.dart
```

结果：相关测试 17 项全部通过；定向 analyze 显示 `No issues found!`。没有运行 `pub get`、真实账号/网络/用户数据库/设备测试或 APK 构建。

## 局限

本报告验证 `AuthCubit` 接到失效事件后的状态处理，不重新验证浏览器 GET 重定向识别、配置 host 校验或 marker 清除；这些由浏览器会话实现负责。测试也不证明真实站点会话或在线登录已恢复。
