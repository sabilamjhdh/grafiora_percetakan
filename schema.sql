-- Jalankan file ini di Supabase SQL Editor.
-- Gunakan anon key di aplikasi. Jangan pernah memakai service role key di frontend.
-- Schema ini disusun agar sesuai dengan UML Sistem Informasi Jasa Percetakan Solo Percetakan.

begin;

create extension if not exists "pgcrypto";

create or replace function public.set_updated_at()
returns trigger
language plpgsql
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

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

alter table public.detail_pesanan
  drop constraint if exists detail_pesanan_id_file_fkey;
alter table public.detail_pesanan
  add constraint detail_pesanan_id_file_fkey
  foreign key (id_file) references public.file_desain(id_file) on delete set null;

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

-- Tabel lama untuk formulir landing page agar kode yang sudah ada tetap berjalan.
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

create or replace function public.current_user_role()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select role from public.profiles where id = auth.uid() and status = 'aktif'), 'customer')
$$;

create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name, phone)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'full_name', ''),
    new.raw_user_meta_data ->> 'phone'
  )
  on conflict (id) do update set
    full_name = excluded.full_name,
    phone = excluded.phone,
    updated_at = now();

  insert into public.pelanggan (profile_id, nama, email, password_hash, no_hp, tanggal_daftar)
  values (
    new.id,
    coalesce(new.raw_user_meta_data ->> 'full_name', split_part(new.email, '@', 1)),
    new.email,
    'managed_by_supabase_auth',
    new.raw_user_meta_data ->> 'phone',
    now()
  )
  on conflict (email) do update set
    profile_id = excluded.profile_id,
    nama = excluded.nama,
    no_hp = excluded.no_hp,
    updated_at = now()
  where public.pelanggan.profile_id = excluded.profile_id;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();

drop trigger if exists set_profiles_updated_at on public.profiles;
create trigger set_profiles_updated_at before update on public.profiles
for each row execute function public.set_updated_at();

drop trigger if exists set_pelanggan_updated_at on public.pelanggan;
create trigger set_pelanggan_updated_at before update on public.pelanggan
for each row execute function public.set_updated_at();

drop trigger if exists set_admin_updated_at on public.admin;
create trigger set_admin_updated_at before update on public.admin
for each row execute function public.set_updated_at();

drop trigger if exists set_pengguna_updated_at on public.pengguna;
create trigger set_pengguna_updated_at before update on public.pengguna
for each row execute function public.set_updated_at();

drop trigger if exists set_kategori_updated_at on public.kategori_layanan;
create trigger set_kategori_updated_at before update on public.kategori_layanan
for each row execute function public.set_updated_at();

drop trigger if exists set_layanan_updated_at on public.layanan;
create trigger set_layanan_updated_at before update on public.layanan
for each row execute function public.set_updated_at();

drop trigger if exists set_pesanan_updated_at on public.pesanan;
create trigger set_pesanan_updated_at before update on public.pesanan
for each row execute function public.set_updated_at();

drop trigger if exists set_detail_pesanan_updated_at on public.detail_pesanan;
create trigger set_detail_pesanan_updated_at before update on public.detail_pesanan
for each row execute function public.set_updated_at();

drop trigger if exists set_file_desain_updated_at on public.file_desain;
create trigger set_file_desain_updated_at before update on public.file_desain
for each row execute function public.set_updated_at();

drop trigger if exists set_gateway_updated_at on public.payment_gateway;
create trigger set_gateway_updated_at before update on public.payment_gateway
for each row execute function public.set_updated_at();

drop trigger if exists set_pembayaran_updated_at on public.pembayaran;
create trigger set_pembayaran_updated_at before update on public.pembayaran
for each row execute function public.set_updated_at();

drop trigger if exists set_stok_updated_at on public.stok_bahan;
create trigger set_stok_updated_at before update on public.stok_bahan
for each row execute function public.set_updated_at();

