-- SOLO PERCETAKAN: SQL LENGKAP SISTEM
-- Disusun 3 November 2026. Jalankan sebagai pemilik project di Supabase SQL Editor.
-- Mencakup tabel dasar dan seluruh migrasi aktif, tanpa seed demo schema lama.
-- Tidak membuat password Auth atau menerapkan Edge Functions.
-- Stok tetap MANUAL; pengurangan stok otomatis dinonaktifkan.
-- Simpan backup database sebelum menjalankan pada project berisi data.

begin;
create extension if not exists pgcrypto;

-- TABEL DASAR (tidak menimpa tabel yang telah ada)
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text not null default '',
  phone text,
  role text not null default 'customer' check (role in ('customer', 'admin', 'operator')),
  status text not null default 'aktif' check (status in ('aktif', 'nonaktif')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.pelanggan (
  id_pelanggan uuid primary key default gen_random_uuid(),
  profile_id uuid unique references public.profiles(id) on delete cascade,
  nama varchar(100) not null,
  email varchar(100) not null unique,
  password_hash varchar(255) not null default 'managed_by_supabase_auth',
  no_hp varchar(20),
  alamat text,
  tanggal_daftar timestamptz not null default now(),
  status_akun text not null default 'aktif' check (status_akun in ('aktif', 'nonaktif')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.admin (
  id_admin uuid primary key default gen_random_uuid(),
  nama varchar(100) not null,
  email varchar(100) not null unique,
  password_hash varchar(255) not null,
  role text not null default 'admin' check (role in ('admin', 'operator')),
  status_akun text not null default 'aktif' check (status_akun in ('aktif', 'nonaktif')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.pengguna (
  id_pengguna uuid primary key default gen_random_uuid(),
  nama varchar(100) not null,
  email varchar(100) not null unique,
  password_hash varchar(255) not null default 'managed_by_admin',
  role text not null default 'operator' check (role in ('admin', 'operator', 'customer')),
  status text not null default 'aktif' check (status in ('aktif', 'nonaktif')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.kategori_layanan (
  id_kategori uuid primary key default gen_random_uuid(),
  nama_kategori varchar(100) not null unique,
  deskripsi text,
  status_kategori text not null default 'aktif' check (status_kategori in ('aktif', 'nonaktif')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.layanan (
  id_layanan uuid primary key default gen_random_uuid(),
  id_kategori uuid not null references public.kategori_layanan(id_kategori) on delete restrict,
  nama_layanan varchar(100) not null unique,
  deskripsi text,
  harga_dasar numeric(12,2) not null default 0 check (harga_dasar >= 0),
  satuan varchar(50) not null default 'pcs',
  estimasi_waktu integer not null default 1 check (estimasi_waktu > 0),
  status_layanan text not null default 'aktif' check (status_layanan in ('aktif', 'nonaktif')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.pesanan (
  id_pesanan uuid primary key default gen_random_uuid(),
  kode_pesanan varchar(30) not null unique,
  id_pelanggan uuid references public.pelanggan(id_pelanggan) on delete set null,
  tanggal_pesanan timestamptz not null default now(),
  status_pesanan text not null default 'menunggu_konfirmasi' check (status_pesanan in ('menunggu_konfirmasi', 'sedang_diproses', 'siap_diambil', 'dikirim', 'diterima', 'selesai', 'dibatalkan')),
  metode_pengambilan text not null default 'ambil_di_toko' check (metode_pengambilan in ('ambil_di_toko', 'dikirim')),
  status_pembayaran text not null default 'menunggu_konfirmasi' check (status_pembayaran in ('menunggu_konfirmasi', 'sudah_bayar_dp', 'lunas', 'dibatalkan')),
  total_harga numeric(12,2) not null default 0 check (total_harga >= 0),
  catatan text,
  tenggat_waktu date,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.detail_pesanan (
  id_detail uuid primary key default gen_random_uuid(),
  id_pesanan uuid not null references public.pesanan(id_pesanan) on delete cascade,
  id_layanan uuid not null references public.layanan(id_layanan) on delete restrict,
  id_file uuid,
  jenis_produk varchar(100) not null,
  ukuran varchar(50),
  jumlah integer not null check (jumlah > 0),
  harga_satuan numeric(12,2) not null default 0 check (harga_satuan >= 0),
  subtotal numeric(12,2) generated always as (jumlah * harga_satuan) stored,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.file_desain (
  id_file uuid primary key default gen_random_uuid(),
  id_pesanan uuid not null references public.pesanan(id_pesanan) on delete cascade,
  id_pelanggan uuid references public.pelanggan(id_pelanggan) on delete set null,
  nama_file varchar(255) not null,
  tipe_file varchar(50) not null,
  ukuran_file varchar(20),
  path_file text not null,
  tanggal_upload timestamptz not null default now(),
  status_file text not null default 'menunggu_review' check (status_file in ('menunggu_review', 'valid', 'perlu_revisi', 'ditolak')),
  catatan_review text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.payment_gateway (
  id_gateway uuid primary key default gen_random_uuid(),
  nama_gateway varchar(100) not null unique,
  jenis varchar(50) not null,
  kode_gateway varchar(250) not null,
  api_key varchar(255) not null default 'manual',
  status_gateway text not null default 'aktif' check (status_gateway in ('aktif', 'nonaktif')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.pembayaran (
  id_pembayaran uuid primary key default gen_random_uuid(),
  id_pesanan uuid not null references public.pesanan(id_pesanan) on delete cascade,
  id_gateway uuid references public.payment_gateway(id_gateway) on delete set null,
  jenis_pembayaran text not null check (jenis_pembayaran in ('dp', 'pelunasan')),
  metode_pembayaran text not null check (metode_pembayaran in ('transfer_bank', 'e_wallet', 'qris', 'cash')),
  jumlah numeric(12,2) not null check (jumlah > 0),
  status_pembayaran text not null default 'menunggu_konfirmasi' check (status_pembayaran in ('menunggu_konfirmasi', 'berhasil', 'ditolak', 'dibatalkan')),
  tanggal_pembayaran timestamptz not null default now(),
  bukti_pembayaran varchar(255),
  keterangan text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.stok_bahan (
  id_stok uuid primary key default gen_random_uuid(),
  nama_bahan varchar(100) not null unique,
  satuan varchar(50) not null,
  jumlah_stok integer not null default 0 check (jumlah_stok >= 0),
  stok_minimum integer not null default 0 check (stok_minimum >= 0),
  harga_beli numeric(12,2) not null default 0 check (harga_beli >= 0),
  status_stok text not null default 'tersedia' check (status_stok in ('tersedia', 'stok_menipis', 'habis')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.pemakaian_bahan (
  id_pemakaian uuid primary key default gen_random_uuid(),
  id_pesanan uuid references public.pesanan(id_pesanan) on delete set null,
  id_stok uuid not null references public.stok_bahan(id_stok) on delete restrict,
  jumlah_pemakaian integer not null check (jumlah_pemakaian > 0),
  tanggal_pemakaian timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create table if not exists public.testimoni (
  id_testimoni uuid primary key default gen_random_uuid(),
  id_pelanggan uuid references public.pelanggan(id_pelanggan) on delete set null,
  id_pesanan uuid references public.pesanan(id_pesanan) on delete set null,
  rating integer not null check (rating between 1 and 5),
  komentar text not null,
  tanggal_testimoni timestamptz not null default now(),
  status_tampil text not null default 'tampil' check (status_tampil in ('tampil', 'disembunyikan')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.laporan (
  id_laporan uuid primary key default gen_random_uuid(),
  id_admin uuid references public.admin(id_admin) on delete set null,
  jenis_laporan text not null,
  periode_awal date not null,
  periode_akhir date not null,
  tanggal_dibuat timestamptz not null default now(),
  format_file varchar(50) not null default 'csv',
  file_laporan varchar(255),
  ringkasan text,
  created_at timestamptz not null default now()
);

create table if not exists public.notifikasi (
  id_notifikasi uuid primary key default gen_random_uuid(),
  id_pelanggan uuid references public.pelanggan(id_pelanggan) on delete cascade,
  id_pesanan uuid references public.pesanan(id_pesanan) on delete cascade,
  tipe text not null default 'pesanan' check (tipe in ('pesanan', 'pembayaran', 'promo', 'sistem')),
  judul varchar(160) not null,
  pesan text not null,
  dibaca boolean not null default false,
  tanggal_notifikasi timestamptz not null default now()
);

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users(id) on delete set null,
  customer_name text not null,
  email text not null,
  phone text not null,
  product text not null,
  quantity integer not null check (quantity > 0),
  notes text,
  status text not null default 'baru',
  created_at timestamptz not null default now()
);

create index if not exists pelanggan_profile_id_idx on public.pelanggan(profile_id);
create index if not exists pesanan_pelanggan_idx on public.pesanan(id_pelanggan);
create index if not exists pesanan_status_idx on public.pesanan(status_pesanan);
create index if not exists detail_pesanan_pesanan_idx on public.detail_pesanan(id_pesanan);
create index if not exists file_desain_pesanan_idx on public.file_desain(id_pesanan);
create index if not exists pembayaran_pesanan_idx on public.pembayaran(id_pesanan);
create index if not exists pemakaian_pesanan_idx on public.pemakaian_bahan(id_pesanan);
create index if not exists notifikasi_pelanggan_idx on public.notifikasi(id_pelanggan, dibaca);
create index if not exists orders_user_id_idx on public.orders(user_id);
create index if not exists orders_created_at_idx on public.orders(created_at desc);


-- ============================================================
-- SUMBER: 20261019_runtime.sql
-- ============================================================
-- Run as postgres in Supabase SQL Editor. Transactional; never imports demo orders.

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



-- ============================================================
-- SUMBER: 20261019_customer_workflow.sql
-- ============================================================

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



-- ============================================================
-- SUMBER: 20261020_chat.sql
-- ============================================================

create table if not exists public.solo_messages (
 id uuid primary key default gen_random_uuid(),
 customer_id uuid not null references public.profiles(id),
 sender_id uuid not null default auth.uid() references public.profiles(id),
 body text not null check(length(trim(body)) between 1 and 2000),
 created_at timestamptz not null default now()
);
create index if not exists solo_messages_customer_time on public.solo_messages(customer_id,created_at);
alter table public.solo_messages enable row level security;
revoke all on public.solo_messages from anon,authenticated;
grant select on public.solo_messages to authenticated;
grant insert(customer_id,body) on public.solo_messages to authenticated;
drop policy if exists solo_chat_read on public.solo_messages;
create policy solo_chat_read on public.solo_messages for select to authenticated
 using(public.solo_role()='admin' or (public.solo_role()='customer' and customer_id=auth.uid()));
drop policy if exists solo_chat_send on public.solo_messages;
create policy solo_chat_send on public.solo_messages for insert to authenticated
 with check(sender_id=auth.uid() and (
  (public.solo_role()='customer' and customer_id=auth.uid()) or
  (public.solo_role()='admin' and exists(select 1 from public.profiles p where p.id=customer_id and p.role='customer' and p.status='aktif'))
 ));
notify pgrst, 'reload schema';



-- ============================================================
-- SUMBER: 20261020_customer_repairs.sql
-- ============================================================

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



-- ============================================================
-- SUMBER: 20261020_admin_repairs.sql
-- ============================================================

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



-- ============================================================
-- SUMBER: 20261020_admin_delete_catalog.sql
-- ============================================================

create or replace function public.solo_admin_delete_catalog(p_kind text,p_id uuid) returns jsonb
language plpgsql security definer set search_path='' as $$
begin
 perform public.solo_require_user();
 if public.solo_role()<>'admin' then raise exception 'Admin required'; end if;
 perform pg_advisory_xact_lock(20261019);
 if p_kind='stock' then
  if exists(select 1 from public.pemakaian_bahan where id_stok=p_id) then raise exception 'Bahan sudah memiliki riwayat pemakaian dan tidak dapat dihapus.'; end if;
  delete from public.stok_bahan where id_stok=p_id;
  if not found then raise exception 'Bahan tidak ditemukan'; end if;
 elsif p_kind='gateway' then
  if exists(select 1 from public.pembayaran where id_gateway=p_id) then raise exception 'Gateway sudah digunakan pembayaran. Nonaktifkan gateway, jangan hapus riwayatnya.'; end if;
  delete from public.payment_gateway where id_gateway=p_id;
  if not found then raise exception 'Gateway tidak ditemukan'; end if;
 else raise exception 'Invalid catalog type';
 end if;
 return jsonb_build_object('deleted',p_id,'kind',p_kind);
end $$;
revoke all on function public.solo_admin_delete_catalog(text,uuid) from public,anon;
grant execute on function public.solo_admin_delete_catalog(text,uuid) to authenticated;
notify pgrst,'reload schema';



-- ============================================================
-- SUMBER: 20261020_profile_read_fix.sql
-- ============================================================

-- Preserve existing row-level policies and grant no access to anonymous users.
grant select(id,full_name,phone,role,status,app_data) on public.profiles to authenticated;
notify pgrst, 'reload schema';



-- ============================================================
-- SUMBER: 20261027_order_workflow.sql
-- ============================================================
-- Automatic verified payment / production workflow. Run after the existing runtime migrations.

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
    if x ?| array['productionProofId','productionCompletedAt'] then raise exception 'Production proof must be submitted by admin'; end if;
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
   if old is not null and r='admin' and ps='Sudah Bayar DP' and old->>'paymentStatus'='Menunggu Verifikasi DP' then
    status:='Sedang Diproses'; j:=j||jsonb_build_object('status',status);
   end if;
   if old is not null and ps='Menunggu Verifikasi Pelunasan' and ps is distinct from old->>'paymentStatus' and nullif(old->>'productionProofId','') is null then raise exception 'Bukti hasil produksi selesai belum tersedia'; end if;
   if old is not null and r='admin' and ps='Lunas' and old->>'paymentStatus'='Menunggu Verifikasi Pelunasan' then
    if nullif(old->>'productionProofId','') is null then raise exception 'Bukti hasil produksi selesai belum tersedia'; end if;
    status:=case when j->>'deliveryMethod'='Dikirim' then 'Dikirim' else 'Siap Diambil' end;
    j:=j||jsonb_build_object('status',status);
   end if;
   if status in ('Siap Diambil','Dikirim') and nullif(j->>'productionProofId','') is null then raise exception 'Bukti hasil produksi selesai wajib diunggah'; end if;
   if status='Siap Diambil' and ps<>'Lunas' then raise exception 'Pelunasan harus diverifikasi'; end if;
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

create or replace function public.solo_finish_production(p_order_id text,p_upload_id text,p_version integer) returns jsonb
language plpgsql security definer set search_path='' as $$
declare uid uuid:=public.solo_require_user(); o public.pesanan; u public.solo_uploads; j jsonb; target text;
begin
 perform pg_advisory_xact_lock(20261019);
 if public.solo_role()<>'admin' then raise exception 'Admin required'; end if;
 select * into o from public.pesanan where kode_pesanan=p_order_id for update;
 if o.id_pesanan is null or o.status_pesanan<>'sedang_diproses' then raise exception 'Pesanan harus sedang diproses'; end if;
 if o.runtime_version<>p_version then raise exception 'Stale order version'; end if;
 if o.app_data->>'productionProofId' is not null then raise exception 'Bukti hasil selesai sudah tersedia'; end if;
 u:=public.solo_check_upload(p_upload_id,uid);
 if u.type not in ('image/jpeg','image/png','image/webp','application/pdf') then raise exception 'Bukti harus JPG, PNG, WebP atau PDF'; end if;
 j:=public.solo_order_json(o.id_pesanan);
 if (j->>'paidAmount')::numeric < (j->>'dp')::numeric then raise exception 'DP harus diverifikasi'; end if;
 target:=case when (j->>'paidAmount')::numeric=o.total_harga then case when o.metode_pengambilan='dikirim' then 'Dikirim' else 'Siap Diambil' end else 'Sedang Diproses' end;
 j:=o.app_data||jsonb_build_object('productionProofId',u.id,'productionCompletedAt',now(),'status',target,'statusHistory',coalesce(o.app_data->'statusHistory','[]')||jsonb_build_array(jsonb_build_object('status','Barang Selesai','at',now())));
 if target<>'Sedang Diproses' then j:=j||jsonb_build_object('statusHistory',j->'statusHistory'||jsonb_build_array(jsonb_build_object('status',target,'at',now()))); end if;
 update public.pesanan set app_data=j,status_pesanan=case target when 'Dikirim' then 'dikirim' when 'Siap Diambil' then 'siap_diambil' else 'sedang_diproses' end,runtime_version=runtime_version+1 where id_pesanan=o.id_pesanan;
 insert into public.notifikasi(id_pelanggan,id_pesanan,tipe,judul,pesan) values(o.id_pelanggan,o.id_pesanan,'pesanan','Hasil cetak selesai',o.kode_pesanan||': hasil cetak selesai. Silakan periksa bukti dan ajukan pelunasan.');
 return public.solo_get_state();
end $$;
create or replace function public.solo_complete_order(p_order_id text) returns jsonb
language plpgsql security definer set search_path='' as $$
declare uid uuid:=public.solo_require_user(); o public.pesanan; paid numeric;
begin
 perform pg_advisory_xact_lock(20261019);
 select o1.* into o from public.pesanan o1 join public.pelanggan c using(id_pelanggan) where o1.kode_pesanan=p_order_id and c.profile_id=uid for update of o1;
 if public.solo_role()<>'customer' or o.id_pesanan is null then raise exception 'Pesanan tidak ditemukan'; end if;
 if o.status_pesanan='selesai' then return public.solo_get_state(); end if;
 if o.status_pesanan not in ('dikirim','diterima','siap_diambil') then raise exception 'Pesanan belum dapat diselesaikan'; end if;
 select coalesce(sum(jumlah),0) into paid from public.pembayaran where id_pesanan=o.id_pesanan and status_pembayaran='berhasil';
 if paid<>o.total_harga then raise exception 'Pelunasan harus diverifikasi'; end if;
 update public.pesanan set status_pesanan='selesai',runtime_version=runtime_version+1,app_data=app_data||jsonb_build_object('status','Selesai','completedAt',now(),'statusHistory',coalesce(app_data->'statusHistory','[]')||jsonb_build_array(jsonb_build_object('status','Selesai','at',now()))) where id_pesanan=o.id_pesanan;
 insert into public.notifikasi(id_pelanggan,id_pesanan,tipe,judul,pesan) values(o.id_pelanggan,o.id_pesanan,'pesanan','Pesanan selesai',o.kode_pesanan||': terima kasih. Berikan penilaian untuk hasil cetak Anda.');
 return public.solo_get_state();
end $$;
create or replace function public.solo_can_read_production(p_path text) returns boolean
language sql stable security definer set search_path='' as $$
 select public.solo_role()='customer' and exists(select 1 from public.pesanan o join public.pelanggan c using(id_pelanggan) join public.solo_uploads u on u.id::text=o.app_data->>'productionProofId' where c.profile_id=auth.uid() and u.path=p_path)
$$;
drop policy if exists solo_production_upload_read on public.solo_uploads;
create policy solo_production_upload_read on public.solo_uploads for select to authenticated using(public.solo_can_read_production(path));
drop policy if exists solo_storage_fence on storage.objects;
create policy solo_storage_fence on storage.objects as restrictive for all to anon,authenticated
 using(bucket_id<>'solo-private' or (public.solo_role() is not null and (split_part(name,'/',1)=auth.uid()::text or public.solo_role()='admin' or public.solo_can_read_production(name))))
 with check(bucket_id<>'solo-private' or (public.solo_role() is not null and split_part(name,'/',1)=auth.uid()::text));
drop policy if exists solo_production_storage_read on storage.objects;
create policy solo_production_storage_read on storage.objects for select to authenticated using(bucket_id='solo-private' and public.solo_can_read_production(name));
revoke all on function public.solo_finish_production(text,text,integer),public.solo_complete_order(text),public.solo_can_read_production(text) from public,anon;
grant execute on function public.solo_finish_production(text,text,integer),public.solo_complete_order(text),public.solo_can_read_production(text) to authenticated;
-- Repair verified DP orders still awaiting a separate manual status click.
update public.pesanan set status_pesanan='sedang_diproses',runtime_version=runtime_version+1,
 app_data=app_data||jsonb_build_object('status','Sedang Diproses','statusHistory',coalesce(app_data->'statusHistory','[]')||jsonb_build_array(jsonb_build_object('status','Sedang Diproses','at',now())))
 where status_pesanan='menunggu_konfirmasi' and app_data->>'paymentStatus' in ('Sudah Bayar DP','Lunas')
 and (select coalesce(sum(jumlah),0) from public.pembayaran p where p.id_pesanan=pesanan.id_pesanan and p.status_pembayaran='berhasil')>=ceil(total_harga/2);
notify pgrst, 'reload schema';



-- ============================================================
-- SUMBER: 20261027_variant_pricing.sql
-- ============================================================
-- Per-product material price + finishing surcharge, per package (cards remain per pcs).

create or replace function public.solo_quote(p_item jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare p public.layanan; q integer; rate numeric; area numeric:=1; w numeric; h numeric; s jsonb; paper text; finish text; finish_rate numeric; default_paper text; default_finish text;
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
 else
  default_paper:=coalesce(p.app_data->'specificationOptions'->'paper'->>0,case when p.runtime_key='banner' then 'Flexi 280 gsm' else 'Art Carton 260 gsm' end);
  default_finish:=coalesce(p.app_data->'specificationOptions'->'finish'->>0,case when p.runtime_key='banner' then 'Tanpa finishing' else 'Tanpa laminasi' end);
  paper:=coalesce(s->>'paper',default_paper); finish:=coalesce(s->>'finish',default_finish);
  if coalesce(p.app_data->'materialPrices','{}') ? paper then
   rate:=(p.app_data->'materialPrices'->>paper)::numeric;
  elsif paper=default_paper then rate:=p.harga_dasar;
  else raise exception 'Harga bahan belum tersedia'; end if;
  if coalesce(p.app_data->'finishingPrices','{}') ? finish then
   finish_rate:=(p.app_data->'finishingPrices'->>finish)::numeric;
  elsif finish=default_finish then finish_rate:=0;
  else raise exception 'Harga finishing belum tersedia'; end if;
  if rate is null or rate<=0 or finish_rate is null or finish_rate<0 then raise exception 'Tarif bahan/finishing belum tersedia'; end if;
  rate:=rate+finish_rate;
  s:=s||jsonb_build_object('paper',paper,'finish',finish);
 end if;
 if rate*q>9999999999 then raise exception 'Order exceeds supported total'; end if;
 return p_item||jsonb_build_object('productName',p.nama_layanan,'unitPrice',rate,'subtotal',rate*q,'specifications',s,'areaMultiplier',area::double precision,'quantityUnit',case when p.runtime_key='kartu-nama' then 'pcs' else 'paket' end,'packSize',case when p.runtime_key='kartu-nama' then 1 else coalesce((p.app_data->>'packSize')::integer,100) end);
end $$;
notify pgrst, 'reload schema';



-- ============================================================
-- SUMBER: 20261027_gallery_setup.sql
-- ============================================================
-- Galeri foto pelanggan: prasyarat runtime sudah terpasang.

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



-- ============================================================
-- SUMBER: 20261027_ready_checkout.sql
-- ============================================================
-- Enables customer access ONLY to designs explicitly published by an admin.
-- Run after 20261027_order_workflow.sql. Existing private designs remain private.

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



-- ============================================================
-- SUMBER: 20261027_ready_designs_multiple.sql
-- ============================================================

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



-- ============================================================
-- SUMBER: 20261028_testimonial_avatars.sql
-- ============================================================
-- Public avatars are limited to profile photos attached to approved reviews.
-- Apply after 20261027_ready_checkout.sql (and ready_designs_multiple.sql if used).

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



-- ============================================================
-- SUMBER: 20261028_ready_preview_repair.sql
-- ============================================================
-- Repair published catalogue file access. No files or orders are changed.
-- Requires the application's runtime schema; replaces the split ready-design migrations.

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



-- ============================================================
-- SUMBER: 20261102_payment_evidence.sql
-- ============================================================
-- Read payment evidence separately from the authoritative transaction ledger.
create or replace function public.solo_admin_payment_evidence(p_order_code text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare result jsonb;
begin
 if public.solo_role() is distinct from 'admin' then
  raise exception 'Admin access required' using errcode='42501';
 end if;
 select coalesce(jsonb_agg(jsonb_build_object(
  'id',p.id_pembayaran,'kind',p.jenis_pembayaran,
  'amount',p.jumlah,'status',p.status_pembayaran,
  'method',coalesce(g.nama_gateway,p.metode_pembayaran::text),
  'uploadId',p.app_data->>'uploadId','date',p.tanggal_pembayaran
 ) order by p.tanggal_pembayaran),'[]'::jsonb) into result
 from public.pembayaran p join public.pesanan o using(id_pesanan)
 left join public.payment_gateway g using(id_gateway)
 where o.kode_pesanan=p_order_code;
 return result;
end;
$$;
revoke all on function public.solo_admin_payment_evidence(text) from public,anon;
grant execute on function public.solo_admin_payment_evidence(text) to authenticated;
notify pgrst,'reload schema';



-- ============================================================
-- SUMBER: 20261102_disable_auto_material_usage.sql
-- ============================================================
-- Disable only automatic stock deductions, preserving stock and usage history.
drop trigger if exists solo_auto_consume_materials on public.pesanan;
drop function if exists public.solo_consume_order_materials();



-- SUMBER: 20261127_checkout_discount.sql
-- Diskon 10% untuk total produk DI ATAS Rp500.000, harga dihitung server.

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
    if x ?| array['productionProofId','productionCompletedAt'] then raise exception 'Production proof must be submitted by admin'; end if;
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
    j:=(x-array['paidAt','statusHistory','version'])||jsonb_build_object('items',items,'total',total,'discount',case when total>500000 then round(total*0.10) else 0 end,'afterDiscount',total-case when total>500000 then round(total*0.10) else 0 end,'dp',ceil((total-case when total>500000 then round(total*0.10) else 0 end)/2),'paidAmount',0,'createdAt',now(),'customerId',owner_uid,'status','Menunggu Konfirmasi','paymentStatus',coalesce(x->>'paymentStatus','Menunggu Konfirmasi'));
    if j->>'deliveryMethod' not in ('Ambil di Toko','Dikirim') or j->>'deliveryMethod' is null then raise exception 'Invalid delivery method'; end if;
    total:=(j->>'afterDiscount')::numeric;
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
   if old is not null and r='admin' and ps='Sudah Bayar DP' and old->>'paymentStatus'='Menunggu Verifikasi DP' then
    status:='Sedang Diproses'; j:=j||jsonb_build_object('status',status);
   end if;
   if old is not null and ps='Menunggu Verifikasi Pelunasan' and ps is distinct from old->>'paymentStatus' and nullif(old->>'productionProofId','') is null then raise exception 'Bukti hasil produksi selesai belum tersedia'; end if;
   if old is not null and r='admin' and ps='Lunas' and old->>'paymentStatus'='Menunggu Verifikasi Pelunasan' then
    if nullif(old->>'productionProofId','') is null then raise exception 'Bukti hasil produksi selesai belum tersedia'; end if;
    status:=case when j->>'deliveryMethod'='Dikirim' then 'Dikirim' else 'Siap Diambil' end;
    j:=j||jsonb_build_object('status',status);
   end if;
   if status in ('Siap Diambil','Dikirim') and nullif(j->>'productionProofId','') is null then raise exception 'Bukti hasil produksi selesai wajib diunggah'; end if;
   if status='Siap Diambil' and ps<>'Lunas' then raise exception 'Pelunasan harus diverifikasi'; end if;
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
create or replace function public.solo_order_json(p_id uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select o.app_data || jsonb_build_object('id',o.kode_pesanan,'customerId',c.profile_id,'customerName',p.full_name,'customerEmail',u.email,'phone',p.phone,
 'version',o.runtime_version,'createdAt',coalesce(o.app_data->'createdAt',to_jsonb(o.tanggal_pesanan)),
 'total',coalesce((o.app_data->>'total')::numeric,o.total_harga),'discount',coalesce((o.app_data->>'discount')::numeric,0),'afterDiscount',o.total_harga,'dp',ceil(o.total_harga/2),
 'paidAmount',(select coalesce(sum(jumlah),0) from public.pembayaran where id_pesanan=o.id_pesanan and status_pembayaran='berhasil'),
 'status',case o.status_pesanan when 'menunggu_konfirmasi' then 'Menunggu Konfirmasi' when 'sedang_diproses' then 'Sedang Diproses' when 'siap_diambil' then 'Siap Diambil' when 'dikirim' then 'Dikirim' when 'diterima' then 'Diterima' when 'selesai' then 'Selesai' when 'dibatalkan' then 'Dibatalkan' end,
 'paymentStatus',coalesce(o.app_data->>'paymentStatus',case o.status_pembayaran when 'lunas' then 'Lunas' when 'sudah_bayar_dp' then 'Sudah Bayar DP' when 'dibatalkan' then 'Dibatalkan' else 'Menunggu Konfirmasi' end),
 'deliveryMethod',case o.metode_pengambilan when 'dikirim' then 'Dikirim' else 'Ambil di Toko' end,
 'items',coalesce((select jsonb_agg(d.app_data||jsonb_build_object('productId',coalesce(l.runtime_key,l.id_layanan::text),'productName',d.jenis_produk,'qty',d.jumlah,'unitPrice',d.harga_satuan,'subtotal',d.jumlah*d.harga_satuan,'fileId',f.app_data->>'uploadId') order by d.created_at,d.id_detail) from public.detail_pesanan d join public.layanan l using(id_layanan) left join public.file_desain f on f.id_file=d.id_file where d.id_pesanan=o.id_pesanan),'[]'))
 from public.pesanan o join public.pelanggan c using(id_pelanggan) join public.profiles p on p.id=c.profile_id join auth.users u on u.id=p.id where o.id_pesanan=p_id
$$;
notify pgrst,'reload schema';

-- SUMBER: 20261127_checkout_points.sql
-- Diskon 10%, poin 1 = Rp1. Saldo dihitung dan dikunci oleh server saat checkout.

create or replace function public.solo_put_state(p_key text,p_value jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare uid uuid:=public.solo_require_user(); r text:=public.solo_role(); x jsonb; old jsonb; j jsonb; items jsonb; item jsonb;
 o public.pesanan; c uuid; owner_uid uuid; lid uuid; fid uuid; upload public.solo_uploads;
 balance numeric; redeemed numeric; promo numeric; total numeric; paid numeric; amount numeric; status text; ps text; method text; gateway public.payment_gateway;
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
    if x ?| array['productionProofId','productionCompletedAt'] then raise exception 'Production proof must be submitted by admin'; end if;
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
    select greatest(0,
      count(*) filter (where po.status_pesanan='selesai' and po.status_pembayaran='lunas')*25
      -coalesce(sum(case when po.status_pesanan<>'dibatalkan' then coalesce((po.app_data->>'pointsUsed')::numeric,0) else 0 end),0))
      into balance from public.pesanan po where po.id_pelanggan=c;
    redeemed:=coalesce((x->>'pointsUsed')::numeric,0);
    promo:=case when total>500000 then round(total*0.10) else 0 end;
    if redeemed<0 or redeemed<>trunc(redeemed) or redeemed>balance or redeemed>total-promo-1 then
      raise exception 'Saldo poin tidak cukup atau jumlah poin tidak valid. Muat ulang checkout.';
    end if;

    j:=(x-array['paidAt','statusHistory','version'])||jsonb_build_object('items',items,'total',total,'discount',case when total>500000 then round(total*0.10) else 0 end,'afterDiscount',total-case when total>500000 then round(total*0.10) else 0 end,'dp',ceil((total-case when total>500000 then round(total*0.10) else 0 end)/2),'paidAmount',0,'createdAt',now(),'customerId',owner_uid,'status','Menunggu Konfirmasi','paymentStatus',coalesce(x->>'paymentStatus','Menunggu Konfirmasi'));
    if j->>'deliveryMethod' not in ('Ambil di Toko','Dikirim') or j->>'deliveryMethod' is null then raise exception 'Invalid delivery method'; end if;
    j:=j||jsonb_build_object('pointsUsed',redeemed,'promotionDiscount',promo,'discount',promo+redeemed,'afterDiscount',total-promo-redeemed,'dp',ceil((total-promo-redeemed)/2));
    total:=(j->>'afterDiscount')::numeric;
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
   if old is not null and r='admin' and ps='Sudah Bayar DP' and old->>'paymentStatus'='Menunggu Verifikasi DP' then
    status:='Sedang Diproses'; j:=j||jsonb_build_object('status',status);
   end if;
   if old is not null and ps='Menunggu Verifikasi Pelunasan' and ps is distinct from old->>'paymentStatus' and nullif(old->>'productionProofId','') is null then raise exception 'Bukti hasil produksi selesai belum tersedia'; end if;
   if old is not null and r='admin' and ps='Lunas' and old->>'paymentStatus'='Menunggu Verifikasi Pelunasan' then
    if nullif(old->>'productionProofId','') is null then raise exception 'Bukti hasil produksi selesai belum tersedia'; end if;
    status:=case when j->>'deliveryMethod'='Dikirim' then 'Dikirim' else 'Siap Diambil' end;
    j:=j||jsonb_build_object('status',status);
   end if;
   if status in ('Siap Diambil','Dikirim') and nullif(j->>'productionProofId','') is null then raise exception 'Bukti hasil produksi selesai wajib diunggah'; end if;
   if status='Siap Diambil' and ps<>'Lunas' then raise exception 'Pelunasan harus diverifikasi'; end if;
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
create or replace function public.solo_order_json(p_id uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select o.app_data || jsonb_build_object('id',o.kode_pesanan,'customerId',c.profile_id,'customerName',p.full_name,'customerEmail',u.email,'phone',p.phone,
 'version',o.runtime_version,'createdAt',coalesce(o.app_data->'createdAt',to_jsonb(o.tanggal_pesanan)),
 'total',coalesce((o.app_data->>'total')::numeric,o.total_harga),'discount',coalesce((o.app_data->>'discount')::numeric,0),'afterDiscount',o.total_harga,'dp',ceil(o.total_harga/2),
 'paidAmount',(select coalesce(sum(jumlah),0) from public.pembayaran where id_pesanan=o.id_pesanan and status_pembayaran='berhasil'),
 'status',case o.status_pesanan when 'menunggu_konfirmasi' then 'Menunggu Konfirmasi' when 'sedang_diproses' then 'Sedang Diproses' when 'siap_diambil' then 'Siap Diambil' when 'dikirim' then 'Dikirim' when 'diterima' then 'Diterima' when 'selesai' then 'Selesai' when 'dibatalkan' then 'Dibatalkan' end,
 'paymentStatus',coalesce(o.app_data->>'paymentStatus',case o.status_pembayaran when 'lunas' then 'Lunas' when 'sudah_bayar_dp' then 'Sudah Bayar DP' when 'dibatalkan' then 'Dibatalkan' else 'Menunggu Konfirmasi' end),
 'deliveryMethod',case o.metode_pengambilan when 'dikirim' then 'Dikirim' else 'Ambil di Toko' end,
 'items',coalesce((select jsonb_agg(d.app_data||jsonb_build_object('productId',coalesce(l.runtime_key,l.id_layanan::text),'productName',d.jenis_produk,'qty',d.jumlah,'unitPrice',d.harga_satuan,'subtotal',d.jumlah*d.harga_satuan,'fileId',f.app_data->>'uploadId') order by d.created_at,d.id_detail) from public.detail_pesanan d join public.layanan l using(id_layanan) left join public.file_desain f on f.id_file=d.id_file where d.id_pesanan=o.id_pesanan),'[]'))
 from public.pesanan o join public.pelanggan c using(id_pelanggan) join public.profiles p on p.id=c.profile_id join auth.users u on u.id=p.id where o.id_pesanan=p_id
$$;
notify pgrst,'reload schema';
notify pgrst, 'reload schema';

-- SUMBER: 20261204_visitor_statistics.sql
-- Statistik browser pengunjung: maksimal satu hit per browser per hari (Asia/Jakarta).
-- Tidak menyimpan nama, email, alamat IP, atau riwayat halaman.
create table if not exists public.solo_visitor_days (
 visitor_id uuid not null,
 visit_date date not null default ((now() at time zone 'Asia/Jakarta')::date),
 first_seen timestamptz not null default now(),
 primary key(visitor_id,visit_date)
);
create index if not exists solo_visitor_days_date_idx on public.solo_visitor_days(visit_date);
alter table public.solo_visitor_days enable row level security;
revoke all on public.solo_visitor_days from public,anon,authenticated;
create or replace function public.solo_visitor_statistics(p_visitor_id uuid default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare today date := (now() at time zone 'Asia/Jakarta')::date; result jsonb;
begin
 if p_visitor_id is not null then
  insert into public.solo_visitor_days(visitor_id,visit_date) values(p_visitor_id,today)
  on conflict(visitor_id,visit_date) do nothing;
 end if;
 select jsonb_build_object(
  'today',count(distinct visitor_id) filter(where visit_date=today),
  'week',count(distinct visitor_id) filter(where visit_date>=date_trunc('week',today::timestamp)::date and visit_date<=today),
  'month',count(distinct visitor_id) filter(where visit_date>=date_trunc('month',today::timestamp)::date and visit_date<=today),
  'year',count(distinct visitor_id) filter(where visit_date>=date_trunc('year',today::timestamp)::date and visit_date<=today),
  'total',count(distinct visitor_id),
  'timezone','Asia/Jakarta') into result
 from public.solo_visitor_days;
 return result;
end $$;
revoke all on function public.solo_visitor_statistics(uuid) from public;
grant execute on function public.solo_visitor_statistics(uuid) to anon,authenticated;
notify pgrst,'reload schema';


-- SUMBER: 20261204_store_orders.sql
create or replace function public.solo_quote(p_item jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare p public.layanan; q integer; rate numeric; area numeric:=1; w numeric; h numeric; s jsonb; paper text; finish text; finish_rate numeric; default_paper text; default_finish text;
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
 else
  default_paper:=coalesce(p.app_data->'specificationOptions'->'paper'->>0,case when p.runtime_key='banner' then 'Flexi 280 gsm' else 'Art Carton 260 gsm' end);
  default_finish:=coalesce(p.app_data->'specificationOptions'->'finish'->>0,case when p.runtime_key='banner' then 'Tanpa finishing' else 'Tanpa laminasi' end);
  paper:=coalesce(s->>'paper',default_paper); finish:=coalesce(s->>'finish',default_finish);
  if coalesce(p.app_data->'materialPrices','{}') ? paper then
   rate:=(p.app_data->'materialPrices'->>paper)::numeric;
  elsif paper=default_paper then rate:=p.harga_dasar;
  else raise exception 'Harga bahan belum tersedia'; end if;
  if coalesce(p.app_data->'finishingPrices','{}') ? finish then
   finish_rate:=(p.app_data->'finishingPrices'->>finish)::numeric;
  elsif finish=default_finish then finish_rate:=0;
  else raise exception 'Harga finishing belum tersedia'; end if;
  if rate is null or rate<=0 or finish_rate is null or finish_rate<0 then raise exception 'Tarif bahan/finishing belum tersedia'; end if;
  rate:=rate+finish_rate;
  s:=s||jsonb_build_object('paper',paper,'finish',finish);
 end if;
 if rate*q>9999999999 then raise exception 'Order exceeds supported total'; end if;
 return p_item||jsonb_build_object('productName',p.nama_layanan,'unitPrice',rate,'subtotal',rate*q,'specifications',s,'areaMultiplier',area::double precision,'quantityUnit',case when p.runtime_key='kartu-nama' then 'pcs' else 'paket' end,'packSize',case when p.runtime_key='kartu-nama' then 1 else coalesce((p.app_data->>'packSize')::integer,100) end);
end $$;
create unique index if not exists solo_store_request_unique on public.pesanan((app_data->>'storeRequestId')) where app_data->>'source'='store';
create or replace function public.solo_order_json(p_id uuid) returns jsonb
language sql stable security definer set search_path='' as $$
 select o.app_data || jsonb_build_object('id',o.kode_pesanan,'customerId',c.profile_id,'customerName',coalesce(nullif(p.full_name,''),nullif(c.nama,''),o.app_data->>'customerName','Pelanggan'),'customerEmail',u.email,'phone',coalesce(nullif(p.phone,''),nullif(c.no_hp,''),'-'),
 'version',o.runtime_version,'createdAt',coalesce(o.app_data->'createdAt',to_jsonb(o.tanggal_pesanan)),
 'total',coalesce((o.app_data->>'total')::numeric,o.total_harga),'discount',coalesce((o.app_data->>'discount')::numeric,0),'afterDiscount',o.total_harga,'dp',ceil(o.total_harga/2),
 'paidAmount',(select coalesce(sum(jumlah),0) from public.pembayaran where id_pesanan=o.id_pesanan and status_pembayaran='berhasil'),
 'status',case o.status_pesanan when 'menunggu_konfirmasi' then 'Menunggu Konfirmasi' when 'sedang_diproses' then 'Sedang Diproses' when 'siap_diambil' then 'Siap Diambil' when 'dikirim' then 'Dikirim' when 'diterima' then 'Diterima' when 'selesai' then 'Selesai' when 'dibatalkan' then 'Dibatalkan' end,
 'paymentStatus',coalesce(o.app_data->>'paymentStatus',case o.status_pembayaran when 'lunas' then 'Lunas' when 'sudah_bayar_dp' then 'Sudah Bayar DP' when 'dibatalkan' then 'Dibatalkan' else 'Menunggu Konfirmasi' end),
 'deliveryMethod',case o.metode_pengambilan when 'dikirim' then 'Dikirim' else 'Ambil di Toko' end,
 'items',coalesce((select jsonb_agg(d.app_data||jsonb_build_object('productId',coalesce(l.runtime_key,l.id_layanan::text),'productName',d.jenis_produk,'qty',d.jumlah,'unitPrice',d.harga_satuan,'subtotal',d.jumlah*d.harga_satuan,'fileId',f.app_data->>'uploadId') order by d.created_at,d.id_detail) from public.detail_pesanan d join public.layanan l using(id_layanan) left join public.file_desain f on f.id_file=d.id_file where d.id_pesanan=o.id_pesanan),'[]'))
 from public.pesanan o join public.pelanggan c using(id_pelanggan) left join public.profiles p on p.id=c.profile_id left join auth.users u on u.id=p.id where o.id_pesanan=p_id
$$;
create or replace function public.solo_put_state(p_key text,p_value jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare uid uuid:=public.solo_require_user(); r text:=public.solo_role(); x jsonb; old jsonb; j jsonb; items jsonb; item jsonb;
 o public.pesanan; c uuid; owner_uid uuid; lid uuid; fid uuid; upload public.solo_uploads;
 balance numeric; redeemed numeric; promo numeric; total numeric; paid numeric; amount numeric; status text; ps text; method text; gateway public.payment_gateway;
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
    if (owner_uid is null and not (r in ('admin','operator') and o.app_data->>'source'='store')) or (owner_uid<>uid and r not in ('admin','operator')) then raise exception 'Order ownership violation'; end if;
    old:=public.solo_order_json(o.id_pesanan);
    if x=old then continue; end if;
    if o.app_data->>'source'='store' then raise exception 'Gunakan pengelolaan Pesanan Toko'; end if;
    if coalesce((x->>'version')::integer,-1)<>o.runtime_version then raise exception 'Stale order version'; end if;
    if o.status_pesanan in ('selesai','dibatalkan') then raise exception 'Closed order'; end if;
    for k in select jsonb_object_keys(x||old) loop
     if k not in ('status','paymentStatus','paymentMethod','paymentProof','paymentEvidenceId','paymentRejectionReason') and x->k is distinct from old->k then raise exception 'Immutable order field: %',k; end if;
    end loop;
    if r='operator' and (x-'status') is distinct from (old-'status') then raise exception 'Operator may only change production status'; end if;
    j:=old||(x-'version'); total:=o.total_harga;
   else
    if r='operator' then raise exception 'Operator cannot create orders'; end if;
    if x ?| array['source','storeRequestId','storeCreatedBy','storeRequestHash','storeActions'] then raise exception 'Store metadata requires dedicated admin RPC'; end if;
    if x ?| array['productionProofId','productionCompletedAt'] then raise exception 'Production proof must be submitted by admin'; end if;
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
    select greatest(0,
      count(*) filter (where po.status_pesanan='selesai' and po.status_pembayaran='lunas')*25
      -coalesce(sum(case when po.status_pesanan<>'dibatalkan' then coalesce((po.app_data->>'pointsUsed')::numeric,0) else 0 end),0))
      into balance from public.pesanan po where po.id_pelanggan=c;
    redeemed:=coalesce((x->>'pointsUsed')::numeric,0);
    promo:=case when total>500000 then round(total*0.10) else 0 end;
    if redeemed<0 or redeemed<>trunc(redeemed) or redeemed>balance or redeemed>total-promo-1 then
      raise exception 'Saldo poin tidak cukup atau jumlah poin tidak valid. Muat ulang checkout.';
    end if;

    j:=(x-array['paidAt','statusHistory','version'])||jsonb_build_object('items',items,'total',total,'discount',case when total>500000 then round(total*0.10) else 0 end,'afterDiscount',total-case when total>500000 then round(total*0.10) else 0 end,'dp',ceil((total-case when total>500000 then round(total*0.10) else 0 end)/2),'paidAmount',0,'createdAt',now(),'customerId',owner_uid,'status','Menunggu Konfirmasi','paymentStatus',coalesce(x->>'paymentStatus','Menunggu Konfirmasi'));
    if j->>'deliveryMethod' not in ('Ambil di Toko','Dikirim') or j->>'deliveryMethod' is null then raise exception 'Invalid delivery method'; end if;
    j:=j||jsonb_build_object('pointsUsed',redeemed,'promotionDiscount',promo,'discount',promo+redeemed,'afterDiscount',total-promo-redeemed,'dp',ceil((total-promo-redeemed)/2));
    total:=(j->>'afterDiscount')::numeric;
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
   if old is not null and r='admin' and ps='Sudah Bayar DP' and old->>'paymentStatus'='Menunggu Verifikasi DP' then
    status:='Sedang Diproses'; j:=j||jsonb_build_object('status',status);
   end if;
   if old is not null and ps='Menunggu Verifikasi Pelunasan' and ps is distinct from old->>'paymentStatus' and nullif(old->>'productionProofId','') is null then raise exception 'Bukti hasil produksi selesai belum tersedia'; end if;
   if old is not null and r='admin' and ps='Lunas' and old->>'paymentStatus'='Menunggu Verifikasi Pelunasan' then
    if nullif(old->>'productionProofId','') is null then raise exception 'Bukti hasil produksi selesai belum tersedia'; end if;
    status:=case when j->>'deliveryMethod'='Dikirim' then 'Dikirim' else 'Siap Diambil' end;
    j:=j||jsonb_build_object('status',status);
   end if;
   if status in ('Siap Diambil','Dikirim') and nullif(j->>'productionProofId','') is null then raise exception 'Bukti hasil produksi selesai wajib diunggah'; end if;
   if status='Siap Diambil' and ps<>'Lunas' then raise exception 'Pelunasan harus diverifikasi'; end if;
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

create or replace function public.solo_admin_store_order(p_request_id uuid,p_order jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare uid uuid:=public.solo_require_user(); o public.pesanan; g public.payment_gateway; c uuid; cid uuid; lid uuid; fid uuid;
 item jsonb; items jsonb:='[]'; total numeric:=0; discount numeric; net numeric; paid numeric; complete boolean; pickup boolean; is_cash boolean;
 name text; phone text; address text; code text; payment text; stamp text; j jsonb; u public.solo_uploads; request_hash text; custom_qty numeric; custom_price numeric; custom_name text; custom_unit text; custom_spec jsonb; custom_product public.layanan;
begin
 if public.solo_role()<>'admin' then raise exception 'Admin required'; end if;
 if p_request_id is null or jsonb_typeof(p_order) is distinct from 'object' then raise exception 'Invalid store order'; end if;
 perform pg_advisory_xact_lock(20261019);
 request_hash:=md5(p_order::text);
 select * into o from public.pesanan where app_data->>'source'='store' and app_data->>'storeRequestId'=p_request_id::text;
 if found then
  if o.app_data->>'storeCreatedBy'<>uid::text or o.app_data->>'storeRequestHash'<>request_hash then raise exception 'Store request already used'; end if;
  return public.solo_order_json(o.id_pesanan);
 end if;
 name:=trim(coalesce(p_order->>'customerName','')); phone:=trim(coalesce(p_order->>'phone','')); address:=trim(coalesce(p_order->>'address',''));
 if length(name) not between 1 and 100 or length(phone)>20 or length(address)>2000 or length(coalesce(p_order->>'notes',''))>2000 then raise exception 'Invalid customer details'; end if;
 if p_order->>'deliveryMethod' not in ('Ambil di Toko','Dikirim') or p_order->>'deliveryMethod' is null then raise exception 'Invalid delivery method'; end if;
 pickup:=p_order->>'deliveryMethod'='Ambil di Toko';
 if not pickup and (address='' or phone='') then raise exception 'Alamat dan telepon pengiriman wajib diisi'; end if;
 if p_order->>'paymentKind' not in ('dp','full') or p_order->>'paymentKind' is null then raise exception 'Invalid payment kind'; end if;
 if p_order->>'confirmed' is distinct from 'true' then raise exception 'Konfirmasi penerimaan pembayaran wajib dicentang'; end if;
 if p_order->>'fulfillment' not in ('production','complete') or p_order->>'fulfillment' is null then raise exception 'Invalid fulfillment'; end if;
 complete:=p_order->>'fulfillment'='complete';
 if complete and (not pickup or p_order->>'paymentKind'<>'full') then raise exception 'Pesanan selesai harus lunas dan sudah diserahkan di toko'; end if;
 select * into g from public.payment_gateway where id_gateway=(p_order->>'gatewayId')::uuid and status_gateway='aktif' for share;
 if g.id_gateway is null then raise exception 'Metode pembayaran aktif wajib dipilih'; end if;
 is_cash:=lower(trim(g.jenis)) in ('cash','tunai') or lower(trim(g.nama_gateway)) in ('cash','cash di toko','tunai','pembayaran tunai');
 if not is_cash and (trim(g.kode_gateway) in ('','-') or length(trim(coalesce(p_order->>'reference','')))=0) then raise exception 'Referensi pembayaran nontunai wajib diisi'; end if;
 if not pickup and (is_cash or coalesce((g.app_data->>'pickupOnly')::boolean,false)) then raise exception 'Cash hanya tersedia untuk ambil di toko'; end if;
 if jsonb_typeof(p_order->'items') is distinct from 'array' or jsonb_array_length(p_order->'items') not between 1 and 50 then raise exception 'Pilih 1 sampai 50 produk'; end if;
 for item in select value from jsonb_array_elements(p_order->'items') loop
  if item->>'customProduct'='true' then
   select * into custom_product from public.layanan where (runtime_key=item->>'productId' or id_layanan::text=item->>'productId') and status_layanan='aktif';
   if not found then raise exception 'Pilih produk yang tersedia di katalog.';end if;
   custom_name:=custom_product.nama_layanan;custom_unit:=trim(coalesce(item->>'quantityUnit',''));
   custom_qty:=(item->>'qty')::numeric;custom_price:=(item->>'unitPrice')::numeric;
   custom_spec:=coalesce(item->'specifications','{}'::jsonb);
   if length(custom_name) not between 1 and 100 or length(custom_unit) not between 1 and 50
    or custom_qty is null or custom_qty not between 1 and 100000 or custom_qty<>trunc(custom_qty)
    or custom_price is null or custom_price not between 1 and 9999999999 or custom_price<>trunc(custom_price)
    or custom_qty*custom_price>9999999999 or jsonb_typeof(custom_spec)<>'object'
    or length(coalesce(custom_spec->>'size',''))>50 or length(coalesce(custom_spec->>'paper',''))>50 or length(coalesce(custom_spec->>'finish',''))>50
   then raise exception 'Isi nama, satuan, jumlah, dan harga produk custom dengan benar.';end if;
   item:=jsonb_build_object('productId',coalesce(custom_product.runtime_key,custom_product.id_layanan::text),'customProduct',true,'productName',custom_name,'qty',custom_qty,'quantityUnit',custom_unit,'unitPrice',custom_price,'subtotal',custom_qty*custom_price,'specifications',jsonb_build_object('size',coalesce(custom_spec->>'size',''),'paper',coalesce(custom_spec->>'paper',''),'finish',coalesce(custom_spec->>'finish','')));
  else
   item:=public.solo_quote(item-array['unitPrice','subtotal','fileId','customProduct']);
  end if;
  total:=total+(item->>'subtotal')::numeric;items:=items||jsonb_build_array(item);
 end loop;
 if total<=0 or total>9999999999 then raise exception 'Invalid order total'; end if;
 discount:=case when total>500000 then floor(total*0.1) else 0 end;net:=total-discount;
 paid:=case when p_order->>'paymentKind'='full' then net else ceil(net/2) end;
 cid:=nullif(p_order->>'customerId','')::uuid;
 if cid is not null then
  if not exists(select 1 from public.profiles where id=cid and role='customer' and status='aktif') then raise exception 'Pelanggan aktif tidak ditemukan'; end if;
  c:=public.solo_customer(cid);
 else
  c:=gen_random_uuid();
  insert into public.pelanggan(id_pelanggan,profile_id,nama,email,no_hp,alamat,app_data)
   values(c,null,name,c::text||'@walkin.invalid',nullif(phone,''),nullif(address,''),jsonb_build_object('source','store','createdBy',uid));
 end if;
 code:='TOKO-'||to_char(now() at time zone 'Asia/Jakarta','YYYYMM')||'-'||upper(substr(md5(p_request_id::text),1,16));
 stamp:=to_char(now() at time zone 'Asia/Jakarta','DD Mon YYYY');payment:=case when paid=net then 'Lunas' else 'Sudah Bayar DP' end;
 j:=jsonb_build_object('source','store','storeRequestId',p_request_id,'storeRequestHash',request_hash,'storeCreatedBy',uid,'storeActions','{}'::jsonb,
  'customerId',cid,'customerName',name,'phone',coalesce(nullif(phone,''),'-'),'address',coalesce(nullif(address,''),'-'),'designFile',coalesce((select su.name from public.solo_uploads su where su.id::text=p_order->>'fileId' and su.owner_id=uid),'-'),'date',stamp,'createdAt',now(),'total',total,'discount',discount,'promotionDiscount',discount,'pointsUsed',0,'afterDiscount',net,'dp',ceil(net/2),
  'paymentMethod',g.nama_gateway,'storeGatewayId',g.id_gateway,'paymentStatus',payment,'paidAmount',paid,'notes',coalesce(p_order->>'notes',''),
  'deliveryMethod',p_order->>'deliveryMethod','product',(select string_agg(distinct value->>'productName',', ') from jsonb_array_elements(items)),
  'designStatus',case when nullif(p_order->>'fileId','') is null then 'Desain diterima di toko' else 'Sudah diunggah' end,
  'statusHistory',jsonb_build_array(jsonb_build_object('status',case when complete then 'Selesai' else 'Sedang Diproses' end,'at',now())));
 if complete then j:=j||jsonb_build_object('productionCompletedAt',now(),'completedAt',now()); end if;
 insert into public.pesanan(kode_pesanan,id_pelanggan,total_harga,metode_pengambilan,status_pesanan,status_pembayaran,catatan,app_data)
 values(code,c,net,case when pickup then 'ambil_di_toko' else 'dikirim' end,case when complete then 'selesai' else 'sedang_diproses' end,case when paid=net then 'lunas' else 'sudah_bayar_dp' end,p_order->>'notes',j) returning * into o;
 for item in select value from jsonb_array_elements(items) loop
  fid:=null;
  if nullif(p_order->>'fileId','') is not null then
   u:=public.solo_check_upload(p_order->>'fileId',uid);
   insert into public.file_desain(id_pesanan,id_pelanggan,nama_file,tipe_file,ukuran_file,path_file,app_data)
    values(o.id_pesanan,c,left(u.name,255),left(u.type,50),u.size::text,u.path,jsonb_build_object('uploadId',u.id)) returning id_file into fid;
  end if;
  select id_layanan into lid from public.layanan where coalesce(runtime_key,id_layanan::text)=item->>'productId';
  insert into public.detail_pesanan(id_pesanan,id_layanan,id_file,jenis_produk,ukuran,jumlah,harga_satuan,app_data)
   values(o.id_pesanan,lid,fid,item->>'productName',left(item->'specifications'->>'size',50),(item->>'qty')::integer,(item->>'unitPrice')::numeric,item);
 end loop;
 insert into public.pembayaran(id_pesanan,id_gateway,jenis_pembayaran,metode_pembayaran,jumlah,status_pembayaran,keterangan,app_data)
  values(o.id_pesanan,g.id_gateway,case when paid=net then 'pelunasan' else 'dp' end,case when is_cash then 'cash' when g.jenis in ('qris','e_wallet') then g.jenis else 'transfer_bank' end,paid,'berhasil',left(coalesce(p_order->>'reference','Pembayaran di toko'),255),jsonb_build_object('verifiedBy',uid,'source','store','requestId',p_request_id));
 return public.solo_order_json(o.id_pesanan);
end $$;

create or replace function public.solo_admin_store_update(p_order_id text,p_version integer,p_request_id uuid,p_action text,p_gateway_id uuid default null,p_reference text default null) returns jsonb
language plpgsql security definer set search_path='' as $$
declare uid uuid:=public.solo_require_user();o public.pesanan;g public.payment_gateway;paid numeric;target text;j jsonb;hash text;is_cash boolean;
begin
 if public.solo_role()<>'admin' then raise exception 'Admin required'; end if;
 if p_request_id is null then raise exception 'Request ID required'; end if;
 perform pg_advisory_xact_lock(20261019);
 select * into o from public.pesanan where kode_pesanan=p_order_id and app_data->>'source'='store' for update;
 if o.id_pesanan is null then raise exception 'Pesanan toko tidak ditemukan'; end if;
 hash:=md5(jsonb_build_array(p_action,p_gateway_id,p_reference)::text);
 if o.app_data->'storeActions' ? p_request_id::text then
  if o.app_data->'storeActions'->p_request_id::text->>'hash'<>hash or o.app_data->'storeActions'->p_request_id::text->>'by'<>uid::text then raise exception 'Store request already used'; end if;
  return public.solo_order_json(o.id_pesanan);
 end if;
 if o.runtime_version is distinct from p_version then raise exception 'Data pesanan berubah. Buka ulang detail pesanan.'; end if;
 if o.status_pesanan in ('selesai','dibatalkan') then raise exception 'Pesanan sudah ditutup'; end if;
 select coalesce(sum(jumlah),0) into paid from public.pembayaran where id_pesanan=o.id_pesanan and status_pembayaran='berhasil';
 j:=o.app_data;target:=o.status_pesanan;
 if p_action='payment' then
  if paid>=o.total_harga then raise exception 'Pesanan sudah lunas'; end if;
  select * into g from public.payment_gateway where id_gateway=p_gateway_id and status_gateway='aktif' for share;
  if g.id_gateway is null then raise exception 'Metode pembayaran aktif wajib dipilih'; end if;
 is_cash:=lower(trim(g.jenis)) in ('cash','tunai') or lower(trim(g.nama_gateway)) in ('cash','cash di toko','tunai','pembayaran tunai');
  if o.metode_pengambilan='dikirim' and (is_cash or coalesce((g.app_data->>'pickupOnly')::boolean,false)) then raise exception 'Cash hanya tersedia untuk ambil di toko'; end if;
  if not is_cash and (trim(g.kode_gateway) in ('','-') or length(trim(coalesce(p_reference,'')))=0) then raise exception 'Referensi pembayaran nontunai wajib diisi'; end if;
  insert into public.pembayaran(id_pesanan,id_gateway,jenis_pembayaran,metode_pembayaran,jumlah,status_pembayaran,keterangan,app_data)
   values(o.id_pesanan,g.id_gateway,'pelunasan',case when is_cash then 'cash' when g.jenis in ('qris','e_wallet') then g.jenis else 'transfer_bank' end,o.total_harga-paid,'berhasil',left(coalesce(p_reference,'Pelunasan di toko'),255),jsonb_build_object('source','store','verifiedBy',uid,'requestId',p_request_id));
  paid:=o.total_harga;j:=j||jsonb_build_object('paymentStatus','Lunas','paymentMethod',g.nama_gateway,'paidAt',now(),'storeGatewayId',g.id_gateway);
 elsif p_action='produced' then
  if o.status_pesanan<>'sedang_diproses' or j->>'productionCompletedAt' is not null then raise exception 'Produksi sudah selesai atau status tidak sesuai'; end if;
  j:=j||jsonb_build_object('productionCompletedAt',now());
 elsif p_action='complete' then
  if o.status_pesanan not in ('siap_diambil','dikirim','diterima') or j->>'productionCompletedAt' is null or paid<>o.total_harga then raise exception 'Pesanan harus selesai produksi dan lunas sebelum diserahkan'; end if;
  target:='selesai';j:=j||jsonb_build_object('completedAt',now());
 else raise exception 'Invalid store action';
 end if;
 if target='sedang_diproses' and j->>'productionCompletedAt' is not null and paid=o.total_harga then target:=case when o.metode_pengambilan='dikirim' then 'dikirim' else 'siap_diambil' end; end if;
 j:=j||jsonb_build_object('paidAmount',paid,'storeActions',coalesce(j->'storeActions','{}')||jsonb_build_object(p_request_id::text,jsonb_build_object('hash',hash,'by',uid)),
  'statusHistory',coalesce(j->'statusHistory','[]')||jsonb_build_array(jsonb_build_object('status',case p_action when 'payment' then 'Lunas' when 'produced' then 'Produksi Selesai' else 'Selesai' end,'at',now())));
 update public.pesanan set app_data=j,status_pesanan=target,status_pembayaran=case when paid=total_harga then 'lunas' else 'sudah_bayar_dp' end,runtime_version=runtime_version+1 where id_pesanan=o.id_pesanan;
 return public.solo_order_json(o.id_pesanan);
end $$;
revoke all on function public.solo_admin_store_order(uuid,jsonb),public.solo_admin_store_update(text,integer,uuid,text,uuid,text) from public,anon;
grant execute on function public.solo_admin_store_order(uuid,jsonb),public.solo_admin_store_update(text,integer,uuid,text,uuid,text) to authenticated;
notify pgrst,'reload schema';

-- SUMBER: 20261208_banner_pricing.sql
create or replace function public.solo_quote(p_item jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare p public.layanan; q integer; rate numeric; area numeric:=1; w numeric; h numeric; s jsonb; paper text; finish text; finish_rate numeric; default_paper text; default_finish text;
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
 else
  default_paper:=coalesce(p.app_data->'specificationOptions'->'paper'->>0,case when p.runtime_key='banner' then 'Flexi 280 gsm' else 'Art Carton 260 gsm' end);
  default_finish:=coalesce(p.app_data->'specificationOptions'->'finish'->>0,case when p.runtime_key='banner' then 'Tanpa finishing' else 'Tanpa laminasi' end);
  paper:=coalesce(s->>'paper',default_paper); finish:=coalesce(s->>'finish',default_finish);
  if coalesce(p.app_data->'materialPrices','{}') ? paper then
   rate:=(p.app_data->'materialPrices'->>paper)::numeric;
  elsif paper=default_paper then rate:=p.harga_dasar;
  else raise exception 'Harga bahan belum tersedia'; end if;
  if coalesce(p.app_data->'finishingPrices','{}') ? finish then
   finish_rate:=(p.app_data->'finishingPrices'->>finish)::numeric;
  elsif finish=default_finish then finish_rate:=0;
  else raise exception 'Harga finishing belum tersedia'; end if;
  if rate is null or rate<=0 or finish_rate is null or finish_rate<0 then raise exception 'Tarif bahan/finishing belum tersedia'; end if;
  if p.runtime_key='banner' and p.app_data->>'pricingMode'='per-square-meter' then
   if coalesce(s->>'size','100 x 100 cm') !~ '^[0-9.]+ *x *[0-9.]+ *cm$' then raise exception 'Ukuran banner tidak valid.';end if;
   w:=trim(split_part(coalesce(s->>'size','100 x 100 cm'),'x',1))::numeric;
   h:=trim(replace(split_part(coalesce(s->>'size','100 x 100 cm'),'x',2),'cm',''))::numeric;
   if w not between 0.01 and 10000 or h not between 0.01 and 10000 then raise exception 'Ukuran banner tidak valid.';end if;
   area:=greatest(1,w*h/10000);
  end if;
  rate:=ceil(rate*area+finish_rate);
  s:=s||jsonb_build_object('paper',paper,'finish',finish);
 end if;
 if rate*q>9999999999 then raise exception 'Order exceeds supported total'; end if;
 return p_item||jsonb_build_object('productName',p.nama_layanan,'unitPrice',rate,'subtotal',rate*q,'specifications',s,'areaMultiplier',area::double precision,'quantityUnit',case when p.runtime_key='kartu-nama' then 'pcs' else 'paket' end,'packSize',case when p.runtime_key='kartu-nama' then 1 else coalesce((p.app_data->>'packSize')::integer,100) end);
end $$;
update public.layanan set harga_dasar=25000,app_data=app_data||jsonb_build_object(
 'price',25000,'pricingMode','per-square-meter','packSize',1,
 'description','Harga per m2, minimum penagihan 1 m2 per banner. Finishing dihitung per banner; desain dan pengiriman terpisah.',
 'specificationOptions',jsonb_build_object('size',jsonb_build_array('100 x 100 cm','200 x 100 cm','300 x 100 cm','300 x 200 cm'),'paper',jsonb_build_array('Flexi China standar 280 gsm','Flexi China high-res 340 gsm','Flexi Korea 440 gsm','Flexi Jerman 500 gsm'),'finish',jsonb_build_array('Tanpa finishing','Mata ayam','Selongsong','Lipat press')),
 'materialPrices',jsonb_build_object('Flexi China standar 280 gsm',25000,'Flexi China high-res 340 gsm',35000,'Flexi Korea 440 gsm',55000,'Flexi Jerman 500 gsm',85000),
 'finishingPrices',jsonb_build_object('Tanpa finishing',0,'Mata ayam',5000,'Selongsong',10000,'Lipat press',5000)) where runtime_key='banner';
-- SUMBER: 20261208_product_pricing.sql

create or replace function public.solo_quote(p_item jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare p public.layanan; q integer; rate numeric; area numeric:=1; w numeric; h numeric; s jsonb; paper text; finish text; finish_rate numeric; default_paper text; default_finish text;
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
 else
  default_paper:=coalesce(p.app_data->'specificationOptions'->'paper'->>0,case when p.runtime_key='banner' then 'Flexi 280 gsm' else 'Art Carton 260 gsm' end);
  default_finish:=coalesce(p.app_data->'specificationOptions'->'finish'->>0,case when p.runtime_key='banner' then 'Tanpa finishing' else 'Tanpa laminasi' end);
  paper:=coalesce(s->>'paper',default_paper); finish:=coalesce(s->>'finish',default_finish);
  if coalesce(p.app_data->'materialPrices','{}') ? paper then
   rate:=(p.app_data->'materialPrices'->>paper)::numeric;
  elsif paper=default_paper then rate:=p.harga_dasar;
  else raise exception 'Harga bahan belum tersedia'; end if;
  if coalesce(p.app_data->'finishingPrices','{}') ? finish then
   finish_rate:=(p.app_data->'finishingPrices'->>finish)::numeric;
  elsif finish=default_finish then finish_rate:=0;
  else raise exception 'Harga finishing belum tersedia'; end if;
  if rate is null or rate<=0 or finish_rate is null or finish_rate<0 then raise exception 'Tarif bahan/finishing belum tersedia'; end if;
  if p.runtime_key='banner' and p.app_data->>'pricingMode'='per-square-meter' then
   if coalesce(s->>'size','100 x 100 cm') !~ '^[0-9.]+ *x *[0-9.]+ *cm$' then raise exception 'Ukuran banner tidak valid.';end if;
   w:=trim(split_part(coalesce(s->>'size','100 x 100 cm'),'x',1))::numeric;
   h:=trim(replace(split_part(coalesce(s->>'size','100 x 100 cm'),'x',2),'cm',''))::numeric;
   if w not between 0.01 and 10000 or h not between 0.01 and 10000 then raise exception 'Ukuran banner tidak valid.';end if;
   area:=greatest(1,w*h/10000);
  end if;
  if p.app_data ? 'sizeMultipliers' then
   area:=(p.app_data->'sizeMultipliers'->>coalesce(s->>'size','A4'))::numeric;
   if area is null or area<=0 then raise exception 'Ukuran produk tidak tersedia';end if;
  end if;
  rate:=case when p.runtime_key='banner' then ceil(rate*area+finish_rate) else ceil((rate+finish_rate)*area) end;
  s:=s||jsonb_build_object('paper',paper,'finish',finish);
 end if;
 if rate*q>9999999999 then raise exception 'Order exceeds supported total'; end if;
 return p_item||jsonb_build_object('productName',p.nama_layanan,'unitPrice',rate,'subtotal',rate*q,'specifications',s,'areaMultiplier',area::double precision,'quantityUnit',case when p.runtime_key='kartu-nama' then 'pcs' else 'paket' end,'packSize',case when p.runtime_key='kartu-nama' then 1 else coalesce((p.app_data->>'packSize')::integer,100) end);
end $$;
update public.layanan set harga_dasar=85000,app_data=app_data||'{"price": 85000, "packSize": 100, "description": "Harga per paket 100 lembar A4, cetak satu sisi. A5 setengah tarif A4, A3 dua kali tarif A4.", "materialPrices": {"Art Paper 150 gsm": 85000, "Matt Paper 150 gsm": 95000, "HVS 100 gsm": 70000, "Art Carton 230 gsm": 125000}, "finishingPrices": {"Tanpa laminasi": 0, "Doff": 20000, "Glossy": 15000}, "specificationOptions": {"size": ["A5", "A4", "A3"], "paper": ["Art Paper 150 gsm", "Matt Paper 150 gsm", "HVS 100 gsm", "Art Carton 230 gsm"], "finish": ["Tanpa laminasi", "Doff", "Glossy"]}, "sizeMultipliers": {"A5": 0.5, "A4": 1, "A3": 2}}'::jsonb where runtime_key='brosur';
update public.layanan set harga_dasar=4000,app_data=app_data||'{"price": 4000, "packSize": 1, "description": "Harga per lembar ukuran A4. Tarif meningkat mengikuti ukuran. Cetak satu sisi.", "materialPrices": {"Art Paper 150 gsm": 4000, "Art Carton 260 gsm": 6000, "Albatros": 8000, "Photo Paper": 10000}, "finishingPrices": {"Tanpa laminasi": 0, "Doff": 3000, "Glossy": 3000}, "specificationOptions": {"size": ["A4", "A3", "A2", "A1", "A0"], "paper": ["Art Paper 150 gsm", "Art Carton 260 gsm", "Albatros", "Photo Paper"], "finish": ["Tanpa laminasi", "Doff", "Glossy"]}, "sizeMultipliers": {"A4": 1, "A3": 2, "A2": 4, "A1": 8, "A0": 16}}'::jsonb where runtime_key='poster';
update public.layanan set harga_dasar=4000,app_data=app_data||'{"price": 4000, "packSize": 1, "description": "Harga per lembar A4, belum termasuk potong pola khusus. A3 dua kali tarif A4.", "materialPrices": {"Stiker HVS": 4000, "Stiker Kromo": 6000, "Stiker Kraft": 8000, "Stiker Vinyl": 12000, "Stiker Transparan": 15000}, "finishingPrices": {"Tanpa laminasi": 0, "Doff": 3000, "Glossy": 3000}, "specificationOptions": {"size": ["A4", "A3"], "paper": ["Stiker HVS", "Stiker Kromo", "Stiker Kraft", "Stiker Vinyl", "Stiker Transparan"], "finish": ["Tanpa laminasi", "Doff", "Glossy"]}, "sizeMultipliers": {"A4": 1, "A3": 2}}'::jsonb where runtime_key='stiker';
update public.layanan set harga_dasar=250,app_data=app_data||'{"price": 250, "packSize": 1, "description": "Harga per pcs, ukuran 9 x 5.5 cm, cetak satu sisi. 100 pcs mulai Rp25.000. Harga dua sisi dikonfirmasi admin.", "materialPrices": {"Art Carton 260 gsm": 250, "Art Carton 310 gsm": 450, "Ivory 260 gsm": 500, "Linen": 450}, "finishingPrices": {"Tanpa laminasi": 0, "Doff": 250, "Glossy": 200}, "pricingMode": "per-piece", "pricingVersion": 2}'::jsonb where runtime_key='kartu-nama';
notify pgrst,'reload schema';
-- SUMBER: 20261208_business_card_500.sql

update public.layanan set harga_dasar=500,app_data=app_data||jsonb_build_object(
 'price',500,'pricingMode','per-piece','pricingVersion',2,'packSize',1,
 'description','Harga dasar Rp500 per pcs. 1 box berisi 100 pcs, mulai Rp50.000 per box. Cetak satu sisi ukuran standar 9 x 5.5 cm; finishing tambahan dihitung terpisah.',
 'materialPrices',coalesce(app_data->'materialPrices','{}'::jsonb)||jsonb_build_object('Art Carton 260 gsm',450))
where runtime_key='kartu-nama';
notify pgrst,'reload schema';
-- SUMBER: 20261208_card_base_price.sql

update public.layanan set harga_dasar=450,
 app_data=jsonb_set(app_data||jsonb_build_object('price',450,'pricingMode','per-piece','pricingVersion',2,'packSize',1,'boxSize',100,'description','Harga mulai Rp450 per pcs atau Rp45.000 per box isi 100 pcs. Ukuran standar 9 x 5.5 cm, cetak satu sisi, tanpa laminasi. Bahan dan finishing tambahan mengikuti tarif pilihan.'),'{materialPrices}'::text[],coalesce(app_data->'materialPrices','{}'::jsonb)||jsonb_build_object('Art Carton 260 gsm',450))
where runtime_key='kartu-nama';
notify pgrst,'reload schema';
create or replace function public.solo_quote(p_item jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare p public.layanan; q integer; rate numeric; area numeric:=1; w numeric; h numeric; s jsonb; paper text; finish text; finish_rate numeric; default_paper text; default_finish text;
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
 else
  default_paper:=coalesce(p.app_data->'specificationOptions'->'paper'->>0,case when p.runtime_key='banner' then 'Flexi 280 gsm' else 'Art Carton 260 gsm' end);
  default_finish:=coalesce(p.app_data->'specificationOptions'->'finish'->>0,case when p.runtime_key='banner' then 'Tanpa finishing' else 'Tanpa laminasi' end);
  paper:=coalesce(s->>'paper',default_paper); finish:=coalesce(s->>'finish',default_finish);
  if coalesce(p.app_data->'materialPrices','{}') ? paper then
   rate:=(p.app_data->'materialPrices'->>paper)::numeric;
  elsif paper=default_paper then rate:=p.harga_dasar;
  else raise exception 'Harga bahan belum tersedia'; end if;
  if coalesce(p.app_data->'finishingPrices','{}') ? finish then
   finish_rate:=(p.app_data->'finishingPrices'->>finish)::numeric;
  elsif finish=default_finish then finish_rate:=0;
  else raise exception 'Harga finishing belum tersedia'; end if;
  if rate is null or rate<=0 or finish_rate is null or finish_rate<0 then raise exception 'Tarif bahan/finishing belum tersedia'; end if;
  if p.runtime_key='banner' and p.app_data->>'pricingMode'='per-square-meter' then
   if coalesce(s->>'size','100 x 100 cm') !~ '^[0-9.]+ *x *[0-9.]+ *cm$' then raise exception 'Ukuran banner tidak valid.';end if;
   w:=trim(split_part(coalesce(s->>'size','100 x 100 cm'),'x',1))::numeric;
   h:=trim(replace(split_part(coalesce(s->>'size','100 x 100 cm'),'x',2),'cm',''))::numeric;
   if w not between 0.01 and 10000 or h not between 0.01 and 10000 then raise exception 'Ukuran banner tidak valid.';end if;
   area:=greatest(1,w*h/10000);
  end if;
  if p.app_data ? 'sizeMultipliers' then
   area:=(p.app_data->'sizeMultipliers'->>coalesce(s->>'size','A4'))::numeric;
   if area is null or area<=0 then raise exception 'Ukuran produk tidak tersedia';end if;
  end if;
  rate:=case when p.runtime_key='banner' then ceil(rate*area+finish_rate) else ceil((rate+finish_rate)*area) end;
  s:=s||jsonb_build_object('paper',paper,'finish',finish);
 end if;
 if rate*q>9999999999 then raise exception 'Order exceeds supported total'; end if;
 return p_item||jsonb_build_object('productName',p.nama_layanan,'unitPrice',rate,'subtotal',rate*q,'specifications',s,'areaMultiplier',area::double precision,'quantityUnit',case when p.runtime_key='kartu-nama' or p.app_data->>'quantityUnit'='pcs' then 'pcs' else 'paket' end,'packSize',case when p.runtime_key='kartu-nama' then 1 else coalesce((p.app_data->>'packSize')::integer,100) end);
end $$;

create or replace function public.solo_quote(p_item jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare p public.layanan; q integer; rate numeric; area numeric:=1; w numeric; h numeric; s jsonb; paper text; finish text; finish_rate numeric; default_paper text; default_finish text;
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
 else
  default_paper:=coalesce(p.app_data->'specificationOptions'->'paper'->>0,case when p.runtime_key='banner' then 'Flexi 280 gsm' else 'Art Carton 260 gsm' end);
  default_finish:=coalesce(p.app_data->'specificationOptions'->'finish'->>0,case when p.runtime_key='banner' then 'Tanpa finishing' else 'Tanpa laminasi' end);
  paper:=coalesce(s->>'paper',default_paper); finish:=coalesce(s->>'finish',default_finish);
  if coalesce(p.app_data->'materialPrices','{}') ? paper then
   rate:=(p.app_data->'materialPrices'->>paper)::numeric;
  elsif paper=default_paper then rate:=p.harga_dasar;
  else raise exception 'Harga bahan belum tersedia'; end if;
  if coalesce(p.app_data->'finishingPrices','{}') ? finish then
   finish_rate:=(p.app_data->'finishingPrices'->>finish)::numeric;
  elsif finish=default_finish then finish_rate:=0;
  else raise exception 'Harga finishing belum tersedia'; end if;
  if rate is null or rate<=0 or finish_rate is null or finish_rate<0 then raise exception 'Tarif bahan/finishing belum tersedia'; end if;
  if p.runtime_key='banner' and p.app_data->>'pricingMode'='per-square-meter' then
   if coalesce(s->>'size','100 x 100 cm') !~ '^[0-9.]+ *x *[0-9.]+ *cm$' then raise exception 'Ukuran banner tidak valid.';end if;
   w:=trim(split_part(coalesce(s->>'size','100 x 100 cm'),'x',1))::numeric;
   h:=trim(replace(split_part(coalesce(s->>'size','100 x 100 cm'),'x',2),'cm',''))::numeric;
   if w not between 0.01 and 10000 or h not between 0.01 and 10000 then raise exception 'Ukuran banner tidak valid.';end if;
   area:=greatest(1,w*h/10000);
  end if;
  if p.app_data ? 'sizeMultipliers' then
   area:=(p.app_data->'sizeMultipliers'->>coalesce(s->>'size','A4'))::numeric;
   if area is null or area<=0 then raise exception 'Ukuran produk tidak tersedia';end if;
  end if;
  rate:=case when p.runtime_key='banner' then ceil(rate*area+finish_rate) else ceil((rate+finish_rate)*area) end;
  s:=s||jsonb_build_object('paper',paper,'finish',finish);
 end if;
 if p.runtime_key not in ('kartu-nama','banner') and p_item->>'orderUnit' in ('pcs','paket') then
  if p_item->>'orderUnit'='pcs' and coalesce(p.app_data->>'quantityUnit','paket')<>'pcs' then rate:=ceil(rate/coalesce((p.app_data->>'packSize')::numeric,100));
  elsif p_item->>'orderUnit'='paket' and p.app_data->>'quantityUnit'='pcs' then rate:=rate*100;end if;
 end if;
 if rate*q>9999999999 then raise exception 'Order exceeds supported total'; end if;
 return p_item||jsonb_build_object('productName',p.nama_layanan,'unitPrice',rate,'subtotal',rate*q,'specifications',s,'areaMultiplier',area::double precision,'quantityUnit',case when p.runtime_key not in ('kartu-nama','banner') and p_item->>'orderUnit' in ('pcs','paket') then p_item->>'orderUnit' when p.runtime_key='kartu-nama' or p.app_data->>'quantityUnit'='pcs' then 'pcs' else 'paket' end,'packSize',case when p.runtime_key='kartu-nama' then 1 else coalesce((p.app_data->>'packSize')::integer,100) end);
end $$;
notify pgrst,'reload schema';

create or replace function public.solo_quote(p_item jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare p public.layanan; q integer; rate numeric; area numeric:=1; w numeric; h numeric; s jsonb; paper text; finish text; finish_rate numeric; default_paper text; default_finish text;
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
 else
  default_paper:=coalesce(p.app_data->'specificationOptions'->'paper'->>0,case when p.runtime_key='banner' then 'Flexi 280 gsm' else 'Art Carton 260 gsm' end);
  default_finish:=coalesce(p.app_data->'specificationOptions'->'finish'->>0,case when p.runtime_key='banner' then 'Tanpa finishing' else 'Tanpa laminasi' end);
  paper:=coalesce(s->>'paper',default_paper); finish:=coalesce(s->>'finish',default_finish);
  if coalesce(p.app_data->'materialPrices','{}') ? paper then
   rate:=(p.app_data->'materialPrices'->>paper)::numeric;
  elsif paper=default_paper then rate:=p.harga_dasar;
  else raise exception 'Harga bahan belum tersedia'; end if;
  if coalesce(p.app_data->'finishingPrices','{}') ? finish then
   finish_rate:=(p.app_data->'finishingPrices'->>finish)::numeric;
  elsif finish=default_finish then finish_rate:=0;
  else raise exception 'Harga finishing belum tersedia'; end if;
  if rate is null or rate<=0 or finish_rate is null or finish_rate<0 then raise exception 'Tarif bahan/finishing belum tersedia'; end if;
  if p.runtime_key='banner' and p.app_data->>'pricingMode'='per-square-meter' then
   if coalesce(s->>'size','100 x 100 cm') !~ '^[0-9.]+ *x *[0-9.]+ *cm$' then raise exception 'Ukuran banner tidak valid.';end if;
   w:=trim(split_part(coalesce(s->>'size','100 x 100 cm'),'x',1))::numeric;
   h:=trim(replace(split_part(coalesce(s->>'size','100 x 100 cm'),'x',2),'cm',''))::numeric;
   if w not between 0.01 and 10000 or h not between 0.01 and 10000 then raise exception 'Ukuran banner tidak valid.';end if;
   area:=greatest(1,w*h/10000);
  end if;
  if p.app_data ? 'sizeMultipliers' then
   area:=(p.app_data->'sizeMultipliers'->>coalesce(s->>'size','A4'))::numeric;
   if area is null or area<=0 then raise exception 'Ukuran produk tidak tersedia';end if;
  end if;
  rate:=case when p.runtime_key='banner' then ceil(rate*area+finish_rate) else ceil((rate+finish_rate)*area) end;
  s:=s||jsonb_build_object('paper',paper,'finish',finish);
 end if;
 if p.runtime_key not in ('kartu-nama','banner') and p_item->>'orderUnit' in ('pcs','paket') then
  if p_item->>'orderUnit'='pcs' and coalesce(p.app_data->>'quantityUnit',case when p.app_data->>'packSize'='1' then 'pcs' else 'paket' end)<>'pcs' then rate:=ceil(rate/coalesce((p.app_data->>'packSize')::numeric,100));
  elsif p_item->>'orderUnit'='paket' and coalesce(p.app_data->>'quantityUnit',case when p.app_data->>'packSize'='1' then 'pcs' else 'paket' end)='pcs' then rate:=rate*100;end if;
 end if;
 if rate*q>9999999999 then raise exception 'Order exceeds supported total'; end if;
 return p_item||jsonb_build_object('productName',p.nama_layanan,'unitPrice',rate,'subtotal',rate*q,'specifications',s,'areaMultiplier',area::double precision,'quantityUnit',case when p.runtime_key not in ('kartu-nama','banner') and p_item->>'orderUnit' in ('pcs','paket') then p_item->>'orderUnit' when p.runtime_key='kartu-nama' or p.app_data->>'quantityUnit'='pcs' then 'pcs' else 'paket' end,'packSize',case when p.runtime_key='kartu-nama' then 1 else coalesce((p.app_data->>'packSize')::integer,100) end);
end $$;
notify pgrst,'reload schema';

create or replace function public.solo_quote(p_item jsonb) returns jsonb
language plpgsql security definer set search_path='' as $$
declare p public.layanan; q integer; rate numeric; area numeric:=1; w numeric; h numeric; s jsonb; paper text; finish text; finish_rate numeric; default_paper text; default_finish text;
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
 else
  default_paper:=coalesce(p.app_data->'specificationOptions'->'paper'->>0,case when p.runtime_key='banner' then 'Flexi 280 gsm' else 'Art Carton 260 gsm' end);
  default_finish:=coalesce(p.app_data->'specificationOptions'->'finish'->>0,case when p.runtime_key='banner' then 'Tanpa finishing' else 'Tanpa laminasi' end);
  paper:=coalesce(s->>'paper',default_paper); finish:=coalesce(s->>'finish',default_finish);
  if coalesce(p.app_data->'materialPrices','{}') ? paper then
   rate:=(p.app_data->'materialPrices'->>paper)::numeric;
  elsif paper=default_paper then rate:=p.harga_dasar;
  else raise exception 'Harga bahan belum tersedia'; end if;
  if coalesce(p.app_data->'finishingPrices','{}') ? finish then
   finish_rate:=(p.app_data->'finishingPrices'->>finish)::numeric;
  elsif finish=default_finish then finish_rate:=0;
  else raise exception 'Harga finishing belum tersedia'; end if;
  if rate is null or rate<=0 or finish_rate is null or finish_rate<0 then raise exception 'Tarif bahan/finishing belum tersedia'; end if;
  if p.runtime_key='banner' and p.app_data->>'pricingMode'='per-square-meter' then
   if coalesce(s->>'size','100 x 100 cm') !~ '^[0-9.]+ *x *[0-9.]+ *cm$' then raise exception 'Ukuran banner tidak valid.';end if;
   w:=trim(split_part(coalesce(s->>'size','100 x 100 cm'),'x',1))::numeric;
   h:=trim(replace(split_part(coalesce(s->>'size','100 x 100 cm'),'x',2),'cm',''))::numeric;
   if w not between 0.01 and 10000 or h not between 0.01 and 10000 then raise exception 'Ukuran banner tidak valid.';end if;
   area:=greatest(1,w*h/10000);
  end if;
  if p.app_data ? 'sizeMultipliers' then
   area:=(p.app_data->'sizeMultipliers'->>coalesce(s->>'size','A4'))::numeric;
   if area is null or area<=0 then raise exception 'Ukuran produk tidak tersedia';end if;
  end if;
  rate:=case when p.runtime_key='banner' then ceil(rate*area+finish_rate) else ceil((rate+finish_rate)*area) end;
  s:=s||jsonb_build_object('paper',paper,'finish',finish);
 end if;
 if p.runtime_key not in ('kartu-nama','banner') and p_item->>'orderUnit' in ('pcs','paket') then
  if p_item->>'orderUnit'='pcs' and coalesce(p.app_data->>'quantityUnit',case when p.app_data->>'packSize'='1' then 'pcs' else 'paket' end)<>'pcs' then rate:=ceil(rate/coalesce((p.app_data->>'packSize')::numeric,100));
  elsif p_item->>'orderUnit'='paket' and coalesce(p.app_data->>'quantityUnit',case when p.app_data->>'packSize'='1' then 'pcs' else 'paket' end)='pcs' then rate:=rate*100;end if;
 end if;
 if rate*q>9999999999 then raise exception 'Order exceeds supported total'; end if;
 return p_item||jsonb_build_object('productName',p.nama_layanan,'unitPrice',rate,'subtotal',rate*q,'specifications',s,'areaMultiplier',area::double precision,'quantityUnit',case when p.runtime_key not in ('kartu-nama','banner') and p_item->>'orderUnit' in ('pcs','paket') then p_item->>'orderUnit' when p.runtime_key='kartu-nama' or p.app_data->>'quantityUnit'='pcs' then 'pcs' else 'paket' end,'packSize',case when p_item->>'orderUnit'='pcs' then 1 when p_item->>'orderUnit'='paket' and p.runtime_key not in ('kartu-nama','banner') then 100 when p.runtime_key='kartu-nama' then 1 else coalesce((p.app_data->>'packSize')::integer,100) end);
end $$;
notify pgrst,'reload schema';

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
