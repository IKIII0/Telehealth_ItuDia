-- =============================================================================
-- Telehealth — Sinkronisasi resep terverifikasi ke pengingat obat pasien
--
-- Masalah: admin memverifikasi resep di public.prescriptions, sedangkan aplikasi
-- pasien membaca public.medications. Tidak ada jembatan di antara keduanya.
--
-- Solusi:
--   1. medications diberi pemilik (patient_user_id) + tautan ke resep.
--   2. Trigger pada prescriptions menyalin resep 'verified' ke medications dan
--      medication_schedules; status lain menghapus salinannya.
--   3. RLS medications/medication_schedules dibatasi per pasien.
--   4. medications masuk publikasi Realtime agar UI pasien bisa refresh.
--
-- Jalankan setelah 16_prescription_scheduled_times.sql.
-- Idempoten.
-- =============================================================================

begin;

-- =============================================================================
-- 1. Kolom kepemilikan + tautan resep
-- =============================================================================
alter table public.medications
  add column if not exists patient_user_id text,
  add column if not exists prescription_id uuid
    references public.prescriptions(id) on delete cascade,
  add column if not exists prescription_item_id uuid
    references public.prescription_items(id) on delete cascade;

create index if not exists medications_patient_idx
  on public.medications (patient_user_id, is_deleted);

create index if not exists medications_prescription_idx
  on public.medications (prescription_id);

create unique index if not exists medications_prescription_item_uidx
  on public.medications (prescription_item_id)
  where prescription_item_id is not null;

comment on column public.medications.patient_user_id is
  'Firebase UID pemilik obat. NULL hanya untuk data lama/demo.';
comment on column public.medications.prescription_id is
  'Resep asal bila obat berasal dari resep dokter.';
comment on column public.medications.prescription_item_id is
  'Item resep asal; unik agar sinkronisasi idempoten.';

-- =============================================================================
-- 2. Isi pemilik otomatis untuk obat yang ditambahkan pasien sendiri
-- =============================================================================
create or replace function app.medications_set_patient()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.patient_user_id is null then
    new.patient_user_id := app.current_uid();
  end if;
  return new;
end;
$$;

drop trigger if exists medications_set_patient on public.medications;
create trigger medications_set_patient
  before insert on public.medications
  for each row execute function app.medications_set_patient();

