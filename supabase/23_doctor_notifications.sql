-- =============================================================================
-- Telehealth — Notifikasi untuk role DOKTER
--
-- Jalankan setelah:
--   1. 02_profiles_auth_sync.sql   (profiles, doctor_profiles)
--   2. 09_doctor_module.sql        (consultation_sessions, consultation_messages)
--
-- ISI FILE
--   1.  Tabel public.doctor_notifications
--   2.  Trigger otomatis:
--         • permintaan konsultasi baru (status 'requested')
--         • pesan baru dari pasien di sesi konsultasi
--         • permintaan konsultasi dibatalkan pasien
--   3.  Realtime publication agar aplikasi mobile langsung menerima notifikasi
--
-- CATATAN
--   • RLS sengaja dinonaktifkan (mengikuti pola patient_notifications) agar
--     klien mobile Supabase (anon) dapat membaca/menandai notifikasi tanpa
--     hambatan policy. Penyaringan per dokter dilakukan di query
--     (doctor_uid = uid) sehingga dokter hanya melihat notifikasinya sendiri.
--   • Notifikasi HP (local notification) dipicu aplikasi lewat Supabase
--     Realtime saat aplikasi aktif. Push saat aplikasi benar-benar tertutup
--     memerlukan Firebase Cloud Messaging + Edge Function terpisah.
-- =============================================================================

begin;

-- =============================================================================
-- 1. Tabel notifikasi dokter
-- =============================================================================
create table if not exists public.doctor_notifications (
  id          uuid        primary key default gen_random_uuid(),
  doctor_uid  text        not null
                          references public.profiles(id) on delete cascade,
  category    text        not null default 'system'
                          check (category in (
                            'consultation', 'chat', 'prescription', 'system'
                          )),
  title       text        not null default '',
  message     text        not null default '',
  session_id  uuid        references public.consultation_sessions(id)
                          on delete set null,
  is_read     boolean     not null default false,
  created_at  timestamptz not null default now()
);

create index if not exists doctor_notifications_doctor_idx
  on public.doctor_notifications (doctor_uid, created_at desc);

create index if not exists doctor_notifications_session_idx
  on public.doctor_notifications (session_id);

comment on table public.doctor_notifications is
  'Notifikasi in-app untuk dokter: permintaan konsultasi baru, pesan pasien, '
  'pembatalan, dan pemberitahuan sistem.';

-- RLS dimatikan agar klien mobile (anon) dapat membaca notifikasi dokter.
alter table public.doctor_notifications disable row level security;

grant select, insert, update, delete
  on public.doctor_notifications to anon, authenticated;

-- =============================================================================
-- 2. Trigger: permintaan konsultasi baru
-- =============================================================================
create or replace function public.notify_doctor_new_consultation_request()
returns trigger
language plpgsql
security definer
as $$
declare
  v_patient text;
begin
  if new.status <> 'requested' then
    return new;
  end if;

  v_patient := coalesce(nullif(trim(new.patient_name), ''), 'Pasien');

  insert into public.doctor_notifications (
    doctor_uid, category, title, message, session_id
  ) values (
    new.doctor_user_id,
    'consultation',
    'Permintaan konsultasi baru',
    v_patient ||
      case
        when coalesce(trim(new.complaint), '') <> ''
          then ' • ' || left(new.complaint, 140)
        else ''
      end,
    new.id
  );

  return new;
end;
$$;

drop trigger if exists trg_notify_doctor_new_consultation_request
  on public.consultation_sessions;
create trigger trg_notify_doctor_new_consultation_request
after insert on public.consultation_sessions
for each row execute function public.notify_doctor_new_consultation_request();

-- =============================================================================
-- 3. Trigger: pesan baru dari pasien di sesi konsultasi
-- =============================================================================
create or replace function public.notify_doctor_patient_message()
returns trigger
language plpgsql
security definer
as $$
declare
  v_doctor  text;
  v_patient text;
begin
  if new.sender_role <> 'patient' then
    return new;
  end if;

  select s.doctor_user_id, coalesce(nullif(trim(p.full_name), ''), 'Pasien')
    into v_doctor, v_patient
    from public.consultation_sessions s
    left join public.profiles p on p.id = s.patient_user_id
   where s.id = new.session_id;

  if v_doctor is null then
    return new;
  end if;

  insert into public.doctor_notifications (
    doctor_uid, category, title, message, session_id
  ) values (
    v_doctor,
    'chat',
    'Pesan baru dari ' || v_patient,
    left(coalesce(new.body, ''), 140),
    new.session_id
  );

  return new;
end;
$$;

drop trigger if exists trg_notify_doctor_patient_message
  on public.consultation_messages;
create trigger trg_notify_doctor_patient_message
after insert on public.consultation_messages
for each row execute function public.notify_doctor_patient_message();

-- =============================================================================
-- 4. Trigger: permintaan konsultasi dibatalkan pasien
-- =============================================================================
create or replace function public.notify_doctor_consultation_cancelled()
returns trigger
language plpgsql
security definer
as $$
declare
  v_patient text;
begin
  if new.status = 'cancelled' and old.status is distinct from 'cancelled' then
    v_patient := coalesce(nullif(trim(new.patient_name), ''), 'Pasien');
    insert into public.doctor_notifications (
      doctor_uid, category, title, message, session_id
    ) values (
      new.doctor_user_id,
      'consultation',
      'Konsultasi dibatalkan',
      v_patient || ' membatalkan permintaan konsultasi.',
      new.id
    );
  end if;

  return new;
end;
$$;

drop trigger if exists trg_notify_doctor_consultation_cancelled
  on public.consultation_sessions;
create trigger trg_notify_doctor_consultation_cancelled
after update on public.consultation_sessions
for each row execute function public.notify_doctor_consultation_cancelled();

-- =============================================================================
-- 5. Realtime publication
-- =============================================================================
do $$
begin
  begin
    alter publication supabase_realtime add table public.doctor_notifications;
  exception when duplicate_object then null;
  end;
end $$;

commit;
