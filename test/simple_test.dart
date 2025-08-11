import 'package:flutter_test/flutter_test.dart';
import 'package:ditto_live/ditto_live.dart';
import 'package:ditto_drift/ditto_drift.dart';
import 'test_utils.dart';
import 'test_helpers.dart';

void main() {
  group('Basic Ditto Drift Driver Tests', () {
    setUpAll(() async {
      // Set up platform channel mocks before initializing Ditto
      setupPlatformChannelMocks();
      
      // Initialize Ditto once for all tests in this group
      await Ditto.init();
    });
    
    testWidgets('can create Ditto instance and executor', (tester) async {
      await tester.runAsync(() async {
        final ditto = await createTestDitto('basic');
        expect(ditto, isNotNull);
        
        final executor = DittoQueryExecutor(ditto);
        expect(executor, isNotNull);
        
        await executor.ensureOpen(null as dynamic);
        expect(await executor.isOpen, isTrue);
        
        await executor.close();
        expect(await executor.isOpen, isFalse);
        
        await ditto.close();
      });
    });
    
    testWidgets('can execute basic DQL query', (tester) async {
      await tester.runAsync(() async {
        final ditto = await createTestDitto('dql');
        final executor = DittoQueryExecutor(ditto);
        
        // Insert test data directly with DQL
        await ditto.store.execute(
          'INSERT INTO test_collection DOCUMENTS (:doc)',
          arguments: {
            'doc': {'_id': 'test1', 'name': 'Test Item', 'value': 42}
          },
        );
        
        // Query the data
        final result = await ditto.store.execute('SELECT * FROM test_collection');
        expect(result.items, isNotEmpty);
        expect(result.items.first.value['name'], equals('Test Item'));
        
        await executor.close();
        await ditto.close();
      });
    });
    
    testWidgets('can handle SELECT queries', (tester) async {
      await tester.runAsync(() async {
        final ditto = await createTestDitto('select');
        final executor = DittoQueryExecutor(ditto);
        
        // Insert test data
        await ditto.store.execute(
          'INSERT INTO users DOCUMENTS (:doc)',
          arguments: {
            'doc': {'_id': 'user1', 'name': 'Alice', 'age': 30}
          },
        );
        
        // Test SELECT through executor
        final results = await executor.runSelect(
          'SELECT * FROM users WHERE id = ?',
          ['user1'],
        );
        
        expect(results, isNotEmpty);
        expect(results.first['name'], equals('Alice'));
        expect(results.first['age'], equals(30));
        
        await executor.close();
        await ditto.close();
      });
    });
    
    testWidgets('can handle INSERT queries', (tester) async {
      await tester.runAsync(() async {
        final ditto = await createTestDitto('insert');
        final executor = DittoQueryExecutor(ditto);
        
        // Test INSERT through executor
        await executor.runInsert(
          'INSERT INTO users (id, name, age) VALUES (?, ?, ?)',
          ['user2', 'Bob', 25],
        );
        
        // Verify insertion
        final result = await ditto.store.execute('SELECT * FROM users');
        expect(result.items, isNotEmpty);
        
        final user = result.items.first.value;
        expect(user['_id'], equals('user2'));
        expect(user['name'], equals('Bob'));
        expect(user['age'], equals(25));
        
        await executor.close();
        await ditto.close();
      });
    });
    
    testWidgets('handles id to _id mapping correctly', (tester) async {
      await tester.runAsync(() async {
        final ditto = await createTestDitto('id-mapping');
        final executor = DittoQueryExecutor(ditto);
        
        // Insert with _id
        await ditto.store.execute(
          'INSERT INTO products DOCUMENTS (:doc)',
          arguments: {
            'doc': {'_id': 'prod1', 'name': 'Product 1', 'price': 9.99}
          },
        );
        
        // Query should map _id back to id
        final results = await executor.runSelect(
          'SELECT * FROM products',
          [],
        );
        
        expect(results, isNotEmpty);
        expect(results.first['id'], equals('prod1')); // Should be mapped from _id
        expect(results.first['name'], equals('Product 1'));
        
        await executor.close();
        await ditto.close();
      });
    });
  });
}