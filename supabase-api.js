import { SUPABASE_URL, SUPABASE_ANON_KEY } from './supabase-config.js';

export const SESSION_KEY = 'solo_supabase_session';

export function createSupabaseApi({ fetchImpl = fetch, storage = localStorage,
  location = globalThis.location, history = globalThis.history } = {}) {
  const base = SUPABASE_URL.replace(/\/$/, '');
  let refreshFlight = null;
  let recoveryFlight = null;
  const recoveryParams = new URLSearchParams((location?.hash || '').replace(/^#/, ''));
  let recoveryPending = recoveryParams.get('type') === 'recovery';
  const failure = (message, status = 400) => Object.assign(new Error(message), { status });
  const readSession = () => {
    const raw = storage.getItem(SESSION_KEY);
    if (!raw) return null;
    try {
      const value = JSON.parse(raw);
      if (!value.access_token || !value.refresh_token) throw new Error();
      return value;
    } catch { throw failure('Sesi Supabase rusak. Silakan keluar lalu login kembali.'); }
  };
  const saveSession = (value) => {
    if (!value?.access_token || !value.refresh_token) throw failure('Supabase tidak mengembalikan sesi lengkap.');
    const session = { access_token: value.access_token, refresh_token: value.refresh_token,
      expires_at: value.expires_at || Math.floor(Date.now() / 1000) + (value.expires_in || 3600) };
    storage.setItem(SESSION_KEY, JSON.stringify(session));
    return session;
  };
  async function request(path, { method = 'GET', body, token, headers = {}, raw = false } = {}) {
    let response;
    try {
      response = await fetchImpl(base + path, { method, headers: {
        apikey: SUPABASE_ANON_KEY, ...(token ? { Authorization: `Bearer ${token}` } : {}),
        ...(!raw ? { 'Content-Type': 'application/json' } : {}), ...headers,
      }, ...(body !== undefined ? { body: raw ? body : JSON.stringify(body) } : {}) });
    } catch (cause) { throw Object.assign(failure('Supabase tidak dapat dihubungi. Periksa jaringan dan coba kembali.', 0), { cause }); }
    const text = await response.text();
    let data;
    try { data = text ? JSON.parse(text) : null; }
    catch { throw failure(`Respons Supabase tidak valid (${response.status}).`, response.status); }
    if (!response.ok) {
      const invalidSession = (path === '/auth/v1/user' && method === 'GET' && response.status === 401)
        || (path === '/auth/v1/token?grant_type=refresh_token' && [400, 401].includes(response.status));
      if (invalidSession) {
        storage.removeItem(SESSION_KEY);
        recoveryPending = false;
      }
      const detail = data?.msg || data?.message || data?.error_description || data?.error || text || response.statusText;
      const migration = path.startsWith('/rest/v1/') && (response.status === 404 || ['PGRST202', 'PGRST205', '42883', '42P01', '42703'].includes(data?.code));
      const missingRpc = path.startsWith('/rest/v1/rpc/') && (response.status === 404 || data?.code === 'PGRST202');
      throw Object.assign(failure(`${migration ? 'Migrasi Supabase belum lengkap' : 'Permintaan Supabase gagal'} (${path.split('?')[0]}): ${detail}`, response.status), { code: missingRpc ? 'SETUP_REQUIRED' : data?.code, supabaseCode: data?.code, invalidSession });
    }
    return data;
  }
  async function acceptRecoverySession() {
    if (!recoveryPending) return;
    if (!recoveryFlight) {
      recoveryFlight = (async () => {
        const access_token = recoveryParams.get('access_token');
        const refresh_token = recoveryParams.get('refresh_token');
        const expires_in = Number(recoveryParams.get('expires_in') || 3600);
        if (!access_token || !refresh_token || !Number.isFinite(expires_in) || expires_in <= 0) {
          throw failure('Tautan pemulihan Supabase tidak valid. Minta tautan baru.', 401);
        }
        const user = await request('/auth/v1/user', { token: access_token });
        if (!user?.id) throw failure('Sesi pemulihan Supabase tidak valid.', 401);
        saveSession({ access_token, refresh_token, expires_in });
        recoveryPending = false;
        if (history?.replaceState && location) {
          history.replaceState(history.state ?? null, '', `${location.pathname || ''}${location.search || ''}`);
        }
      })().finally(() => { recoveryFlight = null; });
    }
    return recoveryFlight;
  }
  async function session() {
    await acceptRecoverySession();
    const current = readSession();
    if (!current) return null;
    if (current.expires_at * 1000 > Date.now() + 60000) return current;
    if (!refreshFlight) {
      refreshFlight = request('/auth/v1/token?grant_type=refresh_token', {
        method: 'POST', body: { refresh_token: current.refresh_token },
      }).then(saveSession).finally(() => { refreshFlight = null; });
    }
    return refreshFlight;
  }
  async function authorized(path, options = {}, required = true) {
    const current = await session();
    if (!current && required) throw failure('Silakan login terlebih dahulu.', 401);
    return request(path, { ...options, token: current?.access_token });
  }
  async function safeUser(authUser) {
    if (!authUser?.id) throw failure('Respons pengguna Supabase tidak valid.');
    const profilePath = `/rest/v1/profiles?select=id,full_name,phone,role`;
    const filter = `&id=eq.${encodeURIComponent(authUser.id)}`;
    let rows;
    try {
      rows = await authorized(`${profilePath},app_data,status${filter}`);
    } catch (error) {
      if (error.supabaseCode === '42501') {
        // Older deployments grant the identity columns but not app_data.
        rows = await authorized(`${profilePath},status${filter}`);
      } else {
      if (error.supabaseCode !== '42703') throw error;
      rows = await authorized(profilePath + filter);
      }
    }
    const profile = rows?.[0];
    if (!profile || !['customer', 'admin', 'operator'].includes(profile.role)) {
      throw failure('Profil atau role Supabase belum tersedia. Periksa migrasi profiles dan kebijakan RLS.', 403);
    }
    if (profile.status !== undefined && String(profile.status).toLowerCase() !== 'aktif') {
      throw failure('Akun Supabase tidak aktif. Hubungi admin toko.', 403);
    }
    const metadata = authUser.user_metadata || {};
    const savedData = profile.app_data || {};
    const name = profile.full_name || metadata.full_name || metadata.name || '';
    return { id: authUser.id, email: authUser.email || '', role: profile.role, status: 'Aktif',
      name, full_name: name, user_metadata: { full_name: name, name, phone: profile.phone ?? metadata.phone ?? '',
        address: savedData.address ?? metadata.address ?? '', preferences: savedData.preferences && typeof savedData.preferences === 'object' ? savedData.preferences : metadata.preferences && typeof metadata.preferences === 'object' ? metadata.preferences : {} } };
  }
  const getAuthUser = async () => {
    try {
      await acceptRecoverySession();
      if (!readSession()) return null;
      const user = await authorized('/auth/v1/user');
      if (!user?.id) throw failure('Respons pengguna Supabase tidak valid.', 502);
      return user;
    } catch (error) {
      if (error.invalidSession) return null;
      throw error;
    }
  };
  const getUser = async () => {
    const user = await getAuthUser();
    return user ? safeUser(user) : null;
  };
  const rpc = (name, body = {}, required = true) => authorized(`/rest/v1/rpc/${name}`, { method: 'POST', body }, required);
  const profileChanges = (body) => Object.fromEntries(['full_name', 'name', 'phone', 'address', 'preferences']
    .filter(key => Object.hasOwn(body, key)).map(key => [key, body[key]]));
  async function signedUpload(id) {
    const rows = await authorized(`/rest/v1/solo_uploads?select=id,name,path,type,size&${'id=eq.' + encodeURIComponent(id)}`);
    const upload = rows?.[0];
    if (!upload) throw failure('Berkas tidak ditemukan atau akses ditolak.', 404);
    const result = await authorized(`/storage/v1/object/sign/solo-private/${upload.path.split('/').map(encodeURIComponent).join('/')}`, {
      method: 'POST', body: { expiresIn: 3600 },
    });
    const link = result?.signedURL || result?.signedUrl;
    if (!link) throw failure('Supabase tidak mengembalikan URL berkas.');
    const url = /^https:\/\//.test(link) ? link : base + (link.startsWith('/storage/v1/') ? link : '/storage/v1' + (link.startsWith('/') ? link : '/' + link));
    return { ...upload, url };
  }
  async function api(path, options = {}) {
    const method = (options.method || 'GET').toUpperCase();
    const body = typeof options.body === 'string' ? JSON.parse(options.body) : options.body || {};
    if (path === '/api/testimonial-avatars' && method === 'GET') {
      const rows = await rpc('solo_testimonial_avatars', {}, false);
      if (!Array.isArray(rows)) throw failure('Respons foto profil tidak valid.');
      return Promise.all(rows.map(async row => {
        try {
          const result = await authorized(`/storage/v1/object/sign/solo-private/${row.path.split('/').map(encodeURIComponent).join('/')}`, {method:'POST',body:{expiresIn:3600}}, false);
          const link=result?.signedURL || result?.signedUrl;
          if (!link) return {id:row.id,url:null};
          return {id:row.id,url:/^https:\/\//.test(link)?link:base+(link.startsWith('/storage/v1/')?link:'/storage/v1'+(link.startsWith('/')?link:'/'+link))};
        } catch { return {id:row.id,url:null}; }
      }));
    }
    if (path === '/api/auth/me' && method === 'GET') return { user: await getUser() };
    if (path === '/api/auth/recover' && method === 'POST') {
      const query = body.redirectTo ? `?redirect_to=${encodeURIComponent(body.redirectTo)}` : '';
      await request(`/auth/v1/recover${query}`, { method: 'POST', body: { email: body.email } });
      return { ok: true, message: 'Jika akun terdaftar, tautan pemulihan akan dikirim melalui email.' };
    }
    if (path === '/api/auth/reset-password' && method === 'POST') {
      if (typeof body.password !== 'string' || body.password.length < 6) throw failure('Password minimal 6 karakter.');
      if (!await getAuthUser()) throw failure('Buka tautan pemulihan dari email terlebih dahulu.', 401);
      if (typeof body.password !== 'string' || !body.password) throw failure('Kata sandi baru wajib diisi.');
      await authorized('/auth/v1/user', { method: 'PUT', body: { password: body.password } });
      return { ok: true, requiresLogin: true };
    }
    if (path === '/api/auth/login' && method === 'POST') {
      const result = await request('/auth/v1/token?grant_type=password', { method: 'POST', body: { email: body.email, password: body.password } });
      saveSession(result);
      return { user: await getUser() };
    }
    if (path === '/api/auth/register' && method === 'POST') {
      if (typeof body.password !== 'string' || body.password.length < 6) throw failure('Password minimal 6 karakter.');
      const result = await request('/auth/v1/signup', { method: 'POST', body: {
        email: body.email, password: body.password, data: profileChanges(body),
      } });
      const authSession = result?.session || result;
      if (authSession.access_token) saveSession(authSession);
      const needsConfirmation = !authSession.access_token;
      return { user: needsConfirmation ? null : await getUser(), needsConfirmation, needsEmailConfirmation: needsConfirmation, requiresEmailConfirmation: needsConfirmation,
        message: needsConfirmation ? 'Periksa email untuk konfirmasi akun sebelum login.' : 'Akun berhasil dibuat.' };
    }
    if (path === '/api/auth/logout' && method === 'POST') {
      await acceptRecoverySession();
      if (readSession()) await authorized('/auth/v1/logout', { method: 'POST' });
      storage.removeItem(SESSION_KEY);
      return { ok: true };
    }
    if (path === '/api/auth/profile' && method === 'PATCH') {
      const changes = profileChanges(body);
      if (changes.name !== undefined && changes.full_name === undefined) changes.full_name = changes.name;
      delete changes.name;
      await rpc('solo_update_profile', { p_changes: changes });
      return { user: await getUser() };
    }
    if (path === '/api/auth/password' && method === 'POST') {
      if (typeof body.password !== 'string' || body.password.length < 6) throw failure('Password minimal 6 karakter.');
      const user = await getAuthUser();
      if (!user) throw failure('Silakan login terlebih dahulu.', 401);
      const verified = await request('/auth/v1/token?grant_type=password', { method: 'POST', body: { email: user.email, password: body.currentPassword } });
      if (verified.user?.id !== user.id) throw failure('Verifikasi pengguna gagal.', 403);
      saveSession(verified);
      await authorized('/auth/v1/user', { method: 'PUT', body: { password: body.password } });
      await authorized('/auth/v1/logout', { method: 'POST' });
      storage.removeItem(SESSION_KEY);
      return { ok: true, requiresLogin: true };
    }
    if (path === '/api/admin/payment-evidence' && method === 'POST') return rpc('solo_admin_payment_evidence', { p_order_code: body.orderId });
    if (['/api/admin/store-orders','/api/admin/store-orders/update'].includes(path) && method === 'POST') {
      try {
        if(path.endsWith('/update')) return await rpc('solo_admin_store_update',{p_order_id:body.orderId,p_version:body.version,p_request_id:body.requestId,p_action:body.action,p_gateway_id:body.gatewayId||null,p_reference:body.reference||null});
        return await rpc('solo_admin_store_order',{p_request_id:body.requestId,p_order:body.order});
      } catch(error) {
        if(error.code==='SETUP_REQUIRED') error.message='Fitur Pesanan Toko belum aktif. Jalankan supabase/20261204_store_orders.sql di Supabase SQL Editor terlebih dahulu.';
        else if(error.supabaseCode==='P0001') error.message=error.message.replace(/^Permintaan Supabase gagal \([^)]*\): /,'');
        throw error;
      }
    }
    if (path === '/api/admin/catalog/delete' && method === 'POST') {
      try { return await rpc('solo_admin_delete_catalog', { p_kind: body.kind, p_id: body.id }); }
      catch (error) {
        if (error.code === 'SETUP_REQUIRED') {
          error.message = 'Fitur hapus gateway/bahan belum diaktifkan pada database. Jalankan file supabase/20261020_admin_delete_catalog.sql di Supabase SQL Editor, lalu coba kembali. Data belum dihapus.';
        }
        throw error;
      }
    }
    if (path === '/api/admin/notifications' && method === 'GET') return rpc('solo_admin_notifications');
    if (path === '/api/admin/notifications/delete' && method === 'POST') return rpc('solo_admin_delete_notification', { p_id: body.id });
    if (path === '/api/admin/customer-status' && method === 'PATCH') return rpc('solo_admin_customer_status', {p_user_id:body.id,p_status:body.status});
    if (path === '/api/admin/staff' && method === 'PATCH') return rpc('solo_admin_user_update', { p_user_id: body.id, p_role: body.role, p_status: body.status });
    if (path === '/api/admin/testimonials/delete' && method === 'POST') return rpc('solo_admin_delete_testimonial', { p_id: body.id });
    if (path === '/api/admin/notify' && method === 'POST') return rpc('solo_admin_notify', { p_order_id: body.orderId, p_type: body.type, p_title: body.title, p_message: body.message });
    if (path === '/api/notifications/delete' && method === 'POST') return rpc('solo_delete_notification', { p_id: body.id });
    if (path === '/api/chat' && method === 'GET') return authorized('/rest/v1/solo_messages?select=*,customer:profiles!customer_id(full_name)&order=created_at.desc&limit=500');
    if (path === '/api/chat' && method === 'POST') {
      const message = String(body.message || '').trim();
      if (!message || message.length > 2000) throw failure('Pesan harus berisi 1–2.000 karakter.');
      return authorized('/rest/v1/solo_messages', { method: 'POST', body: { customer_id: body.customerId, body: message }, headers: { Prefer: 'return=minimal' } });
    }
    if (path === '/api/orders/cancel' && method === 'POST') return rpc('solo_cancel_order', { p_order_id: body.orderId, p_reason: body.reason });
    if (path === '/api/orders/production' && method === 'POST') return rpc('solo_finish_production', { p_order_id: body.orderId, p_upload_id: body.uploadId, p_version: body.version });
    if (path === '/api/orders/complete' && method === 'POST') return rpc('solo_complete_order', { p_order_id: body.orderId });
    if (path === '/api/state' && method === 'GET') {
      const result = await rpc('solo_get_state', {}, false);
      if (!result || typeof result !== 'object' || Array.isArray(result)) throw failure('solo_get_state mengembalikan data tidak valid. Periksa migrasi Supabase.');
      return Object.hasOwn(result, 'state') ? result : { state: result };
    }
    if (path === '/api/catalog' && method === 'GET') {
      const rows = await authorized('/rest/v1/layanan?select=id_layanan,nama_layanan,deskripsi,harga_dasar,satuan,estimasi_waktu,status_layanan&status_layanan=eq.aktif', {}, false);
      if (!Array.isArray(rows)) throw failure('Respons katalog Supabase tidak valid.');
      const artwork = { 'kartu-nama': 'card', brosur: 'brochure', banner: 'banner', stiker: 'sticker', undangan: 'invite', poster: 'poster' };
      const products = rows.map(row => {
        const slug = row.nama_layanan.toLowerCase().normalize('NFKD').replace(/[\u0300-\u036f]/g, '').replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
        return { id: slug, slug, serviceId: row.id_layanan, name: row.nama_layanan, category: row.nama_layanan,
          description: row.deskripsi || '', price: Number(row.harga_dasar), unit: row.satuan,
          estimatedDays: row.estimasi_waktu, art: artwork[slug] ? `product-art-${artwork[slug]}` : '',
          image: artwork[slug] && slug !== 'poster' ? `assets/product-${slug}.png` : null };
      });
      return { products, state: { solo_percetakan_products: products } };
    }
    if (path === '/api/state' && method === 'PUT') {
      const result = await rpc('solo_put_state', { p_key: body.key, p_value: body.value });
      if (!result || typeof result !== 'object' || Array.isArray(result)) throw failure('solo_put_state mengembalikan data tidak valid. Periksa migrasi Supabase.');
      return Object.hasOwn(result, 'state') ? result : { state: result };
    }
    if (path === '/api/admin/material-usage' && method === 'POST') return rpc('solo_record_material_usage', { p_stock_id: body.stockId, p_order_id: body.orderId, p_qty: body.qty });
    if (path === '/api/gallery' && method === 'GET') {
      const photos = await rpc('solo_get_gallery', {}, false);
      if (!Array.isArray(photos)) throw failure('Respons galeri tidak valid.');
      return photos;
    }
    if (path === '/api/testimonials' && method === 'POST') return body.photoPath
      ? rpc('solo_submit_photo_review', { p_order_id: body.orderId, p_rating: body.rating, p_comment: body.comment, p_photo_path: body.photoPath })
      : rpc('solo_submit_testimonial', { p_order_id: body.orderId, p_rating: body.rating, p_comment: body.comment });
    if (['/api/admin/users', '/api/admin/recover-password'].includes(path) && method === 'POST') {
      const user = await getUser();
      if (user?.role !== 'admin') throw failure('Akses admin diperlukan.', 403);
      try {
        return await authorized('/functions/v1/solo-admin-users', { method: 'POST', body: { ...body, action: path.endsWith('recover-password') ? 'reset' : 'create' } });
      } catch (error) {
        if ([404, 503].includes(error.status)) throw failure('Edge Function solo-admin-users harus dikonfigurasi untuk pengelolaan akun admin. ' + error.message, error.status);
        throw error;
      }
    }
    if (path.startsWith('/api/uploads/') && method === 'GET') return signedUpload(decodeURIComponent(path.slice('/api/uploads/'.length)));
    if (path === '/api/uploads' && method === 'POST') {
      const user = await getUser();
      if (!user) throw failure('Silakan login terlebih dahulu.', 401);
      const name = String(body.name || '').replace(/[^a-zA-Z0-9._-]/g, '_').replace(/^\.+/, '').slice(-150);
      if (!/\.(png|jpe?g|gif|webp|bmp|tiff?|pdf|cdr|ai)$/i.test(name)) throw failure('Format berkas harus gambar, PDF, CDR, atau AI.');
      const encoded = String(body.data || '').replace(/^data:[^,]*;base64,/, '');
      if (!encoded || !/^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$/.test(encoded)) throw failure('Data base64 berkas tidak valid.');
      if (encoded.length > Math.ceil(10 * 1024 * 1024 / 3) * 4) throw failure('Ukuran berkas maksimal 10 MB.', 413);
      const bytes = Uint8Array.from(atob(encoded), char => char.charCodeAt(0));
      if (bytes.length > 10 * 1024 * 1024) throw failure('Ukuran berkas maksimal 10 MB.', 413);
      const id = globalThis.crypto.randomUUID();
      const objectPath = `${user.id}/${id}/${name}`;
      const types = { png: 'image/png', jpg: 'image/jpeg', jpeg: 'image/jpeg', gif: 'image/gif', webp: 'image/webp', bmp: 'image/bmp', tif: 'image/tiff', tiff: 'image/tiff', pdf: 'application/pdf', ai: 'application/postscript', cdr: 'application/vnd.corel-draw' };
      const type = types[name.split('.').pop().toLowerCase()];
      if (body.purpose === 'review') {
        if (!['image/png', 'image/jpeg', 'image/webp'].includes(type)) throw failure('Foto hasil cetak harus JPG, PNG atau WebP.');
        await authorized(`/storage/v1/object/solo-gallery/${objectPath.split('/').map(encodeURIComponent).join('/')}`, {
          method: 'POST', body: bytes, raw: true, headers: { 'Content-Type': type, 'x-upsert': 'false' },
        });
        return { id, path: objectPath, name, size: bytes.length };
      }
      await authorized(`/storage/v1/object/solo-private/${objectPath.split('/').map(encodeURIComponent).join('/')}`, {
        method: 'POST', body: bytes, raw: true, headers: { 'Content-Type': type, 'x-upsert': 'false' },
      });
      await authorized('/rest/v1/solo_uploads', { method: 'POST', body: { id, owner_id: user.id, name, path: objectPath, type, size: bytes.length } });
      return { ...(await signedUpload(id)), size: bytes.length };
    }
    throw failure(`Kontrak API Supabase belum tersedia: ${method} ${path}`, 404);
  }
  api.getUser = getUser;
  api.getAuthUser = getAuthUser;
  api.getUploadUrl = async id => (await signedUpload(id)).url;
  return api;
}
