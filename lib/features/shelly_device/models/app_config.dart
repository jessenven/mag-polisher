class AppConfig {
  final String deviceIp;
  final int minutesBetweenPauses;
  final int secondsToPause;

  const AppConfig({
    this.deviceIp = '192.168.1.127',
    this.minutesBetweenPauses = 4,
    this.secondsToPause = 10,
  });

  AppConfig copyWith({
    String? deviceIp,
    int? minutesBetweenPauses,
    int? secondsToPause,
  }) {
    return AppConfig(
      deviceIp: deviceIp ?? this.deviceIp,
      minutesBetweenPauses: minutesBetweenPauses ?? this.minutesBetweenPauses,
      secondsToPause: secondsToPause ?? this.secondsToPause,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'deviceIp': deviceIp,
      'minutesBetweenPauses': minutesBetweenPauses,
      'secondsToPause': secondsToPause,
    };
  }

  factory AppConfig.fromJson(Map<String, dynamic> json) {
    return AppConfig(
      deviceIp: json['deviceIp'] as String? ?? '192.168.1.127',
      minutesBetweenPauses: json['minutesBetweenPauses'] as int? ?? 4,
      secondsToPause: json['secondsToPause'] as int? ?? 10,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    
    return other is AppConfig &&
      other.deviceIp == deviceIp &&
      other.minutesBetweenPauses == minutesBetweenPauses &&
      other.secondsToPause == secondsToPause;
  }

  @override
  int get hashCode {
    return deviceIp.hashCode ^ 
      minutesBetweenPauses.hashCode ^ 
      secondsToPause.hashCode;
  }

  @override
  String toString() {
    return 'AppConfig(deviceIp: $deviceIp, minutesBetweenPauses: $minutesBetweenPauses, secondsToPause: $secondsToPause)';
  }
}
