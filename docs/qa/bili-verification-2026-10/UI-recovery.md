# Bili 验证恢复入口与错误接线

## 改动

新增 `lib/widgets/bili_recovery_button.dart`。按钮只为 `source == SourceId.bili` 且错误为 `BiliSiteVerificationRequired` 时显示；通过 `HorizontalCoverPageRoute<bool>` 打开 `BiliVerificationPage`，只把严格的 `true` 视为成功。单次请求中会阻止重复点击，并在重试前复核组件仍挂载、当前源仍为 Bili、全局 `sourceRevision` 未变化、错误仍是原 request 对象且 request revision 与当前 revision 匹配。验证取消、切源、revision 变化或错误/request 对象更换都不会触发旧重试。

按钮接入首页推荐错误、搜索首轮/后续页错误、`ShelfCatalogPage` 错误、小说详情错误、分页 Reader 和 HTML Reader 错误。`ReaderError` 与 `HtmlReaderError` 新增可选 `cause` 并保留原错误文案；只在阅读会话仍匹配且 Bili source revision 未变化时保留 cause。详情与首页的既有 cause 在当前加载代数/源 revision 仍有效时传递；搜索使用原错误对象并由已有请求代数在切源时废弃。`ShelfCatalogPage` 仅为 Bili 错误保留 typed cause，并记录失败的是首屏还是后续页，验证后重试相同请求。Wenku8 的恢复按钮仍使用原错误文案和原回调。

`lib/widgets/source_settings.dart` 的 Bili 分支增加主动验证入口，传入当前 revision、`https://www.bilinovel.net/`、`BiliProbeKind.document` 和 `desktopSite: false`。验证成功只提示用户原站验证完成，不递增 revision，也不宣称刷新了所有页面，避免使刚接回的短期已验证页面快照因 revision 变化而失效。

新增 `test/bili_recovery_button_test.dart`，覆盖成功、取消、非 Bili 来源、非 typed 错误、切源、revision 变化、request 对象替换以及双击只启动一次验证/恢复。

## 桥复核与限制

我核对并按主代理约定使用 `BiliSiteVerificationRequired`、`BiliProbeKind` 和 `BiliVerificationPage(request:)` API；其 revision 是全局 `sourceRevision.value`。浏览器会话与验证页仍由主代理负责，没有修改 `lib/services/bili_browser.dart`、`lib/utils/bili_site_dom.dart` 或验证页。

对失败页面的重试 callback 分别回到对应原操作：Reader/详情重新加载当前内容，搜索重试当前搜索页，首页强制刷新，目录按失败页码重试。切源/换 revision 会在恢复前被拒绝；读者错误还会在产生 typed cause 前验证原阅读 session。设置里的主动验证是预检流程，仅显示完成提示，后续正常浏览/原错误页重试复用浏览器会话。

已对本次负责的 Dart 文件执行定向 `dart format`。按要求未运行 Flutter 测试、分析、安装或模拟器，也未联网、读取账号/Cookie/令牌。`bili_recovery_button_test.dart` 尚待主代理统一运行；验证页接线与最终 UI 可见性也由主代理整合验收。未覆盖实际原站验证通过率或挑战变化。
