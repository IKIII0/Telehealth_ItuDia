# Animasi MediBot

Dashboard dan Cek Gejala menggunakan `AIMascot`. Maskot vektor Flutter langsung tersedia tanpa aset tambahan. Maskot menyapa dan berkedip, bereaksi saat pengguna mengetik, menunggu jawaban, menampilkan balasan, atau ketika permintaan gagal. Gerak mulut ketika balasan muncul hanya animasi visual, bukan audio. Jika pengurangan gerak aktif, Flutter menampilkan pose statis.

## Sumber Rive sudah tersedia

`design/medibot/scene.rml` berisi artboard `MediBot`, ilustrasi vektor (tidak membutuhkan JPG), delapan timeline, dan `MascotStateMachine` dengan input **Number** `state`. Gunakan [Rive CLI](https://rive.app/docs/cli/getting-started) untuk membuka pratinjau; tidak perlu membuat ulang animasi di editor:

```sh
rive design/medibot --verify
rive design/medibot --screenshot
```

## Memasang ekspor Rive

1. Jika akunmu bisa menggunakan Rive CLI, autentikasi sendiri melalui browser dengan `rive login`. Jangan bagikan kata sandi atau token.
2. Jalankan `rive design/medibot --publish` untuk mengekspor file runtime lokal, bukan memublikasikan halaman web. Periksa ketentuan paket jika ekspor memakai kuota atau watermark.
3. Pindahkan `design/medibot/build/medibot.riv` ke `assets/animations/medibot.riv`.
4. Tambahkan `- assets/animations/medibot.riv` ke daftar `flutter.assets` di `pubspec.yaml`. Jalankan `flutter pub get`, lalu restart aplikasi. Jangan daftarkan path tersebut sebelum file ada. Uji ekspornya di Flutter (`rive: 0.13.20`) karena pratinjau CLI menggunakan runtime berbeda.

| State | Nilai | Pemicu saat ini |
| --- | ---: | --- |
| Idle | 0 | Gerakan kecil berkala dengan jeda saat tidak ada aktivitas |
| Greeting | 1 | Membuka pintasan atau percakapan baru |
| Listening | 2 | Mengetik pesan, bukan merekam mikrofon |
| Thinking | 3 | Menunggu balasan |
| Speaking | 4 | Balasan teks muncul |
| Empathy | 5 | Tersedia di controller, belum dipicu oleh chat |
| Success | 6 | Tersedia di controller, belum dipicu oleh chat |
| Error | 7 | Pengiriman atau validasi gagal |

Jika file Rive tidak terdaftar, tidak bisa dibaca, atau state machine/input tidak cocok, maskot vektor tetap tampil. Semua instance `AIMascot` memiliki gerakan idle singkat berkala dengan jeda; avatar pada balasan terbaru juga mengikuti state aktif. State listening dan thinking bergerak berulang hanya selama state tersebut aktif, lalu berhenti saat state berubah. Gerakan dihentikan jika pengurangan gerak aktif. Uji perubahan state dan tampilan dengan respons mock; tidak perlu API key atau data pasien. Animasi ini tidak mengubah pengaturan atau mengaktifkan layanan AI.
