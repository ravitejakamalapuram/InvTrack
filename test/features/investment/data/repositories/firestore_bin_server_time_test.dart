// The "deleted at" date of a binned investment comes from the Firestore
// server, not the phone clock, so a wrong phone clock can neither purge an
// investment early nor keep it in the bin for good. While the write has not
// reached the server, the local snapshot carries `deletedAt: null`; readers
// must still treat the investment as binned.
//
// ignore_for_file: subtype_of_sealed_class
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:inv_tracker/features/investment/data/repositories/firestore_investment_repository.dart';
import 'package:mocktail/mocktail.dart';

class _MockFirestore extends Mock implements FirebaseFirestore {}

class _MockCollection extends Mock
    implements CollectionReference<Map<String, dynamic>> {}

class _MockDoc extends Mock implements DocumentReference<Map<String, dynamic>> {
  _MockDoc([this.id = '']);

  @override
  final String id;
}

class _MockDocSnapshot extends Mock
    implements DocumentSnapshot<Map<String, dynamic>> {}

class _MockQuery extends Mock implements Query<Map<String, dynamic>> {}

class _MockQuerySnapshot extends Mock
    implements QuerySnapshot<Map<String, dynamic>> {}

class _MockQueryDoc extends Mock
    implements QueryDocumentSnapshot<Map<String, dynamic>> {}

class _MockBatch extends Mock implements WriteBatch {}

