import { SUPABASE_ANON_KEY, SUPABASE_URL } from "./supabase-config.js";
import { cardConfig, quoteItem, variantConfig } from './pricing.js';
import { readyDesigns, applyReadyDesign, readyFavoriteKey, parseReadyFavorite } from './ready-designs.js';
import { memberPoints, checkoutBenefits } from './member-points.js';
import { productImageSource } from './product-images.js';
import { addressBook, selectedAddress, addressProfilePatch, renderAddressBook } from './address-book.js';
import { mountChat } from './chat.js';
import { withPaymentOptions, STORE_ADDRESS, EAST_JAKARTA_MINIMUM, jakartaShippingFee } from './payment-options.js';
const runtime = window.SoloRuntime;
const realMode = Boolean(runtime);
if (runtime?.ready) await runtime.ready;
const api = async (path, options = {}) => {
  if (!runtime?.api) throw new Error("Koneksi server belum tersedia.");
  const result = await runtime.api(path, options);
  if (result?.error) throw new Error(result.error.message || result.error);
  return result;
};
let feedbackResolver = null;
const showFeedback = ({ title = 'Periksa kembali', message, confirmLabel = 'Mengerti', cancel = false, onConfirm, type = 'warning' } = {}) => {
  const dialog = document.querySelector('#feedbackDialog');
  if (dialog.open) { dialog.close(); feedbackResolver?.(false); }
  dialog.dataset.feedbackType = type === 'success' ? 'success' : 'warning';
  dialog.querySelector('.feedback-symbol').textContent = type === 'success' ? '\u2713' : '!';
  dialog.querySelector('h2').textContent = title;
  dialog.querySelector('p').textContent = message;
  const confirm = dialog.querySelector('[data-feedback-confirm]');
  const dismiss = dialog.querySelector('[data-feedback-cancel]');
  confirm.textContent = confirmLabel;
  dismiss.hidden = !cancel;
  return new Promise((resolve) => {
    feedbackResolver = resolve;
    confirm.onclick = () => { feedbackResolver = null; dialog.close(); resolve(true); onConfirm?.(); };
    dismiss.onclick = () => { feedbackResolver = null; dialog.close(); resolve(false); };
    dialog.showModal();
    confirm.focus();
  });
};
const showError = (error) => {
  const message = error?.message || 'Data gagal disimpan. Silakan coba lagi.';
  const missingDesign = /unggah file desain/i.test(message) && document.querySelector('#designFile');
  return showFeedback({ title: missingDesign ? 'Desain belum diunggah' : 'Periksa kembali', message,
    confirmLabel: missingDesign ? 'Pilih File Desain' : 'Mengerti', cancel: Boolean(missingDesign),
    onConfirm: missingDesign ? () => document.querySelector('#designFile')?.click() : undefined });
};
window.SoloFeedback = showError;
const runAction = async (button, action) => {
  if (button?.disabled) return;
  if (button) button.disabled = true;
  try { await action(); } catch (error) { showError(error); }
  finally { if (button) button.disabled = false; }
};
let uploadedFile = null;
let checkoutPaymentMethod = "Transfer Bank";
let checkoutEvidence = null;
let settlementEvidence = null;
const uploadFile = async (file, purpose) => {
  if (!file) throw new Error("Pilih file terlebih dahulu.");
  if (!file.size || file.size > 10 * 1024 * 1024) throw new Error("Ukuran file harus antara 1 byte dan 10 MB.");
  const data = await new Promise((resolve, reject) => {
    const reader = new FileReader();
    reader.onload = () => resolve(String(reader.result).split(",")[1]);
    reader.onerror = () => reject(new Error("File gagal dibaca."));
    reader.readAsDataURL(file);
  });
  const result = await api("/api/uploads", { method: "POST", body: { name: file.name, type: file.type, data, purpose } });
  const saved = result?.file || result;
  if (!saved?.id) throw new Error("Server tidak mengembalikan file yang tersimpan.");
  return saved;
};

const supabaseUrl = (SUPABASE_URL || "").trim();
const supabaseKey = (SUPABASE_ANON_KEY || "").trim();
const isSupabaseConfigured =
  supabaseUrl.startsWith("https://") &&
  supabaseUrl.includes(".supabase.co") &&
  supabaseKey.length > 40 &&
  !supabaseUrl.includes("ISI_") &&
  !supabaseKey.includes("ISI_");

const demoUsersKey = "solo_percetakan_demo_users";
const demoSessionKey = "solo_percetakan_demo_session";
const cartKey = "solo_percetakan_cart";
const ordersKey = "solo_percetakan_customer_orders";
const favoritesKey = "solo_percetakan_favorites";
const notificationsKey = "solo_percetakan_notifications";
const productsKey = "solo_percetakan_products";
const gatewaysKey = "solo_percetakan_payment_gateways";
const testimonialsKey = "solo_percetakan_testimonials";

const defaultProducts = [
  { id: "kartu-nama", name: "Kartu Nama", category: "Kartu Nama", price: 50000, rating: 4.8, sold: 120, art: "product-art-card" },
  { id: "brosur", name: "Brosur", category: "Brosur", price: 75000, rating: 4.9, sold: 76, art: "product-art-brochure" },
  { id: "banner", name: "Banner", category: "Banner", price: 120000, rating: 4.8, sold: 43, art: "product-art-banner" },
  { id: "stiker", name: "Stiker", category: "Stiker", price: 25000, rating: 4.6, sold: 210, art: "product-art-sticker" },
  { id: "undangan", name: "Undangan", category: "Undangan", price: 100000, rating: 4.8, sold: 90, art: "product-art-invite" },
  { id: "poster", name: "Poster", category: "Poster", price: 70000, rating: 4.6, sold: 54, art: "product-art-poster" },
];

const baseOrders = [
  { id: "SPK-202504-0012", date: "22 Apr 2025", product: "Kartu Nama", total: 175000, status: "Sedang Diproses", deliveryMethod: "Ambil di Toko", paymentStatus: "Sudah Bayar DP", items: [{ productId: "kartu-nama", qty: 100, subtotal: 100000 }, { productId: "brosur", qty: 100, subtotal: 75000 }] },
  { id: "SPK-202504-0011", date: "20 Apr 2025", product: "Brosur", total: 180000, status: "Menunggu Konfirmasi", deliveryMethod: "Dikirim", paymentStatus: "Menunggu Konfirmasi", items: [{ productId: "brosur", qty: 240, subtotal: 180000 }] },
  { id: "SPK-202504-0010", date: "17 Apr 2025", product: "Banner", total: 320000, status: "Selesai", deliveryMethod: "Dikirim", paymentStatus: "Lunas", items: [{ productId: "banner", qty: 2, subtotal: 320000 }] },
  { id: "SPK-202504-0009", date: "15 Apr 2025", product: "Stiker", total: 95000, status: "Selesai", deliveryMethod: "Ambil di Toko", paymentStatus: "Lunas", items: [{ productId: "stiker", qty: 300, subtotal: 95000 }] },
  { id: "SPK-202504-0008", date: "10 Apr 2025", product: "Undangan", total: 200000, status: "Dibatalkan", deliveryMethod: "Ambil di Toko", paymentStatus: "Dibatalkan", items: [{ productId: "undangan", qty: 100, subtotal: 200000 }] },
];

const defaultNotifications = [
  { id: "notif-1", type: "pembayaran", title: "Pembayaran DP berhasil", message: "Pembayaran DP untuk pesanan SPK-202504-0012 telah berhasil diterima.", date: "22 Apr 2025, 09.20", orderId: "SPK-202504-0012", read: false },
  { id: "notif-2", type: "pesanan", title: "Pesanan sedang diproses", message: "Pesanan SPK-202504-0012 sedang diproses oleh tim produksi.", date: "24 Apr 2025, 14.30", orderId: "SPK-202504-0012", read: false },
  { id: "notif-3", type: "pesanan", title: "Pesanan selesai", message: "Pesanan SPK-202504-0010 telah selesai dan siap diambil.", date: "17 Apr 2025, 16.00", orderId: "SPK-202504-0010", read: true },
  { id: "notif-4", type: "promo", title: "Voucher baru tersedia", message: "Gunakan voucher PROMO10 untuk diskon 10% pada pesanan berikutnya.", date: "15 Apr 2025, 09.00", orderId: "", read: false },
];

const defaultGateways = [
  { id: "bank-transfer", name: "Transfer Bank", type: "Transfer", code: "BCA-1234567890", apiKey: "manual-bank", status: "Aktif" },
  { id: "e-wallet", name: "E-Wallet", type: "Dompet Digital", code: "DANA/OVO/GOPAY-082180009297", apiKey: "manual-ewallet", status: "Aktif" },
  { id: "qris", name: "QRIS", type: "QR Code", code: "QRIS-SOLO-PERCETAKAN", apiKey: "manual-qris", status: "Aktif" },
  { id: "cash-store", name: "Cash di Toko", type: "Tunai", code: "KASIR-TOKO", apiKey: "cash-only", status: "Aktif" },
];

const defaultTestimonials = [
  { id: "testi-1", customer: "Andi Pratama", orderId: "SPK-202504-0012", product: "Kartu Nama", rating: 5, comment: "Hasil cetak rapi, warna tajam, dan pesanan selesai sesuai estimasi.", date: "27 Apr 2025", status: "Tampil" },
  { id: "testi-2", customer: "Rina Lestari", orderId: "SPK-202504-0010", product: "Banner", rating: 5, comment: "Banner kuat, ukuran sesuai, dan admin komunikatif.", date: "18 Apr 2025", status: "Tampil" },
  { id: "testi-3", customer: "Deni Angraini", orderId: "SPK-202504-0009", product: "Stiker", rating: 4, comment: "Stiker bagus dan potongannya presisi.", date: "16 Apr 2025", status: "Tampil" },
];

let supabase = null;
let currentUser = null;
let currentView = "home";
let selectedProductId = "kartu-nama";
let selectedOrderId = "SPK-202504-0012";
let uploadedFileName = "";
let activeCategory = "";
let activeStatusFilter = "Semua";
let activeNotificationFilter = "Semua";
let activeProfilePanel = "account";
let checkoutDeliveryMethod = "Ambil di Toko";
let checkoutContact = null;
let selectedSettlementMethod = "Transfer Bank";
let orderDetailBackView = "status";
let pendingRemoveProductId = "";
let activePaymentOrderId = "";
let activePaymentKind = "settlement";

const content = document.querySelector("#dashboardContent");
const topUserName = document.querySelector("#topUserName");
const cartCount = document.querySelector("#cartCount");
const notificationCount = document.querySelector("#notificationCount");
const shell = document.querySelector(".customer-shell");
const sidebar = document.querySelector("#customerSidebar");
const sidebarToggle = document.querySelector("#sidebarToggle");
const sidebarLogout = document.querySelector("#sidebarLogout");
const logoutConfirmModal = document.querySelector("#logoutConfirmModal");
const cancelLogout = document.querySelector("#cancelLogout");
const confirmLogout = document.querySelector("#confirmLogout");
const removeConfirmModal = document.querySelector("#removeConfirmModal");
const removeConfirmText = document.querySelector("#removeConfirmText");
const cancelRemove = document.querySelector("#cancelRemove");
const confirmRemove = document.querySelector("#confirmRemove");
const paymentModal = document.querySelector("#paymentModal");
const paymentModalBody = document.querySelector("#paymentModalBody");
const closePayment = document.querySelector("#closePayment");
const cancelPayment = document.querySelector("#cancelPayment");
const confirmPayment = document.querySelector("#confirmPayment");
const searchInput = document.querySelector("#dashboardSearch");
const sidebarStateKey = "solo_sidebar_collapsed";

const readStorage = (key, fallback) => {
  try {
    if (realMode) return runtime.read(key, fallback) ?? fallback;
    return JSON.parse(localStorage.getItem(key)) || fallback;
  } catch (_error) {
    return fallback;
  }
};

let pendingWrites = [];
const writeStorage = (key, value) => {
  if (!realMode) return localStorage.setItem(key, JSON.stringify(value));
  const pending = Promise.resolve(runtime.write(key, value));
  pending.catch(() => {});
  pendingWrites.push(pending);
  return pending;
};
const flush = async () => {
  const writes = pendingWrites;
  pendingWrites = [];
  await Promise.all(writes);
  if (runtime?.flush) await runtime.flush();
};
const normalizeProducts = (items) => (Array.isArray(items) && (items.length || realMode) ? items : realMode ? [] : defaultProducts).map((product, index) => ({
  ...product,
  id: product.id || `produk-${index + 1}`,
  name: product.name || "Produk Cetak",
  category: product.category || product.name || "Produk",
  price: Math.max(0, Number(product.price) || 0),
  rating: Math.min(5, Math.max(0, Number(product.rating) || (realMode ? 0 : 4.8))),
  sold: Math.max(0, Number(product.sold) || 0),
  art: product.art || defaultProducts[index % defaultProducts.length].art,
}));
const products = normalizeProducts(readStorage(productsKey, realMode ? [] : defaultProducts));
const refreshProducts = () => {
  if (realMode) products.splice(0, products.length, ...normalizeProducts(runtime.read(productsKey, [])));
};
const money = (value) => new Intl.NumberFormat("id-ID", { style: "currency", currency: "IDR", maximumFractionDigits: 0 }).format(value);
const stars = (rating) => `${"★".repeat(Math.round(rating))}${"☆".repeat(Math.max(0, 5 - Math.round(rating)))}`;
const escapeHtml = (value = "") => String(value).replaceAll("&", "&amp;").replaceAll("<", "&lt;").replaceAll(">", "&gt;").replaceAll('"', "&quot;").replaceAll("'", "&#039;");
const metadata = () => currentUser?.user_metadata || {};
const displayName = () => metadata().full_name || currentUser?.email?.split("@")[0] || "Pelanggan";
const packageSize = (product = {}) => Math.max(1, Math.trunc(Number(product.packSize) || (["banner", "poster"].includes(product.id) ? 1 : 100)));
const isCard = (product) => product?.id === 'kartu-nama';
const isPieceProduct = product => isCard(product)||(product?.quantityUnit|| (product?.packSize===1?'pcs':'paket'))==='pcs';
const packageLabel = (product) => isPieceProduct(product) ? 'pcs' : `paket (${packageSize(product)} pcs)`;
const specificationOptions = (product) => {
  if (isCard(product)) {
    const config = cardConfig(product);
    return { size: ['9 x 5.5 cm', 'Custom'], paper: Object.keys(config.materialPrices), finish: Object.keys(config.finishingPrices) };
  }
  const defaults = {
    size: product.id === "kartu-nama" ? ["9 x 5.5 cm", "9 x 5 cm"] : product.id === "banner" ? ["100 x 100 cm", "200 x 100 cm"] : ["A4", "A3"],
    paper: product.id === "banner" ? ["Flexi 280 gsm", "Flexi 340 gsm"] : ["Art Carton 260 gsm", "Art Paper 150 gsm"],
    finish: product.id === "banner" ? ["Tanpa finishing", "Mata ayam"] : ["Tanpa laminasi", "Doff", "Glossy"],
  };
  return Object.fromEntries(Object.entries(defaults).map(([key, fallback]) => {
    const config = variantConfig(product);
    const configured = key === 'paper' ? Object.keys(config.materialPrices) : key === 'finish' ? Object.keys(config.finishingPrices) : product.specificationOptions?.[key];
    return [key, Array.isArray(configured) && configured.length ? configured.map(String) : fallback];
  }));
};
const specificationDrafts = new Map();
const variantRate = (product,key,value) => { const config = isCard(product) ? cardConfig(product) : variantConfig(product); return key === "paper" ? config.materialPrices[value] : key === "finish" ? config.finishingPrices[value] : undefined; };
const variantUnavailable = (product,key,value) => ["paper","finish"].includes(key) && variantRate(product,key,value) == null;
const variantLabel = (product,key,value) => {
  if (!["paper","finish"].includes(key)) return value;
  const rate = variantRate(product,key,value);
  return `${value} - ${rate == null ? "Belum tersedia" : `${key === "finish" ? "+ " : ""}${money(rate)}/${isCard(product) ? "pcs" : "paket"}`}`;
};
const productDraft = (product) => {
  if (!specificationDrafts.has(product.id)) {
    const options = specificationOptions(product);
    specificationDrafts.set(product.id, { qty: isCard(product) ? cardConfig(product).defaultQty : 1, pricingVersion: isCard(product) ? 2 : undefined, notes: '', specifications: { size: options.size[0], paper: options.paper[0], finish: options.finish[0], ...(isCard(product) ? { width: 9, height: 5.5, orientation: 'horizontal' } : {}) } });
  }
  return specificationDrafts.get(product.id);
};
const specificationText = (item) => [item.specifications?.size === 'Custom' ? `${item.specifications.width} x ${item.specifications.height} cm (custom)` : item.specifications?.size, item.specifications?.orientation === 'vertical' ? 'Vertikal' : item.specifications?.orientation === 'horizontal' ? 'Horizontal' : '', item.specifications?.paper, item.specifications?.finish].filter(Boolean).join(' / ') || 'Spesifikasi belum dicatat';
const itemPackageLabel = (item) => item.quantityUnit === 'pcs' || isCard(productById(item.productId)) ? 'pcs' : `paket (${Number(item.packSize) || packageSize(productById(item.productId))} pcs)`;
const legacyCard = (item) => isCard(productById(item.productId)) && item.pricingVersion !== 2;
const itemQuote = (item) => { try { return legacyCard(item) ? { unitPrice: 0, subtotal: 0, unavailable: true } : quoteItem(productById(item.productId), item); } catch { return { unitPrice: 0, subtotal: 0, unavailable: true }; } };
const productReviews = (product) => {
  const reviews = getVisibleTestimonials().filter((review) => review.productId === product.id || review.product === product.name);
  if (!reviews.length) return "Belum ada ulasan";
  const rating = reviews.reduce((sum, review) => sum + review.rating, 0) / reviews.length;
  return `${stars(rating)} ${rating.toFixed(1)} (${reviews.length} ulasan)`;
};

const getDemoUser = () => {
  const sessionId = localStorage.getItem(demoSessionKey);
  const user = readStorage(demoUsersKey, []).find((item) => item.id === sessionId);
  if (!user) return null;
  return {
    id: user.id,
    email: user.email,
    user_metadata: { full_name: user.full_name, phone: user.phone },
  };
};

const normalizeCart = (cart) => cart
  .filter((item) => products.some((product) => product.id === item.productId))
  .map((item) => ({
    ...item,
    id: item.id || item.productId,
    productId: item.productId,
    qty: Math.min(100000, Math.max(1, Math.trunc(Number(item.qty) || 1))),
    selected: item.selected !== false && !legacyCard(item),
  }));
