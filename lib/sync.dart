import 'dart:async';
import 'dart:math';
import 'visits.dart';

class FakeApi {
  FakeApi(this.accept);
  final Future<void> Function(String) accept;
  bool online = true;
  int _disconnects = 0;
  void setOnline(bool value) {
    if (!value) _disconnects++;
    online = value;
  }

  Future<bool> send(Visit visit) async {
    if (!online) return false;
    final start = _disconnects;
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!online || start != _disconnects) return false;
    if (visit.shop.toLowerCase() == 'retry' && visit.failures == 0) {
      return false;
    }
    await accept(visit.id);
    return online && start == _disconnects;
  }
}

class SyncService {
  SyncService(this.store, this.send, this.changed, {this.now = DateTime.now});
  final VisitStore store;
  final Future<bool> Function(Visit) send;
  final void Function() changed;
  final DateTime Function() now;
  String? active;
  Timer? _timer;
  Future<void>? _running;
  bool _again = false, _force = false, _disposed = false;
  int get _ms => now().millisecondsSinceEpoch;

  Future<void> run({bool force = false}) {
    if (_disposed) return Future.value();
    _again = true;
    _force |= force;
    return _running ??= _drain();
  }

  // Each overlapping trigger requests another database snapshot.
  Future<void> _drain() async {
    try {
      while (_again && !_disposed) {
        _again = false;
        final force = _force;
        _force = false;
        _timer?.cancel();
        int? next;
        for (final visit in await store.outstanding()) {
          if (_disposed) return;
          var due = visit.due;
          if (force || due <= _ms) {
            active = visit.id;
            changed();
            final ok = await send(visit);
            final seconds = min(60, 5 << min(4, visit.failures));
            due = _ms + seconds * 1000;
            await store.finish(visit, retryAt: ok ? null : due);
            active = null;
            if (!_disposed) changed();
            if (ok) continue;
          }
          next = next == null ? due : min(next, due);
        }
        if (next != null && !_disposed) {
          _timer = Timer(Duration(milliseconds: max(0, next - _ms)), run);
        }
      }
    } catch (_) {
      // A storage error leaves the original row eligible for recovery.
      active = null;
      if (!_disposed) {
        changed();
        _timer = Timer(const Duration(seconds: 5), run);
      }
    } finally {
      _running = null;
    }
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
  }
}
