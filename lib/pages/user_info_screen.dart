import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../api/api_config.dart';
import '../api/api_exception.dart';
import '../api/api_service.dart';
import '../models/activity.dart';
import '../models/app_notification.dart';
import '../models/chat.dart';
import '../models/run.dart';
import '../models/user_profile.dart';
import '../services/notification_service.dart';
import '../widgets/chat_widgets.dart';
import '../widgets/dashboard_widgets.dart';
import '../widgets/fcm_token_card.dart';
import '../widgets/server_url_dialog.dart';
import 'chat_list_screen.dart';
import 'chat_room_screen.dart';
import 'contacts_screen.dart';
import 'notification_detail_screen.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';
import 'run_history_screen.dart';
import 'run_screen.dart';

/// Dashboard setelah login (Materi 9 + Materi 10 tampilan ala WhatsApp).
///
/// Saat dibuka:
///   1. `POST /api/me/login`         → user tercatat di MySQL, profil diambil
///   2. `POST /api/me/devices`       → FCM token HP ini didaftarkan ke backend
///   3. `GET /api/me/notifications`  → notifikasi terbaru + jumlah belum dibaca
///   4. `GET /api/me/chats`          → daftar chat + jumlah pesan belum dibaca
///   5. `GET /api/me/runs?limit=1`   → total jarak lari untuk kartu Lari ([Materi 12])
class UserInfoScreen extends StatefulWidget {
  final User user;

  const UserInfoScreen({super.key, required this.user});

  @override
  State<UserInfoScreen> createState() => _UserInfoScreenState();
}

class _UserInfoScreenState extends State<UserInfoScreen> {
  late User _currentUser;
  late Future<UserProfile> _profileFuture;
  NotificationPage? _notifs;
  ChatList? _chats;
  RunTotals? _runTotals; // [Materi 12] total lari untuk kartu Lari
  bool? _deviceRegistered;
  bool _isLoggingOut = false;

  StreamSubscription? _messageSub;
  Timer? _refreshTimer;

  int get _unread => _notifs?.unreadCount ?? 0;
  int get _chatUnread => _chats?.totalUnread ?? 0;

  @override
  void initState() {
    super.initState();
    _currentUser = widget.user;
    _profileFuture = _syncWithBackend();

    NotificationService.inboxRefreshNotifier.addListener(_onInboxSignal);
    // Ada notifikasi / chat masuk saat aplikasi dibuka → perbarui badge & aktivitas
    _messageSub = NotificationService.onForegroundMessage.listen(
      (_) => _loadUnread(),
    );
    // [Materi 10] Segarkan ringkasan setiap 30 detik (sekaligus menjaga status "Online")
    _refreshTimer = Timer.periodic(
      const Duration(seconds: 30),
      (_) => _loadUnread(),
    );
  }