const getCart = () => normalizeCart(readStorage(cartKey, []));
const saveCart = (cart) => {
  writeStorage(cartKey, normalizeCart(cart));
  updateCartCount();
};
const getFavorites = () => readStorage(favoritesKey, []);
const resolveFavorite = key => {
  const ready=parseReadyFavorite(key);
  const product=products.find(p=>p.id===(ready?.productId||key));
  if(!product)return null;
  if(ready && !readyDesigns(product).some(d=>d.id===ready.designId&&d.enabled))return null;
  return {product,designId:ready?.designId||''};
};
const saveFavorites = favorites => writeStorage(favoritesKey,[...new Set(favorites.filter(key=>resolveFavorite(key)))]);
const isFavorite = (productId) => getFavorites().includes(productId);
const normalizeOrder = (order) => ({
  ...order,
  deliveryMethod: order.deliveryMethod || "Ambil di Toko",
  paymentMethod: order.paymentMethod || "Transfer Bank",
  paymentStatus: order.paymentStatus || "Menunggu Verifikasi DP",
  designFile: order.designFile || order.fileName || "Belum diunggah",
  designStatus: order.designStatus || "Belum diterima",
  items: Array.isArray(order.items) && order.items.length
    ? order.items
    : [{ productId: productByName(order.product)?.id || "kartu-nama", qty: 100, subtotal: Number(order.total) || 0 }],
});
const getOrders = () => readStorage(ordersKey, realMode ? [] : baseOrders).map(normalizeOrder);
const saveOrders = (orders) => writeStorage(ordersKey, orders.map(normalizeOrder));
const getNotifications = () => {
  const cutoff = Date.now() - 14 * 24 * 60 * 60 * 1000;
  return readStorage(notificationsKey, realMode ? [] : defaultNotifications).filter(item => {
    const timestamp = Date.parse(item.createdAt || item.date);
    return !Number.isFinite(timestamp) || timestamp > cutoff;
  });
};
const saveNotifications = (notifications) => {
  writeStorage(notificationsKey, notifications);
  updateNotificationCount();
};
const realGateways = defaultGateways.map((gateway) => ({ ...gateway, code: gateway.id === "cash-store" ? gateway.code : "", status: gateway.id === "cash-store" ? "Aktif" : "Nonaktif" }));
const normalizeGateways = (items) => (Array.isArray(items) ? items : realMode ? realGateways : defaultGateways).map((gateway, index) => ({
  id: gateway.id || `gateway-${index + 1}`,
  name: gateway.name || "Metode Pembayaran",
  type: gateway.type || "Manual",
  code: gateway.code || "-",
  apiKey: gateway.apiKey || "manual",
  status: gateway.status || "Aktif",
}));
const getGateways = () => withPaymentOptions(normalizeGateways(readStorage(gatewaysKey, realMode ? realGateways : defaultGateways)));
const normalizeTestimonials = (items) => (Array.isArray(items) ? items : realMode ? [] : defaultTestimonials).map((testimonial, index) => ({
  ...testimonial,
  id: testimonial.id || `testimoni-${index + 1}`,
  customer: testimonial.customer || "Pelanggan",
  product: testimonial.product || "Produk Cetak",
  rating: Math.min(5, Math.max(1, Number(testimonial.rating) || 1)),
  comment: testimonial.comment || "",
  status: testimonial.status || "Tampil",
}));
const getVisibleTestimonials = () => normalizeTestimonials(readStorage(testimonialsKey, realMode ? [] : defaultTestimonials)).filter((testimonial) => testimonial.status === "Tampil");
const productById = (id) => products.find((product) => product.id === id) || products[0];
const productByName = (name = "") => products.find((product) => name.toLowerCase().includes(product.name.toLowerCase()));
const orderTotals = (order) => {
  const discount = realMode ? Number(order.discount) || 0 : Math.round(order.total * 0.05);
  const afterDiscount = Number(order.amountDue ?? order.afterDiscount ?? (order.total - discount));
  const dp = Number(order.dp ?? Math.ceil(afterDiscount * 0.5));
  const paid = realMode ? Math.max(0, Number(order.paidAmount) || 0) : order.paymentStatus === "Lunas" ? afterDiscount : ["Sudah Bayar DP", "Menunggu Verifikasi Pelunasan"].includes(order.paymentStatus) ? dp : 0;
  return { discount, afterDiscount, dp, paid, remaining: Math.max(0, afterDiscount - paid) };
};
const paymentStatusLabel = (order) => order.paymentStatus;
const isOrderFinished = (order) => ["Selesai", "Dibatalkan"].includes(order.status);
const canCancelOrder = (order) => order.status === "Menunggu Konfirmasi" && orderTotals(order).paid === 0;
const canRetryDP = (order) => !isOrderFinished(order) && order.paymentStatus === 'DP Ditolak' && orderTotals(order).paid < orderTotals(order).dp;
const canSettleOrder = (order) => Boolean(order.productionProofId && order.productionCompletedAt) && ['Sedang Diproses', 'Siap Diambil'].includes(order.status) && orderTotals(order).remaining > 0 && ["Sudah Bayar DP", "Pelunasan Ditolak"].includes(order.paymentStatus);
const paymentKind = (order) => canRetryDP(order) ? "dp" : canSettleOrder(order) ? "settlement" : null;
const paymentAmount = (order, kind) => {
  const totals = orderTotals(order);
  return kind === "dp" ? Math.max(0, Math.min(totals.remaining, totals.dp - totals.paid)) : totals.remaining;
};
const rejectionReason = (order) => order.paymentRejectionReason || order.rejectionReason || "";
const gatewayGroup = method => {
 const gateway=getGateways().find(g=>g.name===settlementMethodLabel(method));
 const type=String(gateway?.type||'').trim().toLowerCase();
 if(['e_wallet','e-wallet','ewallet','dompet digital'].includes(type))return 'E-Wallet';
 if(type==='qris')return 'QRIS';
 if(['cash','tunai'].includes(type)||method==='Cash')return 'Tunai';
 return 'Transfer Bank';
};
const settlementOptions = (order) => {
  const activeGateways = getGateways()
    .filter((gateway) => gateway.status === "Aktif")
    .filter((gateway) => !realMode || gateway.name === "Cash di Toko" || Boolean(gateway.code?.trim()) && !["BCA-1234567890", "DANA/OVO/GOPAY-082180009297", "QRIS-SOLO-PERCETAKAN"].includes(gateway.code))
    .map((gateway) => ['cash','tunai'].includes(String(gateway.type).trim().toLowerCase())||gateway.name==='Cash di Toko' ? 'Cash' : gateway.name)
    .filter((method) => gatewayGroup(method)!=='Tunai'||(order.deliveryMethod==='Ambil di Toko'&&canSettleOrder(order)));
  return realMode ? activeGateways : activeGateways.length ? activeGateways : ["Transfer Bank", "E-Wallet", "QRIS"];
};
const activeSettlementMethod = (order) => {
  const options = settlementOptions(order);
  if (!options.includes(selectedSettlementMethod)) selectedSettlementMethod = options[0];
  return selectedSettlementMethod;
};
const settlementMethodLabel = (method) => method === "Cash" ? "Cash di Toko" : method;
const renderGatewayDestination = (method, destination = "") => {
  const text = String(destination).trim();
  if (method === "QRIS") {
    try {
      const url = new URL(text);
      if (url.protocol === "https:" && !url.username && !url.password) {
        return `<div><img data-qris-image src="${escapeHtml(url.href)}" alt="QRIS pembayaran yang dikonfigurasi toko" referrerpolicy="no-referrer" style="display:block;width:280px;max-width:100%;aspect-ratio:1;object-fit:contain" /><p data-qris-error role="alert" hidden>Gambar QRIS gagal dimuat. Hubungi admin untuk memastikan tujuan pembayaran.</p><a href="${escapeHtml(url.href)}" target="_blank" rel="noopener noreferrer" referrerpolicy="no-referrer">Buka gambar QRIS</a></div>`;
      }
    } catch (_error) { /* Destinations that are not image URLs remain plain text. */ }
  }
  return `<strong>${escapeHtml(text || "Tujuan pembayaran belum tersedia")}</strong>`;
};

document.addEventListener("error", (event) => {
  if (!event.target.matches?.("img[data-qris-image]")) return;
  event.target.hidden = true;
  event.target.style.display = "none";
  const message = event.target.parentElement.querySelector("[data-qris-error]");
  if (message) message.hidden = false;
}, true);

const settlementInstruction = (method, order, kind = paymentKind(order)) => {
  const remaining = money(paymentAmount(order, kind));
  const gateway = getGateways().find((item) => item.name === settlementMethodLabel(method));
  return {
    title: gateway?.name || "Pembayaran belum tersedia",
    detail: method === "Cash" ? gateway?.code || "Bayar langsung di kasir" : gateway?.code || "Tujuan pembayaran belum tersedia",
    note: method === "Cash" ? `Bawa nomor pesanan ${order.id}. Pembayaran tunai diverifikasi kasir saat pengambilan.` : `Bayar sebesar ${remaining} ke tujuan di atas dan sertakan nomor pesanan ${order.id}, lalu unggah bukti pembayaran.`,
  };
};
const renderPaymentModalBody = (order, kind = paymentKind(order)) => {
  const method = activeSettlementMethod(order);
  const instruction = settlementInstruction(method, order, kind);
  const isDelivery = order.deliveryMethod === "Dikirim";
  const options = settlementOptions(order).map((option) => `
    <label class="payment-method-option">
      <input type="radio" name="paymentSettlementMethod" value="${escapeHtml(option)}" ${method === option ? "checked" : ""} />
      <span>${escapeHtml(settlementMethodLabel(option))}</span>
    </label>
  `).join("");
  return `
    <div class="payment-modal-body">
      <div class="payment-summary-card">
        <div><span>No. Pesanan</span><strong>${escapeHtml(order.id)}</strong></div>
        <div><span>${kind === "dp" ? "Tagihan DP" : "Sisa Pelunasan"}</span><strong>${money(paymentAmount(order, kind))}</strong></div>
      </div>
      ${rejectionReason(order) ? `<p class="order-notice danger">Alasan penolakan: ${escapeHtml(rejectionReason(order))}</p>` : ""}
      <p class="payment-flow-note">${kind === "dp" ? "Pembayaran DP akan diperiksa admin sebelum pesanan diproses." : isDelivery ? "Pesanan akan dikirim setelah pelunasan dikonfirmasi. Metode cash tidak tersedia untuk pengiriman." : "Untuk ambil di toko, pelunasan dapat dilakukan sebelum datang atau dibayar cash saat pengambilan."}</p>
      <div class="payment-method-grid">${options}</div>
      <section class="payment-instruction-card">
        <span>Instruksi ${escapeHtml(instruction.title)}</span>
        ${renderGatewayDestination(method, instruction.detail)}
        <p>${escapeHtml(instruction.note)}</p>
      </section>
      ${method === "Cash" ? `<p class="payment-proof-note">Tidak perlu mengunggah bukti pembayaran untuk cash. Kasir akan memverifikasi saat pembayaran diterima.</p>` : `<label class="payment-proof-field">Upload bukti pembayaran ${kind === "dp" ? "DP" : "pelunasan"} <input type="file" accept=".jpg,.jpeg,.png,.pdf" /><small>Format JPG, PNG, atau PDF.</small></label>`}
    </div>
  `;
};
const selectedCartItems = () => getCart().filter((item) => item.selected);
const cartTotal = (selectedOnly = true) => getCart().reduce((sum, item) => {
  if (selectedOnly && !item.selected) return sum;
  return sum + itemQuote(item).subtotal;
}, 0);
const updateCartCount = () => {
  if (cartCount) cartCount.textContent = String(getCart().length);
};
const updateNotificationCount = () => {
  if (notificationCount) {
    const unread = getNotifications().filter(item => !item.read).length;
    notificationCount.textContent = String(unread);
    notificationCount.hidden = unread === 0;
    notificationCount.parentElement?.classList.toggle('has-unread-notifications', unread > 0);
  }
};
const goLogin = () => {
  window.location.href = "login.html";
};

const openLogoutConfirm = () => {
  logoutConfirmModal.hidden = false;
  document.body.classList.add("modal-open");
  cancelLogout.focus();
};

const closeLogoutConfirm = () => {
  logoutConfirmModal.hidden = true;
  document.body.classList.remove("modal-open");
};

const logoutUser = async () => {
  if (realMode) { await flush(); await api("/api/auth/logout", { method: "POST" }); goLogin(); return; }
  if (supabase) await supabase.auth.signOut();
  localStorage.removeItem(demoSessionKey);
  goLogin();
};

const openRemoveConfirm = (productId) => {
  const product = productById(getCart().find((item) => item.id === productId)?.productId);
  pendingRemoveProductId = productId;
  removeConfirmText.textContent = `Apakah Anda yakin ingin menghapus ${product.name} dari keranjang? Produk ini dapat ditambahkan kembali dari katalog.`;
  removeConfirmModal.hidden = false;
  document.body.classList.add("modal-open");
  cancelRemove.focus();
};

const closeRemoveConfirm = () => {
  pendingRemoveProductId = "";
  removeConfirmModal.hidden = true;
  document.body.classList.remove("modal-open");
};

const openPaymentModal = (orderId) => {
  const order = getOrders().find((item) => item.id === orderId);
  if (!order || !paymentKind(order)) return;
  activePaymentKind = paymentKind(order);
  activePaymentOrderId = orderId;
  settlementEvidence = null;
  activeSettlementMethod(order);
  paymentModalBody.innerHTML = renderPaymentModalBody(order, activePaymentKind);
  confirmPayment.textContent = activePaymentKind === "dp" ? "Ajukan Pembayaran DP" : "Ajukan Pelunasan";
  paymentModal.hidden = false;
  document.body.classList.add("modal-open");
  confirmPayment.focus();
};

const closePaymentModal = () => {
  activePaymentOrderId = "";
  activePaymentKind = "settlement";
  paymentModal.hidden = true;
  paymentModalBody.innerHTML = "";
  document.body.classList.remove("modal-open");
};

const refreshPaymentModal = () => {
  const order = getOrders().find((item) => item.id === activePaymentOrderId);
  if (!order || !paymentModalBody) return;
  paymentModalBody.innerHTML = renderPaymentModalBody(order, activePaymentKind);
};

const setActiveNav = () => {
  document.querySelectorAll("[data-view]").forEach((button) => {
    button.classList.toggle("active", button.dataset.view === currentView);
  });
};

const setSidebarCollapsed = (isCollapsed) => {
  shell.classList.toggle("sidebar-collapsed", isCollapsed);
  sidebarToggle.setAttribute("aria-expanded", String(!isCollapsed));
  sidebarToggle.setAttribute("aria-label", isCollapsed ? "Buka sidebar" : "Tutup sidebar");
  writeStorage(sidebarStateKey, isCollapsed);
};

let navigationVersion = 0;
let customerGallery = [];
let galleryError = '';
const setView = async (view) => {
  const version = ++navigationVersion;
  try {
    await flush();
    if (realMode) await runtime.refresh();
    if (version !== navigationVersion) return;
    refreshProducts();
    if (view === 'notifications') {
      const items = getNotifications();
      const isPromotion = item => /promo|diskon|discount|voucher/i.test(item.type || '');
      if (items.some(item => !item.read && isPromotion(item))) {
        saveNotifications(items.map(item => isPromotion(item) ? { ...item, read: true } : item));
        await flush();
      }
    }
    if (view === 'gallery') {
      try { customerGallery = await api('/api/gallery'); galleryError = ''; }
      catch (error) {
        customerGallery = [];
        galleryError = error.code === 'SETUP_REQUIRED' || ['42703','42P01','42883'].includes(error.supabaseCode)
          ? 'Galeri belum diaktifkan oleh admin.'
          : error.status === 0 ? 'Galeri belum dapat dimuat. Periksa koneksi internet Anda.'
          : 'Galeri belum dapat dimuat. Silakan coba kembali.';
      }
    }
  } catch (error) { showError(error); return; }
  if (view === 'checkout') {
    const unavailable = selectedCartItems().some(item => itemQuote(item).unavailable);
    if (unavailable) {
      await showFeedback({title:'Periksa Spesifikasi',message:'Harga salah satu pilihan bahan atau finishing belum tersedia. Atur ulang produk melalui Detail di keranjang.'});
      return setView('cart');
    }
    const missing = selectedCartItems().filter(item => !item.fileId);
    if (missing.length) {
      await showFeedback({ title: 'Desain belum diunggah',
        message: `Unggah desain untuk ${missing.map(item => productById(item.productId).name).join(', ')} sebelum melanjutkan checkout. Keterangan desain tetap opsional.`,
        confirmLabel: 'Kembali ke Keranjang' });
      return setView('cart');
    }
  }
  currentView = view;
  setActiveNav();
  render();
  window.scrollTo({ top: 0, behavior: 'auto' });
  closeCustomerMobileMenu();
  content.focus({ preventScroll: true });
};

const canRefreshOnFocus = () => Boolean(currentUser)
  && !["detail", "upload", "cart", "checkout", "profile", "settings"].includes(currentView)
  && !content.querySelector("form, [contenteditable='true']")
  && !document.activeElement?.matches?.("input, textarea, select, [contenteditable='true']")
  && [paymentModal, logoutConfirmModal, removeConfirmModal].every((modal) => !modal || modal.hidden);
let focusRefreshPending = false;
window.addEventListener("focus", async () => {
  if (!realMode || focusRefreshPending || !canRefreshOnFocus()) return;
  focusRefreshPending = true;
  const version = navigationVersion;
  const view = currentView;
  try {
    await flush();
    if (version !== navigationVersion || view !== currentView || !canRefreshOnFocus()) return;
    await runtime.refresh();
    if (version !== navigationVersion || view !== currentView || !canRefreshOnFocus()) return;
    refreshProducts();
    render();
  } catch (error) { showError(error); }
  finally { focusRefreshPending = false; }
});

const productThumb = product => productImageSource(product)
  ? `<div class="dash-product-thumb uploaded-product-image"><img src="${productImageSource(product)}" alt="${escapeHtml(product.name)}" loading="lazy" /></div>`
  : `<div class="dash-product-thumb ${escapeHtml(product.art)}" aria-hidden="true"></div>`;
