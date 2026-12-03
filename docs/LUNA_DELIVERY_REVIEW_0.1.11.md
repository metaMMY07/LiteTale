# LiteTale 0.1.11 交付复核

复核日期：2026-10-03  
工作目录：`D:/Projects/LiteTale`  
范围：只读复核交付 APK、随包校验资料、指定实现路径和已有 QA 日志。没有构建、重跑测试、操作设备或查看实际账号凭据；只新建本报告。

## 结论

两份 APK 的 SHA-256、大小、包名、版本、ABI 和证书摘要与发布说明、`apk-verification.json`、`SHA256SUMS.txt` 一致。APK 元数据实际为 `0.1.11`，ARM64 的 versionCode 是 `2046`，x86_64 是 `4046`；两份包的签名验证和 16 KB ZIP 对齐检查通过。

指定实现与本版说明相符：轻书架正文仍由章节来源字体绘制，普通章节标题使用阅读字体；文库8网页回退有当前源和页面校验，备用结果会使旧加载失效；“我的”页和图标修改也与代码及 QA 像素记录相符。未发现本轮路径中明显跨源写入或把 WebView 登录 Cookie 回写到原生会话的代码。

交付声明需保留两项边界：文库8公网 403 和真实 WebView 推荐尚未在当前设备证明恢复；另有一处本轮之外的旧书架诊断输出风险，详见“遗留风险”。没有把基线已可工作的普通源字体描述成三源管线全面修复，也没有把实验性字形排序解码算作生产能力。

## APK 与校验资料

| 文件 | 大小 | 实测 SHA-256 | APK 内实际元数据 |
| --- | ---: | --- | --- |
| `LiteTale-0.1.11-arm64-v8a.apk` | 30,729,305 bytes | `e30d071b4871f96ad3c6c144c934406a36f35571ac75b97ca65a9f2725a616c2` | `io.github.metammy07.novels` / `0.1.11` / `2046` / `arm64-v8a` |
| `LiteTale-0.1.11-x86_64.apk` | 31,384,015 bytes | `90469151f9afd5389b6ff08e51a5409e5f6b277a0563aefc81c656a986db83e0` | `io.github.metammy07.novels` / `0.1.11` / `4046` / `x86_64` |

核对依据：

- 对两个 APK 分别运行 `Get-FileHash -Algorithm SHA256`；结果逐字节值与 `build/releases/0.1.11/apk-verification.json`、`build/releases/0.1.11/SHA256SUMS.txt` 和 `docs/releases/0.1.11.md` 相同，文件大小与 JSON 及设备验收记录相同。
- 对 APK 运行 `aapt dump badging`，确认实际包名、版本名、版本码和 native ABI，与 JSON 所列 `2046` / `4046` 相符。
- `apksigner verify --print-certs` 对两包均返回成功；证书 SHA-256 为 `583079a20081a1bedaf8c1fbdf93e92bf3cc3544e0f7246fef7b1625d9066a02`，与 JSON 和发布说明相同。证书 DN 为 `C=US, O=Android, CN=Android Debug`。
- `zipalign -c -P 16 -v 4` 对两包均显示 `Verification successful`。发布校验 JSON 另记录 ZIP 完整性及原生 ELF 16 KB 对齐通过；完整 `tools/verify_android_apks.py` 未在此次只读复核中运行。

**签名边界：** 当前证书摘要稳定并与项目记录一致，但身份名称是 Android Debug。交接记录明确这批 APK 为本地构建、未公开发布；若后续要面向公开渠道发布，需要使用受控的正式发布签名身份，不能把本地验收记录表述为已完成公开发行签名准备。

## 实现与声明复核

