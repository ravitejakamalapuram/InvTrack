// A copy of the account is saved before a delete the app cannot undo, and a
// copy that cannot be saved never blocks the delete.
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/analytics/analytics_service.dart';
import 'package:inv_tracker/core/di/database_module.dart';
import 'package:inv_tracker/core/notifications/notification_service.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_notifier.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';
import 'package:inv_tracker/features/settings/data/providers/safety_snapshot_provider.dart';
import 'package:inv_tracker/features/settings/data/services/safety_snapshot_service.dart';
import 'package:inv_tracker/features/settings/data/services/safety_snapshot_store.dart';
import 'package:inv_tracker/features/settings/data/services/data_export_service.dart';
import 'dart:typed_data';

import '../../../../mocks/fake_documents.dart';
import '../../../../mocks/mock_analytics_service.dart';
import '../../../../mocks/mock_notification_service.dart';
import '../../data/repositories/mock_investment_repository.dart';
import '../../valuation/in_memory_valuation_repository.dart';

InvestmentEntity _fd(String id) => InvestmentEntity(
  id: id,
  name: 'FD $id',
  type: InvestmentType.fixedDeposit,
  status: InvestmentStatus.open,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
  currency: 'INR',
);

void main() {
  late FakeInvestmentRepository repo;
  late Directory base;
  late SafetySnapshotStore store;
  late ProviderContainer container;
  var failExport = false;

  setUp(() async {
    failExport = false;
    repo = FakeInvestmentRepository();
    base = Directory.systemTemp.createTempSync('notifier_snap');
    store = SafetySnapshotStore(() async => base);
    final service = SafetySnapshotService(
      store: store,
      ownerId: 'u1',
      export: () async {
        // The data as it is when the snapshot is taken: nothing deleted yet.
        if (failExport) throw StateError('offline');
        final count = (await repo.getAllInvestments()).length;
        return ZipExport(
          bytes: Uint8List.fromList([0x50, 0x4B, count]),
          investments: count,
          cashFlows: 0,
          goals: 0,
          documents: 0,
          hasFireSettings: false,
          investmentsWithDetailsNotInExport: 0,
          investmentsNotInExport: 0,
        );
      },
    );
    container = ProviderContainer(
      overrides: [
        investmentRepositoryProvider.overrideWithValue(repo),
        valuationRepositoryProvider.overrideWithValue(
          InMemoryValuationRepository(),
        ),
        documentRepositoryProvider.overrideWithValue(FakeDocumentRepository()),
        documentStorageServiceProvider.overrideWithValue(
          FakeDocumentStorageService(),
        ),
        analyticsServiceProvider.overrideWithValue(FakeAnalyticsService()),
        notificationServiceProvider.overrideWithValue(
          FakeNotificationService(),
        ),
        isAuthenticatedProvider.overrideWithValue(true),
        currencyCodeProvider.overrideWithValue('INR'),
        safetySnapshotServiceProvider.overrideWithValue(service),
      ],
    );
    for (final id in ['a', 'b', 'c']) {
      await repo.createInvestment(_fd(id));
    }
  });

  tearDown(() {
    container.dispose();
    base.deleteSync(recursive: true);
  });

  InvestmentNotifier notifier() =>
      container.read(investmentNotifierProvider.notifier);

  test('bulkDelete saves a copy of all three before deleting', () async {
    await notifier().bulkDelete(['a', 'b']);

    final saved = await store.list(ownerId: 'u1');
    expect(saved.single.reason, SafetySnapshotReason.deleteInvestments);
    expect(File(saved.single.path).readAsBytesSync().last, 3);
  });

  test('deleteInvestment saves a copy first', () async {
    await notifier().deleteInvestment('a');

    final saved = await store.list(ownerId: 'u1');
    expect(saved.single.reason, SafetySnapshotReason.deleteInvestment);
    expect(File(saved.single.path).readAsBytesSync().last, 3);
  });

  test('a snapshot that cannot be taken never blocks the delete', () async {
    failExport = true;

    final deleted = await notifier().bulkDelete(['a']);

    expect(deleted, 1);
    expect(await store.list(ownerId: 'u1'), isEmpty);
  });
}
