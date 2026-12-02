# 文库8浏览器会话单测复核（0.1.14）

本次只新增 `test/wenku8_browser_test.dart` 与本说明。被测服务为工作区现有的 `lib/services/wenku8_browser.dart`；生产代码未修改。测试使用本地 fake `Wenku8BrowserPort`、固定 JSON 页面数据和 8 字节 PNG 签名字节，没有网络请求、真实账号、cookie、设备或视觉检查。

## 验收结果

执行命令：

```powershell
$env:PUB_CACHE='D:\CodexToolchains\pub-cache'
D:\CodexToolchains\flutter-3.29.3\flutter\bin\flutter.bat test test/wenku8_browser_test.dart --reporter expanded
```

结果：12 项通过，0 项失败。测试按 `lib/src/rust/wenku8/models.dart` 中的模型契约检查 `read<NovelInfo>`；既有 AuthCubit 和 DOM 测试不在本次运行范围。

覆盖了并发读取按队列串行、一次读取失败后队列仍可继续、延迟的 `about:blank` 完成回调不能提前结束新页面、跨域和相似域名被拒绝、模式与保存登录状态绑定当前配置 host、验证码在同一登录文档内可提交而页面切换后 epoch 失效、失败登录不可重复提交、站点 challenge 不作为读取或登录成功、可见页接纳要求同源且 ready 并带有已识别页面标记，以及 native 请求只在分类器识别的网络错误后转浏览器。

## 证据边界

这些结果只证明 fake 所驱动的客户端逻辑和本地解析夹具符合上述断言。它们没有验证 Android/iOS WebView 的真实回调顺序、文库8在线页面结构、网络恢复、验证码有效期或 Cloudflare challenge 是否能完成。通过测试不得表述为已恢复线上访问。

## LoginPage widget 复核

新增 `test/wenku8_login_page_test.dart`。测试通过注入 `AuthCubit` 的 `preLoginState`、`downloadCheckcode` 和 `login`，并用 `BlocProvider.value` 包装 `MaterialApp` 与实际路由栈；没有调用真实 API。有效图片是固定、完整且 CRC 正确的 1×1 PNG 数据，不是仅有 PNG 文件头的字节。

执行命令：

```powershell
$env:PUB_CACHE='D:\CodexToolchains\pub-cache'
D:\CodexToolchains\flutter-3.29.3\flutter\bin\flutter.bat test test/wenku8_login_page_test.dart --reporter expanded
```

初次运行结果：4 项中 3 项通过，1 项失败。AuthCubit 随后更新了 403 错误分类，最终复跑结果记录在本节末尾。已通过的交互断言确认：已有认证状态下刷新验证码不会关闭重新登录页；不可解码图片显示内联重试且不生成 Flutter 错误界面；验证码加载时提交按钮禁用，PNG 到达后图片保持 200×50、输入框铺满手机内容宽度、重复点提交只调用一次登录，成功后路由只返回一次。

初次运行的失败项是纯 `HTTP 403 Forbidden` 验证码响应的安全原因断言：当时页面没有显示含 `HTTP 403` 的明确站点验证提示，`AuthCubit._safeCheckcodeError` 将其归为安全通用错误；生产修正由负责 AuthCubit 的 agent 完成，本次没有修改该生产文件。该断言放在用例末尾，因此初次运行此前已检查刷新确实再次调用 fake、重试文案和站点验证入口仍可见、登录按钮持续禁用。打开站点验证入口被断言存在且已启用，但没有点击，避免启动实际 WebView。

该 widget 套件同样不验证联网、账号、设备或页面视觉效果。

### AuthCubit 调整后的复跑

AuthCubit 的 403 安全错误分类更新后，重新执行同一命令：4 项全部通过，0 项失败。纯 `HTTP 403 Forbidden` 现在显示站点验证提示；该用例也实际走完了两次 fake 刷新、重试入口仍可见和登录按钮禁用断言。其他三个路由、图片错误回退和单次登录断言也再次通过。此次只运行 LoginPage widget 单文件，没有重跑浏览器服务、AuthCubit 或 DOM 套件。
