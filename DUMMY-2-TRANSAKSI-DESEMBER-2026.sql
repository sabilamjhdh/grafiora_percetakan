-- Jalankan setelah migrasi Pesanan Toko, harga banner, dan harga gabungan empat produk.
-- Dua pelanggan berbeda pada 3 Desember 2026. Memperbarui dummy sebelumnya tanpa menggandakan.
begin;
do $$
declare admin_id uuid; gateway uuid; product_key text; result jsonb; request_id uuid; v_day integer; stamp timestamptz; finished_stamp timestamptz; order_id uuid;
begin
 select id into admin_id from public.profiles where role='admin' and status='aktif' order by id limit 1;
 if admin_id is null then raise exception 'Akun admin aktif belum tersedia'; end if;
 select id_gateway into gateway from public.payment_gateway where status_gateway='aktif' and (lower(trim(jenis)) in ('cash','tunai') or lower(trim(nama_gateway)) in ('cash','cash di toko','tunai','pembayaran tunai')) order by id_gateway limit 1;
 if gateway is null then raise exception 'Aktifkan metode pembayaran cash terlebih dahulu'; end if;
 perform set_config('request.jwt.claim.sub',admin_id::text,true);
 for v_day in select unnest(array[4,6]) loop
  request_id:=case when v_day=4 then 'd0042026-1204-4000-8000-000000000004'::uuid else 'd0062026-1206-4000-8000-000000000006'::uuid end;
  select id_pesanan into order_id from public.pesanan where app_data->>'storeRequestId'=request_id::text;
  if order_id is null then
  select coalesce(runtime_key,id_layanan::text) into product_key from public.layanan where status_layanan='aktif' order by case when runtime_key=case when v_day=4 then 'brosur' else 'banner' end then 0 else 1 end,id_layanan limit 1;
  if product_key is null then raise exception 'Produk katalog aktif belum tersedia';end if;
  result:=public.solo_admin_store_order(request_id,jsonb_build_object(
   'customerName',case when v_day=4 then 'Rina Wulandari' else 'Dimas Pratama' end,
   'phone','','deliveryMethod','Ambil di Toko','paymentKind','full','confirmed',true,'fulfillment','complete','gatewayId',gateway,
   'notes',case when v_day=4 then 'Brosur A4 Art Paper 150 gsm, 2 paket isi 100 lembar: 2 x Rp85.000 = Rp170.000, tanpa laminasi. Diambil dan dibayar tunai di toko.' else 'Banner 2 x 1 m, Flexi China standar 280 gsm: 2 m2 x Rp25.000 = Rp50.000, tanpa finishing tambahan. Diambil dan dibayar tunai di toko.' end,
   'items',jsonb_build_array(jsonb_build_object('productId',product_key,'customProduct',false,'qty',case when v_day=4 then 2 else 1 end,'quantityUnit','paket','unitPrice',case when v_day=4 then 85000 else 50000 end,'specifications',jsonb_build_object('size',case when v_day=4 then 'A4' else '200 x 100 cm' end,'paper',case when v_day=4 then 'Art Paper 150 gsm' else 'Flexi China standar 280 gsm' end,'finish',case when v_day=4 then 'Tanpa laminasi' else 'Tanpa finishing' end)))));
  select id_pesanan into order_id from public.pesanan where kode_pesanan=result->>'id';
  end if;
  stamp:=make_timestamptz(2026,12,3,case when v_day=4 then 9 else 14 end,case when v_day=4 then 15 else 20 end,0,'Asia/Jakarta');
  finished_stamp:=make_timestamptz(2026,12,case when v_day=4 then 7 else 4 end,case when v_day=4 then 10 else 14 end,case when v_day=4 then 30 else 45 end,0,'Asia/Jakarta');
  if v_day=4 then
   update public.detail_pesanan set ukuran='A4',jumlah=2,harga_satuan=85000,app_data=app_data||jsonb_build_object('customProduct',false,'qty',2,'unitPrice',85000,'subtotal',170000,'packSize',100,'quantityUnit','paket','specifications',jsonb_build_object('size','A4','paper','Art Paper 150 gsm','finish','Tanpa laminasi')) where id_pesanan=order_id;
   update public.pesanan set total_harga=170000,app_data=app_data||jsonb_build_object('total',170000,'discount',0,'promotionDiscount',0,'afterDiscount',170000,'dp',85000,'paidAmount',170000) where id_pesanan=order_id;
   update public.pembayaran set jumlah=170000 where id_pesanan=order_id;
  end if;
  if v_day=6 then
   update public.detail_pesanan set ukuran='200 x 100 cm',jumlah=1,harga_satuan=50000,app_data=app_data||jsonb_build_object('customProduct',false,'qty',1,'unitPrice',50000,'subtotal',50000,'quantityUnit','pcs','specifications',jsonb_build_object('size','200 x 100 cm','paper','Flexi China standar 280 gsm','finish','Tanpa finishing')) where id_pesanan=order_id;
   update public.pesanan set total_harga=50000,app_data=app_data||jsonb_build_object('total',50000,'discount',0,'promotionDiscount',0,'afterDiscount',50000,'dp',25000,'paidAmount',50000) where id_pesanan=order_id;
   update public.pembayaran set jumlah=50000 where id_pesanan=order_id;
  end if;
  update public.pelanggan set nama=case when v_day=4 then 'Rina Wulandari' else 'Dimas Pratama' end where id_pelanggan=(select id_pelanggan from public.pesanan where id_pesanan=order_id);
  update public.pesanan set catatan=case when v_day=4 then 'Brosur A4 Art Paper 150 gsm, 2 paket isi 100 lembar: 2 x Rp85.000 = Rp170.000, tanpa laminasi. Diambil dan dibayar tunai di toko.' else 'Banner 2 x 1 m, Flexi China standar 280 gsm: 2 m2 x Rp25.000 = Rp50.000, tanpa finishing tambahan. Diambil dan dibayar tunai di toko.' end where id_pesanan=order_id;
  update public.pesanan set tanggal_pesanan=stamp,app_data=app_data||jsonb_build_object('notes',case when v_day=4 then 'Brosur A4 Art Paper 150 gsm, 2 paket isi 100 lembar: 2 x Rp85.000 = Rp170.000, tanpa laminasi. Diambil dan dibayar tunai di toko.' else 'Banner 2 x 1 m, Flexi China standar 280 gsm: 2 m2 x Rp25.000 = Rp50.000, tanpa finishing tambahan. Diambil dan dibayar tunai di toko.' end,'customerName',case when v_day=4 then 'Rina Wulandari' else 'Dimas Pratama' end,'dummy',true,'date',to_char(stamp at time zone 'Asia/Jakarta','DD Mon YYYY'),'createdAt',stamp,'paidAt',stamp,'productionCompletedAt',finished_stamp,'completedAt',finished_stamp,'statusHistory',jsonb_build_array(jsonb_build_object('status','Sedang Diproses','at',stamp),jsonb_build_object('status','Siap Diambil','at',finished_stamp),jsonb_build_object('status','Selesai','at',finished_stamp))) where id_pesanan=order_id;
  update public.pembayaran set tanggal_pembayaran=stamp,app_data=app_data||jsonb_build_object('dummy',true,'verifiedAt',stamp) where id_pesanan=order_id;
 end loop;
end $$;
commit;
select kode_pesanan,tanggal_pesanan,total_harga,status_pesanan,status_pembayaran from public.pesanan where app_data->>'storeRequestId' in ('d0042026-1204-4000-8000-000000000004','d0062026-1206-4000-8000-000000000006') order by tanggal_pesanan;
