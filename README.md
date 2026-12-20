# AquaAdapt — Aplikasi Komersial Smart Fish Feeder (Production v1.0)

Aplikasi mobile Flutter multi-tenant berbasis **Supabase (Auth + PostgreSQL + Realtime + Storage)** yang dirancang untuk dijual dan digunakan langsung oleh pembudidaya ikan skala kecil hingga menengah bersama perangkat keras **AquaAdapt (NVIDIA Jetson Nano + Kamera CV + Motor Driver + Motor DC)**.

## 1. Aturan Keras Produksi (NON-NEGOTIABLE)

1. **ZERO DUMMY / ZERO SIMULATOR:** DILARANG membuat tombol simulator, mode demo, animasi kolam palsu, angka telemetri acak (`Random()`), atau seeding data pakan palsu di sisi aplikasi Flutter.
2. **MULTI-TENANT KETAT:** Setiap pengguna WAJIB login via Supabase Auth. Pengguna hanya dapat melihat dan mengendalikan perangkat (`devices`) milik akunnya sendiri (`owner_id = auth.uid()`).
3. **STATUS ONLINE NYATA (HEARTBEAT):** Sebuah perangkat dianggap `ONLINE` HANYA JIKA `last_heartbeat_at` tidak null dan selisihnya dengan waktu saat ini **<= 60 detik**. Jika lebih dari 60 detik (atau null), status WAJIB tampil `OFFLINE`, tombol kendali motor jarak jauh dinonaktifkan dengan pesan informatif, dan peringatan koneksi ditampilkan.
4. **EMPTY STATE PROFESIONAL:** Jika akun baru belum menautkan perangkat, tampilkan halaman/kartu onboarding bersih untuk menautkan unit AquaAdapt pertama (via input **Nomor Seri + PIN Pairing** atau **Scan QR Code** di bodi alat).

## 2. Mekanisme Fisik & Alur IoT Real-Time

- **Siklus Pemberian Pakan Cerdas (dieksekusi di Jetson Nano, dipantau & dikendalikan dari HP):**
  1. Dipicu oleh jadwal otomatis (default `07:00` & `17:00` WIB) atau perintah remote `START_AI_CYCLE` di tabel `device_commands`.
  2. Motor DC melontarkan pakan awal sesuai `dispense_duration_sec` (default `2` detik $\times$ `calibration_grams_per_sec` default `37.5g/s` = `75 gram`).
  3. Kamera mengamati permukaan kolam selama `monitor_duration_sec` (default `15` detik) dan mengunggah snapshot terbaru (`latest_snapshot_url`) serta hasil klasifikasi ke Supabase.
  4. Jika `HUNGRY` (pakan habis), alat otomatis melontar ulang dan mengamati kembali hingga `FULL` (sisa pakan terdeteksi), lalu menghentikan motor dan mencatat siklus via RPC `iot_report_feeding` (yang otomatis mengurangi `hopper_remaining_grams`).
- **Emergency Stop:** Tombol `Hentikan Darurat` selalu dapat diakses di layar utama untuk mengirim command `EMERGENCY_STOP` dengan prioritas tertinggi ke perangkat yang sedang dipilih.

## 3. Alur & Fitur Utama Aplikasi

1. **Autentikasi & Akun (`auth`)**: Login, Daftar Akun Pembudidaya (Nama Lengkap, Nama Usaha/Tambak, Email, Password), Lupa Password, dan Edit Profil/Logout.
2. **Manajemen Multi-Kolam & Pairing (`pairing`)**:
   - Pemilih kolam aktif di AppBar (_Kolam Switcher_) bagi pembudidaya dengan >1 alat.
   - Halaman `+ Hubungkan Perangkat` menggunakan **Scan QR** (`mobile_scanner`) atau input manual `Serial Number` + `PIN Pairing` + `Nama Kolam` + `Jenis Ikan` -> memanggil RPC `claim_device`.
3. **Ringkasan (`overview`)**: KPI Kondisi Ikan, Status Feeder, Jadwal Berikutnya, banner Keputusan AI, kartu **Stok Ember Pakan** (progress bar sisa gram/kg + tombol `Isi Ulang Pakan` via RPC `refill_hopper` + peringatan jika <20%), grafik konsumsi pakan 7 hari terakhir (gram & frekuensi), status perangkat & waktu heartbeat terakhir.
4. **Monitor AI (`ai_monitor`)**:
   - Menampilkan **Live Stream** (jika `stream_url` diisi) atau **Cloud Live Snapshot** asli dari `latest_snapshot_url` (auto-refresh saat `snapshot_updated_at` berubah via Realtime) dengan timestamp real dan overlay badge status AI (`HUNGRY`/`FULL`, confidence, kepadatan sebaran). Jika belum ada snapshot, tampilkan status informatif _"Menunggu citra dari kamera perangkat"_.
   - Tombol kontrol remote: `Mulai Siklus AI`, `Lontar Manual`, toggle `Deteksi AI`, dan informasi status eksekusi perintah (`PENDING` -> `EXECUTED`).
5. **Riwayat & Analitik Pakan (`feeding_log`)**:
   - Rata-rata Akurasi AI aktual dari log, total pakan terpakai (kg), dan estimasi biaya pakan (Rupiah berdasarkan `feed_price_per_kg`).
   - Filter rentang tanggal & keputusan AI, daftar log lengkap, dan tombol **Ekspor Laporan CSV** (via `csv` + `share_plus`).
6. **Penjadwal & Kalibrasi (`scheduler`)**:
   - CRUD jadwal ke `feeding_schedules` + Matriks 7-Hari + daftar Protokol Aktif.
   - Kartu **Parameter & Kalibrasi Alat**: Durasi Lontar (detik), Durasi Monitoring AI (detik), Intensitas PWM (%), Kalibrasi Berat Pakan (`gram/detik`), Kapasitas Ember (kg), dan Harga Pakan (`Rp/kg`) — tersimpan langsung ke `devices` dan otomatis memicu command `SYNC_SCHEDULES`.
7. **Perangkat Keras & Pengaturan Alat (`hardware`)**:
   - Telemetri asli dari `hardware_telemetry` (Jetson Nano CPU/GPU/RAM, Kamera FPS/Resolusi, Motor Tegangan/RPM/Beban).
   - **Terminal Kesehatan Sistem** (`root@aqua-mon:~#`) live dari `terminal_logs` dengan opsi `Kalibrasi Motor` dan `Bersihkan Log`.
   - Pengaturan URL Live Stream (opsional), detail Nomor Seri & Firmware, serta tombol `Lepas Tautan Perangkat` (`unpair_device`).

## 4. Tech Stack & Standar UI

- **Framework**: Flutter (Dart null-safety), Android production target.
- **Backend**: `supabase_flutter` (Auth, PostgREST, Realtime, RPC).
- **State Management**: `flutter_riverpod`.
- **Desain**: Light Industrial Precision-Tech (`#F8FAFC`, `#FFFFFF`, border `1px #E2E8F0`, aksen `#0EA5E9`, bahaya `#DC2626`, font `Inter` & `JetBrains Mono`).
- **Bahasa**: Bahasa Indonesia penuh, bebas istilah demo/prototipe.
