import 'package:drift/drift.dart';
import 'package:ditto_live/ditto_live.dart';
import 'ditto_query_executor.dart';

/// Helper function to create a Drift database with Ditto as the backend.
/// 
/// Usage:
/// ```dart
/// final ditto = await Ditto.open(...);
/// final executor = DittoQueryExecutor(ditto);
/// final database = MyDatabase(executor);
/// ```
DittoQueryExecutor createDittoExecutor(Ditto ditto) {
  return DittoQueryExecutor(ditto);
}