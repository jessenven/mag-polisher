import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';

import '../models/polish_state.dart';
import '../models/app_config.dart';
import '../services/shelly_rpc_controller.dart';
import '../services/config_service.dart';
import '../services/polish_task_handler.dart';

import 'home_screen.dart';
import 'config_screen.dart';

class PolishScreen extends StatefulWidget {
  const PolishScreen({super.key});

  @override
  State<PolishScreen> createState() => _PolishScreenState();
}

class _PolishScreenState extends State<PolishScreen> {

  final TextEditingController _timerController = TextEditingController(text: '15');
  
  PolishState _polishState = const PolishState(
    remainingTime: Duration(minutes: 15), // Initialize with default timer duration
  );
  
  late ShellyRpcController _controller;
  final ConfigService _configService = ConfigService();
  AppConfig _appConfig = const AppConfig();
  
  // Foreground service state
  bool _isServiceRunning = false;

  @override
  void initState() {
    super.initState();
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    await _loadConfig();
    await _loadSavedTimerDuration();
    await _loadPauseFeatureSetting();
    _updateController();
    _initForegroundTask();
    
    // Request notification permission (Android 13+)
    await _requestNotificationPermission();
    
    _checkConnection();
    
    // Check if service is already running (e.g., after app restart)
    _isServiceRunning = await FlutterForegroundTask.isRunningService;
    if (_isServiceRunning) {
      setState(() {
        _polishState = _polishState.copyWith(isRunning: true);
      });
    }
  }

  Future<void> _requestNotificationPermission() async {
    // Request notification permission for Android 13+ (API 33+)
    final NotificationPermission notificationPermissionStatus =
        await FlutterForegroundTask.checkNotificationPermission();
    if (notificationPermissionStatus != NotificationPermission.granted) {
      await FlutterForegroundTask.requestNotificationPermission();
    }
  }

  void _initForegroundTask() {
    // Initialize foreground task settings
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'mag_polisher_channel_v2',
        channelName: 'Mag Polisher Service',
        channelDescription: 'This notification appears when the polishing timer is running.',
        channelImportance: NotificationChannelImportance.HIGH,
        priority: NotificationPriority.HIGH,
        showWhen: true,
        visibility: NotificationVisibility.VISIBILITY_PUBLIC,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: true,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.repeat(1000), // Update every second
        autoRunOnBoot: false,
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
    
    // Set up data receiver to handle messages from TaskHandler
    FlutterForegroundTask.addTaskDataCallback(_onReceiveTaskData);
  }

  void _onReceiveTaskData(Object data) {
    if (!mounted) return;
    
    if (data is Map) {
      final type = data['type'] as String?;
      
      switch (type) {
        case 'status_update':
          _handleStatusUpdate(data);
          break;
        case 'timer_complete':
          _handleTimerComplete(data);
          break;
        case 'device_manual_off':
          _showSnackBar(data['message'] as String? ?? 'Device manually turned off', AppTheme.warningColor);
          break;
        case 'device_manual_on':
          _showSnackBar(data['message'] as String? ?? 'Device manually turned on', AppTheme.successColor);
          break;
        case 'error':
          _showSnackBar(data['message'] as String? ?? 'Error occurred', AppTheme.errorColor);
          break;
      }
    }
  }

