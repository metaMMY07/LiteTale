# 全宽操作页只读复核 0.1.13

日期：2026-10-03  
工作区版本：`0.1.13+48`

本次只读检查冻结后的页面代码和既有布局测试，没有修改生产文件、测试或工具，也没有运行测试、构建、联网或操作设备。根代理正在完成剩余设备截图检查；本报告不代替最终视觉验收。

## 结论

操作页共享滚动器已取消默认内容限宽：`LeftAlignedScrollView`、`LeftAlignedListView` 和 `LeftAlignedCustomScrollView` 的 `maxContentWidth` 均默认为 `double.infinity`（[left_aligned_scrollable.dart](../lib/widgets/left_aligned_scrollable.dart):11,64,114）。三者分别用 `constraints.maxWidth - inset * 2` 算内容列宽（同文件 35,89,138 行），页面滚动视口仍覆盖整行。检索“我的”及其下属页面，没有发现仍向这些容器传入 `maxContentWidth` 的页面调用点；页面主体普遍使用 `CrossAxisAlignment.stretch`，主卡片、表单行和设置分组据此占满可用列宽。

## 页面逐项核对

| 页面入口 | 当前宽度证据 | 判断 |
| --- | --- | --- |
| “我的”与旧版“更多” | [more_page.dart](../lib/pages/home/more_page.dart):26-29、215-222 两种入口都用全宽滚动器并拉伸 Column；新页卡片 `margin: EdgeInsets.zero`（228 行），入口行只有 `minHeight: 84`（135-139 行） | 没有页级限宽，主卡片与入口行跟随全行内容宽度。手机水平内边距为 20 dp、平板 32 dp（216-217 行）。 |
| 设置主列表 | [settings_page.dart](../lib/settings/settings_page.dart):94-97 使用全宽滚动器和拉伸 Column | 设置分组随可用宽度展开；没有页级 maxWidth。 |
| 主题与纸张 | [theme_paper_page.dart](../lib/settings/theme_paper_page.dart):54-58 使用全宽滚动器和拉伸 Column；色彩选项横排采用 `Expanded`（60-75 行） | 纸张缩略图单独限制为 116 dp（394-401 行），是书页比例预览，不限制页面卡片。纸张示例和分段控件保留普通 16 dp 内边距。 |
| 阅读设置 | [reader_settings_page.dart](../lib/settings/reader_settings_page.dart):37-40 使用全宽滚动器和拉伸 Column | 操作分组没有单独宽度上限。 |
| 字体设置 | [font_settings_page.dart](../lib/pages/home/font_settings_page.dart):44-49 使用全宽滚动器和拉伸 Column；预览卡容器显式 `width: double.infinity`（102-108 行） | 预览卡随整行伸展，字体和导入操作没有页级限宽。 |
| 书源与账号 | [source_settings_page.dart](../lib/settings/source_settings_page.dart):30-34 使用全宽滚动器和拉伸 Column；书源镜像输入框与操作位于设置分组中（44-75 行） | 主卡片及其输入操作没有页级限宽。 |
| 账户详情 | [account_page.dart](../lib/pages/home/account_page.dart):43-49 使用全宽滚动器和拉伸 Column | 错误、加载和未找到用户时的 `Center` 是状态页；详情行的 80 dp（128 行）只留给字段名，不限制整行。 |
| 数据与日志 | [data_settings_page.dart](../lib/settings/data_settings_page.dart):168-172 使用全宽滚动器和拉伸 Column；[logs_page.dart](../lib/settings/logs_page.dart):56、62 分别用全宽滚动器和全宽惰性列表 | 空日志提示和加载态的局部居中不影响操作列表宽度。 |
| 统计总览与趋势 | [reading_statistics_page.dart](../lib/settings/reading_statistics_page.dart):110-115、292-296 使用全宽滚动器和拉伸 Column | 主统计卡和趋势图没有页级限宽。概览指标按卡片宽度排为两列/三列（385-411 行），属于指标网格；图例标签上限 140 dp（721 行），均为局部内容尺寸。趋势筛选按钮局部居中（298-318 行），不是页面主体居中。 |
| 下载列表与详情 | [novel_download_page.dart](../lib/pages/novel/novel_download_page.dart):92 使用全宽惰性列表；[novel_download_info_page.dart](../lib/pages/novel/novel_download_info_page.dart):163-165 使用全宽 sliver 容器 | 封面固定 80×120 dp、120×160 dp（分别见下载页 124-125 行、详情页 262-265 行），是缩略图尺寸。空态和错误态的 `Center` 不表示列表/详情限宽。 |
| 关于 | [about_page.dart](../lib/pages/home/about_page.dart):25-30 使用全宽滚动器和拉伸 Column | 图标、应用名和版本号局部居中（33-59 行）；下面的信息卡随内容列宽度展开。 |
| 文库8登录 | [login_page.dart](../lib/pages/login_page.dart):126-134 使用全宽滚动器，没有 maxContentWidth 参数 | `Form` 内 Column 未设置 `crossAxisAlignment`，默认是 `center`。这会让 intrinsic 宽度的标题/说明按列居中；表单字段是否自行采用最大宽度不能只靠静态约束确认。根代理正用冻结 APK 补看登录表单，这是本次列出的唯一页面级对齐待确认项。验证码固定 200×50 dp（210-227、303-310 行），应用图标 96 dp（154-158 行），尺寸应保留。 |
| 轻书架登录 | [shelf_login_page.dart](../lib/pages/shelf_login_page.dart):58-69 使用全宽滚动器，表单 Column 显式 `CrossAxisAlignment.stretch` | 邮箱、密码和操作按钮随内容列宽度伸展；标题/说明的文本居中（76-85 行）是局部介绍。 |