drop trigger if exists set_testimoni_updated_at on public.testimoni;
create trigger set_testimoni_updated_at before update on public.testimoni
for each row execute function public.set_updated_at();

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

alter table public.profiles enable row level security;
alter table public.pelanggan enable row level security;
alter table public.admin enable row level security;
alter table public.pengguna enable row level security;
alter table public.kategori_layanan enable row level security;
alter table public.layanan enable row level security;
alter table public.pesanan enable row level security;
alter table public.detail_pesanan enable row level security;
alter table public.file_desain enable row level security;
alter table public.payment_gateway enable row level security;
alter table public.pembayaran enable row level security;
alter table public.stok_bahan enable row level security;
alter table public.pemakaian_bahan enable row level security;
alter table public.testimoni enable row level security;
alter table public.laporan enable row level security;
alter table public.notifikasi enable row level security;
alter table public.orders enable row level security;

drop policy if exists "Profiles are visible to owner" on public.profiles;
create policy "Profiles are visible to owner"
on public.profiles for select
using (auth.uid() = id or public.current_user_role() in ('admin', 'operator'));

drop policy if exists "Profiles can be updated by owner" on public.profiles;
create policy "Profiles can be updated by owner"
on public.profiles for update
using (auth.uid() = id or public.current_user_role() in ('admin', 'operator'))
with check (auth.uid() = id or public.current_user_role() in ('admin', 'operator'));

drop policy if exists "Public can read active categories" on public.kategori_layanan;
create policy "Public can read active categories"
on public.kategori_layanan for select
using (status_kategori = 'aktif' or public.current_user_role() in ('admin', 'operator'));

drop policy if exists "Public can read active services" on public.layanan;
create policy "Public can read active services"
on public.layanan for select
using (status_layanan = 'aktif' or public.current_user_role() in ('admin', 'operator'));

drop policy if exists "Admin can manage categories" on public.kategori_layanan;
create policy "Admin can manage categories"
on public.kategori_layanan for all
using (public.current_user_role() in ('admin', 'operator'))
with check (public.current_user_role() in ('admin', 'operator'));

drop policy if exists "Admin can manage services" on public.layanan;
create policy "Admin can manage services"
on public.layanan for all
using (public.current_user_role() in ('admin', 'operator'))
with check (public.current_user_role() in ('admin', 'operator'));

drop policy if exists "Customers can manage own customer data" on public.pelanggan;
create policy "Customers can manage own customer data"
on public.pelanggan for all
using (profile_id = auth.uid() or public.current_user_role() in ('admin', 'operator'))
with check (profile_id = auth.uid() or public.current_user_role() in ('admin', 'operator'));

drop policy if exists "Customers can create and read own orders" on public.pesanan;
create policy "Customers can create and read own orders"
on public.pesanan for all
using (
  public.current_user_role() in ('admin', 'operator')
  or exists (select 1 from public.pelanggan p where p.id_pelanggan = pesanan.id_pelanggan and p.profile_id = auth.uid())
)
with check (
  public.current_user_role() in ('admin', 'operator')
  or exists (select 1 from public.pelanggan p where p.id_pelanggan = pesanan.id_pelanggan and p.profile_id = auth.uid())
);

drop policy if exists "Customers can read own order details" on public.detail_pesanan;
create policy "Customers can read own order details"
on public.detail_pesanan for select
using (
  public.current_user_role() in ('admin', 'operator')
  or exists (
    select 1
    from public.pesanan ps
    join public.pelanggan p on p.id_pelanggan = ps.id_pelanggan
    where ps.id_pesanan = detail_pesanan.id_pesanan and p.profile_id = auth.uid()
  )
);

drop policy if exists "Admin can manage order details" on public.detail_pesanan;
create policy "Admin can manage order details"
on public.detail_pesanan for all
using (public.current_user_role() in ('admin', 'operator'))
with check (public.current_user_role() in ('admin', 'operator'));

