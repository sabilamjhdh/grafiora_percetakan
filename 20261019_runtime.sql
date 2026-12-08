-- Run as postgres in Supabase SQL Editor. Transactional; never imports demo orders.
begin;
create extension if not exists pgcrypto;
-- Fail before mutation when this is not the existing Indonesian relational schema.
do $$ declare spec text; begin
 foreach spec in array array['profiles.id','profiles.full_name','profiles.phone','profiles.role','pelanggan.id_pelanggan','pelanggan.profile_id','layanan.id_layanan','pesanan.id_pesanan','detail_pesanan.id_detail','payment_gateway.id_gateway','stok_bahan.id_stok','pemakaian_bahan.id_pemakaian','file_desain.id_file','pembayaran.id_pembayaran','testimoni.id_testimoni','laporan.id_laporan','notifikasi.id_notifikasi'] loop
  if not exists(select 1 from information_schema.columns where table_schema='public' and table_name=split_part(spec,'.',1) and column_name=split_part(spec,'.',2)) then
   raise exception 'Missing prerequisite %. Inspect the live schema before running this migration; do not reapply legacy seed SQL',spec;
  end if;
 end loop;
end $$;
revoke create on schema public from public, anon, authenticated;
alter table public.profiles add column if not exists status text not null default 'aktif';
alter table public.profiles add column if not exists app_data jsonb not null default '{}';
alter table public.profiles add column if not exists updated_at timestamptz not null default now();
do $$ declare t text; begin
  foreach t in array array['pelanggan','layanan','pesanan','detail_pesanan','payment_gateway','stok_bahan','pemakaian_bahan','file_desain','pembayaran','testimoni','laporan','notifikasi'] loop
    execute format('alter table public.%I add column if not exists app_data jsonb not null default ''{}''',t);
  end loop;
end $$;
alter table public.layanan add column if not exists runtime_key text;
create unique index if not exists solo_layanan_key on public.layanan(runtime_key);
alter table public.pesanan add column if not exists runtime_version integer not null default 0;
-- These legacy guards reject server-priced customer RPC inserts and use a
-- different transition graph. RPC validation below replaces them atomically.
drop trigger if exists guard_order_workflow on public.pesanan;
drop trigger if exists guard_payment_workflow on public.pembayaran;
drop trigger if exists sync_order_payment on public.pembayaran;
create table if not exists public.solo_user_state (
  owner_id uuid primary key references public.profiles(id) on delete cascade,
  cart jsonb not null default '[]', favorites jsonb not null default '[]',
  sidebar_collapsed boolean not null default false
);
create table if not exists public.solo_uploads (
  id uuid primary key default gen_random_uuid(), owner_id uuid not null references public.profiles(id),
  name text not null, path text not null unique, type text not null, size bigint not null check(size between 1 and 10485760),
  created_at timestamptz not null default now(),
  check(split_part(path,'/',1)=owner_id::text), check(path not like '%..%'), check(length(path)<=255)
);

-- NOT VALID preserves older metadata while enforcing the transport limit on
-- every new/changed row. Storage enforces the actual uploaded object size.
alter table public.solo_uploads drop constraint if exists solo_uploads_size_check;
alter table public.solo_uploads add constraint solo_uploads_size_check check(size between 1 and 10485760) not valid;
alter table public.solo_uploads drop constraint if exists solo_uploads_type_check;
alter table public.solo_uploads add constraint solo_uploads_type_check check(type in
 ('application/pdf','image/png','image/jpeg','image/gif','image/webp','image/bmp','image/tiff','application/postscript','application/vnd.corel-draw')) not valid;

create or replace function public.solo_role() returns text
language sql stable security definer set search_path='' as $$
 select role from public.profiles where id=auth.uid() and status='aktif'
$$;
create or replace function public.solo_require_user() returns uuid
language plpgsql stable security definer set search_path='' as $$
begin
 if auth.uid() is null or public.solo_role() not in ('customer','admin','operator') or public.solo_role() is null then
   raise exception 'Active authenticated account required' using errcode='42501';
 end if;
 return auth.uid();
end $$;
-- Auth metadata never determines privileges, including for the administrator email.
create or replace function public.handle_new_user() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 insert into public.profiles(id,full_name,phone,role,status)
 values(new.id,left(coalesce(new.raw_user_meta_data->>'full_name',''),100),left(new.raw_user_meta_data->>'phone',20),'customer','aktif')
 on conflict(id) do nothing;
 return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute function public.handle_new_user();
insert into public.profiles(id,full_name,phone,role,status)
select id,left(coalesce(raw_user_meta_data->>'full_name',''),100),left(raw_user_meta_data->>'phone',20),'customer','aktif' from auth.users
on conflict(id) do nothing;
update public.profiles set role='admin',status='aktif' where id in
 (select id from auth.users where lower(email)='adminsp@gmail.com');

-- Remove permissive legacy policies. Browser writes go exclusively through RPC.
do $$ declare t text; p record; col record; begin
 foreach t in array array['profiles','pelanggan','layanan','detail_pesanan','pesanan','payment_gateway','stok_bahan','pemakaian_bahan','file_desain','pembayaran','testimoni','laporan','notifikasi','solo_user_state','solo_uploads','admin','pengguna','orders','kategori_layanan'] loop
  if to_regclass('public.'||t) is not null then
   execute format('alter table public.%I enable row level security',t);
   execute format('revoke all on public.%I from public,anon,authenticated',t);
   for col in select column_name from information_schema.columns where table_schema='public' and table_name=t loop
    execute format('revoke select (%I), insert (%I), update (%I), references (%I) on public.%I from public,anon,authenticated',col.column_name,col.column_name,col.column_name,col.column_name,t);
   end loop;
   for p in select policyname from pg_policies where schemaname='public' and tablename=t loop
    execute format('drop policy %I on public.%I',p.policyname,t);
   end loop;
  end if;
 end loop;
end $$;
grant select(id,full_name,phone,role,status,app_data) on public.profiles to authenticated;
create policy solo_profile_read on public.profiles for select to authenticated
 using(id=auth.uid() or public.solo_role()='admin');
grant select,insert on public.solo_uploads to authenticated;
create policy solo_upload_read on public.solo_uploads for select to authenticated
 using(owner_id=auth.uid() or public.solo_role()='admin');
