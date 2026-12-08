const form = document.querySelector('#resetPasswordForm');
const status = document.querySelector('#resetStatus');
const runtime = window.SoloRuntime;
if (!runtime.user) {
  status.textContent = 'Tautan pemulihan tidak valid atau sudah kedaluwarsa. Minta tautan baru melalui halaman login.';
  form.querySelector('[type="submit"]').disabled = true;
}
form.addEventListener('submit', async (event) => {
  event.preventDefault();
  const values = Object.fromEntries(new FormData(form));
  if (values.password !== values.confirmation) { status.textContent = 'Konfirmasi kata sandi tidak sama.'; return; }
  const button = form.querySelector('[type="submit"]');
  button.disabled = true;
  try {
    await runtime.api('/api/auth/reset-password', { method: 'POST', body: { password: values.password } });
    await runtime.api('/api/auth/logout', { method: 'POST' });
    location.replace('login.html');
  } catch (error) { status.textContent = error.message; button.disabled = false; }
});
