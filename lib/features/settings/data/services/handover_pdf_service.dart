import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/settings/domain/handover_sheet_builder.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Renders a [HandoverSheet] as a PDF. Holds no data of its own and never
/// logs or sends anything: the bytes go back to the caller.
class HandoverPdfService {
  const HandoverPdfService();

  /// [regularFont] and [boldFont] are TrueType fonts with the rupee sign
  /// (the app's Inter files); the built-in PDF fonts cannot draw it.
  Future<Uint8List> build(
    HandoverSheet sheet,
    AppLocalizations l10n, {
    required ByteData regularFont,
    required ByteData boldFont,
    String locale = 'en',
  }) async {
    final regular = pw.Font.ttf(regularFont);
    final bold = pw.Font.ttf(boldFont);
    final doc = pw.Document(
      title: l10n.handoverPdfTitle,
      creator: 'InvTrack',
      theme: pw.ThemeData.withFont(base: regular, bold: bold),
    );
    final dateFormat = DateFormat.yMMMd(locale);
    String date(DateTime d) => dateFormat.format(d);

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        footer: (_) => pw.Text(
          l10n.handoverPdfFooter,
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
        ),
        build: (context) => [
          pw.Text(
            l10n.handoverPdfTitle,
            style: pw.TextStyle(font: bold, fontSize: 22),
          ),
          pw.Text(
            l10n.handoverPdfSubtitle,
            style: const pw.TextStyle(fontSize: 12, color: PdfColors.grey800),
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            l10n.handoverPdfGeneratedOn(date(sheet.generatedOn)),
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
          ),
          if (!sheet.includesAmounts)
            pw.Text(
              l10n.handoverPdfAmountsLeftOut,
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
            ),
          pw.SizedBox(height: 14),
          for (final group in sheet.groups) ...[
            pw.Text(
              group.platform ?? l10n.handoverPdfNoPlatform,
              style: pw.TextStyle(font: bold, fontSize: 14),
            ),
            pw.Divider(thickness: 0.5),
            for (final h in group.holdings)
              _holding(h, l10n, sheet.includesAmounts, bold, date),
            pw.SizedBox(height: 10),
          ],
          if (sheet.closedCount > 0)
            pw.Text(
              l10n.handoverPdfClosedLeftOut(sheet.closedCount),
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
            ),
          if (sheet.familyNote != null) ...[
            pw.SizedBox(height: 12),
            pw.Text(
              l10n.handoverPdfNotesHeading,
              style: pw.TextStyle(font: bold, fontSize: 14),
            ),
            pw.Divider(thickness: 0.5),
            pw.Text(sheet.familyNote!, style: const pw.TextStyle(fontSize: 11)),
          ],
        ],
      ),
    );
    return doc.save();
  }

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

    final lines = <String>[
      h.maturityDate == null
          ? l10n.handoverPdfNoMaturity
          : '${l10n.handoverPdfMatures}: ${date(h.maturityDate!)}',
      if (includeAmounts && h.invested != null)
        '${l10n.handoverPdfInvested}: ${money(h.invested!)}',
      if (includeAmounts)
        h.currentValue == null
            ? '${l10n.handoverPdfValue}: ${l10n.handoverPdfAwaitingValue}'
            : '${l10n.handoverPdfValue}: ${money(h.currentValue!)}'
                  '${h.valueIsEstimate ? ' (${l10n.handoverPdfEstimate})' : ''}'
                  '${h.valueDate == null ? '' : ', ${l10n.handoverPdfAsOf(date(h.valueDate!))}'}',
      if (h.notes != null) h.notes!,
    ];
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 5),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            '${h.name}  ·  ${h.typeLabel}',
            style: pw.TextStyle(font: bold, fontSize: 11),
          ),
          for (final line in lines)
            pw.Text(line, style: const pw.TextStyle(fontSize: 10)),
        ],
      ),
    );
  }
}
