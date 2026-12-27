import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/cubits/app_accent_cubit.dart';
import 'package:wild/cubits/font_settings_cubit.dart';
import 'package:wild/pages/home/bookshelf_cubit.dart';
import 'package:wild/pages/novel/auto_scroll_config_cubit.dart';
import 'package:wild/pages/novel/bottom_bar_height_cubit.dart';
import 'package:wild/pages/novel/font_size_cubit.dart';
import 'package:wild/pages/novel/fullscreen_cubit.dart';
import 'package:wild/pages/novel/left_padding_cubit.dart';
import 'package:wild/pages/novel/line_height_cubit.dart';
import 'package:wild/pages/novel/novel_download_cubit.dart';
import 'package:wild/pages/novel/novel_download_info_cubit.dart';
import 'package:wild/pages/novel/paragraph_spacing_cubit.dart';
import 'package:wild/pages/novel/reader_type_cubit.dart';
import 'package:wild/pages/novel/right_padding_cubit.dart';
import 'package:wild/pages/novel/theme_cubit.dart';
import 'package:wild/pages/novel/top_bar_height_cubit.dart';
import 'package:wild/services/reading_progress.dart';
import 'package:wild/settings/settings_preferences.dart';
import 'package:wild/src/rust/api/wenku8.dart' as w8;
import 'package:wild/utils/app_info.dart';

