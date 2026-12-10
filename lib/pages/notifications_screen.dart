import 'package:flutter/material.dart';

import '../api/api_exception.dart';
import '../api/api_service.dart';
import '../models/app_notification.dart';
import '../services/notification_service.dart';
import 'notification_detail_screen.dart';

/// Halaman Kotak Masuk Notifikasi (`GET /api/me/notifications`).
///
/// Fitur:
/// - Filter "Semua" dan "Belum dibaca" (`?unread=1`)
/// - Tombol centang ganda untuk menandai semua dibaca (`PATCH .../read-all`)
/// - Klik item membuka `NotificationDetailScreen` sekaligus menandai dibaca
/// - Pull-to-refresh & pagination ("Muat lebih banyak")
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  static const int _pageSize = 20;

  final List<AppNotification> _items = [];
  bool _onlyUnread = false;
  int _unreadCount = 0;
  bool _isLoading = true;
  bool _isLoadingMore = false;
  bool _isMarkingAll = false;
  bool _hasMore = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    NotificationService.inboxRefreshNotifier.addListener(_onInboxSignal);
    _loadNotifications();
  }

  @override
  void dispose() {
    NotificationService.inboxRefreshNotifier.removeListener(_onInboxSignal);
    super.dispose();
  }

  void _onInboxSignal() {
    if (mounted) {
      _loadNotifications(silent: true);
    }
  }

  Future<void> _loadNotifications({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    try {
      final page = await ApiService.getNotifications(
        onlyUnread: _onlyUnread,
        limit: _pageSize,
        offset: 0,
      );
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(page.items);
        _unreadCount = page.unreadCount;
        _hasMore = page.items.length >= _pageSize;
        _isLoading = false;
        _errorMessage = null;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = e.message;
        _isLoading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_isLoadingMore || !_hasMore) return;
    setState(() => _isLoadingMore = true);

    try {
      final page = await ApiService.getNotifications(
        onlyUnread: _onlyUnread,
        limit: _pageSize,
        offset: _items.length,
      );
      if (!mounted) return;
      setState(() {
        _items.addAll(page.items);
        _unreadCount = page.unreadCount;
        _hasMore = page.items.length >= _pageSize;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: Colors.red.shade700),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoadingMore = false);
      }
    }
  }

  Future<void> _markAllRead() async {
    if (_isMarkingAll || _unreadCount == 0) return;
    setState(() => _isMarkingAll = true);

    try {
      final updated = await ApiService.markAllNotificationsRead();
      if (!mounted) return;
      NotificationService.notifyInboxChanged();
      await _loadNotifications(silent: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            updated > 0
                ? '$updated notifikasi ditandai sudah dibaca.'
                : 'Semua notifikasi sudah dibaca.',
          ),
          backgroundColor: const Color(0xFFEF6C00),
        ),
      );
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: Colors.red.shade700),
      );
    } finally {
      if (mounted) {
        setState(() => _isMarkingAll = false);
      }
    }
  }

  Future<void> _openNotification(AppNotification item) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => NotificationDetailScreen(
          data: item.toDetailMap(),
          notificationId: item.id,
          initialIsRead: item.isRead,
        ),
      ),
    );
    if (!mounted) return;
    await _loadNotifications(silent: true);
    NotificationService.notifyInboxChanged();
  }

  void _setFilter(bool onlyUnread) {
    if (_onlyUnread == onlyUnread) return;
    setState(() => _onlyUnread = onlyUnread);
    _loadNotifications();
  }

  String _formatDateTime(DateTime? dt) {
    if (dt == null) return '-';
    final local = dt.toLocal();
    final day = local.day.toString().padLeft(2, '0');
    final month = local.month.toString().padLeft(2, '0');
    final year = local.year;
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$day/$month/$year $hour:$minute';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Kotak Masuk'),
        actions: [
          IconButton(
            icon: _isMarkingAll
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.done_all_rounded),
            onPressed: (_unreadCount > 0 && !_isMarkingAll)
                ? _markAllRead
                : null,
            tooltip: 'Tandai Semua Dibaca',
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            color: const Color(0xFFFFF8F2),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('Semua'),
                  selected: !_onlyUnread,
                  selectedColor: const Color(0xFFEF6C00),
                  labelStyle: TextStyle(
                    color: !_onlyUnread
                        ? Colors.white
                        : const Color(0xFF4E342E),
                    fontWeight: FontWeight.w600,
                  ),
                  onSelected: (_) => _setFilter(false),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text('Belum dibaca ($_unreadCount)'),
                  selected: _onlyUnread,
                  selectedColor: const Color(0xFFEF6C00),
                  labelStyle: TextStyle(
                    color: _onlyUnread ? Colors.white : const Color(0xFF4E342E),
                    fontWeight: FontWeight.w600,
                  ),
                  onSelected: (_) => _setFilter(true),
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              color: const Color(0xFFEF6C00),
              onRefresh: () => _loadNotifications(silent: true),
              child: _buildBody(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFFEF6C00)),
      );
    }

    if (_errorMessage != null && _items.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 48),
          Icon(Icons.cloud_off_rounded, size: 56, color: Colors.orange.shade300),
          const SizedBox(height: 16),
          Text(
            _errorMessage!,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, color: Color(0xFF4E342E)),
          ),
          const SizedBox(height: 16),
          Center(
            child: ElevatedButton.icon(
              onPressed: _loadNotifications,
              icon: const Icon(Icons.refresh),
              label: const Text('Coba Lagi'),
            ),
          ),
        ],
      );
    }

    if (_items.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 64),
          Icon(
            _onlyUnread
                ? Icons.mark_email_read_outlined
                : Icons.notifications_none_rounded,
            size: 64,
            color: Colors.orange.shade300,
          ),
          const SizedBox(height: 16),
          Text(
            _onlyUnread
                ? 'Tidak ada notifikasi yang belum dibaca.'
                : 'Kotak masuk masih kosong.',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xFF3E2723),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Tarik ke bawah untuk memuat ulang notifikasi terbaru dari server.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
          ),
        ],
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      itemCount: _items.length + (_hasMore ? 1 : 0),
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        if (index == _items.length) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: OutlinedButton(
                onPressed: _isLoadingMore ? null : _loadMore,
                child: _isLoadingMore
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Color(0xFFEF6C00),
                        ),
                      )
                    : const Text('Muat lebih banyak'),
              ),
            ),
          );
        }

        final item = _items[index];
        return _buildNotificationCard(item);
      },
    );
  }

  Widget _buildNotificationCard(AppNotification item) {
    final isUnread = !item.isRead;

    return Card(
      color: isUnread ? const Color(0xFFFFF3E0) : Colors.white,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openNotification(item),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isUnread
                      ? const Color(0xFFEF6C00)
                      : Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isUnread
                      ? Icons.notifications_active_rounded
                      : Icons.notifications_none_rounded,
                  color: isUnread ? Colors.white : const Color(0xFFEF6C00),
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            item.title,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: isUnread
                                  ? FontWeight.bold
                                  : FontWeight.w600,
                              color: const Color(0xFF3E2723),
                            ),
                          ),
                        ),
                        if (isUnread)
                          Container(
                            width: 10,
                            height: 10,
                            margin: const EdgeInsets.only(left: 8),
                            decoration: const BoxDecoration(
                              color: Color(0xFFEF6C00),
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.body,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        color: Colors.grey.shade800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(
                          Icons.schedule_rounded,
                          size: 13,
                          color: Colors.grey.shade600,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _formatDateTime(item.createdAt),
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: isUnread
                                ? const Color(0xFFEF6C00).withValues(alpha: 0.14)
                                : Colors.green.shade50,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            isUnread ? 'Belum dibaca' : 'Dibaca',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: isUnread
                                  ? const Color(0xFFE65100)
                                  : Colors.green.shade700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
