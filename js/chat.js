const escape = value => String(value ?? '').replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;');
export function chatMessages(messages, customerId, userId) {
  let day = '';
  return messages.filter(message => message.customer_id === customerId).sort((a,b) => a.created_at.localeCompare(b.created_at)).map(message => {
    const date = new Date(message.created_at);
    const label = date.toLocaleDateString('id-ID', { day: 'numeric', month: 'long', year: 'numeric' });
    const separator = label !== day ? `<div class="chat-day"><span>${escape(label)}</span></div>` : '';
    day = label;
    return `${separator}<article class="support-message ${message.sender_id === userId ? 'mine' : ''}"><span class="chat-sender">${message.sender_id === userId ? 'Anda' : message.sender_id === message.customer_id ? 'Pelanggan' : 'Admin'}</span><p>${escape(message.body)}</p><time datetime="${escape(message.created_at)}">${escape(date.toLocaleTimeString('id-ID', { hour: '2-digit', minute: '2-digit' }))}</time></article>`;
  }).join('');
}

export function chatParticipants(messages, customers) {
  return [...new Map([
    ...messages.map(message => [message.customer_id, message.customer?.full_name || 'Pelanggan']),
    ...customers.filter(customer => customer.id && (!customer.status || customer.status.toLowerCase() === 'aktif'))
      .map(customer => [customer.id, customer.full_name || customer.name || customer.email || 'Pelanggan'])
  ]).entries()];
}

