import 'package:inv_tracker/core/analytics/analytics_service.dart';

/// Fake implementation of AnalyticsService for integration tests.
class FakeAnalyticsService implements AnalyticsService {
  final List<String> _loggedEvents = [];

  /// Access logged events for test assertions
  List<String> get loggedEvents => List.unmodifiable(_loggedEvents);

  /// Reset state between tests
  void reset() {
    _loggedEvents.clear();
  }

  void _log(String event, [Map<String, dynamic>? params]) {
    _loggedEvents.add(event);
  }

  @override
  Future<void> logEvent({
    required String name,
    Map<String, Object>? parameters,
  }) async => _log(name, parameters?.cast<String, dynamic>());

  @override
  Future<void> logScreenView({
    required String screenName,
    String? screenClass,
  }) async => _log('screen_view', {'screen_name': screenName});

  @override
  Future<void> setUserId(String? userId) async {}

  @override
  Future<bool> setUserProperty({
    required String name,
    required String? value,
  }) async => true;

  @override
  Future<void> logSignIn({required String method}) async =>
      _log('sign_in', {'method': method});

  @override
  Future<void> logInvestmentCreated({
    required String investmentType,
    bool hasNotes = false,
    bool hasAmount = false,
  }) async => _log('investment_created', {
    'type': investmentType,
    'has_notes': hasNotes ? 1 : 0,
    'has_amount': hasAmount ? 1 : 0,
  });

  @override
  Future<void> logMonthlyRecapShared() async {
    await logEvent(name: AnalyticsEvents.monthlyRecapShared);
  }

  @override
  Future<void> logXirrViewed({
    required String surface,
    required bool isEstimate,
  }) async => _log('xirr_viewed', {
    'surface': surface,
    'is_estimate': isEstimate ? 1 : 0,
  });

  @override
  Future<void> logAccountLinkSuccess({required String method}) async =>
      _log('account_link_success', {'method': method});

  @override
  Future<void> logAccountLinkFailure({required String reason}) async =>
      _log('account_link_failure', {'reason': reason});

  @override
  Future<void> logGuestLinkBannerShown() async =>
      _log('guest_link_banner_shown', {});

  @override
  Future<void> logGuestLinkBannerTapped() async =>
      _log('guest_link_banner_tapped', {});

  @override
  Future<void> logGuestLinkBannerDismissed() async =>
      _log('guest_link_banner_dismissed', {});

  @override
  Future<void> logTelegramInviteShown() async =>
      _log('telegram_invite_shown', {});

  @override
  Future<void> logTelegramInviteTapped({required String source}) async =>
      _log('telegram_invite_tapped', {'source': source});

  @override
  Future<void> logImportPlatformRequested({required String platform}) async =>
      _log('import_platform_requested', {'platform': platform});

  @override
  Future<void> logTelegramInviteDismissed() async =>
      _log('telegram_invite_dismissed', {});

  @override
  Future<void> logShareAppTapped({
    required String channel,
    required bool includeXirr,
  }) async => _log('share_app_tapped', {
    'channel': channel,
    'include_xirr': includeXirr ? 1 : 0,
  });

  @override
  Future<void> logGoalShared({
    required String channel,
    required int milestone,
  }) async => _log('goal_shared', {'channel': channel, 'milestone': milestone});

  @override
  Future<void> logRateAppTapped() async => _log('rate_app_tapped', {});

  @override
  Future<void> logDailyTipShown({required String tipId}) async =>
      _log('daily_tip_shown', {'tip_id': tipId});

  @override
  Future<void> logDailyTipAction({required String tipId}) async =>
      _log('daily_tip_action', {'tip_id': tipId});

  @override
  Future<void> logDailyTipDismissed({required String tipId}) async =>
      _log('daily_tip_dismissed', {'tip_id': tipId});

  @override
  Future<void> logValuationSet({
    required String kind,
    required String provenance,
  }) async => _log('valuation_set', {'kind': kind, 'provenance': provenance});

  @override
  Future<void> logValuationCleared({
    required String kind,
    required String provenance,
  }) async =>
      _log('valuation_cleared', {'kind': kind, 'provenance': provenance});

  @override
  Future<void> logCashFlowAdded({
    required String flowType,
    required String amountRange,
  }) async => _log('cash_flow_added', {'type': flowType, 'range': amountRange});

  @override
  Future<void> logCsvImportCompleted({
    required int rowCount,
    required int successCount,
  }) async => _log('csv_import_completed', {
    'row_count': rowCount,
    'success_count': successCount,
  });

  @override
  Future<void> logExportGenerated({required String format}) async =>
      _log('export_generated', {'format': format});

  @override
  Future<void> logGoalCreated({
    required String goalType,
    required String trackingMode,
    bool hasDeadline = false,
  }) async =>
      _log('goal_created', {'type': goalType, 'tracking_mode': trackingMode});

  @override
  Future<void> logGoalUpdated() async => _log('goal_updated');

  @override
  Future<void> logGoalArchived() async => _log('goal_archived');

  @override
  Future<void> logGoalDeleted() async => _log('goal_deleted');

