import { loginErrorMessage } from './auth-messages.js';
const runtime = window.SoloRuntime;
const status = (id, message, type = 'error') => {
  const element = document.querySelector(id);
  if (element) { element.textContent = message; element.dataset.type = type; }
};
document.querySelectorAll('[data-toggle-password]').forEach((button) => {
  button.addEventListener('click', () => {
    const input = document.getElementById(button.dataset.togglePassword);
    input.type = input.type === 'password' ? 'text' : 'password';
    button.textContent = input.type === 'password' ? 'Lihat' : 'Tutup';
  });
});
document.querySelector('#loginForm')?.addEventListener('submit', async (event) => {
  event.preventDefault();
  const button = event.target.querySelector('[type=submit]');
  button.disabled = true;
  status('#loginStatus', '');
  try {
    const { user } = await runtime.api('/api/auth/login', { method: 'POST', body: {
      email: document.querySelector('#loginEmail').value.trim(),
      password: document.querySelector('#loginPassword').value,
    } });
    location.href = ['admin', 'operator'].includes(user.role) ? 'admin.html' : 'dashboard.html';
  } catch (error) { status('#loginStatus', loginErrorMessage(error)); }
  finally { button.disabled = false; }
});
document.querySelector('#registerForm')?.addEventListener('submit', async (event) => {
  event.preventDefault();
  const password = document.querySelector('#registerPassword').value;
  if (password !== document.querySelector('#registerConfirmPassword').value) {
    status('#registerStatus', 'Konfirmasi kata sandi tidak sama.');
    return;
  }
  const button = event.target.querySelector('[type=submit]');
  button.disabled = true;
  try {
    const result = await runtime.api('/api/auth/register', { method: 'POST', body: {
      full_name: document.querySelector('#registerName').value.trim(),
      name: document.querySelector('#registerName').value.trim(),
      email: document.querySelector('#registerEmail').value.trim(),
      phone: document.querySelector('#registerPhone').value.trim(), password,
    } });
    if (result.needsEmailConfirmation) {
      status('#registerStatus', 'Periksa email Anda untuk mengonfirmasi akun, kemudian login.', 'info');
      return;
    }
    await runtime.api('/api/auth/logout', { method: 'POST' });
    location.href = 'login.html';
  } catch (error) { status('#registerStatus', error.message); }
  finally { button.disabled = false; }
});
const google = document.querySelector('#googleLogin');
if (google) google.hidden = true;
document.querySelector('#forgotPassword')?.addEventListener('click', async () => {
  const email = document.querySelector('#loginEmail').value.trim();
  if (!email) { status('#loginStatus', 'Masukkan email Anda terlebih dahulu.'); return; }
  try {
    await runtime.api('/api/auth/recover', { method: 'POST', body: { email, redirectTo: new URL('reset-password.html', location.href).href } });
    status('#loginStatus', 'Jika email terdaftar, tautan pemulihan akan dikirim. Periksa email Anda.', 'success');
  } catch (error) { status('#loginStatus', error.message); }
});
