-- Perbaikan: fungsi hapus gateway dan bahan belum ditemukan (PGRST202).
-- Jalankan seluruh file ini di SQL Editor proyek Supabase aplikasi.
-- Aman dijalankan ulang. Data transaksi dan pemakaian tetap dilindungi.
begin;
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
commit;
