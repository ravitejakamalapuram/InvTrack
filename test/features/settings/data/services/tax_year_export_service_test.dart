import 'package:csv/csv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/calculations/modules/currency_module.dart';
import 'package:inv_tracker/core/services/currency_conversion_service.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';
import 'package:inv_tracker/features/settings/data/services/tax_year_export_service.dart';

import '../../../investment/data/repositories/mock_investment_repository.dart';

InvestmentEntity _inv(
  String id,
  String name, {
  InvestmentType type = InvestmentType.fixedDeposit,
  InvestmentStatus status = InvestmentStatus.open,
  DateTime? closedAt,
  String currency = 'INR',
  String? platform,
}) => InvestmentEntity(
  id: id,
  name: name,
  type: type,
  status: status,
  closedAt: closedAt,
  platform: platform,
  currency: currency,
  createdAt: DateTime(2020),
  updatedAt: DateTime(2020),
);

CashFlowEntity _cf(
  String id,
  String investmentId,
  CashFlowType type,
  double amount,
  DateTime date, {
  String currency = 'INR',
  String? notes,
}) => CashFlowEntity(
  id: id,
  investmentId: investmentId,
  type: type,
  amount: amount,
  currency: currency,
  date: date,
  notes: notes,
  createdAt: date,
);

/// Converts USD at a fixed 80 and fails for any other currency.
Future<List<CashFlowEntity>> _usdAt80(List<CashFlowEntity> flows) async => [
  for (final f in flows)
    if (f.currency == 'INR')
      f
    else if (f.currency == 'USD')
      f.copyWith(amount: f.amount * 80, currency: 'INR')
    else
      throw CurrencyConversionException('no rate for ${f.currency}'),
];

List<List<dynamic>> _parse(String csv) =>
    Csv().decoder.convert(csv).map((r) => r.toList()).toList();

