-- Ulasan & rating dokter dari pasien.
--
-- Ditulis setelah sesi konsultasi selesai. Satu sesi hanya boleh
-- menghasilkan satu ulasan (unique pada session_id).

create table if not exists public.doctor_reviews (
  id uuid primary key default gen_random_uuid(),
  doctor_id text not null,
  doctor_name text not null default '',
  session_id uuid not null unique
    references public.consultation_sessions (id) on delete cascade,
  patient_user_id uuid not null,
  patient_name text not null default '',
  rating int not null check (rating between 1 and 5),
  comment text not null default '',
  created_at timestamptz not null default now()
);

create index if not exists doctor_reviews_doctor_idx
  on public.doctor_reviews (doctor_id, created_at desc);

alter table public.doctor_reviews enable row level security;

-- Semua pengguna masuk boleh membaca ulasan.
drop policy if exists doctor_reviews_read on public.doctor_reviews;
create policy doctor_reviews_read on public.doctor_reviews
  for select using (true);

-- Pasien hanya boleh menulis ulasan atas namanya sendiri.
drop policy if exists doctor_reviews_insert on public.doctor_reviews;
create policy doctor_reviews_insert on public.doctor_reviews
  for insert with check (
    patient_user_id::text = (auth.jwt() ->> 'sub')
  );

grant select, insert on public.doctor_reviews to authenticated;
