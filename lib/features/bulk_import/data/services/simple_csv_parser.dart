import 'dart:convert';
import 'dart:typed_data';
import 'package:inv_tracker/core/utils/csv_utils.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/core/utils/flexible_date_reader.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/unit_holding.dart';

/// Parsed row from CSV import
class ParsedCashFlowRow {
  final int rowNumber;
  final DateTime date;
  final String investmentName;
  final CashFlowType type;
  final double amount;
  final String? notes;
  final String? error;

  /// Optional investment metadata (from enhanced export format)
  final InvestmentType? investmentType;
  final InvestmentStatus? investmentStatus;

  /// The investment's own id, from the backup format's Investment ID column.
  /// Null in files without it (older backups and hand-made files).
  final String? investmentId;

  /// Currency code from the CSV, or the user's base currency when the cell
  /// is blank or the column is missing. Null only when the parser was not
  /// given a base currency; callers must then use the base currency.
  final String? currency;

  /// Optional weight (Quantity and Unit columns of a backup). Both or neither.
  final double? quantity;
  final QuantityUnit? quantityUnit;

  /// The Awaiting Confirmation column of a backup: a payment the user has not
  /// yet confirmed as received. Only a clear "Yes" counts; anything else reads
  /// as confirmed.
  final bool awaitingConfirmation;

  const ParsedCashFlowRow({
    required this.rowNumber,
    required this.date,
    required this.investmentName,
    required this.type,
    required this.amount,
    this.currency,
    this.notes,
    this.error,
    this.investmentType,
    this.investmentStatus,
    this.investmentId,
    this.quantity,
    this.quantityUnit,
    this.awaitingConfirmation = false,
  });

  bool get isValid => error == null;

  ParsedCashFlowRow.withError({required this.rowNumber, required this.error})
    : date = DateTime.now(),
      investmentName = '',
      type = CashFlowType.invest,
      amount = 0,
      currency = null,
      notes = null,
      investmentType = null,
      investmentStatus = null,
      investmentId = null,
      quantity = null,
      quantityUnit = null,
      awaitingConfirmation = false;
}

/// How to read a numeric date such as 05/03/2024.
typedef CsvDateOrder = DateOrder;

/// Asked when no date in a file shows whether it is day-first or
/// month-first, so the user can choose before anything is imported.
class DateOrderQuestion {
  /// A date cell from the file that can be read both ways.
  final String sample;
  final DateTime dayFirst;
  final DateTime monthFirst;

  const DateOrderQuestion({
    required this.sample,
    required this.dayFirst,
    required this.monthFirst,
  });
}

/// Result of parsing a CSV file
class ParsedCsvResult {
  final List<ParsedCashFlowRow> rows;
  final List<String> errors;
  final int totalRows;
  final int validRows;

  /// Set when every day/month date in the file fits both orders and the
  /// caller did not choose one. The rows were read day-first; parse again
  /// with the user's answer as `dateOrder`.
  final DateOrderQuestion? dateOrderQuestion;

  /// Set when some amount means a different number with a decimal comma
  /// (1,500 is 1500 or 1.5) and the file's other amounts do not settle it.
  /// The rows were read with a decimal point; ask the user and parse again
  /// with their answer as `decimalComma`.
  final bool decimalMarkUnclear;

  const ParsedCsvResult({
    required this.rows,
    required this.errors,
    required this.totalRows,
    required this.validRows,
    this.dateOrderQuestion,
    this.decimalMarkUnclear = false,
  });

  bool get hasErrors => errors.isNotEmpty;

  /// Returns only the valid rows from the result.
  /// Note: While the SimpleCsvParser implementation only adds valid rows to the list,
  /// this getter provides defensive filtering to maintain the public API contract,
  /// as ParsedCsvResult can be instantiated directly (e.g., in tests).
  List<ParsedCashFlowRow> get validRowsOnly =>
      rows.where((r) => r.isValid).toList();
}

/// CSV parser that reads each file one consistent way: one day/month order
/// for its dates and one decimal mark for its amounts.
bool _isAfterToday(DateTime date) {
  final now = DateTime.now();
  return DateTime(
    date.year,
    date.month,
    date.day,
  ).isAfter(DateTime(now.year, now.month, now.day));
}

