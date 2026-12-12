# Aplikasi Flutter + REST API & FCM Notification (`api_dart`)

Aplikasi mobile berbasis Flutter yang terintegrasi dengan **Firebase Authentication**, **Firebase Cloud Messaging (FCM)**, dan backend REST API **`notification_api`** (Python Flask + MySQL) melalui tunnel publik (**ngrok**).

> **Branch `pertemuan11` (Materi 9 — Flutter + REST API):** Sinkronisasi user & device FCM otomatis ke backend, pengelolaan profil mahasiswa, Kotak Masuk notifikasi, pengaturan URL Server API di dalam aplikasi, serta penandaan status **sudah dibaca** otomatis saat notifikasi dibuka.

## Identitas Mahasiswa

- **Nama:** Daffa Dermawan
- **NIM:** 1124160177
- **Program Studi:** Teknik Informatika
- **Kelas:** TI24SE2
- **Perguruan Tinggi:** Global Institute

## Fitur Aplikasi

1. **Login & Logout (Firebase Auth):** Autentikasi Email & Password dengan pengiriman `Authorization: Bearer <Firebase ID Token>` ke backend (termasuk auto-refresh token saat `401`) serta penghapusan token device otomatis saat logout (`DELETE /api/me/devices/<token>`).
2. **Pengaturan URL Server API:** Dialog pengaturan alamat server (mendukung `ngrok`, Cloudflare Tunnel, maupun IP lokal) lengkap dengan normalisasi URL otomatis, header `ngrok-skip-browser-warning`, dan tombol **Tes Koneksi (`/api/health`)**.
3. **Sinkronisasi User & FCM Device Otomatis:** Saat Dashboard dibuka, aplikasi otomatis memanggil `POST /api/me/login` dan `POST /api/me/devices` (serta listener `onTokenRefresh`) sehingga HP langsung terdaftar di Web Admin tanpa salin-tempel token manual.
4. **Dashboard User & Edit Profil:** Menampilkan profil mahasiswa dari MySQL (Nama, NIM, Prodi, Angkatan, No. HP), status pendaftaran device FCM, dan form edit profil (`GET/PUT /api/me`) dengan validasi per kolom.
5. **Kotak Masuk Notifikasi:** Daftar riwayat notifikasi (`GET /api/me/notifications`) dengan badge jumlah belum dibaca, filter **Semua / Belum dibaca**, pagination, dan aksi **Tandai Semua Dibaca** (`PATCH /api/me/notifications/read-all`).
6. **Push Notification (FCM) & Auto Tandai Dibaca:** Menerima notifikasi teks maupun gambar (Big Picture) pada kondisi foreground, background, dan terminated (termasuk topic `kelas`). Saat notifikasi diklik, aplikasi membuka **Detail Notifikasi** dan otomatis memanggil `PATCH /api/me/notifications/<id>/read` agar status baca langsung tercatat di Web Admin.

## Teknologi

