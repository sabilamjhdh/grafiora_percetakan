import { openStoreOrderForm, openStoreOrderManager } from './store-orders.js';
import { bestSellingProducts } from './best-selling-products.js';
import { mountAdminInbox } from './admin-inbox.js';
import { withPaymentOptions } from './payment-options.js';
import { mountChat } from './chat.js';
import { variantConfig, quoteItem } from './pricing.js';
import { readyDesigns } from './ready-designs.js';
import { productImageSource, prepareProductImage } from './product-images.js';
import { buildReport, openReportPreview } from './report-export.js';
import { adminOrderUpdate } from './admin-order-update.js';
const adminSessionKey = "solo_percetakan_admin_session";
const demoUsersKey = "solo_percetakan_demo_users";
const ordersKey = "solo_percetakan_customer_orders";
const notificationsKey = "solo_percetakan_notifications";
const productsKey = "solo_percetakan_products";
const stockKey = "solo_percetakan_stock";
const stockUsageKey = "solo_percetakan_material_usage";
const gatewaysKey = "solo_percetakan_payment_gateways";
const testimonialsKey = "solo_percetakan_testimonials";
const adminUsersKey = "solo_percetakan_admin_users";
const reportsKey = "solo_percetakan_reports";

const defaultProducts = [
  { id: "kartu-nama", name: "Kartu Nama", category: "Kartu Nama", price: 1500, pricingMode: "per-piece", pricingVersion: 2, packSize: 1, materialPrices: { "Art Carton 260 gsm": 1500, "Art Carton 310 gsm": 1800, "Ivory 260 gsm": 2000, Linen: 2500 }, finishingPrices: { "Tanpa laminasi": 0, Doff: 200, Glossy: 300 }, description: "Cetak berkualitas dengan desain profesional.", rating: 4.8, sold: 120, art: "product-art-card" },
  { id: "brosur", name: "Brosur", category: "Brosur", price: 75000, rating: 4.9, sold: 76, art: "product-art-brochure" },
  { id: "banner", name: "Banner", category: "Banner", price: 120000, rating: 4.8, sold: 43, art: "product-art-banner" },
  { id: "stiker", name: "Stiker", category: "Stiker", price: 25000, rating: 4.6, sold: 210, art: "product-art-sticker" },
  { id: "undangan", name: "Undangan", category: "Undangan", price: 100000, rating: 4.8, sold: 90, art: "product-art-invite" },
  { id: "poster", name: "Poster", category: "Poster", price: 70000, rating: 4.6, sold: 54, art: "product-art-poster" },
];

const baseOrders = [];

const defaultNotifications = [];

const defaultStocks = [];

const defaultStockUsage = [];

const defaultGateways = [
  { id: "bank-transfer", name: "Transfer Bank", type: "Transfer", code: "", status: "Nonaktif" },
  { id: "e-wallet", name: "E-Wallet", type: "Dompet Digital", code: "", status: "Nonaktif" },
  { id: "qris", name: "QRIS", type: "QR Code", code: "", status: "Nonaktif" },
  { id: "cash-store", name: "Cash di Toko", type: "Tunai", code: "", status: "Aktif" },
];

const defaultTestimonials = [];

const defaultAdminUsers = [];

let currentView = "overview";
let activeOrderFilter = "Semua";
let searchQuery = "";
let activeOrderId = "";

const adminContent = document.querySelector("#adminContent");
const adminSearch = document.querySelector("#adminSearch");
const adminToday = document.querySelector("#adminToday");
const adminName = document.querySelector("#adminName");
const adminLogout = document.querySelector("#adminLogout");
const adminOrderModal = document.querySelector("#adminOrderModal");
const adminOrderModalBody = document.querySelector("#adminOrderModalBody");
const closeAdminOrderModal = document.querySelector("#closeAdminOrderModal");

const runtime = window.SoloRuntime;
const adminFeedback = ({ title = 'Periksa kembali', message, confirm = false, confirmLabel = 'Ya, Konfirmasi' }) => new Promise(resolve => {
  const dialog = document.createElement('dialog');
  dialog.className = 'admin-feedback-dialog';
  const heading = document.createElement('h2'); heading.textContent = title;
  const text = document.createElement('p'); text.textContent = message;
  const actions = document.createElement('div'); actions.className = 'admin-feedback-actions';
  if (confirm) {
    const cancel = document.createElement('button'); cancel.type = 'button'; cancel.className = 'btn btn-ghost'; cancel.textContent = 'Batal'; cancel.onclick = () => dialog.close(); actions.append(cancel);
  }
  const accept = document.createElement('button'); accept.type = 'button'; accept.className = 'btn btn-primary'; accept.textContent = confirm ? confirmLabel : 'Mengerti'; accept.onclick = () => dialog.close('confirmed'); actions.append(accept);
  dialog.append(heading, text, actions); dialog.setAttribute('aria-label', title);
  dialog.addEventListener('close', () => { const accepted = dialog.returnValue === 'confirmed'; dialog.remove(); resolve(accepted); }, { once: true });
  document.body.append(dialog); dialog.showModal();
});
const adminInput = ({ title, label, value = '', number = false, options }) => new Promise(resolve => {
  const dialog = document.createElement('dialog'); dialog.className = 'admin-feedback-dialog'; dialog.setAttribute('aria-label', title);
  const form = document.createElement('form');
  const heading = document.createElement('h2'); heading.textContent = title;
  const field = document.createElement('label'); field.textContent = label;
  const input = document.createElement(options ? 'select' : number ? 'input' : 'textarea');
  if (options) options.forEach(option => { const item = document.createElement('option'); item.value = option; item.textContent = option; input.append(item); });
  if (number) { input.type = 'number'; input.min = '1'; input.step = '1'; } else if (!options) { input.rows = 4; input.maxLength = 1000; }
  input.required = true; input.value = value;
  const actions = document.createElement('div'); actions.className = 'admin-feedback-actions';
  const cancel = document.createElement('button'); cancel.type = 'button'; cancel.className = 'btn btn-ghost'; cancel.textContent = 'Batal'; cancel.onclick = () => dialog.close();
  const save = document.createElement('button'); save.type = 'submit'; save.className = 'btn btn-primary'; save.textContent = 'Lanjutkan';
  actions.append(cancel, save); field.append(input); form.append(heading, field, actions); dialog.append(form);
  let result = null;
  form.onsubmit = event => { event.preventDefault(); if (!input.value.trim()) { input.setCustomValidity('Isian wajib diisi.'); input.reportValidity(); return; } result = input.value.trim(); dialog.close(); };
  input.oninput = () => input.setCustomValidity('');
  dialog.addEventListener('close', () => { dialog.remove(); resolve(result); }, { once: true });
  document.body.append(dialog); dialog.showModal(); input.focus();
});
const showError = (error) => adminFeedback({ message: error?.message || String(error) });
window.SoloFeedback = showError;
const readStorage = (key, fallback) => runtime.read(key, fallback);
const writeStorage = (key, value) => {
  runtime.write(key, value);
  return runtime.flush();
};
window.addEventListener("unhandledrejection", (event) => {
  event.preventDefault();
  showError(event.reason);
});
const money = (value) => new Intl.NumberFormat("id-ID", { style: "currency", currency: "IDR", maximumFractionDigits: 0 }).format(value);
const escapeHtml = (value = "") => String(value).replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll(">", "&gt;").replaceAll('"', "&quot;").replaceAll("'", "&#039;");
const nowText = () => new Intl.DateTimeFormat("id-ID", { weekday: "long", day: "2-digit", month: "long", year: "numeric" }).format(new Date());
const nowStamp = () => new Intl.DateTimeFormat("id-ID", { day: "2-digit", month: "short", year: "numeric", hour: "2-digit", minute: "2-digit" }).format(new Date());
const makeId = (prefix) => `${prefix}-${Date.now()}-${Math.random().toString(16).slice(2, 8)}`;
const slugify = (value) => value.toLowerCase().trim().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || `produk-${Date.now()}`;

const isBusinessCard = (product) => product.id === "kartu-nama";
const cardSettings = (product) => {
  const current = product.pricingVersion === 2 && product.pricingMode === "per-piece";
  const materialPrices = { "Art Carton 260 gsm": current ? product.price : 1500, "Art Carton 310 gsm": 1800, "Ivory 260 gsm": 2000, Linen: 2500, ...product.materialPrices };
  const finishingPrices = { "Tanpa laminasi": 0, Doff: 200, Glossy: 300, ...product.finishingPrices };
  for (const name of product.specificationOptions?.paper || []) if (!(name in materialPrices)) materialPrices[name] = null;
  for (const name of product.specificationOptions?.finish || []) if (!(name in finishingPrices)) finishingPrices[name] = null;
  return { pricingMode: "per-piece", pricingVersion: 2, packSize: 1, price: materialPrices["Art Carton 260 gsm"], materialPrices, finishingPrices, description: product.description ?? "Cetak berkualitas dengan desain profesional." };
};
const normalizeProducts = (items) => (Array.isArray(items) ? items : []).map((product, index) => ({
  ...product,
  id: product.id || `produk-${index + 1}`,
  name: product.name || "Produk Cetak",
  category: product.category || product.name || "Produk",
  price: Math.max(0, Number(product.price) || 0),
  rating: Math.min(5, Math.max(0, Number(product.rating) || 4.8)),
  sold: Math.max(0, Number(product.sold) || 0),
  art: product.art || defaultProducts[index % defaultProducts.length].art,
  ...(isBusinessCard(product) ? cardSettings(product) : {}),
}));

const getProducts = () => normalizeProducts(readStorage(productsKey, defaultProducts));
const saveProducts = (products) => writeStorage(productsKey, normalizeProducts(products));
const productById = (id) => getProducts().find((product) => product.id === id) || getProducts()[0];
const productThumb = product => productImageSource(product)
  ? `<div class="dash-product-thumb uploaded-product-image"><img src="${productImageSource(product)}" alt="${escapeHtml(product.name)}" /></div>`
  : `<div class="dash-product-thumb ${escapeHtml(product.art)}" aria-hidden="true"></div>`;
const normalizeStocks = (items) => (Array.isArray(items) ? items : []).map((stock, index) => ({
  id: stock.id || `stok-${index + 1}`,
  name: stock.name || "Bahan Cetak",
  unit: stock.unit || "unit",
  qty: Math.max(0, Number(stock.qty) || 0),
  min: Math.max(0, Number(stock.min) || 0),
  buyPrice: Math.max(0, Number(stock.buyPrice) || 0),
  status: stock.status || "Tersedia",
}));
const getStocks = () => normalizeStocks(readStorage(stockKey, []));
const saveStocks = (stocks) => writeStorage(stockKey, normalizeStocks(stocks));
const normalizeUsage = (items) => (Array.isArray(items) ? items : defaultStockUsage).map((item, index) => ({
  id: item.id || `pemakaian-${index + 1}`,
  orderId: item.orderId || "-",
  stockId: item.stockId || "",
  stockName: item.stockName || "Bahan Cetak",
  qty: Math.max(0, Number(item.qty) || 0),
  unit: item.unit || "unit",
  date: item.date || nowStamp(),
}));
const getStockUsage = () => normalizeUsage(readStorage(stockUsageKey, []));
const saveStockUsage = (usage) => writeStorage(stockUsageKey, normalizeUsage(usage));
const normalizeGateways = (items) => (Array.isArray(items) ? items : []).map((gateway, index) => ({
  ...gateway,
  id: gateway.id || `gateway-${index + 1}`,
  name: gateway.name || "Metode Pembayaran",
  type: gateway.type || "Manual",
  code: gateway.code || "-",
  status: gateway.status || "Aktif",
}));
const getGateways = () => withPaymentOptions(normalizeGateways(readStorage(gatewaysKey, defaultGateways)));
const saveGateways = (gateways) => writeStorage(gatewaysKey, normalizeGateways(gateways));
const paymentMethodOptions = (deliveryMethod = "") => {
  const activeGateways = getGateways()
    .filter((gateway) => gateway.status === "Aktif")
    .filter((gateway) => deliveryMethod !== "Dikirim" || gateway.name !== "Cash di Toko")
    .map((gateway) => gateway.name);
  return activeGateways;
};
const normalizeTestimonials = (items) => (Array.isArray(items) ? items : []).map((testimonial, index) => ({
  ...testimonial,
  id: testimonial.id || `testimoni-${index + 1}`,
  customer: testimonial.customer || "Pelanggan",
  orderId: testimonial.orderId || "-",
  product: testimonial.product || "Produk Cetak",
  rating: Math.min(5, Math.max(1, Number(testimonial.rating) || 5)),
  comment: testimonial.comment || "",
  date: testimonial.date || nowStamp(),
  status: testimonial.status || "Tampil",
}));
const getTestimonials = () => normalizeTestimonials(readStorage(testimonialsKey, []));
const saveTestimonials = (testimonials) => writeStorage(testimonialsKey, normalizeTestimonials(testimonials));
const normalizeAdminUsers = (items) => (Array.isArray(items) ? items : []).map((user, index) => ({
  id: user.id || `pengguna-${index + 1}`,
  name: user.name || user.full_name || "Pengguna",
  email: user.email || "-",
  role: user.role || "Operator",
  status: user.status || "Aktif",
  createdAt: user.createdAt || user.created_at || nowStamp(),
}));
const getAdminUsers = () => normalizeAdminUsers(readStorage(adminUsersKey, []));
const saveAdminUsers = (users) => writeStorage(adminUsersKey, normalizeAdminUsers(users));
const getReports = () => readStorage(reportsKey, []);
const saveReports = (reports) => writeStorage(reportsKey, reports);

