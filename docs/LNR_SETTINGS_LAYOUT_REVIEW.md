# LiteTale 设置页布局回归

`test/settings_layout_test.dart` exercises the real Settings, Theme and paper, Reader settings, and Reading statistics widgets. It checks Flutter layout exceptions at a narrow 320 px viewport with enlarged text and at a 1024 px tablet viewport; it does not make a visual quality judgment.

The test covers:

- The four SettingsPage groups (`更新`, `显示`, `数据`, `关于`) each collapse and expand, including their first entry.
- The Han variant dialog writes through an injected `SettingsPreferencesCubit` callback, updates `readerHanLocale`, and restores the persisted `zh-TW` choice in a new Cubit.
- ThemePaperPage builds all three theme preview painters and its paper preview, then switches the paper preview to the dark palette.
- ReaderSettingsPage is laid out at narrow large-text and tablet sizes while scrolling through its content.
- ReadingStatisticsPage overview and its day/week/month detail view are laid out at narrow large-text and tablet sizes. The test returns from details to the overview.
- SettingsPage opens ThemePaperPage, ReaderSettingsPage, and ReadingStatisticsPage as independent routes and returns to SettingsPage after each.

The harness injects property readers/writers for SettingsPreferencesCubit and ReadingStatisticsCubit. UpdateCubit uses `http.MockClient`; theme and reader setting Cubits use their default state and no action that writes through Rust is triggered. The tests do not call `loadProperty`, `saveProperty`, a real network client, or account services.

## Verification results

Validated from `D:\Projects\LiteTale` with Flutter 3.29.3 and `PUB_CACHE=D:/CodexToolchains/pub-cache`:

- `flutter test test/settings_layout_test.dart` — passed, all 4 widget tests.
- `flutter analyze test/settings_layout_test.dart` — passed, `No issues found!` (8.0 s).

The first full run found a real `RenderFlex` right overflow (87 px) in the statistics overview at 320 × 800 with text scale 1.7. After the production layout adjustments, the full layout test passed, including the overview and detail periods at narrow large-text and tablet sizes. The test only asserts widget behavior and absence of Flutter layout exceptions; it is not a visual acceptance result.

```powershell
$env:PUB_CACHE = 'D:/CodexToolchains/pub-cache'
& 'D:/CodexToolchains/flutter-3.29.3/flutter/bin/flutter.bat' test test/settings_layout_test.dart
```

```powershell
$env:PUB_CACHE = 'D:/CodexToolchains/pub-cache'
& 'D:/CodexToolchains/flutter-3.29.3/flutter/bin/flutter.bat' analyze test/settings_layout_test.dart
```
