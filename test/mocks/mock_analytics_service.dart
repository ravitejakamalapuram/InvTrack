import 'package:flutter/foundation.dart';
import 'package:inv_tracker/core/analytics/analytics_service.dart';
import 'package:mocktail/mocktail.dart';

/// Mock implementation of AnalyticsService for testing.
/// This avoids Firebase initialization issues in unit tests.
class MockAnalyticsService extends Mock implements AnalyticsService {}

/// Fake implementation of AnalyticsService for testing.
/// Records all events for verification without Firebase.
class FakeAnalyticsService implements AnalyticsService {
  final List<({String name, Map<String, Object>? parameters})> loggedEvents =
      [];
  final List<String> screenViews = [];
  String? currentUserId;
  final Map<String, String?> userProperties = {};

  void reset() {
    loggedEvents.clear();
    screenViews.clear();
    currentUserId = null;
    userProperties.clear();
  }

  @override
  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
  }) async {
    // The Firebase plugin asserts on anything but a String or a num.
    for (final MapEntry(:key, :value) in (parameters ?? {}).entries) {
      if (value is! String && value is! num) {
        throw ArgumentError(
          "Analytics parameter '$key' of '$name' must be a String or a num, "
          'was ${value.runtimeType}',
        );
      }
    }
    loggedEvents.add((name: name, parameters: parameters));
    if (kDebugMode) {
      debugPrint('📊 FakeAnalytics: $name ${parameters ?? ''}');
    }
  }

  @override
  Future<void> logScreenView({
    required String screenName,
    String? screenClass,
  }) async {
    screenViews.add(screenName);
  }

  @override
  Future<void> setUserId(String? userId) async {
    currentUserId = userId;
  }

  @override
  Future<bool> setUserProperty({
    required String name,
    required String? value,
  }) async {
    userProperties[name] = value;
    return true;
  }

  @override
  Future<void> logSignIn({required String method}) async {
    await logEvent(name: 'login', parameters: {'method': method});
  }

  @override
  Future<void> logInvestmentCreated({
    required String investmentType,
    bool hasNotes = false,
    bool hasAmount = false,
  }) async {
    await logEvent(
      name: AnalyticsEvents.investmentCreated,
      parameters: {
        'investment_type': investmentType,
        'has_notes': hasNotes ? 1 : 0,
        'has_amount': hasAmount ? 1 : 0,
      },
    );
  }

  @override
  Future<void> logMonthlyRecapShared() async {
    await logEvent(name: AnalyticsEvents.monthlyRecapShared);
  }

  @override
  Future<void> logXirrViewed({
    required String surface,
    required bool isEstimate,
  }) async {
    await logEvent(
      name: AnalyticsEvents.xirrViewed,
      parameters: {'surface': surface, 'is_estimate': isEstimate ? 1 : 0},
    );
  }

  @override
  Future<void> logAccountLinkSuccess({required String method}) async {
    await logEvent(
      name: AnalyticsEvents.accountLinkSuccess,
      parameters: {'method': method},
    );
  }

  @override
  Future<void> logGuestLinkBannerShown() =>
      logEvent(name: AnalyticsEvents.guestLinkBannerShown);

  @override
  Future<void> logGuestLinkBannerTapped() =>
      logEvent(name: AnalyticsEvents.guestLinkBannerTapped);

  @override
  Future<void> logGuestLinkBannerDismissed() =>
      logEvent(name: AnalyticsEvents.guestLinkBannerDismissed);

  @override
  Future<void> logTelegramInviteShown() =>
      logEvent(name: AnalyticsEvents.telegramInviteShown);

  @override
  Future<void> logTelegramInviteTapped({required String source}) => logEvent(
    name: AnalyticsEvents.telegramInviteTapped,
    parameters: {'source': source},
  );

  @override
  Future<void> logImportPlatformRequested({required String platform}) =>
      logEvent(
        name: AnalyticsEvents.importPlatformRequested,
        parameters: {'platform': platform},
      );

  @override
  Future<void> logTelegramInviteDismissed() =>
      logEvent(name: AnalyticsEvents.telegramInviteDismissed);

  @override
  Future<void> logShareAppTapped({
    required String channel,
    required bool includeXirr,
  }) => logEvent(
    name: AnalyticsEvents.shareAppTapped,
    parameters: {'channel': channel, 'include_xirr': includeXirr ? 1 : 0},
  );

  @override
  Future<void> logGoalShared({
    required String channel,
    required int milestone,
  }) => logEvent(
    name: AnalyticsEvents.goalShared,
    parameters: {'channel': channel, 'milestone': milestone},
  );

  @override
  Future<void> logRateAppTapped() =>
      logEvent(name: AnalyticsEvents.rateAppTapped);

  @override
  Future<void> logDailyTipShown({required String tipId}) => logEvent(
    name: AnalyticsEvents.dailyTipShown,
    parameters: {'tip_id': tipId},
  );

  @override
  Future<void> logDailyTipAction({required String tipId}) => logEvent(
    name: AnalyticsEvents.dailyTipAction,
    parameters: {'tip_id': tipId},
  );

  @override
  Future<void> logDailyTipDismissed({required String tipId}) => logEvent(
    name: AnalyticsEvents.dailyTipDismissed,
    parameters: {'tip_id': tipId},
  );

  @override
  Future<void> logAccountLinkFailure({required String reason}) async {
    await logEvent(
      name: AnalyticsEvents.accountLinkFailure,
      parameters: {'reason': reason},
    );
  }

  @override
  Future<void> logValuationSet({
    required String kind,
    required String provenance,
  }) async {
    await logEvent(
      name: AnalyticsEvents.valuationSet,
      parameters: {'kind': kind, 'provenance': provenance},
    );
  }

  @override
  Future<void> logValuationCleared({
    required String kind,
    required String provenance,
  }) async {
    await logEvent(
      name: AnalyticsEvents.valuationCleared,
      parameters: {'kind': kind, 'provenance': provenance},
    );
  }

  @override
  Future<void> logCashFlowAdded({
    required String flowType,
    required String amountRange,
  }) async {
    await logEvent(
      name: AnalyticsEvents.cashFlowAdded,
      parameters: {'flow_type': flowType, 'amount_range': amountRange},
    );
  }

  @override
  Future<void> logCsvImportCompleted({
    required int rowCount,
    required int successCount,
  }) async {
    await logEvent(
      name: AnalyticsEvents.csvImportCompleted,
      parameters: {'row_count': rowCount, 'success_count': successCount},
    );
  }

  @override
  Future<void> logExportGenerated({required String format}) async {
    await logEvent(
      name: AnalyticsEvents.exportGenerated,
      parameters: {'format': format},
    );
  }

  @override
  Future<void> logGoalCreated({
    required String goalType,
    required String trackingMode,
    bool hasDeadline = false,
  }) async {
    await logEvent(
      name: AnalyticsEvents.goalCreated,
      parameters: {
        'goal_type': goalType,
        'tracking_mode': trackingMode,
        'has_deadline': hasDeadline ? 1 : 0,
      },
    );
  }

  @override
  Future<void> logGoalUpdated() async {
    await logEvent(name: AnalyticsEvents.goalUpdated);
  }

  @override
  Future<void> logGoalArchived() async {
    await logEvent(name: AnalyticsEvents.goalArchived);
  }

  @override
  Future<void> logGoalDeleted() async {
    await logEvent(name: AnalyticsEvents.goalDeleted);
  }

  @override
  void trackDocumentAdded({
    required String documentType,
    required String fileType,
  }) {
    logEvent(
      name: AnalyticsEvents.documentAdded,
      parameters: {'document_type': documentType, 'file_type': fileType},
    );
  }

  // ============ Investment Lifecycle Events ============

  @override
  Future<void> logInvestmentClosed({required String investmentType}) async {
    await logEvent(
      name: AnalyticsEvents.investmentClosed,
      parameters: {'investment_type': investmentType},
    );
  }

  @override
  Future<void> logInvestmentReopened({required String investmentType}) async {
    await logEvent(
      name: AnalyticsEvents.investmentReopened,
      parameters: {'investment_type': investmentType},
    );
  }

  @override
  Future<void> logInvestmentArchived({required String investmentType}) async {
    await logEvent(
      name: AnalyticsEvents.investmentArchived,
      parameters: {'investment_type': investmentType},
    );
  }

  @override
  Future<void> logInvestmentUnarchived({required String investmentType}) async {
    await logEvent(
      name: AnalyticsEvents.investmentUnarchived,
      parameters: {'investment_type': investmentType},
    );
  }

  @override
  Future<void> logInvestmentDeletedForever({
    required String investmentType,
  }) async {
    await logEvent(
      name: AnalyticsEvents.investmentDeletedForever,
      parameters: {'investment_type': investmentType},
    );
  }

  @override
  Future<void> logInvestmentRestoredFromBin({
    required String investmentType,
    required bool toArchive,
  }) async {
    await logEvent(
      name: AnalyticsEvents.investmentRestoredFromBin,
      parameters: {
        'investment_type': investmentType,
        'to_archive': toArchive ? 1 : 0,
      },
    );
  }

  @override
  Future<void> logInvestmentsPurged({required int count}) async {
    await logEvent(
      name: AnalyticsEvents.investmentsPurged,
      parameters: {'count': count},
    );
  }

  @override
  Future<void> logInvestmentDeleted({required String investmentType}) async {
    await logEvent(
      name: AnalyticsEvents.investmentDeleted,
      parameters: {'investment_type': investmentType},
    );
  }

  // ============ Security & Settings Events ============

  @override
  Future<void> logSecurityEnabled({required String method}) async {
    await logEvent(
      name: AnalyticsEvents.securityEnabled,
      parameters: {'method': method},
    );
  }

  @override
  Future<void> logSecurityDisabled() async {
    await logEvent(name: AnalyticsEvents.securityDisabled);
  }

  @override
  Future<void> logThemeChanged({required String theme}) async {
    await logEvent(
      name: AnalyticsEvents.themeChanged,
      parameters: {'theme': theme},
    );
  }

  // ============ New Feature Analytics Events ============

  @override
  Future<void> logTemplateSelected({
    required String templateId,
    required String templateName,
  }) async {
    await logEvent(
      name: AnalyticsEvents.templateSelected,
      parameters: {'template_id': templateId, 'template_name': templateName},
    );
  }

  @override
  Future<void> logSampleDataActivated({
    required int investmentCount,
    required int goalCount,
  }) async {
    await logEvent(
      name: AnalyticsEvents.sampleDataActivated,
      parameters: {'investments': investmentCount, 'goals': goalCount},
    );
  }

  @override
  Future<void> logSampleDataKept({
    required int investmentCount,
    required int goalCount,
  }) async {
    await logEvent(
      name: AnalyticsEvents.sampleDataKept,
      parameters: {'investments': investmentCount, 'goals': goalCount},
    );
  }

  @override
  Future<void> logSampleDataCleared({
    required int investmentCount,
    required int goalCount,
  }) async {
    await logEvent(
      name: AnalyticsEvents.sampleDataCleared,
      parameters: {'investments': investmentCount, 'goals': goalCount},
    );
  }

  @override
  Future<void> logEmptyStateActionTapped({required String action}) async {
    await logEvent(
      name: AnalyticsEvents.emptyStateActionTapped,
      parameters: {'action': action},
    );
  }

  @override
  Future<void> logSmartDefaultApplied({required String fieldName}) async {
    await logEvent(
      name: AnalyticsEvents.smartDefaultApplied,
      parameters: {'field': fieldName},
    );
  }

  @override
  Future<void> logEnhancedFieldsUsed({
    required String investmentType,
    required List<String> fieldsUsed,
  }) async {
    await logEvent(
      name: AnalyticsEvents.enhancedFieldsUsed,
      parameters: {
        'investment_type': investmentType,
        'fields_count': fieldsUsed.length,
        'fields': fieldsUsed.take(10).join(','),
      },
    );
  }

  // ============ Multi-Currency Events ============

  @override
  Future<void> logCurrencySelected({
    required String currency,
    required String context,
  }) async {
    await logEvent(
      name: AnalyticsEvents.currencySelected,
      parameters: {'currency': currency, 'context': context},
    );
  }

  @override
  Future<void> logCurrencyConversionFailed({
    required String fromCurrency,
    required String toCurrency,
    required String errorType,
  }) async {
    await logEvent(
      name: AnalyticsEvents.currencyConversionFailed,
      parameters: {
        'from_currency': fromCurrency,
        'to_currency': toCurrency,
        'error_type': errorType,
      },
    );
  }

  @override
  Future<void> logExchangeRateCacheHit({
    required String cacheType,
    required String rateType,
  }) async {
    await logEvent(
      name: AnalyticsEvents.exchangeRateCacheHit,
      parameters: {'cache_type': cacheType, 'rate_type': rateType},
    );
  }

  // ============ Portfolio Health Score Events ============

  @override
  Future<void> logPortfolioHealthViewed({
    required String scoreTier,
    required String scoreRange,
  }) async {
    await logEvent(
      name: AnalyticsEvents.portfolioHealthViewed,
      parameters: {'score_tier': scoreTier, 'score_range': scoreRange},
    );
  }

  @override
  Future<void> logPortfolioHealthDetailsOpened({
    required String scoreTier,
    required String scoreRange,
  }) async {
    await logEvent(
      name: AnalyticsEvents.portfolioHealthDetailsOpened,
      parameters: {'score_tier': scoreTier, 'score_range': scoreRange},
    );
  }

  @override
  Future<void> logHealthScoreCalculated({
    required String scoreTier,
    required int investmentCount,
    required bool hasGoals,
  }) async {
    await logEvent(
      name: AnalyticsEvents.healthScoreCalculated,
      parameters: {
        'score_tier': scoreTier,
        'investment_count': investmentCount,
        'has_goals': hasGoals ? 1 : 0,
      },
    );
  }

  @override
  Future<void> logHealthScoreShared({
    required String scoreTier,
    required String shareMethod,
  }) async {
    await logEvent(
      name: AnalyticsEvents.healthScoreShared,
      parameters: {'score_tier': scoreTier, 'share_method': shareMethod},
    );
  }
}
