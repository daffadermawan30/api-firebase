import 'package:flutter/material.dart';

import '../api/api_config.dart';
import '../api/api_exception.dart';
import '../api/api_service.dart';

/// Dialog untuk mengatur alamat URL backend `notification_api`
/// (mendukung ngrok, Cloudflare Tunnel, domain publik, atau IP lokal)
/// lengkap dengan tombol uji koneksi `/api/health`.
Future<bool> showServerUrlDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => const _ServerUrlDialog(),
  );
  return result ?? false;
}

class _ServerUrlDialog extends StatefulWidget {
  const _ServerUrlDialog();

  @override
  State<_ServerUrlDialog> createState() => _ServerUrlDialogState();
}

class _ServerUrlDialogState extends State<_ServerUrlDialog> {
  late final TextEditingController _controller;
  bool _testing = false;
  bool _saving = false;
  String? _statusMessage;
  bool? _isHealthy;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: ApiConfig.baseUrl);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String get _previewUrl => ApiConfig.normalizeApiUrl(_controller.text);

  Future<void> _testConnection() async {
    final normalized = _previewUrl;
    if (normalized.isEmpty) {
      setState(() {
        _isHealthy = false;
        _statusMessage = 'Masukkan URL server terlebih dahulu.';
      });
      return;
    }

    setState(() {
      _testing = true;
      _statusMessage = null;
      _isHealthy = null;
    });

    try {
      final health = await ApiService.checkHealth(overrideBaseUrl: normalized);
      if (!mounted) return;
      setState(() {
        _isHealthy = health.isUp;
        _statusMessage = health.isUp
            ? 'Terhubung! ${health.message} ($normalized/health)'
            : 'Server merespons status: ${health.status}';
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _isHealthy = false;
        _statusMessage = e.message;
      });
    } finally {
      if (mounted) {
        setState(() => _testing = false);
      }
    }
  }

  Future<void> _save() async {
    final normalized = _previewUrl;
    if (normalized.isEmpty) {
      setState(() {
        _isHealthy = false;
        _statusMessage = 'URL server tidak boleh kosong.';
      });
      return;
    }

    setState(() => _saving = true);
    try {
      await ApiConfig.setBaseUrl(normalized);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _reset() async {
    setState(() => _saving = true);
    try {
      await ApiConfig.resetBaseUrl();
      if (!mounted) return;
      _controller.text = ApiConfig.baseUrl;
      setState(() {
        _isHealthy = null;
        _statusMessage = 'URL dikembalikan ke default.';
      });
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final normalized = _previewUrl;

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Row(
        children: [
          Icon(Icons.dns_rounded, color: Color(0xFFEF6C00)),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'URL Server API',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Masukkan URL publik/tunnel (ngrok, Cloudflare Tunnel, atau domain Anda) untuk backend notification_api.',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _controller,
              keyboardType: TextInputType.url,
              autocorrect: false,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Base URL Server',
                hintText: 'https://xxxx.trycloudflare.com',
                prefixIcon: Icon(Icons.link_rounded, color: Color(0xFFEF6C00)),
              ),
            ),
            if (normalized.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Endpoint aktif: $normalized',
                style: TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  color: Colors.grey.shade700,
                ),
              ),
            ],
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: (_testing || _saving) ? null : _testConnection,
              icon: _testing
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Color(0xFFEF6C00),
                      ),
                    )
                  : const Icon(Icons.wifi_tethering_rounded, size: 18),
              label: Text(
                _testing ? 'Menguji koneksi...' : 'Tes Koneksi (/api/health)',
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFEF6C00),
                side: BorderSide(color: Colors.orange.shade300),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            if (_statusMessage != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: _isHealthy == true
                      ? Colors.green.shade50
                      : _isHealthy == false
                      ? Colors.red.shade50
                      : Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: _isHealthy == true
                        ? Colors.green.shade200
                        : _isHealthy == false
                        ? Colors.red.shade200
                        : Colors.orange.shade200,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      _isHealthy == true
                          ? Icons.check_circle_outline
                          : _isHealthy == false
                          ? Icons.error_outline
                          : Icons.info_outline,
                      size: 18,
                      color: _isHealthy == true
                          ? Colors.green.shade700
                          : _isHealthy == false
                          ? Colors.red.shade700
                          : const Color(0xFFE65100),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _statusMessage!,
                        style: TextStyle(
                          fontSize: 12,
                          color: _isHealthy == true
                              ? Colors.green.shade900
                              : _isHealthy == false
                              ? Colors.red.shade900
                              : const Color(0xFF4E342E),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: (_testing || _saving) ? null : _reset,
          child: const Text('Reset'),
        ),
        TextButton(
          onPressed: (_testing || _saving)
              ? null
              : () => Navigator.of(context).pop(false),
          child: const Text('Batal'),
        ),
        ElevatedButton(
          onPressed: (_testing || _saving) ? null : _save,
          child: _saving
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Text('Simpan'),
        ),
      ],
    );
  }
}
