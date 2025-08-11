import 'package:test/test.dart';
import 'package:ditto_live/ditto_live.dart';
import 'package:drift/drift.dart';
import 'package:ditto_drift/ditto_drift.dart';
import 'test_utils.dart';

// Test table with various data types
class DataTypesTable extends Table {
  TextColumn get id => text()();
  TextColumn get textVal => text()();
  IntColumn get intVal => integer()();
  RealColumn get realVal => real()();
  BlobColumn get blobVal => blob()();
  IntColumn get boolVal => integer()(); // Boolean as integer
  DateTimeColumn get dateTimeVal => dateTime()();
  TextColumn get jsonVal => text()(); // JSON as text
  
  // Nullable columns
  TextColumn get nullableText => text().nullable()();
  IntColumn get nullableInt => integer().nullable()();
  RealColumn get nullableReal => real().nullable()();
  DateTimeColumn get nullableDateTime => dateTime().nullable()();
  
  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(tables: [DataTypesTable])
class DataTypesTestDatabase extends _$DataTypesTestDatabase {
  DataTypesTestDatabase(QueryExecutor executor) : super(executor);
  
  @override
  int get schemaVersion => 1;
}

// Stub for generated class
abstract class _$DataTypesTestDatabase extends GeneratedDatabase {
  _$DataTypesTestDatabase(QueryExecutor executor) : super(executor);
  
  late final $DataTypesTableTable dataTypesTable = $DataTypesTableTable(this);
}

class $DataTypesTableTable extends DataTypesTable with TableInfo<$DataTypesTableTable, DataTypesData> {
  final GeneratedDatabase _db;
  $DataTypesTableTable(this._db);
  
  @override
  String get actualTableName => 'data_types_table';
}

class DataTypesData {
  final String id;
  final String textVal;
  final int intVal;
  final double realVal;
  final Uint8List blobVal;
  final int boolVal;
  final DateTime dateTimeVal;
  final String jsonVal;
  final String? nullableText;
  final int? nullableInt;
  final double? nullableReal;
  final DateTime? nullableDateTime;
  
