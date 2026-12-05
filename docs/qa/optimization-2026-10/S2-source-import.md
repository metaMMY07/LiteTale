# S1/S2：书源注册与导入最终整合

2026-10-13，LiteTale 0.1.18。首轮规则导入验收为+53，升级保持验收为+54，最终交付为+55。主工程 `D:/Projects/LiteTale`。

原有 wenku8、lightNovelShelf、lnovel 标识和书籍 ID 保留；规则源使用稳定 ID，书籍/章节编码为 `src:<sourceId>:<base64url(absoluteUrl)>`。未知来源、停用或移除规则明确报错，不回退到文库8。一次只选用一个来源，原有账号仍由各自适配器管理；公开规则不读取其凭据。

在“我的 → 书源与账号 → 添加与管理书源”接入本地文件和 HTTPS 直达 JSON 链接。预览逐项显示能力及不兼容原因，可以部分选择、替换或另存；写入成功后才更新注册状态。支持改名、启用/停用、移除，移除不清阅读记录。ID 与原站关联在移除后仍持久保存，防止另一站点接管原书籍记录。一次导入最多 100 项、2 MB；链接下载最多 15 秒且拒绝跳转。

规则格式为 LiteTale JSON v1，支持 CSS 与有限 JSONPath、相对链接、UTF-8/GBK、目录和正文分页、HTML 插图。阅读（Legado）只兼容列明的 CSS/JSON 子集；JS、XPath 扩展、登录/加密和任意请求头不执行。规则默认 10s/请求、30s/操作、2 MiB/响应、12 页与 4 次重定向，限制同源跳转并检测循环。网页图片地址不等同于图片二进制已验证。

## 实际验收

- `rule_source_registry_test.dart`：10 项通过。覆盖部分导入、重复/未知版本、跨站 ID 替换及移除后重用、写入失败保留旧规则、并发顺序、停用/重启、内置移除持久化、旧 ID 兼容和适配器分页错误。
- `rule_source_engine_test.dart`：16 项通过。覆盖 CSS/JSON 提取、中文/GBK、链接解析、分页、响应和时限、跳转、脚本拒绝、Legado 稳定 ID 与公开域名校验。
- `rule_source_pagination_test.dart`：3 项通过。补充条目自身 `css::scope`、同站 HTTPS 链接升级、精确“下一页”文字、查询分页乱序隔离。
- `rule_import_preview_test.dart`：实际 widget 预览、保存及重复项再导入通过。首次发现保存后 dropdown value 不在选项内，已修复并补测试。
- 首轮规则整合 Flutter 325 项通过、6 项可选联网跳过；最终含哔哩适配器全量336项通过、7项可选联网跳过，30个变更目标静态分析无问题（`flutter-release55.log`、`analyze-release55.log`）。
- Android API35 安装版使用真实 DocumentsUI 选择 `LiteTale-SF-example.json`，显示预览、导入成功，重启后可选择“SF轻小说（导入示例）”。主代理复核 `device/import-preview.png`、`import-persisted-selected.png` 和 `source-management.png`。

HTTPS 链接导入也已在 Android 安装版实际通过：从公开 HTTPS echo 服务读取自有无凭据 JSON 样例，显示“SF轻小说（链接示例）”预览，保存并在重启后找到该规则。证据为 `device/import-link-result.json`、`link-import-preview.png`。这是实际 TLS 下载/UI 接线验证，不代表任意第三方分享链接均兼容。软件模拟器一次注入长 URL 丢失键事件，QA 改为分段输入后完整地址校验通过；没有因此改变产品导入实现。最终选择保持另在安装升级后的 dropdown 验收中核对。

+54实际升级后，使用dropdown分别选中本地与HTTPS两个导入源并各自重启，首页显示对应来源名称及真实SF封面。主代理已复核 `device/upgrade54/file-source-after-upgrade.png`、`link-source-after-upgrade.png` 和 `import-retained-result.json`，补足早期仅点击管理条目无法证明选中生效的问题。+55的最终安装结论汇总至 INTEGRATION.md。

## 文件与边界

注册/适配：`lib/sources/book_source.dart`、`source_api.dart`、`rule_source_registry.dart`、`rule_book_source.dart`。规则执行：`lib/sources/rules/`。UI：`lib/settings/rule_source_manager.dart`、`lib/widgets/source_settings.dart`。用户说明和示例：`docs/BOOK_SOURCE_IMPORT.md`、`docs/book_sources/SF-lightnovel-example.json`。

没有承诺完整兼容所有阅读源；新规则首版不提供账号登录。字面私网地址和跨源跳转被拒绝，但 DNS 重绑定尚无平台连接固定防护。规则移除不删除旧记录，原账号历史数据库语义未迁移。具体桥审查及原始失败保留在 S2-rule-engine.md 与 S2-registry-review.md。
