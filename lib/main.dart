import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'sync.dart';
import 'visit_provider.dart';
import 'visits.dart';
import 'log_visit.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    runApp(VisitApp(await VisitDatabase.open()));
  } catch (_) {
    runApp(
      const MaterialApp(
        home: Scaffold(
          body: SafeArea(
            child: Center(
              child: Text(
                'Cannot open local storage. Check device space and restart.',
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class VisitApp extends StatelessWidget {
  const VisitApp(this.database, {super.key});
  final VisitDatabase database;
  @override
  Widget build(BuildContext context) => ChangeNotifierProvider(
    create: (_) => VisitProvider(database, FakeApi(database.accept)),
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Field Visit Logger',
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: const Color(0xff006859),
        inputDecorationTheme: const InputDecorationTheme(
          border: OutlineInputBorder(),
        ),
      ),
      home: const VisitsScreen(),
    ),
  );
}

class VisitsScreen extends StatelessWidget {
  const VisitsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final model = context.watch<VisitProvider>();
    final rows = model.visits;
    final online = model.api.online;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text("Today's visits"),
        actions: [
          IconButton(
            tooltip: 'Retry all unsynced visits',
            icon: const Icon(Icons.sync),
            onPressed: () async {
              await model.refresh();
              await model.sync.run(force: true);
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const LogVisit()),
        ),
        icon: const Icon(Icons.add),
        label: const Text('Log visit'),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            await model.refresh();
            await model.sync.run();
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            children: [
              Text(
                MaterialLocalizations.of(
                  context,
                ).formatFullDate(DateTime.now()),
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                tileColor: theme.colorScheme.surfaceContainer,
                secondary: Icon(
                  online ? Icons.cloud_outlined : Icons.cloud_off_outlined,
                ),
                title: Text(online ? 'Demo • Online' : 'Demo • Offline'),
                value: online,
                onChanged: model.online,
              ),
              const SizedBox(height: 20),
              if (model.readError)
                const Text('Could not load visits. Pull down to retry.')
              else if (rows == null)
                const Center(child: CircularProgressIndicator())
              else if (rows.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 72),
                  child: Column(
                    children: [
                      Icon(Icons.storefront_outlined, size: 48),
                      SizedBox(height: 16),
                      Text('No visits logged today'),
                      SizedBox(height: 6),
                      Text(
                        'Tap Log visit to get started.',
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                )
              else ...[
                Text(
                  '${rows.length} total   •   ${rows.where((v) => v.status == Status.synced).length} synced',
                  style: theme.textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                for (final visit in rows) VisitCard(visit),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class VisitCard extends StatelessWidget {
  const VisitCard(this.visit, {super.key});
  final Visit visit;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final syncing = context.watch<VisitProvider>().sync.active == visit.id;
    final (label, icon, color) = syncing
        ? ('Syncing', Icons.sync, theme.colorScheme.primary)
        : switch (visit.status) {
            Status.pending => (
              'Pending',
              Icons.schedule,
              const Color(0xff805000),
            ),
            Status.failed => (
              'Failed • Will retry',
              Icons.cloud_off_outlined,
              theme.colorScheme.error,
            ),
            Status.synced => (
              'Synced',
              Icons.cloud_done_outlined,
              const Color(0xff006859),
            ),
          };
    return Card.outlined(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(visit.shop, style: theme.textTheme.titleMedium),
                ),
                const SizedBox(width: 8),
                Text(TimeOfDay.fromDateTime(visit.time).format(context)),
              ],
            ),
            Text(visit.outcome, style: theme.textTheme.bodyLarge),
            if (visit.note.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(visit.note),
              ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(icon, size: 19, color: color),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    style: theme.textTheme.labelLarge?.copyWith(color: color),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
