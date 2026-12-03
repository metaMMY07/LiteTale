# React Native Paper 调研与 LiteTale 适配

2026-11-07，核对 [Callstack 源码快照](https://github.com/callstack/react-native-paper/tree/c8d8bab50d7ec160ce0ed6c11919f15b53a9d5bc)。Paper 是 React Native 的 Material 组件库，交互实现依赖 React Native 的视图、事件和动画。LiteTale 已有 Flutter Material 3、动态配色和独立的 iOS 玻璃组件，适合借鉴交互行为，用本项目的组件实现。

| 值得借鉴的做法 | 在 LiteTale 的用法 |
| --- | --- |
| [Menu](https://github.com/callstack/react-native-paper/blob/c8d8bab50d7ec160ce0ed6c11919f15b53a9d5bc/src/components/Menu/Menu.tsx#L330) 和 [Portal](https://github.com/callstack/react-native-paper/blob/c8d8bab50d7ec160ce0ed6c11919f15b53a9d5bc/src/components/Portal/PortalManager.tsx)：覆盖层单独管理；菜单先测量位置，使用变换和透明度，关闭完成后清理挂载。 | 本轮把弹层退场和切源刷新分开。Android 目录保留全屏路由，只有垂直位移，退场完成才交还选章结果。后续弹层可沿用相同生命周期，避免动画过程中刷新底层。 |
| [BottomNavigation](https://github.com/callstack/react-native-paper/blob/c8d8bab50d7ec160ce0ed6c11919f15b53a9d5bc/src/components/BottomNavigation/BottomNavigation.tsx#L380)：首次进入才创建标签页，创建过的保留；隐藏标签不参与触摸和无障碍。 | 值得单独测 `HomePage` 在切源时隐藏标签的初次构建成本。若实施，应保留已加载发现页和书架的状态，以及现有毛玻璃底栏。本轮只对规则书源卡片应用按需创建。 |
| [PaperProvider](https://github.com/callstack/react-native-paper/blob/c8d8bab50d7ec160ce0ed6c11919f15b53a9d5bc/src/core/PaperProvider.tsx#L28) 与 [TouchableRipple](https://github.com/callstack/react-native-paper/blob/c8d8bab50d7ec160ce0ed6c11919f15b53a9d5bc/src/components/TouchableRipple/TouchableRipple.native.tsx#L65)：主题语义色、减少动态效果和按压反馈由共享组件统一处理。 | 后续 Android 新控件继续映射到现有 `ColorScheme` 和 `Material`/`InkWell`，统一焦点、按压和禁用态；保留当前动态色及 1.0.0 色阶。目录和 Material 选源已接入系统减少动态效果。 |
| [ListAccordion](https://github.com/callstack/react-native-paper/blob/c8d8bab50d7ec160ce0ed6c11919f15b53a9d5bc/src/components/List/ListAccordion.tsx#L221) 与 [Snackbar](https://github.com/callstack/react-native-paper/blob/c8d8bab50d7ec160ce0ed6c11919f15b53a9d5bc/src/components/Snackbar.tsx#L202)：展开状态有无障碍语义，操作提示可带一个动作。 | 可作为长分组列表和删除书签后的「撤销」参考。LiteTale 的设置分组已经标记展开状态，暂不重做；撤销需要先定义数据恢复行为，再考虑移植。 |

## 本轮改动

- Android 阅读目录从底部向上滑入全屏，返回时沿原路径下滑。沿用阅读面板的 250 ms 曲线，只移动路由，正文留在原位；保留当前章节定位、选中行和返回按钮。系统关闭动画时直接显示。iOS 目录及 Android 半屏阅读设置保持原来的交互。
- 「我的 → 书源与账号」和发现页入口共用同一个页面。导入源卡片改用同一滚动视口里的延迟列表；镜像及缓存设置保留自己的展开状态。Material 选源关闭后才提交选择，关闭弹层、浏览原站仍不会改选源。iOS 继续使用原生玻璃下拉菜单。
- Flutter 定向检查覆盖全屏目录方向和返回值时序、100 个规则的首次挂载与滚动、切源回调时序、原站入口及双平台导入。以此验证减少了首屏工作和动画期间的状态更新；实体设备帧率尚未测量。

已按要求封装 Android v1.2.3 build20：下载目录 `LiteTale-v1.2.3-build20-20261107/`，内部版本 100，ARM64 与 x86_64 的签名与 build10-r2 一致，版本、ZIP 完整性及 16 KiB 对齐通过。验证记录在 `build/qa/v1.2.3-build20-android-20261107/delivery-validation.json`。本次未封装 IPA。
