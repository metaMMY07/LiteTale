import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/src/rust/api/database.dart';

enum ReaderType { normal, html }

typedef ReaderTypeRead = Future<String> Function({required String key});
typedef ReaderTypeWrite =
    Future<void> Function({required String key, required String value});

class ReaderTypeCubit extends Cubit<ReaderType> {
  static const String _key = 'reader_type';
  static const ReaderType _defaultType = ReaderType.normal;

  ReaderTypeCubit({ReaderTypeRead? read, ReaderTypeWrite? write})
    : _read = read ?? loadProperty,
      _write = write ?? saveProperty,
      super(_defaultType);

  final ReaderTypeRead _read;
  final ReaderTypeWrite _write;
  int _revision = 0;
  Future<void> _pendingWrite = Future<void>.value();

  Future<void> loadType() async {
    final revision = _revision;
    try {
      final savedValue = await _read(key: _key);
      if (isClosed || revision != _revision) return;
      if (savedValue.isNotEmpty) {
        emit(
          ReaderType.values.firstWhere(
            (type) => type.toString() == savedValue,
            orElse: () => _defaultType,
          ),
        );
      }
    } catch (_) {
      if (!isClosed && revision == _revision) emit(_defaultType);
    }
  }

  Future<void> updateType(ReaderType type) {
    if (isClosed) return Future<void>.value();
    final revision = ++_revision;
    emit(type);
    _pendingWrite = _pendingWrite.then((_) async {
      if (isClosed || revision != _revision) return;
      try {
        await _write(key: _key, value: type.toString());
      } catch (_) {
        // Keep in-memory state even if persistence fails.
      }
    });
    return _pendingWrite;
  }
}