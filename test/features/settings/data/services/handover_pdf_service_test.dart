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

  Future<String> render(HandoverSheet sheet) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final bytes = await const HandoverPdfService().build(
      sheet,
      l10n,
      regularFont: _font('Inter-Regular.ttf'),
      boldFont: _font('Inter-SemiBold.ttf'),
    );
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    final dir = Directory.systemTemp.createTempSync('handover_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final pdf = File('${dir.path}/h.pdf')..writeAsBytesSync(bytes);
    return Process.runSync('pdftotext', ['-layout', pdf.path, '-']).stdout
        as String;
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
      expect(text, contains('₹1,50,000.50'));
      expect(text, contains('₹1,61,234.25'));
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
    'names in Indian scripts print with the bundled fallback fonts',
    () async {
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      const names = [
        'मीरा',
        'தமிழ்',
        'বাংলা',
        'ગુજરાત',
        'ಕನ್ನಡ',
        'മല',
        'తెలుగు',
      ];
      final sheet = HandoverSheet(
        generatedOn: DateTime(2026, 12, 13),
        includesAmounts: false,
        closedCount: 0,
        groups: [
          HandoverGroup(
            platform: null,
            holdings: [
              for (final n in names)
                HandoverHolding(name: n, typeLabel: 'FD', currency: 'INR'),
            ],
          ),
        ],
      );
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
      final dir = Directory.systemTemp.createTempSync('handover_');
      addTearDown(() => dir.deleteSync(recursive: true));
      final pdf = File('${dir.path}/h.pdf')..writeAsBytesSync(bytes);
      final fonts = Process.runSync('pdffonts', [pdf.path]).stdout as String;
      for (final script in [
        'Devanagari',
        'Tamil',
        'Bengali',
        'Gujarati',
        'Kannada',
        'Malayalam',
        'Telugu',
      ]) {
        expect(fonts, contains('NotoSans$script'), reason: script);
      }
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
