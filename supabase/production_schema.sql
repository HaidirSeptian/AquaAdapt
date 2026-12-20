-- ============================================================================
-- AQUAADAPT PRODUCTION SCHEMA (MULTI-TENANT COMMERCIAL IOT)
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- 1. PROFIL PEMBUDIDAYA
CREATE TABLE IF NOT EXISTS public.profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name TEXT NOT NULL DEFAULT '',
  farm_name TEXT NOT NULL DEFAULT '',
  phone TEXT DEFAULT '',
  location TEXT DEFAULT '',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Trigger otomatis buat profil saat pembudidaya daftar
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.profiles (id, full_name, farm_name)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'full_name', ''),
    COALESCE(NEW.raw_user_meta_data->>'farm_name', 'Tambak Saya')
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- 2. MASTER PERANGKAT & STATUS KOLAM (1 Baris = 1 Unit Fisik AquaAdapt)
CREATE TABLE IF NOT EXISTS public.devices (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  serial_number TEXT UNIQUE NOT NULL,          -- Tercetak di box alat, misal: AQA-2026-0001
  pairing_pin TEXT NOT NULL,                   -- PIN 6 digit untuk klaim oleh pembeli
  device_secret TEXT NOT NULL,                 -- Token rahasia ditanam di Jetson Nano
  owner_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  pond_name TEXT NOT NULL DEFAULT 'Kolam Utama',
  fish_type TEXT NOT NULL DEFAULT 'Lele',
  firmware_version TEXT NOT NULL DEFAULT 'v4.2.0-PROD',

  -- Status AI & Feeder Real-Time
  fish_condition TEXT NOT NULL DEFAULT 'STANDBY', -- 'FULL' | 'HUNGRY' | 'MONITORING' | 'STANDBY'
  feeder_status TEXT NOT NULL DEFAULT 'STANDBY',  -- 'STANDBY' | 'FEEDING' | 'MONITORING' | 'EMERGENCY_STOP'
  ai_decision TEXT NOT NULL DEFAULT 'Menunggu siklus pemberian pakan',
  ai_confidence NUMERIC(4,2) NOT NULL DEFAULT 0.00,
  pool_status TEXT NOT NULL DEFAULT 'MENUNGGU DATA',
  feed_density_pct INTEGER NOT NULL DEFAULT 0,

  -- Pengaturan & Kalibrasi per Alat
  ai_detection_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  dispense_duration_sec INTEGER NOT NULL DEFAULT 2 CHECK (dispense_duration_sec BETWEEN 1 AND 30),
  monitor_duration_sec INTEGER NOT NULL DEFAULT 15 CHECK (monitor_duration_sec BETWEEN 5 AND 120),
  pwm_intensity_pct INTEGER NOT NULL DEFAULT 80 CHECK (pwm_intensity_pct BETWEEN 20 AND 100),
  calibration_grams_per_sec NUMERIC(5,2) NOT NULL DEFAULT 37.50, -- 2 detik = 75 gram

  -- Manajemen Stok Wadah Pakan (Ember)
  hopper_capacity_grams INTEGER NOT NULL DEFAULT 10000, -- 10 kg
  hopper_remaining_grams INTEGER NOT NULL DEFAULT 10000,
  feed_price_per_kg INTEGER NOT NULL DEFAULT 14000,     -- Rupiah/kg untuk hitung biaya pakan

  -- Sumber Kamera Real
  stream_url TEXT DEFAULT '',           -- Opsional: URL MJPEG/HLS dari Jetson/Tunnel
  latest_snapshot_url TEXT DEFAULT '',  -- URL gambar hasil deteksi AI di Supabase Storage
  snapshot_updated_at TIMESTAMPTZ,

  -- Heartbeat nyata dari Jetson Nano
  last_heartbeat_at TIMESTAMPTZ,
  paired_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_devices_owner ON public.devices(owner_id);

-- 3. RIWAYAT PEMBERIAN PAKAN
CREATE TABLE IF NOT EXISTS public.feeding_logs (
  id BIGSERIAL PRIMARY KEY,
  device_id UUID NOT NULL REFERENCES public.devices(id) ON DELETE CASCADE,
  recorded_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  trigger_source TEXT NOT NULL DEFAULT 'SCHEDULE', -- 'SCHEDULE' | 'MANUAL' | 'REMOTE_AI'
  ai_decision TEXT NOT NULL,                       -- 'Hungry' | 'FULL'
  motor_status TEXT NOT NULL,                      -- 'ON' | 'OFF'
  feed_grams INTEGER NOT NULL DEFAULT 0,
  cycle_loops INTEGER NOT NULL DEFAULT 1,
  ai_accuracy NUMERIC(5,2) NOT NULL DEFAULT 0.00,
  summary_flow TEXT NOT NULL DEFAULT 'Hungry → Feeding → Full',
  snapshot_url TEXT DEFAULT ''
);

CREATE INDEX IF NOT EXISTS idx_feeding_logs_device_time ON public.feeding_logs(device_id, recorded_at DESC);

-- 4. PROTOKOL PENJADWALAN
CREATE TABLE IF NOT EXISTS public.feeding_schedules (
  id BIGSERIAL PRIMARY KEY,
  device_id UUID NOT NULL REFERENCES public.devices(id) ON DELETE CASCADE,
  protocol_code TEXT NOT NULL,
  schedule_time TEXT NOT NULL, -- 'HH:mm' WIB
  schedule_type TEXT NOT NULL, -- 'Interval Tetap' | 'Berbasis AI' | 'Perawatan Sistem'
  days_of_week TEXT[] NOT NULL DEFAULT ARRAY['SEN','SEL','RAB','KAM','JUM','SAB','MIN'],
  duration_sec INTEGER NOT NULL DEFAULT 2 CHECK (duration_sec BETWEEN 1 AND 30),
  status TEXT NOT NULL DEFAULT 'ONLINE', -- 'ONLINE' | 'SIAGA'
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_schedules_device ON public.feeding_schedules(device_id);

-- 5. TELEMETRI PERANGKAT KERAS
CREATE TABLE IF NOT EXISTS public.hardware_telemetry (
  device_id UUID PRIMARY KEY REFERENCES public.devices(id) ON DELETE CASCADE,
  cpu_temp NUMERIC(4,1) NOT NULL DEFAULT 0.0,
  gpu_temp NUMERIC(4,1) NOT NULL DEFAULT 0.0,
  ram_used_gb NUMERIC(3,1) NOT NULL DEFAULT 0.0,
  ram_total_gb NUMERIC(3,1) NOT NULL DEFAULT 4.0,
  camera_fps NUMERIC(4,1) NOT NULL DEFAULT 0.0,
  camera_resolution TEXT NOT NULL DEFAULT '1920x1080',
  camera_status TEXT NOT NULL DEFAULT 'OFFLINE',
  motor_voltage NUMERIC(4,1) NOT NULL DEFAULT 0.0,
  motor_rpm INTEGER NOT NULL DEFAULT 0,
  motor_load_pct INTEGER NOT NULL DEFAULT 0,
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 6. TERMINAL LOG KESEHATAN SISTEM
CREATE TABLE IF NOT EXISTS public.terminal_logs (
  id BIGSERIAL PRIMARY KEY,
  device_id UUID NOT NULL REFERENCES public.devices(id) ON DELETE CASCADE,
  level TEXT NOT NULL DEFAULT 'INFO', -- 'INFO' | 'PERINGATAN' | 'DARURAT'
  message TEXT NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_terminal_logs_device_time ON public.terminal_logs(device_id, created_at DESC);

-- 7. ANTREAN PERINTAH REMOTE (APP -> JETSON NANO)
CREATE TABLE IF NOT EXISTS public.device_commands (
  id BIGSERIAL PRIMARY KEY,
  device_id UUID NOT NULL REFERENCES public.devices(id) ON DELETE CASCADE,
  issued_by UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  command TEXT NOT NULL, -- 'START_AI_CYCLE' | 'MANUAL_FEED' | 'EMERGENCY_STOP' | 'RESET_EMERGENCY' | 'CALIBRATE_MOTOR' | 'SYNC_SCHEDULES'
  payload JSONB NOT NULL DEFAULT '{}'::jsonb,
  status TEXT NOT NULL DEFAULT 'PENDING', -- 'PENDING' | 'EXECUTED' | 'FAILED' | 'EXPIRED'
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  executed_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_commands_device_status ON public.device_commands(device_id, status, created_at ASC);

-- ============================================================================
-- ROW LEVEL SECURITY (STRICT MULTI-TENANT)
-- ============================================================================

ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.devices ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.feeding_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.feeding_schedules ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hardware_telemetry ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.terminal_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.device_commands ENABLE ROW LEVEL SECURITY;

-- Profiles: hanya bisa akses milik sendiri
CREATE POLICY "profiles_own_all" ON public.profiles
  FOR ALL TO authenticated
  USING (id = auth.uid())
  WITH CHECK (id = auth.uid());

-- Devices: hanya pemilik yang bisa lihat & ubah konfigurasinya
CREATE POLICY "devices_owner_select" ON public.devices
  FOR SELECT TO authenticated
  USING (owner_id = auth.uid());

CREATE POLICY "devices_owner_update" ON public.devices
  FOR UPDATE TO authenticated
  USING (owner_id = auth.uid())
  WITH CHECK (owner_id = auth.uid());

-- Feeding Logs: hanya pemilik device
CREATE POLICY "logs_owner_select" ON public.feeding_logs
  FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.devices d WHERE d.id = device_id AND d.owner_id = auth.uid()));

-- Feeding Schedules: pemilik bebas CRUD jadwal alatnya
CREATE POLICY "schedules_owner_all" ON public.feeding_schedules
  FOR ALL TO authenticated
  USING (EXISTS (SELECT 1 FROM public.devices d WHERE d.id = device_id AND d.owner_id = auth.uid()))
  WITH CHECK (EXISTS (SELECT 1 FROM public.devices d WHERE d.id = device_id AND d.owner_id = auth.uid()));

-- Hardware Telemetry: hanya pemilik
CREATE POLICY "telemetry_owner_select" ON public.hardware_telemetry
  FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.devices d WHERE d.id = device_id AND d.owner_id = auth.uid()));

-- Terminal Logs: pemilik bisa lihat & bersihkan log alatnya
CREATE POLICY "terminal_owner_select" ON public.terminal_logs
  FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.devices d WHERE d.id = device_id AND d.owner_id = auth.uid()));

