import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

/// COPY's normal public app request envelope (Kira v1.7.8, MIT).
/// The signing material is the MD5 of the official APK's public certificate,
/// not an account password/token. No novel or account credentials are read.
class CopyAppProtocol {
  CopyAppProtocol({DateTime Function()? now}) : _now = now ?? DateTime.now;

  static final instance = CopyAppProtocol();
  static const certificateMd5 = '3af08590311032efe0660550a0563a53';
  static const version = '3.1.1';
  static const versionCode = '85';
  final DateTime Function() _now;
  String _device = _newIdentity();
  Future<void>? _preparing;

  Future<void> prepareIdentity() => _preparing ??= _prepareIdentity();

  Future<void> _prepareIdentity() async {
    try {
      final root = await getApplicationSupportDirectory();
      await root.create(recursive: true);
      final file = File('${root.path}/copy_client_identity_v1');
      if (await file.exists()) {
        final saved = (await file.readAsString()).trim();
        if (RegExp(r'^[a-zA-Z0-9]{16}$').hasMatch(saved)) {
          _device = saved;
          return;
        }
      }
      await file.writeAsString(_device, flush: true);
    } catch (_) {
      // An unavailable optional preference store retains a stable session ID.
    }
  }

  Map<String, String> headers() {
    final now = _now().toUtc();
    final stamp = (now.millisecondsSinceEpoch ~/ 1000).toString();
    final date = now.add(const Duration(hours: 8));
    final day =
        '${date.year}.${date.month.toString().padLeft(2, '0')}.'
        '${date.day.toString().padLeft(2, '0')}';
    return {
      'User-Agent': 'COPY/$version',
      'source': 'copyApp',
      'version': version,
      'versioncode': versionCode,
      'platform': '3',
      'region': '1',
      'webp': '1',
      'device': _device,
      'deviceinfo': 'LiteTale',
      'pseudoid': _device,
      'umstring': md5.convert(utf8.encode(certificateMd5)).toString(),
      'Referer': 'com.copymanga.app-$version',
      'Accept': 'application/json',
      'Content-Type': 'application/x-www-form-urlencoded',
      'Authorization': 'Token ',
      'dt': day,
      'X-Auth-Timestamp': stamp,
      'X-Auth-Signature':
          Hmac(
            sha256,
            utf8.encode(certificateMd5),
          ).convert(utf8.encode(stamp)).toString(),
    };
  }

  static String _newIdentity() {
    const alphabet =
        'abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789';
    final random = Random.secure();
    return List.generate(
      16,
      (_) => alphabet[random.nextInt(alphabet.length)],
    ).join();
  }
}
