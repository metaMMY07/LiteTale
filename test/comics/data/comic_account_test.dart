import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:wild/comics/data/comic_account_service.dart';
import 'package:wild/comics/domain/comic_account.dart';
import 'package:wild/comics/domain/comic_models.dart';
import 'package:wild/comics/network/comic_http.dart';

const _config = ComicSourceConfig.copy;

ComicAccountService _service(MockClient client) => ComicAccountService(
  config: _config,
  transport: ComicHttpTransport(clientFactory: () => client),
  store: MemoryComicAccountStore(),
);

http.Response _json(Object value, {int status = 200}) => http.Response(
  jsonEncode(value),
  status,
  headers: const {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  test(
    'valid token is checked by a real profile request before storage',
    () async {
      final requests = <http.Request>[];
      final service = _service(
        MockClient((request) async {
          requests.add(request);
          expect(request.url.path, '/api/v3/member/info');
          expect(request.headers['authorization'], 'Token token-1');
          return _json({
            'code': 200,
            'results': {
              'user_id': 42,
              'username': 'reader',
              'nickname': 'Reader',
              'avatar': 'https://img/avatar.jpg',
            },
          });
        }),
      );
      final account = await service.acceptWebToken(token: 'token-1');
      expect(account.userId, '42');
      expect(account.nickname, 'Reader');
      expect(service.isLoggedIn, isTrue);
      expect(service.generation, 1);
      expect(requests.single.headers['authorization'], 'Token token-1');
    },
  );

  test('401 validation does not store a token', () async {
    final store = MemoryComicAccountStore();
    final service = ComicAccountService(
      config: _config,
      transport: ComicHttpTransport(
        clientFactory:
            () => MockClient(
              (_) async => _json({'code': 401, 'message': 'invalid'}),
            ),
      ),
      store: store,
    );
    await expectLater(
      service.acceptWebToken(token: 'bad'),
      throwsA(isA<Object>()),
    );
    expect(store.value, isNull);
    expect(service.isLoggedIn, isFalse);
  });

  test(
    'password login sends an encoded password and stores only after validation',
    () async {
      final requests = <http.Request>[];
      final service = _service(
        MockClient((request) async {
          requests.add(request);
          if (request.url.path == '/api/kb/web/login') {
            final body = Uri.splitQueryString(request.body);
            expect(body['username'], 'reader');
            expect(body['password'], isNot(contains('secret')));
            expect(body['salt'], isNotEmpty);
            return _json({
              'code': 200,
              'results': {'token': 'token-2'},
            });
          }
          expect(request.url.path, '/api/v3/member/info');
          return _json({
            'code': 200,
            'results': {'username': 'reader', 'nickname': 'Reader'},
          });
        }),
      );
      final account = await service.loginWithPassword(
        username: ' reader ',
        password: 'secret',
      );
      expect(account.token, 'token-2');
      expect(service.isLoggedIn, isTrue);
      expect(requests.length, 2);
    },
  );

  test('remote shelf is read only with an account token', () async {
    final requests = <http.Request>[];
    final service = _service(
      MockClient((request) async {
        requests.add(request);
        if (request.url.path == '/api/v3/member/info') {
          return _json({
            'code': 200,
            'results': {'username': 'reader'},
          });
        }
        if (request.url.path == '/api/v3/member/collect/comics') {
          expect(request.headers['authorization'], 'Token token-4');
          return _json({
            'code': 200,
            'results': {
              'total': 1,
              'list': [
                {
                  'comic': {'name': '远端书架', 'path_word': 'remote'},
                },
              ],
            },
          });
        }
        fail('unexpected request ${request.url}');
      }),
    );
    await service.acceptWebToken(token: 'token-4');
    final shelf = await service.remoteShelf();
    expect(shelf.total, 1);
    expect(shelf.items.single.pathWord, 'remote');
    expect(
      requests.where(
        (request) => request.url.path == '/api/v3/member/collect/comics',
      ),
      hasLength(1),
    );
  });

  test(
    'business-code 210 login failure is surfaced without storing a token',
    () async {
      final store = MemoryComicAccountStore();
      final service = ComicAccountService(
        config: _config,
        transport: ComicHttpTransport(
          clientFactory:
              () => MockClient(
                (_) async => _json({'code': 210, 'message': '请到官网更新最新 APP'}),
              ),
        ),
        store: store,
      );
      await expectLater(
        service.loginWithPassword(username: 'reader', password: 'secret'),
        throwsA(
          isA<ComicException>().having(
            (error) => error.message,
            'message',
            contains('官网'),
          ),
        ),
      );
      expect(store.value, isNull);
      expect(service.isLoggedIn, isFalse);
    },
  );

  test(
    'remote bookmark requires an explicit call and sends the account token',
    () async {
      final requests = <http.Request>[];
      final service = _service(
        MockClient((request) async {
          requests.add(request);
          if (request.url.path == '/api/v3/member/info') {
            return _json({
              'code': 200,
              'results': {'username': 'reader'},
            });
          }
          if (request.url.path == '/api/v3/member/collect/comic') {
            expect(request.method, 'POST');
            expect(request.headers['authorization'], 'Token token-3');
            expect(request.body, contains('comic_id=book'));
            expect(request.body, contains('is_collect=1'));
            return _json({'code': 200, 'results': {}});
          }
          fail('unexpected request ${request.url}');
        }),
      );
      await service.acceptWebToken(token: 'token-3');
      await service.setRemoteBookmark(
        const ComicSummary(
          site: ComicSite.copy,
          pathWord: 'book',
          title: 'Book',
          coverUrl: '',
        ),
        saved: true,
      );
      expect(
        requests.where((request) => request.method == 'POST'),
        hasLength(1),
      );
    },
  );

  test('ensureLoaded retries after read failure and logout beats in-flight read', () async {
    var attempts = 0;
    final store = _ControlledAccountStore(() async {
      attempts++;
      if (attempts == 1) throw StateError('keychain busy');
      return const ComicAccount(
        site: ComicSite.copy,
        token: 'restored-token',
        userId: '7',
        username: 'reader',
      );
    });
    final service = ComicAccountService(
      config: _config,
      transport: ComicHttpTransport(
        clientFactory: () => MockClient((_) async => http.Response('', 404)),
      ),
      store: store,
    );
    await expectLater(service.ensureLoaded(), throwsStateError);
    final loaded = await service.ensureLoaded();
    expect(loaded?.token, 'restored-token');
    expect(attempts, 2);

    // Logout while ensureLoaded() is suspended must not resurrect the old account.
    final readGate = Completer<ComicAccount?>();
    final racingStore = _ControlledAccountStore(() => readGate.future);
    final racing = ComicAccountService(
      config: _config,
      transport: ComicHttpTransport(
        clientFactory: () => MockClient((_) async => http.Response('', 404)),
      ),
      store: racingStore,
    );
    final loadFuture = racing.ensureLoaded();
    await racing.logout();
    readGate.complete(
      const ComicAccount(
        site: ComicSite.copy,
        token: 'stale-token',
        userId: '9',
        username: 'old',
      ),
    );
    expect(await loadFuture, isNull);
    expect(racing.isLoggedIn, isFalse);
  });
}

class _ControlledAccountStore implements ComicAccountStore {
  _ControlledAccountStore(this._onRead);
  final Future<ComicAccount?> Function() _onRead;
  ComicAccount? value;

  @override
  Future<ComicAccount?> read() => _onRead();

  @override
  Future<void> write(ComicAccount account) async {
    value = account;
  }

  @override
  Future<void> clear() async {
    value = null;
  }
}
