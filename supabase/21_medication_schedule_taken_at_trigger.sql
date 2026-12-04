-- =============================================================================
-- Telehealth — Pastikan taken_at selalu terisi saat pasien mencentang obat
--
-- Masalah: build aplikasi lama hanya meng-update kolom `taken`, sehingga
-- medication_schedules.taken = true tetapi taken_at NULL. View peringatan
-- menganggapnya belum diminum.
--
-- Trigger ini membuat database tetap konsisten meskipun client lama:
--   taken = true  -> taken_at hari ini (diisi otomatis bila kosong/bukan hari ini)
--   taken = false -> taken_at NULL
--
-- Jalankan setelah 19_missed_dose_alerts.sql. Idempoten.
-- =============================================================================

begin;

create or replace function app.medication_schedules_set_taken_at()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.taken then
    if new.taken_at is null
       or (new.taken_at at time zone 'Asia/Jakarta')::date
          <> (now() at time zone 'Asia/Jakarta')::date then
      new.taken_at := now();
    end if;
  else
    new.taken_at := null;
  end if;

  return new;
end;
$$;

drop trigger if exists medication_schedules_set_taken_at
  on public.medication_schedules;

create trigger medication_schedules_set_taken_at
  before insert or update of taken, taken_at on public.medication_schedules
  for each row execute function app.medication_schedules_set_taken_at();

-- Backfill centang yang sudah terlanjur tersimpan tanpa taken_at.
update public.medication_schedules
set taken_at = now()
where taken = true
  and taken_at is null;

commit;

-- =============================================================================
-- Verifikasi
-- =============================================================================
select
  hp.full_name,
  m.name,
  s.hour,
  s.taken,
  s.taken_at
from public.medication_schedules s
join public.medications m on m.id = s.medication_id
join public.hospital_patients hp on hp.patient_user_id = m.patient_user_id
where m.prescription_id is not null
order by hp.full_name, m.name, s.position;
