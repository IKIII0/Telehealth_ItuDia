-- =============================================================================
-- Telehealth — Batas waktu sesi konsultasi (auto-close 5 jam)
--
-- Jalankan setelah:
--   1. 09_doctor_module.sql           (consultation_sessions)
--   2. 23_doctor_notifications.sql    (doctor_notifications)
--
-- ATURAN
--   • Sesi berstatus 'ongoing' yang berjalan ≥ 4 jam memicu notifikasi
--     pengingat ke dokter agar segera menutup sesi.
--   • Sesi berstatus 'ongoing' yang berjalan ≥ 5 jam ditutup otomatis
--     (status 'completed', completed_at diisi) + notifikasi ke dokter.
--
-- FUNGSI
--   public.process_consultation_timeouts()
--     Dipanggil oleh pg_cron setiap 10 menit dan juga oleh aplikasi saat
--     membuka dashboard/daftar konsultasi (best-effort).
-- =============================================================================

begin;

-- Izinkan kategori notifikasi 'session' (pengingat & auto-close sesi).
alter table public.doctor_notifications
  drop constraint if exists doctor_notifications_category_check;
alter table public.doctor_notifications
  add constraint doctor_notifications_category_check
  check (category in (
    'consultation', 'chat', 'prescription', 'session', 'system'
  ));

create or replace function public.process_consultation_timeouts()
returns table (reminded int, closed int)
language plpgsql
security definer
set search_path = public
as $$
declare
  v_session record;
  v_reminded int := 0;
  v_closed int := 0;
  v_elapsed interval;
begin
  for v_session in
    select
      s.id,
      s.doctor_user_id,
      s.started_at,
      coalesce(nullif(trim(s.patient_name), ''), 'Pasien') as patient_name
    from public.consultation_sessions s
    where s.status = 'ongoing'
      and s.started_at is not null
      and s.started_at <= now() - interval '4 hours'
  loop
    v_elapsed := now() - v_session.started_at;

    if v_elapsed >= interval '5 hours' then
      update public.consultation_sessions
         set status = 'completed',
             completed_at = coalesce(completed_at, now())
       where id = v_session.id
         and status = 'ongoing';

      insert into public.doctor_notifications (
        doctor_uid, category, title, message, session_id
      ) values (
        v_session.doctor_user_id,
        'session',
        'Sesi konsultasi ditutup otomatis',
        'Sesi dengan ' || v_session.patient_name ||
          ' berjalan lebih dari 5 jam dan telah ditutup otomatis karena '
          'melewati batas waktu.',
        v_session.id
      );

      v_closed := v_closed + 1;
    else
      -- Pengingat, maksimal sekali per 2 jam per sesi.
      if not exists (
        select 1
        from public.doctor_notifications n
        where n.session_id = v_session.id
          and n.category = 'session'
          and n.created_at > now() - interval '2 hours'
      ) then
        insert into public.doctor_notifications (
          doctor_uid, category, title, message, session_id
        ) values (
          v_session.doctor_user_id,
          'session',
          'Sesi konsultasi belum ditutup',
          'Sesi dengan ' || v_session.patient_name ||
            ' masih berlangsung. Segera selesaikan sesi sebelum ditutup '
            'otomatis pada batas 5 jam.',
          v_session.id
        );

        v_reminded := v_reminded + 1;
      end if;
    end if;
  end loop;

  return query select v_reminded, v_closed;
end;
$$;

revoke all on function public.process_consultation_timeouts() from public;
grant execute on function public.process_consultation_timeouts()
  to anon, authenticated;

comment on function public.process_consultation_timeouts() is
  'Pengingat sesi konsultasi ≥4 jam dan auto-close sesi ongoing ≥5 jam.';

-- =============================================================================
-- Penjadwalan otomatis (pg_cron) — best-effort bila ekstensi tersedia.
-- =============================================================================
do $$
begin
  begin
    create extension if not exists pg_cron;
  exception when others then
    null;
  end;

  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    begin
      perform cron.unschedule('consultation-session-timeouts');
    exception when others then
      null;
    end;

    begin
      perform cron.schedule(
        'consultation-session-timeouts',
        '*/10 * * * *',
        $cron$select public.process_consultation_timeouts();$cron$
      );
    exception when others then
      null;
    end;
  end if;
end;
$$;

commit;