  @override
  void dispose() {
    NotificationService.inboxRefreshNotifier.removeListener(_onInboxSignal);
    _messageSub?.cancel();
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant UserInfoScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user.uid != widget.user.uid) {
      _currentUser = widget.user;
      _notifs = null;
      _chats = null;
      _runTotals = null;
      _deviceRegistered = null;
      _profileFuture = _syncWithBackend();
    }
  }

  void _onInboxSignal() {
    if (mounted) _loadUnread();
  }

  Future<UserProfile> _syncWithBackend() async {
    try {
      await FirebaseAuth.instance.currentUser?.reload();
      final updated = FirebaseAuth.instance.currentUser;
      if (updated != null) _currentUser = updated;
    } catch (_) {
      // Tetap lanjut memakai data sesi Firebase saat ini
    }

    final profile = await ApiService.syncLogin();

    var deviceOk = false;
    try {
      deviceOk = await NotificationService.registerCurrentDevice();
    } catch (e) {
      debugPrint('[Dashboard] Gagal daftarkan device: $e');
    }
    if (mounted) {
      setState(() => _deviceRegistered = deviceOk);
    }

    await _loadUnread();
    return profile;
  }

  /// Muat notifikasi & chat (untuk badge, statistik, dan aktivitas terbaru).
  Future<void> _loadUnread() async {
    try {
      final page = await ApiService.getNotifications();
      if (mounted) setState(() => _notifs = page);
    } on ApiException catch (e) {
      debugPrint('[API] Gagal memuat notifikasi: $e');
    }

    try {
      final chats = await ApiService.getChats();
      if (mounted) setState(() => _chats = chats);
    } on ApiException catch (e) {
      debugPrint('[API] Gagal memuat jumlah chat belum dibaca: $e');
    }

    // [Materi 12] total lari (cukup 1 lari, yang dibutuhkan hanya summary)
    try {
      final runs = await ApiService.getRuns(limit: 1);
      if (mounted) setState(() => _runTotals = runs.totals);
    } on ApiException catch (e) {
      debugPrint('[API] Gagal memuat ringkasan lari: $e');
    }
  }

  void _retry() {
    setState(() {
      _profileFuture = _syncWithBackend();
    });
  }

  Future<void> _logout() async {
    if (_isLoggingOut) return;
    setState(() => _isLoggingOut = true);
    try {
      await NotificationService.unregisterCurrentDevice();
      await FirebaseAuth.instance.signOut();
    } finally {
      if (mounted) setState(() => _isLoggingOut = false);
    }
  }

  // -------------------------------------------------------------- NAVIGASI

  /// Buka halaman lain, lalu muat ulang ringkasan saat kembali.
  Future<void> _go(Widget page) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => page),
    );
    if (mounted) await _loadUnread();
  }

  Future<void> _openProfile(UserProfile? profile) async {
    final updated = await Navigator.push<UserProfile>(
      context,
      MaterialPageRoute(
        builder: (_) => ProfileScreen(initialProfile: profile),
      ),
    );
    if (updated != null && mounted) {
      setState(() {
        _profileFuture = Future.value(updated);
      });
    }
  }

  Future<void> _openInbox() => _go(const NotificationsScreen());

  Future<void> _openChats() => _go(const ChatListScreen());

  /// [Materi 12]
  Future<void> _openRun() => _go(const RunScreen());
  Future<void> _openRunHistory() => _go(const RunHistoryScreen());

  Future<void> _openActivity(RecentActivity a) {
    if (a.kind == ActivityKind.chat) {
      final c = a.chat!;
      return _go(
        ChatRoomScreen(
          chatId: c.id,
          title: c.title,
          avatarSeed: c.peer?.id ?? c.id,
        ),
      );
    }
    return _go(
      NotificationDetailScreen(
        data: a.notification!.toDetailMap(),
        notificationId: a.notification!.id,
        initialIsRead: a.notification!.isRead,
      ),
    );
  }

  Future<void> _markAllRead() async {
    try {
      await ApiService.markAllNotificationsRead();
      await _loadUnread();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Semua notifikasi ditandai sudah dibaca'),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    }
  }

  Future<void> _openServerSettings() async {
    final saved = await showServerUrlDialog(context);
    if (saved && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('URL Server diperbarui: ${ApiConfig.baseUrl}')),
      );
      _retry();
    }
  }

  /// Menu (i): info akun, pengaturan URL server, FCM token (untuk uji Postman), dan Logout
  void _showInfo(UserProfile? p) {
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text(
                  p?.displayName ??
                      _currentUser.displayName ??
                      _currentUser.email ??
                      '-',
                ),
                subtitle: Text(
                  '${_currentUser.email ?? ''} • ${p?.role ?? '-'}',
                ),
              ),
              ListTile(
                leading: const Icon(Icons.dns_outlined),
                title: const Text('URL Server API'),
                subtitle: Text(
                  ApiConfig.baseUrl,
                  style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                ),
                trailing: const Icon(Icons.edit_outlined, size: 18),
                onTap: () {
                  Navigator.pop(context);
                  _openServerSettings();
                },
              ),
              ExpansionTile(
                leading: const Icon(Icons.vpn_key_outlined),
                title: const Text('Info teknis: FCM Token'),
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    child: FcmTokenCard(isRegistered: _deviceRegistered),
                  ),
                ],
              ),
              ListTile(
                leading: const Icon(Icons.logout, color: Colors.red),
                title: const Text(
                  'Logout',
                  style: TextStyle(color: Colors.red),
                ),
                onTap: _isLoggingOut
                    ? null
                    : () {
                        Navigator.pop(context);
                        _logout();
                      },
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  // -------------------------------------------------------------- TAMPILAN

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<UserProfile>(
      future: _profileFuture,
      builder: (context, snapshot) {
        final profile = snapshot.data;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Dashboard'),
            actions: [
              // [Materi 10] tombol chat + jumlah pesan belum dibaca
              IconButton(
                tooltip: 'Chat',
                onPressed: _openChats,
                icon: Badge(
                  isLabelVisible: _chatUnread > 0,
                  backgroundColor: ChatColors.accent,
                  label: Text('$_chatUnread'),
                  child: const Icon(Icons.chat),
                ),
              ),
              IconButton(
                tooltip: 'Info & Logout',
                onPressed: () => _showInfo(profile),
                icon: const Icon(Icons.info_outline),
              ),
            ],
          ),
          body: _buildBody(snapshot),
        );
      },
    );
  }

  Widget _buildBody(AsyncSnapshot<UserProfile> snapshot) {
    if (snapshot.connectionState == ConnectionState.waiting) {
      return const Center(child: CircularProgressIndicator());
    }
    if (snapshot.hasError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 64, color: Colors.grey),
              const SizedBox(height: 12),
              Text(
                snapshot.error.toString(),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                'URL aktif: ${ApiConfig.baseUrl}',
                style: const TextStyle(
                  fontSize: 12,
                  fontFamily: 'monospace',
                  color: Colors.black54,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  OutlinedButton.icon(
                    onPressed: _openServerSettings,
                    icon: const Icon(Icons.dns_outlined, size: 18),
                    label: const Text('Atur URL Server'),
                  ),
                  ElevatedButton.icon(
                    onPressed: _retry,
                    icon: const Icon(Icons.refresh, size: 18),
                    label: const Text('Coba lagi'),
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    final p = snapshot.data!;
    final activities = RecentActivity.merge(
      chats: _chats?.items ?? const [],
      notifications: _notifs?.items ?? const [],
    );

    return RefreshIndicator(
      onRefresh: () async {
        await _loadUnread();
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          _header(p),
          const SizedBox(height: 16),
          // [Materi 10] kartu Chat
          DashboardCard(
            onTap: _openChats,
            child: Row(
              children: [
                const IconBubble(icon: Icons.chat),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Chat',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        _chatUnread > 0
                            ? '$_chatUnread pesan belum dibaca'
                            : 'Kirim pesan ke teman & dosen',
                        style: const TextStyle(color: Colors.black54),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: Colors.black45),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // [Materi 12] kartu Lari: buka pelacak, atau langsung ke Riwayat
          DashboardCard(
            onTap: _openRun,
            child: Row(
              children: [
                IconBubble(
                  icon: Icons.directions_run,
                  color: Colors.deepOrange.shade700,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Lari',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        (_runTotals?.totalRuns ?? 0) > 0
                            ? 'Total ${formatJarak(_runTotals!.totalDistanceM)} km • ${_runTotals!.totalRuns} lari'
                            : 'Lacak jarak, waktu & pace lari Anda',
                        style: const TextStyle(color: Colors.black54),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed: _openRunHistory,
                  child: const Text('Riwayat'),
                ),
              ],
            ),
          ),
          const SectionTitle('Statistik'),
          Row(
            children: [
              Expanded(
                child: StatCard(
                  icon: Icons.bar_chart,
                  value: '$_chatUnread',
                  label: 'Pesan belum dibaca',
                  caption: '${_chats?.items.length ?? 0} percakapan',
                  onTap: _openChats,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: StatCard(
                  icon: Icons.insights,
                  color: Colors.orange.shade800,
                  value: '$_unread',
                  label: 'Notifikasi baru',
                  caption: '${_notifs?.items.length ?? 0} notifikasi terakhir',
                  onTap: _openInbox,
                ),
              ),
            ],
          ),
          const SectionTitle('Aktivitas Terbaru'),
          DashboardCard(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: activities.isEmpty
                ? const ListTile(
                    leading: Icon(Icons.schedule),
                    title: Text('Belum ada aktivitas'),
                    subtitle: Text(
                      'Pesan & notifikasi terbaru akan muncul di sini',
                    ),
                  )
                : Column(
                    children: [
                      for (final a in activities)
                        ActivityTile(
                          activity: a,
                          onTap: () => _openActivity(a),
                        ),
                    ],
                  ),
          ),
          const SectionTitle('Aksi Cepat'),
          Row(
            children: [
              Expanded(
                child: QuickAction(
                  icon: Icons.edit_note,
                  label: 'Ubah\nProfil',
                  onTap: () => _openProfile(p),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: QuickAction(
                  icon: Icons.inbox_outlined,
                  label: 'Kotak\nMasuk',
                  onTap: _openInbox,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: QuickAction(
                  icon: Icons.add_comment_outlined,
                  label: 'Chat\nBaru',
                  onTap: () => _go(const ContactsScreen()),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: QuickAction(
                  icon: Icons.done_all,
                  label: 'Tandai\nDibaca',
                  onTap: _markAllRead,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Sapaan: foto/inisial, "Halo, Nama", dan NIM • prodi (atau ajakan melengkapi profil)
  Widget _header(UserProfile p) {
    final photo = p.photoUrl ?? _currentUser.photoURL;
    final firstName = p.displayName.split(' ').first;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => _openProfile(p),
      child: Row(
        children: [
          photo != null
              ? CircleAvatar(radius: 30, backgroundImage: NetworkImage(photo))
              : ChatAvatar(name: p.displayName, seed: p.id, radius: 30),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Halo, $firstName',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  p.isComplete
                      ? '${p.nim} • ${p.prodi}'
                      : 'Lengkapi profil Anda (NIM & prodi) →',
                  style: TextStyle(
                    color: p.isComplete
                        ? Colors.black54
                        : Colors.orange.shade800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
