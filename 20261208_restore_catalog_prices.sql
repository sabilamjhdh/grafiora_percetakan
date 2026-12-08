-- Retablit les tarifs convenus, sans suppression de produits ni transactions.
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
 return p_item||jsonb_build_object('productName',p.nama_layanan,'unitPrice',rate,'subtotal',rate*q,'specifications',s,'areaMultiplier',area::double precision,'quantityUnit',case when p.runtime_key='kartu-nama' then 'pcs' else 'paket' end,'packSize',case when p.runtime_key='kartu-nama' then 1 else coalesce((p.app_data->>'packSize')::integer,100) end);
end $$;
update public.layanan set harga_dasar=85000,app_data=app_data||'{"price": 85000, "packSize": 100, "description": "Harga per paket 100 lembar A4, cetak satu sisi. A5 setengah tarif A4, A3 dua kali tarif A4.", "materialPrices": {"Art Paper 150 gsm": 85000, "Matt Paper 150 gsm": 95000, "HVS 100 gsm": 70000, "Art Carton 230 gsm": 125000}, "finishingPrices": {"Tanpa laminasi": 0, "Doff": 20000, "Glossy": 15000}, "specificationOptions": {"size": ["A5", "A4", "A3"], "paper": ["Art Paper 150 gsm", "Matt Paper 150 gsm", "HVS 100 gsm", "Art Carton 230 gsm"], "finish": ["Tanpa laminasi", "Doff", "Glossy"]}, "sizeMultipliers": {"A5": 0.5, "A4": 1, "A3": 2}}'::jsonb where runtime_key='brosur';
update public.layanan set harga_dasar=4000,app_data=app_data||'{"price": 4000, "packSize": 1, "description": "Harga per lembar ukuran A4. Tarif meningkat mengikuti ukuran. Cetak satu sisi.", "materialPrices": {"Art Paper 150 gsm": 4000, "Art Carton 260 gsm": 6000, "Albatros": 8000, "Photo Paper": 10000}, "finishingPrices": {"Tanpa laminasi": 0, "Doff": 3000, "Glossy": 3000}, "specificationOptions": {"size": ["A4", "A3", "A2", "A1", "A0"], "paper": ["Art Paper 150 gsm", "Art Carton 260 gsm", "Albatros", "Photo Paper"], "finish": ["Tanpa laminasi", "Doff", "Glossy"]}, "sizeMultipliers": {"A4": 1, "A3": 2, "A2": 4, "A1": 8, "A0": 16}}'::jsonb where runtime_key='poster';
update public.layanan set harga_dasar=4000,app_data=app_data||'{"price": 4000, "packSize": 1, "description": "Harga per lembar A4, belum termasuk potong pola khusus. A3 dua kali tarif A4.", "materialPrices": {"Stiker HVS": 4000, "Stiker Kromo": 6000, "Stiker Kraft": 8000, "Stiker Vinyl": 12000, "Stiker Transparan": 15000}, "finishingPrices": {"Tanpa laminasi": 0, "Doff": 3000, "Glossy": 3000}, "specificationOptions": {"size": ["A4", "A3"], "paper": ["Stiker HVS", "Stiker Kromo", "Stiker Kraft", "Stiker Vinyl", "Stiker Transparan"], "finish": ["Tanpa laminasi", "Doff", "Glossy"]}, "sizeMultipliers": {"A4": 1, "A3": 2}}'::jsonb where runtime_key='stiker';
update public.layanan set harga_dasar=450,app_data=app_data||'{"price": 450, "packSize": 1, "description": "Harga dasar Rp450 per pcs atau Rp45.000 per box isi 100 pcs. Ukuran standar 9 x 5.5 cm, cetak satu sisi, tanpa laminasi. Tarif bahan dan finishing mengikuti pilihan.", "materialPrices": {"Art Carton 260 gsm": 450, "Art Carton 310 gsm": 450, "Ivory 260 gsm": 500, "Linen": 450}, "finishingPrices": {"Tanpa laminasi": 0, "Doff": 250, "Glossy": 200}, "pricingMode": "per-piece", "pricingVersion": 2, "boxSize": 100}'::jsonb where runtime_key='kartu-nama';
notify pgrst,'reload schema';
commit;
