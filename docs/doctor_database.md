# Database role Dokter (Supabase)

| Bagian | Lokasi |
|---|---|
| Skema + RLS + RPC | `supabase/09_doctor_module.sql` |
| Jembatan dokter ↔ pasien | `supabase/11_doctor_patient_bridge.sql` |
| Satu konsultasi aktif per pasien | `supabase/12_single_active_consultation.sql` |
| Seed demo (opsional) | `supabase/10_doctor_demo_seed.sql` |

Modul ini **menambah** skema; tabel dan kode lama tidak diubah alurnya.
Sisi dokter di Flutter sudah tersambung ke tabel ini (lihat bagian 9); bila
Supabase tidak dikonfigurasi, aplikasi otomatis memakai data simulasi.

## 1. Urutan menjalankan

Di Supabase SQL Editor:

1. `01_medication_doctor_chat.sql`
2. `02_profiles_auth_sync.sql`
3. `03_hospital_admin_rbac.sql`
4. `06_firebase_anon_compat.sql` (bila request Firebase berjalan sebagai `anon`)
5. **`09_doctor_module.sql`**
6. **`11_doctor_patient_bridge.sql`**
7. **`12_single_active_consultation.sql`**
8. `10_doctor_demo_seed.sql`: ganti `GANTI_DENGAN_FIREBASE_UID_DOKTER` dulu.

Prasyarat Firebase Third-Party Auth sama dengan modul admin
(lihat header `03_hospital_admin_rbac.sql`). Panggil RPC dokter lewat
`SupabaseConfig.firebaseAuthClient`, bukan `SupabaseConfig.client`, karena
semua fungsi membaca Firebase UID dari JWT.

## 2. Yang sudah ada vs yang ditambahkan

| Kebutuhan dokter | Status sebelum file 09 | Setelah file 09 |
|---|---|---|
| Akun & role | `profiles`, `user_roles` | tetap |
| Profil dokter (STR, RS, bio, jadwal) | `doctor_profiles` | + `hospital_id`, preferensi, `daily_quota` |
| Direktori dokter untuk pasien | `doctors` | tetap |
| Permintaan & sesi konsultasi | **belum ada** (simulasi) | `consultation_sessions` |
| Chat dalam sesi | **belum ada** (simulasi) | `consultation_messages` |
| Catatan dokter (diagnosis, catatan) | **belum ada** | kolom di `consultation_sessions` |
| Rekam vital pasien | **belum ada** | `patient_vital_records` |
| Resep ke admin | `prescriptions` + `prescription_items`, **tapi dokter tidak bisa menulis/membaca** (RLS hanya admin) | RPC + policy baca |
| Riwayat obat & kunjungan pasien | **belum ada** | RPC |
| Preferensi dokter | hanya state lokal | kolom `doctor_profiles` |

### Diagram relasi

```mermaid
erDiagram
  profiles ||--o| doctor_profiles : "user_id"
  hospitals ||--o{ doctor_profiles : "hospital_id"
  doctor_profiles ||--o{ consultation_sessions : "doctor_user_id"
  consultation_sessions ||--o{ consultation_messages : "session_id"
  consultation_sessions ||--o| prescriptions : "consultation_session_id"
  prescriptions ||--|{ prescription_items : "prescription_id"
  hospital_patients ||--o{ prescriptions : "hospital_patient_id"
  hospitals ||--o{ hospital_patients : "hospital_id"
  profiles ||--o{ patient_vital_records : "patient_user_id"
```

Relasi berbasis Firebase UID (`doctor_user_id`, `patient_user_id`) sengaja tanpa
foreign key, mengikuti konvensi file 03. Penulisan `profiles` bisa gagal atau
tertunda saat registrasi, dan FK akan ikut menggagalkan pembuatan sesi.

## 3. Alur resep dokter ke admin

```mermaid
sequenceDiagram
  participant D as Dokter (app)
  participant DB as Supabase
  participant A as Admin RS (web)
  D->>DB: rpc doctor_submit_prescription(session, items, note)
  DB->>DB: upsert hospital_patients (RS dokter)
  DB->>DB: insert prescriptions = pending_verification
  A->>DB: lihat Verifikasi Obat (kode admin tidak berubah)
  alt butuh klarifikasi
    A->>DB: hospital_request_clarification
    D->>DB: rpc doctor_respond_prescription_clarification
    DB-->>A: kembali pending_verification
  else lolos
    A->>DB: hospital_verify_prescription
    DB-->>D: status verified, muncul di Riwayat Obat pasien
  end
```

