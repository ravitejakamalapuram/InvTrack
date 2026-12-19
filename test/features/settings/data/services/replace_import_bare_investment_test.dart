// An investment saved without an amount has no cash flows and no valuations.
// A Replace import (and so a restore of a previous version) must bring it back
// from investments.json instead of dropping it and still reporting success.
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/features/investment/domain/entities/handover_details.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/repositories/valuation_repository.dart';
import 'package:inv_tracker/core/performance/performance_service.dart';
import 'package:inv_tracker/features/investment/data/services/document_storage_service.dart';
import 'package:inv_tracker/features/investment/domain/repositories/document_repository.dart';
import 'package:inv_tracker/features/settings/data/services/data_export_service.dart';
import 'package:inv_tracker/features/settings/data/services/data_import_service.dart';
import 'package:mocktail/mocktail.dart';

import '../../../goals/data/repositories/mock_goal_repository.dart';
import '../../../investment/data/repositories/mock_investment_repository.dart';
import '../../../investment/valuation/in_memory_valuation_repository.dart';
import '../../../investment/valuation/valuation_fixtures.dart';

class _PerformanceService extends Mock implements PerformanceService {
  @override
  Future<T> trackOperation<T>(
    String traceName,
    Future<T> Function() operation, {
    Map<String, int>? metrics,
    Map<String, String>? attributes,
  }) => operation();
}

class _DocumentRepository extends Mock implements DocumentRepository {}

class _DocumentStorageService extends Mock implements DocumentStorageService {}

void main() {
  late FakeInvestmentRepository repo;
  late InMemoryValuationRepository valuations;
  late DataExportService exportService;
  late DataImportService importService;

  setUp(() {
    repo = FakeInvestmentRepository();
    valuations = InMemoryValuationRepository();
    final goals = FakeGoalRepository();
    final documents = _DocumentRepository();
    final storage = _DocumentStorageService();
    when(
      () => documents.getDocumentsByInvestment(any()),
    ).thenAnswer((_) async => []);
    exportService = DataExportService(
      investmentRepository: repo,
      goalRepository: goals,
      documentRepository: documents,
      documentStorageService: storage,
      valuationRepository: valuations,
      performanceService: _PerformanceService(),
    );
    importService = DataImportService(
      investmentRepository: repo,
      goalRepository: goals,
      documentRepository: documents,
      documentStorageService: storage,
      valuationRepository: valuations,
      performanceService: _PerformanceService(),
    );
  });

  tearDown(() => valuations.dispose());

  test('Replace import restores an investment with no amount', () async {
    repo.seed(
      investments: [testInvestment('bare').copyWith(name: 'Plot in Pune')],
    );
    final bytes = (await exportService.exportAsZipBytes()).bytes;
    repo.reset();
    valuations.docs.clear();

    final result = await importService.importFromZip(
      bytes,
      ImportStrategy.replace,
      baseCurrency: 'INR',
    );

    expect(result.errors, isEmpty);
    expect(result.investmentsImported, 1);
    final restored = (await repo.getAllInvestments()).single;
    expect(restored.name, 'Plot in Pune');
    expect(repo.cashFlows, isEmpty);
  });

  // #1298: an investment with values but no cash flows was rebuilt from its
  // valuation rows alone, so its platform, rate, notes and handover details
  // were lost on restore.
  test('restore keeps the details of an investment that has values and no '
      'cash flows', () async {
    final saved = testInvestment('val', type: InvestmentType.fixedDeposit)
        .copyWith(
          name: 'Bank FD',
          platform: 'HDFC',
          expectedRate: 7.1,
          notes: 'Renew in March',
          autoRenewal: true,
          handover: const HandoverDetails(nominee: 'Asha'),
        );
    repo.seed(investments: [saved]);
    final snapshot = testSnapshot(
      'aaaaaaaaaaaaaaaaaaaaaaaa',
      investmentId: 'val',
      amount: 50000,
      date: DateTime(2026, 3, 1),
    );
    await valuations.save(snapshot, mirror: CompatMirror.of('val', snapshot));
    final bytes = (await exportService.exportAsZipBytes()).bytes;
    repo.reset();
    valuations.docs.clear();

    final result = await importService.importFromZip(
      bytes,
      ImportStrategy.replace,
      baseCurrency: 'INR',
    );

    expect(result.errors, isEmpty);
    final back = (await repo.getAllInvestments()).single;
    expect(back.platform, 'HDFC');
    expect(back.expectedRate, 7.1);
    expect(back.notes, 'Renew in March');
    expect(back.autoRenewal, isTrue);
    expect(back.handover?.nominee, 'Asha');
    expect(back.currentValue, 50000);
  });

  // #1299: the export leaves out the Recently Deleted bin, so a Replace import
  // must not delete it: export, then Replace, would lose items the user was
  // promised they could restore for 30 days.
  test('Replace import leaves the Recently Deleted bin alone', () async {
    repo.seed(
      investments: [
        testInvestment('keep').copyWith(name: 'Kept'),
        testInvestment('gone').copyWith(name: 'Binned'),
      ],
    );
    expect(await repo.moveToBin('gone'), isTrue);
    final bytes = (await exportService.exportAsZipBytes()).bytes;

    final result = await importService.importFromZip(
      bytes,
      ImportStrategy.replace,
      baseCurrency: 'INR',
    );

    expect(result.errors, isEmpty);
    final binned = await repo.watchDeletedInvestments().first;
    expect(binned.map((i) => i.name), ['Binned']);
  });
}