setInterval(async () => {
  if (document.hidden || focusRefreshPending || !['status','orderDetail'].includes(currentView) || !canRefreshOnFocus() || document.querySelector('dialog[open]')) return;
  focusRefreshPending = true;
  const view = currentView;
  const version = navigationVersion;
  try {
    await flush();
    const before = JSON.stringify(getOrders());
    await runtime.refresh();
    if (version === navigationVersion && view === currentView && canRefreshOnFocus() && !document.querySelector('dialog[open]') && before !== JSON.stringify(getOrders())) render();
  } catch { /* Keep the last confirmed state; explicit actions report errors. */ }
  finally { focusRefreshPending = false; }
}, 8000);
const categoryIcon = (id) => {
  const icons = {
    "kartu-nama": '<svg viewBox="0 0 24 24"><path d="M4 7h16v10H4z" /><path d="M7 11h5" /><path d="M7 14h8" /><path d="M16 10h2" /></svg>',
    brosur: '<svg viewBox="0 0 24 24"><path d="M6 4h9l3 3v13H6z" /><path d="M14 4v4h4" /><path d="M9 12h6" /><path d="M9 16h5" /></svg>',
    banner: '<svg viewBox="0 0 24 24"><path d="M5 4v16" /><path d="M19 4v16" /><path d="M5 6h14v9H5z" /><path d="m8 12 2-2 3 3 2-2 2 2" /></svg>',
    stiker: '<svg viewBox="0 0 24 24"><path d="M5 12a7 7 0 1 1 7 7H6a1 1 0 0 1-1-1z" /><path d="M12 19c0-3 2-5 5-5" /></svg>',
    undangan: '<svg viewBox="0 0 24 24"><path d="M4 7h16v11H4z" /><path d="m4 8 8 6 8-6" /><path d="m4 18 6-5" /><path d="m20 18-6-5" /></svg>',
    poster: '<svg viewBox="0 0 24 24"><path d="M6 3h12v18H6z" /><path d="M9 7h6" /><path d="M9 11h6" /><path d="M9 15h4" /></svg>',
    notebook: '<svg viewBox="0 0 24 24"><path d="M7 4h11v16H7z" /><path d="M7 8h11" /><path d="M10 12h5" /><path d="M10 16h4" /><path d="M5 7h3" /><path d="M5 12h3" /><path d="M5 17h3" /></svg>',
    lainnya: '<svg viewBox="0 0 24 24"><path d="M5 5h5v5H5z" /><path d="M14 5h5v5h-5z" /><path d="M5 14h5v5H5z" /><path d="M14 14h5v5h-5z" /></svg>',
  };
  return icons[id] || icons.poster;
};
const homeCategories = [
  { id: "kartu-nama", label: "Kartu Nama", category: "Kartu Nama", tone: "blue" },
  { id: "brosur", label: "Brosur", category: "Brosur", tone: "pink" },
  { id: "banner", label: "Banner", category: "Banner", tone: "blue" },
  { id: "lainnya", label: "Lainnya", category: "", tone: "gray" },
];
const productCard = (product) => `
  <article class="dash-product-card">
    <button class="favorite-toggle ${isFavorite(product.id) ? "active" : ""}" type="button" data-action="toggle-favorite" data-product="${product.id}" aria-label="${isFavorite(product.id) ? "Hapus dari favorit" : "Tambah ke favorit"}">
      <svg viewBox="0 0 24 24" aria-hidden="true"><path d="M20.8 4.6a5.4 5.4 0 0 0-7.7 0L12 5.7l-1.1-1.1a5.4 5.4 0 0 0-7.7 7.7L12 21l8.8-8.7a5.4 5.4 0 0 0 0-7.7Z" /></svg>
    </button>
    ${productThumb(product)}
    <h3>${escapeHtml(product.name)}</h3>
    <strong>${money(product.price)} / ${escapeHtml(packageLabel(product))}</strong>
    <p>${escapeHtml(productReviews(product))}</p>
    <button class="btn btn-blue btn-full" type="button" data-action="detail" data-product="${product.id}">Lihat Detail</button>
  </article>
`;
const readyExample = product => {
  if (product.readyDesignId) return product;
  const options=specificationOptions(product);
  return {...product,readyEnabled:true,readyExample:true,readyDesignName:`Desain-${product.id}.png`,readyQty:isCard(product)?cardConfig(product).defaultQty:1,readySpecifications:{size:options.size[0],paper:options.paper[0],finish:options.finish[0],...(isCard(product)?{width:9,height:5.5,orientation:'horizontal'}:{})}};
};
const exampleDesignSvg = product => {
  const name=escapeHtml(product.name);
  const w=isCard(product)?900:1000,h=isCard(product)?550:product.id==='banner'?1000:1414;
  return `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}"><rect width="100%" height="100%" fill="#f6faff"/><path d="M0 0H${w}V100L0 200Z" fill="#0864dc"/><circle cx="${w}" cy="${h}" r="290" fill="#ffbf30"/><rect x="60" y="${h-105}" width="180" height="10" rx="5" fill="#0864dc"/><text x="60" y="${isCard(product)?250:430}" font-family="Arial,sans-serif" font-size="${isCard(product)?44:64}" font-weight="700" fill="#10345b">${name}</text><text x="60" y="${isCard(product)?310:520}" font-family="Arial,sans-serif" font-size="30" fill="#306080">Solusi Cetak untuk Bisnis Anda</text><text x="60" y="${h-55}" font-family="Arial,sans-serif" font-size="23" fill="#10345b">SOLO PERCETAKAN</text></svg>`;
};
const exampleDesignFile = async product => {
  const svg=exampleDesignSvg(product);
  const url=URL.createObjectURL(new Blob([svg],{type:'image/svg+xml'}));
  try {
    const image=new Image();image.src=url;await image.decode();
    const canvas=document.createElement('canvas');canvas.width=image.naturalWidth;canvas.height=image.naturalHeight;
    canvas.getContext('2d').drawImage(image,0,0);
    const blob=await new Promise(resolve=>canvas.toBlob(resolve,'image/png'));
    if (!blob) throw new Error('Desain siap cetak gagal dibuat.');
    return new File([blob],product.readyDesignName,{type:'image/png'});
  } finally { URL.revokeObjectURL(url); }
};
const readyPreview = product => product.readyExample
  ? `<div class="dash-product-thumb ready-design-preview"><img src="data:image/svg+xml,${encodeURIComponent(exampleDesignSvg(product))}" alt="${escapeHtml(product.readyTitle||product.name)}" /></div>`
  : `<div class="dash-product-thumb ready-design-preview" data-ready-preview="${escapeHtml(product.readyDesignId||'')}" data-ready-name="${escapeHtml(product.readyTitle||product.name)}"><span>Memuat desain…</span></div>`;
const readyPreviewCache = new Map();
const hydrateReadyPreviews = async (root=content) => {
  await Promise.allSettled([...root.querySelectorAll('[data-ready-preview]')].map(async node=>{
    const id=node.dataset.readyPreview;if(!id)return;
    try {
      let entry=readyPreviewCache.get(id);
      if(!entry || entry.expires<Date.now()) {
        entry={expires:Date.now()+3000000,promise:api(`/api/uploads/${encodeURIComponent(id)}`)};
        readyPreviewCache.set(id,entry);
      }
      const file=await entry.promise;
      if(!node.isConnected)return;
      node.replaceChildren();
      if(/^image\//.test(file.type||'')) {
        const image=new Image();image.alt=node.dataset.readyName;image.loading='lazy';
        image.onerror=()=>{node.textContent='Gambar desain gagal dimuat.';readyPreviewCache.delete(id);};
        image.src=file.url;node.append(image);
      } else if(file.type==='application/pdf' && node.closest('.ready-product-dialog')) {
        const frame=document.createElement('iframe');frame.src=file.url;frame.title='Pratinjau desain PDF';node.append(frame);
      } else {
        const label=document.createElement('span');label.textContent=file.type==='application/pdf'?'Desain PDF':file.name;
        node.append(label);
      }
      const link=document.createElement('a');link.href=file.url;link.target='_blank';link.rel='noopener';link.className='ready-open-design';link.textContent='Buka Desain';node.append(link);
    }catch{
      readyPreviewCache.delete(id);
      if(node.isConnected){node.replaceChildren();const message=document.createElement('span');message.textContent='Desain belum dapat dimuat.';const retry=document.createElement('button');retry.type='button';retry.className='btn btn-ghost';retry.textContent='Coba Lagi';retry.dataset.action='ready-preview-retry';node.append(message,retry);}
    }
  }));
};
const readyOrderDrafts = new Map();
const readyDraftKey = (product,designId) => JSON.stringify([product.id,designId,product.readyDesignId||product.readyDesignName]);
const readyDraftFor = (product,designId) => {
  const saved=readyOrderDrafts.get(readyDraftKey(product,designId));
  return saved?{...saved,specifications:{...saved.specifications}}:{qty:Number(product.readyQty),specifications:{...product.readySpecifications},...(isCard(product)?{pricingVersion:2}:{})};
};
const openReadyDetail = (productId,designId) => {
  const original=productById(productId);
  const design=readyDesigns(original).find(d=>d.id===designId);
  if(!design?.enabled)throw new Error('Desain tidak tersedia. Muat ulang katalog.');
  const product=applyReadyDesign(original,design);
  const draft=readyDraftFor(product,designId);
  const options=specificationOptions(product);
  const choices=(key)=>[...new Set([draft.specifications[key],...options[key]].filter(Boolean))].map(value=>`<option value="${escapeHtml(value)}" ${value===draft.specifications[key]?'selected':''} ${variantUnavailable(product,key,value)?'disabled':''}>${escapeHtml(variantLabel(product,key,value))}</option>`).join('');
  const dialog=document.createElement('dialog');dialog.className='ready-product-dialog';
  dialog.innerHTML=`<div class="ready-detail-heading"><h2>${escapeHtml(product.readyTitle||product.name)}</h2><button type="button" class="btn btn-ghost" data-close-ready>Tutup</button></div><div class="ready-detail-layout">${readyPreview(product)}<form class="ready-order-options"><p class="ready-detail-category">${escapeHtml(product.category)} · Siap Cetak</p><div class="ready-price-summary"><span>Total Harga</span><h3 data-ready-total></h3><small data-ready-unit></small></div><div class="spec-grid"><label>Ukuran<select data-ready-field="size">${choices('size')}</select></label><label>Bahan<select data-ready-field="paper">${choices('paper')}</select></label><label>Finishing<select data-ready-field="finish">${choices('finish')}</select></label><label>Jumlah ${isPieceProduct(product)?'pcs':'paket'}<input data-ready-field="qty" type="number" min="1" max="100000" step="1" required value="${draft.qty}" /></label></div>${isCard(product)?`<div class="spec-grid" data-ready-custom><label>Lebar (cm)<input data-ready-field="width" type="number" min="3" max="20" step="0.1" value="${draft.specifications.width||9}" /></label><label>Tinggi (cm)<input data-ready-field="height" type="number" min="3" max="20" step="0.1" value="${draft.specifications.height||5.5}" /></label></div><input type="hidden" data-ready-field="orientation" value="horizontal">`:''}<p class="ready-file-label">Desain: ${escapeHtml(product.readyDesignName)}</p><p data-ready-error role="alert"></p><button type="button" class="btn btn-blue btn-full" data-action="ready-checkout" data-product="${escapeHtml(productId)}" data-design="${escapeHtml(designId)}">Pesan Sekarang</button></form></div>`;
  const update=()=>{
    const next={...draft,specifications:{...draft.specifications}};
    dialog.querySelectorAll('[data-ready-field]').forEach(control=>{
      const key=control.dataset.readyField;
      if(key==='qty')next.qty=Number(control.value);
      else next.specifications[key]=['width','height'].includes(key)?Number(control.value):control.value;
    });
    readyOrderDrafts.set(readyDraftKey(product,designId),next);
    const custom=dialog.querySelector('[data-ready-custom]');if(custom)custom.hidden=next.specifications.size!=='Custom';
    const button=dialog.querySelector('[data-action="ready-checkout"]');
    try {
      const quoted=quoteItem(product,next);
      dialog.querySelector('[data-ready-total]').textContent=money(quoted.subtotal);
      dialog.querySelector('[data-ready-unit]').textContent=`${money(quoted.unitPrice)} / ${packageLabel(product)} · ${next.qty} ${isPieceProduct(product)?'pcs':`paket (${next.qty*packageSize(product)} pcs)`}`;
      dialog.querySelector('[data-ready-error]').textContent='';button.disabled=false;
    }catch(error){dialog.querySelector('[data-ready-total]').textContent='—';dialog.querySelector('[data-ready-unit]').textContent='';dialog.querySelector('[data-ready-error]').textContent=error.message;button.disabled=true;}
  };
  dialog.querySelector('form').onsubmit=event=>event.preventDefault();
  dialog.querySelectorAll('[data-ready-field]').forEach(control=>{control.addEventListener('input',update);control.addEventListener('change',update);});
  dialog.querySelector('[data-close-ready]').onclick=()=>dialog.close();
  dialog.addEventListener('close',()=>dialog.remove(),{once:true});
  content.append(dialog);dialog.showModal();update();void hydrateReadyPreviews(dialog);
};
const readyProductCard = (original, designId = '') => {
  const product=designId?applyReadyDesign(original,readyDesigns(original).find(d=>d.id===designId)):readyExample(original);
  const draft={qty:Number(product.readyQty),specifications:{...product.readySpecifications},...(isCard(product)?{pricingVersion:2}:{})};
  let quote;
  if (product.readyEnabled && (product.readyDesignId || product.readyExample)) {
    try { quote=quoteItem(product,draft); } catch { /* Unpriced configurations cannot be ordered. */ }
  }
  const preview=readyPreview(product);
  const favoriteKey=readyFavoriteKey(product.id,designId);
  return `<article class="dash-product-card ready-product-card">
    <button class="favorite-toggle ${isFavorite(favoriteKey)?'active':''}" type="button" data-action="toggle-favorite" data-product="${escapeHtml(product.id)}" data-design="${escapeHtml(designId)}" aria-pressed="${isFavorite(favoriteKey)}" aria-label="${isFavorite(favoriteKey)?'Hapus desain dari favorit':'Tambah desain ke favorit'}"><svg viewBox="0 0 24 24" aria-hidden="true"><path d="M20.8 4.6a5.4 5.4 0 0 0-7.7 0L12 5.7l-1.1-1.1a5.4 5.4 0 0 0-7.7 7.7L12 21l8.8-8.7a5.4 5.4 0 0 0 0-7.7Z" /></svg></button>
    ${preview}
    <h3>${escapeHtml((product.readyTitle || product.name).replace(/(?:\s*[·-]?\s*Siap Cetak)+$/i,''))} · Siap Cetak</h3>
    ${quote ? `<strong>${money(quote.unitPrice ?? quote.subtotal / draft.qty)} / ${escapeHtml(packageLabel(product))}</strong>` : '<p>Harga belum tersedia.</p>'}
    <div class="ready-card-actions"><button class="btn btn-ghost btn-full" type="button" data-action="ready-detail" data-product="${product.id}" data-design="${escapeHtml(designId)}" ${quote?'':'disabled'}>Detail</button><button class="btn btn-blue btn-full" type="button" data-action="ready-checkout" data-product="${product.id}" data-design="${escapeHtml(designId)}" ${quote?'':'disabled'}>Pesan Sekarang</button></div>
  </article>`;
};
const catalogProductCards = (product) => productCard(product) + readyDesigns(product).filter(d=>d.enabled).map(d=>readyProductCard(product,d.id)).join('');
const sectionTitle = (title, action = "") => `<div class="dash-section-title"><h1>${title}</h1>${action}</div>`;
const homeProductCard = (product) => `
  <article class="home-product-card">
    ${productThumb(product)}
    <h3>${escapeHtml(product.name)}</h3>
    <span>Mulai dari</span>
    <strong>${money(product.price)} / ${escapeHtml(packageLabel(product))}</strong>
    <button class="btn btn-blue btn-full" type="button" data-action="detail" data-product="${product.id}">Lihat Detail</button>
  </article>
`;

const renderHome = () => `
  <section class="dashboard-welcome-banner">
    <div class="welcome-copy">
      <h1><span>Selamat Datang,</span><strong>${escapeHtml(displayName())}!</strong></h1>
      <p class="welcome-lead">Yuk, lanjutkan pesanan atau temukan produk cetak yang kamu butuhkan.</p>
      <div class="welcome-actions">
        <button class="btn btn-welcome-order" type="button" data-view="catalog">Pesan Sekarang</button>
      </div>
    </div>
  </section>
  <section class="home-panel">
    ${sectionTitle("Kategori Produk", '<button class="link-button" type="button" data-view="catalog">Lihat Semua</button>')}
    <div class="home-category-strip">
      ${homeCategories.map((item) => `
      <button type="button" data-action="${item.category ? "filter" : "clear-search"}" data-category="${item.category}">
        <span class="category-icon tone-${item.tone}" aria-hidden="true">${categoryIcon(item.id)}</span>
        <strong>${escapeHtml(item.label)}</strong>
      </button>
    `).join("")}
    </div>
  </section>
  <section class="home-panel featured-products-panel">
    ${sectionTitle("Produk Unggulan", '<button class="link-button" type="button" data-view="catalog">Lihat Semua</button>')}
    <div class="home-featured-wrap">
      <button class="slider-arrow" type="button" data-view="catalog" aria-label="Lihat katalog sebelumnya">‹</button>
      <div class="home-featured-grid">${products.slice(0, 6).map(homeProductCard).join("")}</div>
      <button class="slider-arrow" type="button" data-view="catalog" aria-label="Lihat katalog berikutnya">›</button>
    </div>
  </section>
`;

const renderCatalog = () => {
  const query = searchInput.value.trim().toLowerCase();
  const filtered = products.filter((product) => {
    const matchesCategory = !activeCategory || product.category === activeCategory;
    const matchesSearch = !query || [product.name, product.category].some((field) => field.toLowerCase().includes(query));
    return matchesCategory && matchesSearch;
  });
  return `
    ${sectionTitle("Katalog Produk")}
    <nav class="catalog-category-picker" aria-label="Kategori produk">
      <button class="catalog-all ${activeCategory ? '' : 'active'}" type="button" data-action="clear-search" aria-pressed="${!activeCategory}">Semua</button>
      <details class="catalog-category-menu">
        <summary class="${activeCategory ? 'active' : ''}"><span>Lainnya</span><span aria-hidden="true">⌄</span></summary>
        <div class="catalog-category-options" aria-label="Pilih kategori">
          <strong>Pilih Kategori</strong>
          ${[...new Set(products.map(product => product.category).filter(Boolean))].map(category => `<button class="${activeCategory === category ? 'active' : ''}" type="button" data-action="filter" data-category="${escapeHtml(category)}" aria-pressed="${activeCategory === category}">${escapeHtml(category)}</button>`).join('')}
        </div>
      </details>
      ${activeCategory ? `<span class="catalog-selected-category">${escapeHtml(activeCategory)}</span>` : ''}
    </nav>
    ${filtered.length ? `<section class="dash-product-grid catalog-product-grid">${filtered.map(catalogProductCards).join("")}</section>` : `<section class="empty-state"><h2>Produk tidak ditemukan</h2><p>Coba pilih kategori lain atau hapus kata kunci pencarian.</p></section>`}
  `;
};

const renderFavorites = () => {
  const favorites = getFavorites().map(resolveFavorite).filter(Boolean);
  return `
    ${sectionTitle("Favorit Saya")}
    <section class="empty-state favorite-intro">
      <h2>Produk favorit untuk pemesanan cepat</h2>
      <p>Tekan ikon love di kartu produk untuk menyimpan atau menghapus produk favorit.</p>
    </section>
    ${favorites.length ? `<section class="dash-product-grid catalog-product-grid">${favorites.map(({product,designId})=>designId?readyProductCard(product,designId):productCard(product)).join("")}</section>` : `<section class="empty-state"><h2>Belum ada produk favorit</h2><p>Buka katalog produk, lalu tekan ikon love pada produk yang ingin disimpan.</p><button class="btn btn-primary" type="button" data-view="catalog">Buka Katalog</button></section>`}
  `;
};

const renderDetail = () => {
  const product = productById(selectedProductId);
  if (!product) return `${sectionTitle("Katalog Produk")}<p>Produk belum tersedia.</p>`;
  if (isCard(product)) return renderCardDetail(product);
  const draft = productDraft(product);
  const fields = specificationOptions(product);
  return `
    <button class="back-link" type="button" data-view="catalog">Beranda / Katalog Produk / ${escapeHtml(product.name)}</button>
    <section class="detail-layout">
      <div class="detail-gallery">
        ${productThumb(product)}
        <div class="mini-gallery"><span class="${escapeHtml(product.art)}"></span></div>
      </div>
      <div class="detail-panel">
        <h1>${escapeHtml(product.name)}</h1>
        <p>${escapeHtml(productReviews(product))}</p>
        <strong class="detail-price" data-variant-unit>${money(product.price)} / ${escapeHtml(packageLabel(product))}</strong>
        <div class="spec-grid">
          ${[["size", "Ukuran"], ["paper", "Bahan"], ["finish", "Finishing"]].map(([key, label]) => `<label>${label} <select data-specification="${key}">${fields[key].map((value) => `<option ${variantUnavailable(product,key,value) ? "disabled" : ""} value="${escapeHtml(value)}" ${draft.specifications[key] === value ? "selected" : ""}>${escapeHtml(variantLabel(product,key,value))}</option>`).join("")}</select></label>`).join("")}
          ${product.id!=='banner'?`<label>Satuan Pesanan<select id="orderUnitChoice"><option value="pcs" ${(draft.orderUnit||(isPieceProduct(product)?'pcs':'paket'))==='pcs'?'selected':''}>pcs</option><option value="paket" ${(draft.orderUnit||(isPieceProduct(product)?'pcs':'paket'))!=='pcs'?'selected':''}>Paket (100 pcs)</option></select></label>`:''}
          <label>Jumlah (${draft.orderUnit|| (isPieceProduct(product)?'pcs':'paket')}) <input id="productPackageQty" type="number" min="1" max="100000" step="1" value="${draft.qty}" required /></label>
        </div>
        <div class="detail-columns">
          <div><p data-package-summary>${draft.qty} ${escapeHtml(packageLabel(product))} = ${draft.qty * packageSize(product)} pcs</p><p data-specification-summary>${escapeHtml(specificationText(draft))}</p></div>
          <div class="estimate-card"><span>Total Harga</span><strong data-product-total>${money(itemQuote({ ...draft, productId: product.id }).subtotal)}</strong><button class="btn btn-primary btn-full" type="button" data-action="upload" data-product="${escapeHtml(product.id)}">Tambah ke Keranjang</button></div>
        </div>
      </div>
    </section>
  `;
};

