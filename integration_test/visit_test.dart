import 'package:field_visit_logger/main.dart';
import 'package:field_visit_logger/visits.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('offline save, reopen SQLite, reconnect and deduplicate', (
    tester,
  ) async {
    final name = 'demo-${DateTime.now().microsecondsSinceEpoch}.db';
    var db = await VisitDatabase.open(name);
    Future<void> waitFor(String label) async {
      for (int i = 0; i < 80 && find.text(label).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text(label), findsOneWidget);
    }

    Future<void> tap(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(VisitApp(db));
    await waitFor('No visits logged today');
    await tap('Demo • Online');
    await tap('Log visit');
    await tester.enterText(find.byType(TextFormField).first, 'Market');
    await tap('Outcome');
    await tap('Order placed');
    await tester.ensureVisible(find.text('Save visit'));
    await tap('Save visit');
    await waitFor('Failed • Will retry');
    expect((await db.outstanding()).single.shop, 'Market');
    await tap('Demo • Offline');
    await waitFor('Synced');
    await tester.pumpWidget(const SizedBox());
    await db.insert(Visit('Retry', 'No order', 'Closed early'));
    await db.db.close();
    db = await VisitDatabase.open(name);
    await tester.pumpWidget(VisitApp(db));
    await waitFor('Failed • Will retry');
    await waitFor('2 total   •   2 synced');
    expect(await db.outstanding(), isEmpty);
    await db.accept((await db.today()).first.id);
    expect(await db.db.query('receipts'), hasLength(2));
    await tester.pumpWidget(const SizedBox());
    await db.db.close();
  });
}
