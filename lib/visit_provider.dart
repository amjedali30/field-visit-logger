import 'dart:async';
import 'package:flutter/widgets.dart';
import 'visits.dart';
import 'sync.dart';

class VisitProvider extends ChangeNotifier with WidgetsBindingObserver {
  VisitProvider(this.store, this.api) {
    sync = SyncService(store, api.send, refresh);
    WidgetsBinding.instance.addObserver(this);
    _startDay();
  }
  final VisitStore store;
  final FakeApi api;
  late final SyncService sync;
  List<Visit>? visits;
  bool readError = false;
  int _revision = 0;
  Timer? _midnight;

  void _startDay() {
    refresh();
    sync.run();
    _midnight?.cancel();
    final now = DateTime.now();
    _midnight = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      _startDay,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _startDay();
  }

  Future<void> refresh() async {
    final rev = ++_revision;
    try {
      final rows = await store.today();
      if (rev != _revision) return;
      visits = rows;
      readError = false;
    } catch (_) {
      if (rev != _revision) return;
      readError = true;
    }
    notifyListeners();
  }

  Future<void> save(Visit visit) async {
    await store.insert(visit);
    await refresh();
    unawaited(sync.run());
  }

  void online(bool value) {
    api.setOnline(value);
    notifyListeners();
    if (value) sync.run(force: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _revision++;
    _midnight?.cancel();
    sync.dispose();
    super.dispose();
  }
}
