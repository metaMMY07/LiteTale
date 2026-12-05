# LiteTale 0.1.13 设备布局验收

日期：2026-10-03。根代理在 Android 35 模拟器安装最终 release 模式 x86_64 APK，完整执行路由和布局检查，并逐张查看下面全部 19 张截图。测试使用 `adb install -r`，保留原应用数据。

## 安装包与测试配置

安装版本 `0.1.13`，versionCode `4048`。从设备安装目录实算 APK SHA-256 为 `e2c1313a50a2ce44c9629f2801e13495af65114ca47c98261cfa53c098aea2dd`，与 [交付记录](../../releases/0.1.13.md) 中的最终 x86_64 包一致。

| 配置 | 物理尺寸 / 密度 | 布局尺寸 | 系统字号 |
| --- | --- | --- | --- |
| 平板 | 2560×1800 / 320 dpi | 1280×900 dp | 1.4 倍 |
| 手机 | 720×1600 / 320 dpi | 360×800 dp | 1.8 倍 |

沿用设备已经导入的界面字体和当前阅读字体，不再次导入或替换字体。本轮检验操作页布局，未重做此前字体解码或正文阅读测试。模拟器采用软件渲染，没有实际 120 Hz 硬件帧率测量。

## 检查结果与截图

主卡片、设置分组和操作行随整行可用宽度展开；平板左右保留 32 dp 正常边距。设置分组内部层级留白、局部图标、纸张缩略图、验证码及统计图例保持原尺寸。手机大字号下文字正常换行，内容可纵向滑动，没有观察到横向裁切。

| 检查页面 | 截图 | 观察结果 |
| --- | --- | --- |
| 我的 | [初始页面](tablet-my-full-width.png)、[滚动后](tablet-my-right-inset-drag.png) | 头部卡片和入口行铺满边距间宽度，最后“关于”入口完整露出。 |
| 设置 | [设置列表](tablet-settings-full-width.png) | 各组占满整行，展开与滚动正常。 |
| 主题与纸张 | [上部](tablet-theme-paper-full-width.png)、[滚动后](tablet-theme-paper-scrolled.png) | 设置行和纸张示例全宽，图标与纸张选项保持合理大小。 |
| 阅读设置 | [设置页面](tablet-reader-settings-full-width.png) | 设置分组全宽，窄项没有缩窄主卡片。 |
| 字体设置 | [上部](tablet-font-settings-full-width.png)、[滚动后](tablet-font-settings-scrolled.png) | 两种字体预览卡全宽，导入和恢复按钮可见。 |
| 统计 | [总览](tablet-statistics-full-width.png)、[趋势](tablet-statistics-trends-full-width.png) | 主统计区域全宽；当前书源没有阅读历史，零值与空态未伪造数据。 |
| 关于 | [关于页面](tablet-about-full-width.png) | 信息卡全宽，显示最终 `0.1.13+4048` 版本。 |
| 书源与账号 | [设置页面](tablet-source-settings-full-width.png) | 设置分组及镜像输入区域全宽。 |
| 文库8空登录表单 | [登录页面](tablet-wenku8-login-full-width.png) | 输入框和操作行全宽，介绍和图标局部居中；验证码网络失败仍可见，此项不代表登录成功。 |
| 数据 | [数据页面](tablet-data-settings-full-width.png) | 设置组和快照操作区全宽，未执行导入、导出或恢复。 |
| 日志 | [日志页面](tablet-logs-full-width.png) | 使用设备已有的脱敏快照操作日志检查，不导出账户或请求内容。 |
| 下载 | [空下载列表](tablet-download-empty.png) | 既有空态正常，未制造下载记录。 |
| 手机我的 | [大字号页面](phone-my-large-font.png) | 标题与条目可换行，最后入口可滚动到导航栏上方。 |
| 手机字体 | [上部](phone-font-settings-large-font.png)、[滚动后](phone-font-settings-large-font-scrolled.png) | 1.8 倍字号下预览卡和操作按钮可用，文本没有横向溢出。 |

路由与坐标结果见 [route-checks.json](route-checks.json)。可见行的路由标记全部命中。内容已经放得下的页面可能没有 Android 无障碍 `scrollable` 标志，记录中的 `scrollViewport: null` 并不表示空白页面；均已查看对应截图。

左右空白边距也属于滚动视口。在平板“我的”页面，从右边距 x=2540 px 向上滑，设置行从 `[64,1052,2496,1248]` 移到 `[64,718,2496,914]`，向上移动 334 px；从左边距 x=20 px 向下滑后恢复原位置。不是只在卡片中间才可以滚动。

## 设备检查中发现并修复的问题

首轮发现“我的”最后一个入口被外层玻璃导航栏遮挡，最大滚动位置仍无法完全显示。`more_page.dart` 的末尾留白已计入 `extendBody` 继承的导航高度；既有 My 布局测试加入叠放导航栏并断言末行完整可见。3 项手机/平板回归通过，相关两个文件分析无问题，然后重建并安装最终 APK，完整设备检查通过。

早期脚本还遇到无障碍离屏行被误认为可点击、已放下内容不带滚动标记及一次 Android 输入注入失败。QA 工具现只点完整可见操作行，排除底部导航覆盖区，内容放得下时允许没有滚动标志，只有输入注入异常最多重试三次。早期日志保留，最终成功记录为 `build/full-width-0.1.13/device-layout-qa-final.log`，不能用旧失败截图代表最终包。

## 验证边界与恢复

账户详情、轻书架登录及有内容的下载详情未在此次设备流程中访问，以免改变已有会话或制造数据；它们的全宽实现已经过 Luna 源码复核，共享 list/sliver 容器的布局及边距手势有回归测试。不把这些静态检查写成已经逐页设备实测。

文库8原生接口仍存在 Cloudflare 403，空登录表单截图也显示验证码下载失败。本轮布局检查没有修复其网络可用性，不能宣称文库8 API 已恢复。继承的首页请求、DOM 解析及传输研究见交付记录。

测试结束后恢复原物理显示 1080×2400、密度 420、字号 1.0、`accelerometer_rotation=1`、`user_rotation=0`，取消显示覆盖并切回原轻小说百科书源。没有退出账号、填写凭据或修改字体。恢复后的当前应用进程正常运行，内存内检查日志未发现崩溃或布局溢出消息；只记录计数，不保存原始日志。状态和安装包指纹见 `route-checks.json`，恢复日志为 `build/full-width-0.1.13/device-final-state.log`。

全量 Flutter 回归先通过 169 项，2 项可选联网跳过；随后导航栏留白补丁的 3 项相关回归通过。没有在无进一步修改的情况下重复全部测试。最终构建和包检查日志为 `release-build-final.log`、`apk-check-final.log`；22 个整合文件的冻结摘要为 `build/full-width-0.1.13/integration-source-hashes.json`。此次没有重置、清理、批量删除或公开发布。