const renderCardDetail = (product) => {
  const draft = productDraft(product);
  const config = cardConfig(product);
  let quote;
  try { quote = quoteItem(product, draft); } catch { quote = { unitPrice: config.basePrice, subtotal: 0 }; }
  const options = (rates, selected) => Object.entries(rates).map(([name, price]) => `<option value="${escapeHtml(name)}" ${name === selected ? 'selected' : ''} ${price === null ? 'disabled' : ''}>${escapeHtml(name)}${price === null ? ' (belum tersedia)' : ''}</option>`).join('');
  return `
    <button class="back-link" type="button" data-view="catalog">Katalog Produk / Kartu Nama</button>
    <section class="detail-layout business-card-detail">
      <div class="detail-gallery business-card-gallery">
        <img class="business-card-photo" src="${productImageSource(product)||'assets/product-kartu-nama.png'}" alt="Gambar produk kartu nama" />
        <p>Contoh hasil cetak kartu nama. Desain akhir mengikuti file yang Anda unggah.</p>
        <div class="card-orientation-preview" data-orientation-preview="${draft.specifications.orientation}"><span></span><p data-orientation-caption>${draft.specifications.orientation === 'vertical' ? 'Vertikal' : 'Horizontal'} · 9 x 5,5 cm</p></div>
      </div>
      <div class="detail-panel">
        <h1>Kartu Nama</h1>
        <p class="product-description">${escapeHtml(product.description || 'Kartu nama untuk identitas bisnis dan profesional, dengan pilihan bahan, finishing, dan ukuran sesuai kebutuhan Anda.')}</p>
        <strong class="detail-price" data-card-unit-price>${money(quote.unitPrice)} <small>/ pcs</small></strong>
        
        <div class="spec-grid">
          <label>Ukuran <select data-specification="size"><option ${draft.specifications.size !== 'Custom' ? 'selected' : ''}>9 x 5.5 cm</option><option ${draft.specifications.size === 'Custom' ? 'selected' : ''}>Custom</option></select></label>
          <label>Bahan <select data-specification="paper">${options(config.materialPrices,draft.specifications.paper)}</select><small class="spec-rate" data-material-rate></small></label>
          <div class="custom-card-size" data-custom-card-size ${draft.specifications.size === 'Custom' ? '' : 'hidden'}><label>Lebar (cm) <input data-card-dimension="width" type="number" min="3" max="20" step="0.1" value="${draft.specifications.width}" /></label><label>Tinggi (cm) <input data-card-dimension="height" type="number" min="3" max="20" step="0.1" value="${draft.specifications.height}" /></label><small>Ukuran 3-20 cm per sisi. Harga custom mengikuti luas cetak, minimum harga ukuran standar.</small></div>
          <label>Finishing <select data-specification="finish">${options(config.finishingPrices,draft.specifications.finish)}</select><small class="spec-rate" data-finishing-rate></small></label>
          <label>Jumlah Box (1 box = 100 pcs)<input id="cardBoxQty" type="number" min="1" max="1000" step="1" placeholder="Contoh: 2 box = 200 pcs" /></label>
          <label>Jumlah (pcs) <input id="productPackageQty" type="number" min="1" max="100000" step="1" value="${draft.qty}" required /></label>
        </div>
        <div class="card-budget"><span>Anggaran Rp50.000</span><p data-card-budget></p><button class="text-button" type="button" data-action="use-card-budget">Sesuaikan jumlah</button></div>
        <div class="card-price-summary"><div><span data-package-summary></span><p data-specification-summary></p><p data-card-price-error role="status"></p></div><div><span>Total Harga</span><strong data-product-total>${money(quote.subtotal)}</strong></div></div>
        <button class="btn btn-primary btn-full" type="button" data-action="upload" data-product="${escapeHtml(product.id)}">Lanjutkan ke Unggah Desain</button>
      </div>
    </section>`;
};

const updateDetailSummary = () => {
  const product = productById(selectedProductId);
  const draft = productDraft(product);
  const summary = content.querySelector("[data-package-summary]");
  const specifications = content.querySelector("[data-specification-summary]");
  const total = content.querySelector("[data-product-total]");
  if (isCard(product)) {
    const errorText = content.querySelector('[data-card-price-error]');
    const nextButton = content.querySelector('[data-action="upload"]');
    try {
      const quote = quoteItem(product, draft);
      if (summary) summary.textContent = `${draft.qty} pcs${draft.qty%100===0?' ('+draft.qty/100+' box)':''} x ${money(quote.unitPrice)} | 1 box (100 pcs): ${money(quote.unitPrice*100)}`;
      if (specifications) specifications.textContent = specificationText(quote);
      if (total) total.textContent = money(quote.subtotal);
      content.querySelector('[data-card-unit-price]').innerHTML = `${money(quote.unitPrice)} <small>/ pcs</small>`;
      const config = cardConfig(product);
      content.querySelector('[data-material-rate]').textContent = `${money(config.materialPrices[draft.specifications.paper])}/pcs ukuran standar`;
      const finishRate = config.finishingPrices[draft.specifications.finish];
      content.querySelector('[data-finishing-rate]').textContent = finishRate ? `Tambahan ${money(finishRate)}/pcs` : 'Tanpa biaya tambahan';
      const count = Math.floor(50000 / quote.unitPrice);
      content.querySelector('[data-card-budget]').textContent = count ? `${count} pcs = ${money(count * quote.unitPrice)}. Sisa anggaran ${money(50000 - count * quote.unitPrice)}.` : 'Harga satu pcs melebihi anggaran Rp50.000.';
      if (errorText) errorText.textContent = '';
      if (nextButton) nextButton.disabled = false;
    } catch (error) {
      if (errorText) errorText.textContent = error.message;
      if (total) total.textContent = '-';
      if (nextButton) nextButton.disabled = true;
    }
    const preview = content.querySelector('[data-orientation-preview]');
    if (preview) preview.dataset.orientationPreview = draft.specifications.orientation;
    const caption = content.querySelector('[data-orientation-caption]');
    if (caption) caption.textContent = `${draft.specifications.orientation === 'vertical' ? 'Vertikal' : 'Horizontal'} · ${draft.specifications.width} x ${draft.specifications.height} cm`;
    return;
  }
  if (summary) summary.textContent = `${draft.qty} ${draft.orderUnit||packageLabel(product)} = ${draft.qty*(draft.orderUnit==='pcs'?1:draft.orderUnit==='paket'?100:packageSize(product))} pcs`;
  if (specifications) specifications.textContent = specificationText(draft);
  const button = content.querySelector('[data-action="upload"]');
  try {
    const quote = quoteItem(product,draft);
    const unit = content.querySelector('[data-variant-unit]');
    if (unit) unit.textContent = `${money(quote.unitPrice)} / ${quote.quantityUnit==='pcs'?'pcs':'paket (100 pcs)'}`;
    if (total) total.textContent = money(quote.subtotal);
    if (button) button.disabled = false;
  } catch {
    if (total) total.textContent = 'Harga belum tersedia';
    if (button) button.disabled = true;
  }
};

const capturePackageQuantity = (input, productId = selectedProductId) => {
  if (!input) return true;
  const qty = Number(input.value);
  if (!input.checkValidity() || !Number.isSafeInteger(qty) || qty < 1 || qty > 100000) return false;
  productDraft(productById(productId)).qty = qty;
  return true;
};

const renderUpload = () => {
  const product = productById(selectedProductId);
  if (!product) return `${sectionTitle("Unggah Desain")}<p>Produk tidak lagi tersedia. Silakan kembali ke katalog.</p>`;
  return `
    ${sectionTitle("Unggah Desain")}
    <div class="checkout-steps"><span class="done">1 Pilih Spesifikasi</span><span class="active">2 Unggah Desain</span><span>3 Keranjang</span></div>
    <section class="upload-layout">
      <div class="upload-box">
        <h2>Unggah Desain Anda</h2>
        <p>${productDraft(product).qty} ${escapeHtml(packageLabel(product))} · ${escapeHtml(specificationText(productDraft(product)))}</p>
        <p class="upload-description">Unggah desain final sesuai ukuran dan orientasi pesanan. Tambahkan teks, nama, kontak, atau arahan khusus pada keterangan desain.</p>
        <label class="upload-drop">
          <input id="designFile" type="file" accept=".pdf,.jpg,.jpeg,.png,.cdr,.ai" />
          <strong>Seret atau pilih file desain di sini</strong>
          <span>Format file: PDF, JPG, PNG, CDR, AI. Maksimal 10 MB.</span>
        </label>
        <button class="btn btn-blue" type="button" data-action="choose-file">Pilih File Desain</button>
        <div class="uploaded-file"><span>${escapeHtml(uploadedFileName || "Belum ada file")}</span><small>${uploadedFile ? `${(uploadedFile.size / 1024 / 1024).toFixed(2)} MB` : ""}</small></div>
        <label class="design-notes-field">Keterangan Desain <textarea id="designNotes" maxlength="2000" rows="4" placeholder="Contoh: cetak dua sisi, gunakan nama dan kontak pada file, pastikan logo tidak terpotong.">${escapeHtml(productDraft(product).notes || '')}</textarea><small>Opsional. Keterangan ini akan diteruskan kepada admin bersama file desain.</small></label>
        <div class="upload-actions">
          <button class="btn btn-ghost" type="button" data-view="detail">Kembali</button>
          <button class="btn btn-primary" type="button" data-action="add-cart" data-product="${product.id}">Lanjut ke Keranjang</button>
          <button class="btn btn-blue" type="button" data-action="upload-checkout" data-product="${product.id}">Checkout</button>
          <p class="checkout-note">Desain wajib berhasil diunggah sebelum checkout.</p>
        </div>
      </div>
      <aside class="guide-card">
        <h3>Panduan Desain</h3>
        <ul><li>Gunakan resolusi minimal 300 DPI.</li><li>Pastikan ukuran sesuai pilihan produk.</li><li>Gunakan mode warna CMYK.</li><li>Sertakan bleed 3 mm jika diperlukan.</li><li>Pastikan teks dan logo tidak terlalu dekat tepi.</li></ul>
      </aside>
    </section>
  `;
};

const renderCart = (embedded = false) => {
  const cart = getCart();
  if (!cart.length) {
    return `<section class="${embedded ? "catalog-cart-section" : ""}">${sectionTitle("Keranjang Saya")}<section class="empty-state"><h2>Keranjang masih kosong</h2><p>Pilih produk dari katalog untuk mulai membuat pesanan.</p><button class="btn btn-primary" type="button" data-view="catalog">Lihat Katalog</button></section></section>`;
  }
  const selectedTotal = cartTotal();
  const hasSelected = selectedCartItems().length > 0 && selectedCartItems().every(item=>!itemQuote(item).unavailable);
  const rows = cart.map((item) => {
    const product = productById(item.productId);
    const quote = itemQuote(item);
    const legacy = legacyCard(item) || quote.unavailable;
    return `<tr class="${item.selected ? 'selected' : ''}"><td><label class="cart-check"><input class="cart-select" type="checkbox" data-product="${escapeHtml(item.id)}" ${item.selected ? 'checked' : ''} ${legacy ? 'disabled' : ''} /><span>Pilih</span></label></td><td><div class="cart-product">${productThumb(product)}<strong>${escapeHtml(product.name)}</strong></div></td><td>${legacy ? '<strong>Tarif pilihan ini belum tersedia. Atur ulang bahan dan finishing melalui Detail.</strong>' : escapeHtml(specificationText(item))}<br />${escapeHtml(item.file?.name || '')}${item.notes ? `<p>Keterangan: ${escapeHtml(item.notes)}</p>` : ''}</td><td>${legacy ? '-' : money(quote.unitPrice)} / ${escapeHtml(itemPackageLabel(item))}</td><td><button data-action="qty-minus" data-product="${escapeHtml(item.id)}" aria-label="Kurangi jumlah" ${legacy ? 'disabled' : ''}>-</button><span>${item.qty} ${isPieceProduct(product) ? 'pcs' : 'paket'}</span><button data-action="qty-plus" data-product="${escapeHtml(item.id)}" aria-label="Tambah jumlah" ${legacy ? 'disabled' : ''}>+</button></td><td>${item.selected ? money(quote.subtotal) : 'Belum dipilih'}</td><td><button class="icon-button" type="button" data-action="remove-cart-request" data-product="${escapeHtml(item.id)}">Hapus</button></td></tr>`;
  }).join("");
  return `
    <section class="${embedded ? "catalog-cart-section" : ""}">
    ${sectionTitle("Keranjang Saya", '<span class="cart-helper">Centang produk yang ingin dihitung.</span>')}
    <section class="table-card">
      <table class="dash-table cart-table"><thead><tr><th>Pilih</th><th>Produk</th><th>Spesifikasi</th><th>Harga Satuan</th><th>Jumlah</th><th>Subtotal</th><th>Aksi</th></tr></thead><tbody>${rows}</tbody></table>
      <div class="cart-footer"><button class="btn btn-ghost" type="button" data-view="catalog">Lanjut Belanja</button><strong>Total Terpilih ${money(selectedTotal)}</strong><button class="btn btn-primary" type="button" data-view="checkout" ${hasSelected ? "" : "disabled"}>Checkout</button></div>
    </section>
    </section>
  `;
};

let checkoutUsePoints = false;
const renderCheckout = () => {
  if (!selectedCartItems().length) {
    return `${sectionTitle("Checkout - Pembayaran DP")}<section class="empty-state"><h2>Belum ada produk yang dipilih</h2><p>Centang produk di keranjang terlebih dahulu agar total harga bisa dihitung.</p><button class="btn btn-primary" type="button" data-view="catalog">Kembali ke Katalog</button></section>`;
  }
  const total = cartTotal();
  const balance = memberPoints(getOrders(),currentUser.id).points;
  const {discount,dp,promotionDiscount,pointsUsed} = checkoutBenefits(total,balance,checkoutUsePoints);
  const savedAddress=selectedAddress(metadata());
  checkoutContact ||= { name:savedAddress?.name||displayName(),phone:savedAddress?.phone||metadata().phone||'',address:savedAddress?.address||metadata().address||'',addressId:savedAddress?.id,notes:'',region:savedAddress?.region||'Jakarta Timur',customRegion:savedAddress?.customRegion||'' };
  const methods = [...new Set(settlementOptions({ deliveryMethod: checkoutDeliveryMethod }))];
  if (!methods.includes(checkoutPaymentMethod)) checkoutPaymentMethod = methods[0] || '';
  const destination = getGateways().find(gateway => gateway.name === checkoutPaymentMethod)?.code || '';
  const ready = Boolean(checkoutEvidence?.id && settlementOptions({ deliveryMethod: checkoutDeliveryMethod }).includes(checkoutPaymentMethod) && checkoutPaymentMethod !== 'Cash');
  return `
    ${sectionTitle("Checkout - Pembayaran DP")}
    <div class="checkout-steps"><span class="done">1 Data Pesanan</span><span class="active">2 Pembayaran DP</span><span>3 Selesai</span></div>
    <section class="checkout-layout checkout-complete">
      <div class="checkout-card"><div class="checkout-section-heading"><h2>Ringkasan Pesanan</h2><button class="text-button" type="button" data-action="edit-checkout-orders">Ubah Pesanan</button></div>
        ${selectedCartItems().map(item => `<article class="checkout-line">${item.readyDesignTitle ? readyPreview({readyDesignId:item.fileId,readyTitle:item.readyDesignTitle}) : productThumb(productById(item.productId))}<div><strong>${escapeHtml(productById(item.productId).name)}</strong><p>${item.qty} ${escapeHtml(itemPackageLabel(item))}</p><p>${escapeHtml(specificationText(item))}</p><small>Desain: ${escapeHtml(item.file?.name || 'Belum diunggah')}</small>${item.notes ? `<p>Keterangan: ${escapeHtml(item.notes)}</p>` : ''}</div><strong>${money(itemQuote(item).subtotal)}</strong></article>`).join('')}
        <dl><dt>Total Produk</dt><dd>${money(total)}</dd>${promotionDiscount ? `<dt>Diskon 10%</dt><dd>- ${money(promotionDiscount)}</dd>` : ''}${pointsUsed ? `<dt>Potongan Poin (${pointsUsed} poin)</dt><dd>- ${money(pointsUsed)}</dd>` : ''}${discount ? `<dt>Total Setelah Potongan</dt><dd>${money(total-discount)}</dd>` : ''}<dt>DP 50%</dt><dd>${money(dp)}</dd><dt>Sisa Pelunasan</dt><dd>${money(total - discount - dp)}</dd></dl>
        <section class="checkout-points"><label><input type="checkbox" name="useCheckoutPoints" ${checkoutUsePoints ? 'checked' : ''} ${balance ? '' : 'disabled'} /> Gunakan poin saya</label><p>Saldo ${balance} poin · 1 poin = Rp1. Dapat digabung dengan diskon 10%. Maksimal sebesar total produk setelah diskon dikurangi Rp1.</p>${pointsUsed ? `<strong>Potongan ${money(pointsUsed)}</strong>` : ''}</section>
        <h3>Metode Pengambilan</h3><div class="delivery-options"><label><input type="radio" name="deliveryMethod" value="Ambil di Toko" ${checkoutDeliveryMethod === 'Ambil di Toko' ? 'checked' : ''} /> Ambil di Toko</label><label><input type="radio" name="deliveryMethod" value="Dikirim" ${checkoutDeliveryMethod === 'Dikirim' ? 'checked' : ''} /> Dikirim ke Alamat</label></div>
        <h3>${checkoutDeliveryMethod === 'Dikirim' ? 'Data Penerima' : 'Data Pemesan'}</h3><div class="spec-grid"><label>Nama<input data-checkout-contact="name" autocomplete="name" maxlength="100" value="${escapeHtml(checkoutContact.name)}" required /></label><label>Nomor WhatsApp<input data-checkout-contact="phone" type="tel" autocomplete="tel" maxlength="25" value="${escapeHtml(checkoutContact.phone)}" required /></label></div>
        ${checkoutDeliveryMethod === 'Dikirim' ? `<button type="button" class="btn btn-ghost checkout-select-address" data-action="address-choose">Pilih Alamat Tersimpan</button><label class="field checkout-address">Alamat Lengkap<textarea data-checkout-contact="address" autocomplete="street-address" rows="3" maxlength="1000" required>${escapeHtml(checkoutContact.address)}</textarea></label><p class="checkout-note">Biaya dan jadwal pengiriman dikonfirmasi admin. Total di atas belum termasuk ongkir. Pesanan dikirim setelah pelunasan dikonfirmasi.</p>` : '<p class="checkout-note">Pengambilan dilakukan setelah admin memberi tahu bahwa pesanan siap diambil.</p>'}
        <label class="field">Catatan Pesanan (opsional)<textarea data-checkout-contact="notes" rows="2" maxlength="2000">${escapeHtml(checkoutContact.notes)}</textarea></label>
      </div>
      <div class="checkout-card checkout-payment"><h2>Pembayaran DP</h2><div class="pay-total"><span>DP 50% dari total setelah diskon</span><strong>${money(dp)}</strong></div><h3>Metode Pembayaran</h3>
        <div class="checkout-payment-groups">${['Transfer Bank','E-Wallet','QRIS','Tunai'].map(title=>[title,methods.filter(method=>gatewayGroup(method)===title)]).filter(([,choices])=>choices.length).map(([title, choices]) => `<fieldset><legend>${title}</legend><div class="delivery-options checkout-method-list">${choices.map(method => `<label><input type="radio" name="paymentMethod" value="${escapeHtml(method)}" ${checkoutPaymentMethod === method ? 'checked' : ''} />${escapeHtml(settlementMethodLabel(method))}</label>`).join('')}</div></fieldset>`).join('')}</div>
        ${checkoutPaymentMethod && checkoutPaymentMethod !== 'Cash' ? `<div class="checkout-destination"><h3>Tujuan Pembayaran</h3>${renderGatewayDestination(checkoutPaymentMethod, destination)}</div><label class="field">Bukti Pembayaran DP<input id="checkoutEvidence" type="file" accept=".jpg,.jpeg,.png,.pdf" /><small>JPG, PNG atau PDF, maksimal 10 MB.</small></label><p class="checkout-file">${escapeHtml(checkoutEvidence?.name || 'Belum ada bukti pembayaran')}</p>` : checkoutPaymentMethod === 'Cash' ? '<p class="checkout-note">DP tunai dibayar di toko. Status pembayaran tetap menunggu verifikasi sampai admin mencatat uang yang diterima.</p>' : ''}
        <button class="btn btn-primary btn-full" type="button" data-action="pay-dp" ${ready ? '' : 'disabled'}>Checkout</button><button class="btn btn-ghost btn-full" type="button" data-view="cart">Kembali ke Keranjang</button>
      </div>
    </section>
  `;
};

