# Wenku8_Flutter 动效调研，2026-12-01

## 固定来源与证据

- 用户指定项目：<https://github.com/mikufoxxx/Wenku8_Flutter>。
- 源码 HEAD `ebcd7f1891b54a92fc045c372974d70ec829f10a`；发行标签 `v0.5.6` 对应 `24a31d15093fbdab2131872fcfbd97d1801da98d`。相关 motion_ui/app_ui/reader_paged_view 源码与该标签相同。
- 只读参考目录：`D:/Projects/LiteTale/build/qa/wenku-motion-20261201/reference`。所用实现文件另有摘要及发行版比对脚本 `inspect_reference.py`。
- APK：`E:/Downloads/Wenku8-Flutter-v0.5.6-reference/wenku8-0.5.6-arm64-v8a.apk`，53,599,351 字节，SHA-256 `481939f995ff100fd584fdf14ecad9bbac84fafa751094ad199982bb1a18c9c6`。
- 已真实调用 REA `identify_flutter_build`，证据 `ev_062fa0031f14bfd745be6f2f983e67869ab334ca329b783f03ce7e006060582e`，确认 arm64 Flutter 引擎与 `libapp.so`，后者 SHA-256 `d37768e2b00d7ea6261316cf7dfae95dc53a8fb3d4c661f7d3d5da4cfd27e1c9`，snapshot hash `78da37fed6bf1489361a312568249f3f`。
- REA `inspect_dart_aot` 原证据 `ev_79000e7737c6a771388bb288a4924b10208654a0d9d778aeac18243fd6b12561`，summary `ev_e4ccdc9dc686dd1a2d9da2c0376a29964851ce74de95cabe3247fffd9568398a`。已取保留的 package URI 视图，证据 `ev_26535bf0d6837a3fcfe87bef5bf29cf74b275ea24d1c3a2e098bd5baf9d77d25`。字符串池有截断，不能用未返回的名字证明不存在相关实现。
- REA `inspect_android_package`（JADX）原证据 `ev_7f73244dbc4228c59bdfa8074fc7a9c2745b8aee5cb0836a57becf2794f48599`，summary `ev_beaef9e547d5021a7611b83956d9dc5c9ad79bae7dbd08050184502ea727a574`。
- 完整 MCP 返回已存 `build/qa/wenku-motion-20261201/rea-{flutter,aot,android,package-uris}.json`。这些是包内静态事实，不能当作原项目实机帧率或 Dart 业务代码反编译。尝试的受控源码命令捕获被 REA 明确拒绝：Windows PTY 无后代进程清理保证；未重复安装/配置，源码改用正常只读查询。
- 两段用户录屏采用顺序解码而非随机 seek，元数据与 contact sheets 存在同一 QA 目录。第一段约 4.34 秒；第二段约 3.07 秒。录屏显示分批文字显现、上下浮层进出，不是正文翻页样式参考。

## 源码确认的机制

