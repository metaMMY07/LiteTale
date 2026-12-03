# LiteTale dev.5 封面淡入

工作目录 `D:\Projects\LiteTale`；分支 `feat/venera-cover-fade`，Git 基线 `5ecf52c`。延续 dev.4 工作区，未重置、提交或发布。

## 用户新要求

用户现在明确允许参考 Venera-Next 重新加入封面淡入，优先跟手和即时显示。此要求覆盖之前对“封面淡入”的否定；不恢复封面 Hero 放大，也不改变正文插图显示、导航或阅读菜单动效。

## 参考证据与实现取舍

参考提交 `ca23d6dc224d4b3abce9be46e9fd8956b2588f68`：

- [lib/components/image.dart](https://github.com/CyrilPeng/Venera-Next/blob/ca23d6dc224d4b3abce9be46e9fd8956b2588f68/lib/components/image.dart)：得到 ImageInfo 后构建 RawImage，用 200 ms AnimatedSwitcher 做默认透明度转场，没有额外延时；有 ScrollAwareImageProvider 与 TickerMode 的流监听管理。同步标志存在，但未直接用于禁用动画；首次构建已有图片时 AnimatedSwitcher 自身不会为初始 child 播放转场。
- [comic_tile.dart](https://github.com/CyrilPeng/Venera-Next/blob/ca23d6dc224d4b3abce9be46e9fd8956b2588f68/lib/features/comic_widgets/comic_tile.dart)：封面使用 AnimatedImage。
- 本机 Flutter 3.29.3 标准 Image 已内置 ScrollAwareImageProvider（SDK image.dart），无需复制参考项目整套 Image 状态管理。LiteTale 保留标准 Image 与现有 CachedImageProvider，在 frameBuilder 中实现同样 200 ms、线性、首帧触发的封面透明度过渡。没有逐字复制参考实现。

`lib/widgets/cached_image.dart`：异步首帧到达前 alpha 为 0，到达后立即向 1 过渡；同步内存缓存命中直接显示；系统 disableAnimations 直接显示。URL/source 组成动画 key，回收的列表项不复用上一书籍的过渡。图片始终保留自身布局约束，淡入不阻断卡片点击。没有 Timer、人为等待或列表错峰延迟。

只 CachedImage 封面组件使用淡入；两种正文阅读器继续直接使用 CachedImageProvider，没有新增正文淡入。dev.4 的 source 分流、Referer 与缓存键保留。旧 dev.1/dev.2 文档中的“所有封面都禁止淡入”不再是最新要求。

## 验证范围

`test/cover_reveal_test.dart` 通过受控 HTTP 响应和真实解码验证：等待时可点击；首帧后 50 ms alpha 约 0.25、200 ms 为 1；淡入过程中仍可点击；尺寸不变；内存缓存再次挂载直接显示；系统移除动画直接显示。

这证明无额外显示延时以及动画时序，不等于所有真机无卡顿；本轮不声称做过帧率基准。参考仓库当前版本和本机 SDK 不同，没有照搬其 SDK 专用新 API。

构建 `0.0.19-dev.5+24`，ARM64 2024、x86_64 4024；交付目录 `artifacts/0.0.19-dev.5/final`。日志在 `build/venera-cover`。源码快照包含之前未提交修改；旧包保留。

## 实测结果

- Flutter 单元/组件测试 61 通过，2 项可选网络测试跳过；封面首帧、50 ms 中间值、200 ms 结束值、缓存立即显示、移除动画与点击响应通过真实解码测试。
- 本轮组件和相关测试静态分析通过。没有重跑或宣称整仓历史告警全部消失。
- Android 15 x86_64 profile 的完整 motion 回归通过，`device-run.log` 结束为 `All tests passed`。覆盖慢图片、详情导航、封面无 Hero 放大、正文插图、菜单、翻页与重新分页。此次设备数据是本地受控 fixture，不是书源账号实测。
- 主代理查看了最新 `cover-detail.png` 和 `reader-illustration.png`，封面和正文图片完整显示；静态截图不用于证明动画流畅度。动画中间值由上述时间断言验证。
- 初次设备命令遇到模拟器未启动，未构建或安装，记录在 `device-unavailable.log`；启动设备后执行正式回归，无卸载或清空数据。
- 双架构 release 构建通过；包名、版本、签名、ZIP 完整性、ABI 和 16 KB 对齐校验通过。x86_64 release 覆盖安装后正常冷启动，firstInstallTime 保持 `2026-09-11 19:23:03`，版本码 4024。
