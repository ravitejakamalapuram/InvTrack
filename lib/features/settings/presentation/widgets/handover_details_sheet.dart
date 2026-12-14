import 'dart:convert' show utf8;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:inv_tracker/core/theme/app_spacing.dart';
import 'package:inv_tracker/core/theme/app_typography.dart';
import 'package:inv_tracker/features/investment/domain/entities/handover_details.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

/// Bottom sheet to edit the handover details of one investment. Pops with
/// the new [HandoverDetails], or null when dismissed.
class HandoverDetailsSheet extends StatefulWidget {
  const HandoverDetailsSheet({
    super.key,
    required this.investmentName,
    this.initial,
  });

  final String investmentName;
  final HandoverDetails? initial;

  static Future<HandoverDetails?> show(
    BuildContext context, {
    required String investmentName,
    HandoverDetails? initial,
  }) => showModalBottomSheet<HandoverDetails>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) =>
        HandoverDetailsSheet(investmentName: investmentName, initial: initial),
  );

  @override
  State<HandoverDetailsSheet> createState() => _HandoverDetailsSheetState();
}

class _HandoverDetailsSheetState extends State<HandoverDetailsSheet> {
  late final _nominee = TextEditingController(text: widget.initial?.nominee);
  // Only the stored last 4 can be shown; the full number is never kept.
  late final _account = TextEditingController(
    text: widget.initial?.accountLast4,
  );
  late final _papers = TextEditingController(
    text: widget.initial?.papersLocation,
  );
  late final _contact = TextEditingController(text: widget.initial?.contact);

  @override
  void dispose() {
    _nominee.dispose();
    _account.dispose();
    _papers.dispose();
    _contact.dispose();
    super.dispose();
  }

  Widget _field(
    TextEditingController c,
    String label, {
    String? hint,
    String? helper,
    TextInputType? keyboard,
    TextCapitalization capitalization = TextCapitalization.sentences,
  }) => Padding(
    padding: EdgeInsets.only(bottom: AppSpacing.sm),
    child: TextField(
      controller: c,
      keyboardType: keyboard,
      maxLength: HandoverDetails.maxTextLength,
      // Also stop at the bytes a field can store, so nothing typed is cut
      // off when it is saved.
      inputFormatters: const [_Utf8ByteLimit(HandoverDetails.maxTextBytes)],
      textCapitalization: capitalization,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helper,
        counterText: '',
        border: const OutlineInputBorder(),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        MediaQuery.viewInsetsOf(context).bottom + AppSpacing.md,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.investmentName,
              style: AppTypography.h3,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            SizedBox(height: AppSpacing.md),
            _field(_nominee, l10n.handoverDetailsNomineeLabel),
            _field(
              _account,
              l10n.handoverDetailsAccountLabel,
              helper: l10n.handoverDetailsAccountHelp,
              keyboard: TextInputType.visiblePassword,
              capitalization: TextCapitalization.characters,
            ),
            _field(
              _papers,
              l10n.handoverDetailsPapersLabel,
              hint: l10n.handoverDetailsPapersHint,
            ),
            _field(
              _contact,
              l10n.handoverDetailsContactLabel,
              hint: l10n.handoverDetailsContactHint,
            ),
            SizedBox(height: AppSpacing.sm),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(
                HandoverDetails.fromInput(
                  nominee: _nominee.text,
                  accountNumber: _account.text,
                  papersLocation: _papers.text,
                  contact: _contact.text,
                ),
              ),
              child: Text(l10n.handoverDetailsSave),
            ),
          ],
        ),
      ),
    );
  }
}

/// Cuts the text, by whole characters, to at most [maxBytes] in UTF-8, so the
/// field shows exactly what will be saved.
class _Utf8ByteLimit extends TextInputFormatter {
  const _Utf8ByteLimit(this.maxBytes);
  final int maxBytes;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (utf8.encode(newValue.text).length <= maxBytes) return newValue;
    final kept = StringBuffer();
    var bytes = 0;
    for (final c in newValue.text.characters) {
      final size = utf8.encode(c).length;
      if (bytes + size > maxBytes) break;
      kept.write(c);
      bytes += size;
    }
    final text = kept.toString();
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
