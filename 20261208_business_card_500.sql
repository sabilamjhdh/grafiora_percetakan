-- Harga dasar kartu nama: Rp500/pcs, Rp50.000/box (100 pcs).
-- Transaksi yang sudah tersimpan tidak berubah.
begin;
update public.layanan set harga_dasar=500,app_data=app_data||jsonb_build_object(
 'price',500,'pricingMode','per-piece','pricingVersion',2,'packSize',1,
 'description','Harga dasar Rp500 per pcs. 1 box berisi 100 pcs, mulai Rp50.000 per box. Cetak satu sisi ukuran standar 9 x 5.5 cm; finishing tambahan dihitung terpisah.',
 'materialPrices',coalesce(app_data->'materialPrices','{}'::jsonb)||jsonb_build_object('Art Carton 260 gsm',500))
where runtime_key='kartu-nama';
notify pgrst,'reload schema';
commit;
