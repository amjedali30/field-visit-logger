import 'dart:async';
import 'package:field_visit_logger/log_visit.dart';
import 'package:field_visit_logger/sync.dart';
import 'package:field_visit_logger/visit_provider.dart';
import 'package:field_visit_logger/visits.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'sync_service_test.dart' show MemoryStore;

class BlockedStore extends MemoryStore {
  final gate = Completer<void>();
  @override
  Future<void> insert(Visit v) async {
    await gate.future;
    await super.insert(v);
  }
}

void main() {
  testWidgets("offscreen shop name still participates in validation", (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 220));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: LogVisit()));
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -600),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text("Save visit"));
    await tester.pump();
    expect(find.text("Enter a shop name"), findsOneWidget);
  });
  testWidgets('form validates and stays open through an unsuccessful write', (
    tester,
  ) async {
    final store = BlockedStore();
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => VisitProvider(store, FakeApi((_) async {})),
        child: const MaterialApp(home: LogVisit()),
      ),
    );
    await tester.tap(find.text('Save visit'));
    await tester.pump();
    expect(find.text('Enter a shop name'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Market');
    await tester.tap(find.text('Outcome'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No order').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save visit'));
    await tester.pump();
    expect(find.text('Saving…'), findsOneWidget);
    expect(store.rows, isEmpty);
    store.gate.completeError(Exception('Disk full'));
    await tester.pumpAndSettle();
    expect(find.text('Market'), findsOneWidget);
    expect(find.text('Could not save locally. Please retry.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
