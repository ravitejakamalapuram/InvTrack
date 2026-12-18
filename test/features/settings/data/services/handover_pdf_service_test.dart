import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:inv_tracker/features/investment/domain/entities/handover_details.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/settings/data/services/handover_pdf_service.dart';
import 'package:inv_tracker/features/settings/domain/handover_sheet_builder.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';
import 'package:pdf/pdf.dart' show TtfParser;
import 'package:pdf/widgets.dart' as pw;

/// Every text in [w] and its descendants, one string per text widget.
Iterable<String> _texts(pw.Widget w) sync* {
  if (w is pw.RichText) {
    yield _spanText(w.text);
  } else if (w is pw.SingleChildWidget) {
    if (w.child != null) yield* _texts(w.child!);
  } else if (w is pw.MultiChildWidget) {
    for (final c in w.children) {
      yield* _texts(c);
    }
  } else if (w is pw.Container) {
    if (w.child != null) yield* _texts(w.child!);
  } else if (w is pw.SizedBox) {
    if (w.child != null) yield* _texts(w.child!);
  }
}

String _spanText(pw.InlineSpan span) => switch (span) {
  pw.TextSpan(:final text, :final children) =>
    '${text ?? ''}${children?.map(_spanText).join() ?? ''}',
  _ => '',
};

ByteData _font(String name) {
  final bytes = File('assets/fonts/$name').readAsBytesSync();
  return ByteData.sublistView(Uint8List.fromList(bytes));
}

