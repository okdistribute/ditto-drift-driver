# Ditto Drift Driver

A Drift ORM driver for Ditto SDK that enables using Drift ORM with Ditto's distributed database.

## Features

- Full CRUD operations support
- Real-time query observation via Streams
- Transaction support
- SQL to DQL automatic translation
- Type-safe queries with Drift's code generation

## Installation

Add to your `pubspec.yaml`:

```yaml
dependencies:
  ditto_drift: ^0.1.0
  drift: ^2.20.0
  ditto_live: ^4.11.0
```

## Usage

```dart
import 'package:drift/drift.dart';
import 'package:ditto_drift/ditto_drift.dart';
import 'package:ditto_live/ditto_live.dart';

// Define your tables
class Users extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  IntColumn get age => integer().nullable()();
  
  @override
  Set<Column> get primaryKey => {id};
}

// Create database class
@DriftDatabase(tables: [Users])
class AppDatabase extends _$AppDatabase {
  AppDatabase(Ditto ditto) : super(DittoQueryExecutor(ditto));
  
  @override
  int get schemaVersion => 1;
}

// Use the database
void main() async {
  final ditto = await Ditto.open(config);
  final db = AppDatabase(ditto);
  
  // Insert data
  await db.into(db.users).insert(UsersCompanion(
    id: Value('user1'),
    name: Value('Alice'),
    age: Value(30),
  ));
  
  // Query data
  final users = await db.select(db.users).get();
  
  // Watch for changes
  db.select(db.users).watch().listen((users) {
    print('Users updated: $users');
  });
}
```

## Limitations

- UNIQUE constraints are not enforced (warning will be shown)
- Foreign key constraints are not supported
- Some advanced SQL features may not be available

## License

MIT