create policy solo_upload_insert on public.solo_uploads for insert to authenticated with check
 (owner_id=auth.uid() and public.solo_role() is not null and split_part(path,'/',1)=auth.uid()::text
 and exists(select 1 from storage.objects o where o.bucket_id='solo-private' and o.name=path));
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
 values('solo-private','solo-private',false,10485760,array['application/pdf','image/png','image/jpeg','image/gif','image/webp','image/bmp','image/tiff','application/postscript','application/vnd.corel-draw'])
 on conflict(id) do update set public=false,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;
-- Restrictive policies also fence off any pre-existing permissive storage policy.
drop policy if exists solo_storage_fence on storage.objects;
create policy solo_storage_fence on storage.objects as restrictive for all to anon,authenticated
 using(bucket_id<>'solo-private' or (public.solo_role() is not null and (split_part(name,'/',1)=auth.uid()::text or public.solo_role()='admin')))
 with check(bucket_id<>'solo-private' or (public.solo_role() is not null and split_part(name,'/',1)=auth.uid()::text));
drop policy if exists solo_storage_read on storage.objects;
create policy solo_storage_read on storage.objects for select to authenticated
 using(bucket_id='solo-private' and (split_part(name,'/',1)=auth.uid()::text or public.solo_role()='admin'));
drop policy if exists solo_storage_insert on storage.objects;
create policy solo_storage_insert on storage.objects for insert to authenticated
 with check(bucket_id='solo-private' and public.solo_role() is not null and split_part(name,'/',1)=auth.uid()::text);
-- Uploaded evidence is immutable, even if another permissive policy exists.
drop policy if exists solo_storage_no_update on storage.objects;
create policy solo_storage_no_update on storage.objects as restrictive for update to anon,authenticated
 using(bucket_id<>'solo-private') with check(bucket_id<>'solo-private');
drop policy if exists solo_storage_no_delete on storage.objects;
create policy solo_storage_no_delete on storage.objects as restrictive for delete to anon,authenticated using(bucket_id<>'solo-private');

-- Preserve existing catalog prices, except the explicit per-piece card upgrade.
insert into public.kategori_layanan(nama_kategori) values('Percetakan') on conflict(nama_kategori) do nothing;
insert into public.layanan(id_kategori,nama_layanan,harga_dasar,satuan,runtime_key)
select k.id_kategori,s.n,s.price,'pcs',s.key from public.kategori_layanan k cross join
 (values('kartu-nama','Kartu Nama',1500),('brosur','Brosur',75000),('banner','Banner',120000),('stiker','Stiker',25000),('undangan','Undangan',100000),('poster','Poster',70000)) s(key,n,price)
where k.nama_kategori='Percetakan' and not exists(select 1 from public.layanan existing where existing.runtime_key=s.key or existing.nama_layanan=s.n)
on conflict(nama_layanan) do nothing;
update public.layanan set runtime_key=case nama_layanan when 'Kartu Nama' then 'kartu-nama' when 'Brosur' then 'brosur' when 'Banner' then 'banner' when 'Stiker' then 'stiker' when 'Undangan' then 'undangan' when 'Poster' then 'poster' end
where runtime_key is null and nama_layanan in ('Kartu Nama','Brosur','Banner','Stiker','Undangan','Poster');
update public.layanan set harga_dasar=1500,app_data=app_data ||
 '{"packSize":1,"pricingMode":"per-piece","pricingVersion":2,"customPricingMode":"area","customAreaBase":49.5,"materialPrices":{"Art Carton 260 gsm":1500,"Art Carton 310 gsm":1800,"Ivory 260 gsm":2000,"Linen":2500},"finishingPrices":{"Tanpa laminasi":0,"Doff":200,"Glossy":300}}'
where runtime_key='kartu-nama' and coalesce(app_data->>'pricingVersion','')<>'2';

create or replace function public.solo_customer(p_uid uuid) returns uuid
language plpgsql security definer set search_path='' as $$
declare c uuid; begin
 select id_pelanggan into c from public.pelanggan where profile_id=p_uid;
 if c is null then
  insert into public.pelanggan(profile_id,nama,email,no_hp)
  select p.id,left(p.full_name,100),u.email,left(p.phone,20) from public.profiles p join auth.users u on u.id=p.id where p.id=p_uid
  returning id_pelanggan into c;
 end if;
 return c;
end $$;
create or replace function public.solo_check_upload(p_id text,p_owner uuid) returns public.solo_uploads
language plpgsql stable security definer set search_path='' as $$
declare u public.solo_uploads; begin
 select * into u from public.solo_uploads where id::text=p_id and owner_id=p_owner;
 if u.id is null or not exists(select 1 from storage.objects where bucket_id='solo-private' and name=u.path) then raise exception 'Owned upload required'; end if;
 return u;
