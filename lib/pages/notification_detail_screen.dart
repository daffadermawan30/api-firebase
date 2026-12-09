import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../api/api_exception.dart';
import '../api/api_service.dart';
import '../services/notification_service.dart';

/// Halaman yang dibuka ketika notifikasi di-klik (baik dari push FCM
/// maupun dari Kotak Masuk).
///
/// Jika `notification_id` tersedia dan user sedang login, halaman ini otomatis
/// memanggil `PATCH /api/me/notifications/{id}/read` agar status baca tercatat
/// di backend & Web Admin.
class NotificationDetailScreen extends StatefulWidget {
  final Map<String, dynamic> data;
  final int? notificationId;
  final bool initialIsRead;

  const NotificationDetailScreen({
    super.key,
    required this.data,
    this.notificationId,
    this.initialIsRead = false,
  });

  @override
  State<NotificationDetailScreen> createState() =>
      _NotificationDetailScreenState();
}

class _NotificationDetailScreenState extends State<NotificationDetailScreen> {
  late bool _isRead;
  bool _isMarkingRead = false;
  String? _markError;

  int? get _resolvedNotificationId {
    if (widget.notificationId != null) return widget.notificationId;
    final raw = widget.data['notification_id'];
    if (raw == null) return null;
    if (raw is int) return raw;
    return int.tryParse(raw.toString());
  }

  @override
  void initState() {
    super.initState();
    _isRead = widget.initialIsRead;
    _markAsReadIfNeeded();
  }

  Future<void> _markAsReadIfNeeded() async {
    final notifId = _resolvedNotificationId;
    if (notifId == null || _isRead) return;

    // Pada kondisi cold-start (terminated), sesi FirebaseAuth bisa butuh
    // beberapa milidetik untuk pulih sebelum currentUser tersedia.
    var user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      try {
        user = await FirebaseAuth.instance
            .authStateChanges()
            .firstWhere((u) => u != null)
            .timeout(const Duration(seconds: 4));
      } on TimeoutException {
        return;
      } catch (_) {
        return;
      }
    }
    if (user == null || !mounted) return;

    setState(() {
      _isMarkingRead = true;
      _markError = null;
    });

    try {
      await ApiService.markNotificationRead(notifId);
      NotificationService.notifyInboxChanged();
      if (!mounted) return;
      setState(() {
        _isRead = true;
        _isMarkingRead = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _markError = e.message;
        _isMarkingRead = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final imageUrl = widget.data['image_url']?.toString();
    final notifId = _resolvedNotificationId;

    // Pisahkan field utama & metadata internal dari data tambahan (payload)
    final extraData = Map<String, dynamic>.from(widget.data)
      ..remove('title')
      ..remove('body')
      ..remove('image_url')
      ..remove('notification_id')
      ..remove('target_type')
      ..remove('created_at');

    return Scaffold(
      appBar: AppBar(title: const Text('Detail Notifikasi')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFFF9800), Color(0xFFE65100)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFEF6C00).withValues(alpha: 0.25),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.notifications_active_rounded,
                    size: 46,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  widget.data['title']?.toString() ?? '-',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 8),
                Text(
                  widget.data['body']?.toString() ?? '-',
                  style: TextStyle(
                    fontSize: 15,
                    color: Colors.white.withValues(alpha: 0.95),
                  ),
                  textAlign: TextAlign.center,
                ),
                if (notifId != null) ...[
                  const SizedBox(height: 14),
                  _buildReadStatusPill(notifId),
                ],
              ],
            ),
          ),
          if (_markError != null) ...[
            const SizedBox(height: 12),
            Card(
              color: Colors.red.shade50,
              child: ListTile(
                leading: Icon(Icons.error_outline, color: Colors.red.shade700),
                title: Text(
                  'Gagal menandai dibaca',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: Colors.red.shade800,
                  ),
                ),
                subtitle: Text(
                  _markError!,
                  style: TextStyle(fontSize: 12, color: Colors.red.shade700),
                ),
                trailing: TextButton(
                  onPressed: _isMarkingRead ? null : _markAsReadIfNeeded,
                  child: const Text('Ulangi'),
                ),
              ),
            ),
          ],
          if (imageUrl != null && imageUrl.isNotEmpty) ...[
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.network(
                imageUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              Container(
                width: 4,
                height: 20,
                decoration: BoxDecoration(
                  color: const Color(0xFFEF6C00),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'Data Tambahan (Payload)',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF3E2723),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (extraData.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Icon(Icons.info_outline, color: Colors.orange.shade400),
                    const SizedBox(width: 12),
                    const Text('Tidak ada data tambahan.'),
                  ],
                ),
              ),
            ),
          ...extraData.entries.map(
            (e) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.orange.shade50,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.label_outline_rounded,
                      color: Color(0xFFEF6C00),
                      size: 20,
                    ),
                  ),
                  title: Text(
                    e.key,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFE65100),
                    ),
                  ),
                  subtitle: Text(
                    e.value.toString(),
                    style: const TextStyle(color: Color(0xFF4E342E)),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReadStatusPill(int notifId) {
    final String label;
    final IconData icon;

    if (_isMarkingRead) {
      label = 'Menandai dibaca... (#$notifId)';
      icon = Icons.sync_rounded;
    } else if (_isRead) {
      label = 'Sudah dibaca (#$notifId)';
      icon = Icons.done_all_rounded;
    } else {
      label = 'ID Notifikasi #$notifId';
      icon = Icons.mark_email_unread_outlined;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: Colors.white),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
