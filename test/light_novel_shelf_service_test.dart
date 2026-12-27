import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wild/services/light_novel_shelf_service.dart';
import 'package:wild/services/read_request.dart';
import 'package:wild/services/shelf_api_error.dart';
import 'package:wild/services/shelf_device_id.dart';
import 'package:wild/sources/light_novel_shelf_source.dart';

void main() {
  test('decodes public SignalR payload and normalizes display text', () {
    final books = decodeLightNovelShelfLatestBooks({
      'success': true,
      'response': {
        'data': [
          {
            'Id': 123,
            'Title': '  示例\n轻小说  ',
            'SeriesTitle': ' 示例系列 ',
            'Cover': 'https://example.com/cover.webp',
            'UserName': ' 录入者 ',
            'Category': {'Name': '文库本', 'ShortName': '文库'},
            'LastUpdatedAt': '2026-09-02T00:00:00Z',
          },
        ],
      },
    });

    expect(books, hasLength(1));
    expect(books.single.id, 123);
    expect(books.single.title, '示例 轻小说');
    expect(books.single.seriesTitle, '示例系列');
    expect(books.single.subtitle, '文库本 · 录入者');
    expect(books.single.webUrl, 'https://www.lightnovel.app/book/info/123');
    expect(books.single.lastUpdatedAt, DateTime.utc(2026, 9, 2));
  });

  test('allows missing optional fields and string IDs', () {
    final books = decodeLightNovelShelfLatestBooks({
      'Success': true,
      'Response': {
        'Data': [
          {
            'id': '321',
            'title': '示例',
            'cover': 'https://example.com/cover.webp',
          },
        ],
      },
    });
    expect(books.single.id, 321);
    expect(books.single.subtitle, isEmpty);
    expect(books.single.seriesTitle, isNull);
    expect(books.single.lastUpdatedAt, isNull);
  });

  test('accepts an empty feed', () {
    expect(
      decodeLightNovelShelfLatestBooks({
        'success': true,
        'response': {'data': []},
      }),
      isEmpty,
    );
  });

  test('rejects failed responses', () {
    expect(
      () => decodeLightNovelShelfLatestBooks({
        'success': false,
        'msg': 'user is unauthorized',
      }),
      throwsA(isA<ShelfApiException>()),
    );
  });

  test('rejects malformed responses instead of showing unusable cards', () {
    for (final result in [
      null,
      {'success': true},
      {'success': true, 'response': {}},
      {
        'success': true,
        'response': {
          'data': [{}],
        },
      },
    ]) {
      expect(
        () => decodeLightNovelShelfLatestBooks(result),
        throwsFormatException,
      );
    }
  });

  test(
    'live anonymous feed can be loaded and cached',
    () async {
      String? savedId;
      final identity = ShelfDeviceId(
        readValue: () async => savedId,
        writeValue: (id) async {
          savedId = id;
        },
      );
      final service = LightNovelShelfService(deviceId: identity.value);
      final books = await service.fetchLatestBooks(forceRefresh: true);
      expect(books, isNotEmpty);
      expect(books.length, lessThanOrEqualTo(6));
      expect(
        books.every((book) => book.coverUrl.startsWith('https://')),
        isTrue,
      );
      final cached = await service.fetchLatestBooks();
      expect(cached.map((book) => book.id), books.map((book) => book.id));
    },
    skip: !const bool.fromEnvironment('LIGHT_NOVEL_SHELF_LIVE_TEST'),
    timeout: const Timeout(Duration(seconds: 45)),
  );

  test(
    'shelfReaderContent escapes forged image markers and handles blank src / bad URLs',
    () {
      final text = shelfReaderContent(
        '<p>正文 &lt;!--image--&gt;https://evil.example/fake.jpg&lt;!--image--&gt;</p>'
        '<img src="" data-src="/lazy.jpg">'
        '<img src="http://[::bad">',
      );
      expect(
        text,
        contains('<!--image-->https://www.lightnovel.app/lazy.jpg<!--image-->'),
      );
      expect(text, isNot(contains('<!--image-->https://evil.example')));
      expect(text, contains('＜!--image-->https://evil.example/fake.jpg'));
    },
  );

  test(
    'LightNovelShelfSource.chapter rejects stale response after clearSessionCache',
    () async {
      final contentGate = Completer<Object?>();
      final source = LightNovelShelfSource(
        invoke: (method, args) {
          if (method == 'GetBookInfo') {
            return Future.value({
              'Book': {
                'Id': 1,
                'Title': 'Book',
                'Chapters': [
                  {'Id': 10, 'Title': 'Ch 1'},
                ],
              },
            });
          }
          return contentGate.future;
        },
      );
      final pending = source.chapter('lns:1', 'lns:1:10');
      await Future<void>.delayed(Duration.zero);
      source.clearSessionCache();
      contentGate.complete({
        'Chapter': {'Content': '<p>old account text</p>'},
      });
      await expectLater(pending, throwsA(isA<ShelfApiException>()));
    },
  );

  test('rejects non-finite numeric IDs as FormatException', () {
    for (final badId in [double.nan, double.infinity]) {
      expect(
        () => decodeLightNovelShelfLatestBooks({
          'success': true,
          'response': {
            'data': [
              {
                'Id': badId,
                'Title': '示例',
                'Cover': 'https://example.com/cover.webp',
              },
            ],
          },
        }),
        throwsFormatException,
      );
    }
  });

  test('cancelling GetComments during retry backoff aborts promptly', () async {
    final firstHit = Completer<void>();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((req) async {
      if (!firstHit.isCompleted) firstHit.complete();
      req.response.statusCode = 500;
      await req.response.close();
    });
    final service = LightNovelShelfService(
      testHub: Uri.parse('ws://127.0.0.1:${server.port}/hub'),
      deviceId: () async => 'test-device',
      retryDelay: const Duration(seconds: 5),
    );
    final request = ReadRequest();
    final pending = ReadRequest.run(
      request,
      () => service.invoke('GetComments', const {}),
    );
    final checked = expectLater(pending, throwsA(isA<ReadCancelled>()));
    await firstHit.future;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    request.cancel();
    await checked.timeout(const Duration(seconds: 1));
  });

  test('shelfReaderContent caps deep nesting and strips noscript', () {
    final deep = '${'<div>' * 80}过深${'</div>' * 80}';
    final text = shelfReaderContent(
      '<p>前文</p><noscript>隐藏内容</noscript>$deep<p>后文</p>',
    );
    expect(text, contains('前文'));
    expect(text, contains('后文'));
    expect(text, isNot(contains('隐藏内容')));
    expect(text, isNot(contains('过深')));
  });

  test(
    'LightNovelShelfSource parses TotalPages safely and validates container shapes',
    () async {
      final nanSource = LightNovelShelfSource(
        invoke: (method, _) async => {
          'Data': <Object>[],
          'TotalPages': double.nan,
        },
      );
      expect((await nanSource.list(page: 2)).maxPage, 2);

      final strSource = LightNovelShelfSource(
        invoke: (method, _) async => {
          'Data': <Object>[],
          'TotalPages': ' 5 ',
        },
      );
      expect((await strSource.list(page: 1)).maxPage, 5);

      final badShape = LightNovelShelfSource(
        invoke: (method, _) async => 'unexpected',
      );
      await expectLater(badShape.categories(), throwsFormatException);
      await expectLater(badShape.rank(7), throwsFormatException);
      await expectLater(badShape.detail('lns:1'), throwsFormatException);
    },
  );

  test('rejects non-positive IDs and invalid cover URLs', () {
    for (final item in [
      {'Id': 0, 'Title': '示例', 'Cover': 'https://example.com/a.jpg'},
      {'Id': -3, 'Title': '示例', 'Cover': 'https://example.com/a.jpg'},
      {'Id': 1, 'Title': '示例', 'Cover': 'javascript:alert(1)'},
      {'Id': 1, 'Title': '示例', 'Cover': 'ftp://example.com/a.jpg'},
      {
        'Id': 1,
        'Title': '示例',
        'Cover': 'https://user:pass@example.com/a.jpg',
      },
      {'Id': 1, 'Title': '示例', 'Cover': '/relative.jpg'},
    ]) {
      expect(
        () => decodeLightNovelShelfLatestBooks({
          'success': true,
          'response': {
            'data': [item],
          },
        }),
        throwsFormatException,
      );
    }
  });
}
