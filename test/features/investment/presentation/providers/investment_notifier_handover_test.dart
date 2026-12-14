import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/core/analytics/analytics_service.dart';
import 'package:inv_tracker/core/di/database_module.dart';
import 'package:inv_tracker/core/notifications/notification_service.dart';
import 'package:inv_tracker/core/utils/currency_utils.dart';
import 'package:inv_tracker/features/investment/domain/entities/handover_details.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_notifier.dart';
import 'package:inv_tracker/features/investment/presentation/providers/investment_providers.dart';

import '../../../../mocks/fake_documents.dart';
import '../../../../mocks/mock_analytics_service.dart';
import '../../../../mocks/mock_notification_service.dart';
import '../../data/repositories/mock_investment_repository.dart';
import '../../valuation/in_memory_valuation_repository.dart';

/// Handover details through the notifier: an edit, a value update and a
/// merge keep them.
void main() {
  late FakeInvestmentRepository repo;
  late InMemoryValuationRepository valuations;
  late ProviderContainer container;

  setUp(() {
    repo = FakeInvestmentRepository();
    valuations = InMemoryValuationRepository();
    container = ProviderContainer(
      overrides: [
        investmentRepositoryProvider.overrideWithValue(repo),
        valuationRepositoryProvider.overrideWithValue(valuations),
        documentRepositoryProvider.overrideWithValue(FakeDocumentRepository()),
        documentStorageServiceProvider.overrideWithValue(
          FakeDocumentStorageService(),
        ),
        valuationSnapshotsActiveProvider.overrideWithValue(true),
        analyticsServiceProvider.overrideWithValue(FakeAnalyticsService()),
        notificationServiceProvider.overrideWithValue(
          FakeNotificationService(),
        ),
        isAuthenticatedProvider.overrideWithValue(true),
        currencyCodeProvider.overrideWithValue('INR'),
      ],
    );
    container.listen(allInvestmentsProvider, (_, _) {});
  });

  tearDown(() {
    container.dispose();
    repo.reset();
  });

  InvestmentNotifier notifier() =>
      container.read(investmentNotifierProvider.notifier);

  const details = HandoverDetails(nominee: 'Meera', accountLast4: '9012');

  Future<InvestmentEntity> add(String name) async {
    final created = await notifier().addInvestment(
      name: name,
      type: InvestmentType.fixedDeposit,
      currency: 'INR',
    );
    await repo.setHandoverDetails(created.id, details);
    return created;
  }

  test('an edit keeps the handover details', () async {
    final created = await add('FD');
    await notifier().updateInvestment(
      id: created.id,
      name: 'FD renamed',
      type: InvestmentType.fixedDeposit,
    );
    expect(repo.investments.single.name, 'FD renamed');
    expect(repo.investments.single.handover, details);
  });

  test('setting a current value keeps the handover details', () async {
    final created = await add('FD');
    await notifier().setCurrentValue(
      id: created.id,
      value: 5000,
      date: DateTime(2026, 11, 1),
    );
    expect(repo.investments.single.handover, details);
  });

  test('a merge keeps the details of the first source that has them', () async {
    final plain = await notifier().addInvestment(
      name: 'Plain',
      type: InvestmentType.fixedDeposit,
      currency: 'INR',
    );
    final withDetails = await add('With details');
    await notifier().mergeInvestments([plain.id, withDetails.id], 'Both');
    expect(repo.investments.single.handover, details);
  });

  test(
    'a merge across institutions keeps the nominee, not the account',
    () async {
      final bankA = await notifier().addInvestment(
        name: 'At Bank A',
        type: InvestmentType.fixedDeposit,
        currency: 'INR',
        platform: 'Bank A',
      );
      final bankB = await notifier().addInvestment(
        name: 'At Bank B',
        type: InvestmentType.fixedDeposit,
        currency: 'INR',
        platform: 'Bank B',
      );
      await repo.setHandoverDetails(
        bankB.id,
        const HandoverDetails(
          nominee: 'Meera',
          accountLast4: '9012',
          papersLocation: 'Locker',
          contact: 'Branch 080',
        ),
      );
      await notifier().mergeInvestments([bankA.id, bankB.id], 'Both');
      final merged = repo.investments.single;
      expect(merged.platform, 'Bank A');
      expect(
        merged.handover,
        const HandoverDetails(nominee: 'Meera', papersLocation: 'Locker'),
      );
      // Bank B's account and contact are kept, labelled with Bank B.
      expect(
        merged.notes,
        contains(
          'Family details from At Bank B (Bank B): '
          'account ending 9012; contact Branch 080',
        ),
      );
    },
  );

  test('a merge at one institution keeps all the details', () async {
    final first = await notifier().addInvestment(
      name: 'FD 1',
      type: InvestmentType.fixedDeposit,
      currency: 'INR',
      platform: 'Bank B',
    );
    final second = await notifier().addInvestment(
      name: 'FD 2',
      type: InvestmentType.fixedDeposit,
      currency: 'INR',
      platform: 'bank b ',
    );
    await repo.setHandoverDetails(second.id, details);
    await notifier().mergeInvestments([first.id, second.id], 'Both');
    expect(repo.investments.single.handover, details);
  });

  test(
    'the same details at two institutions are kept for the other one',
    () async {
      final bankA = await notifier().addInvestment(
        name: 'At Bank A',
        type: InvestmentType.fixedDeposit,
        currency: 'INR',
        platform: 'Bank A',
      );
      final bankB = await notifier().addInvestment(
        name: 'At Bank B',
        type: InvestmentType.fixedDeposit,
        currency: 'INR',
        platform: 'Bank B',
      );
      await repo.setHandoverDetails(bankA.id, details);
      await repo.setHandoverDetails(bankB.id, details);
      await notifier().mergeInvestments([bankA.id, bankB.id], 'Both');
      final merged = repo.investments.single;
      expect(merged.handover, details);
      expect(
        merged.notes,
        contains('Family details from At Bank B (Bank B): account ending 9012'),
      );
    },
  );

  test('with full notes a long contact gives way, the account stays', () async {
    final ids = <String>[];
    for (final bank in ['Bank A', 'Bank B', 'Bank C', 'Bank D']) {
      final inv = await notifier().addInvestment(
        name: 'At $bank',
        type: InvestmentType.fixedDeposit,
        currency: 'INR',
        platform: bank,
      );
      ids.add(inv.id);
      await repo.setHandoverDetails(
        inv.id,
        HandoverDetails(
          accountLast4: bank.substring(5) * 4,
          contact: '€' * HandoverDetails.maxTextLength, // 600 bytes
        ),
      );
    }
    await notifier().mergeInvestments(ids, 'All');
    final notes = repo.investments.single.notes!;
    expect(utf8.encode(notes).length, lessThanOrEqualTo(2000));
    for (final last4 in ['BBBB', 'CCCC', 'DDDD']) {
      expect(notes, contains('account ending $last4'));
    }
    // Three contacts do not fit: the last source keeps its account only.
    expect(notes, contains('account ending DDDD'));
    expect(notes, isNot(contains('account ending DDDD; contact')));
  });
}