end $$;
create or replace function public.solo_quote(p_item jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare p public.layanan; q integer; rate numeric; area numeric:=1; w numeric; h numeric; s jsonb; paper text; finish text;
begin
 select * into p from public.layanan where coalesce(runtime_key,id_layanan::text)=p_item->>'productId' and status_layanan='aktif' for share;
 q:=(p_item->>'qty')::integer;
 if p.id_layanan is null or q is null or q<1 or q>100000 or (p_item->>'qty')::numeric<>q or p.harga_dasar<=0 then raise exception 'Invalid product/quantity'; end if;
 rate:=p.harga_dasar; s:=coalesce(p_item->'specifications','{}');
 if p.runtime_key='kartu-nama' then
  if p_item->>'pricingVersion' is distinct from '2' then raise exception 'Reconfigure card using pricingVersion 2'; end if;
  if coalesce(s->>'size','9 x 5.5 cm') not in ('9 x 5.5 cm','Custom') or coalesce(s->>'orientation','horizontal') not in ('horizontal','vertical') then raise exception 'Invalid card size/orientation'; end if;
  if s->>'size'='Custom' then
   w:=(s->>'width')::numeric; h:=(s->>'height')::numeric;
   if w is null or h is null or w not between 3 and 20 or h not between 3 and 20 then raise exception 'Dimensions must be 3..20 cm'; end if;
   area:=greatest(1,w*h/49.5);
  else
   w:=case when s->>'orientation'='vertical' then 5.5 else 9 end;
   h:=case when s->>'orientation'='vertical' then 9 else 5.5 end;
  end if;
  paper:=coalesce(s->>'paper','Art Carton 260 gsm'); finish:=coalesce(s->>'finish','Tanpa laminasi');
  rate:=ceil((p.app_data->'materialPrices'->>paper)::numeric*area+(p.app_data->'finishingPrices'->>finish)::numeric);
  if rate is null or rate<=0 then raise exception 'Unavailable material/finishing'; end if;
  s:=s||jsonb_build_object('size',coalesce(s->>'size','9 x 5.5 cm'),'orientation',coalesce(s->>'orientation','horizontal'),'width',w,'height',h,'paper',paper,'finish',finish);
 end if;
 if rate*q>9999999999 then raise exception 'Order exceeds supported total'; end if;
 return p_item||jsonb_build_object('productName',p.nama_layanan,'unitPrice',rate,'subtotal',rate*q,'specifications',s,'areaMultiplier',area::double precision,'quantityUnit',case when p.runtime_key='kartu-nama' then 'pcs' else 'paket' end,'packSize',case when p.runtime_key='kartu-nama' then 1 else coalesce((p.app_data->>'packSize')::integer,100) end);
end $$;

create or replace function public.solo_order_json(p_id uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select o.app_data || jsonb_build_object('id',o.kode_pesanan,'customerId',c.profile_id,'customerName',p.full_name,'customerEmail',u.email,'phone',p.phone,
 'version',o.runtime_version,'createdAt',coalesce(o.app_data->'createdAt',to_jsonb(o.tanggal_pesanan)),
 'total',o.total_harga,'discount',0,'afterDiscount',o.total_harga,'dp',ceil(o.total_harga/2),
 'paidAmount',(select coalesce(sum(jumlah),0) from public.pembayaran where id_pesanan=o.id_pesanan and status_pembayaran='berhasil'),
 'status',case o.status_pesanan when 'menunggu_konfirmasi' then 'Menunggu Konfirmasi' when 'sedang_diproses' then 'Sedang Diproses' when 'siap_diambil' then 'Siap Diambil' when 'dikirim' then 'Dikirim' when 'diterima' then 'Diterima' when 'selesai' then 'Selesai' when 'dibatalkan' then 'Dibatalkan' end,
 'paymentStatus',coalesce(o.app_data->>'paymentStatus',case o.status_pembayaran when 'lunas' then 'Lunas' when 'sudah_bayar_dp' then 'Sudah Bayar DP' when 'dibatalkan' then 'Dibatalkan' else 'Menunggu Konfirmasi' end),
 'deliveryMethod',case o.metode_pengambilan when 'dikirim' then 'Dikirim' else 'Ambil di Toko' end,
 'items',coalesce((select jsonb_agg(d.app_data||jsonb_build_object('productId',coalesce(l.runtime_key,l.id_layanan::text),'productName',d.jenis_produk,'qty',d.jumlah,'unitPrice',d.harga_satuan,'subtotal',d.jumlah*d.harga_satuan,'fileId',f.app_data->>'uploadId') order by d.created_at,d.id_detail) from public.detail_pesanan d join public.layanan l using(id_layanan) left join public.file_desain f on f.id_file=d.id_file where d.id_pesanan=o.id_pesanan),'[]'))
 from public.pesanan o join public.pelanggan c using(id_pelanggan) join public.profiles p on p.id=c.profile_id join auth.users u on u.id=p.id where o.id_pesanan=p_id
$$;

create or replace function public.solo_get_state() returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare r text:=public.solo_role(); uid uuid:=auth.uid(); result jsonb; v jsonb; staff jsonb;
begin
 select coalesce(jsonb_agg(l.app_data||jsonb_build_object('id',coalesce(l.runtime_key,l.id_layanan::text),'name',l.nama_layanan,'category',l.nama_layanan,'price',l.harga_dasar,'description',l.deskripsi,'sold',0,'rating',0,'art',coalesce(l.app_data->>'art','product-art-'||case l.runtime_key when 'kartu-nama' then 'card' when 'brosur' then 'brochure' when 'undangan' then 'invite' when 'stiker' then 'sticker' else coalesce(l.runtime_key,'poster') end))),'[]') into v from public.layanan l where status_layanan='aktif';
 result:=jsonb_build_object('solo_percetakan_products',v);
 select coalesce(jsonb_agg((g.app_data-array['apiKey','api_key'])||jsonb_build_object('id',g.id_gateway,'name',g.nama_gateway,'type',g.jenis,'code',g.kode_gateway,'status',case g.status_gateway when 'aktif' then 'Aktif' else 'Nonaktif' end,'mode','manual')),'[]') into v from public.payment_gateway g where status_gateway='aktif' or r='admin';
 result:=result||jsonb_build_object('solo_percetakan_payment_gateways',v);
 select coalesce(jsonb_agg(jsonb_build_object('id',t.id_testimoni,'orderId',o.kode_pesanan,'customerId',c.profile_id,'name',c.nama,'customer',c.nama,'rating',t.rating,'comment',t.komentar,'date',t.tanggal_testimoni,'status',case t.status_tampil when 'tampil' then 'Tampil' else 'Disembunyikan' end)),'[]') into v from public.testimoni t left join public.pesanan o using(id_pesanan) left join public.pelanggan c on c.id_pelanggan=t.id_pelanggan where t.status_tampil='tampil' or r='admin';
 result:=result||jsonb_build_object('solo_percetakan_testimonials',v);
 if uid is null or r is null then return result; end if;
 select coalesce(jsonb_agg(public.solo_order_json(o.id_pesanan) order by o.tanggal_pesanan desc),'[]') into v from public.pesanan o join public.pelanggan c using(id_pelanggan) where c.profile_id=uid or r in ('admin','operator');
 result:=result||jsonb_build_object('solo_percetakan_customer_orders',v,'solo_percetakan_cart',coalesce((select cart from public.solo_user_state where owner_id=uid),'[]'::jsonb),'solo_percetakan_favorites',coalesce((select favorites from public.solo_user_state where owner_id=uid),'[]'::jsonb),'solo_sidebar_collapsed',coalesce((select sidebar_collapsed from public.solo_user_state where owner_id=uid),false));
 select coalesce(jsonb_agg(jsonb_build_object('id',n.id_notifikasi,'orderId',o.kode_pesanan,'customerId',c.profile_id,'type',n.tipe,'title',n.judul,'message',n.pesan,'read',n.dibaca,'date',n.tanggal_notifikasi)),'[]') into v from public.notifikasi n join public.pelanggan c using(id_pelanggan) left join public.pesanan o on o.id_pesanan=n.id_pesanan where c.profile_id=uid;
 result:=result||jsonb_build_object('solo_percetakan_notifications',v);
 if r in ('admin','operator') then
  select coalesce(jsonb_agg(s.app_data||jsonb_build_object('id',s.id_stok,'name',s.nama_bahan,'unit',s.satuan,'qty',s.jumlah_stok,'min',s.stok_minimum,'buyPrice',s.harga_beli,'status',case when s.jumlah_stok=0 then 'Habis' when s.jumlah_stok<=s.stok_minimum then 'Stok Menipis' else 'Tersedia' end)),'[]') into v from public.stok_bahan s;
  result:=result||jsonb_build_object('solo_percetakan_stock',v);
  select coalesce(jsonb_agg(jsonb_build_object('id',u.id_pemakaian,'stockId',u.id_stok,'stockName',s.nama_bahan,'unit',s.satuan,'orderId',o.kode_pesanan,'qty',u.jumlah_pemakaian,'date',u.tanggal_pemakaian)),'[]') into v from public.pemakaian_bahan u left join public.pesanan o using(id_pesanan) join public.stok_bahan s on s.id_stok=u.id_stok;
  result:=result||jsonb_build_object('solo_percetakan_material_usage',v);
 end if;
 if r='admin' then
  select coalesce(jsonb_agg(l.app_data||jsonb_build_object('id',coalesce(l.app_data->>'runtimeId',l.id_laporan::text),'type',l.jenis_laporan,'startDate',l.periode_awal,'endDate',l.periode_akhir,'date',l.tanggal_dibuat,'createdAt',l.tanggal_dibuat,'summary',l.ringkasan,'format',l.format_file)),'[]') into v from public.laporan l;
  result:=result||jsonb_build_object('solo_percetakan_reports',v);
  select coalesce(jsonb_agg(p.app_data||jsonb_build_object('id',p.id,'full_name',p.full_name,'name',p.full_name,'email',u.email,'phone',p.phone,'role',p.role,'status',case p.status when 'aktif' then 'Aktif' else 'Nonaktif' end)) filter(where p.role='customer'),'[]'),coalesce(jsonb_agg(jsonb_build_object('id',p.id,'name',p.full_name,'email',u.email,'phone',p.phone,'role',p.role,'status',case p.status when 'aktif' then 'Aktif' else 'Nonaktif' end)) filter(where p.role in ('admin','operator')),'[]') into v,staff from public.profiles p join auth.users u on u.id=p.id;
  result:=result||jsonb_build_object('solo_percetakan_demo_users',v,'solo_percetakan_admin_users',staff);
 end if;
 return result;
end $$;

create or replace function public.solo_update_profile(p_changes jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare uid uuid:=public.solo_require_user(); k text; begin
 if jsonb_typeof(p_changes)<>'object' then raise exception 'Object required'; end if;
 for k in select jsonb_object_keys(p_changes) loop
  if k not in ('full_name','phone','address','preferences') then raise exception 'Protected profile field: %',k; end if;
 end loop;
 if length(coalesce(p_changes->>'full_name',''))>100 or length(coalesce(p_changes->>'phone',''))>20 or length(coalesce(p_changes->>'address',''))>2000 then raise exception 'Profile too long'; end if;
 update public.profiles set full_name=coalesce(p_changes->>'full_name',full_name),phone=coalesce(p_changes->>'phone',phone),app_data=app_data||(p_changes-array['full_name','phone']),updated_at=now() where id=uid;
 perform public.solo_customer(uid);
 update public.pelanggan c set nama=p.full_name,no_hp=p.phone,alamat=p.app_data->>'address' from public.profiles p where c.profile_id=uid and p.id=uid;
 return (select jsonb_build_object('id',id,'full_name',full_name,'phone',phone,'role',role,'status',status)||app_data from public.profiles where id=uid);
end $$;

create or replace function public.solo_record_material_usage(p_stock_id text,p_order_id text,p_qty integer) returns jsonb
language plpgsql security definer set search_path='' as $$
declare s public.stok_bahan; o public.pesanan; id uuid; begin
 perform public.solo_require_user();
 if public.solo_role() not in ('admin','operator') then raise exception 'Staff required' using errcode='42501'; end if;
 if p_qty is null or p_qty<=0 then raise exception 'Positive integer quantity required'; end if;
 select * into o from public.pesanan where kode_pesanan=p_order_id or id_pesanan::text=p_order_id for update;
 if o.id_pesanan is null or o.status_pesanan not in ('sedang_diproses','siap_diambil') then raise exception 'Active production order required'; end if;
 select * into s from public.stok_bahan where id_stok::text=p_stock_id for update;
 if s.id_stok is null or s.jumlah_stok<p_qty then raise exception 'Insufficient stock'; end if;
 update public.stok_bahan set jumlah_stok=jumlah_stok-p_qty,status_stok=case when jumlah_stok-p_qty=0 then 'habis' when jumlah_stok-p_qty<=stok_minimum then 'stok_menipis' else 'tersedia' end where id_stok=s.id_stok;
 insert into public.pemakaian_bahan(id_pesanan,id_stok,jumlah_pemakaian) values(o.id_pesanan,s.id_stok,p_qty) returning id_pemakaian into id;
 return jsonb_build_object('id',id,'stockId',s.id_stok,'orderId',o.kode_pesanan,'qty',p_qty);
end $$;

create or replace function public.solo_submit_testimonial(p_order_id text,p_rating integer,p_comment text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare uid uuid:=public.solo_require_user(); o public.pesanan; id uuid; begin
 if p_rating is null or p_rating not between 1 and 5 or p_comment is null or length(trim(p_comment)) not between 1 and 2000 then raise exception 'Invalid review'; end if;
 select ps.* into o from public.pesanan ps join public.pelanggan c using(id_pelanggan) where (ps.kode_pesanan=p_order_id or ps.id_pesanan::text=p_order_id) and c.profile_id=uid for update of ps;
 if o.id_pesanan is null or o.status_pesanan<>'selesai' or o.status_pembayaran<>'lunas' then raise exception 'Owned completed paid order required'; end if;
 if exists(select 1 from public.testimoni where id_pesanan=o.id_pesanan) then raise exception 'Order already reviewed'; end if;
 insert into public.testimoni(id_pesanan,id_pelanggan,rating,komentar,status_tampil) values(o.id_pesanan,o.id_pelanggan,p_rating,trim(p_comment),'disembunyikan') returning id_testimoni into id;
 return jsonb_build_object('id',id,'orderId',o.kode_pesanan,'rating',p_rating,'comment',trim(p_comment),'status','Disembunyikan');
end $$;

create or replace function public.solo_put_state(p_key text,p_value jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare uid uuid:=public.solo_require_user(); r text:=public.solo_role(); x jsonb; old jsonb; j jsonb; items jsonb; item jsonb;
 o public.pesanan; c uuid; owner_uid uuid; lid uuid; fid uuid; upload public.solo_uploads;
 total numeric; paid numeric; amount numeric; status text; ps text; method text; gateway public.payment_gateway;
 payment public.pembayaran; k text; seen text[]:='{}'; hist jsonb; start_day date; end_day date;
begin
 -- Serialize snapshot mutations; order/stock locks additionally protect dedicated RPCs.
 perform pg_advisory_xact_lock(20261019);
 if p_key='solo_sidebar_collapsed' then
  if jsonb_typeof(p_value)<>'boolean' then raise exception 'Boolean required'; end if;
  insert into public.solo_user_state(owner_id,sidebar_collapsed) values(uid,p_value::boolean) on conflict(owner_id) do update set sidebar_collapsed=excluded.sidebar_collapsed;
  return public.solo_get_state();
 end if;
 if jsonb_typeof(p_value) is distinct from 'array' or jsonb_array_length(p_value)>10000 then raise exception 'Bounded array required'; end if;
 if p_key in ('solo_percetakan_cart','solo_percetakan_favorites') then
  if octet_length(p_value::text)>1048576 then raise exception 'State too large'; end if;
  if p_key='solo_percetakan_cart' then
   for x in select value from jsonb_array_elements(p_value) loop perform public.solo_quote(x); end loop;
  end if;
  insert into public.solo_user_state(owner_id) values(uid) on conflict do nothing;
  update public.solo_user_state set cart=case when p_key='solo_percetakan_cart' then p_value else cart end,favorites=case when p_key='solo_percetakan_favorites' then p_value else favorites end where owner_id=uid;
 elsif p_key='solo_percetakan_notifications' then
  for x in select value from jsonb_array_elements(p_value) loop
   update public.notifikasi n set dibaca=(x->>'read')::boolean from public.pelanggan c where n.id_notifikasi::text=x->>'id' and n.id_pelanggan=c.id_pelanggan and c.profile_id=uid;
  end loop;
 elsif p_key='solo_percetakan_customer_orders' then
  for x in select value from jsonb_array_elements(p_value) loop
   if jsonb_typeof(x)<>'object' or coalesce(x->>'id','') !~ '^[A-Za-z0-9_-]{1,30}$' or x->>'id'=any(seen) then raise exception 'Invalid/duplicate order ID'; end if;
   seen:=array_append(seen,x->>'id');
   select * into o from public.pesanan where kode_pesanan=x->>'id' for update;
   if o.id_pesanan is not null then
    select profile_id into owner_uid from public.pelanggan where id_pelanggan=o.id_pelanggan;
    if owner_uid is null or (owner_uid<>uid and r not in ('admin','operator')) then raise exception 'Order ownership violation'; end if;
    old:=public.solo_order_json(o.id_pesanan);
    if x=old then continue; end if;
    if coalesce((x->>'version')::integer,-1)<>o.runtime_version then raise exception 'Stale order version'; end if;
    if o.status_pesanan in ('selesai','dibatalkan') then raise exception 'Closed order'; end if;
    for k in select jsonb_object_keys(x||old) loop
     if k not in ('status','paymentStatus','paymentMethod','paymentProof','paymentEvidenceId','paymentRejectionReason') and x->k is distinct from old->k then raise exception 'Immutable order field: %',k; end if;
    end loop;
    if r='operator' and (x-'status') is distinct from (old-'status') then raise exception 'Operator may only change production status'; end if;
    j:=old||(x-'version'); total:=o.total_harga;
   else
    if r='operator' then raise exception 'Operator cannot create orders'; end if;
    owner_uid:=coalesce((x->>'customerId')::uuid,uid);
    if r<>'admin' and owner_uid<>uid then raise exception 'Invalid owner'; end if;
    if not exists(select 1 from public.profiles profile where profile.id=owner_uid and profile.role='customer' and profile.status='aktif') then raise exception 'Active customer required'; end if;
    if coalesce(x->>'status','Menunggu Konfirmasi')<>'Menunggu Konfirmasi' or coalesce(x->>'paymentStatus','Menunggu Konfirmasi') not in ('Menunggu Konfirmasi','Menunggu Verifikasi DP') then raise exception 'New order must await confirmation'; end if;
    if jsonb_typeof(x->'items') is distinct from 'array' or jsonb_array_length(x->'items') not between 1 and 1000 then raise exception 'Order items required'; end if;
    total:=0; items:='[]';
    for item in select value from jsonb_array_elements(x->'items') loop
     perform public.solo_check_upload(item->>'fileId',owner_uid);
     item:=public.solo_quote(item); total:=total+(item->>'subtotal')::numeric; items:=items||jsonb_build_array(item);
    end loop;
    if total<=0 or total>9999999999 then raise exception 'Invalid total'; end if;
    c:=public.solo_customer(owner_uid);
    j:=(x-array['paidAt','statusHistory','version'])||jsonb_build_object('items',items,'total',total,'discount',0,'afterDiscount',total,'dp',ceil(total/2),'paidAmount',0,'createdAt',now(),'customerId',owner_uid,'status','Menunggu Konfirmasi','paymentStatus',coalesce(x->>'paymentStatus','Menunggu Konfirmasi'));
    if j->>'deliveryMethod' not in ('Ambil di Toko','Dikirim') or j->>'deliveryMethod' is null then raise exception 'Invalid delivery method'; end if;
    insert into public.pesanan(kode_pesanan,id_pelanggan,total_harga,metode_pengambilan)
     values(j->>'id',c,total,case when j->>'deliveryMethod'='Dikirim' then 'dikirim' else 'ambil_di_toko' end) returning * into o;
    for item in select value from jsonb_array_elements(items) loop
     upload:=public.solo_check_upload(item->>'fileId',owner_uid);
     insert into public.file_desain(id_pesanan,id_pelanggan,nama_file,tipe_file,ukuran_file,path_file,app_data)
      values(o.id_pesanan,c,left(upload.name,255),left(upload.type,50),upload.size::text,upload.path,jsonb_build_object('uploadId',upload.id)) returning id_file into fid;
     select id_layanan into lid from public.layanan where coalesce(runtime_key,id_layanan::text)=item->>'productId';
     insert into public.detail_pesanan(id_pesanan,id_layanan,id_file,jenis_produk,ukuran,jumlah,harga_satuan,app_data)
      values(o.id_pesanan,lid,fid,left(item->>'productName',100),left(item->'specifications'->>'size',50),(item->>'qty')::integer,(item->>'unitPrice')::numeric,item);
    end loop;
    old:=null;
   end if;
   status:=j->>'status'; ps:=j->>'paymentStatus';
   if status is null or status not in ('Menunggu Konfirmasi','Sedang Diproses','Siap Diambil','Dikirim','Diterima','Selesai','Dibatalkan') or ps is null or ps not in ('Menunggu Konfirmasi','Menunggu Verifikasi DP','Sudah Bayar DP','DP Ditolak','Menunggu Verifikasi Pelunasan','Pelunasan Ditolak','Lunas','Dibatalkan') then raise exception 'Invalid status'; end if;
   select coalesce(sum(jumlah),0) into paid from public.pembayaran where id_pesanan=o.id_pesanan and status_pembayaran='berhasil';
   if status is distinct from coalesce(old->>'status','Menunggu Konfirmasi') then
    if status='Dibatalkan' then
     if o.status_pesanan<>'menunggu_konfirmasi' or paid>0 then raise exception 'Only unpaid pending orders may cancel'; end if;
     ps:='Dibatalkan';
    elsif r not in ('admin','operator') then raise exception 'Staff transition required';
    elsif not ((o.status_pesanan='menunggu_konfirmasi' and status='Sedang Diproses') or (o.status_pesanan='sedang_diproses' and status in ('Siap Diambil','Dikirim')) or (o.status_pesanan='siap_diambil' and status in ('Diterima','Selesai')) or (o.status_pesanan='dikirim' and status='Diterima') or (o.status_pesanan='diterima' and status='Selesai')) then raise exception 'Invalid status transition'; end if;
   end if;
   if status='Siap Diambil' and j->>'deliveryMethod'<>'Ambil di Toko' or status='Dikirim' and j->>'deliveryMethod'<>'Dikirim' then raise exception 'Invalid delivery transition'; end if;
   method:=j->>'paymentMethod';
   select * into gateway from public.payment_gateway where nama_gateway=case when method='Cash' then 'Cash di Toko' else method end and status_gateway='aktif';
   if gateway.id_gateway is null or (method not in ('Cash','Cash di Toko') and (trim(gateway.kode_gateway) in ('','-'))) then raise exception 'Configured active gateway required'; end if;
   if (method in ('Cash','Cash di Toko') or coalesce((gateway.app_data->>'pickupOnly')::boolean,false)) and j->>'deliveryMethod'<>'Ambil di Toko' then raise exception 'Pickup-only payment method'; end if;
   if ps in ('Menunggu Verifikasi DP','Menunggu Verifikasi Pelunasan') then
    if method not in ('Cash','Cash di Toko') then upload:=public.solo_check_upload(coalesce(nullif(j->>'paymentEvidenceId',''),j->>'paymentProof'),owner_uid); end if;
   end if;
   if ps is distinct from coalesce(old->>'paymentStatus','Menunggu Konfirmasi') and ps<>'Dibatalkan' then
    if ps in ('Menunggu Verifikasi DP','Menunggu Verifikasi Pelunasan') then
     if (ps='Menunggu Verifikasi DP' and coalesce(old->>'paymentStatus','Menunggu Konfirmasi') not in ('Menunggu Konfirmasi','DP Ditolak')) or (ps='Menunggu Verifikasi Pelunasan' and coalesce(old->>'paymentStatus','') not in ('Sudah Bayar DP','Pelunasan Ditolak')) then raise exception 'Invalid payment submission'; end if;
     if exists(select 1 from public.pembayaran where id_pesanan=o.id_pesanan and status_pembayaran='menunggu_konfirmasi') then raise exception 'Payment already pending'; end if;
     amount:=case when ps='Menunggu Verifikasi DP' then ceil(total/2) else total-paid end;
     insert into public.pembayaran(id_pesanan,id_gateway,jenis_pembayaran,metode_pembayaran,jumlah,bukti_pembayaran,app_data)
      values(o.id_pesanan,gateway.id_gateway,case when ps='Menunggu Verifikasi DP' then 'dp' else 'pelunasan' end,case when method in ('Cash','Cash di Toko') then 'cash' when gateway.jenis='qris' then 'qris' when gateway.jenis='e_wallet' then 'e_wallet' else 'transfer_bank' end,amount,upload.path,jsonb_build_object('uploadId',upload.id));
    elsif ps in ('Sudah Bayar DP','Lunas','DP Ditolak','Pelunasan Ditolak') then
     if r<>'admin' then raise exception 'Admin payment verification required'; end if;
     select * into payment from public.pembayaran where id_pesanan=o.id_pesanan and status_pembayaran='menunggu_konfirmasi' order by tanggal_pembayaran limit 1 for update;
     if payment.id_pembayaran is null and method in ('Cash','Cash di Toko') and ps in ('Sudah Bayar DP','Lunas') and coalesce(old->>'paymentStatus','') in ('Menunggu Konfirmasi','Sudah Bayar DP') then
      amount:=case when ps='Sudah Bayar DP' then ceil(total/2)-paid else total-paid end;
      if amount<=0 then raise exception 'No outstanding cash amount'; end if;
      insert into public.pembayaran(id_pesanan,id_gateway,jenis_pembayaran,metode_pembayaran,jumlah)
       values(o.id_pesanan,gateway.id_gateway,case when ps='Sudah Bayar DP' then 'dp' else 'pelunasan' end,'cash',amount) returning * into payment;
     end if;
     if payment.id_pembayaran is null then raise exception 'Pending payment evidence required'; end if;
     if not (method in ('Cash','Cash di Toko') and ps in ('Sudah Bayar DP','Lunas') and old->>'paymentStatus' in ('Menunggu Konfirmasi','Sudah Bayar DP')) and ((old->>'paymentStatus'='Menunggu Verifikasi DP' and ps not in ('Sudah Bayar DP','DP Ditolak')) or (old->>'paymentStatus'='Menunggu Verifikasi Pelunasan' and ps not in ('Lunas','Pelunasan Ditolak')) or old->>'paymentStatus' not in ('Menunggu Verifikasi DP','Menunggu Verifikasi Pelunasan')) then raise exception 'Invalid verification transition'; end if;
     if j->>'paymentEvidenceId' is distinct from old->>'paymentEvidenceId' or j->>'paymentProof' is distinct from old->>'paymentProof' or method is distinct from old->>'paymentMethod' then raise exception 'Evidence immutable during verification'; end if;
     if ps in ('DP Ditolak','Pelunasan Ditolak') and length(trim(coalesce(j->>'paymentRejectionReason',''))) not between 1 and 2000 then raise exception 'Rejection reason required'; end if;
     if ps in ('Sudah Bayar DP','Lunas') and payment.jumlah<>(case when ps='Sudah Bayar DP' then ceil(total/2)-paid else total-paid end) then raise exception 'Payment amount must match server balance'; end if;
     if ps in ('Sudah Bayar DP','Lunas') and paid+payment.jumlah>total then raise exception 'Overpayment'; end if;
     update public.pembayaran set status_pembayaran=case when ps in ('Sudah Bayar DP','Lunas') then 'berhasil' else 'ditolak' end,keterangan=j->>'paymentRejectionReason' where id_pembayaran=payment.id_pembayaran;
    else raise exception 'Invalid payment transition'; end if;
   elsif old is not null and (j->>'paymentEvidenceId' is distinct from old->>'paymentEvidenceId' or j->>'paymentProof' is distinct from old->>'paymentProof' or method is distinct from old->>'paymentMethod') then raise exception 'Evidence changes require submission transition';
   end if;
   select coalesce(sum(jumlah),0) into paid from public.pembayaran where id_pesanan=o.id_pesanan and status_pembayaran='berhasil';
   if status in ('Sedang Diproses','Siap Diambil') and paid<ceil(total/2) then raise exception 'Confirmed DP required'; end if;
   if status in ('Dikirim','Diterima','Selesai') and paid<>total then raise exception 'Confirmed full payment required'; end if;
   hist:=coalesce(old->'statusHistory','[]');
   if old is null or status is distinct from old->>'status' then hist:=hist||jsonb_build_array(jsonb_build_object('status',status,'label',status,'at',now(),'date',now())); end if;
   if old is null or ps is distinct from old->>'paymentStatus' then hist:=hist||jsonb_build_array(jsonb_build_object('status',ps,'paymentStatus',ps,'label',ps,'at',now(),'date',now())); end if;
   j:=j||jsonb_build_object('paymentStatus',ps,'paidAmount',paid,'statusHistory',hist);
   if paid=total and old->>'paidAt' is null then j:=j||jsonb_build_object('paidAt',now()); end if;
   update public.pesanan set status_pesanan=case status when 'Menunggu Konfirmasi' then 'menunggu_konfirmasi' when 'Sedang Diproses' then 'sedang_diproses' when 'Siap Diambil' then 'siap_diambil' when 'Dikirim' then 'dikirim' when 'Diterima' then 'diterima' when 'Selesai' then 'selesai' when 'Dibatalkan' then 'dibatalkan' else null end,
    status_pembayaran=case when status='Dibatalkan' then 'dibatalkan' when paid=total then 'lunas' when paid>0 then 'sudah_bayar_dp' else 'menunggu_konfirmasi' end,
    app_data=j,runtime_version=runtime_version+1 where id_pesanan=o.id_pesanan;
   insert into public.notifikasi(id_pelanggan,id_pesanan,tipe,judul,pesan) values(o.id_pelanggan,o.id_pesanan,'pesanan','Pesanan diperbarui',o.kode_pesanan||': '||status||'. Pembayaran: '||ps);
  end loop;
 elsif p_key='solo_percetakan_products' and r='admin' then
  -- Snapshot removal deactivates catalog rows; historical foreign keys survive.
  if exists(select 1 from jsonb_array_elements(p_value) entry where jsonb_typeof(entry)<>'object' or coalesce(entry->>'id','')='') or
     (select count(*) from jsonb_array_elements(p_value))<>(select count(distinct entry->>'id') from jsonb_array_elements(p_value) entry) then raise exception 'Unique product IDs required'; end if;
  for x in select value from jsonb_array_elements(p_value) loop
   if length(trim(coalesce(x->>'name','')))=0 or (x->>'price')::numeric<=0 then raise exception 'Positive catalog price required'; end if;
   if x->>'id'='kartu-nama' then
    if x->>'pricingVersion' is distinct from '2' or x->>'packSize' is distinct from '1' or x->>'pricingMode' is distinct from 'per-piece' then raise exception 'Card pricing v2 required'; end if;
    for j in select value from jsonb_each(x->'materialPrices') loop
     if j<>'null'::jsonb and (jsonb_typeof(j)<>'number' or j::numeric<=0) then raise exception 'Invalid material rate'; end if;
    end loop;
    for j in select value from jsonb_each(x->'finishingPrices') loop
     if j<>'null'::jsonb and (jsonb_typeof(j)<>'number' or j::numeric<0) then raise exception 'Invalid finishing rate'; end if;
    end loop;
    if (x->'materialPrices'->>'Art Carton 260 gsm')::numeric is distinct from (x->>'price')::numeric then raise exception 'Base material price mismatch'; end if;
   end if;
   update public.layanan set status_layanan='aktif',nama_layanan=left(x->>'name',100),harga_dasar=(x->>'price')::numeric,deskripsi=x->>'description',app_data=x-array['id','price','name'] where coalesce(runtime_key,id_layanan::text)=x->>'id';
   if not found then
    insert into public.layanan(id_kategori,nama_layanan,harga_dasar,runtime_key,deskripsi,app_data)
    select id_kategori,left(x->>'name',100),(x->>'price')::numeric,x->>'id',x->>'description',x-array['id','price','name'] from public.kategori_layanan where nama_kategori='Percetakan';
   end if;
  end loop;
  update public.layanan l set status_layanan='nonaktif' where l.status_layanan='aktif' and not exists(select 1 from jsonb_array_elements(p_value) entry where entry->>'id'=coalesce(l.runtime_key,l.id_layanan::text));
 elsif p_key='solo_percetakan_stock' and r='admin' then
  for x in select value from jsonb_array_elements(p_value) loop
   if (x->>'qty')::integer<0 or (x->>'min')::integer<0 or (x->>'buyPrice')::numeric<0 or length(trim(coalesce(x->>'name','')))=0 then raise exception 'Invalid stock'; end if;
   update public.stok_bahan set nama_bahan=left(x->>'name',100),satuan=left(coalesce(x->>'unit','lembar'),50),jumlah_stok=(x->>'qty')::integer,stok_minimum=(x->>'min')::integer,harga_beli=(x->>'buyPrice')::numeric,app_data=x-array['id','qty','min','buyPrice','name'] where id_stok::text=x->>'id';
   if not found then insert into public.stok_bahan(nama_bahan,satuan,jumlah_stok,stok_minimum,harga_beli,app_data) values(left(x->>'name',100),left(coalesce(x->>'unit','lembar'),50),(x->>'qty')::integer,(x->>'min')::integer,(x->>'buyPrice')::numeric,x-array['id','qty','min','buyPrice','name']); end if;
  end loop;
 elsif p_key='solo_percetakan_payment_gateways' and r='admin' then
  for x in select value from jsonb_array_elements(p_value) loop
   if x ? 'apiKey' or x ? 'api_key' or x->>'status' not in ('Aktif','Nonaktif') or length(trim(coalesce(x->>'name','')))=0 then raise exception 'Invalid manual gateway'; end if;
   if x->>'status'='Aktif' and x->>'name' not in ('Cash','Cash di Toko') and trim(coalesce(x->>'code','')) in ('','-') then raise exception 'Configure destination before activation'; end if;
   update public.payment_gateway set nama_gateway=left(x->>'name',100),jenis=coalesce(x->>'type','transfer_bank'),kode_gateway=coalesce(x->>'code',''),status_gateway=case x->>'status' when 'Aktif' then 'aktif' else 'nonaktif' end,app_data=x-array['id','name','code','status','apiKey','api_key'] where id_gateway::text=x->>'id';
   if not found then insert into public.payment_gateway(nama_gateway,jenis,kode_gateway,status_gateway,app_data) values(left(x->>'name',100),coalesce(x->>'type','transfer_bank'),coalesce(x->>'code',''),case x->>'status' when 'Aktif' then 'aktif' else 'nonaktif' end,x-array['id','name','code','status','apiKey','api_key']); end if;
  end loop;
 elsif p_key='solo_percetakan_reports' and r='admin' then
  for x in select value from jsonb_array_elements(p_value) loop
   if exists(select 1 from public.laporan where id_laporan::text=x->>'id' or app_data->>'runtimeId'=x->>'id') then continue; end if;
   if coalesce(x->>'period','') !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' then raise exception 'Monthly period required'; end if;
   start_day:=((x->>'period')||'-01')::date; end_day:=(start_day+interval '1 month - 1 day')::date;
   select coalesce(sum(p.jumlah),0) into total from public.pembayaran p join public.pesanan report_order using(id_pesanan) where report_order.tanggal_pesanan::date between start_day and end_day and p.status_pembayaran='berhasil';
   insert into public.laporan(jenis_laporan,periode_awal,periode_akhir,format_file,ringkasan,app_data)
   values(coalesce(x->>'type','Penjualan'),start_day,end_day,'csv','Pembayaran terverifikasi: Rp '||total,jsonb_build_object('runtimeId',x->>'id','period',x->>'period','summary','Pembayaran terverifikasi: Rp '||total,'createdAt',now(),'total',total,'createdBy',uid));
  end loop;
 elsif p_key='solo_percetakan_testimonials' and r='admin' then
  if (select count(*) from public.testimoni)<>jsonb_array_length(p_value) or
     (select count(distinct entry->>'id') from jsonb_array_elements(p_value) entry)<>jsonb_array_length(p_value) or
     exists(select 1 from jsonb_array_elements(p_value) entry where not exists(select 1 from public.testimoni t where t.id_testimoni::text=entry->>'id')) then
   raise exception 'Testimonial deletion/creation is unsupported; use moderation status Disembunyikan to preserve the review audit trail' using errcode='42501';
  end if;
  for x in select value from jsonb_array_elements(p_value) loop
   if x->>'status' not in ('Tampil','Disembunyikan') then raise exception 'Invalid moderation status'; end if;
   update public.testimoni set status_tampil=case x->>'status' when 'Tampil' then 'tampil' else 'disembunyikan' end where id_testimoni::text=x->>'id';
  end loop;
 elsif p_key in ('solo_percetakan_admin_users','solo_percetakan_demo_users') then
  raise exception 'Account role/status changes require trusted SQL administration; browser account-state writes are disabled' using errcode='42501';
 else
  raise exception 'Unsupported or protected state key: %. Use dedicated RPC or trusted SQL administration',p_key using errcode='42501';
 end if;
 return public.solo_get_state();
end $$;

-- Function ACLs are explicit, including helpers (default PUBLIC EXECUTE is unsafe).
do $$ declare f record; begin
 for f in select p.oid::regprocedure as sig from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and (p.proname like 'solo_%' or p.proname='handle_new_user') loop
  execute format('revoke all on function %s from public,anon,authenticated',f.sig);
 end loop;
end $$;
grant execute on function public.solo_role() to anon,authenticated;
grant execute on function public.solo_get_state() to anon,authenticated;
grant execute on function public.solo_put_state(text,jsonb),public.solo_update_profile(jsonb),public.solo_record_material_usage(text,text,integer),public.solo_submit_testimonial(text,integer,text) to authenticated;
notify pgrst,'reload schema';
commit;