  DataTypesData({
    required this.id,
    required this.textVal,
    required this.intVal,
    required this.realVal,
    required this.blobVal,
    required this.boolVal,
    required this.dateTimeVal,
    required this.jsonVal,
    this.nullableText,
    this.nullableInt,
    this.nullableReal,
    this.nullableDateTime,
  });
}

void main() {
  group('Data Types Tests', () {
    late Ditto ditto;
    late DataTypesTestDatabase db;
    late String testDbPath;
    
    setUp(() async {
      ditto = await createTestDitto('data-types');
      testDbPath = ditto.persistenceDirectory;
      db = DataTypesTestDatabase(DittoQueryExecutor(ditto));
    });
    
    tearDown(() async {
      await db.close();
      await ditto.close();
      await cleanupTestDb(testDbPath);
    });
    
    test('should handle all supported data types', () async {
      final now = DateTime.now();
      final blobData = Uint8List.fromList([1, 2, 3, 4, 5]);
      final jsonData = '{"key":"value","nested":{"array":[1,2,3]}}';
      
      // Insert data with all types
      await db.into(db.dataTypesTable).insert(DataTypesTableCompanion(
        id: const Value('type-test-1'),
        textVal: const Value('Hello World'),
        intVal: const Value(42),
        realVal: const Value(3.14159),
        blobVal: Value(blobData),
        boolVal: const Value(1), // true
        dateTimeVal: Value(now),
        jsonVal: Value(jsonData),
        nullableText: const Value('Optional Text'),
        nullableInt: const Value(100),
        nullableReal: const Value(2.71828),
        nullableDateTime: Value(now.add(const Duration(days: 1))),
      ));
      
      // Retrieve and verify
      final result = await (db.select(db.dataTypesTable)
        ..where((t) => t.id.equals('type-test-1')))
        .getSingle();
      
      expect(result.textVal, equals('Hello World'));
      expect(result.intVal, equals(42));
      expect(result.realVal, closeTo(3.14159, 0.00001));
      expect(result.blobVal, equals(blobData));
      expect(result.boolVal, equals(1));
      expect(result.dateTimeVal.millisecondsSinceEpoch, 
             equals(now.millisecondsSinceEpoch));
      expect(result.jsonVal, equals(jsonData));
      expect(result.nullableText, equals('Optional Text'));
      expect(result.nullableInt, equals(100));
      expect(result.nullableReal, closeTo(2.71828, 0.00001));
    });
    
    test('should handle special characters and unicode', () async {
      final specialText = 'Special: \n\t\r\'"\\ Unicode: 😀🌍 中文';
      final now = DateTime.now();
      
      await db.into(db.dataTypesTable).insert(DataTypesTableCompanion(
        id: const Value('unicode-test'),
        textVal: Value(specialText),
        intVal: const Value(0),
        realVal: const Value(0.0),
        blobVal: Value(Uint8List(0)),
        boolVal: const Value(0),
        dateTimeVal: Value(now),
        jsonVal: const Value('{}'),
        nullableText: Value(specialText),
      ));
      
      final result = await (db.select(db.dataTypesTable)
        ..where((t) => t.id.equals('unicode-test')))
        .getSingle();
      
      expect(result.textVal, equals(specialText));
      expect(result.nullableText, equals(specialText));
    });
    
    test('should handle numeric edge cases', () async {
      final now = DateTime.now();
      
      // Test various numeric values
      final testCases = [
        ('zero', 0, 0.0),
        ('negative', -42, -3.14),
        ('large-int', 2147483647, 1.7976931348623157e+308), // Max int32 and max double
        ('small-int', -2147483648, -1.7976931348623157e+308), // Min int32 and min double
        ('decimal', 123, 0.123456789),
      ];
      
      for (final (id, intVal, realVal) in testCases) {
        await db.into(db.dataTypesTable).insert(DataTypesTableCompanion(
          id: Value('numeric-$id'),
          textVal: const Value('test'),
          intVal: Value(intVal),
          realVal: Value(realVal),
          blobVal: Value(Uint8List(0)),
          boolVal: const Value(0),
          dateTimeVal: Value(now),
          jsonVal: const Value('{}'),
        ));
      }
      
      // Verify all numeric values
      for (final (id, expectedInt, expectedReal) in testCases) {
        final result = await (db.select(db.dataTypesTable)
          ..where((t) => t.id.equals('numeric-$id')))
          .getSingle();
        
        expect(result.intVal, equals(expectedInt), reason: 'Failed for $id');
        if (expectedReal.isFinite) {
          expect(result.realVal, closeTo(expectedReal, expectedReal.abs() * 0.0001),
                 reason: 'Failed for $id');
        } else {
          expect(result.realVal, equals(expectedReal), reason: 'Failed for $id');
        }
      }
    });
    
    test('should handle date and time values correctly', () async {
      final testDates = [
        DateTime(1970, 1, 1), // Unix epoch
        DateTime(2024, 12, 31, 23, 59, 59, 999), // End of year
        DateTime.now(), // Current time
        DateTime.utc(2025, 6, 15, 12, 30, 45), // UTC time
      ];
      
      for (int i = 0; i < testDates.length; i++) {
        await db.into(db.dataTypesTable).insert(DataTypesTableCompanion(
          id: Value('date-test-$i'),
          textVal: const Value('test'),
          intVal: const Value(0),
          realVal: const Value(0.0),
          blobVal: Value(Uint8List(0)),
          boolVal: const Value(0),
          dateTimeVal: Value(testDates[i]),
          jsonVal: const Value('{}'),
        ));
      }
      
      // Verify dates
      for (int i = 0; i < testDates.length; i++) {
        final result = await (db.select(db.dataTypesTable)
          ..where((t) => t.id.equals('date-test-$i')))
          .getSingle();
        
        expect(result.dateTimeVal.millisecondsSinceEpoch,
               equals(testDates[i].millisecondsSinceEpoch),
               reason: 'Failed for date index $i');
      }
    });
    
    test('should handle boolean values as integers', () async {
      final now = DateTime.now();
      
      // Insert true and false values
      await db.into(db.dataTypesTable).insert(DataTypesTableCompanion(
        id: const Value('bool-true'),
        textVal: const Value('test'),
        intVal: const Value(0),
        realVal: const Value(0.0),
        blobVal: Value(Uint8List(0)),
        boolVal: const Value(1), // true
        dateTimeVal: Value(now),
        jsonVal: const Value('{}'),
      ));
      
      await db.into(db.dataTypesTable).insert(DataTypesTableCompanion(
        id: const Value('bool-false'),
        textVal: const Value('test'),
        intVal: const Value(0),
        realVal: const Value(0.0),
        blobVal: Value(Uint8List(0)),
        boolVal: const Value(0), // false
        dateTimeVal: Value(now),
        jsonVal: const Value('{}'),
      ));
      
      // Verify boolean values
      final trueResult = await (db.select(db.dataTypesTable)
        ..where((t) => t.id.equals('bool-true')))
        .getSingle();
      expect(trueResult.boolVal, equals(1));
      
      final falseResult = await (db.select(db.dataTypesTable)
        ..where((t) => t.id.equals('bool-false')))
        .getSingle();
      expect(falseResult.boolVal, equals(0));
      
      // Query by boolean value
      final trueValues = await (db.select(db.dataTypesTable)
        ..where((t) => t.boolVal.equals(1)))
        .get();
      expect(trueValues, hasLength(1));
      expect(trueValues[0].id, equals('bool-true'));
    });
    
    test('should handle large blob data', () async {
      final now = DateTime.now();
      
      // Create large blob (1MB)
      final largeBlob = Uint8List(1024 * 1024);
      for (int i = 0; i < largeBlob.length; i++) {
        largeBlob[i] = i % 256;
      }
      
      await db.into(db.dataTypesTable).insert(DataTypesTableCompanion(
        id: const Value('large-blob'),
        textVal: const Value('test'),
        intVal: const Value(0),
        realVal: const Value(0.0),
        blobVal: Value(largeBlob),
        boolVal: const Value(0),
        dateTimeVal: Value(now),
        jsonVal: const Value('{}'),
      ));
      
      final result = await (db.select(db.dataTypesTable)
        ..where((t) => t.id.equals('large-blob')))
        .getSingle();
      
      expect(result.blobVal.length, equals(1024 * 1024));
      // Verify some sample values
      expect(result.blobVal[0], equals(0));
      expect(result.blobVal[255], equals(255));
      expect(result.blobVal[256], equals(0));
    });
    
    test('should handle all NULL values for nullable columns', () async {
      final now = DateTime.now();
      
      // Insert with all nullable fields as NULL
      await db.into(db.dataTypesTable).insert(DataTypesTableCompanion(
        id: const Value('all-null'),
        textVal: const Value('required'),
        intVal: const Value(0),
        realVal: const Value(0.0),
        blobVal: Value(Uint8List(0)),
        boolVal: const Value(0),
        dateTimeVal: Value(now),
        jsonVal: const Value('{}'),
        // All nullable fields absent (NULL)
        nullableText: const Value.absent(),
        nullableInt: const Value.absent(),
        nullableReal: const Value.absent(),
        nullableDateTime: const Value.absent(),
      ));
      
      final result = await (db.select(db.dataTypesTable)
        ..where((t) => t.id.equals('all-null')))
        .getSingle();
      
      expect(result.nullableText, isNull);
      expect(result.nullableInt, isNull);
      expect(result.nullableReal, isNull);
      expect(result.nullableDateTime, isNull);
    });
  });
}