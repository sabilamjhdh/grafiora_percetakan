-- Per-product material price + finishing surcharge, per package (cards remain per pcs).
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
notify pgrst, 'reload schema';
commit;
