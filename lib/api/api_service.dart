import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../models/app_notification.dart';
import '../models/chat.dart';
import '../models/device_info.dart';
import '../models/run.dart';
import '../models/user_profile.dart';
import 'api_config.dart';
import 'api_exception.dart';

/// Client HTTP untuk seluruh endpoint `/api/me/...` dan `/api/health`
/// pada backend `notification_api`.
///
/// Semua endpoint `/api/me/...` mengirim header:
/// `Authorization: Bearer <Firebase ID Token>`
class ApiService {
  ApiService._();

  static const Duration _timeout = Duration(seconds: 15);

  static Map<String, String> _baseHeaders({bool withJson = false}) {
    return {
      'Accept': 'application/json',
      // Menghindari halaman interstitial HTML saat memakai ngrok free tier
      'ngrok-skip-browser-warning': 'true',
      if (withJson) 'Content-Type': 'application/json; charset=utf-8',
    };
  }

  static Future<Map<String, String>> _headers({
    bool forceRefresh = false,
    bool withJson = false,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw const ApiException(
        statusCode: 401,
        message: 'Sesi login tidak ditemukan. Silakan login kembali.',
      );
    }

    final idToken = await user.getIdToken(forceRefresh);
    if (idToken == null || idToken.isEmpty) {
      throw const ApiException(
        statusCode: 401,
        message: 'Gagal mengambil Firebase ID token.',
      );
    }

    return {
      ..._baseHeaders(withJson: withJson),
      'Authorization': 'Bearer $idToken',
    };
  }

  static Uri _uri(
    String path, {
    Map<String, String>? queryParameters,
    String? overrideBaseUrl,
  }) {
    final base = overrideBaseUrl != null
        ? ApiConfig.normalizeApiUrl(overrideBaseUrl)
        : ApiConfig.baseUrl;
    final cleanPath = path.startsWith('/') ? path : '/$path';
    final uri = Uri.parse('$base$cleanPath');
    if (queryParameters == null || queryParameters.isEmpty) {
      return uri;
    }
    return uri.replace(queryParameters: queryParameters);
  }

  /// Jalankan request terautentikasi dengan auto-retry 1x jika token 401.
  static Future<Map<String, dynamic>> _authenticatedRequest(
    Future<http.Response> Function(Map<String, String> headers) call, {
    bool withJson = false,
  }) async {
    try {
      var headers = await _headers(forceRefresh: false, withJson: withJson);
      var response = await call(headers).timeout(_timeout);

      if (response.statusCode == 401) {
        headers = await _headers(forceRefresh: true, withJson: withJson);
        response = await call(headers).timeout(_timeout);
      }

      return _parseResponse(response);
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException(
        statusCode: 0,
        message:
            'Koneksi ke server habis waktu (timeout). Periksa URL server dan jaringan Anda.',
      );
    } on http.ClientException catch (e) {
      throw ApiException(
        statusCode: 0,
        message: 'Tidak dapat terhubung ke server: ${e.message}',
      );
    } catch (e) {
      throw ApiException(
        statusCode: 0,
        message: 'Gagal menghubungi server: $e',
      );
    }
  }

  static Map<String, dynamic> _parseResponse(http.Response response) {
    final rawBody = utf8.decode(response.bodyBytes);
    dynamic decoded;
    try {
      decoded = rawBody.isNotEmpty ? jsonDecode(rawBody) : <String, dynamic>{};
    } on FormatException {
      throw ApiException(
        statusCode: response.statusCode,
        message:
            'Respons server bukan JSON yang valid (HTTP ${response.statusCode}). Pastikan URL server / tunnel mengarah ke notification_api.',
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw ApiException(
        statusCode: response.statusCode,
        message: 'Format respons server tidak dikenali.',
      );
    }

    final isHttpOk = response.statusCode >= 200 && response.statusCode < 300;
    final isSuccessFlag = decoded['success'] != false;

    if (isHttpOk && isSuccessFlag) {
      return decoded;
    }

    final fieldErrors = <String, String>{};
    final rawErrors = decoded['errors'];
    if (rawErrors is Map) {
      rawErrors.forEach((key, value) {
        fieldErrors[key.toString()] = value.toString();
      });
    }

    final message =
        decoded['message']?.toString() ??
        'Permintaan gagal (HTTP ${response.statusCode})';

    throw ApiException(
      statusCode: response.statusCode,
      message: message,
      fieldErrors: fieldErrors,
    );
  }

  static String _currentPlatform() {
    if (kIsWeb) return 'web';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.iOS:
        return 'ios';
      case TargetPlatform.windows:
        return 'windows';
      case TargetPlatform.macOS:
        return 'macos';
      case TargetPlatform.linux:
        return 'linux';
      case TargetPlatform.fuchsia:
        return 'fuchsia';
    }
  }

