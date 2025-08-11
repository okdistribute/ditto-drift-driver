import 'dart:io';
import 'dart:math';
import 'package:ditto_live/ditto_live.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ditto_drift/ditto_drift.dart';
import 'package:path/path.dart' as path;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('Ditto Drift Driver Integration Tests', () {
    late Ditto ditto;
    late DittoQueryExecutor executor;
    late String testDbPath;

    setUp(() async {
      // Initialize Ditto
      await Ditto.init();
      
      // Create a unique test database path
      final tmpDir = Directory.systemTemp;
      final random = Random().nextInt(1000000);
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      testDbPath = path.join(tmpDir.path, 'drift-test-$timestamp-$random');
      
      // Create directory if it doesn't exist
      final dir = Directory(testDbPath);
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      
      // Create Ditto instance with OfflinePlaygroundIdentity (no auth needed)
      final identity = OfflinePlaygroundIdentity(
        appID: 'drift-test-${Random().nextInt(10000)}',
        siteID: SiteID.fromInt(Random().nextInt(1000)),
      );
      
      ditto = await Ditto.open(
        identity: identity,
        persistenceDirectory: testDbPath,
      );
      
      // Disable sync for testing
      ditto.stopSync();
      
      // Create the QueryExecutor
      executor = DittoQueryExecutor(ditto);
    });

    tearDown(() async {
      // Clean up
      await executor.close();
      await ditto.close();
      
      // Try to delete the test directory
      try {
        final dir = Directory(testDbPath);
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
      } catch (_) {
        // Ignore cleanup errors
      }
    });

    testWidgets('can initialize Ditto and executor', (tester) async {
      await tester.runAsync(() async {
        expect(ditto, isNotNull);
        expect(executor, isNotNull);
        expect(await executor.isOpen, isTrue);
      });
    });

    testWidgets('can execute basic DQL query directly', (tester) async {
      await tester.runAsync(() async {
        // Insert test data directly with DQL
        final insertResult = await ditto.store.execute(
          'INSERT INTO test_collection DOCUMENTS (:doc)',
          arguments: {
            'doc': {
              '_id': 'test-${Random().nextInt(10000)}',
              'name': 'Test Item',
              'value': 42,
            }
          },
        );
        
        expect(insertResult.mutatedDocumentIDs, isNotEmpty);
        
        // Query the data
        final queryResult = await ditto.store.execute('SELECT * FROM test_collection');
        expect(queryResult.items, isNotEmpty);
        
        final firstItem = queryResult.items.first.value;
        expect(firstItem['name'], equals('Test Item'));
        expect(firstItem['value'], equals(42));
      });
    });

    testWidgets('can handle SELECT through executor', (tester) async {
      await tester.runAsync(() async {
        final docId = 'user-${Random().nextInt(10000)}';
        
        // Insert test data directly
        await ditto.store.execute(
          'INSERT INTO users DOCUMENTS (:doc)',
          arguments: {
            'doc': {
              '_id': docId,
              'name': 'Alice',
              'age': 30,
              'email': 'alice@test.com',
            }
          },
        );
        
        // Use executor to run SELECT
        final results = await executor.runSelect(
          'SELECT * FROM users WHERE id = ?',
          [docId],
        );
        
        expect(results, isNotEmpty);
        expect(results.first['id'], equals(docId)); // Should be mapped from _id
        expect(results.first['name'], equals('Alice'));
        expect(results.first['age'], equals(30));
      });
    });

    testWidgets('can handle INSERT through executor', (tester) async {
      await tester.runAsync(() async {
        final docId = 'user-${Random().nextInt(10000)}';
        
        // Use executor to insert
        await executor.runInsert(
          'INSERT INTO users (id, name, age) VALUES (?, ?, ?)',
          [docId, 'Bob', 25],
        );
        
        // Verify with direct DQL query
        final result = await ditto.store.execute(
          'SELECT * FROM users WHERE _id = :id',
          arguments: {'id': docId},
        );
        
        expect(result.items, isNotEmpty);
        final user = result.items.first.value;
        expect(user['_id'], equals(docId));
        expect(user['name'], equals('Bob'));
        expect(user['age'], equals(25));
      });
    });

    testWidgets('can handle UPDATE through executor', (tester) async {
      await tester.runAsync(() async {
        final docId = 'user-${Random().nextInt(10000)}';
        
        // Insert initial data
        await ditto.store.execute(
          'INSERT INTO users DOCUMENTS (:doc)',
          arguments: {
            'doc': {
              '_id': docId,
              'name': 'Charlie',
              'age': 35,
            }
          },
        );
        
        // Update through executor
        await executor.runUpdate(
          'UPDATE users SET name = ?, age = ? WHERE id = ?',
          ['Charlie Updated', 36, docId],
        );
        
        // Verify update
        final result = await ditto.store.execute(
          'SELECT * FROM users WHERE _id = :id',
          arguments: {'id': docId},
        );
        
        expect(result.items, isNotEmpty);
        final user = result.items.first.value;
        expect(user['name'], equals('Charlie Updated'));
        expect(user['age'], equals(36));
      });
    });

    testWidgets('can handle DELETE through executor', (tester) async {
      await tester.runAsync(() async {
        final docId = 'user-${Random().nextInt(10000)}';
        
        // Insert data to delete
        await ditto.store.execute(
          'INSERT INTO users DOCUMENTS (:doc)',
          arguments: {
            'doc': {
              '_id': docId,
              'name': 'David',
              'age': 40,
            }
          },
        );
        
        // Verify it exists
        var result = await ditto.store.execute(
          'SELECT * FROM users WHERE _id = :id',
          arguments: {'id': docId},
        );
        expect(result.items, isNotEmpty);
        
        // Delete through executor
        await executor.runDelete(
          'DELETE FROM users WHERE id = ?',
          [docId],
        );
        
        // Verify deletion
        result = await ditto.store.execute(
          'SELECT * FROM users WHERE _id = :id',
          arguments: {'id': docId},
        );
        expect(result.items, isEmpty);
      });
    });

    testWidgets('handles multiple documents', (tester) async {
      await tester.runAsync(() async {
        // Insert multiple documents
        for (int i = 0; i < 5; i++) {
          await executor.runInsert(
            'INSERT INTO products (id, name, price) VALUES (?, ?, ?)',
            ['prod-$i', 'Product $i', 10.0 * (i + 1)],
          );
        }
        
        // Query all products
        final results = await executor.runSelect(
          'SELECT * FROM products',
          [],
        );
        
        expect(results.length, equals(5));
        
        // Verify id mapping works
        for (final product in results) {
          expect(product['id'], startsWith('prod-'));
          expect(product['name'], startsWith('Product'));
          expect(product['price'], isA<num>());
        }
      });
    });

    testWidgets('handles NULL values correctly', (tester) async {
      await tester.runAsync(() async {
        final docId = 'nullable-${Random().nextInt(10000)}';
        
        // Insert with some null values through executor
        await executor.runInsert(
          'INSERT INTO items (id, name, description, quantity) VALUES (?, ?, ?, ?)',
          [docId, 'Nullable Item', null, null],
        );
        
        // Query back
        final results = await executor.runSelect(
          'SELECT * FROM items WHERE id = ?',
          [docId],
        );
        
        expect(results, isNotEmpty);
        final item = results.first;
        expect(item['id'], equals(docId));
        expect(item['name'], equals('Nullable Item'));
        expect(item['description'], isNull);
        expect(item['quantity'], isNull);
      });
    });

    testWidgets('SQL to DQL translation preserves data types', (tester) async {
      await tester.runAsync(() async {
        final docId = 'types-${Random().nextInt(10000)}';
        final now = DateTime.now().toIso8601String();
        
        // Insert various data types
        await executor.runInsert(
          'INSERT INTO data_types (id, text_val, int_val, double_val, bool_val, date_val) VALUES (?, ?, ?, ?, ?, ?)',
          [docId, 'Hello', 42, 3.14159, true, now],
        );
        
        // Query back
        final results = await executor.runSelect(
          'SELECT * FROM data_types WHERE id = ?',
          [docId],
        );
        
        expect(results, isNotEmpty);
        final data = results.first;
        expect(data['text_val'], equals('Hello'));
        expect(data['int_val'], equals(42));
        expect(data['double_val'], equals(3.14159));
        expect(data['bool_val'], equals(true));
        expect(data['date_val'], equals(now));
      });
    });
  });
}