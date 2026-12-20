Prompt 1 — Fondasi Multi-Tenant, Model Data & Repository Supabase(Gunakan: Gemini 4 Carbon High)PlaintextBaca file README.md di root proyek dengan saksama. Proyek ini adalah produk komersial nyata untuk pembudidaya ikan — DILARANG KERAS membuat data dummy, angka acak, atau simulator palsu.

Bangun fondasi aplikasi Flutter AquaAdapt (Production):

1. Setup `pubspec.yaml` dengan package stabil untuk Android:
   - `supabase_flutter`
   - `flutter_riverpod`
   - `fl_chart`
   - `google_fonts`
   - `lucide_icons`
   - `mobile_scanner` (untuk scan QR Code Serial Number & PIN saat pairing alat)
   - `cached_network_image` (untuk memuat snapshot kamera asli dari Supabase Storage secara efisien)
   - `csv`, `path_provider`, `share_plus`
   - `intl`
   - `shared_preferences` (hanya untuk menyimpan `selected_device_id` terakhir)
2. Buat `lib/core/config/supabase_config.dart` dengan dukungan `--dart-define=SUPABASE_URL=...` dan `--dart-define=SUPABASE_ANON_KEY=...` (dengan fallback string kosong yang terdeteksi rapi di UI konfigurasi bila belum diisi).
3. Buat struktur folder clean feature-first di `lib/`:
   - `core/` (`config/`, `theme/`, `utils/`)
   - `models/` (`user_profile.dart`, `aqua_device.dart`, `feeding_log.dart`, `feeding_schedule.dart`, `hardware_telemetry.dart`, `terminal_log.dart`, `device_command.dart`) yang 100% cocok dengan skema SQL produksi di `supabase/production_schema.sql` (salin juga skema SQL lengkap ke file tersebut).
   - Di dalam `AquaDevice`, tambahkan getter komputasi nyata:
     - `bool get isOnline` -> true HANYA jika `lastHeartbeatAt != null && DateTime.now().difference(lastHeartbeatAt!).inSeconds <= 60`.
     - `double get estimatedGramsPerDispense => dispenseDurationSec * calibrationGramsPerSec`.
     - `double get hopperPercentage => hopperCapacityGrams > 0 ? (hopperRemainingGrams / hopperCapacityGrams).clamp(0.0, 1.0) : 0.0`.
4. Buat `lib/repositories/`:
   - `auth_repository.dart`: signIn, signUp (dengan metadata `full_name` & `farm_name`), signOut, resetPassword, get/update profile.
   - `device_repository.dart`:
     - Realtime stream daftar `devices` milik user saat ini.
     - Realtime stream `hardware_telemetry`, `feeding_schedules`, `feeding_logs`, `terminal_logs`, dan `device_commands` terbaru yang difilter ketat berdasarkan `device_id` yang sedang aktif.
     - Pemanggilan RPC: `claimDevice(...)`, `unpairDevice(...)`, `refillHopper(...)`.
     - Method write: `sendCommand(deviceId, command, payload)`, `updateDeviceConfig(...)`, `createSchedule(...)`, `updateSchedule(...)`, `deleteSchedule(...)`, `clearTerminalLogs(deviceId)`.
5. Buat `lib/providers/aqua_providers.dart` menggunakan Riverpod (`authStateProvider`, `userDevicesProvider`, `selectedDeviceIdProvider`, `activeDeviceProvider`, dan seluruh family stream provider per `deviceId`, ditambah `Timer.periodic` 10 detik untuk memicu evaluasi ulang status `isOnline` agar alat yang mati langsung berubah ke `OFFLINE` di layar tanpa menunggu event database baru).

Pastikan `flutter pub get` dan `flutter analyze` selesai tanpa error.



Prompt 2 — Autentikasi Pembudidaya, Profil & Device Pairing (QR + Manual)(Gunakan: Claude Sonnet 5.5 Medium)PlaintextBerdasarkan fondasi tahap 1 dan README.md, bangun modul Autentikasi Pembudidaya dan Alur Penautan Perangkat (Device Pairing).

1. Design System Dasar (`lib/core/theme/app_theme.dart`):
   - Gaya Light Industrial Precision-Tech: latar `#F8FAFC`, kartu `#FFFFFF`, border `1px #E2E8F0`, aksen `#0EA5E9`, hijau `#10B981`, kuning `#F59E0B`, merah `#DC2626`, font `Inter` & `JetBrains Mono`.
