# 0.1.11 Android 修复验收

本机 `emulator-5554`，Android 35。正式包为 `0.1.11 / 4046`，包名 `io.github.metammy07.novels`；始终覆盖安装，未卸载或清空应用。先以 2560×1800 / density 320 检查平板双页，随后恢复手机原尺寸 1080×2400 / density 420。软件渲染模拟器不用于证明 120 Hz 真机性能。

## 产物与测试目标

- ARM64 正式包 SHA-256 `e30d071b4871f96ad3c6c144c934406a36f35571ac75b97ca65a9f2725a616c2`，30,729,305 bytes，versionCode 2046。
- x86_64 正式包 SHA-256 `90469151f9afd5389b6ff08e51a5409e5f6b277a0563aefc81c656a986db83e0`，31,384,015 bytes，versionCode 4046。
- `tools/verify_android_apks.py` 校验版本、ABI、项目签名、ZIP、原生 ELF 和 16 KB 对齐通过；复制后的校验值一致。
- profile 字体测试目标 SHA-256 `375960673df7fa0b85609cb7c4804487cc7b3c631689b1158ca0d3316a28aa5c`，日志 `build/font-repair-device-integration.log`。测试结束后正式 x86_64 APK 已覆盖该测试目标，后述实读/布局使用正式 `lib/main.dart`。

## 已完成的实际操作

| 场景 | 实际结果 / 证据 |
| --- | --- |
| 覆盖安装 | `adb install -r` 成功，设备 `versionName=0.1.11`、`versionCode=4046`。原界面字体及本机记录保留。 |
| 用户实际 TTF | 从用户 ZIP 提取 `YanZhenQingDuoBaoTaBei-2.ttf`，13,356,944 bytes，SHA-256 `0323c2797af095e4130d8103d5a8a7968a6f040665ec8d299c24f4dfb34ea773`；使用 Android DocumentsUI 分别导入全局与阅读 scope。`final-user-font-both-scopes.png`。 |
| 普通源真实正文 | 公开轻小说百科《一週一次買同學的那些事～兩個人的時間，藉口的五千元～》第一话。重新启动后实际正文与页眉呈现颜真卿字形，双页没有越界。`final-user-font-lnovel-body.png` 已由主代理亲自检查。 |
| 轻书架登录保留 | 使用已授权账号在原生登录页输入，登录后重启并确认“轻书架 · 已保存登录”。脚本 `tools/qa_shelf_login_android.py` 不保存已填表单、密码或账号截图；`final-shelf-login-saved.png` 只含通用登录状态。 |
| 轻书架实际章节 | 首页第三本《边缘人的我因换座位而被S级美少女围绕展开了秘密关系。1》，第一章「从换座位开始的校园生活」。配套章节字体使正文正确显示；默认宋体页眉正常，`final-shelf-song-header.png`。 |
| 轻书架自选标题 | 再次选回轻书架，不重复登录；同一实际章节的页眉采用已导入字体，正文仍保留来源字形。`final-shelf-imported-header.png`。两张正文/标题截图由主代理亲自检查。 |
| “我的”平板布局 | 六个条目统一行距与分隔，来源与账号后紧接设置，没有原先的额外空缺；宽屏内容居中，列表可滚动。`final-my-tablet-dark.png` 已由主代理亲自检查。 |
| “我的”手机与浅色布局 | `final-my-phone-dark.png`、`final-my-phone-light.png`、`final-my-tablet-light.png` 已由主代理亲自查看。六行间距统一、分隔清楚，宽屏最后一行可通过滚动完整访问。 |
| 图标结构 | 六种预览母版在 `icon-colorways.png`；主代理已亲自检查轮廓和下角。五种非紫色前景 alpha 一致，25 个 density 资源尺寸一致；紫色 foreground/legacy 与 0.1.10 APK 像素相同。日志 `build/repair-0.1.11-icons.log`、`build/repair-0.1.11-asset-check.log`。 |
| 正式包六色预览 | `final-icons-phone-light-visible.png` 和 `final-icons-tablet-light-complete.png` 是完整取景，主代理已查看：六色轮廓、大小与位置一致，底角完整。早先 `final-icons-*-light.png` 滚动过头，不作为完整图标验收。 |
| 独立恢复阅读宋体 | `final-reader-reset-settings.png` 显示全局仍为用户 TTF、阅读已恢复霞鹜新致宋。正式包 `final-default-song-phone.png`、`final-default-song-tablet.png` 的实际轻小说百科正文均已由主代理查看，宋体生效、页底无越界、阅读页无页码/时间/进度。 |
| 文库8未登录边界 | 模拟器没有文库8账号会话；正式 APK 展示正常欢迎/选择书源引导，`final-wenku8-home.png`。没有绕过 AuthCubit 或伪造登录状态来制造“联网成功”截图。 |

