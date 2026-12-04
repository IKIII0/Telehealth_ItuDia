-- Pastikan perubahan obat dari admin rumah sakit (verifikasi resep) sampai
-- ke aplikasi pasien lewat Supabase Realtime.
--
-- Aman dijalankan berulang: tabel hanya ditambahkan bila belum ada di
-- publication.

do $$
begin
  begin
    alter publication supabase_realtime add table public.medications;
  exception
    when duplicate_object then null;
  end;

  begin
    alter publication supabase_realtime add table public.medication_schedules;
  exception
    when duplicate_object then null;
  end;

  begin
    alter publication supabase_realtime add table public.patient_notifications;
  exception
    when duplicate_object then null;
  end;
end $$;

grant select on public.medications, public.medication_schedules
  to authenticated;
