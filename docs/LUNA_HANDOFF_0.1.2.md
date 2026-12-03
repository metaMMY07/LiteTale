# LiteTale 0.1.2 交接给 Luna

主工程与唯一工作目录：`D:\Projects\LiteTale`；分支：`feat/expressive-sources`；版本：`0.1.2+37`。接手先运行 `git status`，保留此前尚未提交的多书源、动效文档与脚本修改，不要重置或覆盖。0.1.1 的阅读器交接见 `docs/LUNA_HANDOFF_0.1.1.md`。

本轮只改 Material You 底部导航。`lib/pages/home_page.dart` 对该导航启用 `Scaffold.extendBody`，使列表真实经过底栏后方；`lib/widgets/fluid_navigation_bar.dart` 用 `ClipRect` 限定 `BackdropFilter` 模糊区域，叠加半透明主题底色与顶部细线。浅色选中态采用 `primary/onPrimary` 提高对比度；深色选中态仍用 `primaryContainer/onPrimaryContainer`。选中胶囊的纵向位置由图标槽位计算，避免再次独立调整出偏位。弹窗、全屏转场、阅读器动效和书源逻辑没有改动。

正式 APK 在 `build/releases/0.1.2/`，校验见 `docs/releases/0.1.2.md` 和同目录的 `apk-verification.json`、`SHA256SUMS.txt`。`flutter test --no-pub` 89 项通过、2 项可选联网测试跳过；改动文件 `dart analyze` 通过；Android 35 x86_64 正式包覆盖安装、启动通过。主代理目视检查截图：`docs/qa/0.1.2/light-discover.png`、`light-bookshelf.png`、`dark-my.png`。60 Hz 模拟器截图验证了底栏模糊与胶囊/图标对齐；尚未做 120 Hz 真机帧时间测试。

构建继续使用 `tools/build_android.ps1`，默认版本已改为 `0.1.2+37`；`tools/verify_android_apks.py` 默认校验该版本。禁止批量删除文件或目录。当前安装包仍以调试证书签名；如需公开分发，须先配置专用发布密钥。
