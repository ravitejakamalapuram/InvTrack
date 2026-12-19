// The "Recently deleted" bin: an investment moves there instead of being
// deleted, stays 30 days, can be restored, and is purged afterwards.
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/repositories/investment_repository.dart';
import 'package:inv_tracker/features/investment/presentation/screens/recently_deleted_screen.dart';

import 'data/repositories/mock_investment_repository.dart';

InvestmentEntity _inv(String id, {bool archived = false}) => InvestmentEntity(
  id: id,
  name: 'FD $id',
  type: InvestmentType.fixedDeposit,
  status: InvestmentStatus.open,
  createdAt: DateTime(2026, 1, 1),
  updatedAt: DateTime(2026, 1, 1),
  currency: 'INR',
  isArchived: archived,
);

void main() {
  group('bin, with the in-memory repository', () {
    late FakeInvestmentRepository repo;
    setUp(() async {
      repo = FakeInvestmentRepository();
      await repo.createInvestment(_inv('a'));
    });

    test('moveToBin hides it from active and archived lists', () async {
      await repo.moveToBin('a');
      expect(await repo.getAllInvestments(), isEmpty);
      expect(await repo.watchArchivedInvestments().first, isEmpty);
      final binned = await repo.watchDeletedInvestments().first;
      expect(binned.single.id, 'a');
      expect(binned.single.deletedAt, isNotNull);
    });

    test('restore of an active one puts it back active', () async {
      await repo.moveToBin('a');
      expect(await repo.restoreDeletedInvestment('a'), RestoreOutcome.active);
      expect((await repo.getAllInvestments()).single.deletedAt, isNull);
      expect(await repo.watchDeletedInvestments().first, isEmpty);
    });

    test('restore of an archived one puts it back in the archive', () async {
      await repo.archiveInvestment('a');
      await repo.moveToBin('a');
      expect(await repo.restoreDeletedInvestment('a'), RestoreOutcome.archive);
      expect(
        await repo.restoreDeletedInvestment('gone'),
        RestoreOutcome.notFound,
      );
      expect(await repo.getAllInvestments(), isEmpty);
      expect((await repo.watchArchivedInvestments().first).single.id, 'a');
    });

    test('purge removes only what is older than 30 days', () async {
      await repo.moveToBin('a');
      final now = DateTime.now();
      expect(await repo.purgeExpiredDeletedInvestments(now), isEmpty);
      final purged = await repo.purgeExpiredDeletedInvestments(
        now.add(InvestmentEntity.binRetention + const Duration(days: 1)),
      );
      expect(purged, ['a']);
      expect(await repo.watchDeletedInvestments().first, isEmpty);
    });
  });

  group('days left', () {
    test('counts whole days to the purge date and never goes below 0', () {
      final deleted = DateTime(2026, 12, 1);
      final inv = _inv('a').copyWith(deletedAt: deleted);
      expect(inv.purgeAt, DateTime(2026, 12, 31));
      expect(RecentlyDeletedScreen.daysLeft(inv, deleted), 30);
      expect(
        RecentlyDeletedScreen.daysLeft(inv, DateTime(2026, 12, 30, 12)),
        1,
      );
      expect(RecentlyDeletedScreen.daysLeft(inv, DateTime(2027, 2, 1)), 0);
    });
  });
}