drop policy if exists "Customers can manage own design files" on public.file_desain;
create policy "Customers can manage own design files"
on public.file_desain for all
using (
  public.current_user_role() in ('admin', 'operator')
  or exists (select 1 from public.pelanggan p where p.id_pelanggan = file_desain.id_pelanggan and p.profile_id = auth.uid())
)
with check (
  public.current_user_role() in ('admin', 'operator')
  or exists (select 1 from public.pelanggan p where p.id_pelanggan = file_desain.id_pelanggan and p.profile_id = auth.uid())
);

drop policy if exists "Customers can read own payments" on public.pembayaran;
create policy "Customers can read own payments"
on public.pembayaran for select
using (
  public.current_user_role() in ('admin', 'operator')
  or exists (
    select 1
    from public.pesanan ps
    join public.pelanggan p on p.id_pelanggan = ps.id_pelanggan
    where ps.id_pesanan = pembayaran.id_pesanan and p.profile_id = auth.uid()
  )
);

drop policy if exists "Admin can manage payments" on public.pembayaran;
create policy "Admin can manage payments"
on public.pembayaran for all
using (public.current_user_role() in ('admin', 'operator'))
with check (public.current_user_role() in ('admin', 'operator'));

drop policy if exists "Public can read active gateways" on public.payment_gateway;
create policy "Public can read active gateways"
on public.payment_gateway for select
using (status_gateway = 'aktif' or public.current_user_role() in ('admin', 'operator'));

drop policy if exists "Admin can manage gateways" on public.payment_gateway;
create policy "Admin can manage gateways"
on public.payment_gateway for all
using (public.current_user_role() in ('admin', 'operator'))
with check (public.current_user_role() in ('admin', 'operator'));

drop policy if exists "Admin can manage stock" on public.stok_bahan;
create policy "Admin can manage stock"
on public.stok_bahan for all
using (public.current_user_role() in ('admin', 'operator'))
with check (public.current_user_role() in ('admin', 'operator'));

drop policy if exists "Admin can manage material usage" on public.pemakaian_bahan;
create policy "Admin can manage material usage"
on public.pemakaian_bahan for all
using (public.current_user_role() in ('admin', 'operator'))
with check (public.current_user_role() in ('admin', 'operator'));

drop policy if exists "Public can read visible testimonials" on public.testimoni;
create policy "Public can read visible testimonials"
on public.testimoni for select
using (status_tampil = 'tampil' or public.current_user_role() in ('admin', 'operator'));

drop policy if exists "Customers can create testimonials" on public.testimoni;
create policy "Customers can create testimonials"
on public.testimoni for insert
with check (
  public.current_user_role() in ('admin', 'operator')
  or exists (select 1 from public.pelanggan p where p.id_pelanggan = testimoni.id_pelanggan and p.profile_id = auth.uid())
);

drop policy if exists "Admin can update testimonials" on public.testimoni;
create policy "Admin can update testimonials"
on public.testimoni for update
using (public.current_user_role() in ('admin', 'operator'))
with check (public.current_user_role() in ('admin', 'operator'));

drop policy if exists "Admin can delete testimonials" on public.testimoni;
create policy "Admin can delete testimonials"
on public.testimoni for delete
using (public.current_user_role() in ('admin', 'operator'));

drop policy if exists "Admin can manage reports" on public.laporan;
create policy "Admin can manage reports"
on public.laporan for all
using (public.current_user_role() in ('admin', 'operator'))
with check (public.current_user_role() in ('admin', 'operator'));

drop policy if exists "Admin can manage users" on public.pengguna;
create policy "Admin can manage users"
on public.pengguna for all
using (public.current_user_role() = 'admin')
with check (public.current_user_role() = 'admin');

drop policy if exists "Admin can read admin accounts" on public.admin;
create policy "Admin can read admin accounts"
on public.admin for select
using (public.current_user_role() = 'admin');

