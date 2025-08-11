import 'package:test/test.dart';
import 'package:ditto_live/ditto_live.dart';
import 'package:drift/drift.dart';
import 'package:ditto_drift/ditto_drift.dart';
import 'test_utils.dart';

@DriftDatabase(tables: [Products])
class AggregatesTestDatabase extends _$AggregatesTestDatabase {
  AggregatesTestDatabase(QueryExecutor executor) : super(executor);
  
  @override
  int get schemaVersion => 1;
}

abstract class _$AggregatesTestDatabase extends GeneratedDatabase {
  _$AggregatesTestDatabase(QueryExecutor executor) : super(executor);
  
  late final $ProductsTable products = $ProductsTable(this);
}

class $ProductsTable extends Products with TableInfo<$ProductsTable, Product> {
  final GeneratedDatabase _db;
  $ProductsTable(this._db);
  
  @override
  String get actualTableName => 'products';
}

void main() {
  group('Aggregates and Projections Tests', () {
    late Ditto ditto;
    late AggregatesTestDatabase db;
    late String testDbPath;
    
    setUp(() async {
      ditto = await createTestDitto('aggregates');
      testDbPath = ditto.persistenceDirectory;
      db = AggregatesTestDatabase(DittoQueryExecutor(ditto));
      
      // Insert test data for aggregates
      final testProducts = [
        const ProductsCompanion(
          id: Value('agg-1'),
          name: Value('Laptop'),
          price: Value(1000.0),
          stock: Value(2),
          category: Value('Electronics'),
        ),
        const ProductsCompanion(
          id: Value('agg-2'),
          name: Value('Mouse'),
          price: Value(25.0),
          stock: Value(5),
          category: Value('Electronics'),
        ),
        const ProductsCompanion(
          id: Value('agg-3'),
          name: Value('Desk'),
          price: Value(500.0),
          stock: Value(1),
          category: Value('Furniture'),
        ),
        const ProductsCompanion(
          id: Value('agg-4'),
          name: Value('Chair'),
          price: Value(150.0),
          stock: Value(4),
          category: Value('Furniture'),
        ),
        const ProductsCompanion(
          id: Value('agg-5'),
          name: Value('Monitor'),
          price: Value(300.0),
          stock: Value(2),
          category: Value('Electronics'),
        ),
      ];
      
      for (final product in testProducts) {
        await db.into(db.products).insert(product);
      }
    });
    
    tearDown(() async {
      await db.close();
      await ditto.close();
      await cleanupTestDb(testDbPath);
    });
    
    test('should handle COUNT aggregate', () async {
      // Count all products
      final countQuery = db.selectOnly(db.products)
        ..addColumns([db.products.id.count()]);
      
      final result = await countQuery.getSingle();
      expect(result.read(db.products.id.count()), equals(5));
    });
    
    test('should handle COUNT with WHERE clause', () async {
      // Count electronics products
      final countQuery = db.selectOnly(db.products)
        ..addColumns([db.products.id.count()])
        ..where(db.products.category.equals('Electronics'));
      
      final result = await countQuery.getSingle();
      expect(result.read(db.products.id.count()), equals(3));
    });
    
    test('should handle SUM aggregate', () async {
      // Sum all stock
      final sumQuery = db.selectOnly(db.products)
        ..addColumns([db.products.stock.sum()]);
      
      final result = await sumQuery.getSingle();
      expect(result.read(db.products.stock.sum()), equals(14)); // 2+5+1+4+2
    });
    
    test('should handle AVG aggregate', () async {
      // Average price
      final avgQuery = db.selectOnly(db.products)
        ..addColumns([db.products.price.avg()]);
      
      final result = await avgQuery.getSingle();
      final avg = result.read(db.products.price.avg());
      expect(avg, closeTo(395, 1)); // (1000+25+500+150+300)/5
    });
    
    test('should handle MIN and MAX aggregates', () async {
      // Min and max prices
      final minMaxQuery = db.selectOnly(db.products)
        ..addColumns([
          db.products.price.min(),
          db.products.price.max(),
        ]);
      
      final result = await minMaxQuery.getSingle();
      expect(result.read(db.products.price.min()), equals(25.0));
      expect(result.read(db.products.price.max()), equals(1000.0));
    });
    
    test('should handle GROUP BY with aggregates', () async {
      // Group by category with count and sum
      final groupQuery = db.selectOnly(db.products)
        ..addColumns([
          db.products.category,
          db.products.id.count(),
          db.products.stock.sum(),
        ])
        ..groupBy([db.products.category])
        ..orderBy([OrderingTerm.asc(db.products.category)]);
      
      final results = await groupQuery.get();
      
      expect(results, hasLength(2));
      
      // Electronics
      expect(results[0].read(db.products.category), equals('Electronics'));
      expect(results[0].read(db.products.id.count()), equals(3));
      expect(results[0].read(db.products.stock.sum()), equals(9)); // 2+5+2
      
      // Furniture
      expect(results[1].read(db.products.category), equals('Furniture'));
      expect(results[1].read(db.products.id.count()), equals(2));
      expect(results[1].read(db.products.stock.sum()), equals(5)); // 1+4
    });
    
    test('should handle DISTINCT selection', () async {
      // Get distinct categories
      final distinctQuery = db.selectOnly(db.products, distinct: true)
        ..addColumns([db.products.category])
        ..orderBy([OrderingTerm.asc(db.products.category)]);
      
      final results = await distinctQuery.get();
      
      expect(results, hasLength(2));
      expect(results[0].read(db.products.category), equals('Electronics'));
      expect(results[1].read(db.products.category), equals('Furniture'));
    });
    
    test('should handle column projections', () async {
      // Select only specific columns
      final projectionQuery = db.selectOnly(db.products)
        ..addColumns([db.products.name, db.products.price])
        ..where(db.products.id.equals('agg-1'));
      
      final result = await projectionQuery.getSingle();
      
      // Should have the selected columns
      expect(result.read(db.products.name), equals('Laptop'));
      expect(result.read(db.products.price), equals(1000.0));
      
      // Note: In actual implementation, non-selected columns wouldn't be accessible
    });
    
    test('should handle HAVING clause with aggregates', () async {
      // Find categories with total stock > 5
      final havingQuery = db.selectOnly(db.products)
        ..addColumns([
          db.products.category,
          db.products.stock.sum(),
        ])
        ..groupBy([db.products.category])
        ..having(db.products.stock.sum().isBiggerThan(const Constant(5)));
      
      final results = await havingQuery.get();
      
      expect(results, hasLength(1));
      expect(results[0].read(db.products.category), equals('Electronics'));
      expect(results[0].read(db.products.stock.sum()), equals(9));
    });
    
    test('should handle multiple aggregates in single query', () async {
      // Multiple aggregates for Electronics category
      final multiAggQuery = db.selectOnly(db.products)
        ..addColumns([
          db.products.id.count(),
          db.products.stock.sum(),
          db.products.price.avg(),
          db.products.price.min(),
          db.products.price.max(),
        ])
        ..where(db.products.category.equals('Electronics'));
      
      final result = await multiAggQuery.getSingle();
      
      expect(result.read(db.products.id.count()), equals(3));
      expect(result.read(db.products.stock.sum()), equals(9));
      expect(result.read(db.products.price.avg()), 
             closeTo(441.67, 1)); // (1000+25+300)/3
      expect(result.read(db.products.price.min()), equals(25.0));
      expect(result.read(db.products.price.max()), equals(1000.0));
    });
    
    test('should handle COUNT DISTINCT', () async {
      // Add more products with duplicate categories
      await db.into(db.products).insert(const ProductsCompanion(
        id: Value('agg-6'),
        name: Value('Keyboard'),
        price: Value(50.0),
        stock: Value(3),
        category: Value('Electronics'),
      ));
      
      // Count distinct categories
      final countDistinctQuery = db.customSelect(
        'SELECT COUNT(DISTINCT category) as count FROM products',
        readsFrom: {db.products},
      );
      
      final result = await countDistinctQuery.getSingle();
      expect(result.read<int>('count'), equals(2)); // Electronics and Furniture
    });
    
    test('should handle aggregates with NULL values', () async {
      // Add products with NULL categories
      await db.into(db.products).insert(const ProductsCompanion(
        id: Value('null-cat-1'),
        name: Value('Item 1'),
        price: Value(100.0),
        stock: Value(5),
        category: Value.absent(), // NULL
      ));
      
      await db.into(db.products).insert(const ProductsCompanion(
        id: Value('null-cat-2'),
        name: Value('Item 2'),
        price: Value(200.0),
        stock: Value(3),
        category: Value.absent(), // NULL
      ));
      
      // Count non-NULL categories
      final countNonNullQuery = db.selectOnly(db.products)
        ..addColumns([db.products.category.count()])
        ..where(db.products.category.isNotNull());
      
      final result = await countNonNullQuery.getSingle();
      expect(result.read(db.products.category.count()), equals(5)); // Original 5 products
      
      // Sum stock for NULL category products
      final sumNullCatQuery = db.selectOnly(db.products)
        ..addColumns([db.products.stock.sum()])
        ..where(db.products.category.isNull());
      
      final sumResult = await sumNullCatQuery.getSingle();
      expect(sumResult.read(db.products.stock.sum()), equals(8)); // 5+3
    });
  });
}