import 'dart:io';
import 'dart:math';
import 'package:ditto_live/ditto_live.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ditto_drift/ditto_drift.dart';
import 'package:path/path.dart' as path;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Ditto Drift Driver Tests', () {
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
  });
}