/// State notifier for investment mutations (CRUD operations).
/// Handles all write operations for investments and cash flows.
library;

import 'dart:async';
import 'dart:convert' show utf8;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:inv_tracker/core/calculations/settled_cash_flows.dart';
import 'package:inv_tracker/core/analytics/analytics_service.dart';
import 'package:inv_tracker/core/calculations/calculation_engine_provider.dart';
import 'package:inv_tracker/core/calculations/current_value_calculator.dart';
import 'package:inv_tracker/core/calculations/merged_valuation_snapshots.dart';
import 'package:inv_tracker/core/calculations/valuation_snapshot_selector.dart';
import 'package:inv_tracker/core/config/app_constants.dart';
import 'package:inv_tracker/core/di/database_module.dart';
import 'package:inv_tracker/core/error/app_exception.dart';
import 'package:inv_tracker/core/logging/logger_service.dart';
import 'package:inv_tracker/core/notifications/notification_service.dart';
import 'package:inv_tracker/core/performance/performance_provider.dart';
import 'package:inv_tracker/core/services/currency_conversion_service.dart';
import 'package:inv_tracker/core/utils/analytics_utils.dart';
import 'package:inv_tracker/core/utils/batch_currency_converter.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/core/utils/custom_type_label.dart';
import 'package:inv_tracker/core/utils/money_precision.dart';
import 'package:inv_tracker/features/goals/domain/entities/goal_entity.dart';
import 'package:inv_tracker/features/goals/domain/entities/goal_progress.dart';
import 'package:inv_tracker/features/goals/presentation/providers/goal_progress_provider.dart';
import 'package:inv_tracker/features/goals/presentation/providers/goals_provider.dart';
import 'package:inv_tracker/features/investment/domain/entities/custom_investment_type_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/handover_details.dart';
import 'package:inv_tracker/features/investment/domain/entities/metal.dart';
import 'package:inv_tracker/features/investment/domain/entities/unit_holding.dart';
import 'package:inv_tracker/features/investment/domain/models/custom_type_catalog.dart';
import 'package:inv_tracker/features/investment/domain/repositories/investment_repository.dart';
import 'package:inv_tracker/features/investment/domain/services/investment_renewal.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_valuation_snapshot.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_stats_provider.dart';
import 'package:inv_tracker/features/investment/presentation/providers/multi_currency_providers.dart';
import 'package:inv_tracker/features/investment/presentation/providers/valuation_notifier.dart';
import 'package:uuid/uuid.dart';

// ============ INVESTMENT NOTIFIER (ACTIONS) ============

final investmentNotifierProvider =
    NotifierProvider<InvestmentNotifier, AsyncValue<void>>(
      InvestmentNotifier.new,
    );

/// A merge wrote the merged investment but could not delete every source, so
/// those sources still show next to it. Thrown after the merge is saved.
class MergeSourcesNotRemovedException implements Exception {
  const MergeSourcesNotRemovedException(this.remainingIds);

  /// The sources that are still there.
  final List<String> remainingIds;

  @override
  String toString() =>
      'MergeSourcesNotRemovedException(${remainingIds.length} left)';
}

class InvestmentNotifier extends Notifier<AsyncValue<void>> {
  /// Goal milestones (%) checked after a cash flow.
  static const _goalMilestones = [25.0, 50.0, 75.0, 100.0];

  @override
  AsyncValue<void> build() => const AsyncValue.data(null);

  /// Create a new investment.
  /// Throws [ValidationException] if name is empty or exceeds max length, or
  /// if [initialAmount] is given and is not a positive amount.
  ///
  /// With [initialAmount] the investment and its first cash flow, an INVEST of
  /// that amount (and, if given, the weight [initialQuantity] in
  /// [initialQuantityUnit]) dated [startDate] (today when null), are saved in one atomic
  /// write. A caller that may retry passes the same [id] each time, so the
  /// retry replaces the first write instead of adding a duplicate; [id] is
  /// minted when null. The flow's id is always derived from the investment's,
  /// as `'<investment id>-first-flow'`, so one id decides both records: a retry
  /// cannot add a second flow (and double the invested amount), and a flow id
  /// cannot be moved to another investment. Retry only an unresolved attempt:
  /// a retry after the user deleted the first flow brings it back.
  ///
  /// Only the write can fail the call. What follows it (analytics, reminders,
  /// the goal check) is logged when it fails and never rethrown, because by
  /// then the record exists.
  ///
  /// [onWriteResult] is told once, right after the write, whether the server
  /// confirmed it in time. False means the record is saved on this device and
  /// syncs later. A write without an amount always reports true: it has no
  /// signal. The callback is guarded like the steps after the save.
  Future<InvestmentEntity> addInvestment({
    required String name,
    required InvestmentType type,
    String? notes,
    DateTime? maturityDate,
    IncomeFrequency? incomeFrequency,
    // New enhanced data capture fields
    DateTime? startDate,
    double? expectedRate,
    int? tenureMonths,
    String? platform,
    InterestPayoutMode? interestPayoutMode,
    bool? autoRenewal,
    RiskLevel? riskLevel,
    CompoundingFrequency? compoundingFrequency,
    // Multi-currency support
    String? currency,
    // Text typed in the "Custom type" field of an investment of type Other
    String? customTypeLabel,
    // Gold or Silver, for type gold only; ignored for any other type.
    Metal? metal,
    String? id,
    double? initialAmount,
    // The weight bought, kept on the first flow with its unit. Needs an
    // [initialAmount]: a weight alone has no flow to sit on.
    double? initialQuantity,
    QuantityUnit? initialQuantityUnit,
    void Function(bool confirmed)? onWriteResult,
  }) async {
    // Input validation
    _validateName(name);
    _validateNotes(notes);
    _validateCustomTypeLabel(type, customTypeLabel);

    // Multi-currency (defaults to the user's base currency)
    final String investmentCurrency =
        currency ?? ref.read(currencyCodeProvider);
    // The first flow's amount and day, checked before anything is written.
    double? firstAmount;
    DateTime? firstDay;
    _validateWeight(initialQuantity, initialQuantityUnit);
    if (initialQuantity != null && initialAmount == null) {
      throw ValidationException.invalidAmount(0);
    }
    if (initialAmount != null) {
      _validateAmount(initialAmount);
      firstAmount = MoneyPrecision.round(
        initialAmount,
        currencyCode: _requireCurrency(investmentCurrency),
      );
      _validateAmount(firstAmount);
      final day = startDate ?? DateTime.now();
      firstDay = DateTime(day.year, day.month, day.day);
      // A payment dated after today would feed XIRR a flow that has not
      // happened (the form's date picker stops at today as well).
      final now = DateTime.now();
      if (firstDay.isAfter(DateTime(now.year, now.month, now.day))) {
        throw ValidationException.invalidDate(day);
      }
    }

    state = const AsyncValue.loading();
    final InvestmentEntity investment;
    final CashFlowEntity? firstFlow;
    // False when the server did not confirm the write in time (the record is
    // pending on this device). The plain write has no such signal.
    var confirmed = true;
    try {
      final customType = await _resolveCustomType(type, customTypeLabel);
      investment = InvestmentEntity(
        id: id ?? const Uuid().v4(),
        name: name.trim(),
        type: type,
        status: InvestmentStatus.open,
        notes: notes?.trim(),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        maturityDate: maturityDate,
        incomeFrequency: incomeFrequency,
        // New enhanced data capture fields
        // With a first flow the start date is its date, on both records.
        startDate: firstDay ?? startDate,
        expectedRate: expectedRate,
        tenureMonths: tenureMonths,
        platform: platform,
        interestPayoutMode: interestPayoutMode,
        autoRenewal: autoRenewal,
        riskLevel: riskLevel,
        compoundingFrequency: compoundingFrequency,
        currency: investmentCurrency,
        customTypeId: customType.id,
        customTypeLabel: customType.label,
        metal: type == InvestmentType.gold ? metal : null,
      );
      firstFlow = firstAmount == null
          ? null
          : CashFlowEntity(
              id: '${investment.id}-first-flow',
              investmentId: investment.id,
              type: CashFlowType.invest,
              amount: firstAmount,
              date: firstDay!,
              createdAt: DateTime.now(),
              currency: investment.currency,
              quantity: initialQuantity,
              quantityUnit: initialQuantityUnit,
            );

      // Track performance of investment creation
      await ref.read(performanceServiceProvider).trackOperation(
        'investment_create',
        () async {
          final repository = ref.read(investmentRepositoryProvider);
          if (firstFlow == null) {
            await repository.createInvestment(investment);
          } else {
            confirmed = await repository.createInvestmentWithFirstCashFlow(
              investment,
              firstFlow,
            );
          }
        },
        attributes: {'investment_type': type.name},
      );
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }

    // The record exists from here. None of this may fail the save, and none of
    // it makes the caller wait: each step starts at once and is guarded.
    if (onWriteResult != null) {
      await _afterSave(() => onWriteResult(confirmed));
    }
    unawaited(
      _afterSave(
        () => ref
            .read(analyticsServiceProvider)
            .logInvestmentCreated(
              investmentType: type.name,
              hasNotes: notes != null && notes.trim().isNotEmpty,
              hasAmount: firstFlow != null,
            ),
      ),
    );
    // Schedule an income reminder if the investment pays periodic income
    if (investment.needsIncomeReminder) {
      unawaited(_afterSave(() => _scheduleIncomeReminder(investment)));
    } else {
      // A retried create with the same id replaces the record, so a reminder
      // left by the earlier one must not outlive it.
      unawaited(_afterSave(() => _cancelIncomeReminder(investment.id)));
    }
    // Schedule maturity reminders if maturity date is set
    if (maturityDate != null) {
      unawaited(_afterSave(() => _scheduleMaturityReminders(investment)));
    }
    // Cancel new user activation nudges since user has added an investment
    unawaited(
      _afterSave(
        () => ref.read(notificationServiceProvider).cancelActivationSequence(),
      ),
    );
    if (firstFlow != null) {
      unawaited(_afterCashFlowSaved(firstFlow));
    } else {
      // Saved without an amount: nudge the user to finish setting up in 24
      // hours. Only this path schedules it, so an import never does.
      unawaited(_afterSave(() => _scheduleFinishSetupReminder(investment)));
    }

    unawaited(_afterSave(_invalidateAll));
    state = const AsyncValue.data(null);
    return investment;
  }

