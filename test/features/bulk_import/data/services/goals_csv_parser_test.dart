import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/features/bulk_import/data/services/simple_csv_parser.dart';

void main() {
  _goalDateTests();
  group('GoalsCsvParser', () {
    group('parseString - Basic Parsing', () {
      test('parses valid CSV with all required columns', () {
        const csv =
            '''Name,Type,Target Amount,Target Monthly Income,Target Date,Tracking Mode,Linked Investment IDs,Linked Types,Icon,Color
Retirement Fund,targetAmount,1000000,,,all,,,🎯,4282339765
Emergency Fund,targetAmount,50000,,,all,,,💰,4294951175''';

        final result = GoalsCsvParser.parseString(csv);

        expect(result.totalRows, 2);
        expect(result.validRows, 2);
        expect(result.hasErrors, false);
        expect(result.rows.length, 2);

        final firstRow = result.rows.first;
        expect(firstRow.name, 'Retirement Fund');
        expect(firstRow.type, 'targetAmount');
        expect(firstRow.targetAmount, 1000000);
        expect(firstRow.icon, '🎯');
      });

      test('handles missing optional columns gracefully', () {
        const csv = '''Name,Type,Target Amount
Simple Goal,targetAmount,10000''';

        final result = GoalsCsvParser.parseString(csv);

        expect(result.validRows, 1);
        expect(result.hasErrors, false);

        final row = result.rows.first;
        expect(row.trackingMode, 'all'); // Default
        expect(row.icon, '🎯'); // Default
        expect(row.linkedInvestmentNames, isEmpty);
      });

      test('returns error for empty file', () {
        const csv = '';

        final result = GoalsCsvParser.parseString(csv);

        expect(result.hasErrors, true);
        expect(result.errors, contains('Empty file'));
      });

      test('returns error for missing required columns', () {
        const csv = '''Name,Description
Goal1,A goal''';

        final result = GoalsCsvParser.parseString(csv);

        expect(result.hasErrors, true);
        expect(result.errors.first, contains('Missing required columns'));
      });
    });

    group('parseString - Row Validation', () {
      test('reports error for missing name', () {
        const csv = '''Name,Type,Target Amount
,targetAmount,10000''';

        final result = GoalsCsvParser.parseString(csv);

        expect(result.hasErrors, true);
        expect(result.errors.first, contains('Missing name'));
      });

      test('reports error for missing type', () {
        const csv = '''Name,Type,Target Amount
Test Goal,,10000''';

        final result = GoalsCsvParser.parseString(csv);

        expect(result.hasErrors, true);
        expect(result.errors.first, contains('Missing type'));
      });

      test('reports error for invalid target amount', () {
        const csv = '''Name,Type,Target Amount
Test Goal,targetAmount,invalid''';

        final result = GoalsCsvParser.parseString(csv);

        expect(result.hasErrors, true);
        expect(result.errors.first, contains('Invalid target amount'));
      });

      test('skips empty lines', () {
        const csv = '''Name,Type,Target Amount
Goal1,targetAmount,10000

Goal2,targetAmount,20000''';

        final result = GoalsCsvParser.parseString(csv);

        expect(result.validRows, 2);
      });
    });

    group('parseString - Optional Fields', () {
      test('parses target monthly income', () {
        const csv = '''Name,Type,Target Amount,Target Monthly Income
Income Goal,monthlyIncome,100000,5000''';

        final result = GoalsCsvParser.parseString(csv);

        expect(result.validRows, 1);
        expect(result.rows.first.targetMonthlyIncome, 5000);
      });

      test('parses target date in ISO format', () {
        const csv = '''Name,Type,Target Amount,Target Date
Deadline Goal,targetAmount,50000,2025-12-31''';

        final result = GoalsCsvParser.parseString(csv);

        expect(result.validRows, 1);
        expect(result.rows.first.targetDate, DateTime(2025, 12, 31));
      });

      test('parses linked investment IDs with semicolon separator', () {
        const csv = '''Name,Type,Target Amount,Linked Investment IDs
Multi-Link Goal,targetAmount,50000,inv-1;inv-2;inv-3''';

        final result = GoalsCsvParser.parseString(csv);

        expect(result.validRows, 1);
        expect(result.rows.first.linkedInvestmentNames, [
          'inv-1',
          'inv-2',
          'inv-3',
        ]);
      });

      test('parses linked types with semicolon separator', () {
        const csv = '''Name,Type,Target Amount,Linked Types
Type Goal,targetAmount,50000,stock;bond;mutualFund''';

        final result = GoalsCsvParser.parseString(csv);

        expect(result.validRows, 1);
        expect(result.rows.first.linkedTypes, ['stock', 'bond', 'mutualFund']);
      });

      test('missing Currency column gives the base currency, not USD', () {
        const csv = '''Name,Type,Target Amount
Old Export Goal,targetAmount,1000000''';

        final withBase = GoalsCsvParser.parseString(csv, baseCurrency: 'INR');
        final withoutBase = GoalsCsvParser.parseString(csv);

        expect(withBase.rows.single.currency, 'INR');
        expect(withBase.rows.single.targetAmount, 1000000.0);
        // Without a base currency the caller resolves it; never USD.
        expect(withoutBase.rows.single.currency, isNull);
      });

      test('blank Currency cell gives the base currency', () {
        const csv = '''Name,Type,Target Amount,Currency
Blank Currency Goal,targetAmount,500000,''';

        final result = GoalsCsvParser.parseString(csv, baseCurrency: 'INR');

        expect(result.rows.single.currency, 'INR');
      });

      test('explicit Currency cell is kept', () {
        const csv = '''Name,Type,Target Amount,Currency
Dollar Goal,targetAmount,50000,usd''';

        final result = GoalsCsvParser.parseString(csv, baseCurrency: 'INR');

        expect(result.rows.single.currency, 'USD');
      });

      test('handles empty linked fields', () {
        const csv =
            '''Name,Type,Target Amount,Linked Investment IDs,Linked Types
No Links,targetAmount,50000,,''';

        final result = GoalsCsvParser.parseString(csv);

        expect(result.validRows, 1);
        expect(result.rows.first.linkedInvestmentNames, isEmpty);
        expect(result.rows.first.linkedTypes, isEmpty);
      });
    });
  });
}