drop policy if exists "Customers can read own notifications" on public.notifikasi;
create policy "Customers can read own notifications"
on public.notifikasi for all
using (
  public.current_user_role() in ('admin', 'operator')
  or exists (select 1 from public.pelanggan p where p.id_pelanggan = notifikasi.id_pelanggan and p.profile_id = auth.uid())
)
with check (public.current_user_role() in ('admin', 'operator'));

drop policy if exists "Anyone can create orders" on public.orders;
create policy "Anyone can create orders"
on public.orders for insert
with check (true);

drop policy if exists "Users can read own orders" on public.orders;
create policy "Users can read own orders"
on public.orders for select
using (auth.uid() = user_id or public.current_user_role() in ('admin', 'operator'));

-- Authentication belongs to Supabase Auth. Provision staff profiles through
-- a trusted database connection; never seed reusable account credentials.
update public.admin set password_hash = 'managed_by_supabase_auth'
where lower(email) = 'adminsp@gmail.com';
update public.pengguna set password_hash = 'managed_by_supabase_auth'
where lower(email) = 'adminsp@gmail.com';

insert into public.kategori_layanan (nama_kategori, deskripsi, status_kategori)
values
  ('Kartu Nama', 'Cetak kartu nama profesional untuk kebutuhan bisnis.', 'aktif'),
  ('Brosur', 'Cetak brosur promosi lipat dan non-lipat.', 'aktif'),
  ('Banner', 'Cetak banner indoor dan outdoor.', 'aktif'),
  ('Stiker', 'Cetak stiker vinyl, label, dan cutting.', 'aktif'),
  ('Undangan', 'Cetak undangan acara dan pernikahan.', 'aktif'),
  ('Poster', 'Cetak poster promosi dan informasi.', 'aktif')
on conflict (nama_kategori) do update set
  deskripsi = excluded.deskripsi,
  status_kategori = excluded.status_kategori,
  updated_at = now();

insert into public.layanan (id_kategori, nama_layanan, deskripsi, harga_dasar, satuan, estimasi_waktu, status_layanan)
select k.id_kategori, v.nama_layanan, v.deskripsi, v.harga_dasar, v.satuan, v.estimasi_waktu, 'aktif'
from (values
  ('Kartu Nama', 'Kartu Nama', 'Kartu nama full color bahan art carton 260 gsm.', 50000::numeric, '100 pcs', 2),
  ('Brosur', 'Brosur', 'Brosur promosi full color.', 75000::numeric, '100 pcs', 3),
  ('Banner', 'Banner', 'Banner flexi indoor atau outdoor.', 120000::numeric, 'pcs', 2),
  ('Stiker', 'Stiker', 'Stiker vinyl atau label produk.', 25000::numeric, '100 pcs', 2),
  ('Undangan', 'Undangan', 'Undangan premium sesuai desain.', 100000::numeric, '100 pcs', 4),
  ('Poster', 'Poster', 'Poster promosi ukuran A3/A2.', 70000::numeric, 'pcs', 2)
) as v(nama_kategori, nama_layanan, deskripsi, harga_dasar, satuan, estimasi_waktu)
join public.kategori_layanan k on k.nama_kategori = v.nama_kategori
on conflict (nama_layanan) do update set
  id_kategori = excluded.id_kategori,
  deskripsi = excluded.deskripsi,
  harga_dasar = excluded.harga_dasar,
  satuan = excluded.satuan,
  estimasi_waktu = excluded.estimasi_waktu,
  status_layanan = excluded.status_layanan,
  updated_at = now();

insert into public.payment_gateway (nama_gateway, jenis, kode_gateway, api_key, status_gateway)
values
  ('Transfer Bank', 'Transfer', 'BCA-1234567890', 'manual-bank', 'aktif'),
  ('E-Wallet', 'Dompet Digital', 'DANA/OVO/GOPAY-082180009297', 'manual-ewallet', 'aktif'),
  ('QRIS', 'QR Code', 'QRIS-SOLO-PERCETAKAN', 'manual-qris', 'aktif'),
  ('Cash di Toko', 'Tunai', 'KASIR-TOKO', 'cash-only', 'aktif')
