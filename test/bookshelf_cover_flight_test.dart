import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/pages/home/bookshelf_cubit.dart';
import 'package:wild/pages/home/bookshelf_page.dart';
import 'package:wild/services/reader_images.dart';
import 'package:wild/sources/book_source.dart';
import 'package:wild/sources/source_api.dart' show LocalShelfEntry;
import 'package:wild/src/rust/wenku8/models.dart';
import 'package:wild/theme/ios_glass_theme.dart';
import 'package:wild/theme/material_you.dart';
import 'package:wild/widgets/book_cover_motion.dart';
import 'package:wild/widgets/bookshelf_tile.dart';
import 'package:wild/widgets/novel_card.dart';

import 'support/epub_fixture.dart';

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      'shelf cover flight uses the tapped card image on $platform',
      (tester) async {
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
  }
}
