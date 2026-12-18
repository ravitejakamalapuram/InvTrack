import 'dart:ui' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/calculations/xirr_solver.dart';
import 'package:inv_tracker/core/growth/app_share_links.dart';
import 'package:inv_tracker/core/growth/app_share_message.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_stats.dart';
import 'package:inv_tracker/features/investment/presentation/utils/return_display.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

// Demo figures only. Paid out, held two years: an annualised XIRR of 9.4%.
final _paidOut = InvestmentStats(
  totalInvested: 123456,
  totalReturned: 145000,
  netCashFlow: 21544,
  absoluteReturn: 17.45,
  moic: 1.1745,
  xirr: 0.094,
  cashFlowCount: 2,
  firstCashFlowDate: DateTime(2024, 10, 1),
  lastCashFlowDate: DateTime(2026, 10, 1),
);

final _awaiting = InvestmentStats(
  totalInvested: 123456,
  totalReturned: 0,
  netCashFlow: -123456,
  absoluteReturn: -100,
  moic: 0,
  xirr: null,
  xirrMethod: XirrMethod.undefined,
  cashFlowCount: 1,
  firstCashFlowDate: DateTime(2026, 9, 1),
  lastCashFlowDate: DateTime(2026, 9, 1),
);

void main() {
  late AppLocalizations l10n;
  setUpAll(() async {
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });

  test('without a figure the text is the intro and a tagged link only', () {
    final text = AppShareMessage.build(l10n, channel: ShareChannel.whatsapp);
    final lines = text.split('\n');
    expect(lines, hasLength(2));
    expect(lines.first, l10n.shareMessageIntro);
    final link = Uri.parse(lines.last);
    expect(
      Uri.splitQueryString(link.queryParameters['referrer']!)['utm_medium'],
      'whatsapp',
    );
  });

  test('an annualised XIRR adds one percentage line and no amount', () {
    final display = ReturnDisplay.resolve(stats: _paidOut, openStats: null);
    expect(AppShareMessage.canShareXirr(display), isTrue);
    final text = AppShareMessage.build(
      l10n,
      channel: ShareChannel.shareSheet,
      xirr: display,
    );
    expect(text, contains('My XIRR: +9.4%'));
    // Never an amount: none of the stats' money figures appear.
    for (final amount in ['123456', '123,456', '145000', '145,000', '21544']) {
      expect(text, isNot(contains(amount)));
    }
    expect(
      Uri.splitQueryString(
        Uri.parse(text.split('\n').last).queryParameters['referrer']!,
      )['utm_medium'],
      'share_sheet',
    );
  });

  test('a figure still awaiting a value is never shareable', () {
    final display = ReturnDisplay.resolve(
      stats: _awaiting,
      openStats: _awaiting,
    );
    expect(display.isAwaitingValue, isTrue);
    expect(AppShareMessage.canShareXirr(display), isFalse);
    final text = AppShareMessage.build(
      l10n,
      channel: ShareChannel.whatsapp,
      xirr: display,
    );
    expect(text, isNot(contains('XIRR')));
    expect(text, isNot(contains('—')));
    expect(AppShareMessage.canShareXirr(null), isFalse);
  });
}
