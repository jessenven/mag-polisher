import 'dart:async';
import 'dart:convert';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'shelly_rpc_controller.dart';
import '../models/app_config.dart';

// The callback function should always be a top-level or static function.
@pragma('vm:entry-point')
void startPolishCallback() {
  FlutterForegroundTask.setTaskHandler(PolishTaskHandler());
}

/// TaskHandler that runs in a separate isolate for background execution
/// Manages the polish timer, device monitoring, and auto-pause cycles
class PolishTaskHandler extends TaskHandler {
  // Timer state
  DateTime? _startTime;
  int _timerMinutes = 15;
  Duration _totalPausedTime = Duration.zero;
  DateTime? _pausedAt;
  bool _isRunning = false;
  bool _isTimerPaused = false;
  bool _isPaused = false; // For auto-pause
  bool _isInAutoPause = false;
  
  // Monitoring timers
  Timer? _statusMonitorTimer;
  Timer? _idleMonitorTimer;
  Timer? _pauseTimer;
  
  // Configuration
  late ShellyRpcController _controller;
  AppConfig _config = const AppConfig();
  bool _pauseFeatureEnabled = false;
  DateTime? _nextPauseTime;
  
  // Track if we're currently executing a pause cycle
  bool _executingPauseCycle = false;

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    print('[TaskHandler] onStart called with starter: ${starter.name}');
    
    // Load configuration and timer settings from SharedPreferences
    await _loadSettings();
    
    // Initialize controller with loaded config
    _controller = ShellyRpcController(
      deviceIp: _config.deviceIp,
      timeout: const Duration(seconds: 10),
    );
    