1. [motion_ui.dart](https://github.com/mikufoxxx/Wenku8_Flutter/blob/24a31d15093fbdab2131872fcfbd97d1801da98d/lib/motion_ui.dart)：接触 120ms、入场 420ms、出场 320ms；文字 `easeOutCubic`；轻微越位曲线 `Cubic(.2,1.08,.34,1)`；物理弹簧 mass .64、stiffness 270、damping 19。
2. 同文件 `RevealFromTop` 与 `archive_motion.dart`：文字按不同区间做方向性裁剪揭示，小位移为横向 -10 或纵向 (-8,-6)。详情 `pages.dart` 多段内容分批揭示。它并非只有整页淡入；加载占位交接与文字显现是两个阶段。
3. [reader_chrome.dart](https://github.com/mikufoxxx/Wenku8_Flutter/blob/24a31d15093fbdab2131872fcfbd97d1801da98d/lib/reader_chrome.dart) `ReaderChromeLayer`：保留子树，位移/缩放出入屏幕；完全隐藏时取消绘制、交互与语义。原生玻璃不包整层透明度子通道，以免改变背景采样。
4. [pages.dart](https://github.com/mikufoxxx/Wenku8_Flutter/blob/24a31d15093fbdab2131872fcfbd97d1801da98d/lib/pages.dart)：阅读菜单控制器入场 420ms / 退场 320ms；底部进度条 `slide(0,1.28)`、scaleFrom .90，底部 dock `slide(0,1)`、scaleFrom .96；各自使用 settle 曲线。顶部标题使用顶部位移，附属胶囊有独立轻缩放。
5. `glass_dock.dart` 216 起：`SpringSimulation` 承接当前位置与速度；取消后不让旧完成回调把新触摸拉回旧终点。`app_ui.dart` 卡片按下约 .975/.985 并有回弹。
6. `reader_sheet_motion.dart` 是正文纸页的渲染/翻页层，不是弹出菜单。本轮不移植其正文翻页引擎，保留 LiteTale 原有翻页时长、提交状态机、选区、原生卷页。

## LiteTale 的适配

- `AppMotion` 汇总参数；`AppSpringBuilder` 使用 SDK SpringSimulation，承接中断时的速度和位置，过期 ticker 不得写回。菜单弹出、实色按压、书卡按压及 Material 阅读按钮形状统一接入。菜单实际完成以物理弹簧收敛为准，不伪称严格固定 420ms。
- 阅读上下浮层保留已挂载子树；底部从自身高度外移入并从 .96 轻缩放，玻璃不再包整层 Opacity。正文绘制区域尺寸不随菜单变化。
- AppSlider 的 Material 路径保留 SDK thumb、track、水平坐标和语义，只让纵向按压反馈弹性恢复。数值仍即时变化，松手立即提交一次；过期 revision 或取消不提交。iOS 继续原生 UISlider/SwiftUI Slider，不用自绘 thumb 覆盖液态玻璃反馈。
- 用户追加 `99ec3e3bd67eb05d23064aeec0da0d67.mp4`（12.83 秒）后，页码滑杆进一步取消整数刻度吸附：范围为 0..页数，每个等宽区间映射一页，最右端属于最后一页；底部实时预览区间对应页码。松手保留真实小数位置，异步 seek 应答不会将它拉回刻度，同页区间内移动也保留位置；外部翻页/新章节重新映射，失败返回实际位置，双页按可见 spread 确认。不引入百分比显示。此最新要求覆盖 PR #6 原本的整数回正方案。
- `ReaderContentRevealScope` 每次打开阅读只淡入一次，等待当前页面资源或原生 ready 信号。Alpha 在整张纸页外，不能写入页图缓存；菜单、seek、后续分页或排版重建不重播。首次开始保留极低非零 alpha，使离屏原生页图仍可完成绘制准备。
- 双端详情文字由 AGY 实施分段显现；追加从阅读返回详情完成后重播，详见 `docs/WENKU_DETAIL_LOADING_2026-12-01.md`。
- iOS 加载统一 Cupertino 中性辐条指示，显式按钮前景色保留；Android Expressive 沿用。
- iOS 启动图标及其背景原位淡出，直接复用底栏的 240ms/easeOut；首页首次布局/原生玻璃挂载等待和 650ms 兜底、交互隔离保留。
- 原项目许可证为 GPL v2；本轮按行为与参数重新组织 LiteTale 的 SDK 实现，没有复制 ArchiveReveal 自定义 render 引擎或页面翻页实现。

## 检查边界

Codex 的 6 个相关套件共 81 项通过，含弹簧中断/反向速度、减少动态效果、控件子树保留、滑杆过期提交、真实页面资源就绪后淡入、一次性显现和启动图标等待/淡出。17 个目标源码和测试文件分析无问题。日志位于本轮 QA 目录。

连续页码追加与 PR 阅读测试整合后，`reader_controls_test.dart` / `reader_damped_motion_test.dart` 共 26 项通过（含与上述重叠检查，不能直接相加），覆盖双端等宽页区、分数位置保留、边界页码、失败与双页应答；原 PR 的 snap-back 测试已按用户最新连续要求改为无吸附断言，原生回显与精确输入验证保留。

仅代码/Flutter 测试与录屏观察，未运行参考 APK，也未做 LiteTale iPhone/iPad/Android 实体装机，不把静态参数或 Widget 检查表述为玻璃、Cloudflare 或 120Hz 的真机验收。本轮未改版本、未封装；test5 产物不包含本轮。
