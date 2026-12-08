import {cardConfig,variantConfig,quoteItem} from './pricing.js';
const escape=value=>String(value??'').replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;').replaceAll("'",'&#39;');
const money=value=>new Intl.NumberFormat('id-ID',{style:'currency',currency:'IDR',maximumFractionDigits:0}).format(value);
export function storeOrderTotals(items) {
 const total=items.reduce((sum,item)=>sum+Number(item.subtotal),0);
 if(!Number.isSafeInteger(total)||total<=0||total>9999999999)throw new Error('Total pesanan tidak valid.');
 const discount=total>500000?Math.floor(total*.1):0;
 return {total,discount,net:total-discount,dp:Math.ceil((total-discount)/2)};
}
export function quoteStoreCustomItem(item,product) {
 if(!product?.id||!product?.name)throw new Error('Pilih produk yang tersedia di katalog.');
 const name=String(product.name).trim(),qty=Number(item.qty),price=Number(item.unitPrice),unit=String(item.quantityUnit||'').trim();
 if(!name||name.length>100||!unit||unit.length>50||!Number.isInteger(qty)||qty<1||qty>100000||!Number.isSafeInteger(price)||price<1||price>9999999999||price*qty>9999999999)throw new Error('Isi nama, satuan, jumlah, dan harga produk custom dengan benar.');
 const specifications=Object.fromEntries(['size','paper','finish'].map(key=>[key,String(item.specifications?.[key]||'').trim()]));
 if(Object.values(specifications).some(value=>value.length>50))throw new Error('Spesifikasi produk custom maksimal 50 karakter.');
 return {productId:product.id,customProduct:true,productName:name,qty,quantityUnit:unit,unitPrice:price,subtotal:price*qty,specifications};
}
function makeDialog(title){
 const dialog=document.createElement('dialog');dialog.className='store-order-dialog';
 dialog.setAttribute('aria-label',title);dialog.innerHTML=`<header class="store-dialog-heading"><h2>${escape(title)}</h2><button type="button" class="btn btn-ghost" data-store-close>Tutup</button></header><div data-store-body></div>`;
 document.body.append(dialog);dialog.querySelector('[data-store-close]').onclick=()=>dialog.close();
 dialog.addEventListener('close',()=>dialog.remove(),{once:true});dialog.showModal();return dialog;
}
export const isCashGateway=g=>Boolean(g)&&(['cash','tunai'].includes(String(g.type||'').trim().toLowerCase()) || ['cash','cash di toko','tunai','pembayaran tunai'].includes(String(g.name||'').trim().toLowerCase()));
const cash=isCashGateway;
export function syncStoreReference(gateway,input,label) {
 const required=Boolean(gateway&&!cash(gateway));
 input.required=required;input.disabled=!required;
 if(!required)input.setCustomValidity('');
 label.hidden=!required;
 return required;
}
const usableGateways=gateways=>gateways.filter(g=>g.status==='Aktif'&&(cash(g)||String(g.code||'').trim()&&!['-'].includes(g.code)));
const option=(value,label)=>`<option value="${escape(value)}">${escape(label)}</option>`;
export function openStoreOrderForm({products,gateways,customers,api,onSaved}) {
 if(!products.length)throw new Error('Tambahkan produk aktif terlebih dahulu.');
 gateways=usableGateways(gateways);
 if(!gateways.length)throw new Error('Aktifkan metode pembayaran terlebih dahulu.');
 const dialog=makeDialog('Tambah Pesanan Toko');const body=dialog.querySelector('[data-store-body]');const requestId=crypto.randomUUID();let busy=false,uploaded=null;
 customers=customers.filter(c=>c.role==='customer'&&c.status!=='Nonaktif');
 body.innerHTML=`<form class="store-order-form"><p class="store-order-intro">Catat pembelian langsung di toko. Pelanggan tidak wajib memiliki akun.</p><div class="store-form-grid"><label>Akun Pelanggan (opsional)<select name="customerId">${option('','Pelanggan tanpa akun')}${customers.map(c=>option(c.id,c.name||c.full_name||c.email)).join('')}</select></label><label>Nama Pelanggan<input name="customerName" maxlength="100" required autocomplete="name"></label><label>Nomor Telepon<input name="phone" type="tel" maxlength="20"></label><label>Metode Pengambilan<select name="deliveryMethod">${option('Ambil di Toko','Ambil di Toko')}${option('Dikirim','Dikirim ke Alamat')}</select></label><label class="store-wide">Alamat Pengiriman<textarea name="address" maxlength="2000" rows="2"></textarea></label></div><section class="store-items-section"><header><h3>Produk yang Dibeli</h3><button type="button" class="btn btn-ghost" data-store-add>Tambah Produk</button></header><div data-store-items></div></section><div class="store-form-grid"><label>Pembayaran<select name="paymentKind">${option('dp','DP 50%')}${option('full','Lunas')}</select></label><label>Metode Pembayaran<select name="gatewayId">${gateways.map(g=>option(g.id,g.name)).join('')}</select></label><label class="store-wide" data-store-reference-field>Referensi Pembayaran (nontunai)<input name="reference" maxlength="255" placeholder="Nomor referensi transfer atau transaksi"></label><label>Status Pesanan<select name="fulfillment">${option('production','Proses produksi')}${option('complete','Sudah diserahkan di toko')}</select></label><label>File Desain (opsional)<input type="file" name="design" accept=".jpg,.jpeg,.png,.webp,.gif,.bmp,.tif,.tiff,.pdf,.cdr,.ai"></label><label class="store-wide">Catatan Pesanan<textarea name="notes" maxlength="2000" rows="2"></textarea></label></div><dl class="store-totals" data-store-totals></dl><label class="store-payment-confirm"><input type="checkbox" name="confirmed" required><span>Saya memastikan pembayaran di atas sudah diterima oleh toko.</span></label><p role="alert" data-store-error></p><footer><button type="submit" class="btn btn-blue">Simpan Pesanan Toko</button></footer></form>`;
 const form=body.querySelector('form'),list=form.querySelector('[data-store-items]'),error=form.querySelector('[data-store-error]');
 const rows=()=>[...list.querySelectorAll('[data-store-item]')];
 function itemFromRow(row){
  if(row.querySelector('[data-custom-mode]').value==='custom')return quoteStoreCustomItem({quantityUnit:row.querySelector('[data-custom-unit]').value,unitPrice:row.querySelector('[data-custom-price]').value,qty:row.querySelector('[data-qty]').value,specifications:Object.fromEntries(['size','paper','finish'].map(key=>[key,row.querySelector('[data-custom-'+key+']').value]))},products.find(p=>p.id===row.querySelector('[data-product]').value));
  const product=products.find(p=>p.id===row.querySelector('[data-product]').value);
  const item={productId:product.id,orderUnit:product.id==='kartu-nama'?'pcs':row.querySelector('[data-order-unit]').value,qty:Number(row.querySelector('[data-qty]').value),pricingVersion:2,specifications:{size:row.querySelector('[data-size]').value,paper:row.querySelector('[data-paper]').value,finish:row.querySelector('[data-finish]').value,orientation:row.querySelector('[data-orientation]').value}};
  return {...item,...quoteItem(product,item)};
 }
 function configure(row){
  const custom=row.querySelector('[data-custom-mode]').value==='custom';
  row.querySelectorAll('[data-custom-field],[data-catalog-field]').forEach(label=>{const enabled=label.hasAttribute('data-custom-field')?custom:!custom;label.hidden=!enabled;label.querySelectorAll('input,select').forEach(input=>input.disabled=!enabled);});
  row.querySelector('[data-quantity-label]').textContent='Jumlah';
  row.querySelector('[data-card-box]').hidden=custom||row.querySelector('[data-product]').value!=='kartu-nama';
  const chosen=products.find(p=>p.id===row.querySelector('[data-product]').value);
  row.querySelector('[data-order-unit-field]').hidden=custom||['kartu-nama','banner'].includes(chosen.id);
  row.querySelector('[data-order-unit]').disabled=custom||['kartu-nama','banner'].includes(chosen.id);
  row.querySelector('[data-order-unit]').value=chosen.quantityUnit==='pcs'||chosen.packSize===1?'pcs':'paket';
  if(custom)return;

  const product=products.find(p=>p.id===row.querySelector('[data-product]').value),config=product.id==='kartu-nama'?cardConfig(product):variantConfig(product);
  row.querySelector('[data-paper]').innerHTML=Object.entries(config.materialPrices).filter(([,v])=>Number(v)>0).map(([name])=>option(name,name)).join('');
  row.querySelector('[data-finish]').innerHTML=Object.entries(config.finishingPrices).filter(([,v])=>v!==null&&Number(v)>=0).map(([name])=>option(name,name)).join('');
  const sizes=product.id==='kartu-nama'?['9 x 5.5 cm']:product.specificationOptions?.size?.length?product.specificationOptions.size:product.id==='banner'?['100 x 100 cm']:['A4','A3'];
  row.querySelector('[data-size]').innerHTML=sizes.map(name=>option(name,name)).join('');
  row.querySelector('[data-quantity-label]').textContent=product.id==='kartu-nama'||product.quantityUnit==='pcs'?'Jumlah (pcs)':'Jumlah Paket';
 }
 function update(){
  syncStoreReference(gateways.find(g=>g.id===form.elements.gatewayId.value),form.elements.reference,form.querySelector('[data-store-reference-field]'));
  try{
   const items=rows().map(row=>{const item=itemFromRow(row);row.querySelector('[data-quantity-label]').textContent='Jumlah ('+(item.quantityUnit||'pcs')+')';row.querySelector('[data-line-total]').textContent=money(item.subtotal);return item;});
   const totals=storeOrderTotals(items),payment=form.elements.paymentKind.value==='full'?totals.net:totals.dp;
   form.querySelector('[data-store-totals]').innerHTML=`<dt>Total Harga</dt><dd>${money(totals.total)}</dd><dt>Diskon 10%</dt><dd>${money(totals.discount)}</dd><dt>Total Akhir</dt><dd>${money(totals.net)}</dd><dt>Pembayaran Diterima</dt><dd>${money(payment)}</dd><dt>Sisa Pembayaran</dt><dd>${money(totals.net-payment)}</dd>`;
   form.elements.address.required=form.elements.deliveryMethod.value==='Dikirim';form.elements.phone.required=form.elements.address.required;
   if(form.elements.fulfillment.value==='complete'&&(form.elements.paymentKind.value!=='full'||form.elements.deliveryMethod.value!=='Ambil di Toko'))form.elements.fulfillment.value='production';
   form.elements.fulfillment.querySelector('option[value="complete"]').disabled=form.elements.paymentKind.value!=='full'||form.elements.deliveryMethod.value!=='Ambil di Toko';
   error.textContent='';return items;
  }catch(e){error.textContent=e.message;return null;}
 }
 function add(){
  if(rows().length>=50)return;
  const row=document.createElement('article');row.dataset.storeItem='';row.className='store-order-item';
  row.innerHTML=`<div class="store-item-fields"><label>Produk<select data-product>${products.map(p=>option(p.id,p.name)).join('')}</select></label><label>Spesifikasi Pesanan<select data-custom-mode>${option('catalog','Sesuai Katalog')}${option('custom','Custom')}</select></label><label data-catalog-field>Ukuran<select data-size></select></label><label data-catalog-field>Bahan<select data-paper></select></label><label data-catalog-field>Finishing<select data-finish></select></label><label data-order-unit-field>Satuan Pesanan<select data-order-unit><option value="pcs">pcs</option><option value="paket">Paket (100 pcs)</option></select></label><input type="hidden" data-orientation value="horizontal"><label data-custom-field>Ukuran<input data-custom-size maxlength="50"></label><label data-custom-field>Bahan<input data-custom-paper maxlength="50"></label><label data-custom-field>Finishing<input data-custom-finish maxlength="50"></label><label data-custom-field>Satuan<input data-custom-unit maxlength="50" value="pcs" required></label><label data-custom-field>Harga Satuan (Rp)<input data-custom-price type="number" min="1" max="9999999999" step="1" required></label><label data-card-box hidden>Jumlah Box (1 box = 100 pcs)<input data-box-qty type="number" min="1" max="1000" step="1" placeholder="Jumlah box"></label><label><span data-quantity-label>Jumlah</span><input type="number" data-qty min="1" max="100000" step="1" value="1" required></label></div><div class="store-item-footer"><strong data-line-total></strong><button type="button" class="btn btn-ghost" data-store-remove>Hapus</button></div>`;
  list.append(row);configure(row);update();
 }
 form.querySelector('[data-store-add]').onclick=add;
 list.addEventListener('click',event=>{if(event.target.closest('[data-store-remove]')&&rows().length>1){event.target.closest('[data-store-item]').remove();update();}});
 form.addEventListener('change',event=>{
  if(event.target.matches('[data-product],[data-custom-mode]'))configure(event.target.closest('[data-store-item]'));
  if(event.target.name==='customerId'){const customer=customers.find(c=>c.id===event.target.value);if(customer){form.elements.customerName.value=customer.name||customer.full_name||'';form.elements.phone.value=customer.phone||'';}}
  if(event.target.name==='design')uploaded=null;update();
 });
 form.addEventListener('input',event=>{if(event.target.matches('[data-box-qty]')){const n=Number(event.target.value);if(Number.isInteger(n)&&n>0&&n<=1000)event.target.closest('[data-store-item]').querySelector('[data-qty]').value=n*100;}update();});
 form.onsubmit=async event=>{
  event.preventDefault();if(busy)return;const items=update();if(!items||!form.reportValidity())return;
  const selected=gateways.find(g=>g.id===form.elements.gatewayId.value);
  const values=Object.fromEntries(new FormData(form));delete values.design;
  const selectedFile=form.elements.design.files[0];
  if(cash(selected)&&form.elements.deliveryMethod.value==='Dikirim'){error.textContent='Cash hanya tersedia untuk ambil di toko';return;}
  busy=true;const submit=form.querySelector('[type=submit]');
  const controlStates=[...form.querySelectorAll('input,select,textarea,button')].map(node=>[node,node.disabled]);controlStates.forEach(([node])=>node.disabled=true);
  dialog.querySelector('[data-store-close]').disabled=true;
  const preventCancel=event=>event.preventDefault();dialog.addEventListener('cancel',preventCancel);
  try{
   const file=selectedFile;
   if(file&&!uploaded){if(file.size>10485760)throw new Error('Ukuran berkas maksimal 10 MB.');const data=await new Promise((resolve,reject)=>{const reader=new FileReader();reader.onload=()=>resolve(reader.result);reader.onerror=reject;reader.readAsDataURL(file);});uploaded=await api('/api/uploads',{method:'POST',body:{name:file.name,data}});}
   const result=await api('/api/admin/store-orders',{method:'POST',body:{requestId,order:{...values,confirmed:values.confirmed==='on',items,fileId:uploaded?.id||null}}});
   await onSaved(result);dialog.close();
  }catch(e){error.textContent=e.message;}finally{busy=false;controlStates.forEach(([node,disabled])=>node.disabled=disabled);dialog.querySelector('[data-store-close]').disabled=false;dialog.removeEventListener('cancel',preventCancel);}
 };
 add();form.elements.customerName.focus();return dialog;
}
export function openStoreOrderManager({order,gateways,api,onSaved}){
 const dialog=makeDialog('Pesanan Toko');gateways=usableGateways(gateways);
 const body=dialog.querySelector('[data-store-body]'),remaining=Math.max(0,Number(order.afterDiscount)-Number(order.paidAmount));
 body.innerHTML=`<div class="store-order-management"><strong>${escape(order.id)}</strong><p>${escape(order.customerName)} · ${escape(order.status)}</p><p>${escape(order.paymentStatus)}</p><p style="white-space:pre-wrap">Catatan Pesanan: ${escape(order.notes||order.catatan||'Tidak ada catatan')}</p><div class="store-managed-items">${order.items.map(item=>`<p><strong>${escape(item.productName||item.productId)}</strong> · ${escape(item.qty)} ${escape(item.quantityUnit||'paket')}<br><small>${escape(item.specifications?.size||'')} / ${escape(item.specifications?.paper||'')} / ${escape(item.specifications?.finish||'')}</small></p>`).join('')}</div><dl class="store-totals"><dt>Total Akhir</dt><dd>${money(order.afterDiscount)}</dd><dt>Sudah Dibayar</dt><dd>${money(order.paidAmount)}</dd><dt>Sisa Pembayaran</dt><dd>${money(remaining)}</dd></dl><label>Metode Pembayaran<select data-store-gateway>${gateways.map(g=>`<option value="${escape(g.id)}" ${g.id===order.storeGatewayId?'selected':''}>${escape(g.name)}</option>`).join('')}</select></label><label data-store-reference-field>Referensi Pembayaran (nontunai)<input maxlength="255" data-store-reference></label><label class="store-payment-confirm"><input type="checkbox" data-store-confirm><span>Saya memastikan pembayaran diterima atau barang sudah selesai/diserahkan sesuai tindakan yang dipilih.</span></label><div class="store-management-actions">${!['Selesai','Dibatalkan'].includes(order.status)?`${remaining>0?'<button type="button" class="btn btn-blue" data-store-action="payment">Catat Pelunasan</button>':''}${order.status==='Sedang Diproses'&&!order.productionCompletedAt?'<button type="button" class="btn btn-blue" data-store-action="produced">Produksi Selesai</button>':''}${remaining===0&&['Siap Diambil','Dikirim','Diterima'].includes(order.status)?'<button type="button" class="btn btn-blue" data-store-action="complete">Pesanan Diterima / Selesai</button>':''}`:''}</div><p data-store-error role="alert"></p></div>`;
 const error=body.querySelector('[data-store-error]');let busy=false;const requests={};
 const referenceInput=body.querySelector('[data-store-reference]'),referenceField=body.querySelector('[data-store-reference-field]');
 const syncReference=()=>syncStoreReference(gateways.find(g=>g.id===body.querySelector('[data-store-gateway]').value),referenceInput,referenceField);
 body.querySelector('[data-store-gateway]').addEventListener('change',syncReference);syncReference();
 body.addEventListener('click',async event=>{
  const button=event.target.closest('[data-store-action]');if(!button||busy)return;
  if(!body.querySelector('[data-store-confirm]').checked){error.textContent='Konfirmasi tindakan wajib dicentang.';return;}
  const action=button.dataset.storeAction;
  if(action==='payment'&&syncReference()&&!referenceInput.reportValidity())return;
  const requestId=requests[action]||(requests[action]=crypto.randomUUID());busy=true;button.disabled=true;dialog.querySelector('[data-store-close]').disabled=true;
  const preventCancel=event=>event.preventDefault();dialog.addEventListener('cancel',preventCancel);
  try{const result=await api('/api/admin/store-orders/update',{method:'POST',body:{orderId:order.id,version:order.version,requestId,action,gatewayId:action==='payment'?body.querySelector('[data-store-gateway]').value:null,reference:action==='payment'&&!referenceInput.disabled?referenceInput.value:null}});await onSaved(result);dialog.close();}catch(e){error.textContent=e.message;}finally{busy=false;button.disabled=false;dialog.querySelector('[data-store-close]').disabled=false;dialog.removeEventListener('cancel',preventCancel);}
 });
 return dialog;
}
