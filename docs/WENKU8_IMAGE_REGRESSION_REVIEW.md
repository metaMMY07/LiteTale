# Wenku8 图片回归审查

审查日期：2026-09-12  
审查对象：当前工作区中 `rust/src/cache_manager.rs`、`rust/src/database/entities/active/image_cache.rs`、`rust/src/wenku8/client.rs` 的最新图片修复 diff。  
审查范围：只读代码审查与既有日志取证；未修改源码、未构建、未操作设备。

## 结论

当前 diff 没有发现合入阻断。修复覆盖了旧故障的实际原因：数据库记录或下载状态存在时，不再仅凭文件存在就返回；文件必须能被完整解码，否则会继续走下载、校验、落盘和缓存 upsert。现有 Android 回归日志证明损坏文件和缺失文件都能恢复，公开 CDN 图片也能真实下载、解码并命中缓存。

《奇招百出的维多利亚》已确认书号为 `3492`。公开封面探针证明 HTTP/HTTPS 均返回 200、`image/jpeg`、16867 字节；登录后的 Android 集成测试也覆盖了 3492 的下载、缓存命中、Flutter codec 和 `CachedImage` 真实渲染，并输出通过标记。这证明公开封面到 LiteTale 图片组件的链路在该样本上正常，但没有复现用户手机首页的完整故障，因此不能据此断言缓存故障是用户手机问题的唯一根因。

## 修复判断

### 1. 缓存文件验证与恢复路径成立

`rust/src/cache_manager.rs:18-27` 将 `ImageReader::open`、格式猜测和完整 `decode` 放入 `spawn_blocking`，不会把图片解码留在 Tokio 异步 worker 上。三个已有文件来源都受验证保护：下载小说封面 `:66-75`、已下载正文图片 `:77-86`、通用 `image_cache` `:88-94`。验证失败时不会提前返回，而是落到 `:96-118` 的下载、解码、建目录、写文件和缓存保存路径。

下载响应在写入前再次解码（`:99-103`），所以 HTTP 错误页或截断响应不会被写成“成功缓存”。同一 URL 仍由 `IMAGE_LOCKS` 按 MD5 分片加锁（`:62-64`），修复没有引入同一进程内的并发覆盖路径。

### 2. 缓存记录的 upsert 方向正确

`rust/src/database/entities/active/image_cache.rs:129-145` 以 `img_url` 主键作为冲突目标，并更新 URL MD5、尺寸、文件大小和下载时间。表的主键已由现有 `m000001` 建立，不需要新增迁移。这样在损坏文件被重新下载后，旧记录能够被刷新，而不是因重复插入导致恢复请求失败。

`build/wenku8-images/device-after.log:319-321` 记录了实际执行的 `ON CONFLICT ("img_url") DO UPDATE` SQL，说明设备运行路径与代码判断一致。

### 3. CDN 请求修复范围合理

`rust/src/wenku8/client.rs:927-946` 只把三个 Wenku8 图片 CDN 主机的 HTTP URL 升级为 HTTPS，保留原始 URL 作为磁盘缓存键；这兼容已有 HTTP URL 的数据库记录，同时避免继续使用 CDN 的明文入口。请求通过 `send_idempotent_get`（`:61-79`）复用三次幂等 GET 重试，对连接、超时、请求失败以及 Wenku8 常见的 TLS 提前断开错误重试。

## 回归证据

- 旧行为：`build/wenku8-images/cache-before.log:352-380` 在把缓存文件改成 `[0,1,2]` 后仍返回原文件，断言实际值为 `[0,1,2]`，测试失败。这正是本次验证修复要消除的行为。
- 损坏和缺失恢复：`build/wenku8-images/device-after.log:392` 输出 `WENKU_CACHE_RECOVERY_OK corrupt and missing files`。对应测试在 `integration_test/wenku8_images_test.dart:42-57`，分别覆盖截断文件和暂时移走文件。
- 公开图片下载与解码：`device-after.log:423` 的 `3744` HTTP 封面和 `:454` 的 `3425` HTTPS 图片均输出 `WENKU_IMAGE_OK`；测试在 `integration_test/wenku8_images_test.dart:62-77`，读取落盘文件、用 Flutter codec 解码，并再次请求确认缓存命中。
- UI 渲染：测试 `integration_test/wenku8_images_test.dart:84-110` 还确认 3744 封面出现 `RawImage`，没有 broken-image 图标。
- 修复后整条设备测试在 `device-after.log:473-474` 输出 `All tests passed`。
- 3492 公开封面：`build/wenku8-images/victoria-http-probe.json` 记录 HTTP/HTTPS 两个 URL 均为 200、`image/jpeg`、16867 字节，JPEG magic 为 `ffd8ffe000104a4649460001`。
- 3492 组件回归：`integration_test/wenku8_images_test.dart:63-65,92-113` 将 3492 加入下载、缓存命中、Flutter codec 和 `CachedImage` 渲染；`build/wenku8-images/victoria-device.log:954`、`:1033` 分别记录图片通过和 `WENKU_VICTORIA_RENDER_OK book 3492 CachedImage`，`:1035-1036` 输出 `All tests passed`。

## 未发现阻断，但建议补齐的边界

### P2：25 秒是每次尝试的超时，不是整个 GET 的总预算

`download_image` 在 `:936-940` 为每个 request 设置 25 秒，而 helper 最多执行三次（`:62-75`）。连续三次超时的最坏等待约为 75.3 秒，调用方的集成测试却对单张公开图片设置了 35 秒超时（`integration_test/wenku8_images_test.dart:67-69`）。正常成功路径不受影响，当前日志也未出现超时；但在 CDN 持续不可用时，调用方会先超时，用户也可能长时间看到加载占位。建议后续明确“每次 25 秒”还是“整个下载 25 秒”，并为总预算写一个确定性测试。

### P2：重试测试目前只有成功路径证据

现有回归证明 HTTP CDN 图片最终能下载、能解码，但没有注入一次 `unexpected eof`、连接重置或超时来确认第二次 GET 的确发生；也没有断言 5xx/429 是否按产品预期重试。若 Wenku8 的主要故障仍是 TLS 提前关闭，建议增加一个本地一次失败、第二次成功的 HTTP fixture，验证 `send_idempotent_get` 的重试计数。

### P2：三个缓存来源中，只有通用 `image_cache` 分支有集成覆盖

代码已为已下载封面和已下载正文图片增加同样的解码验证（`cache_manager.rs:66-86`），但当前 fixture 没有构造 `novel_download.cover_download_status == 1` 或 `novel_download_picture.download_status == 1` 且文件损坏的数据库记录。建议补充最小数据库 fixture，确保这两个分支在损坏时也会落到通用重下载路径。

### P2：指定失败书已完成公开封面组件回归，但用户手机首页故障仍未复现

书号 `3492` 的公开封面已通过 HTTP/HTTPS 探针和 Android `CachedImage` 真实渲染，且日志确认下载、解码和第二次缓存命中。这个证据只覆盖公开封面组件链路；它没有覆盖用户手机首页的登录态、首页数据、特定设备存量数据库或完整页面状态，因此不能把缓存修复视为用户手机首页故障的唯一根因。后续若能取得用户手机的可复现条件，应保留 3492 作为对照样本，再分别核对首页返回数据、最终图片 URL、缓存数据库记录和落盘文件。

这些是覆盖和等待时间的改进项，不改变本轮“无合入阻断”的判断。