const normalizeOrder = (order) => ({
  ...order,
  deliveryMethod: order.deliveryMethod || "Ambil di Toko",
  paymentMethod: order.paymentMethod || "Transfer Bank",
  paymentStatus: order.paymentStatus || "Menunggu Verifikasi DP",
  status: order.status || "Menunggu Konfirmasi",
  customerName: order.customerName || order.customer_name || "Pelanggan",
  phone: order.phone || order.customerPhone || "-",
  address: order.address || "-",
  designFile: order.designFile || order.fileName || "-",
  designStatus: order.designStatus || "Belum diterima",
  items: Array.isArray(order.items) && order.items.length ? order.items : [{ productId: productById(order.product)?.id || "kartu-nama", qty: 1, subtotal: Number(order.total) || 0 }],
});

const getOrders = () => readStorage(ordersKey, []).map(normalizeOrder);
const saveOrders = (orders) => writeStorage(ordersKey, orders);
const getUsers = () => readStorage(demoUsersKey, []).filter(user=>!user.role||user.role==='customer');
let adminNotifications = [];
const getNotifications = () => adminNotifications;
const saveNotifications = (notifications) => writeStorage(notificationsKey, notifications);

const orderTotals = (order) => {
  const discount = Math.max(0, Number(order.discount) || 0);
  const afterDiscount = Math.max(0, Number(order.afterDiscount ?? order.finalTotal ?? order.totalAfterDiscount ?? (Number(order.total) - discount)) || 0);
  const dp = Math.max(0, Number(order.dp ?? Math.ceil(afterDiscount * 0.5)) || 0);
  const paid = Math.max(0, Number(order.paidAmount) || 0);
  return { discount, afterDiscount, dp, paid, remaining: Math.max(0, afterDiscount - paid) };
};

const statusPill = (status) => `<span class="status-pill ${status.toLowerCase().replaceAll(" ", "-")}">${status}</span>`;
const paymentPill = (status) => `<span class="admin-payment-pill ${status.toLowerCase().replaceAll(" ", "-")}">${status}</span>`;
const statusOptions = ["Menunggu Konfirmasi", "Sedang Diproses", "Siap Diambil", "Dikirim", "Diterima", "Selesai", "Dibatalkan"];
const paymentOptions = ["Menunggu Konfirmasi", "Menunggu Verifikasi DP", "Sudah Bayar DP", "Menunggu Verifikasi Pelunasan", "DP Ditolak", "Pelunasan Ditolak", "Lunas", "Dibatalkan"];
const deliveryOptions = ["Ambil di Toko", "Dikirim"];

const notifyCustomer = async ({ type = "pesanan", title, message, orderId = "" }) => {
  if (!getOrders().some((order) => order.id === orderId)) throw new Error("Pilih pesanan penerima notifikasi.");
  await runtime.api('/api/admin/notify', { method: 'POST', body: { type, title, message, orderId } });
  await runtime.refresh();
  adminNotifications = await runtime.api('/api/admin/notifications');
};

const updateOrder = async (orderId, patch, shouldNotify = false) => {
  const orders = getOrders();
  const order = orders.find((item) => item.id === orderId);
  if (!order) return;
  const updated = { ...order, ...patch };
  const payload = adminOrderUpdate(readStorage(ordersKey, []), orderId, patch);
  await runtime.api('/api/state', { method: 'PUT', body: { key: ordersKey, value: payload } });
  await runtime.refresh();
  if (shouldNotify) {
    await notifyCustomer({
      type: patch.paymentStatus === "Lunas" ? "pembayaran" : "pesanan",
      title: patch.paymentStatus === "Lunas" ? "Pelunasan dikonfirmasi" : "Status pesanan diperbarui",
      message: patch.paymentStatus === "Lunas"
        ? `Pelunasan pesanan ${orderId} telah dikonfirmasi oleh admin.`
        : `Status pesanan ${orderId} diperbarui menjadi ${updated.status}.`,
      orderId,
    });
  }
  render();
};

const filteredOrders = () => {
  const query = searchQuery.toLowerCase();
  return getOrders().filter((order) => {
    const matchesFilter = activeOrderFilter === "Semua" || order.status === activeOrderFilter;
    const searchable = `${order.id} ${order.customerName} ${order.product} ${order.status} ${order.paymentStatus}`.toLowerCase();
    return matchesFilter && (!query || searchable.includes(query));
  });
};

const statData = () => {
  const orders = getOrders();
  const active = orders.filter((order) => !["Selesai", "Dibatalkan"].includes(order.status));
  const needPayment = orders.filter((order) => orderTotals(order).remaining > 0 && order.paymentStatus !== "Lunas" && order.paymentStatus !== "Dibatalkan");
  const revenue = orders.reduce((sum, order) => sum + orderTotals(order).paid, 0);
  return { orders, active, needPayment, revenue };
};

const adminSectionTitle = (title, action = "") => `
  <div class="admin-section-title">
    <div>
      <span>Solo Percetakan</span>
      <h1>${title}</h1>
    </div>
    ${action}
  </div>
`;

const nextOrderStatuses = (order) => {
  const totals = orderTotals(order);
  const next = {
    'Menunggu Konfirmasi': [...(totals.paid >= totals.dp ? ['Sedang Diproses'] : []), ...(runtime.user.role === 'admin' ? ['Dibatalkan'] : [])],
    'Sedang Diproses': order.deliveryMethod === 'Ambil di Toko' ? ['Siap Diambil'] : totals.remaining === 0 ? ['Dikirim'] : [],
    'Siap Diambil': totals.remaining === 0 ? ['Selesai'] : [],
    'Dikirim': ['Diterima'],
    'Diterima': ['Selesai'],
  };
  return [order.status, ...(next[order.status] || [])];
};
const orderRows = (orders, editable = true) => orders.map((order) => {
  const totals = orderTotals(order);
  return `
    <tr>
      <td><strong>${escapeHtml(order.id)}</strong><small>${escapeHtml(order.date)}</small>${order.source==='store'?'<small>Pesanan Toko</small>':''}</td>
      <td><strong>${escapeHtml(order.customerName)}</strong><small>${escapeHtml(order.phone)}</small></td>
      <td>${escapeHtml(order.product)}</td>
      <td>${escapeHtml(order.deliveryMethod === 'Dikirim' ? 'Dikirim ke Alamat' : 'Ambil di Toko')}</td>
      <td>${money(totals.afterDiscount)}</td>
      <td>${statusPill(order.status)}${order.productionCompletedAt && order.status === "Sedang Diproses" ? '<small>Barang selesai · Menunggu pelunasan</small>' : ""}</td>
      <td>${paymentPill(order.paymentStatus)}</td>
      <td class="admin-table-actions">
        ${editable && order.source !== "store" && order.status === "Sedang Diproses" && !order.productionProofId ? `<button class="btn btn-blue" type="button" data-action="finish-production" data-order="${order.id}">Unggah Bukti Selesai</button>` : ""}
        ${order.source==='store' && runtime.user.role==='admin'?`<button class="btn btn-blue" type="button" data-action="manage-store-order" data-order="${escapeHtml(order.id)}">Kelola Pesanan Toko</button>`:''}
        <button class="btn btn-ghost" type="button" data-action="open-order" data-order="${order.id}">Detail</button>
      </td>
    </tr>
  `;
}).join("");

const renderOverview = () => {
  const { orders, active, needPayment, revenue } = statData();
  const waiting = orders.filter((order) => order.status === "Menunggu Konfirmasi");
  const production = orders.filter((order) => order.status === "Sedang Diproses");
  const bestSellers = bestSellingProducts(readStorage(ordersKey, []), getProducts()).slice(0, 5);
  const highestSales = bestSellers[0]?.orderCount || 1;
  return `
    ${adminSectionTitle("Dashboard Admin")}
    <section class="admin-stat-grid">
      <article class="admin-metric admin-metric-orders"><svg class="admin-metric-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="5" y="4" width="14" height="17" rx="2"/><path d="M9 4V2h6v2M9 10h6M9 15h6"/></svg><span>Total Pesanan</span><strong>${orders.length}</strong><small>Semua pesanan pelanggan</small></article>
      <article class="admin-metric admin-metric-active"><svg class="admin-metric-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M21 12a9 9 0 1 1-3-6M21 3v6h-6M12 7v5l3 2"/></svg><span>Pesanan Aktif</span><strong>${active.length}</strong><small>Belum selesai atau batal</small></article>
      <article class="admin-metric admin-metric-payment"><svg class="admin-metric-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><rect x="3" y="5" width="18" height="14" rx="3"/><path d="M3 10h18M7 15h4"/></svg><span>Perlu Pelunasan</span><strong>${needPayment.length}</strong><small>Menunggu pembayaran akhir</small></article>
      <article class="admin-metric admin-metric-revenue"><svg class="admin-metric-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 20h16M6 16v-4M12 16V8M18 16V4"/></svg><span>Omzet Lunas</span><strong>${money(revenue)}</strong><small>Pesanan dengan status lunas</small></article>
      <article class="admin-metric admin-registered-count"><span>Pelanggan Terdaftar</span><strong>${getUsers().length}</strong></article>
    </section>

    <section class="admin-work-grid">
      <div class="admin-panel">
        <h2>Prioritas Hari Ini</h2>
        <div class="admin-priority-list">
          <button type="button" data-view="orders" data-filter="Menunggu Konfirmasi"><span>${waiting.length}</span><strong>Konfirmasi pesanan baru</strong><small>Cek DP dan kelengkapan desain.</small></button>
          <button type="button" data-view="orders" data-filter="Sedang Diproses"><span>${production.length}</span><strong>Produksi berjalan</strong><small>Pastikan estimasi selesai jelas.</small></button>
          <button type="button" data-view="payments"><span>${needPayment.length}</span><strong>Pelunasan menunggu</strong><small>Konfirmasi sebelum kirim atau serah terima.</small></button>
        </div>
      </div>
      <section class="admin-panel admin-bestsellers" aria-labelledby="bestSellersTitle">
        <div class="admin-panel-heading"><div><h2 id="bestSellersTitle">Produk Terlaris</h2><p>Produk yang paling sering dibeli pelanggan</p></div><button class="admin-view-all" type="button" data-view="reports">Lihat Laporan <span aria-hidden="true">→</span></button></div>
        ${bestSellers.length ? `<ol class="bestseller-list">${bestSellers.map((product,index)=>`<li><span class="bestseller-rank">${index+1}</span><div class="bestseller-product"><strong>${escapeHtml(product.name)}</strong><div class="bestseller-bar" aria-hidden="true"><i style="width:${Math.round(product.orderCount/highestSales*100)}%"></i></div></div><span class="bestseller-count"><strong>${product.orderCount}</strong><small>pesanan</small></span></li>`).join('')}</ol><p class="bestseller-note">Berdasarkan pesanan dengan DP atau pelunasan terverifikasi. Pesanan dibatalkan tidak dihitung. Satu produk dihitung sekali per pesanan.</p>` : `<div class="bestseller-empty"><strong>Belum ada produk terlaris</strong><p>Peringkat akan muncul setelah pembayaran pesanan diverifikasi.</p></div>`}
      </section>
      <div class="admin-panel">
        <div class="admin-panel-heading"><h2>Pesanan Terbaru</h2><button class="admin-view-all" type="button" data-view="orders">Lihat semua <span aria-hidden="true">→</span></button></div>
        <div class="admin-table-wrap">
          <table class="dash-table admin-table"><thead><tr><th>No. Pesanan</th><th>Pelanggan</th><th>Produk</th><th>Pengambilan</th><th>Total</th><th>Status</th><th>Pembayaran</th><th>Aksi</th></tr></thead><tbody>${orderRows(orders.slice(0, 5), false)}</tbody></table>
        </div>
      </div>
    </section>
  `;
};

const renderOrders = () => {
  const filters = ["Semua", ...statusOptions];
  const orders = filteredOrders();
  return `
    ${adminSectionTitle("Kelola Pesanan")} 
    <div class="dash-tabs admin-tabs">${filters.map((filter) => `<button class="${activeOrderFilter === filter ? "active" : ""}" type="button" data-action="filter-orders" data-filter="${filter}">${filter}</button>`).join("")}</div>
    <section class="admin-panel">
      <div class="admin-table-wrap">
        <table class="dash-table admin-table"><thead><tr><th>No. Pesanan</th><th>Pelanggan</th><th>Produk</th><th>Pengambilan</th><th>Total</th><th>Status</th><th>Pembayaran</th><th>Aksi</th></tr></thead><tbody>${orders.length ? orderRows(orders) : `<tr><td colspan="8">Tidak ada pesanan yang cocok.</td></tr>`}</tbody></table>
      </div>
    </section>
  `;
};