2. Auth Gate (`lib/features/auth/auth_gate.dart`):
   - Mendengarkan `authStateProvider` Supabase. Jika belum login -> tampilkan `LoginScreen`. Jika sudah login -> masuk ke `MainShell`.
3. Layar Autentikasi (`lib/features/auth/`):
   - `login_screen.dart`: Form Email & Password dengan validasi, tombol masuk, link `Lupa Kata Sandi` (dialog kirim email reset via Supabase), dan navigasi ke pendaftaran.
   - `register_screen.dart`: Form pendaftaran pembudidaya (Nama Lengkap, Nama Usaha/Tambak, Email, Kata Sandi, Konfirmasi Kata Sandi) dengan pesan error Bahasa Indonesia yang ramah (tangani error email sudah terdaftar, password lemah, jaringan bermasalah).
   - `profile_sheet.dart`: Halaman/BottomSheet profil pembudidaya (edit Nama Lengkap, Nama Tambak, No HP, Lokasi, serta tombol Keluar/Logout dengan konfirmasi).
4. Modul Penautan Perangkat (`lib/features/pairing/pair_device_screen.dart`):
   - Dapat diakses dari Empty State (saat user belum punya alat) maupun dari menu `+ Tambah Kolam / Alat`.
   - Menyediakan 2 cara input yang menyatu rapi:
     a) Tombol **Scan QR Code Alat** menggunakan `mobile_scanner` (format QR mendukung `AQA-2026-0001|123456` atau JSON `{"serial":"...","pin":"..."}` yang otomatis mengisi kolom form).
     b) Input manual: **Nomor Seri Alat** (uppercase otomatis, misal `AQA-2026-0001`), **PIN Pairing (6 digit)**, **Nama Kolam** (misal `Kolam Lele A1`), dan **Jenis Ikan** (dropdown/chip: Lele, Nila, Gurame, Patin, Lainnya).
   - Memanggil RPC `claim_device`. Jika berhasil, otomatis memilih perangkat tersebut sebagai kolam aktif dan kembali ke dashboard. Jika gagal (PIN salah / alat sudah diklaim orang lain), tampilkan pesan error yang jelas dari Supabase.
5. Buat widget `EmptyDeviceState` profesional yang muncul di `MainShell` jika pembudidaya belum memiliki satu pun perangkat tertaut, lengkap dengan tombol CTA besar `Hubungkan Unit AquaAdapt`.

Tambahkan permission `CAMERA` dan `INTERNET` di `android/app/src/main/AndroidManifest.xml`, lalu jalankan `flutter analyze`.



Prompt 3 — Multi-Pond App Shell & Halaman Ringkasan (Overview Komersial)(Gunakan: Claude Sonnet 5.5 Medium)PlaintextBangun App Shell multi-kolam dan Halaman 1: Ringkasan (Overview) yang 100% terhubung ke data nyata Supabase.

1. App Shell (`lib/features/shell/main_shell.dart`):
   - Top AppBar menampilkan **Pemilih Kolam Aktif (Pond Switcher Dropdown)** berisi `pondName` + `fishType` + titik indikator hijau (`ONLINE`) atau abu-abu/merah (`OFFLINE`), dengan opsi `+ Tambah Perangkat` di dalam dropdown serta ikon Profil di kanan.
   - Jika perangkat aktif berada dalam status `EMERGENCY_STOP`, tampilkan banner merah tegas di bawah AppBar dengan tombol `Reset Status Darurat` (mengirim command `RESET_EMERGENCY`).
   - Jika perangkat aktif `OFFLINE` (`!device.isOnline`), tampilkan banner peringatan kuning/abu-abu informatif: _"Perangkat Offline — Terakhir terhubung [waktu relatif WIB]. Kendali jarak jauh dinonaktifkan."_
   - Bottom Navigation Bar 5 tab: `Ringkasan`, `Monitor AI`, `Riwayat`, `Jadwal`, `Perangkat`.
   - Tombol aksi **Hentikan Darurat** merah yang mudah dijangkau (misal di AppBar/banner kontrol utama dengan konfirmasi cepat 1 langkah).