export async function mountChat(host, { api, user, admin = false, customers = [] }) {
  let selected = admin ? '' : user.id;
  let messages = [];
  let busy = false;
  let loading = false;
  let reloadRequested = false;
  let available = false;
  let signature = '';
  host.classList.add('support-chat', 'chat-room');
  host.innerHTML = `<header class="chat-room-header"><div class="chat-room-avatar" aria-hidden="true">${admin ? 'P' : 'SP'}</div><div class="chat-room-identity"><h2>${admin ? 'Chat Pelanggan' : 'Admin Solo Percetakan'}</h2><span data-chat-connection>Menghubungkan…</span></div><button type="button" class="chat-refresh-button" data-chat-refresh aria-label="Muat ulang pesan" title="Muat ulang pesan">&#8635;</button></header>${admin ? '<div class="chat-conversation-picker"><label for="chatPerson">Percakapan Pelanggan</label><select id="chatPerson" data-chat-person><option value="">Pilih pelanggan</option></select></div>' : ''}<div class="support-chat-messages" role="log" aria-label="Percakapan" aria-live="polite"></div><form class="chat-composer"><label class="chat-compose-label" for="chatMessage">Pesan</label><textarea id="chatMessage" name="message" rows="1" maxlength="2000" required placeholder="Tulis pesan…" disabled></textarea><button class="chat-send-button" type="submit" aria-label="Kirim pesan" title="Kirim pesan" disabled>&#10148;</button></form><p data-chat-status role="status"></p>`;
  const panel = document.createElement('div');
  panel.className = 'chat-main-panel';
  while (host.firstChild) panel.append(host.firstChild);
  host.append(panel);
  if (admin) {
    host.classList.add('chat-with-sidebar');
    const sidebar = document.createElement('aside');
    sidebar.className = 'chat-sidebar';
    sidebar.innerHTML = '<h3>Percakapan</h3><label class="chat-search-label">Cari pelanggan<input type="search" placeholder="Cari nama pelanggan" data-chat-search></label><div data-chat-contacts class="chat-contacts"></div>';
    host.prepend(sidebar);
    host.querySelector('.chat-conversation-picker').hidden = true;
  }
  const form = host.querySelector('form');
  const input = form.elements.message;
  const send = form.querySelector('button');
  const log = host.querySelector('[role="log"]');
  const status = host.querySelector('[data-chat-status]');
  const connection = host.querySelector('[data-chat-connection]');
  const picker = host.querySelector('[data-chat-person]');
  const contacts = host.querySelector('[data-chat-contacts]');
  const search = host.querySelector('[data-chat-search]');
  function paintContacts() {
    if (!contacts) return;
    const people = chatParticipants(messages, customers);
    const query = search.value.trim().toLowerCase();
    contacts.innerHTML = people.filter(([,name]) => name.toLowerCase().includes(query)).map(([id,name]) => {
      const latest = messages.filter(message => message.customer_id === id).sort((a,b) => b.created_at.localeCompare(a.created_at))[0];
      return `<button type="button" class="chat-contact ${id === selected ? 'is-selected' : ''}" data-customer="${escape(id)}" aria-pressed="${id === selected}"><span class="chat-contact-avatar">${escape(name.slice(0,1).toUpperCase())}</span><span class="chat-contact-copy"><strong>${escape(name)}</strong><small>${escape(latest?.body || 'Mulai percakapan baru')}</small></span></button>`;
    }).join('') || '<p class="chat-no-contacts">Pelanggan tidak ditemukan.</p>';
    host.querySelector('.chat-room-identity h2').textContent = people.find(([id]) => id === selected)?.[1] || 'Chat Pelanggan';
  }
  const updateSend = () => { send.disabled = busy || !available || !selected || !input.value.trim(); input.disabled = !available || !selected || busy; };
  function paint(force = false) {
    const filtered = messages.filter(message => message.customer_id === selected);
    const nextSignature = JSON.stringify([selected, ...filtered.map(message => [message.id, message.body])]);
    if (!force && signature === nextSignature) return;
    const nearBottom = log.scrollHeight - log.scrollTop - log.clientHeight < 80;
    signature = nextSignature;
    log.innerHTML = chatMessages(messages, selected, user.id) || `<div class="chat-empty"><div class="chat-empty-avatar" aria-hidden="true">${admin ? 'P' : 'SP'}</div><strong>${admin && !selected ? 'Pilih percakapan pelanggan' : 'Mulai percakapan'}</strong><p>${admin ? 'Pesan pelanggan akan ditampilkan di sini.' : 'Ada pertanyaan tentang pesanan? Kirim pesan ke admin.'}</p></div>`;
    if (force || nearBottom) log.scrollTop = log.scrollHeight;
  }
  async function load() {
    if (!host.isConnected) return;
    if (loading) { reloadRequested = true; return; }
    loading = true;
    try {
      const result = await api('/api/chat');
      if (!Array.isArray(result)) throw new Error('Respons percakapan tidak valid.');
      if (!host.isConnected) return;
      messages = result; available = true;
      connection.textContent = 'Pesan diperbarui otomatis'; status.textContent = '';
      if (picker) {
        const people = chatParticipants(messages, customers);
        picker.innerHTML = `<option value="">Pilih pelanggan</option>${people.map(([id,name]) => `<option value="${escape(id)}">${escape(name)} · ${escape(id.slice(0,8))}</option>`).join('')}`;
        picker.value = selected;
      }
      paint();
      paintContacts();
    } catch (error) {
      if (!host.isConnected) return;
      available = false; connection.textContent = 'Koneksi terputus';
      status.textContent = `Pesan belum dapat dimuat. ${error.message}`;
    } finally {
      loading = false;
      if (host.isConnected) {
        updateSend();
        if (reloadRequested) { reloadRequested = false; void load(); }
      }
    }
  }
  picker?.addEventListener('change', () => { selected = picker.value; input.value = '';  paint(true); updateSend(); });
  search?.addEventListener('input', paintContacts);
  contacts?.addEventListener('click', event => {
    const button = event.target.closest('[data-customer]');
    if (!button || busy) return;
    selected = button.dataset.customer;
    picker.value = selected;
    input.value = ''; input.style.height = '';
    
    paint(true); paintContacts(); updateSend();
    input.focus({ preventScroll: true });
  });
  input.addEventListener('input', () => {
    
    input.style.height = 'auto'; input.style.height = `${Math.min(120, input.scrollHeight)}px`; updateSend();
  });
  input.addEventListener('keydown', event => { if (event.key === 'Enter' && !event.shiftKey && !event.isComposing && !send.disabled) { event.preventDefault(); form.requestSubmit(); } });
  form.onsubmit = async event => {
    event.preventDefault();
    const body = input.value.trim();
    if (busy || !available || !selected || !body) return;
    busy = true; updateSend(); status.textContent = 'Mengirim pesan…';
    try {
      await api('/api/chat', { method: 'POST', body: { customerId: selected, message: body } });
      input.value = ''; input.style.height = ''; 
      status.textContent = 'Pesan tersimpan.';
      await load(); paint(true);
    } catch (error) { status.textContent = `Pesan belum terkirim. ${error.message}`; }
    finally { busy = false; if (host.isConnected) { updateSend(); input.focus({ preventScroll: true }); } }
  };
  host.querySelector('[data-chat-refresh]').onclick = load;
  paint(true);
  await load();
  const timer = setInterval(() => { if (!host.isConnected) clearInterval(timer); else if (!document.hidden) void load(); }, 8000);
}
