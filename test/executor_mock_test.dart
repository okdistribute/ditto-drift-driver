import 'package:test/test.dart';
import 'package:drift/drift.dart';
import 'package:mockito/mockito.dart';
import 'package:mockito/annotations.dart';
import 'package:ditto_live/ditto_live.dart';
import 'package:ditto_drift/ditto_drift.dart';

// Generate mocks with: flutter pub run build_runner build
@GenerateMocks([Ditto, Store, QueryResult, QueryResultItem])
import 'executor_mock_test.mocks.dart';

void main() {
  group('DittoQueryExecutor with Mocks', () {
    late MockDitto mockDitto;
    late MockStore mockStore;
    late DittoQueryExecutor executor;
    
    setUp(() {
      mockDitto = MockDitto();
      mockStore = MockStore();
      executor = DittoQueryExecutor(mockDitto);
      
      // Set up the mock to return the store
      when(mockDitto.store).thenReturn(mockStore);
    });
    
    test('runSelect translates SQL to DQL and maps results', () async {
      // Arrange
      final mockResult = MockQueryResult();
      final mockItem = MockQueryResultItem();
      
      when(mockItem.value).thenReturn({
        '_id': 'user1',
        'name': 'Alice',
        'age': 30,
      });
      
      when(mockResult.items).thenReturn([mockItem]);
      
      when(mockStore.execute(any, arguments: anyNamed('arguments')))
          .thenAnswer((_) async => mockResult);
      
      // Act
      final results = await executor.runSelect(
        'SELECT * FROM users WHERE id = ?',
        ['user1'],
      );
      
      // Assert
      expect(results, hasLength(1));
      expect(results[0]['id'], equals('user1')); // Should be mapped from _id
      expect(results[0]['name'], equals('Alice'));
      expect(results[0]['age'], equals(30));
      
      // Verify the SQL was translated to DQL with _id
      verify(mockStore.execute(
        argThat(contains('_id')),
        arguments: argThat(
          containsPair('arg1', 'user1'),
          named: 'arguments',
        ),
      )).called(1);
    });
    
    test('runInsert translates SQL to DQL INSERT DOCUMENTS format', () async {
      // Arrange
      final mockResult = MockQueryResult();
      when(mockResult.items).thenReturn([]);
      
      when(mockStore.execute(any, arguments: anyNamed('arguments')))
          .thenAnswer((_) async => mockResult);
      
      // Act
      await executor.runInsert(
        'INSERT INTO users (id, name, age) VALUES (?, ?, ?)',
        ['user2', 'Bob', 25],
      );
      
      // Assert - verify DQL was in DOCUMENTS format
      verify(mockStore.execute(
        argThat(allOf(
          contains('INSERT INTO'),
          contains('DOCUMENTS'),
        )),
        arguments: argThat(
          predicate<Map>((args) {
            final doc = args['doc'] as Map?;
            return doc != null &&
                doc['_id'] == 'user2' &&
                doc['name'] == 'Bob' &&
                doc['age'] == 25;
          }),
          named: 'arguments',
        ),
      )).called(1);
    });
    
    test('runUpdate translates SQL to DQL', () async {
      // Arrange
      final mockResult = MockQueryResult();
      when(mockResult.items).thenReturn([]);
      
      when(mockStore.execute(any, arguments: anyNamed('arguments')))
          .thenAnswer((_) async => mockResult);
      
      // Act
      await executor.runUpdate(
        'UPDATE users SET name = ? WHERE id = ?',
        ['Alice Updated', 'user1'],
      );
      
      // Assert
      verify(mockStore.execute(
        argThat(allOf(
          contains('UPDATE'),
          contains('_id'), // id should be translated to _id
        )),
        arguments: argThat(
          allOf(
            containsPair('arg1', 'Alice Updated'),
            containsPair('arg2', 'user1'),
          ),
          named: 'arguments',
        ),
      )).called(1);
    });
    
    test('runDelete translates SQL to DQL', () async {
      // Arrange
      final mockResult = MockQueryResult();
      when(mockResult.items).thenReturn([]);
      
      when(mockStore.execute(any, arguments: anyNamed('arguments')))
          .thenAnswer((_) async => mockResult);
      
      // Act
      await executor.runDelete(
        'DELETE FROM users WHERE id = ?',
        ['user1'],
      );
      
      // Assert
      verify(mockStore.execute(
        argThat(allOf(
          contains('DELETE FROM'),
          contains('_id'), // id should be translated to _id
        )),
        arguments: argThat(
          containsPair('arg1', 'user1'),
          named: 'arguments',
        ),
      )).called(1);
    });
    
    test('ensureOpen returns true', () async {
      final result = await executor.ensureOpen(null as dynamic);
      expect(result, isTrue);
      expect(await executor.isOpen, isTrue);
    });
    
    test('close sets isOpen to false', () async {
      await executor.ensureOpen(null as dynamic);
      expect(await executor.isOpen, isTrue);
      
      await executor.close();
      expect(await executor.isOpen, isFalse);
    });
    
    test('dialect returns SQLite', () {
      expect(executor.dialect, equals(SqlDialect.sqlite));
    });
    
    test('beginExclusive returns self', () {
      final exclusive = executor.beginExclusive();
      expect(exclusive, same(executor));
    });
  });
}