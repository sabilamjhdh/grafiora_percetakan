const escape=value=>String(value??'').replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;').replaceAll("'",'&#039;');
export function addressBook(metadata={}) {
  if(Array.isArray(metadata.preferences?.addressBook))return metadata.preferences.addressBook.filter(entry=>entry?.id&&typeof entry.address==='string');
  return metadata.address?[{id:'legacy-address',label:'Rumah',name:metadata.full_name||'',phone:metadata.phone||'',address:metadata.address,region:'Jakarta Timur'}]:[];
}
export function selectedAddress(metadata={}) {
  const entries=addressBook(metadata);return entries.find(entry=>entry.id===metadata.preferences?.defaultAddressId)||entries[0]||null;
}
export function addressProfilePatch(metadata,entries,selectedId) {
  const selected=entries.find(entry=>entry.id===selectedId)||entries[0]||null;
  return {address:selected?.address||'',preferences:{...metadata.preferences,addressBook:entries,defaultAddressId:selected?.id||null}};
}
export function renderAddressBook(metadata,mode='profile',checkoutId) {
  const entries=addressBook(metadata),selected=mode==='checkout'&&checkoutId?checkoutId:selectedAddress(metadata)?.id;
  return `<section class="profile-card address-profile-card" data-address-book><header class="address-book-heading"><div><h2>Alamat Saya</h2><p>Pilih alamat yang ingin digunakan untuk pengiriman.</p></div><button class="btn btn-primary" type="button" data-action="address-add" data-address-mode="${mode}">+ Tambah Alamat</button></header><div class="address-book-list">${entries.map(entry=>`<article class="address-book-item ${entry.id===selected?'selected':''}"><div class="saved-address-top"><strong>${escape(entry.label||'Alamat Pengiriman')}</strong>${entry.id===selected?'<span>Dipilih</span>':''}</div><p class="saved-address-recipient">${escape(entry.name)}<span> · ${escape(entry.phone)}</span></p><p class="saved-address-text">${escape(entry.address)}</p><p class="address-book-region">${escape(entry.region||'')}</p><div class="address-book-actions"><button type="button" class="btn ${entry.id===selected?'btn-blue':'btn-ghost'}" data-action="address-select" data-address-id="${escape(entry.id)}" data-address-mode="${mode}" ${entry.id===selected&&mode==='profile'?'disabled':''}>${entry.id===selected?'Alamat Dipilih':'Gunakan Alamat'}</button><button type="button" class="text-button" data-action="address-edit" data-address-id="${escape(entry.id)}" data-address-mode="${mode}">Edit</button><button type="button" class="text-button address-delete" data-action="address-delete" data-address-id="${escape(entry.id)}" data-address-mode="${mode}">Hapus</button></div></article>`).join('')||'<div class="address-book-empty"><h3>Belum ada alamat tersimpan</h3><p>Tambahkan alamat rumah, kantor, atau tujuan pengiriman lainnya.</p></div>'}</div></section>`;
}
