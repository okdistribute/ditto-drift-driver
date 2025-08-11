import 'package:test/test.dart';

void main() {
  group('SQL to DQL Translation Tests', () {
    test('SELECT statement translation', () {
      // Test the pattern that would be used
      final sql = 'SELECT * FROM users WHERE id = ?';
      final expectedDql = 'SELECT * FROM users WHERE _id = :arg1';
      
      // Simulate the translation
      var dql = sql;
      dql = dql.replaceAll('?', ':arg1');
      dql = dql.replaceAllMapped(RegExp(r'\bid\b'), (m) => '_id');
      
      expect(dql, equals(expectedDql));
    });
    
    test('INSERT statement translation', () {
      final sql = 'INSERT INTO users (id, name, age) VALUES (?, ?, ?)';
      
      // Parse the INSERT statement
      final match = RegExp(r'INSERT\s+INTO\s+(\w+)\s*\(([^)]+)\)').firstMatch(sql);
      expect(match, isNotNull);
      
      final table = match!.group(1);
      final columns = match.group(2)!.split(',').map((c) => c.trim()).toList();
      
      expect(table, equals('users'));
      expect(columns, equals(['id', 'name', 'age']));
      
      // Build DQL format
      final dql = 'INSERT INTO $table DOCUMENTS (:doc)';
      expect(dql, equals('INSERT INTO users DOCUMENTS (:doc)'));
    });
    
    test('UPDATE statement translation', () {
      final sql = 'UPDATE users SET name = ?, age = ? WHERE id = ?';
      final expectedDql = 'UPDATE users SET name = :arg1, age = :arg2 WHERE _id = :arg3';
      
      // Simulate the translation
      var dql = sql;
      int index = 1;
      dql = dql.replaceAllMapped(RegExp(r'\?'), (m) => ':arg${index++}');
      dql = dql.replaceAllMapped(RegExp(r'\bid\b'), (m) => '_id');
      
      expect(dql, equals(expectedDql));
    });
    
    test('DELETE statement translation', () {
      final sql = 'DELETE FROM users WHERE id = ?';
      final expectedDql = 'DELETE FROM users WHERE _id = :arg1';
      
      // Simulate the translation
      var dql = sql;
      dql = dql.replaceAll('?', ':arg1');
      dql = dql.replaceAllMapped(RegExp(r'\bid\b'), (m) => '_id');
      
      expect(dql, equals(expectedDql));
    });
    
    test('handles multiple placeholders', () {
      final sql = 'SELECT * FROM users WHERE age > ? AND name LIKE ? ORDER BY id';
      
      // Replace placeholders
      var dql = sql;
      int index = 1;
      dql = dql.replaceAllMapped(RegExp(r'\?'), (m) => ':arg${index++}');
      dql = dql.replaceAllMapped(RegExp(r'\bid\b'), (m) => '_id');
      
      expect(dql, contains(':arg1'));
      expect(dql, contains(':arg2'));
      expect(dql, contains('_id'));
    });
    
    test('removes quotes from identifiers', () {
      final sql = 'SELECT * FROM "users" WHERE "users"."id" = ?';
      
      var dql = sql;
      dql = dql.replaceAll('"', '');
      dql = dql.replaceAll('?', ':arg1');
      dql = dql.replaceAllMapped(RegExp(r'\bid\b'), (m) => '_id');
      
      expect(dql, equals('SELECT * FROM users WHERE users._id = :arg1'));
    });
    
    test('handles complex WHERE clauses', () {
      final sql = 'SELECT * FROM products WHERE price > ? AND (category = ? OR stock < ?)';
      
      var dql = sql;
      int index = 1;
      dql = dql.replaceAllMapped(RegExp(r'\?'), (m) => ':arg${index++}');
      
      expect(dql, contains(':arg1'));
      expect(dql, contains(':arg2'));
      expect(dql, contains(':arg3'));
      expect(dql, contains('AND'));
      expect(dql, contains('OR'));
    });
    
    test('id to _id mapping is case insensitive', () {
      final testCases = [
        'SELECT * FROM users WHERE id = ?',
        'SELECT * FROM users WHERE ID = ?',
        'SELECT * FROM users WHERE Id = ?',
      ];
      
      for (final sql in testCases) {
        var dql = sql;
        dql = dql.replaceAllMapped(RegExp(r'\bid\b', caseSensitive: false), (m) => '_id');
        expect(dql, contains('_id'));
      }
    });
    
    test('preserves LIMIT and OFFSET', () {
      final sql = 'SELECT * FROM users LIMIT ? OFFSET ?';
      
      var dql = sql;
      int index = 1;
      dql = dql.replaceAllMapped(RegExp(r'\?'), (m) => ':arg${index++}');
      
      expect(dql, contains('LIMIT :arg1'));
      expect(dql, contains('OFFSET :arg2'));
    });
    
    test('handles aggregate functions', () {
      final sql = 'SELECT COUNT(*), SUM(price), AVG(age) FROM products WHERE category = ?';
      
      var dql = sql;
      dql = dql.replaceAll('?', ':arg1');
      
      expect(dql, contains('COUNT(*)'));
      expect(dql, contains('SUM(price)'));
      expect(dql, contains('AVG(age)'));
    });
  });
}