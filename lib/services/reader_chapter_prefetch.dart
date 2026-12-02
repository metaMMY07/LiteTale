import 'dart:async';

import 'package:wild/src/rust/wenku8/models.dart';

typedef ReaderPrefetchLoad =
    Future<void> Function({
      required String aid,
      required String cid,
      required bool Function() isCurrent,
    });

/// Plans a sliding window of neighbouring chapters after the current chapter
/// has been displayed. Replacing/closing the reader invalidates pending and
/// active speculation.
class ReaderChapterPrefetch {
  ReaderChapterPrefetch(
    this._load, {
    this.delay = const Duration(milliseconds: 900),
    this.windowAhead = 1,
    this.windowBehind = 0,
    this.stepDelay = const Duration(milliseconds: 800),
    bool Function(String aid, String cid)? isCached,
    void Function(String aid, List<String> windowCids)? onWindowPlanned,
    void Function()? onCancel,
  }) : _isCached = isCached,
       _onWindowPlanned = onWindowPlanned,
       _onCancel = onCancel;

  final ReaderPrefetchLoad _load;
  final Duration delay;
  final int windowAhead;
  final int windowBehind;
  final Duration stepDelay;
  final bool Function(String aid, String cid)? _isCached;
  final void Function(String aid, List<String> windowCids)? _onWindowPlanned;
  final void Function()? _onCancel;

  Timer? _timer;
  Timer? _stepTimer;
  Completer<void>? _stepWaiter;
  int _generation = 0;
  (String, String)? _target;

  void _cancelStepDelay() {
    _stepTimer?.cancel();
    _stepTimer = null;
    final waiter = _stepWaiter;
    _stepWaiter = null;
    if (waiter != null && !waiter.isCompleted) {
      waiter.complete();
    }
  }

  void cancel() {
    _generation++;
    _timer?.cancel();
    _timer = null;
    _cancelStepDelay();
    _target = null;
    _onCancel?.call();
  }

  /// A tap on the chapter already being fetched adopts that request. Merely
  /// scheduled work is cancelled so the foreground can start immediately.
  void foreground(String aid, String cid) {
    if (_target == (aid, cid)) {
      _timer?.cancel();
      _timer = null;
      _cancelStepDelay();
    } else {
      cancel();
    }
  }

  void schedule({
    required String aid,
    required String cid,
    required List<Volume> volumes,
    required bool Function() isCurrent,
  }) {
    cancel();
    if (!isCurrent()) return;
    final plan = planWindow(
      aid,
      cid,
      volumes,
      ahead: windowAhead,
      behind: windowBehind,
    );
    if (plan.windowCids.isNotEmpty) {
      _onWindowPlanned?.call(aid, plan.windowCids);
    }
    if (plan.candidates.isEmpty) return;

    _target = (plan.candidates.first.aid, plan.candidates.first.cid);
    final generation = _generation;
    bool current() => _generation == generation && isCurrent();
    _timer = Timer(delay, () async {
      _timer = null;
      if (!current()) return;
      var fetched = false;
      for (final candidate in plan.candidates) {
        if (!current()) break;
        if (_isCached?.call(candidate.aid, candidate.cid) == true) continue;
        if (fetched && stepDelay > Duration.zero) {
          final waiter = _stepWaiter = Completer<void>();
          _stepTimer = Timer(stepDelay, () {
            _stepTimer = null;
            if (identical(_stepWaiter, waiter)) _stepWaiter = null;
            if (!waiter.isCompleted) waiter.complete();
          });
          await waiter.future;
          if (!current()) break;
        }
        _target = (candidate.aid, candidate.cid);
        try {
          await _load(
            aid: candidate.aid,
            cid: candidate.cid,
            isCurrent: current,
          );
          fetched = true;
        } catch (_) {
          // Stop the chain on failure/rate-limit/verification instead of spamming.
          break;
        }
      }
      if (current()) _target = null;
    });
  }

  static Chapter? nextChapter(String aid, String cid, List<Volume> volumes) {
    var found = false;
    for (final volume in volumes) {
      for (final chapter in volume.chapters) {
        if (found && chapter.aid == aid && chapter.cid != cid) return chapter;
        if (chapter.aid == aid && chapter.cid == cid) found = true;
      }
    }
    return null;
  }

  static ({List<String> windowCids, List<Chapter> candidates}) planWindow(
    String aid,
    String cid,
    List<Volume> volumes, {
    int ahead = 3,
    int behind = 2,
  }) {
    final flat = <Chapter>[];
    for (final volume in volumes) {
      for (final chapter in volume.chapters) {
        if (chapter.aid == aid) flat.add(chapter);
      }
    }
    final index = flat.indexWhere((c) => c.cid == cid);
    if (index < 0) return (windowCids: const [], candidates: const []);

    final start = (index - behind).clamp(0, flat.length - 1);
    final end = (index + ahead).clamp(0, flat.length - 1);
    final windowCids = <String>[
      for (var i = start; i <= end; i++) flat[i].cid,
    ];
    final candidates = <Chapter>[];
    final seen = <String>{cid};
    for (var offset = 1; offset <= ahead; offset++) {
      final pos = index + offset;
      if (pos < flat.length && seen.add(flat[pos].cid)) {
        candidates.add(flat[pos]);
      }
    }
    for (var offset = 1; offset <= behind; offset++) {
      final pos = index - offset;
      if (pos >= 0 && seen.add(flat[pos].cid)) {
        candidates.add(flat[pos]);
      }
    }
    return (windowCids: windowCids, candidates: candidates);
  }
}
