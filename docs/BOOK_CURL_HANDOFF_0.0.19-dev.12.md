# LiteTale 0.0.19-dev.12 图标、配色与仿书翻页交接

> 历史交接。用户已反馈此版背面文字与手势形状不符合预期；后续改动见 `docs/BOOK_CURL_HANDOFF_0.0.19-dev.13.md`。

工程 `D:\Projects\LiteTale`，分支 `feat/expressive-sources`，版本 `0.0.19-dev.12+31`。接手前检查 `git status`；前几版书源、图片、阅读器及全屏路由仍在未提交工作区，不能重置。dev.11 安装包保留在 `build/releases/0.0.19-dev.11/`。

## 需求与实现

- 根据用户提供的图标图，`android/app/src/main/res/` 和 `docs/litetale-app-icon.svg` 改为 `#141118` 深色底、`#D0BDFD` 浅紫圆角书本、深色书签缺口。Android adaptive icon 的单色图层仍在，系统主题图标继续生效。
- 应用配色原有“跟随系统壁纸”及六种预设色继续可用。`AppColorSettings` 增加颜色选择器；任意不透明 RGB 色以 `custom:#RRGGBB` 保存到现有 `app_accent_v1` 属性，通过 `appAccentSeed` 进入 Material You 色板。无效存储值不会应用。
- `ReaderCurlCubit` 将 `reader_page_curl_v1` 持久化，默认关闭。全局“设置 → 阅读器设置”和普通阅读器内部设置都有同一个开关。HTML 阅读器是滚动阅读，开关仅作用于普通分页阅读器。
- `PageCurlView` 在普通阅读器里用曲线裁切、背面水平镜像和折痕阴影实现跟手拖动；背面纸张始终不透明，只有镜像内容以较低不透明度绘制，避免目标页正文从纸下透出并和背面文字重叠。松手按距离/速度完成或退回。竖屏背面用上一页（首附近回退为现有页），横屏背面用下一页（末附近回退为现有页）。点击和音量键也能触发翻动；禁用系统动画时保留直接跳页。用户关闭开关后返回原 `PageView`，旧封面动画没有恢复。
- 当前页、目标页和背面页各自有 `RepaintBoundary`；拖动进度只更新裁切与阴影，不在每帧重排正文。改变窗口尺寸或旋转时重新分页，并以当前页起始字符偏移尽量维持阅读位置。横屏仍沿用现有单页排版，尚不是 Apple Books 的左右双页书脊布局；这一点需要后续视觉迭代，不要将其写成已实现。

参考文章：[PTQBookPageView 使用介绍](https://juejin.cn/post/7236281103221375033) 和 [原作者仓库](https://github.com/FantasticPornTaiQiang/PTQFlipper)。该组件基于 Jetpack Compose，工程继续使用 Flutter；本版使用自有实现，没有引入 Compose 依赖或复制其源码。图片中指定的竖屏/横屏背面内容由本工程额外处理。

## 验证与后续

- `flutter test --no-pub`：84 项通过、2 项可选联网测试跳过。新增测试覆盖开关默认关闭与持久化、自选色与设置入口、竖/横屏背面来源、纸张不透出目标页、拖动取消、内容不在每帧重建、点击手势可抵达阅读器。
- 本次修正的 Dart 文件静态分析无问题。组件中间帧截图在 `build/reader-curl/portrait-mid-turn.png` 和 `landscape-mid-turn.png`；实际小说正文中间帧在 `build/reader-curl/dev12-curl-mid-opaque.png`，由主代理目视核验：折页纸面不透下层正文，背面镜像文字变浅。测试环境以 Ahem 字体绘制文字矩形，仅用于验证裁切与背面来源。
- Android 包校验与模拟器验收见 `docs/releases/0.0.19-dev.12.md`、`build/reader-curl/apk-verification.json`。120 Hz 目标设备帧时间尚需实机验证；模拟器仅验证功能和视觉方向。