  static String _defaultDeviceName() {
    final platform = _currentPlatform();
    final label = platform[0].toUpperCase() + platform.substring(1);
    return 'Flutter $label';
  }

  // ---------------------------------------------------------------- HEALTH

  /// GET /api/health (tanpa autentikasi) — cek apakah server aktif.
  static Future<HealthStatus> checkHealth({String? overrideBaseUrl}) async {
    try {
      final uri = _uri('/health', overrideBaseUrl: overrideBaseUrl);
      final response = await http
          .get(uri, headers: _baseHeaders())
          .timeout(const Duration(seconds: 10));
      final body = _parseResponse(response);
      final data = body['data'] is Map<String, dynamic>
          ? body['data'] as Map<String, dynamic>
          : const <String, dynamic>{};

      return HealthStatus(
        status: data['status']?.toString() ?? 'unknown',
        serverTime: data['server_time'] != null
            ? DateTime.tryParse(data['server_time'].toString())
            : null,
        message: body['message']?.toString() ?? 'Server berjalan',
      );
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException(
        statusCode: 0,
        message: 'Server tidak merespons (timeout). Periksa URL dan koneksi.',
      );
    } on http.ClientException catch (e) {
      throw ApiException(
        statusCode: 0,
        message: 'Tidak dapat terhubung ke server: ${e.message}',
      );
    } catch (e) {
      throw ApiException(statusCode: 0, message: 'Gagal cek server: $e');
    }
  }

  // ---------------------------------------------------------------- PROFIL

  /// POST /api/me/login — daftar / sinkronisasi user di MySQL saat login.
  static Future<UserProfile> syncLogin() async {
    final body = await _authenticatedRequest(
      (headers) => http.post(_uri('/me/login'), headers: headers),
    );
    return UserProfile.fromJson(
      Map<String, dynamic>.from(body['data'] as Map),
    );
  }

  /// GET /api/me — ambil profil lengkap user saat ini.
  static Future<UserProfile> getProfile() async {
    final body = await _authenticatedRequest(
      (headers) => http.get(_uri('/me'), headers: headers),
    );
    return UserProfile.fromJson(
      Map<String, dynamic>.from(body['data'] as Map),
    );
  }

  /// PUT /api/me — simpan perubahan profil (mendukung partial update).
  static Future<UserProfile> updateProfile(Map<String, dynamic> payload) async {
    final body = await _authenticatedRequest(
      (headers) => http.put(
        _uri('/me'),
        headers: headers,
        body: jsonEncode(payload),
      ),
      withJson: true,
    );
    return UserProfile.fromJson(
      Map<String, dynamic>.from(body['data'] as Map),
    );
  }

  // ---------------------------------------------------------------- DEVICE

  /// POST /api/me/devices — daftarkan / perbarui FCM token perangkat ini (upsert).
  static Future<DeviceInfo?> registerDevice(
    String fcmToken, {
    String? deviceName,
  }) async {
    final trimmed = fcmToken.trim();
    if (trimmed.isEmpty) return null;

    final body = await _authenticatedRequest(
      (headers) => http.post(
        _uri('/me/devices'),
        headers: headers,
        body: jsonEncode({
          'fcm_token': trimmed,
          'platform': _currentPlatform(),
          'device_name': deviceName ?? _defaultDeviceName(),
        }),
      ),
      withJson: true,
    );

    if (body['data'] is Map) {
      return DeviceInfo.fromJson(
        Map<String, dynamic>.from(body['data'] as Map),
      );
    }
    return null;
  }

