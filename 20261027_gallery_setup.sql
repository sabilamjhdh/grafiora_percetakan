-- Galeri foto pelanggan: prasyarat runtime sudah terpasang.
begin;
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
notify pgrst, 'reload schema';
commit;
