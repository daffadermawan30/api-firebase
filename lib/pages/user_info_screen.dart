import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../api/api_config.dart';
import '../api/api_exception.dart';
import '../api/api_service.dart';
import '../models/user_profile.dart';
import '../services/notification_service.dart';
import '../widgets/fcm_token_card.dart';
import '../widgets/server_url_dialog.dart';
import 'notifications_screen.dart';
import 'profile_screen.dart';

class UserInfoScreen extends StatefulWidget {
  final User user;

  const UserInfoScreen({super.key, required this.user});

  @override
  State<UserInfoScreen> createState() => _UserInfoScreenState();
}

class _UserInfoScreenState extends State<UserInfoScreen> {
  late User _currentUser;
  UserProfile? _profile;
  int _unreadCount = 0;
  bool _isSyncing = false;
  bool _isLoggingOut = false;
  bool? _deviceRegistered;
  String? _apiError;

  @override
  void initState() {
    super.initState();
    _currentUser = widget.user;
    NotificationService.inboxRefreshNotifier.addListener(_onInboxSignal);
    _refreshAll();
  }

  @override
  void dispose() {
    NotificationService.inboxRefreshNotifier.removeListener(_onInboxSignal);
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant UserInfoScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.user.uid != widget.user.uid) {
      _currentUser = widget.user;
      _profile = null;
      _unreadCount = 0;
      _deviceRegistered = null;
      _refreshAll();
    }
  }

  void _onInboxSignal() {
    if (mounted) {
      _refreshUnreadCount();
    }
  }

  Future<void> _refreshAll() async {
    await _refreshFirebaseUser();
    await _syncWithBackend();
  }

  Future<void> _refreshFirebaseUser() async {
    try {
      await FirebaseAuth.instance.currentUser?.reload();
      final updatedUser = FirebaseAuth.instance.currentUser;
      if (mounted && updatedUser != null) {
        setState(() {
          _currentUser = updatedUser;
        });
      }
    } catch (_) {
      // Tetap gunakan data Firebase user yang tersimpan jika gagal memuat ulang
    }
  }

  /// Alur sinkronisasi Materi 9 setiap Dashboard dibuka:
  /// 1. `POST /api/me/login` (daftar / perbarui user di MySQL)
  /// 2. `POST /api/me/devices` (daftarkan FCM token perangkat ini)
  /// 3. `GET /api/me/notifications?unread=1` (ambil jumlah badge belum dibaca)
  Future<void> _syncWithBackend() async {
    if (_isSyncing) return;
    setState(() {
      _isSyncing = true;
      _apiError = null;
    });

    try {
      final profile = await ApiService.syncLogin();
      var deviceOk = false;
      try {
        deviceOk = await NotificationService.registerCurrentDevice();
      } catch (e) {
        debugPrint('[Dashboard] Gagal daftarkan device: $e');
      }

      var unread = _unreadCount;
      try {
        final page = await ApiService.getNotifications(
          onlyUnread: true,
          limit: 1,
        );
        unread = page.unreadCount;
      } catch (e) {
        debugPrint('[Dashboard] Gagal ambil unread count: $e');
      }

      if (!mounted) return;
      setState(() {
        _profile = profile;
        _deviceRegistered = deviceOk;
        _unreadCount = unread;
        _apiError = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _apiError = e.message;
        _deviceRegistered = false;
      });
    } finally {
      if (mounted) {
        setState(() => _isSyncing = false);
      }
    }
  }

  Future<void> _refreshUnreadCount() async {
    try {
      final page = await ApiService.getNotifications(onlyUnread: true, limit: 1);
      if (!mounted) return;
      setState(() {
        _unreadCount = page.unreadCount;
      });
    } catch (_) {
      // Abaikan jika refresh ringan gagal
    }
  }

  Future<void> _openProfile() async {
    final updated = await Navigator.of(context).push<UserProfile>(
      MaterialPageRoute(
        builder: (_) => ProfileScreen(initialProfile: _profile),
      ),
    );
    if (updated != null && mounted) {
      setState(() {
        _profile = updated;
        _apiError = null;
      });
    }
  }

  Future<void> _openInbox() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const NotificationsScreen()),
    );
    if (mounted) {
      await _refreshUnreadCount();
    }
  }

  Future<void> _openServerSettings() async {
    final saved = await showServerUrlDialog(context);
    if (saved && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('URL Server diperbarui: ${ApiConfig.baseUrl}'),
          backgroundColor: const Color(0xFFEF6C00),
        ),
      );
      await _syncWithBackend();
    }
  }

  Future<void> _logout() async {
    if (_isLoggingOut) return;
    setState(() => _isLoggingOut = true);

    try {
      // Hapus FCM token di backend sebelum signOut (Alur A5)
      await NotificationService.unregisterCurrentDevice();
      await FirebaseAuth.instance.signOut();
    } finally {
      if (mounted) {
        setState(() => _isLoggingOut = false);
      }
    }
  }

  String get _displayName {
    if (_profile?.name?.isNotEmpty == true) return _profile!.name!;
    if (_currentUser.displayName?.isNotEmpty == true) {
      return _currentUser.displayName!;
    }
    return 'Pengguna Firebase';
  }

  Widget _buildAvatar() {
    final photoUrl = _profile?.photoUrl ?? _currentUser.photoURL;
    if (photoUrl == null || photoUrl.isEmpty) {
      return Container(
        width: 92,
        height: 92,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
        ),
        child: const Icon(
          Icons.person_rounded,
          size: 56,
          color: Color(0xFFEF6C00),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
      ),
      child: CircleAvatar(
        radius: 44,
        backgroundColor: Colors.orange.shade50,
        child: ClipOval(
          child: Image.network(
            photoUrl,
            width: 88,
            height: 88,
            fit: BoxFit.cover,
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              return const CircularProgressIndicator(
                strokeWidth: 2,
                color: Color(0xFFEF6C00),
              );
            },
            errorBuilder: (context, error, stackTrace) {
              return const Icon(
                Icons.person_rounded,
                size: 56,
                color: Color(0xFFEF6C00),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildInfoRow({
    required IconData icon,
    required String label,
    required String value,
    Color? valueColor,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: const Color(0xFFEF6C00)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: valueColor ?? const Color(0xFF3E2723),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    String? badgeText,
    Color? badgeColor,
  }) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(icon, color: const Color(0xFFEF6C00), size: 22),
                  ),
                  const Spacer(),
                  if (badgeText != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: badgeColor ?? const Color(0xFFEF6C00),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        badgeText,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF3E2723),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildApiErrorCard() {
    return Card(
      color: Colors.red.shade50,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: Colors.red.shade200),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.cloud_off_rounded, color: Colors.red.shade700),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Gagal terhubung ke Backend API',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.red.shade900,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              _apiError!,
              style: TextStyle(fontSize: 12, color: Colors.red.shade800),
            ),
            const SizedBox(height: 4),
            Text(
              'URL aktif: ${ApiConfig.baseUrl}',
              style: TextStyle(
                fontSize: 11,
                fontFamily: 'monospace',
                color: Colors.red.shade700,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _openServerSettings,
                  icon: const Icon(Icons.dns_outlined, size: 16),
                  label: const Text('Atur URL Server'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red.shade800,
                    side: BorderSide(color: Colors.red.shade300),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: _isSyncing ? null : _syncWithBackend,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Coba Lagi'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard User'),
        actions: [
          IconButton(
            onPressed: _openInbox,
            tooltip: 'Kotak Masuk Notifikasi',
            icon: Badge(
              isLabelVisible: _unreadCount > 0,
              label: Text(_unreadCount > 99 ? '99+' : '$_unreadCount'),
              backgroundColor: Colors.red.shade600,
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.dns_outlined),
            onPressed: _openServerSettings,
            tooltip: 'Pengaturan URL Server',
          ),
          IconButton(
            icon: _isLoggingOut
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.logout),
            onPressed: _isLoggingOut ? null : _logout,
            tooltip: 'Logout',
          ),
        ],
      ),
      body: RefreshIndicator(
        color: const Color(0xFFEF6C00),
        onRefresh: _refreshAll,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 24,
                  horizontal: 20,
                ),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFFF9800), Color(0xFFE65100)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFFEF6C00).withValues(alpha: 0.28),
                      blurRadius: 14,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    _buildAvatar(),
                    const SizedBox(height: 14),
                    Text(
                      _displayName,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _profile?.email ??
                          _currentUser.email ??
                          'Tidak ada email',
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.white.withValues(alpha: 0.9),
                      ),
                      textAlign: TextAlign.center,
                    ),
                    if (_profile?.nim != null || _profile?.prodi != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          [
                            if (_profile?.nim != null) 'NIM ${_profile!.nim}',
                            if (_profile?.prodi != null) _profile!.prodi!,
                          ].join(' • '),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (_isSyncing) ...[
                const SizedBox(height: 12),
                const LinearProgressIndicator(
                  color: Color(0xFFEF6C00),
                  backgroundColor: Color(0xFFFFE0B2),
                ),
              ],
              if (_apiError != null) ...[
                const SizedBox(height: 14),
                _buildApiErrorCard(),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _buildQuickActionCard(
                      icon: Icons.inbox_rounded,
                      title: 'Kotak Masuk',
                      subtitle: _unreadCount > 0
                          ? '$_unreadCount belum dibaca'
                          : 'Semua sudah dibaca',
                      badgeText: _unreadCount > 0 ? '$_unreadCount' : null,
                      badgeColor: Colors.red.shade600,
                      onTap: _openInbox,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildQuickActionCard(
                      icon: Icons.edit_note_rounded,
                      title: 'Edit Profil',
                      subtitle: _profile == null
                          ? 'Kelola data profil'
                          : _profile!.isComplete
                          ? 'Data sudah lengkap'
                          : 'Lengkapi NIM & prodi',
                      badgeText: _profile == null
                          ? null
                          : _profile!.isComplete
                          ? 'Lengkap'
                          : 'Lengkapi',
                      badgeColor: _profile?.isComplete == true
                          ? Colors.green.shade600
                          : const Color(0xFFEF6C00),
                      onTap: _openProfile,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Expanded(
                            child: Text(
                              'Profil Mahasiswa & Akun',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFE65100),
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _openProfile,
                            icon: const Icon(Icons.edit_outlined, size: 16),
                            label: const Text('Ubah'),
                          ),
                        ],
                      ),
                      const Divider(height: 16),
                      _buildInfoRow(
                        icon: Icons.person_outline,
                        label: 'Nama',
                        value:
                            _profile?.name ??
                            _currentUser.displayName ??
                            'Belum diatur',
                      ),
                      _buildInfoRow(
                        icon: Icons.badge_outlined,
                        label: 'NIM',
                        value: _profile?.nim ?? 'Belum diatur',
                      ),
                      _buildInfoRow(
                        icon: Icons.school_outlined,
                        label: 'Program Studi',
                        value: _profile?.prodi ?? 'Belum diatur',
                      ),
                      _buildInfoRow(
                        icon: Icons.calendar_today_outlined,
                        label: 'Angkatan',
                        value: _profile?.angkatan?.toString() ?? 'Belum diatur',
                      ),
                      _buildInfoRow(
                        icon: Icons.phone_outlined,
                        label: 'Nomor HP',
                        value: _profile?.phone ?? 'Belum diatur',
                      ),
                      _buildInfoRow(
                        icon: Icons.email_outlined,
                        label: 'Email',
                        value:
                            _profile?.email ??
                            _currentUser.email ??
                            'Tidak ada email',
                      ),
                      _buildInfoRow(
                        icon: Icons.fingerprint,
                        label: 'Firebase UID',
                        value: _currentUser.uid,
                      ),
                      _buildInfoRow(
                        icon: Icons.verified_outlined,
                        label: 'Email Terverifikasi',
                        value: _currentUser.emailVerified ? 'Ya' : 'Tidak',
                        valueColor: _currentUser.emailVerified
                            ? Colors.green.shade700
                            : const Color(0xFFE65100),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              FcmTokenCard(isRegistered: _deviceRegistered),
            ],
          ),
        ),
      ),
    );
  }
}
