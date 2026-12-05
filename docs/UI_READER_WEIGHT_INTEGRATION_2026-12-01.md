# 双端 UI 与阅读字重整合（2026-12-01）

DSH 原桌面会话回执任务 `89bc0ae0-7cbc-476f-aa2d-ae42008e66e6`，AGY Gemini Neon 会话 `9615cc14-d5e5-4639-8087-3a7e0d515e59` 的返回已整合进共享工作区。细节见 `READER_WEIGHT_DETAIL_DOCK_2026-11-30.md` 与 `ERROR_ACTION_BOOKMARK_2026-11-30.md`。

- 详情收藏图标使用白色前景；iOS 原生有色玻璃符号保留实际白色图像，Android 选中态主色圆钮使用白色符号。
- iOS 详情真正完成入场后才播放 180ms 裁剪/下移收起底栏，返回复用原实例；Android 详情由独立不透明路由覆盖首页底栏。
- 错误页使用原网站实色胶囊与圆形实色刷新图标，移除额外选源与文库8验证按钮，保留账号设置、原站和其他书源恢复逻辑。
- 双端阅读排版新增持久化字重 100..900，默认 400；正文测量、绘制、分页缓存与 Android EPUB CSS 同步。iOS 系统 Apple Books 外部阅读不受本应用设置控制。
- 根代理补齐 `rust/src/api/backup.rs` 的 `font_weight` 白名单与百位范围校验，避免 Dart 接入了备份但原生端遗漏；增加原生快照验证用例。

## 最小验收

根代理在两方返回后执行：

- 字重、分页缓存、原网站/错误操作组件：30 项通过。
- 详情底栏入场后收起/返回、双端详情书签前景：5 项通过。
- 相关改动 `git diff --check` 无空白错误；封面飞行、封面显现、正文翻页控制器与页间动画文件对照本轮派单前 SHA 未变。
- 原生备份单用例尝试在 Windows 主机运行，受到 GNU 主机缺少 `gcc.exe` 阻碍；未把这一项计为通过。Android Rust 编译由既有封装产线验证，不扩展本机工具链安装。

日志：`build/qa/ui-fontweight-20261130/integration-smoke.log`、`dock-bookmark-smoke.log`、`backup-weight-native.log`。

未进行实体装机或本轮 Xcode 编译。原生白色玻璃实际合成、侧滑手感和字体具体字重回退由后续真机验收。详情使用路由实际完成事件，不依赖固定 400ms 或 600ms 延迟。

用户要求简单验收后交由 Neon 封装，沿用原工作流，下一测试包标记 `v1.2.7test4`，交付目录 `E:/Downloads/LiteTale-v1.2.7test4-20261201/`。原 test3 交付保持原样。
