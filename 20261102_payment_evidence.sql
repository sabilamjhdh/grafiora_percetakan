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
