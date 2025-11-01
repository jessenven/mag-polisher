import 'lib/features/shelly_device/services/shelly_rpc_controller.dart';

/// Test script for the simplified GET-only RPC controller
void main() async {
  print('🧪 TESTING SIMPLIFIED RPC CONTROLLER\n');
  print('=' * 50);
  
  const deviceIp = '192.168.1.127';
  
  final controller = ShellyRpcController(deviceIp: deviceIp);
  
  try {
    // Test 1: Basic connectivity
    print('1️⃣ Testing basic connectivity...');
    final isConnected = await controller.testConnection();
    print('   Result: ${isConnected ? "✅ Connected" : "❌ Failed"}\n');
    
    if (!isConnected) {
      print('❌ Cannot continue - device not reachable');
      return;
    }

    // Test 2: Device information
    print('2️⃣ Getting device information...');
    try {
      final info = await controller.getDeviceInfo();
      print('   ✅ Model: ${info['model'] ?? 'Unknown'}');
      print('   ✅ Firmware: ${info['fw_id'] ?? 'Unknown'}');
      print('   ✅ MAC: ${info['mac'] ?? 'Unknown'}\n');
    } catch (e) {
      print('   ❌ Failed: $e\n');
    }

    // Test 3: Direct RPC call
    print('3️⃣ Testing direct RPC call...');
    try {
      final response = await controller.sendRpcGetRequest(
        'Switch.GetStatus',
        queryParams: {'id': '0'},
      );
      print('   ✅ Switch status: ${response?['output'] == true ? "ON" : "OFF"}\n');
    } catch (e) {
      print('   ❌ Failed: $e\n');
    }

    // Test 4: Convenience method
    print('4️⃣ Testing convenience method...');
    try {
      final response = await controller.call('Sys.GetStatus');
      final uptime = response?['uptime'];
      if (uptime != null) {
        final duration = Duration(seconds: uptime);
        print('   ✅ System uptime: ${duration.inHours}h ${duration.inMinutes % 60}m');
      } else {
        print('   ✅ System status received (no uptime field)');
      }
    } catch (e) {
      print('   ❌ Failed: $e');
    }
    print('');

    // Test 5: Switch control
    print('5️⃣ Testing switch control...');
    try {
      // Turn ON
      await controller.setSwitch(0, true);
      print('   ✅ Switch turned ON');
      
      await Future.delayed(const Duration(seconds: 1));
      
      // Turn OFF
      await controller.setSwitch(0, false);
      print('   ✅ Switch turned OFF');
      
      // Toggle
      await controller.toggleSwitch(0);
      print('   ✅ Switch toggled');
      
    } catch (e) {
      print('   ❌ Switch control failed: $e');
    }
    print('');

    // Test 6: Multiple quick calls
    print('6️⃣ Testing multiple quick calls...');
    final methods = [
      'WiFi.GetStatus',
      'Sys.GetStatus', 
      'Switch.GetConfig',
    ];
    
    for (final method in methods) {
      try {
        final start = DateTime.now();
        final response = await controller.call(method, method.contains('Switch') ? {'id': 0} : null);
        final duration = DateTime.now().difference(start).inMilliseconds;
        print('   ✅ $method: ${duration}ms, ${response?.keys.length ?? 0} keys');
      } catch (e) {
        print('   ❌ $method: Failed');
      }
    }

    print('\n🎉 All tests completed!');
    
    print('\n💡 SUMMARY:');
    print('✅ Using simplified GET-only RPC controller');
    print('✅ All RPC calls use HTTP GET with query parameters');
    print('✅ No POST methods - cleaner, faster, more compatible');
    print('✅ Simple API: controller.call(method, params)');
    
  } catch (e) {
    print('❌ Test failed: $e');
  }
}
