class AppConstants {
  // App Information
  static const String appTitle = 'Mag Polisher - Simplified Shelly Controller';
  static const String homeTitle = 'Simple Shelly Controller (GET-based RPC)';
  
  // Default Values
  static const String defaultDeviceIp = '192.168.1.127';
  static const Duration defaultTimeout = Duration(seconds: 10);
  static const Duration switchToggleDelay = Duration(milliseconds: 500);
  static const Duration testDelay = Duration(seconds: 2);
  
  // UI Constants
  static const double defaultPadding = 16.0;
  static const double smallPadding = 8.0;
  static const double largeSpacing = 16.0;
  static const double smallSpacing = 8.0;
  static const double cardPadding = 16.0;
  
  // Button sizes
  static const double iconButtonSize = 20.0;
  static const double progressIndicatorSize = 16.0;
  static const double progressIndicatorStroke = 2.0;
  
  // Text styles
  static const String fontFamilyMonospace = 'monospace';
  static const double testResultsFontSize = 12.0;
  
  // Status messages
  static const String statusNotTested = 'Not tested';
  static const String statusTesting = 'Testing...';
  static const String statusConnectedRpc = 'Connected ✅ (GET-based RPC)';
  static const String statusNotReachable = 'Not reachable ❌';
  static const String protocolDescription = 'Protocol: GET-based RPC (Gen2+/Gen4 compatible)';
  
  // Default unknown values
  static const String unknownValue = 'Unknown';
  
  // Test placeholder text
  static const String testResultsPlaceholder = 'Click "Run Tests" for comprehensive testing...';
}
