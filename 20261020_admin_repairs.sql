begin;
create or replace function public.solo_admin_user_update(p_user_id uuid,p_role text,p_status text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare uid uuid:=public.solo_require_user(); target public.profiles;
begin
 if public.solo_role()<>'admin' then raise exception 'Admin required'; end if;
 perform pg_advisory_xact_lock(20261020);
 if p_role not in ('admin','operator') or p_status not in ('aktif','nonaktif') then raise exception 'Invalid staff role/status'; end if;
 if p_user_id=uid then raise exception 'Cannot change own role/status'; end if;
 select * into target from public.profiles where id=p_user_id for update;
 if target.id is null or target.role not in ('admin','operator') then raise exception 'Staff account required'; end if;
 if target.role='admin' and target.status='aktif' and (p_role<>'admin' or p_status<>'aktif') and (select count(*) from public.profiles where role='admin' and status='aktif')<=1 then raise exception 'Last active admin protected'; end if;
 update public.profiles set role=p_role,status=p_status,updated_at=now() where id=p_user_id;
 return public.solo_get_state();
end $$;
create or replace function public.solo_admin_delete_testimonial(p_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
declare uid uuid:=public.solo_require_user(); removed uuid;
begin
 if public.solo_role()<>'admin' then raise exception 'Admin required'; end if;
 delete from public.testimoni where id_testimoni=p_id returning id_testimoni into removed;
 if removed is null then raise exception 'Review not found'; end if;
 return jsonb_build_object('deleted',removed);
end $$;
create or replace function public.solo_admin_notify(p_order_id text,p_type text,p_title text,p_message text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare uid uuid:=public.solo_require_user(); o public.pesanan; nid uuid;
begin
 if public.solo_role()<>'admin' then raise exception 'Admin required'; end if;
 if p_type not in ('pesanan','pembayaran','promo') or length(trim(coalesce(p_title,''))) not between 1 and 160 or length(trim(coalesce(p_message,''))) not between 1 and 2000 then raise exception 'Invalid notification'; end if;
 select * into o from public.pesanan where kode_pesanan=p_order_id;
 if o.id_pesanan is null then raise exception 'Order recipient required'; end if;
 insert into public.notifikasi(id_pelanggan,id_pesanan,tipe,judul,pesan)
 values(o.id_pelanggan,o.id_pesanan,p_type,trim(p_title),trim(p_message)) returning id_notifikasi into nid;
 return jsonb_build_object('id',nid);
end $$;
revoke all on function public.solo_admin_user_update(uuid,text,text),public.solo_admin_delete_testimonial(uuid),public.solo_admin_notify(text,text,text,text) from public,anon;
grant execute on function public.solo_admin_user_update(uuid,text,text),public.solo_admin_delete_testimonial(uuid),public.solo_admin_notify(text,text,text,text) to authenticated;
create or replace function public.solo_admin_notifications() returns jsonb
language plpgsql security definer set search_path='' as $$
begin
 perform public.solo_require_user();
 if public.solo_role()<>'admin' then raise exception 'Admin required'; end if;
 return (select coalesce(jsonb_agg(jsonb_build_object('id',n.id_notifikasi,'orderId',o.kode_pesanan,'customer',c.nama,'type',n.tipe,'title',n.judul,'message',n.pesan,'read',n.dibaca,'date',n.tanggal_notifikasi) order by n.tanggal_notifikasi desc),'[]') from public.notifikasi n left join public.pesanan o using(id_pesanan) left join public.pelanggan c on c.id_pelanggan=n.id_pelanggan);
end $$;
create or replace function public.solo_admin_delete_notification(p_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
 perform public.solo_require_user();
 if public.solo_role()<>'admin' then raise exception 'Admin required'; end if;
 delete from public.notifikasi where id_notifikasi=p_id;
 if not found then raise exception 'Notification not found'; end if;
 return jsonb_build_object('deleted',p_id);
end $$;
revoke all on function public.solo_admin_notifications(),public.solo_admin_delete_notification(uuid) from public,anon;
grant execute on function public.solo_admin_notifications(),public.solo_admin_delete_notification(uuid) to authenticated;
notify pgrst, 'reload schema';
commit;
