import 'dart:async';
import 'dart:io';

import 'package:csv/csv.dart';
import 'package:inv_tracker/core/calculations/settled_cash_flows.dart';
import 'package:inv_tracker/core/calculations/tax_year_statement.dart';
import 'package:inv_tracker/core/calculations/modules/currency_module.dart';
import 'package:inv_tracker/core/services/currency_conversion_service.dart';
import 'package:inv_tracker/core/utils/batch_currency_converter.dart';
import 'package:inv_tracker/core/utils/csv_utils.dart';
import 'package:inv_tracker/core/utils/financial_year.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';
import 'package:inv_tracker/features/investment/domain/repositories/investment_repository.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Converts flows to the base currency, failing rather than guessing a rate.
typedef ConvertToBase =
    Future<List<CashFlowEntity>> Function(List<CashFlowEntity> flows);

/// "FY 2025-26" for the year that starts on 1 April 2025.
String financialYearLabel(DateTime fyStart) {
  final next = (fyStart.year + 1) % 100;
  return 'FY ${fyStart.year}-${next.toString().padLeft(2, '0')}';
}

/// Builds the two CSV files of a tax-year statement for an accountant.
abstract final class TaxYearCsv {
  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  static String _money(double amount) => amount.toStringAsFixed(2);

  static String _type(CashFlowType type) => switch (type) {
    CashFlowType.invest => 'INVEST',
    CashFlowType.income => 'INCOME',
    CashFlowType.returnFlow => 'RETURN',
    CashFlowType.fee => 'FEE',
  };

  static String _kind(ClosingResultKind? kind) => switch (kind) {
    ClosingResultKind.interest => 'Interest',
    ClosingResultKind.capitalGain => 'Capital gain',
    ClosingResultKind.loss => 'Loss',
    null => '',
  };

  /// One line per investment, then totals and notes.
  static String summary(TaxYearStatement statement, String currency) {
    final lastDay = DateTime(statement.end.year, statement.end.month, 0);
    final yearNote =
        '${financialYearLabel(statement.start)}: '
        '${_date(statement.start)} to ${_date(lastDay)}.';
    final rateNote =
        'Amounts are converted to $currency at the rate on each '
        "transaction's date.";
    const closingNote =
        'Profit or loss on closing covers the whole holding; income was '
        'reported in the years it was received.';
    const kindNote =
        'The kind is a guess from the investment type. Interest on a '
        'cumulative deposit or bond may be taxable each year as it accrues, '
        'and interest paid back inside RETURN shows only when the investment '
        'closes; check both with your CA.';
    const assumedNote =
        'Transactions marked "Currency assumed" in the transactions file were '
        'saved without a currency and are treated as your base currency.';
    const tdsNote =
        'Tax deducted at source (TDS) is not recorded in InvTrack. Check '
        'Form 26AS or AIS.';
    final rows = <List<dynamic>>[
      [
        'Investment',
        'Type',
        'Platform or payer',
        'Archived',
        'Invested ($currency)',
        'Income received ($currency)',
        'Returned ($currency)',
        'Fees ($currency)',
        'Closed on',
        'Held (months)',
        'Profit or loss on closing ($currency)',
        'Profit or loss kind',
      ],
    ];
    for (final row in statement.rows) {
      final inv = row.investment;
      rows.add([
        CsvUtils.sanitizeField(inv.name),
        _typeLabel(inv),
        CsvUtils.sanitizeField(inv.platform ?? ''),
        inv.isArchived ? 'Yes' : 'No',
        _money(row.invested),
        _money(row.income),
        _money(row.returned),
        _money(row.fees),
        row.closedOn == null ? '' : _date(row.closedOn!),
        row.heldMonths?.toString() ?? '',
        row.closingResult == null ? '' : _money(row.closingResult!),
        _kind(row.closingResultKind),
      ]);
    }
    rows
      ..add([
        'Total',
        '',
        '',
        '',
        _money(statement.invested),
        _money(statement.income),
        _money(statement.returned),
        _money(statement.fees),
        '',
        '',
        '',
        '',
      ])
      ..add([])
      ..add([
        'Interest on closing ($currency)',
        _money(statement.interestOnClosing),
      ])
      ..add([
        'Capital gain on closing ($currency)',
        _money(statement.capitalGainOnClosing),
      ])
      ..add(['Loss on closing ($currency)', _money(statement.lossOnClosing)])
      ..add([])
      ..add([yearNote])
      ..add([rateNote])
      ..add([closingNote])
      ..add([kindNote])
      ..add([assumedNote])
      ..add([tdsNote])
      ..add(['This is a record of your transactions, not tax advice.']);
    return Csv().encoder.convert(rows);
  }

