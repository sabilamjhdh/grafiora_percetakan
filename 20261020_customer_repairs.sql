begin;
create or replace function public.solo_delete_notification(p_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare uid uuid:=public.solo_require_user(); removed uuid;
begin
 delete from public.notifikasi n using public.pelanggan c
 where n.id_notifikasi=p_id and n.id_pelanggan=c.id_pelanggan and c.profile_id=uid
 returning n.id_notifikasi into removed;
 if removed is null then raise exception 'Notification not found or access denied'; end if;
 return jsonb_build_object('deleted',removed);
end $$;
revoke all on function public.solo_delete_notification(uuid) from public,anon;
grant execute on function public.solo_delete_notification(uuid) to authenticated;
notify pgrst, 'reload schema';
commit;
