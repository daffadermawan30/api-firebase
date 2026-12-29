import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Konfigurasi Base URL untuk backend `notification_api`.
///
/// Urutan prioritas URL yang dipakai:
/// 1. URL yang disimpan pengguna lewat dialog Pengaturan Server di dalam aplikasi.
/// 2. `--dart-define=API_BASE_URL=https://...` saat build / run.
/// 3. Fallback default `http://10.0.2.2:5000/api` (emulator Android).
class ApiConfig {
  ApiConfig._();

  static const String _prefKey = 'api_base_url';
  static const String _envBaseUrl = String.fromEnvironment('API_BASE_URL');

  /// Default fallback saat belum ada URL tunnel / `--dart-define` yang disetel.
  static const String fallbackBaseUrl = 'https://enchilada-dipper-fiddle.ngrok-free.dev/api';

  static String? _savedUrl;

  /// Notifier agar UI dapat ikut memperbarui tampilan saat URL server diubah.
  static final ValueNotifier<String> baseUrlNotifier = ValueNotifier<String>(
    _resolveDefaultUrl(),
  );

  static String _resolveDefaultUrl() {
    final normalizedEnv = normalizeApiUrl(_envBaseUrl);
    if (normalizedEnv.isNotEmpty) return normalizedEnv;
    return fallbackBaseUrl;
  }

  /// Muat URL server tersimpan dari penyimpanan lokal (dipanggil di `main()`).
  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final stored = prefs.getString(_prefKey);
      if (stored != null && stored.trim().isNotEmpty) {
        _savedUrl = normalizeApiUrl(stored);
      } else {
        _savedUrl = null;
      }
      baseUrlNotifier.value = baseUrl;
    } catch (e) {
      debugPrint('[ApiConfig] Gagal memuat URL tersimpan: $e');
    }
  }

  /// URL aktif yang sudah dinormalisasi (berakhiran `/api`, tanpa `/` di akhir).
  static String get baseUrl {
    if (_savedUrl != null && _savedUrl!.isNotEmpty) {
      return _savedUrl!;
    }
    return _resolveDefaultUrl();
  }

  /// True jika pengguna sudah mengatur URL khusus (tersimpan atau `--dart-define`).
  static bool get hasCustomUrl =>
      (_savedUrl != null && _savedUrl!.isNotEmpty) ||
      normalizeApiUrl(_envBaseUrl).isNotEmpty;

  /// Normalisasi input URL dari pengguna.
  /// Contoh:
  /// - `https://abcd.ngrok-free.app`      -> `https://abcd.ngrok-free.app/api`
  /// - `https://abcd.trycloudflare.com/`  -> `https://abcd.trycloudflare.com/api`
  /// - `abcd.trycloudflare.com/api/`      -> `https://abcd.trycloudflare.com/api`
  static String normalizeApiUrl(String raw) {
    var value = raw.trim();
    if (value.isEmpty) return '';

    if (!value.startsWith('http://') && !value.startsWith('https://')) {
      value = 'https://$value';
    }

    while (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }

    if (value.endsWith('/api/health')) {
      value = value.substring(0, value.length - '/health'.length);
    } else if (!value.endsWith('/api')) {
      value = '$value/api';
    }

    return value;
  }

  /// Simpan URL server baru ke penyimpanan lokal.
  static Future<void> setBaseUrl(String raw) async {
    final normalized = normalizeApiUrl(raw);
    if (normalized.isEmpty) {
      await resetBaseUrl();
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefKey, normalized);
    _savedUrl = normalized;
    baseUrlNotifier.value = baseUrl;
  }

  /// Hapus URL tersimpan dan kembali ke default (`--dart-define` / fallback).
  static Future<void> resetBaseUrl() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefKey);
    _savedUrl = null;
    baseUrlNotifier.value = baseUrl;
  }
}
