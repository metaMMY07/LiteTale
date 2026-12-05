import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'comic_models.dart';

class ComicAccount {
  const ComicAccount({
    required this.site,
    required this.token,
    this.userId = '',
    this.username = '',
    this.nickname = '',
    this.avatar = '',
  });

  final ComicSite site;
  final String token;
  final String userId;
  final String username;
  final String nickname;
  final String avatar;

  String get displayName {
    if (nickname.trim().isNotEmpty) return nickname.trim();
    if (username.trim().isNotEmpty) return username.trim();
    return '拷贝漫画账号';
  }

  ComicAccount copyWith({
    String? token,
    String? userId,
    String? username,
    String? nickname,
    String? avatar,
  }) => ComicAccount(
    site: site,
    token: token ?? this.token,
    userId: userId ?? this.userId,
    username: username ?? this.username,
    nickname: nickname ?? this.nickname,
    avatar: avatar ?? this.avatar,
  );

  Map<String, dynamic> toJson() => {
    'site': site.name,
    'token': token,
    'user_id': userId,
    'username': username,
    'nickname': nickname,
    'avatar': avatar,
  };

  factory ComicAccount.fromJson(Map<String, dynamic> json) => ComicAccount(
    site: ComicSite.values.firstWhere(
      (site) => site.name == json['site']?.toString(),
      orElse: () => ComicSite.copy,
    ),
    token: json['token']?.toString() ?? '',
    userId: json['user_id']?.toString() ?? '',
    username: json['username']?.toString() ?? '',
    nickname: json['nickname']?.toString() ?? '',
    avatar: json['avatar']?.toString() ?? '',
  );
}

abstract interface class ComicAccountStore {
  Future<ComicAccount?> read();
  Future<void> write(ComicAccount account);
  Future<void> clear();
}

class MemoryComicAccountStore implements ComicAccountStore {
  MemoryComicAccountStore([this.value]);
  ComicAccount? value;

  @override
  Future<ComicAccount?> read() async => value;

  @override
  Future<void> write(ComicAccount account) async => value = account;

  @override
  Future<void> clear() async => value = null;
}

/// COPY has its own token, account identity and storage key. It never reads the
/// novel/EPUB or HOT credentials.
class SecureComicAccountStore implements ComicAccountStore {
  SecureComicAccountStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'litetale.comics.copy.account.v1';
  final FlutterSecureStorage _storage;

  @override
  Future<ComicAccount?> read() async {
    final raw = await _storage.read(key: _key);
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return ComicAccount.fromJson(Map<String, dynamic>.from(decoded));
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> write(ComicAccount account) =>
      _storage.write(key: _key, value: jsonEncode(account.toJson()));

  @override
  Future<void> clear() => _storage.delete(key: _key);
}