Resep otomatis diarahkan ke RS dokter (`doctor_profiles.hospital_id`). Kolom ini
terisi sendiri bila nama RS saat registrasi sama persis dengan `hospitals.name`
(tanpa beda huruf besar/kecil). Bila tidak cocok, RPC menolak dengan pesan jelas
dan admin perlu mengisi `hospital_id` secara manual.

## 4. Daftar RPC

| RPC | Kegunaan | Padanan Dart |
|---|---|---|
| `doctor_respond_consultation(session, accept, scheduled_at?, reason?)` | Terima/tolak permintaan | `_acceptRequest` / `_rejectRequest` |
| `doctor_start_consultation(session)` | scheduled → ongoing | `startSession` |
| `doctor_save_consultation_notes(session, diagnosis, notes, follow_up?, complete?)` | Simpan catatan, opsional selesaikan sesi | `saveSessionNotes` |
| `doctor_submit_prescription(session, items, note?)` | Serahkan resep ke admin | (belum ada di kode) |
| `doctor_respond_prescription_clarification(rx, response, items?)` | Jawab klarifikasi admin | (belum ada) |
| `doctor_cancel_prescription(rx)` | Batalkan resep belum terverifikasi | (belum ada) |
| `doctor_dashboard_summary()` | Angka kartu dashboard | statistik hard-coded |
| `doctor_patient_consultation_history(patient, exclude_session?)` | Tab Kunjungan | `getConsultationHistory` |
| `doctor_patient_medications(patient)` | Tab Riwayat Obat | `getMedicationRecords` |

`items` pada resep menerima dua bentuk:

```json
["Amlodipine 10 mg 1x sehari"]
```

(bentuk yang dihasilkan tab Catatan Dokter sekarang), atau objek terstruktur:

```json
[{"medication_name":"Amlodipine","dose":"10 mg","frequency_per_day":1,
  "duration_days":30,"special_instructions":"Pagi hari"}]
```

Contoh pemanggilan (supabase_flutter):

```dart
final db = SupabaseConfig.firebaseAuthClient!;

// Tulis catatan dan selesaikan sesi
await db.rpc('doctor_save_consultation_notes', params: {
  'p_session_id': sessionId,
  'p_diagnosis': diagnosis,
  'p_notes': notes,
  'p_complete': true,
});

// Serahkan resep
await db.rpc('doctor_submit_prescription', params: {
  'p_session_id': sessionId,
  'p_items': medications, // List<String> atau List<Map>
  'p_note': notes,
});

// Daftar permintaan masuk (RLS membatasi ke dokter ini)
final requests = await db
    .from('consultation_sessions')
    .select()
    .eq('status', 'requested')
    .order('requested_at');
```

## 5. Pemetaan nilai Dart ke database

| Dart | Database |
|---|---|
| `ConsultationStatus.ongoing/completed/cancelled/scheduled` | `ongoing/completed/cancelled/scheduled` |
| Permintaan dashboard (pending/accepted/rejected) | `requested` / `scheduled` / `rejected` |
| `Chat Dokter` / `Chat Online` / `Video Call` | `consultation_type`: `chat` / `chat` / `video` |
| `Rutin` / `Prioritas Sedang` / `Prioritas Tinggi` | `priority`: `routine` / `medium` / `high` |
| `Laki-laki` / `Perempuan` | `patient_gender`: `male` / `female` |
| `scheduledTime` ("Hari ini, 09:30 WIB") | format dari `scheduled_at` (zona Asia/Jakarta) |
| `ConsultationMessage.fromDoctor` | `sender_role` = `doctor` / `patient` |
| `Tekanan Darah` / `Gula Darah` / `Berat Badan` / `Detak Jantung` / `Suhu Tubuh` | `metric`: `blood_pressure` / `blood_sugar` / `weight` / `heart_rate` / `body_temperature` |
| `Normal` / `Perhatian` / `Kritis` | `status`: `normal` / `warning` / `critical` |
| `_isOnline`, `_acceptingConsultations` | `doctor_profiles.accepting_consultations` (satu konsep) |
| `_notifNewPatient`, `_notifChatMessage`, `_autoSummarize` | `notify_new_request`, `notify_chat_message`, `auto_summarize` |
| Kuota "8 / 12 pasien" | `daily_quota` dan `queue_filled` di `doctor_dashboard_summary()` |

## 6. Aturan akses (RLS)

- **Sesi:** dokter dan pasien peserta boleh membaca. Pasien boleh membuat
  permintaan baru (`status = requested`). Tidak ada update atau delete langsung;
  semua perubahan status lewat RPC, jadi alur tidak bisa dilompati.