- Flutter & Dart (`http`, `shared_preferences`, `flutter_local_notifications`)
- Firebase Authentication & Firebase Cloud Messaging HTTP v1 (`project-ondeva`)
- Backend REST API: Python Flask + MySQL ([notification_app](https://github.com/daffadermawan30/notification_app))
- Tunneling publik: `ngrok`

## Arsitektur Sistem

```mermaid
flowchart LR
    Admin["Web Admin (Browser)"]
    API["notification_api (Flask + MySQL)"]
    Ngrok["Tunnel ngrok (HTTPS)"]
    FCM["FCM HTTP v1 (project-ondeva)"]
    App["Aplikasi Flutter (api_dart)"]

    Admin -->|"X-API-Key (/api/...)"| API
    App -->|"Bearer Firebase ID Token (/api/me/...)"| Ngrok
    Ngrok --> API
    API -->|"POST messages:send"| FCM
    FCM -->|"Push Notification (+ notification_id)"| App
    App -->|"PATCH /api/me/notifications/{id}/read"| Ngrok
```

## Dokumentasi Terbaru (Pertemuan 11)

### 1. Halaman Login & Konfigurasi URL Server API (`ngrok`)

<table>
  <tr>
    <td align="center">
      <img src="screenshots/pertemuan11/01-login-app.jpg" alt="Halaman Login Aplikasi" width="240" /><br />
      <sub><b>1a. Halaman Login</b> (menampilkan URL Server API aktif)</sub>
    </td>
    <td align="center">
      <img src="screenshots/pertemuan11/02-pengaturan-server-api.jpg" alt="Dialog Pengaturan URL Server API" width="240" /><br />
      <sub><b>1b. Pengaturan URL Server API</b> &amp; Tes Koneksi <code>/api/health</code></sub>
    </td>
    <td align="center">
      <img src="screenshots/pertemuan11/03-dashboard-user.jpg" alt="Dashboard User" width="240" /><br />
      <sub><b>1c. Dashboard User</b> (badge Kotak Masuk &amp; profil tersinkron)</sub>
    </td>
  </tr>
</table>

### 2. Web Admin — Device Terdaftar & Kirim Notifikasi

#### Daftar Device Terdaftar (`POST /api/me/devices`)
<img src="screenshots/pertemuan11/04-web-admin-devices.jpg" alt="Daftar Device Terdaftar di Web Admin" width="680" />

#### Form Kirim Notifikasi (`POST /api/notifications`)
<img src="screenshots/pertemuan11/05-web-admin-kirim.jpg" alt="Form Kirim Notifikasi di Web Admin" width="680" />

### 3. Notifikasi Masuk di HP & Status Sudah Dibaca Otomatis

<table>
  <tr>
    <td align="center">
      <img src="screenshots/pertemuan11/07-notif-expanded.jpg" alt="Push Notification dengan Gambar di Notification Shade" width="260" /><br />
      <sub><b>3a. Tampilan Notifikasi + Gambar</b></sub>
    </td>
    <td align="center">
      <img src="screenshots/pertemuan11/08-detail-notifikasi-dibaca.jpg" alt="Detail Notifikasi Sudah Dibaca" width="260" /><br />
      <sub><b>3b. Detail Notifikasi</b> (<code>Sudah dibaca #7</code>)</sub>
    </td>
  </tr>
</table>

### 4. Web Admin — Riwayat Pengiriman & Status Dibaca

<img src="screenshots/pertemuan11/09-web-admin-riwayat.jpg" alt="Riwayat Notifikasi dan Status Dibaca di Web Admin" width="680" />

## Struktur Project

```text
api_dart/
├── lib/
│   ├── main.dart
│   ├── firebase_options.dart
│   ├── api/
│   │   ├── api_config.dart
│   │   ├── api_exception.dart
│   │   └── api_service.dart
│   ├── models/
│   │   ├── app_notification.dart
│   │   ├── device_info.dart
│   │   └── user_profile.dart
│   ├── pages/
│   │   ├── login_screen.dart
│   │   ├── user_info_screen.dart
│   │   ├── profile_screen.dart
│   │   ├── notifications_screen.dart
│   │   └── notification_detail_screen.dart
│   ├── services/
│   │   └── notification_service.dart
│   └── widgets/
│       ├── fcm_token_card.dart
│       └── server_url_dialog.dart
├── screenshots/
│   └── pertemuan11/
├── test/
└── .github/
    └── workflows/
        └── build-apk.yml
```

## Cara Menjalankan Aplikasi

Pastikan **Flutter SDK** sudah terpasang dan backend **`notification_api`** (MySQL Laragon + Flask) sudah aktif.

### 1. Jalankan Backend & Tunnel `ngrok`

1. Jalankan MySQL di **Laragon** lalu jalankan server Flask (`notification_api`):
   ```powershell
   .\venv\Scripts\activate
   python app.py
   ```
2. Jalankan `ngrok` di terminal terpisah untuk mendapatkan URL publik HTTPS:
   ```powershell
   ngrok http 5000
   ```

### 2. Jalankan Aplikasi Flutter

1. Clone repository dan checkout branch `pertemuan11`:
   ```bash
   git clone https://github.com/daffadermawan30/api-firebase.git
   cd api-firebase
   git checkout pertemuan11
   ```
2. Install dependencies & jalankan:
   ```bash
   flutter pub get
   flutter run
   ```
   *(Opsional: set default URL saat build/run dengan `--dart-define=API_BASE_URL=https://xxxx.ngrok-free.app`.)*
3. Di dalam aplikasi, ketuk **Server API** → tempel URL `ngrok` → klik **Tes Koneksi (`/api/health`)** → **Simpan**, lalu login dengan akun Firebase.

## Build & Download APK

### Build Lokal

```bash
flutter build apk --release
```

File APK tersimpan di `build/app/outputs/flutter-apk/app-release.apk`.

### Download APK dari GitHub Actions

APK debug hasil auto-build dapat diunduh langsung melalui [GitHub Actions (Build Debug APK)](https://github.com/daffadermawan30/api-firebase/actions/workflows/build-apk.yml) dengan memilih run terbaru dari branch **`pertemuan11`** yang berstatus hijau lalu mengunduh artifact `api-dart-debug-apk` *(wajib login GitHub)*.
