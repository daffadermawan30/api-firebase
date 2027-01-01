import 'package:api_dart/api/api_config.dart';
import 'package:api_dart/api/api_exception.dart';
import 'package:api_dart/models/app_notification.dart';
import 'package:api_dart/models/user_profile.dart';
import 'package:api_dart/pages/login_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ApiConfig.normalizeApiUrl', () {
    test('menambahkan /api dan menghapus trailing slash', () {
      expect(
        ApiConfig.normalizeApiUrl('https://demo.trycloudflare.com/'),
        'https://demo.trycloudflare.com/api',
      );
      expect(
        ApiConfig.normalizeApiUrl('https://demo.ngrok-free.app'),
        'https://demo.ngrok-free.app/api',
      );
    });

    test('menambahkan https:// jika skema tidak ditulis', () {
      expect(
        ApiConfig.normalizeApiUrl('demo.trycloudflare.com'),
        'https://demo.trycloudflare.com/api',
      );
    });

    test('tidak menggandakan /api dan membersihkan /api/health', () {
      expect(
        ApiConfig.normalizeApiUrl('http://10.0.2.2:5000/api/'),
        'http://10.0.2.2:5000/api',
      );
      expect(
        ApiConfig.normalizeApiUrl('https://demo.trycloudflare.com/api/health'),
        'https://demo.trycloudflare.com/api',
      );
    });

    test('mengembalikan string kosong untuk input kosong', () {
      expect(ApiConfig.normalizeApiUrl('   '), '');
    });
  });

  group('UserProfile.fromJson', () {
    test('mem-parsing respons lengkap dan menghitung isComplete & displayName', () {
      final profile = UserProfile.fromJson({
        'id': 12,
        'firebase_uid': 'uid-abc',
        'email': 'mhs@kampus.ac.id',
        'name': 'Mahasiswa Postman',
        'nim': '2412345',
        'prodi': 'Teknik Informatika',
        'angkatan': 2024,
        'phone': '081234567890',
        'role': 'mahasiswa',
        'is_active': true,
      });

      expect(profile.id, 12);
      expect(profile.nim, '2412345');
      expect(profile.angkatan, 2024);
      expect(profile.isComplete, isTrue);
      expect(profile.displayName, 'Mahasiswa Postman');
    });

    test('isComplete false jika NIM atau prodi masih kosong', () {
      final profile = UserProfile.fromJson({
        'id': 13,
        'firebase_uid': 'uid-xyz',
        'email': 'baru@kampus.ac.id',
        'name': null,
        'nim': '2412345',
        'prodi': null,
      });

      expect(profile.isComplete, isFalse);
      expect(profile.displayName, 'baru@kampus.ac.id');
    });
  });

  group('AppNotification.fromJson', () {
    test('mem-parsing item notifikasi dan toDetailMap membawa notification_id', () {
      final item = AppNotification.fromJson({
        'id': 42,
        'title': 'Tugas Pemrograman Mobile',
        'body': 'Kumpulkan tugas API sebelum Jumat.',
        'data': {'kategori': 'tugas'},
        'target_type': 'user',
        'created_at': '2026-12-08T09:00:00',
        'is_read': false,
        'read_at': null,
      });

      expect(item.id, 42);
      expect(item.isRead, isFalse);
      expect(item.data['kategori'], 'tugas');

      final detail = item.toDetailMap();
      expect(detail['notification_id'], '42');
      expect(detail['title'], 'Tugas Pemrograman Mobile');
      expect(detail['kategori'], 'tugas');
    });
  });

  group('ApiException', () {
    test('menyimpan fieldErrors untuk 422 dan 409', () {
      const err422 = ApiException(
        statusCode: 422,
        message: 'Data tidak valid',
        fieldErrors: {'nim': 'NIM 5-20 karakter'},
      );
      expect(err422.isValidationError, isTrue);
      expect(err422.fieldErrors['nim'], 'NIM 5-20 karakter');

      const err409 = ApiException(
        statusCode: 409,
        message: 'NIM sudah dipakai user lain',
        fieldErrors: {'nim': 'NIM sudah terdaftar'},
      );
      expect(err409.isConflict, isTrue);
    });
  });

  group('LoginScreen - Mode Daftar Akun', () {
    testWidgets('dapat beralih antara mode Login dan Daftar Akun', (
      tester,
    ) async {
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

      expect(find.text('Masuk dengan akun Email & Password Anda'), findsOneWidget);
      final toRegister = find.text('Belum punya akun? Daftar');
      expect(toRegister, findsOneWidget);

      await tester.ensureVisible(toRegister);
      await tester.tap(toRegister);
      await tester.pump();

      expect(find.text('Daftar Akun'), findsOneWidget);
      expect(find.text('Nama Lengkap'), findsOneWidget);
      expect(find.text('Konfirmasi Password'), findsOneWidget);
      final toLogin = find.text('Sudah punya akun? Masuk');
      expect(toLogin, findsOneWidget);

      await tester.ensureVisible(toLogin);
      await tester.tap(toLogin);
      await tester.pump();

      expect(find.text('Masuk dengan akun Email & Password Anda'), findsOneWidget);
      expect(find.text('Konfirmasi Password'), findsNothing);
    });

    testWidgets('memvalidasi panjang password dan konfirmasi password saat daftar', (
      tester,
    ) async {
      await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

      final toRegister = find.text('Belum punya akun? Daftar');
      await tester.ensureVisible(toRegister);
      await tester.tap(toRegister);
      await tester.pump();

      // Isi email dan password terlalu pendek (< 6 karakter)
      await tester.enterText(find.byType(TextField).at(1), 'teman@kampus.ac.id');
      await tester.enterText(find.byType(TextField).at(2), '12345');
      await tester.enterText(find.byType(TextField).at(3), '12345');
      final daftarButton = find.widgetWithText(ElevatedButton, 'Daftar');
      await tester.ensureVisible(daftarButton);
      await tester.tap(daftarButton);
      await tester.pump();

      expect(find.text('Password minimal 6 karakter.'), findsOneWidget);

      // Isi password >= 6 karakter tapi konfirmasi tidak cocok
      await tester.enterText(find.byType(TextField).at(2), 'rahasia123');
      await tester.enterText(find.byType(TextField).at(3), 'berbeda123');
      await tester.ensureVisible(daftarButton);
      await tester.tap(daftarButton);
      await tester.pump();

      expect(find.text('Konfirmasi password tidak cocok.'), findsOneWidget);
    });
  });
}
