const fs = require('node:fs');
const path = require('node:path');
const http = require('node:http');
const crypto = require('node:crypto');
const scrypt = require('node:util').promisify(crypto.scrypt);
const P = 'solo_percetakan_';
const O = P + 'customer_orders';
const shared = ['products', 'payment_gateways', 'testimonials', 'stock', 'material_usage', 'reports'].map(k => P + k);
const personal = ['cart', 'favorites', 'notifications', 'demo_orders'].map(k => P + k).concat('solo_sidebar_collapsed');
const statuses = ['Menunggu Konfirmasi', 'Sedang Diproses', 'Siap Diambil', 'Dikirim', 'Diterima', 'Selesai', 'Dibatalkan'];
const payments = ['Menunggu Konfirmasi', 'Menunggu Verifikasi DP', 'Menunggu Verifikasi Pelunasan', 'DP Ditolak', 'Pelunasan Ditolak', 'Sudah Bayar DP', 'Lunas', 'Dibatalkan'];
const safeTestimonial = ({ id, customer, product, rating, comment, date, status }) => ({ id, customer, product, rating, comment, date, status });
const errors = {
  'Valid email and password of 6-256 characters required': 'Email valid dan kata sandi 6-256 karakter diperlukan.',
  'Too many authentication attempts': 'Terlalu banyak percobaan. Coba lagi dalam satu menit.',
  'JSON required': 'Permintaan harus menggunakan JSON.', 'Request too large': 'Ukuran permintaan terlalu besar.',
  'Object required': 'Data harus berupa objek.', 'Invalid JSON': 'Format JSON tidak valid.',
  'Upload does not belong to customer': 'Berkas bukan milik pelanggan ini.', 'Invalid order items': 'Item pesanan tidak valid.',
  'Invalid product or quantity': 'Produk atau jumlah tidak valid.', 'Invalid total': 'Total tidak valid.',
  'Orders must be an array': 'Daftar pesanan tidak valid.', 'Invalid or duplicate order id': 'Nomor pesanan tidak valid atau duplikat.',
  'Order belongs to another customer': 'Pesanan milik pelanggan lain.', 'Invalid owner': 'Pemilik pesanan tidak valid.',
  'New orders must await confirmation': 'Pesanan baru harus menunggu verifikasi pembayaran.',
  'Invalid payment status': 'Perubahan status pembayaran tidak diizinkan.', 'Order is closed': 'Pesanan sudah ditutup.',
  'Valid customerId required': 'Pelanggan yang valid diperlukan.', 'Order owner cannot change': 'Pemilik pesanan tidak boleh diubah.',
  'Invalid order transition': 'Urutan perubahan status pesanan tidak diizinkan.', 'Order totals cannot change': 'Rincian dan total pesanan tidak boleh diubah.',
  'Invalid order': 'Pesanan tidak valid.', 'Confirmed DP required': 'DP harus dikonfirmasi terlebih dahulu.',
  'Full payment required': 'Pelunasan harus dikonfirmasi terlebih dahulu.', 'Cash is pickup only': 'Pembayaran tunai hanya untuk pengambilan di toko.',
  'Payment proof required': 'Bukti pembayaran diperlukan.', 'Orders cannot be deleted': 'Pesanan tidak boleh dihapus.',
  'Cross-site request forbidden': 'Permintaan lintas situs ditolak.', 'Origin forbidden': 'Asal permintaan tidak diizinkan.',
  'Email already registered': 'Email sudah terdaftar.', 'Invalid credentials': 'Email atau kata sandi salah.',
  'Authentication required': 'Silakan masuk terlebih dahulu.', 'Current password incorrect': 'Kata sandi saat ini salah.',
  'Password changed; retry': 'Kata sandi telah berubah. Silakan masuk kembali.', 'Admin required': 'Akses admin diperlukan.',
  'Invalid role or status': 'Peran atau status tidak valid.', 'Array required': 'Data harus berupa daftar.',
  'Unsupported state key': 'Jenis data tidak didukung.', 'Invalid base64': 'Data berkas tidak valid.',
  'Upload must be 1 byte to 10MB': 'Ukuran berkas harus antara 1 byte dan 10 MB.', 'Upload not found': 'Berkas tidak ditemukan.',
  'API route not found': 'Endpoint tidak ditemukan.', 'Method not allowed': 'Metode tidak diizinkan.', 'Not found': 'Tidak ditemukan.',
  'Invalid shared record': 'Data harus memiliki ID unik dan kolom yang valid.',
  'Invalid product': 'Nama produk wajib diisi dan harga harus berupa angka positif.',
  'Invalid stock': 'Nama bahan wajib diisi; jumlah, minimum, dan harga beli harus berupa angka nonnegatif.',
  'Invalid gateway': 'Metode pembayaran manual tidak valid atau tujuan pembayaran belum dikonfigurasi.',
  'Invalid usage': 'Pemakaian bahan harus berjumlah positif dengan pesanan dan bahan yang terdaftar.',
  'Invalid delivery': 'Metode pengambilan harus Ambil di Toko atau Dikirim.',
  'Invalid delivery transition': 'Status pesanan tidak sesuai metode pengambilan.',
  'Design required': 'Setiap item pesanan harus memiliki berkas desain milik pelanggan.',
  'Inactive payment method': 'Metode pembayaran tidak aktif atau belum dikonfigurasi.',
  'Pending verification required': 'Konfirmasi pembayaran harus berasal dari pengajuan verifikasi yang sesuai dan memiliki bukti pembayaran.',
  'Stale order': 'Pesanan telah diperbarui. Muat ulang data sebelum menyimpan perubahan.',
  'Insufficient stock': 'Stok bahan tidak mencukupi.',
  'Invalid recovery target': 'Akun tujuan tidak ditemukan atau merupakan akun Anda sendiri.',
  'Immutable archive': 'Tanggal pembuatan dan arsip harga pesanan tidak boleh diubah.',
  'Rejection reason required': 'Alasan penolakan pembayaran wajib diisi (maksimal 2000 karakter).',
  'Immutable history': 'Riwayat status pesanan hanya dapat diperbarui oleh server.'
  , 'Invalid product options': 'Ukuran paket harus berupa bilangan bulat positif dan pilihan spesifikasi harus berupa daftar teks.',
  'Moderation only': 'Admin hanya dapat mengubah status tampil ulasan yang sudah terdaftar.',
  'Invalid testimonial': 'Rating harus bilangan bulat 1-5 dan komentar wajib diisi, maksimal 2000 karakter.'
};
function fail(status, message) { throw Object.assign(new Error(errors[message] || (message.startsWith('Customer cannot modify ') ? 'Pelanggan tidak boleh mengubah kolom: ' + message.slice(23) : 'Data tidak valid: ' + message)), { status }); }
const safeUser = u => ({ id: u.id, email: u.email, role: u.role, status: u.status, name: u.full_name, full_name: u.full_name, phone: u.phone, address: u.address, user_metadata: { full_name: u.full_name, phone: u.phone, address: u.address, preferences: u.preferences || {} } });
const digest = token => crypto.createHash('sha256').update(token).digest('hex');
async function hashPassword(password, salt = crypto.randomBytes(16).toString('hex')) { return { salt, hash: (await scrypt(password, salt, 64)).toString('hex') }; }
async function matches(user, password) {
  const hash = await hashPassword(password, user?.salt || '00000000000000000000000000000000');
  return !!user && crypto.timingSafeEqual(Buffer.from(hash.hash, 'hex'), Buffer.from(user.hash, 'hex'));
}
function credentials(input) {
  const email = typeof input.email === 'string' ? input.email.trim().toLowerCase() : '';
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) || email.length > 254 || typeof input.password !== 'string' || input.password.length < 6 || input.password.length > 256) fail(400, 'Valid email and password of 6-256 characters required');
  return email;
}
async function createServer(options = {}) {
  const { cardConfig, quoteItem } = await import('./js/pricing.js');
  const root = fs.realpathSync(options.root || __dirname);
  const dataDir = path.resolve(options.dataDir || process.env.DATA_DIR || path.join(root, '..', '.solo-percetakan-data'));
  fs.mkdirSync(dataDir, { recursive: true, mode: 0o700 });
  const filename = path.join(dataDir, 'database.json');
  let db;
  try { db = JSON.parse(fs.readFileSync(filename, 'utf8')); }
  catch (e) {
    if (e.code !== 'ENOENT') throw e;
    const products = [['kartu-nama', 'Kartu Nama', 50000, 'card'], ['brosur', 'Brosur', 75000, 'brochure'], ['banner', 'Banner', 120000, 'banner'], ['stiker', 'Stiker', 25000, 'sticker'], ['undangan', 'Undangan', 100000, 'invite'], ['poster', 'Poster', 70000, 'poster']].map(([id, name, price, art]) => ({ id, name, category: name, price, art: 'product-art-' + art, sold: 0, rating: 0 }));
    const gateways = [['bank-transfer', 'Transfer Bank', 'Transfer'], ['e-wallet', 'E-Wallet', 'Dompet Digital'], ['qris', 'QRIS', 'QR Code'], ['cash-store', 'Cash di Toko', 'Tunai']].map(([id, name, type]) => ({ id, name, type, code: '', mode: 'manual', status: id === 'cash-store' ? 'Aktif' : 'Nonaktif', pickupOnly: id === 'cash-store' }));
    db = { users: [], sessions: {}, shared: Object.fromEntries(shared.map(k => [k, []])), personal: {}, uploads: {} };
    db.shared[O] = []; db.shared[P + 'products'] = products; db.shared[P + 'payment_gateways'] = gateways;
  }
  function persist(next) {
    const temp = filename + '.' + crypto.randomUUID() + '.tmp'; const fd = fs.openSync(temp, 'wx', 0o600);
    try { fs.writeFileSync(fd, JSON.stringify(next)); fs.fsyncSync(fd); } finally { fs.closeSync(fd); }
    try { fs.renameSync(temp, filename); } catch (e) { fs.rmSync(temp, { force: true }); throw e; }
    db = next;
  }
  // Synchronous snapshot transactions avoid lost writes between asynchronous requests.
  function transaction(fn) { const next = structuredClone(db); const result = fn(next); persist(next); return result; }
  if (!db.migrations?.cardPerPieceV2) {
    transaction(next => {
      next.shared[P + 'products'] = next.shared[P + 'products'].map(product => product.id === 'kartu-nama' ? { ...product, price: 1500, packSize: 1, pricingMode: 'per-piece', pricingVersion: 2, customPricingMode: 'area', customAreaBase: 49.5, materialPrices: { 'Art Carton 260 gsm': 1500, 'Art Carton 310 gsm': 1800, 'Ivory 260 gsm': 2000, Linen: 2500, ...product.materialPrices }, finishingPrices: { 'Tanpa laminasi': 0, Doff: 200, Glossy: 300, ...product.finishingPrices } } : product);
      (next.migrations ||= {}).cardPerPieceV2 = true;
    });
  }
  if (!db.users.length) {
    const password = await hashPassword('adminpercetakan');
    transaction(next => next.users.push({ id: crypto.randomUUID(), email: 'adminSP@gmail.com', role: 'admin', status: 'Aktif', full_name: 'Admin Solo Percetakan', phone: '', address: '', ...password }));
  }
  if (db.shared[P + 'payment_gateways'].some(g => Object.hasOwn(g, 'apiKey') || g.mode !== 'manual')) {
    transaction(next => { next.shared[P + 'payment_gateways'] = next.shared[P + 'payment_gateways'].map(({ apiKey, ...gateway }) => ({ ...gateway, mode: 'manual' })); });
  }
  const limits = new Map();
  function rateLimit(req) {
    const now = Date.now(); for (const [key, entry] of limits) if (entry.until < now) limits.delete(key);
    const key = req.socket.remoteAddress; const entry = limits.get(key) || { count: 0, until: now + 60000 }; limits.set(key, entry);
    if (++entry.count > 20) fail(429, 'Too many authentication attempts');
  }
  const cookie = (token, clear = false) => `solo_session=${token}; Path=/; HttpOnly; SameSite=Strict; Max-Age=${clear ? 0 : 604800}${options.secureCookies || process.env.COOKIE_SECURE === '1' ? '; Secure' : ''}`;
  function session(req) {
    const token = /(?:^|;\s*)solo_session=([a-f0-9]{64})(?:;|$)/.exec(req.headers.cookie || '')?.[1]; const hash = token && digest(token); const record = hash && db.sessions[hash];
    const user = record && record.expires > Date.now() && db.users.find(u => u.id === record.userId && u.status === 'Aktif');
    return { user, hash };
  }
  function revoke(next, userId) { for (const [key, entry] of Object.entries(next.sessions)) if (entry.userId === userId) delete next.sessions[key]; }
  async function body(req, max = 2 * 1024 * 1024) {
    if (!(req.headers['content-type'] || '').toLowerCase().startsWith('application/json')) fail(415, 'JSON required');
    const chunks = []; let length = 0;
    for await (const chunk of req) { length += chunk.length; if (length > max) fail(413, 'Request too large'); chunks.push(chunk); }
    try { const input = JSON.parse(Buffer.concat(chunks)); if (!input || typeof input !== 'object' || Array.isArray(input)) fail(400, 'Object required'); return input; }
    catch (e) { if (e.status) throw e; fail(400, 'Invalid JSON'); }
  }
  function state(user) {
    if (!user) return { [P + 'products']: db.shared[P + 'products'], [P + 'testimonials']: db.shared[P + 'testimonials'].filter(t => t.status === 'Tampil').map(safeTestimonial) };
    const admin = user.role === 'admin'; const operator = user.role === 'operator'; const result = { ...db.personal[user.id], [O]: db.shared[O].filter(o => admin || operator || o.customerId === user.id) };
    for (const key of shared) if (admin || operator && ['stock', 'material_usage'].includes(key.slice(P.length)) || ['products', 'payment_gateways', 'testimonials'].includes(key.slice(P.length))) {
      result[key] = structuredClone(db.shared[key]);
      if (!admin && key.endsWith('payment_gateways')) result[key] = result[key].map(({ apiKey, ...rest }) => rest);
      if (!admin && key.endsWith('testimonials')) result[key] = result[key].filter(t => t.status === 'Tampil' || t.customerId === user.id).map(t => t.customerId === user.id ? t : safeTestimonial(t));
    }
    for (const key of personal) if (!(key in result)) result[key] = key === 'solo_sidebar_collapsed' ? false : [];
    result[P + 'demo_users'] = (admin ? db.users.filter(u => u.role === 'customer') : [user]).map(safeUser);
    if (admin) result[P + 'admin_users'] = db.users.filter(u => u.role !== 'customer').map(safeUser);
    if (admin) result[P + 'notifications'] = Object.values(db.personal).flatMap(s => s[P + 'notifications'] || []);
    return result;
  }
  function checkUpload(next, reference, ownerId) {
    if (!reference) return;
    const id = typeof reference === 'string' ? reference.replace('/api/uploads/', '') : reference.id;
    if (typeof id !== 'string' || !Object.hasOwn(next.uploads, id) || next.uploads[id].ownerId !== ownerId) fail(403, 'Upload does not belong to customer');
  }
  function notificationAllowed(next, ownerId, type) {
    const preference = ({ pesanan: 'orders', orders: 'orders', pembayaran: 'payments', payments: 'payments', promo: 'promos', promosi: 'promos', promos: 'promos', poin: 'points', points: 'points' })[type] || 'orders';
    return next.users.find(u => u.id === ownerId)?.preferences?.[preference] !== false;
  }
  const nonempty = value => typeof value === 'string' && !!value.trim();
  const nonnegative = value => typeof value === 'number' && Number.isFinite(value) && value >= 0;
  const cash = gateway => gateway.id === 'cash-store' || ['Cash', 'Cash di Toko'].includes(gateway.name);
  function qrConfigured(gateway) {
    const reference = gateway.qrUrl || gateway.qrImage || gateway.qrisUrl || gateway.qrAsset || gateway.imageUrl;
    if (!nonempty(reference)) return false;
    try {
      if (/^https?:\/\//.test(reference)) { const url = new URL(reference); return !!url.hostname && !url.username && !url.password; }
      if (!reference.startsWith('/assets/') && !reference.startsWith('assets/')) return false;
      const target = fs.realpathSync(path.resolve(root, reference.replace(/^\//, '')));
      const relative = path.relative(path.join(root, 'assets'), target);
      return !relative.startsWith('..') && !path.isAbsolute(relative) && /\.(png|jpg|jpeg|webp|svg)$/i.test(target) && fs.statSync(target).isFile();
    } catch { return false; }
  }
  function configured(gateway) { return cash(gateway) || nonempty(gateway.code) && gateway.code.trim() !== '-' || (gateway.id === 'qris' || gateway.name === 'QRIS') && qrConfigured(gateway); }
  function paymentMethod(next, order) {
    const name = order.paymentMethod === 'Cash' ? 'Cash di Toko' : order.paymentMethod;
    const gateway = next.shared[P + 'payment_gateways'].find(g => g.name === name && g.status === 'Aktif');
    if (!gateway || !configured(gateway)) fail(409, 'Inactive payment method');
    if ((cash(gateway) || gateway.pickupOnly) && order.deliveryMethod !== 'Ambil di Toko') fail(409, 'Cash is pickup only');
    return gateway;
  }
  function validateShared(next, key, value) {
    const ids = new Set();
    if (key === P + 'testimonials') {
      const existing = next.shared[key];
      if (existing.length !== value.length) fail(400, 'Moderation only');
      return value.map(item => {
        if (!item || !Number.isInteger(item.rating) || item.rating < 1 || item.rating > 5 || !nonempty(item.comment) || item.comment.length > 2000) fail(400, 'Invalid testimonial');
        const old = existing.find(t => t.id === item.id);
        if (!old || ids.has(item.id) || !['Tampil', 'Disembunyikan'].includes(item.status)) fail(400, 'Moderation only');
        ids.add(item.id);
        for (const field of new Set([...Object.keys(item), ...Object.keys(old)])) if (field !== 'status' && JSON.stringify(item[field]) !== JSON.stringify(old[field])) fail(400, 'Moderation only');
        return { ...old, status: item.status };
      });
    }
    if (![P + 'products', P + 'stock', P + 'payment_gateways', P + 'material_usage'].includes(key)) return value;
    return value.map(item => {
      if (!item || typeof item !== 'object' || Array.isArray(item) || typeof item.id !== 'string' || !/^[\w-]{1,100}$/.test(item.id) || ids.has(item.id)) fail(400, 'Invalid shared record');
      ids.add(item.id);
      if (key === P + 'products' && (!nonempty(item.name) || !nonnegative(item.price) || item.price === 0)) fail(400, 'Invalid product');
      if (key === P + 'products') {
        if (item.id === 'kartu-nama') {
          if (item.packSize !== 1 || item.pricingMode !== 'per-piece' || item.pricingVersion !== 2) fail(400, 'Invalid product options');
          cardConfig(item);
        }
        if ('packSize' in item && (!Number.isSafeInteger(item.packSize) || item.packSize < 1)) fail(400, 'Invalid product options');
        for (const field of ['options', 'specificationOptions']) if (field in item) {
          const options = item[field];
          const lists = Array.isArray(options) ? [options] : options && typeof options === 'object' ? Object.values(options) : null;
          if (!lists || lists.some(list => !Array.isArray(list) || list.some(option => typeof option !== 'string'))) fail(400, 'Invalid product options');
        }
      }
      if (key === P + 'stock' && (!nonempty(item.name) || !['qty', 'min', 'buyPrice'].every(field => nonnegative(item[field])))) fail(400, 'Invalid stock');
      if (key === P + 'material_usage' && (!nonnegative(item.qty) || item.qty === 0 || !next.shared[O].some(o => o.id === item.orderId) || !next.shared[P + 'stock'].some(s => s.id === item.stockId))) fail(400, 'Invalid usage');
      if (key === P + 'payment_gateways') {
        if (!nonempty(item.name) || !['Aktif', 'Nonaktif'].includes(item.status) || item.status === 'Aktif' && !configured(item)) fail(400, 'Invalid gateway');
        const { apiKey, ...manual } = item;
        return { ...manual, mode: 'manual', pickupOnly: cash(item) || item.pickupOnly === true };
      }
      return item;
    });
  }
  function totals(next, order, ownerId) {
    if (!Array.isArray(order.items) || !order.items.length || order.items.length > 1000) fail(400, 'Invalid order items');
    let total = 0;
    order.items = order.items.map(item => {
      if (!item || typeof item !== 'object' || !item.fileId) fail(400, 'Design required');
      const product = next.shared[P + 'products'].find(p => p.id === item.productId);
      if (!product || !Number.isSafeInteger(item.qty) || item.qty < 1 || item.qty > 100000 || !Number.isFinite(product.price) || product.price <= 0) fail(400, 'Invalid product or quantity');
      checkUpload(next, item.fileId, ownerId);
      const quote = quoteItem(product, item); total += quote.subtotal;
      return { ...item, productName: product.name, ...quote };
    });
    if (!Number.isFinite(total) || total <= 0 || total > Number.MAX_SAFE_INTEGER) fail(400, 'Invalid total');
    Object.assign(order, { total, discount: 0, afterDiscount: total, dp: Math.ceil(total * 0.5) });
  }
  function updateOrders(next, user, value) {
    if (!Array.isArray(value) || value.length > 10000) fail(400, 'Orders must be an array');
    const operator = user.role === 'operator'; const admin = user.role === 'admin' || operator; const ids = new Set(); const oldOrders = next.shared[O];
    const updated = value.map(input => {
      if (!input || typeof input !== 'object' || typeof input.id !== 'string' || !/^[\w-]{1,100}$/.test(input.id) || ids.has(input.id)) fail(400, 'Invalid or duplicate order id'); ids.add(input.id);
      const old = oldOrders.find(o => o.id === input.id); let order = { ...input };
      if (old && (input.version || 0) !== (old.version || 0)) fail(409, 'Stale order');
      if (old && input.createdAt !== old.createdAt) fail(409, 'Immutable archive');
      if (old && JSON.stringify(input.statusHistory) !== JSON.stringify(old.statusHistory)) fail(409, 'Immutable history');
      if (old && input.paidAt !== old.paidAt) fail(409, 'Immutable history');
      if (!old) delete order.paidAt;
      if (!old) order.createdAt = new Date().toISOString();
      if (operator) {
        if (!old) fail(403, 'Admin required');
        for (const key of new Set([...Object.keys(input), ...Object.keys(old)])) if (key !== 'status' && JSON.stringify(input[key]) !== JSON.stringify(old[key])) fail(403, 'Admin required');
      }
      if (!admin && old && old.customerId !== user.id) fail(403, 'Order belongs to another customer');
      if (!admin && !old) {
        if (input.customerId && input.customerId !== user.id || input.customerEmail && input.customerEmail.toLowerCase() !== user.email.toLowerCase()) fail(403, 'Invalid owner');
        if (order.status && order.status !== statuses[0] || order.paymentStatus && !['Menunggu Konfirmasi', 'Menunggu Verifikasi DP'].includes(order.paymentStatus) || input.paidAmount && input.paidAmount !== 0) fail(403, 'New orders must await confirmation');
        order = { ...order, customerId: user.id, customerEmail: user.email, customerName: user.full_name, phone: user.phone, address: input.address || user.address, paidAmount: 0, status: statuses[0], paymentStatus: order.paymentStatus || payments[0] };
        totals(next, order, user.id);
      } else if (!admin) {
        const cancel = input.status === 'Dibatalkan' && old.status === statuses[0];
        const retry = ['DP Ditolak', 'Pelunasan Ditolak'].includes(old.paymentStatus) && input.paymentStatus === (old.paymentStatus === 'DP Ditolak' ? 'Menunggu Verifikasi DP' : 'Menunggu Verifikasi Pelunasan');
        const allowed = new Set(['paymentProof', 'paymentEvidenceId', 'paymentMethod', 'paymentStatus', ...(retry ? ['paymentRejectionReason'] : []), ...(cancel ? ['status'] : [])]);
        for (const key of new Set([...Object.keys(old), ...Object.keys(input)])) if (!allowed.has(key) && JSON.stringify(input[key]) !== JSON.stringify(old[key])) fail(403, 'Customer cannot modify ' + key);
        if (cancel && !['Dibatalkan', old.paymentStatus].includes(input.paymentStatus)) fail(403, 'Invalid payment status');
        if (!cancel && input.paymentStatus !== old.paymentStatus) {
          const pendingDP = ['Menunggu Konfirmasi', 'Menunggu Verifikasi DP', 'DP Ditolak'].includes(old.paymentStatus) && input.paymentStatus === 'Menunggu Verifikasi DP';
          const pendingFull = ['Sudah Bayar DP', 'Menunggu Verifikasi Pelunasan', 'Pelunasan Ditolak'].includes(old.paymentStatus) && input.paymentStatus === 'Menunggu Verifikasi Pelunasan';
          if (!pendingDP && !pendingFull) fail(403, 'Invalid payment status');
        }
        if (cancel) order.paymentStatus = 'Dibatalkan';
        if (retry) { if (!input.paymentProof && !input.paymentEvidenceId && !['Cash', 'Cash di Toko'].includes(input.paymentMethod)) fail(400, 'Payment proof required'); order.paymentRejectionReason = ''; }
        if (['Selesai', 'Dibatalkan'].includes(old.status) && JSON.stringify(old) !== JSON.stringify(order)) fail(403, 'Order is closed');
      }
      if (!next.users.some(u => u.id === order.customerId && u.role === 'customer')) fail(400, 'Valid customerId required');
      if (old && admin && order.customerId !== old.customerId) fail(409, 'Order owner cannot change');
      if (admin) {
        if (old) {
          const transitions = { 'Menunggu Konfirmasi': ['Sedang Diproses', 'Dibatalkan'], 'Sedang Diproses': ['Siap Diambil', 'Dikirim'], 'Siap Diambil': ['Diterima', 'Selesai'], 'Dikirim': ['Diterima'], 'Diterima': ['Selesai'], 'Selesai': [], 'Dibatalkan': [] };
          if (order.status !== old.status && !transitions[old.status].includes(order.status)) fail(409, 'Invalid order transition');
          if (JSON.stringify(order.items) !== JSON.stringify(old.items) || order.total !== old.total || order.discount !== old.discount || order.afterDiscount !== old.afterDiscount || order.dp !== old.dp) fail(409, 'Order totals cannot change');
          if (['Selesai', 'Dibatalkan'].includes(old.status) && JSON.stringify(order) !== JSON.stringify(old)) fail(409, 'Order is closed');
          if (old.paymentStatus !== order.paymentStatus) {
            const isCash = ['Cash', 'Cash di Toko'].includes(order.paymentMethod);
            const confirmDP = order.paymentStatus === 'Sudah Bayar DP' && (old.paymentStatus === 'Menunggu Verifikasi DP' || isCash && old.paymentStatus === 'Menunggu Konfirmasi');
            const confirmFull = order.paymentStatus === 'Lunas' && (old.paymentStatus === 'Menunggu Verifikasi Pelunasan' || isCash && ['Menunggu Konfirmasi', 'Menunggu Verifikasi DP', 'Sudah Bayar DP'].includes(old.paymentStatus));
            const cancellation = order.status === 'Dibatalkan' && old.status === statuses[0] && order.paymentStatus === 'Dibatalkan';
            const rejection = old.paymentStatus === 'Menunggu Verifikasi DP' && order.paymentStatus === 'DP Ditolak' || old.paymentStatus === 'Menunggu Verifikasi Pelunasan' && order.paymentStatus === 'Pelunasan Ditolak';
            if (!confirmDP && !confirmFull && !cancellation && !rejection) fail(409, 'Pending verification required');
            if (rejection && (typeof order.paymentRejectionReason !== 'string' || !order.paymentRejectionReason.trim() || order.paymentRejectionReason.length > 2000)) fail(400, 'Rejection reason required');
            if (rejection) order.paymentRejectionReason = order.paymentRejectionReason.trim();
            if (confirmDP || confirmFull) order.paymentRejectionReason = '';
            if ((confirmDP || confirmFull) && !isCash && (!old.paymentProof && !old.paymentEvidenceId || order.paymentProof !== old.paymentProof || order.paymentEvidenceId !== old.paymentEvidenceId || order.paymentMethod !== old.paymentMethod)) fail(409, 'Pending verification required');
          }
        } else {
          if (order.status !== statuses[0] || !['Menunggu Konfirmasi', 'Menunggu Verifikasi DP'].includes(order.paymentStatus)) fail(409, 'New orders must await confirmation');
          totals(next, order, order.customerId);
        }
        order.paidAmount = order.paymentStatus === 'Lunas' ? order.afterDiscount : order.paymentStatus === 'Sudah Bayar DP' ? order.dp : old?.paidAmount || 0;
      }
      if (!statuses.includes(order.status) || !payments.includes(order.paymentStatus) || !Number.isFinite(order.total) || order.total < 0) fail(400, 'Invalid order');
      if (!['Ambil di Toko', 'Dikirim'].includes(order.deliveryMethod)) fail(400, 'Invalid delivery');
      if (order.status === 'Siap Diambil' && order.deliveryMethod !== 'Ambil di Toko' || order.status === 'Dikirim' && order.deliveryMethod !== 'Dikirim') fail(409, 'Invalid delivery transition');
      if (old && order.deliveryMethod !== old.deliveryMethod) fail(409, 'Invalid delivery transition');
      if (!old || order.paymentMethod !== old.paymentMethod || order.paymentStatus !== old.paymentStatus && order.paymentStatus !== 'Dibatalkan') paymentMethod(next, order);
      if (['Sedang Diproses', 'Siap Diambil'].includes(order.status) && order.paidAmount < order.dp) fail(409, 'Confirmed DP required');
      if (['Dikirim', 'Diterima', 'Selesai'].includes(order.status) && order.paymentStatus !== 'Lunas') fail(409, 'Full payment required');
      if (order.deliveryMethod === 'Dikirim' && ['Cash', 'Cash di Toko'].includes(order.paymentMethod)) fail(409, 'Cash is pickup only');
      for (const field of ['paymentProof', 'paymentEvidenceId', 'designUpload', 'fileId']) checkUpload(next, order[field], order.customerId);
      for (const item of order.items || []) checkUpload(next, item.fileId, order.customerId);
      if (['Menunggu Verifikasi DP', 'Menunggu Verifikasi Pelunasan'].includes(order.paymentStatus) && !order.paymentProof && !order.paymentEvidenceId && !['Cash', 'Cash di Toko'].includes(order.paymentMethod)) fail(400, 'Payment proof required');
      const history = old?.statusHistory ? structuredClone(old.statusHistory) : [];
      const at = new Date().toISOString();
      if (!old || old.status !== order.status) history.push({ status: order.status, label: order.status, at, date: at });
      if (!old || old.paymentStatus !== order.paymentStatus) history.push({ status: order.paymentStatus, paymentStatus: order.paymentStatus, label: order.paymentStatus === 'Lunas' ? 'Pelunasan' : order.paymentStatus, at, date: at });
      order.statusHistory = history;
      if (order.paymentStatus === 'Lunas' && old?.paymentStatus !== 'Lunas') order.paidAt = at;
      const types = !old ? ['pesanan'] : [...(old.status !== order.status ? ['pesanan'] : []), ...(old.paymentStatus !== order.paymentStatus ? ['pembayaran'] : [])];
      for (const type of types) if (notificationAllowed(next, order.customerId, type)) {
        const store = next.personal[order.customerId] ||= {}; const notifications = store[P + 'notifications'] ||= [];
        notifications.unshift({ id: crypto.randomUUID(), customerId: order.customerId, orderId: order.id, type, title: type === 'pembayaran' ? 'Pembayaran diperbarui' : 'Pesanan diperbarui', message: `Pesanan ${order.id}: ${order.status}. Pembayaran: ${order.paymentStatus}.`, date: at, read: false });
      }
      order.version = old ? (old.version || 0) + (JSON.stringify(order) !== JSON.stringify(old) ? 1 : 0) : 1;
      return order;
    });
    for (const old of oldOrders) if ((admin || old.customerId === user.id) && !ids.has(old.id)) fail(409, 'Orders cannot be deleted');
    next.shared[O] = admin ? updated : oldOrders.filter(o => o.customerId !== user.id).concat(updated);
  }
  const files = new Set(['index.html', 'login.html', 'register.html', 'dashboard.html', 'admin.html', 'css/styles.css', 'js/app.js', 'js/auth.js', 'js/dashboard.js', 'js/admin.js', 'js/supabase-config.js', 'backend.js', 'api.js', 'js/runtime.js', 'js/pricing.js']);
  const mime = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8', '.png': 'image/png', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.svg': 'image/svg+xml', '.webp': 'image/webp', '.woff2': 'font/woff2' };
  const server = http.createServer(async (req, res) => {
    const json = (code, value, headers = {}) => { res.writeHead(code, { 'Content-Type': 'application/json; charset=utf-8', ...headers }); res.end(JSON.stringify(value)); };
    res.setHeader('Cache-Control', 'no-store'); res.setHeader('X-Content-Type-Options', 'nosniff'); res.setHeader('Referrer-Policy', 'same-origin'); res.setHeader('X-Frame-Options', 'DENY');
    try {
      const route = decodeURIComponent(new URL(req.url, 'http://localhost').pathname);
      if (route.startsWith('/api/')) {
        if (req.headers['sec-fetch-site'] === 'cross-site') fail(403, 'Cross-site request forbidden');
        if (req.headers.origin && req.headers.origin !== (options.origin || process.env.APP_ORIGIN || `http://${req.headers.host}`)) fail(403, 'Origin forbidden');
        if (route === '/api/health' && req.method === 'GET') return json(200, { ok: true });
        if (['/api/auth/login', '/api/auth/register'].includes(route) && req.method === 'POST') {
          rateLimit(req); const input = await body(req, 16384); const email = credentials(input); let user = db.users.find(u => u.email.toLowerCase() === email);
          if (route.endsWith('register')) {
            const password = await hashPassword(input.password);
            if (db.users.some(u => u.email.toLowerCase() === email)) fail(409, 'Email already registered');
            user = { id: crypto.randomUUID(), email, role: 'customer', status: 'Aktif', full_name: String(input.full_name || input.name || '').slice(0, 150), phone: String(input.phone || '').slice(0, 40), address: String(input.address || '').slice(0, 1000), ...password };
          } else if (!await matches(user, input.password) || user.status !== 'Aktif') fail(401, 'Invalid credentials');
          const token = crypto.randomBytes(32).toString('hex');
          transaction(next => {
            if (route.endsWith('register')) { if (next.users.some(u => u.email.toLowerCase() === email)) fail(409, 'Email already registered'); next.users.push(user); }
            for (const [key, entry] of Object.entries(next.sessions)) if (entry.expires <= Date.now()) delete next.sessions[key];
            const previous = session(req).hash; if (previous) delete next.sessions[previous];
            next.sessions[digest(token)] = { userId: user.id, expires: Date.now() + 604800000 };
          });
          return json(route.endsWith('register') ? 201 : 200, { user: safeUser(user) }, { 'Set-Cookie': cookie(token) });
        }
        const auth = session(req); const user = auth.user;
        if (route === '/api/state' && req.method === 'GET') return json(200, { state: state(user) });
        if (route === '/api/auth/me' && req.method === 'GET') return json(200, { user: user ? safeUser(user) : null });
        if (!user) fail(401, 'Authentication required');
        if (route === '/api/auth/me' && req.method === 'GET') return json(200, { user: safeUser(user) });
        if (route === '/api/auth/logout' && req.method === 'POST') { transaction(next => delete next.sessions[auth.hash]); return json(200, { ok: true }, { 'Set-Cookie': cookie('', true) }); }
        if (route === '/api/auth/profile' && req.method === 'PATCH') {
          const input = await body(req, 16384);
          for (const [key, max] of [['full_name', 150], ['phone', 40], ['address', 1000]]) if (key in input && (typeof input[key] !== 'string' || input[key].length > max)) fail(400, 'Invalid ' + key);
          for (const key of ['full_name', 'phone', 'address']) if (key in input && !input[key].trim()) fail(400, 'Invalid ' + key);
          if ('preferences' in input && (!input.preferences || typeof input.preferences !== 'object' || Array.isArray(input.preferences) || Object.entries(input.preferences).some(([key, value]) => !['orders', 'payments', 'promos', 'points'].includes(key) || typeof value !== 'boolean'))) fail(400, 'Invalid preferences');
          const updated = transaction(next => { const u = next.users.find(u => u.id === user.id); for (const key of ['full_name', 'phone', 'address', 'preferences']) if (key in input) u[key] = input[key]; return u; });
          return json(200, { user: safeUser(updated) });
        }
        if (route === '/api/auth/password' && req.method === 'POST') {
          rateLimit(req); const input = await body(req, 16384); credentials({ email: user.email, password: input.password });
          if (typeof input.currentPassword !== 'string' || input.currentPassword.length > 256 || !await matches(user, input.currentPassword)) fail(403, 'Current password incorrect');
          const password = await hashPassword(input.password);
          transaction(next => { const u = next.users.find(u => u.id === user.id); if (u.hash !== user.hash) fail(409, 'Password changed; retry'); Object.assign(u, password); revoke(next, user.id); });
          return json(200, { ok: true }, { 'Set-Cookie': cookie('', true) });
        }
        if (route === '/api/admin/users' && req.method === 'POST') {
          if (user.role !== 'admin') fail(403, 'Admin required'); const input = await body(req, 16384); const email = credentials(input);
          const role = String(input.role || 'operator').toLowerCase(); const status = input.status || 'Aktif';
          if (!['admin', 'operator', 'customer'].includes(role) || !['Aktif', 'Nonaktif'].includes(status)) fail(400, 'Invalid role or status');
          const password = await hashPassword(input.password); const created = { id: crypto.randomUUID(), email, full_name: String(input.name || '').slice(0, 150), phone: '', address: '', role, status, ...password };
          transaction(next => { if (next.users.some(u => u.email.toLowerCase() === email)) fail(409, 'Email already registered'); next.users.push(created); }); return json(201, { user: safeUser(created) });
        }
        if (route === '/api/admin/recover-password' && req.method === 'POST') {
          if (user.role !== 'admin') fail(403, 'Admin required');
          rateLimit(req); const input = await body(req, 16384);
          const target = db.users.find(u => u.id === input.userId);
          if (!target || target.id === user.id) fail(400, 'Invalid recovery target');
          credentials({ email: target.email, password: input.password });
          const password = await hashPassword(input.password);
          transaction(next => {
            if (!next.users.some(u => u.id === user.id && u.role === 'admin' && u.status === 'Aktif')) fail(403, 'Admin required');
            const account = next.users.find(u => u.id === target.id);
            if (!account) fail(400, 'Invalid recovery target');
            Object.assign(account, password); revoke(next, account.id);
          });
          return json(200, { ok: true });
        }
        if (route === '/api/admin/material-usage' && req.method === 'POST') {
          if (!['admin', 'operator'].includes(user.role)) fail(403, 'Admin required');
          const input = await body(req, 16384);
          const result = transaction(next => {
            const stock = next.shared[P + 'stock'].find(s => s.id === input.stockId);
            const order = next.shared[O].find(o => o.id === input.orderId);
            if (!stock || !order || !nonnegative(input.qty) || input.qty === 0) fail(400, 'Invalid usage');
            if (!nonnegative(stock.qty) || input.qty > stock.qty) fail(409, 'Insufficient stock');
            stock.qty -= input.qty;
            stock.status = stock.qty === 0 ? 'Habis' : stock.qty <= stock.min ? 'Stok Menipis' : 'Tersedia';
            const usage = { id: crypto.randomUUID(), orderId: order.id, stockId: stock.id, stockName: stock.name, qty: input.qty, unit: stock.unit || 'unit', date: new Date().toISOString(), createdBy: user.id };
            next.shared[P + 'material_usage'].unshift(usage);
            return { usage, stock };
          });
          return json(201, { ...result, state: state(user) });
        }
        if (route === '/api/testimonials' && req.method === 'POST') {
          const input = await body(req, 16384);
          if (!Number.isInteger(input.rating) || input.rating < 1 || input.rating > 5 || typeof input.comment !== 'string' || !input.comment.trim() || input.comment.length > 2000) fail(400, 'Ulasan dan rating 1-5 diperlukan.');
          const testimonial = transaction(next => {
            const order = next.shared[O].find(o => o.id === input.orderId && o.customerId === user.id);
            if (!order) fail(403, 'Order belongs to another customer');
            if (order.status !== 'Selesai' || order.paymentStatus !== 'Lunas') fail(409, 'Pesanan harus selesai dan lunas sebelum diulas.');
            const list = next.shared[P + 'testimonials'];
            if (list.some(item => item.orderId === order.id)) fail(409, 'Pesanan ini sudah memiliki ulasan.');
            const entry = { id: crypto.randomUUID(), orderId: order.id, customerId: user.id, customer: user.full_name, product: order.product || '', rating: input.rating, comment: input.comment.trim(), date: new Date().toISOString(), status: 'Disembunyikan' };
            list.push(entry); return entry;
          });
          return json(201, { testimonial, state: state(user) });
        }
        if (route === '/api/state' && req.method === 'PUT') {
          let { key, value } = await body(req);
          transaction(next => {
            if (key === O) updateOrders(next, user, value);
            else if (key === P + 'admin_users') {
              if (user.role !== 'admin') fail(403, 'Admin required'); if (!Array.isArray(value)) fail(400, 'Array required');
              for (const item of value) {
                const account = next.users.find(u => u.id === item.id && u.role !== 'customer');
                const role = String(item.role).toLowerCase();
                if (!account || !['admin', 'operator'].includes(role) || !['Aktif', 'Nonaktif'].includes(item.status)) fail(400, 'Invalid role or status');
                if (account.id === user.id && (role !== 'admin' || item.status !== 'Aktif')) fail(409, 'Admin required');
                if (account.role !== role || account.status !== item.status) revoke(next, account.id);
                account.role = role; account.status = item.status;
              }
            }
            else if (key === P + 'notifications' && user.role === 'admin') {
              if (!Array.isArray(value)) fail(400, 'Array required');
              const ids = new Set(value.map(n => n.id));
              for (const store of Object.values(next.personal)) if (store[key]) store[key] = store[key].filter(n => ids.has(n.id));
              for (const notification of value) {
                const owner = next.shared[O].find(o => o.id === notification.orderId)?.customerId;
                if (!owner) fail(400, 'Invalid owner');
                const store = next.personal[owner] ||= {}; const list = store[key] ||= [];
                const index = list.findIndex(n => n.id === notification.id);
                if (index < 0 && !notificationAllowed(next, owner, notification.type)) continue;
                const record = { ...notification, customerId: owner };
                if (index < 0) list.unshift(record); else list[index] = record;
              }
            }
            else if (shared.includes(key)) { if (user.role !== 'admin' && !(user.role === 'operator' && [P + 'stock', P + 'material_usage'].includes(key))) fail(403, 'Admin required'); if (!Array.isArray(value)) fail(400, 'Array required'); next.shared[key] = validateShared(next, key, value); }
            else if (personal.includes(key)) {
              if (key !== 'solo_sidebar_collapsed' && !Array.isArray(value)) fail(400, 'Array required');
              if (key === P + 'cart') value = value.map(item => {
                if (!item || typeof item !== 'object') fail(400, 'Invalid order items');
                checkUpload(next, item.fileId, user.id);
                const product = next.shared[P + 'products'].find(p => p.id === item.productId);
                if (item.productId === 'kartu-nama') {
                  if (!product) fail(400, 'Invalid product or quantity');
                  return { ...item, ...quoteItem(product, item) };
                }
                return item;
              });
              (next.personal[user.id] ||= {})[key] = value;
            }
            else fail(400, 'Unsupported state key');
          }); return json(200, { ok: true, state: state(user) });
        }
        if (route === '/api/uploads' && req.method === 'POST') {
          const input = await body(req, 14 * 1024 * 1024 + 4096); const encoded = input.data;
          if (typeof encoded !== 'string' || encoded.length % 4 !== 0 || /[^A-Za-z0-9+/=]/.test(encoded)) fail(400, 'Invalid base64');
          const bytes = Buffer.from(encoded, 'base64'); if (!bytes.length || bytes.length > 10 * 1024 * 1024) fail(413, 'Upload must be 1 byte to 10MB');
          if (bytes.toString('base64') !== encoded) fail(400, 'Invalid base64');
          const id = crypto.randomUUID(); const name = path.basename(String(input.name || 'upload')).replace(/[\r\n"\\]/g, '_').slice(0, 150);
          const type = ['application/pdf', 'image/png', 'image/jpeg', 'image/webp'].includes(input.type) ? input.type : 'application/octet-stream';
          const metadata = { id, ownerId: user.id, name, type, size: bytes.length, url: '/api/uploads/' + id };
          const fd = fs.openSync(path.join(dataDir, id), 'wx', 0o600); try { fs.writeFileSync(fd, bytes); fs.fsyncSync(fd); } finally { fs.closeSync(fd); }
          try { transaction(next => { next.uploads[id] = metadata; }); } catch (e) { fs.rmSync(path.join(dataDir, id)); throw e; }
          return json(201, { id, url: metadata.url, name, type, size: bytes.length });
        }
        if (route.startsWith('/api/uploads/') && req.method === 'GET') {
          const upload = db.uploads[route.slice('/api/uploads/'.length)]; if (!upload || upload.ownerId !== user.id && user.role !== 'admin') fail(404, 'Upload not found');
          const bytes = fs.readFileSync(path.join(dataDir, upload.id)); res.writeHead(200, { 'Content-Type': upload.type, 'Content-Disposition': `attachment; filename*=UTF-8''${encodeURIComponent(upload.name)}`, 'Content-Length': bytes.length }); return res.end(bytes);
        }
        fail(404, 'API route not found');
      }
      if (!['GET', 'HEAD'].includes(req.method)) fail(405, 'Method not allowed'); const relative = route === '/' ? 'index.html' : route.slice(1);
      if (!files.has(relative) && !/^assets\/[\w ./-]+$/.test(relative)) fail(404, 'Not found');
      const target = fs.realpathSync(path.resolve(root, relative)); const within = path.relative(root, target); const dataRelative = path.relative(dataDir, target);
      if (within.startsWith('..') || path.isAbsolute(within) || !dataRelative.startsWith('..') && !path.isAbsolute(dataRelative)) fail(404, 'Not found');
      if (relative.startsWith('assets/') && (!within.startsWith('assets' + path.sep) || !mime[path.extname(target)])) fail(404, 'Not found');
      const bytes = fs.readFileSync(target); res.writeHead(200, { 'Content-Type': mime[path.extname(target)] || 'application/octet-stream' }); res.end(req.method === 'HEAD' ? undefined : bytes);
    } catch (e) { json(e.status || (e.code === 'ENOENT' ? 404 : e instanceof URIError ? 400 : 500), { error: e.status ? e.message : 'Permintaan tidak dapat diproses.' }); }
  });
  return server;
}
// The website uses Supabase directly. The older local API is kept only for regression tests.
function createStaticServer() {
  const root = fs.realpathSync(__dirname);
  const allowed = new Set(['index.html', 'login.html', 'register.html', 'reset-password.html', 'dashboard.html', 'admin.html', 'css/styles.css', 'js/app.js', 'js/auth.js', 'js/reset-password.js', 'js/runtime.js', 'js/supabase-api.js', 'js/supabase-config.js', 'js/pricing.js', 'js/dashboard.js', 'js/admin.js']);
  allowed.add('js/landing-nav.js');
  allowed.add('js/customer-theme.js');
  allowed.add('js/site-language.js');
  allowed.add('js/visitor-statistics.js');
  allowed.add('js/payment-options.js');
  allowed.add('css/admin-polish.css');
  allowed.add('css/responsive.css');
  allowed.add('js/member-points.js');
  allowed.add('js/chat.js');
  allowed.add('js/report-export.js');
  allowed.add('js/ready-designs.js');
  allowed.add('js/testimonial-cards.js');
  allowed.add('js/auth-messages.js');
  allowed.add('js/product-images.js');
  allowed.add('js/address-book.js');
  allowed.add('js/admin-order-update.js');
  allowed.add('js/admin-inbox.js');
  allowed.add('js/best-selling-products.js');
  allowed.add('js/store-orders.js');
  const types = { '.html': 'text/html; charset=utf-8', '.js': 'text/javascript; charset=utf-8', '.css': 'text/css; charset=utf-8', '.png': 'image/png', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.webp': 'image/webp', '.svg': 'image/svg+xml' };
  return http.createServer((req, res) => {
    res.setHeader('Cache-Control', 'no-store');
    res.setHeader('X-Content-Type-Options', 'nosniff');
    res.setHeader('Referrer-Policy', 'same-origin');
    try {
      const route = decodeURIComponent(new URL(req.url, 'http://localhost').pathname);
      if (route.startsWith('/api/')) {
        res.writeHead(410, { 'Content-Type': 'application/json' });
        return res.end(JSON.stringify({ error: 'Aplikasi menggunakan Supabase. API database lokal sudah dinonaktifkan.' }));
      }
      const relative = route === '/' ? 'index.html' : route.slice(1);
      if (!['GET', 'HEAD'].includes(req.method) || !allowed.has(relative) && !relative.startsWith('assets/')) throw new Error();
      const file = fs.realpathSync(path.resolve(root, relative));
      const resolved = path.relative(root, file);
      if (resolved.startsWith('..') || path.isAbsolute(resolved) || !types[path.extname(file)] || relative.startsWith('assets/') && !resolved.startsWith('assets' + path.sep)) throw new Error();
      res.writeHead(200, { 'Content-Type': types[path.extname(file)] });
      res.end(req.method === 'HEAD' ? undefined : fs.readFileSync(file));
    } catch { res.writeHead(404); res.end('Not found'); }
  });
}
module.exports = { createServer, createStaticServer };
if (require.main === module) {
  const server = createStaticServer();
  server.on('error', (error) => { console.error(error.code === 'EADDRINUSE' ? 'Port sudah digunakan. Buka alamat server yang sudah berjalan atau pilih PORT lain.' : error.message); process.exitCode = 1; });
  server.listen(Number(process.env.PORT || 5174), process.env.HOST || '127.0.0.1', () => console.log(`Solo Percetakan: http://127.0.0.1:${server.address().port} (database: Supabase)`));
}
