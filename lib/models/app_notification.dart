/// Model satu notifikasi di kotak masuk (`GET /api/me/notifications`).
///
/// JSON dari API:
/// {
///   "id": 3, "title": "Hai", "body": "Isi pesan", "image_url": null,
///   "data": {"kategori": "pengumuman"}, "target_type": "user",
///   "created_at": "2026-11-30T18:41:33", "is_read": false, "read_at": null
/// }
class AppNotification {
  final int id;
  final String title;
  final String body;
  final String? imageUrl;
  final Map<String, dynamic> data;
  final String targetType;
  final DateTime? createdAt;
  final bool isRead;
  final DateTime? readAt;

  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    this.imageUrl,
    this.data = const {},
    this.targetType = 'user',
    this.createdAt,
    this.isRead = false,
    this.readAt,
  });

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final rawData = json['data'];
    final Map<String, dynamic> parsedData = rawData is Map
        ? Map<String, dynamic>.from(rawData)
        : const {};

    return AppNotification(
      id: _parseInt(json['id']) ?? 0,
      title: json['title']?.toString() ?? '-',
      body: json['body']?.toString() ?? '-',
      imageUrl: _parseNullableString(json['image_url']),
      data: parsedData,
      targetType: json['target_type']?.toString() ?? 'user',
      createdAt: _parseDateTime(json['created_at']),
      isRead: _parseBool(json['is_read']),
      readAt: _parseDateTime(json['read_at']),
    );
  }

  /// Format Map yang dipakai `NotificationDetailScreen` (sama seperti dari FCM).
  Map<String, dynamic> toDetailMap() => {
        'title': title,
        'body': body,
        if (imageUrl != null && imageUrl!.isNotEmpty) 'image_url': imageUrl,
        'target_type': targetType,
        if (createdAt != null) 'created_at': createdAt!.toIso8601String(),
        ...data,
        'notification_id': id.toString(),
      };
}

/// Hasil `GET /api/me/notifications`: daftar notifikasi + jumlah belum dibaca.
class NotificationPage {
  final List<AppNotification> items;
  final int unreadCount;

  const NotificationPage({required this.items, required this.unreadCount});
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

bool _parseBool(dynamic value) {
  if (value == null) return false;
  if (value is bool) return value;
  if (value is num) return value != 0;
  final text = value.toString().toLowerCase();
  return text == 'true' || text == '1';
}

DateTime? _parseDateTime(dynamic value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}
