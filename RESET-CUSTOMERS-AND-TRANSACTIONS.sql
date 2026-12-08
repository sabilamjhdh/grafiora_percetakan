-- PERINTAH PEMELIHARAAN DESTRUKTIF, BUKAN MIGRASI RUTIN.
-- Menghapus SEMUA pelanggan dan transaksi. Jalankan sebagai postgres di SQL Editor.
-- Admin/operator, katalog, desain admin, gateway dan saldo stok dipertahankan.
-- Cadangkan database sebelum menjalankan. Perintah tidak dapat dibatalkan setelah COMMIT.
-- Berkas fisik Storage dihapus melalui Storage API/Dashboard, bukan DELETE storage.objects.
begin;
select pg_advisory_xact_lock(20261019);

create temporary table reset_customer_ids on commit drop as
select id from public.profiles where role='customer';
create temporary table reset_staff_snapshot on commit drop as
select id,role from public.profiles where role in ('admin','operator');

-- Simpan hasil daftar ini bila akan membersihkan berkas fisik melalui Storage Dashboard.
select 'solo-private' as bucket, u.path as object_path
from public.solo_uploads u join reset_customer_ids c on c.id=u.owner_id
union all
select o.bucket_id,o.name from storage.objects o
where o.bucket_id='solo-gallery' and split_part(o.name,'/',1) in (select id::text from reset_customer_ids);

-- Hapus seluruh data transaksi, termasuk data lama yang tidak lagi punya pelanggan.
delete from public.notifikasi;
delete from public.testimoni;
delete from public.pemakaian_bahan;
delete from public.pembayaran;
delete from public.file_desain;
delete from public.detail_pesanan;
delete from public.pesanan;
delete from public.orders;
delete from public.laporan;

do $$ begin
 if to_regclass('public.solo_messages') is not null then
  execute 'delete from public.solo_messages where customer_id in (select id from reset_customer_ids) or sender_id in (select id from reset_customer_ids)';
 end if;
end $$;
delete from public.solo_user_state where owner_id in (select id from reset_customer_ids);
delete from public.solo_uploads where owner_id in (select id from reset_customer_ids);
delete from public.pelanggan;
delete from public.pengguna where role='customer';
delete from public.profiles where id in (select id from reset_customer_ids);
delete from auth.users where id in (select id from reset_customer_ids);

do $$ begin
 if exists(select 1 from reset_staff_snapshot s left join public.profiles p using(id) where p.id is null or p.role<>s.role) then
  raise exception 'Akun admin/operator berubah: seluruh penghapusan dibatalkan.';
 end if;
 if exists(select 1 from public.pelanggan) or exists(select 1 from public.profiles where role='customer') or exists(select 1 from public.pesanan) or exists(select 1 from public.pembayaran) then
  raise exception 'Pengosongan belum lengkap: seluruh penghapusan dibatalkan.';
 end if;
end $$;
commit;

select (select count(*) from public.profiles where role='customer') as pelanggan,
       (select count(*) from public.pesanan) as pesanan,
       (select count(*) from public.pembayaran) as pembayaran,
       (select count(*) from public.profiles where role in ('admin','operator')) as akun_staff;
