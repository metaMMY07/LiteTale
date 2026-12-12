import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/pages/home/bookshelf_cubit.dart';
import 'package:wild/pages/home/bookshelf_page.dart';
import 'package:wild/cubits/comics/comic_repository_scope.dart';
import 'package:wild/services/reader_images.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/source_api.dart'
    show LocalShelfEntry, bookshelfSelectedSource;
import 'package:wild/src/rust/wenku8/models.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/apple_book_cover.dart';
import 'package:wild/widgets/book_cover_image.dart';
import 'package:wild/widgets/book_cover_motion.dart';
import 'package:wild/widgets/book_details_view.dart';
import 'package:wild/widgets/book_grid_delegate.dart';
import 'package:wild/widgets/bookshelf_tile.dart';
import 'package:wild/widgets/novel_card.dart';
import 'package:wild/widgets/novel_cover_card.dart';

import 'support/epub_fixture.dart';

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      'shelf cover flight uses the tapped card image on $platform',
      (tester) async {
        final prevSource = activeSource.value;
        final prevShelf = bookshelfSelectedSource.value;
        final prevComicMode = ComicWorkspaceController.instance.comicModeActive.value;
        addTearDown(() {
          activeSource.value = prevSource;
          bookshelfSelectedSource.value = prevShelf;
          ComicWorkspaceController.instance.setComicMode(prevComicMode);
        });
        activeSource.value = SourceId.lnovel;
        bookshelfSelectedSource.value = SourceId.lnovel.name;
        ComicWorkspaceController.instance.setComicMode(false);
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        const coverUrl = 'https://example.test/shelf-flight.png';
        final imageBytes = epubFixturePng();
        await tester.runAsync(
          () => ReaderImageRepository.instance.read(
            ReaderImageRef(
              source: SourceId.lnovel,
              url: coverUrl,
              readLocal: () async => imageBytes,
            ),
          ),
        );
        final entry = (
          book: const BookcaseItem(
            aid: 'lnv:shelf-flight',
            bid: 'lnv:shelf-flight',
            title: '飞行封面',
            author: '',
            cid: '',
            chapterName: '',
          ),
          coverUrl: coverUrl,
        );
        final cubit = BookshelfCubit(
          localSources: () => [SourceId.lnovel],
          loadLocal: (_) async => <LocalShelfEntry>[entry],
          loadUnread: (_) async => const {},
        )..setWenku8Enabled(false);
        addTearDown(cubit.close);
        await cubit.loadLocalShelves();

        Object? arguments;
        await tester.pumpWidget(
          BlocProvider.value(
            value: cubit,
            child: MaterialApp(
              theme:
                  platform == TargetPlatform.iOS
                      ? iosGlassTheme(Brightness.light)
                      : materialYouTheme(
                        Brightness.light,
                        seedColor: Colors.blue,
                      ),
              onGenerateRoute: (settings) {
                if (settings.name != '/novel/info') return null;
                arguments = settings.arguments;
                final args = settings.arguments;
                final bookId =
                    args is Map ? args['novelId'] as String : args as String;
                final flight =
                    args is Map
                        ? args['coverFlight'] as BookCoverFlight?
                        : null;
                if (flight != null) {
                  return BookCoverRoute<void>(
                    settings: settings,
                    flight: flight,
                    builder:
                        (_) => Scaffold(body: Center(child: Text('详情$bookId'))),
                  );
                }
                return MaterialPageRoute<void>(
                  settings: settings,
                  builder:
                      (_) => Scaffold(body: Center(child: Text('详情$bookId'))),
                );
              },
              home: const BookshelfPage(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pump(const Duration(milliseconds: 600));
        final cardType =
            platform == TargetPlatform.iOS ? BookshelfTile : NovelCard;
        final card = find.widgetWithText(cardType, '飞行封面');
        expect(card, findsOneWidget);
        final heroes = find.descendant(of: card, matching: find.byType(Hero));
        expect(heroes, findsOneWidget);
        final sourceTag = tester.widget<Hero>(heroes).tag;

        await tester.tap(card);
        await tester.pumpAndSettle();
        expect(arguments, isA<Map>());
        expect((arguments as Map)['novelId'], 'lnv:shelf-flight');
        final flight = (arguments as Map)['coverFlight'];
        expect(
          flight,
          isA<BookCoverFlight>(),
          reason: 'a decoded, current cover must ride the detail route',
        );
        expect((flight as BookCoverFlight).tag, same(sourceTag));
        expect(find.text('详情lnv:shelf-flight'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(platform),
    );

    testWidgets(
      'home and shelf covers match detail and flying shuttle geometry on $platform',
      (tester) async {
        tester.view.physicalSize = const Size(320, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        const coverUrl = 'https://example.test/geometry-flight.png';
        final imageBytes = epubFixturePng();
        await tester.runAsync(
          () => ReaderImageRepository.instance.read(
            ReaderImageRef(
              source: SourceId.lnovel,
              url: coverUrl,
              readLocal: () async => imageBytes,
            ),
          ),
        );
        final expectedRadius = BorderRadius.circular(
          platform == TargetPlatform.iOS ? AppleBookCover.coverRadius : 24,
        );
        final novel = const NovelCover(
          aid: 'lnv:geom',
          title: '窄屏大字几何统一封面标题测试',
          img: coverUrl,
          detailUrl: '',
        );

        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(
              size: Size(320, 844),
              textScaler: TextScaler.linear(1.6),
            ),
            child: MaterialApp(
              theme:
                  platform == TargetPlatform.iOS
                      ? iosGlassTheme(Brightness.light)
                      : materialYouTheme(
                        Brightness.light,
                        seedColor: Colors.blue,
                      ),
              onGenerateRoute: (settings) {
                if (settings.name != '/novel/info') return null;
                final args = settings.arguments as Map<String, dynamic>;
                final flight = args['coverFlight'] as BookCoverFlight;
                return BookCoverRoute<void>(
                  settings: settings,
                  flight: flight,
                  builder:
                      (_) => Scaffold(
                        body: BookDetailsHeader(
                          source: SourceId.lnovel,
                          renderBackdrop: false,
                        ),
                      ),
                );
              },
              home: Scaffold(
                body: GridView.builder(
                  gridDelegate: const BookGridDelegate(
                    childAspectRatio: 207 / 307,
                  ),
                  itemCount: 1,
                  itemBuilder: (_, _) => NovelCoverCard(novel: novel),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 80)),
        );
        await tester.pump(const Duration(milliseconds: 600));

        final sourceHero = find.descendant(
          of: find.byType(NovelCoverCard),
          matching: find.byType(Hero),
        );
        final sourceRect = tester.getRect(sourceHero);
        final sourceImage = find.descendant(
          of: sourceHero,
          matching: find.byKey(const ValueKey('cover-reveal')),
        );
        final originalImage = tester.element(sourceImage);
        final sourceRatio = sourceRect.width / sourceRect.height;
        final sourceClip = tester.widget<ClipRRect>(
          find
              .descendant(of: sourceHero, matching: find.byType(ClipRRect))
              .first,
        );
        expect(sourceClip.borderRadius, expectedRadius);

        await tester.tap(find.byType(NovelCoverCard));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 120));

        final flyingClip = tester.widget<ClipRRect>(
          find
              .ancestor(
                of: find.byType(RawImage),
                matching: find.byType(ClipRRect),
              )
              .first,
        );
        expect(flyingClip.borderRadius, expectedRadius);
        expect(tester.widget<RawImage>(find.byType(RawImage)).fit, BoxFit.cover);
        final flyingRect = tester.getRect(find.byType(RawImage));
        expect(flyingRect.width / flyingRect.height, closeTo(sourceRatio, .01));

        await tester.pumpAndSettle();
        final detailCover = find.descendant(
          of: find.byType(BookDetailsHeader),
          matching: find.byType(BookCoverImage),
        );
        final detailRect = tester.getRect(detailCover);
        expect(detailRect.width / detailRect.height, closeTo(sourceRatio, .01));
        expect(
          tester.widget<BookCoverImage>(detailCover).fit,
          BoxFit.cover,
        );
        expect(
          tester.widget<BookCoverImage>(detailCover).borderRadius,
          expectedRadius,
        );
        if (platform == TargetPlatform.iOS) {
          // Simulate a long visit that evicted the grid's decoded cache.
          PaintingBinding.instance.imageCache.clear();
          PaintingBinding.instance.imageCache.clearLiveImages();
          Navigator.of(tester.element(detailCover)).pop();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 120));
          expect(originalImage.mounted, isTrue);
          await tester.pumpAndSettle();
          expect(tester.element(sourceImage), same(originalImage));
          expect(tester.widget<FadeTransition>(sourceImage).opacity.value, 1);
          expect(tester.getRect(sourceHero), sourceRect);
        }
        expect(tester.takeException(), isNull);
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }
}
