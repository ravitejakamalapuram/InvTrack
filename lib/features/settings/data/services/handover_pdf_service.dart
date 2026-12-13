import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/settings/domain/handover_sheet_builder.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Renders a [HandoverSheet] as a PDF. Holds no data of its own and never
/// logs or sends anything: the bytes go back to the caller.
class HandoverPdfService {
  const HandoverPdfService();

  /// Noto Sans fonts for the main Indian scripts, used as fallbacks.
  static const fallbackFontAssets = [
    'assets/fonts/noto/NotoSansDevanagari-Regular.ttf',
    'assets/fonts/noto/NotoSansBengali-Regular.ttf',
    'assets/fonts/noto/NotoSansGujarati-Regular.ttf',
    'assets/fonts/noto/NotoSansKannada-Regular.ttf',
    'assets/fonts/noto/NotoSansMalayalam-Regular.ttf',
    'assets/fonts/noto/NotoSansTamil-Regular.ttf',
    'assets/fonts/noto/NotoSansTelugu-Regular.ttf',
  ];

  /// [regularFont] and [boldFont] are TrueType fonts with the rupee sign
  /// (the app's Inter files); the built-in PDF fonts cannot draw it.
  /// [fallbackFonts] draw what Inter cannot, such as names in Indian
  /// scripts ([HandoverPdfService.fallbackFontAssets]). The pdf package does
  /// not shape complex scripts, so some conjuncts print as separate letters.
  Future<Uint8List> build(
    HandoverSheet sheet,
    AppLocalizations l10n, {
    required ByteData regularFont,
    required ByteData boldFont,
    List<ByteData> fallbackFonts = const [],
    String locale = 'en',
  }) async {
    final regular = pw.Font.ttf(regularFont);
    final bold = pw.Font.ttf(boldFont);
    final doc = pw.Document(
      title: l10n.handoverPdfTitle,
      creator: 'InvTrack',
      theme: pw.ThemeData.withFont(
        base: regular,
        bold: bold,
        fontFallback: [for (final f in fallbackFonts) pw.Font.ttf(f)],
      ),
    );
    final dateFormat = DateFormat.yMMMd(locale);
    String date(DateTime d) => dateFormat.format(d);

    final holdings = sheet.holdings;
    final nextMaturity = holdings
        .map((h) => h.maturityDate)
        .whereType<DateTime>()
        .where((d) => !d.isBefore(sheet.generatedOn))
        .fold<DateTime?>(null, (a, d) => a == null || d.isBefore(a) ? d : a);

    doc.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.fromLTRB(32, 32, 32, 40),
        ),
        footer: (ctx) => pw.Container(
          padding: const pw.EdgeInsets.only(top: 6),
          decoration: const pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: _line, width: 0.5)),
          ),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Text(
                  l10n.handoverPdfFooter,
                  style: const pw.TextStyle(fontSize: 7.5, color: _muted),
                ),
              ),
              pw.SizedBox(width: 12),
              pw.Text(
                '${ctx.pageNumber} / ${ctx.pagesCount}',
                style: const pw.TextStyle(fontSize: 8, color: _muted),
              ),
            ],
          ),
        ),
        build: (context) => [
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.fromLTRB(20, 18, 20, 18),
            decoration: const pw.BoxDecoration(
              color: _brand,
              borderRadius: pw.BorderRadius.all(pw.Radius.circular(10)),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  l10n.handoverPdfTitle,
                  style: pw.TextStyle(
                    font: bold,
                    fontSize: 24,
                    color: PdfColors.white,
                  ),
                ),
                pw.SizedBox(height: 3),
                pw.Text(
                  l10n.handoverPdfSubtitle,
                  style: const pw.TextStyle(
                    fontSize: 12,
                    color: PdfColor.fromInt(0xFFDAD6FA),
                  ),
                ),
                pw.SizedBox(height: 8),
                pw.Text(
                  l10n.handoverPdfGeneratedOn(date(sheet.generatedOn)),
                  style: const pw.TextStyle(
                    fontSize: 9,
                    color: PdfColor.fromInt(0xFFDAD6FA),
                  ),
                ),
                pw.Text(
                  l10n.handoverPdfStale,
                  style: const pw.TextStyle(
                    fontSize: 8.5,
                    color: PdfColor.fromInt(0xFFDAD6FA),
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 12),
          pw.Row(
            children: [
              _stat(l10n.handoverPdfStatHoldings, '${holdings.length}', bold),
              pw.SizedBox(width: 8),
              _stat(
                l10n.handoverPdfStatPlatforms,
                '${sheet.groups.length}',
                bold,
              ),
              pw.SizedBox(width: 8),
              _stat(
                l10n.handoverPdfStatNextMaturity,
                nextMaturity == null ? '—' : date(nextMaturity),
                bold,
              ),
            ],
          ),
          if (!sheet.includesAmounts) ...[
            pw.SizedBox(height: 8),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(8),
              decoration: const pw.BoxDecoration(
                color: _soft,
                borderRadius: pw.BorderRadius.all(pw.Radius.circular(6)),
              ),
              child: pw.Text(
                l10n.handoverPdfAmountsLeftOut,
                style: const pw.TextStyle(fontSize: 9, color: _muted),
              ),
            ),
          ],
          pw.SizedBox(height: 14),
          _box(
            l10n.handoverPdfFirstTitle,
            bold,
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                for (final (i, step) in [
                  l10n.handoverPdfFirst1,
                  l10n.handoverPdfFirst2,
                  l10n.handoverPdfFirst3,
                  l10n.handoverPdfFirst4,
                  l10n.handoverPdfFirst5,
                ].indexed)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 3),
                    child: pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.SizedBox(
                          width: 14,
                          child: pw.Text(
                            '${i + 1}.',
                            style: pw.TextStyle(font: bold, fontSize: 9.5),
                          ),
                        ),
                        pw.Expanded(
                          child: pw.Text(
                            step,
                            style: const pw.TextStyle(
                              fontSize: 9.5,
                              color: _ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (sheet.datesToActOn.isNotEmpty) ...[
            pw.SizedBox(height: 10),
            _box(
              l10n.handoverPdfDatesTitle,
              bold,
              pw.Column(
                children: [
                  for (final h in sheet.datesToActOn)
                    pw.Padding(
                      padding: const pw.EdgeInsets.only(bottom: 3),
                      child: pw.Row(
                        children: [
                          pw.SizedBox(
                            width: 78,
                            child: pw.Text(
                              date(h.maturityDate!),
                              style: pw.TextStyle(font: bold, fontSize: 9.5),
                            ),
                          ),
                          pw.Expanded(
                            child: pw.Text(
                              '${h.name}'
                              '${h.platform == null ? '' : ' · ${h.platform}'}'
                              '${h.maturityDate!.isBefore(sheet.generatedOn) ? ' · ${l10n.handoverPdfOverdue}' : ''}'
                              '${h.autoRenews ? ' · ${l10n.handoverPdfAutoRenews}' : ''}',
                              style: const pw.TextStyle(
                                fontSize: 9.5,
                                color: _ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
          pw.SizedBox(height: 16),
          for (final group in sheet.groups) ...[
            pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 6),
              padding: const pw.EdgeInsets.only(left: 8),
              decoration: const pw.BoxDecoration(
                border: pw.Border(left: pw.BorderSide(color: _brand, width: 3)),
              ),
              child: pw.Text(
                group.platform ?? l10n.handoverPdfNoPlatform,
                style: pw.TextStyle(font: bold, fontSize: 13, color: _ink),
              ),
            ),
            for (final h in group.holdings)
              _holding(h, l10n, sheet.includesAmounts, bold, date),
            pw.SizedBox(height: 8),
          ],
          if (sheet.claimTypes.isNotEmpty) ...[
            pw.SizedBox(height: 6),
            _box(
              l10n.handoverPdfClaimTitle,
              bold,
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  for (final t in sheet.claimTypes)
                    if (claimGuidance(t, l10n) case final text?)
                      pw.Padding(
                        padding: const pw.EdgeInsets.only(bottom: 4),
                        child: pw.Text(
                          text,
                          style: const pw.TextStyle(fontSize: 9.5, color: _ink),
                        ),
                      ),
                  pw.SizedBox(height: 2),
                  pw.Text(
                    l10n.handoverPdfClaimFooter,
                    style: const pw.TextStyle(fontSize: 8, color: _muted),
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 10),
          ],
          if (sheet.closedCount > 0)
            pw.Text(
              l10n.handoverPdfClosedLeftOut(sheet.closedCount),
              style: const pw.TextStyle(fontSize: 9, color: _muted),
            ),
          if (sheet.familyNote != null) ...[
            pw.SizedBox(height: 14),
            pw.Container(
              width: double.infinity,
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: _soft,
                border: pw.Border.all(color: _line, width: 0.5),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
              ),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    l10n.handoverPdfNotesHeading,
                    style: pw.TextStyle(font: bold, fontSize: 12, color: _ink),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    sheet.familyNote!,
                    style: const pw.TextStyle(fontSize: 10.5, color: _ink),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
    return doc.save();
  }

  static const _brand = PdfColor.fromInt(0xFF5B4CDB);
  static const _ink = PdfColor.fromInt(0xFF1C1917);
  static const _muted = PdfColor.fromInt(0xFF57534E);
  static const _line = PdfColor.fromInt(0xFFE7E5E4);
  static const _soft = PdfColor.fromInt(0xFFF5F4FB);

  pw.Widget _box(String title, pw.Font bold, pw.Widget child) => pw.Container(
    width: double.infinity,
    padding: const pw.EdgeInsets.all(12),
    decoration: pw.BoxDecoration(
      color: _soft,
      border: pw.Border.all(color: _line, width: 0.5),
      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          title,
          style: pw.TextStyle(font: bold, fontSize: 12, color: _ink),
        ),
        pw.SizedBox(height: 5),
        child,
      ],
    ),
  );

  pw.Widget _detail(String label, String value, pw.Font bold) => pw.RichText(
    text: pw.TextSpan(
      children: [
        pw.TextSpan(
          text: '$label: ',
          style: const pw.TextStyle(fontSize: 8.5, color: _muted),
        ),
        pw.TextSpan(
          text: value,
          style: pw.TextStyle(font: bold, fontSize: 9, color: _ink),
        ),
      ],
    ),
  );

  /// Claim guidance for [type], or null for a type that has none.
  static String? claimGuidance(InvestmentType type, AppLocalizations l10n) =>
      switch (type) {
        InvestmentType.p2pLending => l10n.handoverClaimP2pLending,
        InvestmentType.fixedDeposit => l10n.handoverClaimFixedDeposit,
        InvestmentType.bonds => l10n.handoverClaimBonds,
        InvestmentType.realEstate => l10n.handoverClaimRealEstate,
        InvestmentType.privateEquity => l10n.handoverClaimPrivateEquity,
        InvestmentType.angelInvesting => l10n.handoverClaimAngelInvesting,
        InvestmentType.chitFunds => l10n.handoverClaimChitFunds,
        InvestmentType.gold => l10n.handoverClaimGold,
        InvestmentType.crypto => l10n.handoverClaimCrypto,
        InvestmentType.mutualFunds => l10n.handoverClaimMutualFunds,
        InvestmentType.stocks => l10n.handoverClaimStocks,
        InvestmentType.invoiceDiscounting =>
          l10n.handoverClaimInvoiceDiscounting,
        InvestmentType.financing => l10n.handoverClaimFinancing,
        InvestmentType.other => null,
      };

  pw.Widget _stat(String label, String value, pw.Font bold) => pw.Expanded(
    child: pw.Container(
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        color: _soft,
        border: pw.Border.all(color: _line, width: 0.5),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(label, style: const pw.TextStyle(fontSize: 8, color: _muted)),
          pw.SizedBox(height: 2),
          pw.Text(
            value,
            style: pw.TextStyle(font: bold, fontSize: 14, color: _ink),
          ),
        ],
      ),
    ),
  );

  pw.Widget _field(
    String label,
    String value,
    pw.Font bold, {
    bool dim = false,
  }) => pw.Expanded(
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(label, style: const pw.TextStyle(fontSize: 7.5, color: _muted)),
        pw.SizedBox(height: 1),
        pw.Text(
          value,
          style: pw.TextStyle(
            font: dim ? null : bold,
            fontSize: 10,
            color: dim ? _muted : _ink,
          ),
        ),
      ],
    ),
  );

  pw.Widget _holding(
    HandoverHolding h,
    AppLocalizations l10n,
    bool includeAmounts,
    pw.Font bold,
    String Function(DateTime) date,
  ) {
    final symbol = getCurrencySymbol(h.currency);
    final numberLocale = getCurrencyLocale(h.currency);
    String money(double v) =>
        formatCurrency(v, symbol, numberLocale, decimalDigits: 2);
    final value = h.currentValue == null
        ? l10n.handoverPdfAwaitingValue
        : '${money(h.currentValue!)}'
              '${h.valueIsEstimate ? ' (${l10n.handoverPdfEstimate})' : ''}';
    return pw.Container(
      margin: const pw.EdgeInsets.only(bottom: 6),
      padding: const pw.EdgeInsets.all(10),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: _line, width: 0.7),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Text(
                  h.name,
                  style: pw.TextStyle(font: bold, fontSize: 11.5, color: _ink),
                ),
              ),
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 2,
                ),
                decoration: const pw.BoxDecoration(
                  color: _soft,
                  borderRadius: pw.BorderRadius.all(pw.Radius.circular(8)),
                ),
                child: pw.Text(
                  h.typeLabel,
                  style: const pw.TextStyle(fontSize: 8, color: _brand),
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 8),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              _field(
                l10n.handoverPdfMatures,
                h.maturityDate == null
                    ? l10n.handoverPdfNoMaturity
                    : date(h.maturityDate!),
                bold,
                dim: h.maturityDate == null,
              ),
              if (includeAmounts && h.invested != null)
                _field(l10n.handoverPdfInvested, money(h.invested!), bold),
              if (includeAmounts)
                _field(
                  l10n.handoverPdfValue,
                  value,
                  bold,
                  dim: h.currentValue == null,
                ),
            ],
          ),
          if (includeAmounts && h.valueDate != null)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 3),
              child: pw.Text(
                l10n.handoverPdfAsOf(date(h.valueDate!)),
                style: const pw.TextStyle(fontSize: 7.5, color: _muted),
              ),
            ),
          if (h.details case final d?)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 6),
              child: pw.Wrap(
                spacing: 14,
                runSpacing: 4,
                children: [
                  if (d.nominee != null)
                    _detail(l10n.handoverPdfNominee, d.nominee!, bold),
                  if (d.accountLast4 != null)
                    _detail(
                      l10n.handoverPdfAccount,
                      l10n.handoverPdfAccountEnding(d.accountLast4!),
                      bold,
                    ),
                  if (d.papersLocation != null)
                    _detail(l10n.handoverPdfPapers, d.papersLocation!, bold),
                  if (d.contact != null)
                    _detail(l10n.handoverPdfContact, d.contact!, bold),
                ],
              ),
            ),
          if (h.autoRenews)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 4),
              child: pw.Text(
                l10n.handoverPdfAutoRenews,
                style: pw.TextStyle(font: bold, fontSize: 8.5, color: _brand),
              ),
            ),
          if (h.notes != null)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 6),
              child: pw.Text(
                h.notes!,
                style: const pw.TextStyle(fontSize: 9, color: _muted),
              ),
            ),
        ],
      ),
    );
  }
}
