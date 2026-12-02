# LiteTale 0.1.22 交接

唯一工作目录 `D:/Projects/LiteTale`，分支 `feat/expressive-sources`，本地版本 `0.1.22+64`。用户授权处理 [issue #2](https://github.com/metaMMY07/LiteTale/issues/2)，要求每台设备随机且固定的 `x-id`。主代理完成代码、测试、打包与设备检查；本轮未委派、未评论/关闭issue、未commit/push。当前工作区原先已有AGENTS修改，保留不覆盖。

`lib/services/shelf_device_id.dart` 提供共享 `ShelfDeviceId.instance.value()`：独立安全存储键 `litetale.lns.deviceId`，首次 UUID v4，保存成功才返回。缓存完整Future隔离首次并发；5秒调用等待超时不能清除仍在执行的真实存储操作，防止晚写覆盖另一个新ID。实际错误后重新读取，不能把读取异常当首次安装覆盖原编号，不能发出未持久化临时值或向日志输出编号。

`LightNovelShelfService` WebSocket 与 `ShelfSession` 登录/刷新HTTP默认绑定同一provider，构造器保留测试注入。HTTP等待使用原总预算及账号代数检查，超时或期间退出登录不能迟到提交POST；Socket的expired检查也在ID等待之后。账号删除仍只删 `litetale.lns.refresh`，不能扩大为清空安全存储。旧只读重试、账号缓存隔离及串行凭据写入保留。Android备份规则已排除安全存储文件，不能把本机设备ID加入数据导出白名单。

全量441通过/7可选跳过；新增13项意义明确的存储/真实loopback与HTTP回归。可选轻书架匿名公开接口联网检查实际通过，不代表真实账号登录/正文。首轮1项测试失败来自测试binding的HTTP400桩，修正测试环境后最终全量通过，原日志保留。最终x86_64/4064覆盖安装后，三个独立进程成功加载轻书架公开首页，两个额外重启后仅设备ID加密条目摘要保持不变，已有轻书架登录保留；根代理查看公开截图。最终恢复原文库8源，重启登录/首页均正常，默认无代理及原安装时间不变，已安装摘要与正式包一致。没有抓取设备明文header或ID，默认请求头一致性由loopback+MockClient验证。实体ARM64未另行安装。详细最终证据优先读 [整合记录](qa/shelf-device-id-2026-10/INTEGRATION.md)，包摘要见 [发布记录](releases/0.1.22.md)。

既有0.1.21哔哩移动页/拒绝分流/原站完整正文恢复、全宽显示页、字体、双页、翻页与单源隔离都保留。未批量删除、reset/clean、卸载/清数据，不覆盖旧release目录。GitHubREADME保持已经发布的0.1.21链接，0.1.22目前仅本地APK；不要把构建完成写成GitHub已发布。
