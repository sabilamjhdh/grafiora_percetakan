-- Pesanan langsung di toko: admin-only, harga server, pembayaran ledger, tanpa akun Auth palsu.
begin;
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
commit;
