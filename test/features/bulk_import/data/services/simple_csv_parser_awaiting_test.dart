// The Awaiting Confirmation column of a backup (#1311): a payment the user has
// not yet confirmed stays unconfirmed after a restore. Anything but a clear
// "Yes" reads as confirmed, so a hand-made file never hides money.

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/features/bulk_import/data/services/simple_csv_parser.dart';

ParsedCashFlowRow _row(
  String cell, {
  bool column = true,
  String type = 'INCOME',
  String date = '2026-11-03',
}) {
  final csv = column
      ? 'Date,Investment Name,Type,Amount,Currency,Notes,Awaiting Confirmation\n'
            '$date,FD,$type,500,INR,,$cell\n'
      : 'Date,Investment Name,Type,Amount,Currency,Notes\n'
            '$date,FD,$type,500,INR,\n';
  return SimpleCsvParser.parse(
    Uint8List.fromList(utf8.encode(csv)),
    baseCurrency: 'INR',
    fromBackup: true,
  ).rows.single;
}

void main() {
  test('Yes means awaiting confirmation', () {
    expect(_row('Yes').awaitingConfirmation, isTrue);
    expect(_row('yes').awaitingConfirmation, isTrue);
  });

  test('blank, other text or no column means confirmed', () {
    expect(_row('').awaitingConfirmation, isFalse);
    expect(_row('No').awaitingConfirmation, isFalse);
    expect(_row('maybe').awaitingConfirmation, isFalse);
    expect(_row('', column: false).awaitingConfirmation, isFalse);
  });

  String inDays(int n) {
    final d = DateTime.now().add(Duration(days: n));
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  test('a future-dated inflow waits even when the file has no column', () {
    expect(
      _row('', column: false, date: inDays(10)).awaitingConfirmation,
      isTrue,
    );
    expect(_row('', date: inDays(10)).awaitingConfirmation, isTrue);
  });

  test('money going out never waits, whatever the file says', () {
    expect(
      _row('Yes', type: 'INVEST', date: inDays(10)).awaitingConfirmation,
      isFalse,
    );
    expect(_row('Yes', type: 'FEE').awaitingConfirmation, isFalse);
  });
}
