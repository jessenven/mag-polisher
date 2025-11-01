class DeviceState {
  final bool isOnline;
  final bool switchState;
  final String deviceModel;
  final String firmwareVersion;
  final String uptime;
  final String wifiNetwork;
  final String connectionStatus;
  
  // Loading states
  final bool isTestingConnection;
  final bool isRunningTests;
  final bool isTestingSwitch;
  final bool isGettingInfo;
  final bool isGettingStatus;
  
  const DeviceState({
    this.isOnline = false,
    this.switchState = false,
    this.deviceModel = 'Unknown',
    this.firmwareVersion = 'Unknown',
    this.uptime = 'Unknown',
    this.wifiNetwork = 'Unknown',
    this.connectionStatus = 'Not tested',
    this.isTestingConnection = false,
    this.isRunningTests = false,
    this.isTestingSwitch = false,
    this.isGettingInfo = false,
    this.isGettingStatus = false,
  });
  
  DeviceState copyWith({
    bool? isOnline,
    bool? switchState,
    String? deviceModel,
    String? firmwareVersion,
    String? uptime,
    String? wifiNetwork,
    String? connectionStatus,
    bool? isTestingConnection,
    bool? isRunningTests,
    bool? isTestingSwitch,
    bool? isGettingInfo,
    bool? isGettingStatus,
  }) {
    return DeviceState(
      isOnline: isOnline ?? this.isOnline,
      switchState: switchState ?? this.switchState,
      deviceModel: deviceModel ?? this.deviceModel,
      firmwareVersion: firmwareVersion ?? this.firmwareVersion,
      uptime: uptime ?? this.uptime,
      wifiNetwork: wifiNetwork ?? this.wifiNetwork,
      connectionStatus: connectionStatus ?? this.connectionStatus,
      isTestingConnection: isTestingConnection ?? this.isTestingConnection,
      isRunningTests: isRunningTests ?? this.isRunningTests,
      isTestingSwitch: isTestingSwitch ?? this.isTestingSwitch,
      isGettingInfo: isGettingInfo ?? this.isGettingInfo,
      isGettingStatus: isGettingStatus ?? this.isGettingStatus,
    );
  }
  
  /// Returns a reset state for when changing device IP or reconnecting
  DeviceState reset() {
    return const DeviceState(
      connectionStatus: 'Not tested',
    );
  }
}

class TestResults {
  final String content;
  
  const TestResults({
    this.content = '',
  });
  
  bool get isEmpty => content.isEmpty;
  
  TestResults copyWith({String? content}) {
    return TestResults(content: content ?? this.content);
  }
  
  TestResults clear() {
    return const TestResults();
  }
}
