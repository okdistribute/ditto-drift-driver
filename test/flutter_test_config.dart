import 'dart:async';
import 'package:flutter_test/flutter_test.dart';

/// Global test configuration that runs before all tests.
/// This ensures Flutter bindings are properly initialized for testing.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  // Initialize Flutter test bindings
  TestWidgetsFlutterBinding.ensureInitialized();
  
  // Run the actual tests
  await testMain();
}