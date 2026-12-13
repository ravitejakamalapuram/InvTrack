import 'package:any_date/any_date.dart';

/// How to read a numeric date such as 05/03/2024.
enum DateOrder { dayFirst, monthFirst }

/// The ways one date cell can be read.
class DateCell {
  /// The only reading (ISO, month names, Excel serials, d/m equal).
  final DateTime? fixed;
  final DateTime? dayFirst;
  final DateTime? monthFirst;

  const DateCell({this.fixed, this.dayFirst, this.monthFirst});

  bool get onlyDayFirst =>
      fixed == null && dayFirst != null && monthFirst == null;
  bool get onlyMonthFirst =>
      fixed == null && monthFirst != null && dayFirst == null;
  bool get eitherOrder =>
      fixed == null && dayFirst != null && monthFirst != null;

  DateTime? read(DateOrder order) =>
      fixed ?? (order == DateOrder.dayFirst ? dayFirst : monthFirst);
}

/// Reads dates the way spreadsheets leave them: ISO, d/m/y or m/d/y with any
/// of `- / .`, month names, Excel serial numbers, a time of day after the
/// date, a leading apostrophe or spaces that Excel adds. One reader for every
/// import path, so a date means the same thing in a CSV, a backup ZIP, goals
/// and current values.
class FlexibleDateReader {
  FlexibleDateReader({int? maxYear})
    : _maxYear = maxYear ?? DateTime.now().year + 10;

  final int _maxYear;

  /// Flexible parser for dates written with words, used last
  static final AnyDate _dateParser = AnyDate(
    info: const DateParserInfo(dayFirst: true),
  );

  /// Month name variations for custom month-year parsing
  /// Handles common abbreviations and full names
  static final Map<String, int> _monthNames = {
    // 3-letter abbreviations
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
    'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
    // 4-letter abbreviations (common variations)
    'sept': 9,
    // Full names
    'january': 1, 'february': 2, 'march': 3, 'april': 4, 'june': 6,
    'july': 7,
    'august': 8,
    'september': 9,
    'october': 10,
    'november': 11,
    'december': 12,
  };

