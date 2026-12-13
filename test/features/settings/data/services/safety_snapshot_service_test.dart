import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/features/settings/data/services/data_export_service.dart';
import 'package:inv_tracker/features/settings/data/services/safety_snapshot_service.dart';
import 'package:inv_tracker/features/settings/data/services/safety_snapshot_store.dart';

ZipExport _export({int investments = 2, int goals = 0}) => ZipExport(
  bytes: Uint8List.fromList([0x50, 0x4B, 1]),
  investments: investments,
  cashFlows: 4,
  goals: goals,
  documents: 0,
  hasFireSettings: false,
  investmentsWithDetailsNotInExport: 0,
  investmentsNotInExport: 0,
);

void main() {
  late Directory base;
  late SafetySnapshotStore store;

  setUp(() {
    base = Directory.systemTemp.createTempSync('safety_svc');
    store = SafetySnapshotStore(() async => base);
  });
  tearDown(() => base.deleteSync(recursive: true));

  SafetySnapshotService service(Future<ZipExport> Function() export) =>
      SafetySnapshotService(store: store, ownerId: 'uidA', export: export);

  test('saves the export before a risky change', () async {
    final taken = await service(
      () async => _export(),
    ).capture(SafetySnapshotReason.deleteInvestment);

    expect(taken, isTrue);
    final saved = await store.list(ownerId: 'uidA');
    expect(saved.single.reason, SafetySnapshotReason.deleteInvestment);
  });

  test('takes no snapshot of an empty account', () async {
    final taken = await service(
      () async => _export(investments: 0, goals: 0),
    ).capture(SafetySnapshotReason.replaceImport);

    expect(taken, isFalse);
    expect(await store.list(ownerId: 'uidA'), isEmpty);
  });

  test('goals alone are worth a snapshot', () async {
    final taken = await service(
      () async => _export(investments: 0, goals: 1),
    ).capture(SafetySnapshotReason.replaceImport);

    expect(taken, isTrue);
  });

  test(
    'a failed export does not stop the action; capture returns false',
    () async {
      final taken = await service(
        () async => throw StateError('offline'),
      ).capture(SafetySnapshotReason.deleteInvestments);

      expect(taken, isFalse);
      expect(await store.list(ownerId: 'uidA'), isEmpty);
    },
  );

  test('a failed disk write does not stop the action either', () async {
    File('${base.path}/safety_snapshots').writeAsStringSync('blocker');

    final taken = await service(
      () async => _export(),
    ).capture(SafetySnapshotReason.replaceImport);

    expect(taken, isFalse);
  });
}
