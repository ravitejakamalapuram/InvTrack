import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/analytics/analytics_service.dart';
import 'package:inv_tracker/features/goals/domain/entities/goal_progress.dart';
import 'package:inv_tracker/features/goals/presentation/widgets/goal_share_sheet.dart';
import 'package:inv_tracker/features/settings/presentation/providers/app_share_provider.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

import '../../../../mocks/mock_analytics_service.dart';

Future<
  ({FakeAnalyticsService analytics, List<String> whatsApp, List<String> sheet})
>
_pump(WidgetTester tester, {bool whatsAppWorks = true, Uint8List? png}) async {
  final analytics = FakeAnalyticsService();
  final whatsApp = <String>[];
  final sheet = <String>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        analyticsServiceProvider.overrideWithValue(analytics),
        shareCardRendererProvider.overrideWithValue((_) async => png),
        whatsAppImageShareProvider.overrideWithValue((bytes, text) async {
          if (whatsAppWorks) {
            expect(bytes, isNotEmpty);
            whatsApp.add(text);
          }
          return whatsAppWorks;
        }),
        systemShareProvider.overrideWithValue((text, {png}) async {
          sheet.add(text);
        }),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: GoalShareSheet(milestone: GoalMilestone.half),
        ),
      ),
    ),
  );
  return (analytics: analytics, whatsApp: whatsApp, sheet: sheet);
}

void main() {
  testWidgets('the card shows the milestone and percent, and nothing else', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('Halfway There!'), findsOneWidget);
    expect(find.text('50% of a goal reached'), findsOneWidget);
    expect(find.textContaining('₹'), findsNothing);
  });

  testWidgets('WhatsApp sends the picture with the goal-tagged link', (
    tester,
  ) async {
    final h = await _pump(tester, png: Uint8List.fromList([1]));
    await tester.tap(find.text('Share on WhatsApp'));
    await tester.pumpAndSettle();
    expect(h.whatsApp.single, startsWith('I reached 50% of a goal'));
    expect(h.whatsApp.single, contains('utm_medium%3Dgoal_share'));
    expect(h.analytics.loggedEvents.single.name, 'goal_shared');
    expect(h.analytics.loggedEvents.single.parameters, {
      'channel': 'whatsapp',
      'milestone': 50,
    });
  });

  testWidgets('WhatsApp missing falls back to the share sheet', (tester) async {
    final h = await _pump(
      tester,
      whatsAppWorks: false,
      png: Uint8List.fromList([1]),
    );
    await tester.tap(find.text('Share on WhatsApp'));
    await tester.pumpAndSettle();
    expect(h.sheet, hasLength(1));
    expect(
      h.analytics.loggedEvents.single.parameters!['channel'],
      'share_sheet',
    );
  });
}
