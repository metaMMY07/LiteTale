# 显示设置精简审查（0.1.15）

## 结论

只读检查未发现可确认的 UI 路由或设置回调缺陷。“我的”页的“显示”入口会打开精简后的 `SettingsPage`；旧导入路径继续导出同一个实现。显示页仅有“主题与纸张、字体设置、阅读显示、汉字变体”四个入口。阅读显示页只保留文字、阅读模式、仿真翻页和页边距控件；检查范围内没有更新、语言、数据、关于、亮屏或按键操作选项。

新增显示页及主题、字体、阅读页面都使用 `LeftAlignedScrollView` 默认的无限内容宽度和手机/平板页边距；保留的控件仍调用现有 Cubit 更新方法。源码看起来没有切断字体、翻页开关或偏好保存链。本报告只做代码与测试源码检查，未运行测试、构建或设备流程，不把既有测试断言当作本轮运行结果。

## UI 路径

| 路径 | 文件位置 | 检查结果 |
| --- | --- | --- |
| Material You“我的”→“显示” | `lib/pages/home/more_page.dart:185-193` | 显示入口创建 `SettingsPage`。 |
| 旧调用方兼容路径 | `lib/pages/home/settings_page.dart:1` | 仅导出 `lib/settings/settings_page.dart`，没有保留旧版更新/数据设置页面。 |
| 显示首页 | `lib/settings/settings_page.dart:11-81` | 标题为“显示”，只有主题与纸张、字体设置、阅读显示、汉字变体四项。 |
| 子页导航 | `lib/settings/settings_page.dart:31-53` | 三个子页分别进入 `ThemePaperPage`、`FontSettingsPage`、`ReaderSettingsPage`。 |
| 阅读显示 | `lib/settings/reader_settings_page.dart:15-119` | 只展示字号、行距、段间距、阅读模式、仿真翻页和上/下/左/右边距；没有亮屏或按键操作入口。 |
| 非 Material You 的旧“更多”列表 | `lib/pages/home/more_page.dart:18-89` | 原“设置”位置也改为“显示”，同样创建 `SettingsPage`。 |

`ThemePaperPage` 的内容仍限于应用主题/配色/图标、纸张背景与文字颜色；文本字体入口进入字体页（`lib/settings/theme_paper_page.dart:52-313`）。字体页提供全局界面字体与小说阅读字体两套设置（`lib/pages/home/font_settings_page.dart:24-155`）。这些项都属于本次保留的外观或文字设置。

## 已有功能连接

- 字体入口仍指向 `FontSettingsPage`；字体页保留 `LeftAlignedScrollView`、两种字体预览、导入和恢复默认入口。`FontSettingsCubit` 仍把两类字体独立写入 `litetale.font_settings_v1`，初始化时恢复已导入文件（`lib/cubits/font_settings_cubit.dart:43-95`）。
- 仿真翻页开关仍绑定 `ReaderCurlCubit.state` 和 `curl.setEnabled`（`reader_settings_page.dart:74-86`）。该 Cubit 继续保存 `reader_page_curl_v1`，未初始化时默认为关闭；切到连续滚动阅读时开关禁用，但不会清除已保存值（`lib/cubits/reader_curl_cubit.dart:5-34`）。
- 字号、行距、段间距及四边距控件仍分别调用既有 Cubit 的保存方法（`reader_settings_page.dart:39-117`）。阅读模式选择仍调用 `ReaderTypeCubit.updateType`。汉字变体选择仍通过 `SettingsPreferencesCubit.update` 持久化，且只在持久化成功后更新 `readerHanLocale`（`settings_page.dart:57-75`、`lib/settings/settings_preferences.dart:129-163`）。
- 新页面未把全宽列表改成定宽列：显示、阅读、主题纸张、字体页均使用默认 `maxContentWidth: double.infinity` 的 `LeftAlignedScrollView`（`lib/widgets/left_aligned_scrollable.dart:7-47`）。

检查到的测试源码包含相关断言，但本轮没有执行：

- `test/more_page_layout_test.dart:12-96` 覆盖窄屏、大字和 1024 宽页面的“显示”行位置与滚动区域；该用例检查行标签和布局，没有实际点击入口。
- `test/settings_layout_test.dart:39-179` 检查显示页不再显示旧的设置/更新/数据/关于项，检查阅读页没有点击翻页、音量键、边界切章、误返和屏幕操作入口，并包含窄屏大字与平板视口的布局断言。
- `test/settings_layout_test.dart:211-299` 检查显示页子页跳转、字体页布局及平板行宽拖动断言。
- `test/reader_curl_and_accent_test.dart:34-62` 的源码覆盖仿真翻页偏好的默认关闭、保存及重建读取；`test/font_settings_test.dart` 有字体分开保存、重启恢复与字体页布局用例；`test/settings_preferences_test.dart` 覆盖汉字变体保存和写入失败行为。

以上是测试内容的静态检查，不是通过结果。

## 实际缺陷

本次审查范围内未发现可由代码确认的缺陷。未建议生产代码修改。

## 待根代理视觉验收

请在真实 UI 上检查以下页面和交互；自动化源码里的布局断言不能替代视觉验收：

1. “我的”页的“显示”入口，在手机与平板横屏下完整可见，并能打开显示页。
2. “显示”首页的四行入口、标题、行距和左右边距；滚动到底部时不被系统/应用导航栏遮挡。
3. “主题与纸张”页的主题预览、纸张预览、颜色选择和图片控件在窄屏放大字号与宽屏下的视觉布局。
4. “字体设置”页的两张预览卡、导入与恢复按钮，以及平板整行宽度和边缘拖动。
5. “阅读显示”页的全部滑块与分组；分页模式下仿真翻页开关可用，连续滚动模式下正确禁用。
6. 实际阅读器在更改模式或仿真翻页开关后的呈现，并确认退出重进后开关保持所选值。

本审查未运行测试/构建、未操作模拟器或访问网络，也未编辑生产代码。本轮只新增本报告。
