import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:wild/services/wenku8_host.dart';
import 'package:wild/src/rust/api/wenku8.dart';
import 'package:wild/sources/source_api.dart' show invalidateWenku8ReadingCache;

class ApiHostCubit extends Cubit<String> {
  ApiHostCubit({
    Future<String> Function()? read,
    Future<void> Function(String)? write,
  }) : _read = read ?? getApiHost,
       _write = write ?? ((value) => setApiHost(apiHost: value)),
       super('') {
    initialized = _loadApiHost();
  }

  final Future<String> Function() _read;
  final Future<void> Function(String) _write;
  late final Future<void> initialized;
  Future<void> _pendingWrite = Future.value();
  int _revision = 0;

  Future<void> _loadApiHost() async {
    try {
      final apiHost = normalizeWenku8Host(await _read());
      if (!isClosed) emit(apiHost.isEmpty ? defaultWenku8Host : apiHost);
    } catch (_) {
      if (!isClosed) emit(defaultWenku8Host);
    }
  }

  Future<void> updateApiHost(String apiHost) async {
    final normalized = normalizeWenku8Host(apiHost);
    final revision = ++_revision;
    final next = _pendingWrite.then((_) async {
      await initialized;
      if (isClosed || revision != _revision) return;
      final target = normalized.isEmpty ? defaultWenku8Host : normalized;
      try {
        if (target != state) {
          invalidateWenku8ReadingCache();
        }
        await _write(normalized);
        if (!isClosed && revision == _revision) {
          emit(target);
        }
      } catch (_) {
        if (!isClosed && revision == _revision) {
          await _loadApiHost();
        }
        rethrow;
      }
    });
    _pendingWrite = next.catchError((Object _) {});
    await next;
  }

  Future<void> resetToDefault() async {
    await updateApiHost('');
  }
}
