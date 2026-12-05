# LiteTale 0.1.5 交接给 Luna

主工程为 `D:\Projects\LiteTale`，分支 `feat/expressive-sources`，版本 `0.1.5+40`。先检查 `git status`，保留 0.1.4 图标资源改动和既有未跟踪交接文档。上一版见 `docs/LUNA_HANDOFF_0.1.4.md`。

用户报告轻书架小说详情显示 `PlatformException(... read, javax.crypto.BadPaddingException ... BAD_DECRYPT)`。错误来自 Android `flutter_secure_storage` 读取本地轻书架刷新令牌，发生在详情请求之前。`lib/sources/shelf_session.dart` 现在只针对 `read` 的解密异常移除 `litetale.lns.refresh`，清除内存访问令牌并标记未登录；不启用插件的 `resetOnError`，因为该选项会清空整份安全存储。其他类型的存储故障仍向上抛出。

`lib/sources/light_novel_shelf_source.dart` 对需要登录的详情及正文请求给出 `ShelfSignInRequired`。`lib/pages/novel/novel_info_cubit.dart` 和 `novel_info_page.dart` 将该状态呈现为简短提示与“登录轻书架”按钮，登录成功后重新加载详情。`android/app/src/main/AndroidManifest.xml` 与新增的 `res/xml/backup_rules.xml`、`data_extraction_rules.xml` 排除设备绑定的加密偏好文件，避免今后云备份或设备迁移后重现该问题。旧密文无法恢复，用户需重登一次；书架和阅读数据不清除。

回归测试位于 `test/shelf_session_recovery_test.dart`。全套测试 95 项通过、2 项可选联网测试跳过；变更中的 session、source、测试文件单独 Dart analyze 无问题。小说详情原有文件仍有旧的 unused import、print 和 async gap lint，不是本轮新增。两个 APK 完整性、签名、ABI 和 16 KB 对齐通过，manifest 中可见两项备份规则。正式本地包及哈希见 `docs/releases/0.1.5.md` 和 `build/releases/0.1.5/`。Android 35 模拟器已用 `adb install -r` 从 0.1.4 升级并正常打开轻书架首页和详情；`docs/qa/0.1.5/` 留有截图。该模拟器令牌有效，真实用户设备的损坏令牌路径由平台通道和页面测试覆盖，未声称真机登录已复测。
