// Handover details on an existing investment are written only by
// setHandoverDetails. An edit made from an older copy must not send them back
// (it would undo details saved since on another device), and a save that the
// server rejects after the offline timeout must still be reported.
//
// ignore_for_file: subtype_of_sealed_class
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/features/investment/data/repositories/firestore_investment_repository.dart';
import 'package:inv_tracker/features/investment/domain/entities/handover_details.dart';
import 'package:inv_tracker/features/investment/domain/entities/investment_entity.dart';

class _Store extends Fake implements FirebaseFirestore {
  final updates = <String, List<Map<String, dynamic>>>{};

  /// Each document as the server holds it after the updates so far.
  final docs = <String, Map<String, dynamic>>{};

  /// Completes the pending server answer of every write.
  Completer<void> serverAnswer = Completer<void>()..complete();

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _Collection(this, path);
}

class _Collection extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  _Collection(this.store, this.name);
  final _Store store;
  final String name;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      name == 'users' ? _UserDoc(store) : _Doc(store, '$name/$path');
}

class _UserDoc extends Fake implements DocumentReference<Map<String, dynamic>> {
  _UserDoc(this.store);
  final _Store store;

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _Collection(store, path);
}

class _Doc extends Fake implements DocumentReference<Map<String, dynamic>> {
  _Doc(this.store, this.path);
  final _Store store;
  @override
  final String path;

  @override
  Future<void> update(Map<Object, Object?> data) async {
    store.updates
        .putIfAbsent(path, () => [])
        .add(data.map((k, v) => MapEntry(k.toString(), v)));
    final doc = store.docs.putIfAbsent(path, () => {});
    data.forEach((k, v) => doc[k.toString()] = v);
    await store.serverAnswer.future;
  }
}

InvestmentEntity _inv() => InvestmentEntity(
  id: 'inv-1',
  name: 'FD',
  type: InvestmentType.fixedDeposit,
  status: InvestmentStatus.open,
  createdAt: DateTime(2024),
  updatedAt: DateTime(2024),
  currency: 'INR',
  // The copy the edit started from.
  handover: const HandoverDetails(nominee: 'Old nominee'),
);

Iterable<String> _handoverKeys(Map<String, dynamic> data) =>
    data.keys.where(HandoverDetails.firestoreKeys.contains);

void main() {
  late _Store store;
  late List<Object> rejected;
  late FirestoreInvestmentRepository repository;

  setUp(() {
    store = _Store();
    rejected = [];
    repository = FirestoreInvestmentRepository(
      firestore: store,
      userId: 'uid-1',
      baseCurrency: () => 'INR',
      onWriteRejected: rejected.add,
    );
  });

  test('an edit leaves the stored handover details alone', () async {
    await repository.updateInvestment(_inv());
    await repository.updateInvestment(_inv(), preserveCurrentValue: true);
    final writes = store.updates['investments/inv-1']!;
    expect(writes, hasLength(2));
    for (final w in writes) {
      expect(_handoverKeys(w), isEmpty);
      expect(w['name'], 'FD');
    }
  });

  test(
    'details saved on another device survive an edit from an older copy',
    () async {
      // This device read the investment with the old details (see _inv); then
      // another device saved new ones; then this device saves an edit.
      const newer = HandoverDetails(
        nominee: 'New nominee',
        accountLast4: '4321',
      );
      await repository.setHandoverDetails('inv-1', newer);
      await repository.updateInvestment(_inv());

      final doc = store.docs['investments/inv-1']!;
      expect(doc['name'], 'FD');
      expect(HandoverDetails.fromMap(doc), newer);
    },
  );

  test('an archived edit leaves them alone too', () async {
    await repository.updateArchivedInvestment(_inv());
    final write = store.updates.values.single.single;
    expect(_handoverKeys(write), isEmpty);
  });

  test('setHandoverDetails writes all four fields', () async {
    await repository.setHandoverDetails(
      'inv-1',
      const HandoverDetails(nominee: 'Meera'),
    );
    final write = store.updates['investments/inv-1']!.single;
    expect(_handoverKeys(write).toSet(), HandoverDetails.firestoreKeys.toSet());
    expect(write[HandoverDetails.nomineeKey], 'Meera');
  });

  test('a save rejected after the offline timeout is reported', () {
    fakeAsync((async) {
      store.serverAnswer = Completer<void>();
      var done = false;
      unawaited(
        repository
            .setHandoverDetails('inv-1', const HandoverDetails(nominee: 'M'))
            .then((_) => done = true),
      );
      async.elapse(const Duration(seconds: 4));
      expect(done, isTrue, reason: 'offline, the save counts once cached');
      expect(rejected, isEmpty);

      store.serverAnswer.completeError(
        FirebaseException(plugin: 'cloud_firestore', code: 'not-found'),
      );
      async.flushMicrotasks();
      expect(rejected.single, isA<FirebaseException>());
    });
  });
}