  static final _isoDate = RegExp(
    r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})(?:[T ].*)?$',
  );
  static final _numericDate = RegExp(
    r'^(\d{1,2})([-/.])(\d{1,2})\2(\d{2}|\d{4})(?:[T ].*)?$',
  );
  static final _dayMonthNameYear = RegExp(
    r'^(\d{1,2})[-/\s.]+([A-Za-z]+)\.?[-/\s.,]+(\d{2}|\d{4})$',
  );
  static final _monthNameDayYear = RegExp(
    r'^([A-Za-z]+)\.?[-/\s.]+(\d{1,2}),?[-/\s.]+(\d{4})$',
  );
  static final _monthNameYear = RegExp(r'^([A-Za-z]+)[-/\s](\d{2}|\d{4})$');
  static final _monthYear = RegExp(r'^(\d{1,2})[-/](\d{2}|\d{4})$');
  static final _excelSerial = RegExp(r'^\d{5}(\.\d+)?$');

  /// A two-digit year is in this century unless that is beyond the latest
  /// accepted year; 24 is 2024 and 99 is 1999.
  int _fullYear(String year) {
    final value = int.parse(year);
    if (year.length != 2) return value;
    return 2000 + value <= _maxYear ? 2000 + value : 1900 + value;
  }

  /// The date, or null when the day does not exist in that month.
  static DateTime? _validDate(int year, int month, int day) {
    if (month < 1 || month > 12 || day < 1) return null;
    final date = DateTime(year, month, day);
    return date.month == month && date.day == day ? date : null;
  }

  /// Every way [text] can be read as a date, or null when it is not one.
  ///
  /// [allowCompact] turns 20261213 (no separators) on or off. Row detection
  /// turns it off so a number inside a quoted note never looks like a row.
  DateCell? read(String text, {bool allowCompact = true}) {
    text = _clean(text, allowCompact: allowCompact);
    if (text.isEmpty) return null;

    // Excel serial date (days since 1899-12-30), without a time of day
    if (_excelSerial.hasMatch(text)) {
      final serial = double.parse(text).floor();
      if (serial > 25000 && serial < 60000) {
        return DateCell(fixed: DateTime(1899, 12, 30 + serial));
      }
      return null;
    }

    if (_isoDate.firstMatch(text) case final m?) {
      final date = _validDate(
        int.parse(m[1]!),
        int.parse(m[2]!),
        int.parse(m[3]!),
      );
      return date == null ? null : DateCell(fixed: date);
    }

    if (_numericDate.firstMatch(text) case final m?) {
      final first = int.parse(m[1]!);
      final second = int.parse(m[3]!);
      final year = _fullYear(m[4]!);
      final dayFirst = _validDate(year, second, first);
      final monthFirst = _validDate(year, first, second);
      if (dayFirst == null && monthFirst == null) return null;
      if (dayFirst != null && dayFirst == monthFirst) {
        return DateCell(fixed: dayFirst);
      }
      return DateCell(dayFirst: dayFirst, monthFirst: monthFirst);
    }

    if (_dayMonthNameYear.firstMatch(text) case final m?) {
      final month = _monthNames[m[2]!.toLowerCase()];
      if (month == null) return null;
      final date = _validDate(_fullYear(m[3]!), month, int.parse(m[1]!));
      return date == null ? null : DateCell(fixed: date);
    }

    if (_monthNameDayYear.firstMatch(text) case final m?) {
      final month = _monthNames[m[1]!.toLowerCase()];
      if (month == null) return null;
      final date = _validDate(int.parse(m[3]!), month, int.parse(m[2]!));
      return date == null ? null : DateCell(fixed: date);
    }

    // Month and year only (Jan-21, Sept-25, Feb/22): the 1st of the month
    if (_monthNameYear.firstMatch(text) case final m?) {
      final month = _monthNames[m[1]!.toLowerCase()];
      if (month == null) return null;
      return DateCell(fixed: DateTime(_fullYear(m[2]!), month, 1));
    }
    if (_monthYear.firstMatch(text) case final m?) {
      final date = _validDate(_fullYear(m[2]!), int.parse(m[1]!), 1);
      return date == null ? null : DateCell(fixed: date);
    }

    // Other dates written with words, e.g. "Monday, 15 January 2024".
    // Digits-only dates never get here, so their order stays the file's.
    if (!RegExp('[A-Za-z]').hasMatch(text)) return null;
    try {
      final date = _dateParser.parse(text);
      return DateCell(fixed: DateTime(date.year, date.month, date.day));
    } catch (_) {
      return null;
    }
  }

  /// Reads a whole column of date texts one consistent way. A blank or
  /// unreadable cell gives null. Day/month order comes from the column's own
  /// dates; when none can tell, day-first applies (India-first).
  ///
  /// [onUndecided] is called when every date fits both orders, so the caller
  /// can warn that day-first was assumed.
  static List<DateTime?> readColumn(
    List<String> texts, {
    int? maxYear,
    void Function()? onUndecided,
  }) {
    final reader = FlexibleDateReader(maxYear: maxYear);
    final cells = [for (final t in texts) reader.read(t)];
    final choice = chooseOrder(cells);
    if (choice.undecided) onUndecided?.call();
    final order = choice.order;
    return [for (final c in cells) c?.read(order)];
  }

  /// The order that reads [cells] best, over the whole column: the order
  /// more cells can only be read in, else the first such cell's order.
  /// [undecided] is true when every cell fits both orders (or none can tell),
  /// so the caller may ask the user; [firstEither] is the index of a cell
  /// that fits both.
  static ({DateOrder order, bool undecided, int? firstEither}) chooseOrder(
    List<DateCell?> cells,
  ) {
    var dayFirstOnly = 0;
    var monthFirstOnly = 0;
    DateOrder? firstDecided;
    int? firstEither;
    for (var i = 0; i < cells.length; i++) {
      final cell = cells[i];
      if (cell == null) continue;
      if (cell.onlyDayFirst) {
        dayFirstOnly++;
        firstDecided ??= DateOrder.dayFirst;
      } else if (cell.onlyMonthFirst) {
        monthFirstOnly++;
        firstDecided ??= DateOrder.monthFirst;
      } else if (cell.eitherOrder) {
        firstEither ??= i;
      }
    }
    if (dayFirstOnly != monthFirstOnly) {
      return (
        order: dayFirstOnly > monthFirstOnly
            ? DateOrder.dayFirst
            : DateOrder.monthFirst,
        undecided: false,
        firstEither: firstEither,
      );
    }
    if (firstDecided != null) {
      return (order: firstDecided, undecided: false, firstEither: firstEither);
    }
    return (
      order: DateOrder.dayFirst,
      undecided: firstEither != null,
      firstEither: firstEither,
    );
  }

  /// Removes what spreadsheets add around a date: a BOM, non-breaking
  /// spaces, a leading apostrophe or quote, ordinal suffixes (13th) and a
  /// full stop after the year.
  static String _clean(String text, {bool allowCompact = true}) {
    var t = text.replaceAll('\u{FEFF}', '').replaceAll('\u{00A0}', ' ').trim();
    if (t.startsWith("'") || t.startsWith('\u{2019}')) {
      t = t.substring(1).trim();
    }
    t = t.replaceAllMapped(
      RegExp(r'\b(\d{1,2})(st|nd|rd|th)\b', caseSensitive: false),
      (m) => m[1]!,
    );
    // 20261213 (no separators)
    final compact = !allowCompact
        ? null
        : RegExp(r'^(\d{4})(\d{2})(\d{2})$').firstMatch(t);
    if (compact != null) t = '${compact[1]}-${compact[2]}-${compact[3]}';
    return t;
  }
}