void _goalDateTests() {
  group('GoalsCsvParser target dates from spreadsheets', () {
    DateTime? date(String text) {
      final csv =
          'Name,Type,Target Amount,Target Date\nG,targetAmount,100,$text';
      return GoalsCsvParser.parseString(csv).rows.single.targetDate;
    }

    test('reads ISO, day-first, month names and Excel serials', () {
      expect(date('2030-04-01'), DateTime(2030, 4, 1));
      expect(date('01/04/2030'), DateTime(2030, 4, 1));
      expect(date('01-Apr-2030'), DateTime(2030, 4, 1));
      expect(date('47574'), DateTime(2030, 4, 1));
    });

    test(
      'a far-future target date is rejected in any format, not in a backup',
      () {
        for (final text in ['2999-04-01', '01-Apr-2999', '01/04/2999']) {
          final csv =
              'Name,Type,Target Amount,Target Date\nG,targetAmount,100,$text';
          final result = GoalsCsvParser.parseString(csv);
          expect(result.validRows, 0, reason: text);
          expect(result.errors.single, contains('Target date out of range'));
          expect(
            GoalsCsvParser.parseString(csv, fromBackup: true).validRows,
            1,
            reason: text,
          );
        }
      },
    );

    test('a two-digit year is in the future, not the last century', () {
      expect(date('31/12/45'), DateTime(2045, 12, 31));
    });

    test(
      'a date the column order cannot read is an error, not a silent drop',
      () {
        final result = GoalsCsvParser.parseString(
          'Name,Type,Target Amount,Target Date\n'
          'A,targetAmount,100,03/25/2030\n'
          'B,targetAmount,100,25/03/2030',
        );
        expect(result.rows.single.name, 'A');
        expect(result.errors.single, contains('Invalid target date'));
      },
    );

    test('a year before 1950 is rejected on import, 1950 is accepted', () {
      ParsedGoalsResult read(String date, {bool backup = false}) =>
          GoalsCsvParser.parseString(
            'Name,Type,Target Amount,Target Date\n'
            'G,targetAmount,100,$date',
            fromBackup: backup,
          );
      final early = read('1949-12-01');
      expect(early.validRows, 0);
      expect(early.errors.single, contains('before 1950'));
      expect(read('1950-01-01').validRows, 1);
      expect(read('1949-12-01', backup: true).validRows, 1);
    });

    test('one column is read one way: a 25/03 row makes 05/03 day-first', () {
      final result = GoalsCsvParser.parseString(
        'Name,Type,Target Amount,Target Date\n'
        'A,targetAmount,100,05/03/2030\n'
        'B,targetAmount,100,25/03/2030',
      );
      expect(result.rows[0].targetDate, DateTime(2030, 3, 5));
      expect(result.rows[1].targetDate, DateTime(2030, 3, 25));
    });
  });
}