const statusPill = (status = "") => `<span class="status-pill ${String(status).toLowerCase().replace(/[^a-z0-9-]/g, "-")}">${escapeHtml(status)}</span>`;
const statusMatches = (order, filter) => {
  if (filter === "Semua") return true;
  if (filter === "Diproses") return order.status === "Sedang Diproses";
  return order.status === filter;
};
const statusCount = (filter) => getOrders().filter((order) => statusMatches(order, filter)).length;
const orderTable = (orders) => orders.length
  ? `<section class="table-card customer-orders-list"><table class="dash-table"><thead><tr><th>No. Pesanan</th><th>Tanggal</th><th>Produk</th><th>Total</th><th>Status</th><th>Aksi</th></tr></thead><tbody>${orders.map((order) => `<tr><td>${escapeHtml(order.id)}</td><td>${escapeHtml(order.date)}</td><td>${escapeHtml(order.product)}</td><td>${money(order.total)}</td><td>${statusPill(order.status)}</td><td><button class="btn btn-blue" type="button" data-action="order-detail" data-order="${escapeHtml(order.id)}">Lihat Detail</button></td></tr>`).join("")}</tbody></table></section>`
  : `<section class="empty-state"><h2>Belum ada pesanan</h2><p>Tidak ada pesanan pada kategori status ini.</p></section>`;
const renderStatus = () => {
  const filters = ["Semua", "Menunggu Konfirmasi", "Sedang Diproses", "Siap Diambil", "Dikirim", "Diterima", "Selesai", "Dibatalkan"];
  const filteredOrders = getOrders().filter((order) => statusMatches(order, activeStatusFilter));
  return `${sectionTitle("Status Pesanan")}<div class="dash-tabs status-tabs">${filters.map((filter) => `<button class="${activeStatusFilter === filter ? "active" : ""}" type="button" data-action="filter-status" data-status="${filter}"><span>${filter}</span><span class="status-filter-count">${statusCount(filter)}</span></button>`).join("")}</div>${orderTable(filteredOrders)}`;
};
const renderHistory = () => `${sectionTitle("Riwayat Pesanan Saya")}${orderTable(getOrders())}`;

const timelineDate = (order, status) => {
  const history = Array.isArray(order.statusHistory) ? order.statusHistory : [];
  const entry = [...history].reverse().find((entry) => entry.status === status || status === "Pelunasan" && (entry.paymentStatus === "Lunas" || entry.status === "Lunas"));
  const value = entry?.at || entry?.date || entry?.createdAt || entry?.timestamp || (status === "Menunggu Konfirmasi" ? order.createdAt : status === "Pelunasan" ? order.paidAt : null);
  if (!value) return "-";
  const date = new Date(value);
  return Number.isNaN(date.getTime()) ? "-" : new Intl.DateTimeFormat("id-ID", { dateStyle: "medium", timeStyle: "short" }).format(date);
};

const renderOrderDetail = () => {
  const order = getOrders().find((item) => item.id === selectedOrderId) || getOrders()[0];
  if (!order) return `${sectionTitle("Detail Pesanan")}<p>Pesanan tidak ditemukan.</p>`;
  const { discount, afterDiscount, dp, paid, remaining } = orderTotals(order);
  const isDelivery = order.deliveryMethod === "Dikirim";
  const isFinished = order.status === "Selesai";
  const isCanceled = order.status === "Dibatalkan";
  const pickupSteps = ["Menunggu Konfirmasi", "Sedang Diproses", "Barang Selesai", "Pelunasan", "Siap Diambil", "Selesai"];
  const deliverySteps = ["Menunggu Konfirmasi", "Sedang Diproses", "Barang Selesai", "Pelunasan", "Dikirim", "Selesai"];
  const steps = isDelivery ? deliverySteps : pickupSteps;
  const canComplete = ["Dikirim", "Siap Diambil", "Diterima"].includes(order.status) && order.paymentStatus === "Lunas";
  const activeIndex = isCanceled ? -1 : isFinished ? steps.length - 1
    : order.status === "Sedang Diproses" && order.productionCompletedAt ? (["Menunggu Verifikasi Pelunasan", "Lunas"].includes(order.paymentStatus) ? 3 : 2)
      : Math.max(0, steps.indexOf(order.status));
  const rows = order.items.map((item) => {
    const name = item.productName || item.name || item.productId || "Produk";
    const unitPrice = item.unitPrice ?? Number(item.subtotal) / Math.max(1, Number(item.qty) || 1);
    const unit = item.quantityUnit === 'pcs' ? 'pcs' : 'paket';
    return `<tr><td>${escapeHtml(name)}<br />${escapeHtml(specificationText(item))}<br />${escapeHtml(item.file?.name || '')}${item.notes ? `<p>Keterangan: ${escapeHtml(item.notes)}</p>` : ''}</td><td>${money(unitPrice)} / ${unit}</td><td>${Math.max(1, Number(item.qty) || 1)} ${unit}</td><td>${money(item.subtotal)}</td></tr>`;
  }).join("");
  const backLabel = orderDetailBackView === "profile" ? "Kembali ke Riwayat Pesanan" : orderDetailBackView === "notifications" ? "Kembali ke Notifikasi" : "Kembali ke Status Pesanan";
  const paymentHint = paymentKind(order)
    ? `<p class="order-payment-hint">${canRetryDP(order) ? "Ajukan bukti pembayaran DP untuk verifikasi admin." : isDelivery ? "Selesaikan pelunasan terlebih dahulu agar pesanan dapat dilanjutkan ke proses pengiriman." : "Tekan tombol pelunasan untuk memilih metode pembayaran atau melakukan pembayaran cash saat ambil di toko."}</p>`
    : "";
  const cancelNotice = !canCancelOrder(order) && !isFinished && !isCanceled
    ? `<p class="order-notice">Pesanan sudah diproses, sehingga tidak dapat dibatalkan melalui dashboard.</p>`
    : "";
  const actionButtons = isFinished
    ? `<p class="order-notice success">Pesanan sudah selesai.</p>${renderTestimonialForm(order)}`
    : isCanceled
      ? `<p class="order-notice danger">Pesanan ini telah dibatalkan.${order.cancellationReason ? ` Alasan: ${escapeHtml(order.cancellationReason)}` : ''}</p>`
      : `<div class="order-action-row">${canComplete ? `<button class="btn btn-primary" type="button" data-action="complete-order" data-order="${escapeHtml(order.id)}">Selesai</button>` : ""}${order.productionProofId ? `<button class="btn btn-ghost" type="button" data-action="production-proof" data-file="${escapeHtml(order.productionProofId)}">Lihat Bukti Hasil Selesai</button>` : ""}${paymentKind(order) ? `<button class="btn btn-primary" type="button" data-action="settle-order" data-order="${escapeHtml(order.id)}">${canRetryDP(order) ? "Ajukan Pembayaran DP" : "Ajukan Pelunasan"}</button>` : `<p class="order-notice">${escapeHtml(paymentStatusLabel(order))}</p>`}${canCancelOrder(order) ? `<button class="btn btn-ghost btn-danger" type="button" data-action="cancel-order" data-order="${escapeHtml(order.id)}">Batalkan Pesanan</button>` : ""}</div>${cancelNotice}`;
  return `
    <button class="back-link" type="button" data-view="${orderDetailBackView}">${backLabel}</button>
    <div class="order-detail-heading"><h1>Detail Pesanan</h1><strong>${escapeHtml(order.id)}</strong></div>
    <section class="order-progress-card">
      ${steps.map((step, index) => `<div class="order-progress-step ${index <= activeIndex ? "active" : ""}"><span>${index + 1}</span><strong>${step}</strong><small>${escapeHtml(timelineDate(order, step))}</small></div>`).join("")}
    </section>
    <section class="order-detail-grid polished-order-detail">
      <div class="timeline-card order-info-card">
        <h2>Informasi Pesanan</h2>
        <dl><dt>Nama Pemesan</dt><dd>${escapeHtml(order.customerName || order.customerEmail || "-")}</dd><dt>No. Telepon</dt><dd>${escapeHtml(order.phone ?? "-")}</dd><dt>Alamat</dt><dd>${escapeHtml(order.address ?? "-")}</dd><dt>File Desain</dt><dd>${escapeHtml(order.designFile)} (${escapeHtml(order.designStatus)})</dd><dt>Catatan Pesanan</dt><dd style="white-space:pre-wrap;overflow-wrap:anywhere">${escapeHtml(order.notes||order.catatan||'Tidak ada catatan')}</dd><dt>Metode Pengambilan</dt><dd>${escapeHtml(order.deliveryMethod)}</dd><dt>Metode Pembayaran</dt><dd>${escapeHtml(order.paymentMethod || "-")}</dd><dt>Status Pembayaran</dt><dd>${escapeHtml(paymentStatusLabel(order))} (${money(order.paymentStatus === "Menunggu Verifikasi DP" ? dp : paid)})</dd></dl>
        ${rejectionReason(order) ? `<p class="order-notice danger">Alasan penolakan: ${escapeHtml(rejectionReason(order))}</p>` : ""}
      </div>
      <div class="checkout-card order-products-card">
        <h2>Produk yang Dipesan</h2>
        <table class="dash-table order-product-table"><thead><tr><th>Produk & Spesifikasi</th><th>Harga Satuan</th><th>Jumlah</th><th>Subtotal</th></tr></thead><tbody>${rows}</tbody></table>
        <dl class="order-total-list"><dt>Total Pesanan</dt><dd>${money(order.total)}</dd><dt>Diskon</dt><dd>- ${money(discount)}</dd><dt>Total Setelah Diskon</dt><dd>${money(afterDiscount)}</dd><dt>Tagihan DP 50%</dt><dd>${money(dp)}</dd><dt>Pembayaran Terverifikasi</dt><dd>${money(paid)}</dd><dt>Sisa Pembayaran</dt><dd>${money(remaining)}</dd></dl>
        ${paymentHint}
        ${actionButtons}
      </div>
    </section>
  `;
};

const renderGallery = () => {
  const testimonials = getVisibleTestimonials();
  const averageRating = testimonials.length
    ? (testimonials.reduce((sum, testimonial) => sum + testimonial.rating, 0) / testimonials.length).toFixed(1)
    : "0";
  return `
    ${sectionTitle("Testimoni & Galeri Hasil Cetak")}
    <section class="gallery-layout">
      <div class="testimonial-panel"><h2>Testimoni Pelanggan</h2><div class="rating-big">${averageRating}</div><p><span class="stars">${stars(Number(averageRating))}</span> Dari ${testimonials.length} ulasan pelanggan</p>${testimonials.map((testimonial) => `<article class="mini-testimonial"><span>${escapeHtml(testimonial.customer.slice(0, 1))}</span><div><strong>${escapeHtml(testimonial.customer)}</strong><p>${escapeHtml(testimonial.comment)}</p></div></article>`).join("")}</div>
      <div class="gallery-panel"><h2>Galeri Hasil Cetak Pelanggan</h2>${galleryError ? `<p role="status">${escapeHtml(galleryError)}</p><button class="btn btn-ghost" type="button" data-view="gallery">Coba Lagi</button>` : customerGallery.length ? `<div class="customer-photo-gallery">${customerGallery.map(photo => `<figure><img src="${escapeHtml(SUPABASE_URL)}/storage/v1/object/public/solo-gallery/${photo.path.split('/').map(encodeURIComponent).join('/')}" alt="Hasil cetak pelanggan" loading="lazy" /><figcaption>${escapeHtml(photo.customer)} · ${photo.rating}/5<p>${escapeHtml(photo.comment)}</p></figcaption></figure>`).join('')}</div>` : '<p>Belum ada foto hasil cetak pelanggan yang ditampilkan.</p>'}<h3>Pesanan Selesai Anda</h3>${getOrders().filter(order => order.status === 'Selesai' && order.paymentStatus === 'Lunas').map(order => `<p>${escapeHtml(order.id)} <button class="btn btn-blue" type="button" data-action="order-detail" data-order="${escapeHtml(order.id)}">Beri Penilaian & Foto</button></p>`).join('') || '<p>Penilaian dan foto dapat dikirim setelah pesanan selesai dan lunas.</p>'}</div>
    </section>
  `;
};

const submittedReviewOrders = new Set();
const renderTestimonialForm = (order) => {
  if (!realMode || order.status !== "Selesai" || order.paymentStatus !== "Lunas" || order.customerId && order.customerId !== currentUser?.id) return "";
  if (submittedReviewOrders.has(order.id) || readStorage(testimonialsKey, []).some((review) => review.orderId === order.id)) return `<p role="status">Ulasan untuk pesanan ini sudah dikirim.</p>`;
  return `<form data-form="testimonial" data-order="${escapeHtml(order.id)}"><h3>Ulasan Pesanan</h3><label>Rating <select name="rating" required><option value="">Pilih rating</option>${[5, 4, 3, 2, 1].map((rating) => `<option value="${rating}">${rating}</option>`).join("")}</select></label><label>Ulasan <textarea name="comment" minlength="3" maxlength="2000" required></textarea></label><button class="btn btn-primary" type="submit">Kirim Ulasan</button><p role="status" data-save-status></p></form>`;
};

const profileMenu = () => {
  const items = [
    ["account", "Informasi Akun"],
    ["history", "Riwayat Pesanan Saya"],
    ["address", "Alamat Saya"],
    ["password", "Ubah Password"],
    ["member", "Poin"],
    ["chat", "Chat Admin"],
    ["settings", "Pengaturan"],
  ];
  return items.map(([panel, label]) => `<button class="${activeProfilePanel === panel ? "active" : ""}" type="button" data-action="profile-panel" data-panel="${panel}">${label}</button>`).join("");
};

const renderProfileAccount = () => `
  <form class="profile-card" data-form="profile"><h2>Informasi Akun</h2><label>Nama Lengkap <input name="full_name" required value="${escapeHtml(displayName())}" /></label><label>Email <input type="email" value="${escapeHtml(currentUser.email || "")}" readonly /></label><label>No. Telepon <input name="phone" type="tel" value="${escapeHtml(metadata().phone || "")}" /></label><label>Alamat <textarea name="address">${escapeHtml(metadata().address || "")}</textarea></label><div class="profile-actions"><button class="btn btn-primary" type="submit">Simpan Perubahan</button><button class="btn btn-ghost btn-danger" type="button" data-action="logout-request">Keluar dari Akun</button></div><p role="status" data-save-status></p></form>
`;
const renderPasswordForm = () => `<form class="profile-card" data-form="password"><h2>Ubah Password</h2><label>Password Saat Ini <input name="currentPassword" type="password" autocomplete="current-password" required /></label><label>Password Baru <input name="password" type="password" autocomplete="new-password" minlength="6" required /></label><label>Konfirmasi Password Baru <input name="confirmPassword" type="password" autocomplete="new-password" minlength="6" required /></label><button class="btn btn-blue" type="submit">Ubah Password</button><p role="status" data-save-status></p></form>`;
const preferenceFields = [["orders", "Notifikasi pesanan", "Pembaruan proses cetak, pengiriman, dan penyelesaian pesanan."], ["payments", "Notifikasi pembayaran", "Informasi verifikasi DP dan pelunasan pesanan."], ["promos", "Promo dan diskon", "Informasi penawaran dan potongan harga yang tersedia."]];
const renderPreferencesForm = () => `<form class="profile-card notification-preferences" data-form="preferences"><header><h2>Preferensi Notifikasi</h2><p>Pilih informasi yang ingin Anda terima di akun Anda.</p></header><div class="preference-options">${preferenceFields.map(([key, label, description]) => `<label class="preference-option"><span class="preference-copy"><strong>${label}</strong><small>${description}</small></span><input name="${key}" type="checkbox" ${metadata().preferences?.[key] !== false ? "checked" : ""} /></label>`).join("")}</div><footer><button class="btn btn-blue" type="submit">Simpan Perubahan</button><p role="status" data-save-status></p></footer></form>`;

const renderProfileHistoryPanel = () => {
  const orders = getOrders();
  const completed = orders.filter((order) => order.status === "Selesai");
  const active = orders.filter((order) => !isOrderFinished(order));
  const totalCompleted = completed.reduce((sum, order) => sum + orderTotals(order).afterDiscount, 0);
  const sortedHistory = [...orders].sort((a,b) => String(b.createdAt || '').localeCompare(String(a.createdAt || '')));
  const rows = sortedHistory.map((order) => {
    const totals = orderTotals(order);
    return `<tr><td><strong>${escapeHtml(order.id)}</strong><small>${escapeHtml(order.date)}</small></td><td>${escapeHtml(order.product)}</td><td>${escapeHtml(order.deliveryMethod)}</td><td>${money(totals.afterDiscount)}</td><td>${escapeHtml(paymentStatusLabel(order))}</td><td>${statusPill(order.status)}</td><td><button class="btn btn-blue" type="button" data-action="order-detail" data-order="${escapeHtml(order.id)}">Lihat Detail</button></td></tr>`;
  }).join("");
  return `
    <div class="profile-card profile-history-card">
      <div class="profile-history-head"><div><h2>Riwayat Pesanan Saya</h2><p>Seluruh pesanan yang dibuat oleh akun ini, termasuk pesanan aktif, selesai, dan dibatalkan.</p></div><button class="btn btn-primary" type="button" data-view="catalog">Pesan Lagi</button></div>
      <div class="history-summary-grid"><article><span>Total Pesanan</span><strong>${orders.length}</strong></article><article><span>Pesanan Aktif</span><strong>${active.length}</strong></article><article><span>Pesanan Selesai</span><strong>${completed.length}</strong></article><article><span>Total Transaksi Selesai</span><strong>${money(totalCompleted)}</strong></article></div>
      ${orders.length ? `<div class="profile-history-table-wrap"><table class="dash-table profile-history-table"><thead><tr><th>No. Pesanan</th><th>Produk</th><th>Pengambilan</th><th>Total</th><th>Pembayaran</th><th>Status</th><th>Aksi</th></tr></thead><tbody>${rows}</tbody></table></div>` : `<section class="empty-state"><h2>Belum ada riwayat pesanan</h2><p>Pesanan yang dibuat akan muncul di sini.</p></section>`}
    </div>
  `;
};