void main() {
  late FakeInvestmentRepository repo;

  setUp(() async {
    repo = FakeInvestmentRepository();
    await repo.createInvestment(
      _inv(
        'fd',
        'SBI FD',
        status: InvestmentStatus.closed,
        closedAt: DateTime(2025, 9, 15),
        platform: 'SBI',
      ),
    );
    await repo.addCashFlow(
      _cf('1', 'fd', CashFlowType.invest, 500000, DateTime(2024, 9, 15)),
    );
    await repo.addCashFlow(
      _cf('2', 'fd', CashFlowType.returnFlow, 540000, DateTime(2025, 9, 15)),
    );
    await repo.createInvestment(
      _inv('us', 'US bond', type: InvestmentType.bonds, currency: 'USD'),
    );
    await repo.addCashFlow(
      _cf(
        '3',
        'us',
        CashFlowType.income,
        12.5,
        DateTime(2025, 4, 1),
        currency: 'USD',
        notes: '=HYPERLINK("x")',
      ),
    );
    await repo.createInvestment(_inv('old', 'Old P2P'));
    await repo.addCashFlow(
      _cf('4', 'old', CashFlowType.income, 300, DateTime(2026, 1, 10)),
    );
    await repo.archiveInvestment('old');
  });

  TaxYearExportService service() =>
      TaxYearExportService(repo, _usdAt80, now: () => DateTime(2026, 12, 13));

  test('financialYearLabel', () {
    expect(financialYearLabel(DateTime(2025, 4, 1)), 'FY 2025-26');
    expect(financialYearLabel(DateTime(2099, 4, 1)), 'FY 2099-00');
  });

  test('availableYears includes archived flows, newest first', () async {
    expect(await service().availableYears(), [
      DateTime(2025, 4, 1),
      DateTime(2024, 4, 1),
    ]);
  });

  test('the summary reports the FD as interest, converts USD and includes '
      'archived investments', () async {
    final files = await service().buildCsv(
      fyStart: DateTime(2025, 4, 1),
      currency: 'INR',
    );
    final rows = _parse(files.summary);
    expect(rows.first, [
      'Investment',
      'Type',
      'Platform or payer',
      'Archived',
      'Invested (INR)',
      'Income received (INR)',
      'Returned (INR)',
      'Fees (INR)',
      'Closed on',
      'Held (months)',
      'Profit or loss on closing (INR)',
      'Profit or loss kind',
    ]);
    expect(rows[1], [
      'Old P2P',
      'Fixed Deposit',
      '',
      'Yes',
      '0.00',
      '300.00',
      '0.00',
      '0.00',
      '',
      '',
      '',
      '',
    ]);
    expect(rows[2], [
      'SBI FD',
      'Fixed Deposit',
      'SBI',
      'No',
      '0.00',
      '0.00',
      '540000.00',
      '0.00',
      '2025-09-15',
      '12',
      '40000.00',
      'Interest',
    ]);
    expect(rows[3][0], 'US bond');
    expect(rows[3][5], '1000.00');
    expect(rows[4].take(8), [
      'Total',
      '',
      '',
      '',
      '0.00',
      '1300.00',
      '540000.00',
      '0.00',
    ]);
    expect(
      rows.any(
        (r) =>
            r.length == 2 &&
            r[0] == 'Interest on closing (INR)' &&
            r[1] == '40000.00',
      ),
      isTrue,
    );
    expect(
      rows.any(
        (r) =>
            r.length == 2 &&
            r[0] == 'Capital gain on closing (INR)' &&
            r[1] == '0.00',
      ),
      isTrue,
    );
    expect(files.summary, contains('Form 26AS'));
    expect(files.summary, contains('not tax advice'));
  });

  test('transactions keep the native amount, add the converted one and '
      'neutralise formulas', () async {
    final files = await service().buildCsv(
      fyStart: DateTime(2025, 4, 1),
      currency: 'INR',
    );
    final rows = _parse(files.transactions);
    expect(rows, hasLength(4));
    expect(rows[1], [
      '2025-04-01',
      'US bond',
      '',
      'INCOME',
      '12.50',
      'USD',
      '1000.00',
      '',
      "'=HYPERLINK(\"x\")",
    ]);
    expect(rows[2].sublist(0, 7), [
      '2025-09-15',
      'SBI FD',
      'SBI',
      'RETURN',
      '540000.00',
      'INR',
      '540000.00',
    ]);
    expect(rows[3][0], '2026-01-10');
  });

  test(
    'a missing exchange rate fails the export instead of guessing',
    () async {
      await repo.createInvestment(_inv('eu', 'EU', currency: 'EUR'));
      await repo.addCashFlow(
        _cf(
          '5',
          'eu',
          CashFlowType.income,
          1,
          DateTime(2025, 5, 1),
          currency: 'EUR',
        ),
      );
      expect(
        service().buildCsv(fyStart: DateTime(2025, 4, 1), currency: 'INR'),
        throwsA(isA<CurrencyConversionException>()),
      );
    },
  );

  test(
    'a missing rate on another year\'s flow does not block this year',
    () async {
      await repo.createInvestment(_inv('eu', 'EU', currency: 'EUR'));
      await repo.addCashFlow(
        _cf(
          '6',
          'eu',
          CashFlowType.income,
          1,
          DateTime(2019, 5, 1),
          currency: 'EUR',
        ),
      );
      final files = await service().buildCsv(
        fyStart: DateTime(2025, 4, 1),
        currency: 'INR',
      );
      expect(files.summary, isNot(contains('EU,')));
    },
  );

  test('a later RETURN moves the closing result to the later year', () async {
    await repo.createInvestment(
      _inv(
        'loan',
        'Loan',
        type: InvestmentType.p2pLending,
        status: InvestmentStatus.closed,
      ),
    );
    await repo.addCashFlow(
      _cf('7', 'loan', CashFlowType.invest, 100, DateTime(2025, 1, 1)),
    );
    await repo.addCashFlow(
      _cf('8', 'loan', CashFlowType.returnFlow, 40, DateTime(2026, 3, 1)),
    );
    await repo.addCashFlow(
      _cf('9', 'loan', CashFlowType.returnFlow, 70, DateTime(2026, 4, 10)),
    );
    final fy2526 = await service().buildCsv(
      fyStart: DateTime(2025, 4, 1),
      currency: 'INR',
    );
    final loanRow = _parse(fy2526.summary).firstWhere((r) => r.first == 'Loan');
    expect(loanRow[6], '40.00');
    expect(loanRow[10], '', reason: 'it closes in FY 2026-27');
    final fy2627 = await service().buildCsv(
      fyStart: DateTime(2026, 4, 1),
      currency: 'INR',
    );
    final later = _parse(fy2627.summary).firstWhere((r) => r.first == 'Loan');
    expect(later[10], '10.00');
  });

  test('an earlier RETURN still decides the closing year', () async {
    await repo.createInvestment(
      _inv('x', 'Closed early', status: InvestmentStatus.closed),
    );
    await repo.addCashFlow(
      _cf('20', 'x', CashFlowType.invest, 100, DateTime(2025, 1, 1)),
    );
    await repo.addCashFlow(
      _cf('21', 'x', CashFlowType.returnFlow, 110, DateTime(2026, 3, 1)),
    );
    await repo.addCashFlow(
      _cf('22', 'x', CashFlowType.income, 5, DateTime(2026, 5, 1)),
    );
    List<dynamic> rowFor(String summary) =>
        _parse(summary).firstWhere((r) => r.first == 'Closed early');
    final fy2526 = await service().buildCsv(
      fyStart: DateTime(2025, 4, 1),
      currency: 'INR',
    );
    expect(rowFor(fy2526.summary)[10], '10.00');
    final fy2627 = await service().buildCsv(
      fyStart: DateTime(2026, 4, 1),
      currency: 'INR',
    );
    expect(rowFor(fy2627.summary)[5], '5.00');
    expect(rowFor(fy2627.summary)[10], '', reason: 'it closed in FY 2025-26');
  });

  test(
    'summary and transactions agree to the paisa after conversion',
    () async {
      await repo.createInvestment(_inv('u2', 'USD two', currency: 'USD'));
      for (final id in ['10', '11']) {
        await repo.addCashFlow(
          _cf(
            id,
            'u2',
            CashFlowType.income,
            0.01255,
            DateTime(2025, 6, 1),
            currency: 'USD',
          ),
        );
      }
      final files = await service().buildCsv(
        fyStart: DateTime(2025, 4, 1),
        currency: 'INR',
      );
      final row = _parse(files.summary).firstWhere((r) => r.first == 'USD two');
      final txs = _parse(
        files.transactions,
      ).where((r) => r[1] == 'USD two').toList();
      final sum = txs.fold<double>(0, (t, r) => t + double.parse('${r[6]}'));
      expect(double.parse('${row[5]}'), closeTo(sum, 1e-9));
    },
  );

  test('strictConverter fails when conversion is unavailable', () async {
    final convert = strictConverter(CurrencyConverterModule(null), 'INR');
    final inr = _cf('a', 'x', CashFlowType.income, 1, DateTime(2025, 5, 1));
    expect(await convert([inr]), [inr]);
    expect(
      convert([
        _cf(
          'b',
          'x',
          CashFlowType.income,
          1,
          DateTime(2025, 5, 1),
          currency: 'USD',
        ),
      ]),
      throwsA(isA<CurrencyConversionException>()),
    );
  });
}
