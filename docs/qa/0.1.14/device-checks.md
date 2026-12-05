# 0.1.14 Android 验收记录

Android 35 模拟器 `emulator-5554`，使用生产 release APK 覆盖安装，保留应用数据。根代理亲自查看以下截图。记录只保存必要截图和布尔状态，不包含账号、密码、Cookie、登录表单正文或账号 DOM。

最终安装 x86_64 APK SHA-256：`1056ba048531f8b84db4469398f87896c9d00aeef36d3082fa44ef4871c138d9`，版本 `0.1.14`，versionCode `4049`。完整阅读矩阵先在同版本前次包 `966da63a7137794044b959cc6c386a4ec7f8274112b50d08c426a525f43f394c` 验收；最终包只改“我的”设置入口的说明，复验登录、书源切换和入口。

| 范围 | 实际结果 | 截图 |
| --- | --- | --- |
| 访客选择书源 | 直接进入书源与账号 | `tablet-wenku8-guest-source-entry-delivery.png`、`tablet-direct-source-settings-delivery.png` |
| 验证码 | 原站图片显示、可刷新；截图时未填凭据 | `tablet-wenku8-browser-captcha-final.png` |
| 登录 | 正常提交一次，重启后显示已保存登录 | `tablet-wenku8-login-saved-final.png` |
| 首页 | 真实在线书单、书名、封面正常 | `tablet-wenku8-home-delivery.png` |
| 搜索 | 键盘提交 Re 后出现结果 | `tablet-wenku8-search-delivery.png` |
| 无结果 | 正常显示空状态，无加载失败 | `tablet-wenku8-empty-search-delivery.png` |
| 分类／排行／完结 | 各出现六张可见真实书卡 | `tablet-wenku8-category-delivery.png`、`tablet-wenku8-ranking-delivery.png`、`tablet-wenku8-completed-delivery.png` |
| 详情／阅读 | 实际首页第一本的详情、目录和正文可读；双页无状态与页码 footer | `tablet-wenku8-detail-delivery.png`、`tablet-wenku8-reader-delivery.png` |
| 设置／我的 | 显示置顶、没有数据分组，整行布局 | `tablet-my-full-width-delivery.png`、`tablet-settings-display-first-delivery.png` |
| 书源往返 | 文库8→轻小说百科→文库8，重启后仍登录且首页加载成功，没有再次提交登录 | `tablet-public-source-delivery.png`、`tablet-wenku8-saved-source-after-switch-delivery.png`、`tablet-wenku8-source-switch-delivery.png` |

早期失败记录保留在 JSON history 中，不作为交付通过依据。仅显示“已保存登录”不能证明会话有效，最终还检查了重启后的实际书单。两次测试脚本误将“当前书源”子串匹配到“退出当前书源”，造成测试退出登录；已改为完整行匹配，修复后实际往返验证通过。静态与实测诊断见 `docs/WENKU8_SOURCE_SWITCH_DIAGNOSIS_0.1.14.md`。

测试完成后恢复原显示配置（1080×2400、420 dpi、字号 1.0、自动旋转 1）及轻小说百科书源，保留文库8会话，移除本任务的 tcp:9335 ADB 转发。没有清除应用数据或卸载。

没有实测物理 ARM64 设备或 120 Hz 性能。账户资料、评论及离线下载仍有原生接口路径，本轮未完整验收，不能把上述网页读取成功描述为所有旧 API 已恢复。
