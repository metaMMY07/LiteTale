# S2 registry 与 adapter 复核

> 主代理最终补充：已加入持久 ID→origin 记录，自定义规则移除后仍禁止同 ID 改装到另一网站；相应红回归现已通过。全量 Flutter 为 325 项通过、6 项可选联网未启用。本文保留 Luna 初审时的 9/10 与原始发现，最终结果见 INTEGRATION.md。

日期：2026-10-13  
范围：新增规则源 registry、BookSource adapter 与现有 source ID 路由。只新增本报告和 `test/rule_source_registry_test.dart`；主代理实现文件保持只读。

## 检查结果

使用注入的 registry read/write 函数及 `RuleSourceEngine` fixture transport，新增 10 项离线集成测试，覆盖：

- 混合导入中保留可用源，并分别报告重复 ID 和未知 schema 版本；有效项可安装。
- 已安装状态下同 ID 跨 origin 替换被拒绝且不触发保存；存储写入失败时内存规则与已保存配置保持旧值，之后可继续写入。
- 并发 install、rename、disable 按调用顺序落盘。
- disable 后重建 registry 能恢复规则、原 ID 与 disabled 状态；普通源 remove 不会改写 `src:<sourceId>:<base64url(bookUrl)>` 书籍 ID。bundled 源的移除标记能在重建后阻止其重新出现。
- 相同 book URL 在不同规则源下生成隔离 ID；`ruleBookUrl` 拒绝用错误 source ID 解码，`sourceOf('unknown:42')` 明确抛错，不会回退到文库8。无冒号的遗留编号仍路由文库8。
- 注入离线 HTML 对 `RuleBookSource` 的 discover、detail、catalog、chapter 做端到端映射，检查相对封面/章节 URL、图片标记与段落边界。
- alpha/beta 交错搜索分页保持各自 next URL；目录 next URL 循环从 adapter 公开为 `RuleSourcePaginationException`。

## 桥复核

| 文件 | 检查与实际结果 |
|---|---|
| `test/rule_source_registry_test.dart` | 最新 `flutter test --no-pub test/rule_source_registry_test.dart`：9 项通过、1 项失败。失败断言位于 `rejects same-id cross-origin replacement without changing config` 的 remove 后重装分支；同 ID 从 `https://first.example/` 移除后，可以改装为 `https://second.example/`，`install` 实际正常返回而非抛 `StateError`。前一轮 10 项曾通过；当时尚未加入这条新增的删除后回归。最初另有一次测试替身错误：reload 后 registry 的 no-op writer 没更新 backing string；修正 writer 后旧测试全绿，这不是产品失败。 |
| `lib/sources/rule_source_registry.dart` | 只读复核。安装状态下 origin 保护、写入成功后再提交内存状态、串行 `_writes` 和 bundled 删除墓碑均通过；发现自定义源 remove 会丢失 origin 约束，删除后同 ID 跨域重装能成功。建议为被移除的自定义 ID 持久化 origin 墓碑（与 bundled 墓碑分别处理），或使用其他不可绕过删除的 origin 关联校验；跨域时要求另存新 ID。没有修改 registry。 |
| `lib/sources/rule_book_source.dart` | 只读复核。通过注入 transport 验证 DTO 转换、稳定源隔离 ID、相对链接、章节正文图片/段落转换、查询分页缓存和循环错误。未发现本轮需主代理修复的行为。 |
| `lib/sources/book_source.dart`、`lib/sources/source_api.dart` | 只读检查 ID 前缀与 source adapter 注册代码。测试验证 `sourceOf` 对未知冒号前缀拒绝回退；没有调用依赖全局数据库/rootBundle 的生产 `loadSourceSelection()`。 |

## 接入方式与边界

注册层可注入 `RuleSourceRegistry(read: ..., write: ...)` 做离线测试；应用侧 `load()` 后用 `inspectSourceImport(raw)` 展示每项成功/错误，再将用户选择的 `definition` 列表交给 `install(...)`。运行时 adapter 使用 `RuleBookSource(definition, engine: RuleSourceEngine(definition, transport: ...))`；正式接入省略 transport 即用默认 HTTP transport。adapter 生成的书籍/章节 ID 应原样保存并通过 `ruleBookUrl(id, sourceId)` 解码，不要用目录数字序号代替章节 URL。

本次 reload 验证通过创建新 registry 实例读取持久化 JSON，模拟进程重建。`load()` 本身缓存首次 Future；同一实例重复调用不会重新读取外部存储，因此需要热重载时应另加明确 reload API。删除自定义规则只移除规则配置，不删除书架/历史等外部数据；同 ID、同源重新导入可继续关联稳定的 `sourceId + bookUrl` ID，但当前没有保留已删除自定义源的 origin，导致同 ID 异源重装会让旧 URL 记录无法由新规则读取。该缺口已留作红回归并报告主代理。

所有网络请求均由本地 fixture transport 响应，没有访问在线网站；没有运行 APK/设备测试或 Flutter 全量测试。fixture 结果仅证明规则解析与 adapter 接线，不代表候选网站可用。
