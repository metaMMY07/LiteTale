# Luna 交接：LiteTale 0.1.11

工作目录 `D:/Projects/LiteTale`，分支 `feat/expressive-sources`，版本 `0.1.11+46`。保留全部既有修改，未 reset、clean、批量删除、创建提交或公开发布。旧 C 盘任务目录不用于继续开发。

## 用户范围与最终取舍

本轮处理文库8首页 403、正文/标题字体、我的页间距、五种非紫色图标。用户追加真实颜真卿 ZIP，并要求轻书架无法稳定换字体时以稳定优先、说明限制。最终没有启用未经独立字表验证的 Unicode 排序还原。

- 全局与阅读 scope 相互独立，轻小说百科实读确认实际 TTF 和默认宋体能够生效；文库8字体路径无 source font，相关渲染/重排夹具通过，受限联网仍未验证恢复。
- 轻书架混淆正文继续使用 `SourceChapter.fontFamily`；双页普通目录标题单独使用 `FontSettingsState.readerFamily`。实际授权账号登录、重启保留和真实章节已检查，默认/自选字体页眉不再乱码。
- 文库8原生首页保留合法 host 与 Cookie，单次 403 同站预热再重试；错误不展示原始堆栈。WebView 从已验证同源首页最小 DOM 读取书目，不回写网页 Cookie，不读取账户表单，不替代后续全站接口。公网 403 尚存，不能宣称完全恢复。
- 五种色板按对应 iris PNG 只重新配色；不能重画、缩放或重新裁切紫色母版。我的页统一卡片/分隔、行高和间距。

## 生产修改入口

| 路径 | 本轮内容 |
| --- | --- |
| `lib/widgets/reader_paper_view.dart` | `titleFontFamily` 独立于正文混淆字形，fallback 内置字体。 |
| `lib/pages/novel/reader_page.dart` | 传入阅读设置字体作为标题；现有换字体重排和 curl 图片更新保留。 |
| `lib/pages/home/font_settings_page.dart` | 明确加密正文与普通源字体适用范围。 |
| `rust/src/wenku8/client.rs` | Referer、同域会话预热、一次重试、响应类别；Rust fixture。 |
| `lib/utils/wenku8_network_error.dart` | 简短错误和验证入口判定。 |
| `lib/utils/wenku8_home_dom.dart` | 最小 DOM 提取、同源/页面/挑战/结构校验，selector 与 Rust 首页一致。 |
| `lib/widgets/wenku8_verification_page.dart`、`wenku_webview.dart` | 页面加载、同源 Cookie 预置前验证当前位置、提取与返回书目。 |
| `lib/pages/home/recommend_{cubit,page}.dart` | 当前源守卫、旧请求失效、备用流提示。 |
| `lib/pages/home/more_page.dart` | 六个条目统一 card、divider、minHeight 84 dp，宽屏最大 720 dp。 |
| `tools/generate_litetale_icons.py` 与 launcher/preview PNG | 读取每种类型/密度的 iris 资产直接配色，保留 alpha/大小。 |
| `pubspec.yaml`、构建/校验脚本 | 0.1.11+46；既有 FRB Dart 仅标准格式化，未新增字体解码 API。 |

`rust/src/api/font.rs` 没有本轮生产变更。不要将 `build/font-diagnosis/` 中候选 TTF、排序分析或短样本搬进生产。用户 TTF 仅用于设备 QA，不随 APK 分发。

## 产物与验证

正式 APK 在 `build/releases/0.1.11/`，两种 ABI 的 SHA、签名及 16 KB 结果由 `apk-verification.json` 和 `SHA256SUMS.txt` 固定，见 [发布记录](releases/0.1.11.md)。完整测试 163 passed/2 optional skipped；13 文件定向分析无问题。Android 字体 profile 测试通过后已恢复正式 `lib/main.dart` APK，覆盖安装的设备版本为 0.1.11/4046。

根代理实际视觉检查与设备操作见 [设备记录](qa/0.1.11/device-checks.md)。不把软件渲染模拟器当成 120 Hz 性能验证。全屏水平覆盖、空白不透明 curl 背面、原生曲面文字变形、双页、旋转锚点和沉浸阅读均沿用现有实现。

构建：`build/repair-0.1.11-release.log`（269.9 秒）。整体 Flutter：`build/repair-0.1.11-tests.log`；分析：`build/repair-0.1.11-analyze.log`；设备 font：`build/font-repair-device-integration.log`。图标像素和资产：`build/repair-0.1.11-icons.log`、`build/repair-0.1.11-asset-check.log`。

## 已完成委派

- [字体诊断](FONT_BUG_DIAGNOSIS_0.1.11.md)：源码链路、真实 WOFF2、独立基线缺失。
- [官方 API 核查](SHELF_UNICODE_API_REVIEW_0.1.11.md) 与 [排序风险独立复核](SHELF_GLYPH_ORDER_REVIEW_0.1.11.md)：普通 Unicode API 未确认，Convert 仅简繁，UseGzip 为压缩。
- [文库8修复复核](WENKU8_FIX_REVIEW_0.1.11.md)：Rust 请求夹具与网页 fallback。
- [图标与间距复核](ICONS_SPACING_REVIEW_0.1.11.md)：五种配色保持紫色几何、三种布局视口。根代理另核对了 legacy SHA 字符笔误，并从 0.1.10 APK 比对紫色前景/legacy 像素相同。
- [独立交付复核](LUNA_DELIVERY_REVIEW_0.1.11.md)：Luna 对成品 APK 实算 SHA/大小，检查实际版本/ABI/证书与对齐，并复核源隔离、字体优先级和现有测试日志；未重复构建、测试或操作设备。遗留书架诊断输出和本地签名用途单独记录，未误归因于本轮改动。

最终正式包的默认宋体和实际用户 TTF、轻书架标题、深浅色“我的”页及六色完整图标预览已由根代理亲自查看。QA 结束恢复手机原始尺寸/密度、深色模式，保留应用数据；最后启动与“我的”页检查的当前进程错误标记计数为 0，范围见 `docs/qa/0.1.11/final-runtime-check.json`，不能扩展为全站联网成功声明。

上述任务的实现与检测已完成，接手不要重复派活或重复构建。需要扩展轻书架阅读字体时，应先取得独立完整字表/原字体金标准；当前短样本和排序推断不够。文库8恢复需在有原生登录和相应网络的设备上继续验证，不应伪造账号状态或把空 DOM 当成成功。
