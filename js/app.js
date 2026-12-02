import { testimonialCard } from './testimonial-cards.js';
import { productImageSource } from './product-images.js';
const runtime = window.SoloRuntime;
const escapeHtml = (value = '') => String(value).replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;').replaceAll("'", '&#039;');
/* Navigation is initialized independently of database requests. */
/*
const nav = document.querySelector('#navLinks');
const toggle = document.querySelector('#navToggle');
toggle?.addEventListener('click', () => {
  toggle.setAttribute('aria-expanded', String(nav.classList.toggle('open')));
});
document.querySelectorAll('.nav-links a').forEach((link) => {
  link.addEventListener('click', () => {
    nav.classList.remove('open');
    toggle.setAttribute('aria-expanded', 'false');
    document.querySelectorAll('.nav-links a').forEach((item) => item.classList.toggle('active', item === link));
  });
});
*/
const dashboardUrl = () => !runtime.user ? 'login.html' : ['admin', 'operator'].includes(runtime.user.role) ? 'admin.html' : 'dashboard.html';
document.querySelectorAll('[data-open-order]').forEach((button) => button.addEventListener('click', () => { location.href = dashboardUrl(); }));
document.querySelector('#orderModal')?.remove();
const products = runtime.read('solo_percetakan_products', []);
const grid = document.querySelector('.product-grid');
if (grid) grid.innerHTML = products.map((product) => `<article class="product-card">${productImageSource(product)?`<div class="product-art uploaded-product-image"><img src="${productImageSource(product)}" alt="${escapeHtml(product.name)}" loading="lazy" /></div>`:`<div class="product-art ${escapeHtml(product.art)}" role="img" aria-label="${escapeHtml(product.name)}"></div>`}<h3>${escapeHtml(product.name)}</h3><p>${new Intl.NumberFormat('id-ID', {style:'currency', currency:'IDR', maximumFractionDigits:0}).format(product.price)} / paket</p><a class="btn btn-blue" href="${dashboardUrl()}">Lihat Produk</a></article>`).join('') || '<p>Produk belum tersedia.</p>';
const testimonials = runtime.read('solo_percetakan_testimonials', []).filter((item) => item.status === 'Tampil');
const testimonialGrid = document.querySelector('.testimonial-grid');
if (testimonialGrid) {
  testimonialGrid.innerHTML = testimonials.map(testimonialCard).join('') || '<p>Belum ada ulasan pelanggan.</p>';
  // Fetch only avatars belonging to approved public reviews, never private profiles.
  runtime.api('/api/testimonial-avatars').then(avatars => {
    for (const avatar of avatars) {
      if (!avatar.url) continue;
      const slot = [...testimonialGrid.querySelectorAll('[data-review-avatar]')].find(node => node.dataset.reviewAvatar === String(avatar.id));
      if (!slot) continue;
      const image = new Image(); image.alt = ''; image.loading = 'lazy'; image.referrerPolicy = 'no-referrer';
      image.onload = () => slot.replaceChildren(image);
      image.src = avatar.url;
    }
  }).catch(() => { /* Initials stay visible if avatar setup or transport is unavailable. */ });
}