  /// `DELETE /api/me/devices/<fcm_token>` — hapus token saat logout.
  /// Mengembalikan `false` jika token sudah tidak ada (404) agar logout tetap mulus.
  static Future<bool> unregisterDevice(String fcmToken) async {
    final trimmed = fcmToken.trim();
    if (trimmed.isEmpty) return false;

    try {
      await _authenticatedRequest(
        (headers) => http.delete(
          _uri('/me/devices/${Uri.encodeComponent(trimmed)}'),
          headers: headers,
        ),
      );
      return true;
    } on ApiException catch (e) {
      if (e.isNotFound) return false;
      rethrow;
    }
  }

  // ------------------------------------------------------------ NOTIFIKASI

  /// `GET /api/me/notifications` — ambil kotak masuk notifikasi + `unread_count`.
  static Future<NotificationPage> getNotifications({
    bool onlyUnread = false,
    int limit = 20,
    int offset = 0,
  }) async {
    final query = <String, String>{
      'limit': limit.toString(),
      'offset': offset.toString(),
      if (onlyUnread) 'unread': '1',
    };

    final body = await _authenticatedRequest(
      (headers) => http.get(
        _uri('/me/notifications', queryParameters: query),
        headers: headers,
      ),
    );

    final rawList = body['data'] is List ? body['data'] as List : const [];
    final items = rawList
        .whereType<Map>()
        .map((e) => AppNotification.fromJson(Map<String, dynamic>.from(e)))
        .toList();

    final unreadCount = body['unread_count'] is int
        ? body['unread_count'] as int
        : int.tryParse(body['unread_count']?.toString() ?? '0') ?? 0;

    return NotificationPage(items: items, unreadCount: unreadCount);
  }

  /// `PATCH /api/me/notifications/<id>/read` — tandai satu notifikasi dibaca (idempotent).
  static Future<bool> markNotificationRead(int notificationId) async {
    await _authenticatedRequest(
      (headers) => http.patch(
        _uri('/me/notifications/$notificationId/read'),
        headers: headers,
      ),
    );
    return true;
  }

  /// PATCH /api/me/notifications/read-all — tandai semua notifikasi dibaca.
  /// Mengembalikan jumlah notifikasi yang berubah statusnya.
  static Future<int> markAllNotificationsRead() async {
    final body = await _authenticatedRequest(
      (headers) => http.patch(
        _uri('/me/notifications/read-all'),
        headers: headers,
      ),
    );
    final data = body['data'];
    if (data is Map && data['updated'] != null) {
      return int.tryParse(data['updated'].toString()) ?? 0;
    }
    return 0;
  }

  // =========================================================================
  // BAGIAN 3 — [Materi 10] Chat
  // =========================================================================

