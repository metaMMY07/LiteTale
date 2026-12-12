import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:wild/comics/network/comic_network_settings.dart';

class _LoopbackHttpOverrides extends HttpOverrides {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('COPY transport uses the configured HTTP and SOCKS5 proxies', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final settings = ComicNetworkSettings.instance;
    await settings.ensureLoaded();
    final requests = <List<int>>[];
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final accept = server.listen((socket) {
      socket.listen((bytes) {
        requests.add(bytes.toList());
        if (bytes.first == 5) {
          socket.add([5, 255]);
        } else {
          socket.write('HTTP/1.1 502 Bad Gateway\r\nContent-Length: 0\r\n\r\n');
        }
        socket.close();
      }, onError: (_) {});
    });
    try {
      for (final type in ComicProxyType.values) {
        await settings.setProxy(
          ComicProxyMode.manual,
          endpoint: ComicProxyEndpoint('127.0.0.1', server.port, type),
        );
          final client = HttpOverrides.runWithHttpOverrides(
            settings.createClient,
            _LoopbackHttpOverrides(),
          );
        try {
          await expectLater(
            client.get(Uri.https('example.invalid', '/')),
            throwsA(isA<Exception>()),
          );
        } finally {
          client.close();
        }
      }
      expect(
        ascii.decode(requests.first),
        startsWith('CONNECT example.invalid:443'),
      );
      expect(requests.last, [5, 1, 0]);
    } finally {
      await accept.cancel();
      await server.close();
      await settings.setProxy(ComicProxyMode.system);
    }
  });
}
