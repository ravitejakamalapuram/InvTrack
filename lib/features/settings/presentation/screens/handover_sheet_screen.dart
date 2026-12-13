import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/di/database_module.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';
import 'package:inv_tracker/core/theme/app_spacing.dart';
import 'package:inv_tracker/core/theme/app_typography.dart';
import 'package:inv_tracker/core/utils/app_feedback.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_valuation_snapshot.dart';
import 'package:inv_tracker/features/settings/data/services/handover_pdf_service.dart';
import 'package:inv_tracker/features/settings/domain/handover_sheet_builder.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Makes the family handover PDF and shares it. The note typed here goes
/// into the PDF only; nothing is stored or sent to analytics.
class HandoverSheetScreen extends ConsumerStatefulWidget {
  const HandoverSheetScreen({super.key});

  @override
  ConsumerState<HandoverSheetScreen> createState() =>
      _HandoverSheetScreenState();
}

class _HandoverSheetScreenState extends ConsumerState<HandoverSheetScreen> {
  final _note = TextEditingController();
  late final Future<List<InvestmentEntity>> _investments = ref
      .read(investmentRepositoryProvider)
      .getAllInvestments();
  bool _busy = false;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _create(AppLocalizations l10n) async {
    setState(() => _busy = true);
    try {
      final repo = ref.read(investmentRepositoryProvider);
      final privacy = ref.read(privacyModeProvider);
      final investments = await repo.getAllInvestments();
      final flows = await repo.getAllCashFlows();
      final snaps = await ref.read(valuationRepositoryProvider).getAll();
      final snapshots = <String, List<InvestmentValuationSnapshot>>{};
      for (final snap in snaps) {
        snapshots.putIfAbsent(snap.investmentId, () => []).add(snap);
      }
      final sheet = HandoverSheetBuilder.build(
        investments: investments,
        cashFlows: flows,
        asOf: DateTime.now(),
        includeAmounts: !privacy,
        snapshots: snapshots,
        familyNote: _note.text,
      );
      final regular = await rootBundle.load('assets/fonts/Inter-Regular.ttf');
      final bold = await rootBundle.load('assets/fonts/Inter-SemiBold.ttf');
      if (!mounted) return;
      final bytes = await const HandoverPdfService().build(
        sheet,
        l10n,
        regularFont: regular,
        boldFont: bold,
        locale: Localizations.localeOf(context).toLanguageTag(),
      );
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/family_handover_sheet_${DateTime.now().millisecondsSinceEpoch}.pdf',
      );
      await file.writeAsBytes(bytes, flush: true);
      try {
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(file.path, mimeType: 'application/pdf')],
            subject: l10n.handoverPdfTitle,
          ),
        );
      } finally {
        // The app keeps no copy of a sheet that holds the user's holdings.
        if (file.existsSync()) await file.delete();
      }
    } catch (_) {
      // No details: the message would otherwise carry names or amounts.
      if (mounted) AppFeedback.showError(context, l10n.handoverFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final privacy = ref.watch(privacyModeProvider);
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.handoverEntryTitle, style: AppTypography.h3),
      ),
      body: ListView(
        padding: EdgeInsets.all(AppSpacing.md),
        children: [
          Text(l10n.handoverIntro),
          SizedBox(height: AppSpacing.md),
          FutureBuilder<List<InvestmentEntity>>(
            future: _investments,
            builder: (context, snap) {
              final count = snap.data
                  ?.where((i) => i.isOpen && !i.isArchived)
                  .length;
              if (count == null) return const SizedBox.shrink();
              return Text(
                count == 0
                    ? l10n.handoverEmpty
                    : l10n.handoverPreviewCount(count),
                style: AppTypography.bodyMedium,
              );
            },
          ),
          if (privacy) ...[
            SizedBox(height: AppSpacing.md),
            _Notice(
              icon: Icons.visibility_off_outlined,
              text: l10n.handoverPrivacyOn,
              color: scheme.primary,
            ),
          ],
          SizedBox(height: AppSpacing.md),
          TextField(
            controller: _note,
            maxLines: 5,
            maxLength: 1000,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: l10n.handoverFamilyNoteLabel,
              hintText: l10n.handoverFamilyNoteHint,
              helperText: l10n.handoverFamilyNoteHelp,
              helperMaxLines: 2,
              border: const OutlineInputBorder(),
            ),
          ),
          SizedBox(height: AppSpacing.sm),
          _Notice(
            icon: Icons.warning_amber_rounded,
            text: l10n.handoverShareWarning,
            color: scheme.error,
          ),
          SizedBox(height: AppSpacing.lg),
          FilledButton.icon(
            onPressed: _busy ? null : () => _create(l10n),
            icon: _busy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.picture_as_pdf_outlined),
            label: Text(l10n.handoverCreate),
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text, required this.color});
  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, color: color, size: 20),
      SizedBox(width: AppSpacing.sm),
      Expanded(child: Text(text)),
    ],
  );
}