const renderPayments = () => {
  const orders = getOrders().filter((order) => order.paymentStatus !== "Dibatalkan");
  return `
    ${adminSectionTitle("Konfirmasi Pembayaran")}
    <section class="admin-panel">
      <div class="admin-payment-note">
        <strong>Aturan pelunasan</strong>
        <p>Pesanan dikirim hanya setelah pelunasan dikonfirmasi. Untuk ambil di toko, cash diperbolehkan saat pengambilan. Untuk pengiriman, cash tidak tersedia.</p>
      </div>
      <div class="admin-table-wrap">
        <table class="dash-table admin-table"><thead><tr><th>No. Pesanan</th><th>Pengambilan</th><th>Metode</th><th>Status</th><th>Sisa</th><th>Aksi</th></tr></thead><tbody>
          ${orders.map((order) => {
            const totals = orderTotals(order);
            const methods = paymentMethodOptions(order.deliveryMethod);
            return `<tr><td><strong>${order.id}</strong><small>${escapeHtml(order.customerName)}</small></td><td>${order.deliveryMethod}</td><td>${escapeHtml(order.paymentMethod)}</td><td>${paymentPill(order.paymentStatus)}</td><td><strong>${money(totals.remaining)}</strong></td><td class="admin-table-actions">${!["Menunggu Verifikasi DP", "Menunggu Verifikasi Pelunasan"].includes(order.paymentStatus) ? '' : `<button class="btn btn-primary" type="button" data-action="approve-payment" data-order="${order.id}">Konfirmasi ${order.paymentStatus === "Menunggu Verifikasi DP" ? "DP" : "Pelunasan"}</button><button class="btn btn-ghost btn-danger" type="button" data-action="reject-payment" data-order="${order.id}">Tolak Bukti</button>`}<button class="btn btn-ghost" type="button" data-action="open-order" data-order="${order.id}">Detail</button></td></tr>`;
          }).join("")}
        </tbody></table>
      </div>
    </section>
  `;
};

const variantPriceInputs = product => {
  const card=isBusinessCard(product);
  const config=card?cardSettings(product):variantConfig(product);
  const unit=card||product.quantityUnit==='pcs'||product.packSize===1?'pcs':'paket';
  return `<div data-variant-prices>${[['material',config.materialPrices,'Harga bahan'],['finishing',config.finishingPrices,'Tambahan finishing']].map(([kind,rates,label])=>Object.entries(rates).map(([name,value])=>`<label>${label}: ${escapeHtml(name)} (Rp/${unit})<input type="number" ${card?'data-card-rate':'data-variant-rate'}="${kind}" data-rate-name="${escapeHtml(name)}" min="${kind==='material'?1:0}" step="1" value="${value??''}" placeholder="Belum tersedia" /></label>`).join('')).join('')}</div>`;
};
const productEditorRows = () => getProducts().map((product) => `
  <article class="admin-product-editor" data-product-row="${product.id}">
    ${productThumb(product)}
    <label>Nama Produk <input data-product-input="name" value="${escapeHtml(product.name)}" /></label>
    <label>Kategori <input data-product-input="category" value="${escapeHtml(product.category)}" /></label>
    <label>Harga <input data-product-input="price" type="number" min="0" value="${product.price ?? ""}" /></label>
    <label>Isi per Paket (pcs) <input data-product-input="packSize" type="number" min="1" step="1" value="${isBusinessCard(product)?1:product.packSize || (['banner','poster'].includes(product.id)?1:100)}" ${isBusinessCard(product)?'readonly':''} /></label>
    ${variantPriceInputs(product)}
    <label>Ukuran Tersedia <input data-product-input="size" value="${escapeHtml((product.specificationOptions?.size || []).join(', '))}" placeholder="A4, A3" /></label>
    <label>Bahan Tersedia <input data-product-input="paper" value="${escapeHtml((product.specificationOptions?.paper || []).join(', '))}" placeholder="Art Paper 150 gsm" /></label>
    <label>Finishing Tersedia <input data-product-input="finish" value="${escapeHtml((product.specificationOptions?.finish || []).join(', '))}" placeholder="Tanpa laminasi, Doff" /></label>

    <div class="admin-product-actions"><button class="btn btn-ghost" type="button" data-action="upload-product-image" data-product="${product.id}">${productImageSource(product)?'Ganti Gambar':'Unggah Gambar'}</button></div>
    <div class="admin-product-actions">
      <button class="btn btn-blue" type="button" data-action="save-product" data-product="${product.id}">Simpan</button>
      <button class="btn btn-ghost btn-danger" type="button" data-action="delete-product" data-product="${product.id}">Hapus</button>
    </div>
  </article>
`).join("");

const editReadyDesign = (productId,designId) => new Promise(resolve=>{
  const products=getProducts();if(!products.length){showError(new Error('Tambahkan produk dasar terlebih dahulu.'));resolve();return;}
  const original=products.find(p=>p.id===productId)||products[0];
  const existing=readyDesigns(original).find(d=>d.id===designId);
  const dialog=document.createElement('dialog');dialog.className='ready-design-dialog';
  dialog.innerHTML=`<form class="admin-form"><h2>${existing?'Edit':'Tambah'} Desain Siap Cetak</h2>
    <label>Produk / Kategori<select name="product" ${existing?'disabled':''}>${products.map(p=>`<option value="${p.id}" ${p.id===original.id?'selected':''}>${escapeHtml(p.name)}</option>`).join('')}</select></label>
    <label>Nama Desain<input name="name" maxlength="100" required value="${escapeHtml(existing?.name||'')}" placeholder="Contoh: Brosur Promosi Biru" /></label>
    <label>Ukuran<input name="size" required value="${escapeHtml(existing?.specifications?.size||'')}" /></label>
    <label>Bahan<select name="paper"></select></label><label>Finishing<select name="finish"></select></label>
    <label>Jumlah <input name="qty" type="number" min="1" max="100000" required value="${existing?.qty||1}" /></label>
    <label>File Desain<input name="file" type="file" accept=".pdf,.jpg,.jpeg,.png" ${existing?'':'required'} /></label>
    <small>${escapeHtml(existing?.generated?'Desain bawaan tersedia. Unggah file jika ingin menggantinya.':existing?.fileName||'PDF, JPG atau PNG, maksimal 10 MB. Desain ini dapat digunakan pelanggan untuk mencetak.')}</small>
    <label><input name="enabled" type="checkbox" ${existing?.enabled===false?'':'checked'} /> Tampilkan di katalog</label>
    <p data-ready-error role="alert"></p><div class="admin-product-actions"><button class="btn btn-ghost" type="button" data-cancel>Batal</button><button class="btn btn-primary" type="submit">Simpan Desain</button></div></form>`;
  const form=dialog.querySelector('form');
  const refreshOptions=()=>{const p=products.find(p=>p.id===form.elements.product.value);const config=isBusinessCard(p)?cardSettings(p):variantConfig(p);
    for(const [key,rates] of [['paper',config.materialPrices],['finish',config.finishingPrices]]){
      form.elements[key].innerHTML=Object.entries(rates).filter(([,rate])=>rate!=null).map(([name,rate])=>`<option value="${escapeHtml(name)}">${escapeHtml(name)} · ${money(rate)}</option>`).join('');
      if(existing?.specifications?.[key])form.elements[key].value=existing.specifications[key];
    }
    if(!existing)form.elements.size.value=isBusinessCard(p)?'9 x 5.5 cm':p.specificationOptions?.size?.[0]||'A4';
  };
  form.elements.product.onchange=refreshOptions;refreshOptions();
  dialog.querySelector('[data-cancel]').onclick=()=>dialog.close();
  dialog.onclose=()=>{dialog.remove();resolve();};
  form.onsubmit=async event=>{event.preventDefault();const button=form.querySelector('[type="submit"]');button.disabled=true;
    try{
      const product=getProducts().find(p=>p.id===form.elements.product.value);
      const design={id:existing?.id||crypto.randomUUID(),name:form.elements.name.value.trim(),qty:Number(form.elements.qty.value),specifications:{size:form.elements.size.value.trim(),paper:form.elements.paper.value,finish:form.elements.finish.value,...(isBusinessCard(product)?{width:9,height:5.5,orientation:'horizontal'}:{})},enabled:form.elements.enabled.checked,fileId:existing?.fileId,fileName:existing?.fileName,generated:existing?.generated===true};
      if(!design.name||!design.specifications.size)throw new Error('Lengkapi nama dan ukuran desain.');
      quoteItem(product,{qty:design.qty,specifications:design.specifications,pricingVersion:isBusinessCard(product)?2:undefined});
      const file=form.elements.file.files?.[0];
      if(file){if(!file.size||file.size>10485760)throw new Error('Berkas maksimal 10 MB.');const data=await new Promise((resolve,reject)=>{const reader=new FileReader();reader.onload=()=>resolve(reader.result);reader.onerror=()=>reject(new Error('Berkas gagal dibaca.'));reader.readAsDataURL(file);});const upload=await runtime.api('/api/uploads',{method:'POST',body:{name:file.name,type:file.type,data}});design.fileId=upload.id;design.fileName=file.name;design.generated=false;}
      if(!design.fileId && !design.generated)throw new Error('Unggah file desain terlebih dahulu.');
      await saveProducts(getProducts().map(p=>p.id===product.id?{...p,readyDesigns:[...readyDesigns(p).filter(d=>d.id!==design.id),design]}:p));
      dialog.close();render();
    }catch(error){form.querySelector('[data-ready-error]').textContent=error.message;}finally{button.disabled=false;}
  };
  document.body.append(dialog);dialog.showModal();
});

const renderProducts = () => `
  ${adminSectionTitle("Kelola Produk")}
  <section class="admin-panel ready-catalog-panel">
    <div class="admin-ready-heading"><div><h2>Produk Siap Cetak</h2><p>Kelola desain siap cetak terpisah dari produk pesanan custom.</p></div><button class="btn btn-primary" type="button" data-action="add-ready">Tambah Desain</button></div>
    <div class="admin-ready-list">${getProducts().flatMap(p=>readyDesigns(p).map(d=>`<article class="admin-ready-item"><div><h3>${escapeHtml(d.name || p.name)}</h3><p>${escapeHtml(p.category)} · ${escapeHtml(d.specifications?.size)} · ${escapeHtml(d.specifications?.paper)} · ${escapeHtml(d.specifications?.finish)}</p><p>${d.qty} ${isBusinessCard(p)?'pcs':'paket'} · ${escapeHtml(d.fileName)} · ${d.enabled?'Aktif':'Nonaktif'}</p></div><div class="admin-product-actions"><button type="button" class="btn btn-blue" data-action="edit-ready" data-product="${p.id}" data-design="${escapeHtml(d.id)}">Edit</button><button type="button" class="btn btn-ghost btn-danger" data-action="delete-ready" data-product="${p.id}" data-design="${escapeHtml(d.id)}">Hapus</button></div></article>`)).join('') || '<p>Belum ada desain dari admin. Tekan Tambah Desain untuk menambahkan produk siap cetak.</p>'}</div>
  </section>
  <section class="admin-products-layout">
    <div class="admin-panel">
      <h2>Daftar Produk</h2>
      <div class="admin-product-grid">${productEditorRows()}</div>
    </div>
    <form class="admin-panel admin-form" id="adminProductForm">
      <h2>Tambah Produk</h2><p class="product-form-help">Lengkapi informasi, ukuran, bahan, dan finishing. Harga bahan dan biaya finishing diisi per pcs. Harga paket isi 100 pcs dihitung otomatis.</p>
      <label>Nama Produk <input id="newProductName" maxlength="100" required placeholder="Contoh: Notebook & Agenda" /></label>
      <label>Kategori <input id="newProductCategory" list="productCategoryChoices" maxlength="100" required placeholder="Pilih atau ketik kategori" /><datalist id="productCategoryChoices">${[...new Set(getProducts().map(p=>p.category).filter(Boolean))].map(category=>`<option value="${escapeHtml(category)}"></option>`).join('')}</datalist></label>
      <div class="new-product-unit-prices"><label>Harga per pcs (Rp)<input id="newProductPrice" type="number" min="1" max="99999999" step="1" required placeholder="Contoh: 450" /></label><label>Harga per Paket (100 pcs)<input id="newProductPackagePrice" readonly placeholder="Otomatis dari harga pcs" /><small>1 paket = 100 pcs. Harga paket dihitung otomatis.</small></label></div>
      <label>Deskripsi Produk<textarea id="newProductDescription" maxlength="2000" rows="3" placeholder="Jelaskan kegunaan, isi paket, dan ketentuan cetak"></textarea></label>
      <label>Pilihan Ukuran<textarea id="newProductSizes" rows="2" required placeholder="Satu ukuran per baris, contoh: A4"></textarea><small>Ukuran pertama menjadi pilihan awal pelanggan.</small></label>
      <fieldset class="new-product-rates"><legend>Bahan dan Harga</legend><p>Harga penuh per pcs untuk setiap bahan. Paket isi 100 pcs mengikuti tarif ini.</p><div data-new-materials><div class="new-rate-row"><input aria-label="Nama bahan" data-rate-name maxlength="50" required placeholder="Nama bahan"><input aria-label="Harga bahan" data-rate-price type="number" min="1" max="9999999999" step="1" required placeholder="Harga (Rp)"><button type="button" class="btn btn-ghost" data-remove-new-rate>Hapus</button></div></div><button type="button" class="btn btn-ghost" data-add-new-rate="materials">Tambah Bahan</button></fieldset>
      <fieldset class="new-product-rates"><legend>Finishing dan Biaya Tambahan</legend><p>Biaya tambahan per pcs. Gunakan 0 untuk tanpa finishing.</p><div data-new-finishes><div class="new-rate-row"><input aria-label="Nama finishing" data-rate-name maxlength="50" required value="Tanpa finishing"><input aria-label="Biaya finishing" data-rate-price type="number" min="0" max="9999999999" step="1" required value="0"><button type="button" class="btn btn-ghost" data-remove-new-rate>Hapus</button></div></div><button type="button" class="btn btn-ghost" data-add-new-rate="finishes">Tambah Finishing</button></fieldset>

      <label>Unggah Gambar (opsional)<input id="newProductImage" type="file" accept=".jpg,.jpeg,.png,.webp" /><small>JPG, PNG atau WebP, maksimal 10 MB.</small></label>
      <button class="btn btn-primary" type="submit">Tambah Produk</button>

    </form>
  </section>
`;

