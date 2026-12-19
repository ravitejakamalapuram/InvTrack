// Help & FAQ explains Settings > Share InvTrack and its optional XIRR line.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/features/settings/presentation/screens/help_faq_screen.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('the share FAQ names the XIRR line, its limits and the '
      'fallback', (tester) async {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first.physicalSize = const Size(
      800,
      20000,
    );
    binding.platformDispatcher.views.first.devicePixelRatio = 1;
    addTearDown(() {
      binding.platformDispatcher.views.first.resetPhysicalSize();
      binding.platformDispatcher.views.first.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: HelpFaqScreen(
          showDeveloperFaq: false,
          showPortfolioHealthFaq: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.text('How do I share InvTrack with a friend?', skipOffstage: false),
      findsOneWidget,
    );
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(l10n.shareFaqAnswer, contains('never shows amounts'));
    expect(l10n.shareFaqAnswer, contains('Privacy mode'));
    expect(l10n.shareFaqAnswer, contains('not installed'));
  });
}
