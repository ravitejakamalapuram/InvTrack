import 'package:flutter/material.dart';
import 'package:inv_tracker/core/utils/financial_year.dart';
import 'package:inv_tracker/features/settings/data/services/tax_year_export_service.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

/// Asks which financial year to export. [years] are the 1-April starts,
/// newest first. Returns the chosen start, or null when dismissed.
Future<DateTime?> showTaxYearPicker(
  BuildContext context, {
  required List<DateTime> years,
  required DateTime today,
}) {
  final l10n = AppLocalizations.of(context);
  final current = FinancialYear.startOf(today);
  return showDialog<DateTime>(
    context: context,
    builder: (dialogContext) => SimpleDialog(
      title: Text(l10n.taxYearPickTitle),
      children: [
        for (final year in years)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialogContext, year),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                year == current
                    ? l10n.taxYearSoFar(financialYearLabel(year))
                    : financialYearLabel(year),
              ),
            ),
          ),
      ],
    ),
  );
}
