begin;
create or replace function public.solo_cancel_order(p_order_id text,p_reason text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare uid uuid:=public.solo_require_user(); o public.pesanan; payload jsonb;
begin
 if length(trim(coalesce(p_reason,''))) not between 5 and 1000 then raise exception 'Cancellation reason required (5-1000 characters)'; end if;
 perform pg_advisory_xact_lock(20261019);
 select ps.* into o from public.pesanan ps join public.pelanggan c using(id_pelanggan)
 where ps.kode_pesanan=p_order_id and c.profile_id=uid for update of ps;
 if o.id_pesanan is null then raise exception 'Owned order required'; end if;
 payload:=public.solo_order_json(o.id_pesanan)||jsonb_build_object('status','Dibatalkan','paymentStatus','Dibatalkan');
 perform public.solo_put_state('solo_percetakan_customer_orders',jsonb_build_array(payload));
 update public.pesanan set app_data=app_data||jsonb_build_object('cancellationReason',trim(p_reason),'cancelledAt',now()) where id_pesanan=o.id_pesanan;
 return public.solo_get_state();
end $$;
revoke all on function public.solo_cancel_order(text,text) from public,anon;
grant execute on function public.solo_cancel_order(text,text) to authenticated;
alter table public.testimoni add column if not exists gallery_path text;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('solo-gallery','solo-gallery',true,10485760,array['image/jpeg','image/png','image/webp'])
on conflict(id) do update set public=true,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;
drop policy if exists solo_gallery_insert on storage.objects;
create policy solo_gallery_insert on storage.objects for insert to authenticated with check (
 bucket_id='solo-gallery' and split_part(name,'/',1)=auth.uid()::text and public.solo_role()='customer'
);
create or replace function public.solo_submit_photo_review(p_order_id text,p_rating integer,p_comment text,p_photo_path text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare uid uuid:=public.solo_require_user(); result jsonb;
begin
 if split_part(coalesce(p_photo_path,''),'/',1)<>uid::text or not exists(select 1 from storage.objects where bucket_id='solo-gallery' and name=p_photo_path) then raise exception 'Owned gallery photo required'; end if;
 result:=public.solo_submit_testimonial(p_order_id,p_rating,p_comment);
 update public.testimoni set gallery_path=p_photo_path where id_testimoni=(result->>'id')::uuid;
 return result;
end $$;
create or replace function public.solo_get_gallery() returns jsonb
language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(jsonb_build_object('id',t.id_testimoni,'path',t.gallery_path,'customer',c.nama,'rating',t.rating,'comment',t.komentar) order by t.tanggal_testimoni desc),'[]')
 from public.testimoni t join public.pelanggan c using(id_pelanggan)
 where t.status_tampil='tampil' and t.gallery_path is not null;
$$;
revoke all on function public.solo_submit_photo_review(text,integer,text,text) from public,anon;
grant execute on function public.solo_submit_photo_review(text,integer,text,text) to authenticated;
revoke all on function public.solo_get_gallery() from public;
grant execute on function public.solo_get_gallery() to anon,authenticated;
commit;
