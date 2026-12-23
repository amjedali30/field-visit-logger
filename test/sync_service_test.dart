import 'dart:async';
import 'package:field_visit_logger/sync.dart';
import 'package:field_visit_logger/visits.dart';
import 'package:flutter_test/flutter_test.dart';

class MemoryStore implements VisitStore {
  final rows = <String, Visit>{};
  @override
  Future<void> insert(Visit v) async {
    rows[v.id] = v;
  }

  @override
  Future<List<Visit>> today() async => rows.values.toList();
  @override
  Future<List<Visit>> outstanding() async =>
      rows.values.where((v) => v.status != Status.synced).toList();
  @override
  Future<void> finish(Visit v, {int? retryAt}) async {
    rows[v.id] = Visit(
      v.shop,
      v.outcome,
      v.note,
      key: v.id,
      created: v.time,
      status: retryAt == null ? Status.synced : Status.failed,
      failures: v.failures + (retryAt == null ? 0 : 1),
      due: retryAt ?? 0,
    );
  }
}

void main() {
  late MemoryStore store;
  late Visit visit;
  late int time;
  late List<String> calls;
  late bool ok;
  SyncService service([Future<bool> Function(Visit)? send]) {
    final sync = SyncService(
      store,
      send ??
          (v) async {
            calls.add(v.id);
            return ok;
          },
      () {},
      now: () => DateTime.fromMillisecondsSinceEpoch(time),
    );
    addTearDown(sync.dispose);
    return sync;
  }

  setUp(() async {
    store = MemoryStore();
    visit = Visit('Shop', 'No order', '');
    await store.insert(visit);
    time = 100000;
    calls = [];
    ok = true;
  });
  test('success persists and repeated sync skips completed visits', () async {
    final sync = service();
    await sync.run();
    await sync.run(force: true);
    expect(store.rows[visit.id]!.status, Status.synced);
    expect(calls, [visit.id]);
  });
  test('failure waits for deadline and retries with original ID', () async {
    ok = false;
    final sync = service();
    await sync.run();
    final failed = store.rows[visit.id]!;
    expect(failed.status, Status.failed);
    expect(failed.failures, 1);
    expect(failed.due, time + 5000);
    ok = true;
    time += 4999;
    await sync.run();
    expect(calls, hasLength(1));
    time++;
    await sync.run();
    expect(calls, [visit.id, visit.id]);
    expect(await store.outstanding(), isEmpty);
  });
  test('retry delays double and cap at one minute', () async {
    ok = false;
    final sync = service();
    for (final seconds in [5, 10, 20, 40, 60, 60]) {
      await sync.run();
      expect(store.rows[visit.id]!.due, time + seconds * 1000);
      time += seconds * 1000;
    }
  });
  test('restart recovers pending rows and respects failed deadlines', () async {
    ok = false;
    final first = service();
    await first.run();
    first.dispose();
    final pending = Visit('New', 'Order placed', '');
    await store.insert(pending);
    ok = true;
    final restarted = service();
    await restarted.run();
    expect(calls, [visit.id, pending.id]);
    await restarted.run(force: true);
    expect(calls, [visit.id, pending.id, visit.id]);
  });
  test(
    'concurrent triggers include mid-flight inserts without duplicate sends',
    () async {
      final entered = Completer<void>(), release = Completer<void>();
      final sync = service((v) async {
        calls.add(v.id);
        if (!entered.isCompleted) entered.complete();
        await release.future;
        return true;
      });
      final running = sync.run();
      await entered.future;
      final second = Visit('Second', 'Shop closed', '');
      await store.insert(second);
      final overlap = sync.run();
      final forced = sync.run(force: true);
      release.complete();
      await Future.wait([running, overlap, forced]);
      expect(calls, [visit.id, second.id]);
      expect(await store.outstanding(), isEmpty);
    },
  );
  test('offline stub rejects every send without a receipt', () async {
    final api = FakeApi((id) async {
      calls.add(id);
    })..setOnline(false);
    expect(await api.send(visit), isFalse);
    expect(await api.send(visit), isFalse);
    expect(calls, isEmpty);
  });
}
