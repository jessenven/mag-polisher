import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_config.dart';

class ConfigService {
  static const String _configKey = 'app_config';
  
  /// Singleton instance
  static final ConfigService _instance = ConfigService._internal();
  factory ConfigService() => _instance;
  ConfigService._internal();

  /// Current app configuration
  AppConfig _currentConfig = const AppConfig();
  AppConfig get currentConfig => _currentConfig;

  /// Load configuration from shared preferences
  Future<AppConfig> loadConfig() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final configJson = prefs.getString(_configKey);
      
      if (configJson != null) {
        final Map<String, dynamic> configMap = jsonDecode(configJson);
        _currentConfig = AppConfig.fromJson(configMap);
      } else {
        // No saved config, use default
        _currentConfig = const AppConfig();
        // Save the default config
        await saveConfig(_currentConfig);
      }
    } catch (e) {
      // If loading fails, use default config
      _currentConfig = const AppConfig();
      print('Error loading config: $e');
    }
    
    return _currentConfig;
  }

  /// Save configuration to shared preferences
  Future<void> saveConfig(AppConfig config) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final configJson = jsonEncode(config.toJson());
      await prefs.setString(_configKey, configJson);
      _currentConfig = config;
    } catch (e) {
      print('Error saving config: $e');
      throw Exception('Failed to save configuration: $e');
    }
  }

  /// Update only the device IP
  Future<void> updateDeviceIp(String deviceIp) async {
    final newConfig = _currentConfig.copyWith(deviceIp: deviceIp);
    await saveConfig(newConfig);
  }

  /// Update only the minutes between pauses
  Future<void> updateMinutesBetweenPauses(int minutes) async {
    final newConfig = _currentConfig.copyWith(minutesBetweenPauses: minutes);
    await saveConfig(newConfig);
  }

  /// Update only the seconds to pause
  Future<void> updateSecondsToPause(int seconds) async {
    final newConfig = _currentConfig.copyWith(secondsToPause: seconds);
    await saveConfig(newConfig);
  }

  /// Reset configuration to defaults
  Future<void> resetToDefaults() async {
    await saveConfig(const AppConfig());
  }

  /// Initialize the service (call this on app startup)
  Future<void> initialize() async {
    await loadConfig();
  }
}
