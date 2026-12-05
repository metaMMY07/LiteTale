# LiteTale 朗读可行性

2026-11-15。接续 [Legado-E 上轮调研](LEGADO_E_SOURCE_IMPORT_2026-10-25.md)。

## Legado-E 如何实现

REA 复核了上轮保留的 `3.26.030717` 官方 APK。文件 SHA-256 与 GitHub 发布资产一致，为 `32a0bb69245a38d0d427a3ea929423d42bee0f5ebdb4942745813b00106527a6`。包内声明了独立的 `TTSReadAloudService` 和 `HttpReadAloudService`，两者的前台服务类型都是 `mediaPlayback`。已核对包内系统朗读类及对应 tag 的源码，未运行该 APK。[官方发布](https://github.com/Luoyacheng/legado-E/releases/tag/3.26.030717)

在该 tag 中，系统服务按段提交给 Android `TextToSpeech`，暂停时停掉队列，恢复时从保存的段内位置重新提交。原文跟随利用段和范围回调。HTTP 分支用播放器处理音频，两条路径共用基础朗读服务的媒体会话和通知。后续 Sigma 源码还给段落回调带上会话与队列代数，快速跳章时可丢弃旧回调。[系统朗读](https://github.com/Luoyacheng/legado-E/blob/624b9b9d21f9f7941c428ba4d6ae209dfb8aa2ed/app/src/main/java/io/legado/app/service/TTSReadAloudService.kt#L85-L237) [公共服务](https://github.com/Luoyacheng/legado-E/blob/624b9b9d21f9f7941c428ba4d6ae209dfb8aa2ed/app/src/main/java/io/legado/app/service/BaseReadAloudService.kt#L451-L538) [Sigma 队列](https://github.com/STGing/legado/blob/1abde5aa679a3c9b2059ef031d2824744dde50f32/app/src/main/java/io/legado/app/service/TTSReadAloudService.kt#L321-L448)

## 双端前台朗读

读同一章、暂停与继续、停止、选择本机音色和语速均可用系统引擎实现。建议先接到共用的阅读工具栏，覆盖分页和滚动。两端可用的中文音色由系统和设备已安装的语音数据决定。Android 可用 `Voice.isNetworkConnectionRequired()` 识别需联网的音色。

| 平台 | 可直接使用的能力 | 实现约束 |
| --- | --- | --- |
| Android | `TextToSpeech` 初始化、语速、音色和按 `utteranceId` 回报段落状态 | build113 的 minSdk 为 21、targetSdk 为 35。Manifest 要声明 `TTS_SERVICE` 查询。按 `getMaxSpeechInputLength()` 拆分长段。用 `stop()` 和保存的段落位置实现暂停恢复。API 26 及以上且引擎提供定时时，才可用 `onRangeStart` 缩小续读位置到句内。 |
| iOS | `AVSpeechSynthesizer` 支持暂停、继续、停止和语音范围回调 | 项目最低 iOS 13。保留同一个合成器直至当前会话结束。朗读与音量翻页共用应用音频会话，需把接管和释放集中处理。 |

[Android TextToSpeech](https://developer.android.com/reference/android/speech/tts/TextToSpeech) [Android 范围回调](https://developer.android.com/reference/android/speech/tts/UtteranceProgressListener#onRangeStart(java.lang.String,int,int,int)) [Android 音色](https://developer.android.com/reference/android/speech/tts/Voice#isNetworkConnectionRequired()) [Apple AVSpeechSynthesizer](https://developer.apple.com/documentation/avfaudio/avspeechsynthesizer)

`flutter_tts` 4.2.5 包含这些基础播放能力，可用于验证音色和暂停。接入产品时建议只加薄的原生桥，让 Flutter 共用朗读控制器，iOS 和 Android 各自回传带标识的播放事件。这样能把 iOS 音频所有权与现有原生音量翻页合在同一处，并在两端按会话、章节和段落丢弃迟到的回调。[Flutter 插件说明](https://pub.dev/packages/flutter_tts/versions/4.2.5)

## 接到现有阅读器的路径

- 在线分页 `ReaderCubit` 与滚动 `HtmlReaderCubit` 已通过 `readerChapter` 获得正文。朗读接收当前阅读器已经确认的章节，按真实段落排队。普通文本沿用 `readerPlainParts` 的文本偏移，结构化正文沿用 `ReaderDocument` 的块位置。过滤插图标记和网址时保留原文范围映射。朗读从当前段开始的入口依赖可靠的偏移映射，其余入口可从章首开始。[段落和偏移](../../lib/services/reader_mark_text.dart) [分页](../../lib/pages/novel/reader_cubit.dart) [滚动](../../lib/pages/novel/html_reader_cubit.dart)
- 朗读以书源、书、章和会话标识绑定到当前阅读器。换章、换书或关闭阅读器时先使旧会话失效，再停止音频。若打开自动续章，只在本章真实播完且阅读器仍属当前会话时走原有下一章入口。合成失败保留重试位置，下一章遇到站点验证则由现有章节加载流程处理。词级回调只更新朗读定位，阅读历史仍由已有的 `ReadingProgressQueue` 写入。[章节读取](../../lib/sources/source_api.dart#L615) [阅读记录队列](../../lib/services/reading_progress.dart)
- Android 本地 EPUB 的文字位置取决于当前 CSS 渲染路径是否提供可对应的 DOM 文本，图片页和固定版式需单独验收。iOS 的本地 EPUB 路由直接交给 Apple Books。若以后需要 LiteTale 自己播放本地 EPUB，可复用本地正文投影做独立听书入口。[阅读路由](../../lib/pages/novel/reader_route.dart#L29) [本地 EPUB](../../lib/services/epub/epub_css_reader.dart)
- 轻书架部分章节会附带配套字库。目前源码把正文字符串和字库分开交给阅读器，需要用真实样本核对字符串的 Unicode 是否可直接朗读，再判断该类章节的支持范围。[轻书架章节加载](../../lib/sources/light_novel_shelf_source.dart#L350)

## 音频与后台

iOS 现有音量翻页开启 `.playback` 音频会话、播放静音并观察输出音量。关闭后有约 100 毫秒的延迟停用。开始朗读时先交接音频所有权，使此前的停用任务失效，播放期间用系统音量键。结束朗读后的恢复须跟随用户偏好、路由和前后台状态。Android 停止接收翻页按键时已有系统音量处理路径。[iOS 音频会话](../../ios/Runner/AppDelegate.swift#L219) [延迟停用](../../ios/Runner/AppDelegate.swift#L394) [音量键作用域](../../lib/widgets/reader_volume_turn_scope.dart#L39)

锁屏和离开阅读页后继续播放可以在独立阶段验证。Android 需要媒体播放前台服务、媒体会话和音频焦点，targetSdk 35 时取得焦点前要满足前台条件。iOS 需要正确配置播放类别、后台 `audio` 模式和系统媒体按钮，再用真实设备确认合成器在锁屏及音频中断后的连续性。Legado-E 的 HTTP 支路也可以作为后续独立引擎的参考，是否接入在线发音应依据音色需求和明确的服务接口。[Android 前台媒体服务](https://developer.android.com/develop/background-work/services/fgs/service-types#media) [音频焦点](https://developer.android.com/media/optimize/audio-focus) [Apple 播放会话](https://developer.apple.com/documentation/avfaudio/avaudiosession/category-swift.struct/playback) [Apple 媒体按钮](https://developer.apple.com/documentation/mediaplayer/mpremotecommandcenter)

## 下一步验证

最小原型使用一章含中文、多段落和插图的文本。验证两种阅读模式下的首次出声、暂停续读、快速换章和退页停止。用无范围回调的 Android 引擎验证段落级回退，用 iPhone 验证音量翻页开启时的音频交接。后台阶段另查锁屏、耳机断开和来电。现阶段结论来自源码、APK 静态证据和平台文档。