void main() {
  const uid = 'user-1';
  const id = 'inv-1';
  late _MockFirestore firestore;
  late Map<String, _MockCollection> collections;
  late Map<String, _MockDoc> docs;
  late FirestoreInvestmentRepository repository;
  late List<Map<String, dynamic>> setsToArchive;

  _MockDoc docAt(String collection, String docId) =>
      docs.putIfAbsent('$collection/$docId', () => _MockDoc(docId));

  _MockDocSnapshot snapshotOf(Map<String, dynamic>? data, String path) {
    final snapshot = _MockDocSnapshot();
    when(() => snapshot.exists).thenReturn(data != null);
    when(() => snapshot.data()).thenReturn(data);
    when(() => snapshot.id).thenReturn(id);
    return snapshot;
  }

  /// The fields the mapper needs, plus [extra].
  Map<String, dynamic> investmentDoc(String name, Map<String, dynamic> extra) =>
      {
        'name': name,
        'type': 'fixedDeposit',
        'status': 'open',
        'createdAt': Timestamp.fromDate(DateTime(2026)),
        ...extra,
      };

  _MockQueryDoc queryDocOf(Map<String, dynamic> data) {
    final doc = _MockQueryDoc();
    when(() => doc.id).thenReturn(id);
    when(() => doc.data()).thenReturn(data);
    return doc;
  }

  void stubArchiveListener(List<Map<String, dynamic>> documents) {
    final query = _MockQuery();
    final snapshot = _MockQuerySnapshot();
    final queryDocs = documents.map(queryDocOf).toList();
    when(() => snapshot.docs).thenReturn(queryDocs);
    when(
      () => collections['archivedInvestments']!.orderBy(
        'createdAt',
        descending: true,
      ),
    ).thenReturn(query);
    when(() => query.snapshots()).thenAnswer((_) => Stream.value(snapshot));
  }

  setUpAll(() {
    registerFallbackValue(_MockDoc());
    registerFallbackValue(<String, dynamic>{});
    registerFallbackValue(const GetOptions());
  });

  setUp(() {
    firestore = _MockFirestore();
    final users = _MockCollection();
    final userDoc = _MockDoc();
    docs = {};
    setsToArchive = [];
    collections = {
      for (final name in [
        'investments',
        'cashflows',
        'archivedInvestments',
        'archivedCashflows',
      ])
        name: _MockCollection(),
    };
    when(() => firestore.collection('users')).thenReturn(users);
    when(() => users.doc(uid)).thenReturn(userDoc);
    collections.forEach((name, collection) {
      when(() => userDoc.collection(name)).thenReturn(collection);
      when(
        () => collection.doc(any()),
      ).thenAnswer((i) => docAt(name, i.positionalArguments.first as String));
    });
    when(() => firestore.batch()).thenAnswer((_) {
      final batch = _MockBatch();
      when(
        () => batch.set<Map<String, dynamic>>(any(), any(), any()),
      ).thenAnswer((i) {
        final ref = i.positionalArguments.first as DocumentReference;
        if (ref == docAt('archivedInvestments', id)) {
          setsToArchive.add(i.positionalArguments[1] as Map<String, dynamic>);
        }
      });
      when(() => batch.delete(any())).thenAnswer((_) {});
      when(batch.commit).thenAnswer((_) async {});
      return batch;
    });
    // No cash flows: only the investment itself moves.
    final noFlows = _MockQuerySnapshot();
    when(() => noFlows.docs).thenReturn([]);
    for (final name in ['cashflows']) {
      final query = _MockQuery();
      when(() => query.get(any())).thenAnswer((_) async => noFlows);
      when(
        () => collections[name]!.where('investmentId', isEqualTo: id),
      ).thenReturn(query);
    }
    repository = FirestoreInvestmentRepository(
      firestore: firestore,
      userId: uid,
      baseCurrency: () => 'INR',
    );
  });

  group('moveToBin writes the server time', () {
    test('an active investment is stamped with a server timestamp, never '
        'the phone clock', () async {
      when(
        docAt('investments', id).get,
      ).thenAnswer((_) async => snapshotOf({'name': 'FD'}, 'investments'));

      expect(await repository.moveToBin(id), isTrue);

      expect(setsToArchive, hasLength(1));
      expect(setsToArchive.single['deletedAt'], FieldValue.serverTimestamp());
      expect(setsToArchive.single['deletedFromArchive'], isFalse);
    });

    test('an already archived investment is stamped with a server '
        'timestamp, never the phone clock', () async {
      when(
        docAt('investments', id).get,
      ).thenAnswer((_) async => snapshotOf(null, 'investments'));
      when(docAt('archivedInvestments', id).get).thenAnswer(
        (_) async => snapshotOf({'name': 'FD'}, 'archivedInvestments'),
      );
      Map<Object, Object?>? update;
      when(() => docAt('archivedInvestments', id).update(any())).thenAnswer((
        i,
      ) async {
        update = i.positionalArguments.first as Map<Object, Object?>;
      });

      expect(await repository.moveToBin(id), isTrue);

      expect(update!['deletedAt'], FieldValue.serverTimestamp());
      expect(update!['deletedFromArchive'], isTrue);
    });
  });

  group('a pending server timestamp reads as null before the server answers', () {
    // Firestore returns `deletedAt: null` for a write still waiting for the
    // server's time, and leaves the field out altogether when it was never set.
    test('the bin lists it, with a date', () async {
      stubArchiveListener([
        investmentDoc('FD', {'deletedAt': null, 'deletedFromArchive': false}),
      ]);

      final binned = await repository.watchDeletedInvestments().first;

      expect(binned, hasLength(1));
      expect(binned.single.deletedAt, isNotNull);
    });

    test('the archive list does not show it', () async {
      stubArchiveListener([
        investmentDoc('FD', {'deletedAt': null, 'deletedFromArchive': false}),
        investmentDoc('Bond', {}),
      ]);

      final archived = await repository.watchArchivedInvestments().first;

      expect(archived.map((i) => i.name), ['Bond']);
    });

    test(
      'the bin does not list an investment that was never deleted',
      () async {
        stubArchiveListener([investmentDoc('Bond', {})]);

        expect(await repository.watchDeletedInvestments().first, isEmpty);
      },
    );

    test('deleting it again before the server answers does nothing', () async {
      when(
        docAt('investments', id).get,
      ).thenAnswer((_) async => snapshotOf(null, 'investments'));
      when(docAt('archivedInvestments', id).get).thenAnswer(
        (_) async => snapshotOf(
          investmentDoc('FD', {'deletedAt': null}),
          'archivedInvestments',
        ),
      );

      expect(await repository.moveToBin(id), isFalse);
      verifyNever(() => docAt('archivedInvestments', id).update(any()));
    });
  });
}
