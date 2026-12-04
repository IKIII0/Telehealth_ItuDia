-- =============================================================================
-- Telehealth — Backfill profil akun pasien rumah sakit
--
-- Masalah: sebagian pasien sudah ada di hospital_patients dan punya resep,
-- tetapi belum punya baris di public.profiles. Akibatnya insert ke
-- patient_notifications gagal karena FK patient_uid -> profiles(id).
--
-- Script ini membuat profil minimal untuk pasien yang belum punya akun.
-- Email dibiarkan kosong dan akan diperbarui saat pasien login/menyimpan
-- profil dari aplikasi.
--
-- Idempoten dan aman dijalankan ulang.
-- =============================================================================

begin;

-- =============================================================================
-- 1. Profil minimal untuk pasien yang belum punya baris profiles
-- =============================================================================
insert into public.profiles (id, email, full_name, role)
select
  hp.patient_user_id,
  '',
  hp.full_name,
  'patient'
from public.hospital_patients hp
where not exists (
  select 1
  from public.profiles p
  where p.id = hp.patient_user_id
)
on conflict (id) do nothing;

-- =============================================================================
-- 2. Profil pasien (alergi, riwayat, kontak) untuk pasien yang baru dibuat
-- =============================================================================
insert into public.patient_profiles (user_id)
select distinct hp.patient_user_id
from public.hospital_patients hp
join public.profiles p on p.id = hp.patient_user_id
where not exists (
  select 1
  from public.patient_profiles pp
  where pp.user_id = hp.patient_user_id
)
on conflict (user_id) do nothing;

commit;

-- =============================================================================
-- Verifikasi
-- =============================================================================
select
  hp.full_name,
  hp.patient_user_id,
  p.email,
  p.role,
  (select count(*) from public.patient_profiles pp
    where pp.user_id = hp.patient_user_id) as patient_profile_rows
from public.hospital_patients hp
left join public.profiles p on p.id = hp.patient_user_id
order by hp.full_name;
