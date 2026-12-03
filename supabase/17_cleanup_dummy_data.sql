-- =============================================================================
-- Telehealth — Bersihkan data dummy pada Verifikasi Obat & Pemantauan Pasien
--
-- Yang dihapus:
--   public.hospital_patients yang patient_user_id-nya TIDAK punya akun asli
--   di public.profiles DAN cocok dengan pola data dummy dari seed:
--     - user-patient
--     - demo-patient-*
--     - dummy-verif-*
--     - dummy-patient-*
--
-- Efek cascade (sudah didefinisikan di 03_hospital_admin_rbac.sql):
--   prescriptions, prescription_items, medication_adherence,
--   patient_reports, admin_follow_ups
--
-- Script TIDAK menghapus pasien yang punya baris di public.profiles.
-- Pasien tanpa profil yang TIDAK cocok pola dummy akan dilewati dan
-- dilaporkan, supaya tidak ada akun asli yang ikut terhapus.
--
-- Jalankan seluruh file ini di Supabase SQL Editor (sebagai postgres).
-- Idempoten: aman dijalankan ulang.
-- =============================================================================

begin;

-- =============================================================================
-- 1. Preflight: laporkan pasien tanpa profil yang tidak dikenali (dilewati)
-- =============================================================================
do $$
declare
  v_unknown int;
begin
  select count(*)
    into v_unknown
  from public.hospital_patients hp
  where not exists (
    select 1 from public.profiles p where p.id = hp.patient_user_id
  )
    and not (
      hp.patient_user_id = 'user-patient'
      or hp.patient_user_id like 'demo-patient-%'
      or hp.patient_user_id like 'dummy-verif-%'
      or hp.patient_user_id like 'dummy-patient-%'
    );

  if v_unknown > 0 then
    raise notice
      '% pasien tanpa profil tidak cocok pola dummy dan akan dilewati. '
      'Periksa query di bagian komentar bawah bila perlu.', v_unknown;
  end if;
end $$;

-- =============================================================================
-- 2. Pratinjau data yang akan terhapus
-- =============================================================================
select
  hp.id,
  hp.patient_user_id,
  hp.full_name,
  hp.medical_record_no,
  hp.hospital_id,
  hp.created_at,
  (select count(*) from public.prescriptions rx
    where rx.hospital_patient_id = hp.id)                    as jumlah_resep,
  (select count(*) from public.prescription_items pi
    join public.prescriptions rx on rx.id = pi.prescription_id
    where rx.hospital_patient_id = hp.id)                    as jumlah_item_obat,
  (select count(*) from public.medication_adherence ma
    where ma.hospital_patient_id = hp.id)                    as jumlah_kepatuhan,
  (select count(*) from public.patient_reports pr
    where pr.hospital_patient_id = hp.id)                    as jumlah_laporan,
  (select count(*) from public.admin_follow_ups af
    where af.hospital_patient_id = hp.id)                    as jumlah_tindak_lanjut
from public.hospital_patients hp
where not exists (
    select 1 from public.profiles p where p.id = hp.patient_user_id
  )
  and (
    hp.patient_user_id = 'user-patient'
    or hp.patient_user_id like 'demo-patient-%'
    or hp.patient_user_id like 'dummy-verif-%'
    or hp.patient_user_id like 'dummy-patient-%'
  )
order by hp.created_at;

-- =============================================================================
-- 3. Hapus pasien dummy (relasi ikut terhapus lewat ON DELETE CASCADE)
-- =============================================================================
with doomed as (
  select hp.id
  from public.hospital_patients hp
  where not exists (
      select 1 from public.profiles p where p.id = hp.patient_user_id
    )
    and (
      hp.patient_user_id = 'user-patient'
      or hp.patient_user_id like 'demo-patient-%'
      or hp.patient_user_id like 'dummy-verif-%'
      or hp.patient_user_id like 'dummy-patient-%'
    )
)
delete from public.hospital_patients hp
using doomed d
where hp.id = d.id;

commit;

-- =============================================================================
-- 4. Verifikasi setelah penghapusan
-- =============================================================================
select
  (select count(*) from public.hospital_patients hp
    where not exists (
      select 1 from public.profiles p where p.id = hp.patient_user_id
    ))                                                          as sisa_pasien_tanpa_profil,
  (select count(*) from public.hospital_patients hp
    where hp.patient_user_id = 'user-patient'
       or hp.patient_user_id like 'demo-patient-%'
       or hp.patient_user_id like 'dummy-verif-%'
       or hp.patient_user_id like 'dummy-patient-%')           as sisa_pola_dummy,
  (select count(*) from public.prescriptions)                  as total_resep,
  (select count(*) from public.prescription_items)             as total_item_obat,
  (select count(*) from public.medication_adherence)           as total_kepatuhan,
  (select count(*) from public.patient_reports)                as total_laporan,
  (select count(*) from public.admin_follow_ups)               as total_tindak_lanjut;

-- =============================================================================
-- 5. Opsional: lihat pasien tanpa profil yang belum dikenali (dilewati)
--    JANGAN hapus dulu sebelum dicek apakah benar-benar akun asli.
-- =============================================================================
-- select hp.id, hp.patient_user_id, hp.full_name, hp.medical_record_no
-- from public.hospital_patients hp
-- where not exists (
--     select 1 from public.profiles p where p.id = hp.patient_user_id
--   )
--   and not (
--     hp.patient_user_id = 'user-patient'
--     or hp.patient_user_id like 'demo-patient-%'
--     or hp.patient_user_id like 'dummy-verif-%'
--     or hp.patient_user_id like 'dummy-patient-%'
--   )
-- order by hp.created_at;
