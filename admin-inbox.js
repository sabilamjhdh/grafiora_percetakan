const escape = value => String(value ?? '').replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;');
export function adminInboxItems(orders, messages, now = Date.now()) {
 const items=[];
 for(const order of orders){
  if(order.status==='Menunggu Konfirmasi') items.push({id:`order:${order.id}`,title:'Pesanan baru',text:`${order.customerName || 'Pelanggan'} · ${order.id}`,date:order.createdAt || order.date,view:'orders',orderId:order.id});
  if(['Menunggu Verifikasi DP','Menunggu Verifikasi Pelunasan'].includes(order.paymentStatus)){
   const dp=order.paymentStatus==='Menunggu Verifikasi DP';
   items.push({id:`payment:${order.id}:${dp?'dp':'settlement'}:${order.paymentEvidenceId || order.paymentProof || ''}`,title:dp?'Bukti DP masuk':'Bukti pelunasan masuk',text:`${order.customerName || 'Pelanggan'} · ${order.id}`,date:order.createdAt || order.date,view:'payments',orderId:order.id});
  }
 }
 for(const message of messages){
  if(message.sender_id!==message.customer_id || Date.parse(message.created_at)<now-14*86400000)continue;
  items.push({id:`chat:${message.id}`,title:'Pesan dari pelanggan',text:`${message.customer?.full_name || 'Pelanggan'}: ${message.body || ''}`,date:message.created_at,view:'chat'});
 }
 return items.sort((a,b)=>(Date.parse(b.date)||0)-(Date.parse(a.date)||0));
}
export function mountAdminInbox({host,api,user,getOrders,navigate}) {
 const key=`solo_admin_inbox_read:${user.id}`;
 let read;try{read=new Set(JSON.parse(localStorage.getItem(key)||'[]'));}catch{read=new Set();}
 let items=[],messages=[],busy=false,error='';
 host.innerHTML='<button type="button" class="admin-inbox-bell" aria-label="Notifikasi masuk" aria-expanded="false" aria-controls="adminInboxPanel"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" aria-hidden="true"><path d="M18 8a6 6 0 0 0-12 0c0 7-3 7-3 9h18c0-2-3-2-3-9M10 21h4"/></svg><span data-inbox-count hidden></span></button><section id="adminInboxPanel" class="admin-inbox-panel" aria-label="Notifikasi masuk dari pelanggan" hidden><header><strong>Notifikasi Masuk</strong><button type="button" data-inbox-all>Tandai dibaca</button></header><div data-inbox-list></div></section>';
 const bell=host.querySelector('.admin-inbox-bell'),panel=host.querySelector('#adminInboxPanel'),list=host.querySelector('[data-inbox-list]'),badge=host.querySelector('[data-inbox-count]');
 const save=()=>{try{localStorage.setItem(key,JSON.stringify([...read].slice(-2000)));}catch{}};
 const paint=()=>{
  items=adminInboxItems(getOrders(),messages);
  const count=items.filter(item=>!read.has(item.id)).length;
  badge.hidden=!count;badge.textContent=count>99?'99+':String(count);bell.classList.toggle('has-incoming',count>0);bell.setAttribute('aria-label',`Notifikasi masuk, ${count} belum dibaca`);
  list.innerHTML=(error?`<p class="admin-inbox-empty" role="status">${escape(error)}</p>`:'')+(items.length?items.slice(0,60).map((item,index)=>`<button type="button" data-inbox-item="${index}" class="admin-inbox-item ${read.has(item.id)?'read':'unread'}"><strong>${escape(item.title)}</strong><span>${escape(item.text)}</span></button>`).join(''):'<p class="admin-inbox-empty">Belum ada aktivitas pelanggan yang perlu ditindaklanjuti.</p>');
 };
 const close=()=>{panel.hidden=true;bell.setAttribute('aria-expanded','false');};
 bell.onclick=()=>{panel.hidden=!panel.hidden;bell.setAttribute('aria-expanded',String(!panel.hidden));if(!panel.hidden)void refresh();};
 host.querySelector('[data-inbox-all]').onclick=()=>{items.forEach(item=>read.add(item.id));save();paint();};
 list.onclick=event=>{const button=event.target.closest('[data-inbox-item]');if(!button)return;const item=items[Number(button.dataset.inboxItem)];if(!item)return;read.add(item.id);save();paint();close();navigate(item);};
 document.addEventListener('click',event=>{if(!host.contains(event.target))close();});
 host.addEventListener('keydown',event=>{if(event.key==='Escape'){close();bell.focus();}});
 async function refresh(){if(busy)return;busy=true;try{messages=await api('/api/chat');error='';}catch{error='Pesan chat belum dapat dimuat. Silakan coba lagi.';}finally{busy=false;paint();}}
 paint();void refresh();return {refresh,paint};
}
