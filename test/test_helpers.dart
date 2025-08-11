import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Sets up platform channel mocks for testing Ditto in a test environment.
/// This mocks the path_provider plugin that Ditto uses internally.
void setupPlatformChannelMocks() {
  TestWidgetsFlutterBinding.ensureInitialized();
  
  const MethodChannel pathProviderChannel = 
      MethodChannel('plugins.flutter.io/path_provider');
  
  // Mock the path_provider methods
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    pathProviderChannel,
    (MethodCall methodCall) async {
      switch (methodCall.method) {
        case 'getApplicationDocumentsDirectory':
          return '/tmp/test_documents';
        case 'getTemporaryDirectory':
          return '/tmp/test_temp';
        case 'getApplicationSupportDirectory':
          return '/tmp/test_support';
        case 'getExternalStorageDirectory':
          return '/tmp/test_external';
        default:
          return null;
      }
    },
  );
  
  // Mock the path_provider_foundation channel (for macOS/iOS)
  const MethodChannel pathProviderFoundationChannel = 
      MethodChannel('plugins.flutter.io/path_provider_foundation');
  
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(
    pathProviderFoundationChannel,
    (MethodCall methodCall) async {
      switch (methodCall.method) {
        case 'getDirectoryPath':
          final String? type = methodCall.arguments['type'];
          switch (type) {
            case 'applicationDocuments':
              return '/tmp/test_documents';
            case 'temporary':
              return '/tmp/test_temp';
            case 'applicationSupport':
              return '/tmp/test_support';
            default:
              return '/tmp/test_default';
          }
        default:
          return null;
      }
    },
  );
}