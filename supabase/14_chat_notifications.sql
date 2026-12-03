-- Notifikasi pasien: status baca + notifikasi otomatis saat dokter membalas chat.

alter table public.patient_notifications
  add column if not exists is_read boolean not null default false;

create index if not exists patient_notifications_patient_idx
  on public.patient_notifications (patient_uid, created_at desc);

-- Setiap pesan dokter pada sesi konsultasi membuat satu notifikasi pasien.
create or replace function public.notify_patient_on_doctor_message()
returns trigger
language plpgsql
security definer
as $$
declare
  v_patient uuid;
  v_doctor_name text;
begin
  if new.sender_role <> 'doctor' then
    return new;
  end if;

  select s.patient_user_id
    into v_patient
    from public.consultation_sessions s
   where s.id = new.session_id;

  if v_patient is null then
    return new;
  end if;

  select p.full_name
    into v_doctor_name
    from public.profiles p
   where p.id = new.sender_user_id;

  insert into public.patient_notifications (
    patient_uid,
    alert_reference_id,
    recipient_target,
    delivery_channel,
    title,
    message,
    status
  ) values (
    v_patient,
    'chat:' || new.id::text,
    'patient',
    'in_app',
    'Pesan baru dari ' || coalesce(v_doctor_name, 'dokter'),
    left(coalesce(new.body, ''), 140),
    'sent'
  );

  return new;
end;
$$;

drop trigger if exists trg_notify_patient_on_doctor_message
  on public.consultation_messages;

create trigger trg_notify_patient_on_doctor_message
after insert on public.consultation_messages
for each row execute function public.notify_patient_on_doctor_message();

grant select, update, delete on public.patient_notifications to authenticated;
