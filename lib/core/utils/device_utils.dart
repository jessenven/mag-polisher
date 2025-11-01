class DeviceUtils {
  /// Formats uptime from seconds to a human-readable string
  static String formatUptime(int seconds) {
    final duration = Duration(seconds: seconds);
    return '${duration.inHours}h ${duration.inMinutes % 60}m';
  }
  
  /// Validates if an IP address format is valid (basic validation)
  static bool isValidIp(String ip) {
    final ipRegex = RegExp(
      r'^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$'
    );
    
    if (!ipRegex.hasMatch(ip)) return false;
    
    final parts = ip.split('.');
    for (final part in parts) {
      final num = int.tryParse(part);
      if (num == null || num < 0 || num > 255) return false;
    }
    
    return true;
  }
  
  /// Formats a boolean switch state to ON/OFF string
  static String formatSwitchState(bool state) {
    return state ? 'ON' : 'OFF';
  }
  
  /// Gets the appropriate status message with emoji
  static String getStatusMessage(bool isConnected, String? error) {
    if (error != null) {
      return 'Error: $error ❌';
    }
    
    return isConnected 
      ? 'Connected ✅ (GET-based RPC)' 
      : 'Not reachable ❌';
  }
  
  /// Extracts device model from device info response
  static String extractDeviceModel(Map<String, dynamic> deviceInfo) {
    return deviceInfo['model'] ?? 'Unknown';
  }
  
  /// Extracts firmware version from device info response
  static String extractFirmwareVersion(Map<String, dynamic> deviceInfo) {
    return deviceInfo['fw_id'] ?? 'Unknown';
  }
  
  /// Extracts switch state from status response
  static bool extractSwitchState(Map<String, dynamic> status, int switchId) {
    final switchKey = 'switch:$switchId';
    return status[switchKey]?['output'] == true;
  }
  
  /// Extracts uptime from status response
  static String extractUptimeString(Map<String, dynamic> status) {
    if (status.containsKey('sys') && status['sys']['uptime'] != null) {
      return formatUptime(status['sys']['uptime']);
    }
    return 'Unknown';
  }
}
