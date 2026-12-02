# LiteTale 0.1.3 交接给 Luna

主工程与唯一工作目录：`D:\Projects\LiteTale`；分支：`feat/expressive-sources`；版本：`0.1.3+38`。接手先运行 `git status`，保留此前尚未提交的多书源、阅读器与动效修改，不要重置或覆盖。0.1.2 的底部导航交接见 `docs/LUNA_HANDOFF_0.1.2.md`。

本轮根据用户最终反馈，**顶部不做毛玻璃**。`lib/pages/home/index_page.dart` 的发现页四个标签用实色 `surfaceContainer`、`outlineVariant` 外边框和 `outline` 竖向分隔线区分；原选中下划线保留并向上收进边框。Android 右上角改为月亮／太阳，按实际显示亮度切换 `ThemeCubit` 的 light/dark，沿用原持久化机制；非 Android 仍保留搜索图标。Android 下的搜索入口继续是现有搜索框。底部毛玻璃、书源和阅读器逻辑没有改动。

正式 APK 在 `build/releases/0.1.3/`，校验值见 `docs/releases/0.1.3.md` 和同目录的 `apk-verification.json`、`SHA256SUMS.txt`。`flutter test --no-pub` 89 项通过、2 项可选联网测试跳过。Android 35 x86_64 正式包覆盖安装、启动通过。主代理目视检查截图在 `docs/qa/0.1.3/`：profile 包的浅色竖屏、深色竖屏、浅色横屏，以及最终 release 包的标签下划线与浅色状态。模拟器最终包无法解析 `lnovel.tw`，不据此宣称书源联网成功。

`tools/build_android.ps1` 与 `tools/verify_android_apks.py` 默认版本已改为 `0.1.3+38`。禁止批量删除文件或目录。当前 APK 仍以调试证书签名；如需公开分发，须先配置专用发布密钥。
