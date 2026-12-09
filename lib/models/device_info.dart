/// Model data device yang terdaftar (`POST /api/me/devices`) dan status server (`GET /api/health`).
class DeviceInfo {
  final int id;
  final int userId;
  final String fcmToken;
  final String platform;
  final String? deviceName;
  final DateTime? createdAt;
  final DateTime? lastSeenAt;

  const DeviceInfo({
    required this.id,
    required this.userId,
    required this.fcmToken,
    required this.platform,
    this.deviceName,
    this.createdAt,
    this.lastSeenAt,
  });

  factory DeviceInfo.fromJson(Map<String, dynamic> json) {
    return DeviceInfo(
      id: _parseInt(json['id']) ?? 0,
      userId: _parseInt(json['user_id']) ?? 0,
      fcmToken: json['fcm_token']?.toString() ?? '',
      platform: json['platform']?.toString() ?? 'android',
      deviceName: _parseNullableString(json['device_name']),
      createdAt: _parseDateTime(json['created_at']),
      lastSeenAt: _parseDateTime(json['last_seen_at']),
    );
  }
}

class HealthStatus {
  final String status;
  final DateTime? serverTime;
  final String message;

  const HealthStatus({
    required this.status,
    required this.message,
    this.serverTime,
  });

  bool get isUp => status.toLowerCase() == 'up';
}

int? _parseInt(dynamic value) {
  if (value == null) return null;
  if (value is int) return value;
  return int.tryParse(value.toString());
}

String? _parseNullableString(dynamic value) {
  if (value == null) return null;
  final text = value.toString().trim();
  return text.isEmpty ? null : text;
}

DateTime? _parseDateTime(dynamic value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}