`SettingsGroup` 另有嵌套留白：[settings_widgets.dart](../lib/settings/settings_widgets.dart):65-72 的分组卡片由页面列宽约束，水平外边距 8 dp；展开内容再于 115-125 行缩进 12 dp，组内 `SettingsEntry` 的 `ListTile` 填满这层内容宽度。这是分组层级，不是固定 maxWidth。若“整行”要求组内每个子项背景与外层分组卡边缘齐平，则需额外调整这 12 dp 内缩；当前实现保留了分组卡与子项的层级间距。

## 仍保留的局部尺寸与风险

- 主题书页预览宽 116 dp、统计图例标签宽 140 dp、统计摘要指标的半行/三分行卡片、选择设置对话框 360 dp（[settings_widgets.dart](../lib/settings/settings_widgets.dart):235-260）、验证码 200×50 dp，以及下载封面尺寸都约束的是预览、标签、对话框或媒体内容，不是整页主卡片；不应拉成横跨屏幕的图片或控件。
- 平板通用水平边距为 32 dp。手机页的边距略有不同：通用值 16 dp，“我的”20 dp，两个登录页24 dp（见共享容器默认值及 `more_page.dart:216`、`login_page.dart:127`、`shelf_login_page.dart:59`）。这不造成平板宽度问题，但若手机上也要求跨页面起始边缘完全一致，可将三个自定义值统一。
- `login_page.dart:131-134` 的默认水平居中是需要设备截图确认的风险；其他已核对的主体 Column 明确拉伸。没有找到其他页面仍通过居中父级或固定 maxWidth 缩窄主卡片/操作行的证据。

## 既有测试与复核边界

现有 [left_aligned_scrollable_test.dart](../test/left_aligned_scrollable_test.dart):8-56 断言 1024 dp 视口中三种滚动容器的内容宽 960 dp，并从左右空白区域拖动；[more_page_layout_test.dart](../test/more_page_layout_test.dart):49-78 检查“我的”卡片边界、手机/平板布局和右侧空白滚动；[settings_layout_test.dart](../test/settings_layout_test.dart) 覆盖设置、主题、阅读及统计页的窄屏大字布局。测试文件没有发现依赖旧 760 dp 默认上限的断言。本次没有重跑这些测试，整合测试结果与截图由根代理负责。

旧版 [LEFT_ALIGNED_SETTINGS_REVIEW_0.1.12.md](LEFT_ALIGNED_SETTINGS_REVIEW_0.1.12.md) 记录的是当时 760 dp 默认上限，不能代表 0.1.13 当前默认值；本报告对全宽行为的描述以冻结的 `0.1.13+48` 文件为准。此前的 0.1.12 本地 release-mode APK 核对发现沿用已有 Android Debug 证书，签名指纹与当时记录一致；本轮没有换签、重建或把该本地包作为公开发行包。本报告不扩展 0.1.12 的网络/DOM 复核。

## 根代理最终整合补记（2026-10-03）

以上内容是 Luna 的只读源码复核，保留其当时的待确认项。根代理随后使用最终 `0.1.13+4048` 安装包完成设备检查，并逐张查看 [设备记录](qa/0.1.13/device-checks.md) 中的 19 张截图。

文库8空登录表单的输入框及操作行实际铺满可用行宽；介绍文字和图标的局部居中不缩窄表单，故上述待确认项不构成本版布局阻塞。没有填写账号密码或验证登录成功。

设备检查另发现“我的”最后一行会停在底部导航栏下方。根代理为 `more_page.dart` 加入导航栏继承的底部留白，更新既有 My 布局测试，3 项回归和相关文件分析通过后重新构建两种 APK。最终完整设备运行成功，末行可滑到导航栏上方，左右边距可拖动，大字号布局没有观察到横向裁切。最终源码摘要、安装包摘要和设备配置恢复记录见设备记录；此次新增验证由根代理完成，不归为 Luna 的设备验收。