-- =============================================================================
-- 3. Sinkronisasi satu resep ke medications + medication_schedules
-- =============================================================================
create or replace function app.sync_prescription_medications(p_prescription_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_rx          public.prescriptions%rowtype;
  v_patient_uid text;
  v_doctor_id   text;
  v_item        public.prescription_items%rowtype;
  v_times       text[];
  v_time        text;
  v_pos         int;
begin
  select rx.*
    into v_rx
  from public.prescriptions rx
  where rx.id = p_prescription_id;

  if not found then
    return;
  end if;

  select hp.patient_user_id
    into v_patient_uid
  from public.hospital_patients hp
  where hp.id = v_rx.hospital_patient_id;

  -- Resep yang belum/tidak terverifikasi tidak boleh tampil sebagai obat aktif.
  if v_rx.status <> 'verified' then
    delete from public.medications
    where prescription_id = p_prescription_id;
    return;
  end if;

  -- medications.doctor_id mengacu ke direktori doctors, bukan Firebase UID.
  v_doctor_id := null;
  select dp.directory_doctor_id
    into v_doctor_id
  from public.doctor_profiles dp
  where dp.user_id = v_rx.doctor_user_id;

  if v_doctor_id is null and v_rx.doctor_user_id is not null then
    v_doctor_id := 'acc_' || v_rx.doctor_user_id;
  end if;

  if v_doctor_id is not null
     and not exists (select 1 from public.doctors d where d.id = v_doctor_id) then
    v_doctor_id := null;
  end if;

  for v_item in
    select *
    from public.prescription_items
    where prescription_id = p_prescription_id
    order by position
  loop
    insert into public.medications (
      id, patient_user_id, prescription_id, prescription_item_id,
      name, dose, frequency, start_date, end_date, note, doctor_id, color, icon
    )
    values (
      v_item.id,
      v_patient_uid,
      p_prescription_id,
      v_item.id,
      v_item.medication_name,
      v_item.dose,
      v_item.frequency_per_day::text || 'x sehari',
      coalesce(to_char(v_rx.scheduled_start, 'DD Mon YYYY'), '-'),
      coalesce(to_char(v_rx.scheduled_end, 'DD Mon YYYY'), '-'),
      coalesce(
        nullif(trim(v_item.special_instructions), ''),
        nullif(trim(v_rx.doctor_note), ''),
        '-'
      ),
      v_doctor_id,
      x'FF7B1FA2'::bigint,
      'medication'
    )
    on conflict (id) do update
      set patient_user_id     = excluded.patient_user_id,
          prescription_id     = excluded.prescription_id,
          prescription_item_id = excluded.prescription_item_id,
          name                = excluded.name,
          dose                = excluded.dose,
          frequency           = excluded.frequency,
          start_date          = excluded.start_date,
          end_date            = excluded.end_date,
          note                = excluded.note,
          doctor_id           = excluded.doctor_id,
          is_deleted          = false,
          deleted_at          = null;

    -- Jadwal dibuat ulang dari scheduled_times agar hasil edit admin ikut sinkron.
    delete from public.medication_schedules
    where medication_id = v_item.id;

    v_times := v_item.scheduled_times;
    if v_times is null or cardinality(v_times) = 0 then
      v_times := app.default_scheduled_times(v_item.frequency_per_day);
    end if;

    v_pos := 0;
    for v_time in select unnest(v_times)
    loop
      insert into public.medication_schedules (
        medication_id, position, period, hour, taken
      )
      values (
        v_item.id,
        v_pos,
        case
          when v_time ~ '^([01]?[0-9]|2[0-3]):[0-5][0-9]$'
               and split_part(v_time, ':', 1)::int < 11 then 'Pagi'
          when v_time ~ '^([01]?[0-9]|2[0-3]):[0-5][0-9]$'
               and split_part(v_time, ':', 1)::int < 16 then 'Siang'
          when v_time ~ '^([01]?[0-9]|2[0-3]):[0-5][0-9]$' then 'Malam'
          else 'Pagi'
        end,
        v_time,
        false
      );
      v_pos := v_pos + 1;
    end loop;
  end loop;
end;
$$;

create or replace function app.prescriptions_sync_medications()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  perform app.sync_prescription_medications(new.id);
  return new;
end;
$$;

drop trigger if exists prescriptions_sync_medications on public.prescriptions;
create trigger prescriptions_sync_medications
  after insert or update of status on public.prescriptions
  for each row execute function app.prescriptions_sync_medications();

-- =============================================================================
-- 4. RLS per pasien (menggantikan policy demo akses penuh)
-- =============================================================================
alter table public.medications enable row level security;
alter table public.medication_schedules enable row level security;

drop policy if exists demo_all_medications on public.medications;
drop policy if exists medications_patient_owner on public.medications;
create policy medications_patient_owner on public.medications
  for all to anon, authenticated
  using (patient_user_id = app.current_uid())
  with check (patient_user_id = app.current_uid());

drop policy if exists demo_all_schedules on public.medication_schedules;
drop policy if exists medication_schedules_patient_owner on public.medication_schedules;
create policy medication_schedules_patient_owner on public.medication_schedules
  for all to anon, authenticated
  using (
    exists (
      select 1
      from public.medications m
      where m.id = medication_schedules.medication_id
        and m.patient_user_id = app.current_uid()
    )
  )
  with check (
    exists (
      select 1
      from public.medications m
      where m.id = medication_schedules.medication_id
        and m.patient_user_id = app.current_uid()
    )
  );

grant select, insert, update, delete
  on public.medications, public.medication_schedules
  to anon, authenticated;

-- =============================================================================
-- 5. Realtime + backfill resep yang sudah terverifikasi
-- =============================================================================
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    begin
      alter publication supabase_realtime add table public.medications;
    exception when duplicate_object then null;
    end;
  end if;
end $$;

do $$
declare
  v_rx record;
begin
  for v_rx in select id from public.prescriptions loop
    perform app.sync_prescription_medications(v_rx.id);
  end loop;
end $$;

revoke all on function app.sync_prescription_medications(uuid)
  from public, anon, authenticated;
revoke all on function app.prescriptions_sync_medications()
  from public, anon, authenticated;
revoke all on function app.medications_set_patient()
  from public, anon, authenticated;

commit;