  /// Every transaction in the year, in its own currency and converted.
  static String transactions({
    required TaxYearStatement statement,
    required Map<String, CashFlowEntity> originalsById,
    required Map<String, InvestmentEntity> investmentsById,
    required String currency,
  }) {
    final rows = <List<dynamic>>[
      [
        'Date',
        'Investment',
        'Platform or payer',
        'Type',
        'Amount',
        'Currency',
        'Amount ($currency)',
        'Currency assumed',
        'Notes',
      ],
    ];
    for (final flow in statement.flows) {
      final original = originalsById[flow.id] ?? flow;
      final inv = investmentsById[flow.investmentId];
      rows.add([
        _date(flow.date),
        CsvUtils.sanitizeField(inv?.name ?? ''),
        CsvUtils.sanitizeField(inv?.platform ?? ''),
        _type(flow.type),
        _money(original.amount),
        CsvUtils.sanitizeField(original.currency),
        _money(flow.amount),
        original.currencyAssumed ? 'Yes' : '',
        CsvUtils.sanitizeField(original.notes ?? ''),
      ]);
    }
    return Csv().encoder.convert(rows);
  }

  static String _typeLabel(InvestmentEntity inv) =>
      inv.type == InvestmentType.other && inv.customTypeLabel != null
      ? CsvUtils.sanitizeField(inv.customTypeLabel!) as String
      : inv.type.displayName;
}

/// Exports one financial year as two CSV files and opens the share sheet.
class TaxYearExportService {
  final InvestmentRepository _repository;
  final ConvertToBase _convertToBase;
  final DateTime Function() _now;