2. Halaman Ringkasan (`lib/features/overview/overview_screen.dart`):
   - Header: Tanggal hari ini (WIB) + info jenis ikan & nomor seri perangkat (`AQA-2026-0001`).
   - 3 KPI Card responsif (bebas overflow di lebar 360dp):
     a) **KONDISI IKAN** (`FULL` / `HUNGRY` / `MONITORING` / `STANDBY`)
     b) **STATUS FEEDER** (`STANDBY` / `FEEDING` / `MONITORING` / `EMERGENCY` / `OFFLINE`)
     c) **JADWAL BERIKUTNYA** (dihitung dari `feeding_schedules` aktif terdekat; tampilkan `-` jika belum ada jadwal aktif).
   - Kartu **KEPUTUSAN AI TERKINI**: menampilkan status kondisi ikan, teks `aiDecision`, confidence score (`JetBrains Mono`), dan waktu pembaruan terakhir.
   - Kartu **STOK EMBER PAKAN (HOPPER)** — fitur komersial penting untuk pembudidaya:
     - Progress bar visual sisa pakan (`misal 7.45 kg / 10.0 kg — 75%`), warna berubah oranye jika <30% dan merah jika <15%.
     - Tombol **Isi Ulang Pakan** yang membuka dialog input berat pakan baru (gram/kg) atau preset `Penuh (100%)` lalu memanggil RPC `refill_hopper`.
   - Kartu **Jadwal Hari Ini** & **Aktivitas Hari Ini** (ditarik dari `feeding_logs` hari ini; jika kosong tampilkan teks sopan _"Belum ada aktivitas pemberian pakan hari ini."_).
   - Kartu **Grafik Konsumsi Pakan 7 Hari** (`fl_chart`): menampilkan grafik batang Senin–Minggu dari `feeding_logs` aktual (total gram pakan per hari + tooltip saat ditekan).
   - Kartu **Status Koneksi & Komponen**: Kamera, Jetson Nano, Motor DC, dan waktu _Last Heartbeat_ nyata.

Verifikasi dengan `flutter analyze` hingga nol error.



Prompt 4 — Halaman Monitor AI (Live Snapshot / Stream Asli & Kendali Remote)(Gunakan: Claude Sonnet 5.5 Medium)PlaintextBangun Halaman 2: Monitor AI (`lib/features/ai_monitor/ai_monitor_screen.dart`) yang sepenuhnya real tanpa simulasi palsu.

1. Viewport Visual Kolam Asli:
   - Header HUD: nama kolam + nomor seri perangkat, kanan atas badge `ONLINE` (hijau) atau `OFFLINE` (merah/abu-abu) sesuai `device.isOnline`.
   - Menampilkan citra asli dari perangkat keras dengan prioritas:
     - Jika `device.latestSnapshotUrl` terisi, tampilkan gambar menggunakan `CachedNetworkImage` (auto-refresh saat `snapshotUpdatedAt` berubah) dengan opsi tap untuk layar penuh (_pinch-to-zoom_ via `InteractiveViewer`) serta timestamp pengambilan foto (`Diperbarui: HH:mm:ss WIB`).
     - Jika `device.streamUrl` juga diisi oleh pengguna, sediakan tombol toggle kecil `Snapshot Cloud` / `Buka Stream URL` (tampilkan info URL stream atau WebView/Image stream jika MJPEG).
     - Jika keduanya masih kosong, tampilkan tampilan _empty visual state_ industrial yang jelas: _"Belum ada citra dari kamera kolam. Citra otomatis muncul saat perangkat Jetson Nano aktif memantau."_
   - Overlay badge status AI di atas/bawah viewport: Kondisi (`HUNGRY`/`FULL`), Confidence Score (`0.75`), Status Kolam (`poolStatus`), dan Kepadatan Sebaran (`feedDensityPct%`).