HandoverSheet _sheet({required bool amounts, bool claims = false}) =>
    HandoverSheet(
      generatedOn: DateTime(2026, 12, 13),
      includesAmounts: amounts,
      closedCount: 2,
      familyNote: 'Call Meera on 98765 43210',
      claimTypes: claims ? const [InvestmentType.fixedDeposit] : const [],
      groups: [
        HandoverGroup(
          platform: 'HDFC Bank',
          holdings: [
            HandoverHolding(
              name: 'Tax saver FD',
              typeLabel: 'Fixed Deposit',
              currency: 'INR',
              maturityDate: DateTime(2027, 3, 1),
              autoRenews: true,
              details: const HandoverDetails(
                nominee: 'Meera',
                accountLast4: '9012',
                papersLocation: 'Blue file',
                contact: 'Branch manager',
              ),
              invested: amounts ? 150000.5 : null,
              currentValue: amounts ? 161234.25 : null,
              valueDate: amounts ? DateTime(2026, 12, 1) : null,
            ),
          ],
        ),
        const HandoverGroup(
          platform: null,
          holdings: [
            HandoverHolding(
              name: 'Chit fund',
              typeLabel: 'Chit Fund',
              currency: 'INR',
            ),
          ],
        ),
      ],
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => initializeDateFormatting('en'));

  /// Builds the PDF (so it must render) and returns the text of its body,
  /// read from the widgets: no PDF tools are needed on the machine.
  Future<String> render(HandoverSheet sheet) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    const service = HandoverPdfService();
    final bytes = await service.build(
      sheet,
      l10n,
      regularFont: _font('Inter-Regular.ttf'),
      boldFont: _font('Inter-SemiBold.ttf'),
    );
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    final bold = pw.Font.ttf(_font('Inter-SemiBold.ttf'));
    return service.content(sheet, l10n, bold: bold).expand(_texts).join('\n');
  }

  test(
    'lists platforms, holdings, maturity, amounts and the family note',
    () async {
      final text = await render(_sheet(amounts: true));
      expect(text, contains('Family handover sheet'));
      expect(text, contains('HDFC Bank'));
      expect(text, contains('Platform not recorded'));
      expect(text, contains('Tax saver FD'));
      expect(text, contains('Matures'));
      expect(text, contains('Mar 1, 2027'));
      expect(text, contains('Next maturity'));
      expect(text, contains('₹1,50,000.50 INR'));
      expect(text, contains('₹1,61,234.25 INR'));
      expect(text, contains('Awaiting current value'));
      expect(text, contains('No maturity date'));
      expect(text, contains('2 closed investments are not listed.'));
      expect(text, contains('Call Meera on 98765 43210'));
      expect(text, contains('What to do first'));
      expect(text, contains('death certificate'));
      expect(text, contains('Dates to act on'));
      expect(text, contains('Renews by itself at maturity'));
      expect(text, contains('more than 6 months old'));
    },
  );

  test('a long list of dates and a long note run on to more pages', () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final sheet = HandoverSheet(
      generatedOn: DateTime(2026, 12, 13),
      includesAmounts: false,
      closedCount: 0,
      familyNote: List.generate(100, (i) => 'Line $i').join('\n'),
      claimTypes: const [],
      groups: [
        HandoverGroup(
          platform: 'Bank',
          holdings: [
            for (var i = 0; i < 100; i++)
              HandoverHolding(
                name: 'FD $i',
                typeLabel: 'Fixed Deposit',
                currency: 'INR',
                maturityDate: DateTime(2027, 1, 1).add(Duration(days: i)),
              ),
          ],
        ),
      ],
    );
    // Before, the dates box and the note were each one unbreakable block
    // taller than a page, and MultiPage threw.
    final bytes = await const HandoverPdfService().build(
      sheet,
      l10n,
      regularFont: _font('Inter-Regular.ttf'),
      boldFont: _font('Inter-SemiBold.ttf'),
    );
    final pages = RegExp(
      r'/Type\s*/Page\b',
    ).allMatches(String.fromCharCodes(bytes)).length;
    expect(pages, greaterThan(2));
  });

  test(
    'amounts carry the currency code: ¥ alone could be JPY or CNY',
    () async {
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      final bold = pw.Font.ttf(_font('Inter-SemiBold.ttf'));
      final sheet = HandoverSheet(
        generatedOn: DateTime(2026, 12, 13),
        includesAmounts: true,
        closedCount: 0,
        claimTypes: const [],
        groups: const [
          HandoverGroup(
            platform: null,
            holdings: [
              HandoverHolding(
                name: 'Yen deposit',
                typeLabel: 'Fixed Deposit',
                currency: 'JPY',
                invested: 1000,
              ),
            ],
          ),
        ],
      );
      final text = const HandoverPdfService()
          .content(sheet, l10n, bold: bold)
          .expand(_texts)
          .join('\n');
      expect(text, contains('JPY'));
    },
  );

  test('without amounts the PDF carries no money figures', () async {
    final text = await render(_sheet(amounts: false));
    expect(text, contains('Amounts are left out of this sheet.'));
    expect(text, contains('Tax saver FD'));
    expect(text, isNot(contains('₹')));
    expect(text, isNot(contains('Invested')));
    expect(text, contains('What to do first'));
    expect(text, isNot(contains('Awaiting current value')));
  });

  test('prints handover details and, when asked, claim guidance', () async {
    final without = await render(_sheet(amounts: true));
    expect(without, contains('Nominee: Meera'));
    expect(without, contains('ending 9012'));
    expect(without, contains('Papers: Blue file'));
    expect(without, contains('Contact: Branch manager'));
    expect(without, isNot(contains('How to claim each type')));

    final withClaims = await render(_sheet(amounts: true, claims: true));
    expect(withClaims, contains('How to claim each type'));
    expect(withClaims, contains('Fixed deposits: the bank pays'));
  });

  test('every investment type but Other has claim guidance', () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    for (final t in InvestmentType.values) {
      final text = HandoverPdfService.claimGuidance(t, l10n);
      expect(text == null, t == InvestmentType.other, reason: t.name);
    }
  });

  test(
    'each fallback font draws its script, and names reach the page',
    () async {
      const samples = {
        'Devanagari': 'मीरा',
        'Bengali': 'বাংলা',
        'Gujarati': 'ગુજરાત',
        'Kannada': 'ಕನ್ನಡ',
        'Malayalam': 'മലയാളം',
        'Tamil': 'தமிழ்',
        'Telugu': 'తెలుగు',
      };
      for (final MapEntry(key: script, value: word) in samples.entries) {
        final asset = HandoverPdfService.fallbackFontAssets.singleWhere(
          (a) => a.contains('NotoSans$script'),
        );
        final cmap = TtfParser(
          ByteData.sublistView(File(asset).readAsBytesSync()),
        ).charToGlyphIndexMap;
        for (final rune in word.runes) {
          expect(
            cmap[rune],
            isNotNull,
            reason: '$script lacks U+${rune.toRadixString(16)}',
          );
        }
      }
      // Inter itself has none of them, so the fallbacks are what draws them.
      final inter = TtfParser(_font('Inter-Regular.ttf')).charToGlyphIndexMap;
      expect(inter['म'.runes.single], isNull);

      final sheet = HandoverSheet(
        generatedOn: DateTime(2026, 12, 13),
        includesAmounts: false,
        closedCount: 0,
        groups: [
          HandoverGroup(
            platform: null,
            holdings: [
              for (final n in samples.values)
                HandoverHolding(name: n, typeLabel: 'FD', currency: 'INR'),
            ],
          ),
        ],
      );
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      final bytes = await const HandoverPdfService().build(
        sheet,
        l10n,
        regularFont: _font('Inter-Regular.ttf'),
        boldFont: _font('Inter-SemiBold.ttf'),
        fallbackFonts: [
          for (final a in HandoverPdfService.fallbackFontAssets)
            ByteData.sublistView(File(a).readAsBytesSync()),
        ],
      );
      expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
      // Each Noto font is embedded, so build() really draws with the
      // fallbacks.
      final raw = String.fromCharCodes(bytes);
      for (final script in samples.keys) {
        expect(raw, contains('NotoSans$script'), reason: script);
      }
      expect(await render(sheet), contains('मीरा'));
    },
  );

  test('every fallback font asset is bundled', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('- assets/fonts/noto/'));
    for (final a in HandoverPdfService.fallbackFontAssets) {
      expect(File(a).existsSync(), isTrue, reason: a);
    }
  });
}
