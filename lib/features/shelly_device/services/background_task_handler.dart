import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';
import '../models/app_config.dart';
import '../../../core/constants/app_constants.dart';

/// Background task handler for executing device control operations
/// 
/// This handler runs in a background isolate and can execute API calls
/// even when the app is not in the foreground.
@pragma('vm:entry-point')
void callbackDispatcher() {
  print('🚀 callbackDispatcher called at ${DateTime.now()}');
  Workmanager().executeTask((task, inputData) async {
    print('🔵 Background task started: $task at ${DateTime.now()}');
    try {
      // Load configuration from SharedPreferences
      // Note: SharedPreferences works in background isolates without extra setup
      print('🔵 Loading SharedPreferences...');
      final prefs = await SharedPreferences.getInstance();
      print('🔵 SharedPreferences loaded successfully');
      final configJson = prefs.getString('app_config');
      
      if (configJson == null) {
        // If no config found, return false - task failed
        print('❌ Background task: No config found in SharedPreferences');
        return false;
      }
      
      print('🔵 Config loaded, parsing...');
      final configMap = jsonDecode(configJson) as Map<String, dynamic>;
      final config = AppConfig.fromJson(configMap);
      print('🔵 Config parsed successfully. Device IP: ${config.deviceIp}');
      
      // Create controller with device IP from config
      final controller = ShellyRpcController(
        deviceIp: config.deviceIp,
        timeout: AppConstants.defaultTimeout,
      );
      
      // Handle different task types
      print('🔵 Executing task: $task');
      switch (task) {
        case 'stop_timer':
          // Stop the device (turn off switch)
          print('🔵 stop_timer: Turning off switch...');
          await controller.setSwitch(0, false);
          print('✅ stop_timer: Switch turned off successfully');
          return true;
          
        case 'start_pause':
          // Start a pause (turn off device and schedule resume)
          print('🔵 start_pause: Turning off switch...');
          await controller.setSwitch(0, false);
          print('✅ start_pause: Switch turned off, scheduling resume...');
          
          // Schedule resume task after pause duration
          final pauseDuration = Duration(seconds: config.secondsToPause);
          final resumeTaskId = 'pause_resume_${DateTime.now().millisecondsSinceEpoch}';
          await Workmanager().registerOneOffTask(
            resumeTaskId,
            'resume_pause',
            initialDelay: pauseDuration,
            inputData: <String, dynamic>{},
          );
          print('✅ start_pause: Resume scheduled for ${pauseDuration.inSeconds}s');
          return true;
          
        case 'resume_pause':
          // Resume device after pause (turn on switch)
          print('🔵 resume_pause: Turning on switch...');
          await controller.setSwitch(0, true);
          print('✅ resume_pause: Switch turned on successfully');
          return true;
          
        default:
          // Unknown task type
          print('❌ Background task: Unknown task type: $task');
          return false;
      }
    } catch (e, stackTrace) {
      // Return false on any error
      print('❌ Background task error: $e');
      print('❌ Stack trace: $stackTrace');
      return false;
    }
  });
}

/// Simplified ShellyRpcController for background tasks
/// This is a minimal version that only supports setSwitch for background execution
class ShellyRpcController {
  final String deviceIp;
  final int port;
  final Duration timeout;

  ShellyRpcController({
    required this.deviceIp,
    this.port = 80,
    this.timeout = const Duration(seconds: 10),
  });

  /// Sets the state of a switch component
  Future<bool> setSwitch(int switchId, bool on) async {
    try {
      final queryParams = {
        'id': switchId.toString(),
        'on': on.toString(),
      };
      
      final uri = Uri.http('$deviceIp:$port', '/rpc/Switch.Set', queryParams);
      final response = await http.get(uri).timeout(timeout);
      
      if (response.statusCode == 200) {
        final decoded = jsonDecode(response.body);
        return decoded is Map && (decoded['was_on'] != null || decoded['output'] != null);
      } else {
        print('Background task: HTTP ${response.statusCode}');
        return false;
      }
    } on SocketException {
      print('Background task: Device not reachable at $deviceIp');
      return false;
    } catch (e) {
      print('Background task: Request failed: $e');
      return false;
    }
  }
}