- **Chat:** hanya peserta sesi, dan pesan hanya bisa dikirim saat `ongoing`.
- **Vital:** pasien mengelola miliknya; dokter hanya membaca pasien yang
  sedang/pernah ia tangani (`app.doctor_has_patient`).
- **Resep:** dokter hanya **membaca** resep miliknya. Menulis lewat RPC.
  Policy admin dari file 03 tidak berubah.
- Riwayat obat dan kunjungan lintas dokter hanya dibuka lewat RPC yang
  memeriksa dokter benar-benar punya sesi dengan pasien tsb.

## 7. Temuan saat membaca kode (perlu keputusan Anda)

1. **Registrasi dokter tidak mengisi `user_roles`** (`AuthService` hanya menulis
   `profiles` dan `doctor_profiles`). Trigger di file 09 menyinkronkannya,
   termasuk backfill dokter yang sudah ada.
2. **Resep butuh `hospital_patients`**, padahal tabel itu untuk pasien pasca rawat
   inap. `doctor_submit_prescription` membuat barisnya otomatis dan tidak menimpa
   diagnosis atau dokter penanggung jawab yang sudah dikelola admin. Efeknya,
   pasien dari telekonsultasi ikut tampil di Pemantauan Pasien admin.
3. **Daftar obat di tab Catatan Dokter tidak otomatis terkirim.**
   `saveSessionNotes` menyimpan diagnosis dan catatan, sedangkan obat dikirim
   terpisah lewat tombol **Serahkan Resep ke Admin** → RPC
   `doctor_submit_prescription`.
4. **Obat di tab Catatan Dokter hanya teks bebas**, padahal admin butuh dosis,
   frekuensi, dan durasi. Teks bebas diterima (admin melengkapi saat verifikasi).
   Saran: ubah input menjadi terstruktur dan manfaatkan `medicines_catalog`.
5. **Ada dua sistem chat terpisah.** `chat_messages` (sudut pandang pasien,
   `is_me`) tidak terhubung ke `consultation_messages`. Pasien dan dokter belum
   berbagi satu percakapan; layar chat pasien perlu dipindah ke
   `consultation_messages` saat integrasi.
6. **Alur pasien membuat sesi.** `ConsultationCheckoutPage` kini membuat baris
   `consultation_sessions` (status `requested`) bila Supabase aktif. Dokter
   dipetakan lewat `doctor_profiles.directory_doctor_id` = `doctors.id`. Bila
   dokter belum ditautkan ke akun Firebase-nya, permintaan ditolak dan
   pengguna diberi tahu. Tanpa Supabase, alur lama (percakapan simulasi) tetap dipakai.
7. **Resep terverifikasi tidak membuat pengingat obat pasien.** `hospital_verify_prescription`
   hanya mengubah status; tabel `medications` tidak terisi. Di luar lingkup
   modul dokter, tetapi memutus alur dokter → admin → pasien.
8. **Tidak ada tabel ulasan dokter.** Rating "4.9 ★" di dashboard hard-coded dan
   `doctors.rating` statis.
9. **Jurnal kesehatan pasien belum ada di database.** `patient_vital_records`
   disiapkan agar jurnal nantinya menulis ke tabel yang sama dan dokter bisa membacanya.
10. **Policy `doctor_profiles` masih terbuka untuk demo** (file 02). Blok
    pengetatan sudah disiapkan (dikomentari) di akhir file 09.
11. **Verifikasi kredensial belum menjadi syarat resep.** Pengecekan
    `doctor_profiles.verified` sudah ada di `doctor_submit_prescription`
    (dikomentari). Aktifkan setelah admin punya alur verifikasi dokter.

## 8. Catatan teknis

- Zona waktu perhitungan "hari ini" pada dashboard adalah `Asia/Jakarta`.
- `daily_quota` bersifat informasi; penerimaan permintaan tidak diblokir saat kuota penuh.
- Realtime aktif untuk `consultation_sessions` dan `consultation_messages`
  (permintaan baru dan chat langsung masuk).
- SQL belum dijalankan terhadap database nyata (tidak ada Postgres di lingkungan
  penulisan). Jalankan di proyek Supabase uji dulu, lalu cek bagian "Verifikasi
  cepat" di akhir file 09.

## 9. Integrasi Flutter

`ConsultationRepository` (`lib/data/repositories/consultation_repository.dart`)
memilih sumber data otomatis:

- **Supabase aktif** (`SupabaseConfig.firebaseAuthClient` tersedia) → memakai
  tabel `consultation_sessions`, `consultation_messages`, `patient_vital_records`,
  view `patient_latest_vitals`, dan RPC dokter.