2. Panel Kendali Jarak Jauh (Remote Control):
   - Toggle **Deteksi AI Otomatis** (memperbarui `devices.ai_detection_enabled`).
   - Tombol **Mulai Siklus AI Sekarang** (mengirim command `START_AI_CYCLE` ke `device_commands`).
   - Tombol **Lontar Pakan Manual** (menampilkan durasi & estimasi gram sesuai kalibrasi alat, misal `2 dtk ≈ 75g`, mengirim command `MANUAL_FEED`).
   - Tombol **Hentikan Darurat** (mengirim command `EMERGENCY_STOP`).
   - **Pengaman Offline:** Jika `!device.isOnline`, nonaktifkan tombol `Mulai Siklus AI` dan `Lontar Pakan Manual` dengan keterangan _"Perangkat sedang offline"_.
   - **Pelacak Status Perintah Terakhir:** Menampilkan kartu kecil dari stream `device_commands` terbaru (misal: `START_AI_CYCLE — Menunggu Jetson... [PENDING]` yang berubah real-time menjadi `Dijalankan [EXECUTED]` atau `Gagal [FAILED]`).
3. Metrik Real-Time & Riwayat Kejadian Live:
   - Grid metrik: **Status Kolam**, **Kepadatan Sebaran**, **Estimasi per Lontar**, dan **Sisa Pakan Ember**.
   - List **Riwayat Kejadian Terbaru** (8 entri terbaru dari `terminal_logs` perangkat aktif).

Jalankan `flutter analyze` untuk verifikasi.



Prompt 5 — Halaman Riwayat & Analitik Biaya (Ekspor CSV) + Penjadwal & Kalibrasi(Gunakan: Gemini 4 Neon Medium)PlaintextBangun Halaman 3: Riwayat & Analitik Pakan serta Halaman 4: Penjadwal & Kalibrasi yang terhubung 100% ke Supabase.

A. Halaman Riwayat & Analitik Pakan (`lib/features/feeding_log/feeding_log_screen.dart`):

1. Kartu Ringkasan Bisnis Pembudidaya (dihitung dinamis dari daftar log terfilter):
   - **Rata-Rata Akurasi AI (%)** — tampilkan `-` jika belum ada log.
   - **Total Pakan Terpakai** (format otomatis gram / kg, misal `4.35 kg`).
   - **Estimasi Biaya Pakan** (dihitung dari `(totalGrams / 1000) * device.feedPricePerKg` diformat Rupiah, misal `Rp 60.900`).
2. Filter & Ekspor Laporan CSV:
   - Filter Rentang Tanggal (`Hari Ini`, `7 Hari Terakhir`, `30 Hari Terakhir`, `Semua`).
   - Filter Keputusan AI (`Semua`, `Hungry`, `FULL`).
   - Tombol **EKSPOR CSV** yang men-generate file `.csv` lengkap (Nama Kolam, Tanggal WIB, Sumber Pemicu, Keputusan AI, Total Gram, Jumlah Loop, Akurasi AI, Estimasi Biaya Rp) dan langsung membuka dialog bagikan Android via `share_plus`.
3. Daftar Riwayat Pemberian Pakan:
   - Menampilkan tanggal/waktu WIB, sumber pemicu (`Jadwal` / `Remote AI` / `Manual`), keputusan AI, berat pakan (`75g`, `150g`), jumlah loop, dan badge status motor (`ON` / `OFF`).
   - Tampilkan _Empty State_ yang rapi jika belum ada data pada filter terpilih.

B. Halaman Penjadwal & Kalibrasi (`lib/features/scheduler/scheduler_screen.dart`):

1. Tombol **+ JADWAL BARU** untuk menambah/mengedit baris di `feeding_schedules` (kode protokol, TimePicker jam WIB, tipe `Berbasis AI` / `Interval Tetap` / `Perawatan Sistem`, pilih hari `SEN`–`MIN`, durasi lontar dalam detik, dan status aktif). Setiap perubahan jadwal otomatis mengirim command `SYNC_SCHEDULES` agar Jetson Nano langsung menyinkronkan jadwal barunya.
2. **Matriks Jadwal [7-HARI]**:
   - Timeline horizontal Senin–Minggu yang scrollable dan responsif berdasarkan jadwal nyata perangkat aktif.
3. **Daftar Protokol Aktif**:
   - Kartu per jadwal dengan switch aktif/nonaktif, tombol edit, dan tombol hapus (dengan dialog konfirmasi).
