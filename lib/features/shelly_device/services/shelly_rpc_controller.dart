import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;

/// Controller class for managing Shelly WiFi devices using GET-based RPC protocol
/// 
/// This controller uses HTTP GET requests with query parameters for RPC calls.
/// It's optimized for Shelly Gen2+ devices and provides better compatibility
/// and performance compared to POST-based approaches.
class ShellyRpcController {
  /// The IP address of the Shelly device
  final String deviceIp;
  
  /// The port number for communication (default: 80)
  final int port;
  
  /// Timeout duration for HTTP requests
  final Duration timeout;
  
  /// Authentication credentials if required
  final String? username;
  final String? password;

  /// Creates a new ShellyRpcController instance
  /// 
  /// [deviceIp] - The IP address of the Shelly device
  /// [port] - The port number (default: 80)
  /// [timeout] - Request timeout duration (default: 10 seconds)
  /// [username] - Username for authentication (optional)
  /// [password] - Password for authentication (optional)
  ShellyRpcController({
    required this.deviceIp,
    this.port = 80,
    this.timeout = const Duration(seconds: 10),
    this.username,
    this.password,
  });



  /// Creates HTTP headers with authentication if provided
  Map<String, String> get _authHeaders {
    final headers = <String, String>{};
    
    if (username != null && password != null) {
      final credentials = base64Encode(utf8.encode('$username:$password'));
      headers['Authorization'] = 'Basic $credentials';
    }
    
    return headers;
  }

  /// Tests connection to the Shelly device
  /// 
  /// Returns [true] if the device is reachable, [false] otherwise
  Future<bool> testConnection() async {
    try {
      final response = await sendRpcGetRequest('Shelly.GetDeviceInfo');
      return response != null && response.containsKey('id');
    } catch (e) {
      return false;
    }
  }



  /// Sends an RPC request to the Shelly device using HTTP GET with query parameters
  /// 
  /// [method] - The RPC method to call (e.g., 'Switch.Set')
  /// [queryParams] - Optional query parameters as key-value pairs
  /// 
  /// Returns the response as a [Map] or null if failed
  /// Throws [ShellyRpcException] on error
  /// 
  /// Example usage:
  /// ```dart
  /// // Turn on switch 0
  /// await controller.sendRpcGetRequest('Switch.Set', {'id': '0', 'on': 'true'});
  /// 
  /// // Get switch status
  /// await controller.sendRpcGetRequest('Switch.GetStatus', {'id': '0'});
  /// ```
  Future<Map<String, dynamic>?> sendRpcGetRequest(
    String method, {
    Map<String, String>? queryParams,
  }) async {
    // Build URI with query parameters
    final uri = Uri.http('$deviceIp:$port', '/rpc/$method', queryParams);
    
    try {
      final response = await http
          .get(uri, headers: _authHeaders)
          .timeout(timeout);
      
      return _handleResponse(response);
    } on SocketException {
      throw ShellyRpcException('Device not reachable at $deviceIp');
    } on HttpException catch (e) {
      throw ShellyRpcException('HTTP error: ${e.message}');
    } catch (e) {
      throw ShellyRpcException('Request failed: $e');
    }
  }

  /// Convenience method to send RPC requests with automatic parameter conversion
  /// 
  /// [method] - The RPC method to call
  /// [params] - Parameters as Map<String, dynamic> (automatically converted to strings)
  /// 
  /// Returns the response as a [Map]
  /// Throws [ShellyRpcException] on error
  Future<Map<String, dynamic>?> call(String method, [Map<String, dynamic>? params]) async {
    final queryParams = params?.map((key, value) => MapEntry(key, value.toString()));
    return await sendRpcGetRequest(method, queryParams: queryParams);
  }

  /// Gets comprehensive device information
  /// 
  /// Returns device info including firmware version, MAC address, etc.
  /// Throws [ShellyRpcException] on error
  Future<Map<String, dynamic>> getDeviceInfo() async {
    try {
      final response = await sendRpcGetRequest('Shelly.GetDeviceInfo');
      if (response == null) {
        throw ShellyRpcException('No response from device');
      }
      return response;
    } catch (e) {
      throw ShellyRpcException('Failed to get device info: $e');
    }
  }

  /// Gets the current status of all device components
  /// 
  /// Returns comprehensive status including switches, sensors, etc.
  /// Throws [ShellyRpcException] on error
  Future<Map<String, dynamic>> getDeviceStatus() async {
    try {
      final response = await sendRpcGetRequest('Shelly.GetStatus');
      if (response == null) {
        throw ShellyRpcException('No response from device');
      }
      return response;
    } catch (e) {
      throw ShellyRpcException('Failed to get device status: $e');
    }
  }

  /// Gets the current configuration of the device
  /// 
  /// Returns device configuration settings
  /// Throws [ShellyRpcException] on error
  Future<Map<String, dynamic>> getDeviceConfig() async {
    try {
      final response = await sendRpcGetRequest('Shelly.GetConfig');
      if (response == null) {
        throw ShellyRpcException('No response from device');
      }
      return response;
    } catch (e) {
      throw ShellyRpcException('Failed to get device config: $e');
    }
  }