  void _handleStatusUpdate(Map data) {
    setState(() {
      if (data.containsKey('isRunning')) {
        _polishState = _polishState.copyWith(isRunning: data['isRunning'] as bool);
      }
      
      if (data.containsKey('isTimerPaused')) {
        _polishState = _polishState.copyWith(isTimerPaused: data['isTimerPaused'] as bool);
      }
      
      if (data.containsKey('isPaused')) {
        _polishState = _polishState.copyWith(isPaused: data['isPaused'] as bool);
      }
      
      if (data.containsKey('isDeviceOn')) {
        final isOn = data['isDeviceOn'] as bool?;
        if (isOn != null) {
          _polishState = _polishState.copyWith(isDeviceOn: isOn);
        }
      }
      
      if (data.containsKey('remainingSeconds')) {
        final seconds = data['remainingSeconds'] as int;
        _polishState = _polishState.copyWith(
          remainingTime: Duration(seconds: seconds),
        );
      }
      
      if (data.containsKey('nextPauseTime')) {
        final nextPauseStr = data['nextPauseTime'] as String?;
        if (nextPauseStr != null) {
          _polishState = _polishState.copyWith(
            nextPauseTime: DateTime.parse(nextPauseStr),
          );
        }
      }
      
      if (data.containsKey('stopped') && data['stopped'] == true) {
        // Timer was stopped
        _polishState = _polishState.copyWith(
          isRunning: false,
          isTimerPaused: false,
          isPaused: false,
          startTime: null,
          remainingTime: Duration(minutes: _polishState.timerMinutes),
          nextPauseTime: null,
        );
        _isServiceRunning = false;
      }
      
      if (data.containsKey('autoPause') && data['autoPause'] == true) {
        _showSnackBar('Pausing for ${_appConfig.secondsToPause} seconds...', AppTheme.warningColor);
      }
      
      if (data.containsKey('autoPauseResume') && data['autoPauseResume'] == true) {
        _showSnackBar('Resuming polishing', AppTheme.successColor);
      }
    });
  }

  void _handleTimerComplete(Map data) {
    setState(() {
      _polishState = _polishState.copyWith(
        isRunning: false,
        isTimerPaused: false,
        isPaused: false,
        startTime: null,
        remainingTime: Duration(minutes: _polishState.timerMinutes),
        nextPauseTime: null,
      );
      _isServiceRunning = false;
    });
    
    _showCompletionNotification();
  }

  Future<void> _loadConfig() async {
    try {
      _appConfig = await _configService.loadConfig();
    } catch (e) {
      print('Error loading config: $e');
      // Use default config if loading fails
      _appConfig = const AppConfig();
    }
  }

  @override
  void dispose() {
    _timerController.dispose();
    FlutterForegroundTask.removeTaskDataCallback(_onReceiveTaskData);
    super.dispose();
  }

  void _updateController() {
    _controller = ShellyRpcController(
      deviceIp: _appConfig.deviceIp,
      timeout: AppConstants.defaultTimeout,
    );
    _checkConnection();
  }


  Future<void> _checkConnection() async {
    try {
      setState(() {
        _polishState = _polishState.copyWith(connectionStatus: 'Testing...');
      });
      
      final isConnected = await _controller.testConnection();
      setState(() {
        _polishState = _polishState.copyWith(
          isConnected: isConnected,
          connectionStatus: isConnected ? 'Connected ✅' : 'Not reachable ❌',
        );
      });
    } catch (e) {
      setState(() {
        _polishState = _polishState.copyWith(
          isConnected: false,
          connectionStatus: 'Error: $e ❌',
        );
      });
    }
  }

  Future<void> _toggleStartPause() async {
    if (!_polishState.isConnected) {
      _showSnackBar('Please connect to device first', AppTheme.errorColor);
      return;
    }

    if (_polishState.isRunning && !_polishState.isTimerPaused) {
      // Currently running - pause it
      _pausePolishing();
    } else if (_polishState.isTimerPaused) {
      // Currently paused - resume it
      _resumePolishing();
    } else {
      // Not running - start new timer
      await _startForegroundService();
    }
  }