4. **Kartu Parameter & Kalibrasi Alat (Tersimpan ke `devices`)**:
   - Durasi Lontar Awal (`dispense_duration_sec`, default `2` detik) — tampilkan preview real-time `≈ XX gram per lontar`.
   - Durasi Pengamatan AI (`monitor_duration_sec`, default `15` detik).
   - Intensitas PWM Motor (`pwm_intensity_pct`, 20–100%).
   - **Kalibrasi Output Pakan (`calibration_grams_per_sec`)** — pembudidaya bisa memasukkan hasil timbang 2 detik mereka (misal `37.5` g/detik untuk pelet standar) agar pencatatan gram & stok ember akurat untuk jenis pelet apa pun.
   - **Kapasitas Ember (kg)** & **Harga Pakan (Rp/kg)**.
   - Tombol **Simpan Konfigurasi** yang meng-update tabel `devices` dan menampilkan konfirmasi SnackBar.

Pastikan seluruh form memiliki validasi angka yang aman dan lulus `flutter analyze`.



Prompt 6 — Halaman Perangkat Keras & Production Python Agent untuk Jetson Nano(Gunakan: Gemini 4 Carbon High)PlaintextBangun Halaman 5: Diagnostik & Pengaturan Perangkat Keras (`lib/features/hardware/hardware_screen.dart`) beserta script Python produksi yang siap dijalankan di NVIDIA Jetson Nano.

1. Halaman Perangkat Keras (`hardware_screen.dart`):
   - **Kartu Jetson Nano**: Suhu CPU, Suhu GPU, dan Penggunaan Memori (`ramUsedGb / ramTotalGb`) dari `hardware_telemetry`. Tampilkan indikator warna normal/hangat/panas.
   - **Kartu Sistem Kamera / Visi**: FPS, Resolusi, dan Status (`ONLINE` / `OFFLINE`).
   - **Kartu Motor Penggerak Utama**: Tegangan (V), RPM Saat Ini, dan Beban Motor (%).
   - **Kesehatan Sistem // Terminal**:
     - Panel konsol `root@aqua-mon:~#` (`JetBrains Mono`) menampilkan stream live `terminal_logs` dengan warna level `[INFO]`, `[PERINGATAN]`, `[DARURAT]`.
     - Tombol aksi: `Kalibrasi Motor` (kirim command `CALIBRATE_MOTOR`, nonaktif jika offline) dan `Bersihkan Log` (hapus log perangkat di Supabase dengan konfirmasi).
   - **Kartu Informasi & Pengaturan Unit**:
     - Menampilkan Nomor Seri (`serialNumber`), Nama Kolam, Jenis Ikan, Firmware, dan waktu _Last Heartbeat_.
     - Form edit Nama Kolam, Jenis Ikan, dan **Stream URL Kamera (Opsional)** tersimpan ke `devices`.
     - Tombol bahaya **Lepas Tautan Perangkat** (dengan dialog konfirmasi ketik/setuju) memanggil RPC `unpair_device`.

2. Buat folder `jetson_production/` berisi firmware/agent Python siap pakai di perangkat NVIDIA Jetson Nano:
   - `jetson_agent.py`:
     - Membaca konfigurasi dari file `.env` (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `DEVICE_SERIAL`, `DEVICE_SECRET`, `CAMERA_INDEX`, `GPIO_MOTOR_PIN`).
     - Membaca suhu CPU/GPU & RAM aktual sistem Linux/Jetson (dari `/sys/devices/virtual/thermal/` & `psutil`).
     - Memiliki abstraksi kelas `HardwareController` (mendukung `Jetson.GPIO` asli dengan fallback aman untuk testing di PC Linux/Windows jika GPIO tidak terdeteksi) dan kelas `FishVisionClassifier` (OpenCV capture + placeholder rapi untuk memuat model AI `.pt`/`.onnx`/TensorRT klasifikasi `Hungry`/`Full`, serta menggambar bounding box dan mengunggah snapshot JPG ke bucket Supabase Storage `pond-snapshots`).
     - Menjalankan loop utama:
       1. Kirim heartbeat & telemetri tiap 10 detik lewat RPC `iot_push_state`.
       2. Poll perintah `PENDING` & jadwal aktif tiap 3 detik lewat RPC `iot_poll_commands_and_schedules`.
       3. Mengeksekusi jadwal otomatis WIB serta perintah remote (`START_AI_CYCLE`, `MANUAL_FEED`, `EMERGENCY_STOP`, `RESET_EMERGENCY`, `CALIBRATE_MOTOR`).
       4. Menjalankan siklus penuh sesuai proposal: lontar `dispense_duration_sec` -> amati kamera `monitor_duration_sec` -> jika `Hungry` ulangi -> jika `Full` hentikan motor dan lapor via RPC `iot_report_feeding`.
   - `requirements.txt` dan `.env.example` serta panduan instalasi `systemd` service (`aquaadapt.service`) agar script otomatis menyala saat Jetson Nano dihidupkan di kolam.

