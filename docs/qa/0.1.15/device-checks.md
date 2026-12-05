# 0.1.15 Android 设备验收

Android 35 模拟器 `emulator-5554`，安装生产 x86_64 release APK，versionCode `4050`，SHA-256 `80426455087b292b3c611f1d3e4ac37f784a4e43656ca3d90d2b17b0b0c31b2b`。`adb install -r` 保留原应用数据；没有卸载或清空。

手机使用 1080×2400／420 dpi／字号 1.0，平板使用 2560×1800／320 dpi／字号 1.4。页面仍使用此前导入的全局颜真卿字体，阅读字体为默认宋体。本轮未重新导入字体，也未更改其优先级。

| 截图 | 根代理验收 |
| --- | --- |
| `phone-display.png` | 四个外观入口完整可见，整行卡片，没有旧设置总页或更新/数据入口 |
| `phone-theme-paper.png` | 主题预览、系统配色与六色图标保持正确布局 |
| `phone-fonts.png` | 全局和阅读字体两套预览及按钮完整可见 |
| `phone-reader-display.png` | 排版、阅读模式、仿真翻页与页边距排列正常，无亮屏或按键操作项 |
| `tablet-my.png` | “显示”入口文字、图标与整行布局正确 |
| `tablet-display.png` | 四行填满左右正常边距之间的整行，没有内容列限宽 |
| `tablet-reader-display.png` | 大字号下文本滑块和翻页效果正常 |
| `tablet-reader-display-scrolled.png` | 可滚至四向页边距；右侧上滑、左侧下滑均响应 |
| `tablet-wenku8-session-after-upgrade.png` | 保留 0.1.14 登录会话，重启后真实首页书单和封面正常 |

手机从显示进入主题、字体、阅读显示后均可返回。翻页开关实际切换后重启保留，测试后恢复原启用值。文库8检查未提交登录、未导出 Cookie 或账号 DOM；结束后切回轻小说百科。

自动化元数据在 `device-checks.json`，入口脚本 `tools/qa_display_android.py` 带版本和 APK 摘要校验。早期 QA 断言把“内容已全部显示、无需滚动”与“字号已经被滑出屏幕”误判为失败，修正了脚本对 Android 语义树的假设；没有为这些脚本失败修改生产代码。

相关日志：`build/display-0.1.15/phone-checks-final.log`、`tablet-checks-final.log`、`curl-preference-check.log`、`wenku8-upgrade-check.log`、`restore-check.log`。本轮没有测真实设备帧率，也没有重跑 0.1.14 的完整在线读矩阵；旧矩阵的范围和 APK 摘要在对应版本记录中单独标明。
