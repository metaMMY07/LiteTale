# 本地 EPUB 批量导入与书库管理调研

日期：2026-11-02。范围：LiteTale 的本地 EPUB 导入、分类和管理；同时考察 iOS、Android 的文件选择差异。本轮仅研究并提出方案，未修改应用功能、版本号或安装包。轻书架等级与评论问题暂不处理。

## 建议先做什么

第一阶段同时补齐“批量导入”和“批量整理”，否则用户一次导入几十本后仍然难以管理：

1. 一次选择多本 EPUB，显示逐本进度、重复跳过和失败清单，失败不影响后续文件。
2. 增加用户自建分类书架，支持多选加入分类、移出分类、分类重命名和分类内搜索排序。
3. 分类只改变书库元数据，不移动原 EPUB、不改变书籍 ID、不重新导入、不丢失阅读位置。
4. iOS 批量导入后留在本地书库，点击某一本才交给 Apple Books；不逐本唤起 Apple Books。
5. 文件夹导入及自动扫描排在第二阶段。先解决手机上可靠的多文件选择，不把 Android 的全盘扫描和权限模型直接搬到 iOS。

主参考采用 Readest 的导入调度与批量分组、Anx Reader 的 Flutter 导入与分类模型；Librera 用于核对发布包中的目录授权和标签持久化。没有一个项目适合原样整套移植。

## 1. 证据与研究方法

| 项目 | 固定版本 / 源码 | 本轮实际检查 | 可据此确认的范围 |
| --- | --- | --- | --- |
| Readest | v0.12.16；提交 `3cc39ad7a558e6612e1a8135058fbd6f3c90b3e3` | 官方源码、导入队列、去重服务、分组弹窗、文件夹导入、已有测试代码 | 代码路径和数据模型；没有运行其整套应用，也没有实测 iPhone 性能 |
| Anx Reader | 稳定版 v1.14.0；提交 `356b7183e8463e7c60d84a72502d0055e55a19fd` | 官方 Flutter 源码、文件选择、逐本导入、MD5 检查、分组/标签持久化 | Flutter 实现可以怎样组织；没有把源码阅读冒充 Flutter AOT 逆向 |
| Librera | 10.0.22；APK 内部版本 `10.0.22-fdroid-js` | REA 对官方已发布 APK 进行静态 JADX 分析，另核对官方手册 | 发布包确实包含的字段、方法和 SAF 授权逻辑；未安装、未执行 APK |

