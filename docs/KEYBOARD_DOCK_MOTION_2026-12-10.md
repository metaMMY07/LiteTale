# 键盘复用新建文件夹底栏动画（2026-12-10）

用户录屏 `584bc8812eabd1b2a89644e0e46bda54.mp4`（约5.80秒/60fps）中，第一段是书架搜索键盘收起后底栏秒回，第二段是新建文件夹关闭后的正常底栏返场。用户明确要求「直接照搬源代码」。录屏分析帧保存在 `E:/CodexData/multiagents/tasks/litetale-shelf-chrome-sheets-20261210/video-analysis/`。

## 直接复用现有代码

- 根因：iOS宿主虽然在键盘出现时隐藏底栏，却只对卡片/详情设置恢复动画标记。仅搜索键盘关闭时落入直接把 `_reveal.value` 设为1的分支，所以第一段秒出。
- iOS只把键盘纳入原有文件夹的恢复标记；调用同一个 `_DockReveal` 控制器和恢复分支。动画源码、180ms、easeOutCubic、0.18相对位移及裁剪全部保留。阅读全屏、详情已隐藏时不挂新恢复标记。
- Android也让键盘与卡片走已有 `AppSheetDockReveal`，移除上一轮“单独键盘不隐藏”的限定，使用相同控制器/曲线/时间，仍保持底栏布局占位不跳。
- 所有既有卡片的路由覆盖、嵌套等待、键盘晚于卡片收起、快速反转及减少动态效果照旧。未动Swift图标体系、封面、加载动画、源协议、阅读菜单或页书签。

## 验证

新增iOS检查实际调用 `showBookshelfFolderName`，分别采样搜索键盘与文件夹在0/45/90/135/180ms的恢复进度，断言完全一致，且复用同一个底栏Element。Android检查键盘与面板90ms进度相同并保持布局。两专项套件17项通过；包含它们的8套件整合回归96项通过（不能再将17另加到96）。4路径目标分析见 `final-analyze.log`。

证据目录：`E:/CodexData/multiagents/tasks/litetale-keyboard-dock-motion-20261210/`。这些是Flutter路由/动画代码检查，iOS实体玻璃合成与设备观感仍待真机。

## 封装

保留b174原文件，新增计划 `v1.2.9test3-fix3` b175：Android versionName1.2.9test3、ARM642175/x644175；iOS1.2.9/175。交付目录 `E:/Downloads/LiteTale-v1.2.9test3-fix3-20261210/`，实际构建、安装及包体验证以该目录最终回执为准。Codex主导修复，AGY沿原生会话封装。
