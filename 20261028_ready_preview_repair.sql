-- Repair published catalogue file access. No files or orders are changed.
-- Requires the application's runtime schema; replaces the split ready-design migrations.
begin;
create or replace function public.solo_can_read_template(p_path text) returns boolean
language sql stable security definer set search_path='' as $$
 select public.solo_role()='customer' and exists(
 select 1 from public.layanan l
 cross join lateral jsonb_array_elements(case when jsonb_typeof(l.app_data->'readyDesigns')='array' then l.app_data->'readyDesigns'
 else jsonb_build_array(jsonb_build_object('fileId',l.app_data->>'readyDesignId','enabled',l.app_data->'readyEnabled')) end) d
 join public.solo_uploads u on u.id::text=d->>'fileId'
 join public.profiles p on p.id=u.owner_id
 where l.status_layanan='aktif' and d->>'enabled'='true' and p.role='admin' and u.path=p_path)
$$;
revoke all on function public.solo_can_read_template(text) from public,anon;
grant execute on function public.solo_can_read_template(text) to authenticated;

create or replace function public.solo_private_file_readable(p_path text) returns boolean
language plpgsql stable security definer set search_path='' as $$
declare allowed boolean:=false;
begin
 if public.solo_role()='admin' then return true; end if;
 if public.solo_role() is not null and split_part(p_path,'/',1)=auth.uid()::text then return true; end if;
 if public.solo_can_read_template(p_path) then return true; end if;
 if to_regprocedure('public.solo_can_read_production(text)') is not null then
  execute 'select public.solo_can_read_production($1)' into allowed using p_path;
  if allowed then return true; end if;
 end if;
 if to_regprocedure('public.solo_is_testimonial_avatar(text)') is not null then
  execute 'select public.solo_is_testimonial_avatar($1)' into allowed using p_path;
  if allowed then return true; end if;
 end if;
 return false;
end $$;
revoke all on function public.solo_private_file_readable(text) from public;
grant execute on function public.solo_private_file_readable(text) to anon,authenticated;
grant select on public.solo_uploads to authenticated;
drop policy if exists solo_template_upload_read on public.solo_uploads;
create policy solo_template_upload_read on public.solo_uploads for select to authenticated using(public.solo_can_read_template(path));
drop policy if exists solo_template_storage_read on storage.objects;
create policy solo_template_storage_read on storage.objects for select to authenticated using(bucket_id='solo-private' and public.solo_can_read_template(name));
drop policy if exists solo_storage_fence on storage.objects;
create policy solo_storage_fence on storage.objects as restrictive for all to anon,authenticated
 using(bucket_id<>'solo-private' or public.solo_private_file_readable(name))
 with check(bucket_id<>'solo-private' or (public.solo_role() is not null and split_part(name,'/',1)=auth.uid()::text));
notify pgrst,'reload schema';
commit;
