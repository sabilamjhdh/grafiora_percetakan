import { SUPABASE_URL, SUPABASE_ANON_KEY } from './supabase-config.js';
export function visitorId(storage = localStorage, uuid = () => crypto.randomUUID()) {
 const key = 'solo-visitor-id';
 try { const saved=storage.getItem(key); if (/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(saved||'')) return saved; } catch {}
 const value=uuid();
 try {storage.setItem(key,value);} catch {}
 return value;
}
export function validVisitorCounts(value) {
 return value && ['today','week','month','year','total'].every(key=>Number.isSafeInteger(value[key]) && value[key]>=0);
}
async function loadVisitorStatistics() {
 const status=document.querySelector('[data-visitor-status]');
 try {
  const response=await fetch(SUPABASE_URL.replace(/\/$/,'')+'/rest/v1/rpc/solo_visitor_statistics',{
   method:'POST',signal:AbortSignal.timeout(10000),headers:{apikey:SUPABASE_ANON_KEY,'Content-Type':'application/json'},
   body:JSON.stringify({p_visitor_id:visitorId()})
  });
  const result=await response.json();
  if(!response.ok || !validVisitorCounts(result)) throw new Error('Visitor statistics unavailable');
  const locale=document.documentElement.lang==='en'?'en-GB':'id-ID';
  document.querySelectorAll('[data-visitor-count]').forEach(node=>{node.textContent=new Intl.NumberFormat(locale).format(result[node.dataset.visitorCount]);});
  if(status) status.textContent='';
 } catch {
  if(status) status.textContent='Statistik pengunjung belum tersedia. Silakan coba lagi nanti.';
 }
}
if(typeof document!=='undefined') void loadVisitorStatistics();