  /// Update an existing investment.
  /// Throws [ValidationException] if name is empty or exceeds max length.
  /// Every optional argument is the edit form's value, and null clears the
  /// stored one, so a caller must pass every field it does not mean to clear.
  Future<void> updateInvestment({
    required String id,
    required String name,
    required InvestmentType type,
    String? notes,
    DateTime? maturityDate,
    IncomeFrequency? incomeFrequency,
    // New enhanced data capture fields
    DateTime? startDate,
    double? expectedRate,
    int? tenureMonths,
    String? platform,
    InterestPayoutMode? interestPayoutMode,
    bool? autoRenewal,
    RiskLevel? riskLevel,
    CompoundingFrequency? compoundingFrequency,
    // Multi-currency support
    String? currency,
    // Text typed in the "Custom type" field of an investment of type Other;
    // null or blank clears the custom type.
    String? customTypeLabel,
    // Gold or Silver, for type gold only; ignored for any other type.
    Metal? metal,
  }) async {
    // Input validation
    _validateName(name);
    _validateNotes(notes);
    _validateCustomTypeLabel(type, customTypeLabel);

    state = const AsyncValue.loading();
    try {
      final existing = await ref
          .read(investmentRepositoryProvider)
          .getInvestmentById(id);
      if (existing == null) throw DataException.notFound('Investment', id);
      final customType = await _resolveCustomType(
        type,
        customTypeLabel,
        existing: existing,
      );
      // The current value is in the stored currency; it means nothing in
      // another one, so a currency change clears it (money rule 2), unless
      // dated valuations in the new currency are on record: the pair then
      // mirrors the latest of them, like every other write of it. Left null,
      // it would read as a value cleared by an older app, and hide them.
      final newCurrency = currency ?? existing.currency;
      final keepsValue = newCurrency == existing.currency;
      final mirror = keepsValue
          ? null
          : await _mirrorInCurrency(existing.id, newCurrency);

      // Built explicitly, not with copyWith: the edit form sends every
      // optional field, and null means the user cleared it. copyWith would
      // keep the old value (and its reminders would return on next launch).
      // Only identity and lifecycle fields come from the stored investment.
      final updated = InvestmentEntity(
        id: existing.id,
        name: name.trim(),
        type: type,
        status: existing.status,
        notes: notes?.trim(),
        createdAt: existing.createdAt,
        closedAt: existing.closedAt,
        updatedAt: DateTime.now(),
        maturityDate: maturityDate,
        incomeFrequency: incomeFrequency,
        isArchived: existing.isArchived,
        // New enhanced data capture fields
        startDate: startDate,
        expectedRate: expectedRate,
        tenureMonths: tenureMonths,
        platform: platform,
        interestPayoutMode: interestPayoutMode,
        autoRenewal: autoRenewal,
        riskLevel: riskLevel,
        compoundingFrequency: compoundingFrequency,
        // Multi-currency: no currency from the form keeps the stored one
        currency: newCurrency,
        // Not on the edit form: set through setCurrentValue only.
        currentValue: keepsValue ? existing.currentValue : mirror?.amount,
        currentValueDate: keepsValue
            ? existing.currentValueDate
            : mirror?.effectiveDate,
        customTypeId: customType.id,
        customTypeLabel: customType.label,
        metal: type == InvestmentType.gold ? metal : null,
        // Not on the edit form; kept as stored.
        handover: existing.handover,
      );
      final repo = ref.read(investmentRepositoryProvider);
      // With dated valuations on, the pair mirrors the latest snapshot and is
      // written with it: an edit that read it earlier must not send it back
      // (a currency change still clears it, above).
      final preserveValue =
          keepsValue && ref.read(valuationSnapshotsActiveProvider);

      // Track performance of investment update
      await ref.read(performanceServiceProvider).trackOperation(
        'investment_update',
        () async {
          if (existing.isArchived) {
            await repo.updateArchivedInvestment(
              updated,
              preserveCurrentValue: preserveValue,
            );
          } else {
            await repo.updateInvestment(
              updated,
              preserveCurrentValue: preserveValue,
            );
          }
        },
        attributes: {
          'investment_type': type.name,
          'is_archived': existing.isArchived.toString(),
        },
      );

      await _syncReminders(updated);

      _invalidateAll();
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  /// Sets the user's current value of an open investment, in the
  /// investment's currency, as of [date] (date-only, not in the future).
  /// It becomes the terminal inflow of its XIRR, MOIC and return %.
  /// Throws [ValidationException] for a negative or non-finite value, one of
  /// 15 digits or more, a future date, or an investment that is not open.
  /// [holding] (weight x price, #946) is kept only with dated valuations on;
  /// the editor offers it only then.
  Future<void> setCurrentValue({
    required String id,
    required double value,
    required DateTime date,
    UnitHolding? holding,
  }) async {
    if (!value.isFinite || value < 0) {
      // No amount in the message: it may reach logs (money rule 7).
      throw ValidationException(
        userMessage: 'Enter a value of 0 or more.',
        technicalMessage:
            'Validation failed: current value is negative or '
            'not finite',
      );
    }
    _validateBelowMax(value);
    final day = DateTime(date.year, date.month, date.day);
    final now = DateTime.now();
    if (day.isAfter(DateTime(now.year, now.month, now.day))) {
      throw ValidationException.invalidDate(date);
    }
    if (ref.read(valuationSnapshotsActiveProvider)) {
      // Dated valuations are on: the value is a snapshot, and the pair is
      // written with it.
      await _viaValuations(
        () => ref
            .read(valuationNotifierProvider.notifier)
            .setValuation(
              investmentId: id,
              amount: value,
              date: day,
              replaceSameDay: true,
              holding: holding,
            ),
      );
      return;
    }
    await _writeCurrentValue(id, (existing) {
      if (!existing.isOpen) {
        throw ValidationException(
          userMessage: 'Only open investments have a current value.',
          technicalMessage: 'setCurrentValue on a closed investment',
        );
      }
      final rounded = MoneyPrecision.round(
        value,
        currencyCode: _requireCurrency(existing.currency),
      );
      _validateBelowMax(rounded);
      return _withCurrentValue(existing, rounded, day);
    });
  }

  /// Removes the user's current value, so the estimate (if any) applies.
  Future<void> clearCurrentValue(String id) async {
    if (ref.read(valuationSnapshotsActiveProvider)) {
      // The latest snapshot is the value shown; a value only the pair holds
      // (no snapshot yet) is cleared the old way, below.
      var cleared = false;
      await _viaValuations(() async {
        cleared = await ref
            .read(valuationNotifierProvider.notifier)
            .clearLatestValuation(id);
      });
      if (cleared) return;
    }
    await _writeCurrentValue(
      id,
      (existing) => _withCurrentValue(existing, null, null),
    );
  }

  /// Runs a dated valuation write on behalf of the old entry points.
  Future<void> _viaValuations(Future<void> Function() write) async {
    state = const AsyncValue.loading();
    try {
      await write();
      _invalidateAll();
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  Future<void> _writeCurrentValue(
    String id,
    InvestmentEntity Function(InvestmentEntity existing) update,
  ) async {
    state = const AsyncValue.loading();
    try {
      final repo = ref.read(investmentRepositoryProvider);
      final existing = await repo.getInvestmentById(id);
      if (existing == null) throw DataException.notFound('Investment', id);
      final updated = update(existing);
      if (existing.isArchived) {
        await repo.updateArchivedInvestment(updated);
      } else {
        await repo.updateInvestment(updated);
      }
      _invalidateAll();
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  /// [existing] with its current value replaced, including by null, which
  /// copyWith cannot do.
  InvestmentEntity _withCurrentValue(
    InvestmentEntity existing,
    double? value,
    DateTime? date,
  ) => InvestmentEntity(
    id: existing.id,
    name: existing.name,
    type: existing.type,
    status: existing.status,
    notes: existing.notes,
    createdAt: existing.createdAt,
    closedAt: existing.closedAt,
    updatedAt: DateTime.now(),
    maturityDate: existing.maturityDate,
    incomeFrequency: existing.incomeFrequency,
    isArchived: existing.isArchived,
    startDate: existing.startDate,
    expectedRate: existing.expectedRate,
    tenureMonths: existing.tenureMonths,
    platform: existing.platform,
    interestPayoutMode: existing.interestPayoutMode,
    autoRenewal: existing.autoRenewal,
    riskLevel: existing.riskLevel,
    compoundingFrequency: existing.compoundingFrequency,
    currency: existing.currency,
    currentValue: value,
    currentValueDate: date,
    customTypeId: existing.customTypeId,
    customTypeLabel: existing.customTypeLabel,
    metal: existing.metal,
    handover: existing.handover,
  );

  /// Close an investment
  Future<void> closeInvestment(String id) async {
    state = const AsyncValue.loading();
    try {
      // Fetch investment first for analytics
      final investment = await ref
          .read(investmentRepositoryProvider)
          .getInvestmentById(id);
      await ref.read(investmentRepositoryProvider).closeInvestment(id);
      // Cancel income reminder for closed investment
      await _cancelIncomeReminder(id);
      // Cancel maturity reminders for closed investment
      await _cancelMaturityReminders(id);
      await _cancelFinishSetupReminder(id);

      // Track analytics
      if (investment != null) {
        ref
            .read(analyticsServiceProvider)
            .logInvestmentClosed(investmentType: investment.type.name);
      }

      _invalidateAll();
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  /// Renews a matured deposit for another term, in the same investment (see
  /// [InvestmentRenewal]): one write records [maturityAmount] paid at maturity
  /// and [renewedAmount] renewed, both in the investment's currency and dated
  /// the maturity day, and moves the start date, tenure, maturity date and
  /// rate. The maturity reminders follow the new date. [today] is for tests.
  ///
  /// Throws [ValidationException] when the investment cannot be renewed or a
  /// value is out of range, [DataException] when it does not exist.
  Future<void> renewInvestment({
    required String id,
    required double maturityAmount,
    required double renewedAmount,
    required double ratePercent,
    required int tenureMonths,
    String? note,
    DateTime? today,
  }) async {
    _validateNotes(note);
    state = const AsyncValue.loading();
    try {
      final repo = ref.read(investmentRepositoryProvider);
      final existing = await repo.getInvestmentById(id);
      if (existing == null) throw DataException.notFound('Investment', id);
      final renewal = InvestmentRenewal.plan(
        investment: existing,
        existingFlows: await repo.getCashFlowsByInvestment(id),
        maturityAmount: maturityAmount,
        renewedAmount: renewedAmount,
        ratePercent: ratePercent,
        tenureMonths: tenureMonths,
        now: today ?? DateTime.now(),
        newId: const Uuid().v4,
        note: note,
      );
      await repo.renewInvestment(
        renewal.renewed,
        renewal.payout,
        renewal.reinvest,
      );
      // Saved: nothing below may report the renewal as failed.
      await _afterSave(() => _syncReminders(renewal.renewed));
      for (final flow in [renewal.payout, renewal.reinvest]) {
        unawaited(_afterCashFlowSaved(flow));
      }
      await _afterSave(_invalidateAll);
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  /// Reopen a closed investment
  Future<void> reopenInvestment(String id) async {
    state = const AsyncValue.loading();
    try {
      final investment = await ref
          .read(investmentRepositoryProvider)
          .getInvestmentById(id);
      await ref.read(investmentRepositoryProvider).reopenInvestment(id);
      if (investment != null) {
        // An archived investment stays archived, so it gets no reminders.
        await _syncReminders(
          investment.copyWith(status: InvestmentStatus.open),
        );

        // Track analytics
        ref
            .read(analyticsServiceProvider)
            .logInvestmentReopened(investmentType: investment.type.name);
      }
      _invalidateAll();
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  /// Archive an investment (hide from active view)
  Future<void> archiveInvestment(String id) async {
    state = const AsyncValue.loading();
    try {
      // Fetch investment first for analytics
      final investment = await ref
          .read(investmentRepositoryProvider)
          .getInvestmentById(id);
      await ref.read(investmentRepositoryProvider).archiveInvestment(id);
      // Cancel notifications for archived investment
      await _cancelIncomeReminder(id);
      await _cancelMaturityReminders(id);
      await _cancelFinishSetupReminder(id);

      // Track analytics
      if (investment != null) {
        ref
            .read(analyticsServiceProvider)
            .logInvestmentArchived(investmentType: investment.type.name);
      }

      _invalidateAll();
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  /// Unarchive an investment (restore to active view)
  Future<void> unarchiveInvestment(String id) async {
    state = const AsyncValue.loading();
    try {
      // Fetch from archived collection since that's where the investment is
      final investment = await ref
          .read(investmentRepositoryProvider)
          .getArchivedInvestmentById(id);
      await ref.read(investmentRepositoryProvider).unarchiveInvestment(id);
      if (investment != null) {
        // Only an open investment gets its reminders back.
        await _syncReminders(investment.copyWith(isArchived: false));

        // Track analytics
        ref
            .read(analyticsServiceProvider)
            .logInvestmentUnarchived(investmentType: investment.type.name);
      }
      _invalidateAll();
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  /// Delete an investment
  Future<void> deleteInvestment(String id) async {
    state = const AsyncValue.loading();
    try {
      // Fetch investment first for analytics
      final investment = await ref
          .read(investmentRepositoryProvider)
          .getInvestmentById(id);
      // Cancel all reminders before deleting
      await _cancelIncomeReminder(id);
      await _cancelMaturityReminders(id);
      await _cancelFinishSetupReminder(id);

      // Track performance of investment deletion
      await ref
          .read(performanceServiceProvider)
          .trackOperation(
            'investment_delete',
            () => ref.read(investmentRepositoryProvider).deleteInvestment(id),
            attributes: {'investment_type': investment?.type.name ?? 'unknown'},
          );
      await _deleteDocumentFiles([id]);

      // Track analytics
      if (investment != null) {
        ref
            .read(analyticsServiceProvider)
            .logInvestmentDeleted(investmentType: investment.type.name);
      }

      _invalidateAll();
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  /// Moves an investment, active or archived, to the "Recently deleted" bin.
  /// It is kept there for 30 days and can be restored; its document files are
  /// kept too, until it is deleted for good.
  Future<void> moveToBin(String id) async {
    state = const AsyncValue.loading();
    try {
      final repo = ref.read(investmentRepositoryProvider);
      final investment = await repo.getInvestmentById(
        id,
      ); // active, else archived
      // A binned investment has no reminders, as an archived one has none.
      await _cancelIncomeReminder(id);
      await _cancelMaturityReminders(id);
      await ref
          .read(performanceServiceProvider)
          .trackOperation(
            'investment_delete',
            () => repo.moveToBin(id),
            attributes: {'investment_type': investment?.type.name ?? 'unknown'},
          );
      if (investment != null) {
        ref
            .read(analyticsServiceProvider)
            .logInvestmentDeleted(investmentType: investment.type.name);
      }
      _invalidateAll();
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  /// Moves several investments to the bin; returns how many were moved.
  Future<int> bulkMoveToBin(List<String> investmentIds) async {
    if (investmentIds.isEmpty) return 0;
    state = const AsyncValue.loading();
    try {
      // Reminders first: if a later move fails, the ones already binned must
      // not keep firing.
      await _cancelRemindersFor(investmentIds);
      final moved = await ref
          .read(investmentRepositoryProvider)
          .bulkMoveToBin(investmentIds);
      if (moved > 0) {
        ref
            .read(analyticsServiceProvider)
            .logInvestmentDeleted(investmentType: 'multiple');
      }
      _invalidateAll();
      state = const AsyncValue.data(null);
      return moved;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  /// Takes an investment out of the bin, back to where it was. Returns where
  /// it went, so the screen can say so (or that it was already gone).
  Future<RestoreOutcome> restoreDeleted(String id) async {
    state = const AsyncValue.loading();
    try {
      final repo = ref.read(investmentRepositoryProvider);
      final investment = await repo.getArchivedInvestmentById(id);
      final outcome = await repo.restoreDeletedInvestment(id);
      if (investment != null && outcome == RestoreOutcome.active) {
        await _syncReminders(investment.copyWith(isArchived: false));
      }
      if (investment != null && outcome != RestoreOutcome.notFound) {
        ref
            .read(analyticsServiceProvider)
            .logInvestmentRestoredFromBin(
              investmentType: investment.type.name,
              toArchive: outcome == RestoreOutcome.archive,
            );
      }
      _invalidateAll();
      state = const AsyncValue.data(null);
      return outcome;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  /// Deletes for good what has been in the bin longer than 30 days. Run when
  /// the app opens. Never throws: a failed purge is tried again next time.
  Future<void> purgeExpiredBin() async {
    try {
      final purged = await ref
          .read(investmentRepositoryProvider)
          .purgeExpiredDeletedInvestments(DateTime.now());
      if (purged.isEmpty) return;
      await _deleteDocumentFiles(purged);
      ref
          .read(analyticsServiceProvider)
          .logInvestmentsPurged(count: purged.length);
      _invalidateAll();
    } catch (_) {
      LoggerService.warn('Could not purge the recently deleted bin');
    }
  }

  /// Delete an archived investment
  Future<void> deleteArchivedInvestment(String id) async {
    state = const AsyncValue.loading();
    try {
      // Fetch investment first for analytics
      final investment = await ref
          .read(investmentRepositoryProvider)
          .getArchivedInvestmentById(id);
      // No need to cancel reminders - archived investments don't have them
      await ref.read(investmentRepositoryProvider).deleteArchivedInvestment(id);
      await _deleteDocumentFiles([id]);

      // Track analytics
      if (investment != null) {
        ref
            .read(analyticsServiceProvider)
            .logInvestmentDeletedForever(investmentType: investment.type.name);
      }

      _invalidateAll();
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  /// Removes the stored files of the deleted investments' documents. Their
  /// records went with the investment; a file that cannot be removed now is
  /// only wasted space, so it never fails the delete.
  Future<void> _deleteDocumentFiles(List<String> investmentIds) async {
    for (final id in investmentIds) {
      try {
        await ref
            .read(documentStorageServiceProvider)
            .deleteInvestmentDocuments(id);
      } catch (_) {
        LoggerService.warn('Could not delete document files');
      }
    }
  }

  /// Bulk delete multiple investments and their cash flows.
  Future<int> bulkDelete(List<String> investmentIds) async {
    if (investmentIds.isEmpty) return 0;

    state = const AsyncValue.loading();
    try {
      final deletedCount = await ref
          .read(investmentRepositoryProvider)
          .bulkDelete(investmentIds);
      await _cancelRemindersFor(investmentIds);
      await _deleteDocumentFiles(investmentIds);
      _invalidateAll();
      state = const AsyncValue.data(null);
      return deletedCount;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  /// Add a cash flow to an investment.
  /// Throws [ValidationException] if amount is not positive (or rounds
  /// to zero in its currency) or the currency is blank.
  Future<void> addCashFlow({
    required String investmentId,
    required CashFlowType type,
    required double amount,
    required DateTime date,
    String? notes,
    String? currency,
    double? quantity,
    QuantityUnit? quantityUnit,
  }) async {
    // Input validation
    _validateAmount(amount);
    _validateNotes(notes);
    _validateWeight(quantity, quantityUnit);
    final String flowCurrency = _requireCurrency(
      currency ?? ref.read(currencyCodeProvider),
    );
    final roundedAmount = MoneyPrecision.round(
      amount,
      currencyCode: flowCurrency,
    );
    _validateAmount(roundedAmount);

    state = const AsyncValue.loading();
    final cashFlow = CashFlowEntity(
      id: const Uuid().v4(),
      investmentId: investmentId,
      type: type,
      amount: roundedAmount,
      date: date,
      notes: notes?.trim(),
      createdAt: DateTime.now(),
      currency: flowCurrency,
      quantity: quantity,
      quantityUnit: quantityUnit,
      // A future payment to come in waits for the user to confirm it was
      // received. Money going out is the user's own act and counts from its day.
      awaitingConfirmation: !type.isOutflow && _isAfterToday(date),
    );
    try {
      await ref.read(investmentRepositoryProvider).addCashFlow(cashFlow);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }

    // The flow is saved: what follows cannot fail the call, and the call does
    // not wait for it (the milestone checks read goals and flows).
    unawaited(_afterCashFlowSaved(cashFlow));
    await _afterSave(_invalidateAll);
    state = const AsyncValue.data(null);
  }

  /// Runs [step], which follows a write that already reached the repository.
  /// The record exists, so nothing here may report the save as failed: a
  /// failure is logged, by its type only (never a name, an amount or an id),
  /// and dropped. The step starts at once; a caller that must not wait for it
  /// passes the result to unawaited().
  Future<void> _afterSave(FutureOr<void> Function() step) async {
    try {
      await step();
    } catch (e, st) {
      LoggerService.warn(
        'A step after saving failed',
        metadata: {'errorType': e.runtimeType.toString()},
        stackTrace: st,
      );
    }
  }

  /// What follows a saved cash flow, whichever path saved it (money rule 3:
  /// one implementation): the cashflow_added event and the milestone checks.
  /// It never throws, for the flow is saved.
  Future<void> _afterCashFlowSaved(CashFlowEntity cashFlow) async {
    // The investment now has an amount: the "finish setting up" nudge is done.
    await _afterSave(() => _cancelFinishSetupReminder(cashFlow.investmentId));
    await _afterSave(() => _logCashFlowAdded(cashFlow));

    // Check for milestone achievements after adding return cash flows
    if (cashFlow.type == CashFlowType.income ||
        cashFlow.type == CashFlowType.returnFlow) {
      await _afterSave(
        () => _checkMilestoneAfterCashFlow(cashFlow.investmentId),
      );
    }

    // Check for goal milestone achievements after any cash flow
    await _afterSave(() => _checkGoalMilestonesAfterCashFlow(cashFlow.id));
  }

  /// Logs cashflow_added with the amount bucketed in the base currency. The
  /// save does not wait for an exchange rate, and analytics never fails it.
  void _logCashFlowAdded(CashFlowEntity cashFlow) {
    // Read now: the notifier may be gone when the rate arrives.
    final analytics = ref.read(analyticsServiceProvider);
    final baseCurrency = ref.read(currencyCodeProvider);
    // Only a flow in another currency needs a rate. If the converter cannot
    // be had, the bucket is unknown: it must not fail the save.
    BatchCurrencyConverter? converter;
    if (cashFlow.currency != baseCurrency) {
      try {
        converter = ref.read(batchCurrencyConverterProvider);
      } catch (_) {
        converter = null;
      }
    }
    unawaited(
      _afterSave(() async {
        final range = await getBaseCurrencyAmountRange(
          cashFlow: cashFlow,
          baseCurrency: baseCurrency,
          converter: converter,
        );
        await analytics.logCashFlowAdded(
          flowType: cashFlow.type.name,
          amountRange: range,
        );
      }),
    );
  }

  /// Update a cash flow.
  /// Throws [ValidationException] if amount is not positive (or rounds
  /// to zero in its currency) or the currency is blank.
  Future<void> updateCashFlow({
    required String id,
    required String investmentId,
    required CashFlowType type,
    required double amount,
    required DateTime date,
    String? notes,
    required DateTime createdAt,
    String? currency,
    double? quantity,
    QuantityUnit? quantityUnit,
    bool awaitingConfirmation = false,
  }) async {
    // Input validation
    _validateAmount(amount);
    _validateNotes(notes);
    _validateWeight(quantity, quantityUnit);
    final String flowCurrency = _requireCurrency(
      currency ?? ref.read(currencyCodeProvider),
    );
    final roundedAmount = MoneyPrecision.round(
      amount,
      currencyCode: flowCurrency,
    );
    _validateAmount(roundedAmount);

    state = const AsyncValue.loading();
    try {
      final cashFlow = CashFlowEntity(
        id: id,
        investmentId: investmentId,
        type: type,
        amount: roundedAmount,
        date: date,
        notes: notes?.trim(),
        createdAt: createdAt,
        currency: flowCurrency,
        quantity: quantity,
        quantityUnit: quantityUnit,
        // Still waiting stays waiting; moving a payment to a future day makes
        // it wait. Only "Received" clears it.
        awaitingConfirmation:
            !type.isOutflow && (awaitingConfirmation || _isAfterToday(date)),
      );
      await ref.read(investmentRepositoryProvider).updateCashFlow(cashFlow);

      _invalidateAll();
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  /// "Received": the user confirms that a payment that awaited confirmation
  /// arrived. From now on it counts. Throws [StateError] when its day has not
  /// come yet (it can only be edited or deleted until then).
  Future<void> confirmCashFlowReceived(CashFlowEntity cashFlow) async {
    if (_isAfterToday(cashFlow.date)) {
      throw StateError('A payment cannot be confirmed before its date.');
    }
    state = const AsyncValue.loading();
    final confirmed = cashFlow.copyWith(awaitingConfirmation: false);
    try {
      await ref.read(investmentRepositoryProvider).updateCashFlow(confirmed);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
    // It counts now, so what follows a new payment follows it too.
    unawaited(_afterCashFlowSaved(confirmed));
    await _afterSave(_invalidateAll);
    state = const AsyncValue.data(null);
  }

  /// Whether [date] is a day after today (dates compare as dates).
  static bool _isAfterToday(DateTime date) {
    final now = DateTime.now();
    return DateTime(
      date.year,
      date.month,
      date.day,
    ).isAfter(DateTime(now.year, now.month, now.day));
  }

  /// Delete a cash flow
  Future<void> deleteCashFlow(String id) async {
    state = const AsyncValue.loading();
    try {
      await ref.read(investmentRepositoryProvider).deleteCashFlow(id);
      _invalidateAll();
      state = const AsyncValue.data(null);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  /// Merge multiple investments into one
  Future<void> mergeInvestments(
    List<String> investmentIds,
    String newName, {
    InvestmentType? type,
  }) async {
    if (investmentIds.length < 2) return;

    state = const AsyncValue.loading();
    try {
      final repo = ref.read(investmentRepositoryProvider);

      // Get all investments to merge
      final allInvestments = await ref.read(allInvestmentsProvider.future);
      final toMerge = allInvestments
          .where((i) => investmentIds.contains(i.id))
          .toList();

      if (toMerge.isEmpty) {
        state = const AsyncValue.data(null);
        return;
      }

      // Use provided type, or fall back to most common type
      InvestmentType finalType;
      if (type != null) {
        finalType = type;
      } else {
        final typeCount = <InvestmentType, int>{};
        for (final inv in toMerge) {
          typeCount[inv.type] = (typeCount[inv.type] ?? 0) + 1;
        }
        // Optimization: Replace .reduce() with a standard loop to avoid closure overhead
        int maxCount = -1;
        InvestmentType? mostCommonType;
        for (final entry in typeCount.entries) {
          if (entry.value > maxCount) {
            maxCount = entry.value;
            mostCommonType = entry.key;
          }
        }
        finalType = mostCommonType ?? InvestmentType.other;
      }

      // Create new merged investment, keeping the sources' currency (base
      // currency if they differ) and their terms. Start = earliest start,
      // maturity = latest maturity; other terms come from the first source
      // that has them.
      final now = DateTime.now();
      final newInvestmentId = const Uuid().v4();
      DateTime? earliestStart;
      DateTime? latestMaturity;
      for (final inv in toMerge) {
        final start = inv.startDate;
        if (start != null &&
            (earliestStart == null || start.isBefore(earliestStart))) {
          earliestStart = start;
        }
        final maturity = inv.maturityDate;
        if (maturity != null &&
            (latestMaturity == null || maturity.isAfter(latestMaturity))) {
          latestMaturity = maturity;
        }
      }
      T? firstSet<T>(T? Function(InvestmentEntity) field) {
        for (final inv in toMerge) {
          final value = field(inv);
          if (value != null) return value;
        }
        return null;
      }

      final mergedPlatform = firstSet((i) => i.platform);
      // An account number and a contact belong to one institution, so the
      // details come from the first source at the merged platform (or with no
      // platform). From a source at another institution only the nominee and
      // the papers come along: its account must not show under this one (it
      // is kept in the notes below instead).
      String? placeKey(String? p) {
        final t = p?.trim().toLowerCase();
        return t == null || t.isEmpty ? null : t;
      }

      bool samePlace(String? platform) {
        final place = placeKey(platform);
        final target = placeKey(mergedPlatform);
        return place == null || target == null || place == target;
      }

      // The source whose details the merged investment takes as its own.
      InvestmentEntity? handoverSource;
      for (final inv in toMerge) {
        if (inv.handover != null && samePlace(inv.platform)) {
          handoverSource = inv;
          break;
        }
      }

      HandoverDetails? mergedHandover() {
        if (handoverSource != null) return handoverSource.handover;
        final other = firstSet((i) => i.handover);
        if (other == null) return null;
        final kept = HandoverDetails(
          nominee: other.nominee,
          papersLocation: other.papersLocation,
        );
        return kept.isEmpty ? null : kept;
      }

      final handover = mergedHandover();
      // The account and contact of a source at another institution are not
      // lost with it: they go into the merged notes, labelled with where they
      // belong. The notes stay within the 2000 the rules allow.
      var mergedNotes = 'Merged from: ${toMerge.map((i) => i.name).join(', ')}';
      for (final inv in toMerge) {
        final d = inv.handover;
        // Skip only the details the merged investment already carries as
        // its own: the chosen source's, or the same ones at that place.
        if (d == null ||
            identical(inv, handoverSource) ||
            (d == handover && samePlace(inv.platform))) {
          continue;
        }
        final parts = [
          if (d.accountLast4 != null) 'account ending ${d.accountLast4}',
          if (d.contact != null) 'contact ${d.contact}',
        ];
        if (parts.isEmpty) continue;
        final place = inv.platform?.trim();
        final head =
            '\nFamily details from ${inv.name}'
            '${place == null || place.isEmpty ? '' : ' ($place)'}: ';
        // A long contact is the first thing to go when the notes are full;
        // the account ending is short and is kept.
        for (final line in [
          '$head${parts.join('; ')}',
          if (d.accountLast4 != null) '${head}account ending ${d.accountLast4}',
        ]) {
          if (utf8.encode(mergedNotes + line).length <= 2000) {
            mergedNotes += line;
            break;
          }
        }
      }

      // A merged Other investment keeps the custom type of the first source
      // that has one.
      final customTypeSource = finalType == InvestmentType.other
          ? toMerge.where(
              (i) =>
                  i.type == InvestmentType.other && i.customTypeLabel != null,
            )
          : const <InvestmentEntity>[];
      // The sources' dated valuations go with them, so the merged investment
      // takes their sum (and mirrors the latest, as every snapshot write does).
      final mergedCurrency = resolveSharedCurrency(
        toMerge.map((i) => i.currency),
        ref.read(currencyCodeProvider),
      );
      final mergedValuations = MergedValuationSnapshots.combine(
        snapshots: [
          for (final inv in toMerge)
            ...await ref
                .read(valuationRepositoryProvider)
                .getByInvestment(inv.id),
        ],
        sourceIds: [for (final inv in toMerge) inv.id],
        mergedId: newInvestmentId,
        newId: () => const Uuid().v4(),
        now: now,
      ).where((s) => s.currency == mergedCurrency).toList();
      // While the feature is off the investment keeps its single legacy value,
      // so the pair is only mirrored when it is on; the snapshots are carried
      // either way, or deleting the sources would lose them.
      final mergedMirror =
          mergedValuations.isEmpty ||
              !ref.read(valuationSnapshotsActiveProvider)
          ? null
          : mergedValuations.reduce(
              (a, b) => ValuationSnapshotSelector.compare(a, b) >= 0 ? a : b,
            );
      final newInvestment = InvestmentEntity(
        id: newInvestmentId,
        name: newName,
        type: finalType,
        customTypeId: customTypeSource.firstOrNull?.customTypeId,
        customTypeLabel: customTypeSource.firstOrNull?.customTypeLabel,
        status: toMerge.any((i) => i.status == InvestmentStatus.open)
            ? InvestmentStatus.open
            : InvestmentStatus.closed,
        notes: mergedNotes,
        createdAt: now,
        updatedAt: now,
        currency: mergedCurrency,
        currentValue: mergedMirror?.amount,
        currentValueDate: mergedMirror?.effectiveDate,
        startDate: earliestStart,
        maturityDate: latestMaturity,
        expectedRate: firstSet((i) => i.expectedRate),
        incomeFrequency: firstSet((i) => i.incomeFrequency),
        platform: mergedPlatform,
        handover: handover,
        // The first precious-metals source decides; a record saved before the
        // choice counts as gold, as everywhere else.
        metal: finalType == InvestmentType.gold
            ? (toMerge
                      .where((i) => i.type == InvestmentType.gold)
                      .firstOrNull
                      ?.metal ??
                  Metal.gold)
            : null,
      );

      // Collect all cash flows from merged investments
      final newCashFlows = <CashFlowEntity>[];
      for (final inv in toMerge) {
        final cashFlows = await repo.getCashFlowsByInvestment(inv.id);
        for (final cf in cashFlows) {
          newCashFlows.add(
            CashFlowEntity(
              id: const Uuid().v4(),
              investmentId: newInvestmentId,
              type: cf.type,
              amount: cf.amount,
              date: cf.date,
              notes: cf.notes != null
                  ? '${cf.notes} (from ${inv.name})'
                  : 'From ${inv.name}',
              createdAt: now,
              currency: cf.currency,
              quantity: cf.quantity,
              quantityUnit: cf.quantityUnit,
              // A waiting payment stays waiting after a merge.
              awaitingConfirmation: cf.awaitingConfirmation,
            ),
          );
        }
      }

      // Use bulk import for efficient batch writes
      await repo.bulkImport(
        investments: [newInvestment],
        cashFlows: newCashFlows,
      );
      if (mergedValuations.isNotEmpty) {
        try {
          await ref
              .read(valuationRepositoryProvider)
              .importAll(mergedValuations);
        } catch (_) {
          // Leave the sources as they were rather than a half-merged copy.
          try {
            await repo.deleteInvestment(newInvestmentId);
          } catch (e) {
            LoggerService.warn(
              'Could not remove half-merged investment',
              metadata: {'errorType': e.runtimeType.toString()},
            );
          }
          rethrow;
        }
      }
      try {
        await _carryDocuments(
          sourceIds: investmentIds,
          mergedId: newInvestmentId,
          repo: repo,
        );
      } catch (_) {
        // The merged investment is already removed; so are its valuations.
        if (mergedValuations.isNotEmpty) {
          try {
            await ref
                .read(valuationRepositoryProvider)
                .deleteByInvestment(newInvestmentId);
          } catch (e) {
            LoggerService.warn(
              'Could not remove half-merged valuations',
              metadata: {'errorType': e.runtimeType.toString()},
            );
          }
        }
        rethrow;
      }

      // Delete old investments. A failed delete must not stop the others, and
      // must not leave the merged copy next to every source (all counted
      // twice).
      final notRemoved = <String>[];
      for (final id in investmentIds) {
        try {
          // deleteInvestment also deletes the source's document records.
          await repo.deleteInvestment(id);
        } catch (e) {
          notRemoved.add(id);
          LoggerService.warn(
            'Could not delete a merged source',
            metadata: {'errorType': e.runtimeType.toString()},
          );
          continue;
        }
        // Only a source that is really gone loses its reminders and files.
        await _deleteDocumentFiles([id]);
        await _cancelRemindersFor([id]);
      }

      _invalidateAll();
      state = const AsyncValue.data(null);
      if (notRemoved.isNotEmpty) {
        // A failed delete may have removed some of a source's cash flows
        // before failing (it commits in batches), so the merged copy may be
        // the only complete one and must stay. Say what is left to delete.
        throw MergeSourcesNotRemovedException(notRemoved);
      }
    } on MergeSourcesNotRemovedException {
      rethrow;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  /// Bulk import investments with their cash flows.
  Future<({int investments, int cashFlows})> bulkImport({
    required List<InvestmentEntity> investments,
    required List<CashFlowEntity> cashFlows,
  }) async {
    state = const AsyncValue.loading();
    try {
      // Track performance of bulk import
      final result = await ref
          .read(performanceServiceProvider)
          .trackOperation(
            'investment_bulk_import',
            () => ref
                .read(investmentRepositoryProvider)
                .bulkImport(investments: investments, cashFlows: cashFlows),
            metrics: {
              'investment_count': investments.length,
              'cash_flow_count': cashFlows.length,
            },
          );

      _invalidateAll();
      state = const AsyncValue.data(null);
      return result;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  /// The latest live dated valuation of [investmentId] in [currency], or null
  /// when there is none or the feature is off.
  Future<InvestmentValuationSnapshot?> _mirrorInCurrency(
    String investmentId,
    String currency,
  ) async {
    if (!ref.read(valuationSnapshotsActiveProvider)) return null;
    // mirrorOf leaves out the cleared ones.
    return ValuationSnapshotSelector.mirrorOf(
      await ref.read(valuationRepositoryProvider).getByInvestment(investmentId),
      investmentId: investmentId,
      currency: currency,
    );
  }

  /// The live dated valuations of [investmentId], keyed by its id, or null
  /// while the feature is off (it is then valued exactly as before).
  ///
  /// One awaited server-first read per saved INCOME or RETURN, and only while
  /// the feature is on. INV-11 (A26) moves the milestone check to cached
  /// provider state, or off the save path, and this read goes with it.
  Future<Map<String, List<InvestmentValuationSnapshot>>?>
  _liveValuationSnapshotsOf(String investmentId) async {
    if (!ref.read(valuationSnapshotsActiveProvider)) return null;
    final snapshots = await ref
        .read(valuationRepositoryProvider)
        .getByInvestment(investmentId);
    return {
      investmentId: [
        for (final s in snapshots)
          if (s.isLive) s,
      ],
    };
  }

  /// The live dated valuations by investment id, or null while the feature
  /// is off: goal progress then values investments exactly as before.
  Future<Map<String, List<InvestmentValuationSnapshot>>?>
  _valuationSnapshotsByInvestment() async {
    if (!ref.read(valuationSnapshotsActiveProvider)) return null;
    final byInvestment = <String, List<InvestmentValuationSnapshot>>{};
    for (final s in await ref.read(valuationRepositoryProvider).getAll()) {
      if (s.isLive) byInvestment.putIfAbsent(s.investmentId, () => []).add(s);
    }
    return byInvestment;
  }

  // Note: With stream-based architecture, manual invalidation is largely unnecessary.
  // Firestore streams auto-update, and derived providers reactively recompute.
  // This method is kept for edge cases (e.g., forcing refresh after error recovery).
  void _invalidateAll() {
    ref.invalidate(allInvestmentsProvider);
    ref.invalidate(allCashFlowsStreamProvider);
    // Also invalidate archived providers for consistency
    ref.invalidate(archivedInvestmentsProvider);
    ref.invalidate(deletedInvestmentsProvider);
  }

  // ============ VALIDATION HELPERS ============

  /// Validates investment/cash flow name.
  /// Throws [ValidationException] if name is empty or exceeds max length.
  void _validateName(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ValidationException.emptyField('Name');
    }
    if (trimmed.length > ValidationConstants.maxNameLength) {
      throw ValidationException.tooLong(
        'Name',
        ValidationConstants.maxNameLength,
      );
    }
  }

  /// Returns [currency] if it is not blank. Stored data can carry a blank
  /// currency; it fails visibly here and is never defaulted (money rule 1).
  /// Throws [ValidationException] for a blank currency.
  String _requireCurrency(String currency) {
    if (currency.trim().isEmpty) {
      throw ValidationException(
        userMessage: 'Choose a currency for this amount.',
        technicalMessage: 'Validation failed: currency is blank',
      );
    }
    return currency;
  }

  /// Validates an amount to save as a cash flow: positive, finite and below
  /// 15 digits (invtrack_rules 19.1). Callers check it before and after
  /// rounding, for rounding can carry an amount up to 16 digits.
  /// Throws [ValidationException] otherwise.
  /// A weight is a positive finite number with a unit, or nothing at all.
  void _validateWeight(double? quantity, QuantityUnit? unit) {
    if (quantity == null && unit == null) return;
    if (quantity == null || unit == null) {
      throw ValidationException.invalidAmount(quantity ?? 0);
    }
    _validateAmount(quantity);
  }

  void _validateAmount(double amount) {
    if (!amount.isFinite || amount <= 0) {
      throw ValidationException.invalidAmount(amount);
    }
    _validateBelowMax(amount);
  }

  /// Throws [ValidationException] for an amount of 15 digits or more.
  void _validateBelowMax(double amount) {
    if (amount >= ValidationConstants.maxAmount) {
      throw ValidationException.amountTooLarge();
    }
  }

  /// Validates optional notes field.
  /// Throws [ValidationException] if notes exceed max length.
  void _validateNotes(String? notes) {
    if (notes != null &&
        notes.trim().length > ValidationConstants.maxNotesLength) {
      throw ValidationException.tooLong(
        'Notes',
        ValidationConstants.maxNotesLength,
      );
    }
  }

  /// Validates the "Custom type" text of an investment of type Other.
  /// Throws [ValidationException] if it exceeds the maximum length.
  void _validateCustomTypeLabel(InvestmentType type, String? label) {
    if (type != InvestmentType.other) return;
    if (CustomTypeLabel.exceedsMaxLength(CustomTypeLabel.clean(label))) {
      throw ValidationException.tooLong(
        'Custom type',
        CustomTypeLabel.maxLength,
      );
    }
  }

  /// What [type] and the text typed in the "Custom type" field leave the
  /// investment storing (#936): nothing for a built-in type or blank text;
  /// otherwise a link to the matching active reusable type, or a label for
  /// this investment only. [existing] is the stored investment on an edit:
  /// text equal to its label keeps its link as it is. The saved types are
  /// read only when there is text to match.
  Future<CustomTypeLink> _resolveCustomType(
    InvestmentType type,
    String? typed, {
    InvestmentEntity? existing,
  }) async {
    if (type != InvestmentType.other) return CustomTypeLink.none;
    final label = CustomTypeLabel.clean(typed);
    if (label.isEmpty) return CustomTypeLink.none;
    final stored = existing?.type == InvestmentType.other ? existing : null;
    final unchanged = stored?.customTypeLabel == label;
    var saved = const <CustomInvestmentType>[];
    if (!unchanged) {
      try {
        saved = await ref.read(customInvestmentTypeRepositoryProvider).getAll();
      } catch (_) {
        // The saved types cannot be read (offline with an empty cache, or a
        // store error). The investment still saves, with the label for
        // itself only: losing the link is better than refusing the save.
      }
    }
    return CustomTypeCatalog.resolveForInvestment(
      saved,
      label,
      existingId: stored?.customTypeId,
      existingLabel: stored?.customTypeLabel,
    );
  }

  // ============ Reminder Helpers ============

  /// Schedules the income and maturity reminders of [investment], given as
  /// it is after the change, when it is open and not archived and has the
  /// field set; cancels them otherwise. A closed or archived investment
  /// never gets reminders.
  Future<void> _syncReminders(InvestmentEntity investment) async {
    final active = investment.isOpen && !investment.isArchived;
    if (active && investment.needsIncomeReminder) {
      await _scheduleIncomeReminder(investment);
    } else {
      await _cancelIncomeReminder(investment.id);
    }
    if (active && investment.maturityDate != null) {
      await _scheduleMaturityReminders(investment);
    } else {
      await _cancelMaturityReminders(investment.id);
    }
    // A closed or archived investment is not nudged.
    if (!active) await _cancelFinishSetupReminder(investment.id);
  }

  // ============ Income Reminder Helpers ============

  /// Counts the cancellations of each investment's income reminder, so a
  /// schedule that waited on a slow read can tell a newer cancel came first.
  final _incomeReminderCancels = <String, int>{};

  /// Schedule an income reminder for an investment
  Future<void> _scheduleIncomeReminder(InvestmentEntity investment) async {
    if (!investment.needsIncomeReminder) return;

    try {
      final cancelsBefore = _incomeReminderCancels[investment.id] ?? 0;
      // Get the last income date from cash flows
      final cashFlows = await ref
          .read(investmentRepositoryProvider)
          .getCashFlowsByInvestment(investment.id);
      if ((_incomeReminderCancels[investment.id] ?? 0) != cancelsBefore) return;

      DateTime? lastIncomeDate;
      for (final cf in SettledCashFlows.upTo(cashFlows, DateTime.now())) {
        if (cf.type == CashFlowType.income) {
          if (lastIncomeDate == null || cf.date.isAfter(lastIncomeDate)) {
            lastIncomeDate = cf.date;
          }
        }
      }

      await ref
          .read(notificationServiceProvider)
          .scheduleIncomeReminder(
            investmentId: investment.id,
            investmentName: investment.name,
            monthsBetweenPayments:
                investment.incomeFrequency!.monthsBetweenPayments,
            // Same anchor as the notification sync, so both give one date.
            lastIncomeDate:
                lastIncomeDate ?? investment.startDate ?? investment.createdAt,
          );
    } catch (e) {
      // Don't fail the main operation if notification scheduling fails
      // Just log and continue
    }
  }

  /// Copies the documents of merged investments (file and record) to the
  /// merged one, so deleting the sources does not take them along. If any
  /// copy fails, the merged investment and what was copied are removed and the
  /// error is rethrown, leaving the sources whole. A file already missing on
  /// this device keeps its record, which the viewer reports as missing.
  Future<void> _carryDocuments({
    required List<String> sourceIds,
    required String mergedId,
    required InvestmentRepository repo,
  }) async {
    final docs = ref.read(documentRepositoryProvider);
    final storage = ref.read(documentStorageServiceProvider);
    try {
      for (final sourceId in sourceIds) {
        for (final doc in await docs.getDocumentsByInvestment(sourceId)) {
          final newId = const Uuid().v4();
          final bytes = await storage.readDocument(doc.localPath);
          final newPath = bytes == null
              ? doc.localPath
              : await storage.saveDocument(
                  investmentId: mergedId,
                  documentId: newId,
                  fileName: doc.fileName,
                  bytes: bytes,
                );
          await docs.createDocument(
            doc.copyWith(id: newId, investmentId: mergedId, localPath: newPath),
          );
        }
      }
    } catch (_) {
      // The merged investment goes first and each step has its own guard, so
      // one failing step cannot leave the half-merged investment behind.
      for (final cleanup in <Future<void> Function()>[
        () => repo.deleteInvestment(mergedId),
        () => docs.deleteDocumentsByInvestment(mergedId),
        () => storage.deleteInvestmentDocuments(mergedId),
      ]) {
        try {
          await cleanup();
        } catch (e) {
          LoggerService.warn(
            'Could not remove half-merged investment',
            metadata: {'errorType': e.runtimeType.toString()},
          );
        }
      }
      rethrow;
    }
  }

  /// Cancels the income and maturity reminders of investments that are gone.
  Future<void> _cancelRemindersFor(List<String> investmentIds) async {
    for (final id in investmentIds) {
      await _cancelIncomeReminder(id);
      await _cancelMaturityReminders(id);
      await _cancelFinishSetupReminder(id);
    }
  }

  /// Cancel income reminder for an investment
  Future<void> _cancelIncomeReminder(String investmentId) async {
    _incomeReminderCancels[investmentId] =
        (_incomeReminderCancels[investmentId] ?? 0) + 1;
    try {
      await ref
          .read(notificationServiceProvider)
          .cancelIncomeReminder(investmentId);
    } catch (e) {
      // Don't fail the main operation if notification cancellation fails
    }
  }

  // ============ Finish-setup Nudge Helpers ============

  /// Schedule the 24-hour "finish setting up" nudge for an investment saved
  /// without an amount.
  Future<void> _scheduleFinishSetupReminder(InvestmentEntity investment) => ref
      .read(notificationServiceProvider)
      .scheduleFinishSetupReminder(
        investmentId: investment.id,
        investmentName: investment.name,
        createdAt: investment.createdAt,
      );

  /// Cancel the finish-setup nudge of an investment
  Future<void> _cancelFinishSetupReminder(String investmentId) async {
    try {
      await ref
          .read(notificationServiceProvider)
          .cancelFinishSetupReminder(investmentId);
    } catch (e) {
      // Don't fail the main operation if notification cancellation fails
    }
  }

  // ============ Maturity Reminder Helpers ============

  /// Schedule maturity reminders for an investment
  Future<void> _scheduleMaturityReminders(InvestmentEntity investment) async {
    if (investment.maturityDate == null) return;

    try {
      await ref
          .read(notificationServiceProvider)
          .scheduleMaturityReminders(
            investmentId: investment.id,
            investmentName: investment.name,
            maturityDate: investment.maturityDate!,
          );
    } catch (e) {
      // Don't fail the main operation if notification scheduling fails
    }
  }

  /// Cancel maturity reminders for an investment
  Future<void> _cancelMaturityReminders(String investmentId) async {
    try {
      await ref
          .read(notificationServiceProvider)
          .cancelMaturityReminders(investmentId);
    } catch (e) {
      // Don't fail the main operation if notification cancellation fails
    }
  }

  // ============ Milestone Helpers ============

  /// Check for milestone achievements after adding a cash flow
  ///
  /// The MOIC is the one the screens show: the shared calculation's, on
  /// paid-in capital, from the cash flows and the current value of an open
  /// investment, all in the base currency (money rules 2, 3 and 4).
  Future<void> _checkMilestoneAfterCashFlow(String investmentId) async {
    try {
      final investment = await ref
          .read(investmentRepositoryProvider)
          .getInvestmentById(investmentId);
      if (investment == null) return;

      final cashFlows = SettledCashFlows.upTo(
        await ref
            .read(investmentRepositoryProvider)
            .getCashFlowsByInvestment(investmentId),
        DateTime.now(),
      );

      // Stats in the base currency: raw sums of mixed currencies would fire
      // false milestones and be shown under the wrong symbol. Without a
      // converter (signed out) there is no milestone to show. If a rate is
      // unavailable, throwError skips the check until the next cash flow;
      // the default fallback would keep the unconverted amount.
      final engine = ref.read(calculationEngineProvider);
      if (!engine.currency.isAvailable) return;
      final baseCurrency = ref.read(currencyCodeProvider);
      final converted = await engine.currency.batchConvert(
        cashFlows: cashFlows,
        baseCurrency: baseCurrency,
        fallbackStrategy: ConversionFallbackStrategy.throwError,
      );

      // An open investment is also worth what it is worth today. Its value is
      // worked out from the unconverted flows, then converted like them.
      final values = CurrentValueCalculator.terminalValues(
        investments: [investment],
        cashFlows: cashFlows,
        asOf: ref.read(valuationDateProvider),
        snapshots: await _liveValuationSnapshotsOf(investmentId),
      );
      final convertedValues = values.flows.isEmpty
          ? values
          : values.withConvertedFlows(
              await engine.currency.batchConvert(
                cashFlows: values.flows,
                baseCurrency: baseCurrency,
                fallbackStrategy: ConversionFallbackStrategy.throwError,
              ),
            );

      final stats = engine.financial.calculateStats(
        converted,
        includeXirr: false,
        terminalValues: convertedValues,
      );
      // No current value, or no known cost, means no MOIC: nothing to
      // announce.
      if (stats.needsCurrentValue || !stats.returnsKnown) return;

      // Check for milestone notification
      await ref
          .read(notificationServiceProvider)
          .checkAndShowMilestone(
            investmentId: investmentId,
            investmentName: investment.name,
            moic: stats.moic,
            gain: stats.gain,
            currency: baseCurrency,
          );
    } catch (e) {
      // Don't fail the main operation if milestone check fails
    }
  }

  /// Check for goal milestone achievements after adding a cash flow
  ///
  /// BUG FIX: Only check milestone if progress increased significantly (>0.5%)
  /// to avoid spamming notifications on every single cashflow addition.
  /// [newCashFlowId] is the cash flow just saved; progress without it is
  /// the progress before it.
  Future<void> _checkGoalMilestonesAfterCashFlow(String newCashFlowId) async {
    try {
      // Fetch data directly from repository to ensure fresh data
      final goalRepository = ref.read(goalRepositoryProvider);
      final investmentRepository = ref.read(investmentRepositoryProvider);

      // Get all active goals directly
      final goals = await goalRepository.watchActiveGoals().first;
      if (goals.isEmpty) return;

      // The first snapshot of the streams the screens listen to: served from
      // the local cache, with this device's pending writes, and not a full
      // download as a one-off read is when online.
      final investments = await investmentRepository
          .watchAllInvestments()
          .first;
      final cashFlows = SettledCashFlows.upTo(
        await investmentRepository.watchAllCashFlows().first,
        DateTime.now(),
      );
      final cashFlowsBefore = cashFlows
          .where((c) => c.id != newCashFlowId)
          .toList();

      final notificationService = ref.read(notificationServiceProvider);

      // Progress in the base currency, as the Goals screen shows it; raw sums
      // of mixed currencies would announce the wrong milestones. Without a
      // rate, throwError skips that goal's amount-based alerts rather than
      // use unconverted amounts; other goals are still checked.
      final batchConverter = ref.read(batchCurrencyConverterProvider);
      final baseCurrency = ref.read(currencyCodeProvider);
      final snapshots = await _valuationSnapshotsByInvestment();

      // Check each goal for milestone achievements and alerts
      for (final goal in goals) {
        // Check for stale goals (no activity for X days). It needs no
        // amounts, so it runs even when a rate is unavailable.
        // This has built-in rate limiting (once per month)
        final lastActivityDate = GoalProgressCalculator.getLastActivityDate(
          goal: goal,
          allInvestments: investments,
          allCashFlows: cashFlows,
        );
        await notificationService.showGoalStaleNotification(
          goalId: goal.id,
          goalName: goal.name,
          lastActivityDate: lastActivityDate,
        );

        if (batchConverter == null) continue;
        final GoalProgress progress;
        final double targetInBase;
        final double previousPercent;
        try {
          progress = await GoalProgressCalculator.calculateMultiCurrency(
            goal: goal,
            allInvestments: investments,
            allCashFlows: cashFlows,
            batchConverter: batchConverter,
            baseCurrency: baseCurrency,
            fallbackStrategy: ConversionFallbackStrategy.throwError,
            snapshots: snapshots,
          );
          targetInBase = await GoalProgressCalculator.targetInBaseCurrency(
            goal: goal,
            batchConverter: batchConverter,
            baseCurrency: baseCurrency,
            fallbackStrategy: ConversionFallbackStrategy.throwError,
          );
          previousPercent =
              (await GoalProgressCalculator.calculateMultiCurrency(
                goal: goal,
                allInvestments: investments,
                allCashFlows: cashFlowsBefore,
                batchConverter: batchConverter,
                baseCurrency: baseCurrency,
                fallbackStrategy: ConversionFallbackStrategy.throwError,
                snapshots: snapshots,
              )).progressPercent;
        } on CurrencyConversionException {
          continue;
        }

        final currentPercent = progress.progressPercent;

        // Check if we should notify about milestone achievements
        // This handles both boundary proximity AND crossed milestones
        final shouldCheckMilestone = _shouldCheckGoalMilestone(
          currentPercent: currentPercent,
          previousPercent: previousPercent,
        );

        if (shouldCheckMilestone) {
          // Check for milestone achievements
          await notificationService.checkAndShowGoalMilestone(
            goalId: goal.id,
            goalName: goal.name,
            progressPercent: currentPercent,
            currentValue: progress.currentAmount,
            targetValue: targetInBase,
            currency: baseCurrency,
            // Only a milestone this cash flow crossed is announced; ones
            // the goal had passed before it are recorded silently.
            announce: _crossedGoalMilestone(previousPercent, currentPercent),
          );
        }

        // Check for at-risk goals (status is behind)
        // Only check once per week to avoid spam
        if (progress.status == GoalStatus.behind) {
          await notificationService.showGoalAtRiskNotification(
            goalId: goal.id,
            goalName: goal.name,
            progressPercent: currentPercent,
            targetDate: goal.targetDate,
            projectedDate: progress.projectedCompletionDate,
          );
        }
      }
    } catch (e) {
      // Don't fail the main operation if goal milestone check fails
      // Error logged in debug mode
    }
  }

  /// Determine if we should check for goal milestones based on current progress
  ///
  /// CodeRabbit fix: Detects both boundary proximity AND milestone crossings.
  /// This prevents both:
  /// 1. Unnecessary checks when far from milestones (anti-spam)
  /// 2. Missing milestones when jumping past them (e.g., 22% → 30% should trigger 25%)
  ///
  /// Returns true if:
  /// - Progress is within 2% of a milestone (e.g., 23-27% for 25% milestone)
  /// - Progress crossed a milestone since last check (e.g., was 22%, now 30%)
  /// - Progress is past 98% (approaching 100% completion)
  bool _shouldCheckGoalMilestone({
    required double currentPercent,
    double? previousPercent,
  }) {
    const threshold = 2.0; // Check if within 2% of milestone

    // Check if we're close to any milestone OR crossed one
    for (final milestone in _goalMilestones) {
      // Near boundary check (original logic)
      final isNearBoundary =
          currentPercent >= milestone - threshold &&
          currentPercent <= milestone + threshold;

      // CodeRabbit fix: Detect milestone crossing even when jumping past
      // Example: was 22%, now 30% → should trigger 25% notification
      final crossedSinceLast =
          previousPercent != null &&
          previousPercent < milestone &&
          currentPercent >= milestone;

      if (isNearBoundary || crossedSinceLast) {
        return true; // Either near milestone or crossed it
      }
    }

    // Always check if very close to completion (>98%)
    if (currentPercent >= 98.0) {
      return true;
    }

    return false; // Far from any milestone and didn't cross any, skip check
  }

  /// Whether progress went from below a milestone to at or above it.
  static bool _crossedGoalMilestone(double before, double after) =>
      _goalMilestones.any((m) => before < m && after >= m);
}

/// Purges what has been in the bin for over 30 days, once per signed-in user
/// per app start. Watch it once, from the app root.
final recentlyDeletedPurgeProvider = Provider<void>((ref) {
  if (!ref.watch(isAuthenticatedProvider)) return;
  unawaited(ref.read(investmentNotifierProvider.notifier).purgeExpiredBin());
});
