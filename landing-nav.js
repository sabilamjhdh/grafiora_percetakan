const header = document.querySelector('.site-header');
const nav = document.querySelector('#navLinks');
const toggle = document.querySelector('#navToggle');
const links = [...nav.querySelectorAll('a[href^="#"]')];
const sections = links.map(link => document.querySelector(link.hash));
const root = document.documentElement;
root.classList.add('landing-navigation');
function update() {
  const line = Math.ceil(header.getBoundingClientRect().bottom + 16);
  root.style.setProperty('--landing-offset', `${line}px`);
  let current = sections[0];
  sections.forEach(section => { if (section.getBoundingClientRect().top <= line + 8) current = section; });
  if (scrollY > 0 && innerHeight + scrollY >= root.scrollHeight - 3) current = sections.at(-1);
  links.forEach(link => {
    const active = link.hash === `#${current.id}`;
    link.classList.toggle('active', active);
    if (active) link.setAttribute('aria-current', 'location');
    else link.removeAttribute('aria-current');
  });
}
const menuPanel = document.querySelector('#landingMenuPanel');
function setMenuOpen(open, returnFocus=false) {
  header.classList.toggle('menu-expanded',open);
  nav.classList.toggle('open',open);
  toggle.setAttribute('aria-expanded',String(open));
  toggle.setAttribute('aria-label',open?'Tutup menu':'Buka menu');
  if(returnFocus) toggle.focus();
}
toggle.addEventListener('click', () => setMenuOpen(!header.classList.contains('menu-expanded')));
document.addEventListener('click', event=>{if(!header.contains(event.target))setMenuOpen(false);});
document.addEventListener('keydown', event=>{if(event.key==='Escape' && header.classList.contains('menu-expanded'))setMenuOpen(false,true);});
header.addEventListener('focusout',event=>{if(event.relatedTarget && !header.contains(event.relatedTarget))setMenuOpen(false);});
matchMedia('(max-width:1024px)').addEventListener('change',()=>setMenuOpen(false));

document.querySelectorAll('a[href^="#"]').forEach(link => link.addEventListener('click', event => {
  const section = sections.find(item => `#${item.id}` === link.hash);
  if (!section) return;
  event.preventDefault();
  setMenuOpen(false);
  update();
  history.pushState(null, '', link.hash);
  section.scrollIntoView({ behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'instant' : 'smooth', block: 'start' });
}));
let queued = false;
addEventListener('scroll', () => {
  if (queued) return;
  queued = true;
  requestAnimationFrame(() => { queued = false; update(); });
}, { passive: true });
new ResizeObserver(update).observe(header);
addEventListener('resize', update);
addEventListener('hashchange', update);

update();
// Progressive enhancement: page content remains visible if animation is unavailable.
const landing = document.querySelector('#landingPage');
const motionPreference = matchMedia('(prefers-reduced-motion: reduce)');
if (landing && 'IntersectionObserver' in window && typeof Element.prototype.animate === 'function') {
  const seen = new WeakSet();
  const running = new Set();
  const revealSelector = '.hero-copy > *, .hero-badges > div, .section-copy, .section-heading, .product-card, .customer-review-card, .testimonial-section > .section-kicker, .testimonial-section > h2, .cta-section > *, .store-location, .store-map';
  const reveal = new IntersectionObserver(entries => {
    for (const entry of entries) {
      if (!entry.isIntersecting) continue;
      reveal.unobserve(entry.target);
      if (motionPreference.matches || document.visibilityState === 'hidden') continue;
      const hero = entry.target.parentElement?.classList.contains('hero-copy');
      const siblings = [...entry.target.parentElement.children];
      const delay = Math.min(siblings.indexOf(entry.target), hero ? 4 : 3) * (hero ? 85 : 55);
      const animation = entry.target.animate([
        { opacity:0, transform:`translateY(${hero ? 18 : 22}px)` },
        { opacity:1, transform:'translateY(0)' }
      ], { duration:hero ? 650 : 550, delay, easing:'cubic-bezier(.22,1,.36,1)', fill:'backwards' });
      running.add(animation);
      animation.finished.catch(()=>{}).finally(()=>running.delete(animation));
    }
  }, { threshold:0.08, rootMargin:'0px 0px -20px 0px' });
  const watch = () => landing.querySelectorAll(revealSelector).forEach(element => {
    if (seen.has(element)) return;
    seen.add(element); reveal.observe(element);
  });
  watch();
  // Catalogue and reviews are rendered asynchronously from Supabase.
  new MutationObserver(watch).observe(landing, {childList:true,subtree:true});
  motionPreference.addEventListener('change', event => {
    if (event.matches) running.forEach(animation=>animation.cancel());
  });
}
