# 轻书架固定设备请求标识（0.1.22+64）

用户授权修正 [LiteTale issue #2「轻书架端请求头」](https://github.com/metaMMY07/LiteTale/issues/2) 的要求。原实现每次建立 WebSocket 都生成新的 `x-id`，登录/刷新 HTTP 则未携带它。参考官方客户端的 [VisitorId](https://github.com/LightNovelShelf/Flutter/blob/82f10455967ab020cb55842b9577967c8e5e3aaf/lib/data/session/visitor_id.dart) 的持久匿名标识语义，由根代理完成实现与整合。

## 最终行为

- `ShelfDeviceId.instance` 首次使用时以 `Random.secure` 生成 UUID v4，以独立 `litetale.lns.deviceId` 键写入现有安全存储；保存成功后才能用于网络请求。升级、重启、切源、重连及退出/重新登录沿用该编号。同一次安装内保持固定；卸载/清数据后的新安装可重新生成。没有读取硬件序列号。
- 阅读 WebSocket 与登录/刷新 HTTP 默认使用同一个 provider。账号凭据仍使用原 `litetale.lns.refresh`，退出或凭据恢复只处理该账号键。原 Android备份/设备迁移规则已排除该安全存储文件，未新增依赖。
- 首次并发请求共享整个“读取→生成→保存”Future。调用方等待最多5秒，超时保留仍在运行的平台操作，阻止晚完成写入与第二个编号竞争。实际失败后允许重新读取；已有有效编号不覆盖，格式异常/存储错误返回安全提示，不临时轮换编号。未完成持久化的编号不会发出。
- ID等待计入原网络预算。过期 WebSocket 请求在 ID就绪后不能再连接；HTTP 在等待期间退出/换账号时，不能迟到提交旧登录 POST。原只读有限重试、登录不重试、账号代数与凭据串行保存策略保留。

## 回归与在线证据

- `build/shelf-device-id-2026-10/flutter64.log`：全量441通过/7可选跳过。新增9项ID存储测试与4项实际请求测试，覆盖首次并发、独立安装、重启、读写错误/写入结果不确定、非法值、慢读/慢写、HTTP/WebSocket共用、502重连、账号切换和等待超时。
- `shelf_request_identity_test.dart` 使用真实 loopback WebSocket 和 MockClient HTTP，同时调用生产默认ID provider与安全存储平台通道；验证发出的header一致、只生成/保存一次，退出登录保留ID，重新创建provider后仍读取原值。这里使用测试存储和凭据，不能视作真实账号登录。
- 首轮聚焦测试的1项失败来自 Flutter测试binding将HTTP替换为400桩；恢复该测试文件的真实loopback传输后，4项请求测试通过，最终全量通过。原 `focused.log` 保留，没有修改生产逻辑掩盖该失败。
- `analyze.log` / `analyze-final.log`：8个本轮Dart目标无问题，最终日志包含测试binding调整后的源码。
- `live-feed.log`：显式开启可选轻书架匿名联网检查，6项通过，真实接口返回公开书目并验证缓存。该探测使用独立测试身份存储，不访问用户账号或导出header，不能据此宣称真实账号登录/正文已经验收。

## 构建与设备

`build64.log` 构建完成，`apk-verification64.log` 验证两个ABI的版本、原签名、ZIP/ELF和16KB对齐。正式包及摘要见 [发布记录](../../releases/0.1.22.md)。`install64.log` 记录x86_64覆盖安装成功；没有卸载、降级或清数据。

Android检查脚本为 `tools/qa_shelf_device_id_android.py`。升级前 [before-install.json](device-4064/before-install.json) 确认0.1.21/4063、原安装时间 `2026-09-27 14:47:16`、文库8保存登录及无代理，新的设备标识键原先不存在。升级后只在设备内提取该唯一已知加密条目的摘要，比较跨进程重启是否不变，不导出编号明文/账号DOM/Cookie/令牌。

[checks.json](device-4064/checks.json) / `device64.log` 确认最终0.1.22/4064覆盖安装，原安装时间不变；新增ID已写入，两个额外新进程重启后专属加密条目摘要都保持一致，三个进程均成功加载轻书架公开首页。已有轻书架登录检查前后均为true。根代理查看 [公开首页截图](device-4064/shelf-home.png)，标题、六本封面和导航正常；本轮没有改UI，不据静态截图推断动画性能。真实请求头值未在设备抓取；其跨传输/账号/重试一致性由真实loopback+MockClient测试验证，Android检验补充实际平台存储的跨进程持久化证据。

最后恢复原书源文库8，重启后保存登录和原首页均正常。已安装包 SHA-256 `f8b5e032b8293d16a63cf851ca629f81fd712294ee6a0438ceeea4190182cdd6` 与正式x86_64包一致。模拟器API35/2560×1800、默认直连；实体ARM64尚未另行安装验收。本轮未重新提交真实账号登录，也不以保存登录/匿名首页成功宣称所有受限正文均已验证。

主工程 `D:/Projects/LiteTale`，分支 `feat/expressive-sources`。保留先前既有AGENTS修改、字体、界面、翻页、哔哩移动恢复、文库8及导入书源实现。未批量删除、reset/clean、commit/push，也未评论或关闭GitHub issue。
