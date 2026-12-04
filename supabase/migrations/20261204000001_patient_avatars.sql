insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('patient-avatars', 'patient-avatars', false, 5242880, array['image/jpeg', 'image/png']);

-- Firebase UIDs are text, so compare the object name to the JWT subject.
create policy "Read own patient avatar" on storage.objects
for select to authenticated
using (bucket_id = 'patient-avatars' and name = (auth.jwt() ->> 'sub') || '/avatar');

create policy "Insert own patient avatar" on storage.objects
for insert to authenticated
with check (bucket_id = 'patient-avatars' and name = (auth.jwt() ->> 'sub') || '/avatar');

create policy "Replace own patient avatar" on storage.objects
for update to authenticated
using (bucket_id = 'patient-avatars' and name = (auth.jwt() ->> 'sub') || '/avatar')
with check (bucket_id = 'patient-avatars' and name = (auth.jwt() ->> 'sub') || '/avatar');
