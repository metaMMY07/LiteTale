import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:wild/settings/app_logs.dart';

void main() {
  test('AppLogs.record enforces valid severities, levels, and message cap', () async {
    final temp = await Directory.systemTemp.createTemp('litetale_app_logs_');
    addTearDown(() async {
      if (await temp.exists()) await temp.delete(recursive: true);
    });

    final logs = AppLogs();
    await logs.initialize(temp.path);

    logs.level = 'error';
    await logs.record('warn', 'should ignore unknown severity');
    await logs.record('off', 'should ignore off severity');
    await logs.record('info', 'should ignore info at error level');
    await logs.record('debug', 'should ignore debug at error level');
    await logs.record('error', 'a' * 257);
    expect(logs.entries, isEmpty);

    await logs.record('error', 'recorded error');
    expect(logs.entries.map((e) => e.message), ['recorded error']);

    logs.level = 'info';
    await logs.record('info', 'recorded info');
    await logs.record('debug', 'ignored debug at info level');
    expect(logs.entries.map((e) => e.message), [
      'recorded info',
      'recorded error',
    ]);

    logs.level = 'debug';
    await logs.record('debug', 'recorded debug');
    expect(logs.entries.first.message, 'recorded debug');

    logs.level = 'off';
    await logs.record('error', 'ignored when off');
    await logs.record('warn', 'ignored unknown when off');
    expect(logs.entries, hasLength(3));

    logs.level = 'invalid';
    await logs.record('error', 'ignored when level is unknown');
    expect(logs.entries, hasLength(3));
  });
}
