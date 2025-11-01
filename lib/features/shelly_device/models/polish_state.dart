class PolishState {
  final bool isRunning;
  final bool isDeviceOn;
  final int timerMinutes;
  final bool pauseFeatureEnabled;
  final String connectionStatus;
  final bool isConnected;
  
  // Timer tracking
  final DateTime? startTime;
  final Duration? remainingTime;
  final bool isPaused;
  final bool isTimerPaused; // Manual timer pause (not auto-pause)
  final DateTime? nextPauseTime;
  
  const PolishState({
    this.isRunning = false,
    this.isDeviceOn = false,
    this.timerMinutes = 15,
    this.pauseFeatureEnabled = true,
    this.connectionStatus = 'Not connected',
    this.isConnected = false,
    this.startTime,
    this.remainingTime,
    this.isPaused = false,
    this.isTimerPaused = false,
    this.nextPauseTime,
  });
  
  PolishState copyWith({
    bool? isRunning,
    bool? isDeviceOn,
    int? timerMinutes,
    bool? pauseFeatureEnabled,
    String? connectionStatus,
    bool? isConnected,
    DateTime? startTime,
    Duration? remainingTime,
    bool? isPaused,
    bool? isTimerPaused,
    DateTime? nextPauseTime,
  }) {
    return PolishState(
      isRunning: isRunning ?? this.isRunning,
      isDeviceOn: isDeviceOn ?? this.isDeviceOn,
      timerMinutes: timerMinutes ?? this.timerMinutes,
      pauseFeatureEnabled: pauseFeatureEnabled ?? this.pauseFeatureEnabled,
      connectionStatus: connectionStatus ?? this.connectionStatus,
      isConnected: isConnected ?? this.isConnected,
      startTime: startTime ?? this.startTime,
      remainingTime: remainingTime ?? this.remainingTime,
      isPaused: isPaused ?? this.isPaused,
      isTimerPaused: isTimerPaused ?? this.isTimerPaused,
      nextPauseTime: nextPauseTime ?? this.nextPauseTime,
    );
  }
  
  /// Returns a formatted string of remaining time
  String get remainingTimeString {
    if (remainingTime == null) return '--:--';
    
    final minutes = remainingTime!.inMinutes;
    final seconds = remainingTime!.inSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }
  
  /// Returns time until next pause
  String get nextPauseString {
    if (!pauseFeatureEnabled || nextPauseTime == null || !isRunning) {
      return 'No pause scheduled';
    }
    
    final now = DateTime.now();
    final timeUntilPause = nextPauseTime!.difference(now);
    
    if (timeUntilPause.isNegative) {
      return 'Pause due';
    }
    
    final minutes = timeUntilPause.inMinutes;
    final seconds = timeUntilPause.inSeconds % 60;
    return 'Next pause in $minutes:${seconds.toString().padLeft(2, '0')}';
  }
}
