import { createSupabaseApi } from './supabase-api.js';
const supabaseApi = createSupabaseApi();
const api = typeof supabaseApi === 'function' ? supabaseApi : supabaseApi.api;
const cache = new Map();
const dirty = new Map();
let revision = 0;
let pending = Promise.resolve();
let saveError = null;
const showError = (message) => {
  if (window.SoloFeedback) return window.SoloFeedback(new Error(message));
  let banner = document.querySelector('#systemError');
  if (!banner) {
    banner = document.createElement('div');
    banner.id = 'systemError';
    banner.setAttribute('role', 'alert');
    Object.assign(banner.style, { position: 'fixed', bottom: '16px', left: '16px', right: '16px', zIndex: '99999', background: '#fff1f2', color: '#991b1b', padding: '16px', border: '1px solid #fecdd3', borderRadius: '6px' });
    document.body.append(banner);
  }
  banner.textContent = message;
};
window.SoloRuntime = {
  backend: 'supabase',
  user: null,
  api,
  read: (key, fallback) => cache.has(key) ? structuredClone(cache.get(key)) : fallback,
  write(key, value) {
    const version = ++revision;
    dirty.set(key, version);
    cache.set(key, structuredClone(value));
    pending = pending.then(async () => {
      const result = await api('/api/state', { method: 'PUT', body: { key, value } });
      if (dirty.get(key) === version) dirty.delete(key);
      if (result.state) Object.entries(result.state).forEach(([k, v]) => { if (!dirty.has(k)) cache.set(k, v); });
      else if (Object.hasOwn(result, 'value') && !dirty.has(key)) cache.set(key, result.value);
    }).catch(async (error) => {
      saveError = error;
      if (dirty.get(key) === version) dirty.delete(key);
      showError(`Perubahan belum tersimpan: ${error.message}`);
      await window.SoloRuntime.refresh().catch(() => {});
    });
    return pending;
  },
  async flush() {
    await pending;
    if (saveError) { const error = saveError; saveError = null; throw error; }
  },
  async refresh() {
    const result = await api('/api/state');
    Object.entries(result.state || {}).forEach(([key, value]) => { if (!dirty.has(key)) cache.set(key, value); });
  },
};
window.SoloRuntime.ready = (async () => {
  try {
    const { user } = await api('/api/auth/me');
    window.SoloRuntime.user = user;
  } catch (error) {
    window.SoloRuntime.setupError = error;
  }
  try { await window.SoloRuntime.refresh(); }
  catch (error) {
    window.SoloRuntime.setupError = error;
    try {
      const { products } = await api('/api/catalog');
      if (products) cache.set('solo_percetakan_products', products);
    } catch { /* Keep the original database error visible. */ }
  }
})();
try {
  await window.SoloRuntime.ready;
  const segment = location.pathname.replace(/\/+$/, '').split('/').pop() || 'index';
  const page = segment.endsWith('.html') ? segment : `${segment}.html`;
  const setupError = window.SoloRuntime.setupError;
  if (setupError) {
    showError(setupError.message);
    if (['dashboard.html', 'admin.html'].includes(page)) {
      if (!window.SoloRuntime.user) location.replace('login.html');
      throw setupError;
    }
  }
  const modules = { 'index.html': 'app.js', 'login.html': 'auth.js', 'register.html': 'auth.js', 'reset-password.html': 'reset-password.js', 'dashboard.html': 'dashboard.js', 'admin.html': 'admin.js' };
  if (modules[page]) {
    const version=new URL(import.meta.url).searchParams.get('v')||'reports-20261208';
    await import(`./${modules[page]}?v=${encodeURIComponent(version)}`);
  }

  const menuToggle=document.querySelector('#adminMenuToggle');
  if(menuToggle){
   const sidebar=document.querySelector('.admin-sidebar');
   const backdrop=document.createElement('button');backdrop.className='admin-nav-backdrop';backdrop.setAttribute('aria-label','Tutup menu');document.body.append(backdrop);
   const mobile=()=>matchMedia('(max-width:900px)').matches;
   const setOpen=open=>{document.body.classList.toggle('admin-nav-open',open);document.body.classList.toggle('admin-nav-closed',!open);sidebar.classList.toggle('menu-open',open);menuToggle.setAttribute('aria-expanded',String(open));menuToggle.setAttribute('aria-label',open?'Tutup menu admin':'Buka menu admin');};
   const railToggle=document.createElement('button');railToggle.type='button';railToggle.className='icon-button admin-rail-toggle';railToggle.setAttribute('aria-label','Buka menu admin');railToggle.innerHTML='<svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true"><path d="M4 6h16M4 12h16M4 18h16"/></svg>';sidebar.prepend(railToggle);railToggle.onclick=()=>setOpen(true);
   sidebar.querySelectorAll('.admin-nav button').forEach(button=>{button.title=button.textContent.trim();button.setAttribute('aria-label',button.textContent.trim());});
   setOpen(!mobile());menuToggle.onclick=()=>setOpen(menuToggle.getAttribute('aria-expanded')!=='true');
   document.querySelector('#adminMenuClose')?.addEventListener('click',()=>setOpen(false));backdrop.onclick=()=>setOpen(false);
   document.addEventListener('keydown',event=>{if(event.key==='Escape')setOpen(false);});
   document.querySelectorAll('.admin-nav button').forEach(button=>button.addEventListener('click',()=>{if(mobile())setOpen(false);}));
  }

} catch (error) {
  showError(`Koneksi Supabase belum siap: ${error.message}`);
}