  /// Sets the state of a switch component
  /// 
  /// [switchId] - The ID of the switch (usually 0 for single switch devices)
  /// [on] - Whether to turn the switch on (true) or off (false)
  /// 
  /// Returns [true] if successful
  /// Throws [ShellyRpcException] on error
  Future<bool> setSwitch(int switchId, bool on) async {
    try {
      final queryParams = {
        'id': switchId.toString(),
        'on': on.toString(),
      };
      final response = await sendRpcGetRequest('Switch.Set', queryParams: queryParams);
      
      if (response == null) {
        throw ShellyRpcException('No response from device');
      }
      
      return response['was_on'] != null || response['output'] != null; // Indicates successful execution
    } catch (e) {
      throw ShellyRpcException('Failed to set switch state: $e');
    }
  }

  /// Gets the status of a specific switch component
  /// 
  /// [switchId] - The ID of the switch to query
  /// 
  /// Returns switch status information
  /// Throws [ShellyRpcException] on error
  Future<Map<String, dynamic>> getSwitchStatus(int switchId) async {
    try {
      final queryParams = {'id': switchId.toString()};
      final response = await sendRpcGetRequest('Switch.GetStatus', queryParams: queryParams);
      if (response == null) {
        throw ShellyRpcException('No response from device');
      }
      return response;
    } catch (e) {
      throw ShellyRpcException('Failed to get switch status: $e');
    }
  }

  /// Toggles the state of a switch component
  /// 
  /// [switchId] - The ID of the switch to toggle
  /// 
  /// Returns the new state of the switch
  /// Throws [ShellyRpcException] on error
  Future<bool> toggleSwitch(int switchId) async {
    try {
      final queryParams = {'id': switchId.toString()};
      final response = await sendRpcGetRequest('Switch.Toggle', queryParams: queryParams);
      if (response == null) {
        throw ShellyRpcException('No response from device');
      }
      return response['output'] == true;
    } catch (e) {
      throw ShellyRpcException('Failed to toggle switch: $e');
    }
  }

  /// Gets the configuration of a specific switch component
  /// 
  /// [switchId] - The ID of the switch to query
  /// 
  /// Returns switch configuration
  /// Throws [ShellyRpcException] on error
  Future<Map<String, dynamic>> getSwitchConfig(int switchId) async {
    try {
      final queryParams = {'id': switchId.toString()};
      final response = await sendRpcGetRequest('Switch.GetConfig', queryParams: queryParams);
      if (response == null) {
        throw ShellyRpcException('No response from device');
      }
      return response;
    } catch (e) {
      throw ShellyRpcException('Failed to get switch config: $e');
    }
  }

  /// Restarts the Shelly device
  /// 
  /// Returns [true] if the restart command was sent successfully
  /// Throws [ShellyRpcException] on error
  Future<bool> restartDevice() async {
    try {
      await sendRpcGetRequest('Shelly.Reboot');
      return true;
    } catch (e) {
      throw ShellyRpcException('Failed to restart device: $e');
    }
  }

  /// Gets WiFi status information
  /// 
  /// Returns WiFi connection details
  /// Throws [ShellyRpcException] on error
  Future<Map<String, dynamic>> getWiFiStatus() async {
    try {
      final response = await sendRpcGetRequest('WiFi.GetStatus');
      if (response == null) {
        throw ShellyRpcException('No response from device');
      }
      return response;
    } catch (e) {
      throw ShellyRpcException('Failed to get WiFi status: $e');
    }
  }

  /// Gets system information
  /// 
  /// Returns system info including uptime, memory usage, etc.
  /// Throws [ShellyRpcException] on error
  Future<Map<String, dynamic>> getSystemInfo() async {
    try {
      final response = await sendRpcGetRequest('Sys.GetStatus');
      if (response == null) {
        throw ShellyRpcException('No response from device');
      }
      return response;
    } catch (e) {
      throw ShellyRpcException('Failed to get system info: $e');
    }
  }

  /// Checks for firmware updates
  /// 
  /// Returns update information if available
  /// Throws [ShellyRpcException] on error
  Future<Map<String, dynamic>> checkForUpdates() async {
    try {
      final response = await sendRpcGetRequest('Shelly.CheckForUpdate');
      if (response == null) {
        throw ShellyRpcException('No response from device');
      }
      return response;
    } catch (e) {
      throw ShellyRpcException('Failed to check for updates: $e');
    }
  }



  /// Internal method to handle HTTP responses
  Map<String, dynamic> _handleResponse(http.Response response) {
    if (response.statusCode == 200) {
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          return decoded;
        } else {
          return {'data': decoded};
        }
      } catch (e) {
        // If JSON decode fails, return raw body
        return {'body': response.body};
      }
    } else if (response.statusCode == 401) {
      throw ShellyRpcException('Authentication failed - check credentials');
    } else if (response.statusCode == 404) {
      throw ShellyRpcException('RPC method not found - device may not support RPC protocol');
    } else {
      throw ShellyRpcException(
        'HTTP ${response.statusCode}: ${response.reasonPhrase}',
      );
    }
  }
}

/// Custom exception class for Shelly RPC errors
class ShellyRpcException implements Exception {
  final String message;
  
  const ShellyRpcException(this.message);
  
  @override
  String toString() => 'ShellyRpcException: $message';
}
