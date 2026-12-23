import 'dart:math';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

enum Status { pending, failed, synced }

class Visit {
  Visit(
    this.shop,
    this.outcome,
    this.note, {
    String? key,
    DateTime? created,
    this.status = Status.pending,
    this.failures = 0,
    this.due = 0,
  }) : id = key ?? _newId(),
       time = created ?? DateTime.now();
  final String id, shop, outcome, note;
  final DateTime time;
  final Status status;
  final int failures, due;

  static String _newId() {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  factory Visit.read(Map<String, Object?> row) => Visit(
    row['shop'] as String,
    row['outcome'] as String,
    row['note'] as String,
    key: row['id'] as String,
    created: DateTime.fromMillisecondsSinceEpoch(row['created'] as int),
    status: Status.values.byName(row['status'] as String),
    failures: row['failures'] as int,
    due: row['due'] as int,
  );
}

abstract interface class VisitStore {
  Future<List<Visit>> outstanding();
  Future<void> finish(Visit visit, {int? retryAt});
  Future<List<Visit>> today();
  Future<void> insert(Visit visit);
}

class VisitDatabase implements VisitStore {
  VisitDatabase(this.db);
  final Database db;
  static Future<VisitDatabase> open([String name = 'visits.db']) async {
    return VisitDatabase(
      await openDatabase(
        p.join(await getDatabasesPath(), name),
        version: 1,
        onCreate: (db, _) async {
          await db.execute(
            """CREATE TABLE visits(
          id TEXT PRIMARY KEY, shop TEXT NOT NULL, outcome TEXT NOT NULL,
          note TEXT NOT NULL,created INTEGER NOT NULL,status TEXT NOT NULL DEFAULT 'pending',
          failures INTEGER NOT NULL DEFAULT 0,due INTEGER NOT NULL DEFAULT 0)""",
          );
          await db.execute('CREATE TABLE receipts(id TEXT PRIMARY KEY)');
        },
      ),
    );
  }

  Future<void> accept(String id) async {
    await db.insert('receipts', {
      'id': id,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  @override
  Future<void> insert(Visit visit) async {
    await db.insert('visits', {
      'id': visit.id,
      'shop': visit.shop,
      'note': visit.note,
      'outcome': visit.outcome,
      'created': visit.time.millisecondsSinceEpoch,
    });
  }

  @override
  Future<List<Visit>> today() async {
    final now = DateTime.now();
    int midnight(int offset) =>
        DateTime(now.year, now.month, now.day + offset).millisecondsSinceEpoch;
    final rows = await db.query(
      'visits',
      where: 'created >= ? AND created < ?',
      whereArgs: [midnight(0), midnight(1)],
      orderBy: 'created DESC',
    );
    return rows.map(Visit.read).toList();
  }

  @override
  Future<List<Visit>> outstanding() async {
    final rows = await db.query(
      'visits',
      where: "status != 'synced'",
      orderBy: 'created',
    );
    return rows.map(Visit.read).toList();
  }

  @override
  Future<void> finish(Visit visit, {int? retryAt}) async {
    await db.update(
      'visits',
      {
        'status': retryAt == null ? 'synced' : 'failed',
        'failures': visit.failures + (retryAt == null ? 0 : 1),
        'due': retryAt ?? 0,
      },
      where: 'id = ?',
      whereArgs: [visit.id],
    );
  }
}
