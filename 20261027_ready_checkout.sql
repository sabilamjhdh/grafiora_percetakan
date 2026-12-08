-- Enables customer access ONLY to designs explicitly published by an admin.
-- Run after 20261027_order_workflow.sql. Existing private designs remain private.
begin;
create or replace function public.solo_can_read_template(p_path text) returns boolean
language sql stable security definer set search_path='' as $$
 select public.solo_role()='customer' and exists(
 select 1 from public.layanan l join public.solo_uploads u on u.id::text=l.app_data->>'readyDesignId'
 join public.profiles p on p.id=u.owner_id
 where l.status_layanan='aktif' and l.app_data->>'readyEnabled'='true'
 and p.role='admin' and u.path=p_path)
$$;
revoke all on function public.solo_can_read_template(text) from public,anon;
grant execute on function public.solo_can_read_template(text) to authenticated;
drop policy if exists solo_template_upload_read on public.solo_uploads;
create policy solo_template_upload_read on public.solo_uploads for select to authenticated using(public.solo_can_read_template(path));
drop policy if exists solo_template_storage_read on storage.objects;
create policy solo_template_storage_read on storage.objects for select to authenticated using(bucket_id='solo-private' and public.solo_can_read_template(name));
drop policy if exists solo_storage_fence on storage.objects;
create policy solo_storage_fence on storage.objects as restrictive for all to anon,authenticated
 using(bucket_id<>'solo-private' or (public.solo_role() is not null and (split_part(name,'/',1)=auth.uid()::text or public.solo_role()='admin' or public.solo_can_read_production(name) or public.solo_can_read_template(name))))
 with check(bucket_id<>'solo-private' or (public.solo_role() is not null and split_part(name,'/',1)=auth.uid()::text));
notify pgrst,'reload schema';
commit;