    // Always start idle monitoring - timer will be started via command
    _startIdleMonitoring();
  }

  @override
  Future<void> onRepeatEvent(DateTime timestamp) async {
    // This is called every second (based on ForegroundTaskOptions interval)
    
    if (!_isRunning) {
      return;
    }
    
    if (_isTimerPaused || _isPaused) {
      // Timer is paused, just send current state
      _sendStatusUpdate();
      return;
    }
    
    // Calculate remaining time
    final now = DateTime.now();
    final elapsed = now.difference(_startTime!) - _totalPausedTime;
    final totalDuration = Duration(minutes: _timerMinutes);
    final remaining = totalDuration - elapsed;
    
    if (remaining.isNegative || remaining.inSeconds <= 0) {
      // Timer complete
      await _completeTimer();
      return;
    }
    
    // Send status update to UI
    _sendStatusUpdate(remaining: remaining);
    
    // Update notification with remaining time
    await _updateNotification(remaining);
  }

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    print('[TaskHandler] onDestroy called (isTimeout: $isTimeout)');
    
    // Cancel all timers
    _statusMonitorTimer?.cancel();
    _idleMonitorTimer?.cancel();
    _pauseTimer?.cancel();
    
    // Turn off device if it's still on
    if (_isRunning) {
      if (_config.useSimulatedDevice) {
        print('[TaskHandler] 🔴 SIMULATED: Device turned OFF (service destroyed)');
      } else {
        try {
          await _controller.setSwitch(0, false);
        } catch (e) {
          print('[TaskHandler] Failed to turn off device on destroy: $e');
        }
      }
    }
  }

  @override
  void onReceiveData(Object data) {
    print('[TaskHandler] onReceiveData: $data');
    
    if (data is Map) {
      final command = data['command'] as String?;
      
      switch (command) {
        case 'start':
          _handleStartCommand(data);
          break;
        case 'pause':
          _handlePauseCommand();
          break;
        case 'resume':
          _handleResumeCommand();
          break;
        case 'stop':
          _handleStopCommand();
          break;
        case 'updateConfig':
          _handleUpdateConfig(data);
          break;
        default:
          print('[TaskHandler] Unknown command: $command');
      }
    }
  }

  @override
  void onNotificationButtonPressed(String id) {
    print('[TaskHandler] onNotificationButtonPressed: $id');
    
    if (id == 'btn_stop') {
      _handleStopCommand();
    } else if (id == 'btn_pause') {
      _handlePauseCommand();
    } else if (id == 'btn_resume') {
      _handleResumeCommand();
    }
  }

  @override
  void onNotificationPressed() {
    print('[TaskHandler] onNotificationPressed - bringing app to foreground');
    FlutterForegroundTask.launchApp('/');
  }

  // Private helper methods

  Future<void> _loadSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      
      // Load timer duration
      _timerMinutes = prefs.getInt('timer_duration') ?? 15;
      
      // Load pause feature enabled state
      _pauseFeatureEnabled = prefs.getBool('pause_feature_enabled') ?? false;
      
      // Load config
      final configJson = prefs.getString('app_config');
      if (configJson != null) {
        final Map<String, dynamic> configMap = jsonDecode(configJson);
        _config = AppConfig.fromJson(configMap);
      }
      
      print('[TaskHandler] Loaded settings: timer=$_timerMinutes min, pauseEnabled=$_pauseFeatureEnabled, deviceIp=${_config.deviceIp}');
    } catch (e) {
      print('[TaskHandler] Error loading settings: $e');
      // Use defaults if loading fails
      _config = const AppConfig();
      _timerMinutes = 15;
      _pauseFeatureEnabled = false;
    }
  }

  void _startTimer() {
    print('[TaskHandler] Starting timer: $_timerMinutes minutes');
    print('[TaskHandler] Config check: useSimulatedDevice=${_config.useSimulatedDevice}, deviceIp=${_config.deviceIp}');
    
    _startTime = DateTime.now();
    _isRunning = true;
    _isTimerPaused = false;
    _isPaused = false;
    _totalPausedTime = Duration.zero;
    _pausedAt = null;
    
    // Turn on device
    if (_config.useSimulatedDevice) {
      print('[TaskHandler] 🟢 SIMULATED: Device turned ON');
      _sendStatusUpdate(isDeviceOn: true);
    } else {
      print('[TaskHandler] Making REAL API call to device at ${_config.deviceIp}...');
      _controller.setSwitch(0, true).then((_) {
        print('[TaskHandler] ✅ Device turned ON successfully');
        _sendStatusUpdate(isDeviceOn: true);
      }).catchError((e) {
        print('[TaskHandler] ❌ Failed to turn on device: $e');
        _sendError('Failed to start device: $e');
      });
    }
    
    // Stop idle monitoring and start status monitoring
    _idleMonitorTimer?.cancel();
    _idleMonitorTimer = null;
    _startStatusMonitoring();
    
    // Schedule first pause if enabled
    if (_pauseFeatureEnabled) {
      _schedulePause();
    }
  }

  void _handleStartCommand(Map data) {
    print('[TaskHandler] Handle start command with data: $data');
    
    // Extract settings from command
    if (data.containsKey('timerMinutes')) {
      _timerMinutes = data['timerMinutes'] as int;
      print('[TaskHandler] Received timerMinutes: $_timerMinutes');
    }
    if (data.containsKey('pauseFeatureEnabled')) {
      _pauseFeatureEnabled = data['pauseFeatureEnabled'] as bool;
      print('[TaskHandler] Received pauseFeatureEnabled: $_pauseFeatureEnabled');
    }
    
    // Update config with all settings
    if (data.containsKey('deviceIp')) {
      _config = _config.copyWith(deviceIp: data['deviceIp'] as String);
      print('[TaskHandler] Received deviceIp: ${_config.deviceIp}');
    }
    if (data.containsKey('minutesBetweenPauses')) {
      _config = _config.copyWith(minutesBetweenPauses: data['minutesBetweenPauses'] as int);
    }
    if (data.containsKey('secondsToPause')) {
      _config = _config.copyWith(secondsToPause: data['secondsToPause'] as int);
    }
    if (data.containsKey('useSimulatedDevice')) {
      _config = _config.copyWith(useSimulatedDevice: data['useSimulatedDevice'] as bool);
      print('[TaskHandler] ⚡ Received useSimulatedDevice: ${data['useSimulatedDevice']} -> Config now: ${_config.useSimulatedDevice}');
    } else {
      print('[TaskHandler] ⚠️ WARNING: useSimulatedDevice NOT in start command data!');
    }
    
    // Update controller with new IP if changed
    _controller = ShellyRpcController(
      deviceIp: _config.deviceIp,
      timeout: const Duration(seconds: 10),
    );
    
    _startTimer();
  }

  void _handlePauseCommand() {
    if (!_isRunning || _isTimerPaused) return;
    
    print('[TaskHandler] Pausing timer');
    
    _pausedAt = DateTime.now();
    _isTimerPaused = true;
    
    // Stop monitoring timers
    _statusMonitorTimer?.cancel();
    _statusMonitorTimer = null;
    _pauseTimer?.cancel();
    _pauseTimer = null;
    
    // Turn off device
    if (_config.useSimulatedDevice) {
      print('[TaskHandler] 🔴 SIMULATED: Device turned OFF (paused)');
      _sendStatusUpdate(isDeviceOn: false);
      _updateNotificationPaused();
    } else {
      _controller.setSwitch(0, false).then((_) {
        print('[TaskHandler] Device turned OFF (paused)');
        _sendStatusUpdate(isDeviceOn: false);
        _updateNotificationPaused();
      }).catchError((e) {
        print('[TaskHandler] Failed to turn off device: $e');
        _sendError('Failed to pause device: $e');
      });
    }
  }

  void _handleResumeCommand() {
    if (!_isTimerPaused) return;
    
    print('[TaskHandler] Resuming timer');
    
    // Add paused duration to total
    if (_pausedAt != null) {
      _totalPausedTime += DateTime.now().difference(_pausedAt!);
      _pausedAt = null;
    }
    
    _isTimerPaused = false;
    
    // Turn on device
    if (_config.useSimulatedDevice) {
      print('[TaskHandler] 🟢 SIMULATED: Device turned ON (resumed)');
      _sendStatusUpdate(isDeviceOn: true);
      
      // Restart monitoring
      _startStatusMonitoring();
      
      // Reschedule pause if enabled
      if (_pauseFeatureEnabled) {
        _schedulePause();
      }
    } else {
      _controller.setSwitch(0, true).then((_) {
        print('[TaskHandler] Device turned ON (resumed)');
        _sendStatusUpdate(isDeviceOn: true);
        
        // Restart monitoring
        _startStatusMonitoring();
        
        // Reschedule pause if enabled
        if (_pauseFeatureEnabled) {
          _schedulePause();
        }
      }).catchError((e) {
        print('[TaskHandler] Failed to turn on device: $e');
        _sendError('Failed to resume device: $e');
      });
    }
  }

  void _handleStopCommand() {
    print('[TaskHandler] Stopping timer');
    
    _isRunning = false;
    _isTimerPaused = false;
    _isPaused = false;
    _totalPausedTime = Duration.zero;
    _pausedAt = null;
    _startTime = null;
    
    // Cancel all timers
    _statusMonitorTimer?.cancel();
    _statusMonitorTimer = null;
    _pauseTimer?.cancel();
    _pauseTimer = null;
    
    // Turn off device
    if (_config.useSimulatedDevice) {
      print('[TaskHandler] 🔴 SIMULATED: Device turned OFF (stopped)');
      _sendStatusUpdate(isDeviceOn: false, stopped: true);
      FlutterForegroundTask.stopService();
    } else {
      _controller.setSwitch(0, false).then((_) {
        print('[TaskHandler] Device turned OFF (stopped)');
        _sendStatusUpdate(isDeviceOn: false, stopped: true);
        FlutterForegroundTask.stopService();
      }).catchError((e) {
        print('[TaskHandler] Failed to turn off device: $e');
        _sendError('Failed to stop device: $e');
        FlutterForegroundTask.stopService();
      });
    }
  }

  void _handleUpdateConfig(Map data) {
    print('[TaskHandler] Updating config');
    
    if (data.containsKey('deviceIp')) {
      final deviceIp = data['deviceIp'] as String;
      _config = _config.copyWith(deviceIp: deviceIp);
      _controller = ShellyRpcController(
        deviceIp: _config.deviceIp,
        timeout: const Duration(seconds: 10),
      );
    }
    
    if (data.containsKey('minutesBetweenPauses')) {
      final minutes = data['minutesBetweenPauses'] as int;
      _config = _config.copyWith(minutesBetweenPauses: minutes);
    }
    
    if (data.containsKey('secondsToPause')) {
      final seconds = data['secondsToPause'] as int;
      _config = _config.copyWith(secondsToPause: seconds);
    }
    
    if (data.containsKey('useSimulatedDevice')) {
      _config = _config.copyWith(useSimulatedDevice: data['useSimulatedDevice'] as bool);
      print('[TaskHandler] Switched to ${_config.useSimulatedDevice ? "SIMULATED" : "REAL"} device control');
    }
    
    if (data.containsKey('pauseFeatureEnabled')) {
      _pauseFeatureEnabled = data['pauseFeatureEnabled'] as bool;
      
      // If disabling pause feature, cancel current pause timer
      if (!_pauseFeatureEnabled && _pauseTimer != null) {
        _pauseTimer?.cancel();
        _pauseTimer = null;
        _nextPauseTime = null;
      }
      // If enabling pause feature and running, schedule pause
      else if (_pauseFeatureEnabled && _isRunning && !_isTimerPaused) {
        _schedulePause();
      }
    }
  }

  void _startStatusMonitoring() {
    // Monitor device status every 5 seconds while running
    _statusMonitorTimer?.cancel();
    _statusMonitorTimer = Timer.periodic(const Duration(seconds: 5), (timer) async {
      if (!_isRunning || _isTimerPaused) {
        timer.cancel();
        _statusMonitorTimer = null;
        return;
      }
      
      // Skip during auto-pause
      if (_isInAutoPause || _executingPauseCycle) {
        return;
      }
      
      if (_config.useSimulatedDevice) {
        print('[TaskHandler] 📡 SIMULATED: Status check - device still ON');
      } else {
        try {
          final status = await _controller.getSwitchStatus(0);
          final isOn = status['output'] as bool? ?? false;
          
          if (!isOn) {
            // Device was manually turned off
            print('[TaskHandler] Device manually turned off - stopping timer');
            _sendMessage('device_manual_off', 'Device was manually turned off');
            _handleStopCommand();
          }
        } catch (e) {
          print('[TaskHandler] Status monitoring error: $e');
          // Continue monitoring - might be temporary network issue
        }
      }
    });
  }

  void _startIdleMonitoring() {
    // Monitor for manual device activation every 10 seconds when not running
    _idleMonitorTimer?.cancel();
    _idleMonitorTimer = Timer.periodic(const Duration(seconds: 10), (timer) async {
      if (_isRunning || _isTimerPaused) {
        timer.cancel();
        _idleMonitorTimer = null;
        return;
      }
      
      if (_config.useSimulatedDevice) {
        print('[TaskHandler] 📡 SIMULATED: Idle check - device still OFF');
      } else {
        try {
          final status = await _controller.getSwitchStatus(0);
          final isOn = status['output'] as bool? ?? false;
          
          if (isOn) {
            // Device was manually turned on
            print('[TaskHandler] Device manually turned on - starting timer');
            timer.cancel();
            _idleMonitorTimer = null;
            _sendMessage('device_manual_on', 'Device was manually turned on');
            _startTimer();
          }
        } catch (e) {
          print('[TaskHandler] Idle monitoring error: $e');
          // Continue monitoring
        }
      }
    });
  }

  void _schedulePause() {
    if (!_pauseFeatureEnabled || !_isRunning) return;
    
    _pauseTimer?.cancel();
    
    final pauseInterval = Duration(minutes: _config.minutesBetweenPauses);
    _nextPauseTime = DateTime.now().add(pauseInterval);
    
    print('[TaskHandler] Scheduling pause in ${_config.minutesBetweenPauses} minutes');
    
    _pauseTimer = Timer(pauseInterval, _executePause);
    
    // Send updated next pause time to UI
    _sendStatusUpdate();
  }

  Future<void> _executePause() async {
    if (!_isRunning || _isTimerPaused || _executingPauseCycle) return;
    
    print('[TaskHandler] Executing auto-pause cycle');
    
    _executingPauseCycle = true;
    _isInAutoPause = true;
    
    if (_config.useSimulatedDevice) {
      print('[TaskHandler] 🔴 SIMULATED: Device turned OFF for auto-pause');
      _isPaused = true;
      _sendStatusUpdate(isDeviceOn: false, autoPause: true);
      
      print('[TaskHandler] Pausing for ${_config.secondsToPause} seconds');
      await Future.delayed(Duration(seconds: _config.secondsToPause));
      
      _isInAutoPause = false;
      print('[TaskHandler] 🟢 SIMULATED: Device turned ON after auto-pause');
      _isPaused = false;
      _sendStatusUpdate(isDeviceOn: true, autoPauseResume: true);
      
      print('[TaskHandler] Auto-pause complete, resuming');
      _executingPauseCycle = false;
      _schedulePause();
    } else {
      try {
        await _controller.setSwitch(0, false);
        _isPaused = true;
        _sendStatusUpdate(isDeviceOn: false, autoPause: true);
        
        print('[TaskHandler] Pausing for ${_config.secondsToPause} seconds');
        await Future.delayed(Duration(seconds: _config.secondsToPause));
        
        _isInAutoPause = false;
        await _controller.setSwitch(0, true);
        _isPaused = false;
        _sendStatusUpdate(isDeviceOn: true, autoPauseResume: true);
        
        print('[TaskHandler] Auto-pause complete, resuming');
        _executingPauseCycle = false;
        _schedulePause();
      } catch (e) {
        print('[TaskHandler] Failed to execute pause: $e');
        _isInAutoPause = false;
        _executingPauseCycle = false;
        _sendError('Failed to execute auto-pause: $e');
      }
    }
  }

  Future<void> _completeTimer() async {
    print('[TaskHandler] Timer complete!');
    
    _isRunning = false;
    
    // Cancel timers
    _statusMonitorTimer?.cancel();
    _statusMonitorTimer = null;
    _pauseTimer?.cancel();
    _pauseTimer = null;
    
    // Turn off device
    if (_config.useSimulatedDevice) {
      print('[TaskHandler] 🔴 SIMULATED: Device turned OFF (timer complete)');
    } else {
      try {
        await _controller.setSwitch(0, false);
      } catch (e) {
        print('[TaskHandler] Failed to turn off device on completion: $e');
      }
    }
    
    // Send completion message to UI
    _sendMessage('timer_complete', 'Polishing complete!');
    
    // Stop the foreground service
    FlutterForegroundTask.stopService();
  }

  void _sendStatusUpdate({
    Duration? remaining,
    bool? isDeviceOn,
    bool stopped = false,
    bool autoPause = false,
    bool autoPauseResume = false,
  }) {
    final data = {
      'type': 'status_update',
      'isRunning': _isRunning,
      'isTimerPaused': _isTimerPaused,
      'isPaused': _isPaused,
      'isDeviceOn': isDeviceOn,
      'stopped': stopped,
      'autoPause': autoPause,
      'autoPauseResume': autoPauseResume,
    };
    
    if (remaining != null) {
      data['remainingSeconds'] = remaining.inSeconds;
    } else if (_isRunning && _startTime != null && !_isTimerPaused) {
      // Calculate current remaining time
      final now = DateTime.now();
      final elapsed = now.difference(_startTime!) - _totalPausedTime;
      final totalDuration = Duration(minutes: _timerMinutes);
      final currentRemaining = totalDuration - elapsed;
      if (!currentRemaining.isNegative) {
        data['remainingSeconds'] = currentRemaining.inSeconds;
      }
    }
    
    if (_nextPauseTime != null && _pauseFeatureEnabled) {
      data['nextPauseTime'] = _nextPauseTime!.toIso8601String();
    }
    
    FlutterForegroundTask.sendDataToMain(data);
  }

  void _sendMessage(String messageType, String message) {
    FlutterForegroundTask.sendDataToMain({
      'type': messageType,
      'message': message,
    });
  }

  void _sendError(String error) {
    FlutterForegroundTask.sendDataToMain({
      'type': 'error',
      'message': error,
    });
  }

  Future<void> _updateNotification(Duration remaining) async {
    final minutes = remaining.inMinutes;
    final seconds = remaining.inSeconds % 60;
    final timeString = '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
    
    await FlutterForegroundTask.updateService(
      notificationTitle: 'Polishing in Progress',
      notificationText: 'Time remaining: $timeString',
    );
  }

  Future<void> _updateNotificationPaused() async {
    await FlutterForegroundTask.updateService(
      notificationTitle: 'Polishing Paused',
      notificationText: 'Timer is paused',
    );
  }
}