const renderCustomers = () => {
  const users = getUsers();
  const fallbackUsers = users;
  return `
    ${adminSectionTitle("Data Pelanggan")}<p>${users.length} pelanggan terdaftar, termasuk yang belum memiliki pesanan.</p>
    <section class="admin-panel">
      <div class="admin-table-wrap">
        <table class="dash-table admin-table"><thead><tr><th>Nama</th><th>Email</th><th>No. Telepon</th><th>Total Pesanan</th><th>Terdaftar</th><th>Status</th><th>Aksi</th></tr></thead><tbody>
          ${fallbackUsers.map((user) => {
            const orderCount = getOrders().filter((order) => order.customerId === user.id).length;
            return `<tr><td><strong>${escapeHtml(user.full_name || user.name || "Pelanggan")}</strong></td><td>${escapeHtml(user.email || "-")}</td><td>${escapeHtml(user.phone || "-")}</td><td>${orderCount}</td><td>${user.created_at ? new Date(user.created_at).toLocaleDateString("id-ID") : "-"}</td><td>${escapeHtml(user.status||'Aktif')}</td><td class="admin-table-actions">${runtime.user?.role==='admin'?`<button type="button" class="btn btn-ghost" data-action="customer-status" data-customer="${escapeHtml(user.id)}">${user.status==='Nonaktif'?'Aktifkan':'Nonaktifkan'}</button>`:'Hanya admin'}</td></tr>`;
          }).join("")}
        </tbody></table>
      </div>
    </section>
  `;
};

const renderStock = () => {
  const stocks = getStocks();
  const usage = getStockUsage();
  const lowStock = stocks.filter((stock) => stock.qty <= stock.min);
  return `
    ${adminSectionTitle("Stok Bahan", `<span class="admin-action-note">${lowStock.length} bahan perlu dicek</span>`)}
    <section class="admin-products-layout">
      <div class="admin-panel">
        <h2>Daftar Stok Bahan</h2>
        <div class="admin-table-wrap">
          <table class="dash-table admin-table"><thead><tr><th>Bahan</th><th>Satuan</th><th>Stok</th><th>Minimal</th><th>Harga Beli</th><th>Status</th><th>Aksi</th></tr></thead><tbody>
            ${stocks.map((stock) => `<tr data-stock-row="${stock.id}">
              <td><strong>${escapeHtml(stock.name)}</strong><small>${stock.id}</small></td>
              <td><input data-stock-input="unit" value="${escapeHtml(stock.unit)}" /></td>
              <td><input data-stock-input="qty" type="number" min="0" value="${stock.qty}" /></td>
              <td><input data-stock-input="min" type="number" min="0" value="${stock.min}" /></td>
              <td><input data-stock-input="buyPrice" type="number" min="0" value="${stock.buyPrice}" /></td>
              <td><select data-stock-input="status"><option ${stock.status === "Tersedia" ? "selected" : ""}>Tersedia</option><option ${stock.status === "Stok Menipis" ? "selected" : ""}>Stok Menipis</option><option ${stock.status === "Habis" ? "selected" : ""}>Habis</option></select></td>
              <td class="admin-table-actions"><button class="btn btn-blue" type="button" data-action="save-stock" data-stock="${stock.id}">Simpan</button><button class="btn btn-ghost" type="button" data-action="use-stock" data-stock="${stock.id}">Catat Pakai</button></td>
            </tr>`).join("")}
          </tbody></table>
        </div>
      </div>
      <div class="admin-side-stack">
        <form class="admin-panel admin-form" id="adminStockForm">
          <h2>Tambah Bahan</h2>
          <label>Nama Bahan <input id="newStockName" required placeholder="Contoh: HVS 100 gsm" /></label>
          <label>Satuan <input id="newStockUnit" required placeholder="lembar / meter / botol" /></label>
          <label>Jumlah Stok <input id="newStockQty" type="number" min="0" required placeholder="500" /></label>
          <label>Stok Minimum <input id="newStockMin" type="number" min="0" required placeholder="100" /></label>
          <label>Harga Beli <input id="newStockPrice" type="number" min="0" required placeholder="1200" /></label>
          <button class="btn btn-primary" type="submit">Tambah Bahan</button>
        </form>
        <div class="admin-panel">
          <h2>Riwayat Pemakaian Bahan</h2>
          <div class="admin-compact-list">
            ${usage.slice(0, 6).map((item) => `<article><strong>${escapeHtml(item.stockName)}</strong><span>${item.qty} ${escapeHtml(item.unit)} untuk ${escapeHtml(item.orderId)}</span><small>${escapeHtml(item.date)}</small></article>`).join("")}
          </div>
        </div>
      </div>
    </section>
  `;
};

const renderGateways = () => `
  ${adminSectionTitle("Payment Gateway")}
  <section class="admin-products-layout">
    <div class="admin-panel">
      <h2>Metode Pembayaran Aktif</h2>
      <div class="admin-table-wrap">
        <table class="dash-table admin-table"><thead><tr><th>Gateway</th><th>Jenis</th><th>Kode / Rekening</th><th>Status</th><th>Aksi</th></tr></thead><tbody>
          ${getGateways().map((gateway) => `<tr data-gateway-row="${gateway.id}">
            <td><strong>${escapeHtml(gateway.name)}</strong><small>${gateway.id}</small></td>
            <td><input data-gateway-input="type" value="${escapeHtml(gateway.type)}" /></td>
            <td><input data-gateway-input="code" value="${escapeHtml(gateway.code)}" /></td>
            <td><select data-gateway-input="status"><option ${gateway.status === "Aktif" ? "selected" : ""}>Aktif</option><option ${gateway.status === "Nonaktif" ? "selected" : ""}>Nonaktif</option></select></td>
            <td class="admin-table-actions"><button class="btn btn-blue" type="button" data-action="save-gateway" data-gateway="${gateway.id}">Simpan</button><button class="btn btn-ghost" type="button" data-action="check-gateway" data-gateway="${gateway.id}">Cek Status</button></td>
          </tr>`).join("")}
        </tbody></table>
      </div>
      <p class="admin-copy">Isi nomor rekening atau nomor e-wallet beserta nama pemilik pada kolom Kode / Rekening, lalu pilih Aktif dan Simpan. BCA, BRI, BNI, Mandiri, ShopeePay, OVO, dan GoPay dapat diatur di sini. Jangan gunakan nomor contoh. Cash tidak ditampilkan untuk pengiriman.</p>
    </div>
    <form class="admin-panel admin-form" id="adminGatewayForm">
      <h2>Tambah Gateway</h2>
      <label>Nama Gateway <input id="newGatewayName" required placeholder="Contoh: Virtual Account" /></label>
      <label>Jenis <input id="newGatewayType" required placeholder="Transfer / E-Wallet / QR" /></label>
      <label>Kode / Rekening <input id="newGatewayCode" required placeholder="Kode pembayaran" /></label>
      <button class="btn btn-primary" type="submit">Tambah Gateway</button>
    </form>
  </section>
`;

const renderTestimonials = () => `
  ${adminSectionTitle("Kelola Testimoni")}
  <section class="admin-notification-layout">
    <div class="admin-panel">
      <h2>Daftar Testimoni</h2>
      <div class="admin-testimonial-list">
        ${getTestimonials().map((testimonial) => `<article data-testimonial-row="${testimonial.id}">
          <div><strong>${escapeHtml(testimonial.customer)}</strong><small>${escapeHtml(testimonial.orderId)} - ${escapeHtml(testimonial.product)}</small></div>
          <p><span class="stars">${"★".repeat(testimonial.rating)}${"☆".repeat(5 - testimonial.rating)}</span> ${escapeHtml(testimonial.comment)}</p>
          <div class="admin-inline-actions"><select data-testimonial-input="status"><option ${testimonial.status === "Tampil" ? "selected" : ""}>Tampil</option><option ${testimonial.status === "Disembunyikan" ? "selected" : ""}>Disembunyikan</option></select><button class="btn btn-blue" type="button" data-action="save-testimonial" data-testimonial="${testimonial.id}">Simpan</button><button class="btn btn-ghost btn-danger" type="button" data-action="delete-testimonial" data-testimonial="${testimonial.id}">Hapus</button></div>
        </article>`).join("")}
      </div>
    </div>
  </section>
`;

const renderUsers = () => {
  const customers = getUsers();
  const fallbackCustomers = customers;
  return `
    ${adminSectionTitle("Pengguna Sistem")}
    <section class="admin-products-layout">
      <div class="admin-panel">
        <h2>Admin dan Operator</h2>
        <div class="admin-table-wrap">
          <table class="dash-table admin-table"><thead><tr><th>Nama</th><th>Email</th><th>Role</th><th>Status</th><th>Terdaftar</th><th>Aksi</th></tr></thead><tbody>
            ${getAdminUsers().map((user) => `<tr data-admin-user-row="${user.id}"><td><strong>${escapeHtml(user.name)}</strong></td><td>${escapeHtml(user.email)}</td><td><select data-admin-user-input="role"><option ${user.role.toLowerCase() === "admin" ? "selected" : ""}>Admin</option><option ${user.role.toLowerCase() === "operator" ? "selected" : ""}>Operator</option></select></td><td><select data-admin-user-input="status"><option ${user.status === "Aktif" ? "selected" : ""}>Aktif</option><option ${user.status === "Nonaktif" ? "selected" : ""}>Nonaktif</option></select></td><td>${escapeHtml(user.createdAt)}</td><td><button class="btn btn-blue" type="button" data-action="save-admin-user" data-admin-user="${user.id}">Simpan</button></td></tr>`).join("")}
          </tbody></table>
        </div>
      </div>
      <div class="admin-side-stack">
        <form class="admin-panel admin-form" id="adminUserForm">
          <h2>Tambah Pengguna</h2>
          <label>Nama <input id="newAdminUserName" required placeholder="Nama admin/operator" /></label>
          <label>Email <input id="newAdminUserEmail" type="email" required placeholder="email@domain.com" /></label>
          <label>Password <input id="newAdminUserPassword" type="password" minlength="6" required autocomplete="new-password" /></label>
          <label>Role <select id="newAdminUserRole"><option>Operator</option><option>Admin</option></select></label>
          <button class="btn btn-primary" type="submit">Tambah Pengguna</button>
        </form>
        <div class="admin-panel">
          <h2>Pelanggan Terdaftar</h2>
          <div class="admin-compact-list">
            ${fallbackCustomers.map((user) => `<article><strong>${escapeHtml(user.full_name || user.name || "Pelanggan")}</strong><span>${escapeHtml(user.email || "-")} - ${escapeHtml(user.phone || "-")}</span><small>${user.created_at ? new Date(user.created_at).toLocaleDateString("id-ID") : "-"}</small></article>`).join("")}
          </div>
        </div>
      </div>
    </section>
  `;
};

const renderNotifications = () => `
  ${adminSectionTitle("Kirim Notifikasi ke Pelanggan")}
  <section class="admin-notification-layout">
    <form class="admin-panel admin-form" id="adminNotificationForm">
      <h2>Kirim Notifikasi</h2>
      <label>Jenis <select id="notifType"><option value="pesanan">Pesanan</option><option value="pembayaran">Pembayaran</option><option value="promo">Promo</option></select></label>
      <label>Judul <input id="notifTitle" required placeholder="Contoh: Pesanan siap diambil" /></label>
      <label>No. Pesanan <select id="notifOrder" required>${getOrders().map((order) => `<option value="${order.id}">${order.id}</option>`).join("")}</select></label>
      <label>Pesan <textarea id="notifMessage" required placeholder="Tulis pesan yang akan tampil di dashboard pelanggan."></textarea></label>
      <button class="btn btn-primary" type="submit">Kirim Notifikasi</button>
    </form>
    <div class="admin-panel">
      <h2>Riwayat Notifikasi</h2>
      <div class="admin-notification-list">
        ${getNotifications().map((notification) => `<article class="admin-notification-entry ${notification.read ? 'is-read' : 'is-unread'}"><div class="admin-notification-meta"><span>${escapeHtml(notification.type)}</span><small class="notification-read-label"><i aria-hidden="true"></i>${notification.read ? 'Dibaca pelanggan' : 'Belum dibaca pelanggan'}</small></div><strong>${escapeHtml(notification.title)}</strong><p>${escapeHtml(notification.message)}</p><small>${escapeHtml(reportTimestamp(notification.date))}</small><button class="btn btn-ghost" type="button" data-action="delete-notification" data-notification="${notification.id}">Hapus</button></article>`).join("")}
      </div>
    </div>
  </section>
`;