on conflict (nama_gateway) do update set
  jenis = excluded.jenis,
  kode_gateway = excluded.kode_gateway,
  status_gateway = excluded.status_gateway,
  updated_at = now();

insert into public.stok_bahan (nama_bahan, satuan, jumlah_stok, stok_minimum, harga_beli, status_stok)
values
  ('Art Carton 260 gsm', 'lembar', 1200, 250, 650, 'tersedia'),
  ('Art Paper 150 gsm', 'lembar', 900, 200, 520, 'tersedia'),
  ('Vinyl Sticker', 'meter', 140, 35, 14500, 'tersedia'),
  ('Flexi China', 'meter', 80, 25, 18000, 'tersedia'),
  ('Jasmine Paper', 'lembar', 320, 80, 1200, 'tersedia'),
  ('Tinta CMYK', 'botol', 18, 8, 85000, 'tersedia')
on conflict (nama_bahan) do update set
  satuan = excluded.satuan,
  jumlah_stok = excluded.jumlah_stok,
  stok_minimum = excluded.stok_minimum,
  harga_beli = excluded.harga_beli,
  status_stok = excluded.status_stok,
  updated_at = now();

-- Security migration: these replacements also harden an existing installation.
revoke create on schema public from public, anon, authenticated;

-- Deployment notes:
-- * Run the whole file as the schema owner. Existing business rows are not
--   repaired retroactively; reconcile inconsistent payments/orders separately.
-- * Rotate previously seeded credentials and any exposed gateway keys, including
--   copies in Auth, backups and application configuration.
-- * Refunds, shipping addresses/tracking, a minimum DP percentage and storage
--   object authorization have no supporting model here and require follow-up.
-- * Service-role credentials and database owners remain trusted; custom policies
--   installed outside this schema must be audited separately.
-- * Gateway SELECT * now fails for browser roles; request the safe columns.
--   Profile role/status changes require a trusted backend/database connection.
create or replace function public.guard_profile_privileges()
returns trigger language plpgsql set search_path = '' as $$
begin
  if current_user not in ('postgres', 'supabase_admin', 'service_role') then
    if tg_op = 'INSERT' then
      if new.role <> 'customer' or new.status <> 'aktif' then
        raise exception 'Staff provisioning requires a trusted database connection';
      end if;
    elsif new.id is distinct from old.id
       or new.role is distinct from old.role
       or new.status is distinct from old.status then
      raise exception 'Profile identity, role and status are protected';
    end if;
  end if;
  return new;
end;
$$;
drop trigger if exists guard_profile_privileges on public.profiles;
create trigger guard_profile_privileges before insert or update on public.profiles
for each row execute function public.guard_profile_privileges();

-- Table-level SELECT would expose api_key regardless of column grants.
revoke all on public.payment_gateway from public, anon, authenticated;
revoke select (api_key), insert (api_key), update (api_key)
on public.payment_gateway from public, anon, authenticated;
grant select (id_gateway, nama_gateway, jenis, kode_gateway, status_gateway,
              created_at, updated_at) on public.payment_gateway to anon, authenticated;
drop policy if exists "Admin can manage gateways" on public.payment_gateway;
-- Secret maintenance is restricted to trusted database/service-role access.

create or replace function public.guard_order_workflow()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  staff boolean := public.current_user_role() in ('admin', 'operator')
    or coalesce(auth.role(), '') in ('service_role', '') and auth.uid() is null;
  paid numeric;
  expected_payment text;
