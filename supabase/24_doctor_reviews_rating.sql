-- =============================================================================
-- Telehealth — Rating & ulasan dokter yang nyata (akumulasi)
--
-- Jalankan setelah:
--   1. 01_medication_doctor_chat.sql (tabel public.doctors)
--   2. 09_doctor_module.sql          (consultation_sessions)
--   3. 13_doctor_reviews.sql          (tabel doctor_reviews)
--
-- ISI FILE
--   1.  Perbaikan tipe patient_user_id → text (Firebase UID bukan uuid)
--   2.  Policy baca/tulis ulasan (kompatibel klien anon & Firebase)
--   3.  Trigger yang menghitung ulang rata-rata rating ke public.doctors.rating
--   4.  Backfill rating dokter dari ulasan yang sudah ada
-- =============================================================================

begin;

-- =============================================================================
-- 1. patient_user_id disimpan sebagai text (Firebase UID "abc123", bukan uuid)
-- =============================================================================
drop policy if exists doctor_reviews_insert on public.doctor_reviews;
drop policy if exists doctor_reviews_read on public.doctor_reviews;

alter table public.doctor_reviews
  alter column patient_user_id type text using patient_user_id::text;

-- =============================================================================
-- 2. Policy & grant
-- =============================================================================
create policy doctor_reviews_read on public.doctor_reviews
  for select to anon, authenticated using (true);

create policy doctor_reviews_insert on public.doctor_reviews
  for insert to anon, authenticated with check (true);

grant select, insert on public.doctor_reviews to anon, authenticated;

-- =============================================================================
-- 3. Akumulasi rating ke direktori dokter
-- =============================================================================
create or replace function public.refresh_doctor_rating()
returns trigger
language plpgsql
security definer
as $$
declare
  v_doctor text;
begin
  v_doctor := coalesce(new.doctor_id, old.doctor_id);

  update public.doctors d
     set rating = coalesce((
       select round(avg(r.rating)::numeric, 1)
         from public.doctor_reviews r
        where r.doctor_id = v_doctor
     ), 0)
   where d.id = v_doctor;

  return null;
end;
$$;

drop trigger if exists trg_refresh_doctor_rating on public.doctor_reviews;
create trigger trg_refresh_doctor_rating
after insert or update or delete on public.doctor_reviews
for each row execute function public.refresh_doctor_rating();

-- =============================================================================
-- 4. Backfill rating dokter dari ulasan yang sudah ada
-- =============================================================================
update public.doctors d
   set rating = coalesce((
     select round(avg(r.rating)::numeric, 1)
       from public.doctor_reviews r
      where r.doctor_id = d.id
   ), d.rating);

commit;
