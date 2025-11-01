import 'shelly_rpc_controller.dart';

/// Simple example usage of the cleaned-up ShellyRpcController (GET-only)
class SimpleRpcExample {
  
  /// Basic example: Control a Shelly device using GET-based RPC
  static Future<void> basicDeviceControl() async {
    // Create controller for your device
    final controller = ShellyRpcController(
      deviceIp: '192.168.1.127',
      timeout: const Duration(seconds: 10),
    );

    try {
      print('🚀 Testing GET-based RPC controller...\n');

      // Test connection
      print('📡 Testing connection...');
      final isConnected = await controller.testConnection();
      if (!isConnected) {
        print('❌ Device not reachable!');
        return;
      }
      print('✅ Connected successfully!\n');

      // Get device information
      print('📋 Getting device info...');
      final deviceInfo = await controller.getDeviceInfo();
      print('Device: ${deviceInfo['model'] ?? 'Unknown'}');
      print('Firmware: ${deviceInfo['fw_id'] ?? 'Unknown'}\n');

      // Control switch using the simplified method
      print('🔌 Controlling switch...');
      
      // Turn switch ON
      await controller.setSwitch(0, true);
      print('✅ Switch turned ON');
      
      await Future.delayed(const Duration(seconds: 2));
      
      // Turn switch OFF
      await controller.setSwitch(0, false);
      print('✅ Switch turned OFF');
      
      // Toggle switch
      await controller.toggleSwitch(0);
      print('✅ Switch toggled\n');

      // Get switch status
      print('📊 Getting switch status...');
      final switchStatus = await controller.getSwitchStatus(0);
      print('Switch 0 is: ${switchStatus['output'] == true ? "ON" : "OFF"}\n');

      // Use the convenience method for any RPC call
      print('🎯 Using convenience method...');
      final wifiStatus = await controller.call('WiFi.GetStatus');
      if (wifiStatus != null && wifiStatus.containsKey('ssid')) {
        print('WiFi network: ${wifiStatus['ssid']}');
      }

      print('\n🎉 All tests completed successfully!');

    } catch (e) {
      print('❌ Error: $e');
    }
  }

  /// Advanced example: Direct RPC calls
  static Future<void> advancedRpcCalls() async {
    final controller = ShellyRpcController(deviceIp: '192.168.1.127');

    try {
      print('🎯 Advanced RPC examples...\n');

      // Direct RPC call with query parameters
      print('1️⃣ Direct RPC call:');
      final response = await controller.sendRpcGetRequest(
        'Switch.Set',
        queryParams: {'id': '0', 'on': 'true'},
      );
      print('Response: $response\n');

      // Using the convenience call method
      print('2️⃣ Convenience method:');
      final status = await controller.call('Switch.GetStatus', {'id': 0});
      print('Switch status: ${status?['output']}\n');

      // Multiple calls in sequence
      print('3️⃣ Multiple operations:');
      final operations = [
        'Shelly.GetDeviceInfo',
        'Sys.GetStatus', 
        'WiFi.GetStatus',
      ];

      for (final operation in operations) {
        try {
          final result = await controller.call(operation);
          print('✅ $operation: ${result?.keys.length ?? 0} keys received');
        } catch (e) {
          print('❌ $operation failed: $e');
        }
      }

    } catch (e) {
      print('❌ Advanced examples failed: $e');
    }
  }

  /// Example with authentication
  static Future<void> authenticatedExample() async {
    final controller = ShellyRpcController(
      deviceIp: '192.168.1.127',
      username: 'admin',
      password: 'your_password',
    );

    try {
      print('🔐 Testing with authentication...\n');
      
      final deviceInfo = await controller.getDeviceInfo();
      print('✅ Authenticated access successful');
      print('Device: ${deviceInfo['model'] ?? 'Unknown'}');
      
    } catch (e) {
      print('❌ Authentication failed: $e');
    }
  }
}

/// Quick test function
void main() async {
  await SimpleRpcExample.basicDeviceControl();
}