- **正文和标题字体：** `lib/cubits/font_settings_cubit.dart:29` 的 `resolveReaderFamily` 优先返回章节字体；`lib/pages/novel/reader_cubit.dart:380` 在分页时解析该字体，`reader_page.dart:390` 将独立的 `readerFamily` 传给 `ReaderPaperView`，而正文样式使用已加载的 `ReaderLoaded.fontFamily`。因此轻书架混淆正文保留配套章节字体，双页普通 Unicode 标题才使用阅读设置字体。阅读字体变更触发 `reloadCurrentPage`；该方法优先用匹配 aid/cid 的 `_loadedContent` 重排，只有缓存缺失时才重新请求正文。
- **字体声明边界：** `font_settings_page.dart` 明确区分普通源可选字体与轻书架加密正文使用书源字体；发布说明也记录普通轻小说百科默认宋体和用户字体在 0.1.10 基线已工作，本轮没有把既有行为称为全面修复。`build/repair-0.1.11-asset-check.log` 记录 APK 含默认宋体、不含用户字体或实验映射；我用 `aapt list` 检查 ARM64 包只列出 Material/Cupertino 图标字体和 `LXGWNeoZhiSongPlus.ttf`，没有用户 TTF。未见生产排序解码变更，相关实验仍限于 QA。
- **文库8 fallback 与源隔离：** `lib/services/wenku8_host.dart` 只接受 HTTPS 的 `wenku8.net` 根域或子域根地址及 443 端口；`wenku8_verification_page.dart` 在注入已保存 Cookie 前核对当前 WebView host。`wenku8_home_dom.dart` 检查当前页面同源、HTTPS、首页路径、跳转、挑战页、首页结构和可用书目，并只抽取书目 DOM 字段。`recommend_page.dart:107-118` 在来源仍为文库8时才接收结果，`recommend_cubit.dart:51-60` 再检查当前源并递增 generation，使旧 API 请求不能覆盖 fallback。页面从已保存会话读取 Cookie 供站内 WebView 使用；代码没有把网页登录 Cookie 写回原生数据库。
- **文库8限制：** Rust 首页仅在第一次 403 后预热同站会话并重试一次，错误类别只保留 HTTP 状态和分类，不返回原始响应正文。发布说明与交接记录仍报告公开探测遇 Cloudflare 403、模拟器没有保存文库8登录。本轮没有做联网或设备验证；夹具通过只能支持解析与状态管理，不是公网或受限接口恢复证据。
- **“我的”页：** `lib/pages/home/more_page.dart` 把六项操作放进一张卡片，以 1 dp 分隔线分行，最小行高 84 dp；宽屏内容上限 720 dp。此处属于布局实现核对，本报告没有对截图做视觉验收。
- **图标：** `tools/generate_litetale_icons.py` 以对应尺寸/类型的 iris 资源逐像素重配色，没有缩放或重画；图像尺寸及 alpha 通道由代码保留。`build/repair-0.1.11-icons.log` 记录五种非紫色前景 alpha mask 与 iris 一致、25 个密度资源尺寸一致；`asset-check` 记录紫色 foreground/legacy 像素与 0.1.10 相同。报告仅据代码与日志判断，不声称已亲自看图。

## 测试记录核对

此次只读检查了现有日志，没有重新运行测试：

- `build/repair-0.1.11-tests.log` 末行为 `+163 ~2: All tests passed!`，即 163 项通过、2 项可选联网测试跳过。
- `build/repair-0.1.11-analyze.log` 显示对 13 个目标 Dart 文件分析完成，`No issues found!`。
- `build/wenku8-fix-rust-tests.log` 为 2 passed、0 failed；`build/wenku8-fix-rust-host-tests.log` 为 1 passed、0 failed；`build/wenku8-fix-webview-tests.log` 为 13 passed。
- 设备和真实章节结果只按 `docs/qa/0.1.11/device-checks.md` 记载引用；本轮没有连接设备或独立复做这些操作。

## 对当前包交付的影响

本轮新增路径未发现明确的 source/session 混用、fallback 被旧请求覆盖或账号 Cookie 回写问题；产物校验通过。遗留书架诊断输出仍随当前包存在，影响已登录文库8书架操作的隐私评估，但不改变 APK 哈希、签名、版本码、ABI 或本地安装身份核验。现有记录将交付限定为本地、未公开版本，因此它是需跟进的既有风险；公开或跨用户分发前应先处理并重新出包。Android Debug 证书同样使当前产物只适合作为本地验收包，不能据此宣称可直接公开发行。

## 遗留风险与限制

1. **遗留书架诊断输出有账号关联隐私风险（非本轮新增，但仍在当前包里）。** `rust/src/wenku8/client.rs:1573,1593` 的 `parse_book_in_case` 遍历已登录书架时，用 `println!` 输出 checkbox 所在 `<td>` HTML；其中可能带书架条目 ID。相邻的 `client.rs:1499,1502,1515` 把错误响应前 300 字符放入返回错误文本。没有发现这里直接打印密码或 Cookie，也没有检查真实账号日志。该诊断可能令账号关联标识或错误页片段进入进程输出/错误收集。git diff 显示这些输出不属于本轮新增代码；但它随当前 APK 存在，属于已登录书架操作的隐私风险。它不影响 APK 完整性、版本或 ABI 核验；对当前本地交付应作为已知限制披露，在公开或跨用户发布前应去除或脱敏并重新构建。
2. **文库8联网恢复未验证。** 当前可确认的是 fallback 的夹具和状态逻辑；公网持续 403、真实 WebView 首页推荐、登录态下后续详情接口均不应写成已恢复。
3. **发布签名用途受限。** 当前包由 Android Debug 身份签名，当前交接说明未公开发行；面向公开渠道前需另行确认正式签名安排。
4. **visual_check（待父代理亲自看）：无待看路径。** 本审查没有打开或判断任何截图。父代理在本轮反馈已亲自检查并通过 `docs/qa/0.1.11/final-my-phone-dark.png`、`final-my-phone-light.png`、`final-my-tablet-light.png`、`final-default-song-phone.png`、`final-default-song-tablet.png`、`final-icons-phone-light-visible.png`、`final-icons-tablet-light-complete.png`；也看过未登录文库8欢迎页。这些 UI 结果不构成联网恢复证据。`final-icons-phone-dark.png` 是局部取景，不作为六色验收；完整六色以已通过的两张 light 截图为准。

文件事实以本次复核现场为准；未改生产代码、既有交付文件或设备状态，唯一新建产物为本报告。