/// Model data user dari backend (tabel `users` di MySQL).
///
/// JSON dari API:
/// {
///   "id": 6, "firebase_uid": "...", "email": "ani@gmail.com",
///   "name": "Ani", "nim": "2401001", "prodi": "Teknik Informatika",
///   "angkatan": 2024, "phone": "0812...", "photo_url": null,
///   "role": "mahasiswa", "is_active": true,
///   "last_login_at": "2026-11-30T18:41:32"
/// }
class UserProfile {
  final int id;
  final String firebaseUid;
  final String email;
  final String? name;
  final String? nim;
  final String? prodi;
  final int? angkatan;
  final String? phone;
  final String? photoUrl;
  final String role;
  final bool isActive;
  final DateTime? lastLoginAt;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const UserProfile({
    required this.id,
    this.firebaseUid = '',
    required this.email,
    this.name,
    this.nim,
    this.prodi,
    this.angkatan,
    this.phone,
    this.photoUrl,
    this.role = 'mahasiswa',
    this.isActive = true,
    this.lastLoginAt,
    this.createdAt,
    this.updatedAt,
  });

  /// JSON (Map) → objek Dart
  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: _parseInt(json['id']) ?? 0,
      firebaseUid: json['firebase_uid']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      name: _parseNullableString(json['name']),
      nim: _parseNullableString(json['nim']),
      prodi: _parseNullableString(json['prodi']),
      angkatan: _parseInt(json['angkatan']),
      phone: _parseNullableString(json['phone']),
      photoUrl: _parseNullableString(json['photo_url']),
      role: json['role']?.toString() ?? 'mahasiswa',
      isActive: _parseBool(json['is_active'], defaultValue: true),
      lastLoginAt: _parseDateTime(json['last_login_at']),
      createdAt: _parseDateTime(json['created_at']),
      updatedAt: _parseDateTime(json['updated_at']),
    );
  }

  /// Profil dianggap lengkap jika NIM & prodi sudah diisi (sesuai modul Materi 9).
  bool get isComplete =>
      (nim?.trim().isNotEmpty ?? false) && (prodi?.trim().isNotEmpty ?? false);

  String get displayName =>
      (name?.trim().isNotEmpty ?? false) ? name!.trim() : email;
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

bool _parseBool(dynamic value, {bool defaultValue = false}) {
  if (value == null) return defaultValue;
  if (value is bool) return value;
  if (value is num) return value != 0;
  final text = value.toString().toLowerCase();
  if (text == 'true' || text == '1') return true;
  if (text == 'false' || text == '0') return false;
  return defaultValue;
}

DateTime? _parseDateTime(dynamic value) {
  if (value == null) return null;
  return DateTime.tryParse(value.toString());
}
