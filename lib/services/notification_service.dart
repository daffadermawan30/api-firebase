import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../api/api_exception.dart';
import '../api/api_service.dart';
import '../firebase_options.dart';
import '../pages/chat_room_screen.dart';
import '../pages/notification_detail_screen.dart';

/// Kunci global Navigator, supaya kita bisa pindah halaman
/// dari luar widget (misalnya saat notifikasi di-klik).
final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

/// HANDLER BACKGROUND / TERMINATED
/// - Wajib fungsi top-level (di luar class).
/// - Wajib diberi @pragma('vm:entry-point') agar tidak dibuang saat build release.
/// - Dipanggil saat pesan masuk ketika aplikasi di background / mati.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  debugPrint('[FCM] Pesan BACKGROUND: ${message.messageId}');
  debugPrint('[FCM] Data: ${message.data}');
  // Catatan: notifikasi di system tray sudah ditampilkan otomatis oleh
  // Android jika payload memiliki bagian "notification".
}

class NotificationService {
  NotificationService._();

  static final FirebaseMessaging _messaging = FirebaseMessaging.instance;
  static final FlutterLocalNotificationsPlugin _localNotif =
      FlutterLocalNotificationsPlugin();

  /// Stream pesan foreground (dipakai Dashboard, ChatListScreen, dan ChatRoomScreen).
  static final StreamController<RemoteMessage> _foregroundController =
      StreamController<RemoteMessage>.broadcast();

  static Stream<RemoteMessage> get onForegroundMessage =>
      _foregroundController.stream;

  /// Sinyal sederhana untuk memberitahu UI (Dashboard/Kotak Masuk) agar
  /// memuat ulang daftar & jumlah notifikasi belum dibaca.
  static final ValueNotifier<int> inboxRefreshNotifier = ValueNotifier<int>(0);

  /// Token FCM terakhir yang berhasil diambil.
  static String? currentToken;

  static void notifyInboxChanged() {
    inboxRefreshNotifier.value++;
  }

  /// Channel Android (Android 8+ wajib punya channel).
  /// ID ini HARUS sama dengan yang ada di AndroidManifest.xml
  /// dan di payload backend ("channel_id").
  static const AndroidNotificationChannel _channel = AndroidNotificationChannel(
    'high_importance_channel', // id
    'Notifikasi Penting', // nama yang terlihat di pengaturan HP
    description: 'Channel untuk notifikasi dari Firebase Cloud Messaging',
    importance: Importance.max,
  );

  static Future<void> init() async {
    // 1. Minta izin notifikasi (Android 13+ akan muncul dialog izin)
    final settings = await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    debugPrint('[FCM] Status izin: ${settings.authorizationStatus}');

    // 2. Inisialisasi flutter_local_notifications + buat channel
    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _localNotif.initialize(
      settings: const InitializationSettings(android: androidInit),
      // Dipanggil saat notifikasi LOKAL (foreground) di-klik
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        if (response.payload != null) {
          _openDetail(jsonDecode(response.payload!) as Map<String, dynamic>);
        }
      },
    );
    await _localNotif
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(_channel);

    // 3. Ambil FCM Token (alamat tujuan notifikasi untuk device ini)
    await getToken();

    // Dengarkan perubahan token FCM (misal reinstall / hapus data aplikasi)
    // lalu daftarkan token baru ke backend jika user sedang login.
    // ignore: deprecated_member_use
    _messaging.onTokenRefresh.listen((newToken) async {
      currentToken = newToken;
      debugPrint('[FCM] TOKEN BARU: $newToken');
      if (FirebaseAuth.instance.currentUser != null) {
        try {
          await ApiService.registerDevice(newToken);
          debugPrint('[FCM] Token baru berhasil didaftarkan ke backend');
        } on ApiException catch (e) {
          if (e.isNotFound) {
            try {
              await ApiService.syncLogin();
              await ApiService.registerDevice(newToken);
              debugPrint('[FCM] User disinkron & token baru didaftarkan');
            } catch (err) {
              debugPrint('[FCM] Gagal retry daftarkan token baru: $err');
            }
          } else {
            debugPrint('[FCM] Gagal mendaftarkan token baru ke backend: $e');
          }
        } catch (e) {
          debugPrint('[FCM] Gagal mendaftarkan token baru ke backend: $e');
        }
      }
    });

    // 4. Subscribe ke topic "kelas" (untuk kirim ke banyak device sekaligus)
    try {
      await _messaging.subscribeToTopic('kelas');
      debugPrint('[FCM] Berhasil subscribe ke topic: kelas');
    } catch (e) {
      debugPrint('[FCM] Gagal subscribe ke topic kelas: $e');
    }

    // 5. FOREGROUND: pesan masuk saat aplikasi sedang dibuka
    FirebaseMessaging.onMessage.listen(_showForegroundNotification);

