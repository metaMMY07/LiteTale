# LiteTale 0.1.4 交接给 Luna

主工程 `D:\Projects\LiteTale`，分支 `feat/expressive-sources`，版本 `0.1.4+39`。接手先看 `git status`：`AGENTS.md` 的既有改动和其他历史未跟踪文档应保留。前一版交接见 `docs/LUNA_HANDOFF_0.1.3.md`。

本次只替换默认应用图标。用户提供的 `C:\Users\30622\Downloads\LiteTale.apk.1` 内七张 Android iris PNG 已导入 `android/app/src/main/res/`；`assets/icon_previews/iris.png` 同步为 APK 内的最大密度图；自适应图标背景改成纯白，其他五种配色和单色图标层未改。`tools/generate_litetale_icons.py` 对 iris 资源只检查存在并保留，不再重新绘制；需要替换默认图标时，应先更新原始 PNG，而不是运行脚本覆盖。用户附带的 TXT 只作为资源说明参考，未执行其中安装或卸载步骤。

正式包位于 `build/releases/0.1.4/`，哈希及验证结果见 `docs/releases/0.1.4.md`。89 项 Flutter 测试通过、2 项可选联网测试跳过；两个 APK 完整性、签名、ABI、16 KB 对齐通过。Android 35 x86_64 模拟器覆盖安装和启动通过，切换回默认图标后的桌面实际显示见 `docs/qa/0.1.4/launcher-iris.png`。此前模拟器选择的是湖水青，升级不会强制覆盖用户已有图标偏好；如桌面未显示紫色，需在“我的 → 阅读与外观 → 应用图标”选择鸢尾紫。
