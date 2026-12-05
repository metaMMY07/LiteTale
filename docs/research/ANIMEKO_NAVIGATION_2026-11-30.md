# Animeko 页面转场调研与 LiteTale 适配

用户要求 Android、iOS 整页切换参考本次视频，保留点击书封面的共享动画。不是阅读正文翻页，也不更改阅读页控制器、卷页或章节定位。

## 证据与范围

- 官方项目 https://github.com/open-ani/animeko ，固定 `v6.4.1`，实际提交 `0aec07af6b4e04ff2a500170ea93368a7ee7ac25`（annotated tag 对象 `623b50213e2e2e35d8281d7b9546bec051780577`）。
- 官方发布 APK `ani-6.4.1-arm64-v8a.apk` 放在 `E:/Downloads/Animeko-6.4.1-reference/`，SHA-256 `0999f247b97a7d7fa251695cad84cdb98ec8ff95d5bc4f426d2cc05aecdb09c4`。
- REA/JADX 静态检查包名 `me.him188.ani`、版本 `6.4.1`、内部 `50406`；未运行 APK，未验证 APK 签名，也没有把用户 iOS 录屏认定为这个 APK 的运行证据。
- REA `NavigationMotionScheme.Companion.calculate(boolean)` 反编译确认为旧页 `tween(200)` 退出，新页 `tween(400,200)` 进入。证据 `ev_c600be771c3aebe1f731a3aabfb84e9723fad6fddc55f8fbf197e888a6dbc855`，完整返回保留在本机 `build/qa/animeko-motion-20261130/rea-calculate.json`。
- REA 静态初始化的 smali 确认分别取 `EmphasizedDecelerateEasing` 与 `EmphasizedAccelerateEasing`。源码 `MaterialEasing.kt` 给出参数，未凭录像猜曲线。
- 用户录屏 2 搜索页进入/返回、录屏 3 详情返回与进入均呈现短位移和淡出后淡入。逐帧图保留在上述 QA 目录，不将截图当作本机真机性能验收。

## 原项目实现

固定版本路径均相对于官方仓库：

- `app/shared/ui-foundation/src/commonMain/kotlin/ui/foundation/animation/NavigationMotionScheme.kt`：紧凑布局水平位移为页面宽 `1/16`，旧页先向左退出，新页再从右进入；返回方向相反。宽布局只渐变。
- `app/shared/ui-foundation/src/commonMain/kotlin/ui/foundation/theme/AppTheme.kt` 的 `EasingDurations`：退出 200ms，进入 400ms。
- `app/shared/ui-foundation/src/commonMain/kotlin/ui/foundation/animation/MaterialEasing.kt`：退出 cubic `(0.3,0,0.8,0.15)`，进入 cubic `(0.05,0.7,0.1,1)`。
- `app/shared/src/commonMain/kotlin/ui/main/AniAppContent.kt`：`NavDisplay` 的 push、pop、predictive pop 均接同一 motion scheme。

这是 Compose 导航的分段淡入淡出，不能只把旧 Cupertino 全屏水平移动调成另一条曲线来复现。LiteTale 采用既有 Flutter 动画能力适配行为和参数，没有引入 Kotlin/Compose 或新动画库，也未复制 Animeko 的业务源码。

## LiteTale 实施

- `page_slide_fade.dart` 共用 600ms 线性时间轴，初段 200ms 淡出、后段 400ms 淡入，短水平位移。两个页面分别消费 primary/secondary 动画，部分进入后返回沿当前显示帧反向接续。
- Android、iOS 普通导航及主题中的直接 `MaterialPageRoute` 统一使用上述效果；桌面保持原转场。LiteTale 的平板同样使用短位移，保持本次双端手感一致，此处不照搬 Animeko 宽布局只淡入淡出的策略。
- 保留 iOS Cupertino 边缘手势识别器。2026-12-01 按用户追加要求，拖动及松手收尾改为按手势进度采样同一短滑渐变 pop 时间轴，覆盖原先的整屏位移分支；整个树保持挂载，避免开始手势时重建玻璃平台视图。减少动态效果时不画程序转场，但仍能侧滑返回。圆角与补色修复见 [本轮记录](../IOS_INTERACTIVE_FADE_CORNERS_2026-12-01.md)。
- 原生玻璃仍使用原有有界挂载等待（最多 100ms），迟到的 UIKit 回调不得在移动中叠画新旧表面。
- 已挂载底栏在普通页面保持固定。进入阅读页时按相同阶段渐隐、返回渐现；交互侧滑继续按阅读页的实际几何裁切。不会保留与新淡入淡出不符的旧整屏覆盖遮罩。
- `BookCoverRoute`、`BookCoverHeroController`、解码图片与 source/revision 隔离均保留。封面继续在独立 Hero overlay 里飞行，不跟随页面透明度消失。正文翻页没有改动。

## 验证

本机运行针对性 Flutter 检查，结果见本轮整合记录。测试确认共享图片 push/pop、iOS 侧滑取消与完成、快速进退、减少动态效果、底栏/玻璃挂载状态；不能据此宣称 iPhone 或 Android 真机帧率与最终材质已经验收。