Anx Reader 的发布列表还包含 1.15.0 测试版，本轮固定稳定版研究，未把测试版特性混入稳定版结论。发布记录：[Readest](https://github.com/readest/readest/releases/tag/v0.12.16)、[Anx Reader](https://github.com/Anxcye/anx-reader/releases/tag/v1.14.0)、[Librera](https://github.com/foobnix/LibreraReader/releases/tag/10.0.22)。

研究资料位于 [本轮 QA 目录](D:/Projects/LiteTale/build/qa/epub-batch-library-2026-11-02/)。REA 导出 12 条 Evidence，见 [证据包](D:/Projects/LiteTale/build/qa/epub-batch-library-2026-11-02/rea-evidence-bundle.json)。下面严格区分源码观察、发布包观察和 LiteTale 的设计建议。

## 2. LiteTale 目前确实缺少什么

### 2.1 导入入口限制为单本

[local_epub_library_page.dart:30](D:/Projects/LiteTale/lib/pages/local_epub_library_page.dart:30) 的 `_import()` 使用 `openFile()`，拿到一个 `XFile` 后只调用一次 `importFile()`。这不是 EPUB 解析器不支持批量，而是选择入口和任务编排尚未提供批量流程。

项目已安装 `file_selector 1.0.3`；其本机源码已有 `openFiles()`。iOS 插件通过 `UIDocumentPickerViewController.allowsMultipleSelection` 多选；Android 插件通过 `ACTION_OPEN_DOCUMENT + EXTRA_ALLOW_MULTIPLE` 接收文件。首轮无需为了多选更换整个文件选择方案。官方文档也明确列出两端多选支持，同时 iOS 的目录选择没有现成支持：[文件选择器平台支持表](https://pub.dev/packages/file_selector)、[openFiles API](https://pub.dev/documentation/file_selector/latest/file_selector/openFiles.html)。

必须保留现有 EPUB UTI `org.idpf.epub-container`，不能再次产生此前 iOS 类型过滤参数为空的问题。

### 2.2 原有单本导入逻辑有值得保留的稳定性措施

[local_epub_library.dart:161](D:/Projects/LiteTale/lib/services/epub/local_epub_library.dart:161) 已有：

- 单文件 128 MiB 上限、SHA-256 内容身份和重复判断。
- 后台解析、ZIP/资源校验、受管副本与临时目录。
- 串行 `_mutate`、原子发布、旧格式升级日志与失败恢复。
- 同文件重新导入时保留 `epub:<digest>` 身份，以及已有阅读记录。

因此首轮应在现有单本服务外增加导入队列，而不是重写解析器、取消校验或同时启动大量解析任务。

当前每个成功导入还会清空多种阅读缓存并通知监听者。若后续允许边导入边读已有书，需要另行验证缓存清理是否影响阅读；不能只加后台任务便宣称互不干扰。

### 2.3 没有用户自己的分类体系

[LocalEpubBook](D:/Projects/LiteTale/lib/services/epub/epub_models.dart:91) 有书内 `subjects`，但没有用户分类、用户标签、分类成员关系等字段；书内主题不能代替用户可编辑的分类。

当前书库主要按导入时间排列，支持书名/作者搜索和单本移除；没有批量选择、批量分类、分类筛选或用户排序。这支持用户“本地书籍管理麻烦”的反馈，但具体交互仍应在首版交付后再收集实际反馈，不能把推测当作全部需求。

### 2.4 iOS 自动打开逻辑需要按批量语义调整

现有单本导入完成后会自动调用 Apple Books。若简单循环现有页面的 `_import()`，可能连续跳出应用。应抽出“导入”和“打开阅读”两个动作：

- 多本：全部进入本地书库，结束后显示结果；由用户点击一本打开。
- 单本：可保留当前自动打开习惯，但不能给整个批次反复触发该行为。
- LiteTale 的分类只管理 LiteTale 书库，不承诺同步 Apple Books 的分类或阅读进度。当前接入仅是打开文件，Apple Books 内部进度不能据此当作 LiteTale 的“已读”状态。

## 3. Readest：批量导入和管理最值得借鉴

### 3.1 不是一个 Promise.all 就算完成

固定版本的 [library/page.tsx](https://github.com/readest/readest/blob/3cc39ad7a558e6612e1a8135058fbd6f3c90b3e3/apps/readest-app/src/app/library/page.tsx#L931) 实现了：

- 整批操作串行进入，避免手动导入和目录自动扫描同时基于旧书库状态判断重复。
- 批内固定 4 个工作者，完成一个后立即取下一个，而不是等同一组里最慢的文件。
- 一批只建立一次查重索引；成功后更新索引，避免每本都线性搜索整个书库。
- 单本异常进入失败列表，不中止整批。
- 成功书籍逐步出现在书库；大批次有 15 秒保存检查点和结束时最终保存。
- 多个失败时有汇总界面，不只显示一次短暂提示。

调度实现位于 [concurrency.ts](https://github.com/readest/readest/blob/3cc39ad7a558e6612e1a8135058fbd6f3c90b3e3/apps/readest-app/src/utils/concurrency.ts#L50)。其“整批串行、批内有限并发、逐本结果”可以借鉴；数字 4 和 15 秒不能直接照搬。

LiteTale 当前单本可能读取 128 MiB 原始字节并解包，同时四本可能造成显著内存压力。首轮建议 **一个重解析任务**，队列只持有文件句柄/路径和状态；现有单本原子落盘照常保留。后续用内存与耗时数据决定是否增加并发。

### 3.2 单本接入统一，批量界面负责汇总

[ingestService.ts](https://github.com/readest/readest/blob/3cc39ad7a558e6612e1a8135058fbd6f3c90b3e3/apps/readest-app/src/services/ingestService.ts) 统一处理单本导入、分组和标签；批量调用方控制汇总和保存。手动选文件、导入目录、后续扫描能够共用同一流程。

LiteTale 也应让多文件选择、未来文件夹导入、系统分享入口最终进入同一导入服务，避免三套去重/升级/错误处理。

### 3.3 分组操作只改变元数据

[GroupingModal.tsx](https://github.com/readest/readest/blob/3cc39ad7a558e6612e1a8135058fbd6f3c90b3e3/apps/readest-app/src/app/library/components/GroupingModal.tsx#L200) 接收多个已选书籍 ID，再修改分组；不会因为分类而重新解析整本书。其书籍数据有单一分组字段和独立标签：[Book 模型](https://github.com/readest/readest/blob/3cc39ad7a558e6612e1a8135058fbd6f3c90b3e3/apps/readest-app/src/types/book.ts#L118)。

目录导入可以“保留目录结构作为分组”或“放入当前分组”；重新扫描时是否覆盖用户后来手动整理的分类有明确区别，不能无条件重置。

### 3.4 不建议复制的部分

其 [bookService.ts](https://github.com/readest/readest/blob/3cc39ad7a558e6612e1a8135058fbd6f3c90b3e3/apps/readest-app/src/services/bookService.ts#L654) 使用部分 MD5，并且会根据元数据聚合不同版本。LiteTale 应继续完整 SHA-256 精确去重：同名、同作者、同标题不等于同一 EPUB，尤其不能把同系列不同卷误合并。

Readest 的外部目录原地阅读、跨设备合并时钟、云上传不属于这次的必要范围。源码遵循 AGPL-3.0；本轮只研究设计，后续如复制实现需按项目许可处理。

## 4. Anx Reader：Flutter 接入和分类模型更贴近现工程

### 4.1 已经支持多文件选择及逐本错误显示

[bookshelf_page.dart](https://github.com/Anxcye/anx-reader/blob/356b7183e8463e7c60d84a72502d0055e55a19fd/lib/page/home_page/bookshelf_page.dart#L75) 使用 `allowMultiple: true`。选中文件后交给公共导入服务：

- 导入前计算 MD5，显示重复文件和不支持文件。
- 用户可选择跳过重复项。
- [service/book.dart](https://github.com/Anxcye/anx-reader/blob/356b7183e8463e7c60d84a72502d0055e55a19fd/lib/service/book.dart#L348) 按文件循环导入，单独捕获错误，逐项显示处理状态。

这说明批量导入不必一开始便做复杂并发；可靠的队列、进度和失败恢复已经能显著改善操作。

### 4.2 分类有独立存储，标签参与筛选

[分组 Provider](https://github.com/Anxcye/anx-reader/blob/356b7183e8463e7c60d84a72502d0055e55a19fd/lib/providers/tb_groups.dart) 在独立的 `tb_groups` 中保存 ID、名称、父级和更新时间；书籍用 `groupId` 关联。

[书库 Provider](https://github.com/Anxcye/anx-reader/blob/356b7183e8463e7c60d84a72502d0055e55a19fd/lib/providers/book_list.dart) 将分组、排序、阅读状态和用户标签筛选组合起来。已有拖拽入组、分类重命名、移出分类等代码。此处确认的是源码中的组织方式，不据此声称所有移动端批量整理交互均已实测。

### 4.3 需要避免照搬的细节

- 临时文件用原文件名拼接路径，并在复制前移除旧临时文件；来自不同目录的同名 EPUB 存在冲突风险。LiteTale 应使用每个任务独立的临时身份。
- 多个临时复制使用 `Future.wait`；不宜在大批量插图书上无上限复制。
- [MD5Service](https://github.com/Anxcye/anx-reader/blob/356b7183e8463e7c60d84a72502d0055e55a19fd/lib/service/md5_service.dart) 整文件读入计算摘要，后续单本导入还会再计算。LiteTale 应复用现有摘要和解析结果，避免新增重复读盘。
- 上游服务包含导入结束后移除传入文件的行为，其调用路径意图是清理临时副本。绝不能将这段逻辑直接用于用户选择的原 EPUB。
- Anx Reader 为 MIT 许可，相比重写平台文件对话框，它更适合参考 Flutter 状态与界面编排。

以上为静态代码风险分析，没有以同名文件在实体机复现这些问题。

## 5. Librera：REA 对发布包的核对

APK：[官方 10.0.22 FdroidJS arm64 发布资源](https://github.com/foobnix/LibreraReader/releases/download/10.0.22/Librera.FdroidJS-10.0.22-arm64.apk)。

- 文件：`Librera.FdroidJS-10.0.22-arm64.apk`
- 大小：14,892,209 字节。
- SHA-256：`47b7ad409182c70114f3096a25eec4b5b25e1078470c963bbec07a1cd6c5f472`。
- 与 GitHub 资源摘要、大小和 ZIP CRC 核对一致。
- REA 6.8.0 / JADX headless 0.7.1，解析到 3,392 个类；APK 未执行。

### 5.1 发布包确实有独立的书籍组织与阅读字段

REA 在 `com.foobnix.dao2.FileMetaDao.Properties.<clinit>()` 的实际 DEX/Smali 中确认：

- `PATH`、`PARENT_PATH`：文件位置。
- `TAG`、`GENRE`、`SEQUENCE`：标签、类型、系列相关元数据。
- `IS_RECENT_PROGRESS`、`IS_STAR`、`STATE`：进度、收藏和状态字段。

`FileMetaDao.n(Cursor)` 的反编译 Java 又确认相应列会从 SQLite 游标恢复到对象。这比只在 README 里看到“支持标签”更能确定这些字段已进入发布包；但没有追踪全部 UI，不能凭字段推断完整批量标签能力。

证据：
- `ev_9f41bb8018296702c2676550057039e8d9074108a4e515db91432efe723b58f1`：属性元数据。
- `ev_868129368b2b1a850e76d608e99a65d2565c9ae37f6458549f5d681e850e5a08`：属性初始化 Smali。
- `ev_94c4c96fdae6cd5a331a5501467f3c693ed3bf4efb394d720f80cad544a879fc`：SQLite 读取方法。

### 5.2 目录不是任意字符串，而是持久授权的资源

`com.foobnix.ui2.MainTabs2.onActivityResult()` 中，目录选择成功后调用 `takePersistableUriPermission`，保存 SAF URI，再启动后续任务。REA 证据：
`ev_d73fee9f39f783443c7480b5f20f160cba25288777558a62ba81b9957f9c61f0`。

这提示 LiteTale：若后续做 Android 文件夹扫描，要有明确的授权根目录、权限失效提示及重新选择流程，不能保存一个路径便假定重启后永远可读。[官方书库扫描说明](https://librera.mobi/faq/update-the-library/) 也采用用户指定扫描目录的方式。

### 5.3 不把“成熟项目”理解成每一点都值得复制

Librera 官方 [Tag Manager 说明](https://librera.mobi/faq/open-book-with-tag-manager/) 明确写过不能一次给多本设置标签。该文档与新包 UI 是否完全一致本轮没有运行核验；至少不能将 Librera 当作“批量标签已完善”的证据。

因此建议参考其“文件与管理元数据分离、目录授权持久化”，批量选择与整理交互主要参考 Readest，并为 LiteTale 自己设计。

REA 类清单搜索未列出一些原始包名，按清单/DEX 中实际存在的准确类名定位后，以上方法均有可用结果；未将模糊匹配为空误判为功能不存在。

## 6. 建议的 LiteTale 功能方案

以下均为待实施方案，不是已经完成的功能。

### 6.1 批量导入流程

`本地书籍 → 导入 EPUB → 系统多选 → 选目标分类（可跳过） → 导入进度 → 结果汇总`

- 入口仍清楚写“导入 EPUB”，提示可以多选；无需让用户重复打开系统文件选择器。
- 进度展示“已处理 / 总数”、当前文件、成功/重复/失败/取消数量。解析进度未知时不显示虚假的百分比。
- 成功一本即可入库，不等整批结束才写入；队列状态由服务持有，页面退出不导致丢失完成结果。
- 提供“停止后续导入”。已进入现有原子发布的任务允许安全收尾，不强杀写入中的目录。
- 结束后可以查看失败项并重试；不能因一个坏 EPUB 撤销前面成功的书。
- 批次内同内容和书库中已有内容都只保留一份。重复项不会覆盖分类、改导入时间或重置进度；用户若明确选择目标分类，可以给已有书增加该分类。
- 同名不同内容作为独立书籍；同标题不同卷不自动合并。
- 队列只保留文件引用和轻量结果，禁止先读完几十本字节再排队。
- iOS/Android 的云文件可能在系统选择/复制阶段等待；须区分“正在准备文件”和“正在解析”，不能把云端下载时间假称本地 EPUB 解析慢。

补充平台边界：当前 Android 插件会在返回 Dart 前把 URI 转成临时文件，其中一个文件读取失败可能使选择结果整体报错。首轮可以复用多选能力，但“解析阶段单本失败隔离”和“文件提供器取件阶段失败隔离”要分别验收；若后者实际影响明显，再做窄范围原生桥改进。iOS 也应测试 iCloud、第三方文件提供器及应用切后台后的临时文件有效期。

### 6.2 自建分类与批量整理

首轮建议只向用户暴露一套“分类书架”，避免同时出现文件夹、分组、标签三个近似概念：

- 预设“全部”“未分类”，支持新增“待看”“收藏系列”“校园”等自定义分类。
- 一本书可加入多个分类，底层只保存成员关系，不复制文件、不增加磁盘上的多份 EPUB。
- 长按进入多选，提供“加入分类”“从当前分类移出”、全选和取消选择。全选只作用于当前筛选结果，并显示明确数量。
- 分类可重命名、排列；移除分类只解除成员关系，书仍在“全部”。
- 分类内继续支持书名/作者搜索，增加导入时间、标题、作者、最近打开排序；数字卷号应使用自然排序，避免 1、10、2 的顺序。
- 分类/选中状态/排序应在返回书库时保留；切分类不能重新解析 EPUB、重新加载全部封面。
- 暂不增加批量物理删除，保留现有单本移除行为。后续如需此能力再单独设计，不将“移出分类”复用成删除书籍。

“最近打开”可以在两端实现；“最近阅读进度”和自动已读状态必须考虑 iOS 由 Apple Books 阅读的事实，不制造无法验证的阅读数据。

### 6.3 数据与服务拆分

建议保持当前 EPUB 归档/manifest 格式不动，新增独立 `LocalEpubOrganizationStore`：

- `Collection { id, name, order, createdAt, updatedAt }`
- `Membership { collectionId, bookId }`，联合去重。
- 用户改名、排序偏好等与书内元数据分开，不回写 EPUB。
- `bookId` 继续使用 `epub:<SHA-256>`。分类 ID 使用稳定 ID，改分类名不改 ID。
- 第一阶段可采用独立版本化 JSON 元数据文件，整次批量分类原子提交并保留可恢复的上一个有效版本；写入由单一串行服务管理，不让多个页面分别改文件。
- 归档导入和分类写入是两个提交边界：若文件已成功入库但分类保存失败，应保留书籍并提示“导入成功，分类未保存”，允许重试；不能因此删除已导入的有效 EPUB。
- 旧书无需重新导入，初始自然出现在“全部”和“未分类”；升级旧样式保持原身份和分类。
- 索引/缓存只为加速服务，不能成为唯一真相；分类文件损坏不影响书籍归档，需显示可恢复状态，不能静默写空。
- 若实际书库规模与元数据写入测试显示 JSON 不够，再评估增设 SQLite 表；不为这次分类功能迁移现有全部 EPUB 归档或重写 Rust 数据库桥。

导入任务建议由 `EpubImportQueue` 维护：
`queued → preparing → importing → imported / duplicate / failed / cancelled`。
状态计数须互斥、总数守恒；完成/失败均不能卡住下一项。

应用被系统终止后，已原子提交的书应可恢复。尚未处理的系统临时文件不能保证永久有效：可恢复的应用受管副本可以重试，其余提示重新选择；不承诺 iOS 被杀后仍在后台持续导入。

### 6.4 文件夹导入放第二阶段

- Android：选择明确 SAF 目录，仅扫描授权范围；支持“导入到当前分类”与“按子目录生成分类”。目录权限失效时提示重新选择。
- iOS：单独评估目录 document picker、文件提供器和 security-scoped 资源；现有 `file_selector` 的多选不能直接等价为目录递归导入。
- 只索引新候选，尽量跳过已知未变化的文件；真正导入时仍以内容摘要确认身份。
- 重扫新增文件不覆盖用户手工分类，不自动删除“原目录暂时不见了”的书。
- 固定扫描数量/深度/字节预算，支持停止；不做无边界全盘扫描。
- 自动监视、云盘同步、AI 分类暂不纳入首轮。

## 7. 建议的实施顺序与验收

| 阶段 | 交付内容 | 必须验证 |
| --- | --- | --- |
| P0-A | 双端多选、单一导入队列、逐项状态、失败汇总、停止后续任务；iOS 多本不自动打开 Apple Books | 1/20/100 本；混入坏 EPUB/超大文件/重复文件；取消与重启；原文件和既有进度不变 |
| P0-B | 自建分类书架、批量加入/移出、搜索排序、旧书自动纳入 | 重命名不丢成员；同书多分类不重复文件；过滤后全选范围正确；整理不触发 ZIP 解析 |
| P1 | 文件夹导入、目录结构映射、系列/卷号展示、更多筛选 | 授权失效、子目录重名、同名不同内容、重扫不覆盖手工分类 |
| P2 | 基于实测的并发与索引优化 | 首本可见时间、总耗时、峰值内存、阅读/滚动卡顿及后台恢复 |

核心回归情形：

1. 两个不同目录都叫 `01.epub`，内容不同：均能独立保存；内容相同则准确跳过。
2. 20 本中第 7 本损坏：其余继续，失败汇总明确指出文件；重复项单列。
3. 导入已读书、旧格式升级、重新分类：书籍 ID 和原有 Android 阅读锚点不变。
4. iOS 连续导入 20 本：不反复跳到 Apple Books；点击一本时才打开该本。
5. 选择 iCloud 未下载文件、读取授权失效、低磁盘空间：有明确阶段与错误，不能无限转圈。
6. 导入中停止、离开页面、切后台、强制结束后重开：已成功书籍存在，没有半本可见；未完成项可解释、可重新选择。
7. 将一本书加入两个分类，再移除一个分类：另一分类与“全部”仍可找到同一本。
8. 100 本及插图大书：重解析并发有界，队列不预先加载全部字节；耗时应拆为系统取件、摘要、解析、写入四段记录。
9. 切换分类、搜索、排序不读取整本 EPUB；iOS 液态玻璃与 Android Material You 界面保持各自约定，底部导航位置不变。

这些是后续验收清单，不是本轮执行通过的测试。本轮没有安装参考 APK，没有使用用户真实书库做迁移，没有实体 iPhone/iPad/Android 的批量导入结果，也没有运行整套上游测试。

## 8. 最终取舍

值得执行：多选入口、可靠队列、精确去重、逐本失败隔离、可停止的批次、自建分类、批量整理、轻量元数据索引。

暂缓：无界目录扫描、四本大书同时解析、根据书名强行合并版本、改变 EPUB 原文件、批量物理删除、云同步和 AI 自动分类。

本轮只新增调研报告和 QA 资料。应用现有脏工作区保留；未切换分支、未改 HEAD/暂存区、未提交、未打包。