- **Tanpa Supabase** → data simulasi lokal (dipakai tes dan mode demo).

| Fitur UI | Sumber data setelah integrasi |
|---|---|
| Dashboard dokter: permintaan konsultasi | `consultation_sessions` status `requested` + `doctor_dashboard_summary()` |
| Dashboard dokter: sesi hari ini, antrean, selesai | `doctor_dashboard_summary()` |
| Tombol Terima/Tolak permintaan | RPC `doctor_respond_consultation` |
| Daftar konsultasi (chip filter) | `consultation_sessions` |
| Halaman sesi: banner pasien, tab | `consultation_sessions` |
| Chat dalam sesi | `consultation_messages` |
| Mulai sesi / Selesai Sesi | RPC `doctor_start_consultation`, `doctor_save_consultation_notes` |
| Tab Riwayat Medis | `patient_vital_records`, `patient_latest_vitals` |
| Tab Riwayat Obat | RPC `doctor_patient_medications` |
| Tab Kunjungan | RPC `doctor_patient_consultation_history` |
| Tab Catatan Dokter + Serahkan Resep | RPC `doctor_save_consultation_notes`, `doctor_submit_prescription` |
| Checkout pasien (permintaan baru) | insert `consultation_sessions` status `requested` |
| Daftar "Konsultasi Saya" pasien | `consultation_sessions` (RLS peserta) |
| Chat pasien–dokter dalam sesi | `consultation_messages` (halaman baru) |
| Tab Chat pasien | `consultation_sessions` + `consultation_messages` |
| Pasien membatalkan permintaan | update status `cancelled` (policy 11) |
| Jurnal Kesehatan pasien | insert/update `patient_vital_records` |
| Profil Dokter (kredensial, jadwal, preferensi) | `doctor_profiles` + `profiles` (nama, telepon) |

### Prasyarat data agar "pasien asli" muncul

1. Akun pasien login melalui Firebase (tabel `profiles` terisi).
2. Akun dokter memiliki baris `doctor_profiles` (dibuat saat registrasi dokter)
   dan `user_roles` role `doctor` (dibuat otomatis oleh trigger file 09).
3. Agar pasien bisa memilih dokter dari direktori, isi
   `doctor_profiles.directory_doctor_id` dengan id pada tabel `doctors`:

   ```sql
   update public.doctor_profiles
   set directory_doctor_id = 'doc1'
   where user_id = '<FIREBASE_UID_DOKTER>';
   ```

4. Pastikan `doctor_profiles.hospital_id` terisi (otomatis bila nama RS pada
   profil sama dengan `hospitals.name`) agar resep bisa diarahkan ke admin RS.

### Satu konsultasi aktif per pasien

- Database: trigger `consultation_sessions_single_active` menolak sesi kedua
  selama masih ada sesi `requested`, `scheduled`, atau `ongoing`, dan unique
  index parsial menjadi pengaman terakhir.
- Aplikasi: checkout memeriksa sesi aktif sebelum membuat permintaan dan
  menawarkan tombol **Lihat Konsultasi**. `createRequest` juga menolak permintaan
  kedua dengan pesan jelas.
- Pasien dapat membatalkan konsultasi selama belum dimulai (`requested` atau
  `scheduled`), sehingga tidak terkunci bila dokter belum memulai sesi.

### Yang masih memakai data lokal / belum utuh

- **Profil Dokter** sudah membaca dan menyimpan ke `doctor_profiles` serta
  `profiles` (nama, telepon). Bila database tidak tersedia, perubahan tetap
  disimpan di state lokal dengan pesan "tersimpan lokal".
- **Chat pasien–dokter sudah satu jalur.** Tab Chat pasien menampilkan sesi
  konsultasi dari `consultation_sessions` dan chat memakai
  `consultation_messages`; balasan dokter muncul lewat polling 10 detik.
  Tabel lama `conversations` / `chat_messages` hanya dipakai sebagai mode
  simulasi (tanpa Supabase) dan untuk percakapan keluarga.
- **Anggota keluarga** pada checkout masih data contoh di UI; yang tersimpan
  hanya nama dan relasi pada sesi.
- **Obat dari resep terverifikasi** belum otomatis muncul sebagai pengingat obat
  pasien (perlu RPC/policy tambahan di sisi admin).
- **Rating & ulasan dokter** belum memiliki tabel.
- **Verifikasi kredensial** belum menjadi syarat untuk menulis resep
  (pengecekan sudah disiapkan dan dikomentari di file 09).