  TaxYearExportService(
    this._repository,
    this._convertToBase, {
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  Future<({List<InvestmentEntity> investments, List<CashFlowEntity> flows})>
  _load() async {
    final active = await _repository.getAllInvestments();
    final archived = await _repository.watchArchivedInvestments().first;
    // One entry per investment and per flow: an archive on another device
    // between the two reads can return the same record twice.
    final investments = <String, InvestmentEntity>{
      for (final i in [...active, ...archived]) i.id: i,
    };
    final flows = <String, CashFlowEntity>{
      for (final f in await _repository.getAllCashFlows()) f.id: f,
    };
    for (final inv in archived) {
      for (final f in await _repository.getArchivedCashFlowsByInvestment(
        inv.id,
      )) {
        flows[f.id] = f;
      }
    }
    return (
      investments: investments.values.toList(),
      flows: [
        for (final f in flows.values)
          if (investments.containsKey(f.investmentId)) f,
      ],
    );
  }

  /// The financial years the user can export, newest first.
  Future<List<DateTime>> availableYears() async {
    final data = await _load();
    return TaxYearStatement.yearsWithFlows(data.flows, _now());
  }

  /// Builds the files for the year starting [fyStart], in [currency].
  Future<({String summary, String transactions})> buildCsv({
    required DateTime fyStart,
    required String currency,
  }) async {
    final data = await _load();
    final today = _now();
    final start = FinancialYear.startOf(fyStart);
    final end = DateTime(start.year + 1, DateTime.april);
    final covered = TaxYearStatement.coveredInvestmentIds(
      fyStart: fyStart,
      investments: data.investments,
      cashFlows: data.flows,
      today: today,
    );
    final closing = TaxYearStatement.closingInYearIds(
      fyStart: fyStart,
      investments: data.investments,
      cashFlows: data.flows,
      today: today,
    );
    final settled = SettledCashFlows.upTo(data.flows, today);
    // Convert only the amounts the statement uses, so a missing rate on an
    // unrelated flow cannot block it: the year's flows, plus for an
    // investment that closes in the year its earlier INVEST, RETURN and FEE.
    final toConvert = <CashFlowEntity>[];
    // Every other flow of a covered investment is kept unconverted: the
    // statement reads only its date, to tell which year the investment
    // closed in (the last RETURN of the whole history), and never adds its
    // amount (an amount is added only for an investment that closes in the
    // year, and those were converted above).
    final datesOnly = <CashFlowEntity>[];
    for (final f in settled) {
      if (!covered.contains(f.investmentId)) continue;
      final day = DateTime(f.date.year, f.date.month, f.date.day);
      final inYear = !day.isBefore(start) && day.isBefore(end);
      final forClosing =
          day.isBefore(end) &&
          closing.contains(f.investmentId) &&
          f.type != CashFlowType.income;
      if (inYear || forClosing) {
        toConvert.add(f);
      } else {
        datesOnly.add(f);
      }
    }
    final converted = [
      for (final f in await _convertToBase(toConvert))
        // One rounding policy for both files: the paisa.
        f.copyWith(amount: (f.amount * 100).roundToDouble() / 100),
      ...datesOnly,
    ];
    final statement = TaxYearStatement.build(
      fyStart: fyStart,
      investments: [
        for (final i in data.investments)
          if (covered.contains(i.id)) i,
      ],
      cashFlows: converted,
      today: today,
    );
    return (
      summary: TaxYearCsv.summary(statement, currency),
      transactions: TaxYearCsv.transactions(
        statement: statement,
        originalsById: {for (final f in data.flows) f.id: f},
        investmentsById: {for (final i in data.investments) i.id: i},
        currency: currency,
      ),
    );
  }

  /// Writes the files and opens the share sheet.
  Future<void> exportAndShare({
    required DateTime fyStart,
    required String currency,
    required String shareText,
  }) async {
    final files = await buildCsv(fyStart: fyStart, currency: currency);
    final dir = await getTemporaryDirectory();
    final label = financialYearLabel(fyStart).replaceAll(' ', '_');
    final summaryPath = '${dir.path}/InvTrack_${label}_summary.csv';
    final txPath = '${dir.path}/InvTrack_${label}_transactions.csv';
    await File(summaryPath).writeAsString(files.summary);
    await File(txPath).writeAsString(files.transactions);
    try {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(summaryPath), XFile(txPath)],
          text: shareText,
          subject: 'InvTrack ${financialYearLabel(fyStart)}',
        ),
      );
    } finally {
      // The files hold names, platforms and every transaction: do not leave
      // them in the cache. On Android the receiving app may still be reading
      // when share() returns, so it gets a short delay.
      const delay = Duration(minutes: 2);
      for (final path in [summaryPath, txPath]) {
        if (Platform.isAndroid) {
          Timer(delay, () => _deleteQuietly(path));
        } else {
          await _deleteQuietly(path);
        }
      }
    }
  }

  static Future<void> _deleteQuietly(String path) async {
    try {
      await File(path).delete();
    } on Exception {
      // Already gone.
    }
  }
}

/// Conversion that fails instead of using an unknown or guessed rate
/// (money rules 1 and 2).
ConvertToBase strictConverter(
  CurrencyConverterModule currency,
  String baseCurrency,
) => (flows) async {
  if (flows.every((f) => f.currency == baseCurrency)) return flows;
  if (!currency.isAvailable) {
    throw CurrencyConversionException('Currency conversion is unavailable');
  }
  return currency.batchConvert(
    cashFlows: flows,
    baseCurrency: baseCurrency,
    fallbackStrategy: ConversionFallbackStrategy.throwError,
  );
};
