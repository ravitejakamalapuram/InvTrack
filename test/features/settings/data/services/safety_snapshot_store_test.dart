import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/features/settings/data/services/safety_snapshot_store.dart';
import 'package:path/path.dart' as path;

/// Safety snapshots are the only way back from a Replace import or a delete,
/// and each one holds a person's whole portfolio. They live in app-private
/// storage, belong to one account, and only the newest few are kept.
void main() {
  late Directory base;
  SafetySnapshotStore newStore({int keep = 5}) =>
      SafetySnapshotStore(() async => base, keep: keep);

  setUp(() => base = Directory.systemTemp.createTempSync('safety_snap'));
  tearDown(() => base.deleteSync(recursive: true));

  Uint8List bytes(int n) => Uint8List.fromList([0x50, 0x4B, n]);
  final t0 = DateTime.utc(2026, 12, 1, 10);

  test('save writes the exact bytes and list returns the snapshot', () async {
    final store = newStore();

    final saved = await store.save(
      bytes(1),
      ownerId: 'uidA',
      reason: SafetySnapshotReason.replaceImport,
      now: t0,
    );

    expect(File(saved.path).readAsBytesSync(), bytes(1));
    expect(
      path.dirname(saved.path),
      path.join(base.path, 'safety_snapshots', 'uidA'),
    );
    final listed = await store.list(ownerId: 'uidA');
    expect(listed, hasLength(1));
    expect(listed.single.reason, SafetySnapshotReason.replaceImport);
    expect(listed.single.createdAt, t0);
    expect(
      Directory(path.dirname(saved.path)).listSync(),
      hasLength(1),
      reason: 'no .part file may stay behind',
    );
  });

  test('list is newest first', () async {
    final store = newStore();
    for (var i = 0; i < 3; i++) {
      await store.save(
        bytes(i),
        ownerId: 'uidA',
        reason: SafetySnapshotReason.deleteInvestment,
        now: t0.add(Duration(hours: i)),
      );
    }

    final listed = await store.list(ownerId: 'uidA');

    expect(listed.map((s) => s.createdAt), [
      t0.add(const Duration(hours: 2)),
      t0.add(const Duration(hours: 1)),
      t0,
    ]);
  });

  test('keeps only the newest [keep] snapshots', () async {
    final store = newStore(keep: 3);
    for (var i = 0; i < 5; i++) {
      await store.save(
        bytes(i),
        ownerId: 'uidA',
        reason: SafetySnapshotReason.deleteInvestments,
        now: t0.add(Duration(hours: i)),
      );
    }

    final listed = await store.list(ownerId: 'uidA');

    expect(listed, hasLength(3));
    expect(listed.first.createdAt, t0.add(const Duration(hours: 4)));
    expect(listed.last.createdAt, t0.add(const Duration(hours: 2)));
  });

  test('another account sees none, and cannot delete or read them', () async {
    final store = newStore();
    final saved = await store.save(
      bytes(1),
      ownerId: 'uidA',
      reason: SafetySnapshotReason.replaceImport,
      now: t0,
    );

    expect(await store.list(ownerId: 'uidB'), isEmpty);
    await expectLater(
      store.read(saved.path, ownerId: 'uidB'),
      throwsArgumentError,
    );
    await store.delete(saved.path, ownerId: 'uidB');
    expect(File(saved.path).existsSync(), isTrue);
  });

  test('refuses paths outside the owner folder', () async {
    final store = newStore();
    final outside = File(path.join(base.path, 'other.zip'))
      ..writeAsBytesSync(bytes(1));

    await expectLater(
      store.read(outside.path, ownerId: 'uidA'),
      throwsArgumentError,
    );
    await store.delete(outside.path, ownerId: 'uidA');
    expect(outside.existsSync(), isTrue);
  });

  test('refuses an owner id that could name another folder', () async {
    await expectLater(
      newStore().save(
        bytes(1),
        ownerId: '../x',
        reason: SafetySnapshotReason.replaceImport,
        now: t0,
      ),
      throwsArgumentError,
    );
  });

  test('deleteAll removes only that account\'s snapshots', () async {
    final store = newStore();
    for (final uid in ['uidA', 'uidB']) {
      await store.save(
        bytes(1),
        ownerId: uid,
        reason: SafetySnapshotReason.replaceImport,
        now: t0,
      );
    }

    await store.deleteAll(ownerId: 'uidA');

    expect(await store.list(ownerId: 'uidA'), isEmpty);
    expect(await store.list(ownerId: 'uidB'), hasLength(1));
  });

  test('error text names no path (Crashlytics, rule 7)', () async {
    final blocker = File(path.join(base.path, 'safety_snapshots'))
      ..writeAsStringSync('not a folder');
    expect(blocker.existsSync(), isTrue);

    Object? error;
    try {
      await newStore().save(
        bytes(1),
        ownerId: 'uidA',
        reason: SafetySnapshotReason.replaceImport,
        now: t0,
      );
    } catch (e) {
      error = e;
    }

    expect(error, isNotNull);
    expect(error.toString(), isNot(contains(base.path)));
    expect(error.toString(), isNot(contains('uidA')));
  });

  test('the newest pre-import copy survives later deletes', () async {
    final store = newStore(keep: 2);
    await store.save(
      bytes(0),
      ownerId: 'uidA',
      reason: SafetySnapshotReason.replaceImport,
      now: t0,
    );
    for (var i = 1; i <= 3; i++) {
      await store.save(
        bytes(i),
        ownerId: 'uidA',
        reason: SafetySnapshotReason.deleteInvestment,
        now: t0.add(Duration(hours: i)),
      );
    }

    final listed = await store.list(ownerId: 'uidA');

    expect(listed, hasLength(3));
    expect(listed.last.reason, SafetySnapshotReason.replaceImport);
  });
}