  /// `GET /api/me/contacts?search=` — user aktif yang bisa diajak chat.
  static Future<List<ChatUser>> getContacts({String search = ''}) async {
    final query = search.isEmpty ? null : {'search': search};
    final body = await _authenticatedRequest(
      (headers) => http.get(
        _uri('/me/contacts', queryParameters: query),
        headers: headers,
      ),
    );
    final rawList = body['data'] is List ? body['data'] as List : const [];
    return rawList
        .whereType<Map>()
        .map((e) => ChatUser.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// `GET /api/me/chats` — daftar percakapan + total belum dibaca.
  static Future<ChatList> getChats() async {
    final body = await _authenticatedRequest(
      (headers) => http.get(_uri('/me/chats'), headers: headers),
    );
    final rawList = body['data'] is List ? body['data'] as List : const [];
    final items = rawList
        .whereType<Map>()
        .map((e) => Conversation.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    final totalUnread = body['total_unread'] is int
        ? body['total_unread'] as int
        : int.tryParse(body['total_unread']?.toString() ?? '0') ?? 0;
    return ChatList(items: items, totalUnread: totalUnread);
  }

  /// `POST /api/me/chats` — buka chat dengan user lain (dibuat jika belum ada).
  static Future<Conversation> openChat(int userId) async {
    final body = await _authenticatedRequest(
      (headers) => http.post(
        _uri('/me/chats'),
        headers: headers,
        body: jsonEncode({'user_id': userId}),
      ),
      withJson: true,
    );
    return Conversation.fromJson(
      Map<String, dynamic>.from(body['data'] as Map),
    );
  }

  /// `GET /api/me/chats/<id>/messages`
  /// - `afterId`  → hanya pesan BARU setelah id ini (polling)
  /// - `beforeId` → pesan LAMA sebelum id ini (scroll ke atas)
  static Future<MessagePage> getMessages(
    int chatId, {
    int? afterId,
    int? beforeId,
  }) async {
    final query = <String, String>{
      if (afterId != null) 'after_id': afterId.toString(),
      if (beforeId != null) 'before_id': beforeId.toString(),
    };
    final body = await _authenticatedRequest(
      (headers) => http.get(
        _uri('/me/chats/$chatId/messages', queryParameters: query),
        headers: headers,
      ),
    );
    final rawList = body['data'] is List ? body['data'] as List : const [];
    final messages = rawList
        .whereType<Map>()
        .map((e) => ChatMessage.fromJson(Map<String, dynamic>.from(e)))
        .toList();
    return MessagePage(
      messages: messages,
      deliveredUpTo: body['delivered_up_to'] as int? ?? 0,
      readUpTo: body['read_up_to'] as int? ?? 0,
      hasMore: body['has_more'] as bool? ?? false,
      peer: body['peer'] == null
          ? null
          : ChatUser.fromJson(Map<String, dynamic>.from(body['peer'] as Map)),
    );
  }

  /// `POST /api/me/chats/<id>/messages` — kirim pesan.
  /// `clientId` yang sama boleh dikirim ulang: server tidak akan membuat pesan dobel.
  static Future<ChatMessage> sendMessage(
    int chatId,
    String text,
    String clientId,
  ) async {
    final body = await _authenticatedRequest(
      (headers) => http.post(
        _uri('/me/chats/$chatId/messages'),
        headers: headers,
        body: jsonEncode({'body': text, 'client_id': clientId}),
      ),
      withJson: true,
    );
    return ChatMessage.fromJson(
      Map<String, dynamic>.from(body['data'] as Map),
    );
  }

  /// `PATCH /api/me/chats/<id>/read` — tandai semua pesan di chat ini sudah dibaca.
  static Future<void> markChatRead(int chatId) async {
    await _authenticatedRequest(
      (headers) => http.patch(
        _uri('/me/chats/$chatId/read'),
        headers: headers,
      ),
    );
  }

  // =========================================================================
  // BAGIAN 4 — [Materi 12] Pelacak lari
  // =========================================================================

  /// `POST /api/me/runs` — simpan satu lari (ringkasan + semua titik GPS).
  /// `clientId` yang sama boleh dikirim ulang: server tidak membuat data dobel.
  static Future<RunSummary> saveRun(NewRun run) async {
    final body = await _authenticatedRequest(
      (headers) => http.post(
        _uri('/me/runs'),
        headers: headers,
        body: jsonEncode(run.toJson()),
      ),
      withJson: true,
    );
    return RunSummary.fromJson(
      Map<String, dynamic>.from(body['data'] as Map),
    );
  }

  /// `GET /api/me/runs` — riwayat lari saya + total.
  /// `beforeId` → halaman berikutnya (lari yang lebih lama).
  static Future<RunHistoryPage> getRuns({int? beforeId, int limit = 20}) async {
    final query = <String, String>{
      'limit': limit.toString(),
      if (beforeId != null) 'before_id': beforeId.toString(),
    };
    final body = await _authenticatedRequest(
      (headers) => http.get(
        _uri('/me/runs', queryParameters: query),
        headers: headers,
      ),
    );
    final rawList = body['data'] is List ? body['data'] as List : const [];
    final items = rawList
        .whereType<Map>()
        .map((item) => RunSummary.fromJson(Map<String, dynamic>.from(item)))
        .toList();
    final summary = body['summary'] is Map
        ? Map<String, dynamic>.from(body['summary'] as Map)
        : null;
    return RunHistoryPage(
      items: items,
      hasMore: body['has_more'] as bool? ?? false,
      totals: RunTotals.fromJson(summary),
    );
  }

  /// `GET /api/me/runs/{id}` — detail + jalur lengkap.
  static Future<RunDetail> getRun(int runId) async {
    final body = await _authenticatedRequest(
      (headers) => http.get(_uri('/me/runs/$runId'), headers: headers),
    );
    return RunDetail.fromJson(
      Map<String, dynamic>.from(body['data'] as Map),
    );
  }

  /// `DELETE /api/me/runs/{id}` — hapus satu riwayat lari.
  static Future<void> deleteRun(int runId) async {
    await _authenticatedRequest(
      (headers) => http.delete(_uri('/me/runs/$runId'), headers: headers),
    );
  }
}