  Future<void> _startForegroundService() async {
    // Save pause feature setting before starting
    await _savePauseFeatureSetting();
    
    if (await FlutterForegroundTask.isRunningService) {
      // Service already running, restart it
      await FlutterForegroundTask.restartService();
    } else {
      // Start new service
      await FlutterForegroundTask.startService(
        serviceId: 256,
        notificationTitle: 'Polishing in Progress',
        notificationText: 'Timer running...',
        notificationButtons: [
          const NotificationButton(id: 'btn_stop', text: 'Stop'),
        ],
        callback: startPolishCallback,
      );
      
      // Check if service started successfully
      _isServiceRunning = await FlutterForegroundTask.isRunningService;
      
      if (_isServiceRunning) {
        // Give the service a moment to fully initialize
        await Future.delayed(const Duration(milliseconds: 500));
        
        // Send start command to TaskHandler
        final startCommand = {
          'command': 'start',
          'timerMinutes': _polishState.timerMinutes,
          'pauseFeatureEnabled': _polishState.pauseFeatureEnabled,
          'deviceIp': _appConfig.deviceIp,
          'minutesBetweenPauses': _appConfig.minutesBetweenPauses,
          'secondsToPause': _appConfig.secondsToPause,
          'useSimulatedDevice': _appConfig.useSimulatedDevice,
        };
        print('[UI] Sending start command: $startCommand');
        FlutterForegroundTask.sendDataToTask(startCommand);
        
        setState(() {
          _polishState = _polishState.copyWith(
            isRunning: true,
            startTime: DateTime.now(),
          );
        });
        
        _showSnackBar('Polishing started!', AppTheme.successColor);
      } else {
        _showSnackBar('Failed to start foreground service', AppTheme.errorColor);
      }
    }
  }

  void _pausePolishing() {
    if (!_polishState.isRunning || _polishState.isTimerPaused) return;

    FlutterForegroundTask.sendDataToTask({
      'command': 'pause',
    });
    
    _showSnackBar('Pausing timer...', AppTheme.warningColor);
  }

  void _resumePolishing() {
    if (!_polishState.isTimerPaused) return;

    FlutterForegroundTask.sendDataToTask({
      'command': 'resume',
    });
    
    _showSnackBar('Resuming timer...', AppTheme.successColor);
  }

  Future<void> _stopPolishing() async {
    FlutterForegroundTask.sendDataToTask({
      'command': 'stop',
    });
    
    _showSnackBar('Stopping timer...', AppTheme.infoColor);
  }


  Future<void> _loadSavedTimerDuration() async {
    final prefs = await SharedPreferences.getInstance();
    final savedDuration = prefs.getInt('timer_duration') ?? 15; // Default to 15 if not saved
    
    _timerController.text = savedDuration.toString();
    setState(() {
      _polishState = _polishState.copyWith(
        timerMinutes: savedDuration,
        remainingTime: Duration(minutes: savedDuration),
      );
    });
  }

  Future<void> _loadPauseFeatureSetting() async {
    final prefs = await SharedPreferences.getInstance();
    final pauseEnabled = prefs.getBool('pause_feature_enabled') ?? false;
    
    setState(() {
      _polishState = _polishState.copyWith(pauseFeatureEnabled: pauseEnabled);
    });
  }

