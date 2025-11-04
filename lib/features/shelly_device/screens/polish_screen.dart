import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_ringtone_player/flutter_ringtone_player.dart';
import 'package:workmanager/workmanager.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/theme/app_theme.dart';

import '../models/polish_state.dart';
import '../models/app_config.dart';
import '../services/shelly_rpc_controller.dart';
import '../services/config_service.dart';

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
  Timer? _mainTimer;
  Timer? _pauseTimer;
  Timer? _uiUpdateTimer;
  Timer? _statusMonitorTimer; // For monitoring switch status while running
  Timer? _idleMonitorTimer; // For monitoring switch status when NOT running
  
  // Background task IDs for cancellation
  String? _scheduledTimerTaskId;
  String? _scheduledPauseResumeTaskId;
  String? _scheduledPauseStartTaskId;
  
  // Pause tracking
  DateTime? _pausedAt;
  Duration _totalPausedTime = Duration.zero;
  bool _isInAutoPause = false; // Track if we're in a configurable auto-pause

  @override
  void initState() {
    super.initState();
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    await _loadConfig();
    _loadSavedTimerDuration();
    _updateController();
    _startUiUpdateTimer();
    _startIdleMonitoring(); // Start monitoring for manual switch activation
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
    _stopAllTimers();
    super.dispose();
  }

  void _updateController() {
    _controller = ShellyRpcController(
      deviceIp: _appConfig.deviceIp,
      timeout: AppConstants.defaultTimeout,
    );
    _checkConnection();
  }

  void _startUiUpdateTimer() {
    _uiUpdateTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_polishState.isRunning && _polishState.startTime != null) {
        _updateRemainingTime();
      }
    });
  }

  void _updateRemainingTime() {
    if (_polishState.startTime == null || _polishState.isTimerPaused) return;
    
    final now = DateTime.now();
    final elapsed = now.difference(_polishState.startTime!) - _totalPausedTime;
    final totalDuration = Duration(minutes: _polishState.timerMinutes);
    final remaining = totalDuration - elapsed;
    
    if (remaining.isNegative || remaining.inSeconds <= 0) {
      _stopPolishing(isComplete: true);
      return;
    }
    
    setState(() {
      _polishState = _polishState.copyWith(remainingTime: remaining);
    });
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
      
      if (isConnected) {
        // Check if switch is already ON when we connect
        await _checkInitialSwitchState();
      }
    } catch (e) {
      setState(() {
        _polishState = _polishState.copyWith(
          isConnected: false,
          connectionStatus: 'Error: $e ❌',
        );
      });
    }
  }

  Future<void> _checkInitialSwitchState() async {
    // Only check if we're not already running
    if (_polishState.isRunning || _polishState.isTimerPaused) {
      return;
    }

    try {
      final status = await _controller.getSwitchStatus(0);
      final isOn = status['output'] as bool? ?? false;
      
      if (isOn) {
        // Switch is already ON - start the timer automatically
        _showSnackBar('Device is ON - starting timer automatically', AppTheme.successColor);
        await _toggleStartPause();
      }
    } catch (e) {
      // If we can't get status, just continue - idle monitoring will handle it
      print('Initial switch state check error: $e');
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
      _startNewTimer();
    }
  }

  Future<void> _pausePolishing() async {
    if (!_polishState.isRunning || _polishState.isTimerPaused) return;

    _pausedAt = DateTime.now();
    _stopAllTimers();
    
    // Cancel background timer task since we're pausing manually
    await _cancelBackgroundTasks();

    try {
      await _controller.setSwitch(0, false);
      setState(() {
        _polishState = _polishState.copyWith(
          isTimerPaused: true,
          isDeviceOn: false,
        );
      });
      _showSnackBar('Timer paused', AppTheme.warningColor);
    } catch (e) {
      _showSnackBar('Failed to pause device: $e', AppTheme.errorColor);
    }
  }

  Future<void> _resumePolishing() async {
    if (_pausedAt != null) {
      _totalPausedTime += DateTime.now().difference(_pausedAt!);
      _pausedAt = null;
    }

    try {
      await _controller.setSwitch(0, true);
      setState(() {
        _polishState = _polishState.copyWith(
          isTimerPaused: false,
          isDeviceOn: true,
        );
      });

      // Restart UI update timer if not already running
      if (_uiUpdateTimer?.isActive != true) {
        _startUiUpdateTimer();
      }

      // Recalculate and restart main timer if needed
      if (_polishState.remainingTime != null && _polishState.remainingTime!.inSeconds > 0) {
        _mainTimer = Timer(_polishState.remainingTime!, () => _stopPolishing(isComplete: true));
        
        // Reschedule background task for remaining time
        final taskId = 'timer_${DateTime.now().millisecondsSinceEpoch}';
        _scheduledTimerTaskId = taskId;
        await Workmanager().registerOneOffTask(
          taskId,
          'stop_timer',
          initialDelay: _polishState.remainingTime!,
          inputData: <String, dynamic>{},
        );
      }

      // Stop idle monitoring and restart active monitoring
      _idleMonitorTimer?.cancel();
      _idleMonitorTimer = null;
      _startStatusMonitoring();

      // Restart pause timer if enabled
      if (_polishState.pauseFeatureEnabled) {
        _schedulePause();
      }

      _showSnackBar('Timer resumed', AppTheme.successColor);
    } catch (e) {
      _showSnackBar('Failed to resume device: $e', AppTheme.errorColor);
    }
  }

  Future<void> _stopPolishing({bool isComplete = false}) async {
    _stopAllTimers();
    _totalPausedTime = Duration.zero;
    _pausedAt = null;
    
    // Cancel background tasks
    await _cancelBackgroundTasks();
    
    // Reset timer to show full duration when stopped
    final resetDuration = Duration(minutes: _polishState.timerMinutes);
    
    try {
      await _controller.setSwitch(0, false);
      setState(() {
        _polishState = _polishState.copyWith(
          isRunning: false,
          isDeviceOn: false,
          isTimerPaused: false,
          startTime: null,
          remainingTime: resetDuration,
          isPaused: false,
          nextPauseTime: null,
        );
      });
      
      if (isComplete) {
        _showCompletionNotification();
      } else {
        _showSnackBar('Timer stopped and reset', AppTheme.infoColor);
      }
      
      // Start idle monitoring since timer is now stopped
      _startIdleMonitoring();
    } catch (e) {
      _showSnackBar('Failed to stop device: $e', AppTheme.errorColor);
      setState(() {
        _polishState = _polishState.copyWith(
          isRunning: false,
          isTimerPaused: false,
          startTime: null,
          remainingTime: resetDuration,
          isPaused: false,
          nextPauseTime: null,
        );
      });
      
      if (isComplete) {
        _showCompletionNotification();
      }
      
      // Start idle monitoring even if stop failed
      _startIdleMonitoring();
    }
  }

  Future<void> _startNewTimer() async {
    try {
      await _controller.setSwitch(0, true);
      
      final now = DateTime.now();
      final timerDuration = Duration(minutes: _polishState.timerMinutes);
      
      // Reset pause tracking
      _totalPausedTime = Duration.zero;
      _pausedAt = null;
      
      setState(() {
        _polishState = _polishState.copyWith(
          isRunning: true,
          isDeviceOn: true,
          isTimerPaused: false,
          startTime: now,
          remainingTime: timerDuration,
          isPaused: false,
        );
      });

      _mainTimer = Timer(timerDuration, () => _stopPolishing(isComplete: true));

      // Schedule background task for timer completion
      final taskId = 'timer_${now.millisecondsSinceEpoch}';
      _scheduledTimerTaskId = taskId;
      print('📅 Registering background task: $taskId, delay: ${timerDuration.inMinutes} minutes');
      try {
        await Workmanager().registerOneOffTask(
          taskId,
          'stop_timer',
          initialDelay: timerDuration,
          inputData: <String, dynamic>{}, // No input data needed
        );
        print('✅ Background task registration succeeded: $taskId');
      } catch (e) {
        print('❌ Background task registration failed: $taskId - $e');
      }

      // Restart UI update timer if not already running
      if (_uiUpdateTimer?.isActive != true) {
        _startUiUpdateTimer();
      }

      // Stop idle monitoring and start active monitoring
      _idleMonitorTimer?.cancel();
      _idleMonitorTimer = null;
      _startStatusMonitoring();

      if (_polishState.pauseFeatureEnabled) {
        _schedulePause();
      }

      _showSnackBar('Polishing started!', AppTheme.successColor);
    } catch (e) {
      _showSnackBar('Failed to start polishing: $e', AppTheme.errorColor);
    }
  }

  void _schedulePause() {
    if (!_polishState.pauseFeatureEnabled || !_polishState.isRunning) return;
    
    final pauseInterval = Duration(minutes: _appConfig.minutesBetweenPauses);
    final nextPauseTime = DateTime.now().add(pauseInterval);
    
    setState(() {
      _polishState = _polishState.copyWith(nextPauseTime: nextPauseTime);
    });

    // Foreground timer for immediate execution when app is in foreground
    _pauseTimer = Timer(pauseInterval, _executePause);
    
    // Schedule background task to start pause even if app is backgrounded
    final taskId = 'pause_start_${DateTime.now().millisecondsSinceEpoch}';
    _scheduledPauseStartTaskId = taskId;
    Workmanager().registerOneOffTask(
      taskId,
      'start_pause',
      initialDelay: pauseInterval,
      inputData: <String, dynamic>{},
    ).catchError((e) {
      // If scheduling fails, continue with foreground timer only
      print('Failed to schedule background pause task: $e');
      _scheduledPauseStartTaskId = null;
    });
  }

  Future<void> _executePause() async {
    if (!_polishState.isRunning || _polishState.isTimerPaused) return;

    try {
      // Cancel background pause start task since we're handling it in foreground
      if (_scheduledPauseStartTaskId != null) {
        await Workmanager().cancelByUniqueName(_scheduledPauseStartTaskId!);
        _scheduledPauseStartTaskId = null;
      }
      
      // Set flag to indicate we're in an auto-pause (don't monitor for manual shutdowns)
      _isInAutoPause = true;
      
      await _controller.setSwitch(0, false);
      setState(() {
        _polishState = _polishState.copyWith(isPaused: true, isDeviceOn: false);
      });
      _showSnackBar('Pausing for ${_appConfig.secondsToPause} seconds...', AppTheme.warningColor);

      // Schedule background task to resume after pause duration
      final pauseDuration = Duration(seconds: _appConfig.secondsToPause);
      final taskId = 'pause_resume_${DateTime.now().millisecondsSinceEpoch}';
      _scheduledPauseResumeTaskId = taskId;
      await Workmanager().registerOneOffTask(
        taskId,
        'resume_pause',
        initialDelay: pauseDuration,
        inputData: <String, dynamic>{}, // No input data needed
      );

      await Future.delayed(pauseDuration); // Pause duration

      // Clear the auto-pause flag before turning device back on
      _isInAutoPause = false;
      
      await _controller.setSwitch(0, true); // Turn on device
      setState(() {
        _polishState = _polishState.copyWith(isPaused: false, isDeviceOn: true);
      });
      _showSnackBar('Resuming polishing', AppTheme.successColor);

      // Clear pause resume task ID since it's completed
      _scheduledPauseResumeTaskId = null;

      _schedulePause(); // Schedule next pause
    } catch (e) {
      // Clear the flag even if there's an error
      _isInAutoPause = false;
      // Cancel background task if it was scheduled
      if (_scheduledPauseResumeTaskId != null) {
        await Workmanager().cancelByUniqueName(_scheduledPauseResumeTaskId!);
        _scheduledPauseResumeTaskId = null;
      }
      _showSnackBar('Failed to pause: $e', AppTheme.errorColor);
    }
  }



  void _stopAllTimers() {
    _mainTimer?.cancel();
    _pauseTimer?.cancel();
    _uiUpdateTimer?.cancel();
    _statusMonitorTimer?.cancel();
    _idleMonitorTimer?.cancel();
    _mainTimer = null;
    _pauseTimer = null;
    _uiUpdateTimer = null;
    _statusMonitorTimer = null;
    _idleMonitorTimer = null;
    _isInAutoPause = false; // Clear auto-pause flag when stopping timers
    
    // Cancel background tasks
    _cancelBackgroundTasks();
  }
  
  Future<void> _cancelBackgroundTasks() async {
    if (_scheduledTimerTaskId != null) {
      await Workmanager().cancelByUniqueName(_scheduledTimerTaskId!);
      _scheduledTimerTaskId = null;
    }
    if (_scheduledPauseResumeTaskId != null) {
      await Workmanager().cancelByUniqueName(_scheduledPauseResumeTaskId!);
      _scheduledPauseResumeTaskId = null;
    }
    if (_scheduledPauseStartTaskId != null) {
      await Workmanager().cancelByUniqueName(_scheduledPauseStartTaskId!);
      _scheduledPauseStartTaskId = null;
    }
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
    
    if (!enabled && _polishState.isRunning) {
      // Cancel current pause timer if disabling
      _pauseTimer?.cancel();
      _pauseTimer = null;
      setState(() {
        _polishState = _polishState.copyWith(nextPauseTime: null);
      });
      // Cancel background pause start task
      if (_scheduledPauseStartTaskId != null) {
        Workmanager().cancelByUniqueName(_scheduledPauseStartTaskId!);
        _scheduledPauseStartTaskId = null;
      }
    } else if (enabled && _polishState.isRunning) {
      // Reschedule pause if enabling
      _schedulePause();
    }
  }

  void _startStatusMonitoring() {
    _statusMonitorTimer = Timer.periodic(const Duration(seconds: 5), (timer) async {
      if (!_polishState.isRunning || _polishState.isTimerPaused) {
        timer.cancel();
        _statusMonitorTimer = null;
        return;
      }

      // Skip monitoring during auto-pause (device is intentionally off)
      if (_isInAutoPause) {
        return;
      }

      try {
        final status = await _controller.getSwitchStatus(0);
        final isOn = status['output'] as bool? ?? false;
        
        if (!isOn) {
          // Switch was manually turned off - stop the timer
          timer.cancel();
          _statusMonitorTimer = null;
          _showSnackBar('Device was manually turned off - stopping timer', AppTheme.warningColor);
          await _stopPolishing();
        }
      } catch (e) {
        // If we can't get status, continue monitoring (might be temporary network issue)
        print('Status monitoring error: $e');
      }
    });
  }

  void _startIdleMonitoring() {
    // Don't start idle monitoring if we're already running or have a timer active
    if (_polishState.isRunning || _polishState.isTimerPaused || _idleMonitorTimer?.isActive == true) {
      return;
    }

    _idleMonitorTimer = Timer.periodic(const Duration(seconds: 10), (timer) async {
      // Stop monitoring if timer becomes active
      if (_polishState.isRunning || _polishState.isTimerPaused) {
        timer.cancel();
        _idleMonitorTimer = null;
        return;
      }

      try {
        final status = await _controller.getSwitchStatus(0);
        final isOn = status['output'] as bool? ?? false;
        
        if (isOn && _polishState.isConnected) {
          // Switch was manually turned on - start the timer
          timer.cancel();
          _idleMonitorTimer = null;
          _showSnackBar('Device was manually turned on - starting timer', AppTheme.successColor);
          await _toggleStartPause(); // This will start the timer
        }
      } catch (e) {
        // If we can't get status, continue monitoring (might be temporary network issue)
        print('Idle monitoring error: $e');
      }
    });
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
