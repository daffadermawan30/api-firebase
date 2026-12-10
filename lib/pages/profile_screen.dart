import 'package:flutter/material.dart';

import '../api/api_exception.dart';
import '../api/api_service.dart';
import '../models/user_profile.dart';

/// Halaman edit profil user (`GET /api/me` & `PUT /api/me`).
///
/// Menampilkan error validasi per kolom (HTTP 422) maupun konflik NIM unik
/// (HTTP 409) tepat di bawah masing-masing TextField.
class ProfileScreen extends StatefulWidget {
  final UserProfile? initialProfile;

  const ProfileScreen({super.key, this.initialProfile});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _nameController = TextEditingController();
  final _nimController = TextEditingController();
  final _prodiController = TextEditingController();
  final _angkatanController = TextEditingController();
  final _phoneController = TextEditingController();

  UserProfile? _profile;
  bool _isLoading = true;
  bool _isSaving = false;
  String? _loadError;
  String? _generalError;
  Map<String, String> _fieldErrors = {};

  @override
  void initState() {
    super.initState();
    if (widget.initialProfile != null) {
      _applyProfile(widget.initialProfile!);
    }
    _fetchProfile();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _nimController.dispose();
    _prodiController.dispose();
    _angkatanController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  void _applyProfile(UserProfile profile) {
    _profile = profile;
    _nameController.text = profile.name ?? '';
    _nimController.text = profile.nim ?? '';
    _prodiController.text = profile.prodi ?? '';
    _angkatanController.text = profile.angkatan?.toString() ?? '';
    _phoneController.text = profile.phone ?? '';
  }

  Future<void> _fetchProfile() async {
    setState(() {
      _isLoading = _profile == null;
      _loadError = null;
    });

    try {
      UserProfile profile;
      try {
        profile = await ApiService.getProfile();
      } on ApiException catch (e) {
        if (e.isNotFound) {
          // User belum terdaftar di MySQL -> sinkronkan dulu via POST /api/me/login
          profile = await ApiService.syncLogin();
        } else {
          rethrow;
        }
      }
      if (!mounted) return;
      setState(() {
        _applyProfile(profile);
        _isLoading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.message;
        _isLoading = false;
      });
    }
  }

  void _clearFieldError(String field) {
    if (_fieldErrors.containsKey(field) || _generalError != null) {
      setState(() {
        _fieldErrors = Map<String, String>.from(_fieldErrors)..remove(field);
        _generalError = null;
      });
    }
  }

  Future<void> _saveProfile() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _isSaving = true;
      _generalError = null;
      _fieldErrors = {};
    });

    final angkatanText = _angkatanController.text.trim();
    final dynamic angkatanValue = angkatanText.isEmpty
        ? null
        : (int.tryParse(angkatanText) ?? angkatanText);

    final payload = <String, dynamic>{
      'name': _nameController.text.trim(),
      'nim': _nimController.text.trim(),
      'prodi': _prodiController.text.trim(),
      'angkatan': angkatanValue,
      'phone': _phoneController.text.trim(),
    };

    try {
      final updated = await ApiService.updateProfile(payload);
      if (!mounted) return;
      setState(() {
        _applyProfile(updated);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profil berhasil diperbarui!'),
          backgroundColor: Color(0xFFEF6C00),
        ),
      );
      Navigator.of(context).pop(updated);
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _fieldErrors = e.fieldErrors;
        _generalError = e.message;
      });
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Profil'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _isSaving ? null : _fetchProfile,
            tooltip: 'Muat Ulang Profil',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFFEF6C00)),
            )
          : (_profile == null && _loadError != null)
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.cloud_off_rounded,
                      size: 56,
                      color: Colors.orange.shade300,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _loadError!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 14,
                        color: Color(0xFF4E342E),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: _fetchProfile,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Coba Lagi'),
                    ),
                  ],
                ),
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_profile != null) _buildHeaderCard(_profile!),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const Text(
                            'Data Mahasiswa',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFFE65100),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Lengkapi data profil Anda agar terhubung dengan sistem notifikasi kampus.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                          const Divider(height: 24),
                          TextField(
                            controller: _nameController,
                            textCapitalization: TextCapitalization.words,
                            onChanged: (_) => _clearFieldError('name'),
                            decoration: InputDecoration(
                              labelText: 'Nama Lengkap',
                              hintText: 'Contoh: Daffa Dermawan',
                              prefixIcon: const Icon(
                                Icons.person_outline,
                                color: Color(0xFFEF6C00),
                              ),
                              errorText: _fieldErrors['name'],
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _nimController,
                            onChanged: (_) => _clearFieldError('nim'),
                            decoration: InputDecoration(
                              labelText: 'NIM',
                              hintText: '5-20 karakter huruf/angka',
                              prefixIcon: const Icon(
                                Icons.badge_outlined,
                                color: Color(0xFFEF6C00),
                              ),
                              errorText: _fieldErrors['nim'],
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _prodiController,
                            textCapitalization: TextCapitalization.words,
                            onChanged: (_) => _clearFieldError('prodi'),
                            decoration: InputDecoration(
                              labelText: 'Program Studi',
                              hintText: 'Contoh: Teknik Informatika',
                              prefixIcon: const Icon(
                                Icons.school_outlined,
                                color: Color(0xFFEF6C00),
                              ),
                              errorText: _fieldErrors['prodi'],
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _angkatanController,
                            keyboardType: TextInputType.number,
                            onChanged: (_) => _clearFieldError('angkatan'),
                            decoration: InputDecoration(
                              labelText: 'Angkatan',
                              hintText: 'Contoh: 2024',
                              prefixIcon: const Icon(
                                Icons.calendar_today_outlined,
                                color: Color(0xFFEF6C00),
                              ),
                              errorText: _fieldErrors['angkatan'],
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            onChanged: (_) => _clearFieldError('phone'),
                            decoration: InputDecoration(
                              labelText: 'Nomor HP',
                              hintText: 'Contoh: 081234567890',
                              prefixIcon: const Icon(
                                Icons.phone_outlined,
                                color: Color(0xFFEF6C00),
                              ),
                              errorText: _fieldErrors['phone'],
                            ),
                          ),
                          if (_generalError != null) ...[
                            const SizedBox(height: 16),
                            _buildErrorBanner(_generalError!),
                          ],
                          const SizedBox(height: 20),
                          ElevatedButton.icon(
                            onPressed: _isSaving ? null : _saveProfile,
                            icon: _isSaving
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.save_rounded),
                            label: Text(
                              _isSaving ? 'Menyimpan...' : 'Simpan Profil',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildHeaderCard(UserProfile profile) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFF9800), Color(0xFFE65100)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFEF6C00).withValues(alpha: 0.25),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.manage_accounts_rounded,
              color: Colors.white,
              size: 30,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.email,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _buildChip(
                      'Role: ${profile.role.toUpperCase()}',
                      Colors.white.withValues(alpha: 0.22),
                    ),
                    _buildChip(
                      profile.isComplete ? 'Profil Lengkap' : 'Belum Lengkap',
                      profile.isComplete
                          ? Colors.green.shade700.withValues(alpha: 0.85)
                          : Colors.deepOrange.shade900.withValues(alpha: 0.65),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChip(String text, Color bgColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildErrorBanner(String message, {bool showRetry = false}) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.red.shade200),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: Colors.red.shade700, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: Colors.red.shade800, fontSize: 13),
            ),
          ),
          if (showRetry)
            TextButton(
              onPressed: _fetchProfile,
              child: const Text('Coba Lagi'),
            ),
        ],
      ),
    );
  }
}
