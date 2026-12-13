import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/utils/flexible_date_reader.dart';

void main() {
  final reader = FlexibleDateReader();
  DateTime? one(String s) => reader.read(s)?.fixed;

  group('dates a spreadsheet may leave behind', () {
    final dec13 = DateTime(2026, 12, 13);
    final cases = <String, DateTime>{
      '2026-12-13': dec13,
      '2026/12/13': dec13,
      '2026.12.13': dec13,
      '20261213': dec13,
      '2026-12-13T00:00:00.000': dec13,
      '2026-12-13 00:00:00': dec13,
      '13/12/2026': dec13, // only day-first fits
      '12/13/2026': dec13, // only month-first fits
      '13-12-2026': dec13,
      '13.12.2026': dec13,
      '13/12/26': dec13,
      '13/12/2026 14:30': dec13,
      '13-Dec-2026': dec13,
      '13-Dec-26': dec13,
      '13 Dec 2026': dec13,
      '13 December 2026': dec13,
      '13th December 2026': dec13,
      'Dec 13, 2026': dec13,
      'December 13, 2026': dec13,
      "'2026-12-13": dec13,
      '  13-Dec-2026  ': dec13,
      ' 13-Dec-2026': dec13,
      '﻿2026-12-13': dec13,
      '46104': DateTime(2026, 3, 23), // Excel serial
      '46104.75': DateTime(2026, 3, 23), // serial with a time of day
    };
    cases.forEach((text, expected) {
      test('"$text" reads as $expected', () {
        final cell = reader.read(text);
        expect(cell, isNotNull);
        expect(cell!.fixed ?? cell.dayFirst ?? cell.monthFirst, expected);
      });
    });
  });

  test('Excel serial 46104 is 23 March 2026', () {
    expect(one('46104'), DateTime(2026, 3, 23));
  });

  test('not dates give null', () {
    for (final s in ['', 'abc', '32/13/2026', '31/02/2026', '1234']) {
      expect(reader.read(s), isNull, reason: s);
    }
  });

  group('readColumn settles day/month from the whole column', () {
    test('one day over 12 makes the column day-first', () {
      final out = FlexibleDateReader.readColumn(['05/03/2026', '25/03/2026']);
      expect(out, [DateTime(2026, 3, 5), DateTime(2026, 3, 25)]);
    });
    test('one month-first-only cell makes the column month-first', () {
      final out = FlexibleDateReader.readColumn(['05/03/2026', '03/25/2026']);
      expect(out, [DateTime(2026, 5, 3), DateTime(2026, 3, 25)]);
    });
    test('nothing to settle it reads day-first', () {
      final out = FlexibleDateReader.readColumn(['05/03/2026']);
      expect(out, [DateTime(2026, 3, 5)]);
    });
    test('onUndecided fires only when every date fits both orders', () {
      var calls = 0;
      FlexibleDateReader.readColumn([
        '01/02/2026',
        '03/04/2026',
      ], onUndecided: () => calls++);
      expect(calls, 1);
      FlexibleDateReader.readColumn([
        '01/02/2026',
        '25/04/2026',
      ], onUndecided: () => calls++);
      expect(calls, 1);
    });
    test('blank and bad cells stay null', () {
      expect(FlexibleDateReader.readColumn(['', 'x', '2026-01-02']), [
        null,
        null,
        DateTime(2026, 1, 2),
      ]);
    });
  });
}
