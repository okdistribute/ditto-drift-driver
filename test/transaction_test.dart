import 'package:test/test.dart';
import 'package:ditto_live/ditto_live.dart';
import 'package:drift/drift.dart';
import 'package:ditto_drift/ditto_drift.dart';
import 'test_utils.dart';

@DriftDatabase(tables: [Users, Posts])
class TransactionTestDatabase extends _$TransactionTestDatabase {
  TransactionTestDatabase(QueryExecutor executor) : super(executor);
  
  @override
  int get schemaVersion => 1;
}

abstract class _$TransactionTestDatabase extends GeneratedDatabase {
  _$TransactionTestDatabase(QueryExecutor executor) : super(executor);
  
  late final $UsersTable users = $UsersTable(this);
  late final $PostsTable posts = $PostsTable(this);
}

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

void main() {
  group('Transaction Tests', () {
    late Ditto ditto;
    late TransactionTestDatabase db;
    late String testDbPath;
    
    setUp(() async {
      ditto = await createTestDitto('transactions');
      testDbPath = ditto.persistenceDirectory;
      db = TransactionTestDatabase(DittoQueryExecutor(ditto));
    });
    
    tearDown(() async {
      await db.close();
      await ditto.close();
      await cleanupTestDb(testDbPath);
    });
    
    test('should commit successful transactions', () async {
      final now = DateTime.now();
      
      await db.transaction(() async {
        // Insert user
        await db.into(db.users).insert(UsersCompanion(
          id: const Value('tx-user-1'),
          name: const Value('Transaction User'),
          email: const Value('tx@example.com'),
          age: const Value(28),
          createdAt: Value(now),
        ));
        
        // Insert post for that user
        await db.into(db.posts).insert(PostsCompanion(
          id: const Value('tx-post-1'),
          userId: const Value('tx-user-1'),
          title: const Value('Transaction Post'),
          content: const Value('Created in transaction'),
          published: const Value(1),
          views: const Value(0),
          createdAt: Value(now),
        ));
      });
      
      // Verify both were committed
      final txUsers = await (db.select(db.users)
        ..where((u) => u.id.equals('tx-user-1')))
        .get();
      final txPosts = await (db.select(db.posts)
        ..where((p) => p.id.equals('tx-post-1')))
        .get();
      
      expect(txUsers, hasLength(1));
      expect(txPosts, hasLength(1));
      expect(txPosts[0].userId, equals('tx-user-1'));
    });
    
    test('should rollback failed transactions', () async {
      final now = DateTime.now();
      
      try {
        await db.transaction(() async {
          // Insert user
          await db.into(db.users).insert(UsersCompanion(
            id: const Value('rollback-user'),
            name: const Value('Should Rollback'),
            email: const Value('rollback@example.com'),
            age: const Value(50),
            createdAt: Value(now),
          ));
          
          // Intentionally throw error
          throw Exception('Rollback test');
        });
        
        fail('Transaction should have thrown');
      } catch (error) {
        expect(error.toString(), contains('Rollback test'));
      }
      
      // Verify user was not created
      final rollbackUsers = await (db.select(db.users)
        ..where((u) => u.id.equals('rollback-user')))
        .get();
      expect(rollbackUsers, isEmpty);
    });
    
    test('should handle multiple operations in transaction', () async {
      final now = DateTime.now();
      
      await db.transaction(() async {
        // Insert multiple users
        for (int i = 1; i <= 3; i++) {
          await db.into(db.users).insert(UsersCompanion(
            id: Value('tx-multi-user-$i'),
            name: Value('User $i'),
            email: Value('user$i@tx.com'),
            age: Value(20 + i),
            createdAt: Value(now),
          ));
        }
        
        // Insert posts for each user
        for (int i = 1; i <= 3; i++) {
          await db.into(db.posts).insert(PostsCompanion(
            id: Value('tx-multi-post-$i'),
            userId: Value('tx-multi-user-$i'),
            title: Value('Post $i'),
            content: Value('Content for post $i'),
            published: const Value(1),
            views: Value(i * 10),
            createdAt: Value(now),
          ));
        }
      });
      
      // Verify all were created
      final users = await (db.select(db.users)
        ..where((u) => u.id.like('tx-multi-user-%')))
        .get();
      final posts = await (db.select(db.posts)
        ..where((p) => p.id.like('tx-multi-post-%')))
        .get();
      
      expect(users, hasLength(3));
      expect(posts, hasLength(3));
    });
    
    test('should handle read operations in transaction', () async {
      final now = DateTime.now();
      
      // Insert initial data
      await db.into(db.users).insert(UsersCompanion(
        id: const Value('read-test'),
        name: const Value('Read Test'),
        email: const Value('read@test.com'),
        age: const Value(30),
        createdAt: Value(now),
      ));
      
      // Read in transaction
      final result = await db.transaction(() async {
        final user = await (db.select(db.users)
          ..where((u) => u.id.equals('read-test')))
          .getSingle();
        
        // Modify based on read
        await db.into(db.posts).insert(PostsCompanion(
          id: const Value('read-post'),
          userId: Value(user.id),
          title: Value('Post for ${user.name}'),
          content: const Value('Created after reading user'),
          published: const Value(1),
          views: Value(user.age ?? 0),
          createdAt: Value(now),
        ));
        
        return user;
      });
      
      expect(result, isNotNull);
      expect(result.name, equals('Read Test'));
      
      // Verify post was created
      final post = await (db.select(db.posts)
        ..where((p) => p.id.equals('read-post')))
        .getSingle();
      expect(post.title, equals('Post for Read Test'));
      expect(post.views, equals(30));
    });
    
    test('should handle nested transaction operations', () async {
      final now = DateTime.now();
      
      await db.transaction(() async {
        // First level - insert user
        await db.into(db.users).insert(UsersCompanion(
          id: const Value('nested-user'),
          name: const Value('Nested User'),
          email: const Value('nested@test.com'),
          age: const Value(25),
          createdAt: Value(now),
        ));
        
        // Note: Drift doesn't support true nested transactions
        // but we can test transaction-like behavior
        
        // Insert related data
        await db.into(db.posts).insert(PostsCompanion(
          id: const Value('nested-post-1'),
          userId: const Value('nested-user'),
          title: const Value('First Post'),
          content: const Value('Content 1'),
          published: const Value(1),
          views: const Value(0),
          createdAt: Value(now),
        ));
        
        await db.into(db.posts).insert(PostsCompanion(
          id: const Value('nested-post-2'),
          userId: const Value('nested-user'),
          title: const Value('Second Post'),
          content: const Value('Content 2'),
          published: const Value(1),
          views: const Value(0),
          createdAt: Value(now),
        ));
      });
      
      // Verify all were created
      final user = await (db.select(db.users)
        ..where((u) => u.id.equals('nested-user')))
        .getSingle();
      final posts = await (db.select(db.posts)
        ..where((p) => p.userId.equals('nested-user')))
        .get();
      
      expect(user, isNotNull);
      expect(posts, hasLength(2));
    });
    
    test('should handle transaction with updates and deletes', () async {
      final now = DateTime.now();
      
      // Setup initial data
      await db.into(db.users).insert(UsersCompanion(
        id: const Value('update-del-user'),
        name: const Value('Original Name'),
        email: const Value('original@test.com'),
        age: const Value(20),
        createdAt: Value(now),
      ));
      
      await db.into(db.posts).insert(PostsCompanion(
        id: const Value('update-del-post-1'),
        userId: const Value('update-del-user'),
        title: const Value('Post to Keep'),
        content: const Value('This stays'),
        published: const Value(0),
        views: const Value(5),
        createdAt: Value(now),
      ));
      
      await db.into(db.posts).insert(PostsCompanion(
        id: const Value('update-del-post-2'),
        userId: const Value('update-del-user'),
        title: const Value('Post to Delete'),
        content: const Value('This goes'),
        published: const Value(0),
        views: const Value(10),
        createdAt: Value(now),
      ));
      
      // Transaction with update and delete
      await db.transaction(() async {
        // Update user
        await (db.update(db.users)
          ..where((u) => u.id.equals('update-del-user')))
          .write(const UsersCompanion(
            name: Value('Updated Name'),
            email: Value('updated@test.com'),
            age: Value(21),
          ));
        
        // Update one post
        await (db.update(db.posts)
          ..where((p) => p.id.equals('update-del-post-1')))
          .write(const PostsCompanion(
            published: Value(1),
            views: Value(15),
          ));
        
        // Delete another post
        await (db.delete(db.posts)
          ..where((p) => p.id.equals('update-del-post-2')))
          .go();
      });
      
      // Verify changes
      final user = await (db.select(db.users)
        ..where((u) => u.id.equals('update-del-user')))
        .getSingle();
      expect(user.name, equals('Updated Name'));
      expect(user.email, equals('updated@test.com'));
      expect(user.age, equals(21));
      
      final posts = await (db.select(db.posts)
        ..where((p) => p.userId.equals('update-del-user')))
        .get();
      expect(posts, hasLength(1));
      expect(posts[0].id, equals('update-del-post-1'));
      expect(posts[0].published, equals(1));
      expect(posts[0].views, equals(15));
    });
    
    test('should maintain isolation between transactions', () async {
      final now = DateTime.now();
      
      // Run two "concurrent" transactions (sequential in test)
      final future1 = db.transaction(() async {
        await db.into(db.users).insert(UsersCompanion(
          id: const Value('iso-user-1'),
          name: const Value('User 1'),
          email: const Value('user1@iso.com'),
          age: const Value(25),
          createdAt: Value(now),
        ));
        
        // Simulate some work
        await Future.delayed(const Duration(milliseconds: 10));
        
        await db.into(db.posts).insert(PostsCompanion(
          id: const Value('iso-post-1'),
          userId: const Value('iso-user-1'),
          title: const Value('Post 1'),
          content: const Value('Content 1'),
          published: const Value(1),
          views: const Value(0),
          createdAt: Value(now),
        ));
      });
      
      final future2 = db.transaction(() async {
        await db.into(db.users).insert(UsersCompanion(
          id: const Value('iso-user-2'),
          name: const Value('User 2'),
          email: const Value('user2@iso.com'),
          age: const Value(30),
          createdAt: Value(now),
        ));
        
        // Simulate some work
        await Future.delayed(const Duration(milliseconds: 10));
        
        await db.into(db.posts).insert(PostsCompanion(
          id: const Value('iso-post-2'),
          userId: const Value('iso-user-2'),
          title: const Value('Post 2'),
          content: const Value('Content 2'),
          published: const Value(1),
          views: const Value(0),
          createdAt: Value(now),
        ));
      });
      
      // Wait for both to complete
      await Future.wait([future1, future2]);
      
      // Verify both completed successfully
      final users = await (db.select(db.users)
        ..where((u) => u.id.like('iso-user-%')))
        .get();
      final posts = await (db.select(db.posts)
        ..where((p) => p.id.like('iso-post-%')))
        .get();
      
      expect(users, hasLength(2));
      expect(posts, hasLength(2));
    });
    
    test('should handle empty transactions', () async {
      // Transaction with no operations
      await db.transaction(() async {
        // No operations
      });
      
      // Should complete without error
      expect(true, isTrue);
    });
    
    test('should return value from transaction', () async {
      final now = DateTime.now();
      
      final result = await db.transaction(() async {
        await db.into(db.users).insert(UsersCompanion(
          id: const Value('return-user'),
          name: const Value('Return Test'),
          email: const Value('return@test.com'),
          age: const Value(35),
          createdAt: Value(now),
        ));
        
        final users = await db.select(db.users).get();
        return users.length;
      });
      
      expect(result, equals(1));
    });
  });
}