const currentReportMonth=new Date().toLocaleDateString('sv-SE',{timeZone:'Asia/Jakarta'}).slice(0,7);
let reportStart=currentReportMonth+'-01';
let reportEnd=new Date(Number(currentReportMonth.slice(0,4)),Number(currentReportMonth.slice(5)),0,12).toLocaleDateString('sv-SE');
const reportRange=()=>({start:reportStart,end:reportEnd});
const reportOrders = () => getOrders().filter(order=>{
 const date=new Date(order.createdAt||order.created_at||order.date);
 if(Number.isNaN(date.getTime()))return false;
 const day=date.toLocaleDateString('sv-SE',{timeZone:'Asia/Jakarta'});
 return day>=reportStart&&day<=reportEnd;
});
const reportTimestamp = value => {
  if(!value)return 'Belum tercatat';
  const date=new Date(value);
  return Number.isNaN(date.getTime())?'Belum tercatat':date.toLocaleString('id-ID',{day:'numeric',month:'long',year:'numeric',hour:'2-digit',minute:'2-digit',hour12:false,timeZone:'Asia/Jakarta'})+' WIB';
};
const renderReports = () => {
  const orders = reportOrders();
  const reports = getReports();
  const byStatus = statusOptions.map((status) => ({ status, count: orders.filter((order) => order.status === status).length }));
  const byCategory = getProducts().map((product) => {
    const related = orders.filter((order) => order.items.some((item) => item.productId === product.id));
    return { product, count: related.length, total: related.reduce((sum, order) => sum + order.items.filter((item) => item.productId === product.id).reduce((subtotal, item) => subtotal + (Number(item.subtotal) || 0), 0), 0) };
  });
  const customProducts=new Map();
  for(const order of orders)for(const item of order.items)if(item.productId==='store-custom'){
    const key=String(item.productName||'Produk Custom').trim().toLowerCase();
    const entry=customProducts.get(key)||{product:{name:item.productName||'Produk Custom'},count:0,total:0,orders:new Set()};
    if(!entry.orders.has(order.id)){entry.count++;entry.orders.add(order.id);}
    entry.total+=Number(item.subtotal)||0;customProducts.set(key,entry);
  }
  byCategory.push(...customProducts.values());
  const billable = orders.filter(order => order.status !== 'Dibatalkan');
  const totalBilled = billable.reduce((sum,order)=>sum+orderTotals(order).afterDiscount,0);
  const totalPaid = billable.reduce((sum,order)=>sum+orderTotals(order).paid,0);
  const remaining = billable.reduce((sum,order)=>sum+orderTotals(order).remaining,0);
  const periodLabel = [reportStart,reportEnd].map(day=>new Date(day+'T12:00:00+07:00').toLocaleDateString('id-ID',{day:'numeric',month:'long',year:'numeric',timeZone:'Asia/Jakarta'})).join(' - ');
  const transactionsByDate=new Map();
  const displayedOrders=orders;
  for(const order of [...displayedOrders].sort((a,b)=>new Date(b.createdAt||b.date)-new Date(a.createdAt||a.date))){
    const date=new Date(order.createdAt||order.date);
    const label=Number.isNaN(date.getTime())?'Tanggal tidak tersedia':date.toLocaleDateString('id-ID',{day:'numeric',month:'long',year:'numeric',timeZone:'Asia/Jakarta'});
    if(!transactionsByDate.has(label))transactionsByDate.set(label,[]);
    transactionsByDate.get(label).push(order);
  }
  byCategory.sort((a,b)=>b.count-a.count || b.total-a.total);
  return `
    ${adminSectionTitle("Laporan Usaha", '<div class="admin-action-row"><button class="btn btn-blue" type="button" data-action="create-report">Buat Laporan</button><button class="btn btn-primary" type="button" data-action="export-orders">Ekspor Laporan</button></div>')}
    <section class="admin-report-toolbar"><div><span class="admin-report-eyebrow">RINGKASAN PERIODE</span><h2>${escapeHtml(periodLabel)}</h2></div><div class="report-range-fields"><label>Dari tanggal<input type="date" id="adminReportStart" value="${reportStart}" max="${reportEnd}" required /></label><label>Sampai tanggal<input type="date" id="adminReportEnd" value="${reportEnd}" min="${reportStart}" required /></label></div></section>
    <section class="admin-report-summary" aria-label="Ringkasan laporan">
      <article><span>Total Pesanan</span><strong>${orders.length}</strong><small>${orders.filter(o=>o.status==='Selesai').length} selesai · ${orders.filter(o=>o.status==='Dibatalkan').length} dibatalkan</small></article>
      <article><span>Total Tagihan</span><strong>${money(totalBilled)}</strong><small>Pesanan selain dibatalkan</small></article>
      <article class="report-paid"><span>Pembayaran Terverifikasi</span><strong>${money(totalPaid)}</strong><small>DP dan pelunasan terkonfirmasi</small></article>
      <article class="report-outstanding"><span>Sisa Tagihan</span><strong>${money(remaining)}</strong><small>Pesanan selain dibatalkan</small></article>
    </section>
    <section class="admin-report-grid">
      <div class="admin-panel admin-report-status"><div class="admin-panel-heading"><h2>Status Pesanan</h2><span class="report-total-badge">${orders.length} pesanan</span></div>${byStatus.map((item,index) => `<div class="report-status-item"><div><span><i class="report-status-dot tone-${index}" aria-hidden="true"></i>${escapeHtml(item.status)}</span><strong>${item.count}<small>${orders.length ? Math.round(item.count/orders.length*100) : 0}%</small></strong></div><div class="report-progress" aria-hidden="true"><i class="tone-${index}" style="width:${orders.length ? item.count/orders.length*100 : 0}%"></i></div></div>`).join("")}</div>
      <div class="admin-panel admin-report-performance"><div class="admin-panel-heading"><h2>Performa Produk</h2><span class="report-total-badge">${byCategory.length} produk</span></div><div class="report-product-header"><span>Produk</span><span>Pesanan</span><span>Nilai Pesanan</span></div>${byCategory.map((item,index) => `<div class="report-product-item"><div><span class="report-product-rank">${String(index+1).padStart(2,'0')}</span><strong>${escapeHtml(item.product.name)}</strong></div><span>${item.count}</span><strong>${money(item.total)}</strong></div>`).join("")}</div>
    </section>
    <section class="admin-panel report-transactions">
      <div class="admin-panel-heading"><div><h2>Rincian Transaksi</h2></div><span class="report-total-badge">${displayedOrders.length} / ${orders.length} pesanan</span></div>

      ${transactionsByDate.size?[...transactionsByDate].map(([date,entries])=>`<section class="report-day"><div class="report-transaction-list">${entries.map(order=>{const totals=orderTotals(order);const completedAt=order.completedAt||[...(order.statusHistory||[])].reverse().find(entry=>entry.status==='Selesai')?.at;return `<article class="report-transaction"><div class="report-customer"><strong>${escapeHtml(order.customerName||'Pelanggan')}</strong><small>${escapeHtml(order.id)}</small><p>${escapeHtml(order.items.map(item=>`${item.productName||item.productId} - ${item.qty} ${item.quantityUnit||'paket'}`).join(', '))}</p><small>${escapeHtml(order.paymentMethod||'Belum tercatat')}</small></div><dl class="report-amounts"><div><dt>Total Tagihan</dt><dd>${money(totals.afterDiscount)}</dd></div><div><dt>Pembayaran Terverifikasi</dt><dd>${money(totals.paid)}</dd></div><div><dt>Sisa Tagihan</dt><dd>${money(totals.remaining)}</dd></div></dl><div class="report-transaction-status"><span class="report-state-badge ${order.status==='Selesai'?'is-complete':''}">${escapeHtml(order.status)}</span><small>${escapeHtml(order.paymentStatus)}</small><dl class="report-transaction-dates"><div><dt>Dipesan</dt><dd>${escapeHtml(reportTimestamp(order.createdAt||order.date))}</dd></div><div><dt>Selesai pada</dt><dd>${order.status==='Selesai'?escapeHtml(reportTimestamp(completedAt)):'Belum selesai'}</dd></div></dl></div></article>`;}).join('')}</div></section>`).join(''):'<p class="report-empty">Belum ada transaksi pada periode ini.</p>'}
    </section>
    <section class="admin-panel">
      <h2>Arsip Laporan</h2>
      <div class="admin-table-wrap">
        <table class="dash-table admin-table"><thead><tr><th>No. Laporan</th><th>Jenis</th><th>Periode</th><th>Ringkasan</th><th>Dibuat</th></tr></thead><tbody>
          ${reports.length ? reports.map((report) => `<tr><td><strong>${escapeHtml(report.id)}</strong></td><td>${escapeHtml(report.type)}</td><td>${escapeHtml(report.period)}</td><td>${escapeHtml(report.summary)}</td><td>${escapeHtml(reportTimestamp(report.createdAt))}</td></tr>`).join("") : `<tr><td colspan="5">Belum ada laporan tersimpan. Tekan tombol Buat Laporan untuk membuat arsip.</td></tr>`}
        </tbody></table>
      </div>
    </section>
  `;
};

const renderSettings = () => {
  const session = runtime.user || {};
  const users = [...new Map([...getUsers(), ...getAdminUsers()].filter(user => user.id !== session.id && String(user.role || 'customer').toLowerCase() !== 'admin').map(user=>[user.id,user])).values()];
  return `
    ${adminSectionTitle("Pengaturan Admin")}
    <section class="admin-settings-layout">
      <section class="admin-panel admin-account-card">
        <div class="admin-settings-heading"><span class="settings-icon" aria-hidden="true">${escapeHtml((session.name || 'Admin').charAt(0).toUpperCase())}</span><div><h2>Informasi Akun</h2><span class="settings-role">${session.role === 'admin' ? 'Administrator' : 'Operator'}</span></div></div>
        <dl class="settings-account-details"><div><dt>Nama</dt><dd>${escapeHtml(session.name || "Admin Solo Percetakan")}</dd></div><div><dt>Email</dt><dd>${escapeHtml(session.email || '')}</dd></div><div><dt>Login Terakhir</dt><dd>${session.logged_in_at ? escapeHtml(new Date(session.logged_in_at).toLocaleString('id-ID',{timeZone:'Asia/Jakarta'})) : '—'}</dd></div></dl>
        <div class="settings-account-footer"><button class="btn btn-ghost settings-signout" type="button" data-action="logout-admin">Keluar dari Akun</button></div>
      </section>
      <div class="admin-security-stack">
        <section class="admin-panel admin-security-card">
          <div class="admin-settings-heading"><svg class="settings-icon" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" aria-hidden="true"><rect x="5" y="10" width="14" height="11" rx="2"/><path d="M8 10V7a4 4 0 0 1 8 0v3M12 14v3"/></svg><div><h2>Ganti Password Admin</h2><span class="settings-subtitle">Keamanan akun Anda</span></div></div>
          <form id="adminPasswordForm" class="admin-form settings-security-form">
            <label>Password Saat Ini<input id="adminCurrentPassword" type="password" autocomplete="current-password" required placeholder="Masukkan password saat ini" /></label>
            <label>Password Baru<input id="adminNewPassword" type="password" autocomplete="new-password" minlength="6" required placeholder="Minimal 6 karakter" /></label>
            <div class="settings-form-footer"><button class="btn btn-blue" type="submit">Simpan Password</button></div>
          </form>
        </section>
        ${session.role === 'admin' ? `<section class="admin-panel admin-security-card">
          <div class="admin-settings-heading"><svg class="settings-icon settings-icon-purple" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.7" aria-hidden="true"><circle cx="9" cy="7" r="3"/><path d="M3 21v-3a6 6 0 0 1 11-3M16 14h6M19 11v6"/></svg><div><h2>Reset Password Pengguna</h2><span class="settings-subtitle">Kelola akses akun pelanggan dan operator</span></div></div>
          <form id="adminRecoverPasswordForm" class="admin-form settings-security-form">
            <label>Pengguna<select id="recoverUserId" required><option value="" selected disabled>Pilih pengguna</option>${users.map(user=>`<option value="${escapeHtml(user.id)}">${escapeHtml(user.name || user.full_name || user.email)} (${escapeHtml(user.email)})</option>`).join('')}</select></label>
            <label>Password Baru<input id="recoverNewPassword" type="password" minlength="6" autocomplete="new-password" required placeholder="Minimal 6 karakter" /></label>
            ${users.length ? '' : '<p class="settings-empty">Belum ada pengguna yang dapat direset.</p>'}
            <div class="settings-form-footer"><button class="btn btn-ghost" type="submit" ${users.length ? '' : 'disabled'}>Reset Password Pengguna</button></div>
          </form>
        </section>` : ''}
      </div>
    </section>
  `;
};

const views = {
  chat: () => `${adminSectionTitle('Chat Pelanggan')}<section class="admin-panel" data-admin-chat></section>`,
  overview: renderOverview,
  orders: renderOrders,
  payments: renderPayments,
  products: renderProducts,
  stock: renderStock,
  gateways: renderGateways,
  testimonials: renderTestimonials,
  users: renderUsers,
  customers: renderCustomers,
  notifications: renderNotifications,
  reports: renderReports,
  settings: renderSettings,
};