Jalankan `flutter analyze` untuk memastikan sisi Flutter nol error.



Prompt 7 — Audit Keamanan Produksi, Unit Test & Build APK Release/Debug(Gunakan: Gemini 4 Hydrogen Medium, ganti ke Claude Sonnet 5.5 Medium jika menemui kendala Gradle/Android)PlaintextLakukan audit produksi menyeluruh agar AquaAdapt siap diinstal di HP Android pembudidaya:

1. Audit Zero-Dummy:
   - Periksa seluruh folder `lib/` untuk memastikan TIDAK ADA lagi data pakan palsu, simulator lokal, atau hardcoded `device_id`.
2. Konfigurasi Android (`android/app/build.gradle` / `build.gradle.kts` & `AndroidManifest.xml`):
   - Set `applicationId` unik untuk produksi (misal `id.bit4bit.aquaadapt`) dan label launcher `AquaAdapt`.
   - Pastikan `minSdk` minimal 23 (kompatibel dengan `mobile_scanner` & Android modern), `compileSdk` dan target Java/Kotlin sinkron tanpa konflik Gradle.
   - Pastikan permission `INTERNET`, `CAMERA`, dan `ACCESS_NETWORK_STATE` lengkap.
3. Audit Responsivitas & Stabilitas:
   - Jalankan `flutter analyze` dan selesaikan semua error maupun warning penting.
   - Cek seluruh 5 layar + halaman Login/Register/Pairing untuk potensi overflow di lebar layar 360dp.
4. Unit Test (`test/aqua_production_test.dart`):
   - Uji logika `AquaDevice.isOnline` (heartbeat 30 detik lalu = true, 90 detik lalu = false, null = false).
   - Uji kalkulasi `estimatedGramsPerDispense`, `hopperPercentage`, dan perhitungan estimasi biaya pakan (Rupiah).
   - Uji parsing format QR Pairing (`AQA-2026-0001|123456` dan format JSON).
5. Jalankan `flutter test` dan `flutter build apk --release` (atau `--debug` jika keystore release belum disiapkan, sekaligus berikan panduan singkat membuat `key.jks` untuk Play Store/distribusi APK). Perbaiki seluruh error build sampai kompilasi sukses 100%.
   Begitu aplikasi selesai dibangun dan diinstal di HP, alur pengujian nyata persis seperti pembeli aslinya: daftar akun baru $\rightarrow$ pilih Hubungkan Perangkat $\rightarrow$ masukkan AQA-2026-0001 dengan PIN 123456 $\rightarrow$ lalu jalankan jetson_agent.py di Jetson Nano (atau sementara di laptop yang terpasang webcam) untuk melihat status langsung berubah menjadi ONLINE, foto kamera muncul di HP, dan perintah lontar pakan dieksekusi secara real-time.

--------------------------------------------------------------------
Urutan Eksekusi di Antigravity:
1. Jalankan supabase_production_schema.sql dan SQL bucket pond-snapshots di proyek Supabase baru.2. Di Supabase Dashboard $\rightarrow$ Authentication $\rightarrow$ Providers $\rightarrow$ Email, matikan dulu Confirm email jika ingin pembeli bisa langsung masuk setelah daftar tanpa menunggu verifikasi email (bisa dinyalakan kembali nanti setelah memakai SMTP sendiri).
3. Buat proyek Flutter baru, letakkan README.md versi produksi di root folder.
4. Jalankan Prompt 1 sampai Prompt 7 secara berurutan di Antigravity mengikuti tabel model AI (mulai langsung dari Gemini 4 Carbon High).
5. Masukkan SUPABASE_URL dan SUPABASE_ANON_KEY ke lib/core/config/supabase_config.dart, build APK, lalu uji daftar akun dan klaim unit pertama (AQA-2026-0001 / PIN 123456).