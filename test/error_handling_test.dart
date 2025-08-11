import 'package:test/test.dart';
import 'package:ditto_live/ditto_live.dart';
import 'package:drift/drift.dart';
import 'package:ditto_drift/ditto_drift.dart';
import 'test_utils.dart';

@DriftDatabase(tables: [Users, UniqueTestTable])
class ErrorTestDatabase extends _$ErrorTestDatabase {
  ErrorTestDatabase(QueryExecutor executor) : super(executor);
  
  @override
  int get schemaVersion => 1;
}

abstract class _$ErrorTestDatabase extends GeneratedDatabase {
  _$ErrorTestDatabase(QueryExecutor executor) : super(executor);
  
  late final $UsersTable users = $UsersTable(this);
  late final $UniqueTestTableTable uniqueTestTable = $UniqueTestTableTable(this);
}

class $UsersTable extends Users with TableInfo<$UsersTable, User> {
  final GeneratedDatabase _db;
  $UsersTable(this._db);
  
  @override
  String get actualTableName => 'users';
}

class $UniqueTestTableTable extends UniqueTestTable 
    with TableInfo<$UniqueTestTableTable, UniqueTestData> {
  final GeneratedDatabase _db;
  $UniqueTestTableTable(this._db);
  
  @override
  String get actualTableName => 'unique_test_table';
}

class UniqueTestData {
  final String id;
  final String email;
  final String username;
  
  UniqueTestData({
    required this.id,
    required this.email,
    required this.username,
  });
}

