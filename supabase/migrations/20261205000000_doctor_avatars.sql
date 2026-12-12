-- =============================================================================
-- Foto profil dokter
--
-- Bucket terpisah dari `patient-avatars`. Dokter menulis ke path
-- `<Firebase UID>/avatar`; seluruh pengguna terautentikasi boleh MEMBACA agar
-- pasien dapat melihat foto dokter pada layar konsultasi.
--
-- Firebase token tanpa custom claim dijalankan sebagai role `anon`, jadi
-- policy berlaku untuk `anon` dan `authenticated`; batas tulis tetap dijaga
-- dengan mencocokkan nama objek ke `auth.jwt() ->> 'sub'`.
-- =============================================================================

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('doctor-avatars', 'doctor-avatars', false, 5242880, array['image/jpeg', 'image/png'])
on conflict (id) do update
  set file_size_limit = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- Baca: semua pengguna (pasien perlu melihat foto dokter).
drop policy if exists "Read doctor avatars" on storage.objects;
create policy "Read doctor avatars" on storage.objects
for select to anon, authenticated
using (bucket_id = 'doctor-avatars');

-- Tulis: hanya untuk path milik sendiri.
drop policy if exists "Insert own doctor avatar" on storage.objects;
create policy "Insert own doctor avatar" on storage.objects
for insert to anon, authenticated
with check (
  bucket_id = 'doctor-avatars'
  and name = (auth.jwt() ->> 'sub') || '/avatar'
);

drop policy if exists "Replace own doctor avatar" on storage.objects;
create policy "Replace own doctor avatar" on storage.objects
for update to anon, authenticated
using (
  bucket_id = 'doctor-avatars'
  and name = (auth.jwt() ->> 'sub') || '/avatar'
)
with check (
  bucket_id = 'doctor-avatars'
  and name = (auth.jwt() ->> 'sub') || '/avatar'
);

drop policy if exists "Delete own doctor avatar" on storage.objects;
create policy "Delete own doctor avatar" on storage.objects
for delete to anon, authenticated
using (
  bucket_id = 'doctor-avatars'
  and name = (auth.jwt() ->> 'sub') || '/avatar'
);
