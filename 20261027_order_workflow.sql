-- Automatic verified payment / production workflow. Run after the existing runtime migrations.
begin;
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
commit;
