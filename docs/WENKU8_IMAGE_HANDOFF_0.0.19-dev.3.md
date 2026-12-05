# LiteTale 0.0.19-dev.3 图片修复交接

日期：2026-09-12。唯一工作目录 `D:\Projects\LiteTale`；分支 `fix/wenku8-images`，基线 `5ecf52c`。改动仍在工作区，未提交、未推送或发布。源码快照包含此前 dev.2 的未提交修改和本次修复。

## 问题与已确认事实

用户报告 dev.2 文库8图片全部失败，但浏览器网站正常，指定首页书籍《奇招百出的维多利亚》。经用户授权登录文库8，确认书号为 **3492**，首页真实封面为 `http://img.wenku8.com/image/3/3492/3492s.jpg`。登录在主机临时内存会话中完成；账号密码和会话未写入源码、测试文件或交付包。

这张封面的 HTTP 与 HTTPS 请求均返回 200、JPEG、16867 字节。Android 15 模拟器使用生产 Rust 下载/缓存路径、Flutter codec 和生产 CachedImage 组件也显示成功。本次没有在用户手机上复现“首页全部图片失败”，不能认定缓存就是其唯一原因，也不能将公开图片测试描述为应用内账号登录和首页完整验收。

已经独立复现一个真实故障：旧版只检查缓存记录和文件存在，损坏文件会持续被返回。文件丢失后重新下载又可能因旧数据库记录触发重复主键错误。`cache-before.log` 中预期 PNG 实际返回 `[0,1,2]`，修复后同一情景恢复成功。

## 实现

- `rust/src/cache_manager.rs`：复用普通缓存、已下载封面或已下载图片前，在线程池中完整验证可解码性；失败则继续下载。写入前仍验证响应为有效图片，必要时创建缓存目录。
- `rust/src/database/entities/active/image_cache.rs`：保存缓存使用以 `img_url` 为冲突目标的 upsert，更新尺寸、MD5、文件大小和时间，无需数据库迁移。
- `rust/src/wenku8/client.rs`：仅对 `img.wenku8.com/net/cc` 将 HTTP 升级 HTTPS；原始 URL 继续用作缓存键；复用三次幂等 GET 的连接失败重试，保留既有请求头与证书校验。
- `integration_test/wenku8_images_test.dart`：隔离本地图片服务构造损坏/缺失缓存；验证三张实际公开封面下载、解码与缓存命中；3492 额外验证 CachedImage 有真实 RawImage、无失败图标和图片透明度动画。
- `tools/test_android_motion.ps1`：增加可选 Target 参数，保留显式 `install -r`、版本保护与 attach-only 测试，防止 Flutter drive 自动卸载。没有批量删除缓存或清空应用数据。

不恢复用户否定的封面放大和图片淡入；动画基线仍是 dev.2。书源切换、各源账号和 UI 逻辑未在此轮改动。

## 验证证据

日志目录 `build/wenku8-images`，最终交付目录 `artifacts/0.0.19-dev.3/final`。

| 验证 | 结果/证据 |
| --- | --- |
| 旧缓存故障 | `cache-before.log`，注入损坏缓存后失败 |
| 修复后缓存恢复 | `victoria-device.log`，`WENKU_CACHE_RECOVERY_OK corrupt and missing files` |
| 指定封面 | 同一日志中 3492 下载 16867 字节，`WENKU_VICTORIA_RENDER_OK book 3492 CachedImage` |
| 其他公开样本 | 3744 和 3425 下载/解码/缓存通过 |
| Android 集成 | Android 15 x86_64 profile，`All tests passed`；不包含用户登录数据 |
| Flutter 测试 | `unit-tests.log`，58 通过，2 个可选网络测试跳过 |
| 静态分析 | `analyze.log`，新增图片集成测试无问题；不代表整仓无告警 |
| release 构建 | ARM64 与 x86_64 均成功，`release-build.log` |
| 安装包校验 | `apk-verification.json`，版本、签名、ZIP、ABI 与 16 KB 对齐通过 |
| release 冒烟 | x86_64 覆盖安装、冷启动、游客首页进入搜索并返回；对应三份 release XML |
| 数据保留 | `release-installed.txt`，firstInstallTime 仍为 2026-09-11 19:23:03 |

Luna xhigh 已完成源码复审和指定书验证证据补审，记录在 `docs/WENKU8_IMAGE_REGRESSION_REVIEW.md`，无交付阻断。不要将旧任务未运行的本轮 follow-up 计为额外独立复审。

## 构建、交付与后续边界

```powershell
powershell -ExecutionPolicy Bypass -File tools/build_android.ps1
powershell -ExecutionPolicy Bypass -File tools/test_android_motion.ps1 -Target integration_test/wenku8_images_test.dart
```

Flutter 3.29.3；pubspec 为 `0.0.19-dev.3+22`；ARM64 版本码 2022，x86_64 版本码 4022。签名保持原样，直接覆盖安装，不需要卸载。源码 ZIP 包含新增文件；tracked-changes.patch 仅包含已跟踪文件改动。交付目录同时保存测试日志、SHA256 清单与复审文档。历史 dev.1/dev.2 交付保留，不能混作本次验证证据。

已知验证边界：25 秒是单次请求超时，连续三次可能约 75 秒；未对重试注入连接故障；已下载封面/正文图片两个专用数据库分支只有代码审查，没有独立设备 fixture；未验收这本书的正文插图。若用户覆盖安装后仍全部失败，应获取那次实际错误与图片 URL，继续定位设备网络/TLS或请求状态；不要再假设封面动画就是原因，也不要用清空用户数据代替诊断。