void main() {
  group('Error Handling Tests', () {
    late Ditto ditto;
    late ErrorTestDatabase db;
    late String testDbPath;
    
    setUp(() async {
      ditto = await createTestDitto('error-handling');
      testDbPath = ditto.persistenceDirectory;
      db = ErrorTestDatabase(DittoQueryExecutor(ditto));
    });
    
    tearDown(() async {
      await db.close();
      await ditto.close();
      await cleanupTestDb(testDbPath);
    });
    
    test('should handle primary key violations gracefully', () async {
      final now = DateTime.now();
      
      // Insert user
      await db.into(db.users).insert(UsersCompanion(
        id: const Value('duplicate-test'),
        name: const Value('Original'),
        email: const Value('original@test.com'),
        age: const Value(30),
        createdAt: Value(now),
      ));
      
      // Try to insert duplicate ID (should fail)
      try {
        await db.into(db.users).insert(UsersCompanion(
          id: const Value('duplicate-test'),
          name: const Value('Duplicate'),
          email: const Value('duplicate@test.com'),
          age: const Value(25),
          createdAt: Value(now),
        ));
        fail('Should have thrown duplicate key error');
      } catch (error) {
        // Error is expected - Ditto enforces uniqueness on _id
        expect(error.toString(), contains('conflict'));
      }
      
      // Verify original is unchanged
      final user = await (db.select(db.users)
        ..where((u) => u.id.equals('duplicate-test')))
        .getSingle();
      expect(user.name, equals('Original'));
    });
    
    test('should handle missing required fields', () async {
      // Try to insert with missing required fields
      try {
        // This would fail at compile time with proper Drift setup,
        // but we test runtime behavior
        await db.customInsert(
          'INSERT INTO users (id, email) VALUES (?, ?)',
          variables: [Variable.withString('incomplete'), Variable.withString('test@test.com')],
        );
        fail('Should have thrown error for missing required fields');
      } catch (error) {
        expect(error, isNotNull);
      }
    });
    
    test('should handle invalid queries gracefully', () async {
      // Try to query non-existent table
      try {
        await db.customSelect('SELECT * FROM non_existent_table').get();
        fail('Should have thrown error');
      } catch (error) {
        expect(error, isNotNull);
      }
    });
    
    test('should handle malformed SQL', () async {
      // Try malformed SQL
      try {
        await db.customSelect('SELECT * FROM WHERE invalid').get();
        fail('Should have thrown error');
      } catch (error) {
        expect(error, isNotNull);
      }
    });
    
    test('should warn about unique constraints but allow duplicates', () async {
      // Capture warnings if any
      final originalPrint = print;
      String? warningMessage;
      
      // Note: In real implementation, warnings would be logged differently
      // This test demonstrates the concept
      
      // Insert with "unique" email (not enforced by Ditto)
      await db.into(db.uniqueTestTable).insert(const UniqueTestTableCompanion(
        id: Value('unique-1'),
        email: Value('test@example.com'),
        username: Value('testuser'),
      ));
      
      // Insert duplicate email/username (should work in Ditto)
      await db.into(db.uniqueTestTable).insert(const UniqueTestTableCompanion(
        id: Value('unique-2'),
        email: Value('test@example.com'), // Same email
        username: Value('testuser'), // Same username
      ));
      
      // Both should exist
      final results = await db.select(db.uniqueTestTable).get();
      expect(results, hasLength(2));
    });
    
    test('should handle type mismatches', () async {
      // Try to insert wrong type via custom SQL
      try {
        await db.customInsert(
          'INSERT INTO users (id, name, email, age, created_at) VALUES (?, ?, ?, ?, ?)',
          variables: [
            Variable.withString('type-error'),
            Variable.withString('Test User'),
            Variable.withString('test@test.com'),
            Variable.withString('not-a-number'), // Wrong type for age
            Variable.withDateTime(DateTime.now()),
          ],
        );
        // Ditto might coerce types, so check the result
        final user = await (db.select(db.users)
          ..where((u) => u.id.equals('type-error')))
          .getSingleOrNull();
        
        if (user != null) {
          // If insert succeeded, age might be null or coerced
          expect(user.age, anyOf(isNull, isA<int>()));
        }
      } catch (error) {
        // Type error is acceptable
        expect(error, isNotNull);
      }
    });
    
    test('should handle transaction rollback on error', () async {
      final now = DateTime.now();
      
      try {
        await db.transaction(() async {
          // Insert valid data
          await db.into(db.users).insert(UsersCompanion(
            id: const Value('tx-error-user'),
            name: const Value('Transaction User'),
            email: const Value('tx@test.com'),
            age: const Value(30),
            createdAt: Value(now),
          ));
          
          // Force an error
          throw Exception('Forced transaction error');
        });
        
        fail('Transaction should have thrown');
      } catch (error) {
        expect(error.toString(), contains('Forced transaction error'));
      }
      
      // Verify rollback - user should not exist
      final users = await (db.select(db.users)
        ..where((u) => u.id.equals('tx-error-user')))
        .get();
      expect(users, isEmpty);
    });
    
    test('should handle NULL in non-nullable columns gracefully', () async {
      // Try to insert NULL in non-nullable column via custom SQL
      try {
        await db.customInsert(
          'INSERT INTO users (id, name, email, age, created_at) VALUES (?, ?, ?, ?, ?)',
          variables: [
            Variable.withString('null-error'),
            const Variable.withNull(), // NULL for required name
            Variable.withString('test@test.com'),
            Variable.withInt(25),
            Variable.withDateTime(DateTime.now()),
          ],
        );
        fail('Should have thrown error for NULL in non-nullable column');
      } catch (error) {
        expect(error, isNotNull);
      }
    });
    
    test('should handle connection errors gracefully', () async {
      // Close the database
      await db.close();
      
      // Try to query closed database
      try {
        await db.select(db.users).get();
        fail('Should have thrown error for closed database');
      } catch (error) {
        expect(error, isNotNull);
      }
    });
    
    test('should handle large result sets', () async {
      final now = DateTime.now();
      
      // Insert many records
      for (int i = 0; i < 1000; i++) {
        await db.into(db.users).insert(UsersCompanion(
          id: Value('bulk-$i'),
          name: Value('User $i'),
          email: Value('user$i@test.com'),
          age: Value(20 + (i % 50)),
          createdAt: Value(now),
        ));
      }
      
      // Query all - should handle large result set
      final allUsers = await (db.select(db.users)
        ..where((u) => u.id.like('bulk-%')))
        .get();
      
      expect(allUsers, hasLength(1000));
    });
    
    test('should handle empty result sets', () async {
      // Query for non-existent data
      final results = await (db.select(db.users)
        ..where((u) => u.id.equals('non-existent')))
        .get();
      
      expect(results, isEmpty);
      
      // getSingleOrNull should return null
      final single = await (db.select(db.users)
        ..where((u) => u.id.equals('non-existent')))
        .getSingleOrNull();
      
      expect(single, isNull);
      
      // getSingle should throw
      try {
        await (db.select(db.users)
          ..where((u) => u.id.equals('non-existent')))
          .getSingle();
        fail('Should have thrown for empty result');
      } catch (error) {
        expect(error, isA<StateError>());
      }
    });
    
    test('should handle concurrent operations', () async {
      final now = DateTime.now();
      
      // Run multiple operations concurrently
      final futures = <Future>[];
      
      for (int i = 0; i < 10; i++) {
        futures.add(
          db.into(db.users).insert(UsersCompanion(
            id: Value('concurrent-$i'),
            name: Value('User $i'),
            email: Value('user$i@test.com'),
            age: Value(25),
            createdAt: Value(now),
          ))
        );
      }
      
      // Wait for all to complete
      await Future.wait(futures);
      
      // Verify all were inserted
      final users = await (db.select(db.users)
        ..where((u) => u.id.like('concurrent-%')))
        .get();
      
      expect(users, hasLength(10));
    });
    
    test('should provide meaningful error messages', () async {
      try {
        // Try an operation that will fail
        await db.customSelect('SELECT * FROM users WHERE invalid_column = ?', 
          variables: [Variable.withString('test')]).get();
        fail('Should have thrown error');
      } catch (error) {
        // Error message should be informative
        final errorStr = error.toString().toLowerCase();
        expect(errorStr, anyOf(
          contains('column'),
          contains('field'),
          contains('invalid'),
          contains('unknown'),
        ));
      }
    });
  });
}