const setActiveNav = () => {
  document.querySelectorAll(".admin-nav [data-view]").forEach((button) => {
    button.classList.toggle("active", button.dataset.view === currentView);
  });
};

const operatorViews = new Set(["overview", "orders", "stock", "settings"]);
const canView = (view) => runtime.user?.role === "admin" || operatorViews.has(view);
let navigationVersion = 0;
const setView = async (view) => {
  if (!canView(view)) return;
  const version = ++navigationVersion;
  try {
    await runtime.flush();
    await runtime.refresh();
    if (view === 'notifications') adminNotifications = await runtime.api('/api/admin/notifications');
    if (version !== navigationVersion) return;
    currentView = view;
    render();
    adminContent.focus({ preventScroll: true });
  } catch (error) {
    showError(error);
  }
};

const render = () => {
  if (!canView(currentView)) currentView = "overview";
  try { sessionStorage.setItem(`solo-navigation:admin:${runtime.user?.id}`,currentView); } catch {}
  adminContent.innerHTML = (views[currentView] || views.overview)();
  for (const kind of ['stock','gateway']) {
    if (runtime.user?.role !== 'admin') continue;
    adminContent.querySelectorAll(`[data-${kind}-row]`).forEach(row => {
      const id = row.dataset[kind + 'Row'];
      if (id.startsWith('setup-')) return;
      const button = document.createElement('button');
      button.type = 'button'; button.className = 'btn btn-ghost btn-danger'; button.textContent = 'Hapus';
      button.dataset.action = `delete-${kind}`; button.dataset[kind] = id;
      row.querySelector('.admin-table-actions').append(button);
    });
  }
  const chatHost = adminContent.querySelector('[data-admin-chat]');
  if (chatHost) void mountChat(chatHost, { api: runtime.api, user: runtime.user, admin: true, customers: getUsers() });
  document.querySelectorAll(".admin-nav [data-view]").forEach((button) => { button.hidden = !canView(button.dataset.view); });
  adminContent.querySelectorAll("[data-view]").forEach((button) => { button.hidden = !canView(button.dataset.view); });
  adminContent.querySelectorAll('[data-order-field="paymentStatus"]').forEach((control) => { control.disabled = true; });
  const storeEntry=document.querySelector('#sidebarStoreOrder');
  if(storeEntry) storeEntry.hidden=runtime.user?.role!=='admin';
  setActiveNav();
  adminInbox?.paint();
};

