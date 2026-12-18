// Dates that Excel, Sheets or Numbers rewrote must still import.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/performance/performance_service.dart';
import 'package:inv_tracker/features/investment/data/services/document_storage_service.dart';
import 'package:inv_tracker/features/investment/domain/repositories/document_repository.dart';
import 'package:inv_tracker/features/settings/data/services/data_import_service.dart';
import 'package:mocktail/mocktail.dart';

import '../../../goals/data/repositories/mock_goal_repository.dart';
import '../../../investment/data/repositories/mock_investment_repository.dart';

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
  late DataImportService importService;

  setUp(() {
    repo = FakeInvestmentRepository();
    final documents = _DocumentRepository();
    when(
      () => documents.getDocumentsByInvestment(any()),
    ).thenAnswer((_) async => []);
    importService = DataImportService(
      investmentRepository: repo,
      goalRepository: FakeGoalRepository(),
      documentRepository: documents,
      documentStorageService: _DocumentStorageService(),
      performanceService: _PerformanceService(),
    );
  });

  Future<void> importZip(String cashflows, String valuations) async {
    final zip = Archive();
    void add(String name, String content) {
      final data = utf8.encode(content);
      zip.addFile(ArchiveFile(name, data.length, data));
    }

    add('metadata.json', jsonEncode({'version': '1.0', 'documents': []}));
    add('cashflows.csv', cashflows);
    add('valuations.csv', valuations);
    await importService.importFromZip(
      Uint8List.fromList(ZipEncoder().encode(zip)!),
      ImportStrategy.replace,
      baseCurrency: 'INR',
    );
  }

  const cashflowHeader =
      'Date,Investment Name,Type,Amount,Currency,Notes,Investment Type,'
      'Investment Status\n';

  final formats = <String, String>{
    'ISO': '2026-10-01',
    'day first, slashes': '01/10/2026',
    'day first, dashes': '01-10-2026',
    'month name': '01-Oct-2026',
    'long month name': '1 October 2026',
    'with time': '01/10/2026 00:00',
    'Excel serial': '46296',
  };
  formats.forEach((label, text) {
    test('cash flow and current value dates import from $label', () async {
      await importZip(
        '$cashflowHeader$text,SGB 2031,INVEST,100000,INR,,gold,open\n',
        'Investment Name,Archived,Date,Value,Currency\nSGB 2031,false,$text,1500,INR\n',
      );
      final sgb = (await repo.getAllInvestments()).single;
      expect(repo.cashFlows.single.date, DateTime(2026, 10, 1), reason: label);
      expect(sgb.currentValueDate, DateTime(2026, 10, 1), reason: label);
      expect(sgb.currentValue, 1500);
    });
  });

  test(
    'an unnamed value row with an ambiguous date does not damage the file',
    () async {
      final zip = Archive();
      void add(String name, String content) {
        final data = utf8.encode(content);
        zip.addFile(ArchiveFile(name, data.length, data));
      }

      add('metadata.json', jsonEncode({'version': '1.0', 'documents': []}));
      add(
        'cashflows.csv',
        '${cashflowHeader}2026-10-01,SGB 2031,INVEST,100000,INR,,gold,open\n',
      );
      add(
        'valuations.csv',
        'Investment Name,Archived,Date,Value,Currency\n,false,01/02/2026,1500,INR\n',
      );
      final result = await importService.importFromZip(
        Uint8List.fromList(ZipEncoder().encode(zip)!),
        ImportStrategy.replace,
        baseCurrency: 'INR',
      );

      expect(result.errors, isEmpty);
      expect(result.investmentsImported, 1);
    },
  );
}