const useCheckoutAddress = entry => {
  checkoutContact={...checkoutContact,name:entry.name,phone:entry.phone,address:entry.address,addressId:entry.id,region:entry.region||'Jakarta Timur',customRegion:entry.customRegion||'',notes:checkoutContact?.notes||''};
};
const persistAddressBook = async (entries,selectedId) => {
  const patch=addressProfilePatch(metadata(),entries,selectedId);
  const result=await api('/api/auth/profile',{method:'PATCH',body:patch});
  currentUser=result.user;runtime.user=currentUser;
  const chosen=selectedAddress(metadata());
  if(checkoutContact && chosen)useCheckoutAddress(chosen);
};
const openAddressEditor = (id,mode='profile') => {
  const existing=addressBook(metadata()).find(entry=>entry.id===id);
  const dialog=document.createElement('dialog');dialog.className='address-editor-dialog';
  const regions=['Jakarta Timur','Jakarta Selatan','Jakarta Barat','Jakarta Utara','Jakarta Pusat','Kepulauan Seribu','Bogor','Depok','Tangerang','Tangerang Selatan','Bekasi','Wilayah Lainnya'];
  dialog.innerHTML=`<form><header class="address-book-heading"><h2>${existing?'Edit Alamat':'Tambah Alamat'}</h2><button class="btn btn-ghost" type="button" data-cancel-address>Tutup</button></header><label>Label Alamat<input name="label" maxlength="40" required placeholder="Rumah, Kantor, atau lainnya" value="${escapeHtml(existing?.label||'')}" /></label><div class="address-contact-grid"><label>Nama Penerima<input name="recipient" maxlength="100" required autocomplete="name" value="${escapeHtml(existing?.name||displayName())}" /></label><label>Nomor WhatsApp<input name="phone" type="tel" maxlength="20" required pattern="[+0-9 ()-]{8,20}" autocomplete="tel" value="${escapeHtml(existing?.phone||metadata().phone||'')}" /></label></div><label>Wilayah Pengiriman<select name="region">${regions.map(region=>`<option ${region===(existing?.region||'Jakarta Timur')?'selected':''}>${region}</option>`).join('')}</select></label><label data-custom-region>Nama Kota/Kabupaten dan Provinsi<input name="customRegion" maxlength="150" value="${escapeHtml(existing?.customRegion||'')}" /></label><label>Alamat Lengkap<textarea name="address" rows="4" minlength="10" maxlength="1000" required autocomplete="street-address" placeholder="Jalan, nomor rumah, RT/RW, kelurahan, kecamatan, kota dan kode pos">${escapeHtml(existing?.address||'')}</textarea></label><label class="address-primary-choice"><input type="checkbox" name="primary" ${!addressBook(metadata()).length||selectedAddress(metadata())?.id===id?'checked':''} /> Jadikan alamat utama</label><p data-address-error role="alert"></p><button class="btn btn-primary" type="submit">Simpan Alamat</button></form>`;
  const form=dialog.querySelector('form');
  const regionChange=()=>{const custom=form.elements.region.value==='Wilayah Lainnya';form.querySelector('[data-custom-region]').hidden=!custom;form.elements.customRegion.required=custom;};
  form.elements.region.onchange=regionChange;regionChange();
  dialog.querySelector('[data-cancel-address]').onclick=()=>dialog.close();
  dialog.onclose=()=>dialog.remove();
  form.onsubmit=async event=>{event.preventDefault();const button=form.querySelector('[type="submit"]');button.disabled=true;
    try {
      const entry={id:existing?.id||crypto.randomUUID(),label:form.elements.label.value.trim(),name:form.elements.recipient.value.trim(),phone:form.elements.phone.value.trim(),region:form.elements.region.value,customRegion:form.elements.customRegion.value.trim(),address:form.elements.address.value.trim()};
      if(!entry.label||!entry.name||entry.address.length<10)throw new Error('Lengkapi nama penerima dan alamat pengiriman.');
      const entries=addressBook(metadata()).filter(item=>item.id!==entry.id);entries.push(entry);
      await persistAddressBook(entries,form.elements.primary.checked?entry.id:selectedAddress(metadata())?.id);
      if(mode==='checkout')useCheckoutAddress(entry);
      dialog.close();render();
    }catch(error){form.querySelector('[data-address-error]').textContent=error.message;}finally{button.disabled=false;}
  };
  document.body.append(dialog);dialog.showModal();
};
const openAddressChooser = () => {
  const dialog=document.createElement('dialog');dialog.className='address-chooser-dialog';
  dialog.innerHTML=`<button type="button" class="btn btn-ghost address-chooser-close">Tutup</button>${renderAddressBook(metadata(),'checkout',checkoutContact?.addressId)}`;
  dialog.querySelector('.address-chooser-close').onclick=()=>dialog.close();dialog.onclose=()=>dialog.remove();
  content.append(dialog);dialog.showModal();
};

const renderProfilePanel = () => {
  if (activeProfilePanel === 'chat') return '<section class="profile-card" data-customer-chat></section>';
  if (activeProfilePanel === 'settings') return renderPreferencesForm();
  if (activeProfilePanel === 'member') {
    const { completed, points } = memberPoints(getOrders(), currentUser.id);
    return `<section class="profile-card points-panel"><h2>Poin Saya</h2><div class="points-balance"><span>Total Poin</span><strong>${points} poin</strong></div><p>Setiap pesanan selesai dan lunas mendapat 25 poin. Gunakan saat checkout: 1 poin = Rp1. Poin yang digunakan mengurangi saldo; pembatalan pesanan mengembalikan poin.</p><h3>Riwayat Perolehan Poin</h3>${completed.length ? completed.map(order => `<div class="points-history-row"><div><strong>${escapeHtml(order.id)}</strong><p>${escapeHtml(order.product || 'Pesanan')}</p></div><strong>+25 poin</strong></div>`).join('') : '<p>Belum ada poin. Poin akan bertambah setelah pembelian selesai dan lunas.</p>'}</section>`;
  }
  if (activeProfilePanel === "history") return renderProfileHistoryPanel();
  if (activeProfilePanel === "address") return renderAddressBook(metadata());
  if (activeProfilePanel === "password") return renderPasswordForm();
  return renderProfileAccount();
};

const renderProfile = () => `
  ${sectionTitle("Profil Saya")}
  <section class="profile-layout"><aside class="profile-menu">${profileMenu()}<button class="profile-logout-menu" type="button" data-action="logout-request">Keluar</button></aside>${renderProfilePanel()}</section>
`;

const renderNotifications = () => {
  const notifications = getNotifications();
  const filtered = notifications.filter((notification) => {
    if (activeNotificationFilter === "Semua") return true;
    if (activeNotificationFilter === "Belum Dibaca") return !notification.read;
    return notification.type === activeNotificationFilter.toLowerCase();
  });
  const tabs = ["Semua", "Belum Dibaca", "Pesanan", "Pembayaran", "Promo"];
  return `
    ${sectionTitle("Notifikasi", '<button class="btn btn-blue" type="button" data-action="mark-all-notifications">Tandai Semua Dibaca</button>')}
    <div class="dash-tabs notification-tabs">${tabs.map((tab) => `<button class="${activeNotificationFilter === tab ? "active" : ""}" type="button" data-action="filter-notification" data-filter="${tab}">${tab}</button>`).join("")}</div>
    <section class="notification-list polished-notification-list">
      ${filtered.length ? filtered.map((item) => `<article class="notification-card polished-notification-card ${item.read ? "read" : "unread"}" data-notification="${escapeHtml(item.id)}">
        <span class="notification-icon ${["pembayaran", "promo", "pesanan"].includes(item.type) ? item.type : "pesanan"}" aria-hidden="true">${item.type === "pembayaran" ? "Rp" : item.type === "promo" ? "%" : "SP"}</span>
        <div><div class="notification-title-row"><strong>${escapeHtml(item.title)}</strong><small>${escapeHtml(item.date)}</small></div><p>${escapeHtml(item.message)}</p><div class="notification-actions">${item.orderId ? `<button class="btn btn-blue" type="button" data-action="open-notification-order" data-order="${escapeHtml(item.orderId)}">Lihat Pesanan</button>` : ""}<button class="btn btn-ghost" type="button" data-action="mark-notification" data-notification="${escapeHtml(item.id)}">${item.read ? "Sudah Dibaca" : "Tandai Dibaca"}</button><button class="icon-button" type="button" data-action="delete-notification" data-notification="${escapeHtml(item.id)}">Hapus</button></div></div>
      </article>`).join("") : `<section class="empty-state"><h2>Tidak ada notifikasi</h2><p>Notifikasi pada kategori ini belum tersedia.</p></section>`}
    </section>
  `;
};

const renderSettings = () => `
  ${sectionTitle("Pengaturan Akun")}
  <section class="settings-layout">
    ${renderProfileAccount()}${renderPasswordForm()}${renderPreferencesForm()}
  </section>
`;

const views = { home: renderHome, catalog: renderCatalog, favorites: renderFavorites, detail: renderDetail, upload: renderUpload, cart: renderCart, checkout: renderCheckout, status: renderStatus, orderDetail: renderOrderDetail, history: renderHistory, gallery: renderGallery, profile: renderProfile, notifications: renderNotifications, settings: renderSettings };
let profilePhotoId = null;
let profilePhotoUrl = '';
let profilePhotoLoading = false;
const refreshProfilePhoto = async () => {
  const id = metadata().preferences?.profilePhotoId || null;
  if (id !== profilePhotoId) { profilePhotoId = id; profilePhotoUrl = ''; }
  if (id && !profilePhotoUrl && !profilePhotoLoading) {
    profilePhotoLoading = true;
    try { const file = await api(`/api/uploads/${encodeURIComponent(id)}`); if (profilePhotoId === id) profilePhotoUrl = file.url; }
    catch { /* Keep the default avatar if the stored file is unavailable. */ }
    finally { profilePhotoLoading = false; }
  }
  document.querySelectorAll('[data-profile-photo], .customer-user .user-dot').forEach(node => {
    node.replaceChildren();
    if (profilePhotoUrl) { const img = document.createElement('img'); img.src = profilePhotoUrl; img.alt = 'Foto profil'; node.append(img); }
  });
};
const customerNavigationKey = () => `solo-navigation:customer:${currentUser?.id || 'demo'}`;
const restoreCustomerNavigation = () => {
  try {
    const saved = JSON.parse(sessionStorage.getItem(customerNavigationKey()) || 'null');
    if (!saved || !Object.hasOwn(views, saved.view)) return;
    currentView = saved.view;
    if (typeof saved.product === 'string') selectedProductId = saved.product;
    if (typeof saved.order === 'string') selectedOrderId = saved.order;
    if (typeof saved.panel === 'string') activeProfilePanel = saved.panel;
    if (typeof saved.category === 'string') activeCategory = saved.category;
    if (typeof saved.status === 'string') activeStatusFilter = saved.status;
    if (typeof saved.search === 'string') searchInput.value = saved.search;
  } catch { /* Navigation persistence is optional when browser storage is unavailable. */ }
};
const saveCustomerNavigation = () => {
  try { sessionStorage.setItem(customerNavigationKey(), JSON.stringify({view:currentView,product:selectedProductId,order:selectedOrderId,panel:activeProfilePanel,category:activeCategory,status:activeStatusFilter,search:searchInput.value})); } catch {}
};
const render = () => {
  saveCustomerNavigation();
  content.innerHTML = (views[currentView] || views.home)();
  content.querySelectorAll('table').forEach(table=>{
    table.classList.add('customer-responsive-table');
    const headings = Array.from(table.querySelectorAll('thead th'), heading => heading.textContent.trim());
    table.querySelectorAll('tbody tr').forEach(row => {
      Array.from(row.children).forEach((cell, index) => {
        if (cell.tagName === 'TD' && cell.colSpan === 1 && headings[index]) cell.setAttribute('data-label', headings[index]);
      });
    });
    if(table.parentElement.matches('.table-card,.table-wrap,.cart-table-wrap,.profile-history-table-wrap,.responsive-table-scroll'))return;
    const wrapper=document.createElement('div');wrapper.className='responsive-table-scroll';wrapper.tabIndex=0;wrapper.setAttribute('role','region');wrapper.setAttribute('aria-label','Tabel, geser ke samping untuk melihat seluruh kolom');table.before(wrapper);wrapper.append(table);
  });
  const motionKey = currentView === 'profile' ? `${currentView}:${activeProfilePanel}` : currentView;
  if (content.dataset.motionView !== motionKey) {
    content.dataset.motionView = motionKey;
    if (typeof content.animate === 'function' && !matchMedia('(prefers-reduced-motion: reduce)').matches) {
      content.getAnimations().forEach(animation => animation.cancel());
      const entrance = content.animate([{opacity:0,transform:'translateY(10px)'},{opacity:1,transform:'translateY(0)'}],{duration:320,easing:'cubic-bezier(.22,1,.36,1)'});
      const reduce = matchMedia('(prefers-reduced-motion: reduce)');
      const stop = event => { if(event.matches) entrance.cancel(); };
      reduce.addEventListener('change',stop);
      entrance.finished.catch(()=>{}).finally(()=>reduce.removeEventListener('change',stop));
    }
  }

  const chatHost = content.querySelector('[data-customer-chat]');
  if (chatHost) void mountChat(chatHost, { api, user: currentUser });
  const accountForm = content.querySelector('form[data-form="profile"]');
  if (accountForm) {
    const photo = document.createElement('div');
    photo.className = 'profile-photo-editor';
    photo.innerHTML = `<div class="profile-identity-card"><div class="profile-photo-preview" data-profile-photo></div><div class="profile-identity-copy"><strong data-profile-identity-name>${escapeHtml(displayName())}</strong><div class="profile-photo-actions"><button type="button" class="profile-edit-photo">Edit Profil</button><button class="profile-remove-photo" type="button" data-remove-profile-photo>Hapus Foto</button></div></div><input type="file" data-profile-photo-input accept=".jpg,.jpeg,.png,.webp" aria-label="Pilih foto profil" hidden /></div>`;
    photo.querySelector('.profile-edit-photo').onclick = () => photo.querySelector('[data-profile-photo-input]').click();
    photo.querySelector('.profile-edit-photo').textContent = 'Edit Foto';
    accountForm.querySelector('h2').after(photo);
  }
  void hydrateReadyPreviews();
  void refreshProfilePhoto();
  const reviewForm = content.querySelector('form[data-form="testimonial"]');
  if (reviewForm) {
    const photoFields = document.createElement('div');
    photoFields.innerHTML = '<label class="field">Foto Hasil Cetak (opsional)<input name="reviewPhoto" type="file" accept=".jpg,.jpeg,.png,.webp" /><small>JPG, PNG atau WebP. Maksimal 10 MB. Jangan unggah foto berisi data pribadi.</small></label><label><input name="publishConsent" type="checkbox" /> Saya setuju foto disimpan sebagai foto publik dan dicantumkan di galeri setelah moderasi admin.</label>';
    reviewForm.querySelector('[type="submit"]').before(photoFields);
  }
  if (currentView === 'cart') {
    content.querySelectorAll('.cart-select').forEach(checkbox => {
      const item = getCart().find(entry => entry.id === checkbox.dataset.product);
      if (!item) return;
      const button = document.createElement('button');
      button.type = 'button';
      button.className = 'icon-button';
      button.textContent = 'Detail';
      button.addEventListener('click', () => openCartDetail(item.id));
      checkbox.closest('tr').cells[6].prepend(button);
    });
  }
  if (currentView === 'detail') updateDetailSummary();
  if (currentView === 'checkout' && selectedCartItems().length) {
    const payment = content.querySelector('.checkout-payment');
    const inactive = [];
    if (inactive.length) {
      const choices = document.createElement('fieldset');
      choices.className = 'checkout-methods delivery-options';
      const legend = document.createElement('legend');
      legend.textContent = 'Bank dan E-Wallet';
      choices.append(legend);
      inactive.forEach(gateway => {
        const label = document.createElement('label');
        const radio = document.createElement('input');
        radio.type = 'radio'; radio.disabled = true;
        label.append(radio, document.createTextNode(`${gateway.name} · belum diaktifkan admin`));
        choices.append(label);
      });
      payment.querySelector('h3').after(choices);
    }
    if (checkoutDeliveryMethod === 'Dikirim') {
      const address = content.querySelector('.checkout-address');
      const region = document.createElement('label');
      region.className = 'field';
      const regions = ['Jakarta Timur', 'Jakarta Selatan', 'Jakarta Barat', 'Jakarta Utara', 'Jakarta Pusat', 'Kepulauan Seribu', 'Bogor', 'Depok', 'Tangerang', 'Tangerang Selatan', 'Bekasi', 'Wilayah Lainnya'];
      checkoutContact.region = checkoutContact.region.replace(/^(Kota|Kabupaten) /, '');
      region.innerHTML = `<span>Wilayah Pengiriman</span><select data-checkout-contact="region" required>${regions.map(name => `<option ${checkoutContact.region === name ? 'selected' : ''}>${name}</option>`).join('')}</select><input data-checkout-contact="customRegion" aria-label="Nama wilayah pengiriman lainnya" placeholder="Tulis kota/kabupaten dan provinsi" maxlength="150" value="${escapeHtml(checkoutContact.customRegion || '')}" ${checkoutContact.region === 'Wilayah Lainnya' ? 'required' : 'hidden'} />`;
      address.before(region);
      const oldNote = address.nextElementSibling;
      if (oldNote?.classList.contains('checkout-note')) oldNote.remove();
      const totals = content.querySelector('.checkout-complete .checkout-card dl');
      const title = document.createElement('dt');
      title.textContent = 'Biaya Ongkir';
      const amount = document.createElement('dd');
      amount.dataset.shippingEstimate = '';
      totals.append(title, amount);
      updateShippingEstimate();
    } else {
      const address = document.createElement('p'); address.className = 'checkout-note';
      address.textContent = `Alamat toko: ${STORE_ADDRESS}`;
      content.querySelector('.checkout-complete .delivery-options').after(address);
    }
  }
  setActiveNav();
  updateCartCount();
  updateNotificationCount();
};

const updateShippingEstimate = () => {
  const node = content.querySelector('[data-shipping-estimate]');
  if (!node) return;
  const fee = jakartaShippingFee(checkoutContact.region);
  node.textContent = fee === 0 ? 'Gratis (Rp0)' : fee !== null ? money(fee) : 'Menunggu konfirmasi tarif / jarak';
};
const toggleFavorite = async (productId,designId) => {
  const key=designId?readyFavoriteKey(productId,designId):productId;
  if(!resolveFavorite(key))throw new Error('Produk atau desain tidak tersedia. Muat ulang katalog.');
  const favorites=getFavorites();
  saveFavorites(favorites.includes(key)?favorites.filter(id=>id!==key):[...favorites,key]);
  await flush();render();
};

const markNotification = (notificationId) => {
  saveNotifications(getNotifications().map((item) => item.id === notificationId ? { ...item, read: true } : item));
  render();
};

const deleteNotification = async (notificationId) => {
  await flush();
  await api('/api/notifications/delete', { method: 'POST', body: { id: notificationId } });
  await runtime.refresh();
  render();
};

const markAllNotifications = () => {
  saveNotifications(getNotifications().map((item) => ({ ...item, read: true })));
  render();
};

const settleOrder = async (orderId) => {
  const order = getOrders().find((item) => item.id === orderId);
  if (!order || !paymentKind(order)) return;
  const kind = paymentKind(order);
  const method = activeSettlementMethod(order);
  const methodLabel = settlementMethodLabel(method);
  if (!method) throw new Error("Tidak ada metode pembayaran aktif.");
  if (gatewayGroup(method)==='Tunai' && kind==='dp') throw new Error("Pembayaran DP harus menggunakan metode nontunai.");
  if (method === "Cash" && order.deliveryMethod !== "Ambil di Toko") throw new Error("Cash hanya tersedia untuk ambil di toko.");
  if (method !== "Cash" && !settlementEvidence?.id) throw new Error("Unggah bukti pembayaran terlebih dahulu.");
  saveOrders(getOrders().map((item) => item.id === orderId ? { ...item, paymentStatus: kind === "dp" ? "Menunggu Verifikasi DP" : "Menunggu Verifikasi Pelunasan", paymentMethod: methodLabel, paymentEvidenceId: method === "Cash" ? null : settlementEvidence.id, paymentProof: method === "Cash" ? null : settlementEvidence.id } : item));
  await flush();
  if (!realMode) {
  saveNotifications([{
    id: `notif-lunas-${orderId}-${Date.now()}`,
    type: "pembayaran",
    title: `${kind === "dp" ? "DP" : "Pelunasan"} menunggu verifikasi`,
    message: `Pembayaran ${kind === "dp" ? "DP" : "pelunasan"} pesanan ${orderId} melalui ${methodLabel} menunggu verifikasi admin.`,
    date: new Intl.DateTimeFormat("id-ID", { day: "2-digit", month: "short", year: "numeric", hour: "2-digit", minute: "2-digit" }).format(new Date()),
    orderId,
    read: false,
  }, ...getNotifications()]);
  }
  await flush();
  closePaymentModal();
  render();
};