CREATE POLICY "terminal_owner_delete" ON public.terminal_logs
  FOR DELETE TO authenticated
  USING (EXISTS (SELECT 1 FROM public.devices d WHERE d.id = device_id AND d.owner_id = auth.uid()));

-- Device Commands: pemilik bisa baca & kirim perintah ke alatnya
CREATE POLICY "commands_owner_select" ON public.device_commands
  FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.devices d WHERE d.id = device_id AND d.owner_id = auth.uid()));

CREATE POLICY "commands_owner_insert" ON public.device_commands
  FOR INSERT TO authenticated
  WITH CHECK (EXISTS (SELECT 1 FROM public.devices d WHERE d.id = device_id AND d.owner_id = auth.uid()));

-- ============================================================================
-- RPC UNTUK APLIKASI PEMBUDIDAYA (AUTHENTICATED)
-- ============================================================================

-- Klaim perangkat baru dengan Serial Number + PIN
CREATE OR REPLACE FUNCTION public.claim_device(
  p_serial TEXT,
  p_pin TEXT,
  p_pond_name TEXT,
  p_fish_type TEXT DEFAULT 'Lele'
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_device_id UUID;
  v_current_owner UUID;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Autentikasi diperlukan.';
  END IF;

  SELECT id, owner_id INTO v_device_id, v_current_owner
  FROM public.devices
  WHERE UPPER(serial_number) = UPPER(TRIM(p_serial))
    AND pairing_pin = TRIM(p_pin);

  IF v_device_id IS NULL THEN
    RAISE EXCEPTION 'Nomor Seri atau PIN perangkat tidak valid.';
  END IF;

  IF v_current_owner IS NOT NULL AND v_current_owner <> auth.uid() THEN
    RAISE EXCEPTION 'Perangkat ini sudah terdaftar pada akun pembudidaya lain.';
  END IF;

  UPDATE public.devices
  SET owner_id = auth.uid(),
      pond_name = COALESCE(NULLIF(TRIM(p_pond_name), ''), 'Kolam Utama'),
      fish_type = COALESCE(NULLIF(TRIM(p_fish_type), ''), 'Lele'),
      paired_at = NOW(),
      updated_at = NOW()
  WHERE id = v_device_id;

  -- Pastikan baris telemetri ada
  INSERT INTO public.hardware_telemetry (device_id)
  VALUES (v_device_id)
  ON CONFLICT (device_id) DO NOTHING;

  -- Buat 2 jadwal bawaan standar (07:00 & 17:00) jika perangkat baru pertama kali diklaim
  IF NOT EXISTS (SELECT 1 FROM public.feeding_schedules WHERE device_id = v_device_id) THEN
    INSERT INTO public.feeding_schedules (device_id, protocol_code, schedule_time, schedule_type, duration_sec, status, is_active)
    VALUES
      (v_device_id, '#A-0700', '07:00', 'Berbasis AI', 2, 'ONLINE', TRUE),
      (v_device_id, '#A-1700', '17:00', 'Berbasis AI', 2, 'ONLINE', TRUE);
  END IF;

  INSERT INTO public.terminal_logs (device_id, level, message)
  VALUES (v_device_id, 'INFO', 'Perangkat berhasil ditautkan ke akun pembudidaya.');

  RETURN v_device_id;
END;
$$;

-- Lepas tautan perangkat (jika alat dijual kembali / pindah akun)
CREATE OR REPLACE FUNCTION public.unpair_device(p_device_id UUID)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  UPDATE public.devices
  SET owner_id = NULL,
      paired_at = NULL,
      updated_at = NOW()
  WHERE id = p_device_id AND owner_id = auth.uid();

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Perangkat tidak ditemukan atau bukan milik Anda.';
  END IF;
END;
$$;

-- Isi ulang stok ember pakan
CREATE OR REPLACE FUNCTION public.refill_hopper(p_device_id UUID, p_grams INTEGER)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  UPDATE public.devices
  SET hopper_remaining_grams = LEAST(hopper_capacity_grams, GREATEST(0, p_grams)),
      updated_at = NOW()
  WHERE id = p_device_id AND owner_id = auth.uid();

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Akses ditolak.';
  END IF;

  INSERT INTO public.terminal_logs (device_id, level, message)
  VALUES (p_device_id, 'INFO', format('Stok ember pakan diperbarui menjadi %s gram.', p_grams));
END;
$$;

-- ============================================================================
-- RPC UNTUK JETSON NANO (AUTENTIKASI VIA SERIAL + DEVICE_SECRET)
-- ============================================================================

-- 1. Jetson kirim Heartbeat, Status AI, Telemetri & Snapshot URL
CREATE OR REPLACE FUNCTION public.iot_push_state(
  p_serial TEXT,
  p_secret TEXT,
  p_fish_condition TEXT,
  p_feeder_status TEXT,
  p_ai_decision TEXT,
  p_ai_confidence NUMERIC,
  p_pool_status TEXT,
  p_feed_density_pct INTEGER,
  p_cpu_temp NUMERIC,
  p_gpu_temp NUMERIC,
  p_ram_used_gb NUMERIC,
  p_camera_fps NUMERIC,
  p_camera_status TEXT,
  p_motor_voltage NUMERIC,
  p_motor_rpm INTEGER,
  p_motor_load_pct INTEGER,
  p_snapshot_url TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_dev public.devices%ROWTYPE;
BEGIN
  SELECT * INTO v_dev FROM public.devices
  WHERE serial_number = p_serial AND device_secret = p_secret;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Kredensial perangkat tidak valid.';
  END IF;

  UPDATE public.devices
  SET fish_condition = p_fish_condition,
      feeder_status = p_feeder_status,
      ai_decision = p_ai_decision,
      ai_confidence = p_ai_confidence,
      pool_status = p_pool_status,
      feed_density_pct = p_feed_density_pct,
      latest_snapshot_url = COALESCE(p_snapshot_url, latest_snapshot_url),
      snapshot_updated_at = CASE WHEN p_snapshot_url IS NOT NULL THEN NOW() ELSE snapshot_updated_at END,
      last_heartbeat_at = NOW(),
      updated_at = NOW()
  WHERE id = v_dev.id;

  INSERT INTO public.hardware_telemetry (
    device_id, cpu_temp, gpu_temp, ram_used_gb, camera_fps,
    camera_status, motor_voltage, motor_rpm, motor_load_pct, updated_at
  ) VALUES (
    v_dev.id, p_cpu_temp, p_gpu_temp, p_ram_used_gb, p_camera_fps,
    p_camera_status, p_motor_voltage, p_motor_rpm, p_motor_load_pct, NOW()
  )
  ON CONFLICT (device_id) DO UPDATE SET
    cpu_temp = EXCLUDED.cpu_temp,
    gpu_temp = EXCLUDED.gpu_temp,
    ram_used_gb = EXCLUDED.ram_used_gb,
    camera_fps = EXCLUDED.camera_fps,
    camera_status = EXCLUDED.camera_status,
    motor_voltage = EXCLUDED.motor_voltage,
    motor_rpm = EXCLUDED.motor_rpm,
    motor_load_pct = EXCLUDED.motor_load_pct,
    updated_at = NOW();

  -- Kembalikan konfigurasi terbaru ke Jetson Nano
  RETURN jsonb_build_object(
    'device_id', v_dev.id,
    'ai_detection_enabled', v_dev.ai_detection_enabled,
    'dispense_duration_sec', v_dev.dispense_duration_sec,
    'monitor_duration_sec', v_dev.monitor_duration_sec,
    'pwm_intensity_pct', v_dev.pwm_intensity_pct,
    'calibration_grams_per_sec', v_dev.calibration_grams_per_sec
  );
END;
$$;

-- 2. Jetson lapor selesai 1 siklus pakan (otomatis kurangi stok ember)
CREATE OR REPLACE FUNCTION public.iot_report_feeding(
  p_serial TEXT,
  p_secret TEXT,
  p_trigger_source TEXT,
  p_ai_decision TEXT,
  p_motor_status TEXT,
  p_feed_grams INTEGER,
  p_cycle_loops INTEGER,
  p_ai_accuracy NUMERIC,
  p_summary_flow TEXT,
  p_snapshot_url TEXT DEFAULT ''
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_device_id UUID;
BEGIN
  SELECT id INTO v_device_id FROM public.devices
  WHERE serial_number = p_serial AND device_secret = p_secret;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Kredensial perangkat tidak valid.';
  END IF;

  INSERT INTO public.feeding_logs (
    device_id, trigger_source, ai_decision, motor_status,
    feed_grams, cycle_loops, ai_accuracy, summary_flow, snapshot_url
  ) VALUES (
    v_device_id, p_trigger_source, p_ai_decision, p_motor_status,
    p_feed_grams, p_cycle_loops, p_ai_accuracy, p_summary_flow, p_snapshot_url
  );

  UPDATE public.devices
  SET hopper_remaining_grams = GREATEST(0, hopper_remaining_grams - p_feed_grams),
      updated_at = NOW()
  WHERE id = v_device_id;
END;
$$;

-- 3. Jetson ambil perintah PENDING + jadwal aktif
CREATE OR REPLACE FUNCTION public.iot_poll_commands_and_schedules(
  p_serial TEXT,
  p_secret TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_device_id UUID;
  v_cmds JSONB;
  v_scheds JSONB;
BEGIN
  SELECT id INTO v_device_id FROM public.devices
  WHERE serial_number = p_serial AND device_secret = p_secret;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Kredensial perangkat tidak valid.';
  END IF;

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id', id, 'command', command, 'payload', payload, 'created_at', created_at
  ) ORDER BY created_at ASC), '[]'::jsonb)
  INTO v_cmds
  FROM public.device_commands
  WHERE device_id = v_device_id AND status = 'PENDING';

  SELECT COALESCE(jsonb_agg(jsonb_build_object(
    'id', id, 'protocol_code', protocol_code, 'schedule_time', schedule_time,
    'schedule_type', schedule_type, 'days_of_week', days_of_week,
    'duration_sec', duration_sec, 'is_active', is_active
  )), '[]'::jsonb)
  INTO v_scheds
  FROM public.feeding_schedules
  WHERE device_id = v_device_id AND is_active = TRUE;

  RETURN jsonb_build_object('commands', v_cmds, 'schedules', v_scheds);
END;
$$;

-- 4. Jetson tandai perintah selesai + tulis terminal log
CREATE OR REPLACE FUNCTION public.iot_ack_command(
  p_serial TEXT,
  p_secret TEXT,
  p_command_id BIGINT,
  p_status TEXT,
  p_log_level TEXT DEFAULT 'INFO',
  p_log_message TEXT DEFAULT NULL
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_device_id UUID;
BEGIN
  SELECT id INTO v_device_id FROM public.devices
  WHERE serial_number = p_serial AND device_secret = p_secret;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Kredensial perangkat tidak valid.';
  END IF;

  UPDATE public.device_commands
  SET status = p_status, executed_at = NOW()
  WHERE id = p_command_id AND device_id = v_device_id;

  IF p_log_message IS NOT NULL THEN
    INSERT INTO public.terminal_logs (device_id, level, message)
    VALUES (v_device_id, p_log_level, p_log_message);
  END IF;
END;
$$;

-- 5. Jetson kirim terminal log mandiri
CREATE OR REPLACE FUNCTION public.iot_push_log(
  p_serial TEXT,
  p_secret TEXT,
  p_level TEXT,
  p_message TEXT
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_device_id UUID;
BEGIN
  SELECT id INTO v_device_id FROM public.devices
  WHERE serial_number = p_serial AND device_secret = p_secret;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Kredensial perangkat tidak valid.';
  END IF;

  INSERT INTO public.terminal_logs (device_id, level, message)
  VALUES (v_device_id, p_level, p_message);
END;
$$;

-- Izinkan eksekusi fungsi secara eksplisit (cegah 403 / permission denied)
GRANT EXECUTE ON FUNCTION public.claim_device(TEXT, TEXT, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.unpair_device(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.refill_hopper(UUID, INTEGER) TO authenticated;

GRANT EXECUTE ON FUNCTION public.iot_push_state(TEXT, TEXT, TEXT, TEXT, TEXT, NUMERIC, TEXT, INTEGER, NUMERIC, NUMERIC, NUMERIC, NUMERIC, TEXT, NUMERIC, INTEGER, INTEGER, TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.iot_report_feeding(TEXT, TEXT, TEXT, TEXT, TEXT, INTEGER, INTEGER, NUMERIC, TEXT, TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.iot_poll_commands_and_schedules(TEXT, TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.iot_ack_command(TEXT, TEXT, BIGINT, TEXT, TEXT, TEXT) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.iot_push_log(TEXT, TEXT, TEXT, TEXT) TO anon, authenticated;

-- Aktifkan Realtime Streaming
ALTER PUBLICATION supabase_realtime ADD TABLE
  public.devices,
  public.feeding_logs,
  public.feeding_schedules,
  public.hardware_telemetry,
  public.terminal_logs,
  public.device_commands;

-- ============================================================================
-- PROVISIONING PABRIK (CONTOH 1 UNIT FISIK PERTAMA YANG SIAP DIKLAIM PEMBELI)
-- Setiap kali kamu merakit 1 unit alat baru untuk dijual, insert 1 baris di sini.
-- ============================================================================
INSERT INTO public.devices (serial_number, pairing_pin, device_secret)
VALUES ('AQA-2026-0001', '123456', 'SECRET_GANTI_UNTUK_UNIT_0001')
ON CONFLICT (serial_number) DO NOTHING;