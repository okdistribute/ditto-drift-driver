import 'package:test/test.dart';
import 'package:ditto_live/ditto_live.dart';
import 'package:drift/drift.dart';
import 'package:ditto_drift/ditto_drift.dart';
import 'test_utils.dart';

// Test database class (would normally be generated)
@DriftDatabase(tables: [Users, Posts, Products])
class TestDatabase extends _$TestDatabase {
  TestDatabase(QueryExecutor executor) : super(executor);
  
  @override
  int get schemaVersion => 1;
}

// Stub for generated class (would be created by build_runner)
abstract class _$TestDatabase extends GeneratedDatabase {
  _$TestDatabase(QueryExecutor executor) : super(executor);
  
  late final $UsersTable users = $UsersTable(this);
  late final $PostsTable posts = $PostsTable(this);
  late final $ProductsTable products = $ProductsTable(this);
}

// Table classes (simplified - would be generated)
class $UsersTable extends Users with TableInfo<$UsersTable, User> {
  final GeneratedDatabase _db;
  $UsersTable(this._db);
  
  @override
  String get actualTableName => 'users';
}

class $PostsTable extends Posts with TableInfo<$PostsTable, Post> {
  final GeneratedDatabase _db;
  $PostsTable(this._db);
  
  @override
  String get actualTableName => 'posts';
}

class $ProductsTable extends Products with TableInfo<$ProductsTable, Product> {
  final GeneratedDatabase _db;
  $ProductsTable(this._db);
  
  @override
  String get actualTableName => 'products';
}

