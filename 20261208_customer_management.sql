begin;
create or replace function public.solo_admin_customer_status(p_user_id uuid,p_status text) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
 perform public.solo_require_user();
 if public.solo_role()<>'admin' then raise exception 'Admin required';end if;
 if p_status is null or p_status not in ('aktif','nonaktif') then raise exception 'Invalid customer status';end if;
 update public.profiles set status=p_status,updated_at=now() where id=p_user_id and role='customer';
 if not found then raise exception 'Customer account required';end if;
 return public.solo_get_state();
end $$;
revoke all on function public.solo_admin_customer_status(uuid,text) from public,anon;
grant execute on function public.solo_admin_customer_status(uuid,text) to authenticated;
notify pgrst,'reload schema';
commit;
