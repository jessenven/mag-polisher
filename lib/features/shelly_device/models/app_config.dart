class AppConfig {
  final String deviceIp;
  final int minutesBetweenPauses;
  final int secondsToPause;
  final bool useSimulatedDevice;

  const AppConfig({
    this.deviceIp = '192.168.1.127',
    this.minutesBetweenPauses = 4,
    this.secondsToPause = 10,
    this.useSimulatedDevice = true, // Default to simulated for testing
  });

  AppConfig copyWith({
    String? deviceIp,
    int? minutesBetweenPauses,
    int? secondsToPause,
    bool? useSimulatedDevice,
  }) {
    return AppConfig(
      deviceIp: deviceIp ?? this.deviceIp,
      minutesBetweenPauses: minutesBetweenPauses ?? this.minutesBetweenPauses,
      secondsToPause: secondsToPause ?? this.secondsToPause,
      useSimulatedDevice: useSimulatedDevice ?? this.useSimulatedDevice,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'deviceIp': deviceIp,
      'minutesBetweenPauses': minutesBetweenPauses,
      'secondsToPause': secondsToPause,
      'useSimulatedDevice': useSimulatedDevice,
    };
  }

  factory AppConfig.fromJson(Map<String, dynamic> json) {
    return AppConfig(
      deviceIp: json['deviceIp'] as String? ?? '192.168.1.127',
      minutesBetweenPauses: json['minutesBetweenPauses'] as int? ?? 4,
      secondsToPause: json['secondsToPause'] as int? ?? 10,
      useSimulatedDevice: json['useSimulatedDevice'] as bool? ?? true,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    
    return other is AppConfig &&
      other.deviceIp == deviceIp &&
      other.minutesBetweenPauses == minutesBetweenPauses &&
      other.secondsToPause == secondsToPause &&
      other.useSimulatedDevice == useSimulatedDevice;
  }

  @override
  int get hashCode {
    return deviceIp.hashCode ^ 
      minutesBetweenPauses.hashCode ^ 
      secondsToPause.hashCode ^
      useSimulatedDevice.hashCode;
  }

  @override
  String toString() {
    return 'AppConfig(deviceIp: $deviceIp, minutesBetweenPauses: $minutesBetweenPauses, secondsToPause: $secondsToPause, useSimulatedDevice: $useSimulatedDevice)';
  }
}