    // 6. BACKGROUND -> klik notifikasi -> aplikasi kembali terbuka
    FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
      debugPrint('[FCM] Dibuka dari BACKGROUND');
      _openDetail(_messageToMap(message));
    });

    // 7. TERMINATED -> klik notifikasi -> aplikasi dijalankan dari awal
    final initialMessage = await _messaging.getInitialMessage();
    if (initialMessage != null) {
      debugPrint('[FCM] Dibuka dari kondisi MATI (terminated)');
      _openDetail(_messageToMap(initialMessage));
    }

    // 8. (Tambahan) Aplikasi dibuka dari notifikasi LOKAL saat app sudah mati
    final launchDetails = await _localNotif.getNotificationAppLaunchDetails();
    final payload = launchDetails?.notificationResponse?.payload;
    if ((launchDetails?.didNotificationLaunchApp ?? false) && payload != null) {
      _openDetail(jsonDecode(payload) as Map<String, dynamic>);
    }
  }

  /// Ambil FCM token perangkat saat ini dan simpan di cache lokal.
  static Future<String?> getToken() async {
    try {
      // ignore: deprecated_member_use
      final token = await _messaging.getToken();
      currentToken = token;
      debugPrint('[FCM] TOKEN: $token');
      return token;
    } catch (e) {
      debugPrint('[FCM] Gagal mengambil token: $e');
      return currentToken;
    }
  }

  /// Daftarkan FCM token perangkat ini ke backend (`POST /api/me/devices`).
  static Future<bool> registerCurrentDevice() async {
    if (FirebaseAuth.instance.currentUser == null) return false;
    final token = await getToken();
    if (token == null || token.trim().isEmpty) return false;

    await ApiService.registerDevice(token);
    debugPrint('[FCM] Device terdaftar di backend');
    return true;
  }

  /// Hapus FCM token perangkat ini dari backend (`DELETE /api/me/devices/<token>`)
  /// sebelum user logout agar tidak lagi menerima push milik akun sebelumnya.
  static Future<void> unregisterCurrentDevice() async {
    if (FirebaseAuth.instance.currentUser == null) return;
    final token = currentToken ?? await getToken();
    if (token == null || token.trim().isEmpty) return;

    try {
      await ApiService.unregisterDevice(token);
      debugPrint('[FCM] Device dihapus dari backend saat logout');
    } catch (e) {
      // Jangan menghalangi proses logout jika server sedang offline
      debugPrint('[FCM] Gagal menghapus device saat logout: $e');
    }
  }

  /// Menampilkan notifikasi saat aplikasi di FOREGROUND.
  /// Android TIDAK menampilkan notifikasi FCM secara otomatis
  /// jika aplikasi sedang dibuka, jadi kita tampilkan sendiri.
  static Future<void> _showForegroundNotification(RemoteMessage message) async {
    debugPrint('[FCM] Pesan FOREGROUND: ${message.notification?.title}');
    _foregroundController.add(message);
    notifyInboxChanged();

    final notification = message.notification;
    if (notification == null) return; // contoh: chat_read (data-only)

    // [Materi 10] Pesan dari chat yang SEDANG DIBUKA → tidak perlu pop-up,
    // ruang chat sudah memperbarui dirinya lewat stream di atas.
    final isChat = message.data['type'] == 'chat';
    if (isChat && message.data['chat_id'] == '${ChatRoomScreen.activeChatId}') {
      return;
    }

    await _localNotif.show(
      // [Materi 10] id sama per chat → notifikasi chat yang sama saling menggantikan
      id: isChat
          ? 100000 + (int.tryParse('${message.data['chat_id']}') ?? 0)
          : notification.hashCode,
      title: notification.title,
      body: notification.body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.max,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
      ),
      payload: jsonEncode(_messageToMap(message)),
    );
  }

  /// Gabungkan title, body, image_url, dan data menjadi satu Map.
  static Map<String, dynamic> _messageToMap(RemoteMessage message) {
    final imageUrl =
        message.notification?.android?.imageUrl ??
        message.notification?.apple?.imageUrl;

    return {
      'title': message.notification?.title ?? '-',
      'body': message.notification?.body ?? '-',
      if (imageUrl != null && imageUrl.isNotEmpty) 'image_url': imageUrl,
      ...message.data,
    };
  }

  /// Buka halaman detail notifikasi.
  /// [Materi 10] Notifikasi chat (`type == "chat"`) membuka RUANG CHAT.
  static void _openDetail(Map<String, dynamic> data) {
    Future<void> push() async {
      final nav = navigatorKey.currentState;
      if (nav == null) return;

      final Widget page;
      if (data['type'] == 'chat') {
        final chatId = int.tryParse('${data['chat_id']}');
        if (chatId == null || ChatRoomScreen.activeChatId == chatId) {
          return; // sudah terbuka atau id tidak valid
        }
        page = ChatRoomScreen(
          chatId: chatId,
          title: '${data['chat_title'] ?? data['title'] ?? 'Chat'}',
          avatarSeed: int.tryParse('${data['sender_id']}') ?? chatId,
        );
      } else {
        page = NotificationDetailScreen(data: data);
      }

      await nav.push(MaterialPageRoute(builder: (_) => page));
      notifyInboxChanged();
    }

    // Jika Navigator belum siap (aplikasi baru start), tunggu frame pertama.
    if (navigatorKey.currentState != null) {
      push();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) => push());
    }
  }
}
