(() => {
  const key = 'solo-customer-theme';
  const root = document.documentElement;
  let dark = false;
  try { dark = localStorage.getItem(key) === 'dark'; } catch {}
  const apply = () => {
    root.dataset.customerTheme = dark ? 'dark' : 'light';
    const toggle = document.getElementById('customerThemeToggle');
    if (toggle) toggle.setAttribute('aria-checked', String(dark));
    const label = document.getElementById('customerThemeLabel');
    if (label) label.textContent = dark ? 'Dark mode' : 'Light mode';
  };
  apply();
  document.addEventListener('DOMContentLoaded', () => {
    apply();
    document.getElementById('customerThemeToggle')?.addEventListener('click', () => {
      dark = !dark;
      apply();
      try { localStorage.setItem(key, dark ? 'dark' : 'light'); } catch {}
    });
  });
  window.addEventListener('storage', event => {
    if (event.key === key) { dark = event.newValue === 'dark'; apply(); }
  });
})();
