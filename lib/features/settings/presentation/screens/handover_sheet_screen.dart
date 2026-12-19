import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/di/database_module.dart';
import 'package:inv_tracker/core/providers/privacy_mode_provider.dart';
import 'package:inv_tracker/core/providers/shared_preferences_provider.dart';
import 'package:inv_tracker/core/theme/app_spacing.dart';
import 'package:inv_tracker/core/theme/app_typography.dart';
import 'package:inv_tracker/core/utils/app_feedback.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/investment/domain/entities/handover_details.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_valuation_snapshot.dart';
import 'package:inv_tracker/features/settings/data/services/handover_pdf_service.dart';
import 'package:inv_tracker/features/settings/data/services/handover_share_files.dart';
import 'package:inv_tracker/features/settings/data/services/handover_sheet_prefs.dart';
import 'package:inv_tracker/features/settings/domain/handover_sheet_builder.dart';
import 'package:inv_tracker/features/settings/presentation/providers/handover_sheet_provider.dart';
import 'package:inv_tracker/features/settings/presentation/widgets/handover_details_sheet.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Makes the family handover PDF and shares it, and edits the handover
/// details of each open investment. The family note typed here goes into the
/// PDF only. Nothing here is sent to analytics.
class HandoverSheetScreen extends ConsumerStatefulWidget {
  const HandoverSheetScreen({super.key});

  @override
  ConsumerState<HandoverSheetScreen> createState() =>
      _HandoverSheetScreenState();
}

class _HandoverSheetScreenState extends ConsumerState<HandoverSheetScreen> {
  final _note = TextEditingController();

  @override
  void initState() {
    super.initState();
    // Sweep copies left from an earlier share (see HandoverShareFiles).
    unawaited(_sweep());
  }

  Future<void> _sweep() async {
    try {
      await HandoverShareFiles.sweep(
        await getTemporaryDirectory(),
        DateTime.now(),
      );
    } catch (_) {
      // Best effort: tried again next time.
    }
  }

  Future<void> _editDetails(InvestmentEntity investment) async {
    final l10n = AppLocalizations.of(context);
    final details = await showModalBottomSheet<HandoverDetails>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => HandoverDetailsSheet(
        investmentName: investment.name,
        initial: investment.handover,
        onSave: (value) => Navigator.of(sheetContext).pop(value),
      ),
    );
    if (details == null || !mounted) return;
    try {
      await ref
          .read(investmentRepositoryProvider)
          .setHandoverDetails(investment.id, details);
      if (!mounted) return;
      AppFeedback.showSuccess(context, l10n.handoverDetailsSaved);
      ref.invalidate(handoverInvestmentsProvider);
    } catch (_) {
      if (mounted) {
        AppFeedback.showError(context, l10n.handoverDetailsSaveFailed);
      }
    }
  }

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
        // The claim guidance is written for India.
        includeClaimGuidance: ref.read(currencyCodeProvider) == 'INR',
      );
      final regular = await rootBundle.load('assets/fonts/Inter-Regular.ttf');
      final bold = await rootBundle.load('assets/fonts/Inter-SemiBold.ttf');
      final fallbacks = await Future.wait(
        HandoverPdfService.fallbackFontAssets.map(rootBundle.load),
      );
      if (!mounted) return;
      final bytes = await const HandoverPdfService().build(
        sheet,
        l10n,
        regularFont: regular,
        boldFont: bold,
        fallbackFonts: fallbacks,
        locale: Localizations.localeOf(context).toLanguageTag(),
      );
      final dir = await getTemporaryDirectory();
      await HandoverShareFiles.sweep(dir, DateTime.now());
      final file = HandoverShareFiles.newFile(dir, DateTime.now());
      // Read now: the screen may be gone when the share sheet returns.
      final prefs = ref.read(sharedPreferencesProvider);
      final ShareResult result;
      try {
        await file.writeAsBytes(bytes, flush: true);
        result = await SharePlus.instance.share(
          ShareParams(
            files: [XFile(file.path, mimeType: 'application/pdf')],
            subject: l10n.handoverPdfTitle,
          ),
        );
      } finally {
        // The app keeps no copy of a sheet that holds the user's holdings.
        if (file.existsSync()) await file.delete();
      }
      // A dismissed share sheet made nothing for the family.
      if (result.status != ShareResultStatus.dismissed) {
        await HandoverSheetPrefs.markMade(prefs, DateTime.now());
        if (mounted) ref.invalidate(handoverSheetStaleMonthsProvider);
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
    final staleMonths = ref.watch(handoverSheetStaleMonthsProvider);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.handoverEntryTitle, style: AppTypography.h3),
      ),
      body: ListView(
        padding: EdgeInsets.all(AppSpacing.md),
        children: [
          if (staleMonths != null) ...[
            _Notice(
              icon: Icons.update,
              text: l10n.handoverStale(staleMonths),
              color: scheme.tertiary,
            ),
            SizedBox(height: AppSpacing.md),
          ],
          Text(l10n.handoverIntro),
          SizedBox(height: AppSpacing.md),
          ref
              .watch(handoverInvestmentsProvider)
              .when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => Row(
                  children: [
                    Expanded(child: Text(l10n.handoverLoadFailed)),
                    TextButton(
                      onPressed: () =>
                          ref.invalidate(handoverInvestmentsProvider),
                      child: Text(l10n.retry),
                    ),
                  ],
                ),
                data: (all) {
                  final open = all
                      .where((i) => i.isOpen && !i.isArchived)
                      .toList();
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        open.isEmpty
                            ? l10n.handoverEmpty
                            : l10n.handoverPreviewCount(open.length),
                        style: AppTypography.bodyMedium,
                      ),
                      if (open.isNotEmpty) ...[
                        SizedBox(height: AppSpacing.md),
                        Text(
                          l10n.handoverDetailsTitle,
                          style: AppTypography.h3,
                        ),
                        SizedBox(height: AppSpacing.xs),
                        Text(l10n.handoverDetailsHelp),
                        for (final i in open)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(i.name),
                            subtitle: Text(_summary(i, l10n)),
                            trailing: Icon(
                              i.handover == null
                                  ? Icons.add_circle_outline
                                  : Icons.edit_outlined,
                            ),
                            onTap: () => _editDetails(i),
                          ),
                      ],
                    ],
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

String _summary(InvestmentEntity i, AppLocalizations l10n) {
  final d = i.handover;
  if (d == null) return l10n.handoverDetailsAdd;
  if (d.nominee != null) return l10n.handoverDetailsSummaryNominee(d.nominee!);
  return l10n.handoverDetailsSummarySaved;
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
