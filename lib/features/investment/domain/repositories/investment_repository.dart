import 'package:inv_tracker/features/investment/domain/entities/handover_details.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';
import 'package:inv_tracker/features/investment/domain/entities/transaction_entity.dart';

/// Repository for Cash Flow Investment Tracker
///
/// Active and archived data are stored in separate collections for complete isolation.
/// This ensures archived investments can never accidentally be included in calculations.
abstract class InvestmentRepository {
  // ============ ACTIVE INVESTMENTS ============

  /// Watch all active (non-archived) investments (reactive stream)
  Stream<List<InvestmentEntity>> watchAllInvestments();

  /// Watch investments with pagination (optimized for large datasets)
  ///
  /// Returns a stream of paginated investments sorted by creation date descending.
  /// Use [limit] to control page size (default: 50, max: 100).
  /// Use [startAfterInvestmentId] to fetch the next page (provide last investment ID from previous page).
  ///
  /// Example usage:
  /// ```dart
  /// // First page
  /// final page1 = await repo.watchInvestmentsPaginated(limit: 50).first;
  ///
  /// // Second page
  /// final lastId = page1.last.id;
  /// final page2 = await repo.watchInvestmentsPaginated(
  ///   limit: 50,
  ///   startAfterInvestmentId: lastId,
  /// ).first;
  /// ```
  Stream<List<InvestmentEntity>> watchInvestmentsPaginated({
    required int limit,
    String? startAfterInvestmentId,
  });

  /// Watch investments by status (active only)
  Stream<List<InvestmentEntity>> watchInvestmentsByStatus(
    InvestmentStatus status,
  );

  /// Get all active investments
  Future<List<InvestmentEntity>> getAllInvestments();

  /// Get investment by ID (searches active first, then archived)
  Future<InvestmentEntity?> getInvestmentById(String id);

  /// Create a new investment
  Future<void> createInvestment(InvestmentEntity investment);

  /// Update an existing investment.
  ///
  /// With [preserveCurrentValue] the stored current value and its date are
  /// left as they are, whatever [investment] holds: while valuation snapshots
  /// are on, that pair mirrors the latest snapshot, and an edit that read it
  /// earlier must not write a stale copy back.
  Future<void> updateInvestment(
    InvestmentEntity investment, {
    bool preserveCurrentValue = false,
  });

  /// Writes the family handover details of an open investment; empty fields
  /// are cleared. Touches no other field.
  Future<void> setHandoverDetails(String id, HandoverDetails details);

  /// Close an investment
  Future<void> closeInvestment(String id);

  /// Reopen a closed investment
  Future<void> reopenInvestment(String id);

  /// Archive an investment (moves to archived collection)
  Future<void> archiveInvestment(String id);

  /// Unarchive an investment (moves back to active collection)
  Future<void> unarchiveInvestment(String id);

  /// Delete an investment and all its cash flows permanently
  Future<void> deleteInvestment(String id);

  // ============ RECENTLY DELETED (BIN) ============

  /// Moves an investment, active or archived, into the "Recently deleted" bin.
  /// Returns false when there was nothing to move (missing or already binned).
  ///
  /// The bin is the archive collections plus a `deletedAt` date, so nothing
  /// is lost and no new collection exists. Everything else (valuations,
  /// expected payments, documents, goal links) stays as it is until the
  /// investment is deleted for good. Older app versions show a binned
  /// investment as archived.
  Future<bool> moveToBin(String id);

  /// Moves several investments into the bin; returns how many were moved
  /// (those already binned or missing do not count).
  Future<int> bulkMoveToBin(List<String> investmentIds);

  /// Watch the investments in the bin (reactive stream).
  Stream<List<InvestmentEntity>> watchDeletedInvestments();

  /// Takes a binned investment out of the bin: back to where it was before it
  /// was deleted, active or archived. Says where it went, or that there was
  /// nothing to restore (another device may have purged it).
  Future<RestoreOutcome> restoreDeletedInvestment(String id);

  /// Deletes for good every binned investment deleted before
  /// `now - InvestmentEntity.binRetention`, with its dependents. Returns the
  /// ids it purged so the caller can remove their document files. Asks the
  /// server only and re-reads each document before deleting it, so a stale
  /// cache never purges an investment another device has restored; offline it
  /// purges nothing.
  Future<List<String>> purgeExpiredDeletedInvestments(DateTime now);

  // ============ ARCHIVED INVESTMENTS ============

  /// Watch all archived investments (reactive stream), without the ones in
  /// the "Recently deleted" bin.
  Stream<List<InvestmentEntity>> watchArchivedInvestments();

  /// Whether the user has no active and no archived investments.
  ///
  /// Emits false as soon as either collection holds an investment, from the
  /// cache or the server, and true only once the server confirms both are
  /// empty. An empty cache proves nothing (a fresh install offline), so until
  /// the server answers this emits nothing. Only the new-account decision
  /// needs this; lists use [watchAllInvestments] and
  /// [watchArchivedInvestments], which show the cache as it is.
  Stream<bool> watchHasNoInvestments();

