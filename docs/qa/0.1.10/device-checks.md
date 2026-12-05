# 0.1.10 Android 设置移植验收

设备为本机 `emulator-5554`，Android 35，正式 x86_64 APK，包名 `io.github.metammy07.novels`。本轮始终使用 `adb install -r` 保留数据；没有卸载、清空应用或批量删除文件。ADB 辅助脚本为 `D:/Projects/LiteTale/tools/qa_settings_android.py`，使用实际 UI 标签/节点 bounds 操作，截图由主线程亲自检查。

## 最终产物

版本 `0.1.10+45`；x86_64 versionCode `4045`，ARM64 versionCode `2045`。最终构建日志 `build/settings-final-chart-apk.log`（90.3 秒）；之前的原生 host 修正构建为 `build/settings-final-apk.log`（343.0 秒）。最后一处修改让统计趋势图使用可用卡片宽度，窄屏月份仍可水平滚动。

| 文件 | SHA-256 | 字节数 |
| --- | --- | --- |
| `build/releases/0.1.10/LiteTale-0.1.10-arm64-v8a.apk` | `a4ac1c6b9a5607927e410777a6fc3bcf2d67ab48905e7a326ff1401faaa8c1e8` | 30364366 |
| `build/releases/0.1.10/LiteTale-0.1.10-x86_64.apk` | `6d8ff1eb2986e69ecae2f9e18d0c06a671f42585b8e1c279903130b0da075560` | 31021089 |

复制后的 SHA 与验证 JSON 一致。签名证书保持 `583079a20081a1bedaf8c1fbdf93e92bf3cc3544e0f7246fef7b1625d9066a02`；名称、版本、ABI、ZIP、签名和 16 KB 原生库对齐通过。校验 JSON 与 SHA256SUMS 在安装包同目录，校验日志在本 QA 目录。

最终设备元数据写入 `runtime-checks.json`：0.1.10 / 4045，1080×2400、density 420、font_scale 1.0；当前应用进程日志中 FATAL EXCEPTION、Unhandled Exception、MissingPluginException 和 E/flutter 均为 0。这个结果限于本轮设备检查，不代表所有网络与机型都没有问题。

## 实际检查

本轮功能操作先在 0.1.10 候选包完成，收尾修正后在最终包再次检查入口、统计保留、图表布局、覆盖提示、系统文件选择器及日志保存。纸张恢复和设置合并/覆盖导入实测于前一个候选；后续改动为镜像验证与统计显示，没有修改 SAF、媒体或数据库导入逻辑。

| 场景 | 实际结果 / 证据 |
| --- | --- |
| “我的 → 设置”、四组折叠 | 更新/显示/数据/关于可展开收起；`02`、`20`、`39`、`47`、`49` 截图。 |
| 主题与纸张 | 明暗模式三卡预览、背景预览与分层清楚；最终平板 `46`、`47`，手机 `49`，大字号 `53`、`54`。 |
| 汉字变体 | 选择台湾地区字形后重启保留；随后恢复跟随应用语言；`05`、`13`。这不是小说正文简繁转换。 |
| 阅读设置入口 | 实际打开排版/阅读模式/翻页等设置；`06-reader-settings-intermediate.png`。 |
| 真实阅读 | 使用公开轻小说百科的《義妹生活》实际获取目录和序章，双页正文已人工查看；`35`、`36`、`37`。离开阅读器后显示 1 次会话、55 秒；`38`。 |
| 覆盖安装/重启后统计 | 最终包仍为 1 次、55 秒；`40`、`45`。日/周/月都可切换。最终趋势图占据可用卡片宽度。 |
| 书源隔离 | 设置切换到公开书源、无需登录；`32`。统计默认当前源，切换统计筛选时各源分别显示；`55`、`56`。 |
| 快照导出与取消 | Android DocumentsUI 保存、取消均返回应用；`07`–`10`、`23`。专用 MIME 的实际文件 `/sdcard/Download/LiteTale-QA-final-0110.litetale` 不追加 `.json`；本机副本在 `build/LiteTale-QA-final-0110.litetale`。 |
| 设置导入 | 设置类别合并成功、重启保留，覆盖成功；`11`–`13`、`24`、`25`。测试未覆盖账号或阅读记录。 |
| 纸张媒体恢复 | 通过含 base64 PNG 的自有 settings 快照恢复应用内部副本，70% 强度预览正确；`26`、`27`。之后用原设置快照恢复原选择，未删除任何旧文件。 |
| 不兼容文件 | `format=lnr` 测试文件被拒绝，显示格式问题；`15-incompatible-rejected.png`。 |
| 阅读覆盖提示 | 最终包读取 reading-only 快照后明确“替换全部书源的本机阅读记录与统计”；`48` 已人工查看。按取消返回，未对设备阅读记录执行覆盖。实际跨源覆盖/保留语义由真 SQLite 测试验证。 |
| 镜像验证 | 独立域 `https://example.test` 被字段错误提示拒绝；`42`。`https://wenku8.net/` 保存后规范化为根地址并重启保留；`44`。最后恢复默认站；`43`。 |
| 日志导出 | 在最终包实际打开日志并通过 Android 保存为 `/sdcard/Download/LiteTale-QA-0110-log.txt`，拉回本机确认包含操作摘要；`50`–`52`。 |
| 手机/平板/大字号 | 平板 1920×1358、density 240；手机 1080×2400、density 420；系统 font_scale 1.6 的主题布局正常。随后恢复 font_scale 1.0。 |

## 测试与审查日志

- `settings-complete-tests.log`：完整 Flutter 测试 144 passed、2 optional network skipped。
- `settings-final-tests.log`：快照/统计/偏好/更新/布局 28 passed。
- `settings-delivery-regression-tests.log`：最后 host/布局回归 8 passed。
- `settings-backup-scope-tests.log`：Rust 快照 9 passed，包括双源 partial reading 覆盖和未选数据/账号哨兵属性保留。
- `settings-mirror-native-tests.log`：原生 host 校验 1 passed。
- `settings-final-analyze.log`、`settings-delivery-regression-analyze.log`、`settings-final-chart-analyze.log`：对应定向分析均 No issues found。
- [独立交付审查](../../LNR_SETTINGS_DELIVERY_REVIEW.md)：P1 镜像 cookie 域和 P2 覆盖提示均已复核关闭。

01–34 主要保留为过程证据；`22-settings-final-light.png` 捕获了返回转场中间帧，不能当作最终静态 UI。最终平板布局使用 `45`–`47`，手机与大字号使用 `49`、`53`、`54`。部分图标的 tooltip 不会出现在 compressed uiautomator 的 text/content-desc，日志导出按实际无标签按钮节点 bounds 操作；保存本身成功，不按脚本首次找不到 tooltip 判断功能失败。

没有使用用户账号执行本次测试；公开正文和模拟器不能代替受限登录接口或 120 Hz 真机性能验收。旧字体 bug 待用户描述，本轮未声称已修复。
