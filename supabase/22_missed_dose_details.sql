-- =============================================================================
-- Telehealth — Detail obat yang benar-benar terlewat hari ini
--
-- View ini dipakai template notifikasi admin agar pesan menyebut obat, dosis,
-- dan jam yang belum diminum, bukan hanya nama obat dari resep terbaru.
--
-- Hanya menampilkan jadwal:
--   - dari resep verified yang aktif hari ini
--   - jamnya sudah jatuh tempo (Asia/Jakarta)
--   - belum ditandai diminum hari ini
--
-- Jalankan setelah 21_medication_schedule_taken_at_trigger.sql. Idempoten.
-- =============================================================================

begin;

create or replace view public.hospital_missed_doses_today as
select
  rx.hospital_id,
  rx.hospital_patient_id,
  hp.full_name as patient_name,
  m.name as medication_name,
  m.dose,
  s.hour,
  s.period
from public.medications m
join public.prescriptions rx on rx.id = m.prescription_id
join public.hospital_patients hp on hp.id = rx.hospital_patient_id
join public.medication_schedules s on s.medication_id = m.id
where rx.status = 'verified'
  and hp.is_active
  and not m.is_deleted
  and rx.scheduled_start <= (now() at time zone 'Asia/Jakarta')::date
  and rx.scheduled_end >= (now() at time zone 'Asia/Jakarta')::date
  and s.hour ~ '^([01]?[0-9]|2[0-3]):[0-5][0-9]$'
  and s.hour::time <= (now() at time zone 'Asia/Jakarta')::time
  and not (
    s.taken
    and s.taken_at is not null
    and (s.taken_at at time zone 'Asia/Jakarta')::date
        = (now() at time zone 'Asia/Jakarta')::date
  )
  and (
    rx.hospital_id = app.current_hospital_id()
    or app.has_role('super_admin')
  );

comment on view public.hospital_missed_doses_today is
  'Detail obat yang sudah jatuh tempo tetapi belum diminum hari ini.';

grant select on public.hospital_missed_doses_today
  to anon, authenticated;

commit;

-- =============================================================================
-- Verifikasi
-- =============================================================================
select
  patient_name,
  medication_name,
  dose,
  hour
from public.hospital_missed_doses_today
order by patient_name, hour, medication_name;