const requestCancellationReason = () => new Promise(resolve => {
  const dialog = document.createElement('dialog');
  dialog.className = 'cancel-reason-dialog';
  dialog.setAttribute('aria-label', 'Batalkan Pesanan');
  dialog.innerHTML = '<form><h2>Batalkan Pesanan</h2><label class="field">Alasan Pembatalan<textarea name="reason" rows="4" minlength="5" maxlength="1000" required placeholder="Jelaskan alasan pembatalan pesanan Anda"></textarea></label><div class="profile-actions"><button type="button" class="btn btn-ghost" data-back>Kembali</button><button type="submit" class="btn btn-primary">Konfirmasi Pembatalan</button></div></form>';
  dialog.querySelector('[data-back]').onclick = () => dialog.close();
  dialog.querySelector('form').onsubmit = event => { event.preventDefault(); const reason = event.target.elements.reason.value.trim(); if (reason.length >= 5) dialog.close(reason); };
  dialog.addEventListener('close', () => { const result = dialog.returnValue; dialog.remove(); resolve(result || null); }, { once: true });
  document.body.append(dialog); dialog.showModal();
});
const cancelOrder = async (orderId) => {
  const order = getOrders().find((item) => item.id === orderId);
  if (!order) return;
  if (!canCancelOrder(order)) {
    showError(new Error('Pesanan tidak dapat dibatalkan karena sudah diproses. Silakan hubungi admin jika membutuhkan bantuan.'));
    return;
  }
  const reason = await requestCancellationReason();
  if (!reason) return;
  await flush();
  await api('/api/orders/cancel', { method: 'POST', body: { orderId, reason } });
  await runtime.refresh();
  if (!realMode) {
  saveNotifications([{
    id: `notif-batal-${orderId}-${Date.now()}`,
    type: "pesanan",
    title: "Pesanan dibatalkan",
    message: `Pesanan ${orderId} berhasil dibatalkan sebelum masuk proses produksi.`,
    date: new Intl.DateTimeFormat("id-ID", { day: "2-digit", month: "short", year: "numeric", hour: "2-digit", minute: "2-digit" }).format(new Date()),
    orderId,
    read: false,
  }, ...getNotifications()]);
  }
  await flush();
  render();
};

const addToCart = async (productId, directCheckout=false) => {
  if(directCheckout&&!uploadedFile?.id)throw new Error('Unggah file desain terlebih dahulu sebelum checkout.');
  const product = productById(productId);
  const draft = productDraft(product);
  const cart = getCart();
  const quote = quoteItem(product, draft);
  const existing = cart.find((item) => item.productId === productId && (item.fileId || null) === (uploadedFile?.id || null) && item.notes === draft.notes && JSON.stringify(item.specifications) === JSON.stringify(quote.specifications || draft.specifications));
  if (existing) {
    existing.qty = Math.min(100000, existing.qty + draft.qty);
    existing.selected = true;
    if (uploadedFile) Object.assign(existing, { fileId: uploadedFile.id, file: uploadedFile });
  } else {
    cart.push({ id: crypto.randomUUID(), productId, qty: draft.qty, packSize: packageSize(product), specifications: { ...draft.specifications }, notes: draft.notes || '', ...quote, selected: true, fileId: uploadedFile?.id || null, file: uploadedFile });
  }
  if(directCheckout){const selectedId=existing?.id||cart[cart.length-1].id;cart.forEach(item=>item.selected=item.id===selectedId);}
  saveCart(cart);
  await flush();
  uploadedFile = null;
  uploadedFileName = "";
  if(directCheckout)checkoutEvidence=null;
  await setView(directCheckout?"checkout":"cart");
};
const openCheckoutEditor = () => {
 const items=selectedCartItems();if(!items.length)return;
 if(items.length===1){openCartDetail(items[0].id);return;}
 const chooser=document.createElement('dialog');chooser.className='store-order-dialog';
 chooser.innerHTML=`<h2>Ubah Pesanan</h2><p>Pilih produk yang ingin diubah.</p>${items.map(item=>`<p><button type="button" class="btn btn-ghost" data-edit-item="${escapeHtml(item.id)}">${escapeHtml(productById(item.productId).name)} - ${item.qty} ${escapeHtml(item.quantityUnit||'pcs')}</button></p>`).join('')}<button type="button" class="btn btn-ghost" data-close>Batal</button>`;
 document.body.append(chooser);chooser.onclose=()=>chooser.remove();chooser.querySelector('[data-close]').onclick=()=>chooser.close();chooser.addEventListener('click',event=>{const button=event.target.closest('[data-edit-item]');if(button){chooser.close();openCartDetail(button.dataset.editItem);}});chooser.showModal();
};
const openCartDetail = (id) => {
  const original = getCart().find(item => item.id === id);
  if (!original) return;
  const product = productById(original.productId);
  const draft = structuredClone(original);
  const options = specificationOptions(product);
  document.querySelector('#cartDetailDialog')?.remove();
  const dialog = document.createElement('dialog');
  dialog.id = 'cartDetailDialog';
  dialog.setAttribute('aria-labelledby', 'cartDetailTitle');
  const select = (key, title) => `<label>${title}<select name="${key}">${[...new Set([draft.specifications[key], ...options[key]])].filter(Boolean).map(value => `<option value="${escapeHtml(value)}" ${variantUnavailable(product,key,value) ? "disabled" : ""} ${value === draft.specifications[key] ? 'selected' : ''}>${escapeHtml(variantLabel(product,key,value))}</option>`).join('')}</select></label>`;
  dialog.innerHTML = `<form><h2 id="cartDetailTitle">Detail ${escapeHtml(product.name)}</h2><div class="spec-grid">${select('size','Ukuran')}${select('paper','Bahan')}${select('finish','Finishing')}${!isCard(product)&&product.id!=='banner'?`<label>Satuan Pesanan<select name="orderUnit"><option value="pcs" ${draft.orderUnit==='pcs'||(!draft.orderUnit&&isPieceProduct(product))?'selected':''}>pcs</option><option value="paket" ${draft.orderUnit==='paket'||(!draft.orderUnit&&!isPieceProduct(product))?'selected':''}>Paket (100 pcs)</option></select></label>`:''}<label>Jumlah (${isPieceProduct(product) ? 'pcs' : 'paket'})<input name="qty" type="number" min="1" max="100000" step="1" required value="${draft.qty}" /></label>${isCard(product) ? `<input type="hidden" name="orientation" value="horizontal"><label data-custom>Lebar (cm)<input name="width" type="number" min="3" max="20" step="0.1" value="${draft.specifications.width || 9}" /></label><label data-custom>Tinggi (cm)<input name="height" type="number" min="3" max="20" step="0.1" value="${draft.specifications.height || 5.5}" /></label>` : ''}</div><label class="field">Unggah Desain<input name="design" type="file" accept=".pdf,.jpg,.jpeg,.png,.cdr,.ai" /><small data-file-name></small></label><label class="field">Keterangan (opsional)<textarea name="notes" rows="3" maxlength="2000">${escapeHtml(draft.notes || '')}</textarea></label><strong data-total></strong><p data-error role="status"></p><div class="cart-detail-actions"><button type="button" class="btn btn-ghost" data-close>Batal</button><button type="submit" class="btn btn-primary">Simpan Perubahan</button></div></form>`;
  document.body.append(dialog);
  const form = dialog.querySelector('form');
  const errorText = dialog.querySelector('[data-error]');
  let uploading = false;
  const fileName = () => { dialog.querySelector('[data-file-name]').textContent = draft.file?.name || 'Belum ada desain. Dapat dilengkapi sebelum checkout. Maksimal 10 MB.'; };
  const update = () => {
    draft.qty = Number(form.elements.qty.value);
    if(form.elements.orderUnit)draft.orderUnit=form.elements.orderUnit.value;
    for (const key of ['size','paper','finish','orientation','width','height']) {
      if (form.elements[key]) draft.specifications[key] = ['width','height'].includes(key) ? Number(form.elements[key].value) : form.elements[key].value;
    }
    draft.notes = form.elements.notes.value;
    dialog.querySelectorAll('[data-custom]').forEach(label => { label.hidden = draft.specifications.size !== 'Custom'; });
    try {
      const quote = quoteItem(product, draft);
      dialog.querySelector('[data-total]').textContent = `Total Harga ${money(quote.subtotal)}`;
      errorText.textContent = '';
      return quote;
    } catch (error) { errorText.textContent = error.message; dialog.querySelector('[data-total]').textContent = 'Total Harga -'; return null; }
  };
  form.addEventListener('input', event => { if (event.target.name !== 'design') update(); });
  form.elements.design.addEventListener('change', async event => {
    const file = event.target.files?.[0];
    if (!file) return;
    uploading = true;
    form.querySelector('[type="submit"]').disabled = true;
    try { const saved = await uploadFile(file); draft.fileId = saved.id; draft.file = saved; fileName(); errorText.textContent = ''; }
    catch (error) { errorText.textContent = error.message; }
    finally { uploading = false; form.querySelector('[type="submit"]').disabled = false; }
  });
  dialog.querySelector('[data-close]').onclick = () => dialog.close();
  form.addEventListener('submit', event => {
    event.preventDefault();
    if (uploading) return;
    const quote = update();
    if (!quote) return;
    runAction(event.submitter, async () => {
      if (!getCart().some(item => item.id === id)) throw new Error('Produk tidak lagi tersedia di keranjang.');
      saveCart(getCart().map(item => item.id === id ? { ...item, ...draft, ...quote, selected: item.selected } : item));
      await flush();
      dialog.close();
      render();
    });
  });
  fileName(); update(); dialog.showModal();
};
const changeQty = (productId, amount) => {
  saveCart(getCart().map((item) => item.id === productId ? { ...item, qty: Math.min(100000, Math.max(1, item.qty + amount)) } : item));
  render();
};
const toggleCartItem = (productId, selected) => {
  saveCart(getCart().map((item) => item.id === productId ? { ...item, selected } : item));
  render();
};
const removeCart = (productId) => {
  saveCart(getCart().filter((item) => item.id !== productId));
  render();
};
const createOrder = async () => {
  const cart = getCart();
  const selectedItems = cart.filter((item) => item.selected);
  if (!selectedItems.length) return;
  if (!checkoutContact?.name.trim()) throw new Error('Isi nama pemesan atau penerima.');
  if (!/^[+\d\s()-]{8,25}$/.test(checkoutContact.phone.trim())) throw new Error('Isi nomor WhatsApp yang valid.');
  if (checkoutDeliveryMethod === 'Dikirim' && checkoutContact.address.trim().length < 10) throw new Error('Isi alamat pengiriman lengkap, termasuk kota dan kode pos.');
  if (checkoutDeliveryMethod === 'Dikirim' && checkoutContact.region === 'Wilayah Lainnya' && !checkoutContact.customRegion?.trim()) throw new Error('Isi nama kota/kabupaten dan provinsi pengiriman.');
  if (checkoutPaymentMethod === 'Cash') throw new Error('Pembayaran DP hanya melalui bank atau e-wallet. Cash tersedia saat pelunasan di toko.');
  if (!settlementOptions({ deliveryMethod: checkoutDeliveryMethod }).includes(checkoutPaymentMethod)) throw new Error("Tujuan pembayaran metode ini belum dikonfigurasi admin.");
  if (checkoutPaymentMethod === "Cash" && checkoutDeliveryMethod !== "Ambil di Toko") throw new Error("Cash hanya tersedia untuk ambil di toko.");
  if (checkoutPaymentMethod !== "Cash" && !checkoutEvidence?.id) throw new Error("Unggah bukti pembayaran DP terlebih dahulu.");
  if (realMode && selectedItems.some((item) => !item.fileId)) throw new Error("Setiap produk harus memiliki file desain yang sudah diunggah.");
  const first = productById(selectedItems[0].productId);
  const total = cartTotal();
  const order = {
    id: `SPK-${new Date().getFullYear()}${String(new Date().getMonth() + 1).padStart(2, "0")}-${crypto.randomUUID().slice(0, 8).toUpperCase()}`,
    date: new Intl.DateTimeFormat("id-ID", { day: "2-digit", month: "short", year: "numeric" }).format(new Date()),
    product: selectedItems.length > 1 ? `${first.name} + ${selectedItems.length - 1} produk` : first.name,
    customerName: checkoutContact.name.trim(),
    phone: checkoutContact.phone.trim(),
    total,
    pointsUsed: checkoutBenefits(total,memberPoints(getOrders(),currentUser.id).points,checkoutUsePoints).pointsUsed,
    status: "Menunggu Konfirmasi",
    deliveryMethod: checkoutDeliveryMethod,
    paymentMethod: settlementMethodLabel(checkoutPaymentMethod),
    paymentStatus: "Menunggu Verifikasi DP",
    paidAmount: 0,
    address: checkoutDeliveryMethod === 'Dikirim' ? checkoutContact.address.trim() : '',
    notes: checkoutContact.notes.trim(),
    shippingRegion: checkoutDeliveryMethod === 'Dikirim' ? checkoutContact.region === 'Wilayah Lainnya' ? checkoutContact.customRegion.trim() : checkoutContact.region : null,
    shippingOrigin: checkoutDeliveryMethod === 'Dikirim' ? STORE_ADDRESS : null,
    shippingMinimum: checkoutDeliveryMethod === 'Dikirim' && checkoutContact.region === 'Jakarta Timur' ? EAST_JAKARTA_MINIMUM : 0,
    shippingFeeQuote: checkoutDeliveryMethod === 'Dikirim' ? jakartaShippingFee(checkoutContact.region) : 0,
    shippingQuoteStatus: checkoutDeliveryMethod === 'Dikirim' ? 'Menunggu konfirmasi ongkir berdasarkan jarak' : 'Tidak perlu pengiriman',
    paymentEvidenceId: checkoutPaymentMethod === "Cash" ? null : checkoutEvidence.id,
    paymentProof: checkoutPaymentMethod === "Cash" ? null : checkoutEvidence.id,
    fileId: selectedItems[0].fileId,
    designUpload: selectedItems[0].fileId,
    designFile: selectedItems[0].file?.name || "Belum diunggah",
    designStatus: selectedItems[0].fileId ? "Sudah diunggah" : "Belum diunggah",
    items: selectedItems.map((item) => ({ ...item, ...quoteItem(productById(item.productId), item), productName: productById(item.productId).name })),
  };
  saveOrders([order, ...getOrders()]);
  await flush();
  if (!realMode) {
  saveNotifications([{
    id: `notif-${order.id}-${Date.now()}`,
    type: "pesanan",
    title: "Pesanan menunggu konfirmasi",
    message: `Pesanan ${order.id} berhasil dibuat dan sedang menunggu konfirmasi admin.`,
    date: new Intl.DateTimeFormat("id-ID", { day: "2-digit", month: "short", year: "numeric", hour: "2-digit", minute: "2-digit" }).format(new Date()),
    orderId: order.id,
    read: false,
  }, ...getNotifications()]);
  }
  saveCart(cart.filter((item) => !item.selected));
  await flush();
  checkoutEvidence = null;
  uploadedFileName = "";
  selectedOrderId = order.id;
  checkoutContact = null;
  await setView("orderDetail");
  await showFeedback({ type: 'success', title: 'Checkout berhasil', message: `Pesanan ${order.id} berhasil dibuat dan bukti pembayaran DP berhasil diajukan. Pembayaran menunggu verifikasi admin.`, confirmLabel: 'Lihat Pesanan' });
};

content.addEventListener("submit", (event) => {
  const form = event.target.closest("form[data-form]");
  if (!form) return;
  event.preventDefault();
  runAction(event.submitter, async () => {
    const values = Object.fromEntries(new FormData(form));
    let result;
    if (form.dataset.form === "testimonial") {
      const order = getOrders().find((item) => item.id === form.dataset.order);
      if (!order || order.status !== "Selesai" || order.paymentStatus !== "Lunas" || order.customerId && order.customerId !== currentUser?.id) throw new Error("Ulasan hanya tersedia untuk pesanan Anda yang sudah selesai dan lunas.");
      const rating = Number(values.rating);
      const comment = values.comment.trim();
      if (!Number.isInteger(rating) || rating < 1 || rating > 5 || comment.length < 3 || comment.length > 2000) throw new Error("Isi rating 1-5 dan ulasan sepanjang 3-2000 karakter.");
      await flush();
      const photoFile = form.elements.reviewPhoto?.files?.[0];
      let photoPath;
      if (photoFile) {
        if (!form.elements.publishConsent.checked) throw new Error('Setujui publikasi foto sebelum mengunggah.');
        if (!['image/jpeg','image/png','image/webp'].includes(photoFile.type)) throw new Error('Foto harus JPG, PNG atau WebP.');
        photoPath = (await uploadFile(photoFile, 'review')).path;
      }
      await api("/api/testimonials", { method: "POST", body: { orderId: order.id, rating, comment, photoPath } });
      submittedReviewOrders.add(order.id);
      form.querySelector("[data-save-status]").textContent = "Ulasan berhasil dikirim dan menunggu moderasi.";
      form.querySelectorAll("input, select, textarea, button").forEach((field) => { field.disabled = true; });
      // runAction restores its button; remove it after the successful submission.
      event.submitter?.remove();
      if (runtime?.refresh) await runtime.refresh();
      return;
    } else if (form.dataset.form === "password") {
      if (values.password !== values.confirmPassword) throw new Error("Konfirmasi password belum sama.");
      result = await api("/api/auth/password", { method: "POST", body: { currentPassword: values.currentPassword, password: values.password } });
      form.reset();
      await flush();
      goLogin();
      return;
    } else {
      const changes = form.dataset.form === "preferences"
        ? { preferences: { ...metadata().preferences, ...Object.fromEntries(preferenceFields.filter(([key]) => form.elements[key]).map(([key]) => [key, form.elements[key].checked])) } }
        : { full_name: values.full_name.trim(), phone: values.phone.trim(), address: values.address.trim() };
      result = await api("/api/auth/profile", { method: "PATCH", body: changes });
      if (changes.preferences && Object.entries(changes.preferences).some(([key, value]) => result?.user?.user_metadata?.preferences?.[key] !== value)) throw new Error("Server belum menyimpan preferensi notifikasi.");
      currentUser = result?.user || { ...currentUser, user_metadata: { ...metadata(), ...changes } };
      runtime.user = currentUser;
      if (['profile', 'address'].includes(form.dataset.form) && checkoutContact) {
        checkoutContact.name = changes.full_name;
        checkoutContact.phone = changes.phone;
        checkoutContact.address = changes.address;
      }
      restoreCustomerNavigation();
      topUserName.textContent = displayName();
      if (form.dataset.form === 'address') {
        render();
        content.querySelector('[data-save-status]').textContent = 'Alamat berhasil disimpan.';
        return;
      }
    }
    form.querySelector("[data-save-status]").textContent = "Perubahan berhasil disimpan.";
  });
});

