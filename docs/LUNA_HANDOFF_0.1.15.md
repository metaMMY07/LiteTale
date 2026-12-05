# LiteTale 0.1.15 交接

唯一工作目录 `D:/Projects/LiteTale`，分支 `feat/expressive-sources`，版本 `0.1.15+50`。先检查当前 git status，保留已有大量未提交和未跟踪工作，禁止重置或批量删除。最新版产品规则以用户本轮要求为准：原“设置”入口改为“显示”，只保留显示相关选项。

## 本轮实现

- `lib/pages/home/more_page.dart`：Material You 与旧更多入口都改为“显示”，直接进入 `SettingsPage`；移动入口 key 为 `more-entry-display`。
- `lib/settings/settings_page.dart`：保留类名和旧 export 兼容调用；改为无折叠分组的 StatelessWidget。四个入口为主题与纸张、字体设置、阅读显示、汉字变体，没有更新、语言、数据或关于。
- `lib/settings/reader_settings_page.dart`：标题阅读显示；保留字号、行距、段间距、四向页边距、阅读模式和仿真翻页开关。移除点击/音量键/章节边界/误返/亮屏操作的 UI，既有后台偏好未清除。
- `SettingsValueSlider` 仍定义在 `theme_paper_page.dart`，使用限定导入，不能误删导致排版滑块无法编译。字体优先级、网页会话、阅读器曲面实现没有改动。
- 显示及子页继续整行宽度、全宽滚动视口与正常手机/平板边距；不要恢复居中窄列。全屏路由仍使用水平覆盖转场。

## 验证与产物

根代理运行五文件 analyze 无问题，四个既有测试文件共 12 项通过。日志为 `build/display-0.1.15/analyze-final.log` 与 `page-tests.log`，不将上版 Flutter 229 项计入本轮次数。Luna 只读报告 `docs/DISPLAY_SIMPLIFICATION_REVIEW_0.1.15.md` 已由根代理读完，未发现需整合的生产修复。

生产 APK 构建 110.4 秒，版本、ABI、签名、完整性及 16 KB 对齐通过：

- ARM64 `build/releases/0.1.15/LiteTale-0.1.15-arm64-v8a.apk`，code `2050`，SHA-256 `4c08d4c8e6fdd0550dd33812532497a011159176ca5a2396d71da8c1fed41632`。
- x86_64 `build/releases/0.1.15/LiteTale-0.1.15-x86_64.apk`，code `4050`，SHA-256 `80426455087b292b3c611f1d3e4ac37f784a4e43656ca3d90d2b17b0b0c31b2b`。

沿用本地 Debug 签名 `583079a20081a1bedaf8c1fbdf93e92bf3cc3544e0f7246fef7b1625d9066a02`。模拟器覆盖安装保留数据，安装摘要一致。根代理逐张验收 `docs/qa/0.1.15/` 的手机／平板截图，子页返回和两侧滚动通过；仿真翻页开关切换、重启读取、恢复原值均实测通过。

## 文库8与测试边界

沿用 `docs/LUNA_HANDOFF_0.1.14.md` 的同源 WebView、验证码与持久化修复。此次覆盖升级后没有再次提交登录，切回文库8并重启，真实首页书单仍加载成功。0.1.14 完整读矩阵及原生账户/评论/下载限制仍按旧记录说明，没有宣称全部 API 恢复。本轮未测物理 ARM64 设备或 120 Hz 帧率，未重写翻页算法。

`tools/qa_display_android.py` 保存必要截图和布尔结果，禁止导出账号 DOM、密码或 Cookie。显示页四行完全显示时没有 scrollable 语义标记；滚动后字号节点可能从语义树消失，两种情况都不是页面故障。文库8书源选择仍禁止用“当前书源”子串点击，否则可能误点退出登录，旧诊断见 `WENKU8_SOURCE_SWITCH_DIAGNOSIS_0.1.14.md`。

本轮 ask_dsh 不在可调用工具目录中，未调用或伪造桥报告。Luna 静态审查与根代理构建、设备视觉验收职责分别记录。没有提交或公开发布；已有用户数据与源码都保留。
