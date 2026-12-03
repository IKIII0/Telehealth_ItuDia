-- =============================================================================
-- Patch minimal: hanya memperbarui pesan peringatan saat resep sudah diajukan
-- (fungsi doctor_submit_prescription). Tidak ada DDL/tabel/policy lain.
-- =============================================================================

create or replace function public.doctor_submit_prescription(
  p_session_id uuid,
  p_items      jsonb,
  p_note       text default ''
)
returns jsonb
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid         text := app.current_uid();
  v_s           public.consultation_sessions%rowtype;
  v_hospital    uuid;
  v_doctor_name text;
  v_hp          uuid;
  v_rx          uuid;
begin
  if v_uid is null then
    raise exception 'Sesi login tidak valid' using errcode = '28000';
  end if;

  -- Aktifkan setelah admin RS memiliki alur verifikasi kredensial dokter:
  -- if not exists (select 1 from public.doctor_profiles
  --                where user_id = v_uid and verified) then
  --   raise exception 'Kredensial dokter belum terverifikasi' using errcode = '42501';
  -- end if;

  select * into v_s
  from public.consultation_sessions cs
  where cs.id = p_session_id
  for update;

  if not found then
    raise exception 'Sesi konsultasi tidak ditemukan' using errcode = 'P0002';
  end if;
  if v_s.doctor_user_id is distinct from v_uid then
    raise exception 'Sesi ini bukan milik Anda' using errcode = '42501';
  end if;
  if v_s.status not in ('ongoing', 'completed') then
    raise exception 'Resep hanya dapat diserahkan pada sesi berlangsung atau selesai.'
      using errcode = '22023';
  end if;
  if exists (
    select 1 from public.prescriptions rx
    where rx.consultation_session_id = p_session_id
      and rx.status <> 'cancelled'
  ) then
    raise exception
      'Resep untuk sesi ini sudah diajukan dan sedang menunggu verifikasi admin rumah sakit.'
      using errcode = '23505';
  end if;

  v_hospital := coalesce(v_s.hospital_id, app.current_doctor_hospital_id());
  if v_hospital is null then
    raise exception
      'Akun dokter belum terhubung ke rumah sakit. Isi nama RS pada profil '
      'sesuai data rumah sakit, atau minta admin menautkannya.'
      using errcode = '22023';
  end if;

  select coalesce(nullif(trim(pr.full_name), ''), v_uid)
    into v_doctor_name
  from public.profiles pr
  where pr.id = v_uid;
  v_doctor_name := coalesce(v_doctor_name, v_uid);

  -- Jangan menimpa data yang sudah dikelola admin (diagnosis & dokter DPJP).
  insert into public.hospital_patients as hp (
    hospital_id, patient_user_id, full_name, diagnosis,
    attending_doctor_user_id, attending_doctor_name
  )
  values (
    v_hospital, v_s.patient_user_id, v_s.patient_name, v_s.diagnosis,
    v_uid, v_doctor_name
  )
  on conflict (hospital_id, patient_user_id) do update
    set diagnosis = case when hp.diagnosis = ''
                         then excluded.diagnosis else hp.diagnosis end,
        attending_doctor_name = case when hp.attending_doctor_user_id is null
                                     then excluded.attending_doctor_name
                                     else hp.attending_doctor_name end,
        attending_doctor_user_id = coalesce(hp.attending_doctor_user_id,
                                            excluded.attending_doctor_user_id),
        is_active = true
  returning hp.id into v_hp;

  insert into public.prescriptions (
    hospital_id, hospital_patient_id, doctor_user_id, doctor_name,
    status, doctor_note, consultation_session_id
  )
  values (
    v_hospital, v_hp, v_uid, v_doctor_name,
    'pending_verification',
    coalesce(nullif(trim(p_note), ''), nullif(v_s.doctor_notes, ''), ''),
    p_session_id
  )
  returning id into v_rx;

  perform app.write_prescription_items(v_rx, p_items);

  return jsonb_build_object(
    'prescription_id', v_rx,
    'hospital_patient_id', v_hp,
    'status', 'pending_verification'
  );
end;
$$;