void main() {
  group('Ditto Drift Driver Integration Tests', () {
    late Ditto ditto;
    late TestDatabase db;
    late String testDbPath;
    
    setUp(() async {
      // Create test Ditto instance
      ditto = await createTestDitto('integration');
      testDbPath = ditto.persistenceDirectory;
      
      // Create database with Ditto executor
      db = TestDatabase(DittoQueryExecutor(ditto));
    });
    
    tearDown(() async {
      await db.close();
      await ditto.close();
      await cleanupTestDb(testDbPath);
    });
    
    group('Basic CRUD Operations', () {
      test('should insert and select data', () async {
        final userId = 'user-test-1';
        final now = DateTime.now();
        
        // Insert user
        await db.into(db.users).insert(UsersCompanion(
          id: Value(userId),
          name: const Value('John Doe'),
          email: const Value('john@example.com'),
          age: const Value(30),
          createdAt: Value(now),
        ));
        
        // Select all users
        final allUsers = await db.select(db.users).get();
        
        expect(allUsers, hasLength(1));
        expect(allUsers[0].id, equals(userId));
        expect(allUsers[0].name, equals('John Doe'));
        expect(allUsers[0].email, equals('john@example.com'));
        expect(allUsers[0].age, equals(30));
      });
      
      test('should update data', () async {
        final userId = 'user-test-2';
        final now = DateTime.now();
        
        // Insert user
        await db.into(db.users).insert(UsersCompanion(
          id: Value(userId),
          name: const Value('Jane Smith'),
          email: const Value('jane@example.com'),
          age: const Value(25),
          createdAt: Value(now),
        ));
        
        // Update user
        await (db.update(db.users)..where((u) => u.id.equals(userId)))
          .write(const UsersCompanion(
            age: Value(26),
            email: Value('jane.smith@example.com'),
          ));
        
        // Verify update
        final updatedUsers = await (db.select(db.users)
          ..where((u) => u.id.equals(userId)))
          .get();
        
        expect(updatedUsers[0].age, equals(26));
        expect(updatedUsers[0].email, equals('jane.smith@example.com'));
      });
      
      test('should delete data', () async {
        final userId = 'user-test-3';
        final now = DateTime.now();
        
        // Insert user
        await db.into(db.users).insert(UsersCompanion(
          id: Value(userId),
          name: const Value('Delete Me'),
          email: const Value('delete@example.com'),
          age: const Value(40),
          createdAt: Value(now),
        ));
        
        // Verify insertion
        final beforeDelete = await (db.select(db.users)
          ..where((u) => u.id.equals(userId)))
          .get();
        expect(beforeDelete, hasLength(1));
        
        // Delete user
        await (db.delete(db.users)..where((u) => u.id.equals(userId))).go();
        
        // Verify deletion
        final afterDelete = await (db.select(db.users)
          ..where((u) => u.id.equals(userId)))
          .get();
        expect(afterDelete, isEmpty);
      });
    });
    
    group('Complex Queries', () {
      setUp(() async {
        final now = DateTime.now();
        
        // Insert test data
        final users = [
          UsersCompanion(
            id: const Value('u1'),
            name: const Value('Alice'),
            email: const Value('alice@test.com'),
            age: const Value(25),
            createdAt: Value(now),
          ),
          UsersCompanion(
            id: const Value('u2'),
            name: const Value('Bob'),
            email: const Value('bob@test.com'),
            age: const Value(30),
            createdAt: Value(now),
          ),
          UsersCompanion(
            id: const Value('u3'),
            name: const Value('Charlie'),
            email: const Value('charlie@test.com'),
            age: const Value(35),
            createdAt: Value(now),
          ),
          UsersCompanion(
            id: const Value('u4'),
            name: const Value('Alice Cooper'),
            email: const Value('alice.cooper@test.com'),
            age: const Value(40),
            createdAt: Value(now),
          ),
        ];
        
        for (final user in users) {
          await db.into(db.users).insert(user);
        }
      });
      
      test('should filter with WHERE conditions', () async {
        // Find users older than 30
        final olderUsers = await (db.select(db.users)
          ..where((u) => u.age.isBiggerThan(const Constant(30))))
          .get();
        
        expect(olderUsers, hasLength(2));
        final names = olderUsers.map((u) => u.name).toList()..sort();
        expect(names, equals(['Alice Cooper', 'Charlie']));
      });
      
      test('should handle multiple WHERE conditions', () async {
        // Find users named Alice who are older than 30
        final results = await (db.select(db.users)
          ..where((u) => u.name.like('%Alice%') & u.age.isBiggerThan(const Constant(30))))
          .get();
        
        expect(results, hasLength(1));
        expect(results[0].name, equals('Alice Cooper'));
      });
      
      test('should handle LIKE patterns', () async {
        // Find users with 'alice' in email
        final results = await (db.select(db.users)
          ..where((u) => u.email.like('%alice%')))
          .get();
        
        expect(results, hasLength(2));
        final emails = results.map((u) => u.email).toList()..sort();
        expect(emails, equals(['alice.cooper@test.com', 'alice@test.com']));
      });
      
      test('should handle ORDER BY and LIMIT', () async {
        // Get oldest 2 users
        final results = await (db.select(db.users)
          ..orderBy([(u) => OrderingTerm.desc(u.age)])
          ..limit(2))
          .get();
        
        expect(results, hasLength(2));
        expect(results[0].age, equals(40));
        expect(results[1].age, equals(35));
      });
    });
    
    group('NULL Value Handling', () {
      test('should handle NULL values in nullable columns', () async {
        final now = DateTime.now();
        
        // Insert user with NULL age
        await db.into(db.users).insert(UsersCompanion(
          id: const Value('null-test'),
          name: const Value('Null Test'),
          email: const Value('null@test.com'),
          age: const Value.absent(), // NULL
          createdAt: Value(now),
        ));
        
        // Insert product with NULL category
        await db.into(db.products).insert(const ProductsCompanion(
          id: Value('prod-null'),
          name: Value('No Category'),
          price: Value(10.00),
          stock: Value(5),
          category: Value.absent(), // NULL
        ));
        
        // Verify NULL values
        final user = await (db.select(db.users)
          ..where((u) => u.id.equals('null-test')))
          .getSingle();
        expect(user.age, isNull);
        
        final product = await (db.select(db.products)
          ..where((p) => p.id.equals('prod-null')))
          .getSingle();
        expect(product.category, isNull);
      });
      
      test('should filter by NULL values', () async {
        final now = DateTime.now();
        
        // Insert users with and without age
        await db.into(db.users).insert(UsersCompanion(
          id: const Value('with-age'),
          name: const Value('With Age'),
          email: const Value('with@test.com'),
          age: const Value(25),
          createdAt: Value(now),
        ));
        
        await db.into(db.users).insert(UsersCompanion(
          id: const Value('without-age'),
          name: const Value('Without Age'),
          email: const Value('without@test.com'),
          age: const Value.absent(),
          createdAt: Value(now),
        ));
        
        // Find users with NULL age
        final nullAgeUsers = await (db.select(db.users)
          ..where((u) => u.age.isNull()))
          .get();
        
        expect(nullAgeUsers, hasLength(1));
        expect(nullAgeUsers[0].id, equals('without-age'));
        
        // Find users with non-NULL age
        final nonNullAgeUsers = await (db.select(db.users)
          ..where((u) => u.age.isNotNull()))
          .get();
        
        expect(nonNullAgeUsers, hasLength(1));
        expect(nonNullAgeUsers[0].id, equals('with-age'));
      });
    });
  });
}