const uploadLinks = (reference, label) => {
  const raw = typeof reference === "string" ? reference : reference?.id;
  if (!raw) return "";
  const id = raw.replace(/^\/api\/uploads\//, '');
  if (!/^[a-zA-Z0-9-]+$/.test(id)) return '';
  return `<p>${escapeHtml(label)}: <button class="btn btn-ghost" type="button" data-action="download-upload" data-upload="${escapeHtml(id)}">Buka Berkas</button></p>`;
};
const renderOrderDesignFiles = (order) => {
  const seen = new Set();
  const files = [];
  const addFile = (reference, label) => {
    const id = typeof reference === 'string' ? reference.replace(/^\/api\/uploads\//,'') : reference?.id;
    if (!id || seen.has(id)) return;
    const link = uploadLinks(id, label);
    if (!link) return;
    seen.add(id); files.push(link);
  };
  (order.items || []).forEach(item => addFile(item.fileId, item.productName || item.name || item.productId || 'Desain produk'));
  addFile(order.designUpload || order.fileId, order.designFile || 'Desain pesanan');
  return `<div class="admin-evidence-grid admin-design-files"><section><h3>Berkas Desain Pesanan</h3>${files.join('') || '<p>Belum ada desain yang diunggah.</p>'}</section><section><h3>Bukti Hasil Cetak Selesai</h3>${uploadLinks(order.productionProofId,'Hasil cetak') || '<p>Bukti hasil cetak belum diunggah.</p>'}</section></div>`;
};
const loadPaymentEvidence = async (order) => {
  const container = adminOrderModalBody.querySelector('#adminPaymentEvidence');
  try {
    const rows = await runtime.api('/api/admin/payment-evidence', { method:'POST', body:{orderId:order.id} });
    if (!container?.isConnected) return;
    container.innerHTML = ['dp','pelunasan'].map(kind => {
      const entries = rows.filter(row => row.kind === kind);
      return `<section><h3>${kind === 'dp' ? 'Bukti Pembayaran DP' : 'Bukti Pelunasan'}</h3>${entries.length ? entries.map(row => `<div class="admin-evidence-entry"><strong>${money(row.amount)}</strong><small>${escapeHtml(row.method || '-')} · ${escapeHtml(({berhasil:'Terverifikasi',menunggu_konfirmasi:'Menunggu verifikasi',ditolak:'Ditolak'})[row.status] || row.status)}</small>${uploadLinks(row.uploadId,'Bukti') || '<p>Pembayaran tunai — tanpa berkas bukti.</p>'}</div>`).join('') : '<p>Belum ada pembayaran.</p>'}</section>`;
    }).join('');
  } catch (error) {
    if (container?.isConnected) container.textContent = 'Riwayat bukti pembayaran belum dapat dimuat. Pastikan pembaruan database bukti pembayaran sudah dijalankan.';
  }
};
const openOrderModal = (orderId) => {
  const order = getOrders().find((item) => item.id === orderId);
  if (!order) return;
  const totals = orderTotals(order);
  activeOrderId = orderId;
  adminOrderModalBody.innerHTML = `
    <div class="admin-order-detail-grid">
      <section>
        <h3>Informasi Pesanan</h3>
        <dl class="admin-info-list"><dt>No. Pesanan</dt><dd>${order.id}</dd><dt>Pelanggan</dt><dd>${escapeHtml(order.customerName)}</dd><dt>No. Telepon</dt><dd>${escapeHtml(order.phone)}</dd><dt>Alamat</dt><dd>${escapeHtml(order.address)}</dd><dt>Catatan Pesanan</dt><dd style="white-space:pre-wrap;overflow-wrap:anywhere">${escapeHtml(order.notes||order.catatan||'Tidak ada catatan')}</dd><dt>Pengambilan</dt><dd>${order.deliveryMethod}</dd><dt>File Desain</dt><dd>${escapeHtml(order.designFile)}<small>${escapeHtml(order.designStatus)}</small></dd><dt>Status</dt><dd>${statusPill(order.status)}</dd><dt>Pembayaran</dt><dd>${paymentPill(order.paymentStatus)}</dd></dl>
      </section>
      <section>
        <h3>Produk Dipesan</h3>
        <table class="dash-table admin-table"><thead><tr><th>Produk</th><th>Qty</th><th>Subtotal</th></tr></thead><tbody>${order.items.map((item) => `<tr><td>${escapeHtml(item.productName || item.name || item.productId || "Produk")}<small>Custom: ${escapeHtml(item.specs?.customType || "-")}</small><small>Catatan: ${escapeHtml(item.specs?.notes ?? item.customNotes ?? item.specifications?.customNotes ?? item.notes ?? "-")}</small></td><td>${item.qty}</td><td>${money(item.subtotal)}</td></tr>`).join("")}</tbody></table>
        <dl class="admin-info-list admin-total-list"><dt>Total</dt><dd>${money(order.total)}</dd><dt>Diskon</dt><dd>- ${money(totals.discount)}</dd><dt>Total Akhir</dt><dd>${money(totals.afterDiscount)}</dd><dt>Sudah Dibayar</dt><dd>${money(totals.paid)}</dd><dt>Sisa</dt><dd>${money(totals.remaining)}</dd></dl>
      </section>
    </div>
  `;
  adminOrderModalBody.insertAdjacentHTML("beforeend",
    renderOrderDesignFiles(order) +
    '<div class="admin-evidence-grid" id="adminPaymentEvidence" aria-live="polite">Memuat bukti pembayaran…</div>');
  loadPaymentEvidence(order);
  adminOrderModal.hidden = false;
  document.body.classList.add("modal-open");
};

const closeOrderModal = () => {
  activeOrderId = "";
  adminOrderModal.hidden = true;
  adminOrderModalBody.innerHTML = "";
  document.body.classList.remove("modal-open");
};

const saveOrderFromRow = async (orderId) => {
  const status = document.querySelector(`[data-order-field="status"][data-order="${orderId}"]`)?.value;
  const paymentStatus = document.querySelector(`[data-order-field="paymentStatus"][data-order="${orderId}"]`)?.value;
  const paymentMethod = document.querySelector(`[data-order-field="paymentMethod"][data-order="${orderId}"]`)?.value;
  const patch = {};
  if (status) patch.status = status;
  if (status === 'Dibatalkan') patch.paymentStatus = 'Dibatalkan';
  if (paymentStatus && paymentStatus !== getOrders().find((order) => order.id === orderId)?.paymentStatus) {
    showError(new Error("Gunakan konfirmasi pembayaran untuk mengubah status pembayaran."));
    return;
  }
  if (paymentMethod) patch.paymentMethod = paymentMethod;
  await updateOrder(orderId, patch);
};

const rejectPayment = async (orderId) => {
  const order = getOrders().find((item) => item.id === orderId);
  const rejectedStatus = {
    "Menunggu Verifikasi DP": "DP Ditolak",
    "Menunggu Verifikasi Pelunasan": "Pelunasan Ditolak",
  }[order?.paymentStatus];
  if (!order || order.status === "Dibatalkan" || !rejectedStatus) {
    throw new Error("Tidak ada bukti pembayaran yang menunggu verifikasi.");
  }
  const reason = await adminInput({ title: 'Tolak Bukti Pembayaran', label: 'Alasan penolakan' });
  if (reason === null) return;
  if (!reason.trim()) throw new Error("Alasan penolakan wajib diisi.");
  await updateOrder(orderId, {
    paymentStatus: rejectedStatus,
    paymentRejectionReason: reason.trim(),
  });
};

let productionUploadBusy = false;
const finishProduction = async (orderId) => {
  const order = getOrders().find(item => item.id === orderId);
  if (!order || order.status !== 'Sedang Diproses' || order.productionProofId) throw new Error('Pesanan tidak dapat diperbarui. Muat ulang data.');
  productionUploadBusy = true;
  try {
    const file = await new Promise(resolve => {
      const picker = document.createElement('input');
      picker.type = 'file'; picker.accept = 'image/jpeg,image/png,image/webp,application/pdf';
      picker.onchange = () => resolve(picker.files?.[0] || null);
      picker.oncancel = () => resolve(null);
      picker.click();
    });
    if (!file) return;
    if (file.size > 10 * 1024 * 1024 || !['image/jpeg','image/png','image/webp','application/pdf'].includes(file.type)) throw new Error('Pilih JPG, PNG, WebP atau PDF, maksimal 10 MB.');
    if (!await adminFeedback({title:'Konfirmasi Hasil Cetak Selesai',message:`Unggah ${file.name} sebagai bukti hasil cetak selesai? Pelanggan akan menerima pembaruan dan dapat mengajukan pelunasan.`,confirm:true,confirmLabel:'Unggah Bukti'})) return;
    const data = await new Promise((resolve,reject) => { const reader = new FileReader(); reader.onload = () => resolve(reader.result); reader.onerror = () => reject(new Error('Berkas gagal dibaca.')); reader.readAsDataURL(file); });
    const upload = await runtime.api('/api/uploads', {method:'POST',body:{name:file.name,type:file.type,data}});
    await runtime.api('/api/orders/production', {method:'POST',body:{orderId,uploadId:upload.id,version:order.version}});
    await runtime.refresh(); render();
  } finally { productionUploadBusy = false; }
};

const approvePayment = async (orderId) => {
  const order = getOrders().find((item) => item.id === orderId);
  if (!order || order.status === "Dibatalkan") throw new Error("Pesanan tidak dapat dikonfirmasi.");
  const isDP = order.paymentStatus === "Menunggu Verifikasi DP";
  const isSettlement = order.paymentStatus === "Menunggu Verifikasi Pelunasan";
  if (!isDP && !isSettlement) throw new Error("Tidak ada pembayaran yang menunggu verifikasi.");
  const evidence = order.paymentEvidenceId || order.paymentProof;
  const evidenceUrl = typeof evidence === "string" ? evidence : evidence?.id || evidence?.url;
  const cash = order.deliveryMethod === "Ambil di Toko" && ["Cash", "Cash di Toko"].includes(order.paymentMethod);
  if (!evidenceUrl && !cash) throw new Error("Bukti pembayaran belum tersedia.");
  if (!await adminFeedback({ title: isDP ? 'Konfirmasi Pembayaran DP' : 'Konfirmasi Pelunasan', message: cash ? 'Pastikan uang tunai sudah diterima kasir. Konfirmasi pembayaran ini?' : 'Pastikan bukti pembayaran sesuai dan dana sudah diterima di rekening atau e-wallet toko. Konfirmasi pembayaran ini?', confirm: true })) return;
  await updateOrder(orderId, {
    paymentStatus: isDP ? "Sudah Bayar DP" : "Lunas",
  });
};

const saveProductFromCard = async (productId) => {
  const row = document.querySelector(`[data-product-row="${productId}"]`);
  if (!row) return;
  const input = (field) => row.querySelector(`[data-product-input="${field}"]`)?.value;
  if ([...row.querySelectorAll('input[type="number"]')].some((control) => !control.reportValidity())) return;
  const original = getProducts().find((product) => product.id === productId);
  const cardPatch = {};
  if (!isBusinessCard(original)) {
    const rates = kind => Object.fromEntries([...row.querySelectorAll(`[data-variant-rate="${kind}"]`)].map(control=>[control.dataset.rateName,control.value.trim()===''?null:Number(control.value)]));
    cardPatch.materialPrices = rates('material');
    cardPatch.finishingPrices = rates('finishing');
    const first = Object.keys(variantConfig(original).materialPrices)[0];
    if (Number(input('price')) !== original.price) cardPatch.materialPrices[first] = Number(input('price'));
    cardPatch.price = cardPatch.materialPrices[first];
    if (!(cardPatch.price > 0)) throw new Error("Harga bahan dasar harus lebih dari nol.");
  }
  if (isBusinessCard(original)) {
    if (!input("price").trim() || Number(input("price")) <= 0) throw new Error("Harga dasar Art Carton 260 gsm harus lebih dari 0.");
    const rates = (kind) => Object.fromEntries([...row.querySelectorAll(`[data-card-rate="${kind}"]`)].map((control) => [control.dataset.rateName, control.value.trim() === "" ? null : Number(control.value)]));
    cardPatch.materialPrices = rates("material");
    cardPatch.finishingPrices = rates("finishing");
    const newName = (input("newMaterialName") || "").trim();
    if (newName) {
      if (Object.hasOwn(cardPatch.materialPrices, newName)) throw new Error("Nama bahan sudah tersedia.");
      cardPatch.materialPrices[newName] = input("newMaterialPrice").trim() === "" ? null : Number(input("newMaterialPrice"));
    }
    cardPatch.materialPrices["Art Carton 260 gsm"] = input("price").trim() === "" ? null : Number(input("price"));
    Object.assign(cardPatch, { price: cardPatch.materialPrices["Art Carton 260 gsm"], pricingMode: "per-piece", pricingVersion: 2, packSize: 1, description: original.description });
  }
  await saveProducts(getProducts().map((product) => product.id === productId ? {
    ...product,
    name: input("name"),
    category: input("category"),
    price: Number(input("price")) || 0,
    packSize: Number(input('packSize')),
    specificationOptions: { ...product.specificationOptions, ...Object.fromEntries(['size', 'paper', 'finish'].map((key) => [key, (input(key) || '').split(',').map((value) => value.trim()).filter(Boolean)])), ...(isBusinessCard(product) ? { paper: [...new Set([...Object.keys(cardPatch.materialPrices), ...(input('paper') || '').split(',').map((value) => value.trim()).filter(Boolean)])], finish: [...new Set([...Object.keys(cardPatch.finishingPrices), ...(input('finish') || '').split(',').map((value) => value.trim()).filter(Boolean)])] } : {}) },
    art: product.art,
    ...cardPatch,
  } : product));
  render();
};

const deleteProduct = async (productId) => {
  const product = productById(productId);
  if (!await adminFeedback({ title: 'Hapus Produk?', message: `Apakah Anda yakin ingin menghapus produk ${product.name}?`, confirm: true, confirmLabel: 'Ya, Hapus' })) return;
  const nextProducts = getProducts().filter((item) => item.id !== productId);
  await saveProducts(nextProducts);
  render();
};

const saveStockFromRow = async (stockId) => {
  const row = document.querySelector(`[data-stock-row="${stockId}"]`);
  if (!row) return;
  const input = (field) => row.querySelector(`[data-stock-input="${field}"]`)?.value;
  await saveStocks(getStocks().map((stock) => stock.id === stockId ? {
    ...stock,
    unit: input("unit") || stock.unit,
    qty: Number(input("qty")) || 0,
    min: Number(input("min")) || 0,
    buyPrice: Number(input("buyPrice")) || 0,
    status: input("status") || stock.status,
  } : stock));
  render();
};

const useStock = async (stockId) => {
  const stock = getStocks().find((item) => item.id === stockId);
  if (!stock) return;
  const rawAmount = await adminInput({ title: 'Catat Pemakaian Bahan', label: `Jumlah ${stock.name} yang dipakai`, value: '1', number: true });
  if (rawAmount === null) return;
  const amount = Number(rawAmount);
  if (!Number.isFinite(amount) || amount <= 0) {
    await showError(new Error('Jumlah pemakaian harus lebih dari 0.'));
    return;
  }
  if (amount > stock.qty) {
    await showError(new Error('Jumlah pemakaian melebihi stok yang tersedia.'));
    return;
  }
  const orderId = await adminInput({ title: 'Pesanan Terkait', label: 'Pilih nomor pesanan', value: getOrders()[0]?.id || '', options: getOrders().map(order => order.id) });
  if (orderId === null) return;
  if (!getOrders().some((order) => order.id === orderId)) throw new Error("Nomor pesanan tidak ditemukan.");
  await runtime.flush();
  await runtime.api("/api/admin/material-usage", { method: "POST", body: { stockId, orderId, qty: amount } });
  await runtime.refresh();
  render();
};

const saveGatewayFromRow = async (gatewayId) => {
  const row = document.querySelector(`[data-gateway-row="${gatewayId}"]`);
  if (!row) return;
  const input = (field) => row.querySelector(`[data-gateway-input="${field}"]`)?.value;
  const existing = getGateways().find(gateway => gateway.id === gatewayId);
  if (input('status') === 'Aktif' && existing?.name !== 'Cash di Toko' && (!input('code')?.trim() || input('code').trim() === '-')) throw new Error('Isi tujuan pembayaran dan nama pemilik yang benar sebelum mengaktifkan metode ini.');
  await saveGateways(getGateways().map((gateway) => gateway.id === gatewayId ? {
    ...gateway,
    type: input("type") || gateway.type,
    code: input("code")?.trim() || '',
    status: input("status") || gateway.status,
  } : gateway));
  render();
};

const checkGateway = async (gatewayId) => {
  const gateway = getGateways().find((item) => item.id === gatewayId);
  if (!gateway) return;
  await adminFeedback({ title: 'Status Metode Pembayaran', message: `${gateway.name}: ${gateway.status === 'Aktif' ? 'aktif' : 'nonaktif'}. ${gateway.code && gateway.code !== '-' ? 'Tujuan pembayaran sudah diisi.' : 'Tujuan pembayaran belum diisi.'} Status ini bukan pemeriksaan koneksi bank.` });
};

const saveTestimonialFromRow = async (testimonialId) => {
  const row = document.querySelector(`[data-testimonial-row="${testimonialId}"]`);
  if (!row) return;
  const status = row.querySelector(`[data-testimonial-input="status"]`)?.value || "Tampil";
  await saveTestimonials(getTestimonials().map((testimonial) => testimonial.id === testimonialId ? { ...testimonial, status } : testimonial));
  render();
};

const deleteTestimonial = async (testimonialId) => {
  if (!await adminFeedback({ title: 'Hapus Testimoni?', message: 'Testimoni akan dihapus dari daftar ulasan. Lanjutkan?', confirm: true })) return;
  await runtime.api('/api/admin/testimonials/delete', { method: 'POST', body: { id: testimonialId } });
  await runtime.refresh();
  render();
};

const saveAdminUserFromRow = async (userId) => {
  const row = document.querySelector(`[data-admin-user-row="${userId}"]`);
  if (!row) return;
  const role = row.querySelector('[data-admin-user-input="role"]').value.toLowerCase();
  const status = row.querySelector('[data-admin-user-input="status"]').value;
  await runtime.api('/api/admin/staff', { method: 'PATCH', body: { id: userId, role, status: status.toLowerCase() } });
  await runtime.refresh();
  render();
};

const createReport = async () => {
  const orders = reportOrders();
  const paidOrders = orders.filter((order) => order.paymentStatus === "Lunas");
  const revenue = orders.reduce((sum, order) => sum + orderTotals(order).paid, 0);
  await saveReports([{
    id: `LAP-${new Date().getFullYear()}-${String(Date.now()).slice(-5)}`,
    type: "Laporan Pesanan & Pembayaran",
    period: reportStart+' sampai '+reportEnd,
    summary: `${orders.length} pesanan, ${paidOrders.length} lunas, omzet ${money(revenue)}`,
    createdAt: nowStamp(),
  }, ...getReports()]);
  render();
};

const exportOrders = async () => {
  if (currentView === 'reports') {
    await runtime.flush();
    await runtime.refresh();
    openReportPreview(buildReport(getOrders(), reportRange()));
    return;
  }
  const header = ["No Pesanan", "Tanggal", "Pelanggan", "Produk", "Total", "Status", "Pembayaran", "Pengambilan"];
  const rows = (currentView === "reports" ? reportOrders() : getOrders()).map((order) => [order.id, order.date, order.customerName, order.product, order.total, order.status, order.paymentStatus, order.deliveryMethod]);
  const csv = [header, ...rows].map((row) => row.map((value) => `"${String(value).replaceAll('"', '""')}"`).join(",")).join("\n");
  const blob = new Blob([csv], { type: "text/csv;charset=utf-8" });
  const link = document.createElement("a");
  link.href = URL.createObjectURL(blob);
  link.download = `pesanan-solo-percetakan-${Date.now()}.csv`;
  link.click();
  URL.revokeObjectURL(link.href);
};

const logoutAdmin = async () => {
  if (!await adminFeedback({ title: 'Keluar dari Akun?', message: 'Apakah Anda yakin ingin keluar dari akun admin?', confirm: true, confirmLabel: 'Ya, Keluar' })) return;
  await runtime.flush();
  await runtime.api("/api/auth/logout", { method: "POST" });
  window.location.href = "login.html";
};

const createStoreOrder = async () => {
  if(runtime.user?.role !== 'admin') return;
  await runtime.flush();
  openStoreOrderForm({products:getProducts(),gateways:getGateways(),customers:getUsers(),api:runtime.api,onSaved:async order=>{await runtime.refresh();currentView='orders';render();await adminFeedback({title:'Pesanan Toko Tersimpan',message:order.id});}});
};
const sidebarStoreOrder = document.querySelector('#sidebarStoreOrder');
sidebarStoreOrder?.addEventListener('click', async () => {
  sidebarStoreOrder.disabled=true;
  try { await createStoreOrder(); } catch(error) { showError(error); }
  finally { sidebarStoreOrder.disabled=false; }
});

adminContent.addEventListener("click", async (event) => {
  const target = event.target.closest("button");
  if (!target || target.disabled) return;
  target.disabled = true;
  try {
  if (target.dataset.view) {
    if (target.dataset.filter) activeOrderFilter = target.dataset.filter;
    await setView(target.dataset.view);
    return;
  }
  const action = target.dataset.action;
  if(action==='manage-store-order') {
    await runtime.flush();const order=getOrders().find(order=>order.id===target.dataset.order);
    if(order?.source==='store')openStoreOrderManager({order,gateways:getGateways(),api:runtime.api,onSaved:async()=>{await runtime.refresh();render();}});return;
  }

  if (action === 'add-ready' || action === 'edit-ready') { await editReadyDesign(target.dataset.product, target.dataset.design); return; }
  if (action === 'delete-ready') {
    if (!await adminFeedback({title:'Hapus Desain Siap Cetak?',message:'Desain ini akan dihapus dari katalog. Riwayat pesanan tetap tersimpan.',confirm:true,confirmLabel:'Hapus'})) return;
    await saveProducts(getProducts().map(p=>p.id===target.dataset.product?{...p,readyDesigns:readyDesigns(p).filter(d=>d.id!==target.dataset.design),readyEnabled:false}:p));
    render();return;
  }
  if (action === 'upload-product-image') {
    let imageDataUrl=null;
    if(action==='upload-product-image'){
      const file=await new Promise(resolve=>{const picker=document.createElement('input');picker.type='file';picker.accept='image/jpeg,image/png,image/webp';picker.onchange=()=>resolve(picker.files?.[0]);picker.oncancel=()=>resolve(null);picker.click();});
      if(!file)return;
      imageDataUrl=await prepareProductImage(file);
    }
    await saveProductFromCard(target.dataset.product);
    await saveProducts(getProducts().map(p=>p.id===target.dataset.product?{...p,imageDataUrl}:p));
    render();return;
  }
  if (action === 'delete-stock' || action === 'delete-gateway') {
    const kind = action === 'delete-stock' ? 'stock' : 'gateway';
    const id = kind === 'stock' ? target.dataset.stock : target.dataset.gateway;
    if (!await adminFeedback({ title: kind === 'stock' ? 'Hapus Bahan?' : 'Hapus Gateway?', message: 'Data yang sudah digunakan transaksi tidak dapat dihapus agar riwayat tetap utuh. Lanjutkan?', confirm: true })) return;
    await runtime.api('/api/admin/catalog/delete', { method: 'POST', body: { kind, id } });
    await runtime.refresh(); render();
  }
  if (action === "add-card-material") {
    const row = target.closest('[data-product-row]');
    const nameInput = row.querySelector('[data-product-input="newMaterialName"]');
    const priceInput = row.querySelector('[data-product-input="newMaterialPrice"]');
    const name = nameInput.value.trim();
    if (!name) throw new Error("Nama bahan wajib diisi.");
    if (!priceInput.reportValidity()) return;
    if ([...row.querySelectorAll('[data-card-rate="material"]')].some((control) => control.dataset.rateName === name)) throw new Error("Nama bahan sudah tersedia.");
    row.querySelector('[data-card-prices]').insertAdjacentHTML('beforeend', `<label>Bahan: ${escapeHtml(name)} (Rp/pcs)<input data-card-rate="material" data-rate-name="${escapeHtml(name)}" type="number" min="1" step="1" value="${escapeHtml(priceInput.value)}" placeholder="Tidak tersedia" /></label>`);
    nameInput.value = "";
    priceInput.value = "";
  }
  if (action === "filter-orders") {
    activeOrderFilter = target.dataset.filter || "Semua";
    render();
  }
  if (action === "open-order") openOrderModal(target.dataset.order);
  if (action === "save-order") await saveOrderFromRow(target.dataset.order);
  if (action === "approve-payment") await approvePayment(target.dataset.order);
  if (action === "finish-production") await finishProduction(target.dataset.order);
  if (action === "reject-payment") await rejectPayment(target.dataset.order);
  if (action === "save-product") await saveProductFromCard(target.dataset.product);
  if (action === "delete-product") await deleteProduct(target.dataset.product);
  if (action === "save-stock") await saveStockFromRow(target.dataset.stock);
  if (action === "use-stock") await useStock(target.dataset.stock);
  if (action === "save-gateway") await saveGatewayFromRow(target.dataset.gateway);
  if (action === "check-gateway") await checkGateway(target.dataset.gateway);
  if (action === "save-testimonial") await saveTestimonialFromRow(target.dataset.testimonial);
  if (action === "delete-testimonial") await deleteTestimonial(target.dataset.testimonial);
  if(action==='customer-status'){
   const customer=getUsers().find(user=>user.id===target.dataset.customer);if(!customer)throw new Error('Pelanggan tidak ditemukan.');
   const status=customer.status==='Nonaktif'?'aktif':'nonaktif';
   if(await adminFeedback({title:status==='aktif'?'Aktifkan Pelanggan?':'Nonaktifkan Pelanggan?',message:'Akses akun akan berubah. Riwayat pesanan tetap tersimpan.',confirm:true})){
    await runtime.api('/api/admin/customer-status',{method:'PATCH',body:{id:customer.id,status}});await runtime.refresh();render();
   }
  }

  if (action === "save-admin-user") await saveAdminUserFromRow(target.dataset.adminUser);
  if (action === "create-report") await createReport();
  if (action === "delete-notification") {
    await runtime.api('/api/admin/notifications/delete', { method: 'POST', body: { id: target.dataset.notification } });
    adminNotifications = await runtime.api('/api/admin/notifications');
    render();
  }
  if (action === "export-orders") await exportOrders();
  if (action === "logout-admin") await logoutAdmin();
  await runtime.flush();
  } catch (error) { showError(error); render(); }
  finally { if (target.isConnected) target.disabled = false; }
});

adminOrderModalBody.addEventListener('click', async (event) => {
  const button = event.target.closest('[data-action="download-upload"]');
  if (!button) return;
  button.disabled = true;
  try {
    const { url } = await runtime.api(`/api/uploads/${encodeURIComponent(button.dataset.upload)}`);
    const link = document.createElement('a');
    link.href = url;
    link.target = '_blank';
    link.rel = 'noopener noreferrer';
    link.click();
  } catch (error) { showError(error); }
  finally { button.disabled = false; }
});

adminContent.addEventListener("submit", async (event) => {
  event.preventDefault();
  try {
  if (event.target.id === "adminRecoverPasswordForm") {
    await runtime.flush();
    await runtime.api("/api/admin/recover-password", { method: "POST", body: {
      userId: document.querySelector("#recoverUserId").value,
      password: document.querySelector("#recoverNewPassword").value,
    } });
    event.target.reset();
    await adminFeedback({ title: 'Password Diperbarui', message: 'Password pengguna berhasil diperbarui dan sesi login dicabut.' });
    return;
  }
  if (event.target.id === "adminPasswordForm") {
    await runtime.flush();
    await runtime.api("/api/auth/password", { method: "POST", body: {
      currentPassword: document.querySelector("#adminCurrentPassword").value,
      password: document.querySelector("#adminNewPassword").value,
    } });
    window.location.href = "login.html";
    return;
  }
  if (event.target.id === "adminProductForm") {
    const name = document.querySelector("#newProductName").value.trim();
    const category = document.querySelector("#newProductCategory").value.trim();
    const price = Number(document.querySelector("#newProductPrice").value) || 0;
    const art = "product-art-generic";
    const imageFile=document.querySelector('#newProductImage').files?.[0];
    const id = slugify(name);
    const products = getProducts();
    const existing = products.find((product) => product.id === id);
    const quantityUnit='pcs';
    const packSize=1;
    if(!id||!name||!category||!Number.isSafeInteger(price)||price<1||price>9999999999||!Number.isInteger(packSize)||packSize<1||packSize>100000)throw new Error('Isi nama, kategori, harga, dan jumlah isi paket dengan benar.');
    if(existing)throw new Error('Nama produk sudah digunakan. Ubah produk yang ada melalui Daftar Produk.');
    const readRates=(selector,zero)=>{
      const entries=[...event.target.querySelectorAll(selector+' .new-rate-row')].map(row=>[row.querySelector('[data-rate-name]').value.trim(),Number(row.querySelector('[data-rate-price]').value)]);
      if(!entries.length||entries.length>30||entries.some(([name,value])=>!name||!Number.isSafeInteger(value)||value<(zero?0:1)||value>9999999999)||new Set(entries.map(([name])=>name.toLowerCase())).size!==entries.length)throw new Error('Nama bahan atau finishing harus unik dan tarif harus valid.');
      return Object.fromEntries(entries);
    };
    const materialPrices=readRates('[data-new-materials]',false),finishingPrices=readRates('[data-new-finishes]',true);
    const sizes=[...new Set(document.querySelector('#newProductSizes').value.split(/\r?\n/).map(value=>value.trim()).filter(Boolean))];
    if(!sizes.length||sizes.length>30||sizes.some(value=>value.length>50))throw new Error('Isi 1 sampai 30 ukuran, maksimal 50 karakter per ukuran.');
    if(Object.values(materialPrices)[0]!==price)throw new Error('Harga bahan pertama harus sama dengan harga dasar produk.');
    const specifications={description:document.querySelector('#newProductDescription').value.trim(),materialPrices,finishingPrices,specificationOptions:{size:sizes,paper:Object.keys(materialPrices),finish:Object.keys(finishingPrices)}};
    const imagePatch=imageFile?{imageDataUrl:await prepareProductImage(imageFile)}:{};

    await saveProducts([...products.filter((product) => product.id !== id), { rating: 0, sold: 0, ...existing, id, name, category, price, packSize, quantityUnit, art,...specifications,...imagePatch }]);
    render();
  }
  if (event.target.id === "adminStockForm") {
    const name = document.querySelector("#newStockName").value.trim();
    const unit = document.querySelector("#newStockUnit").value.trim();
    const qty = Number(document.querySelector("#newStockQty").value) || 0;
    const min = Number(document.querySelector("#newStockMin").value) || 0;
    const buyPrice = Number(document.querySelector("#newStockPrice").value) || 0;
    const id = slugify(name);
    await saveStocks([...getStocks().filter((stock) => stock.id !== id), { id, name, unit, qty, min, buyPrice, status: qty <= min ? "Stok Menipis" : "Tersedia" }]);
    render();
  }
  if (event.target.id === "adminGatewayForm") {
    const name = document.querySelector("#newGatewayName").value.trim();
    const type = document.querySelector("#newGatewayType").value.trim();
    const code = document.querySelector("#newGatewayCode").value.trim();
    const id = slugify(name);
    await saveGateways([...getGateways().filter((gateway) => gateway.id !== id), { id, name, type, code, status: "Aktif" }]);
    render();
  }
  if (event.target.id === "adminUserForm") {
    const name = document.querySelector("#newAdminUserName").value.trim();
    const email = document.querySelector("#newAdminUserEmail").value.trim();
    const role = document.querySelector("#newAdminUserRole").value;
    if (runtime.user.role !== "admin") throw new Error("Hanya admin dapat membuat akun.");
    const password = document.querySelector("#newAdminUserPassword").value;
    await runtime.api("/api/admin/users", { method: "POST", body: { name, email, password, role, status: "Aktif" } });
    await runtime.refresh();
    render();
  }
  if (event.target.id === "adminNotificationForm") {
    const type = document.querySelector("#notifType").value;
    const title = document.querySelector("#notifTitle").value.trim();
    const orderId = document.querySelector("#notifOrder").value;
    const message = document.querySelector("#notifMessage").value.trim();
    await notifyCustomer({ type, title, message, orderId });
    render();
  }
  await runtime.flush();
  } catch (error) { showError(error); }
});

document.querySelectorAll(".admin-nav [data-view]").forEach((button) => {
  button.addEventListener("click", () => setView(button.dataset.view));
});

adminContent.addEventListener("input", (event) => {
  const control = event.target;
  const row = control.closest('[data-product-row="kartu-nama"]');
  if (!row) return;
  const primary = row.querySelector('[data-product-input="price"]');
  const material = [...row.querySelectorAll('[data-card-rate="material"]')].find((field) => field.dataset.rateName === "Art Carton 260 gsm");
  if (control === primary && material) material.value = primary.value;
  if (control === material) primary.value = material.value;
});
adminContent.addEventListener("change", (event) => {




  if(['adminReportStart','adminReportEnd'].includes(event.target.id)){
   const start=document.querySelector('#adminReportStart'),end=document.querySelector('#adminReportEnd');
   if(!start.value||!end.value||start.value>end.value){event.target.setCustomValidity('Tanggal akhir harus sama atau setelah tanggal awal.');event.target.reportValidity();return;}
   event.target.setCustomValidity('');reportStart=start.value;reportEnd=end.value;render();
  }
});
adminSearch.addEventListener("input", () => {
  searchQuery = adminSearch.value.trim();
  if (!["orders", "overview"].includes(currentView)) currentView = "orders";
  render();
});

adminLogout.addEventListener("click", () => logoutAdmin().catch(showError));
closeAdminOrderModal.addEventListener("click", closeOrderModal);
adminOrderModal.addEventListener("click", (event) => {
  if (event.target === adminOrderModal) closeOrderModal();
});
document.addEventListener("keydown", (event) => {
  if (event.key === "Escape" && !adminOrderModal.hidden) closeOrderModal();
});

let adminInbox = null;
const bootAdmin = async () => {
  if (!runtime) throw new Error("SoloRuntime belum tersedia. Muat ulang halaman.");
  await runtime.ready;
  const session = runtime.user;
  if (!session || !["admin", "operator"].includes(session.role)) {
    window.location.href = "login.html";
    return;
  }
  adminInbox = mountAdminInbox({host:document.querySelector('#adminInbox'),api:runtime.api,user:session,getOrders,navigate:async item=>{await setView(item.view);if(item.orderId)openOrderModal(item.orderId);}});
  try {
    const saved = sessionStorage.getItem(`solo-navigation:admin:${session.id}`);
    if (saved && Object.hasOwn(views,saved) && canView(saved)) {
      currentView = saved;
      if (saved === 'notifications') adminNotifications = await runtime.api('/api/admin/notifications');
    }
  } catch { /* Use the dashboard if saved navigation is unavailable. */ }
  adminToday.textContent = nowText();
  adminName.textContent = session.name || "Admin Solo Percetakan";
  render();
};

bootAdmin().catch(showError);
let orderRefreshBusy = false;
setInterval(async () => {
  if (document.hidden || productionUploadBusy || orderRefreshBusy || document.querySelector('dialog[open]') || !adminOrderModal.hidden || document.activeElement?.matches('input,textarea,select')) return;
  const view = currentView;
  orderRefreshBusy = true;
  try {
    await runtime.flush();
    const before = JSON.stringify(getOrders());
    await runtime.refresh();
    void adminInbox?.refresh();
    if (currentView === view && before !== JSON.stringify(getOrders()) && !document.querySelector('dialog[open]')) render();
  } catch { /* Manual actions display connection failures without interrupting background refresh. */ }
  finally { orderRefreshBusy = false; }
}, 8000);




adminContent.addEventListener('click',event=>{
 const add=event.target.closest('[data-add-new-rate]');
 if(add){const form=document.querySelector('#adminProductForm'),list=form.querySelector(add.dataset.addNewRate==='materials'?'[data-new-materials]':'[data-new-finishes]');if(list.children.length>=30)return;const row=list.firstElementChild.cloneNode(true);row.querySelector('[data-rate-name]').value='';row.querySelector('[data-rate-price]').value='';list.append(row);row.querySelector('input').focus();}
 const remove=event.target.closest('[data-remove-new-rate]');if(remove){const row=remove.closest('.new-rate-row');if(row.parentElement.children.length>1)row.remove();}
});

adminContent.addEventListener('input',event=>{if(event.target.id==='newProductPrice'){const price=Number(event.target.value);document.querySelector('#newProductPackagePrice').value=Number.isSafeInteger(price)&&price>0?money(price*100):'';}});