## 普通源基线与轻书架限制

0.1.10 基线实际轻小说百科章节已经能显示用户字体，恢复默认阅读 scope 后也能显示宋体；对应 `baseline-user-font-lnovel-body.png`、`baseline-default-song-lnovel-body.png`、`baseline-default-song-lnovel-tablet.png` 已人工查看。此结果不否定用户设备的反馈，只说明本机没有重现“普通源正文全部忽略阅读字体”；本次没有把本来正常的行为伪称为新增修复。

轻书架使用来源字形展示混淆正文。仅替换成普通宋体/用户 TTF 会显示错误汉字。真实 WOFF2 与短样本的排序还原属于实验，没有独立全字库依据；本版按用户稳定优先要求保留 source font，修正普通 Unicode 页眉。两张 `shelf-order-*.png` 是 QA 实验图，不是生产实现。

## 自动化结果与范围

- `build/repair-0.1.11-tests.log`：163 passed，2 optional network skipped。
- `build/repair-0.1.11-analyze.log`：13 个本次相关 Dart 文件，无问题。
- `build/font-repair-device-integration.log`：实际用户字体、OTF、中文回退、边界、曲面翻页、锚点保留、独立重置/恢复通过。末尾 `view_disposed` 是 fixture 拆除后异步截图遇到已销毁平台视图，已由捕获路径处理，测试最终通过；不把这个日志当作实读性能结论。
- Rust 首页夹具 2 passed、host 白名单 1 passed：`build/wenku8-fix-rust-tests.log`、`build/wenku8-fix-rust-host-tests.log`。WebView DOM/挑战/源切换回归 13 passed：`build/wenku8-fix-webview-tests.log`。

公开原生 Wenku8 探测仍收到 Cloudflare 403。真实 WebView 推荐和文库8账号接口未在该模拟器确认恢复；DOM/HTTP 夹具不是联网验证，也不能证明用户网络已恢复。文库8网页推荐备用仅限首页当前会话，后续书籍接口仍走既有实现。最终限制也记录在发布说明。

## 最终设备状态

QA 结束后已恢复模拟器原生 1080×2400、density 420、系统字号 1.0，不留尺寸或密度 override；应用恢复深色模式、轻小说百科源。全局用户字体保留，阅读 scope 为内置默认宋体，各源账号和已有应用数据未清空。

`final-runtime-check.json` 记录正式 0.1.11 / 4046 元数据和恢复状态。在最后一次重启、进入“我的”页的当前进程日志中，`FATAL EXCEPTION`、`Unhandled Exception`、`MissingPluginException`、`E/flutter` 均为 0；只保存计数，不保存原始日志。这个结果仅覆盖该次启动和页面检查，不表示整场 QA 或所有联网路径都不存在错误。恢复后的页面截图为 `final-restored-my-phone-dark.png`。

主代理已亲自查看本记录列出的默认/用户字体正文、轻书架两种标题、“我的”深浅色布局和六色完整图标预览。最终独立交付复核见 [Luna 报告](../../LUNA_DELIVERY_REVIEW_0.1.11.md)，其中 APK 事实与代码核查由 Luna 完成，视觉判断由主代理负责。