  @override
  void trackDocumentAdded({
    required String documentType,
    required String fileType,
  }) {
    _log('document_added', {
      'document_type': documentType,
      'file_type': fileType,
    });
  }

  // ============ Investment Lifecycle Events ============

  @override
  Future<void> logInvestmentClosed({required String investmentType}) async =>
      _log('investment_closed', {'investment_type': investmentType});

  @override
  Future<void> logInvestmentReopened({required String investmentType}) async =>
      _log('investment_reopened', {'investment_type': investmentType});

  @override
  Future<void> logInvestmentArchived({required String investmentType}) async =>
      _log('investment_archived', {'investment_type': investmentType});

  @override
  Future<void> logInvestmentUnarchived({
    required String investmentType,
  }) async =>
      _log('investment_unarchived', {'investment_type': investmentType});

  @override
  Future<void> logInvestmentDeletedForever({
    required String investmentType,
  }) async =>
      _log('investment_deleted_forever', {'investment_type': investmentType});

  @override
  Future<void> logInvestmentRestoredFromBin({
    required String investmentType,
    required bool toArchive,
  }) async => _log('investment_restored_from_bin', {
    'investment_type': investmentType,
    'to_archive': toArchive ? 1 : 0,
  });

  @override
  Future<void> logInvestmentsPurged({required int count}) async =>
      _log('investments_purged', {'count': count});

  @override
  Future<void> logInvestmentDeleted({required String investmentType}) async =>
      _log('investment_deleted', {'investment_type': investmentType});

  // ============ Security & Settings Events ============

  @override
  Future<void> logSecurityEnabled({required String method}) async =>
      _log('security_enabled', {'method': method});

  @override
  Future<void> logSecurityDisabled() async => _log('security_disabled');

  @override
  Future<void> logThemeChanged({required String theme}) async =>
      _log('theme_changed', {'theme': theme});

  // ============ New Feature Analytics Events ============

  @override
  Future<void> logTemplateSelected({
    required String templateId,
    required String templateName,
  }) async => _log('template_selected', {
    'template_id': templateId,
    'template_name': templateName,
  });

  @override
  Future<void> logSampleDataActivated({
    required int investmentCount,
    required int goalCount,
  }) async => _log('sample_data_activated', {
    'investments': investmentCount,
    'goals': goalCount,
  });

  @override
  Future<void> logSampleDataKept({
    required int investmentCount,
    required int goalCount,
  }) async => _log('sample_data_kept', {
    'investments': investmentCount,
    'goals': goalCount,
  });

  @override
  Future<void> logSampleDataCleared({
    required int investmentCount,
    required int goalCount,
  }) async => _log('sample_data_cleared', {
    'investments': investmentCount,
    'goals': goalCount,
  });

  @override
  Future<void> logEmptyStateActionTapped({required String action}) async =>
      _log('empty_state_action_tapped', {'action': action});

  @override
  Future<void> logSmartDefaultApplied({required String fieldName}) async =>
      _log('smart_default_applied', {'field': fieldName});

  @override
  Future<void> logEnhancedFieldsUsed({
    required String investmentType,
    required List<String> fieldsUsed,
  }) async => _log('enhanced_fields_used', {
    'investment_type': investmentType,
    'fields_count': fieldsUsed.length,
    'fields': fieldsUsed.take(10).join(','),
  });

  // ============ Multi-Currency Events ============

  @override
  Future<void> logCurrencySelected({
    required String currency,
    required String context,
  }) async {
    _log('currency_selected', {'currency': currency, 'context': context});
  }

  @override
  Future<void> logCurrencyConversionFailed({
    required String fromCurrency,
    required String toCurrency,
    required String errorType,
  }) async {
    _log('currency_conversion_failed', {
      'from_currency': fromCurrency,
      'to_currency': toCurrency,
      'error_type': errorType,
    });
  }

  @override
  Future<void> logExchangeRateCacheHit({
    required String cacheType,
    required String rateType,
  }) async {
    _log('exchange_rate_cache_hit', {
      'cache_type': cacheType,
      'rate_type': rateType,
    });
  }

  // ============ Portfolio Health Score Events ============

  @override
  Future<void> logPortfolioHealthViewed({
    required String scoreTier,
    required String scoreRange,
  }) async => _log('portfolio_health_viewed', {
    'score_tier': scoreTier,
    'score_range': scoreRange,
  });

  @override
  Future<void> logPortfolioHealthDetailsOpened({
    required String scoreTier,
    required String scoreRange,
  }) async => _log('portfolio_health_details_opened', {
    'score_tier': scoreTier,
    'score_range': scoreRange,
  });

  @override
  Future<void> logHealthScoreCalculated({
    required String scoreTier,
    required int investmentCount,
    required bool hasGoals,
  }) async => _log('health_score_calculated', {
    'score_tier': scoreTier,
    'investment_count': investmentCount,
    'has_goals': hasGoals,
  });

  @override
  Future<void> logHealthScoreShared({
    required String scoreTier,
    required String shareMethod,
  }) async => _log('health_score_shared', {
    'score_tier': scoreTier,
    'share_method': shareMethod,
  });
}
