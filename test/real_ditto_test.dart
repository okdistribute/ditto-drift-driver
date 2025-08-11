import 'dart:io';
import 'dart:math';
import 'package:ditto_live/ditto_live.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ditto_drift/ditto_drift.dart';
import 'package:path/path.dart' as path;
import 'test_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  
  setUpAll(() {
    // Set up platform channel mocks
    setupPlatformChannelMocks();
  });

  group('Real Ditto Integration Tests', () {
    test('can initialize and use Ditto with QueryExecutor', () async {
      // Initialize Ditto
      await Ditto.init();
      
      // Create a unique test database path
      final tmpDir = Directory.systemTemp;
      final random = Random().nextInt(1000000);
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final testDbPath = path.join(tmpDir.path, 'drift-test-$timestamp-$random');
      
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
      
      final ditto = await Ditto.open(
        identity: identity,
        persistenceDirectory: testDbPath,
      );
      
      // Disable sync for testing
      ditto.stopSync();
      
      // Create the QueryExecutor
      final executor = DittoQueryExecutor(ditto);
      // Note: ensureOpen is called internally when needed
      
      try {
        // Test 1: Basic DQL query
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
        
        // Test 2: SELECT through executor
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
        
        // Test 3: INSERT through executor
        final docId2 = 'user-${Random().nextInt(10000)}';
        
        await executor.runInsert(
          'INSERT INTO users (id, name, age) VALUES (?, ?, ?)',
          [docId2, 'Bob', 25],
        );
        
        // Verify with direct DQL query
        final result = await ditto.store.execute(
          'SELECT * FROM users WHERE _id = :id',
          arguments: {'id': docId2},
        );
        
        expect(result.items, isNotEmpty);
        final user = result.items.first.value;
        expect(user['_id'], equals(docId2));
        expect(user['name'], equals('Bob'));
        
        // Test 4: UPDATE through executor
        await executor.runUpdate(
          'UPDATE users SET name = ?, age = ? WHERE id = ?',
          ['Bob Updated', 26, docId2],
        );
        
        // Verify update
        final updateResult = await ditto.store.execute(
          'SELECT * FROM users WHERE _id = :id',
          arguments: {'id': docId2},
        );
        
        expect(updateResult.items, isNotEmpty);
        final updatedUser = updateResult.items.first.value;
        expect(updatedUser['name'], equals('Bob Updated'));
        expect(updatedUser['age'], equals(26));
        
        // Test 5: DELETE through executor
        await executor.runDelete(
          'DELETE FROM users WHERE id = ?',
          [docId2],
        );
        
        // Verify deletion
        final deleteResult = await ditto.store.execute(
          'SELECT * FROM users WHERE _id = :id',
          arguments: {'id': docId2},
        );
        expect(deleteResult.items, isEmpty);
        
        print('✅ All Ditto integration tests passed!');
        
      } finally {
        // Clean up
        await executor.close();
        await ditto.close();
        
        // Try to delete the test directory
        try {
          if (await dir.exists()) {
            await dir.delete(recursive: true);
          }
        } catch (_) {
          // Ignore cleanup errors
        }
      }
    });
  });
}