  /// The ids of every active and archived investment, as the server has them.
  ///
  /// Emits only when neither collection's snapshot comes from the cache and
  /// neither holds a write of this device that the server has not confirmed
  /// yet, so a partially loaded list can never pass for the whole account.
  /// Emits nothing while offline. Nothing but id-based clean-up should use it;
  /// lists use [watchAllInvestments] and [watchArchivedInvestments].
  Stream<Set<String>> watchServerConfirmedInvestmentIds();

  /// Whether the server holds at least one active or archived investment.
  ///
  /// Reads the server only, never the cache, so an unsynced empty cache
  /// cannot pass for an empty account. Throws when the server cannot be
  /// reached.
  Future<bool> hasAnyInvestmentOnServer();

  /// Get archived investment by ID
  Future<InvestmentEntity?> getArchivedInvestmentById(String id);

  /// Update an archived investment (see [updateInvestment] for
  /// [preserveCurrentValue])
  Future<void> updateArchivedInvestment(
    InvestmentEntity investment, {
    bool preserveCurrentValue = false,
  });

  /// Delete an archived investment permanently
  Future<void> deleteArchivedInvestment(String id);

  // ============ ACTIVE CASH FLOWS ============

  /// Watch all active cash flows (reactive stream for global stats)
  Stream<List<CashFlowEntity>> watchAllCashFlows();

  /// Watch cash flows for an active investment (reactive stream)
  Stream<List<CashFlowEntity>> watchCashFlowsByInvestment(String investmentId);

  /// Watch cash flows in a date range (optimized for reports)
  /// Reduces data transfer by filtering server-side
  Stream<List<CashFlowEntity>> watchCashFlowsInDateRange({
    required DateTime startDate,
    required DateTime endDate,
  });

  /// Get cash flows for an active investment
  Future<List<CashFlowEntity>> getCashFlowsByInvestment(String investmentId);

  /// Get all active cash flows across all investments
  Future<List<CashFlowEntity>> getAllCashFlows();

  /// Get cash flows in a date range (optimized for reports)
  Future<List<CashFlowEntity>> getCashFlowsInDateRange({
    required DateTime startDate,
    required DateTime endDate,
  });

  /// Add a new cash flow
  Future<void> addCashFlow(CashFlowEntity cashFlow);

  /// Update an existing cash flow
  Future<void> updateCashFlow(CashFlowEntity cashFlow);

  /// Delete a cash flow
  Future<void> deleteCashFlow(String id);

  // ============ ARCHIVED CASH FLOWS ============

  /// Watch archived cash flows for an archived investment
  Stream<List<CashFlowEntity>> watchArchivedCashFlowsByInvestment(
    String investmentId,
  );

  /// Get archived cash flows for an archived investment
  Future<List<CashFlowEntity>> getArchivedCashFlowsByInvestment(
    String investmentId,
  );

  // ============ BULK OPERATIONS ============

  /// Bulk import investments with their cash flows in a single batch operation.
  /// This is optimized for importing large amounts of data quickly.
  /// Returns the number of successfully imported items.
  Future<({int investments, int cashFlows})> bulkImport({
    required List<InvestmentEntity> investments,
    required List<CashFlowEntity> cashFlows,
  });

  /// Creates [investment] and, when given, its [firstFlow] in ONE batch, so
  /// that a failure leaves neither and a retry with the same ids leaves exactly
  /// one of each (writing an id again replaces the record).
  ///
  /// Returns true when the server confirmed within the write timeout, and
  /// false when it did not: the write is then pending in the local cache and
  /// syncs when back online. Throws when the write is rejected.
  Future<bool> createInvestmentWithFirstCashFlow(
    InvestmentEntity investment,
    CashFlowEntity? firstFlow,
  );

  /// Saves a renewal (see InvestmentRenewal) in ONE batch: the new term of
  /// [renewed] (start date, tenure, maturity date, rate) and its [payout] and
  /// [reinvest] flows land together or not at all, and a retry with the same
  /// ids leaves exactly one of each. The investment's manual current value is
  /// cleared (it was of the old term); nothing else on it is written.
  ///
  /// Returns true when the server confirmed within the write timeout, and
  /// false when the write is pending in the local cache. Throws when the write
  /// is rejected, or when a flow belongs to another investment.
  Future<bool> renewInvestment(
    InvestmentEntity renewed,
    CashFlowEntity payout,
    CashFlowEntity reinvest,
  );

  /// Bulk delete multiple investments and their cash flows.
  /// This is optimized for deleting multiple items efficiently using batches.
  /// Returns the number of successfully deleted investments.
  Future<int> bulkDelete(List<String> investmentIds);
}

/// Where [InvestmentRepository.restoreDeletedInvestment] put the investment.
enum RestoreOutcome { active, archive, notFound }
