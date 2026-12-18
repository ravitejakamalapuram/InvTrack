// A44: the Help & FAQ explains XIRR, MOIC and Net Position, each with an example.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/features/settings/presentation/screens/help_faq_screen.dart';
import 'package:inv_tracker/l10n/generated/app_localizations.dart';

void main() {
  setUp(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first.physicalSize = const Size(
      800,
      20000,
    );
    binding.platformDispatcher.views.first.devicePixelRatio = 1;
  });
  tearDown(() {
    final binding = TestWidgetsFlutterBinding.ensureInitialized();
    binding.platformDispatcher.views.first.resetPhysicalSize();
    binding.platformDispatcher.views.first.resetDevicePixelRatio();
  });

  testWidgets('XIRR, MOIC and Net Position are explained with examples', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: HelpFaqScreen(showDeveloperFaq: false),
      ),
    );
    await tester.pumpAndSettle();

    for (final text in [
      'What is XIRR?',
      'What is MOIC?',
      'What is Net Position?',
      '100 invested grows to 110 in a year',
      '100 invested and 150 back is 1.50x',
      '100 put in and 130 received is +30',
    ]) {
      expect(find.textContaining(text, skipOffstage: false), findsOneWidget);
    }
  });
}
