-- =============================================================================
-- Telehealth — Peringatan otomatis untuk dosis yang terlewat
--
-- Sebelumnya alert hanya muncul jika sudah ada baris medication_adherence.
-- Sekarang sistem menghitung sendiri dosis yang sudah jatuh tempo berdasarkan
-- jadwal resep dan medication_schedules, lalu membandingkannya dengan status
-- "sudah diminum" pada hari itu.
--
-- Aturan:
--   - hanya resep berstatus verified yang aktif pada hari ini
--   - jam jadwal <= waktu lokal Asia/Jakarta
--   - dianggap diminum hanya jika taken = true dan taken_at jatuh pada hari ini
--   - belum diminum total       -> tidak ada alert
--   - 1 dosis terlewat          -> severity medium
--   - 2 dosis terlewat atau lebih -> severity high
--
-- Jalankan setelah 18_prescription_medication_sync.sql.
-- Idempoten.
-- =============================================================================

begin;

-- =============================================================================
-- 1. Waktu pasien menandai jadwal diminum
-- =============================================================================
alter table public.medication_schedules
  add column if not exists taken_at timestamptz;

comment on column public.medication_schedules.taken_at is
  'Waktu pasien menandai dosis ini diminum. Dipakai untuk reset harian.';

-- =============================================================================
-- 2. Rekap dosis yang sudah jatuh tempo hari ini
-- =============================================================================
create or replace view public.hospital_patient_schedule_today as
select
  rx.hospital_id,
  rx.hospital_patient_id,
  hp.full_name as patient_name,
  count(*)::int as due_doses,
  count(*) filter (
    where s.taken
      and s.taken_at is not null
      and (s.taken_at at time zone 'Asia/Jakarta')::date
          = (now() at time zone 'Asia/Jakarta')::date
  )::int as taken_doses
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
  and (
    rx.hospital_id = app.current_hospital_id()
    or app.has_role('super_admin')
  )
group by rx.hospital_id, rx.hospital_patient_id, hp.full_name;

comment on view public.hospital_patient_schedule_today is
  'Jumlah dosis yang sudah jatuh tempo dan yang sudah diminum hari ini '
  '(zona waktu Asia/Jakarta).';

grant select on public.hospital_patient_schedule_today
  to anon, authenticated;

-- =============================================================================
-- 3. Skor kepatuhan & dosis terlewat hari ini di pemantauan pasien
-- =============================================================================
create or replace view public.hospital_patient_monitoring
with (security_invoker = true) as
select
  hp.id,
  hp.hospital_id,
  hp.patient_user_id,
  hp.full_name,
  hp.medical_record_no,
  hp.diagnosis,
  hp.discharge_date,
  hp.attending_doctor_name,
  hp.risk_level,
  hp.is_active,
  coalesce((
    select round(100.0 * t.taken_doses / nullif(t.due_doses, 0), 1)
    from public.hospital_patient_schedule_today t
    where t.hospital_patient_id = hp.id
  ), 0)::numeric(5, 1) as adherence_score,
  coalesce((
    select greatest(t.due_doses - t.taken_doses, 0)
    from public.hospital_patient_schedule_today t
    where t.hospital_patient_id = hp.id
  ), 0)::int as missed_doses_today,
  (
    select count(*)
    from public.patient_reports r
    where r.hospital_patient_id = hp.id
      and r.status <> 'resolved'
  )::int as open_reports,
  (
    select count(*)
    from public.prescriptions p
    where p.hospital_patient_id = hp.id
      and p.status = 'pending_verification'
  )::int as pending_prescriptions,
  (
    select max(a.taken_date)
    from public.medication_adherence a
    where a.hospital_patient_id = hp.id
  ) as last_adherence_date,
  hp.family_name,
  hp.family_phone
from public.hospital_patients hp;

comment on view public.hospital_patient_monitoring is
  'Satu baris per pasien + skor kepatuhan hari ini, dosis terlewat hari ini, '
  'dan jumlah laporan terbuka.';

-- =============================================================================
-- 4. Peringatan: dosis terlewat otomatis + keluhan pasien
-- =============================================================================
create or replace view public.hospital_alerts
with (security_invoker = true) as
-- Rekap manual lama (dipertahankan untuk baris tanpa tautan resep).
select
  a.id,
  a.hospital_id,
  a.hospital_patient_id,
  hp.full_name as patient_name,
  'missed_dose'::text as alert_type,
  case
    when a.missed_doses >= 2 then 'high'
    else 'medium'
  end::text as severity,
  format(
    'Melewatkan %s dari %s dosis pada %s',
    a.missed_doses,
    a.scheduled_doses,
    to_char(a.taken_date, 'DD Mon YYYY')
  ) as message,
  a.created_at
from public.medication_adherence a
join public.hospital_patients hp on hp.id = a.hospital_patient_id
where a.missed_doses > 0
  and a.prescription_id is null

union all

-- Dosis yang sudah jatuh tempo tetapi belum ditandai diminum hari ini.
select
  md5(
    'missed-dose:' || t.hospital_patient_id::text || ':' ||
    to_char((now() at time zone 'Asia/Jakarta')::date, 'YYYY-MM-DD')
  )::uuid as id,
  t.hospital_id,
  t.hospital_patient_id,
  t.patient_name,
  'missed_dose'::text as alert_type,
  case
    when (t.due_doses - t.taken_doses) >= 2 then 'high'
    else 'medium'
  end::text as severity,
  format(
    'Melewatkan %s dari %s dosis yang sudah jatuh tempo pada %s',
    t.due_doses - t.taken_doses,
    t.due_doses,
    to_char((now() at time zone 'Asia/Jakarta')::date, 'DD Mon YYYY')
  ) as message,
  now() as created_at
from public.hospital_patient_schedule_today t
where t.due_doses > t.taken_doses

union all

-- Keluhan pasien yang belum ditindaklanjuti.
select
  r.id,
  r.hospital_id,
  r.hospital_patient_id,
  hp.full_name as patient_name,
  'complaint'::text as alert_type,
  r.severity,
  r.message,
  r.created_at
from public.patient_reports r
join public.hospital_patients hp on hp.id = r.hospital_patient_id
where r.status <> 'resolved';

comment on view public.hospital_alerts is
  'Peringatan aktif: dosis terlewat otomatis + keluhan pasien.';

commit;

-- =============================================================================
-- Verifikasi cepat
-- =============================================================================
select
  patient_name,
  due_doses,
  taken_doses,
  due_doses - taken_doses as missed_doses
from public.hospital_patient_schedule_today
order by patient_name;
