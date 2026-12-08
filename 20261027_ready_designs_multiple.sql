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
notify pgrst,'reload schema';
commit;