  Future<void> _savePauseFeatureSetting() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('pause_feature_enabled', _polishState.pauseFeatureEnabled);
  }

  Future<void> _saveTimerDuration(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('timer_duration', minutes);
  }

  void _updateTimerMinutes(String value) {
    final minutes = int.tryParse(value);
    if (minutes != null && minutes >= 1 && minutes <= 30) {
      setState(() {
        _polishState = _polishState.copyWith(
          timerMinutes: minutes,
          // Reset remaining time to new duration if not currently running
          remainingTime: _polishState.isRunning ? _polishState.remainingTime : Duration(minutes: minutes),
        );
      });
      _saveTimerDuration(minutes); // Save to persistent storage
    }
  }

  void _adjustTimerDuration(int change) {
    final newDuration = (_polishState.timerMinutes + change).clamp(1, 30);
    
    if (newDuration != _polishState.timerMinutes) {
      _timerController.text = newDuration.toString();
      setState(() {
        _polishState = _polishState.copyWith(
          timerMinutes: newDuration,
          // Reset remaining time to new duration if not currently running
          remainingTime: _polishState.isRunning ? _polishState.remainingTime : Duration(minutes: newDuration),
        );
      });
      _saveTimerDuration(newDuration); // Save to persistent storage
    }
  }



  void _togglePauseFeature(bool enabled) {
    setState(() {
      _polishState = _polishState.copyWith(pauseFeatureEnabled: enabled);
    });
    
    // Save the setting
    _savePauseFeatureSetting();
    
    // If service is running, update it
    if (_isServiceRunning) {
      FlutterForegroundTask.sendDataToTask({
        'command': 'updateConfig',
        'pauseFeatureEnabled': enabled,
      });
    }
  }


  void _showCompletionNotification() async {
    // Play system notification sound
    _playSystemCompletionSound();
    
    // Show enhanced toast message with dialog
    _showCompletionDialog();
    
    // Create a distinctive "beep beep beep" pattern using haptic feedback
    _playHapticBeepPattern();
  }

  void _playSystemCompletionSound() async {
    try {
      // Play system notification sound - works on both iOS and Android
      await FlutterRingtonePlayer().play(
        android: AndroidSounds.notification,
        ios: IosSounds.glass,
        looping: false,
        volume: 1.0,
      );
    } catch (e) {
      print('Could not play system sound: $e');
      // Fallback to just haptic feedback if sound fails
    }
  }

  void _showCompletionDialog() {
    showDialog(
      context: context,
      barrierDismissible: false, // Prevent dismissal by tapping outside
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: AppTheme.successBackground,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          icon: const Icon(Icons.celebration, size: 48, color: Colors.amber),
          title: const Text(
            '🎉 Polishing Complete! 🎉',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: Colors.green,
            ),
          ),
          content: const Text(
            'Your polishing session has finished successfully!',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16),
          ),
          actions: [
            Center(
              child: ElevatedButton.icon(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.check),
                label: const Text('OK'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.successColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _playHapticBeepPattern() async {
    // Create a distinctive "beep-beep-beep" pattern using haptic feedback
    
    // First beep (high intensity)
    HapticFeedback.heavyImpact();
    await Future.delayed(const Duration(milliseconds: 150));
    
    // Second beep (medium intensity)
    HapticFeedback.mediumImpact();
    await Future.delayed(const Duration(milliseconds: 150));
    
    // Third beep (high intensity) 
    HapticFeedback.heavyImpact();
    await Future.delayed(const Duration(milliseconds: 200));
    
    // Final long vibration for emphasis
    HapticFeedback.heavyImpact();
    await Future.delayed(const Duration(milliseconds: 100));
    HapticFeedback.mediumImpact();
  }

  void _showSnackBar(String message, Color color) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: color,
          duration: const Duration(seconds: 5), // Longer duration for completion message
        ),
      );
    }
  }

  Widget _buildTimerDisplay() {
    // Calculate progress for progress bar
    double progress = 0.0;
    if (_polishState.isRunning && _polishState.remainingTime != null) {
      final totalDuration = Duration(minutes: _polishState.timerMinutes);
      final elapsed = totalDuration - _polishState.remainingTime!;
      progress = elapsed.inMilliseconds / totalDuration.inMilliseconds;
      progress = progress.clamp(0.0, 1.0);
    }

    return Card(
      child: Stack(
        children: [
          // Crystal background for entire card
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12), // Match Card's border radius
              child: Image.asset(
                'assets/Crystal.jpeg',
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => Container(),
              ),
            ),
          ),
          // Card content with semi-transparent background
          Container(
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.85),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Padding(
              padding: const EdgeInsets.all(AppConstants.cardPadding),
              child: Column(
                children: [
                  // Always reserve space for heading and progress bar to prevent layout shifts
                  Visibility(
                    visible: _polishState.isRunning,
                    maintainSize: true,
                    maintainAnimation: true,
                    maintainState: true,
                    child: Stack(
                      children: [
                        // Progress bar background
                        Container(
                          height: 40,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            color: Colors.grey[200],
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: LinearProgressIndicator(
                              value: progress,
                              backgroundColor: Colors.transparent,
                              valueColor: AlwaysStoppedAnimation<Color>(
                                _polishState.isTimerPaused 
                                  ? AppTheme.warningColor.withOpacity(0.3)
                                  : AppTheme.successColor.withOpacity(0.3),
                              ),
                              minHeight: 40,
                            ),
                          ),
                        ),
                        // Text overlay
                        Container(
                          height: 40,
                          alignment: Alignment.center,
                          child: Text(
                            _polishState.isTimerPaused ? 'Paused...' : 'Polishing...',
                            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              color: _polishState.isTimerPaused 
                                ? AppTheme.warningColor 
                                : AppTheme.successColor,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppConstants.largeSpacing),
                  
                  // Main timer display with transparent background for timer box
                  Container(
                    decoration: BoxDecoration(
                      color: (_polishState.isRunning 
                        ? AppTheme.successBackground 
                        : Colors.grey[200])?.withOpacity(0.8),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: _polishState.isRunning 
                          ? AppTheme.successColor 
                          : Colors.grey[400]!,
                        width: 2,
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 30),
                      child: Column(
                        children: [
                          Text(
                            _polishState.remainingTimeString,
                            style: Theme.of(context).textTheme.displayMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                              color: _polishState.isRunning 
                                ? AppTheme.successColor 
                                : Colors.grey[600],
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _polishState.isTimerPaused ? 'Paused' :
                            (_polishState.isRunning ? 'Remaining' : 'Ready'),
                            style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                              color: _polishState.isTimerPaused ? AppTheme.warningColor :
                                (_polishState.isRunning ? AppTheme.successColor : Colors.grey[600]),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  
                  // Pause info - always reserve space to prevent layout shifts
                  const SizedBox(height: AppConstants.largeSpacing),
                  Visibility(
                    visible: _polishState.pauseFeatureEnabled && _polishState.isRunning && !_polishState.isTimerPaused,
                    maintainSize: true,
                    maintainAnimation: true,
                    maintainState: true,
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.warningBackground,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.schedule, 
                                color: AppTheme.warningColor, size: 16),
                              const SizedBox(width: 8),
                              Text(
                                _polishState.nextPauseString,
                                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  color: AppTheme.warningColor,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Device will pause for ${_appConfig.secondsToPause} seconds every ${_appConfig.minutesBetweenPauses} minute${_appConfig.minutesBetweenPauses != 1 ? 's' : ''}.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppTheme.warningColor.withOpacity(0.8),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildControls() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.cardPadding),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Polish Controls',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: AppConstants.largeSpacing),
            
            // Control Buttons
            Row(
              children: [
                Expanded(
                  flex: 2,
                  child: SizedBox(
                    height: 60,
                    child: ElevatedButton.icon(
                      onPressed: _polishState.isConnected ? _toggleStartPause : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: _polishState.isRunning && !_polishState.isTimerPaused 
                          ? AppTheme.warningColor 
                          : AppTheme.successColor,
                        foregroundColor: Colors.white,
                        textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      icon: Icon(
                        _polishState.isRunning && !_polishState.isTimerPaused 
                          ? Icons.pause 
                          : Icons.play_arrow,
                        size: 28,
                      ),
                      label: Text(
                        _polishState.isRunning && !_polishState.isTimerPaused 
                          ? 'PAUSE' 
                          : (_polishState.isTimerPaused ? 'RESUME' : 'START'),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: SizedBox(
                    height: 60,
                    child: ElevatedButton.icon(
                      onPressed: _polishState.isRunning || _polishState.isTimerPaused ? () => _stopPolishing() : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.errorColor,
                        foregroundColor: Colors.white,
                        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        minimumSize: const Size(140, 60),
                      ),
                      icon: const Icon(Icons.stop, size: 24),
                      label: const Text('STOP'),
                    ),
                  ),
                ),
                            ],
            ),

            const SizedBox(height: AppConstants.largeSpacing + 16),

            // Timer Duration with +/- Controls
            Row(
              children: [
                // Decrease button
                SizedBox(
                  width: 50,
                  height: 60,
                  child: ElevatedButton(
                    onPressed: (_polishState.isRunning || _polishState.isTimerPaused) 
                        ? null 
                        : () => _adjustTimerDuration(-1),
                    style: ElevatedButton.styleFrom(
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: const Icon(Icons.remove, size: 20),
                  ),
                ),
                const SizedBox(width: 8),
                // TextField
                Expanded(
                  child: TextField(
                    controller: _timerController,
                    enabled: !_polishState.isRunning && !_polishState.isTimerPaused,
                    keyboardType: TextInputType.number,
                    textAlign: TextAlign.center,
                    decoration: const InputDecoration(
                      labelText: 'Timer Duration (minutes)',
                      hintText: '15',
                      suffixText: 'min',
                      border: OutlineInputBorder(),
                    ),
                    onChanged: _updateTimerMinutes,
                  ),
                ),
                const SizedBox(width: 8),
                // Increase button
                SizedBox(
                  width: 50,
                  height: 60,
                  child: ElevatedButton(
                    onPressed: (_polishState.isRunning || _polishState.isTimerPaused) 
                        ? null 
                        : () => _adjustTimerDuration(1),
                    style: ElevatedButton.styleFrom(
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: const Icon(Icons.add, size: 20),
                  ),
                ),
              ],
            ),
            
            const SizedBox(height: AppConstants.largeSpacing),
            
            // Pause Feature Toggle
            SwitchListTile(
              title: const Text('Enable Auto-Pause'),
              subtitle: Text('Pause device for ${_appConfig.secondsToPause} seconds every ${_appConfig.minutesBetweenPauses} minute${_appConfig.minutesBetweenPauses != 1 ? 's' : ''}'),
              value: _polishState.pauseFeatureEnabled,
              onChanged: (_polishState.isRunning || _polishState.isTimerPaused) ? null : _togglePauseFeature,
              secondary: const Icon(Icons.pause_circle_outline),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.inversePrimary,
        title: const Text('Mag Polisher'),
                actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: _polishState.isConnected 
                    ? Colors.green.shade50
                    : Colors.red.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _polishState.isConnected
                        ? Colors.green.shade600
                        : Colors.red.shade600,
                    width: 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _polishState.isConnected ? Icons.check_circle : Icons.error,
                      color: _polishState.isConnected
                          ? Colors.green.shade600
                          : Colors.red.shade600,
                      size: 16,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _polishState.isConnected ? 'Connected' : 'Disconnected',
                      style: TextStyle(
                        color: _polishState.isConnected 
                          ? Colors.green.shade600 
                          : Colors.red.shade600,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _checkConnection,
            tooltip: 'Test Connection',
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            onPressed: () async {
              await Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => const ConfigScreen(),
                ),
              );
              // Reload config and update controller when returning from config screen
              await _loadConfig();
              _updateController();
            },
            tooltip: 'Settings',
          ),
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => const HomeScreen(),
                ),
              );
            },
            tooltip: 'Advanced Info',
          ),
        ],
      ),
      body: OrientationBuilder(
        builder: (context, orientation) {
          if (orientation == Orientation.landscape) {
            return _buildLandscapeLayout();
          } else {
            return _buildPortraitLayout();
          }
        },
      ),
    );
  }

  Widget _buildPortraitLayout() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppConstants.defaultPadding),
      child: Column(
        children: [
          // Timer Display
          _buildTimerDisplay(),
          
          const SizedBox(height: AppConstants.largeSpacing),
          
          // Controls
          _buildControls(),
        ],
      ),
    );
  }

  Widget _buildLandscapeLayout() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppConstants.defaultPadding),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Timer Display - Left Side
          Expanded(
            flex: 3,
            child: _buildTimerDisplay(),
          ),
          
          const SizedBox(width: AppConstants.largeSpacing),
          
          // Controls - Right Side
          Expanded(
            flex: 2,
            child: _buildControls(),
          ),
        ],
      ),
    );
  }
}
