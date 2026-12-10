# 书架选源与搜索（2026-12-10）

用户本轮要求：Android 的「全部书源」改为阅读历史一样的左上角卡片；iOS 与 Android 的书架都增加本地 EPUB 样式的书名、作者搜索栏。

## 实现

- Android organized/classic 书架均把选源移至 AppBar.leading，复用历史页的 tonal 胶囊、local_library_outlined 图标、主题色及选源弹层。移除原先标题下的小型下拉入口。平板保留「我的书架」及本地书籍文字入口；手机使用短标题和本地书籍图标，为选源和编辑动作留出空间。
- 双端在列表顶端使用与本地 EPUB 相同的 AppTextField、搜索图标、16/8 边距和圆角输入框，提示「查找书名、作者」，并提供清除按钮。iOS 继续使用现有 Cupertino 输入组件。
- 仅搜索当前已收藏的小说与漫画，忽略首尾空白及英文字母大小写。按当前书源、文库8分组或文件夹范围筛选；根目录搜索包含文件夹中的书。来源列表仍取完整收藏，不因搜索结果变化。
- 清空搜索恢复原文件夹与显示顺序；进入多选/排序时清空搜索、收起键盘并恢复完整列表，避免过滤后的子集覆盖顺序或成员关系。无匹配显示「未找到匹配的书籍」。搜索不触发网络请求，不改收藏、历史或独立选源的持久化。
- 未改 AppleGlassPlugin.swift（SHA-256 `20f33f5c691f6f44e32b37869a5b7f659bd30020f757fcbaea4f82dfa739afe6`）、阅读菜单、加载动画、书源协议、缓存或封面材质。

## 验证

5 个相关测试文件合计 50 项通过：source_sync_and_shelf、bookshelf_loading、bookshelf_cover_flight、ios_shelf_toolbar_motion、ios_solid_surfaces。新增三种风格的真实控件交互检查（iOS、Android Material You、classic），覆盖小说/漫画的书名与作者搜索、英文大小写、空白、无结果/清空、书源隔离、文件夹成员与排序保留、390pt 手机与1280pt平板布局。旧文件夹测试限定名称输入框，滚动测试限定纵向书架，避免与新增搜索框混淆。

日志：`E:/CodexData/multiagents/tasks/litetale-bookshelf-search-20261210/`。目标 Dart 分析结果另见 analyze.log。

## 封装

Codex 负责修改与验收，原 AGY 原生会话负责新隔离快照。保留 b172 原产物；本轮计划 `v1.2.9test3-fix1`（iOS 1.2.9/173；Android versionName 1.2.9test3、ARM64 2173 / x64 4173），交付目录 `E:/Downloads/LiteTale-v1.2.9test3-fix1-20261210/`。以该目录的 delivery-receipt.json 及校验清单认定实际封装完成，本文不提前宣称安装包或真机验收通过。实体 iOS 玻璃与实体 Android 仍待设备验收。
