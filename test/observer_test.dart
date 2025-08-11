import 'dart:async';
import 'package:test/test.dart';
import 'package:ditto_live/ditto_live.dart';
import 'package:drift/drift.dart';
import 'package:ditto_drift/ditto_drift.dart';
import 'test_utils.dart';

@DriftDatabase(tables: [Users])
class ObserverTestDatabase extends _$ObserverTestDatabase {
  ObserverTestDatabase(QueryExecutor executor) : super(executor);
  
  @override
  int get schemaVersion => 1;
}

abstract class _$ObserverTestDatabase extends GeneratedDatabase {
  _$ObserverTestDatabase(QueryExecutor executor) : super(executor);
  
  late final $UsersTable users = $UsersTable(this);
}

class $UsersTable extends Users with TableInfo<$UsersTable, User> {
  final GeneratedDatabase _db;
  $UsersTable(this._db);
  
  @override
  String get actualTableName => 'users';
}

void main() {
  group('Real-time Observation Tests', () {
    late Ditto ditto;
    late ObserverTestDatabase db;
    late String testDbPath;
    
    setUp(() async {
      ditto = await createTestDitto('observer');
      testDbPath = ditto.persistenceDirectory;
      db = ObserverTestDatabase(DittoQueryExecutor(ditto));
    });
    
    tearDown(() async {
      await db.close();
      await ditto.close();
      await cleanupTestDb(testDbPath);
    });
    
    test('should observe query changes via Stream', () async {
      final now = DateTime.now();
      final observedData = <List<User>>[];
      
      // Start observing users table
      final stream = (db.select(db.users)
        ..where((u) => u.id.like('observe-%')))
        .watch();
      
      final subscription = stream.listen((data) {
        observedData.add(data);
      });
      
      // Wait for initial emission
      await Future.delayed(const Duration(milliseconds: 100));
      
      // Insert data that should trigger the observer
      await db.into(db.users).insert(UsersCompanion(
        id: const Value('observe-1'),
        name: const Value('Observable User'),
        email: const Value('observe@test.com'),
        age: const Value(25),
        createdAt: Value(now),
      ));
      
      // Wait for update
      await Future.delayed(const Duration(milliseconds: 200));
      
      // Verify we got updates
      expect(observedData.length, greaterThanOrEqualTo(2));
      
      // Initial should be empty
      expect(observedData.first, isEmpty);
      
      // After insert should have one user
      final lastUpdate = observedData.last;
      expect(lastUpdate, hasLength(1));
      expect(lastUpdate[0].name, equals('Observable User'));
      
      await subscription.cancel();
    });
    
    test('should support multiple observers', () async {
      final now = DateTime.now();
      final observer1Data = <List<User>>[];
      final observer2Data = <List<User>>[];
      
      // Create two observers with different queries
      final stream1 = (db.select(db.users)
        ..where((u) => u.age.equals(30)))
        .watch();
      
      final stream2 = (db.select(db.users)
        ..where((u) => u.age.equals(40)))
        .watch();
      
      final sub1 = stream1.listen((data) {
        observer1Data.add(data);
      });
      
      final sub2 = stream2.listen((data) {
        observer2Data.add(data);
      });
      
      // Wait for initial emissions
      await Future.delayed(const Duration(milliseconds: 100));
      
      // Insert data for observer1
      await db.into(db.users).insert(UsersCompanion(
        id: const Value('multi-observe-1'),
        name: const Value('User 30'),
        email: const Value('user30@test.com'),
        age: const Value(30),
        createdAt: Value(now),
      ));
      
      // Insert data for observer2
      await db.into(db.users).insert(UsersCompanion(
        id: const Value('multi-observe-2'),
        name: const Value('User 40'),
        email: const Value('user40@test.com'),
        age: const Value(40),
        createdAt: Value(now),
      ));
      
      // Wait for updates
      await Future.delayed(const Duration(milliseconds: 200));
      
      // Verify each observer only received relevant data
      expect(observer1Data.length, greaterThanOrEqualTo(2));
      expect(observer1Data.last, hasLength(1));
      expect(observer1Data.last[0].age, equals(30));
      
      expect(observer2Data.length, greaterThanOrEqualTo(2));
      expect(observer2Data.last, hasLength(1));
      expect(observer2Data.last[0].age, equals(40));
      
      await sub1.cancel();
      await sub2.cancel();
    });
    
    test('should handle observer cancellation', () async {
      final now = DateTime.now();
      int callCount = 0;
      
      final stream = (db.select(db.users)
        ..where((u) => u.id.like('cancel-%')))
        .watch();
      
      final subscription = stream.listen((_) {
        callCount++;
      });
      
      // Wait for initial emission
      await Future.delayed(const Duration(milliseconds: 100));
      final initialCount = callCount;
      
      // Cancel the observer
      await subscription.cancel();
      
      // Insert data - should not trigger callback
      await db.into(db.users).insert(UsersCompanion(
        id: const Value('cancel-1'),
        name: const Value('Should Not Trigger'),
        email: const Value('cancel@test.com'),
        age: const Value(50),
        createdAt: Value(now),
      ));
      
      // Wait to ensure no callback
      await Future.delayed(const Duration(milliseconds: 200));
      
      // Should only have initial callback
      expect(callCount, equals(initialCount));
    });
    
    test('should observe updates to existing records', () async {
      final now = DateTime.now();
      final observedData = <List<User>>[];
      
      // Insert initial user
      await db.into(db.users).insert(UsersCompanion(
        id: const Value('update-observe'),
        name: const Value('Original Name'),
        email: const Value('original@test.com'),
        age: const Value(25),
        createdAt: Value(now),
      ));
      
      // Start observing
      final stream = (db.select(db.users)
        ..where((u) => u.id.equals('update-observe')))
        .watch();
      
      final subscription = stream.listen((data) {
        observedData.add(data);
      });
      
      // Wait for initial emission
      await Future.delayed(const Duration(milliseconds: 100));
      
      // Update the user
      await (db.update(db.users)
        ..where((u) => u.id.equals('update-observe')))
        .write(const UsersCompanion(
          name: Value('Updated Name'),
          age: Value(26),
        ));
      
      // Wait for update
      await Future.delayed(const Duration(milliseconds: 200));
      
      // Should have initial and updated data
      expect(observedData.length, greaterThanOrEqualTo(2));
      
      // Check initial data
      expect(observedData.first[0].name, equals('Original Name'));
      expect(observedData.first[0].age, equals(25));
      
      // Check updated data
      expect(observedData.last[0].name, equals('Updated Name'));
      expect(observedData.last[0].age, equals(26));
      
      await subscription.cancel();
    });
    
    test('should observe deletions', () async {
      final now = DateTime.now();
      final observedData = <List<User>>[];
      
      // Insert initial users
      await db.into(db.users).insert(UsersCompanion(
        id: const Value('delete-observe-1'),
        name: const Value('User 1'),
        email: const Value('user1@test.com'),
        age: const Value(30),
        createdAt: Value(now),
      ));
      
      await db.into(db.users).insert(UsersCompanion(
        id: const Value('delete-observe-2'),
        name: const Value('User 2'),
        email: const Value('user2@test.com'),
        age: const Value(30),
        createdAt: Value(now),
      ));
      
      // Start observing
      final stream = (db.select(db.users)
        ..where((u) => u.id.like('delete-observe-%')))
        .watch();
      
      final subscription = stream.listen((data) {
        observedData.add(data);
      });
      
      // Wait for initial emission
      await Future.delayed(const Duration(milliseconds: 100));
      
      // Delete one user
      await (db.delete(db.users)
        ..where((u) => u.id.equals('delete-observe-1')))
        .go();
      
      // Wait for update
      await Future.delayed(const Duration(milliseconds: 200));
      
      // Should have initial (2 users) and after delete (1 user)
      expect(observedData.length, greaterThanOrEqualTo(2));
      expect(observedData.first, hasLength(2));
      expect(observedData.last, hasLength(1));
      expect(observedData.last[0].id, equals('delete-observe-2'));
      
      await subscription.cancel();
    });
    
    test('should handle complex query observations', () async {
      final now = DateTime.now();
      final observedData = <List<User>>[];
      
      // Start observing complex query
      final stream = (db.select(db.users)
        ..where((u) => u.age.isBiggerThan(const Constant(25)) & 
                       u.email.like('%complex%'))
        ..orderBy([(u) => OrderingTerm.desc(u.age)])
        ..limit(3))
        .watch();
      
      final subscription = stream.listen((data) {
        observedData.add(data);
      });
      
      // Wait for initial emission
      await Future.delayed(const Duration(milliseconds: 100));
      
      // Insert matching users
      for (int i = 1; i <= 5; i++) {
        await db.into(db.users).insert(UsersCompanion(
          id: Value('complex-$i'),
          name: Value('Complex User $i'),
          email: Value('complex$i@test.com'),
          age: Value(25 + i),
          createdAt: Value(now),
        ));
      }
      
      // Wait for updates
      await Future.delayed(const Duration(milliseconds: 300));
      
      // Should have updates
      expect(observedData.length, greaterThanOrEqualTo(2));
      
      // Check final state - should have top 3 by age
      final finalData = observedData.last;
      expect(finalData, hasLength(3));
      expect(finalData[0].age, equals(30)); // Highest age
      expect(finalData[1].age, equals(29));
      expect(finalData[2].age, equals(28));
      
      await subscription.cancel();
    });
    
    test('should support watchSingle for single record', () async {
      final now = DateTime.now();
      final observedData = <User?>[];
      
      // Insert initial user
      await db.into(db.users).insert(UsersCompanion(
        id: const Value('single-observe'),
        name: const Value('Single User'),
        email: const Value('single@test.com'),
        age: const Value(35),
        createdAt: Value(now),
      ));
      
      // Watch single record
      final stream = (db.select(db.users)
        ..where((u) => u.id.equals('single-observe')))
        .watchSingleOrNull();
      
      final subscription = stream.listen((data) {
        observedData.add(data);
      });
      
      // Wait for initial emission
      await Future.delayed(const Duration(milliseconds: 100));
      
      // Update the user
      await (db.update(db.users)
        ..where((u) => u.id.equals('single-observe')))
        .write(const UsersCompanion(
          age: Value(36),
        ));
      
      // Wait for update
      await Future.delayed(const Duration(milliseconds: 200));
      
      // Delete the user
      await (db.delete(db.users)
        ..where((u) => u.id.equals('single-observe')))
        .go();
      
      // Wait for update
      await Future.delayed(const Duration(milliseconds: 200));
      
      // Should have: initial, updated, null after delete
      expect(observedData.length, greaterThanOrEqualTo(3));
      expect(observedData[0]?.age, equals(35));
      expect(observedData[1]?.age, equals(36));
      expect(observedData.last, isNull);
      
      await subscription.cancel();
    });
    
    test('should handle rapid changes with debouncing', () async {
      final now = DateTime.now();
      final observedData = <List<User>>[];
      
      // Create stream with implicit debouncing through Drift
      final stream = (db.select(db.users)
        ..where((u) => u.id.like('rapid-%')))
        .watch();
      
      final subscription = stream.listen((data) {
        observedData.add(data);
      });
      
      // Wait for initial emission
      await Future.delayed(const Duration(milliseconds: 100));
      
      // Insert multiple items rapidly
      for (int i = 1; i <= 5; i++) {
        await db.into(db.users).insert(UsersCompanion(
          id: Value('rapid-$i'),
          name: Value('Rapid User $i'),
          email: Value('rapid$i@test.com'),
          age: Value(20 + i),
          createdAt: Value(now),
        ));
        // Very small delay between inserts
        await Future.delayed(const Duration(milliseconds: 10));
      }
      
      // Wait for all updates to process
      await Future.delayed(const Duration(milliseconds: 500));
      
      // Should have received updates, but potentially batched
      expect(observedData.length, greaterThanOrEqualTo(2));
      
      // Final state should have all 5 users
      expect(observedData.last, hasLength(5));
      
      await subscription.cancel();
    });
    
    test('should handle errors in stream gracefully', () async {
      final errors = <Object>[];
      final data = <List<User>>[];
      
      // Create a stream that might encounter errors
      final stream = (db.select(db.users)
        ..where((u) => u.id.equals('error-test')))
        .watch();
      
      final subscription = stream.listen(
        (users) => data.add(users),
        onError: (error) => errors.add(error),
      );
      
      // Wait and verify no errors occurred during normal operation
      await Future.delayed(const Duration(milliseconds: 200));
      
      expect(errors, isEmpty);
      expect(data.length, greaterThanOrEqualTo(1));
      
      await subscription.cancel();
    });
  });
}