content.addEventListener("click", (event) => {
  const target = event.target.closest("button, a");
  if (!target) return;
  const view = target.dataset.view;
  const action = target.dataset.action;
  if(action==='edit-checkout-orders'){openCheckoutEditor();return;}
  const productId = target.dataset.product;
  if (target.hasAttribute('data-remove-profile-photo')) {
    runAction(target, async () => {
      const preferences = { ...metadata().preferences, profilePhotoId: null };
      const result = await api('/api/auth/profile', { method: 'PATCH', body: { preferences } });
      currentUser = result.user; runtime.user = currentUser;
      await refreshProfilePhoto();
      content.querySelectorAll('[data-profile-identity-name]').forEach(node => { node.textContent = displayName(); });
    });
    return;
  }
  if (view) {
    setView(view);
    return;
  }
  if(action==='address-choose'){openAddressChooser();return;}
  if(action==='address-add'||action==='address-edit'){
    target.closest('.address-chooser-dialog')?.close();
    openAddressEditor(target.dataset.addressId,target.dataset.addressMode);return;
  }
  if(action==='address-select'){
    runAction(target,async()=>{
      const entry=addressBook(metadata()).find(item=>item.id===target.dataset.addressId);
      if(!entry)throw new Error('Alamat tidak ditemukan.');
      if(target.dataset.addressMode==='checkout')useCheckoutAddress(entry);
      else await persistAddressBook(addressBook(metadata()),entry.id);
      target.closest('.address-chooser-dialog')?.close();render();
    });return;
  }
  if(action==='address-delete'){
    target.closest('.address-chooser-dialog')?.close();
    runAction(target,async()=>{
      if(!await showFeedback({title:'Hapus Alamat?',message:'Alamat ini akan dihapus dari daftar alamat Anda.',cancel:true,confirmLabel:'Hapus Alamat'}))return;
      const entries=addressBook(metadata()).filter(entry=>entry.id!==target.dataset.addressId);
      await persistAddressBook(entries,selectedAddress(metadata())?.id);
      if(!entries.length && checkoutContact)checkoutContact={...checkoutContact,name:displayName(),phone:metadata().phone||'',address:'',addressId:null};
      render();
    });return;
  }
  if (action === 'ready-preview-retry') {
    runAction(target,async()=>{await runtime.refresh();await hydrateReadyPreviews(target.closest('.ready-product-dialog')||content);});return;
  }
  if (action === 'ready-detail') { try { openReadyDetail(productId,target.dataset.design); } catch(error) { showError(error); } return; }
  if (action === 'ready-checkout') {
    target.closest('.ready-product-dialog')?.close();
    runAction(target,async()=>{
      await runtime.refresh(); refreshProducts();
      const original=productById(productId);
      const design=target.dataset.design?readyDesigns(original).find(d=>d.id===target.dataset.design):null;
      if(target.dataset.design && (!design||!design.enabled))throw new Error('Desain sudah tidak tersedia. Muat ulang katalog.');
      const product=design?applyReadyDesign(original,design):readyExample(original);
      if (!product.readyEnabled || (!product.readyDesignId && !product.readyExample)) throw new Error('Desain siap cetak produk ini belum disiapkan admin. Gunakan Lihat Detail untuk pesanan dengan desain sendiri.');
      const draft=readyDraftFor(product,target.dataset.design);
      const quote=quoteItem(product,draft);
      let designFile;
      if (product.readyExample) designFile=await exampleDesignFile(product);
      else {
      const source=await api(`/api/uploads/${encodeURIComponent(product.readyDesignId)}`);
      const response=await fetch(source.url);
      if (!response.ok) throw new Error('Desain siap cetak gagal dimuat. Silakan coba kembali.');
      const blob=await response.blob();
      designFile=new File([blob],product.readyDesignName,{type:blob.type});
      }
      const file=await uploadFile(designFile);
      const item={id:crypto.randomUUID(),productId,...draft,...quote,packSize:packageSize(product),selected:true,fileId:file.id,file,readyDesignTitle:product.readyTitle||product.name,notes:`Desain siap cetak: ${product.readyTitle||product.name}`};
      saveCart([...getCart().map(existing=>({...existing,selected:false})),item]);
      await flush();checkoutEvidence=null;await setView('checkout');
    });return;
  }
  if (action === "detail") {
    selectedProductId = productId;
    setView("detail");
  }
  if (action === "upload") {
    const quantity = content.querySelector("#productPackageQty");
    if (!capturePackageQuantity(quantity, productId)) { showError(new Error('Masukkan jumlah yang valid, mulai dari 1 hingga 100.000.')); return; }
    try { quoteItem(productById(productId), productDraft(productById(productId))); } catch (error) { showError(error); return; }
    uploadedFile = null;
    uploadedFileName = "";
    selectedProductId = productId;
    setView("upload");
  }
  if (action === 'card-orientation') {
    const draft = productDraft(productById(selectedProductId));
    const next = target.dataset.orientation;
    if (next !== draft.specifications.orientation) {
      [draft.specifications.width, draft.specifications.height] = [draft.specifications.height, draft.specifications.width];
      draft.specifications.orientation = next;
    }
    content.querySelectorAll('[data-action="card-orientation"]').forEach((button) => button.setAttribute('aria-pressed', String(button.dataset.orientation === next)));
    content.querySelectorAll('[data-card-dimension]').forEach((input) => { input.value = draft.specifications[input.dataset.cardDimension]; });
    updateDetailSummary();
  }
  if (action === 'use-card-budget') {
    try {
      const product = productById(selectedProductId);
      const draft = productDraft(product);
      const count = Math.floor(50000 / quoteItem(product, draft).unitPrice);
      if (count < 1) throw new Error('Harga satu pcs melebihi anggaran Rp50.000.');
      draft.qty = count;
      content.querySelector('#productPackageQty').value = count;
      updateDetailSummary();
    } catch (error) { showError(error); }
  }
  if (action === "toggle-favorite") runAction(target,()=>toggleFavorite(productId,target.dataset.design));
  if (action === "add-cart") runAction(target, () => addToCart(productId));
  if (action === "upload-checkout") runAction(target, () => addToCart(productId,true));
  if (action === "qty-plus") changeQty(productId, 1);
  if (action === "qty-minus") changeQty(productId, -1);
  if (action === "remove-cart-request") openRemoveConfirm(productId);
  if (action === "pay-dp") runAction(target, createOrder);
  if (action === "order-detail") {
    selectedOrderId = target.dataset.order;
    orderDetailBackView = currentView === "profile" ? "profile" : "status";
    setView("orderDetail");
  }
  if (action === "filter-status") {
    activeStatusFilter = target.dataset.status || "Semua";
    setView("status");
  }
  if (action === "filter-notification") {
    activeNotificationFilter = target.dataset.filter || "Semua";
    setView("notifications");
  }
  if (action === "mark-notification") markNotification(target.dataset.notification);
  if (action === "delete-notification") runAction(target, () => deleteNotification(target.dataset.notification));
  if (action === "mark-all-notifications") markAllNotifications();
  if (action === "profile-panel") {
    activeProfilePanel = target.dataset.panel || "account";
    render();
  }
  if (action === "settle-order") openPaymentModal(target.dataset.order);
  if (action === "cancel-order") runAction(target, () => cancelOrder(target.dataset.order));
  if (action === "production-proof") runAction(target, async () => {
    const file = await api(`/api/uploads/${encodeURIComponent(target.dataset.file)}`);
    const link = document.createElement('a'); link.href = file.url; link.target = '_blank'; link.rel = 'noopener noreferrer'; link.click();
  });
  if (action === "complete-order") runAction(target, async () => {
    if (!await showFeedback({title:'Selesaikan Pesanan?',message:'Pastikan seluruh hasil cetak sudah Anda terima. Tandai pesanan ini selesai?',cancel:true,confirmLabel:'Ya, Pesanan Diterima'})) return;
    await runtime.flush();
    await api('/api/orders/complete', {method:'POST',body:{orderId:target.dataset.order}});
    await runtime.refresh(); render();
    showFeedback({type:'success',title:'Pesanan Selesai',message:'Terima kasih. Anda sekarang dapat memberikan penilaian dan ulasan.'});
  });
  if (action === "open-notification-order") {
    const orderId = target.dataset.order;
    saveNotifications(getNotifications().map(item => item.orderId === orderId ? { ...item, read: true } : item));
    selectedOrderId = orderId;
    orderDetailBackView = "notifications";
    setView("orderDetail");
  }
  if (action === "filter") {
    activeCategory = target.dataset.category || "";
    searchInput.value = activeCategory;
    setView("catalog");
  }
  if (action === "clear-search") {
    activeCategory = "";
    searchInput.value = "";
    setView("catalog");
  }
  if (action === "choose-file") content.querySelector("#designFile")?.click();
  if (action === "logout-request") openLogoutConfirm();
});

content.addEventListener("input", (event) => {
  if (event.target.dataset.checkoutContact && checkoutContact) {
    checkoutContact[event.target.dataset.checkoutContact] = event.target.value;
    if (event.target.dataset.checkoutContact === 'region') {
      const custom = content.querySelector('[data-checkout-contact="customRegion"]');
      if (custom) { custom.hidden = checkoutContact.region !== 'Wilayah Lainnya'; custom.required = !custom.hidden; }
      updateShippingEstimate();
    }
  }
  if (event.target.id === "productPackageQty" && capturePackageQuantity(event.target)) updateDetailSummary();
  if (event.target.dataset.cardDimension) {
    productDraft(productById(selectedProductId)).specifications[event.target.dataset.cardDimension] = Number(event.target.value);
    updateDetailSummary();
  }
  if (event.target.id === 'designNotes') productDraft(productById(selectedProductId)).notes = event.target.value;
});

content.addEventListener("change", (event) => {
  if (event.target.name === "useCheckoutPoints") { checkoutUsePoints=event.target.checked; checkoutEvidence=null; render(); return; }
  if (event.target.matches('[data-profile-photo-input]')) {
    const file = event.target.files?.[0];
    if (!file) return;
    runAction(event.target, async () => {
      if (!['image/jpeg','image/png','image/webp'].includes(file.type)) throw new Error('Foto profil harus JPG, PNG atau WebP.');
      const saved = await uploadFile(file);
      const preferences = { ...metadata().preferences, profilePhotoId: saved.id };
      const result = await api('/api/auth/profile', { method: 'PATCH', body: { preferences } });
      currentUser = result.user; runtime.user = currentUser;
      await refreshProfilePhoto();
      await showFeedback({ title: 'Foto profil tersimpan', message: 'Foto profil Anda berhasil diperbarui.' });
    });
  }
  if (event.target.dataset.specification) {
    const product = productById(selectedProductId);
    const key = event.target.dataset.specification;
    if (!specificationOptions(product)[key]?.includes(event.target.value)) return;
    productDraft(product).specifications[key] = event.target.value;
    if (isCard(product) && key === 'size') {
      content.querySelector('[data-custom-card-size]').hidden = event.target.value !== 'Custom';
      if (event.target.value !== 'Custom') {
        const draft = productDraft(product);
        draft.specifications.width = draft.specifications.orientation === 'vertical' ? 5.5 : 9;
        draft.specifications.height = draft.specifications.orientation === 'vertical' ? 9 : 5.5;
        content.querySelectorAll('[data-card-dimension]').forEach((input) => { input.value = draft.specifications[input.dataset.cardDimension]; });
      }
    }
    updateDetailSummary();
  }
  if (event.target.id === "productPackageQty") {
    if (!capturePackageQuantity(event.target)) { showError(new Error('Jumlah harus berupa bilangan bulat dari 1 hingga 100.000.')); return; }
    updateDetailSummary();
  }
  if (event.target.dataset.cartDesign) {
    const id = event.target.dataset.cartDesign;
    const file = event.target.files?.[0];
    if (!file) return;
    runAction(event.target, async () => {
      const saved = await uploadFile(file);
      saveCart(getCart().map(item => item.id === id ? { ...item, fileId: saved.id, file: saved } : item));
      await flush();
      render();
    });
  }
  if (event.target.id === "designFile") {
    const file = event.target.files?.[0];
    uploadedFile = null;
    uploadedFileName = "";
    runAction(event.target, async () => {
      const saved = await uploadFile(file);
      uploadedFile = saved;
      uploadedFileName = saved.name;
      if (currentView === "upload") render();
    });
  }
  if (event.target.id === "checkoutEvidence") {
    checkoutEvidence = null;
    runAction(event.target, async () => {
      checkoutEvidence = await uploadFile(event.target.files?.[0]);
      if (currentView === "checkout") render();
    });
  }
  if (event.target.name === "paymentMethod") {
    checkoutPaymentMethod = event.target.value;
    checkoutEvidence = null;
    render();
  }
  if (event.target.classList.contains("cart-select")) {
    toggleCartItem(event.target.dataset.product, event.target.checked);
  }
  if (event.target.name === "deliveryMethod") {
    checkoutDeliveryMethod = event.target.value;
    checkoutEvidence = null;
    render();
  }
});

content.addEventListener('dragover', (event) => {
  if (event.target.closest('.upload-drop')) { event.preventDefault(); event.target.closest('.upload-drop').classList.add('dragging'); }
});
content.addEventListener('dragleave', (event) => event.target.closest('.upload-drop')?.classList.remove('dragging'));
content.addEventListener('drop', (event) => {
  if (!event.target.closest('.upload-drop')) return;
  event.preventDefault();
  runAction(null, async () => {
    if (event.dataTransfer.files.length !== 1) throw new Error('Unggah satu file desain untuk setiap item pesanan.');
    uploadedFile = await uploadFile(event.dataTransfer.files[0]);
    uploadedFileName = uploadedFile.name;
    render();
  });
});
document.querySelector('#feedbackDialog').addEventListener('close', (event) => { if (!event.target.open) { feedbackResolver?.(false); feedbackResolver = null; } });

document.querySelectorAll("[data-view]").forEach((button) => button.addEventListener("click", () => setView(button.dataset.view)));
searchInput.addEventListener("input", () => {
  if (currentView !== "catalog") currentView = "catalog";
  activeCategory = "";
  render();
});
const mobileMenuButton = document.querySelector('#customerMenu');
const mobileMenuBackdrop = document.createElement('button');
mobileMenuBackdrop.type='button';mobileMenuBackdrop.className='customer-menu-backdrop';mobileMenuBackdrop.hidden=true;mobileMenuBackdrop.tabIndex=-1;mobileMenuBackdrop.setAttribute('aria-label','Tutup menu pelanggan');
document.body.append(mobileMenuBackdrop);
mobileMenuButton.innerHTML='<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" aria-hidden="true"><path d="M4 6h16M4 12h16M4 18h16"/></svg>';
mobileMenuButton.setAttribute('aria-controls','customerSidebar');mobileMenuButton.setAttribute('aria-expanded','false');
function closeCustomerMobileMenu(returnFocus=false){
 sidebar.classList.remove('open');mobileMenuBackdrop.hidden=true;document.body.classList.remove('customer-menu-open');mobileMenuButton.setAttribute('aria-expanded','false');
 document.querySelector('.customer-workspace').inert=false;
 sidebar.removeAttribute('aria-modal');sidebar.removeAttribute('role');
 sidebarToggle.setAttribute('aria-label','Tutup sidebar');
 if(returnFocus)mobileMenuButton.focus();
}
function openCustomerMobileMenu(){
 sidebar.classList.add('open');mobileMenuBackdrop.hidden=false;document.body.classList.add('customer-menu-open');mobileMenuButton.setAttribute('aria-expanded','true');
 sidebar.setAttribute('role','dialog');sidebar.setAttribute('aria-modal','true');sidebar.setAttribute('aria-label','Menu pelanggan');sidebarToggle.setAttribute('aria-label','Tutup menu');
 document.querySelector('.customer-workspace').inert=true;sidebarToggle.focus();
}
mobileMenuButton.addEventListener('click',()=>sidebar.classList.contains('open')?closeCustomerMobileMenu(true):openCustomerMobileMenu());
mobileMenuBackdrop.addEventListener('click',()=>closeCustomerMobileMenu(true));
document.addEventListener('keydown',event=>{
 if(!sidebar.classList.contains('open')||!matchMedia('(max-width:760px)').matches)return;
 if(event.key==='Escape'){event.preventDefault();closeCustomerMobileMenu(true);}
 if(event.key==='Tab'){
  const focusable=[...sidebar.querySelectorAll('a[href],button:not(:disabled)')].filter(node=>node.getClientRects().length);
  const first=focusable[0],last=focusable.at(-1);
  if(event.shiftKey&&document.activeElement===first){event.preventDefault();last?.focus();}
  else if(!event.shiftKey&&document.activeElement===last){event.preventDefault();first?.focus();}
 }
});
matchMedia('(max-width:760px)').addEventListener('change',()=>closeCustomerMobileMenu());
sidebarToggle.addEventListener('click',()=>matchMedia('(max-width:760px)').matches?closeCustomerMobileMenu(true):setSidebarCollapsed(!shell.classList.contains('sidebar-collapsed')));
sidebarLogout.addEventListener("click", () => {closeCustomerMobileMenu();openLogoutConfirm();});
cancelRemove.addEventListener("click", closeRemoveConfirm);
confirmRemove.addEventListener("click", () => {
  removeCart(pendingRemoveProductId);
  closeRemoveConfirm();
});
removeConfirmModal.addEventListener("click", (event) => {
  if (event.target === removeConfirmModal) closeRemoveConfirm();
});
closePayment.addEventListener("click", closePaymentModal);
cancelPayment.addEventListener("click", closePaymentModal);
confirmPayment.addEventListener("click", () => {
  if (activePaymentOrderId) runAction(confirmPayment, () => settleOrder(activePaymentOrderId));
});
paymentModal.addEventListener("click", (event) => {
  if (event.target === paymentModal) closePaymentModal();
});
paymentModal.addEventListener("change", (event) => {
  if (event.target.type === "file") {
    settlementEvidence = null;
    runAction(event.target, async () => {
      settlementEvidence = await uploadFile(event.target.files?.[0]);
      const label = event.target.closest("label");
      if (label) label.querySelector("small").textContent = `${settlementEvidence.name} berhasil diunggah.`;
    });
    return;
  }
  if (event.target.name !== "paymentSettlementMethod") return;
  selectedSettlementMethod = event.target.value;
  settlementEvidence = null;
  refreshPaymentModal();
});
cancelLogout.addEventListener("click", closeLogoutConfirm);
confirmLogout.addEventListener("click", () => runAction(confirmLogout, logoutUser));
logoutConfirmModal.addEventListener("click", (event) => {
  if (event.target === logoutConfirmModal) closeLogoutConfirm();
});
document.addEventListener("keydown", (event) => {
  if (event.key === "Escape" && !removeConfirmModal.hidden) closeRemoveConfirm();
  if (event.key === "Escape" && !paymentModal.hidden) closePaymentModal();
  if (event.key === "Escape" && !logoutConfirmModal.hidden) closeLogoutConfirm();
});

const bootDashboard = async () => {
  if (realMode) {
    try {
      currentUser = runtime.user;
      if (!currentUser) currentUser = (await api("/api/auth/me")).user;
      if (!currentUser) { goLogin(); return; }
      restoreCustomerNavigation();
      topUserName.textContent = displayName();
      render();
    } catch (error) { showError(error); }
    return;
  }
  if (!isSupabaseConfigured) {
    currentUser = getDemoUser();
    if (!currentUser) {
      goLogin();
      return;
    }
    restoreCustomerNavigation();
      topUserName.textContent = displayName();
    updateCartCount();
    render();
    return;
  }
  try {
    const { createClient } = await import("https://esm.sh/@supabase/supabase-js@2.45.4");
    supabase = createClient(supabaseUrl, supabaseKey, { auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true } });
    const { data } = await supabase.auth.getSession();
    currentUser = data.session?.user || null;
    if (!currentUser) {
      goLogin();
      return;
    }
    restoreCustomerNavigation();
      topUserName.textContent = displayName();
    updateCartCount();
    render();
  } catch (_error) {
    goLogin();
  }
};

setSidebarCollapsed(readStorage(sidebarStateKey, false) === true);
bootDashboard();

content.addEventListener('input',event=>{
 if(event.target.id!=='cardBoxQty')return;
 const boxes=Number(event.target.value);if(!Number.isInteger(boxes)||boxes<1||boxes>1000)return;
 const draft=productDraft(productById(selectedProductId));draft.qty=boxes*100;
 content.querySelector('#productPackageQty').value=draft.qty;updateDetailSummary();
});

content.addEventListener('change',event=>{if(event.target.id==='orderUnitChoice'){const draft=productDraft(productById(selectedProductId));draft.orderUnit=event.target.value;draft.qty=1;content.querySelector('#productPackageQty').value=1;updateDetailSummary();}});

let syncingGateways=false;
async function syncPaymentGateways(){
 if(!realMode||syncingGateways||document.hidden)return;
 syncingGateways=true;
 try{const before=JSON.stringify(getGateways());await runtime.refresh();if(before!==JSON.stringify(getGateways())){
   if(currentView==='checkout')render();
   else if(document.querySelector('.payment-modal'))refreshPaymentModal();
 }}catch{}finally{syncingGateways=false;}
}
window.addEventListener('focus',syncPaymentGateways);
setInterval(syncPaymentGateways,8000);