class SimpleCsvParser {
  /// Parse CSV bytes into structured data.
  ///
  /// A missing or blank Currency becomes [baseCurrency] (the user's base
  /// currency). Without one, [ParsedCashFlowRow.currency] stays null and the
  /// caller must resolve it; it is never assumed to be USD.
  ///
  /// [dateOrder] says how to read dates such as 05/03/2024. When it is null
  /// the file's own dates decide; see [ParsedCsvResult.dateOrderQuestion].
  /// [decimalComma] says whether amounts are written 1.234,56. When it is
  /// null the file's amounts decide; see [ParsedCsvResult.decimalMarkUnclear].
  ///
  /// [fromBackup] reads a cashflows.csv that the app exported itself, so a
  /// restore gets back exactly what was stored: amounts use a decimal point,
  /// and rows that a bulk import rejects (years outside 1950 to now+10, a
  /// currency code the app does not list, an amount of zero or less) are
  /// kept as they were.
  static ParsedCsvResult parse(
    Uint8List bytes, {
    String? baseCurrency,
    CsvDateOrder? dateOrder,
    bool? decimalComma,
    bool fromBackup = false,
  }) {
    final content = utf8.decode(bytes);
    return parseString(
      content,
      baseCurrency: baseCurrency,
      dateOrder: dateOrder,
      decimalComma: decimalComma,
      fromBackup: fromBackup,
    );
  }

  /// Parse CSV string content. See [parse] for the options.
  static ParsedCsvResult parseString(
    String content, {
    String? baseCurrency,
    CsvDateOrder? dateOrder,
    bool? decimalComma,
    bool fromBackup = false,
  }) {
    return _CsvParserSession(
      content,
      baseCurrency: baseCurrency,
      dateOrder: dateOrder,
      decimalComma: fromBackup ? false : decimalComma,
      fromBackup: fromBackup,
    ).parse();
  }
}

/// One CSV record. [error] is set, and [values] empty, when the record
/// could not be read.
typedef _CsvRecord = ({int rowNumber, List<String> values, String? error});

/// The records of a CSV file with their row numbers (the header is row 1).
/// Blank records are dropped but still counted.
///
/// A quote opens or closes a quoted part wherever it appears in a cell, so
/// `"Best" FD` is the cell `Best FD` and a space before a quoted cell does no
/// harm; `""` inside quotes is a quote. A quoted cell may run onto the next
/// lines (a note written over two lines). But when the line it closes on would
/// be a full record on its own ([isRecord], given the header), or the file
/// ends inside the quote, the quote was never closed: that record's first
/// line is reported as an "Unmatched quote" and the lines after it are read
/// as records again, so no row disappears into a note.
List<_CsvRecord> _readCsvRecords(
  String content, {
  required bool Function(List<String> header, List<String> values) isRecord,
}) {
  final lines = const LineSplitter().convert(content);
  final records = <_CsvRecord>[];
  List<String>? header;
  var rowNumber = 0;
  var start = 0;
  while (start < lines.length) {
    rowNumber++;
    final record = _readRecord(lines, start);
    // A quote that closes on a line which is itself a full row was never a
    // note: it was a stray quote, and that row must not be swallowed. A note
    // that closes on plain text (`last line"`) is one record, even when a
    // line inside it looks like a row.
    final runaway =
        record.open ||
        (header != null &&
            record.end > start &&
            isRecord(header, _readRecord([lines[record.end]], 0).cells));
    if (runaway) {
      records.add((
        rowNumber: rowNumber,
        values: const [],
        error: 'Unmatched quote',
      ));
      start++;
      continue;
    }
    if (record.cells.any((v) => v.isNotEmpty)) {
      // A note that runs over lines which are rows themselves is kept as one
      // record, but it may be a stray quote that hid real rows: say so.
      final hidesRows =
          header != null &&
          [
            for (var i = start + 1; i < record.end; i++) i,
          ].any((i) => isRecord(header!, _readRecord([lines[i]], 0).cells));
      header ??= record.cells;
      records.add((rowNumber: rowNumber, values: record.cells, error: null));
      if (hidesRows) {
        records.add((
          rowNumber: rowNumber,
          values: const [],
          error:
              'a quoted note runs over lines that look like rows; check that '
              'none of them was meant as a row of its own',
        ));
      }
    }
    start = record.end + 1;
  }
  return records;
}

