# Edge Function: chatbot kesehatan

Endpoint menerima riwayat percakapan tentang gejala dan kesehatan, bukan formulir terstruktur. Ini bukan alat diagnosis, triase, atau resep dan belum siap untuk penggunaan klinis. Kontrak ini dipakai oleh layar chat Flutter. Versi aplikasi lama yang masih mengirim formulir dan membaca `summary` tidak kompatibel.

Klien harus menampilkan peringatan darurat yang deterministik dan tidak bergantung pada model atau keberhasilan endpoint: jika ada bahaya segera, hubungi layanan darurat setempat atau pergi ke IGD; untuk risiko bunuh diri atau menyakiti diri, hubungi juga orang tepercaya. Peringatan ini harus tetap tersedia saat permintaan gagal atau respons model tidak memadai. Tidak ada deteksi darurat deterministik di endpoint ini.

## Pengujian dan batas penggunaan

Uji UI secara lokal dengan respons mock dan data fiktif. [Ketentuan Gemini API](https://ai.google.dev/gemini-api/terms) membatasi penggunaan oleh orang di bawah 18 tahun dan pada aplikasi yang kemungkinan diakses mereka, serta melarang penggunaan untuk nasihat medis atau praktik klinis. Jangan kirim informasi sensitif, rahasia, atau pribadi melalui layanan gratis. Persetujuan dalam aplikasi tidak menggantikan ketentuan tersebut.

## Deployment

1. Jalankan `supabase/migrations/20261204000000_symptom_summary_rate_limit.sql` di Supabase SQL Editor sebagai pemilik database, atau terapkan lewat Supabase CLI. RPC harus ada sebelum fungsi diaktifkan; jika database/RPC tidak tersedia, permintaan ditolak.
2. Hubungkan CLI ke project Supabase yang tepat. Set secrets di Supabase: `FIREBASE_PROJECT_ID` (ID project Firebase persis), `GEMINI_API_KEY` (kunci server), dan `GEMINI_MODEL` (ID model Gemini yang benar-benar tersedia untuk kunci dan mendukung `generateContent` serta JSON output). Gunakan `supabase secrets set FIREBASE_PROJECT_ID=... GEMINI_API_KEY=... GEMINI_MODEL=...` dengan nilai Anda sendiri melalui saluran aman; hindari menyimpan secrets dalam repository atau riwayat shell bersama. Model tidak disediakan secara default.
3. Supabase biasanya menyediakan `SUPABASE_URL` dan `SUPABASE_SERVICE_ROLE_KEY` sebagai environment variables bawaan Edge Functions. Pastikan keduanya ada di runtime dan jangan pernah berikan service role key kepada klien.
4. Deploy dengan `supabase functions deploy symptom-summary --no-verify-jwt`. `supabase/config.toml` juga menonaktifkan verifikasi gateway untuk fungsi ini saja: gateway Supabase tidak dapat menggantikan validasi Firebase. Jangan deploy versi tanpa verifikasi JWT di kode. Fungsi memverifikasi signature RS256 terhadap Google Secure Token JWKS, `iss`, `aud`, `exp`, `iat`, `auth_time`, dan `sub`; hanya `sub` terverifikasi yang digunakan. Ini memverifikasi Firebase **ID token**, bukan custom token. Pencabutan token atau penonaktifan akun tidak diperiksa secara real time; ID token yang telah dicabut dapat berlaku sampai kedaluwarsa. Atur kontrol akun tambahan bila dibutuhkan.
5. Pastikan API Gemini aktif, jaringan keluar ke Google JWKS, Gemini, dan Supabase tersedia, lalu uji dengan ID token Firebase sah dan tidak sah. Konfigurasi deployment, secret, dan migrasi tidak diterapkan otomatis oleh perubahan repo ini.

## Kontrak

`POST /functions/v1/symptom-summary`, header `Authorization: Bearer <Firebase ID token>` dan `Content-Type: application/json`. Jika gateway proyek mengharuskan header `apikey`, gunakan publishable/anon key, bukan service role key. Endpoint tidak menyediakan CORS; akses browser lintas origin perlu kebijakan origin eksplisit sebelum digunakan.

```json
{"messages":[{"role":"user","content":"Saya sakit kepala sejak kemarin."},{"role":"assistant","content":"Apakah ada gejala lain?"},{"role":"user","content":"Saya juga mual."}]}
```

Body maksimal 16384 byte, hanya berisi `messages`: 1–12 pesan, masing-masing tepat dengan `role` dan `content`. Role harus bergantian mulai dari `user` dan berakhir dengan `user`; `content` harus berupa string tidak kosong, maksimal 1000 satuan kode UTF-16. Klien bertanggung jawab membatasi riwayat dengan mempertahankan urutan tersebut. Jangan sertakan UID atau data pribadi yang tidak diperlukan.

Respons sukses: `{"reply":"...","disclaimer":"..."}`. `reply` maksimal 1000 satuan kode UTF-16; disclaimer ditetapkan server. Gemini diminta menjawab topik kesehatan, termasuk kesehatan mental dan reproduksi, menolak topik lain, tidak memberikan diagnosis atau dosis maupun instruksi pengobatan, dan menyarankan bantuan darurat atau dukungan menyakiti diri bila relevan. Riwayat, termasuk pesan `assistant` yang dapat direkayasa klien, diperlakukan sebagai tidak tepercaya dalam prompt; ini tidak menjamin ketahanan terhadap prompt injection. Server membatasi respons upstream hingga 16 KiB dan teks JSON model hingga 2048 karakter. Penolakan provider yang terdeteksi (`promptFeedback.blockReason` atau finish reason keselamatan) dikembalikan sebagai jawaban penolakan normal dengan HTTP 200. Respons yang tidak selesai karena alasan lain (`finishReason` bukan `STOP`, termasuk terpotong) atau tidak sesuai format tetap ditolak sebagai error.

Kesalahan aman: 400 input, 401 autentikasi (termasuk JWKS tidak dapat dijangkau), 405 metode, 415 tipe konten, 429 limit, 502 penyedia/model, respons tidak selesai, atau format respons tidak valid, 503 konfigurasi atau rate limiter. Error tidak menyertakan body upstream. Validasi hanya memeriksa struktur dan ukuran, bukan keamanan atau kebenaran klinis. Prompt tidak menjamin model mematuhi batasan; keluaran dapat mengandung diagnosis, saran berbahaya, informasi salah, atau reassurance meskipun dilarang. Fitur ini **belum siap digunakan secara klinis**; perlu evaluasi keselamatan dan validasi klinis independen sebelum penggunaan nyata.

## Batas dan privasi

- Maksimal 10 permintaan per identitas terverifikasi per jendela satu jam yang dimulai dengan permintaan pertama. Update PostgreSQL atomik; bahkan input tidak valid setelah autentikasi menggunakan kuota. Batas fixed-window dapat mengizinkan burst di batas jendela; bukan batas global, per IP, atau perlindungan terhadap banyak akun. Gunakan kontrol gateway/WAF dan kuota penyedia untuk mengurangi penyalahgunaan dan biaya. Saat rate limiter gagal, permintaan ditolak.
- Tabel `private.symptom_summary_limits` menyimpan hash SHA-256 dari project ID dan Firebase UID, waktu jendela, dan jumlah saja; tidak ada data kesehatan. Hash ini pseudonim, bukan anonim, karena UID dapat ditebak atau dikorelasikan. Satu baris per identitas dipertahankan tanpa batas; operator harus menetapkan retensi dan menjadwalkan penghapusan baris lama, misalnya setelah kebijakan retensi disetujui. Menghapus baris aktif mengatur ulang kuotanya.
- Seluruh isi riwayat percakapan yang dikirim klien, termasuk pesan assistant, diteruskan ke API Gemini/Google dan dapat mengandung data kesehatan sensitif. Tinjau persetujuan, dasar hukum, lokasi pemrosesan, retensi dan kebijakan Google serta Supabase sebelum produksi; jangan kirim data yang tidak diperlukan. Kode tidak mencatat isi request, token, respons model, atau data kesehatan. Kode hanya mencatat status HTTP upstream, finish reason, dan nama error untuk diagnosis; pastikan juga konfigurasi log gateway, observabilitas, dan penyedia tidak merekam body atau Authorization. Hindari mencatat data kesehatan saat debugging.
- Kunci Gemini hanya berada di server; jangan taruh pada Flutter, repo, URL, atau log. Batasi dan rotasi kunci. Service role dapat melewati RLS dan harus tetap rahasia. RPC limit hanya diberikan ke `service_role`; tidak ada akses langsung ke tabel untuk `anon` atau `authenticated`.
