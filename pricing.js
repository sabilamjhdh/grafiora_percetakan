const positive = value => typeof value === 'number' && Number.isFinite(value) && value > 0;
function invalid(message) { throw Object.assign(new Error(message), { status: 400 }); }

export function cardConfig(product) {
  const basePrice = product.price ?? 1500;
  const materialPrices = { 'Art Carton 260 gsm': basePrice, 'Art Carton 310 gsm': 1800, 'Ivory 260 gsm': 2000, Linen: 2500, ...product.materialPrices };
  const finishingPrices = { 'Tanpa laminasi': 0, Doff: 200, Glossy: 300, ...product.finishingPrices };
  for (const [rates, allowZero] of [[materialPrices, false], [finishingPrices, true]]) {
    for (const rate of Object.values(rates)) if (rate !== null && !(positive(rate) || allowZero && rate === 0)) invalid('Tarif spesifikasi tidak valid.');
  }
  const areaBase = product.customAreaBase ?? 49.5;
  if (!positive(basePrice) || !positive(areaBase)) invalid('Konfigurasi harga kartu tidak valid.');
  return { pricingMode: 'per-piece', pricingVersion: 2, customPricingMode: 'area', basePrice, packSize: 1, quantityUnit: 'pcs', defaultQty: Math.max(1, Math.floor(50000 / basePrice)), width: 9, height: 5.5, standardArea: 49.5, minDimension: 3, maxDimension: 20, customAreaBase: areaBase, materialPrices, finishingPrices };
}

export function variantConfig(product) {
  const configured = product.specificationOptions || {};
  const paper = configured.paper?.length ? configured.paper : product.id === 'banner' ? ['Flexi 280 gsm','Flexi 340 gsm'] : ['Art Carton 260 gsm','Art Paper 150 gsm'];
  const finish = configured.finish?.length ? configured.finish : product.id === 'banner' ? ['Tanpa finishing','Mata ayam'] : ['Tanpa laminasi','Doff','Glossy'];
  const materialPrices = Object.fromEntries(paper.map((name,i)=>[name,i===0?product.price:null]));
  const finishingPrices = Object.fromEntries(finish.map((name,i)=>[name,i===0?0:null]));
  Object.assign(materialPrices,product.materialPrices); Object.assign(finishingPrices,product.finishingPrices);
  for(const [rates,zero] of [[materialPrices,false],[finishingPrices,true]]) for(const value of Object.values(rates)) if(value!==null && !(positive(value)||zero&&value===0)) invalid('Tarif bahan atau finishing tidak valid.');
  return {materialPrices,finishingPrices};
}

export function quoteItem(product, item) {
  const qty = item.qty;
  if (!Number.isSafeInteger(qty) || qty < 1 || qty > 100000) invalid('Jumlah tidak valid.');
  if (product.id !== 'kartu-nama') {
    if (!positive(product.price)) invalid('Harga produk tidak valid.');
    const config = variantConfig(product);
    const specifications = {...item.specifications};
    specifications.paper ??= Object.keys(config.materialPrices)[0];
    specifications.finish ??= Object.keys(config.finishingPrices)[0];
    const material = config.materialPrices[specifications.paper];
    const finishing = config.finishingPrices[specifications.finish];
    if (!positive(material) || !(positive(finishing)||finishing===0)) invalid('Harga bahan atau finishing belum tersedia. Pilih opsi lain atau hubungi admin.');
    let areaMultiplier=1;
    if(product.id==='banner'&&product.pricingMode==='per-square-meter'){
      const match=String(specifications.size||'100 x 100 cm').match(/^([0-9.]+)\s*x\s*([0-9.]+)\s*cm$/i);
      if(!match||!match.slice(1).every(v=>Number(v)>0&&Number(v)<=10000))invalid('Ukuran banner tidak valid.');
      areaMultiplier=Math.max(1,Number(match[1])*Number(match[2])/10000);
    }
    if(product.sizeMultipliers){
      areaMultiplier=product.sizeMultipliers[specifications.size||'A4'];
      if(!positive(areaMultiplier))invalid('Ukuran produk tidak tersedia');
    }
    const baseUnit=product.quantityUnit||(product.packSize===1?'pcs':'paket');
    const orderUnit=item.orderUnit||baseUnit;
    const divisor=orderUnit==='pcs'&&baseUnit!=='pcs'?(product.packSize||100):orderUnit==='paket'&&baseUnit==='pcs'?0.01:1;
    const computedPrice = product.id==='banner'?Math.ceil(material*areaMultiplier+finishing):Math.ceil((material+finishing)*areaMultiplier);
    const unitPrice=Math.ceil(computedPrice/divisor);
    return { unitPrice, subtotal: unitPrice * qty, qty, specifications, orderUnit, quantityUnit: orderUnit, packSize: orderUnit==='paket'&&baseUnit==='pcs'?100:orderUnit==='pcs'?1:product.packSize||100 };
  }
  if (item.pricingVersion !== 2) invalid('Keranjang kartu nama lama harus dikonfigurasi ulang dalam pcs.');
  const config = cardConfig(product);
  const input = item.specifications || {};
  const size = input.size ?? '9 x 5.5 cm';
  if (!['9 x 5.5 cm', 'Custom'].includes(size)) invalid('Ukuran kartu tidak valid.');
  const orientation = input.orientation ?? 'horizontal';
  if (!['horizontal', 'vertical'].includes(orientation)) invalid('Orientasi kartu tidak valid.');
  const width = size === 'Custom' ? input.width : orientation === 'vertical' ? 5.5 : 9;
  const height = size === 'Custom' ? input.height : orientation === 'vertical' ? 9 : 5.5;
  if (![width, height].every(value => positive(value) && value >= 3 && value <= 20)) invalid('Dimensi kartu harus antara 3 dan 20 cm.');
  const paper = input.paper ?? 'Art Carton 260 gsm';
  const finish = input.finish ?? 'Tanpa laminasi';
  if (!Object.hasOwn(config.materialPrices, paper) || config.materialPrices[paper] === null || !Object.hasOwn(config.finishingPrices, finish) || config.finishingPrices[finish] === null) invalid('Bahan atau finishing belum memiliki tarif aktif.');
  const notes = item.notes ?? '';
  const customType = item.customType ?? input.customType ?? '';
  if (typeof notes !== 'string' || notes.length > 2000 || typeof customType !== 'string' || customType.length > 2000) invalid('Catatan atau jenis custom tidak valid.');
  const areaMultiplier = size === 'Custom' ? Math.max(1, width * height / config.customAreaBase) : 1;
  const unitPrice = Math.ceil(config.materialPrices[paper] * areaMultiplier + config.finishingPrices[finish]);
  const subtotal = unitPrice * qty;
  if (!Number.isSafeInteger(subtotal) || subtotal <= 0) invalid('Total tidak valid.');
  return { unitPrice, subtotal, qty, quantityUnit: 'pcs', packSize: 1, pricingMode: 'per-piece', pricingVersion: 2, areaMultiplier, notes, customType, specifications: { size, width, height, orientation, paper, finish } };
}