begin
  if tg_op = 'DELETE' then
    raise exception 'Orders must be cancelled, not deleted';
  end if;
  if tg_op = 'INSERT' then
    if new.status_pesanan <> 'menunggu_konfirmasi'
       or new.status_pembayaran <> 'menunggu_konfirmasi'
       or (not staff and new.total_harga <> 0) then
      raise exception 'New orders must start pending and be priced by staff';
    end if;
    return new;
  end if;
  if new.id_pesanan is distinct from old.id_pesanan
     or new.id_pelanggan is distinct from old.id_pelanggan then
    raise exception 'Order identity and ownership are immutable';
  end if;
  if not staff then
    if old.status_pesanan <> 'menunggu_konfirmasi'
       or new.status_pesanan <> 'dibatalkan'
       or (to_jsonb(new) - array['status_pesanan','status_pembayaran','updated_at'])
          is distinct from
          (to_jsonb(old) - array['status_pesanan','status_pembayaran','updated_at']) then
      raise exception 'Customers may only cancel a pending order';
    end if;
  end if;
  if new.status_pesanan is distinct from old.status_pesanan then
    if not (
      (old.status_pesanan = 'menunggu_konfirmasi' and new.status_pesanan in ('sedang_diproses','dibatalkan'))
      or (old.status_pesanan = 'sedang_diproses' and new.status_pesanan = 'siap_diambil')
      or (old.status_pesanan = 'siap_diambil' and
          ((new.metode_pengambilan = 'dikirim' and new.status_pesanan = 'dikirim')
           or (new.metode_pengambilan = 'ambil_di_toko' and new.status_pesanan = 'selesai')))
      or (old.status_pesanan = 'dikirim' and new.status_pesanan = 'diterima')
      or (old.status_pesanan = 'diterima' and new.status_pesanan = 'selesai')
    ) then
      raise exception 'Invalid order transition: % -> %', old.status_pesanan, new.status_pesanan;
    end if;
  end if;
  if old.status_pesanan in ('selesai','dibatalkan') and
     (to_jsonb(new) - 'updated_at') is distinct from (to_jsonb(old) - 'updated_at') then
    raise exception 'Terminal orders are immutable';
  end if;
  if old.status_pesanan <> 'menunggu_konfirmasi' and
     (new.total_harga is distinct from old.total_harga
      or new.metode_pengambilan is distinct from old.metode_pengambilan) then
    raise exception 'Price and fulfillment method are locked after production starts';
  end if;
  select coalesce(sum(jumlah), 0) into paid from public.pembayaran
  where id_pesanan = old.id_pesanan and status_pembayaran = 'berhasil';
  if paid > new.total_harga then
    raise exception 'Confirmed payments exceed order total';
  end if;
  expected_payment := case
    when new.status_pesanan = 'dibatalkan' then 'dibatalkan'
    when new.total_harga > 0 and paid >= new.total_harga then 'lunas'
    when paid > 0 then 'sudah_bayar_dp'
    else 'menunggu_konfirmasi' end;
  if new.status_pesanan = 'dibatalkan' then
    if paid > 0 then
      raise exception 'Paid orders require a separate refund workflow before cancellation';
    end if;
    new.status_pembayaran := 'dibatalkan';
  elsif new.status_pembayaran <> expected_payment then
    raise exception 'Payment summary must match confirmed payment records';
  end if;
  if new.status_pesanan in ('dikirim','diterima','selesai')
     and expected_payment <> 'lunas' then
    raise exception 'Shipping and completion require confirmed full payment';
  end if;
  if new.status_pesanan = 'sedang_diproses' and paid <= 0 then
    raise exception 'Production requires a confirmed deposit';
  end if;
  return new;
end;
$$;
drop trigger if exists guard_order_workflow on public.pesanan;
create trigger guard_order_workflow before insert or update or delete on public.pesanan
for each row execute function public.guard_order_workflow();

create or replace function public.guard_payment_workflow()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  order_row public.pesanan%rowtype;
  paid numeric;