/// The trimmed cells of the record that starts at [lines][start], the line
/// it ends on, and whether the file ended inside a quote.
({List<String> cells, int end, bool open}) _readRecord(
  List<String> lines,
  int start,
) {
  final cells = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  var end = start;
  while (true) {
    final line = lines[end];
    for (var i = 0; i < line.length; i++) {
      final char = line[i];
      if (char == '"') {
        if (quoted && i + 1 < line.length && line[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          quoted = !quoted;
        }
      } else if (char == ',' && !quoted) {
        cells.add(cell.toString().trim());
        cell.clear();
      } else {
        cell.write(char);
      }
    }
    if (!quoted || end + 1 >= lines.length) break;
    cell.write('\n');
    end++;
  }
  cells.add(cell.toString().trim());
  return (cells: cells, end: end, open: quoted);
}

class _CsvParserSession {
  _CsvParserSession(
    this.content, {
    required this.baseCurrency,
    required this.dateOrder,
    required this.decimalComma,
    required this.fromBackup,
  });

  final String content;

  /// Currency for rows whose Currency column is missing or blank.
  final String? baseCurrency;

  /// The caller's choice; null lets the file decide.
  final CsvDateOrder? dateOrder;
  final bool? decimalComma;

  /// Keep rows the app exported even when a bulk import would reject them.
  final bool fromBackup;

  /// Dates before this year are typing mistakes, not investments.
  static const int minYear = 1950;

  /// Dates more than this many years ahead are typing mistakes.
  static const int maxYearsAhead = 10;

  final int _maxYear = DateTime.now().year + maxYearsAhead;
  late final FlexibleDateReader _dates = FlexibleDateReader(maxYear: _maxYear);

  ParsedCsvResult parse() {
    final records = _readCsvRecords(content, isRecord: _looksLikeRow);
    if (records.isEmpty) {
      return const ParsedCsvResult(
        rows: [],
        errors: ['Empty file'],
        totalRows: 0,
        validRows: 0,
      );
    }

    final columnMap = _mapColumns(records.first.values);
    final data = records.skip(1).toList();

    if (!columnMap.containsKey('date') ||
        !columnMap.containsKey('investment') ||
        !columnMap.containsKey('type') ||
        !columnMap.containsKey('amount')) {
      return ParsedCsvResult(
        rows: [],
        errors: [
          'Missing required columns. Required: Date, Investment Name, Type, Amount',
        ],
        totalRows: data.length,
        validRows: 0,
      );
    }

    // First pass: every date and amount cell decides how the whole file is
    // read, so one odd row cannot change how the rows after it are read.
    final dateCells = [
      for (final r in data)
        r.error != null
            ? null
            : _dates.read(_getValue(r.values, columnMap['date']!)),
    ];
    final (:order, :question) = _chooseDateOrder(data, columnMap, dateCells);
    final mark = decimalComma != null
        ? (comma: decimalComma!, unclear: false)
        : _decimalMark([
            for (final r in data)
              if (r.error == null) _getValue(r.values, columnMap['amount']!),
          ]);

    final rows = <ParsedCashFlowRow>[];
    final errors = <String>[];

    for (var i = 0; i < data.length; i++) {
      if (data[i].error case final error?) {
        errors.add('Row ${data[i].rowNumber}: $error');
        continue;
      }
      final result = _parseRow(
        data[i].rowNumber,
        data[i].values,
        columnMap,
        dateCells[i],
        order,
        mark.comma,
      );

      if (result.isValid) {
        rows.add(result);
      } else {
        errors.add('Row ${result.rowNumber}: ${result.error}');
      }
    }

    return ParsedCsvResult(
      rows: rows,
      errors: errors,
      totalRows: data.length,
      // Optimization: The rows list only contains valid rows due to the check above,
      // so we can use rows.length directly to avoid an unnecessary O(N) iteration.
      validRows: rows.length,
      dateOrderQuestion: question,
      decimalMarkUnclear: mark.unclear,
    );
  }

  /// Whether [values], read with [header], is a full cash-flow row: a date,
  /// an investment name, a type and an amount.
  bool _looksLikeRow(List<String> header, List<String> values) {
    final columns = _mapColumns(header);
    String cell(String key) =>
        columns[key] == null ? '' : _getValue(values, columns[key]!);
    return _dates.read(cell('date'), strict: true) != null &&
        cell('investment').isNotEmpty &&
        _parseType(cell('type')) != null &&
        cell('amount').isNotEmpty;
  }

  /// The day/month order for the file: the caller's, else the order more
  /// cells can only be read in (the first such cell breaks a tie), else
  /// day-first with a question for the user when some cells fit both.
  ({CsvDateOrder order, DateOrderQuestion? question}) _chooseDateOrder(
    List<_CsvRecord> data,
    Map<String, int> columnMap,
    List<DateCell?> cells,
  ) {
    if (dateOrder != null) return (order: dateOrder!, question: null);

    final choice = FlexibleDateReader.chooseOrder(cells);
    if (!choice.undecided) return (order: choice.order, question: null);
    final firstEither = choice.firstEither!;
    final sample = cells[firstEither]!;
    return (
      order: CsvDateOrder.dayFirst,
      question: DateOrderQuestion(
        sample: _getValue(data[firstEither].values, columnMap['date']!),
        dayFirst: sample.dayFirst!,
        monthFirst: sample.monthFirst!,
      ),
    );
  }

  /// Map column headers to indices
  Map<String, int> _mapColumns(List<String> headers) {
    final map = <String, int>{};
    for (var i = 0; i < headers.length; i++) {
      final header = headers[i].toLowerCase().trim();
      if (header.contains('date')) {
        map['date'] = i;
      } else if (header == 'investment name') {
        map['investment'] = i;
      } else if (header == 'investment type') {
        map['investmentType'] = i;
      } else if (header == 'investment status') {
        map['investmentStatus'] = i;
      } else if (header == 'investment id') {
        map['investmentId'] = i;
      } else if (header == 'quantity') {
        map['quantity'] = i;
      } else if (header == 'unit') {
        map['unit'] = i;
      } else if (header == 'awaiting confirmation') {
        map['awaiting'] = i;
      } else if (header == 'type') {
        // Cashflow type (INVEST, INCOME, RETURN, FEE)
        map['type'] = i;
      } else if (header.contains('name') && !map.containsKey('investment')) {
        // Fallback for older CSV formats
        map['investment'] = i;
      } else if (header.contains('amount')) {
        map['amount'] = i;
      } else if (header.contains('currency')) {
        // Multi-currency support (Rule 21.4)
        map['currency'] = i;
      } else if (header.contains('note')) {
        map['notes'] = i;
      }
    }
    return map;
  }

  /// Parse a single row
  ParsedCashFlowRow _parseRow(
    int rowNum,
    List<String> values,
    Map<String, int> columnMap,
    DateCell? dateCell,
    CsvDateOrder dateOrder,
    bool commaDecimals,
  ) {
    try {
      final dateStr = _getValue(values, columnMap['date']!);
      final investmentName = _getValue(values, columnMap['investment']!);
      final typeStr = _getValue(values, columnMap['type']!);
      final amountStr = _getValue(values, columnMap['amount']!);
      final rawNotes = columnMap.containsKey('notes')
          ? _getValue(values, columnMap['notes']!)
          : null;
      // The app guards such cells on export; a restore takes the guard off.
      final notes = fromBackup && rawNotes != null
          ? CsvUtils.restoreField(rawNotes)
          : rawNotes;

      // Optional investment metadata (from enhanced export format)
      final investmentTypeStr = columnMap.containsKey('investmentType')
          ? _getValue(values, columnMap['investmentType']!)
          : null;
      final investmentStatusStr = columnMap.containsKey('investmentStatus')
          ? _getValue(values, columnMap['investmentStatus']!)
          : null;

      final investmentIdStr = columnMap.containsKey('investmentId')
          ? _getValue(values, columnMap['investmentId']!).trim()
          : '';

      // Optional currency (for multi-currency support). A missing column or
      // blank cell is the user's base currency, never USD (null when the
      // caller resolves it later).
      final currencyRaw = columnMap.containsKey('currency')
          ? _getValue(values, columnMap['currency']!).toUpperCase()
          : '';

      // Validate required fields
      if (dateStr.isEmpty) {
        return ParsedCashFlowRow.withError(
          rowNumber: rowNum,
          error: 'Missing date',
        );
      }
      if (investmentName.isEmpty) {
        return ParsedCashFlowRow.withError(
          rowNumber: rowNum,
          error: 'Missing investment name',
        );
      }
      if (typeStr.isEmpty) {
        return ParsedCashFlowRow.withError(
          rowNumber: rowNum,
          error: 'Missing type',
        );
      }
      if (amountStr.isEmpty) {
        return ParsedCashFlowRow.withError(
          rowNumber: rowNum,
          error: 'Missing amount',
        );
      }

      // Parse date in the file's day/month order
      final date = dateCell?.read(dateOrder);
      if (date == null) {
        return ParsedCashFlowRow.withError(
          rowNumber: rowNum,
          error: dateCell == null
              ? 'Invalid date: $dateStr'
              : 'Date $dateStr does not match the day/month order of the '
                    'other dates in this file',
        );
      }
      if (!fromBackup && (date.year < minYear || date.year > _maxYear)) {
        return ParsedCashFlowRow.withError(
          rowNumber: rowNum,
          error: 'Date out of range ($minYear to $_maxYear): $dateStr',
        );
      }

      // Parse type
      final type = _parseType(typeStr);
      if (type == null) {
        return ParsedCashFlowRow.withError(
          rowNumber: rowNum,
          error: 'Invalid type: $typeStr',
        );
      }

      // Parse amount with the file's decimal mark
      final amount = _parseAmount(amountStr, decimalComma: commaDecimals);
      // An overlong amount reads as Infinity, which would corrupt totals and
      // XIRR. Bulk imports also keep to the 15 digits a double stores
      // exactly; a backup restores what the app itself stored.
      if (amount == null ||
          !amount.isFinite ||
          (!fromBackup &&
              amountStr.replaceAll(RegExp(r'\D'), '').length > 15)) {
        return ParsedCashFlowRow.withError(
          rowNumber: rowNum,
          error: 'Invalid amount: $amountStr',
        );
      }
      // Type sets the direction, as in manual entry; a negative INVEST would
      // otherwise count as money coming in.
      if (amount <= 0 && !fromBackup) {
        return ParsedCashFlowRow.withError(
          rowNumber: rowNum,
          error:
              'Amount must be more than zero (Type sets the direction): '
              '$amountStr',
        );
      }

      // An unknown code would be stored and then fail every FX conversion.
      if (currencyRaw.isNotEmpty &&
          !fromBackup &&
          !getValidCurrencyCodes().contains(currencyRaw)) {
        return ParsedCashFlowRow.withError(
          rowNumber: rowNum,
          error: 'Invalid currency code: $currencyRaw',
        );
      }
      final currency = currencyRaw.isEmpty ? baseCurrency : currencyRaw;

      // Parse optional investment metadata
      InvestmentType? investmentType;
      if (investmentTypeStr != null && investmentTypeStr.isNotEmpty) {
        investmentType =
            _investmentTypes[_typeKey(investmentTypeStr)] ??
            InvestmentType.other;
      }

      InvestmentStatus? investmentStatus;
      if (investmentStatusStr != null && investmentStatusStr.isNotEmpty) {
        investmentStatus = InvestmentStatus.values.firstWhere(
          (s) => s.name.toLowerCase() == investmentStatusStr.toLowerCase(),
          orElse: () => InvestmentStatus.open,
        );
      }

      // A weight needs a positive number and a known unit; otherwise it is
      // dropped and the money row is kept.
      final quantityRaw = columnMap.containsKey('quantity')
          ? double.tryParse(_getValue(values, columnMap['quantity']!))
          : null;
      final unitRaw = columnMap.containsKey('unit')
          ? QuantityUnit.tryParse(_getValue(values, columnMap['unit']!))
          : null;
      final hasWeight =
          quantityRaw != null &&
          unitRaw != null &&
          quantityRaw.isFinite &&
          quantityRaw > 0;

      return ParsedCashFlowRow(
        quantity: hasWeight ? quantityRaw : null,
        quantityUnit: hasWeight ? unitRaw : null,
        // Only money coming in can wait for confirmation: a future-dated
        // inflow always does, and "Yes" in the column keeps a due one waiting.
        awaitingConfirmation:
            !type.isOutflow &&
            ((columnMap.containsKey('awaiting') &&
                    _getValue(
                          values,
                          columnMap['awaiting']!,
                        ).trim().toLowerCase() ==
                        'yes') ||
                _isAfterToday(date)),
        rowNumber: rowNum,
        date: date,
        investmentName: investmentName.trim(),
        type: type,
        amount: amount,
        currency: currency,
        notes: notes?.isNotEmpty == true ? notes : null,
        investmentType: investmentType,
        investmentStatus: investmentStatus,
        investmentId: investmentIdStr.isEmpty ? null : investmentIdStr,
      );
    } catch (e) {
      return ParsedCashFlowRow.withError(
        rowNumber: rowNum,
        error: 'Parse error: $e',
      );
    }
  }

  String _getValue(List<String> values, int index) {
    return index < values.length ? values[index].trim() : '';
  }

  /// Investment Type cell values, compared without case, spaces or
  /// punctuation: enum names, display names and common short forms.
  static final Map<String, InvestmentType> _investmentTypes = {
    for (final t in InvestmentType.values) ...{
      _typeKey(t.name): t,
      _typeKey(t.displayName): t,
    },
    'p2p': InvestmentType.p2pLending,
    'fd': InvestmentType.fixedDeposit,
    'mutualfund': InvestmentType.mutualFunds,
    'mf': InvestmentType.mutualFunds,
    'bond': InvestmentType.bonds,
    'stock': InvestmentType.stocks,
    'chitfund': InvestmentType.chitFunds,
    'chit': InvestmentType.chitFunds,
    'property': InvestmentType.realEstate,
  };

  static String _typeKey(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');

  /// Parse cash flow type
  CashFlowType? _parseType(String typeStr) {
    final normalized = typeStr.toLowerCase().trim();
    switch (normalized) {
      case 'invest':
      case 'investment':
      case 'invested':
      case 'deposit':
        return CashFlowType.invest;
      case 'income':
      case 'interest':
      case 'dividend':
      case 'payout':
        return CashFlowType.income;
      case 'return':
      case 'withdrawal':
      case 'withdraw':
      case 'maturity':
      case 'exit':
        return CashFlowType.returnFlow;
      case 'fee':
      case 'fees':
      case 'charge':
      case 'expense':
        return CashFlowType.fee;
      default:
        return null;
    }
  }

  /// Digits with an optional decimal part (.5 and 5. too), grouped by commas
  /// in thousands (1,234,567) or lakhs (12,34,567), or by dots with a
  /// decimal comma.
  static final _decimalPointAmount = RegExp(
    r'^(\d*|\d{1,3}(,\d{2,3})*,\d{3})(\.\d*)?$',
  );
  static final _decimalCommaAmount = RegExp(
    r'^(\d*|\d{1,3}(\.\d{2,3})*\.\d{3})(,\d*)?$',
  );

  /// Parse an amount, ignoring currency symbols and spaces. A leading minus
  /// or surrounding parentheses make it negative.
  static double? _parseAmount(String amountStr, {required bool decimalComma}) {
    var text = amountStr.replaceAll(RegExp(r'[₹$€£¥\s ]'), '');
    var negative = false;
    if (text.startsWith('(') && text.endsWith(')')) {
      negative = true;
      text = text.substring(1, text.length - 1);
    }
    if (text.startsWith('-')) {
      negative = !negative;
      text = text.substring(1);
    } else if (text.startsWith('+')) {
      text = text.substring(1);
    }

    final shape = decimalComma ? _decimalCommaAmount : _decimalPointAmount;
    if (!shape.hasMatch(text) || !text.contains(RegExp(r'\d'))) return null;
    final plain = decimalComma
        ? text.replaceAll('.', '').replaceAll(',', '.')
        : text.replaceAll(',', '');
    final value = double.parse(plain);
    return negative ? -value : value;
  }

  /// The file's decimal mark. Amounts that can only be read one way vote:
  /// 1.234,56 and 12,50 for a comma, 1,234.56 and 12.5 for a point.
  ///
  /// An amount such as 1,500 or 1.500 reads as two different numbers, so it
  /// is never re-read on the strength of other rows: a decimal comma is
  /// then used only when the user says so ([unclear]), and the rows are
  /// read with a point until they do. Only point-only votes settle it
  /// without asking, because they confirm the reading the rows already have.
  static ({bool comma, bool unclear}) _decimalMark(Iterable<String> amounts) {
    var pointOnly = 0;
    var commaOnly = 0;
    var readsTwoWays = false;
    for (final amount in amounts) {
      final asPoint = _parseAmount(amount, decimalComma: false);
      final asComma = _parseAmount(amount, decimalComma: true);
      if (asComma == null) {
        if (asPoint != null) pointOnly++;
      } else if (asPoint == null) {
        commaOnly++;
      } else if (asPoint != asComma) {
        readsTwoWays = true;
      }
    }
    if (!readsTwoWays) return (comma: commaOnly > pointOnly, unclear: false);
    return (comma: false, unclear: commaOnly > 0 || pointOnly == 0);
  }
}

// ============================================================
// Goals CSV Parser
// ============================================================

/// Parsed row from Goals CSV import
class ParsedGoalRow {
  final int rowNumber;
  final String name;
  final String type;
  final double targetAmount;
  final double? targetMonthlyIncome;
  final DateTime? targetDate;
  final String trackingMode;

  /// Linked investment names (used for remapping to IDs during import)
  final List<String> linkedInvestmentNames;
  final List<String> linkedTypes;
  final String icon;
  final int colorValue;

  /// Currency code (Rule 21.2). Null only when the CSV has none and the
  /// parser was not given a base currency; callers then use the base
  /// currency.
  final String? currency;
  final String? error;

  const ParsedGoalRow({
    required this.rowNumber,
    required this.name,
    required this.type,
    required this.targetAmount,
    this.targetMonthlyIncome,
    this.targetDate,
    required this.trackingMode,
    required this.linkedInvestmentNames,
    required this.linkedTypes,
    required this.icon,
    required this.colorValue,
    required this.currency,
    this.error,
  });

  bool get isValid => error == null;

  ParsedGoalRow.withError({required this.rowNumber, required this.error})
    : name = '',
      type = 'targetAmount',
      targetAmount = 0,
      targetMonthlyIncome = null,
      targetDate = null,
      trackingMode = 'all',
      linkedInvestmentNames = const [],
      linkedTypes = const [],
      icon = '🎯',
      colorValue = 0xFF4CAF50,
      currency = null;
}

/// Result of parsing a Goals CSV file
class ParsedGoalsResult {
  final List<ParsedGoalRow> rows;
  final List<String> errors;
  final int totalRows;
  final int validRows;

  const ParsedGoalsResult({
    required this.rows,
    required this.errors,
    required this.totalRows,
    required this.validRows,
  });

  bool get hasErrors => errors.isNotEmpty;

  /// Returns only the valid rows from the result.
  /// Note: While the GoalsCsvParser implementation only adds valid rows to the list,
  /// this getter provides defensive filtering to maintain the public API contract,
  /// as ParsedGoalsResult can be instantiated directly (e.g., in tests).
  List<ParsedGoalRow> get validRowsOnly =>
      rows.where((r) => r.isValid).toList();
}

/// Parser for Goals CSV files
class GoalsCsvParser {
  /// Target dates more than this many years ahead are typing mistakes.
  static const int maxYearsAhead = 100;

  /// Parse Goals CSV string content.
  ///
  /// A missing or blank Currency becomes [baseCurrency]; without one,
  /// [ParsedGoalRow.currency] stays null for the caller to resolve.
  static ParsedGoalsResult parseString(
    String content, {
    String? baseCurrency,
    bool fromBackup = false,
  }) {
    final records = _readCsvRecords(content, isRecord: _looksLikeRow);
    if (records.isEmpty) {
      return const ParsedGoalsResult(
        rows: [],
        errors: ['Empty file'],
        totalRows: 0,
        validRows: 0,
      );
    }

    // Parse header row
    final columnMap = _mapColumns(records.first.values);
    final data = records.skip(1).toList();

    if (!columnMap.containsKey('name') ||
        !columnMap.containsKey('type') ||
        !columnMap.containsKey('targetAmount')) {
      return ParsedGoalsResult(
        rows: [],
        errors: [
          'Missing required columns. Required: Name, Type, Target Amount',
        ],
        totalRows: data.length,
        validRows: 0,
      );
    }

    final rows = <ParsedGoalRow>[];
    final errors = <String>[];

    // Target dates are read as one column, so 05/03/2025 and 25/03/2025 in
    // the same file are both day-first.
    final targetDates = columnMap.containsKey('targetDate')
        ? FlexibleDateReader.readColumn([
            for (final r in data)
              r.error != null
                  ? ''
                  : _getValue(r.values, columnMap['targetDate']!),
          ], maxYear: DateTime.now().year + maxYearsAhead)
        : const <DateTime?>[];

    for (var i = 0; i < data.length; i++) {
      final record = data[i];
      if (record.error case final error?) {
        errors.add('Row ${record.rowNumber}: $error');
        continue;
      }
      final targetDate = targetDates.isEmpty ? null : targetDates[i];
      // A bulk import rejects a target date that is written but cannot be
      // read in the file's order, or is before 1950 or far in the future (a typo);
      // a restore keeps what the app stored.
      if (!fromBackup &&
          targetDate == null &&
          columnMap.containsKey('targetDate') &&
          _getValue(record.values, columnMap['targetDate']!).isNotEmpty) {
        errors.add('Row ${record.rowNumber}: Invalid target date');
        continue;
      }
      if (!fromBackup && targetDate != null && targetDate.year < 1950) {
        errors.add(
          'Row ${record.rowNumber}: Target date out of range (before 1950)',
        );
        continue;
      }
      if (!fromBackup &&
          targetDate != null &&
          targetDate.year > DateTime.now().year + maxYearsAhead) {
        errors.add(
          'Row ${record.rowNumber}: Target date out of range '
          '(after ${DateTime.now().year + maxYearsAhead})',
        );
        continue;
      }
      final result = _parseRow(
        record.rowNumber,
        record.values,
        columnMap,
        baseCurrency,
        fromBackup,
        targetDate,
      );

      if (result.isValid) {
        rows.add(result);
      } else {
        errors.add('Row ${result.rowNumber}: ${result.error}');
      }
    }

    return ParsedGoalsResult(
      rows: rows,
      errors: errors,
      totalRows: data.length,
      // Optimization: The rows list only contains valid rows due to the check above,
      // so we can use rows.length directly to avoid an unnecessary O(N) iteration.
      validRows: rows.length,
    );
  }

  /// Whether [values], read with [header], is a full goal row: a name, a
  /// type and a target amount.
  static bool _looksLikeRow(List<String> header, List<String> values) {
    final columns = _mapColumns(header);
    String cell(String key) =>
        columns[key] == null ? '' : _getValue(values, columns[key]!);
    return cell('name').isNotEmpty &&
        cell('type').isNotEmpty &&
        double.tryParse(cell('targetAmount')) != null;
  }

  /// Map column headers to indices
  static Map<String, int> _mapColumns(List<String> headers) {
    final map = <String, int>{};
    for (var i = 0; i < headers.length; i++) {
      final header = headers[i].toLowerCase().trim();
      if (header == 'name') {
        map['name'] = i;
      } else if (header == 'type') {
        map['type'] = i;
      } else if (header.contains('target amount')) {
        map['targetAmount'] = i;
      } else if (header.contains('monthly income')) {
        map['targetMonthlyIncome'] = i;
      } else if (header.contains('target date')) {
        map['targetDate'] = i;
      } else if (header.contains('tracking')) {
        map['trackingMode'] = i;
      } else if (header.contains('linked investment')) {
        // Handles both "Linked Investment Names" and legacy "Linked Investment IDs"
        map['linkedInvestmentNames'] = i;
      } else if (header.contains('linked types')) {
        map['linkedTypes'] = i;
      } else if (header == 'icon') {
        map['icon'] = i;
      } else if (header == 'color') {
        map['color'] = i;
      } else if (header.contains('currency')) {
        // Multi-currency support (Rule 21.4)
        map['currency'] = i;
      }
    }
    return map;
  }

  static String _getValue(List<String> values, int index) {
    return index < values.length ? values[index].trim() : '';
  }

  /// Parse a single row
  static ParsedGoalRow _parseRow(
    int rowNum,
    List<String> values,
    Map<String, int> columnMap,
    String? baseCurrency,
    bool fromBackup,
    DateTime? targetDate,
  ) {
    try {
      final rawName = _getValue(values, columnMap['name']!);
      // The app guards such cells on export; a restore takes the guard off.
      final name = fromBackup ? CsvUtils.restoreField(rawName) : rawName;
      final type = _getValue(values, columnMap['type']!);
      final targetAmountStr = _getValue(values, columnMap['targetAmount']!);

      if (name.isEmpty) {
        return ParsedGoalRow.withError(
          rowNumber: rowNum,
          error: 'Missing name',
        );
      }
      if (type.isEmpty) {
        return ParsedGoalRow.withError(
          rowNumber: rowNum,
          error: 'Missing type',
        );
      }
      if (targetAmountStr.isEmpty) {
        return ParsedGoalRow.withError(
          rowNumber: rowNum,
          error: 'Missing target amount',
        );
      }

      final targetAmount = double.tryParse(targetAmountStr);
      if (targetAmount == null) {
        return ParsedGoalRow.withError(
          rowNumber: rowNum,
          error: 'Invalid target amount: $targetAmountStr',
        );
      }

      // Optional fields
      double? targetMonthlyIncome;
      if (columnMap.containsKey('targetMonthlyIncome')) {
        final str = _getValue(values, columnMap['targetMonthlyIncome']!);
        if (str.isNotEmpty) {
          targetMonthlyIncome = double.tryParse(str);
        }
      }

      final trackingMode = columnMap.containsKey('trackingMode')
          ? _getValue(values, columnMap['trackingMode']!)
          : 'all';

      List<String> linkedInvestmentNames = [];
      if (columnMap.containsKey('linkedInvestmentNames')) {
        final str = _getValue(values, columnMap['linkedInvestmentNames']!);
        if (str.isNotEmpty) {
          linkedInvestmentNames = str
              .split(';')
              .where((s) => s.isNotEmpty)
              .toList();
        }
      }

      List<String> linkedTypes = [];
      if (columnMap.containsKey('linkedTypes')) {
        final str = _getValue(values, columnMap['linkedTypes']!);
        if (str.isNotEmpty) {
          linkedTypes = str.split(';').where((s) => s.isNotEmpty).toList();
        }
      }

      final icon = columnMap.containsKey('icon')
          ? _getValue(values, columnMap['icon']!)
          : '🎯';

      int colorValue = 0xFF4CAF50;
      if (columnMap.containsKey('color')) {
        final colorStr = _getValue(values, columnMap['color']!);
        if (colorStr.isNotEmpty) {
          colorValue = int.tryParse(colorStr) ?? 0xFF4CAF50;
        }
      }

      // Currency (Rule 21.4 - backward compatibility with validation)
      final currencyRaw = columnMap.containsKey('currency')
          ? _getValue(values, columnMap['currency']!).trim().toUpperCase()
          : '';

      // Validate currency code (ISO 4217)
      if (currencyRaw.isNotEmpty && !_isValidCurrency(currencyRaw)) {
        return ParsedGoalRow.withError(
          rowNumber: rowNum,
          error: 'Invalid currency code: $currencyRaw',
        );
      }

      // Old exports have no currency column: use the base currency, not USD
      final currency = currencyRaw.isEmpty ? baseCurrency : currencyRaw;

      return ParsedGoalRow(
        rowNumber: rowNum,
        name: name,
        type: type,
        targetAmount: targetAmount,
        targetMonthlyIncome: targetMonthlyIncome,
        targetDate: targetDate,
        trackingMode: trackingMode.isNotEmpty ? trackingMode : 'all',
        linkedInvestmentNames: linkedInvestmentNames,
        linkedTypes: linkedTypes,
        icon: icon.isNotEmpty ? icon : '🎯',
        colorValue: colorValue,
        currency: currency,
      );
    } catch (e) {
      return ParsedGoalRow.withError(
        rowNumber: rowNum,
        error: 'Parse error: $e',
      );
    }
  }

  /// Validate currency code against supported ISO 4217 currencies.
  ///
  /// Uses the single source of truth from [getValidCurrencyCodes] in
  /// currency_utils.dart to avoid duplication and drift.
  ///
  /// ## Supported Currencies (40+)
  ///
  /// USD, EUR, GBP, INR, JPY, CAD, AUD, CHF, CNY, SGD, HKD, AED, SAR,
  /// BRL, MXN, ZAR, SEK, NOK, DKK, PLN, CZK, HUF, RON, KRW, TWD, THB,
  /// MYR, IDR, PHP, VND, BDT, PKR, LKR, ILS, TRY, NZD, ARS, CLP, COP,
  /// PEN, NGN, KES, EGP
  ///
  /// ## Returns
  ///
  /// - **true**: Currency code is supported
  /// - **false**: Currency code is not supported or invalid
  static bool _isValidCurrency(String currencyCode) {
    return getValidCurrencyCodes().contains(currencyCode);
  }
}
