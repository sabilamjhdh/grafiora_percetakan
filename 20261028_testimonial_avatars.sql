-- Public avatars are limited to profile photos attached to approved reviews.
-- Apply after 20261027_ready_checkout.sql (and ready_designs_multiple.sql if used).
begin;
create or replace function public.solo_is_testimonial_avatar(p_path text) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.testimoni t
 join public.pelanggan c on c.id_pelanggan=t.id_pelanggan
 join public.profiles p on p.id=c.profile_id
 join public.solo_uploads u on u.id::text=p.app_data->'preferences'->>'profilePhotoId' and u.owner_id=p.id
 where t.status_tampil='tampil' and u.path=p_path and u.type in ('image/jpeg','image/png','image/webp'))
$$;
create or replace function public.solo_testimonial_avatars() returns jsonb
language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(jsonb_build_object('id',t.id_testimoni,'path',u.path)),'[]'::jsonb)
 from public.testimoni t join public.pelanggan c on c.id_pelanggan=t.id_pelanggan
 join public.profiles p on p.id=c.profile_id
 join public.solo_uploads u on u.id::text=p.app_data->'preferences'->>'profilePhotoId' and u.owner_id=p.id
 where t.status_tampil='tampil' and u.type in ('image/jpeg','image/png','image/webp')
$$;
revoke all on function public.solo_is_testimonial_avatar(text),public.solo_testimonial_avatars() from public;
grant execute on function public.solo_is_testimonial_avatar(text),public.solo_testimonial_avatars() to anon,authenticated;
-- These boolean helpers return false for anonymous callers. Storage evaluates
-- permissions for every referenced helper even when another branch matches.
grant execute on function public.solo_can_read_production(text),public.solo_can_read_template(text) to anon;
drop policy if exists solo_testimonial_avatar_read on storage.objects;
create policy solo_testimonial_avatar_read on storage.objects for select to anon,authenticated
 using(bucket_id='solo-private' and public.solo_is_testimonial_avatar(name));
drop policy if exists solo_storage_fence on storage.objects;
create policy solo_storage_fence on storage.objects as restrictive for all to anon,authenticated
 using(bucket_id<>'solo-private' or public.solo_is_testimonial_avatar(name) or case when public.solo_role() is not null then (split_part(name,'/',1)=auth.uid()::text or public.solo_role()='admin' or public.solo_can_read_production(name) or public.solo_can_read_template(name)) else false end)
 with check(bucket_id<>'solo-private' or (public.solo_role() is not null and split_part(name,'/',1)=auth.uid()::text));
notify pgrst,'reload schema';
commit;