begin
  if tg_op = 'DELETE' then
    raise exception 'Payment records must be retained for audit';
  end if;
  if tg_op = 'UPDATE' then
    if new.id_pembayaran is distinct from old.id_pembayaran
       or new.id_pesanan is distinct from old.id_pesanan then
      raise exception 'Payment identity and order are immutable';
    end if;
    if old.status_pembayaran <> 'menunggu_konfirmasi' then
      raise exception 'Finalized payments are immutable';
    end if;
  end if;
  -- Serialize confirmations against the parent order to prevent overpayment races.
  select * into order_row from public.pesanan
  where id_pesanan = new.id_pesanan for update;
  if not found or order_row.status_pesanan in ('dibatalkan','selesai') then
    raise exception 'Payments require an active order';
  end if;
  if order_row.metode_pengambilan = 'dikirim' and new.metode_pembayaran = 'cash' then
    raise exception 'Cash is unavailable for delivery';
  end if;
  if new.status_pembayaran = 'berhasil' then
    select coalesce(sum(jumlah),0) into paid from public.pembayaran
    where id_pesanan = new.id_pesanan and status_pembayaran = 'berhasil'
      and id_pembayaran <> new.id_pembayaran;
    if paid + new.jumlah > order_row.total_harga
       or (new.jenis_pembayaran = 'pelunasan' and paid + new.jumlah <> order_row.total_harga) then
      raise exception 'Confirmed payment must fit the outstanding balance';
    end if;
  end if;
  return new;
end;
$$;
drop trigger if exists guard_payment_workflow on public.pembayaran;
create trigger guard_payment_workflow before insert or update or delete on public.pembayaran
for each row execute function public.guard_payment_workflow();

create or replace function public.sync_order_payment()
returns trigger language plpgsql security definer set search_path = '' as $$
declare paid numeric;
begin
  select coalesce(sum(jumlah),0) into paid from public.pembayaran
  where id_pesanan = new.id_pesanan and status_pembayaran = 'berhasil';
  update public.pesanan set status_pembayaran = case
    when total_harga > 0 and paid >= total_harga then 'lunas'
    when paid > 0 then 'sudah_bayar_dp'
    else 'menunggu_konfirmasi' end
  where id_pesanan = new.id_pesanan;
  return new;
end;
$$;
drop trigger if exists sync_order_payment on public.pembayaran;
create trigger sync_order_payment after insert or update on public.pembayaran
for each row execute function public.sync_order_payment();

-- Trigger-only functions are not public RPC endpoints.
revoke all on function public.guard_profile_privileges(), public.guard_order_workflow(),
  public.guard_payment_workflow(), public.sync_order_payment(), public.handle_new_user()
from public, anon, authenticated;

-- Legacy lead submissions must not impersonate another account or set status.
drop policy if exists "Anyone can create orders" on public.orders;
create policy "Anyone can create orders" on public.orders for insert
with check (status = 'baru' and (user_id is null or user_id = auth.uid()));

-- A design must belong to the same customer as its parent order.
drop policy if exists "Customers can manage own design files" on public.file_desain;
create policy "Customers can manage own design files" on public.file_desain for all
using (public.current_user_role() in ('admin','operator') or exists (
  select 1 from public.pesanan ps join public.pelanggan p using (id_pelanggan)
  where ps.id_pesanan = file_desain.id_pesanan
    and p.id_pelanggan = file_desain.id_pelanggan and p.profile_id = auth.uid()
))
with check (public.current_user_role() in ('admin','operator') or (
  status_file = 'menunggu_review' and catatan_review is null and exists (
    select 1 from public.pesanan ps join public.pelanggan p using (id_pelanggan)
    where ps.id_pesanan = file_desain.id_pesanan
      and p.id_pelanggan = file_desain.id_pelanggan and p.profile_id = auth.uid()
      and ps.status_pesanan = 'menunggu_konfirmasi'
  )
));

commit;