void main() {
  test('ThemeCubit falls back on corrupt color values and guards close', () async {
    final theme = ThemeCubit(
      read: ({required key}) async =>
          key == 'reader_theme_mode' ? 'ReaderThemeMode.dark' : 'not-a-color',
      write: ({required key, required value}) async {},
    );
    await theme.loadTheme();
    expect(theme.state.themeMode, ReaderThemeMode.dark);
    expect(theme.state.lightBackgroundColor, Colors.white);
    expect(theme.state.darkTextColor, const Color(0xFFE0E0E0));
    await theme.close();

    final pending = Completer<String>();
    final closing = ThemeCubit(read: ({required key}) => pending.future);
    final future = closing.loadTheme();
    await closing.close();
    pending.complete('ReaderThemeMode.light');
    await future;
    expect(closing.isClosed, isTrue);
  });

  test('numeric reader setting cubits reject non-finite/out-of-range values and guard close', () async {
    var writes = 0;
    Future<void> noopWrite({required String key, required String value}) async {
      writes++;
    }

    for (final raw in ['NaN', 'Infinity', '-Infinity', '-5', '999']) {
      final fontSize = FontSizeCubit(read: ({required key}) async => raw, write: noopWrite);
      await fontSize.loadFontSize();
      expect(fontSize.state, FontSizeCubit.defaultFontSize);
      await fontSize.close();

      final lineHeight = LineHeightCubit(read: ({required key}) async => raw, write: noopWrite);
      await lineHeight.loadLineHeight();
      expect(lineHeight.state, LineHeightCubit.defaultLineHeight);
      await lineHeight.close();

      final spacing = ParagraphSpacingCubit(read: ({required key}) async => raw, write: noopWrite);
      await spacing.loadSpacing();
      expect(spacing.state, ParagraphSpacingCubit.defaultSpacing);
      await spacing.close();

      final left = LeftPaddingCubit(read: ({required key}) async => raw, write: noopWrite);
      await left.loadPadding();
      expect(left.state, LeftPaddingCubit.defaultPadding);
      await left.close();

      final right = RightPaddingCubit(read: ({required key}) async => raw, write: noopWrite);
      await right.loadPadding();
      expect(right.state, RightPaddingCubit.defaultPadding);
      await right.close();

      final topBar = TopBarHeightCubit(read: ({required key}) async => raw, write: noopWrite);
      await topBar.loadHeight();
      expect(topBar.state, TopBarHeightCubit.defaultHeight);
      await topBar.close();

      final bottomBar = BottomBarHeightCubit(read: ({required key}) async => raw, write: noopWrite);
      await bottomBar.loadHeight();
      expect(bottomBar.state, BottomBarHeightCubit.defaultHeight);
      await bottomBar.close();
    }

    final fontSize = FontSizeCubit(read: ({required key}) async => '20', write: noopWrite);
    await fontSize.loadFontSize();
    expect(fontSize.state, 20.0);
    await fontSize.updateFontSize(double.nan);
    await fontSize.updateFontSize(double.infinity);
    await fontSize.updateFontSize(4.0);
    await fontSize.updateFontSize(250.0);
    expect(fontSize.state, 20.0);
    expect(writes, 0);
    await fontSize.close();

    final lineHeight = LineHeightCubit(write: noopWrite);
    await lineHeight.updateLineHeight(0.5);
    await lineHeight.updateLineHeight(5.0);
    expect(lineHeight.state, LineHeightCubit.defaultLineHeight);
    expect(writes, 0);
    await lineHeight.close();

    final pending = Completer<String>();
    final closing = FontSizeCubit(read: ({required key}) => pending.future);
    final loading = closing.loadFontSize();
    await closing.close();
    pending.complete('22');
    await loading;
    expect(closing.isClosed, isTrue);
  });

  test('AutoScrollConfigCubit validates fields independently and guards close', () async {
    var writes = 0;
    final cubit = AutoScrollConfigCubit(
      read: ({required key}) async =>
          key == 'auto_scroll_speed' ? 'NaN' : '32',
      write: ({required key, required value}) async {
        writes++;
      },
    );
    await cubit.loadConfig();
    expect(cubit.state.scrollSpeed, AutoScrollConfigCubit.defaultScrollSpeed);
    expect(cubit.state.scrollInterval, 32);

    await cubit.updateScrollSpeed(0);
    await cubit.updateScrollSpeed(-5);
    await cubit.updateScrollSpeed(double.infinity);
    await cubit.updateScrollInterval(0);
    await cubit.updateScrollInterval(-1);
    expect(writes, 0);
    expect(cubit.state.scrollSpeed, AutoScrollConfigCubit.defaultScrollSpeed);
    expect(cubit.state.scrollInterval, 32);

    await cubit.close();
  });

  test('NovelDownloadInfoCubit populates volumes, blocks stale history, and guards close', () async {
    final staleHistory = Completer<w8.ReadingHistory?>();
    var historyCalls = 0;
    final download = w8.ExistsDownload(
      novelDownload: w8.NovelDownload(
        novelId: '42',
        novelName: '下载书',
        downloadStatus: 1,
        coverUrl: '',
        coverDownloadStatus: 1,
        author: '作者',
        tags: '',
        chooseChapterCount: 1,
        downloadChapterCount: 1,
        createTime: 0,
        downloadTime: 0,
        introduce: '',
        trending: '',
        isAnimated: false,
        finUpdate: '',
        status: '',
      ),
      novelDownloadVolume: const [
        w8.NovelDownloadVolume(
          id: 'v1',
          novelId: '42',
          volumeIdx: 0,
          title: '第一卷',
          downloadStatus: 1,
          createTime: 0,
        ),
      ],
      novelDownloadChapter: const [
        w8.NovelDownloadChapter(
          id: 'c1',
          title: '第一章',
          url: '',
          aid: '42',
          volumeId: 'v1',
          downloadStatus: 1,
          totalPicture: 0,
          chapterIdx: 0,
        ),
      ],
    );
    final cubit = NovelDownloadInfoCubit(
      '42',
      loadDownload: ({required novelId}) async => download,
      loadHistoryById: ({required novelId}) {
        historyCalls++;
        if (historyCalls == 1) return Future.value(null);
        return staleHistory.future;
      },
      removeDownload: ({required novelId}) async {},
    );

    await cubit.load();
    expect(cubit.volumes, hasLength(1));
    expect(cubit.volumes.single.chapters.single.cid, 'c1');

    final staleFuture = cubit.loadHistory();
    cubit.acceptListeningPosition(
      const ReadingProgress(
        bookId: '42',
        title: '下载书',
        volumeId: 'v1',
        volumeTitle: '第一卷',
        chapterId: 'c1',
        chapterTitle: '第一章',
        characters: 99,
        page: 3,
        cover: '',
        author: '作者',
      ),
    );
    staleHistory.complete(
      const w8.ReadingHistory(
        novelId: '42',
        novelName: '下载书',
        volumeId: 'v1',
        volumeName: '第一卷',
        chapterId: 'old',
        chapterTitle: '旧章',
        lastReadAt: 1,
        progress: 1,
        progressPage: 0,
        cover: '',
        author: '作者',
      ),
    );
    await staleFuture;
    final loaded = cubit.state as NovelDownloadInfoLoaded;
    expect(loaded.readingHistory?.chapterId, 'c1');
    expect(loaded.readingHistory?.progressPage, 3);
    await cubit.close();
  });

  test('AppInfo.fullVersion returns empty string when uninitialized', () {
    expect(AppInfo.fullVersion, '');
  });

  test('AppAccentCubit and FontSettingsCubit ignore mutations after close', () async {
    var writes = 0;
    final accent = AppAccentCubit(
      read: () async => 'system',
      write: (_) async => writes++,
    );
    await accent.close();
    await accent.select('iris');
    expect(writes, 0);

    final fonts = FontSettingsCubit(
      read: () async => '',
      write: (_) async => writes++,
    );
    await fonts.close();
    expect(await fonts.reset(FontScope.reader), isFalse);
    expect(writes, 0);
  });

  test('SettingsPreferencesCubit ignores updates after close or queued close', () async {
    var writes = 0;
    final firstWrite = Completer<void>();
    final cubit = SettingsPreferencesCubit(
      read: () async => '',
      write: (_) async {
        writes++;
        if (writes == 1) await firstWrite.future;
      },
    );

    final first = cubit.update((s) => s.copyWith(blackTheme: true));
    final second = cubit.update((s) => s.copyWith(tapToTurn: false));
    await Future<void>.delayed(Duration.zero);
    await cubit.close();
    firstWrite.complete();
    await Future.wait([first, second]);
    expect(writes, 1);

    await cubit.update((s) => s.copyWith(preventBack: true));
    expect(writes, 1);
  });

  test('FullscreenCubit ignores toggle after close', () async {
    final cubit = FullscreenCubit();
    cubit.toggle();
    expect(cubit.state, isTrue);
    await cubit.close();
    cubit.toggle();
    expect(cubit.state, isTrue);
  });

  test('NovelDownloadCubit discards stale loads, keeps visible on refresh error, and guards close', () async {
    w8.NovelDownload item(String id, String name) => w8.NovelDownload(
      novelId: id,
      novelName: name,
      downloadStatus: 1,
      coverUrl: '',
      coverDownloadStatus: 1,
      author: '作者',
      tags: '',
      chooseChapterCount: 1,
      downloadChapterCount: 1,
      createTime: 0,
      downloadTime: 0,
      introduce: '',
      trending: '',
      isAnimated: false,
      finUpdate: '',
      status: '',
    );

    final firstGate = Completer<List<w8.NovelDownload>>();
    var call = 0;
    final cubit = NovelDownloadCubit(
      load: () {
        call++;
        if (call == 1) return firstGate.future;
        if (call == 2) return Future.value([item('2', '新书')]);
        if (call == 3) return Future.error(StateError('offline'));
        return Future.value([item('3', '关闭后')]);
      },
    );

    final stale = cubit.loadDownloads();
    await cubit.loadDownloads();
    firstGate.complete([item('1', '旧书')]);
    await stale;
    expect(cubit.state.downloads.map((d) => d.novelId), ['2']);

    await cubit.loadDownloads(keepVisible: true);
    expect(cubit.state.downloads.map((d) => d.novelId), ['2']);
    expect(cubit.state.error, isNull);

    await cubit.close();
    await cubit.loadDownloads();
    expect(cubit.isClosed, isTrue);
  });

  test(
    'NovelDownloadInfoCubit sorts volumes/chapters by index and tolerates loadHistory failure',
    () async {
      final download = w8.ExistsDownload(
        novelDownload: const w8.NovelDownload(
          novelId: '99',
          novelName: '排序书',
          downloadStatus: 1,
          coverUrl: '',
          coverDownloadStatus: 1,
          author: '作者',
          tags: '',
          chooseChapterCount: 2,
          downloadChapterCount: 2,
          createTime: 0,
          downloadTime: 0,
          introduce: '',
          trending: '',
          isAnimated: false,
          finUpdate: '',
          status: '',
        ),
        novelDownloadVolume: const [
          w8.NovelDownloadVolume(
            id: 'v2',
            novelId: '99',
            volumeIdx: 2,
            title: '第二卷',
            downloadStatus: 1,
            createTime: 0,
          ),
          w8.NovelDownloadVolume(
            id: 'v1',
            novelId: '99',
            volumeIdx: 1,
            title: '第一卷',
            downloadStatus: 1,
            createTime: 0,
          ),
        ],
        novelDownloadChapter: const [
          w8.NovelDownloadChapter(
            id: 'c2',
            title: '第二章',
            url: '',
            aid: '99',
            volumeId: 'v1',
            downloadStatus: 1,
            totalPicture: 0,
            chapterIdx: 2,
          ),
          w8.NovelDownloadChapter(
            id: 'c1',
            title: '第一章',
            url: '',
            aid: '99',
            volumeId: 'v1',
            downloadStatus: 1,
            totalPicture: 0,
            chapterIdx: 1,
          ),
          w8.NovelDownloadChapter(
            id: 'c3',
            title: '第三章',
            url: '',
            aid: '99',
            volumeId: 'v2',
            downloadStatus: 1,
            totalPicture: 0,
            chapterIdx: 0,
          ),
        ],
      );
      var failHistory = false;
      final cubit = NovelDownloadInfoCubit(
        '99',
        loadDownload: ({required novelId}) async => download,
        loadHistoryById: ({required novelId}) async {
          if (failHistory) throw StateError('db error');
          return null;
        },
        removeDownload: ({required novelId}) async {},
      );
      await cubit.load();
      expect(cubit.volumes.map((v) => v.id), ['v1', 'v2']);
      expect(cubit.volumes.first.chapters.map((c) => c.cid), ['c1', 'c2']);

      failHistory = true;
      await cubit.loadHistory();
      expect(cubit.state, isA<NovelDownloadInfoLoaded>());
      await cubit.close();
    },
  );

  test('closed BookshelfCubit ignores selection and mutation calls safely', () async {
    final cubit = BookshelfCubit(
      loadCases: () async => const [],
      loadLocal: (_) async => const [],
      loadUnread: (_) async => const {},
    );
    await cubit.close();
    expect(cubit.toggleSelectMode, returnsNormally);
    expect(() => cubit.toggleBookSelection('b1'), returnsNormally);
    expect(await cubit.moveWenku8Books({'1'}, from: '0', to: '1'), isEmpty);
    expect(await cubit.removeShelfBooks({'1'}), isEmpty);
  });

  test('ReaderTypeCubit prevents stale loads, serializes writes, and guards close', () async {
    final loaded = Completer<String>();
    final written = <String>[];
    final cubit = ReaderTypeCubit(
      read: ({required key}) => loaded.future,
      write: ({required key, required value}) async {
        written.add(value);
      },
    );

    final loadFuture = cubit.loadType();
    await cubit.updateType(ReaderType.html);
    expect(cubit.state, ReaderType.html);
    loaded.complete(ReaderType.normal.toString());
    await loadFuture;
    expect(cubit.state, ReaderType.html);
    expect(written, [ReaderType.html.toString()]);

    // Invalid persisted value falls back to default when no newer update exists.
    final fallbackCubit = ReaderTypeCubit(
      read: ({required key}) async => 'invalid',
      write: ({required key, required value}) async {},
    );
    await fallbackCubit.loadType();
    expect(fallbackCubit.state, ReaderType.normal);
    await fallbackCubit.close();

    // Error on load falls back to default.
    final errorCubit = ReaderTypeCubit(
      read: ({required key}) async => throw StateError('boom'),
      write: ({required key, required value}) async {},
    );
    await errorCubit.loadType();
    expect(errorCubit.state, ReaderType.normal);
    await errorCubit.close();

    // Rapid sequential updates persist only the latest revision.
    final writeGate = Completer<void>();
    final rapidWrites = <String>[];
    final rapidCubit = ReaderTypeCubit(
      read: ({required key}) async => '',
      write: ({required key, required value}) async {
        rapidWrites.add(value);
        if (rapidWrites.length == 1) await writeGate.future;
      },
    );
    final f1 = rapidCubit.updateType(ReaderType.html);
    final f2 = rapidCubit.updateType(ReaderType.normal);
    final f3 = rapidCubit.updateType(ReaderType.html);
    expect(rapidCubit.state, ReaderType.html);
    writeGate.complete();
    await Future.wait([f1, f2, f3]);
    expect(rapidWrites.last, ReaderType.html.toString());
    await rapidCubit.close();

    // Closing guards late loadType() and ignores subsequent updateType().
    final closeWrites = <String>[];
    final closeLoad = Completer<String>();
    final closingCubit = ReaderTypeCubit(
      read: ({required key}) => closeLoad.future,
      write: ({required key, required value}) async {
        closeWrites.add(value);
      },
    );
    final lateLoad = closingCubit.loadType();
    await closingCubit.close();
    closeLoad.complete(ReaderType.html.toString());
    await lateLoad;
    await closingCubit.updateType(ReaderType.html);
    expect(closeWrites, isEmpty);
  });
}
